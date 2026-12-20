/// PubDev22 `media_cast_dlna` adoption foundation (pure policy, no
/// dependency).
///
/// The package is NOT added, no SSDP discovery runs, and no cast surface
/// is wired by this file. DLNA is only a complement for TVs without
/// Chromecast; the existing cast controller/proxy stays the production
/// path. Adoption stays closed until a later round supplies every proof
/// below: an exact pin that resolves on the project baseline, its
/// licence re-verified for that pin, the universal 4-ABI APK proven
/// unharmed, discovery reviewed, and a real non-Cast TV proven on a
/// device. Until then every decision falls back to Chromecast when
/// available, otherwise local playback — a title is never sent to a
/// LAN device because an unproven package was preferred.
///
/// DLNA discovery is hostile-input territory: any device on the LAN can
/// answer SSDP. Candidates and descriptions are therefore validated
/// fail-closed here — LAN-only locations, same-origin control URLs
/// (anti-SSRF), no XML entities (anti-XXE), strict caps — and rejected
/// whole rather than repaired. Nothing here logs or persists a title,
/// device name, or URL; decisions carry only closed reason codes.
library;

/// Longest SSDP LOCATION / control URL accepted.
const int dlnaMaxUrlLength = 512;

/// Longest friendly device name kept for display.
const int dlnaMaxFriendlyNameLength = 64;

/// Largest device-description document accepted, in characters.
const int dlnaMaxDescriptionLength = 256 * 1024;

/// Most discovered renderers kept at once; a LAN answering with more is
/// treated as noise/hostile and the excess is dropped, never queued.
const int dlnaMaxDevices = 32;

/// SSDP CACHE-CONTROL max-age bounds, in seconds. Outside this range a
/// candidate is not trusted to describe its own freshness.
const int dlnaMinMaxAgeSeconds = 60;
const int dlnaMaxMaxAgeSeconds = 86400;

enum DlnaCastRoute { dlna, chromecastFallback, localFallback }

enum DlnaDecisionReason {
  adopted,
  gateClosed,
  pinMissing,
  resolveUnproven,
  licenceUnverified,
  abiUnproven,
  discoveryUnreviewed,
  deviceTestUnproven,
  identityNotLoaded,
  incognito,
  notOptedIn,
  invalidCandidate,
  staleCandidate,
  invalidDescription,
  unsupportedMediaType,
  subtitleUnsupported,
  invalidPosition,
}

/// Proofs a later adoption round must supply. All default to unproven
/// and no pin candidate exists in the queue yet, so the default policy
/// can never select DLNA.
class MediaCastDlnaAdoptionGate {
  const MediaCastDlnaAdoptionGate({
    this.pinnedVersion,
    this.resolveProven = false,
    this.licenceVerified = false,
    this.abiUniversalProven = false,
    this.discoveryReviewed = false,
    this.deviceTestProven = false,
  });

  /// Exact pin proven to resolve on Flutter 3.44.7 / Dart 3.12.2.
  /// Null (the queue state today) blocks adoption outright; a caret or
  /// range is not an exact pin and also blocks.
  final String? pinnedVersion;
  final bool resolveProven;
  final bool licenceVerified;

  /// The package (and any native code it drags in) proven not to break
  /// the universal 4-ABI APK.
  final bool abiUniversalProven;
  final bool discoveryReviewed;

  /// A real non-Cast TV proven end to end. Server-green is not
  /// device-green.
  final bool deviceTestProven;

  static final RegExp _exactPin = RegExp(r'^\d+\.\d+\.\d+$');

  /// First unmet proof, or null when adoption may proceed.
  DlnaDecisionReason? get blocker {
    final pin = pinnedVersion;
    if (pin == null || !_exactPin.hasMatch(pin)) {
      return DlnaDecisionReason.pinMissing;
    }
    if (!resolveProven) return DlnaDecisionReason.resolveUnproven;
    if (!licenceVerified) return DlnaDecisionReason.licenceUnverified;
    if (!abiUniversalProven) return DlnaDecisionReason.abiUnproven;
    if (!discoveryReviewed) {
      return DlnaDecisionReason.discoveryUnreviewed;
    }
    if (!deviceTestProven) return DlnaDecisionReason.deviceTestUnproven;
    return null;
  }

  bool get isOpen => blocker == null;
}

