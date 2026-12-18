import 'dart:async';

import 'package:ame_tsuzuri/features/ambient_sound/provider/ambient_sound_provider.dart';
import 'package:ame_tsuzuri/features/ambient_sound/repository/ambient_sound_repository.dart';
import 'package:ame_tsuzuri/features/ambient_sound/service/ambient_audio_platform.dart';
import 'package:ame_tsuzuri/features/ambient_sound/service/ambient_audio_service.dart';
import 'package:ame_tsuzuri/features/bookshelf/presentation/bookshelf_page.dart';
import 'package:ame_tsuzuri/features/furniture/model/furniture.dart';
import 'package:ame_tsuzuri/features/furniture/presentation/catalog_page.dart';
import 'package:ame_tsuzuri/features/furniture/provider/catalog_provider.dart';
import 'package:ame_tsuzuri/features/furniture/provider/placed_furniture_provider.dart';
import 'package:ame_tsuzuri/features/furniture/repository/furniture_repository.dart';
import 'package:ame_tsuzuri/features/furniture/repository/placed_furniture_repository.dart';
import 'package:ame_tsuzuri/features/furniture/repository/purchased_furniture_repository.dart';
import 'package:ame_tsuzuri/features/letters/model/letter.dart';
import 'package:ame_tsuzuri/features/letters/model/read_letter_state.dart';
import 'package:ame_tsuzuri/features/letters/model/shizuku_state.dart';
import 'package:ame_tsuzuri/features/letters/presentation/letter_page.dart';
import 'package:ame_tsuzuri/features/letters/provider/read_letter_provider.dart';
import 'package:ame_tsuzuri/features/letters/provider/shizuku_provider.dart';
import 'package:ame_tsuzuri/features/letters/repository/letter_repository.dart';
import 'package:ame_tsuzuri/features/letters/repository/read_letter_repository.dart';
import 'package:ame_tsuzuri/features/letters/repository/shizuku_repository.dart';
import 'package:ame_tsuzuri/features/real_weather/provider/real_weather_provider.dart';
import 'package:ame_tsuzuri/features/real_weather/repository/weather_location_repository.dart';
import 'package:ame_tsuzuri/features/real_weather/service/real_weather_service.dart';
import 'package:ame_tsuzuri/features/room/presentation/prototype_controls.dart';
import 'package:ame_tsuzuri/features/room/presentation/room_page.dart';
import 'package:ame_tsuzuri/features/room/presentation/widgets/autumn_leaf_effect.dart';
import 'package:ame_tsuzuri/features/room/presentation/widgets/rain_overlay.dart';
import 'package:ame_tsuzuri/features/room/presentation/widgets/room_furniture_picker_sheet.dart';
import 'package:ame_tsuzuri/features/room/presentation/widgets/spring_petal_drift_effect.dart';
import 'package:ame_tsuzuri/features/room/presentation/widgets/winter_frost_effect.dart';
import 'package:ame_tsuzuri/features/room/presentation/widgets/winter_ice_grain_effect.dart';
import 'package:ame_tsuzuri/shared/model/season_type.dart';
import 'package:ame_tsuzuri/shared/model/weather_type.dart';
import 'package:ame_tsuzuri/shared/provider/app_data_provider.dart';
import 'package:ame_tsuzuri/shared/provider/weather_provider.dart';
import 'package:ame_tsuzuri/shared/repository/app_date_repository.dart';
import 'package:ame_tsuzuri/shared/repository/weather_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'outdoor_background_test_support.dart';

