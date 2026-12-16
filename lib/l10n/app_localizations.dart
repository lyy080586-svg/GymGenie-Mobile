import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:gym_genie/core/design_system/gg_feedback_states.dart';
import 'package:gym_genie/core/errors/app_exceptions.dart' as app;
import 'package:gym_genie/core/utils/app_logger.dart';

class AppLocalizations {
  const AppLocalizations(this.locale, this._messages);

  final Locale locale;
  final Map<String, String> _messages;

  static const delegate = AppLocalizationsDelegate();
  static const supportedLocales = [Locale('en'), Locale('ar')];

  static AppLocalizations of(BuildContext context) =>
      Localizations.of<AppLocalizations>(context, AppLocalizations) ??
      const AppLocalizations(Locale('en'), {});

  /// English text is used as a stable lookup key while existing widgets are
  /// migrated. All rendered copy is sourced from the locale JSON dictionaries.
  String text(String source, {Map<String, Object?> values = const {}}) {
    var result = _messages[source] ?? source;
    for (final entry in values.entries) {
      result = result.replaceAll('{${entry.key}}', '${entry.value}');
    }
    return result;
  }

  String traineePlanCounts({required int workouts, required int nutrition}) {
    return '${_planCountLabel('workout', workouts)} · '
        '${_planCountLabel('nutrition', nutrition)}';
  }

  /// CLDR-compliant exercise count label for English and Arabic (6 plural forms).
  String exerciseCount(int count) {
    if (locale.languageCode == 'ar') {
      if (count <= 0) return text('No exercises');
      if (count == 1) return text('1 exercise');
      if (count == 2) return text('2 exercises');
      final mod100 = count % 100;
      if (mod100 >= 3 && mod100 <= 10) {
        return text('{count} exercises', values: {'count': count});
      }
      if (mod100 >= 11 && mod100 <= 99) {
        return text('{count} exercises (11+)', values: {'count': count});
      }
      return text('{count} exercises (100+)', values: {'count': count});
    }
    if (count == 1) return text('1 exercise');
    return text('{count} exercises', values: {'count': count});
  }

  /// Plural-aware target repetition label for English and Arabic.
  String targetReps(int count) {
    if (locale.languageCode == 'ar') {
      if (count == 1) return text('Target: 1 rep');
      if (count == 2) return text('Target: 2 reps');
      final mod100 = count % 100;
      if (mod100 >= 3 && mod100 <= 10) {
        return text('Target: {count} reps', values: {'count': count});
      }
      if (mod100 >= 11 && mod100 <= 99) {
        return text('Target: {count} reps (11+)', values: {'count': count});
      }
      return text('Target: {count} reps (100+)', values: {'count': count});
    }
    if (count == 1) return text('Target: 1 rep');
    return text('Target: {count} reps', values: {'count': count});
  }

  /// Completed vs total sets chip label.
  String setsProgress(int done, int total) => text(
        '{done}/{total} sets',
        values: {'done': done, 'total': total},
      );

  /// Accessible spoken label for the guided rest countdown.
  String restRemainingLabel(Duration remaining) {
    final totalSeconds = remaining.inSeconds.clamp(0, 86400);
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return text(
      'Rest time remaining: {minutes} min {seconds} s',
      values: {'minutes': minutes, 'seconds': seconds},
    );
  }

  String _planCountLabel(String type, int count) {
    if (locale.languageCode == 'ar') {
      if (count == 0) return text('No $type plans');
      if (count == 2) {
        return text('{count} $type plans (dual)', values: {'count': count});
      }
      // Arabic numbers 3–10 take a plural noun; 11+ take a singular noun.
      if (count >= 3 && count <= 10) {
        return text('{count} $type plans', values: {'count': count});
      }
      return text('{count} $type plan', values: {'count': count});
    }
    final key = count == 1 ? '{count} $type plan' : '{count} $type plans';
    return text(key, values: {'count': count});
  }

