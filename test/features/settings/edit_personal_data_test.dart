import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive/hive.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/auth/profile_provider.dart';
import 'package:gym_genie/core/auth/session_cleanup.dart';
import 'package:gym_genie/core/constants/app_constants.dart';
import 'package:gym_genie/core/errors/app_exceptions.dart';
import 'package:gym_genie/core/network/api_response.dart';
import 'package:gym_genie/core/preferences/app_preferences.dart';
import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/core/router/go_router_provider.dart';
import 'package:gym_genie/core/services/auth_service.dart';
import 'package:gym_genie/core/services/supabase_client_provider.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/settings/data/profile_information_service.dart';
import 'package:gym_genie/features/settings/data/trainee_personal_data_service.dart';
import 'package:gym_genie/features/settings/presentation/pages/profile_page.dart';
import 'package:gym_genie/features/settings/presentation/pages/settings_page.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class _FakeProfileInfoRepo implements ProfileInformationRepository {
  _FakeProfileInfoRepo({this.saveError});

  Object? saveError;
  int saveCalls = 0;
  String? lastFullName;
  String? lastPhone;

  @override
  Future<Map<String, dynamic>> updateCurrentUser({
    required String originalFullName,
    required String originalPhone,
    required String fullName,
    required String phone,
  }) async {
    saveCalls++;
    if (saveError != null) throw saveError!;
    lastFullName = fullName.trim();
    lastPhone = phone.trim().isEmpty ? null : phone.trim();
    return {
      'id': 'trainee-1',
      'full_name': lastFullName,
      'phone': lastPhone,
      'email': 't@gym.test',
      'role': 'trainee',
      'is_active': true,
    };
  }
}

class _FakePersonalDataRepo implements TraineePersonalDataRepository {
  _FakePersonalDataRepo({
    this.initial = const TraineePersonalData(),
    this.loadError,
    this.saveError,
  });

  TraineePersonalData initial;
  Object? loadError;
  Object? saveError;
  int fetchCalls = 0;
  int saveCalls = 0;
  TraineePersonalData? lastSaved;

  @override
  Future<TraineePersonalData> fetchCurrentTraineeData() async {
    fetchCalls++;
    if (loadError != null) throw loadError!;
    return initial;
  }

  @override
  Future<TraineePersonalData> saveCurrentTraineeData(
    TraineePersonalData data,
  ) async {
    saveCalls++;
    if (saveError != null) throw saveError!;
    lastSaved = data;
    initial = data;
    return data;
  }
}

class _MockAuthService extends Mock implements AuthService {}

class _MockSupabaseClient extends Mock implements sb.SupabaseClient {}

class _MockGoTrueClient extends Mock implements sb.GoTrueClient {}

class _MockUser extends Mock implements sb.User {}

class _MockSession extends Mock implements sb.Session {}

class _MockBox extends Mock implements Box<String> {}

class _NoopCacheCleaner implements SessionImageCacheCleaner {
  @override
  Future<void> clearAll() async {}
}

