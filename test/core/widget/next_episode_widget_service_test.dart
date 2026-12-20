import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/next_episode_countdown.dart';
import 'package:hutatsu/core/widget/next_episode_widget_service.dart';

void main() {
  final now = DateTime.utc(2026, 12, 20, 12);
  final candidate = NextReleaseCandidate(
    title: 'Secret Show',
    episode: 12,
    airsAt: now.add(const Duration(hours: 5)),
  );

  ({
    NextEpisodeWidgetService service,
    List<(String, Map<String, Object?>?)> sent,
    void Function({bool? incognito, bool? loaded, bool? optIn, String? id})
    set,
  })
  harness({
    Future<NextReleaseCandidate?> Function(DateTime)? load,
    void Function()? onLoad,
  }) {
    var incognitoState = false;
    var loadedState = true;
    var optInState = false;
    var idState = 'owner:default';
    final sent = <(String, Map<String, Object?>?)>[];
    final service = NextEpisodeWidgetService(
      sender: (method, args) async => sent.add((method, args)),
      incognitoOn: () => incognitoState,
      identityLoaded: () => loadedState,
      identityKey: () => idState,
      showTitleOptIn: () => optInState,
      loadCandidate: (at) async {
        onLoad?.call();
        return load != null ? load(at) : candidate;
      },
      now: () => now,
      isTv: () => false,
    );
    return (
      service: service,
      sent: sent,
      set: ({bool? incognito, bool? loaded, bool? optIn, String? id}) {
        if (incognito != null) incognitoState = incognito;
        if (loaded != null) loadedState = loaded;
        if (optIn != null) optInState = optIn;
        if (id != null) idState = id;
      },
    );
  }

  test('pushes a generic update by default (no title on the wire)', () async {
    final h = harness();
    await h.service.refresh();
    expect(h.sent, hasLength(1));
    expect(h.sent.single.$1, 'update');
    expect(h.sent.single.$2?['kind'], 'generic');
    expect(h.sent.single.$2.toString(), isNot(contains('Secret')));
  });

  test('incognito clears without fetching anything', () async {
    var loads = 0;
    final h = harness(onLoad: () => loads++);
    h.set(incognito: true);
    await h.service.refresh();
    expect(loads, 0);
    expect(h.sent.single.$1, 'clear');
  });

  test('unloaded identity clears without fetching', () async {
    var loads = 0;
    final h = harness(onLoad: () => loads++);
    h.set(loaded: false);
    await h.service.refresh();
    expect(loads, 0);
    expect(h.sent.single.$1, 'clear');
  });

  test('opt-in pushes the title; turning it off downgrades', () async {
    final h = harness();
    h.set(optIn: true);
    await h.service.refresh();
    expect(h.sent.last.$2?['kind'], 'titled');
    expect(h.sent.last.$2?['title'], 'Secret Show');
    h.set(optIn: false);
    await h.service.refresh();
    expect(h.sent.last.$2?['kind'], 'generic');
    expect(h.sent.last.$2?.containsKey('title'), isFalse);
  });

  test('identical refreshes are deduped', () async {
    final h = harness();
    await h.service.refresh();
    await h.service.refresh();
    expect(h.sent, hasLength(1));
  });

  test('a failed load clears instead of leaving a stale episode', () async {
    final h = harness(load: (_) async => throw StateError('offline'));
    await h.service.refresh();
    expect(h.sent.single.$1, 'clear');
  });

  test('identity change mid-fetch never sends the old episode', () async {
    late void Function({String? id}) setId;
    final h = harness(
      load: (_) async {
        setId(id: 'other:default');
        return candidate;
      },
    );
    setId = ({String? id}) => h.set(id: id);
    await h.service.refresh();
    expect(h.sent, isEmpty);
  });

  test('no followed candidate pushes empty', () async {
    final h = harness(load: (_) async => null);
    await h.service.refresh();
    expect(h.sent.single.$2?['kind'], 'empty');
  });

  test('Dart/Kotlin/XML/manifest contract stays in sync', () {
    String read(String path) => File(path).readAsStringSync();
    final service = read('lib/core/widget/next_episode_widget_service.dart');
    final kotlin = read(
      'android/app/src/main/kotlin/com/hutatsu/app/NextEpisodeWidget.kt',
    );
    final manifest = read('android/app/src/main/AndroidManifest.xml');
    final info = read(
      'android/app/src/main/res/xml/widget_next_episode_wide_info.xml',
    );
    final main = read(
      'android/app/src/main/kotlin/com/hutatsu/app/MainActivity.kt',
    );
    expect(service, contains("'hutatsu/next_episode_widget'"));
    expect(kotlin, contains('"hutatsu/next_episode_widget"'));
    expect(kotlin, contains('"generic"'));
    expect(kotlin, contains('"titled"'));
    expect(manifest, contains('.NextEpisodeWidgetWide'));
    expect(manifest, contains('android:exported="false"'));
    expect(info, contains('android:updatePeriodMillis="1800000"'));
    expect(main, contains('NextEpisodeWidget.register'));
    // New widget surface carries no legacy branding.
    for (final text in [service, kotlin]) {
      expect(text.toLowerCase(), isNot(contains('zangetsu')));
      expect(text.toLowerCase(), isNot(contains('spyou')));
    }
  });
}
