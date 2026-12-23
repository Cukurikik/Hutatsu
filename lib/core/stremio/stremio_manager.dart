import '../profiles/profile_scope.dart';
import '../profiles/profile_sources.dart';
import 'dart:async';
import 'dart:convert' show jsonDecode, jsonEncode, utf8;

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:hutatsu_source_bridge/stremio.dart';

import '../cache/index_cache.dart';
import '../cache/memory_cache.dart';
import '../hive/safe_box.dart';
import 'stremio_addon_url.dart';
import 'stremio_link_session.dart';
import 'stremio_ref.dart';
import 'package:json_annotation/json_annotation.dart';
import 'package:hutatsu/core/async/serial_queue.dart';
import 'package:hutatsu/core/async/single_flight.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import '../time/clock.dart';

export 'stremio_addon_url.dart'
    show StremioInstallErrorKind, StremioInstallException;

part 'stremio_configuration.dart';
part 'stremio_manager.g.dart';

/// The manual [StremioInstallation] reader was deliberately tolerant:
/// string lists stayed lazily cast, non-map resource/catalog/extra
/// entries were skipped, `enabled` was anything-but-false, and
/// `configurable`/extra `isRequired` were literally-true. The nested
/// descriptor/catalog/extra types live in the bridge package and cannot
/// be annotated, so these converters reproduce the manual shapes and
/// tolerances exactly for the generated code.
List<String> _castStringListFromJson(Object? value) =>
    (value as List?)?.cast<String>() ?? const [];
List<StremioResourceDescriptor> _stremioResourcesFromJson(Object? value) =>
    ((value as List?) ?? const [])
        .whereType<Map>()
        .map(
          (r) => StremioResourceDescriptor(
            name: r['name'] as String,
            types: (r['types'] as List?)?.cast<String>() ?? const [],
            idPrefixes: (r['idPrefixes'] as List?)?.cast<String>() ?? const [],
          ),
        )
        .toList(growable: false);
List<Map<String, dynamic>> _stremioResourcesToJson(
  List<StremioResourceDescriptor> value,
) => value
    .map((r) => {'name': r.name, 'types': r.types, 'idPrefixes': r.idPrefixes})
    .toList(growable: false);
List<StremioCatalog> _stremioCatalogsFromJson(Object? value) =>
    ((value as List?) ?? const [])
        .whereType<Map>()
        .map(
          (c) => StremioCatalog(
            type: c['type'] as String,
            id: c['id'] as String,
            name: c['name'] as String,
            extras: ((c['extras'] as List?) ?? const [])
                .whereType<Map>()
                .map(
                  (e) => StremioExtra(
                    name: e['name'] as String,
                    isRequired: e['isRequired'] == true,
                    options: (e['options'] as List?)?.cast<String>() ?? const [],
                  ),
                )
                .toList(growable: false),
          ),
        )
        .toList(growable: false);
List<Map<String, dynamic>> _stremioCatalogsToJson(
  List<StremioCatalog> value,
) => value
    .map(
      (c) => {
        'type': c.type,
        'id': c.id,
        'name': c.name,
        'extras': c.extras
            .map(
              (e) => {
                'name': e.name,
                'isRequired': e.isRequired,
                'options': e.options,
              },
            )
            .toList(growable: false),
      },
    )
    .toList(growable: false);
bool _enabledFromJson(Object? value) => value != false;
bool _trueOnlyFromJson(Object? value) => value == true;
List<String> _hiddenCatalogsFromJson(Object? value) =>
    (value as List?)?.whereType<String>().toList() ?? const [];

/// Secret storage for configured addon base URLs.
///
/// URLs can carry debrid keys or account tokens, so they never go into Hive,
/// logs or unencrypted exports.
abstract interface class StremioSecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class StremioSecureStore implements StremioSecretStore {
  const StremioSecureStore([this._storage = const FlutterSecureStorage()]);

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// One installed addon. The configured URL lives in secure storage; this is
/// the public snapshot plus local state.
@JsonSerializable()
class StremioInstallation {
  const StremioInstallation({
    required this.id,
    required this.name,
    required this.version,
    required this.manifestId,
    required this.types,
    required this.idPrefixes,
    required this.resources,
    required this.catalogs,
    required this.enabled,
    required this.revision,
    required this.createdAt,
    required this.urlDigest,
    this.description,
    this.logo,
    this.position,
    this.hiddenCatalogs = const [],
    this.configurationUrl,
    this.configurable = false,
    this.adult = false,
    this.configurationRequired = false,
  });

  final EntityId id;
  final String name;
  final String version;
  final ManifestId manifestId;
  @JsonKey(fromJson: _castStringListFromJson)
  final List<String> types;
  @JsonKey(fromJson: _castStringListFromJson)
  final List<String> idPrefixes;
  @JsonKey(
    fromJson: _stremioResourcesFromJson,
    toJson: _stremioResourcesToJson,
  )
  final List<StremioResourceDescriptor> resources;
  @JsonKey(fromJson: _stremioCatalogsFromJson, toJson: _stremioCatalogsToJson)
  final List<StremioCatalog> catalogs;
  @JsonKey(fromJson: _enabledFromJson)
  final bool enabled;
  @JsonKey(defaultValue: 0)
  final int revision;
  @JsonKey(defaultValue: 0)
  final int createdAt;
  @JsonKey(defaultValue: '')
  final String urlDigest;
  final String? description;
  final ImageUrl? logo;
  final int? position;
  @JsonKey(fromJson: _hiddenCatalogsFromJson)
  final List<String> hiddenCatalogs;
  final ApiUrl? configurationUrl;
  @JsonKey(fromJson: _trueOnlyFromJson)
  final bool configurable;

