import 'package:ame_tsuzuri/features/room/presentation/widgets/room_rain_animation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final intensity in RainIntensity.values) {
    testWidgets('${intensity.name}の粒だけを引き継ぎ、3秒と20秒以内に終了する', (tester) async {
      final rain = RoomRainAnimation(const TestVSync());
      try {
        _observe(rain, true, intensity: intensity);
        await _advance(tester, 750);
        _observe(rain, false);
        expect(rain.hasAfterRain, isTrue);
        expect(rain.intensity, intensity);
        final drops = [...rain.residualDrops];
        final lines = [
          ...rain.endingStreaks(near: false),
          ...rain.endingStreaks(near: true),
        ].nonNulls.toList();
        expect(drops, isNotEmpty);
        expect(drops.length, lessThanOrEqualTo(intensity.preset.glass.count));
        expect(
          drops.map((drop) => drop.stoppedAt),
          everyElement(rain.elapsedSeconds),
        );
        expect(
          drops.map((drop) => drop.lifetime).toSet().length,
          greaterThan(1),
        );
        expect(
          drops.map((drop) => drop.lifetime),
          everyElement(lessThanOrEqualTo(20)),
        );
        expect(lines, isNotEmpty);
        expect(
          lines.map((line) => line.lifetime),
          everyElement(lessThanOrEqualTo(3)),
        );
        expect(
          lines.map((line) => line.lifetime).toSet().length,
          greaterThan(1),
        );
        expect(lines.first.opacityAt(3), 0);

        // 同じ晴れの通知でスナップショットを作り直さない。
        await _advance(tester, 3000);
        _observe(rain, false);
        expect(rain.residualDrops, orderedEquals(drops));
        var streakRepaints = 0;
        rain.streakRepaint.addListener(() => streakRepaints++);
        await _advance(tester, 500);
        expect(streakRepaints, 0);
        expect(rain.hasAfterRain, isTrue);
        await _advance(tester, 16500);
        expect(rain.hasRain, isFalse);
        expect(rain.residualDrops, isEmpty);
        expect(tester.binding.transientCallbackCount, 0);
        expect(rain.suppressLastRaindrop, isTrue);
      } finally {
        rain.dispose();
      }
    });
  }

  testWidgets('再開直後も粒を保持し、再停止でも古い寿命を延ばさない', (tester) async {
    final rain = RoomRainAnimation(const TestVSync());
    try {
      _observe(rain, true, intensity: RainIntensity.heavy);
      await _advance(tester, 750);
      _observe(rain, false);
      await _advance(tester, 1000);
      final old = [...rain.residualDrops];
      _observe(rain, true);
      expect(rain.hasAfterRain, isFalse);
      expect(rain.intensity, RainIntensity.heavy);
      expect(rain.rainMix, 0);
      expect(rain.residualDrops, orderedEquals(old));
      await _advance(tester, 700);
      expect(rain.rainMix, closeTo(0.5, 0.001));
      _observe(rain, false);
      expect(rain.hasAfterRain, isTrue);
      final carried = rain.residualDrops.take(old.length).toList();
      expect(
        carried.map((drop) => drop.endsAt),
        orderedEquals(old.map((drop) => drop.endsAt)),
      );
      expect(carried.first.weight, closeTo(0.5, 0.001));

      _observe(rain, true);
      await _advance(tester, 1401);
      expect(rain.rainMix, 1);
      expect(rain.residualDrops, isEmpty);
    } finally {
      rain.dispose();
    }
  });

  testWidgets('初回・未確定・観測文脈の切替で雨上がりを作らない', (tester) async {
    final rain = RoomRainAnimation(const TestVSync());
    try {
      _observe(rain, false);
      expect(rain.hasRain, isFalse);
      _observe(rain, true);
      await _advance(tester, 750);
      _observe(rain, null);
      _observe(rain, false);
      expect(rain.hasRain, isFalse);
      expect(rain.suppressLastRaindrop, isFalse);

      _observe(rain, true);
      _observe(rain, false, observation: 'tomorrow');
      expect(rain.hasRain, isFalse);
      _observe(rain, true);
      _observe(rain, false, resetObservation: true);
      expect(rain.hasRain, isFalse);
      expect(tester.binding.transientCallbackCount, 0);
    } finally {
      rain.dispose();
    }
  });

  testWidgets('非表示で時間を凍結し、非表示中に変わった天気からさかのぼって生成しない', (tester) async {
    final rain = RoomRainAnimation(const TestVSync());
    try {
      _observe(rain, true);
      await _advance(tester, 750);
      _observe(rain, false);
      await _advance(tester, 500);
      final phase = rain.afterRainAge;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await _advance(tester, 22000);
      expect(rain.afterRainAge, phase);
      expect(tester.binding.transientCallbackCount, 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await _advance(tester, 500);
      expect(rain.afterRainAge, closeTo(phase + 0.5, 0.001));

      _observe(rain, true);
      await _advance(tester, 1600);
      _observe(rain, true, visible: false);
      _observe(rain, false, visible: false);
      _observe(rain, false);
      expect(rain.hasRain, isFalse);

      _observe(rain, true);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      _observe(rain, false);
      expect(rain.hasRain, isFalse);
    } finally {
      rain.dispose();
    }
  });

  testWidgets('Prototypeのメニューが覆っている間は明示切替だけを受け付ける', (tester) async {
    final rain = RoomRainAnimation(const TestVSync());
    try {
      _observe(rain, true);
      await _advance(tester, 750);
      _observe(rain, true, visible: false);
      _observe(rain, false, visible: false, simulate: true);
      await _advance(tester, 500);
      expect(rain.hasAfterRain, isTrue);
      expect(rain.afterRainAge, 0);
      _observe(rain, false);
      await _advance(tester, 500);
      expect(rain.afterRainAge, closeTo(0.5, 0.001));
    } finally {
      rain.dispose();
    }
  });

  testWidgets('動きを減らす場合は停止時に残留粒を作らず、旧演出も重ねない', (tester) async {
    final rain = RoomRainAnimation(const TestVSync());
    try {
      _observe(rain, true, reduce: true);
      expect(rain.hasRain, isTrue);
      expect(tester.binding.transientCallbackCount, 0);
      _observe(rain, false, reduce: true);
      expect(rain.hasRain, isFalse);
      expect(rain.suppressLastRaindrop, isTrue);
      expect(tester.binding.transientCallbackCount, 0);
    } finally {
      rain.dispose();
    }
  });
}

Future<void> _advance(WidgetTester tester, int milliseconds) async {
  await tester.pump();
  await tester.pump(Duration(milliseconds: milliseconds));
}

void _observe(
  RoomRainAnimation rain,
  bool? raining, {
  Object observation = 'today',
  bool resetObservation = false,
  bool visible = true,
  bool simulate = false,
  bool reduce = false,
  RainIntensity? intensity,
}) => rain.configure(
  raining: raining,
  visible: visible,
  tutorialCompleted: true,
  observation: observation,
  resetObservation: resetObservation,
  simulateTransition: simulate,
  reducedMotion: reduce,
  intensityOverride: intensity ?? rain.intensity,
);
