import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'l10n/l10n.dart';

/// Ручной выбор языка интерфейса: авто (язык телефона, поведение
/// по умолчанию), русский или английский. Выбор применяется сразу,
/// без перезапуска, и сохраняется между запусками.
enum AppLanguage {
  auto,
  ru,
  en;

  static const AppLanguage defaultLanguage = AppLanguage.auto;
  static const _prefKey = 'app_language';

  /// Текущий выбор; MaterialApp перестраивается при изменении.
  static final ValueNotifier<AppLanguage> current =
      ValueNotifier(defaultLanguage);

  /// Локаль для MaterialApp; null — язык телефона.
  Locale? get locale {
    switch (this) {
      case AppLanguage.auto:
        return null;
      case AppLanguage.ru:
        return const Locale('ru');
      case AppLanguage.en:
        return const Locale('en');
    }
  }

  String localizedLabel(AppLocalizations l10n) {
    switch (this) {
      case AppLanguage.auto:
        return l10n.languageAuto;
      case AppLanguage.ru:
        return 'Русский';
      case AppLanguage.en:
        return 'English';
    }
  }

  static AppLanguage fromName(String? name) => AppLanguage.values.firstWhere(
        (l) => l.name == name,
        orElse: () => defaultLanguage,
      );

  /// Выбор сразу синхронизирует [AppLocale]: строки контроллера
  /// (полоса подключения, Wi-Fi) не должны отставать от интерфейса.
  /// Для auto берётся первая поддерживаемая локаль устройства;
  /// финально AppLocale всё равно выравнивается по реально
  /// разрешённой локали интерфейса в builder MaterialApp (main.dart):
  /// аргумент localeResolutionCallback на части устройств отдаёт
  /// английскую локаль при русском интерфейсе, и полоса уезжала
  /// в английский при «Авто» и русской системе.
  void _applyToAppLocale() {
    final explicit = locale;
    if (explicit != null) {
      AppLocale.current = explicit;
      return;
    }
    for (final deviceLocale in PlatformDispatcher.instance.locales) {
      if (deviceLocale.languageCode == 'ru' ||
          deviceLocale.languageCode == 'en') {
        AppLocale.current = Locale(deviceLocale.languageCode);
        return;
      }
    }
    AppLocale.current = const Locale('en');
  }

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    current.value = fromName(prefs.getString(_prefKey));
    current.value._applyToAppLocale();
  }

  static Future<void> select(AppLanguage language) async {
    current.value = language;
    language._applyToAppLocale();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, language.name);
    // Постоянное уведомление сервиса читает выбор из тех же
    // SharedPreferences; попросить его перерисоваться на новом языке.
    // На платформах без сервиса канала нет — это не ошибка.
    try {
      await const MethodChannel('esp32/network')
          .invokeMethod('refreshServiceNotification');
    } on MissingPluginException {
      // Нет нативной стороны (например, Linux) — перерисовывать нечего.
    } on PlatformException {
      // Сервис не поднят — уведомление подхватит язык при следующем старте.
    }
  }
}

/// Диалог выбора языка: список, текущий отмечен галочкой.
/// Заголовок двуязычный, чтобы пункт находился при любом языке.
Future<void> showLanguageDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (context) {
      return AlertDialog(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text('Язык / Language', maxLines: 1, softWrap: false),
        ),
        // Фиксированная ширина: иначе диалог меняет размер при смене
        // языка, а «Auto (device language)» переносится на две строки.
        content: SizedBox(
          width: 320,
          child: ValueListenableBuilder<AppLanguage>(
            valueListenable: AppLanguage.current,
            builder: (context, selected, _) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final l in AppLanguage.values)
                    ListTile(
                      key: ValueKey(l),
                      title: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          l.localizedLabel(context.l10n),
                          maxLines: 1,
                          softWrap: false,
                        ),
                      ),
                      trailing:
                          selected == l ? const Icon(Icons.check) : null,
                      onTap: () => AppLanguage.select(l),
                    ),
                ],
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.close),
          ),
        ],
      );
    },
  );
}
