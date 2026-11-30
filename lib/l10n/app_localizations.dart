import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'strings_admin.dart';
import 'strings_common.dart';
import 'strings_operator.dart';

/// Texts of the app in English (default) and Latin American Spanish.
///
/// Keys live in `strings_common.dart`, `strings_admin.dart` and
/// `strings_operator.dart`. Use them with `context.tr('common.retry')`.
class AppLocalizations {
  final Locale locale;

  const AppLocalizations(this.locale);

  static const fallbackLocale = Locale('en', 'US');
  static const supportedLocales = [fallbackLocale, Locale('es', '419')];
  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static const groups = [commonStrings, adminStrings, operatorStrings];

  /// English is used where the delegate is not installed, as in widget tests.
  static AppLocalizations of(BuildContext context) =>
      Localizations.of<AppLocalizations>(context, AppLocalizations) ??
      const AppLocalizations(fallbackLocale);

  /// Returns the text of [key], replacing `{name}` placeholders with [params].
  /// An unknown key is returned as it is, so that it is easy to spot.
  String tr(String key, [Map<String, Object> params = const {}]) {
    var text = _find(locale.languageCode, key) ??
        _find(fallbackLocale.languageCode, key) ??
        key;
    params.forEach((name, value) => text = text.replaceAll('{$name}', '$value'));
    return text;
  }

  String? _find(String language, String key) {
    for (final group in groups) {
      final text = group[language]?[key];
      if (text != null) return text;
    }
    return null;
  }
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => AppLocalizations.supportedLocales
      .any((supported) => supported.languageCode == locale.languageCode);

  @override
  Future<AppLocalizations> load(Locale locale) =>
      SynchronousFuture(AppLocalizations(locale));

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

extension AppLocalizationsContext on BuildContext {
  String tr(String key, [Map<String, Object> params = const {}]) =>
      AppLocalizations.of(this).tr(key, params);
}
