import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../core/torrent/torrent_privacy.dart';
import '../../core/tv/tv_alert_dialog.dart';
import '../../l10n/l10n.dart';

/// The P2P privacy warning. Shown before the first peer
/// contact for a profile (from the Hayase screen when an
/// extension is switched on, and from Settings › Torrents).
/// The safe choice is the default focus; declining — or
/// dismissing the dialog any other way — records nothing and
/// torrents stay off for the profile. Returns true only when
/// consent was recorded.
Future<bool> showTorrentPrivacyDialog(
  BuildContext context, {
  required bool isTv,
}) async {
  final l10n = context.l10n;
  final accepted = await showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (dialog) => isTv
        ? TvAlertDialog(
            title: l10n.torrentPrivacyTitle,
            body: Text(l10n.torrentPrivacyBody),
            actions: [
              TvAlertAction(
                label: l10n.torrentPrivacyDecline,
                autofocus: true,
                onTap: () => Navigator.of(dialog).pop(false),
              ),
              TvAlertAction(
                label: l10n.torrentPrivacyAllow,
                primary: true,
                onTap: () => Navigator.of(dialog).pop(true),
              ),
            ],
          )
        : AlertDialog(
            title: Text(l10n.torrentPrivacyTitle),
            content: Text(l10n.torrentPrivacyBody),
            actions: [
              TextButton(
                autofocus: true,
                onPressed: () => Navigator.of(dialog).pop(false),
                child: Text(l10n.torrentPrivacyDecline),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialog).pop(true),
                child: Text(l10n.torrentPrivacyAllow),
              ),
            ],
          ),
  );
  if (accepted != true) return false;
  await sl<TorrentPrivacy>().setConsented(true);
  return true;
}
