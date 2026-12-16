import 'dart:async';
import 'dart:math';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import '../data/database.dart';
import '../domain/library.dart';
import '../navidrome/server.dart';
import '../providers.dart';
import '../settings/settings.dart';
import 'audio_handler.dart';
import 'play_queue.dart';
import 'playback_store.dart';

enum Repeat { off, all, one }

class PlayerState {
  const PlayerState({this.queue = PlayQueue.empty, this.playing = false, this.repeat = Repeat.off});

  static const empty = PlayerState();

  final PlayQueue queue;
  final bool playing;
  final Repeat repeat;

  Track? get current => queue.current;
  bool get shuffle => queue.shuffle;

  PlayerState copyWith({PlayQueue? queue, bool? playing, Repeat? repeat}) =>
      PlayerState(queue: queue ?? this.queue, playing: playing ?? this.playing, repeat: repeat ?? this.repeat);
}

/// Overridden in `main` with the running handler; null in tests, where the
/// controller keeps its state but plays nothing.
final audioHandlerProvider = Provider<VinylAudioHandler?>((ref) => null);

final playbackStoreProvider = Provider<PlaybackStore>((ref) => PlaybackStore(ref.watch(sharedPreferencesProvider)));

/// What is playing and what is queued, and the controls over it.
///
/// Only what the UI shows is state; the clock (position) is a separate stream
/// so nothing rebuilds twice a second. The queue is kept in exactly the order
/// the player holds it (see [PlayQueue]), and every change to it is applied to
/// the player in place, so playing is never interrupted.
class PlayerController extends Notifier<PlayerState> {
  final _subscriptions = <StreamSubscription<Object?>>[];
  Timer? _saver;
  bool _attached = false;

  /// True while the player's list is being edited in several steps, during
  /// which its index reports are not trusted.
  bool _editing = false;
  final _random = Random();

  VinylAudioHandler? get _handler => ref.read(audioHandlerProvider);
  AudioPlayer? get _player => _handler?.player;

  @override
  PlayerState build() {
    ref.onDispose(() {
      for (final s in _subscriptions) {
        s.cancel();
      }
      _saver?.cancel();
    });
    return PlayerState.empty;
  }

  /// Starts listening to the player the first time it is needed.
  void _attach() {
    final player = _player;
    if (_attached || player == null) return;
    _attached = true;
    _subscriptions.addAll([
      player.currentIndexStream.listen((i) {
        if (_editing || i == null || i == state.queue.index || i >= state.queue.order.length) return;
        state = state.copyWith(queue: state.queue.withIndex(i));
        _showCurrent();
        _persist();
      }),
      player.playingStream.listen((playing) {
        state = state.copyWith(playing: playing);
        _persist();
      }),
      player.durationStream.listen((d) {
        final track = state.current;
        if (d != null && track != null && track.durationMs == null) {
          ref.read(databaseProvider).setDuration(track.id, d);
        }
      }),
      player.processingStateStream.listen((s) async {
        if (s == ProcessingState.completed) {
          // End of the queue: rest at the start, paused.
          await player.pause();
          await player.seek(Duration.zero, index: 0);
        }
      }),
    ]);
    // Remember where we are, in case the app is closed while playing.
    _saver = Timer.periodic(const Duration(seconds: 5), (_) {
      if (state.playing) _persist();
    });
  }

  /// Position, for scrubbers and the tonearm. Empty until the player exists.
  Stream<Duration> get positionStream => _player?.positionStream ?? const Stream.empty();

  /// The length of the current song: the library's, else the player's.
  Duration? get duration => state.current?.duration ?? _player?.duration;

  /// The song's own file if it is here, else its stream from the server.
  AudioSource _source(Track t) {
    final file = t.file == null ? null : ref.read(fileStoreProvider).file(t.file!);
    if (file != null && file.existsSync()) return AudioSource.file(file.path);
    return AudioSource.uri(ref.read(clientProvider)!.streamUri(t.remoteId!));
  }

