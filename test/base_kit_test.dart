import 'dart:async';
import 'dart:io' show Directory;

import 'package:base_kit/base_kit.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.abandoft.base_kit');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  test(
    'typed preferences round-trip through a fresh cache and a filtered clear',
    () async {
      final store = PreferencesAsync.memory();
      await store.setInt('count', 42);
      await store.setDouble('number', 42.0);
      await store.setDouble('limit', double.infinity);
      await store.setBool('enabled', true);
      await store.setString('text', 'l["文档"]');
      final list = ['one', 'one', '二'];
      await store.setStringList('items', list);
      list.clear();
      expect(await store.getStringList('items'), ['one', 'one', '二']);
      expect(await store.getDouble('limit'), double.infinity);
      expect(await store.getBool('enabled'), true);
      expect(await store.getString('text'), 'l["文档"]');
      expect(await store.getKeys(allowList: {}), isEmpty);
      final cache = await PreferencesWithCache.open(
        store: store,
        allowList: {'count', 'number'},
      );
      expect(cache.getInt('count'), 42);
      expect(cache.getDouble('number'), 42.0);
      expect(() => cache.getString('text'), throwsArgumentError);
      await store.setInt('count', 7);
      expect(cache.getInt('count'), 42);
      await cache.reloadCache();
      expect(cache.getInt('count'), 7);
      await cache.clear();
      expect(await store.getKeys(), {'enabled', 'limit', 'text', 'items'});
    },
  );

  test('string list getters return writable copies', () async {
    final store = PreferencesAsync.memory({
      'recent': <String>['first'],
    });
    final cache = await PreferencesWithCache.open(store: store);
    (await store.getStringList('recent'))!.add('async');
    cache.getStringList('recent')!.add('cached');
    (cache.get('recent') as List<String>).clear();
    expect(cache.getStringList('recent'), ['first']);
    expect(await store.getStringList('recent'), ['first']);
    final changes = cache.getStringList('recent')!..add('second');
    await cache.setStringList('recent', changes);
    changes.clear();
    expect(await store.getStringList('recent'), ['first', 'second']);
  });

  test('a failed cached write does not erase a later edit', () async {
    final blocked = Completer<void>();
    final persisted = <String, String>{};
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'preferences.read') return persisted;
      if (call.arguments['value'] == 'sfirst') {
        await blocked.future;
        throw PlatformException(code: 'disk');
      }
      persisted[call.arguments['key'] as String] =
          call.arguments['value'] as String;
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final values = <String, Object?>{};
    final prefs = await PreferencesWithCache.open(cache: values);
    final failure = expectLater(
      prefs.setString('key', 'first'),
      throwsA(isA<PlatformException>()),
    );
    final later = prefs.setString('key', 'second');
    expect(prefs.getString('key'), 'second');
    values['local'] = 'keep';
    blocked.complete();
    await failure;
    await later;
    expect(values, {'key': 'second', 'local': 'keep'});
    await prefs.reloadCache();
    expect(values, {'key': 'second'});
  }, skip: kIsWeb);

  test('a supplied cache stays live through edits, clear and reload', () async {
    final store = PreferencesAsync.memory({'theme': 'dark', 'private': true});
    final values = <String, Object?>{'stale': true};
    final prefs = await PreferencesWithCache.open(
      store: store,
      allowList: {'theme', 'recent'},
      cache: values,
    );
    expect(values, {'theme': 'dark'});
    final write = prefs.setString('theme', 'light');
    expect(values['theme'], 'light');
    values['recent'] = <Object?>['one'];
    await write;
    expect(prefs.getStringList('recent')!..add('two'), ['one', 'two']);
    expect(values['recent'], ['one']);
    expect(await store.containsKey('recent'), isFalse);
    await prefs.remove('theme');
    expect(values.containsKey('theme'), isFalse);
    await store.setString('theme', 'system');
    await prefs.reloadCache();
    expect(values, {'theme': 'system'});
    await prefs.clear();
    expect(values, isEmpty);
    expect(await store.getKeys(), {'private'});
  });

  test('unsuccessful queued edits restore the supplied cache', () async {
    final blocked = Completer<void>();
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'preferences.read') return {'key': 'soriginal'};
      await blocked.future;
      throw PlatformException(code: 'disk');
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final values = <String, Object?>{};
    final prefs = await PreferencesWithCache.open(cache: values);
    values['empty'] = null;
    final failed = throwsA(isA<PlatformException>());
    final writes = [
      expectLater(prefs.remove('empty'), failed),
      expectLater(prefs.setString('key', 'first'), failed),
      expectLater(prefs.clear(), failed),
      expectLater(prefs.setString('key', 'last'), failed),
    ];
    values['local'] = true;
    expect(prefs.getString('key'), 'last');
    blocked.complete();
    await Future.wait(writes);
    expect(values, {'key': 'original', 'empty': null, 'local': true});
  }, skip: kIsWeb);

  test('directory and launch options reach the native channel', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'paths') {
        if (call.arguments['kind'] == 'library') {
          throw PlatformException(code: 'unsupported');
        }
        return ['/volume/a', '/volume/b'];
      }
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    expect(
      (await getExternalStorageDirectories(
        type: StorageDirectory.dcim,
      ))!.map((d) => d.path),
      ['/volume/a', '/volume/b'],
    );
    expect(calls.last.arguments, {'kind': 'external', 'type': 'dcim'});
    await expectLater(getLibraryDirectory(), throwsUnsupportedError);
    expect(
      await launchUrl(
        Uri.https('example.org'),
        mode: LaunchMode.inAppWebView,
        webViewConfiguration: const WebViewConfiguration(
          enableJavaScript: false,
          enableDomStorage: false,
          headers: {'X-Test': '1'},
        ),
      ),
      true,
    );
    expect(calls.last.arguments, containsPair('javaScript', false));
    expect(calls.last.arguments, containsPair('domStorage', false));
    expect(calls.last.arguments, containsPair('headers', {'X-Test': '1'}));
  }, skip: kIsWeb);

  test(
    'in-app launch errors identify the argument passed to each API',
    () async {
      final uri = Uri.parse('tel:123');
      final text = uri.toString();
      Matcher invalidUrl(Object value, String name) => throwsA(
        isA<ArgumentError>()
            .having((error) => error.invalidValue, 'invalidValue', same(value))
            .having((error) => error.name, 'name', name)
            .having(
              (error) => error.message,
              'message',
              'To use an in-app web view, you must provide an http(s) URL.',
            ),
      );
      for (final mode in [
        LaunchMode.inAppWebView,
        LaunchMode.inAppBrowserView,
      ]) {
        await expectLater(launchUrl(uri, mode: mode), invalidUrl(uri, 'url'));
        await expectLater(
          launchUrlString(text, mode: mode),
          invalidUrl(text, 'urlString'),
        );
      }
    },
  );

  test(
    'primary external storage and Windows Known Folders have distinct queries',
    () async {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return <String>[];
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      expect(await getExternalStorageDirectory(), isNull);
      expect(calls.last.arguments['kind'], 'externalRoot');
      const downloads = '374DE290-123F-4565-9164-39C4925E467B';
      for (final id in [downloads, WindowsKnownFolder.Downloads]) {
        expect(await getWindowsKnownFolder(id), isNull);
        expect(calls.last.arguments, {
          'kind': 'knownFolder',
          'type': null,
          'folderId': '{$downloads}',
        });
      }
      await expectLater(
        getWindowsKnownFolder('Downloads'),
        throwsArgumentError,
      );
      expect(calls, hasLength(3));
    },
    skip: kIsWeb,
  );

  test(
    'missing required directories identify the directory in the error',
    () async {
      messenger.setMockMethodCallHandler(channel, (_) async => <String>[]);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final directories = {
        getTemporaryDirectory: 'temporary',
        getApplicationSupportDirectory: 'application support',
        getApplicationDocumentsDirectory: 'application documents',
        getApplicationCacheDirectory: 'application cache',
        getLibraryDirectory: 'library',
      };
      for (final entry in directories.entries) {
        await expectLater(
          entry.key(),
          throwsA(
            isA<MissingPlatformDirectoryException>().having(
              (error) => error.message,
              'message',
              'Unable to get ${entry.value} directory',
            ),
          ),
        );
      }
    },
    skip: kIsWeb,
  );

  test(
    'browser directory queries retain their native signatures and fail',
    () async {
      final required = <Future<Directory> Function()>[
        getTemporaryDirectory,
        getApplicationSupportDirectory,
        getApplicationDocumentsDirectory,
        getApplicationCacheDirectory,
        getLibraryDirectory,
      ];
      final optional = <Future<Directory?> Function()>[
        getDownloadsDirectory,
        getExternalStorageDirectory,
        () => getApplicationGroupDirectory('group.com.example.shared'),
        () => getWindowsKnownFolder(WindowsKnownFolder.Downloads),
      ];
      final volumes = <Future<List<Directory>?> Function()>[
        getExternalCacheDirectories,
        () => getExternalStorageDirectories(type: StorageDirectory.dcim),
      ];
      for (final query in [...required, ...optional, ...volumes]) {
        await expectLater(query(), throwsUnsupportedError);
      }
      await expectLater(
        getWindowsKnownFolder('Downloads'),
        throwsArgumentError,
      );
    },
    skip: !kIsWeb,
  );

  test('concurrent copies with the same completion key write once', () async {
    final destination = PreferencesAsync.memory();
    final outcomes = await Future.wait([
      destination.copyFrom(
        PreferencesAsync.memory({'v': 1}),
        completionKey: 'copied',
      ),
      destination.copyFrom(
        PreferencesAsync.memory({'v': 2}),
        completionKey: 'copied',
      ),
    ]);
    expect(outcomes, [true, false]);
    expect(await destination.getInt('v'), 1);
  });

  test(
    'an existing completion key skips copying regardless of its value',
    () async {
      final source = PreferencesAsync.memory({'theme': 'new'});
      for (final marker in <Object>[false, 'copied', 0]) {
        final destination = PreferencesAsync.memory({
          'done': marker,
          'theme': 'old',
        });
        expect(
          await destination.copyFrom(source, completionKey: 'done'),
          isFalse,
        );
        expect(await destination.getAll(), {'done': marker, 'theme': 'old'});
      }
    },
  );

  test('App Group validation applies only to explicit iOS suites', () async {
    final platform = debugDefaultTargetPlatformOverride;
    addTearDown(() => debugDefaultTargetPlatformOverride = platform);
    final calls = <Map<dynamic, dynamic>>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.arguments as Map);
      return <String, String>{};
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    for (final name in ['', 'settings', 'group.']) {
      expect(
        () =>
            PreferencesAsync(options: PreferencesOptions(appleSuiteName: name)),
        throwsArgumentError,
      );
    }
    await PreferencesAsync(
      options: const PreferencesOptions(storeName: 'group.private'),
    ).getKeys();
    expect(calls.last['storeName'], 'group.private');
    expect(calls.last['suite'], isNull);
    await PreferencesAsync(
      options: const PreferencesOptions(
        appleSuiteName: 'group.com.example.shared',
      ),
    ).getKeys();
    expect(calls.last['suite'], 'group.com.example.shared');

    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    await PreferencesAsync(
      options: const PreferencesOptions(appleSuiteName: 'settings'),
    ).getKeys();
    expect(calls.last['suite'], 'settings');
  }, skip: kIsWeb);

  test('named stores reject directory paths', () {
    for (final name in ['', '  ', '.', '..', 'a/b', r'a\b', 'a\u0000b']) {
      expect(
        () => PreferencesAsync(options: PreferencesOptions(storeName: name)),
        throwsArgumentError,
      );
    }
    for (final name in ['', 'a/b', r'a\b', 'a:b', 'nul.ini', '..', 'notes.']) {
      expect(
        () => PreferencesAsync(
          options: PreferencesOptions(desktopFileName: name),
        ),
        throwsArgumentError,
      );
    }
  });

  test('copyFrom preserves types, filters keys and runs once', () async {
    final source = PreferencesAsync.memory({'keep': 'new', 'omit': true});
    await source.setDouble('number', -0.0);
    await source.setStringList('list', ['二', '二', 'one']);
    final destination = PreferencesAsync.memory({
      'unrelated': 3,
      'keep': 'old',
    });
    expect(
      await destination.copyFrom(
        source,
        completionKey: '_done',
        allowList: {'number', 'list', 'keep'},
      ),
      isTrue,
    );
    expect((await destination.getDouble('number'))!.isNegative, isTrue);
    expect(await destination.getStringList('list'), ['二', '二', 'one']);
    expect(await destination.getKeys(), {
      'number',
      'list',
      'keep',
      'unrelated',
      '_done',
    });
    await source.setString('keep', 'later');
    expect(await destination.copyFrom(source, completionKey: '_done'), isFalse);
    expect(await destination.getString('keep'), 'new');
  });

  test(
    'a failed copy can be retried without a premature completion flag',
    () async {
      final saved = <String, String>{};
      var fail = true;
      messenger.setMockMethodCallHandler(channel, (call) async {
        final args = call.arguments as Map;
        expect(args['fileName'], 'android.settings');
        expect(args['suite'], 'group.settings');
        expect(args['storeName'], 'settings');
        expect(args['desktopFileName'], 'settings.db');
        expect(args['keyPrefix'], 'app.');
        if (call.method == 'preferences.read') return saved;
        if (fail && args['key'] == 'app.b') {
          throw PlatformException(code: 'disk');
        }
        saved[args['key'] as String] = args['value'] as String;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final source = PreferencesAsync.memory({'a': 1, 'b': 2});
      final destination = PreferencesAsync(
        options: const PreferencesOptions(
          storeName: 'settings',
          androidFileName: 'android.settings',
          appleSuiteName: 'group.settings',
          desktopFileName: 'settings.db',
          keyPrefix: 'app.',
        ),
      );
      await expectLater(
        destination.copyFrom(source, completionKey: 'done'),
        throwsA(isA<PlatformException>()),
      );
      expect(saved, {'app.a': 'i1'});
      fail = false;
      expect(await destination.copyFrom(source, completionKey: 'done'), isTrue);
      expect(saved, {'app.a': 'i1', 'app.b': 'i2', 'app.done': 'b1'});
    },
    skip: kIsWeb,
  );
  testWidgets('a relative link reaches the app route from a nested navigator', (
    tester,
  ) async {
    late FollowLink follow;
    await tester.pumpWidget(
      WidgetsApp(
        color: const Color(0xff000000),
        pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
          settings: settings,
          pageBuilder: (context, _, _) => builder(context),
        ),
        routes: {'/projects': (_) => const Text('Projects')},
        home: Navigator(
          onGenerateRoute: (settings) => PageRouteBuilder<void>(
            settings: settings,
            pageBuilder: (_, _, _) => settings.name == '/'
                ? Link(
                    uri: Uri.parse('/projects'),
                    builder: (_, open) {
                      follow = open!;
                      return const Text('Open projects');
                    },
                  )
                : const Text('Nested route'),
          ),
        ),
      ),
    );
    // The engine delivers the navigation message outside the test clock.
    await tester.runAsync(() => follow().timeout(const Duration(seconds: 5)));
    await tester.pumpAndSettle();
    expect(find.text('Projects'), findsOneWidget);
  });

  testWidgets('a same-window mail link uses its native handler', (
    tester,
  ) async {
    MethodCall? launch;
    messenger.setMockMethodCallHandler(channel, (call) async {
      launch = call;
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    late FollowLink follow;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Link(
          uri: Uri.parse('mailto:dev@example.org'),
          target: LinkTarget.self,
          builder: (_, open) {
            follow = open!;
            return const Text('Mail');
          },
        ),
      ),
    );
    await follow();
    expect(launch?.method, 'launch');
    expect(launch?.arguments, containsPair('mode', 'externalApplication'));
  }, skip: kIsWeb);

  for (final failure in [null, PlatformException(code: 'ACTIVITY_NOT_FOUND')]) {
    testWidgets(
      'native Link reports ${failure?.code ?? 'a false launch result'} to Flutter',
      (tester) async {
        final uri = Uri.parse('example:missing');
        messenger.setMockMethodCallHandler(channel, (call) async {
          expect(call.method, 'launch');
          if (failure != null) throw failure;
          return false;
        });
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
        late FollowLink follow;
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Link(
              uri: uri,
              builder: (_, open) {
                follow = open!;
                return const SizedBox();
              },
            ),
          ),
        );
        final reports = <FlutterErrorDetails>[];
        final previous = FlutterError.onError;
        try {
          FlutterError.onError = reports.add;
          await follow();
        } finally {
          FlutterError.onError = previous;
        }
        expect(reports, hasLength(1));
        expect(reports.single.exceptionAsString(), contains(uri.toString()));
        if (failure == null) {
          expect(await launchUrl(uri), isFalse);
        } else {
          final diagnostics = reports.single.informationCollector!();
          final cause = diagnostics
              .whereType<DiagnosticsProperty<PlatformException>>()
              .single
              .value;
          expect(cause?.code, failure.code);
          await expectLater(
            launchUrl(uri),
            throwsA(
              isA<PlatformException>().having(
                (e) => e.code,
                'code',
                failure.code,
              ),
            ),
          );
        }
      },
      skip: kIsWeb,
    );
  }

  test(
    'browser preferences persist across instances and preserve unrelated keys',
    () async {
      final store = PreferencesAsync();
      await store.setStringList('base_kit-test/list', ['一', 'two']);
      await store.setInt('base_kit-test/count', 3);
      addTearDown(
        () => store.clear(
          allowList: {'base_kit-test/list', 'base_kit-test/count'},
        ),
      );
      expect(await PreferencesAsync().getStringList('base_kit-test/list'), [
        '一',
        'two',
      ]);
      await store.clear(allowList: {'base_kit-test/list'});
      expect(await store.getInt('base_kit-test/count'), 3);
      await expectLater(
        getApplicationDocumentsDirectory(),
        throwsUnsupportedError,
      );
    },
    skip: !kIsWeb,
  );
}
