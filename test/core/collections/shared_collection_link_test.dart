import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/collections/shared_collection_link.dart';

// D2 shared collection public link foundation. Fixtures vary token,
// expiry and revocation independently so a policy bug in one cannot
// hide behind another.
final _created = DateTime.utc(2026, 12, 20, 4);
final _expires = DateTime.utc(2027, 1, 19, 4);
final _entropy = List<int>.generate(32, (i) => i * 7 % 256);
final _entropy2 = List<int>.generate(32, (i) => 255 - i * 3 % 256);

SharedCollectionItem _item(String title) => SharedCollectionItem(
      title: title,
      kind: SharedCollectionItemKind.anime,
      year: 2024,
      coverUrl: 'https://cdn.example.test/covers/a.jpg?w=300&token=sekret',
    );

(SharedCollectionLink, String) _issue() => SharedCollectionLink.issue(
      id: 'link-1',
      collectionId: 'col-9',
      name: 'Favorit 2026',
      items: [_item('Judul A'), _item('Judul B')],
      createdAt: _created,
      expiresAt: _expires,
      entropy: _entropy,
    );

void main() {
  group('issue', () {
    test('token shown once, record stores only its hash', () {
      final (link, token) = _issue();
      expect(token, startsWith('hutatsu_cs_'));
      expect(link.tokenHash, isNot(contains(token)));
      expect(link.tokenHash.length, 64);
      final json = jsonEncode(link.toJson());
      expect(json, isNot(contains(token)));
      expect(json, isNot(contains('"token":')));
      expect(link.scope, SharedCollectionScope.readOnly);
    });

    test('same entropy mints same token, different entropy differs', () {
      final (_, a) = _issue();
      final (_, b) = _issue();
      final (_, c) = SharedCollectionLink.issue(
        id: 'link-2',
        collectionId: 'col-9',
        name: 'Lain',
        items: const [],
        createdAt: _created,
        expiresAt: _expires,
        entropy: _entropy2,
      );
      expect(a, b);
      expect(a, isNot(c));
    });

    test('rejects bad shape: ids, name, caps, expiry window', () {
      SharedCollectionLink issueWith({
        String id = 'link-1',
        String name = 'Ok',
        List<SharedCollectionItem>? items,
        DateTime? expiresAt,
      }) =>
          SharedCollectionLink.issue(
            id: id,
            collectionId: 'col-9',
            name: name,
            items: items ?? const [],
            createdAt: _created,
            expiresAt: expiresAt ?? _expires,
            entropy: _entropy,
          ).$1;
      expect(() => issueWith(id: 'bad id!'), throwsArgumentError);
      expect(() => issueWith(name: '   '), throwsArgumentError);
      expect(() => issueWith(name: 'x' * 61), throwsArgumentError);
      expect(() => issueWith(name: 'jahat\u202e'), throwsArgumentError);
      expect(() => issueWith(expiresAt: _created), throwsArgumentError);
      expect(
        () => issueWith(
            expiresAt: _created.add(const Duration(days: 91))),
        throwsArgumentError,
      );
      expect(
        () => issueWith(
            items: List.generate(
                SharedCollectionCaps.maxItems + 1, (i) => _item('T$i'))),
        throwsArgumentError,
      );
    });

    test('short entropy is refused, never padded', () {
      expect(
        () => SharedCollectionLink.issue(
          id: 'link-1',
          collectionId: 'col-9',
          name: 'Ok',
          items: const [],
          createdAt: _created,
          expiresAt: _expires,
          entropy: const [1, 2, 3],
        ),
        throwsArgumentError,
      );
    });
  });

  group('access', () {
    test('active matching token grants the redacted public view', () {
      final (link, token) = _issue();
      final view = link.publicView(token, _created.add(Duration(days: 1)));
      expect(view, isNotNull);
      expect(view!.name, 'Favorit 2026');
      expect(view.items.map((i) => i.title), ['Judul A', 'Judul B']);
      // Secret query parameter stripped, harmless one kept.
      expect(view.items.first.coverUrl,
          'https://cdn.example.test/covers/a.jpg?w=300');
      expect(() => view.items.add(_item('X')), throwsUnsupportedError);
    });

    test('wrong token, expired and revoked are one public denial', () {
      final (link, token) = _issue();
      final inside = _created.add(const Duration(days: 1));
      expect(link.accessFor('hutatsu_cs_salah', inside),
          SharedCollectionAccess.denied);
      expect(link.publicView('hutatsu_cs_salah', inside), isNull);
      // Dead AT expiry, not only after it.
      expect(link.accessFor(token, _expires), SharedCollectionAccess.denied);
      expect(link.verdictFor(token, _expires),
          SharedCollectionVerdict.expired);
      final revoked = link.revoke(inside);
      expect(revoked.accessFor(token, inside),
          SharedCollectionAccess.denied);
      expect(revoked.verdictFor(token, inside),
          SharedCollectionVerdict.revoked);
      expect(revoked.publicView(token, inside), isNull);
    });

    test('revoke is idempotent and keeps the first instant', () {
      final (link, _) = _issue();
      final first = _created.add(const Duration(days: 2));
      final once = link.revoke(first);
      final twice = once.revoke(first.add(const Duration(days: 3)));
      expect(identical(once, twice), isTrue);
      expect(twice.revokedAt, first);
    });

    test('rotate kills the old token; revoked/expired cannot rotate', () {
      final (link, oldToken) = _issue();
      final inside = _created.add(const Duration(days: 1));
      final rotated = link.rotate(inside, entropy: _entropy2);
      expect(rotated, isNotNull);
      final (next, newToken) = rotated!;
      expect(newToken, isNot(oldToken));
      expect(next.accessFor(oldToken, inside),
          SharedCollectionAccess.denied);
      expect(next.accessFor(newToken, inside),
          SharedCollectionAccess.granted);
      expect(link.revoke(inside).rotate(inside, entropy: _entropy2),
          isNull);
      expect(link.rotate(_expires, entropy: _entropy2), isNull);
    });
  });

  group('snapshot redaction', () {
    test('cover sanitizer: https only, no userinfo/fragment/secrets', () {
      expect(sanitizeSharedCoverUrl('http://x.test/a.jpg'), isNull);
      expect(sanitizeSharedCoverUrl('/local/path.jpg'), isNull);
      expect(sanitizeSharedCoverUrl('https://user:pw@x.test/a.jpg'),
          isNull);
      expect(
        sanitizeSharedCoverUrl(
            'https://x.test/a.jpg?api_key=abc&w=100#frag'),
        'https://x.test/a.jpg?w=100',
      );
      expect(sanitizeSharedCoverUrl(null), isNull);
      expect(sanitizeSharedCoverUrl('  '), isNull);
    });

    test('item rejects empty/unsafe title and out-of-range year', () {
      expect(
        () => SharedCollectionItem(
            title: ' ', kind: SharedCollectionItemKind.manga),
        throwsArgumentError,
      );
      expect(
        () => SharedCollectionItem(
            title: 'a\u200fb', kind: SharedCollectionItemKind.manga),
        throwsArgumentError,
      );
      expect(
        () => SharedCollectionItem(
            title: 'Ok', kind: SharedCollectionItemKind.manga, year: 1800),
        throwsArgumentError,
      );
    });
  });

  group('persistence', () {
    test('round-trip keeps verdicts and revocation', () {
      final (link, token) = _issue();
      final revoked = link.revoke(_created.add(const Duration(days: 1)));
      final back = SharedCollectionLink.fromJson(
          jsonDecode(jsonEncode(revoked.toJson())));
      expect(back, isNotNull);
      expect(back!.isRevoked, isTrue);
      expect(back.items, revoked.items);
      expect(
          back.accessFor(token, _created), SharedCollectionAccess.denied);

      final live = SharedCollectionLink.fromJson(
          jsonDecode(jsonEncode(link.toJson())));
      expect(live!.accessFor(token, _created),
          SharedCollectionAccess.granted);
    });

    test('fail-closed: plaintext token, write scope, bad digest', () {
      final (link, token) = _issue();
      final base = link.toJson();
      expect(
          SharedCollectionLink.fromJson({...base, 'token': token}), isNull);
      expect(SharedCollectionLink.fromJson({...base, 'scope': 'write'}),
          isNull);
      expect(SharedCollectionLink.fromJson({...base, 'scope': null}),
          isNull);
      expect(
          SharedCollectionLink.fromJson({...base, 'tokenHash': 'xyz'}),
          isNull);
      expect(SharedCollectionLink.fromJson('bukan map'), isNull);
      expect(SharedCollectionLink.fromJson(null), isNull);
    });

    test('fail-closed: over-cap, bad item, inverted expiry', () {
      final (link, _) = _issue();
      final base = link.toJson();
      expect(
        SharedCollectionLink.fromJson({
          ...base,
          'items': [
            {'title': 'X', 'kind': 'rahasia'}
          ]
        }),
        isNull,
      );
      expect(
        SharedCollectionLink.fromJson({
          ...base,
          'expiresAt': _created.toIso8601String(),
        }),
        isNull,
      );
      expect(
        SharedCollectionLink.fromJson({...base, 'createdAt': 'kemarin'}),
        isNull,
      );
      expect(
        SharedCollectionLink.fromJson({
          ...base,
          'revokedAt':
              _created.subtract(const Duration(days: 1)).toIso8601String(),
        }),
        isNull,
      );
    });
  });
}
