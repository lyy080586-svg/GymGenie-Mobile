import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/auth/profile_provider.dart';
import 'package:gym_genie/core/errors/app_exceptions.dart';
import 'package:gym_genie/core/preferences/app_preferences.dart';
import 'package:gym_genie/core/router/app_router.dart';
import 'package:gym_genie/core/services/auth_service.dart';
import 'package:gym_genie/core/services/supabase_client_provider.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/settings/data/trainee_personal_data_service.dart';
import 'package:gym_genie/features/settings/presentation/pages/edit_personal_data_page.dart';
import 'package:gym_genie/features/settings/presentation/pages/settings_page.dart';
import 'package:gym_genie/l10n/app_localizations.dart';
import 'package:hive/hive.dart';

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

class _MockBox extends Mock implements Box<String> {}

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

  group('EditPersonalDataPage widget behavior', () {
    Widget buildEditPage({
      required TraineePersonalDataRepository repo,
      Locale locale = const Locale('en'),
      ThemeMode themeMode = ThemeMode.light,
      double textScale = 1.0,
    }) {
      return ProviderScope(
        overrides: [
          traineePersonalDataRepositoryProvider.overrideWithValue(repo),
          currentProfileProvider.overrideWith(
            (ref) async => {
              'id': 'trainee-1',
              'email': 't@gym.test',
              'full_name': 'Ali Trainee',
              'role': 'trainee',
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
          home: const EditPersonalDataPage(),
        ),
      );
    }

    testWidgets('prefills existing values, validates ranges, and saves updates',
        (tester) async {
      final repo = _FakePersonalDataRepo(
        initial: TraineePersonalData(
          heightCm: 175.5,
          weightKg: 78,
          dateOfBirth: DateTime(1996, 5, 14),
          goal: 'Build lean muscle',
          medicalNotes: 'Mild knee discomfort',
        ),
      );

      await tester.pumpWidget(buildEditPage(repo: repo));
      await tester.pumpAndSettle();

      expect(find.text('175.5'), findsOneWidget);
      expect(find.text('78'), findsOneWidget);
      expect(find.text('1996-05-14'), findsOneWidget);
      expect(find.text('Build lean muscle'), findsOneWidget);
      expect(find.text('Mild knee discomfort'), findsOneWidget);

      // Invalid height is rejected before saving.
      await tester.enterText(
        find.byKey(const ValueKey('personal-data-height-field')),
        '85',
      );
      final saveButton = find.byKey(const ValueKey('personal-data-save-button'));
      await tester.ensureVisible(saveButton);
      await tester.tap(saveButton);
      await tester.pumpAndSettle();
      expect(find.text('Height must be between 100 and 250 cm.'), findsOneWidget);
      expect(repo.saveCalls, 0);

      // Valid edits save cleanly.
      await tester.enterText(
        find.byKey(const ValueKey('personal-data-height-field')),
        '180.5',
      );
      await tester.enterText(
        find.byKey(const ValueKey('personal-data-weight-field')),
        '82.25',
      );
      await tester.ensureVisible(saveButton);
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(repo.saveCalls, 1);
      expect(repo.lastSaved?.heightCm, 180.5);
      expect(repo.lastSaved?.weightKg, 82.25);
      expect(find.text('Personal data updated successfully.'), findsOneWidget);
    });

    testWidgets('shows Retry on load failure and recovers after retry',
        (tester) async {
      final repo = _FakePersonalDataRepo(
        initial: const TraineePersonalData(heightCm: 170, weightKg: 70),
        loadError: const NetworkException(),
      );

      await tester.pumpWidget(buildEditPage(repo: repo));
      await tester.pumpAndSettle();

      expect(find.text('Could not load personal data'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      repo.loadError = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(repo.fetchCalls, 2);
      expect(find.text('170'), findsOneWidget);
    });

    testWidgets('shows inline error with Retry on save failure without losing edits',
        (tester) async {
      final repo = _FakePersonalDataRepo(
        initial: const TraineePersonalData(heightCm: 170, weightKg: 70),
        saveError: const NetworkException(),
      );

      await tester.pumpWidget(buildEditPage(repo: repo));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('personal-data-weight-field')),
        '73.5',
      );
      final saveButton = find.byKey(const ValueKey('personal-data-save-button'));
      await tester.ensureVisible(saveButton);
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('personal-data-save-error')),
        findsOneWidget,
      );
      expect(find.text('73.5'), findsOneWidget);

      repo.saveError = null;
      final retryButton = find.text('Retry');
      await tester.ensureVisible(retryButton);
      await tester.tap(retryButton);
      await tester.pumpAndSettle();

      expect(repo.saveCalls, 2);
      expect(repo.lastSaved?.weightKg, 73.5);
    });

    testWidgets('prompts unsaved-changes confirmation when backing out with edits',
        (tester) async {
      final repo = _FakePersonalDataRepo(
        initial: const TraineePersonalData(heightCm: 170, weightKg: 70),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            traineePersonalDataRepositoryProvider.overrideWithValue(repo),
            currentProfileProvider.overrideWith(
              (ref) async => {
                'id': 'trainee-1',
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
                        builder: (_) => const EditPersonalDataPage(),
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

      final repo = _FakePersonalDataRepo(
        initial: const TraineePersonalData(heightCm: 176, weightKg: 74.5),
      );

      await tester.pumpWidget(
        buildEditPage(
          repo: repo,
          locale: const Locale('ar'),
          themeMode: ThemeMode.dark,
          textScale: 1.3,
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  });

  group('SettingsPage trainee personal data entry visibility', () {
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
      when(() => box.get(any())).thenReturn(null);
      when(() => box.put(any(), any())).thenAnswer((_) async {});
    });

    tearDown(() async {
      await authStream.close();
    });

    Widget buildSettingsForRole(String role) {
      return ProviderScope(
        overrides: [
          authServiceProvider.overrideWithValue(authService),
          supabaseClientProvider.overrideWithValue(supabaseClient),
          appPreferencesProvider.overrideWith(
            (_) => AppPreferencesController(box, supabaseClient),
          ),
          currentProfileProvider.overrideWith(
            (ref) async => {
              'id': 'u-1',
              'email': 'u@gym.test',
              'full_name': 'Test User',
              'role': role,
              'is_active': true,
            },
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.lightThemeFor(const Locale('en')),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          routes: {
            AppRoutes.editPersonalData: (_) =>
                const Scaffold(body: Text('Personal Data Marker')),
          },
          home: const SettingsPage(),
        ),
      );
    }

    testWidgets('shows Edit personal data tile only for trainee role',
        (tester) async {
      await tester.pumpWidget(buildSettingsForRole('trainee'));
      await tester.pumpAndSettle();

      final tile =
          find.byKey(const ValueKey('settings-edit-personal-data-tile'));
      expect(tile, findsOneWidget);

      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(find.text('Personal Data Marker'), findsOneWidget);
    });

    testWidgets('hides Edit personal data tile for trainer role',
        (tester) async {
      await tester.pumpWidget(buildSettingsForRole('trainer'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('settings-edit-personal-data-tile')),
        findsNothing,
      );
    });
  });
}