  /// Ronde 55: `behaviorHints.adult` / `configurationRequired`
  /// from the last proven manifest. The bridge manifest type
  /// drops both, so the raw refresh reads them itself. An
  /// installed addon is never hidden automatically when these
  /// flip (ronde 50: Installed is not directory-gated); the UI
  /// badges them honestly instead.
  @JsonKey(fromJson: _trueOnlyFromJson)
  final bool adult;
  @JsonKey(fromJson: _trueOnlyFromJson)
  final bool configurationRequired;

  StremioInstallation copyWith({
    bool? enabled,
    int? revision,
    int? position,
    List<String>? hiddenCatalogs,
    bool? adult,
    bool? configurationRequired,
  }) => StremioInstallation(
    id: id,
    name: name,
    version: version,
    manifestId: manifestId,
    types: types,
    idPrefixes: idPrefixes,
    resources: resources,
    catalogs: catalogs,
    enabled: enabled ?? this.enabled,
    revision: revision ?? this.revision,
    createdAt: createdAt,
    urlDigest: urlDigest,
    description: description,
    logo: logo,
    position: position ?? this.position,
    hiddenCatalogs: hiddenCatalogs ?? this.hiddenCatalogs,
    configurationUrl: configurationUrl,
    configurable: configurable,
    adult: adult ?? this.adult,
    configurationRequired:
        configurationRequired ?? this.configurationRequired,
  );

  bool isCatalogVisible(String type, CatalogId catalogId) =>
      !hiddenCatalogs.contains(jsonEncode([type, catalogId]));

  bool supports(String resource) => resources.any((r) => r.name == resource);

  StremioResourceDescriptor? resource(String name) {
    for (final r in resources) {
      if (r.name == name) return r;
    }
    return null;
  }

  bool accepts(String type, ItemId itemId, {String resourceName = 'stream'}) {
    if (types.isNotEmpty && !types.contains(type)) return false;
    final specific = resource(resourceName);
    if (specific == null) return true;
    if (!specific.acceptsType(type)) return false;
    return specific.acceptsId(itemId) &&
        (idPrefixes.isEmpty || idPrefixes.any((p) => itemId.startsWith(p)));
  }

  Map<String, dynamic> toJson() => _$StremioInstallationToJson(this);

  static StremioInstallation fromJson(Map<String, dynamic> json) =>
      _$StremioInstallationFromJson(json);
}

/// Owns installed Stremio addons, their secrets, bounded caches and request
/// coalescing. The protocol client stays HTTP-only.
class StremioManager extends ChangeNotifier {
  StremioManager({
    StremioClient? client,
    StremioSecretStore? secrets,
    Clock? clock,
    this.manifestTtl = const Duration(minutes: 15),
    this.metaTtl = const Duration(minutes: 5),
    this.streamsTtl = const Duration(seconds: 30),
    this.allowHttp = false,
    this.maxCacheEntries = 200,
    this.profiles,
    IndexCache? indexCache,
    IndexFetcher? indexFetcher,
  }) : _client = client ?? StremioClient(allowHttp: allowHttp),
       _secrets = secrets ?? const StremioSecureStore(),
       _clock = clock ?? const SystemClock(),
       _indexCache = indexCache,
       _indexFetcher = indexFetcher;

  static const String boxName = 'stremio_installations';
  static const String _secretPrefix = 'stremio:base:';
  static const _aliasesKey = '_configuration_aliases';
  static const _defaultMetadataRemovedKey = '_default_metadata_removed';

  final StremioClient _client;
  final StremioSecretStore _secrets;
  final Clock _clock;

  /// Ronde 55 persistent manifest cache. Null keeps the bridge
  /// client + 15-minute memory cache (unit tests); production
  /// injects the shared cache + Dio transport so an installed
  /// manifest gets 24h TTL/ETag/stale-on-error. The cache key
  /// is a hash, so a configured token URL never lands on disk.
  final IndexCache? _indexCache;
  final IndexFetcher? _indexFetcher;
  final Map<String, IndexCacheFreshness> _manifestStatus = {};
  final Set<String> _manifestIdChanged = {};

  IndexCacheFreshness? manifestStatus(EntityId id) =>
      _manifestStatus[_aliases[id] ?? id];
  bool manifestIsStale(EntityId id) =>
      manifestStatus(id) == IndexCacheFreshness.stale;

  /// True when the last refresh proved a DIFFERENT manifest id
  /// at the configured URL: the installation was NOT re-bound
  /// silently; the user must reconfigure/remove explicitly.
  bool manifestIdChanged(EntityId id) =>
      _manifestIdChanged.contains(_aliases[id] ?? id);

  final Duration manifestTtl;
  final Duration metaTtl;
  final Duration streamsTtl;
  final bool allowHttp;
  final int maxCacheEntries;

