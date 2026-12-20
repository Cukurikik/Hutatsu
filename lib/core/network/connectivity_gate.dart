import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

/// Honest, fail-safe connectivity gate for non-critical network work
/// (audit-skills B2). The pinned connectivity_plus dependency was never
/// imported before this round, so every catalogue refresh started a
/// fetch even with the radio off and burned its full timeout before
/// the existing offline home could show.
///
/// Semantics, deliberately narrow:
/// - [ConnectivityVerdict.noTransport] is the ONLY verdict that blocks
///   starting a new fetch. It means the platform reported no network
///   transport at all — never a claim about real internet reachability.
/// - [ConnectivityVerdict.transportPresent] means a transport exists
///   (Wi-Fi, mobile, ethernet, VPN, satellite, other). It is NOT proof
///   of internet: a captive portal or blackholed Wi-Fi still reports a
///   transport, and the fetch's own failure handling stays in charge.
/// - [ConnectivityVerdict.unknown] covers plugin errors, timeouts and
///   unsupported platforms, and FAILS OPEN: a broken probe must never
///   lock the app out of its own catalogue.
///
/// The gate never retries by itself and never logs. Since audit R12
/// its [ConnectivityGate.changes] stream feeds the sync trigger, so
/// a transport that returns flushes the sync queue (debounced, and
/// still behind the incognito/guest/lease gates in core/sync).
/// Kids/incognito/identity/NSFW gates live elsewhere and are untouched.
enum ConnectivityVerdict { transportPresent, noTransport, unknown }

/// One probe of the platform transport list, mapped to a verdict.
/// Injectable so tests drive the gate without a platform channel.
typedef ConnectivityProbe = Future<ConnectivityVerdict> Function();

/// Maps a platform transport list to a verdict. Only `none` / empty
/// blocks: bluetooth counts as a transport because Bluetooth tethering
/// is a real (if rare) internet path, and locking that user out would
/// break fail-safe — a mere headset only costs one fetch attempt that
/// the existing failure handling already covers, exactly as before
/// this gate existed.
ConnectivityVerdict verdictForTransports(List<ConnectivityResult> results) {
  for (final result in results) {
    if (result != ConnectivityResult.none) {
      return ConnectivityVerdict.transportPresent;
    }
  }
  return ConnectivityVerdict.noTransport;
}

class ConnectivityGate {
  ConnectivityGate({
    required ConnectivityProbe probe,
    Stream<ConnectivityVerdict>? changes,
    this.probeTimeout = const Duration(seconds: 1),
  }) : _probe = probe,
       _changes = changes;

  /// Production gate over connectivity_plus. Constructing [Connectivity]
  /// touches no platform channel; only the probe call does, and any
  /// failure there (missing plugin, platform error) fails open.
  factory ConnectivityGate.production() {
    final connectivity = Connectivity();
    return ConnectivityGate(
      probe: () async =>
          verdictForTransports(await connectivity.checkConnectivity()),
      changes: connectivity.onConnectivityChanged.map(verdictForTransports),
    );
  }

  final ConnectivityProbe _probe;
  final Stream<ConnectivityVerdict>? _changes;

  /// Verdict changes as the platform reports them (audit R12: the
  /// sync trigger listens here for transport returning). Empty when
  /// no stream was wired (probe-only gates in tests/callers that
  /// never trigger work); subscribing touches the platform channel
  /// only in the production gate.
  Stream<ConnectivityVerdict> get changes =>
      _changes ?? const Stream<ConnectivityVerdict>.empty();

  /// A probe that cannot answer quickly must not delay a refresh:
  /// past this bound the verdict is [ConnectivityVerdict.unknown].
  final Duration probeTimeout;

  /// The current verdict; never throws. Errors and timeouts are
  /// [ConnectivityVerdict.unknown] (fail-open), never "offline".
  Future<ConnectivityVerdict> verdict() async {
    try {
      return await _probe().timeout(probeTimeout);
    } catch (_) {
      return ConnectivityVerdict.unknown;
    }
  }

  /// True unless the platform positively reported no transport.
  /// Callers use this to skip STARTING non-critical fetches; work
  /// already in flight is never cancelled by the gate.
  Future<bool> shouldStartNetworkFetch() async =>
      await verdict() != ConnectivityVerdict.noTransport;
}
