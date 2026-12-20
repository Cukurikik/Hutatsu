part of 'transfer_payload.dart';

/// One Hive write the commit will perform, computed by the plan.
class TransferWrite {
  const TransferWrite(this.box, this.key, this.value);
  final String box;
  final String key;
  final Object? value;

  Map<String, dynamic> toJson() => {'box': box, 'key': key, 'value': value};
}

/// Preview numbers, identical to the commit result because both come
/// from the same [TransferMergePlan].
class TransferPreview {
  const TransferPreview({
    required this.newRows,
    required this.updatedRows,
    required this.existingRows,
    required this.conflicts,
    required this.rejected,
    required this.settingsChanged,
    this.settingsKeys = const [],
    required this.profileCreated,
    required this.profileConflict,
    this.adultRejected = 0,
    this.guestBucket = false,
    this.senderIsKids = false,
    this.targetIsKids = false,
  });

  final int newRows;
  final int updatedRows;
  final int existingRows;
  final int conflicts;
  final int rejected;
  final int settingsChanged;

  /// Sorted `box.key` names of the settings that differ, so the
  /// preview can name exactly what applying settings would change.
  final List<String> settingsKeys;
  final bool profileCreated;
  final bool profileConflict;

  /// Rows refused because the effective bucket is a Kids profile
  /// and the row is not explicitly proven safe (`isAdult: false`
  /// is the only way in, whoever the sender claims to be). There
  /// is no opt-in that lands adult or unproven content in a Kids
  /// bucket via transfer.
  final int adultRejected;

  /// Rows land in the signed-out guest bucket, not in any account
  /// profile, and no profile definition is created.
  final bool guestBucket;

  /// The sender profile's claimed Kids flag, shown in the preview
  /// for honesty. A claim never opens the adult gate: into a Kids
  /// bucket only rows explicitly proven safe (`isAdult: false`)
  /// land, whoever sent them.
  final bool senderIsKids;

  /// Whether the effective destination bucket is a Kids profile
  /// (the adult gate is on), shown in the preview alongside
  /// [senderIsKids] so both flags are visible before commit.
  final bool targetIsKids;

  bool get isEmpty => newRows == 0 && updatedRows == 0 && settingsChanged == 0;

  Map<String, dynamic> toJson() => {
    'newRows': newRows,
    'updatedRows': updatedRows,
    'existingRows': existingRows,
    'conflicts': conflicts,
    'rejected': rejected,
    'settingsChanged': settingsChanged,
    'settingsKeys': settingsKeys,
    'profileCreated': profileCreated,
    'profileConflict': profileConflict,
    'adultRejected': adultRejected,
    'guestBucket': guestBucket,
    'senderIsKids': senderIsKids,
    'targetIsKids': targetIsKids,
  };
}

/// The single merge plan: preview counts plus the exact writes.
/// Computing it never mutates either snapshot.
class TransferMergePlan {
  const TransferMergePlan({
    required this.transferId,
    required this.preview,
    required this.writes,
    required this.planHash,
  });

  final String transferId;
  final TransferPreview preview;
  final List<TransferWrite> writes;
  final String planHash;
}

String? _identity(Map<String, dynamic> row, String idField) {
  final source = row['sourceId'];
  final id = row[idField];
  if (source is! String || source.isEmpty || id is! String || id.isEmpty) {
    return null;
  }
  return '$source::$id';
}

int _updatedAt(Map<String, dynamic> row) {
  final value = row['updatedAt'] ?? row['updatedMs'];
  return value is num ? value.toInt() : 0;
}

/// Order-insensitive deep equality: a stored row's field order
/// depends on whichever writer produced it, so map comparison
/// canonicalizes keys recursively before encoding.
bool _deepEquals(Object? a, Object? b) {
  Object? canonical(Object? value) {
    if (value is Map) {
      final keys = value.keys.map((k) => '$k').toList()..sort();
      return {for (final key in keys) key: canonical(value[key])};
    }
    if (value is List) return [for (final item in value) canonical(item)];
    return value;
  }

  return jsonEncode(canonical(a)) == jsonEncode(canonical(b));
}

/// Computes the merge plan for [payload] into the receiver's
/// [current] snapshot, landing rows in [targetProfileId].
///
/// Semantics match the existing backup merge and are stated in the
/// preview: union, never delete; My List / reading positions / list
/// status keep the receiver's existing row; watch and reading
/// history keep the newer `updatedAt` (ties keep the receiver's, so
/// re-running the same transfer is a no-op). Settings writes are
/// included only when [applySettings] was explicitly chosen.
/// Identity, dedupe, ordering, and sorting go through the shared