void main() {
  group('通常モードの実天気配達', () {
    final date = DateTime(2026, 8, 7);
    final readTutorial = ReadLetterState(
      receivedLetters: {'tutorial_001': null},
    );
    const rain = (
      status: 200,
      body: '{"current":{"weather_code":61,"rain":1,"showers":0}}',
    );
    const sunny = (
      status: 200,
      body: '{"current":{"weather_code":0,"rain":0,"showers":0}}',
    );
    RealWeatherService weatherService(WeatherResponse Function() response) =>
        RealWeatherService(
          locate: () async => (latitude: 35.0, longitude: 139.0),
          request: (_) async => response(),
        );

    testWidgets('未確定は保留し、雨の候補なしは同じ雨で再探索しない', (tester) async {
      var response = rain;
      final room = await _pumpRoom(
        tester,
        now: () => date,
        appDateRepository: _FakeAppDateRepository(null, prototypeMode: false),
        realWeatherService: weatherService(() => response),
        initialReadState: readTutorial,
        letters: [_letter('sunny', weather: WeatherType.sunny)],
      );
      final weather = room.realWeatherProvider!;
      expect(room.letterRepository.summariesCallCount, 0);

      await weather.enableOrRetry();
      await tester.pump();
      await tester.pump();
      expect(room.letterRepository.summariesCallCount, 1);
      expect(room.readLetterRepository.saveCallCount, 0);

      await weather.refresh(force: true);
      await tester.pump();
      expect(room.letterRepository.summariesCallCount, 1);

      response = sunny;
      await weather.refresh(force: true);
      await tester.pump();
      expect(room.letterRepository.summariesCallCount, 1);
      response = rain;
      await weather.refresh(force: true);
      await tester.pump();
      expect(room.letterRepository.summariesCallCount, 2);
      expect(room.readLetterRepository.saveCallCount, 0);
    });

    testWidgets('summary待機中に晴れると配達せず、次の雨で配達する', (tester) async {
      var response = rain;
      final room = await _pumpRoom(
        tester,
        now: () => date,
        appDateRepository: _FakeAppDateRepository(null, prototypeMode: false),
        realWeatherService: weatherService(() => response),
        initialReadState: readTutorial,
        blockNextLetterSummariesLoad: true,
      );
      final weather = room.realWeatherProvider!;
      await weather.enableOrRetry();
      await tester.pump();
      expect(room.letterRepository.summariesCallCount, 1);

      response = sunny;
      await weather.refresh(force: true);
      room.letterRepository.completeSummariesLoad();
      await tester.pump();
      expect(room.readLetterRepository.saveCallCount, 0);

      response = rain;
      await weather.refresh(force: true);
      await tester.pump();
      await tester.pump();
      expect(room.readLetterProvider.deliveredLetterIdOn(date), 'letterA');
      expect(room.readLetterRepository.saveCallCount, 1);
    });

    testWidgets('保存キュー待機中に実天気をOFFにすると旧候補を保存しない', (tester) async {
      final room = await _pumpRoom(
        tester,
        now: () => date,
        appDateRepository: _FakeAppDateRepository(null, prototypeMode: false),
        realWeatherService: weatherService(() => rain),
        initialReadState: readTutorial,
      );
      final gate = Completer<void>();
      room.readLetterRepository.nextSaveGate = gate.future;
      final reading = room.readLetterProvider.markAsRead(
        'old',
        receivedDate: date,
      );
      final weather = room.realWeatherProvider!;
      await weather.enableOrRetry();
      await tester.pump();
      expect(room.letterRepository.summariesCallCount, 1);
      expect(room.readLetterRepository.saveCallCount, 1);

      weather.disable();
      gate.complete();
      expect(await reading, isTrue);
      await tester.pump();
      expect(room.readLetterProvider.deliveredLetters, isEmpty);
      expect(room.readLetterRepository.saveCallCount, 1);
    });

    testWidgets('保存開始後に晴れても元の配達を確定し、翌日は演出を引き継がない', (tester) async {
      var now = date;
      var response = rain;
      final gate = Completer<void>();
      final room = await _pumpRoom(
        tester,
        now: () => now,
        appDateRepository: _FakeAppDateRepository(null, prototypeMode: false),
        realWeatherService: weatherService(() => response),
        initialReadState: readTutorial,
        nextReadSaveGate: gate.future,
      );
      final weather = room.realWeatherProvider!;
      await weather.enableOrRetry();
      await tester.pump();
      expect(room.readLetterRepository.saveCallCount, 1);

      response = sunny;
      await weather.refresh(force: true);
      gate.complete();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(room.readLetterProvider.deliveredLetterIdOn(date), 'letterA');
      expect(find.byKey(const ValueKey('postArrivalGlow')), findsOneWidget);

      now = date.add(const Duration(days: 1));
      room.dateProvider.refreshLocalDate();
      await tester.pump();
      expect(find.byKey(const ValueKey('postArrivalGlow')), findsNothing);
      expect(room.readLetterProvider.deliveredLetters, {
        '2026-08-07': 'letterA',
      });
    });

    for (final phase in ['unread', 'read', 'bottle', 'purchased', 'placed']) {
      testWidgets('チュートリアル途中でも天気設定を利用できる: $phase', (tester) async {
        var calls = 0;
        final room = await _pumpRoom(
          tester,
          now: () => date,
          appDateRepository: _FakeAppDateRepository(null, prototypeMode: false),
          realWeatherService: RealWeatherService(
            locate: () async {
              calls++;
              throw LocationFailure.denied;
            },
          ),
          initialReadState: ReadLetterState(
            receivedLetters: phase == 'unread' ? {} : {'tutorial_001': date},
            deliveredLetters: const {'2026-08-07': 'tutorial_001'},
            hasOpenedTutorialBottle: phase == 'bottle',
          ),
          initialPurchasedFurnitureIds:
              phase == 'purchased' || phase == 'placed' ? {'wooden_mug'} : {},
          initialPlacedFurnitureIds: phase == 'placed'
              ? {_deskSurfaceLeftSlotId: 'wooden_mug'}
              : {},
        );
        expect(room.readLetterProvider.tutorialCompleted, isFalse);
        expect(find.byKey(const ValueKey('rearrangeModeButton')), findsNothing);
        expect(
          tester
              .widget<PrototypeControls>(find.byType(PrototypeControls))
              .showWeather,
          isTrue,
        );
        await tester.tap(find.byKey(const ValueKey('roomSettings')));
        await _pumpRouteTransition(tester);
        expect(find.text('現在地の天気を使う'), findsOneWidget);
        expect(calls, 0);
        await tester.binding.handlePopRoute();
        await _pumpRouteTransition(tester);
      });
    }

    testWidgets('家具Provider未ロードでも通常モードの天気設定を利用できる', (tester) async {
      final room = await _pumpRoom(
        tester,
        now: () => date,
        loadCatalogProvider: false,
        loadPlacedFurnitureProvider: false,
        appDateRepository: _FakeAppDateRepository(null, prototypeMode: false),
        realWeatherService: weatherService(() => rain),
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': date},
          deliveredLetters: const {'2026-08-07': 'tutorial_001'},
        ),
      );
      expect(room.catalogProvider.isLoaded, isFalse);
      expect(room.placedFurnitureProvider.isLoaded, isFalse);
      expect(
        tester
            .widget<PrototypeControls>(find.byType(PrototypeControls))
            .showWeather,
        isTrue,
      );
      await tester.tap(find.byKey(const ValueKey('roomSettings')));
      await _pumpRouteTransition(tester);
      expect(find.text('現在地の天気を使う'), findsOneWidget);
      expect(room.realWeatherProvider!.isEnabled, isFalse);
    });

    testWidgets('初回目録復帰後の移動光中に実天気の手紙が届いたら到着を優先する', (tester) async {
      final tomorrow = date.add(const Duration(days: 1));
      final weatherResponse = Completer<WeatherResponse>();
      var weatherRequests = 0;
      final room = await _pumpRoom(
        tester,
        now: () => tomorrow,
        appDateRepository: _FakeAppDateRepository(null, prototypeMode: false),
        realWeatherService: RealWeatherService(
          locate: () async => (latitude: 35.0, longitude: 139.0),
          request: (_) {
            weatherRequests++;
            return weatherResponse.future;
          },
        ),
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': date},
          deliveredLetters: const {'2026-08-07': 'tutorial_001'},
        ),
        initialShizukuState: const ShizukuState(
          currentShizuku: 30,
          rewardedLetterIds: {'tutorial_001'},
        ),
      );
      final readSaves = room.readLetterRepository.saveCallCount;
      final rewardSaves = room.shizukuRepository.saveCallCount;
      final movingLight = find.byKey(
        const ValueKey('tutorialBottleToBookshelfMovingLight'),
      );
      final bookshelfGlow = find.byKey(const ValueKey('tutorialBookshelfGlow'));
      bool showWeather() => tester
          .widget<PrototypeControls>(find.byType(PrototypeControls))
          .showWeather;

      await tester.tap(find.byKey(const ValueKey('roomSettings')));
      await _pumpRouteTransition(tester);
      await tester.ensureVisible(find.text('現在地の天気を使う'));
      await tester.tap(find.text('現在地の天気を使う'));
      await tester.pump();
      expect(weatherRequests, 1);
      expect(room.realWeatherProvider!.isLoading, isTrue);
      await tester.binding.handlePopRoute();
      await _pumpRouteTransition(tester);

      await tester.tap(find.byKey(const ValueKey('bottleTapArea')));
      await _pumpRouteTransition(tester);
      await tester.tap(
        find.byKey(const ValueKey('catalogTutorialGuideContinue')),
      );
      await _pumpRouteTransition(tester);
      await tester.pageBack();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(movingLight, findsOneWidget);
      expect(bookshelfGlow, findsNothing);
      expect(room.readLetterProvider.deliveredLetterIdOn(tomorrow), isNull);
      expect(room.readLetterRepository.saveCallCount, readSaves + 1);

      // Complete the real-weather request while the first tutorial move is active.
      weatherResponse.complete(rain);
      for (var i = 0; i < 8; i++) {
        await tester.pump();
      }
      expect(room.readLetterProvider.deliveredLetterIdOn(tomorrow), 'letterA');
      expect(find.byKey(const ValueKey('letterTapArea')), findsNothing);
      await tester.pump(const Duration(milliseconds: 850));
      expect(find.byKey(const ValueKey('postArrivalGlow')), findsOneWidget);
      expect(movingLight, findsNothing);
      expect(bookshelfGlow, findsNothing);
      expect(showWeather(), isFalse);

      // Let arrival finish naturally, then verify the tutorial resumes as Glow.
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      expect(find.byKey(const ValueKey('letterTapArea')), findsOneWidget);
      expect(find.byKey(const ValueKey('postArrivalGlow')), findsNothing);
      expect(bookshelfGlow, findsOneWidget);
      expect(movingLight, findsNothing);
      expect(showWeather(), isTrue);
      await tester.pump(RoomPage.tutorialMoveDurationForTesting);
      expect(bookshelfGlow, findsOneWidget);
      expect(movingLight, findsNothing);
      await tester.tap(find.byKey(const ValueKey('roomSettings')));
      await _pumpRouteTransition(tester);
      expect(find.text('天気の利用をやめる'), findsOneWidget);
      expect(weatherRequests, 1);
      await tester.binding.handlePopRoute();
      await _pumpRouteTransition(tester);
      expect(bookshelfGlow, findsOneWidget);
      expect(movingLight, findsNothing);

      // Only the bottle confirmation and delivery are saved; no reward or
      // tutorial completion is triggered by the interrupted animation.
      final savedRead = room.readLetterRepository.state;
      expect(savedRead.hasOpenedTutorialBottle, isTrue);
      expect(savedRead.tutorialCompleted, isFalse);
      expect(savedRead.receivedLetters, {'tutorial_001': date});
      expect(savedRead.deliveredLetters, {
        '2026-08-07': 'tutorial_001',
        '2026-08-08': 'letterA',
      });
      expect(room.readLetterProvider.tutorialCompleted, isFalse);
      expect(room.readLetterRepository.saveCallCount, readSaves + 2);
      expect(room.shizukuRepository.state.currentShizuku, 30);
      expect(room.shizukuRepository.state.rewardedLetterIds, {'tutorial_001'});
      expect(room.shizukuProvider.bottleRecordCount, 1);
      expect(room.shizukuRepository.saveCallCount, rewardSaves);
      expect(room.catalogProvider.purchasedFurnitureIds, isEmpty);
      expect(room.placedFurnitureProvider.placedFurnitureIds, isEmpty);
    });

    testWidgets('初回目録の復帰時に到着演出があれば移動光を抑止する', (tester) async {
      var now = date;
      final room = await _pumpRoom(
        tester,
        now: () => now,
        appDateRepository: _FakeAppDateRepository(null, prototypeMode: false),
        realWeatherService: weatherService(() => rain),
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': date},
          deliveredLetters: const {'2026-08-07': 'tutorial_001'},
        ),
      );
      await room.realWeatherProvider!.enableOrRetry();
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('bottleTapArea')));
      await _pumpRouteTransition(tester);
      await tester.tap(
        find.byKey(const ValueKey('catalogTutorialGuideContinue')),
      );
      await _pumpRouteTransition(tester);
      now = date.add(const Duration(days: 1));
      room.dateProvider.refreshLocalDate();
      await tester.pump();
      await tester.pump();
      expect(room.readLetterProvider.deliveredLetterIdOn(now), 'letterA');
      await tester.pageBack();
      await _pumpRouteTransition(tester);
      // Arrival is still active: the delivered letter is not interactive.
      expect(find.byKey(const ValueKey('letterTapArea')), findsNothing);
      expect(
        find.byKey(const ValueKey('tutorialBottleToBookshelfMovingLight')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('tutorialBookshelfGlow')), findsNothing);
      expect(
        tester
            .widget<PrototypeControls>(find.byType(PrototypeControls))
            .showWeather,
        isFalse,
      );
      await tester.pump(const Duration(milliseconds: 1000));
      expect(find.byKey(const ValueKey('postArrivalGlow')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('postTapArea')));
      await tester.pump();
      expect(
        find.byKey(const ValueKey('tutorialBookshelfGlow')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('tutorialBottleToBookshelfMovingLight')),
        findsNothing,
      );
      expect(
        tester
            .widget<PrototypeControls>(find.byType(PrototypeControls))
            .showWeather,
        isTrue,
      );
    });

    testWidgets('家具なし完了済みの通常モードでも模様替えの開始・終了と天気設定の抑止を維持', (tester) async {
      final room = await _pumpRoom(
        tester,
        now: () => date,
        appDateRepository: _FakeAppDateRepository(null, prototypeMode: false),
        realWeatherService: weatherService(() => rain),
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': date},
          deliveredLetters: const {'2026-08-07': 'tutorial_001'},
          hasOpenedTutorialBottle: true,
          tutorialCompleted: true,
        ),
      );
      expect(room.catalogProvider.purchasedFurnitureIds, isEmpty);
      expect(room.placedFurnitureProvider.placedFurnitureIds, isEmpty);
      bool showWeather() => tester
          .widget<PrototypeControls>(find.byType(PrototypeControls))
          .showWeather;
      expect(showWeather(), isTrue);
      await tester.tap(find.byKey(const ValueKey('rearrangeModeButton')));
      await tester.pump();
      expect(find.text('おわる'), findsOneWidget);
      expect(showWeather(), isFalse);
      await tester.tap(find.byKey(const ValueKey('rearrangeModeButton')));
      await tester.pump();
      expect(showWeather(), isTrue);
      expect(find.text('模様替え'), findsOneWidget);
    });

    testWidgets('家具なし・未完了でも翌日の実天気が雨なら配達する', (tester) async {
      var now = date;
      final room = await _pumpRoom(
        tester,
        now: () => now,
        appDateRepository: _FakeAppDateRepository(null, prototypeMode: false),
        realWeatherService: weatherService(() => rain),
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': date},
          deliveredLetters: const {'2026-08-07': 'tutorial_001'},
        ),
      );
      final weather = room.realWeatherProvider!;
      await weather.enableOrRetry();
      await tester.pump();
      expect(room.readLetterProvider.deliveredLetterIdOn(date), 'tutorial_001');
      now = date.add(const Duration(days: 1));
      room.dateProvider.refreshLocalDate();
      await tester.pump();
      await tester.pump();
      await _pumpPastFiniteAnimations(tester);
      expect(room.readLetterProvider.deliveredLetterIdOn(now), 'letterA');
      expect(room.readLetterProvider.deliveredLetterIdOn(date), 'tutorial_001');
      expect(room.readLetterProvider.tutorialCompleted, isFalse);
      expect(room.catalogProvider.purchasedFurnitureIds, isEmpty);
      expect(room.placedFurnitureProvider.placedFurnitureIds, isEmpty);
    });
  });

  group('雨音UI', () {
    testWidgets('OFF表示からタップでON表示と再生へ切り替える', (tester) async {
      final ambient = await _createAmbientSoundHarness();

      await _pumpRoom(tester, ambientSoundProvider: ambient.provider);

      expect(find.text('雨音 OFF'), findsOneWidget);
      expect(ambient.provider.uiState, AmbientSoundUiState.off);

      await tester.tap(find.byKey(const ValueKey('ambientSoundButton')));
      await tester.pump();
      await tester.pump();

      expect(find.text('雨音 ON'), findsOneWidget);
      expect(ambient.repository.savedValues, [true]);
      expect(ambient.platform.startCount, 1);
    });

    testWidgets('reload後のrainは再開操作が必要と表示する', (tester) async {
      final ambient = await _createAmbientSoundHarness(isEnabled: true);

      await _pumpRoom(tester, ambientSoundProvider: ambient.provider);

      expect(find.text('雨音を再開'), findsOneWidget);
      expect(ambient.provider.uiState, AmbientSoundUiState.resumeRequired);
      expect(ambient.platform.startCount, 0);
    });

    testWidgets('sunnyで設定ONなら待機中と表示する', (tester) async {
      final ambient = await _createAmbientSoundHarness(isEnabled: true);

      await _pumpRoom(
        tester,
        weather: WeatherType.sunny,
        ambientSoundProvider: ambient.provider,
      );

      expect(find.text('雨音 待機中'), findsOneWidget);
      expect(ambient.provider.uiState, AmbientSoundUiState.weatherPaused);
    });

    testWidgets('非表示中は一時停止と表示する', (tester) async {
      final ambient = await _createAmbientSoundHarness(isEnabled: true);
      await _pumpRoom(tester, ambientSoundProvider: ambient.provider);
      await ambient.provider.handleUserTap();
      await ambient.provider.updateVisibility(false);
      await tester.pump();

      expect(find.text('雨音 一時停止'), findsOneWidget);
      expect(ambient.provider.uiState, AmbientSoundUiState.temporarilyPaused);
    });

    testWidgets('雨音UIと家具操作を共存できる', (tester) async {
      final ambient = await _createAmbientSoundHarness();
      await _pumpRoom(
        tester,
        ambientSoundProvider: ambient.provider,
        initialPlacedFurnitureIds: const {_chairSlotId: 'rocking_chair'},
      );

      final ambientButton = find.byKey(const ValueKey('ambientSoundButton'));
      final chairTapArea = find.byKey(
        const ValueKey('furnitureReactionTapArea-rocking_chair'),
      );
      expect(ambientButton, findsOneWidget);
      expect(chairTapArea, findsOneWidget);
      expect(
        tester.getRect(ambientButton).overlaps(tester.getRect(chairTapArea)),
        isFalse,
      );

      await tester.tap(chairTapArea);
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('雨音 OFF'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('roomFurnitureImage-rocking_chair')),
        findsOneWidget,
      );
    });

    testWidgets('320px幅でPrototypeControlsとtutorialガイドに重ならない', (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final ambient = await _createAmbientSoundHarness();
      await _pumpRoom(
        tester,
        weather: WeatherType.sunny,
        ambientSoundProvider: ambient.provider,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 6)},
        ),
      );

      final ambientRect = tester.getRect(
        find.byKey(const ValueKey('ambientSoundButton')),
      );
      final prototypeRect = tester.getRect(
        find.byKey(const ValueKey('prototypeControls')),
      );
      final guideDecoration = find
          .ancestor(
            of: find.byKey(const ValueKey('tutorialRoomGuide')),
            matching: find.byType(DecoratedBox),
          )
          .first;

      expect(ambientRect.overlaps(prototypeRect), isFalse);
      expect(ambientRect.overlaps(tester.getRect(guideDecoration)), isFalse);
      expect(ambientRect.left, greaterThanOrEqualTo(0));
      expect(ambientRect.top, greaterThanOrEqualTo(0));
      expect(ambientRect.right, lessThanOrEqualTo(320));
    });
  });

  group('模様替えモード', () {
    testWidgets('tutorial完了後にmodeを開始・終了できる', (tester) async {
      await _pumpRoom(tester, initialReadState: _completedTutorialReadState());

      expect(find.text('模様替え'), findsOneWidget);
      expect(find.text('模様替え中'), findsNothing);
      expect(find.text('おわる'), findsNothing);
      expect(
        find.byKey(const ValueKey('rearrangeInteractionBlocker')),
        findsNothing,
      );

      await tester.tap(find.byKey(const ValueKey('rearrangeModeButton')));
      await tester.pump();

      expect(find.text('模様替え'), findsNothing);
      expect(find.text('模様替え中'), findsOneWidget);
      expect(find.text('おわる'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('rearrangeInteractionBlocker')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('rearrangeModeButton')));
      await tester.pump();

      expect(find.text('模様替え'), findsOneWidget);
      expect(find.text('おわる'), findsNothing);
      expect(
        find.byKey(const ValueKey('rearrangeInteractionBlocker')),
        findsNothing,
      );
    });

    testWidgets('通常時はmarkerを表示せず模様替え中は操作可能slotだけ表示する', (tester) async {
      await _pumpRoom(
        tester,
        initialReadState: _completedTutorialReadState(),
        initialPurchasedFurnitureIds: const {'wooden_mug', 'wind_chime'},
        initialPlacedFurnitureIds: const {
          _chairSlotId: 'rocking_chair',
          'living_room_lamp': 'wooden_stand_lamp',
        },
        furnitures: const [
          ..._roomFurnitures,
          Furniture(
            id: 'wooden_stand_lamp',
            name: 'wooden stand lamp',
            price: 50,
            size: 'medium',
            slotIds: ['living_room_lamp'],
            imagePath: 'furniture/lamp/wooden_stand_lamp.png',
            initialAvailable: false,
          ),
        ],
      );

      expect(find.byKey(const ValueKey('rearrangeSlotLayer')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('rearrangeModeButton')));
      await tester.pump();
      await tester.pump();

      for (final slotId in const [
        _deskSurfaceLeftSlotId,
        _deskSurfaceRightSlotId,
        _windowHangingDecorSlotId,
        _chairSlotId,
      ]) {
        expect(
          find.byKey(ValueKey('rearrangeSlotMarker-$slotId')),
          findsOneWidget,
        );
      }
      for (final slotId in const [
        _windowShelfDecorSlotId,
        _windowVaseSlotId,
        _curtainSlotId,
        _floorRugSlotId,
        'living_room_lamp',
      ]) {
        expect(
          find.byKey(ValueKey('rearrangeSlotMarker-$slotId')),
          findsNothing,
        );
      }
    });

    testWidgets('空slotでも購入済み対応Furnitureがあれば8slotを表示できる', (tester) async {
      await _pumpRoom(
        tester,
        initialReadState: _completedTutorialReadState(),
        initialPurchasedFurnitureIds: const {
          'wooden_mug',
          'small_houseplant',
          'wind_chime',
          'small_white_flower',
          'white_linen_curtains',
          'round_rug',
          'wooden_chair',
        },
      );
      await tester.tap(find.byKey(const ValueKey('rearrangeModeButton')));
      await tester.pump();
      await tester.pump();

      for (final slotId in _rearrangeSlotIds) {
        final marker = find.byKey(ValueKey('rearrangeSlotMarker-$slotId'));
        expect(marker, findsOneWidget);
      }
    });

    testWidgets('slot tapでselected markerへ切り替える', (tester) async {
      await _pumpRoom(
        tester,
        initialReadState: _completedTutorialReadState(),
        initialPurchasedFurnitureIds: const {'wooden_mug'},
      );
      await _enterRearrangeMode(tester);
      final marker = find.byKey(
        const ValueKey('rearrangeSlotMarker-$_deskSurfaceLeftSlotId'),
      );
      await tester.tap(
        find.byKey(
          const ValueKey('rearrangeSlotTapArea-$_deskSurfaceLeftSlotId'),
        ),
      );
      await _pumpBottomSheet(tester);

      expect(
        find.descendant(
          of: marker,
          matching: find.byKey(
            const ValueKey('rearrangeSelectedSlotIndicator'),
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('slot tapでslot名と購入済み互換Furnitureだけを表示する', (tester) async {
      const legacyFurniture = Furniture(
        id: 'legacy_desk_item',
        name: '以前の机上飾り',
        price: 30,
        size: 'small',
        slotIds: [_deskSurfaceLeftSlotId],
        imagePath: 'furniture/desk/wooden_mug.png',
        initialAvailable: false,
      );
      await _pumpRoom(
        tester,
        initialReadState: _completedTutorialReadState(),
        initialPurchasedFurnitureIds: const {
          'wooden_mug',
          'wooden_chair',
          'legacy_desk_item',
        },
        furnitures: const [..._roomFurnitures, legacyFurniture],
      );
      await _enterRearrangeMode(tester);

      await tester.tap(
        find.byKey(
          const ValueKey('rearrangeSlotTapArea-$_deskSurfaceLeftSlotId'),
        ),
      );
      await _pumpBottomSheet(tester);

      expect(find.byType(RoomFurniturePickerSheet), findsOneWidget);
      expect(find.text('机の左'), findsOneWidget);
      expect(find.text('wooden mug'), findsOneWidget);
      expect(find.text(legacyFurniture.name), findsOneWidget);
      expect(find.text('ink bottle'), findsNothing);
      expect(find.text('wooden chair'), findsNothing);
    });

    testWidgets('現在配置中Furnitureを表示し空slotでは使用中表示しない', (tester) async {
      await _pumpRoom(
        tester,
        initialReadState: _completedTutorialReadState(),
        initialPurchasedFurnitureIds: const {
          'white_linen_curtains',
          'beige_curtains',
          'wooden_mug',
        },
        initialPlacedFurnitureIds: const {
          _curtainSlotId: 'white_linen_curtains',
        },
      );
      await _enterRearrangeMode(tester);

      final curtainTarget = find.byKey(
        const ValueKey('rearrangeSlotTapArea-$_curtainSlotId'),
      );
      await tester.tap(curtainTarget);
      await _pumpBottomSheet(tester);
      expect(
        find.descendant(
          of: find.byKey(
            const ValueKey('roomFurniturePickerCandidate-white_linen_curtains'),
          ),
          matching: find.text('使用中'),
        ),
        findsOneWidget,
      );

      await _dismissFurniturePicker(tester);
      await tester.tap(
        find.byKey(
          const ValueKey('rearrangeSlotTapArea-$_deskSurfaceLeftSlotId'),
        ),
      );
      await _pumpBottomSheet(tester);
      expect(find.text('使用中'), findsNothing);
    });

    testWidgets('Furniture選択で即時保存してRoomを交換する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialReadState: _completedTutorialReadState(),
        initialPurchasedFurnitureIds: const {
          'white_linen_curtains',
          'beige_curtains',
        },
        initialPlacedFurnitureIds: const {
          _curtainSlotId: 'white_linen_curtains',
        },
      );
      await _enterRearrangeMode(tester);
      final curtainTarget = find.byKey(
        const ValueKey('rearrangeSlotTapArea-$_curtainSlotId'),
      );
      await tester.tap(curtainTarget);
      await _pumpBottomSheet(tester);

      await tester.tap(
        find.byKey(
          const ValueKey('roomFurniturePickerCandidate-beige_curtains'),
        ),
      );
      await _pumpBottomSheet(tester);

      expect(find.byType(RoomFurniturePickerSheet), findsNothing);
      expect(harness.placedFurnitureProvider.placedFurnitureIds, const {
        _curtainSlotId: 'beige_curtains',
      });
      expect(harness.placedFurnitureRepository.saveCallCount, 1);
      expect(harness.placedFurnitureRepository.state, const {
        _curtainSlotId: 'beige_curtains',
      });
      expect(harness.catalogProvider.purchasedFurnitureIds, const {
        'white_linen_curtains',
        'beige_curtains',
      });
      expect(
        find.byKey(const ValueKey('roomFurnitureImage-beige_curtains')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('roomFurnitureImage-white_linen_curtains')),
        findsNothing,
      );
      expect(find.text('おわる'), findsOneWidget);
      expect(
        find.descendant(
          of: curtainTarget,
          matching: find.byKey(
            const ValueKey('rearrangeSelectedSlotIndicator'),
          ),
        ),
        findsOneWidget,
      );

      await tester.tap(curtainTarget);
      await _pumpBottomSheet(tester);
      expect(find.byType(RoomFurniturePickerSheet), findsOneWidget);
    });

    testWidgets('空slotへFurnitureを配置して即時保存する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialReadState: _completedTutorialReadState(),
        initialPurchasedFurnitureIds: const {'wooden_mug'},
      );
      await _enterRearrangeMode(tester);

      await _selectRearrangeFurniture(
        tester,
        slotId: _deskSurfaceLeftSlotId,
        furnitureId: 'wooden_mug',
      );

      expect(harness.placedFurnitureProvider.placedFurnitureIds, const {
        _deskSurfaceLeftSlotId: 'wooden_mug',
      });
      expect(harness.placedFurnitureRepository.state, const {
        _deskSurfaceLeftSlotId: 'wooden_mug',
      });
      expect(harness.placedFurnitureRepository.saveCallCount, 1);
      expect(
        find.byKey(const ValueKey('roomFurnitureImage-wooden_mug')),
        findsOneWidget,
      );
      expect(find.text('おわる'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(
            const ValueKey('rearrangeSlotTapArea-$_deskSurfaceLeftSlotId'),
          ),
          matching: find.byKey(
            const ValueKey('rearrangeSelectedSlotIndicator'),
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('同じFurnitureを別slotへ移動すると旧slotから消える', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialReadState: _completedTutorialReadState(),
        initialPurchasedFurnitureIds: const {'wooden_mug'},
        initialPlacedFurnitureIds: const {_deskSurfaceLeftSlotId: 'wooden_mug'},
      );
      await _enterRearrangeMode(tester);

      await _selectRearrangeFurniture(
        tester,
        slotId: _deskSurfaceRightSlotId,
        furnitureId: 'wooden_mug',
      );

      expect(harness.placedFurnitureProvider.placedFurnitureIds, const {
        _deskSurfaceRightSlotId: 'wooden_mug',
      });
      expect(harness.placedFurnitureRepository.state, const {
        _deskSurfaceRightSlotId: 'wooden_mug',
      });
    });

    testWidgets('空になるslotは「取り外す」でRoomから消す', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialReadState: _completedTutorialReadState(),
        initialPurchasedFurnitureIds: const {'wooden_mug'},
        initialPlacedFurnitureIds: const {_deskSurfaceLeftSlotId: 'wooden_mug'},
      );
      await _enterRearrangeMode(tester);

      await _requestRearrangeRecovery(
        tester,
        slotId: _deskSurfaceLeftSlotId,
        label: '取り外す',
      );

      expect(harness.placedFurnitureProvider.placedFurnitureIds, isEmpty);
      expect(harness.placedFurnitureRepository.state, isEmpty);
      expect(harness.placedFurnitureRepository.saveCallCount, 1);
      expect(
        find.byKey(const ValueKey('roomFurnitureImage-wooden_mug')),
        findsNothing,
      );
      expect(find.text('おわる'), findsOneWidget);
    });

    testWidgets('初期画像slotは「元に戻す」でfallbackを復元する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialReadState: _completedTutorialReadState(),
        initialPurchasedFurnitureIds: const {'beige_curtains'},
        initialPlacedFurnitureIds: const {_curtainSlotId: 'beige_curtains'},
      );
      await _enterRearrangeMode(tester);
      expect(_initialCurtainImage, findsNothing);

      await _requestRearrangeRecovery(
        tester,
        slotId: _curtainSlotId,
        label: '元に戻す',
      );

      expect(harness.placedFurnitureProvider.placedFurnitureIds, isEmpty);
      expect(harness.placedFurnitureRepository.state, isEmpty);
      expect(_initialCurtainImage, findsOneWidget);
      expect(
        find.byKey(const ValueKey('roomFurnitureImage-beige_curtains')),
        findsNothing,
      );
    });

    testWidgets('現在配置中Furnitureの再選択は保存しない', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialReadState: _completedTutorialReadState(),
        initialPurchasedFurnitureIds: const {'white_linen_curtains'},
        initialPlacedFurnitureIds: const {
          _curtainSlotId: 'white_linen_curtains',
        },
      );
      await _enterRearrangeMode(tester);

      await _selectRearrangeFurniture(
        tester,
        slotId: _curtainSlotId,
        furnitureId: 'white_linen_curtains',
      );

      expect(harness.placedFurnitureRepository.saveCallCount, 0);
      expect(harness.placedFurnitureProvider.placedFurnitureIds, const {
        _curtainSlotId: 'white_linen_curtains',
      });
    });

    testWidgets('保存失敗時はRoomを変更せずmodeとselected slotを維持する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialReadState: _completedTutorialReadState(),
        initialPurchasedFurnitureIds: const {
          'white_linen_curtains',
          'beige_curtains',
        },
        initialPlacedFurnitureIds: const {
          _curtainSlotId: 'white_linen_curtains',
        },
      );
      harness.placedFurnitureRepository.failNextSave = true;
      await _enterRearrangeMode(tester);

      await _selectRearrangeFurniture(
        tester,
        slotId: _curtainSlotId,
        furnitureId: 'beige_curtains',
      );

      expect(harness.placedFurnitureProvider.placedFurnitureIds, const {
        _curtainSlotId: 'white_linen_curtains',
      });
      expect(harness.placedFurnitureRepository.state, const {
        _curtainSlotId: 'white_linen_curtains',
      });
      expect(find.text('配置を保存できませんでした'), findsOneWidget);
      expect(find.text('おわる'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('rearrangeSelectedSlotIndicator')),
        findsOneWidget,
      );
    });

    testWidgets('保存中は「おわる」を無効化し多重保存を防ぐ', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialReadState: _completedTutorialReadState(),
        initialPurchasedFurnitureIds: const {'wooden_mug'},
      );
      harness.placedFurnitureRepository.blockNextSave = true;
      await _enterRearrangeMode(tester);

      final slotTarget = find.byKey(
        const ValueKey('rearrangeSlotTapArea-$_deskSurfaceLeftSlotId'),
      );
      await tester.tap(slotTarget);
      await _pumpBottomSheet(tester);
      await tester.tap(
        find.byKey(const ValueKey('roomFurniturePickerCandidate-wooden_mug')),
      );
      await tester.pump(const Duration(milliseconds: 500));

      expect(
        tester
            .widget<TextButton>(
              find.byKey(const ValueKey('rearrangeModeButton')),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(slotTarget, warnIfMissed: false);
      await tester.pump();
      expect(harness.placedFurnitureRepository.saveCallCount, 1);

      harness.placedFurnitureRepository.completeSave();
      await tester.pump();
      await tester.pump();
      expect(harness.placedFurnitureProvider.placedFurnitureIds, const {
        _deskSurfaceLeftSlotId: 'wooden_mug',
      });
      expect(
        tester
            .widget<TextButton>(
              find.byKey(const ValueKey('rearrangeModeButton')),
            )
            .onPressed,
        isNotNull,
      );
    });

    testWidgets('保存状態でRoomを再生成しても配置を復元する', (tester) async {
      final firstHarness = await _pumpRoom(
        tester,
        initialReadState: _completedTutorialReadState(),
        initialPurchasedFurnitureIds: const {'wooden_mug'},
      );
      await _enterRearrangeMode(tester);
      await _selectRearrangeFurniture(
        tester,
        slotId: _deskSurfaceLeftSlotId,
        furnitureId: 'wooden_mug',
      );
      final savedState = Map<String, String>.of(
        firstHarness.placedFurnitureRepository.state,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      final reloadedHarness = await _pumpRoom(
        tester,
        initialReadState: _completedTutorialReadState(),
        initialPurchasedFurnitureIds: const {'wooden_mug'},
        initialPlacedFurnitureIds: savedState,
      );

      expect(reloadedHarness.placedFurnitureProvider.placedFurnitureIds, const {
        _deskSurfaceLeftSlotId: 'wooden_mug',
      });
      expect(
        find.byKey(const ValueKey('roomFurnitureImage-wooden_mug')),
        findsOneWidget,
      );
    });

    testWidgets('slot連打でBottomSheetを多重表示しない', (tester) async {
      await _pumpRoom(
        tester,
        initialReadState: _completedTutorialReadState(),
        initialPurchasedFurnitureIds: const {'wooden_mug'},
      );
      await _enterRearrangeMode(tester);
      final target = find.byKey(
        const ValueKey('rearrangeSlotTapArea-$_deskSurfaceLeftSlotId'),
      );

      final slotCenter = tester.getCenter(target.hitTestable());
      await tester.tap(target);
      await tester.tapAt(slotCenter);
      await _pumpBottomSheet(tester);

      expect(
        find.byType(RoomFurniturePickerSheet, skipOffstage: false),
        findsOneWidget,
      );
      expect(target.hitTestable(), findsNothing);
    });

    testWidgets('候補0件でも配置中なら復帰操作を表示できる', (tester) async {
      await _pumpRoom(
        tester,
        initialReadState: _completedTutorialReadState(),
        initialPlacedFurnitureIds: const {_chairSlotId: 'rocking_chair'},
      );
      await _enterRearrangeMode(tester);

      await tester.tap(
        find.byKey(const ValueKey('rearrangeSlotTapArea-$_chairSlotId')),
      );
      await _pumpBottomSheet(tester);

      expect(find.byType(RoomFurniturePickerSheet), findsOneWidget);
      expect(find.text('元に戻す'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('roomFurniturePickerEmpty')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('slot tapで選択し別slotへ切り替えられる', (tester) async {
      await _pumpRoom(
        tester,
        initialReadState: _completedTutorialReadState(),
        initialPurchasedFurnitureIds: const {'wooden_mug'},
      );
      await tester.tap(find.byKey(const ValueKey('rearrangeModeButton')));
      await tester.pump();
      await tester.pump();

      final leftTarget = find.byKey(
        const ValueKey('rearrangeSlotTapArea-$_deskSurfaceLeftSlotId'),
      );
      final rightTarget = find.byKey(
        const ValueKey('rearrangeSlotTapArea-$_deskSurfaceRightSlotId'),
      );
      await tester.tap(leftTarget);
      await _pumpBottomSheet(tester);

      expect(
        find.descendant(
          of: leftTarget,
          matching: find.byKey(
            const ValueKey('rearrangeSelectedSlotIndicator'),
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: rightTarget,
          matching: find.byKey(
            const ValueKey('rearrangeSelectedSlotIndicator'),
          ),
        ),
        findsNothing,
      );

      await _dismissFurniturePicker(tester);

      await tester.tap(rightTarget);
      await _pumpBottomSheet(tester);

      expect(
        find.descendant(
          of: leftTarget,
          matching: find.byKey(
            const ValueKey('rearrangeSelectedSlotIndicator'),
          ),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: rightTarget,
          matching: find.byKey(
            const ValueKey('rearrangeSelectedSlotIndicator'),
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('おわるとselected slotをclearする', (tester) async {
      await _pumpRoom(
        tester,
        initialReadState: _completedTutorialReadState(),
        initialPurchasedFurnitureIds: const {'wooden_mug'},
      );
      final modeButton = find.byKey(const ValueKey('rearrangeModeButton'));
      await tester.tap(modeButton);
      await tester.pump();
      await tester.pump();
      await tester.tap(
        find.byKey(
          const ValueKey('rearrangeSlotTapArea-$_deskSurfaceLeftSlotId'),
        ),
      );
      await _pumpBottomSheet(tester);
      expect(
        find.byKey(const ValueKey('rearrangeSelectedSlotIndicator')),
        findsOneWidget,
      );

      await _dismissFurniturePicker(tester);

      await tester.tap(modeButton);
      await tester.pump();
      await tester.tap(modeButton);
      await tester.pump();

      expect(
        find.byKey(const ValueKey('rearrangeSelectedSlotIndicator')),
        findsNothing,
      );
    });

    testWidgets('Letter到着による自動終了でもselected slotをclearする', (tester) async {
      final harness = await _pumpRoom(
        tester,
        letters: [_letter('letterB')],
        initialReadState: _completedTutorialReadState(),
        initialPurchasedFurnitureIds: const {'wooden_mug'},
      );
      await tester.tap(find.byKey(const ValueKey('rearrangeModeButton')));
      await tester.pump();
      await tester.pump();
      await tester.tap(
        find.byKey(
          const ValueKey('rearrangeSlotTapArea-$_deskSurfaceLeftSlotId'),
        ),
      );
      await tester.pump();

      await harness.dateProvider.moveToNextDay();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('おわる'), findsNothing);
      expect(find.byKey(const ValueKey('rearrangeSlotLayer')), findsNothing);

      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('rearrangeModeButton')));
      await tester.pump();
      await tester.pump();
      expect(
        find.byKey(const ValueKey('rearrangeSelectedSlotIndicator')),
        findsNothing,
      );
    });

    testWidgets('slot tapは下層のFurniture reactionを発火しない', (tester) async {
      await _pumpRoom(
        tester,
        initialReadState: _completedTutorialReadState(),
        initialPlacedFurnitureIds: const {_chairSlotId: 'rocking_chair'},
      );
      final transform = find.byKey(
        const ValueKey('furnitureReactionTransform-rocking_chair'),
      );
      await tester.tap(find.byKey(const ValueKey('rearrangeModeButton')));
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey('rearrangeSlotTapArea-$_chairSlotId')),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        tester.widget<Transform>(transform).transform.storage[1],
        closeTo(0, 0.000001),
      );
      expect(find.byType(LetterPage), findsNothing);
      expect(find.byType(CatalogPage), findsNothing);
      expect(find.byType(BookshelfPage), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('tutorial中は模様替えを表示しない', (tester) async {
      await _pumpRoom(
        tester,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 7)},
          deliveredLetters: const {'2026-08-07': 'tutorial_001'},
          hasOpenedTutorialBottle: true,
        ),
        initialPurchasedFurnitureIds: const {'wooden_mug'},
        initialPlacedFurnitureIds: const {_deskSurfaceLeftSlotId: 'wooden_mug'},
      );

      expect(find.byKey(const ValueKey('rearrangeModeButton')), findsNothing);
    });

    testWidgets('Letter到着演出中は非表示で完了後に表示する', (tester) async {
      await _pumpRoom(
        tester,
        letters: [_letter('letterA')],
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 6)},
          tutorialCompleted: true,
        ),
        dismissInitialGuide: false,
      );
      await tester.pump(const Duration(seconds: 1));

      expect(find.byKey(const ValueKey('postArrivalGlow')), findsOneWidget);
      expect(find.byKey(const ValueKey('rearrangeModeButton')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('postTapArea')));
      await tester.pump();

      expect(find.byKey(const ValueKey('postArrivalGlow')), findsNothing);
      expect(find.text('模様替え'), findsOneWidget);
    });

    testWidgets('模様替え中はFurniture reactionを発火せず終了後は再び発火する', (tester) async {
      await _pumpRoom(
        tester,
        initialReadState: _completedTutorialReadState(),
        initialPlacedFurnitureIds: const {_chairSlotId: 'rocking_chair'},
      );
      final reaction = find.byKey(
        const ValueKey('furnitureReactionTapArea-rocking_chair'),
      );
      final transform = find.byKey(
        const ValueKey('furnitureReactionTransform-rocking_chair'),
      );

      await tester.tap(find.byKey(const ValueKey('rearrangeModeButton')));
      await tester.pump();
      await tester.tapAt(tester.getCenter(reaction));
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        tester.widget<Transform>(transform).transform.storage[1],
        closeTo(0, 0.000001),
      );

      expect(find.byType(RoomFurniturePickerSheet), findsOneWidget);
      await _dismissFurniturePicker(tester);

      await tester.tap(find.byKey(const ValueKey('rearrangeModeButton')));
      await tester.pump();
      await _expectFurnitureReactionStarts(tester, 'rocking_chair');
    });

    testWidgets('模様替え中はLetter・post・瓶・本棚のtapを吸収する', (tester) async {
      await _pumpRoom(tester, initialReadState: _completedTutorialReadState());

      await tester.tap(find.byKey(const ValueKey('rearrangeModeButton')));
      await tester.pump();
      for (final key in const [
        'letterTapArea',
        'postTapArea',
        'bottleTapArea',
        'bookshelfTapArea',
      ]) {
        await tester.tapAt(tester.getCenter(find.byKey(ValueKey(key))));
        await tester.pump();
      }

      expect(find.byType(LetterPage), findsNothing);
      expect(find.byType(CatalogPage), findsNothing);
      expect(find.byType(BookshelfPage), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.byType(RoomPage), findsOneWidget);
    });

    for (final target in const ['Letter', 'post', '瓶', '本棚']) {
      testWidgets('mode終了後は$targetを再び操作できる', (tester) async {
        await _pumpRoom(
          tester,
          initialReadState: _completedTutorialReadState(),
        );
        await tester.tap(find.byKey(const ValueKey('rearrangeModeButton')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('rearrangeModeButton')));
        await tester.pump();

        switch (target) {
          case 'Letter':
            await tester.tap(find.byKey(const ValueKey('letterTapArea')));
            await pumpUntilLetterPage(tester);
            expect(find.byType(LetterPage), findsOneWidget);
            break;
          case 'post':
            await tester.tap(find.byKey(const ValueKey('postTapArea')));
            await tester.pump();
            expect(find.text('ポストは、雨の中で静かに佇んでいます。'), findsOneWidget);
            break;
          case '瓶':
            await tester.tap(find.byKey(const ValueKey('bottleTapArea')));
            await _pumpRouteTransition(tester);
            expect(find.byType(CatalogPage), findsOneWidget);
            break;
          case '本棚':
            await tester.tap(find.byKey(const ValueKey('bookshelfTapArea')));
            await _pumpRouteTransition(tester);
            expect(find.byType(BookshelfPage), findsOneWidget);
            break;
        }
      });
    }

    testWidgets('模様替え中もPrototypeControlsを操作できる', (tester) async {
      await _pumpRoom(tester, initialReadState: _completedTutorialReadState());
      await tester.tap(find.byKey(const ValueKey('rearrangeModeButton')));
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey('prototypeControls')));
      await tester.pump();

      expect(find.byKey(const ValueKey('prototypeNextDay')), findsOneWidget);
    });

    testWidgets('画面サイズ別に右端タブとvisual markerが衝突しない', (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetDevicePixelRatio();
        tester.view.resetPhysicalSize();
      });

      for (final size in const [
        Size(320, 360),
        Size(320, 640),
        Size(320, 700),
        Size(375, 640),
        Size(390, 700),
        Size(390, 844),
        Size(430, 700),
        Size(1280, 800),
      ]) {
        tester.view.physicalSize = size;
        await _pumpRoom(
          tester,
          initialReadState: _completedTutorialReadState(),
          initialPurchasedFurnitureIds: _allRearrangePurchasedIds,
        );

        final buttonRect = tester.getRect(
          find.byKey(const ValueKey('rearrangeModeButton')),
        );
        final roomCanvas = find.byKey(const ValueKey('roomScene'));
        final roomRect = tester.getRect(roomCanvas);
        expect(roomRect.width / roomRect.height, closeTo(390 / 700, 0.0001));
        expect(buttonRect.width, greaterThanOrEqualTo(44));
        expect(buttonRect.height, greaterThanOrEqualTo(44));
        for (final key in const [
          'prototypeControls',
          'letterTapArea',
          'postTapArea',
          'bottleTapArea',
          'bookshelfTapArea',
        ]) {
          expect(
            buttonRect.overlaps(tester.getRect(find.byKey(ValueKey(key)))),
            isFalse,
          );
        }
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(const ValueKey('rearrangeModeButton')));
        await tester.pump();
        await tester.pump();
        final activeButtonRect = tester.getRect(
          find.byKey(const ValueKey('rearrangeModeButton')),
        );
        expect(tester.getRect(roomCanvas), roomRect);
        final markerRects = <({String slotId, Rect rect})>[];
        for (final slotId in _rearrangeSlotIds) {
          final target = find.byKey(ValueKey('rearrangeSlotTapArea-$slotId'));
          expect(target, findsOneWidget);
          final rect = tester.getRect(target);
          final roomScroll = find.byKey(const ValueKey('roomScroll'));
          final viewport = roomScroll.evaluate().isEmpty
              ? roomRect
              : tester.getRect(roomScroll);
          final visibleTarget = rect.intersect(viewport);
          if (!visibleTarget.isEmpty) {
            expect(buttonRect.overlaps(visibleTarget), isFalse);
            expect(
              activeButtonRect.overlaps(visibleTarget),
              isFalse,
              reason: '$slotId at $size',
            );
          }
          final markerRect = tester.getRect(
            find.byKey(ValueKey('rearrangeSlotMarker-$slotId')),
          );
          expect(rect.contains(markerRect.center), isTrue);
          expect(
            activeButtonRect.overlaps(markerRect.intersect(viewport)),
            isFalse,
            reason: '$slotId at $size',
          );
          for (final other in markerRects) {
            expect(
              markerRect.overlaps(other.rect),
              isFalse,
              reason: '$slotId marker overlaps ${other.slotId} at $size',
            );
          }
          markerRects.add((slotId: slotId, rect: markerRect));
        }
        for (final slotId in const [
          _windowHangingDecorSlotId,
          _windowVaseSlotId,
          _curtainSlotId,
        ]) {
          final rect = tester.getRect(
            find.byKey(ValueKey('rearrangeSlotTapArea-$slotId')),
          );
          expect(rect.width, greaterThanOrEqualTo(roomRect.width * .17));
          expect(rect.height, greaterThanOrEqualTo(roomRect.height * .17));
        }
        await tester.tap(find.byKey(const ValueKey('rearrangeModeButton')));
        await tester.pump();
        expect(tester.getRect(roomCanvas), roomRect);
        expect(
          tester.getRect(find.byKey(const ValueKey('rearrangeModeButton'))),
          buttonRect,
        );
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }
    });
  });

  group('chair furniture', () {
    testWidgets('未配置なら初期chairだけを表示する', (tester) async {
      await _pumpRoom(tester);
      expect(_fixedChairImage, findsOneWidget);
      expect(find.byKey(const ValueKey('roomChairLayer')), findsOneWidget);
    });

    for (final entry in const {
      'wooden_chair': 'furniture/chair/wooden_chair.png',
      'cushioned_chair': 'furniture/chair/cushioned_chair.png',
      'rocking_chair': 'furniture/chair/rocking_chair.png',
    }.entries) {
      testWidgets('${entry.key}を配置すると初期chairと二重表示しない', (tester) async {
        await _pumpRoom(
          tester,
          initialPlacedFurnitureIds: {_chairSlotId: entry.key},
        );
        await tester.pump();

        expect(_fixedChairImage, findsNothing);
        expect(
          find.byKey(ValueKey('roomFurnitureImage-${entry.key}')),
          findsOneWidget,
        );
        expect(
          find.image(AssetImage('assets/images/${entry.value}')),
          findsOneWidget,
        );
        if (entry.key == 'rocking_chair') {
          await _expectFurnitureReactionStarts(tester, entry.key);
        } else {
          expect(
            find.byKey(ValueKey('furnitureReaction-${entry.key}')),
            findsNothing,
          );
        }
      });
    }

    testWidgets('replaceすると新しいchairだけを表示する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialPurchasedFurnitureIds: const {'wooden_chair', 'cushioned_chair'},
        initialPlacedFurnitureIds: const {_chairSlotId: 'wooden_chair'},
      );
      final result = await harness.placedFurnitureProvider.place(
        slotId: _chairSlotId,
        furnitureId: 'cushioned_chair',
        isPurchased: true,
        allowedSlotIds: const [_chairSlotId],
      );
      await tester.pump();

      expect(result, PlaceFurnitureResult.success);
      expect(harness.placedFurnitureProvider.placedFurnitureIds, const {
        _chairSlotId: 'cushioned_chair',
      });
      expect(
        find.byKey(const ValueKey('roomFurnitureImage-cushioned_chair')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('roomFurnitureImage-wooden_chair')),
        findsNothing,
      );
    });

    testWidgets('removeすると初期chairへ戻る', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialPlacedFurnitureIds: const {_chairSlotId: 'wooden_chair'},
      );
      await harness.placedFurnitureProvider.remove('wooden_chair');
      await tester.pump();

      expect(harness.placedFurnitureProvider.placedFurnitureIds, isEmpty);
      expect(_fixedChairImage, findsOneWidget);
    });

    testWidgets('resetすると初期chairへ戻る', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialPurchasedFurnitureIds: const {'rocking_chair'},
        initialPlacedFurnitureIds: const {_chairSlotId: 'rocking_chair'},
      );
      await harness.placedFurnitureProvider.reset();
      await harness.catalogProvider.reset();
      await tester.pump();

      expect(harness.placedFurnitureProvider.placedFurnitureIds, isEmpty);
      expect(_fixedChairImage, findsOneWidget);
    });

    testWidgets('旧save相当のchair keyなし状態は未配置として扱う', (tester) async {
      await _pumpRoom(
        tester,
        initialPlacedFurnitureIds: const {_floorRugSlotId: 'round_rug'},
      );
      await tester.pump();

      expect(_fixedChairImage, findsOneWidget);
      expect(_roundRugImage, findsOneWidget);
    });
  });

  group('curtain furniture', () {
    testWidgets('未配置なら初期カーテンだけを表示する', (tester) async {
      await _pumpRoom(tester);

      expect(_initialCurtainImage, findsOneWidget);
      expect(find.byKey(const ValueKey('roomCurtainLayer')), findsOneWidget);
    });

    for (final entry in const {
      'white_linen_curtains': 'furniture/curtain/white_linen_curtains.png',
      'beige_curtains': 'furniture/curtain/beige_curtains.png',
      'deep_green_curtains': 'furniture/curtain/deep_green_curtains.png',
      'rain_blue_curtains': 'furniture/curtain/rain_blue_curtains.png',
    }.entries) {
      testWidgets('${entry.key}を配置すると初期カーテンと二重表示しない', (tester) async {
        await _pumpRoom(
          tester,
          initialPlacedFurnitureIds: {_curtainSlotId: entry.key},
        );
        await tester.pump();

        expect(_initialCurtainImage, findsNothing);
        expect(
          find.byKey(ValueKey('roomFurnitureImage-${entry.key}')),
          findsOneWidget,
        );
        expect(
          find.image(AssetImage('assets/images/${entry.value}')),
          findsOneWidget,
        );
      });
    }

    testWidgets('交換、remove、reset後に初期カーテンへ戻る', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialPurchasedFurnitureIds: const {
          'white_linen_curtains',
          'beige_curtains',
        },
        initialPlacedFurnitureIds: const {
          _curtainSlotId: 'white_linen_curtains',
        },
      );
      final result = await harness.placedFurnitureProvider.place(
        slotId: _curtainSlotId,
        furnitureId: 'beige_curtains',
        isPurchased: true,
        allowedSlotIds: const [_curtainSlotId],
      );
      await tester.pump();

      expect(result, PlaceFurnitureResult.success);
      expect(harness.placedFurnitureProvider.placedFurnitureIds, const {
        _curtainSlotId: 'beige_curtains',
      });
      expect(
        find.byKey(const ValueKey('roomFurnitureImage-beige_curtains')),
        findsOneWidget,
      );

      await harness.placedFurnitureProvider.remove('beige_curtains');
      await tester.pump();
      expect(harness.placedFurnitureProvider.placedFurnitureIds, isEmpty);
      expect(_initialCurtainImage, findsOneWidget);

      await harness.placedFurnitureProvider.place(
        slotId: _curtainSlotId,
        furnitureId: 'white_linen_curtains',
        isPurchased: true,
        allowedSlotIds: const [_curtainSlotId],
      );
      await harness.placedFurnitureProvider.reset();
      await tester.pump();
      expect(harness.placedFurnitureProvider.placedFurnitureIds, isEmpty);
      expect(_initialCurtainImage, findsOneWidget);
    });
  });

  group('一輪挿しの花', () {
    testWidgets('未配置と旧save相当のslot keyなしでは初期花と花瓶を表示する', (tester) async {
      await _pumpRoom(
        tester,
        initialPlacedFurnitureIds: const {_floorRugSlotId: 'round_rug'},
      );

      expect(_initialFlowerImage, findsOneWidget);
      expect(_fixedVaseImage, findsOneWidget);
    });

    for (final entry in const {
      'small_white_flower': 'furniture/window/small_white_flower.png',
      'blue_violet_flower': 'furniture/window/blue_violet_flower.png',
      'pale_yellow_flower': 'furniture/window/pale_yellow_flower.png',
    }.entries) {
      testWidgets('${entry.key}配置時は対応する花だけと固定花瓶を表示する', (tester) async {
        await _pumpRoom(
          tester,
          initialPlacedFurnitureIds: {_windowVaseSlotId: entry.key},
        );
        await tester.pump();

        expect(_initialFlowerImage, findsNothing);
        expect(
          find.image(AssetImage('assets/images/${entry.value}')),
          findsOneWidget,
        );
        expect(_fixedVaseImage, findsOneWidget);
        await _expectFurnitureReactionStarts(tester, entry.key);
      });
    }

    testWidgets('同じslotで花を交換しremoveとresetで初期花へ戻る', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialPurchasedFurnitureIds: const {
          'small_white_flower',
          'blue_violet_flower',
        },
        initialPlacedFurnitureIds: const {
          _windowVaseSlotId: 'small_white_flower',
        },
      );

      await harness.placedFurnitureProvider.place(
        slotId: _windowVaseSlotId,
        furnitureId: 'blue_violet_flower',
        isPurchased: true,
        allowedSlotIds: const [_windowVaseSlotId],
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey('roomFurnitureImage-blue_violet_flower')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('roomFurnitureImage-small_white_flower')),
        findsNothing,
      );

      await harness.placedFurnitureProvider.remove('blue_violet_flower');
      await tester.pump();
      expect(_initialFlowerImage, findsOneWidget);

      await harness.placedFurnitureProvider.place(
        slotId: _windowVaseSlotId,
        furnitureId: 'small_white_flower',
        isPurchased: true,
        allowedSlotIds: const [_windowVaseSlotId],
      );
      await harness.placedFurnitureProvider.reset();
      await tester.pump();
      expect(_initialFlowerImage, findsOneWidget);
    });

    testWidgets('未知のFurniture IDでは初期花へfallbackする', (tester) async {
      await _pumpRoom(
        tester,
        initialPlacedFurnitureIds: const {_windowVaseSlotId: 'unknown_flower'},
      );

      expect(_initialFlowerImage, findsOneWidget);
      expect(_fixedVaseImage, findsOneWidget);
    });

    testWidgets('花Assetの読み込み失敗時も初期花へfallbackする', (tester) async {
      const missingFlower = Furniture(
        id: 'small_white_flower',
        name: 'missing flower',
        price: 10,
        size: 'small',
        slotIds: [_windowVaseSlotId],
        imagePath: 'furniture/window/missing_flower.png',
        initialAvailable: true,
      );
      await _pumpRoom(
        tester,
        initialPlacedFurnitureIds: const {
          _windowVaseSlotId: 'small_white_flower',
        },
        furnitures: const [missingFlower],
      );
      await tester.pump();

      expect(_initialFlowerImage, findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('seasonal outdoor background', () {
    setUp(cacheOutdoorFrames);

    testWidgets('4月は春背景とroom_baseを表示する', (tester) async {
      await _pumpRoom(tester, date: DateTime(2026, 4, 1));

      expectOutdoorFrame(tester, SeasonType.spring);
      expect(
        find.image(const AssetImage('assets/images/room/room_base.png')),
        findsOneWidget,
      );
    });

    testWidgets('8月は夏背景とroom_baseを表示する', (tester) async {
      await _pumpRoom(tester, date: DateTime(2026, 8, 7));

      expectOutdoorFrame(tester, SeasonType.summer);
      expect(
        find.image(const AssetImage('assets/images/room/room_base.png')),
        findsOneWidget,
      );
    });

    testWidgets('9月は秋背景とroom_baseを表示する', (tester) async {
      await _pumpRoom(tester, date: DateTime(2026, 9, 1));

      expectOutdoorFrame(tester, SeasonType.autumn);
      expect(
        find.image(const AssetImage('assets/images/room/room_base.png')),
        findsOneWidget,
      );
    });

    testWidgets('12月は冬背景とroom_baseを表示する', (tester) async {
      await _pumpRoom(tester, date: DateTime(2026, 12, 1));

      expectOutdoorFrame(tester, SeasonType.winter);
      expect(
        find.image(const AssetImage('assets/images/room/room_base.png')),
        findsOneWidget,
      );
    });

    testWidgets('autumnだけAutumnLeafEffectを表示する', (tester) async {
      for (final entry in <DateTime, bool>{
        DateTime(2026, 4, 1): false,
        DateTime(2026, 8, 1): false,
        DateTime(2026, 9, 1): true,
        DateTime(2026, 12, 1): false,
      }.entries) {
        await _pumpRoom(tester, date: entry.key);

        expect(
          find.byType(AutumnLeafEffect),
          entry.value ? findsOneWidget : findsNothing,
          reason: '${entry.key.month}月の表示',
        );
      }
    });

    testWidgets('springだけSpringPetalDriftEffectを配置する', (tester) async {
      for (final entry in <DateTime, bool>{
        DateTime(2026, 4, 1): true,
        DateTime(2026, 8, 1): false,
        DateTime(2026, 9, 1): false,
        DateTime(2026, 12, 1): false,
      }.entries) {
        await _pumpRoom(tester, date: entry.key);

        expect(
          find.byType(SpringPetalDriftEffect),
          entry.value ? findsOneWidget : findsNothing,
          reason: '${entry.key.month}月の表示',
        );
      }
    });

    testWidgets('RainOverlay、花びら、post、room_baseの順で描画する', (tester) async {
      await _pumpRoom(
        tester,
        date: DateTime(2026, 4, 1),
        weather: WeatherType.rain,
      );

      final roomStack = tester.widget<Stack>(
        find
            .ancestor(
              of: find.byType(SpringPetalDriftEffect),
              matching: find.byType(Stack),
            )
            .first,
      );
      final rainIndex = roomStack.children.indexWhere(
        (child) => child is RainOverlay,
      );
      final petalIndex = roomStack.children.indexWhere(
        (child) => child is SpringPetalDriftEffect,
      );
      final postIndex = roomStack.children.indexWhere(
        (child) => _containsAsset(child, 'assets/images/room/post.png'),
      );
      final roomBaseIndex = roomStack.children.indexWhere(
        (child) => _containsAsset(child, 'assets/images/room/room_base.png'),
      );

      expect(rainIndex, lessThan(petalIndex));
      expect(petalIndex, lessThan(postIndex));
      expect(postIndex, lessThan(roomBaseIndex));
    });

    testWidgets('winterだけWinterFrostEffectを表示する', (tester) async {
      for (final entry in <DateTime, bool>{
        DateTime(2026, 4, 1): false,
        DateTime(2026, 8, 1): false,
        DateTime(2026, 9, 1): false,
        DateTime(2026, 12, 1): true,
      }.entries) {
        await _pumpRoom(tester, date: entry.key);

        expect(
          find.byType(WinterFrostEffect),
          entry.value ? findsOneWidget : findsNothing,
          reason: '${entry.key.month}月の表示',
        );
      }
    });

    testWidgets('winterだけWinterIceGrainEffectを配置する', (tester) async {
      for (final entry in <DateTime, bool>{
        DateTime(2026, 4, 1): false,
        DateTime(2026, 8, 1): false,
        DateTime(2026, 9, 1): false,
        DateTime(2026, 12, 1): true,
      }.entries) {
        await _pumpRoom(tester, date: entry.key);

        expect(
          find.byType(WinterIceGrainEffect),
          entry.value ? findsOneWidget : findsNothing,
          reason: '${entry.key.month}月の表示',
        );
      }
    });

    testWidgets('RainOverlay、氷粒、霜、post、room_baseの順で描画する', (tester) async {
      await _pumpRoom(
        tester,
        date: DateTime(2026, 12, 1),
        weather: WeatherType.rain,
      );

      final roomStack = tester.widget<Stack>(
        find
            .ancestor(
              of: find.byType(WinterFrostEffect),
              matching: find.byType(Stack),
            )
            .first,
      );
      final rainIndex = roomStack.children.indexWhere(
        (child) => child is RainOverlay,
      );
      final grainIndex = roomStack.children.indexWhere(
        (child) => child is WinterIceGrainEffect,
      );
      final frostIndex = roomStack.children.indexWhere(
        (child) => child is WinterFrostEffect,
      );
      final postIndex = roomStack.children.indexWhere(
        (child) => _containsAsset(child, 'assets/images/room/post.png'),
      );
      final roomBaseIndex = roomStack.children.indexWhere(
        (child) => _containsAsset(child, 'assets/images/room/room_base.png'),
      );

      expect(rainIndex, lessThan(grainIndex));
      expect(grainIndex, lessThan(frostIndex));
      expect(frostIndex, lessThan(postIndex));
      expect(postIndex, lessThan(roomBaseIndex));
    });

    testWidgets('prototype overrideでautumnへ切り替えると初回待機から生成する', (tester) async {
      await _pumpRoom(tester, date: DateTime(2026, 8, 1));
      expect(find.byType(AutumnLeafEffect), findsNothing);

      tester
          .widget<PrototypeControls>(find.byType(PrototypeControls))
          .onOutdoorSeasonChanged(SeasonType.autumn);
      await tester.pump();

      expect(find.byType(AutumnLeafEffect), findsOneWidget);
      expect(find.byKey(const ValueKey('autumnLeafImage')), findsNothing);
    });

    testWidgets('RainOverlay、落ち葉、post、room_baseの順で描画する', (tester) async {
      await _pumpRoom(
        tester,
        date: DateTime(2026, 9, 1),
        weather: WeatherType.rain,
      );

      final roomStack = tester.widget<Stack>(
        find
            .ancestor(
              of: find.byType(AutumnLeafEffect),
              matching: find.byType(Stack),
            )
            .first,
      );
      final rainIndex = roomStack.children.indexWhere(
        (child) => child is RainOverlay,
      );
      final leafIndex = roomStack.children.indexWhere(
        (child) => child is AutumnLeafEffect,
      );
      final postIndex = roomStack.children.indexWhere(
        (child) => _containsAsset(child, 'assets/images/room/post.png'),
      );
      final roomBaseIndex = roomStack.children.indexWhere(
        (child) => _containsAsset(child, 'assets/images/room/room_base.png'),
      );

      expect(rainIndex, lessThan(leafIndex));
      expect(leafIndex, lessThan(postIndex));
      expect(postIndex, lessThan(roomBaseIndex));
    });
  });

  group('Roomの雨表示', () {
    testWidgets('rain + autumnでは雨と落ち葉を両方表示する', (tester) async {
      cacheOutdoorFrames();
      await _pumpRoom(
        tester,
        date: DateTime(2026, 9, 1),
        weather: WeatherType.rain,
      );

      expect(find.byType(RainOverlay), findsOneWidget);
      expect(find.byType(AutumnLeafEffect), findsOneWidget);
    });

    testWidgets('sunny + autumnでは落ち葉だけを表示する', (tester) async {
      cacheOutdoorFrames();
      await _pumpRoom(
        tester,
        date: DateTime(2026, 9, 1),
        weather: WeatherType.sunny,
      );

      expect(find.byType(RainOverlay), findsNothing);
      expect(find.byType(AutumnLeafEffect), findsOneWidget);
    });

    testWidgets('rainなら窓外レイヤーへRainOverlayを表示する', (tester) async {
      await _pumpRoom(tester, weather: WeatherType.rain);

      expect(find.byType(RainOverlay), findsOneWidget);
    });

    testWidgets('sunnyならRainOverlayを表示しない', (tester) async {
      await _pumpRoom(tester, weather: WeatherType.sunny);

      expect(find.byType(RainOverlay), findsNothing);
    });

    testWidgets('Weather未登録ならRainOverlayを表示しない', (tester) async {
      await _pumpRoom(tester, weather: null);

      expect(find.byType(RainOverlay), findsNothing);
    });

    testWidgets('tutorial未完了中のrainはnormalに固定する', (tester) async {
      await _pumpRoom(tester, weather: WeatherType.rain);

      expect(
        find.byKey(const ValueKey('rain-overlay-intensity-normal')),
        findsOneWidget,
      );
    });

    testWidgets('tutorial完了後のrain variationはrebuildしても固定する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        weather: WeatherType.rain,
        initialReadState: ReadLetterState(
          receivedLetters: const {},
          tutorialCompleted: true,
        ),
      );
      final selectedKey = RainIntensity.values
          .map(
            (intensity) => ValueKey('rain-overlay-intensity-${intensity.name}'),
          )
          .singleWhere((key) => find.byKey(key).evaluate().isNotEmpty);

      await harness.readLetterProvider.markTutorialBottleOpened();
      await tester.pump();

      expect(find.byKey(selectedKey), findsOneWidget);
    });

    testWidgets('配達済みでもRoomの日付のWeatherをロードする', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialReadState: ReadLetterState(
          receivedLetters: const {},
          deliveredLetters: const {'2026-08-07': 'letterA'},
        ),
      );

      expect(harness.letterRepository.summariesCallCount, 0);
      expect(harness.weatherRepository.requestedDates, [
        DateTime(2026, 8, 7),
        DateTime(2026, 8, 6),
      ]);
      expect(find.byType(RainOverlay), findsOneWidget);
    });

    testWidgets('日付変更でrainからsunnyへ更新するとRainOverlayが消える', (tester) async {
      final harness = await _pumpRoom(tester, weather: WeatherType.rain);
      expect(find.byType(RainOverlay), findsOneWidget);

      harness.weatherRepository.weather = WeatherType.sunny;
      await harness.dateProvider.moveToNextDay();
      await tester.pump();
      await tester.pump();

      expect(harness.weatherRepository.requestedDates, [
        DateTime(2026, 8, 7),
        DateTime(2026, 8, 6),
        DateTime(2026, 8, 8),
        DateTime(2026, 8, 7),
      ]);
      expect(find.byType(RainOverlay), findsNothing);
    });

    testWidgets('日付変更でsunnyからrainへ更新するとRainOverlayを表示する', (tester) async {
      final harness = await _pumpRoom(tester, weather: WeatherType.sunny);
      expect(find.byType(RainOverlay), findsNothing);

      harness.weatherRepository.weather = WeatherType.rain;
      await harness.dateProvider.moveToNextDay();
      await tester.pump();
      await tester.pump();

      expect(harness.weatherRepository.requestedDates, [
        DateTime(2026, 8, 7),
        DateTime(2026, 8, 6),
        DateTime(2026, 8, 8),
        DateTime(2026, 8, 7),
      ]);
      expect(find.byType(RainOverlay), findsOneWidget);
    });
  });

  group('丸ラグ家具', () {
    testWidgets('未配置では従来の固定ラグだけを表示する', (tester) async {
      await _pumpRoom(tester);

      expect(_roomRugLayer, findsOneWidget);
      expect(_fixedRugImage, findsOneWidget);
      expect(_roundRugImage, findsNothing);
      expect(
        find.image(const AssetImage('assets/images/room/rug.png')),
        findsOneWidget,
      );
    });

    testWidgets('配置済みでは丸ラグへ差し替え固定ラグを同時表示しない', (tester) async {
      await _pumpRoom(
        tester,
        initialPlacedFurnitureIds: const {_floorRugSlotId: 'round_rug'},
      );
      await tester.pump();

      expect(_roomRugLayer, findsOneWidget);
      expect(_roundRugImage, findsOneWidget);
      expect(_fixedRugImage, findsNothing);
      expect(
        find.image(
          const AssetImage('assets/images/furniture/rug/round_rug.png'),
        ),
        findsOneWidget,
      );
      expect(
        find.image(const AssetImage('assets/images/room/rug.png')),
        findsNothing,
      );
    });

    testWidgets('丸ラグを取り外すと固定ラグへ戻る', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialPlacedFurnitureIds: const {_floorRugSlotId: 'round_rug'},
      );

      await harness.placedFurnitureProvider.remove('round_rug');
      await tester.pump();

      expect(harness.placedFurnitureProvider.placedFurnitureIds, isEmpty);
      expect(_fixedRugImage, findsOneWidget);
      expect(_roundRugImage, findsNothing);
    });

    testWidgets('Provider初期化時にRepositoryから丸ラグ配置を復元する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialPlacedFurnitureIds: const {_floorRugSlotId: 'round_rug'},
      );
      await tester.pump();

      expect(harness.placedFurnitureProvider.isLoaded, isTrue);
      expect(harness.placedFurnitureProvider.placedFurnitureIds, const {
        _floorRugSlotId: 'round_rug',
      });
      expect(_roundRugImage, findsOneWidget);
      expect(_fixedRugImage, findsNothing);
    });

    testWidgets('Prototype reset相当で購入・配置を消すと固定ラグへ戻る', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialPurchasedFurnitureIds: const {'round_rug'},
        initialPlacedFurnitureIds: const {_floorRugSlotId: 'round_rug'},
      );

      await harness.placedFurnitureProvider.reset();
      await harness.catalogProvider.reset();
      await tester.pump();

      expect(harness.placedFurnitureProvider.placedFurnitureIds, isEmpty);
      expect(harness.catalogProvider.purchasedFurnitureIds, isEmpty);
      expect(_fixedRugImage, findsOneWidget);
      expect(_roundRugImage, findsNothing);
    });

    testWidgets('丸ラグと机上家具・既存の椅子を同時表示できる', (tester) async {
      await _pumpRoom(
        tester,
        initialPlacedFurnitureIds: const {
          _floorRugSlotId: 'round_rug',
          _deskSurfaceLeftSlotId: 'wooden_mug',
        },
      );
      await tester.pump();

      expect(_roundRugImage, findsOneWidget);
      expect(_placedFurnitureLayer, findsOneWidget);
      expect(
        find.image(const AssetImage('assets/images/room/chair.png')),
        findsOneWidget,
      );
    });

    testWidgets('チェック柄ラグ配置時は固定ラグと丸ラグを同時表示しない', (tester) async {
      await _pumpRoom(
        tester,
        initialPlacedFurnitureIds: const {_floorRugSlotId: 'rectangular_rug'},
      );
      await tester.pump();

      expect(_checkRugImage, findsOneWidget);
      expect(_fixedRugImage, findsNothing);
      expect(_roundRugImage, findsNothing);
      expect(
        find.image(
          const AssetImage('assets/images/furniture/rug/check_rug.png'),
        ),
        findsOneWidget,
      );
      expect(
        find.image(const AssetImage('assets/images/room/rug.png')),
        findsNothing,
      );
      expect(
        find.image(
          const AssetImage('assets/images/furniture/rug/round_rug.png'),
        ),
        findsNothing,
      );
    });

    for (final replacement in const [
      (from: 'round_rug', to: 'rectangular_rug'),
      (from: 'rectangular_rug', to: 'round_rug'),
      (from: 'rectangular_rug', to: 'patchwork_rug'),
      (from: 'patchwork_rug', to: 'rectangular_rug'),
    ]) {
      testWidgets('${replacement.from}から${replacement.to}へ上書きして新ラグだけを表示する', (
        tester,
      ) async {
        final harness = await _pumpRoom(
          tester,
          initialPurchasedFurnitureIds: {replacement.from, replacement.to},
          initialPlacedFurnitureIds: {_floorRugSlotId: replacement.from},
        );

        await harness.placedFurnitureProvider.place(
          slotId: _floorRugSlotId,
          furnitureId: replacement.to,
          isPurchased: harness.catalogProvider.isPurchased(replacement.to),
          allowedSlotIds: const [_floorRugSlotId],
        );
        await tester.pump();

        expect(harness.placedFurnitureProvider.placedFurnitureIds, {
          _floorRugSlotId: replacement.to,
        });
        expect(harness.catalogProvider.isPurchased(replacement.from), isTrue);
        expect(harness.catalogProvider.isPurchased(replacement.to), isTrue);
        expect(
          find.byKey(ValueKey('roomFurnitureImage-${replacement.to}')),
          findsOneWidget,
        );
        expect(
          find.byKey(ValueKey('roomFurnitureImage-${replacement.from}')),
          findsNothing,
        );
        expect(_fixedRugImage, findsNothing);
      });
    }

    testWidgets('チェック柄ラグを取り外すと固定ラグへ戻る', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialPlacedFurnitureIds: const {_floorRugSlotId: 'rectangular_rug'},
      );

      await harness.placedFurnitureProvider.remove('rectangular_rug');
      await tester.pump();

      expect(harness.placedFurnitureProvider.placedFurnitureIds, isEmpty);
      expect(_fixedRugImage, findsOneWidget);
      expect(_checkRugImage, findsNothing);
    });

    testWidgets('Provider初期化時にチェック柄ラグ配置を復元する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialPlacedFurnitureIds: const {_floorRugSlotId: 'rectangular_rug'},
      );
      await tester.pump();

      expect(harness.placedFurnitureProvider.placedFurnitureIds, const {
        _floorRugSlotId: 'rectangular_rug',
      });
      expect(_checkRugImage, findsOneWidget);
      expect(_fixedRugImage, findsNothing);
      expect(_roundRugImage, findsNothing);
    });

    testWidgets('チェック柄ラグのreset相当で固定ラグへ戻る', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialPurchasedFurnitureIds: const {'rectangular_rug'},
        initialPlacedFurnitureIds: const {_floorRugSlotId: 'rectangular_rug'},
      );

      await harness.placedFurnitureProvider.reset();
      await harness.catalogProvider.reset();
      await tester.pump();

      expect(harness.placedFurnitureProvider.placedFurnitureIds, isEmpty);
      expect(harness.catalogProvider.purchasedFurnitureIds, isEmpty);
      expect(_fixedRugImage, findsOneWidget);
      expect(_checkRugImage, findsNothing);
    });

    testWidgets('チェック柄ラグと机上・窓辺・吊り飾り家具を共存表示できる', (tester) async {
      await _pumpRoom(
        tester,
        initialPlacedFurnitureIds: const {
          _floorRugSlotId: 'rectangular_rug',
          _deskSurfaceLeftSlotId: 'wooden_mug',
          _windowShelfDecorSlotId: 'small_houseplant',
          _windowHangingDecorSlotId: 'wind_chime',
        },
      );
      await tester.pump();

      expect(_checkRugImage, findsOneWidget);
      expect(_placedFurnitureLayer, findsOneWidget);
      expect(_windowShelfDecorFurnitureLayer, findsOneWidget);
      expect(_windowHangingDecorFurnitureLayer, findsOneWidget);
    });
  });

  group('吊り飾り家具', () {
    for (final entry in const {
      'wind_chime': 'furniture/hanging/wind_chime.png',
      'teru_teru_bozu': 'furniture/hanging/teru_teru_bozu.png',
      'moon_mobile': 'furniture/hanging/moon_mobile.png',
    }.entries) {
      testWidgets('${entry.key}を吊り飾りslotへ描画できる', (tester) async {
        await _pumpRoom(
          tester,
          initialPlacedFurnitureIds: {_windowHangingDecorSlotId: entry.key},
        );

        expect(_windowHangingDecorFurnitureLayer, findsOneWidget);
        final image = tester.widget<Image>(
          find.byKey(ValueKey('roomFurnitureImage-${entry.key}')),
        );
        expect(
          (image.image as AssetImage).assetName,
          'assets/images/${entry.value}',
        );
        await _expectFurnitureReactionStarts(tester, entry.key);
      });
    }

    testWidgets('occupiedな吊り飾りを上書きすると新家具だけを描画する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialPurchasedFurnitureIds: const {'wind_chime', 'moon_mobile'},
        initialPlacedFurnitureIds: const {
          _windowHangingDecorSlotId: 'wind_chime',
        },
      );

      await harness.placedFurnitureProvider.place(
        slotId: _windowHangingDecorSlotId,
        furnitureId: 'moon_mobile',
        isPurchased: harness.catalogProvider.isPurchased('moon_mobile'),
        allowedSlotIds: const [_windowHangingDecorSlotId],
      );
      await tester.pump();

      expect(harness.placedFurnitureProvider.placedFurnitureIds, const {
        _windowHangingDecorSlotId: 'moon_mobile',
      });
      expect(
        find.byKey(const ValueKey('roomFurnitureImage-wind_chime')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('roomFurnitureImage-moon_mobile')),
        findsOneWidget,
      );
      expect(harness.catalogProvider.isPurchased('wind_chime'), isTrue);
    });

    testWidgets('窓辺A家具と吊り飾り家具を同時に描画できる', (tester) async {
      await _pumpRoom(
        tester,
        initialPlacedFurnitureIds: const {
          _windowShelfDecorSlotId: 'small_houseplant',
          _windowHangingDecorSlotId: 'wind_chime',
        },
      );

      expect(_windowShelfDecorFurnitureLayer, findsOneWidget);
      expect(_windowHangingDecorFurnitureLayer, findsOneWidget);
    });

    testWidgets('机上家具と吊り飾り家具を同時に描画できる', (tester) async {
      await _pumpRoom(
        tester,
        initialPlacedFurnitureIds: const {
          _deskSurfaceLeftSlotId: 'wooden_mug',
          _windowHangingDecorSlotId: 'teru_teru_bozu',
        },
      );

      expect(_placedFurnitureLayer, findsOneWidget);
      expect(_windowHangingDecorFurnitureLayer, findsOneWidget);
    });

    testWidgets('Provider初期化時にRepositoryから吊り飾り配置を復元して描画する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialPlacedFurnitureIds: const {
          _windowHangingDecorSlotId: 'moon_mobile',
        },
      );

      expect(harness.placedFurnitureProvider.isLoaded, isTrue);
      expect(harness.placedFurnitureProvider.placedFurnitureIds, const {
        _windowHangingDecorSlotId: 'moon_mobile',
      });
      expect(_windowHangingDecorFurnitureLayer, findsOneWidget);
    });
  });

  group('窓辺A家具', () {
    for (final entry in const {
      'small_houseplant': 'furniture/window/small_houseplant.png',
      'wooden_bird_figure': 'furniture/window/wooden_bird.png',
      'small_glass_ornament': 'furniture/window/glass_ornament.png',
    }.entries) {
      testWidgets('${entry.key}を窓辺Aへ描画できる', (tester) async {
        await _pumpRoom(
          tester,
          initialPlacedFurnitureIds: {_windowShelfDecorSlotId: entry.key},
        );

        expect(_windowShelfDecorFurnitureLayer, findsOneWidget);
        final image = tester.widget<Image>(
          find.byKey(ValueKey('roomFurnitureImage-${entry.key}')),
        );
        expect(
          (image.image as AssetImage).assetName,
          'assets/images/${entry.value}',
        );
      });
    }

    testWidgets('occupiedな窓辺Aを上書きすると新家具だけを描画する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialPurchasedFurnitureIds: const {
          'small_houseplant',
          'wooden_bird_figure',
        },
        initialPlacedFurnitureIds: const {
          _windowShelfDecorSlotId: 'small_houseplant',
        },
      );

      await harness.placedFurnitureProvider.place(
        slotId: _windowShelfDecorSlotId,
        furnitureId: 'wooden_bird_figure',
        isPurchased: harness.catalogProvider.isPurchased('wooden_bird_figure'),
        allowedSlotIds: const [_windowShelfDecorSlotId],
      );
      await tester.pump();

      expect(harness.placedFurnitureProvider.placedFurnitureIds, const {
        _windowShelfDecorSlotId: 'wooden_bird_figure',
      });
      expect(
        find.byKey(const ValueKey('roomFurnitureImage-small_houseplant')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('roomFurnitureImage-wooden_bird_figure')),
        findsOneWidget,
      );
      expect(harness.catalogProvider.isPurchased('small_houseplant'), isTrue);
    });

    testWidgets('机上家具と窓辺家具を同時に描画できる', (tester) async {
      await _pumpRoom(
        tester,
        initialPlacedFurnitureIds: const {
          _deskSurfaceLeftSlotId: 'wooden_mug',
          _windowShelfDecorSlotId: 'small_glass_ornament',
        },
      );

      expect(_placedFurnitureLayer, findsOneWidget);
      expect(_windowShelfDecorFurnitureLayer, findsOneWidget);
      expect(
        find.byKey(const ValueKey('roomFurnitureImage-wooden_mug')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('roomFurnitureImage-small_glass_ornament')),
        findsOneWidget,
      );
    });

    testWidgets('Provider初期化時にRepositoryから窓辺A配置を復元して描画する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialPlacedFurnitureIds: const {
          _windowShelfDecorSlotId: 'small_houseplant',
        },
      );

      expect(harness.placedFurnitureProvider.isLoaded, isTrue);
      expect(harness.placedFurnitureProvider.placedFurnitureIds, const {
        _windowShelfDecorSlotId: 'small_houseplant',
      });
      expect(_windowShelfDecorFurnitureLayer, findsOneWidget);
    });
  });

  group('チュートリアル誘導対象の導出', () {
    String resolve({
      bool areProvidersLoaded = true,
      bool tutorialCompleted = false,
      bool isTutorialRead = true,
      bool hasTutorialLetterInRoom = false,
      bool hasOpenedTutorialBottle = false,
      bool hasPurchasedFurniture = false,
      bool hasPlacedFurniture = false,
    }) {
      return RoomPage.resolveTutorialTargetForTesting(
        areProvidersLoaded: areProvidersLoaded,
        tutorialCompleted: tutorialCompleted,
        isTutorialRead: isTutorialRead,
        hasTutorialLetterInRoom: hasTutorialLetterInRoom,
        hasOpenedTutorialBottle: hasOpenedTutorialBottle,
        hasPurchasedFurniture: hasPurchasedFurniture,
        hasPlacedFurniture: hasPlacedFurniture,
      );
    }

    test('Provider未ロードならnone', () {
      expect(
        resolve(
          areProvidersLoaded: false,
          isTutorialRead: false,
          hasTutorialLetterInRoom: true,
        ),
        'none',
      );
    });

    test('tutorial未読かつRoomに配達済みならletter', () {
      expect(
        resolve(isTutorialRead: false, hasTutorialLetterInRoom: true),
        'letter',
      );
    });

    test('tutorial既読で瓶未確認かつ家具未購入・未配置ならbottle', () {
      expect(resolve(), 'bottle');
    });

    test('瓶確認済みで家具未購入・未配置ならbookshelf', () {
      expect(resolve(hasOpenedTutorialBottle: true), 'bookshelf');
    });

    test('瓶未確認でも家具購入済み・未配置ならbookshelf', () {
      expect(resolve(hasPurchasedFurniture: true), 'bookshelf');
    });

    test('瓶確認済みかつ家具購入済み・未配置ならbookshelf', () {
      expect(
        resolve(hasOpenedTutorialBottle: true, hasPurchasedFurniture: true),
        'bookshelf',
      );
    });

    test('tutorial既読かつ家具配置済みで未完了ならbookshelf', () {
      expect(resolve(hasPlacedFurniture: true), 'bookshelf');
    });

    test('家具配置済みでもtutorial完了済みならnone', () {
      expect(
        resolve(hasPlacedFurniture: true, tutorialCompleted: true),
        'none',
      );
    });

    test('tutorial未読と家具配置済みが競合したらletterを優先', () {
      expect(
        resolve(
          isTutorialRead: false,
          hasTutorialLetterInRoom: true,
          hasPlacedFurniture: true,
        ),
        'letter',
      );
    });

    test('本棚を先に開いても瓶未確認・家具なしならbottle', () {
      expect(resolve(), 'bottle');
    });

    test('reset相当では配達前none、配達後letter', () {
      expect(resolve(isTutorialRead: false), 'none');
      expect(
        resolve(isTutorialRead: false, hasTutorialLetterInRoom: true),
        'letter',
      );
    });

    test('通常プレイのtutorial完了状態ならnone', () {
      expect(
        resolve(
          tutorialCompleted: true,
          hasOpenedTutorialBottle: true,
          hasPurchasedFurniture: true,
          hasPlacedFurniture: true,
        ),
        'none',
      );
    });
  });

  group('tutorial光演出の視認性設定', () {
    test('移動光は1300ms・拡大サイズ・暖色Gradientを使用する', () {
      expect(
        RoomPage.tutorialMoveDurationForTesting,
        const Duration(milliseconds: 1300),
      );
      expect(RoomPage.tutorialMoveLightScaleForTesting, 0.055);
      expect(RoomPage.tutorialMoveLightMaximumOpacityForTesting, 0.74);
      expect(RoomPage.tutorialMoveLightColorsForTesting, const [
        Color(0xFFFFFFFF),
        Color(0xFFFFF0C2),
        Color(0xB8E6A552),
        Color(0x00C98732),
      ]);
    });

    test('移動光Opacityは早く立ち上がり中盤を保って終点で消える', () {
      expect(RoomPage.tutorialMovingLightOpacityForTesting(0), 0);
      expect(
        RoomPage.tutorialMovingLightOpacityForTesting(0.08),
        greaterThan(0.5),
      );
      expect(RoomPage.tutorialMovingLightOpacityForTesting(0.5), 1);
      expect(RoomPage.tutorialMovingLightOpacityForTesting(0.78), 1);
      expect(
        RoomPage.tutorialMovingLightOpacityForTesting(0.9),
        inExclusiveRange(0, 1),
      );
      expect(RoomPage.tutorialMovingLightOpacityForTesting(1), 0);
    });

    test('Glowは2.6秒周期・明確な明暗差・暖色Gradientを使用する', () {
      expect(
        RoomPage.tutorialGlowDurationForTesting,
        const Duration(milliseconds: 1300),
      );
      expect(RoomPage.tutorialGlowMinimumOpacityForTesting, 0.14);
      expect(RoomPage.tutorialLetterGlowMaximumOpacityForTesting, 0.48);
      expect(RoomPage.tutorialBottleGlowMaximumOpacityForTesting, 0.60);
      expect(RoomPage.tutorialBookshelfGlowMaximumOpacityForTesting, 0.53);
      expect(RoomPage.tutorialGlowColorsForTesting, const [
        Color(0xFFFFFAEC),
        Color(0xCCF8DFA0),
        Color(0x66D89A45),
        Color(0x00C47A2C),
      ]);
      expect(RoomPage.tutorialBottleGlowColorsForTesting, const [
        Color(0xFFFFFFFF),
        Color(0xE6FFE7AC),
        Color(0x80E4A34A),
        Color(0x00C8792B),
      ]);
    });

    test('Glowだけ本棚の内側へ寄せ、瓶と移動経路は維持する', () {
      expect(
        RoomPage.tutorialBottleGlowAlignmentForTesting,
        const Alignment(0.66, -0.18),
      );
      expect(
        RoomPage.tutorialBookshelfGlowAlignmentForTesting,
        const Alignment(-1.25, 0.25),
      );
      expect(
        RoomPage.tutorialLetterAlignmentForTesting,
        const Alignment(0, 0.07),
      );
      expect(
        RoomPage.tutorialBottleAlignmentForTesting,
        const Alignment(0.58, -0.18),
      );
      expect(
        RoomPage.tutorialBookshelfMoveAlignmentForTesting,
        const Alignment(-0.90, 0.25),
      );
    });
  });

  group('チュートリアル対象の継続Glow', () {
    final letterGlow = find.byKey(const ValueKey('tutorialLetterGlow'));
    final bottleGlow = find.byKey(const ValueKey('tutorialBottleGlow'));

    final bookshelfGlow = find.byKey(const ValueKey('tutorialBookshelfGlow'));

    testWidgets('tutorial未読かつ配達済みならletter Glowだけを表示する', (tester) async {
      await _pumpRoom(
        tester,
        weather: WeatherType.sunny,
        initialReadState: ReadLetterState(
          receivedLetters: {},
          deliveredLetters: const {'2026-08-07': 'tutorial_001'},
        ),
      );

      expect(letterGlow, findsOneWidget);
      expect(bottleGlow, findsNothing);
      expect(bookshelfGlow, findsNothing);
    });

    testWidgets('tutorial到着演出中はGlowを表示せず完了後にletter Glowを開始する', (tester) async {
      await _pumpRoom(tester, letters: [_letter('tutorial_001')]);

      expect(letterGlow, findsNothing);

      await tester.pump(const Duration(seconds: 5));
      await tester.pump();

      expect(letterGlow, findsOneWidget);
      expect(find.byKey(const ValueKey('postArrivalGlow')), findsNothing);
    });

    testWidgets('tutorial既読かつ瓶未確認ならbottle Glowだけを表示する', (tester) async {
      await _pumpRoom(
        tester,
        weather: WeatherType.sunny,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 6)},
        ),
      );

      expect(letterGlow, findsNothing);
      expect(bottleGlow, findsOneWidget);
      expect(bookshelfGlow, findsNothing);
    });

    testWidgets('家具配置済みかつ未完了ならbookshelf Glowだけを表示する', (tester) async {
      await _pumpRoom(
        tester,
        weather: WeatherType.sunny,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 6)},
        ),
        initialPlacedFurnitureIds: const {_deskSurfaceLeftSlotId: 'wooden_mug'},
      );

      expect(letterGlow, findsNothing);
      expect(bottleGlow, findsNothing);
      expect(bookshelfGlow, findsOneWidget);
    });

    testWidgets('bookshelf tutorialから瓶を開く直前も交換家具を維持する', (tester) async {
      const placedFurnitureIds = {
        _windowVaseSlotId: 'blue_violet_flower',
        _floorRugSlotId: 'rectangular_rug',
        _chairSlotId: 'cushioned_chair',
        _deskSurfaceLeftSlotId: 'wooden_mug',
        _windowShelfDecorSlotId: 'small_houseplant',
      };
      final harness = await _pumpRoom(
        tester,
        weather: WeatherType.sunny,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 6)},
          hasOpenedTutorialBottle: true,
        ),
        initialPurchasedFurnitureIds: placedFurnitureIds.values.toSet(),
        initialPlacedFurnitureIds: placedFurnitureIds,
      );

      expect(bookshelfGlow, findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('bottleTapArea')));
      await tester.pump();

      expect(bookshelfGlow, findsNothing);
      expect(
        find.byKey(const ValueKey('roomFurnitureImage-blue_violet_flower')),
        findsOneWidget,
      );
      expect(_initialFlowerImage, findsNothing);
      expect(
        find.byKey(const ValueKey('roomFurnitureImage-rectangular_rug')),
        findsOneWidget,
      );
      expect(_fixedRugImage, findsNothing);
      expect(
        find.byKey(const ValueKey('roomFurnitureImage-cushioned_chair')),
        findsOneWidget,
      );
      expect(_fixedChairImage, findsNothing);
      expect(
        find.byKey(const ValueKey('roomFurnitureImage-wooden_mug')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('roomFurnitureImage-small_houseplant')),
        findsOneWidget,
      );
      expect(
        harness.placedFurnitureProvider.placedFurnitureIds,
        placedFurnitureIds,
      );

      await _pumpRouteTransition(tester);
      expect(find.byType(CatalogPage), findsOneWidget);
    });

    testWidgets('tutorial完了済みならGlowを表示しない', (tester) async {
      await _pumpRoom(
        tester,
        weather: WeatherType.sunny,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 6)},
          hasOpenedTutorialBottle: true,
          tutorialCompleted: true,
        ),
        initialPlacedFurnitureIds: const {_deskSurfaceLeftSlotId: 'wooden_mug'},
      );

      expect(letterGlow, findsNothing);
      expect(bottleGlow, findsNothing);
      expect(bookshelfGlow, findsNothing);
    });

    testWidgets('購入済み未配置なら本棚Glowだけを表示する', (tester) async {
      await _pumpRoom(
        tester,
        weather: WeatherType.sunny,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 6)},
        ),
        initialPurchasedFurnitureIds: const {'wooden_mug'},
      );

      expect(letterGlow, findsNothing);
      expect(bottleGlow, findsNothing);
      expect(bookshelfGlow, findsOneWidget);
    });

    testWidgets('必要Provider未ロードならGlowを表示しない', (tester) async {
      await _pumpRoom(tester, loadCatalogProvider: false);

      expect(letterGlow, findsNothing);
      expect(bottleGlow, findsNothing);
      expect(bookshelfGlow, findsNothing);
    });

    testWidgets('対象がletterからbottleへ変化するとGlowを切り替える', (tester) async {
      final harness = await _pumpRoom(
        tester,
        letters: [_letter('tutorial_001')],
        initialReadState: ReadLetterState(
          receivedLetters: {},
          deliveredLetters: const {'2026-08-07': 'tutorial_001'},
        ),
      );
      expect(letterGlow, findsOneWidget);

      await harness.readLetterProvider.markAsRead(
        'tutorial_001',
        receivedDate: DateTime(2026, 8, 7),
      );
      await tester.pump();

      expect(letterGlow, findsNothing);
      expect(bottleGlow, findsOneWidget);
    });

    testWidgets('対象がbottleからbookshelfへ変化するとGlowを切り替える', (tester) async {
      final harness = await _pumpRoom(
        tester,
        weather: WeatherType.sunny,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 6)},
        ),
      );
      expect(bottleGlow, findsOneWidget);

      await harness.placedFurnitureProvider.place(
        slotId: _deskSurfaceLeftSlotId,
        furnitureId: 'wooden_mug',
        isPurchased: true,
        allowedSlotIds: const [_deskSurfaceLeftSlotId],
      );
      await tester.pump();

      expect(bottleGlow, findsNothing);
      expect(bookshelfGlow, findsOneWidget);
    });

    testWidgets('tutorialCompletedへ変化すると全Glowを停止する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        weather: WeatherType.sunny,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 6)},
        ),
        initialPlacedFurnitureIds: const {_deskSurfaceLeftSlotId: 'wooden_mug'},
      );
      expect(bookshelfGlow, findsOneWidget);

      await harness.readLetterProvider.completeTutorial();
      await tester.pump();

      expect(letterGlow, findsNothing);
      expect(bottleGlow, findsNothing);
      expect(bookshelfGlow, findsNothing);
    });

    testWidgets('GlowはIgnorePointerでtapAreaを遮らない', (tester) async {
      await _pumpRoom(
        tester,
        weather: WeatherType.sunny,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 6)},
        ),
      );

      expect(
        find.descendant(of: bottleGlow, matching: find.byType(IgnorePointer)),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('bottleTapArea')));
      await _pumpRouteTransition(tester);
      expect(find.byType(CatalogPage), findsOneWidget);
    });

    testWidgets('Glow動作中にRoomを破棄してもTicker例外がない', (tester) async {
      await _pumpRoom(
        tester,
        weather: WeatherType.sunny,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 6)},
        ),
      );
      await tester.pump(const Duration(milliseconds: 900));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      expect(tester.takeException(), isNull);
    });

    testWidgets('到着ControllerとGlow Controllerの共存時もTicker leakがない', (
      tester,
    ) async {
      await _pumpRoom(tester, letters: [_letter('tutorial_001')]);
      await tester.pump(const Duration(milliseconds: 4350));
      await tester.pump(const Duration(milliseconds: 300));
      expect(letterGlow, findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      expect(tester.takeException(), isNull);
    });

    testWidgets('Room再生成時も永続状態に対応するGlowだけを表示する', (tester) async {
      await _pumpRoom(
        tester,
        weather: WeatherType.sunny,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 6)},
        ),
      );
      expect(bottleGlow, findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await _pumpRoom(
        tester,
        weather: WeatherType.sunny,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 6)},
        ),
        initialPlacedFurnitureIds: const {_deskSurfaceLeftSlotId: 'wooden_mug'},
      );

      expect(letterGlow, findsNothing);
      expect(bottleGlow, findsNothing);
      expect(bookshelfGlow, findsOneWidget);
    });
  });

  group('Room上のtutorialガイド', () {
    const guideKey = ValueKey('tutorialRoomGuide');

    testWidgets('bottle targetでは瓶ガイドだけを表示する', (tester) async {
      await _pumpRoom(
        tester,
        weather: WeatherType.sunny,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 6)},
        ),
      );

      expect(find.byKey(guideKey), findsOneWidget);
      expect(find.text('瓶を開いてみましょう。'), findsOneWidget);
      expect(find.text('本棚を見てみましょう。'), findsNothing);
    });

    testWidgets('bookshelf targetでは本棚ガイドだけを表示する', (tester) async {
      await _pumpRoom(
        tester,
        weather: WeatherType.sunny,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 6)},
          hasOpenedTutorialBottle: true,
        ),
        initialPlacedFurnitureIds: const {_deskSurfaceLeftSlotId: 'wooden_mug'},
      );

      expect(find.byKey(guideKey), findsOneWidget);
      expect(find.text('本棚を見てみましょう。'), findsOneWidget);
      expect(find.text('瓶を開いてみましょう。'), findsNothing);
    });

    testWidgets('letter targetとtutorial完了後はガイドを表示しない', (tester) async {
      await _pumpRoom(
        tester,
        weather: WeatherType.sunny,
        initialReadState: ReadLetterState(
          receivedLetters: {},
          deliveredLetters: const {'2026-08-07': 'tutorial_001'},
        ),
      );
      expect(find.byKey(guideKey), findsNothing);

      await _pumpRoom(
        tester,
        weather: WeatherType.sunny,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 6)},
          hasOpenedTutorialBottle: true,
          tutorialCompleted: true,
        ),
        initialPlacedFurnitureIds: const {_deskSurfaceLeftSlotId: 'wooden_mug'},
      );
      expect(find.byKey(guideKey), findsNothing);
    });

    testWidgets('ガイドはタップを遮らず瓶確認後に消える', (tester) async {
      await _pumpRoom(
        tester,
        weather: WeatherType.sunny,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 6)},
        ),
      );

      final guideIgnorePointer = find
          .ancestor(
            of: find.byKey(guideKey),
            matching: find.byType(IgnorePointer),
          )
          .first;
      expect(tester.widget<IgnorePointer>(guideIgnorePointer).ignoring, isTrue);
      await tester.tap(find.byKey(const ValueKey('bottleTapArea')));
      await tester.pump();
      expect(find.byKey(guideKey), findsNothing);
      await _pumpRouteTransition(tester);
      expect(find.byType(CatalogPage), findsOneWidget);
    });

    testWidgets('320px・390px・PC幅でガイドがoverflowしない', (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      for (final size in const [
        Size(320, 640),
        Size(390, 700),
        Size(1200, 800),
      ]) {
        tester.view.physicalSize = size;
        await _pumpRoom(
          tester,
          weather: WeatherType.sunny,
          initialReadState: ReadLetterState(
            receivedLetters: {'tutorial_001': DateTime(2026, 8, 6)},
          ),
        );

        expect(find.byKey(guideKey), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
  });

  group('チュートリアルの操作ヒントマーカー', () {
    final letterMarker = find.byKey(const ValueKey('tutorialLetterHintMarker'));
    final bottleMarker = find.byKey(const ValueKey('tutorialBottleHintMarker'));
    final bookshelfMarker = find.byKey(
      const ValueKey('tutorialBookshelfHintMarker'),
    );

    testWidgets('未読tutorial Letterが操作可能ならLetter上にだけ表示する', (tester) async {
      await _pumpRoom(
        tester,
        weather: WeatherType.sunny,
        initialReadState: ReadLetterState(
          receivedLetters: {},
          deliveredLetters: const {'2026-08-07': 'tutorial_001'},
        ),
      );

      expect(letterMarker, findsOneWidget);
      expect(bottleMarker, findsNothing);
    });

    testWidgets('tutorial Letterの到着演出中は表示せず、完了後に表示する', (tester) async {
      await _pumpRoom(tester, letters: [_letter('tutorial_001')]);

      expect(letterMarker, findsNothing);
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      expect(letterMarker, findsOneWidget);
    });

    testWidgets('既読で未確認の瓶が操作可能なら瓶上にだけ表示する', (tester) async {
      await _pumpRoom(
        tester,
        weather: WeatherType.sunny,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 6)},
        ),
      );

      expect(letterMarker, findsNothing);
      expect(bottleMarker, findsOneWidget);
      expect(
        find.descendant(of: bottleMarker, matching: find.byType(IgnorePointer)),
        findsOneWidget,
      );
    });

    testWidgets('瓶をタップするとマーカーを消してCatalogへ遷移する', (tester) async {
      await _pumpRoom(
        tester,
        weather: WeatherType.sunny,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 6)},
        ),
      );

      await tester.tap(find.byKey(const ValueKey('bottleTapArea')));
      await tester.pump();

      expect(bottleMarker, findsNothing);
      await _pumpRouteTransition(tester);
      expect(find.byType(CatalogPage), findsOneWidget);
    });

    testWidgets('tutorial完了後およびポストにはマーカーを表示しない', (tester) async {
      await _pumpRoom(
        tester,
        weather: WeatherType.sunny,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 6)},
          hasOpenedTutorialBottle: true,
          tutorialCompleted: true,
        ),
      );

      expect(letterMarker, findsNothing);
      expect(bottleMarker, findsNothing);
      expect(find.byKey(const ValueKey('postHintMarker')), findsNothing);
    });

    testWidgets('家具配置済みの本棚段階では本棚上にだけ表示する', (tester) async {
      await _pumpRoom(
        tester,
        weather: WeatherType.sunny,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 6)},
          hasOpenedTutorialBottle: true,
        ),
        initialPlacedFurnitureIds: const {_deskSurfaceLeftSlotId: 'wooden_mug'},
      );

      expect(bookshelfMarker, findsOneWidget);
      expect(letterMarker, findsNothing);
      expect(bottleMarker, findsNothing);
    });

    testWidgets('本棚を開くと本棚マーカーが消えtutorialが完了する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        weather: WeatherType.sunny,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 6)},
          hasOpenedTutorialBottle: true,
        ),
        initialPlacedFurnitureIds: const {_deskSurfaceLeftSlotId: 'wooden_mug'},
      );

      await tester.tap(find.byKey(const ValueKey('bookshelfTapArea')));
      await _pumpRouteTransition(tester);

      expect(bookshelfMarker, findsNothing);
      expect(find.text('届いた手紙は、ここからいつでも読み返せます。'), findsOneWidget);

      await tester.tap(find.text('本棚を開く'));
      await _pumpRouteTransition(tester);

      expect(harness.readLetterProvider.tutorialCompleted, isTrue);
      expect(find.byType(BookshelfPage), findsOneWidget);
    });

    testWidgets('390px幅でもLetter上のマーカーがRoom内に収まる', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await _pumpRoom(
        tester,
        weather: WeatherType.sunny,
        initialReadState: ReadLetterState(
          receivedLetters: {},
          deliveredLetters: const {'2026-08-07': 'tutorial_001'},
        ),
      );

      final markerRect = tester.getRect(letterMarker);
      expect(markerRect.left, greaterThanOrEqualTo(0));
      expect(markerRect.right, lessThanOrEqualTo(390));
      expect(markerRect.top, greaterThanOrEqualTo(0));
      expect(tester.takeException(), isNull);
    });
  });

  group('tutorial初読後の手紙から瓶への移動光', () {
    final movingLight = find.byKey(
      const ValueKey('tutorialLetterToBottleMovingLight'),
    );
    final letterGlow = find.byKey(const ValueKey('tutorialLetterGlow'));
    final bottleGlow = find.byKey(const ValueKey('tutorialBottleGlow'));

    Future<_RoomHarness> openUnreadTutorial(WidgetTester tester) async {
      final harness = await _pumpRoom(
        tester,
        letters: [_letter('tutorial_001')],
        initialReadState: ReadLetterState(
          receivedLetters: {},
          deliveredLetters: const {'2026-08-07': 'tutorial_001'},
        ),
      );
      expect(letterGlow, findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('letterTapArea')));
      await pumpUntilLetterPage(tester);
      expect(find.byType(LetterPage), findsOneWidget);
      return harness;
    }

    Future<void> returnToRoom(WidgetTester tester) async {
      await tester.pageBack();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    testWidgets('tutorial初読は30滴を付与して既読保存する', (tester) async {
      final harness = await openUnreadTutorial(tester);

      expect(harness.shizukuProvider.currentShizuku, 60);
      expect(
        harness.readLetterProvider.readLetterIds,
        contains('tutorial_001'),
      );
      expect(movingLight, findsNothing);
    });

    testWidgets('tutorial初読画面からRoomへ戻ると移動光を一度表示する', (tester) async {
      await openUnreadTutorial(tester);
      await returnToRoom(tester);

      expect(movingLight, findsOneWidget);
      expect(letterGlow, findsNothing);
    });

    testWidgets('移動中はbottle Glowを抑止し完了後に表示する', (tester) async {
      await openUnreadTutorial(tester);
      await returnToRoom(tester);

      expect(movingLight, findsOneWidget);
      expect(bottleGlow, findsNothing);
      expect(find.byKey(const ValueKey('tutorialRoomGuide')), findsNothing);

      await tester.pump(const Duration(milliseconds: 1300));
      await tester.pump();

      expect(movingLight, findsNothing);
      expect(bottleGlow, findsOneWidget);
      expect(find.text('瓶を開いてみましょう。'), findsOneWidget);
    });

    testWidgets('tutorial既読再読後は移動光を表示しない', (tester) async {
      await _pumpRoom(
        tester,
        letters: [_letter('tutorial_001')],
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 7)},
          deliveredLetters: const {'2026-08-07': 'tutorial_001'},
        ),
      );

      await tester.tap(find.byKey(const ValueKey('letterTapArea')));
      await pumpUntilLetterPage(tester);
      await returnToRoom(tester);

      expect(movingLight, findsNothing);
      expect(bottleGlow, findsOneWidget);
      expect(find.text('瓶を開いてみましょう。'), findsOneWidget);
    });

    testWidgets('通常手紙の初読後は移動光を表示しない', (tester) async {
      await _pumpRoom(
        tester,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 6)},
          deliveredLetters: const {'2026-08-07': 'letterA'},
        ),
      );

      await tester.tap(find.byKey(const ValueKey('letterTapArea')));
      await pumpUntilLetterPage(tester);
      await returnToRoom(tester);

      expect(movingLight, findsNothing);
    });

    testWidgets('tutorial既読状態でRoomを再生成しても移動光なしでbottle Glowのみ', (tester) async {
      await _pumpRoom(
        tester,
        weather: WeatherType.sunny,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 6)},
        ),
      );

      expect(movingLight, findsNothing);
      expect(bottleGlow, findsOneWidget);
    });

    testWidgets('tutorial未読配達済みでRoomを再生成するとletter Glowのみ', (tester) async {
      await _pumpRoom(
        tester,
        initialReadState: ReadLetterState(
          receivedLetters: {},
          deliveredLetters: const {'2026-08-07': 'tutorial_001'},
        ),
      );

      expect(movingLight, findsNothing);
      expect(letterGlow, findsOneWidget);
      expect(bottleGlow, findsNothing);
    });

    testWidgets('移動中にRoomを破棄してもTicker例外がない', (tester) async {
      await openUnreadTutorial(tester);
      await returnToRoom(tester);
      expect(movingLight, findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      expect(tester.takeException(), isNull);
    });

    testWidgets('移動中のrebuildでアニメーションを最初から再開しない', (tester) async {
      final harness = await openUnreadTutorial(tester);
      await returnToRoom(tester);
      await tester.pump(const Duration(milliseconds: 700));

      await harness.readLetterProvider.load();
      await tester.pump();
      expect(movingLight, findsOneWidget);

      await tester.pump(const Duration(milliseconds: 650));
      await tester.pump();
      expect(movingLight, findsNothing);
      expect(bottleGlow, findsOneWidget);
    });

    testWidgets('到着演出中は手紙を開けずtutorial移動光も開始しない', (tester) async {
      await _pumpRoom(tester, letters: [_letter('tutorial_001')]);

      expect(find.byKey(const ValueKey('letterTapArea')), findsNothing);
      expect(movingLight, findsNothing);
    });

    testWidgets('LetterPage表示中にtutorial完了状態になった場合は移動光を開始しない', (tester) async {
      final harness = await openUnreadTutorial(tester);
      await harness.readLetterProvider.completeTutorial();
      await returnToRoom(tester);

      expect(movingLight, findsNothing);
      expect(bottleGlow, findsNothing);
    });
  });

  group('今日の手紙の配達表示', () {
    testWidgets('Prototypeの通常配達では本文を取得せずletterレイヤーを表示する', (tester) async {
      final harness = await _pumpRoom(tester);
      await _pumpPastFiniteAnimations(tester);

      expect(
        harness.readLetterProvider.deliveredLetterIdOn(DateTime(2026, 8, 7)),
        'letterA',
      );
      expect(find.byKey(const ValueKey('roomLetterLayer')), findsOneWidget);
      expect(harness.letterRepository.summariesCallCount, 1);
      expect(harness.letterRepository.requestedBodyPaths, isEmpty);
      expect(harness.weatherRepository.requestedDates, [
        DateTime(2026, 8, 7),
        DateTime(2026, 8, 6),
      ]);
    });

    testWidgets('配達済み未読なら候補を再選択せずletterレイヤーを表示する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        weather: WeatherType.sunny,
        initialReadState: ReadLetterState(
          receivedLetters: {},
          deliveredLetters: {'2026-08-07': 'letterA'},
        ),
      );

      expect(find.byKey(const ValueKey('roomLetterLayer')), findsOneWidget);
      expect(harness.letterRepository.summariesCallCount, 0);
      expect(harness.weatherRepository.requestedDates, [
        DateTime(2026, 8, 7),
        DateTime(2026, 8, 6),
      ]);
    });

    testWidgets('配達済み既読でも当日はletterレイヤーを表示する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialReadState: ReadLetterState(
          receivedLetters: {'letterA': DateTime(2026, 8, 7)},
          deliveredLetters: {'2026-08-07': 'letterA'},
        ),
      );

      expect(find.byKey(const ValueKey('roomLetterLayer')), findsOneWidget);
      expect(harness.letterRepository.summariesCallCount, 0);
    });

    testWidgets('今日の候補がなければ配達せずletterレイヤーを表示しない', (tester) async {
      final harness = await _pumpRoom(tester, weather: WeatherType.sunny);
      await _pumpPastFiniteAnimations(tester);

      expect(
        harness.readLetterProvider.hasDeliveredLetterOn(DateTime(2026, 8, 7)),
        isFalse,
      );
      expect(find.byKey(const ValueKey('roomLetterLayer')), findsNothing);

      await harness.dateProvider.setDebugDate(DateTime(2026, 8, 7));
      await tester.pump();
      await tester.pump();

      expect(harness.letterRepository.summariesCallCount, 1);
    });

    testWidgets('別日の配達IDだけでは今日のletterレイヤーを表示しない', (tester) async {
      await _pumpRoom(
        tester,
        weather: WeatherType.sunny,
        initialReadState: ReadLetterState(
          receivedLetters: {},
          deliveredLetters: {'2026-08-06': 'letterA'},
        ),
      );
      await _pumpPastFiniteAnimations(tester);

      expect(find.byKey(const ValueKey('roomLetterLayer')), findsNothing);
    });

    testWidgets('必要Providerのロード前は配達処理を開始しない', (tester) async {
      final harness = await _pumpRoom(tester, loadProviders: false);
      await _pumpPastFiniteAnimations(tester);

      expect(harness.letterRepository.summariesCallCount, 0);
      expect(harness.weatherRepository.requestedDates, isEmpty);
      expect(harness.readLetterProvider.deliveredLetters, isEmpty);
      expect(find.byKey(const ValueKey('roomLetterLayer')), findsNothing);
    });

    testWidgets('LetterRepositoryの一時失敗後にtutorial Letterを同日中に1通だけ配達する', (
      tester,
    ) async {
      final harness = await _pumpRoom(
        tester,
        letters: [_letter('tutorial_001'), _letter('letterA')],
        failNextLetterSummariesLoad: true,
      );

      expect(harness.letterRepository.summariesCallCount, 2);
      expect(harness.readLetterProvider.deliveredLetters, {
        '2026-08-07': 'tutorial_001',
      });

      await harness.dateProvider.setDebugDate(DateTime(2026, 8, 7));
      await tester.pump();
      await tester.pump();

      expect(harness.letterRepository.summariesCallCount, 2);
      expect(harness.readLetterProvider.deliveredLetters.length, 1);
    });

    testWidgets('deliver保存の一時失敗後に同日中に再試行し成功後は再配達しない', (tester) async {
      final harness = await _pumpRoom(tester, failNextReadSave: true);

      expect(harness.readLetterRepository.saveCallCount, 2);
      expect(harness.readLetterProvider.deliveredLetters, {
        '2026-08-07': 'letterA',
      });

      await harness.dateProvider.setDebugDate(DateTime(2026, 8, 7));
      await tester.pump();
      await tester.pump();

      expect(harness.readLetterRepository.saveCallCount, 2);
      expect(harness.readLetterProvider.deliveredLetters.length, 1);
    });

    testWidgets('LetterRepository読込中に日付が変わると古い日付へ配達しない', (tester) async {
      final harness = await _pumpRoom(
        tester,
        blockNextLetterSummariesLoad: true,
      );
      expect(harness.letterRepository.summariesCallCount, 1);

      await harness.dateProvider.moveToNextDay();
      await tester.pump();
      harness.letterRepository.completeSummariesLoad();
      await _pumpPastFiniteAnimations(tester);

      expect(
        harness.readLetterProvider.deliveredLetterIdOn(DateTime(2026, 8, 7)),
        isNull,
      );
      expect(
        harness.readLetterProvider.deliveredLetterIdOn(DateTime(2026, 8, 8)),
        'letterA',
      );
    });

    testWidgets('同日でも通常モードへ切り替えると処理中のPrototype配達を破棄する', (tester) async {
      final date = DateTime(2026, 8, 7);
      final harness = await _pumpRoom(
        tester,
        date: date,
        now: () => date,
        blockNextLetterSummariesLoad: true,
      );
      expect(harness.letterRepository.summariesCallCount, 1);

      await harness.dateProvider.setPrototypeMode(false);
      await tester.pump();
      harness.letterRepository.completeSummariesLoad();
      await _pumpPastFiniteAnimations(tester);

      expect(harness.dateProvider.today, date);
      expect(harness.readLetterProvider.deliveredLetters, isEmpty);
      expect(find.byKey(const ValueKey('roomLetterLayer')), findsNothing);
    });

    testWidgets('別の保存の後ろで待機中に通常モードへ切り替えた候補は保存しない', (tester) async {
      final date = DateTime(2026, 8, 7);
      final harness = await _pumpRoom(
        tester,
        date: date,
        now: () => date,
        blockNextLetterSummariesLoad: true,
      );
      final gate = Completer<void>();
      harness.readLetterRepository.nextSaveGate = gate.future;
      final reading = harness.readLetterProvider.markAsRead(
        'oldLetter',
        receivedDate: date,
      );
      await tester.pump();
      harness.letterRepository.completeSummariesLoad();
      await tester.pump();
      expect(harness.readLetterRepository.saveCallCount, 1);

      await harness.dateProvider.setPrototypeMode(false);
      await tester.pump();
      gate.complete();
      expect(await reading, isTrue);
      await _pumpPastFiniteAnimations(tester);

      expect(harness.readLetterRepository.saveCallCount, 1);
      expect(harness.readLetterProvider.deliveredLetters, isEmpty);
      expect(find.byKey(const ValueKey('roomLetterLayer')), findsNothing);
    });

    testWidgets('保存開始後に同日でモードを切り替えると履歴だけを反映する', (tester) async {
      final date = DateTime(2026, 8, 7);
      final gate = Completer<void>();
      final harness = await _pumpRoom(
        tester,
        date: date,
        now: () => date,
        nextReadSaveGate: gate.future,
      );
      expect(harness.readLetterRepository.saveCallCount, 1);
      expect(harness.readLetterProvider.deliveredLetters, isEmpty);

      await harness.dateProvider.setPrototypeMode(false);
      await tester.pump();
      gate.complete();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(harness.readLetterRepository.saveCallCount, 1);
      expect(harness.readLetterProvider.deliveredLetterIdOn(date), 'letterA');
      expect(find.byKey(const ValueKey('postArrivalGlow')), findsNothing);
      expect(find.byKey(const ValueKey('letterTapArea')), findsOneWidget);
    });

    testWidgets('連続で日付を進めると進行中の保存と最新日の候補だけを反映する', (tester) async {
      final gate = Completer<void>();
      final harness = await _pumpRoom(tester, nextReadSaveGate: gate.future);
      expect(harness.readLetterRepository.saveCallCount, 1);
      await harness.dateProvider.moveToNextDay();
      await tester.pump();
      expect(harness.letterRepository.summariesCallCount, 2);
      await harness.dateProvider.moveToNextDay();
      await tester.pump();
      expect(harness.letterRepository.summariesCallCount, 3);

      gate.complete();
      await tester.pump();
      await tester.pump();
      await _pumpPastFiniteAnimations(tester);

      expect(harness.readLetterRepository.saveCallCount, 2);
      expect(harness.readLetterProvider.deliveredLetters, {
        '2026-08-07': 'letterA',
        '2026-08-09': 'letterB',
      });
      expect(harness.letterRepository.requestedBodyPaths, isEmpty);
    });

    testWidgets('同日の再buildでは2通目を選択しない', (tester) async {
      final harness = await _pumpRoom(tester);
      await _pumpPastFiniteAnimations(tester);
      expect(harness.letterRepository.summariesCallCount, 1);

      await tester.pump();
      await tester.pump();

      expect(harness.letterRepository.summariesCallCount, 1);
      expect(
        harness.readLetterProvider.deliveredLetterIdOn(DateTime(2026, 8, 7)),
        'letterA',
      );
    });
  });

  group('通常手紙の翌日配達と天候再試行', () {
    testWidgets('日付が翌日に変わると翌日の手紙を配達して前日の配達IDを維持する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialReadState: ReadLetterState(
          receivedLetters: {'letterA': DateTime(2026, 8, 7)},
          deliveredLetters: {'2026-08-07': 'letterA'},
        ),
      );

      await harness.dateProvider.moveToNextDay();
      await _pumpPastFiniteAnimations(tester);

      expect(
        harness.readLetterProvider.deliveredLetterIdOn(DateTime(2026, 8, 7)),
        'letterA',
      );
      expect(
        harness.readLetterProvider.deliveredLetterIdOn(DateTime(2026, 8, 8)),
        'letterB',
      );
      expect(harness.weatherRepository.requestedDates, [
        DateTime(2026, 8, 7),
        DateTime(2026, 8, 6),
        DateTime(2026, 8, 8),
        DateTime(2026, 8, 7),
      ]);
    });

    testWidgets('前日に配達済みの未読Letterは再配達せず次の候補を配達する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialReadState: ReadLetterState(
          receivedLetters: {},
          deliveredLetters: {'2026-08-07': 'letterA'},
        ),
      );

      await harness.dateProvider.moveToNextDay();
      await _pumpPastFiniteAnimations(tester);

      expect(harness.readLetterProvider.readLetterIds, isEmpty);
      expect(
        harness.readLetterProvider.deliveredLetterIdOn(DateTime(2026, 8, 8)),
        'letterB',
      );
    });

    testWidgets('既読と配達済み未読を除外して次の候補を選ぶ', (tester) async {
      final harness = await _pumpRoom(
        tester,
        letters: [_letter('letterA'), _letter('letterB'), _letter('letterC')],
        initialReadState: ReadLetterState(
          receivedLetters: {'letterA': DateTime(2026, 8, 6)},
          deliveredLetters: {'2026-08-07': 'letterB'},
        ),
      );

      await harness.dateProvider.moveToNextDay();
      await _pumpPastFiniteAnimations(tester);

      expect(
        harness.readLetterProvider.deliveredLetterIdOn(DateTime(2026, 8, 8)),
        'letterC',
      );
    });

    testWidgets('対象季節の既読・配達済み候補を使い切ったら配達しない', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialReadState: ReadLetterState(
          receivedLetters: {'letterA': DateTime(2026, 8, 6)},
          deliveredLetters: {'2026-08-07': 'letterB'},
        ),
      );

      await harness.dateProvider.moveToNextDay();
      await _pumpPastFiniteAnimations(tester);

      expect(
        harness.readLetterProvider.deliveredLetterIdOn(DateTime(2026, 8, 8)),
        isNull,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('通常配達の天候ロードが一度失敗すると750ms後に一度だけ再試行する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 6)},
        ),
        weatherLoadFailureCount: 1,
      );

      expect(harness.weatherRepository.requestedDates, [DateTime(2026, 8, 7)]);
      expect(harness.readLetterProvider.deliveredLetters, isEmpty);

      await tester.pump(const Duration(milliseconds: 750));
      await tester.pump();

      expect(harness.weatherRepository.requestedDates, [
        DateTime(2026, 8, 7),
        DateTime(2026, 8, 7),
        DateTime(2026, 8, 6),
      ]);
      expect(
        harness.readLetterProvider.deliveredLetterIdOn(DateTime(2026, 8, 7)),
        'letterA',
      );
    });

    testWidgets('通常配達の天候ロードが二度失敗しても三度目は自動実行しない', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 6)},
        ),
        weatherLoadFailureCount: 2,
      );

      await tester.pump(const Duration(milliseconds: 750));
      await tester.pump(const Duration(seconds: 2));

      expect(harness.weatherRepository.requestedDates, [
        DateTime(2026, 8, 7),
        DateTime(2026, 8, 7),
      ]);
      expect(harness.readLetterProvider.deliveredLetters, isEmpty);
    });

    testWidgets('天候再試行待機中に日付が変わると古い日付へ配達しない', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 6)},
        ),
        weatherLoadFailureCount: 1,
      );

      await harness.dateProvider.moveToNextDay();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 750));
      await tester.pump();

      expect(
        harness.readLetterProvider.deliveredLetterIdOn(DateTime(2026, 8, 7)),
        isNull,
      );
      expect(
        harness.readLetterProvider.deliveredLetterIdOn(DateTime(2026, 8, 8)),
        'letterA',
      );
    });
  });

  group('今日の手紙を開く', () {
    testWidgets('未配達時はletterTapAreaが存在しない', (tester) async {
      await _pumpRoom(tester, weather: WeatherType.sunny);
      await _pumpPastFiniteAnimations(tester);

      expect(find.byKey(const ValueKey('letterTapArea')), findsNothing);
    });

    testWidgets('配達済み未読の確定IDを開いて初回だけ報酬と既読を保存する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialReadState: ReadLetterState(
          receivedLetters: {},
          deliveredLetters: {'2026-08-07': 'letterB'},
        ),
      );

      expect(find.byKey(const ValueKey('letterTapArea')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('letterTapArea')));
      await pumpUntilLetterPage(tester);

      expect(find.byType(LetterPage), findsOneWidget);
      expect(find.text('letterB'), findsWidgets);
      expect(find.text('雫を10滴受け取りました'), findsOneWidget);
      expect(harness.shizukuProvider.currentShizuku, 40);
      expect(harness.shizukuProvider.rewardedLetterIds, {'letterB'});
      expect(harness.readLetterProvider.readLetterIds, {'letterB'});
      expect(
        harness.readLetterProvider.receivedDateFor('letterB'),
        DateTime(2026, 8, 7),
      );
      expect(harness.letterRepository.summariesCallCount, 1);
      expect(harness.letterRepository.requestedBodyPaths, [
        'assets/letters/letterB.md',
      ]);
      expect(harness.weatherRepository.requestedDates, [
        DateTime(2026, 8, 7),
        DateTime(2026, 8, 6),
      ]);

      await tester.pageBack();
      await _pumpPastFiniteAnimations(tester);
      expect(find.byKey(const ValueKey('roomLetterLayer')), findsOneWidget);
      expect(find.byKey(const ValueKey('letterTapArea')), findsOneWidget);
    });

    testWidgets('既読状態では報酬と既読保存なしで同じ手紙を再読できる', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialReadState: ReadLetterState(
          receivedLetters: {'letterB': DateTime(2026, 8, 7)},
          deliveredLetters: {'2026-08-07': 'letterB'},
        ),
        initialShizukuState: const ShizukuState(
          currentShizuku: 40,
          rewardedLetterIds: {'letterB'},
        ),
      );

      await tester.tap(find.byKey(const ValueKey('letterTapArea')));
      await pumpUntilLetterPage(tester);
      expect(find.text('letterB'), findsWidgets);
      expect(find.byKey(const ValueKey('dropRewardFeedback')), findsNothing);
      await tester.pageBack();
      await _pumpPastFiniteAnimations(tester);
      await _tapLetter(tester);

      expect(find.text('letterB'), findsWidgets);
      expect(harness.shizukuProvider.currentShizuku, 40);
      expect(harness.shizukuRepository.saveCallCount, 0);
      expect(harness.readLetterRepository.saveCallCount, 0);
      expect(harness.letterRepository.summariesCallCount, 2);
    });

    testWidgets('未読でも報酬済みのLetterではfeedbackを表示しない', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialReadState: ReadLetterState(
          receivedLetters: {},
          deliveredLetters: {'2026-08-07': 'letterB'},
        ),
        initialShizukuState: const ShizukuState(
          currentShizuku: 40,
          rewardedLetterIds: {'letterB'},
        ),
      );

      await tester.tap(find.byKey(const ValueKey('letterTapArea')));
      await pumpUntilLetterPage(tester);

      expect(find.byType(LetterPage), findsOneWidget);
      expect(find.byKey(const ValueKey('dropRewardFeedback')), findsNothing);
      expect(harness.shizukuProvider.currentShizuku, 40);
      expect(harness.shizukuRepository.saveCallCount, 0);
      expect(harness.shizukuProvider.rewardedLetterIds, {'letterB'});
    });

    testWidgets('連続タップでも報酬・既読保存・画面pushを一度だけ行う', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialReadState: ReadLetterState(
          receivedLetters: {},
          deliveredLetters: {'2026-08-07': 'letterA'},
        ),
      );
      final bodyLoad = Completer<void>();
      harness.letterRepository.bodyLoadBlock = bodyLoad.future;

      await tester.tap(find.byKey(const ValueKey('letterTapArea')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('letterTapArea')));
      await tester.pump();
      expect(harness.letterRepository.summariesCallCount, 1);
      expect(harness.letterRepository.requestedBodyPaths, hasLength(1));

      bodyLoad.complete();
      await _pumpPastFiniteAnimations(tester);

      expect(find.byType(LetterPage), findsOneWidget);
      expect(harness.shizukuRepository.saveCallCount, 1);
      expect(harness.readLetterRepository.saveCallCount, 1);
    });

    testWidgets('Providerロード前はletterTapAreaを表示せず副作用を起こさない', (tester) async {
      final harness = await _pumpRoom(tester, loadProviders: false);

      expect(find.byKey(const ValueKey('letterTapArea')), findsNothing);
      expect(harness.letterRepository.summariesCallCount, 0);
      expect(harness.shizukuRepository.saveCallCount, 0);
      expect(harness.readLetterRepository.saveCallCount, 0);
    });

    testWidgets('Shizuku未ロードでも最初のタップを保持してロード後に手紙を開く', (tester) async {
      final harness = await _pumpRoom(
        tester,
        loadShizukuProvider: false,
        blockNextShizukuLoad: true,
        initialReadState: ReadLetterState(
          receivedLetters: {},
          deliveredLetters: {'2026-08-07': 'letterA'},
        ),
      );

      expect(find.byKey(const ValueKey('letterTapArea')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('letterTapArea')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('letterTapArea')));
      await tester.pump();

      expect(harness.shizukuRepository.loadCallCount, 1);
      expect(harness.letterRepository.summariesCallCount, 0);

      harness.shizukuRepository.completeLoad();
      await _pumpPastFiniteAnimations(tester);

      expect(find.byType(LetterPage), findsOneWidget);
      expect(harness.shizukuRepository.saveCallCount, 1);
      expect(harness.readLetterRepository.saveCallCount, 1);
      expect(harness.letterRepository.summariesCallCount, 1);
    });

    testWidgets('Shizukuロード失敗後は状態を変えず再タップで再試行できる', (tester) async {
      final harness = await _pumpRoom(
        tester,
        loadShizukuProvider: false,
        failNextShizukuLoad: true,
        initialReadState: ReadLetterState(
          receivedLetters: {},
          deliveredLetters: {'2026-08-07': 'letterA'},
        ),
      );

      await tester.tap(find.byKey(const ValueKey('letterTapArea')));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.byType(LetterPage), findsNothing);
      expect(harness.shizukuRepository.saveCallCount, 0);
      expect(harness.readLetterRepository.saveCallCount, 0);

      await tester.tap(find.byKey(const ValueKey('letterTapArea')));
      await _pumpPastFiniteAnimations(tester);

      expect(harness.shizukuRepository.loadCallCount, 2);
      expect(find.byType(LetterPage), findsOneWidget);
    });

    testWidgets('Shizukuロード待機中に日付が変わったら古い手紙を開かない', (tester) async {
      final harness = await _pumpRoom(
        tester,
        loadShizukuProvider: false,
        blockNextShizukuLoad: true,
        weather: null,
        initialReadState: ReadLetterState(
          receivedLetters: {},
          deliveredLetters: {'2026-08-07': 'letterA'},
        ),
      );

      await tester.tap(find.byKey(const ValueKey('letterTapArea')));
      await tester.pump();
      await harness.dateProvider.setDebugDate(DateTime(2026, 8, 8));
      await tester.pump();
      harness.shizukuRepository.completeLoad();
      await _pumpPastFiniteAnimations(tester);

      expect(find.byType(LetterPage), findsNothing);
      expect(harness.shizukuRepository.saveCallCount, 0);
      expect(harness.readLetterRepository.saveCallCount, 0);
    });

    testWidgets('Shizukuロード待機中に配達IDが変わったら古い手紙を開かない', (tester) async {
      final harness = await _pumpRoom(
        tester,
        loadShizukuProvider: false,
        blockNextShizukuLoad: true,
        initialReadState: ReadLetterState(
          receivedLetters: {},
          deliveredLetters: {'2026-08-07': 'letterA'},
        ),
      );

      await tester.tap(find.byKey(const ValueKey('letterTapArea')));
      await tester.pump();
      harness.readLetterRepository.state = ReadLetterState(
        receivedLetters: {},
        deliveredLetters: {'2026-08-07': 'letterB'},
      );
      await harness.readLetterProvider.load();
      harness.shizukuRepository.completeLoad();
      await _pumpPastFiniteAnimations(tester);

      expect(find.byType(LetterPage), findsNothing);
      expect(harness.shizukuRepository.saveCallCount, 0);
      expect(harness.readLetterRepository.saveCallCount, 0);
    });

    testWidgets('本文取得中に当日の配達IDが変わったら古い手紙を開かない', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialReadState: ReadLetterState(
          receivedLetters: {},
          deliveredLetters: {'2026-08-07': 'letterA'},
        ),
      );
      final bodyLoad = Completer<void>();
      harness.letterRepository.bodyLoadBlock = bodyLoad.future;

      await tester.tap(find.byKey(const ValueKey('letterTapArea')));
      await tester.pump();
      expect(harness.letterRepository.requestedBodyPaths, [
        'assets/letters/letterA.md',
      ]);

      harness.readLetterRepository.state = ReadLetterState(
        receivedLetters: {},
        deliveredLetters: {'2026-08-07': 'letterB'},
      );
      await harness.readLetterProvider.load();
      bodyLoad.complete();
      await _pumpPastFiniteAnimations(tester);

      expect(find.byType(LetterPage), findsNothing);
      expect(harness.shizukuRepository.saveCallCount, 0);
      expect(harness.readLetterRepository.saveCallCount, 0);

      await _tapLetter(tester);
      expect(find.text('letterB'), findsWidgets);
    });

    testWidgets('既読手紙もShizuku未ロード時の最初のタップで再読できる', (tester) async {
      final harness = await _pumpRoom(
        tester,
        loadShizukuProvider: false,
        blockNextShizukuLoad: true,
        initialReadState: ReadLetterState(
          receivedLetters: {'letterA': DateTime(2026, 8, 7)},
          deliveredLetters: {'2026-08-07': 'letterA'},
        ),
      );

      await tester.tap(find.byKey(const ValueKey('letterTapArea')));
      await tester.pump();
      harness.shizukuRepository.completeLoad();
      await _pumpPastFiniteAnimations(tester);

      expect(find.byType(LetterPage), findsOneWidget);
      expect(harness.shizukuRepository.saveCallCount, 0);
      expect(harness.readLetterRepository.saveCallCount, 0);
    });

    testWidgets('既読保存失敗時は遷移せず配達済み表示を維持する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        failNextReadSave: true,
        initialReadState: ReadLetterState(
          receivedLetters: {},
          deliveredLetters: {'2026-08-07': 'letterA'},
        ),
      );

      await _tapLetter(tester);

      expect(find.byType(LetterPage), findsNothing);
      expect(harness.shizukuProvider.currentShizuku, 40);
      expect(harness.readLetterProvider.readLetterIds, isEmpty);
      expect(
        harness.readLetterProvider.deliveredLetterIdOn(DateTime(2026, 8, 7)),
        'letterA',
      );
      expect(find.byKey(const ValueKey('letterTapArea')), findsOneWidget);

      await _tapLetter(tester);

      expect(find.byType(LetterPage), findsOneWidget);
      expect(harness.shizukuProvider.currentShizuku, 40);
      expect(harness.shizukuRepository.saveCallCount, 1);
      expect(harness.readLetterProvider.readLetterIds, {'letterA'});
    });

    testWidgets('報酬保存失敗時は既読保存と遷移を行わない', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialReadState: ReadLetterState(
          receivedLetters: {},
          deliveredLetters: {'2026-08-07': 'letterA'},
        ),
      );
      harness.shizukuRepository.failNextSave = true;

      await _tapLetter(tester);

      expect(find.byType(LetterPage), findsNothing);
      expect(harness.shizukuProvider.currentShizuku, 30);
      expect(harness.readLetterProvider.readLetterIds, isEmpty);
      expect(harness.readLetterRepository.saveCallCount, 0);
      expect(find.byKey(const ValueKey('letterTapArea')), findsOneWidget);
    });

    testWidgets('不正な当日deliveredLetterIdでも配達状態を壊さず副作用を起こさない', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialReadState: ReadLetterState(
          receivedLetters: {},
          deliveredLetters: {'2026-08-07': 'missing_letter'},
        ),
      );

      await tester.tap(find.byKey(const ValueKey('letterTapArea')));
      await _pumpPastFiniteAnimations(tester);

      expect(tester.takeException(), isNull);
      expect(find.byType(LetterPage), findsNothing);
      expect(harness.shizukuRepository.saveCallCount, 0);
      expect(harness.readLetterRepository.saveCallCount, 0);
      expect(harness.letterRepository.requestedBodyPaths, isEmpty);
      expect(
        harness.readLetterProvider.deliveredLetterIdOn(DateTime(2026, 8, 7)),
        'missing_letter',
      );
      expect(find.byKey(const ValueKey('roomLetterLayer')), findsOneWidget);
    });

    testWidgets('本文取得失敗では既読・雫・配達IDを維持し次回タップで再試行できる', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialReadState: ReadLetterState(
          receivedLetters: {},
          deliveredLetters: {'2026-08-07': 'letterB'},
        ),
      );
      harness.letterRepository.failNextBodyLoad = true;

      await tester.tap(find.byKey(const ValueKey('letterTapArea')));
      await _pumpPastFiniteAnimations(tester);

      expect(find.byType(LetterPage), findsNothing);
      expect(find.byKey(const ValueKey('letterTapArea')), findsOneWidget);
      expect(harness.shizukuRepository.saveCallCount, 0);
      expect(harness.shizukuProvider.rewardedLetterIds, isEmpty);
      expect(harness.readLetterRepository.saveCallCount, 0);
      expect(harness.readLetterProvider.readLetterIds, isEmpty);
      expect(
        harness.readLetterProvider.deliveredLetterIdOn(DateTime(2026, 8, 7)),
        'letterB',
      );

      await _tapLetter(tester);

      expect(find.byType(LetterPage), findsOneWidget);
      expect(find.text('letterB'), findsWidgets);
      expect(harness.letterRepository.summariesCallCount, 2);
      expect(harness.letterRepository.requestedBodyPaths, [
        'assets/letters/letterB.md',
        'assets/letters/letterB.md',
      ]);
      expect(harness.shizukuProvider.rewardedLetterIds, {'letterB'});
      expect(harness.readLetterProvider.readLetterIds, {'letterB'});
    });

    testWidgets('確定済み手紙の閲覧では天候を再ロードせず候補を再選択しない', (tester) async {
      final harness = await _pumpRoom(
        tester,
        letters: [_letter('letterA'), _letter('letterB')],
        initialReadState: ReadLetterState(
          receivedLetters: {},
          deliveredLetters: {'2026-08-07': 'letterB'},
        ),
      );

      await _tapLetter(tester);

      expect(find.text('letterB'), findsWidgets);
      expect(harness.weatherRepository.requestedDates, [
        DateTime(2026, 8, 7),
        DateTime(2026, 8, 6),
      ]);
      expect(
        harness.readLetterProvider.deliveredLetterIdOn(DateTime(2026, 8, 7)),
        'letterB',
      );
      expect(harness.letterRepository.summariesCallCount, 1);
    });
  });

  group('Roomオブジェクトからの画面遷移', () {
    testWidgets('tutorial初回瓶タップで確認済みを保存しCatalogガイドを表示する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 7)},
          deliveredLetters: const {'2026-08-07': 'tutorial_001'},
        ),
      );

      await tester.tap(find.byKey(const ValueKey('bottleTapArea')));
      await _pumpRouteTransition(tester);

      expect(harness.readLetterProvider.hasOpenedTutorialBottle, isTrue);
      expect(harness.readLetterRepository.saveCallCount, 1);
      expect(find.byType(CatalogPage), findsOneWidget);
      expect(find.text('集めた雫で、好きなときに家具を迎えられます。'), findsOneWidget);
    });

    testWidgets('購入済み家具があるtutorial状態ではガイドを表示しない', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialPurchasedFurnitureIds: const {'wooden_mug'},
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 7)},
          deliveredLetters: const {'2026-08-07': 'tutorial_001'},
        ),
      );

      await tester.tap(find.byKey(const ValueKey('bottleTapArea')));
      await _pumpRouteTransition(tester);

      expect(harness.readLetterProvider.hasOpenedTutorialBottle, isFalse);
      expect(find.text('集めた雫で、好きなときに家具を迎えられます。'), findsNothing);
    });

    testWidgets('tutorial完了済みではCatalogガイドを表示しない', (tester) async {
      await _pumpRoom(
        tester,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 7)},
          deliveredLetters: const {'2026-08-07': 'tutorial_001'},
          tutorialCompleted: true,
        ),
      );

      await tester.tap(find.byKey(const ValueKey('bottleTapArea')));
      await _pumpRouteTransition(tester);

      expect(find.text('集めた雫で、好きなときに家具を迎えられます。'), findsNothing);
    });

    testWidgets('通常プレイの瓶タップではCatalogガイドを表示しない', (tester) async {
      await _pumpRoom(tester);

      await tester.tap(find.byKey(const ValueKey('bottleTapArea')));
      await _pumpRouteTransition(tester);

      expect(find.text('集めた雫で、好きなときに家具を迎えられます。'), findsNothing);
    });

    testWidgets('未購入で初回目録から戻ると本棚誘導・完了できる', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 7)},
          deliveredLetters: const {'2026-08-07': 'tutorial_001'},
        ),
      );
      expect(find.byKey(const ValueKey('tutorialBottleGlow')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('bottleTapArea')));
      await _pumpRouteTransition(tester);
      await tester.tap(
        find
            .byKey(const ValueKey('catalogTutorialGuideContinue'))
            .hitTestable(),
      );
      await _pumpRouteTransition(tester);
      expect(find.byType(CatalogPage), findsOneWidget);
      await tester.pageBack();
      await _pumpRouteTransition(tester);

      expect(find.byType(CatalogPage), findsNothing);
      expect(
        find.byKey(const ValueKey('bottleTapArea')).hitTestable(),
        findsOneWidget,
      );
      expect(harness.catalogProvider.purchasedFurnitureIds, isEmpty);
      expect(harness.shizukuProvider.currentShizuku, 30);
      expect(harness.readLetterProvider.hasOpenedTutorialBottle, isTrue);
      expect(find.byKey(const ValueKey('tutorialBottleGlow')), findsNothing);
      const moveKey = ValueKey('tutorialBottleToBookshelfMovingLight');
      const glowKey = ValueKey('tutorialBookshelfGlow');
      expect(find.byKey(moveKey), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1400));
      await tester.pump();
      expect(find.byKey(moveKey), findsNothing);
      expect(find.byKey(glowKey), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('bottleTapArea')));
      await _pumpRouteTransition(tester);
      await tester.pageBack();
      await _pumpRouteTransition(tester);
      expect(find.byKey(moveKey), findsNothing);
      expect(find.byKey(glowKey), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('bookshelfTapArea')));
      await _pumpRouteTransition(tester);
      await tester.tap(find.text('本棚を開く'));
      await _pumpRouteTransition(tester);
      expect(harness.readLetterProvider.tutorialCompleted, isTrue);
      expect(harness.catalogProvider.purchasedFurnitureIds, isEmpty);
      expect(harness.placedFurnitureProvider.placedFurnitureIds, isEmpty);
      expect(find.byType(BookshelfPage), findsOneWidget);
      expect(harness.shizukuProvider.currentShizuku, 30);
      expect(harness.readLetterRepository.state.tutorialCompleted, isTrue);
    });

    testWidgets('瓶確認済み状態でRoomを再生成しても瓶Glowと移動光を表示しない', (tester) async {
      await _pumpRoom(
        tester,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 7)},
          deliveredLetters: const {'2026-08-07': 'tutorial_001'},
          hasOpenedTutorialBottle: true,
        ),
      );

      expect(find.byKey(const ValueKey('tutorialBottleGlow')), findsNothing);
      expect(
        find.byKey(const ValueKey('tutorialLetterToBottleMovingLight')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('tutorialBottleToBookshelfMovingLight')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('tutorialBookshelfGlow')),
        findsOneWidget,
      );
    });

    for (final action in ['cancelPurchase', 'cancelPlacement', 'place']) {
      testWidgets('初回目録の購入・配置結果に関係なく本棚へ進む: $action', (tester) async {
        final buy = action != 'cancelPurchase';
        final place = action == 'place';
        // Read the real catalog assets outside the fake clock.
        await tester.runAsync(() async {
          for (final asset in [
            'assets/data/furniture.yaml',
            'assets/data/placement_slots.yaml',
          ]) {
            rootBundle.evict(asset);
            await rootBundle.loadString(asset);
          }
        });
        final harness = await _pumpRoom(
          tester,
          initialReadState: ReadLetterState(
            receivedLetters: {'tutorial_001': DateTime(2026, 8, 7)},
            deliveredLetters: const {'2026-08-07': 'tutorial_001'},
          ),
        );
        await tester.tap(find.byKey(const ValueKey('bottleTapArea')));
        await _pumpRouteTransition(tester);
        await tester.tap(
          find.byKey(const ValueKey('catalogTutorialGuideContinue')),
        );
        await _pumpRouteTransition(tester);
        final row = find.byKey(
          const ValueKey('catalogFurnitureRow-wooden_mug'),
        );
        for (var i = 0; i < 20 && row.evaluate().isEmpty; i++) {
          await tester.runAsync(() async {
            await Future<void>.delayed(const Duration(milliseconds: 20));
          });
          await tester.pump();
        }
        expect(
          row,
          findsOneWidget,
          reason: find
              .byType(Text)
              .evaluate()
              .map((element) => (element.widget as Text).data)
              .join(' | '),
        );
        await tester.ensureVisible(row);
        await tester.tap(row);
        await _pumpRouteTransition(tester);
        await tester.tap(find.text(buy ? '迎える' : 'やめる'));
        await _pumpRouteTransition(tester);
        if (buy) {
          for (
            var i = 0;
            i < 20 && find.text('キャンセル').evaluate().isEmpty;
            i++
          ) {
            await tester.runAsync(() async {
              await Future<void>.delayed(const Duration(milliseconds: 20));
            });
            await tester.pump();
          }
          await _pumpRouteTransition(tester);
          expect(find.text('どこに置きますか？'), findsOneWidget);
          await tester.tap(
            place
                ? find.byKey(
                    const ValueKey('placementOption-$_deskSurfaceLeftSlotId'),
                  )
                : find.text('キャンセル'),
          );
          await _pumpRouteTransition(tester);
        }
        expect(harness.catalogProvider.isPurchased('wooden_mug'), buy);
        expect(harness.shizukuProvider.currentShizuku, buy ? 0 : 30);
        expect(
          harness.placedFurnitureProvider.placedFurnitureIds,
          place ? {_deskSurfaceLeftSlotId: 'wooden_mug'} : isEmpty,
        );
        if (!place) {
          await tester.pageBack();
          await _pumpRouteTransition(tester);
        }
        expect(find.byType(CatalogPage), findsNothing);
        expect(
          find.byKey(const ValueKey('tutorialBottleToBookshelfMovingLight')),
          findsOneWidget,
        );
        await tester.pump(const Duration(milliseconds: 1400));
        await tester.pump();
        expect(
          find.byKey(const ValueKey('tutorialBookshelfGlow')),
          findsOneWidget,
        );
      });
    }

    testWidgets('瓶確認保存失敗時はRoom状態を維持して再試行できる', (tester) async {
      final harness = await _pumpRoom(
        tester,
        failNextReadSave: true,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 7)},
          deliveredLetters: const {'2026-08-07': 'tutorial_001'},
        ),
      );

      await tester.tap(find.byKey(const ValueKey('bottleTapArea')));
      await tester.pump();

      expect(find.byType(CatalogPage), findsNothing);
      expect(harness.readLetterProvider.hasOpenedTutorialBottle, isFalse);
      expect(find.byKey(const ValueKey('tutorialBottleGlow')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('bottleTapArea')));
      await _pumpRouteTransition(tester);
      expect(find.byType(CatalogPage), findsOneWidget);
      expect(harness.readLetterProvider.hasOpenedTutorialBottle, isTrue);
    });

    testWidgets('瓶と本棚の透明タップ領域が存在する', (tester) async {
      await _pumpRoom(tester);

      expect(find.byKey(const ValueKey('bottleTapArea')), findsOneWidget);
      expect(find.byKey(const ValueKey('bookshelfTapArea')), findsOneWidget);

      final bottleSize = tester.getSize(
        find.byKey(const ValueKey('bottleTapArea')),
      );
      expect(bottleSize.width, greaterThan(50));
      expect(bottleSize.height, greaterThan(bottleSize.width));
    });

    testWidgets('通常時のpostタップでコンテキストメッセージを表示する', (tester) async {
      await _pumpRoom(
        tester,
        initialReadState: ReadLetterState(
          receivedLetters: const {},
          deliveredLetters: const {'2026-08-07': 'letterA'},
        ),
      );

      await tester.tap(find.byKey(const ValueKey('postTapArea')));
      await tester.pump();

      expect(find.text('ポストは、雨の中で静かに佇んでいます。'), findsOneWidget);
    });

    testWidgets('postの連打で同じメッセージをQueueへ蓄積しない', (tester) async {
      await _pumpRoom(
        tester,
        initialReadState: ReadLetterState(
          receivedLetters: const {},
          deliveredLetters: const {'2026-08-07': 'letterA'},
        ),
      );

      for (var i = 0; i < 5; i++) {
        await tester.tap(find.byKey(const ValueKey('postTapArea')));
        await tester.pump();
      }

      expect(find.text('ポストは、雨の中で静かに佇んでいます。'), findsOneWidget);

      await _pumpPastFiniteAnimations(tester);

      expect(find.text('ポストは、雨の中で静かに佇んでいます。'), findsNothing);
    });

    testWidgets('瓶タップでCatalogPageを開く', (tester) async {
      await _pumpRoom(tester);

      await tester.tap(find.byKey(const ValueKey('bottleTapArea')));
      await _pumpRouteTransition(tester);

      expect(find.byType(CatalogPage), findsOneWidget);
    });

    testWidgets('本棚タップでBookshelfPageを開く', (tester) async {
      await _pumpRoom(tester);

      await tester.tap(find.byKey(const ValueKey('bookshelfTapArea')));
      await _pumpRouteTransition(tester);

      expect(find.byType(BookshelfPage), findsOneWidget);
    });

    testWidgets('瓶の連続タップでCatalogPageを複数pushしない', (tester) async {
      await _pumpRoom(tester);

      final detector = tester.widget<GestureDetector>(
        find.byKey(const ValueKey('bottleTapArea')),
      );
      detector.onTap!();
      detector.onTap!();
      await _pumpRouteTransition(tester);

      expect(find.byType(CatalogPage), findsOneWidget);
    });

    testWidgets('本棚の連続タップでBookshelfPageを複数pushしない', (tester) async {
      await _pumpRoom(tester);

      final detector = tester.widget<GestureDetector>(
        find.byKey(const ValueKey('bookshelfTapArea')),
      );
      detector.onTap!();
      detector.onTap!();
      await _pumpRouteTransition(tester);

      expect(find.byType(BookshelfPage), findsOneWidget);
    });

    testWidgets('瓶遷移開始後の本棚タップで別画面を重ねない', (tester) async {
      await _pumpRoom(tester);

      final bottleDetector = tester.widget<GestureDetector>(
        find.byKey(const ValueKey('bottleTapArea')),
      );
      final bookshelfDetector = tester.widget<GestureDetector>(
        find.byKey(const ValueKey('bookshelfTapArea')),
      );
      bottleDetector.onTap!();
      bookshelfDetector.onTap!();
      await _pumpRouteTransition(tester);

      expect(find.byType(CatalogPage), findsOneWidget);
      expect(find.byType(BookshelfPage), findsNothing);
    });

    testWidgets('本棚遷移開始後の瓶タップで別画面を重ねない', (tester) async {
      await _pumpRoom(tester);

      final bookshelfDetector = tester.widget<GestureDetector>(
        find.byKey(const ValueKey('bookshelfTapArea')),
      );
      final bottleDetector = tester.widget<GestureDetector>(
        find.byKey(const ValueKey('bottleTapArea')),
      );
      bookshelfDetector.onTap!();
      bottleDetector.onTap!();
      await _pumpRouteTransition(tester);

      expect(find.byType(BookshelfPage), findsOneWidget);
      expect(find.byType(CatalogPage), findsNothing);
    });

    testWidgets('Catalog側Providerロード前でも最初の瓶タップで遷移してロードを待つ', (tester) async {
      await _pumpRoom(tester, loadCatalogProvider: false);

      await tester.tap(find.byKey(const ValueKey('bottleTapArea')));
      await _pumpRouteTransition(tester);

      expect(find.byType(CatalogPage), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('ReadLetter未ロードでも最初の本棚タップを保持してロード後に遷移する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        loadReadLetterProvider: false,
        blockNextReadLoad: true,
      );

      await tester.tap(find.byKey(const ValueKey('bookshelfTapArea')));
      await tester.pump();

      expect(find.byType(BookshelfPage), findsNothing);
      expect(harness.readLetterRepository.loadCallCount, 1);

      harness.readLetterRepository.completeLoad();
      await tester.pump();
      await _pumpRouteTransition(tester);

      expect(find.byType(BookshelfPage), findsOneWidget);
    });

    testWidgets('Shizuku未ロードでも最初の本棚タップを保持してロード後に遷移する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        loadShizukuProvider: false,
        blockNextShizukuLoad: true,
      );

      await tester.tap(find.byKey(const ValueKey('bookshelfTapArea')));
      await tester.pump();

      expect(find.byType(BookshelfPage), findsNothing);
      expect(harness.shizukuRepository.loadCallCount, 1);

      harness.shizukuRepository.completeLoad();
      await _pumpRouteTransition(tester);

      expect(find.byType(BookshelfPage), findsOneWidget);
    });

    testWidgets('両Provider未ロードなら両方の完了を待って本棚へ遷移する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        loadReadLetterProvider: false,
        loadShizukuProvider: false,
        blockNextReadLoad: true,
        blockNextShizukuLoad: true,
      );

      await tester.tap(find.byKey(const ValueKey('bookshelfTapArea')));
      await tester.pump();
      harness.readLetterRepository.completeLoad();
      await tester.pump();

      expect(find.byType(BookshelfPage), findsNothing);

      harness.shizukuRepository.completeLoad();
      await _pumpRouteTransition(tester);

      expect(find.byType(BookshelfPage), findsOneWidget);
    });

    testWidgets('本棚ロード待機中の連打と瓶タップで画面を重ねない', (tester) async {
      final harness = await _pumpRoom(
        tester,
        loadReadLetterProvider: false,
        blockNextReadLoad: true,
      );
      final bookshelfDetector = tester.widget<GestureDetector>(
        find.byKey(const ValueKey('bookshelfTapArea')),
      );
      final bottleDetector = tester.widget<GestureDetector>(
        find.byKey(const ValueKey('bottleTapArea')),
      );

      bookshelfDetector.onTap!();
      bookshelfDetector.onTap!();
      bottleDetector.onTap!();
      await tester.pump();

      expect(harness.readLetterRepository.loadCallCount, 1);
      expect(find.byType(CatalogPage), findsNothing);

      harness.readLetterRepository.completeLoad();
      await tester.pump();
      await _pumpRouteTransition(tester);

      expect(find.byType(BookshelfPage), findsOneWidget);
      expect(find.byType(CatalogPage), findsNothing);
    });

    testWidgets('本棚Providerロード失敗後は再タップで再試行できる', (tester) async {
      final harness = await _pumpRoom(
        tester,
        loadReadLetterProvider: false,
        failNextReadLoad: true,
      );

      await tester.tap(find.byKey(const ValueKey('bookshelfTapArea')));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.byType(BookshelfPage), findsNothing);

      await tester.tap(find.byKey(const ValueKey('bookshelfTapArea')));
      await _pumpRouteTransition(tester);

      expect(harness.readLetterRepository.loadCallCount, 2);
      expect(find.byType(BookshelfPage), findsOneWidget);
    });

    testWidgets('BookshelfPageから戻ると再び1タップで開ける', (tester) async {
      await _pumpRoom(tester);

      await tester.tap(find.byKey(const ValueKey('bookshelfTapArea')));
      await _pumpRouteTransition(tester);
      await tester.pageBack();
      await _pumpRouteTransition(tester);
      await tester.tap(find.byKey(const ValueKey('bookshelfTapArea')));
      await _pumpRouteTransition(tester);

      expect(find.byType(BookshelfPage), findsOneWidget);
    });

    testWidgets('遷移先から戻ると再度Roomオブジェクトから遷移できる', (tester) async {
      await _pumpRoom(tester);

      await tester.tap(find.byKey(const ValueKey('bottleTapArea')));
      await _pumpRouteTransition(tester);
      await tester.pageBack();
      await _pumpRouteTransition(tester);
      await tester.tap(find.byKey(const ValueKey('bookshelfTapArea')));
      await _pumpRouteTransition(tester);

      expect(find.byType(BookshelfPage), findsOneWidget);
    });

    testWidgets('瓶・本棚・手紙のタップ領域が重ならない', (tester) async {
      await _pumpRoom(
        tester,
        initialReadState: ReadLetterState(
          receivedLetters: {},
          deliveredLetters: {'2026-08-07': 'letterA'},
        ),
      );

      final bottleRect = tester.getRect(
        find.byKey(const ValueKey('bottleTapArea')),
      );
      final bookshelfRect = tester.getRect(
        find.byKey(const ValueKey('bookshelfTapArea')),
      );
      final letterRect = tester.getRect(
        find.byKey(const ValueKey('letterTapArea')),
      );

      expect(bottleRect.overlaps(bookshelfRect), isFalse);
      expect(bottleRect.overlaps(letterRect), isFalse);
      expect(bookshelfRect.overlaps(letterRect), isFalse);
    });
  });

  group('初回チュートリアル手紙の配達', () {
    testWidgets('初回は本文を取得せず通常候補よりtutorial_001を優先する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        letters: [_letter('letterA'), _letter('tutorial_001')],
      );

      expect(
        harness.readLetterProvider.deliveredLetterIdOn(DateTime(2026, 8, 7)),
        'tutorial_001',
      );
      expect(harness.letterRepository.summariesCallCount, 1);
      expect(harness.letterRepository.requestedBodyPaths, isEmpty);
      expect(harness.weatherRepository.requestedDates, [
        DateTime(2026, 8, 7),
        DateTime(2026, 8, 6),
      ]);
    });

    testWidgets('季節と天候が一致しなくてもtutorial_001を配達する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        weather: WeatherType.sunny,
        letters: [
          _letter(
            'tutorial_001',
            season: SeasonType.winter,
            weather: WeatherType.rain,
          ),
        ],
      );

      expect(
        harness.readLetterProvider.deliveredLetterIdOn(DateTime(2026, 8, 7)),
        'tutorial_001',
      );
      expect(harness.weatherRepository.requestedDates, [
        DateTime(2026, 8, 7),
        DateTime(2026, 8, 6),
      ]);
    });

    testWidgets('配達済み未読ならrebuildでも通常手紙へ変えない', (tester) async {
      final harness = await _pumpRoom(
        tester,
        letters: [_letter('tutorial_001'), _letter('letterA')],
        initialReadState: ReadLetterState(
          receivedLetters: {},
          deliveredLetters: {'2026-08-07': 'tutorial_001'},
        ),
      );

      await tester.pump();
      await tester.pump();

      expect(
        harness.readLetterProvider.deliveredLetterIdOn(DateTime(2026, 8, 7)),
        'tutorial_001',
      );
      expect(harness.letterRepository.summariesCallCount, 0);
    });

    testWidgets('当日に通常手紙が配達済みならtutorial_001で上書きしない', (tester) async {
      final harness = await _pumpRoom(
        tester,
        letters: [_letter('tutorial_001'), _letter('letterA')],
        initialReadState: ReadLetterState(
          receivedLetters: {},
          deliveredLetters: {'2026-08-07': 'letterA'},
        ),
      );

      expect(
        harness.readLetterProvider.deliveredLetterIdOn(DateTime(2026, 8, 7)),
        'letterA',
      );
      expect(harness.letterRepository.summariesCallCount, 0);
    });

    testWidgets('tutorial_001読了後は通常の季節天候候補を配達する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        letters: [_letter('tutorial_001'), _letter('letterA')],
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 6)},
        ),
      );

      expect(
        harness.readLetterProvider.deliveredLetterIdOn(DateTime(2026, 8, 7)),
        'letterA',
      );
      expect(harness.weatherRepository.requestedDates, [
        DateTime(2026, 8, 7),
        DateTime(2026, 8, 6),
      ]);
    });

    testWidgets('通常配達候補からtutorial_001を除外する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        letters: [_letter('tutorial_001'), _letter('letterA')],
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 6)},
        ),
      );

      expect(
        harness.readLetterProvider.deliveredLetterIdOn(DateTime(2026, 8, 7)),
        isNot('tutorial_001'),
      );
      expect(
        harness.readLetterProvider.deliveredLetterIdOn(DateTime(2026, 8, 7)),
        'letterA',
      );
    });

    testWidgets('tutorial_001の新規配達でも既存到着演出を開始する', (tester) async {
      await _pumpRoom(tester, letters: [_letter('tutorial_001')]);

      expect(_opacityForKey(tester, 'roomLetterLayer'), 0);
      expect(find.byKey(const ValueKey('letterTapArea')), findsNothing);

      await tester.pump(const Duration(milliseconds: 1000));
      expect(find.byKey(const ValueKey('postArrivalGlow')), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 3450));
      expect(_opacityForKey(tester, 'roomLetterLayer'), 1);
      expect(find.byKey(const ValueKey('letterTapArea')), findsOneWidget);
    });

    testWidgets('tutorial_001を既存LetterPageで読み既読保存する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        letters: [_letter('tutorial_001')],
        initialReadState: ReadLetterState(
          receivedLetters: {},
          deliveredLetters: {'2026-08-07': 'tutorial_001'},
        ),
        initialShizukuState: const ShizukuState(
          currentShizuku: 0,
          rewardedLetterIds: {},
        ),
      );

      await tester.tap(find.byKey(const ValueKey('letterTapArea')));
      await pumpUntilLetterPage(tester);

      expect(find.byType(LetterPage), findsOneWidget);
      expect(find.text('tutorial_001'), findsWidgets);
      expect(find.text('雫を30滴受け取りました'), findsOneWidget);
      expect(
        harness.readLetterProvider.readLetterIds,
        contains('tutorial_001'),
      );
      expect(harness.shizukuProvider.currentShizuku, 30);
    });
  });

  group('手紙の到着演出', () {
    for (final milliseconds in [100, 1200, 3000, 4200, 4349, 4350]) {
      testWidgets('${milliseconds}msでskipしても通常完了状態となり保存を増やさない', (tester) async {
        final harness = await _pumpRoom(tester);
        await tester.pump(Duration(milliseconds: milliseconds));
        final received = Map.of(harness.readLetterProvider.receivedLetters);
        final delivered = Map.of(harness.readLetterProvider.deliveredLetters);
        final readSaves = harness.readLetterRepository.saveCallCount;
        final rewardSaves = harness.shizukuRepository.saveCallCount;
        final drops = harness.shizukuProvider.currentShizuku;
        final bottle = harness.shizukuProvider.bottleRecordCount;
        for (var i = 0; i < 3; i++) {
          await tester.tap(find.byKey(const ValueKey('postTapArea')));
        }
        await tester.pump();
        expect(_opacityForKey(tester, 'roomLetterLayer'), 1);
        expect(find.byKey(const ValueKey('letterTapArea')), findsOneWidget);
        expect(find.byKey(const ValueKey('postArrivalGlow')), findsNothing);
        expect(find.byKey(const ValueKey('arrivalMovingLight')), findsNothing);
        expect(find.byType(LetterPage), findsNothing);
        await tester.pump(const Duration(seconds: 5));
        expect(_opacityForKey(tester, 'roomLetterLayer'), 1);
        expect(harness.readLetterProvider.receivedLetters, received);
        expect(harness.readLetterProvider.deliveredLetters, delivered);
        expect(harness.readLetterRepository.saveCallCount, readSaves);
        expect(harness.shizukuRepository.saveCallCount, rewardSaves);
        expect(harness.shizukuProvider.currentShizuku, drops);
        expect(harness.shizukuProvider.bottleRecordCount, bottle);
        expect(tester.takeException(), isNull);
      });
    }

    for (final tutorial in [false, true]) {
      testWidgets('skip後の${tutorial ? 'tutorial' : '通常Letter'}は開封時だけ報酬を保存する', (
        tester,
      ) async {
        final id = tutorial ? 'tutorial_001' : 'letterA';
        final harness = await _pumpRoom(
          tester,
          letters: [_letter(id)],
          initialShizukuState: const ShizukuState(
            currentShizuku: 0,
            rewardedLetterIds: {},
          ),
        );
        await tester.tap(find.byKey(const ValueKey('postTapArea')));
        await tester.pump();
        await tester.pump();
        if (tutorial) {
          expect(
            find.byKey(const ValueKey('tutorialLetterGlow')),
            findsOneWidget,
          );
        }
        expect(harness.shizukuProvider.rewardedLetterIds, isEmpty);
        await _tapLetter(tester);
        expect(find.byType(LetterPage), findsOneWidget);
        expect(harness.shizukuProvider.currentShizuku, tutorial ? 30 : 10);
        expect(harness.shizukuProvider.bottleRecordCount, 1);
        expect(
          harness.readLetterProvider.receivedDateFor(id),
          DateTime(2026, 8, 7),
        );
        final readSaves = harness.readLetterRepository.saveCallCount;
        await tester.pageBack();
        await _pumpPastFiniteAnimations(tester);
        if (tutorial) {
          expect(
            find.byKey(const ValueKey('tutorialBottleGlow')),
            findsOneWidget,
          );
        }
        await _tapLetter(tester);
        expect(harness.shizukuRepository.saveCallCount, 1);
        expect(harness.readLetterRepository.saveCallCount, readSaves);
        expect(harness.shizukuProvider.bottleRecordCount, 1);
      });
    }

    testWidgets('skip直後にRoomを破棄しても後続callbackの例外がない', (tester) async {
      await _pumpRoom(tester);
      await tester.tap(find.byKey(const ValueKey('postTapArea')));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 5));
      expect(tester.takeException(), isNull);
    });

    testWidgets('既存の当日配達は演出なしで手紙とtapAreaを即表示する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialReadState: ReadLetterState(
          receivedLetters: {},
          deliveredLetters: {'2026-08-07': 'letterA'},
        ),
      );

      expect(find.byKey(const ValueKey('postArrivalGlow')), findsNothing);
      expect(find.byKey(const ValueKey('arrivalMovingLight')), findsNothing);
      expect(find.byKey(const ValueKey('roomLetterLayer')), findsOneWidget);
      expect(find.byKey(const ValueKey('letterTapArea')), findsOneWidget);
      expect(_opacityForKey(tester, 'roomLetterLayer'), 1);
      expect(harness.letterRepository.summariesCallCount, 0);
      expect(harness.letterRepository.requestedBodyPaths, isEmpty);
    });

    testWidgets('新規配達時はpost発光から光移動を経て手紙を表示する', (tester) async {
      await _pumpRoom(tester);

      expect(find.byKey(const ValueKey('postArrivalGlow')), findsNothing);
      expect(find.byKey(const ValueKey('arrivalMovingLight')), findsNothing);
      expect(_opacityForKey(tester, 'roomLetterLayer'), 0);
      expect(find.byKey(const ValueKey('letterTapArea')), findsNothing);

      await tester.pump(const Duration(milliseconds: 700));
      expect(find.byKey(const ValueKey('postArrivalGlow')), findsNothing);
      expect(find.byKey(const ValueKey('arrivalMovingLight')), findsNothing);
      expect(_opacityForKey(tester, 'roomLetterLayer'), 0);
      expect(find.byKey(const ValueKey('letterTapArea')), findsNothing);

      await tester.pump(const Duration(milliseconds: 500));
      expect(_opacityForKey(tester, 'postArrivalGlow'), greaterThan(0.1));
      expect(find.byKey(const ValueKey('arrivalMovingLight')), findsNothing);
      expect(_opacityForKey(tester, 'roomLetterLayer'), 0);

      await tester.pump(const Duration(milliseconds: 1500));
      expect(find.byKey(const ValueKey('postArrivalGlow')), findsNothing);
      expect(_opacityForKey(tester, 'arrivalMovingLight'), greaterThan(0));
      expect(_opacityForKey(tester, 'roomLetterLayer'), 0);
      expect(find.byKey(const ValueKey('letterTapArea')), findsNothing);

      await tester.pump(const Duration(milliseconds: 1750));
      expect(find.byKey(const ValueKey('postArrivalGlow')), findsNothing);
      expect(find.byKey(const ValueKey('arrivalMovingLight')), findsNothing);
      expect(_opacityForKey(tester, 'roomLetterLayer'), 1);
      expect(find.byKey(const ValueKey('letterTapArea')), findsOneWidget);
    });

    testWidgets('到着演出中のpostタップはSnackBarなしで完了し再tapは通常メッセージ', (tester) async {
      await _pumpRoom(tester);
      await tester.pump(const Duration(milliseconds: 1000));

      expect(find.byKey(const ValueKey('postArrivalGlow')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('postTapArea')));
      await tester.pump();

      expect(find.text('ポストは、雨の中で静かに佇んでいます。'), findsNothing);
      expect(find.byKey(const ValueKey('postArrivalGlow')), findsNothing);
      expect(find.byKey(const ValueKey('letterTapArea')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('postTapArea')));
      await tester.pump();
      expect(find.text('ポストは、雨の中で静かに佇んでいます。'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 3450));

      expect(find.byKey(const ValueKey('postArrivalGlow')), findsNothing);
      expect(find.byKey(const ValueKey('arrivalMovingLight')), findsNothing);
      expect(find.byKey(const ValueKey('letterTapArea')), findsOneWidget);
    });

    testWidgets('演出中のProvider通知やrebuildで最初から再生し直さない', (tester) async {
      final harness = await _pumpRoom(tester);
      await tester.pump(const Duration(seconds: 1));

      await harness.readLetterProvider.load();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 3450));

      expect(find.byKey(const ValueKey('postArrivalGlow')), findsNothing);
      expect(find.byKey(const ValueKey('arrivalMovingLight')), findsNothing);
      expect(find.byKey(const ValueKey('letterTapArea')), findsOneWidget);
    });

    testWidgets('演出中にRoomPageを破棄してもTicker leakや例外がない', (tester) async {
      await _pumpRoom(tester);
      await tester.pump(const Duration(milliseconds: 1000));
      expect(find.byKey(const ValueKey('postArrivalGlow')), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      expect(tester.takeException(), isNull);
    });
  });

  group('机上A/Bの配置家具', () {
    testWidgets('PlacedFurnitureProvider未ロードでは表示せずクラッシュしない', (tester) async {
      await _pumpRoom(tester, loadPlacedFurnitureProvider: false);

      expect(_placedFurnitureLayer, findsNothing);
      expect(_placedFurnitureRightLayer, findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('机上Aが未配置なら家具を表示しない', (tester) async {
      await _pumpRoom(tester);

      expect(_placedFurnitureLayer, findsNothing);
    });

    for (final entry in {
      'wooden_mug': 'furniture/desk/wooden_mug.png',
      'ink_bottle': 'furniture/desk/ink_bottle.png',
      'wooden_fox_figure': 'furniture/desk/wooden_fox_figure.png',
    }.entries) {
      testWidgets('机上Aの${entry.key}を対応するPNGで表示する', (tester) async {
        await _pumpRoom(
          tester,
          initialPlacedFurnitureIds: {_deskSurfaceLeftSlotId: entry.key},
        );

        expect(_placedFurnitureLayer, findsOneWidget);
        final image = tester.widget<Image>(
          find.byKey(ValueKey('roomFurnitureImage-${entry.key}')),
        );
        expect(
          (image.image as AssetImage).assetName,
          'assets/images/${entry.value}',
        );
      });

      testWidgets('机上Bの${entry.key}を対応するPNGで表示する', (tester) async {
        await _pumpRoom(
          tester,
          initialPlacedFurnitureIds: {_deskSurfaceRightSlotId: entry.key},
        );

        expect(_placedFurnitureRightLayer, findsOneWidget);
        final image = tester.widget<Image>(
          find.byKey(ValueKey('roomFurnitureImage-${entry.key}')),
        );
        expect(
          (image.image as AssetImage).assetName,
          'assets/images/${entry.value}',
        );
      });
    }

    testWidgets('机上Aと机上Bへ別家具を同時表示する', (tester) async {
      await _pumpRoom(
        tester,
        initialPlacedFurnitureIds: const {
          _deskSurfaceLeftSlotId: 'wooden_mug',
          _deskSurfaceRightSlotId: 'ink_bottle',
        },
      );

      expect(_placedFurnitureLayer, findsOneWidget);
      expect(_placedFurnitureRightLayer, findsOneWidget);
      expect(
        find.byKey(const ValueKey('roomFurnitureImage-wooden_mug')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('roomFurnitureImage-ink_bottle')),
        findsOneWidget,
      );
    });

    testWidgets('Providerの配置交換をRoomへ反映する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialPlacedFurnitureIds: {_deskSurfaceLeftSlotId: 'wooden_mug'},
      );

      await harness.placedFurnitureProvider.place(
        slotId: _deskSurfaceLeftSlotId,
        furnitureId: 'ink_bottle',
        isPurchased: true,
        allowedSlotIds: const [_deskSurfaceLeftSlotId],
      );
      await tester.pump();

      expect(
        find.byKey(const ValueKey('roomFurnitureImage-wooden_mug')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('roomFurnitureImage-ink_bottle')),
        findsOneWidget,
      );
    });

    testWidgets('Providerで取り外すとRoomから家具が消える', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialPlacedFurnitureIds: {_deskSurfaceLeftSlotId: 'wooden_mug'},
      );

      await harness.placedFurnitureProvider.remove('wooden_mug');
      await tester.pump();

      expect(_placedFurnitureLayer, findsNothing);
    });

    testWidgets('Provider通知で同じ家具を机上Aから机上Bへ移動する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialPlacedFurnitureIds: {_deskSurfaceLeftSlotId: 'wooden_mug'},
      );

      await harness.placedFurnitureProvider.place(
        slotId: _deskSurfaceRightSlotId,
        furnitureId: 'wooden_mug',
        isPurchased: true,
        allowedSlotIds: const [_deskSurfaceLeftSlotId, _deskSurfaceRightSlotId],
      );
      await _pumpPastFiniteAnimations(tester);

      expect(_placedFurnitureLayer, findsNothing);
      expect(_placedFurnitureRightLayer, findsOneWidget);
    });

    testWidgets('Provider通知で同じ家具を机上Bから机上Aへ移動する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialPlacedFurnitureIds: {_deskSurfaceRightSlotId: 'wooden_mug'},
      );

      await harness.placedFurnitureProvider.place(
        slotId: _deskSurfaceLeftSlotId,
        furnitureId: 'wooden_mug',
        isPurchased: true,
        allowedSlotIds: const [_deskSurfaceLeftSlotId, _deskSurfaceRightSlotId],
      );
      await _pumpPastFiniteAnimations(tester);

      expect(_placedFurnitureLayer, findsOneWidget);
      expect(_placedFurnitureRightLayer, findsNothing);
    });

    testWidgets('occupiedな机上Bへの移動はswapせず移動家具だけを表示する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialPlacedFurnitureIds: const {
          _deskSurfaceLeftSlotId: 'wooden_mug',
          _deskSurfaceRightSlotId: 'ink_bottle',
        },
      );

      await harness.placedFurnitureProvider.place(
        slotId: _deskSurfaceRightSlotId,
        furnitureId: 'wooden_mug',
        isPurchased: true,
        allowedSlotIds: const [_deskSurfaceLeftSlotId, _deskSurfaceRightSlotId],
      );
      await tester.pump();

      expect(harness.placedFurnitureProvider.placedFurnitureIds, const {
        _deskSurfaceRightSlotId: 'wooden_mug',
      });
      expect(_placedFurnitureLayer, findsNothing);
      expect(_placedFurnitureRightLayer, findsOneWidget);
      expect(
        find.byKey(const ValueKey('roomFurnitureImage-ink_bottle')),
        findsNothing,
      );
    });

    testWidgets('机上Bから取り外すと対象slotの家具が消える', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialPlacedFurnitureIds: {_deskSurfaceRightSlotId: 'wooden_mug'},
      );

      await harness.placedFurnitureProvider.remove('wooden_mug');
      await tester.pump();

      expect(_placedFurnitureRightLayer, findsNothing);
    });

    testWidgets('未対応スロットの配置家具は描画しない', (tester) async {
      await _pumpRoom(
        tester,
        initialPlacedFurnitureIds: const {
          'living_room_desk_surface_center': 'wooden_mug',
        },
      );

      expect(_placedFurnitureLayer, findsNothing);
      expect(_placedFurnitureRightLayer, findsNothing);
    });

    testWidgets('存在しないfurnitureIdでもクラッシュしない', (tester) async {
      await _pumpRoom(
        tester,
        initialPlacedFurnitureIds: const {
          _deskSurfaceLeftSlotId: 'missing_furniture',
        },
      );

      expect(_placedFurnitureLayer, findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('画像asset欠損時もRoomをクラッシュさせない', (tester) async {
      await _pumpRoom(
        tester,
        initialPlacedFurnitureIds: const {_deskSurfaceLeftSlotId: 'wooden_mug'},
        furnitures: const [
          Furniture(
            id: 'wooden_mug',
            name: 'missing image',
            price: 30,
            size: 'small',
            slotIds: [_deskSurfaceLeftSlotId],
            imagePath: 'furniture/desk/missing.png',
            initialAvailable: true,
          ),
        ],
      );
      await tester.pump();

      expect(_placedFurnitureLayer, findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('今日の手紙と机上A/B家具を同時に表示できる', (tester) async {
      await _pumpRoom(
        tester,
        initialPlacedFurnitureIds: const {
          _deskSurfaceLeftSlotId: 'wooden_mug',
          _deskSurfaceRightSlotId: 'ink_bottle',
        },
        initialReadState: ReadLetterState(
          receivedLetters: const {},
          deliveredLetters: const {'2026-08-07': 'letterA'},
        ),
      );

      expect(_placedFurnitureLayer, findsOneWidget);
      expect(_placedFurnitureRightLayer, findsOneWidget);
      expect(find.byKey(const ValueKey('roomLetterLayer')), findsOneWidget);
    });

    testWidgets('固定の瓶・花瓶・椅子・ラグを維持する', (tester) async {
      await _pumpRoom(
        tester,
        initialPlacedFurnitureIds: const {_deskSurfaceLeftSlotId: 'wooden_mug'},
      );

      for (final asset in [
        'assets/images/room/bottle.png',
        'assets/images/room/vase.png',
        'assets/images/room/chair.png',
        'assets/images/room/rug.png',
      ]) {
        expect(find.image(AssetImage(asset)), findsOneWidget);
      }
    });
  });

  testWidgets('Room receives the successful Catalog placement result', (
    tester,
  ) async {
    await _pumpRoom(tester);

    await tester.tap(find.byKey(const ValueKey('bottleTapArea')));
    await _pumpRouteTransition(tester);
    expect(find.byType(CatalogPage), findsOneWidget);

    Navigator.of(tester.element(find.byType(CatalogPage))).pop(true);
    await _pumpPastFiniteAnimations(tester);

    expect(find.byType(RoomPage), findsOneWidget);
    expect(find.byType(CatalogPage), findsNothing);
    expect(tester.takeException(), isNull);
  });

  group('Step 9 tutorial completion', () {
    testWidgets(
      'successful tutorial placement starts bottle to bookshelf move',
      (tester) async {
        final harness = await _pumpRoom(
          tester,
          initialReadState: ReadLetterState(
            receivedLetters: {'tutorial_001': DateTime(2026, 8, 7)},
            deliveredLetters: const {'2026-08-07': 'tutorial_001'},
          ),
        );

        await tester.tap(find.byKey(const ValueKey('bottleTapArea')));
        await _pumpRouteTransition(tester);
        await tester.tap(
          find.byKey(const ValueKey('catalogTutorialGuideContinue')),
        );
        await _pumpRouteTransition(tester);
        final purchase = await harness.catalogProvider.buy(
          furniture: _roomFurnitures.first,
          shizukuProvider: harness.shizukuProvider,
        );
        expect(purchase.name, 'success');
        await harness.placedFurnitureProvider.place(
          slotId: _deskSurfaceLeftSlotId,
          furnitureId: 'wooden_mug',
          isPurchased: true,
          allowedSlotIds: const [_deskSurfaceLeftSlotId],
        );
        Navigator.of(tester.element(find.byType(CatalogPage))).pop(true);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(
          find.byKey(const ValueKey('tutorialBottleToBookshelfMovingLight')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('tutorialBookshelfGlow')),
          findsNothing,
        );
        expect(find.byKey(const ValueKey('tutorialRoomGuide')), findsNothing);

        await tester.pump(const Duration(milliseconds: 1400));
        await tester.pump();
        expect(
          find.byKey(const ValueKey('tutorialBottleToBookshelfMovingLight')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('tutorialBookshelfGlow')),
          findsOneWidget,
        );
        expect(find.text('本棚を見てみましょう。'), findsOneWidget);
      },
    );

    testWidgets('Room recreation shows bookshelf glow without replaying move', (
      tester,
    ) async {
      await _pumpRoom(
        tester,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 7)},
          deliveredLetters: const {'2026-08-07': 'tutorial_001'},
          hasOpenedTutorialBottle: true,
        ),
        initialPurchasedFurnitureIds: const {'wooden_mug'},
        initialPlacedFurnitureIds: const {_deskSurfaceLeftSlotId: 'wooden_mug'},
      );

      expect(
        find.byKey(const ValueKey('tutorialBookshelfGlow')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('tutorialBottleToBookshelfMovingLight')),
        findsNothing,
      );
      expect(find.text('本棚を見てみましょう。'), findsOneWidget);
    });

    testWidgets('bookshelf guide completes tutorial before opening bookshelf', (
      tester,
    ) async {
      final harness = await _pumpRoom(
        tester,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 7)},
          deliveredLetters: const {'2026-08-07': 'tutorial_001'},
          hasOpenedTutorialBottle: true,
        ),
        initialPurchasedFurnitureIds: const {'wooden_mug'},
        initialPlacedFurnitureIds: const {_deskSurfaceLeftSlotId: 'wooden_mug'},
      );

      await tester.tap(find.byKey(const ValueKey('bookshelfTapArea')));
      await tester.pump();
      expect(find.byKey(const ValueKey('tutorialRoomGuide')), findsNothing);
      await _pumpRouteTransition(tester);
      expect(find.text('届いた手紙は、ここからいつでも読み返せます。'), findsOneWidget);

      await tester.tap(find.text('本棚を開く'));
      await _pumpRouteTransition(tester);

      expect(harness.readLetterProvider.tutorialCompleted, isTrue);
      expect(find.byType(BookshelfPage), findsOneWidget);
      expect(find.byKey(const ValueKey('tutorialBookshelfGlow')), findsNothing);
      expect(find.byKey(const ValueKey('tutorialRoomGuide')), findsNothing);
    });

    testWidgets('bookshelf guideの「あとで」でRoomガイドとPulseを再表示する', (tester) async {
      final harness = await _pumpRoom(
        tester,
        weather: WeatherType.sunny,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 7)},
          hasOpenedTutorialBottle: true,
        ),
        initialPurchasedFurnitureIds: const {'wooden_mug'},
        initialPlacedFurnitureIds: const {_deskSurfaceLeftSlotId: 'wooden_mug'},
      );

      expect(find.text('本棚を見てみましょう。'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('bookshelfTapArea')));
      await _pumpRouteTransition(tester);
      expect(find.byKey(const ValueKey('tutorialRoomGuide')), findsNothing);

      await tester.tap(find.text('あとで'));
      await _pumpRouteTransition(tester);

      expect(harness.readLetterProvider.tutorialCompleted, isFalse);
      expect(find.text('本棚を見てみましょう。'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('tutorialBookshelfGlow')),
        findsOneWidget,
      );
    });

    testWidgets('completion save failure stays in Room and permits retry', (
      tester,
    ) async {
      final harness = await _pumpRoom(
        tester,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 7)},
          deliveredLetters: const {'2026-08-07': 'tutorial_001'},
          hasOpenedTutorialBottle: true,
        ),
      );
      harness.readLetterRepository.failNextSave = true;

      await tester.tap(find.byKey(const ValueKey('bookshelfTapArea')));
      await _pumpRouteTransition(tester);
      await tester.tap(find.text('本棚を開く'));
      await _pumpRouteTransition(tester);

      expect(harness.readLetterProvider.tutorialCompleted, isFalse);
      expect(find.byType(BookshelfPage), findsNothing);
      expect(
        find.byKey(const ValueKey('tutorialBookshelfGlow')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('bookshelfTapArea')));
      await _pumpRouteTransition(tester);
      expect(find.text('届いた手紙は、ここからいつでも読み返せます。'), findsOneWidget);
      await tester.tap(find.text('本棚を開く'));
      await _pumpRouteTransition(tester);
      expect(harness.readLetterProvider.tutorialCompleted, isTrue);
      expect(find.byType(BookshelfPage), findsOneWidget);
    });

    testWidgets('bookshelf before bottle opens normally without completion', (
      tester,
    ) async {
      final harness = await _pumpRoom(
        tester,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 7)},
          deliveredLetters: const {'2026-08-07': 'tutorial_001'},
        ),
      );

      await tester.tap(find.byKey(const ValueKey('bookshelfTapArea')));
      await _pumpRouteTransition(tester);

      expect(find.text('届いた手紙は、ここからいつでも読み返せます。'), findsNothing);
      expect(harness.readLetterProvider.tutorialCompleted, isFalse);
      expect(find.byType(BookshelfPage), findsOneWidget);
    });

    testWidgets('旧購入済み・瓶未確認・未配置でも本棚で完了できる', (tester) async {
      final harness = await _pumpRoom(
        tester,
        initialReadState: ReadLetterState(
          receivedLetters: {'tutorial_001': DateTime(2026, 8, 7)},
          deliveredLetters: const {'2026-08-07': 'tutorial_001'},
        ),
        initialPurchasedFurnitureIds: const {'wooden_mug'},
      );
      expect(
        find.byKey(const ValueKey('tutorialBookshelfGlow')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('tutorialBottleToBookshelfMovingLight')),
        findsNothing,
      );
      await tester.tap(find.byKey(const ValueKey('bookshelfTapArea')));
      await _pumpRouteTransition(tester);
      await tester.binding.handlePopRoute();
      await _pumpRouteTransition(tester);
      expect(harness.readLetterProvider.tutorialCompleted, isFalse);
      expect(
        find.byKey(const ValueKey('tutorialBookshelfGlow')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('bookshelfTapArea')));
      await _pumpRouteTransition(tester);
      await tester.tap(find.text('本棚を開く'));
      await _pumpRouteTransition(tester);
      expect(harness.readLetterProvider.tutorialCompleted, isTrue);
      expect(harness.readLetterProvider.hasOpenedTutorialBottle, isFalse);
      expect(harness.catalogProvider.purchasedFurnitureIds, {'wooden_mug'});
      expect(harness.placedFurnitureProvider.placedFurnitureIds, isEmpty);
      expect(find.byType(BookshelfPage), findsOneWidget);
    });
  });

  testWidgets('v0.2.1初回体験を配達から本棚のtutorial完了まで通せる', (tester) async {
    final harness = await _pumpRoom(
      tester,
      letters: [_letter('tutorial_001')],
      initialShizukuState: const ShizukuState(
        currentShizuku: 0,
        rewardedLetterIds: {},
      ),
    );

    expect(harness.shizukuProvider.currentShizuku, 0);
    await tester.pump(const Duration(milliseconds: 4450));
    await tester.pump();
    expect(find.byKey(const ValueKey('tutorialLetterGlow')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('letterTapArea')));
    await pumpUntilLetterPage(tester);
    expect(find.byType(LetterPage), findsOneWidget);
    expect(harness.shizukuProvider.currentShizuku, 30);
    expect(harness.readLetterProvider.readLetterIds, contains('tutorial_001'));

    await tester.pageBack();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.byKey(const ValueKey('tutorialLetterToBottleMovingLight')),
      findsOneWidget,
    );
    await tester.pump(const Duration(milliseconds: 1400));
    await tester.pump();
    expect(find.byKey(const ValueKey('tutorialBottleGlow')), findsOneWidget);

    expect(await harness.readLetterProvider.markTutorialBottleOpened(), isTrue);
    final purchaseResult = await harness.catalogProvider.buy(
      furniture: _roomFurnitures.first,
      shizukuProvider: harness.shizukuProvider,
    );
    expect(purchaseResult.name, 'success');
    expect(harness.catalogProvider.isPurchased('wooden_mug'), isTrue);
    expect(harness.shizukuProvider.currentShizuku, 0);

    final placementResult = await harness.placedFurnitureProvider.place(
      slotId: _deskSurfaceLeftSlotId,
      furnitureId: 'wooden_mug',
      isPurchased: true,
      allowedSlotIds: const [_deskSurfaceLeftSlotId],
    );
    expect(placementResult, PlaceFurnitureResult.success);
    expect(harness.placedFurnitureProvider.placedFurnitureIds, const {
      _deskSurfaceLeftSlotId: 'wooden_mug',
    });
    await tester.pump();
    expect(find.byKey(const ValueKey('tutorialBookshelfGlow')), findsOneWidget);

    expect(await harness.readLetterProvider.completeTutorial(), isTrue);
    await tester.pump();
    expect(harness.readLetterProvider.tutorialCompleted, isTrue);
    expect(find.byKey(const ValueKey('tutorialLetterGlow')), findsNothing);
    expect(find.byKey(const ValueKey('tutorialBottleGlow')), findsNothing);
    expect(find.byKey(const ValueKey('tutorialBookshelfGlow')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

bool _containsAsset(Widget widget, String assetPath) {
  if (widget is Image && widget.image is AssetImage) {
    return (widget.image as AssetImage).assetName == assetPath;
  }
  if (widget is Align && widget.child != null) {
    return _containsAsset(widget.child!, assetPath);
  }
  if (widget is SizedBox && widget.child != null) {
    return _containsAsset(widget.child!, assetPath);
  }
  return false;
}

const _deskSurfaceLeftSlotId = 'living_room_desk_surface_left';
const _deskSurfaceRightSlotId = 'living_room_desk_surface_right';
const _windowShelfDecorSlotId = 'living_room_window_shelf_decor';
const _windowHangingDecorSlotId = 'living_room_window_hanging_decor';
const _floorRugSlotId = 'living_room_floor_rug';
const _chairSlotId = 'living_room_chair';
const _curtainSlotId = 'living_room_window_curtain';
const _windowVaseSlotId = 'living_room_window_vase';
const _rearrangeSlotIds = [
  _deskSurfaceLeftSlotId,
  _deskSurfaceRightSlotId,
  _windowShelfDecorSlotId,
  _windowHangingDecorSlotId,
  _windowVaseSlotId,
  _curtainSlotId,
  _floorRugSlotId,
  _chairSlotId,
];
const _allRearrangePurchasedIds = {
  'wooden_mug',
  'small_houseplant',
  'wind_chime',
  'small_white_flower',
  'white_linen_curtains',
  'round_rug',
  'wooden_chair',
};
final _roomRugLayer = find.byKey(const ValueKey('roomRugLayer'));
final _fixedRugImage = find.byKey(const ValueKey('roomFixedRugImage'));
final _roundRugImage = find.byKey(
  const ValueKey('roomFurnitureImage-round_rug'),
);
final _checkRugImage = find.byKey(
  const ValueKey('roomFurnitureImage-rectangular_rug'),
);
final _fixedChairImage = find.byKey(const ValueKey('roomFixedChairImage'));
final _initialCurtainImage = find.byKey(
  const ValueKey('roomInitialCurtainImage'),
);
final _placedFurnitureLayer = find.byKey(
  const ValueKey('deskSurfaceLeftFurnitureLayer'),
);
final _placedFurnitureRightLayer = find.byKey(
  const ValueKey('deskSurfaceRightFurnitureLayer'),
);
final _windowShelfDecorFurnitureLayer = find.byKey(
  const ValueKey('windowShelfDecorFurnitureLayer'),
);
final _windowHangingDecorFurnitureLayer = find.byKey(
  const ValueKey('windowHangingDecorFurnitureLayer'),
);
final _initialFlowerImage = find.byKey(
  const ValueKey('roomInitialFlowerImage'),
);
final _fixedVaseImage = find.image(
  const AssetImage('assets/images/room/vase.png'),
);

Future<void> _pumpRouteTransition(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _enterRearrangeMode(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('rearrangeModeButton')));
  await tester.pump();
  await tester.pump();
}

Future<void> _pumpBottomSheet(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> _selectRearrangeFurniture(
  WidgetTester tester, {
  required String slotId,
  required String furnitureId,
}) async {
  await tester.tap(find.byKey(ValueKey('rearrangeSlotTapArea-$slotId')));
  await _pumpBottomSheet(tester);
  await tester.tap(
    find.byKey(ValueKey('roomFurniturePickerCandidate-$furnitureId')),
  );
  await _pumpBottomSheet(tester);
}

Future<void> _requestRearrangeRecovery(
  WidgetTester tester, {
  required String slotId,
  required String label,
}) async {
  await tester.tap(find.byKey(ValueKey('rearrangeSlotTapArea-$slotId')));
  await _pumpBottomSheet(tester);
  expect(find.text(label), findsOneWidget);
  await tester.tap(
    find.byKey(const ValueKey('roomFurniturePickerRecoveryAction')),
  );
  await _pumpBottomSheet(tester);
}

Future<void> _dismissFurniturePicker(WidgetTester tester) async {
  Navigator.of(tester.element(find.byType(RoomFurniturePickerSheet))).pop();
  await _pumpBottomSheet(tester);
}

Future<void> _pumpPastFiniteAnimations(WidgetTester tester) async {
  // RainOverlay repeats for as long as a rainy Room is mounted, so
  // pumpAndSettle cannot be used to wait for the Room's finite animations.
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(seconds: 1));
  }
}

Future<void> pumpUntilLetterPage(WidgetTester tester) async {
  for (var i = 0; i < 20 && find.byType(LetterPage).evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _tapLetter(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('letterTapArea')));
  await _pumpPastFiniteAnimations(tester);
}

ReadLetterState _completedTutorialReadState() {
  return ReadLetterState(
    receivedLetters: {
      'tutorial_001': DateTime(2026, 8, 6),
      'letterA': DateTime(2026, 8, 7),
    },
    deliveredLetters: const {'2026-08-07': 'letterA'},
    hasOpenedTutorialBottle: true,
    tutorialCompleted: true,
  );
}

double _opacityForKey(WidgetTester tester, String key) {
  final keyedWidget = find.byKey(ValueKey(key));
  final descendantOpacity = find.descendant(
    of: keyedWidget,
    matching: find.byType(Opacity),
  );
  if (descendantOpacity.evaluate().isNotEmpty) {
    return tester.widget<Opacity>(descendantOpacity.first).opacity;
  }
  final ancestorOpacity = find.ancestor(
    of: keyedWidget,
    matching: find.byType(Opacity),
  );
  return tester.widget<Opacity>(ancestorOpacity.first).opacity;
}

Future<void> _expectFurnitureReactionStarts(
  WidgetTester tester,
  String furnitureId,
) async {
  final reaction = find.byKey(
    ValueKey('furnitureReactionTapArea-$furnitureId'),
  );
  final transform = find.byKey(
    ValueKey('furnitureReactionTransform-$furnitureId'),
  );
  expect(reaction, findsOneWidget);
  expect(
    tester.widget<Transform>(transform).transform.storage[1],
    closeTo(0, 0.000001),
  );

  await tester.tap(reaction);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));

  expect(
    tester.widget<Transform>(transform).transform.storage[1].abs(),
    greaterThan(0.0001),
  );

  await tester.pump(const Duration(seconds: 1));
  expect(
    tester.widget<Transform>(transform).transform.storage[1],
    closeTo(0, 0.000001),
  );
}

