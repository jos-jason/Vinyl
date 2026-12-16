import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show Value;
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../data/database.dart';
import '../data/file_store.dart';
import '../media/duration.dart';
import '../media/fingerprint.dart';
import '../media/metadata/metadata.dart';

/// What Vinyl will add. Which of these play depends on the phone; the usual
/// ones all do on Android.
const audioExtensions = {'mp3', 'm4a', 'm4b', 'aac', 'flac', 'wav', 'ogg', 'oga', 'opus', 'mp4', 'aif', 'aiff', 'caf'};

bool isAudioFile(String path) => audioExtensions.contains(p.extension(path).toLowerCase().replaceFirst('.', ''));

class ImportProgress {
  const ImportProgress({required this.done, required this.total, required this.current});
  final int done, total;
  final String current;
}

class ImportReport {
  const ImportReport({this.added = 0, this.duplicates = 0, this.failed = const []});
  final int added;

  /// Already in the library.
  final int duplicates;

  /// File names that couldn't be added.
  final List<String> failed;

  String get summary {
    final parts = [
      if (added > 0) 'Added $added ${added == 1 ? 'song' : 'songs'}',
      if (duplicates > 0) '$duplicates already in the library',
      if (failed.isNotEmpty) '${failed.length} couldn\'t be read',
    ];
    return parts.isEmpty ? 'No music found.' : '${parts.join(', ')}.';
  }
}

/// Copies audio files into the library and records them in the database.
class Importer {
  Importer({required this.db, required this.store});

  final VinylDatabase db;
  final FileStore store;
  static const _uuid = Uuid();

  /// Adds each file in [paths], and every audio file inside each folder.
  Future<ImportReport> importPaths(List<String> paths, {void Function(ImportProgress)? onProgress}) async {
    await store.ensureFolders();
    final files = <File>[];
    for (final path in paths) {
      if (await FileSystemEntity.isDirectory(path)) {
        await for (final e in Directory(path).list(recursive: true, followLinks: false)) {
          if (e is File && isAudioFile(e.path) && !p.basename(e.path).startsWith('.')) files.add(e);
        }
      } else if (isAudioFile(path)) {
        files.add(File(path));
      }
    }
    files.sort((a, b) => a.path.compareTo(b.path));

    var added = 0, duplicates = 0;
    final failed = <String>[];
    final folderCovers = <String, File?>{};
    for (var i = 0; i < files.length; i++) {
      final file = files[i];
      onProgress?.call(ImportProgress(done: i, total: files.length, current: p.basenameWithoutExtension(file.path)));
      try {
        var cover = folderCovers[file.parent.path];
        if (!folderCovers.containsKey(file.parent.path)) {
          cover = folderCovers[file.parent.path] = await findFolderCover(file.parent).catchError((_) => null);
        }
        if (await _add(file, cover)) {
          added++;
        } else {
          duplicates++;
        }
      } catch (_) {
        failed.add(p.basename(file.path));
      }
    }
    onProgress?.call(ImportProgress(done: files.length, total: files.length, current: ''));
    return ImportReport(added: added, duplicates: duplicates, failed: failed);
  }

  /// False when it was already in the library.
  Future<bool> _add(File source, File? folderCover) async {
    final fingerprint = await fingerprintFile(source);
    if (await db.hasFingerprint(fingerprint)) return false;

    final id = _uuid.v4();
    final ext = p.extension(source.path).toLowerCase();
    final relative = 'audio/$id$ext';
    final dest = store.file(relative);
    await source.copy(dest.path);
    try {
      final tags = await readMetadata(dest).catchError((_) => AudioMetadata.empty);
      final length = await readDuration(dest).catchError((_) => null);
      final art =
          await _saveArt(tags.artwork?.bytes, tags.artwork?.mimeType) ??
          (folderCover == null ? null : await _saveArt(await folderCover.readAsBytes(), null));

      await db.addTrack(
        TracksCompanion.insert(
          id: id,
          title: tags.title ?? p.basenameWithoutExtension(source.path),
          artist: Value(tags.artist ?? ''),
          albumArtist: Value(tags.albumArtist ?? ''),
          album: Value(tags.album ?? ''),
          genre: Value(tags.genre ?? ''),
          trackNumber: Value(tags.track?.number),
          discNumber: Value(tags.disc?.number),
          year: Value(_year(tags.year)),
          durationMs: Value(length?.inMilliseconds),
          file: Value(relative),
          art: Value(art),
          fingerprint: fingerprint,
          addedAt: DateTime.now(),
        ),
      );
    } catch (_) {
      await store.delete(relative);
      rethrow;
    }
    return true;
  }

  /// Writes a picture once however many tracks share it; returns its name.
  Future<String?> _saveArt(Uint8List? bytes, String? mime) async {
    if (bytes == null || bytes.isEmpty) return null;
    final type = Artwork.sniffMime(bytes) ?? mime;
    if (type != 'image/jpeg' && type != 'image/png') return null;
    final name = 'art/${sha1.convert(bytes)}.${type == 'image/png' ? 'png' : 'jpg'}';
    final file = store.file(name);
    if (!await file.exists()) await file.writeAsBytes(bytes);
    return name;
  }

  static int? _year(String? s) {
    final m = RegExp(r'\d{4}').firstMatch(s ?? '');
    return m == null ? null : int.parse(m.group(0)!);
  }

  /// Removes a song and its file, and its picture if no other song uses it.
  Future<void> remove(Track track) async {
    // A song that is also on the server stays, as a streamed one.
    if (track.remoteId == null) {
      await db.deleteTrack(track.id);
    } else {
      await db.removeLocalFile(track.id);
    }
    final file = track.file;
    if (file != null) await store.delete(file);
    final art = track.art;
    if (track.remoteId == null && art != null && await db.countUsingArt(art) == 0) await store.delete(art);
  }
}
