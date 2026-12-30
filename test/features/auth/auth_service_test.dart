import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:newsworld/core/config/app_config.dart';
import 'package:newsworld/core/constants/app_constants.dart';
import 'package:newsworld/core/network/api_client.dart';
import 'package:newsworld/core/storage/local_storage.dart';
import 'package:newsworld/core/storage/secure_storage.dart';
import 'package:newsworld/features/auth/auth_service.dart';
import 'package:newsworld/features/auth/no_bet_auto_logout_watcher.dart';
import 'package:newsworld/features/lobby/realtime/lobby_socket_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late _MemorySecureStorage storage;
  late _TestApiClient api;
  late LocalStorage localStorage;
  late _TestSocketService socket;
  late _TestWatcher watcher;
  late AuthService service;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = _MemorySecureStorage();
    api = _TestApiClient();
    localStorage = LocalStorage(await SharedPreferences.getInstance());
    socket = _TestSocketService();
    watcher = _TestWatcher();
    service = AuthService(
      apiClient: api,
      secureStorage: storage,
      localStorage: localStorage,
      lobbySocketService: socket,
      noBetAutoLogoutWatcher: watcher,
    );
  });

  test('login accepts a body token in cookie-configured mode', () async {
    api.response = {
      'accessToken': 'member-jwt',
      'csrfToken': 'csrf-token',
      'id': '73',
      'account': 'member',
      'old_user_flg': true,
    };

    final result = await service.login(
      account: 'member',
      password: 'password',
      rememberAccount: false,
    );

    expect(result.token, 'member-jwt');
    expect(storage.authToken, 'member-jwt');
    expect(storage.authOrigin, 'https://api.example.test');
    expect(api.cookieChecks, 0);
  });

  test('login accepts a member cookie when the body token is absent', () async {
    api
      ..response = {
        'csrfToken': 'csrf-token',
        'id': '73',
        'account': 'member',
        'old_user_flg': true,
      }
      ..hasCookie = true;

    final result = await service.login(
      account: 'member',
      password: 'password',
      rememberAccount: false,
    );

    expect(result.token, AppConstants.cookieSessionMarker);
    expect(storage.authToken, AppConstants.cookieSessionMarker);
    expect(api.cookieChecks, 1);
  });

  test(
    'restoreSession restores cookie sessions and rejects expired cookies',
    () async {
      storage
        ..authToken = AppConstants.cookieSessionMarker
        ..authOrigin = 'https://api.example.test'
        ..userId = '73';
      api.hasCookie = true;

      expect(await service.restoreSession(), isTrue);

      api.hasCookie = false;
      expect(await service.restoreSession(), isFalse);
      expect(storage.clearSessionCalls, 1);
      expect(api.clearCookieCalls, 1);
    },
  );

  test(
    'restoreSession rejects credentials stored for another origin',
    () async {
      storage
        ..authToken = 'member-jwt'
        ..authOrigin = 'https://old.example.test'
        ..userId = '73';

      expect(await service.restoreSession(), isFalse);
      expect(storage.clearSessionCalls, 1);
      expect(api.clearCookieCalls, 1);
    },
  );

  test('logout clears local credentials and persisted cookies', () async {
    storage
      ..authToken = 'member-jwt'
      ..authOrigin = 'https://api.example.test'
      ..userId = '73';

    await service.logout();

    expect(storage.clearSessionCalls, 1);
    expect(api.clearCookieCalls, 1);
    expect(socket.disconnectCalls, 1);
  });

  test('concurrent logout requests share one cleanup', () async {
    storage
      ..authToken = 'member-jwt'
      ..authOrigin = 'https://api.example.test'
      ..userId = '73';
    api.holdLogout = Completer<void>();

    final first = service.logout();
    final second = service.logout();
    expect(identical(first, second), isTrue);
    api.holdLogout!.complete();
    await Future.wait([first, second]);

    expect(storage.clearSessionCalls, 1);
    expect(socket.disconnectCalls, 1);
    expect(api.logoutCalls, 1);
  });

  test('stale session logout cannot clear a newer session', () async {
    storage
      ..authToken = 'member-jwt'
      ..authOrigin = 'https://api.example.test'
      ..userId = '73';
    service.beginAuthenticatedSession();
    final staleGeneration = service.sessionGeneration;

    await service.logout(sessionGeneration: staleGeneration);
    service.beginAuthenticatedSession();
    storage
      ..authToken = 'new-jwt'
      ..userId = '99';

    await service.logout(sessionGeneration: staleGeneration);

    expect(storage.authToken, 'new-jwt');
    expect(storage.userId, '99');
    expect(storage.clearSessionCalls, 1);
  });

  test('remote logout failure still clears local authentication', () async {
    storage
      ..authToken = 'member-jwt'
      ..authOrigin = 'https://api.example.test'
      ..userId = '73';
    api.failLogout = true;

    await service.logout();

    expect(storage.authToken, isNull);
    expect(storage.clearSessionCalls, 1);
    expect(api.clearCookieCalls, 1);
    expect(socket.disconnectCalls, 1);
  });

  test('first-login password change does not log out', () async {
    storage
      ..authToken = 'member-jwt'
      ..csrfToken = 'csrf-token'
      ..userId = '73';
    service.beginAuthenticatedSession();

    await service.changePassword(
      newPassword: 'New12345',
      confirmPassword: 'New12345',
    );

    expect(api.putCalls, 1);
    expect(api.logoutCalls, 0);
    expect(storage.authToken, 'member-jwt');
    expect(storage.clearSessionCalls, 0);
  });

  test('fetchCurrentUser writes profile for the current session', () async {
    storage
      ..authToken = 'member-jwt'
      ..userId = '73';
    service.beginAuthenticatedSession();
    api.userResponse = {
      'data': {
        'user': {'account': 'member', 'name': 'Member', 'balance': '2500'},
      },
    };

    await service.fetchCurrentUser();

    expect(storage.account, 'member');
    expect(storage.displayName, 'Member');
    expect(storage.balance, '2500');
  });

  test('stale fetchCurrentUser cannot restore a logged-out session', () async {
    storage
      ..authToken = 'member-jwt'
      ..userId = '73'
      ..account = 'member'
      ..displayName = 'Member'
      ..balance = '2500';
    service.beginAuthenticatedSession();
    api.holdGet = Completer<void>();
    api.userResponse = {
      'data': {
        'user': {'account': 'late-member', 'name': 'Late', 'balance': '1111'},
      },
    };

    final fetch = service.fetchCurrentUser();
    await service.logout(waitForRemote: false);
    api.holdGet!.complete();
    await fetch;

    expect(storage.authToken, isNull);
    expect(storage.account, isNull);
    expect(storage.displayName, isNull);
    expect(storage.balance, '0');
  });

  test('stale fetchCurrentUser cannot overwrite a newer login', () async {
    storage
      ..authToken = 'member-jwt'
      ..userId = '73'
      ..account = 'member'
      ..balance = '2500';
    service.beginAuthenticatedSession();
    api.holdGet = Completer<void>();
    api.userResponse = {
      'data': {
        'user': {'account': 'old-member', 'name': 'Old', 'balance': '1111'},
      },
    };

    final fetch = service.fetchCurrentUser();
    await service.logout(waitForRemote: false);
    storage
      ..authToken = 'new-jwt'
      ..userId = '99'
      ..account = 'new-member'
      ..displayName = 'New'
      ..balance = '9999';
    service.beginAuthenticatedSession();
    api.holdGet!.complete();
    await fetch;

    expect(storage.account, 'new-member');
    expect(storage.displayName, 'New');
    expect(storage.balance, '9999');
    expect(storage.authToken, 'new-jwt');
  });
}

