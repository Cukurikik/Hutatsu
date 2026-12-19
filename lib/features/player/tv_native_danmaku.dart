// Danmaku overlay session untuk player TV native ExoPlayer
// (merge gelombang8 box1, diport ke struktur god-file split).
// Gate fail-closed yang sama dengan permukaan lain: sesi tidak
// pernah memuat provider sebelum episode benar-benar resolve,
// dan gate yang menutup di tengah playback mengosongkan overlay.
import 'dart:async';

import '../../core/di/injector.dart';
import '../../core/live_activity/local_live_activity.dart'
    show provenSafeTitle;
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/tv_track_helpers.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'danmaku_avplayer_overlay.dart' show NativeDanmakuSession;
import 'danmaku_native_payload.dart';
import 'danmaku_overlay.dart' show DanmakuGateContext;
import 'danmaku_provider.dart'
    show DanmakuProviderRegistry, DanmakuRequest;
import 'danmaku_quick_button.dart'
    show danmakuCanEnableNow, danmakuOptInOn, toggleDanmakuOptIn;
import 'tv_native_state.dart';

/// Danmaku state handed to the Android TV native ExoPlayer player
/// (launch payload and the `toggleDanmaku` reply). Same fail-closed
/// gate as every other surface: [canEnable] is the identity half
/// (loaded identity, non-Kids, incognito off) that decides whether
/// the Settings-menu toggle may turn the opt-in ON; turning OFF is
/// always allowed. [displayAllowed] additionally requires the opt-in
/// and the content half (proven-safe title or the 18+ toggle), so the
/// native overlay can never show danmaku the Flutter overlay would
/// hide. The production provider registry is still empty, so even
/// display-allowed means an honest empty overlay until a real source
/// is chosen.
Map<String, bool> nativeExoDanmakuPayload({
  required bool optIn,
  required bool canEnable,
  required bool provenSafe,
  required bool adultToggle,
}) => {
  'danmakuEnabled': optIn,
  'danmakuCanEnable': canEnable,
  'danmakuDisplayAllowed':
      optIn && canEnable && (provenSafe || adultToggle),
};

List<String> tvNativeShowGenres = const [];
bool tvNativeShowIsAdult = false;
NativeDanmakuSession? _danmakuSession;
ViewerProfileStore? _danmakuStore;
int _danmakuIndex = -1;
bool _danmakuArmed = false;

/// The stored 18+ toggle, read fail-closed: a wrong-typed stored
/// value hides danmaku, never crashes the player.
bool _adultToggleOn() {
  try {
    return sl.isRegistered<PlaybackPrefs>() &&
        sl<PlaybackPrefs>().nsfwSources;
  } on Object {
    return false;
  }
}

/// Live danmaku state for the native Settings menu, recomputed from
/// prefs/profile at call time (never cached across a profile or
/// incognito flip).
Map<String, bool> tvNativeDanmakuState() => nativeExoDanmakuPayload(
  optIn: danmakuOptInOn(),
  canEnable: danmakuCanEnableNow(),
  provenSafe: provenSafeTitle(
    genres: tvNativeShowGenres,
    isAdult: tvNativeShowIsAdult,
  ),
  adultToggle: _adultToggleOn(),
);

/// Full fail-closed gate for the overlay session, recomputed from
/// live profile/incognito/prefs state at call time. A profile store
/// that is not registered yet reads as unloaded identity + Kids.
DanmakuGateContext _danmakuGate() => DanmakuGateContext(
  identityLoaded: _danmakuStore?.isLoadedForCurrentUser ?? false,
  isKidsProfile: _danmakuStore?.activeProfile.isKids ?? true,
  incognito: IncognitoMode.on,
  provenSafeContent: provenSafeTitle(
    genres: tvNativeShowGenres,
    isAdult: tvNativeShowIsAdult,
  ),
  adultToggleOn: _adultToggleOn(),
);

void _bindDanmakuStore() {
  final store = sl.isRegistered<ViewerProfileStore>()
      ? sl<ViewerProfileStore>()
      : null;
  if (identical(store, _danmakuStore)) return;
  _danmakuStore?.active.removeListener(tvNativeRefreshDanmakuSession);
  _danmakuStore?.identityRevision.removeListener(
    tvNativeRefreshDanmakuSession,
  );
  _danmakuStore = store;
  store?.active.addListener(tvNativeRefreshDanmakuSession);
  store?.identityRevision.addListener(tvNativeRefreshDanmakuSession);
}

