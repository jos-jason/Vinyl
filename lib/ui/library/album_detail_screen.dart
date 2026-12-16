import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../navidrome/downloader.dart';
import '../../playback/player_controller.dart';
import '../../providers.dart';
import '../common.dart';
import '../theme.dart';
import 'track_tile.dart';

class AlbumDetailScreen extends ConsumerWidget {
  const AlbumDetailScreen({super.key, required this.albumKey});
  final String albumKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.palette;
    final album = ref.watch(albumsProvider).where((a) => a.key == albumKey).firstOrNull;
    if (album == null) return const SubPage(title: '', child: EmptyNote('This album is no longer in the library.'));
    final n = album.tracks.length;
    final toDownload = album.tracks.where((t) => t.file == null && t.remoteId != null).toList();
    final downloading = ref.watch(downloadProvider.select((d) => toDownload.any((t) => d.progress.containsKey(t.id))));
    return SubPage(
      title: '',
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Cover(art: album.art, size: 240, radius: 10),
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              children: [
                Text(
                  album.title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(album.artist, style: TextStyle(fontSize: 18, color: c.accent)),
                const SizedBox(height: 2),
                Text(
                  [
                    if (album.year != null) '${album.year}',
                    '$n ${n == 1 ? 'song' : 'songs'}',
                    '${album.duration.inMinutes} min',
                  ].join(' · '),
                  style: TextStyle(color: c.secondary, fontSize: 13),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: c.accent,
                  foregroundColor: c.onAccent,
                  padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
                ),
                onPressed: () => ref.read(playerProvider.notifier).playQueue(album.tracks, 0),
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Play'),
              ),
              const SizedBox(width: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: c.fill,
                  foregroundColor: c.label,
                  padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
                ),
                onPressed: () => ref.read(playerProvider.notifier).shuffleAll(album.tracks),
                icon: const Icon(Icons.shuffle_rounded),
                label: const Text('Shuffle'),
              ),
            ],
          ),
          if (toDownload.isNotEmpty)
            Center(
              child: TextButton.icon(
                onPressed: downloading ? null : () => ref.read(downloadProvider.notifier).download(toDownload),
                icon: Icon(downloading ? Icons.downloading_rounded : Icons.download_rounded, color: c.accent),
                label: Text(
                  downloading
                      ? 'Downloading…'
                      : 'Download ${toDownload.length == n ? 'album' : '${toDownload.length} ${toDownload.length == 1 ? 'song' : 'songs'}'}',
                  style: TextStyle(color: c.accent),
                ),
              ),
            ),
          const SizedBox(height: 8),
          for (var i = 0; i < n; i++)
            TrackTile(
              track: album.tracks[i],
              queue: album.tracks,
              showCover: false,
              number: album.tracks[i].trackNumber ?? i + 1,
            ),
        ],
      ),
    );
  }
}