  /// Which profile has which addon. Null = one shared list (tests, older wiring).
  /// The addon itself is stored once; this only decides who sees and has it on.
  final ProfileSources? profiles;

  /// A profile on the main profile's list can look but not change it.
  void _requireOwnList() {
    // Same typed refusal as every other manager, so screens render the
    // localized locked sentence instead of this English message.
    if (profiles?.isLocked ?? false) {
      throw const SourcesLockedException();
    }
  }

  bool _visible(StremioInstallation i) =>
      profiles == null ||
      // The built-in metadata addon is the app's own catalogue: every profile
      // keeps it, whatever list it has.
      i.id == defaultMetadataId ||
      profiles!.isVisible(ProfileSources.nsStremio, i.id);

  final Map<String, StremioInstallation> _installations = {};
  // LRU with a per-entry TTL (manifest/meta/streams/subtitle tracks);
  // an expired entry is removed by the lookup that finds it, exactly
  // as the old remove-check-reinsert lookup behaved.
  late final _cache = MemoryCache<String, Object?>(
    capacity: maxCacheEntries,
    evictExpiredOnAccess: true,
    touchOnGet: true,
    touchOnPut: true,
    clock: _clock,
  );
  final _inflight = SingleFlight<String, Object?>();
  final Map<String, String> _aliases = {};
  final SerialQueue _writes = SerialQueue();

  Future<T> _write<T>(Future<T> Function() operation) =>
      _writes.run(operation);

  void _configurationChanged() {
    _cache.clear();
    _revision++;
    notifyListeners();
  }

  var _initialized = false;
  var _sequence = 0;
  var _revision = 0;
  var _listeningToProfiles = false;

  void _profilesChanged() {
    _cache.clear();
    _revision++;
    notifyListeners();
  }

  bool get isInitialized => _initialized;

  /// Bumped on every successful install/configure/enable/remove, so source
  /// pickers and Home can refresh without polling the box.
  int get revision => _revision;

  List<StremioInstallation> get installations => _installationsFor(null);

  /// The addons [profileId] (default: the active one) has, with that profile's
  /// own on/off switch applied.
  List<StremioInstallation> _installationsFor(ProfileId? profileId) {
    final p = profiles;
    if (p != null && !_listeningToProfiles) {
      _listeningToProfiles = true;
      p.revision.addListener(_profilesChanged);
    }
    final list =
        [
          for (final i in _installations.values)
            if (p == null ||
                i.id == defaultMetadataId ||
                p.isVisible(ProfileSources.nsStremio, i.id, profileId))
              p != null && p.isOff(ProfileSources.nsStremio, i.id, profileId)
                  ? i.copyWith(enabled: false)
                  : i,
        ]..sort((a, b) {
          final byCreated = (a.position ?? a.createdAt).compareTo(
            b.position ?? b.createdAt,
          );
          return byCreated != 0 ? byCreated : a.id.compareTo(b.id);
        });
    return List.unmodifiable(list);
  }

  List<StremioInstallation> get enabled =>
      installations.where((i) => i.enabled).toList(growable: false);

  StremioInstallation? byId(EntityId id) => _installations[_aliases[id] ?? id];

  bool canOpen(StremioRef ref, {int? revision}) {
    if (isVerifiedStremioId(EntityId(ref.itemId))) return true;
    final origin = byId(EntityId(ref.installationId));
    return origin != null &&
        origin.enabled &&
        (revision == null || origin.revision == revision);
  }

  Future<void> init() async {
    if (_initialized) return;
    final box = Hive.isBoxOpen(boxName)
        ? Hive.box<Map>(boxName)
        : await openBoxSafely<Map>(boxName);
    _installations
      ..clear()
      ..addEntries(
        box.keys
            .where(
              (key) => key != _defaultMetadataRemovedKey && key != _aliasesKey,
            )
            .map((key) {
              final raw = box.get(key);
              final installation = StremioInstallation.fromJson(
                Map<String, dynamic>.from(raw!),
              );
              return MapEntry(installation.id, installation);
            }),
      );
    _aliases.addAll(Map<String, String>.from(box.get(_aliasesKey) ?? const {}));
    _initialized = true;
  }

  static const defaultMetadataId = 'stremio_cinemeta';
  static const defaultMetadataUrl = 'https://v3-cinemeta.strem.io';

  /// Seed public metadata without holding startup on a network request.
  Future<void> ensureDefaultMetadata() => _write(_ensureDefaultMetadata);

  /// Owner order 23 Dec 2026: Stremio is not a built-in/default.
  /// Removes the previously seeded default metadata addon (only the
  /// app-seeded entry; manual installs keep their own ids and stay)
  /// and records the removal so no seed path resurrects it.
  Future<void> removeDefaultMetadataSeed() =>
      _write(_removeDefaultMetadataSeed);

  Future<void> _removeDefaultMetadataSeed() async {
    await init();
    final box = await _box;
    final had = _installations.remove(defaultMetadataId) != null;
    if (had) await box.delete(defaultMetadataId);
    await box.put(_defaultMetadataRemovedKey, {'removed': true});
    if (had) {
      _revision++;
      notifyListeners();
    }
  }

