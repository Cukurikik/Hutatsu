part of 'transfer_payload.dart';

/// Whether [value] is a profile list a commit/journal may write.
///
/// The list is the whole profile definition set, so it is held to
/// exactly what a legitimate plan produces:
/// - never empty, bounded, unique ids;
/// - every existing definition it keeps is verbatim (null-valued
///   optional fields aside), legacy ids included — name and
///   `isKids` of an existing profile can never be changed here;
/// - a plan write keeps every existing profile and adds at most
///   one new, clean, strictly-valid-id profile (a new legacy id
///   is always refused: scoped keys `p:a::b::...` would
///   prefix-collide with profile `a`'s bucket);
/// - a journal restore is the exact inverse of such a plan: the
///   previous list verbatim, or that list with the one profile
///   the plan added ([addedProfileId], recorded in the journal
///   entry at commit time) removed from the end. Deleting or
///   renaming anything else, or adding a profile beside existing
///   ones, is refused. The one exception is a restore into an
///   empty store, which may bring back a single clean profile.
bool _validProfileList(
  Object? value,
  List<Map<String, dynamic>> existingProfiles, {
  required bool journal,
  String? addedProfileId,
}) {
  if (value is! List || value.isEmpty || value.length > transferMaxProfiles) {
    return false;
  }
  Map<String, dynamic> withoutNulls(Map<String, dynamic> profile) => {
    for (final e in profile.entries)
      if (e.value != null) e.key: e.value,
  };
  final existingById = <String, Map<String, dynamic>>{};
  for (final profile in existingProfiles) {
    final id = profile['id'];
    if (id is String && id.isNotEmpty) existingById[id] = profile;
  }
  final ids = <String>[];
  final seen = <String>{};
  var additions = 0;
  for (final entry in value) {
    if (entry is! Map) return false;
    final profile = Map<String, dynamic>.from(entry);
    final id = profile['id'];
    if (id is! String || id.isEmpty || id.length > 128 || !seen.add(id)) {
      return false;
    }
    ids.add(id);
    final existing = existingById[id];
    if (existing != null) {
      // Existing definition: verbatim or refused. This is what
      // stops a crafted plan/journal flipping a legacy profile's
      // isKids flag or renaming it under the guise of a restore.
      if (!_deepEquals(withoutNulls(existing), withoutNulls(profile))) {
        return false;
      }
      continue;
    }
    additions++;
    // New profile: clean adoptable shape only, strict id only.
    if (!isValidProfileId(id)) return false;
    if (profile.keys.any((k) => !transferProfileFields.contains(k))) {
      return false;
    }
    final name = profile['name'];
    if (name is! String ||
        name.trim().isEmpty ||
        name.length > transferMaxProfileNameLength ||
        profileTextHasUnsafeChars(name)) {
      return false;
    }
    if (!_deepEquals(_cleanProfile(profile), withoutNulls(profile))) {
      return false;
    }
  }
  // Kept existing profiles stay in their stored relative order.
  final keptInValueOrder = [
    for (final id in ids)
      if (existingById.containsKey(id)) id,
  ];
  final keptInExistingOrder = [
    for (final id in existingById.keys)
      if (seen.contains(id)) id,
  ];
  if (!_deepEquals(keptInValueOrder, keptInExistingOrder)) return false;

  final deletions = [
    for (final id in existingById.keys)
      if (!seen.contains(id)) id,
  ];
  if (!journal) {
    return deletions.isEmpty && additions <= 1;
  }
  if (deletions.isEmpty) {
    if (additions == 0) return true;
    // Restore into an empty store: one clean profile only.
    return existingById.isEmpty && additions == 1 && ids.length == 1;
  }
  // Exact inverse of a plan that appended [addedProfileId].
  return additions == 0 &&
      deletions.length == 1 &&
      deletions.single == addedProfileId &&
      existingById.keys.last == addedProfileId;
}

