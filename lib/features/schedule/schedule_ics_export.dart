import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/di/injector.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/schedule/airing_ics_export.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';
import 'schedule_cubit.dart';

/// The one calendar-export action behind both Schedule screens (phone
/// header button and TV header pill), so the fail-closed gate can never
/// drift between them.
///
/// Gate, resolved live at build and again at tap time: identity not
/// loaded, a Kids profile, or incognito each block the whole export
/// (nothing is written). A missing profile store means identity is not
/// loaded, which blocks exporting instead of guessing. Only episodes of
/// followed titles are exported; the airing feed is already adult-free
/// at parse time, and [buildAiringIcs] still drops adult rows unless
/// the 18+ catalogue toggle is on.
class ScheduleIcsExport {
  /// Creates the action; the overrides are test seams, null in
  /// production (live profile store / incognito switch / 18+ toggle).
  const ScheduleIcsExport({
    this.onExportIcs,
    this.identityLoadedOverride,
    this.isKidsOverride,
    this.incognitoOverride,
    this.allowAdultOverride,
  });

  /// Test seam: receives the built .ics text instead of the OS share
  /// sheet. Null in production.
  final void Function(String ics)? onExportIcs;

  /// Test seams for the fail-closed gate; null resolves live.
  final bool? identityLoadedOverride;
  final bool? isKidsOverride;
  final bool? incognitoOverride;
  final bool? allowAdultOverride;

  /// The gate is live: toggling incognito or switching to a Kids
  /// profile while a Schedule screen is open closes exporting at once,
  /// so screens listen and rebuild their button's dimmed state.
  void addGateListener(VoidCallback listener) {
    IncognitoMode.notifier.addListener(listener);
    if (sl.isRegistered<ViewerProfileStore>()) {
      sl<ViewerProfileStore>().active.addListener(listener);
      sl<ViewerProfileStore>().identityRevision.addListener(listener);
    }
  }

  /// Removes a listener added with [addGateListener].
  void removeGateListener(VoidCallback listener) {
    IncognitoMode.notifier.removeListener(listener);
    if (sl.isRegistered<ViewerProfileStore>()) {
      sl<ViewerProfileStore>().active.removeListener(listener);
      sl<ViewerProfileStore>().identityRevision.removeListener(listener);
    }
  }

  ViewerProfileStore? get _store =>
      sl.isRegistered<ViewerProfileStore>() ? sl<ViewerProfileStore>() : null;

  bool get _identityLoaded =>
      identityLoadedOverride ?? (_store?.isLoadedForCurrentUser ?? false);

  bool get _isKids => isKidsOverride ?? (_store?.activeProfile.isKids ?? true);

  bool get _incognito => incognitoOverride ?? IncognitoMode.on;

  /// The full outcome, with the built .ics when the gate is open.
  AiringIcsOutcome outcome(ScheduleState state) {
    final isKids = _isKids;
    return buildAiringIcs(
      events: [
        for (final entry in state.airingAll)
          if (state.followed.matches(entry))
            IcsAiringEvent(
              title: entry.title,
              episode: entry.episode,
              airsAt: entry.airsAtLocal,
            ),
      ],
      identityLoaded: _identityLoaded,
      isKids: isKids,
      incognito: _incognito,
      allowAdult:
          allowAdultOverride ??
          (!isKids &&
              sl.isRegistered<PlaybackPrefs>() &&
              sl<PlaybackPrefs>().adultMetadata),
      nowUtc: DateTime.now().toUtc(),
    );
  }

  /// Cheap gate check for a button's dimmed state only; the full
  /// outcome (with the built .ics) is resolved at tap time in [run],
  /// so rebuilds never build a calendar nobody asked for.
  bool gateClosed(ScheduleState state) {
    if (!_identityLoaded || _isKids || _incognito) return true;
    return !state.airingAll.any(state.followed.matches);
  }

  /// Exports, re-resolving the gate at tap time: a gate that closed
  /// after build (Kids switch, incognito on, identity reload) must not
  /// export. A blocked or empty attempt writes nothing and says so.
  ///
  /// Sharing goes through the same OS share sheet as the phone screen.
  /// On TV that sheet may have no target app at all, so a share that
  /// comes back unavailable — or throws — is reported honestly instead
  /// of looking like it worked. A dismissed sheet is the viewer's own
  /// choice and stays silent. [tvStyle] picks the floating snackbar
  /// the other TV screens use.
  Future<void> run(
    BuildContext context,
    ScheduleState state, {
    bool tvStyle = false,
  }) async {
    final result = outcome(state);
    final ics = result.ics;
    if (ics == null) {
      if (!context.mounted) return;
      _snack(
        context,
        result.block == AiringIcsBlock.empty
            ? context.l10n.scheduleExportEmpty
            : context.l10n.scheduleExportBlocked,
        tvStyle: tvStyle,
      );
      return;
    }
    final onExport = onExportIcs;
    if (onExport != null) {
      onExport(ics);
      return;
    }
    try {
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/hutatsu-airing.ics');
      await file.writeAsString(ics);
      if (!context.mounted) return;
      final share = await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'text/calendar')],
          subject: context.l10n.scheduleExportIcs,
        ),
      );
      if (share.status == ShareResultStatus.unavailable &&
          context.mounted) {
        _snack(context, context.l10n.scheduleExportFailed, tvStyle: tvStyle);
      }
    } on Object {
      if (context.mounted) {
        _snack(context, context.l10n.scheduleExportFailed, tvStyle: tvStyle);
      }
    }
  }

  void _snack(BuildContext context, String message, {required bool tvStyle}) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        tvStyle
            ? SnackBar(
                content: Text(
                  message,
                  style: AppText.caption.copyWith(color: Colors.white),
                ),
                backgroundColor: AppColors.surface2,
                behavior: SnackBarBehavior.floating,
                duration: const Duration(seconds: 2),
              )
            : SnackBar(content: Text(message)),
      );
  }
}
