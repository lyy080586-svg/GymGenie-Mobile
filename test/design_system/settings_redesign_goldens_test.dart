import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/auth/profile_provider.dart';
import 'package:gym_genie/core/auth/session_cleanup.dart';
import 'package:gym_genie/core/preferences/app_preferences.dart';
import 'package:gym_genie/core/services/auth_service.dart';
import 'package:gym_genie/core/services/supabase_client_provider.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/settings/data/trainee_personal_data_service.dart';
import 'package:gym_genie/features/settings/presentation/pages/settings_page.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

import '../helpers/golden_helpers.dart';

class _MockAuthService extends Mock implements AuthService {}

class _MockSupabaseClient extends Mock implements sb.SupabaseClient {}

class _MockGoTrueClient extends Mock implements sb.GoTrueClient {}

class _MockBox extends Mock implements Box<String> {}

class _NoopCacheCleaner implements SessionImageCacheCleaner {
  @override
  Future<void> clearAll() async {}
}

void main() {
  late StreamController<sb.AuthState> authStream;
  late _MockAuthService authService;
  late _MockSupabaseClient supabaseClient;
  late _MockGoTrueClient goTrueClient;
  late _MockBox box;

  setUpAll(() async {
    await loadRealGoldenFonts();
  });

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

  Widget buildApp({
    required Locale locale,
    required ThemeMode themeMode,
    required TraineePersonalData bodyData,
    String? phone,
    bool hasAvatar = false,
  }) {
    final lang = locale.languageCode;
    final themeStr = switch (themeMode) {
      ThemeMode.dark => 'dark',
      ThemeMode.light => 'light',
      ThemeMode.system => 'system',
    };
    when(() => box.get('app_language')).thenReturn(lang);
    when(() => box.get('app_theme')).thenReturn(themeStr);

    return ProviderScope(
      key: UniqueKey(),
      overrides: [
        authServiceProvider.overrideWithValue(authService),
        supabaseClientProvider.overrideWithValue(supabaseClient),
        sessionImageCacheCleanerProvider.overrideWithValue(_NoopCacheCleaner()),
        appPreferencesProvider.overrideWith(
          (_) => AppPreferencesController(box, supabaseClient),
        ),
        traineePersonalDataProvider.overrideWith((_) async => bodyData),
        currentProfileProvider.overrideWith(
          (_) async => {
            'id': 'u-golden-1',
            'email': 'ali.trainee@gymgenie.app',
            'full_name': lang == 'ar' ? 'علي محمود' : 'Ali Mahmoud',
            'phone': phone,
            'avatar_url': hasAvatar ? '' : null,
            'role': 'trainee',
            'is_active': true,
          },
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: locale,
        theme: AppTheme.lightThemeFor(locale),
        darkTheme: AppTheme.darkThemeFor(locale),
        themeMode: themeMode,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: const SettingsPage(),
      ),
    );
  }

  group('Settings redesign goldens (390px, 600px, 1200px · EN/AR · Light/Dark)',
      () {
    testWidgets('settings_390_light_en (incomplete trainee profile)',
        (tester) async {
      tester.view.physicalSize = const Size(390, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        buildApp(
          locale: const Locale('en'),
          themeMode: ThemeMode.light,
          bodyData: const TraineePersonalData(heightCm: 165),
        ),
      );
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/settings_390_light_en.png'),
      );
    });

    testWidgets('settings_390_dark_ar (incomplete trainee profile, RTL)',
        (tester) async {
      tester.view.physicalSize = const Size(390, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        buildApp(
          locale: const Locale('ar'),
          themeMode: ThemeMode.dark,
          bodyData: const TraineePersonalData(heightCm: 165),
        ),
      );
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/settings_390_dark_ar.png'),
      );
    });

    testWidgets('settings_600_light_ar (complete body stats, RTL)',
        (tester) async {
      tester.view.physicalSize = const Size(600, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        buildApp(
          locale: const Locale('ar'),
          themeMode: ThemeMode.light,
          phone: '+201001234567',
          bodyData: TraineePersonalData(
            heightCm: 178,
            weightKg: 76.5,
            dateOfBirth: DateTime(1998, 4, 12),
            goal: 'بناء العضلات',
          ),
        ),
      );
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/settings_600_light_ar.png'),
      );
    });

    testWidgets('settings_1200_dark_en (two-column wide layout)',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        buildApp(
          locale: const Locale('en'),
          themeMode: ThemeMode.dark,
          bodyData: const TraineePersonalData(
            heightCm: 178,
            weightKg: 76.5,
            goal: 'Build lean muscle',
          ),
        ),
      );
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/settings_1200_dark_en.png'),
      );
    });

    testWidgets('settings_1200_light_ar (two-column wide layout, RTL)',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        buildApp(
          locale: const Locale('ar'),
          themeMode: ThemeMode.light,
          bodyData: const TraineePersonalData(
            heightCm: 178,
            weightKg: 76.5,
            goal: 'بناء العضلات',
          ),
        ),
      );
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/settings_1200_light_ar.png'),
      );
    });
  });
}
