/// GymGenie — Auth Providers (Riverpod DI)
///
/// Wires up the auth layer using Riverpod:
/// - [authServiceProvider]: provides [AuthService]
/// - [authStateProvider]: reactive auth state notifier
/// - [authStreamProvider]: raw Supabase auth state stream
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'package:gym_genie/core/auth/session_cleanup.dart';
import 'package:gym_genie/core/network/api_response.dart';
import 'package:gym_genie/core/services/auth_service.dart';
import 'package:gym_genie/core/services/supabase_client_provider.dart';

// ── Service Provider ────────────────────────────────────────────────────

/// Provides the [AuthService] implementation.
final authServiceProvider = Provider<AuthService>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return AuthServiceImpl(
    ref.watch(supabaseAuthProvider),
    client.functions,
    null,
    null,
    null,
    AuthServiceImpl.defaultRequestTimeout,
    () async {
      await client.rpc('clear_my_must_change_password');
    },
  );
});

// ── Auth State Stream ───────────────────────────────────────────────────

/// Streams raw Supabase auth state changes.
final authStreamProvider = StreamProvider<sb.AuthState>(
  (ref) => ref.watch(authServiceProvider).authStateChanges,
);

// ── Auth State Notifier ─────────────────────────────────────────────────

/// Represents the current authentication status.
enum AuthStatus {
  /// Initial state — checking for existing session.
  loading,

  /// A Supabase authentication session is present.
  authenticated,

  /// User is not authenticated.
  unauthenticated,
}

/// Holds the current auth state including status, user, and session.
class AppAuthState {
  const AppAuthState({
    required this.status,
    this.user,
    this.session,
    this.errorMessage,
    this.isPasswordRecovery = false,
  });

  final AuthStatus status;
  final sb.User? user;
  final sb.Session? session;
  final String? errorMessage;

  /// True when the session arrived via a Supabase password recovery deep link
  /// ([sb.AuthChangeEvent.passwordRecovery]) and the user still needs to set
  /// a new password.
  final bool isPasswordRecovery;

  /// Whether the user is fully registered (not anonymous).
  bool get isRegistered =>
      status == AuthStatus.authenticated && !(user?.isAnonymous ?? true);

  /// Whether the user must change their password on first login.
  /// Authoritatively governed by appMetadata; userMetadata is secondary.
  bool get mustChangePassword =>
      (user?.appMetadata['must_change_password'] == true) ||
      (user?.userMetadata?['must_change_password'] == true);

  static const Object _unset = Object();

  AppAuthState copyWith({
    AuthStatus? status,
    sb.User? user,
    sb.Session? session,
    Object? errorMessage = _unset,
    bool? isPasswordRecovery,
  }) {
    return AppAuthState(
      status: status ?? this.status,
      user: user ?? this.user,
      session: session ?? this.session,
      errorMessage: identical(errorMessage, _unset)
          ? this.errorMessage
          : errorMessage as String?,
      isPasswordRecovery: isPasswordRecovery ?? this.isPasswordRecovery,
    );
  }
}

/// Manages authentication state and exposes actions for the UI.
class AuthNotifier extends StateNotifier<AppAuthState> {
  AuthNotifier(
    this._authService, {
    Future<void> Function()? onSessionCleared,
  })  : _onSessionCleared = onSessionCleared,
        super(const AppAuthState(status: AuthStatus.loading)) {
    _init();
  }

  final AuthService _authService;
  final Future<void> Function()? _onSessionCleared;
  StreamSubscription<sb.AuthState>? _authSubscription;
  bool _isSigningOut = false;

  void _transitionState(AppAuthState next) {
    final previous = state;
    state = next;
    if (_isSigningOut) return;

    final prevId = previous.user?.id;
    final nextId = next.user?.id;
    final userChanged = prevId != nextId;
    final becameUnauthenticated =
        previous.status == AuthStatus.authenticated &&
            next.status == AuthStatus.unauthenticated;
    final isColdStartHydration =
        previous.status == AuthStatus.loading && prevId == null;

    if ((userChanged || becameUnauthenticated) && !isColdStartHydration) {
      unawaited(_onSessionCleared?.call());
    }
  }

