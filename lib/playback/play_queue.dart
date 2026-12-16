import 'dart:math';

import '../data/database.dart';

/// The songs lined up to play: pure data, no audio.
///
/// [order] is exactly what the player holds, in play order, so "Up Next" is
/// simply what follows [index]. With shuffle on, [original] keeps the order
/// the songs came in, so turning shuffle off puts them back.
class PlayQueue {
  const PlayQueue({this.order = const [], this.original = const [], this.index = 0, this.shuffle = false});

  static const empty = PlayQueue();

  final List<Track> order;
  final List<Track> original;

  /// The song playing, as a position in [order].
  final int index;
  final bool shuffle;

  /// [tracks] from [index]; with [shuffle], the chosen song first and the
  /// rest in random order.
  factory PlayQueue.start(List<Track> tracks, int index, {bool shuffle = false, Random? random}) {
    final plain = PlayQueue(order: tracks, original: tracks, index: index);
    return shuffle ? plain.withShuffle(true, random: random) : plain;
  }

  /// All of [tracks] shuffled, starting from a random one.
  factory PlayQueue.shuffled(List<Track> tracks, {Random? random}) =>
      PlayQueue.start(tracks, (random ?? Random()).nextInt(tracks.length), shuffle: true, random: random);

  bool get isEmpty => order.isEmpty;
  Track? get current => index >= 0 && index < order.length ? order[index] : null;
  List<Track> get upNext => index + 1 < order.length ? order.sublist(index + 1) : const [];
  List<Track> get history => index > 0 ? order.sublist(0, min(index, order.length)) : const [];

  PlayQueue _with({List<Track>? order, List<Track>? original, int? index, bool? shuffle}) {
    final o = order ?? this.order;
    final s = shuffle ?? this.shuffle;
    // Without shuffle the two are one list.
    return PlayQueue(order: o, original: s ? (original ?? this.original) : o, index: index ?? this.index, shuffle: s);
  }

  PlayQueue withIndex(int i) => _with(index: i);

  /// Turning shuffle on keeps the current song playing and shuffles
  /// everything else after it; turning it off restores the original order
  /// around the current song.
  PlayQueue withShuffle(bool on, {Random? random}) {
    if (on == shuffle || isEmpty) return on == shuffle ? this : _with(shuffle: on);
    final now = current!;
    if (on) {
      final rest = [...order]..removeAt(index);
      rest.shuffle(random);
      return PlayQueue(order: [now, ...rest], original: order, index: 0, shuffle: true);
    }
    final at = original.indexWhere((t) => t.id == now.id);
    return PlayQueue(order: original, original: original, index: at < 0 ? 0 : at, shuffle: false);
  }

  /// Plays [track] right after the current song.
  PlayQueue playNext(Track track) {
    final order = [...this.order]..insert(index + 1, track);
    if (!shuffle) return _with(order: order);
    final at = original.indexWhere((t) => t.id == current?.id);
    final orig = [...original]..insert(at < 0 ? original.length : at + 1, track);
    return _with(order: order, original: orig);
  }

  /// Adds [track] to the end.
  PlayQueue append(Track track) => _with(order: [...order, track], original: [...original, track]);

  /// Removes the song at [i] (not the current one).
  PlayQueue removeAt(int i) {
    assert(i != index);
    final order = [...this.order];
    final gone = order.removeAt(i);
    final orig = [...original];
    final at = orig.indexWhere((t) => t.id == gone.id);
    if (at >= 0) orig.removeAt(at);
    return _with(order: order, original: orig, index: i < index ? index - 1 : index);
  }

  /// Takes every copy of [id] out of the queue (the song was deleted). The
  /// current song, if it is that one, stays: stop playing it first.
  PlayQueue without(String id) {
    var q = this;
    for (var i = q.order.length - 1; i >= 0; i--) {
      if (q.order[i].id == id && i != q.index) q = q.removeAt(i);
    }
    return q;
  }

  /// Moves the song at [from] so it ends up at [to] (positions in [order]).
  PlayQueue move(int from, int to) {
    if (from == to) return this;
    final order = [...this.order];
    order.insert(to, order.removeAt(from));
    final int i;
    if (from == index) {
      i = to;
    } else if (from < index && to >= index) {
      i = index - 1;
    } else if (from > index && to <= index) {
      i = index + 1;
    } else {
      i = index;
    }
    return _with(order: order, index: i);
  }
}
