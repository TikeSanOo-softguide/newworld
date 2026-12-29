import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../core/config/app_config.dart';
import '../../core/constants/app_constants.dart';
import '../../core/network/api_client.dart';
import '../../core/network/app_endpoints.dart';
import '../../core/diagnostics/login_diagnostics.dart';
import '../../core/storage/local_storage.dart';
import '../../core/storage/secure_storage.dart';
import '../lobby/realtime/lobby_socket_service.dart';
import 'password_validation.dart';
import 'no_bet_auto_logout_watcher.dart';

final authServiceProvider = Provider<AuthService>((ref) {
  return AuthService(
    apiClient: ref.watch(apiClientProvider),
    secureStorage: ref.watch(secureStorageProvider),
    localStorageReader: () => ref.read(localStorageProvider),
    lobbySocketService: ref.watch(lobbySocketServiceProvider),
    noBetAutoLogoutWatcher: ref.read(noBetAutoLogoutWatcherProvider.notifier),
  );
});

class AuthResult {
  const AuthResult({
    required this.token,
    required this.csrfToken,
    required this.userId,
    required this.account,
    required this.oldUserFlg,
    this.name,
    this.trialUserFlg = false,
  });

  final String token;
  final String csrfToken;
  final String userId;
  final String account;
  final String? name;
  final bool oldUserFlg;
  final bool trialUserFlg;
}

class AuthException implements Exception {
  AuthException(
    this.message, {
    this.lockedUntil,
    this.sessionExpired = false,
    this.networkFailure = false,
  });

  final String message;
  final int? lockedUntil;
  final bool sessionExpired;
  final bool networkFailure;

  @override
  String toString() => message;
}

class AuthService {
  AuthService({
    required ApiClient apiClient,
    required SecureStorage secureStorage,
    LocalStorage? localStorage,
    LocalStorage Function()? localStorageReader,
    required LobbySocketService lobbySocketService,
    required this.noBetAutoLogoutWatcher,
  }) : _api = apiClient,
       _secure = secureStorage,
       _local = localStorage,
       // Session identity must be readable without remember-me storage.
       // ignore: prefer_initializing_formals
       _localStorageReader = localStorageReader,
       _lobbySocket = lobbySocketService;

  final ApiClient _api;
  final SecureStorage _secure;
  final LocalStorage? _local;
  final LocalStorage Function()? _localStorageReader;
  final LobbySocketService _lobbySocket;
  final NoBetAutoLogoutWatcher noBetAutoLogoutWatcher;
  Future<void>? _logoutInFlight;
  String? _remoteLogoutKey;
  Future<void>? _remoteLogoutFuture;
  int _sessionGeneration = 0;
  int? _exitingGeneration;

  /// Identity of the authenticated session. Asynchronous work captures this
  /// value and must ignore completion after it changes.
  int get sessionGeneration => _sessionGeneration;

  bool get isSessionExiting => _exitingGeneration != null;

  bool isCurrentSession(int generation) => generation == _sessionGeneration;

  /// Starts a new authenticated-session identity after login or restore.
  /// Socket, table-load, and room-request generations stay independent.
  void beginAuthenticatedSession() {
    _sessionGeneration++;
    _exitingGeneration = null;
  }

  void _invalidateSessionIdentity() {
    _exitingGeneration = _sessionGeneration;
    _sessionGeneration++;
  }

