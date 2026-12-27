// Part of Home: launch-time source-update check.
part of 'home_screen.dart';

extension _HomeSourceUpdates on _HomeViewState {
  /// Best-effort, non-blocking check for CloudStream source updates on launch.
  /// READ-ONLY (re-fetches catalogs, downloads nothing); posts a notification
  /// when updates exist and the user left that toggle on. Deferred a few seconds
  /// so it never competes with first content load, and fully guarded so it can
  /// NEVER affect startup or playback.
  Future<void> _checkSourceUpdates() async {
    final prefs = sl<PlaybackPrefs>();
    // Ronde 55: with the auto-update toggle OFF, boot fetches
    // NOTHING. The old path checked CloudStream + Aniyomi repos
    // on every launch (no throttle) just to post an "updates
    // available" notification; that network traffic now happens
    // only behind the owner's explicit auto-update opt-in, at
    // most once a day, and only for repos carrying installed
    // extensions of the active profile.
    if (!prefs.autoUpdateExtensions) return;
    await Future<void>.delayed(const Duration(seconds: 4));
    if (!mounted || !prefs.autoUpdateExtensions) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    const dayMs = 24 * 60 * 60 * 1000;
    if (now - prefs.lastExtensionUpdateMs < dayMs) return;
    // Throttle is written BEFORE the run so a crash mid-run
    // cannot turn into a fetch loop on every boot.
    await prefs.setLastExtensionUpdateMs(now);
    final updated = await ExtensionAutoUpdater.run(
      shouldContinue: () => prefs.autoUpdateExtensions,
    );
    // UX4: the outcome also lands in the notification inbox, so
    // it can be found after the tray message is swiped away.
    // Deferred trust confirmations are recorded too — they need
    // a decision in Sources. Gated inside InboxLog.
    if (sl.isRegistered<InboxLog>()) {
      await sl<InboxLog>().recordExtensionsUpdated(
        eventKey: 'auto-update|$now',
        updated: updated,
        deferred: ExtensionAutoUpdater.deferredTrustCount,
      );
    }
    if (!mounted) return;
    if (updated > 0) {
      final title = context.l10n.extensionsUpdated;
      await NotificationService.instance.showMessage(
        id: EntityNumericId(779100),
        title: title,
        body:
            '$updated extension${updated == 1 ? '' : 's'} updated to the latest version.',
      );
    }
  }
}
