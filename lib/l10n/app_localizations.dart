import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';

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
    final raw = error.toString();
    final known = _messages[raw];
    if (known != null) return known;
    if (locale.languageCode == 'en') return raw;
    if (locale.languageCode == 'ar') {
      return 'تعذر إكمال الطلب. تحقق من الاتصال وحاول مرة أخرى.';
    }
    return 'We could not complete the request. Check your connection and try again.';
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
    // Use cache: false on rootBundle.loadString so CachingAssetBundle does not
    // retain a Zone-bound Future<String> across test zones or remounts; the
    // parsed AppLocalizations instance is cached synchronously above instead.
    return rootBundle
        .loadString('assets/l10n/$language.json', cache: false)
        .then((jsonText) {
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
