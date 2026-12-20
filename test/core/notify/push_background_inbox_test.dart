// BE7 background receipt markers: content-free, deduped,
// capped, stale-discarded. No payload ever touches disk.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/push_background_inbox.dart';

void main() {
  late Directory dir;
  late PushBackgroundInbox inbox;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('push_inbox_test');
    inbox = PushBackgroundInbox(Directory('${dir.path}/inbox'));
  });
  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('mark then drain counts once and clears', () async {
    expect(await inbox.mark('abc123'), isTrue);
    expect(await inbox.mark('def456'), isTrue);
    expect(await inbox.drain(), 2);
    expect(await inbox.drain(), 0);
  });

  test('same message re-delivery dedupes by marker', () async {
    expect(await inbox.mark('abc123'), isTrue);
    expect(await inbox.mark('abc123'), isFalse);
    expect(await inbox.drain(), 1);
  });

  test('malformed marker names are refused (no path escape)',
      () async {
    expect(await inbox.mark('../escape'), isFalse);
    expect(await inbox.mark('a/b'), isFalse);
    expect(await inbox.mark(''), isFalse);
    expect(await inbox.mark('UPPER'), isFalse);
    expect(await inbox.drain(), 0);
  });

  test('marker files are empty: no payload at rest', () async {
    await inbox.mark('abc123');
    final files = await inbox.directory.list().toList();
    expect(files.length, 1);
    expect(await (files.single as File).length(), 0);
  });

  test('cap bounds a flooding sender', () async {
    for (var i = 0; i < PushBackgroundInbox.maxMarkers; i++) {
      expect(await inbox.mark('m$i'), isTrue);
    }
    expect(await inbox.mark('overflow'), isFalse);
    expect(await inbox.drain(), PushBackgroundInbox.maxMarkers);
  });

  test('stale and future-stamped markers drain uncounted',
      () async {
    await inbox.mark('fresh1');
    await inbox.mark('stale1');
    final stale = File('${inbox.directory.path}/stale1.mark');
    await stale.setLastModified(
      DateTime.now().subtract(const Duration(days: 29)),
    );
    expect(await inbox.drain(), 1);
    expect(await inbox.drain(), 0);
  });

  test('drain of a never-created inbox is zero', () async {
    expect(await inbox.drain(), 0);
  });
}
