import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../ceramic.dart';
import '../theme.dart';

// Everything below is drawn in design units on a 387 x 387 box, taken from
// the Swift app, and scaled to fit by a FittedBox.
const double _box = 387;
const double _discDiameter = 340;
const double _labelDiameter = _discDiameter * 0.36;
const Offset _pivot = Offset(350, 39);
const double _armLength = 200;
const double _baseDiameter = 70; // the glaze bubble under a ceramic arm
const double _armAngleAtEnd = 24; // degrees; 0 is the start of the record
const double _armHitRadius = 240;

/// Seconds for one turn at normal speed.
const double _secondsPerTurn = 3.2;

/// The record on its turntable: a disc that turns while [isPlaying], and a
/// tonearm that moves across it with [progress] and can be dragged to seek.
///
/// Performance (Cassette's rules): the disc, grooves and label are one
/// repaint boundary painted once; turning it is a transform on that cached
/// layer. When paused and stopped no ticker runs, so no frames are scheduled.
class Turntable extends StatefulWidget {
  const Turntable({
    super.key,
    required this.isPlaying,
    required this.progress,
    this.onSeekPreview,
    this.onSeek,
    this.speed = 1.0,
    this.title = '',
    this.artist = '',
    this.cover,
    this.labelColor,
    this.labelTextColor,
  });

  final bool isPlaying;

  /// 0 to 1 through the track.
  final double progress;

  /// While the arm is being dragged: where it is now (0 to 1).
  final ValueChanged<double>? onSeekPreview;

  /// When the arm is let go: where to seek (0 to 1).
  final ValueChanged<double>? onSeek;

  final double speed;
  final String title, artist;

  /// Fills the label, under the title.
  final ImageProvider? cover;
  final Color? labelColor, labelTextColor;

  @override
  State<Turntable> createState() => _TurntableState();
}

