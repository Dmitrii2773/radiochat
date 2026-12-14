import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:radiochat/app_color.dart';
import 'package:radiochat/l10n/l10n.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppColor.current.value = AppColor.defaultColor;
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
}
