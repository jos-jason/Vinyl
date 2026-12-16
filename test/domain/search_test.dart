import 'package:flutter_test/flutter_test.dart';
import 'package:vinyl/domain/library.dart';
import 'package:vinyl/domain/search.dart';

import '../library/library_test.dart' show track;

SearchResults run(String q) {
  final songs = [
    track('Halo', artist: 'Beyoncé', album: 'I Am'),
    track('Crazy in Love', artist: 'Beyoncé', album: 'Dangerously'),
    track('Yesterday', artist: 'The Beatles', album: 'Help!'),
  ];
  final albums = buildAlbums(songs);
  return search(q, songs: songs, albums: albums, artists: buildArtists(albums));
}

void main() {
  test('blank query finds nothing', () => expect(run('  ').isEmpty, isTrue));

  test('ignores accents and case', () {
    final r = run('BEYONCE');
    expect(r.artists.map((a) => a.name), ['Beyoncé']);
    expect(r.songs, hasLength(2));
  });

  test('every word must match, in any order', () {
    expect(run('love crazy').songs.map((t) => t.title), ['Crazy in Love']);
    expect(run('halo beatles').isEmpty, isTrue);
  });

  test('matches album names and groups results', () {
    final r = run('help');
    expect(r.albums.map((a) => a.title), ['Help!']);
    expect(r.songs.map((t) => t.title), ['Yesterday']);
  });
}
