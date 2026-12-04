# Base Kit

[English](https://github.com/abandoft/base_kit) · 中文文档

在 Flutter 中获取应用目录、保存设置和打开链接。

## 平台支持

| 平台 | 目录查询 | 键值存储 | 打开链接 |
| --- | --- | --- | --- |
| Android | 应用目录、外部存储卷 | ✓ | 外部应用、WebView、Custom Tabs |
| iOS | 应用目录、Library、App Group | ✓ | 外部应用、WKWebView、Safari |
| HarmonyOS | 应用目录、沙箱内的分类目录 | ✓ | 外部应用、ArkWeb |
| macOS | 应用目录、Library、App Group | ✓ | 系统关联应用 |
| Windows | 应用目录、已知文件夹 | ✓ | 系统关联应用 |
| Linux | 应用目录、XDG 用户目录 | ✓ | 系统关联应用 |
| Web | — | ✓ | 浏览器窗口或标签页 |

在 `example/` 目录运行 `flutter run -d chrome` 即可打开[示例应用](example/lib/main.dart)。每刷新一次页面，保存的启动次数就会加一。

## 应用目录

```dart
import 'dart:io';
import 'package:base_kit/base_kit.dart';

Future<File> draftFile() async {
  final documents = await getApplicationDocumentsDirectory();
  return File.fromUri(documents.uri.resolve('draft.txt'));
}
```

| 要找的目录 | 接口 |
| --- | --- |
| 用户文档 | `getApplicationDocumentsDirectory()` |
| 应用数据 | `getApplicationSupportDirectory()` |
| 缓存和临时文件 | `getApplicationCacheDirectory()`、`getTemporaryDirectory()` |
| 下载 | `getDownloadsDirectory()` |
| Apple Library、App Group 容器 | `getLibraryDirectory()`、`getApplicationGroupDirectory(id)` |
| 主外部存储卷上的应用文件 | `getExternalStorageDirectory()` |
| 各存储卷上的应用文件和缓存 | `getExternalStorageDirectories(type: …)`、`getExternalCacheDirectories()` |
| Windows 已知文件夹 | `getWindowsKnownFolder(id)` |

- 下载、App Group、Windows 已知文件夹和主外部存储目录可能返回 `null`。
- 文档、应用数据、缓存、临时目录和 Library 在缺少路径时抛出 `MissingPlatformDirectoryException`。
- 查询平台不支持的目录会抛出 `UnsupportedError`。

### Android

```text
应用数据根目录/
├── files/        应用支持目录
└── app_flutter/  应用文档目录
```

`getDownloadsDirectory()` 返回外部卷上应用专属的下载目录。需要列出所有可用卷时，调用 `getExternalStorageDirectories(type: StorageDirectory.downloads)`。

### HarmonyOS

| 查询 | 当前应用沙箱中的位置 |
| --- | --- |
| 应用支持目录 | `files` |
| 应用文档目录 | `files/flutter` |
| 下载目录 | `files/downloads` |
| 分类文件目录，例如 `StorageDirectory.pictures` | `files/pictures` |
| 外部文件目录、外部缓存目录 | 分别对应 `filesDir`、`cacheDir` |

### iOS 与 macOS

用 `getLibraryDirectory()` 获取 Library。要在应用和扩展之间共享文件，先为两个 target 启用同一 App Group，再用 `getApplicationGroupDirectory('group.com.example.shared')` 获取共享容器。

macOS 的应用数据、缓存和临时目录都以应用的 bundle ID 结尾，沙箱应用也遵循这个约定。

### Windows

`getWindowsKnownFolder()` 接受 `WindowsKnownFolder` 中的目录常量，也可以传入 GUID，花括号可省略。

```dart
final pictures = await getWindowsKnownFolder(WindowsKnownFolder.Pictures);
```

Windows 返回 `E_INVALIDARG` 或 `E_FAIL` 时，查询会抛出 `PlatformException`，可从 `details` 取得原始 HRESULT。其他查询失败时返回 `null`。

### Linux

文档和下载目录分别取自 XDG 的 `DOCUMENTS` 和 `DOWNLOAD` 配置。应用数据和缓存分别存放在 XDG 数据目录和缓存目录下，以应用标识区分。

## 键值存储

支持 `bool`、`int`、`double`、`String` 和 `List<String>`。读取不存在的键会返回 `null`。字符串列表保留顺序和重复项。读取时会得到可修改的副本，调用 `setStringList` 才会保存修改。

### 读取与缓存

| 接口 | 读取方式 |
| --- | --- |
| `PreferencesAsync()` | 每次读取平台存储，适合与其他 isolate 或原生代码共用设置 |
| `await PreferencesWithCache.instance` | 同一 isolate 共用缓存，读取是同步的 |
| `await PreferencesWithCache.open(store: …, allowList: …)` | 建立独立缓存，可限定能访问的键 |
| `PreferencesAsync.memory()` | 使用内存数据，便于测试 |

```dart
final settings = PreferencesAsync();
await settings.setString('theme', 'dark');
await settings.setStringList('recent', ['项目 A', '项目 B']);

final cache = await PreferencesWithCache.open(store: settings, allowList: {'theme'});
final theme = cache.getString('theme'); // 'dark'
await cache.clear(); // 只清除 theme
```

用 `cache.keys` 查看缓存中的键。其他实例、isolate 或原生代码修改设置后，用 `await cache.reloadCache()` 刷新缓存。需要直接列出存储中的键或键值时，可用 `PreferencesAsync` 的 `getKeys()` 或 `getAll()`。

调用 `set` 方法会立即更新缓存，用 `await` 等待底层写入完成。如果写入失败，缓存会撤销这次修改，后续写入仍按顺序执行。

需要共用一个 Map 时，把它作为 `cache` 参数传给 `PreferencesWithCache.open`。打开或刷新缓存时，Map 的内容会替换为已保存的值。要保存修改，请调用对应的 `set` 方法。

### 按库名和键名筛选

`storeName` 指定库名，`keyPrefix` 给每个键加上前缀。例如，下例会把 `theme` 存为 `ui.theme`。

```dart
final ui = PreferencesAsync(
  options: const PreferencesOptions(storeName: 'settings', keyPrefix: 'ui.'),
);
await ui.setString('theme', 'dark');
await ui.clear(allowList: {'theme'});
```

`getKeys`、`getAll` 和 `clear` 都可传入 `allowList`。空集合不选中任何键。省略筛选条件时，`clear()` 在当前库和前缀内批量清理。

### 平台存储

| 平台 | 默认存储 | 可选配置 |
| --- | --- | --- |
| Android | Jetpack DataStore，默认文件为 `FlutterSharedPreferences.preferences_pb` | `androidBackend` 可切换为原生 SharedPreferences，默认使用 `<应用包名>_preferences`。`androidFileName` 可指定库名 |
| iOS | 应用的 UserDefaults，可用 `storeName` 另建私有库 | 与扩展共享时，给两个 target 配置同一 App Group，并将其 `group.…` 标识传给 `appleSuiteName` |
| macOS | 应用的 UserDefaults | `appleSuiteName` 或 `storeName` 指定 suite，前者优先 |
| HarmonyOS | ArkData Preferences，默认库名为 `com.abandoft.base_kit` | `storeName` 指定库名。ArkTS 可直接读取普通字符串、布尔值和字符串列表，Dart 整数对应 `bigint` |
| Windows、Linux | 应用支持目录中的 `shared_preferences.json` | `desktopFileName` 或 `storeName` 指定文件名，例如 `settings` 对应 `settings.json` |
| Web | 当前源的 localStorage，默认键前缀为 `com.abandoft.base_kit.` | `storeName` 区分同一站点的多个库 |

使用 Android 的 SharedPreferences 后端时，Base Kit 按顺序处理同一进程内对同一文件的读写。无参数的 `getAll()`、`getKeys()` 和 `clear()` 会跳过原生代码写入的 `Int`、`Float` 和 `Set<String>`。要读取或清除这些键，可在 `allowList` 中指定键名。

鸿蒙上，普通浮点数保存为 `number`。XML 会舍入的小数、负零等特殊浮点值，以及含有 XML 禁用字符的文本，使用 `Uint8Array` 保存，Dart 读取时会还原原值。

Web 上要与页面脚本共用设置，可省略 `storeName` 并显式指定 `keyPrefix`。例如，前缀 `ui.` 和键名 `theme` 对应 localStorage 中的 `ui.theme`，值以 JSON 保存。前缀设为 `''` 时直接使用页面上的键名，清除时可用 `allowList` 限定范围。

### 复制已有设置

更换库名或 Android 后端时，可用 `copyFrom` 复制已有设置。如果目标库已经含有 `completionKey`，会跳过复制。复制成功后才会写入这个键，中途失败可以重试。

```dart
final previous = PreferencesAsync(options: const PreferencesOptions(
  androidBackend: AndroidPreferencesBackend.sharedPreferences,
  androidFileName: 'settings',
));
await PreferencesAsync().copyFrom(previous, completionKey: '_settings_copied_v1');
```

### 在 DevTools 中编辑

在 Flutter DevTools 的 **Extensions** 中启用 **base_kit**。应用打开存储库后，面板会按 isolate 列出可选的库。可以查看值的类型、新增或修改键值、删除键。已有缓存通过 `reloadCache()` 读取改动。

## 打开链接

```dart
final opened = await launchUrl(
  Uri.https('abandoft.com'),
  mode: LaunchMode.externalApplication,
);
```

`launchUrl` 和 `canLaunchUrl` 接受 `Uri`。已有 URL 字符串可直接传给 `launchUrlString` 和 `canLaunchUrlString`。

### 打开方式

| `LaunchMode` | 行为 |
| --- | --- |
| `platformDefault` | 由平台选择打开方式。在 Android 上，关闭 JavaScript 或 DOM 存储时会使用 WebView 打开网页 |
| `inAppWebView` | 在应用内打开网页，可设置请求头、JavaScript 和 DOM 存储 |
| `inAppBrowserView` | 在 Android 上优先使用 Custom Tabs，在 iOS 上使用 Safari。HarmonyOS 回落到 ArkWeb |
| `externalApplication` | 使用系统关联的应用 |
| `externalNonBrowserApplication` | 请求使用非浏览器应用，例如处理 App Link 或 Universal Link 的应用 |

两种应用内模式仅接受 HTTP 和 HTTPS。可用 `supportsLaunchMode(mode)` 查询原生支持情况。

- **Android**　Custom Tabs 不可用或无法携带请求头时，会回退到 WebView。需要确保 JavaScript 或 DOM 存储设置生效时，选择 `inAppWebView`。
- **iOS**　内嵌网页默认使用 Safari。在 `inAppWebView` 模式下，指定请求头、关闭 JavaScript 或关闭 DOM 存储时会使用 WKWebView。
- **标题和关闭**　用 `BrowserConfiguration(showTitle: true)` 请求显示标题。若 `supportsCloseForLaunchMode(mode)` 返回 `true`，可用 `closeInAppWebView()` 关闭视图。
- **浏览器窗口**　Web 通过 `webOnlyWindowName` 指定目标窗口。在点击回调中打开链接可避免弹窗被拦截。`true` 表示已向浏览器发出请求。

### 链接控件与应用内路由

把 `followLink` 传给控件的点击回调。相对 URI 可进入 Flutter 路由，`LinkTarget.blank` 在 Web 上打开新标签页。`uri: null` 会禁用链接。

```dart
Link(
  uri: Uri.parse('/projects'),
  builder: (context, followLink) => TextButton(
    onPressed: followLink,
    child: const Text('查看项目'),
  ),
)
```

### 查询自定义协议

`mailto:`、`tel:` 或自定义协议需要已安装的应用处理。`canLaunchUrl` 的查询结果还取决于系统可见性。

在 Android 上，找不到处理链接的应用时，`launchUrl` 会抛出错误码为 `ACTIVITY_NOT_FOUND` 的 `PlatformException`。

| 平台 | 宿主应用配置 |
| --- | --- |
| Android | 在 `AndroidManifest.xml` 的 `<queries>` 中声明要查询的 intent |
| iOS | 在 `Info.plist` 的 `LSApplicationQueriesSchemes` 中声明 scheme |
| HarmonyOS | 在 entry 模块的 `module.json5` 中配置 `querySchemes` |
