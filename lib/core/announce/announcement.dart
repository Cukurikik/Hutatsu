import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/hive_key.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import '../time/clock.dart';
import 'package:hutatsu/core/collections/stable_sort.dart';


/// Hard caps for anything that arrives from outside the app: the public
/// announcements feed, a push, a backup file, or the cloud copy. The feed is
/// fetched on every launch, so an unbounded (or compromised) feed must not
/// be able to bloat the Hive box, hang launch parsing, or smuggle oversized
/// text/URLs/headers into the notifications list. Oversized identity fields
/// (id) reject the entry; display fields are truncated, never trusted raw.
class AnnouncementCaps {
  const AnnouncementCaps._();

  /// Whole feed body, checked before JSON decoding.
  static const int maxFeedBytes = 256 * 1024;

  /// Entries considered from one feed fetch.
  static const int maxFeedItems = 50;

  static const int maxIdLength = 128;
  static const int maxTitleLength = 200;
  static const int maxBodyLength = 4000;
  static const int maxActionLabelLength = 80;
  static const int maxDateLength = 32;
  static const int maxUrlLength = 2048;
  static const int maxHeaders = 8;
  static const int maxHeaderNameLength = 64;
  static const int maxHeaderValueLength = 512;

  /// Types the public feed may claim. `episode`, `download` and
  /// `extension` are minted locally only (UX4 inbox): a feed that
  /// could claim them could forge a personal-looking row.
  static const Set<String> feedTypes = {'info', 'warning', 'update'};

  /// Types a stored/backup row may carry (adds the local inbox rows).
  static const Set<String> storedTypes = {
    ...feedTypes,
    'episode',
    'download',
    'extension',
  };

  /// Hard ceiling on stored rows. A rotating feed, a push loop or
  /// a download storm must not grow the box without bound; the
  /// oldest rows are pruned (seen first) past this many.
  static const int maxStoredItems = 300;

  static const int maxProfileIdLength = 64;

  /// Profiles that may be recorded as having seen one row. A device
  /// has a handful of profiles; past this the oldest stamps are
  /// dropped rather than growing the row without bound.
  static const int maxSeenByProfiles = 32;
}

String _capText(String value, int max) {
  if (value.length <= max) return value;
  // Rune-safe: never split a surrogate pair at the cap boundary.
  return String.fromCharCodes(value.runes.take(max));
}

/// Only real web links ever open or load from an announcement. Anything
/// else (file:, data:, javascript:, intent:, oversized) is dropped.
String? _webUrlOrNull(String? raw) {
  final u = raw?.trim();
  if (u == null || u.isEmpty || u.length > AnnouncementCaps.maxUrlLength) {
    return null;
  }
  final lower = u.toLowerCase();
  if (!lower.startsWith('http://') && !lower.startsWith('https://')) {
    return null;
  }
  // No whitespace/control characters inside a URL we hand to a browser or
  // image loader.
  if (u.contains(RegExp(r'[\s\x00-\x1f\x7f]'))) return null;
  final uri = Uri.tryParse(u);
  // No embedded credentials, no hostless web URL.
  if (uri == null || uri.host.isEmpty || uri.userInfo.isNotEmpty) return null;
  return u;
}

/// Cover headers from a backup/cloud row: keep the small, boring set an
/// image fetch may need (Referer, User-Agent, ...). Credential headers are
/// never replayed to an image host from restored data.
Map<String, String>? _cleanHeaders(Object? raw) {
  if (raw is! Map) return null;
  const banned = {'authorization', 'cookie', 'proxy-authorization'};
  final out = <String, String>{};
  for (final e in raw.entries) {
    if (out.length >= AnnouncementCaps.maxHeaders) break;
    final name = '${e.key}'.trim();
    final value = '${e.value}'.trim();
    if (name.isEmpty ||
        name.length > AnnouncementCaps.maxHeaderNameLength ||
        value.isEmpty ||
        value.length > AnnouncementCaps.maxHeaderValueLength ||
        banned.contains(name.toLowerCase()) ||
        name.contains(RegExp(r'[^A-Za-z0-9-]')) ||
        value.contains(RegExp(r'[\r\n\x00-\x1f\x7f]'))) {
      continue;
    }
    out[name] = value;
  }
  return out.isEmpty ? null : out;
}

