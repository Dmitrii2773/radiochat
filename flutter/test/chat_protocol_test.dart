import 'dart:convert';

import 'package:characters/characters.dart';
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

  group('75 Cyrillic characters', () {
    // Limits from esp/main/afsk_common.h: 50-byte blocks, at most 255 of
    // them, 6900 ms per block at 200 baud with PTT keying.
    const maxBlockLen = 50; // MAX_BLOCK_LEN
    const maxAirBlocks = 255; // AFSK_MAX_BLOCKS
    const blockTimeMs = 6900; // BLOCK_TIME_MS
    // ChatController.echoTimeout: after it the sender marks the message
    // failed, so the whole airtime has to fit below.
    const echoTimeoutMs = 38500;

    /// Mirrors afsk_utf8_block_len() in esp/main/afsk_protocol.c: a block
    /// takes MAX_BLOCK_LEN bytes and backs up to a UTF-8 boundary.
    int blockCount(String s) {
      final bytes = utf8.encode(s);
      var start = 0;
      var count = 0;
      while (start < bytes.length) {
        var end = start + maxBlockLen;
        if (end >= bytes.length) {
          count++;
          break;
        }
        while ((bytes[end] & 0xC0) == 0x80) {
          end--;
        }
        start = end;
        count++;
      }
      return count;
    }

    test('fit the ws frame, the air frame and the echo timeout', () {
      final text = 'я' * 75;
      expect(text.characters.length, 75); // the app limit counts graphemes
      expect(utf8.encode(text).length, 150);

      expect(messageFitsFrame('User123', text, id: 'abc123xyz'), isTrue);

      // On air the firmware sends "name: text".
      final air = 'User123: $text';
      expect(utf8.encode(air).length, 159);
      expect(utf8.encode(air).length,
          lessThanOrEqualTo(maxAirBlocks * maxBlockLen));
      expect(blockCount(air), 4);
      expect(blockCount(air) * blockTimeMs, lessThan(echoTimeoutMs));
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
