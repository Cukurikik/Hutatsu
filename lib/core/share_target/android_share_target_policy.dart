/// PubDev13 — `receive_sharing_intent` Android: PURE adoption policy.
///
/// Hutatsu already receives Android shares through its own native
/// share target (B1: ACTION_SEND text/plain, consume-once channel,
/// strict Dart classification). This file does NOT add the package,
/// a second intent handler, or any UI. It is the closed adoption
/// contract a future wiring round must satisfy before the package
/// may replace or sit beside the native target:
///
/// * The gate is CLOSED by default: every decision is "keep the
///   native target", exactly today's behaviour.
/// * Half-on is impossible. An open gate missing the exact pin,
///   a verified licence, an offline resolve proof, a value verdict
///   over the native target, or a real-device test is a refusal
///   with a reason, never a partial activation.
/// * Two live handlers are forbidden: adopting the package while
///   the native ACTION_SEND handler stays enabled would deliver
///   every share twice, so that combination is refused whole.
/// * Payloads stay narrow: text/plain and http(s) URLs only, size
///   capped, streams/files refused unless a separate hash+consent
///   import gate is proven, credential/private-host URLs refused,
///   and share content is never logged or persisted by this seam.
/// * Identity not loaded, incognito, or opt-out refuses delivery;
///   a parked share may live in memory only, one slot, and must be
///   re-checked against the identity that finally loads.
library;

/// Why an adoption or delivery decision was refused.
enum AndroidShareTargetRefusal {
  gateClosed,
  pinNotExact,
  licenceUnverified,
  resolveUnproven,
  valueUnproven,
  deviceTestMissing,
  dualHandler,
  unsupportedMime,
  oversize,
  streamNotAllowed,
  malformed,
  credentialUrl,
  privateHostUrl,
  identityNotLoaded,
  incognito,
  optedOut,
  alreadyConsumed,
}

/// What the caller may do with an incoming share.
enum AndroidShareTargetAction {
  keepNativeTarget,
  deliverText,
  deliverUrl,
  parkInMemory,
  refuse,
}

/// Immutable adoption evidence for the package. All defaults are
/// the unproven state, so the default configuration cannot open.
class AndroidShareTargetAdoption {
  const AndroidShareTargetAdoption({
    this.gateOpen = false,
    this.pin,
    this.licenceVerified = false,
    this.resolveProvenOffline = false,
    this.valueOverNativeProven = false,
    this.deviceTestPassed = false,
    this.nativeHandlerDisabled = false,
  });

  /// The only pin this round audited; anything else is a new round.
  static const String requiredPin = '1.9.0';

  final bool gateOpen;
  final String? pin;
  final bool licenceVerified;
  final bool resolveProvenOffline;
  final bool valueOverNativeProven;
  final bool deviceTestPassed;

  /// True only when the native ACTION_SEND handler is removed or
  /// disabled in the same change that enables the package.
  final bool nativeHandlerDisabled;

  /// First refusal blocking adoption, or null when fully proven.
  AndroidShareTargetRefusal? get adoptionRefusal {
    if (!gateOpen) return AndroidShareTargetRefusal.gateClosed;
    if (pin != requiredPin) return AndroidShareTargetRefusal.pinNotExact;
    if (!licenceVerified) {
      return AndroidShareTargetRefusal.licenceUnverified;
    }
    if (!resolveProvenOffline) {
      return AndroidShareTargetRefusal.resolveUnproven;
    }
    if (!valueOverNativeProven) {
      return AndroidShareTargetRefusal.valueUnproven;
    }
    if (!deviceTestPassed) {
      return AndroidShareTargetRefusal.deviceTestMissing;
    }
    if (!nativeHandlerDisabled) {
      return AndroidShareTargetRefusal.dualHandler;
    }
    return null;
  }

  bool get adoptionAllowed => adoptionRefusal == null;
}

/// One incoming share as the package would report it. Content is
/// inspected for shape only; callers must not log [text].
class AndroidSharePayload {
  const AndroidSharePayload({
    required this.mimeType,
    this.text,
    this.hasStream = false,
    this.consumed = false,
  });

  static const int maxTextLength = 8192;
  static const int maxUrlLength = 2048;

