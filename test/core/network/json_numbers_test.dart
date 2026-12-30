import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/core/network/json_numbers.dart';

void main() {
  test('parseJsonInt keeps the existing integer JSON rules', () {
    expect(parseJsonInt(null), isNull);
    expect(parseJsonInt(''), isNull);
    expect(parseJsonInt('   '), isNull);
    expect(parseJsonInt(' 12 '), 12);
    expect(parseJsonInt(12), 12);
    expect(parseJsonInt(-7), -7);
    expect(parseJsonInt('12'), 12);
    expect(parseJsonInt('-7'), -7);
    expect(parseJsonInt(1.9), 1);
    expect(parseJsonInt(-1.9), -1);
    expect(parseJsonInt('1.9'), isNull);
    expect(parseJsonInt('-1.9'), isNull);
    expect(parseJsonInt('abc'), isNull);
    expect(parseJsonInt(true), isNull);
    expect(parseJsonInt('1e3'), isNull);
    expect(parseJsonInt(9007199254740993), 9007199254740993);
    expect(parseJsonInt('9007199254740993'), 9007199254740993);
    expect(parseJsonInt('9223372036854775807'), 9223372036854775807);
    expect(parseJsonInt('9223372036854775808'), isNull);
    expect(parseJsonInt('-9223372036854775809'), isNull);
    expect(() => parseJsonInt(double.nan), throwsUnsupportedError);
    expect(() => parseJsonInt(double.infinity), throwsUnsupportedError);
    expect(() => parseJsonInt(double.negativeInfinity), throwsUnsupportedError);
    expect(parseJsonInt('NaN'), isNull);
    expect(parseJsonInt('Infinity'), isNull);
    expect(parseJsonInt('-Infinity'), isNull);
  });

  test('parseJsonNum keeps the existing num JSON rules', () {
    expect(parseJsonNum(null), isNull);
    expect(parseJsonNum(''), isNull);
    expect(parseJsonNum('   '), isNull);
    expect(parseJsonNum(' 12 '), 12);
    expect(parseJsonNum(12), 12);
    expect(parseJsonNum(-7), -7);
    expect(parseJsonNum('12'), 12);
    expect(parseJsonNum('-7'), -7);
    expect(parseJsonNum(1.9), 1.9);
    expect(parseJsonNum(-1.9), -1.9);
    expect(parseJsonNum('1.9'), 1.9);
    expect(parseJsonNum('-1.9'), -1.9);
    expect(parseJsonNum('970.50'), 970.5);
    expect(parseJsonNum('abc'), isNull);
    expect(parseJsonNum(true), isNull);
    expect(parseJsonNum('1e3'), 1000.0);
    expect(parseJsonNum(9007199254740993), 9007199254740993);
    expect(parseJsonNum('9007199254740993'), 9007199254740993);
    expect(parseJsonNum('9223372036854775808'), 9223372036854776000.0);
    expect(parseJsonNum(double.nan)?.isNaN, isTrue);
    expect(parseJsonNum('NaN')?.isNaN, isTrue);
    expect(parseJsonNum(double.infinity), double.infinity);
    expect(parseJsonNum(double.negativeInfinity), double.negativeInfinity);
    expect(parseJsonNum('Infinity'), double.infinity);
    expect(parseJsonNum('-Infinity'), double.negativeInfinity);
  });
}
