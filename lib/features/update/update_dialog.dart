import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/app_mode.dart';
import '../../core/di/injector.dart';
import '../../core/markdown/hutatsu_markdown.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_alert_dialog.dart' show TvFocusClaim;
import '../../core/tv/tv_focusable.dart';
import '../../core/update/force_update_gate.dart';
import '../../core/update/update_service.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Check for an update and, if one exists, show the update dialog.
///
/// In [manual] mode (the Settings "Check for updates" tap) it also tells the
/// user when they're already up to date. In auto mode (app launch) it stays
/// silent unless a newer, non-skipped release is found — so it never nags.
Future<void> maybeShowUpdateDialog(
  BuildContext context, {
  bool manual = false,
  UpdateService? service,
  ForceUpdateGate gate = const ForceUpdateGate(),
  MinimumVersionSource minimumVersionSource =
      const FirebaseRemoteConfigMinimumVersionSource(),
  Duration checkTimeout = const Duration(seconds: 30),
  Future<void>? cancelSignal,
}) async {
  service ??= UpdateService();
  // P0 RB4 isi ulang 12: a manual check used to give no feedback at
  // all while it ran (the Settings row looked dead), had no deadline,
  // and -- because check failures were swallowed into null -- told
  // the user they were on the latest version when GitHub was simply
  // unreachable. Say "checking" at once, bound the wait, and report
  // failure as failure. Auto checks stay silent unless an update (or
  // a forced block) is actually found.
  if (manual && context.mounted) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(content: Text(context.l10n.checkingForUpdates)),
    );
  }
  try {
    await _maybeShowUpdateDialog(
      context,
      manual: manual,
      service: service,
      gate: gate,
      minimumVersionSource: minimumVersionSource,
      checkTimeout: checkTimeout,
      cancelSignal: cancelSignal,
    );
  } on _LaunchCheckCancelled {
    // The screen that asked for the launch check is gone; its
    // check timer is cancelled with it, silently.
    return;
  } catch (_) {
    if (manual && context.mounted) {
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(content: Text(context.l10n.failedToLoad)),
      );
    }
  }
}

Future<void> _maybeShowUpdateDialog(
  BuildContext context, {
  required bool manual,
  required UpdateService service,
  required ForceUpdateGate gate,
  required MinimumVersionSource minimumVersionSource,
  required Duration checkTimeout,
  required Future<void>? cancelSignal,
}) async {
  // Force-update gate first: a build below the remotely configured minimum
  // gets a dialog it cannot skip or dismiss — but only when a newer release
  // is actually downloadable. A blocked verdict with no actionable update
  // (release not published yet, GitHub unreachable) fails open into the
  // optional flow below rather than trapping the user with no way forward.
  final decision = await _bounded(
    gate.check(
      source: minimumVersionSource,
      currentVersion: service.currentVersion,
    ),
    checkTimeout,
    cancelSignal,
  );
  if (!context.mounted) return;
  if (decision.isBlocked) {
    final forcedInfo = await _bounded(
      service.checkForUpdateStrict(),
      checkTimeout,
      cancelSignal,
    );
    if (!context.mounted) return;
    if (forcedInfo != null) {
      await showUpdateDialog(
        context,
        info: forcedInfo,
        service: service,
        forced: true,
      );
      return;
    }
  }
  final info = await _bounded(
    service.checkForUpdateStrict(respectSkip: !manual),
    checkTimeout,
    cancelSignal,
  );
  if (!context.mounted) return;
  if (info == null) {
    if (manual) {
      final v = await service.currentVersion();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.l10n.onLatestVersion(v.isEmpty ? '' : ' (v$v)'),
          ),
        ),
      );
    }
    return;
  }
  await showUpdateDialog(context, info: info, service: service);
}

/// The launch check's owner went away before the check landed.
class _LaunchCheckCancelled implements Exception {
  const _LaunchCheckCancelled();
}

/// [Future.timeout] with an owner: when [cancelSignal] fires first
/// the timeout timer is cancelled instead of lingering for the full
/// [timeout] after the asking screen is disposed (the pending-timer
/// failure the shell tests hit as first-in-shard). A late answer or
/// error from [future] is swallowed, never unhandled.
Future<T> _bounded<T>(
  Future<T> future,
  Duration timeout,
  Future<void>? cancelSignal,
) {
  if (cancelSignal == null) return future.timeout(timeout);
  final completer = Completer<T>();
  var done = false;
  late final Timer timer;
  void finish(void Function() complete) {
    if (done) return;
    done = true;
    timer.cancel();
    complete();
  }

  timer = Timer(timeout, () {
    finish(
      () => completer.completeError(
        TimeoutException('update check timed out', timeout),
      ),
    );
  });
  future.then(
    (value) => finish(() => completer.complete(value)),
    onError: (Object e, StackTrace st) =>
        finish(() => completer.completeError(e, st)),
  );
  cancelSignal.then(
    (_) => finish(
      () => completer.completeError(const _LaunchCheckCancelled()),
    ),
  );
  return completer.future;
}