/// A profile stamp from storage/backup: kept verbatim (capped,
/// control characters stripped) so a stamp that matches no live
/// profile simply never matches — dropping it to null would make
/// a personal row visible to everyone as a legacy row.
String? _cleanProfileId(Object? raw) {
  if (raw is! String) return null;
  final cleaned = raw.replaceAll(RegExp(r'[\x00-\x1f\x7f]'), '').trim();
  if (cleaned.isEmpty) return null;
  return _capText(cleaned, AnnouncementCaps.maxProfileIdLength);
}

/// Profile ids recorded as having seen a row (AY21): cleaned,
/// deduped, capped. Junk entries are dropped, never trusted.
Set<String> _cleanSeenBy(Object? raw) {
  if (raw is! Iterable) return const {};
  final out = <String>{};
  for (final e in raw) {
    final id = _cleanProfileId(e);
    if (id == null) continue;
    out.add(id);
    if (out.length >= AnnouncementCaps.maxSeenByProfiles) break;
  }
  return out;
}

String _cleanType(Object? raw, Set<String> allowed) {
  final t = raw is String ? raw.trim().toLowerCase() : '';
  return allowed.contains(t) ? t : 'info';
}

String? _stringOrNull(Object? raw) => raw is String ? raw.trim() : null;

/// A developer announcement fetched from the app's public announcements.json.
///
/// Read-only content: everything is rendered as plain text, and [actionUrl]
/// (if any) is opened in the system browser — only http/https are honoured.
/// No code is ever executed from an announcement.
class Announcement {
  const Announcement({
    required this.id,
    required this.title,
    required this.body,
    this.type = 'info',
    this.actionLabel,
    this.actionUrl,
    this.date,
    this.imageUrl,
    this.sourceId,
    this.showUrl,
    this.mode,
    this.imageHeaders,
    this.profileId,
    this.localOnly = false,
    this.seen = false,
    this.seenByProfiles = const {},
  });

  /// Unique, stable id. Drives "show once" — never reuse an id for new content.
  final EntityId id;
  final String title;
  final String body;

  /// 'info' | 'warning' | 'update' — drives the sheet's icon/accent only.
  final String type;

  /// Optional call-to-action. [actionUrl] opens in the browser (http/https).
  final String? actionLabel;
  final WebUrl? actionUrl;

  /// Publish date string from the JSON (display only).
  final String? date;

  /// Optional image — shown full-width in the sheet and as the list thumbnail.
  final ImageUrl? imageUrl;

  /// Only for a new-episode alert (`type == 'episode'`): which show it is for,
  /// so tapping it opens that show. [mode] is the show's content mode name
  /// (`anime` / `manga` / `novel`) and [imageHeaders] the cover's request
  /// headers. Null on every announcement and push.
  final SourceId? sourceId;
  final ShowUrl? showUrl;
  final String? mode;
  final Map<String, String>? imageHeaders;

  /// UX4: the data profile a personal row (episode/download)
  /// belongs to. Null on announcements, extension rows and rows
  /// stored before profile stamping existed.
  final String? profileId;

  /// UX4: device-local row (download/extension outcome). Sync and
  /// backup skip it: it describes this device, not the account.
  final bool localOnly;

  /// Whether the user has read this row. Stored in the box row;
  /// carried on the model so the inbox and badge share one count.
  /// Legacy/system flag: true with an empty [seenByProfiles] means
  /// seen for everyone (rows stored before per-profile seen, or a
  /// system suppression). Prefer [seenFor] for a live profile.
  final bool seen;

  /// AY21: profiles that have actually seen this row. One profile
  /// reading a feed announcement must not mark it read for another
  /// profile on the same device.
  final Set<String> seenByProfiles;

  /// Whether [profileId] has seen this row. A null/empty profile
  /// reads the legacy flag; a named profile is seen only when it
  /// is stamped, or when the row carries the legacy global flag
  /// with no per-profile stamps at all.
  bool seenFor(String? profileId) {
    final pid = profileId?.trim() ?? '';
    if (pid.isEmpty) return seen || seenByProfiles.isNotEmpty;
    if (seenByProfiles.contains(pid)) return true;
    return seen && seenByProfiles.isEmpty;
  }

