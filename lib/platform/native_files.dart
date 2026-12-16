import 'dart:io';

import 'package:flutter/services.dart';

/// File-system calls that need the platform (android/.../MainActivity.kt).
/// Each does nothing on platforms that don't need it.
class NativeFiles {
  const NativeFiles();

  static const _channel = MethodChannel('vinyl/files');

  /// Android: asks for permission to read audio (and cover images) from
  /// shared storage, which a folder picked by path needs. True if granted,
  /// or on platforms that don't need it.
  Future<bool> requestMediaAccess() async {
    if (!Platform.isAndroid) return true;
    return await _channel.invokeMethod<bool>('requestMediaAccess') ?? false;
  }
}
