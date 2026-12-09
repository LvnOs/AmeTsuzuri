import 'package:flutter/material.dart';

import 'room_rain_animation.dart';

export 'room_rain_animation.dart' show RainIntensity;

class RainOverlay extends StatelessWidget {
  const RainOverlay({
    super.key,
    required this.window,
    required this.animation,
    required this.reducedMotion,
  });

  final Rect window;
  final RoomRainAnimation animation;
  final bool reducedMotion;

  @override
  Widget build(BuildContext context) {
    final intensity = animation.intensity;
    return RoomRainPaintLayer(
      window: window,
      child: CustomPaint(
        key: ValueKey('rain-overlay-intensity-${intensity.name}'),
        painter: _RainPainter(animation, intensity, reducedMotion),
      ),
    );
  }
}

typedef _StreakTrack = ({
  double x,
  double phase,
  double speed,
  double length,
  double opacity,
});

List<_StreakTrack> _makeTracks(int count, int seed) {
  final random = roomRainRandom(seed);
  return List.generate(
    count,
    (_) => (
      x: random(),
      phase: random(),
      speed: 0.72 + random() * 0.65,
      length: 0.65 + random() * 0.65,
      opacity: 0.55 + random() * 0.45,
    ),
    growable: false,
  );
}

typedef _StreakStyle = ({
  double length,
  double width,
  double slope,
  Color color,
});

class _RainPainter extends CustomPainter {
  _RainPainter(this.animation, this.intensity, this.reducedMotion)
    : super(repaint: reducedMotion ? null : animation);

  final RoomRainAnimation animation;
  final RainIntensity intensity;
  final bool reducedMotion;
  final Paint _brush = Paint()..strokeCap = StrokeCap.round;

  static final _farTracks = _makeTracks(
    RainIntensity.heavy.preset.far.count,
    roomRainSeed,
  );
  static final _nearTracks = _makeTracks(
    RainIntensity.heavy.preset.near.count,
    roomRainSeed + 1,
  );
  static const _far = (
    length: 7.5,
    width: 0.85,
    slope: 0.16,
    color: Color(0xffb4cbcc),
  );
  static const _near = (
    length: 14.0,
    width: 1.2,
    slope: 0.23,
    color: Color(0xffbfd4d2),
  );

  @override
  void paint(Canvas canvas, Size size) {
    final preset = intensity.preset;
    _paintStreaks(
      canvas,
      size,
      _far,
      _farTracks,
      preset.far,
      reducedMotion
          ? rainStillFrameSeconds * preset.far.speed
          : animation.farDistance,
    );
    _paintStreaks(
      canvas,
      size,
      _near,
      _nearTracks,
      preset.near,
      reducedMotion
          ? rainStillFrameSeconds * preset.near.speed
          : animation.nearDistance,
    );
  }

  void _paintStreaks(
    Canvas canvas,
    Size size,
    _StreakStyle style,
    List<_StreakTrack> tracks,
    RainStreakPreset preset,
    double traveledDistance,
  ) {
    final scale = size.width / rainReferenceWindowWidth;
    final margin = style.length * 1.4 * scale;
    final travel = size.height + 2 * margin;
    final horizontalWrap = size.width + 2 * margin;
    _brush.strokeWidth = style.width * scale;

    for (var index = 0; index < preset.count; index++) {
      final track = tracks[index];
      final distance =
          track.phase * travel + traveledDistance * track.speed * scale;
      final y = distance % travel - margin;
      final x =
          (track.x * horizontalWrap - distance * style.slope) % horizontalWrap -
          margin;
      final length = style.length * track.length * scale;
      _brush.color = style.color.withValues(
        alpha: preset.opacity * track.opacity,
      );
      canvas.drawLine(
        Offset(x, y),
        Offset(x - length * style.slope, y + length),
        _brush,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RainPainter oldDelegate) =>
      oldDelegate.animation != animation ||
      oldDelegate.intensity != intensity ||
      oldDelegate.reducedMotion != reducedMotion;
}
