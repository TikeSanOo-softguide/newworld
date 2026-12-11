import 'dart:async';
import 'dart:convert';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../constants/app_constants.dart';
import '../diagnostics/login_diagnostics.dart';
import '../storage/secure_storage.dart';
import 'api_exception.dart';

export 'api_exception.dart';

final httpClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(
    client: ref.watch(httpClientProvider),
    baseUrl: AppConfig.apiBaseUrl,
    cookieJar: ref.watch(memberCookieJarProvider),
    authTransport: AppConfig.authTransport,
  );
});

/// JSON HTTP client for the member API.
class ApiClient {
  ApiClient({
    required this.client,
    required this.baseUrl,
    this.timeout = const Duration(seconds: 20),
    CookieJar? cookieJar,
    AuthTransport? authTransport,
  }) : cookieJar = cookieJar ?? CookieJar(),
       authTransport = authTransport ?? AppConfig.authTransport;

  final http.Client client;
  final String baseUrl;
  final Duration timeout;
  final CookieJar cookieJar;
  final AuthTransport authTransport;
  Set<String> _lastResponseCookieNames = {};
  bool _lastResponseHadSetCookieHeader = false;
  bool _lastMemberAuthCookieSecure = false;
  String? _lastMemberAuthCookieValue;

  bool get lastResponseHadSetCookieHeader => _lastResponseHadSetCookieHeader;

  bool get lastResponseHadMemberAuthCookie =>
      _lastResponseCookieNames.contains(AppConstants.memberAuthCookieName);

  bool get lastMemberAuthCookieIsSecure => _lastMemberAuthCookieSecure;

  /// JWT from the latest `member_auth_token` Set-Cookie, if present.
  /// Used as a Bearer fallback when the login JSON omits `accessToken`.
  String? get lastMemberAuthCookieValue => _lastMemberAuthCookieValue;

  Uri _uri(String path, [Map<String, String>? query]) {
    final normalizedBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    final uri = Uri.parse('$normalizedBase$normalizedPath');
    if (query == null || query.isEmpty) return uri;
    return uri.replace(queryParameters: query);
  }

