import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../analytics/detail_funnel_types.dart';
import 'crash_reports.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Crashlytics breadcrumbs + custom keys (ronde 24), behind the owner's
/// approved allowlist and nothing else.
///
/// The owner approved exactly FOUR keys, all static/enum values from code:
/// [modeKey] (content mode), [ecosystemKey] (source ecosystem),
/// [bootStageKey] (boot stage) and [routeKey] (static route name from the
/// ronde 13 route table). No user id, title, query, URL, path, token or any
/// other user data may ever be sent through here — every entry point below
/// validates its value against a fixed closed allowlist (route included:
/// the exact 63 stamped table names, see [_routeNames]) and silently
/// drops anything else, so a future call site cannot
/// leak data by passing the wrong string. When in doubt a value is not
/// sent; that is deliberate.
///
/// This is the ONLY caller of `CrashReports.note` / `CrashReports.setKey`
/// in the app (locked by `observability_test.dart`), and it goes through
/// [CrashReports] so the existing redaction and the debug/off switch keep
/// applying. There is no second logging path: bloc and route breadcrumbs
/// land in the same Crashlytics log the four keys describe.
///
/// Volume: Crashlytics keeps only the last breadcrumb lines (64 kB of log
/// per session), so breadcrumbs are reserved for real transitions — mode,
/// ecosystem, boot-stage and route changes, plus bloc state-TYPE changes
/// and bloc errors (see [AppBlocObserver] for its dedupe + session cap).
/// Same-type state emissions (a data refresh inside one sealed subtype)
/// are not noted, so a busy cubit cannot evict the mode/route trail.
class Observability {
  Observability._();

  /// Content mode: `anime` | `manga` | `novel` (the `ContentMode` enum).
  static const String modeKey = 'mode';

  /// Source ecosystem tag: `CS` | `Ani` | `Mihon` | `LNReader` |
  /// `Mangayomi` | `Stremio` | `own` (the app's own JS providers).
  static const String ecosystemKey = 'ecosystem';

  /// Boot stage: a `BootStage` enum name (ronde 3 boot progress).
  static const String bootStageKey = 'boot_stage';

  /// Static route name from the route table, e.g. `/player` (ronde 13).
  static const String routeKey = 'route';

  /// The complete owner-approved key set. Nothing else may be added
  /// without a new owner decision.
  static const Set<String> approvedKeys = {
    modeKey,
    ecosystemKey,
    bootStageKey,
    routeKey,
  };

  static const Set<String> _modes = {'anime', 'manga', 'novel'};

  static const Set<String> _ecosystems = {
    'CS',
    'Ani',
    'Mihon',
    'LNReader',
    'Mangayomi',
    'Shosetsu',
    'Kotatsu',
    'Stremio',
    'own',
  };

  static const Set<String> _bootStages = {
    'firebase',
    'appleTv',
    'offlineProbe',
    'mediaKit',
    'hiveSplashBox',
    'supabase',
  };

  static const Set<String> _bootPhases = {'running', 'completed', 'failed'};

  /// The closed set of stamped route names: exactly the 63 named
  /// constants of the ronde 13 route table (64 table constants minus
  /// `/cover`, which stays unnamed). Deliberately duplicated here
  /// instead of importing `app_routes.dart` (this module is imported
  /// by cubits/boot; that import risks a cycle and pulls the whole
  /// routing table into logging). Drift is locked by a sweep test
  /// that parses both files and compares the sets. Anything not in
  /// this set -- an id, a slug, a title, `/home`, `/cover` -- is
  /// dropped, never sent.
  static const Set<String> _routeNames = {
    '/detail',
    '/detail-plain',
    '/player',
    '/local-video',
    '/search',
    '/see-all',
    '/see-all-tv',
    '/settings',
    '/settings-plain',
    '/settings-leaf',
    '/profile-picker',
    '/pair-tv',
    '/send-trackers',
    '/companion',
    '/person',
    '/login',
    '/login-tv',
    '/signup',
    '/signup-tv',
    '/tv-pair',
    '/backup',
    '/schedule',
    '/browse-sources',
    '/browse-sources-tv',
    '/browse-source',
    '/browse-source-tv',
    '/genres-tv',
    '/my-list',
    '/history',
    '/series',
    '/arrange-tabs',
    '/streaming-services',
    '/streaming-services-tv',
    '/subscriptions',
    '/downloads',
    '/download-location',
    '/downloaded-chapters',
    '/downloaded-show',
    '/reader',
    '/title-search',
    '/mangayomi-source-prefs',
    '/drm-player',
    '/tv-player',
    '/trailer',
    '/onboarding',
    '/host-choosing',
    '/viewer-profiles',
    '/profile-editor',
    '/tv-sources',
    '/meta-filters',
    '/tv-screensaver',
    '/party-player',
    '/manage-source',
    '/hutatsu-sources',
    '/cloudstream-sources',
    '/aniyomi-sources',
    '/mangayomi-sources',
    '/stremio-sources',
    '/mihon-sources',
    '/lnreader-sources',
    '/source-settings',
    '/source-prefs',
    '/providers-hub',
  };

