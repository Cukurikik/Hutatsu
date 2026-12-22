import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/opds/opds_client.dart';
import 'package:hutatsu/core/storage/profile_key_value_store.dart';
import 'package:hutatsu/core/translation/translation_settings.dart';
import 'package:hutatsu/features/detail/detail_hero_meta.dart';
import 'package:hutatsu/features/watch_together/ui/room_panel.dart';
import 'package:hutatsu/features/watch_together/watch_chat_moderation.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

class _Kv implements ProfileKeyValueStore {
  final Map<String, String> data = {};
  int writes = 0;
  @override
  Future<String?> read(String key) async => data[key];
  @override
  Future<void> write(String key, String value) async {
    writes++;
    data[key] = value;
  }

  @override
  Future<void> delete(String key) async => data.remove(key);
}

class _Secure implements OpdsSecureStorage {
  final Map<String, String> data = {};
  @override
  Future<String?> read({required String key}) async => data[key];
  @override
  Future<void> write({required String key, required String value}) async =>
      data[key] = value;
  @override
  Future<void> delete({required String key}) async => data.remove(key);
}

Widget _app(Widget child) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('id'),
      home: Scaffold(body: Center(child: child)),
    );

void main() {
  group('AY8 mute KV wiring: live identity', () {
    test('singleton born before login persists once identity loads',
        () async {
      final kv = _Kv();
      var identity = const WatchMuteIdentity();
      final mod = WatchChatModeration(store: kv, identity: () => identity);
      await mod.mute('user-x'); // unloaded: session only, no write
      expect(kv.writes, 0);
      identity =
          const WatchMuteIdentity(ownerKey: 'owner1', profileId: 'profA');
      await mod.load();
      expect(mod.isMuted('user-x'), isFalse,
          reason: 'session mute must not leak into the loaded profile');
      await mod.mute('user-y');
      expect(kv.writes, 1);
      final reloaded = WatchChatModeration(
          store: kv,
          identity: () =>
              const WatchMuteIdentity(ownerKey: 'owner1', profileId: 'profA'));
      await reloaded.load();
      expect(reloaded.isMuted('user-y'), isTrue);
    });

    test('profile switch reloads, never leaks or clobbers other profile',
        () async {
      final kv = _Kv();
      var identity =
          const WatchMuteIdentity(ownerKey: 'owner1', profileId: 'profA');
      final mod = WatchChatModeration(store: kv, identity: () => identity);
      await mod.mute('user-a');
      identity =
          const WatchMuteIdentity(ownerKey: 'owner1', profileId: 'profB');
      expect(mod.isMuted('user-a'), isFalse,
          reason: 'stale profile list must not filter profile B chat');
      await mod.mute('user-b');
      identity =
          const WatchMuteIdentity(ownerKey: 'owner1', profileId: 'profA');
      await mod.load();
      expect(mod.isMuted('user-a'), isTrue);
      expect(mod.isMuted('user-b'), isFalse);
    });

    test('incognito toggle: session mute never writes, exit reloads',
        () async {
      final kv = _Kv();
      var identity = const WatchMuteIdentity(
          ownerKey: 'owner1', profileId: 'profA', incognito: true);
      final mod = WatchChatModeration(store: kv, identity: () => identity);
      await mod.mute('user-x');
      expect(kv.writes, 0);
      expect(mod.isMuted('user-x'), isTrue);
      identity =
          const WatchMuteIdentity(ownerKey: 'owner1', profileId: 'profA');
      await mod.load();
      expect(mod.isMuted('user-x'), isFalse);
      expect(kv.writes, 0);
    });

    test('guest/unloaded identity never writes', () async {
      final kv = _Kv();
      final mod = WatchChatModeration(
          store: kv, identity: () => const WatchMuteIdentity());
      await mod.mute('user-x');
      await mod.unmute('user-x');
      expect(kv.writes, 0);
      expect(kv.data, isEmpty);
    });
  });

  group('AY8 room participant mute action', () {
    test('never self or empty, toggles by muted state', () {
      expect(
          roomParticipantMuteAction(
              selfId: 'me', participantId: 'me', muted: false),
          RoomMuteAction.none);
      expect(
          roomParticipantMuteAction(
              selfId: 'me', participantId: '', muted: false),
          RoomMuteAction.none);
      expect(
          roomParticipantMuteAction(
              selfId: '', participantId: 'other', muted: false),
          RoomMuteAction.none);
      expect(
          roomParticipantMuteAction(
              selfId: 'me', participantId: 'other', muted: false),
          RoomMuteAction.mute);
      expect(
          roomParticipantMuteAction(
              selfId: 'me', participantId: 'other', muted: true),
          RoomMuteAction.unmute);
    });
  });

  group('AY8 hero rating source', () {
    test('IMDb wins and is named; tracker score names its source', () {
      expect(
          detailHeroRatingSource(
              imdbRating: '8.5', score: 74, scoreSource: 'AniList'),
          'IMDb');
      expect(detailHeroRatingSource(score: 74, scoreSource: ' AniList '),
          'AniList');
      expect(detailHeroRatingSource(score: 74), isNull);
      expect(detailHeroRatingSource(score: 0, scoreSource: 'AniList'),
          isNull);
      expect(detailHeroRatingSource(imdbRating: '42', score: 80,
          scoreSource: 'MAL'), 'MAL');
      expect(detailHeroRatingSource(score: 74, scoreSource: '  '), isNull);
    });

    testWidgets('hero shows rating with its source', (tester) async {
      await tester.pumpWidget(_app(const DetailHeroMeta(
        score: 74,
        scoreSource: 'AniList',
        year: '2026',
        genres: ['Action'],
      )));
      expect(find.text('7.4'), findsOneWidget);
      expect(
          find.byKey(const ValueKey('detail-hero-rating-source')),
          findsOneWidget);
      expect(find.text('· AniList'), findsOneWidget);
    });

    testWidgets('hero without source invents none', (tester) async {
      await tester.pumpWidget(_app(const DetailHeroMeta(score: 74)));
      expect(find.text('7.4'), findsOneWidget);
      expect(find.byKey(const ValueKey('detail-hero-rating-source')),
          findsNothing);
    });
  });

  group('AY8 jarum AY6: OPDS origin + metadata host guard', () {
    test('metadata/link-local hosts rejected, LAN catalog allowed', () {
      for (final bad in [
        'https://169.254.169.254/latest/meta-data',
        'https://169.254.1.1/opds',
        'https://[fe80::1]/opds',
        'https://0.0.0.0/opds',
        'https://2852039166/opds',
      ]) {
        expect(OpdsConfig(enabled: true, baseUrl: bad).normalizedBaseUrl,
            isNull, reason: bad);
        expect(TranslationSettings.normalizeInstanceBaseUrl(bad), isNull,
            reason: bad);
      }
      // A home LAN catalog is a legitimate explicit opt-in.
      expect(
          const OpdsConfig(
                  enabled: true, baseUrl: 'https://192.168.1.10:8443/opds')
              .normalizedBaseUrl,
          isNotNull);
    });

    test('Basic credentials only to the exact configured origin', () async {
      final secure = _Secure();
      final seen = <Map<String, String>>[];
      final client = OpdsClient(
        config: const OpdsConfig(
          enabled: true,
          baseUrl: 'https://cat.example:8443/opds',
          username: 'reader',
        ),
        secureStorage: secure,
        fetcher: (uri, headers) async {
          seen.add(headers);
          return const OpdsHttpResponse(
              statusCode: 200,
              body: '<feed xmlns="http://www.w3.org/2005/Atom">'
                  '<title>T</title></feed>');
        },
      );
      await client.savePassword('secret-pw');
      await client.fetchCatalog('https://cat.example:8443/opds/page2');
      expect(seen.last.containsKey('Authorization'), isTrue);
      await client.fetchCatalog('https://cat.example:9443/opds/page2');
      expect(seen.last.containsKey('Authorization'), isFalse,
          reason: 'different port = different origin, no credentials');
      await client.fetchCatalog('https://other.example:8443/opds');
      expect(seen.last.containsKey('Authorization'), isFalse);
    });
  });
}
