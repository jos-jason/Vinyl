import 'package:flutter/material.dart';

/// One of the Library's ways in: a plain icon on the glaze and brushed circle
/// of the icon art (`tool/cut_ceramic.swift` paints its note out).
class LibraryIcon extends StatelessWidget {
  const LibraryIcon(this.icon, {super.key});

  final IconData icon;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 48,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Positioned.fill(child: Image.asset('assets/ceramic/dab.png', filterQuality: FilterQuality.medium)),
        // The dark teal of the note in the art.
        Icon(icon, size: 22, color: const Color(0xFF1F3B3C)),
      ],
    ),
  );
}
