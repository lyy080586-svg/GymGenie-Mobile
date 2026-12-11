/// GymGenie — Application Entry Point
///
/// Initializes all core services (dotenv, Hive, Supabase) and launches
/// the app wrapped in a [ProviderScope] for Riverpod DI.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/preferences/app_preferences.dart';
import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/core/services/hive_init.dart';
import 'package:gym_genie/core/services/supabase_client_provider.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/core/utils/app_logger.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

Future<bool> _initializeCoreServices() async {
  try {
    // 1. Load environment variables.
    await dotenv.load(fileName: '.env');
    AppLogger.i('Environment loaded.');

    // 2. Initialize Hive (local cache).
    await initializeHive();

    // 3. Initialize Supabase.
    await initializeSupabase();
    return true;
  } catch (e, st) {
    AppLogger.f('Initialization failed', error: e, stackTrace: st);
    return false;
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Lock to portrait mode for a consistent mobile experience.
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  final initialized = await _initializeCoreServices();

  runApp(
    GymGenieRoot(
      initialSuccess: initialized,
      onRetry: _initializeCoreServices,
    ),
  );
}

/// Top-level gate that renders [BootstrapFailureApp] if core startup fails
/// and transitions cleanly to [GymGenieApp] once initialization succeeds.
class GymGenieRoot extends StatefulWidget {
  const GymGenieRoot({
    super.key,
    required this.initialSuccess,
    required this.onRetry,
    this.appBuilder,
  });

  final bool initialSuccess;
  final Future<bool> Function() onRetry;
  final Widget Function()? appBuilder;

  @override
  State<GymGenieRoot> createState() => _GymGenieRootState();
}

class _GymGenieRootState extends State<GymGenieRoot> {
  late bool _initialized = widget.initialSuccess;
  bool _isRetrying = false;

  Future<void> _handleRetry() async {
    if (_isRetrying) return;
    setState(() => _isRetrying = true);
    var ok = false;
    try {
      ok = await widget.onRetry();
    } catch (e, st) {
      AppLogger.f('Bootstrap retry failed', error: e, stackTrace: st);
      ok = false;
    }
    if (!mounted) return;
    setState(() {
      _initialized = ok;
      _isRetrying = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_initialized) {
      return widget.appBuilder?.call() ??
          const ProviderScope(child: GymGenieApp());
    }
    return BootstrapFailureApp(
      isRetrying: _isRetrying,
      onRetry: _handleRetry,
    );
  }
}

/// Standalone fallback application displayed when core bootstrap services
/// (dotenv, Hive, or Supabase) fail to initialize. Must not access Hive,
/// Supabase, or Riverpod providers that depend on them.
class BootstrapFailureApp extends StatelessWidget {
  const BootstrapFailureApp({
    super.key,
    required this.onRetry,
    this.isRetrying = false,
  });

  final VoidCallback onRetry;
  final bool isRetrying;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GymGenie',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      home: Builder(
        builder: (context) => Scaffold(
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(AppTheme.spacingLg),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        size: 56,
                        color: context.tokens.error,
                      ),
                      const SizedBox(height: AppTheme.spacingMd),
                      Text(
                        context.l10n.text('GymGenie could not start'),
                        style: Theme.of(context).textTheme.headlineSmall,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppTheme.spacingSm),
                      Text(
                        context.l10n.text(
                          'Check your connection or configuration and try again.',
                        ),
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: context.tokens.onSurfaceMuted,
                            ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppTheme.spacingLg),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: isRetrying ? null : onRetry,
                          child: isRetrying
                              ? const SizedBox.square(
                                  dimension: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(context.l10n.text('Try again')),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Root widget for the GymGenie application.
class GymGenieApp extends ConsumerStatefulWidget {
  const GymGenieApp({
    super.key,
    this.initialRoute = AppRoutes.splash,
  });

  final String initialRoute;

  @override
  ConsumerState<GymGenieApp> createState() => _GymGenieAppState();
}

class _GymGenieAppState extends ConsumerState<GymGenieApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    ref.listen<AppAuthState>(authNotifierProvider, (previous, next) {
      final wasAuthenticated = previous?.status == AuthStatus.authenticated;
      if (wasAuthenticated && next.status == AuthStatus.unauthenticated) {
        _navigatorKey.currentState?.pushNamedAndRemoveUntil(
          AppRoutes.login,
          (route) => false,
        );
      } else if (next.status == AuthStatus.authenticated &&
          next.mustChangePassword &&
          previous?.mustChangePassword != true) {
        _navigatorKey.currentState?.pushNamedAndRemoveUntil(
          AppRoutes.resetPassword,
          (route) => false,
          arguments: const {'isMandatory': true},
        );
      }
    });

    final preferences = ref.watch(appPreferencesProvider);
    final locale = Locale(preferences.language);
    return MaterialApp(
      title: 'GymGenie',
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigatorKey,
      theme: AppTheme.lightThemeFor(locale),
      darkTheme: AppTheme.darkThemeFor(locale),
      themeMode: preferences.themeMode,
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      initialRoute: widget.initialRoute,
      onGenerateInitialRoutes: (initialRoute) => [
        AppRouter.generateRoute(RouteSettings(name: initialRoute)),
      ],
      onGenerateRoute: AppRouter.generateRoute,
    );
  }
}
