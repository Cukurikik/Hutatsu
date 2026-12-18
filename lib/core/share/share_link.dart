import '../environment.dart';
import '../models/media_item.dart';
import '../models/provider_info.dart';
import '../privacy/adult_genre.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// One verified share target: the title plus, when the sharer
/// picked one, the exact season/episode the recipient's Detail
/// should open on (highlighted, never auto-played).
///
/// "Verified" here means strict shape validation on parse —
/// allowlisted scheme/host, no userinfo/port/fragment, capped
/// fields, no dangerous URL schemes, unambiguous parameters.
/// There is no shared secret between two installs, so a link
/// cannot be cryptographically signed; what validation buys is
/// that a forged link cannot smuggle a second meaning (a
/// `javascript:` title URL, a duplicate `s=` the parser reads
/// differently from the site, an episode number that is really
/// an overflow) past the opener. The adult marker is carried
/// the same honest way: `ad=1` proves the sharer's Detail knew
/// the title was adult, its absence proves nothing — which is
/// why Kids/incognito still refuse every share link outright
/// (see [shareOpenGate]).
class ShareTarget {
  const ShareTarget({
    required this.item,
    this.season,
    this.episodeId,
    this.episodeNumber,
    this.adult = false,
  });

  final MediaItem item;

  /// 1-based season the episode belongs to, when known.
  final int? season;

  /// Source episode/chapter id — the exact row to highlight.
  /// Ids are source-local, so [episodeNumber] rides along as
  /// the fallback when the recipient resolves the same title
  /// through a different source whose ids differ.
  final String? episodeId;

  /// Episode/chapter number (fractional chapters keep theirs).
  final double? episodeNumber;

  /// The sharer's Detail proved this title adult (catalogue
  /// flag / adult genre / adult title marker). Carried so the
  /// recipient's 18+ toggle can gate BEFORE Detail fetches
  /// anything; never inferred from absence.
  final bool adult;

  bool get hasEpisode => episodeId != null || episodeNumber != null;
}

/// Why a share link may or may not open, decided before any
/// navigation or fetch. Pure so the gate is testable without
/// stores; [OpenLinkService] feeds it the live profile state.
enum ShareOpenVerdict {
  /// Open Detail (on the exact episode when the link has one).
  allow,

  /// Kids profile, incognito, or identity not loaded yet: a
  /// link carries no proof the title is safe for this viewer,
  /// so nothing opens (ronde 73 rule, unchanged).
  blockedSensitive,

  /// The link itself proves the title adult and the viewer's
  /// 18+ toggle is off (or unknown — fail closed).
  blockedAdult,
}

/// The open-link gate. Order matters: the sensitive block wins
/// over the adult block so a Kids profile never learns from
/// the refusal wording that the title was adult.
ShareOpenVerdict shareOpenGate({
  required bool identityLoaded,
  required bool isKids,
  required bool incognito,
  required bool adultToggle18,
  required bool titleAdult,
}) {
  if (!identityLoaded || isKids || incognito) {
    return ShareOpenVerdict.blockedSensitive;
  }
  if (titleAdult && !adultToggle18) return ShareOpenVerdict.blockedAdult;
  return ShareOpenVerdict.allow;
}

/// Encodes a [MediaItem] into a short shareable web link and decodes an incoming
/// `hutatsu://open?…` deep link back into a [ShareTarget].
///
/// The shared link is an HTTPS URL to the site's `/open/` page:
///   `https://…/open/?s=<source>&u=<url>&t=<title>&y=<a|m|g|n>&c=<cover>`
/// plus, for an exact-episode share, `se=<season>&ep=<number>&eid=<id>`,
/// and `ad=1` when the title is proven adult. Only the fields needed
/// to re-open the title are carried — the Detail re-fetches everything
/// else — which keeps the link short. When installed, the app catches
/// it via `hutatsu://open?…`; otherwise the page offers the app.
///
/// The QR payload is the `hutatsu://open?…` deep link itself, not
/// the https page: a QR is scanned by a phone that is expected to
/// have the app (the TV-pairing precedent), and the direct scheme
/// cannot lose the episode parameters to a web redirect that only
/// forwards the parameters it knows.
class ShareLink {
  const ShareLink._();