Future<_RoomHarness> _pumpRoom(
  WidgetTester tester, {
  bool loadProviders = true,
  bool loadAppDateProvider = true,
  bool loadReadLetterProvider = true,
  bool loadShizukuProvider = true,
  bool loadCatalogProvider = true,
  bool loadPlacedFurnitureProvider = true,
  bool blockRewardSave = false,
  bool blockNextShizukuLoad = false,
  bool failNextShizukuLoad = false,
  WeatherType? weather = WeatherType.rain,
  bool failNextWeatherLoad = false,
  int weatherLoadFailureCount = 0,
  bool failNextLetterSummariesLoad = false,
  bool blockNextLetterSummariesLoad = false,
  List<Letter>? letters,
  DateTime? date,
  DateTime Function()? now,
  int initialRewardedCount = 0,
  ReadLetterState? initialReadState,
  ShizukuState? initialShizukuState,
  bool dismissInitialGuide = true,
  bool failNextReadSave = false,
  Future<void>? nextReadSaveGate,
  bool blockNextReadLoad = false,
  bool failNextReadLoad = false,
  AppDateRepository? appDateRepository,
  Set<String> initialPurchasedFurnitureIds = const {},
  Map<String, String> initialPlacedFurnitureIds = const {},
  List<Furniture> furnitures = _roomFurnitures,
  AmbientSoundProvider? ambientSoundProvider,
  RealWeatherService? realWeatherService,
}) async {
  final shizukuRepository = _FakeShizukuRepository(
    blockSave: blockRewardSave,
    initialRewardedCount: initialRewardedCount,
    initialState: initialShizukuState,
  );
  shizukuRepository
    ..blockNextLoad = blockNextShizukuLoad
    ..failNextLoad = failNextShizukuLoad;
  final readLetterRepository = _FakeReadLetterRepository(initialReadState);
  readLetterRepository
    ..failNextSave = failNextReadSave
    ..nextSaveGate = nextReadSaveGate
    ..blockNextLoad = blockNextReadLoad
    ..failNextLoad = failNextReadLoad;
  final shizukuProvider = ShizukuProvider(shizukuRepository);
  final readLetterProvider = ReadLetterProvider(readLetterRepository);
  final catalogProvider = CatalogProvider(
    _FakePurchasedFurnitureRepository(initialPurchasedFurnitureIds),
  );
  final placedFurnitureRepository = _FakePlacedFurnitureRepository(
    initialPlacedFurnitureIds,
  );
  final placedProvider = PlacedFurnitureProvider(placedFurnitureRepository);
  final dateProvider = AppDateProvider(
    appDateRepository ?? _FakeAppDateRepository(date ?? DateTime(2026, 8, 7)),
    now: now,
  );
  final weatherRepository = _FakeWeatherRepository(
    weather: weather,
    failNextLoad: failNextWeatherLoad,
    remainingFailures: weatherLoadFailureCount,
  );
  final weatherProvider = WeatherProvider(weatherRepository);
  final letterRepository = _FakeLetterRepository(letters ?? _defaultLetters)
    ..failNextSummariesLoad = failNextLetterSummariesLoad
    ..blockNextSummariesLoad = blockNextLetterSummariesLoad;

  if (loadProviders) {
    await Future.wait([
      if (loadShizukuProvider) shizukuProvider.load(),
      if (loadReadLetterProvider) readLetterProvider.load(),
      if (loadCatalogProvider) catalogProvider.load(),
      if (loadPlacedFurnitureProvider) placedProvider.load(),
      if (loadAppDateProvider) dateProvider.load(),
    ]);
  }

  final realWeatherProvider = realWeatherService == null
      ? null
      : RealWeatherProvider(
          dateProvider,
          _FakeWeatherLocationRepository(),
          realWeatherService,
          now: now,
        );
  if (realWeatherProvider != null) {
    await realWeatherProvider.load();
  }

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: shizukuProvider),
        ChangeNotifierProvider.value(value: readLetterProvider),
        ChangeNotifierProvider.value(value: catalogProvider),
        ChangeNotifierProvider.value(value: placedProvider),
        ChangeNotifierProvider.value(value: dateProvider),
        ChangeNotifierProvider.value(value: weatherProvider),
        if (realWeatherProvider != null)
          ChangeNotifierProvider(create: (_) => realWeatherProvider),
        if (ambientSoundProvider != null)
          ChangeNotifierProvider.value(value: ambientSoundProvider),
      ],
      child: MaterialApp(
        home: RoomPage(
          letterRepository: letterRepository,
          furnitureRepository: _FakeFurnitureRepository(furnitures),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();

  if (dismissInitialGuide && find.text('はじめる').evaluate().isNotEmpty) {
    await tester.tap(find.text('はじめる'));
    await _pumpPastFiniteAnimations(tester);
  }

  return _RoomHarness(
    shizukuRepository: shizukuRepository,
    readLetterRepository: readLetterRepository,
    shizukuProvider: shizukuProvider,
    readLetterProvider: readLetterProvider,
    dateProvider: dateProvider,
    weatherRepository: weatherRepository,
    letterRepository: letterRepository,
    realWeatherProvider: realWeatherProvider,
    catalogProvider: catalogProvider,
    placedFurnitureProvider: placedProvider,
    placedFurnitureRepository: placedFurnitureRepository,
  );
}

Future<_AmbientSoundHarness> _createAmbientSoundHarness({
  bool isEnabled = false,
}) async {
  final repository = _FakeAmbientSoundRepository(isEnabled: isEnabled);
  final platform = _FakeAmbientAudioPlatform();
  final provider = AmbientSoundProvider(
    repository,
    AmbientAudioService.withPlatform(platform),
  );
  await provider.load();
  addTearDown(provider.dispose);
  return _AmbientSoundHarness(provider, repository, platform);
}

class _AmbientSoundHarness {
  const _AmbientSoundHarness(this.provider, this.repository, this.platform);

  final AmbientSoundProvider provider;
  final _FakeAmbientSoundRepository repository;
  final _FakeAmbientAudioPlatform platform;
}

class _FakeAmbientSoundRepository extends AmbientSoundRepository {
  _FakeAmbientSoundRepository({required this.isEnabled});

  bool isEnabled;
  final List<bool> savedValues = [];

  @override
  Future<bool> loadEnabled() async => isEnabled;

  @override
  Future<void> saveEnabled(bool isEnabled) async {
    this.isEnabled = isEnabled;
    savedValues.add(isEnabled);
  }
}

class _FakeAmbientAudioPlatform implements AmbientAudioPlatform {
  int startCount = 0;

  @override
  Future<void> activate() async {}

  @override
  Future<void> prepare() async {}

  @override
  void startLoop() {
    startCount++;
  }

  @override
  void stop() {}

  @override
  Future<void> dispose() async {}
}

class _RoomHarness {
  const _RoomHarness({
    required this.shizukuRepository,
    required this.readLetterRepository,
    required this.shizukuProvider,
    required this.readLetterProvider,
    required this.dateProvider,
    required this.weatherRepository,
    required this.letterRepository,
    required this.realWeatherProvider,
    required this.catalogProvider,
    required this.placedFurnitureProvider,
    required this.placedFurnitureRepository,
  });

  final _FakeShizukuRepository shizukuRepository;
  final _FakeReadLetterRepository readLetterRepository;
  final ShizukuProvider shizukuProvider;
  final ReadLetterProvider readLetterProvider;
  final AppDateProvider dateProvider;
  final _FakeWeatherRepository weatherRepository;
  final _FakeLetterRepository letterRepository;
  final RealWeatherProvider? realWeatherProvider;
  final CatalogProvider catalogProvider;
  final PlacedFurnitureProvider placedFurnitureProvider;
  final _FakePlacedFurnitureRepository placedFurnitureRepository;
}

class _FakeFurnitureRepository extends FurnitureRepository {
  _FakeFurnitureRepository(this.furnitures);

  final List<Furniture> furnitures;

  @override
  Future<List<Furniture>> getAll() async => furnitures;
}

const List<Furniture> _roomFurnitures = [
  Furniture(
    id: 'wooden_mug',
    name: 'wooden mug',
    price: 30,
    size: 'small',
    slotIds: [_deskSurfaceLeftSlotId, _deskSurfaceRightSlotId],
    imagePath: 'furniture/desk/wooden_mug.png',
    initialAvailable: true,
  ),
  Furniture(
    id: 'ink_bottle',
    name: 'ink bottle',
    price: 30,
    size: 'small',
    slotIds: [_deskSurfaceLeftSlotId, _deskSurfaceRightSlotId],
    imagePath: 'furniture/desk/ink_bottle.png',
    initialAvailable: true,
  ),
  Furniture(
    id: 'wooden_fox_figure',
    name: 'wooden fox figure',
    price: 30,
    size: 'small',
    slotIds: [_deskSurfaceLeftSlotId, _deskSurfaceRightSlotId],
    imagePath: 'furniture/desk/wooden_fox_figure.png',
    initialAvailable: true,
  ),
  Furniture(
    id: 'small_houseplant',
    name: 'small houseplant',
    price: 30,
    size: 'small',
    slotIds: [_windowShelfDecorSlotId],
    imagePath: 'furniture/window/small_houseplant.png',
    initialAvailable: true,
  ),
  Furniture(
    id: 'wooden_bird_figure',
    name: 'wooden bird',
    price: 30,
    size: 'small',
    slotIds: [_windowShelfDecorSlotId],
    imagePath: 'furniture/window/wooden_bird.png',
    initialAvailable: true,
  ),
  Furniture(
    id: 'small_glass_ornament',
    name: 'glass ornament',
    price: 30,
    size: 'small',
    slotIds: [_windowShelfDecorSlotId],
    imagePath: 'furniture/window/glass_ornament.png',
    initialAvailable: true,
  ),
  Furniture(
    id: 'wind_chime',
    name: 'wind chime',
    price: 30,
    size: 'small',
    slotIds: [_windowHangingDecorSlotId],
    imagePath: 'furniture/hanging/wind_chime.png',
    initialAvailable: true,
  ),
  Furniture(
    id: 'teru_teru_bozu',
    name: 'teru teru bozu',
    price: 30,
    size: 'small',
    slotIds: [_windowHangingDecorSlotId],
    imagePath: 'furniture/hanging/teru_teru_bozu.png',
    initialAvailable: true,
  ),
  Furniture(
    id: 'moon_mobile',
    name: 'moon mobile',
    price: 30,
    size: 'small',
    slotIds: [_windowHangingDecorSlotId],
    imagePath: 'furniture/hanging/moon_mobile.png',
    initialAvailable: true,
  ),
  Furniture(
    id: 'round_rug',
    name: 'plain round rug',
    price: 70,
    size: 'large',
    slotIds: [_floorRugSlotId],
    imagePath: 'furniture/rug/round_rug.png',
    initialAvailable: true,
  ),
  Furniture(
    id: 'patchwork_rug',
    name: 'パッチワークラグ',
    price: 100,
    size: 'large',
    slotIds: [_floorRugSlotId],
    imagePath: 'furniture/rug/patchwork_rug.png',
    initialAvailable: true,
  ),
  Furniture(
    id: 'rectangular_rug',
    name: 'pale check rectangular rug',
    price: 70,
    size: 'large',
    slotIds: [_floorRugSlotId],
    imagePath: 'furniture/rug/check_rug.png',
    initialAvailable: true,
  ),
  Furniture(
    id: 'wooden_chair',
    name: 'wooden chair',
    price: 50,
    size: 'large',
    slotIds: [_chairSlotId],
    imagePath: 'furniture/chair/wooden_chair.png',
    initialAvailable: true,
  ),
  Furniture(
    id: 'cushioned_chair',
    name: 'cushioned chair',
    price: 50,
    size: 'large',
    slotIds: [_chairSlotId],
    imagePath: 'furniture/chair/cushioned_chair.png',
    initialAvailable: true,
  ),
  Furniture(
    id: 'rocking_chair',
    name: 'rocking chair',
    price: 50,
    size: 'large',
    slotIds: [_chairSlotId],
    imagePath: 'furniture/chair/rocking_chair.png',
    initialAvailable: true,
  ),
  Furniture(
    id: 'white_linen_curtains',
    name: 'white linen curtains',
    price: 70,
    size: 'large',
    slotIds: [_curtainSlotId],
    imagePath: 'furniture/curtain/white_linen_curtains.png',
    initialAvailable: true,
  ),
  Furniture(
    id: 'beige_curtains',
    name: 'beige curtains',
    price: 70,
    size: 'large',
    slotIds: [_curtainSlotId],
    imagePath: 'furniture/curtain/beige_curtains.png',
    initialAvailable: true,
  ),
  Furniture(
    id: 'deep_green_curtains',
    name: 'deep green curtains',
    price: 70,
    size: 'large',
    slotIds: [_curtainSlotId],
    imagePath: 'furniture/curtain/deep_green_curtains.png',
    initialAvailable: true,
  ),
  Furniture(
    id: 'rain_blue_curtains',
    name: 'rain blue curtains',
    price: 70,
    size: 'large',
    slotIds: [_curtainSlotId],
    imagePath: 'furniture/curtain/rain_blue_curtains.png',
    initialAvailable: true,
  ),
  Furniture(
    id: 'small_white_flower',
    name: 'small white flower',
    price: 10,
    size: 'small',
    slotIds: [_windowVaseSlotId],
    imagePath: 'furniture/window/small_white_flower.png',
    initialAvailable: true,
  ),
  Furniture(
    id: 'blue_violet_flower',
    name: 'blue violet flower',
    price: 10,
    size: 'small',
    slotIds: [_windowVaseSlotId],
    imagePath: 'furniture/window/blue_violet_flower.png',
    initialAvailable: true,
  ),
  Furniture(
    id: 'pale_yellow_flower',
    name: 'pale yellow flower',
    price: 10,
    size: 'small',
    slotIds: [_windowVaseSlotId],
    imagePath: 'furniture/window/pale_yellow_flower.png',
    initialAvailable: true,
  ),
];

class _FakeWeatherRepository extends WeatherRepository {
  _FakeWeatherRepository({
    required this.weather,
    required this.failNextLoad,
    this.remainingFailures = 0,
  });

  WeatherType? weather;
  bool failNextLoad;
  int remainingFailures;
  final List<DateTime> requestedDates = [];

  @override
  Future<WeatherType?> getByDate(DateTime date) async {
    requestedDates.add(DateTime(date.year, date.month, date.day));
    if (failNextLoad || remainingFailures > 0) {
      failNextLoad = false;
      if (remainingFailures > 0) {
        remainingFailures--;
      }
      throw StateError('weather load failed');
    }
    return weather;
  }
}

class _FakeLetterRepository extends LetterRepository {
  _FakeLetterRepository(List<Letter> letters) : letters = List.of(letters);

  final List<Letter> letters;
  int summariesCallCount = 0;
  final List<String> requestedBodyPaths = [];
  bool failNextSummariesLoad = false;
  bool blockNextSummariesLoad = false;
  bool failNextBodyLoad = false;
  Future<void>? bodyLoadBlock;
  Completer<void>? _summariesLoadCompleter;

  @override
  Future<List<LetterSummary>> getSummaries() async {
    summariesCallCount++;
    if (failNextSummariesLoad) {
      failNextSummariesLoad = false;
      throw StateError('letter summaries load failed');
    }
    if (blockNextSummariesLoad) {
      blockNextSummariesLoad = false;
      _summariesLoadCompleter = Completer<void>();
      await _summariesLoadCompleter!.future;
    }
    return [
      for (final letter in letters)
        LetterSummary(
          id: letter.id,
          title: letter.title,
          requiredSeason: letter.requiredSeason,
          requiredWeather: letter.requiredWeather,
          bodyAssetPath: 'assets/letters/${letter.id}.md',
        ),
    ];
  }

  @override
  Future<Letter> loadLetter(LetterSummary summary) async {
    requestedBodyPaths.add(summary.bodyAssetPath);
    if (failNextBodyLoad) {
      failNextBodyLoad = false;
      throw StateError('letter body load failed');
    }
    final block = bodyLoadBlock;
    if (block != null) {
      await block;
    }
    return letters.firstWhere((letter) => letter.id == summary.id);
  }

  void completeSummariesLoad() {
    final completer = _summariesLoadCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }
}

final List<Letter> _defaultLetters = [_letter('letterA'), _letter('letterB')];

Letter _letter(
  String id, {
  SeasonType season = SeasonType.summer,
  WeatherType weather = WeatherType.rain,
}) {
  return Letter(
    id: id,
    title: id,
    requiredSeason: season,
    requiredWeather: weather,
    body: id,
  );
}

class _FakeShizukuRepository extends ShizukuRepository {
  _FakeShizukuRepository({
    required this.blockSave,
    this.initialRewardedCount = 0,
    ShizukuState? initialState,
  }) : state =
           initialState ??
           ShizukuState(
             currentShizuku: 30,
             rewardedLetterIds: {
               for (var index = 0; index < initialRewardedCount; index++)
                 'letter$index',
             },
           );

  final bool blockSave;
  final int initialRewardedCount;
  final Completer<void> _saveCompleter = Completer<void>();
  ShizukuState state;
  bool failNextSave = false;
  bool blockNextLoad = false;
  bool failNextLoad = false;
  int saveCallCount = 0;
  int loadCallCount = 0;
  Completer<ShizukuState>? _loadCompleter;

  @override
  Future<ShizukuState> loadState() async {
    loadCallCount++;
    if (failNextLoad) {
      failNextLoad = false;
      throw StateError('load failed');
    }
    if (blockNextLoad) {
      blockNextLoad = false;
      _loadCompleter = Completer<ShizukuState>();
      return _loadCompleter!.future;
    }
    return state;
  }

  @override
  Future<void> saveState(ShizukuState nextState) async {
    saveCallCount++;
    if (failNextSave) {
      failNextSave = false;
      throw StateError('save failed');
    }
    if (blockSave) {
      await _saveCompleter.future;
    }
    state = nextState;
  }

  @override
  Future<void> resetState() async {
    state = const ShizukuState(currentShizuku: 30, rewardedLetterIds: {});
  }

  void completeSave() {
    if (!_saveCompleter.isCompleted) {
      _saveCompleter.complete();
    }
  }

  void completeLoad() {
    final completer = _loadCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete(state);
    }
  }
}

