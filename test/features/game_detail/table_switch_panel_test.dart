import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/table_switch_layout.dart';
import 'package:newsworld/features/game_detail/widgets/cross_desk_result_overlay.dart';
import 'package:newsworld/features/game_detail/widgets/table_switch_panel.dart';
import 'package:newsworld/features/lobby/roadmap/roadmap_metrics.dart';
import 'package:newsworld/features/lobby/roadmap/roadmap_painter.dart';

void main() {
  test('table switch layout frames 4 cards + 5th header in the viewport', () {
    const sizes = <Size>[
      Size(320, 568),
      Size(393, 873),
      Size(430, 932),
      Size(600, 960),
      Size(800, 1280),
      Size(834, 1194),
      Size(1024, 1366),
      Size(844, 390), // landscape phone
      Size(1280, 800), // landscape tablet
      Size(1366, 1024), // landscape tablet
    ];
    for (final size in sizes) {
      final panelWidth = size.width * tableSwitchPanelWidthFactor;
      final tabHeight = tableSwitchTabHeight(panelWidth);
      // Panel sits below the video announcement strip on portrait detail.
      final listHeight = math.max(120.0, size.height - tabHeight - 48);
      final layout = tableSwitchListLayout(
        panelWidth: panelWidth,
        listViewportHeight: listHeight,
      );
      expect(
        layout.initialContentHeight,
        closeTo(listHeight, 1.0),
        reason:
            '${size.width}x${size.height}: '
            'content=${layout.initialContentHeight.toStringAsFixed(1)} '
            'viewport=${listHeight.toStringAsFixed(1)} '
            'card=${layout.cardHeight.toStringAsFixed(1)}',
      );
      expect(layout.fitsInitialVisibility, isTrue);
      expect(layout.cardHeight, greaterThan(layout.headerHeight));
      expect(layout.roadmapHeight, greaterThanOrEqualTo(1));
      expect(layout.sectionGap, greaterThanOrEqualTo(0.5));
      // cardHeight = (viewport - header - 4*gap) / 4
      expect(
        layout.cardHeight,
        closeTo(
          (listHeight - layout.headerHeight - 4 * layout.sectionGap) / 4,
          0.6,
        ),
      );
    }
  });

  test('desk switch ignores the current desk and a second request', () {
    expect(
      decideDeskSwitch(selectedId: null, currentId: 1, switching: false),
      DeskSwitchChoice.ignore,
    );
    expect(
      decideDeskSwitch(selectedId: 2, currentId: 1, switching: true),
      DeskSwitchChoice.ignore,
    );
    expect(
      decideDeskSwitch(selectedId: 1, currentId: 1, switching: false),
      DeskSwitchChoice.stay,
    );
    expect(
      decideDeskSwitch(selectedId: 2, currentId: 1, switching: false),
      DeskSwitchChoice.start,
    );
    expect(deskSwitchMessage(deskSwitchName(_desk(2, '百家乐', '2'))), '正在换到2...');
    expect(deskSwitchName(_desk(7, '龙虎', '7台')), '7台');
    expect(deskSwitchName(_desk(8, '百家乐', '百家乐1')), '百家乐1');
    expect(deskSwitchName(_desk(9, '龙虎', '龙虎3')), '龙虎3');
  });

  testWidgets('panel filters desks and marks the active desk by id', (
    tester,
  ) async {
    await tester.pumpWidget(_host(currentId: 2));
    expect(find.byKey(const ValueKey('table-switch-panel')), findsOneWidget);
    expect(
      tester
          .widgetList<Text>(
            find.descendant(
              of: find.byKey(const ValueKey('desk-header-1')),
              matching: find.byType(Text),
            ),
          )
          .first
          .data,
      '1',
    );
    expect(find.text('百家乐2'), findsOneWidget);
    expect(find.text('龙虎3'), findsNothing);
    expect(find.text('庄:1'), findsWidgets);
    expect(find.text('您当前所在的台'), findsOneWidget);
    expect(find.byIcon(Icons.location_on), findsOneWidget);
    expect(find.byKey(const ValueKey('desk-progress-1')), findsOneWidget);
    expect(tester.widget<Text>(find.text('全部')).style?.color, Colors.black);
    expect(tester.widget<Text>(find.text('百家乐')).style?.color, Colors.white);
    expect(tester.widget<Text>(find.text('龙虎')).style?.color, Colors.black);
    final allTab = tester.widget<Ink>(
      find.ancestor(of: find.text('全部'), matching: find.byType(Ink)).first,
    );
    final allDecoration = allTab.decoration! as BoxDecoration;
    expect(allDecoration.border, isNull);
    expect(
      allDecoration.borderRadius,
      const BorderRadius.only(
        topLeft: Radius.circular(14),
        topRight: Radius.zero,
      ),
    );
    expect(
      tester.widget<Text>(find.text('全部')).style?.fontWeight,
      FontWeight.w500,
    );

    final currentHeader = find.byKey(const ValueKey('desk-header-2'));
    final headerHeight = tester.getSize(currentHeader).height;
    final currentTexts = tester
        .widgetList<Text>(
          find.descendant(of: currentHeader, matching: find.byType(Text)),
        )
        .toList();
    expect(currentTexts.first.data, '百家乐2');
    expect(currentTexts.first.style?.color, Colors.white);
    expect(
      currentTexts.first.style?.fontSize,
      closeTo(headerHeight * 0.52, 0.01),
    );
    for (final statistic in currentTexts.skip(1)) {
      expect(statistic.style?.color, Colors.white);
      expect(
        statistic.style?.fontSize,
        closeTo(headerHeight * 0.52 * 0.92, 0.01),
      );
    }

    final otherHeader = find.byKey(const ValueKey('desk-header-1'));
    final otherTexts = tester.widgetList<Text>(
      find.descendant(of: otherHeader, matching: find.byType(Text)),
    );
    expect(otherTexts.first.style?.color, const Color(0xFFE6E2D9));
    for (final statistic in otherTexts.skip(1)) {
      expect(statistic.style?.color, const Color(0xFFE0E0E0));
    }

    await tester.tap(find.byKey(const ValueKey('desk-tab-龙虎')));
    await tester.pump();
    expect(tester.widget<Text>(find.text('全部')).style?.color, Colors.black);
    expect(tester.widget<Text>(find.text('百家乐')).style?.color, Colors.black);
    expect(tester.widget<Text>(find.text('龙虎')).style?.color, Colors.white);
    final lastTab = tester.widget<Ink>(
      find.ancestor(of: find.text('龙虎'), matching: find.byType(Ink)).first,
    );
    final lastDecoration = lastTab.decoration! as BoxDecoration;
    expect(lastDecoration.border, isNull);
    expect(
      lastDecoration.borderRadius,
      const BorderRadius.only(
        topLeft: Radius.zero,
        topRight: Radius.circular(14),
      ),
    );
    expect(find.text('龙虎3'), findsOneWidget);
    expect(find.byKey(const ValueKey('desk-header-1')), findsNothing);
    expect(find.text('您当前所在的台'), findsNothing);
    expect(find.text('龙:1'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('desk-tab-全部')));
    await tester.pump();
    expect(find.text('龙虎3'), findsOneWidget);
    expect(find.text('百家乐2'), findsOneWidget);
    expect(find.text('您当前所在的台'), findsOneWidget);
  });

  testWidgets('panel progress follows the live desk countdown', (tester) async {
    var remaining = 8;
    late StateSetter updateDesk;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              updateDesk = setState;
              return TableSwitchPanel(
                desks: [
                  _desk(
                    1,
                    '百家乐',
                    '1',
                    results: const [
                      {'round_id': 11, 'key': 'banker'},
                    ],
                  ),
                ],
                currentDeskId: 1,
                initialType: 'BACCARAT',
                trial: false,
                clockFor: (_) => DeskListClock(
                  status: 'betting',
                  remainingSeconds: remaining,
                  bettingSeconds: 20,
                ),
                onSelect: (_) {},
              );
            },
          ),
        ),
      ),
    );
    final progress = find.descendant(
      of: find.byKey(const ValueKey('desk-progress-1')),
      matching: find.byType(FractionallySizedBox),
    );
    expect(tester.widget<FractionallySizedBox>(progress).widthFactor, 0.4);

    updateDesk(() => remaining = 7);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 475));
    final moving = tester.widget<FractionallySizedBox>(progress).widthFactor!;
    expect(moving, lessThan(0.4));
    expect(moving, greaterThan(0.35));
    await tester.pump(const Duration(milliseconds: 475));
    expect(
      tester.widget<FractionallySizedBox>(progress).widthFactor,
      closeTo(0.35, 0.001),
    );
  });

  testWidgets('selecting the current desk does not request a switch', (
    tester,
  ) async {
    final selected = <int>[];
    await tester.pumpWidget(
      _host(
        currentId: 1,
        onSelect: (desk) {
          final choice = decideDeskSwitch(
            selectedId: desk['id'] as int,
            currentId: 1,
            switching: false,
          );
          if (choice == DeskSwitchChoice.start) {
            selected.add(desk['id'] as int);
          }
        },
      ),
    );

    await tester.tap(find.byKey(const ValueKey('desk-switch-1')));
    await tester.pump();
    expect(selected, isEmpty);
    expect(find.text('您当前所在的台'), findsOneWidget);
  });

  testWidgets('selecting another desk is reported once while switching', (
    tester,
  ) async {
    var switching = false;
    final selected = <int>[];
    await tester.pumpWidget(
      _host(
        currentId: 1,
        onSelect: (desk) {
          final choice = decideDeskSwitch(
            selectedId: desk['id'] as int,
            currentId: 1,
            switching: switching,
          );
          if (choice != DeskSwitchChoice.start) return;
          switching = true;
          selected.add(desk['id'] as int);
        },
      ),
    );

    await tester.tap(find.byKey(const ValueKey('desk-switch-2')));
    await tester.tap(find.byKey(const ValueKey('desk-switch-2')));
    await tester.pump();
    expect(selected, [2]);
  });

  testWidgets('switching overlay names the destination and blocks dismiss', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: DeskSwitchOverlay(deskName: '百家乐2台')),
      ),
    );
    expect(find.text('正在换到百家乐2台...'), findsOneWidget);
    expect(find.byType(ModalBarrier), findsWidgets);
  });

  testWidgets('panel fits portrait and landscape widths', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_host(currentId: 1));
    final portrait = tester.getSize(
      find.byKey(const ValueKey('table-switch-panel')),
    );
    expect(portrait.width, closeTo(390 * tableSwitchPanelWidthFactor, 0.6));
    final header = tester.getSize(find.byKey(const ValueKey('desk-header-1')));
    final bar = tester.getSize(find.byKey(const ValueKey('desk-progress-1')));
    final tab = tester.getSize(find.byKey(const ValueKey('desk-tab-全部')));
    // Tabs use the larger reference ratio; desk chrome is viewport-driven.
    expect(
      tab.height / portrait.width,
      closeTo(tableSwitchTabOverWidth, 0.004),
    );
    expect(header.height, greaterThan(bar.height));
    expect(header.height, greaterThanOrEqualTo(16));
    expect(bar.height, lessThanOrEqualTo(8.5));
    expect(find.byKey(const ValueKey('road-grid-marker')), findsWidgets);
    expect(find.byKey(const ValueKey('road-grid-big')), findsWidgets);
    expect(find.byKey(const ValueKey('road-grid-bigEye')), findsNothing);
    expect(find.text('珠盘路'), findsWidgets);
    expect(find.text('大路'), findsWidgets);
    final panel = tester.getSize(
      find.byKey(const ValueKey('table-switch-panel')),
    );
    final gap = tester.getSize(
      find.byKey(const ValueKey('road-board-gap')).first,
    );
    final units = 6 + 13 + listRoadGapOverBeadCell;
    expect(
      gap.width / panel.width,
      closeTo(listRoadGapOverBeadCell / units, 0.004),
    );

    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpWidget(_host(currentId: 1));
    final landscape = tester.getSize(
      find.byKey(const ValueKey('table-switch-panel')),
    );
    expect(landscape.width, lessThan(844));
    expect(landscape.height, greaterThan(300));
    final landscapeError = tester.takeException();
    expect(landscapeError, isNull, reason: '$landscapeError');
  });

  testWidgets('confirmed stakes show a ¥ mark and staged amounts do not', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(currentId: 2, confirmedBetAmountByDesk: const {2: 100, 1: 0}),
    );

    expect(find.byKey(const ValueKey('desk-bet-mark-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('desk-bet-mark-1')), findsNothing);
    expect(find.byKey(const ValueKey('desk-bet-mark-3')), findsNothing);
    expect(find.byIcon(Icons.location_on), findsOneWidget);
    expect(find.text('¥'), findsOneWidget);

    final mark = tester.widget<DeskConfirmedBetMark>(
      find.byKey(const ValueKey('desk-bet-mark-2')),
    );
    expect(mark.size, inInclusiveRange(8, 16));
  });

  testWidgets(
    'roadmap board keeps 6x6 and 13x6 grids with outer margin and reference watermarks',
    (tester) async {
      await tester.pumpWidget(_host(currentId: 1));
      final markerGrid = tester.widget<RoadmapGridView>(
        find.byKey(const ValueKey('road-grid-marker')).first,
      );
      final bigGrid = tester.widget<RoadmapGridView>(
        find.byKey(const ValueKey('road-grid-big')).first,
      );
      expect(markerGrid.visibleRows, 6);
      expect(markerGrid.visibleColumns, 6);
      expect(bigGrid.visibleRows, 6);
      expect(bigGrid.visibleColumns, 13);
      expect(markerGrid.boardColor, Colors.transparent);
      expect(bigGrid.boardColor, Colors.transparent);

      final panelRect = tester.getRect(
        find.byKey(const ValueKey('table-switch-panel')),
      );
      final markerRect = tester.getRect(
        find.byKey(const ValueKey('road-grid-marker')).first,
      );
      final bigRect = tester.getRect(
        find.byKey(const ValueKey('road-grid-big')).first,
      );
      expect(markerRect.left, greaterThan(panelRect.left));
      expect(bigRect.right, lessThan(panelRect.right));

      final beadWatermark = tester.widget<Text>(find.text('珠盘路').first);
      final bigWatermark = tester.widget<Text>(find.text('大路').first);
      final expectedTitle = math.max(8.0, markerGrid.cellHeight * 0.90);
      for (final watermark in [beadWatermark, bigWatermark]) {
        expect(watermark.style?.color, const Color(0x4D9A9A9A));
        expect(
          watermark.style?.letterSpacing,
          closeTo(expectedTitle * 0.42, 0.01),
        );
        expect(watermark.style?.fontWeight, FontWeight.w500);
        expect(watermark.style?.fontSize, closeTo(expectedTitle, 0.5));
      }
    },
  );

  testWidgets(
    'panel closes on empty panel tap, not on outside tap, tab tap, or scroll',
    (tester) async {
      var closed = 0;
      var leftTaps = 0;
      final selected = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    key: const ValueKey('left-detail-area'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => leftTaps++,
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TableSwitchPanel(
                    desks: [for (var i = 1; i <= 8; i++) _desk(i, '百家乐', '$i')],
                    currentDeskId: 1,
                    initialType: 'BACCARAT',
                    trial: true,
                    clockFor: (_) => null,
                    onClose: () => closed++,
                    onSelect: (desk) => selected.add(desk['id'] as int),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      // Tapping exposed left-side area does not close the panel.
      await tester.tapAt(const Offset(20, 200));
      await tester.pump();
      expect(leftTaps, 1);
      expect(closed, 0);

      // Tapping a category tab switches tabs without calling onClose.
      await tester.tap(find.byKey(const ValueKey('desk-tab-全部')));
      await tester.pump();
      expect(closed, 0);

      // Tapping a desk card calls onSelect without also calling onClose.
      await tester.tap(find.byKey(const ValueKey('desk-switch-2')));
      await tester.pump();
      expect(selected, [2]);
      expect(closed, 0);

      // Vertical scrolling inside the list works without calling onClose.
      await tester.drag(
        find.byKey(const ValueKey('table-switch-list')),
        const Offset(0, -150),
      );
      await tester.pump();
      expect(closed, 0);

      // Tapping empty chrome on the panel (tab-row side inset) calls onClose.
      final panelRect = tester.getRect(
        find.byKey(const ValueKey('table-switch-panel')),
      );
      await tester.tapAt(Offset(panelRect.left + 2, panelRect.top + 8));
      await tester.pump();
      expect(closed, 1);
    },
  );

  testWidgets(
    'trial user always sees 试玩中 on roadmap including while shuffling',
    (tester) async {
      final shufflingDesk = {..._desk(4, '百家乐', '4'), 'shuffling': true};
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TableSwitchPanel(
              desks: [shufflingDesk],
              currentDeskId: 1,
              initialType: 'BACCARAT',
              trial: true,
              clockFor: (_) => null,
              onSelect: (_) {},
            ),
          ),
        ),
      );
      expect(find.text('洗牌中...'), findsWidgets);
      expect(find.text('试玩中'), findsOneWidget);
    },
  );

  testWidgets(
    'initial viewport shows 4 complete tables and the 5th desk header',
    (tester) async {
      const viewports = <Size>[
        Size(320, 568),
        Size(393, 873),
        Size(430, 932),
        Size(600, 960),
        Size(800, 1280),
        Size(1024, 1366),
        Size(844, 390),
        Size(1280, 800),
      ];
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final desks = [
        for (var i = 1; i <= 8; i++)
          _desk(
            i,
            '百家乐',
            '$i',
            results: [
              {'round_id': i * 10, 'key': 'banker'},
              {'round_id': i * 10 + 1, 'key': 'player'},
              {'round_id': i * 10 + 2, 'key': 'tie'},
            ],
          ),
      ];

      for (final viewSize in viewports) {
        tester.view.physicalSize = viewSize;
        tester.view.devicePixelRatio = 1;
        // Drop the previous tree so a scrolled list cannot restore its offset.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Align(
                alignment: Alignment.centerRight,
                child: TableSwitchPanel(
                  desks: desks,
                  currentDeskId: 1,
                  initialType: 'BACCARAT',
                  trial: false,
                  clockFor: (_) => null,
                  onSelect: (_) {},
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        final listRect = tester.getRect(
          find.byKey(const ValueKey('table-switch-list')),
        );
        final reason = '${viewSize.width}x${viewSize.height}';

        for (final id in [1, 2, 3, 4]) {
          final header = tester.getRect(
            find.byKey(ValueKey('desk-header-$id')),
          );
          final bar = tester.getRect(find.byKey(ValueKey('desk-progress-$id')));
          final card = tester.getRect(find.byKey(ValueKey('desk-switch-$id')));
          expect(
            header.top,
            greaterThanOrEqualTo(listRect.top - 0.5),
            reason: reason,
          );
          expect(
            card.bottom,
            lessThanOrEqualTo(listRect.bottom + 0.5),
            reason: reason,
          );
          expect(bar.height, greaterThan(0), reason: reason);
        }

        final fifthHeader = tester.getRect(
          find.byKey(const ValueKey('desk-header-5')),
        );
        expect(
          fifthHeader.top,
          greaterThanOrEqualTo(listRect.top - 0.5),
          reason: reason,
        );
        expect(
          fifthHeader.bottom,
          lessThanOrEqualTo(listRect.bottom + 1.0),
          reason: '$reason: 5th header must stay fully inside the viewport',
        );
        expect(
          fifthHeader.bottom,
          closeTo(listRect.bottom, 2.0),
          reason:
              '$reason: 5th header should sit at the bottom of the viewport',
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('desk-header-5')),
            matching: find.textContaining('庄:'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('desk-header-5')),
            matching: find.textContaining('闲:'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('desk-header-5')),
            matching: find.textContaining('和:'),
          ),
          findsOneWidget,
        );

        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('desk-header-8')),
          240,
          scrollable: find.descendant(
            of: find.byKey(const ValueKey('table-switch-list')),
            matching: find.byType(Scrollable),
          ),
        );
        await tester.pump();
        expect(
          find.byKey(const ValueKey('desk-header-8')),
          findsOneWidget,
          reason: reason,
        );
        expect(tester.takeException(), isNull, reason: reason);
      }
    },
  );
}

