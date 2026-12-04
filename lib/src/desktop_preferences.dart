import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';

import 'preference_value.dart';

Future<Object?> desktopPreferences(
  Directory support,
  String method,
  Map<String, Object?> args,
) async {
  final name =
      args['desktopFileName'] ?? args['storeName'] ?? 'shared_preferences';
  final file = File.fromUri(
    support.uri.resolveUri(Uri(pathSegments: ['$name.json'])),
  );
  final prefix = args['keyPrefix'] as String? ?? '';
  final keys = (args['keys'] as List<String>?)?.toSet();
  bool selected(String key) =>
      key.startsWith(prefix) && (keys == null || keys.contains(key));

  if (method == 'preferences.read') {
    final String text;
    try {
      text = await file.readAsString();
    } on PathNotFoundException {
      return <String, String>{};
    }
    final data = _decodeSettings(text);
    return <String, String>{
      for (final entry in data.entries)
        if (selected(entry.key)) entry.key: ?preferenceFromJson(entry.value),
    };
  }

  await Isolate.run(() {
    _withFileLock('${file.path}.lock', () {
      Map<String, dynamic> data;
      try {
        data = _decodeSettings(file.readAsStringSync());
      } on PathNotFoundException {
        data = {};
      }
      if (method == 'preferences.clear') {
        final count = data.length;
        data.removeWhere(
          (key, value) => selected(key) && preferenceFromJson(value) != null,
        );
        if (data.length == count) return;
      } else {
        data[args['key'] as String] = preferenceToJson(args['value'] as String);
      }
      // The lock is on a separate inode so it still covers the replacement.
      final next = File('${file.path}.tmp');
      try {
        next.writeAsStringSync(jsonEncode(data), flush: true);
        next.renameSync(file.path);
      } finally {
        if (next.existsSync()) next.deleteSync();
      }
    });
  });
  return null;
}

Map<String, dynamic> _decodeSettings(String text) {
  final data = jsonDecode(text);
  if (data is Map<String, dynamic>) return data;
  throw const FormatException('Expected a JSON object in the settings file');
}

void _withFileLock(String path, void Function() action) {
  if (Platform.isWindows) {
    final lock = File(path).openSync(mode: FileMode.append);
    try {
      lock.lockSync(FileLock.blockingExclusive);
      action();
    } finally {
      lock.closeSync();
    }
    return;
  }
  // flock belongs to the open file, so concurrent isolates also exclude each
  // other. POSIX locks obtained through RandomAccessFile belong to the process.
  using((arena) {
    final file = _fopen(
      path.toNativeUtf8(allocator: arena),
      'a'.toNativeUtf8(allocator: arena),
    );
    if (file == nullptr) {
      throw FileSystemException('Cannot open settings lock', path);
    }
    try {
      const lockExclusive = 2;
      if (_flock(_fileno(file), lockExclusive) != 0) {
        throw FileSystemException('Cannot lock settings file', path);
      }
      action();
    } finally {
      _fclose(file);
    }
  });
}

final _libc = DynamicLibrary.process();
final _fopen = _libc
    .lookupFunction<
      Pointer<Void> Function(Pointer<Utf8>, Pointer<Utf8>),
      Pointer<Void> Function(Pointer<Utf8>, Pointer<Utf8>)
    >('fopen');
final _fileno = _libc
    .lookupFunction<Int Function(Pointer<Void>), int Function(Pointer<Void>)>(
      'fileno',
    );
final _flock = _libc
    .lookupFunction<Int Function(Int, Int), int Function(int, int)>('flock');
final _fclose = _libc
    .lookupFunction<Int Function(Pointer<Void>), int Function(Pointer<Void>)>(
      'fclose',
    );
