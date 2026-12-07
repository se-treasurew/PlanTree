import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/core/utils/minute_utils.dart';

void main() {
  test('parses colon-separated and compact clock input to exact minutes', () {
    for (final String input in <String>['9:15', '09:15', '915', ' 0915 ']) {
      expect(MinuteUtils.tryParseTimeInput(input), 555, reason: input);
    }
    expect(MinuteUtils.tryParseTimeInput('000'), 0);
    expect(MinuteUtils.tryParseTimeInput('2359'), 1439);
    expect(MinuteUtils.tryParseTimeInput('2400', isEnd: true), 1440);
    expect(MinuteUtils.tryParseTimeInput('24:00', isEnd: true), 1440);
  });

  test('rejects malformed and out-of-range clock input', () {
    for (final String input in <String>[
      '',
      '09',
      '9:5',
      '09:60',
      '24:01',
      '2500',
    ]) {
      expect(MinuteUtils.tryParseTimeInput(input), isNull, reason: input);
      expect(
        MinuteUtils.tryParseTimeInput(input, isEnd: true),
        isNull,
        reason: input,
      );
    }
    expect(MinuteUtils.tryParseTimeInput('24:00'), isNull);
    expect(MinuteUtils.tryParseTimeInput('00:00', isEnd: true), isNull);
  });
}
