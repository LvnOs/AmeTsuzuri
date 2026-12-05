import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'room_control_style.dart';
import 'room_rearrange_overlay.dart';

class RoomControlLayout extends StatelessWidget {
  const RoomControlLayout({
    super.key,
    required this.room,
    required this.sound,
    required this.settings,
    required this.credit,
    required this.rearrange,
  });

  final Widget room;
  final Widget? sound;
  final Widget settings;
  final Widget? credit;
  final Widget? rearrange;

  static const _aspectRatio = 390 / 700;
  static const _minimumRoomWidth = 200.0;
  static const _rearrangeAlignment = Alignment(1, 0.78);
  static const _edge = 6.0;
  static const _horizontalEdge = 3.0;
  static const _gap = 4.0;
  static const _inRoomMargin = 10.0;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    Size measure(String text, double size, double lineHeight) {
      // Measure the Latin characters separately. The Japanese labels use
      // full-width glyphs, so the layout does not wait for the fallback font.
      final fullWidth = RegExp(r'[^\x00-\x7F]');
      final painter = TextPainter(
        text: TextSpan(
          text: text.replaceAll(fullWidth, ''),
          style: TextStyle(
            fontSize: size,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.1,
          ),
        ),
        textDirection: direction,
        textScaler: scaler,
      )..layout();
      final em = scaler.scale(size);
      final width = painter.width + fullWidth.allMatches(text).length * em;
      painter.dispose();
      return Size(width, em * lineHeight);
    }

