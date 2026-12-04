/// Application directories, persistent settings, and links for Flutter apps.
///
/// Directory queries return filesystem locations on native platforms and fail
/// with [UnsupportedError] in a browser. Settings and links also work in web
/// apps compiled to JavaScript or WebAssembly.
library;

export 'src/path_types.dart';
export 'src/paths.dart' if (dart.library.js_interop) 'src/paths_web.dart';
export 'src/windows_known_folder.dart' show WindowsKnownFolder;
export 'src/preferences.dart';
export 'src/urls.dart';
export 'src/link.dart';
