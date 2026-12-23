import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/streaming_service.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/features/home/streaming_service_open.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// RB4 siklus 36 (jarum review35 sisa penulis): home phone+TV
/// `_openStreamingService` swallowed the first-page error into
/// an empty grid, with no busy guard, deadline or push catch.
/// The shared opener is pinned here; both homes call it.
void main() {
  const service = StreamingService(
    id: EntityNumericId(8),
    name: 'Netflix',
    logoPath: null,
    priority: 1,
  );
  const item = MediaItem(
    id: EntityId('1'),
    title: 'Dune',
    url: WebUrl('/dune'),
    type: ProviderType.anime,
    sourceId: SourceId('test'),
  );

  test('fetch throw: honest error, no empty grid pushed', () async {
    final opener = StreamingServiceOpener();
    var pushes = 0;
    var errors = 0;
    await opener.open(
      service: service,
      fetchFirst: (_) async => throw StateError('metadata down'),
      push: (_, _) async => pushes++,
      showError: () => errors++,
      isMounted: () => true,
    );
    expect(pushes, 0);
    expect(errors, 1);
    expect(opener.busy, isFalse, reason: 'busy released for retry');
  });

  test('fetch hang hits deadline: error, late result discarded',
      () async {
    final opener = StreamingServiceOpener();
    final late = Completer<List<MediaItem>>();
    var pushes = 0;
    var errors = 0;
    await opener.open(
      service: service,
      fetchFirst: (_) => late.future,
      push: (_, _) async => pushes++,
      showError: () => errors++,
      isMounted: () => true,
      timeout: const Duration(milliseconds: 50),
    );
    expect(pushes, 0);
    expect(errors, 1);
    expect(opener.busy, isFalse);

    late.complete(const [item]);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(pushes, 0, reason: 'late completion never pushes');
    expect(errors, 1, reason: 'no second error');
  });

  test('double open while fetching runs fetch and push once',
      () async {
    final opener = StreamingServiceOpener();
    final gate = Completer<List<MediaItem>>();
    var fetches = 0;
    var pushes = 0;
    Future<void> open() => opener.open(
      service: service,
      fetchFirst: (_) {
        fetches++;
        return gate.future;
      },
      push: (_, _) async => pushes++,
      showError: () {},
      isMounted: () => true,
    );
    final first = open();
    await open(); // repeat tap while busy: ignored at once
    expect(fetches, 1);
    gate.complete(const [item]);
    await first;
    expect(pushes, 1);
    expect(opener.busy, isFalse);
  });

  test('busy is held across the push, released after it', () async {
    final opener = StreamingServiceOpener();
    final gate = Completer<void>();
    var fetches = 0;
    final opening = opener.open(
      service: service,
      fetchFirst: (_) async {
        fetches++;
        return const [item];
      },
      push: (_, _) => gate.future,
      showError: () {},
      isMounted: () => true,
    );
    await Future<void>.delayed(Duration.zero);
    expect(opener.busy, isTrue, reason: 'route still open');
    await opener.open(
      service: service,
      fetchFirst: (_) async {
        fetches++;
        return const [item];
      },
      push: (_, _) async {},
      showError: () {},
      isMounted: () => true,
    );
    expect(fetches, 1, reason: 'repeat tap ignored across push');
    gate.complete();
    await opening;
    expect(opener.busy, isFalse);
  });

  test('push throw: honest error, busy released', () async {
    final opener = StreamingServiceOpener();
    var errors = 0;
    await opener.open(
      service: service,
      fetchFirst: (_) async => const [item],
      push: (_, _) async => throw StateError('router down'),
      showError: () => errors++,
      isMounted: () => true,
    );
    expect(errors, 1);
    expect(opener.busy, isFalse);
  });

  test('success pushes first page with the wp browse handle',
      () async {
    final opener = StreamingServiceOpener();
    List<MediaItem>? pushed;
    BrowseMore? handle;
    var errors = 0;
    await opener.open(
      service: service,
      fetchFirst: (_) async => const [item],
      push: (first, more) async {
        pushed = first;
        handle = more;
      },
      showError: () => errors++,
      isMounted: () => true,
    );
    expect(pushed, const [item]);
    expect(handle?.kind, 'zm_video');
    expect(handle?.categoryId, isNotNull);
    expect(errors, 0);
  });

  test('unmounted after fetch: no push, no error', () async {
    final opener = StreamingServiceOpener();
    var pushes = 0;
    var errors = 0;
    await opener.open(
      service: service,
      fetchFirst: (_) async => const [item],
      push: (_, _) async => pushes++,
      showError: () => errors++,
      isMounted: () => false,
    );
    expect(pushes, 0);
    expect(errors, 0);
    expect(opener.busy, isFalse);
  });

  // RB4 siklus 37 (jarum review36): after the deadline busy
  // releases while the stale fetch still hangs underneath
  // (timeout is not cancel; CancelToken stays a core papan
  // item). A retry must work concurrently, and the stale
  // fetch settling late — here with an error — must not push,
  // error again, or go unhandled.
  test('after deadline retry runs while stale fetch hangs, '
      'late throw discarded', () async {
    final opener = StreamingServiceOpener();
    final stale = Completer<List<MediaItem>>();
    var fetches = 0;
    var pushes = 0;
    var errors = 0;
    await opener.open(
      service: service,
      fetchFirst: (_) {
        fetches++;
        return stale.future;
      },
      push: (_, _) async => pushes++,
      showError: () => errors++,
      isMounted: () => true,
      timeout: const Duration(milliseconds: 50),
    );
    expect(errors, 1, reason: 'deadline error shown once');
    expect(opener.busy, isFalse,
        reason: 'busy released despite stale fetch underneath');

    await opener.open(
      service: service,
      fetchFirst: (_) async {
        fetches++;
        return const [item];
      },
      push: (_, _) async => pushes++,
      showError: () => errors++,
      isMounted: () => true,
      timeout: const Duration(milliseconds: 50),
    );
    expect(fetches, 2, reason: 'retry fetched concurrently');
    expect(pushes, 1, reason: 'retry pushed its first page');
    expect(errors, 1);

    stale.completeError(StateError('stale metadata down'));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(pushes, 1, reason: 'late throw never pushes');
    expect(errors, 1, reason: 'late throw shows no second error');
    expect(opener.busy, isFalse);
  });
}
