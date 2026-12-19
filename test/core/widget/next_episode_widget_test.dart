import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/schedule/next_episode_countdown.dart';
import 'package:hutatsu/core/time/clock.dart';
import 'package:hutatsu/core/widget/continue_widget_snapshot.dart';
import 'package:hutatsu/core/widget/next_episode_widget_service.dart';
import 'package:hutatsu/core/widget/next_episode_widget_transport.dart';

void main() {
  group('NextEpisodeWidgetTransport.sanitized', () {
    const live = {
      'kind': 'generic',
      'title': 'Release schedule',
      'sub': 'Episode 12 · in 2d 3h',
      'episode': 12,
      'airsAtMs': '1798000000000',
    };

    test('live payload passes the allowlist only', () {
      final out = NextEpisodeWidgetTransport.sanitized({
        ...live,
        'source': 'safe-src',
        'show': '/show',
        'url': 'https://example.invalid',
        'owner': 'account-id',
      });
      expect(out.keys.toSet(), NextEpisodeWidgetTransport.keys.toSet());
      expect(out['kind'], 'generic');
      expect(out['episode'], 12);
      expect(out['airsAtMs'], '1798000000000');
    });

    test('clear and unknown kinds erase everything', () {
      for (final kind in ['clear', 'bogus', null]) {
        final out = NextEpisodeWidgetTransport.sanitized({
          ...live,
          'kind': kind,
        });
        expect(out.values.every((v) => v == null), isTrue, reason: '$kind');
      }
    });

    test('malformed episode or instant fails closed to empty', () {
      for (final bad in [
        {...live, 'episode': 0},
        {...live, 'episode': '12'},
        {...live, 'airsAtMs': 'not-a-number'},
        {...live, 'airsAtMs': '123'},
        {...live, 'airsAtMs': 1798000000000},
      ]) {
        final out = NextEpisodeWidgetTransport.sanitized(bad);
        expect(out['kind'], 'empty');
        expect(out['episode'], isNull);
        expect(out['airsAtMs'], isNull);
      }
    });

    test('empty downgrade erases the previous episode', () {
      final out = NextEpisodeWidgetTransport.sanitized({
        ...live,
        'kind': 'empty',
      });
      expect(out['episode'], isNull);
      expect(out['airsAtMs'], isNull);
    });

    test('titles are capped and control-stripped', () {
      final out = NextEpisodeWidgetTransport.sanitized({
        ...live,
        'title': 'A\nB${'x' * 200}',
      });
      final title = out['title'] as String;
      expect(title.contains('\n'), isFalse);
      expect(title.length, lessThanOrEqualTo(120));
    });

    test('send writes namespaced keys then updates the provider', () async {
      final saved = <String, Object?>{};
      final updated = <String>[];
      final transport = NextEpisodeWidgetTransport(
        save: (id, data) async {
          saved[id] = data;
          return true;
        },
        update: (name) async {
          updated.add(name);
          return true;
        },
      );
      await transport.send(live);
      expect(saved.keys, contains('hutatsu_next_kind'));
      expect(saved['hutatsu_next_episode'], 12);
      expect(updated, ['com.hutatsu.app.NextEpisodeWidgetWide']);
    });

    test('plugin refusal throws instead of claiming success', () async {
      final transport = NextEpisodeWidgetTransport(
        save: (id, data) async => false,
        update: (name) async => true,
      );
      expect(() => transport.send(live), throwsStateError);
    });
  });

  group('NextEpisodeWidgetService', () {
    final now = DateTime.utc(2026, 12, 20, 3, 45);

    NextEpisodeWidgetService service({
      required List<Map<String, Object?>> sent,
      List<NextReleaseCandidate> Function()? candidates,
      PlatformInfo platform = const PlatformInfo.android(),
      bool Function()? isTv,
    }) => NextEpisodeWidgetService(
      gate: () => const ContinueWidgetGate(identityLoaded: true),
      candidates:
          candidates ??
          () => [
            NextReleaseCandidate(
              identity: 'a|/x',
              episode: 12,
              airsAtUtc: now.add(const Duration(days: 1)),
            ),
          ],
      labels: () => NextEpisodeWidgetLabels.english,
      sender: (payload) async => sent.add(payload),
      platform: platform,
      isTv: isTv,
      clock: FakeClock(now),
    );

    test('pushes once, dedupes identical signature', () async {
      final sent = <Map<String, Object?>>[];
      final svc = service(sent: sent);
      await svc.pushNow();
      await svc.pushNow();
      expect(sent, hasLength(1));
      expect(sent.single['kind'], 'generic');
      expect(sent.single['episode'], 12);
    });

    test('clear lands and the next push rebuilds', () async {
      final sent = <Map<String, Object?>>[];
      final svc = service(sent: sent);
      await svc.pushNow();
      await svc.clearNow();
      await svc.pushNow();
      expect(sent.map((p) => p['kind']), ['generic', 'clear', 'generic']);
    });

    test('throwing candidate source clears instead of going stale',
        () async {
      final sent = <Map<String, Object?>>[];
      var fail = false;
      final svc = service(
        sent: sent,
        candidates: () {
          if (fail) throw StateError('store gone');
          return [
            NextReleaseCandidate(
              identity: 'a|/x',
              episode: 12,
              airsAtUtc: now.add(const Duration(days: 1)),
            ),
          ];
        },
      );
      await svc.pushNow();
      fail = true;
      await svc.pushNow();
      expect(sent.map((p) => p['kind']), ['generic', 'clear']);
    });

    test('unsupported platform and TV never send', () async {
      final sent = <Map<String, Object?>>[];
      await service(
        sent: sent,
        platform: const PlatformInfo.ios(),
      ).pushNow();
      await service(sent: sent, isTv: () => true).pushNow();
      expect(sent, isEmpty);
    });
  });
}
