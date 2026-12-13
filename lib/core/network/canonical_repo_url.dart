/// Maps a known CDN-mirror spelling of a GitHub raw URL back to the
/// canonical raw URL, so a mirror the user added by hand is recognised as
/// the same repository instead of a second catalogue:
/// `cdn.jsdelivr.net/gh/<owner>/<repo>@<branch>/<path>` and the
/// `gcore.jsdelivr.net` twin, plus `github.com/<owner>/<repo>/raw/...`.
///
/// Moved out of the suggested-repos feature file (ronde 49) so core
/// managers (Nuvio) can share the exact same equivalence as the
/// suggestion tiles without a core → features import.
String canonicalRepoUrl(String url) {
  final trimmed = url.trim();
  final uri = Uri.tryParse(trimmed);
  if (uri == null) return trimmed;
  final segs = uri.pathSegments;
  if ((uri.host == 'cdn.jsdelivr.net' || uri.host == 'gcore.jsdelivr.net') &&
      segs.length >= 3 &&
      segs[0] == 'gh') {
    final repoAtBranch = segs[2].split('@');
    if (repoAtBranch.length == 2 && repoAtBranch.every((s) => s.isNotEmpty)) {
      final rest = segs.skip(3).join('/');
      return 'https://raw.githubusercontent.com/${segs[1]}/'
          '${repoAtBranch[0]}/${repoAtBranch[1]}'
          '${rest.isEmpty ? '' : '/$rest'}';
    }
  }
  if (uri.host == 'github.com' && segs.length >= 4 && segs[2] == 'raw') {
    final rest = segs.skip(3).join('/');
    return 'https://raw.githubusercontent.com/${segs[0]}/${segs[1]}/$rest';
  }
  return trimmed;
}
