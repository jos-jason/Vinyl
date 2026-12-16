import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database.dart';
import '../../domain/library.dart';
import '../../playback/player_controller.dart';
import '../../providers.dart';
import '../../settings/settings.dart';
import '../art_color.dart';
import '../ceramic.dart';
import '../common.dart';
import '../theme.dart';
import 'turntable.dart';
import 'up_next_screen.dart';

/// The record, what is playing, and the controls under it.
class NowPlayingScreen extends ConsumerStatefulWidget {
  const NowPlayingScreen({super.key});

  @override
  ConsumerState<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends ConsumerState<NowPlayingScreen> {
  /// While a scrubber or the tonearm is being dragged: where it points (0 to 1).
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final c = context.palette;
    final track = ref.watch(playerProvider.select((s) => s.current));
    // The queue holds a snapshot of the song, so ask the library whether it is a favorite now.
    final favorite = track != null && ref.watch(favoritesProvider.select((l) => l.any((t) => t.id == track.id)));
    final playing = ref.watch(playerProvider.select((s) => s.playing));
    final shuffle = ref.watch(playerProvider.select((s) => s.shuffle));
    final repeat = ref.watch(playerProvider.select((s) => s.repeat));
    final controller = ref.read(playerProvider.notifier);
    if (track == null) {
      // Nothing playing any more (the song was deleted): close.
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? Navigator.of(context).maybePop() : null);
      return const Scaffold();
    }
    final store = ref.watch(fileStoreProvider);
    final cover = track.art == null ? null : ResizeImage(FileImage(File(store.file(track.art!).path)), width: 600);

    final tint = ref.watch(artTintProvider) ? ref.watch(artColorProvider(track.art)).value : null;
    final background = tint == null ? c.page : Color.lerp(c.page, tint, c.rich ? 0.16 : 0.28)!;

    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: background),
      duration: const Duration(milliseconds: 500),
      builder: (context, color, child) =>
          Scaffold(backgroundColor: color, appBar: _bar(context, c, color), body: child),
      child: _body(context, c, track, favorite, playing, shuffle, repeat, controller, cover),
    );
  }

  PreferredSizeWidget _bar(BuildContext context, VinylPalette c, Color? color) => AppBar(
    backgroundColor: color,
    leading: IconButton(
      icon: const Icon(Icons.keyboard_arrow_down, size: 32),
      onPressed: () => Navigator.of(context).maybePop(),
    ),
    centerTitle: true,
    title: Text(
      'Now Playing',
      style: TextStyle(fontSize: 13, color: c.secondary, fontWeight: FontWeight.w500),
    ),
  );

  Widget _body(
    BuildContext context,
    VinylPalette c,
    Track track,
    bool favorite,
    bool playing,
    bool shuffle,
    Repeat repeat,
    PlayerController controller,
    ImageProvider? cover,
  ) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: StreamBuilder<Duration>(
          stream: controller.positionStream,
          builder: (context, snapshot) {
            final length = controller.duration ?? Duration.zero;
            final position = snapshot.data ?? Duration.zero;
            final live = length.inMilliseconds == 0
                ? 0.0
                : (position.inMilliseconds / length.inMilliseconds).clamp(0.0, 1.0);
            final progress = _dragging ?? live;
            final shown = length * progress;

            void seekTo(double p) {
              setState(() => _dragging = null);
              controller.seek(length * p);
            }

            return Column(
              children: [
                Expanded(
                  child: Center(
                    child: Turntable(
                      isPlaying: playing,
                      progress: progress,
                      title: track.title,
                      artist: track.artistName,
                      cover: cover,
                      onSeekPreview: (p) => setState(() => _dragging = p),
                      onSeek: seekTo,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(height: 16),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          track.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          track.artistName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 17, color: c.secondary),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 4,
                          activeTrackColor: c.accent,
                          inactiveTrackColor: c.fill,
                          thumbColor: c.accent,
                          overlayShape: SliderComponentShape.noOverlay,
                          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                        ),
                        child: Slider(
                          value: progress,
                          onChanged: length == Duration.zero ? null : (v) => setState(() => _dragging = v),
                          onChangeEnd: seekTo,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(formatDuration(shown), style: TextStyle(fontSize: 12, color: c.secondary)),
                            Text(
                              length == Duration.zero ? '' : '-${formatDuration(length - shown)}',
                              style: TextStyle(fontSize: 12, color: c.secondary),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          if (c.rich) ...[
                            CeramicButton(art: 'previous', label: 'Previous', size: 64, onPressed: controller.previous),
                            CeramicButton(
                              art: playing ? 'pause' : 'play',
                              label: playing ? 'Pause' : 'Play',
                              size: 92,
                              onPressed: controller.toggle,
                            ),
                            CeramicButton(art: 'next', label: 'Next', size: 64, onPressed: controller.next),
                          ] else ...[
                            IconButton(
                              iconSize: 44,
                              color: c.label,
                              icon: const Icon(Icons.skip_previous_rounded),
                              onPressed: controller.previous,
                            ),
                            IconButton.filled(
                              iconSize: 44,
                              style: IconButton.styleFrom(
                                backgroundColor: c.accent,
                                foregroundColor: c.onAccent,
                                padding: const EdgeInsets.all(14),
                              ),
                              icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
                              onPressed: controller.toggle,
                            ),
                            IconButton(
                              iconSize: 44,
                              color: c.label,
                              icon: const Icon(Icons.skip_next_rounded),
                              onPressed: controller.next,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          IconButton(
                            tooltip: 'Shuffle',
                            icon: Icon(Icons.shuffle_rounded, color: shuffle ? c.accent : c.secondary),
                            onPressed: controller.toggleShuffle,
                          ),
                          IconButton(
                            tooltip: 'Favorite',
                            icon: Icon(
                              favorite ? Icons.favorite : Icons.favorite_border,
                              color: favorite ? c.accent : c.secondary,
                            ),
                            onPressed: () => ref.read(databaseProvider).setFavorite(track.id, !favorite),
                          ),
                          IconButton(
                            tooltip: 'Up Next',
                            icon: Icon(Icons.queue_music_rounded, color: c.secondary),
                            onPressed: () =>
                                Navigator.of(context)
                                    .push(MaterialPageRoute<void>(builder: (_) => const UpNextScreen())),
                          ),
                          IconButton(
                            tooltip: 'Repeat',
                            icon: Icon(
                              repeat == Repeat.one ? Icons.repeat_one_rounded : Icons.repeat_rounded,
                              color: repeat == Repeat.off ? c.secondary : c.accent,
                            ),
                            onPressed: controller.cycleRepeat,
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
