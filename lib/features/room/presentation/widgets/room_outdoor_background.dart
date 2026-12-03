import 'package:flutter/widgets.dart';

import '../../../../shared/model/season_type.dart';

typedef _BackgroundSource = ({
  SeasonType season,
  ImageConfiguration configuration,
});

/// Provides a matching image and season for the Room's separate Stack layers.
class RoomOutdoorBackground extends StatefulWidget {
  const RoomOutdoorBackground({
    super.key,
    required this.season,
    required this.selection,
    required this.alignment,
    required this.builder,
  });

  final SeasonType season;
  final int selection;
  final Alignment alignment;
  final Widget Function(BuildContext, Widget background, SeasonType?) builder;

  @override
  State<RoomOutdoorBackground> createState() => _RoomOutdoorBackgroundState();
}

class _RoomOutdoorBackgroundState extends State<RoomOutdoorBackground> {
  _BackgroundSource? _requested;
  ({_BackgroundSource source, ImageInfo frame})? _displayed;
  VoidCallback? _stopListening;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _requestBackground();
  }

  @override
  void didUpdateWidget(RoomOutdoorBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.season != oldWidget.season ||
        widget.selection != oldWidget.selection) {
      _requestBackground(retryFailed: widget.selection != oldWidget.selection);
    }
  }

  void _requestBackground({bool retryFailed = false}) {
    final source = (
      season: widget.season == SeasonType.any
          ? SeasonType.summer
          : widget.season,
      configuration: createLocalImageConfiguration(context),
    );
    if (source == _requested && (!retryFailed || _stopListening != null)) {
      return;
    }
    _requested = source;
    _stopListening?.call();
    if (source == _displayed?.source) return;

    final provider = _OutdoorAssetImage(
      'assets/images/room/outdoor_${source.season.name}.png',
    );
    final stream = provider.resolve(source.configuration);
    late final ImageStreamListener listener;

    void stopListening() {
      _stopListening = null;
      stream.removeListener(listener);
    }

    listener = ImageStreamListener(
      (frame, synchronousCall) {
        if (_stopListening != stopListening) {
          frame.dispose();
          return;
        }
        stopListening();

        void showFrame() {
          _displayed?.frame.dispose();
          _displayed = (source: source, frame: frame);
        }

        if (synchronousCall) {
          showFrame();
        } else {
          setState(showFrame);
        }
      },
      onError: (_, _) {
        if (_stopListening == stopListening) stopListening();
      },
      reportErrors: false,
    );
    // A cache hit can deliver the first frame inside addListener.
    _stopListening = stopListening;
    stream.addListener(listener);
  }

  @override
  void dispose() {
    _stopListening?.call();
    _displayed?.frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final displayed = _displayed;
    return widget.builder(
      context,
      displayed == null
          ? const ColoredBox(color: Color(0xFF545C50))
          : RawImage(
              key: const ValueKey('roomOutdoorBackgroundImage'),
              image: displayed.frame.image,
              scale: displayed.frame.scale,
              fit: BoxFit.cover,
              alignment: widget.alignment,
              filterQuality: FilterQuality.medium,
            ),
      displayed?.source.season,
    );
  }
}

class _OutdoorAssetImage extends AssetImage {
  const _OutdoorAssetImage(super.assetName);

  @override
  ImageStreamCompleter loadImage(
    AssetBundleImageKey key,
    ImageDecoderCallback decode,
  ) {
    final completer = super.loadImage(key, decode);
    // Decode failures can leave a pending cache entry after the Room has moved on.
    completer.addEphemeralErrorListener((_, _) {
      PaintingBinding.instance.imageCache.evict(key);
    });
    return completer;
  }
}
