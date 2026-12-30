import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:newsworld/core/network/api_client.dart';
import 'package:newsworld/core/router/app_router.dart';
import 'package:newsworld/core/storage/local_storage.dart';
import 'package:newsworld/core/storage/secure_storage.dart';
import 'package:newsworld/features/auth/session_pages.dart';
import 'package:newsworld/features/betting_report/betting_report_page.dart';
import 'package:newsworld/features/lobby/realtime/lobby_socket_service.dart';
import 'package:newsworld/features/settings/settings_change_password_page.dart';
import 'package:newsworld/features/settings/settings_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Settings shows profile and all five menu actions', (
    tester,
  ) async {
    final harness = await _pumpApp(tester);

    expect(find.text('昵称:会员名'), findsOneWidget);
    expect(find.text('账号:member01'), findsOneWidget);
    expect(find.text('余额:2500'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('settings-change-password')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('settings-customer-service')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('settings-usdt-info')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-logout')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-betting-report')), findsNothing);
    expect(find.text('下注记录'), findsNothing);
    expect(find.text('返回大厅'), findsOneWidget);

    await harness.dispose();
  });

  testWidgets('customer service tile explains that service is unavailable', (
    tester,
  ) async {
    final harness = await _pumpApp(tester);

    await tester.tap(find.byKey(const ValueKey('settings-customer-service')));
    await tester.pumpAndSettle();

    expect(find.text('在线客服暂不可用，请稍后再试。'), findsOneWidget);
    expect(harness.client.requests, isEmpty);

    await harness.dispose();
  });

  testWidgets('USDT tile shows the member website information and warning', (
    tester,
  ) async {
    final harness = await _pumpApp(tester);

    await tester.tap(find.byKey(const ValueKey('settings-usdt-info')));
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('USDT说明'), findsOneWidget);
    expect(
      find.text(
        '1.本公司支持USDT(泰达币)支付，USDT支付隐密，安全，快捷。用户无需姓名或银行卡号即可完成交易。1USDT约等于1美元。',
      ),
      findsOneWidget,
    );
    expect(find.text('2.USDT不受任何银行监管，用户可以放心存放在比特派或其他数字钱包里'), findsOneWidget);
    expect(find.textContaining('3.用户可通过数字货币交易平台(如欧易平台，币安平台等)'), findsOneWidget);
    expect(
      find.text('***注意钱包有12个英文单词是备份助记词,不能拍照,不能抓图,不能忘记,最好手动登记***'),
      findsOneWidget,
    );

    await tester.tap(find.text('确认'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);

    await harness.dispose();
  });

  testWidgets('return-to-lobby button navigates back to the lobby', (
    tester,
  ) async {
    final harness = await _pumpApp(tester);

    await tester.tap(find.text('返回大厅'));
    await tester.pumpAndSettle();

    expect(find.text('测试大厅'), findsOneWidget);

    await harness.dispose();
  });

  testWidgets(
    'logout navigates directly and clears local session without waiting for API',
    (tester) async {
      final harness = await _pumpApp(tester);
      final pendingResponse = Completer<http.StreamedResponse>();
      harness.client.pendingResponse = pendingResponse;

      await tester.tap(find.byKey(const ValueKey('settings-logout')));
      await tester.pumpAndSettle();

      expect(find.text('测试登录'), findsOneWidget);
      expect(find.text('确定要注销登录吗？'), findsNothing);
      expect(harness.client.requests, hasLength(1));
      final request = harness.client.requests.single;
      expect(request.method, 'POST');
      expect(request.url.path, '/api/auth/player_logout');
      expect(jsonDecode((request as http.Request).body), {'userId': 73});
      expect(request.headers['authorization'], 'Bearer member-token');
      expect(harness.storage.clearSessionCalls, 1);
      expect(harness.socket.disconnectCalls, 1);

      pendingResponse.complete(
        http.StreamedResponse(
          Stream<List<int>>.value(utf8.encode('{"success":true}')),
          200,
          headers: const {'content-type': 'application/json'},
        ),
      );
      await tester.pump();
      await harness.dispose();
    },
  );

  testWidgets('menu stays usable without overflow on mobile and tablet sizes', (
    tester,
  ) async {
    for (final size in [
      const Size(360, 800),
      const Size(390, 844),
      const Size(430, 932),
      const Size(800, 1280),
      const Size(1200, 1600),
    ]) {
      final harness = await _pumpApp(tester, size: size);
      expect(tester.takeException(), isNull);
      expect(find.text('修改密码'), findsOneWidget);
      expect(find.text('在线客服'), findsOneWidget);
      expect(find.text('USDT说明'), findsOneWidget);
      expect(find.text('注销登录'), findsOneWidget);
      await harness.dispose();
    }
  });

  testWidgets('password form fits mobile and tablet layouts', (tester) async {
    for (final size in [
      const Size(360, 800),
      const Size(390, 844),
      const Size(430, 932),
      const Size(800, 1280),
      const Size(1200, 1600),
    ]) {
      final harness = await _pumpApp(
        tester,
        size: size,
        initialLocation: AppRoutes.settingsChangePassword,
      );
      expect(find.text('修改密码'), findsOneWidget);
      expect(find.text('确认新密码'), findsOneWidget);
      expect(find.text('提交'), findsOneWidget);
      expect(find.text('返回'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await harness.dispose();
    }
  });

  testWidgets('Settings password tile opens the dedicated page and returns', (
    tester,
  ) async {
    final harness = await _pumpApp(tester);

    await tester.tap(find.byKey(const ValueKey('settings-change-password')));
    await tester.pumpAndSettle();
    expect(find.text('旧密码'), findsOneWidget);
    expect(find.text('新密码'), findsOneWidget);
    expect(find.text('确认新密码'), findsOneWidget);

    await tester.tap(find.text('返回'));
    await tester.pumpAndSettle();
    expect(find.text('返回大厅'), findsOneWidget);
    expect(find.text('注销登录'), findsOneWidget);

    await harness.dispose();
  });

  testWidgets('settings menu matches the reference item arrangement', (
    tester,
  ) async {
    final harness = await _pumpApp(tester);

    final password = tester.getTopLeft(
      find.byKey(const ValueKey('settings-change-password')),
    );
    final service = tester.getTopLeft(
      find.byKey(const ValueKey('settings-customer-service')),
    );
    final usdt = tester.getTopLeft(
      find.byKey(const ValueKey('settings-usdt-info')),
    );
    final logout = tester.getTopLeft(
      find.byKey(const ValueKey('settings-logout')),
    );

    expect(password.dx, lessThan(service.dx));
    expect(service.dx, lessThan(usdt.dx));
    expect(password.dy, closeTo(service.dy, 1));
    expect(service.dy, closeTo(usdt.dy, 1));
    expect(logout.dx, closeTo(password.dx, 1));
    expect(logout.dy, greaterThan(password.dy));

    await harness.dispose();
  });

  testWidgets('existing first-login password page remains separate', (
    tester,
  ) async {
    final harness = await _pumpApp(
      tester,
      initialLocation: AppRoutes.changePassword,
    );

    expect(find.text('首次登录'), findsOneWidget);
    expect(find.text('新密码'), findsOneWidget);
    expect(find.text('确认新密码'), findsOneWidget);
    expect(find.text('旧密码'), findsNothing);

    await harness.dispose();
  });

  testWidgets(
    'isolated first-login password success logs out, shows dialog, then login',
    (tester) async {
      final harness = await _pumpApp(
        tester,
        initialLocation: AppRoutes.changePassword,
      );

      await tester.enterText(find.byType(TextField).at(0), 'New12345');
      await tester.enterText(find.byType(TextField).at(1), 'New12345');
      await tester.ensureVisible(find.text('确认修改'));
      await tester.tap(find.text('确认修改'));
      await tester.pumpAndSettle();

      expect(find.text('密码已修改，请重新登录'), findsOneWidget);
      expect(find.text('测试登录'), findsNothing);
      expect(harness.storage.clearSessionCalls, 1);
      expect(
        harness.client.requests.where(
          (request) => request.url.path.endsWith('/user/change_password'),
        ),
        hasLength(1),
      );

      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(find.text('测试登录'), findsOneWidget);

      await harness.dispose();
    },
  );

  testWidgets('isolated first-login password failure keeps the session', (
    tester,
  ) async {
    final harness = await _pumpApp(
      tester,
      initialLocation: AppRoutes.changePassword,
    );
    harness.client
      ..statusCode = 400
      ..responseBody = {'success': false, 'message': '修改失败'};

    await tester.enterText(find.byType(TextField).at(0), 'New12345');
    await tester.enterText(find.byType(TextField).at(1), 'New12345');
    await tester.ensureVisible(find.text('确认修改'));
    await tester.tap(find.text('确认修改'));
    await tester.pumpAndSettle();

    expect(find.text('修改失败'), findsOneWidget);
    expect(find.text('测试登录'), findsNothing);
    expect(harness.storage.token, 'member-token');
    expect(harness.storage.clearSessionCalls, 0);

    await harness.dispose();
  });

  testWidgets(
    'password form rejects invalid policy and mismatched confirmation',
    (tester) async {
      final harness = await _pumpApp(tester);
      await _openPasswordPage(tester);

      await _enterPasswords(
        tester,
        oldPassword: 'Old12345',
        newPassword: 'OnlyLetters',
        confirmPassword: 'OnlyLetters',
      );
      await tester.ensureVisible(find.text('提交'));
      await tester.tap(find.text('提交'));
      await tester.pumpAndSettle();
      expect(find.text('密码必须包含字母和数字，且只能使用ASCII字母和数字！'), findsOneWidget);
      expect(harness.client.requests, isEmpty);

      await tester.ensureVisible(
        find.byKey(const ValueKey('settings-new-password')),
      );
      await tester.enterText(
        find.byKey(const ValueKey('settings-new-password')),
        'New12345',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('settings-confirm-password')),
      );
      await tester.enterText(
        find.byKey(const ValueKey('settings-confirm-password')),
        'Other123',
      );
      await tester.ensureVisible(find.text('提交'));
      await tester.tap(find.text('提交'));
      await tester.pumpAndSettle();
      expect(find.text('两次密码不同！'), findsOneWidget);
      expect(harness.client.requests, isEmpty);

      await harness.dispose();
    },
  );

  testWidgets(
    'successful password change uses authenticated PUT and keeps session',
    (tester) async {
      final harness = await _pumpApp(tester);
      await _openPasswordPage(tester);
      await _enterPasswords(
        tester,
        oldPassword: 'Old12345',
        newPassword: 'New12345',
        confirmPassword: 'New12345',
      );
      await tester.ensureVisible(find.text('提交'));
      await tester.tap(find.text('提交'));
      await tester.pumpAndSettle();

      expect(find.text('密码修改成功'), findsOneWidget);
      expect(harness.client.requests, hasLength(1));
      final request = harness.client.requests.single as http.Request;
      expect(request.method, 'PUT');
      expect(request.url.path, '/api/user/change_password');
      expect(request.headers['authorization'], 'Bearer member-token');
      expect(request.headers['x-csrf-token'], 'csrf-token');
      expect(jsonDecode(request.body), {
        'old_password': 'Old12345',
        'new_password': 'New12345',
        'confirm_password': 'New12345',
      });
      expect(harness.storage.token, 'member-token');
      expect(harness.storage.clearSessionCalls, 0);
      expect(harness.socket.disconnectCalls, 0);

      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(find.text('返回大厅'), findsOneWidget);

      await harness.dispose();
    },
  );

  testWidgets('wrong old password shows backend message without logging out', (
    tester,
  ) async {
    final harness = await _pumpApp(tester);
    harness.client.statusCode = 401;
    harness.client.responseBody = const {'success': false, 'message': '原密码不对！'};
    await _openPasswordPage(tester);
    await _enterPasswords(
      tester,
      oldPassword: 'Wrong1234',
      newPassword: 'New12345',
      confirmPassword: 'New12345',
    );
    await tester.ensureVisible(find.text('提交'));
    await tester.tap(find.text('提交'));
    await tester.pumpAndSettle();

    expect(find.text('原密码不对！'), findsOneWidget);
    expect(harness.client.requests, hasLength(1));
    expect(harness.storage.clearSessionCalls, 0);
    expect(harness.socket.disconnectCalls, 0);

    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(find.text('修改密码'), findsOneWidget);

    await harness.dispose();
  });

  testWidgets('server errors and network errors are shown to the member', (
    tester,
  ) async {
    final harness = await _pumpApp(tester);
    harness.client.statusCode = 500;
    harness.client.responseBody = const {
      'success': false,
      'message': '服务器忙，请稍后重试',
    };
    await _openPasswordPage(tester);
    await _enterPasswords(
      tester,
      oldPassword: 'Old12345',
      newPassword: 'New12345',
      confirmPassword: 'New12345',
    );
    await tester.ensureVisible(find.text('提交'));
    await tester.tap(find.text('提交'));
    await tester.pumpAndSettle();
    expect(find.text('服务器忙，请稍后重试'), findsOneWidget);

    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    harness.client.error = http.ClientException('offline');
    await tester.ensureVisible(find.text('提交'));
    await tester.tap(find.text('提交'));
    await tester.pumpAndSettle();
    expect(find.text('无法连接服务器，请确认 API 服务已启动'), findsOneWidget);
    expect(harness.storage.clearSessionCalls, 0);

    await harness.dispose();
  });

  testWidgets('expired authentication clears session and redirects to login', (
    tester,
  ) async {
    final harness = await _pumpApp(tester);
    harness.client.statusCode = 401;
    harness.client.responseBody = const {
      'error': 'TOKEN_INVALID',
      'message': '登录状态已失效',
    };
    await _openPasswordPage(tester);
    await _enterPasswords(
      tester,
      oldPassword: 'Old12345',
      newPassword: 'New12345',
      confirmPassword: 'New12345',
    );
    await tester.ensureVisible(find.text('提交'));
    await tester.tap(find.text('提交'));
    await tester.pumpAndSettle();
    expect(find.text('登录状态已失效'), findsOneWidget);

    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();

    expect(find.text('测试登录'), findsOneWidget);
    expect(harness.client.requests, hasLength(2));
    expect(harness.client.requests.last.url.path, '/api/auth/player_logout');
    expect(harness.storage.clearSessionCalls, 1);
    expect(harness.socket.disconnectCalls, 1);

    await harness.dispose();
  });

  testWidgets('passwords stay obscured and repeated submits are disabled', (
    tester,
  ) async {
    final harness = await _pumpApp(tester);
    await _openPasswordPage(tester);
    await _enterPasswords(
      tester,
      oldPassword: 'Old12345',
      newPassword: 'New12345',
      confirmPassword: 'New12345',
    );

    for (final key in [
      'settings-old-password',
      'settings-new-password',
      'settings-confirm-password',
    ]) {
      expect(_passwordFieldIsObscured(tester, key), isTrue);
    }

    final pendingResponse = Completer<http.StreamedResponse>();
    harness.client.pendingResponse = pendingResponse;
    await tester.ensureVisible(find.text('提交'));
    await tester.tap(find.text('提交'));
    await tester.pump();
    expect(harness.client.requests, hasLength(1));
    expect(find.text('提交'), findsNothing);

    pendingResponse.complete(
      http.StreamedResponse(
        Stream<List<int>>.value(utf8.encode('{"success":true}')),
        200,
        headers: const {'content-type': 'application/json'},
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('密码修改成功'), findsOneWidget);

    await harness.dispose();
  });
}

bool _passwordFieldIsObscured(WidgetTester tester, String key) {
  final field = find.byKey(ValueKey(key));
  return tester
      .widget<EditableText>(
        find.descendant(of: field, matching: find.byType(EditableText)),
      )
      .obscureText;
}

Future<void> _openPasswordPage(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('settings-change-password')));
  await tester.pumpAndSettle();
}

