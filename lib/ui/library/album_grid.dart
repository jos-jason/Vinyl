import 'package:flutter/material.dart';

import '../../domain/library.dart';
import '../common.dart';
import '../theme.dart';
import 'album_detail_screen.dart';

/// Albums as covers with titles, two to a row.
class AlbumGrid extends StatelessWidget {
  const AlbumGrid({super.key, required this.albums, this.shrinkWrap = false});
  final List<Album> albums;

  /// Inside another scroll view.
  final bool shrinkWrap;

  @override
  Widget build(BuildContext context) {
    final c = context.palette;
    return GridView.builder(
      shrinkWrap: shrinkWrap,
      physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 20,
        crossAxisSpacing: 16,
        childAspectRatio: 0.78,
      ),
      itemCount: albums.length,
      itemBuilder: (context, i) {
        final a = albums[i];
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () =>
              Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AlbumDetailScreen(albumKey: a.key))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Cover(art: a.art, radius: 8),
              const SizedBox(height: 8),
              Text(
                a.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
              ),
              Text(
                a.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, color: c.secondary),
              ),
            ],
          ),
        );
      },
    );
  }
}
