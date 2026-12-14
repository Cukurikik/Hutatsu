import '../network/canonical_repo_url.dart';

/// Comparison key for a Hayase index URL, shared by the suggestion
/// tile and the manager's add path so every spelling of the same
/// index compares equal: CDN mirrors and `github.com/.../raw/...`
/// (via [canonicalRepoUrl]), `/refs/heads/<branch>/` vs the short
/// branch spelling, `http://` vs `https://`, host/owner/repo
/// capitalisation, a trailing slash, and query/fragment
/// cache-busters. Path segments stay significant — the owner's
/// `exten.pages.dev/index.json`, `dub/index.json`,
/// `multi/index.json` and `hentai/index.json` are four different
/// indexes and must never key alike.
String hayaseRepoUrlKey(String url) {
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

/// True when the index URL itself declares an adult catalogue
/// (the owner's `hentai/index.json` carries no NSFW flag in its
/// entries, so the repo identity is the only honest signal).
bool hayaseRepoUrlIsAdult(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null) return false;
  return uri.pathSegments.any((seg) {
    final s = seg.toLowerCase();
    return s == 'hentai' || s == 'sukebei' || s == 'nsfw' || s == 'adult';
  });
}
