import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

import 'platform.dart';
import 'preference_value.dart';

part 'preferences_inspector.dart';

/// Android storage engines available to [PreferencesAsync].
enum AndroidPreferencesBackend {
  /// Jetpack Preferences DataStore, the default for new stores.
  dataStore,

  /// Android's SharedPreferences XML store. Use it to share an existing file.
  sharedPreferences,
}

/// Selects the backing store and the keys visible through [PreferencesAsync].
class PreferencesOptions {
  /// Uses each platform's default store unless a name or backend is supplied.
  const PreferencesOptions({
    this.androidBackend = AndroidPreferencesBackend.dataStore,
    this.androidFileName,
    this.appleSuiteName,
    this.desktopFileName,
    this.storeName,
    this.keyPrefix,
  });

  /// The storage engine used on Android. Defaults to Preferences DataStore.
  final AndroidPreferencesBackend androidBackend;

  /// The Android store's base name, without `.preferences_pb` or `.xml`.
  /// Takes precedence over [storeName] on Android.
  final String? androidFileName;

  /// An App Group identifier on iOS, or a UserDefaults suite name on macOS.
  /// Takes precedence over [storeName].
  final String? appleSuiteName;

  /// The name before `.json` in the application support directory on Linux and Windows.
  /// Takes precedence over [storeName] on those platforms.
  final String? desktopFileName;

  /// An independent store. On iOS its private UserDefaults suite is
  /// `com.abandoft.base_kit.<bundle identifier>.<storeName>`.
  /// Platform-specific names take precedence when set.
  final String? storeName;

  /// Prefix added to stored keys. Pass unprefixed keys to reads and writes.
  ///
  /// On the web, setting this explicitly without [storeName] also makes the
  /// prefixed JSON entries accessible to scripts through `localStorage`.
  final String? keyPrefix;

  Map<String, Object?> get _arguments => {
    'backend': androidBackend.name,
    'fileName': androidFileName ?? storeName,
    'suite': ?appleSuiteName,
    'desktopFileName': ?desktopFileName,
    'storeName': ?storeName,
    'keyPrefix': ?keyPrefix,
  };
}

/// Reads settings from the backing store on every call.
///
/// Stores booleans, integers, doubles, strings, and ordered lists of strings.
/// Typed getters return `null` for missing keys. Instances opened with the
/// same [options] share their persistent values.
class PreferencesAsync {
  /// Opens the store identified by [options]. Reads and writes are asynchronous.
  PreferencesAsync({this.options = const PreferencesOptions()})
    : _memory = null {
    final suite = options.appleSuiteName;
    if (!kIsWeb &&
        defaultTargetPlatform == TargetPlatform.iOS &&
        suite != null &&
        (!suite.startsWith('group.') || suite == 'group.')) {
      throw ArgumentError.value(
        suite,
        'appleSuiteName',
        'Expected an iOS App Group identifier such as group.com.example.shared',
      );
    }
    final name = options.storeName;
    if (name != null &&
        (name.trim().isEmpty ||
            name == '.' ||
            name == '..' ||
            name.contains(RegExp(r'[/\\\x00]')))) {
      throw ArgumentError.value(
        name,
        'storeName',
        'Expected a store name without path separators',
      );
    }
    final file = options.desktopFileName ?? name;
    if (file != null &&
        (file.isEmpty ||
            file.endsWith('.') ||
            file.endsWith(' ') ||
            file.contains(RegExp(r'[<>:"/\\|?*\x00-\x1f]')) ||
            RegExp(
              r'^(con|prn|aux|nul|com[1-9]|lpt[1-9])(\.|$)',
              caseSensitive: false,
            ).hasMatch(file))) {
      throw ArgumentError.value(
        file,
        options.desktopFileName == null ? 'storeName' : 'desktopFileName',
        'Expected a portable file name',
      );
    }
    if (kDebugMode) _PreferencesInspector.track(this);
  }

  /// Creates an isolated in-memory store seeded with a copy of [values].
  /// Each call creates a fresh store, useful for tests.
  PreferencesAsync.memory([Map<String, Object> values = const {}])
    : options = const PreferencesOptions(),
      _memory = values.map(
        (key, value) => MapEntry(key, encodePreference(value)),
      );

