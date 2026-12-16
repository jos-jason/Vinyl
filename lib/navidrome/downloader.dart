import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database.dart';
import '../data/file_store.dart';
import '../providers.dart';
import 'server.dart';
import 'subsonic_client.dart';

/// Fetches a song's file from the server into the library.
class TrackDownloader {
  TrackDownloader({required this.db, required this.store, required this.client});

  final VinylDatabase db;
  final FileStore store;
  final SubsonicClient client;

  /// Saves [track]'s file and records it. The file appears under its final
  /// name only once complete, so a stopped download leaves nothing behind.
  Future<void> download(Track track, {void Function(double progress)? onProgress}) async {
    final remote = track.remoteId;
    if (remote == null) throw SubsonicException('This song is not on the server.');
    final base = 'audio/${track.id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}';
    final part = store.file('$base.part');
    try {
      final ext = await client.download(remote, part, onProgress: onProgress);
      final name = '$base.$ext';
      await part.rename(store.file(name).path);
      await db.setFile(track.id, name);
    } catch (_) {
      if (await part.exists()) await part.delete();
      rethrow;
    }
  }
}

class DownloadState {
  const DownloadState({this.progress = const {}, this.message});

  /// Songs waiting or downloading, by id; 0 until the first bytes arrive.
  final Map<String, double> progress;

  /// What went wrong last, until dismissed.
  final String? message;

  bool get busy => progress.isNotEmpty;
}

/// Downloads in the background, two at a time.
class DownloadController extends Notifier<DownloadState> {
  final _waiting = <Track>[];
  var _workers = 0;
  static const _parallel = 2;

  @override
  DownloadState build() => const DownloadState();

  /// Queues every song that is on the server and not yet on the phone.
  void download(Iterable<Track> tracks) {
    if (ref.read(clientProvider) == null) {
      state = DownloadState(progress: state.progress, message: 'Connect to a server in Settings first.');
      return;
    }
    for (final t in tracks) {
      if (t.file != null || t.remoteId == null || state.progress.containsKey(t.id)) continue;
      _waiting.add(t);
      state = DownloadState(progress: {...state.progress, t.id: 0});
    }
    while (_workers < _parallel && _waiting.isNotEmpty) {
      _workers++;
      _work();
    }
  }

  Future<void> _work() async {
    while (_waiting.isNotEmpty) {
      final track = _waiting.removeAt(0);
      final client = ref.read(clientProvider);
      if (client == null) {
        _finish(track.id);
        continue;
      }
      try {
        await TrackDownloader(
          db: ref.read(databaseProvider),
          store: ref.read(fileStoreProvider),
          client: client,
        ).download(
          track,
          onProgress: (p) => state = DownloadState(progress: {...state.progress, track.id: p}, message: state.message),
        );
        _finish(track.id);
      } catch (e) {
        _finish(track.id, 'Could not download "${track.title}": $e');
      }
    }
    _workers--;
  }

  void _finish(String id, [String? error]) {
    final rest = {...state.progress}..remove(id);
    state = DownloadState(progress: rest, message: error ?? state.message);
  }

  void dismiss() => state = DownloadState(progress: state.progress);
}

final downloadProvider = NotifierProvider<DownloadController, DownloadState>(DownloadController.new);