  Future<void> _ensureDefaultMetadata() async {
    await init();
    if ((await _box).get(_defaultMetadataRemovedKey)?['removed'] == true) {
      return;
    }
    final current = _installations[defaultMetadataId];
    if (_installations.values.any(
          (i) =>
              i.manifestId == 'com.linvo.cinemeta' && i.id != defaultMetadataId,
        ) ||
        (current != null && current.catalogs.length != 2)) {
      return;
    }
    const extras = [StremioExtra(name: 'search'), StremioExtra(name: 'skip')];
    final yearExtras = [
      StremioExtra(
        name: 'genre',
        isRequired: true,
        options: ['${_clock.now().year}'],
      ),
      const StremioExtra(name: 'skip'),
    ];
    final item =
        _fromManifest(
          id: EntityId(defaultMetadataId),
          manifest: StremioManifest(
            id: 'com.linvo.cinemeta',
            name: 'Cinemeta',
            version: '3.0.0',
            description: 'Movie and series catalogues and metadata',
            types: ['movie', 'series'],
            idPrefixes: ['tt'],
            resources: [
              StremioResourceDescriptor(name: 'catalog'),
              StremioResourceDescriptor(name: 'meta'),
            ],
            catalogs: [
              for (final type in ['movie', 'series'])
                StremioCatalog(
                  type: type,
                  id: 'top',
                  name: 'Popular',
                  extras: extras,
                ),
              for (final type in ['movie', 'series'])
                StremioCatalog(
                  type: type,
                  id: 'year',
                  name: 'New',
                  extras: yearExtras,
                ),
              for (final type in ['movie', 'series'])
                StremioCatalog(
                  type: type,
                  id: 'imdbRating',
                  name: 'Featured',
                  extras: const [StremioExtra(name: 'skip')],
                ),
            ],
          ),
          digest: stremioAddonUrlDigest(Uri.parse(defaultMetadataUrl)),
          createdAt: current?.createdAt ?? 0,
          revision: (current?.revision ?? -1) + 1,
          enabled: current?.enabled ?? true,
        ).copyWith(
          position: current?.position,
          hiddenCatalogs: current?.hiddenCatalogs,
        );
    await (await _box).put(item.id, item.toJson());
    _installations[item.id] = item;
    _revision++;
    notifyListeners();
  }

  Future<StremioInstallation> install(WebUrl rawUrl) =>
      _write(() => _install(rawUrl));

  Future<StremioInstallation> _install(WebUrl rawUrl) async {
    _requireOwnList();
    await init();
    final base = normalizeStremioAddonUrl(rawUrl, allowHttp: allowHttp);
    final digest = stremioAddonUrlDigest(base);
    // Scheme-variant aware (ronde 47): the same addon already stored
    // under its http:// spelling is claimed/rejected here instead of
    // installing a second copy. The stored spelling is kept.
    final digests = stremioAddonUrlDigests(base);
    final existing = _installations.values
        .where((i) => digests.contains(i.urlDigest))
        .firstOrNull;
    if (existing != null) {
      // Already on the device. If the active profile doesn't have it yet this
      // is just turning it on for them; otherwise it's a real duplicate.
      if (profiles != null && !_visible(existing)) {
        await profiles!.addOwner(
          ProfileSources.nsStremio,
          existing.id,
          alreadyOnDevice: true,
        );
        return existing;
      }
      throw const StremioInstallException(StremioInstallErrorKind.alreadyInstalled);
    }
    final manifest = await _client.manifest(base);
    final id = 'stremio_${_clock.now().microsecondsSinceEpoch}_${_sequence++}';
    final installation = _fromManifest(
      id: EntityId(id),
      manifest: manifest,
      digest: digest,
      createdAt: _clock.now().millisecondsSinceEpoch,
      revision: 0,
      enabled: true,
    );

    await _writeSecret(EntityId(id), base);
    try {
      final box = await _box;
      await box.put(id, installation.toJson());
    } catch (_) {
      await _deleteSecret(EntityId(id));
      rethrow;
    }
    _installations[id] = installation;
    await profiles?.addOwner(
      ProfileSources.nsStremio,
      id,
      alreadyOnDevice: false,
    );
    _cache.clear();
    _store('m|$id|0', manifest, manifestTtl);
    _revision++;
    notifyListeners();
    return installation;
  }

  /// Replaces the configured URL of an existing installation while keeping its
  /// stable local id.
  Future<StremioInstallation> configure(EntityId id, WebUrl rawUrl) =>
      _write(() => _configure(id, rawUrl));

  Future<StremioInstallation> _configure(EntityId id, WebUrl rawUrl) async {
    _requireOwnList();
    await init();
    final current = _require(id);
    id = current.id;
    final base = normalizeStremioAddonUrl(rawUrl, allowHttp: allowHttp);
    final digest = stremioAddonUrlDigest(base);
    final digests = stremioAddonUrlDigests(base);
    if (_installations.values.any(
      (i) => i.id != id && digests.contains(i.urlDigest),
    )) {
      throw const StremioInstallException(StremioInstallErrorKind.alreadyInstalled);
    }
    final manifest = await _client.manifest(base);
    final oldSecret = await _readSecret(id);
    await _writeSecret(id, base);
    final updated = _fromManifest(
      id: id,
      manifest: manifest,
      digest: digest,
      createdAt: current.createdAt,
      revision: current.revision + 1,
      enabled: current.enabled,
    );
    try {
      final box = await _box;
      await box.put(
        id,
        updated
            .copyWith(
              position: current.position,
              hiddenCatalogs: current.hiddenCatalogs,
            )
            .toJson(),
      );
    } catch (_) {
      if (oldSecret != null) {
        await _writeSecretValue(id, oldSecret);
      } else {
        await _deleteSecret(id);
      }
      rethrow;
    }
    final orderedUpdate = updated.copyWith(
      position: current.position,
      hiddenCatalogs: current.hiddenCatalogs,
    );
    _installations[id] = orderedUpdate;
    _invalidate(id);
    _store('m|$id|${updated.revision}', manifest, manifestTtl);
    _revision++;
    notifyListeners();
    return orderedUpdate;
  }

