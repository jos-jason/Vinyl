import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers.dart';
import '../ceramic.dart';
import '../common.dart';
import '../theme.dart';
import 'album_grid.dart';
import 'albums_screen.dart';
import 'artists_screen.dart';
import 'import_flow.dart';
import 'library_icons.dart';
import '../../navidrome/downloader.dart';
import 'downloaded_screen.dart';
import 'favorites_screen.dart';
import 'playlists_screen.dart';
import 'songs_screen.dart';

/// Modeled on the iOS Music app's Library: a short list of ways in, then
/// what was added recently.
class LibraryScreen extends ConsumerWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.palette;
    final albums = ref.watch(albumsProvider);
    final importing = ref.watch(importProvider);
    ref.listen(downloadProvider.select((d) => d.message), (_, message) {
      if (message == null) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      ref.read(downloadProvider.notifier).dismiss();
    });
    final recent = [...albums]..sort((a, b) => b.addedAt.compareTo(a.addedAt));

    void open(Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

    final rows = <({String label, IconData icon, VoidCallback? onTap})>[
      (label: 'Playlists', icon: Icons.queue_music, onTap: () => open(const PlaylistsScreen())),
      (label: 'Favorites', icon: Icons.favorite_border, onTap: () => open(const FavoritesScreen())),
      (label: 'Artists', icon: Icons.mic_none, onTap: () => open(const ArtistsScreen())),
      (label: 'Albums', icon: Icons.album_outlined, onTap: () => open(const AlbumsScreen())),
      (label: 'Songs', icon: Icons.music_note_outlined, onTap: () => open(const SongsScreen())),
      (label: 'Downloaded', icon: Icons.download_done, onTap: () => open(const DownloadedScreen())),
    ];

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.only(top: 12, bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                const Expanded(child: LargeTitle('Library')),
                IconButton(
                  tooltip: 'Add music',
                  icon: Icon(Icons.add_circle_outline, color: c.accent, size: 28),
                  onPressed: importing.progress == null ? () => showAddMusicSheet(context, ref) : null,
                ),
              ],
            ),
          ),
          if (importing.progress != null) _ImportBanner(progress: importing.progress!),
          if (importing.message != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(importing.message!, style: TextStyle(color: c.secondary)),
                  ),
                  IconButton(
                    icon: Icon(Icons.close, size: 18, color: c.secondary),
                    onPressed: ref.read(importProvider.notifier).dismiss,
                  ),
                ],
              ),
            ),
          const SizedBox(height: 4),
          if (c.rich)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Ceramic(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    children: [
                      for (var i = 0; i < rows.length; i++) ...[
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                          leading: LibraryIcon(rows[i].icon, seed: i),
                          title: Text(rows[i].label, style: const TextStyle(fontSize: 18)),
                          trailing: Icon(Icons.chevron_right, color: c.tertiary),
                          onTap: rows[i].onTap,
                        ),
                        if (i < rows.length - 1) Divider(height: 1, indent: 76, color: c.separator),
                      ],
                    ],
                  ),
                ),
              ),
            )
          else
            for (final r in rows) ...[
              ListTile(
                enabled: r.onTap != null,
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                leading: Icon(r.icon, color: r.onTap == null ? c.tertiary : c.accent),
                title: Text(r.label, style: TextStyle(fontSize: 20, color: r.onTap == null ? c.tertiary : c.label)),
                trailing: r.onTap == null
                    ? Text('Soon', style: TextStyle(color: c.tertiary))
                    : Icon(Icons.chevron_right, color: c.tertiary),
                onTap: r.onTap,
              ),
              Divider(height: 1, indent: 20, color: c.separator),
            ],
          if (albums.isEmpty && importing.progress == null)
            const Padding(
              padding: EdgeInsets.only(top: 48),
              child: EmptyNote('Add music with the + button to fill your library.'),
            )
          else if (recent.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 24, 20, 4),
              child: Text('Recently Added', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            ),
            AlbumGrid(albums: recent.take(6).toList(), shrinkWrap: true),
          ],
        ],
      ),
    );
  }
}

class _ImportBanner extends StatelessWidget {
  const _ImportBanner({required this.progress});
  final dynamic progress;

  @override
  Widget build(BuildContext context) {
    final c = context.palette;
    final total = progress.total as int;
    final done = progress.done as int;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(total == 0 ? 'Looking for music…' : 'Adding $done of $total', style: TextStyle(color: c.secondary)),
          const SizedBox(height: 6),
          LinearProgressIndicator(value: total == 0 ? null : done / total, color: c.accent, backgroundColor: c.fill),
        ],
      ),
    );
  }
}
