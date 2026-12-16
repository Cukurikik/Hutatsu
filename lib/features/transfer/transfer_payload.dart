import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../core/collections/dedupe.dart';
import '../../core/collections/reconcile_order.dart';
import '../../core/collections/stable_sort.dart';
import '../../core/hive/hive_key.dart';
import '../../core/profiles/profile_scope.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'transfer_protocol.dart';

/// Payload construction, receiver-side validation, and the pure merge
/// plan for LAN device transfer.
///
/// Scope of v1, stated honestly in the UI: the selected profile's
/// library/history/reading rows, the profile definition itself
/// (without any PIN or hash — a transferred profile arrives unlocked
/// and the receiver may lock it locally), and an explicit per-key
/// allowlist of harmless settings. Extension/source bundles are NOT
/// in v1: repo URLs from a peer are a supply-chain decision, so
/// sources stay a separate, deliberate install on the new device.
/// Credentials of every kind are excluded by construction (allowlist
/// building) and refused on receipt (forbidden-field scan), so a
/// crafted payload cannot smuggle tokens into the receiver either.
const int transferPayloadVersion = 1;
const String transferPayloadKind = 'hutatsu-transfer';

/// Caps that keep a hostile or broken peer from exhausting the
/// receiver: rows per collection, total rows, string length, and
/// JSON nesting depth.
const int transferMaxRowsPerCollection = 50000;
const int transferMaxTotalRows = 100000;
const int transferMaxStringLength = 16384;
const int transferMaxDepth = 12;

/// Settings that may move, per box and per key. Anything not listed —
/// incognito (`privacy_prefs`), domain overrides, DNS, external
/// player package, extension auto-update, source order, profile
/// definitions via settings — never leaves the sender and is dropped
/// (and counted) if a crafted payload contains it.
const Map<String, Set<String>> transferSettingsAllowlist = {
  'playback_prefs': {
    'defaultQuality',
    'defaultCategory',
    'autoplayNext',
    'autoplayTrailer',
    'trailerHd',
    'defaultSpeed',
    'seekSeconds',
    'tvSeekSeconds',
    'seekButtons',
    'keepScreenOn',
    'playerOrientation',
    'portraitVideoEdgeToEdge',
    'inAppMiniPlayer',
    'autoPip',
    'autoResume',
    'askOnJump',
    'autoAddToMyList',
    'closeConfirmation',
    'gestureControls',
    'swipeSeek',
  },
  'theme_prefs': {
    'accent',
    'amoled',
    'materialYou',
    'adaptiveColour',
    'titleLogo',
    'backgroundColour',
  },
  'locale_prefs': {'locale'},
  'reader_prefs': {
    'fontSize',
    'lineHeight',
    'theme',
    'marginWidth',
    'direction',
    'paperPageTurn',
    'background',
    'showPageNumber',
    'keepScreenOn',
    'fullscreen',
    'volumeKeyPaging',
    'invertVolumeKeys',
    'overscrollChapter',
    'letterSpacing',
    'wordSpacing',
    'autoWebtoon',
    'novelBgOpacity',
    'autoScrollSpeedScale',
    'preloadCount',
    'readingMode',
    'fitMode',
    'mangaBackground',
    'doublePageLandscape',
    'cropBorders',
    'webtoonPageGap',
    'colorFilter',
    'customColorFilter',
    'customFilterColor',
    'customFilterBlend',
    'brightness',
    'orientation',
    'fontFamily',
    'textAlignJustify',
    'paragraphSpacing',
    'novelPaginated',
    'novelPaperPageTurn',
    'textDirection',
  },
  'nav_prefs': {'tabs', 'start', 'keepDockExpanded', 'style'},
  'ui_prefs': {'listAnimStyle'},
  'search_view_prefs': {'layout', 'sort'},
};

/// Profile fields that may move. No PIN, hash, recovery code, or lock
/// state exists in this list, by design.
const Set<String> transferProfileFields = {
  'id',
  'name',
  'bio',
  'avatar',
  'isKids',
  'photoUrl',
  'coverUrl',
  'accentColor',
  'materialYou',
  'amoled',
};

/// Normalized (lowercase, `_`/`-` removed) key names that must never
/// appear anywhere in a transfer payload, at any depth.
const Set<String> transferForbiddenKeys = {
  'accesstoken',
  'refreshtoken',
  'idtoken',
  'session',
  'supabasesession',
  'authcache',
  'authorization',
  'bearer',
  'cookie',
  'cookies',
  'setcookie',
  'password',
  'passwd',
  'pin',
  'pinhash',
  'recoverycode',
  'secret',
  'qrsecret',
  'pairpin',
  'clienttoken',
  'rememberedtoken',
  'privatekey',
  'apikey',
  'clientsecret',
  'userconfig',
  'providersettings',
  'discord',
  'downloadprefs',
  'trustpin',
  'fcmtoken',
  'pushtoken',
  'deviceid',
};

