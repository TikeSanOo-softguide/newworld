import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:newsworld/core/router/app_router.dart';
import 'package:newsworld/core/storage/local_storage.dart';
import 'package:newsworld/core/storage/secure_storage.dart';
import 'package:newsworld/features/auth/auth_service.dart';
import 'package:newsworld/features/auth/login_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAuthService extends Fake implements AuthService {
  AuthResult result = const AuthResult(
    token: 'member-jwt',
    csrfToken: 'csrf-token',
    userId: '42',
    account: 'member',
    oldUserFlg: true,
  );
  AuthException? error;
  int loginCalls = 0;
  int fetchCalls = 0;
  int generation = 1;
  String? lastAccount;
  String? lastPassword;
  bool? lastRememberAccount;

  @override
  int get sessionGeneration => generation;

  @override
  bool isCurrentSession(int sessionGeneration) =>
      sessionGeneration == generation;

  @override
  Future<AuthResult> login({
    required String account,
    required String password,
    required bool rememberAccount,
    bool trial = false,
  }) async {
    loginCalls += 1;
    lastAccount = account;
    lastPassword = password;
    lastRememberAccount = rememberAccount;
    if (error != null) throw error!;
    generation += 1;
    return result;
  }

  @override
  Future<void> fetchCurrentUser() async {
    fetchCalls += 1;
  }
}

class _LoginSecureStorage extends SecureStorage {
  _LoginSecureStorage() : super(const FlutterSecureStorage());

  String? rememberedPassword;
  String? rememberedPasswordAccount;
  Completer<void>? readDelay;
  bool failReads = false;
  bool failWrites = false;

  @override
  Future<String?> readRememberedPassword({String? forAccount}) async {
    if (readDelay != null) await readDelay!.future;
    if (failReads) throw StateError('secure storage unavailable');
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
    if (failWrites) throw StateError('secure storage unavailable');
    rememberedPassword = password;
    rememberedPasswordAccount = forAccount.trim();
  }

  @override
  Future<void> clearRememberedPassword() async {
    if (failWrites) throw StateError('secure storage unavailable');
    rememberedPassword = null;
    rememberedPasswordAccount = null;
  }
}

