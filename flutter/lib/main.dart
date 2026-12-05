import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'dart:io' show Platform;
import 'package:window_manager/window_manager.dart';
import 'app_color.dart';
import 'app_design.dart';
import 'screen_classic.dart';
import 'screen_minimal.dart';
import 'screen_pro.dart';
import 'screen_racia.dart';
import 'dart:async';

void main() {
  // Всё, что трогает биндинги, должно жить внутри той же зоны, что и runApp,
  // иначе Flutter ругается на несовпадение зон
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    await AppColor.load();
    await AppDesign.load();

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
            _buildApp(appColor, appDesign, isLinux),
      ),
    );
  }

  /// Экран чата по выбранному дизайну; по умолчанию — «Эфир».
  Widget _homeFor(AppDesign design, bool isLinux) {
    switch (design) {
      case AppDesign.classic:
        return ClassicScreen(isLinux: isLinux);
      case AppDesign.racia:
        return RaciaScreen(isLinux: isLinux);
      case AppDesign.efir:
        return ChatScreen(isLinux: isLinux);
      case AppDesign.minimal:
        return MinimalScreen(isLinux: isLinux);
    }
  }

  Widget _buildApp(AppColor appColor, AppDesign appDesign, bool isLinux) {
    return MaterialApp(
      title: 'Radiochat Core',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ru'),
      supportedLocales: const [Locale('ru')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: _homeFor(appDesign, isLinux),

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
        // «Рация» тёмная всегда: фон 0xFF16181C независимо от цвета.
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

      // Автоматически переключается в зависимости от системы
      themeMode: appColor.themeMode, // было ThemeMode.system

      // Для десктопа – стильные скроллбары
      builder: (context, child) {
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
