import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Where the library's files live: audio and cover pictures, copied into the
/// app's own folder so they stay put whatever happens to the originals.
class FileStore {
  FileStore(this.root);

  final Directory root;

  static Future<FileStore> open() async {
    final base = await getApplicationSupportDirectory();
    final store = FileStore(Directory(p.join(base.path, 'library')));
    await store.ensureFolders();
    return store;
  }

  Directory get audioDir => Directory(p.join(root.path, 'audio'));
  Directory get artDir => Directory(p.join(root.path, 'art'));

  Future<void> ensureFolders() async {
    await audioDir.create(recursive: true);
    await artDir.create(recursive: true);
  }

  /// The file for a database path like `audio/<id>.mp3`.
  File file(String relative) => File(p.join(root.path, relative));

  Future<void> delete(String relative) async {
    final f = file(relative);
    if (await f.exists()) await f.delete();
  }
}
