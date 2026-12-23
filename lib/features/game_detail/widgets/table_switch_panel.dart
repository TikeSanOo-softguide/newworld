import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../lobby/desk_name.dart';
import '../../lobby/desk_session_state.dart';
import '../../lobby/models/lobby_round_result.dart';
import '../../lobby/realtime/desk_betting_clock.dart';
import '../../lobby/roadmap/roadmap_calculations.dart';
import '../../lobby/roadmap/roadmap_models.dart';
import '../../lobby/roadmap/roadmap_painter.dart';
import '../../lobby/roadmap/roadmap_title_watermark.dart';
import '../../lobby/widgets/lobby_dashboard_widgets.dart';
import '../table_switch_layout.dart';
import 'cross_desk_result_overlay.dart';

/// Reference frame is 600px wide and the list starts at x=94.
const tableSwitchPanelWidthFactor = 506 / 600;

enum DeskSwitchChoice { ignore, stay, start }

/// Same desk closes the list. Another desk starts a switch. A second tap
/// while one switch is running is ignored.
DeskSwitchChoice decideDeskSwitch({
  required int? selectedId,
  required int currentId,
  required bool switching,
}) {
  if (selectedId == null || switching) return DeskSwitchChoice.ignore;
  if (selectedId == currentId) return DeskSwitchChoice.stay;
  return DeskSwitchChoice.start;
}

/// Header label used by the list and by `正在换到…`.
String deskSwitchName(Map<String, dynamic> desk) {
  final game = desk['game'];
  final gameName = game is Map ? game['name']?.toString() ?? '' : '';
  final name = desk['name']?.toString() ?? '';
  final combined = formatDeskDisplayName(
    gameName: gameName,
    deskName: name,
    suffix: '台',
  );
  return combined.isEmpty ? '台桌' : combined;
}

String deskSwitchMessage(String deskName) => '正在换到$deskName...';

/// Shown while the list is open. It stays in the visible strip, vertically
/// centered, with its right side against the list.
class TableSwitchEdgeButton extends StatelessWidget {
  const TableSwitchEdgeButton({
    super.key,
    required this.onPressed,
    this.width,
    this.height,
  });

