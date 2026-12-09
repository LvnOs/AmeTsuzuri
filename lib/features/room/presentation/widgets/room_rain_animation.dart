import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

part 'room_rain_particles.dart';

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
  bool _rainObservedVisible = false;
  Object? _observation;
  bool _suppressLastRaindrop = false;
  _AfterRain? _afterRain;
  double? _resumedAt;
  int _paintRevision = 0;
  final _streakRepaint = ValueNotifier(0);
  bool _visible = false;
  bool _foreground = false;
  RainIntensity? _automaticIntensity;
  RainIntensity _intensity = RainIntensity.normal;
  double _elapsedSeconds = 0;
  double _farOffset = 0;
  double _nearOffset = 0;
  Duration _lastTick = Duration.zero;

  bool get hasRain => _raining || _afterRain != null;
  bool get hasAfterRain => !_raining && _afterRain != null;
  bool get suppressLastRaindrop => _suppressLastRaindrop;
  int get paintRevision => _paintRevision;
  Listenable get streakRepaint => _streakRepaint;
  double get afterRainAge =>
      _elapsedSeconds - (_afterRain?.stoppedAt ?? _elapsedSeconds);
  List<EndingRainStreak?> endingStreaks({required bool near}) =>
      (near ? _afterRain?.near : _afterRain?.far) ?? const [];
  List<ResidualGlassDrop> get residualDrops => _afterRain?.drops ?? const [];

  double get rainMix {
    if (!_raining) return 0;
    final resumedAt = _resumedAt;
    return resumedAt == null
        ? 1
        : ((_elapsedSeconds - resumedAt) / 1.4).clamp(0.0, 1.0);
  }

  RainIntensity get intensity => _intensity;
  double get elapsedSeconds => _elapsedSeconds;
  double get farDistance =>
      _elapsedSeconds * _intensity.preset.far.speed + _farOffset;
  double get nearDistance =>
      _elapsedSeconds * _intensity.preset.near.speed + _nearOffset;

  // Called while building the two painters. Their configuration changes are
  // handled by shouldRepaint; tick notifications only advance the clock.
  void configure({
    required bool? raining,
    required bool visible,
    required bool tutorialCompleted,
    RainIntensity? intensityOverride,
    Object? observation,
    bool simulateTransition = false,
    bool resetObservation = false,
    bool reducedMotion = false,
  }) {
    _visible = visible && !reducedMotion;
    final canObserve = visible && _foreground;
    if (observation != _observation || resetObservation || raining == null) {
      _observation = observation;
      _resetRain();
      _suppressLastRaindrop = false;
    }

    if (raining == true) {
      if (!_raining) {
        final canBlend =
            _afterRain != null &&
            !reducedMotion &&
            _foreground &&
            (canObserve || simulateTransition);
        if (canBlend) {
          _resumedAt = _elapsedSeconds;
        } else {
          _resetRain();
        }
        _raining = true;
        _suppressLastRaindrop = false;
        _paintRevision++;
      }
      _automaticIntensity ??= switch (_random.nextInt(10)) {
        < 3 => RainIntensity.light,
        < 8 => RainIntensity.normal,
        _ => RainIntensity.heavy,
      };
      _setIntensity(
        intensityOverride ??
            (tutorialCompleted ? _automaticIntensity! : RainIntensity.normal),
      );
      _rainObservedVisible = canObserve;
    } else if (_raining) {
      final confirmedStop =
          raining == false &&
          _foreground &&
          ((canObserve && _rainObservedVisible) || simulateTransition);
      if (confirmedStop && !reducedMotion) {
        _captureAfterRain();
        _raining = false;
        _resumedAt = null;
        if (!_afterRain!.isVisibleAt(_elapsedSeconds)) _resetRain();
      } else {
        _resetRain();
      }
      _suppressLastRaindrop = confirmedStop;
      _rainObservedVisible = false;
      _paintRevision++;
    } else if (reducedMotion && _afterRain != null) {
      _resetRain();
    }

    if (_raining && reducedMotion && _afterRain != null) {
      _afterRain = null;
      _resumedAt = null;
    }
    _updateTicker();
  }

  void _setIntensity(RainIntensity next) {
    if (_intensity == next) return;
    _farOffset = farDistance - _elapsedSeconds * next.preset.far.speed;
    _nearOffset = nearDistance - _elapsedSeconds * next.preset.near.speed;
    _intensity = next;
  }

  void _resetRain() {
    if (hasRain || _suppressLastRaindrop) _paintRevision++;
    _raining = false;
    _rainObservedVisible = false;
    _afterRain = null;
    _resumedAt = null;
    _automaticIntensity = null;
    _elapsedSeconds = 0;
    _farOffset = 0;
    _nearOffset = 0;
  }

  void _captureAfterRain() {
    final preset = _intensity.preset;
    final mix = rainMix;
    final old = _afterRain;
    final drops = <ResidualGlassDrop>[
      if (mix < 1 && old != null)
        for (final drop in old.drops)
          if (drop.endsAt > _elapsedSeconds) drop.withWeight(1 - mix),
    ];
    final random = roomRainRandom(roomRainSeed + 3);
    for (var index = 0; index < preset.glass.count && mix > 0; index++) {
      final lifetime = 20 * (0.52 + 0.48 * random());
      final shouldFlow = random() < 0.48;
      final hold = lifetime * (0.12 + 0.28 * random());
      final sample = sampleGlassRain(
        glassRainTracks[index],
        preset.glass,
        _elapsedSeconds,
      );
      if (sample == null || sample.opacity == 0) continue;
      final isFalling = sample.progress > 0 && sample.progress < 1;
      drops.add(
        ResidualGlassDrop(
          sample: sample,
          stoppedAt: _elapsedSeconds,
          lifetime: lifetime,
          hold: isFalling ? 0 : hold,
          endProgress: isFalling || shouldFlow ? 1 : sample.progress,
          weight: mix,
        ),
      );
    }
    _afterRain = _AfterRain(
      stoppedAt: _elapsedSeconds,
      far: _captureStreaks(
        farRainTracks,
        farRainStyle,
        preset.far,
        farDistance,
        old?.far,
        mix,
      ),
      near: _captureStreaks(
        nearRainTracks,
        nearRainStyle,
        preset.near,
        nearDistance,
        old?.near,
        mix,
      ),
      drops: drops,
    );
  }

  List<EndingRainStreak?> _captureStreaks(
    List<RainStreakTrack> tracks,
    RainStreakStyle style,
    RainStreakPreset preset,
    double distance,
    List<EndingRainStreak?>? old,
    double mix,
  ) => List.generate(preset.count, (index) {
    final track = tracks[index];
    final sample = sampleRainStreak(track, style, _referenceWindow, distance);
    final (:x, :y, :length) = sample;
    final padding = style.width / 2;
    if (y + length <= -padding ||
        y >= _referenceWindow.height + padding ||
        x <= -padding ||
        x - length * style.slope >= _referenceWindow.width + padding) {
      return null;
    }
    final velocity = preset.speed * track.speed;
    final lifetime = math.min(
      3.0,
      math.min(
        (_referenceWindow.height + padding - y) / velocity,
        (x + padding) / (velocity * style.slope),
      ),
    );
    final previous = old == null || index >= old.length ? null : old[index];
    final opacity =
        preset.opacity * track.opacity * mix +
        (previous?.opacityAt(afterRainAge) ?? 0) * (1 - mix);
    return opacity > 0
        ? EndingRainStreak(sample, velocity, opacity, lifetime)
        : null;
  }, growable: false);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground =
        state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive;
    if (!_foreground) _rainObservedVisible = false;
    _updateTicker();
  }

  void _updateTicker() {
    if (hasRain && _visible && _foreground) {
      if (!_ticker.isActive) {
        _lastTick = Duration.zero;
        _ticker.start();
      }
    } else if (_ticker.isActive) {
      _ticker.stop();
    }
  }

  void _tick(Duration elapsed) {
    final paintStreaks =
        _raining || (_afterRain?.hasStreaks(_elapsedSeconds) ?? false);
    _elapsedSeconds +=
        (elapsed - _lastTick).inMicroseconds / Duration.microsecondsPerSecond;
    _lastTick = elapsed;
    if (_resumedAt != null && rainMix == 1) {
      _resumedAt = null;
      _afterRain = null;
    } else if (!_raining &&
        !(_afterRain?.isVisibleAt(_elapsedSeconds) ?? false)) {
      _resetRain();
      _updateTicker();
    }
    if (paintStreaks) _streakRepaint.value++;
    notifyListeners();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    _streakRepaint.dispose();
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
