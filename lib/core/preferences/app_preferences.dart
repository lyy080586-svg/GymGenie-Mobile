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

  final Box<String> _box;
  final SupabaseClient _client;
  String? _userId;

  Future<void> loadForUser(String? userId) async {
    _userId = userId;
    if (userId == null) return;
    try {
      final row = await _client
          .from('user_preferences')
          .select('language, theme')
          .eq('id', userId)
          .maybeSingle();
      if (row != null && _userId == userId) {
        final language = _validLanguage(row['language'] as String?);
        final theme = _themeMode(row['theme'] as String?);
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
    await _saveRemote();
  }

  Future<void> setTheme(ThemeMode themeMode) async {
    if (themeMode == ThemeMode.system) return;
    state = state.copyWith(themeMode: themeMode);
    await _saveLocal(state);
    await _saveRemote();
  }

  Future<void> _saveLocal(AppPreferences preferences) async {
    await _box.put(_languageKey, preferences.language);
    await _box.put(
        _themeKey, preferences.themeMode == ThemeMode.dark ? 'dark' : 'light');
  }

  Future<void> _saveRemote() async {
    final userId = _userId ?? _client.auth.currentUser?.id;
    if (userId == null || _client.auth.currentUser?.isAnonymous == true) return;
    try {
      await _client.from('user_preferences').upsert({
        'id': userId,
        'language': state.language,
        'theme': state.themeMode == ThemeMode.dark ? 'dark' : 'light',
      });
    } catch (_) {
      // Local preference changes still take effect when the sync is offline.
    }
  }
}

String _validLanguage(String? language) => language == 'ar' ? 'ar' : 'en';

ThemeMode _themeMode(String? theme) =>
    theme == 'dark' ? ThemeMode.dark : ThemeMode.light;
