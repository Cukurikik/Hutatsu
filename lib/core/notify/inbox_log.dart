import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../announce/announcement.dart';
import '../time/calendar_day.dart';
import '../time/clock.dart';
import 'inbox_gate.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Writes download and extension events into the notification
/// inbox (UX4), next to the episode alerts [EpisodeAlertLog]
/// already records and the announcements feed.
///
/// Rows are device-local (`localOnly`): a download that finished
/// on this phone is not news on another device, and an extension
/// update here says nothing about the extensions there, so sync
/// and backup leave them behind. Personal rows are stamped with
/// the active profile and gated at record time — a Kids or
/// incognito download leaves no title in the store at all.
///
/// Never throws: the inbox is a convenience and must not break a
/// download finishing or an update run completing.
class InboxLog {
  InboxLog(
    this._store, {
    required InboxContext Function() context,
    Clock? clock,
  }) : _context = context,
       _clock = clock ?? const SystemClock();

  final AnnouncementStore _store;
  final InboxContext Function() _context;

  /// Profile active right now, for callers that need to remember
  /// who started an event (the download observer).
  String get currentProfileId => _context().profileId;
  final Clock _clock;

  /// Display text from a source (show/chapter/extension names) is
  /// untrusted: strip control and bidi-override characters that
  /// could disguise a row, collapse whitespace, and let the store
  /// apply its length caps on top.
  static String sanitize(String raw) {
    final cleaned = raw
        .replaceAll(
          RegExp(r'[\x00-\x1f\x7f\u00ad\u034f\u061c\u180e\u200b-\u200f\u202a-\u202e\u2060\u2066-\u206f\ufff9-\ufffb]'),
          ' ',
        )
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return cleaned;
  }

  static String _hash(String seed) =>
      sha256.convert(utf8.encode(seed)).toString().substring(0, 32);

  String _date(DateTime when) => localDateString(when);

  /// One download reached a terminal state. [eventKey] makes the
  /// row id: the same terminal event recorded twice (observer
  /// restart, duplicate notify) is one row, while a retry that
  /// fails again carries a new key and is a new row. A row the
  /// user deleted stays deleted for that event.
  ///
  /// The raw engine error is deliberately not stored: it can carry
  /// file paths and signed URLs. The row says the download failed
  /// and names the episode; the Downloads screen holds the detail.
  Future<void> recordDownload({
    required String eventKey,
    required String showTitle,
    required String itemTitle,
    required bool done,
    String? ownerProfileId,
    ImageUrl? cover,
    Map<String, String>? coverHeaders,
    DateTime? at,
  }) async {
    try {
      final ctx = _context();
      if (!inboxMayRecordPersonal(ctx)) return;
      // A download owned by another profile (smart downloads run
      // across profile switches) must not be stamped with the
      // profile that happens to be active when it lands, and its
      // title must not be stored under the wrong owner. It simply
      // gets no inbox row; Downloads still shows it to its owner.
      if (ownerProfileId != null &&
          ownerProfileId.isNotEmpty &&
          ownerProfileId != ctx.profileId) {
        return;
      }
      final when = at ?? _clock.now();
      final title = sanitize(showTitle);
      await _store.saveNew(
        Announcement(
          id: EntityId('dl:${_hash(eventKey)}'),
          title: title.isEmpty ? 'Download' : title,
          // Structured body: '<done|failed>|<episode/chapter title>'.
          // The screen localizes the status word from the marker.
          body: '${done ? 'done' : 'failed'}|${sanitize(itemTitle)}',
          type: 'download',
          date: _date(when),
          imageUrl: (cover == null || cover.isEmpty) ? null : cover,
          imageHeaders: coverHeaders,
          profileId: ctx.profileId,
          localOnly: true,
        ),
        when.millisecondsSinceEpoch,
      );
    } catch (_) {}
  }

  /// Extensions were updated in the background, and/or deferred
  /// for explicit trust confirmation in Sources. One row per run
  /// outcome: [eventKey] is the run stamp, so re-recording the
  /// same run is a no-op and the next run is a new row.
  ///
  /// No profile stamp: extensions are device-level, and stamping
  /// the profile that happened to be active would hide the row
  /// from every other adult profile on the device.
  Future<void> recordExtensionsUpdated({
    required String eventKey,
    required int updated,
    int deferred = 0,
    DateTime? at,
  }) async {
    try {
      // Clamp each count into the range parseExtensionBody
      // accepts: a negative or over-cap side used to slip past
      // the both-non-positive gate and write a body ('-1|2',
      // '100001|0') the screen cannot parse, losing the real
      // count on the other side to plain-text fallback.
      final safeUpdated = updated.clamp(0, 100000);
      final safeDeferred = deferred.clamp(0, 100000);
      if (safeUpdated <= 0 && safeDeferred <= 0) return;
      final ctx = _context();
      if (!inboxMayRecordDevice(ctx)) return;
      final when = at ?? _clock.now();
      await _store.saveNew(
        Announcement(
          id: EntityId('ext:${_hash(eventKey)}'),
          title: 'Extensions updated',
          // Structured body: '<updated>|<deferred>'; the screen
          // localizes both counts.
          body: '$safeUpdated|$safeDeferred',
          type: 'extension',
          date: _date(when),
          localOnly: true,
        ),
        when.millisecondsSinceEpoch,
      );
    } catch (_) {}
  }
}

/// Parses a download row body.
/// Only the canonical form [InboxLog.recordDownload] writes: the
/// marker plus the sanitized item title. A whitespace-only title
/// or one sanitize would rewrite (leading or doubled spaces, tabs,
/// control or bidi characters) is a body this build did not write
/// (backup junk), so the screen falls back to plain text. The
/// empty title stays valid: sanitize can empty a title and the
/// screens render that case. One trailing space also stays: the
/// store caps the body at 4000 runes and can cut a canonical long
/// title right after a space.
({bool done, String itemTitle})? parseDownloadBody(String body) {
  final split = body.indexOf('|');
  if (split <= 0) return null;
  final marker = body.substring(0, split);
  if (marker != 'done' && marker != 'failed') return null;
  final itemTitle = body.substring(split + 1);
  final canonical = InboxLog.sanitize(itemTitle);
  if (itemTitle != canonical && itemTitle != '$canonical ') return null;
  if (itemTitle.isNotEmpty && canonical.isEmpty) return null;
  return (done: marker == 'done', itemTitle: itemTitle);
}

/// Parses an extension row body.
/// Only the canonical form [InboxLog.recordExtensionsUpdated]
/// writes: plain decimal counts, no sign/space/hex/leading-zero
/// variants int.tryParse would accept, in range, and not both
/// zero (the writer's gate never records that). Anything else is
/// a body this build did not write, so the screen falls back to
/// plain text.
({int updated, int deferred})? parseExtensionBody(String body) {
  final parts = body.split('|');
  if (parts.length != 2) return null;
  final canonical = RegExp(r'^(0|[1-9][0-9]*)$');
  if (!canonical.hasMatch(parts[0]) || !canonical.hasMatch(parts[1])) {
    return null;
  }
  final updated = int.tryParse(parts[0]);
  final deferred = int.tryParse(parts[1]);
  if (updated == null || deferred == null) return null;
  if (updated > 100000 || deferred > 100000) return null;
  if (updated == 0 && deferred == 0) return null;
  return (updated: updated, deferred: deferred);
}
