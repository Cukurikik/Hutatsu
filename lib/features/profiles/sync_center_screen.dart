import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/sync/sync_engine.dart';
import '../../core/sync/sync_types.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/app_localizations.dart';

/// UX2 — Pusat Sinkronisasi (Profil > Sinkronisasi).
///
/// Honest surface over the C5 [SyncEngine]: this device's pending /
/// conflict counts, the persisted last-successful-sync time, a manual
/// sync, and explicit per-conflict resolution using the engine's
/// existing keep-local / keep-server paths. There is no device
/// registry in the app, so other devices are never listed or
/// invented: their changes only ever appear here as conflicts (or a
/// held lease), and the screen says exactly that.
///
/// Gate fail-closed: the engine gate is re-read on every build and
/// before every load/resolve. Kids, incognito, guest, unloaded
/// identity, and signed-out sessions see only a generic paused note —
/// no counts, no timestamps, no conflict existence. Conflict rows
/// never render payloads, titles, or item ids, only the collection
/// kind, which side deleted/edited, the server version, and when the
/// conflict was detected.
class SyncCenterScreen extends StatefulWidget {
  const SyncCenterScreen({super.key, this.engine});

  /// Injectable for tests; production resolves the DI singleton.
  final SyncEngine? engine;

  @override
  State<SyncCenterScreen> createState() => _SyncCenterScreenState();
}

class _SyncCenterScreenState extends State<SyncCenterScreen> {
  SyncEngine? get _engine =>
      widget.engine ??
      (sl.isRegistered<SyncEngine>() ? sl<SyncEngine>() : SyncEngine.shared);

  List<SyncConflict> _conflicts = const [];
  bool _loading = false;
  int _generation = 0;
  int _seenConflictCount = -1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  /// Loads conflicts only while the gate allows it, and re-checks the
  /// gate after the await: a profile switch or incognito toggle
  /// mid-load discards the result instead of flashing it.
  Future<void> _refresh() async {
    final engine = _engine;
    final generation = ++_generation;
    if (engine == null || engine.gateBlock != null) {
      if (mounted && _conflicts.isNotEmpty) {
        setState(() => _conflicts = const []);
      }
      return;
    }
    setState(() => _loading = true);
    final conflicts = await engine.conflicts();
    if (!mounted || generation != _generation) return;
    if (engine.gateBlock != null) {
      setState(() {
        _conflicts = const [];
        _loading = false;
      });
      return;
    }
    setState(() {
      _conflicts = conflicts;
      _loading = false;
      _seenConflictCount = engine.status.value.conflicts;
    });
  }

  Future<void> _syncNow() async {
    final engine = _engine;
    if (engine == null || engine.gateBlock != null) return;
    await engine.syncNow();
    await _refresh();
  }

