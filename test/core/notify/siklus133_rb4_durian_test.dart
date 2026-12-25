import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/notify/inbox_gate.dart';
import 'package:hutatsu/core/notify/inbox_log.dart';

/// Siklus133 RB4 durian: recordExtensionsUpdated must never write
/// a body parseExtensionBody rejects. A negative or over-cap count
/// on one side used to slip past the both-non-positive gate and
/// land as '-1|2' / '100001|0', so the inbox screen fell back to
/// plain text and the real count was lost.
void main() {
  late Directory dir;
  late AnnouncementStore store;
  late InboxLog log;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('inbox-s133');
    Hive.init(dir.path);
    await AnnouncementStore.init();
    store = AnnouncementStore();
    log = InboxLog(
      store,
      context: () => const InboxContext(
        identityLoaded: true,
        isKids: false,
        incognito: false,
        profileId: 'adult-1',
      ),
    );
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('negative updated with real deferred stays parseable', () async {
    await log.recordExtensionsUpdated(
      eventKey: 'neg-updated',
      updated: -1,
      deferred: 2,
    );
    final a = store.all().single;
    expect(parseExtensionBody(a.body), (updated: 0, deferred: 2));
  });

  test('negative deferred with real updated stays parseable', () async {
    await log.recordExtensionsUpdated(
      eventKey: 'neg-deferred',
      updated: 3,
      deferred: -5,
    );
    final a = store.all().single;
    expect(parseExtensionBody(a.body), (updated: 3, deferred: 0));
  });

  test('over-cap counts clamp to the parser bound', () async {
    await log.recordExtensionsUpdated(
      eventKey: 'over-cap',
      updated: 100001,
      deferred: 999999,
    );
    final a = store.all().single;
    expect(parseExtensionBody(a.body), (updated: 100000, deferred: 100000));
  });

  test('both counts non-positive still records nothing', () async {
    await log.recordExtensionsUpdated(
      eventKey: 'both-neg',
      updated: -2,
      deferred: -1,
    );
    expect(store.all(), isEmpty);
  });

  test('sane counts are kept exactly', () async {
    await log.recordExtensionsUpdated(
      eventKey: 'sane',
      updated: 3,
      deferred: 1,
    );
    final a = store.all().single;
    expect(a.body, '3|1');
    expect(parseExtensionBody(a.body), (updated: 3, deferred: 1));
  });
}
