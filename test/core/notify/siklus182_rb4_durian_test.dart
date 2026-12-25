// Siklus182 durian: a valid profile id may be up to 128
// chars (isValidProfileId, LAN-transfer adoption), but the
// announcement profile stamp capped at 64 and truncated.
// A personal row for a 65-128 char profile was stamped
// with only its first 64 chars: hidden from its own owner
// forever, untouched by purgeProfile(full id) after the
// profile was deleted, and colliding with any other
// profile sharing that 64-char prefix. The stamp cap now
// matches the valid-id ceiling, and an oversized stamp
// folds to a stable marker that can never equal a live
// profile id instead of truncating into one.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  late AnnouncementStore feed;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('siklus182_durian');
    Hive.init(dir.path);
    await AnnouncementStore.init();
    feed = AnnouncementStore();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Map<String, dynamic> row(String id, String profileId) => {
        'id': id,
        'title': 'Judul',
        'body': 'Body',
        'type': 'episode',
        'profileId': profileId,
        'seen': false,
        'receivedAt': 1767225600000,
      };

  test('valid 100-char profile stamp survives verbatim and purges',
      () async {
    final profileId = 'p' * 100;
    expect(AnnouncementStore.cleanRow(row('n-100', profileId))['profileId'],
        profileId);
    expect(Announcement.fromMap(row('n-100', profileId)).profileId,
        profileId);
    await feed.saveNew(
      Announcement(
        id: const EntityId('n-100'),
        title: 'Judul',
        body: 'Body',
        type: 'episode',
        profileId: profileId,
      ),
      1767225600000,
    );
    expect(feed.rows().single['profileId'], profileId);
    await feed.purgeProfile(profileId);
    expect(feed.rows(), isEmpty);
  });

  test('oversized stamp never truncates into a live profile id', () {
    final liveId = 'a' * 128;
    final clean =
        AnnouncementStore.cleanRow(row('n-over', '${liveId}b'));
    final stamp = clean['profileId'] as String;
    expect(stamp, isNot(liveId));
    expect(stamp.length, AnnouncementCaps.maxProfileIdLength);
    expect(stamp.endsWith('~'), isTrue);
    // Idempotent: re-cleaning the stored stamp (restore,
    // backup, sync round-trip) yields the same stamp.
    expect(AnnouncementStore.cleanRow(clean)['profileId'], stamp);
    expect(Announcement.fromMap(clean).profileId, stamp);
  });
}
