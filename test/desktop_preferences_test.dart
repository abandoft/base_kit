@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:base_kit/base_kit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.abandoft.base_kit');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory support;

  setUp(() async {
    support = await Directory.systemTemp.createTemp('base_kit-prefs-');
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, startsWith('preferences.'));
      return [support.path];
    });
  });

  tearDown(() async {
    messenger.setMockMethodCallHandler(channel, null);
    await support.delete(recursive: true);
  });

  test(
    'reads existing desktop JSON and preserves unrelated data on write',
    () async {
      final file = File.fromUri(support.uri.resolve('shared_preferences.json'));
      await file.writeAsString(
        '{"visits":9223372036854775807,"scale":2.0,"recent":["二","二"],"foreign":{"x":1}}',
      );
      final store = PreferencesAsync();
      expect(await store.getInt('visits'), int.parse('9223372036854775807'));
      expect(await store.getDouble('scale'), 2.0);
      expect(await store.getStringList('recent'), ['二', '二']);
      expect(await store.containsKey('foreign'), isFalse);
      await store.setBool('dark', true);
      await store.setDouble('offset', -0.0);
      await store.setDouble('limit', double.infinity);
      expect(await store.getDouble('limit'), double.infinity);
      expect((await store.getDouble('offset'))!.isNegative, isTrue);
      final data = jsonDecode(await file.readAsString()) as Map;
      expect(data['dark'], isTrue);
      expect(data['scale'], isA<double>());
      expect(data['recent'], ['二', '二']);
      expect(data['foreign'], {'x': 1});
      await store.clear();
      expect(jsonDecode(await file.readAsString()), {
        'foreign': {'x': 1},
      });
      await file.writeAsString('{"visits":3}');
      expect(await store.getInt('visits'), 3);
    },
  );

  test(
    'named JSON files serialize concurrent updates and reload before clearing',
    () async {
      final named = PreferencesAsync(
        options: const PreferencesOptions(
          storeName: 'two # %',
          keyPrefix: 'ui.',
        ),
      );
      final same = PreferencesAsync(
        options: const PreferencesOptions(
          storeName: 'ignored',
          desktopFileName: 'two # %',
        ),
      );
      await Future.wait([
        for (var i = 0; i < 16; i++) named.setInt('$i', i),
        same.setString('theme', 'dark'),
      ]);
      final file = File('${support.path}/two # %.json');
      expect((jsonDecode(await file.readAsString()) as Map).length, 17);
      await named.clear(allowList: {});
      expect(await named.getKeys(), hasLength(16));
      await named.clear();
      expect(await same.getAll(), {'theme': 'dark'});
      expect(await PreferencesAsync().getKeys(), isEmpty);
    },
  );

  test('a malformed settings file survives a failed write', () async {
    final file = File.fromUri(support.uri.resolve('shared_preferences.json'));
    for (final invalid in ['{broken', '[]']) {
      await file.writeAsString(invalid);
      await expectLater(
        PreferencesAsync().setInt('key', 1),
        throwsFormatException,
      );
      expect(await file.readAsString(), invalid);
    }
  });
}
