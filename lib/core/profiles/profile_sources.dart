import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import '../hive/safe_box.dart';
import 'profile_scope.dart';
import 'package:hutatsu/core/async/serial_queue.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Which profile has which source switched on.
///
/// The files stay installed once for the whole device; this only records who
/// owns each one. A profile that "uses primary sources" has no list of its own:
/// it reads the default (primary) profile's.
///
/// Anything with no recorded owner belongs to the default profile. That is what
/// makes the update free for existing users: nothing is migrated, every
/// installed source already reads as the primary profile's.
///
/// Records are plain maps in one box, per namespace ([nsJs], [nsRepo], ...):
///   `owners:<ns>`  key -> [profile ids]
///   `off:<ns>`     key -> [profile ids that switched it off]
///   `uses:<id>`    bool — a non-default profile on the primary's list
class ProfileSources {
  ProfileSources({
    required String Function() activeProfileId,
    void Function()? onContextChanged,
  }) : _activeProfileId = activeProfileId,
       _onContextChanged = onContextChanged;

  static const String boxName = 'profile_sources';

  /// Hutatsu (JS) sources, by `providerKey(repoUrl, sourceId)`.
  static const String nsJs = 'js';

  /// Hutatsu (JS) repos, by manifest url.
  static const String nsRepo = 'repo';

  /// Stremio addons, by installation id.
  static const String nsStremio = 'stremio';

  /// CloudStream plugin files (by `internalName@repoTag`), their repos (by
  /// url), and per-source on/off (by `cs:` source id, in the `off` records).
  static const String nsCs = 'cs';
  static const String nsCsRepo = 'csrepo';

  /// Aniyomi / Mihon extensions (by package name) and their repos (by url).
  static const String nsAni = 'ani';
  static const String nsAniRepo = 'anirepo';
  static const String nsMihon = 'mihon';
  static const String nsMihonRepo = 'mihonrepo';
  static const String nsTsundoku = 'tsundoku';
  static const String nsTsundokuRepo = 'tsundokurepo';
  static const String nsIReader = 'ireader';
  static const String nsIReaderRepo = 'ireaderrepo';
  static const String nsKotatsu = 'kotatsu';
  static const String nsKotatsuRepo = 'kotatsurepo';

  /// Mangayomi sources (by source key) and repos (by url); LNReader plugins
  /// (by plugin id) and repos (by url).
  static const String nsMg = 'mg';
  static const String nsMgRepo = 'mgrepo';
  static const String nsLnr = 'lnr';
  static const String nsLnrRepo = 'lnrrepo';

  /// Nuvio plugin repos, by repo key (normalized manifest url).
  static const String nsNuvioRepo = 'nuviorepo';

  /// Seanime marketplaces, by repo key (normalized marketplace url).
  static const String nsSeanimeRepo = 'seanimerepo';

  /// Shosetsu repositories, by repo key (normalised base url).
  static const String nsShosetsuRepo = 'shosetsurepo';

  /// Hayase indexes, by repo key (normalised index url).
  static const String nsHayaseRepo = 'hayaserepo';

  /// Echo indexes, by repo key (normalised index url). Repo-only:
  /// artefact ownership follows the repo (ronde 59).
  static const String nsEchoRepo = 'echorepo';

  final String Function() _activeProfileId;

  /// Bumps the viewer's profile-context revision (wired in the
  /// injector). Flipping the ACTIVE profile's source bucket is a
  /// context change like a profile switch: caches rebuild and
  /// torrent downloads/streaming park instead of silently
  /// continuing under a different bucket (ronde 58 re-review
  /// HIGH 1).
  final void Function()? _onContextChanged;

