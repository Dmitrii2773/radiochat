import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:radiochat/chat_controller_contract.dart';

/// Shared fake for widget tests: implements [ChatControllerContract]
/// explicitly, member by member — no `noSuchMethod`.
///
/// Before, every test file defined its own fake implementing the
/// concrete [ChatController] with a `noSuchMethod` fallback, so a
/// missing member failed silently at runtime (or not at all) and the
/// two fakes drifted apart. Now adding a member to the contract
/// breaks this file at compile time, and all tests share one fake.
class FakeChatController extends ChangeNotifier
    implements ChatControllerContract {
  bool connected = false;
  bool busy = false;
  bool connecting = false;
  int inits = 0;
  int disposals = 0;
  final sent = <String>[];
  Completer<bool>? pendingSend;
  String? lastName;
  int soundToggles = 0;
  int reconnects = 0;
  bool movedToBackground = false;
  bool exited = false;

  @override
  VoidCallback? onMessageAdded;
  @override
  void Function(String)? onSnackBar;

  @override
  bool get isConnected => connected;
  @override
  bool get isConnecting => connecting;
  @override
  bool get isBusy => false;
  @override
  ConnectionStatus get connectionStatus {
    if (connected) return ConnectionStatus.connected;
    if (connecting) return ConnectionStatus.connecting;
    return ConnectionStatus.disconnected;
  }

  @override
  String get connectionError => '';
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

  @override
  Future<String?> setName(String newName) async {
    lastName = newName;
    return null;
  }

  @override
  Future<void> toggleSound() async {
    soundToggles++;
  }

  @override
  Future<void> reconnect() async {
    reconnects++;
  }

  @override
  Future<void> moveToBackground() async {
    movedToBackground = true;
  }

  @override
  Future<bool> exit() async {
    exited = true;
    return false;
  }

  void setConnected(bool value) {
    connected = value;
    notifyListeners();
  }
}
