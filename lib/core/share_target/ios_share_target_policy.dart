/// PubDev14 — `receive_sharing_intent` iOS: PURE adoption policy.
///
/// Hutatsu already ships its own Share Extension (R75:
/// `ios/ShareExtension`, App Group inbox, gated classification in
/// Dart). This file does NOT add the package, a second extension,
/// or any UI. It is the closed adoption contract a future wiring
/// round must satisfy before the package may replace or sit beside
/// the native extension:
///
/// * The gate is CLOSED by default: every decision is "keep the
///   native Share Extension", exactly today's behaviour.
/// * Half-on is impossible. An open gate missing the exact pin
///   (same pin as the Android round), a verified licence, an
///   offline resolve proof, a value verdict over the native
///   extension, the owner-provisioned App Group, or a real-device
///   iOS test is a refusal with a reason, never partial activation.
/// * Two live extensions are forbidden: adopting the package while
///   the native Share Extension stays embedded would show two
///   "share to Hutatsu" targets, so that combination is refused.
/// * The extension stays dumb and offline: it may only park a
///   capped text/URL payload in the App Group inbox for the main
///   app to classify. No network fetch, no credentials or tokens
///   in the shared container, no content in logs, consume-once.
/// * Identity not loaded in the main app parks in memory only;
///   incognito or opt-out refuses delivery, and a parked share is
///   re-checked against the identity that finally loads.
library;

/// Why an adoption or delivery decision was refused.
enum IosShareTargetRefusal {
  gateClosed,
  pinNotExact,
  licenceUnverified,
  resolveUnproven,
  valueUnproven,
  appGroupUnprovisioned,
  deviceTestMissing,
  dualExtension,
  unsupportedAttachment,
  oversize,
  malformed,
  credentialUrl,
  privateHostUrl,
  networkInExtension,
  identityNotLoaded,
  incognito,
  optedOut,
  alreadyConsumed,
}

/// What the caller may do with a shared item.
enum IosShareTargetAction {
  keepNativeExtension,
  parkInAppGroupInbox,
  deliverText,
  deliverUrl,
  parkInMemory,
  refuse,
}

/// Immutable adoption evidence. All defaults are the unproven
/// state, so the default configuration cannot open.
class IosShareTargetAdoption {
  const IosShareTargetAdoption({
    this.gateOpen = false,
    this.pin,
    this.licenceVerified = false,
    this.resolveProvenOffline = false,
    this.valueOverNativeProven = false,
    this.appGroupProvisionedByOwner = false,
    this.deviceTestPassed = false,
    this.nativeExtensionRemoved = false,
  });

  /// Same exact pin as the Android round (PubDev13); a different
  /// pin per platform is a new round, not a silent drift.
  static const String requiredPin = '1.9.0';

  final bool gateOpen;
  final String? pin;
  final bool licenceVerified;
  final bool resolveProvenOffline;
  final bool valueOverNativeProven;

  /// App Group + entitlements are owner-provisioned in the Apple
  /// developer account; code alone can never prove this.
  final bool appGroupProvisionedByOwner;
  final bool deviceTestPassed;

  /// True only when the native Share Extension target is removed
  /// in the same change that enables the package.
  final bool nativeExtensionRemoved;

  /// First refusal blocking adoption, or null when fully proven.
  IosShareTargetRefusal? get adoptionRefusal {
    if (!gateOpen) return IosShareTargetRefusal.gateClosed;
    if (pin != requiredPin) return IosShareTargetRefusal.pinNotExact;
    if (!licenceVerified) return IosShareTargetRefusal.licenceUnverified;
    if (!resolveProvenOffline) {
      return IosShareTargetRefusal.resolveUnproven;
    }
    if (!valueOverNativeProven) {
      return IosShareTargetRefusal.valueUnproven;
    }
    if (!appGroupProvisionedByOwner) {
      return IosShareTargetRefusal.appGroupUnprovisioned;
    }
    if (!deviceTestPassed) return IosShareTargetRefusal.deviceTestMissing;
    if (!nativeExtensionRemoved) {
      return IosShareTargetRefusal.dualExtension;
    }
    return null;
  }

