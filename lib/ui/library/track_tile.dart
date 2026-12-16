import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database.dart';
import '../../domain/library.dart';
import '../../navidrome/downloader.dart';
import '../../playback/player_controller.dart';
import '../../providers.dart';
import '../common.dart';
import '../theme.dart';
import 'playlist_actions.dart';

/// A song row. Tapping plays [queue] from this song.
class TrackTile extends ConsumerWidget {
  const TrackTile({super.key, required this.track, required this.queue, this.showCover = true, this.number});

  final Track track;
  final List<Track> queue;
  final bool showCover;

  /// Shown instead of the cover (inside an album).
  final int? number;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.palette;
    final isCurrent = ref.watch(playerProvider.select((s) => s.current?.id == track.id));
    final length = track.duration;
    final progress = ref.watch(downloadProvider.select((d) => d.progress[track.id]));
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      leading: showCover
          ? Cover(art: track.art, size: 48)
          : SizedBox(
              width: 28,
              child: Center(
                child: Text('${number ?? track.trackNumber ?? ''}', style: TextStyle(color: c.secondary, fontSize: 16)),
              ),
            ),
      title: Text(
        track.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 16,
          color: isCurrent ? c.accent : c.label,
          fontWeight: isCurrent ? FontWeight.w600 : null,
        ),
      ),
      subtitle: Text(
        showCover ? '${track.artistName} · ${track.albumName}' : track.artistName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: c.secondary),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (progress != null)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  value: progress > 0 ? progress : null,
                  color: c.accent,
                ),
              ),
            )
          else if (track.file == null)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Icon(Icons.cloud_outlined, size: 16, color: c.tertiary),
            ),
          if (length != null) Text(formatDuration(length), style: TextStyle(color: c.secondary, fontSize: 13)),
        ],
      ),
      onTap: () => ref.read(playerProvider.notifier).playQueue(queue, queue.indexOf(track)),
      onLongPress: () => _menu(context, ref),
    );
  }

  Future<void> _menu(BuildContext context, WidgetRef ref) async {
    final action = await showModalBottomSheet<_Action>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(track.title, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(track.artistName),
            ),
            ListTile(
              leading: const Icon(Icons.playlist_play_rounded),
              title: const Text('Play next'),
              onTap: () => Navigator.pop(context, _Action.playNext),
            ),
            ListTile(
              leading: const Icon(Icons.playlist_add_rounded),
              title: const Text('Add to queue'),
              onTap: () => Navigator.pop(context, _Action.addToQueue),
            ),
            ListTile(
              leading: const Icon(Icons.playlist_add_check_rounded),
              title: const Text('Add to playlist…'),
              onTap: () => Navigator.pop(context, _Action.playlist),
            ),
            ListTile(
              leading: Icon(track.favorite ? Icons.favorite : Icons.favorite_border),
              title: Text(track.favorite ? 'Remove from favorites' : 'Favorite'),
              onTap: () => Navigator.pop(context, _Action.favorite),
            ),
            if (track.file == null && track.remoteId != null)
              ListTile(
                leading: const Icon(Icons.download_rounded),
                title: const Text('Download'),
                onTap: () => Navigator.pop(context, _Action.download),
              ),
            if (track.file != null)
              ListTile(
                leading: Icon(Icons.delete_outline, color: context.palette.red),
                title: Text(
                  track.remoteId == null ? 'Delete from library' : 'Remove download',
                  style: TextStyle(color: context.palette.red),
                ),
                onTap: () => Navigator.pop(context, _Action.delete),
              ),
          ],
        ),
      ),
    );
    if (action == null || !context.mounted) return;
    final player = ref.read(playerProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    switch (action) {
      case _Action.playNext:
        await player.playNext(track);
        messenger.showSnackBar(const SnackBar(content: Text('Playing next'), duration: Duration(seconds: 2)));
      case _Action.addToQueue:
        await player.addToQueue(track);
        messenger.showSnackBar(const SnackBar(content: Text('Added to the queue'), duration: Duration(seconds: 2)));
      case _Action.playlist:
        await addToPlaylist(context, ref, [track]);
      case _Action.favorite:
        await ref.read(databaseProvider).setFavorite(track.id, !track.favorite);
      case _Action.download:
        ref.read(downloadProvider.notifier).download([track]);
        messenger.showSnackBar(const SnackBar(content: Text('Downloading'), duration: Duration(seconds: 2)));
      case _Action.delete:
        final ok = await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('Delete this song?'),
            content: Text(
              '"${track.title}" will be removed from Vinyl, including its copy of the file. The original you imported is not touched.',
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text('Delete', style: TextStyle(color: context.palette.red)),
              ),
            ],
          ),
        );
        if (ok != true) return;
        await player.forget(track);
        await ref.read(importerProvider).remove(track);
    }
  }
}

enum _Action { playNext, addToQueue, playlist, favorite, download, delete }
