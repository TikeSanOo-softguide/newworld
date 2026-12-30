import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/auth/password_validation.dart';

void main() {
  group('settings password validation', () {
    test('accepts 8-30 ASCII letters and digits containing both', () {
      expect(validateSettingsNewPassword('Abcd1234'), isNull);
      expect(validateSettingsNewPassword('A1${'b' * 28}'), isNull);
    });

    test('rejects passwords outside the length boundaries', () {
      expect(validateSettingsNewPassword('Abc1234'), isNotNull);
      expect(validateSettingsNewPassword('A1${'b' * 29}'), isNotNull);
    });

    test(
      'requires ASCII alphanumeric characters with both character types',
      () {
        expect(validateSettingsNewPassword('Abcdefgh'), isNotNull);
        expect(validateSettingsNewPassword('12345678'), isNotNull);
        expect(validateSettingsNewPassword('Abcd123!'), isNotNull);
        expect(validateSettingsNewPassword('Abcd123中'), isNotNull);
      },
    );

    test(
      'rejects matching old and new passwords and mismatched confirmation',
      () {
        expect(
          validateSettingsPasswordsDiffer('Abcd1234', 'Abcd1234'),
          isNotNull,
        );
        expect(
          validateSettingsPasswordConfirmation('Abcd1235', 'Abcd1234'),
          '两次密码不同！',
        );
      },
    );
  });
}
