import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database.dart';
import '../../providers.dart';
import '../theme.dart';

/// Asks for a name; null if cancelled or left empty.
Future<String?> askName(BuildContext context, {required String title, String initial = '', String action = 'Save'}) {
  final controller = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(hintText: 'Playlist name'),
        onSubmitted: (v) => Navigator.pop(context, v.trim().isEmpty ? null : v.trim()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(
          onPressed: () => Navigator.pop(context, controller.text.trim().isEmpty ? null : controller.text.trim()),
          child: Text(action),
        ),
      ],
    ),
  );
}

/// Lets the user pick (or make) a playlist, then adds [tracks] to it.
Future<void> addToPlaylist(BuildContext context, WidgetRef ref, List<Track> tracks) async {
  final db = ref.read(databaseProvider);
  final messenger = ScaffoldMessenger.of(context);
  final playlists = ref.read(playlistsProvider).value ?? const <Playlist>[];
  final choice = await showModalBottomSheet<Object>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(sheet).size.height * 0.6),
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(
              title: Text('Add to playlist', style: TextStyle(fontWeight: FontWeight.w600)),
            ),
            ListTile(
              leading: const Icon(Icons.add),
              title: const Text('New playlist…'),
              onTap: () => Navigator.pop(sheet, 'new'),
            ),
            for (final p in playlists)
              ListTile(
                leading: Icon(Icons.queue_music, color: sheet.palette.secondary),
                title: Text(p.name),
                onTap: () => Navigator.pop(sheet, p),
              ),
          ],
        ),
      ),
    ),
  );
  if (choice == null || !context.mounted) return;
  late final String id, name;
  if (choice is Playlist) {
    id = choice.id;
    name = choice.name;
  } else {
    final typed = await askName(context, title: 'New playlist', action: 'Create');
    if (typed == null) return;
    id = await db.createPlaylist(typed);
    name = typed;
  }
  await db.addToPlaylist(id, [for (final t in tracks) t.id]);
  messenger.showSnackBar(
    SnackBar(
      content: Text(tracks.length == 1 ? 'Added to $name' : 'Added ${tracks.length} songs to $name'),
      duration: const Duration(seconds: 2),
    ),
  );
}
