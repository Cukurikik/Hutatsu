part of 'transfer_payload.dart';

/// Snapshot of one device's transferable state, in payload shape.
/// The Hive adapter fills this for the sender; tests fill it directly.
class TransferSnapshot {
  const TransferSnapshot({
    required this.profile,
    this.myList = const [],
    this.history = const [],
    this.readHistory = const [],
    this.readPositions = const [],
    this.listStatus = const [],
    this.settings = const {},
    this.profiles = const [],
    this.profilesKey = '',
    this.bucketId = '',
  });

  final Map<String, dynamic> profile;
  final List<Map<String, dynamic>> myList;
  final List<Map<String, dynamic>> history;
  final List<Map<String, dynamic>> readHistory;

  /// Rows of `{key, pos, total, ...}`; key is the unscoped legacy key.
  final List<Map<String, dynamic>> readPositions;

  /// Rows of `{key, status}`; key is the unscoped legacy key.
  final List<Map<String, dynamic>> listStatus;
  final Map<String, Map<String, dynamic>> settings;

  /// Receiver-side only: existing profile definitions and the Hive
  /// key they live under, so the plan can add (never overwrite) one.
  final List<Map<String, dynamic>> profiles;
  final String profilesKey;

  /// Effective data bucket these rows belong to, when it differs
  /// from [profile]'s id: a signed-out guest with account data on
  /// the device reads/writes the `__device_guest__` bucket, never
  /// the account's. Empty means the profile id itself. The plan
  /// scopes writes to this bucket, so guest import cannot land in
  /// (or read existing rows from) the account bucket.
  final String bucketId;
}

/// Builds the exact payload map the sender seals. Only allowlisted
/// profile/settings fields and identity-bearing rows of the selected
/// profile are included; forbidden keys are stripped recursively.
Map<String, dynamic> buildTransferPayload({
  required TransferSnapshot snapshot,
  required String transferId,
  required int createdAtMs,
}) {
  final profile = _cleanProfile(snapshot.profile);
  final profileId = '${profile['id'] ?? ''}';
  // Bound sender timestamps by the sender clock when it looks like a
  // real epoch; the receiver re-clamps to its own clock regardless.
  final nowMs = createdAtMs > 1000000000000 ? createdAtMs + 300000 : 0;
  List<Map<String, dynamic>> rows(
    String collection,
    List<Map<String, dynamic>> source,
  ) => [
    for (final raw in source)
      if (raw['profileId'] == null || '${raw['profileId']}' == profileId)
        ?_cleanRow(collection, raw, nowMs: nowMs),
  ];
  return {
    'kind': transferPayloadKind,
    'version': transferPayloadVersion,
    'transferId': transferId,
    'createdAtMs': createdAtMs,
    'profile': profile,
    'library': {
      'myList': rows('myList', snapshot.myList),
      'history': rows('history', snapshot.history),
      'readHistory': rows('readHistory', snapshot.readHistory),
      'readPositions': rows('readPositions', snapshot.readPositions),
      'listStatus': rows('listStatus', snapshot.listStatus),
    },
    'settings': _cleanSettings(snapshot.settings),
  };
}

/// A payload that passed receiver validation, with the count of rows
/// or keys dropped during validation (other-profile rows, dangerous
/// URLs already removed by the sender, non-allowlisted settings).
class ValidatedTransferPayload {
  const ValidatedTransferPayload({
    required this.transferId,
    required this.profile,
    required this.snapshot,
    required this.rejected,
  });

  final String transferId;
  final Map<String, dynamic> profile;
  final TransferSnapshot snapshot;
  final int rejected;
}

