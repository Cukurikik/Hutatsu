import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/announce/announcement.dart';
import '../../core/announce/announcement_service.dart';
import '../../core/app_mode.dart';
import '../../core/di/injector.dart';
import '../../core/network/public_https_url.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_alert_dialog.dart' show TvFocusClaim;
import '../../core/tv/tv_list_focusable.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Fetch the announcements feed and, if something new arrived, pop the newest
/// one as a bottom sheet over the running UI. [context] must be a live widget
/// context under the app Navigator (call it from a home screen's post-frame).
/// Marks only the announcement actually shown as seen afterwards
/// (AY21, stamped for the active profile); fresh arrivals that
/// were not displayed stay unseen in the Notifications inbox.
/// Fire-and-forget; never throws in normal use.
Future<void> maybeShowAnnouncement(BuildContext context) async {
  final fresh = await sl<AnnouncementService>().check();
  if (fresh.isEmpty) return;
  EntityId? shownId;
  if (context.mounted) {
    shownId = fresh.first.id;
    await showAnnouncementSheet(context, fresh.first);
  }
  final store = sl<AnnouncementStore>();
  for (final id in announcementsSeenAfterSheet(fresh, shownId)) {
    await store.markSeen(id, profileId: _activeProfileId());
  }
}

/// Show a single announcement as a modal bottom sheet.
/// [actionLauncherOverride] is a test seam for opening the action link.
Future<void> showAnnouncementSheet(
  BuildContext context,
  Announcement a, {
  Future<bool> Function(Uri uri)? actionLauncherOverride,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.surface,
    isScrollControlled: true,
    useRootNavigator: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _AnnouncementSheet(
      a: a,
      actionLauncherOverride: actionLauncherOverride,
    ),
  );
}

class _AnnouncementSheet extends StatefulWidget {
  const _AnnouncementSheet({required this.a, this.actionLauncherOverride});

  final Announcement a;
  final Future<bool> Function(Uri uri)? actionLauncherOverride;

  @override
  State<_AnnouncementSheet> createState() => _AnnouncementSheetState();
}

class _AnnouncementSheetState extends State<_AnnouncementSheet> {
  final FocusNode _gotItNode = FocusNode(debugLabel: 'announcement-got-it');

  Announcement get a => widget.a;

  @override
  void dispose() {
    _gotItNode.dispose();
    super.dispose();
  }

  (IconData, Color) get _badge => switch (a.type) {
    'warning' => (Icons.warning_amber_rounded, const Color(0xFFF2B01E)),
    'update' => (Icons.system_update_rounded, AppColors.accent),
    _ => (Icons.campaign_rounded, AppColors.accent),
  };

  bool _opening = false;

  /// True only when the action link actually opened. A throw or a
  /// false from the platform is a failure the user must see, never
  /// an unhandled async error behind a sheet that already popped.
  Future<bool> _openAction() async {
    final url = a.actionUrl;
    if (url == null) return false;
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    try {
      final override = widget.actionLauncherOverride;
      if (override != null) return await override(uri);
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        return true;
      }
      return await launchUrl(uri, mode: LaunchMode.platformDefault);
    } catch (_) {
      return false;
    }
  }

  Future<void> _onActionTap() async {
    if (_opening) return;
    setState(() => _opening = true);
    final opened = await _openAction();
    if (!mounted) return;
    if (opened) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _opening = false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
      SnackBar(content: Text(context.l10n.failedToLoad)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final (icon, tint) = _badge;
    final isTv = sl<AppMode>().isTv;
    final sheet = SafeArea(
      top: false,
      child: ConstrainedBox(
        // Cap the height so a long message scrolls instead of overflowing —
        // important on TV (short landscape) where the body can be many lines.
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Grab handle.
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 18),
                  decoration: BoxDecoration(
                    color: AppColors.hairline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              // Header + body scroll together; the buttons stay pinned below.
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              color: tint.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(icon, color: tint, size: 24),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  a.title,
                                  style: AppText.headline.copyWith(
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (a.date != null && a.date!.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(a.date!, style: AppText.caption),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                      // Payload/feed-chosen image: only a public
                      // https URL is ever fetched for display, so
                      // a stored private/loopback/metadata image
                      // (old push row, restored backup) is never
                      // requested by this device.
                      if (a.imageUrl != null &&
                          a.imageUrl!.isNotEmpty &&
                          isPublicHttpsUrl(
                            Uri.tryParse(a.imageUrl!) ?? Uri(),
                          )) ...[
                        const SizedBox(height: 16),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.network(
                            a.imageUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                      ],
                      if (a.body.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Text(
                          a.body,
                          style: AppText.body.copyWith(
                            color: AppColors.textSecondary,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (a.actionLabel != null && a.actionUrl != null) ...[
                    // The feed caps actionLabel at 80 chars; a long
                    // label must shrink, never overflow the row.
                    Flexible(child: _sheetButton(
                      context,
                      label: a.actionLabel!,
                      filled: false,
                      autofocus: false,
                      isTv: isTv,
                      onTap: _onActionTap,
                    )),
                    const SizedBox(width: 12),
                  ],
                  _sheetButton(
                    context,
                    label: context.l10n.gotIt,
                    filled: true,
                    // On TV give the primary button initial focus so OK dismisses.
                    autofocus: isTv,
                    focusNode: _gotItNode,
                    isTv: isTv,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (!isTv) return sheet;
    // Home behind the sheet can mount autofocused rows late; keep the D-pad
    // here so "Got it" stays reachable.
    return TvFocusClaim(targets: [_gotItNode], child: sheet);
  }

  Widget _sheetButton(
    BuildContext context, {
    required String label,
    required bool filled,
    required bool autofocus,
    required bool isTv,
    required VoidCallback onTap,
    FocusNode? focusNode,
  }) {
    final button = filled
        ? FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: Colors.white,
            ),
            onPressed: onTap,
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          )
        : OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.textPrimary,
              side: BorderSide(color: AppColors.hairline),
            ),
            onPressed: onTap,
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          );
    if (!isTv) return button;
    // On TV the D-pad drives focus; TvFocusable handles OK-key activation.
    // ExcludeFocus: one D-pad stop per button, always the one with the ring.
    return TvListFocusable(
      autofocus: autofocus,
      focusNode: focusNode,
      onTap: onTap,
      child: ExcludeFocus(child: button),
    );
  }
}


/// Active data profile id for the per-profile seen stamp, or null
/// (system/global seen) when no profile store is registered yet.
String? _activeProfileId() {
  if (!sl.isRegistered<ViewerProfileStore>()) return null;
  final store = sl<ViewerProfileStore>();
  if (!store.isLoadedForCurrentUser) return null;
  final id = store.dataProfileId.value;
  return id.isEmpty ? null : id;
}
