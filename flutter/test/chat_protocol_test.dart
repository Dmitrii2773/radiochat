import 'package:flutter_test/flutter_test.dart';
import 'package:radiochat/chat_protocol.dart';

void main() {
  group('buildMessageFrame', () {
    test('new frame includes id', () {
      final frame = buildMessageFrame('User', 'Hello', id: 'abc123');
      expect(frame, 'msg:User:abc123:Hello');
    });

    test('legacy frame omits id', () {
      final frame = buildMessageFrame('User', 'Hello');
      expect(frame, 'msg:User:Hello');
    });
  });

  group('validateName', () {
    test('mirrors firmware name_is_valid', () {
      expect(validateName('Дима'), isNull);
      expect(validateName(''), isNotNull);
      expect(validateName('a:b'), isNotNull);
      expect(validateName('System'), isNotNull);
      expect(validateName('SystemAdmin'), isNotNull);
      expect(validateName('hist'), isNotNull);
      expect(validateName('ping'), isNotNull);
      expect(validateName('history'), isNull);
      expect(validateName('system'), isNull);
      expect(validateName('Ж' * 15), isNull);
      expect(validateName('Ж' * 16), isNotNull);
    });
  });

  group('parseIncomingFrame', () {
    test('parses new from:<id>:text', () {
      final f = parseIncomingFrame('User:abc123:Hello world');
      expect(f.kind, IncomingKind.chat);
      expect(f.from, 'User');
      expect(f.id, 'abc123');
      expect(f.text, 'Hello world');
      expect(f.echoKey, 'abc123');
    });

    test('parses legacy from:text', () {
      final f = parseIncomingFrame('User:Hello world');
      expect(f.kind, IncomingKind.chat);
      expect(f.from, 'User');
      expect(f.id, '');
      expect(f.text, 'Hello world');
      expect(f.echoKey, 'User:Hello world');
    });

    test('legacy text with colon is not split into id', () {
      final f = parseIncomingFrame('User:Встреча в 12:30, приходи');
      expect(f.id, '');
      expect(f.text, 'Встреча в 12:30, приходи');
      expect(f.echoKey, 'User:Встреча в 12:30, приходи');

      final g = parseIncomingFrame('User:Внимание: сбор у входа');
      expect(g.id, '');
      expect(g.text, 'Внимание: сбор у входа');
    });

    test('id frame keeps colons inside text', () {
      final f = parseIncomingFrame('Remote:r7:Встреча в 12:30');
      expect(f.id, 'r7');
      expect(f.text, 'Встреча в 12:30');
    });

    test('parses history with id', () {
      final f = parseIncomingFrame('hist:User:abc123:Hello');
      expect(f.kind, IncomingKind.chat);
      expect(f.from, 'User');
      expect(f.id, 'abc123');
      expect(f.text, 'Hello');
      expect(f.isHistory, true);
    });

    test('ignores empty frames', () {
      expect(parseIncomingFrame('').kind, IncomingKind.ignore);
      expect(parseIncomingFrame('   ').kind, IncomingKind.ignore);
    });

    test('pings are recognized', () {
      expect(parseIncomingFrame('ping').kind, IncomingKind.ping);
    });

    test('system messages are recognized', () {
      final f = parseIncomingFrame('System:Radio ready');
      expect(f.kind, IncomingKind.system);
      expect(f.text, 'Radio ready');
    });

    test('channel busy notice is flagged explicitly', () {
      final f = parseIncomingFrame(
          'System:Канал занят, сообщение не отправлено');
      expect(f.kind, IncomingKind.system);
      expect(f.text, 'Канал занят, сообщение не отправлено');
      expect(f.isChannelBusy, isTrue);
      expect(f.isTxQueueFull, isFalse);
    });

    test('tx queue full notice is flagged separately', () {
      final f = parseIncomingFrame(
          'System:Очередь передачи занята, сообщение не отправлено');
      expect(f.kind, IncomingKind.system);
      expect(f.isChannelBusy, isFalse);
      expect(f.isTxQueueFull, isTrue);
    });

    test('bcl disabled notice is flagged by prefix', () {
      final status = parseIncomingFrame('System:BCL выключен');
      expect(status.kind, IncomingKind.system);
      expect(status.isBclDisabled, isTrue);
      expect(status.isChannelBusy, isFalse);
      expect(status.isTxQueueFull, isFalse);

      final toggle = parseIncomingFrame(
          'System:BCL выключен оператором Димас');
      expect(toggle.isBclDisabled, isTrue);
    });

    test('bcl enabled notice is not flagged as disabled', () {
      final f = parseIncomingFrame('System:BCL включен оператором Димас');
      expect(f.isBclDisabled, isFalse);
    });

    test('other system notices are not flagged', () {
      final f = parseIncomingFrame('System:Слишком быстро');
      expect(f.kind, IncomingKind.system);
      expect(f.isChannelBusy, isFalse);
      expect(f.isTxQueueFull, isFalse);
      expect(f.isBclDisabled, isFalse);
    });

    test('partial busy text is not flagged', () {
      final f = parseIncomingFrame('System:Канал занят');
      expect(f.isChannelBusy, isFalse);
    });

    test('chat frames are not flagged', () {
      final f = parseIncomingFrame('User:abc123:Hello');
      expect(f.isChannelBusy, isFalse);
      expect(f.isTxQueueFull, isFalse);
    });
  });

  group('echoKeyFor', () {
    test('returns id when present', () {
      expect(echoKeyFor('User', 'Hello', id: 'x1'), 'x1');
    });

    test('falls back to name:text without id', () {
      expect(echoKeyFor('User', 'Hello'), 'User:Hello');
    });
  });

  group('messageFitsFrame', () {
    test('counts bytes correctly for cyrillic with id', () {
      const name = 'User';
      const text = 'Проверка'; // 16 bytes UTF-8
      const id = 'abc123'; // 6 bytes
      // 'msg:' + 'User' + ':' + id + ':' + text
      // = 4 + 4 + 1 + 6 + 1 + 16 = 32 bytes
      expect(messageFitsFrame(name, text, id: id), true);
    });
  });

  group('isBclCommand', () {
    test('recognizes toggle and status commands', () {
      expect(isBclCommand('/*bcl*/'), true);
      expect(isBclCommand('/*bcl?*/'), true);
    });

    test('rejects anything else, including prefixes', () {
      expect(isBclCommand('/*bcl*/ '), false);
      expect(isBclCommand(' /*bcl*/'), false);
      expect(isBclCommand('/*bcl*/x'), false);
      expect(isBclCommand('/*BCL*/'), false);
      expect(isBclCommand('hello'), false);
      expect(isBclCommand(''), false);
    });
  });
}