/// Starts the overlay session just before launch. The session stays
/// unarmed — no provider load — until an episode actually resolves
/// (or the native side pulls after loading a direct stream), so an
/// unplayable source never triggers a provider call. Returns the
/// session so play can stop only its own on close.
NativeDanmakuSession tvNativeStartDanmakuSession(int index) {
  tvNativeStopDanmakuSession();
  _danmakuIndex = index;
  _danmakuArmed = false;
  // The registry is read, never written: production stays empty
  // until a real source is chosen (honest empty overlay).
  final registry = sl.isRegistered<DanmakuProviderRegistry>()
      ? sl<DanmakuProviderRegistry>()
      : DanmakuProviderRegistry();
  final session = NativeDanmakuSession(
    registry: registry,
    send: (payload) {
      final items = payload['items'];
      danmakuNativeProviderHasItems = items is List && items.isNotEmpty;
      // An empty provider payload must not wipe local-import items
      // sharing the native overlay channel.
      if (!danmakuNativeProviderHasItems && danmakuNativeImportHasItems) {
        return Future<void>.value();
      }
      return tvNativeCh.invokeMethod<void>('setDanmakuOverlay', payload);
    },
  );
  _danmakuSession = session;
  IncognitoMode.notifier.addListener(tvNativeRefreshDanmakuSession);
  PlaybackPrefs.danmakuChanges.addListener(
    tvNativeRefreshDanmakuSession,
  );
  PlaybackPrefs.nsfwSourcesChanges.addListener(
    tvNativeRefreshDanmakuSession,
  );
  _bindDanmakuStore();
  return session;
}

void tvNativeStopDanmakuSession([NativeDanmakuSession? only]) {
  if (only != null && !identical(only, _danmakuSession)) return;
  IncognitoMode.notifier.removeListener(tvNativeRefreshDanmakuSession);
  PlaybackPrefs.danmakuChanges.removeListener(
    tvNativeRefreshDanmakuSession,
  );
  PlaybackPrefs.nsfwSourcesChanges.removeListener(
    tvNativeRefreshDanmakuSession,
  );
  _danmakuStore?.active.removeListener(tvNativeRefreshDanmakuSession);
  _danmakuStore?.identityRevision.removeListener(
    tvNativeRefreshDanmakuSession,
  );
  _danmakuStore = null;
  _danmakuSession?.dispose();
  _danmakuSession = null;
  _danmakuIndex = -1;
  _danmakuArmed = false;
}

/// Pushes fresh gate/opt-in/episode state into the overlay session.
/// Runs on profile, incognito, and toggle flips while the native
/// player is open, so a gate closing mid-playback clears the native
/// overlay immediately and never calls a provider. Also pushes the
/// menu state so the Settings row never renders stale truth.
void tvNativeRefreshDanmakuSession() {
  final session = _danmakuSession;
  if (session == null || !_danmakuArmed) return;
  _bindDanmakuStore();
  if (_danmakuIndex < 0 || _danmakuIndex >= tvNativeEpisodes.length) {
    return;
  }
  unawaited(
    tvNativeCh
        .invokeMethod<void>('setDanmakuState', tvNativeDanmakuState())
        .catchError((Object _) {}),
  );
  final ep = tvNativeEpisodes[_danmakuIndex];
  session.update(
    request: DanmakuRequest(
      sourceId: tvNativeSourceId,
      episodeId: EpisodeId(ep.id),
      // Same categorised episode URL the ExoPlayer TV surface uses.
      episodeUrl: tvEpisodeUrl(ep.url, tvNativeCategory),
      showUrl: tvNativeShowUrl,
      showTitle: tvNativeShowTitle.isEmpty ? null : tvNativeShowTitle,
      episodeNumber: ep.number,
      season: ep.season,
      category: tvNativeCategory,
      malId: tvNativeMalId,
      tmdbId: skipTmdbId,
      tmdbIsTv: skipIsTv,
      imdbId: skipImdbId,
    ),
    episodeIndex: _danmakuIndex,
    optIn: danmakuOptInOn(),
    gate: _danmakuGate(),
  );
}

/// Episode/category actually playing changed: arm the overlay
/// session, which clears the old feed and reloads only if the
/// gate is still open.
void tvNativeArmDanmakuSession(int index) {
  _danmakuIndex = index;
  _danmakuArmed = true;
  tvNativeRefreshDanmakuSession();
}

/// Native Settings-menu danmaku toggle. Goes through the one shared
/// guard ([toggleDanmakuOptIn]): gate re-checked at activation,
/// turning off always allowed. Returns the fresh state so the menu
/// re-renders from truth, not from a guess.
Future<Map<String, bool>> tvNativeHandleDanmakuToggle() async {
  await toggleDanmakuOptIn();
  tvNativeRefreshDanmakuSession();
  return tvNativeDanmakuState();
}

/// Native pull after a stream loads: arm for that episode,
/// re-check the gate fresh, then answer with the current
/// overlay payload (clear when closed). A pull with no live
/// session (player already gone) answers clear, never throws.
Future<Map<String, Object?>> tvNativeDanmakuOverlayItems(
  Object? arguments,
) async {
  final pullArgs = (arguments as Map?)?.cast<String, dynamic>();
  final pullIndex = (pullArgs?['index'] as num?)?.toInt() ?? -1;
  if (pullIndex >= 0 && pullIndex < tvNativeEpisodes.length) {
    _danmakuIndex = pullIndex;
    _danmakuArmed = true;
  }
  tvNativeRefreshDanmakuSession();
  final session = _danmakuSession;
  if (session == null || !_danmakuArmed) {
    return {
      'displayAllowed': false,
      'episodeIndex': _danmakuIndex,
      'items': const <Map<String, Object?>>[],
    };
  }
  return session.currentPayload();
}