  bool get isEpisodeAlert =>
      type == 'episode' &&
      (sourceId ?? '').isNotEmpty &&
      (showUrl ?? '').isNotEmpty;

  /// Parse one entry from the fetched JSON. Returns null when it's missing the
  /// required id/title, or when the action is malformed (so bad data is skipped
  /// rather than crashing the fetch).
  static Announcement? fromJson(Map<Object?, Object?> m) {
    // Never throws: one malformed entry must not lose the whole feed.
    final id = (m['id'] ?? '').toString().trim();
    final title = (m['title'] ?? '').toString().trim();
    if (id.isEmpty ||
        id.length > AnnouncementCaps.maxIdLength ||
        title.isEmpty) {
      return null;
    }

    String? label;
    WebUrl? url;
    final action = m['action'];
    if (action is Map) {
      final l = (action['label'] ?? '').toString().trim();
      final u = _webUrlOrNull((action['url'] ?? '').toString());
      // Only honour real web links; anything else is dropped (no code exec).
      if (l.isNotEmpty && u != null) {
        label = _capText(l, AnnouncementCaps.maxActionLabelLength);
        url = WebUrl(u);
      }
    }

    final img = _webUrlOrNull(
      (m['imageUrl'] ?? m['image'] ?? '').toString(),
    );
    final date = _stringOrNull(m['date']);
    return Announcement(
      id: EntityId(id),
      title: _capText(title, AnnouncementCaps.maxTitleLength),
      body: _capText(
        (m['body'] ?? '').toString().trim(),
        AnnouncementCaps.maxBodyLength,
      ),
      type: _cleanType(m['type'], AnnouncementCaps.feedTypes),
      actionLabel: label,
      actionUrl: url,
      date: date == null || date.isEmpty
          ? null
          : _capText(date, AnnouncementCaps.maxDateLength),
      imageUrl: ImageUrl.fromNullable(img),
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'title': title,
    'body': body,
    'type': type,
    'actionLabel': actionLabel,
    'actionUrl': actionUrl,
    'date': date,
    'imageUrl': imageUrl,
    if (sourceId != null) 'sourceId': sourceId,
    if (showUrl != null) 'showUrl': showUrl,
    if (mode != null) 'mode': mode,
    if (imageHeaders != null) 'imageHeaders': imageHeaders,
    if (profileId != null) 'profileId': profileId,
    if (localOnly) 'localOnly': true,
    'seen': seen,
    if (seenByProfiles.isNotEmpty) 'seenBy': seenByProfiles.toList(),
  };

  static Announcement fromMap(Map<Object?, Object?> m) {
    // Type-safe and capped: a hand-edited box/backup row must not throw
    // here and take the whole notifications list down with it.
    final date = _stringOrNull(m['date']);
    final label = _stringOrNull(m['actionLabel']);
    return Announcement(
      // Stored id is identity: never truncate it on read (the box key is
      // already hashed for long ids); caps apply at entry points instead.
      id: EntityId((m['id'] ?? '').toString()),
      title: _capText(
        (m['title'] ?? '').toString(),
        AnnouncementCaps.maxTitleLength,
      ),
      body: _capText(
        (m['body'] ?? '').toString(),
        AnnouncementCaps.maxBodyLength,
      ),
      type: _cleanType(m['type'], AnnouncementCaps.storedTypes),
      actionLabel: label == null || label.isEmpty
          ? null
          : _capText(label, AnnouncementCaps.maxActionLabelLength),
      actionUrl: WebUrl.fromNullable(_webUrlOrNull(_stringOrNull(m['actionUrl']))),
      date: date == null || date.isEmpty
          ? null
          : _capText(date, AnnouncementCaps.maxDateLength),
      imageUrl: ImageUrl.fromNullable(_webUrlOrNull(_stringOrNull(m['imageUrl']))),
      sourceId: SourceId.fromNullable(_stringOrNull(m['sourceId'])),
      showUrl: ShowUrl.fromNullable(_stringOrNull(m['showUrl'])),
      mode: _stringOrNull(m['mode']),
      imageHeaders: _cleanHeaders(m['imageHeaders']),
      profileId: _cleanProfileId(m['profileId']),
      localOnly: m['localOnly'] == true,
      seen: m['seen'] == true,
      seenByProfiles: _cleanSeenBy(m['seenBy']),
    );
  }
}

/// AY21: ids a launch sheet may mark seen — only the announcement
/// actually shown. Fresh arrivals that were never displayed (or a
/// sheet that never mounted, [shownId] null) stay unseen in the
/// inbox instead of being silently read on the viewer's behalf.
List<EntityId> announcementsSeenAfterSheet(
  Iterable<Announcement> fresh,
  EntityId? shownId,
) => [
  for (final a in fresh)
    if (shownId != null && a.id == shownId) a.id,
];

/// Local, device-only store of received announcements (Hive). Keeps the history
/// shown in the Notifications screen and a per-id "seen" flag so the launch
/// sheet pops only once per announcement.
class AnnouncementStore {
  AnnouncementStore({Clock? clock}) : _clock = clock ?? const SystemClock();

