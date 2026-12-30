import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:newsworld/core/network/network_connectivity.dart';
import 'package:newsworld/core/network/network_status_layer.dart';
import 'package:newsworld/features/auth/network_offline_overlays.dart';
import 'package:newsworld/features/game_detail/detail_portrait_layout.dart';
import 'package:newsworld/features/game_detail/detail_status_notice.dart';
import 'package:newsworld/features/game_detail/widgets/baccarat_roadmap_panel.dart'
    show BaccaratRoadmapPanel, detailRoadStatusNoticeMetrics;

void main() {
  testWidgets('shows the request error modal on loading and login routes', (
    tester,
  ) async {
    for (final path in const ['/', '/login']) {
      final router = GoRouter(
        initialLocation: path,
        routes: [
          GoRoute(
            path: path,
            builder: (context, state) =>
                const Scaffold(body: Center(child: Text('Page content'))),
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: router,
          builder: (context, child) => NetworkStatusLayer(
            router: router,
            connectivity: const NetworkConnectivityState(
              availability: NetworkAvailability.offline,
              transitionId: 1,
            ),
            child: child ?? const SizedBox.shrink(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('网络请求异常'), findsOneWidget);
      expect(find.text('确定'), findsOneWidget);
      expect(
        tester.widget<Text>(find.text('网络请求异常')).textAlign,
        TextAlign.center,
      );
      final dialogContainer = tester.widget<Container>(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(Container),
        ),
      );
      final dialogDecoration = dialogContainer.decoration as BoxDecoration;
      expect(dialogDecoration.borderRadius, BorderRadius.circular(10));
      expect(dialogDecoration.gradient, isNotNull);
      final confirmInk = tester.widget<Ink>(
        find.ancestor(of: find.text('确定'), matching: find.byType(Ink)),
      );
      final confirmDecoration = confirmInk.decoration as BoxDecoration;
      expect((confirmDecoration.gradient as LinearGradient).colors, const [
        Color(0xFF2497F3),
        Color(0xFF0A66C2),
      ]);

      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(find.text('网络请求异常'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      router.dispose();
    }
  });

  testWidgets(
    'does not show the request error modal on authenticated lobby or detail routes',
    (tester) async {
      for (final path in const ['/lobby', '/lobby/desk/4']) {
        final router = GoRouter(
          initialLocation: path,
          routes: [
            GoRoute(
              path: '/lobby',
              builder: (context, state) =>
                  const Scaffold(body: Center(child: Text('Lobby content'))),
            ),
            GoRoute(
              path: '/lobby/desk/:deskId',
              builder: (context, state) =>
                  const Scaffold(body: Center(child: Text('Detail content'))),
            ),
          ],
        );

        await tester.pumpWidget(
          MaterialApp.router(
            routerConfig: router,
            builder: (context, child) => NetworkStatusLayer(
              router: router,
              connectivity: const NetworkConnectivityState(
                availability: NetworkAvailability.offline,
                transitionId: 1,
              ),
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('网络请求异常'), findsNothing);
        expect(find.text('确定'), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
        router.dispose();
      }
    },
  );

  testWidgets('offline lobby and detail overlay fits portrait and landscape', (
    tester,
  ) async {
    for (final size in const [Size(390, 844), Size(844, 390)]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(size: size),
            child: Stack(
              fit: StackFit.expand,
              children: const [
                ColoredBox(color: Colors.black),
                NetworkOfflineOverlay(),
              ],
            ),
          ),
        ),
      );

      expect(find.text('网络异常,台面信息获取失败'), findsOneWidget);
      expect(find.byType(DetailStatusNoticeBand), findsOneWidget);
      final metrics = detailRoadStatusNoticeMetrics(
        size.width > size.height ? size.shortestSide : size.width,
      );
      final band = tester.widget<DetailStatusNoticeBand>(
        find.byType(DetailStatusNoticeBand),
      );
      expect(band.fontSize, metrics.fontSize);
      expect(band.horizontalPadding, metrics.horizontalPadding);
      expect(band.verticalPadding, metrics.verticalPadding);
      expect(
        tester.getRect(find.byType(DetailStatusNoticeBand)).width,
        size.width,
      );
      expect(
        tester.widget<Text>(find.text('网络异常,台面信息获取失败')).style?.color,
        const Color(0xFFE02020),
      );
      expect(
        tester.widget<Text>(find.text('网络异常,台面信息获取失败')).style?.decoration,
        TextDecoration.none,
      );
      final bandDecoration =
          tester
                  .widget<DecoratedBox>(
                    find.descendant(
                      of: find.byType(DetailStatusNoticeBand),
                      matching: find.byType(DecoratedBox),
                    ),
                  )
                  .decoration
              as BoxDecoration;
      expect(bandDecoration.border, isNull);
      expect(
        tester.getCenter(find.byType(DetailStatusNoticeBand)).dy,
        greaterThan(size.height * 0.75),
      );
      expect(
        tester
            .widget<ModalBarrier>(
              find.descendant(
                of: find.byType(NetworkOfflineOverlay),
                matching: find.byType(ModalBarrier),
              ),
            )
            .color,
        Colors.transparent,
      );
      expect(find.byType(ElevatedButton), findsNothing);
      expect(find.byType(FilledButton), findsNothing);
      expect(tester.takeException(), isNull);
    }
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets(
    'offline barrier can defer the notice to the detail status slot',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Stack(
            fit: StackFit.expand,
            children: [
              Scaffold(body: Text('Detail content')),
              NetworkOfflineOverlay(showBanner: false),
            ],
          ),
        ),
      );

      expect(find.text('网络异常,台面信息获取失败'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(NetworkOfflineOverlay),
          matching: find.byType(ModalBarrier),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('pending offline auto-logout keeps a usable confirmation', (
    tester,
  ) async {
    var confirmations = 0;
    for (final size in const [Size(390, 844), Size(844, 390)]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(size: size),
            child: Stack(
              fit: StackFit.expand,
              children: [
                const Scaffold(body: Text('Current page')),
                NoBetOfflinePendingOverlay(
                  showNetworkMessage: true,
                  onConfirm: () => confirmations++,
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('网络异常,台面信息获取失败'), findsOneWidget);
      expect(find.byType(DetailStatusNoticeBand), findsOneWidget);
      expect(
        tester.getCenter(find.byType(DetailStatusNoticeBand)).dy,
        greaterThan(size.height * 0.75),
      );
      expect(
        tester
            .getRect(find.byType(DetailStatusNoticeBand))
            .overlaps(tester.getRect(find.text('无下注结果'))),
        isFalse,
      );
      expect(find.text('无下注结果'), findsOneWidget);
      await tester.tap(find.text('确认'));
      expect(confirmations, size.width < size.height ? 1 : 2);
      await tester.pumpWidget(const SizedBox.shrink());
    }
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets(
    'portrait offline overlay matches detail roadmap status notice rect',
    (tester) async {
      const size = Size(390, 844);
      const padding = EdgeInsets.only(top: 47, bottom: 34);
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final safeWidth = size.width - padding.left - padding.right;
      final safeHeight = size.height - padding.top - padding.bottom;
      final layout = detailPortraitLayout(
        width: safeWidth,
        availableHeight: safeHeight,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(size: size, padding: padding),
            child: Scaffold(
              body: SafeArea(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(height: layout.videoHeight),
                    SizedBox(height: layout.bettingHeight),
                    SizedBox(
                      height: layout.roadmapHeight,
                      child: const BaccaratRoadmapPanel(
                        results: [],
                        statusText: '开始押注',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final detailRect = tester.getRect(find.byType(DetailStatusNoticeBand));

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(size: size, padding: padding),
            child: const Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: Colors.black),
                NetworkOfflineOverlay(),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      final offlineRect = tester.getRect(find.byType(DetailStatusNoticeBand));

      expect(offlineRect.left, closeTo(detailRect.left, 0.5));
      expect(offlineRect.right, closeTo(detailRect.right, 0.5));
      expect(offlineRect.top, closeTo(detailRect.top, 2.0));
      expect(offlineRect.bottom, closeTo(detailRect.bottom, 2.0));
    },
  );
}
