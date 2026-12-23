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
        const ShareGate(identityLoaded: true, optedIn: false).acceptMode,
        ShareAcceptMode.none,
      );
    });

    test('opt-out discards everything', () {
      for (final gate in [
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

    test('fix H4: adult A -> adult B switch invalidates pickup', () {
      const start = ShareGate(identityLoaded: true, identityKey: 'owner:pA');
      expect(
        sharePickupStillValid(
          start,
          const ShareGate(identityLoaded: true, identityKey: 'owner:pA'),
        ),
        isTrue,
      );
      // Same kids/incognito/opt-in fields, different profile:
      // the old field-only recheck could not see this switch.
      expect(
        sharePickupStillValid(
          start,
          const ShareGate(identityLoaded: true, identityKey: 'owner:pB'),
        ),
        isFalse,
      );
      expect(
        sharePickupStillValid(
          start,
          const ShareGate(identityKey: 'owner:pA'),
        ),
        isFalse,
        reason: 'identity unloading mid-pickup',
      );
      expect(
        sharePickupStillValid(
          start,
          const ShareGate(
            identityLoaded: true,
            identityKey: 'owner:pA',
            incognito: true,
          ),
        ),
        isFalse,
      );
    });

    test('fix M5: stale full acceptMode degrades to searchOnly', () {
      const now = 100000000000;
      ShareAcceptMode at(int? written) => effectiveShareAcceptMode(
        ShareAcceptMode.full,
        writtenAtMs: written,
        nowMs: now,
      );
      expect(at(now - 1000), ShareAcceptMode.full);
      expect(
        at(now - shareAcceptModeMaxAge.inMilliseconds - 1),
        ShareAcceptMode.searchOnly,
      );
      expect(at(null), ShareAcceptMode.searchOnly);
      expect(at(0), ShareAcceptMode.searchOnly);
      expect(at(now + 60000), ShareAcceptMode.searchOnly,
          reason: 'future-dated snapshot is not trusted');
      // none/searchOnly never upgrade with age.
      expect(
        effectiveShareAcceptMode(
          ShareAcceptMode.none,
          writtenAtMs: null,
          nowMs: now,
        ),
        ShareAcceptMode.none,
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

    test('fix M3: secret query params stripped, duplicates too', () {
      final d = classifyShareItem(
        item(
          'https://example.com/watch/1?token=aaa&api_key=bbb&access_token=ccc'
          '&x-api-key=ddd&client_secret=eee&session_id=fff&sig=ggg&auth=hhh'
          '&password=iii&csrf_token=jjj&token=kkk&keep=1',
        ),
        fullGate,
      );
      expect(d, isA<ShareSaveLink>());
      expect((d as ShareSaveLink).url, 'https://example.com/watch/1?keep=1');
    });

    test('fix M3: duplicate params keep distinct values, exact '
        'pairs collapse', () {
      expect(
        canonicalSavedUrl('https://example.com/a?x=1&x=2&x=1&y=3'),
        'https://example.com/a?x=1&x=2&y=3',
      );
      expect(
        canonicalSavedUrl('https://example.com/a?token=1&token=2&x=1'),
        'https://example.com/a?x=1',
      );
    });

    test('fix M3 residual: auth/session/bearer/jwt/hmac markers '
        'and exact pwd/sign/accesskey/xsig stripped, duplicates '
        'too, author kept', () {
      expect(
        canonicalSavedUrl(
          'https://example.com/watch/1?keep=1'
          '&auth_key=aaa&auth_key=bbb'
          '&session_key=ccc&session_key=ddd'
          '&bearer=eee&x-jwt=fff&hmac_sha256=ggg'
          '&pwd=hhh&sign=iii&access_key=jjj&x-sig=kkk'
          '&author=frieren',
        ),
        'https://example.com/watch/1?keep=1&author=frieren',
      );
    });

    test('fix M3 residual: author identity kept, author '
        'credentials and exact-only sign neighbours handled', () {
      expect(
        canonicalSavedUrl(
          'https://example.com/a?author=frieren&author_id=7'
          '&author_token=aaa&author_key=bbb&design=blue',
        ),
        'https://example.com/a?author=frieren&author_id=7'
        '&design=blue',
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
      // AY78: long text searches its capped head (one fate),
      // no longer whole-discarded.
      final long = classifyShareItem(
        item('x' * 501, action: ShareAction.search),
        fullGate,
      );
      expect(long, isA<ShareSearch>());
      expect((long as ShareSearch).query.length, 100); // sanitizeQuery cap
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

    test('fix H4: save under a stale expected profile is refused',
        () async {
      final s = store();
      profile = const ProfileId('pB');
      expect(
        await s.save(
          'https://example.com/a',
          expectedProfileId: const ProfileId('pA'),
        ),
        isFalse,
      );
      expect(s.all(), isEmpty);
      profile = const ProfileId('pA');
      expect(s.all(), isEmpty, reason: 'nothing landed under pA either');
    });

    test('fix H3: concurrent saves serialize, none lost', () async {
      final s = store();
      final results = await Future.wait([
        for (var i = 0; i < 10; i++) s.save('https://example.com/$i'),
      ]);
      expect(results, everyElement(isTrue));
      expect(s.all().length, 10);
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

    test('fix M1: App Group containerURL gates every surface', () {
      final bridge = read('apple/AppleCompanionServices.swift');
      expect(bridge, contains('guard containerURL != nil'));
      final widget = read('ios/RemoteActivity/RemoteActivity.swift');
      expect(
        widget,
        contains('forSecurityApplicationGroupIdentifier: appGroup) != nil'),
      );
      final share = read('ios/ShareExtension/ShareViewController.swift');
      expect(share, contains('containerURL('));
    });

    test('fix H1/M6: downgrade force, trailing reload, cover hash, '
        'honest cover failure', () {
      final swift = read('apple/AppleCompanionServices.swift');
      expect(swift, contains('previousKind == "titled"'));
      expect(swift, contains('trailingReload'));
      expect(swift, contains('asyncAfter'));
      expect(swift, contains('static func coverStamp'));
      expect(swift, contains('coverOK = false'));
      expect(swift, isNot(contains('coverStamp = "\\(jpeg.count)"')));
    });

    test('fix M4/M5: extension load race, synchronize, hutatsu URL, '
        'acceptMode expiry', () {
      final swift = read('ios/ShareExtension/ShareViewController.swift');
      expect(swift, contains('private var loaded = false'));
      expect(swift, contains('private var submitted = false'));
      expect(swift, contains('defaults.synchronize()'));
      expect(swift, contains('"http", "https", "hutatsu"'));
      expect(swift, contains('acceptModeMaxAge'));
      expect(swift, contains('gateUpdatedAt'));
    });

    test('fix M7: continue/detail require loaded identity', () {
      final dart = read('lib/features/share/open_link_service.dart');
      expect(dart, contains('isLoadedForCurrentUser'));
      expect(dart, contains('_sensitiveSurfaceBlocked'));
      expect(dart, contains('identityRevision.addListener'));
      expect(dart, contains('sharePickupStillValid'));
    });

    test('fix M8: ShareExtension group owns strings variant group', () {
      final pbx = read('ios/Runner.xcodeproj/project.pbxproj');
      expect(pbx, contains('B75A00000000000000000031 /* ShareExtension */'));
      expect(pbx, contains('path = ShareExtension;'));
      expect(pbx, contains('path = en.lproj/Localizable.strings'));
      expect(pbx, contains('path = id.lproj/Localizable.strings'));
      expect(
        pbx,
        isNot(contains('path = ShareExtension/en.lproj/Localizable.strings')),
      );
      // The variant group is a child of the ShareExtension group.
      final groupAt = pbx.indexOf('00031 /* ShareExtension */ = {');
      expect(
        pbx.substring(groupAt, groupAt + 600),
        contains('Localizable.strings'),
      );
    });
  });
}
