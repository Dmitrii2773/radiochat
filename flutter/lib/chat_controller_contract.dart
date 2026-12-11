import 'dart:collection';

import 'package:flutter/foundation.dart';

import 'chat_connection.dart';
import 'message_store.dart';

export 'chat_connection.dart';
export 'message_store.dart';

/// Явный контракт контроллера чата: всё, что миксин
/// [ChatScreenBase], экраны и общие виджеты ([chat_widgets.dart])
/// используют из контроллера.
///
/// [ChatController] реализует этот контракт, а тесты подменяют его
/// своими фейками. Экраны и миксин работают с контроллером через
/// контракт, но конструируют по умолчанию конкретный класс
/// [ChatController] (миксин — `chat_screen_base.dart:73`,
/// [ChatHome] — `chat_home.dart:38`); поэтому добавление нового члена
/// в [ChatController] само по себе ничего в UI не меняет, пока
/// он не понадобится экранам (тогда его добавляют сюда же).
abstract class ChatControllerContract extends ChangeNotifier {
  /// Первичное подключение: преференсы, уведомления, мониторинг Wi-Fi.
  Future<void> init();

  /// Приложение ушло в фон / вернулось: влияет на звук и уведомления.
  void setForeground(bool isForeground);

  bool get isConnected;
  bool get isConnecting;
  bool get isBusy;
  ConnectionStatus get connectionStatus;
  String get connectionError;
  bool get channelBusy;
  UnmodifiableListView<Message> get messages;
  String get myName;
  bool get soundEnabled;
  bool get notificationsDenied;
  String get currentWifiName;
  String get deviceIp;
  String get networkHint;
  int get maxMessageLength;
  int get maxNameLength;

  /// true — сообщение принято в отправку (поле ввода можно очищать);
  /// false — отклонено или не ушло, текст остаётся у пользователя.
  Future<bool> sendMessage(String text);

  /// Возвращает текст ошибки или null при успехе.
  Future<String?> setName(String newName);

  Future<void> toggleSound();
  Future<void> reconnect();
  Future<void> moveToBackground();

  /// Закрывает соединения, сервисы и активность при выходе.
  /// Возвращает true, если платформа закрывает приложение сама.
  Future<bool> exit();

  /// Колбэк, который вызывается при появлении нового сообщения в списке.
  /// UI использует его, чтобы прокрутить список вниз.
  VoidCallback? onMessageAdded;

  /// Колбэк для отображения всплывающих уведомлений (SnackBar) в UI.
  void Function(String message)? onSnackBar;
}
