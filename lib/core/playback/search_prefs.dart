import 'package:flutter/foundation.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hive/hive.dart';

/// How cross-source search results are laid out.
///
/// - [vertical]: each source's results in a grid under its header.
/// - [horizontal]: each source's results in a CloudStream-style scrolling row.
enum SearchLayout {
  vertical('Vertical (grid)'),
  horizontal('Horizontal (rows)');

  const SearchLayout(this.label);
  final String label;
}

/// Persisted search preferences that outlive a single screen open: the results
/// LAYOUT (grid vs rows) plus the last-used FILTERS (content type, audio,
/// genre) and SORT. Source toggles stay in [SearchSourcePrefs]; this store
/// covers everything else the search screen needs to remember.
///
/// Backed by a tiny Hive box (same pattern as [SearchSourcePrefs]). A
/// [ChangeNotifier] so the layout toggle in Settings rebuilds live.
///
/// AY13 per-profile scope: the remembered FILTER/SORT/GENRE/SCOPE
/// state is per profile ([profileScopedKey]; the default profile
/// keeps the legacy keys, so existing state survives untouched and
/// no migration runs). Before this it was global, so one profile's
/// genre/sort/scope leaked into every other profile and into
/// incognito. Identity fails closed: while incognito is on, the
/// identity is not loaded yet, or the profile id is blank/padded/
/// invalid, filter reads return defaults and writes go nowhere —
/// an incognito session neither sees nor leaves filter state. The
/// guest bucket keeps its own scoped keys, like search history.
/// LAYOUT and TV search style stay device-global on purpose: they
/// are display/input choices Settings exposes for the device, not
/// per-profile taste, and incognito must not flip the keyboard.
class SearchPrefs extends ChangeNotifier {
  SearchPrefs({
    ProfileId Function()? currentProfileId,
    bool Function()? identityLoaded,
    bool Function()? incognito,
  }) : _currentProfileId = currentProfileId,
       _identityLoaded = identityLoaded,
       _incognito = incognito ?? (() => IncognitoMode.on);

  final ProfileId Function()? _currentProfileId;
  final bool Function()? _identityLoaded;
  final bool Function() _incognito;

  static const String boxName = 'search_view_prefs';
  static const String _layoutKey = 'layout';
  static const String _contentFilterKey = 'contentFilter';
  static const String _audioFilterKey = 'audioFilter';
  static const String _statusFilterKey = 'statusFilter';
  static const String _sortKey = 'sort';
  static const String _genreKey = 'genre';
  static const String _ratingFilterKey = 'ratingFilter';
  static const String _decadeKey = 'decade';
  static const String _currentSourceOnlyKey = 'currentSourceOnly';

