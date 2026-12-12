import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/design_system/gallery/component_gallery_page.dart';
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

    testWidgets('ComponentGalleryPage renders without overflow at 320dp and 1.3x scale (EN & AR)',
        (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final locale in const [Locale('en'), Locale('ar')]) {
        for (final mode in const [ThemeMode.light, ThemeMode.dark]) {
          await tester.pumpWidget(
            _wrap(
              locale: locale,
              themeMode: mode,
              textScale: 1.3,
              child: const ComponentGalleryPage(),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));
          expect(
            tester.takeException(),
            isNull,
            reason: 'Overflow or exception in $locale / $mode at 320dp 1.3x',
          );
        }
      }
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
        'ComponentGalleryPage shows real active-theme hexes, contrast ratios, and full-width scroll at 1280x900',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // Light mode: Surface variant is #F1F5F9.
      await tester.pumpWidget(
        _wrap(
          locale: const Locale('en'),
          themeMode: ThemeMode.light,
          child: const ComponentGalleryPage(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.textContaining('#F1F5F9'), findsOneWidget);
      expect(find.textContaining(':1'), findsWidgets);

      // Scrollable spans full 1280dp viewport while inner GgCard is <= 840dp.
      final scrollableSize = tester.getSize(find.byType(ListView));
      expect(scrollableSize.width, 1280);
      final cardSize = tester.getSize(find.byType(GgCard).first);
      expect(cardSize.width, lessThanOrEqualTo(840));

      // Dark mode Arabic RTL: Surface variant switches to #1E293B (not #F1F5F9).
      await tester.pumpWidget(
        KeyedSubtree(
          key: const ValueKey('dark-ar-gallery'),
          child: _wrap(
            locale: const Locale('ar'),
            themeMode: ThemeMode.dark,
            child: const ComponentGalleryPage(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.textContaining('#1E293B'), findsOneWidget);
      expect(find.textContaining('#F1F5F9'), findsNothing);
      expect(tester.getSize(find.byType(ListView)).width, 1280);
      expect(tester.getSize(find.byType(GgCard).first).width, lessThanOrEqualTo(840));
    });
  });
}
