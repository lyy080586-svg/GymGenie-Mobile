import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_genie/core/preferences/app_preferences.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:hive/hive.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockBox extends Mock implements Box<String> {}

class _MockSupabaseClient extends Mock implements SupabaseClient {}

class _MockGoTrueClient extends Mock implements GoTrueClient {}

class _MockUser extends Mock implements User {}

class _FakePostgrestBuilder<T> extends Fake implements PostgrestFilterBuilder<T> {
  _FakePostgrestBuilder(this._result, {this.onExecute});

  final T _result;
  final VoidCallback? onExecute;

  @override
  PostgrestFilterBuilder<T> eq(String column, Object value) => this;

  @override
  PostgrestTransformBuilder<Map<String, dynamic>?> maybeSingle() =>
      _FakeTransformBuilder<Map<String, dynamic>?>(
        _result as Map<String, dynamic>?,
        onExecute: onExecute,
      );

  @override
  Future<R> then<R>(
    FutureOr<R> Function(T value) onValue, {
    Function? onError,
  }) {
    onExecute?.call();
    return Future<T>.value(_result).then(onValue, onError: onError);
  }
}

class _FakeTransformBuilder<T> extends Fake
    implements PostgrestTransformBuilder<T> {
  _FakeTransformBuilder(this._result, {this.onExecute});

  final T _result;
  final VoidCallback? onExecute;

  @override
  Future<R> then<R>(
    FutureOr<R> Function(T value) onValue, {
    Function? onError,
  }) {
    onExecute?.call();
    return Future<T>.value(_result).then(onValue, onError: onError);
  }
}

class _FakeQueryBuilder extends Fake implements SupabaseQueryBuilder {
  _FakeQueryBuilder({
    this.remoteRow,
    required this.upsertedPayloads,
  });

  final Map<String, dynamic>? remoteRow;
  final List<Map<String, dynamic>> upsertedPayloads;

  @override
  PostgrestFilterBuilder<List<Map<String, dynamic>>> select([
    String columns = '*',
  ]) {
    return _FakePostgrestBuilder<List<Map<String, dynamic>>>(const [])
      ..toString();
  }

  @override
  PostgrestFilterBuilder<dynamic> upsert(
    Object values, {
    String? onConflict,
    bool ignoreDuplicates = false,
    bool defaultToNull = true,
  }) {
    if (values is Map<String, dynamic>) {
      upsertedPayloads.add(Map<String, dynamic>.from(values));
    }
    return _FakePostgrestBuilder<dynamic>(null);
  }
}

class _SelectQueryBuilder extends _FakeQueryBuilder {
  _SelectQueryBuilder({
    super.remoteRow,
    required super.upsertedPayloads,
  });

  @override
  PostgrestFilterBuilder<List<Map<String, dynamic>>> select([
    String columns = '*',
  ]) {
    return _RowReturningFilterBuilder(remoteRow);
  }
}

class _RowReturningFilterBuilder extends Fake
    implements PostgrestFilterBuilder<List<Map<String, dynamic>>> {
  _RowReturningFilterBuilder(this._row);
  final Map<String, dynamic>? _row;

  @override
  PostgrestFilterBuilder<List<Map<String, dynamic>>> eq(
    String column,
    Object value,
  ) =>
      this;

  @override
  PostgrestTransformBuilder<Map<String, dynamic>?> maybeSingle() =>
      _FakeTransformBuilder<Map<String, dynamic>?>(_row);
}