bool _hasUnsafeText(String value) {
  for (final unit in value.codeUnits) {
    if (unit < 0x20 || unit == 0x7f) return true;
    // Bidi overrides / isolates and zero-width characters have no place
    // in a device name or header a user is asked to trust.
    if (unit >= 0x202a && unit <= 0x202e) return true;
    if (unit >= 0x2066 && unit <= 0x2069) return true;
    if (unit == 0x200b || unit == 0xfeff) return true;
  }
  return false;
}

/// Strict dotted-quad parse: decimal octets, no leading zeros (the
/// classic octal/hex alias trick), each 0–255. Null when not an IPv4
/// literal at all.
List<int>? _parseIpv4(String host) {
  final parts = host.split('.');
  if (parts.length != 4) return null;
  final octets = <int>[];
  for (final part in parts) {
    if (part.isEmpty || part.length > 3) return null;
    if (part.length > 1 && part.startsWith('0')) return null;
    final value = int.tryParse(part);
    if (value == null || value < 0 || value > 255) return null;
    if (part.codeUnits.any((u) => u < 0x30 || u > 0x39)) return null;
    octets.add(value);
  }
  return octets;
}

/// Whether [host] is a private LAN address a renderer may live at:
/// RFC1918 IPv4 or an mDNS `.local` name. Loopback, link-local,
/// multicast, public addresses, and bare hostnames are all refused —
/// discovery must never be aimed off the LAN or at this device itself.
bool dlnaHostIsLan(String host) {
  final lower = host.toLowerCase();
  if (lower.endsWith('.local')) {
    final label = lower.substring(0, lower.length - '.local'.length);
    return label.isNotEmpty &&
        !label.contains('.') &&
        RegExp(r'^[a-z0-9-]+$').hasMatch(label) &&
        !label.startsWith('-') &&
        !label.endsWith('-');
  }
  final octets = _parseIpv4(host);
  if (octets == null) return false;
  final a = octets[0];
  final b = octets[1];
  if (a == 10) return true;
  if (a == 172 && b >= 16 && b <= 31) return true;
  if (a == 192 && b == 168) return true;
  return false;
}

Uri? _parseLanHttpUrl(String raw) {
  if (raw.isEmpty || raw.length > dlnaMaxUrlLength) return null;
  if (_hasUnsafeText(raw) || raw.contains(' ')) return null;
  final uri = Uri.tryParse(raw);
  if (uri == null) return null;
  if (uri.scheme != 'http') return null;
  if (uri.userInfo.isNotEmpty || uri.hasFragment) return null;
  if (!dlnaHostIsLan(uri.host)) return null;
  if (uri.hasPort && (uri.port < 1 || uri.port > 65535)) return null;
  return uri;
}

final RegExp _uuidPattern = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-'
  r'[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

/// One validated SSDP discovery answer for a MediaRenderer.
class DlnaDiscoveryCandidate {
  const DlnaDiscoveryCandidate._({
    required this.location,
    required this.udn,
    required this.maxAgeSeconds,
  });

  /// Device-description URL, proven LAN-only http.
  final Uri location;

  /// Renderer UUID from the USN, lower-cased.
  final String udn;

  /// Freshness window the device claimed, within trusted bounds.
  final int maxAgeSeconds;

  /// Parse one SSDP response's headers. Only MediaRenderer answers are
  /// renderers; anything else (MediaServer, rootdevice, a service-only
  /// answer) is refused so a NAS can never pose as a TV.
  static DlnaDiscoveryCandidate? tryParse({
    required String location,
    required String searchTarget,
    required String usn,
    required int maxAgeSeconds,
  }) {
    if (searchTarget.trim() !=
        'urn:schemas-upnp-org:device:MediaRenderer:1') {
      return null;
    }
    if (maxAgeSeconds < dlnaMinMaxAgeSeconds ||
        maxAgeSeconds > dlnaMaxMaxAgeSeconds) {
      return null;
    }
    final uri = _parseLanHttpUrl(location.trim());
    if (uri == null) return null;
    final trimmedUsn = usn.trim();
    if (_hasUnsafeText(trimmedUsn) || trimmedUsn.length > 128) {
      return null;
    }
    // USN shape: uuid:<uuid>::urn:schemas-upnp-org:device:MediaRenderer:1
    final match = RegExp(
      r'^uuid:([0-9a-fA-F-]{36})::urn:schemas-upnp-org:device:'
      r'MediaRenderer:1$',
    ).firstMatch(trimmedUsn);
    if (match == null) return null;
    final udn = match.group(1)!.toLowerCase();
    if (!_uuidPattern.hasMatch(udn)) return null;
    return DlnaDiscoveryCandidate._(
      location: uri,
      udn: udn,
      maxAgeSeconds: maxAgeSeconds,
    );
  }