  String error(Object error) {
    AppLogger.w('User-facing error (${error.runtimeType}): $error');

    if (error is app.AppException) {
      final mapped = _messages[error.message.trim()];
      if (mapped != null) return mapped;
      if (error is app.NetworkException) {
        return text(
          'Connection error. Check your internet connection and try again.',
        );
      }
      if (error is app.TimeoutException) {
        return text('The request timed out. Please try again.');
      }
      if (error is app.SessionExpiredException) {
        return text('Your session has expired. Please sign in again.');
      }
      if (isLikelyOfflineError(error.originalError ?? error.message)) {
        return text(
          'Connection error. Check your internet connection and try again.',
        );
      }
      if (locale.languageCode == 'en') return error.message;
      return text(
        'Something went wrong while saving your changes. Please try again.',
      );
    }

    final raw = error.toString().trim();
    final known = _messages[raw];
    if (known != null) return known;

    if (error is PostgrestException) {
      final mappedMessage = _messages[error.message.trim()];
      if (mappedMessage != null) return mappedMessage;
      final code = (error.code ?? '').trim();
      final mappedCode = switch (code) {
        '42501' => text('You do not have permission to perform this action.'),
        '23505' => text('This item already exists.'),
        '23503' => text('The referenced item could not be found.'),
        '23514' => text('Some entered values are not valid.'),
        '22P02' => text('One of the entered values has an invalid format.'),
        'PGRST301' || '401' =>
          text('Your session has expired. Please sign in again.'),
        'PGRST204' || '42703' || '42P01' =>
          text('The server schema does not support this action yet.'),
        _ => null,
      };
      if (mappedCode != null) return mappedCode;
      if (code.isNotEmpty) {
        return text(
          'Request failed ({code}). Please try again.',
          values: {'code': code},
        );
      }
      return text('Request failed. Please try again.');
    }

    if (error is AuthException) {
      final mappedMessage = _messages[error.message.trim()];
      if (mappedMessage != null) return mappedMessage;
      if (error.statusCode == '401') {
        return text('Your session has expired. Please sign in again.');
      }
      return text('Authentication error. Please sign in again.');
    }

    if (error is StorageException) {
      final mappedMessage = _messages[error.message.trim()];
      if (mappedMessage != null) return mappedMessage;
      return text('File operation failed. Please try again.');
    }

    if (isLikelyOfflineError(error)) {
      return text(
        'Connection error. Check your internet connection and try again.',
      );
    }

    if (locale.languageCode == 'en') return raw;
    return text(
      'Something went wrong while saving your changes. Please try again.',
    );
  }
}

class AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const AppLocalizationsDelegate();

  static final Map<String, AppLocalizations> _cache = {};

  @override
  bool isSupported(Locale locale) => AppLocalizations.supportedLocales.any(
        (supported) => supported.languageCode == locale.languageCode,
      );

  @override
  Future<AppLocalizations> load(Locale locale) {
    final language = isSupported(locale) ? locale.languageCode : 'en';
    final cached = _cache[language];
    if (cached != null) {
      return SynchronousFuture<AppLocalizations>(cached);
    }
    // Load raw bytes and decode UTF-8 directly instead of `rootBundle.loadString`
    // because Flutter's `AssetBundle.loadString` offloads buffers >= 50 KB to a
    // background isolate via `compute()`, which breaks fake-async widget tests
    // when a locale JSON grows past 51,200 bytes.
    return rootBundle.load('assets/l10n/$language.json').then((byteData) {
      final jsonText = utf8.decode(
        byteData.buffer.asUint8List(
          byteData.offsetInBytes,
          byteData.lengthInBytes,
        ),
      );
      final decoded = jsonDecode(jsonText) as Map<String, dynamic>;
      final localizations = AppLocalizations(
        Locale(language),
        decoded.map((key, value) => MapEntry(key, value as String)),
      );
      _cache[language] = localizations;
      return localizations;
    });
  }

  @override
  bool shouldReload(AppLocalizationsDelegate old) => false;
}

extension AppLocalizationsContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}
