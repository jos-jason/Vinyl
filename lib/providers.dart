import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/database.dart';
import 'data/file_store.dart';
import 'domain/library.dart';
import 'library/importer.dart';

/// Overridden in `main` with the opened folder.
final fileStoreProvider = Provider<FileStore>((ref) => throw UnimplementedError());

final databaseProvider = Provider<VinylDatabase>((ref) {
  final db = VinylDatabase();
  ref.onDispose(db.close);
  return db;
});

final importerProvider = Provider<Importer>(
  (ref) => Importer(db: ref.watch(databaseProvider), store: ref.watch(fileStoreProvider)),
);

final tracksProvider = StreamProvider<List<Track>>((ref) => ref.watch(databaseProvider).watchTracks());

/// Every song, sorted by title.
final songsProvider = Provider<List<Track>>((ref) => sortSongs(ref.watch(tracksProvider).value ?? const []));

final playlistsProvider = StreamProvider<List<Playlist>>((ref) => ref.watch(databaseProvider).watchPlaylists());

final _entriesProvider = StreamProvider<List<PlaylistEntry>>((ref) => ref.watch(databaseProvider).watchEntries());

/// A playlist with its songs in order; each place keeps its entry id so one
/// copy of a song can be removed or moved.
class PlaylistContents {
  const PlaylistContents(this.playlist, this.places);
  final Playlist playlist;
  final List<({PlaylistEntry entry, Track track})> places;

  List<Track> get tracks => [for (final p in places) p.track];
  Duration get duration => tracks.fold(Duration.zero, (sum, t) => sum + (t.duration ?? Duration.zero));
}

/// Every playlist with its songs. Entries whose song is gone are left out.
final playlistContentsProvider = Provider<List<PlaylistContents>>((ref) {
  final playlists = ref.watch(playlistsProvider).value ?? const [];
  final entries = ref.watch(_entriesProvider).value ?? const [];
  final byId = {for (final t in ref.watch(tracksProvider).value ?? const <Track>[]) t.id: t};
  return [
    for (final p in playlists)
      PlaylistContents(p, [
        for (final e in entries)
          if (e.playlistId == p.id && byId[e.trackId] != null) (entry: e, track: byId[e.trackId]!),
      ]),
  ];
});

/// The songs marked with the heart, newest additions first.
final favoritesProvider = Provider<List<Track>>((ref) => ref.watch(songsProvider).where((t) => t.favorite).toList());

final albumsProvider = Provider<List<Album>>((ref) => buildAlbums(ref.watch(songsProvider)));

final artistsProvider = Provider<List<Artist>>((ref) => buildArtists(ref.watch(albumsProvider)));

class ImportState {
  const ImportState({this.progress, this.message});

  /// While an import runs.
  final ImportProgress? progress;

  /// What the last import did, until dismissed.
  final String? message;
}

/// Runs imports in the background of the UI and reports on them.
class ImportController extends Notifier<ImportState> {
  @override
  ImportState build() => const ImportState();

  bool get running => state.progress != null;

  Future<void> start(List<String> paths) async {
    if (running || paths.isEmpty) return;
    state = const ImportState(progress: ImportProgress(done: 0, total: 0, current: ''));
    try {
      final report = await ref
          .read(importerProvider)
          .importPaths(paths, onProgress: (p) => state = ImportState(progress: p));
      state = ImportState(message: report.summary);
    } catch (e) {
      state = ImportState(message: 'Importing stopped: $e');
    }
  }

  void dismiss() => state = const ImportState();
}

final importProvider = NotifierProvider<ImportController, ImportState>(ImportController.new);
