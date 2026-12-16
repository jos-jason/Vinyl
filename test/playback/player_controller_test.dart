import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vinyl/data/database.dart';
import 'package:vinyl/data/file_store.dart';
import 'package:vinyl/playback/player_controller.dart';
import 'package:vinyl/playback/playback_store.dart';
import 'package:vinyl/providers.dart';
import 'package:vinyl/settings/settings.dart';

TracksCompanion row(String id) =>
    TracksCompanion.insert(id: id, title: id, file: Value('audio/$id.mp3'), fingerprint: id, addedAt: DateTime(2026));

void main() {
  late VinylDatabase db;
  late ProviderContainer container;
  late List<Track> tracks;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    db = VinylDatabase.forTesting(NativeDatabase.memory());
    for (final id in ['a', 'b', 'c', 'd']) {
      await db.addTrack(row(id));
    }
    tracks = (await db.select(db.tracks).get())..sort((x, y) => x.id.compareTo(y.id));
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        databaseProvider.overrideWithValue(db),
        fileStoreProvider.overrideWithValue(FileStore(Directory.systemTemp)),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  PlayerController player() => container.read(playerProvider.notifier);
  PlayerState state() => container.read(playerProvider);
  List<String> order() => [for (final t in state().queue.order) t.id];

  test('playing a list sets the queue and the current song', () async {
    await player().playQueue(tracks, 1);
    expect(state().current!.id, 'b');
    expect(state().playing, isTrue);
    expect(order(), ['a', 'b', 'c', 'd']);
  });

  test('queue edits go through', () async {
    await player().playQueue(tracks, 0);
    await player().playNext(tracks[3]);
    expect(order(), ['a', 'd', 'b', 'c', 'd']);
    await player().addToQueue(tracks[1]);
    expect(order().last, 'b');
    await player().removeFromQueue(1);
    expect(order(), ['a', 'b', 'c', 'd', 'b']);
    await player().moveInQueue(4, 1);
    expect(order(), ['a', 'b', 'b', 'c', 'd']);
    expect(state().current!.id, 'a');
  });

  test('the playing song cannot be removed or moved by the queue calls', () async {
    await player().playQueue(tracks, 1);
    await player().removeFromQueue(1);
    await player().moveInQueue(1, 3);
    expect(order(), ['a', 'b', 'c', 'd']);
  });

  test('shuffle toggles and the original order comes back', () async {
    await player().playQueue(tracks, 2);
    await player().toggleShuffle();
    expect(state().shuffle, isTrue);
    expect(state().current!.id, 'c');
    await player().toggleShuffle();
    expect(order(), ['a', 'b', 'c', 'd']);
    expect(state().current!.id, 'c');
  });

  test('repeat cycles off, all, one', () async {
    expect(state().repeat, Repeat.off);
    await player().cycleRepeat();
    expect(state().repeat, Repeat.all);
    await player().cycleRepeat();
    expect(state().repeat, Repeat.one);
    await player().cycleRepeat();
    expect(state().repeat, Repeat.off);
  });

  test('adding to an empty queue starts it', () async {
    await player().addToQueue(tracks[2]);
    expect(state().current!.id, 'c');
  });

  test('deleting the playing song clears the queue; another song only leaves the queue', () async {
    await player().playQueue(tracks, 0);
    await player().forget(tracks[2]);
    expect(order(), ['a', 'b', 'd']);
    await player().forget(tracks[0]);
    expect(state().queue.isEmpty, isTrue);
    expect(container.read(playbackStoreProvider).load(), isNull);
  });

  test('the queue is saved and restored, paused, with shuffle and repeat', () async {
    await player().playQueue(tracks, 1);
    await player().toggleShuffle();
    await player().cycleRepeat();
    final saved = container.read(playbackStoreProvider).load()!;
    expect(saved.order, hasLength(4));
    expect(saved.shuffle, isTrue);
    expect(saved.repeat, 'all');

    // A new run of the app.
    final prefs = await SharedPreferences.getInstance();
    final again = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        databaseProvider.overrideWithValue(db),
        fileStoreProvider.overrideWithValue(FileStore(Directory.systemTemp)),
      ],
    );
    addTearDown(again.dispose);
    await again.read(playerProvider.notifier).restore();
    final restored = again.read(playerProvider);
    expect(restored.current!.id, 'b');
    expect(restored.playing, isFalse);
    expect(restored.shuffle, isTrue);
    expect(restored.repeat, Repeat.all);
    expect([for (final t in restored.queue.order) t.id], [for (final id in saved.order) id]);
  });

  test('restoring skips songs deleted meanwhile and keeps the right song current', () async {
    await player().playQueue(tracks, 2); // c
    await db.deleteTrack('a');
    final again = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(await SharedPreferences.getInstance()),
        databaseProvider.overrideWithValue(db),
        fileStoreProvider.overrideWithValue(FileStore(Directory.systemTemp)),
      ],
    );
    addTearDown(again.dispose);
    await again.read(playerProvider.notifier).restore();
    expect(again.read(playerProvider).current!.id, 'c');
    expect(again.read(playerProvider).queue.order, hasLength(3));
  });

  test('a snapshot survives a round trip and a damaged one is ignored', () async {
    const s = PlaybackSnapshot(
      order: ['a'],
      original: ['a'],
      index: 0,
      positionMs: 1234,
      shuffle: false,
      repeat: 'off',
    );
    final back = PlaybackSnapshot.fromJson(s.toJson());
    expect(back!.positionMs, 1234);
    expect(PlaybackSnapshot.fromJson({'order': 5}), isNull);
    expect(PlaybackSnapshot.fromJson(null), isNull);
  });
}
