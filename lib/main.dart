import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/file_store.dart';
import 'providers.dart';
import 'navidrome/server.dart';
import 'playback/audio_handler.dart';
import 'playback/player_controller.dart';
import 'settings/settings.dart';
import 'ui/shell.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final store = await FileStore.open();
  final servers = await ServerStore.open(prefs, const KeystoreSecrets());
  final handler = await VinylAudioHandler.init();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      fileStoreProvider.overrideWithValue(store),
      audioHandlerProvider.overrideWithValue(handler),
      serverStoreProvider.overrideWithValue(servers),
    ],
  );
  runApp(UncontrolledProviderScope(container: container, child: const VinylApp()));
  // Bring back what was playing last time, paused.
  container.read(playerProvider.notifier).restore();
  // Catch up with the server, if there is one.
  container.read(syncProvider.notifier).sync();
}

class VinylApp extends ConsumerWidget {
  const VinylApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final style = ref.watch(styleProvider);
    return MaterialApp(
      title: 'Vinyl',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(style, Brightness.light),
      darkTheme: buildTheme(style, Brightness.dark),
      themeMode: ref.watch(themeModeProvider),
      home: const Shell(),
    );
  }
}
