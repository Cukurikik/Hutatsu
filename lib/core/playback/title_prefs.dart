import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../models/video_source.dart';
import '../privacy/incognito_mode.dart';
import '../profiles/profile_scope.dart';
import 'subtitle_language.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/hive/hive_key.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Remembers per-title user choices (currently the sub/dub category), keyed by
/// `"<sourceId>::<showUrl>"`. Netflix-style "remember my choice for this title".
///
/// Rows are scoped per profile ([profileScopedKey]): the legacy unprefixed
/// rows written before scoping existed belong to the default profile only, so a
/// remembered category/quality/subtitle/favorite (or a Stremio link hash)
/// never leaks into another profile on the same device. The guest bucket
/// gets its own scope like every other per-profile store.
class TitlePrefsStore {
  TitlePrefsStore({
    ProfileId Function()? currentProfileId,
    bool Function()? trackMemoryAllowed,
  }) : _currentProfileId = currentProfileId,
       _trackMemoryAllowed = trackMemoryAllowed;

  final ProfileId Function()? _currentProfileId;

  /// UX15 fail-closed gate for the per-series audio/subtitle memory:
  /// false while the identity is not loaded yet or the active profile
  /// is a Kids profile, and then the memory is neither read nor
  /// written. Production wiring (injector) always supplies this;
  /// the default only keeps bare unit-test stores working.
  final bool Function()? _trackMemoryAllowed;

  ProfileId get _profileId =>
      _currentProfileId?.call() ?? kDefaultProfileId;

  bool get _trackMemoryOpen => _trackMemoryAllowed?.call() ?? true;

  static const String boxName = 'title_prefs';
  static Future<void> init() async {
    // Box asing yang sudah terbuka tidak di-quarantine/delete:
    // adapter fail-closed, box asing utuh.
    if (Hive.isBoxOpen(boxName)) return;
    await openBoxSafely<Map>(boxName);
  }

  /// Null when the box is closed or was opened under a foreign type
  /// (corrupt/foreign writer, backup transfer): every read then fails
  /// closed and every write is inert instead of throwing HiveError
  /// into player/detail callers.
  WhitelistedBox? get _boxOrNull {
    return WhitelistedBox.openOrNull(boxName, mapFirst: true);
  }

  /// The stored row with only its string keys kept: a junk row with
  /// non-string keys (foreign writer) must not crash Map.from, and
  /// its readable fields survive.
  Map<String, dynamic>? _fields(String key) {
    final row = _boxOrNull?.get(key);
    if (row is! Map) return null;
    return <String, dynamic>{
      for (final e in row.entries)
        if (e.key is String) e.key as String: e.value,
    };
  }
  String _key(SourceId sourceId, ShowUrl showUrl) =>
      profileScopedKey(_profileId, hiveKey('$sourceId::$showUrl'));

  /// Deletes every remembered row owned by [profileId] and nothing else:
  /// a non-default profile loses only its `p:<id>::` rows, while purging
  /// the default profile removes the legacy unprefixed rows but leaves
  /// other profiles' scoped rows untouched. Returns the row count.
  /// Profile deletion sweeps the same prefix in ViewerProfileStore; this
  /// is the store-level purge for callers that hold the store.
  Future<int> purgeProfile(ProfileId profileId) async {
    final box = _boxOrNull;
    if (box == null) return 0;
    final doomed = box.keys
        .where((key) => profileOwnsKey(key, profileId))
        .toList();
    for (final key in doomed) {
      await box.delete(key);
    }
    return doomed.length;
  }

  /// UX15 row for the per-series audio/subtitle memory. Keyed by a
  /// hash of source+show (never the raw title/URL, so no token a
  /// provider stuffed into the URL can land in a Hive key) and
  /// scoped to the active profile, so one profile's pick never
  /// leaks into another's playback.
  String _trackKey(SourceId sourceId, ShowUrl showUrl) => profileScopedKey(
    _profileId,
    'tm:${sha256.convert(utf8.encode('$sourceId::$showUrl'))}',
  );

  /// Reads one track-memory field, or null when the gate is closed
  /// (Kids / identity not loaded: zero reads) or nothing is stored.
  /// The default profile falls back to the legacy shared row so
  /// picks remembered before UX15 keep working; other profiles
  /// never see that legacy row.
  Object? _trackField(SourceId sourceId, ShowUrl showUrl, String field) {
    if (!_trackMemoryOpen) return null;
    final row = _fields(_trackKey(sourceId, showUrl));
    if (row != null && row.containsKey(field)) return row[field];
    if (_profileId == kDefaultProfileId) {
      final legacy = _fields(_key(sourceId, showUrl));
      if (legacy != null && legacy.containsKey(field)) return legacy[field];
    }
    return null;
  }

