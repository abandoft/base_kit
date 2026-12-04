import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'platform.dart';

enum StorageDirectory {
  music,
  podcasts,
  ringtones,
  alarms,
  notifications,
  pictures,
  movies,
  downloads,
  dcim,
  documents,
}

class MissingPlatformDirectoryException implements Exception {
  const MissingPlatformDirectoryException(this.message, {this.details});
  final String message;
  final Object? details;
  @override
  String toString() {
    final description = 'MissingPlatformDirectoryException($message)';
    return details == null ? description : '$description: $details';
  }
}

Future<List<Directory>?> _paths(
  String kind, {
  StorageDirectory? type,
  String? group,
  String? folderId,
}) async {
  if (kIsWeb) {
    throw UnsupportedError(
      'The browser does not expose filesystem directories.',
    );
  }
  try {
    final paths =
        await platformCall('paths', {
              'kind': kind,
              'type': type?.name,
              'group': ?group,
              'folderId': ?folderId,
            })
            as List?;
    return paths?.cast<String>().map(Directory.new).toList();
  } on PlatformException catch (e) {
    if (e.code == 'unsupported') throw UnsupportedError(e.message ?? kind);
    rethrow;
  }
}

Future<Directory> _required(String kind, [String? description]) async =>
    (await _paths(kind))?.firstOrNull ??
    (throw MissingPlatformDirectoryException(
      'Unable to get ${description ?? kind} directory',
    ));

Future<Directory> getTemporaryDirectory() => _required('temporary');
Future<Directory> getApplicationSupportDirectory() =>
    _required('support', 'application support');
Future<Directory> getApplicationDocumentsDirectory() =>
    _required('documents', 'application documents');
Future<Directory> getApplicationCacheDirectory() =>
    _required('cache', 'application cache');
Future<Directory> getLibraryDirectory() => _required('library');

/// The container of an Apple App Group enabled in the host's entitlements.
Future<Directory?> getApplicationGroupDirectory(String identifier) async =>
    (await _paths('group', group: identifier))?.firstOrNull;

/// Looks up a Windows Known Folder by its GUID, with or without braces.
/// For E_INVALIDARG and E_FAIL, throws a [PlatformException] with the HRESULT
/// in [PlatformException.details]. Other failed lookups return null.
Future<Directory?> getWindowsKnownFolder(String identifier) async {
  final id = identifier.startsWith('{') && identifier.endsWith('}')
      ? identifier.substring(1, identifier.length - 1)
      : identifier;
  if (!RegExp(
    r'^[\da-fA-F]{8}(?:-[\da-fA-F]{4}){3}-[\da-fA-F]{12}$',
  ).hasMatch(id)) {
    throw ArgumentError.value(
      identifier,
      'identifier',
      'Expected a Known Folder GUID',
    );
  }
  return (await _paths('knownFolder', folderId: '{$id}'))?.firstOrNull;
}

Future<Directory?> getDownloadsDirectory() async =>
    (await _paths('downloads'))?.firstOrNull;
Future<Directory?> getExternalStorageDirectory() async =>
    (await _paths('externalRoot'))?.firstOrNull;
Future<List<Directory>?> getExternalCacheDirectories() =>
    _paths('externalCache');
Future<List<Directory>?> getExternalStorageDirectories({
  StorageDirectory? type,
}) => _paths('external', type: type);