  // Sinks, replaceable in tests so the allowlist can be verified without
  // Firebase. Production always uses CrashReports (redacted, off in debug
  // and when Firebase never initialized).
  static void Function(String message) _noteSink = CrashReports.note;
  static void Function(String key, String value) _keySink =
      (key, value) => CrashReports.setKey(key, value);

  @visibleForTesting
  static void overrideSinksForTest({
    required void Function(String message) note,
    required void Function(String key, String value) setKey,
  }) {
    _noteSink = note;
    _keySink = setKey;
  }

  @visibleForTesting
  static void resetSinksForTest() {
    _noteSink = CrashReports.note;
    _keySink = (key, value) => CrashReports.setKey(key, value);
  }

  static void _emit(String key, String value, String breadcrumb) {
    if (!approvedKeys.contains(key)) return;
    _keySink(key, value);
    _noteSink(breadcrumb);
  }

  /// The content mode changed (or was restored at boot). [modeName] must
  /// be a `ContentMode` enum name; anything else is dropped.
  static void mode(String modeName) {
    if (!_modes.contains(modeName)) return;
    _emit(modeKey, modeName, 'mode=$modeName');
  }

  /// The ecosystem of the newly active source. [tag] must be one of the
  /// static ecosystem tags; anything else is dropped.
  static void ecosystem(String tag) {
    if (!_ecosystems.contains(tag)) return;
    _emit(ecosystemKey, tag, 'ecosystem=$tag');
  }

  /// The ecosystem tag for a source id, derived from its static prefix
  /// only. Mirrors `SourceRepository.ecosystemTag` (which cannot be
  /// imported here without a cycle: it imports the active-source cubit
  /// that reports through this module), plus the two cases that helper
  /// leaves unmarked: the Stremio aggregator and the app's own JS
  /// providers (`own`). The id itself is never emitted — only the tag.
  /// Caveat (unchanged semantics): an empty, unknown or future-ecosystem
  /// id also falls back to `own`, so that tag means "own or unrecognized",
  /// not proof the source is one of the app's own providers.
  static String ecosystemTagFor(SourceId sourceId) {
    if (sourceId.startsWith('cs:')) return 'CS';
    if (sourceId.startsWith('ani:')) return 'Ani';
    if (sourceId.startsWith('mihon:')) return 'Mihon';
    if (sourceId.startsWith('lnr:')) return 'LNReader';
    if (sourceId.startsWith('tsun:')) return 'Tsundoku';
    if (sourceId.startsWith('iread:')) return 'IReader';
    if (sourceId.startsWith('kota:')) return 'Kotatsu';
    if (sourceId.startsWith('shos:')) return 'Shosetsu';
    if (sourceId.startsWith('mg:')) return 'Mangayomi';
    if (sourceId == 'stremio') return 'Stremio';
    return 'own';
  }

  /// The active source changed: record only its ecosystem, never its id.
  static void ecosystemForSource(SourceId sourceId) =>
      ecosystem(ecosystemTagFor(sourceId));

  /// A boot stage transitioned. [stageName] must be a `BootStage` enum
  /// name and [phase] one of running/completed/failed. Note the firebase
  /// stage's `running` breadcrumb is a no-op in practice: Crashlytics is
  /// only switched on inside that stage, so the trail starts at its
  /// `completed`/`failed` transition.
  static void bootStage(String stageName, String phase) {
    if (!_bootStages.contains(stageName)) return;
    if (!_bootPhases.contains(phase)) return;
    _emit(bootStageKey, stageName, 'boot_stage=$stageName:$phase');
  }

