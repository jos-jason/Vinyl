import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vinyl/data/database.dart';

void main() {
  test('a library from version 1 upgrades and keeps its songs', () async {
    final db = VinylDatabase.forTesting(
      NativeDatabase.memory(
        setup: (raw) {
          raw.execute('''
        CREATE TABLE tracks (
          id TEXT NOT NULL PRIMARY KEY, title TEXT NOT NULL,
          artist TEXT NOT NULL DEFAULT '', album_artist TEXT NOT NULL DEFAULT '',
          album TEXT NOT NULL DEFAULT '', genre TEXT NOT NULL DEFAULT '',
          track_number INTEGER NULL, disc_number INTEGER NULL, year INTEGER NULL, duration_ms INTEGER NULL,
          file TEXT NOT NULL, art TEXT NULL, fingerprint TEXT NOT NULL, added_at INTEGER NOT NULL
        )''');
          raw.execute(
            "INSERT INTO tracks (id, title, artist, file, fingerprint, added_at) VALUES ('a', 'Song', 'Band', 'audio/a.mp3', 'fp', 1700000000)",
          );
          raw.execute('PRAGMA user_version = 1');
        },
      ),
    );
    addTearDown(db.close);

    final t = (await db.allTracks()).single;
    expect([t.id, t.title, t.artist, t.file], ['a', 'Song', 'Band', 'audio/a.mp3']);
    expect(t.remoteId, isNull);
    expect(t.remoteArt, isNull);

    // And the new shape works: a song with no file.
    await db.addTrack(TracksCompanion.insert(id: 'nd:1', title: 'Cloud', fingerprint: 'nd:1', addedAt: DateTime(2026)));
    expect(await db.allTracks(), hasLength(2));
  });

  test('a library from version 2 upgrades and gets playlists and favorites', () async {
    final db = VinylDatabase.forTesting(
      NativeDatabase.memory(
        setup: (raw) {
          raw.execute('''
        CREATE TABLE tracks (
          id TEXT NOT NULL PRIMARY KEY, title TEXT NOT NULL,
          artist TEXT NOT NULL DEFAULT '', album_artist TEXT NOT NULL DEFAULT '',
          album TEXT NOT NULL DEFAULT '', genre TEXT NOT NULL DEFAULT '',
          track_number INTEGER NULL, disc_number INTEGER NULL, year INTEGER NULL, duration_ms INTEGER NULL,
          file TEXT NULL, remote_id TEXT NULL, remote_art TEXT NULL, art TEXT NULL, fingerprint TEXT NOT NULL, added_at INTEGER NOT NULL
        )''');
          raw.execute(
            "INSERT INTO tracks (id, title, file, fingerprint, added_at) VALUES ('a', 'Song', 'audio/a.mp3', 'fp', 1700000000)",
          );
          raw.execute('PRAGMA user_version = 2');
        },
      ),
    );
    addTearDown(db.close);

    final t = (await db.allTracks()).single;
    expect(t.favorite, isFalse);
    final p = await db.createPlaylist('New');
    await db.addToPlaylist(p, ['a']);
    expect(await db.entriesOf(p), hasLength(1));
  });
}
