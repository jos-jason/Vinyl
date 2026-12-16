import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../playback/player_controller.dart';
import '../../providers.dart';
import '../common.dart';
import '../theme.dart';
import 'track_tile.dart';

/// Songs whose file is on this device: imported ones and downloaded ones.
class DownloadedScreen extends ConsumerWidget {
  const DownloadedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final songs = ref.watch(songsProvider).where((t) => t.file != null).toList();
    return SubPage(
      title: 'Downloaded',
      actions: [
        if (songs.isNotEmpty)
          IconButton(
            tooltip: 'Shuffle',
            icon: Icon(Icons.shuffle_rounded, color: context.palette.accent),
            onPressed: () => ref.read(playerProvider.notifier).shuffleAll(songs),
          ),
      ],
      child: songs.isEmpty
          ? const EmptyNote('Nothing on this device yet.\nPress and hold a song from your server to download it.')
          : ListView.builder(
              itemCount: songs.length,
              itemExtent: 64,
              itemBuilder: (_, i) => TrackTile(track: songs[i], queue: songs),
            ),
    );
  }
}