/// Resolves the bucket a library key belongs to, or null when the
/// key shape is not one a plan could have written. A hashed
/// bucket segment (`p:h:<md5>::...`, profile ids of 97-128 chars
/// hash into the scope prefix) is accepted only when a known
/// profile definition hashes to exactly that segment.
({String bucketId, String remainder})? _libraryKeyBucket(
  String collection,
  String key,
  List<Map<String, dynamic>> knownProfiles,
) {
  if (key.isEmpty || key.length > 1024) return null;
  if (!key.startsWith('p:')) {
    if (transferKeyedKeyHasExcessSegments(collection, key)) return null;
    return (bucketId: kDefaultProfileId, remainder: key);
  }
  final sep = key.indexOf('::', 2);
  if (sep <= 2) return null;
  final segment = key.substring(2, sep);
  final remainder = key.substring(sep + 2);
  if (remainder.isEmpty || remainder.startsWith('p:')) return null;
  if (transferKeyedKeyHasExcessSegments(collection, remainder)) return null;
  if (segment == kGuestProfileId || isValidProfileId(segment)) {
    return (bucketId: segment, remainder: remainder);
  }
  if (RegExp(r'^h:[0-9a-f]{32}$').hasMatch(segment)) {
    for (final profile in knownProfiles) {
      final id = profile['id'];
      if (id is String && hiveKey(id, maxBytes: 96) == segment) {
        return (bucketId: id, remainder: remainder);
      }
    }
  }
  return null;
}

bool _isKidsBucket(
  String bucketId,
  List<Map<String, dynamic>> knownProfiles,
) =>
    bucketId != kGuestProfileId &&
    knownProfiles.any(
      (profile) => profile['id'] == bucketId && profile['isKids'] == true,
    );

/// Library-row validation shared by plan writes and journal
/// restores: exactly the payload rules. Allowlisted fields only
/// (a `coverHeaders` or any other extra field refuses the row),
/// safe URLs, no forbidden field under any spelling, identity
/// bound to the key (a hashed `h:` key must be the md5 of this
/// row's own identity), and no adult or unproven row into a
/// known Kids bucket. List status carries no proof in its bare
/// status string, so it never lands in a Kids bucket here.
bool _validLibraryWrite(
  String collection,
  String key,
  Object? value, {
  required bool existed,
  required List<Map<String, dynamic>> knownProfiles,
  bool journal = false,
}) {
  final bucket = _libraryKeyBucket(collection, key, knownProfiles);
  if (bucket == null) return false;
  if (!existed) return true;
  final kidsBucket = _isKidsBucket(bucket.bucketId, knownProfiles);
  if (collection == 'listStatus') {
    return !kidsBucket && _allowedListStatuses.contains(value);
  }
  if (value is! Map) return false;
  // Raw-row adult check BEFORE cleaning/equality, the same
  // gate the plan applies: a hand-crafted plan or journal row
  // hiding its marker past the genre cap, inside an over-long
  // or compound item/category, in `type`/`status`, in a raw
  // flag/rating, or in its identity fields never lands in (or
  // is restored into) a Kids bucket. The write key's remainder
  // is scanned too: a keyed row's value carries no `key`
  // field, so `p:kid::s::hentai::chap1` would otherwise be
  // the one identity the gate never read.
  if (kidsBucket &&
      (_rawRowHasAdultMarker(value) ||
          _adultMarkerName(bucket.remainder))) {
    return false;
  }
  if (scanForbiddenTransferKeys(value).isNotEmpty) return false;
  final rawRow = Map<String, dynamic>.from(value);
  // Journal restore may snapshot a production Hive row verbatim,
  // null-valued keys included; plan writes may not carry nulls.
  // Non-null extra fields still refuse either way.
  final row = journal
      ? <String, dynamic>{
          for (final e in rawRow.entries)
            if (e.value != null) e.key: e.value,
        }
      : rawRow;
  final nowMs = DateTime.now().millisecondsSinceEpoch;
  if (collection == 'readPositions') {
    final cleaned = _cleanRow(
      collection,
      {...row, 'key': bucket.remainder},
      nowMs: nowMs,
    );
    if (cleaned == null) return false;
    cleaned.remove('key');
    if (!_deepEquals(cleaned, row)) return false;
    return !kidsBucket || !_rowAdultForKids(row);
  }
  final cleaned = _cleanRow(collection, row, nowMs: nowMs);
  if (cleaned == null || !_deepEquals(cleaned, row)) return false;
  final idField = collection == 'myList' ? 'id' : 'showId';
  final identity = '${row['sourceId']}::${row[idField]}';
  final bound =
      bucket.remainder == identity ||
      bucket.remainder == hiveKey(identity) ||
      bucket.remainder == 'h:${md5.convert(utf8.encode(identity))}';
  if (!bound) return false;
  return !kidsBucket || !_rowAdultForKids(row);
}

