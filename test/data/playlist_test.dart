import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vinyl/data/database.dart';
import 'package:vinyl/providers.dart';

void main() {
  late VinylDatabase db;

  setUp(() async {
    db = VinylDatabase.forTesting(NativeDatabase.memory());
    for (final id in ['a', 'b', 'c', 'd']) {
      await db.addTrack(
        TracksCompanion.insert(
          id: id,
          title: id.toUpperCase(),
          file: Value('audio/$id.mp3'),
          fingerprint: id,
          addedAt: DateTime(2026),
        ),
      );
    }
  });
  tearDown(() => db.close());

  Future<List<String>> order(String playlist) async => [for (final e in await db.entriesOf(playlist)) e.trackId];

  test('a playlist keeps its songs in the order added', () async {
    final p = await db.createPlaylist('Road trip');
    await db.addToPlaylist(p, ['c', 'a']);
    await db.addToPlaylist(p, ['b']);
    expect(await order(p), ['c', 'a', 'b']);
  });

  test('names are trimmed and can change', () async {
    final p = await db.createPlaylist('  Mix ');
    expect((await db.select(db.playlists).getSingle()).name, 'Mix');
    await db.renamePlaylist(p, ' Better mix ');
    expect((await db.select(db.playlists).getSingle()).name, 'Better mix');
  });

  test('a song can be in a playlist twice, and one copy can be removed', () async {
    final p = await db.createPlaylist('Loop');
    await db.addToPlaylist(p, ['a', 'b', 'a']);
    final entries = await db.entriesOf(p);
    await db.removeEntry(entries.last.id);
    expect(await order(p), ['a', 'b']);
    expect((await db.entriesOf(p)).map((e) => e.position), [0, 1]);
  });

  group('moving', () {
    for (final (from, to, expected) in [
      (0, 3, ['b', 'c', 'd', 'a']),
      (3, 0, ['d', 'a', 'b', 'c']),
      (1, 2, ['a', 'c', 'b', 'd']),
      (2, 2, ['a', 'b', 'c', 'd']),
    ]) {
      test('$from to $to', () async {
        final p = await db.createPlaylist('P');
        await db.addToPlaylist(p, ['a', 'b', 'c', 'd']);
        await db.moveEntry(p, from, to);
        expect(await order(p), expected);
        expect((await db.entriesOf(p)).map((e) => e.position), [0, 1, 2, 3]);
      });
    }

    test('out of range does nothing', () async {
      final p = await db.createPlaylist('P');
      await db.addToPlaylist(p, ['a', 'b']);
      await db.moveEntry(p, 0, 5);
      await db.moveEntry(p, -1, 0);
      expect(await order(p), ['a', 'b']);
    });
  });

  test('deleting a playlist deletes its places but not the songs', () async {
    final p = await db.createPlaylist('P');
    final q = await db.createPlaylist('Q');
    await db.addToPlaylist(p, ['a', 'b']);
    await db.addToPlaylist(q, ['a']);
    await db.deletePlaylist(p);
    expect(await db.select(db.playlists).get(), hasLength(1));
    expect(await order(q), ['a']);
    expect(await db.allTracks(), hasLength(4));
  });

  test('deleting a song takes it out of every playlist and closes the gap', () async {
    final p = await db.createPlaylist('P');
    await db.addToPlaylist(p, ['a', 'b', 'c']);
    await db.deleteTrack('b');
    expect(await order(p), ['a', 'c']);
    expect((await db.entriesOf(p)).map((e) => e.position), [0, 1]);
  });

  test('favorites can be set and cleared', () async {
    await db.setFavorite('b', true);
    expect((await db.allTracks()).where((t) => t.favorite).map((t) => t.id), ['b']);
    await db.setFavorite('b', false);
    expect((await db.allTracks()).where((t) => t.favorite), isEmpty);
  });

  test('providers join playlists to songs and leave out missing ones', () async {
    final container = ProviderContainer(overrides: [databaseProvider.overrideWithValue(db)]);
    addTearDown(container.dispose);
    final p = await db.createPlaylist('P');
    await db.addToPlaylist(p, ['c', 'a']);
    await db.setFavorite('d', true);
    container.listen(playlistContentsProvider, (_, _) {});
    container.listen(favoritesProvider, (_, _) {});
    for (var i = 0; i < 20 && container.read(playlistContentsProvider).isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final contents = container.read(playlistContentsProvider).single;
    expect(contents.tracks.map((t) => t.id), ['c', 'a']);
    expect(container.read(favoritesProvider).map((t) => t.id), ['d']);
  });
}