  /// The backing store and key prefix used by this instance.
  final PreferencesOptions options;
  final Map<String, String>? _memory;
  static final _copies = <(Object, String), Future<bool>>{};

  String get _prefix => options.keyPrefix ?? '';
  List<String>? _keys(Set<String>? keys) =>
      keys?.map((key) => '$_prefix$key').toList();

  Future<Map<String, String>> _readWire(
    Set<String>? allowList, {
    bool lookup = false,
  }) async {
    final values =
        _memory ??
        (await platformCall('preferences.read', {
                  ...options._arguments,
                  'keys': _keys(allowList),
                  if (lookup) 'lookup': true,
                })
                as Map)
            .cast<String, String>();
    final result = <String, String>{};
    for (final entry in values.entries) {
      if (!entry.key.startsWith(_prefix)) continue;
      final key = entry.key.substring(_prefix.length);
      if (allowList == null || allowList.contains(key)) {
        result[key] = entry.value;
      }
    }
    return result;
  }

  /// Returns a snapshot of the stored settings, limited to [allowList] if given.
  /// Keys in the result omit the configured prefix.
  Future<Map<String, Object>> getAll({Set<String>? allowList}) async =>
      (await _readWire(
        allowList,
      )).map((k, v) => MapEntry(k, decodePreference(v)));

  /// Returns stored key names in this scope, optionally limited to [allowList].
  Future<Set<String>> getKeys({Set<String>? allowList}) async =>
      (await _readWire(allowList)).keys.toSet();

  /// Whether this store contains a saved setting named [key].
  Future<bool> containsKey(String key) async =>
      (await _readWire({key})).containsKey(key);

  Future<T?> _get<T>(String key) async {
    final value = (await _readWire({key}, lookup: true))[key];
    return value == null ? null : decodePreference(value) as T;
  }

  /// Reads the boolean at [key], or `null` if it is missing.
  Future<bool?> getBool(String key) => _get<bool>(key);

  /// Reads the integer at [key], or `null` if it is missing.
  Future<int?> getInt(String key) => _get<int>(key);

  /// Reads the double at [key], or `null` if it is missing.
  Future<double?> getDouble(String key) => _get<double>(key);

  /// Reads the string at [key], or `null` if it is missing.
  Future<String?> getString(String key) => _get<String>(key);

  /// Returns a writable copy of the string list at [key], or `null` if missing.
  /// Call [setStringList] to save changes to the returned list.
  Future<List<String>?> getStringList(String key) => _get<List<String>>(key);

  Future<void> _write(String key, Object value, {bool asDouble = false}) =>
      _writeWire(key, encodePreference(value, asDouble: asDouble));

  Future<void> _writeWire(String key, String encoded) async {
    final physicalKey = '$_prefix$key';
    if (_memory case final memory?) {
      memory[physicalKey] = encoded;
      return;
    }
    await platformCall('preferences.write', {
      ...options._arguments,
      'key': physicalKey,
      'value': encoded,
    });
  }

  /// Stores a boolean at [key], replacing any previous value.
  Future<void> setBool(String key, bool value) => _write(key, value);

  /// Stores an integer at [key], replacing any previous value.
  Future<void> setInt(String key, int value) => _write(key, value);

  /// Stores a double at [key], including negative zero and non-finite values.
  Future<void> setDouble(String key, double value) =>
      _write(key, value, asDouble: true);

  /// Stores a string at [key], replacing any previous value.
  Future<void> setString(String key, String value) => _write(key, value);

  /// Stores a copy of [value] at [key], preserving order and duplicate strings.
  Future<void> setStringList(String key, List<String> value) =>
      _write(key, value);

  /// Removes [key] from this store. A missing key needs no action.
  Future<void> remove(String key) => clear(allowList: {key});

