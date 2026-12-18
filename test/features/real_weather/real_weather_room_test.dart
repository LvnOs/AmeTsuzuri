import 'dart:async';
import 'dart:convert';

import 'package:ame_tsuzuri/app/ame_tsuzuri_app.dart';
import 'package:ame_tsuzuri/features/ambient_sound/provider/ambient_sound_provider.dart';
import 'package:ame_tsuzuri/features/bookshelf/presentation/bookshelf_page.dart';
import 'package:ame_tsuzuri/features/furniture/provider/catalog_provider.dart';
import 'package:ame_tsuzuri/features/furniture/provider/placed_furniture_provider.dart';
import 'package:ame_tsuzuri/features/letters/presentation/letter_page.dart';
import 'package:ame_tsuzuri/features/letters/provider/read_letter_provider.dart';
import 'package:ame_tsuzuri/features/letters/provider/shizuku_provider.dart';
import 'package:ame_tsuzuri/features/real_weather/presentation/real_weather_panel.dart';
import 'package:ame_tsuzuri/features/real_weather/provider/real_weather_provider.dart';
import 'package:ame_tsuzuri/features/real_weather/repository/weather_location_repository.dart';
import 'package:ame_tsuzuri/features/real_weather/service/real_weather_service.dart';
import 'package:ame_tsuzuri/features/room/presentation/prototype_controls.dart';
import 'package:ame_tsuzuri/features/room/presentation/widgets/last_raindrop.dart';
import 'package:ame_tsuzuri/features/room/presentation/widgets/rain_overlay.dart';
import 'package:ame_tsuzuri/features/room/presentation/widgets/soft_sunlight.dart';
import 'package:ame_tsuzuri/shared/model/weather_type.dart';
import 'package:ame_tsuzuri/shared/provider/app_data_provider.dart';
import 'package:ame_tsuzuri/shared/repository/app_date_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _until(WidgetTester tester, bool Function() ready) async {
  for (var i = 0; i < 70 && !ready(); i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(ready(), isTrue);
}

