import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../playback/player_controller.dart';
import '../../providers.dart';
import '../theme.dart';
import '../common.dart';
import 'track_tile.dart';

class SongsScreen extends ConsumerWidget {
  const SongsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final songs = ref.watch(songsProvider);
    return SubPage(
      title: 'Songs',
      actions: [
        if (songs.isNotEmpty)
          IconButton(
            tooltip: 'Shuffle',
            icon: Icon(Icons.shuffle_rounded, color: context.palette.accent),
            onPressed: () => ref.read(playerProvider.notifier).shuffleAll(songs),
          ),
      ],
      child: songs.isEmpty
          ? const EmptyNote('No songs yet. Add music from the Library page.')
          : ListView.builder(
              itemCount: songs.length,
              itemExtent: 64,
              itemBuilder: (_, i) => TrackTile(track: songs[i], queue: songs),
            ),
    );
  }
}