Future<_LoginSecureStorage> _pumpLogin(
  WidgetTester tester, {
  required _FakeAuthService auth,
  required GoRouter router,
  Map<String, Object> preferencesValues = const {},
  _LoginSecureStorage? storage,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues(preferencesValues);
  final preferences = await SharedPreferences.getInstance();
  final resolvedStorage = storage ?? _LoginSecureStorage();
  addTearDown(router.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authServiceProvider.overrideWithValue(auth),
        sharedPreferencesProvider.overrideWithValue(preferences),
        secureStorageProvider.overrideWithValue(resolvedStorage),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pump();
  await tester.pump();
  return resolvedStorage;
}

GoRouter _loginRouter() {
  return GoRouter(
    initialLocation: AppRoutes.login,
    routes: [
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const LoginPage(),
      ),
      GoRoute(
        path: AppRoutes.agreement,
        builder: (context, state) => const Text('AGREEMENT'),
      ),
      GoRoute(
        path: AppRoutes.changePassword,
        builder: (context, state) => const Text('CHANGE_PASSWORD'),
      ),
    ],
  );
}

Future<void> _enterCredentials(WidgetTester tester) async {
  await tester.enterText(find.byType(TextField).at(0), 'member');
  await tester.enterText(find.byType(TextField).at(1), 'secret');
}

Future<void> _dismissNotice(WidgetTester tester) async {
  await tester.tap(find.text('确定'));
  await tester.pump();
}

void main() {
  testWidgets(
    'empty credentials stay on LoginPage and show the required notice',
    (tester) async {
      final auth = _FakeAuthService();
      final router = _loginRouter();
      await _pumpLogin(tester, auth: auth, router: router);

      await tester.tap(find.text('登录'));
      await tester.pump();

      expect(find.text('账号或密码不可为空'), findsOneWidget);
      expect(auth.loginCalls, 0);
      await _dismissNotice(tester);
      expect(find.byType(LoginPage), findsOneWidget);
    },
  );

  testWidgets('failed login shows the auth error and stays on LoginPage', (
    tester,
  ) async {
    final auth = _FakeAuthService()..error = AuthException('账号或密码错误');
    final router = _loginRouter();
    await _pumpLogin(tester, auth: auth, router: router);
    await _enterCredentials(tester);

    await tester.tap(find.text('登录'));
    await tester.pump();

    expect(find.text('账号或密码错误'), findsOneWidget);
    expect(auth.loginCalls, 1);
    expect(auth.fetchCalls, 0);
    await _dismissNotice(tester);
    expect(find.byType(LoginPage), findsOneWidget);
    expect(find.text('AGREEMENT'), findsNothing);
  });

  testWidgets(
    'successful old-user login fetches the profile and opens agreement',
    (tester) async {
      final auth = _FakeAuthService();
      final router = _loginRouter();
      await _pumpLogin(tester, auth: auth, router: router);
      await _enterCredentials(tester);

      await tester.tap(find.text('登录'));
      await tester.pump();
      await tester.pump();

      expect(auth.loginCalls, 1);
      expect(auth.fetchCalls, 1);
      expect(auth.lastAccount, 'member');
      expect(auth.lastPassword, 'secret');
      expect(auth.lastRememberAccount, isFalse);
      expect(find.text('AGREEMENT'), findsOneWidget);
    },
  );

  testWidgets('successful login with Remember Me checked passes the flag', (
    tester,
  ) async {
    final auth = _FakeAuthService();
    final router = _loginRouter();
    await _pumpLogin(tester, auth: auth, router: router);
    await _enterCredentials(tester);
    await tester.tap(find.text('记住密码'));
    await tester.pump();

    await tester.tap(find.text('登录'));
    await tester.pump();
    await tester.pump();

    expect(auth.loginCalls, 1);
    expect(auth.lastRememberAccount, isTrue);
    expect(find.text('AGREEMENT'), findsOneWidget);
  });

  testWidgets(
    'successful new-user login opens change-password without profile fetch',
    (tester) async {
      final auth = _FakeAuthService()
        ..result = const AuthResult(
          token: 'member-jwt',
          csrfToken: 'csrf-token',
          userId: '42',
          account: 'member',
          oldUserFlg: false,
        );
      final router = _loginRouter();
      await _pumpLogin(tester, auth: auth, router: router);
      await _enterCredentials(tester);

      await tester.tap(find.text('登录'));
      await tester.pump();
      await tester.pump();

      expect(auth.loginCalls, 1);
      expect(auth.fetchCalls, 0);
      expect(find.text('CHANGE_PASSWORD'), findsOneWidget);
    },
  );

  testWidgets('Remember Me checked restores account and obscured password', (
    tester,
  ) async {
    final auth = _FakeAuthService();
    final router = _loginRouter();
    final storage = _LoginSecureStorage()
      ..rememberedPassword = 'saved-secret'
      ..rememberedPasswordAccount = 'member';
    await _pumpLogin(
      tester,
      auth: auth,
      router: router,
      storage: storage,
      preferencesValues: const {
        'remember_me': true,
        'remembered_account': 'member',
      },
    );

    final accountField = tester.widget<TextField>(find.byType(TextField).at(0));
    final passwordField = tester.widget<TextField>(
      find.byType(TextField).at(1),
    );
    expect(accountField.controller!.text, 'member');
    expect(passwordField.controller!.text == 'saved-secret', isTrue);
    expect(passwordField.obscureText, isTrue);
    expect(find.text('记住密码'), findsOneWidget);
    expect(find.text('记住账号'), findsNothing);
    expect(auth.loginCalls, 0);
  });

  testWidgets('app restart restoration fills remembered credentials', (
    tester,
  ) async {
    final auth = _FakeAuthService();
    final router = _loginRouter();
    final storage = _LoginSecureStorage()
      ..rememberedPassword = 'saved-secret'
      ..rememberedPasswordAccount = 'member';
    await _pumpLogin(
      tester,
      auth: auth,
      router: router,
      storage: storage,
      preferencesValues: const {
        'remember_me': true,
        'remembered_account': 'member',
      },
    );

    expect(
      tester.widget<TextField>(find.byType(TextField).at(0)).controller!.text,
      'member',
    );
    expect(
      tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text ==
          'saved-secret',
      isTrue,
    );
    expect(find.byType(LoginPage), findsOneWidget);
  });

  testWidgets('logout followed by Login page restoration keeps credentials', (
    tester,
  ) async {
    final auth = _FakeAuthService();
    final router = _loginRouter();
    final storage = _LoginSecureStorage()
      ..rememberedPassword = 'saved-secret'
      ..rememberedPasswordAccount = 'member';
    await _pumpLogin(
      tester,
      auth: auth,
      router: router,
      storage: storage,
      preferencesValues: const {
        'remember_me': true,
        'remembered_account': 'member',
      },
    );

    expect(find.byType(LoginPage), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text ==
          'saved-secret',
      isTrue,
    );
  });

  testWidgets('Remember Me unchecked does not restore credentials', (
    tester,
  ) async {
    final auth = _FakeAuthService();
    final router = _loginRouter();
    final storage = _LoginSecureStorage()
      ..rememberedPassword = 'saved-secret'
      ..rememberedPasswordAccount = 'member';
    await _pumpLogin(
      tester,
      auth: auth,
      router: router,
      storage: storage,
      preferencesValues: const {
        'remember_me': false,
        'remembered_account': 'member',
      },
    );

    expect(
      tester.widget<TextField>(find.byType(TextField).at(0)).controller!.text,
      isEmpty,
    );
    expect(
      tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text,
      isEmpty,
    );
  });

  testWidgets(
    'unchecking Remember Me clears persisted credentials and keeps input',
    (tester) async {
      final auth = _FakeAuthService();
      final router = _loginRouter();
      final storage = _LoginSecureStorage()
        ..rememberedPassword = 'saved-secret'
        ..rememberedPasswordAccount = 'member';
      await _pumpLogin(
        tester,
        auth: auth,
        router: router,
        storage: storage,
        preferencesValues: const {
          'remember_me': true,
          'remembered_account': 'member',
        },
      );

      await tester.tap(find.text('记住密码'));
      await tester.pump();
      await tester.pump();

      final preferences = await SharedPreferences.getInstance();
      expect(preferences.getBool('remember_me'), isFalse);
      expect(preferences.getString('remembered_account'), isNull);
      expect(storage.rememberedPassword, isNull);
      expect(
        tester.widget<TextField>(find.byType(TextField).at(0)).controller!.text,
        'member',
      );
      expect(
        tester
                .widget<TextField>(find.byType(TextField).at(1))
                .controller!
                .text ==
            'saved-secret',
        isTrue,
      );
    },
  );

  testWidgets('delayed restore does not overwrite user input', (tester) async {
    final auth = _FakeAuthService();
    final router = _loginRouter();
    final storage = _LoginSecureStorage()
      ..rememberedPassword = 'saved-secret'
      ..rememberedPasswordAccount = 'member'
      ..readDelay = Completer<void>();
    await _pumpLogin(
      tester,
      auth: auth,
      router: router,
      storage: storage,
      preferencesValues: const {
        'remember_me': true,
        'remembered_account': 'member',
      },
    );

    await tester.enterText(find.byType(TextField).at(0), 'typed-user');
    await tester.enterText(find.byType(TextField).at(1), 'typed-secret');
    storage.readDelay!.complete();
    await tester.pump();
    await tester.pump();

    expect(
      tester.widget<TextField>(find.byType(TextField).at(0)).controller!.text,
      'typed-user',
    );
    expect(
      tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text ==
          'typed-secret',
      isTrue,
    );
  });

  testWidgets(
    'stale remembered password is not restored for a different account',
    (tester) async {
      final auth = _FakeAuthService();
      final router = _loginRouter();
      final storage = _LoginSecureStorage()
        ..rememberedPassword = 'saved-secret'
        ..rememberedPasswordAccount = 'other-member';
      await _pumpLogin(
        tester,
        auth: auth,
        router: router,
        storage: storage,
        preferencesValues: const {
          'remember_me': true,
          'remembered_account': 'member',
        },
      );

      expect(
        tester.widget<TextField>(find.byType(TextField).at(0)).controller!.text,
        'member',
      );
      expect(
        tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text,
        isEmpty,
      );
    },
  );

  testWidgets('SecureStorage failure does not crash the Login page', (
    tester,
  ) async {
    final auth = _FakeAuthService();
    final router = _loginRouter();
    final storage = _LoginSecureStorage()..failReads = true;
    await _pumpLogin(
      tester,
      auth: auth,
      router: router,
      storage: storage,
      preferencesValues: const {
        'remember_me': true,
        'remembered_account': 'member',
      },
    );

    expect(find.byType(LoginPage), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField).at(0)).controller!.text,
      'member',
    );
    expect(
      tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text,
      isEmpty,
    );

    await tester.enterText(find.byType(TextField).at(1), 'typed-secret');
    await tester.tap(find.text('登录'));
    await tester.pump();
    await tester.pump();
    expect(auth.loginCalls, 1);
  });
}