void main() {
  group('TraineePersonalDataValidator', () {
    test('normalizes Arabic-Indic digits and commas for decimal parsing', () {
      expect(
        TraineePersonalDataValidator.normalizeNumericInput('١٧٥٫٥'),
        '175.5',
      );
      expect(TraineePersonalDataValidator.parseDecimal('٧٢,٢٥'), 72.25);
      expect(TraineePersonalDataValidator.formatDecimal(175.0), '175');
      expect(TraineePersonalDataValidator.formatDecimal(72.5), '72.5');
    });

    test('validates height within 100-250 cm including decimals', () {
      expect(TraineePersonalDataValidator.validateHeight(''), isNull);
      expect(TraineePersonalDataValidator.validateHeight('100'), isNull);
      expect(TraineePersonalDataValidator.validateHeight('178.5'), isNull);
      expect(TraineePersonalDataValidator.validateHeight('250'), isNull);
      expect(
        TraineePersonalDataValidator.validateHeight('99.9'),
        'Height must be between 100 and 250 cm.',
      );
      expect(
        TraineePersonalDataValidator.validateHeight('251'),
        'Height must be between 100 and 250 cm.',
      );
      expect(
        TraineePersonalDataValidator.validateHeight('abc'),
        'Enter a valid number for height.',
      );
    });

    test('validates weight within 30-300 kg including decimals', () {
      expect(TraineePersonalDataValidator.validateWeight(''), isNull);
      expect(TraineePersonalDataValidator.validateWeight('30'), isNull);
      expect(TraineePersonalDataValidator.validateWeight('78.4'), isNull);
      expect(TraineePersonalDataValidator.validateWeight('300'), isNull);
      expect(
        TraineePersonalDataValidator.validateWeight('29.5'),
        'Weight must be between 30 and 300 kg.',
      );
      expect(
        TraineePersonalDataValidator.validateWeight('301'),
        'Weight must be between 30 and 300 kg.',
      );
      expect(
        TraineePersonalDataValidator.validateWeight('xyz'),
        'Enter a valid number for weight.',
      );
    });
  });

  group('Unified ProfilePage widget behavior & partial failure recovery', () {
    Widget buildProfilePage({
      required _FakePersonalDataRepo bodyRepo,
      required _FakeProfileInfoRepo accountRepo,
      String role = 'trainee',
      Locale locale = const Locale('en'),
      ThemeMode themeMode = ThemeMode.light,
      double textScale = 1.0,
    }) {
      return ProviderScope(
        key: UniqueKey(),
        overrides: [
          traineePersonalDataRepositoryProvider.overrideWithValue(bodyRepo),
          profileInformationRepositoryProvider.overrideWithValue(accountRepo),
          currentProfileProvider.overrideWith(
            (ref) async => {
              'id': 'trainee-1',
              'email': 't@gym.test',
              'full_name': 'Ali Trainee',
              'phone': '+201001234567',
              'role': role,
              'is_active': true,
            },
          ),
        ],
        child: MaterialApp(
          locale: locale,
          theme: AppTheme.lightThemeFor(locale),
          darkTheme: AppTheme.darkThemeFor(locale),
          themeMode: themeMode,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
            ),
            child: child!,
          ),
          home: const ProfilePage(),
        ),
      );
    }

    testWidgets(
        'prefills account & body fields, validates ranges, and saves both in one flow',
        (tester) async {
      final accountRepo = _FakeProfileInfoRepo();
      final bodyRepo = _FakePersonalDataRepo(
        initial: TraineePersonalData(
          heightCm: 175.5,
          weightKg: 78,
          dateOfBirth: DateTime(1996, 5, 14),
          goal: 'Build lean muscle',
          medicalNotes: 'Mild knee discomfort',
        ),
      );

      await tester.pumpWidget(
        buildProfilePage(bodyRepo: bodyRepo, accountRepo: accountRepo),
      );
      await tester.pumpAndSettle();

      expect(find.text('t@gym.test'), findsOneWidget);
      expect(find.text('Ali Trainee'), findsOneWidget);
      expect(find.text('+201001234567'), findsOneWidget);
      expect(find.text('175.5'), findsOneWidget);
      expect(find.text('78'), findsOneWidget);
      expect(find.text('1996-05-14'), findsOneWidget);
      expect(find.text('Build lean muscle'), findsOneWidget);
      expect(find.text('Mild knee discomfort'), findsOneWidget);

      // Invalid height is rejected before any backend write.
      await tester.enterText(
        find.byKey(const ValueKey('personal-data-height-field')),
        '85',
      );
      final saveButton = find.byKey(const ValueKey('profile-save-button'));
      await tester.tap(saveButton);
      await tester.pumpAndSettle();
      expect(find.text('Height must be between 100 and 250 cm.'), findsOneWidget);
      expect(accountRepo.saveCalls, 0);
      expect(bodyRepo.saveCalls, 0);

      // Valid edits across both sections save cleanly.
      await tester.enterText(
        find.byKey(const ValueKey('profile-full-name-field')),
        'Ali Hassan',
      );
      await tester.enterText(
        find.byKey(const ValueKey('personal-data-height-field')),
        '180.5',
      );
      await tester.enterText(
        find.byKey(const ValueKey('personal-data-weight-field')),
        '82.25',
      );
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(accountRepo.saveCalls, 1);
      expect(accountRepo.lastFullName, 'Ali Hassan');
      expect(bodyRepo.saveCalls, 1);
      expect(bodyRepo.lastSaved?.heightCm, 180.5);
      expect(bodyRepo.lastSaved?.weightKg, 82.25);
      expect(find.text('Profile updated successfully.'), findsOneWidget);
    });

    testWidgets(
        'partial failure: when account succeeds and body fails, reports partial success and retries ONLY body',
        (tester) async {
      final accountRepo = _FakeProfileInfoRepo();
      final bodyRepo = _FakePersonalDataRepo(
        initial: const TraineePersonalData(heightCm: 170, weightKg: 70),
        saveError: const NetworkException(),
      );

      await tester.pumpWidget(
        buildProfilePage(bodyRepo: bodyRepo, accountRepo: accountRepo),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('profile-full-name-field')),
        'Ali Updated',
      );
      await tester.enterText(
        find.byKey(const ValueKey('personal-data-weight-field')),
        '73.5',
      );

      await tester.tap(find.byKey(const ValueKey('profile-save-button')));
      await tester.pumpAndSettle();

      expect(accountRepo.saveCalls, 1);
      expect(bodyRepo.saveCalls, 1);
      expect(find.byKey(const ValueKey('profile-save-error')), findsOneWidget);
      expect(
        find.text(
          'Account details were saved, but body & goals could not be saved.',
        ),
        findsOneWidget,
      );
      expect(find.text('73.5'), findsOneWidget);

      // Clear body error and tap Retry failed section -> MUST NOT re-call account!
      bodyRepo.saveError = null;
      await tester.tap(find.byKey(const ValueKey('profile-retry-failed-button')));
      await tester.pumpAndSettle();

      expect(accountRepo.saveCalls, 1);
      expect(bodyRepo.saveCalls, 2);
      expect(bodyRepo.lastSaved?.weightKg, 73.5);
      expect(find.text('Profile updated successfully.'), findsOneWidget);
    });

    testWidgets(
        'partial failure: when account fails and body succeeds, reports partial success and retries ONLY account',
        (tester) async {
      final accountRepo = _FakeProfileInfoRepo(
        saveError: const NetworkException(),
      );
      final bodyRepo = _FakePersonalDataRepo(
        initial: const TraineePersonalData(heightCm: 170, weightKg: 70),
      );

      await tester.pumpWidget(
        buildProfilePage(bodyRepo: bodyRepo, accountRepo: accountRepo),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('profile-phone-field')),
        '+201099998888',
      );
      await tester.enterText(
        find.byKey(const ValueKey('personal-data-height-field')),
        '178',
      );

      await tester.tap(find.byKey(const ValueKey('profile-save-button')));
      await tester.pumpAndSettle();

      expect(accountRepo.saveCalls, 1);
      expect(bodyRepo.saveCalls, 1);
      expect(
        find.text(
          'Body & goals were saved, but account details could not be saved.',
        ),
        findsOneWidget,
      );

      accountRepo.saveError = null;
      await tester.tap(find.byKey(const ValueKey('profile-retry-failed-button')));
      await tester.pumpAndSettle();

      expect(accountRepo.saveCalls, 2);
      expect(accountRepo.lastPhone, '+201099998888');
      expect(bodyRepo.saveCalls, 1);
      expect(find.text('Profile updated successfully.'), findsOneWidget);
    });

    testWidgets('hides Body & goals section for non-trainee roles',
        (tester) async {
      final accountRepo = _FakeProfileInfoRepo();
      final bodyRepo = _FakePersonalDataRepo();

      await tester.pumpWidget(
        buildProfilePage(
          bodyRepo: bodyRepo,
          accountRepo: accountRepo,
          role: 'trainer',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('profile-full-name-field')), findsOneWidget);
      expect(find.byKey(const ValueKey('personal-data-height-field')), findsNothing);
      expect(bodyRepo.fetchCalls, 0);
    });

    testWidgets('shows Retry on load failure and recovers after retry',
        (tester) async {
      final accountRepo = _FakeProfileInfoRepo();
      final bodyRepo = _FakePersonalDataRepo(
        initial: const TraineePersonalData(heightCm: 170, weightKg: 70),
        loadError: const NetworkException(),
      );

      await tester.pumpWidget(
        buildProfilePage(bodyRepo: bodyRepo, accountRepo: accountRepo),
      );
      await tester.pumpAndSettle();

      expect(find.text('Could not load profile'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      bodyRepo.loadError = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(bodyRepo.fetchCalls, 2);
      expect(find.text('170'), findsOneWidget);
    });

    testWidgets('prompts unsaved-changes confirmation when backing out with edits',
        (tester) async {
      final accountRepo = _FakeProfileInfoRepo();
      final bodyRepo = _FakePersonalDataRepo(
        initial: const TraineePersonalData(heightCm: 170, weightKg: 70),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            traineePersonalDataRepositoryProvider.overrideWithValue(bodyRepo),
            profileInformationRepositoryProvider.overrideWithValue(accountRepo),
            currentProfileProvider.overrideWith(
              (ref) async => {
                'id': 'trainee-1',
                'full_name': 'Ali Trainee',
                'role': 'trainee',
                'is_active': true,
              },
            ),
          ],
          child: MaterialApp(
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ProfilePage(),
                      ),
                    ),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('personal-data-weight-field')),
        '75',
      );
      await tester.pump();

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      expect(find.text('Discard unsaved changes?'), findsOneWidget);
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();

      expect(find.text('Open'), findsOneWidget);
    });

    testWidgets('renders cleanly in Arabic RTL dark mode at 320dp and 1.3x scale',
        (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final accountRepo = _FakeProfileInfoRepo();
      final bodyRepo = _FakePersonalDataRepo(
        initial: const TraineePersonalData(heightCm: 176, weightKg: 74.5),
      );

      await tester.pumpWidget(
        buildProfilePage(
          bodyRepo: bodyRepo,
          accountRepo: accountRepo,
          locale: const Locale('ar'),
          themeMode: ThemeMode.dark,
          textScale: 1.3,
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('profile-save-button')), findsOneWidget);
    });
  });

  group('Redesigned SettingsPage UI, navigation, pickers & logout confirmation',
      () {
    late StreamController<sb.AuthState> authStream;
    late _MockAuthService authService;
    late _MockSupabaseClient supabaseClient;
    late _MockGoTrueClient goTrueClient;
    late _MockBox box;

    setUp(() {
      authStream = StreamController<sb.AuthState>.broadcast();
      authService = _MockAuthService();
      supabaseClient = _MockSupabaseClient();
      goTrueClient = _MockGoTrueClient();
      box = _MockBox();
      when(() => supabaseClient.auth).thenReturn(goTrueClient);
      when(() => goTrueClient.currentUser).thenReturn(null);
      when(() => authService.currentSession).thenReturn(null);
      when(() => authService.currentUser).thenReturn(null);
      when(() => authService.authStateChanges)
          .thenAnswer((_) => authStream.stream);
      when(() => authService.signOut())
          .thenAnswer((_) async => const ApiSuccess(null));
      when(() => box.get(any())).thenReturn(null);
      when(() => box.put(any(), any())).thenAnswer((_) async {});
    });

    tearDown(() async {
      await authStream.close();
    });

    Widget buildSettingsForRole(
      String role, {
      TraineePersonalData? bodyData,
      String? phone,
      String? avatarUrl,
      Locale locale = const Locale('en'),
      ThemeMode themeMode = ThemeMode.light,
      double textScale = 1.0,
      bool disableAnimations = false,
    }) {
      return ProviderScope(
        key: UniqueKey(),
        overrides: [
          authServiceProvider.overrideWithValue(authService),
          supabaseClientProvider.overrideWithValue(supabaseClient),
          sessionImageCacheCleanerProvider.overrideWithValue(_NoopCacheCleaner()),
          appPreferencesProvider.overrideWith(
            (_) => AppPreferencesController(box, supabaseClient),
          ),
          traineePersonalDataProvider.overrideWith(
            (_) async => role == 'trainee' ? bodyData : null,
          ),
          currentProfileProvider.overrideWith(
            (ref) async => {
              'id': 'u-1',
              'email': 'u@gym.test',
              'full_name': 'Ali',
              'phone': phone,
              'avatar_url': avatarUrl,
              'role': role,
              'is_active': true,
            },
          ),
        ],
        child: MaterialApp(
          locale: locale,
          theme: AppTheme.lightThemeFor(locale),
          darkTheme: AppTheme.darkThemeFor(locale),
          themeMode: themeMode,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: disableAnimations,
            ),
            child: child!,
          ),
          routes: {
            AppRoutes.profile: (_) => Scaffold(
                  appBar: AppBar(),
                  body: const Text('Profile Marker'),
                ),
            AppRoutes.changePassword: (_) => Scaffold(
                  appBar: AppBar(),
                  body: const Text('Password Marker'),
                ),
            AppRoutes.login: (_) => const Scaffold(body: Text('Login Marker')),
          },
          home: const SettingsPage(),
        ),
      );
    }

    testWidgets(
        'shows single My profile entry, hero stats, inline theme segmented control, language pill picker, version, and logout confirmation',
        (tester) async {
      await tester.pumpWidget(
        buildSettingsForRole(
          'trainee',
          phone: '+201001234567',
          avatarUrl: 'https://example.com/a.jpg',
          bodyData: TraineePersonalData(
            heightCm: 178,
            weightKg: 76.5,
            dateOfBirth: DateTime(1998, 4, 12),
            goal: 'Build muscle',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Hero shows 3 stat tiles with bold values and no duplicate legacy actions.
      expect(find.byKey(const ValueKey('settings-body-stats-row')), findsOneWidget);
      expect(find.text('178 cm'), findsOneWidget);
      expect(find.text('76.5 kg'), findsOneWidget);
      expect(find.text('Build muscle'), findsOneWidget);
      expect(find.text('Edit profile information'), findsNothing);
      expect(find.text('Edit personal data'), findsNothing);
      // Profile is 100% complete -> completion banner hidden.
      expect(
        find.byKey(const ValueKey('settings-profile-completion-banner')),
        findsNothing,
      );

      // Single My profile tile opens /settings/profile.
      await tester.ensureVisible(
        find.byKey(const ValueKey('settings-my-profile-tile')),
      );
      await tester.tap(find.byKey(const ValueKey('settings-my-profile-tile')));
      await tester.pumpAndSettle();
      expect(find.text('Profile Marker'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Tapping hero Edit button also opens /settings/profile.
      await tester.ensureVisible(
        find.byKey(const ValueKey('settings-hero-edit-button')),
      );
      await tester.tap(find.byKey(const ValueKey('settings-hero-edit-button')));
      await tester.pumpAndSettle();
      expect(find.text('Profile Marker'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Inline theme segmented control applies theme immediately.
      final darkSegment = find.byKey(const ValueKey('theme-segment-dark'));
      await tester.ensureVisible(darkSegment);
      await tester.tap(darkSegment);
      await tester.pumpAndSettle();
      verify(() => box.put('app_theme', 'dark')).called(1);

      // Language pill opens bottom-sheet picker.
      final langTile = find.byKey(const ValueKey('settings-language-tile'));
      await tester.ensureVisible(langTile);
      await tester.tap(langTile);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('language-option-ar')));
      await tester.pumpAndSettle();
      verify(() => box.put('app_language', 'ar')).called(1);

      // App version displayed below Log out.
      final versionTile = find.byKey(const ValueKey('settings-version-tile'));
      await tester.ensureVisible(versionTile);
      expect(find.textContaining(AppConstants.appVersion), findsOneWidget);

      // Log out shows confirmation dialog before signing out.
      final logoutBtn = find.byKey(const ValueKey('settings-logout-tile'));
      await tester.ensureVisible(logoutBtn);
      await tester.tap(logoutBtn);
      await tester.pumpAndSettle();
      expect(find.text('Log out?'), findsOneWidget);

      // Cancel does not sign out.
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      verifyNever(() => authService.signOut());

      // Confirm signs out.
      await tester.tap(logoutBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Log out'));
      await tester.pumpAndSettle();
      verify(() => authService.signOut()).called(1);
    });

    testWidgets(
        'hero shows Add affordances and completion banner when trainee fields are missing, and hides banner when complete',
        (tester) async {
      // Missing phone, avatar, weight, dob, and goal (only name + height set -> 2/7 = 29%).
      await tester.pumpWidget(
        buildSettingsForRole(
          'trainee',
          bodyData: const TraineePersonalData(heightCm: 165),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('165 cm'), findsOneWidget);
      expect(find.byKey(const ValueKey('settings-stat-height-add')), findsNothing);
      expect(find.byKey(const ValueKey('settings-stat-weight-add')), findsOneWidget);
      expect(find.byKey(const ValueKey('settings-stat-goal-add')), findsOneWidget);

      // Profile completion banner visible with percentage & action.
      expect(
        find.byKey(const ValueKey('settings-profile-completion-banner')),
        findsOneWidget,
      );
      expect(find.text('29%'), findsOneWidget);
      expect(find.text('Complete your profile'), findsOneWidget);

      // Tapping missing Weight stat tile opens Profile screen.
      await tester.tap(find.byKey(const ValueKey('settings-stat-weight')));
      await tester.pumpAndSettle();
      expect(find.text('Profile Marker'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Tapping Complete your profile action opens Profile screen.
      await tester.ensureVisible(
        find.byKey(const ValueKey('settings-complete-profile-action')),
      );
      await tester.tap(
        find.byKey(const ValueKey('settings-complete-profile-action')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Profile Marker'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Now render complete trainee profile -> Add affordances & banner disappear.
      await tester.pumpWidget(
        buildSettingsForRole(
          'trainee',
          phone: '+201001234567',
          avatarUrl: 'https://example.com/a.jpg',
          bodyData: TraineePersonalData(
            heightCm: 165,
            weightKg: 62,
            dateOfBirth: DateTime(1999, 7, 10),
            goal: 'Improve stamina',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('settings-stat-height-add')), findsNothing);
      expect(find.byKey(const ValueKey('settings-stat-weight-add')), findsNothing);
      expect(find.byKey(const ValueKey('settings-stat-goal-add')), findsNothing);
      expect(find.text('165 cm'), findsOneWidget);
      expect(find.text('62 kg'), findsOneWidget);
      expect(find.text('Improve stamina'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('settings-profile-completion-banner')),
        findsNothing,
      );
    });

    testWidgets('hides body-stats row for trainer role', (tester) async {
      await tester.pumpWidget(buildSettingsForRole('trainer'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('settings-body-stats-row')), findsNothing);
      expect(find.byKey(const ValueKey('settings-my-profile-tile')), findsOneWidget);
    });

    testWidgets(
        'renders cleanly across 390px, 600px, and 1200px in EN/AR light/dark up to 1.5x scale with reduced motion',
        (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const cases = <(double, Locale, ThemeMode, double, bool)>[
        (390, Locale('en'), ThemeMode.light, 1.0, false),
        (390, Locale('ar'), ThemeMode.dark, 1.5, true),
        (600, Locale('ar'), ThemeMode.light, 1.3, false),
        (1200, Locale('en'), ThemeMode.dark, 1.2, false),
        (1200, Locale('ar'), ThemeMode.light, 1.5, true),
      ];

      for (final (width, locale, mode, scale, reduced) in cases) {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          buildSettingsForRole(
            'trainee',
            bodyData: TraineePersonalData(
              heightCm: 175,
              weightKg: 74,
              goal: locale.languageCode == 'ar' ? 'بناء العضلات' : 'Build muscle',
            ),
            locale: locale,
            themeMode: mode,
            textScale: scale,
            disableAnimations: reduced,
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: 'Overflow at width=$width locale=$locale mode=$mode scale=$scale',
        );

        if (width >= 900) {
          expect(
            find.byKey(const ValueKey('settings-two-column-layout')),
            findsOneWidget,
          );
        } else {
          expect(
            find.byKey(const ValueKey('settings-single-column-layout')),
            findsOneWidget,
          );
        }
      }
    });

    testWidgets(
        'legacy /settings/personal-data redirects to /settings/profile and imperative URL reflection is enabled',
        (tester) async {
      final user = _MockUser();
      final session = _MockSession();
      when(() => user.id).thenReturn('trainee-1');
      when(() => user.email).thenReturn('t@gym.test');
      when(() => user.isAnonymous).thenReturn(false);
      when(() => user.appMetadata).thenReturn(const {});
      when(() => user.userMetadata).thenReturn(const {});
      when(() => session.user).thenReturn(user);
      when(() => authService.currentUser).thenReturn(user);
      when(() => authService.currentSession).thenReturn(session);
      when(() => goTrueClient.currentUser).thenReturn(user);

      final accountRepo = _FakeProfileInfoRepo();
      final bodyRepo = _FakePersonalDataRepo();

      late GoRouter router;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authServiceProvider.overrideWithValue(authService),
            supabaseClientProvider.overrideWithValue(supabaseClient),
            traineePersonalDataRepositoryProvider.overrideWithValue(bodyRepo),
            profileInformationRepositoryProvider.overrideWithValue(accountRepo),
            appPreferencesProvider.overrideWith(
              (_) => AppPreferencesController(box, supabaseClient),
            ),
            currentProfileProvider.overrideWith(
              (_) async => const {
                'id': 'trainee-1',
                'email': 't@gym.test',
                'full_name': 'Ali',
                'role': 'trainee',
                'is_active': true,
              },
            ),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              final notifier = RouterRefreshNotifier(ref);
              router = createAppGoRouter(
                ref: ref,
                refreshListenable: notifier,
                initialLocation: AppRoutes.editPersonalData,
              );
              return MaterialApp.router(
                routerConfig: router,
                supportedLocales: AppLocalizations.supportedLocales,
                localizationsDelegates: const [
                  AppLocalizations.delegate,
                  ...GlobalMaterialLocalizations.delegates,
                ],
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(GoRouter.optionURLReflectsImperativeAPIs, isTrue);
      expect(router.routeInformationProvider.value.uri.path, AppRoutes.profile);
      expect(find.byType(ProfilePage), findsOneWidget);
    });
  });
}
