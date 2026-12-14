import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

Widget _wrap({
  required Widget child,
  Locale locale = const Locale('en'),
  ThemeMode themeMode = ThemeMode.light,
  double textScale = 1.0,
}) {
  return MaterialApp(
    locale: locale,
    theme: AppTheme.lightThemeFor(locale),
    darkTheme: AppTheme.darkThemeFor(locale),
    themeMode: themeMode,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    builder: (context, widget) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
      ),
      child: widget!,
    ),
    home: child,
  );
}

void main() {
  group('Shared design system components', () {
    testWidgets('GgButton enforces >= 48dp height and blocks taps while loading',
        (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _wrap(
          child: GgScaffold(
            title: 'Buttons',
            body: Column(
              children: [
                GgButton(
                  label: 'Save',
                  onPressed: () => taps++,
                ),
                const SizedBox(height: 8),
                GgButton(
                  label: 'Busy',
                  isLoading: true,
                  onPressed: () => taps++,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final saveSize = tester.getSize(find.widgetWithText(FilledButton, 'Save'));
      expect(saveSize.height, greaterThanOrEqualTo(48));

      await tester.tap(find.text('Save'));
      await tester.pump();
      expect(taps, 1);

      await tester.tap(find.byType(CircularProgressIndicator));
      await tester.pump();
      expect(taps, 1);

      // Loading button keeps its label visible and does not shrink to a dot.
      expect(find.text('Busy'), findsOneWidget);
      final busySize = tester.getSize(find.widgetWithText(FilledButton, 'Busy'));
      expect(busySize.width, greaterThan(80));
      expect(busySize.height, greaterThanOrEqualTo(48));
    });

    testWidgets('GgPasswordField toggles visibility with localized semantic label',
        (tester) async {
      final controller = TextEditingController(text: 'Secret123');
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _wrap(
          child: GgScaffold(
            title: 'Password',
            body: GgPasswordField(controller: controller),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('Show password'), findsOneWidget);
      await tester.tap(find.byTooltip('Show password'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Hide password'), findsOneWidget);
    });

    testWidgets('GgConfirmDialog and GgBottomSheet open and close cleanly',
        (tester) async {
      bool? confirmed;
      await tester.pumpWidget(
        _wrap(
          child: Builder(
            builder: (context) => GgScaffold(
              title: 'Overlays',
              body: Column(
                children: [
                  GgButton(
                    label: 'Show dialog',
                    onPressed: () async {
                      confirmed = await GgConfirmDialog.show(
                        context: context,
                        title: 'Delete item?',
                        message: 'This action cannot be undone.',
                        confirmLabel: 'Confirm',
                        isDestructive: true,
                      );
                    },
                  ),
                  GgButton(
                    label: 'Show sheet',
                    onPressed: () => GgBottomSheet.show<void>(
                      context: context,
                      title: 'Details',
                      child: const Text('Sheet content'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Show dialog'));
      await tester.pumpAndSettle();
      expect(find.text('Delete item?'), findsOneWidget);
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      expect(confirmed, isTrue);

      await tester.tap(find.text('Show sheet'));
      await tester.pumpAndSettle();
      expect(find.text('Sheet content'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Sheet content'), findsNothing);
    });

    test('en.json and ar.json have identical non-empty keys', () {
      final enMap = Map<String, dynamic>.from(
        jsonDecode(File('assets/l10n/en.json').readAsStringSync()) as Map,
      );
      final arMap = Map<String, dynamic>.from(
        jsonDecode(File('assets/l10n/ar.json').readAsStringSync()) as Map,
      );

      final missingInAr = enMap.keys.where((k) => !arMap.containsKey(k)).toList();
      expect(missingInAr, isEmpty, reason: 'Keys missing in ar.json: $missingInAr');

      for (final entry in arMap.entries) {
        expect(
          entry.value.toString().trim().isNotEmpty,
          isTrue,
          reason: 'Empty Arabic translation for key "${entry.key}"',
        );
      }
    });

    testWidgets(
        'GgScaffold with constrainBody: false keeps full-width scroll and constrains GgConstrainedContent to <= 840dp',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrap(
          locale: const Locale('en'),
          themeMode: ThemeMode.light,
          child: GgScaffold(
            title: 'Wide layout',
            constrainBody: false,
            body: ListView(
              children: const [
                GgConstrainedContent(
                  maxWidth: 840,
                  child: SizedBox(
                    width: double.infinity,
                    child: GgCard(child: Text('Card body')),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.getSize(find.byType(ListView)).width, 1280);
      expect(tester.getSize(find.byType(GgCard)).width, lessThanOrEqualTo(840));
    });
  });
}
