import 'dart:ui' as ui;

import 'package:ame_tsuzuri/shared/model/season_type.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

AssetBundleImageKey outdoorImageKey(SeasonType season, {AssetBundle? bundle}) {
  return AssetBundleImageKey(
    bundle: bundle ?? rootBundle,
    name: 'assets/images/room/outdoor_${season.name}.png',
    scale: 1,
  );
}

void cacheOutdoorFrames() {
  for (final season in SeasonType.values) {
    if (season != SeasonType.any) outdoorFrameStream(season).complete();
  }
}

OutdoorFrameStream outdoorFrameStream(
  SeasonType season, {
  AssetBundle? bundle,
}) {
  final stream = OutdoorFrameStream(season);
  final cache = PaintingBinding.instance.imageCache;
  final key = outdoorImageKey(season, bundle: bundle);
  cache.evict(key);
  expect(cache.putIfAbsent(key, () => stream), same(stream));
  return stream;
}

void expectOutdoorFrame(WidgetTester tester, SeasonType season) {
  final renderImage = tester.renderObject<RenderImage>(
    find.byKey(const ValueKey('roomOutdoorBackgroundImage')),
  );
  expect(renderImage.image?.width, season.index + 1);
}

class OutdoorFrameStream extends ImageStreamCompleter {
  OutdoorFrameStream(this.season);

  final SeasonType season;
  int listenerCount = 0;

  @override
  void addListener(ImageStreamListener listener) {
    listenerCount++;
    super.addListener(listener);
  }

  @override
  void removeListener(ImageStreamListener listener) {
    listenerCount--;
    super.removeListener(listener);
  }

  void complete() {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const ui.Color(0xFF738169), ui.BlendMode.src);
    final picture = recorder.endRecording();
    // Distinct widths let tests identify the frame held by the render object.
    final image = picture.toImageSync(season.index + 1, 1);
    picture.dispose();
    setImage(ImageInfo(image: image));
  }
}
