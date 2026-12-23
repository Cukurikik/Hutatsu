import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../core/supabase/supabase_service.dart';
import '../../core/sync/sync_collection_prefs.dart';
import '../../core/sync/sync_engine.dart';
import '../../core/sync/sync_types.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/settings_widgets.dart';

/// Per-collection sync opt-in/opt-out (B3 UI) with an explicit
/// delete-from-server action.
///
/// Semantics shown to the user, matching the engine exactly:
/// - On (default): the collection syncs as it always has.
/// - Off: this device stops sending changes for the collection.
///   Data already on the server stays there, and changes from
///   other devices can still arrive.
/// - Delete from server: tombstones every known item of the
///   collection and turns sync off for it. Other devices lose the
///   data; this device may drop its local copy on the next pull
///   for collections where the cloud is the membership truth.
///
/// Strings are hardcoded English like neighbouring account rows
/// ('Signed in', 'Pair a TV'); l10n keys are a separate ronde.
class SyncCollectionsScreen extends StatefulWidget {
  const SyncCollectionsScreen({
    super.key,
    this.prefs,
    this.engine,
    this.userId,
    this.actionTimeout = const Duration(seconds: 30),
  });

  /// Deadline for a toggle/delete round-trip. A hung prefs/engine
  /// layer must not leave the collection busy (switch + delete dead)
  /// forever; seam so tests prove the timeout path. The confirm
  /// dialog is user wait and is not cut.
  final Duration actionTimeout;

  /// Injectable for tests; production resolves from DI.
  final SyncCollectionPrefs? prefs;
  final SyncEngine? engine;
  final String? userId;

  static const title = 'Sync collections';

  @override
  State<SyncCollectionsScreen> createState() => _SyncCollectionsScreenState();
}

class _SyncCollectionsScreenState extends State<SyncCollectionsScreen> {
  late final SyncCollectionPrefs _prefs =
      widget.prefs ?? SyncCollectionPrefs.hive();
  SyncEngine? get _engine =>
      widget.engine ??
      (sl.isRegistered<SyncEngine>() ? sl<SyncEngine>() : SyncEngine.shared);
  String? get _userId =>
      widget.userId ??
      (sl.isRegistered<SupabaseService>()
          ? sl<SupabaseService>().currentUserId()
          : null);

  final Set<String> _busy = {};

  static const _icons = <String, IconData>{
    'mylist': Icons.bookmark_outline_rounded,
    'history': Icons.history_rounded,
    'reading_history': Icons.menu_book_outlined,
    'categories': Icons.category_outlined,
    'series_groups': Icons.collections_bookmark_outlined,
    'subscriptions': Icons.subscriptions_outlined,
    'notifications': Icons.notifications_outlined,
  };

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _toggle(String collection, bool enabled) async {
    final userId = _userId;
    if (userId == null || _busy.contains(collection)) return;
    setState(() => _busy.add(collection));
    try {
      await _toggleInner(userId, collection, enabled)
          .timeout(widget.actionTimeout);
    } catch (_) {
      _snack('Could not change sync for ${syncCollectionLabel(collection)}.');
    } finally {
      if (mounted) setState(() => _busy.remove(collection));
    }
  }

  Future<void> _toggleInner(
    String userId,
    String collection,
    bool enabled,
  ) async {
      await _prefs.setEnabled(userId, collection, enabled: enabled);
      if (!enabled) {
        final dropped =
            await _engine?.purgeQueuedCollection(collection) ?? 0;
        _snack(
          dropped > 0
              ? '${syncCollectionLabel(collection)} sync off. '
                    '$dropped unsent change(s) dropped; server data kept.'
              : '${syncCollectionLabel(collection)} sync off. '
                    'Server data kept until you delete it.',
        );
      } else {
        _snack('${syncCollectionLabel(collection)} sync on.');
        final engine = _engine;
        if (engine != null) unawaited(engine.syncNow());
      }
  }

  Future<void> _deleteFromServer(String collection) async {
    final userId = _userId;
    final engine = _engine;
    if (userId == null || engine == null || _busy.contains(collection)) {
      return;
    }
    final label = syncCollectionLabel(collection);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete $label from server?'),
        content: Text(
          'Every $label item stored for this account will be '
          'deleted from the server and sync for $label will turn '
          'off on this device. Other devices will lose this data, '
          'and this device may drop its local copy on the next '
          'sync. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete from server'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy.add(collection));
    try {
      await _deleteInner(userId, collection, engine, label)
          .timeout(widget.actionTimeout);
    } on SyncException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('Could not delete $label from the server.');
    } finally {
      if (mounted) setState(() => _busy.remove(collection));
    }
  }

  Future<void> _deleteInner(
    String userId,
    String collection,
    SyncEngine engine,
    String label,
  ) async {
      // Opt out first so nothing new is sent while tombstones go
      // out; the delete flow itself bypasses the opt-out.
      await _prefs.setEnabled(userId, collection, enabled: false);
      final outcome = await engine.deleteCollectionFromServer(collection);
      final result = outcome.result;
      if (result.errorCode != null || result.pending > 0) {
        _snack(
          '${outcome.tombstoned} $label item(s) queued for server '
          'deletion; they will finish when sync can run.',
        );
      } else {
        _snack(
          outcome.tombstoned == 0
              ? 'No $label data was stored on the server.'
              : '$label deleted from server '
                    '(${outcome.tombstoned} item(s)).',
        );
      }
  }

  @override
  Widget build(BuildContext context) {
    final userId = _userId;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: settingsAppBar(SyncCollectionsScreen.title),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(0, 12, 0, 36),
        children: [
          if (userId == null)
            const SettingsCard(
              radius: 26,
              children: [
                SettingsTile(
                  icon: Icons.cloud_off_outlined,
                  title: 'Sign in to manage sync',
                  subtitle:
                      'Collection sync choices belong to your account.',
                  subtitleMaxLines: 2,
                ),
              ],
            )
          else ...[
            const SettingsCard(
              radius: 26,
              children: [
                SettingsTile(
                  icon: Icons.cloud_sync_outlined,
                  iconAccent: true,
                  title: 'Choose what syncs',
                  subtitle:
                      'Turning a collection off stops this device '
                      'sending its changes. Data already on the '
                      'server stays until you delete it below.',
                  subtitleMaxLines: 3,
                ),
              ],
            ),
            const SizedBox(height: 16),
            SettingsCard(
              radius: 26,
              children: [
                for (final collection in kUserSyncCollections)
                  _row(userId, collection),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _row(String userId, String collection) {
    final enabled = _prefs.isEnabled(userId, collection);
    final busy = _busy.contains(collection);
    final label = syncCollectionLabel(collection);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SettingsTile(
          icon: _icons[collection] ?? Icons.cloud_outlined,
          title: label,
          subtitle: enabled
              ? 'Syncing to your account'
              : 'Off on this device; server data kept',
          subtitleMaxLines: 2,
          semanticLabel: '$label sync ${enabled ? 'on' : 'off'}',
          trailing: Switch(
            value: enabled,
            onChanged: busy ? null : (v) => _toggle(collection, v),
          ),
          onTap: busy ? null : () => _toggle(collection, !enabled),
        ),
        SettingsTile(
          icon: Icons.delete_outline_rounded,
          title: 'Delete $label from server',
          subtitle: 'Remove stored data and turn sync off',
          subtitleMaxLines: 2,
          destructive: true,
          trailing: busy
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const SizedBox.shrink(),
          onTap: busy ? null : () => _deleteFromServer(collection),
        ),
      ],
    );
  }
}