  /// Bumped on every change, so caches that depend on the lists (the source
  /// picker) know to rebuild — also when the profile itself is switched.
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely<dynamic>(boxName);
  }

  Box<dynamic> get _box => Hive.box<dynamic>(boxName);

  String get activeProfile => _activeProfileId();

  /// Call after the profile is switched.
  void profileChanged() => revision.value++;

  bool usesPrimary(ProfileId profileId) =>
      profileId != kDefaultProfileId &&
      // A signed-out device with leftover account data runs as this guest
      // profile. It has no profile record to hold a switch, so it works
      // directly on the main list, same as before profiles existed.
      profileId != kGuestProfileId &&
      (_box.get('uses:$profileId') as bool? ?? true);

  Future<void> setUsesPrimary(ProfileId profileId, bool value) async {
    if (profileId == kDefaultProfileId) return;
    final changed = usesPrimary(profileId) != value;
    await _box.put('uses:$profileId', value);
    // Flipping the switch brings the "uses the main profile's sources" notice
    // back, even if it was closed before.
    if (changed) await _box.delete('banner:$profileId');
    revision.value++;
    // Only the active profile's bucket flip changes the live
    // context; flipping another profile's switch must not park
    // the active profile's downloads or stream.
    if (changed && profileId == activeProfile) {
      _onContextChanged?.call();
    }
  }

  /// Whether the active profile closed the "uses the main profile's sources"
  /// notice. Cleared whenever its "Use primary sources" switch changes.
  bool get bannerDismissed => _box.get('banner:$activeProfile') == true;

  Future<void> dismissBanner() async {
    await _box.put('banner:$activeProfile', true);
    revision.value++;
  }

  /// The profile whose list [profileId] actually reads.
  String effective([ProfileId? profileId]) {
    final id = profileId ?? activeProfile;
    if (id == kGuestProfileId) return kDefaultProfileId;
    return usesPrimary(ProfileId(id)) ? kDefaultProfileId : id;
  }

  /// True while the active profile is on the primary's list: it can look, but
  /// adding, removing and switching sources off belong to the primary profile.
  bool get isLocked => usesPrimary(ProfileId(activeProfile));

  /// A fresh copy, safe to change. Writers use this.
  Map<String, List<String>> _read(String name) {
    final raw = _box.get(name);
    if (raw is! Map) return <String, List<String>>{};
    // AY23: a poisoned entry (non-list value, non-string ids) reads
    // as unrecorded, never a crash — same rule as a corrupt whole
    // record. Valid string ids in a mixed entry still count.
    return {
      for (final e in raw.entries)
        if (e.value is List)
          '${e.key}': [
            for (final id in e.value as List)
              if (id is String && id.isNotEmpty) id,
          ],
    };
  }

  /// The parsed map, shared and read-only. Every screen asks "is this key mine?"
  /// once per row, so re-parsing the whole record each time was quadratic in
  /// the number of sources. Dropped on every write.
  final Map<String, Map<String, List<String>>> _views = {};
  Map<String, List<String>> _view(String name) => _views[name] ??= _read(name);

  Future<void> _put(String name, Object value) async {
    _views.remove(name);
    await _box.put(name, value);
  }

  Future<void> _write(String name, Map<String, List<String>> data) async {
    await _put(name, data);
    revision.value++;
  }

  /// Changes are read-modify-write on a whole record, so two at once (two
  /// Install taps in a row) would each start from the same old copy and the
  /// second would erase the first. One at a time, in order.
  final SerialQueue _tail = SerialQueue();
  Future<T> _serial<T>(Future<T> Function() op) => _tail.run(op);

  /// Profiles that own [key]. No record means the default profile.
  List<String> owners(String ns, String key) {
    final v = _view('owners:$ns')[key];
    return v == null || v.isEmpty ? const [kDefaultProfileId] : v;
  }

  /// AY23: the one door for source identity. Every list/search
  /// surface asks here who a `sourceId` key belongs to, and gets a
  /// named verdict instead of re-deriving ownership from a bool.
  /// An unknown namespace fails closed: it is nobody's source, not
  /// the main profile's by fallback.
  SourceOwnershipVerdict resolveSource(
    String ns,
    String key, [
    ProfileId? profileId,
  ]) {
    final me = effective(profileId);
    if (!allNamespaces.contains(ns)) {
      return SourceOwnershipVerdict(
        kind: SourceOwnershipKind.unknownNamespace,
        namespace: ns,
        key: key,
        owners: const [],
        effectiveProfileId: me,
      );
    }
    final recorded = recordedOwners(ns, key);
    if (recorded.isEmpty) {
      return SourceOwnershipVerdict(
        kind: SourceOwnershipKind.unrecordedDefault,
        namespace: ns,
        key: key,
        owners: owners(ns, key),
        effectiveProfileId: me,
      );
    }
    return SourceOwnershipVerdict(
      kind: recorded.contains(me)
          ? SourceOwnershipKind.ownedByEffectiveProfile
          : SourceOwnershipKind.ownedByOtherProfile,
      namespace: ns,
      key: key,
      owners: recorded,
      effectiveProfileId: me,
    );
  }

  /// Whether the active profile (through primary if it uses it) has [key].
  bool isVisible(String ns, String key, [ProfileId? profileId]) =>
      resolveSource(ns, key, profileId).visible;

  /// Owners actually recorded for [key], with no default-profile
  /// fallback: empty when nobody has claimed it yet. Restore
  /// paths use this to tell "already claimed" from "would fall
  /// back to the default profile".
  List<String> recordedOwners(String ns, String key) =>
      _view('owners:$ns')[key] ?? const [];

  bool _restoring = false;

  /// True inside [restoring]: a backup restore is installing
  /// sources and the backup's ownership lists are applied right
  /// after, so per-profile state in the backup belongs to the
  /// profiles the lists are about to name.
  bool get isRestoring => _restoring;

  /// Runs [body] with ownership claims switched off. A backup restore installs
  /// things as the active profile, which would hand every restored source to
  /// whoever is signed in; the backup's own ownership map is applied after
  /// instead ([importLists]).
  Future<T> restoring<T>(Future<T> Function() body) async {
    _restoring = true;
    try {
      return await body();
    } finally {
      _restoring = false;
    }
  }

  /// Give the active profile's list [key]. Idempotent.
  ///
  /// [alreadyOnDevice] tells a source installed before profiles existed (no
  /// record, so the default profile's) from a brand-new one (only the
  /// installing profile's). The registry knows which; we don't.
  Future<void> addOwner(
    String ns,
    String key, {
    required bool alreadyOnDevice,
    ProfileId? forProfile,
  }) {
    if (_restoring) return Future<void>.value();
    // Decided now (or captured by the caller when its operation
    // started), not whenever the queue gets to it: a profile flip
    // while an add/claim fetch is in flight must not hand the
    // source to whichever profile is active when it lands.
    final me = effective(forProfile);
    return _serial(() async {
      final data = _read('owners:$ns');
      final current =
          data[key] ?? (alreadyOnDevice ? const [kDefaultProfileId] : const []);
      if (data.containsKey(key) && current.contains(me)) return;
      data[key] = {...current, me}.toList();
      await _write('owners:$ns', data);
    });
  }

  /// Take [key] off the active profile's list. True when nobody owns it any
  /// more, i.e. the file itself can go.
  Future<bool> removeOwner(String ns, String key, {ProfileId? forProfile}) {
    // Same capture rule as [addOwner]: the profile that started
    // the removal is the one whose claim goes, even if the active
    // profile flips while the queue drains.
    final me = effective(forProfile);
    return _serial(() async {
      final data = _read('owners:$ns');
      final left = (data[key] ?? const [kDefaultProfileId])
          .where((p) => p != me)
          .toList();
      final off = _read('off:$ns');
      if (left.isEmpty) {
        data.remove(key);
        off.remove(key);
      } else {
        data[key] = left;
        off[key]?.remove(me);
      }
      await _put('off:$ns', off);
      await _write('owners:$ns', data);
      // An empty owner list is "no owner", not "the default's" — the caller is
      // about to delete the file, so the record is gone either way.
      return left.isEmpty;
    });
  }

  /// The urls in [all] that the active profile has (its own list, or the main
  /// profile's when it uses primary).
  List<String> ownedOf(String ns, Iterable<String> all) => [
    for (final k in all)
      if (isVisible(ns, k)) k,
  ];

  /// Forget [key] entirely — the file is gone for everyone (account sync
  /// replacing the main list, say).
  Future<void> dropKey(String ns, String key) => _serial(() async {
    final owners = _read('owners:$ns')..remove(key);
    final off = _read('off:$ns')..remove(key);
    await _put('off:$ns', off);
    await _write('owners:$ns', owners);
  });

  bool isOff(String ns, String key, [ProfileId? profileId]) =>
      (_view('off:$ns')[key] ?? const []).contains(effective(profileId));

  Future<void> setOff(String ns, String key, bool off) {
    final me = effective();
    return _serial(() async {
      final data = _read('off:$ns');
      final set = {...(data[key] ?? const <String>[])};
      off ? set.add(me) : set.remove(me);
      if (set.isEmpty) {
        data.remove(key);
      } else {
        data[key] = set.toList();
      }
      await _write('off:$ns', data);
    });
  }

  /// Whether any owner still has [key] switched on — what decides if the
  /// provider stays loaded in the runtime.
  bool anyOn(String ns, String key) {
    if (!allNamespaces.contains(ns)) return false;
    final off = _view('off:$ns')[key] ?? const [];
    return owners(ns, key).any((p) => !off.contains(p));
  }

  /// Every ownership namespace, exactly once. This is the single
  /// list backup, restore and [forgetProfile] all derive from: a new
  /// ecosystem adds its namespace here and nowhere else, so a deleted
  /// profile can never keep owning (or a backup silently drop) an
  /// ecosystem whose namespace was only added to one of the copies.
  static const List<String> allNamespaces = [
    nsJs,
    nsRepo,
    nsStremio,
    nsCs,
    nsCsRepo,
    nsAni,
    nsAniRepo,
    nsMihon,
    nsMihonRepo,
    nsTsundoku,
    nsTsundokuRepo,
    nsIReader,
    nsIReaderRepo,
    nsKotatsu,
    nsKotatsuRepo,
    nsMg,
    nsMgRepo,
    nsLnr,
    nsLnrRepo,
    nsNuvioRepo,
    nsSeanimeRepo,
    nsShosetsuRepo,
    nsHayaseRepo,
    nsEchoRepo,
  ];

  /// Namespaces carried in a backup. Stremio addons are not: they restore
  /// through their own encrypted backup, and their ids don't exist elsewhere.
  static List<String> get _backedUp => [
    for (final ns in allNamespaces)
      if (ns != nsStremio) ns,
  ];

  /// Every profile's list, for a backup: which profiles keep their own list, and
  /// who owns / has switched off what. Source and profile ids only.
  Map<String, dynamic> exportLists() {
    Map<String, Map<String, List<String>>> pick(String prefix) => {
      for (final ns in _backedUp)
        if (_read('$prefix:$ns').isNotEmpty) ns: _read('$prefix:$ns'),
    };
    return {
      'version': 1,
      'uses': {
        for (final k in _box.keys)
          if ('$k'.startsWith('uses:') && _box.get(k) is bool)
            '$k'.substring(5): _box.get(k),
      },
      'owners': pick('owners'),
      'off': pick('off'),
    };
  }

  /// Applies a backup's lists on top of this device's, never taking anything
  /// away: owners and switched-off sets are unioned, and a profile's
  /// "uses primary" choice is only set where this device has none yet. Bad
  /// shapes are skipped, not trusted.
  ///
  /// AY23: when [knownProfileIds] is given (the profiles that exist
  /// on this device), records naming a foreign profile are counted
  /// and quarantined — not applied. A foreign id must not silently
  /// own sources or hold switches here, or a later local profile
  /// reusing that id would inherit them with no pin re-verification.
  /// The caller surfaces the count; activation is the owner's call.
  /// Without [knownProfileIds] the legacy union applies (the caller
  /// could not tell foreign from local).
  Future<ProfileSourcesImportReport> importLists(
    Map<dynamic, dynamic> raw, {
    Set<String>? knownProfileIds,
  }) => _serial(() async {
    final foreignIds = <String>{};
    var foreignRecords = 0;
    bool isForeign(String id) =>
        knownProfileIds != null &&
        id != kDefaultProfileId.value &&
        id != kGuestProfileId.value &&
        !knownProfileIds.contains(id);
    if (raw['version'] != 1) {
      return const ProfileSourcesImportReport(
        foreignProfileIds: {},
        foreignRecords: 0,
      );
    }
    final uses = raw['uses'];
    if (uses is Map) {
      for (final e in uses.entries) {
        if (e.key is! String || e.value is! bool) continue;
        if (e.key == kDefaultProfileId.value) continue;
        if (isForeign(e.key as String)) {
          foreignIds.add(e.key as String);
          foreignRecords++;
          continue;
        }
        if (!_box.containsKey('uses:${e.key}')) {
          await _box.put('uses:${e.key}', e.value);
        }
      }
    }
    for (final prefix in ['owners', 'off']) {
      final section = raw[prefix];
      if (section is! Map) continue;
      for (final ns in _backedUp) {
        final incoming = section[ns];
        if (incoming is! Map || incoming.isEmpty) continue;
        final local = _read('$prefix:$ns');
        for (final e in incoming.entries) {
          if (e.key is! String || e.value is! List) continue;
          final ids = <String>[];
          for (final id in e.value as List) {
            if (id is! String || id.isEmpty) continue;
            if (isForeign(id)) {
              foreignIds.add(id);
              foreignRecords++;
            } else {
              ids.add(id);
            }
          }
          if (ids.isEmpty) continue;
          local[e.key as String] = {
            ...?local[e.key as String],
            ...ids,
          }.toList();
        }
        await _put('$prefix:$ns', local);
      }
    }
    revision.value++;
    return ProfileSourcesImportReport(
      foreignProfileIds: foreignIds,
      foreignRecords: foreignRecords,
    );
  });

  /// A deleted profile must stop counting as an owner, or its sources would
  /// never be removed from the device.
  Future<void> forgetProfile(ProfileId profileId) => _serial(() async {
    for (final ns in allNamespaces) {
      for (final prefix in ['owners', 'off']) {
        final data = _read('$prefix:$ns');
        for (final key in data.keys.toList()) {
          data[key] = data[key]!.where((p) => p != profileId).toList();
          if (data[key]!.isEmpty && prefix == 'off') data.remove(key);
        }
        await _put('$prefix:$ns', data);
      }
    }
    await _box.delete('uses:$profileId');
    await _box.delete('banner:$profileId');
    revision.value++;
  });
}

