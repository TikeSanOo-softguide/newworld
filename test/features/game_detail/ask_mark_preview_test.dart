import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newsworld/features/game_detail/widgets/baccarat_roadmap_panel.dart';
import 'package:newsworld/features/lobby/models/lobby_round_result.dart';
import 'package:newsworld/features/lobby/roadmap/roadmap_models.dart';
import 'package:newsworld/features/lobby/roadmap/roadmap_painter.dart';

void main() {
  test('Ask Road painter matches the reference marker symbols', () async {
    final ring = await _paintGuess(RoadmapMarkerShape.ring);
    expect(await _pixel(ring, 20, 20), Colors.white);
    _expectRed(await _pixel(ring, 35, 20));
    expect(await _pixel(ring, 38, 20), Colors.white);
    ring.dispose();

    final solid = await _paintGuess(RoadmapMarkerShape.solid);
    _expectRed(await _pixel(solid, 20, 20));
    _expectRed(await _pixel(solid, 35, 20));
    expect(await _pixel(solid, 37, 20), Colors.white);
    solid.dispose();

    final slash = await _paintGuess(RoadmapMarkerShape.slash);
    _expectRed(await _pixel(slash, 10, 30));
    expect(await _pixel(slash, 10, 10), Colors.white);
    slash.dispose();
  });

  testWidgets('ask marks follow history length and can differ by side', (
    tester,
  ) async {
    await _show(tester, const []);
    expect(find.text('庄问路'), findsOneWidget);
    expect(find.text('闲问路'), findsOneWidget);
    _expectMarks(tester, '庄问路', ring: false, dot: false, slash: false);
    _expectMarks(tester, '闲问路', ring: false, dot: false, slash: false);

    await _show(tester, const ['tie', 'tie']);
    _expectMarks(tester, '庄问路', ring: false, dot: false, slash: false);

    await _show(tester, const ['banker']);
    _expectMarks(tester, '庄问路', ring: false, dot: false, slash: false);

    // Two columns plus the hypothetical next result produce the big-eye ring.
    await _show(tester, const ['banker', 'player']);
    _expectMarks(tester, '庄问路', ring: true, dot: false, slash: false);
    _expectMarks(tester, '闲问路', ring: true, dot: false, slash: false);

    // Three columns plus the guess add the filled dot. The slash needs one more.
    await _show(tester, const ['banker', 'player', 'banker']);
    _expectMarks(tester, '庄问路', ring: true, dot: true, slash: false);
    _expectMarks(tester, '闲问路', ring: true, dot: true, slash: false);

    await _show(tester, const [
      'banker',
      'player',
      'banker',
      'player',
      'banker',
    ]);
    _expectMarks(tester, '庄问路', ring: true, dot: true, slash: true);
    _expectMarks(tester, '闲问路', ring: true, dot: true, slash: true);
    expect(_ring(tester, '庄问路'), const Color(0xFF245ED0));
    expect(_dot(tester, '庄问路'), const Color(0xFF245ED0));
    expect(_slash(tester, '庄问路'), const Color(0xFF245ED0));
    expect(_ring(tester, '闲问路'), const Color(0xFFD52F38));
    expect(_dot(tester, '闲问路'), const Color(0xFFD52F38));
    expect(_slash(tester, '闲问路'), const Color(0xFFD52F38));
  });

  testWidgets('LONGHU ask marks use dragon and tiger history', (tester) async {
    await _show(tester, const [], longhu: true);
    expect(find.text('龙问路'), findsOneWidget);
    expect(find.text('虎问路'), findsOneWidget);
    expect(find.text('庄问路'), findsNothing);
    _expectMarks(tester, '龙问路', ring: false, dot: false, slash: false);
    _expectMarks(tester, '虎问路', ring: false, dot: false, slash: false);

    await _show(tester, const [
      'dragon',
      'tiger',
      'dragon',
      'tiger',
      'dragon',
    ], longhu: true);
    _expectMarks(tester, '龙问路', ring: true, dot: true, slash: true);
    _expectMarks(tester, '虎问路', ring: true, dot: true, slash: true);
    expect(_ring(tester, '龙问路'), const Color(0xFF245ED0));
    expect(_slash(tester, '龙问路'), const Color(0xFF245ED0));
    expect(_ring(tester, '虎问路'), const Color(0xFFD52F38));
    expect(_slash(tester, '虎问路'), const Color(0xFFD52F38));
  });

  testWidgets('Baccarat Ask Road taps replace the single hypothetical result', (
    tester,
  ) async {
    const keys = [
      'banker',
      'player',
      'banker',
      'player',
      'banker',
      'player',
      'banker',
      'player',
    ];
    await _show(tester, keys);
    final actualKeysBefore = _actualMarkerKeys(tester);

    await tester.tap(find.text('庄问路'));
    await tester.pump();
    _expectGuess(tester, RoadmapType.marker, 'banker', 1);
    _expectGuess(tester, RoadmapType.big, 'banker', 1);
    expect(
      _guessMarkers(tester, RoadmapType.marker).single.color,
      RoadmapMarkerColor.red,
    );
    _expectDerivedGuess(tester, RoadmapType.bigEye);
    _expectDerivedGuess(tester, RoadmapType.small);
    _expectDerivedGuess(tester, RoadmapType.cockroach);
    _expectGuess(tester, RoadmapType.secondBig, 'banker', 1);

    await tester.tap(find.byKey(const ValueKey('ask-ring-庄问路')));
    await tester.pump();
    _expectGuess(tester, RoadmapType.marker, 'banker', 1);

    await tester.tap(find.text('闲问路'));
    await tester.pump();
    _expectGuess(tester, RoadmapType.marker, 'player', 1);
    _expectGuess(tester, RoadmapType.big, 'player', 1);
    expect(
      _guessMarkers(tester, RoadmapType.marker).single.color,
      RoadmapMarkerColor.blue,
    );
    _expectDerivedGuess(tester, RoadmapType.bigEye);
    _expectDerivedGuess(tester, RoadmapType.small);
    _expectDerivedGuess(tester, RoadmapType.cockroach);
    _expectGuess(tester, RoadmapType.secondBig, 'player', 1);
    await tester.tap(find.text('闲问路'));
    await tester.pump();
    _expectGuess(tester, RoadmapType.marker, 'player', 1);
    expect(_actualMarkerKeys(tester), actualKeysBefore);
    expect(_actualMarkerCount(tester), keys.length);
  });

  testWidgets('prediction markers appear immediately with roadmap symbols', (
    tester,
  ) async {
    const keys = [
      'banker',
      'player',
      'banker',
      'player',
      'banker',
      'player',
      'banker',
      'player',
    ];
    await _show(tester, keys);
    await tester.tap(find.text('庄问路'));
    await tester.pump();
    final markerGrid = tester.widget<RoadmapGridView>(
      find.byKey(const ValueKey('road-grid-marker')),
    );
    final guessEntry = markerGrid.grid.markers.entries.singleWhere(
      (entry) => entry.value.isGuess,
    );
    expect(guessEntry.key.col, 1);
    expect(guessEntry.key.row, 2);
    expect(guessEntry.value.shape, RoadmapMarkerShape.ring);
    expect(guessEntry.value.color, RoadmapMarkerColor.red);

    expect(
      _guessMarkers(tester, RoadmapType.big).single.shape,
      RoadmapMarkerShape.ring,
    );
    expect(
      _guessMarkers(tester, RoadmapType.bigEye).single.shape,
      RoadmapMarkerShape.ring,
    );
    expect(
      _guessMarkers(tester, RoadmapType.small).single.shape,
      RoadmapMarkerShape.solid,
    );
    expect(
      _guessMarkers(tester, RoadmapType.cockroach).single.shape,
      RoadmapMarkerShape.slash,
    );
    expect(
      _guessMarkers(tester, RoadmapType.secondBig).single.shape,
      RoadmapMarkerShape.ring,
    );
  });

  testWidgets('prediction pulse continues and restarts on replacement', (
    tester,
  ) async {
    await _show(tester, const ['banker', 'player']);
    await tester.tap(find.text('庄问路'));
    await tester.pump();
    expect(_guessPulse(tester, RoadmapType.marker), 0);

    await tester.pump(const Duration(milliseconds: 500));
    expect(_guessPulse(tester, RoadmapType.marker), closeTo(0.5, 0.01));

    await tester.tap(find.text('闲问路'));
    await tester.pump();
    _expectGuess(tester, RoadmapType.marker, 'player', 1);
    expect(_guessPulse(tester, RoadmapType.marker), 0);

    await tester.pump(const Duration(milliseconds: 500));
    expect(_guessPulse(tester, RoadmapType.marker), closeTo(0.5, 0.01));
    await tester.tap(find.text('闲问路'));
    await tester.pump();
    expect(_guessPulse(tester, RoadmapType.marker), closeTo(0.5, 0.01));
  });

  testWidgets('LONGHU Ask Road taps replace the single hypothetical result', (
    tester,
  ) async {
    await _show(tester, const [
      'dragon',
      'tiger',
      'dragon',
      'tiger',
      'dragon',
      'tiger',
      'dragon',
      'tiger',
    ], longhu: true);

    await tester.tap(find.text('龙问路'));
    await tester.pump();
    _expectGuess(tester, RoadmapType.marker, 'dragon', 1);
    _expectGuess(tester, RoadmapType.big, 'dragon', 1);
    expect(
      _guessMarkers(tester, RoadmapType.marker).single.color,
      RoadmapMarkerColor.red,
    );
    _expectDerivedGuess(tester, RoadmapType.bigEye);
    _expectDerivedGuess(tester, RoadmapType.small);
    _expectDerivedGuess(tester, RoadmapType.cockroach);
    _expectGuess(tester, RoadmapType.secondBig, 'dragon', 1);

    await tester.tap(find.text('虎问路'));
    await tester.pump();
    _expectGuess(tester, RoadmapType.marker, 'tiger', 1);
    _expectGuess(tester, RoadmapType.big, 'tiger', 1);
    expect(
      _guessMarkers(tester, RoadmapType.marker).single.color,
      RoadmapMarkerColor.blue,
    );
    _expectDerivedGuess(tester, RoadmapType.bigEye);
    _expectDerivedGuess(tester, RoadmapType.small);
    _expectDerivedGuess(tester, RoadmapType.cockroach);
    _expectGuess(tester, RoadmapType.secondBig, 'tiger', 1);
    await tester.tap(find.text('虎问路'));
    await tester.pump();
    _expectGuess(tester, RoadmapType.marker, 'tiger', 1);
  });

  testWidgets('empty round zero supports an Ask Road prediction', (
    tester,
  ) async {
    await _show(tester, const [], roundId: 0);

    await tester.tap(find.text('庄问路'));
    await tester.pump();

    _expectGuess(tester, RoadmapType.marker, 'banker', 1);
    _expectGuess(tester, RoadmapType.big, 'banker', 1);
    expect(_actualMarkerCount(tester), 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('remaining countdown is the default prediction validity', (
    tester,
  ) async {
    await _show(tester, const [], remainingSeconds: 1);

    await tester.tap(find.text('庄问路'));
    await tester.pump();
    _expectGuess(tester, RoadmapType.marker, 'banker', 1);

    await tester.pump(const Duration(seconds: 1));
    expect(_guessMarkers(tester, RoadmapType.marker), isEmpty);
  });

  testWidgets('prediction expires after 2 seconds without a countdown', (
    tester,
  ) async {
    await _show(tester, const [], roundId: 0);

    await tester.tap(find.text('庄问路'));
    await tester.pump();
    _expectGuess(tester, RoadmapType.marker, 'banker', 1);

    await tester.pump(const Duration(seconds: 1));
    _expectGuess(tester, RoadmapType.marker, 'banker', 1);

    await tester.pump(const Duration(seconds: 1));
    expect(_guessMarkers(tester, RoadmapType.marker), isEmpty);
    expect(_guessPulse(tester, RoadmapType.marker), 0);
    expect(_actualMarkerCount(tester), 0);
  });

  testWidgets('prediction expires at its configured validity', (tester) async {
    await _show(tester, const [
      'banker',
      'player',
    ], predictionValidity: const Duration(milliseconds: 100));

    await tester.tap(find.text('庄问路'));
    await tester.pump();
    _expectGuess(tester, RoadmapType.marker, 'banker', 1);

    await tester.pump(const Duration(milliseconds: 100));
    expect(_guessMarkers(tester, RoadmapType.marker), isEmpty);
    expect(_actualMarkerCount(tester), 2);
  });

  testWidgets('replacement cancels the previous expiry callback', (
    tester,
  ) async {
    await _show(tester, const [
      'banker',
      'player',
    ], predictionValidity: const Duration(milliseconds: 100));

    await tester.tap(find.text('庄问路'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('闲问路'));
    await tester.pump();

    await tester.pump(const Duration(milliseconds: 50));
    _expectGuess(tester, RoadmapType.marker, 'player', 1);
    await tester.pump(const Duration(milliseconds: 50));
    _expectGuess(tester, RoadmapType.marker, 'player', 0);
  });

  testWidgets(
    'actual results and desk or round changes clear Ask Road guesses',
    (tester) async {
      const keys = ['banker', 'player', 'banker', 'player'];
      await _show(tester, keys);
      await tester.tap(find.text('庄问路'));
      await tester.pump();
      _expectGuess(tester, RoadmapType.marker, 'banker', 1);

      await _show(tester, [...keys, 'tie']);
      expect(_guessMarkers(tester, RoadmapType.marker), isEmpty);
      expect(_actualMarkerCount(tester), keys.length + 1);

      await tester.tap(find.text('闲问路'));
      await tester.pump();
      _expectGuess(tester, RoadmapType.marker, 'player', 1);
      await _show(tester, [...keys, 'tie'], roundId: 2);
      expect(_guessMarkers(tester, RoadmapType.marker), isEmpty);

      await tester.tap(find.text('庄问路'));
      await tester.pump();
      _expectGuess(tester, RoadmapType.marker, 'banker', 1);
      await _show(tester, [...keys, 'tie'], roundId: 2, deskId: 2);
      expect(_guessMarkers(tester, RoadmapType.marker), isEmpty);

      await tester.tap(find.text('庄问路'));
      await tester.pump();
      _expectGuess(tester, RoadmapType.marker, 'banker', 1);
      await _show(
        tester,
        [...keys, 'tie'],
        roundId: 2,
        deskId: 2,
        sessionId: 2,
      );
      expect(_guessMarkers(tester, RoadmapType.marker), isEmpty);

      await tester.tap(find.text('庄问路'));
      await tester.pump();
      _expectGuess(tester, RoadmapType.marker, 'banker', 1);
      await _show(
        tester,
        [...keys, 'tie'],
        roundId: 2,
        deskId: 2,
        sessionId: 2,
        longhu: true,
      );
      expect(_guessMarkers(tester, RoadmapType.marker), isEmpty);
    },
  );
}

Future<void> _show(
  WidgetTester tester,
  List<String> keys, {
  bool longhu = false,
  int deskId = 1,
  int sessionId = 1,
  int roundId = 1,
  int remainingSeconds = 0,
  Duration? predictionValidity,
}) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: BaccaratRoadmapPanel(
          longhu: longhu,
          deskId: deskId,
          sessionId: sessionId,
          roundId: roundId,
          remainingSeconds: remainingSeconds,
          predictionValidity: predictionValidity,
          results: [
            for (var index = 0; index < keys.length; index++)
              LobbyRoundResult(
                deskId: deskId,
                roundId: index + 1,
                key: keys[index],
              ),
          ],
        ),
      ),
    ),
  );
}

