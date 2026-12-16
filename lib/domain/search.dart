import '../data/database.dart';
import 'library.dart';

const _accents = {
  'à': 'a',
  'á': 'a',
  'â': 'a',
  'ä': 'a',
  'ã': 'a',
  'å': 'a',
  'ç': 'c',
  'è': 'e',
  'é': 'e',
  'ê': 'e',
  'ë': 'e',
  'ì': 'i',
  'í': 'i',
  'î': 'i',
  'ï': 'i',
  'ñ': 'n',
  'ò': 'o',
  'ó': 'o',
  'ô': 'o',
  'ö': 'o',
  'õ': 'o',
  'ø': 'o',
  'ù': 'u',
  'ú': 'u',
  'û': 'u',
  'ü': 'u',
  'ý': 'y',
  'ÿ': 'y',
  'ß': 'ss',
};

/// Lower case, accents dropped, so "Beyonce" finds "Beyoncé".
String fold(String s) {
  final b = StringBuffer();
  for (final r in s.toLowerCase().runes) {
    final ch = String.fromCharCode(r);
    b.write(_accents[ch] ?? ch);
  }
  return b.toString();
}

class SearchResults {
  const SearchResults({this.artists = const [], this.albums = const [], this.songs = const []});
  final List<Artist> artists;
  final List<Album> albums;
  final List<Track> songs;
  bool get isEmpty => artists.isEmpty && albums.isEmpty && songs.isEmpty;
}

/// Every word of [query] must appear somewhere in the name (any order).
bool _matches(List<String> words, Iterable<String> fields) {
  final hay = fold(fields.join(' '));
  return words.every(hay.contains);
}

SearchResults search(
  String query, {
  required List<Track> songs,
  required List<Album> albums,
  required List<Artist> artists,
}) {
  final words = fold(query).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return const SearchResults();
  return SearchResults(
    artists: artists.where((a) => _matches(words, [a.name])).toList(),
    albums: albums.where((a) => _matches(words, [a.title, a.artist])).toList(),
    songs: songs.where((t) => _matches(words, [t.title, t.artistName, t.albumName])).toList(),
  );
}