class _FakeReadLetterRepository extends ReadLetterRepository {
  _FakeReadLetterRepository([ReadLetterState? initialState])
    : state = initialState ?? ReadLetterState(receivedLetters: {});

  ReadLetterState state;
  bool failNextSave = false;
  Future<void>? nextSaveGate;
  bool blockNextLoad = false;
  bool failNextLoad = false;
  int saveCallCount = 0;
  int loadCallCount = 0;
  Completer<ReadLetterState>? _loadCompleter;

  Set<String> get persistedIds => state.readLetterIds;

  @override
  Future<ReadLetterState> loadState() async {
    loadCallCount++;
    if (failNextLoad) {
      failNextLoad = false;
      throw StateError('load failed');
    }
    if (blockNextLoad) {
      blockNextLoad = false;
      _loadCompleter = Completer<ReadLetterState>();
      return _loadCompleter!.future;
    }
    return state;
  }

  @override
  Future<void> saveState(ReadLetterState nextState) async {
    saveCallCount++;
    if (failNextSave) {
      failNextSave = false;
      throw StateError('save failed');
    }
    final gate = nextSaveGate;
    nextSaveGate = null;
    if (gate != null) {
      await gate;
    }
    state = nextState;
  }

  @override
  Future<void> resetState() async {
    state = ReadLetterState(receivedLetters: {});
  }

