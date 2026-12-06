import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:radiochat/chat_connection.dart';

class FakeSocket implements ChatSocket {
  final controller = StreamController<String>();
  final sent = <String>[];
  final Completer<void>? readyCompleter;

  FakeSocket({this.readyCompleter});

  bool closed = false;

  @override
  Stream get frames => controller.stream;

  @override
  Future<void> get ready => readyCompleter?.future ?? Future.value();

  @override
  void send(String frame) => sent.add(frame);

  @override
  Future<void> close() async {
    closed = true;
    if (!controller.isClosed) await controller.close();
  }
}

void main() {
  test('server close tears down socket and notifies onDisconnected at once',
      () async {
    final socket = FakeSocket();
    final connection = ChatConnection(socketFactory: () => socket);
    var disconnected = 0;
    final statuses = <ConnectionStatus>[];
    connection.onDisconnected = () async {
      disconnected++;
    };
    connection.onChanged = () => statuses.add(connection.status);

    expect(await connection.connect(), isTrue);
    expect(connection.isConnected, isTrue);

    await socket.controller.close();
    await Future<void>.delayed(Duration.zero);

    expect(disconnected, 1);
    expect(socket.closed, isTrue);
    expect(connection.status, ConnectionStatus.error);
    expect(connection.lastError, 'Соединение закрыто сервером');
    expect(connection.send('msg:a:b'), isFalse);
    expect(connection.isBusy, isFalse);
    expect(statuses, contains(ConnectionStatus.error));
  });

  test('stream error is handled the same way', () async {
    final socket = FakeSocket();
    final connection = ChatConnection(socketFactory: () => socket);
    var disconnected = 0;
    connection.onDisconnected = () async {
      disconnected++;
    };

    await connection.connect();
    socket.controller.addError(StateError('boom'));
    await Future<void>.delayed(Duration.zero);

    expect(disconnected, 1);
    expect(socket.closed, isTrue);
    expect(connection.status, ConnectionStatus.error);
  });

  test('stream closing during handshake cannot become connected', () async {
    final ready = Completer<void>();
    final socket = FakeSocket(readyCompleter: ready);
    final connection = ChatConnection(socketFactory: () => socket);
    var connected = 0;
    connection.onConnected = () async {
      connected++;
    };

    final connecting = connection.connect();
    await Future<void>.delayed(Duration.zero);
    expect(connection.status, ConnectionStatus.connecting);

    await socket.controller.close();
    await Future<void>.delayed(Duration.zero);
    expect(connection.status, ConnectionStatus.error);

    ready.complete();
    expect(await connecting, isFalse);
    expect(connection.status, ConnectionStatus.error);
    expect(connection.lastError, 'Соединение закрыто сервером');
    expect(connection.isConnected, isFalse);
    expect(socket.closed, isTrue);
    expect(connected, 0);
  });

  test('explicit disconnect does not double-notify', () async {
    final socket = FakeSocket();
    final connection = ChatConnection(socketFactory: () => socket);
    var disconnected = 0;
    connection.onDisconnected = () async {
      disconnected++;
    };

    await connection.connect();
    await connection.disconnect();
    await Future<void>.delayed(Duration.zero);

    expect(disconnected, 1);
    expect(connection.status, ConnectionStatus.disconnected);
  });
}
