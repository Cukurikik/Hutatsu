import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/share/android_share_target.dart';
import 'package:hutatsu/core/share/share_inbox.dart';
import 'package:hutatsu/core/share/share_link.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

const _adult = ShareGate(
  identityLoaded: true,
  identityKey: 'adult-1',
);
const _kids = ShareGate(identityLoaded: true, isKids: true, identityKey: 'k');
const _incognito = ShareGate(
  identityLoaded: true,
  incognito: true,
  identityKey: 'adult-1',
);
const _unloaded = ShareGate();
const _optedOut = ShareGate(
  identityLoaded: true,
  optedIn: false,
  identityKey: 'adult-1',
);

AndroidShareItem _item(String value) =>
    AndroidShareItem(value: value, createdAtMs: 1);

String _hutatsuLink({bool adult = false}) => ShareLink.deepLinkForItem(
  MediaItem(
    id: EntityId('https://example.com/frieren'),
    title: 'Frieren Secret Title',
    url: WebUrl('https://example.com/frieren'),
    type: ProviderType.anime,
    sourceId: SourceId('cs:Example'),
    cover: ImageUrl('https://example.com/cover.jpg'),
    isAdult: adult,
  ),
);

void main() {
  group('gate verdict fail-closed', () {
    test('identity unloaded defers, Kids and opt-out discard', () {
      expect(androidShareVerdict(_unloaded),
          AndroidShareVerdict.deferIdentity);
      expect(androidShareVerdict(_kids), AndroidShareVerdict.discard);
      expect(androidShareVerdict(_optedOut), AndroidShareVerdict.discard);
      expect(androidShareVerdict(_adult), AndroidShareVerdict.preview);
      expect(androidShareVerdict(_incognito), AndroidShareVerdict.preview);
    });

    test('Kids never builds a preview (no title leak)', () {
      expect(buildAndroidSharePreview(_item(_hutatsuLink()), _kids), isNull);
      expect(buildAndroidSharePreview(_item('Frieren'), _kids), isNull);
      expect(buildAndroidSharePreview(_item('Frieren'), _unloaded), isNull);
    });
  });

  group('preview classification', () {
    test('plain text previews sanitized into search only', () {
      final p = buildAndroidSharePreview(_item('  Frieren\n season 2 '), _adult)!;
      expect(p.kind, AndroidShareKind.searchText);
      expect(p.canSearch, isTrue);
      expect(p.canSave, isFalse);
      expect(p.canOpen, isFalse);
      expect(p.query, contains('Frieren'));
      expect(p.previewText, isNot(contains('\n')));
    });

    test('web URL previews canonical, offers search and save', () {
      final p = buildAndroidSharePreview(
        _item('https://Example.com/title?utm_source=x&id=7'),
        _adult,
      )!;
      expect(p.kind, AndroidShareKind.webUrl);
      expect(p.canSave, isTrue);
      expect(p.canSearch, isTrue);
      expect(p.saveUrl, 'https://example.com/title?id=7');
    });

    test('credential-bearing and LAN URLs are refused whole', () {
      // Wave10 B1 unify: box1 host validation wins over stripping.
      expect(
        buildAndroidSharePreview(
          _item('https://user:pass@example.com/title'),
          _adult,
        ),
        isNull,
      );
      expect(
        buildAndroidSharePreview(_item('https://192.168.1.5/admin'), _adult),
        isNull,
      );
    });

    test('browser share shape extracts the URL token', () {
      final p = buildAndroidSharePreview(
        _item('Some Title https://example.com/watch/1.'),
        _adult,
      )!;
      expect(p.kind, AndroidShareKind.webUrl);
      expect(p.saveUrl, 'https://example.com/watch/1');
    });

    test('incognito web URL is search-only, save impossible', () {
      final p = buildAndroidSharePreview(
        _item('https://example.com/title'),
        _incognito,
      )!;
      expect(p.canSave, isFalse);
      expect(p.saveUrl, isNull);
      expect(p.canSearch, isTrue);
    });

    test('hutatsu link previews title for adult, generic incognito', () {
      final adult = buildAndroidSharePreview(_item(_hutatsuLink()), _adult)!;
      expect(adult.kind, AndroidShareKind.hutatsuTitle);
      expect(adult.canOpen, isTrue);
      expect(adult.previewText, contains('Frieren'));
      final inc = buildAndroidSharePreview(_item(_hutatsuLink()), _incognito)!;
      expect(inc.previewText, isEmpty);
      expect(inc.previewText, isNot(contains('Frieren')));
    });

    test('blocked schemes and oversize text discard whole', () {
      for (final bad in [
        'javascript:alert(1)',
        'intent://scan#Intent;scheme=zxing;end',
        'file:///etc/passwd',
        'data:text/html;base64,SGVsbG8=',
      ]) {
        expect(buildAndroidSharePreview(_item(bad), _adult), isNull,
            reason: bad);
      }
      expect(
        buildAndroidSharePreview(_item('x' * 501), _adult),
        isNull,
      );
    });

    test('extractSharedUrl ignores non-web tokens', () {
      expect(extractSharedUrl('call tel:+123 now'), isNull);
      expect(extractSharedUrl('just a title'), isNull);
      expect(
        extractSharedUrl('see (https://example.com/a)'),
        'https://example.com/a',
      );
    });
  });

  group('pending parse caps and dedupe', () {
    test('malformed, oversize and duplicates drop; cap holds', () {
      final raw = <Object?>[
        {'value': 'Frieren', 'createdAtMs': 2},
        {'value': 'Frieren', 'createdAtMs': 3},
        {'value': '', 'createdAtMs': 4},
        {'value': 'x' * 2049, 'createdAtMs': 5},
        'junk',
        {'value': 'Bocchi', 'createdAtMs': 1},
        for (var i = 0; i < 10; i++)
          {'value': 'title $i', 'createdAtMs': 10 + i},
      ];
      final items = AndroidShareItem.parsePending(raw);
      expect(items.length, AndroidShareItem.maxPending);
      expect(items.first.value, 'Bocchi');
      expect(items.where((e) => e.value == 'Frieren').length, 1);
    });

    test('dedupe key normalizes case and whitespace', () {
      expect(
        androidShareDedupeKey('  Frieren   Season '),
        androidShareDedupeKey('frieren season'),
      );
    });

    test('non-list payload parses empty', () {
      expect(AndroidShareItem.parsePending(null), isEmpty);
      expect(AndroidShareItem.parsePending('x'), isEmpty);
    });
  });
}