void main() {
  testWidgets('有効な雨の成功結果から晴れに変わったときだけP1を開始する', (tester) async {
    var now = DateTime(2026, 8, 7, 9);
    const rain = (
      status: 200,
      body: '{"current":{"weather_code":61,"rain":1,"showers":0}}',
    );
    const sunny = (
      status: 200,
      body: '{"current":{"weather_code":0,"rain":0,"showers":0}}',
    );
    var reply = sunny;
    SharedPreferences.setMockInitialValues({
      'readLetterState': jsonEncode({
        'version': 3,
        'receivedLetters': {'tutorial_001': '2026-08-07'},
        'deliveredLetters': {'2026-08-07': 'tutorial_001'},
        'hasOpenedTutorialBottle': true,
        'tutorialCompleted': true,
      }),
    });
    await tester.pumpWidget(
      AmeTsuzuriApp(
        now: () => now,
        realWeatherService: RealWeatherService(
          locate: () async => (latitude: 35.0, longitude: 139.0),
          request: (_) async => reply,
        ),
      ),
    );
    await _until(
      tester,
      () => find.byType(PrototypeControls).evaluate().isNotEmpty,
    );
    final context = tester.element(find.byType(PrototypeControls));
    final weather = context.read<RealWeatherProvider>();
    final audio = context.read<AmbientSoundProvider>();
    await _until(tester, () => weather.isLoaded);
    final overlay = find.byType(RainOverlay);

    await weather.enableOrRetry();
    await tester.pump();
    expect(overlay, findsNothing);
    expect(find.byType(SoftSunlight), findsOneWidget);

    reply = rain;
    await weather.refresh(force: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));
    final animation = tester.widget<RainOverlay>(overlay).animation;
    final prefs = await SharedPreferences.getInstance();
    final readBefore = prefs.getString('readLetterState');

    reply = (status: 503, body: '');
    await weather.refresh(force: true);
    await tester.pump();
    expect(weather.failure, isNotNull);
    expect(animation.hasAfterRain, isFalse);
    expect(tester.widget<RainOverlay>(overlay).animation, same(animation));
    expect(audio.effectiveWeather, WeatherType.rain);

    reply = sunny;
    await weather.refresh(force: true);
    await tester.pump();
    expect(animation.hasAfterRain, isTrue);
    expect(find.byType(LastRaindrop), findsNothing);
    expect(find.byType(SoftSunlight), findsOneWidget);
    expect(audio.effectiveWeather, WeatherType.sunny);
    await tester.pump(const Duration(seconds: 1));
    final age = animation.afterRainAge;
    await weather.refresh();
    await tester.pump();
    expect(animation.afterRainAge, age);
    expect(prefs.getString('readLetterState'), readBefore);

    reply = rain;
    await weather.refresh(force: true);
    await tester.pump();
    expect(animation.rainMix, lessThan(1));
    await tester.pump(const Duration(seconds: 2));
    expect(animation.rainMix, 1);

    now = now.add(const Duration(minutes: 31));
    await tester.pump(const Duration(minutes: 31));
    expect(weather.current, isNull);
    expect(overlay, findsNothing);
    reply = sunny;
    await weather.refresh();
    await tester.pump();
    expect(animation.hasAfterRain, isFalse);
    expect(overlay, findsNothing);

    reply = rain;
    await weather.refresh(force: true);
    await tester.pump();
    expect(overlay, findsOneWidget);
    weather.disable();
    await tester.pump();
    expect(animation.hasAfterRain, isFalse);
    expect(overlay, findsNothing);
    expect(audio.effectiveWeather, isNull);
  });

  testWidgets('取得成功時刻と更新状態をキャッシュの有効期間だけ表示する', (tester) async {
    SharedPreferences.setMockInitialValues({});
    var now = DateTime(2026, 12, 1, 7, 30);
    final date = AppDateProvider(AppDateRepository(), now: () => now);
    await date.load();
    var requests = 0;
    var response = Completer<WeatherResponse>();
    final weather = RealWeatherProvider(
      date,
      WeatherLocationRepository(),
      RealWeatherService(
        locate: () async => (latitude: 35.0, longitude: 139.0),
        request: (_) {
          requests++;
          return response.future;
        },
      ),
      now: () => now,
    );
    addTearDown(weather.dispose);
    addTearDown(date.dispose);
    await weather.load();
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: weather,
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: RealWeatherPanel()),
          ),
        ),
      ),
    );
    expect(find.textContaining('座標を Open-Meteo'), findsOneWidget);
    expect(find.textContaining('取得成功：'), findsNothing);
    final first = weather.enableOrRetry();
    await tester.pump();
    expect(find.text('現在地の天気を確認中…'), findsOneWidget);
    response.complete((
      status: 200,
      body: '{"current":{"weather_code":0,"rain":0,"showers":0}}',
    ));
    await first;
    await tester.pump();
    const firstTime = '取得成功：12/1 07:30（端末時刻）';
    expect(find.text(firstTime), findsOneWidget);
    expect(find.text('取得した天気：雨ではありません'), findsOneWidget);
    now = now.add(const Duration(minutes: 5));
    await weather.refresh();
    await tester.pump();
    expect(requests, 1);
    expect(find.text(firstTime), findsOneWidget);

    response = Completer<WeatherResponse>();
    final failed = weather.enableOrRetry();
    await tester.pump();
    expect(find.text('天気を更新中…'), findsOneWidget);
    expect(find.text(firstTime), findsOneWidget);
    expect(find.text('取得した天気：雨ではありません'), findsOneWidget);
    response.complete((status: 503, body: ''));
    await failed;
    await tester.pump();
    expect(find.text(firstTime), findsOneWidget);
    expect(find.text('天気を更新できませんでした。前回取得した情報を表示しています。'), findsOneWidget);
    expect(find.text('天気を確認できませんでした'), findsNothing);

    now = now.add(const Duration(minutes: 1));
    response = Completer<WeatherResponse>();
    final recovered = weather.enableOrRetry();
    response.complete((
      status: 200,
      body: '{"current":{"weather_code":61,"rain":1,"showers":0}}',
    ));
    await recovered;
    await tester.pump();
    expect(find.text('取得した天気：雨'), findsOneWidget);
    expect(find.text('取得成功：12/1 07:36（端末時刻）'), findsOneWidget);
    expect(find.textContaining('更新できませんでした'), findsNothing);

    now = now.add(const Duration(minutes: 31));
    await tester.pump(const Duration(minutes: 31));
    expect(find.textContaining('取得成功：'), findsNothing);
    expect(find.text('現在利用できる天気情報がありません'), findsOneWidget);
    expect(find.text('再試行'), findsOneWidget);
    response = Completer<WeatherResponse>();
    final unavailable = weather.enableOrRetry();
    response.complete((status: 503, body: ''));
    await unavailable;
    await tester.pump();
    expect(find.text('天気を更新できませんでした。'), findsOneWidget);
    expect(find.textContaining('前回取得した情報'), findsNothing);
    expect(find.textContaining('取得した天気：'), findsNothing);
    weather.disable();
    await tester.pump();
    expect(find.textContaining('取得成功：'), findsNothing);
    expect(find.textContaining('更新できませんでした'), findsNothing);
    expect(find.text('現在地の天気を使う'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('first visit delivers the tutorial without requesting location', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    var calls = 0;
    await tester.pumpWidget(
      AmeTsuzuriApp(
        realWeatherService: RealWeatherService(
          locate: () async {
            calls++;
            throw LocationFailure.denied;
          },
        ),
      ),
    );
    final context = tester.element(find.byType(PrototypeControls));
    final read = context.read<ReadLetterProvider>();
    final date = context.read<AppDateProvider>();
    await _until(tester, () => read.hasDeliveredLetterOn(date.today));
    expect(read.deliveredLetterIdOn(date.today), 'tutorial_001');
    expect(find.byType(RealWeatherPanel), findsNothing);
    expect(calls, 0);
    await tester.pump();
    expect(
      tester
          .widget<PrototypeControls>(find.byType(PrototypeControls))
          .showWeather,
      isFalse,
    );
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    await _until(
      tester,
      () => tester
          .widget<PrototypeControls>(find.byType(PrototypeControls))
          .showWeather,
    );
    await tester.tap(find.byKey(const ValueKey('roomSettings')));
    await _until(tester, () => find.text('現在地の天気を使う').evaluate().isNotEmpty);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(RealWeatherPanel), findsOneWidget);
    expect(calls, 0);
    await tester.ensureVisible(find.text('現在地の天気を使う'));
    await tester.tap(find.text('現在地の天気を使う'));
    await _until(tester, () => find.text('再試行').evaluate().isNotEmpty);
    expect(calls, 1);
    await tester.ensureVisible(find.text('再試行'));
    await tester.tap(find.text('再試行'));
    await _until(tester, () => calls == 2);
    await _until(tester, () => find.text('再試行').evaluate().isNotEmpty);
    await tester.ensureVisible(find.text('天気の利用をやめる'));
    await tester.tap(find.text('天気の利用をやめる'));
    await _until(tester, () => find.text('現在地の天気を使う').evaluate().isNotEmpty);
    expect(calls, 2);
    await tester.pumpWidget(const SizedBox());
  });

  // Exercise the production repositories and a fresh App tree, not just fake
  // provider snapshots. Old saves intentionally omit the bottle flag.
  for (final scenario in [
    (version: 1, bottle: false, bought: false, placed: false, completed: false),
    (version: 2, bottle: false, bought: true, placed: false, completed: false),
    (version: 3, bottle: false, bought: true, placed: true, completed: false),
    (version: 3, bottle: true, bought: false, placed: false, completed: false),
    (version: 3, bottle: true, bought: true, placed: true, completed: true),
  ]) {
    testWidgets('旧保存・完了後の再起動で状態を保つ: $scenario', (tester) async {
      final day = DateTime(2026, 8, 7);
      final purchased = scenario.bought ? ['wooden_mug'] : <String>[];
      final placed = scenario.placed
          ? {'living_room_desk_surface_left': 'wooden_mug'}
          : <String, String>{};
      final balance = scenario.bought ? 0 : 30;
      final shizuku = jsonEncode({
        'version': 1,
        'currentShizuku': balance,
        'rewardedLetterIds': ['tutorial_001'],
      });
      SharedPreferences.setMockInitialValues({
        'readLetterState': jsonEncode({
          'version': scenario.version,
          'receivedLetters': {'tutorial_001': '2026-08-07'},
          if (scenario.version != 1)
            'deliveredLetters': {'2026-08-07': 'tutorial_001'},
          if (scenario.bottle) 'hasOpenedTutorialBottle': true,
          if (scenario.completed) 'tutorialCompleted': true,
        }),
        'shizukuState': shizuku,
        'purchasedFurnitureIds': purchased,
        'placedFurnitureIds': jsonEncode(placed),
        'weatherLocationSetting': 'retryRequired',
      });
      var locationCalls = 0;
      Future<BuildContext> start() async {
        await tester.pumpWidget(
          AmeTsuzuriApp(
            now: () => day,
            realWeatherService: RealWeatherService(
              locate: () async {
                locationCalls++;
                throw LocationFailure.denied;
              },
            ),
          ),
        );
        final context = tester.element(find.byType(PrototypeControls));
        await _until(
          tester,
          () =>
              context.read<ReadLetterProvider>().isLoaded &&
              context.read<ShizukuProvider>().isLoaded &&
              context.read<CatalogProvider>().isLoaded &&
              context.read<PlacedFurnitureProvider>().isLoaded &&
              context.read<RealWeatherProvider>().isLoaded,
        );
        await tester.pump();
        return context;
      }

      void verify(BuildContext context, {required bool completed}) {
        final reads = context.read<ReadLetterProvider>();
        final drops = context.read<ShizukuProvider>();
        expect(reads.receivedLetters, {'tutorial_001': day});
        expect(reads.deliveredLetters, {'2026-08-07': 'tutorial_001'});
        expect(reads.hasOpenedTutorialBottle, scenario.bottle);
        expect(reads.tutorialCompleted, completed);
        expect(drops.currentShizuku, balance);
        expect(drops.rewardedLetterIds, {'tutorial_001'});
        expect(drops.bottleRecordCount, 1);
        expect(
          context.read<CatalogProvider>().purchasedFurnitureIds,
          purchased.toSet(),
        );
        expect(
          context.read<PlacedFurnitureProvider>().placedFurnitureIds,
          placed,
        );
        expect(context.read<RealWeatherProvider>().isEnabled, isTrue);
        expect(locationCalls, 0);
      }

      var context = await start();
      verify(context, completed: scenario.completed);
      final eligible = scenario.bottle || scenario.bought || scenario.placed;
      expect(
        find.byKey(const ValueKey('tutorialBottleGlow')),
        !scenario.completed && !eligible ? findsOneWidget : findsNothing,
      );
      expect(
        find.byKey(const ValueKey('tutorialBookshelfGlow')),
        !scenario.completed && eligible ? findsOneWidget : findsNothing,
      );
      expect(
        find.byKey(const ValueKey('tutorialBottleToBookshelfMovingLight')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('tutorialLetterToBottleMovingLight')),
        findsNothing,
      );
      if (eligible && !scenario.completed) {
        await tester.tap(find.byKey(const ValueKey('bookshelfTapArea')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(find.text('本棚を開く'));
        await _until(
          tester,
          () => context.read<ReadLetterProvider>().tutorialCompleted,
        );
        await _until(
          tester,
          () => find.byType(BookshelfPage).evaluate().isNotEmpty,
        );
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(BookshelfPage), findsOneWidget);
      }
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      await prefs.reload();
      context = await start();
      verify(context, completed: eligible || scenario.completed);
      expect(
        find.byKey(const ValueKey('tutorialBottleGlow')),
        eligible ? findsNothing : findsOneWidget,
      );
      expect(find.byKey(const ValueKey('tutorialBookshelfGlow')), findsNothing);
      expect(
        find.byKey(const ValueKey('tutorialBottleToBookshelfMovingLight')),
        findsNothing,
      );
      expect(prefs.getString('shizukuState'), shizuku);
      expect(prefs.getStringList('purchasedFurnitureIds'), purchased);
      expect(prefs.getString('placedFurnitureIds'), jsonEncode(placed));
      expect(prefs.getString('weatherLocationSetting'), 'retryRequired');
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('報酬保存済み・既読未保存で再起動しても初回報酬は重複しない', (tester) async {
    final day = DateTime(2026, 8, 7);
    SharedPreferences.setMockInitialValues({
      'readLetterState': jsonEncode({
        'version': 3,
        'receivedLetters': <String, String>{},
        'deliveredLetters': {'2026-08-07': 'tutorial_001'},
      }),
      'shizukuState': jsonEncode({
        'version': 1,
        'currentShizuku': 30,
        'rewardedLetterIds': ['tutorial_001'],
      }),
    });
    await tester.runAsync(() async {
      for (final asset in [
        'assets/data/letters.yaml',
        'assets/letters/tutorial_001.md',
      ]) {
        rootBundle.evict(asset);
        await rootBundle.loadString(asset);
      }
    });
    await tester.pumpWidget(AmeTsuzuriApp(now: () => day));
    final context = tester.element(find.byType(PrototypeControls));
    final reads = context.read<ReadLetterProvider>();
    final drops = context.read<ShizukuProvider>();
    await _until(tester, () => reads.isLoaded && drops.isLoaded);
    expect(reads.readLetterIds, isEmpty);
    expect(drops.currentShizuku, 30);
    await tester.tap(find.byKey(const ValueKey('letterTapArea')));
    await tester.pump();
    await tester.runAsync(() async {});
    await _until(tester, () => reads.readLetterIds.contains('tutorial_001'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(LetterPage), findsOneWidget);
    expect(drops.currentShizuku, 30);
    expect(drops.rewardedLetterIds, {'tutorial_001'});
    expect(drops.bottleRecordCount, 1);
    final prefs = await SharedPreferences.getInstance();
    expect(jsonDecode(prefs.getString('shizukuState')!)['currentShizuku'], 30);
    await tester.pumpWidget(const SizedBox());
  });

  for (final size in const [
    Size(320, 640),
    Size(320, 700),
    Size(375, 640),
    Size(390, 700),
    Size(430, 700),
    Size(320, 360),
    Size(1280, 800),
  ]) {
    testWidgets('設定を開閉してもRoomの配置を保つ $size', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 16);
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      SharedPreferences.setMockInitialValues({
        'readLetterState': jsonEncode({
          'version': 3,
          'receivedLetters': {'tutorial_001': null},
          'deliveredLetters': <String, String>{},
          'hasOpenedTutorialBottle': true,
          'tutorialCompleted': true,
        }),
      });
      await tester.pumpWidget(
        AmeTsuzuriApp(
          realWeatherService: RealWeatherService(
            locate: () async => (latitude: 35.0, longitude: 139.0),
            request: (_) async => (
              status: 200,
              body: '{"current":{"weather_code":0,"rain":0,"showers":0}}',
            ),
          ),
        ),
      );
      final controls = find.byType(PrototypeControls);
      await _until(
        tester,
        () => tester.widget<PrototypeControls>(controls).showWeather,
      );
      final audio = tester.element(controls).read<AmbientSoundProvider>();
      final sound = find.byKey(const ValueKey('ambientSoundButton'));
      final settings = find.byKey(const ValueKey('roomSettings'));
      final scene = find.byKey(const ValueKey('roomScene'));
      final rect = tester.getRect(scene);
      expect(rect.width / rect.height, closeTo(390 / 700, 0.0001));
      expect(settings.hitTestable(), findsOneWidget);
      expect(sound.hitTestable(), findsOneWidget);
      expect(tester.getRect(settings).overlaps(tester.getRect(sound)), isFalse);
      final post = find.byKey(const ValueKey('postTapArea'));
      expect(post.hitTestable(), findsOneWidget);
      await tester.tap(settings);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.getRect(scene), rect);
      expect(post.hitTestable(), findsNothing);
      final entry = find.text('Prototypeモードに切り替える');
      await tester.ensureVisible(entry);
      expect(entry.hitTestable(), findsOneWidget);
      if (size.height >= 700) {
        await tester.tapAt(const Offset(8, 30));
      } else {
        await tester.binding.handlePopRoute();
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.getRect(scene), rect);
      expect(post.hitTestable(), findsOneWidget);
      expect(audio.uiState, AmbientSoundUiState.off);
      final credit = find.text('天気データ：Open-Meteo');
      expect(credit, findsNothing);
      final weather = tester.element(controls).read<RealWeatherProvider>();
      unawaited(weather.enableOrRetry());
      await _until(tester, () => credit.evaluate().isNotEmpty);
      expect(credit.hitTestable(), findsOneWidget);
      expect(tester.getRect(scene), rect);
      final link = find.ancestor(
        of: credit,
        matching: find.byWidgetPredicate(
          (widget) => widget is Semantics && widget.properties.link == true,
        ),
      );
      expect(
        tester.widget<Semantics>(link).properties.linkUrl,
        Uri.parse('https://open-meteo.com/'),
      );
      final creditRect = tester.getRect(
        find.ancestor(of: credit, matching: find.byType(InkWell)).first,
      );
      for (final control in [
        sound,
        settings,
        find.byKey(const ValueKey('rearrangeModeButton')),
      ]) {
        expect(creditRect.overlaps(tester.getRect(control)), isFalse);
      }
      final scroll = find.byKey(const ValueKey('roomScroll'));
      final visibleRoom = scroll.evaluate().isEmpty
          ? rect
          : tester.getRect(scroll);
      for (final target in [
        post,
        find.byKey(const ValueKey('bookshelfTapArea')),
        find.byKey(const ValueKey('bottleTapArea')),
      ]) {
        final visibleTarget = tester.getRect(target).intersect(visibleRoom);
        if (!visibleTarget.isEmpty) {
          expect(creditRect.overlaps(visibleTarget), isFalse);
        }
      }
      expect(creditRect.center.dx, lessThan(size.width / 2));
      expect(
        creditRect.top,
        greaterThan(visibleRoom.top + visibleRoom.height * .7),
      );
      final date = tester.element(controls).read<AppDateProvider>();
      await date.setPrototypeMode(true);
      await tester.pump();
      expect(credit, findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    '320 px room: weather transitions preserve controls and stop on opt-out',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({
        'readLetterState': jsonEncode({
          'version': 3,
          'receivedLetters': {'tutorial_001': null},
          'deliveredLetters': <String, String>{},
          'hasOpenedTutorialBottle': true,
          'tutorialCompleted': true,
        }),
      });
      var calls = 0;
      final response = Completer<WeatherResponse>();
      const rain = (
        status: 200,
        body: '{"current":{"weather_code":97,"rain":1,"showers":0}}',
      );
      var responseCount = 0;
      await tester.pumpWidget(
        AmeTsuzuriApp(
          now: () => DateTime(2026, 8, 7),
          realWeatherService: RealWeatherService(
            locate: () async {
              calls++;
              if (calls >= 5) throw LocationFailure.denied;
              return (latitude: 35.0, longitude: 139.0);
            },
            request: (_) async => switch (responseCount++) {
              0 => response.future,
              1 => (
                status: 200,
                body: '{"current":{"weather_code":97,"rain":0,"showers":0}}',
              ),
              _ => rain,
            },
          ),
        ),
      );
      final context = tester.element(find.byType(PrototypeControls));
      final read = context.read<ReadLetterProvider>();
      final date = context.read<AppDateProvider>();
      final audio = context.read<AmbientSoundProvider>();
      final settings = find.byKey(const ValueKey('roomSettings'));
      await _until(
        tester,
        () => tester
            .widget<PrototypeControls>(find.byType(PrototypeControls))
            .showWeather,
      );
      expect(calls, 0);
      await tester.tap(settings);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(calls, 0);
      expect(find.text('Open-Meteo'), findsOneWidget);
      expect(find.text('CC BY 4.0'), findsOneWidget);
      expect(find.textContaining('座標を Open-Meteo'), findsOneWidget);
      final start = find.text('現在地の天気を使う');
      await tester.ensureVisible(start);
      await tester.tap(start);
      await tester.pump();
      expect(find.textContaining('現在地の天気を確認中'), findsOneWidget);
      expect(calls, 1);

      expect(find.byType(RainOverlay), findsNothing);
      expect(find.byType(SoftSunlight), findsNothing);
      expect(audio.effectiveWeather, isNull);
      expect(read.hasDeliveredLetterOn(date.today), isFalse);

      response.complete((
        status: 200,
        body: '{"current":{"weather_code":0,"rain":0,"showers":0}}',
      ));
      await _until(tester, () => audio.effectiveWeather == WeatherType.sunny);
      expect(find.byType(SoftSunlight), findsOneWidget);
      expect(find.byType(RainOverlay), findsNothing);
      expect(find.byType(LastRaindrop), findsNothing);
      expect(read.hasDeliveredLetterOn(date.today), isFalse);

      final weather = context.read<RealWeatherProvider>();
      await weather.refresh(force: true);
      await tester.pump();
      expect(find.textContaining('前回取得した情報'), findsOneWidget);
      expect(read.hasDeliveredLetterOn(date.today), isFalse);

      // Keep the asset future independent of the previous test's fake clock.
      rootBundle.evict('assets/data/letters.yaml');
      await tester.runAsync(
        () => rootBundle.loadString('assets/data/letters.yaml'),
      );
      final refresh = find.text('再試行');
      await tester.ensureVisible(refresh);
      await tester.pump();
      await tester.tap(refresh);
      await _until(tester, () => audio.effectiveWeather == WeatherType.rain);
      // Let the platform AssetBundle complete the scheduled summary read.
      await tester.runAsync(() async {});
      await _until(tester, () => read.hasDeliveredLetterOn(date.today));
      final letter = read.deliveredLetterIdOn(date.today);
      expect(letter, isNot('tutorial_001'));
      expect(find.byType(RainOverlay), findsOneWidget);
      expect(find.byType(SoftSunlight), findsNothing);
      expect(audio.effectiveWeather, WeatherType.rain);
      expect(audio.uiState, AmbientSoundUiState.off);
      await tester.pump(const Duration(seconds: 5));

      await weather.refresh(force: true);
      await tester.pump();
      expect(read.deliveredLetters, {'2026-08-07': letter});
      await weather.refresh(force: true);
      await tester.pump();
      expect(read.deliveredLetters, {'2026-08-07': letter});
      expect(find.text('取得した天気：雨'), findsOneWidget);
      expect(find.text('天気データ：Open-Meteo'), findsOneWidget);
      expect(find.text('ブラウザで位置情報が許可されていません'), findsOneWidget);
      expect(find.text('再試行'), findsOneWidget);
      expect(find.byType(PrototypeControls), findsOneWidget);
      expect(
        find.byKey(const ValueKey('bookshelfTapArea')).hitTestable(),
        findsNothing,
      );
      final stop = find.text('天気の利用をやめる');
      await tester.ensureVisible(stop);
      await tester.pump();
      await tester.tap(stop);
      await tester.pump();
      expect(start, findsOneWidget);
      expect(find.text('天気データ：Open-Meteo'), findsNothing);
      expect(find.byType(RainOverlay), findsNothing);
      expect(find.byType(SoftSunlight), findsNothing);
      expect(audio.effectiveWeather, isNull);
      expect(read.deliveredLetters, {'2026-08-07': letter});
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(start);
      await tester.tap(start);
      await tester.pump();
      expect(find.text('現在利用できる天気情報がありません'), findsOneWidget);
      expect(find.text('ブラウザで位置情報が許可されていません'), findsOneWidget);
      await tester.ensureVisible(find.byType(CloseButton));
      await tester.tap(find.byType(CloseButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await date.setPrototypeMode(true);
      await tester.pump();
      expect(find.byType(RealWeatherPanel), findsNothing);
      expect(calls, 6);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