List<RoadmapMarker> _guessMarkers(WidgetTester tester, RoadmapType type) {
  final grid = tester.widget<RoadmapGridView>(
    find.byKey(ValueKey('road-grid-${type.name}')),
  );
  return grid.grid.markers.values.where((marker) => marker.isGuess).toList();
}

double _guessPulse(WidgetTester tester, RoadmapType type) {
  final grid = find.byKey(ValueKey('road-grid-${type.name}'));
  final paint = tester.widget<CustomPaint>(
    find.descendant(of: grid, matching: find.byType(CustomPaint)).first,
  );
  return (paint.painter! as RoadmapGridPainter).guessPulse;
}

Future<ui.Image> _paintGuess(RoadmapMarkerShape shape) async {
  final recorder = ui.PictureRecorder();
  final grid = RoadmapGrid(
    type: RoadmapType.marker,
    rowCount: 1,
    columnCount: 1,
    markers: {
      const RoadmapPosition(col: 0, row: 0): RoadmapMarker(
        shape: shape,
        color: RoadmapMarkerColor.red,
        isGuess: true,
      ),
    },
  );
  final markerPainter = RoadmapGridPainter(
    grid: grid,
    cellWidth: 40,
    cellHeight: 40,
    visualRows: 1,
    boardColor: Colors.white,
    referenceMarkers: true,
  );
  markerPainter.paint(ui.Canvas(recorder), const Size(40, 40));
  final picture = recorder.endRecording();
  final image = await picture.toImage(40, 40);
  picture.dispose();
  return image;
}

