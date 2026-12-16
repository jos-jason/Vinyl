import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:convert/convert.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

/// A song as the server describes it.
class RemoteSong {
  const RemoteSong({
    required this.id,
    required this.title,
    this.artist = '',
    this.albumArtist = '',
    this.album = '',
    this.genre = '',
    this.track,
    this.disc,
    this.year,
    this.duration,
    this.coverArt,
  });

  final String id, title, artist, albumArtist, album, genre;
  final int? track, disc, year;
  final Duration? duration;
  final String? coverArt;

  factory RemoteSong.fromJson(Map<String, dynamic> j) {
    String text(String key) => (j[key] as Object?)?.toString() ?? '';
    int? number(String key) => j[key] is num ? (j[key] as num).toInt() : int.tryParse(text(key));
    final seconds = number('duration');
    final title = text('title');
    return RemoteSong(
      id: text('id'),
      title: title.isEmpty ? text('path').split('/').last : title,
      artist: text('artist'),
      albumArtist: text('albumArtist').isNotEmpty ? text('albumArtist') : text('displayAlbumArtist'),
      album: text('album'),
      genre: text('genre'),
      track: number('track'),
      disc: number('discNumber'),
      year: number('year'),
      duration: seconds == null ? null : Duration(seconds: seconds),
      coverArt: text('coverArt').isEmpty ? null : text('coverArt'),
    );
  }
}

class SubsonicException implements Exception {
  SubsonicException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Talks to a Navidrome (or any Subsonic-compatible) server.
///
/// Requests carry a salted hash of the password, never the password itself.
class SubsonicClient {
  SubsonicClient({
    required String baseUrl,
    required this.user,
    required this.password,
    http.Client? client,
    Random? random,
  }) : base = _clean(baseUrl),
       _http = client ?? http.Client(),
       _random = random ?? Random.secure();

  final Uri base;
  final String user, password;
  final http.Client _http;
  final Random _random;

  static const _version = '1.16.1';

  static Uri _clean(String url) {
    var text = url.trim();
    if (!text.contains('://')) text = 'http://$text';
    final uri = Uri.parse(text);
    final path = uri.path.endsWith('/') ? uri.path.substring(0, uri.path.length - 1) : uri.path;
    return uri.replace(path: path, query: '', fragment: '');
  }

  Map<String, String> _auth() {
    final salt = hex.encode([for (var i = 0; i < 8; i++) _random.nextInt(256)]);
    return {
      'u': user,
      't': md5.convert(utf8.encode('$password$salt')).toString(),
      's': salt,
      'v': _version,
      'c': 'vinyl',
      'f': 'json',
    };
  }

  Uri _uri(String method, [Map<String, String> params = const {}]) =>
      base.replace(path: '${base.path}/rest/$method', queryParameters: {..._auth(), ...params});

  Future<Map<String, dynamic>> _call(String method, [Map<String, String> params = const {}]) async {
    final http.Response response;
    try {
      response = await _http.get(_uri(method, params)).timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw SubsonicException('The server took too long to answer.');
    } on Exception {
      // The error text names the full address, which carries the login hash: not shown.
      throw SubsonicException('Could not reach the server. Check the address, and that this phone can reach it.');
    }
    if (response.statusCode != 200) throw SubsonicException('The server answered ${response.statusCode}.');
    final Object? body;
    try {
      body = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw SubsonicException('That address did not answer like a Navidrome server.');
    }
    final reply = body is Map ? body['subsonic-response'] : null;
    if (reply is! Map<String, dynamic>) throw SubsonicException('That address did not answer like a Navidrome server.');
    if (reply['status'] != 'ok') {
      final error = reply['error'];
      final code = error is Map ? error['code'] : null;
      if (code == 40 || code == 41) throw SubsonicException('Wrong user name or password.');
      throw SubsonicException(
        error is Map ? (error['message'] as String? ?? 'The server refused.') : 'The server refused.',
      );
    }
    return reply;
  }

