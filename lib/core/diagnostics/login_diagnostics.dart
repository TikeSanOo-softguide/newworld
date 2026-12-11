import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../network/api_exception.dart';

abstract final class LoginDiagnostics {
  static bool get enabled => kDebugMode;

  static String get buildMode {
    if (kDebugMode) return 'debug';
    if (kProfileMode) return 'profile';
    return 'release';
  }

  static void event(
    String name, {
    Map<String, Object?> fields = const {},
    Duration? elapsed,
  }) {
    if (!kDebugMode) return;

    final details = <String, Object?>{
      ...fields,
      if (elapsed != null) 'elapsedMs': elapsed.inMilliseconds,
    };
    final encoded = jsonEncode(details);
    debugPrint(
      '[LoginDiag] ${DateTime.now().toUtc().toIso8601String()} $name $encoded',
    );
  }

  static void exception(
    String name,
    Object error,
    StackTrace stackTrace, {
    Map<String, Object?> fields = const {},
    Duration? elapsed,
  }) {
    if (!kDebugMode) return;

    event(
      name,
      fields: {
        ...fields,
        'exceptionType': error.runtimeType.toString(),
        'error': _safeErrorSummary(error),
      },
      elapsed: elapsed,
    );
    debugPrintStack(stackTrace: stackTrace, label: '[LoginDiag] $name stack');
  }

  static String safeUrl(String value, {bool redactMemberId = false}) {
    final uri = Uri.tryParse(value);
    if (uri == null || uri.host.isEmpty) return '<invalid-url>';

    var path = uri.path;
    if (redactMemberId) {
      path = path.replaceFirstMapped(
        RegExp(r'(/user/users/)[^/]+'),
        (match) => '${match[1]}[REDACTED]',
      );
    }

    return '${uri.scheme}://${uri.host}'
        '${uri.hasPort ? ':${uri.port}' : ''}$path';
  }

  static String safeResponseSummary(Map<String, dynamic> response) {
    final code = response['code'];
    final safeCode =
        code is String && RegExp(r'^[A-Z][A-Z0-9_]{0,63}$').hasMatch(code)
        ? code
        : null;
    final data = response['data'];
    final hasNestedBackendError =
        data is Map &&
        (data.containsKey('error') || data.containsKey('details'));
    final backendError = data is Map ? data['error'] ?? data['details'] : null;

    return jsonEncode({
      'accessTokenPresent': _hasValue(response['accessToken']),
      'csrfTokenPresent': _hasValue(response['csrfToken']),
      'idPresent': _hasValue(response['id']),
      'messagePresent': response.containsKey('message'),
      'errorPresent': response.containsKey('error'),
      'nestedBackendErrorPresent': hasNestedBackendError,
      if (hasNestedBackendError)
        'nestedBackendErrorCategory': _safeBackendErrorCategory(backendError),
      'code': ?safeCode,
    });
  }

  static String _safeBackendErrorCategory(Object? value) {
    final text = value?.toString() ?? '';
    final match = RegExp(
      r'\b(ER_[A-Z0-9_]+|ECONNREFUSED|ETIMEDOUT|ENOTFOUND|EAI_AGAIN|'
      r'Sequelize[A-Za-z]+|JsonWebTokenError|TokenExpiredError|'
      r'SyntaxError|TypeError|ReferenceError)\b',
    ).firstMatch(text);
    return match?.group(1) ?? 'unclassified';
  }

  static bool _hasValue(Object? value) =>
      value != null && value.toString().isNotEmpty;

  static String _safeErrorSummary(Object error) {
    if (error is ApiException) {
      return 'HTTP response rejected (status ${error.statusCode})';
    }
    if (error is TimeoutException) return 'Operation timed out';
    if (error is FormatException) return 'Response format error';
    return switch (error.runtimeType.toString()) {
      'ClientException' || 'SocketException' => 'Network request failed',
      'PlatformException' => 'Platform operation failed',
      _ => 'Details omitted',
    };
  }
}
