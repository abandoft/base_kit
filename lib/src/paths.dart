import 'dart:io';

import 'package:flutter/services.dart';

import 'path_types.dart';
import 'platform.dart';
import 'windows_known_folder.dart';

Future<List<Directory>?> _paths(
  String kind, {
  StorageDirectory? type,
  String? group,
  String? folderId,
}) async {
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

/// Returns a directory for short-lived files that the system may delete.
///
/// Throws [MissingPlatformDirectoryException] if the system returns no path.
Future<Directory> getTemporaryDirectory() => _required('temporary');

/// Returns the directory for persistent files managed by the app.
///
/// Use [getApplicationDocumentsDirectory] for user-created documents.
/// Throws [MissingPlatformDirectoryException] if the system returns no path.
Future<Directory> getApplicationSupportDirectory() =>
    _required('support', 'application support');

/// Returns the directory for user-created documents and other irreplaceable data.
///
/// Throws [MissingPlatformDirectoryException] if the system returns no path.
Future<Directory> getApplicationDocumentsDirectory() =>
    _required('documents', 'application documents');

/// Returns the app's cache directory for files that can be regenerated.
///
/// Throws [MissingPlatformDirectoryException] if the system returns no path.
Future<Directory> getApplicationCacheDirectory() =>
    _required('cache', 'application cache');

/// Returns the user's Library directory on iOS and macOS.
///
/// Throws [MissingPlatformDirectoryException] if the system returns no path
/// and [UnsupportedError] on platforms without a Library directory.
Future<Directory> getLibraryDirectory() => _required('library');

/// Returns the shared container for the Apple App Group named [identifier].
///
/// Enable the group in each participating target's entitlements. Returns
/// `null` if the system supplies no container, such as for an unknown group.
Future<Directory?> getApplicationGroupDirectory(String identifier) async =>
    (await _paths('group', group: identifier))?.firstOrNull;

/// Returns the path of a Windows Known Folder, given a [WindowsKnownFolder]
/// constant or a GUID with or without braces.
///
/// A malformed [identifier] throws [ArgumentError]. Windows errors
/// `E_INVALIDARG` and `E_FAIL` throw a [PlatformException] with the HRESULT
/// in [PlatformException.details]. Other failed lookups return `null`.
Future<Directory?> getWindowsKnownFolder(String identifier) async {
  final guid = normalizeKnownFolderId(identifier);
  return (await _paths('knownFolder', folderId: guid))?.firstOrNull;
}

/// Returns the downloads directory, or `null` if no location is available.
///
/// Android uses the app's downloads folder on external storage. HarmonyOS
/// uses the downloads folder in the app sandbox. The directory may need to be
/// created before writing a file.
Future<Directory?> getDownloadsDirectory() async =>
    (await _paths('downloads'))?.firstOrNull;

/// Returns the app's files directory on the primary external volume on Android,
/// or the context's files directory on HarmonyOS. Can return `null` when
/// storage is unavailable.
Future<Directory?> getExternalStorageDirectory() async =>
    (await _paths('externalRoot'))?.firstOrNull;

/// Returns the app's cache directories on available Android volumes, or the
/// context's cache directory on HarmonyOS. The result can be empty or `null`.
Future<List<Directory>?> getExternalCacheDirectories() =>
    _paths('externalCache');

/// Returns app-specific file locations on Android volumes or in the HarmonyOS
/// sandbox. Omit [type] for the root, or choose a category such as
/// [StorageDirectory.pictures]. The result can be empty or `null`.
Future<List<Directory>?> getExternalStorageDirectories({
  StorageDirectory? type,
}) => _paths('external', type: type);