Map<String, dynamic> _desk(
  int id,
  String gameName,
  String name, {
  String type = 'BACCARAT',
  String status = 'betting',
  List<Map<String, dynamic>> results = const [],
}) {
  return {
    'id': id,
    'name': name,
    'position': id,
    'game': {
      'name': gameName,
      'type': type,
      'position': type == 'LONGHU' ? 2 : 1,
    },
    'last_round': {'id': id, 'status': status, 'session_id': 1},
    'session': {'id': 1},
    'results': results,
  };
}

Widget _host({
  required int currentId,
  ValueChanged<Map<String, dynamic>>? onSelect,
  Map<int, num> confirmedBetAmountByDesk = const {},
}) {
  final desks = [
    _desk(
      1,
      '百家乐',
      '1',
      results: const [
        {'round_id': 11, 'key': 'banker'},
      ],
    ),
    _desk(
      2,
      '百家乐',
      '百家乐2',
      results: const [
        {'round_id': 21, 'key': 'player'},
      ],
    ),
    _desk(
      3,
      '龙虎',
      '龙虎3',
      type: 'LONGHU',
      results: const [
        {'round_id': 31, 'key': 'dragon'},
      ],
    ),
  ];
  return MaterialApp(
    home: Scaffold(
      body: Align(
        alignment: Alignment.centerRight,
        child: TableSwitchPanel(
          desks: desks,
          currentDeskId: currentId,
          initialType: 'BACCARAT',
          trial: true,
          confirmedBetAmountByDesk: confirmedBetAmountByDesk,
          clockFor: (id) => id == 1
              ? const DeskListClock(
                  status: 'betting',
                  remainingSeconds: 20,
                  bettingSeconds: 25,
                )
              : null,
          onSelect: onSelect ?? (_) {},
        ),
      ),
    ),
  );
}
