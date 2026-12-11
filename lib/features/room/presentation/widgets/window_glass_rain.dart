import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'room_rain_animation.dart';

class WindowGlassRain extends StatelessWidget {
  const WindowGlassRain({
    super.key,
    required this.window,
    required this.animation,
    required this.reducedMotion,
  });

  final Rect window;
  final RoomRainAnimation animation;
  final bool reducedMotion;

  @override
  Widget build(BuildContext context) => RoomRainPaintLayer(
    window: window,
    child: CustomPaint(
      painter: _GlassPainter(animation, animation.intensity, reducedMotion),
    ),
  );
}

class _GlassPainter extends CustomPainter {
  _GlassPainter(this.animation, this.intensity, this.reducedMotion)
    : revision = animation.paintRevision,
      super(repaint: reducedMotion ? null : animation);

  final RoomRainAnimation animation;
  final RainIntensity intensity;
  final bool reducedMotion;
  final Paint _brush = Paint()..strokeCap = StrokeCap.round;
  final Path _highlight = Path();
  final int revision;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / rainReferenceWindowWidth;
    final preset = intensity.preset.glass;
    final elapsed = reducedMotion
        ? rainStillFrameSeconds
        : animation.elapsedSeconds;

    final mix = reducedMotion ? 1.0 : animation.rainMix;
    if (mix > 0) {
      for (var index = 0; index < preset.count; index++) {
        final sample = sampleGlassRain(glassRainTracks[index], preset, elapsed);
        if (sample != null) _paintDrop(canvas, size, scale, sample, mix);
      }
    }
    if (mix < 1) {
      for (final residual in animation.residualDrops) {
        final sample = residual.at(elapsed);
        if (sample != null) _paintDrop(canvas, size, scale, sample, 1 - mix);
      }
    }
  }

  void _paintDrop(
    Canvas canvas,
    Size size,
    double scale,
    GlassRainSample sample,
    double weight,
  ) {
    final (:track, :position, :progress, :beadWeight, opacity: baseOpacity) =
        sample;
    final opacity = baseOpacity * weight;
    final distance = track.travel * scale * progress * progress;
    final radius = track.radius * scale;
    final startX = size.width * position.dx;
    final x = startX + track.drift * scale * progress * progress;
    final y = size.height * position.dy + distance;

    if (distance > radius) {
      final trailLength = math.min(distance, scale * 11);
      final trailX = x - (x - startX) * trailLength / distance;
      _brush
        ..strokeWidth = 0.9 * scale
        ..color = const Color(0xffabc8c2).withValues(
          alpha: opacity * 0.34 * math.min(1.0, distance / (8 * scale)),
        );
      canvas.drawLine(Offset(trailX, y - trailLength), Offset(x, y), _brush);
    }

    final beadOpacity = opacity * beadWeight;
    if (beadOpacity == 0) return;

    final stretch = 1.10 + 0.62 * progress;
    _brush
      ..style = PaintingStyle.fill
      ..color = const Color(0xff315555).withValues(alpha: beadOpacity * 0.83);
    canvas.save();
    canvas.translate(x, y);
    canvas.rotate(-0.12);
    canvas.drawOval(
      Rect.fromLTRB(-radius, -radius * stretch, radius, radius * stretch),
      _brush,
    );
    canvas.restore();

    _brush
      ..style = PaintingStyle.stroke
      ..strokeWidth = radius * 0.48
      ..color = const Color(0xffc6d8cb).withValues(alpha: beadOpacity * 0.76);
    _highlight
      ..reset()
      ..moveTo(x - radius * 0.50, y - radius * 0.30)
      ..quadraticBezierTo(
        x - radius * 0.54,
        y - radius * 0.87,
        x,
        y - radius * 0.91,
      );
    canvas.drawPath(_highlight, _brush);
  }

  @override
  bool shouldRepaint(covariant _GlassPainter oldDelegate) =>
      oldDelegate.animation != animation ||
      oldDelegate.revision != revision ||
      oldDelegate.intensity != intensity ||
      oldDelegate.reducedMotion != reducedMotion;
}