  /// Check for an existing session on startup.
  void _init() {
    final session = _authService.currentSession;
    if (session != null) {
      state = AppAuthState(
        status: AuthStatus.authenticated,
        user: _authService.currentUser,
        session: session,
      );
    } else {
      state = const AppAuthState(status: AuthStatus.unauthenticated);
    }

    // Listen for auth state changes, including password recovery deep links
    // and external session expiry / revocation.
    _authSubscription = _authService.authStateChanges.listen((event) {
      final session = event.session;
      if (session != null) {
        final isRecovery = event.event == sb.AuthChangeEvent.passwordRecovery ||
            (state.isPasswordRecovery &&
                event.event != sb.AuthChangeEvent.signedIn);
        _transitionState(
          AppAuthState(
            status: AuthStatus.authenticated,
            user: session.user,
            session: session,
            isPasswordRecovery: isRecovery,
          ),
        );
      } else {
        _transitionState(
          const AppAuthState(status: AuthStatus.unauthenticated),
        );
      }
    });
  }

  @override
  void dispose() {
    unawaited(_authSubscription?.cancel());
    super.dispose();
  }

  /// Sign in with email and password. Ignores duplicate requests while loading.
  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    if (state.status == AuthStatus.loading) return;
    state = state.copyWith(
      status: AuthStatus.loading,
      errorMessage: null,
      isPasswordRecovery: false,
    );
    final result = await _authService.signIn(
      email: email,
      password: password,
    );
    switch (result) {
      case ApiSuccess(:final data):
        _transitionState(
          AppAuthState(
            status: AuthStatus.authenticated,
            user: data,
            session: _authService.currentSession,
          ),
        );
      case ApiFailure(:final exception):
        _transitionState(
          AppAuthState(
            status: AuthStatus.unauthenticated,
            errorMessage: exception.message,
          ),
        );
    }
  }

  /// Sign out the current user and purge all session-scoped caches/providers.
  Future<void> signOut() async {
    _isSigningOut = true;
    try {
      await _authService.signOut();
    } finally {
      state = const AppAuthState(status: AuthStatus.unauthenticated);
      await _onSessionCleared?.call();
      _isSigningOut = false;
    }
  }

  /// Change password by securely verifying current password before updating.
  Future<ApiResponse<void>> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final result = await _authService.changePassword(
      currentPassword: currentPassword,
      newPassword: newPassword,
    );
    if (result is ApiSuccess<void>) {
      _syncCurrentSession(clearPasswordRecovery: true);
    }
    return result;
  }

  /// Update password directly (e.g. recovery / reset flow).
  Future<ApiResponse<void>> updatePassword({
    required String newPassword,
  }) async {
    final result = await _authService.updatePassword(
      newPassword: newPassword,
    );
    if (result is ApiSuccess<void>) {
      _syncCurrentSession(clearPasswordRecovery: true);
    }
    return result;
  }

  /// Retry only Step 2 (session refresh + clearing `must_change_password` flag)
  /// after the password itself was already updated.
  Future<ApiResponse<void>> completeMandatoryFlagClear({
    String? email,
    String? newPassword,
  }) async {
    final result = await _authService.completeMandatoryFlagClear(
      email: email,
      newPassword: newPassword,
    );
    if (result is ApiSuccess<void>) {
      _syncCurrentSession(clearPasswordRecovery: true);
    }
    return result;
  }

  void _syncCurrentSession({bool clearPasswordRecovery = false}) {
    final session = _authService.currentSession;
    if (session != null) {
      state = AppAuthState(
        status: AuthStatus.authenticated,
        user: _authService.currentUser ?? session.user,
        session: session,
        isPasswordRecovery:
            clearPasswordRecovery ? false : state.isPasswordRecovery,
      );
    }
  }

  /// Request password reset email.
  Future<ApiResponse<void>> resetPasswordForEmail({
    required String email,
    String? redirectTo,
  }) async {
    return _authService.resetPasswordForEmail(
      email: email,
      redirectTo: redirectTo,
    );
  }
}

/// Provides the [AuthNotifier] and its [AppAuthState].
///
/// Automatically clears all session-scoped providers and image caches on
/// explicit sign-out, session expiry/revocation, or any user ID change.
final authNotifierProvider = StateNotifierProvider<AuthNotifier, AppAuthState>(
  (ref) => AuthNotifier(
    ref.watch(authServiceProvider),
    onSessionCleared: () => clearSessionScopedState(ref.container),
  ),
);