  /// Opens the box. Call once during app bootstrap before constructing.
  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely(boxName);
    }
  }

  /// Box search_view_prefs terbuka sebagai dynamic/Object?/Object
  /// dari jalur lain tetap terbaca (whitelist saja); tipe
  /// asing/tertutup fail-closed tanpa menyentuh box asing.
  /// `Hive.box` polos throw pada tipe asing/tertutup.
  Object? Function(String key)? _getOrNull() {
    final box = WhitelistedBox.openOrNull(boxName);
    if (box == null) return null;
    return (key) => box.get(key);
  }

  Future<bool> _putOrFalse(String key, Object value) async {
    final box = WhitelistedBox.openOrNull(boxName);
    if (box == null) return false;
    await box.put(key, value);
    return true;
  }

  Future<bool> _deleteOrFalse(String key) async {
    final box = WhitelistedBox.openOrNull(boxName);
    if (box == null) return false;
    await box.delete(key);
    return true;
  }

  // Siklus85 RB2 lime: leg device-global (layout/TV style)
  // fail-closed saat box tertutup, sama seperti leg filter
  // _string/_put. Dulu akses _box polos crash HiveError di
  // Settings/search screen saat box belum terbuka/tertutup.
  // Baca: default persis (tv new, layout vertical). Tulis:
  // inert tanpa notify, tidak ada yang berubah.
  bool get _open => Hive.isBoxOpen(boxName);

  ProfileId get _profileId =>
      _currentProfileId?.call() ?? kDefaultProfileId;

  /// Sealed = filter state neither read nor written (incognito,
  /// identity not loaded, unusable profile id). Device display
  /// prefs (layout, TV style) are not sealed.
  bool get _sealed {
    if (_incognito()) return true;
    if (!(_identityLoaded?.call() ?? true)) return true;
    final id = _profileId;
    if (id.value.trim() != id.value) return true;
    return id != kGuestProfileId && !isValidProfileId(id.value);
  }

  String _key(String legacyKey) => profileScopedKey(_profileId, legacyKey);

  /// Corrupt box values read as absent, never as a cast crash in
  /// the search bloc's restored state.
  String? _string(String legacyKey) {
    if (_sealed || !Hive.isBoxOpen(boxName)) return null;
    final raw = _getOrNull()?.call(_key(legacyKey));
    return raw is String && raw.isNotEmpty ? raw : null;
  }

  Future<bool> _put(String legacyKey, Object value) async {
    if (_sealed || !Hive.isBoxOpen(boxName)) return false;
    return _putOrFalse(_key(legacyKey), value);
  }

  /// Classic retains the original system keyboard; New uses the compact grid.
  /// New is the default; Classic only when the user picked it.
  String get tvSearchStyle {
    if (!_open) return 'new';
    final saved = _getOrNull()?.call('tvSearchStyle');
    if (saved == 'new' || saved == 'classic') return saved as String;
    if (saved != null) return 'new'; // junk -> default (siklus166)
    // Preserve an explicit opt-out from the earlier test build's toggle.
    return _getOrNull()?.call('youtubeTvKeyboard') == false ? 'classic' : 'new';
  }

  /// Persists the selected search experience and rebuilds listening screens.
  Future<void> setTvSearchStyle(String style) async {
    if (!_open) return;
    final value = style == 'new' ? 'new' : 'classic';
    if (await _putOrFalse('tvSearchStyle', value)) notifyListeners();
  }

  // ── Layout (the one Settings exposes) ─────────────────────────────────────
  /// Default is [SearchLayout.vertical] — the grid most users expect and the
  /// densest way to scan many results.
  SearchLayout get layout {
    if (!_open) return SearchLayout.vertical;
    final raw = _getOrNull()?.call(_layoutKey);
    return SearchLayout.values.firstWhere(
      (l) => l.name == raw,
      orElse: () => SearchLayout.vertical,
    );
  }

  Future<void> setLayout(SearchLayout layout) async {
    if (!_open || layout == this.layout) return;
    if (await _putOrFalse(_layoutKey, layout.name)) notifyListeners();
  }

  // ── Search scope (CloudStream-style "current source only") ────────────────
  /// When true, search queries ONLY the currently-active Home source instead of
  /// fanning out to every enabled source. Defaults to true — the product pick.
  bool get currentSourceOnly {
    if (_sealed || !Hive.isBoxOpen(boxName)) return true;
    final raw = _getOrNull()?.call(_key(_currentSourceOnlyKey));
    return raw is bool ? raw : true;
  }

  Future<void> setCurrentSourceOnly(bool value) async {
    if (value == currentSourceOnly) return;
    if (await _put(_currentSourceOnlyKey, value) && !_sealed) {
      notifyListeners();
    }
  }

  // ── Remembered filter/sort state (read once when a search runs) ───────────
  /// Stored by enum NAME so the index can shift without breaking persistence.
  String? get contentFilterName => _string(_contentFilterKey);
  Future<void> setContentFilterName(String name) =>
      _put(_contentFilterKey, name);

  /// Stored by enum name, same pattern as [contentFilterName].
  String? get audioFilterName => _string(_audioFilterKey);
  Future<void> setAudioFilterName(String name) => _put(_audioFilterKey, name);

  /// Stored by enum name, same pattern as [contentFilterName].
  String? get statusFilterName => _string(_statusFilterKey);
  Future<void> setStatusFilterName(String name) =>
      _put(_statusFilterKey, name);

  String? get sortName => _string(_sortKey);
  Future<void> setSortName(String name) => _put(_sortKey, name);

  /// A genre keyword (e.g. "Action") or null for "Any".
  String? get genre => _string(_genreKey);

  Future<void> setGenre(String? genre) => _put(_genreKey, genre ?? '');

  /// Stored by enum name, same pattern as [contentFilterName].
  // Box-open guard: older test doubles subclass SearchPrefs without
  // overriding this newer getter and never open the Hive box.
  String? get ratingFilterName => _string(_ratingFilterKey);
  Future<void> setRatingFilterName(String name) =>
      _put(_ratingFilterKey, name);

  /// A decade start year (e.g. 2020 means 2020–2029) or null for "Any".
  ///
  /// UNUSED by the app — the decade filter was removed (it keyed off a year
  /// parsed out of the title text, which real titles almost never carry, so
  /// it filtered close to nothing). Kept only so a value written by an older
  /// build stays inert rather than needing an explicit migration, and so
  /// existing test doubles that still override this don't need touching.
  int? get decade {
    if (_sealed || !Hive.isBoxOpen(boxName)) return null;
    final raw = _getOrNull()?.call(_key(_decadeKey));
    return raw is int ? raw : null;
  }

  Future<void> setDecade(int? decade) async {
    if (_sealed || !Hive.isBoxOpen(boxName)) return;
    if (decade == null) {
      await _deleteOrFalse(_key(_decadeKey));
    } else {
      await _putOrFalse(_key(_decadeKey), decade);
    }
  }
}
