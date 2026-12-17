import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/environment.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/share/saved_links_store.dart';
import 'package:hutatsu/core/share/share_inbox.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

ShareInboxItem item(
  String value, {
  ShareAction action = ShareAction.save,
  String id = 'i1',
  int created = 1,
}) => ShareInboxItem(
  id: id,
  value: value,
  action: action,
  createdAtMs: created,
);

const fullGate = ShareGate(identityLoaded: true);

void main() {
  group('share gate (ronde 75)', () {
    test('acceptMode: full/searchOnly/none, unknown fails closed', () {
      expect(fullGate.acceptMode, ShareAcceptMode.full);
      expect(
        const ShareGate(identityLoaded: true, incognito: true).acceptMode,
        ShareAcceptMode.searchOnly,
      );
      expect(const ShareGate().acceptMode, ShareAcceptMode.searchOnly);
      expect(
        const ShareGate(identityLoaded: true, isKids: true).acceptMode,
        ShareAcceptMode.none,
      );
      expect(
        const ShareGate(identityLoaded: true, optedIn: false).acceptMode,
        ShareAcceptMode.none,
      );
    });

    test('Kids and opt-out discard everything', () {
      for (final gate in [
        const ShareGate(identityLoaded: true, isKids: true),
        const ShareGate(identityLoaded: true, optedIn: false),
      ]) {
        expect(
          classifyShareItem(item('Frieren', action: ShareAction.search), gate),
          isA<ShareDiscard>(),
        );
        expect(
          classifyShareItem(item('https://example.com/a'), gate),
          isA<ShareDiscard>(),
        );
      }
    });

    test('incognito: search allowed, save discarded', () {
      const gate = ShareGate(identityLoaded: true, incognito: true);
      expect(
        classifyShareItem(item('Frieren', action: ShareAction.search), gate),
        isA<ShareSearch>(),
      );
      expect(
        classifyShareItem(item('https://example.com/a'), gate),
        isA<ShareDiscard>(),
      );
    });

    test('unknown identity: nothing processed (save fail-closed)', () {
      const gate = ShareGate();
      expect(
        classifyShareItem(item('https://example.com/a'), gate),
        isA<ShareDiscard>(),
      );
      expect(
        classifyShareItem(item('Frieren', action: ShareAction.search), gate),
        isA<ShareDiscard>(),
      );
    });
  });

  group('share classification', () {
    test('Hutatsu link opens Detail item', () {
      final d = classifyShareItem(
        item('hutatsu://open?s=src1&u=https%3A%2F%2Fexample.com%2F1&t=Frieren'),
        fullGate,
      );
      expect(d, isA<ShareOpenDetail>());
      expect((d as ShareOpenDetail).item.title, 'Frieren');
    });

    test('site /open/ link opens Detail item', () {
      final d = classifyShareItem(
        item('${Environment.siteOpenUrl}?s=src1&u=https%3A%2F%2Fexample.com%2F1&t=Frieren'),
        fullGate,
      );
      expect(d, isA<ShareOpenDetail>());
    });

    test('lookalike host is not a Hutatsu link', () {
      final d = classifyShareItem(
        item('https://evil.example/open/?s=src1&u=x&t=Frieren'),
        fullGate,
      );
      expect(d, isA<ShareSaveLink>());
    });

    test('web URL saved canonical: utm/userinfo/fragment stripped', () {
      final d = classifyShareItem(
        item(
          'https://user:pass@Example.COM:443/watch/1?utm_source=x&fbclid=y&keep=1#frag',
        ),
        fullGate,
      );
      expect(d, isA<ShareSaveLink>());
      expect(
        (d as ShareSaveLink).url,
        'https://example.com/watch/1?keep=1',
      );
    });

    test('non-http schemes never saved', () {
      for (final v in ['javascript:alert(1)', 'file:///etc/passwd', 'ftp://x/y']) {
        expect(classifyShareItem(item(v), fullGate), isA<ShareDiscard>(),
            reason: v);
      }
    });

    test('text becomes sanitized capped search', () {
      final d = classifyShareItem(
        item('  Frieren\n\tseason 2  ', action: ShareAction.search),
        fullGate,
      );
      expect((d as ShareSearch).query, 'Frieren season 2');
      expect(
        classifyShareItem(item('x' * 501, action: ShareAction.search), fullGate),
        isA<ShareDiscard>(),
      );
    });

    test('inbox parse: malformed dropped, deduped, capped, ordered', () {
      final raw = [
        {'id': 'b', 'value': 'https://example.com/2', 'action': 'save', 'createdAtMs': 2},
        {'id': 'a', 'value': 'https://example.com/1', 'action': 'save', 'createdAtMs': 1},
        {'id': 'a2', 'value': 'https://example.com/1', 'action': 'save', 'createdAtMs': 3},
        {'id': 'bad', 'value': 'x', 'action': 'delete', 'createdAtMs': 4},
        {'id': 'big', 'value': 'x' * 3000, 'action': 'save', 'createdAtMs': 5},
        'junk',
      ];
      final items = ShareInboxItem.parseInbox(raw);
      expect(items.map((i) => i.id), ['a', 'b']);
    });
  });

  group('SavedLinksStore', () {
    late Directory dir;
    var profile = kDefaultProfileId;
    var now = 1000;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('saved_links_test');
      Hive.init(dir.path);
      await SavedLinksStore.init();
      profile = kDefaultProfileId;
      now = 1000;
    });

    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    SavedLinksStore store() => SavedLinksStore(
      currentProfileId: () => profile,
      nowMs: () => now,
    );

    test('save dedupes canonical, newest first, profile-scoped', () async {
      final s = store();
      expect(await s.save('https://example.com/a?utm_source=x'), isTrue);
      now = 2000;
      expect(await s.save('https://example.com/b'), isTrue);
      now = 3000;
      expect(await s.save('https://EXAMPLE.com/a'), isFalse);
      expect(s.all().map((l) => l.url), [
        'https://example.com/a',
        'https://example.com/b',
      ]);
      profile = const ProfileId('kids1');
      expect(s.all(), isEmpty);
      await s.save('https://example.com/c');
      profile = kDefaultProfileId;
      expect(s.all().length, 2);
    });

    test('cap 200 evicts oldest', () async {
      final s = store();
      for (var i = 0; i < 205; i++) {
        now = 1000 + i;
        await s.save('https://example.com/$i');
      }
      expect(s.all().length, SavedLinksStore.maxLinks);
      expect(s.all().first.url, 'https://example.com/204');
      expect(s.all().last.url, 'https://example.com/5');
    });

    test('remove works, invalid refused', () async {
      final s = store();
      await s.save('https://example.com/a');
      await s.remove('https://example.com/a');
      expect(s.all(), isEmpty);
      expect(await s.save('javascript:alert(1)'), isFalse);
    });
  });

  group('native declarations (ronde 75)', () {
    String read(String path) => File(path).readAsStringSync();

    test('App Group entitlements on Runner + both extensions', () {
      for (final path in [
        'ios/Runner/Runner.entitlements',
        'ios/RemoteActivity/RemoteActivity.entitlements',
        'ios/ShareExtension/ShareExtension.entitlements',
      ]) {
        expect(read(path), contains('group.com.hutatsu.app'), reason: path);
      }
    });

    test('ShareExtension target: bundle, deployment, activation caps', () {
      final pbx = read('ios/Runner.xcodeproj/project.pbxproj');
      expect(pbx, contains('com.hutatsu.app.shareextension'));
      expect(pbx, contains('ShareExtension/Info.plist'));
      final plist = read('ios/ShareExtension/Info.plist');
      expect(plist, contains('com.apple.share-services'));
      expect(plist, contains('NSExtensionActivationSupportsWebURLWithMaxCount'));
      expect(plist, contains('NSExtensionActivationSupportsText'));
    });

    test('widget is StaticConfiguration home+lock, bare continue link', () {
      final swift = read('ios/RemoteActivity/RemoteActivity.swift');
      expect(swift, contains('StaticConfiguration'));
      expect(swift, contains('.systemSmall'));
      expect(swift, contains('.accessoryRectangular'));
      expect(swift, contains('hutatsu://continue'));
      expect(swift, contains('group.com.hutatsu.app'));
    });

    test('share extension opens bare hutatsu://share, never fetches', () {
      final swift = read('ios/ShareExtension/ShareViewController.swift');
      expect(swift, contains('"hutatsu://share"'));
      expect(swift, isNot(contains('URLSession')));
      expect(swift, contains('maxInboxItems = 20'));
    });

    test('bridge fail-closed suite, no standard-defaults fallback', () {
      final swift = read('apple/AppleCompanionServices.swift');
      expect(swift, contains('UserDefaults(suiteName: identifier)'));
      expect(swift, contains('widgetSnapshot'));
      expect(swift, contains('shareInboxTake'));
    });
  });
}
