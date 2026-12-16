import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// What to bring back when the app starts again: the queue, where in it,
/// and how far into the song.
class PlaybackSnapshot {
  const PlaybackSnapshot({
    required this.order,
    required this.original,
    required this.index,
    required this.positionMs,
    required this.shuffle,
    required this.repeat,
  });

  final List<String> order, original;
  final int index, positionMs;
  final bool shuffle;

  /// `off`, `all` or `one`.
  final String repeat;

  Map<String, Object?> toJson() => {
    'order': order,
    'original': original,
    'index': index,
    'positionMs': positionMs,
    'shuffle': shuffle,
    'repeat': repeat,
  };

  static PlaybackSnapshot? fromJson(Object? json) {
    if (json is! Map) return null;
    try {
      return PlaybackSnapshot(
        order: (json['order'] as List).cast<String>(),
        original: (json['original'] as List).cast<String>(),
        index: json['index'] as int,
        positionMs: json['positionMs'] as int,
        shuffle: json['shuffle'] as bool,
        repeat: json['repeat'] as String,
      );
    } catch (_) {
      return null;
    }
  }
}

class PlaybackStore {
  PlaybackStore(this._prefs);
  final SharedPreferences _prefs;
  static const _key = 'playback';

  void save(PlaybackSnapshot s) => _prefs.setString(_key, jsonEncode(s.toJson()));

  void clear() => _prefs.remove(_key);

  PlaybackSnapshot? load() {
    final raw = _prefs.getString(_key);
    if (raw == null) return null;
    try {
      return PlaybackSnapshot.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }
}