String _normalizeKey(String key) =>
    key.toLowerCase().replaceAll('_', '').replaceAll('-', '');

/// Recursive forbidden-field scan used by tests (bait stores) and by
/// receiver validation. Returns the offending normalized keys found.
Set<String> scanForbiddenTransferKeys(Object? node, [int depth = 0]) {
  final found = <String>{};
  if (depth > transferMaxDepth) return found;
  if (node is Map) {
    for (final entry in node.entries) {
      final key = _normalizeKey('${entry.key}');
      if (transferForbiddenKeys.contains(key)) found.add(key);
      found.addAll(scanForbiddenTransferKeys(entry.value, depth + 1));
    }
  } else if (node is List) {
    for (final item in node) {
      found.addAll(scanForbiddenTransferKeys(item, depth + 1));
    }
  }
  return found;
}

Object? _stripForbidden(Object? node, [int depth = 0]) {
  if (depth > transferMaxDepth) return null;
  if (node is Map) {
    return {
      for (final entry in node.entries)
        if (!transferForbiddenKeys.contains(_normalizeKey('${entry.key}')))
          '${entry.key}': _stripForbidden(entry.value, depth + 1),
    };
  }
  if (node is List) {
    return [for (final item in node) _stripForbidden(item, depth + 1)];
  }
  return node;
}

bool _safeUrl(Object? value) {
  if (value is! String || value.isEmpty) return false;
  final uri = Uri.tryParse(value);
  if (uri == null) return false;
  return uri.scheme.isEmpty || uri.scheme == 'http' || uri.scheme == 'https';
}

Map<String, dynamic> _cleanRow(Map<dynamic, dynamic> raw) {
  final row = Map<String, dynamic>.from(
    _stripForbidden(raw) as Map<String, dynamic>,
  );
  for (final field in const ['url', 'photoUrl', 'coverUrl', 'image', 'poster']) {
    if (row.containsKey(field) && !_safeUrl(row[field])) {
      row.remove(field);
    }
  }
  return row;
}

Map<String, dynamic> _cleanProfile(Map<dynamic, dynamic> raw) {
  final profile = <String, dynamic>{};
  for (final field in transferProfileFields) {
    if (!raw.containsKey(field)) continue;
    final value = raw[field];
    if ((field == 'photoUrl' || field == 'coverUrl') && !_safeUrl(value)) {
      continue;
    }
    profile[field] = value;
  }
  return profile;
}