/// Thrown when a profile on the main profile's sources tries to change them.
/// `toString` is the message itself, so screens that print the error read well.
class SourcesLockedException implements Exception {
  const SourcesLockedException();

  static const String message = "This profile uses the main profile's sources.";

  @override
  String toString() => message;
}

/// AY23 named verdicts for [ProfileSources.resolveSource].
enum SourceOwnershipKind {
  /// Recorded owner includes the effective (active/primary) profile.
  ownedByEffectiveProfile,

  /// Recorded owners exist and none is the effective profile: the
  /// source belongs to another profile and stays out of this
  /// profile's lists and searches.
  ownedByOtherProfile,

  /// No owner recorded: a pre-profiles install, read as the main
  /// profile's so existing users lose nothing.
  unrecordedDefault,

  /// Namespace this build does not know: fail closed, nobody's.
  unknownNamespace,
}

/// AY23: `sourceId -> (namespace, pemilik)` in one named answer.
class SourceOwnershipVerdict {
  const SourceOwnershipVerdict({
    required this.kind,
    required this.namespace,
    required this.key,
    required this.owners,
    required this.effectiveProfileId,
  });

  final SourceOwnershipKind kind;
  final String namespace;
  final String key;
  final List<String> owners;
  final String effectiveProfileId;

  bool get visible =>
      kind == SourceOwnershipKind.ownedByEffectiveProfile ||
      (kind == SourceOwnershipKind.unrecordedDefault &&
          effectiveProfileId == kDefaultProfileId.value);
}

/// AY23: what a restore skipped as foreign, counted and labelled
/// instead of silently unioned.
class ProfileSourcesImportReport {
  const ProfileSourcesImportReport({
    required this.foreignProfileIds,
    required this.foreignRecords,
  });

  final Set<String> foreignProfileIds;

  /// Skipped owner/off/uses entries naming a foreign profile.
  final int foreignRecords;

  bool get hasForeign => foreignRecords > 0;
}
