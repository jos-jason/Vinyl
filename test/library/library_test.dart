import 'package:flutter_test/flutter_test.dart';
import 'package:vinyl/data/database.dart';
import 'package:vinyl/domain/library.dart';

var _n = 0;
Track track(
  String title, {
  String artist = '',
  String albumArtist = '',
  String album = '',
  int? no,
  int? disc,
  int? year,
  String? art,
  int minutes = 3,
}) => Track(
  id: '${_n++}',
  favorite: false,
  title: title,
  artist: artist,
  albumArtist: albumArtist,
  album: album,
  genre: '',
  trackNumber: no,
  discNumber: disc,
  year: year,
  durationMs: minutes * 60000,
  file: 'audio/$title.mp3',
  art: art,
  fingerprint: 'f$title',
  addedAt: DateTime(2026, 1, 1 + _n),
);

void main() {
  test('songs sort by title ignoring case and a leading "The"', () {
    final sorted = sortSongs([track('beta'), track('The Alpha'), track('Charlie')]).map((t) => t.title);
    expect(sorted, ['The Alpha', 'beta', 'Charlie']);
  });

  test('albums group by album artist and name, in disc and track order', () {
    final albums = buildAlbums([
      track('B', artist: 'Band', album: 'Rec', no: 2),
      track('A', artist: 'Band', album: 'Rec', no: 1),
      track('D2', artist: 'Band', album: 'Rec', no: 1, disc: 2),
      track('Other', artist: 'Someone', album: 'Rec', no: 1),
    ]);
    expect(albums, hasLength(2));
    final band = albums.firstWhere((a) => a.artist == 'Band');
    expect(band.tracks.map((t) => t.title), ['A', 'B', 'D2']);
  });

  test('a compilation stays one album under its album artist', () {
    final albums = buildAlbums([
      track('One', artist: 'X', albumArtist: 'Various', album: 'Hits', no: 1),
      track('Two', artist: 'Y', albumArtist: 'Various', album: 'Hits', no: 2),
    ]);
    expect(albums, hasLength(1));
    expect(albums.single.artist, 'Various');
  });

  test('missing tags fall back to Unknown names', () {
    final a = buildAlbums([track('Loose')]).single;
    expect(a.title, unknownAlbum);
    expect(a.artist, unknownArtist);
  });

  test('an album takes its cover and year from any track that has one, and its newest add date', () {
    final a = buildAlbums([
      track('A', album: 'R', artist: 'B'),
      track('B', album: 'R', artist: 'B', art: 'art/x.jpg', year: 2001),
    ]).single;
    expect(a.art, 'art/x.jpg');
    expect(a.year, 2001);
    expect(a.addedAt, a.tracks.map((t) => t.addedAt).reduce((x, y) => x.isAfter(y) ? x : y));
    expect(a.duration, const Duration(minutes: 6));
  });

  test('artists list their albums by year', () {
    final artists = buildArtists(
      buildAlbums([
        track('a', artist: 'Band', album: 'Later', year: 2005),
        track('b', artist: 'Band', album: 'Earlier', year: 1999),
        track('c', artist: 'The Alpha', album: 'Only'),
      ]),
    );
    expect(artists.map((a) => a.name), ['The Alpha', 'Band']);
    expect(artists.last.albums.map((a) => a.title), ['Earlier', 'Later']);
  });
}