  final Clock _clock;

  static const String boxName = 'announcements';

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely<dynamic>(boxName);
  }

  Box<dynamic> get _box => Hive.box(boxName);

  /// Deleted ids are kept as `[id, timestamp]` under `deleted:<id>`. A List, not
  /// a Map, so the list, the unseen count and every `whereType<Map>` here ignore
  /// it. The id is kept inside because the key may be a hash (see [_key]) and a
  /// backup has to say WHICH ids were deleted.
  String _tombstone(EntityId id) => hiveKey('deleted:$id');

  /// The box key for an announcement id. An id from a feed or a push can be
  /// any length, and a key over 255 bytes corrupts the whole box on a release
  /// build (see [hiveKey]). Short ids, which is all of them so far, are
  /// unchanged.
  String _key(EntityId id) => hiveKey(id);

  /// Whether this id was deleted by the user. A deleted notification must never
  /// come back: the feed is re-fetched every launch and a push can be recorded
  /// twice, and both go through [saveNew] / [has].
  bool isDeleted(EntityId id) => _box.containsKey(_tombstone(id));

  /// True when the id is stored OR was deleted — "already dealt with", which is
  /// what the feed and push code mean when they ask.
  bool has(EntityId id) => _box.containsKey(_key(id)) || isDeleted(id);

  /// Store a newly-received announcement as unseen. No-op if already stored or
  /// deleted, so re-fetching the same feed never resurrects a dismissed one.
  /// [receivedAt] is a monotonic stamp used only for ordering the history list.
  Future<void> saveNew(Announcement a, int receivedAt) async {
    if (has(a.id)) return;
    // Direct callers (push, episode alerts) get the same display caps as
    // the feed; identity fields are untouched.
    final capped = Announcement(
      id: a.id,
      title: _capText(a.title, AnnouncementCaps.maxTitleLength),
      body: _capText(a.body, AnnouncementCaps.maxBodyLength),
      type: _cleanType(a.type, AnnouncementCaps.storedTypes),
      actionLabel: a.actionLabel == null
          ? null
          : _capText(a.actionLabel!, AnnouncementCaps.maxActionLabelLength),
      actionUrl: WebUrl.fromNullable(_webUrlOrNull(a.actionUrl)),
      date: a.date == null
          ? null
          : _capText(a.date!, AnnouncementCaps.maxDateLength),
      imageUrl: ImageUrl.fromNullable(_webUrlOrNull(a.imageUrl)),
      sourceId: a.sourceId,
      showUrl: a.showUrl,
      mode: a.mode,
      imageHeaders: _cleanHeaders(a.imageHeaders),
      profileId: _cleanProfileId(a.profileId),
      localOnly: a.localOnly,
    );
    await _box.put(_key(a.id), {
      ...capped.toMap(),
      'seen': false,
      'receivedAt': receivedAt,
    });
    await _pruneToCap();
  }

