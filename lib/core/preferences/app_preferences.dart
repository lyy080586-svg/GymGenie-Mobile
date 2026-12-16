import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/constants/app_constants.dart';
import 'package:gym_genie/core/services/supabase_client_provider.dart';

@immutable
class AppPreferences {
  const AppPreferences({required this.language, required this.themeMode});

  final String language;
  final ThemeMode themeMode;

  AppPreferences copyWith({String? language, ThemeMode? themeMode}) =>
      AppPreferences(
        language: language ?? this.language,
        themeMode: themeMode ?? this.themeMode,
      );
}

final appPreferencesProvider =
    StateNotifierProvider<AppPreferencesController, AppPreferences>((ref) {
  final controller = AppPreferencesController(
    Hive.box<String>(AppConstants.authBox),
    ref.read(supabaseClientProvider),
  );
  ref.listen(authNotifierProvider, (previous, next) {
    final userId = next.user?.id;
    if (userId != previous?.user?.id) {
      controller.loadForUser(userId);
    }
  });
  return controller;
});

class AppPreferencesController extends StateNotifier<AppPreferences> {
  AppPreferencesController(this._box, this._client)
      : super(AppPreferences(
          language: _validLanguage(_box.get(_languageKey)),
          themeMode: _themeMode(_box.get(_themeKey)),
        )) {
    final userId = _client.auth.currentUser?.id;
    if (userId != null) loadForUser(userId);
  }

  static const _languageKey = 'app_language';
  static const _themeKey = 'app_theme';
  static const _systemThemeValue = 'system';

  final Box<String> _box;
  final SupabaseClient _client;
  String? _userId;
  int _themeEpoch = 0;

  bool get _hasLocalSystemChoice => _box.get(_themeKey) == _systemThemeValue;

  Future<void> loadForUser(String? userId) async {
    _userId = userId;
    if (userId == null) return;
    final epochAtStart = _themeEpoch;
    try {
      final row = await _client
          .from('user_preferences')
          .select('language, theme')
          .eq('id', userId)
          .maybeSingle();
      if (row != null && _userId == userId) {
        final language = _validLanguage(row['language'] as String?);
        // Never overwrite a device-saved ThemeMode.system choice or a newer
        // local theme change with the remote user_preferences.theme value.
        final preserveLocalTheme =
            _hasLocalSystemChoice || _themeEpoch != epochAtStart;
        final theme = preserveLocalTheme
            ? state.themeMode
            : _themeMode(row['theme'] as String?);
        state = AppPreferences(language: language, themeMode: theme);
        await _saveLocal(state);
      }
    } catch (_) {
      // Keep the last locally saved preferences if the network or RLS is
      // temporarily unavailable.
    }
  }

  Future<void> setLanguage(String language) async {
    if (language != 'en' && language != 'ar') return;
    state = state.copyWith(language: language);
    await _saveLocal(state);
    await _saveRemote(includeTheme: state.themeMode != ThemeMode.system);
  }

  Future<void> setTheme(ThemeMode themeMode) async {
    _themeEpoch++;
    state = state.copyWith(themeMode: themeMode);
    await _saveLocal(state);
    // Remote user_preferences.theme only permits 'light' or 'dark', so a
    // ThemeMode.system choice stays local to the device.
    if (themeMode != ThemeMode.system) {
      await _saveRemote(includeTheme: true);
    }
  }

  Future<void> _saveLocal(AppPreferences preferences) async {
    await _box.put(_languageKey, preferences.language);
    await _box.put(_themeKey, _serializeThemeMode(preferences.themeMode));
  }

  Future<void> _saveRemote({required bool includeTheme}) async {
    final userId = _userId ?? _client.auth.currentUser?.id;
    if (userId == null || _client.auth.currentUser?.isAnonymous == true) return;
    try {
      final payload = <String, dynamic>{
        'id': userId,
        'language': state.language,
      };
      if (includeTheme && state.themeMode != ThemeMode.system) {
        payload['theme'] = state.themeMode == ThemeMode.dark ? 'dark' : 'light';
      }
      await _client.from('user_preferences').upsert(payload);
    } catch (_) {
      // Local preference changes still take effect when the sync is offline.
    }
  }
}

String _validLanguage(String? language) => language == 'ar' ? 'ar' : 'en';

String _serializeThemeMode(ThemeMode mode) => switch (mode) {
      ThemeMode.dark => 'dark',
      ThemeMode.light => 'light',
      ThemeMode.system => 'system',
    };

ThemeMode _themeMode(String? theme) => switch (theme) {
      'dark' => ThemeMode.dark,
      'light' => ThemeMode.light,
      _ => ThemeMode.system,
    };
