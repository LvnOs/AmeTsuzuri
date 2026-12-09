import 'dart:math' as math;

import 'package:ame_tsuzuri/features/room/presentation/widgets/rain_overlay.dart';
import 'package:ame_tsuzuri/features/room/presentation/widgets/room_rain_animation.dart';
import 'package:ame_tsuzuri/features/room/presentation/widgets/window_glass_rain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('HTMLと同じ3段階の本数・速度・ガラス粒上限を使用する', (tester) async {
    final clock = _createClock();
    const expected = [
      (8, 4, 49.0, 91.0, 5),
      (14, 8, 66.0, 120.0, 9),
      (21, 13, 86.0, 151.0, 15),
    ];
    for (final (index, intensity) in RainIntensity.values.indexed) {
      clock.configure(
        raining: true,
        visible: true,
        tutorialCompleted: false,
        intensityOverride: intensity,
      );
      await _pumpRain(tester, clock);
      final (far, near, farSpeed, nearSpeed, glass) = expected[index];
      final preset = intensity.preset;
      expect(clock.intensity, intensity);
      expect(preset.far.speed, farSpeed);
      expect(preset.near.speed, nearSpeed);
      expect(preset.glass.count, glass);
      final lines = _record(tester, RainOverlay).lines;
      expect(lines, hasLength(far + near));
      expect(
        lines.take(far).map((line) => line.color.toARGB32() & 0xffffff),
        everyElement(0xb4cbcc),
      );
      expect(
        lines.skip(far).map((line) => line.color.toARGB32() & 0xffffff),
        everyElement(0xbfd4d2),
      );
    }
    _stop(clock);
  });

  testWidgets('雨量の抽選範囲とチュートリアル・明示指定の優先順を維持する', (tester) async {
    await tester.pumpWidget(const SizedBox());
    for (final draw in [0, 2, 3, 7, 8, 9]) {
      final random = _FixedRandom(draw);
      final clock = RoomRainAnimation(const TestVSync(), random: random);
      try {
        clock.configure(
          raining: true,
          visible: false,
          tutorialCompleted: false,
        );
        expect(clock.intensity, RainIntensity.normal);
        clock.configure(
          raining: true,
          visible: false,
          tutorialCompleted: false,
          intensityOverride: RainIntensity.heavy,
        );
        expect(clock.intensity, RainIntensity.heavy);
        clock.configure(raining: true, visible: false, tutorialCompleted: true);
        expect(
          clock.intensity,
          draw < 3
              ? RainIntensity.light
              : draw < 8
              ? RainIntensity.normal
              : RainIntensity.heavy,
        );
        expect(random.calls, 1);
      } finally {
        clock.dispose();
      }
    }
  });

  testWidgets('窓の矩形にクリップし、代表時点の描画がHTMLの座標と揃う', (tester) async {
    final clock = _createClock();
    clock.configure(raining: true, visible: false, tutorialCompleted: false);
    await _pumpRain(tester, clock, reducedMotion: true);
    final stack = find.byKey(const ValueKey('rain-test-room'));
    final relative = _painter(RainOverlay);
    final origin = tester.getTopLeft(stack);
    final rect = tester.getRect(relative).shift(-origin);
    expect(rect.left, closeTo(68.2323, 0.001));
    expect(rect.top, closeTo(23.2323, 0.001));
    expect(rect.width, closeTo(258.0808, 0.001));
    expect(rect.height, closeTo(283.8384, 0.001));
    expect(tester.getRect(_painter(WindowGlassRain)), tester.getRect(relative));
    for (final layer in [RainOverlay, WindowGlassRain]) {
      final descendants = find.byType(layer);
      expect(
        find.descendant(of: descendants, matching: find.byType(ClipRect)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: descendants,
          matching: find.byType(RepaintBoundary),
        ),
        findsOneWidget,
      );
    }

    // Fixed-frame values from the JS reference at 0.75 s and Room 390 × 700.
    final lines = _record(tester, RainOverlay).lines;
    _expectOffset(lines.first.start, const Offset(262.6125, 267.1515));
    _expectOffset(lines[14].start, const Offset(233.2249, 28.7605));
    expect(lines.first.width, closeTo(0.85027, 0.001));
    expect(lines[14].width, closeTo(1.20038, 0.001));
    expect(lines.first.color.a, closeTo(0.25 * 0.89990, 0.001));
    expect(lines[14].color.a, closeTo(0.40 * 0.68965, 0.001));
    final glass = _record(tester, WindowGlassRain);
    _expectOffset(glass.centers.first, const Offset(133.8938, 55.3798));
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('共有時計で雨脚とガラスが動き、リサイズと雨量切替で雨脚の位相を保つ', (tester) async {
    final clock = _createClock();
    clock.configure(raining: true, visible: true, tutorialCompleted: false);
    await _pumpRain(tester, clock);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));
    final start = _record(tester, RainOverlay).lines.first.start;
    final glass = _record(tester, WindowGlassRain).centers.first;
    _expectOffset(start, const Offset(262.6125, 267.1515));
    _expectOffset(glass, const Offset(133.8938, 55.3798));

    await _pumpRain(tester, clock, width: 312, height: 560);
    _expectOffset(_record(tester, RainOverlay).lines.first.start, start * 0.8);
    _expectOffset(_record(tester, WindowGlassRain).centers.first, glass * 0.8);
    clock.configure(
      raining: true,
      visible: true,
      tutorialCompleted: true,
      intensityOverride: RainIntensity.heavy,
    );
    await _pumpRain(tester, clock, width: 312, height: 560);
    _expectOffset(_record(tester, RainOverlay).lines.first.start, start * 0.8);

    await tester.pump(const Duration(milliseconds: 100));
    expect(
      _record(tester, RainOverlay).lines.first.start.dy,
      greaterThan(start.dy * 0.8),
    );
    _stop(clock);
  });

  testWidgets('ガラスは滞留、加速する流下、水筋、粒の消失を描く', (tester) async {
    final clock = _createClock();
    clock.configure(raining: true, visible: true, tutorialCompleted: false);
    await _pumpRain(tester, clock);
    await tester.pump();
    final attached = _record(tester, WindowGlassRain).centers.first;
    await tester.pump(const Duration(milliseconds: 500));
    _expectOffset(_record(tester, WindowGlassRain).centers.first, attached);
    await tester.pump(const Duration(milliseconds: 250));
    final early = _record(tester, WindowGlassRain).centers.first;
    await tester.pump(const Duration(milliseconds: 250));
    final moving = _record(tester, WindowGlassRain);
    expect(
      moving.centers.first.dy - early.dy,
      greaterThan(early.dy - attached.dy),
    );
    expect(moving.lines, isNotEmpty);
    await tester.pump(const Duration(milliseconds: 1500));
    expect(
      _record(tester, WindowGlassRain).centers,
      isNot(contains(moving.centers.first)),
    );
    _stop(clock);
  });

  testWidgets('P1の開始と再開の瞬間にガラス粒の位置を維持する', (tester) async {
    final clock = _createClock();
    clock.configure(raining: true, visible: true, tutorialCompleted: false);
    await _pumpRain(tester, clock);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));
    final wet = _record(tester, WindowGlassRain).centers;
    clock.configure(raining: false, visible: true, tutorialCompleted: false);
    await _pumpRain(tester, clock);
    expect(_record(tester, WindowGlassRain).centers, wet);

    await tester.pump(const Duration(seconds: 3));
    expect(_record(tester, RainOverlay).lines, isEmpty);
    final clearing = _record(tester, WindowGlassRain).centers;
    expect(clearing, isNotEmpty);
    clock.configure(raining: true, visible: true, tutorialCompleted: false);
    await _pumpRain(tester, clock);
    expect(_record(tester, WindowGlassRain).centers, clearing);
    _stop(clock);
  });

  testWidgets('両方の描画面がタップを透過する', (tester) async {
    final clock = _createClock();
    var taps = 0;
    await _pumpRain(tester, clock, onTap: () => taps++);
    await tester.tapAt(tester.getCenter(_painter(WindowGlassRain)));
    expect(taps, 1);
  });

  testWidgets('覆われたRoomとバックグラウンドで時計を止め、復帰しても時間が飛ばない', (tester) async {
    final clock = RoomRainAnimation(const TestVSync());
    void configure({bool visible = true, bool raining = true}) =>
        clock.configure(
          raining: raining,
          visible: visible,
          tutorialCompleted: false,
        );
    configure();
    await _pumpRain(tester, clock);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final before = clock.elapsedSeconds;
    configure(visible: false);
    await tester.pump(const Duration(seconds: 5));
    expect(clock.elapsedSeconds, before);
    expect(tester.binding.transientCallbackCount, 0);

    configure();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(clock.elapsedSeconds, closeTo(before + 0.1, 0.00001));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    final hidden = clock.elapsedSeconds;
    await tester.pump(const Duration(seconds: 5));
    expect(clock.elapsedSeconds, hidden);
    expect(tester.binding.transientCallbackCount, 0);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(clock.elapsedSeconds, closeTo(hidden + 0.1, 0.00001));

    configure(raining: false);
    await tester.pump(const Duration(seconds: 1));
    expect(clock.elapsedSeconds, 0);
    expect(tester.binding.transientCallbackCount, 0);
    configure();
    await tester.pump();
    clock.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
  });
}

