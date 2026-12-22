/// AY8 (jarum review AY gelombang keenam, RB1): hosts a
/// user-configured instance/catalog URL must never point at,
/// however the value arrived (typed, restored from backup,
/// synced). Cloud metadata and link-local addresses are never
/// a legitimate translation instance or OPDS catalog, and a
/// restored config must not silently aim the app at them.
///
/// Deliberately NOT blocked: private LAN addresses
/// (192.168/10/172.16) and localhost — a home catalog/instance
/// is a legitimate explicit opt-in. DNS-rebinding (a public
/// name resolving to a private address), redirect downgrade
/// and TOCTOU need resolver/redirect pinning in the HTTP
/// layer and stay on the board; this guard is the literal-host
/// floor, not the whole SSRF story.
bool isBlockedMetadataHost(String host) {
  final h = host.trim().toLowerCase().replaceAll(RegExp(r'^\[|\]$'), '');
  if (h.isEmpty) return true;
  if (h == '0.0.0.0' || h == '::') return true;
  // IPv6 link-local fe80::/10.
  if (h.contains(':')) {
    final first = h.split(':').first;
    final value = int.tryParse(first, radix: 16);
    if (value != null && value >= 0xfe80 && value <= 0xfebf) return true;
    return false;
  }
  final ipv4 = _parseIpv4(h);
  if (ipv4 == null) return false; // a name; resolution is board work
  // 169.254.0.0/16 link-local, incl. cloud metadata 169.254.169.254.
  return ipv4[0] == 169 && ipv4[1] == 254;
}

/// Parses dotted-quad and the single-integer / hex spellings
/// URL parsers historically accept (2852039166, 0xa9fea9fe).
List<int>? _parseIpv4(String host) {
  final parts = host.split('.');
  if (parts.length == 4) {
    final out = <int>[];
    for (final part in parts) {
      final value = _parseIpPart(part);
      if (value == null || value > 255) return null;
      out.add(value);
    }
    return out;
  }
  if (parts.length == 1) {
    final value = _parseIpPart(host);
    if (value == null || value > 0xffffffff) return null;
    return [
      (value >> 24) & 0xff,
      (value >> 16) & 0xff,
      (value >> 8) & 0xff,
      value & 0xff,
    ];
  }
  return null;
}

int? _parseIpPart(String part) {
  if (part.isEmpty) return null;
  if (part.startsWith('0x')) return int.tryParse(part.substring(2), radix: 16);
  return int.tryParse(part);
}