  /// Checks the address and login.
  Future<void> ping() => _call('ping');

  /// Every song on the server, [pageSize] at a time. [onPage] gets the count so far.
  Future<List<RemoteSong>> allSongs({int pageSize = 500, void Function(int count)? onPage}) async {
    final songs = <RemoteSong>[];
    while (true) {
      final reply = await _call('search3', {
        'query': '',
        'artistCount': '0',
        'albumCount': '0',
        'songCount': '$pageSize',
        'songOffset': '${songs.length}',
      });
      final result = reply['searchResult3'];
      final page = result is Map && result['song'] is List ? result['song'] as List : const [];
      for (final j in page) {
        if (j is Map<String, dynamic> && j['isDir'] != true) songs.add(RemoteSong.fromJson(j));
      }
      onPage?.call(songs.length);
      if (page.length < pageSize) return songs;
    }
  }

  /// Where to stream a song from. The address carries a login hash that
  /// stays valid, so it can be handed to the player as is.
  Uri streamUri(String id) => _uri('stream', {'id': id});

  Uri coverUri(String coverArt, {int size = 600}) => _uri('getCoverArt', {'id': coverArt, 'size': '$size'});

  /// A cover picture's bytes, or null if the server has none.
  Future<List<int>?> cover(String coverArt, {int size = 600}) async {
    try {
      final response = await _http.get(coverUri(coverArt, size: size)).timeout(const Duration(seconds: 30));
      final type = response.headers['content-type'] ?? '';
      if (response.statusCode != 200 || !type.startsWith('image/')) return null;
      return response.bodyBytes;
    } on Exception {
      return null;
    }
  }

  /// Downloads a song's original file into [dest], reporting 0..1 as it goes.
  /// Returns the file's extension (without the dot), from what the server says.
  Future<String> download(String id, File dest, {void Function(double progress)? onProgress}) async {
    final http.StreamedResponse response;
    try {
      response = await _http
          .send(http.Request('GET', _uri('download', {'id': id})))
          .timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw SubsonicException('The server took too long to answer.');
    } on Exception {
      throw SubsonicException('Could not reach the server. Check the address, and that this phone can reach it.');
    }
    if (response.statusCode != 200) throw SubsonicException('The server answered ${response.statusCode}.');
    final type = (response.headers['content-type'] ?? '').toLowerCase();
    if (type.startsWith('application/json') || type.startsWith('text/') || type.contains('xml')) {
      throw SubsonicException('The server did not send the file.');
    }
    final total = response.contentLength;
    final sink = dest.openWrite();
    var received = 0;
    try {
      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (total != null && total > 0) onProgress?.call(received / total);
      }
      await sink.close();
    } catch (_) {
      await sink.close().catchError((_) {});
      rethrow;
    }
    if (received == 0) throw SubsonicException('The server sent an empty file.');
    if (total != null && received < total) throw SubsonicException('The download was cut short.');
    return _extension(response.headers['content-disposition'], type);
  }

  static String _extension(String? disposition, String type) {
    final name = RegExp(
      r'''filename\*?=(?:UTF-8'')?"?([^";]+)"?''',
      caseSensitive: false,
    ).firstMatch(disposition ?? '')?.group(1);
    final dot = name?.lastIndexOf('.') ?? -1;
    if (name != null && dot >= 0 && name.length - dot <= 6) {
      return name.substring(dot + 1).toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    }
    const byType = {
      'audio/flac': 'flac',
      'audio/x-flac': 'flac',
      'audio/mpeg': 'mp3',
      'audio/mp3': 'mp3',
      'audio/mp4': 'm4a',
      'audio/x-m4a': 'm4a',
      'audio/aac': 'aac',
      'audio/ogg': 'ogg',
      'audio/opus': 'opus',
      'audio/wav': 'wav',
      'audio/x-wav': 'wav',
      'audio/wave': 'wav',
    };
    return byType[type.split(';').first.trim()] ?? 'audio';
  }

  void close() => _http.close();
}
