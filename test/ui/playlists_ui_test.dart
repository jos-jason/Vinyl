import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:vinyl/data/database.dart';
import 'package:vinyl/providers.dart';
import 'package:vinyl/ui/library/favorites_screen.dart';
import 'package:vinyl/ui/library/playlists_screen.dart';
import 'package:vinyl/ui/theme.dart';

Track song(String id, {bool favorite = false}) => Track(
  id: id,
  title: 'Song $id',
  artist: '',
  albumArtist: '',
  album: '',
  genre: '',
  file: 'audio/$id.mp3',
  fingerprint: id,
  addedAt: DateTime(2026),
  favorite: favorite,
);

Playlist playlist(String id, String name) => Playlist(id: id, name: name, createdAt: DateTime(2026));

PlaylistContents contents(Playlist p, List<Track> tracks) => PlaylistContents(p, [
  for (var i = 0; i < tracks.length; i++)
    (entry: PlaylistEntry(id: i + 1, playlistId: p.id, trackId: tracks[i].id, position: i), track: tracks[i]),
]);

Future<void> show(WidgetTester tester, Widget screen, List<Override> overrides) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(theme: buildTheme(VinylStyle.blackWhite, Brightness.light), home: screen),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final a = song('a'), b = song('b'), c = song('c', favorite: true);

  testWidgets('lists playlists with their song counts and opens one', (tester) async {
    final road = playlist('p1', 'Road trip'), empty = playlist('p2', 'Empty one');
    final lists = [
      contents(road, [b, a]),
      contents(empty, []),
    ];
    await show(tester, const PlaylistsScreen(), [playlistContentsProvider.overrideWithValue(lists)]);
    expect(find.text('Road trip'), findsOneWidget);
    expect(find.text('2 songs'), findsOneWidget);
    expect(find.text('0 songs'), findsOneWidget);

    await tester.tap(find.text('Road trip'));
    await tester.pumpAndSettle();
    expect(find.text('Song c'), findsNothing);
    expect(tester.getTopLeft(find.text('Song b')).dy, lessThan(tester.getTopLeft(find.text('Song a')).dy));
  });

  testWidgets('an empty list of playlists says how to make one', (tester) async {
    await show(tester, const PlaylistsScreen(), [playlistContentsProvider.overrideWithValue(const [])]);
    expect(find.textContaining('No playlists yet'), findsOneWidget);
  });

  testWidgets('an empty playlist says how to fill it', (tester) async {
    final p = playlist('p1', 'Quiet');
    await show(tester, const PlaylistDetailScreen(playlistId: 'p1'), [
      playlistContentsProvider.overrideWithValue([contents(p, [])]),
    ]);
    expect(find.textContaining('This playlist is empty'), findsOneWidget);
  });

  testWidgets('favorites shows the hearted songs', (tester) async {
    await show(tester, const FavoritesScreen(), [
      favoritesProvider.overrideWithValue([c]),
    ]);
    expect(find.text('Song c'), findsOneWidget);
    expect(find.text('Song a'), findsNothing);
  });

  testWidgets('no favorites says how to add one', (tester) async {
    await show(tester, const FavoritesScreen(), [favoritesProvider.overrideWithValue(const [])]);
    expect(find.textContaining('No favorites yet'), findsOneWidget);
  });

  testWidgets('swiping a song out of a playlist removes just that place', (tester) async {
    late VinylDatabase db;
    late String id;
    await tester.runAsync(() async {
      db = VinylDatabase.forTesting(NativeDatabase.memory());
      id = await db.createPlaylist('P');
      await db.addToPlaylist(id, ['a', 'b']);
    });
    final p = playlist(id, 'P');
    final list = PlaylistContents(p, [
      for (final (i, e) in (await tester.runAsync(() => db.entriesOf(id)))!.indexed) (entry: e, track: [a, b][i]),
    ]);
    await show(tester, PlaylistDetailScreen(playlistId: id), [
      playlistContentsProvider.overrideWithValue([list]),
      databaseProvider.overrideWithValue(db),
    ]);
    await tester.drag(find.text('Song a'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    final left = await tester.runAsync(() async => [for (final e in await db.entriesOf(id)) e.trackId]);
    expect(left, ['b']);
  });
}
