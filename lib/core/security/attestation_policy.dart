import 'package:hutatsu/core/app_check/app_check_monitor.dart';

/// Play Integrity / App Attest enforcement seam (Audit Skills C7).
///
/// What already exists and stays: Firebase App Check in monitor mode
/// ([AppCheckMonitor]) — Android release builds attest with Play
/// Integrity, iOS release builds with App Attest (DeviceCheck
/// fallback), debug builds with debug providers, tvOS/web-without-key
/// honestly unsupported. Nothing is gated on it.
///
/// This policy is the seam a future enforcement step must go through,
/// and it is deliberately fail-closed about *claiming* protection:
/// enforcement is only ever eligible when every gate below is proven,
/// and today none of the distribution/server gates are, so the answer
/// is always monitor-only with the blocking reasons named. No live
/// attestation verdict is invented here — this file never sees a token.
///
/// Gates (Paket 5 / distribution, recorded honestly):
/// * Android release signing keystore + Play Console integrity
///   configuration do not exist yet (Paket 5). Play Integrity verdicts
///   for a debug-signed or directly-distributed APK cannot prove a
///   genuine Play install; enforcing on them would lock out the
///   direct-APK users the owner may still choose to serve.
/// * Direct APK distribution (if chosen over Play Store) makes Play
///   Integrity enforcement the wrong tool for Android entirely.
/// * App Attest needs the Apple team/App ID entitlement plus a server
///   endpoint that validates attestations/assertions; neither exists.
/// * Any enforcement needs a server verification endpoint (Supabase
///   Edge Function / Worker) decoding tokens server-side; the client
///   must never be the verdict authority.
enum DistributionChannel { playStore, directApk, appStore, unknown }

enum AttestationGate {
  /// Release signing / store configuration not in place (Paket 5).
  paket5Signing,

  /// Direct APK: Play Integrity cannot prove a Play install.
  directApkDistribution,

  /// No server endpoint validates attestation tokens yet.
  serverVerification,

  /// Apple team/App ID entitlement for App Attest not in place.
  appleEntitlement,

  /// Platform/build cannot attest (tvOS, web without key, debug).
  providerUnsupported,

  /// Monitor has not produced an active attestation in this process.
  monitorNotActive,

  /// Distribution channel not proven for this install.
  distributionUnknown,
}

class AttestationDecision {
  const AttestationDecision({required this.blockingGates});

  final Set<AttestationGate> blockingGates;

  /// Enforcement may only be considered with zero blocking gates.
  /// Even then the server verdict decides per request; this is an
  /// eligibility check, never a pass.
  bool get enforcementEligible => blockingGates.isEmpty;

  /// Today this is always true: monitor-only, app never gated.
  bool get monitorOnly => !enforcementEligible;
}

abstract final class AttestationPolicy {
  /// Evaluates enforcement eligibility from proven facts only.
  /// Every input defaults to the unproven state, so forgetting a gate
  /// blocks enforcement instead of allowing it (fail-closed).
  static AttestationDecision evaluate({
    required AppCheckProviderKind provider,
    required AppCheckStatus monitorStatus,
    DistributionChannel distribution = DistributionChannel.unknown,
    bool releaseSigningConfigured = false,
    bool serverVerificationConfigured = false,
    bool appleEntitlementConfigured = false,
  }) {
    final gates = <AttestationGate>{};
    final isAndroidProvider =
        provider == AppCheckProviderKind.playIntegrity ||
        provider == AppCheckProviderKind.androidDebug;
    final isAppleProvider =
        provider == AppCheckProviderKind.appAttestWithDeviceCheckFallback ||
        provider == AppCheckProviderKind.appleDebug;

    if (provider == AppCheckProviderKind.unsupported ||
        provider == AppCheckProviderKind.androidDebug ||
        provider == AppCheckProviderKind.appleDebug ||
        provider == AppCheckProviderKind.webRecaptcha) {
      gates.add(AttestationGate.providerUnsupported);
    }
    if (monitorStatus != AppCheckStatus.active) {
      gates.add(AttestationGate.monitorNotActive);
    }
    if (!serverVerificationConfigured) {
      gates.add(AttestationGate.serverVerification);
    }
    if (distribution == DistributionChannel.unknown) {
      gates.add(AttestationGate.distributionUnknown);
    }
    if (isAndroidProvider) {
      if (!releaseSigningConfigured) {
        gates.add(AttestationGate.paket5Signing);
      }
      if (distribution == DistributionChannel.directApk) {
        gates.add(AttestationGate.directApkDistribution);
      }
      if (distribution == DistributionChannel.appStore) {
        gates.add(AttestationGate.distributionUnknown);
      }
    }
    if (isAppleProvider) {
      if (!appleEntitlementConfigured) {
        gates.add(AttestationGate.appleEntitlement);
      }
      if (distribution == DistributionChannel.playStore ||
          distribution == DistributionChannel.directApk) {
        gates.add(AttestationGate.distributionUnknown);
      }
    }
    return AttestationDecision(blockingGates: gates);
  }

  /// The decision for the app as shipped today: provider/status read
  /// from the live monitor, every distribution/server gate unproven.
  /// Always monitor-only until Paket 5 and a server verifier exist.
  static AttestationDecision current() => evaluate(
    provider: AppCheckMonitor.providerKind,
    monitorStatus: AppCheckMonitor.status,
  );
}