  Future<void> _resolve(SyncConflict conflict, {required bool keepLocal}) async {
    final engine = _engine;
    if (engine == null || engine.gateBlock != null) return;
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(l10n.syncCenterConflictTitle, style: AppText.title),
        content: Text(
          keepLocal
              ? l10n.syncCenterConfirmKeepThis
              : l10n.syncCenterConfirmKeepOther,
          style: AppText.body,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            key: const ValueKey('sync-center-confirm-resolve'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              keepLocal
                  ? l10n.syncCenterKeepThisDevice
                  : l10n.syncCenterKeepOtherDevice,
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    // Re-gate at the moment of the tap's effect, not just render time.
    if (engine.gateBlock != null) return;
    try {
      if (keepLocal) {
        await engine.resolveConflictKeepLocal(
          conflict.collection,
          conflict.itemId,
        );
      } else {
        await engine.resolveConflictKeepServer(
          conflict.collection,
          conflict.itemId,
        );
      }
    } on SyncException {
      // Gate/validation refusal: the conflict stays; refresh shows it.
    }
    await _refresh();
  }

  static String _formatMs(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} '
        '${two(d.hour)}:${two(d.minute)}';
  }

  String _pausedText(AppLocalizations l10n, SyncGateBlock block) =>
      switch (block) {
        SyncGateBlock.incognito => l10n.syncCenterPausedIncognito,
        SyncGateBlock.guest => l10n.syncCenterPausedGuest,
        SyncGateBlock.identityNotLoaded => l10n.syncCenterPausedIdentity,
        SyncGateBlock.signInRequired => l10n.syncCenterPausedSignIn,
      };

  /// Collection kind only — never the item id or payload, which can
  /// carry titles/source URLs.
  String _collectionLabel(AppLocalizations l10n, String collection) =>
      switch (collection) {
        'mylist' => l10n.myList,
        'history' => l10n.history,
        'reading_history' => l10n.syncCollectionReadingHistory,
        'viewer_profiles' => l10n.settingsProfiles,
        'categories' => l10n.categories,
        'series_groups' => l10n.syncCollectionSeriesGroups,
        'subscriptions' => l10n.syncCollectionSubscriptions,
        'notifications' => l10n.notifications,
        'backups' => l10n.syncCollectionBackup,
        _ => l10n.libraryLabel,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final engine = _engine;
    final profileRevision = sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>().revision
        : null;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        foregroundColor: AppColors.textPrimary,
        title: Text(l10n.syncCenterTitle, style: AppText.title),
      ),
      body: AnimatedBuilder(
        animation: Listenable.merge([
          IncognitoMode.notifier,
          if (engine != null) engine.status,
          ?profileRevision,
        ]),
        builder: (context, _) {
          if (engine == null) {
            return _note(l10n.syncCenterUnavailable);
          }
          final block = engine.gateBlock;
          if (block != null) {
            // Nothing about the previous mode's sync state renders:
            // no counts, timestamps, or conflict existence.
            return _note(_pausedText(l10n, block));
          }
          final status = engine.status.value;
          if (status.conflicts != _seenConflictCount && !_loading) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _refresh();
            });
          }
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 40),
                children: [
                  _card(
                    title: l10n.syncCenterThisDevice,
                    children: [
                      Text(
                        status.lastSyncAtMs == null
                            ? l10n.syncCenterLastSyncNever
                            : l10n.syncCenterLastSync(
                                _formatMs(status.lastSyncAtMs!),
                              ),
                        key: const ValueKey('sync-center-last-sync'),
                        style: AppText.body,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        status.pending == 0 && status.conflicts == 0
                            ? l10n.syncCenterUpToDate
                            : '${l10n.syncCenterPending(status.pending)} · '
                                  '${l10n.syncCenterConflicts(status.conflicts)}',
                        key: const ValueKey('sync-center-counts'),
                        style: AppText.caption,
                      ),
                      if (status.lastErrorCode == 'lease_held') ...[
                        const SizedBox(height: 6),
                        Text(
                          l10n.syncCenterLeaseHeld,
                          style: AppText.caption.copyWith(
                            color: AppColors.warning,
                          ),
                        ),
                      ] else if (status.lastErrorCode != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          l10n.syncCenterErrorGeneric,
                          style: AppText.caption.copyWith(
                            color: AppColors.warning,
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        key: const ValueKey('sync-center-sync-now'),
                        onPressed: status.running ? null : _syncNow,
                        icon: status.running
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.sync_rounded, size: 18),
                        label: Text(
                          status.running
                              ? l10n.syncCenterSyncing
                              : l10n.syncCenterSyncNow,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _card(
                    title: l10n.syncCenterOtherDevices,
                    children: [
                      Text(
                        l10n.syncCenterOtherDevicesBody,
                        style: AppText.body,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _card(
                    title: l10n.syncCenterConflicts(status.conflicts),
                    children: [
                      if (_loading)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: CircularProgressIndicator(),
                        )
                      else if (_conflicts.isEmpty)
                        Text(l10n.syncCenterNoConflicts, style: AppText.body)
                      else
                        for (final conflict in _conflicts)
                          _conflictRow(l10n, conflict),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _note(String text) => Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.sync_disabled_rounded,
            size: 40,
            color: AppColors.textTertiary,
          ),
          const SizedBox(height: 14),
          Text(
            text,
            key: const ValueKey('sync-center-paused'),
            textAlign: TextAlign.center,
            style: AppText.body,
          ),
        ],
      ),
    ),
  );

  Widget _card({required String title, required List<Widget> children}) =>
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.hairline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: AppText.title.copyWith(fontSize: 17)),
            const SizedBox(height: 10),
            ...children,
          ],
        ),
      );

  Widget _conflictRow(AppLocalizations l10n, SyncConflict conflict) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _collectionLabel(l10n, conflict.collection),
          style: AppText.button,
        ),
        const SizedBox(height: 4),
        Text(l10n.syncCenterConflictBody, style: AppText.caption),
        const SizedBox(height: 4),
        Text(
          '${l10n.syncCenterThisDevice}: '
          '${conflict.localDeleted ? l10n.syncCenterDeleted : l10n.syncCenterEdited}'
          ' · ${l10n.syncCenterOtherDevices}: '
          '${conflict.serverDeleted ? l10n.syncCenterDeleted : l10n.syncCenterServerVersion(conflict.serverVersion)}'
          ' · ${l10n.syncCenterDetected(_formatMs(conflict.detectedAtMs))}',
          style: AppText.caption,
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            OutlinedButton(
              key: ValueKey(
                'sync-center-keep-this-${conflict.collection}-${conflict.detectedAtMs}-${conflict.serverSeq}',
              ),
              onPressed: () => _resolve(conflict, keepLocal: true),
              child: Text(l10n.syncCenterKeepThisDevice),
            ),
            OutlinedButton(
              key: ValueKey(
                'sync-center-keep-other-${conflict.collection}-${conflict.detectedAtMs}-${conflict.serverSeq}',
              ),
              onPressed: () => _resolve(conflict, keepLocal: false),
              child: Text(l10n.syncCenterKeepOtherDevice),
            ),
          ],
        ),
      ],
    ),
  );
}
