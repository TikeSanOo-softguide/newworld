import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/core/diagnostics/login_diagnostics.dart';

void main() {
  test('safe URL omits credentials and query values', () {
    final url = LoginDiagnostics.safeUrl(
      'https://user:password@example.test/api/auth/player_login?token=secret',
    );

    expect(url, 'https://example.test/api/auth/player_login');
    expect(url, isNot(contains('password')));
    expect(url, isNot(contains('secret')));
  });

  test('member URL redacts the member id', () {
    final url = LoginDiagnostics.safeUrl(
      'https://example.test/api/user/users/12345?include=private',
      redactMemberId: true,
    );

    expect(url, 'https://example.test/api/user/users/[REDACTED]');
    expect(url, isNot(contains('12345')));
    expect(url, isNot(contains('private')));
  });

  test('response summary includes presence only for sensitive fields', () {
    final summary = LoginDiagnostics.safeResponseSummary({
      'accessToken': 'jwt-secret',
      'csrfToken': 'csrf-secret',
      'id': 'member-id-secret',
      'account': 'member-account-secret',
      'message': 'private response text',
      'code': 'AUTH_FAILED',
    });

    expect(summary, contains('"accessTokenPresent":true'));
    expect(summary, contains('"csrfTokenPresent":true'));
    expect(summary, contains('"idPresent":true'));
    expect(summary, contains('"messagePresent":true'));
    expect(summary, contains('"code":"AUTH_FAILED"'));
    expect(summary, isNot(contains('jwt-secret')));
    expect(summary, isNot(contains('member-id-secret')));
    expect(summary, isNot(contains('private response text')));
  });

  test('exception diagnostics omit arbitrary exception text', () {
    final messages = <String>[];
    final originalDebugPrint = debugPrint;
    debugPrint = (message, {wrapWidth}) => messages.add(message ?? '');
    try {
      LoginDiagnostics.exception(
        'test_failure',
        const FormatException('password=raw-password'),
        StackTrace.current,
      );
    } finally {
      debugPrint = originalDebugPrint;
    }

    final output = messages.join('\n');
    expect(output, contains('FormatException'));
    expect(output, contains('Response format error'));
    expect(output, isNot(contains('raw-password')));
  });
}
