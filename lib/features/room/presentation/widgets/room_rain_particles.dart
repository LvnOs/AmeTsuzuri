part of 'room_rain_animation.dart';

typedef RainStreakTrack = ({
  double x,
  double phase,
  double speed,
  double length,
  double opacity,
});

List<RainStreakTrack> _makeTracks(int count, int seed) {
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

typedef RainStreakStyle = ({
  double length,
  double width,
  double slope,
  Color color,
});

final farRainTracks = _makeTracks(
  RainIntensity.heavy.preset.far.count,
  roomRainSeed,
);
final nearRainTracks = _makeTracks(
  RainIntensity.heavy.preset.near.count,
  roomRainSeed + 1,
);
const farRainStyle = (
  length: 7.5,
  width: 0.85,
  slope: 0.16,
  color: Color(0xffb4cbcc),
);
const nearRainStyle = (
  length: 14.0,
  width: 1.2,
  slope: 0.23,
  color: Color(0xffbfd4d2),
);

typedef GlassRainTrack = ({
  double phase,
  double cycle,
  double dwell,
  double fall,
  double radius,
  double travel,
  double drift,
  List<Offset> positions,
});

List<GlassRainTrack> _makeGlassTracks() {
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

final glassRainTracks = _makeGlassTracks();

typedef RainStreakSample = ({double x, double y, double length});

RainStreakSample sampleRainStreak(
  RainStreakTrack track,
  RainStreakStyle style,
  Size size,
  double traveledDistance,
) {
  final scale = size.width / rainReferenceWindowWidth;
  final margin = style.length * 1.4 * scale;
  final travel = size.height + 2 * margin;
  final horizontalWrap = size.width + 2 * margin;
  final distance =
      track.phase * travel + traveledDistance * track.speed * scale;
  return (
    x:
        (track.x * horizontalWrap - distance * style.slope) % horizontalWrap -
        margin,
    y: distance % travel - margin,
    length: style.length * track.length * scale,
  );
}

typedef GlassRainSample = ({
  GlassRainTrack track,
  Offset position,
  double progress,
  double opacity,
  double beadWeight,
});

GlassRainSample? sampleGlassRain(
  GlassRainTrack track,
  GlassRainPreset preset,
  double elapsed,
) {
  const fadeTime = 0.95;
  final period = preset.cycle * track.cycle;
  final time = elapsed + track.phase * period;
  final age = time % period;
  final dwell = preset.dwell * track.dwell;
  final fall = preset.fall * track.fall;
  if (age >= dwell + fall + fadeTime) return null;
  final fade = math.max(0.0, (age - dwell - fall) / fadeTime);
  return (
    track: track,
    position: track.positions[(time / period).floor() % track.positions.length],
    progress: ((age - dwell) / fall).clamp(0.0, 1.0),
    opacity: preset.opacity * math.min(1.0, age / 0.32) * (1 - fade),
    beadWeight: math.max(0.0, 1 - fade * 2),
  );
}

const _referenceWindow = Size(
  rainReferenceWindowWidth,
  rainReferenceWindowWidth * 562 / 511,
);

class EndingRainStreak {
  const EndingRainStreak(
    this.sample,
    this.velocity,
    this.opacity,
    this.lifetime,
  );

  final RainStreakSample sample;
  final double velocity;
  final double opacity;
  final double lifetime;

  double opacityAt(double age) =>
      opacity * ((lifetime - age) / (lifetime * 0.55)).clamp(0.0, 1.0);
}

class ResidualGlassDrop {
  const ResidualGlassDrop({
    required this.sample,
    required this.stoppedAt,
    required this.lifetime,
    required this.hold,
    required this.endProgress,
    this.weight = 1,
  });

  final GlassRainSample sample;
  final double stoppedAt;
  final double lifetime;
  final double hold;
  final double endProgress;
  final double weight;

  double get endsAt => stoppedAt + lifetime;

  ResidualGlassDrop withWeight(double factor) => ResidualGlassDrop(
    sample: sample,
    stoppedAt: stoppedAt,
    lifetime: lifetime,
    hold: hold,
    endProgress: endProgress,
    weight: weight * factor,
  );

  GlassRainSample? at(double elapsed) {
    final age = elapsed - stoppedAt;
    if (age >= lifetime) return null;
    final flow = ((age - hold) / (lifetime * 0.35)).clamp(0.0, 1.0);
    final fade = 1 - math.max(0.0, (age / lifetime - 0.35) / 0.65);
    return (
      track: sample.track,
      position: sample.position,
      progress: sample.progress + (endProgress - sample.progress) * flow,
      opacity: sample.opacity * fade * weight,
      beadWeight: sample.beadWeight,
    );
  }
}

class _AfterRain {
  const _AfterRain({
    required this.stoppedAt,
    required this.far,
    required this.near,
    required this.drops,
  });

  final double stoppedAt;
  final List<EndingRainStreak?> far;
  final List<EndingRainStreak?> near;
  final List<ResidualGlassDrop> drops;

  bool hasStreaks(double elapsed) {
    final age = elapsed - stoppedAt;
    return far.any((line) => line != null && age < line.lifetime) ||
        near.any((line) => line != null && age < line.lifetime);
  }

  bool isVisibleAt(double elapsed) =>
      hasStreaks(elapsed) || drops.any((drop) => elapsed < drop.endsAt);
}
