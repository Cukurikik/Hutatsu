import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/notify/inbox_gate.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Siklus137: leg Kids gate inbox notifikasi dicabut.
// Identity/incognito/profile-owner fail-closed tetap utuh.
void main() {
  test('pin137 inbox gate tanpa leg Kids, wiring bersih', () {
    for (final path in [
      'lib/core/notify/inbox_gate.dart',
      'lib/core/notify/inbox_context.dart',
      'lib/features/notify/subscriptions_screen.dart',
      'lib/features/notify/subscriptions_screen_tv.dart',
    ]) {
      final src = File(path).readAsStringSync();
      expect(src.contains('isKids'), isFalse, reason: path);
      expect(src.contains('kidsProfile'), isFalse, reason: path);
    }
  });

  Announcement row(String id, String type, {String? profileId}) =>
      Announcement(
        id: EntityId(id),
        title: 'T $id',
        body: 'B',
        type: type,
        profileId: profileId,
      );

  test('loaded identity sees own personal and device rows', () {
    const ctx = InboxContext(
      identityLoaded: true,
      incognito: false,
      profileId: 'viewer-1',
    );
    final items = [
      row('a', 'info'),
      row('b', 'episode', profileId: 'viewer-1'),
      row('c', 'download', profileId: 'viewer-1'),
      row('d', 'extension'),
    ];
    expect(inboxVisibleItems(items, ctx).map((a) => a.id.value),
        ['a', 'b', 'c', 'd']);
    expect(inboxMayRecordPersonal(ctx), isTrue);
    expect(inboxMayRecordDevice(ctx), isTrue);
  });

  test('identity and incognito still fail closed', () {
    const unloaded = InboxContext.unloaded;
    expect(inboxVisibleItems([row('a', 'info')], unloaded), isEmpty);
    expect(inboxMayRecordPersonal(unloaded), isFalse);
    expect(inboxMayRecordDevice(unloaded), isFalse);
    const incognito = InboxContext(
      identityLoaded: true,
      incognito: true,
      profileId: 'viewer-1',
    );
    final items = [
      row('a', 'episode', profileId: 'viewer-1'),
      row('b', 'extension'),
      row('c', 'info'),
    ];
    expect(inboxVisibleItems(items, incognito).map((a) => a.id.value),
        ['b', 'c']);
    expect(inboxMayRecordPersonal(incognito), isFalse);
    expect(inboxMayRecordDevice(incognito), isTrue);
  });

  test('another profile rows stay hidden, guest rows show', () {
    const ctx = InboxContext(
      identityLoaded: true,
      incognito: false,
      profileId: 'viewer-1',
    );
    final items = [
      row('a', 'episode', profileId: 'viewer-2'),
      row('b', 'episode', profileId: '__device_guest__'),
    ];
    expect(inboxVisibleItems(items, ctx).map((a) => a.id.value), ['b']);
  });
}