  /// Copies a snapshot from [source], optionally limited to [allowList].
  ///
  /// Copied values replace existing values under the same keys. Reserve
  /// [completionKey] in the destination. Returns `true` after saving that
  /// marker, or `false` if a copy was already marked complete. A failed copy
  /// can be retried with the same marker.
  Future<bool> copyFrom(
    PreferencesAsync source, {
    required String completionKey,
    Set<String>? allowList,
  }) async {
    if (completionKey.isEmpty) {
      throw ArgumentError.value(completionKey, 'completionKey');
    }
    final scope = (
      _memory == null ? jsonEncode(options._arguments) : this,
      completionKey,
    );
    final pending = _copies[scope];
    if (pending != null) {
      await pending;
      return false;
    }
    final copy = _copyOnce(source, completionKey, allowList);
    _copies[scope] = copy;
    try {
      return await copy;
    } finally {
      _copies.remove(scope);
    }
  }

  Future<bool> _copyOnce(
    PreferencesAsync source,
    String completionKey,
    Set<String>? allowList,
  ) async {
    if (await containsKey(completionKey)) return false;
    final entries = await source._readWire(allowList);
    for (final entry in entries.entries) {
      if (entry.key != completionKey) await _writeWire(entry.key, entry.value);
    }
    await setBool(completionKey, true);
    return true;
  }

  /// Removes settings in this store's scope. Supply [allowList] to remove
  /// only those keys. An empty set leaves every setting in place.
  Future<void> clear({Set<String>? allowList}) async {
    if (_memory case final memory?) {
      memory.removeWhere(
        (key, _) =>
            key.startsWith(_prefix) &&
            (allowList == null ||
                allowList.contains(key.substring(_prefix.length))),
      );
      return;
    }
    await platformCall('preferences.clear', {
      ...options._arguments,
      'keys': _keys(allowList),
    });
  }
}

// A null key clears the cache. A null value removes a single key.
class _CacheEdit {
  _CacheEdit(this.key, this.value);
  final String? key;
  final Object? value;
  late Map<String, Object?> _previous;

  void apply(Map<String, Object?> cache) {
    final name = key;
    if (name == null) {
      _previous = Map.of(cache);
      cache.clear();
      return;
    }
    _previous = {if (cache.containsKey(name)) name: cache[name]};
    if (value == null) {
      cache.remove(name);
    } else {
      cache[name] = value;
    }
  }

  void undo(Map<String, Object?> cache) {
    final name = key;
    if (name == null) {
      for (final entry in _previous.entries) {
        cache.putIfAbsent(entry.key, () => entry.value);
      }
    } else if (identical(cache[name], value) &&
        (value != null || !cache.containsKey(name))) {
      cache.remove(name);
      cache.addAll(_previous);
    }
  }
}

/// A local cache with synchronous reads. Call [reloadCache] to pick up changes
/// made through another instance or isolate.
///
/// Writes update the cache immediately and reach the store in call order.
/// A failed write rolls back its cache change and completes with the error.
/// A cache opened with an allow-list rejects access to other keys with
/// [ArgumentError].
class PreferencesWithCache {
  PreferencesWithCache._(this._store, this._allowed, this._values);
  final PreferencesAsync _store;
  final Set<String>? _allowed;
  final Map<String, Object?> _values;
  final _pending = <_CacheEdit>[];
  Future<void> _tail = Future<void>.value();

  static Future<PreferencesWithCache>? _shared;
  static PreferencesAsync? _defaultStore;

  /// The default cache shared within the current isolate.
  static Future<PreferencesWithCache> get instance =>
      _shared ??= open(store: _defaultStore).catchError((Object error) {
        _shared = null;
        throw error;
      });

  /// Opens a separate cache over [store], optionally restricted to [allowList].
  /// Supply a mutable [cache] to use it as the backing map. Direct edits to
  /// that map stay in memory. Use the setters to save edits to [store].
  static Future<PreferencesWithCache> open({
    PreferencesAsync? store,
    Set<String>? allowList,
    Map<String, Object?>? cache,
  }) async {
    final source = store ?? PreferencesAsync();
    final keys = allowList == null ? null : Set<String>.unmodifiable(allowList);
    final preferences = PreferencesWithCache._(
      source,
      keys,
      cache ?? <String, Object?>{},
    );
    await preferences.reloadCache();
    return preferences;
  }