  bool get adoptionAllowed => adoptionRefusal == null;
}

/// Attachment kinds the extension activation rule may declare.
/// Closed on purpose: images/files/movies are not share-target
/// input until a separate hash+consent import gate exists.
enum IosShareAttachment { text, url, image, file, movie }

/// One item handed from the extension to the main app. Content is
/// inspected for shape only; callers must not log [text].
class IosSharePayload {
  const IosSharePayload({
    required this.attachment,
    this.text,
    this.consumed = false,
    this.extensionFetchedNetwork = false,
  });

  /// Extension memory is tightly capped by iOS; the inbox payload
  /// stays far below it and oversize is refused whole, not cut.
  static const int maxTextLength = 8192;
  static const int maxUrlLength = 2048;

  final IosShareAttachment attachment;
  final String? text;
  final bool consumed;

  /// True if the extension itself fetched anything over the
  /// network; that payload is tainted and always refused.
  final bool extensionFetchedNetwork;
}

/// Main-app context at delivery time.
class IosShareContext {
  const IosShareContext({
    this.identityLoaded = false,
    this.incognito = false,
    this.optedOut = false,
  });

  final bool identityLoaded;
  final bool incognito;
  final bool optedOut;
}

/// A decision: an action plus the refusal when refused/parked.
class IosShareDecision {
  const IosShareDecision(this.action, [this.refusal]);

  final IosShareTargetAction action;
  final IosShareTargetRefusal? refusal;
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
  return h == '::1' || h.startsWith('fe80:');
}

/// Decide one shared item under [adoption]. Pure and total: every
/// input yields exactly one decision, refusal carries no content.
IosShareDecision decideIosShare({
  required IosShareTargetAdoption adoption,
  required IosSharePayload payload,
  required IosShareContext context,
}) {
  final blocked = adoption.adoptionRefusal;
  if (blocked != null) {
    return IosShareDecision(
      IosShareTargetAction.keepNativeExtension,
      blocked,
    );
  }
  IosShareDecision refuse(IosShareTargetRefusal r) =>
      IosShareDecision(IosShareTargetAction.refuse, r);
  if (payload.consumed) {
    return refuse(IosShareTargetRefusal.alreadyConsumed);
  }
  if (payload.extensionFetchedNetwork) {
    return refuse(IosShareTargetRefusal.networkInExtension);
  }
  if (payload.attachment != IosShareAttachment.text &&
      payload.attachment != IosShareAttachment.url) {
    return refuse(IosShareTargetRefusal.unsupportedAttachment);
  }
  final text = payload.text?.trim() ?? '';
  if (text.isEmpty || text.contains('\u0000')) {
    return refuse(IosShareTargetRefusal.malformed);
  }
  if (text.length > IosSharePayload.maxTextLength) {
    return refuse(IosShareTargetRefusal.oversize);
  }
  if (!context.identityLoaded) {
    return const IosShareDecision(
      IosShareTargetAction.parkInMemory,
      IosShareTargetRefusal.identityNotLoaded,
    );
  }
  if (context.incognito) return refuse(IosShareTargetRefusal.incognito);
  if (context.optedOut) return refuse(IosShareTargetRefusal.optedOut);
  final uri = Uri.tryParse(text);
  if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
    if (text.length > IosSharePayload.maxUrlLength) {
      return refuse(IosShareTargetRefusal.oversize);
    }
    if (uri.userInfo.isNotEmpty) {
      return refuse(IosShareTargetRefusal.credentialUrl);
    }
    if (uri.host.isEmpty) return refuse(IosShareTargetRefusal.malformed);
    if (_isPrivateHost(uri.host)) {
      return refuse(IosShareTargetRefusal.privateHostUrl);
    }
    return const IosShareDecision(IosShareTargetAction.deliverUrl);
  }
  if (payload.attachment == IosShareAttachment.url) {
    return refuse(IosShareTargetRefusal.malformed);
  }
  if (uri != null && uri.hasScheme && uri.scheme != 'hutatsu') {
    return refuse(IosShareTargetRefusal.malformed);
  }
  return const IosShareDecision(IosShareTargetAction.deliverText);
}
