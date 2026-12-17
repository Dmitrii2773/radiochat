import 'package:flutter/widgets.dart';

import 'app_localizations.dart';
import 'app_localizations_ru.dart';

export 'app_localizations.dart';

/// Текущая локаль приложения для кода без [BuildContext]
/// (контроллер, протокол, уведомления). Устанавливается в
/// `localeResolutionCallback` в main.dart; до этого — русская,
/// как было до локализации.
class AppLocale {
  static Locale current = const Locale('ru');

  static AppLocalizations get strings => lookupAppLocalizations(current);
}

extension L10nContext on BuildContext {
  /// Локализованные строки; без делегата в дереве (тесты) — русские.
  AppLocalizations get l10n =>
      AppLocalizations.of(this) ?? AppLocalizationsRu();
}
