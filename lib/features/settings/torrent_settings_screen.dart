import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../core/app_mode.dart';
import '../../core/torrent/torrent_prefs.dart';
import '../../core/torrent/torrent_privacy.dart';
import '../../core/download/download_manager.dart';
import '../../core/torrent/torrent_download_service.dart';
import '../../core/torrent/torrent_service.dart';
import '../sources/hayase_privacy_dialog.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';
import '../../core/ui/settings_widgets.dart';

/// Per-torrent behavior settings — currently just the mobile-data gate that
/// defaults off (Wi-Fi only) to protect users from unintended data usage.
class TorrentSettingsScreen extends StatefulWidget {
  const TorrentSettingsScreen({
    super.key,
    this.actionTimeout = const Duration(seconds: 30),
  });

  /// Deadline for prefs/privacy/cache actions. A hung layer must
  /// not leave a switch dead with no explanation; seam so tests
  /// prove the timeout path. The consent dialog itself is user
  /// time and is deliberately outside this deadline.
  final Duration actionTimeout;

  @override
  State<TorrentSettingsScreen> createState() => _TorrentSettingsScreenState();
}

class _TorrentSettingsScreenState extends State<TorrentSettingsScreen> {
  bool _busy = false;

  /// Runs one action under the deadline with busy state. Throw or
  /// hang shows an honest error and re-enables the screen for
  /// retry instead of an unhandled error or silent dead control.
  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action().timeout(widget.actionTimeout);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.somethingWentWrong)),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _togglePrivacy(bool v) async {
    if (_busy) return;
    if (v) {
      // Turning peer-to-peer on always goes through the warning;
      // declining leaves it off and records nothing. Dialog wait
      // is user time, not bounded by the action deadline.
      final isTv =
          sl.isRegistered<AppMode>() && sl<AppMode>().isTv;
      try {
        await showTorrentPrivacyDialog(context, isTv: isTv);
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(context.l10n.somethingWentWrong)),
          );
        }
      }
      if (mounted) setState(() {});
      return;
    }
    await _run(() async {
      await sl<TorrentPrivacy>().setConsented(false);
      // Revoking consent stops the active stream AND every active
      // download now, not at the next start (ronde 58 review
      // HIGH 2): downloads park as paused and cannot revive at
      // the next launch or on resume until the profile consents
      // again and the user resumes.
      await sl<TorrentService>().clearCache();
      if (sl.isRegistered<DownloadManager>()) {
        await sl<DownloadManager>().pauseAllTorrents(reason: 'revoke');
      } else if (sl.isRegistered<TorrentDownloadService>()) {
        await sl<TorrentDownloadService>().pauseAll(reason: 'revoke');
      }
    });
  }

  Future<void> _clearCache() async {
    final messenger = ScaffoldMessenger.of(context);
    final cleared = context.l10n.torrentCacheCleared;
    var done = false;
    await _run(() async {
      await sl<TorrentService>().clearCache();
      done = true;
    });
    // Claim cleared only when the clear actually finished.
    if (done) {
      messenger.showSnackBar(SnackBar(content: Text(cleared)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: settingsAppBar(context.l10n.torrents),
      body: ListView(
        padding: const EdgeInsets.only(top: 4, bottom: 28),
        children: [
          SettingsSectionLabel(context.l10n.dataSection),
          SettingsCard(
            children: [
              SwitchListTile.adaptive(
                value: sl<TorrentPrefs>().allowMobileData,
                onChanged: _busy
                    ? null
                    : (v) => _run(
                        () => sl<TorrentPrefs>().setAllowMobileData(v),
                      ),
                activeTrackColor: AppColors.accent,
                activeThumbColor: AppColors.textPrimary,
                inactiveTrackColor: AppColors.surface2,
                inactiveThumbColor: AppColors.textSecondary,
                contentPadding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                secondary: const Icon(
                  Icons.signal_cellular_alt_rounded,
                  color: AppColors.textSecondary,
                  size: 22,
                ),
                title: Text(
                  context.l10n.useMobileDataForTorrents,
                  style: AppText.headline.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w500,
                    fontSize: 15,
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
            child: Text(
              context.l10n.torrentsOffWifiBlurb,
              style: AppText.caption,
            ),
          ),
          SettingsSectionLabel(context.l10n.torrentPrivacyTitle),
          SettingsCard(
            children: [
              SwitchListTile.adaptive(
                value: sl<TorrentPrivacy>().consented,
                onChanged: _busy ? null : _togglePrivacy,
                activeTrackColor: AppColors.accent,
                activeThumbColor: AppColors.textPrimary,
                inactiveTrackColor: AppColors.surface2,
                inactiveThumbColor: AppColors.textSecondary,
                contentPadding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                secondary: const Icon(
                  Icons.swap_horiz_rounded,
                  color: AppColors.textSecondary,
                  size: 22,
                ),
                title: Text(
                  sl<TorrentPrivacy>().consented
                      ? context.l10n.torrentPrivacyAllowed
                      : context.l10n.torrentPrivacyOff,
                  style: AppText.headline.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w500,
                    fontSize: 15,
                  ),
                ),
              ),
              ListTile(
                contentPadding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                leading: const Icon(
                  Icons.cleaning_services_rounded,
                  color: AppColors.textSecondary,
                  size: 22,
                ),
                title: Text(
                  context.l10n.torrentClearCache,
                  style: AppText.headline.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w500,
                    fontSize: 15,
                  ),
                ),
                onTap: _busy ? null : _clearCache,
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
            child: Text(
              context.l10n.torrentPrivacyBody,
              style: AppText.caption,
            ),
          ),
        ],
      ),
    );
  }
}
