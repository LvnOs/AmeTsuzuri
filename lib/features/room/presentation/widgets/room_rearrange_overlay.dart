import 'package:flutter/material.dart';

import 'room_control_style.dart';

const roomRearrangeSlotIds = [
  'living_room_desk_surface_left',
  'living_room_desk_surface_right',
  'living_room_window_shelf_decor',
  'living_room_window_hanging_decor',
  'living_room_window_vase',
  'living_room_window_curtain',
  'living_room_floor_rug',
  'living_room_chair',
];

String roomRearrangeSlotLabel(String slotId) => _slotGeometry(slotId).label;

Rect roomRearrangeSlotBounds(String slotId, Rect room) {
  final geometry = _slotGeometry(slotId);
  return geometry.alignment.inscribe(
    Size(
      room.width * geometry.widthFactor,
      room.height * geometry.heightFactor,
    ),
    room,
  );
}

class RoomRearrangeOverlay extends StatelessWidget {
  const RoomRearrangeOverlay({
    super.key,
    required this.visibleSlotIds,
    required this.selectedSlotId,
    required this.onSelectSlot,
  });

  final Iterable<String> visibleSlotIds;
  final String? selectedSlotId;
  final ValueChanged<String> onSelectSlot;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const AbsorbPointer(
        key: ValueKey('rearrangeInteractionBlocker'),
        child: ColoredBox(color: Colors.transparent),
      ),
      Stack(
        key: const ValueKey('rearrangeSlotLayer'),
        fit: StackFit.expand,
        children: [
          for (final slotId in visibleSlotIds)
            _RearrangeSlotTarget(
              slotId: slotId,
              geometry: _slotGeometry(slotId),
              isSelected: selectedSlotId == slotId,
              onTap: () => onSelectSlot(slotId),
            ),
        ],
      ),
    ],
  );
}

class RoomRearrangeButton extends StatelessWidget {
  const RoomRearrangeButton({
    super.key,
    required this.active,
    required this.saving,
    required this.onPressed,
  });

  final bool active;
  final bool saving;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    key: const ValueKey('rearrangeModeSemantics'),
    label: active ? '模様替えを終了' : '模様替えを開始',
    enabled: !saving,
    child: RoomControlButton(
      key: const ValueKey('rearrangeModeButton'),
      label: active ? roomEditDone : roomEditLabel,
      subtitle: active ? roomEditActive : null,
      icon: active ? Icons.check : Icons.chair_outlined,
      selected: active,
      onPressed: saving ? null : onPressed,
      excludeLabelFromSemantics: true,
    ),
  );
}

class _RearrangeSlotTarget extends StatelessWidget {
  const _RearrangeSlotTarget({
    required this.slotId,
    required this.geometry,
    required this.isSelected,
    required this.onTap,
  });

  final String slotId;
  final _RearrangeSlotGeometry geometry;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: geometry.alignment,
      child: FractionallySizedBox(
        widthFactor: geometry.widthFactor,
        heightFactor: geometry.heightFactor,
        child: Semantics(
          identifier: 'room-furniture-slot-$slotId',
          button: true,
          selected: isSelected,
          label: '${geometry.label}を選ぶ',
          child: InkWell(
            key: ValueKey('rearrangeSlotTapArea-$slotId'),
            onTap: onTap,
            child: Center(
              child: SizedBox.square(
                key: ValueKey('rearrangeSlotMarker-$slotId'),
                dimension: isSelected ? 34 : 28,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: isSelected
                        ? const Color(0xEDFFF8E8)
                        : const Color(0xDFFFF8E8),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: isSelected
                            ? const Color(0x333D342B)
                            : const Color(0x223D342B),
                        blurRadius: isSelected ? 4 : 3,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: EdgeInsets.all(isSelected ? 2 : 1.75),
                    child: DecoratedBox(
                      key: ValueKey('rearrangeSlotMarkerInner-$slotId'),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? const Color(0xE6EFF0E6)
                            : const Color(0x94FFF8E8),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isSelected
                              ? const Color(0xFF596C51)
                              : const Color(0xB37E705E),
                          width: isSelected ? 1.8 : 1,
                        ),
                      ),
                      child: isSelected
                          ? const Center(
                              child: DecoratedBox(
                                key: ValueKey('rearrangeSelectedSlotIndicator'),
                                decoration: BoxDecoration(
                                  color: Color(0xFF596C51),
                                  shape: BoxShape.circle,
                                ),
                                child: SizedBox.square(dimension: 6),
                              ),
                            )
                          : null,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RearrangeSlotGeometry {
  const _RearrangeSlotGeometry({
    required this.label,
    required this.alignment,
    required this.widthFactor,
    required this.heightFactor,
  });

  final String label;
  final Alignment alignment;
  final double widthFactor;
  final double heightFactor;
}

_RearrangeSlotGeometry _slotGeometry(String slotId) {
  return switch (slotId) {
    'living_room_desk_surface_left' => const _RearrangeSlotGeometry(
      label: '机の左',
      alignment: Alignment(-0.64, 0.10),
      widthFactor: 0.24,
      heightFactor: 0.12,
    ),
    'living_room_desk_surface_right' => const _RearrangeSlotGeometry(
      label: '机の右',
      alignment: Alignment(0.67, 0.10),
      widthFactor: 0.24,
      heightFactor: 0.12,
    ),
    'living_room_window_shelf_decor' => const _RearrangeSlotGeometry(
      label: '窓棚',
      alignment: Alignment(-0.62, -0.24),
      widthFactor: 0.24,
      heightFactor: 0.13,
    ),
    'living_room_window_hanging_decor' => const _RearrangeSlotGeometry(
      label: '吊り飾り',
      alignment: Alignment(0.60, -0.88),
      widthFactor: 0.20,
      heightFactor: 0.20,
    ),
    'living_room_window_vase' => const _RearrangeSlotGeometry(
      label: '一輪挿し',
      alignment: Alignment(0.37, -0.25),
      widthFactor: 0.18,
      heightFactor: 0.18,
    ),
    'living_room_window_curtain' => const _RearrangeSlotGeometry(
      label: 'カーテン',
      alignment: Alignment(-0.88, -0.76),
      widthFactor: 0.20,
      heightFactor: 0.23,
    ),
    'living_room_floor_rug' => const _RearrangeSlotGeometry(
      label: 'ラグ',
      alignment: Alignment(0.10, 0.96),
      widthFactor: 0.30,
      heightFactor: 0.11,
    ),
    'living_room_chair' => const _RearrangeSlotGeometry(
      label: '椅子',
      alignment: Alignment(0, 0.64),
      widthFactor: 0.34,
      heightFactor: 0.22,
    ),
    _ => throw ArgumentError.value(slotId, 'slotId'),
  };
}
