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

typedef _GlassTrack = ({
  double phase,
  double cycle,
  double dwell,
  double fall,
  double radius,
  double travel,
  double drift,
  List<Offset> positions,
});

List<_GlassTrack> _makeTracks() {
  final random = roomRainRandom(roomRainSeed + 2);
  return List.generate(
    RainIntensity.heavy.preset.glass.count,
    (_) => (
      phase: random(),
      cycle: 0.90 + random() * 0.42,
      dwell: 0.70 + random() * 0.52,
      fall: 0.82 + random() * 0.36,
      radius: 1.55 + random() * 1.30,
      travel: 14 + random() * 29,
      drift: (random() - 0.5) * 3.8,
      positions: List.generate(
        8,
        (_) => Offset(0.035 + random() * 0.93, 0.025 + random() * 0.74),
        growable: false,
      ),
    ),
    growable: false,
  );
}

class _GlassPainter extends CustomPainter {
  _GlassPainter(this.animation, this.intensity, this.reducedMotion)
    : super(repaint: reducedMotion ? null : animation);

  final RoomRainAnimation animation;
  final RainIntensity intensity;
  final bool reducedMotion;
  final Paint _brush = Paint()..strokeCap = StrokeCap.round;
  final Path _highlight = Path();
  static final _tracks = _makeTracks();
  static const _fadeTime = 0.95;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / rainReferenceWindowWidth;
    final preset = intensity.preset.glass;
    final elapsed = reducedMotion
        ? rainStillFrameSeconds
        : animation.elapsedSeconds;

    for (var index = 0; index < preset.count; index++) {
      final track = _tracks[index];
      final period = preset.cycle * track.cycle;
      final time = elapsed + track.phase * period;
      final age = time % period;
      final dwell = preset.dwell * track.dwell;
      final fall = preset.fall * track.fall;
      if (age >= dwell + fall + _fadeTime) continue;

      final position =
          track.positions[(time / period).floor() % track.positions.length];
      final progress = ((age - dwell) / fall).clamp(0.0, 1.0);
      final fade = math.max(0.0, (age - dwell - fall) / _fadeTime);
      final opacity = preset.opacity * math.min(1.0, age / 0.32) * (1 - fade);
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

      final beadOpacity = opacity * math.max(0.0, 1 - fade * 2);
      if (beadOpacity == 0) continue;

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
  }

  @override
  bool shouldRepaint(covariant _GlassPainter oldDelegate) =>
      oldDelegate.animation != animation ||
      oldDelegate.intensity != intensity ||
      oldDelegate.reducedMotion != reducedMotion;
}