bool get _isTv => sl.isRegistered<AppMode>() && sl<AppMode>().isTv;

/// Shows the update dialog for a known [info]. On TV it opens on the root
/// navigator with a closed focus loop (like `showTvAlertDialog`), so the
/// D-pad cannot walk the screen underneath. The phone look is unchanged.
Future<void> showUpdateDialog(
  BuildContext context, {
  required UpdateInfo info,
  required UpdateService service,
  bool forced = false,
}) {
  final tv = _isTv;
  return showDialog<void>(
    context: context,
    useRootNavigator: true,
    // A forced update cannot be tapped away; the optional prompt keeps the
    // platform-default dismissible barrier.
    barrierDismissible: !forced,
    requestFocus: tv ? true : null,
    traversalEdgeBehavior: tv ? TraversalEdgeBehavior.closedLoop : null,
    builder: (_) => _UpdateDialog(info: info, service: service, forced: forced),
  );
}

/// Confirmation shown when the user flips the "Beta updates" switch on, so it's
/// never a silent opt-in. Returns true if they chose to join.
Future<bool> confirmJoinBeta(BuildContext context) async {
  final tv = _isTv;
  final joined = await showDialog<bool>(
    context: context,
    useRootNavigator: true,
    requestFocus: tv ? true : null,
    traversalEdgeBehavior: tv ? TraversalEdgeBehavior.closedLoop : null,
    builder: (ctx) => _TvDialogFocus(
      enabled: tv,
      builder: (nodes) => Dialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.science_outlined, color: AppColors.accent, size: 26),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(ctx.l10n.joinBetaUpdates, style: AppText.title),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                ctx.l10n.joinBetaUpdatesBody,
                style: AppText.body.copyWith(
                  color: AppColors.textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Wrap(
                  spacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _tvButton(
                      tv: tv,
                      node: nodes.secondary,
                      autofocus: true,
                      onTap: () => Navigator.of(ctx).pop(false),
                      child: TextButton(
                        onPressed: () => Navigator.of(ctx).pop(false),
                        child: Text(
                          ctx.l10n.notNow,
                          style: AppText.button.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                    _tvButton(
                      tv: tv,
                      node: nodes.primary,
                      onTap: () => Navigator.of(ctx).pop(true),
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.accent,
                        ),
                        onPressed: () => Navigator.of(ctx).pop(true),
                        child: Text(
                          ctx.l10n.joinBeta,
                          style: AppText.button.copyWith(color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  return joined ?? false;
}

/// On TV, wraps a dialog button in a [TvFocusable] with a white focus ring,
/// so the D-pad can see and pick it. The Material button inside keeps its look
/// but is kept out of focus, so each button is one D-pad stop. Phones get
/// [child] unchanged.
Widget _tvButton({
  required bool tv,
  required FocusNode node,
  required VoidCallback onTap,
  required Widget child,
  bool autofocus = false,
}) {
  if (!tv) return child;
  return TvFocusable(
    focusNode: node,
    autofocus: autofocus,
    scale: 1.0,
    borderRadius: 20,
    onTap: onTap,
    child: ExcludeFocus(child: child),
  );
}

/// Focus nodes a TV dialog hands to its buttons. [secondary] is the default
/// (the decline), [primary] the confirm, [tertiary] an extra decline.
class _DialogNodes {
  final FocusNode secondary = FocusNode(debugLabel: 'dialog-secondary');
  final FocusNode primary = FocusNode(debugLabel: 'dialog-primary');
  final FocusNode tertiary = FocusNode(debugLabel: 'dialog-tertiary');

  void dispose() {
    secondary.dispose();
    primary.dispose();
    tertiary.dispose();
  }
}

/// Owns a dialog's button nodes and, on TV, keeps D-pad focus on them with
/// [TvFocusClaim] (the default decline first; Skip / Later hide while a
/// download runs, so the claim falls through to Update).
class _TvDialogFocus extends StatefulWidget {
  const _TvDialogFocus({required this.enabled, required this.builder});

  final bool enabled;
  final Widget Function(_DialogNodes nodes) builder;

  @override
  State<_TvDialogFocus> createState() => _TvDialogFocusState();
}

class _TvDialogFocusState extends State<_TvDialogFocus> {
  final _DialogNodes _nodes = _DialogNodes();

  @override
  void dispose() {
    _nodes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final child = widget.builder(_nodes);
    if (!widget.enabled) return child;
    return TvFocusClaim(
      targets: [_nodes.secondary, _nodes.primary, _nodes.tertiary],
      child: child,
    );
  }
}

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog({
    required this.info,
    required this.service,
    this.forced = false,
  });

  final UpdateInfo info;
  final UpdateService service;

  /// True when the running build is below the configured minimum version:
  /// no Skip/Later, no back-button or barrier dismissal, and the dialog
  /// stays up after the installer launches (cancelling the install must not
  /// quietly return to a too-old build).
  final bool forced;

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  double? _progress; // null until the download starts
  bool _busy = false; // downloading or installing
  String? _error;

  Future<void> _skip() async {
    if (_busy) return;
    try {
      await widget.service.skipVersion(widget.info.version);
    } catch (_) {
      // P0 RB4 isi ulang 12: a failed skip used to throw unhandled and
      // leave the dialog sitting there with no explanation. Stay open,
      // say so; Later/Update still work.
      if (mounted) {
        setState(() => _error = context.l10n.failedToLoad);
      }
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  void _later() => Navigator.of(context).pop();

  Future<void> _startUpdate() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _progress = 0;
      _error = null;
    });
    try {
      final file = await widget.service.downloadApk(
        WebUrl(widget.info.apkUrl),
        expectedSize: widget.info.apkSize,
        expectedSha256: widget.info.apkSha256,
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
      );
      if (!mounted) return;
      setState(() => _progress = 1);
      // Bound the installer hand-off too: a hung platform call must
      // not leave the dialog busy forever (P0 RB4 isi ulang 12).
      final outcome = await widget.service
          .installApk(file)
          .timeout(
            const Duration(seconds: 30),
            onTimeout: () => ApkInstallOutcome.failed,
          );
      if (!mounted) return;
      final ok = outcome.isLaunched;
      if (ok && !widget.forced) {
        Navigator.of(context).pop(); // installer launched — close the dialog
      } else if (ok) {
        // Forced: stay blocked. The install may be cancelled in the system
        // installer; Update remains available to retry.
        setState(() {
          _busy = false;
          _progress = null;
        });
      } else {
        setState(() {
          _busy = false;
          // AY75: the permission guidance only for permission denied;
          // other outcomes are named honestly, not blamed on settings.
          _error = outcome == ApkInstallOutcome.permissionDenied
              ? context.l10n.couldnTOpenInstaller
              : context.l10n.installFailed(outcome.name);
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _progress = null;
        _error = context.l10n.downloadFailedCheckConnection;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tv = _isTv;
    return _TvDialogFocus(
      enabled: tv,
      builder: (nodes) => _buildDialog(context, tv, nodes),
    );
  }

  Widget _buildDialog(BuildContext context, bool tv, _DialogNodes nodes) {
    final notes = widget.info.notes;
    return PopScope(
      // Back must not dismiss a forced update; the optional prompt pops
      // as before.
      canPop: !widget.forced,
      child: Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.system_update_rounded,
                  color: AppColors.accent,
                  size: 26,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    widget.info.isPrerelease
                        ? context.l10n.betaUpdateAvailable
                        : context.l10n.updateAvailable,
                    style: AppText.title,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Version ${widget.info.version}',
              style: AppText.caption.copyWith(color: AppColors.accent),
            ),
            if (widget.forced) ...[
              const SizedBox(height: 8),
              Text(
                context.l10n.checkForUpdatesSubtitle,
                style: AppText.body.copyWith(
                  color: AppColors.textSecondary,
                  height: 1.4,
                ),
              ),
            ],
            const SizedBox(height: 14),
            if (notes.isNotEmpty) ...[
              Text(context.l10n.whatSNew, style: AppText.caption),
              const SizedBox(height: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: SingleChildScrollView(
                  child: HutatsuMarkdown(
                    source: notes,
                    // First-party release notes, not profile content:
                    // Kids/incognito do not hide app update info.
                    gate: HutatsuMarkdownGate.allowed,
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ],
            if (_progress != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: _progress,
                  minHeight: 6,
                  backgroundColor: AppColors.surface2,
                  color: AppColors.accent,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _progress! >= 1
                    ? context.l10n.startingInstaller
                    : context.l10n.downloadingPercent((_progress! * 100).round()),
                style: AppText.caption,
              ),
              const SizedBox(height: 8),
            ],
            if (_error != null) ...[
              Text(
                _error!,
                style: AppText.caption.copyWith(color: AppColors.accent),
              ),
              const SizedBox(height: 8),
            ],
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Wrap(
                spacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (!_busy && !widget.forced)
                    _tvButton(
                      tv: tv,
                      node: nodes.tertiary,
                      onTap: _skip,
                      child: TextButton(
                        onPressed: _skip,
                        child: Text(
                          context.l10n.skip,
                          style: AppText.button.copyWith(
                            color: AppColors.textTertiary,
                          ),
                        ),
                      ),
                    ),
                  if (!_busy && !widget.forced)
                    _tvButton(
                      tv: tv,
                      node: nodes.secondary,
                      // Later is the safe default: OK on open never installs
                      // and never skips a version for good.
                      autofocus: true,
                      onTap: _later,
                      child: TextButton(
                        onPressed: _later,
                        child: Text(
                          context.l10n.later,
                          style: AppText.button.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  _tvButton(
                    tv: tv,
                    node: nodes.primary,
                    // Forced has no Later to land on: Update takes D-pad
                    // focus so OK on open starts the only way forward.
                    autofocus: widget.forced,
                    onTap: () {
                      if (!_busy) _startUpdate();
                    },
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.accent,
                      ),
                      onPressed: _busy ? null : _startUpdate,
                      child: Text(
                        _error != null
                            ? context.l10n.retry
                            : context.l10n.update,
                        style: AppText.button.copyWith(color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

