import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'database.g.dart';

/// One song. Files and pictures are named relative to the library folder
/// (see `FileStore`), so the library survives the app's folder moving.
class Tracks extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get artist => text().withDefault(const Constant(''))();
  TextColumn get albumArtist => text().withDefault(const Constant(''))();
  TextColumn get album => text().withDefault(const Constant(''))();
  TextColumn get genre => text().withDefault(const Constant(''))();
  IntColumn get trackNumber => integer().nullable()();
  IntColumn get discNumber => integer().nullable()();
  IntColumn get year => integer().nullable()();
  IntColumn get durationMs => integer().nullable()();

  /// Audio file, like `audio/<id>.mp3`. Null for a song that exists only on
  /// the Navidrome server (it streams).
  TextColumn get file => text().nullable()();

  /// The song's id on the Navidrome server, when it is there.
  TextColumn get remoteId => text().nullable()();

  /// The server's cover id for it, until the picture has been fetched into [art].
  TextColumn get remoteArt => text().nullable()();

  /// Cover picture, like `art/<hash>.jpg`; shared by an album's tracks.
  TextColumn get art => text().nullable()();

  /// Content fingerprint (see media/fingerprint.dart): importing the same
  /// file twice is recognised.
  TextColumn get fingerprint => text()();
  DateTimeColumn get addedAt => dateTime()();

  /// Marked with the heart.
  BoolColumn get favorite => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

class Playlists extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// One place in a playlist. A song can be in a playlist more than once.
class PlaylistEntries extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get playlistId => text()();
  TextColumn get trackId => text()();

  /// Order within the playlist (0, 1, 2, …).
  IntColumn get position => integer()();
}