  /// Writes one track-memory field. Incognito is session-only
  /// (zero persist) and a closed gate (Kids / identity not loaded)
  /// writes nothing either.
  Future<void> _setTrackField(
    SourceId sourceId,
    ShowUrl showUrl,
    String field,
    String value,
  ) async {
    if (IncognitoMode.on || !_trackMemoryOpen) return;
    final box = _boxOrNull;
    if (box == null) return;
    final k = _trackKey(sourceId, showUrl);
    final m = _fields(k) ?? <String, dynamic>{};
    m[field] = value;
    await box.put(k, m);
  }

  String? category(SourceId sourceId, ShowUrl showUrl) {
    final c = _fields(_key(sourceId, showUrl))?['category'];
    return (c == 'sub' || c == 'dub') ? c as String : null;
  }

  Future<void> setCategory(
    SourceId sourceId,
    ShowUrl showUrl,
    String category,
  ) async {
    final box = _boxOrNull;
    if (box == null) return;
    final k = _key(sourceId, showUrl);
    final m = _fields(k) ?? <String, dynamic>{};
    m['category'] = category;
    await box.put(k, m);
  }

  /// The label of the source the user last picked for this title (e.g. a
  /// language/server name). Used to re-select the same source on reopen for
  /// providers that expose languages as separate sources (e.g. 4khdhub).
  String? sourceLabel(SourceId sourceId, ShowUrl showUrl) {
    final v = _fields(_key(sourceId, showUrl))?['sourceLabel'];
    return (v is String && v.isNotEmpty) ? v : null;
  }

  Future<void> setSourceLabel(
    SourceId sourceId,
    ShowUrl showUrl,
    String label,
  ) async {
    final box = _boxOrNull;
    if (box == null) return;
    final k = _key(sourceId, showUrl);
    final m = _fields(k) ?? <String, dynamic>{};
    m['sourceLabel'] = label;
    await box.put(k, m);
  }

  VideoSource? preferredStremioLink(
    EpisodeUrl episodeUrl,
    List<VideoSource> sources, {
    ShowUrl? showUrl,
  }) {
    final saved = _fields(_key(SourceId('stremio'), ShowUrl(episodeUrl)));
    if (saved != null) {
      for (final source in sources) {
        if (sha256.convert(utf8.encode(source.url)).toString() ==
            saved['linkHash']) {
          return source;
        }
      }
      final label = saved['linkLabel'];
      if (label is String && label.isNotEmpty) {
        for (final source in sources) {
          if (source.label == label) return source;
        }
      }
    }
    final group = showUrl == null ? null : stremioBingeGroup(showUrl);
    if (group != null) {
      for (final source in sources) {
        if (source.bingeGroup == group) return source;
      }
    }
    return null;
  }

  /// True when a link was played before for this episode, or a release group
  /// for the show — enough for the player to re-pick it without asking.
  bool hasStremioPreference(EpisodeUrl episodeUrl, ShowUrl showUrl) =>
      _fields(_key(SourceId('stremio'), ShowUrl(episodeUrl)))?['linkHash'] != null ||
      stremioBingeGroup(showUrl) != null;

  Future<void> rememberStremioLink(
    EpisodeUrl episodeUrl,
    VideoSource source,
  ) async {
    final box = _boxOrNull;
    if (box == null) return;
    final key = _key(SourceId('stremio'), ShowUrl(episodeUrl));
    await box.put(key, {
      ...?_fields(key),
      'linkHash': sha256.convert(utf8.encode(source.url)).toString(),
      'linkLabel': source.label,
    });
  }

  /// The Stremio `behaviorHints.bingeGroup` of the link last played for this
  /// title. Same group = same release family, used to pick the matching
  /// stream on the next episode. Null when the played
  /// link carried no group or nothing was remembered yet.
  String? stremioBingeGroup(ShowUrl showUrl) {
    final v = _fields(_key(SourceId('stremio'), showUrl))?['bingeGroup'];
    return (v is String && v.isNotEmpty) ? v : null;
  }

