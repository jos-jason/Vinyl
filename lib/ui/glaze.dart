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

    // A soft, slightly uneven wash: a pill whose sides drift a little.
    final pill = Path()..addRRect(RRect.fromLTRBR(5, 5, w - 5, h - 5, Radius.circular(h / 2)));
    final metric = pill.computeMetrics().first;
    const count = 14;
    final points = [
      for (var i = 0; i < count; i++)
        () {
          final t = metric.getTangentForOffset(i / count * metric.length)!;
          return t.position + Offset(t.vector.dy, -t.vector.dx) * between(-1.5, 1);
        }(),
    ];
    final puddle = Path();
    Offset mid(int i) => Offset.lerp(points[i % count], points[(i + 1) % count], 0.5)!;
    puddle.moveTo(mid(0).dx, mid(0).dy);
    for (var i = 1; i <= count; i++) {
      puddle.quadraticBezierTo(points[i % count].dx, points[i % count].dy, mid(i).dx, mid(i).dy);
    }

    // Its own layer, so the pooling and thinning below stay inside the wash.
    canvas.saveLayer((Offset.zero & size).inflate(8), Paint());
    canvas.drawPath(
      puddle,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x999EE0DE), Color(0xBF6DBDB6), Color(0xCC4FA29C)],
        ).createShader(Offset.zero & size)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5),
    );
    // Vague pools of deeper pigment.
    for (var i = 0; i < 7; i++) {
      canvas.drawCircle(
        Offset(between(0, w), between(0, h)),
        between(h * 0.25, h * 0.6),
        wash(const Color(0x4D3F9A96), h * 0.18)..blendMode = BlendMode.srcATop,
      );
    }
    // Faint patches, where the water carried the pigment away.
    for (var i = 0; i < 5; i++) {
      canvas.drawCircle(
        Offset(between(0, w), between(0, h)),
        between(h * 0.2, h * 0.5),
        wash(const Color(0x73000000), h * 0.2)..blendMode = BlendMode.dstOut,
      );
    }
    // Paper grain, barely there.
    for (var i = 0; i < w * h / 160; i++) {
      canvas.drawCircle(
        Offset(between(0, w), between(0, h)),
        between(0.3, 0.7),
        Paint()
          ..color = (i.isEven ? Colors.white : const Color(0xFF2F5F60)).withValues(alpha: 0.22)
          ..blendMode = BlendMode.srcATop,
      );
    }
    // A hazy glint of glaze.
    canvas.drawPath(
      Path()
        ..moveTo(h * 0.4, h * 0.34)
        ..quadraticBezierTo(h * 0.55, h * 0.22, math.min(w * 0.4, h * 1.2), h * 0.22),
      wash(Colors.white.withValues(alpha: 0.65), 1.4)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 3,
    );
    canvas.restore();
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
          child: Container(
            height: 34,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: context.palette.cell, borderRadius: BorderRadius.circular(17)),
            foregroundDecoration: BoxDecoration(
              border: Border.all(color: context.palette.outline, width: 1.6),
              borderRadius: BorderRadius.circular(17),
            ),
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