  final String mimeType;
  final String? text;
  final bool hasStream;
  final bool consumed;
}

/// Caller context at delivery time.
class AndroidShareContext {
  const AndroidShareContext({
    this.identityLoaded = false,
    this.incognito = false,
    this.optedOut = false,
    this.fileImportGateProven = false,
  });

  final bool identityLoaded;
  final bool incognito;
  final bool optedOut;

  /// Separate hash+consent import gate for file/stream shares.
  final bool fileImportGateProven;
}

/// A decision: an action plus the refusal when refused/parked.
class AndroidShareDecision {
  const AndroidShareDecision(this.action, [this.refusal]);

  final AndroidShareTargetAction action;
  final AndroidShareTargetRefusal? refusal;
}

bool _isPrivateHost(String host) {
  final h = host.toLowerCase();
  if (h == 'localhost' || h.endsWith('.local') || h.endsWith('.lan')) {
    return true;
  }
  final parts = h.split('.');
  if (parts.length == 4 && parts.every((p) => int.tryParse(p) != null)) {
    final a = int.parse(parts[0]);
    final b = int.parse(parts[1]);
    return a == 10 ||
        a == 127 ||
        a == 0 ||
        (a == 172 && b >= 16 && b <= 31) ||
        (a == 192 && b == 168) ||
        (a == 169 && b == 254);
  }
  return h == '::1' || h.startsWith('fe80:') || h.startsWith('fc') ||
      h.startsWith('fd');
}

/// Decide one share under [adoption]. Pure and total: every input
/// yields exactly one decision, and refusal never carries content.
AndroidShareDecision decideAndroidShare({
  required AndroidShareTargetAdoption adoption,
  required AndroidSharePayload payload,
  required AndroidShareContext context,
}) {
  final blocked = adoption.adoptionRefusal;
  if (blocked != null) {
    return AndroidShareDecision(
      AndroidShareTargetAction.keepNativeTarget,
      blocked,
    );
  }
  AndroidShareDecision refuse(AndroidShareTargetRefusal r) =>
      AndroidShareDecision(AndroidShareTargetAction.refuse, r);
  if (payload.consumed) {
    return refuse(AndroidShareTargetRefusal.alreadyConsumed);
  }
  if (payload.hasStream && !context.fileImportGateProven) {
    return refuse(AndroidShareTargetRefusal.streamNotAllowed);
  }
  if (payload.mimeType != 'text/plain') {
    return refuse(AndroidShareTargetRefusal.unsupportedMime);
  }
  final text = payload.text?.trim() ?? '';
  if (text.isEmpty || text.contains('\u0000')) {
    return refuse(AndroidShareTargetRefusal.malformed);
  }
  if (text.length > AndroidSharePayload.maxTextLength) {
    return refuse(AndroidShareTargetRefusal.oversize);
  }
  if (!context.identityLoaded) {
    return const AndroidShareDecision(
      AndroidShareTargetAction.parkInMemory,
      AndroidShareTargetRefusal.identityNotLoaded,
    );
  }
  if (context.incognito) {
    return refuse(AndroidShareTargetRefusal.incognito);
  }
  if (context.optedOut) {
    return refuse(AndroidShareTargetRefusal.optedOut);
  }
  final uri = Uri.tryParse(text);
  if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
    if (text.length > AndroidSharePayload.maxUrlLength) {
      return refuse(AndroidShareTargetRefusal.oversize);
    }
    if (uri.userInfo.isNotEmpty) {
      return refuse(AndroidShareTargetRefusal.credentialUrl);
    }
    if (uri.host.isEmpty) {
      return refuse(AndroidShareTargetRefusal.malformed);
    }
    if (_isPrivateHost(uri.host)) {
      return refuse(AndroidShareTargetRefusal.privateHostUrl);
    }
    return const AndroidShareDecision(AndroidShareTargetAction.deliverUrl);
  }
  if (uri != null && uri.hasScheme && uri.scheme != 'hutatsu') {
    return refuse(AndroidShareTargetRefusal.malformed);
  }
  return const AndroidShareDecision(AndroidShareTargetAction.deliverText);
}