  Future<Map<String, String>> _headers(
    Uri uri, {
    String? token,
    String? csrfToken,
    bool includeCsrf = false,
  }) async {
    final useCookieTransport =
        authTransport == AuthTransport.cookie &&
        (token == null || token == AppConstants.cookieSessionMarker);
    final canSendAuth = AppConfig.isSafeAuthenticationUri(uri);
    final cookies = useCookieTransport && canSendAuth
        ? await _loadRequestCookies(uri)
        : <Cookie>[];
    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    };
    if (canSendAuth &&
        !useCookieTransport &&
        token != null &&
        token.isNotEmpty &&
        token != AppConstants.cookieSessionMarker) {
      headers['Authorization'] = 'Bearer $token';
    }
    if (cookies.isNotEmpty) {
      headers['Cookie'] = cookies
          .map((cookie) => '${cookie.name}=${cookie.value}')
          .join('; ');
    }
    final csrfCookie = includeCsrf && useCookieTransport
        ? _cookieValue(cookies, AppConstants.memberCsrfCookieName)
        : null;
    final resolvedCsrf =
        csrfCookie ??
        (csrfToken != null && csrfToken.isNotEmpty ? csrfToken : null);
    if (canSendAuth && resolvedCsrf != null && resolvedCsrf.isNotEmpty) {
      headers['X-CSRF-Token'] = resolvedCsrf;
    }
    return headers;
  }

  String? _cookieValue(List<Cookie> cookies, String name) {
    for (final cookie in cookies) {
      if (cookie.name == name) return cookie.value;
    }
    return null;
  }

  Future<bool> hasMemberAuthCookie({bool requireLatestResponse = false}) async {
    if (requireLatestResponse &&
        !_lastResponseCookieNames.contains(AppConstants.memberAuthCookieName)) {
      return false;
    }
    final cookies = await _loadRequestCookies(_uri('/'));
    return cookies.any(
      (cookie) => cookie.name == AppConstants.memberAuthCookieName,
    );
  }

  Future<String?> memberCsrfCookieValue() async {
    final cookies = await _loadRequestCookies(_uri('/'));
    return _cookieValue(cookies, AppConstants.memberCsrfCookieName);
  }

  Future<String?> cookieHeaderForUrl(String url) async {
    final cookies = await _loadRequestCookies(Uri.parse(url));
    if (cookies.isEmpty) return null;
    return cookies.map((cookie) => '${cookie.name}=${cookie.value}').join('; ');
  }

  Future<List<Cookie>> _loadRequestCookies(Uri uri) async {
    if (!AppConfig.isSafeAuthenticationUri(uri)) return const [];
    final cookies = await cookieJar.loadForRequest(uri);
    if (uri.scheme == 'https') return cookies;
    return cookies.where((cookie) => !cookie.secure).toList(growable: false);
  }

  Future<void> clearCookies() => cookieJar.deleteAll();

  Future<void> _saveResponseCookies(Uri uri, http.Response response) async {
    final header = response.headers['set-cookie'];
    _lastResponseCookieNames = {};
    _lastResponseHadSetCookieHeader = header != null && header.isNotEmpty;
    _lastMemberAuthCookieSecure = false;
    _lastMemberAuthCookieValue = null;
    if (header == null || header.isEmpty) return;

    final cookies = <Cookie>[];
    for (final value in header.split(RegExp(r',(?=\s*[^=;,\s]+=)'))) {
      try {
        cookies.add(Cookie.fromSetCookieValue(value.trim()));
      } on FormatException {
        throw const FormatException('Server returned an invalid cookie');
      }
    }
    _lastResponseCookieNames = cookies.map((cookie) => cookie.name).toSet();
    Cookie? memberAuth;
    for (final cookie in cookies) {
      if (cookie.name == AppConstants.memberAuthCookieName) {
        memberAuth = cookie;
        break;
      }
    }
    final memberAuthValue = memberAuth?.value;
    _lastMemberAuthCookieValue =
        memberAuthValue != null && memberAuthValue.isNotEmpty
        ? memberAuthValue
        : null;
    _lastMemberAuthCookieSecure = memberAuth?.secure ?? false;
    if (authTransport == AuthTransport.cookie &&
        AppConfig.isSafeAuthenticationUri(uri)) {
      await cookieJar.saveFromResponse(uri, cookies);
    }
  }

  Future<Map<String, dynamic>> getJson(
    String path, {
    Map<String, String>? query,
    String? token,
    String? diagnosticLabel,
  }) {
    final uri = _uri(path, query);
    return _send(
      method: 'GET',
      uri: uri,
      diagnosticLabel: diagnosticLabel,
      request: () async =>
          client.get(uri, headers: await _headers(uri, token: token)),
    );
  }

  Future<Map<String, dynamic>> postJson(
    String path, {
    Map<String, dynamic>? body,
    String? token,
    String? csrfToken,
    String? diagnosticLabel,
  }) {
    final uri = _uri(path);
    return _send(
      method: 'POST',
      uri: uri,
      diagnosticLabel: diagnosticLabel,
      request: () async => client.post(
        uri,
        headers: await _headers(
          uri,
          token: token,
          csrfToken: csrfToken,
          includeCsrf: true,
        ),
        body: body == null ? null : jsonEncode(body),
      ),
    );
  }

  Future<Map<String, dynamic>> patchJson(
    String path, {
    Map<String, dynamic>? body,
    String? token,
    String? csrfToken,
  }) {
    final uri = _uri(path);
    return _send(
      method: 'PATCH',
      uri: uri,
      request: () async => client.patch(
        uri,
        headers: await _headers(
          uri,
          token: token,
          csrfToken: csrfToken,
          includeCsrf: true,
        ),
        body: body == null ? null : jsonEncode(body),
      ),
    );
  }

  Future<Map<String, dynamic>> putJson(
    String path, {
    Map<String, dynamic>? body,
    String? token,
    String? csrfToken,
  }) {
    final uri = _uri(path);
    return _send(
      method: 'PUT',
      uri: uri,
      request: () async => client.put(
        uri,
        headers: await _headers(
          uri,
          token: token,
          csrfToken: csrfToken,
          includeCsrf: true,
        ),
        body: body == null ? null : jsonEncode(body),
      ),
    );
  }

  Future<Map<String, dynamic>> _send({
    required String method,
    required Uri uri,
    required Future<http.Response> Function() request,
    String? diagnosticLabel,
  }) async {
    final stopwatch = Stopwatch()..start();
    final diagnosticUrl = diagnosticLabel == null
        ? null
        : LoginDiagnostics.safeUrl(
            uri.toString(),
            redactMemberId: diagnosticLabel == 'fetchCurrentUser',
          );
    if (diagnosticLabel != null) {
      LoginDiagnostics.event(
        'http_request_started',
        fields: {
          'label': diagnosticLabel,
          'method': method,
          'url': diagnosticUrl,
        },
      );
    }

    late final http.Response response;
    try {
      response = await request().timeout(timeout);
    } catch (error, stackTrace) {
      if (diagnosticLabel != null) {
        LoginDiagnostics.exception(
          'http_request_failed',
          error,
          stackTrace,
          fields: {
            'label': diagnosticLabel,
            'method': method,
            'url': diagnosticUrl,
          },
          elapsed: stopwatch.elapsed,
        );
      }
      rethrow;
    }

    if (diagnosticLabel != null) {
      LoginDiagnostics.event(
        'http_response_received',
        fields: {
          'label': diagnosticLabel,
          'method': method,
          'statusCode': response.statusCode,
          'url': diagnosticUrl,
        },
        elapsed: stopwatch.elapsed,
      );
    }

    try {
      await _saveResponseCookies(uri, response);
      return _decode(
        response,
        diagnosticLabel: diagnosticLabel,
        elapsed: stopwatch.elapsed,
      );
    } catch (error, stackTrace) {
      if (diagnosticLabel != null) {
        LoginDiagnostics.exception(
          'http_response_processing_failed',
          error,
          stackTrace,
          fields: {'label': diagnosticLabel, 'statusCode': response.statusCode},
          elapsed: stopwatch.elapsed,
        );
      }
      rethrow;
    }
  }

  Map<String, dynamic> _decode(
    http.Response response, {
    String? diagnosticLabel,
    Duration? elapsed,
  }) {
    Map<String, dynamic> decoded = {};
    if (response.body.isNotEmpty) {
      final dynamic raw = jsonDecode(response.body);
      if (raw is Map<String, dynamic>) {
        decoded = raw;
      } else if (raw is Map) {
        decoded = Map<String, dynamic>.from(raw);
      } else {
        decoded = {'data': raw};
      }
    }

    if (diagnosticLabel != null) {
      LoginDiagnostics.event(
        'http_response_parsed',
        fields: {
          'label': diagnosticLabel,
          'statusCode': response.statusCode,
          'safeFields': LoginDiagnostics.safeResponseSummary(decoded),
        },
        elapsed: elapsed,
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final rawMessage =
          decoded['message']?.toString() ??
          decoded['error']?.toString() ??
          '请求失败（${response.statusCode}）';
      final locked = decoded['lockedUntil'];
      throw ApiException(
        statusCode: response.statusCode,
        message: chineseMessage(rawMessage),
        code: decoded['error']?.toString(),
        supersededIp: decoded['supersededIp']?.toString(),
        lockedUntil: locked is num ? locked.toInt() : null,
      );
    }

    return decoded;
  }
}
