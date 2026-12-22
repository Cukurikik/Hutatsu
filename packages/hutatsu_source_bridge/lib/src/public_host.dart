/// Standalone copy of the app public-host boundary
/// (lib/core/network/public_https_url.dart) for this
/// vendored bridge package, which cannot import the app.
/// Keep the two in step: private/loopback/link-local/
/// reserved hosts are never public. DNS is not pinned,
/// so rebinding is outside this literal check.
/// The public-https boundary shared by every fetch whose URL is
/// chosen by a third party (suggested-repo health checks, Nuvio
/// plugin manifests/code, and the fetch a Nuvio scraper itself
/// makes): https only, a real host, no userinfo, no non-default
/// port, and no private/LAN/loopback/link-local/reserved host.
/// Applied to the initial URL and to every redirect hop alike.
/// DNS is not pinned, so a public name resolving to a private
/// address (rebinding) is outside this literal check.
bool isPublicHttpsUrl(Uri uri) {
  if (uri.scheme != 'https' || uri.host.isEmpty) return false;
  if (uri.userInfo.isNotEmpty) return false;
  if (uri.hasPort && uri.port != 443) return false;
  return !_isPrivateHost(uri.host);
}

/// The provider-fetch boundary (AY28): a regular JS provider or
/// extractor chooses the URL, so it is third-party input like a
/// scraper's — but legitimate stream/catalogue hosts still speak
/// plain http and non-default ports, so this is the public-host
/// half of [isPublicHttpsUrl] without the https/443 pin:
/// http/https only, a real public host (never loopback, LAN,
/// link-local or cloud metadata), and no embedded userinfo.
/// Applied to the initial URL and to every redirect hop alike.
/// DNS is not pinned, so a public name resolving to a private
/// address (rebinding) is outside this literal check.
bool isPublicHttpUrl(Uri uri) {
  if (uri.scheme != 'http' && uri.scheme != 'https') return false;
  if (uri.host.isEmpty || uri.userInfo.isNotEmpty) return false;
  return !_isPrivateHost(uri.host);
}

/// Whether [host] is a public internet host (not this device,
/// the LAN, or a reserved range). Shared with tracker-URL
/// validation, where non-https schemes (udp/ws) and non-default
/// ports are legitimate but a LAN host never is.
bool isPublicHost(String host) => host.isNotEmpty && !_isPrivateHost(host);

/// Whether [host] names this device, the LAN, or a reserved range
/// rather than the public internet. IP literals are range-checked
/// (including IPv4-mapped IPv6); numeric spellings that are not a
/// clean dotted quad (single-integer, hex, octal-looking) are
/// refused outright, since resolvers disagree on what they mean.
/// Hostnames: `localhost`, `*.localhost`, mDNS `*.local`, the
/// private-use `*.internal` / `*.home.arpa` suffixes, intranet
/// suffixes (`*.lan`, `*.home`, `*.corp`, `*.intranet`,
/// `*.localdomain`, `*.private`), and
/// single-label names (`router`, `nas`) — no public host is a
/// bare label, so those can only resolve on the LAN (ronde 58
/// re-review MEDIUM 5).
bool _isPrivateHost(String host) {
  var name = host.toLowerCase();
  while (name.endsWith('.')) {
    name = name.substring(0, name.length - 1);
  }
  if (name.isEmpty) return true;
  if (name == 'localhost' ||
      name.endsWith('.localhost') ||
      name.endsWith('.local') ||
      name.endsWith('.internal') ||
      name.endsWith('.home.arpa') ||
      name.endsWith('.lan') ||
      name.endsWith('.home') ||
      name.endsWith('.corp') ||
      name.endsWith('.intranet') ||
      name.endsWith('.localdomain') ||
      name.endsWith('.private')) {
    return true;
  }
  // Single-label hostname: intranet only, never public.
  if (!name.contains('.') && !name.contains(':')) return true;
  if (name.contains(':')) return _isPrivateIpv6(name);
  // inet_aton-style numeric spellings: every label decimal or
  // 0x-hex. A hostname label with plain letters is not numeric.
  final numericish = name
      .split('.')
      .every((label) => RegExp(r'^(0x[0-9a-f]+|[0-9]+)$').hasMatch(label));
  if (numericish) {
    final quad = _parseIpv4(name);
    // Not a clean dotted quad: refuse the ambiguous spelling.
    if (quad == null) return true;
    return _isPrivateIpv4(quad);
  }
  return false;
}

/// A clean dotted quad, or null: four decimal octets, no leading
/// zeros (the octal-looking spelling), each within 0–255.
List<int>? _parseIpv4(String text) {
  final parts = text.split('.');
  if (parts.length != 4) return null;
  final octets = <int>[];
  for (final part in parts) {
    if (part.isEmpty || part.length > 3) return null;
    if (part.length > 1 && part.startsWith('0')) return null;
    final value = int.tryParse(part);
    if (value == null || value > 255) return null;
    octets.add(value);
  }
  return octets;
}

