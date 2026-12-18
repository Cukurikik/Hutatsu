// God-file ronde 4: bagian dari PlayerScreenState yang diekstrak jadi library
// terpisah (extension), tanpa perubahan perilaku.
import 'package:flutter/material.dart';
import '../../core/di/injector.dart';
import 'phone_playback_launch.dart';
import 'episode_player_route.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/theme/app_colors.dart';
import '../../core/app_mode.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'player_screen.dart';

extension PlayerScreenStateBuild on PlayerScreenState {
  Widget buildBody(BuildContext context) {
    // Remote mode: a small 'Play on TV' status form with retry / play here.
    if (remotePlayback) {
      return Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(title: const Text('Play on TV')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (sendingToTv)
                  const CircularProgressIndicator()
                else
                  const Icon(Icons.connected_tv_rounded, size: 48),
                const SizedBox(height: 20),
                Text(
                  remoteError ??
                      'Opening ${widget.showTitle ?? 'your episode'} on TV…',
                  textAlign: TextAlign.center,
                ),
                if (!sendingToTv) ...[
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: sendRemotePlayback,
                    child: const Text('Try again'),
                  ),
                  TextButton(
                    onPressed: watchRemoteOnPhone,
                    child: const Text('Watch on this phone'),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }
    if (docked) return buildVideoSurface();
    final route = ModalRoute.of(context);
    // Callers that hand us a resolver (Continue Watching, history, search…)
    // need a visible instant "loading" state: the episode list is still on the
    // wire, so the handoff route alone would leave a dead, silent screen.
    // Cover art + spinner on BLACK — the native player's own loading look —
    // until its Activity covers this route. Detail passes episodes directly
    // and keeps the invisible handoff (no flash).
    if (psChosenPlayer == PlaybackPrefs.androidPlayerId &&
        widget.episodesResolver != null &&
        !ready) {
      // Gone once the native player shows its first frame: from then on the
      // window above is see-through while dragged, and this must not show.
      return ValueListenableBuilder<bool>(
        valueListenable: phoneNativeStarted,
        builder: (context, started, _) => started
            ? const SizedBox.shrink()
            : Scaffold(
                backgroundColor: Colors.black,
                body: loadingBackdropBody(context.l10n.loading),
              ),
      );
    }
    if (psChosenPlayer == PlaybackPrefs.androidPlayerId &&
        ((route is EpisodePlayerRoute && route.nativeHandoff) ||
            widget.onEngineChange != null)) {
      return const SizedBox.shrink();
    }
    // A Watch Together join that couldn't resolve the room's source — explain
    // it clearly instead of a blank/bouncing screen.
    if (psLoadError != null) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.cloud_off, color: AppColors.textPrimary.withValues(alpha: 0.54), size: 44),
                  const SizedBox(height: 14),
                  Text(
                    psLoadError!,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.textPrimary.withValues(alpha: 0.7), height: 1.4),
                  ),
                  const SizedBox(height: 18),
                  FilledButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    child: Text(context.l10n.back),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    // Still resolving the episode list (instant-nav path) — the portrait
    // shell in watch mode (same boxed surface + skeleton rows, no fullscreen
    // cover interlude), the branded loader otherwise. Either way we never
    // touch the not-yet-created cubit.
    if (!ready) {
      if (watchPageEnabled) return watchPageLoadingShell();
      return Scaffold(
        backgroundColor: Colors.black,
        body: loadingBackdropBody('Loading…'),
      );
    }
    // One tooltip style for everything in the player, set here rather than on
    // each Tooltip: the top bar's stock IconButtons build their own from the
    // `tooltip:` property, so per-widget styling would leave those on Material's
    // default grey while ours were dark. Theming the whole subtree catches both.
    final scaffold = buildPlayerScaffold(context);
    // On TV: wrap with a PopScope so the first Back press hides the bar
    // (and only the second press pops the route). On phone this is unchanged.
    if (sl<AppMode>().isTv) {
      return PopScope(
        canPop: !tvBarVisible,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && tvBarVisible) setState(() => tvBarVisible = false);
        },
        child: scaffold,
      );
    }
    // Phone: guard the close with the user's Close-confirmation setting.
    // 'direct' pops straight through (canPop true); the other two are vetoed
    // and routed to handleCloseRequest. This catches the back button, the
    // system/gesture back, and the cast-panel back — all of which maybePop().
    // Back goes from fullscreen to the watch page, then docks eligible
    // playback on the mobile app.
    return PopScope(
      canPop:
          !(psPresentation == PlayerPresentation.fullscreen &&
              watchPageEnabled) &&
          !supportsMinimize &&
          sl<PlaybackPrefs>().closeConfirmation == 'direct',
      onPopInvokedWithResult: (didPop, _) {
        ErrorReporting.info(
          '[player-route] pop didPop=$didPop loading=${psC.state.loadingSources} '
          'closeMode=${sl<PlaybackPrefs>().closeConfirmation} '
          'deadEnd=$handlingDeadEnd',
        );
        if (didPop) return;
        if (psPresentation == PlayerPresentation.fullscreen &&
            watchPageEnabled) {
          enterWatchPage();
          return;
        }
        final minimize = minimizeAction;
        if (minimize != null) {
          // On the watch page Back plays the same morph as dragging down.
          if (psPresentation == PlayerPresentation.watchPage) {
            psMinimizeRequests.value++;
          } else {
            minimize();
          }
        } else {
          handleCloseRequest();
        }
      },
      child: scaffold,
    );
  }
}
