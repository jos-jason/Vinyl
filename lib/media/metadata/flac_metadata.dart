import 'dart:convert';
import 'dart:typed_data';

import '../byte_source.dart';
import 'audio_metadata.dart';

/// What a FLAC file's metadata blocks hold.
class FlacInfo {
  const FlacInfo(this.metadata, this.duration);
  final AudioMetadata metadata;
  final Duration? duration;
}

bool isFlacHead(Uint8List head) => head.length >= 4 && String.fromCharCodes(head.sublist(0, 4)) == 'fLaC';

/// Reads tags (Vorbis comments), the front cover (PICTURE) and the length
/// (STREAMINFO) from a FLAC file's metadata blocks. Stops at the first block
/// marked last, so no audio is read.
Future<FlacInfo> readFlac(ByteSource src) async {
  var offset = 4;
  Duration? duration;
  final tags = <String, String>{};
  Artwork? art;
  Artwork? firstArt;

  while (offset + 4 <= src.length) {
    final h = await src.read(offset, 4);
    if (h.length < 4) break;
    final last = h[0] & 0x80 != 0;
    final type = h[0] & 0x7F;
    final length = (h[1] << 16) | (h[2] << 8) | h[3];
    offset += 4;
    if (type == 0 || type == 4 || type == 6) {
      final body = await src.read(offset, length);
      if (body.length == length) {
        if (type == 0 && length >= 18) duration = _streamInfoDuration(body);
        if (type == 4) _vorbisComments(body, tags);
        if (type == 6) {
          final pic = _picture(body);
          if (pic != null) {
            firstArt ??= pic.$2;
            if (pic.$1 == 3) art ??= pic.$2;
          }
        }
      }
    }
    offset += length;
    if (last) break;
  }

  String? tag(String key) => clean(tags[key]);
  return FlacInfo(
    AudioMetadata(
      title: tag('TITLE'),
      album: tag('ALBUM'),
      artist: tag('ARTIST'),
      albumArtist: tag('ALBUMARTIST') ?? tag('ALBUM ARTIST'),
      composer: tag('COMPOSER'),
      genre: tag('GENRE'),
      year: tag('DATE') ?? tag('YEAR'),
      comment: tag('COMMENT'),
      track: TrackNumber.parse(tag('TRACKNUMBER') ?? tag('TRACK')),
      disc: TrackNumber.parse(tag('DISCNUMBER') ?? tag('DISC')),
      artwork: art ?? firstArt,
    ),
    duration,
  );
}

Duration? _streamInfoDuration(Uint8List b) {
  // 20 bits of sample rate, 3 of channels, 5 of bit depth, 36 of samples.
  final rate = (b[10] << 12) | (b[11] << 4) | (b[12] >> 4);
  final samples = ((b[13] & 0x0F) * 4294967296) + ((b[14] << 24) | (b[15] << 16) | (b[16] << 8) | b[17]);
  if (rate == 0 || samples == 0) return null;
  return Duration(microseconds: (samples * 1e6 / rate).round());
}

void _vorbisComments(Uint8List b, Map<String, String> into) {
  final d = ByteData.sublistView(b);
  var p = 0;
  int u32() {
    final v = d.getUint32(p, Endian.little);
    p += 4;
    return v;
  }

  if (b.length < 8) return;
  final vendorLength = u32();
  p += vendorLength; // vendor string
  if (p + 4 > b.length) return;
  final count = u32();
  for (var i = 0; i < count && p + 4 <= b.length; i++) {
    final len = u32();
    if (p + len > b.length) return;
    final text = utf8.decode(Uint8List.sublistView(b, p, p + len), allowMalformed: true);
    p += len;
    final eq = text.indexOf('=');
    if (eq <= 0) continue;
    // The first value of a repeated key wins.
    into.putIfAbsent(text.substring(0, eq).toUpperCase(), () => text.substring(eq + 1));
  }
}

(int, Artwork)? _picture(Uint8List b) {
  final d = ByteData.sublistView(b);
  var p = 0;
  int u32() {
    final v = d.getUint32(p);
    p += 4;
    return v;
  }

  try {
    final type = u32();
    final mimeLength = u32();
    final mime = ascii.decode(Uint8List.sublistView(b, p, p + mimeLength), allowInvalid: true).toLowerCase();
    p += mimeLength;
    final descriptionLength = u32();
    p += descriptionLength;
    p += 16; // width, height, depth, colors
    final length = u32();
    final bytes = Uint8List.fromList(Uint8List.sublistView(b, p, p + length));
    if (bytes.isEmpty) return null;
    return (type, Artwork(bytes, Artwork.sniffMime(bytes) ?? (mime.isEmpty ? null : mime)));
  } on RangeError {
    return null;
  }
}
