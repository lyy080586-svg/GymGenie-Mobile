import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/owner/data/owner_dashboard_service.dart';
import 'package:gym_genie/features/owner/presentation/pages/owner_overview_page.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

void main() {
  testWidgets('overview displays loading then a retryable error state',
      (tester) async {
    final pending = Completer<OwnerDashboardSummary>();
    final source = _PendingDashboardSource(pending.future);
    await tester.pumpWidget(ProviderScope(
      overrides: [ownerDashboardDataSourceProvider.overrideWithValue(source)],
      child: MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: OwnerOverviewPage(displayName: 'Alex', onSelect: (_) {}),
        ),
      ),
    ));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    pending.completeError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(find.text('Overview could not be loaded.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });
}

class _PendingDashboardSource implements OwnerDashboardDataSource {
  const _PendingDashboardSource(this.future);
  final Future<OwnerDashboardSummary> future;

  @override
  Future<OwnerDashboardSummary> loadSummary() => future;
}