Future<void> _enterPasswords(
  WidgetTester tester, {
  required String oldPassword,
  required String newPassword,
  required String confirmPassword,
}) async {
  await tester.ensureVisible(
    find.byKey(const ValueKey('settings-old-password')),
  );
  await tester.enterText(
    find.byKey(const ValueKey('settings-old-password')),
    oldPassword,
  );
  await tester.ensureVisible(
    find.byKey(const ValueKey('settings-new-password')),
  );
  await tester.enterText(
    find.byKey(const ValueKey('settings-new-password')),
    newPassword,
  );
  await tester.ensureVisible(
    find.byKey(const ValueKey('settings-confirm-password')),
  );
  await tester.enterText(
    find.byKey(const ValueKey('settings-confirm-password')),
    confirmPassword,
  );
}

Future<_Harness> _pumpApp(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  String initialLocation = AppRoutes.settings,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 12, bottom: 28);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPadding);

  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  final storage = _MemorySecureStorage();
  final client = _RecordingClient();
  final socket = _CountingSocketService();
  final router = GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: AppRoutes.settings,
        builder: (context, state) => const SettingsPage(),
      ),
      GoRoute(
        path: AppRoutes.settingsChangePassword,
        builder: (context, state) => const SettingsChangePasswordPage(),
      ),
      GoRoute(
        path: AppRoutes.bettingReport,
        builder: (context, state) => const BettingReportPage(),
      ),
      GoRoute(
        path: AppRoutes.changePassword,
        builder: (context, state) => const ChangePasswordPage(),
      ),
      GoRoute(
        path: AppRoutes.lobby,
        builder: (context, state) => const Scaffold(body: Text('测试大厅')),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const Scaffold(body: Text('测试登录')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        apiClientProvider.overrideWithValue(
          ApiClient(client: client, baseUrl: 'https://api.example.test/api'),
        ),
        secureStorageProvider.overrideWithValue(storage),
        sharedPreferencesProvider.overrideWithValue(preferences),
        lobbySocketServiceProvider.overrideWithValue(socket),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();

  final harness = _Harness(client: client, storage: storage, socket: socket);
  addTearDown(harness.dispose);
  return harness;
}

class _Harness {
  _Harness({required this.client, required this.storage, required this.socket});

  final _RecordingClient client;
  final _MemorySecureStorage storage;
  final _CountingSocketService socket;
  bool _disposed = false;

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    client.close();
    socket.dispose();
  }
}