  /// Keeps the box at [AnnouncementCaps.maxStoredItems] rows:
  /// oldest seen rows go first, then oldest unseen. Pruned rows
  /// are tombstoned like deletions so a re-fetch cannot resurrect
  /// them into a prune/re-add loop.
  Future<void> _pruneToCap() async {
    final rows = _box.values.whereType<Map<Object?, Object?>>().toList();
    var excess = rows.length - AnnouncementCaps.maxStoredItems;
    if (excess <= 0) return;
    final sorted = stableSorted(
      rows,
      ((Map<Object?, Object?> a, Map<Object?, Object?> b) => ((a['receivedAt'] as num?) ?? 0).compareTo(
        (b['receivedAt'] as num?) ?? 0,
      )).thenBy((r) => '${r['id'] ?? ''}'),
    );
    final victims = [
      ...sorted.where((r) => r['seen'] == true),
      ...sorted.where((r) => r['seen'] != true),
    ];
    for (final raw in victims) {
      if (excess <= 0) break;
      final id = (raw['id'] ?? '').toString();
      if (id.isEmpty) continue;
      await _box.delete(_key(EntityId(id)));
      await _bury(EntityId(id));
      excess--;
    }
  }

  /// Removes a stored row WITHOUT a tombstone. Not a user
  /// deletion: for a write that landed after its gate closed
  /// (a push recorded while the profile switched to Kids), so
  /// the row must not surface — but a legitimate re-delivery
  /// under an adult profile may still record it later.
  Future<void> discard(EntityId id) => _box.delete(_key(id));

  Future<void> _bury(EntityId id) =>
      _box.put(_tombstone(id), [id, _clock.now().millisecondsSinceEpoch]);

  /// Deletes one notification for good (it stays deleted — see [isDeleted]).
  /// Returns what was stored so the caller can offer Undo via [putBack].
  Future<Map<Object?, Object?>?> remove(EntityId id) async {
    final raw = _box.get(_key(id));
    await _box.delete(_key(id));
    await _bury(id);
    return raw is Map ? Map<String, dynamic>.from(raw) : null;
  }

  /// Deletes every notification. Returns them for Undo.
  Future<List<Map<Object?, Object?>>> clearAll() async {
    final removed = <Map<Object?, Object?>>[];
    for (final k in _box.keys.toList()) {
      final raw = _box.get(k);
      if (raw is! Map) continue;
      final id = (raw['id'] ?? k).toString();
      removed.add(Map<String, dynamic>.from(raw));
      await _box.delete(k);
      await _bury(EntityId(id));
    }
    return removed;
  }

  /// Undo: puts [raw] (what [remove] / [clearAll] returned) back and forgets the
  /// deletion.
  Future<void> putBack(Map<Object?, Object?> raw) async {
    final id = (raw['id'] ?? '').toString();
    if (id.isEmpty) return;
    await _box.delete(_tombstone(EntityId(id)));
    await _box.put(_key(EntityId(id)), Map<String, dynamic>.from(raw));
  }

  /// Marks [id] seen. With a [profileId] only that profile's seen
  /// stamp is recorded (AY21); without one this is a system
  /// suppression (e.g. out-of-version feed row) seen for everyone.
  Future<void> markSeen(EntityId id, {String? profileId}) async {
    final raw = _box.get(_key(id));
    if (raw is! Map) return;
    final pid = _cleanProfileId(profileId);
    if (pid == null) {
      if (raw['seen'] != true) {
        await _box.put(_key(id), {...raw, 'seen': true});
      }
      return;
    }
    final seenBy = _cleanSeenBy(raw['seenBy']);
    if (seenBy.contains(pid)) return;
    if (raw['seen'] == true && seenBy.isEmpty) return; // legacy global
    final next = {...seenBy, pid};
    final capped = next.length <= AnnouncementCaps.maxSeenByProfiles
        ? next
        : next.skip(next.length - AnnouncementCaps.maxSeenByProfiles).toSet();
    await _box.put(_key(id), {...raw, 'seenBy': capped.toList()});
  }

  Future<void> markAllSeen({String? profileId}) async {
    for (final k in _box.keys.toList()) {
      final raw = _box.get(k);
      if (raw is Map) {
        final id = (raw['id'] ?? '').toString();
        if (id.isNotEmpty) {
          await markSeen(EntityId(id), profileId: profileId);
        }
      }
    }
  }