  /// Makes subsequent [instance] calls use an in-memory store seeded with [values].
  @visibleForTesting
  static void useMemory([Map<String, Object> values = const {}]) {
    _defaultStore = PreferencesAsync.memory(values);
    _shared = null;
  }

  /// Discards the shared test cache so the next [instance] opens platform storage.
  @visibleForTesting
  static void resetForTesting() {
    _defaultStore = null;
    _shared = null;
  }

  void _check(String key) {
    if (_allowed?.contains(key) == false) {
      throw ArgumentError.value(key, 'key', 'Outside the cache allow-list');
    }
  }

  /// A snapshot of the keys in the cache.
  Set<String> get keys => _values.keys.toSet();

  /// Whether [key] is present in this cache.
  bool containsKey(String key) {
    _check(key);
    return _values.containsKey(key);
  }

  /// Returns the cached value at [key], or `null` if missing.
  /// For a list, returns a copy that can be edited independently.
  Object? get(String key) {
    _check(key);
    final value = _values[key];
    return value is List ? value.toList() : value;
  }

  /// Returns the cached boolean at [key], or `null` if missing.
  bool? getBool(String key) => get(key) as bool?;

  /// Returns the cached integer at [key], or `null` if missing.
  int? getInt(String key) => get(key) as int?;

  /// Returns the cached double at [key], or `null` if missing.
  double? getDouble(String key) => get(key) as double?;

  /// Returns the cached string at [key], or `null` if missing.
  String? getString(String key) => get(key) as String?;

  /// Returns a writable copy of the cached string list, or `null` if missing.
  /// Call [setStringList] to persist edits.
  List<String>? getStringList(String key) {
    _check(key);
    return (_values[key] as List<Object?>?)?.cast<String>().toList();
  }

  Future<void> _enqueue(Future<void> Function() task) {
    final next = _tail.then((_) => task());
    _tail = next.catchError((Object _) {});
    return next;
  }

  Future<void> _change(_CacheEdit edit, Future<void> Function() persist) async {
    if (edit.key case final key?) _check(key);
    edit.apply(_values);
    _pending.add(edit);
    return _enqueue(() async {
      try {
        await persist();
      } catch (_) {
        // Reapply later edits so their rollback values also reflect the failure.
        for (final current in _pending.reversed) {
          current.undo(_values);
        }
        _pending.remove(edit);
        for (final current in _pending) {
          current.apply(_values);
        }
        rethrow;
      }
      _pending.remove(edit);
    });
  }

  Future<void> _set<T extends Object>(
    String key,
    T value,
    Future<void> Function(String, T) write,
  ) => _change(_CacheEdit(key, value), () => write(key, value));

  /// Updates the cached boolean at [key] and saves it to the store.
  Future<void> setBool(String key, bool value) =>
      _set(key, value, _store.setBool);

  /// Updates the cached integer at [key] and saves it to the store.
  Future<void> setInt(String key, int value) => _set(key, value, _store.setInt);

  /// Updates the cached double at [key] and saves it to the store.
  Future<void> setDouble(String key, double value) =>
      _set(key, value, _store.setDouble);

  /// Updates the cached string at [key] and saves it to the store.
  Future<void> setString(String key, String value) =>
      _set(key, value, _store.setString);

  /// Caches and saves a copy of [value], preserving order and duplicates.
  Future<void> setStringList(String key, List<String> value) async =>
      _set(key, List<String>.unmodifiable(value), _store.setStringList);

  /// Removes [key] from both the cache and the backing store.
  Future<void> remove(String key) =>
      _change(_CacheEdit(key, null), () => _store.remove(key));

  /// Clears the cache and removes its allowed keys from the backing store.
  /// Without an allow-list, clears the store's entire scope.
  Future<void> clear() =>
      _change(_CacheEdit(null, null), () => _store.clear(allowList: _allowed));

  /// Refreshes the cache from the store and preserves any writes queued after the refresh.
  Future<void> reloadCache() => _enqueue(() async {
    final stored = await _store.getAll(allowList: _allowed);
    _values
      ..clear()
      ..addAll(stored);
    for (final edit in _pending) {
      edit.apply(_values);
    }
  });
}