  Future<void> move(EntityId id, int direction) =>
      _write(() => _move(id, direction));

  Future<void> _move(EntityId id, int direction) async {
    _requireOwnList();
    await init();
    id = EntityId(_aliases[id] ?? id);
    final ordered = installations.toList();
    final index = ordered.indexWhere((item) => item.id == id);
    final target = index + direction;
    if (index < 0 || target < 0 || target >= ordered.length) return;
    final item = ordered.removeAt(index);
    ordered.insert(target, item);
    final updates = <String, Map<String, dynamic>>{};
    final changed = <StremioInstallation>[];
    for (var i = 0; i < ordered.length; i++) {
      final entry = ordered[i].copyWith(position: i);
      updates[entry.id] = entry.toJson();
      changed.add(entry);
    }
    await (await _box).putAll(updates);
    for (final entry in changed) {
      _installations[entry.id] = entry;
    }
    _revision++;
    notifyListeners();
  }

  Future<void> setCatalogVisible(
    EntityId id,
    String type,
    CatalogId catalogId,
    bool visible,
  ) => _write(() => _setCatalogVisible(id, type, catalogId, visible));

  Future<void> _setCatalogVisible(
    EntityId id,
    String type,
    CatalogId catalogId,
    bool visible,
  ) async {
    _requireOwnList();
    await init();
    final current = _require(id);
    id = current.id;
    if (!current.catalogs.any((c) => c.type == type && c.id == catalogId)) {
      throw const StremioInstallException(StremioInstallErrorKind.catalogueUnavailable);
    }
    if (current.isCatalogVisible(type, catalogId) == visible) return;
    final hidden = current.hiddenCatalogs.toSet();
    final key = jsonEncode([type, catalogId]);
    if (visible) {
      hidden.remove(key);
    } else {
      hidden.add(key);
    }
    final updated = current.copyWith(hiddenCatalogs: hidden.toList());
    await (await _box).put(id, updated.toJson());
    _installations[id] = updated;
    _revision++;
    notifyListeners();
  }

  Future<void> setEnabled(EntityId id, bool enabled) =>
      _write(() => _setEnabled(id, enabled));

  Future<void> _setEnabled(EntityId id, bool enabled) async {
    _requireOwnList();
    await init();
    final current = _require(id);
    id = current.id;
    final p = profiles;
    if (p != null && id != defaultMetadataId) {
      // The profile's own switch; the addon stays on while anyone has it on.
      await p.setOff(ProfileSources.nsStremio, id, !enabled);
      enabled = p.anyOn(ProfileSources.nsStremio, id);
    }
    if (current.enabled == enabled) {
      _revision++;
      notifyListeners();
      return;
    }
    final updated = current.copyWith(
      enabled: enabled,
      revision: current.revision + 1,
    );
    final box = await _box;
    await box.put(
      id,
      updated
          .copyWith(
            position: current.position,
            hiddenCatalogs: current.hiddenCatalogs,
          )
          .toJson(),
    );
    _installations[id] = updated;
    _invalidate(id);
    _revision++;
    notifyListeners();
  }

  /// Starts a cancellable, ordered link collection for one Stremio episode.
  /// The sheet owns the session and disposes it when it closes.
  StremioLinkSession openLinks(
    StremioRef ref, {
    List<StremioStream> inlineStreams = const [],
    int activeLimit = 4,
  }) => StremioLinkSession.start(
    this,
    ref,
    inlineStreams: inlineStreams,
    activeLimit: activeLimit,
  );

  Future<void> remove(EntityId id) => _write(() => _remove(id));

  Future<void> _remove(EntityId id) async {
    _requireOwnList();
    await init();
    final installation = _require(id);
    id = installation.id;
    final p = profiles;
    if (p != null &&
        id != defaultMetadataId &&
        !await p.removeOwner(ProfileSources.nsStremio, id)) {
      // Another profile still has it: only this profile's copy goes.
      _revision++;
      notifyListeners();
      return;
    }
    final box = await _box;
    if (id == defaultMetadataId ||
        installation.manifestId == 'com.linvo.cinemeta') {
      await box.put(_defaultMetadataRemovedKey, {'removed': true});
    }
    await box.delete(id);
    await _deleteSecret(id);
    _installations.remove(id);
    _aliases.removeWhere((alias, target) => alias == id || target == id);
    await box.put(_aliasesKey, Map<String, String>.from(_aliases));
    _manifestStatus.remove(id);
    _manifestIdChanged.remove(id);
    _invalidate(id);
    _revision++;
    notifyListeners();
  }

