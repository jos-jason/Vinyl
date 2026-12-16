import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vinyl/data/database.dart';
import 'package:vinyl/data/file_store.dart';
import 'package:vinyl/navidrome/server.dart';
import 'package:vinyl/navidrome/subsonic_client.dart';
import 'package:vinyl/navidrome/sync.dart';

Map<String, dynamic> song(
  String id,
  String title, {
  String artist = 'Band',
  String album = 'Rec',
  int seconds = 100,
  String? cover,
}) => {
  'id': id,
  'title': title,
  'artist': artist,
  'album': album,
  'duration': seconds,
  'track': 1,
  'year': 2020,
  'coverArt': ?cover,
};

http.Response ok(Map<String, dynamic> body) => http.Response(
  jsonEncode({
    'subsonic-response': {'status': 'ok', 'version': '1.16.1', ...body},
  }),
  200,
  headers: {'content-type': 'application/json'},
);

class MemorySecrets implements Secrets {
  final map = <String, String>{};
  @override
  Future<String?> read(String key) async => map[key];
  @override
  Future<void> write(String key, String value) async => map[key] = value;
  @override
  Future<void> delete(String key) async => map.remove(key);
}

void main() {
  group('client', () {
    SubsonicClient client(http.Client c) =>
        SubsonicClient(baseUrl: 'nas.local:4533/', user: 'jj', password: 'sesame', client: c, random: Random(1));

    test('signs requests with a salted hash, not the password', () async {
      late Uri seen;
      final c = client(
        MockClient((r) async {
          seen = r.url;
          return ok({});
        }),
      );
      await c.ping();
      expect(seen.scheme, 'http');
      expect(seen.host, 'nas.local');
      expect(seen.port, 4533);
      expect(seen.path, '/rest/ping');
      final q = seen.queryParameters;
      expect(q['u'], 'jj');
      expect(q['t'], md5.convert(utf8.encode('sesame${q['s']}')).toString());
      expect(seen.toString(), isNot(contains('sesame')));
      expect(q['f'], 'json');
    });

    test('keeps a path the server lives under', () async {
      late Uri seen;
      final c = SubsonicClient(
        baseUrl: 'https://home.example/music/',
        user: 'a',
        password: 'b',
        client: MockClient((r) async {
          seen = r.url;
          return ok({});
        }),
      );
      await c.ping();
      expect(seen.toString(), startsWith('https://home.example/music/rest/ping?'));
    });

    test('says so when the login is wrong', () async {
      final c = client(
        MockClient(
          (r) async => http.Response(
            jsonEncode({
              'subsonic-response': {
                'status': 'failed',
                'error': {'code': 40, 'message': 'Wrong username or password'},
              },
            }),
            200,
          ),
        ),
      );
      expect(
        c.ping(),
        throwsA(isA<SubsonicException>().having((e) => e.message, 'message', 'Wrong user name or password.')),
      );
    });

    test('says so when the address is not a Navidrome server', () async {
      final c = client(MockClient((r) async => http.Response('<html>hello</html>', 200)));
      expect(
        c.ping(),
        throwsA(isA<SubsonicException>().having((e) => e.message, 'message', contains('did not answer like'))),
      );
    });

    test('says so when the server is unreachable', () async {
      final c = client(MockClient((r) async => throw const SocketException('no route')));
      expect(
        c.ping(),
        throwsA(
          isA<SubsonicException>().having(
            (e) => e.message,
            'message',
            allOf(contains('Could not reach'), isNot(contains('no route'))),
          ),
        ),
      );
    });

    test('an error never shows the signed address', () async {
      final c = client(MockClient((r) async => throw http.ClientException('failed', r.url)));
      try {
        await c.ping();
        fail('should throw');
      } on SubsonicException catch (e) {
        expect(e.message, isNot(contains('rest/ping')));
        expect(e.message, isNot(contains('sesame')));
      }
    });

    test('reads every song, page by page', () async {
      final offsets = <String>[];
      final all = [for (var i = 0; i < 5; i++) song('s$i', 'Song $i')];
      final c = client(
        MockClient((r) async {
          final offset = int.parse(r.url.queryParameters['songOffset']!);
          offsets.add('$offset');
          return ok({
            'searchResult3': {'song': all.skip(offset).take(2).toList()},
          });
        }),
      );
      final songs = await c.allSongs(pageSize: 2);
      expect(songs.map((s) => s.id), ['s0', 's1', 's2', 's3', 's4']);
      expect(offsets, ['0', '2', '4']);
      expect(songs.first.duration, const Duration(seconds: 100));
    });

    test('an empty server gives an empty list', () async {
      final c = client(MockClient((r) async => ok({'searchResult3': {}})));
      expect(await c.allSongs(), isEmpty);
    });

    test('stream and cover addresses are signed', () {
      final c = client(MockClient((r) async => ok({})));
      expect(c.streamUri('abc').path, '/rest/stream');
      expect(c.streamUri('abc').queryParameters['id'], 'abc');
      expect(c.coverUri('al-1').queryParameters, containsPair('size', '600'));
    });

    test('a cover that is not an image is ignored', () async {
      final c = client(MockClient((r) async => http.Response('nope', 200, headers: {'content-type': 'text/xml'})));
      expect(await c.cover('x'), isNull);
    });
  });

  group('sync', () {
    late Directory tmp;
    late VinylDatabase db;
    late FileStore store;

    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('vinyl-sync');
      db = VinylDatabase.forTesting(NativeDatabase.memory());
      store = FileStore(tmp);
      await Directory('${tmp.path}/art').create();
    });
    tearDown(() async {
      await db.close();
      await tmp.delete(recursive: true);
    });

    NavidromeSync sync(List<Map<String, dynamic>> songs, {Set<String> covers = const {}}) => NavidromeSync(
      db: db,
      store: store,
      client: SubsonicClient(
        baseUrl: 'http://x',
        user: 'u',
        password: 'p',
        client: MockClient((r) async {
          if (r.url.path.endsWith('getCoverArt')) {
            return covers.contains(r.url.queryParameters['id'])
                ? http.Response.bytes([1, 2, 3], 200, headers: {'content-type': 'image/jpeg'})
                : http.Response('', 404);
          }
          return ok({
            'searchResult3': {'song': songs},
          });
        }),
      ),
    );

    Future<void> local(String id, String title, {String artist = 'Band', String album = 'Rec', int? ms = 100000}) =>
        db.addTrack(
          TracksCompanion.insert(
            id: id,
            title: title,
            artist: Value(artist),
            album: Value(album),
            durationMs: Value(ms),
            file: Value('audio/$id.mp3'),
            fingerprint: id,
            addedAt: DateTime(2026),
          ),
        );

    test('adds songs only the server has, as streamed songs', () async {
      final r = await sync([song('1', 'One'), song('2', 'Two')]).run();
      expect(r.added, 2);
      final t = await db.allTracks();
      expect(t.map((x) => x.title).toSet(), {'One', 'Two'});
      expect(t.every((x) => x.file == null && x.remoteId != null), isTrue);
    });

    test('a different title is a different song', () async {
      await local('L1', 'One');
      final r = await sync([song('1', 'Uno'), song('2', 'Two')]).run();
      expect(r.linked, 0, reason: 'a different title is a different song');
      expect(r.added, 2);
    });

    test('matches by title, artist and album, ignoring case and punctuation', () async {
      await local('L1', "Don't Stop", artist: 'The Band');
      final r = await sync([song('1', 'dont stop', artist: 'the band')]).run();
      expect(r.linked, 1);
      expect(r.added, 0);
      final t = (await db.allTracks()).single;
      expect([t.id, t.remoteId, t.file], ['L1', '1', 'audio/L1.mp3']);
    });

    test('does not match a different recording of a similar length', () async {
      await local('L1', 'One', ms: 100000);
      final r = await sync([song('1', 'One', seconds: 300)]).run();
      expect(r.linked, 0);
      expect(r.added, 1);
    });

    test('two server songs do not both claim one local song', () async {
      await local('L1', 'One');
      final r = await sync([song('1', 'One'), song('2', 'One')]).run();
      expect(r.linked, 1);
      expect(r.added, 1);
    });

    test('a second sync changes nothing, and drops songs that left the server', () async {
      await sync([song('1', 'One'), song('2', 'Two')]).run();
      var r = await sync([song('1', 'One'), song('2', 'Two')]).run();
      expect([r.added, r.linked, r.removed], [0, 0, 0]);
      r = await sync([song('1', 'One')]).run();
      expect(r.removed, 1);
      expect((await db.allTracks()).single.title, 'One');
    });

    test('a song with a file stays when it leaves the server, unlinked', () async {
      await local('L1', 'One');
      await sync([song('1', 'One')]).run();
      await sync([song('9', 'Other')]).run();
      final t = (await db.allTracks()).firstWhere((x) => x.id == 'L1');
      expect(t.remoteId, isNull);
      expect(t.file, isNotNull);
    });

    test('an empty answer does not wipe the library', () async {
      await sync([song('1', 'One')]).run();
      final r = await sync([]).run();
      expect(r.warning, isNotNull);
      expect(await db.allTracks(), hasLength(1));
    });

    test('fetches each cover once and gives it to every song of the album', () async {
      final r = await sync(
        [song('1', 'One', cover: 'al-1'), song('2', 'Two', cover: 'al-1'), song('3', 'Three', cover: 'al-2')],
        covers: {'al-1'},
      ).run();
      expect(r.added, 3);
      final t = await db.allTracks();
      final withArt = t.where((x) => x.art != null).toList();
      expect(withArt, hasLength(2));
      expect(withArt.map((x) => x.art).toSet(), hasLength(1));
      expect(store.file(withArt.first.art!).readAsBytesSync(), [1, 2, 3]);
      expect(t.firstWhere((x) => x.title == 'Three').art, isNull);
    });

    test('disconnecting drops server-only songs and keeps the rest', () async {
      await local('L1', 'One');
      await sync([song('1', 'One'), song('2', 'Two')]).run();
      final gone = await db.forgetRemote();
      expect(gone, hasLength(1));
      final left = await db.allTracks();
      expect(left.single.id, 'L1');
      expect(left.single.remoteId, isNull);
    });
  });

  group('saved login', () {
    test('the password goes to the secret store, not the preferences', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final secrets = MemorySecrets();
      final store = await ServerStore.open(prefs, secrets);
      expect(store.config, isNull);
      await store.save(const ServerConfig(url: 'http://nas', user: 'jj', password: 'sesame'));
      expect(prefs.getKeys().any((k) => prefs.get(k).toString().contains('sesame')), isFalse);

      final again = await ServerStore.open(prefs, secrets);
      expect([again.config!.url, again.config!.user, again.config!.password], ['http://nas', 'jj', 'sesame']);

      await again.clear();
      expect((await ServerStore.open(prefs, secrets)).config, isNull);
    });
  });
}
