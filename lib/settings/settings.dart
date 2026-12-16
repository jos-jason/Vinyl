import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ui/theme.dart';

/// Overridden in `main` with the loaded preferences.
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError());

/// A saved choice among an enum's values.
class _EnumSetting<T extends Enum> extends Notifier<T> {
  _EnumSetting(this.key, this.values, this.fallback);
  final String key;
  final List<T> values;
  final T fallback;

  @override
  T build() {
    final name = ref.watch(sharedPreferencesProvider).getString(key);
    return values.firstWhere((v) => v.name == name, orElse: () => fallback);
  }

  void set(T value) {
    state = value;
    ref.read(sharedPreferencesProvider).setString(key, value.name);
  }
}

/// Black & white or cream & teal.
final styleProvider = NotifierProvider<_EnumSetting<VinylStyle>, VinylStyle>(
  () => _EnumSetting('style', VinylStyle.values, VinylStyle.blackWhite),
);

/// Follow the system, or always light or dark.
final themeModeProvider = NotifierProvider<_EnumSetting<ThemeMode>, ThemeMode>(
  () => _EnumSetting('themeMode', ThemeMode.values, ThemeMode.system),
);

/// Tint the Now Playing page with a color from the album art.
class _ArtTint extends Notifier<bool> {
  @override
  bool build() => ref.watch(sharedPreferencesProvider).getBool('artTint') ?? true;

  void set(bool value) {
    state = value;
    ref.read(sharedPreferencesProvider).setBool('artTint', value);
  }
}

final artTintProvider = NotifierProvider<_ArtTint, bool>(_ArtTint.new);
