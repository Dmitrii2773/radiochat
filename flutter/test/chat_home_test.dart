import 'dart:async';
import 'dart:collection';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:radiochat/app_design.dart';
import 'package:radiochat/chat_controller.dart';
import 'package:radiochat/chat_home.dart';
import 'package:radiochat/screen_minimal.dart';

class FakeController extends ChangeNotifier implements ChatController {
  bool connected = false;
  bool busy = false;
  int inits = 0;
  int disposals = 0;
  final sent = <String>[];
  Completer<bool>? pendingSend;

  @override
  VoidCallback? onMessageAdded;
  @override
  void Function(String)? onSnackBar;
  @override
  bool get isConnected => connected;
  @override
  ConnectionStatus get connectionStatus =>
      connected ? ConnectionStatus.connected : ConnectionStatus.disconnected;
  @override
  bool get isBusy => false;
  @override
  bool get channelBusy => busy;
  @override
  String get networkHint => '';
  @override
  String get currentWifiName => 'Test AP';
  @override
  String get deviceIp => '192.168.4.2';
  @override
  String get myName => 'Test';
  @override
  bool get soundEnabled => true;
  @override
  bool get notificationsDenied => false;
  @override
  int get maxMessageLength => 75;
  @override
  int get maxNameLength => 7;
  @override
  UnmodifiableListView<Message> get messages => UnmodifiableListView([]);
  @override
  Future<void> init() async {
    inits++;
  }

  @override
  void dispose() {
    disposals++;
    super.dispose();
  }
  @override
  void setForeground(bool value) {}
  @override
  Future<bool> sendMessage(String text) async {
    sent.add(text);
    return pendingSend == null ? true : await pendingSend!.future;
  }

  void setConnected(bool value) {
    connected = value;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('смена дизайна сохраняет контроллер, колбэки и черновик',
      (tester) async {
    final controller = FakeController()..connected = true;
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
    final controller = FakeController()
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
      final controller = FakeController()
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