  /// Whether the candidate is still inside its claimed freshness
  /// window at [now] given when it was [seenAt]. Clock skew backwards
  /// counts as stale, never as fresh forever.
  bool isFresh({required DateTime seenAt, required DateTime now}) {
    final age = now.difference(seenAt).inSeconds;
    return age >= 0 && age <= maxAgeSeconds;
  }
}

/// Whether a raw device-description document is safe to hand to an XML
/// parser at all: bounded size, no DOCTYPE/ENTITY (XXE and entity
/// expansion are refused before parsing, not sanitised after).
bool dlnaDescriptionXmlSafe(String xml) {
  if (xml.isEmpty || xml.length > dlnaMaxDescriptionLength) return false;
  final upper = xml.toUpperCase();
  if (upper.contains('<!DOCTYPE') || upper.contains('<!ENTITY')) {
    return false;
  }
  if (upper.contains('SYSTEM "') || upper.contains("SYSTEM '")) {
    return false;
  }
  return true;
}

/// A validated renderer description: identity matches the SSDP answer,
/// the services a cast needs exist, and every control/event URL stays
/// on the discovery origin.
class DlnaRendererDescription {
  const DlnaRendererDescription._({
    required this.friendlyName,
    required this.udn,
    required this.avTransportControlUrl,
    required this.renderingControlUrl,
    required this.sinkProtocolInfo,
  });

  /// Display name, trimmed and capped. Shown to the user for picking a
  /// TV; never logged or persisted by this policy.
  final String friendlyName;
  final String udn;
  final Uri avTransportControlUrl;
  final Uri renderingControlUrl;

  /// Raw `protocolInfo` sink entries the renderer claims, e.g.
  /// `http-get:*:video/mp4:*`. Validated per media type at decision
  /// time, not trusted as a blob.
  final List<String> sinkProtocolInfo;

  static Uri? _sameOriginUrl(Uri origin, String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.length > dlnaMaxUrlLength) return null;
    if (_hasUnsafeText(trimmed) || trimmed.contains(' ')) return null;
    final parsed = Uri.tryParse(trimmed);
    if (parsed == null || parsed.hasFragment) return null;
    if (!parsed.hasScheme) {
      // Relative control URLs resolve against the description origin.
      if (parsed.hasAuthority) return null;
      return origin.resolveUri(parsed);
    }
    if (parsed.scheme != 'http' || parsed.userInfo.isNotEmpty) {
      return null;
    }
    // Same host and port as discovery, or the description is trying to
    // aim control requests somewhere else (SSRF) and is refused whole.
    if (parsed.host.toLowerCase() != origin.host.toLowerCase()) {
      return null;
    }
    final originPort = origin.hasPort ? origin.port : 80;
    final parsedPort = parsed.hasPort ? parsed.port : 80;
    if (parsedPort != originPort) return null;
    return parsed;
  }

  static DlnaRendererDescription? tryParse({
    required DlnaDiscoveryCandidate candidate,
    required String friendlyName,
    required String udn,
    required Map<String, String> serviceControlUrls,
    required List<String> sinkProtocolInfo,
  }) {
    final name = friendlyName.trim();
    if (name.isEmpty ||
        name.length > dlnaMaxFriendlyNameLength ||
        _hasUnsafeText(name)) {
      return null;
    }
    // The description must be the device that answered SSDP, not a
    // different renderer substituted between discovery and fetch.
    final normalizedUdn = udn.trim().toLowerCase().replaceFirst(
      'uuid:',
      '',
    );
    if (normalizedUdn != candidate.udn) return null;
    final avTransport = serviceControlUrls['AVTransport'];
    final rendering = serviceControlUrls['RenderingControl'];
    if (avTransport == null || rendering == null) return null;
    final avUrl = _sameOriginUrl(candidate.location, avTransport);
    final renderingUrl = _sameOriginUrl(candidate.location, rendering);
    if (avUrl == null || renderingUrl == null) return null;
    if (sinkProtocolInfo.isEmpty || sinkProtocolInfo.length > 64) {
      return null;
    }
    for (final entry in sinkProtocolInfo) {
      if (entry.length > 256 || _hasUnsafeText(entry)) return null;
    }
    return DlnaRendererDescription._(
      friendlyName: name,
      udn: candidate.udn,
      avTransportControlUrl: avUrl,
      renderingControlUrl: renderingUrl,
      sinkProtocolInfo: List.unmodifiable(sinkProtocolInfo),
    );
  }

  /// Whether the renderer claims it can sink [mimeType] over http-get.
  /// Entries are `protocol:network:contentFormat:additionalInfo`;
  /// wildcards in the content format are honoured only as `type/*` or
  /// `*/*` exactly as DLNA defines, never as substring matches.
  bool supportsMimeType(String mimeType) {
    final wanted = mimeType.trim().toLowerCase();
    if (!RegExp(r'^[a-z0-9.+-]+/[a-z0-9.+-]+$').hasMatch(wanted)) {
      return false;
    }
    for (final entry in sinkProtocolInfo) {
      final fields = entry.split(':');
      if (fields.length != 4) continue;
      if (fields[0].trim().toLowerCase() != 'http-get') continue;
      final format = fields[2].trim().toLowerCase();
      if (format == wanted || format == '*/*') return true;
      if (format.endsWith('/*') &&
          wanted.startsWith(format.substring(0, format.length - 1))) {
        return true;
      }
    }
    return false;
  }
}

