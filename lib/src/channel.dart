import 'dart:io';

import 'package:flutter/services.dart';

import 'desktop_preferences.dart';

const _channel = MethodChannel('com.abandoft.base_kit');

Future<Object?> platformCall(
  String method, [
  Map<String, Object?> args = const {},
]) async {
  final reply = await _channel.invokeMethod<Object?>(method, args);
  // Desktop file stores return their support directory. Native key-value
  // stores return a map on read and null on write or clear.
  if (method.startsWith('preferences.') && reply is List) {
    final path = reply.cast<String>().firstOrNull;
    if (path == null) {
      throw const FileSystemException(
        'Application support directory unavailable',
      );
    }
    return desktopPreferences(Directory(path), method, args);
  }
  return reply;
}