class _TestApiClient extends ApiClient {
  _TestApiClient()
    : super(
        client: _NoopClient(),
        baseUrl: 'https://api.example.test/api',
        authTransport: AuthTransport.cookie,
      );

  Map<String, dynamic> response = const {};
  Map<String, dynamic> userResponse = const {};
  bool hasCookie = false;
  bool lastSetCookie = false;
  bool lastMemberCookie = false;
  bool lastMemberCookieSecure = false;
  int cookieChecks = 0;
  int clearCookieCalls = 0;
  int logoutCalls = 0;
  int putCalls = 0;
  bool failLogout = false;
  Completer<void>? holdLogout;
  Completer<void>? holdGet;

  @override
  bool get lastResponseHadSetCookieHeader => lastSetCookie;

  @override
  bool get lastResponseHadMemberAuthCookie => lastMemberCookie;

  @override
  bool get lastMemberAuthCookieIsSecure => lastMemberCookieSecure;

  @override
  Future<Map<String, dynamic>> postJson(
    String path, {
    Map<String, dynamic>? body,
    String? token,
    String? csrfToken,
    String? diagnosticLabel,
  }) async {
    lastSetCookie = hasCookie;
    lastMemberCookie = hasCookie;
    if (path.contains('player_logout')) {
      logoutCalls++;
      if (holdLogout != null) await holdLogout!.future;
      if (failLogout) {
        throw ApiException(statusCode: 500, message: 'logout failed');
      }
    }
    return response;
  }

