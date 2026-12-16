import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:vinyl/ui/art_color.dart';

Uint8List pixels(List<List<int>> rgb) => Uint8List.fromList([
  for (final p in rgb) ...[p[0], p[1], p[2], 255],
]);

void main() {
  test('picks the vivid color over gray', () {
    final c = dominantColor(
      pixels([
        for (var i = 0; i < 20; i++) [128, 128, 128],
        for (var i = 0; i < 20; i++) [200, 30, 30],
      ]),
    )!;
    expect(c.r > c.g * 3 && c.r > c.b * 3, isTrue);
  });

  test('black and white art has no color', () {
    expect(
      dominantColor(
        pixels([
          [0, 0, 0],
          [255, 255, 255],
          [120, 120, 120],
        ]),
      ),
      isNull,
    );
  });
}
