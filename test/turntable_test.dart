import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vinyl/ui/player/turntable.dart';
import 'package:vinyl/ui/theme.dart';

Widget _app({required bool playing, double progress = 0, ValueChanged<double>? onSeek}) => MaterialApp(
  theme: buildTheme(VinylStyle.blackWhite, Brightness.light),
  home: Scaffold(
    body: Center(
      child: SizedBox(
        width: 387,
        height: 387,
        child: Turntable(isPlaying: playing, progress: progress, title: 'Title', artist: 'Artist', onSeek: onSeek),
      ),
    ),
  ),
);

double _discAngle(WidgetTester tester) {
  final t = tester.widget<Transform>(
    find.descendant(of: find.byType(Turntable), matching: find.byType(Transform)).first,
  );
  return t.transform.storage[1];
}

void main() {
  testWidgets('turns while playing and stops when paused', (tester) async {
    await tester.pumpWidget(_app(playing: true));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 1));
    final a = _discAngle(tester);
    await tester.pump(const Duration(milliseconds: 200));
    expect(_discAngle(tester), isNot(a));

    await tester.pumpWidget(_app(playing: false));
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 5));
    // Wound down: no ticker is left, so no more frames are wanted.
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('dragging the arm seeks, and the far end of the arm is the end', (tester) async {
    double? seeked;
    await tester.pumpWidget(_app(playing: false, onSeek: (p) => seeked = p));
    final box = tester.getTopLeft(find.byType(Turntable));
    // The pivot is at (350, 39); drag to a point 24 degrees round (to the left).
    final start = box + const Offset(350, 239);
    final end = box + const Offset(350 - 81.3, 39 + 182.7);
    final g = await tester.startGesture(start);
    await g.moveTo(end);
    await g.up();
    expect(seeked, closeTo(1.0, 0.05));
  });

  testWidgets('touching the disc away from the arm does nothing', (tester) async {
    double? seeked;
    await tester.pumpWidget(_app(playing: false, onSeek: (p) => seeked = p));
    final box = tester.getTopLeft(find.byType(Turntable));
    final g = await tester.startGesture(box + const Offset(60, 330));
    await g.moveBy(const Offset(40, 0));
    await g.up();
    expect(seeked, isNull);
  });
}
