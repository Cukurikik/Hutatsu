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
  const TorrentSettingsScreen({super.key});

  @override
  State<TorrentSettingsScreen> createState() => _TorrentSettingsScreenState();
}

class _TorrentSettingsScreenState extends State<TorrentSettingsScreen> {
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
                onChanged: (v) async {
                  await sl<TorrentPrefs>().setAllowMobileData(v);
                  if (mounted) setState(() {});
                },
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
                onChanged: (v) async {
                  if (v) {
                    // Turning peer-to-peer on always goes
                    // through the warning; declining leaves it
                    // off and records nothing.
                    final isTv =
                        sl.isRegistered<AppMode>() && sl<AppMode>().isTv;
                    await showTorrentPrivacyDialog(context, isTv: isTv);
                  } else {
                    await sl<TorrentPrivacy>().setConsented(false);
                    // Revoking consent stops the active stream
                    // AND every active download now, not at the
                    // next start (ronde 58 review HIGH 2):
                    // downloads park as paused and cannot revive
                    // at the next launch or on resume until the
                    // profile consents again and the user resumes.
                    await sl<TorrentService>().clearCache();
                    if (sl.isRegistered<DownloadManager>()) {
                      await sl<DownloadManager>().pauseAllTorrents(
                        reason: 'revoke',
                      );
                    } else if (sl.isRegistered<TorrentDownloadService>()) {
                      await sl<TorrentDownloadService>().pauseAll(
                        reason: 'revoke',
                      );
                    }
                  }
                  if (mounted) setState(() {});
                },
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
                onTap: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  final cleared = context.l10n.torrentCacheCleared;
                  await sl<TorrentService>().clearCache();
                  messenger.showSnackBar(
                    SnackBar(content: Text(cleared)),
                  );
                },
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
