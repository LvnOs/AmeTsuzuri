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

class _RainPainter extends CustomPainter {
  _RainPainter(this.animation, this.intensity, this.reducedMotion)
    : revision = animation.paintRevision,
      super(repaint: reducedMotion ? null : animation.streakRepaint);

  final RoomRainAnimation animation;
  final RainIntensity intensity;
  final bool reducedMotion;
  final int revision;
  final Paint _brush = Paint()..strokeCap = StrokeCap.round;

  @override
  void paint(Canvas canvas, Size size) {
    final preset = intensity.preset;
    final mix = reducedMotion ? 1.0 : animation.rainMix;
    _paintStreaks(
      canvas,
      size,
      farRainStyle,
      farRainTracks,
      preset.far,
      reducedMotion
          ? rainStillFrameSeconds * preset.far.speed
          : animation.farDistance,
      animation.endingStreaks(near: false),
      mix,
    );
    _paintStreaks(
      canvas,
      size,
      nearRainStyle,
      nearRainTracks,
      preset.near,
      reducedMotion
          ? rainStillFrameSeconds * preset.near.speed
          : animation.nearDistance,
      animation.endingStreaks(near: true),
      mix,
    );
  }

  void _paintStreaks(
    Canvas canvas,
    Size size,
    RainStreakStyle style,
    List<RainStreakTrack> tracks,
    RainStreakPreset preset,
    double traveledDistance,
    List<EndingRainStreak?> ending,
    double mix,
  ) {
    final scale = size.width / rainReferenceWindowWidth;
    _brush.strokeWidth = style.width * scale;
    final age = animation.afterRainAge;

    if (mix == 0) {
      for (final line in ending) {
        if (line == null || age >= line.lifetime) continue;
        final traveled = age * line.velocity;
        final (:x, :y, :length) = line.sample;
        _draw(
          canvas,
          (x - traveled * style.slope) * scale,
          (y + traveled) * scale,
          length * scale,
          line.opacityAt(age),
          style,
        );
      }
      return;
    }

    for (var index = 0; index < preset.count; index++) {
      final track = tracks[index];
      final (:x, :y, :length) = sampleRainStreak(
        track,
        style,
        size,
        traveledDistance,
      );
      final old = mix < 1 && index < ending.length ? ending[index] : null;
      final opacity =
          preset.opacity * track.opacity * mix +
          (old?.opacityAt(age) ?? 0) * (1 - mix);
      _draw(canvas, x, y, length, opacity, style);
    }
  }

  void _draw(
    Canvas canvas,
    double x,
    double y,
    double length,
    double opacity,
    RainStreakStyle style,
  ) {
    _brush.color = style.color.withValues(alpha: opacity);
    canvas.drawLine(
      Offset(x, y),
      Offset(x - length * style.slope, y + length),
      _brush,
    );
  }

  @override
  bool shouldRepaint(covariant _RainPainter oldDelegate) =>
      oldDelegate.animation != animation ||
      oldDelegate.revision != revision ||
      oldDelegate.intensity != intensity ||
      oldDelegate.reducedMotion != reducedMotion;
}