double _contrastRatio(Color fg, Color bg) {
  final l1 = fg.computeLuminance();
  final l2 = bg.computeLuminance();
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('AppTheme & GymGenieTokens', () {
    test('removes fuchsia from primary UI tokens and gradients', () {
      const fuchsiaValues = <int>{
        0xFFFDF4FF,
        0xFFFAE8FF,
        0xFFF5D0FE,
        0xFFF0ABFC,
        0xFFE879F9,
        0xFFD946EF,
        0xFFC026D3,
        0xFFA21CAF,
        0xFF86198F,
        0xFF701A75,
        0xFF4A044E,
      };

      for (final tokens in [AppTheme.lightTokens, AppTheme.darkTokens]) {
        final colors = <Color>[
          tokens.primary,
          tokens.secondary,
          tokens.energy,
          tokens.info,
          tokens.surface,
          tokens.surfaceVariant,
          tokens.background,
          tokens.error,
          tokens.success,
          tokens.warning,
          tokens.primaryContainer,
          tokens.onPrimaryContainer,
          tokens.energyContainer,
          tokens.onEnergyContainer,
          ...tokens.primaryGradient.colors,
          ...tokens.accentGradient.colors,
          ...tokens.heroGradient.colors,
        ];
        for (final color in colors) {
          expect(
            fuchsiaValues.contains(color.toARGB32()),
            isFalse,
            reason: 'Found legacy fuchsia color ${color.toARGB32().toRadixString(16)}',
          );
        }
      }

      expect(AppTheme.primary, const Color(0xFF2563EB));
      expect(AppTheme.secondary, const Color(0xFFF97316));
    });

    test('uses bundled Inter and NotoSansArabic fonts based on locale', () {
      final enLight = AppTheme.lightThemeFor(const Locale('en'));
      final arDark = AppTheme.darkThemeFor(const Locale('ar'));

      expect(enLight.textTheme.bodyMedium?.fontFamily, 'Inter');
      expect(
        enLight.textTheme.bodyMedium?.fontFamilyFallback,
        const ['NotoSansArabic'],
      );
      expect(arDark.textTheme.bodyMedium?.fontFamily, 'NotoSansArabic');
      expect(
        arDark.textTheme.bodyMedium?.fontFamilyFallback,
        const ['Inter'],
      );
    });

    test('meets WCAG AA 4.5:1 contrast on core foreground/surface pairs', () {
      const light = AppTheme.lightTokens;
      expect(_contrastRatio(light.onSurface, light.surface), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(light.onSurfaceMuted, light.surface), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(light.onPrimary, light.primary), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(light.onSecondary, light.secondary), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(light.onPrimaryContainer, light.primaryContainer), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(light.onEnergyContainer, light.energyContainer), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(light.onSuccessContainer, light.successContainer), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(light.onWarningContainer, light.warningContainer), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(light.onErrorContainer, light.errorContainer), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(light.onInfoContainer, light.infoContainer), greaterThanOrEqualTo(4.5));

      const dark = AppTheme.darkTokens;
      expect(_contrastRatio(dark.onSurface, dark.surface), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(dark.onSurfaceMuted, dark.surface), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(dark.onPrimary, dark.primary), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(dark.onSecondary, dark.secondary), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(dark.onPrimaryContainer, dark.primaryContainer), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(dark.onEnergyContainer, dark.energyContainer), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(dark.onSuccessContainer, dark.successContainer), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(dark.onWarningContainer, dark.warningContainer), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(dark.onErrorContainer, dark.errorContainer), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(dark.onInfoContainer, dark.infoContainer), greaterThanOrEqualTo(4.5));
    });
  });

  group('AppPreferencesController ThemeMode.system persistence', () {
    late _MockBox box;
    late Map<String, String> storage;
    late _MockSupabaseClient client;
    late _MockGoTrueClient goTrue;
    late _MockUser user;
    late List<Map<String, dynamic>> upserts;

    setUp(() {
      storage = <String, String>{};
      upserts = <Map<String, dynamic>>[];
      box = _MockBox();
      client = _MockSupabaseClient();
      goTrue = _MockGoTrueClient();
      user = _MockUser();

      when(() => box.get(any())).thenAnswer(
        (invocation) => storage[invocation.positionalArguments.first as String],
      );
      when(() => box.put(any(), any())).thenAnswer((invocation) async {
        storage[invocation.positionalArguments[0] as String] =
            invocation.positionalArguments[1] as String;
      });
      when(() => user.id).thenReturn('user-1');
      when(() => user.isAnonymous).thenReturn(false);
      when(() => client.auth).thenReturn(goTrue);
      when(() => goTrue.currentUser).thenReturn(null);
    });

    test('preserves device-saved ThemeMode.system when user_preferences returns dark', () async {
      storage['app_language'] = 'en';
      storage['app_theme'] = 'system';
      when(() => client.from('user_preferences')).thenAnswer(
        (_) => _SelectQueryBuilder(
          remoteRow: const {'language': 'ar', 'theme': 'dark'},
          upsertedPayloads: upserts,
        ),
      );

      final controller = AppPreferencesController(box, client);
      expect(controller.state.themeMode, ThemeMode.system);

      await controller.loadForUser('user-1');

      expect(controller.state.language, 'ar');
      expect(controller.state.themeMode, ThemeMode.system);
      expect(storage['app_theme'], 'system');
      expect(storage['app_language'], 'ar');
    });

    test('applies remote theme on fresh install when no local theme is saved', () async {
      when(() => client.from('user_preferences')).thenAnswer(
        (_) => _SelectQueryBuilder(
          remoteRow: const {'language': 'en', 'theme': 'dark'},
          upsertedPayloads: upserts,
        ),
      );

      final controller = AppPreferencesController(box, client);
      expect(controller.state.themeMode, ThemeMode.system);

      await controller.loadForUser('user-1');

      expect(controller.state.themeMode, ThemeMode.dark);
      expect(storage['app_theme'], 'dark');
    });

    test('setTheme(ThemeMode.system) saves locally without sending invalid theme remotely', () async {
      when(() => goTrue.currentUser).thenReturn(user);
      when(() => client.from('user_preferences')).thenAnswer(
        (_) => _SelectQueryBuilder(
          remoteRow: const {'language': 'en', 'theme': 'light'},
          upsertedPayloads: upserts,
        ),
      );

      final controller = AppPreferencesController(box, client);
      await controller.setTheme(ThemeMode.system);

      expect(controller.state.themeMode, ThemeMode.system);
      expect(storage['app_theme'], 'system');
      expect(upserts, isEmpty);

      // Subsequent language change must sync language without sending 'system'.
      await controller.setLanguage('ar');
      expect(upserts, hasLength(1));
      expect(upserts.single['language'], 'ar');
      expect(upserts.single.containsKey('theme'), isFalse);

      // Subsequent user_preferences reload must still preserve ThemeMode.system.
      await controller.loadForUser('user-1');
      expect(controller.state.themeMode, ThemeMode.system);
      expect(storage['app_theme'], 'system');
    });
  });
}
