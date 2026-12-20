import 'package:hutatsu/core/collections/stable_sort.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import '../models/episode.dart';
import 'source_repository.dart';

/// [SourceRepository.displayName] with its ecosystem in front —
/// "Ani · AniKoto".
///
/// For anywhere a source is named ON ITS OWN, with no list around it to give
/// context: the active-source line, the detail page's source pill. Two
/// ecosystems can ship the same name — the app's own AniKoto and Aniyomi's —
/// and a bare name can't say which one you are actually on.
///
/// An extension rather than a method on the class, deliberately: the fakes in
/// the tests `implement SourceRepository` and answer everything else through
/// noSuchMethod, so a new instance method would throw in each of them for a
/// name they only ever wanted composed from displayName.
extension SourceNameTag on SourceRepository {
  String taggedName(SourceId sourceId) {
    final name = displayName(sourceId);
    final tag = SourceRepository.ecosystemTag(EntityId(sourceId));
    return tag == null ? name : '$tag · $name';
  }
}

/// Chronological episode order (1→N) regardless of which provider served the
/// list. Aniyomi/Tachiyomi extensions — and several other ecosystems — return
/// episodes newest-first (N→1); without this, a title opens "reversed" with
/// the reverse toggle off, identically on TV and phone (both share this
/// funnel — the toggle only flips, it never sorts).
///
/// Sorts by (season, number) when every episode is numbered (keeps
/// 12 → 12.5 → 13 and multi-season lists correct) and returns the list
/// untouched when already ordered. Unnumbered lists keep arrival order:
/// direction is unprovable there, and flipping blindly would break
/// oldest-first sources. ponytail: one funnel, not one fix per provider.
List<Episode> normalizeEpisodeOrder(List<Episode> eps) {
  if (eps.length < 2 || eps.any((e) => e.number == null)) return eps;
  var ordered = true;
  for (var i = 1; i < eps.length; i++) {
    final p = eps[i - 1];
    final c = eps[i];
    final ps = p.season ?? 0;
    final cs = c.season ?? 0;
    if (cs < ps || (cs == ps && c.number! < p.number!)) {
      ordered = false;
      break;
    }
  }
  if (ordered) return eps;
  return stableSorted(eps, (a, b) {
    final s = (a.season ?? 0).compareTo(b.season ?? 0);
    if (s != 0) return s;
    final n = a.number!.compareTo(b.number!);
    if (n != 0) return n;
    final t = a.title.toLowerCase().compareTo(b.title.toLowerCase());
    return t != 0 ? t : a.id.compareTo(b.id);
  });
}
