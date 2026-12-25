import 'dart:ui' as ui;

import 'package:ame_tsuzuri/features/furniture/model/furniture.dart';
import 'package:ame_tsuzuri/features/furniture/repository/furniture_repository.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _deskSurfaceLeftSlotId = 'living_room_desk_surface_left';
const _deskSurfaceRightSlotId = 'living_room_desk_surface_right';
const _windowShelfDecorSlotId = 'living_room_window_shelf_decor';
const _windowHangingDecorSlotId = 'living_room_window_hanging_decor';
const _floorRugSlotId = 'living_room_floor_rug';
const _chairSlotId = 'living_room_chair';
const _curtainSlotId = 'living_room_window_curtain';
const _windowVaseSlotId = 'living_room_window_vase';
const _deskFurnitureIds = {'wooden_mug', 'ink_bottle', 'wooden_fox_figure'};
const _windowFurnitureIds = {
  'small_houseplant',
  'wooden_bird_figure',
  'small_glass_ornament',
};
const _hangingFurnitureIds = {'wind_chime', 'teru_teru_bozu', 'moon_mobile'};
const _flowerFurnitureIds = {
  'small_white_flower',
  'blue_violet_flower',
  'pale_yellow_flower',
};
const _curtainFurnitureIds = {
  'white_linen_curtains',
  'beige_curtains',
  'deep_green_curtains',
  'rain_blue_curtains',
};
const _newFurnitureIds = {
  'small_hourglass',
  'leather_journal',
  'porcelain_trinket_dish',
  'fern_ceramic_pot',
  'ceramic_rabbit',
  'miniature_cottage',
  'pink_cosmos_flower',
  'orange_calendula_flower',
  'lily_of_valley',
  'brass_leaf_charm',
  'wooden_star_hanging',
  'straw_ring_hanging',
  'botanical_curtains',
  'striped_linen_curtains',
  'gingham_curtains',
  'braided_jute_rug',
  'leaf_pattern_rug',
  'striped_oval_rug',
  'spindle_back_chair',
  'rush_seat_chair',
  'linen_armchair',
};
const _publicFurnitureIds = {
  ..._newFurnitureIds,
  ..._deskFurnitureIds,
  ..._windowFurnitureIds,
  ..._hangingFurnitureIds,
  ..._flowerFurnitureIds,
  ..._curtainFurnitureIds,
  'round_rug',
  'rectangular_rug',
  'patchwork_rug',
  'wooden_chair',
  'cushioned_chair',
  'rocking_chair',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('FurnitureRepositoryのv0.2.0 MVPマスター', () {
    late List<Furniture> furnitures;

    setUpAll(() async {
      furnitures = await FurnitureRepository().getAll();
    });

    test('既存49件に21件を追加した全70件の家具定義を維持する', () {
      expect(furnitures, hasLength(70));
    });

    test('指定された43件の家具だけが初期公開される', () {
      final availableIds = furnitures
          .where((furniture) => furniture.initialAvailable)
          .map((furniture) => furniture.id)
          .toSet();

      expect(availableIds, _publicFurnitureIds);
    });

    test('追加家具21点は各配置カテゴリに3点、価格・サイズ・画像規約を維持する', () async {
      const groups = [
        (
          ids: ['small_hourglass', 'leather_journal', 'porcelain_trinket_dish'],
          slots: [
            'living_room_desk_surface_left',
            'living_room_desk_surface_right',
          ],
          price: 30,
          size: 'small',
          directory: 'furniture/desk',
          dimensions: (384, 256),
        ),
        (
          ids: ['fern_ceramic_pot', 'ceramic_rabbit', 'miniature_cottage'],
          slots: ['living_room_window_shelf_decor'],
          price: 30,
          size: 'small',
          directory: 'furniture/window',
          dimensions: (256, 240),
        ),
        (
          ids: [
            'pink_cosmos_flower',
            'orange_calendula_flower',
            'lily_of_valley',
          ],
          slots: ['living_room_window_vase'],
          price: 10,
          size: 'small',
          directory: 'furniture/window',
          dimensions: (256, 384),
        ),
        (
          ids: [
            'brass_leaf_charm',
            'wooden_star_hanging',
            'straw_ring_hanging',
          ],
          slots: ['living_room_window_hanging_decor'],
          price: 30,
          size: 'small',
          directory: 'furniture/hanging',
          dimensions: (256, 384),
        ),
        (
          ids: [
            'botanical_curtains',
            'striped_linen_curtains',
            'gingham_curtains',
          ],
          slots: ['living_room_window_curtain'],
          price: 70,
          size: 'large',
          directory: 'furniture/curtain',
          dimensions: (1024, 683),
        ),
        (
          ids: ['braided_jute_rug', 'leaf_pattern_rug', 'striped_oval_rug'],
          slots: ['living_room_floor_rug'],
          price: 70,
          size: 'large',
          directory: 'furniture/rug',
          dimensions: (768, 512),
        ),
        (
          ids: ['spindle_back_chair', 'rush_seat_chair', 'linen_armchair'],
          slots: ['living_room_chair'],
          price: 50,
          size: 'large',
          directory: 'furniture/chair',
          dimensions: (512, 679),
        ),
      ];
      for (final group in groups) {
        expect(group.ids, hasLength(3));
        for (final id in group.ids) {
          final item = furnitures.singleWhere((f) => f.id == id);
          expect(item.initialAvailable, isTrue, reason: id);
          expect(item.price, group.price, reason: id);
          expect(item.size, group.size, reason: id);
          expect(item.slotIds, group.slots, reason: id);
          expect(item.imagePath, '${group.directory}/$id.png');
          final asset = await rootBundle.load(
            'assets/images/${item.imagePath}',
          );
          final codec = await ui.instantiateImageCodec(
            asset.buffer.asUint8List(asset.offsetInBytes, asset.lengthInBytes),
          );
          final image = (await codec.getNextFrame()).image;
          addTearDown(codec.dispose);
          addTearDown(image.dispose);
          expect((image.width, image.height), group.dimensions, reason: id);
          final pixels = (await image.toByteData())!;
          var hasTransparentPixel = false;
          var hasOpaquePixel = false;
          for (var i = 3; i < pixels.lengthInBytes; i += 4) {
            final alpha = pixels.getUint8(i);
            hasTransparentPixel |= alpha == 0;
            hasOpaquePixel |= alpha > 240;
            if (hasTransparentPixel && hasOpaquePixel) break;
          }
          expect(hasTransparentPixel && hasOpaquePixel, isTrue, reason: id);
        }
      }
      expect(furnitures.map((f) => f.id).toSet(), hasLength(70));
    });

    test('正式3家具は30雫で机上Aと机上Bだけへ配置できる', () {
      for (final id in _deskFurnitureIds) {
        final furniture = furnitures.singleWhere((item) => item.id == id);

        expect(furniture.price, 30, reason: id);
        expect(furniture.initialAvailable, isTrue, reason: id);
        expect(furniture.slotIds, const [
          _deskSurfaceLeftSlotId,
          _deskSurfaceRightSlotId,
        ], reason: id);
      }
    });

    test('窓辺A家具3種は30滴で窓辺Aだけに配置できる', () {
      const expectedNames = {
        'small_houseplant': '小さな観葉植物',
        'wooden_bird_figure': '木の小鳥',
        'small_glass_ornament': 'ガラス細工',
      };
      const expectedImages = {
        'small_houseplant': 'furniture/window/small_houseplant.png',
        'wooden_bird_figure': 'furniture/window/wooden_bird.png',
        'small_glass_ornament': 'furniture/window/glass_ornament.png',
      };

      for (final id in _windowFurnitureIds) {
        final furniture = furnitures.singleWhere((item) => item.id == id);

        expect(furniture.name, expectedNames[id], reason: id);
        expect(furniture.price, 30, reason: id);
        expect(furniture.initialAvailable, isTrue, reason: id);
        expect(furniture.slotIds, const [_windowShelfDecorSlotId], reason: id);
        expect(furniture.imagePath, expectedImages[id], reason: id);
      }
    });

    test('吊り飾り家具3種は30滴で吊り飾りだけに配置できる', () {
      const expectedNames = {
        'wind_chime': '風鈴',
        'teru_teru_bozu': 'てるてる坊主',
        'moon_mobile': '月のモビール',
      };
      const expectedImages = {
        'wind_chime': 'furniture/hanging/wind_chime.png',
        'teru_teru_bozu': 'furniture/hanging/teru_teru_bozu.png',
        'moon_mobile': 'furniture/hanging/moon_mobile.png',
      };

      for (final id in _hangingFurnitureIds) {
        final furniture = furnitures.singleWhere((item) => item.id == id);

        expect(furniture.name, expectedNames[id], reason: id);
        expect(furniture.price, 30, reason: id);
        expect(furniture.initialAvailable, isTrue, reason: id);
        expect(furniture.slotIds, const [
          _windowHangingDecorSlotId,
        ], reason: id);
        expect(furniture.imagePath, expectedImages[id], reason: id);
      }
    });

    test('花3種は10滴で一輪挿しだけに配置できる', () {
      const expected = {
        'small_white_flower': (
          '白い小花',
          'furniture/window/small_white_flower.png',
        ),
        'blue_violet_flower': (
          '青紫の花',
          'furniture/window/blue_violet_flower.png',
        ),
        'pale_yellow_flower': (
          '淡い黄色の花',
          'furniture/window/pale_yellow_flower.png',
        ),
      };

      for (final entry in expected.entries) {
        final furniture = furnitures.singleWhere(
          (item) => item.id == entry.key,
        );
        expect(furniture.name, entry.value.$1, reason: entry.key);
        expect(furniture.price, 10, reason: entry.key);
        expect(furniture.size, 'small', reason: entry.key);
        expect(furniture.initialAvailable, isTrue, reason: entry.key);
        expect(furniture.slotIds, const [_windowVaseSlotId], reason: entry.key);
        expect(furniture.imagePath, entry.value.$2, reason: entry.key);
      }
    });

    test('無地の丸ラグは70滴でラグslotだけに配置できる', () {
      final rug = furnitures.singleWhere((item) => item.id == 'round_rug');

      expect(rug.name, '無地の丸ラグ');
      expect(rug.price, 70);
      expect(rug.size, 'large');
      expect(rug.initialAvailable, isTrue);
      expect(rug.slotIds, const [_floorRugSlotId]);
      expect(rug.imagePath, 'furniture/rug/round_rug.png');
    });

    test('淡いチェックの四角ラグは70滴でラグslotだけに配置できる', () {
      final rug = furnitures.singleWhere(
        (item) => item.id == 'rectangular_rug',
      );

      expect(rug.name, '淡いチェックの四角ラグ');
      expect(rug.price, 70);
      expect(rug.size, 'large');
      expect(rug.initialAvailable, isTrue);
      expect(rug.slotIds, const [_floorRugSlotId]);
      expect(rug.imagePath, 'furniture/rug/check_rug.png');
    });

    test('パッチワークラグは70滴でラグslotだけに配置できる', () {
      final rug = furnitures.singleWhere((item) => item.id == 'patchwork_rug');

      expect(rug.name, 'パッチワークラグ');
      expect(rug.price, 70);
      expect(rug.size, 'large');
      expect(rug.initialAvailable, isTrue);
      expect(rug.slotIds, const [_floorRugSlotId]);
      expect(rug.imagePath, 'furniture/rug/patchwork_rug.png');
    });

    test('パッチワークラグのAssetは768×512で周囲が透過する', () async {
      final asset = await rootBundle.load(
        'assets/images/furniture/rug/patchwork_rug.png',
      );
      final codec = await ui.instantiateImageCodec(
        asset.buffer.asUint8List(asset.offsetInBytes, asset.lengthInBytes),
      );
      addTearDown(codec.dispose);
      final image = (await codec.getNextFrame()).image;
      addTearDown(image.dispose);

      expect((image.width, image.height), (768, 512));
      final pixels = (await image.toByteData())!;
      for (final (x, y) in [(0, 0), (767, 0), (0, 511), (767, 511)]) {
        expect(pixels.getUint8((y * image.width + x) * 4 + 3), 0);
      }
      expect(
        pixels.getUint8((256 * image.width + 384) * 4 + 3),
        greaterThan(240),
      );
    });

    test('MVP対象外の代表家具は非公開だがマスターに残る', () {
      final teaCup = furnitures.singleWhere((item) => item.id == 'tea_cup');

      expect(teaCup.initialAvailable, isFalse);
      expect(teaCup.slotIds, isNotEmpty);
    });
    test('公開カーテン4種は70滴でカーテンslotだけに配置できる', () {
      const expected = {
        'white_linen_curtains': (
          '白いリネンのカーテン',
          'furniture/curtain/white_linen_curtains.png',
        ),
        'beige_curtains': ('ベージュのカーテン', 'furniture/curtain/beige_curtains.png'),
        'deep_green_curtains': (
          '深緑のカーテン',
          'furniture/curtain/deep_green_curtains.png',
        ),
        'rain_blue_curtains': (
          '雨色のカーテン',
          'furniture/curtain/rain_blue_curtains.png',
        ),
      };

      for (final entry in expected.entries) {
        final furniture = furnitures.singleWhere(
          (item) => item.id == entry.key,
        );
        expect(furniture.name, entry.value.$1, reason: entry.key);
        expect(furniture.price, 70, reason: entry.key);
        expect(furniture.size, 'large', reason: entry.key);
        expect(furniture.initialAvailable, isTrue, reason: entry.key);
        expect(furniture.slotIds, const [_curtainSlotId], reason: entry.key);
        expect(furniture.imagePath, entry.value.$2, reason: entry.key);
      }
    });

    test('chair 3種は50滴でchair slotだけに配置できる', () {
      const expected = {
        'wooden_chair': ('木製チェア', 'furniture/chair/wooden_chair.png'),
        'cushioned_chair': (
          'クッション付きチェア',
          'furniture/chair/cushioned_chair.png',
        ),
        'rocking_chair': ('ロッキングチェア', 'furniture/chair/rocking_chair.png'),
      };

      for (final entry in expected.entries) {
        final furniture = furnitures.singleWhere(
          (item) => item.id == entry.key,
        );
        expect(furniture.name, entry.value.$1, reason: entry.key);
        expect(furniture.price, 50, reason: entry.key);
        expect(furniture.size, 'large', reason: entry.key);
        expect(furniture.initialAvailable, isTrue, reason: entry.key);
        expect(furniture.slotIds, const [_chairSlotId], reason: entry.key);
        expect(furniture.imagePath, entry.value.$2, reason: entry.key);
      }
    });
  });
}
