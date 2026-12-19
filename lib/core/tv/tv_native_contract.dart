/// Native channel contract for TV capabilities / Watch Next
/// (Audit Skills C8).
///
/// HONEST STATE: no native handler implements this channel yet.
/// This file is the contract the Android (Leanback) side must
/// implement, plus the Dart client whose fallback is truthful
/// about that: a missing handler, a platform error or a malformed
/// reply all yield [TvCapabilities.unknown] and a failed publish,
/// never a claimed success. The physical-TV gate (real Leanback
/// launcher, real display-mode switch, real receiver) is what
/// turns this contract into a feature; until then the planner and
/// payload builder simply never see a positive capability and
/// nothing switches, passes through or publishes.
///
/// Contract (channel `hutatsu/tv`, version 1):
/// - `getCapabilities` -> Map with keys `isTv` (bool),
///   `refreshRatesHz` (`List<num>`), `hdrFormats` (`List<String>` of
///   TvHdrFormat names), `passthroughCodecs` (`List<String>` of
///   TvAudioCodec names), `watchNextSupported` (bool). Absent keys
///   mean unreported; the native side must omit, never guess.
/// - `publishWatchNext` {version: 1, entries: [WatchNextEntry
///   maps]} -> bool true only when the launcher row was actually
///   written. An empty entries list means "clear the row".
/// - `clearWatchNext` -> bool, same honesty rule.
/// - `publishLauncherChannel` {version: 1, plan: LauncherChannelPlan
///   map} -> bool, same honesty rule. A plan whose action is
///   `clear` removes every program from the channel. The
///   `getCapabilities` map may also carry
///   `launcherChannelSupported` (bool); absent means unreported.
library;

import 'package:flutter/services.dart';

import 'launcher_channel_plan.dart';
import 'tv_capabilities.dart';
import 'watch_next_payload.dart';

const String kTvChannelName = 'hutatsu/tv';
const int kTvContractVersion = 1;

typedef TvChannelInvoker =
    Future<Object?> Function(String method, Object? arguments);

class TvNativeClient {
  TvNativeClient({TvChannelInvoker? invoker})
    : _invoker = invoker ?? _defaultInvoke;

  final TvChannelInvoker _invoker;

  static const MethodChannel _channel = MethodChannel(kTvChannelName);

  static Future<Object?> _defaultInvoke(String method, Object? arguments) =>
      _channel.invokeMethod<Object?>(method, arguments);

  /// Probes native capabilities. Any failure — no handler, error,
  /// garbage reply — is [TvCapabilities.unknown], so every
  /// downstream decision fails closed.
  Future<TvCapabilities> probeCapabilities() async {
    try {
      final raw = await _invoker('getCapabilities', null);
      return TvCapabilities.fromNativeMap(raw);
    } catch (_) {
      return TvCapabilities.unknown;
    }
  }

  /// Publishes [entries] (empty clears the row). Returns true only
  /// on a positive native acknowledgement; a missing handler is a
  /// plain false, not a silent success.
  Future<bool> publishWatchNext(List<WatchNextEntry> entries) async {
    try {
      final raw = await _invoker('publishWatchNext', {
        'version': kTvContractVersion,
        'entries': [for (final entry in entries) entry.toNativeMap()],
      });
      return raw == true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> clearWatchNext() async {
    try {
      final raw = await _invoker('clearWatchNext', null);
      return raw == true;
    } catch (_) {
      return false;
    }
  }

  /// Publishes (or, for a clear plan, empties) the launcher
  /// preview channel. Same honesty rule as Watch Next: only a
  /// positive native acknowledgement counts, and a missing
  /// handler is a plain false.
  Future<bool> publishLauncherChannel(LauncherChannelPlan plan) async {
    try {
      final raw = await _invoker('publishLauncherChannel', {
        'version': kTvContractVersion,
        'plan': plan.toNativeMap(),
      });
      return raw == true;
    } catch (_) {
      return false;
    }
  }
}