Map<String, Map<String, dynamic>> _cleanSettings(
  Map<dynamic, dynamic> raw, {
  void Function()? onRejected,
}) {
  final out = <String, Map<String, dynamic>>{};
  for (final entry in raw.entries) {
    final allowed = transferSettingsAllowlist['${entry.key}'];
    if (allowed == null || entry.value is! Map) {
      onRejected?.call();
      continue;
    }
    final box = <String, dynamic>{};
    for (final kv in (entry.value as Map).entries) {
      final key = '${kv.key}';
      final value = kv.value;
      final scalar =
          value == null || value is bool || value is num || value is String;
      final scalarList =
          value is List &&
          value.every((v) => v is bool || v is num || v is String);
      if (!allowed.contains(key) || (!scalar && !scalarList)) {
        onRejected?.call();
        continue;
      }
      box[key] = value is List ? List.of(value) : value;
    }
    if (box.isNotEmpty) out['${entry.key}'] = box;
  }
  return out;
}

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
  List<Map<String, dynamic>> rows(List<Map<String, dynamic>> source) => [
    for (final raw in source)
      if (raw['profileId'] == null || '${raw['profileId']}' == profileId)
        _cleanRow(raw),
  ];
  return {
    'kind': transferPayloadKind,
    'version': transferPayloadVersion,
    'transferId': transferId,
    'createdAtMs': createdAtMs,
    'profile': profile,
    'library': {
      'myList': rows(snapshot.myList),
      'history': rows(snapshot.history),
      'readHistory': rows(snapshot.readHistory),
      'readPositions': rows(snapshot.readPositions),
      'listStatus': rows(snapshot.listStatus),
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
ValidatedTransferPayload validateTransferPayload(List<int> bytes) {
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
  final profile = _cleanProfile(profileRaw);
  final profileId = profile['id'];
  final profileName = profile['name'];
  if (profileId is! String ||
      profileId.isEmpty ||
      profileId.length > 128 ||
      profileName is! String ||
      profileName.isEmpty ||
      profileName.length > 64) {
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
      final row = _cleanRow(item);
      final rowProfile = row['profileId'];
      final rowKey = row['key'];
      if ((rowProfile != null && '$rowProfile' != profileId) ||
          (rowKey is String && rowKey.startsWith('p:'))) {
        rejected++;
        continue;
      }
      row.remove('profileId');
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
    required this.profileCreated,
    required this.profileConflict,
  });

  final int newRows;
  final int updatedRows;
  final int existingRows;
  final int conflicts;
  final int rejected;
  final int settingsChanged;
  final bool profileCreated;
  final bool profileConflict;

  bool get isEmpty => newRows == 0 && updatedRows == 0 && settingsChanged == 0;

  Map<String, dynamic> toJson() => {
    'newRows': newRows,
    'updatedRows': updatedRows,
    'existingRows': existingRows,
    'conflicts': conflicts,
    'rejected': rejected,
    'settingsChanged': settingsChanged,
    'profileCreated': profileCreated,
    'profileConflict': profileConflict,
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
  if (source is! String || source.isEmpty || id == null || '$id'.isEmpty) {
    return null;
  }
  return '$source::$id';
}

int _updatedAt(Map<String, dynamic> row) {
  final value = row['updatedAt'] ?? row['updatedMs'];
  return value is num ? value.toInt() : 0;
}

bool _deepEquals(Object? a, Object? b) =>
    jsonEncode(a) == jsonEncode(b);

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
/// collection primitives so preview and commit cannot drift.
TransferMergePlan computeTransferPlan({
  required ValidatedTransferPayload payload,
  required TransferSnapshot current,
  required String targetProfileId,
  required bool applySettings,
}) {
  final writes = <TransferWrite>[];
  var newRows = 0;
  var updatedRows = 0;
  var existingRows = 0;
  var conflicts = 0;
  var rejected = payload.rejected;

  void planCollection({
    required String box,
    required List<Map<String, dynamic>> incoming,
    required List<Map<String, dynamic>> existing,
    required String? Function(Map<String, dynamic>) identityOf,
    required bool keepNewer,
    required Object? Function(Map<String, dynamic>) valueOf,
  }) {
    final existingById = <String, Map<String, dynamic>>{};
    for (final row in existing) {
      final id = identityOf(row);
      if (id != null) existingById[id] = row;
    }
    // Incoming duplicates collapse deterministically before counting:
    // keep-newer collections keep the newest copy, others the first.
    final deduped = keepNewer
        ? dedupeBy<Map<String, dynamic>, String>(
            incoming,
            identityOf,
            keep: DedupeKeep.best,
            scoreOf: _updatedAt,
          )
        : dedupeBy<Map<String, dynamic>, String>(incoming, identityOf);
    conflicts += incoming.length - deduped.length;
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
      final scopedKey = profileScopedKey(
        ProfileId(targetProfileId),
        hiveKey(id),
      );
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
      } else {
        existingRows++;
        if (!_deepEquals(valueOf(row), valueOf(currentRow))) conflicts++;
      }
    }
  }

  planCollection(
    box: 'my_list',
    incoming: payload.snapshot.myList,
    existing: current.myList,
    identityOf: (row) => _identity(row, 'id'),
    keepNewer: false,
    valueOf: (row) => Map<String, dynamic>.of(row),
  );
  planCollection(
    box: 'watch_history',
    incoming: payload.snapshot.history,
    existing: current.history,
    identityOf: (row) => _identity(row, 'showId'),
    keepNewer: true,
    valueOf: (row) => Map<String, dynamic>.of(row),
  );
  planCollection(
    box: 'read_history',
    incoming: payload.snapshot.readHistory,
    existing: current.readHistory,
    identityOf: (row) => _identity(row, 'showId'),
    keepNewer: true,
    valueOf: (row) => Map<String, dynamic>.of(row),
  );
  planCollection(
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
      .where((p) => '${p['id']}' == targetProfileId)
      .firstOrNull;
  if (existingProfile == null &&
      '${payload.profile['id']}' == targetProfileId &&
      current.profilesKey.isNotEmpty) {
    profileCreated = true;
    writes.add(
      TransferWrite('viewer_profiles', current.profilesKey, [
        for (final p in current.profiles) Map<String, dynamic>.of(p),
        Map<String, dynamic>.of(payload.profile),
      ]),
    );
  } else if (existingProfile != null &&
      '${payload.profile['id']}' == targetProfileId &&
      (existingProfile['name'] != payload.profile['name'] ||
          (existingProfile['isKids'] == true) !=
              (payload.profile['isKids'] == true))) {
    profileConflict = true;
    conflicts++;
  }

  var settingsChanged = 0;
  for (final entry in payload.snapshot.settings.entries) {
    for (final kv in entry.value.entries) {
      final currentValue = current.settings[entry.key]?[kv.key];
      var value = kv.value;
      // Receiver tab order wins; tabs only the sender has append.
      if (entry.key == 'nav_prefs' &&
          kv.key == 'tabs' &&
          value is List &&
          currentValue is List) {
        final union = dedupeBy<String, String>(
          [
            for (final t in currentValue) '$t',
            for (final t in value) '$t',
          ],
          (t) => t,
        );
        value = reconcileOrder<String, String>(
          union,
          [for (final t in currentValue) '$t'],
          (t) => t,
        );
      }
      if (_deepEquals(value, currentValue)) continue;
      settingsChanged++;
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
    profileCreated: profileCreated,
    profileConflict: profileConflict,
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
