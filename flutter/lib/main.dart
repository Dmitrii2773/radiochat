import 'package:flutter/material.dart';
import 'dart:io' show Platform;
import 'package:window_manager/window_manager.dart';
import 'app_color.dart';
import 'app_design.dart';
import 'app_language.dart';
import 'chat_home.dart';
import 'l10n/l10n.dart';
import 'dart:async';

void main() {
  // Всё, что трогает биндинги, должно жить внутри той же зоны, что и runApp,
  // иначе Flutter ругается на несовпадение зон
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    await AppColor.load();
    await AppDesign.load();
    await AppLanguage.load();

    // Глобальная обработка ошибок Flutter
    FlutterError.onError = (details) {
      debugPrint('❌ Flutter Error: ${details.exception}');
      if (details.stack != null) {
        debugPrint('Stack: ${details.stack}');
      }
    };

    // Инициализация window_manager ТОЛЬКО для Linux
    if (Platform.isLinux) {
      try {
        await windowManager.ensureInitialized();

        const windowOptions = WindowOptions(
          size: Size(400, 800),
          center: true,
          minimumSize: Size(400, 800),
          maximumSize: Size(400, 800),
          titleBarStyle: TitleBarStyle.hidden,
        );

        await windowManager.waitUntilReadyToShow(windowOptions, () async {
          await windowManager.show();
          await windowManager.focus();
        });
      } catch (e) {
        // Ошибка window_manager не критична – приложение всё равно запустится
        debugPrint('⚠️ WindowManager error (non-critical): $e');
      }
    }

    runApp(const MyApp());
  }, (error, stack) {
    debugPrint('❌ Unhandled error: $error');
    debugPrint('Stack: $stack');
  });
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    final isLinux = Platform.isLinux;

    return ValueListenableBuilder<AppColor>(
      valueListenable: AppColor.current,
      builder: (context, appColor, _) => ValueListenableBuilder<AppDesign>(
        valueListenable: AppDesign.current,
        builder: (context, appDesign, _) =>
            ValueListenableBuilder<AppLanguage>(
          valueListenable: AppLanguage.current,
          builder: (context, appLanguage, _) =>
              _buildApp(appColor, appDesign, appLanguage, isLinux),
        ),
      ),
    );
  }

  Widget _buildApp(AppColor appColor, AppDesign appDesign,
      AppLanguage appLanguage, bool isLinux) {
    return MaterialApp(
      onGenerateTitle: (context) => context.l10n.appTitle,
      debugShowCheckedModeBanner: false,
      locale: appLanguage.locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      localeResolutionCallback: (locale, supportedLocales) {
        // Явный выбор языка в приложении важнее локали телефона:
        // callback может получить локаль устройства и при ручном
        // выборе, и тогда AppLocale уезжал в другой язык, чем UI.
        final resolved = appLanguage.locale ??
            supportedLocales.firstWhere(
              (supported) => supported.languageCode == locale?.languageCode,
              orElse: () => const Locale('en'),
            );
        AppLocale.current = resolved;
        return resolved;
      },
      home: ChatHome(design: appDesign, isLinux: isLinux),

      // Светлая тема
      theme: ThemeData(
        brightness: Brightness.light,
        // Белый AppColor — чисто белый фон, иначе по теме (null).
        // «Рация» тёмная всегда: фон 0xFF16181C независимо от цвета.
        scaffoldBackgroundColor: appDesign == AppDesign.racia
            ? const Color(0xFF16181C)
            : appColor.background,
        colorScheme: ColorScheme.fromSeed(
          seedColor: appColor.swatch,
          brightness: Brightness.light,
        ),
        useMaterial3: true,
        appBarTheme: const AppBarTheme(
          centerTitle: true,
          elevation: 2,
        ),
      ),

      // Тёмная тема
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        // Чёрный AppColor — чисто чёрный фон, иначе 0xFF121212.
        scaffoldBackgroundColor: appDesign == AppDesign.racia
            ? const Color(0xFF16181C)
            : (appColor.background ?? const Color(0xFF121212)),
        colorScheme: ColorScheme.fromSeed(
          seedColor: appColor.swatch,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
        appBarTheme: const AppBarTheme(
          centerTitle: true,
          elevation: 2,
        ),
      ),

      // Тема следует системе только для 7 цветов радуги; белый и чёрный фиксируют тему.
      themeMode: appColor.themeMode,

      // Для десктопа – стильные скроллбары
      builder: (context, child) {
        // AppLocale выравнивается по реально разрешённой локали
        // интерфейса: это единственный надёжный источник. Аргумент
        // localeResolutionCallback при «Авто» на части устройств
        // отдаёт английскую локаль при русском UI, и строки
        // контроллера (полоса подключения, Wi-Fi) расходились с UI.
        final resolvedLocale = Localizations.maybeLocaleOf(context);
        if (resolvedLocale != null) {
          AppLocale.current = resolvedLocale;
        }
        return ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(
            scrollbars:
                Platform.isLinux || Platform.isWindows || Platform.isMacOS,
          ),
          child: child!,
        );
      },
    );
  }
}
