import 'dart:math';

import 'package:drift/drift.dart' show Value;

import '../data/database.dart';
import '../data/file_store.dart';
import '../domain/library.dart';
import 'subsonic_client.dart';

class SyncReport {
  const SyncReport({this.added = 0, this.linked = 0, this.removed = 0, this.total = 0, this.warning});
  final int added, linked, removed, total;
  final String? warning;

  String get summary {
    if (warning != null) return warning!;
    final parts = [
      if (added > 0) '$added new',
      if (linked > 0) '$linked matched to songs already here',
      if (removed > 0) '$removed gone from the server',
    ];
    final what = '$total songs on the server';
    return parts.isEmpty ? 'Up to date: $what.' : '$what: ${parts.join(', ')}.';
  }
}

/// Brings the server's songs into the library.
///
/// A song that is already here (same title, artist and album, nearly the same
/// length) is linked to the server's copy rather than added twice, so it plays
/// from the file and is never listed twice.
class NavidromeSync {
  NavidromeSync({required this.db, required this.store, required this.client});

  final VinylDatabase db;
  final FileStore store;
  final SubsonicClient client;

  static String _norm(String s) =>
      s.toLowerCase().replaceAll(RegExp(r"['’]"), '').replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ').trim();
  static String _key(String title, String artist, String album) => '${_norm(title)}|${_norm(artist)}|${_norm(album)}';

  Future<SyncReport> run({void Function(String status)? onStatus}) async {
    onStatus?.call('Reading the server…');
    final songs = await client.allSongs(onPage: (n) => onStatus?.call('Reading the server… $n songs'));
    final existing = await db.allTracks();
    final remoteIds = {
      for (final t in existing)
        if (t.remoteId != null) t.remoteId!: t,
    };

    if (songs.isEmpty && remoteIds.isNotEmpty) {
      return const SyncReport(warning: 'The server listed no songs, so nothing was changed.');
    }

    // Local songs the server might also have, by what identifies a song.
    final unlinked = <String, List<Track>>{};
    for (final t in existing) {
      if (t.remoteId == null && t.file != null) (unlinked[_key(t.title, t.artistName, t.album)] ??= []).add(t);
    }

    var added = 0, linked = 0;
    final seen = <String>{};
    for (final s in songs) {
      if (!seen.add(s.id)) continue;
      if (remoteIds.containsKey(s.id)) continue;
      final candidates = unlinked[_key(s.title, s.artist.isNotEmpty ? s.artist : s.albumArtist, s.album)];
      final match = candidates?.where((t) => _closeInLength(t, s)).firstOrNull;
      if (match != null) {
        candidates!.remove(match);
        await db.linkRemote(match.id, s.id, match.art == null ? s.coverArt : null);
        linked++;
      } else {
        await db.addTrack(
          TracksCompanion.insert(
            id: 'nd:${s.id}',
            title: s.title,
            artist: Value(s.artist),
            albumArtist: Value(s.albumArtist),
            album: Value(s.album),
            genre: Value(s.genre),
            trackNumber: Value(s.track),
            discNumber: Value(s.disc),
            year: Value(s.year),
            durationMs: Value(s.duration?.inMilliseconds),
            remoteId: Value(s.id),
            remoteArt: Value(s.coverArt),
            fingerprint: 'nd:${s.id}',
            addedAt: DateTime.now(),
          ),
        );
        added++;
      }
    }

    var removed = 0;
    for (final entry in remoteIds.entries) {
      if (seen.contains(entry.key)) continue;
      final t = entry.value;
      if (t.file == null) {
        await db.deleteTrack(t.id);
        removed++;
      } else {
        await db.unlinkRemote(t.id);
      }
    }

    await fetchCovers(onStatus: onStatus);
    return SyncReport(added: added, linked: linked, removed: removed, total: seen.length);
  }

  static bool _closeInLength(Track t, RemoteSong s) {
    final a = t.durationMs, b = s.duration?.inMilliseconds;
    return a == null || b == null || (a - b).abs() <= 3000;
  }

  /// Downloads each album's cover once, a few at a time.
  Future<void> fetchCovers({void Function(String status)? onStatus}) async {
    final tracks = await db.allTracks();
    final wanted = {
      for (final t in tracks)
        if (t.art == null && t.remoteArt != null) t.remoteArt!,
    }.toList();
    var done = 0;
    for (var i = 0; i < wanted.length; i += 4) {
      onStatus?.call('Fetching covers… $done of ${wanted.length}');
      await Future.wait([for (final id in wanted.sublist(i, min(i + 4, wanted.length))) _cover(id)]);
      done = min(i + 4, wanted.length);
    }
  }

  Future<void> _cover(String coverArt) async {
    final bytes = await client.cover(coverArt);
    if (bytes == null || bytes.isEmpty) return;
    final name = 'art/nd-${coverArt.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}.jpg';
    await store.file(name).writeAsBytes(bytes);
    await db.setArtForRemote(coverArt, name);
  }
}
