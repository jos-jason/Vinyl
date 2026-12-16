import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vinyl/data/database.dart';
import 'package:vinyl/data/file_store.dart';
import 'package:vinyl/library/importer.dart';

import '../media/flac_test.dart' as flac_helper;

/// A tiny ID3v2.3 tag followed by some filler "audio".
Uint8List mp3({required String title, String? artist, String? album, int? track, int filler = 100}) {
  List<int> frame(String id, String text) {
    final body = [0, ...latin1.encode(text)];
    return [...ascii.encode(id), 0, 0, (body.length >> 8) & 0xFF, body.length & 0xFF, 0, 0, ...body];
  }

  final frames = [
    ...frame('TIT2', title),
    if (artist != null) ...frame('TPE1', artist),
    if (album != null) ...frame('TALB', album),
    if (track != null) ...frame('TRCK', '$track'),
  ];
  final n = frames.length;
  return Uint8List.fromList([
    ...ascii.encode('ID3'),
    3,
    0,
    0,
    (n >> 21) & 0x7F,
    (n >> 14) & 0x7F,
    (n >> 7) & 0x7F,
    n & 0x7F,
    ...frames,
    ...List.filled(filler, 0x55),
  ]);
}

void main() {
  late Directory tmp;
  late VinylDatabase db;
  late FileStore store;
  late Importer importer;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('vinyl_import_test');
    db = VinylDatabase.forTesting(NativeDatabase.memory());
    store = FileStore(Directory('${tmp.path}/library'));
    await store.ensureFolders();
    importer = Importer(db: db, store: store);
  });

  tearDown(() async {
    await db.close();
    await tmp.delete(recursive: true);
  });

  Future<File> write(String path, List<int> bytes) async {
    final f = File('${tmp.path}/$path');
    await f.parent.create(recursive: true);
    return f.writeAsBytes(bytes);
  }

  test('copies a file into the library and records its tags', () async {
    final f = await write('in/a.mp3', mp3(title: 'Song', artist: 'Band', album: 'Rec', track: 4));
    final report = await importer.importPaths([f.path]);
    expect(report.added, 1);
    final t = (await db.select(db.tracks).get()).single;
    expect([t.title, t.artist, t.album, t.trackNumber], ['Song', 'Band', 'Rec', 4]);
    expect(store.file(t.file!).existsSync(), isTrue);
    expect(f.existsSync(), isTrue, reason: 'the original is left alone');
  });

  test('a file with no tags is named after the file', () async {
    final f = await write('in/My Tune.wav', List.filled(50, 1));
    await importer.importPaths([f.path]);
    expect((await db.select(db.tracks).get()).single.title, 'My Tune');
  });

  test('importing the same file twice adds it once', () async {
    final bytes = mp3(title: 'Song');
    final a = await write('in/a.mp3', bytes);
    final b = await write('in/copy.mp3', bytes);
    final report = await importer.importPaths([a.path, b.path]);
    expect(report.added, 1);
    expect(report.duplicates, 1);
    expect(await db.select(db.tracks).get(), hasLength(1));
  });

  test('a folder is searched, other files ignored, and a folder cover used', () async {
    await write('in/Album/01.mp3', mp3(title: 'One', album: 'A'));
    await write('in/Album/sub/02.mp3', mp3(title: 'Two', album: 'A', filler: 200));
    await write('in/Album/notes.txt', [1, 2, 3]);
    await write('in/Album/Cover.JPG', [0xFF, 0xD8, 0xFF, 0xE0, 9, 9]);
    final report = await importer.importPaths(['${tmp.path}/in']);
    expect(report.added, 2);
    final tracks = await db.select(db.tracks).get();
    final withArt = tracks.where((t) => t.art != null);
    expect(withArt, hasLength(1), reason: 'only the folder holding the cover');
    expect(store.file(withArt.single.art!).existsSync(), isTrue);
  });

  test('FLAC tags, length and cover come through', () async {
    final jpeg = [0xFF, 0xD8, 0xFF, 0xE0, 5, 6, 7];
    final f = await write(
      'in/x.flac',
      flac_helper.flac(tags: {'TITLE': 'Lossless', 'ARTIST': 'Band'}, picture: flac_helper.pictureBlock(jpeg)),
    );
    await importer.importPaths([f.path]);
    final t = (await db.select(db.tracks).get()).single;
    expect(t.title, 'Lossless');
    expect(t.durationMs, 90000);
    expect(store.file(t.art!).readAsBytesSync(), jpeg);
  });

  test('tracks of one album share one picture file', () async {
    final jpeg = [0xFF, 0xD8, 0xFF, 0xE0, 1];
    for (final n in ['a', 'b']) {
      await write(
        'in/$n.flac',
        flac_helper.flac(
          tags: {'TITLE': n},
          samples: n == 'a' ? 44100 : 88200,
          picture: flac_helper.pictureBlock(jpeg),
        ),
      );
    }
    await importer.importPaths(['${tmp.path}/in']);
    expect(store.artDir.listSync(), hasLength(1));
  });

  test('removing a song deletes its file, and the picture once nothing else uses it', () async {
    final jpeg = [0xFF, 0xD8, 0xFF, 0xE0, 2];
    for (final n in ['a', 'b']) {
      await write(
        'in/$n.flac',
        flac_helper.flac(
          tags: {'TITLE': n},
          samples: n == 'a' ? 44100 : 88200,
          picture: flac_helper.pictureBlock(jpeg),
        ),
      );
    }
    await importer.importPaths(['${tmp.path}/in']);
    final tracks = await db.select(db.tracks).get();
    await importer.remove(tracks.first);
    expect(store.file(tracks.first.file!).existsSync(), isFalse);
    expect(store.artDir.listSync(), hasLength(1), reason: 'the other song still uses it');
    await importer.remove(tracks.last);
    expect(store.artDir.listSync(), isEmpty);
  });

  test('the report says what happened', () {
    expect(const ImportReport(added: 2, duplicates: 1).summary, 'Added 2 songs, 1 already in the library.');
    expect(const ImportReport().summary, 'No music found.');
  });
}
