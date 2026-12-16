import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vinyl/data/database.dart';
import 'package:vinyl/data/file_store.dart';
import 'package:vinyl/main.dart';
import 'package:vinyl/navidrome/server.dart';
import 'package:vinyl/providers.dart';
import 'package:vinyl/settings/settings.dart';
import 'package:vinyl/ui/theme.dart';

class _NoSecrets implements Secrets {
  @override
  Future<String?> read(String key) async => null;
  @override
  Future<void> write(String key, String value) async {}
  @override
  Future<void> delete(String key) async {}
}

Future<ProviderContainer> _pump(WidgetTester tester, Map<String, Object> saved) async {
  SharedPreferences.setMockInitialValues(saved);
  final prefs = await SharedPreferences.getInstance();
  final db = VinylDatabase.forTesting(NativeDatabase.memory());
  final servers = await ServerStore.open(prefs, _NoSecrets());
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      databaseProvider.overrideWithValue(db),
      fileStoreProvider.overrideWithValue(FileStore(Directory.systemTemp)),
      serverStoreProvider.overrideWithValue(servers),
    ],
  );
  addTearDown(() async {
    container.dispose();
    await db.close();
  });
  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const VinylApp()));
  return container;
}

void main() {
  testWidgets('starts black & white and can switch to cream & teal', (tester) async {
    final container = await _pump(tester, {});
    expect(container.read(styleProvider), VinylStyle.blackWhite);
    expect(find.text('Library'), findsWidgets);

    await tester.tap(find.text('Settings'));
    await tester.pump();
    await tester.tap(find.text('Cream & teal'));
    await tester.pumpAndSettle();

    expect(container.read(styleProvider), VinylStyle.creamTeal);
    final theme = Theme.of(tester.element(find.byType(Scaffold).first));
    expect(theme.extension<VinylPalette>()!.accent, VinylPalette.creamTealLight.accent);
  });

  testWidgets('remembers the saved style', (tester) async {
    final container = await _pump(tester, {'style': 'creamTeal'});
    expect(container.read(styleProvider), VinylStyle.creamTeal);
  });
}
