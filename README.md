# Base Kit

English · [中文文档](https://github.com/abandoft/base_kit/blob/main/README-ZH.md)

Find application directories, save settings, and open links in Flutter.

## Platform support

| Platform | Directories | Key-value storage | Open links with |
| --- | --- | --- | --- |
| Android | App directories, external volumes | ✓ | External apps, WebView, Custom Tabs |
| iOS | App directories, Library, App Groups | ✓ | External apps, WKWebView, Safari |
| HarmonyOS | App directories, media directories in the sandbox | ✓ | External apps, ArkWeb |
| macOS | App directories, Library, App Groups | ✓ | Associated apps |
| Windows | App directories, Known Folders | ✓ | Associated apps |
| Linux | App directories, XDG user directories | ✓ | Associated apps |
| Web | — | ✓ | Browser windows or tabs |

Run `flutter run -d chrome` from `example/` to try the [example app](example/lib/main.dart). Each reload increments the saved launch count.

## Application directories

```dart
import 'dart:io';
import 'package:base_kit/base_kit.dart';

Future<File> draftFile() async {
  final documents = await getApplicationDocumentsDirectory();
  return File.fromUri(documents.uri.resolve('draft.txt'));
}
```

| Directory | API |
| --- | --- |
| User documents | `getApplicationDocumentsDirectory()` |
| Application data | `getApplicationSupportDirectory()` |
| Cache and temporary files | `getApplicationCacheDirectory()`, `getTemporaryDirectory()` |
| Downloads | `getDownloadsDirectory()` |
| Apple Library and App Group containers | `getLibraryDirectory()`, `getApplicationGroupDirectory(id)` |
| App files on the primary external volume | `getExternalStorageDirectory()` |
| App files and caches on available volumes | `getExternalStorageDirectories(type: …)`, `getExternalCacheDirectories()` |
| Windows Known Folders | `getWindowsKnownFolder(id)` |

- Downloads, App Group, Known Folder, and primary external storage queries can return `null`.
- Documents, support, cache, temporary, and Library queries throw `MissingPlatformDirectoryException` if the system returns no path.
- Requesting a directory unavailable on the platform throws `UnsupportedError`.

### Android

```text
Application data root/
├── files/        Application support
└── app_flutter/  Application documents
```

`getDownloadsDirectory()` returns the app-specific downloads directory on external storage. To list downloads directories on all available volumes, call `getExternalStorageDirectories(type: StorageDirectory.downloads)`.

### HarmonyOS

| Query | Location in the app sandbox |
| --- | --- |
| Application support | `files` |
| Application documents | `files/flutter` |
| Downloads | `files/downloads` |
| A media directory such as `StorageDirectory.pictures` | `files/pictures` |
| External files and external cache | The context’s `filesDir` and `cacheDir`, respectively |

### iOS and macOS

Use `getLibraryDirectory()` for Library. To share files between an app and an extension, enable the same App Group on both targets, then call `getApplicationGroupDirectory('group.com.example.shared')` to get the container.

On macOS, the application support, cache, and temporary paths end in the app’s bundle ID, including in sandboxed apps.

### Windows

`getWindowsKnownFolder()` accepts a `WindowsKnownFolder` constant or a GUID with or without braces.

```dart
final pictures = await getWindowsKnownFolder(WindowsKnownFolder.Pictures);
```

If Windows returns `E_INVALIDARG` or `E_FAIL`, the query throws a `PlatformException` with the original HRESULT in `details`. Other failed lookups return `null`.

### Linux

Documents and downloads follow the XDG `DOCUMENTS` and `DOWNLOAD` settings. Application data and cache directories are scoped to the app under the XDG data and cache locations.

## Key-value storage

Supported values are `bool`, `int`, `double`, `String`, and `List<String>`. Missing keys return `null`. String lists preserve order and duplicates. Reading a list gives you a writable copy. Call `setStringList` to save your edits.

### Direct and cached reads

| API | Reads |
| --- | --- |
| `PreferencesAsync()` | Reads from platform storage on each call, including changes made by other isolates or native code |
| `await PreferencesWithCache.instance` | Synchronous reads from a shared cache in the current isolate |
| `await PreferencesWithCache.open(store: …, allowList: …)` | A separate cache, optionally restricted to a set of keys |
| `PreferencesAsync.memory()` | In-memory storage for tests |

```dart
final settings = PreferencesAsync();
await settings.setString('theme', 'dark');
await settings.setStringList('recent', ['Project A', 'Project B']);

final cache = await PreferencesWithCache.open(store: settings, allowList: {'theme'});
final theme = cache.getString('theme'); // 'dark'
await cache.clear(); // Clears only theme.
```

Read `cache.keys` to list the cached keys. To pick up changes from another instance, isolate, or native code, call `await cache.reloadCache()`. On `PreferencesAsync`, `getKeys()` and `getAll()` read directly from the store.

Setters update the cache immediately. If a write fails, the returned future completes with an error. The cache rolls back that change and continues with later writes.

To supply your own cache map, pass `cache: values` to `PreferencesWithCache.open`. Opening or reloading replaces the map’s contents with the stored values. Use the setters to persist edits.

### Store names and key filters

`storeName` selects a store. `keyPrefix` adds a prefix to each key. The example writes `theme` as `ui.theme`.

```dart
final ui = PreferencesAsync(
  options: const PreferencesOptions(storeName: 'settings', keyPrefix: 'ui.'),
);
await ui.setString('theme', 'dark');
await ui.clear(allowList: {'theme'});
```

`getKeys`, `getAll`, and `clear` accept an `allowList`. An empty set selects zero keys. An unfiltered `clear()` operates within the current store and key prefix.

### Platform storage

| Platform | Default storage | Options |
| --- | --- | --- |
| Android | Jetpack DataStore in `FlutterSharedPreferences.preferences_pb` | Set `androidBackend` to use native SharedPreferences, which defaults to `<package name>_preferences`. Use `androidFileName` to name either store. |
| iOS | The app’s UserDefaults. Set `storeName` for a separate private store. | To share with an extension, enable the same App Group on both targets and pass its `group.…` identifier as `appleSuiteName`. |
| macOS | The app’s UserDefaults | `appleSuiteName` or `storeName` selects a suite. `appleSuiteName` takes precedence. |
| HarmonyOS | ArkData Preferences in `com.abandoft.base_kit` by default | `storeName` selects a named store. ArkTS can read ordinary strings, booleans and string lists directly. Dart integers use `bigint`. |
| Windows, Linux | `shared_preferences.json` in the application support directory | Set `desktopFileName` or `storeName` to choose the file. For example, `settings` selects `settings.json`. |
| Web | The origin’s localStorage, under `com.abandoft.base_kit.` by default | `storeName` separates stores on the same site. |

Within each Android process, Base Kit handles reads and writes to the same SharedPreferences file in order. Unfiltered calls to `getAll()`, `getKeys()` and `clear()` skip native `Int`, `Float` and `Set<String>` entries. Include their keys in an `allowList` to read or clear them.

On HarmonyOS, ordinary doubles use ArkData `number` values. Decimals that XML would round, negative zero and other special doubles use `Uint8Array`, as does text containing characters XML cannot store. Dart restores the original value on read.

To share settings with page scripts, omit `storeName` and set `keyPrefix` explicitly. With the prefix `ui.`, the key `theme` maps to the JSON value at `localStorage['ui.theme']`. An empty prefix uses the page’s keys directly. Pass an `allowList` to clear specific keys.

### Copy existing settings

Use `copyFrom` when changing a store name or Android backend. If the destination already contains `completionKey`, the copy is skipped. A successful copy adds this key. If a copy fails, retry with the same key.

```dart
final previous = PreferencesAsync(options: const PreferencesOptions(
  androidBackend: AndroidPreferencesBackend.sharedPreferences,
  androidFileName: 'settings',
));
await PreferencesAsync().copyFrom(previous, completionKey: '_settings_copied_v1');
```

### Edit settings in DevTools

Enable **base_kit** under **Extensions** in Flutter DevTools. Once the app opens a store, the panel lists it under its isolate. You can inspect types, add or edit values, and delete keys. Use `reloadCache()` to see edits in an existing cache.

## Open links

```dart
final opened = await launchUrl(
  Uri.https('abandoft.com'),
  mode: LaunchMode.externalApplication,
);
```

`launchUrl` and `canLaunchUrl` accept a `Uri`. Use `launchUrlString` and `canLaunchUrlString` to pass an existing URL string.

### Launch modes

| `LaunchMode` | Behavior |
| --- | --- |
| `platformDefault` | Let the platform choose. On Android, disabling JavaScript or DOM storage opens web links in WebView. |
| `inAppWebView` | Open a page in the app with configurable headers, JavaScript, and DOM storage |
| `inAppBrowserView` | Prefer Android Custom Tabs or iOS Safari. HarmonyOS falls back to ArkWeb. |
| `externalApplication` | Use the associated external app |
| `externalNonBrowserApplication` | Request a non-browser app, such as one handling an App Link or Universal Link |

Both in-app modes accept HTTP and HTTPS. Call `supportsLaunchMode(mode)` to check native support.

- **Android** falls back to WebView when Custom Tabs is unavailable or cannot send the requested headers. Choose `inAppWebView` to enforce JavaScript or DOM storage settings.
- **iOS** opens in-app pages in Safari by default. With `inAppWebView`, custom headers, disabled JavaScript, or disabled DOM storage select WKWebView.
- **Title and dismissal** — Request a page title with `BrowserConfiguration(showTitle: true)`. If `supportsCloseForLaunchMode(mode)` returns `true`, use `closeInAppWebView()` to dismiss the view.
- **Browser window** — Set `webOnlyWindowName` to choose a target window. Open from a click handler to avoid popup blocking. A return value of `true` means the request was sent to the browser.

### Link widgets and Flutter routes

Pass `followLink` to the control’s tap handler. A relative URI can navigate to a Flutter route. On the web, `LinkTarget.blank` opens a new tab. Set `uri: null` to disable the link.

```dart
Link(
  uri: Uri.parse('/projects'),
  builder: (context, followLink) => TextButton(
    onPressed: followLink,
    child: const Text('View projects'),
  ),
)
```

### Query custom schemes

Schemes such as `mailto:`, `tel:`, and custom app links require an installed handler. Results from `canLaunchUrl` also depend on which handlers the system makes visible.

On Android, `launchUrl` throws a `PlatformException` with code `ACTIVITY_NOT_FOUND` if no app handles the URL.

| Platform | Host app configuration |
| --- | --- |
| Android | Declare the intent in `<queries>` in `AndroidManifest.xml`. |
| iOS | List the scheme under `LSApplicationQueriesSchemes` in `Info.plist`. |
| HarmonyOS | Set `querySchemes` in the entry module’s `module.json5`. |
