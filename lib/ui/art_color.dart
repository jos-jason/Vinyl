import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';

/// The most colorful color in a picture, from its RGBA bytes. Vivid pixels
/// count for more than gray ones; null when the picture has no real color
/// (black & white art), so nothing gets tinted.
Color? dominantColor(Uint8List rgba) {
  double r = 0, g = 0, b = 0, total = 0;
  for (var i = 0; i + 3 < rgba.length; i += 4) {
    if (rgba[i + 3] < 128) continue;
    final pr = rgba[i] / 255, pg = rgba[i + 1] / 255, pb = rgba[i + 2] / 255;
    final hi = [pr, pg, pb].reduce((a, c) => a > c ? a : c);
    final lo = [pr, pg, pb].reduce((a, c) => a < c ? a : c);
    if (hi < 0.15) continue; // near black
    final saturation = (hi - lo) / hi;
    final w = saturation * saturation;
    r += pr * w;
    g += pg * w;
    b += pb * w;
    total += w;
  }
  final pixels = rgba.length / 4;
  if (total / pixels < 0.02) return null;
  return Color.from(alpha: 1, red: r / total, green: g / total, blue: b / total);
}

/// The tint for a cover image file (path relative to the library), if any.
final artColorProvider = FutureProvider.family<Color?, String?>((ref, art) async {
  if (art == null) return null;
  final file = File(ref.watch(fileStoreProvider).file(art).path);
  if (!await file.exists()) return null;
  try {
    final codec = await ui.instantiateImageCodec(await file.readAsBytes(), targetWidth: 24);
    final frame = await codec.getNextFrame();
    final data = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
    return data == null ? null : dominantColor(data.buffer.asUint8List());
  } catch (_) {
    return null;
  }
});
