import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_site_registry/hutatsu_site_registry.dart';

HutatsuSiteGateContext ctx({
  bool identity = true,
  bool kids = false,
  bool incognito = false,
  bool adult = false,
}) =>
    HutatsuSiteGateContext(
      identityLoaded: identity,
      isKids: kids,
      incognito: incognito,
      adultToggleOn: adult,
    );

void main() {
  group('registry gelombang 1', () {
    test('30 dari 32 situs target; blacklist di luar; integritas sah', () {
      expect(hutatsuSiteRegistry, hasLength(30));
      expect(validateHutatsuSiteRegistry(hutatsuSiteRegistry), isEmpty);
      final hosts = hutatsuSiteRegistry.map((e) => e.host).toSet();
      expect(hosts, hasLength(30));
      expect(hosts.any(isHutatsuSiteBlacklistedHost), isFalse);
      expect(isHutatsuSiteBlacklistedHost('animeindo.cloud'), isTrue);
      expect(isHutatsuSiteBlacklistedHost('x.myanimeku.com'), isTrue);
      expect(isHutatsuSiteBlacklistedHost('ANIMEINDO.CLOUD.'), isTrue);
    });

    test('kategori dan status jujur per aspek', () {
      int count(HutatsuSiteCategory c) =>
          hutatsuSiteRegistry.where((e) => e.category == c).length;
      expect(count(HutatsuSiteCategory.anime), 8);
      expect(count(HutatsuSiteCategory.donghua), 14);
      expect(count(HutatsuSiteCategory.film), 7);
      expect(count(HutatsuSiteCategory.drakor), 1);
      // Direct terbukti hanya tiga; sisanya embed/ditahan, tidak dikarang.
      final direct = hutatsuSiteRegistry
          .where((e) => e.video == SiteProof.proven)
          .map((e) => e.id)
          .toSet();
      expect(direct, {'nontonanimeid', 'animechina', 'drakorid'});
      // Subtitle file terpisah tidak pernah diklaim proven.
      expect(
        hutatsuSiteRegistry.any((e) => e.subtitle == SiteProof.proven),
        isFalse,
      );
      final held =
          hutatsuSiteRegistry.where((e) => e.held).map((e) => e.id).toSet();
      expect(held, {
        'animesub',
        'animeplay',
        'lk21',
        'klikxxi-app',
        'klikxxi-cc',
        'indoxxidlix',
      });
      expect(hutatsuSiteById('animekhor')!.getChain, SiteProof.partial);
      expect(hutatsuSiteById('tidak-ada'), isNull);
      expect(
        hutatsuSiteRegistry.every((e) => !e.userInputRequired),
        isTrue,
      );
    });
  });

  group('gate fail-closed', () {
    final anime = hutatsuSiteById('samehadaku')!;
    final film = hutatsuSiteById('drakorid')!;
    final held = hutatsuSiteById('animesub')!;

    test('urutan identitas, Kids, incognito paling dulu', () {
      expect(evaluateHutatsuSiteGate(film, ctx(identity: false)),
          HutatsuSiteGateDecision.identityNotLoaded);
      expect(evaluateHutatsuSiteGate(film, ctx(kids: true, adult: true)),
          HutatsuSiteGateDecision.kidsProfile);
      expect(evaluateHutatsuSiteGate(film, ctx(incognito: true)),
          HutatsuSiteGateDecision.incognitoMode);
    });

    test('ditahan dan NSFW belum dinilai wajib toggle 18+', () {
      expect(evaluateHutatsuSiteGate(held, ctx(adult: true)),
          HutatsuSiteGateDecision.heldUnprovenVideo);
      expect(evaluateHutatsuSiteGate(anime, ctx()),
          HutatsuSiteGateDecision.adultToggleRequired);
      expect(evaluateHutatsuSiteGate(anime, ctx(adult: true)),
          HutatsuSiteGateDecision.allowed);
      expect(evaluateHutatsuSiteGate(film, ctx()),
          HutatsuSiteGateDecision.allowed);
    });

    test('visibilitas: kosong total / filter default / 18+', () {
      expect(visibleHutatsuSites(ctx(kids: true, adult: true)), isEmpty);
      expect(visibleHutatsuSites(ctx(incognito: true)), isEmpty);
      expect(visibleHutatsuSites(ctx(identity: false)), isEmpty);
      // Default: hanya film/drakor bukan-NSFW (8).
      expect(visibleHutatsuSites(ctx()), hasLength(8));
      expect(visibleHutatsuSites(ctx(adult: true)), hasLength(30));
    });
  });

  group('manifest resmi', () {
    test('round-trip fixture manifest bawaan', () {
      final raw = jsonEncode(hutatsuSiteManifestJson());
      final result = parseHutatsuSiteManifest(raw);
      expect(result.ok, isTrue, reason: '${result.reject}');
      expect(result.entries, hasLength(30));
      expect(result.entries.first.id, hutatsuSiteRegistry.first.id);
    });

    Map<String, dynamic> fixture() =>
        jsonDecode(jsonEncode(hutatsuSiteManifestJson()))
            as Map<String, dynamic>;

    test('komunitas, schema asing, field asing ditolak', () {
      final community = fixture()..['source'] = 'community';
      expect(parseHutatsuSiteManifest(jsonEncode(community)).reject,
          HutatsuSiteManifestReject.notOfficial);
      final schema = fixture()..['schemaVersion'] = 2;
      expect(parseHutatsuSiteManifest(jsonEncode(schema)).reject,
          HutatsuSiteManifestReject.wrongSchema);
      final extra = fixture()..['apiKey'] = 'x';
      expect(parseHutatsuSiteManifest(jsonEncode(extra)).reject,
          HutatsuSiteManifestReject.unknownField);
      final dupKey = jsonEncode(fixture())
          .replaceFirst('"source":"official"',
              '"source":"community","source":"official"');
      expect(parseHutatsuSiteManifest(dupKey).reject,
          HutatsuSiteManifestReject.malformed);
      final empty = fixture()..['entries'] = <Object?>[];
      expect(parseHutatsuSiteManifest(jsonEncode(empty)).reject,
          HutatsuSiteManifestReject.badEntry);
      expect(parseHutatsuSiteManifest('bukan json').reject,
          HutatsuSiteManifestReject.malformed);
      expect(parseHutatsuSiteManifest('x' * (256 * 1024 + 1)).reject,
          HutatsuSiteManifestReject.tooLarge);
    });

    test('blacklist, duplikat, enum rusak ditolak', () {
      final blocked = fixture();
      (blocked['entries'] as List).first['host'] = 'sub.animeindo.cloud';
      expect(parseHutatsuSiteManifest(jsonEncode(blocked)).reject,
          HutatsuSiteManifestReject.blacklist);
      final dup = fixture();
      (dup['entries'] as List)[1]['id'] =
          (dup['entries'] as List).first['id'];
      expect(parseHutatsuSiteManifest(jsonEncode(dup)).reject,
          HutatsuSiteManifestReject.duplicate);
      final badEnum = fixture();
      (badEnum['entries'] as List).first['video'] = 'pasti-bisa';
      expect(parseHutatsuSiteManifest(jsonEncode(badEnum)).reject,
          HutatsuSiteManifestReject.badEntry);
      final missing = fixture();
      ((missing['entries'] as List).first as Map).remove('note');
      expect(parseHutatsuSiteManifest(jsonEncode(missing)).reject,
          HutatsuSiteManifestReject.unknownField);
    });
  });
}