  /// Whether the song can play now: it has a file, or the server is connected.
  bool _playable(Track t) => t.file != null || (t.remoteId != null && ref.read(clientProvider) != null);

  void _showCurrent() {
    final t = state.current;
    final store = ref.read(fileStoreProvider);
    _handler?.showItem(
      t == null
          ? null
          : MediaItem(
              id: t.id,
              title: t.title,
              artist: t.artistName,
              album: t.albumName,
              duration: t.duration,
              artUri: t.art == null ? null : store.file(t.art!).uri,
            ),
    );
  }

  /// Loads [queue] into the player at [position]; playing starts if [play].
  Future<void> _load(PlayQueue queue, {Duration position = Duration.zero, bool play = true}) async {
    state = state.copyWith(queue: queue, playing: play);
    _showCurrent();
    final player = _player;
    if (player == null) {
      _persist();
      return;
    }
    _attach();
    try {
      await player.setAudioSources(
        [for (final t in queue.order) _source(t)],
        initialIndex: queue.index,
        initialPosition: position,
      );
      await player.setLoopMode(_loopMode(state.repeat));
      if (play) await _handler!.play();
    } catch (e) {
      debugPrint('Could not play: $e');
      state = state.copyWith(playing: false);
    }
    _persist();
  }

  static LoopMode _loopMode(Repeat m) => switch (m) {
    Repeat.off => LoopMode.off,
    Repeat.all => LoopMode.all,
    Repeat.one => LoopMode.one,
  };

  /// Plays [tracks] from [index]; with [shuffle], that song first and the rest shuffled.
  Future<void> playQueue(List<Track> tracks, int index, {bool shuffle = false}) async {
    final chosen = index < tracks.length ? tracks[index] : null;
    final playable = tracks.where(_playable).toList();
    if (playable.isEmpty) return;
    final at = chosen == null ? 0 : playable.indexWhere((t) => t.id == chosen.id);
    await _load(PlayQueue.start(playable, at < 0 ? 0 : at, shuffle: shuffle, random: _random));
  }

  /// All of [tracks] in random order.
  Future<void> shuffleAll(List<Track> tracks) async {
    final playable = tracks.where(_playable).toList();
    if (playable.isEmpty) return;
    await _load(PlayQueue.shuffled(playable, random: _random));
  }

  Future<void> toggle() async {
    if (state.current == null) return;
    final handler = _handler;
    if (handler == null) return;
    state.playing ? await handler.pause() : await handler.play();
  }

  Future<void> next() async => _handler?.skipToNext();
  Future<void> previous() async => _handler?.skipToPrevious();
  Future<void> seek(Duration position) async => _handler?.seek(position);

  /// Jumps to the song at [i] in the queue.
  Future<void> jumpTo(int i) async {
    if (i < 0 || i >= state.queue.order.length) return;
    state = state.copyWith(queue: state.queue.withIndex(i));
    _showCurrent();
    await _player?.seek(Duration.zero, index: i);
    await _handler?.play();
  }

  Future<void> toggleShuffle() async {
    final before = state.queue;
    if (before.isEmpty) return;
    final after = before.withShuffle(!before.shuffle, random: _random);
    state = state.copyWith(queue: after);
    final player = _player;
    if (player != null) {
      _editing = true;
      try {
        // Swap everything around the playing song, so it plays on uninterrupted.
        final count = before.order.length;
        if (before.index + 1 < count) await player.removeAudioSourceRange(before.index + 1, count);
        if (before.index > 0) await player.removeAudioSourceRange(0, before.index);
        if (after.index > 0) {
          await player.insertAudioSources(0, [for (final t in after.order.take(after.index)) _source(t)]);
        }
        final tail = after.order.skip(after.index + 1);
        if (tail.isNotEmpty) await player.addAudioSources([for (final t in tail) _source(t)]);
      } finally {
        _editing = false;
      }
    }
    _persist();
  }

  Future<void> cycleRepeat() async {
    final next = Repeat.values[(state.repeat.index + 1) % Repeat.values.length];
    state = state.copyWith(repeat: next);
    await _player?.setLoopMode(_loopMode(next));
    _persist();
  }

