import '../network/canonical_repo_url.dart';

/// Comparison key for a Seanime marketplace/manifest URL, so every
/// spelling of the same index compares equal — in the suggestion
/// tile AND in the manager's add path, which must agree or a
/// variant spelling stored by another profile duplicates the repo
/// on tap:
///
/// * CDN mirrors and `github.com/<owner>/<repo>/raw/...`
///   (via [canonicalRepoUrl]);
/// * `/refs/heads/<branch>/` vs the short `/<branch>/` GitHub raw
///   spelling (the documented Seanime URLs mix both);
/// * `http://` vs `https://`, host/owner/repo capitalisation, a
///   trailing slash, and query/fragment cache-busters.
///
/// Branch and path capitalisation stay significant, and no
/// cross-host equivalence is claimed. (Same normalisation as the
/// Nuvio key, kept separate so the two ecosystems can diverge
/// without surprising each other.)
String seanimeRepoUrlKey(String url) {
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
