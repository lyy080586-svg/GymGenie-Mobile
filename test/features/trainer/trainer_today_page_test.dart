import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainer/presentation/pages/trainer_today_page.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class _FakeTrainerTodaySource implements TrainerTodayDataSource {
  _FakeTrainerTodaySource(this.handler);
  final Future<List<Map<String, dynamic>>> Function() handler;
  int calls = 0;

  @override
  Future<List<Map<String, dynamic>>> loadAssignedTrainees() {
    calls++;
    return handler();
  }
}

Widget _harness({
  required TrainerTodayDataSource source,
  Locale locale = const Locale('en'),
  ThemeMode themeMode = ThemeMode.light,
  double textScale = 1.0,
  VoidCallback? onOpenPlans,
  VoidCallback? onOpenTrainees,
}) {
  return ProviderScope(
    overrides: [trainerTodayDataSourceProvider.overrideWithValue(source)],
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
      home: Scaffold(
        body: TrainerTodayPage(
          displayName: 'Mina Coach',
          onOpenPlans: onOpenPlans,
          onOpenTrainees: onOpenTrainees,
          nowOverride: DateTime(2026, 12, 11),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('displays loading state then assigned trainees and active counts',
      (tester) async {
    final completer = Completer<List<Map<String, dynamic>>>();
    var openedPlans = 0;

    await tester.pumpWidget(
      _harness(
        source: _FakeTrainerTodaySource(() => completer.future),
        onOpenPlans: () => openedPlans++,
      ),
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    completer.complete(const [
      {
        'id': '1',
        'full_name': 'Omar Trainee',
        'email': 'omar@gym.test',
        'is_active': true,
      },
      {
        'id': '2',
        'full_name': 'Laila Member',
        'email': 'laila@gym.test',
        'is_active': false,
      },
    ]);
    await tester.pumpAndSettle();

    expect(find.text('Omar Trainee'), findsOneWidget);
    expect(find.text('Laila Member'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);

    await tester.tap(find.text('Build or update plan'));
    await tester.pump();
    expect(openedPlans, 1);
  });

  testWidgets('renders empty state when no trainees are assigned',
      (tester) async {
    await tester.pumpWidget(
      _harness(source: _FakeTrainerTodaySource(() async => const [])),
    );
    await tester.pumpAndSettle();

    expect(find.text('No trainees are assigned to you yet.'), findsOneWidget);
  });

  testWidgets('renders retryable error state and reloads', (tester) async {
    var attempts = 0;
    final source = _FakeTrainerTodaySource(() async {
      attempts++;
      if (attempts == 1) throw StateError('offline');
      return const [
        {
          'id': '1',
          'full_name': 'Omar Trainee',
          'email': 'omar@gym.test',
          'is_active': true,
        },
      ];
    });

    await tester.pumpWidget(_harness(source: source));
    await tester.pumpAndSettle();

    expect(find.text('Could not load your trainees.'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(find.text('Omar Trainee'), findsOneWidget);
    expect(source.calls, 2);
  });

  testWidgets('renders in Arabic RTL dark theme at 320dp and 1.3x text scale without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _harness(
        locale: const Locale('ar'),
        themeMode: ThemeMode.dark,
        textScale: 1.3,
        source: _FakeTrainerTodaySource(() async => const [
              {
                'id': '1',
                'full_name': 'عمر المتدرب',
                'email': 'omar@gym.test',
                'is_active': true,
              },
            ]),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('نظرة عامة على التدريب'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.text('نظرة عامة على التدريب'))),
      TextDirection.rtl,
    );
    expect(tester.takeException(), isNull);
  });
}