/// Existing my-list row stripped of nulls, or null when cleaning it
/// would lose/change any non-null field (extra fields, truncation,
/// clamping): such rows are never rewritten by a year fill.
Map<String, dynamic>? _losslessCurrentRow(Map<String, dynamic> current) {
  final stripped = <String, dynamic>{
    for (final e in current.entries)
      if (e.value != null) e.key: e.value,
  };
  final cleaned = _cleanRow(
    'myList',
    stripped,
    nowMs: DateTime.now().millisecondsSinceEpoch,
  );
  if (cleaned == null || !_deepEquals(cleaned, stripped)) return null;
  return cleaned;
}

/// collection primitives so preview and commit cannot drift.
TransferMergePlan computeTransferPlan({
  required ValidatedTransferPayload payload,
  required TransferSnapshot current,
  required String targetProfileId,
  required bool applySettings,
}) {
  if (!isValidProfileId(targetProfileId)) {
    throw const TransferException(
      'bad_payload',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  // Writes land in the effective bucket of the receiver snapshot
  // (guest bucket for a signed-out guest), which may differ from
  // the profile definition the rows are labelled with.
  final bucketId = current.bucketId.isEmpty
      ? targetProfileId
      : current.bucketId;
  if (bucketId != kGuestProfileId && !isValidProfileId(bucketId)) {
    throw const TransferException(
      'bad_payload',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  // Kids determination before any collection is planned: the
  // existing target profile's flag, or the sender profile's flag
  // when that profile is the one being created here.
  final existingTarget = current.profiles
      .where((p) => p['id'] is String && p['id'] == targetProfileId)
      .firstOrNull;
  final targetIsKids =
      existingTarget?['isKids'] == true ||
      (existingTarget == null &&
          payload.profile['id'] == targetProfileId &&
          payload.profile['isKids'] == true);
  final isGuestBucket = bucketId == kGuestProfileId;
  // Adult gate follows the EFFECTIVE bucket: rows landing in the
  // guest bucket are not in a Kids profile, whatever target label
  // was chosen. A bucket profile that is Kids gates even when the
  // chosen target label differs.
  final bucketProfile = current.profiles
      .where((p) => p['id'] is String && p['id'] == bucketId)
      .firstOrNull;
  final kidsBucket =
      !isGuestBucket &&
      (targetIsKids || bucketProfile?['isKids'] == true);
  final senderIsKids = payload.profile['isKids'] == true;
  // Legacy profile ids containing ':' (e.g. `a::b`) prefix-collide
  // with a valid bucket: a write for bucket `a` with legacy key
  // `b::x` is byte-identical to bucket `a::b`'s key for `x`. Any
  // write that would fall under another existing profile's prefix
  // is refused, whatever collection it came from.
  final otherPrefixes = [
    for (final p in current.profiles)
      if (p['id'] is String &&
          p['id'] != bucketId &&
          (p['id'] as String).contains(':'))
        'p:${p['id']}::',
  ];
  var adultRejected = 0;
  final writes = <TransferWrite>[];
  var newRows = 0;
  var updatedRows = 0;
  var existingRows = 0;
  var conflicts = 0;
  var rejected = payload.rejected;

  void planCollection({
    required String collection,
    required String box,
    required List<Map<String, dynamic>> incoming,
    required List<Map<String, dynamic>> existing,
    required String? Function(Map<String, dynamic>) identityOf,
    required bool keepNewer,
    required Object? Function(Map<String, dynamic>) valueOf,
  }) {
    // Third cleaning pass: even a payload object constructed without
    // validation cannot put a non-allowlisted field into a write.
    final planNowMs = DateTime.now().millisecondsSinceEpoch;
    // Rows that fail cleaning (e.g. a non-string id in a payload
    // object built without validation) are dropped and counted,
    // never carried raw into a write.
    final cleanedIncoming = <Map<String, dynamic>>[];
    for (final raw in incoming) {
      // Raw-row adult check BEFORE cleaning/truncation: a
      // crafted payload object that never went through
      // validation cannot hide its marker past the genre cap,
      // inside an over-long item/category, or in `type`.
      if (kidsBucket &&
          collection != 'listStatus' &&
          raw['isAdult'] == false &&
          _rawRowHasAdultMarker(raw)) {
        adultRejected++;
        continue;
      }
      final row = _cleanRow(collection, raw, nowMs: planNowMs);
      if (row == null) {
        rejected++;
      } else if (kidsBucket &&
          (collection == 'listStatus' || _rowAdultForKids(row))) {
        // Adult content never lands in a Kids bucket. Only a row
        // explicitly proven safe (`isAdult: false`, and no known
        // adult genre) may land, whoever sent it: the sender
        // profile's claimed isKids flag is peer-supplied and must
        // not open the gate for its own unflagged rows. List
        // status is withheld entirely: its write value is a bare
        // status string that carries no proof the commit/journal
        // layer could re-verify. Refused rows are counted in the
        // preview, never silently merged.
        adultRejected++;
      } else {
        cleanedIncoming.add(row);
      }
    }
    final existingById = <String, Map<String, dynamic>>{};
    for (final row in existing) {
      final id = identityOf(row);
      if (id != null) existingById[id] = row;
    }
    // Incoming duplicates collapse deterministically before counting:
    // keep-newer collections keep the newest copy, others the first.
    final deduped = keepNewer
        ? dedupeBy<Map<String, dynamic>, String>(
            cleanedIncoming,
            identityOf,
            keep: DedupeKeep.best,
            scoreOf: _updatedAt,
          )
        : dedupeBy<Map<String, dynamic>, String>(
            cleanedIncoming,
            identityOf,
          );
    conflicts += cleanedIncoming.length - deduped.length;
    final ordered = stableSorted(
      deduped,
      (a, b) => (identityOf(a) ?? '').compareTo(identityOf(b) ?? ''),
    );
    for (final row in ordered) {
      final id = identityOf(row);
      if (id == null) {
        rejected++;
        continue;
      }
      final scopedKey = profileScopedKey(ProfileId(bucketId), hiveKey(id));
      if (otherPrefixes.any(scopedKey.startsWith)) {
        rejected++;
        continue;
      }
      final currentRow = existingById[id];
      if (currentRow == null) {
        newRows++;
        writes.add(TransferWrite(box, scopedKey, valueOf(row)));
      } else if (keepNewer && _updatedAt(row) > _updatedAt(currentRow)) {
        // mergeBy fold: the newer row wins whole, matching backup.
        final winner = mergeBy<Map<String, dynamic>, String>(
          [currentRow, row],
          identityOf,
          (existingRow, incomingRow) =>
              _updatedAt(incomingRow) > _updatedAt(existingRow)
              ? incomingRow
              : existingRow,
        ).single;
        updatedRows++;
        writes.add(TransferWrite(box, scopedKey, valueOf(winner)));
      } else if (collection == 'myList' &&
          row['releaseYear'] is int &&
          currentRow['releaseYear'] == null &&
          _losslessCurrentRow(currentRow) != null) {
        // Fill only the missing year into a lossless existing row;
        // every other existing field is kept verbatim (nulls drop).
        final filled = _losslessCurrentRow(currentRow)!
          ..['releaseYear'] = row['releaseYear'];
        updatedRows++;
        writes.add(TransferWrite(box, scopedKey, valueOf(filled)));
      } else {
        existingRows++;
        if (!_deepEquals(valueOf(row), valueOf(currentRow))) conflicts++;
      }
    }
  }

  planCollection(
    collection: 'myList',
    box: 'my_list',
    incoming: payload.snapshot.myList,
    existing: current.myList,
    identityOf: (row) => _identity(row, 'id'),
    keepNewer: false,
    valueOf: (row) => Map<String, dynamic>.of(row),
  );
  planCollection(
    collection: 'history',
    box: 'watch_history',
    incoming: payload.snapshot.history,
    existing: current.history,
    identityOf: (row) => _identity(row, 'showId'),
    keepNewer: true,
    valueOf: (row) => Map<String, dynamic>.of(row),
  );
  planCollection(
    collection: 'readHistory',
    box: 'read_history',
    incoming: payload.snapshot.readHistory,
    existing: current.readHistory,
    identityOf: (row) => _identity(row, 'showId'),
    keepNewer: true,
    valueOf: (row) => Map<String, dynamic>.of(row),
  );
  planCollection(
    collection: 'readPositions',
    box: 'read_positions',
    incoming: payload.snapshot.readPositions,
    existing: current.readPositions,
    identityOf: (row) => row['key'] is String && (row['key'] as String).isNotEmpty
        ? row['key'] as String
        : null,
    keepNewer: false,
    valueOf: (row) => Map<String, dynamic>.of(row)..remove('key'),
  );
  planCollection(
    collection: 'listStatus',
    box: 'list_status',
    incoming: payload.snapshot.listStatus,
    existing: current.listStatus,
    identityOf: (row) => row['key'] is String && (row['key'] as String).isNotEmpty
        ? row['key'] as String
        : null,
    keepNewer: false,
    valueOf: (row) => row['status'],
  );

  // Profile: add only when the receiver chose the sender's profile as
  // target and it does not exist yet; never overwrite an existing
  // profile's name/kids flag, and never carry a PIN (none exists in
  // the payload). A differing existing profile is a stated conflict.
  var profileCreated = false;
  var profileConflict = false;
  final existingProfile = current.profiles
      .where((p) => p['id'] is String && p['id'] == targetProfileId)
      .firstOrNull;
  final senderProfileId = payload.profile['id'];
  final senderName = payload.profile['name'];
  final senderBio = payload.profile['bio'];
  // The plan must never promise a profile the store would refuse
  // to adopt after commit (name counted in UTF-16 units like the
  // store, bio in runes, isKids strictly bool).
  final adoptable =
      senderProfileId is String &&
      senderProfileId == targetProfileId &&
      isValidProfileId(senderProfileId) &&
      senderName is String &&
      senderName.trim().isNotEmpty &&
      senderName.trim().length <= transferMaxProfileNameLength &&
      !profileTextHasUnsafeChars(senderName) &&
      (senderBio == null ||
          (senderBio is String &&
              senderBio.trim().runes.length <= transferMaxProfileBioLength &&
              !profileTextHasUnsafeChars(senderBio))) &&
      (!payload.profile.containsKey('isKids') ||
          payload.profile['isKids'] is bool);
  if (existingProfile == null &&
      adoptable &&
      !isGuestBucket &&
      current.profilesKey.isNotEmpty &&
      current.profiles.length < transferMaxProfiles) {
    profileCreated = true;
    writes.add(
      TransferWrite('viewer_profiles', current.profilesKey, [
        for (final p in current.profiles) Map<String, dynamic>.of(p),
        _cleanProfile(payload.profile),
      ]),
    );
  } else if (existingProfile == null &&
      senderProfileId == targetProfileId &&
      !isGuestBucket &&
      (!adoptable || current.profiles.length >= transferMaxProfiles)) {
    // Receiver is at the profile cap, or the sender profile could
    // not be adopted as-is: rows can still land in an existing
    // profile, but no profile is created.
    profileConflict = true;
    conflicts++;
  } else if (existingProfile != null &&
      senderProfileId == targetProfileId &&
      (existingProfile['name'] != payload.profile['name'] ||
          (existingProfile['isKids'] == true) !=
              (payload.profile['isKids'] == true))) {
    profileConflict = true;
    conflicts++;
  }

  var settingsChanged = 0;
  final settingsKeys = <String>[];
  for (final entry in _cleanSettings(payload.snapshot.settings).entries) {
    for (final kv in entry.value.entries) {
      final currentValue = current.settings[entry.key]?[kv.key];
      var value = kv.value;
      // Receiver tab order wins; tabs only the sender has append.
      if (entry.key == 'nav_prefs' &&
          kv.key == 'tabs' &&
          value is List &&
          currentValue is List) {
        final currentTabs = [
          for (final t in currentValue)
            if (t is String && _allowedTabs.contains(t)) t,
        ];
        final union = dedupeBy<String, String>(
          [
            ...currentTabs,
            for (final t in value)
              if (t is String && _allowedTabs.contains(t)) t,
          ],
          (t) => t,
        );
        value = reconcileOrder<String, String>(
          union,
          currentTabs,
          (t) => t,
        ).take(5).toList();
      }
      if (_deepEquals(value, currentValue)) continue;
      settingsChanged++;
      settingsKeys.add('${entry.key}.${kv.key}');
      if (applySettings) {
        writes.add(TransferWrite(entry.key, kv.key, value));
      }
    }
  }

  final preview = TransferPreview(
    newRows: newRows,
    updatedRows: updatedRows,
    existingRows: existingRows,
    conflicts: conflicts,
    rejected: rejected,
    settingsChanged: settingsChanged,
    settingsKeys: List.unmodifiable(settingsKeys..sort()),
    profileCreated: profileCreated,
    profileConflict: profileConflict,
    adultRejected: adultRejected,
    guestBucket: isGuestBucket,
    senderIsKids: senderIsKids,
    targetIsKids: kidsBucket,
  );
  final canonical = jsonEncode({
    'transferId': payload.transferId,
    'preview': preview.toJson(),
    'writes': [for (final w in writes) w.toJson()],
  });
  return TransferMergePlan(
    transferId: payload.transferId,
    preview: preview,
    writes: List.unmodifiable(writes),
    planHash: sha256.convert(utf8.encode(canonical)).toString(),
  );
}

