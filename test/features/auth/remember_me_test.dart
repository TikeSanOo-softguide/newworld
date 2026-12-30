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
  late AuthService service;

  const rememberedPassword = 'saved-secret';

  Future<void> seedRememberedCredentials() async {
    await localStorage.setRememberMe(true);
    await localStorage.setRememberedAccount('member');
    await storage.writeRememberedPassword(
      rememberedPassword,
      forAccount: 'member',
    );
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = _MemorySecureStorage();
    api = _TestApiClient()
      ..response = {
        'accessToken': 'member-jwt',
        'csrfToken': 'csrf-token',
        'id': '73',
        'account': 'member',
        'old_user_flg': true,
      };
    localStorage = LocalStorage(await SharedPreferences.getInstance());
    service = AuthService(
      apiClient: api,
      secureStorage: storage,
      localStorage: localStorage,
      lobbySocketService: _TestSocketService(),
      noBetAutoLogoutWatcher: _TestWatcher(),
    );
  });

  test(
    'successful login with Remember Me checked saves account and password',
    () async {
      await service.login(
        account: 'member',
        password: rememberedPassword,
        rememberAccount: true,
      );

      expect(localStorage.getRememberMe(), isTrue);
      expect(localStorage.getRememberedAccount(), 'member');
      expect(
        await storage.readRememberedPassword(forAccount: 'member') ==
            rememberedPassword,
        isTrue,
      );
      expect(storage.authToken, 'member-jwt');
    },
  );

  test('logout clears the session and keeps remembered credentials', () async {
    await service.login(
      account: 'member',
      password: rememberedPassword,
      rememberAccount: true,
    );

    await service.logout();

    expect(storage.authToken, isNull);
    expect(storage.account, isNull);
    expect(storage.clearSessionCalls, 1);
    expect(api.clearCookieCalls, 1);
    expect(localStorage.getRememberMe(), isTrue);
    expect(localStorage.getRememberedAccount(), 'member');
    expect(
      await storage.readRememberedPassword(forAccount: 'member') ==
          rememberedPassword,
      isTrue,
    );
  });

  test('Remember Me unchecked does not persist username or password', () async {
    await service.login(
      account: 'member',
      password: rememberedPassword,
      rememberAccount: false,
    );

    expect(localStorage.getRememberMe(), isFalse);
    expect(localStorage.getRememberedAccount(), isNull);
    expect(await storage.readRememberedPassword(), isNull);
  });

  test(
    'successful login with Remember Me unchecked clears previous credentials',
    () async {
      await seedRememberedCredentials();

      await service.login(
        account: 'other',
        password: 'other-secret',
        rememberAccount: false,
      );

      expect(localStorage.getRememberMe(), isFalse);
      expect(localStorage.getRememberedAccount(), isNull);
      expect(await storage.readRememberedPassword(), isNull);
    },
  );

  test('failed login preserves existing remembered credentials', () async {
    await seedRememberedCredentials();
    api.failLogin = true;

    await expectLater(
      service.login(
        account: 'intruder',
        password: 'wrong-secret',
        rememberAccount: true,
      ),
      throwsA(isA<AuthException>()),
    );

    expect(localStorage.getRememberMe(), isTrue);
    expect(localStorage.getRememberedAccount(), 'member');
    expect(
      await storage.readRememberedPassword(forAccount: 'member') ==
          rememberedPassword,
      isTrue,
    );
    expect(
      await storage.readRememberedPassword(forAccount: 'intruder'),
      isNull,
    );
  });

  test('trial login does not persist trial credentials', () async {
    await seedRememberedCredentials();
    api.response = {
      'accessToken': 'trial-jwt',
      'csrfToken': 'csrf-token',
      'id': '9',
      'account': AppConstants.trialAccount,
      'old_user_flg': true,
      'trial_user_flg': true,
    };

    await service.login(
      account: AppConstants.trialAccount,
      password: AppConstants.trialPassword,
      rememberAccount: true,
      trial: true,
    );

    expect(localStorage.getRememberedAccount(), 'member');
    expect(
      await storage.readRememberedPassword(forAccount: 'member') ==
          rememberedPassword,
      isTrue,
    );
    expect(
      await storage.readRememberedPassword(
        forAccount: AppConstants.trialAccount,
      ),
      isNull,
    );
  });

  test(
    'session cleanup clears tokens but preserves remembered credentials',
    () async {
      await seedRememberedCredentials();
      storage
        ..authToken = 'member-jwt'
        ..authOrigin = 'https://api.example.test'
        ..userId = '73'
        ..account = 'member';

      await storage.clearSession();

      expect(storage.authToken, isNull);
      expect(storage.account, isNull);
      expect(
        await storage.readRememberedPassword(forAccount: 'member') ==
            rememberedPassword,
        isTrue,
      );
    },
  );

  test(
    'SecureStorage write failure does not fail a successful login',
    () async {
      storage.failRememberedPasswordWrites = true;

      final result = await service.login(
        account: 'member',
        password: rememberedPassword,
        rememberAccount: true,
      );

      expect(result.token, 'member-jwt');
      expect(storage.authToken, 'member-jwt');
    },
  );
}

class _TestApiClient extends ApiClient {
  _TestApiClient()
    : super(
        client: _NoopClient(),
        baseUrl: 'https://api.example.test/api',
        authTransport: AuthTransport.cookie,
      );

  Map<String, dynamic> response = const {};
  bool failLogin = false;
  int clearCookieCalls = 0;

  @override
  Future<Map<String, dynamic>> postJson(
    String path, {
    Map<String, dynamic>? body,
    String? token,
    String? csrfToken,
    String? diagnosticLabel,
  }) async {
    if (path.contains('player_logout')) {
      return const {};
    }
    if (failLogin) {
      throw ApiException(statusCode: 401, message: '账号或密码错误');
    }
    return response;
  }

  @override
  Future<void> clearCookies() async {
    clearCookieCalls++;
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
  String? rememberedPassword;
  String? rememberedPasswordAccount;
  String balance = '0';
  int clearSessionCalls = 0;
  bool failRememberedPasswordWrites = false;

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
  Future<String?> getAccount() async => account;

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
    if (failRememberedPasswordWrites) {
      throw StateError('secure storage unavailable');
    }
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

  @override
  void disconnect({
    bool resetSession = true,
    String diagnosticReason = 'explicit_disconnect',
    bool? diagnosticSessionActive,
  }) {}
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
