import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hive/hive.dart';

import '../app_mode.dart';
import '../di/injector.dart';
import '../hive/hive_key.dart';
import '../models/media_item.dart' show normalizeTitle;
import '../models/provider_info.dart';
import '../platform/platform_info.dart';
import '../playback/my_list.dart';
import '../privacy/incognito_mode.dart';
import '../profiles/profile_scope.dart';
import '../profiles/viewer_profile.dart';
import '../schedule/airing_service.dart';
import '../schedule/next_episode_countdown.dart';

/// Explicit per-identity opt-in for showing a show TITLE on the
/// homescreen next-episode widget. Default off for everyone, including
/// installs that predate the widget: without it the widget is generic
/// (episode + countdown, no title). Granting is fail-closed (blocked in
/// incognito / while identity is unloaded); revoking only needs the
/// identity loaded, so turning it off is never harder than turning it on.
abstract final class NextEpisodeTitleOptIn {
  static const String boxName = 'app_prefs';

  /// Bumped on every successful write so the widget refreshes at once.
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static ViewerProfileStore? get _profiles =>
      sl.isRegistered<ViewerProfileStore>() ? sl<ViewerProfileStore>() : null;

  static bool get _identityLoaded =>
      _profiles?.isLoadedForCurrentUser ?? false;

  static String get _key {
    final profiles = _profiles;
    return hiveKey(
      profileScopedKey(
        profiles?.dataProfileId ?? kDefaultProfileId,
        'next_episode_widget:${profiles?.ownerKey ?? 'unloaded'}:show_title',
      ),
    );
  }

  /// True only when THIS identity opted in and the gate is open.
  static bool get enabled {
    if (IncognitoMode.on || !_identityLoaded) return false;
    if (!Hive.isBoxOpen(boxName)) return false;
    return Hive.box(boxName).get(_key) == true;
  }

  static Future<bool> set(bool value) async {
    if (!_identityLoaded) return false;
    if (value && IncognitoMode.on) return false;
    if (!Hive.isBoxOpen(boxName)) return false;
    await Hive.box(boxName).put(_key, value);
    revision.value++;
    return true;
  }
}

typedef NextEpisodeWidgetSender =
    Future<void> Function(String method, Map<String, Object?>? args);

/// Keeps the Android homescreen "Next episode" countdown widget current.
///
/// The widget only reads what is pushed here (kind, episode, air instant,
/// and a title only after opt-in); native recomputes the countdown text
/// from the stored instant on its periodic refresh, so the label stays
/// honest while the app is closed. Pushes happen at boot and when
/// incognito, identity, My List, or the title opt-in changes. Blocked
/// states clear the widget WITHOUT fetching anything: incognito must not
/// cause a schedule request, and an unloaded identity must not inherit
/// the previous identity's episode.
class NextEpisodeWidgetService {
  NextEpisodeWidgetService({
    required NextEpisodeWidgetSender sender,
    required bool Function() incognitoOn,
    required bool Function() identityLoaded,
    required String Function() identityKey,
    required bool Function() showTitleOptIn,
    required Future<NextReleaseCandidate?> Function(DateTime now)
    loadCandidate,
    DateTime Function()? now,
    PlatformInfo? platform,
    bool Function()? isTv,
  }) : _sender = sender,
       _incognitoOn = incognitoOn,
       _identityLoaded = identityLoaded,
       _identityKey = identityKey,
       _showTitleOptIn = showTitleOptIn,
       _loadCandidate = loadCandidate,
       _now = now ?? DateTime.now,
       _platform = platform ?? PlatformInfo.system(),
       _isTv = isTv ?? (() => sl.isRegistered<AppMode>() && sl<AppMode>().isTv);

  static const _channel = MethodChannel('hutatsu/next_episode_widget');

  static final instance = NextEpisodeWidgetService(
    sender: (method, args) => _channel.invokeMethod<void>(method, args),
    incognitoOn: () => IncognitoMode.on,
    identityLoaded: () =>
        sl.isRegistered<ViewerProfileStore>() &&
        sl<ViewerProfileStore>().isLoadedForCurrentUser,
    identityKey: () => sl.isRegistered<ViewerProfileStore>()
        ? '${sl<ViewerProfileStore>().ownerKey}:'
              '${sl<ViewerProfileStore>().dataProfileId}'
        : 'unloaded',
    showTitleOptIn: () => NextEpisodeTitleOptIn.enabled,
    loadCandidate: _loadFollowedCandidate,
  );