  @override
  Future<Map<String, dynamic>> getJson(
    String path, {
    Map<String, String>? query,
    String? token,
    String? diagnosticLabel,
  }) async {
    if (holdGet != null) await holdGet!.future;
    return userResponse;
  }

  @override
  Future<Map<String, dynamic>> putJson(
    String path, {
    Map<String, dynamic>? body,
    String? token,
    String? csrfToken,
  }) async {
    putCalls++;
    return const {'success': true};
  }

  @override
  Future<bool> hasMemberAuthCookie({bool requireLatestResponse = false}) async {
    cookieChecks++;
    if (requireLatestResponse && !lastMemberCookie) return false;
    return hasCookie;
  }

  @override
  Future<String?> memberCsrfCookieValue() async =>
      hasCookie ? 'cookie-csrf' : null;

  @override
  Future<void> clearCookies() async {
    clearCookieCalls++;
    hasCookie = false;
  }
}

class _MemorySecureStorage extends SecureStorage {
  _MemorySecureStorage() : super(const FlutterSecureStorage());

  String? authToken;
  String? authOrigin;
  String? userId;
  String? csrfToken;
  String? account;
  String? displayName;
  String balance = '0';
  int clearSessionCalls = 0;

  @override
  Future<String?> getAuthToken() async => authToken;

  @override
  Future<void> setAuthToken(String? token) async {
    authToken = token;
  }

  @override
  Future<String?> getAuthOrigin() async => authOrigin;

  @override
  Future<void> setAuthOrigin(String? origin) async {
    authOrigin = origin;
  }

  @override
  Future<String?> getUserId() async => userId;

  @override
  Future<void> setUserId(String? value) async {
    userId = value;
  }

  @override
  Future<void> clearSession() async {
    clearSessionCalls++;
    authToken = null;
    authOrigin = null;
    userId = null;
    csrfToken = null;
    account = null;
    displayName = null;
    balance = '0';
  }

  @override
  Future<String?> getCsrfToken() async => csrfToken;

  @override
  Future<void> setCsrfToken(String? token) async {
    csrfToken = token;
  }

  @override
  Future<void> setAccount(String? value) async {
    account = value;
  }

  @override
  Future<void> setDisplayName(String? name) async {
    displayName = name;
  }

  @override
  Future<void> setBalance(String? value) async {
    balance = value == null || value.isEmpty ? '0' : value;
  }

  @override
  Future<void> setOldUserFlag(bool value) async {}

  @override
  Future<void> setTrialUser(bool value) async {}

  String? rememberedPassword;
  String? rememberedPasswordAccount;

  @override
  Future<String?> readRememberedPassword({String? forAccount}) async {
    if (rememberedPassword == null || rememberedPassword!.isEmpty) {
      return null;
    }
    if (forAccount != null && rememberedPasswordAccount != forAccount.trim()) {
      return null;
    }
    return rememberedPassword;
  }

  @override
  Future<void> writeRememberedPassword(
    String password, {
    required String forAccount,
  }) async {
    rememberedPassword = password;
    rememberedPasswordAccount = forAccount.trim();
  }

  @override
  Future<void> clearRememberedPassword() async {
    rememberedPassword = null;
    rememberedPasswordAccount = null;
  }
}

class _TestSocketService extends LobbySocketService {
  _TestSocketService() : super(apiBaseUrl: 'https://api.example.test/api');

  int disconnectCalls = 0;

  @override
  void disconnect({
    bool resetSession = true,
    String diagnosticReason = 'explicit_disconnect',
    bool? diagnosticSessionActive,
  }) {
    disconnectCalls++;
  }
}

class _TestWatcher extends NoBetAutoLogoutWatcher {
  @override
  void startSession({
    required String token,
    required int? memberUserId,
    String diagnosticSource = 'unspecified',
  }) {}

  @override
  void stopSession() {}
}

class _NoopClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    throw UnimplementedError();
  }
}
