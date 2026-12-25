// Siklus125 durian: concurrent background receipts must not
// break the marker cap or the per-message dedupe. Production
// builds a fresh PushBackgroundInbox per message over the
// same directory, so the pins use that shape.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/push_background_inbox.dart';

void main() {
  late Directory dir;
  late Directory inboxDir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('siklus125_durian');
    inboxDir = Directory('${dir.path}/inbox');
  });
  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('concurrent flood across instances stays at the cap',
      () async {
    final results = await Future.wait([
      for (var i = 0; i < 80; i++)
        PushBackgroundInbox(inboxDir).mark('m$i'),
    ]);
    expect(
      results.where((r) => r).length,
      PushBackgroundInbox.maxMarkers,
    );
    final files = await inboxDir
        .list()
        .where((e) => e.path.endsWith('.mark'))
        .length;
    expect(files, PushBackgroundInbox.maxMarkers);
    expect(
      await PushBackgroundInbox(inboxDir).drain(),
      PushBackgroundInbox.maxMarkers,
    );
  });

  test('concurrent re-delivery of one message marks once',
      () async {
    final results = await Future.wait([
      for (var i = 0; i < 10; i++)
        PushBackgroundInbox(inboxDir).mark('same1'),
    ]);
    expect(results.where((r) => r).length, 1);
    expect(await PushBackgroundInbox(inboxDir).drain(), 1);
  });

  test('sequential valid, dedupe and malformed are unchanged',
      () async {
    final inbox = PushBackgroundInbox(inboxDir);
    expect(await inbox.mark('abc123'), isTrue);
    expect(await inbox.mark('abc123'), isFalse);
    expect(await inbox.mark('../escape'), isFalse);
    expect(await inbox.drain(), 1);
  });
}
