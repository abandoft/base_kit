import 'path_types.dart';
import 'windows_known_folder.dart';

// A browser lookup can only fail. Future<Never> also fits the native return
// types in shared code without importing dart:io into a web build.
Future<Never> _unsupported() async => throw UnsupportedError(
  'The browser does not expose filesystem directories.',
);

/// Fails with [UnsupportedError] because browsers have no app temporary path.
Future<Never> getTemporaryDirectory() => _unsupported();

/// Fails with [UnsupportedError] because browsers have no app support path.
Future<Never> getApplicationSupportDirectory() => _unsupported();

/// Fails with [UnsupportedError] because browsers have no app documents path.
Future<Never> getApplicationDocumentsDirectory() => _unsupported();

/// Fails with [UnsupportedError] because browsers have no app cache path.
Future<Never> getApplicationCacheDirectory() => _unsupported();

/// Fails with [UnsupportedError] because the Apple Library is unavailable.
Future<Never> getLibraryDirectory() => _unsupported();

/// Fails with [UnsupportedError] because Apple App Groups are unavailable.
Future<Never> getApplicationGroupDirectory(String identifier) => _unsupported();

/// Checks [identifier] for a valid GUID, then fails with [UnsupportedError].
Future<Never> getWindowsKnownFolder(String identifier) async {
  normalizeKnownFolderId(identifier);
  return _unsupported();
}

/// Fails with [UnsupportedError] because browsers do not expose a downloads path.
Future<Never> getDownloadsDirectory() => _unsupported();

/// Fails with [UnsupportedError] because browsers have no external volume path.
Future<Never> getExternalStorageDirectory() => _unsupported();

/// Fails with [UnsupportedError] because browsers have no external cache paths.
Future<Never> getExternalCacheDirectories() => _unsupported();

/// Fails with [UnsupportedError] for every storage [type] in a browser.
Future<Never> getExternalStorageDirectories({StorageDirectory? type}) =>
    _unsupported();
