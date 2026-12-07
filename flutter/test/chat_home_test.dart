import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:radiochat/app_design.dart';
import 'package:radiochat/chat_home.dart';
import 'package:radiochat/screen_minimal.dart';

import 'fake_chat_controller.dart';

void main() {
  testWidgets('смена дизайна сохраняет контроллер, колбэки и черновик',
      (tester) async {
    final controller = FakeChatController()..connected = true;
    Future<void> show(AppDesign design) async {
      await tester.pumpWidget(MaterialApp(
        home: ChatHome(
          design: design,
          isLinux: false,
          controllerFactory: () => controller,
        ),
      ));
      await tester.pumpAndSettle();
    }

    await show(AppDesign.efir);
    await tester.enterText(find.byType(TextField), 'черновик');
    for (final design in AppDesign.values) {
      await show(design);
      expect(find.text('черновик'), findsOneWidget);
      expect(controller.onMessageAdded, isNotNull);
      expect(controller.onSnackBar, isNotNull);
    }
    expect(controller.inits, 1);
    expect(controller.disposals, 0);
  });

  testWidgets('«Минимал»: при занятом канале проходят только команды BCL',
      (tester) async {
    final controller = FakeChatController()
      ..connected = true
      ..busy = true;
    await tester.pumpWidget(MaterialApp(
      home: MinimalScreen(
        isLinux: false,
        controllerFactory: () => controller,
      ),
    ));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'привет');
    await tester.tap(find.byIcon(Icons.send));
    await tester.pump();
    expect(controller.sent, isEmpty);
    await tester.enterText(find.byType(TextField), '/*bcl*/');
    await tester.tap(find.byIcon(Icons.send));
    await tester.pumpAndSettle();
    expect(controller.sent, ['/*bcl*/']);
  });

  // Отправка живёт в общем ChatScreenBase: проверяем все четыре дизайна.
  for (final design in AppDesign.values) {
    testWidgets('${design.label}: при занятом канале уходят только команды BCL',
        (tester) async {
      final controller = FakeChatController()
        ..connected = true
        ..busy = true;
      await tester.pumpWidget(MaterialApp(
        home: ChatHome(
          design: design,
          isLinux: false,
          controllerFactory: () => controller,
        ),
      ));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'привет');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();
      expect(controller.sent, isEmpty);
      expect(find.text('Канал занят, подождите'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '/*bcl*/');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(controller.sent, ['/*bcl*/']);
    });
  }
}
