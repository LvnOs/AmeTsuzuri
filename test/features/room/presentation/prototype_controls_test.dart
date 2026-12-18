import 'dart:async';
import 'dart:convert';

import 'package:ame_tsuzuri/features/furniture/model/furniture.dart';
import 'package:ame_tsuzuri/features/furniture/provider/catalog_provider.dart';
import 'package:ame_tsuzuri/features/furniture/provider/placed_furniture_provider.dart';
import 'package:ame_tsuzuri/features/furniture/repository/furniture_repository.dart';
import 'package:ame_tsuzuri/features/furniture/repository/placed_furniture_repository.dart';
import 'package:ame_tsuzuri/features/furniture/repository/purchased_furniture_repository.dart';
import 'package:ame_tsuzuri/features/letters/provider/read_letter_provider.dart';
import 'package:ame_tsuzuri/features/letters/provider/shizuku_provider.dart';
import 'package:ame_tsuzuri/features/letters/repository/letter_repository.dart';
import 'package:ame_tsuzuri/features/letters/repository/read_letter_repository.dart';
import 'package:ame_tsuzuri/features/letters/repository/shizuku_repository.dart';
import 'package:ame_tsuzuri/features/room/presentation/prototype_controls.dart';
import 'package:ame_tsuzuri/features/room/presentation/room_page.dart';
import 'package:ame_tsuzuri/features/room/presentation/widgets/autumn_leaf_effect.dart';
import 'package:ame_tsuzuri/features/room/presentation/widgets/last_raindrop.dart';
import 'package:ame_tsuzuri/features/room/presentation/widgets/rain_overlay.dart';
import 'package:ame_tsuzuri/features/room/presentation/widgets/soft_sunlight.dart';
import 'package:ame_tsuzuri/features/room/presentation/widgets/spring_petal_drift_effect.dart';
import 'package:ame_tsuzuri/features/room/presentation/widgets/window_glass_rain.dart';
import 'package:ame_tsuzuri/features/room/presentation/widgets/winter_frost_effect.dart';
import 'package:ame_tsuzuri/shared/model/season_type.dart';
import 'package:ame_tsuzuri/shared/model/weather_type.dart';
import 'package:ame_tsuzuri/shared/provider/app_data_provider.dart';
import 'package:ame_tsuzuri/shared/provider/weather_provider.dart';
import 'package:ame_tsuzuri/shared/repository/app_date_repository.dart';
import 'package:ame_tsuzuri/shared/repository/weather_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'outdoor_background_test_support.dart';

