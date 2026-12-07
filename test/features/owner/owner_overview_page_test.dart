import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/owner/data/owner_dashboard_service.dart';
import 'package:gym_genie/features/owner/presentation/pages/owner_overview_page.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

void main() {
  testWidgets('owner overview uses actual summary values and quick actions',
      (tester) async {
    final source = _FakeDashboardSource(_summary());
    final selections = <int>[];
    await tester.pumpWidget(_harness(
      source,
      const Locale('en'),
      ThemeMode.light,
      (index) => selections.add(index),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Total trainers'), findsOneWidget);
    expect(find.text('Total trainees'), findsOneWidget);
    expect(find.text('Paused subscriptions'), findsOneWidget);
    expect(find.text('3 of 4'), findsOneWidget);
    expect(find.text('2'), findsWidgets);
    expect(Directionality.of(tester.element(find.text('Gym at a glance'))),
        TextDirection.ltr);
    expect(Theme.of(tester.element(find.text('Gym at a glance'))).brightness,
        Brightness.light);
    await tester.scrollUntilVisible(find.text('Recent registrations'), 260,
        scrollable: find.byType(Scrollable).first);
    await tester.scrollUntilVisible(find.text('Mina Coach'), 180,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Alex Owner'), findsOneWidget);
    expect(find.text('Mina Coach'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Manage trainees'), 260,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Manage trainees'));
    expect(selections, [2]);
    expect(source.calls, 1);
  });

  testWidgets('owner overview renders in Arabic RTL and dark theme',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_harness(
      _FakeDashboardSource(_summary()),
      const Locale('ar'),
      ThemeMode.dark,
      (_) {},
    ));
    await tester.pumpAndSettle();
    expect(find.text('لمحة عن النادي'), findsOneWidget);
    expect(Directionality.of(tester.element(find.text('لمحة عن النادي'))),
        TextDirection.rtl);
    expect(Theme.of(tester.element(find.text('لمحة عن النادي'))).brightness,
        Brightness.dark);
    expect(tester.takeException(), isNull);
  });
}

OwnerDashboardSummary _summary() => OwnerDashboardSummary(
      totalTrainers: 4,
      activeTrainers: 3,
      totalTrainees: 12,
      activeTrainees: 9,
      activeSubscriptions: 8,
      pausedSubscriptions: 2,
      expiredSubscriptions: 1,
      expiringSoon: 3,
      recentRegistrations: [
        OwnerRecentRegistration(
          id: 'trainer-1',
          name: 'Mina Coach',
          role: 'trainer',
          createdAt: DateTime(2026, 10, 25),
        ),
        OwnerRecentRegistration(
          id: 'trainee-1',
          name: 'Alex Owner',
          role: 'trainee',
          createdAt: DateTime(2026, 10, 22),
        ),
      ],
    );

Widget _harness(
  OwnerDashboardDataSource source,
  Locale locale,
  ThemeMode themeMode,
  ValueChanged<int> onSelect,
) =>
    ProviderScope(
      overrides: [ownerDashboardDataSourceProvider.overrideWithValue(source)],
      child: MaterialApp(
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: themeMode,
        home: Scaffold(
          body:
              OwnerOverviewPage(displayName: 'Alex Owner', onSelect: onSelect),
        ),
      ),
    );

class _FakeDashboardSource implements OwnerDashboardDataSource {
  _FakeDashboardSource(this.summary);
  final OwnerDashboardSummary summary;
  int calls = 0;

  @override
  Future<OwnerDashboardSummary> loadSummary() {
    calls++;
    return Future.value(summary);
  }
}