void _stop(RoomRainAnimation clock) =>
    clock.configure(raining: false, visible: false, tutorialCompleted: false);

RoomRainAnimation _createClock() {
  final clock = RoomRainAnimation(const TestVSync());
  addTearDown(clock.dispose);
  return clock;
}

Future<void> _pumpRain(
  WidgetTester tester,
  RoomRainAnimation clock, {
  double width = 390,
  double height = 700,
  bool reducedMotion = false,
  VoidCallback? onTap,
}) => tester.pumpWidget(
  MaterialApp(
    home: Center(
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          key: const ValueKey('rain-test-room'),
          fit: StackFit.expand,
          children: [
            GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap),
            RainOverlay(
              window: roomRainWindowRect(Size(width, height)),
              animation: clock,
              reducedMotion: reducedMotion,
            ),
            WindowGlassRain(
              window: roomRainWindowRect(Size(width, height)),
              animation: clock,
              reducedMotion: reducedMotion,
            ),
          ],
        ),
      ),
    ),
  ),
);

Finder _painter(Type layer) =>
    find.descendant(of: find.byType(layer), matching: find.byType(CustomPaint));

_RecordingCanvas _record(WidgetTester tester, Type layer) {
  final finder = _painter(layer);
  final canvas = _RecordingCanvas();
  tester
      .widget<CustomPaint>(finder)
      .painter!
      .paint(canvas, tester.getSize(finder));
  return canvas;
}

void _expectOffset(Offset actual, Offset expected) {
  expect(actual.dx, closeTo(expected.dx, 0.001));
  expect(actual.dy, closeTo(expected.dy, 0.001));
}

class _FixedRandom implements math.Random {
  _FixedRandom(this.value);
  final int value;
  int calls = 0;

  @override
  int nextInt(int max) {
    expect(max, 10);
    calls++;
    return value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecordingCanvas implements Canvas {
  final lines = <({Offset start, Color color, double width})>[];
  final centers = <Offset>[];

  @override
  void drawLine(Offset p1, Offset p2, Paint paint) {
    lines.add((start: p1, color: paint.color, width: paint.strokeWidth));
  }

  @override
  void translate(double dx, double dy) => centers.add(Offset(dx, dy));

  @override
  void drawOval(Rect rect, Paint paint) {}

  @override
  void drawPath(Path path, Paint paint) {}

  @override
  void save() {}

  @override
  void restore() {}

  @override
  void rotate(double radians) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
