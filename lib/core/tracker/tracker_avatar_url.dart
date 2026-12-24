/// S83/S90: SATU definisi avatar viewer fail-closed dipakai
/// tracker (betaseries/mal/mangabaka/simkl) dan AniList
/// (cleanAniListAvatarUrl delegasi ke sini, S90 jarum90 —
/// dua file pola sama sebelumnya bisa drift) — hanya https
/// berhost tanpa userinfo/kontrol/bidi/format tak terlihat/
/// whitespace, <=2048, non-String null. Rentang tak terlihat:
/// 200B-200F, 202A-202E, 2060-206F (termasuk format usang
/// 206A-206F), FFF9-FFFB anotasi interlinear, tag
/// E0001/E0020-E007F. Avatar http/skema lain jadi null,
/// bukan downgrade senyap atau URL mentah ke ImageUrl.
String? cleanAvatarUrl(dynamic v) {
  if (v is! String) return null;
  final s = v.trim();
  if (s.isEmpty || s.length > 2048) return null;
  for (final r in s.runes) {
    if (r <= 0x20 ||
        (r >= 0x7F && r <= 0x9F) ||
        r == 0x00AD ||
        r == 0x061C ||
        r == 0x180E ||
        (r >= 0x200B && r <= 0x200F) ||
        (r >= 0x202A && r <= 0x202E) ||
        (r >= 0x2060 && r <= 0x206F) ||
        (r >= 0xFFF9 && r <= 0xFFFB) ||
        r == 0xFEFF ||
        r == 0xE0001 ||
        (r >= 0xE0020 && r <= 0xE007F)) {
      return null;
    }
  }
  final uri = Uri.tryParse(s);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    return null;
  }
  // S91 jarum91: host punycode (label xn--) / IDN non-ASCII
  // adalah permukaan spoof avatar (lookalike host tepercaya)
  // — fail-closed null, pin host ASCII biasa + xn-- di path
  // utuh. Uri.host sudah lowercase + percent-encode IDN.
  final labels = uri.host.split('.');
  for (final label in labels) {
    if (label.startsWith('xn--')) return null;
  }
  // S92 jarum92: label host harus DNS valid — underscore/
  // label kosong (trailing/double dot)/hyphen tepi bukan
  // host avatar tepercaya; IP-literal (v4/v6/hex/desimal
  // tunggal) permukaan SSRF/spoof, fail-closed null. Pin
  // host DNS biasa + angka di path utuh.
  final labelOk = RegExp(r'^[a-z0-9]([a-z0-9-]*[a-z0-9])?$');
  if (labels.any((l) => !labelOk.hasMatch(l))) return null;
  final ipLabel = RegExp(r'^(0x[0-9a-f]+|[0-9]+)$');
  if (uri.host.contains(':') || labels.every(ipLabel.hasMatch)) {
    return null;
  }
  if (uri.host.contains('%') ||
      uri.host.codeUnits.any((c) => c > 0x7F)) {
    return null;
  }
  // S93 jarum93: port non-443 / localhost bukan avatar
  // publik tepercaya (permukaan SSRF/spoof sekelas
  // IP-literal S92) — fail-closed null, pin :443 + host
  // DNS utuh. Host satu label lain TIDAK ditandai: pin
  // abstrak lama S54 https://x/a.png tidak dilemahkan.
  if (uri.hasPort && uri.port != 443) return null;
  if (uri.host == 'localhost') return null;
  // S94 jarum94: fragment bukan bagian avatar publik
  // (permukaan kredensial/spoof tersembunyi) — null.
  // Query signed CDN tetap sah, tidak ditandai.
  if (uri.hasFragment) return null;
  return s;
}

/// Nama tracker untuk definisi bersama [cleanAvatarUrl].
String? cleanTrackerAvatarUrl(dynamic v) => cleanAvatarUrl(v);
