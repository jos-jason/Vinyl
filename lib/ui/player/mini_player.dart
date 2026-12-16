import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../playback/player_controller.dart';
import '../../domain/library.dart';
import '../ceramic.dart';
import '../common.dart';
import '../theme.dart';
import 'now_playing_screen.dart';

/// The bar above the tab bar showing what is playing; tap to open Now Playing.
class MiniPlayer extends ConsumerWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.palette;
    final track = ref.watch(playerProvider.select((s) => s.current));
    final playing = ref.watch(playerProvider.select((s) => s.playing));
    if (track == null) return const SizedBox.shrink();
    final player = ref.read(playerProvider.notifier);
    final bar = InkWell(
      borderRadius: c.rich ? BorderRadius.circular(16) : null,
      onTap: () => Navigator.of(
        context,
        rootNavigator: true,
      ).push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => const NowPlayingScreen())),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        child: Row(
          children: [
            Cover(art: track.art, size: 44, radius: 6),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    track.artistName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.secondary, fontSize: 13),
                  ),
                ],
              ),
            ),
            if (c.rich) ...[
              CeramicButton(
                art: playing ? 'pause' : 'play',
                label: playing ? 'Pause' : 'Play',
                size: 46,
                onPressed: player.toggle,
              ),
              const SizedBox(width: 4),
              CeramicButton(art: 'next', label: 'Next', size: 46, onPressed: player.next),
              const SizedBox(width: 6),
            ] else ...[
              IconButton(
                icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 32),
                color: c.label,
                onPressed: player.toggle,
              ),
              IconButton(icon: const Icon(Icons.skip_next_rounded, size: 32), color: c.label, onPressed: player.next),
            ],
          ],
        ),
      ),
    );
    if (!c.rich) return bar;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
      child: Ceramic(radius: 16, child: bar),
    );
  }
}
