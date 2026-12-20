import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/analytics/analytics.dart';
import 'package:hutatsu/core/analytics/detail_funnel_types.dart';
import 'package:hutatsu/core/analytics/push_funnel_types.dart';

// BE7: custom Analytics events are allowlist-only and ride the same
// fail-closed gate as screen views. No title/query/token can be a
// parameter, and incognito/Kids/guest/opt-out drop events entirely.

class FakeBackend implements AnalyticsBackend {
  @override
  Future<void> logDetailFunnel(DetailFunnelEvent event) async {}
  @override
  Future<void> logPushFunnel(PushFunnelEvent event) async {}
  final List<String> calls = [];
  final List<(String, Map<String, Object>)> events = [];

  @override
  Future<void> setConsent({required bool analytics}) async =>
      calls.add('consent:$analytics');

  @override
  Future<void> setCollectionEnabled(bool enabled) async =>
      calls.add('collection:$enabled');

  @override
  Future<void> clearUserId() async => calls.add('clearUserId');

  @override
  Future<void> resetData() async => calls.add('reset');

  @override
  Future<void> logScreenView(String screenName) async =>
      calls.add('screen:$screenName');

  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async {
    events.add((name, parameters));
  }
}

AnalyticsGate gate({
  bool identityLoaded = true,
  bool signedIn = true,
  bool isKids = false,
  bool incognito = false,
  bool optedOut = false,
}) => AnalyticsGate(
  firebaseReady: true,
  identityLoaded: identityLoaded,
  signedIn: signedIn,
  isKids: isKids,
  incognito: incognito,
  optedOut: optedOut,
  identityKey: signedIn ? 'account-a:adult' : null,
);

Future<void> flush() => Future<void>.delayed(Duration.zero);

void main() {
  late FakeBackend backend;

  setUp(() {
    backend = FakeBackend();
    Analytics.configureForTest(backend);
  });

  tearDown(Analytics.resetForTest);

  test('allowlisted events render static names and bucket params only', () {
    const received = PushReceivedEvent(
      source: PushEventSource.background,
      hasLink: true,
    );
    expect(received.name, 'push_received');
    expect(received.parameters, {'source': 'background', 'has_link': 1});
    const opened = PushOpenedEvent(
      source: PushEventSource.initial,
      hasLink: false,
    );
    expect(opened.name, 'push_opened');
    expect(opened.parameters, {'source': 'initial', 'has_link': 0});
    for (final event in [received, opened]) {
      expect(isSafeAnalyticsEvent(event.name, event.parameters), isTrue);
      // No key can carry user content.
      for (final key in event.parameters.keys) {
        expect(
          key,
          isNot(anyOf('title', 'query', 'url', 'token', 'id', 'name')),
        );
      }
    }
  });

  test('validation fails closed on anything resembling user content', () {
    // A title, a search query, a URL and a token as values.
    expect(
      isSafeAnalyticsEvent('push_received', {'source': 'My Secret Title'}),
      isFalse,
    );
    expect(
      isSafeAnalyticsEvent('search', {'query': 'naruto episode 12'}),
      isFalse,
    );
    expect(
      isSafeAnalyticsEvent('push_opened', {'url': 'https://example.com/x'}),
      isFalse,
    );
    expect(
      isSafeAnalyticsEvent('push_received', {
        'source': 'aVeryLongTokenValue1234567890abcdef',
      }),
      isFalse,
    );
    // Reserved prefixes, bad names, too many params, huge numbers.
    expect(isSafeAnalyticsEvent('firebase_custom', const {}), isFalse);
    expect(isSafeAnalyticsEvent('ga_custom', const {}), isFalse);
    expect(isSafeAnalyticsEvent('PushReceived', const {}), isFalse);
    expect(isSafeAnalyticsEvent('push received', const {}), isFalse);
    expect(
      isSafeAnalyticsEvent('ok_event', {
        for (var i = 0; i < 9; i++) 'p$i': 'x',
      }),
      isFalse,
    );
    expect(isSafeAnalyticsEvent('ok_event', {'count': 1000001}), isFalse);
    expect(isSafeAnalyticsEvent('ok_event', {'count': double.nan}), isFalse);
    expect(isSafeAnalyticsEvent('ok_event', {'source': 'foreground'}), isTrue);
  });

  test('open gate logs the event with exact name and parameters', () async {
    await Analytics.sync(gate());
    Analytics.logEvent(
      const PushReceivedEvent(
        source: PushEventSource.foreground,
        hasLink: false,
      ),
    );
    await flush();
    expect(backend.events, hasLength(1));
    expect(backend.events.single.$1, 'push_received');
    expect(backend.events.single.$2, {'source': 'foreground', 'has_link': 0});
  });

  test('closed gates drop events: opt-out, incognito, Kids, guest, unknown',
      () async {
    for (final closed in [
      gate(optedOut: true),
      gate(incognito: true),
      gate(isKids: true),
      gate(signedIn: false),
      gate(identityLoaded: false),
    ]) {
      Analytics.configureForTest(backend);
      backend.events.clear();
      await Analytics.sync(closed);
      expect(Analytics.enabled, isFalse);
      Analytics.logEvent(
        const PushOpenedEvent(source: PushEventSource.opened, hasLink: true),
      );
      await flush();
      expect(backend.events, isEmpty, reason: '${closed.reason}');
    }
  });

  test('event queued before opt-out is dropped, never lands after reset',
      () async {
    await Analytics.sync(gate());
    Analytics.logEvent(
      const PushReceivedEvent(
        source: PushEventSource.background,
        hasLink: true,
      ),
    );
    // Close synchronously before the queued operation flushes.
    final closing = Analytics.sync(gate(optedOut: true));
    await closing;
    await flush();
    expect(backend.events, isEmpty);
    expect(backend.calls, contains('reset'));
  });

  test('event after reopening under the same identity logs again', () async {
    await Analytics.sync(gate());
    await Analytics.sync(gate(incognito: true));
    Analytics.logEvent(
      const PushReceivedEvent(
        source: PushEventSource.foreground,
        hasLink: true,
      ),
    );
    await flush();
    expect(backend.events, isEmpty);
    await Analytics.sync(gate());
    Analytics.logEvent(
      const PushReceivedEvent(
        source: PushEventSource.foreground,
        hasLink: true,
      ),
    );
    await flush();
    expect(backend.events, hasLength(1));
  });
}
