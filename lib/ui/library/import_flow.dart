import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../library/importer.dart';
import '../../platform/native_files.dart';
import '../../providers.dart';

/// The "Add music" sheet: pick files or a folder, then import in the
/// background (the Library page shows progress).
Future<void> showAddMusicSheet(BuildContext context, WidgetRef ref) async {
  final folder = await showModalBottomSheet<bool>(
    context: context,
    builder: (_) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.audio_file_outlined),
            title: const Text('Add files'),
            onTap: () => Navigator.pop(context, false),
          ),
          ListTile(
            leading: const Icon(Icons.folder_outlined),
            title: const Text('Add a folder'),
            onTap: () => Navigator.pop(context, true),
          ),
        ],
      ),
    ),
  );
  if (folder == null || !context.mounted) return;
  await startImport(context, ref, folder: folder);
}

Future<void> startImport(BuildContext context, WidgetRef ref, {required bool folder}) async {
  final messenger = ScaffoldMessenger.of(context);
  final List<String> paths;
  if (folder) {
    if (!await const NativeFiles().requestMediaAccess()) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Vinyl needs permission to read audio to add a folder. You can still add files.')),
      );
      return;
    }
    final dir = await FilePicker.getDirectoryPath(dialogTitle: 'Choose a folder of music');
    if (dir == null) return;
    paths = [dir];
  } else {
    final picked = await FilePicker.pickFiles(
      dialogTitle: 'Choose music',
      type: FileType.custom,
      allowedExtensions: audioExtensions.toList(),
    );
    paths = [for (final f in picked) ?f.path];
  }
  if (paths.isEmpty) return;
  await ref.read(importProvider.notifier).start(paths);
  // file_picker copies picked files into a cache folder.
  FilePicker.clearTemporaryFiles().catchError((Object _) => false);
}
