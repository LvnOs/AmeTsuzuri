import 'package:flutter/material.dart';

const roomSoundPaused = '雨音 一時停止';
const roomPrototypeLabel = 'テスト';
const roomWeatherCredit = '天気データ：Open-Meteo';
const roomEditLabel = '模様替え';
const roomEditActive = '模様替え中';
const roomEditDone = 'おわる';

const roomControlInk = Color(0xFF554D43);
const roomControlTextStyle = TextStyle(
  fontSize: 13,
  fontWeight: FontWeight.w500,
  height: 1.2,
);
const roomControlSubtitleStyle = TextStyle(
  fontSize: 10,
  fontWeight: FontWeight.w500,
  height: 1.05,
);
const roomCreditStyle = TextStyle(
  fontSize: 10,
  color: roomControlInk,
  decoration: TextDecoration.underline,
);
const roomControlTarget = 44.0;

class RoomControlButton extends TextButton {
  RoomControlButton({
    super.key,
    required String label,
    required IconData icon,
    required super.onPressed,
    bool selected = false,
    String? subtitle,
    bool excludeLabelFromSemantics = false,
  }) : super(
         style: TextButton.styleFrom(
           padding: EdgeInsets.zero,
           minimumSize: const Size.square(roomControlTarget),
           tapTargetSize: MaterialTapTargetSize.shrinkWrap,
           shape: RoundedRectangleBorder(
             borderRadius: BorderRadius.circular(12),
           ),
         ),
         child: ExcludeSemantics(
           excluding: excludeLabelFromSemantics,
           child: RoomControlFace(
             label: label,
             icon: icon,
             selected: selected,
             subtitle: subtitle,
           ),
         ),
       );
}

/// Paper face shared by TextButton and the Prototype popup trigger.
class RoomControlFace extends StatelessWidget {
  const RoomControlFace({
    super.key,
    required this.label,
    required this.icon,
    this.selected = false,
    this.subtitle,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final ink = selected ? const Color(0xFF596C51) : roomControlInk;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Container(
        constraints: const BoxConstraints(
          minHeight: 36,
          minWidth: roomControlTarget,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: const Color(0xE6FFF8E8),
          border: Border.all(color: selected ? ink : const Color(0xFFB2A18A)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: ink),
            const SizedBox(width: 4),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (subtitle case final status?)
                    Text(
                      status,
                      style: roomControlSubtitleStyle.copyWith(color: ink),
                    ),
                  Text(label, style: roomControlTextStyle.copyWith(color: ink)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