  Future<Uri?> baseUri(EntityId id) async {
    id = EntityId(_aliases[id] ?? id);
    final secret = await _readSecret(id);
    if (secret == null && id == defaultMetadataId) {
      return Uri.parse(defaultMetadataUrl);
    }
    if (secret == null) return null;
    return Uri.tryParse(secret);
  }

  Future<StremioManifest> manifest(EntityId id) async {
    final installation = await _installed(id);
    id = installation.id;
    final key = 'm|$id|${installation.revision}';
    final cached = _cacheEntry(key);
    if (cached != null) return cached.value as StremioManifest;
    return _coalesce(key, () async {
      if (_indexCache != null) {
        final refreshed = await _refreshManifest(id, force: false);
        if (refreshed != null) return refreshed;
        // Ronde 55 fix: NO bridge fallthrough. The cache path
        // already applied the whole discipline — TTL, negative
        // cache, host 429 cooldown, stale-on-error — and held a
        // changed manifest id. Fetching again through the
        // bridge bypassed all of it and handed the caller a
        // manifest of a DIFFERENT identity than the installed
        // snapshot. The honest answer is an error; the stored
        // snapshot stays the installed contract until the user
        // reconfigures or removes the addon explicitly.
        throw StremioInstallException(
          _manifestIdChanged.contains(id)
              ? StremioInstallErrorKind.manifestIdentityChanged
              : StremioInstallErrorKind.manifestRefreshFailed,
        );
      }
      final manifest = await _client.manifest(await _base(id));
      // Same identity discipline without the cache: a changed
      // manifest id is held, never returned as this install.
      if (manifest.id != installation.manifestId) {
        _manifestIdChanged.add(id);
        throw const StremioInstallException(
          StremioInstallErrorKind.manifestIdentityChanged,
        );
      }
      _manifestIdChanged.remove(id);
      _store(key, manifest, manifestTtl);
      return manifest;
    });
  }

  /// Ronde 55 background refresh of one installed addon's
  /// manifest. Returns true when the snapshot changed. Never
  /// installs anything, never re-binds a changed manifest id,
  /// and a stale/failed refresh leaves the snapshot untouched.
  Future<bool> refreshInstallation(
    EntityId id, {
    bool force = false,
  }) async {
    final installation = await _installed(id);
    if (_indexCache == null) return false;
    final before = _installations[installation.id];
    final manifest = await _refreshManifest(installation.id, force: force);
    if (manifest == null) return false;
    final after = _installations[installation.id];
    return before?.revision != after?.revision;
  }

  /// Fetches/parses the raw manifest through the index cache
  /// and writes the snapshot back when the id still matches.
  /// Null when nothing proven could be applied.
  Future<StremioManifest?> _refreshManifest(
    EntityId id, {
    required bool force,
  }) async {
    final cache = _indexCache;
    if (cache == null) return null;
    final installation = _require(id);
    final base = await _base(id);
    final manifestUrl = _manifestUrl(base);
    ({StremioManifest manifest, bool adult, bool configurationRequired})?
    parsed;
    final IndexCacheResult result;
    try {
      result = await cache.getOrFetch(
        ecosystem: 'stremio',
        url: manifestUrl,
        ttl: IndexCacheTtl.stremioManifest,
        force: force,
        fetcher: _indexFetcher,
        maxBodyBytes: 5 * 1024 * 1024,
        validate: (bytes) {
          parsed = _parseRawManifest(bytes, base);
          return true;
        },
      );
    } catch (_) {
      _manifestStatus[id] = IndexCacheFreshness.stale;
      return null;
    }
    _manifestStatus[id] = result.freshness;
    cache.recordRepoStatus('stremio', id, result.freshness);
    final proven = parsed ?? _parseRawManifest(result.bytes, base);
    if (proven.manifest.id != installation.manifestId) {
      _manifestIdChanged.add(id);
      return null;
    }
    _manifestIdChanged.remove(id);
    await _write(() async {
      final current = _installations[id];
      if (current == null) return;
      final candidate = _fromManifest(
        id: id,
        manifest: proven.manifest,
        digest: current.urlDigest,
        createdAt: current.createdAt,
        revision: current.revision,
        enabled: current.enabled,
        adult: proven.adult,
        configurationRequired: proven.configurationRequired,
      ).copyWith(
        position: current.position,
        hiddenCatalogs: current.hiddenCatalogs,
      );
      if (_sameSnapshot(current, candidate)) return;
      final updated = candidate.copyWith(revision: current.revision + 1);
      await (await _box).put(id, updated.toJson());
      _installations[id] = updated;
      _invalidate(id);
      _revision++;
      notifyListeners();
    });
    final current = _installations[id] ?? installation;
    _store('m|$id|${current.revision}', proven.manifest, manifestTtl);
    return proven.manifest;
  }

  static bool _sameSnapshot(
    StremioInstallation a,
    StremioInstallation b,
  ) =>
      a.name == b.name &&
      a.version == b.version &&
      a.manifestId == b.manifestId &&
      a.description == b.description &&
      a.logo == b.logo &&
      a.configurationUrl == b.configurationUrl &&
      a.configurable == b.configurable &&
      a.adult == b.adult &&
      a.configurationRequired == b.configurationRequired &&
      jsonEncode(a.toJson()) == jsonEncode(b.toJson());

