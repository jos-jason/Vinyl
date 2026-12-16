import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vinyl/data/database.dart';
import 'package:vinyl/data/file_store.dart';
import 'package:vinyl/navidrome/downloader.dart';
import 'package:vinyl/navidrome/server.dart';
import 'package:vinyl/navidrome/subsonic_client.dart';
import 'package:vinyl/providers.dart';

class _Secrets implements Secrets {
  @override
  Future<String?> read(String key) async => 'pw';
  @override
  Future<void> write(String key, String value) async {}
  @override
  Future<void> delete(String key) async {}
}

void main() {
  late Directory tmp;
  late VinylDatabase db;
  late FileStore store;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('vinyl-dl');
    await Directory('${tmp.path}/audio').create();
    db = VinylDatabase.forTesting(NativeDatabase.memory());
    store = FileStore(tmp);
    await db.addTrack(
      TracksCompanion.insert(
        id: 'nd:1',
        title: 'One',
        remoteId: const Value('1'),
        fingerprint: 'nd:1',
        addedAt: DateTime(2026),
      ),
    );
    await db.addTrack(
      TracksCompanion.insert(
        id: 'nd:2',
        title: 'Two',
        remoteId: const Value('2'),
        fingerprint: 'nd:2',
        addedAt: DateTime(2026),
      ),
    );
  });
  tearDown(() async {
    await db.close();
    await tmp.delete(recursive: true);
  });

  Future<Track> track(String id) async => (await db.tracksByIds([id])).single;

  SubsonicClient client(http.Response Function(http.Request) answer) =>
      SubsonicClient(baseUrl: 'http://x', user: 'u', password: 'p', client: MockClient((r) async => answer(r)));

  List<String> audioFiles() =>
      Directory('${tmp.path}/audio').listSync().map((e) => e.path.split('/').last).toList()..sort();

  test('saves the file under its real extension and records it', () async {
    final c = client(
      (r) => http.Response.bytes(
        [1, 2, 3, 4],
        200,
        headers: {'content-type': 'audio/flac', 'content-disposition': 'attachment; filename="01 One.FLAC"'},
      ),
    );
    await TrackDownloader(db: db, store: store, client: c).download(await track('nd:1'));
    final t = await track('nd:1');
    expect(t.file, 'audio/nd_1.flac');
    expect(store.file(t.file!).readAsBytesSync(), [1, 2, 3, 4]);
    expect(audioFiles(), ['nd_1.flac'], reason: 'no temporary file left');
  });

  test('falls back to the content type for the extension', () async {
    final c = client((r) => http.Response.bytes([1], 200, headers: {'content-type': 'audio/mpeg'}));
    await TrackDownloader(db: db, store: store, client: c).download(await track('nd:1'));
    expect((await track('nd:1')).file, 'audio/nd_1.mp3');
  });

  test('reports progress', () async {
    final c = client((r) => http.Response.bytes(List.filled(100, 7), 200, headers: {'content-type': 'audio/flac'}));
    final seen = <double>[];
    await TrackDownloader(db: db, store: store, client: c).download(await track('nd:1'), onProgress: seen.add);
    expect(seen.last, 1.0);
  });

  for (final (name, response) in [
    ('an error page', http.Response('<error/>', 200, headers: {'content-type': 'application/json'})),
    ('a server error', http.Response('', 500)),
    ('an empty file', http.Response.bytes([], 200, headers: {'content-type': 'audio/flac'})),
  ]) {
    test('$name leaves no file and no record', () async {
      final c = client((r) => response);
      await expectLater(
        TrackDownloader(db: db, store: store, client: c).download(await track('nd:1')),
        throwsA(isA<SubsonicException>()),
      );
      expect((await track('nd:1')).file, isNull);
      expect(audioFiles(), isEmpty);
    });
  }

  group('queue', () {
    late ProviderContainer container;

    setUp(() async {
      SharedPreferences.setMockInitialValues({'server.url': 'http://x', 'server.user': 'u'});
      final prefs = await SharedPreferences.getInstance();
      final servers = await ServerStore.open(prefs, _Secrets());
      container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          fileStoreProvider.overrideWithValue(store),
          serverStoreProvider.overrideWithValue(servers),
          clientFactoryProvider.overrideWithValue(
            (c) => client((r) {
              final id = r.url.queryParameters['id'];
              return id == '2'
                  ? http.Response('', 500)
                  : http.Response.bytes([1, 2], 200, headers: {'content-type': 'audio/flac'});
            }),
          ),
        ],
      );
      addTearDown(container.dispose);
    });

    Future<void> settle() async {
      for (var i = 0; i < 50 && container.read(downloadProvider).busy; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    }

    test('downloads what it can and reports what failed', () async {
      container.read(downloadProvider.notifier).download(await db.allTracks());
      expect(container.read(downloadProvider).busy, isTrue);
      await settle();
      expect((await track('nd:1')).file, isNotNull);
      expect((await track('nd:2')).file, isNull);
      expect(container.read(downloadProvider).message, contains('"Two"'));
    });

    test('songs already on the phone are skipped', () async {
      await db.setFile('nd:1', 'audio/have.flac');
      container.read(downloadProvider.notifier).download([await track('nd:1')]);
      expect(container.read(downloadProvider).busy, isFalse);
    });

    test('without a server it says so', () async {
      await container.read(serverStoreProvider).clear();
      final bare = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          fileStoreProvider.overrideWithValue(store),
          serverStoreProvider.overrideWithValue(container.read(serverStoreProvider)),
        ],
      );
      addTearDown(bare.dispose);
      bare.read(downloadProvider.notifier).download([await track('nd:1')]);
      expect(bare.read(downloadProvider).message, contains('Connect'));
    });
  });
}
