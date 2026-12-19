import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/app_intents/handoff_activity.dart';
import 'package:hutatsu/core/app_intents/spotlight_index.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

MediaItem item({
  String title = 'Frieren',
  List<String> genres = const ['Fantasy', 'Adventure'],
  bool isAdult = false,
  String sourceId = 'src1',
}) => MediaItem(
  id: const EntityId('https://example.com/frieren'),
  title: title,
  genres: genres,
  isAdult: isAdult,
  url: const WebUrl('https://example.com/frieren'),
  type: ProviderType.anime,
  sourceId: SourceId(sourceId),
);

const openGate = SpotlightGate(supported: true, identityLoaded: true);

void main() {
  group('buildHandoffPayload', () {
    test('clean item publishes title + open deep link only', () {
      final payload = buildHandoffPayload(item(), gate: openGate);
      expect(payload, isNotNull);
      expect(payload!.title, 'Frieren');
      expect(payload.deepLink, startsWith('hutatsu://open?'));
      expect(payload.toMap()['activityType'], handoffActivityType);
      expect(payload.toMap().keys, {'activityType', 'title', 'deepLink'});
    });

    test('adult item or adult Detail proof never publishes', () {
      expect(buildHandoffPayload(item(isAdult: true), gate: openGate), isNull);
      expect(
        buildHandoffPayload(item(), gate: openGate, detailIsAdult: true),
        isNull,
      );
      expect(
        buildHandoffPayload(item(genres: const ['Hentai']), gate: openGate),
        isNull,
      );
    });

    test('incognito, unloaded identity, opt-out, non-iOS refuse', () {
      for (final gate in const [
        SpotlightGate(supported: true, identityLoaded: true, incognito: true),
        SpotlightGate(supported: true),
        SpotlightGate(supported: true, identityLoaded: true, optedIn: false),
        SpotlightGate(identityLoaded: true),
      ]) {
        expect(buildHandoffPayload(item(), gate: gate), isNull);
      }
    });

    test('kids: proven-safe only', () {
      const kids = SpotlightGate(
        supported: true,
        identityLoaded: true,
        isKids: true,
      );
      expect(buildHandoffPayload(item(), gate: kids), isNotNull);
      expect(buildHandoffPayload(item(genres: const []), gate: kids), isNull);
      expect(
        buildHandoffPayload(item(genres: const ['Ecchi']), gate: kids),
        isNull,
      );
    });
  });

  group('HandoffActivityService', () {
    test('publish dedupes, refused item clears, clear resigns', () async {
      final sent = <String?>[];
      final service = HandoffActivityService(
        sender: (p) async => sent.add(p?.title),
        gate: () => openGate,
      );
      service.publish(item());
      service.publish(item());
      await Future<void>.delayed(Duration.zero);
      expect(sent, ['Frieren']);

      service.publish(item(isAdult: true));
      await Future<void>.delayed(Duration.zero);
      expect(sent, ['Frieren', null]);

      service.publish(item());
      await Future<void>.delayed(Duration.zero);
      await service.clearNow();
      expect(sent, ['Frieren', null, 'Frieren', null]);
    });

    test('unsupported platform never sends', () async {
      var sends = 0;
      final service = HandoffActivityService(
        sender: (_) async => sends++,
        gate: () => const SpotlightGate(identityLoaded: true),
      );
      service.publish(item());
      await service.clearNow();
      expect(sends, 0);
    });

    test('sender failure forgets signature so publish retries', () async {
      var attempts = 0;
      final service = HandoffActivityService(
        sender: (_) async {
          attempts++;
          if (attempts == 1) throw StateError('native down');
        },
        gate: () => openGate,
      );
      service.publish(item());
      await Future<void>.delayed(Duration.zero);
      service.publish(item());
      await Future<void>.delayed(Duration.zero);
      expect(attempts, 2);
    });
  });
}
