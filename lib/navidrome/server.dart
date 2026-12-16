import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../providers.dart';
import 'subsonic_client.dart';
import 'sync.dart';

class ServerConfig {
  const ServerConfig({required this.url, required this.user, required this.password});
  final String url, user, password;
}

/// Somewhere to keep the password safely (the Android keystore on a phone).
abstract class Secrets {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class KeystoreSecrets implements Secrets {
  const KeystoreSecrets([this._storage = const FlutterSecureStorage()]);
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);
  @override
  Future<void> write(String key, String value) => _storage.write(key: key, value: value);
  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// The saved server login: address and user name in preferences, the
/// password in [Secrets]. Loaded once at start so it can be read at any time.
class ServerStore {
  ServerStore._(this._prefs, this._secrets, this.config);

  final SharedPreferences _prefs;
  final Secrets _secrets;
  ServerConfig? config;

  static Future<ServerStore> open(SharedPreferences prefs, Secrets secrets) async {
    final url = prefs.getString('server.url'), user = prefs.getString('server.user');
    String? password;
    try {
      password = await secrets.read('server.password');
    } catch (_) {}
    final config = url == null || user == null || password == null
        ? null
        : ServerConfig(url: url, user: user, password: password);
    return ServerStore._(prefs, secrets, config);
  }

  Future<void> save(ServerConfig c) async {
    await _secrets.write('server.password', c.password);
    await _prefs.setString('server.url', c.url);
    await _prefs.setString('server.user', c.user);
    config = c;
  }

  Future<void> clear() async {
    await _secrets.delete('server.password');
    await _prefs.remove('server.url');
    await _prefs.remove('server.user');
    config = null;
  }

  /// The address and user name typed last time, even when not connected.
  String? get lastUrl => _prefs.getString('server.url');
  String? get lastUser => _prefs.getString('server.user');
}

/// Overridden in `main` with the loaded store.
final serverStoreProvider = Provider<ServerStore>((ref) => throw UnimplementedError());

/// Builds a client; replaced in tests.
final clientFactoryProvider = Provider<SubsonicClient Function(ServerConfig)>(
  (ref) =>
      (c) => SubsonicClient(baseUrl: c.url, user: c.user, password: c.password),
);

/// The server connected to, or null.
class ServerController extends Notifier<ServerConfig?> {
  @override
  ServerConfig? build() => ref.watch(serverStoreProvider).config;

  /// Tries the login; keeps it only if the server accepts it. Throws [SubsonicException] otherwise.
  Future<void> connect(ServerConfig config) async {
    final client = ref.read(clientFactoryProvider)(config);
    try {
      await client.ping();
    } finally {
      client.close();
    }
    await ref.read(serverStoreProvider).save(config);
    state = config;
  }

  /// Forgets the server: songs only it had leave the library; the others stay.
  Future<void> disconnect() async {
    final db = ref.read(databaseProvider);
    final store = ref.read(fileStoreProvider);
    final gone = await db.forgetRemote();
    for (final art in {for (final t in gone) t.art}.nonNulls) {
      if (await db.countUsingArt(art) == 0) await store.delete(art);
    }
    await ref.read(serverStoreProvider).clear();
    state = null;
    ref.read(syncProvider.notifier).reset();
  }
}

final serverProvider = NotifierProvider<ServerController, ServerConfig?>(ServerController.new);

/// The client for the connected server, or null.
final clientProvider = Provider<SubsonicClient?>((ref) {
  final config = ref.watch(serverProvider);
  if (config == null) return null;
  final client = ref.watch(clientFactoryProvider)(config);
  ref.onDispose(client.close);
  return client;
});

class SyncState {
  const SyncState({this.running = false, this.status, this.lastSynced});
  final bool running;

  /// Progress while running, then what the last sync did.
  final String? status;
  final DateTime? lastSynced;
}

class SyncController extends Notifier<SyncState> {
  @override
  SyncState build() => const SyncState();

  void reset() => state = const SyncState();

  Future<void> sync() async {
    final client = ref.read(clientProvider);
    if (client == null || state.running) return;
    state = const SyncState(running: true, status: 'Starting…');
    try {
      final report = await NavidromeSync(
        db: ref.read(databaseProvider),
        store: ref.read(fileStoreProvider),
        client: client,
      ).run(onStatus: (s) => state = SyncState(running: true, status: s));
      state = SyncState(status: report.summary, lastSynced: DateTime.now());
    } catch (e) {
      state = SyncState(status: 'Could not sync: $e');
    }
  }
}

final syncProvider = NotifierProvider<SyncController, SyncState>(SyncController.new);
