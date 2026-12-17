import '../models/media_item.dart' show foldFullwidthLatin, normalizeTitle;

/// Strong adult markers matched as substrings of the folded genre
/// (case/punctuation/spacing/fullwidth stripped the title way), the
/// same rule `transfer_payload.dart` applies to genre names, so
/// compounds a provider really emits without a separator
/// (`AdultAnimation`, `AnimeHentai`, `SexComedy`, `SmutAnime`,
/// `MatureAnimation`, `animeadult`), spaced spellings
/// (`h e n t a i`) and fullwidth spellings are all caught. `Hentai`
/// is AniList's adult genre and `Erotica`/`Erotik` MAL's explicit
/// genre beside it; `Adult`/`Explicit`/`NSFW`/`X-Rated`/`NC-17` are
/// the spellings extension sources carry, `Dewasa`/`Mesum`/
/// `Porno` the Indonesian ones. Ecchi is deliberately NOT a marker
/// here (unlike transfer): it is offered in the non-adult genre
/// list, so `Ecchi` and `EcchiComedy` stay non-adult genres.
const List<String> _adultGenreMarkerSubstrings = [
  'hentai',
  'erotic',
  'erotik',
  'sexual',
  'nudity',
  'lewd',
  'porn',
  'nsfw',
  'explicit',
  'adult',
  'r18',
  '18plus',
  '21plus',
  'dewasa',
  'mesum',
  'hardcore',
  'softcore',
  'sex',
  'smut',
  'mature',
  'xrated',
  'nc17',
  'xxx',
];

/// Innocent names that merely contain a strong marker as a
/// substring — the same list `transfer_payload.dart` removes before
/// its substring scan. `Young Adult` is a legitimate non-adult
/// genre in every spelling (`YoungAdult`, `Young Adult Animation`),
/// `adulthood`/`adulting` are life-stage themes, `asexual` an
/// orientation theme, `Sussex`/`Middlesex`/`Essex`/`Wessex` place
/// names, `sextet`/`sextant`/`sextuple` ordinary words, and
/// `immature`/`premature`/`maturation` are not a Mature rating.
/// They are removed before the scan, so a real marker beside them
/// (`Young Adult Hentai`, `SussexHentai`) is still caught.
const List<String> _innocentGenreNames = [
  'youngadult',
  'adulthood',
  'adulting',
  'asexual',
  'sussex',
  'middlesex',
  'essex',
  'wessex',
  'sextet',
  'sextant',
  'sextuple',
  'sexample',
  'immature',
  'premature',
  'maturation',
];

/// Whether [genre] names adult content: a strong marker substring
/// of the folded genre (innocent names removed first), or a bare
/// numeric rating as a token (`18+`, `18 tahun`, `21+` — token, not
/// substring, so a year-like `2018` genre invents no rating).
/// Shared by the Because-You scorer (ronde 71) and the Live Activity
/// proven-safe gate (ronde 72) so the two can never drift apart.
bool isAdultGenreName(String genre) {
  var folded = normalizeTitle(genre);
  if (folded.isEmpty) return false;
  final tokens =
      foldFullwidthLatin(genre).toLowerCase().split(RegExp(r'[^a-z0-9]+'));
  if (tokens.contains('18') || tokens.contains('21')) return true;
  for (final innocent in _innocentGenreNames) {
    folded = folded.replaceAll(innocent, '');
  }
  return _adultGenreMarkerSubstrings.any(folded.contains);
}
