import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'ceramic.dart';
import 'theme.dart';

// Cream & teal controls whose "selected" state is a loose pour of turquoise
// glaze, not a flat fill.

/// Turquoise glaze brushed unevenly over [child]'s area. [seed] picks the pour.
class Glaze extends StatelessWidget {
  const Glaze({super.key, required this.child, required this.seed});

  final Widget child;
  final int seed;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(painter: _GlazePainter(seed), child: child),
  );
}

class _GlazePainter extends CustomPainter {
  _GlazePainter(this.seed);

  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(seed);
    double between(double a, double b) => a + rnd.nextDouble() * (b - a);
    Paint wash(Color color, double blur) => Paint()
      ..color = color
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur);
    final w = size.width, h = size.height;

    // A lopsided puddle: points round a pill, each pushed in or out.
    final pill = Path()..addRRect(RRect.fromLTRBR(4, 4, w - 4, h - 4, Radius.circular(h / 2)));
    final metric = pill.computeMetrics().first;
    const count = 22;
    final points = [
      for (var i = 0; i < count; i++)
        () {
          final t = metric.getTangentForOffset(i / count * metric.length)!;
          return t.position + Offset(t.vector.dy, -t.vector.dx) * between(-3.5, 2.5);
        }(),
    ];
    final puddle = Path();
    Offset mid(int i) => Offset.lerp(points[i % count], points[(i + 1) % count], 0.5)!;
    puddle.moveTo(mid(0).dx, mid(0).dy);
    for (var i = 1; i <= count; i++) {
      puddle.quadraticBezierTo(points[i % count].dx, points[i % count].dy, mid(i).dx, mid(i).dy);
    }

    canvas.drawPath(puddle, wash(const Color(0x669EE0DE), 2.5));
    canvas.save();
    canvas.clipPath(puddle);
    canvas.drawPath(
      puddle,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xB39EE0DE), Color(0xD959ABA3), Color(0xE63F9A96)],
        ).createShader(Offset.zero & size),
    );
    // Blooms, each with the darker rim a drying drop leaves.
    for (var i = 0; i < 16; i++) {
      final at = Offset(between(0, w), between(0, h));
      final r = between(h * 0.18, h * 0.55);
      final tone = i % 3 == 0
          ? const Color(0x80C9F0EC)
          : (i.isEven ? const Color(0x5559ABA3) : const Color(0x442F8F95));
      canvas.drawCircle(at, r, wash(tone, 4));
      canvas.drawCircle(
        at,
        r * 0.92,
        wash(const Color(0x332F8F95), 0.8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }
    for (var i = 0; i < w * h / 130; i++) {
      canvas.drawCircle(
        Offset(between(0, w), between(0, h)),
        between(0.3, 0.9),
        Paint()..color = (i % 3 == 0 ? Colors.white : const Color(0xFF2F5F60)).withValues(alpha: 0.4),
      );
    }
    // The shine of fired glaze.
    final shine = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3
      ..color = Colors.white.withValues(alpha: 0.85);
    canvas.drawPath(
      Path()
        ..moveTo(h * 0.35, h * 0.36)
        ..quadraticBezierTo(h * 0.5, h * 0.19, math.min(w * 0.42, h * 1.3), h * 0.18),
      shine,
    );
    canvas.drawCircle(Offset(math.min(w * 0.42, h * 1.3) + 8, h * 0.19), 1.6, Paint()..color = shine.color);
    canvas.restore();

    // A couple of drops that missed.
    for (var i = 0; i < 3; i++) {
      final left = rnd.nextBool();
      canvas.drawCircle(
        Offset(left ? between(1, 7) : w - between(1, 7), between(h * 0.15, h * 0.85)),
        between(0.8, 2.2),
        Paint()..color = const Color(0xAA59ABA3),
      );
    }
  }

  @override
  bool shouldRepaint(_GlazePainter old) => old.seed != seed;
}

/// One choice out of a few, in a sketched pill; the chosen one is glazed.
class GlazeChoice<T> extends StatelessWidget {
  const GlazeChoice({super.key, required this.options, required this.selected, required this.onChanged});

  final Map<T, String> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.palette;
    return Ceramic(
      radius: 26,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(
          children: [
            for (final (i, entry) in options.entries.indexed)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: entry.key == selected,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(22),
                    onTap: () => onChanged(entry.key),
                    child: _Fill(
                      on: entry.key == selected,
                      seed: 7 + i * 13,
                      child: SizedBox(
                        height: 44,
                        child: Center(
                          child: Text(
                            entry.value,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: entry.key == selected ? FontWeight.w800 : FontWeight.w500,
                              color: entry.key == selected ? c.onAccent : c.label,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Glaze that fades in behind [child] when [on].
class _Fill extends StatelessWidget {
  const _Fill({required this.on, required this.seed, required this.child});

  final bool on;
  final int seed;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: AnimatedOpacity(
          opacity: on ? 1 : 0,
          duration: const Duration(milliseconds: 220),
          child: Glaze(seed: seed, child: const SizedBox.expand()),
        ),
      ),
      child,
    ],
  );
}

/// An on/off switch: glaze pours into the track, and the knob is the glaze bubble.
class GlazeSwitch extends StatelessWidget {
  const GlazeSwitch({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Semantics(
    toggled: value,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onChanged(!value),
      child: SizedBox(
        width: 68,
        height: 48,
        child: Center(
          child: SizedBox(
            height: 34,
            child: Ceramic(
              radius: 17,
              child: _Fill(
                on: value,
                seed: 41,
                child: AnimatedAlign(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Image.asset('assets/ceramic/bubble.png', width: 30, height: 30),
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

/// The main action on a screen: a sketched pill full of glaze.
class GlazeButton extends StatelessWidget {
  const GlazeButton({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onPressed != null,
    child: Opacity(
      opacity: onPressed == null ? 0.45 : 1,
      child: SketchBorder(
        radius: 24,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: onPressed,
          child: Glaze(
            seed: 23,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 13),
              child: Text(
                label,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: context.palette.onAccent),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