@DriftDatabase(tables: [Tracks, Playlists, PlaylistEntries])
class VinylDatabase extends _$VinylDatabase {
  VinylDatabase() : super(driftDatabase(name: 'vinyl'));
  VinylDatabase.forTesting(super.e);

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (m, from, to) async {
      // Version 2: songs can live on the server (no file) and carry its ids.
      if (from < 2) {
        await m.alterTable(TableMigration(tracks, newColumns: [tracks.remoteId, tracks.remoteArt, tracks.favorite]));
      }
      // Version 3: playlists and favorites.
      if (from < 3) {
        // (A version-1 library got the column when its table was rebuilt above.)
        if (from >= 2) await m.addColumn(tracks, tracks.favorite);
        await m.createTable(playlists);
        await m.createTable(playlistEntries);
      }
    },
  );

  Stream<List<Track>> watchTracks() => select(tracks).watch();

  Future<void> addTrack(TracksCompanion track) => into(tracks).insert(track);

  Future<bool> hasFingerprint(String fingerprint) async =>
      await (select(tracks)
            ..where((t) => t.fingerprint.equals(fingerprint))
            ..limit(1))
          .getSingleOrNull() !=
      null;

  Future<int> countUsingArt(String art) async {
    final n = tracks.id.count();
    final row =
        await (selectOnly(tracks)
              ..addColumns([n])
              ..where(tracks.art.equals(art)))
            .getSingle();
    return row.read(n) ?? 0;
  }

  Future<void> setDuration(String id, Duration duration) => (update(
    tracks,
  )..where((t) => t.id.equals(id))).write(TracksCompanion(durationMs: Value(duration.inMilliseconds)));

  Future<List<Track>> tracksByIds(Iterable<String> ids) => (select(tracks)..where((t) => t.id.isIn(ids))).get();

  Future<void> setFile(String id, String file) =>
      (update(tracks)..where((t) => t.id.equals(id))).write(TracksCompanion(file: Value(file)));

  Future<void> removeLocalFile(String id) =>
      (update(tracks)..where((t) => t.id.equals(id))).write(const TracksCompanion(file: Value(null)));

  /// Disconnecting from the server: songs only it had go, the rest stay as local songs.
  Future<List<Track>> forgetRemote() async {
    final gone = await (select(tracks)..where((t) => t.file.isNull())).get();
    await (delete(tracks)..where((t) => t.file.isNull())).go();
    await update(tracks).write(const TracksCompanion(remoteId: Value(null), remoteArt: Value(null)));
    return gone;
  }

  Future<List<Track>> allTracks() => select(tracks).get();

  /// Marks a local song as also being on the server.
  Future<void> linkRemote(String id, String remoteId, String? remoteArt) => (update(
    tracks,
  )..where((t) => t.id.equals(id))).write(TracksCompanion(remoteId: Value(remoteId), remoteArt: Value(remoteArt)));

  /// The song is no longer on the server (it stays if there is a file).
  Future<void> unlinkRemote(String id) => (update(
    tracks,
  )..where((t) => t.id.equals(id))).write(const TracksCompanion(remoteId: Value(null), remoteArt: Value(null)));

  /// Gives every song with this server cover id the fetched picture.
  Future<void> setArtForRemote(String remoteArt, String art) => (update(
    tracks,
  )..where((t) => t.remoteArt.equals(remoteArt) & t.art.isNull())).write(TracksCompanion(art: Value(art)));

  Future<void> deleteTrack(String id) => transaction(() async {
    await (delete(playlistEntries)..where((e) => e.trackId.equals(id))).go();
    await (delete(tracks)..where((t) => t.id.equals(id))).go();
    await _renumberAll();
  });

  Future<void> setFavorite(String id, bool favorite) =>
      (update(tracks)..where((t) => t.id.equals(id))).write(TracksCompanion(favorite: Value(favorite)));

  // ---- Playlists ----

  Stream<List<Playlist>> watchPlaylists() =>
      (select(playlists)..orderBy([(p) => OrderingTerm.asc(p.createdAt)])).watch();

  Stream<List<PlaylistEntry>> watchEntries() =>
      (select(playlistEntries)..orderBy([(e) => OrderingTerm.asc(e.position)])).watch();

  Future<List<PlaylistEntry>> entriesOf(String playlistId) =>
      (select(playlistEntries)
            ..where((e) => e.playlistId.equals(playlistId))
            ..orderBy([(e) => OrderingTerm.asc(e.position)]))
          .get();

  Future<String> createPlaylist(String name, {String? id}) async {
    final newId = id ?? DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    await into(playlists).insert(PlaylistsCompanion.insert(id: newId, name: name.trim(), createdAt: DateTime.now()));
    return newId;
  }

  Future<void> renamePlaylist(String id, String name) =>
      (update(playlists)..where((p) => p.id.equals(id))).write(PlaylistsCompanion(name: Value(name.trim())));

  Future<void> deletePlaylist(String id) => transaction(() async {
    await (delete(playlistEntries)..where((e) => e.playlistId.equals(id))).go();
    await (delete(playlists)..where((p) => p.id.equals(id))).go();
  });

  /// Adds songs to the end of a playlist, in the order given.
  Future<void> addToPlaylist(String playlistId, Iterable<String> trackIds) => transaction(() async {
    var next = (await entriesOf(playlistId)).length;
    for (final t in trackIds) {
      await into(playlistEntries)
          .insert(PlaylistEntriesCompanion.insert(playlistId: playlistId, trackId: t, position: next++));
    }
  });

  Future<void> removeEntry(int entryId) => transaction(() async {
    final entry = await (select(playlistEntries)..where((e) => e.id.equals(entryId))).getSingleOrNull();
    if (entry == null) return;
    await (delete(playlistEntries)..where((e) => e.id.equals(entryId))).go();
    await _renumber(entry.playlistId);
  });

  /// Moves the song at place [from] to place [to] (both counted in the current order).
  Future<void> moveEntry(String playlistId, int from, int to) => transaction(() async {
    final entries = await entriesOf(playlistId);
    if (from < 0 || from >= entries.length || to < 0 || to >= entries.length || from == to) return;
    final ids = [for (final e in entries) e.id];
    ids.insert(to, ids.removeAt(from));
    for (var i = 0; i < ids.length; i++) {
      await (update(
        playlistEntries,
      )..where((e) => e.id.equals(ids[i]))).write(PlaylistEntriesCompanion(position: Value(i)));
    }
  });

  Future<void> _renumber(String playlistId) async {
    final entries = await entriesOf(playlistId);
    for (var i = 0; i < entries.length; i++) {
      if (entries[i].position != i) {
        await (update(
          playlistEntries,
        )..where((e) => e.id.equals(entries[i].id))).write(PlaylistEntriesCompanion(position: Value(i)));
      }
    }
  }

  Future<void> _renumberAll() async {
    for (final p in await select(playlists).get()) {
      await _renumber(p.id);
    }
  }
}