  Future<void> rememberStremioBingeGroup(
    ShowUrl showUrl,
    String? bingeGroup,
  ) async {
    if (bingeGroup == null || bingeGroup.isEmpty) return;
    final box = _boxOrNull;
    if (box == null) return;
    final key = _key(SourceId('stremio'), showUrl);
    await box.put(key, {...?_fields(key), 'bingeGroup': bingeGroup});
  }

  /// The subtitle pick remembered for this title: a language code or 'off'.
  /// Beats the global preference when set — the show's own choice wins.
  /// Both Stremio and non-Stremio remember here, keyed by source+show.
  String? subtitleChoice(SourceId sourceId, ShowUrl showUrl) {
    final v = _trackField(sourceId, showUrl, 'subtitleChoice');
    if (v is! String || v.isEmpty) return null;
    return v == 'off' ? v : languageOfSource(v)?.iso1;
  }

  Future<void> setSubtitleChoice(
    SourceId sourceId,
    ShowUrl showUrl,
    String choice,
  ) async {
    final normalized = choice == 'off' || choice.isEmpty
        ? choice
        : languageOfSource(choice)?.iso1;
    if (normalized == null) return;
    await _setTrackField(sourceId, showUrl, 'subtitleChoice', normalized);
  }

  /// Remembered embedded audio-track choice for this title (language/label),
  /// e.g. 'hin'. Re-applied on reopen for multi-audio files (e.g. 4khdhub).
  String? audioTrack(SourceId sourceId, ShowUrl showUrl) {
    final v = _trackField(sourceId, showUrl, 'audioTrack');
    return (v is String && v.isNotEmpty) ? v : null;
  }

  Future<void> setAudioTrack(
    SourceId sourceId,
    ShowUrl showUrl,
    String pref,
  ) async {
    // A pref is `language|label`; a URI-shaped value would be a raw
    // stream URL (possibly token-bearing) and is never stored.
    final clean = pref.trim();
    if (clean.isEmpty || clean.contains('://') || clean.length > 200) return;
    await _setTrackField(sourceId, showUrl, 'audioTrack', clean);
  }

  /// Remembered quality choice for this title (e.g. '1080p', '4K', 'highest',
  /// 'auto'). Applied on reopen, taking precedence over the global default.
  String? quality(SourceId sourceId, ShowUrl showUrl) {
    final v = _fields(_key(sourceId, showUrl))?['quality'];
    return (v is String && v.isNotEmpty) ? v : null;
  }

  Future<void> setQuality(SourceId sourceId, ShowUrl showUrl, String pref) async {
    final box = _boxOrNull;
    if (box == null) return;
    final k = _key(sourceId, showUrl);
    final m = _fields(k) ?? <String, dynamic>{};
    m['quality'] = pref;
    await box.put(k, m);
  }

  /// Remembered playback-speed multiplier for this title (e.g. 1.25, 1.5).
  /// Applied on reopen, taking precedence over the global default.
  double? speed(SourceId sourceId, ShowUrl showUrl) {
    final v = _fields(_key(sourceId, showUrl))?['speed'];
    // A junk rate (NaN/Infinity/negative/huge) must never reach
    // player.setRate; the sane slider range tops out well under 4x.
    return (v is num && v.isFinite && v > 0 && v <= 4) ? v.toDouble() : null;
  }

  Future<void> setSpeed(SourceId sourceId, ShowUrl showUrl, double rate) async {
    if (!rate.isFinite || rate <= 0 || rate > 4) return;
    final box = _boxOrNull;
    if (box == null) return;
    final k = _key(sourceId, showUrl);
    final m = _fields(k) ?? <String, dynamic>{};
    m['speed'] = rate;
    await box.put(k, m);
  }

  /// Whether this title is marked as a favorite. Keyed identically to the
  /// sub/dub choice so a title's UI prefs all travel together.
  bool isFavorite(SourceId sourceId, ShowUrl showUrl) {
    return _fields(_key(sourceId, showUrl))?['favorite'] == true;
  }

  /// Flip the favorite flag and return the new value.
  Future<bool> toggleFavorite(SourceId sourceId, ShowUrl showUrl) async {
    final box = _boxOrNull;
    if (box == null) return false;
    final k = _key(sourceId, showUrl);
    final m = _fields(k) ?? <String, dynamic>{};
    final next = !(m['favorite'] == true);
    m['favorite'] = next;
    await box.put(k, m);
    return next;
  }
}

