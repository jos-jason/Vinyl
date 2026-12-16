import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme.dart';

// The "Cream Ceramic" surface: cream cards with a hand-drawn charcoal outline,
// turquoise ombre bubbles with charcoal glyphs, and watercolour buttons.
// The sketch painters come from the Checklist app.

/// A cream card with a sketch outline.
class Ceramic extends StatelessWidget {
  const Ceramic({super.key, required this.child, this.radius = 12, this.color});

  final Widget child;
  final double radius;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.palette;
    return SketchBorder(
      radius: radius,
      child: Material(
        color: color ?? c.cell,
        borderRadius: BorderRadius.circular(radius),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }
}

/// An icon in a turquoise bubble, fading from pastel at the upper left.
class Bubble extends StatelessWidget {
  const Bubble({super.key, required this.icon, this.size = 36});

  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF9EE0DE), Color(0xFF59ABA3)],
      ),
    ),
    child: Icon(icon, color: const Color(0xFF333333), size: size * 0.56),
  );
}

/// A watercolour button cut from the ceramic icon art: play, pause, previous or next.
class CeramicButton extends StatelessWidget {
  const CeramicButton({super.key, required this.art, required this.label, required this.size, required this.onPressed});

  final String art, label;
  final double size;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: InkResponse(
      onTap: onPressed,
      radius: size / 2,
      child: Image.asset('assets/ceramic/$art.png', width: size, height: size, filterQuality: FilterQuality.medium),
    ),
  );
}

/// A wobbly charcoal outline around [child].
class SketchBorder extends StatelessWidget {
  const SketchBorder({super.key, required this.child, this.radius = 12, this.weight = 1.0});

  final Widget child;
  final double radius;
  final double weight;

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: _SketchPainter(radius: radius, weight: weight, ink: context.palette.label),
    child: child,
  );
}

/// A wobbly charcoal rule along the top or bottom edge of a bar.
class SketchLine extends StatelessWidget {
  const SketchLine({super.key, required this.child, this.atTop = false});

  final Widget child;
  final bool atTop;

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: _SketchLinePainter(atTop: atTop, ink: context.palette.label),
    child: child,
  );
}

const _twoPi = math.pi * 2;

/// Smooth, repeating wobble: a few sines at whole-number frequencies, so a closed outline joins up with itself.
class Wobble {
  Wobble(math.Random rnd) : p = List.generate(6, (_) => rnd.nextDouble() * _twoPi);

  final List<double> p;

  /// Sideways drift in px for position [u] in 0..1 around the loop.
  double drift(double u, double amp) =>
      amp *
      (0.55 * math.sin(_twoPi * 2 * u + p[0]) +
          0.3 * math.sin(_twoPi * 5 * u + p[1]) +
          0.15 * math.sin(_twoPi * 11 * u + p[2]));

  /// Line width in px.
  double width(double u, double base) {
    final w = base + 0.25 * math.sin(_twoPi * 4 * u + p[3]) + 0.12 * math.sin(_twoPi * 9 * u + p[4]);
    return w.clamp(1.2, 2.2);
  }
}

/// A variable-width stroke along [centers], as one filled shape so overlapping segments never darken or bead.
/// [normals] are unit vectors; [widths] are full widths in px.
Path sketchRibbon(List<Offset> centers, List<Offset> normals, List<double> widths, {required bool closed}) {
  final a = <Offset>[];
  final b = <Offset>[];
  for (var i = 0; i < centers.length; i++) {
    a.add(centers[i] + normals[i] * (widths[i] / 2));
    b.add(centers[i] - normals[i] * (widths[i] / 2));
  }
  final path = Path()..fillType = PathFillType.evenOdd;
  if (closed) {
    path.addPolygon(a, true);
    path.addPolygon(b, true);
  } else {
    path.addPolygon([...a, ...b.reversed], true);
  }
  return path;
}

class _SketchPainter extends CustomPainter {
  _SketchPainter({required this.radius, required this.weight, required this.ink});

  final Color ink;

  final double radius;
  final double weight;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < 8 || size.height < 8) return;
    const inset = 2.2;
    final rect = Rect.fromLTWH(inset, inset, size.width - inset * 2, size.height - inset * 2);
    final r = math.min(radius, math.min(rect.width, rect.height) / 2);
    final metric = (Path()..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(r)))).computeMetrics().first;
    final len = metric.length;
    final rnd = math.Random((size.width * 31 + size.height * 17).round());
    final main = Wobble(rnd);
    final echo = Wobble(rnd);

    final steps = (len / 3).ceil();
    // Sample the outline once; the first and last points coincide, so drop the last for a closed ring.
    final tangents = [for (var i = 0; i < steps; i++) metric.getTangentForOffset(i / steps * len)!];
    final normals = [for (final t in tangents) Offset(t.vector.dy, -t.vector.dx)];
    List<Offset> centers(Wobble w, double amp) => [
      for (var i = 0; i < steps; i++) tangents[i].position + normals[i] * w.drift(i / steps, amp),
    ];
    List<double> widths(Wobble w, double base) => [for (var i = 0; i < steps; i++) w.width(i / steps, base) * weight];

    final mainPts = centers(main, 0.9);

    // Soft smudge under the line, the glaze bleeding into the groove.
    canvas.drawPath(
      Path()..addPolygon(mainPts, true),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5 * weight
        ..color = ink.withValues(alpha: 0.07)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2),
    );

    // A thin, slightly displaced second pass, like going over the line twice.
    canvas.drawPath(
      sketchRibbon(centers(echo, 1.4), normals, [for (var i = 0; i < steps; i++) 0.7 * weight], closed: true),
      Paint()..color = ink.withValues(alpha: 0.3),
    );

    // The main line, heavier in some places than others.
    canvas.drawPath(
      sketchRibbon(mainPts, normals, widths(main, 1.7), closed: true),
      Paint()..color = ink.withValues(alpha: 0.88),
    );
  }

  @override
  bool shouldRepaint(_SketchPainter old) => old.radius != radius || old.weight != weight || old.ink != ink;
}

class _SketchLinePainter extends CustomPainter {
  _SketchLinePainter({required this.atTop, required this.ink});

  final Color ink;

  final bool atTop;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < 8) return;
    final y = atTop ? 1.8 : size.height - 1.8;
    final rnd = math.Random((size.width * 13).round() + (atTop ? 7 : 0));
    final w = Wobble(rnd);
    final steps = (size.width / 3).ceil();
    final pts = [for (var i = 0; i <= steps; i++) Offset(i / steps * size.width, y + w.drift(i / steps, 0.7))];
    canvas.drawPath(
      sketchRibbon(pts, List.filled(pts.length, const Offset(0, 1)), [
        for (var i = 0; i <= steps; i++) w.width(i / steps, 1.6),
      ], closed: false),
      Paint()..color = ink.withValues(alpha: 0.85),
    );
  }

  @override
  bool shouldRepaint(_SketchLinePainter old) => old.atTop != atTop || old.ink != ink;
}