  Future<AuthResult> login({
    required String account,
    required String password,
    required bool rememberAccount,
    bool trial = false,
  }) async {
    final stopwatch = Stopwatch()..start();
    LoginDiagnostics.event('auth_service_login_started');

    final trimmed = account.trim();
    if (!trial && (trimmed.isEmpty || password.isEmpty)) {
      throw AuthException('账号或密码不可为空');
    }

    _invalidateSessionIdentity();
    noBetAutoLogoutWatcher.stopSession();
    _lobbySocket.disconnect(
      diagnosticReason: 'auth_service_login',
      diagnosticSessionActive: false,
    );

    try {
      final isCookieTransport = _api.authTransport == AuthTransport.cookie;
      final apiUri = Uri.parse(_api.baseUrl);
      if (!AppConfig.isSafeAuthenticationUri(apiUri)) {
        throw AuthException('登录需要 HTTPS；HTTP 仅允许用于本地开发 API');
      }
      if (isCookieTransport && apiUri.scheme.toLowerCase() != 'https') {
        throw AuthException('Cookie 登录需要 HTTPS，请将 API 地址配置为启用有效证书的 HTTPS 地址');
      }

      final json = await _api.postJson(
        AppEndpoints.login,
        body: {
          'account': trimmed,
          'password': password,
          'equipment': _equipmentLabel(),
          'browser': 'Newsworld',
        },
        diagnosticLabel: 'login',
      );

      final bodyAccessToken = json['accessToken']?.toString() ?? '';
      // Production often sets Secure cookies and omits accessToken when Origin
      // is missing. Flutter uses HTTP + Bearer, so lift the JWT from Set-Cookie.
      final cookieAccessToken = !isCookieTransport && bodyAccessToken.isEmpty
          ? (_api.lastMemberAuthCookieValue ?? '')
          : '';
      final responseToken = bodyAccessToken.isNotEmpty
          ? bodyAccessToken
          : cookieAccessToken;
      final hasCookieSession = responseToken.isEmpty && isCookieTransport
          ? await _api.hasMemberAuthCookie(requireLatestResponse: true)
          : false;
      LoginDiagnostics.event(
        'login_cookie_capture_inspected',
        fields: {
          'setCookieHeaderPresent': _api.lastResponseHadSetCookieHeader,
          'memberAuthCookieReceived': _api.lastResponseHadMemberAuthCookie,
          'memberAuthCookieSecure': _api.lastMemberAuthCookieIsSecure,
          'memberAuthCookieUsable': hasCookieSession,
          'bearerFromAuthCookie': cookieAccessToken.isNotEmpty,
        },
      );
      final token = responseToken.isNotEmpty
          ? responseToken
          : hasCookieSession
          ? AppConstants.cookieSessionMarker
          : '';
      LoginDiagnostics.event(
        'authentication_credential_verified',
        fields: {
          'accessTokenPresent': responseToken.isNotEmpty,
          'accessTokenFromBody': bodyAccessToken.isNotEmpty,
          'accessTokenFromCookie': cookieAccessToken.isNotEmpty,
          'authCookiePresent': hasCookieSession,
        },
      );
      if (token.isEmpty) {
        if (_api.lastMemberAuthCookieIsSecure &&
            apiUri.scheme.toLowerCase() != 'https') {
          throw AuthException(
            '服务器返回了 Secure 登录 Cookie，但当前 API 使用 HTTP。'
            '请将 API 地址配置为启用有效 HTTPS 证书的地址后重试',
          );
        }
        if (isCookieTransport) {
          throw AuthException('服务器未建立 Cookie 登录会话，请检查 HTTPS 和 Cookie 配置');
        }
        if (_api.lastResponseHadMemberAuthCookie) {
          throw AuthException(
            '服务器使用 Cookie 登录，但当前配置为 Bearer。'
            '请启用 HTTPS 并将 AUTH_TRANSPORT 配置为 cookie',
          );
        }
        throw AuthException('服务器未返回访问令牌，请检查 API 的 Bearer 登录配置');
      }

      final responseCsrf = json['csrfToken']?.toString() ?? '';
      final csrf = responseCsrf.isNotEmpty
          ? responseCsrf
          : isCookieTransport
          ? await _api.memberCsrfCookieValue() ?? ''
          : '';
      final userId = json['id']?.toString() ?? '';
      final resolvedAccount = json['account']?.toString() ?? trimmed;
      final name = json['name']?.toString();
      final oldUser = _isOldUser(json['old_user_flg']);
      final trialUser =
          trial ||
          json['trial_user_flg'] == true ||
          json['trial_user_flg'] == 1;

      final storageStopwatch = Stopwatch()..start();
      LoginDiagnostics.event('secure_storage_started');
      await _writeSecureValue(
        'setAuthToken',
        () => _secure.setAuthToken(token),
      );
      await _writeSecureValue(
        'setAuthOrigin',
        () => _secure.setAuthOrigin(_apiOrigin()),
      );
      await _writeSecureValue('setUserId', () => _secure.setUserId(userId));
      await _writeSecureValue('setCsrfToken', () => _secure.setCsrfToken(csrf));
      await _writeSecureValue(
        'setAccount',
        () => _secure.setAccount(resolvedAccount),
      );
      await _writeSecureValue(
        'setDisplayName',
        () => _secure.setDisplayName(name),
      );
      await _writeSecureValue(
        'setOldUserFlag',
        () => _secure.setOldUserFlag(oldUser),
      );
      await _writeSecureValue(
        'setTrialUser',
        () => _secure.setTrialUser(trialUser),
      );
      _remoteLogoutKey = null;
      _remoteLogoutFuture = null;
      LoginDiagnostics.event(
        'secure_storage_completed',
        fields: {'success': true},
        elapsed: storageStopwatch.elapsed,
      );
      if (!trial) {
        await _persistRememberedCredentials(
          rememberAccount: rememberAccount,
          account: trimmed,
          password: password,
        );
      }
      beginAuthenticatedSession();
      noBetAutoLogoutWatcher.startSession(
        token: token,
        memberUserId: int.tryParse(userId),
        diagnosticSource: 'auth_service_login',
      );

      LoginDiagnostics.event(
        'auth_service_login_completed',
        elapsed: stopwatch.elapsed,
      );
      return AuthResult(
        token: token,
        csrfToken: csrf,
        userId: userId,
        account: resolvedAccount,
        name: name,
        oldUserFlg: oldUser,
        trialUserFlg: trialUser,
      );
    } on AuthException {
      rethrow;
    } on ApiException catch (error) {
      if (error.lockedUntil != null || error.message.contains('已被锁定')) {
        throw AuthException(
          '此账号已被锁定',
          lockedUntil:
              error.lockedUntil ??
              DateTime.now().millisecondsSinceEpoch +
                  const Duration(minutes: 3).inMilliseconds,
        );
      }
      throw AuthException(error.message.isEmpty ? '登录失败，请稍后重试' : error.message);
    } on http.ClientException {
      throw AuthException('无法连接服务器，请确认 API 服务已启动', networkFailure: true);
    } on TimeoutException {
      throw AuthException('请求超时，请稍后重试', networkFailure: true);
    } on FormatException {
      throw AuthException('服务器响应格式错误');
    }
  }

