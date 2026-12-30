import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:newsworld/core/network/api_client.dart';
import 'package:newsworld/core/router/app_router.dart';
import 'package:newsworld/features/auth/agreement_page.dart';
import 'package:newsworld/features/auth/agreement_repository.dart';
import 'package:newsworld/features/auth/auth_service.dart';

class _FakeAuthService extends Fake implements AuthService {
  int logoutCalls = 0;
  int generation = 1;
  bool current = true;
  bool exiting = false;
  bool? lastWaitForRemote;
  int? lastSessionGeneration;

  @override
  int get sessionGeneration => generation;

  @override
  bool isCurrentSession(int sessionGeneration) =>
      current && sessionGeneration == generation;

  @override
  bool get isSessionExiting => exiting;

  @override
  Future<void> logout({
    bool waitForRemote = true,
    int? sessionGeneration,
  }) async {
    lastWaitForRemote = waitForRemote;
    lastSessionGeneration = sessionGeneration ?? generation;
    logoutCalls += 1;
    exiting = true;
    current = false;
    generation += 1;
    exiting = false;
  }
}

Widget _buildTestApp({
  required AgreementContent Function()? onFetch,
  Future<AgreementContent> Function()? onFetchAsync,
  _FakeAuthService? authService,
  Size surfaceSize = const Size(390, 844),
}) {
  final router = GoRouter(
    initialLocation: AppRoutes.agreement,
    routes: [
      GoRoute(
        path: AppRoutes.agreement,
        builder: (context, state) => const AgreementPage(),
      ),
      GoRoute(
        path: AppRoutes.lobby,
        builder: (context, state) => Text(
          'LOBBY:${state.uri.queryParameters['notice'] ?? ''}',
        ),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const Text('LOGIN'),
      ),
    ],
  );

  return ProviderScope(
    overrides: [
      if (authService != null)
        authServiceProvider.overrideWithValue(authService),
      agreementContentProvider.overrideWith((ref) async {
        if (onFetchAsync != null) return onFetchAsync();
        return onFetch!();
      }),
    ],
    child: MediaQuery(
      data: MediaQueryData(size: surfaceSize),
      child: MaterialApp.router(routerConfig: router),
    ),
  );
}

void main() {
  test('AgreementContent.fromRaw preserves order and identifies numbered clauses', () {
    final content = AgreementContent.fromRaw(
      rawValue: '\nIntro line\n\n1. First clause\n2、 Second clause\n',
    );

    expect(content.title, '协议条款');
    expect(content.clauses.length, 3);
    expect(content.clauses[0].text, 'Intro line');
    expect(content.clauses[0].isNumbered, isFalse);
    expect(content.clauses[1].text, '1. First clause');
    expect(content.clauses[1].isNumbered, isTrue);
    expect(content.clauses[2].text, '2、 Second clause');
    expect(content.clauses[2].isNumbered, isTrue);
  });

  test('AgreementRepository.fetchAgreement reads agreement from public settings', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/api/public/user/parameter-settings');
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'data': {
              'parameterSettings': [
                {'type': 'other', 'value': 'ignored'},
                {'type': 'agreement', 'value': '声明\n1. 第一条\n2. 第二条'},
              ],
            },
          }),
        ),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    final repo = AgreementRepository(
      ApiClient(client: client, baseUrl: 'https://example.com/api'),
    );

    final content = await repo.fetchAgreement();
    expect(content.title, '协议条款');
    expect(content.clauses.map((c) => c.text), ['声明', '1. 第一条', '2. 第二条']);
  });

  testWidgets('shows loading state and disables Agree until loaded', (tester) async {
    final completer = Completer<AgreementContent>();
    await tester.pumpWidget(
      _buildTestApp(
        onFetch: null,
        onFetchAsync: () => completer.future,
      ),
    );
    await tester.pump();

    expect(find.text('正在加载协议条款...'), findsOneWidget);
    final agreeButton = tester.widget<TextButton>(
      find.widgetWithText(TextButton, '同意'),
    );
    expect(agreeButton.onPressed, isNull);
  });

  testWidgets('renders backend clauses and navigates to lobby on Agree', (tester) async {
    await tester.pumpWidget(
      _buildTestApp(
        onFetch: () => const AgreementContent(
          title: '协议条款',
          clauses: [
            AgreementClause(text: '总则说明', isNumbered: false),
            AgreementClause(text: '1. 第一条规则', isNumbered: true),
            AgreementClause(text: '2. 第二条规则', isNumbered: true),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('协议条款'), findsOneWidget);
    expect(find.text('总则说明'), findsOneWidget);
    expect(find.text('1. 第一条规则'), findsOneWidget);
    expect(find.text('2. 第二条规则'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, '同意'));
    await tester.pumpAndSettle();

    expect(find.text('LOBBY:1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('logs out and navigates to login on Reject', (tester) async {
    final fakeAuth = _FakeAuthService();

    await tester.pumpWidget(
      _buildTestApp(
        authService: fakeAuth,
        onFetch: () => const AgreementContent(
          title: '协议条款',
          clauses: [AgreementClause(text: '1. 第一条', isNumbered: true)],
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(TextButton, '拒绝'));
    await tester.pumpAndSettle();

    expect(fakeAuth.logoutCalls, 1);
    expect(fakeAuth.lastWaitForRemote, isTrue);
    expect(fakeAuth.lastSessionGeneration, 1);
    expect(find.text('LOGIN'), findsOneWidget);
  });

  testWidgets('shows error state and retries on tap', (tester) async {
    var attempts = 0;
    await tester.pumpWidget(
      _buildTestApp(
        onFetch: () {
          attempts += 1;
          if (attempts == 1) throw Exception('network error');
          return const AgreementContent(
            title: '协议条款',
            clauses: [AgreementClause(text: '1. 加载成功', isNumbered: true)],
          );
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('协议内容加载失败，请检查网络后重试'), findsOneWidget);
    await tester.tap(find.text('重新加载'));
    await tester.pumpAndSettle();

    expect(find.text('1. 加载成功'), findsOneWidget);
    expect(attempts, 2);
  });

  testWidgets('renders cleanly on tablet viewport without overflow', (tester) async {
    tester.view.physicalSize = const Size(834, 1194);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _buildTestApp(
        surfaceSize: const Size(834, 1194),
        onFetch: () => AgreementContent(
          title: '协议条款',
          clauses: List.generate(
            20,
            (i) => AgreementClause(text: '${i + 1}. 测试协议条款内容第 ${i + 1} 条', isNumbered: true),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('协议条款'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
