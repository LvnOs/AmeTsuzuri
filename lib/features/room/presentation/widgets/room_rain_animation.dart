import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

enum RainIntensity { light, normal, heavy }

typedef RainStreakPreset = ({int count, double speed, double opacity});
typedef GlassRainPreset = ({
  int count,
  double cycle,
  double dwell,
  double fall,
  double opacity,
});
typedef RoomRainPreset = ({
  RainStreakPreset far,
  RainStreakPreset near,
  GlassRainPreset glass,
});

// Parameters from room-rain-comparison.js at the P1 reference commit.
extension RoomRainIntensity on RainIntensity {
  RoomRainPreset get preset => switch (this) {
    RainIntensity.light => (
      far: (count: 8, speed: 49, opacity: 0.19),
      near: (count: 4, speed: 91, opacity: 0.31),
      glass: (count: 5, cycle: 7.8, dwell: 2.5, fall: 1.35, opacity: 0.57),
    ),
    RainIntensity.normal => (
      far: (count: 14, speed: 66, opacity: 0.25),
      near: (count: 8, speed: 120, opacity: 0.40),
      glass: (count: 9, cycle: 6.5, dwell: 2, fall: 1.15, opacity: 0.64),
    ),
    RainIntensity.heavy => (
      far: (count: 21, speed: 86, opacity: 0.32),
      near: (count: 13, speed: 151, opacity: 0.50),
      glass: (count: 15, cycle: 5.4, dwell: 1.5, fall: 0.95, opacity: 0.68),
    ),
  };
}

/// Room-local clock shared by both rain painters. Weather stays outside it.
class RoomRainAnimation extends ChangeNotifier with WidgetsBindingObserver {
  RoomRainAnimation(TickerProvider vsync, {math.Random? random})
    : _random = random ?? math.Random() {
    _ticker = vsync.createTicker(_tick);
    WidgetsBinding.instance.addObserver(this);
    final initialState = WidgetsBinding.instance.lifecycleState;
    if (initialState == null) {
      _foreground = true;
    } else {
      didChangeAppLifecycleState(initialState);
    }
  }

  final math.Random _random;
  late final Ticker _ticker;
  bool _raining = false;
  bool _visible = false;
  bool _foreground = false;
  RainIntensity? _automaticIntensity;
  RainIntensity _intensity = RainIntensity.normal;
  double _elapsedSeconds = 0;
  double _farOffset = 0;
  double _nearOffset = 0;
  Duration _lastTick = Duration.zero;

  RainIntensity get intensity => _intensity;
  double get elapsedSeconds => _elapsedSeconds;
  double get farDistance =>
      _elapsedSeconds * _intensity.preset.far.speed + _farOffset;
  double get nearDistance =>
      _elapsedSeconds * _intensity.preset.near.speed + _nearOffset;

  // Called while building the two painters. Their configuration changes are
  // handled by shouldRepaint; tick notifications only advance the clock.
  void configure({
    required bool raining,
    required bool visible,
    required bool tutorialCompleted,
    RainIntensity? intensityOverride,
  }) {
    _visible = visible;
    if (raining) {
      _automaticIntensity ??= switch (_random.nextInt(10)) {
        < 3 => RainIntensity.light,
        < 8 => RainIntensity.normal,
        _ => RainIntensity.heavy,
      };
      final next =
          intensityOverride ??
          (tutorialCompleted ? _automaticIntensity! : RainIntensity.normal);
      if (_intensity != next) {
        // Preserve streak positions when the Prototype changes the speed.
        _farOffset = farDistance - _elapsedSeconds * next.preset.far.speed;
        _nearOffset = nearDistance - _elapsedSeconds * next.preset.near.speed;
        _intensity = next;
      }
    } else if (_raining) {
      _automaticIntensity = null;
      _elapsedSeconds = 0;
      _farOffset = 0;
      _nearOffset = 0;
    }
    _raining = raining;
    _updateTicker();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground =
        state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive;
    _updateTicker();
  }

  void _updateTicker() {
    if (_raining && _visible && _foreground) {
      if (!_ticker.isActive) {
        _lastTick = Duration.zero;
        _ticker.start();
      }
    } else if (_ticker.isActive) {
      _ticker.stop();
    }
  }

  void _tick(Duration elapsed) {
    _elapsedSeconds +=
        (elapsed - _lastTick).inMicroseconds / Duration.microsecondsPerSecond;
    _lastTick = elapsed;
    notifyListeners();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    super.dispose();
  }
}

const rainReferenceWindowWidth = 258.0;
const rainStillFrameSeconds = 0.75;

Rect roomRainWindowRect(Size roomSize) {
  const image = Size(780, 1386);
  const window = Rect.fromLTRB(139, 46, 650, 608);
  // The front PNG uses BoxFit.cover and Alignment.center.
  final scale = math.max(
    roomSize.width / image.width,
    roomSize.height / image.height,
  );
  final left = (roomSize.width - image.width * scale) / 2;
  final top = (roomSize.height - image.height * scale) / 2;
  return Rect.fromLTRB(
    left + window.left * scale,
    top + window.top * scale,
    left + window.right * scale,
    top + window.bottom * scale,
  );
}

// Keep the same generator and call order as JS, rather than Dart Random.
double Function() roomRainRandom(int seed) {
  var value = seed;
  return () {
    value = value * 16807 % 2147483647;
    return value / 2147483647;
  };
}

const roomRainSeed = 912017;

class RoomRainPaintLayer extends StatelessWidget {
  const RoomRainPaintLayer({
    super.key,
    required this.window,
    required this.child,
  });

  final Rect window;
  final Widget child;

  @override
  Widget build(BuildContext context) => Positioned.fromRect(
    rect: window,
    child: IgnorePointer(
      child: ClipRect(child: RepaintBoundary(child: child)),
    ),
  );
}