  /// Saves or clears Remember Me credentials after a successful non-trial login.
  /// Persistence failures must not undo an otherwise successful login.
  Future<void> _persistRememberedCredentials({
    required bool rememberAccount,
    required String account,
    required String password,
  }) async {
    if (rememberAccount) {
      try {
        await _secure.writeRememberedPassword(password, forAccount: account);
      } catch (error) {
        debugPrint(
          'Remembered password persistence failed: ${error.runtimeType}',
        );
        // Keep the previous account/password pair instead of saving a new
        // account that would no longer match the stored password.
        return;
      }
    } else {
      try {
        await _secure.clearRememberedPassword();
      } catch (error) {
        debugPrint('Remembered password cleanup failed: ${error.runtimeType}');
      }
    }

    try {
      final local = _local ?? _localStorageReader?.call();
      if (local != null) {
        await local.setRememberMe(rememberAccount);
        await local.setRememberedAccount(rememberAccount ? account : null);
      }
    } catch (error) {
      debugPrint('Remembered account persistence failed: ${error.runtimeType}');
    }
  }

  Future<void> _writeSecureValue(
    String operation,
    Future<void> Function() write,
  ) async {
    LoginDiagnostics.event(
      'secure_storage_operation_started',
      fields: {'operation': operation},
    );
    try {
      await write();
      LoginDiagnostics.event(
        'secure_storage_operation_completed',
        fields: {'operation': operation, 'success': true},
      );
    } catch (error, stackTrace) {
      LoginDiagnostics.exception(
        'secure_storage_operation_failed',
        error,
        stackTrace,
        fields: {'operation': operation},
      );
      rethrow;
    }
  }

  Future<T> _readSecureValue<T>(
    String operation,
    Future<T> Function() read,
  ) async {
    LoginDiagnostics.event(
      'secure_storage_operation_started',
      fields: {'operation': operation},
    );
    try {
      final value = await read();
      LoginDiagnostics.event(
        'secure_storage_operation_completed',
        fields: {'operation': operation, 'success': true},
      );
      return value;
    } catch (error, stackTrace) {
      LoginDiagnostics.exception(
        'secure_storage_operation_failed',
        error,
        stackTrace,
        fields: {'operation': operation},
      );
      rethrow;
    }
  }