  final NextEpisodeWidgetSender _sender;
  final bool Function() _incognitoOn;
  final bool Function() _identityLoaded;
  final String Function() _identityKey;
  final bool Function() _showTitleOptIn;
  final Future<NextReleaseCandidate?> Function(DateTime now) _loadCandidate;
  final DateTime Function() _now;
  final PlatformInfo _platform;
  final bool Function() _isTv;

  Timer? _debounce;
  int _generation = 0;
  String? _lastSent;
  bool _listening = false;

  Future<void> init() async {
    if (!_platform.isAndroid || _isTv()) return;
    if (!_listening) {
      _listening = true;
      IncognitoMode.notifier.addListener(scheduleRefresh);
      NextEpisodeTitleOptIn.revision.addListener(scheduleRefresh);
      if (sl.isRegistered<ViewerProfileStore>()) {
        sl<ViewerProfileStore>().contextRevision.addListener(scheduleRefresh);
      }
      if (sl.isRegistered<MyListStore>()) {
        sl<MyListStore>().revision.addListener(scheduleRefresh);
      }
    }
    scheduleRefresh();
  }

  void scheduleRefresh() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), () => unawaited(refresh()));
  }

  Future<void> refresh() async {
    final generation = ++_generation;
    try {
      // Gate first, fetch never while blocked.
      if (_incognitoOn() || !_identityLoaded()) {
        await _send(NextEpisodeWidgetSnapshot.clear);
        return;
      }
      final identity = _identityKey();
      final candidate = await _loadCandidate(_now());
      if (generation != _generation) return; // a newer refresh owns it
      if (_incognitoOn() || !_identityLoaded()) {
        await _send(NextEpisodeWidgetSnapshot.clear);
        return;
      }
      if (_identityKey() != identity) {
        // Identity changed mid-fetch: never attribute the old identity's
        // episode to the new one; refresh again under the new identity.
        scheduleRefresh();
        return;
      }
      await _send(
        nextEpisodeSnapshot(
          candidate: candidate,
          incognito: false,
          identityLoaded: true,
          showTitleOptIn: _showTitleOptIn(),
        ),
      );
    } catch (_) {
      // A failed load clears rather than leaving a stale episode up.
      if (generation == _generation) {
        try {
          await _send(NextEpisodeWidgetSnapshot.clear);
        } catch (_) {
          // The widget is a nicety; never let it surface an error.
        }
      }
    }
  }

  Future<void> _send(NextEpisodeWidgetSnapshot snapshot) async {
    if (snapshot.signature == _lastSent) return;
    _lastSent = snapshot.signature;
    try {
      if (snapshot.kind == NextEpisodeWidgetKind.clear) {
        await _sender('clear', null);
      } else {
        await _sender('update', snapshot.payload);
      }
    } catch (_) {
      _lastSent = null; // let the next refresh retry the same snapshot
      rethrow;
    }
  }
}

/// Nearest upcoming episode among followed anime (My List), from the
/// same AniList week feed + matcher the schedule tab uses. No followed
/// anime means no fetch and an honest empty widget.
Future<NextReleaseCandidate?> _loadFollowedCandidate(DateTime now) async {
  if (!sl.isRegistered<MyListStore>() || !sl.isRegistered<AiringService>()) {
    return null;
  }
  final mine = sl<MyListStore>()
      .all()
      .where((m) => m.type == ProviderType.anime)
      .toList();
  final followed = FollowedShows(
    malIds: {
      for (final m in mine)
        if (m.malId != null) m.malId!,
    },
    titles: {
      for (final m in mine) ...[
        normalizeTitle(m.title),
        if (m.englishTitle != null) normalizeTitle(m.englishTitle!),
      ],
    }..removeWhere((t) => t.isEmpty),
  );
  if (followed.isEmpty) return null;
  final entries = await sl<AiringService>().weekAiring(now: now);
  return pickNextRelease(
    filterByFollowed(entries, followed).map(
      NextReleaseCandidate.fromAiringEntry,
    ),
    now,
  );
}
