import 'dart:async';
import 'dart:ui' as ui;

import 'package:ame_tsuzuri/features/room/presentation/widgets/room_outdoor_background.dart';
import 'package:ame_tsuzuri/shared/model/season_type.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../outdoor_background_test_support.dart';

void main() {
  testWidgets('初回失敗時だけ代替色を使い、同じ季節の再選択で復旧する', (tester) async {
    final bundle = _ControlledOutdoorBundle();
    await _showBackground(tester, bundle, SeasonType.spring);
    bundle.fail(SeasonType.spring);
    await tester.pump();

    expect(find.byKey(const ValueKey<SeasonType?>(null)), findsOneWidget);
    expect(find.byType(ColoredBox), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _showBackground(tester, bundle, SeasonType.spring);
    expect(bundle.requests, [SeasonType.spring]);
    expect(_isCached(SeasonType.spring, bundle), isFalse);

    await _showBackground(tester, bundle, SeasonType.spring, selection: 1);
    expect(bundle.requests, [SeasonType.spring, SeasonType.spring]);
    // The retry failed as well. A later retry can consume a ready cached frame.
    bundle.fail(SeasonType.spring);
    await tester.pump();
    outdoorFrameStream(SeasonType.spring, bundle: bundle).complete();
    await _showBackground(tester, bundle, SeasonType.spring, selection: 2);
    expectOutdoorFrame(tester, SeasonType.spring);
    expect(find.byType(ColoredBox), findsNothing);

    await _showBackground(tester, bundle, SeasonType.autumn, selection: 3);
    bundle.fail(SeasonType.autumn);
    await tester.pump();
    expectOutdoorFrame(tester, SeasonType.spring);
    expect(
      find.byKey(const ValueKey<SeasonType?>(SeasonType.spring)),
      findsOneWidget,
    );
    expect(find.byType(ColoredBox), findsNothing);
    expect(_isCached(SeasonType.autumn, bundle), isFalse);

    outdoorFrameStream(SeasonType.autumn, bundle: bundle).complete();
    await _showBackground(tester, bundle, SeasonType.autumn, selection: 4);
    expectOutdoorFrame(tester, SeasonType.autumn);
    expect(
      find.byKey(const ValueKey<SeasonType?>(SeasonType.autumn)),
      findsOneWidget,
    );
  });

  testWidgets('離脱時に購読と表示フレームを解放し、戻ったRoomは新たに表示する', (tester) async {
    final bundle = _ControlledOutdoorBundle();
    const summer = SeasonType.summer;
    const autumn = SeasonType.autumn;
    const winter = SeasonType.winter;
    outdoorFrameStream(summer, bundle: bundle).complete();
    final winterStream = outdoorFrameStream(winter, bundle: bundle);
    await _showBackground(tester, bundle, summer);
    final displayed = tester
        .widget<RawImage>(
          find.byKey(const ValueKey('roomOutdoorBackgroundImage')),
        )
        .image!;

    await _showBackground(tester, bundle, autumn);
    await _showBackground(tester, bundle, winter);
    bundle.fail(
      autumn,
    ); // The abandoned request must not poison the next retry.
    await tester.pump();
    expect(_isCached(autumn, bundle), isFalse);
    expect(winterStream.listenerCount, 2);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(winterStream.listenerCount, 1);
    expect(displayed.debugDisposed, isTrue);
    winterStream.complete();
    await tester.pump();
    expect(tester.takeException(), isNull);

    await _showBackground(tester, bundle, autumn);
    expect(bundle.requests, [autumn, autumn]);
    expect(find.byType(ColoredBox), findsOneWidget);
    bundle.fail(autumn);
    await tester.pump();
    await _showBackground(tester, bundle, winter);
    expectOutdoorFrame(tester, winter);
  });
}

Future<void> _showBackground(
  WidgetTester tester,
  AssetBundle bundle,
  SeasonType season, {
  int selection = 0,
}) async {
  await tester.pumpWidget(
    DefaultAssetBundle(
      bundle: bundle,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: RoomOutdoorBackground(
          season: season,
          selection: selection,
          alignment: Alignment.center,
          builder: (_, background, displayedSeason) => KeyedSubtree(
            key: ValueKey<SeasonType?>(displayedSeason),
            child: background,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

bool _isCached(SeasonType season, AssetBundle bundle) => PaintingBinding
    .instance
    .imageCache
    .statusForKey(outdoorImageKey(season, bundle: bundle))
    .tracked;

class _ControlledOutdoorBundle extends CachingAssetBundle {
  final requests = <SeasonType>[];
  final _pending = <SeasonType, Completer<ui.ImmutableBuffer>>{};

  @override
  Future<ByteData> load(String key) => rootBundle.load(key);

  @override
  Future<ui.ImmutableBuffer> loadBuffer(String key) {
    final season = SeasonType.values.firstWhere(
      (season) => outdoorImageKey(season).name == key,
    );
    requests.add(season);
    final request = Completer<ui.ImmutableBuffer>();
    _pending[season] = request;
    return request.future;
  }

  void fail(SeasonType season) {
    _pending.remove(season)!.completeError(StateError('Cannot read $season'));
  }
}