/// Dedupe discovery answers by UDN (first answer wins, a later answer
/// for the same UDN cannot silently move the control origin) and cap
/// the kept set at [dlnaMaxDevices].
List<DlnaDiscoveryCandidate> dlnaDedupeCandidates(
  Iterable<DlnaDiscoveryCandidate> candidates,
) {
  final seen = <String>{};
  final kept = <DlnaDiscoveryCandidate>[];
  for (final candidate in candidates) {
    if (!seen.add(candidate.udn)) continue;
    kept.add(candidate);
    if (kept.length >= dlnaMaxDevices) break;
  }
  return List.unmodifiable(kept);
}

/// One cast decision. Carries only the route and a closed reason code;
/// never a title, device name, or URL.
class DlnaCastDecision {
  const DlnaCastDecision(this.route, this.reason);

  final DlnaCastRoute route;
  final DlnaDecisionReason reason;
}

/// Decide whether one playback may go to a DLNA renderer.
///
/// Order is deliberate: adoption gate first (unproven package never
/// receives anything), then privacy (identity/incognito/opt-in — a
/// title must not reach a shared TV screen or the LAN without the
/// user asking), then candidate/description validity, then media fit.
/// Every refusal falls back to Chromecast when [chromecastAvailable],
/// else local; playback itself is never lost to a cast decision.
DlnaCastDecision decideDlnaCast({
  required MediaCastDlnaAdoptionGate gate,
  required DlnaDiscoveryCandidate? candidate,
  required DlnaRendererDescription? description,
  required bool candidateFresh,
  required bool identityLoaded,
  required bool incognito,
  required bool optedIn,
  required bool chromecastAvailable,
  required String mimeType,
  required bool subtitleRequired,
  required double positionSeconds,
  required double? durationSeconds,
}) {
  DlnaCastDecision refuse(DlnaDecisionReason reason) => DlnaCastDecision(
    chromecastAvailable
        ? DlnaCastRoute.chromecastFallback
        : DlnaCastRoute.localFallback,
    reason,
  );

  final blocker = gate.blocker;
  if (blocker != null) return refuse(blocker);
  if (!identityLoaded) {
    return refuse(DlnaDecisionReason.identityNotLoaded);
  }
  if (incognito) return refuse(DlnaDecisionReason.incognito);
  if (!optedIn) return refuse(DlnaDecisionReason.notOptedIn);
  if (candidate == null) {
    return refuse(DlnaDecisionReason.invalidCandidate);
  }
  if (!candidateFresh) return refuse(DlnaDecisionReason.staleCandidate);
  if (description == null || description.udn != candidate.udn) {
    return refuse(DlnaDecisionReason.invalidDescription);
  }
  if (!description.supportsMimeType(mimeType)) {
    return refuse(DlnaDecisionReason.unsupportedMediaType);
  }
  // DLNA renderers in the wild do not reliably take external subtitle
  // sidecars; needing one means this route would silently drop them.
  if (subtitleRequired) {
    return refuse(DlnaDecisionReason.subtitleUnsupported);
  }
  if (!positionSeconds.isFinite || positionSeconds < 0) {
    return refuse(DlnaDecisionReason.invalidPosition);
  }
  final duration = durationSeconds;
  if (duration != null &&
      (!duration.isFinite || duration <= 0 || positionSeconds > duration)) {
    return refuse(DlnaDecisionReason.invalidPosition);
  }
  return const DlnaCastDecision(
    DlnaCastRoute.dlna,
    DlnaDecisionReason.adopted,
  );
}