bool _isPrivateIpv4(List<int> o) {
  final a = o[0], b = o[1];
  return a == 0 || // "this network" / unspecified
      a == 10 || // private
      a == 127 || // loopback
      (a == 100 && b >= 64 && b <= 127) || // CGNAT shared space
      (a == 169 && b == 254) || // link-local
      (a == 172 && b >= 16 && b <= 31) || // private
      (a == 192 && b == 0) || // IETF special registry /24s
      (a == 192 && b == 168) || // private
      (a == 198 && (b == 18 || b == 19)) || // benchmarking
      (a == 198 && b == 51) || // TEST-NET-2 documentation
      (a == 203 && b == 0) || // TEST-NET-3 documentation
      a >= 224; // multicast + reserved, incl. broadcast
}

/// Range-checks an IPv6 literal: unspecified, loopback, link-local
/// fe80::/10, site-local fec0::/10, unique-local fc00::/7,
/// multicast ff00::/8, documentation 2001:db8::/32, and the
/// IPv4-mapped/compatible forms by their embedded IPv4. An
/// unparseable literal is refused.
bool _isPrivateIpv6(String text) {
  var body = text;
  List<int>? embedded;
  final lastColon = body.lastIndexOf(':');
  final tail = body.substring(lastColon + 1);
  if (tail.contains('.')) {
    embedded = _parseIpv4(tail);
    if (embedded == null) return true;
    body = body.substring(0, lastColon + 1);
    // Two 16-bit groups come from the embedded quad.
    body = '${body}0:0';
  }
  final halves = body.split('::');
  if (halves.length > 2) return true;
  List<int>? parseGroups(String part) {
    if (part.isEmpty) return const [];
    final groups = <int>[];
    for (final piece in part.split(':')) {
      if (piece.isEmpty || piece.length > 4) return null;
      final value = int.tryParse(piece, radix: 16);
      if (value == null) return null;
      groups.add(value);
    }
    return groups;
  }

  final head = parseGroups(halves[0]);
  final rest = halves.length == 2 ? parseGroups(halves[1]) : const <int>[];
  if (head == null || rest == null) return true;
  final List<int> groups;
  if (halves.length == 2) {
    final missing = 8 - head.length - rest.length;
    if (missing < 1) return true;
    groups = [...head, ...List.filled(missing, 0), ...rest];
  } else {
    if (head.length != 8) return true;
    groups = head;
  }
  final first = groups[0];
  if (groups.every((g) => g == 0)) return true; // :: unspecified
  if (groups.take(7).every((g) => g == 0) && groups[7] == 1) {
    return true; // ::1 loopback
  }
  // IPv4-mapped ::ffff:a.b.c.d and compatible ::a.b.c.d.
  if (groups.take(5).every((g) => g == 0) &&
      (groups[5] == 0xffff || groups[5] == 0)) {
    final quad = embedded ??
        [groups[6] >> 8, groups[6] & 0xff, groups[7] >> 8, groups[7] & 0xff];
    return _isPrivateIpv4(quad);
  }
  // IPv4-translated ::ffff:0:a.b.c.d (RFC 2765 SIIT).
  if (groups.take(4).every((g) => g == 0) &&
      groups[4] == 0xffff &&
      groups[5] == 0) {
    final quad = embedded ??
        [groups[6] >> 8, groups[6] & 0xff, groups[7] >> 8, groups[7] & 0xff];
    return _isPrivateIpv4(quad);
  }
  // NAT64 local-use 64:ff9b:1::/48 is private-use by definition.
  if (groups[0] == 0x0064 && groups[1] == 0xff9b && groups[2] == 1) {
    return true;
  }
  // NAT64 well-known 64:ff9b::/96: the embedded IPv4 decides
  // (ronde 58 re-review MEDIUM 5) — 64:ff9b::a9fe:a9fe is
  // 169.254.169.254 in disguise.
  if (groups[0] == 0x0064 &&
      groups[1] == 0xff9b &&
      groups[2] == 0 &&
      groups[3] == 0 &&
      groups[4] == 0 &&
      groups[5] == 0) {
    final quad = embedded ??
        [groups[6] >> 8, groups[6] & 0xff, groups[7] >> 8, groups[7] & 0xff];
    return _isPrivateIpv4(quad);
  }
  if (first >= 0xfe80 && first <= 0xfebf) return true; // link-local
  if (first >= 0xfec0 && first <= 0xfeff) return true; // site-local
  if (first >= 0xfc00 && first <= 0xfdff) return true; // unique-local
  if (first >= 0xff00) return true; // multicast
  if (first == 0x2001 && groups[1] == 0x0db8) return true; // documentation
  return false;
}
