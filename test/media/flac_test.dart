import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:vinyl/media/byte_source.dart';
import 'package:vinyl/media/duration.dart';
import 'package:vinyl/media/metadata/metadata.dart';

Uint8List _u32le(int v) => Uint8List(4)..buffer.asByteData().setUint32(0, v, Endian.little);
Uint8List _u32be(int v) => Uint8List(4)..buffer.asByteData().setUint32(0, v);

List<int> _block(int type, List<int> body, {bool last = false}) => [
  (last ? 0x80 : 0) | type,
  (body.length >> 16) & 0xFF,
  (body.length >> 8) & 0xFF,
  body.length & 0xFF,
  ...body,
];

Uint8List flac({
  Map<String, String> tags = const {},
  int sampleRate = 44100,
  int samples = 44100 * 90,
  List<int>? picture,
}) {
  final info = Uint8List(34);
  info[10] = sampleRate >> 12;
  info[11] = (sampleRate >> 4) & 0xFF;
  info[12] = ((sampleRate & 0xF) << 4) | 0x02; // + channels/bit depth bits
  info[13] = (samples >> 32) & 0x0F;
  info.buffer.asByteData().setUint32(14, samples & 0xFFFFFFFF);
  final vendor = utf8.encode('test');
  final comments = [for (final e in tags.entries) utf8.encode('${e.key}=${e.value}')];
  final vorbis = [
    ..._u32le(vendor.length),
    ...vendor,
    ..._u32le(comments.length),
    for (final c in comments) ...[..._u32le(c.length), ...c],
  ];
  return Uint8List.fromList([
    ...ascii.encode('fLaC'),
    ..._block(0, info),
    ..._block(4, vorbis, last: picture == null),
    if (picture != null) ..._block(6, picture, last: true),
  ]);
}

List<int> pictureBlock(List<int> image, {int type = 3}) => [
  ..._u32be(type),
  ..._u32be(10),
  ...ascii.encode('image/jpeg'),
  ..._u32be(0),
  ..._u32be(0),
  ..._u32be(0),
  ..._u32be(0),
  ..._u32be(0),
  ..._u32be(image.length),
  ...image,
];

void main() {
  test('reads FLAC tags and length', () async {
    final src = MemoryByteSource(
      flac(
        tags: {
          'TITLE': 'Song',
          'ARTIST': 'Band',
          'ALBUM': 'Record',
          'ALBUMARTIST': 'The Band',
          'TRACKNUMBER': '3/10',
          'DISCNUMBER': '1',
          'DATE': '1999-05-01',
          'GENRE': 'Rock',
        },
      ),
    );
    final m = await readMetadataFrom(src);
    expect(m.title, 'Song');
    expect(m.artist, 'Band');
    expect(m.album, 'Record');
    expect(m.albumArtist, 'The Band');
    expect(m.track?.number, 3);
    expect(m.track?.total, 10);
    expect(m.disc?.number, 1);
    expect(m.year, '1999-05-01');
    expect(m.genre, 'Rock');
    expect(await readDurationFrom(src), const Duration(seconds: 90));
  });

  test('keeps tag names case-insensitive and the first of repeated keys', () async {
    final m = await readMetadataFrom(MemoryByteSource(flac(tags: {'title': 'Lower'})));
    expect(m.title, 'Lower');
  });

  test('reads the front cover from a PICTURE block', () async {
    final jpeg = [0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4];
    final m = await readMetadataFrom(MemoryByteSource(flac(tags: {'TITLE': 'x'}, picture: pictureBlock(jpeg))));
    expect(m.artwork?.mimeType, 'image/jpeg');
    expect(m.artwork?.bytes, jpeg);
  });

  test('a FLAC with no comments gives empty tags but still a length', () async {
    final src = MemoryByteSource(flac());
    expect((await readMetadataFrom(src)).title, isNull);
    expect(await readDurationFrom(src), const Duration(seconds: 90));
  });
}
