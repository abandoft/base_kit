@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui' show SemanticsAction;
import 'dart:ui_web' as ui_web;

import 'package:base_kit/base_kit.dart';
import 'package:base_kit/src/web.dart' show browserTarget;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web/web.dart' as web;

void main() {
  testWidgets('assistive technology gets the actionable browser route', (
    tester,
  ) async {
    Future<void> show(Uri uri) => tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Link(
          uri: uri,
          builder: (_, follow) =>
              GestureDetector(onTap: follow, child: const Text('Projects')),
        ),
      ),
    );

    const route = '/projects?sort=name';
    await show(Uri.parse(route));
    final data = tester.getSemantics(find.text('Projects')).getSemanticsData();
    final href = ui_web.urlStrategy?.prepareExternalUrl(route) ?? route;
    expect(data.linkUrl, Uri.parse(href));
    expect(data.hasAction(SemanticsAction.tap), isTrue);

    await show(Uri.parse('https://example.org:65536/'));
    expect(
      tester.getSemantics(find.text('Projects')).getSemanticsData().linkUrl,
      isNull,
    );
  });

  testWidgets('following a URL the browser launcher rejects completes', (
    tester,
  ) async {
    final uri = Uri.parse('javascript:');
    late FollowLink follow;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Link(
          uri: uri,
          builder: (_, open) {
            follow = open!;
            return const Text('Open');
          },
        ),
      ),
    );
    expect(await launchUrl(uri), isFalse);
    await follow();
  });

  testWidgets('web anchor lets the builder decide whether to follow', (
    tester,
  ) async {
    int presses = 0;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Link(
          uri: Uri.https('example.org'),
          builder: (_, follow) => GestureDetector(
            onTap: () {
              presses++;
            },
            child: const Text('Review link'),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Review link'));
    expect(presses, 1);
  });

  test(
    'Safari opens contact links in the top frame unless a target is given',
    () {
      const safari = 'Version/18.5 Mobile/15E148 Safari/604.1';
      for (final scheme in ['tel', 'mailto', 'sms']) {
        expect(browserTarget('$scheme:123', safari, null), '_top');
        expect(browserTarget('$scheme:123', safari, 'custom'), 'custom');
        expect(
          browserTarget('$scheme:123', 'Chrome/130 Safari/537.36', null),
          '',
        );
      }
      expect(browserTarget('https://example.org', safari, null), '');
    },
  );

  test(
    'browser reports only its default mode and cannot close a tab',
    () async {
      for (final mode in LaunchMode.values) {
        expect(
          await supportsLaunchMode(mode),
          mode == LaunchMode.platformDefault,
        );
        expect(await supportsCloseForLaunchMode(mode), isFalse);
      }
    },
  );

  test(
    'clearing a prefix respects sibling scopes, other stores and page data',
    () async {
      PreferencesAsync store(String name, String prefix) => PreferencesAsync(
        options: PreferencesOptions(storeName: name, keyPrefix: prefix),
      );
      final first = store('tests', 'a.');
      final sibling = store('tests', 'b.');
      final separate = store('tests.二', 'a.');
      web.window.localStorage.setItem('base_kit-isolation-test', 'page');
      addTearDown(() async {
        for (final s in [first, sibling, separate]) {
          await s.clear();
        }
        web.window.localStorage.removeItem('base_kit-isolation-test');
      });
      for (final s in [first, sibling, separate]) {
        await s.setString('name', '值');
      }
      await first.setString('extra', 'one');
      expect(await first.getKeys(), {'name', 'extra'});
      await first.clear(allowList: {});
      expect(await first.containsKey('extra'), isTrue);
      await first.clear();
      expect(await first.getKeys(), isEmpty);
      expect(await sibling.getString('name'), '值');
      expect(await separate.getString('name'), '值');
      expect(
        web.window.localStorage.getItem('base_kit-isolation-test'),
        'page',
      );
    },
  );

  test(
    'explicit prefixes share JSON with the browser and default clear is scoped',
    () async {
      final storage = web.window.localStorage;
      const prefix = 'site-settings.';
      final site = PreferencesAsync(
        options: const PreferencesOptions(keyPrefix: prefix),
      );
      final defaults = PreferencesAsync();
      storage.setItem('${prefix}list', '["two","two"]');
      storage.setItem('${prefix}foreign', 'plain text');
      addTearDown(() async {
        await site.clear();
        storage.removeItem('${prefix}foreign');
      });
      expect(await site.getStringList('list'), ['two', 'two']);
      await site.setString('theme', 'dark');
      expect(storage.getItem('${prefix}theme'), '"dark"');
      await site.setDouble('scale', 2.0);
      expect(storage.getItem('${prefix}scale'), '2.0');
      await site.setDouble('offset', -0.0);
      expect((await site.getDouble('offset'))!.isNegative, isTrue);
      await site.setDouble('limit', double.infinity);
      expect(await site.getDouble('limit'), double.infinity);
      await defaults.clear();
      expect(await site.getString('theme'), 'dark');
      await site.clear();
      expect(storage.getItem('${prefix}foreign'), 'plain text');
    },
  );

  testWidgets(
    'a new-tab route respects the URL strategy and keyboard activation',
    (tester) async {
      final window = web.window as JSObject;
      final open = 'open'.toJS;
      final original = window.getProperty<JSAny?>(open);
      addTearDown(() => window.setProperty(open, original));
      final calls = <(String, String)>[];
      window.setProperty(
        open,
        ((JSString url, JSString target, JSString features) {
          calls.add((url.toDart, target.toDart));
        }).toJS,
      );

      late FollowLink follow;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Link(
            uri: Uri.parse('/projects?sort=name'),
            target: LinkTarget.blank,
            builder: (_, open) {
              follow = open!;
              return GestureDetector(
                onTap: open,
                child: const Text('Projects'),
              );
            },
          ),
        ),
      );
      await follow();
      final url =
          ui_web.urlStrategy?.prepareExternalUrl('/projects?sort=name') ??
          '/projects?sort=name';
      expect(calls, [(url, '_blank')]);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      try {
        await tester.tap(find.text('Projects'));
        expect(calls, hasLength(1));
        await follow();
        expect(calls, [(url, '_blank'), (url, '_blank')]);
      } finally {
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      }
    },
  );
}
