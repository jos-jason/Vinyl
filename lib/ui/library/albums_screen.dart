import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers.dart';
import '../common.dart';
import 'album_grid.dart';

class AlbumsScreen extends ConsumerWidget {
  const AlbumsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final albums = ref.watch(albumsProvider);
    return SubPage(
      title: 'Albums',
      child: albums.isEmpty
          ? const EmptyNote('No albums yet. Add music from the Library page.')
          : AlbumGrid(albums: albums),
    );
  }
}
