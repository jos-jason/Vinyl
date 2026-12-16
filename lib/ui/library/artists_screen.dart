import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/library.dart';
import '../../providers.dart';
import '../common.dart';
import '../theme.dart';
import 'album_detail_screen.dart';

class ArtistsScreen extends ConsumerWidget {
  const ArtistsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.palette;
    final artists = ref.watch(artistsProvider);
    return SubPage(
      title: 'Artists',
      child: artists.isEmpty
          ? const EmptyNote('No artists yet. Add music from the Library page.')
          : ListView.builder(
              itemCount: artists.length,
              itemBuilder: (context, i) {
                final a = artists[i];
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  leading: ClipOval(child: Cover(art: a.albums.first.art, size: 52, radius: 26)),
                  title: Text(a.name, style: const TextStyle(fontSize: 17)),
                  subtitle: Text(
                    '${a.albums.length} ${a.albums.length == 1 ? 'album' : 'albums'}',
                    style: TextStyle(color: c.secondary),
                  ),
                  trailing: Icon(Icons.chevron_right, color: c.tertiary),
                  onTap: () =>
                      Navigator.of(context)
                          .push(MaterialPageRoute<void>(builder: (_) => ArtistDetailScreen(name: a.name))),
                );
              },
            ),
    );
  }
}

class ArtistDetailScreen extends ConsumerWidget {
  const ArtistDetailScreen({super.key, required this.name});
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.palette;
    final Artist? artist = ref.watch(artistsProvider).where((a) => a.name == name).firstOrNull;
    return SubPage(
      title: name,
      child: artist == null
          ? const EmptyNote('This artist is no longer in the library.')
          : ListView(
              children: [
                for (final a in artist.albums)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                    leading: Cover(art: a.art, size: 64, radius: 8),
                    title: Text(a.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                      [
                        if (a.year != null) '${a.year}',
                        '${a.tracks.length} ${a.tracks.length == 1 ? 'song' : 'songs'}',
                      ].join(' · '),
                      style: TextStyle(color: c.secondary),
                    ),
                    onTap: () =>
                        Navigator.of(context)
                            .push(MaterialPageRoute<void>(builder: (_) => AlbumDetailScreen(albumKey: a.key))),
                  ),
              ],
            ),
    );
  }
}