  /// Navigation landed on a route. Only the 63 stamped table names in
  /// [_routeNames] are recorded; unnamed routes (splash, shell, dialogs,
  /// covers — ronde 13) and any other string are dropped.
  static void route(String? routeName) {
    if (routeName == null || !_routeNames.contains(routeName)) return;
    _emit(routeKey, routeName, 'route=$routeName');
  }

  /// A Detail funnel breadcrumb: the closed-enum stage string built
  /// by [DetailFunnelEvent.breadcrumb] (action/outcome/category/
  /// surface/origin names only — no title, id, URL, query, profile or
  /// token field exists). Not a custom key: the four approved keys
  /// above stay the whole key set. Only DetailFunnel calls this, after
  /// its fail-closed gate (loaded signed-in non-Kids, incognito off,
  /// neither opt-out) has allowed the event.
  static void detailFunnel(DetailFunnelEvent event) =>
      _noteSink(event.breadcrumb);

  /// A bloc breadcrumb from [AppBlocObserver]: bloc/event/state/error
  /// TYPE names only, never their contents. Not a custom key — the four
  /// approved keys above stay the whole key set.
  static void _blocBreadcrumb(String breadcrumb) => _noteSink(breadcrumb);
}

/// Records the static route name on every navigation transition, next to
/// the Analytics screen_view observer (same names, ronde 13). Telemetry
/// only: it never touches the routes themselves.
class RouteBreadcrumbObserver extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    Observability.route(route.settings.name);
    super.didPush(route, previousRoute);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    Observability.route(previousRoute?.settings.name);
    super.didPop(route, previousRoute);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    Observability.route(newRoute?.settings.name);
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    Observability.route(previousRoute?.settings.name);
    super.didRemove(route, previousRoute);
  }
}

/// The one app-wide [BlocObserver], installed once at boot.
///
/// It records TYPE NAMES ONLY — `bloc_change=HomeCubit:HomeLoading>
/// HomeLoaded`, `bloc_event=SearchBloc:SearchQueryChanged`,
/// `bloc_error=HomeCubit:TimeoutException` — never state, event or error
/// contents, which routinely carry titles, queries and URLs. With the
/// sealed states of ronde 23 the subtype name is exactly the meaningful
/// transition; a same-type emission (fresh data inside `HomeLoaded`) is
/// not a transition worth a breadcrumb and is skipped, which also keeps
/// volume low enough that the trail survives in Crashlytics' bounded log.
/// Consecutive duplicate transition/event notes are collapsed and capped
/// per session ([maxTransitionNotes]); errors are always noted — they
/// bypass both the dedupe and the cap.
/// Nothing here changes bloc behaviour: every override only observes and
/// calls super.
class AppBlocObserver extends BlocObserver {
  /// Session cap for transition/event breadcrumbs. Errors bypass it.
  static const int maxTransitionNotes = 128;

  int _transitionNotes = 0;
  String? _lastBreadcrumb;

  void _note(String breadcrumb, {bool isError = false}) {
    if (!isError && breadcrumb == _lastBreadcrumb) return;
    if (!isError && _transitionNotes >= maxTransitionNotes) return;
    _lastBreadcrumb = breadcrumb;
    if (!isError) _transitionNotes++;
    Observability._blocBreadcrumb(breadcrumb);
  }

  @override
  void onEvent(Bloc<dynamic, dynamic> bloc, Object? event) {
    _note('bloc_event=${bloc.runtimeType}:${event.runtimeType}');
    super.onEvent(bloc, event);
  }

  @override
  void onChange(BlocBase<dynamic> bloc, Change<dynamic> change) {
    final from = change.currentState.runtimeType;
    final to = change.nextState.runtimeType;
    if (from != to) {
      _note('bloc_change=${bloc.runtimeType}:$from>$to');
    }
    super.onChange(bloc, change);
  }

  @override
  void onError(BlocBase<dynamic> bloc, Object error, StackTrace stackTrace) {
    _note(
      'bloc_error=${bloc.runtimeType}:${error.runtimeType}',
      isError: true,
    );
    super.onError(bloc, error, stackTrace);
  }
}