  // Field caps. Generous for real sources, small enough that a
  // forged link cannot make Detail fetch or render megabytes.
  static const int maxSourceLength = 200;
  static const int maxUrlLength = 2048;
  static const int maxTitleLength = 300;
  static const int maxCoverLength = 2048;
  static const int maxEpisodeIdLength = 512;
  static const int maxSavedFromLength = 100;
  static const int maxSeason = 100;
  static const double maxEpisodeNumber = 100000;

  static String _typeCode(ProviderType type) => switch (type) {
    ProviderType.movie => 'm',
    ProviderType.manga => 'g',
    ProviderType.novel => 'n',
    ProviderType.anime => 'a',
  };

  static ProviderType _typeOf(String? code) => switch (code) {
    'm' => ProviderType.movie,
    'g' => ProviderType.manga,
    'n' => ProviderType.novel,
    // 'a', absent (older links), or anything unknown: anime,
    // exactly what pre-v2 links meant.
    _ => ProviderType.anime,
  };

  static String _episodeNumberText(double n) =>
      n == n.truncateToDouble() ? n.toInt().toString() : n.toString();

  static Map<String, String> _params(
    MediaItem item, {
    int? season,
    String? episodeId,
    double? episodeNumber,
    bool adult = false,
    bool includeCover = true,
  }) {
    final cover = item.cover;
    final validSeason =
        (season != null && season >= 1 && season <= maxSeason) ? season : null;
    final validNumber =
        (episodeNumber != null &&
                episodeNumber.isFinite &&
                episodeNumber > 0 &&
                episodeNumber <= maxEpisodeNumber)
            ? episodeNumber
            : null;
    final validEpisodeId =
        (episodeId != null &&
                episodeId.isNotEmpty &&
                episodeId.length <= maxEpisodeIdLength)
            ? episodeId
            : null;
    return {
      's': item.sourceId,
      'u': item.url,
      't': item.title,
      'y': _typeCode(item.type),
      // Carried so an opened link has art straight away. Detail otherwise has
      // nothing to draw until the source's own detail call returns, and for a
      // source that omits the cover there it never appears at all.
      // Only the URL: covers needing a Referer are a minority and would bloat
      // every link with headers to rescue them.
      'c': ?(includeCover && cover != null && cover.isNotEmpty ? cover : null),
      // The catalogue you were looking at, so the person opening it sees the
      // same page rather than their own provider's version of the title.
      // Absent on links from older builds, and on source titles, which carry
      // their source in `s` already.
      'p': ?(item.savedFrom != null && item.savedFrom!.isNotEmpty
          ? item.savedFrom
          : null),
      // Exact-episode target. Season without an episode is still
      // meaningful (open Detail on that season); an episode id
      // without a number is exact on the same source.
      'se': ?(validSeason?.toString()),
      'ep': ?(validNumber == null ? null : _episodeNumberText(validNumber)),
      'eid': ?validEpisodeId,
      if (adult || item.isAdult) 'ad': '1',
    };
  }

  /// The short web link to share for [item], optionally pinned
  /// to one exact episode/chapter.
  static String forItem(
    MediaItem item, {
    int? season,
    String? episodeId,
    double? episodeNumber,
    bool adult = false,
  }) => Uri.parse(Environment.siteOpenUrl)
      .replace(
        queryParameters: _params(
          item,
          season: season,
          episodeId: episodeId,
          episodeNumber: episodeNumber,
          adult: adult,
        ),
      )
      .toString();

