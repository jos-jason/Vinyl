import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/library.dart';
import '../../playback/player_controller.dart';
import '../common.dart';
import '../theme.dart';

/// The queue: what is playing, and what comes after, in order. Drag to
/// reorder, swipe to remove, tap to jump.
class UpNextScreen extends ConsumerWidget {
  const UpNextScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.palette;
    final state = ref.watch(playerProvider);
    final player = ref.read(playerProvider.notifier);
    final queue = state.queue;
    final current = queue.current;
    final first = queue.index + 1;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Up Next', style: TextStyle(fontWeight: FontWeight.w600)),
        actions: [
          IconButton(
            tooltip: 'Shuffle',
            icon: Icon(Icons.shuffle_rounded, color: state.shuffle ? c.accent : c.secondary),
            onPressed: player.toggleShuffle,
          ),
          IconButton(
            tooltip: 'Repeat',
            icon: Icon(
              state.repeat == Repeat.one ? Icons.repeat_one_rounded : Icons.repeat_rounded,
              color: state.repeat == Repeat.off ? c.secondary : c.accent,
            ),
            onPressed: player.cycleRepeat,
          ),
        ],
      ),
      body: current == null
          ? const EmptyNote('Nothing is playing.')
          : Column(
              children: [
                _Header('Now Playing', c),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  leading: Cover(art: current.art, size: 48),
                  title: Text(
                    current.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.accent, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    current.artistName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.secondary),
                  ),
                ),
                _Header(state.shuffle ? 'Playing Next · shuffled' : 'Playing Next', c),
                Expanded(
                  child: queue.upNext.isEmpty
                      ? const EmptyNote(
                          'Nothing after this.\nLong-press a song to play it next or add it to the queue.',
                        )
                      : ReorderableListView.builder(
                          itemCount: queue.upNext.length,
                          onReorderItem: (from, to) => player.moveInQueue(first + from, first + to),
                          itemBuilder: (context, i) {
                            final t = queue.upNext[i];
                            return Dismissible(
                              key: ValueKey('$i-${t.id}'),
                              direction: DismissDirection.endToStart,
                              background: Container(
                                color: c.red,
                                alignment: Alignment.centerRight,
                                padding: const EdgeInsets.only(right: 24),
                                child: const Icon(Icons.close, color: Colors.white),
                              ),
                              onDismissed: (_) => player.removeFromQueue(first + i),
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
                                onTap: () => player.jumpTo(first + i),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text, this.c);
  final String text;
  final VinylPalette c;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      child: Text(text, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
    ),
  );
}
