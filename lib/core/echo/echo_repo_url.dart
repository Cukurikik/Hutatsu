import '../network/canonical_repo_url.dart';

/// Comparison key for an Echo index URL (ronde 59), shared by
/// the suggestion tile and the manager's add path so every
/// spelling of the same index compares equal: CDN mirrors and
/// `github.com/.../raw/...` (via [canonicalRepoUrl]),
/// `/refs/heads/<branch>/` vs the short branch spelling,
/// `http://` vs `https://`, host/owner/repo capitalisation, a
/// trailing slash, and query/fragment cache-busters. Path
/// segments stay significant.
String echoRepoUrlKey(String url) {
  final canonical = canonicalRepoUrl(url);
  final uri = Uri.tryParse(canonical);
  if (uri == null || uri.host.isEmpty) return canonical.trim();
  final host = uri.host.toLowerCase();
  final segs = List<String>.of(uri.pathSegments)
    ..removeWhere((seg) => seg.isEmpty);
  if (host == 'raw.githubusercontent.com' && segs.length >= 3) {
    segs[0] = segs[0].toLowerCase();
    segs[1] = segs[1].toLowerCase();
    if (segs.length >= 5 && segs[2] == 'refs' && segs[3] == 'heads') {
      segs.removeRange(2, 4);
    }
  } else if (host == 'github.com' && segs.length >= 2) {
    segs[0] = segs[0].toLowerCase();
    segs[1] = segs[1].toLowerCase();
  }
  return 'https://$host/${segs.join('/')}';
}

/// Stable short tag for a repository key (FNV-1a 64, hex). Not
/// a security boundary — it only keeps repositories apart, so
/// the same extension id from two indexes stays two artifacts.
String echoRepoTag(String repoKey) {
  var hash = 0xcbf29ce484222325;
  for (final unit in repoKey.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
  }
  // BigInt: a 64-bit unsigned value does not fit a signed
  // Dart int, so toUnsigned(64) would wrap back negative.
  return BigInt.from(hash)
      .toUnsigned(64)
      .toRadixString(16)
      .padLeft(16, '0');
}

/// Artifact key for one installed extension: `<repoTag>@<id>`.
/// Used as the on-disk file stem and the DEX-gate identity
/// suffix (`echo:<repoTag>:<id>`).
String echoArtifactKey(String repoTag, String extensionId) =>
    '$repoTag@$extensionId';
