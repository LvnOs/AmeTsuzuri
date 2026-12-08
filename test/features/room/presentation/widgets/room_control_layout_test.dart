import 'package:ame_tsuzuri/features/room/presentation/widgets/room_control_layout.dart';
import 'package:ame_tsuzuri/features/room/presentation/widgets/room_control_style.dart';
import 'package:ame_tsuzuri/features/room/presentation/widgets/room_rearrange_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const scene = ValueKey('testScene');
  const sound = ValueKey('testSound');
  const settings = ValueKey('testSettings');
  const credit = ValueKey('testCredit');
  const edit = ValueKey('rearrangeModeButton');
  const guide = ValueKey('testGuide');

  for (final size in const [
    Size(390, 844),
    Size(320, 640),
    Size(1280, 800),
    Size(320, 360),
    Size(844, 390),
  ]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets('Room controls at $size with text scale $scale', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final phonePortrait =
            size == const Size(390, 844) || size == const Size(320, 640);
        final safePadding = phonePortrait
            ? const EdgeInsets.only(top: 24, bottom: 16)
            : EdgeInsets.zero;
        tester.view.padding = FakeViewPadding(
          top: safePadding.top,
          bottom: safePadding.bottom,
        );
        addTearDown(tester.view.resetPadding);
        final pickedSlots = <String>[];
        Future<void> pump({
          bool active = false,
          bool attribution = true,
        }) async {
          await tester.pumpWidget(
            MaterialApp(
              builder: (_, child) => SafeArea(child: child!),
              home: Scaffold(
                body: MediaQuery(
                  data: MediaQueryData(
                    size: size,
                    textScaler: TextScaler.linear(scale),
                  ),
                  child: RoomControlLayout(
                    room: LayoutBuilder(
                      key: scene,
                      builder: (_, bounds) => Stack(
                        fit: StackFit.expand,
                        children: [
                          Positioned(
                            left: 16,
                            right: 16,
                            top: bounds.maxHeight * .10,
                            child: const Text('本棚を見てみましょう。', key: guide),
                          ),
                          if (active)
                            RoomRearrangeOverlay(
                              visibleSlotIds: roomRearrangeSlotIds,
                              selectedSlotId: null,
                              onSelectSlot: pickedSlots.add,
                            ),
                        ],
                      ),
                    ),
                    sound: RoomControlButton(
                      key: sound,
                      label: roomSoundPaused,
                      icon: Icons.pause_rounded,
                      onPressed: () {},
                    ),
                    settings: RoomControlButton(
                      key: settings,
                      label: roomPrototypeLabel,
                      icon: Icons.science_outlined,
                      onPressed: () {},
                    ),
                    credit: attribution
                        ? Container(
                            key: credit,
                            constraints: const BoxConstraints(minHeight: 44),
                            alignment: Alignment.bottomLeft,
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: const Text(
                              roomWeatherCredit,
                              style: roomCreditStyle,
                            ),
                          )
                        : null,
                    rearrange: RoomRearrangeButton(
                      active: active,
                      saving: false,
                      onPressed: () {},
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        await pump();
        final normalEdit = tester.getRect(find.byKey(edit));
        final normalRoom = tester.getRect(find.byKey(scene));
        await pump(active: true);
        final room = tester.getRect(find.byKey(scene));
        expect(room, normalRoom);
        expect(room.width / room.height, closeTo(390 / 700, .001));
        expect(room.width, greaterThanOrEqualTo(200));
        expect(
          find.byKey(const ValueKey('roomScroll')),
          size == const Size(320, 360) ? findsOneWidget : findsNothing,
        );
        final activeEdit = tester.getRect(find.byKey(edit));
        expect(
          (activeEdit.top - normalEdit.top).abs() < .5 ||
              (activeEdit.bottom - normalEdit.bottom).abs() < .5,
          isTrue,
        );
        expect(
          (activeEdit.right - normalEdit.right).abs() < .5 ||
              (activeEdit.left - normalEdit.left).abs() < .5,
          isTrue,
        );

        final controls = [
          sound,
          settings,
          credit,
          edit,
        ].map((key) => tester.getRect(find.byKey(key))).toList();
        for (var i = 0; i < controls.length; i++) {
          final rect = controls[i];
          expect(rect.width, greaterThanOrEqualTo(44));
          expect(rect.height, greaterThanOrEqualTo(44));
          expect(rect.top, greaterThanOrEqualTo(safePadding.top));
          expect(
            rect.bottom,
            lessThanOrEqualTo(size.height - safePadding.bottom),
          );
          for (final other in controls.skip(i + 1)) {
            expect(rect.overlaps(other), isFalse);
          }
        }
        final guideRect = tester.getRect(find.byKey(guide));
        expect(
          controls.take(2).any((rect) => rect.overlaps(guideRect)),
          isFalse,
        );

        final scroller = find.byKey(const ValueKey('roomScroll'));
        final sceneViewport = scroller.evaluate().isEmpty
            ? room
            : tester.getRect(scroller);
        for (final slot in roomRearrangeSlotIds) {
          final target = tester.getRect(
            find.byKey(ValueKey('rearrangeSlotTapArea-$slot')),
          );
          final visible = target.intersect(sceneViewport);
          if (!visible.isEmpty) {
            expect(controls.any((rect) => rect.overlaps(visible)), isFalse);
          }
          if (sceneViewport.contains(target.center)) {
            await tester.tapAt(target.center);
            expect(pickedSlots.last, slot);
          }
        }
        await pump(attribution: false);
        if (phonePortrait && scale == 1) {
          final roomWithoutCredit = tester.getRect(find.byKey(scene));
          final editWithoutCredit = tester.getRect(find.byKey(edit));
          // The existing top controls may need a band inside the SafeArea.
          expect(
            roomWithoutCredit.width,
            greaterThanOrEqualTo(size.width - 16),
          );
          expect(
            editWithoutCredit.bottomRight,
            roomWithoutCredit.bottomRight - const Offset(3, 4),
          );
          await pump(active: true, attribution: false);
          expect(tester.getRect(find.byKey(scene)), roomWithoutCredit);
          expect(
            tester.getRect(find.byKey(edit)).bottomRight,
            editWithoutCredit.bottomRight,
          );
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