  static Uri _manifestUrl(Uri base) {
    final segments = [
      ...base.pathSegments.where((s) => s.isNotEmpty),
      'manifest.json',
    ];
    return base.replace(pathSegments: segments);
  }

  /// Raw manifest parse mirroring the bridge client's shape,
  /// plus the two behavior hints it drops. Throws
  /// [FormatException] for a body that must not replace the
  /// stored manifest.
  static ({
    StremioManifest manifest,
    bool adult,
    bool configurationRequired,
  })
  _parseRawManifest(List<int> bytes, Uri base) {
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('manifest is not a JSON object');
    }
    String? str(Object? v) =>
        v is String && v.trim().isNotEmpty ? v.trim() : null;
    List<String> strings(Object? v) => [
      if (v is List)
        for (final e in v)
          if (e is String && e.isNotEmpty) e,
    ];
    final id = str(decoded['id']);
    if (id == null) {
      throw const FormatException('manifest has no id');
    }
    final resources = <StremioResourceDescriptor>[];
    final rawResources = decoded['resources'];
    if (rawResources is List) {
      for (final r in rawResources) {
        if (r is String) {
          resources.add(StremioResourceDescriptor(name: r));
        } else if (r is Map) {
          final name = str(r['name']);
          if (name == null) continue;
          resources.add(
            StremioResourceDescriptor(
              name: name,
              types: strings(r['types']),
              idPrefixes: strings(r['idPrefixes']),
            ),
          );
        }
      }
    }
    final catalogs = <StremioCatalog>[];
    final rawCatalogs = decoded['catalogs'];
    if (rawCatalogs is List) {
      for (final c in rawCatalogs) {
        if (c is! Map) continue;
        final type = str(c['type']);
        final catalogId = str(c['id']);
        if (type == null || catalogId == null) continue;
        final extras = <String, StremioExtra>{};
        final rawExtras = c['extra'];
        if (rawExtras is List) {
          for (final e in rawExtras) {
            if (e is! Map) continue;
            final name = str(e['name']);
            if (name == null) continue;
            extras[name] = StremioExtra(
              name: name,
              isRequired: e['isRequired'] == true,
              options: strings(e['options']),
            );
          }
        }
        for (final name in strings(c['extraSupported'])) {
          extras.putIfAbsent(name, () => StremioExtra(name: name));
        }
        for (final name in strings(c['extraRequired'])) {
          extras[name] = StremioExtra(
            name: name,
            isRequired: true,
            options: extras[name]?.options ?? const [],
          );
        }
        catalogs.add(
          StremioCatalog(
            type: type,
            id: catalogId,
            name: str(c['name']) ?? catalogId,
            extras: extras.values.toList(growable: false),
          ),
        );
      }
    }
    final hints = decoded['behaviorHints'];
    final hintMap = hints is Map ? hints : const {};
    final configuration = str(hintMap['configurationURL']);
    return (
      manifest: StremioManifest(
        id: id,
        name: str(decoded['name']) ?? id,
        version: str(decoded['version']) ?? '0.0.0',
        description: str(decoded['description']),
        logo: str(decoded['logo']) == null
            ? null
            : base.resolve(str(decoded['logo'])!).toString(),
        resources: resources,
        types: strings(decoded['types']),
        idPrefixes: strings(decoded['idPrefixes']),
        catalogs: catalogs,
        configurationUrl: configuration == null
            ? null
            : base.resolve(configuration),
        configurable: hintMap['configurable'] == true,
      ),
      adult: hintMap['adult'] == true,
      configurationRequired: hintMap['configurationRequired'] == true,
    );
  }

  Future<StremioCatalogPage> catalog(
    EntityId id, {
    required String type,
    required CatalogId catalogId,
    String? search,
    int? skip,
    String? genre,
    bool forceRefresh = false,
  }) async {
    final installation = await _installed(id);
    final key =
        'c|$id|${installation.revision}|$type|$catalogId|'
        '${search ?? ''}|${skip ?? ''}|${genre ?? ''}';
    final cached = _cacheEntry(key);
    if (!forceRefresh && cached != null) {
      return cached.value as StremioCatalogPage;
    }
    return _coalesce(key, () async {
      final page = await _client.catalog(
        await _base(id),
        type: type,
        catalogId: catalogId,
        search: search,
        skip: skip,
        genre: genre,
      );
      _store(key, page, const Duration(minutes: 5));
      return page;
    });
  }

  Future<StremioMeta?> meta(
    EntityId id, {
    required String type,
    required ItemId itemId,
  }) async {
    final installation = await _installed(id);
    final key = 't|$id|${installation.revision}|$type|$itemId';
    final cached = _cacheEntry(key);
    if (cached != null) return cached.value as StremioMeta?;
    return _coalesce(key, () async {
      final meta = await _client.meta(await _base(id), type: type, id: itemId);
      _store(key, meta, metaTtl);
      return meta;
    });
  }