class _MemorySecureStorage extends SecureStorage {
  _MemorySecureStorage() : super(const FlutterSecureStorage());

  String? token = 'member-token';
  String? csrf = 'csrf-token';
  int clearSessionCalls = 0;

  @override
  Future<String?> getAuthToken() async => token;

  @override
  Future<String?> getCsrfToken() async => csrf;

  @override
  Future<String?> getUserId() async => '73';

  @override
  Future<String?> getAccount() async => 'member01';

  @override
  Future<String?> getDisplayName() async => '会员名';

  @override
  Future<String> getBalance() async => '2500';

  @override
  Future<bool> getTrialUser() async => false;

  @override
  Future<void> clearSession() async {
    clearSessionCalls++;
    token = null;
    csrf = null;
  }
}

class _CountingSocketService extends LobbySocketService {
  _CountingSocketService() : super(apiBaseUrl: 'https://api.example.test/api');

  int disconnectCalls = 0;

  @override
  void disconnect({
    bool resetSession = true,
    String diagnosticReason = 'explicit_disconnect',
    bool? diagnosticSessionActive,
  }) {
    disconnectCalls++;
    super.disconnect(
      resetSession: resetSession,
      diagnosticReason: diagnosticReason,
      diagnosticSessionActive: diagnosticSessionActive,
    );
  }
}

class _RecordingClient extends http.BaseClient {
  final requests = <http.BaseRequest>[];
  int statusCode = 200;
  Object? responseBody = const {'success': true};
  Exception? error;
  Completer<http.StreamedResponse>? pendingResponse;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request);
    final currentError = error;
    if (currentError != null) throw currentError;
    final pending = pendingResponse;
    if (pending != null) return pending.future;

    return http.StreamedResponse(
      Stream<List<int>>.value(utf8.encode(jsonEncode(responseBody))),
      statusCode,
      headers: const {'content-type': 'application/json'},
    );
  }
}
