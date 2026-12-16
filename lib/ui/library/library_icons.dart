import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../ceramic.dart';
import '../theme.dart';

/// One of the Library's ways in: a plain icon on a bright turquoise wash, with
/// a brushed circle round it that doesn't quite close.
class LibraryIcon extends StatelessWidget {
  const LibraryIcon(this.icon, {super.key, required this.seed});

  final IconData icon;

  /// Picks the wash and where the circle is left open.
  final int seed;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 44,
    child: RepaintBoundary(
      child: CustomPaint(
        painter: _DabPainter(seed, context.palette.outline),
        child: Icon(icon, size: 22, color: const Color(0xFF333333)),
      ),
    ),
  );
}

class _DabPainter extends CustomPainter {
  _DabPainter(this.seed, this.ink);

  final int seed;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(17 + seed * 7);
    final centre = size.center(Offset.zero);
    final r = size.width / 2;

    // The wash: vivid, soft at the edge, lighter at the upper left.
    final dab = Rect.fromCircle(center: centre, radius: r - 3.5);
    canvas.drawOval(
      dab,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF9AF0E6), Color(0xFF3FD6C8), Color(0xFF14B8AE)],
        ).createShader(dab)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.4),
    );
    canvas.save();
    canvas.clipPath(Path()..addOval(dab));
    for (var i = 0; i < 4; i++) {
      canvas.drawCircle(
        centre + Offset(rnd.nextDouble() - 0.5, rnd.nextDouble() - 0.5) * r * 1.5,
        r * (0.2 + rnd.nextDouble() * 0.25),
        Paint()
          ..color = (i.isEven ? const Color(0x5500A99D) : const Color(0x66D6FBF6))
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
    }
    canvas.restore();

    // The circle: most of the way round, pressed hard in the middle and lifting at both ends.
    final start = rnd.nextDouble() * 2 * math.pi;
    const sweep = 2 * math.pi * 0.86;
    const steps = 60;
    final wobble = Wobble(rnd);
    final points = <Offset>[];
    final normals = <Offset>[];
    final widths = <double>[];
    for (var i = 0; i <= steps; i++) {
      final u = i / steps;
      final angle = start + sweep * u;
      final out = Offset(math.cos(angle), math.sin(angle));
      points.add(centre + out * (r - 1.6 + wobble.drift(u, 0.6)));
      normals.add(out);
      widths.add(0.5 + 1.5 * math.pow(math.sin(math.pi * u), 0.5));
    }
    canvas.drawPath(sketchRibbon(points, normals, widths, closed: false), Paint()..color = ink);
  }

  @override
  bool shouldRepaint(_DabPainter old) => old.seed != seed || old.ink != ink;
}