class _TurntableState extends State<Turntable> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);

  /// Radians; notifies only the transform, never the whole widget.
  final _angle = ValueNotifier<double>(0);
  double _velocity = 0; // radians per second
  Duration? _last;

  /// While the arm is dragged: its angle in degrees.
  double? _dragAngle;

  double get _targetVelocity => widget.isPlaying ? 2 * math.pi * widget.speed / _secondsPerTurn : 0;

  @override
  void initState() {
    super.initState();
    if (widget.isPlaying) _ticker.start();
  }

  @override
  void didUpdateWidget(Turntable old) {
    super.didUpdateWidget(old);
    if (widget.isPlaying && !_ticker.isActive) {
      _last = null;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final dt = _last == null ? 0.0 : (elapsed - _last!).inMicroseconds / 1e6;
    _last = elapsed;
    // Ease toward the target speed: a record takes a moment to get going
    // and a moment to wind down.
    final tau = widget.isPlaying ? 0.5 : 0.9;
    _velocity += (_targetVelocity - _velocity) * (1 - math.exp(-dt / tau));
    _angle.value = (_angle.value + _velocity * dt) % (2 * math.pi);
    if (!widget.isPlaying && _velocity < 0.02) {
      _velocity = 0;
      _last = null;
      _ticker.stop();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _angle.dispose();
    super.dispose();
  }

  double _angleFor(Offset p) {
    final dx = p.dx - _pivot.dx;
    final dy = p.dy - _pivot.dy;
    return (math.atan2(-dx, dy) * 180 / math.pi).clamp(0.0, _armAngleAtEnd);
  }

  void _drag(Offset p) {
    final a = _angleFor(p);
    setState(() => _dragAngle = a);
    widget.onSeekPreview?.call(a / _armAngleAtEnd);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.palette;
    final labelColor = widget.labelColor ?? const Color(0xFF1A1A1A);
    final labelText = widget.labelTextColor ?? Colors.white;
    final dragging = _dragAngle != null;
    final restingAngle = _armAngleAtEnd * widget.progress.clamp(0.0, 1.0);

    // Built once per widget update; the transform below reuses it.
    final disc = RepaintBoundary(
      child: SizedBox(
        width: _discDiameter,
        height: _discDiameter,
        child: Stack(
          alignment: Alignment.center,
          children: [
            CustomPaint(
              size: const Size(_discDiameter, _discDiameter),
              painter: _DiscPainter(c.disc, c.groove, c.label),
            ),
            SizedBox(
              width: _labelDiameter,
              height: _labelDiameter,
              child: _Label(
                cover: widget.cover,
                color: labelColor,
                textColor: labelText,
                title: widget.title,
                artist: widget.artist,
              ),
            ),
          ],
        ),
      ),
    );

    return FittedBox(
      child: SizedBox(
        width: _box,
        height: _box,
        child: Stack(
          children: [
            Center(
              child: ValueListenableBuilder<double>(
                valueListenable: _angle,
                child: disc,
                builder: (_, a, child) => Transform.rotate(angle: a, child: child),
              ),
            ),
            if (c.rich)
              Positioned(
                left: _pivot.dx - _baseDiameter / 2,
                top: _pivot.dy - _baseDiameter / 2,
                width: _baseDiameter,
                height: _baseDiameter,
                child: Image.asset('assets/ceramic/bubble.png', filterQuality: FilterQuality.medium),
              ),
            TweenAnimationBuilder<double>(
              tween: Tween(end: (!widget.isPlaying && !dragging) ? 1.0 : 0.0),
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOutBack,
              builder: (_, lift, _) => GestureDetector(
                onPanStart: (d) {
                  HapticFeedback.selectionClick();
                  _drag(d.localPosition);
                },
                onPanUpdate: (d) => _drag(d.localPosition),
                onPanEnd: (_) => _release(),
                onPanCancel: _release,
                // Its own layer, so the turning disc does not repaint the arm every frame.
                child: RepaintBoundary(
                  child: CustomPaint(
                    size: const Size(_box, _box),
                    painter: _ArmPainter(
                      angleDegrees: _dragAngle ?? restingAngle,
                      lift: c.rich ? 0 : lift, // the ceramic arm only swings
                      color: c.label,
                      halo: c.page,
                      ceramic: c.rich,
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

  void _release() {
    final a = _dragAngle;
    if (a == null) return;
    setState(() => _dragAngle = null);
    HapticFeedback.selectionClick();
    widget.onSeek?.call(a / _armAngleAtEnd);
  }
}

/// The vinyl: dark disc, grooves, faint radial marks and a sheen.
class _DiscPainter extends CustomPainter {
  _DiscPainter(this.disc, this.groove, this.edge);
  final Color disc, groove, edge;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final r = size.width / 2;
    canvas.drawCircle(center, r, Paint()..color = disc);

    final minR = _labelDiameter / 2 + 6;
    final maxR = r - 5;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.75;
    const rings = 15;
    for (var i = 0; i < rings; i++) {
      ring.color = groove.withValues(alpha: i % 4 == 0 ? 0.30 : 0.16);
      canvas.drawCircle(center, minR + (maxR - minR) * i / (rings - 1), ring);
    }

    ring.color = groove.withValues(alpha: 0.10);
    for (final deg in const [35.0, 150.0, 255.0]) {
      final a = deg * math.pi / 180;
      final dir = Offset(math.sin(a), -math.cos(a));
      canvas.drawLine(center + dir * minR, center + dir * maxR, ring);
    }

    final sheen = Path()
      ..moveTo(center.dx, center.dy)
      ..arcTo(Rect.fromCircle(center: center, radius: maxR), -100 * math.pi / 180, 32 * math.pi / 180, false)
      ..close();
    canvas.drawPath(sheen, Paint()..color = Colors.white.withValues(alpha: 0.05));

    canvas.drawCircle(
      center,
      r - 1,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = edge.withValues(alpha: 0.8),
    );
  }

  @override
  bool shouldRepaint(_DiscPainter old) => old.disc != disc || old.groove != groove || old.edge != edge;
}

/// The center label: cover art or a color, the title arced along the top and
/// the artist along the bottom. It spins with the disc.
class _Label extends StatelessWidget {
  const _Label({
    required this.cover,
    required this.color,
    required this.textColor,
    required this.title,
    required this.artist,
  });
  final ImageProvider? cover;
  final Color color, textColor;
  final String title, artist;

  @override
  Widget build(BuildContext context) {
    return ClipOval(
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: color),
          if (cover != null) ...[
            Image(image: cover!, fit: BoxFit.cover),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(colors: [Color(0x00000000), Color(0x66000000)], stops: [0.24, 1.0]),
              ),
            ),
          ],
          CustomPaint(painter: _LabelTextPainter(title, artist, textColor)),
          DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: textColor.withValues(alpha: 0.5), width: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}

class _LabelTextPainter extends CustomPainter {
  _LabelTextPainter(this.title, this.artist, this.color);
  final String title, artist;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final d = size.width;
    final center = size.center(Offset.zero);

    // The title, one letter at a time along an arc, each turned to follow it.
    final chars = title.toUpperCase().characters.toList();
    final n = chars.length;
    if (n > 0) {
      final arc = math.min((n - 1) * 11.0, 150.0);
      final step = n > 1 ? arc / (n - 1) : 0.0;
      final style = TextStyle(fontSize: math.max(d * 0.072, 7), fontWeight: FontWeight.w600, color: color);
      for (var i = 0; i < n; i++) {
        final tp = TextPainter(
          text: TextSpan(text: chars[i], style: style),
          textDirection: TextDirection.ltr,
        )..layout();
        canvas.save();
        canvas.translate(center.dx, center.dy);
        canvas.rotate((-arc / 2 + i * step) * math.pi / 180);
        canvas.translate(0, -d * 0.37);
        tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
        canvas.restore();
      }
    }

    if (artist.isNotEmpty) {
      final tp = TextPainter(
        text: TextSpan(
          text: artist.toUpperCase(),
          style: TextStyle(
            fontSize: math.max(d * 0.06, 6),
            fontWeight: FontWeight.w500,
            letterSpacing: 0.5,
            color: color.withValues(alpha: 0.85),
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: d * 0.6);
      tp.paint(canvas, center + Offset(-tp.width / 2, d * 0.28 - tp.height / 2));
    }

    canvas.drawCircle(
      center,
      d * 0.07,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = color.withValues(alpha: 0.35),
    );
    canvas.drawCircle(center, d * 0.0225, Paint()..color = color.withValues(alpha: 0.9));
  }

  @override
  bool shouldRepaint(_LabelTextPainter old) => old.title != title || old.artist != artist || old.color != color;
}

/// The tonearm: a pivot at the top right and an arm that swings from the
/// outer groove (0 degrees) toward the label (24). It lifts back a little
/// when paused. Only the area around the arm takes touches, so the rest of
/// the record stays free for other taps.
class _ArmPainter extends CustomPainter {
  _ArmPainter({
    required this.angleDegrees,
    required this.lift,
    required this.color,
    required this.halo,
    required this.ceramic,
  });
  final bool ceramic;
  final double angleDegrees, lift;
  final Color color, halo;

  @override
  bool? hitTest(Offset position) => (position - _pivot).distance <= _armHitRadius;

  @override
  void paint(Canvas canvas, Size size) {
    if (ceramic) return _paintCeramic(canvas);
    canvas.drawCircle(
      _pivot,
      17,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = color.withValues(alpha: 0.45),
    );
    canvas.drawCircle(_pivot, 8, Paint()..color = color.withValues(alpha: 0.9));

    canvas.save();
    canvas.translate(_pivot.dx, _pivot.dy);
    canvas.rotate(angleDegrees * math.pi / 180);
    canvas.translate(0, -6 * lift);

    final shapes = [
      (RRect.fromLTRBR(-2.25, 0, 2.25, _armLength, const Radius.circular(2.5)), color.withValues(alpha: 0.92)),
      (RRect.fromLTRBR(-7.5, _armLength - 22, 7.5, _armLength + 2, const Radius.circular(4)), color),
    ];
    // A thin halo in the page color keeps the arm visible over the disc.
    final haloPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = halo;
    for (final s in shapes) {
      canvas.drawRRect(s.$1, haloPaint);
    }
    for (final s in shapes) {
      canvas.drawRRect(s.$1, Paint()..color = s.$2);
    }
    canvas.drawCircle(const Offset(0, _armLength - 10), 2, Paint()..color = halo);
    canvas.restore();
  }

  /// A cream ceramic arm and head with turquoise glaze pooled toward the
  /// needle, outlined in charcoal. The base is the bubble image underneath.
  void _paintCeramic(Canvas canvas) {
    canvas.save();
    canvas.translate(_pivot.dx, _pivot.dy);
    canvas.rotate(angleDegrees * math.pi / 180);
    canvas.translate(0, -6 * lift);

    // Hand-thrown shapes: a little fatter here, pinched there.
    final tube = Path()
      ..moveTo(-7.5, -2)
      ..cubicTo(-7, -11, 7.5, -11, 8, -1)
      ..cubicTo(9.5, 45, 6, 80, 7.5, 115)
      ..cubicTo(8.5, 140, 6.5, 160, 7, _armLength - 26)
      ..lineTo(-7, _armLength - 26)
      ..cubicTo(-8.5, 150, -5.5, 125, -7, 100)
      ..cubicTo(-9.5, 65, -6.5, 30, -7.5, -2)
      ..close();
    final head = Path()
      ..moveTo(-11, _armLength - 31)
      ..cubicTo(-4, _armLength - 39, 7, _armLength - 37, 11.5, _armLength - 30)
      ..cubicTo(14, _armLength - 18, 19, _armLength - 8, 17, _armLength + 3)
      ..cubicTo(15, _armLength + 13, 4, _armLength + 12, -5, _armLength + 12)
      ..cubicTo(-14, _armLength + 11, -19, _armLength + 5, -16.5, _armLength - 6)
      ..cubicTo(-14, _armLength - 16, -13.5, _armLength - 23, -11, _armLength - 31)
      ..close();
    final shadow = Paint()
      ..color = const Color(0x38000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    final offset = Offset(2 + 3 * lift, 3 + 3 * lift);
    Paint rim(Paint base) => base
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 9;
    final edge = rim(Paint()..color = const Color(0xFFF7F3EA));
    final edgeShadow = rim(
      Paint()
        ..color = shadow.color
        ..maskFilter = shadow.maskFilter,
    );
    canvas.drawPath(tube.shift(offset), edgeShadow);
    canvas.drawPath(head.shift(offset), edgeShadow);
    // A cream border, drawn for both pieces first so it reads as one around the whole arm.
    canvas.drawPath(tube, edge);
    canvas.drawPath(head, edge);

    _glaze(canvas, tube, seed: 3);
    _glaze(canvas, head, seed: 11);

    // The needle's mark: a loose dab of charcoal.
    canvas.drawCircle(const Offset(0, _armLength - 3), 4, Paint()..color = _ink);
    canvas.drawCircle(
      const Offset(1, _armLength - 2),
      5.5,
      Paint()
        ..color = _ink.withValues(alpha: 0.25)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2),
    );
    canvas.restore();
  }

  static const _ink = Color(0xFF777573); // the outline colour of cream & teal

  /// Fills [shape] like watercolour on glazed cream and brushes round it.
  void _glaze(Canvas canvas, Path shape, {required int seed}) {
    final box = shape.getBounds();
    final rnd = math.Random(seed);
    Offset anywhere() => Offset(box.left + rnd.nextDouble() * box.width, box.top + rnd.nextDouble() * box.height);
    Paint wash(Color color, double blur) => Paint()
      ..color = color
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur);

    canvas.save();
    canvas.clipPath(shape);
    canvas.drawRect(box, Paint()..color = const Color(0xFFF7F3EA));

    // Blooms of turquoise, denser toward the bottom, each with the darker rim a drying puddle leaves.
    final blooms = (box.height / 9).ceil() + 6;
    for (var i = 0; i < blooms; i++) {
      final at = anywhere();
      final depth = ((at.dy - box.top) / box.height).clamp(0.0, 1.0);
      final r = box.width * (0.28 + rnd.nextDouble() * 0.42);
      final tone = const [Color(0xFF9EE0DE), Color(0xFF6DC1BD), Color(0xFF59ABA3), Color(0xFF2F8F95)][rnd.nextInt(4)];
      canvas.drawCircle(at, r, wash(tone.withValues(alpha: 0.2 + 0.45 * depth), 3));
      canvas.drawCircle(
        at,
        r * 0.92,
        wash(const Color(0xFF2F8F95).withValues(alpha: 0.12 + 0.22 * depth), 0.7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }
    // Bare cream showing through.
    for (var i = 0; i < blooms ~/ 2; i++) {
      canvas.drawCircle(anywhere(), box.width * (0.15 + rnd.nextDouble() * 0.25), wash(const Color(0xAAF7F3EA), 2.5));
    }
    // Paper grain and kiln speckle.
    final specks = (box.width * box.height / 14).ceil();
    for (var i = 0; i < specks; i++) {
      canvas.drawCircle(
        anywhere(),
        0.25 + rnd.nextDouble() * 0.6,
        Paint()..color = (i % 3 == 0 ? Colors.white : const Color(0xFF2F5F60)).withValues(alpha: 0.45),
      );
    }
    // The glint of fired glaze: a broken brush of white.
    final shine = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.4
      ..color = Colors.white.withValues(alpha: 0.85);
    final x = box.left + box.width * 0.3;
    canvas.drawLine(Offset(x, box.top + box.height * 0.1), Offset(x + 0.8, box.top + box.height * 0.42), shine);
    canvas.drawLine(Offset(x + 0.5, box.top + box.height * 0.52), Offset(x + 0.3, box.top + box.height * 0.56), shine);
    canvas.restore();

    // Charcoal brushed round once: a heavy, uneven stroke.
    final metric = shape.computeMetrics().first;
    final steps = (metric.length / 2.5).ceil();
    final tangents = [for (var i = 0; i < steps; i++) metric.getTangentForOffset(i / steps * metric.length)!];
    final normals = [for (final t in tangents) Offset(t.vector.dy, -t.vector.dx)];
    final main = Wobble(rnd);
    final phase = rnd.nextDouble() * 6.3;
    canvas.drawPath(
      sketchRibbon(
        [for (var i = 0; i < steps; i++) tangents[i].position + normals[i] * main.drift(i / steps, 0.9)],
        normals,
        // Swells where the brush pressed, thins where it lifted.
        [for (var i = 0; i < steps; i++) 2.2 + 1.3 * math.sin(i / steps * 2 * math.pi * 3 + phase)],
        closed: true,
      ),
      Paint()..color = _ink.withValues(alpha: 0.88),
    );
  }

  @override
  bool shouldRepaint(_ArmPainter old) =>
      old.ceramic != ceramic ||
      old.angleDegrees != angleDegrees ||
      old.lift != lift ||
      old.color != color ||
      old.halo != halo;
}
