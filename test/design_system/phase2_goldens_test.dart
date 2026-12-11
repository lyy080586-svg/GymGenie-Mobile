import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_genie/core/design_system/gallery/component_gallery_page.dart';
import 'package:gym_genie/core/router/go_router_provider.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/home/presentation/widgets/role_app_shell.dart';
import 'package:gym_genie/features/owner/data/owner_dashboard_service.dart';
import 'package:gym_genie/features/owner/presentation/pages/owner_overview_page.dart';
import 'package:gym_genie/features/trainee/data/trainee_plan_service.dart';
import 'package:gym_genie/features/trainee/presentation/pages/trainee_foundation_page.dart';
import 'package:gym_genie/features/trainer/presentation/pages/trainer_today_page.dart';
import 'package:gym_genie/l10n/app_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';

final DateTime _fixedDate = DateTime(2026, 12, 11);

bool _fontsLoaded = false;

Future<void> _loadRealFonts() async {
  if (_fontsLoaded) return;
  await initializeDateFormatting('en');
  await initializeDateFormatting('ar');

  Future<void> loadFamily(String family, List<String> paths) async {
    final loader = FontLoader(family);
    for (final path in paths) {
      final bytes = File(path).readAsBytesSync();
      loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }

  await loadFamily('Inter', const [
    'assets/fonts/Inter-Regular.ttf',
    'assets/fonts/Inter-Medium.ttf',
    'assets/fonts/Inter-SemiBold.ttf',
    'assets/fonts/Inter-Bold.ttf',
  ]);
  await loadFamily('NotoSansArabic', const [
    'assets/fonts/NotoSansArabic-Regular.ttf',
    'assets/fonts/NotoSansArabic-Medium.ttf',
    'assets/fonts/NotoSansArabic-SemiBold.ttf',
    'assets/fonts/NotoSansArabic-Bold.ttf',
  ]);

  final materialIconsFile = _findMaterialIconsFont();
  if (materialIconsFile != null) {
    final loader = FontLoader('MaterialIcons');
    final bytes = materialIconsFile.readAsBytesSync();
    loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
    await loader.load();
  }

  _fontsLoaded = true;
}

File? _findMaterialIconsFont() {
  final envRoot = Platform.environment['FLUTTER_ROOT'];
  if (envRoot != null && envRoot.isNotEmpty) {
    for (final candidate in [
      '$envRoot/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
      '$envRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    ]) {
      final file = File(candidate);
      if (file.existsSync()) return file;
    }
  }

  var dir = File(Platform.resolvedExecutable).parent;
  for (var i = 0; i < 8; i++) {
    for (final rel in const [
      'artifacts/material_fonts/materialicons-regular.otf',
      'artifacts/material_fonts/MaterialIcons-Regular.otf',
      'bin/cache/artifacts/material_fonts/materialicons-regular.otf',
    ]) {
      final file = File('${dir.path}${Platform.pathSeparator}$rel');
      if (file.existsSync()) return file;
    }
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  return null;
}

class _GoldenOwnerSource implements OwnerDashboardDataSource {
  _GoldenOwnerSource({required this.isArabic});
  final bool isArabic;

  @override
  Future<OwnerDashboardSummary> loadSummary() async => OwnerDashboardSummary(
        totalTrainers: 8,
        activeTrainers: 7,
        totalTrainees: 64,
        activeTrainees: 56,
        activeSubscriptions: 52,
        pausedSubscriptions: 4,
        expiredSubscriptions: 3,
        expiringSoon: 5,
        recentRegistrations: [
          OwnerRecentRegistration(
            id: 'r-1',
            name: isArabic ? 'نادية حسن' : 'Nadia Hassan',
            role: 'trainer',
            createdAt: DateTime(2026, 12, 9),
          ),
          OwnerRecentRegistration(
            id: 'r-2',
            name: isArabic ? 'كريم منصور' : 'Karim Mansour',
            role: 'trainee',
            createdAt: DateTime(2026, 12, 8),
          ),
        ],
      );
}

class _GoldenTrainerSource implements TrainerTodayDataSource {
  _GoldenTrainerSource({required this.isArabic});
  final bool isArabic;

  @override
  Future<List<Map<String, dynamic>>> loadAssignedTrainees() async => [
        {
          'id': 't-1',
          'full_name': isArabic ? 'عمر السيد' : 'Omar El-Sayed',
          'email': 'omar@gymgenie.app',
          'is_active': true,
        },
        {
          'id': 't-2',
          'full_name': isArabic ? 'سارة محمود' : 'Sara Mahmoud',
          'email': 'sara@gymgenie.app',
          'is_active': true,
        },
        {
          'id': 't-3',
          'full_name': isArabic ? 'يوسف عادل' : 'Youssef Adel',
          'email': 'youssef@gymgenie.app',
          'is_active': false,
        },
      ];
}

class _GoldenTraineeSource implements TraineePlansReader {
  _GoldenTraineeSource({required this.isArabic});
  final bool isArabic;

  @override
  Future<List<Map<String, dynamic>>> workoutPlans() async => [
        {
          'name': isArabic ? 'برنامج القوة الأسبوعي' : 'Strength Foundations',
          'duration_type': 'weekly',
          'workout_days': [
            {
              'name': isArabic ? 'الجزء العلوي — دفع' : 'Upper Body Push',
              'day_of_week': _fixedDate.weekday % 7,
              'sort_order': 0,
              'workout_plan_exercises': [
                {
                  'sets': 4,
                  'repetitions': 8,
                  'exercise': {
                    'name': isArabic ? 'ضغط صدر بالبار' : 'Barbell Bench Press',
                  },
                },
                {
                  'sets': 3,
                  'repetitions': 10,
                  'exercise': {
                    'name': isArabic ? 'ضغط كتف بالدمبل' : 'Incline Dumbbell Press',
                  },
                },
                {
                  'sets': 3,
                  'repetitions': 12,
                  'exercise': {
                    'name': isArabic ? 'ترايسبس بالحبل' : 'Cable Triceps Pushdown',
                  },
                },
              ],
            },
          ],
        },
      ];

  @override
  Future<List<Map<String, dynamic>>> nutritionPlans() async => [
        {
          'name': isArabic ? 'خطة التغذية المتوازنة' : 'Balanced Performance Plan',
          'daily_calorie_target': 2350,
          'daily_protein_target': 155,
          'daily_carbs_target': 260,
          'diet_plan_meals': const [],
        },
      ];
}

Widget _shellFrame({
  required List<RoleTabSpec> tabs,
  required Widget body,
}) {
  return Builder(
    builder: (context) {
      final l10n = context.l10n;
      return Scaffold(
        appBar: AppBar(
          title: Text(l10n.text(tabs.first.labelKey)),
          actions: [
            IconButton(
              tooltip: l10n.text('Settings'),
              icon: const Icon(Icons.settings_outlined),
              onPressed: () {},
            ),
            SizedBox(width: context.tokens.spacingSm),
          ],
        ),
        body: SafeArea(child: body),
        bottomNavigationBar: NavigationBar(
          selectedIndex: 0,
          onDestinationSelected: (_) {},
          destinations: [
            for (final tab in tabs)
              NavigationDestination(
                icon: Icon(tab.icon),
                selectedIcon: Icon(tab.selectedIcon),
                label: l10n.text(tab.labelKey),
              ),
          ],
        ),
      );
    },
  );
}

Widget _goldenApp({
  required Locale locale,
  required ThemeMode themeMode,
  required Widget home,
  List<Override> overrides = const [],
  double textScale = 1.0,
}) {
  return ProviderScope(
    key: UniqueKey(),
    overrides: overrides,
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
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: home,
    ),
  );
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _loadRealFonts();
  });

  const themes = <(String, ThemeMode)>[
    ('light', ThemeMode.light),
    ('dark', ThemeMode.dark),
  ];
  const locales = <(String, Locale)>[
    ('en', Locale('en')),
    ('ar', Locale('ar')),
  ];

  group('Phase 2 visual goldens (real Inter + NotoSansArabic + MaterialIcons)', () {
    for (final (themeKey, themeMode) in themes) {
      for (final (langKey, locale) in locales) {
        final isArabic = langKey == 'ar';

        testWidgets('gallery_${themeKey}_$langKey', (tester) async {
          tester.view.physicalSize = const Size(412, 2300);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          await tester.pumpWidget(
            _goldenApp(
              locale: locale,
              themeMode: themeMode,
              home: const ComponentGalleryPage(),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));

          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile('goldens/gallery_${themeKey}_$langKey.png'),
          );
        });

        testWidgets('owner_sample_${themeKey}_$langKey', (tester) async {
          tester.view.physicalSize = const Size(390, 1260);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          await tester.pumpWidget(
            _goldenApp(
              locale: locale,
              themeMode: themeMode,
              overrides: [
                ownerDashboardDataSourceProvider.overrideWithValue(
                  _GoldenOwnerSource(isArabic: isArabic),
                ),
              ],
              home: _shellFrame(
                tabs: ownerTabs,
                body: OwnerOverviewPage(
                  displayName: isArabic ? 'أحمد مالك النادي' : 'Ahmed Owner',
                  onSelect: (_) {},
                  onReviewSubscriptions: () {},
                  nowOverride: _fixedDate,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile('goldens/owner_sample_${themeKey}_$langKey.png'),
          );
        });

        testWidgets('trainer_sample_${themeKey}_$langKey', (tester) async {
          tester.view.physicalSize = const Size(390, 920);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          await tester.pumpWidget(
            _goldenApp(
              locale: locale,
              themeMode: themeMode,
              overrides: [
                trainerTodayDataSourceProvider.overrideWithValue(
                  _GoldenTrainerSource(isArabic: isArabic),
                ),
              ],
              home: _shellFrame(
                tabs: trainerTabs,
                body: TrainerTodayPage(
                  displayName: isArabic ? 'مينا المدرب' : 'Mina Coach',
                  onOpenTrainees: () {},
                  onOpenPlans: () {},
                  onOpenChat: () {},
                  nowOverride: _fixedDate,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile('goldens/trainer_sample_${themeKey}_$langKey.png'),
          );
        });

        testWidgets('trainee_sample_${themeKey}_$langKey', (tester) async {
          tester.view.physicalSize = const Size(390, 960);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          await tester.pumpWidget(
            _goldenApp(
              locale: locale,
              themeMode: themeMode,
              overrides: [
                traineePlansReaderProvider.overrideWithValue(
                  _GoldenTraineeSource(isArabic: isArabic),
                ),
              ],
              home: _shellFrame(
                tabs: traineeTabs,
                body: TraineeFoundationPage(
                  section: 0,
                  nowOverride: _fixedDate,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile('goldens/trainee_sample_${themeKey}_$langKey.png'),
          );
        });
      }
    }
  });

  testWidgets('all 3 role sample screens render at 320dp and 1.3x scale without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(320, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final (langKey, locale) in locales) {
      final isArabic = langKey == 'ar';

      await tester.pumpWidget(
        _goldenApp(
          locale: locale,
          themeMode: ThemeMode.light,
          textScale: 1.3,
          overrides: [
            ownerDashboardDataSourceProvider.overrideWithValue(
              _GoldenOwnerSource(isArabic: isArabic),
            ),
          ],
          home: _shellFrame(
            tabs: ownerTabs,
            body: OwnerOverviewPage(
              displayName: isArabic ? 'أحمد مالك النادي' : 'Ahmed Owner',
              onSelect: (_) {},
              nowOverride: _fixedDate,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        _goldenApp(
          locale: locale,
          themeMode: ThemeMode.dark,
          textScale: 1.3,
          overrides: [
            trainerTodayDataSourceProvider.overrideWithValue(
              _GoldenTrainerSource(isArabic: isArabic),
            ),
          ],
          home: _shellFrame(
            tabs: trainerTabs,
            body: TrainerTodayPage(
              displayName: isArabic ? 'مينا المدرب' : 'Mina Coach',
              onOpenTrainees: () {},
              onOpenPlans: () {},
              nowOverride: _fixedDate,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        _goldenApp(
          locale: locale,
          themeMode: ThemeMode.light,
          textScale: 1.3,
          overrides: [
            traineePlansReaderProvider.overrideWithValue(
              _GoldenTraineeSource(isArabic: isArabic),
            ),
          ],
          home: _shellFrame(
            tabs: traineeTabs,
            body: TraineeFoundationPage(
              section: 0,
              nowOverride: _fixedDate,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
}