Future<Color> _pixel(ui.Image image, int x, int y) async {
  final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  final offset = (y * image.width + x) * 4;
  return Color.fromARGB(
    data.getUint8(offset + 3),
    data.getUint8(offset),
    data.getUint8(offset + 1),
    data.getUint8(offset + 2),
  );
}

void _expectRed(Color color) {
  expect(color.r, greaterThan(0.6));
  expect(color.g, lessThan(0.4));
  expect(color.b, lessThan(0.4));
}

void _expectGuess(
  WidgetTester tester,
  RoadmapType type,
  String main,
  int count,
) {
  final guesses = _guessMarkers(tester, type);
  expect(guesses, hasLength(count));
  if (count == 0) return;
  expect(guesses.last.sourceKey, '${main}Double|$main|${main}Double');
  if (type != RoadmapType.marker) expect(guesses.last.main, main);
}

void _expectDerivedGuess(WidgetTester tester, RoadmapType type) {
  expect(
    _guessMarkers(tester, type),
    isNotEmpty,
    reason: 'Expected the synthetic marker on the ${type.name} roadmap',
  );
}

List<String?> _actualMarkerKeys(WidgetTester tester) {
  final grid = tester.widget<RoadmapGridView>(
    find.byKey(const ValueKey('road-grid-marker')),
  );
  return grid.grid.markers.values
      .where((marker) => !marker.isGuess)
      .map((marker) => marker.sourceKey)
      .toList();
}

