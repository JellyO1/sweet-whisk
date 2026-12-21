import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'strings_en.dart';
import 'strings_pt.dart';

/// Small hand-written localization layer. Keeping both catalogues as plain
/// maps makes it easy to keep English and European Portuguese in step; a unit
/// test asserts that the two catalogues have identical keys.
class AppLocalizations {
  const AppLocalizations(this.languageCode);

  /// Either `en` or `pt`.
  final String languageCode;

  static const List<Locale> supportedLocales = [
    Locale('en'),
    Locale('pt', 'PT'),
  ];

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static AppLocalizations of(BuildContext context) {
    final value = Localizations.of<AppLocalizations>(context, AppLocalizations);
    assert(value != null, 'AppLocalizations is not available in this context');
    return value!;
  }

  bool get isPortuguese => languageCode == 'pt';

  /// Locale tag used with `intl` formatters.
  String get intlLocale => isPortuguese ? 'pt_PT' : 'en_GB';

  Map<String, String> get _catalogue =>
      isPortuguese ? stringsPt : stringsEn;

  String tr(String key, [Map<String, Object?> params = const {}]) {
    var value = _catalogue[key] ?? stringsEn[key] ?? key;
    for (final entry in params.entries) {
      value = value.replaceAll('{${entry.key}}', '${entry.value}');
    }
    return value;
  }

  /// Plural-aware lookup: looks for `<key>.one` when [count] is 1 and
  /// `<key>.other` otherwise, adding `count` to the parameters.
  String trn(String key, int count, [Map<String, Object?> params = const {}]) {
    final suffix = count == 1 ? 'one' : 'other';
    return tr('$key.$suffix', {...params, 'count': count});
  }
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) =>
      locale.languageCode == 'en' || locale.languageCode == 'pt';

  @override
  Future<AppLocalizations> load(Locale locale) {
    final code = locale.languageCode == 'pt' ? 'pt' : 'en';
    return SynchronousFuture<AppLocalizations>(AppLocalizations(code));
  }

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

extension AppLocalizationsContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);

  String tr(String key, [Map<String, Object?> params = const {}]) =>
      AppLocalizations.of(this).tr(key, params);

  String trn(String key, int count, [Map<String, Object?> params = const {}]) =>
      AppLocalizations.of(this).trn(key, count, params);

  /// `pt_PT` or `en_GB` for use with `intl` formatters.
  String get intlLocale => AppLocalizations.of(this).intlLocale;
}