  Future<void> changePassword({
    required String newPassword,
    required String confirmPassword,
  }) async {
    final next = newPassword.trim();
    if (!RegExp(r'^[A-Za-z0-9]{6,32}$').hasMatch(next)) {
      throw AuthException('只能由6-32位数字和字母组成！');
    }
    if (next != confirmPassword.trim()) {
      throw AuthException('两次密码不同！');
    }

    final token = await _secure.getAuthToken();
    final csrf = await _secure.getCsrfToken();
    try {
      await _api.putJson(
        AppEndpoints.changePassword,
        token: token,
        csrfToken: csrf,
        body: {
          'new_password': next,
          'confirm_password': confirmPassword.trim(),
        },
      );
    } on ApiException catch (error) {
      throw AuthException(error.message.isEmpty ? '修改失败，请稍后重试' : error.message);
    } on http.ClientException {
      throw AuthException('无法连接服务器，请确认 API 服务已启动', networkFailure: true);
    } on TimeoutException {
      throw AuthException('请求超时，请稍后重试', networkFailure: true);
    }
  }

  Future<void> changeMemberPassword({
    required String oldPassword,
    required String newPassword,
    required String confirmPassword,
  }) async {
    final oldPasswordError = validateSettingsOldPassword(oldPassword);
    if (oldPasswordError != null) throw AuthException(oldPasswordError);

    final newPasswordError = validateSettingsNewPassword(newPassword);
    if (newPasswordError != null) throw AuthException(newPasswordError);

    final differsError = validateSettingsPasswordsDiffer(
      oldPassword,
      newPassword,
    );
    if (differsError != null) throw AuthException(differsError);

    final confirmationError = validateSettingsPasswordConfirmation(
      confirmPassword,
      newPassword,
    );
    if (confirmationError != null) throw AuthException(confirmationError);

    final token = await _secure.getAuthToken();
    if (token == null || token.isEmpty) {
      throw AuthException('登录状态已失效，请重新登录', sessionExpired: true);
    }
    final csrf = await _secure.getCsrfToken();

    try {
      await _api.putJson(
        AppEndpoints.changePassword,
        token: token,
        csrfToken: csrf,
        body: {
          'old_password': oldPassword.trim(),
          'new_password': newPassword,
          'confirm_password': confirmPassword,
        },
      );
    } on ApiException catch (error) {
      final sessionExpired =
          error.code == 'TOKEN_INVALID' || error.code == 'SESSION_SUPERSEDED';
      throw AuthException(
        error.message.isEmpty ? '修改失败，请稍后重试' : error.message,
        sessionExpired: sessionExpired,
      );
    } on http.ClientException {
      throw AuthException('无法连接服务器，请确认 API 服务已启动', networkFailure: true);
    } on TimeoutException {
      throw AuthException('请求超时，请稍后重试', networkFailure: true);
    } on FormatException {
      throw AuthException('服务器响应格式错误');
    }
  }

  Future<void> fetchCurrentUser() async {
    final sessionGeneration = _sessionGeneration;
    final token = await _readSecureValue('getAuthToken', _secure.getAuthToken);
    if (!isCurrentSession(sessionGeneration)) return;
    final userId = await _readSecureValue('getUserId', _secure.getUserId);
    if (!isCurrentSession(sessionGeneration)) return;
    if (token == null || token.isEmpty || userId == null || userId.isEmpty) {
      throw AuthException('服务器未返回访问令牌');
    }

    try {
      final json = await _api.getJson(
        AppEndpoints.userById(userId),
        token: token,
        diagnosticLabel: 'fetchCurrentUser',
      );
      if (!isCurrentSession(sessionGeneration)) return;
      final data = json['data'];
      final user = data is Map ? data['user'] : null;
      if (user is! Map) return;
      final account = user['account']?.toString();
      final name = user['name']?.toString();
      final balance = user['balance']?.toString();
      if (account != null && account.isNotEmpty) {
        await _secure.setAccount(account);
      }
      if (!isCurrentSession(sessionGeneration)) return;
      if (name != null && name.isNotEmpty) {
        await _secure.setDisplayName(name);
      }
      if (!isCurrentSession(sessionGeneration)) return;
      await _secure.setBalance(
        balance == null || balance.isEmpty ? '0' : balance,
      );
    } on ApiException catch (error) {
      if (!isCurrentSession(sessionGeneration)) return;
      throw AuthException(error.message.isEmpty ? '读取账号失败' : error.message);
    } on http.ClientException {
      if (!isCurrentSession(sessionGeneration)) return;
      throw AuthException('无法连接服务器，请确认 API 服务已启动', networkFailure: true);
    } on TimeoutException {
      if (!isCurrentSession(sessionGeneration)) return;
      throw AuthException('请求超时，请稍后重试', networkFailure: true);
    }
  }