  /// Marks exactly [ids] read (UX4 per-item / mark-all-visible).
  /// The caller passes only rows the current gate lets it see, so
  /// a hidden row is never silently read on someone else's behalf.
  Future<void> markSeenIds(
    Iterable<EntityId> ids, {
    String? profileId,
  }) async {
    for (final id in ids) {
      await markSeen(id, profileId: profileId);
    }
  }

  /// Received announcements, newest first (by [receivedAt]).
  List<Announcement> all() {
    final rows = stableSorted(
      _box.values.whereType<Map<Object?, Object?>>().toList(),
      ((Map<Object?, Object?> a, Map<Object?, Object?> b) => ((b['receivedAt'] as num?) ?? 0).compareTo(
        (a['receivedAt'] as num?) ?? 0,
      )).thenBy((r) => '${r['id'] ?? ''}'),
    );
    return rows.map(Announcement.fromMap).toList();
  }

  /// Whether a given stored announcement id is still unseen,
  /// for [profileId] when given (AY21).
  bool isUnseen(EntityId id, {String? profileId}) {
    final raw = _box.get(_key(id));
    if (raw is! Map) return false;
    return !Announcement.fromMap(raw).seenFor(profileId);
  }

  /// Whether a stored row belongs to [profileId]'s inbox at all:
  /// unstamped and device-guest rows are shared, a row stamped for
  /// another profile is not this profile's to count.
  static bool _rowForProfile(Map<Object?, Object?> m, String profileId) {
    final owner = _cleanProfileId(m['profileId']);
    return owner == null ||
        owner == profileId ||
        owner == '__device_guest__';
  }

  int unseenCount({String? profileId}) {
    final pid = _cleanProfileId(profileId);
    return _box.values.whereType<Map<Object?, Object?>>().where((m) {
      if (pid != null && !_rowForProfile(m, pid)) return false;
      return !Announcement.fromMap(m).seenFor(pid);
    }).length;
  }

  /// Unseen total plus whether any unseen row is a content alert of
  /// unknown adult status, for the launcher badge. Only developer
  /// announcements (`info` / `warning` / `update` from the public
  /// feed, with no show attached) are known-safe; episode/chapter
  /// alerts, push records (`push_` ids — their content is whatever
  /// the sender wrote) and any unknown type count as content whose
  /// adult status is not recorded. Titles never leave the store:
  /// the badge seam receives counts and a flag only.
  ({int unseenTotal, bool hasUnseenContentAlert}) unseenSummary({
    String? profileId,
  }) {
    final pid = _cleanProfileId(profileId);
    var total = 0;
    var hasContentAlert = false;
    for (final m in _box.values.whereType<Map<Object?, Object?>>()) {
      if (pid != null && !_rowForProfile(m, pid)) continue;
      if (Announcement.fromMap(m).seenFor(pid)) continue;
      total++;
      final type = (m['type'] ?? 'info').toString();
      final id = (m['id'] ?? '').toString();
      final knownSafe = (type == 'info' ||
              type == 'warning' ||
              type == 'update') &&
          !id.startsWith('push_') &&
          m['sourceId'] == null &&
          m['showUrl'] == null;
      if (!knownSafe) hasContentAlert = true;
    }
    return (unseenTotal: total, hasUnseenContentAlert: hasContentAlert);
  }

  // ── for backup ─────────────────────────────────────────────────────────────

  /// Every stored notification as saved (including `seen` and `receivedAt`), in
  /// no particular order.
  List<Map<String, dynamic>> rows() => [
    for (final raw in _box.values.whereType<Map<Object?, Object?>>())
      Map<String, dynamic>.from(raw),
  ];

  /// The ids the user deleted.
  List<EntityId> deletedIds() => [
    for (final raw in _box.values)
      if (raw is List && raw.isNotEmpty && raw.first is String)
        EntityId(raw.first as String),
  ];