void main() {
  testWidgets('旧セーブを案内して同日の履歴と進行を両モードで保持する', (tester) async {
    final date = DateTime(2026, 8, 7);
    final harness = await _pumpPrototypeRoom(tester, date: date, legacy: true);
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys();
    final saved = {for (final key in keys) key: prefs.get(key)};

    expect(harness.date.isDebugDateEnabled, isFalse);
    expect(harness.date.today, date);
    expect(find.text('通常プレイの日付について'), findsOneWidget);
    await tester.tap(find.text('通常プレイを続ける'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('通常プレイの日付について'), findsNothing);
    final reloaded = AppDateProvider(AppDateRepository(), now: () => date);
    await reloaded.load();
    expect(reloaded.needsMigrationNotice, isFalse);

    expect(find.text('Prototypeモードに切り替える'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('roomSettings')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('翌日へ進む'), findsNothing);
    await tester.tap(find.text('Prototypeモードに切り替える'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(harness.date.isDebugDateEnabled, isTrue);
    expect(harness.date.today, date);
    expect(find.byType(BottomSheet), findsNothing);

    await tester.tap(find.byKey(const ValueKey('prototypeControls')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('通常プレイに戻る'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(harness.date.isDebugDateEnabled, isFalse);
    expect(find.byKey(const ValueKey('roomSettings')), findsOneWidget);
    expect(harness.read.deliveredLetters, {'2026-08-07': 'tutorial_001'});
    expect(harness.read.readLetterIds, contains('tutorial_001'));
    expect(harness.read.tutorialCompleted, isTrue);
    expect(harness.shizuku.currentShizuku, 20);
    expect(harness.catalog.purchasedFurnitureIds, contains('wooden_mug'));
    expect(harness.placed.placedFurnitureIds.values, contains('wooden_mug'));
    expect({for (final key in keys) key: prefs.get(key)}, saved);
  });

  testWidgets('8月に秋背景overrideを選んでも日付を変更しない', (tester) async {
    cacheOutdoorFrames();
    final harness = await _pumpPrototypeRoom(tester);
    final prefs = await SharedPreferences.getInstance();
    final savedDate = prefs.getString('prototypeDate');

    await _selectPrototypeOperation(tester, 'prototypeOutdoorAutumn');

    expect(harness.date.today, DateTime(2026, 8, 7));
    expect(harness.date.currentSeason, SeasonType.summer);
    expect(prefs.getString('prototypeDate'), savedDate);
    expectOutdoorFrame(tester, SeasonType.autumn);
    expect(
      find.image(const AssetImage('assets/images/room/room_base.png')),
      findsOneWidget,
    );

    await _selectPrototypeOperation(tester, 'prototypeOutdoorAuto');

    expectOutdoorFrame(tester, SeasonType.summer);
  });

  testWidgets('9月に夏背景overrideを選んでも日付を変更しない', (tester) async {
    cacheOutdoorFrames();
    final harness = await _pumpPrototypeRoom(
      tester,
      date: DateTime(2026, 9, 1),
    );
    final prefs = await SharedPreferences.getInstance();
    final savedDate = prefs.getString('prototypeDate');

    await _selectPrototypeOperation(tester, 'prototypeOutdoorSummer');

    expect(harness.date.today, DateTime(2026, 9, 1));
    expect(harness.date.currentSeason, SeasonType.autumn);
    expect(prefs.getString('prototypeDate'), savedDate);
    expectOutdoorFrame(tester, SeasonType.summer);
    expect(
      find.image(const AssetImage('assets/images/room/room_base.png')),
      findsOneWidget,
    );
  });

  testWidgets('spring / winter背景overrideは日付を変更しない', (tester) async {
    cacheOutdoorFrames();
    final harness = await _pumpPrototypeRoom(tester);
    final prefs = await SharedPreferences.getInstance();
    final savedDate = prefs.getString('prototypeDate');

    await _selectPrototypeOperation(tester, 'prototypeOutdoorSpring');
    expectOutdoorFrame(tester, SeasonType.spring);

    await _selectPrototypeOperation(tester, 'prototypeOutdoorWinter');
    expect(harness.date.today, DateTime(2026, 8, 7));
    expect(harness.date.currentSeason, SeasonType.summer);
    expect(prefs.getString('prototypeDate'), savedDate);
    expectOutdoorFrame(tester, SeasonType.winter);
  });

  testWidgets('モード往復と連続選択で準備済み背景・季節演出・Room操作を保つ', (tester) async {
    outdoorFrameStream(SeasonType.winter).complete();
    final summer = outdoorFrameStream(SeasonType.summer);
    final spring = outdoorFrameStream(SeasonType.spring);
    final autumn = outdoorFrameStream(SeasonType.autumn);
    final harness = await _pumpPrototypeRoom(
      tester,
      startInPrototype: false,
      realDate: DateTime(2026, 12, 3),
    );
    expectOutdoorFrame(tester, SeasonType.winter);
    expect(find.byType(WinterFrostEffect), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('roomSettings')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Prototypeモードに切り替える'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(harness.date.today, DateTime(2026, 8, 7));
    expect(find.byType(RainOverlay), findsOneWidget);
    expectOutdoorFrame(tester, SeasonType.winter);

    await tester.tap(find.byKey(const ValueKey('postTapArea')));
    await tester.pump();
    expect(find.byType(SnackBar), findsOneWidget);
    await _selectPrototypeOperation(tester, 'prototypeOutdoorSpring');
    await _selectPrototypeOperation(tester, 'prototypeOutdoorAutumn');
    expect(summer.listenerCount, 1); // Only the cache still listens.
    expect(spring.listenerCount, 1);
    expect(autumn.listenerCount, 2);

    spring.complete();
    summer.complete();
    await tester.pump(const Duration(milliseconds: 1500));
    expectOutdoorFrame(tester, SeasonType.winter);
    expect(find.byType(WinterFrostEffect), findsOneWidget);
    expect(find.byType(SpringPetalDriftEffect), findsNothing);
    expect(find.byType(AutumnLeafEffect), findsNothing);

    autumn.complete();
    await tester.pump();
    expectOutdoorFrame(tester, SeasonType.autumn);
    expect(find.byType(AutumnLeafEffect), findsOneWidget);
    expect(find.byType(WinterFrostEffect), findsNothing);

    await _selectPrototypeMenuItem(tester, find.text('通常プレイに戻る'));
    expect(harness.date.isDebugDateEnabled, isFalse);
    expectOutdoorFrame(tester, SeasonType.winter);
    expect(find.byType(WinterFrostEffect), findsOneWidget);
    expect(find.byType(AutumnLeafEffect), findsNothing);
  });

  testWidgets('短い画面との往復中も読み込み待ちの背景と季節演出を保つ', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    outdoorFrameStream(SeasonType.summer).complete();
    final autumn = outdoorFrameStream(SeasonType.autumn);
    await _pumpPrototypeRoom(tester);
    await _selectPrototypeOperation(tester, 'prototypeOutdoorAutumn');
    expectOutdoorFrame(tester, SeasonType.summer);

    tester.view.physicalSize = const Size(320, 360);
    await tester.pump();
    expect(find.byKey(const ValueKey('roomScroll')), findsOneWidget);
    expectOutdoorFrame(tester, SeasonType.summer);
    expect(find.byType(AutumnLeafEffect), findsNothing);

    tester.view.physicalSize = const Size(390, 844);
    await tester.pump();
    expect(find.byKey(const ValueKey('roomScroll')), findsNothing);
    expectOutdoorFrame(tester, SeasonType.summer);

    autumn.complete();
    await tester.pump();
    expectOutdoorFrame(tester, SeasonType.autumn);
    expect(find.byType(AutumnLeafEffect), findsOneWidget);
  });

  testWidgets('Letter季節overrideは春夏秋冬を選べて翌日配達に反映する', (tester) async {
    const cases = {
      'prototypeLetterSpring': 'spring_01',
      'prototypeLetterSummer': 'letter_01',
      'prototypeLetterAutumn': 'autumn_01',
      'prototypeLetterWinter': 'winter_01',
    };

    for (final entry in cases.entries) {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      final harness = await _pumpPrototypeRoom(tester);

      await _selectPrototypeOperation(tester, entry.key);
      await _selectPrototypeOperation(tester, 'prototypeNextDay');
      await tester.pump(const Duration(seconds: 1));

      expect(
        harness.read.deliveredLetterIdOn(DateTime(2026, 8, 8)),
        entry.value,
        reason: entry.key,
      );
    }
  });

  testWidgets('Letter季節overrideは背景と独立し、変更だけで当日の手紙を差し替えない', (tester) async {
    outdoorFrameStream(SeasonType.summer).complete();
    final spring = outdoorFrameStream(SeasonType.spring);
    final harness = await _pumpPrototypeRoom(tester);

    await _selectPrototypeOperation(tester, 'prototypeOutdoorSpring');
    await _selectPrototypeOperation(tester, 'prototypeLetterWinter');

    expect(harness.date.today, DateTime(2026, 8, 7));
    expect(
      harness.read.deliveredLetterIdOn(DateTime(2026, 8, 7)),
      'tutorial_001',
    );
    expectOutdoorFrame(tester, SeasonType.summer);

    await _selectPrototypeOperation(tester, 'prototypeNextDay');
    await tester.pump(const Duration(seconds: 1));

    expect(harness.read.deliveredLetterIdOn(DateTime(2026, 8, 8)), 'winter_01');
    expectOutdoorFrame(tester, SeasonType.summer);
    spring.complete();
    await tester.pump();
    expectOutdoorFrame(tester, SeasonType.spring);
  });

  testWidgets('Letter季節overrideを自動に戻すと実日付の季節を使う', (tester) async {
    final harness = await _pumpPrototypeRoom(
      tester,
      date: DateTime(2026, 8, 31),
    );

    await _selectPrototypeOperation(tester, 'prototypeLetterWinter');
    await _selectPrototypeOperation(tester, 'prototypeLetterAuto');
    await _selectPrototypeOperation(tester, 'prototypeNextDay');
    await tester.pump(const Duration(seconds: 1));

    expect(harness.date.today, DateTime(2026, 9, 1));
    expect(harness.date.currentSeason, SeasonType.autumn);
    expect(harness.read.deliveredLetterIdOn(DateTime(2026, 9, 1)), 'autumn_01');
  });

  testWidgets('雨量overrideで小雨・通常・大雨を切り替えられる', (tester) async {
    await _pumpPrototypeRoom(tester);

    for (final intensity in RainIntensity.values) {
      tester
          .widget<PrototypeControls>(find.byType(PrototypeControls))
          .onRainIntensityChanged(intensity);
      await tester.pump();

      expect(
        find.byKey(ValueKey('rain-overlay-intensity-${intensity.name}')),
        findsOneWidget,
      );
    }
  });

  testWidgets('四季と画面回転で雨の位置、レイヤー順、共有時計を保つ', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    cacheOutdoorFrames();
    await _pumpPrototypeRoom(tester);

    final rain = find.byType(RainOverlay);
    final glass = find.byType(WindowGlassRain);
    final clock = tester.widget<RainOverlay>(rain).animation;
    final controls = tester.widget<PrototypeControls>(
      find.byType(PrototypeControls),
    );
    for (final season in [
      SeasonType.spring,
      SeasonType.summer,
      SeasonType.autumn,
      SeasonType.winter,
    ]) {
      controls.onOutdoorSeasonChanged(season);
      await tester.pump();
      expectOutdoorFrame(tester, season);
      expect(tester.widget<RainOverlay>(rain).animation, same(clock));
      expect(tester.widget<WindowGlassRain>(glass).animation, same(clock));
      expect(tester.getRect(rain), tester.getRect(glass));
    }

    await tester.pump(const Duration(milliseconds: 750));
    final phase = clock.elapsedSeconds;
    final portrait = tester.getSize(rain);
    tester.view.physicalSize = const Size(844, 390);
    await tester.pump();
    expect(tester.getSize(rain), isNot(portrait));
    expect(tester.getRect(rain), tester.getRect(glass));
    expect(clock.elapsedSeconds, phase);

    final stack = tester.widget<Stack>(
      find.byWidgetPredicate(
        (widget) =>
            widget is Stack &&
            widget.children.any((child) => child is RainOverlay),
      ),
    );
    bool isAsset(Widget? widget, String name) =>
        widget is Image &&
        (widget.image as AssetImage).assetName.endsWith('/$name');
    final rainIndex = stack.children.indexWhere(
      (child) => child is RainOverlay,
    );
    final postIndex = stack.children.indexWhere((child) {
      if (child is! Align) return false;
      final box = child.child;
      return box is SizedBox && isAsset(box.child, 'post.png');
    });
    final glassIndex = stack.children.indexWhere(
      (child) => child is WindowGlassRain,
    );
    final baseIndex = stack.children.indexWhere(
      (child) => isAsset(child, 'room_base.png'),
    );
    expect(postIndex, greaterThan(rainIndex));
    expect(glassIndex, greaterThan(postIndex));
    expect(baseIndex, greaterThan(glassIndex));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Roomが覆われる場合と動きを軽減する設定で雨の時計が止まる', (tester) async {
    await _pumpPrototypeRoom(tester);
    final rain = find.byType(RainOverlay);
    final clock = tester.widget<RainOverlay>(rain).animation;
    final navigator = Navigator.of(tester.element(rain));
    navigator.push(MaterialPageRoute<void>(builder: (_) => const Scaffold()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final covered = clock.elapsedSeconds;
    await tester.pump(const Duration(seconds: 2));
    expect(clock.elapsedSeconds, covered);
    navigator.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 100));
    expect(clock.elapsedSeconds, greaterThan(covered));

    tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
      tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
    await tester.pump();
    expect(tester.widget<RainOverlay>(rain).reducedMotion, isTrue);
    expect(
      tester
          .widget<WindowGlassRain>(find.byType(WindowGlassRain))
          .reducedMotion,
      isTrue,
    );
    final frozen = clock.elapsedSeconds;
    await tester.pump(const Duration(seconds: 3));
    expect(clock.elapsedSeconds, frozen);
  });

  testWidgets('テストメニューの背後で雨と雨上がりの描画通知・位相を保つ', (tester) async {
    await _pumpPrototypeRoom(tester);
    final rain = find.byType(RainOverlay);
    final roomContext = tester.element(rain);
    final navigator = Navigator.of(roomContext);
    final clock = tester.widget<RainOverlay>(rain).animation;
    final intensity = clock.intensity;
    var streakFrames = 0;
    var glassFrames = 0;
    clock.streakRepaint.addListener(() => streakFrames++);
    clock.addListener(() => glassFrames++);

    await tester.pump(const Duration(milliseconds: 750));
    final beforeOpen = clock.elapsedSeconds;
    final beforeOpenDistance = clock.farDistance;
    await _openPrototypeMenu(tester);
    final beforeTickStreak = streakFrames;
    final beforeTickGlass = glassFrames;
    await tester.pump(const Duration(seconds: 1));
    expect(clock.elapsedSeconds, closeTo(beforeOpen + 1.5, 0.001));
    expect(clock.farDistance - beforeOpenDistance, greaterThan(0));
    expect(streakFrames, greaterThan(beforeTickStreak));
    expect(glassFrames, greaterThan(beforeTickGlass));

    // A dialog over the menu is not itself the Prototype menu.
    unawaited(
      showDialog<void>(
        context: roomContext,
        builder: (_) => const AlertDialog(),
      ),
    );
    await tester.pump();
    await tester.pump();
    final covered = clock.elapsedSeconds;
    await tester.pump(const Duration(seconds: 1));
    expect(clock.elapsedSeconds, covered);
    navigator.pop();
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(clock.elapsedSeconds, closeTo(covered + 0.5, 0.001));

    final beforeClose = clock.elapsedSeconds;
    navigator.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(clock.elapsedSeconds, closeTo(beforeClose + 0.5, 0.001));
    expect(clock.intensity, intensity);

    await _selectPrototypeOperation(tester, 'prototypeWeatherSunny');
    expect(clock.hasAfterRain, isTrue);
    final drops = clock.residualDrops;
    await _openPrototypeMenu(tester);
    final age = clock.afterRainAge;
    await tester.pump(const Duration(seconds: 1));
    expect(clock.afterRainAge, closeTo(age + 1, 0.001));
    expect(clock.residualDrops, same(drops));
    expect(find.byType(LastRaindrop), findsNothing);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    final hidden = clock.afterRainAge;
    await tester.pump(const Duration(seconds: 2));
    expect(clock.afterRainAge, hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(clock.afterRainAge, closeTo(hidden + 0.5, 0.001));
    navigator.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await _selectPrototypeOperation(tester, 'prototypeWeatherRain');
    await _selectPrototypeOperation(tester, 'prototypeRainHeavy');
    expect(clock.hasAfterRain, isFalse);
    expect(clock.intensity, RainIntensity.heavy);
    expect(find.byType(LastRaindrop), findsNothing);
  });

  testWidgets('天気overrideでauto・rain・sunnyを切り替えて保存状態を変更しない', (tester) async {
    await _pumpPrototypeRoom(tester);
    final prefs = await SharedPreferences.getInstance();
    final savedDate = prefs.getString('prototypeDate');
    final savedReadState = prefs.getString('readLetterState');

    expect(find.byType(RainOverlay), findsOneWidget);
    expect(find.byType(SoftSunlight), findsNothing);
    expect(find.byType(LastRaindrop), findsNothing);

    final clock = tester
        .widget<RainOverlay>(find.byType(RainOverlay))
        .animation;
    await _selectPrototypeOperation(tester, 'prototypeWeatherSunny');
    expect(clock.hasAfterRain, isTrue);
    expect(find.byType(WindowGlassRain), findsOneWidget);
    expect(find.byType(SoftSunlight), findsOneWidget);
    expect(find.byType(LastRaindrop), findsNothing);

    await _selectPrototypeOperation(tester, 'prototypeWeatherRain');
    expect(clock.hasAfterRain, isFalse);
    expect(clock.rainMix, lessThan(1));
    expect(find.byType(RainOverlay), findsOneWidget);
    expect(find.byType(SoftSunlight), findsNothing);
    expect(find.byType(LastRaindrop), findsNothing);

    await _selectPrototypeOperation(tester, 'prototypeWeatherSunny');
    tester
        .widget<PrototypeControls>(find.byType(PrototypeControls))
        .onRainIntensityChanged(RainIntensity.heavy);
    await tester.pump();
    expect(clock.hasAfterRain, isTrue);
    await tester.pump();
    await tester.pump(const Duration(seconds: 21));
    expect(clock.hasRain, isFalse);
    expect(find.byType(LastRaindrop), findsNothing);

    await _selectPrototypeOperation(tester, 'prototypeWeatherAuto');
    expect(find.byType(RainOverlay), findsOneWidget);
    expect(find.byType(SoftSunlight), findsNothing);
    expect(prefs.getString('prototypeDate'), savedDate);
    expect(prefs.getString('readLetterState'), savedReadState);
  });

  testWidgets('autoのsunny→sunnyと前日未定義ではLastRaindropを表示しない', (tester) async {
    await _pumpPrototypeRoom(
      tester,
      weatherRepository: _MapWeatherRepository({
        DateTime(2026, 8, 6): WeatherType.sunny,
        DateTime(2026, 8, 7): WeatherType.sunny,
      }),
    );

    expect(find.byType(SoftSunlight), findsOneWidget);
    expect(find.byType(LastRaindrop), findsNothing);

    await _pumpPrototypeRoom(
      tester,
      weatherRepository: _MapWeatherRepository({
        DateTime(2026, 8, 7): WeatherType.sunny,
      }),
    );

    expect(find.byType(SoftSunlight), findsOneWidget);
    expect(find.byType(LastRaindrop), findsNothing);
  });

  testWidgets('sunny overrideで通常配達せずrainへ戻すと未配達日に一度だけ配達する', (tester) async {
    final harness = await _pumpPrototypeRoom(tester);

    await _selectPrototypeOperation(tester, 'prototypeWeatherSunny');
    await _selectPrototypeOperation(tester, 'prototypeNextDay');
    await tester.pump(const Duration(seconds: 1));

    expect(harness.read.deliveredLetterIdOn(DateTime(2026, 8, 8)), isNull);

    await _selectPrototypeOperation(tester, 'prototypeWeatherRain');
    await tester.pump(const Duration(seconds: 1));

    expect(harness.read.deliveredLetterIdOn(DateTime(2026, 8, 8)), 'letter_01');

    await _selectPrototypeOperation(tester, 'prototypeWeatherSunny');
    await tester.pump(const Duration(seconds: 1));
    expect(harness.read.deliveredLetterIdOn(DateTime(2026, 8, 8)), 'letter_01');
    expect(
      harness.read.deliveredLetters.values.where((id) => id == 'letter_01'),
      hasLength(1),
    );
  });

  testWidgets('翌日へ進むとゲーム状態を維持して翌日の手紙を配達する', (tester) async {
    final harness = await _pumpPrototypeRoom(tester);

    await tester.tap(find.byKey(const ValueKey('prototypeControls')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byKey(const ValueKey('prototypeNextDay')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(harness.date.today, DateTime(2026, 8, 8));
    expect(harness.read.readLetterIds, {'tutorial_001'});
    expect(
      harness.read.deliveredLetterIdOn(DateTime(2026, 8, 7)),
      'tutorial_001',
    );
    expect(harness.read.deliveredLetterIdOn(DateTime(2026, 8, 8)), 'letter_01');
    expect(harness.shizuku.currentShizuku, 20);
    expect(harness.catalog.purchasedFurnitureIds, {'wooden_mug', 'ink_bottle'});
    expect(harness.placed.placedFurnitureIds, {
      'living_room_desk_surface_left': 'wooden_mug',
      'living_room_desk_surface_right': 'ink_bottle',
    });
  });

  testWidgets('最初からやり直すは確認し、キャンセルならRoomを維持する', (tester) async {
    final harness = await _pumpPrototypeRoom(tester);

    await _selectPrototypeOperation(tester, 'prototypeReset');
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('最初からやり直しますか？'), findsOneWidget);
    await tester.tap(find.text('キャンセル'));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(RoomPage), findsOneWidget);
    expect(harness.shizuku.currentShizuku, 20);
  });

  testWidgets('完全初期化後は新しいRoomでtutorialと到着演出を再開する', (tester) async {
    final harness = await _pumpPrototypeRoom(
      tester,
      date: DateTime(2026, 8, 10),
    );

    await _selectPrototypeOperation(tester, 'prototypeReset');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('最初から'));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(harness.date.today, DateTime(2026, 8, 7));
    expect(harness.read.readLetterIds, isEmpty);
    expect(harness.shizuku.currentShizuku, 0);
    expect(harness.shizuku.rewardedLetterIds, isEmpty);
    expect(harness.catalog.purchasedFurnitureIds, isEmpty);
    expect(harness.placed.placedFurnitureIds, isEmpty);
    expect(find.byType(RoomPage), findsOneWidget);

    await tester.pump();
    expect(
      harness.read.deliveredLetterIdOn(DateTime(2026, 8, 7)),
      'tutorial_001',
    );
    expect(find.byKey(const ValueKey('postArrivalGlow')), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 4350));
    expect(find.byKey(const ValueKey('roomLetterLayer')), findsOneWidget);

    await harness.read.markAsRead(
      'tutorial_001',
      receivedDate: DateTime(2026, 8, 7),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('bottleTapArea')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(harness.read.hasOpenedTutorialBottle, isTrue);
    expect(find.text('集めた雫で、好きなときに家具を迎えられます。'), findsOneWidget);
  });

  testWidgets('reset失敗時は中継画面で再試行できる', (tester) async {
    final repository = _FailOncePurchasedRepository();
    final harness = await _pumpPrototypeRoom(
      tester,
      date: DateTime(2026, 8, 10),
      purchasedRepository: repository,
    );

    await _selectPrototypeOperation(tester, 'prototypeReset');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('最初から'));
    await tester.pump();
    await tester.pump();

    expect(find.text('初期化に失敗しました'), findsOneWidget);
    expect(find.text('もう一度試す'), findsOneWidget);
    expect(harness.date.today, DateTime(2026, 8, 10));

    await tester.tap(find.text('もう一度試す'));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(repository.clearCallCount, 2);
    expect(harness.date.today, DateTime(2026, 8, 7));
    expect(find.byType(RoomPage), findsOneWidget);
  });

  testWidgets('配置load失敗状態でもresetして空配置を再読込できる', (tester) async {
    final placedRepository = _BrokenUntilClearedPlacedRepository();
    final harness = await _pumpPrototypeRoom(
      tester,
      placedRepository: placedRepository,
      loadPlacedProvider: false,
    );
    await expectLater(harness.placed.load(), throwsStateError);

    await _selectPrototypeOperation(tester, 'prototypeReset');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('最初から'));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(RoomPage), findsOneWidget);
    expect(harness.placed.isLoaded, isTrue);
    expect(harness.placed.placedFurnitureIds, isEmpty);

    final recreatedProvider = PlacedFurnitureProvider(placedRepository);
    await recreatedProvider.load();
    expect(recreatedProvider.placedFurnitureIds, isEmpty);
  });
}

Future<void> _selectPrototypeOperation(
  WidgetTester tester,
  String operationKey,
) => _selectPrototypeMenuItem(tester, find.byKey(ValueKey(operationKey)));

Future<void> _openPrototypeMenu(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('prototypeControls')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> _selectPrototypeMenuItem(
  WidgetTester tester,
  Finder operation,
) async {
  await _openPrototypeMenu(tester);
  await tester.ensureVisible(operation);
  await tester.tap(operation);
  await tester.pump();
}

Future<_PrototypeHarness> _pumpPrototypeRoom(
  WidgetTester tester, {
  DateTime? date,
  DateTime? realDate,
  bool legacy = false,
  bool startInPrototype = true,
  PurchasedFurnitureRepository? purchasedRepository,
  PlacedFurnitureRepository? placedRepository,
  bool loadPlacedProvider = true,
  WeatherRepository? weatherRepository,
}) async {
  SharedPreferences.setMockInitialValues({
    if (!legacy) 'prototypeDateModeEnabled': startInPrototype,
    'prototypeDate': (date ?? DateTime(2026, 8, 7)).toIso8601String(),
    'readLetterState': jsonEncode({
      'version': legacy ? 3 : 2,
      if (legacy) 'hasOpenedTutorialBottle': true,
      if (legacy) 'tutorialCompleted': true,
      'receivedLetters': {'tutorial_001': '2026-08-07'},
      'deliveredLetters': {'2026-08-07': 'tutorial_001'},
    }),
    'shizukuState': jsonEncode({
      'version': 1,
      'currentShizuku': 20,
      'rewardedLetterIds': ['tutorial_001'],
    }),
    'purchasedFurnitureIds': ['wooden_mug', 'ink_bottle'],
    'placedFurnitureIds': jsonEncode({
      'living_room_desk_surface_left': 'wooden_mug',
      'living_room_desk_surface_right': 'ink_bottle',
    }),
  });

  final read = ReadLetterProvider(ReadLetterRepository());
  final shizuku = ShizukuProvider(ShizukuRepository());
  final catalog = CatalogProvider(
    purchasedRepository ?? PurchasedFurnitureRepository(),
  );
  final placed = PlacedFurnitureProvider(
    placedRepository ?? PlacedFurnitureRepository(),
  );
  final appDate = AppDateProvider(
    AppDateRepository(),
    now: realDate == null && date == null ? null : () => realDate ?? date!,
  );
  await Future.wait([
    read.load(),
    shizuku.load(),
    catalog.load(),
    if (loadPlacedProvider) placed.load(),
    appDate.load(),
  ]);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: read),
        ChangeNotifierProvider.value(value: shizuku),
        ChangeNotifierProvider.value(value: catalog),
        ChangeNotifierProvider.value(value: placed),
        ChangeNotifierProvider.value(value: appDate),
        ChangeNotifierProvider(
          create: (_) =>
              WeatherProvider(weatherRepository ?? _RainWeatherRepository()),
        ),
      ],
      child: MaterialApp(
        home: RoomPage(
          letterRepository: _PrototypeLetterRepository(),
          furnitureRepository: _EmptyFurnitureRepository(),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();

  return _PrototypeHarness(read, shizuku, catalog, placed, appDate);
}

class _PrototypeHarness {
  const _PrototypeHarness(
    this.read,
    this.shizuku,
    this.catalog,
    this.placed,
    this.date,
  );

  final ReadLetterProvider read;
  final ShizukuProvider shizuku;
  final CatalogProvider catalog;
  final PlacedFurnitureProvider placed;
  final AppDateProvider date;
}

class _BrokenUntilClearedPlacedRepository extends PlacedFurnitureRepository {
  bool _isBroken = true;

  @override
  Future<Map<String, String>> loadPlacedFurnitureIds() async {
    if (_isBroken) {
      throw StateError('placed furniture load failed');
    }
    return {};
  }

  @override
  Future<void> clear() async {
    _isBroken = false;
  }
}

class _PrototypeLetterRepository extends LetterRepository {
  @override
  Future<List<LetterSummary>> getSummaries() async => const [
    LetterSummary(
      id: 'tutorial_001',
      title: 'tutorial',
      bodyAssetPath: 'assets/letters/tutorial_001.md',
      requiredSeason: SeasonType.summer,
      requiredWeather: WeatherType.rain,
    ),
    LetterSummary(
      id: 'letter_01',
      title: 'letter',
      bodyAssetPath: 'assets/letters/letter_01.md',
      requiredSeason: SeasonType.summer,
      requiredWeather: WeatherType.rain,
    ),
    LetterSummary(
      id: 'spring_01',
      title: 'spring',
      bodyAssetPath: 'assets/letters/spring_01.md',
      requiredSeason: SeasonType.spring,
      requiredWeather: WeatherType.rain,
    ),
    LetterSummary(
      id: 'autumn_01',
      title: 'autumn',
      bodyAssetPath: 'assets/letters/autumn_01.md',
      requiredSeason: SeasonType.autumn,
      requiredWeather: WeatherType.rain,
    ),
    LetterSummary(
      id: 'winter_01',
      title: 'winter',
      bodyAssetPath: 'assets/letters/winter_01.md',
      requiredSeason: SeasonType.winter,
      requiredWeather: WeatherType.rain,
    ),
  ];
}

class _EmptyFurnitureRepository extends FurnitureRepository {
  @override
  Future<List<Furniture>> getAll() async => [];
}

class _RainWeatherRepository extends WeatherRepository {
  @override
  Future<WeatherType?> getByDate(DateTime date) async => WeatherType.rain;
}

class _MapWeatherRepository extends WeatherRepository {
  _MapWeatherRepository(this.weatherByDate);

  final Map<DateTime, WeatherType> weatherByDate;

  @override
  Future<WeatherType?> getByDate(DateTime date) async {
    return weatherByDate[DateTime(date.year, date.month, date.day)];
  }
}

class _FailOncePurchasedRepository extends PurchasedFurnitureRepository {
  int clearCallCount = 0;

  @override
  Future<Set<String>> loadPurchasedFurnitureIds() async => {'wooden_mug'};

  @override
  Future<void> clear() async {
    clearCallCount++;
    if (clearCallCount == 1) {
      throw StateError('clear failed');
    }
  }
}
