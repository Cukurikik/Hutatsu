import 'dart:convert';

import 'package:flutter/services.dart';

import '../background/background_refresh_gate.dart';
import '../platform/platform_info.dart';
import 'subscription_store.dart';

/// Mirrors CloudStream (`cs:`) subscriptions to the native side, which runs the
/// periodic background "new episode" worker (CloudStream's own design — a native
/// WorkManager job re-runs `PluginHost.load()`). JS sources can't run in that
/// native worker, so they're checked on app launch (Dart) instead.
/// Android-only; a no-op elsewhere.
///
/// Privacy gate (pub.dev background_fetch round): the mirror is
/// filtered through [backgroundRefreshMirror] with a live gate the
/// injector installs via [gateProvider]. Kids, incognito and an
/// unloaded identity mirror NOTHING — the empty list disarms the
/// native periodic worker and clears the titles it held — and an
/// NSFW-flagged source is mirrored only behind the adult toggle.
/// Before this gate the worker stayed armed with real titles
/// across profile switches. With no provider installed (early
/// boot, tests) the mirror fails closed for the same reason: an
/// unproven identity must never arm background fetching.
class CsNotify {
  CsNotify._();

  static const MethodChannel _ch = MethodChannel('hutatsu/cloudstream');

  /// Test seam: the native channel itself, so tests mock the
  /// real channel without repeating the legacy protocol literal.
  static MethodChannel get channelForTest => _ch;

  /// Live gate snapshot, installed by the injector once the
  /// profile/prefs/provider stores exist. Read on every sync so a
  /// profile switch, incognito flip or toggle change is honoured
  /// by the next sync — the injector also re-syncs on those
  /// changes so a hold disarms the worker immediately instead of
  /// at the next subscription edit.
  static BackgroundRefreshGate Function()? gateProvider;

  /// Signature of the last payload actually sent native, so the
  /// injector's re-sync listeners (profile, incognito, toggle,
  /// provider loads) stay cheap: an unchanged mirror is not
  /// re-merged. Reset when a send fails so the next sync retries
  /// instead of believing native holds a mirror it never got.
  static String? _lastSentSignature;

  /// Test seam: forget the dedupe signature between cases.
  static void resetMirrorSignatureForTest() => _lastSentSignature = null;

  static BackgroundRefreshGate? _gate() {
    try {
      return gateProvider?.call();
    } catch (_) {
      // A gate that cannot be read is not a gate that passed.
      return null;
    }
  }

  /// Push the gate-filtered CS subscriptions to native (merged there so the
  /// worker's advanced counts survive) and (re)schedule / cancel the periodic
  /// worker. An empty filtered list cancels the worker and clears
  /// the native mirror.
  static Future<void> sync(
    List<Subscription> all, {
    PlatformInfo? platform,
  }) async {
    if (!((platform ?? PlatformInfo.system()).isAndroid)) return;
    final gate = _gate();
    final allowed = gate == null
        ? const <Subscription>[]
        : backgroundRefreshMirror(all, gate);
    final cs = allowed
        .map(
          (s) => {
            'apiName': s.sourceId.substring(3),
            'url': s.url,
            'title': s.title,
            'lastCount': s.lastCount,
          },
        )
        .toList();
    // Exact payload, lastCount included: a joined apiName|url|title
    // string let a provider title containing a newline/pipe collide
    // two different mirrors into one signature (the new mirror never
    // reached native), and ignoring lastCount deduped a count-only
    // advance away, leaving the native baseline stale.
    final signature = jsonEncode(cs);
    if (signature == _lastSentSignature) return;
    try {
      await _ch.invokeMethod('syncSubscriptions', {'subs': cs});
      _lastSentSignature = signature;
    } catch (_) {
      _lastSentSignature = null;
    }
  }

  /// The alerts the native worker raised since the app last looked, as JSON
  /// (`[{apiName, url, title, episode, at}]`), and clears that queue. Null off
  /// Android or when there is nothing.
  static Future<String?> takePendingAlerts({
    PlatformInfo? platform,
  }) async {
    if (!((platform ?? PlatformInfo.system()).isAndroid)) return null;
    try {
      return await _ch.invokeMethod<String>('takePendingEpisodeAlerts');
    } catch (_) {
      return null;
    }
  }

  /// Run the CS background check once, now (warm host if the app is alive).
  /// Held under the same gate as the mirror: a one-time check is
  /// still background fetching of mirrored titles, so Kids /
  /// incognito / unloaded identity must not enqueue it either.
  static Future<void> checkNow({PlatformInfo? platform}) async {
    if (!((platform ?? PlatformInfo.system()).isAndroid)) return;
    final gate = _gate();
    if (gate == null ||
        backgroundRefreshHold(gate) != BackgroundRefreshHold.none) {
      return;
    }
    try {
      await _ch.invokeMethod('checkSubscriptionsNow');
    } catch (_) {}
  }
}
