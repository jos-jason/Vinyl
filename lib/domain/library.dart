import '../data/database.dart';

const unknownArtist = 'Unknown Artist';
const unknownAlbum = 'Unknown Album';

/// Sorts "The Beatles" under B, case-insensitively, as the Music app does.
String sortKey(String s) {
  final t = s.trim().toLowerCase();
  return t.startsWith('the ') ? t.substring(4) : t;
}

extension TrackNames on Track {
  /// Who the album is by: the album artist, else the track's artist.
  String get albumBy => albumArtist.isNotEmpty ? albumArtist : (artist.isNotEmpty ? artist : unknownArtist);
  String get albumName => album.isNotEmpty ? album : unknownAlbum;
  String get artistName => artist.isNotEmpty ? artist : albumBy;
  Duration? get duration => durationMs == null ? null : Duration(milliseconds: durationMs!);
}

class Album {
  Album({required this.title, required this.artist, required this.tracks})
    : key = '$artist\u0000$title',
      art = tracks.map((t) => t.art).whereType<String>().firstOrNull,
      year = tracks.map((t) => t.year).whereType<int>().firstOrNull,
      addedAt = tracks.map((t) => t.addedAt).reduce((a, b) => a.isAfter(b) ? a : b);

  final String key, title, artist;

  /// In play order: disc, then track number, then title.
  final List<Track> tracks;
  final String? art;
  final int? year;

  /// When the newest of its tracks was added.
  final DateTime addedAt;

  Duration get duration => tracks.fold(Duration.zero, (a, t) => a + (t.duration ?? Duration.zero));
}

class Artist {
  Artist({required this.name, required this.albums});
  final String name;
  final List<Album> albums;
  int get trackCount => albums.fold(0, (n, a) => n + a.tracks.length);
}

List<Track> sortSongs(Iterable<Track> tracks) =>
    tracks.toList()..sort((a, b) => sortKey(a.title).compareTo(sortKey(b.title)));

int _byPlayOrder(Track a, Track b) {
  final d = (a.discNumber ?? 1).compareTo(b.discNumber ?? 1);
  if (d != 0) return d;
  final n = (a.trackNumber ?? 1 << 30).compareTo(b.trackNumber ?? 1 << 30);
  return n != 0 ? n : sortKey(a.title).compareTo(sortKey(b.title));
}

/// Groups tracks into albums by album artist and album name, sorted by title.
List<Album> buildAlbums(Iterable<Track> tracks) {
  final groups = <String, List<Track>>{};
  for (final t in tracks) {
    groups.putIfAbsent('${t.albumBy}\u0000${t.albumName}', () => []).add(t);
  }
  return [
    for (final g in groups.values)
      Album(title: g.first.albumName, artist: g.first.albumBy, tracks: g..sort(_byPlayOrder)),
  ]..sort((a, b) => sortKey(a.title).compareTo(sortKey(b.title)));
}

List<Artist> buildArtists(Iterable<Album> albums) {
  final groups = <String, List<Album>>{};
  for (final a in albums) {
    groups.putIfAbsent(a.artist, () => []).add(a);
  }
  return [
    for (final e in groups.entries)
      Artist(
        name: e.key,
        albums: e.value
          ..sort((a, b) {
            final y = (a.year ?? 1 << 30).compareTo(b.year ?? 1 << 30);
            return y != 0 ? y : sortKey(a.title).compareTo(sortKey(b.title));
          }),
      ),
  ]..sort((a, b) => sortKey(a.name).compareTo(sortKey(b.name)));
}
