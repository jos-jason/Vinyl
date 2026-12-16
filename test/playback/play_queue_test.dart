import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:vinyl/data/database.dart';
import 'package:vinyl/playback/play_queue.dart';

Track t(String id) => Track(
  id: id,
  title: id,
  artist: '',
  albumArtist: '',
  album: '',
  genre: '',
  file: 'audio/$id.mp3',
  fingerprint: id,
  addedAt: DateTime(2026),
  favorite: false,
);

List<String> ids(Iterable<Track> tracks) => [for (final x in tracks) x.id];

void main() {
  final abcde = [for (final c in 'abcde'.split('')) t(c)];

  test('starts in order at a song', () {
    final q = PlayQueue.start(abcde, 2);
    expect(q.current!.id, 'c');
    expect(ids(q.upNext), ['d', 'e']);
    expect(ids(q.history), ['a', 'b']);
    expect(q.shuffle, isFalse);
  });

  test('a shuffled start plays the chosen song first, then everything else once', () {
    final q = PlayQueue.start(abcde, 2, shuffle: true, random: Random(1));
    expect(q.current!.id, 'c');
    expect(q.index, 0);
    expect(ids(q.upNext).toSet(), {'a', 'b', 'd', 'e'});
    expect(q.upNext, hasLength(4));
    expect(ids(q.original), ['a', 'b', 'c', 'd', 'e']);
  });

  test('shuffling all starts somewhere in the list', () {
    final q = PlayQueue.shuffled(abcde, random: Random(3));
    expect(q.order, hasLength(5));
    expect(q.shuffle, isTrue);
  });

  test('turning shuffle off puts the songs back around the current one', () {
    var q = PlayQueue.start(abcde, 1, shuffle: true, random: Random(2)); // b first
    q = q.withIndex(2); // some later song is now playing
    final now = q.current!.id;
    q = q.withShuffle(false);
    expect(ids(q.order), ['a', 'b', 'c', 'd', 'e']);
    expect(q.current!.id, now);
    expect(q.shuffle, isFalse);
  });

  test('turning shuffle on keeps the current song and reshuffles the rest', () {
    var q = PlayQueue.start(abcde, 3);
    q = q.withShuffle(true, random: Random(5));
    expect(q.current!.id, 'd');
    expect(q.index, 0);
    expect(ids(q.order).toSet(), {'a', 'b', 'c', 'd', 'e'});
  });

  test('play next goes right after the current song', () {
    final q = PlayQueue.start(abcde, 1).playNext(t('x'));
    expect(ids(q.order), ['a', 'b', 'x', 'c', 'd', 'e']);
    expect(q.current!.id, 'b');
    expect(ids(q.original), ids(q.order));
  });

  test('play next while shuffled is also remembered for when shuffle is turned off', () {
    var q = PlayQueue.start(abcde, 0, shuffle: true, random: Random(4)).playNext(t('x'));
    expect(ids(q.order).take(2), ['a', 'x']);
    q = q.withShuffle(false);
    expect(ids(q.order), ['a', 'x', 'b', 'c', 'd', 'e']);
  });

  test('add goes to the end', () {
    final q = PlayQueue.start(abcde, 0).append(t('x'));
    expect(ids(q.order).last, 'x');
    expect(ids(q.original).last, 'x');
  });

  test('removing before the current song keeps the same song current', () {
    final q = PlayQueue.start(abcde, 3).removeAt(1);
    expect(ids(q.order), ['a', 'c', 'd', 'e']);
    expect(q.current!.id, 'd');
  });

  test('removing after the current song leaves the index alone', () {
    final q = PlayQueue.start(abcde, 1).removeAt(3);
    expect(ids(q.order), ['a', 'b', 'c', 'e']);
    expect(q.current!.id, 'b');
  });

  test('removing while shuffled also removes it from the original order', () {
    var q = PlayQueue.start(abcde, 0, shuffle: true, random: Random(1));
    final gone = q.order[2];
    q = q.removeAt(2);
    expect(ids(q.original), isNot(contains(gone.id)));
    expect(q.original, hasLength(4));
  });

  group('move keeps the current song current', () {
    for (final (from, to) in [(0, 4), (4, 0), (1, 3), (3, 1), (2, 4), (3, 3), (0, 1), (4, 3)]) {
      test('$from to $to, playing c', () {
        final q = PlayQueue.start(abcde, 2);
        final moved = q.move(from, to);
        expect(moved.current!.id, 'c', reason: 'order ${ids(moved.order)}');
        expect(moved.order.toSet(), q.order.toSet());
        expect(moved.order[to].id, q.order[from].id);
      });
    }

    test('moving the current song moves the index with it', () {
      final q = PlayQueue.start(abcde, 2).move(2, 4);
      expect(ids(q.order), ['a', 'b', 'd', 'e', 'c']);
      expect(q.index, 4);
    });
  });

  test('forgetting a deleted song removes every copy and keeps the current one', () {
    var q = PlayQueue.start([t('a'), t('b'), t('a'), t('c')], 3);
    q = q.without('a');
    expect(ids(q.order), ['b', 'c']);
    expect(q.current!.id, 'c');
  });

  test('an empty queue is safe', () {
    expect(PlayQueue.empty.current, isNull);
    expect(PlayQueue.empty.upNext, isEmpty);
    expect(PlayQueue.empty.withShuffle(true).isEmpty, isTrue);
  });
}