int _actualMarkerCount(WidgetTester tester) => _actualMarkerKeys(tester).length;

void _expectMarks(
  WidgetTester tester,
  String label, {
  required bool ring,
  required bool dot,
  required bool slash,
}) {
  expect(
    find.byKey(ValueKey('ask-ring-$label')),
    ring ? findsOneWidget : findsNothing,
  );
  expect(
    find.byKey(ValueKey('ask-dot-$label')),
    dot ? findsOneWidget : findsNothing,
  );
  expect(
    find.byKey(ValueKey('ask-slash-$label')),
    slash ? findsOneWidget : findsNothing,
  );
}

Color _ring(WidgetTester tester, String label) {
  final box = tester.widget<Container>(find.byKey(ValueKey('ask-ring-$label')));
  return (box.decoration! as BoxDecoration).border!.top.color;
}

Color _dot(WidgetTester tester, String label) {
  final box = tester.widget<Container>(find.byKey(ValueKey('ask-dot-$label')));
  return (box.decoration! as BoxDecoration).color!;
}

Color _slash(WidgetTester tester, String label) {
  final box = tester.widget<DecoratedBox>(
    find.descendant(
      of: find.byKey(ValueKey('ask-slash-$label')),
      matching: find.byType(DecoratedBox),
    ),
  );
  return (box.decoration as BoxDecoration).color!;
}