void _checkDepthAndStrings(Object? node, int depth) {
  if (depth > transferMaxDepth) {
    throw const TransferException(
      'bad_payload',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  if (node is String && node.length > transferMaxStringLength) {
    throw const TransferException(
      'bad_payload',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  if (node is Map) {
    for (final value in node.values) {
      _checkDepthAndStrings(value, depth + 1);
    }
  } else if (node is List) {
    for (final value in node) {
      _checkDepthAndStrings(value, depth + 1);
    }
  }
}

/// Validates untrusted payload bytes on the receiver. Version or
/// shape problems refuse the whole payload; individual rows that
/// belong to another profile or lack identity are dropped and
/// counted, never merged into the agreed profile.
ValidatedTransferPayload validateTransferPayload(
  List<int> bytes, {
  int? nowMs,
}) {
  final receiverNowMs =
      nowMs ?? DateTime.now().millisecondsSinceEpoch;
  if (bytes.length > transferMaxPayloadBytes) {
    throw const TransferException(
      'payload_too_large',
      'This library is too large to move in one transfer.',
    );
  }
  Object? decoded;
  try {
    decoded = jsonDecode(utf8.decode(bytes));
  } catch (_) {
    throw const TransferException(
      'bad_payload',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  if (decoded is! Map) {
    throw const TransferException(
      'bad_payload',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  final raw = Map<String, dynamic>.from(decoded);
  if (raw['kind'] != transferPayloadKind) {
    throw const TransferException(
      'bad_payload',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  final version = raw['version'];
  if (version is! int || version != transferPayloadVersion) {
    throw const TransferException(
      'bad_version',
      'Update Hutatsu on both devices to move data between them.',
    );
  }
  if (raw.containsKey('sources') || raw.containsKey('bundles')) {
    throw const TransferException(
      'bad_payload',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  final transferId = raw['transferId'];
  if (transferId is! String ||
      !RegExp(r'^[0-9a-f]{64}$').hasMatch(transferId)) {
    throw const TransferException(
      'bad_payload',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  _checkDepthAndStrings(raw, 0);
  if (scanForbiddenTransferKeys(raw).isNotEmpty) {
    throw const TransferException(
      'forbidden_field',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  final profileRaw = raw['profile'];
  if (profileRaw is! Map) {
    throw const TransferException(
      'bad_payload',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  // A wrong-typed isKids must never silently become "not kids":
  // that would strip the Kids restrictions from a child profile.
  if (profileRaw.containsKey('isKids') && profileRaw['isKids'] is! bool) {
    throw const TransferException(
      'bad_payload',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  for (final field in const ['name', 'bio']) {
    final value = profileRaw[field];
    if (value is String && profileTextHasUnsafeChars(value)) {
      throw const TransferException(
        'bad_payload',
        'Transfer data is damaged. Nothing was changed.',
      );
    }
  }
  final profile = _cleanProfile(profileRaw);
  final profileId = profile['id'];
  final profileName = profile['name'];
  // Name length counts UTF-16 units, exactly like
  // ViewerProfileStore._validName: counting runes here let a
  // 13-emoji name pass validation and then fail adoption after
  // the commit had already landed.
  if (!isValidProfileId(profileId) ||
      profileName is! String ||
      profileName.isEmpty ||
      profileName.length > transferMaxProfileNameLength) {
    throw const TransferException(
      'bad_payload',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  final library = raw['library'];
  if (library is! Map) {
    throw const TransferException(
      'bad_payload',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  var rejected = 0;
  var totalRows = 0;
  List<Map<String, dynamic>> collection(String name) {
    final value = library[name];
    if (value == null) return const [];
    if (value is! List || value.length > transferMaxRowsPerCollection) {
      throw const TransferException(
        'bad_payload',
        'Transfer data is damaged. Nothing was changed.',
      );
    }
    totalRows += value.length;
    if (totalRows > transferMaxTotalRows) {
      throw const TransferException(
        'bad_payload',
        'Transfer data is damaged. Nothing was changed.',
      );
    }
    final out = <Map<String, dynamic>>[];
    for (final item in value) {
      if (item is! Map) {
        rejected++;
        continue;
      }
      final rowProfile = item['profileId'];
      final rawKey = item['key'];
      if ((rowProfile != null && '$rowProfile' != profileId) ||
          (rawKey is String && rawKey.startsWith('p:'))) {
        rejected++;
        continue;
      }
      final row = _cleanRow(name, item, nowMs: receiverNowMs);
      if (row == null) {
        rejected++;
        continue;
      }
      out.add(row);
    }
    return out;
  }

  final settingsRaw = raw['settings'];
  final settings = settingsRaw is Map
      ? _cleanSettings(settingsRaw, onRejected: () => rejected++)
      : <String, Map<String, dynamic>>{};
  if (settingsRaw != null && settingsRaw is! Map) {
    throw const TransferException(
      'bad_payload',
      'Transfer data is damaged. Nothing was changed.',
    );
  }
  final snapshot = TransferSnapshot(
    profile: profile,
    myList: collection('myList'),
    history: collection('history'),
    readHistory: collection('readHistory'),
    readPositions: collection('readPositions'),
    listStatus: collection('listStatus'),
    settings: settings,
  );
  return ValidatedTransferPayload(
    transferId: transferId,
    profile: profile,
    rejected: rejected,
    snapshot: snapshot,
  );
}

