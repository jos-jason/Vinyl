import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/search.dart';
import '../../providers.dart';
import '../ceramic.dart';
import '../common.dart';
import '../library/album_detail_screen.dart';
import '../library/artists_screen.dart';
import '../library/track_tile.dart';
import '../theme.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.palette;
    final results = search(
      _query,
      songs: ref.watch(songsProvider),
      albums: ref.watch(albumsProvider),
      artists: ref.watch(artistsProvider),
    );
    final heading = TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: c.label);
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Text(
              'Search',
              style: Theme.of(context).textTheme.headlineLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
            child: _outlined(
              c,
              TextField(
                controller: _controller,
                textInputAction: TextInputAction.search,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'Songs, albums, artists',
                  prefixIcon: Icon(Icons.search, color: c.secondary),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear',
                          icon: Icon(Icons.close, color: c.secondary),
                          onPressed: () {
                            _controller.clear();
                            setState(() => _query = '');
                          },
                        ),
                  filled: true,
                  fillColor: c.fill,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                ),
              ),
            ),
          ),
          Expanded(
            child: _query.trim().isEmpty
                ? const EmptyNote('Find anything in your library.')
                : results.isEmpty
                ? EmptyNote('No results for “${_query.trim()}”.')
                : ListView(
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    children: [
                      if (results.artists.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                          child: Text('Artists', style: heading),
                        ),
                        for (final a in results.artists)
                          ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                            leading: ClipOval(child: Cover(art: a.albums.first.art, size: 48, radius: 24)),
                            title: Text(a.name),
                            subtitle: Text(
                              '${a.trackCount} ${a.trackCount == 1 ? 'song' : 'songs'}',
                              style: TextStyle(color: c.secondary),
                            ),
                            onTap: () =>
                                Navigator.of(context)
                                    .push(MaterialPageRoute<void>(builder: (_) => ArtistDetailScreen(name: a.name))),
                          ),
                      ],
                      if (results.albums.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                          child: Text('Albums', style: heading),
                        ),
                        for (final a in results.albums)
                          ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                            leading: Cover(art: a.art, size: 48, radius: 6),
                            title: Text(a.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(
                              a.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: c.secondary),
                            ),
                            onTap: () =>
                                Navigator.of(context)
                                    .push(MaterialPageRoute<void>(builder: (_) => AlbumDetailScreen(albumKey: a.key))),
                          ),
                      ],
                      if (results.songs.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                          child: Text('Songs', style: heading),
                        ),
                        for (final t in results.songs) TrackTile(track: t, queue: results.songs),
                      ],
                      const SizedBox(height: 24),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// In the ceramic look the search field has a sketch outline.
Widget _outlined(VinylPalette c, Widget field) => c.rich ? SketchBorder(child: field) : field;
