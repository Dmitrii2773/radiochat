import 'package:flutter_test/flutter_test.dart';
import 'package:radiochat/chat_screen_base.dart';

void main() {
  test('formatTime дополняет часы и минуты нулями', () {
    expect(formatTime(DateTime(2026, 12, 6, 7, 5)), '07:05');
    expect(formatTime(DateTime(2026, 12, 6, 23, 59)), '23:59');
  });

  test('isSameDay сравнивает только дату', () {
    expect(isSameDay(DateTime(2026, 12, 6, 0, 1), DateTime(2026, 12, 6, 23, 59)),
        isTrue);
    expect(isSameDay(DateTime(2026, 12, 6), DateTime(2026, 12, 7)), isFalse);
    expect(isSameDay(DateTime(2025, 12, 6), DateTime(2026, 12, 6)), isFalse);
  });

  test('formatDay: «Сегодня», «Вчера», иначе дата', () {
    final now = DateTime.now();
    expect(formatDay(now), 'Сегодня');
    expect(formatDay(DateTime(now.year, now.month, now.day - 1, 12)), 'Вчера');
    expect(formatDay(DateTime(2020, 3, 9)), '09.03.2020');
  });
}