  /// Plays [track] right after the current song (or starts it, if nothing plays).
  Future<void> playNext(Track track) async {
    if (!_playable(track)) return;
    if (state.queue.isEmpty) return playQueue([track], 0);
    state = state.copyWith(queue: state.queue.playNext(track));
    await _player?.insertAudioSource(state.queue.index + 1, _source(track));
    _persist();
  }

  /// Adds [track] to the end of the queue (or starts it, if nothing plays).
  Future<void> addToQueue(Track track) async {
    if (!_playable(track)) return;
    if (state.queue.isEmpty) return playQueue([track], 0);
    state = state.copyWith(queue: state.queue.append(track));
    await _player?.addAudioSource(_source(track));
    _persist();
  }

  /// Takes the song at [i] out of the queue (not the one playing).
  Future<void> removeFromQueue(int i) async {
    if (i == state.queue.index || i < 0 || i >= state.queue.order.length) return;
    state = state.copyWith(queue: state.queue.removeAt(i));
    await _player?.removeAudioSourceAt(i);
    _persist();
  }

  Future<void> moveInQueue(int from, int to) async {
    if (from == state.queue.index) return;
    final length = state.queue.order.length;
    if (from < 0 || from >= length || to < 0 || to >= length) return;
    state = state.copyWith(queue: state.queue.move(from, to));
    await _player?.moveAudioSource(from, to);
    _persist();
  }

  /// A song is about to be deleted: stop if it is playing, and drop it from the queue.
  Future<void> forget(Track track) async {
    if (state.current?.id == track.id) {
      await _handler?.stop();
      state = PlayerState.empty.copyWith(repeat: state.repeat);
      _showCurrent();
      ref.read(playbackStoreProvider).clear();
      return;
    }
    final before = state.queue;
    final after = before.without(track.id);
    if (identical(before, after)) return;
    // Same removals in the player, from the end so positions stay valid.
    final player = _player;
    _editing = true;
    try {
      for (var i = before.order.length - 1; i >= 0; i--) {
        if (before.order[i].id == track.id && player != null) await player.removeAudioSourceAt(i);
      }
    } finally {
      _editing = false;
    }
    state = state.copyWith(queue: after);
    _persist();
  }

  PlaybackSnapshot? _snapshot() {
    final q = state.queue;
    if (q.isEmpty) return null;
    return PlaybackSnapshot(
      order: [for (final t in q.order) t.id],
      original: [for (final t in q.original) t.id],
      index: q.index,
      positionMs: _player?.position.inMilliseconds ?? 0,
      shuffle: q.shuffle,
      repeat: state.repeat.name,
    );
  }

  void _persist() {
    final s = _snapshot();
    if (s != null) ref.read(playbackStoreProvider).save(s);
  }

  /// Brings back the queue and position saved last time, paused.
  Future<void> restore() async {
    final snap = ref.read(playbackStoreProvider).load();
    if (snap == null || snap.order.isEmpty) return;
    final found = {
      for (final t in await ref.read(databaseProvider).tracksByIds({...snap.order, ...snap.original})) t.id: t,
    };
    final order = [for (final id in snap.order) ?found[id]];
    if (order.isEmpty) return;
    final original = snap.shuffle ? [for (final id in snap.original) ?found[id]] : order;
    // Songs deleted meanwhile: the index counts only those still there.
    final survivors = snap.order.take(snap.index).where(found.containsKey).length;
    final currentGone = snap.index >= snap.order.length || !found.containsKey(snap.order[snap.index]);
    final repeat = Repeat.values.where((m) => m.name == snap.repeat).firstOrNull ?? Repeat.off;
    state = state.copyWith(repeat: repeat);
    await _load(
      PlayQueue(order: order, original: original, index: survivors.clamp(0, order.length - 1), shuffle: snap.shuffle),
      position: currentGone ? Duration.zero : Duration(milliseconds: snap.positionMs),
      play: false,
    );
  }
}

final playerProvider = NotifierProvider<PlayerController, PlayerState>(PlayerController.new);