  /// The `hutatsu://open?…` deep link for [item] — the QR
  /// payload. Same identity/episode parameters as [forItem],
  /// so a scanned QR and a tapped web link land on the
  /// identical Detail; the cover is the one omission (the
  /// Spotlight precedent): it is cosmetic, Detail re-fetches
  /// it, and a long cover URL makes the QR denser, harder to
  /// scan, and at the cap too big to encode at all.
  static String deepLinkForItem(
    MediaItem item, {
    int? season,
    String? episodeId,
    double? episodeNumber,
    bool adult = false,
  }) => Uri(
    scheme: Environment.openLinkScheme,
    host: Environment.openLinkHost,
    queryParameters: _params(
      item,
      season: season,
      episodeId: episodeId,
      episodeNumber: episodeNumber,
      adult: adult,
      includeCover: false,
    ),
  ).toString();

  /// Human-facing share text: the title (+ episode) and the link.
  static String shareText(
    MediaItem item, {
    int? season,
    String? episodeId,
    double? episodeNumber,
    bool adult = false,
  }) {
    final ep = (episodeNumber != null && episodeNumber > 0)
        ? ' — ${season != null && season > 1 ? 'S$season ' : ''}'
              '${item.type == ProviderType.manga || item.type == ProviderType.novel ? 'Chapter' : 'Episode'} '
              '${_episodeNumberText(episodeNumber)}'
        : '';
    return '${item.title}$ep\n\nWatch on Hutatsu:\n'
        '${forItem(item, season: season, episodeId: episodeId, episodeNumber: episodeNumber, adult: adult)}';
  }

  /// "Open in Hutatsu" URL for the Discord Rich Presence button while
  /// watching: the same https share link, so a friend with the app lands on
  /// this exact title and one without gets the install page. Null when the
  /// title identity is incomplete (no source or url to reopen).
  static WatchUrl? watchUrl({
    required SourceId sourceId,
    required WebUrl? url,
    required String title,
    required ProviderType type,
    ImageUrl? cover,
    String? savedFrom,
  }) {
    if (sourceId.isEmpty || url == null || url.isEmpty) return null;
    return WatchUrl(forItem(
      MediaItem(
        id: EntityId(url),
        title: title,
        url: url,
        type: type,
        sourceId: sourceId,
        cover: (cover != null && cover.isNotEmpty) ? cover : null,
        savedFrom: savedFrom,
      ),
    ));
  }

  static bool _hasControl(String v) =>
      v.codeUnits.any((c) => c < 0x20 || c == 0x7f);

  /// A title URL a source can legitimately address: absolute
  /// http(s), the metadata `zm://` shape, or a relative path
  /// (Aniyomi-style). Anything with another scheme —
  /// `javascript:`, `file:`, `intent:`, `data:` — is forged
  /// or hostile and the whole link is refused, never
  /// reinterpreted.
  static bool _urlAllowed(String u) {
    if (u.isEmpty || u.length > maxUrlLength || _hasControl(u)) return false;
    final lower = u.toLowerCase();
    if (lower.startsWith('http://') || lower.startsWith('https://')) {
      final parsed = Uri.tryParse(u);
      return parsed != null && parsed.host.isNotEmpty;
    }
    if (lower.startsWith('zm://')) return true;
    // A scheme is `name:` before any `/`, `?` or `#`. Relative
    // paths carry none; `Re:Zero`-style titles never reach
    // here because this is the URL field, not the title.
    final colon = u.indexOf(':');
    if (colon > 0) {
      final before = u.substring(0, colon);
      if (!before.contains('/') &&
          !before.contains('?') &&
          !before.contains('#')) {
        return false;
      }
    }
    return true;
  }

  static String? _coverAllowed(String? c) {
    if (c == null || c.isEmpty || c.length > maxCoverLength) return null;
    if (_hasControl(c)) return null;
    final lower = c.toLowerCase();
    if (!lower.startsWith('http://') && !lower.startsWith('https://')) {
      return null;
    }
    final parsed = Uri.tryParse(c);
    return (parsed != null && parsed.host.isNotEmpty) ? c : null;
  }

