import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../core/download/download_prefs.dart';
import '../../core/download/metered_download_policy.dart';
import '../../core/download/smart_download_service.dart';
import '../../l10n/l10n.dart';
import '../companion/apple_companion.dart';

/// Manual-start metered gate (B8). Reads the active profile's policy and
/// the detailed network, then:
/// * allow verdict -> true, no dialog;
/// * warn / deferWifi -> one explicit dialog; "Download anyway" is the
///   override, anything else starts nothing;
/// * blocked -> false.
///
/// Automatic (smart) downloads never come through here — they defer in
/// the planner/executor and must never pop a dialog or override.
/// [networkOverride]/[policyOverride] exist for tests.
Future<bool> confirmMeteredDownload(
  BuildContext context, {
  bool gateBlocked = false,
  DownloadNetwork? networkOverride,
  MeteredPolicy? policyOverride,
}) async {
  final policy = policyOverride ??
      (sl.isRegistered<DownloadPrefs>()
          ? sl<DownloadPrefs>().meteredPolicy
          : MeteredPolicy.warn);
  final network = networkOverride ??
      await PlatformNetworkGate(appleChannel: AppleCompanion.native)
          .detailed();
  final verdict = decideDownloadStart(
    policy: policy,
    network: network,
    automatic: false,
    gateBlocked: gateBlocked,
  );
  switch (verdict) {
    case DownloadStartVerdict.allow:
      return true;
    case DownloadStartVerdict.blocked:
    case DownloadStartVerdict.deferOffline:
      return false;
    case DownloadStartVerdict.warn:
    case DownloadStartVerdict.deferWifi:
      if (!context.mounted) return false;
      final l10n = context.l10n;
      final body = switch (network) {
        DownloadNetwork.roaming => l10n.roamingWarnBody,
        DownloadNetwork.offline => l10n.offlineWarnBody,
        _ => l10n.meteredWarnBody,
      };
      final ok = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(l10n.meteredWarnTitle),
          content: Text(body),
          actions: [
            TextButton(
              key: const ValueKey('metered-wait-wifi'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(
                verdict == DownloadStartVerdict.deferWifi
                    ? l10n.meteredWaitWifi
                    : l10n.cancel,
              ),
            ),
            TextButton(
              key: const ValueKey('metered-download-anyway'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.meteredDownloadAnyway),
            ),
          ],
        ),
      );
      return ok ?? false;
  }
}
