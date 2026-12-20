import 'dart:async';

import 'package:flutter/material.dart' show Text;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter/widgets.dart'
    show AppLifecycleState, WidgetsBinding, WidgetsBindingObserver;

import 'package:app_links/app_links.dart';
import '../companion/apple_companion.dart';
import '../companion/remote_session.dart';

import '../../core/app_intents/app_intent_link.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/resume_store.dart';
import '../../core/repository/catalogue_repository.dart';
import '../player/player_screen.dart';
import '../../core/share/continue_direct.dart';
import '../../l10n/l10n.dart';
import '../../core/ui/app_dialog.dart';
import '../../core/share/android_share_target.dart';
import '../../core/share/saved_links_store.dart';
import '../../core/share/share_inbox.dart';
import '../../core/app_intents/spotlight_index.dart' show SiriSpotlightLabels;
import '../../core/playback/watch_history.dart';
import '../../core/platform/platform_info.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/zmode/zmode_ids.dart';
import '../../core/supabase/auth_route.dart';
import '../../core/di/injector.dart';
import '../../core/models/media_item.dart';
import '../../core/models/provider_info.dart';
import '../../core/platform/apple_tv.dart';
import '../../core/repository/source_repository.dart';
import '../../core/ui/global_messenger.dart';
import '../../core/share/local_video_link.dart';
import '../../core/share/pair_link.dart';
import '../../core/share/room_link.dart';
import '../watch_together/ui/watch_together_sheet.dart'
    show joinWatchPartyByCode;
