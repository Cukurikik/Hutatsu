import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/schedule/next_episode_countdown.dart';
import 'package:hutatsu/core/time/clock.dart';
import 'package:hutatsu/core/widget/continue_widget_snapshot.dart';
import 'package:hutatsu/core/widget/next_episode_widget_service.dart';

void main() {
  final now = DateTime.utc(2026, 12, 20, 12);
  final candidate = NextReleaseCandidate(
    identity: 'src|show/1',
    title: 'Secret Show',
    episode: 12,
    airsAtUtc: now.add(const Duration(hours: 5)),
    sourceId: null,
  );

  ({
    NextEpisodeWidgetService service,
    List<Map<String, Object?>> sent,
    void Function({bool? incognito, bool? loaded, bool? optIn}) set,
  })
  harness({
    List<NextReleaseCandidate> Function()? load,
    void Function()? onLoad,
  }) {
    var incognitoState = false;
    var loadedState = true;
    var optInState = false;
    final sent = <Map<String, Object?>>[];
    final service = NextEpisodeWidgetService(
      gate: () => ContinueWidgetGate(
        incognito: incognitoState,
        identityLoaded: loadedState,
        showTitlesOptIn: optInState,
      ),
      candidates: () {
        onLoad?.call();
        return load != null ? load() : [candidate];
      },
      labels: () => NextEpisodeWidgetLabels.english,
      sender: (payload) async => sent.add(payload),
      platform: const PlatformInfo.android(),
      isTv: () => false,
      clock: FakeClock(now),
    );
    return (
      service: service,
      sent: sent,
      set: ({bool? incognito, bool? loaded, bool? optIn}) {
        if (incognito != null) incognitoState = incognito;
        if (loaded != null) loadedState = loaded;
        if (optIn != null) optInState = optIn;
      },
    );
  }

  test('pushes a generic update by default (no title on the wire)', () async {
    final h = harness();
    await h.service.pushNow();
    expect(h.sent, hasLength(1));
    expect(h.sent.single['kind'], 'generic');
    expect(h.sent.single.toString(), isNot(contains('Secret')));
  });

  test('incognito clears', () async {
    final h = harness();
    h.set(incognito: true);
    await h.service.pushNow();
    expect(h.sent.single['kind'], 'clear');
  });

  test('unloaded identity clears', () async {
    final h = harness();
    h.set(loaded: false);
    await h.service.pushNow();
    expect(h.sent.single['kind'], 'clear');
  });

  test('opt-in alone never titles an unproven source', () async {
    final h = harness();
    h.set(optIn: true);
    await h.service.pushNow();
    expect(h.sent.last['kind'], 'generic');
    expect(h.sent.last.toString(), isNot(contains('Secret')));
  });

  test('identical refreshes are deduped', () async {
    final h = harness();
    await h.service.pushNow();
    await h.service.pushNow();
    expect(h.sent, hasLength(1));
  });

  test('a failed load clears instead of leaving a stale episode', () async {
    final h = harness(load: () => throw StateError('offline'));
    await h.service.pushNow();
    expect(h.sent.single['kind'], 'clear');
  });

  test('no followed candidate pushes empty', () async {
    final h = harness(load: () => const []);
    await h.service.pushNow();
    expect(h.sent.single['kind'], 'empty');
  });

  test('Dart/Kotlin/XML/manifest contract stays in sync', () {
    String read(String path) => File(path).readAsStringSync();
    final transport = read(
      'lib/core/widget/next_episode_widget_transport.dart',
    );
    final kotlin = read(
      'android/app/src/main/kotlin/com/hutatsu/app/NextEpisodeWidget.kt',
    );
    final manifest = read('android/app/src/main/AndroidManifest.xml');
    final info = read(
      'android/app/src/main/res/xml/widget_next_episode_wide_info.xml',
    );
    expect(transport, contains("'hutatsu_next_'"));
    expect(kotlin, contains('"hutatsu_next_"'));
    expect(kotlin, contains('"generic"'));
    expect(kotlin, contains('"titled"'));
    expect(manifest, contains('.NextEpisodeWidgetWide'));
    expect(manifest, contains('android:exported="false"'));
    expect(info, contains('android:updatePeriodMillis="1800000"'));
  });
}