const Map<String, String> _libraryBoxes = {
  'my_list': 'myList',
  'watch_history': 'history',
  'read_history': 'readHistory',
  'read_positions': 'readPositions',
  'list_status': 'listStatus',
};

/// Per-box + per-key + value-shape allowlist for a single Hive
/// write, used by the commit/journal layer as defense in depth:
/// even a hand-crafted plan or journal entry may only write what
/// the plan itself could have produced. [existingProfiles] is the
/// profile list currently stored under a `viewer_profiles` write
/// key; [knownProfiles] is every profile definition on the
/// device (plus any the same plan/journal names), used to tell a
/// Kids bucket and a hashed long-id bucket from an invented one.
bool isValidTransferWrite(
  String box,
  String key,
  Object? value, {
  List<Map<String, dynamic>> existingProfiles = const [],
  List<Map<String, dynamic>>? knownProfiles,
}) {
  final collection = _libraryBoxes[box];
  if (collection != null) {
    return _validLibraryWrite(
      collection,
      key,
      value,
      existed: true,
      knownProfiles: knownProfiles ?? existingProfiles,
    );
  }
  if (box == 'viewer_profiles') {
    if (!key.startsWith('profiles:') || key.length <= 'profiles:'.length) {
      return false;
    }
    if (scanForbiddenTransferKeys(value).isNotEmpty) return false;
    return _validProfileList(value, existingProfiles, journal: false);
  }
  if (transferSettingsAllowlist.containsKey(box)) {
    final cleaned = _cleanSettings({
      box: {key: value},
    });
    return cleaned[box]?[key] != null &&
        _deepEquals(cleaned[box]![key], value);
  }
  return false;
}

/// Journal-restore variant of [isValidTransferWrite]: the same
/// validation as a plan write, library rows included, because a
/// crafted journal must not restore a value no real commit could
/// have snapshotted from a payload-shaped row. The honest cost:
/// a pre-existing row outside the transfer allowlist (extra
/// fields such as `coverHeaders`, an http cover, an unproven row
/// in a Kids bucket) cannot be journal-restored, so a commit
/// overwriting it cannot roll back through the journal.
/// [addedProfileId] is the profile the interrupted plan added,
/// recorded in the journal entry at commit time; it is the only
/// profile a restore may remove.
bool isValidJournalRestore(
  String box,
  String key,
  Object? value, {
  required bool existed,
  List<Map<String, dynamic>> existingProfiles = const [],
  List<Map<String, dynamic>>? knownProfiles,
  String? addedProfileId,
}) {
  final collection = _libraryBoxes[box];
  if (collection != null) {
    return _validLibraryWrite(
      collection,
      key,
      value,
      existed: existed,
      knownProfiles: knownProfiles ?? existingProfiles,
      journal: true,
    );
  }
  if (box == 'viewer_profiles') {
    if (!key.startsWith('profiles:') || key.length <= 'profiles:'.length) {
      return false;
    }
    if (!existed) {
      // Deleting the whole list key is the inverse of a plan
      // that created it holding exactly the added profile.
      return existingProfiles.isEmpty ||
          (existingProfiles.length == 1 &&
              existingProfiles.single['id'] == addedProfileId);
    }
    if (scanForbiddenTransferKeys(value).isNotEmpty) return false;
    return _validProfileList(
      value,
      existingProfiles,
      journal: true,
      addedProfileId: addedProfileId,
    );
  }
  if (!transferSettingsAllowlist.containsKey(box)) return false;
  if (!existed) {
    // Deleting a key on rollback: the key itself must still be
    // one a real commit could have written.
    return _settingsSpecs[box]?.containsKey(key) ?? false;
  }
  // Same value validation as a plan write: enum/locale/tab/font
  // allowlists and numeric ranges included, not just the type.
  final cleaned = _cleanSettings({
    box: {key: value},
  });
  return cleaned[box]?[key] != null &&
      _deepEquals(cleaned[box]![key], value);
}
