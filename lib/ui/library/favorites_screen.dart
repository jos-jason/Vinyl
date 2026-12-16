import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../playback/player_controller.dart';
import '../../providers.dart';
import '../common.dart';
import '../theme.dart';
import 'track_tile.dart';

/// The songs marked with the heart.
class FavoritesScreen extends ConsumerWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final songs = ref.watch(favoritesProvider);
    return SubPage(
      title: 'Favorites',
      actions: [
        if (songs.isNotEmpty)
          IconButton(
            tooltip: 'Shuffle',
            icon: Icon(Icons.shuffle_rounded, color: context.palette.accent),
            onPressed: () => ref.read(playerProvider.notifier).shuffleAll(songs),
          ),
      ],
      child: songs.isEmpty
          ? const EmptyNote('No favorites yet.\nTap the heart on the Now Playing screen, or press and hold a song.')
          : ListView.builder(
              itemCount: songs.length,
              itemExtent: 64,
              itemBuilder: (_, i) => TrackTile(track: songs[i], queue: songs),
            ),
    );
  }
}