  final VoidCallback onPressed;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);

    final buttonWidth = width ?? size.width * (64 / 600);
    final buttonHeight = height ?? size.height * (176 / 960);
    final radius = buttonWidth * 0.28;
    final borderRadius = BorderRadius.only(
      topLeft: Radius.circular(radius),
      bottomLeft: Radius.circular(radius),
    );

    return SizedBox(
      width: buttonWidth,
      height: buttonHeight,
      child: Material(
        color: Colors.transparent,
        borderRadius: borderRadius,
        child: InkWell(
          key: const ValueKey('table-switch-edge-button'),
          borderRadius: borderRadius,
          onTap: onPressed,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: borderRadius,
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF0E233F), Color(0xFF405E7C)],
              ),
              border: Border.all(color: const Color(0xFFEAF2F8), width: 1.5),
            ),

            child: Padding(
              padding: EdgeInsets.symmetric(vertical: buttonHeight * 0.08),
              child: Center(
                child: Text(
                  '切\n换\n台\n桌',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: const Color(0xFFF2F5F8),
                    fontSize: buttonWidth * 0.42,
                    fontWeight: FontWeight.w500,
                    height: 1.28,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class DeskSwitchOverlay extends StatelessWidget {
  const DeskSwitchOverlay({super.key, required this.deskName});

  final String deskName;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const ModalBarrier(dismissible: false, color: Color(0x99000000)),
        Center(
          child: Text(
            deskSwitchMessage(deskName),
            key: const ValueKey('desk-switch-message'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class DeskListClock {
  const DeskListClock({
    required this.status,
    required this.remainingSeconds,
    required this.bettingSeconds,
  });

  final String? status;
  final int remainingSeconds;
  final int bettingSeconds;

  bool get showsProgress =>
      status == 'betting' && bettingSeconds > 0 && remainingSeconds > 0;

  double get progress => countdownProgress(
    remainingSeconds: remainingSeconds,
    bettingDuration: bettingSeconds,
  );
}

class TableSwitchPanel extends StatefulWidget {
  const TableSwitchPanel({
    super.key,
    required this.desks,
    required this.currentDeskId,
    required this.initialType,
    required this.trial,
    required this.clockFor,
    required this.onSelect,
    this.onClose,
    this.confirmedBetAmountByDesk = const {},
  });

  final List<Map<String, dynamic>> desks;
  final int currentDeskId;
  final String initialType;
  final bool trial;
  final DeskListClock? Function(int deskId) clockFor;
  final ValueChanged<Map<String, dynamic>> onSelect;
  final VoidCallback? onClose;

  /// Confirmed stake totals. A value above zero draws the ¥ mark.
  final Map<int, num> confirmedBetAmountByDesk;

  @override
  State<TableSwitchPanel> createState() => _TableSwitchPanelState();
}

class _TableSwitchPanelState extends State<TableSwitchPanel> {
  late String _type = _normalizedType(widget.initialType);

  @override
  Widget build(BuildContext context) {
    final width =
        MediaQuery.sizeOf(context).width * tableSwitchPanelWidthFactor;
    final visible = _visibleDesks();
    final tabHeight = tableSwitchTabHeight(width);
    return Material(
      key: const ValueKey('table-switch-panel'),
      color: const Color(0xFF000000),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onClose,
        child: SizedBox(
          width: width,
          child: Column(
            children: [
              _CategoryTabs(
                selected: _type,
                height: tabHeight,
                onSelected: (type) => setState(() => _type = type),
              ),
              Expanded(
                child: visible.isEmpty
                    ? const Center(
                        child: Text(
                          '暂无台桌',
                          style: TextStyle(color: Colors.white70),
                        ),
                      )
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          final layout = tableSwitchListLayout(
                            panelWidth: width,
                            listViewportHeight: constraints.maxHeight,
                          );
                          return ListView.builder(
                            key: const ValueKey('table-switch-list'),
                            padding: EdgeInsets.zero,
                            itemExtent: layout.sectionHeight,
                            itemCount: visible.length,
                            itemBuilder: (context, index) {
                              final desk = visible[index];
                              final id = _asInt(desk['id']) ?? 0;
                              return _DeskSwitchCard(
                                desk: desk,
                                layout: layout,
                                current: id == widget.currentDeskId,
                                trial: widget.trial,
                                clock: widget.clockFor(id),
                                hasConfirmedBet:
                                    (widget.confirmedBetAmountByDesk[id] ?? 0) >
                                    0,
                                onTap: () => widget.onSelect(desk),
                              );
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Map<String, dynamic>> _visibleDesks() {
    final rows = widget.desks.where((desk) {
      if (_type == 'ALL') return true;
      return _deskType(desk) == _type;
    }).toList();
    rows.sort((a, b) {
      final byGame = _gamePosition(a).compareTo(_gamePosition(b));
      if (byGame != 0) return byGame;
      return (_asInt(a['position']) ?? 0).compareTo(_asInt(b['position']) ?? 0);
    });
    return rows;
  }
}

class _CategoryTabs extends StatelessWidget {
  const _CategoryTabs({
    required this.selected,
    required this.height,
    required this.onSelected,
  });

  final String selected;
  final double height;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final gap = height * (6 / 47);
    return SizedBox(
      height: height,
      child: Padding(
        padding: EdgeInsets.only(left: gap * 1.3, right: gap * 4),
        child: Row(
          children: [
            for (final tab in const [
              ('ALL', '全部'),
              ('BACCARAT', '百家乐'),
              ('LONGHU', '龙虎'),
            ]) ...[
              if (tab.$1 != 'ALL') SizedBox(width: gap),
              Expanded(
                child: _CategoryTab(
                  label: tab.$2,
                  height: height,
                  selected: selected == tab.$1,
                  onTap: () => onSelected(tab.$1),
                  isFirst: tab.$1 == 'ALL',
                  isLast: tab.$1 == 'LONGHU',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CategoryTab extends StatelessWidget {
  const _CategoryTab({
    required this.label,
    required this.height,
    required this.selected,
    required this.onTap,
    this.isFirst = false,
    this.isLast = false,
  });

  final String label;
  final double height;
  final bool selected;
  final VoidCallback onTap;
  final bool isFirst;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.only(
      topLeft: Radius.circular(isFirst ? 14 : 0),
      topRight: Radius.circular(isLast ? 14 : 0),
    );
    return Material(
      color: const Color(0xFF000000),
      child: InkWell(
        borderRadius: borderRadius,
        key: ValueKey('desk-tab-$label'),
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: borderRadius,
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: selected
                  ? const [Color(0xFF1A3E62), Color(0xFF4E7394)]
                  : const [Color(0xFF0E233F), Color(0xFF405E7C)],
            ),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : Colors.black,
                fontSize: height * 0.40,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DeskSwitchCard extends StatelessWidget {
  const _DeskSwitchCard({
    required this.desk,
    required this.layout,
    required this.current,
    required this.trial,
    required this.clock,
    required this.hasConfirmedBet,
    required this.onTap,
  });

  final Map<String, dynamic> desk;
  final TableSwitchListLayout layout;
  final bool current;
  final bool trial;
  final DeskListClock? clock;
  final bool hasConfirmedBet;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final id = _asInt(desk['id']) ?? 0;
    final longhu = _deskType(desk) == 'LONGHU';
    final results = _results(desk);
    final roadmap = results
        .map((result) => RoadmapResult(key: result.key))
        .toList(growable: false);
    final shuffling = deskIsShuffling(desk);
    final progress = _progress(clock, desk);
    final width = layout.panelWidth;
    final headerHeight = layout.headerHeight;
    final barHeight = layout.barHeight;
    final fontSize = headerHeight * 0.52;
    final deskNameColor = current ? Colors.white : const Color(0xFFE6E2D9);
    final statisticColor = current ? Colors.white : const Color(0xFFE0E0E0);
    return GestureDetector(
      key: ValueKey('desk-switch-$id'),
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: ClipRect(
        child: SizedBox(
          height: layout.sectionHeight,
          child: Padding(
            padding: EdgeInsets.only(bottom: layout.sectionGap),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  key: ValueKey('desk-header-$id'),
                  height: headerHeight,
                  padding: EdgeInsets.symmetric(horizontal: width * (8 / 505)),
                  color: const Color(0xFF000000),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 5,
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                _listTitle(desk),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: deskNameColor,
                                  fontSize: fontSize,
                                  fontWeight: FontWeight.w600,
                                  height: 1,
                                ),
                              ),
                            ),
                            if (hasConfirmedBet) ...[
                              SizedBox(width: fontSize * 0.35),
                              DeskConfirmedBetMark(
                                key: ValueKey('desk-bet-mark-$id'),
                                size: math.min(16.0, headerHeight * 0.55),
                              ),
                            ],
                          ],
                        ),
                      ),
                      for (final stat in _statistics(results, longhu: longhu))
                        Expanded(
                          flex: 3,
                          child: Text(
                            stat,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: statisticColor,
                              fontSize: fontSize * 0.92,
                              fontWeight: FontWeight.w600,
                              height: 1,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                SizedBox(
                  key: ValueKey('desk-progress-$id'),
                  height: barHeight,
                  child: ColoredBox(
                    color: const Color(0xFF2B4863),
                    child: AnimatedFractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: progress ?? 0,
                      duration: const Duration(milliseconds: 950),
                      curve: Curves.linear,
                      child: const ColoredBox(color: Color(0xFF00FC97)),
                    ),
                  ),
                ),
                Expanded(
                  child: _SwitchRoadPreview(
                    roadmap: roadmap,
                    shuffling: shuffling,
                    trial: trial,
                    current: current,
                    boardColor: shuffling
                        ? listShuffleBoardColor
                        : listRoadBoardColor,
                    lineColor: shuffling
                        ? listShuffleLineColor
                        : const Color(0xFFC2C2C2),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bead plate and big road at the same cell size. The reference row has no
/// derived roads under the big road.
class _SwitchRoadPreview extends StatelessWidget {
  const _SwitchRoadPreview({
    required this.roadmap,
    required this.shuffling,
    required this.trial,
    required this.current,
    required this.boardColor,
    required this.lineColor,
  });

  final List<RoadmapResult> roadmap;
  final bool shuffling;
  final bool trial;
  final bool current;
  final Color boardColor;
  final Color lineColor;

  static const beadColumns = tableSwitchBeadColumns;
  static const bigColumns = tableSwitchBigColumns;
  static const cellAspect = tableSwitchRoadCellAspect;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: Stack(
        children: [
          ColoredBox(
            color: boardColor,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final outerMargin =
                    constraints.maxWidth * tableSwitchRoadMarginOverWidth;
                final innerWidth = (constraints.maxWidth - outerMargin * 2)
                    .clamp(0.0, double.infinity)
                    .toDouble();
                final innerHeight = (constraints.maxHeight - outerMargin * 2)
                    .clamp(0.0, double.infinity)
                    .toDouble();
                final units =
                    beadColumns + bigColumns + listRoadGapOverBeadCell;
                final cellFromWidth = units <= 0 ? 0.0 : innerWidth / units;
                final squareGridHeight = cellFromWidth * beadPlateRows;
                late final double cellWidth;
                late final double cellHeight;
                if (innerHeight > 0 && squareGridHeight > innerHeight) {
                  // Short board: keep square cells and fit the 6-row grid.
                  cellHeight = innerHeight / beadPlateRows;
                  cellWidth = cellHeight;
                } else {
                  // Tall board: keep full width and fill the allocated height.
                  cellWidth = cellFromWidth;
                  cellHeight = innerHeight > 0
                      ? innerHeight / beadPlateRows
                      : cellFromWidth;
                }
                final title = cellHeight * 0.90;
                final boardGap = cellWidth * listRoadGapOverBeadCell;
                final gridHeight = cellHeight * beadPlateRows;
                return Padding(
                  padding: EdgeInsets.all(outerMargin),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: SizedBox(
                      width: cellWidth * units,
                      height: gridHeight,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: cellWidth * beadColumns,
                            height: gridHeight,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                IgnorePointer(
                                  child: RoadmapTitleWatermark(
                                    label: '珠盘路',
                                    size: title,
                                  ),
                                ),
                                _grid(
                                  calculateMarkerRoad(roadmap),
                                  columns: beadColumns,
                                  cellWidth: cellWidth,
                                  cellHeight: cellHeight,
                                ),
                              ],
                            ),
                          ),
                          SizedBox(
                            key: const ValueKey('road-board-gap'),
                            width: boardGap,
                          ),
                          SizedBox(
                            width: cellWidth * bigColumns,
                            height: gridHeight,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                IgnorePointer(
                                  child: RoadmapTitleWatermark(
                                    label: '大路',
                                    size: title,
                                  ),
                                ),
                                _grid(
                                  calculateBigRoad(roadmap),
                                  columns: bigColumns,
                                  cellWidth: cellWidth,
                                  cellHeight: cellHeight,
                                ),
                                if (trial || shuffling)
                                  IgnorePointer(
                                    child: _SwitchRoadStamp(
                                      shuffling: shuffling,
                                      trial: trial,
                                      title: title,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          if (current) const Positioned.fill(child: _CurrentDeskMark()),
        ],
      ),
    );
  }

  Widget _grid(
    RoadmapGrid grid, {
    required int columns,
    required double cellWidth,
    required double cellHeight,
  }) {
    final aspect = cellWidth <= 0 ? cellAspect : cellHeight / cellWidth;
    return RoadmapGridView(
      key: ValueKey('road-grid-${grid.type.name}'),
      grid: grid,
      cellWidth: cellWidth,
      cellHeight: cellHeight,
      visibleRows: beadPlateRows,
      visibleColumns: columns,
      heightOverWidth: aspect,
      boardColor: Colors.transparent,
      gridLineColor: lineColor,
      gridLineWidth: 1,
      referenceMarkers: true,
    );
  }
}

class _CurrentDeskMark extends StatelessWidget {
  const _CurrentDeskMark();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      key: ValueKey('current-desk-marker'),
      color: Color(0x7C000000),
      child: Align(alignment: Alignment(0.60, 0), child: _CurrentDeskLabel()),
    );
  }
}

class _CurrentDeskLabel extends StatelessWidget {
  const _CurrentDeskLabel();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final pin = (constraints.maxHeight * 0.30).clamp(28.0, 52.0);
        return FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.location_on,
                color: const Color(0xFFD2131B),
                size: pin,
              ),
              Text(
                '您当前所在的台',
                style: TextStyle(
                  color: const Color(0xFFD2131B),
                  fontSize: pin * 0.38,
                  fontWeight: FontWeight.w700,
                  height: 1.05,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SwitchRoadStamp extends StatelessWidget {
  const _SwitchRoadStamp({
    required this.shuffling,
    required this.trial,
    required this.title,
  });

  final bool shuffling;
  final bool trial;
  final double title;

  @override
  Widget build(BuildContext context) {
    final shufflingText = Text(
      '洗牌中...',
      style: TextStyle(
        color: const Color(0xF2F20300),
        fontSize: title * 1.15,
        fontStyle: FontStyle.italic,
        fontWeight: FontWeight.w800,
      ),
    );
    if (!shuffling) return _TrialStamp(title: title);
    if (!trial) return shufflingText;
    return Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        _TrialStamp(title: title),
        Transform.translate(
          offset: Offset(0, -title * 1.45),
          child: shufflingText,
        ),
      ],
    );
  }
}

class _TrialStamp extends StatelessWidget {
  const _TrialStamp({required this.title});

  final double title;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: title * 0.7,
        vertical: title * 0.22,
      ),
      decoration: BoxDecoration(
        border: Border.all(color: const Color(0xF2C44746), width: 1),
      ),
      child: Text(
        '试玩本路',
        style: TextStyle(
          color: const Color(0xF2C44746),
          fontSize: title * 0.85,
          fontWeight: FontWeight.w500,
          height: 1,
        ),
      ),
    );
  }
}

String _normalizedType(String type) {
  final upper = type.toUpperCase();
  if (upper == 'LONGHU' || upper == 'BACCARAT') return upper;
  return 'ALL';
}

String _deskType(Map<String, dynamic> desk) {
  final game = desk['game'];
  if (game is Map) return game['type']?.toString().toUpperCase() ?? '';
  return '';
}

int _gamePosition(Map<String, dynamic> desk) {
  final game = desk['game'];
  if (game is Map) return _asInt(game['position']) ?? 1 << 20;
  return 1 << 20;
}

String _listTitle(Map<String, dynamic> desk) {
  final named = deskSwitchName(desk);
  return named.endsWith('台') ? named.substring(0, named.length - 1) : named;
}

List<String> _statistics(
  List<LobbyRoundResult> results, {
  required bool longhu,
}) {
  int count(String key) =>
      results.where((result) => result.key.split('|').contains(key)).length;
  if (longhu) {
    return ['龙:${count('dragon')}', '虎:${count('tiger')}', '和:${count('tie')}'];
  }
  return ['庄:${count('banker')}', '闲:${count('player')}', '和:${count('tie')}'];
}

double? _progress(DeskListClock? clock, Map<String, dynamic> desk) {
  if (clock == null || deskIsShuffling(desk)) return null;
  return clock.showsProgress ? clock.progress : null;
}

List<LobbyRoundResult> _results(Map<String, dynamic> desk) {
  final id = _asInt(desk['id']) ?? 0;
  final raw = desk['results'];
  if (raw is! List) return const [];
  final results = <LobbyRoundResult>[];
  for (final item in raw) {
    try {
      results.add(LobbyRoundResult.fromApi(id, item));
    } on FormatException {
      continue;
    }
  }
  return results;
}

int? _asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '');
}
