// AY21 catalog identity labels — pure cleaning for Detail rows.
//
// Studio/person/relation/title labels must say only what the
// source actually reported: blank and duplicate labels are
// dropped, a score is shown only in its valid range and with
// its provenance when known, and alternate titles that merely
// repeat the main/native title are not presented as new facts.

/// Labels fit to join for display: trimmed, blanks dropped,
/// case-insensitive duplicates merged (first spelling wins).
List<String> cleanCatalogLabels(Iterable<String> labels) {
  final seen = <String>{};
  final out = <String>[];
  for (final raw in labels) {
    final value = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (value.isEmpty || !seen.add(value.toLowerCase())) continue;
    out.add(value);
  }
  return out;
}

/// The community score row value, or null when honestly unknown.
/// [score] is the 0..100 catalogue scale; 0, negative and
/// out-of-range values are unknown, never a fabricated rating.
/// [source] is the catalogue that published it (AniList, MAL,
/// Simkl, TMDB) when known — a tracker score must not masquerade
/// as an unattributed universal rating. Read-only: displaying it
/// never publishes anything to a tracker.
String? detailScoreValue({int? score, String? source}) {
  if (score == null || score <= 0 || score > 100) return null;
  final value = '${(score / 10).toStringAsFixed(1)} / 10';
  final src = source?.trim() ?? '';
  return src.isEmpty ? value : '$value · $src';
}

/// Alternate titles with blanks, duplicates, and repeats of the
/// main or native title removed (case/space-insensitive).
List<String> detailSynonymsCleaned({
  required String title,
  String? nativeTitle,
  required Iterable<String> synonyms,
}) {
  String norm(String s) =>
      s.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
  final known = {norm(title), if (nativeTitle != null) norm(nativeTitle)};
  return [
    for (final s in cleanCatalogLabels(synonyms))
      if (!known.contains(norm(s))) s,
  ];
}