  Future<List<StremioStream>> streams(
    EntityId id, {
    required String type,
    required ItemId itemId,
  }) async {
    final installation = await _installed(id);
    final key = 's|$id|${installation.revision}|$type|$itemId';
    final cached = _cacheEntry(key);
    if (cached != null) return cached.value as List<StremioStream>;
    return _coalesce(key, () async {
      final streams = await _client.streams(
        await _base(id),
        type: type,
        id: itemId,
      );
      _store(key, streams, streamsTtl);
      return streams;
    });
  }

  void rememberSubtitleStream(
    StremioRef ref,
    WebUrl url,
    StremioStream stream,
  ) {
    final key = 'subtitle-stream|${ref.encode()}';
    final tracks = _cacheEntry(key)?.value as Map<String, StremioStream>? ?? {};
    tracks[url] = stream;
    _store(key, tracks, const Duration(hours: 2));
  }

  StremioStream subtitleStream(StremioRef ref, WebUrl url) {
    final tracks =
        _cacheEntry('subtitle-stream|${ref.encode()}')?.value
            as Map<String, StremioStream>?;
    return tracks?[url] ??
        StremioStream(kind: StremioStreamKind.direct, url: url);
  }

  Future<List<StremioSubtitle>> subtitles(
    EntityId id, {
    required String type,
    required ItemId itemId,
    String? filename,
    String? videoHash,
    int? videoSize,
  }) async {
    await _installed(id);
    final key =
        'u|$id|$type|$itemId|${filename ?? ''}|'
        '${videoHash ?? ''}|${videoSize ?? ''}';
    return _coalesce(
      key,
      () async => _client.subtitles(
        await _base(id),
        type: type,
        id: itemId,
        filename: filename,
        videoHash: videoHash,
        videoSize: videoSize,
      ),
    );
  }

  @visibleForTesting
  int get cacheSize => _cache.length;

  // ---------------------------------------------------------------------

  Future<Box<Map>> get _box async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely<Map>(boxName);
    }
    return Hive.box<Map>(boxName);
  }

  StremioInstallation _require(EntityId id) {
    final installation = byId(id);
    if (installation == null) {
      throw const StremioInstallException(StremioInstallErrorKind.addonNotInstalled);
    }
    return installation;
  }

  Future<StremioInstallation> _installed(EntityId id) async {
    await init();
    return _require(id);
  }

  Future<Uri> _base(EntityId id) async {
    final uri = await baseUri(id);
    if (uri == null) {
      throw const StremioInstallException(StremioInstallErrorKind.addonUrlUnavailable);
    }
    return uri;
  }

  StremioInstallation _fromManifest({
    required EntityId id,
    required StremioManifest manifest,
    required String digest,
    required int createdAt,
    required int revision,
    required bool enabled,
    bool adult = false,
    bool configurationRequired = false,
  }) {
    return StremioInstallation(
      id: id,
      name: manifest.name,
      version: manifest.version,
      manifestId: ManifestId(manifest.id),
      types: manifest.types,
      idPrefixes: manifest.idPrefixes,
      resources: manifest.resources,
      catalogs: manifest.catalogs,
      enabled: enabled,
      revision: revision,
      createdAt: createdAt,
      urlDigest: digest,
      description: manifest.description,
      logo: ImageUrl.fromNullable(manifest.logo),
      configurationUrl: ApiUrl.fromNullable(manifest.configurationUrl?.toString()),
      configurable: manifest.configurable,
      adult: adult,
      configurationRequired: configurationRequired,
    );
  }

  String _secretKey(EntityId id) => '$_secretPrefix$id';

  Future<String?> _readSecret(EntityId id) async {
    try {
      return await _secrets.read(_secretKey(id));
    } catch (_) {
      throw const StremioInstallException(
        StremioInstallErrorKind.secureStorageUnavailable,
      );
    }
  }

  Future<void> _writeSecret(EntityId id, Uri uri) =>
      _writeSecretValue(id, uri.toString());

  Future<void> _writeSecretValue(EntityId id, String value) async {
    try {
      await _secrets.write(_secretKey(id), value);
    } catch (_) {
      throw const StremioInstallException(
        StremioInstallErrorKind.secureStorageUnavailable,
      );
    }
  }

  Future<void> _deleteSecret(EntityId id) async {
    try {
      await _secrets.delete(_secretKey(id));
    } catch (_) {
      // A stale secret for a removed local id is inert.
    }
  }

  /// The fresh cached value for [key] wrapped so a cached null (a
  /// meta lookup that found nothing) stays distinguishable from a
  /// miss, or null when absent/expired.
  ({Object? value})? _cacheEntry(String key) {
    final result = _cache.lookup(key);
    return result.hit ? (value: result.value) : null;
  }

  void _store(String key, Object? value, Duration ttl) =>
      _cache.put(key, value, ttl: ttl);

  Future<T> _coalesce<T>(String key, Future<T> Function() body) {
    // Heterogeneous values share one map, so a joiner casts the shared
    // result back to its own T (and throws if the key was reused with a
    // different type), exactly as the hand-copied map did. The owner
    // gets its own future back from run().
    final existing = _inflight.peek(key);
    if (existing != null) return existing.then((value) => value as T);
    return _inflight.run(key, body) as Future<T>;
  }

  void _invalidate(EntityId id) {
    _cache.removeWhere((key, _) {
      final parts = key.split('|');
      return parts.length > 1 && parts[1] == id;
    });
  }
}
