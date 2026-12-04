import 'dart:async';

import 'package:base_kit/base_kit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'cached writes report excluded keys through the returned Future',
    () async {
      final store = _RecordingStore();
      final cache = await PreferencesWithCache.open(
        store: store,
        allowList: {'theme'},
      );
      final writes = <Future<void> Function()>[
        () => cache.setBool('other', true),
        () => cache.setInt('other', 1),
        () => cache.setDouble('other', 1.5),
        () => cache.setString('other', 'value'),
        () => cache.setStringList('other', ['one']),
        () => cache.remove('other'),
      ];
      for (final write in writes) {
        final result = write();
        await expectLater(result, throwsArgumentError);
      }
      expect(cache.keys, isEmpty);
      expect(store.methods, isEmpty);
      expect(() => cache.getString('other'), throwsArgumentError);
    },
  );

  test('cached writes call each typed setter on the supplied store', () async {
    final store = _RecordingStore();
    final cache = await PreferencesWithCache.open(store: store);
    final items = ['one', 'one'];
    final writes = [
      cache.setBool('enabled', true),
      cache.setInt('count', 42),
      cache.setDouble('scale', 42.0),
      cache.setString('theme', 'dark'),
      cache.setStringList('items', items),
    ];
    items.clear();
    expect(cache.getStringList('items'), ['one', 'one']);
    expect(cache.keys, {'enabled', 'count', 'scale', 'theme', 'items'});
    await Future.wait(writes);
    expect(store.methods, [
      'setBool',
      'setInt',
      'setDouble',
      'setString',
      'setStringList',
    ]);
    expect(await store.getAll(), {
      'enabled': true,
      'count': 42,
      'scale': 42.0,
      'theme': 'dark',
      'items': ['one', 'one'],
    });
  });

  test(
    'a write queued by a custom setter waits even if that setter fails',
    () async {
      final started = Completer<void>();
      final release = Completer<void>();
      late final PreferencesWithCache cache;
      late final Future<void> second;
      final store = _RecordingStore(
        onSetString: (value) async {
          if (value == 'first') {
            second = cache.setString('theme', 'second');
            started.complete();
            await release.future;
            throw StateError('Write rejected');
          }
        },
      );
      cache = await PreferencesWithCache.open(store: store);
      final first = expectLater(
        cache.setString('theme', 'first'),
        throwsStateError,
      );
      await started.future;
      expect(store.methods, ['setString']);
      expect(cache.getString('theme'), 'second');
      release.complete();
      await first;
      await second;
      expect(store.methods, ['setString', 'setString']);
      expect(await store.getString('theme'), 'second');
      expect(cache.getString('theme'), 'second');
    },
  );

  test('the default cache is shared and its keys are a snapshot', () async {
    PreferencesWithCache.useMemory({'first': 1});
    addTearDown(PreferencesWithCache.resetForTesting);
    final cache = await PreferencesWithCache.instance;
    final keys = cache.keys;
    await cache.setInt('second', 2);
    expect(await PreferencesWithCache.instance, same(cache));
    expect(keys, {'first'});
    expect(cache.keys, {'first', 'second'});
  });
}

class _RecordingStore extends PreferencesAsync {
  _RecordingStore({this.onSetString}) : super.memory();

  final methods = <String>[];
  final Future<void> Function(String value)? onSetString;

  @override
  Future<void> setBool(String key, bool value) {
    methods.add('setBool');
    return super.setBool(key, value);
  }

  @override
  Future<void> setInt(String key, int value) {
    methods.add('setInt');
    return super.setInt(key, value);
  }

  @override
  Future<void> setDouble(String key, double value) {
    methods.add('setDouble');
    return super.setDouble(key, value);
  }

  @override
  Future<void> setString(String key, String value) async {
    methods.add('setString');
    await onSetString?.call(value);
    await super.setString(key, value);
  }

  @override
  Future<void> setStringList(String key, List<String> value) {
    methods.add('setStringList');
    return super.setStringList(key, value);
  }
}