    // Icon, gap, padding, borders and 2 px of rounding allowance.
    double labelWidth(String label) => measure(label, 13, 1.2).width + 40;
    final soundWidth = labelWidth(roomSoundPaused);
    final settingsWidth = labelWidth(roomPrototypeLabel);
    final creditWidth = measure(roomWeatherCredit, 10, 1.2).width + 14;
    final editWidth = math.max(
      labelWidth(roomEditLabel),
      measure(roomEditActive, 10, 1.05).width + 40,
    );
    final topHeight = math.max(
      roomControlTarget,
      measure(roomSoundPaused, 13, 1.2).height + 14,
    );
    final creditHeight = math.max(
      roomControlTarget,
      measure(roomWeatherCredit, 10, 1.2).height + 11,
    );
    final editHeight = math.max(
      roomControlTarget,
      measure(roomEditDone, 13, 1.2).height +
          measure(roomEditActive, 10, 1.05).height +
          14,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final screen = Offset.zero & constraints.biggest;
        final stackedTop =
            soundWidth + settingsWidth + 2 * _horizontalEdge + _gap >
            screen.width;
        final stackedBottom =
            creditWidth + editWidth + 2 * _horizontalEdge + _gap > screen.width;
        final topBand =
            _edge + topHeight + _gap + (stackedTop ? topHeight + _gap : 0);
        final bottomBand =
            _edge +
            math.max(creditHeight, editHeight) +
            _gap +
            (stackedBottom ? math.min(creditHeight, editHeight) + _gap : 0);

        Rect fitRoom(double top, double bottom) {
          final height = math.max(0.0, screen.height - top - bottom);
          final width = math.min(screen.width, height * _aspectRatio);
          final roomHeight = width / _aspectRatio;
          final centerTop = (screen.height - roomHeight) / 2;
          // Keep the original center when the controls fit in existing space.
          final roomTop = centerTop.clamp(
            top,
            math.max(top, screen.height - bottom - roomHeight),
          );
          return Rect.fromLTWH(
            (screen.width - width) / 2,
            roomTop.toDouble(),
            width,
            roomHeight,
          );
        }

        var roomBounds = fitRoom(0, 0);
        final sideGutters =
            roomBounds.left >=
            math.max(
                  math.max(soundWidth, creditWidth),
                  math.max(settingsWidth, editWidth),
                ) +
                _edge +
                _gap;
        bool inRoomTop(Rect room) {
          final left = Rect.fromLTWH(
            room.left + _inRoomMargin,
            room.top + _edge,
            soundWidth,
            topHeight,
          );
          final right = Rect.fromLTWH(
            room.right - _inRoomMargin - settingsWidth,
            room.top + _edge,
            settingsWidth,
            topHeight,
          );
          // The tutorial guide can start at 10% even when rearrange is hidden.
          return !left.overlaps(right) &&
              left.bottom <= room.top + room.height * 0.10 &&
              _clearOfSlots(room, left, right);
        }

        bool inRoomBottom(Rect room) {
          final left = Rect.fromLTWH(
            room.left + _inRoomMargin,
            room.bottom - _gap - creditHeight,
            creditWidth,
            creditHeight,
          );
          final right = Rect.fromLTWH(
            room.right - _inRoomMargin - editWidth,
            room.top +
                (room.height - editHeight) * (_rearrangeAlignment.y + 1) / 2,
            editWidth,
            editHeight,
          );
          return !left.overlaps(right) &&
              room.contains(left.topLeft) &&
              room.contains(right.topLeft) &&
              _clearOfSlots(room, left, right);
        }

        final topOutside = !inRoomTop(roomBounds);
        var bottomOutside = !inRoomBottom(roomBounds);
        final reserveTop = !sideGutters && topOutside ? topBand : 0.0;
        if (!sideGutters) {
          bottomOutside =
              bottomOutside || !inRoomBottom(fitRoom(reserveTop, 0));
          final reserveBottom = bottomOutside ? bottomBand : 0.0;
          // Reserving the lower band can also make the upper Room area unsafe.
          final finalTop = !inRoomTop(fitRoom(reserveTop, reserveBottom))
              ? topBand
              : reserveTop;
          roomBounds = fitRoom(finalTop, reserveBottom);
        }
        var upperOutside = topOutside || !inRoomTop(roomBounds);
        final scrollRoom =
            roomBounds.width < math.min(_minimumRoomWidth, screen.width);
        if (scrollRoom) {
          // Keep the controls reachable while the room scrolls within the bands.
          upperOutside = true;
          bottomOutside = true;
          roomBounds = fitRoom(topBand, bottomBand);
        }
        final scrollViewport = Rect.fromLTWH(
          0,
          topBand,
          screen.width,
          math.max(0.0, screen.height - topBand - bottomBand),
        );
        final contentWidth = math.min(_minimumRoomWidth, screen.width);

        final leftIn = roomBounds.left + _inRoomMargin;
        final rightIn = screen.width - roomBounds.right + _inRoomMargin;
        final topSide = upperOutside && sideGutters;
        final bottomSide = bottomOutside && sideGutters;
        final upperY = scrollRoom
            ? _edge
            : upperOutside && !topSide
            ? math.max(_edge, roomBounds.top - topBand + _edge)
            : roomBounds.top + _edge;
        final lowerY = scrollRoom
            ? scrollViewport.bottom + _gap
            : bottomOutside && !bottomSide
            ? roomBounds.bottom + _gap
            : roomBounds.bottom - _gap - math.max(creditHeight, editHeight);

        Widget leftControl(
          Widget child, {
          required double y,
          required bool side,
          required bool inside,
        }) {
          return Positioned(
            top: y,
            left: side
                ? null
                : inside
                ? leftIn
                : _horizontalEdge,
            right: side ? screen.width - roomBounds.left + _gap : null,
            child: child,
          );
        }

        Widget rightControl(
          Widget child, {
          required double y,
          required bool side,
          required bool inside,
        }) {
          return Positioned(
            top: y,
            right: side
                ? null
                : inside
                ? rightIn
                : _horizontalEdge,
            left: side ? roomBounds.right + _gap : null,
            child: child,
          );
        }

        return Stack(
          children: [
            if (scrollRoom)
              Positioned.fromRect(
                rect: scrollViewport,
                child: SingleChildScrollView(
                  key: const ValueKey('roomScroll'),
                  primary: false,
                  child: Center(
                    child: SizedBox(
                      key: const ValueKey('roomScene'),
                      width: contentWidth,
                      height: contentWidth / _aspectRatio,
                      child: room,
                    ),
                  ),
                ),
              )
            else
              Positioned.fromRect(
                key: const ValueKey('roomScene'),
                rect: roomBounds,
                child: room,
              ),
            if (sound case final button?)
              leftControl(
                button,
                y: upperY,
                side: topSide,
                inside: !upperOutside,
              ),
            rightControl(
              settings,
              y:
                  upperY +
                  (upperOutside && !topSide && stackedTop
                      ? topHeight + _gap
                      : 0),
              side: topSide,
              inside: !upperOutside,
            ),
            if (credit case final link?)
              leftControl(
                link,
                y: bottomOutside
                    ? lowerY
                    : roomBounds.bottom - _gap - creditHeight,
                side: bottomSide,
                inside: !bottomOutside,
              ),
            if (rearrange case final button?)
              if (bottomOutside)
                rightControl(
                  button,
                  y:
                      lowerY +
                      (!bottomSide && stackedBottom ? creditHeight + _gap : 0),
                  side: bottomSide,
                  inside: false,
                )
              else
                // Align uses the actual control height for the B-3 position.
                Positioned.fromRect(
                  rect: roomBounds,
                  child: Align(
                    alignment: _rearrangeAlignment,
                    child: Padding(
                      padding: const EdgeInsets.only(right: _inRoomMargin),
                      child: button,
                    ),
                  ),
                ),
          ],
        );
      },
    );
  }

  bool _clearOfSlots(Rect room, Rect left, Rect right) {
    return roomRearrangeSlotIds.every((id) {
      final slot = roomRearrangeSlotBounds(id, room);
      return !slot.overlaps(left) && !slot.overlaps(right);
    });
  }
}
