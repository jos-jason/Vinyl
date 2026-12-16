import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../playback/player_controller.dart';
import '../../providers.dart';
import '../../domain/library.dart';
import '../common.dart';
import '../theme.dart';
import 'playlist_actions.dart';

class PlaylistsScreen extends ConsumerWidget {
  const PlaylistsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.palette;
    final lists = ref.watch(playlistContentsProvider);
    return SubPage(
      title: 'Playlists',
      actions: [
        IconButton(
          tooltip: 'New playlist',
          icon: Icon(Icons.add, color: c.accent),
          onPressed: () async {
            final name = await askName(context, title: 'New playlist', action: 'Create');
            if (name != null) await ref.read(databaseProvider).createPlaylist(name);
          },
        ),
      ],
      child: lists.isEmpty
          ? const EmptyNote('No playlists yet.\nTap + to make one, or choose "Add to playlist" on any song.')
          : ListView.builder(
              itemCount: lists.length,
              itemExtent: 72,
              itemBuilder: (_, i) {
                final p = lists[i];
                final art = p.tracks.map((t) => t.art).nonNulls.firstOrNull;
                final n = p.places.length;
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  leading: Cover(art: art, size: 52),
                  title: Text(
                    p.playlist.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 17),
                  ),
                  subtitle: Text('$n ${n == 1 ? 'song' : 'songs'}', style: TextStyle(color: c.secondary)),
                  trailing: Icon(Icons.chevron_right, color: c.tertiary),
                  onTap: () => Navigator.of(context)
                      .push(MaterialPageRoute<void>(builder: (_) => PlaylistDetailScreen(playlistId: p.playlist.id))),
                );
              },
            ),
    );
  }
}

class PlaylistDetailScreen extends ConsumerWidget {
  const PlaylistDetailScreen({super.key, required this.playlistId});
  final String playlistId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.palette;
    final db = ref.read(databaseProvider);
    final player = ref.read(playerProvider.notifier);
    final list = ref.watch(playlistContentsProvider).where((p) => p.playlist.id == playlistId).firstOrNull;
    if (list == null) return const SubPage(title: '', child: EmptyNote('This playlist is gone.'));
    final places = list.places;
    final tracks = list.tracks;

    return SubPage(
      title: list.playlist.name,
      actions: [
        PopupMenuButton<String>(
          onSelected: (v) async {
            if (v == 'rename') {
              final name = await askName(context, title: 'Rename playlist', initial: list.playlist.name);
              if (name != null) await db.renamePlaylist(playlistId, name);
            } else if (v == 'delete') {
              final ok = await showDialog<bool>(
                context: context,
                builder: (_) => AlertDialog(
                  title: const Text('Delete this playlist?'),
                  content: Text('"${list.playlist.name}" will be removed. The songs stay in your library.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
                    TextButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: Text('Delete', style: TextStyle(color: c.red)),
                    ),
                  ],
                ),
              );
              if (ok == true) {
                await db.deletePlaylist(playlistId);
                if (context.mounted) Navigator.of(context).pop();
              }
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'rename', child: Text('Rename')),
            PopupMenuItem(value: 'delete', child: Text('Delete playlist')),
          ],
        ),
      ],
      child: places.isEmpty
          ? const EmptyNote('This playlist is empty.\nPress and hold a song and choose "Add to playlist".')
          : ReorderableListView.builder(
              itemCount: places.length,
              header: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: Row(
                  children: [
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: c.accent, foregroundColor: c.onAccent),
                      onPressed: () => player.playQueue(tracks, 0),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Play'),
                    ),
                    const SizedBox(width: 12),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: c.fill, foregroundColor: c.label),
                      onPressed: () => player.shuffleAll(tracks),
                      icon: const Icon(Icons.shuffle_rounded),
                      label: const Text('Shuffle'),
                    ),
                    const Spacer(),
                    Text('${places.length} · ${list.duration.inMinutes} min', style: TextStyle(color: c.secondary)),
                  ],
                ),
              ),
              onReorderItem: (from, to) => db.moveEntry(playlistId, from, to),
              itemBuilder: (context, i) {
                final t = places[i].track;
                return Dismissible(
                  key: ValueKey(places[i].entry.id),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    color: c.red,
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 24),
                    child: const Icon(Icons.close, color: Colors.white),
                  ),
                  onDismissed: (_) => db.removeEntry(places[i].entry.id),
                  child: ListTile(
                    contentPadding: const EdgeInsets.only(left: 20, right: 8),
                    leading: Cover(art: t.art, size: 48),
                    title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                      t.artistName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.secondary),
                    ),
                    trailing: ReorderableDragStartListener(
                      index: i,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Icon(Icons.drag_handle, color: c.tertiary),
                      ),
                    ),
                    onTap: () => player.playQueue(tracks, i),
                  ),
                );
              },
            ),
    );
  }
}