  /// A row from a backup or the cloud, reduced to the fields we know and the
  /// right types, so a hand-edited or newer file can't put junk into the list.
  static Map<String, dynamic> cleanRow(Map<Object?, Object?> raw) {
    String? str(String k) {
      final v = raw[k];
      return v is String && v.isNotEmpty ? v : null;
    }

    final headers = _cleanHeaders(raw['imageHeaders']);
    final rawId = (raw['id'] ?? '').toString().trim();
    final label = str('actionLabel');
    final date = str('date');
    return {
      // Oversized identity is rejected by restoreRow via the empty id,
      // never silently truncated into a different announcement.
      'id': rawId.length > AnnouncementCaps.maxIdLength ? '' : rawId,
      'title': _capText(
        (raw['title'] ?? '').toString().trim(),
        AnnouncementCaps.maxTitleLength,
      ),
      'body': _capText(
        (raw['body'] ?? '').toString(),
        AnnouncementCaps.maxBodyLength,
      ),
      'type': _cleanType(raw['type'], AnnouncementCaps.storedTypes),
      'actionLabel': label == null
          ? null
          : _capText(label, AnnouncementCaps.maxActionLabelLength),
      'actionUrl': _webUrlOrNull(str('actionUrl')),
      'date': date == null
          ? null
          : _capText(date, AnnouncementCaps.maxDateLength),
      'imageUrl': _webUrlOrNull(str('imageUrl')),
      if (str('sourceId') != null) 'sourceId': str('sourceId'),
      if (str('showUrl') != null) 'showUrl': str('showUrl'),
      if (ContentMode.values.any((m) => m.name == raw['mode']))
        'mode': raw['mode'],
      'imageHeaders': ?headers,
      if (_cleanProfileId(raw['profileId']) != null)
        'profileId': _cleanProfileId(raw['profileId']),
      if (raw['localOnly'] == true) 'localOnly': true,
      'seen': raw['seen'] == true,
      if (_cleanSeenBy(raw['seenBy']).isNotEmpty)
        'seenBy': _cleanSeenBy(raw['seenBy']).toList(),
      'receivedAt': raw['receivedAt'] is num
          ? (raw['receivedAt'] as num).toInt()
          : 0,
    };
  }

  /// Adds [row] (a map from [rows], a backup or the cloud) unless that id is
  /// stored or was deleted. Keeps `seen` and `receivedAt` as they were. Returns
  /// whether it was added.
  Future<bool> restoreRow(Map<Object?, Object?> row) async {
    final clean = cleanRow(row);
    final id = clean['id'] as String;
    if (id.isEmpty || (clean['title'] as String).isEmpty || has(EntityId(id))) {
      return false;
    }
    await _box.put(_key(EntityId(id)), clean);
    return true;
  }

  /// Applies a deletion made elsewhere: removes the notification if it is here,
  /// and remembers the id so it can't come back.
  Future<void> applyDeleted(EntityId id) async {
    if (id.isEmpty || isDeleted(id)) return;
    await _box.delete(_key(id));
    await _bury(id);
  }

  /// Every deletion with the time it was made, for syncing.
  List<({EntityId id, int at})> deletions() => [
    for (final raw in _box.values)
      if (raw is List && raw.length >= 2 && raw.first is String)
        (id: EntityId(raw.first as String), at: (raw[1] as num?)?.toInt() ?? 0),
  ];

  /// Applies a deletion made elsewhere at [at] (keeps that time, so the two
  /// sides agree on when it happened).
  Future<void> applyDeletedAt(EntityId id, int at) async {
    if (id.isEmpty) return;
    await _box.delete(_key(id));
    await _box.put(_tombstone(id), [id, at]);
  }

  /// UX4: drops every row stamped for [profileId] (profile
  /// deleted). Tombstoned like a user deletion so sync cannot
  /// bring the rows back under a recycled profile id. Rows with
  /// no stamp (announcements, extension, legacy) are untouched.
  Future<void> purgeProfile(String profileId) async {
    if (profileId.isEmpty) return;
    for (final k in _box.keys.toList()) {
      final raw = _box.get(k);
      if (raw is! Map) continue;
      if (_cleanProfileId(raw['profileId']) != profileId) continue;
      final id = (raw['id'] ?? '').toString();
      await _box.delete(k);
      if (id.isNotEmpty) await _bury(EntityId(id));
    }
  }

  /// Wipes everything: notifications and the record of deleted ones. Used when
  /// the signed-in account changes, so one account's list never reaches another.
  Future<void> clearLocal() => _box.clear();
}
