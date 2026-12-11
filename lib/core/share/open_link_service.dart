import 'dart:async';

import 'package:app_links/app_links.dart';
import '../../features/companion/remote_session.dart';

import '../zmode/zmode_ids.dart';
import '../supabase/auth_route.dart';
import '../di/injector.dart';
import '../models/media_item.dart';
import '../platform/apple_tv.dart';
import '../repository/source_repository.dart';
import '../ui/global_messenger.dart';
import 'local_video_link.dart';
import 'pair_link.dart';
import 'share_link.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Listens for incoming share links (`hutatsu://open?…`) and pairing links
/// (`hutatsu://pair?…` or `https://zangetsu.online/pair/?…`) and opens the
/// matching screen. Tracker OAuth listeners share the same [AppLinks] stream
/// and ignore anything they don't own.
///
/// Hutatsu rebrand: share/open/pair links use the `hutatsu` scheme; the
/// `zangetsu` scheme is still accepted for legacy links and tracker OAuth
/// redirects (see `Environment.trackerRedirectScheme`).
class OpenLinkService {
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
    // Hutatsu rebrand: accept the new `hutatsu-remote` scheme and the legacy
    // `zangetsu-remote` scheme (older TVs still emit the legacy one).
    if ((uri.scheme == 'hutatsu-remote' || uri.scheme == 'zangetsu-remote') &&
        uri.host == 'remote') {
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
    // landing page). Same payload either way. Legacy zangetsu://pair links
    // are still parsed by PairLink (tracker scheme).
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
    final item = ShareLink.parse(uri);
    if (item == null) return; // not an open-link (or another handler's link)
    _open(item);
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
    nav.pushNamed<void>(AppRoutes.companion, arguments: CompanionRouteArgs());
    unawaited(
      RemoteSession.instance.connectQr(uri.toString()).catchError((_) {}),
    );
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
    nav.pushNamed<void>(AppRoutes.localVideo, arguments: LocalVideoRouteArgs(uri: uri));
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
    nav.pushNamed<void>(AppRoutes.pairTv, arguments: PairTvRouteArgs(code: code, nonce: nonce));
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
    nav.pushNamed<void>(AppRoutes.sendTrackers, arguments: SendTrackersRouteArgs(code: code, nonce: nonce));
  }

  /// Waits (briefly, cold-start safe) for the root Navigator to exist, then
  /// either opens the Detail or shows a "source not installed" toast.
  void _open(MediaItem item, [int attempt = 0]) {
    final nav = rootNavigatorKey.currentState;
    if (nav == null) {
      if (attempt < 20) {
        Future.delayed(
          const Duration(milliseconds: 250),
          () => _open(item, attempt + 1),
        );
      }
      return;
    }
    if (!_sourceInstalled(item.sourceId)) {
      ErrorReporting.showError(
        "That title's source isn't installed. Add it in Settings › Providers.",
      );
      return;
    }
    nav.pushNamed<void>(AppRoutes.detail, arguments: DetailRouteArgs(item: item));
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
  }
}
