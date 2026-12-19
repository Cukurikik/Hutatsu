import 'dart:async';

import '../models/media_item.dart';
import 'spotlight_index.dart';

/// Apple Handoff for the Detail page currently on screen (UX22).
///
/// Live Activity (download/player) and the Spotlight library index
/// already shipped in earlier rounds; the missing iOS surface was
/// Handoff: the title being browsed on this device offered on the
/// viewer's other Apple device, opening the same Detail page there.
///
/// A Handoff banner prints the activity title on another device's
/// Lock Screen / Dock, outside this app and outside the active
/// profile's controls, so it is gated exactly like Spotlight
/// ([spotlightItemAllowed] is reused, not re-implemented): adult /
/// NSFW items never publish, Kids only proven-safe, and incognito,
/// an unloaded identity, the user's Spotlight opt-out (the same
/// "show my titles outside the app" switch), or a non-iOS platform
/// publishes nothing and clears any activity already current.
/// The payload is the existing `hutatsu://open?…` deep link only —
/// no cover, no source name, no progress — and the receiving side
/// parks it in the same pending-intent slot as a Spotlight tap, so
/// Dart re-gates it under the receiving profile before opening.

/// NSUserActivity type; must match Info.plist NSUserActivityTypes
/// and the Swift bridge.
const String handoffActivityType = 'com.hutatsu.app.open-item';

/// userInfo key carrying the deep link across devices.
const String handoffDeepLinkKey = 'hutatsu.deepLink';

/// One Handoff activity, ready for the native bridge.
class HandoffPayload {
  const HandoffPayload({required this.title, required this.deepLink});

  final String title;

  /// `hutatsu://open?…` deep link; re-gated on the other device.
  final String deepLink;

  Map<String, Object?> toMap() => {
    'activityType': handoffActivityType,
    'title': title,
    'deepLink': deepLink,
  };

  String get signature => '$deepLink|$title';
}

/// Builds the payload for [item], or null when the gate refuses.
/// [detailIsAdult] is the loaded Detail's own adult flag: the list
/// copy may look clean while the Detail proves adult, and that
/// proof vetoes publication (same rule as the sync handoff).
HandoffPayload? buildHandoffPayload(
  MediaItem item, {
  required SpotlightGate gate,
  bool detailIsAdult = false,
}) {
  if (detailIsAdult) return null;
  if (!spotlightItemAllowed(item, gate)) return null;
  return HandoffPayload(
    title: item.title.trim(),
    deepLink: spotlightDeepLink(item),
  );
}

/// Keeps the current NSUserActivity in step with the Detail page.
///
/// Sends are serialized and generation-guarded like the Spotlight
/// service: a publish that started under the previous identity can
/// never land after the clear that identity change triggered.
/// Publishing the same payload twice is a no-op; publishing a
/// refused item clears instead of leaving the previous title
/// current on the other device.
class HandoffActivityService {
  HandoffActivityService({
    required Future<void> Function(HandoffPayload? payload) sender,
    required SpotlightGate Function() gate,
  }) : _sender = sender,
       _gate = gate;

  /// Null payload = resign/clear the current activity.
  final Future<void> Function(HandoffPayload? payload) _sender;
  final SpotlightGate Function() _gate;

  int _generation = 0;
  Future<void> _chain = Future.value();
  String? _lastSignature;

  /// The Detail page for [item] is on screen. Refused items clear.
  void publish(MediaItem item, {bool detailIsAdult = false}) {
    if (!_gate().supported) return;
    final payload = buildHandoffPayload(
      item,
      gate: _gate(),
      detailIsAdult: detailIsAdult,
    );
    if (payload == null) {
      unawaited(clearNow());
      return;
    }
    if (payload.signature == _lastSignature) return;
    _lastSignature = payload.signature;
    _enqueue(payload);
  }

  /// Immediate clear (incognito on, profile/account transition,
  /// opt-out, Detail closed onto a refused title).
  Future<void> clearNow() {
    if (!_gate().supported) return Future.value();
    _generation++;
    _lastSignature = null;
    return _enqueue(null);
  }

  Future<void> _enqueue(HandoffPayload? payload) {
    final gen = _generation;
    _chain = _chain.then((_) async {
      if (gen != _generation && payload != null) return;
      try {
        await _sender(payload);
      } catch (_) {
        // Handoff is a nicety; never surface a native failure.
        // Forget the signature so the next publish retries.
        _lastSignature = null;
      }
    });
    return _chain;
  }
}