  Future<bool> restoreSession() async {
    final token = await _readSecureValue('getAuthToken', _secure.getAuthToken);
    final origin = await _readSecureValue(
      'getAuthOrigin',
      _secure.getAuthOrigin,
    );
    final hasSession =
        token != null &&
        token.isNotEmpty &&
        origin == _apiOrigin() &&
        AppConfig.isSafeAuthenticationUri(Uri.parse(_api.baseUrl));
    final hasCredentials =
        hasSession &&
        (token != AppConstants.cookieSessionMarker ||
            await _api.hasMemberAuthCookie());
    if (hasCredentials) {
      beginAuthenticatedSession();
      return true;
    }

    await _api.clearCookies();
    await _secure.clearSession();
    return false;
  }

  Future<void> logout({bool waitForRemote = true, int? sessionGeneration}) {
    if (sessionGeneration != null &&
        sessionGeneration != _sessionGeneration &&
        sessionGeneration != _exitingGeneration) {
      return Future<void>.value();
    }
    final inFlight = _logoutInFlight;
    if (inFlight != null) return inFlight;
    late final Future<void> operation;
    operation = _performLogout(waitForRemote: waitForRemote).whenComplete(() {
      if (identical(_logoutInFlight, operation)) {
        _logoutInFlight = null;
        _exitingGeneration = null;
      }
    });
    _logoutInFlight = operation;
    return operation;
  }

  Future<void> _performLogout({required bool waitForRemote}) async {
    _invalidateSessionIdentity();
    noBetAutoLogoutWatcher.stopSession();
    _lobbySocket.disconnect(
      diagnosticReason: 'auth_service_logout',
      diagnosticSessionActive: false,
    );
    String? token;
    String? userId;
    Object? storageReadError;
    StackTrace? storageReadStackTrace;
    try {
      token = await _secure.getAuthToken();
      userId = await _secure.getUserId();
    } catch (error, stackTrace) {
      storageReadError = error;
      storageReadStackTrace = stackTrace;
    }

    Object? cleanupError;
    StackTrace? cleanupStackTrace;
    try {
      await _secure.clearSession();
    } catch (error, stackTrace) {
      cleanupError = error;
      cleanupStackTrace = stackTrace;
      debugPrint('Local session cleanup failed: ${error.runtimeType}');
    }
    try {
      await _api.clearCookies();
    } catch (error, stackTrace) {
      cleanupError ??= error;
      cleanupStackTrace ??= stackTrace;
      debugPrint('Local cookie cleanup failed: ${error.runtimeType}');
    }
    if (storageReadError == null && userId != null && userId.isNotEmpty) {
      final remoteLogout = _sendRemoteLogout(token, userId);
      if (waitForRemote) {
        await remoteLogout;
      } else {
        unawaited(remoteLogout);
      }
    }
    if (cleanupError != null && cleanupStackTrace != null) {
      Error.throwWithStackTrace(cleanupError, cleanupStackTrace);
    }
    if (storageReadError != null && storageReadStackTrace != null) {
      debugPrint(
        'Could not read the session before logout: '
        '${storageReadError.runtimeType}',
      );
      Error.throwWithStackTrace(storageReadError, storageReadStackTrace);
    }
  }

  Future<void> _sendRemoteLogout(String? token, String userId) {
    final key = '${token ?? ''}:$userId';
    if (_remoteLogoutKey == key && _remoteLogoutFuture != null) {
      return _remoteLogoutFuture!;
    }

    _remoteLogoutKey = key;
    final parsedId = int.tryParse(userId);
    final request = _api
        .postJson(
          AppEndpoints.logout,
          token: token,
          body: {'userId': parsedId ?? userId},
        )
        .then<void>((_) {})
        .catchError((Object error) {
          debugPrint('Member logout request failed: ${error.runtimeType}');
        });
    _remoteLogoutFuture = request;
    return request;
  }

  bool _isOldUser(Object? value) {
    if (value == false || value == 0 || value == '0' || value == 'false') {
      return false;
    }
    return true;
  }

  String _equipmentLabel() {
    return switch (defaultTargetPlatform) {
      TargetPlatform.iOS => 'iOS',
      TargetPlatform.android => 'Android',
      _ => 'Flutter',
    };
  }

  String _apiOrigin() => Uri.parse(_api.baseUrl).origin;
}