  /// Parse a `hutatsu://open?s=…&u=…` deep link into a
  /// [ShareTarget], or null when [uri] is not a well-formed
  /// open-link. Strict on purpose (see [ShareTarget]): wrong
  /// scheme/host, userinfo, a port, a path, a fragment, a
  /// duplicated identity parameter, an over-cap or
  /// control-carrying field, or a dangerous title URL all
  /// refuse the whole link. Cosmetic fields (title, cover,
  /// saved-from) degrade instead of refusing: a link with a
  /// broken cover still opens the right title.
  ///
  /// The legacy `zangetsu://open` scheme is still accepted, the same way
  /// PairLink accepts both schemes: the manifest keeps it as the legacy
  /// fallback for links shared by older builds, and the open page used to
  /// redirect there, so refusing it drops shared titles the OS still
  /// delivers. Tracker OAuth redirects are unaffected — they use other hosts.
  static ShareTarget? parseTarget(Uri uri) {
    final isOpenLink =
        (uri.scheme == Environment.openLinkScheme ||
            uri.scheme == Environment.trackerRedirectScheme) &&
        uri.host == Environment.openLinkHost;
    if (!isOpenLink) return null;
    if (uri.userInfo.isNotEmpty || uri.hasPort) return null;
    if (uri.path.isNotEmpty && uri.path != '/') return null;
    if (uri.hasFragment) return null;
    // Duplicated identity parameters are ambiguous — the site
    // redirect, a scanner and this parser could each read a
    // different one. Refuse rather than pick.
    final all = uri.queryParametersAll;
    for (final key in const ['s', 'u', 'se', 'ep', 'eid', 'ad']) {
      if ((all[key]?.length ?? 0) > 1) return null;
    }
    final q = uri.queryParameters;
    final s = q['s'], u = q['u'];
    if (s == null || s.isEmpty || s.length > maxSourceLength) return null;
    if (_hasControl(s)) return null;
    if (u == null || !_urlAllowed(u)) return null;

    int? season;
    final seRaw = q['se'];
    if (seRaw != null) {
      season = int.tryParse(seRaw);
      if (season == null || season < 1 || season > maxSeason) return null;
    }
    double? episodeNumber;
    final epRaw = q['ep'];
    if (epRaw != null) {
      episodeNumber = double.tryParse(epRaw);
      if (episodeNumber == null ||
          !episodeNumber.isFinite ||
          episodeNumber <= 0 ||
          episodeNumber > maxEpisodeNumber) {
        return null;
      }
    }
    String? episodeId;
    final eidRaw = q['eid'];
    if (eidRaw != null) {
      if (eidRaw.isEmpty ||
          eidRaw.length > maxEpisodeIdLength ||
          _hasControl(eidRaw)) {
        return null;
      }
      episodeId = eidRaw;
    }
    final titleRaw = q['t'] ?? '';
    final title = _hasControl(titleRaw)
        ? ''
        : (titleRaw.length > maxTitleLength
              ? titleRaw.substring(0, maxTitleLength)
              : titleRaw);
    final savedFromRaw = q['p'];
    final savedFrom =
        (savedFromRaw != null &&
                savedFromRaw.isNotEmpty &&
                savedFromRaw.length <= maxSavedFromLength &&
                !_hasControl(savedFromRaw))
            ? savedFromRaw
            : null;
    // Adult proof carried by the link, plus the same title
    // marker Detail itself reads — a forged link that drops
    // `ad=1` but keeps an adult title spelling still gates.
    final adult = q['ad'] == '1' || isAdultGenreName(title);
    return ShareTarget(
      item: MediaItem(
        id: EntityId(u),
        title: title,
        url: WebUrl(u),
        type: _typeOf(q['y']),
        sourceId: SourceId(s),
        cover: ImageUrl.fromNullable(_coverAllowed(q['c'])),
        savedFrom: savedFrom,
        isAdult: adult,
      ),
      season: season,
      episodeId: episodeId,
      episodeNumber: episodeNumber,
      adult: adult,
    );
  }

  /// Parse a `hutatsu://open?s=…&u=…` deep link into a [MediaItem], or null
  /// when [uri] is not an open-link or is missing the source/url.
  /// Kept for callers that only need the title (Spotlight,
  /// share-inbox classification); the opener uses [parseTarget]
  /// so the exact episode and adult marker survive.
  static MediaItem? parse(Uri uri) => parseTarget(uri)?.item;
}