import '../../core/share/share_link.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Listens for incoming share links (`hutatsu://open?…`) and pairing links
/// (`hutatsu://pair?…` or `https://hutatsu.vercel.app/pair/?…`) and opens the
/// matching screen. Tracker OAuth listeners share the same [AppLinks] stream
/// and ignore anything they don't own.
///
/// Hutatsu rebrand: share/open/pair links use the `hutatsu` scheme; the
/// `hutatsu` scheme is still accepted for legacy links and tracker OAuth
/// redirects (see `Environment.trackerRedirectScheme`).
/// (`hutatsu://pair?…` or `https://hutatsu.vercel.app/pair/?…`) and opens
/// the matching screen. Tracker OAuth listeners share the same [AppLinks]
/// stream and ignore anything they don't own. Only the `hutatsu` scheme
/// is claimed; links minted by the previous app do not open Hutatsu.
class OpenLinkService with WidgetsBindingObserver {
  OpenLinkService() {
    // app_links has no tvOS implementation — listening throws MissingPluginException.
    if (isAppleTv) return;
    _sub = _appLinks.uriLinkStream.listen(_onLink, onError: (_) {});
    // Cold start: the browser/OS may have launched the app straight to the link.
    _appLinks
        .getInitialLink()
        .then((uri) {
          if (uri != null) _onLink(uri);
        })
        .catchError((_) {});
    // Ronde 73: an App Intent / Spotlight tap may cold-start the
    // app before Dart exists; native parks the link and Dart takes
    // it here and on every resume. iOS phone/tablet only.
    if (PlatformInfo.system().isIos || PlatformInfo.system().isAndroid) {
      WidgetsBinding.instance.addObserver(this);
      if (PlatformInfo.system().isIos) {
        unawaited(_takePendingIntent());
        // Ronde 75: Share Extension inbox pickup on init (below:
        // also every resume and the bare hutatsu://share link).
        unawaited(pickupShareInbox());
      } else {
        // Audit Skills B1: Android ACTION_SEND share-target.
        // Native parks capped text; Dart pulls it under the same
        // live gate and confirms with the user before acting.
        _androidShareChannel.setMethodCallHandler((call) async {
          if (call.method == 'shareReceived') {
            unawaited(pickupAndroidShare());
          }
          return null;
        });
        unawaited(pickupAndroidShare());
      }
      if (sl.isRegistered<ViewerProfileStore>()) {
        sl<ViewerProfileStore>().contextRevision.addListener(() {
          unawaited(syncShareGate());
          unawaited(pickupShareInbox());
          unawaited(pickupAndroidShare());
        });
        // The FIRST boot load does not bump contextRevision
        // (ronde 74 lesson): without identityRevision a pickup
        // deferred for unloaded identity, and the searchOnly
        // acceptMode synced before the load, would both sit
        // stale until the next resume (fix H4/M5).
        sl<ViewerProfileStore>().identityRevision.addListener(() {
          unawaited(syncShareGate());
          unawaited(pickupShareInbox());
          unawaited(pickupAndroidShare());
        });
      }
      IncognitoMode.notifier.addListener(() {
        unawaited(syncShareGate());
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (PlatformInfo.system().isIos) {
        unawaited(_takePendingIntent());
        unawaited(pickupShareInbox());
      } else if (PlatformInfo.system().isAndroid) {
        unawaited(pickupAndroidShare());
      }
    }
  }

  Future<void> _takePendingIntent() async {
    try {
      final raw = await AppleCompanion.native.invokeMethod<String>(
        'takePendingIntent',
      );
      if (raw == null || raw.isEmpty) return;
      final uri = Uri.tryParse(raw);
      if (uri != null) _onLink(uri);
    } catch (_) {
      // No native bridge (older build / non-iOS): nothing parked.
    }
  }

  final AppLinks _appLinks = AppLinks();
  StreamSubscription<Uri>? _sub;

  /// A link can arrive before the app is ready for it — see [appShellReady],
  /// which explains both ways a cold launch used to lose the screen it opened.
  ///
  /// Holding every link there fixes all three handlers at once; the local
  /// video one is simply the easiest to hit, since a file manager is usually
  /// what cold-starts the app.
  void _onLink(Uri uri) {
    appShellReady.then((_) => _route(uri));
  }

  void _route(Uri uri) {
    if (uri.scheme == 'hutatsu-remote' && uri.host == 'remote') {
      _openRemote(uri);
      return;
    }
    // A local video handed over from a file manager / Downloads ("Open with").
    // Checked first because it's the one case that can't be a hutatsu:// or
    // https:// link, so it can never shadow the handlers below.
    if (LocalVideoLink.matches(uri)) {
      _openLocalVideo(uri);
      return;
    }
    // hutatsu://pair?code=… (TV QR) or HTTPS /pair/?code=… (web share /
    // landing page). Same payload either way.
    final pair = PairLink.parse(uri);
    if (pair != null) {
      if (pair.authority != AuthRoute.active.authority) {
        ErrorReporting.showError('Update both devices and try pairing again.');
        return;
      }
      if (pair.trackers) {
        _openSendTrackers(pair.code, pair.nonce);
      } else {
        _openPair(pair.code, pair.nonce);
      }
      return;
    }
    // Ronde 75: Share Extension wake-up. Bare link only — a
    // query/path/userinfo means forged, and the payload lives in
    // the App Group inbox, never in the link.
    if (uri.scheme == 'hutatsu' &&
        uri.host == 'share' &&
        uri.userInfo.isEmpty &&
        !uri.hasPort &&
        (uri.path.isEmpty || uri.path == '/') &&
        uri.query.isEmpty) {
      unawaited(pickupShareInbox());
      return;
    }
    // Ronde 73: Siri/Shortcuts intent links (allowlisted hosts).
    final intent = AppIntentLinks.parse(uri);
    if (intent != null) {
      handleIntentLink(intent);
      return;
    }
    // P8: watch-party room link (hutatsu://room/CODE), under the
    // same sensitive-surface gate as a shared title.
    final roomCode = RoomLink.parse(uri);
    if (roomCode != null) {
      _openRoom(roomCode);
      return;
    }
    final target = ShareLink.parseTarget(uri);
    if (target == null) {
      // P8 safe fallback: broken/forged app-scheme link lands
      // honestly instead of silently dropping.
      if (isBrokenAppLink(uri)) {
        ErrorReporting.showError(ShareLabels.current().blocked);
      }
      return;
    }
    _open(target);
  }

  /// Opens an allowlisted intent (Siri/Shortcuts link or home-screen
  /// quick action). Destination gates live in the handlers below.
  void handleIntentLink(AppIntentLink intent) {
    switch (intent) {
      case ContinueIntentLink():
        _openContinue();
      case SearchIntentLink(:final query):
        _openSearch(query);
    }
  }

  /// Handles a `hutatsu-remote://remote…` pairing link (the TV's QR code):
  /// opens the companion screen and pairs [RemoteSession] with it. Retries
  /// every 250 ms (up to ~7.5 s) while the root Navigator is not built yet.
  void _openRemote(Uri uri, [int attempt = 0]) {
    final nav = rootNavigatorKey.currentState;
    if (nav == null) {
      if (attempt < 30) {
        Future.delayed(
          const Duration(milliseconds: 250),
          () => _openRemote(uri, attempt + 1),
        );
      }
      return;
    }
    nav.pushCompanion<void>(CompanionRouteArgs());
    unawaited(
      RemoteSession.instance.connectQr(uri.toString()).catchError((_) {}),
    );
  }

  /// Join a watch-party room from a deep link. Cold-start safe
  /// like the other handlers: waits for the root Navigator, then
  /// runs the shared by-code join (missing/ended rooms get the
  /// honest roomNotFound message from that flow itself).
  void _openRoom(String code, [int attempt = 0]) {
    if (_sensitiveSurfaceBlocked) {
      ErrorReporting.showError(ShareLabels.current().blocked);
      return;
    }
    final nav = rootNavigatorKey.currentState;
    if (nav == null) {
      if (attempt < 20) {
        Future.delayed(
          const Duration(milliseconds: 250),
          () => _openRoom(code, attempt + 1),
        );
      }
      return;
    }
    unawaited(joinWatchPartyByCode(nav.context, code));
  }

  /// Play a file the OS handed us. Same cold-start-safe wait for the root
  /// Navigator as the handlers below — a cold launch delivers the link before
  /// there is anything to push onto.
  void _openLocalVideo(Uri uri, [int attempt = 0]) {
    final nav = rootNavigatorKey.currentState;
    if (nav == null) {
      if (attempt < 20) {
        Future.delayed(
          const Duration(milliseconds: 250),
          () => _openLocalVideo(uri, attempt + 1),
        );
      }
      return;
    }
    nav.pushLocalVideo<void>(LocalVideoRouteArgs(uri: uri));
  }

  /// Open the phone's "Pair a TV" screen prefilled with the scanned code.
  /// Waits (cold-start safe) for the root Navigator, like [_open].
  void _openPair(String? code, String? nonce, [int attempt = 0]) {
    final nav = rootNavigatorKey.currentState;
    if (nav == null) {
      if (attempt < 20) {
        Future.delayed(
          const Duration(milliseconds: 250),
          () => _openPair(code, nonce, attempt + 1),
        );
      }
      return;
    }
    nav.pushPairTv<void>(PairTvRouteArgs(code: code, nonce: nonce));
  }

  /// Open the phone's "Send to TV" tracker picker (Flow B — trackers-only,
  /// no account pairing). Same cold-start-safe wait as [_openPair].
  void _openSendTrackers(String? code, String? nonce, [int attempt = 0]) {
    final nav = rootNavigatorKey.currentState;
    if (nav == null) {
      if (attempt < 20) {
        Future.delayed(
          const Duration(milliseconds: 250),
          () => _openSendTrackers(code, nonce, attempt + 1),
        );
      }
      return;
    }
    nav.pushSendTrackers<void>(SendTrackersRouteArgs(code: code, nonce: nonce));
  }

  /// Live share gate (ronde 75), re-checked at pickup in Dart;
  /// the extension's acceptMode snapshot is only early refusal.
  ShareGate _shareGate() => ShareGate(
    identityLoaded:
        sl.isRegistered<ViewerProfileStore>() &&
        sl<ViewerProfileStore>().isLoadedForCurrentUser,
    isKids:
        sl.isRegistered<ViewerProfileStore>() &&
        sl<ViewerProfileStore>().activeProfile.isKids,
    incognito: IncognitoMode.on,
    optedIn:
        !sl.isRegistered<PlaybackPrefs>() ||
        sl<PlaybackPrefs>().shareExtensionEnabled,
    // Fix H4: owner+profile key, so an adult A -> adult B switch
    // mid-pickup is visible even though no other field flips.
    identityKey: sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>().torrentIdentity
        : '',
  );

  /// Snapshots the acceptMode into the App Group so the share
  /// sheet itself can refuse early (Kids/opt-out: none;
  /// incognito/unknown identity: search-only, saving fails
  /// closed). Suite unavailable answers false; Dart pickup
  /// still gates, so nothing depends on this succeeding.
  /// Serializes acceptMode writes (fix H3): the gate is read
  /// inside the queued task, so the last write to land is
  /// always the live gate — a stale `full` queued before a
  /// Kids/opt-out flip can never land after its `none`.
  Future<void> _shareGateQueue = Future<void>.value();

  Future<void> syncShareGate() {
    if (!PlatformInfo.system().isIos) return Future<void>.value();
    final run = _shareGateQueue.then((_) async {
      try {
        await AppleCompanion.native.invokeMethod<bool>('shareGate', {
          'acceptMode': _shareGate().acceptMode.name,
        });
      } catch (_) {}
    });
    _shareGateQueue = run.then((_) {}, onError: (_) {});
    return run;
  }

  /// Serializes pickups (fix H3/H4): a pickup triggered by an
  /// identity flip while another is running queues behind it
  /// and re-reads the gate, instead of being dropped by a
  /// running-flag and leaving the inbox until the next resume.
  Future<void> _sharePickupQueue = Future<void>.value();

  /// Takes the Share Extension inbox and classifies each item:
  /// Hutatsu link -> Detail (existing gate), text -> sanitized
  /// search, web URL -> SavedLinksStore (canonical, never
  /// fetched, never Spotlight-indexed). Identity not loaded
  /// defers pickup with the inbox untouched — saving under the
  /// wrong profile is the failure this refuses. Kids/opt-out
  /// discard everything; incognito discards saves.
  Future<void> pickupShareInbox() {
    if (!PlatformInfo.system().isIos) return Future<void>.value();
    final run = _sharePickupQueue.then((_) => _pickupShareInbox());
    _sharePickupQueue = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<void> _pickupShareInbox() async {
    try {
      final gate = _shareGate();
      await syncShareGate();
      if (!gate.identityLoaded) return;
      // Identity may have flipped while the gate synced (fix
      // H4): leave the inbox untouched; the identity listener
      // re-runs pickup under the new identity.
      if (!sharePickupStillValid(gate, _shareGate())) return;
      final profileId = sl<ViewerProfileStore>().dataProfileId;
      final raw = await AppleCompanion.native.invokeMethod<Object?>(
        'shareInboxTake',
      );
      final items = ShareInboxItem.parseInbox(raw);
      if (items.isEmpty) return;
      var saved = 0;
      var navigated = false;
      for (final item in items) {
        // Profile/incognito/opt-out may flip mid-pickup (the
        // inbox is already taken): re-check live — identity key
        // included, fix H4 — and discard the rest rather than
        // save/search/open under the new identity.
        if (!sharePickupStillValid(gate, _shareGate())) break;
        switch (classifyShareItem(item, gate)) {
          case ShareOpenDetail(:final target):
            if (!navigated) {
              navigated = true;
              _open(target, expectedIdentityKey: gate.identityKey);
            }
          case ShareSearch(:final query):
            if (!navigated) {
              navigated = true;
              _openSearch(query, expectedIdentityKey: gate.identityKey);
            }
          case ShareSaveLink(:final url):
            if (sl.isRegistered<SavedLinksStore>() &&
                await sl<SavedLinksStore>().save(
                  url,
                  expectedProfileId: profileId,
                )) {
              saved++;
            }
          case ShareDiscard():
            break;
        }
      }
      if (saved > 0) {
        ErrorReporting.showError(ShareLabels.current().linkSaved);
      }
    } catch (_) {
      // No App Group / older build: nothing was received.
    }
  }

  static const MethodChannel _androidShareChannel = MethodChannel(
    'hutatsu/share_target',
  );

  Future<void> _androidShareQueue = Future<void>.value();
  final Set<String> _androidShareSeen = <String>{};

  /// Android share-target pickup (Audit Skills B1). Waits for
  /// [appShellReady] so a share that cold-starts the app sits
  /// behind the boot flow exactly like a deep link — the boot
  /// Retry/Continue tap is never bypassed or auto-continued.
  /// Identity unloaded leaves the payload parked native and the
  /// identity listener retries; Kids/opt-out take and discard
  /// with a generic notice that names no title.
  Future<void> pickupAndroidShare() {
    if (!PlatformInfo.system().isAndroid) return Future<void>.value();
    final run = _androidShareQueue.then((_) => _pickupAndroidShare());
    _androidShareQueue = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<void> _pickupAndroidShare() async {
    try {
      await appShellReady;
      final gate = _shareGate();
      if (androidShareVerdict(gate) == AndroidShareVerdict.deferIdentity) {
        return;
      }
      final raw = await _androidShareChannel.invokeMethod<Object?>(
        'takePendingShares',
      );
      final items = AndroidShareItem.parsePending(raw);
      if (items.isEmpty) return;
      if (androidShareVerdict(gate) == AndroidShareVerdict.discard) {
        ErrorReporting.showError(
          'Shared content was not opened for this profile.',
        );
        return;
      }
      for (final item in items) {
        if (!sharePickupStillValid(gate, _shareGate())) break;
        if (!_androidShareSeen.add(androidShareDedupeKey(item.value))) {
          continue;
        }
        if (_androidShareSeen.length > 50) {
          _androidShareSeen.remove(_androidShareSeen.first);
        }
        final preview = buildAndroidSharePreview(item, gate);
        if (preview == null) continue;
        await _confirmAndroidShare(preview, gate);
      }
    } catch (_) {
      // No native bridge (older build): nothing was received.
    }
  }

  Future<void> _confirmAndroidShare(
    AndroidSharePreview preview,
    ShareGate gate,
  ) async {
    final nav = rootNavigatorKey.currentState;
    if (nav == null) return;
    final context = nav.context;
    final l10n = context.l10n;
    final choice = await AppDialog.show<String>(
      context,
      title: l10n.shareExtensionTitle,
      body: Text(
        preview.previewText.isEmpty
            ? 'Shared link'
            : preview.previewText,
      ),
      actions: [
        TvAlertAction(
          label: l10n.cancel,
          onTap: () => rootNavigatorKey.currentState?.pop<String>('cancel'),
        ),
        if (preview.canSearch)
          TvAlertAction(
            label: l10n.search,
            autofocus: !preview.canSave && !preview.canOpen,
            onTap: () => rootNavigatorKey.currentState?.pop<String>('search'),
          ),
        if (preview.canSave)
          TvAlertAction(
            label: l10n.save,
            primary: true,
            autofocus: true,
            onTap: () => rootNavigatorKey.currentState?.pop<String>('save'),
          ),
        if (preview.canOpen)
          TvAlertAction(
            label: 'Open',
            primary: true,
            autofocus: true,
            onTap: () => rootNavigatorKey.currentState?.pop<String>('open'),
          ),
      ],
    );
    // Identity/gate may have flipped while the dialog was up:
    // the confirmed action does not run under a new identity.
    if (!sharePickupStillValid(gate, _shareGate())) return;
    switch (choice) {
      case 'search':
        if (preview.query != null) {
          _openSearch(preview.query, expectedIdentityKey: gate.identityKey);
        }
      case 'save':
        final url = preview.saveUrl;
        if (url != null &&
            sl.isRegistered<SavedLinksStore>() &&
            await sl<SavedLinksStore>().save(
              url,
              expectedProfileId: sl<ViewerProfileStore>().dataProfileId,
            )) {
          ErrorReporting.showError(ShareLabels.current().linkSaved);
        }
      case 'open':
        final target = preview.target;
        if (target != null) {
          _open(target, expectedIdentityKey: gate.identityKey);
        }
      default:
        break;
    }
  }

  bool get _sensitiveSurfaceBlocked =>
      IncognitoMode.on ||
      // Fix M7: identity not loaded yet (boot/transition) means
      // the active profile and history bucket may still be the
      // previous identity's — continue/detail must not open
      // from them. Unregistered store fails closed too.
      !sl.isRegistered<ViewerProfileStore>() ||
      !sl<ViewerProfileStore>().isLoadedForCurrentUser ||
      sl<ViewerProfileStore>().activeProfile.isKids;

  bool _identityStill(String? expectedIdentityKey) =>
      expectedIdentityKey == null ||
      (sl.isRegistered<ViewerProfileStore>() &&
          sl<ViewerProfileStore>().isLoadedForCurrentUser &&
          sl<ViewerProfileStore>().torrentIdentity == expectedIdentityKey);

  /// One reading of every gate a direct continue depends on,
  /// fail-closed on any unreadable piece (unregistered store,
  /// unopened prefs box): an unreadable gate is a closed gate.
  /// [sourceId] picks which adult switch governs (see
  /// [continueAdultAllowedForSource]).
  ContinueGateSnapshot _continueGate(SourceId sourceId) {
    var identityLoaded = false;
    var isKids = true;
    var identityKey = '';
    try {
      if (sl.isRegistered<ViewerProfileStore>()) {
        final profiles = sl<ViewerProfileStore>();
        identityLoaded = profiles.isLoadedForCurrentUser;
        isKids = profiles.activeProfile.isKids;
        identityKey = profiles.torrentIdentity;
      }
    } catch (_) {
      identityLoaded = false;
      isKids = true;
      identityKey = '';
    }
    var adultAllowed = false;
    try {
      if (sl.isRegistered<PlaybackPrefs>()) {
        final prefs = sl<PlaybackPrefs>();
        adultAllowed = continueAdultAllowedForSource(
          sourceId,
          nsfwSources: prefs.nsfwSources,
          adultMetadata: prefs.adultMetadata,
          showNsfwAniyomi: prefs.showNsfwAniyomi,
        );
      }
    } catch (_) {
      adultAllowed = false;
    }
    // The source's own NSFW flag, from the same all-ecosystem
    // set the widget/Spotlight gates read: a flagged source is
    // adult evidence however clean the detail looks. An
    // unreadable flag set fails closed as flagged, so the
    // title then needs its ecosystem switch to autoplay.
    var sourceNsfw = true;
    try {
      sourceNsfw = allEcosystemNsfwSourceIds().contains(sourceId);
    } catch (_) {
      sourceNsfw = true;
    }
    return ContinueGateSnapshot(
      identityLoaded: identityLoaded,
      isKids: isKids,
      incognito: IncognitoMode.on,
      identityKey: identityKey,
      adultAllowed: adultAllowed,
      sourceNsfw: sourceNsfw,
    );
  }

  /// One external Continue tap at a time, bare and titled
  /// alike: a second tap while a resolve is in flight (Siri
  /// repeat, widget double-tap) or while the player a Continue
  /// tap opened is still up must not stack a second player.
  final ContinueTapGuard _continueGuard = ContinueTapGuard();

  /// "Continue watching" (Siri/Shortcuts, and the home/lock
  /// widget's bare `hutatsu://continue` tap): plays the most
  /// recent unfinished history entry directly at its saved
  /// episode and position — one stop fewer than Detail — but
  /// only once a fresh detail fetch proves the classification
  /// (see [decideContinue]). History entries carry no
  /// genre/rating, so under Kids, incognito, or an identity
  /// that has not finished loading, the title is not proven
  /// safe and nothing opens: a generic toast instead of
  /// leaking what was watched. An unknown classification, an
  /// adult title with its switch off, a gone source, or a
  /// saved episode the fresh list no longer contains falls
  /// back to Detail honestly. The link itself names no title.
  void _openContinue([int attempt = 0]) {
    final nav = rootNavigatorKey.currentState;
    if (nav == null) {
      if (attempt < 20) {
        Future.delayed(
          const Duration(milliseconds: 250),
          () => _openContinue(attempt + 1),
        );
      }
      return;
    }
    if (_continueGuard.busy) return;
    final entry = _sensitiveSurfaceBlocked || !sl.isRegistered<WatchHistory>()
        ? null
        : sl<WatchHistory>().recent(limit: 1).firstOrNull;
    if (entry == null) {
      ErrorReporting.showError(
        SiriSpotlightLabels.current().nothingToContinue,
      );
      return;
    }
    openContinueEntry(entry);
  }

  /// The titled Continue tap (Android widget resume
  /// link, routed by Home after it
  /// matched [entry] in the ACTIVE profile's history): the
  /// link names a title, which proves nothing — a stale widget
  /// snapshot or another app can forge it — so it runs the
  /// exact same resolve as the bare link (fresh classification
  /// incl. the source's NSFW flag, gate snapshot, ecosystem
  /// switch), with the same honest Detail fallback. Kids,
  /// incognito and an unloaded identity open nothing.
  void openContinueEntry(HistoryEntry entry) {
    if (rootNavigatorKey.currentState == null) return;
    if (!_continueGuard.tryBeginResolve()) return;
    unawaited(
      _resolveContinue(entry).whenComplete(_continueGuard.endResolve),
    );
  }

  /// Resolves [entry]'s classification through the shared
  /// [resolveContinueTarget], then plays, falls back to
  /// Detail, or opens nothing. The gate is re-read after the
  /// fetch inside the resolver, so a profile/account/Kids/
  /// incognito/adult-switch/NSFW-flag flip during the resolve
  /// can never let the play (or a Detail naming the previous
  /// identity's title) through.
  Future<void> _resolveContinue(HistoryEntry entry) async {
    final outcome = await resolveContinueTarget(
      gate: () => _continueGate(entry.sourceId),
      entryComplete:
          entry.showUrl.isNotEmpty &&
          entry.sourceId.isNotEmpty &&
          (entry.episodeId.isNotEmpty || entry.episodeNumber != null),
      sourceInstalled: _sourceInstalled(entry.sourceId),
      playerReady: () => sl.isRegistered<ResumeStore>(),
      fetchDetail: sl.isRegistered<CatalogueRepository>()
          ? (abandoned) => sl<CatalogueRepository>().detail(
              WebUrl(entry.showUrl),
              category: entry.category,
              sourceId: entry.sourceId,
              abandoned: abandoned,
            )
          : null,
      episodeId: entry.episodeId,
      episodeNumber: entry.episodeNumber,
    );
    final nav = rootNavigatorKey.currentState;
    if (nav == null) return;
    final detail = outcome.detail;
    final episodeIndex = outcome.episodeIndex;
    final decision = outcome.decision;
    switch (decision) {
      case ContinueDecision.blocked:
        ErrorReporting.showError(
          SiriSpotlightLabels.current().nothingToContinue,
        );
      case ContinueDecision.detail:
        nav.pushDetail<void>(
          DetailRouteArgs(
            item: MediaItem(
              id: EntityId(entry.showId),
              title: entry.showTitle,
              englishTitle: detail?.englishTitle,
              url: WebUrl(entry.showUrl),
              type: detail?.type ?? ProviderType.anime,
              sourceId: entry.sourceId,
              cover: entry.cover,
              coverHeaders: entry.coverHeaders,
              genres: detail?.genres ?? const [],
              isAdult: detail?.isAdult ?? false,
              malId: detail?.malId ?? entry.malId,
              tmdbId: detail?.tmdbId,
              tmdbIsTv: detail?.tmdbIsTv ?? false,
            ),
          ),
        );
      case ContinueDecision.play:
        final resolved = detail!;
        final repo = sl<CatalogueRepository>();
        _continueGuard.trackPlayer(
          nav.pushPlayer<void>(
            PlayerRouteArgs(
              builder: (_) => PlayerScreen(
                sourceId: entry.sourceId,
                episodes: resolved.episodes,
                startIndex: episodeIndex,
                resumeEpisodeId: entry.episodeId,
                resumeEpisodeNumber: entry.episodeNumber,
                resumePosition: entry.finished
                    ? Duration.zero
                    : entry.position,
                resume: sl<ResumeStore>(),
                resolveSources: (u) =>
                    repo.sources(u, sourceId: entry.sourceId, fast: true),
                pollSources: (u) =>
                    repo.polledSources(u, sourceId: entry.sourceId),
                history: sl<WatchHistory>(),
                showTitle: resolved.title,
                showGenres: resolved.genres,
                showIsAdult: resolved.isAdult,
                showDescription: resolved.description,
                cover: resolved.cover ?? entry.cover,
                coverHeaders: resolved.coverHeaders ?? entry.coverHeaders,
                showUrl: entry.showUrl,
                category: entry.category,
                malId: resolved.malId ?? entry.malId,
                scrobbleTitle: resolved.type == ProviderType.anime
                    ? resolved.title
                    : (entry.malId != null ? entry.showTitle : null),
                tmdbId: resolved.tmdbId,
                tmdbIsTv: resolved.tmdbIsTv,
              ),
              nativeHandoff:
                  PlatformInfo.system().isAndroid &&
                  sl.isRegistered<PlaybackPrefs>() &&
                  sl<PlaybackPrefs>().externalPlayerPackage ==
                      PlaybackPrefs.androidPlayerId,
            ),
          ),
        );
    }
  }

  /// "Search titles" (Siri/Shortcuts): the plain search screen,
  /// prefilled with the already-sanitized query when present. The
  /// search screen's own Kids/NSFW gates apply unchanged.
  void _openSearch(
    String? query, {
    int attempt = 0,
    String? expectedIdentityKey,
  }) {
    final nav = rootNavigatorKey.currentState;
    if (nav == null) {
      if (attempt < 20) {
        Future.delayed(
          const Duration(milliseconds: 250),
          () => _openSearch(
            query,
            attempt: attempt + 1,
            expectedIdentityKey: expectedIdentityKey,
          ),
        );
      }
      return;
    }
    // A pickup search queued under a previous identity does not
    // run under the new one (fix H4).
    if (!_identityStill(expectedIdentityKey)) return;
    nav.pushSearch<void>(SearchRouteArgs(initialQuery: query));
  }

  /// Waits (briefly, cold-start safe) for the root Navigator to exist, then
  /// either opens the Detail or shows a "source not installed" toast.
  /// An exact-episode target opens Detail on the Episodes tab,
  /// on its season, with that episode highlighted — never
  /// auto-played: the recipient decides.
  void _open(
    ShareTarget target, {
    int attempt = 0,
    String? expectedIdentityKey,
  }) {
    final nav = rootNavigatorKey.currentState;
    if (nav == null) {
      if (attempt < 20) {
        Future.delayed(
          const Duration(milliseconds: 250),
          () => _open(
            target,
            attempt: attempt + 1,
            expectedIdentityKey: expectedIdentityKey,
          ),
        );
      }
      return;
    }
    if (!_identityStill(expectedIdentityKey)) return;
    // A share/Spotlight link carries no genre/rating proof, so
    // under Kids or incognito it does not open (ronde 73): the
    // index is cleared on profile switch, but a tap can race the
    // clear, and a forged link must not bypass the Kids gate.
    // A link that DOES prove the title adult (`ad=1`, or an
    // adult title marker) additionally needs the viewer's 18+
    // toggle on; an unregistered prefs store fails closed.
    final verdict = shareOpenGate(
      identityLoaded:
          sl.isRegistered<ViewerProfileStore>() &&
          sl<ViewerProfileStore>().isLoadedForCurrentUser,
      isKids:
          sl.isRegistered<ViewerProfileStore>() &&
          sl<ViewerProfileStore>().activeProfile.isKids,
      incognito: IncognitoMode.on,
      adultToggle18:
          sl.isRegistered<PlaybackPrefs>() && sl<PlaybackPrefs>().nsfwSources,
      titleAdult: target.adult,
    );
    switch (verdict) {
      case ShareOpenVerdict.blockedSensitive:
        ErrorReporting.showError(
          SiriSpotlightLabels.current().nothingToContinue,
        );
        return;
      case ShareOpenVerdict.blockedAdult:
        ErrorReporting.showError(
          'That title is 18+. Turn on 18+ sources in Settings to open it.',
        );
        return;
      case ShareOpenVerdict.allow:
        break;
    }
    final item = target.item;
    if (!_sourceInstalled(item.sourceId)) {
      ErrorReporting.showError(
        "That title's source isn't installed. Add it in Settings › Providers.",
      );
      return;
    }
    nav.pushDetail<void>(
      DetailRouteArgs(
        item: item,
        initialTab: target.hasEpisode ? 1 : 0,
        initialSeason: target.season ?? 1,
        initialEpisodeId: target.episodeId,
        initialEpisodeNumber: target.episodeNumber,
      ),
    );
  }

  bool _sourceInstalled(SourceId sourceId) {
    // The metadata catalogue is not an installed source and never can be, so
    // asking the source registry about it always said no — and a shared
    // AniList/TMDB title was refused with "add it in Settings", naming
    // something the recipient cannot install. The link resolves through
    // MetadataRepository regardless of what they have installed.
    if (sourceId == ZmodeIds.sourceId) return true;
    try {
      // Canonical check across cs:/ani:/JS ids (CS also matches a compatible
      // repo/version). The old code only knew cs: + JS, so every Aniyomi
      // (`ani:`) share fell through to the JS registry and wrongly reported
      // "not installed".
      return sl<SourceRepository>().hasSource(sourceId);
    } catch (_) {
      return false;
    }
  }

  void dispose() {
    _sub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
  }
}