  void completeLoad() {
    final completer = _loadCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete(state);
    }
  }
}

class _FakePurchasedFurnitureRepository extends PurchasedFurnitureRepository {
  _FakePurchasedFurnitureRepository([Set<String> initialState = const {}])
    : state = Set.of(initialState);

  Set<String> state;

  @override
  Future<Set<String>> loadPurchasedFurnitureIds() async => Set.of(state);

  @override
  Future<void> savePurchasedFurnitureIds(Set<String> furnitureIds) async {
    state = Set.of(furnitureIds);
  }

  @override
  Future<void> clear() async {
    state = {};
  }
}

class _FakePlacedFurnitureRepository extends PlacedFurnitureRepository {
  _FakePlacedFurnitureRepository([Map<String, String> initialState = const {}])
    : state = Map.of(initialState);

  Map<String, String> state;
  int saveCallCount = 0;
  bool failNextSave = false;
  bool blockNextSave = false;
  Completer<void>? _saveCompleter;

  @override
  Future<Map<String, String>> loadPlacedFurnitureIds() async => Map.of(state);

  @override
  Future<void> savePlacedFurnitureIds(
    Map<String, String> placedFurnitureIds,
  ) async {
    saveCallCount++;
    if (failNextSave) {
      failNextSave = false;
      throw StateError('placed furniture save failed');
    }
    if (blockNextSave) {
      blockNextSave = false;
      _saveCompleter = Completer<void>();
      await _saveCompleter!.future;
    }
    state = Map.of(placedFurnitureIds);
  }

  void completeSave() {
    final completer = _saveCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  @override
  Future<void> clear() async {
    state = {};
  }
}

class _FakeAppDateRepository extends AppDateRepository {
  _FakeAppDateRepository(this.savedDate, {this.prototypeMode = true});
  final bool prototypeMode;

  DateTime? savedDate;

  @override
  Future<DateTime?> load() async => savedDate;

  @override
  Future<void> save(DateTime date) async {
    savedDate = date;
  }

  @override
  Future<bool?> loadPrototypeMode() async => prototypeMode;

  @override
  Future<void> savePrototypeMode(bool enabled) async {}
}

class _FakeWeatherLocationRepository extends WeatherLocationRepository {
  @override
  Future<WeatherLocationSetting> load() async => WeatherLocationSetting.off;

  @override
  Future<void> save(WeatherLocationSetting setting) async {}
}
