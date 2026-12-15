import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:radiochat/app_color.dart';
import 'package:radiochat/app_language.dart';
import 'package:radiochat/l10n/l10n.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppColor.current.value = AppColor.defaultColor;
    AppLanguage.current.value = AppLanguage.defaultLanguage;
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
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('app_language'), 'en');

    AppLanguage.current.value = AppLanguage.auto;
    await AppLanguage.load();
    expect(AppLanguage.current.value, AppLanguage.en);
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
}
