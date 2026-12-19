import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:radiochat/app_color.dart';
import 'package:radiochat/app_language.dart';
import 'package:radiochat/chat_protocol.dart';
import 'package:radiochat/l10n/l10n.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppColor.current.value = AppColor.defaultColor;
    AppLanguage.current.value = AppLanguage.defaultLanguage;
    AppLocale.current = const Locale('ru');
  });

  test('lookup returns Russian and English strings', () {
    expect(lookupAppLocalizations(const Locale('ru')).appTitle, 'Радиочат');
    expect(lookupAppLocalizations(const Locale('en')).appTitle, 'RadioChat');
    expect(lookupAppLocalizations(const Locale('en')).channelBusy,
        'Channel busy');
  });

  testWidgets('color dialog renders English UI', (tester) async {
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => showColorDialog(context),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('App color'), findsOneWidget);
    expect(find.text('Close'), findsOneWidget);
    expect(find.text('Цвет приложения'), findsNothing);
  });

  test('language choice persists and maps to locale', () async {
    expect(AppLanguage.auto.locale, isNull);
    expect(AppLanguage.ru.locale, const Locale('ru'));
    expect(AppLanguage.en.locale, const Locale('en'));
    expect(AppLanguage.fromName('en'), AppLanguage.en);
    expect(AppLanguage.fromName('xx'), AppLanguage.auto);
    expect(AppLanguage.fromName(null), AppLanguage.auto);

    await AppLanguage.select(AppLanguage.en);
    expect(AppLanguage.current.value, AppLanguage.en);
    expect(AppLocale.current, const Locale('en'));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('app_language'), 'en');

    // Возврат в «Авто» на русском устройстве: AppLocale снова русская,
    // а не остаётся английской от прежнего ручного выбора.
    TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .localesTestValue = [const Locale('ru', 'RU')];
    await AppLanguage.select(AppLanguage.auto);
    expect(AppLocale.current, const Locale('ru'));

    await AppLanguage.select(AppLanguage.en);
    AppLanguage.current.value = AppLanguage.auto;
    AppLocale.current = const Locale('ru');
    await AppLanguage.load();
    expect(AppLanguage.current.value, AppLanguage.en);
    expect(AppLocale.current, const Locale('en'));
  });

  testWidgets('language dialog renders options and marks current',
      (tester) async {
    AppLanguage.current.value = AppLanguage.en;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => showLanguageDialog(context),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Язык / Language'), findsOneWidget);
    expect(find.text('Auto (device language)'), findsOneWidget);
    expect(find.text('Русский'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
    expect(find.byIcon(Icons.check), findsOneWidget);

    await tester.tap(find.text('Русский'));
    await tester.pumpAndSettle();
    expect(AppLanguage.current.value, AppLanguage.ru);
  });

  group('localizedSystemText', () {
    final en = lookupAppLocalizations(const Locale('en'));
    final ru = lookupAppLocalizations(const Locale('ru'));

    test('known firmware texts translate to English', () {
      expect(localizedSystemText('Канал занят, сообщение не отправлено', en),
          'Channel busy, message not sent');
      expect(
          localizedSystemText(
              'Очередь передачи занята, сообщение не отправлено', en),
          'Transmit queue busy, message not sent');
      expect(localizedSystemText('Слишком быстро', en), 'Too fast');
      expect(localizedSystemText('BCL включен', en), 'BCL on');
      expect(localizedSystemText('BCL выключен', en), 'BCL off');
    });

    test('BCL by operator keeps the operator name', () {
      expect(localizedSystemText('BCL включен оператором Антоха', en),
          'BCL turned on by Антоха');
      expect(localizedSystemText('BCL выключен оператором LINUX', en),
          'BCL turned off by LINUX');
    });

    test('Russian locale shows firmware texts verbatim', () {
      expect(localizedSystemText('Канал занят, сообщение не отправлено', ru),
          'Канал занят, сообщение не отправлено');
      expect(localizedSystemText('BCL выключен оператором Антоха', ru),
          'BCL выключен оператором Антоха');
    });

    test('remaining firmware texts translate to English', () {
      expect(localizedSystemText('Недопустимое имя', en), 'Invalid name');
      expect(localizedSystemText('Сообщение слишком длинное для передачи', en),
          'Message too long to transmit');
      expect(localizedSystemText('Сообщение слишком длинное', en),
          'Message too long');
      expect(localizedSystemText('Передатчик недоступен', en),
          'Transmitter unavailable');
      expect(localizedSystemText('Недостаточно памяти', en), 'Out of memory');
    });

    test('incomplete reception keeps block counts', () {
      expect(
          localizedSystemText(
              'Сообщение из эфира принято не полностью (получено блоков: 3 из 7)',
              en),
          'Message received incompletely (blocks received: 3 of 7)');
      expect(
          localizedSystemText(
              'Сообщение из эфира принято не полностью (получено блоков: 3 из 7)',
              ru),
          'Сообщение из эфира принято не полностью (получено блоков: 3 из 7)');
    });

    test('unknown system text passes through as-is', () {
      expect(localizedSystemText('Что-то новое от прошивки', en),
          'Что-то новое от прошивки');
      expect(localizedSystemText('BCL включен оператором ', en),
          'BCL включен оператором ');
    });
  });
  test('ARB files have identical keys', () {
    Set<String> keysOf(String path) {
      final map = jsonDecode(File(path).readAsStringSync())
          as Map<String, dynamic>;
      return map.keys.where((k) => !k.startsWith('@')).toSet();
    }

    final ru = keysOf('lib/l10n/app_ru.arb');
    final en = keysOf('lib/l10n/app_en.arb');
    expect(en, ru,
        reason: 'missing in en: ${ru.difference(en)}, '
            'missing in ru: ${en.difference(ru)}');
  });

}
