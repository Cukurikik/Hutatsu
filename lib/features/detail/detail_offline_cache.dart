import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:hive/hive.dart';

import '../../core/di/injector.dart';
import '../../core/hive/safe_box.dart';
import '../../core/models/episode.dart';
import '../../core/models/media_detail.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/provider/provider_registry.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Offline Detail cache: the last successfully loaded Detail page, kept on
/// disk so metadata, the episode/chapter list and the viewer's progress
/// stay readable with no network at all.
///
/// Fail-closed by construction, same shape as the other Detail gates:
/// - identity-scoped: an entry belongs to one owner+profile and is never
///   read back under another (profile switch = re-gate, not a leak);
/// - incognito never reads or writes it (no trace, either direction);
/// - an adult title (flagged, seeded adult by the tapped row, carrying an
///   adult genre/tag, or served by an NSFW-flagged source) is only
///   stored/read while the adult gate is open: profile loaded,
///   adult metadata allowed, NSFW toggle on. There is no age/Kids
///   leg (age gate deleted by owner order; the remaining legs are
///   identity, incognito privacy and the viewer's own toggles).
///   The gate is re-read after
///   every await on both paths, so a flip mid-write deletes the entry
///   rather than leaving it behind;
/// - nothing that can play or authenticate is stored: cover headers are
///   dropped whole, credential-shaped keys and signed-URL parameters
///   (query, fragment, matrix `;` params) are stripped recursively,
///   stream URLs are blanked wherever they appear, and episode rows keep
///   their page URL only. The lookup URL itself is never persisted — the
///   Hive key and the envelope carry only its SHA-256, so a signed page
///   URL cannot leak its token through the key. Entries written by the
///   v1 format (verbatim URL) are purged on first contact;
/// - bounded per identity: per-entry and total byte caps (keys counted)
///   plus an entry-count cap, with oldest-first eviction inside the
///   owner's own entries only; an entry too big to keep is not kept;
/// - corruption is a cache miss, never a crash: anything that does not
///   decode exactly as written is deleted and reported as absent, and a
///   decoded payload is re-sanitized before it is served, so a tampered
///   entry cannot smuggle back what the writer stripped;
/// - the Hive file is excluded from Android Auto Backup and device
///   transfer (companion_backup_rules / companion_extraction_rules), so a
///   snapshot cannot ride a backup onto another device or profile.
class DetailOfflineGate {
  const DetailOfflineGate({
    required this.identity,
    required this.profileLoaded,
    required this.incognito,
    required this.adultMetadataAllowed,
    required this.nsfwAllowed,
  });

  /// Closed gate: no identity, nothing may be read or written.
  static const DetailOfflineGate closed = DetailOfflineGate(
    identity: '',
    profileLoaded: false,
    incognito: true,
    adultMetadataAllowed: false,
    nsfwAllowed: false,
  );

  /// Owner+profile the entry belongs to. Empty when unknown.
  final String identity;
  final bool profileLoaded;
  final bool incognito;
  final bool adultMetadataAllowed;
  final bool nsfwAllowed;

  bool get _baseOpen {
    // Identity is owner:profile; a bare ':' (both halves empty, the
    // shape an unloaded owner/profile pair produces) or either half
    // missing is unknown, not an identity — fail-closed.
    final sep = identity.indexOf(':');
    return profileLoaded &&
        sep > 0 &&
        identity.substring(sep + 1).trim().isNotEmpty &&
        identity.substring(0, sep).trim().isNotEmpty &&
        !incognito;
  }

  bool get adultOpen =>
      _baseOpen && adultMetadataAllowed && nsfwAllowed;

  /// Whether a title classified [adult] may cross the cache boundary now.
  bool allows({required bool adult}) => adult ? adultOpen : _baseOpen;
}

/// Genre/tag spellings that classify a title adult for cache purposes,
/// compared trimmed, lower-cased and space-free (`18 +` counts too).
const Set<String> _adultGenres = {
  'hentai',
  'adult',
  'adultonly',
  'adultsonly',
  'nsfw',
  '18+',
  'r18',
  'r18+',
  'erotica',
  'erotic',
  'porn',
  'pornographic',
  'pornography',
  'mature',
  'mature18+',
  'maturecontent',
  'xxx',
  'xrated',
  '18+only',
  'only18+',
  '18only',
  'only18',
  '+18',
  '18plus',
  '21+',
  'r21',
  'nc17',
  'tvma',
  'ma18+',
  'r18g',
  'dewasa',
  'khususdewasa',
  '18tahunkeatas',
  '18+tahun',
  'ecchi',
  'smut',
  'lewd',
  'mesum',
  // Rating boards / age floors beyond the English spellings: FSK 18
  // (DE), MA15+ (AU), D17/D21 (ID), M18, 18R, Rated X, 17+.
  'fsk18',
  'ma15+',
  '17+',
  '17plus',
  'd17',
  'd21',
  'over18',
  'over18s',
  '18up',
  '18andup',
  '18andover',
  '18over',
  'ratedx',
  // PEGI/USK/BBFC 18 and Rated 18 boards, plus the spelled-out
  // not-safe-for-work / age-restricted labels (space/punctuation
  // variants join onto these spellings).
  'pegi18',
  'usk18',
  'bbfc18',
  // German age floor spelled out: `USK/FSK ab 18`, `ab 18 Jahren`
  // join onto ab18; `ab 12`/`ab 16` do not.
  'ab18',
  'rated18',
  'notsafeforwork',
  'agerestricted',
  'm18',
  'm18+',
  '18r',
  // Explicit-content labels, not only the word adult itself.
  'softcore',
  'hardcore',
  'explicit',
  'sexual',
  'nudity',
  'eroge',
  // Adult in other languages (diacritics folded before judging):
  // es/pt adulto, fr adulte, de Erwachsene, nl volwassenen,
  // it/ro adulti, tr yetiskin, vi nguoi lon, pl dorosli,
  // cs dospeli, hu felnott, da/no voksne, sv vuxna, fi aikuisille.
  'adulto',
  'adultos',
  'adulta',
  'adultas',
  'adulte',
  'adultes',
  'erwachsene',
  'erwachsenen',
  'volwassene',
  'volwassenen',
  'adulti',
  'maggiorenni',
  'yetiskin',
  'yetiskinler',
  'nguoilon',
  'dorosli',
  'dospeli',
  'dospelych',
  'felnott',
  'felnottnek',
  'voksne',
  'voksen',
  'vuxna',
  'vuxen',
  'aikuisille',
  'aikuinen',
  'untukdewasa',
  'hanyadewasa',
};

/// Folds fullwidth ASCII (`ｔｏｋｅｎ`, `１８＋`, ideographic space) to
/// ASCII and drops invisible joiners / zero-width / null / control
/// characters. Credential names, genre labels and source ids are all
/// judged after this fold, so a spelling variant cannot launder any
/// of them past its wall.
String _foldInvisible(String value, {bool keepWhitespace = false}) {
  final buf = StringBuffer();
  for (final rune in value.runes) {
    if (rune >= 0xFF01 && rune <= 0xFF5E) {
      buf.writeCharCode(rune - 0xFEE0);
    } else if (rune == 0x3000) {
      buf.write(' ');
    } else if (rune == 0x200B ||
        rune == 0x200C ||
        rune == 0x200D ||
        // Word joiner and the invisible operators fold too:
        // tok\u2060en / fi\u2060le: are token / file:.
        rune == 0x2060 ||
        rune == 0x2061 ||
        rune == 0x2062 ||
        rune == 0x2063 ||
        rune == 0x2064 ||
        rune == 0x034F ||
        rune == 0x061C ||
        rune == 0x180E ||
        rune == 0xFEFF ||
        rune == 0x00AD ||
        (rune < 0x20 && !(keepWhitespace && (rune == 0x09 || rune == 0x0A || rune == 0x0D))) ||
        rune == 0x7F) {
      continue;
    } else {
      buf.writeCharCode(rune);
    }
  }
  return buf.toString();
}

/// Genre/tag classification survives the spellings sources actually use:
/// punctuation (`R.18`, `Hentai!`, `Adult (18+)`), emoji (🔞), fullwidth
/// (`18＋`, `ＮＳＦＷ`) and compounds (`18+ Only`, `NSFW! adult`). Tokens
/// are checked individually and joined; longer markers also match inside
/// a compound token (`nsfwadult`). Short markers (`18+`, `r18`, `xxx`)
/// only match as a token or the whole joined string, so an innocent
/// compound containing them by accident does not classify.
/// Latin diacritics fold to their base letters for genre judging, so
/// `yetişkin`, `người lớn` and `dorośli` land on their marker spellings
/// instead of splitting into innocent fragments at the accent.
String _foldDiacritics(String value) {
  const groups = {
    'a': 'àáâãäåāăąǎȁȃạảấầẩẫậắằẳẵặ',
    'c': 'çćĉċč',
    'd': 'ďđð',
    'e': 'èéêëēĕėęěȅȇẹẻẽếềểễệ',
    'g': 'ĝğġģ',
    'h': 'ĥħ',
    'i': 'ìíîïĩīĭįıǐȉȋịỉ',
    'j': 'ĵ',
    'k': 'ķ',
    'l': 'ĺļľŀł',
    'n': 'ñńņňŉŋ',
    'o': 'òóôõöøōŏőǒȍȏọỏốồổỗộớờởỡợơ',
    'r': 'ŕŗř',
    's': 'śŝşšș',
    't': 'ţťŧț',
    'u': 'ùúûüũūŭůűųǔȕȗụủứừửữựư',
    'y': 'ýÿŷỳỵỷỹ',
    'z': 'źżž',
  };
  final buf = StringBuffer();
  for (final rune in value.runes) {
    final ch = String.fromCharCode(rune);
    var replaced = false;
    for (final e in groups.entries) {
      if (e.value.contains(ch)) {
        buf.write(e.key);
        replaced = true;
        break;
      }
    }
    if (!replaced) buf.write(ch);
  }
  return buf.toString();
}

/// Korean negation normalization, applied to the compact genre before
/// the subject-ban, structural and `청불` judging below, so every
/// judge sees the same polarity:
///
/// - A double negation affirms what precedes it and is rewritten as
///   the affirmative copula: `청불이 아니지 않습니다`,
///   `청불이 아니라고 할 수 없습니다` — the verb between `아니라고`
///   and `수(는|도)없` is free but bounded (`주장할`/`보장할`/
///   `확신할`/`장담할`/`단언할`, any `…할` stem, also `볼`/`여길`/
///   `믿을`, `아니라고는 …`), and `금지하지 않는다고 할 수 없습니다`
///   likewise — `청불이 아닌 것은 아닙니다` (also the `또한`
///   particle and the bare `아님` tail, intensifier stacked alike:
///   `청불이 아닌 것 또한 결코 아닙니다`, `청불이 아닌 것은
///   절대로 결코 아님`),
///   `청불이 아닐 수 없습니다`, and the negated-verb forms
///   `금지하지 않지 않습니다` and `금지하지 않는 것은 아닙니다`
///   (also `않는 건/게`, past `않은 것은 …` and `하지 않았던 것은
///   아닙니다`), which affirm the verb itself, so an affirmed
///   allowing (`허용하지 않는 것은 아닙니다`, `허용하지 않았던 것은
///   아닙니다`) stays allowing. Affirming a lower floor stays a lower
///   floor (`12세 미만 시청불가가 아니지 않습니다` affirms only the
///   12 floor, which its own clause still excuses), and can-say-not
///   (`아니라고 주장할 수 있습니다`) is a single negation, untouched.
///   Negating a cannot (`청소년은 시청할 수 없는 것은 아닙니다`,
///   also `수 없었던 것은 …`) affirms the can instead, so it folds
///   to `수있습니다` before the cannot-say form below can claim its
///   `수없` — while `시청할 수 없습니다` itself stays a cannot.
///   An intensifier may sit between `것은` and `아닙니다` in either
///   form (`금지하지 않는 것은 결코 아닙니다`, `수 없는 것은
///   절대로 아닙니다`, `…것은 물론 아닙니다`, also `절대`/
///   `당연히`/`분명히`/`확실히`/`결단코`/`전혀`/`절대적으로`,
///   stacked alike `…것은 결코 절대로 아닙니다`); the `역시`
///   particle carries the slot like `또한`, and punctuation may
///   hug any part of the `것 또한` intensifier slot (`아닌 것,
///   또한 결코 아닙니다`, `아닌 것 또한, 전혀 아닙니다`)
///   without stranding the fold; it carries no
///   polarity of its own and is stripped in that slot only, so the
///   same slot in `아닌 것은 …` and the innocent
///   `금지된/불가한 것은 결코 아닙니다` judges alike. The copula
///   adnominal negates its noun the same way (`금지인 것은 결코
///   아닙니다`, `청불인 것은 아닙니다`): dropping `인 것은` leaves
///   the bare negated stem every judge already stands innocent —
///   after the double negations above have claimed their forms,
///   so `금지인 것은 아니라고 할 수 없습니다` still affirms.
/// - Negating an allowing nominal (`허용된/가능한/관람가인 것 또한
///   전혀 아닙니다`) is a ban and rewrites to the ban nominal,
///   judged with its subject like `금지된 것` itself; affirming a
///   non-allowing nominal (`허용하지 않는 것 또한 아니지
///   않습니다`) likewise. The `아니지 않습니다` fold runs before
///   the `수 없는/않는/아닌 것` folds, so it affirms the nominal
///   before it whole (`수 없는 것 또한 아니지 않습니다` affirms
///   the cannot, `아닌 것 또한 아니지 않습니다` the non-label)
///   instead of stranding a `지않` tail. The `조차`/`마저`/`까지`
///   particles (also `조차도`/`마저도`/`까지도`) carry the `것`
///   slot like `또한`/`역시` in every fold, and `단연코`/`도무지`/
///   `추호도`/`조금도` join the stripped intensifiers. Those
///   particles stack with a topic/`도`/`만` tail (`것조차는`,
///   `것마저는`, `것까지는`, `것역시도`, `것또한도`, `것역시는`,
///   `것또한은`, `것만은`, `건조차는` alike) and carry the slot
///   whole, longest spelling first, in the intensifier strip and
///   every fold below. `작품` is a nominal of the same class as
///   `것`/`건`/`게` in every slot (`허용된 작품이 아닙니다` is the
///   ban `허용된 것은 아닙니다` is, `금지된 작품이 아닙니다` the
///   innocent negation, `허용하지 않는 작품입니다` the affirmed
///   non-allowing), and the mirror adnominal negates its ban the
///   same way (`금지된/불가한/금지인/청불인/수 없는 것이 아닌
///   작품` stands innocent, while the allowing mirror
///   `허용된 것이 아닌 작품` stays the ban and a further negation
///   of the mirror, `…것이 아닌 작품이 아닙니다` / `…작품일 수
///   없습니다`, affirms the ban again).
/// - Allowing in another tense (`허용할/허용했던/허용되었던/허용될/
///   가능했던 작품이 아닙니다`, mirror `…것이 아닌 작품` alike) and
///   a non-allowing predicate (`가능하지/허용하지 않습니다`) is
///   the ban `허용되지` is, judged with their
///   minor subject, while negating that predicate
///   (`가능하지 않은 작품이 아닙니다`) stands innocent; a direct
///   allowing label negated (`청소년 관람가 아닙니다`, `관람가는
///   결코 아닙니다`, `시청 허용은 결코 아닙니다`) is the same ban.
///   Ban nominals in another tense (`금지되는/금지할/금지했던/
///   금지되었던/금지될/불가능한 작품이 아닙니다`, `청불이었던
///   작품이 아닙니다`, mirrors alike) stand innocent negated, as
///   does a direct ban label through intensifier, punctuation or
///   bare `만` (`청불은 결코 아닙니다`, `청불, 아닙니다`,
///   `[청불] 아닙니다`, `청불만 아닙니다`, `시청금지, 아닙니다`)
///   and a negated impossible (`불가능하지 않습니다`); affirming
///   any of those labels, or double-negating them, stays adult.
/// - A single negation keeps its stem whatever particle carries it:
///   `청불조차 아니에요`, `청불 등급으로는 아닙니다` (also
///   `으로서는`, `마저`/`까지`/`만은`, `이라고는`) normalize to the
///   bare `아니`/`아닙`/`아님` tail the judges already recognize.
///   The adnominal `아닌` (`청불이 아닌 작품`) is `아`+`닌`, not an
///   `아니` prefix, so it folds to the stem too — after the double
///   negation above has claimed `아닌 것은 아닙니다`.
/// - Stem spellings normalize before every fold, symmetrically for
///   allowing and ban stems, so no fold needs each spelling: the
///   past adnominal `허용한/금지한/금한` to `…하는`, `허용하였던/
///   가능하였던/금지하였던/불가능하였던` to `…했던`, the copula
///   past without `이` (`관람가였던/허용였던/가능였던` allowing,
///   `청불였던/금지였던/관람불가였던/불가능였던` ban) to `…이었던`,
///   the contracted `가능하진/허용하진/불가능하진/금지하진/
///   금하진/불가하진` to `…하지는`, the short ban stems
///   `금하였던/금했던/금할` and `불가하였던/불가했던/불가할` to
///   the full `금지했던/금지할` and `불가능했던/불가능할`, and
///   the contracted `않진`/`아니진` to `않지는`/`아니지는` (the
///   double negations affirm the underlying predicate, never
///   the negated surface: `불가능하진 않지 않습니다` affirms
///   the impossible and `금지하진 않은 작품이 아닙니다`
///   affirms the ban, both adult, while `가능하진 않지
///   않습니다` affirms the allowing and stands innocent). The
///   direct `가능`
///   label negates like `관람가`/`허용` (`가능이/가능은 결코/가능/
///   가능도/가능만/가능조차는 아닙니다` is the ban), guarded so
///   `불가능 아닙니다` stands innocent, and `…일 리/수` plus the
///   shared cannot slot (`조차도`/`마저도`/`까지도`/`조차`/
///   `마저`/`까지`/`가`/`는`/`도`/`만`, slot punctuation and
///   stacked intensifiers, `정말(로)`/`진짜(로)`/`명백히` among
///   them) before `없습니다` — likewise the `않을`/`아닐` guards
///   and the mirror guard — and `…이라·라 할 수 없습니다`
///   negate a label or nominal exactly like `…일 수 없습니다` /
///   `…이라고 할 수 없습니다`, in both directions (`관람가일
///   리조차 없습니다` the ban, `청불일 리도 결코 없습니다`
///   innocent). `영화`/`애니메이션`/`영상` are nominals of the
///   `작품` class in every slot, and `이라곤`/`라곤` carry a
///   direct label like `이라고는` (`관람가이라곤 아닙니다` the
///   ban, `청불라곤 아닙니다` innocent). Cannot-prohibit
///   (`금지할/금할 수 없습니다`, `금지할 수 없는 작품입니다`)
///   canonicalizes to the allowing before any judge, while
///   cannot-allow stays the ban, through the stacked slot
///   (`수조차는/수마저는/수까지는/수만은/수조차만`, `수 도저히/
///   도대체/아예/하나도`, `수조차 도저히`, punctuation between
///   the particle and its `만` tail (`수 (조차)만/수조차 (만)/
///   수조차,만/수 (마저)만은/수까지,만은/수조차만,은/
///   수조차만(은)/수 (조차만)은/수마저만,는`, label/nominal/
///   `않을`/`아닐`/mirror slots alike), zero-width alike), bracketed `수`
///   with the particle outside (`허용할 (수)조차는/[수]마저는/
///   수 (조차는) 없습니다` the ban, `금지할 (수)조차는`
///   innocent) and bracketed `할` (`금지(할) 수 없습니다`
///   innocent alike); must-be-able flips both (`허용될/가능할/
///   허용할 수/리 없으면(은/는/도)/없으면,은/없으면 (도)/
///   없어서야/없으면야/없어서는/없어선/없이는/없인`,
///   intensifier
///   (`반드시/꼭/무조건/기필코/필히/기어코/기어이/마땅히/응당`
///   among them, shared with the cannot guard, `도통` likewise
///   in the cannot/nominal/label slots) or punctuation before
///   `안`, `안 됩니다`/`안 돼요`/`안 되는 작품입니다` innocent,
///   the `금지될/불가능할/금지할/금할/불가할` mirror the ban,
///   folded explicitly like the double-negated cannot
///   (`허용될/가능할 수/리 없지(조차/마저/까지)(은/는/도/만(은/는/도))`,
///   punctuation hugging `없지` and its particle alike
///   (`없지,조차/없지 (조차)/없지—마저도/없지,도`), the `또한`
///   slot before `않` scoped to this fold and its guard only
///   (never the shared intensifier, so nominal/label slots are
///   untouched), `결코 않습니다` innocent, its ban mirror
///   adult), never
///   left to a judge coincidence). Verb
///   `할`/`될 리`/`수` folds symmetrically through
///   the same slot (`가능할/허용할/허용될 리조차,만/아예/하나도
///   없습니다` and `허용될/가능할 수조차만,은/수 도통 없습니다`
///   the ban with its minor subject, `불가능할/
///   금지할/금지될 리 없습니다` and `금지될/불가능할 수
///   없습니다` innocent), guarded so `…리/수 없는 작품이
///   아닙니다` and the mirror flip back in both directions
///   and a lower floor stands. `…하지 않다고(는) 할 수
///   없습니다` affirms its predicate explicitly
///   (`가능하지 않다고는 …` innocent, `금지하지 않다고는 …`
///   the ban), guarded so can-say-not keeps its polarity.
String _koNormalizeNegation(String compact) {
  const ending = r'(?:습니다|아요|어요|으며|다고|지만|지요|네요|다|는|을|은|죠)?';
  // Punctuation hugging the `것 또한` intensifier slot (`것, 또한
  // 결코 …`, `것 또한, 전혀 …`): the same complete set the
  // subject-ban construction allows, tolerated inside the slot
  // only so it cannot strand a fold below.
  const punct =
      r'[:：,，、·・\-—–_/()\[\]{}<>「」『』!！?？.。~…;；"“”‘’`\u0027|•*※»▶]*';
  // Nominals carrying the predicate slot in every fold below:
  // `작품`/`영화`/`애니메이션`/`영상` are of the same class as
  // `것`/`건`/`게`.
  const nominal = r'(?:애니메이션|영화|영상|작품|것|건|게)';
  // Particles carrying the nominal slot in every fold below
  // (`것조차 결코 아닙니다`, `것마저도 아닙니다` alike), longest
  // spellings first so a stacked spelling is consumed whole:
  // `조차`/`마저`/`까지`/`또한`/`역시` stack with an
  // `은`/`는`/`도` tail or a `만` tail with its own
  // `은`/`는`/`도` (`것조차는`, `것또한도`, `것역시는`,
  // `것역시만은`, `것또한만은`, `것조차만은` alike), slot
  // punctuation hugging inside the stack alike (`것역시,도`,
  // `것(역시)도`, `것역시(도)`, `것또한,만은`, `것마저,만은`),
  // and `만` with `은`/`는`/`도` (`것만은`), beside the
  // bare topic/subject/`도` and `으로(서는)`/`이라고는`/`이라도`
  // carriers. This one spelling carries the label, mirror,
  // nominal and direct-tail slots and every guard inheriting
  // it, so a bare `관람가 역시만은 아닙니다` (the ban) and
  // `청불 역시만은 아닙니다` (innocent) judge alike.
  const particle =
      '(?:조차도|마저도|까지도|조차|마저|까지|또한|역시)$punct'
      '(?:만$punct(?:은|는|도)?|은|는|도)?'
      '|만$punct(?:은|는|도)?|으로서는|으로는|으로|로서는|로는|로'
      '|이라고는|이라곤|라고는|라곤|이라도|라도|은|는|이|가|도';
  const intensifier =
      r'(?:결코|절대적으로|절대로|절대|물론|당연히|분명히|확실히|결단코|전혀|단연코|도무지|추호도|조금도|정말로|진짜로|정말|진짜|명백히|도저히|도대체|아예|하나도|반드시|무조건|기필코|꼭|도통|필히|기어코|기어이|마땅히|응당)';
  // Shared stack token: `또한`/`역시` carrying an
  // `은`/`는`/`도` tail or a `만` tail with its own
  // `은`/`는`/`도` (`역시도`/`또한도`/`역시는`/`역시만은`),
  // slot punctuation hugging inside the token alike
  // (`역시,도`, `(역시)도`, `역시(도)`, `또한,만은`,
  // `역시,만은`), or a bare intensifier. Spelled once so
  // every stack below — the mirror/label/nominal/direct
  // intensifier slot, the `cannotSlot` tail, the
  // double-negated-cannot slot, and the must fold plus its
  // guard — consumes the same stacked spelling whole in
  // both directions (`관람가 결코 역시,도 아닙니다` the
  // ban, `청불 결코 역시,도 아닙니다` innocent,
  // `허용할 수 결코 또한,만은 없습니다` the cannot,
  // `허용될 수 없으면 결코 역시,도 안 됩니다` the must).
  const stackToken =
      '(?:(?:또한|역시)$punct(?:만$punct(?:은|는|도)?|은|는|도)?'
      '|$intensifier)';
  // Intensifier stack in the mirror/label/nominal/direct
  // slots: stacked intensifiers and `또한`/`역시` tokens in
  // either order, and a bare stack token with no intensifier
  // before it alike (`것 결코 역시도 아닌 작품`, `청불 결코
  // 또한도 아닙니다`, `관람가 물론 역시는 아닙니다`, and
  // bare `것이 아닌 역시도 작품`, `관람가 역시만은
  // 아닙니다`, `허용된 작품 또한만은 아닙니다`). The strip
  // below still leaves the `아니` of `아니지` in place, so a
  // bare `것 또한 아니지 않습니다` reaches the `아니지`
  // fold below whole and affirms its nominal in both
  // directions, never stranded as a single negation.
  const intensifierAlso = '(?:$stackToken$punct)*';
  // Shared slot after `리`/`수` in every cannot form below
  // (label, nominal, `않을`, `아닐`, mirror guard alike):
  // slot punctuation before the particle (the closing bracket
  // of `(수)조차는`/`[수]마저는`, the opening bracket of
  // `수 (조차는)`), an optional `조차`/`마저`/`까지`/`만`
  // particle stacking an `은`/`는`/`도`/`만` tail, slot
  // punctuation hugging between particle and tail alike
  // (`수조차는/수마저는/수까지는/수만은/수조차도/수조차만/
  // 수마저만/수까지만`, `수 (조차)만/수조차 (만)/수조차,만/
  // 수 (마저)만은/수까지,만은/수만,은`, punctuation between
  // the `만` tail and its `은`/`는`/`도` alike (`수조차만,은/
  // 수조차만(은)/수 (조차만)은/수마저만,는`), a bare
  // `가`/`는`/`도`, slot punctuation and stacked intensifiers
  // (`도저히`/`도대체`/`아예`/`하나도`/`도통` among them, shared with
  // every intensifier slot) carry no
  // polarity (`일 리조차/수마저/리도 결코/수조차 도저히/리,
  // 없습니다` negate like `일 리 없습니다`). The noun itself
  // may be bracketed the same way (`관람가일 (리)조차는
  // 없습니다` the ban, `청불일 (리)조차는` innocent).
  // A `또한`/`역시` particle or stack rides this slot too
  // (`수 또한/리 또한/수 역시/수 결코 또한/수조차 또한/수만
  // 또한/수조차만 또한`), scoped here and to every guard
  // inheriting it.
  const cannotSlot =
      '$punct(?:(?:조차|마저|까지|만)$punct(?:만$punct(?:은|는|도)?|은|는|도)?'
      '|또한$punct(?:만$punct(?:은|는|도)?|은|는|도)?'
      '|역시$punct(?:만$punct(?:은|는|도)?|은|는|도)?'
      '|가|는|도)?$punct(?:$stackToken$punct)*';
  const cannotNoun = '$punct(?:리(?:수)?|수)';
  var out = compact;
  // Stem normalization before every fold below, symmetric for
  // allowing and ban stems: past adnominal `허용한/금지한/금한`
  // to the `…하는` nominal, `…하였던` to `…했던`, copula past
  // without `이` (`관람가였던/허용였던/가능였던`,
  // `청불였던/금지였던/관람불가였던/불가능였던`) to `…이었던`,
  // and contracted `가능하진/허용하진/불가능하진/금지하진/
  // 금하진/불가하진` to `…하지는`. Scoped to these stems only;
  // the `하진` double negations below affirm the underlying
  // predicate (`가능하진 않지 않습니다` the allowing,
  // innocent; `금지하진 않은 작품이 아닙니다` the ban, adult).
  out = out.replaceAllMapped(
    RegExp(r'(허용|금지|금)한'),
    (m) => '${m.group(1)}하는',
  );
  out = out.replaceAllMapped(
    RegExp(r'(불가능|허용|가능|금지)하였던'),
    (m) => '${m.group(1)}했던',
  );
  out = out.replaceAllMapped(
    RegExp(r'(관람가|불가능|허용|가능|청불|금지|불가)였던'),
    (m) => '${m.group(1)}이었던',
  );
  out = out.replaceAllMapped(
    RegExp(r'(불가능|가능|허용|금지|불가|금)하진'),
    (m) => '${m.group(1)}하지는',
  );
  // Short ban stems in another tense normalize to the full stem
  // every fold and judge already knows, symmetrically with
  // `금지`/`불가능`: `금하였던/금했던/금할` to `금지했던/금지할`
  // and `불가하였던/불가했던/불가할` to `불가능했던/불가능할`,
  // so the affirmed (`금했던 작품입니다` the ban), negated
  // (`불가할 작품이 아닙니다` innocent) and mirror forms judge
  // alike. The contracted `않진`/`아니진` expand to
  // `않지는`/`아니지는` before every fold, so the double
  // negations (`불가능하지 않진 않습니다`, `청불은 아니진
  // 않습니다` adult; `가능하지 않진 않습니다`, `관람가는
  // 아니진 않습니다` innocent) fold like the full spelling.
  out = out.replaceAll(RegExp(r'(?<!상)금(?:하였던|했던)'), '금지했던');
  out = out.replaceAll(RegExp(r'(?<!상)금할'), '금지할');
  out = out.replaceAll(RegExp(r'불가(?:하였던|했던)'), '불가능했던');
  out = out.replaceAll('불가할', '불가능할');
  out = out.replaceAll('않진', '않지는');
  out = out.replaceAll('아니진', '아니지는');
  // Intensifier between `것은`/`건은`/`게` and `아닙니다`
  // (`결코`/`절대적으로`/`절대로`/`절대`/`물론`/`당연히`/`분명히`/
  // `확실히`/`결단코`/`전혀`/`단연코`/`도무지`/`추호도`/`조금도`/
  // `아예`/`하나도`,
  // stacked `결코 절대로` alike, the `역시`/`조차`/`마저`/`까지`
  // particles and slot punctuation alike) emphasizes the copula
  // negation without changing its polarity, in both
  // `…않는 것은 아닙니다` and `…수 없는 것은 아닙니다` (and the
  // same slot in `아닌 것은 …`, `금지된 것은 …`, `금지인 것은
  // …`): strip it in that slot only, so every judge below sees
  // the bare `것은 아니…` tail. `절대적으로`/`절대로` precede
  // `절대` so the longer spelling is consumed whole, never
  // leaving `적으로`/`로`.
  out = out.replaceAllMapped(
    RegExp(
      '(애니메이션|영화|영상|작품|것|건|게)$punct($particle)?$punct'
      '$intensifierAlso'
      '(아닌|아니|아닙|아님)',
    ),
    (m) => '${m.group(1)}${m.group(2) ?? ''}${m.group(3)}',
  );
  // `…것 또한 아니지 않습니다` affirms the nominal before it
  // whole: folding `아니지않` to `입니다` first keeps the
  // `수 없는/않는/아닌 것` folds below from consuming its `아니`
  // and stranding a `지않` tail (`청소년은 시청할 수 없는 것 또한
  // 아니지 않습니다` affirms the cannot and stays adult, while
  // `청불이 아닌 것 또한 전혀 아니지 않습니다` and `금지하지 않는
  // 것 또한 아니지 않습니다` affirm the non-ban and stand; the
  // `금지인 것은 아니지 않습니다` ban affirms the same way).
  out = out.replaceAll(RegExp(r'아니지(?:는|도)?않' + ending), '입니다');
  // `…작품일 수 없습니다` / `…것이라고 할 수 없습니다` (cannot be /
  // cannot say the nominal) negate the nominal exactly like
  // `…작품이 아닙니다`, so they canonicalize to that tail before
  // the stem folds below judge it: `허용된 작품일 수 없습니다`
  // is the ban, `금지된 작품이라고 할 수 없습니다` the innocent
  // negation, and `금지된 것이 아닌 작품일 수 없습니다` becomes
  // `…아닌 작품이 아닙니다`, which the `아닌` double negation
  // below affirms back to the ban.
  out = out.replaceAllMapped(
    RegExp(
      '($nominal)$punct(?:(?:이)?(?:라고|라곤|라)(?:는|만은|도)?'
      '(?:(?:(?!아니|않|라고)[가-힣]){0,6}할|볼|여길|믿을)?$punct수$cannotSlot없'
      '|일$cannotNoun$cannotSlot없)$ending',
    ),
    (m) => '${m.group(1)}이아닙니다',
  );
  // `…하지 않다고 할 수 없는 nominal이 아닌 nominal` negates
  // the whole cannot-say nominal, flipping the affirmed
  // predicate back: `가능하지/허용하지 않다고 할 수 없는
  // 것이 아닌 영화` (also `건이 아닌 작품`, `애니메이션`/
  // `영상` alike) is the ban, `불가능하지/금지하지 않다고 할
  // 수 없는 것이 아닌 영화` stands innocent. Folded explicitly
  // before the can-say fold below, whose guard would otherwise
  // strand it for the `수 없는 것` fold to flip wrongly; a
  // further negation of the outer nominal keeps its polarity.
  out = out.replaceAll(
    RegExp(
      '(?<!불)(?:가능하지|허용하지)(?:는|도)?않다고(?:는)?'
      '(?:(?:(?!아니|않|라고)[가-힣]){0,6}할|볼|여길|믿을)?'
      '$punct수$cannotSlot없(?:는|던|었던)$punct$nominal$punct'
      '(?:$particle)?$punct(?:$intensifierAlso)?아닌$punct'
      '(?:$intensifierAlso)?$nominal'
      '(?!(?:$punct(?:$particle)?$punct(?:$intensifierAlso)?'
      '(?:아니|아닙|아님|아닐|일$cannotNoun$cannotSlot없)))',
    ),
    '금지된것은입니다',
  );
  out = out.replaceAll(
    RegExp(
      '(?:불가능하지|금지하지|금하지|불가하지)(?:는|도)?않다고(?:는)?'
      '(?:(?:(?!아니|않|라고)[가-힣]){0,6}할|볼|여길|믿을)?'
      '$punct수$cannotSlot없(?:는|던|었던)$punct$nominal$punct'
      '(?:$particle)?$punct(?:$intensifierAlso)?아닌$punct'
      '(?:$intensifierAlso)?$nominal'
      '(?!(?:$punct(?:$particle)?$punct(?:$intensifierAlso)?'
      '(?:아니|아닙|아님|아닐|일$cannotNoun$cannotSlot없)))',
    ),
    '허용됩니다',
  );
  // `…하지 않다고(는) 할 수 없습니다` (cannot say the negated
  // predicate) affirms the predicate itself, explicitly before
  // the can-say fold below and the non-allowing/negated-impossible
  // folds can claim its first `않`: `가능하지/허용하지 않다고는
  // 할 수 없습니다` affirms the allowing and stands innocent,
  // `불가능하지/금지하지 않다고는 할 수 없습니다` affirms the
  // ban. The can-say-not guard keeps `…않다고 할 수 없는 것은
  // 아닙니다` a double negation of the opposite polarity, and
  // can-say-not itself (`…않다고 할 수 있습니다`) never matches.
  out = out.replaceAll(
    RegExp(
      '(?<!불)(?:가능하지|허용하지)(?:는|도)?않다고(?:는)?'
      '(?:(?:(?!아니|않|라고)[가-힣]){0,6}할|볼|여길|믿을)?'
      '$punct수$cannotSlot없$ending'
      '(?!(?:는|던|었던)?$punct$nominal$punct(?:$particle)?$punct'
      '(?:$intensifierAlso)?(?:아니|아닙|아님))',
    ),
    '허용됩니다',
  );
  out = out.replaceAll(
    RegExp(
      '(?:불가능하지|금지하지|금하지|불가하지)(?:는|도)?않다고(?:는)?'
      '(?:(?:(?!아니|않|라고)[가-힣]){0,6}할|볼|여길|믿을)?'
      '$punct수$cannotSlot없$ending'
      '(?!(?:는|던|었던)?$punct$nominal$punct(?:$particle)?$punct'
      '(?:$intensifierAlso)?(?:아니|아닙|아님))',
    ),
    '금지된것은입니다',
  );
  // `…것은 아니라고 할 수 없습니다` affirms the nominal before
  // it whole, so it folds before the `수 없는/않는 것` folds
  // below can claim its `아니` prefix (`금지하지 않는 것은
  // 아니라고 할 수 없습니다` affirms the non-ban and stands,
  // `수 없는 것은 아니라고 할 수 없습니다` affirms the cannot).
  // The can-say-not form is guarded out: `아니라고 할 수 없는
  // 것은 아닙니다` is a single negation, claimed by the
  // `수 없는 것은 아닙니다` fold below instead.
  out = out.replaceAll(
    RegExp(
      '(?:아니라고|아니라|않는다고)(?:는|만은|도)?'
      '(?:[가-힣]{0,6}할|볼|여길|믿을)?$punct수$cannotSlot없$ending'
      '(?!(?:는|던|었던)?$punct$nominal$punct(?:$particle)?$punct'
      '(?:$intensifierAlso)?(?:아니|아닙|아님))',
    ),
    '입니다',
  );
  // `…수 없는 것은 아닙니다` negates a cannot, affirming the can:
  // folding it to `수있습니다` first keeps the cannot-say form
  // below from claiming its `수없` (`청불이 아니라고 할 수 없는
  // 것은 아닙니다` is can-say-not, a single negation).
  out = out.replaceAll(
    RegExp(
      '수없(?:는|던|었던)$punct$nominal$punct(?:$particle)?$punct(?:아니|아닙|아님)$ending',
    ),
    '수있습니다',
  );
  // `금지하지 않는 것은 아닙니다` affirms the negated verb: rewriting
  // the `않는 것은 아니…` tail as `합니다` leaves the ban verb with
  // no negation tail for any judge to excuse. The past adnominal
  // `하지 않았던 것은 아닙니다` affirms it the same way.
  // Negating a passive non-allowing (`허용되지 않은 작품이
  // 아닙니다`) affirms the allowing, and negating a passive
  // non-ban (`금지되지 않은 작품이 아닙니다`) affirms the ban:
  // the generic `않는 것은 아니…` fold below would strand the
  // `허용되지` ban stem, so both canonicalize first.
  out = out.replaceAll(
    RegExp(
      '허용되지않(?:는|은|던|았던)$punct$nominal$punct(?:$particle)?$punct(?:아니|아닙|아님)$ending',
    ),
    '허용됩니다',
  );
  out = out.replaceAll(
    RegExp(
      '금지되지않(?:는|은|던|았던)$punct$nominal$punct(?:$particle)?$punct(?:아니|아닙|아님)$ending',
    ),
    '금지된것은입니다',
  );
  // Negating a non-ban nominal (`금지하지는/금하지는/불가하지는
  // 않은 작품이 아닙니다`, contracted `금지하진 않은 …`
  // normalized above) affirms the ban: canonicalize before the
  // generic `않는 것은 아니…` fold below can strand a
  // `금지하지는` tail every judge would excuse as a negated ban.
  out = out.replaceAll(
    RegExp(
      '(?:금지하지|금하지|불가하지)(?:는|도)?않(?:는|은|던|았던)'
      '$punct$nominal$punct(?:$particle)?$punct(?:아니|아닙|아님)$ending',
    ),
    '금지된것은입니다',
  );
  out = out.replaceAll(
    RegExp(
      '않(?:는|은|던|았던)$punct$nominal$punct(?:$particle)?$punct(?:아니|아닙|아님)$ending',
    ),
    '합니다',
  );
  // The second slot carries a bare stack token alike
  // (`…것이 아닌 역시도 작품 역시만은 아닙니다` affirms the
  // mirror whole, `…것이 아닌 역시도 작품일 수 없습니다`
  // through the nominal fold above), so the mirror and
  // can-say guards below never excuse a further negation.
  out = out.replaceAll(
    RegExp(
      '아닌$punct(?:$intensifierAlso)?$nominal$punct(?:$particle)?$punct'
      '(?:$intensifierAlso)?(?:아니|아닙|아님)$ending',
    ),
    '입니다',
  );
  out = out.replaceAll(
    RegExp('아닐$cannotNoun?$cannotSlot없$ending'),
    '입니다',
  );
  // Negated-verb double negation: `금지하지 않지 않습니다` affirms
  // the ban; dropping the inner `않지않` leaves the ban verb with no
  // negation tail for any judge to excuse.
  // `가능하지/허용하지 않지 않습니다` (contracted `않진`
  // normalized above) double-negates the non-allowing predicate
  // itself, affirming the allowing: canonicalize to the allowing
  // before the generic `지않지않` fold below strands a bare
  // allowing stem, and before the non-allowing fold below can
  // claim its first `않`.
  out = out.replaceAll(
    RegExp(
      r'(?<!불)(?:가능하지|허용하지)(?:는|도)?않지(?:는|도)?않' + ending,
    ),
    '허용됩니다',
  );
  // `불가능하지는 않지 않습니다` (also contracted `불가능하진
  // 않지 않습니다`, normalized above) affirms the impossible
  // the same way, before the negated-impossible fold below can
  // claim its first `않`.
  out = out.replaceAll(
    RegExp(r'불가능하지(?:는|도)?않지(?:는|도)?않' + ending),
    '금지된것은입니다',
  );
  // `금지하지는/금하지는/불가하지는 않지 않습니다` (contracted
  // `금지하진 않지 않습니다` alike) affirms the ban verb.
  out = out.replaceAll(
    RegExp(
      r'(?:금지하지|금하지|불가하지)(?:는|도)?않지(?:는|도)?않' + ending,
    ),
    '금지된것은입니다',
  );
  out = out.replaceAll('지않지않', '지');
  // Negating an allowing nominal is a ban: `미성년자 시청이 허용된
  // 것 또한 전혀 아닙니다`, `청소년 관람이 가능한 것은 아닙니다`
  // and `미성년자 관람가인 것 또한 전혀 아닙니다` rewrite to the
  // ban nominal every judge already classifies with its minor
  // subject (a lower floor's negated allowing, `12세 미만 시청이
  // 허용된 것은 아닙니다`, carries no minor subject and stands).
  // This runs after the `아닌 것` double negation above, so
  // `허용된 것이 아닌 것 아닙니다` still affirms the allowing
  // (the adnominal `허용된 것이 아닌 작품` is the single
  // negation and rewrites like the copula forms),
  // and after the `아니지 않습니다` fold, so `허용된 것 또한
  // 아니지 않습니다` affirms it too.
  out = out.replaceAll(
    RegExp(
      '(?<!불)(?:허용된|허용되는|허용하는|허용되었던|허용했던|허용하였던|허용할|허용될|가능한|가능했던|가능하였던|가능할|관람가인|허용인|가능인|허용이었던|가능이었던|관람가이었던)$punct$nominal$punct(?:$particle)?$punct(?:아니|아닙|아님|아닌)$ending',
    ),
    '금지된것은입니다',
  );
  // Negating a can (`청소년이 시청할 수 있는 작품이 아닙니다`,
  // `수 있는 것이 아닌 작품`) is the same ban, judged with its
  // subject like the allowing nominal above.
  out = out.replaceAll(
    RegExp(
      '수있(?:는|던|었던)$punct$nominal$punct(?:$particle)?$punct(?:아니|아닙|아님|아닌)$ending',
    ),
    '금지된것은입니다',
  );
  // Negating a banning verb nominal (`미성년자 시청을 금지하는
  // 작품이 아닙니다`, `금지하는 것이 아닌 작품`) stands innocent
  // like `금지된 것은 아닙니다`: dropping the verb nominal leaves
  // the bare negated stem. This runs after the `아닌` double
  // negation above, so `금지하는 것이 아닌 작품이 아닙니다`
  // still affirms the banning.
  out = out.replaceAll(
    RegExp(
      '(?:금지하는|금지되는|금지되었던|금지했던|금지하였던|금지할|금지될|금하는|불가하는|불가능한|불가능했던|불가능할|불가능이었던|금지이었던|불가이었던|청불이었던)$punct$nominal$punct(?:$particle)?$punct(?:아니|아닙|아님|아닌)$ending',
    ),
    '금지아닙니다',
  );
  // Affirming a non-allowing nominal is the same ban:
  // `미성년자 시청을 허용하지 않는 것 또한 아니지 않습니다`
  // (folded to `…것또한입니다` above) and the literal
  // `허용하지 않는 것입니다` rewrite alike, while
  // `허용하지 않는 것은 아닙니다` above still affirms the
  // allowing and stands.
  out = out.replaceAll(
    RegExp(
      '허용하지않(?:는|은|던|았던)$punct$nominal$punct(?:$particle)?$punct(?:$intensifierAlso)?입니다',
    ),
    '금지된것은입니다',
  );
  // Mirror adnominal: `…것이 아닌 작품` (also `건`/`게`/`작품` on
  // either side, stacked particle and intensifier alike) negates
  // the nominal before it, so a ban mirror stands innocent
  // (`금지된/불가한/금지인/청불인/수 없는 것이 아닌 작품`), an
  // allowing mirror was already claimed as the ban above
  // (`허용된 것이 아닌 작품`), and the verb mirrors keep their
  // polarity (`허용하지/허용되지 않는 것이 아닌 작품` innocent,
  // `금지하지/금지되지 않는 것이 아닌 작품` the ban, `아닌 것이
  // 아닌 작품` affirming the label). This runs after the `아닌`
  // double negation and the `일/이라고 수 없습니다` fold above,
  // so a further negation of the mirror (`…것이 아닌 작품이
  // 아닙니다`, `…작품일 수 없습니다`) has already affirmed the
  // ban and is never excused here; the lookahead keeps any
  // unclaimed predicate negation from being excused either.
  const mirrorTail =
      '$punct$nominal$punct(?:$particle)?$punct(?:$intensifierAlso)?'
      '아닌$punct(?:$intensifierAlso)?$nominal'
      '(?!(?:$punct(?:$particle)?$punct(?:$intensifierAlso)?'
      '(?:아니|아닙|아님|아닐|일$cannotNoun$cannotSlot없)'
      '|$punct(?:이)?(?:라고|라곤|라)(?:는|만은|도)?'
      '(?:(?:(?!아니|않|라고)[가-힣]){0,6}할|볼|여길|믿을)?$punct수$cannotSlot없))';
  out = out.replaceAll(RegExp('아닌$mirrorTail'), '입니다');
  out = out.replaceAll(
    RegExp(
      '(?<!불)(?:허용하지|허용되지|가능하지)(?:는|도)?않(?:는|은|던|았던)$mirrorTail',
    ),
    '허용됩니다',
  );
  out = out.replaceAll(
    RegExp(
      '(?:금지하지|금지되지|금하지|불가하지|불가능하지)(?:는|도)?않(?:는|은|던|았던)$mirrorTail',
    ),
    '금지된것은입니다',
  );
  out = out.replaceAll(
    RegExp('수없(?:는|던|었던)$mirrorTail'),
    '수있습니다',
  );
  out = out.replaceAllMapped(
    RegExp('(금지된|불가한)$mirrorTail'),
    (m) => '${m.group(1)}것은아닙니다',
  );
  out = out.replaceAll(RegExp('인$mirrorTail'), '아닙니다');
  // Cannot-allow is the ban and cannot-prohibit stands
  // innocent, symmetric through the shared `수` slot and the
  // shared ending plus its plain forms (`없어`/`없답니다`/
  // `없었던`): `허용할 수만/수도/수는/수가/수,/수 정말/
  // 수조차도/수마저도/수까지도/수조차 정말 없습니다` and
  // `허용할 수 없어/없죠/없답니다` canonicalize to the ban
  // nominal before any judge, so the slot cannot strand the
  // `수없` the judges look for, while `금지할/금할 수만
  // 없습니다`, `금지할 수 없어/없죠/없네요/없답니다/없으며/
  // 없다고/없지만/없지요` and `금지할 수조차 없죠`
  // canonicalize to the allowing. The guards keep the double
  // negations out in both directions: `허용할/금지할 수 없는
  // 작품이 아닙니다`, `…것이 아닌 작품` (can allow / can
  // prohibit) and `…수 없지 않습니다` never fold here.
  const cannotEnding = '(?:답니다|어요|어|었던|던)?$ending';
  // Shared double-negated-cannot tail (`없지` + this + `않`),
  // spelled once so the folds below and the cannot guard can
  // never drift apart: slot punctuation may hug `없지` and its
  // particle (`없지,조차/없지 (조차)/없지—마저도/없지,도`), the
  // `조차`/`마저`/`까지` particle stacks an `은`/`는`/`도` tail
  // or a `만` tail with its own `은`/`는`/`도` (`없지조차만/
  // 없지마저만/없지조차만은`, punctuation between particle,
  // `만` and its tail alike), a bare `는`/`도` carries it too,
  // and stacked intensifiers — plus `또한`, scoped to this
  // slot and its guard only, never the shared intensifier, so
  // the nominal/label/`수` slots keep their own `또한`
  // particle reading — carry no polarity before `않`.
  // Longest spellings first, so a stacked tail is consumed
  // whole.
  // A bare `만`/`역시` carries the tail too (`없지 만은/
  // 없지,만은/없지 (만)/없지—만도/없지 만 또한/없지 역시도/
  // 없지 (역시)`; `없지만은` read inside this `없지…않` frame
  // only), and `또한`/`역시` stack before the particle as
  // well as after it (`없지 또한 조차/없지조차 역시/
  // 없지조차만 역시`).
  const dblnegSlot =
      '$punct(?:$stackToken$punct)*'
      '(?:(?:조차|마저|까지)$punct'
      '(?:만$punct(?:은|는|도)?|은|는|도)?'
      '|만$punct(?:은|는|도)?'
      '|역시$punct(?:만$punct(?:은|는|도)?|은|는|도)?'
      '|또한$punct(?:만$punct(?:은|는|도)?|은|는|도)?'
      '|는|도)?'
      '$punct(?:$stackToken$punct)*';
  // Shared must-be-able tail after `없`, likewise spelled once
  // for the must folds and the guard: punctuation may hug
  // between `없으면` and its `은`/`는`/`도` (`없으면,은/
  // 없으면 (도)/없으면—는`), and `없어서야`/`없으면야` flip
  // like `없어서는`/`없이는`, longest spellings first. The
  // guard spelling adds `서야`, the same tail seen after the
  // cannot ending has claimed its `어` (`없어` + `서야`), so
  // no parse of `없어서야` slips past the guard into a cannot
  // fold.
  // The `야` tail stacks `말로`/`는`/`도`/`만은`
  // (`없어서야말로/없으면야말로/없어서야는/없으면야는/도/만은`)
  // and a `조차(도)`/`마저`/`까지`/`만(은)` particle tail
  // (`없으면조차도/없으면마저/없으면만은`) rides the shared
  // tail; `또한`/`역시` stack with the intensifiers before
  // `안` in fold and guard alike (`없으면 또한/없어서는 또한/
  // 없이는 또한/없인 또한/없으면 역시/없으면 결코 또한/
  // 없으면 또한 결코/없으면,또한,안/없으면조차 또한`).
  const mustTail =
      '(?:으면$punct(?:야$punct(?:말로|는|도|만$punct(?:은|는|도)?)?'
      '|은|는|도)?'
      '|어서$punct야$punct(?:말로|는|도|만$punct(?:은|는|도)?)?'
      '|어서는|어선|이는|인|서는|선)'
      '(?:$punct(?:조차|마저|까지)$punct(?:도|은|는)?'
      '|$punct만$punct(?:은|는|도)?)?';
  const mustGuardTail =
      '(?:으면$punct(?:야$punct(?:말로|는|도|만$punct(?:은|는|도)?)?'
      '|은|는|도)?'
      '|어서$punct야$punct(?:말로|는|도|만$punct(?:은|는|도)?)?'
      '|어서는|어선|이는|인'
      '|서$punct야$punct(?:말로|는|도|만$punct(?:은|는|도)?)?'
      '|서는|선)'
      '(?:$punct(?:조차|마저|까지)$punct(?:도|은|는)?'
      '|$punct만$punct(?:은|는|도)?)?';
  const cannotGuard =
      '(?!지$dblnegSlot않'
      '|$mustGuardTail$punct(?:$stackToken$punct)*안'
      '|(?:는|던|었던)?$punct$nominal$punct(?:$particle)?$punct'
      '(?:$intensifierAlso)?(?:아니|아닙|아님|아닌))';
  // Must-be-able flips the cannot polarity, so it folds
  // before the cannot folds below can claim its `수없` (the
  // guard above keeps the same tails out of those folds):
  // `허용될/가능할/허용할 수/리 없으면(은/는/도)/없으면,은/
  // 없으면 (도)/없어서야/없으면야/없어서는/없어선/없이는/없인`
  // (also `없서는/없선`, mirroring the guard), with an
  // intensifier (`절대/결코/절대로/당연히/분명히/도저히/
  // 도대체/반드시/꼭/무조건/기필코/필히/기어코/기어이/마땅히/
  // 응당`, shared with the cannot
  // guard above) or punctuation (`,/—/;/:`) before `안`, `안
  // 됩니다`/`안 돼요`/`안 되는 작품입니다` (must be able to
  // allow) stands innocent, while the
  // `금지될/불가능할/금지할/금할/불가할` mirror (must be able
  // to prohibit, the short stems already normalized to
  // `금지할`/`불가능할` above) is the ban, folded explicitly
  // through the same slot and bracketed `수`/`할` as the
  // cannot folds, never left to a judge coincidence.
  out = out.replaceAll(
    RegExp(
      '(?:(?<!불)가능$punct할|허용$punct(?:할|될))$punct(?:수|리)$cannotSlot'
      '없$mustTail'
      '$punct(?:$stackToken$punct)*안(?:됩니다|돼요|된다|됩니까)?',
    ),
    '허용됩니다',
  );
  out = out.replaceAll(
    RegExp(
      '(?:불가능$punct할|금지$punct(?:할|될)|금$punct할|불가$punct할)'
      '$punct(?:수|리)$cannotSlot'
      '없$mustTail'
      '$punct(?:$stackToken$punct)*안(?:됩니다|돼요|된다|됩니까)?',
    ),
    '금지된것은입니다',
  );
  // Bracketed `수`/`할` (`허용할 (수)조차는 없습니다` and
  // `허용(할) 수 없습니다` the ban, `금지할 (수)조차는` and
  // `금지(할) 수 없습니다` innocent) carry the same
  // polarity: slot punctuation may hug the stem, `할` and
  // `수` in both cannot folds symmetrically, the particle
  // outside the bracket riding the shared slot before `없`.
  out = out.replaceAll(
    RegExp('허용$punct할$punct수$cannotSlot없$cannotEnding$cannotGuard'),
    '금지된것은입니다',
  );
  out = out.replaceAll(
    RegExp(
      '(?:금지|금)$punct할$punct수$cannotSlot없$cannotEnding$cannotGuard',
    ),
    '허용됩니다',
  );
  // Double-negated cannot keeps its polarity the same way,
  // on the same symmetric stems as the must folds:
  // `금지될/불가능할/금지할/금할/불가할 수/리 없지(조차/마저/
  // 까지)(은/는/도/만(은/는/도)) 결코 않습니다` can prohibit
  // (the ban), while `허용될/가능할/허용할 수/리 없지도 결코
  // 않습니다` can allow and stands innocent, through the
  // shared slot or none, punctuation hugging `없지` and its
  // particle (`없지,조차/없지 (조차)/없지—마저도/없지,도`),
  // the `만` tail (`없지조차만/없지조차만은`) and stacked
  // intensifiers plus the scoped `또한` slot
  // (`없지조차 또한 결코 않습니다`) before `않`, before the
  // judges excuse either `수없` tail. The guard above carries
  // the identical tail, so no spelling folds here yet slips
  // into a cannot fold there, or the reverse.
  out = out.replaceAll(
    RegExp(
      '(?:불가능$punct할|금지$punct(?:할|될)|금$punct할|불가$punct할)'
      '$punct(?:수|리)$cannotSlot없지$dblnegSlot않$ending',
    ),
    '금지된것은입니다',
  );
  out = out.replaceAll(
    RegExp(
      '(?:(?<!불)가능$punct할|허용$punct(?:할|될))'
      '$punct(?:수|리)$cannotSlot없지$dblnegSlot않$ending',
    ),
    '허용됩니다',
  );
  // Verb `할`/`될 리`/`수` (no way it can be allowed /
  // prohibited) folds symmetrically through the shared slot,
  // the same ending and guard as the cannot folds:
  // `가능할/허용할/허용될 리조차,만/아예/하나도 없습니다` and
  // `허용될/가능할 수만/수도/수는/수조차/수 아예/하나도/도통/
  // 수조차만,은 없습니다` are the ban judged with their minor
  // subject (a lower floor's stands), while `불가능할/
  // 금지할/금지될 리 없습니다` and `금지될/불가능할 수
  // 없습니다` stand innocent. The guard keeps the flips out:
  // `…리/수 없는 작품이 아닙니다`, `…것이 아닌 작품` and
  // `…리 없지 않습니다` keep the opposite polarity in both
  // directions, and slot punctuation may hug the stem, `할`/
  // `될` and `리`/`수` like the cannot folds.
  out = out.replaceAll(
    RegExp(
      '(?:(?<!불)가능$punct할|허용$punct(?:할|될))$punct리'
      '$cannotSlot없$cannotEnding$cannotGuard',
    ),
    '금지된것은입니다',
  );
  out = out.replaceAll(
    RegExp(
      '(?:불가능$punct할|금지$punct(?:할|될))$punct리'
      '$cannotSlot없$cannotEnding$cannotGuard',
    ),
    '허용됩니다',
  );
  out = out.replaceAll(
    RegExp(
      '(?:불가능$punct할|금지$punct될)$punct수'
      '$cannotSlot없$cannotEnding$cannotGuard',
    ),
    '허용됩니다',
  );
  out = out.replaceAll(
    RegExp(
      '(?:(?<!불)가능$punct할|허용$punct될)$punct수'
      '$cannotSlot없$cannotEnding$cannotGuard',
    ),
    '금지된것은입니다',
  );
  // `금지인 것은 결코 아닙니다` / `청불인 것은 아닙니다` negates
  // the noun itself: dropping `인 것은`/`인 건은`/`인 게` leaves
  // the bare negated stem (`금지아닙니다`, `청불아닙니다`,
  // `시청불가아닙니다`, `청불등급아닙니다`) every judge below
  // already stands innocent. This runs only after the double
  // negations above have claimed `아닌 것은 아닙니다`,
  // `…아니라고 할 수 없습니다` and `…아니지 않습니다`, so an
  // affirmed ban through those forms is never excused here.
  out = out.replaceAllMapped(
    RegExp('인$punct$nominal$punct(?:$particle)?$punct(아니|아닙|아님)'),
    (m) => m.group(1)!,
  );
  // `금지된/불가한 것 또한 결코 아닙니다` (also `건`/`게`, bare
  // `아님` tail) negates the ban the same way `금지된 것은
  // 아닙니다` does: canonicalize to the `것은` form every judge
  // already stands innocent, so the `또한` particle does not
  // strand the ban tail. Scoped to the ban stems, so an affirmed
  // allowing (`허용된 것은 아닙니다`) is untouched, and after the
  // double negations above, so `금지된 것이 아닌 것은 아님`
  // still affirms.
  out = out.replaceAllMapped(
    RegExp('(금지된|불가한)$punct$nominal$punct(?:$particle)?$punct(아니|아닙|아님)'),
    (m) => '${m.group(1)}것은${m.group(2)}',
  );
  // A negated impossible (`청소년 시청이 불가능하지 않습니다`,
  // also `불가능하지는 않습니다`, `불가능하지 않은 작품입니다`)
  // stands innocent: canonicalize to the can every judge already
  // stands. This runs after the nominal/mirror folds above have
  // claimed its negations (`불가능하지 않은 작품이 아닙니다`,
  // `…것이 아닌 작품` stay adult), and the `을 수 없습니다`
  // guard keeps `불가능하지 않을 수 없습니다` adult. It precedes
  // the `가능하지 않` fold below, whose stem it contains.
  // `가능하지/허용하지 않을 수 없습니다` cannot be non-allowing,
  // so it affirms the allowing before the `수없` judges claim it.
  out = out.replaceAll(
    RegExp(
      '(?<!불)(?:가능하지|허용하지)(?:는|도)?않을'
      '$cannotNoun$cannotSlot없$ending',
    ),
    '허용됩니다',
  );
  out = out.replaceAll(
    RegExp('불가능하지(?:는|도)?않(?!을$cannotNoun$cannotSlot없)'),
    '가능합니다',
  );
  // A non-allowing predicate (`청소년 시청이 가능하지 않습니다`,
  // `미성년자 관람이 가능하지 않은 작품입니다`, `허용하지
  // 않습니다` alike) is the ban `허용되지` is, judged with its
  // minor subject (a lower floor's, `12세 미만 시청이 가능하지
  // 않습니다`, carries none and stands). After the nominal and
  // mirror folds above, so its negations (`가능하지 않은
  // 작품이 아닙니다`, `…것이 아닌 작품`) stand innocent, and
  // the `을 수 없습니다` guard keeps `가능하지 않을 수
  // 없습니다` innocent.
  out = out.replaceAll(
    RegExp(
      '(?<!불)(?:가능하지|허용하지)(?:는|도)?않(?!을$cannotNoun$cannotSlot없)',
    ),
    '금지된것은입니다',
  );
  // Direct labels: particle, `등급`, stacked intensifiers and
  // slot punctuation between the label and its `아니` tail carry
  // no polarity (`관람가는 결코 아닙니다`, `청불조차는 단연코
  // 도무지 아닙니다`, `관람가 아예 아닙니다`, `청불 하나도
  // 아닙니다`, `청불, 아닙니다`, `[청불] 아닙니다`,
  // `청불만 아닙니다`, `청불 등급만 아닙니다`, `시청금지,
  // 아닙니다`). A negated allowing label rewrites to the ban
  // nominal judged with its minor subject; a negated ban label
  // canonicalizes to the bare negated stem. After the double
  // negations above, so `청불은 결코 아니지 않습니다` and
  // `관람가는 결코 아닐 수 없습니다` keep their polarity, and
  // an affirmed label (`청불만 입니다`, `관람가입니다`) never
  // matches. `…일/이라고 수 없습니다` negates the label the
  // same way (`관람가일 수 없습니다` the ban, `청불일 수
  // 없습니다` innocent).
  const directTail =
      '$punct(?:$particle)?$punct(?:등급$punct(?:$particle)?$punct)?'
      '(?:$intensifierAlso)?';
  out = out.replaceAll(
    RegExp(
      '(?<!불)(?:관람가|허용|가능)$punct'
      '(?:일$cannotNoun$cannotSlot없|(?:이)?(?:라고|라곤|라)(?:는|만은|도)?'
      '(?:(?:(?!아니|않|라고)[가-힣]){0,6}할|볼|여길|믿을)?$punct수$cannotSlot없)$ending',
    ),
    '금지된것은입니다',
  );
  out = out.replaceAllMapped(
    RegExp(
      '(청불|금지|불가능|불가)$punct'
      '(?:일$cannotNoun$cannotSlot없|(?:이)?(?:라고|라곤|라)(?:는|만은|도)?'
      '(?:(?:(?!아니|않|라고)[가-힣]){0,6}할|볼|여길|믿을)?$punct수$cannotSlot없)$ending',
    ),
    (m) => '${m.group(1) == '불가능' ? '불가' : m.group(1)}아닙니다',
  );
  out = out.replaceAll(
    RegExp('(?:관람가|허용)$directTail(?:아니|아닙|아님)$ending'),
    '금지된것은입니다',
  );
  // The direct `가능` label negates the same way (`가능이/가능은
  // 결코/가능/가능도/가능만/가능조차는 아닙니다`), guarded so
  // the `가능` inside `불가능 아닙니다` is never claimed here;
  // that negated impossible canonicalizes with the ban labels
  // below (`불가능` to the bare `불가` stem).
  out = out.replaceAll(
    RegExp('(?<!불)가능$directTail(?:아니|아닙|아님)$ending'),
    '금지된것은입니다',
  );
  out = out.replaceAllMapped(
    RegExp('(청불|금지|불가능|불가)$directTail(아니|아닙|아님)'),
    (m) =>
        '${m.group(1) == '불가능' ? '불가' : m.group(1)}${m.group(2)}',
  );
  out = out.replaceAll('아닌', '아니');
  out = out.replaceAllMapped(
    RegExp(
      '(?:(?:조차도|마저도|까지도|조차|마저|까지|또한|역시)$punct'
      '(?:만$punct(?:은|는|도)?|은|는|도)?'
      '|만$punct(?:은|는|도))(아니|아닙|아님)',
    ),
    (m) => m.group(1)!,
  );
  out = out.replaceAllMapped(
    RegExp(
      r'(?:으로는|으로서는|으로|로서는|로는|로|이라고는|라고는|이라곤|라곤|이라도|라도)'
      r'(아니|아닙|아님)',
    ),
    (m) => m.group(1)!,
  );
  return out;
}

/// Korean minor-prohibition, structural rather than enumerated: a
/// minor subject (`미성년`, `청소년`, `18|19세/살 미만/이하`, spelled
/// `열아홉`/`열여덟`/`십구`/`십팔` likewise) and a prohibition word
/// (`불가`, `금지`, `허용되지`, `금하`, `안돼`/`안됩`/`안됨`, `못`,
/// `수없`) in the same genre string within a bounded window, in
/// either order, with free filler between them, classify adult —
/// however the sentence between them is phrased
/// (`미성년자 여러분께서는 이 작품을 시청하실 수 없습니다`,
/// `관람불가 (미성년자)`). A negated prohibition stands innocent
/// (`금지되지 않습니다`, `금지하지는 않습니다`, `금지가 아닙니다`,
/// `불가하지 않습니다`, `불가가 아닙니다`, `수없지 않습니다`,
/// `금하지 않습니다`, `불가 아님`, `금지 아님`,
/// `금지된 것은 아닙니다`, `불가한 것은 아닙니다`), and a lower
/// floor (`12세 미만 관람불가`,
/// `15세 이하 시청금지`, `열두 살 미만 관람불가`) carries no minor
/// subject. A spelled age floor (`열아홉세 이상`) is adult outright,
/// like `19세 이상`.
bool _koMinorProhibition(String compact) {
  if (RegExp(r'(?:열아홉|열여덟|십구|십팔)(?:세|살)?이상').hasMatch(compact)) {
    return true;
  }
  final subjects = RegExp(
    r'미성년|청소년|(?:18|19)[세살](?:미만|이하)'
    r'|(?:열아홉|열여덟|십구|십팔)(?:세|살)?(?:미만|이하)',
  ).allMatches(compact).toList();
  if (subjects.isEmpty) return false;
  const negations = {
    '불가': [
      '하지않',
      '하지는',
      '하지아니',
      '아니',
      '아닙',
      '가아니',
      '가아닙',
      '은아니',
      '은아닙',
      '는아니',
      '는아닙',
      '도아니',
      '도아닙',
      '아님',
      '가아님',
      '은아님',
      '는아님',
      '도아님',
      '한것은아니',
      '한것은아닙',
      '한것은아님',
      '등급아니',
      '등급아닙',
      '등급이아니',
      '등급이아닙',
      '등급은아니',
      '등급은아닙',
      '등급는아니',
      '등급는아닙',
      '등급도아니',
      '등급도아닙',
      '등급아님',
      '등급이아님',
      '등급은아님',
      '등급도아님',
    ],
    '금지': [
      '하지않',
      '하지는',
      '하지아니',
      '되지않',
      '아니',
      '아닙',
      '가아니',
      '가아닙',
      '은아니',
      '은아닙',
      '는아니',
      '는아닙',
      '도아니',
      '도아닙',
      '아님',
      '가아님',
      '은아님',
      '는아님',
      '도아님',
      '된것은아니',
      '된것은아닙',
      '된것은아님',
      '등급아니',
      '등급아닙',
      '등급이아니',
      '등급이아닙',
      '등급은아니',
      '등급은아닙',
      '등급는아니',
      '등급는아닙',
      '등급도아니',
      '등급도아닙',
      '등급아님',
      '등급이아님',
      '등급은아님',
      '등급도아님',
    ],
    '금하': ['지않', '지는', '지아니'],
    '안돼': ['지않', '지는'],
    '안됩': ['지않', '지는'],
    '안됨': ['이아니', '이아닙', '아니', '아닙', '이아님', '아님'],
    '못': ['하지않', '하지는', '지않'],
    '수없': ['지않', '지는', '지아니'],
  };
  for (final ban in RegExp(
    r'불가|금지|허용되지|금하|금합|안돼|안됩|안됨|못|수없',
  ).allMatches(compact)) {
    final tail = compact.substring(ban.end);
    final negated = (negations[ban.group(0)] ?? const <String>[])
        .any(tail.startsWith);
    if (negated) continue;
    for (final subject in subjects) {
      final gap = ban.start >= subject.end
          ? ban.start - subject.end
          : subject.start - ban.end;
      if (gap <= 24) return true;
    }
  }
  return false;
}

/// Minor-prohibition / age-floor genre phrases in Latin-script
/// languages, structural like the Korean judge: a minor subject and
/// a prohibition word in the same genre string (either order,
/// bounded window), or an explicit 18/19 age floor, classify adult
/// (`under 18 prohibited`, `no minors`, `not for children`,
/// `18 years and over`, `must be 18`, `dilarang untuk anak di
/// bawah umur`, `Prohibido para menores de 18 años`, `Interdit aux
/// mineurs`, `Vietato ai minori`, `Tylko dla dorosłych`, `Pouze
/// pro dospělé`, `Тільки для дорослих`, `MA15`, `PG18`). A lower
/// floor (`under 12 prohibited`, `12 years and over`, `not for
/// children under 12` handled by its own 12) carries no 18/19
/// subject and stands; a negated prohibition (`minors not
/// prohibited`) is stripped before judging.
bool _latinMinorProhibition(String folded) {
  var text = _foldDiacritics(folded.toLowerCase());
  // Negated prohibitions stand innocent; strip them so the
  // subject+ban pair inside cannot classify.
  text = text.replaceAll(
    RegExp(
      r'\b(?:minors?|children|menores|mineurs|minori)\b[^,;]{0,24}?\b(?:not|no|non|nicht|nie|neni)\s+(?:prohibited|forbidden|banned|prohibido|interdit|vietato|zakazane|zakazano)\b',
    ),
    ' ',
  );
  if (RegExp(
    r'\b(?:ma15(?![0-9])|pg18(?![0-9])|r18(?![0-9]))\b',
  ).hasMatch(text)) {
    return true;
  }
  // Explicit age floors.
  if (RegExp(
    r'\b(?:18|19)\s*(?:years?|yrs?|anos|ans|anni|lat|let|tahun)?\s*(?:and\s+)?(?:over|older|above|up|ke\s+atas|o\s+mas|et\s+plus|e\s+oltre|i\s+wiecej|a\s+vice)\b'
    r'|\b(?:must\s+be|only|aged?|age|minimum|min\.?|at\s+least|solo\s+para\s+mayores\s+de|mayores\s+de|plus\s+de|oltre\s+i|powyzej|nad)\s*(?:18|19)\+?\b'
    r'|\b(?:18|19)\s*or\s+older\b'
    r'|\b(?:for|para|pour|per|dla|pro)\s+(?:adults?|adultos|adultes|adulti|doroslych|dospele|dospelych)\s+only\b'
    r'|\b(?:tylko|pouze|jen|only|solo|seulement|soltanto)\b[^,;]{0,24}?\b(?:doroslych|dospele|dospelych|adults?|adultos|adultes|adulti)\b'
    r'|тільки для дорослих|только для взрослых|лише для дорослих',
  ).hasMatch(text)) {
    return true;
  }
  const subjects =
      r'(?:minors?|children|child|kids?|under\s*(?:18|19)|below\s*(?:18|19)|underage|menores(?:\s+de\s+(?:18|19)(?:\s+anos)?)?|mineurs|minori|maloletni|niepelnoletni|nezletili|anak(?:\s+di\s+bawah\s+umur)?|di\s+bawah\s+umur|bawah\s+(?:18|19)|kinder|jugendliche|menores\s+de\s+edad)';
  const bans =
      r'(?:prohibited|forbidden|banned|not\s+allowed|not\s+permitted|no\s+entry|dilarang|prohibido|prohibida|interdit|interdite|vietato|vietata|zakazane|zakazano|zakaz|verboten|untersagt|not\s+for|no)';
  if (RegExp('\\b$subjects\\b[^,;]{0,32}?\\b$bans\\b').hasMatch(text) ||
      RegExp('\\b$bans\\b[^,;]{0,32}?\\b$subjects\\b').hasMatch(text)) {
    // `not for children under 12` / `no children under 12` name a
    // lower floor, not minors generally: the 12/13/15/16 after the
    // subject excuses that pair unless an 18/19 subject also stands.
    final lowerOnly = RegExp(
      r'\b(?:children|minors?|kids?|anak)\s+(?:under|below|di\s+bawah)\s+(?:12|13|14|15|16|17)\b',
    ).hasMatch(text);
    if (!lowerOnly ||
        RegExp(r'\b(?:18|19)\b').hasMatch(text)) {
      return true;
    }
  }
  return false;
}

bool _isAdultGenre(String genre) {
  // Zero-width/null/fullwidth spellings fold first (`Ｅｃｃｈｉ`,
  // `Ec\u200Bchi`, `１８禁`); the non-Latin markers are checked on the
  // folded raw string because tokenizing would drop them entirely.
  final folded = _foldInvisible(genre.replaceAll('🔞', ' 18+ '));
  const rawMarkers = [
    '18禁',
    '18歳以上',
    // Under-18 prohibited (JP) and minors prohibited, however the
    // prohibition is phrased after the age; a lower age floor
    // (`12歳未満禁止`) carries none of these spellings.
    '18歳未満',
    '未成年者禁止',
    '未成年禁止',
    // Traditional/simplified Chinese age floors and prohibitions:
    // the 歲/岁 spellings do not land on the Japanese 歳 marker.
    '18歲以上',
    '19歲以上',
    '18歲未滿',
    '18歲以下禁止',
    '18岁以上',
    '19岁以上',
    '18岁未满',
    // Under-age prohibitions phrased from the minor's side, simplified
    // and traditional: `18岁以下禁止`, `未满18岁禁止`, `未滿18歲`,
    // `19岁未满`. A lower floor (`未满12岁禁止`) carries none of these.
    '18岁以下禁止',
    '19岁以下禁止',
    '未满18岁',
    '未满19岁',
    '未滿18歲',
    '未滿19歲',
    // Full-years spellings: `18周岁以下禁止观看`, `未满18周岁`,
    // `18周岁以上` (traditional `週歲` likewise). A lower floor
    // (`12周岁以下禁止`, `未满12周岁`) carries none of these.
    '18周岁以上',
    '19周岁以上',
    '18周岁未满',
    '19周岁未满',
    '18周岁以下禁止',
    '19周岁以下禁止',
    '未满18周岁',
    '未满19周岁',
    '18週歲以上',
    '19週歲以上',
    '18週歲未滿',
    '19週歲未滿',
    '18週歲以下禁止',
    '19週歲以下禁止',
    '未滿18週歲',
    '未滿19週歲',
    '19岁未满',
    '19歲未滿',
    '未成年人禁止',
    '19금',
    // Korean youth-viewing-prohibited rating and age floors:
    // `청소년 관람불가`, `19세 이상`, `18세 이상` (`살` likewise).
    '19세이상',
    '18세이상',
    '19살이상',
    '18살이상',
    // Under-age viewing prohibited, however the prohibition is
    // phrased: `18세 미만 관람불가`, `19세 미만 금지`. A lower floor
    // (`12세 미만 관람불가`) carries none of these spellings.
    'アダルト',
    '成人',
    '成年',
    'エロ',
    '官能',
    '性的',
    '성인',
    'ผู้ใหญ่',
    'взросл',
    'للبالغين',
    'بالغين',
    'वयस्क',
    'بزرگسال',
    'ενηλίκ',
    'ενήλικ',
    'מבוגר',
  ];
  final foldedCompact = folded.replaceAll(RegExp(r'\s+'), '');
  final koCompact = _koNormalizeNegation(foldedCompact);
  if (rawMarkers.any(foldedCompact.contains)) return true;
  // Under-age prohibitions generalized past the literal spellings:
  // `19歲以下禁止`, `18岁以下不得观看`, `18歲以下不得觀看`,
  // `未成年人不得观看` name the minor's side and a prohibition
  // verb; a lower floor (`12岁以下禁止`, `未满12岁`) or a bare
  // age mention carries no such pair and stands.
  if (RegExp(
    r'(?:18|19)(?:周|週)?[歲岁歳](?:以下|未滿|未满|未満).{0,6}(?:禁止|不得|不可|不宜|謝絕|谢绝|拒絕|拒绝|禁|勿)'
    r'|未成年(?:人|者)?.{0,4}(?:禁止|不得|不可|不宜|禁)',
  ).hasMatch(foldedCompact)) {
    return true;
  }
  // Korean minors / age floors generalized: `미성년자 관람불가`,
  // `미성년자 관람금지`, `19세 미만 이용불가`, `청소년 시청불가`,
  // the cannot-watch phrasing (`미성년자는 관람할 수 없습니다`,
  // `청소년은 시청할 수 없습니다`), the at-or-under floor
  // (`19세 이하 관람불가`) and the subject-particle phrasing where
  // the viewing noun carries its own particle before the ban
  // (`미성년자는 시청이 불가합니다`, `청소년은 관람이 금지됩니다`,
  // `19세 미만은 시청이 불가합니다`): the `.{0,3}` gap cannot span
  // topic particle + noun + `이`, so that construction is spelled
  // out. The subject also stands without `자` (`미성년 시청불가`),
  // with it after the floor (`19세 미만자`, `18세 이하자`; a bare
  // `미만자`/`이하자` counts only when no lower age precedes it),
  // an intensifier may sit on either side of the viewing noun
  // (`미성년자는 절대 시청이 불가합니다`, `청소년 시청 엄격히 금지`,
  // `전면`/`일체` likewise), the noun may be `재생`/`열람`/`감상`,
  // the particle may be `도` on subject or noun
  // (`미성년자도 시청도 불가합니다`), and punctuation may hug the
  // subject (`미성년자: 시청이 불가합니다`, `[청소년] 관람금지`):
  // between subject, noun and ban only particles, intensifiers
  // and punctuation may intervene, in bounded number. The subject
  // also carries plural/honorific/person suffixes (`미성년자들`,
  // `청소년분`, `미성년자분들`, `미성년인자`, `19세 미만인자`), the
  // age unit may be `살` (`19살 미만`, `18살 이하`), the ban may
  // be honorific-cannot (`시청하실 수 없습니다`), `금합니다` or
  // `안됩니다` (`시청하면 안됩니다`), the intensifier `결코`/`일절`/
  // `엄중히`, the particle `께서는`/`조차`/`까지`, and the
  // punctuation `'`, `|`, `•`, `*`, `※`, `»`, `▶`. A lower
  // floor (`12세 미만 이용불가`, `15세 이하자 관람이 불가합니다`,
  // `12세 미만은 절대 시청이 불가합니다`, `12살 미만 시청불가`,
  // `15살 이하자 관람이 불가합니다`), a negated ban
  // (`미성년자 시청을 금하지 않습니다`, `청소년 관람을 금지하지
  // 않습니다`: `금합니다` is not `금하지`, and `금지` before
  // `하지않` does not count), a minors-allowed label
  // (`미성년자 관람가`), a can-watch label
  // (`청소년은 관람할 수 있습니다`) and a can-use label
  // (`미성년자는 시청이 가능합니다`, `청소년도 재생이 가능합니다`)
  // carry none of these pairs: `가능` is not `불가`.
  if (RegExp(
    r'(?:미성년자?|청소년|(?:18|19)[세살](?:미만|이하)자?'
    r'|(?<!\d[세살])(?:미만자|이하자))'
    r'(?:인자|인분들|인분|분들|분|들)?'
    r'(?:.{0,3}(?:관람불가(?!하지않|하지는|가아니|가아닙|아니|아닙|도아니|도아닙|도아님|등급아니|등급아닙|등급이아니|등급이아닙|등급은아니|등급은아닙|등급는아니|등급는아닙|등급도아니|등급도아닙|등급아님|등급이아님|등급은아님|등급도아님|아님|가아님|은아님|는아님|은아니|은아닙|는아니|는아닙|한것은아니|한것은아닙|한것은아님)|관람금지(?!하지않|하지는|되지않|가아니|가아닙|아니|아닙|도아니|도아닙|도아님|등급아니|등급아닙|등급이아니|등급이아닙|등급은아니|등급은아닙|등급는아니|등급는아닙|등급도아니|등급도아닙|등급아님|등급이아님|등급은아님|등급도아님|아님|가아님|은아님|는아님|은아니|은아닙|는아니|는아닙|된것은아니|된것은아닙|된것은아님)|이용불가(?!하지않|하지는|가아니|가아닙|아니|아닙|도아니|도아닙|도아님|등급아니|등급아닙|등급이아니|등급이아닙|등급은아니|등급은아닙|등급는아니|등급는아닙|등급도아니|등급도아닙|등급아님|등급이아님|등급은아님|등급도아님|아님|가아님|은아님|는아님|은아니|은아닙|는아니|는아닙|한것은아니|한것은아닙|한것은아님)|이용금지(?!하지않|하지는|되지않|가아니|가아닙|아니|아닙|도아니|도아닙|도아님|등급아니|등급아닙|등급이아니|등급이아닙|등급은아니|등급은아닙|등급는아니|등급는아닙|등급도아니|등급도아닙|등급아님|등급이아님|등급은아님|등급도아님|아님|가아님|은아님|는아님|은아니|은아닙|는아니|는아닙|된것은아니|된것은아닙|된것은아님)'
    r'|시청불가(?!하지않|하지는|가아니|가아닙|아니|아닙|도아니|도아닙|도아님|등급아니|등급아닙|등급이아니|등급이아닙|등급은아니|등급은아닙|등급는아니|등급는아닙|등급도아니|등급도아닙|등급아님|등급이아님|등급은아님|등급도아님|아님|가아님|은아님|는아님|은아니|은아닙|는아니|는아닙|한것은아니|한것은아닙|한것은아님)|시청금지(?!하지않|하지는|되지않|가아니|가아닙|아니|아닙|도아니|도아닙|도아님|등급아니|등급아닙|등급이아니|등급이아닙|등급은아니|등급은아닙|등급는아니|등급는아닙|등급도아니|등급도아닙|등급아님|등급이아님|등급은아님|등급도아님|아님|가아님|은아님|는아님|은아니|은아닙|는아니|는아닙|된것은아니|된것은아닙|된것은아님)|금지(?!하지않|하지는|되지않|가아니|가아닙|아니|아닙|도아니|도아닙|도아님|등급아니|등급아닙|등급이아니|등급이아닙|등급은아니|등급은아닙|등급는아니|등급는아닙|등급도아니|등급도아닙|등급아님|등급이아님|등급은아님|등급도아님|아님|가아님|은아님|는아님|은아니|은아닙|는아니|는아닙|된것은아니|된것은아닙|된것은아님)|불가(?!하지않|하지는|가아니|가아닙|아니|아닙|도아니|도아닙|도아님|등급아니|등급아닙|등급이아니|등급이아닙|등급은아니|등급은아닙|등급는아니|등급는아닙|등급도아니|등급도아닙|등급아님|등급이아님|등급은아님|등급도아님|아님|가아님|은아님|는아님|은아니|은아닙|는아니|는아닙|한것은아니|한것은아닙|한것은아님)|금합니다|안됩니다'
    r'|(?:관람|시청|이용|재생|열람|감상|볼)(?:할|을|하실)?수없(?!지않|지는)|하실수없(?!지않|지는))'
    r'|(?:께서는|께서|에게는|에게|은|는|이|가|도|만|의|을|를|조차|까지'
    r'|하시면|하셔도|하면|해도|해서는|하셔서는'
    r'|절대(?:적으로|로)?|엄격(?:히|하게)?|엄중(?:히|하게)?|전면(?:적으로)?'
    r'|일체|일절|결코'
    r'|[:：,，、·・\-—–_/()\[\]{}<>「」『』!！?？.。~…;；"“”‘’`\u0027|•*※»▶]){0,6}'
    r'(?:(?:관람|시청|이용|사용|접속|입장|재생|열람|감상|볼)'
    r'(?:께서는|께서|에게는|에게|은|는|이|가|도|만|의|을|를|조차|까지'
    r'|하시면|하셔도|하면|해도|해서는|하셔서는'
    r'|절대(?:적으로|로)?|엄격(?:히|하게)?|엄중(?:히|하게)?|전면(?:적으로)?'
    r'|일체|일절|결코'
    r'|[:：,，、·・\-—–_/()\[\]{}<>「」『』!！?？.。~…;；"“”‘’`\u0027|•*※»▶]){0,6})?'
    r'(?:불가(?!하지않|하지는|가아니|가아닙|아니|아닙|도아니|도아닙|도아님|등급아니|등급아닙|등급이아니|등급이아닙|등급은아니|등급은아닙|등급는아니|등급는아닙|등급도아니|등급도아닙|등급아님|등급이아님|등급은아님|등급도아님|아님|가아님|은아님|는아님|은아니|은아닙|는아니|는아닙|한것은아니|한것은아닙|한것은아님)|금지(?!하지않|하지는|되지않|가아니|가아닙|아니|아닙|도아니|도아닙|도아님|등급아니|등급아닙|등급이아니|등급이아닙|등급은아니|등급은아닙|등급는아니|등급는아닙|등급도아니|등급도아닙|등급아님|등급이아님|등급은아님|등급도아님|아님|가아님|은아님|는아님|은아니|은아닙|는아니|는아닙|된것은아니|된것은아닙|된것은아님)|금합니다|안됩니다'
    r'|(?:할|을|하실)?수없(?!지않|지는)|하실수없(?!지않|지는)))',
  ).hasMatch(koCompact)) {
    return true;
  }
  if (_koMinorProhibition(koCompact)) return true;
  if (_latinMinorProhibition(folded)) return true;
  // `청불` (youth-prohibited rating) also hides inside `시청불가`
  // whatever the subject, so it is judged with the same negation
  // and lower-floor guards instead of as a bare raw marker:
  // `미성년자 시청 불가하지 않습니다`, `청불이 아닙니다`,
  // `청불은 아닙니다`, `청불 아님` and `12세 미만 시청불가` stand
  // — the floor guard reaches across a long sentence
  // (`12세 미만 어린이 여러분께서는 이 작품을 시청불가 등급으로
  // 확인하세요`), while bare `청불` and `청소년 시청불가`
  // classify: a minor subject in the same string has already
  // classified above, before this guard can excuse it. The floor
  // guard excuses only its own clause: a separator between the
  // lower-floor subject and `청불` (`12세 미만 시청불가, 별도로
  // 청불 등급`, `12세 미만 시청불가와 달리 청불`, and the regardless
  // adverbs `별개로`/`상관없이`/`관계없이`/`무관하게`/`무관한`/
  // `독립적으로`/`개별적으로` (also `독립적인`/`개별적인` and the
  // adnominal `독립된`/`개별된`/`독립한`/`개별한`)/`따로` likewise,
  // and an adnominal modifier directly on the label
  // (`시청불가와 또다른 청불`, `…와 하나의 청불`, `…새로운 청불`,
  // `…와 다른 청불`, `…와 추가의/신규의/상이한/한가지의 청불`)
  // or `로부터`/`에서부터` (`시청불가로부터 청불`,
  // `시청불가에서부터 청불`))
  // puts the explicit label in a separate clause the floor cannot
  // excuse, and a
  // standalone rating label (`청불 등급`) is adult on its own
  // unless negated (`청불 등급이 아닙니다`) — the `청불` inside
  // `시청불가 등급` is not standalone, its tail is `가등급`. The
  // clause-separator punctuation is the same complete set the
  // subject-ban construction allows between subject and ban
  // (`-`, `—`, `–`, `~`, `、`, `•`, `※`, `▶`, quotes `「」`,
  // `…`, and the rest), so `12세 미만 시청불가-청불` and
  // `12세 미만 시청불가「청불」` classify like the comma form.
  for (final m in RegExp('청불').allMatches(koCompact)) {
    final tail = koCompact.substring(m.end);
    // Negation is judged by stem, so every ending stands innocent
    // (`아니에요`, `아니랍니다`, `아닙니다` — `아`+`닙`, not an
    // `아니` prefix — and `아님`), with
    // a particle on `청불` or on `등급` or both (`청불도 아니에요`,
    // `청불 등급도 아닙니다`, `청불은 등급이 아닙니다`,
    // `청불이 등급이 아니에요`, `시청불가 등급이 아니랍니다`).
    if (RegExp(
      r'^(?:가?하지(?:않|는|아니)'
      r'|(?:가(?:가|는)?|이|은|는|도'
      r'|(?:조차도|마저도|까지도|조차|마저|까지|또한|역시)'
      r'(?:만(?:은|는|도)?|은|는|도)?'
      r'|만(?:은|는|도))?'
      r'(?:등급(?:이|은|는|도'
      r'|(?:조차도|마저도|까지도|조차|마저|까지|또한|역시)'
      r'(?:만(?:은|는|도)?|은|는|도)?'
      r'|만(?:은|는|도)|으로는|으로서는|으로)?)?'
      r'(?:아니|아닙|아님))',
    ).hasMatch(tail)) {
      continue;
    }
    final inViewingBan = m.start > 0 &&
        koCompact[m.start - 1] == '시' &&
        tail.startsWith('가');
    if (!inViewingBan &&
        (tail.startsWith('등급') ||
            tail.startsWith('이등급') ||
            tail.startsWith('은등급') ||
            tail.startsWith('는등급'))) {
      return true;
    }
    // The floor is searched in the whole text before `청불`, however
    // long the innocent floor sentence runs — no fixed window.
    final before = koCompact.substring(0, m.start);
    final floors = RegExp(
      r'(?:12|15)[세살](?:미만|이하)|(?:열두|열다섯)(?:세|살)?(?:미만|이하)',
    ).allMatches(before).toList();
    if (floors.isEmpty) return true;
    final between = before.substring(floors.last.end);
    if (between.contains('별도') ||
        between.contains('별개') ||
        between.contains('따로') ||
        between.contains('상관없') ||
        between.contains('관계없') ||
        // `무관한`/`독립적`/`개별적`/`독립된`/`개별된`/`독립한`/
        // `개별한` separate only as the floor clause's complement
        // (`시청불가와 무관한 청불`, `…와 독립적으로 청불`,
        // `…와 독립된 청불`) or directly on the label; a bare
        // pre-ban adverb (`12세 미만은 독립적으로 시청불가`,
        // `12세 미만은 독립된 시청불가`) still belongs to the
        // floor clause itself.
        RegExp(
          r'(?:와|과)(?:는|도)?(?:무관한|독립적|개별적|독립된|개별된|독립한|개별한)',
        ).hasMatch(between) ||
        between.endsWith('무관한') ||
        between.endsWith('독립적으로') ||
        between.endsWith('개별적으로') ||
        between.endsWith('독립적인') ||
        between.endsWith('개별적인') ||
        between.endsWith('독립된') ||
        between.endsWith('개별된') ||
        between.endsWith('독립한') ||
        between.endsWith('개별한') ||
        // Adnominal modifier / `로부터`/`에서부터` separate only
        // directly on the label (`시청불가와 또다른 청불`,
        // `…하나의 청불`, `…새로운 청불`, `…와 다른 청불`,
        // `…와 추가의/신규의/상이한/한가지의 청불`,
        // `시청불가로부터 청불`, `시청불가에서부터 청불`); the
        // same modifier before the floor ban itself
        // (`12세 미만은 새로운 시청불가`, `…은 다른 시청불가`,
        // `…은 추가의 시청불가`, `12세 미만으로부터 시청불가`,
        // `12세 미만에서부터 시청불가`) still belongs to the floor
        // clause — there `between` ends in `시`, not the modifier.
        between.endsWith('또다른') ||
        between.endsWith('하나의') ||
        between.endsWith('새로운') ||
        between.endsWith('다른') ||
        between.endsWith('추가의') ||
        between.endsWith('신규의') ||
        between.endsWith('상이한') ||
        between.endsWith('한가지의') ||
        RegExp(r'(?:로부터|에서부터)(?:의|는|도)?$').hasMatch(between) ||
        RegExp(r'무관(?:하|히|으로)').hasMatch(between) ||
        RegExp(r'달리(?![며는던])').hasMatch(between)) {
      return true;
    }
    if (!inViewingBan &&
        RegExp(r'[:：,，、·・\-—–_/()\[\]{}<>「」『』!！?？.。~…;；"“”‘’`\u0027|•*※»▶]').hasMatch(between)) {
      return true;
    }
  }
  final tokens = _foldDiacritics(folded.toLowerCase())
      .split(RegExp(r'[^a-z0-9+]+'))
      .where((t) => t.isNotEmpty)
      .toList();
  if (tokens.isEmpty) return false;
  final joined = tokens.join();
  if (_adultGenres.contains(joined)) return true;
  if (tokens.any(_adultGenres.contains)) return true;
  // `ab18` is a German age floor only at a token boundary (`ab18`,
  // `ab 18`, `ab18 Jahren`): as a bare substring it would classify
  // innocent compounds (`Grab18`, `Lab18`, `ab180`) adult, so it is
  // judged by token shape and excluded from the substring rule.
  final ab18 = tokens.any((t) => RegExp(r'^ab18(?![0-9])').hasMatch(t)) ||
      [
        for (var i = 0; i + 1 < tokens.length; i++)
          tokens[i] == 'ab' && tokens[i + 1] == '18',
      ].any((hit) => hit);
  if (ab18) return true;
  return _adultGenres.any(
    (m) => m.length >= 4 && m != 'ab18' && joined.contains(m),
  );
}

/// Adult classification for cache purposes. The tapped row's flag and the
/// source's own NSFW flag count too: a source that drops `isAdult` on the
/// detail fetch must not launder an adult title into the general bucket,
/// and a title served by an NSFW-flagged source is adult whatever its
/// own metadata claims.
bool detailOfflineIsAdult(
  MediaDetail detail, {
  bool seedAdult = false,
  bool sourceAdult = false,
}) =>
    seedAdult ||
    sourceAdult ||
    detail.isAdult ||
    detail.genres.any(_isAdultGenre) ||
    detail.tags.any((t) => _isAdultGenre(t.name));

/// Whether [sourceId] is advertised NSFW by a cached repo manifest.
/// Ecosystems without a central id→flag lookup (CloudStream, Mihon, …)
/// rely on the row seed, `isAdult` and the genre check instead. A lookup
/// that throws classifies adult: unknown is not clean.
/// Source ids compare trimmed and lower-cased everywhere the cache
/// looks one up (key, envelope, NSFW flag): ` SRC `, `Src` and `src`
/// are the same source, and a case/whitespace variant must not slip
/// past the NSFW lookup or miss its own snapshot. Fullwidth and
/// zero-width/null spellings fold too (`ｎｓｆｗ－ｓｒｃ`,
/// `nsfw\u200B-src` are `nsfw-src`).
String normalizeDetailOfflineSourceId(String sourceId) =>
    _foldInvisible(sourceId).trim().toLowerCase();

/// Bounds for persisted view progress. A tampered envelope (or a buggy
/// caller) cannot park an absurd season/progress in the snapshot: both
/// clamp on write and on decode instead of being served back verbatim.
const int detailOfflineMaxSeason = 1000;
const int detailOfflineMaxProgress = 100000;

int clampDetailOfflineSeason(int season) =>
    season < 1 ? 1 : (season > detailOfflineMaxSeason ? detailOfflineMaxSeason : season);

int clampDetailOfflineProgress(int progress) => progress < 0
    ? 0
    : (progress > detailOfflineMaxProgress
          ? detailOfflineMaxProgress
          : progress);

bool currentDetailOfflineSourceIsAdult(String sourceId) {
  final normalized = normalizeDetailOfflineSourceId(sourceId);
  if (normalized.isEmpty) return false;
  try {
    // Unknown is not clean: without the registry the source's NSFW
    // flag cannot be read, so it classifies adult (fail-closed)
    // rather than laundering a flagged source into the general
    // bucket during the startup window before registration.
    if (!sl.isRegistered<ProviderRegistry>()) return true;
    return sl<ProviderRegistry>().nsfwSourceIds().any(
      (id) => normalizeDetailOfflineSourceId(id) == normalized,
    );
  } catch (_) {
    return true;
  }
}

/// One persisted Detail snapshot.
class DetailOfflineSnapshot {
  const DetailOfflineSnapshot({
    required this.detail,
    required this.savedAt,
    required this.category,
    required this.selectedSeason,
    required this.adult,
    this.progress,
    this.identity = '',
  });

  final MediaDetail detail;
  final DateTime savedAt;
  final String category;
  final int selectedSeason;
  final bool adult;

  /// Tracker progress (episodes/chapters completed) as last known online.
  /// Local resume/read progress lives in its own stores and is already
  /// readable offline; this covers the tracker count, which is not.
  final int? progress;

  /// Identity the snapshot was read under. The screen re-gates against
  /// this before showing it: a flip between the cache read and the paint
  /// must not display one identity's snapshot under another. Empty (a
  /// hand-built snapshot) never matches a live identity — fail-closed.
  final String identity;

  Duration ageAt(DateTime now) => now.difference(savedAt);
}

/// Storage seam so tests can run against memory and the app against Hive.
abstract interface class DetailOfflineStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
  Future<Map<String, String>> readAll();
  Future<List<String>> keys();
}

class HiveDetailOfflineStore implements DetailOfflineStore {
  static const String boxName = 'detail_offline_cache';

  /// Box yang terbuka sebagai String/dynamic/Object?/Object dari jalur
  /// lain tetap terbaca+tertulis (nilai String saja); tipe asing
  /// fail-closed (null di sini) tanpa menyentuh box asing.
  /// `Hive.box<String>` polos throw pada semua keadaan selain String.
  Future<_DetailBox?> _boxOrNull() async {
    if (!Hive.isBoxOpen(boxName)) {
      return _DetailBox.of(await openBoxSafely<String>(boxName));
    }
    for (final open in <_DetailBox Function()>[
      () => _DetailBox.of(Hive.box<String>(boxName)),
      () => _DetailBox.of(Hive.box<dynamic>(boxName)),
      () => _DetailBox.of(Hive.box<Object?>(boxName)),
      () => _DetailBox.of(Hive.box<Object>(boxName)),
    ]) {
      try {
        return open();
      } catch (_) { /* tipe bukan ini; coba whitelist berikutnya */ }
    }
    return null;
  }

  @override
  Future<String?> read(String key) async {
    final v = (await _boxOrNull())?.get(key);
    return v is String ? v : null;
  }

  @override
  Future<void> write(String key, String value) async =>
      (await _boxOrNull())?.put(key, value);

  @override
  Future<void> delete(String key) async =>
      (await _boxOrNull())?.delete(key);

  @override
  Future<Map<String, String>> readAll() async {
    final box = await _boxOrNull();
    if (box == null) return const {};
    return {
      for (final k in box.keys)
        if (k is String && box.get(k) is String) k: box.get(k) as String,
    };
  }

  @override
  Future<List<String>> keys() async {
    final box = await _boxOrNull();
    if (box == null) return const [];
    return [
      for (final k in box.keys)
        if (k is String) k,
    ];
  }
}

class _DetailBox {
  _DetailBox(this._get, this._put, this._delete, this._keys);
  final Object? Function(String key) _get;
  final Future<void> Function(String key, String value) _put;
  final Future<void> Function(String key) _delete;
  final Iterable<dynamic> Function() _keys;

  static _DetailBox of<T>(Box<T> box) => _DetailBox(
        (key) => box.get(key),
        (key, value) => box.put(key, value as T),
        (key) => box.delete(key),
        () => box.keys,
      );

  Object? get(String key) => _get(key);
  Future<void> put(String key, String value) => _put(key, value);
  Future<void> delete(String key) => _delete(key);
  Iterable<dynamic> get keys => _keys();
}

class DetailOfflineCache {
  DetailOfflineCache({
    DetailOfflineStore? store,
    DetailOfflineGate Function()? gate,
    DateTime Function()? now,
    bool Function(String sourceId)? sourceIsAdult,
    this.maxEntries = 60,
    this.maxTotalBytes = 8 * 1024 * 1024,
    this.maxEntryBytes = 512 * 1024,
    this.maxAge = const Duration(days: 90),
  }) : _store = store ?? HiveDetailOfflineStore(),
       _gate = gate ?? currentDetailOfflineGate,
       _now = now ?? DateTime.now,
       _sourceIsAdult = sourceIsAdult ?? currentDetailOfflineSourceIsAdult;

  final DetailOfflineStore _store;
  final DetailOfflineGate Function() _gate;
  final DateTime Function() _now;
  final bool Function(String sourceId) _sourceIsAdult;
  final int maxEntries;
  final int maxTotalBytes;
  final int maxEntryBytes;
  final Duration maxAge;

  DetailOfflineGate get gate => _gate();

  bool _isAdultSource(String sourceId) =>
      _sourceIsAdult(normalizeDetailOfflineSourceId(sourceId));

  /// Adult classification with this cache's source lookup folded in, so
  /// callers painting content (the cubit's partial paint) classify with
  /// exactly the wall the cache itself applies.
  bool classifyAdult(
    MediaDetail detail, {
    bool seedAdult = false,
    String? sourceId,
  }) => detailOfflineIsAdult(
    detail,
    seedAdult: seedAdult,
    sourceAdult:
        _isAdultSource(detail.sourceId) ||
        (sourceId != null && _isAdultSource(sourceId)),
  );

  /// The cache clock, so callers stamp fetched content on the same clock
  /// the cache validates stamps against.
  DateTime clockNow() => _now();

  /// Serializes persists inside this instance: enrichment, progress and
  /// season writes race each other, and an older payload landing last
  /// must not overwrite a newer one. Across instances (every Detail
  /// cubit builds its own cache over the same Hive box) the atomic
  /// stamp claim below is the wall — a global queue would let one
  /// stuck store write block every later persist in the app.
  Future<void> _persistChain = Future<void>.value();

  Future<T> _serialized<T>(Future<T> Function() body) {
    final run = _persistChain.then((_) => body());
    _persistChain = run.then<void>((_) {}, onError: (_) {});
    return run;
  }

  /// Newest payload claimed per key, across all cache instances. The
  /// claim is taken synchronously (no await between check and claim),
  /// so it is atomic in Dart's single isolate: a payload older than
  /// the claim never writes, and a payload that lands after a newer
  /// claim restores the newer encoded payload instead of leaving its
  /// own stale bytes on disk. Bounded; evicting the oldest claims only
  /// reopens the race for keys idle long enough to fall out.
  ///
  /// Equal stamps tie-break on a claim sequence number assigned when
  /// the persist was INITIATED (the write/updateProgress call, before
  /// any queueing): the last-initiated payload wins, even when the
  /// earlier one lands last. Without it, two instances persisting the
  /// same fetch stamp raced on landing order and the stale payload
  /// could win by finishing second.
  static final Map<String, ({int stampMs, int seq, String encoded})>
  _latestClaim = {};
  static int _claimSeq = 0;

  /// Total encoded chars held by [_latestClaim], capped alongside
  /// the entry count: 1000 claims of a near-cap entry each would
  /// otherwise pin hundreds of MiB (adult payloads included) for
  /// the life of the process. 8 Mi chars matches the default total
  /// disk cap; evicting the oldest claims only reopens the race
  /// for keys idle long enough to fall out.
  static int _latestClaimChars = 0;
  static const int _maxClaimChars = 8 * 1024 * 1024;

  /// Claims are scoped to the underlying box: Hive-backed instances
  /// share one scope, an injected store is its own scope.
  String _claimKey(String key) => _store is HiveDetailOfflineStore
      ? 'hive|$key'
      : '${identityHashCode(_store)}|$key';

  void _claim(String key, int stampMs, int seq, String encoded) {
    final claimKey = _claimKey(key);
    final replaced = _latestClaim.remove(claimKey);
    if (replaced != null) _latestClaimChars -= replaced.encoded.length;
    _latestClaim[claimKey] = (stampMs: stampMs, seq: seq, encoded: encoded);
    _latestClaimChars += encoded.length;
    while (_latestClaim.length > 1000 ||
        (_latestClaimChars > _maxClaimChars && _latestClaim.length > 1)) {
      final evicted = _latestClaim.remove(_latestClaim.keys.first);
      if (evicted != null) _latestClaimChars -= evicted.encoded.length;
    }
  }

  /// Whether [claim] supersedes a payload stamped [stampMs] initiated
  /// at sequence [seq]: newer stamp, or same stamp initiated later.
  static bool _supersedes(
    ({int stampMs, int seq, String encoded}) claim,
    int stampMs,
    int seq,
  ) => claim.stampMs > stampMs || (claim.stampMs == stampMs && claim.seq > seq);

  /// After writing a payload stamped [stampMs] under [key], restore a
  /// newer claimed payload if one was claimed while our write was in
  /// flight (it may have landed and been overwritten by us). Returns
  /// whether we were superseded.
  Future<bool> _restoreIfSuperseded(String key, int stampMs, int seq) async {
    var superseded = false;
    while (true) {
      final latest = _latestClaim[_claimKey(key)];
      if (latest == null || !_supersedes(latest, stampMs, seq)) {
        return superseded;
      }
      superseded = true;
      final existing = await _store.read(key);
      // Already restored (or the newer payload landed itself): the
      // exact bytes decide, because an equal-stamp payload of our own
      // carries the same savedAtMs as the one that supersedes us.
      if (existing == latest.encoded) return superseded;
      await _store.write(key, latest.encoded);
      final nowClaim = _latestClaim[_claimKey(key)];
      if (nowClaim == null ||
          (nowClaim.stampMs == latest.stampMs && nowClaim.seq == latest.seq)) {
        return superseded;
      }
    }
  }

  static String _urlHash(String url) =>
      sha256.convert(utf8.encode(url)).toString();

  /// The lookup URL is hashed, never stored: a signed page URL in the key
  /// or the envelope would persist its token verbatim.
  static String _key(
    String identity,
    String sourceId,
    String url,
    String category,
  ) =>
      'v2|${Uri.encodeComponent(identity)}'
      '|${Uri.encodeComponent(normalizeDetailOfflineSourceId(sourceId))}'
      '|${Uri.encodeComponent(category)}|${_urlHash(url)}';

  /// v1 entries keyed (and enveloped) the raw URL. Delete them on sight,
  /// whichever identity they belong to — the token in the key is the leak.
  Future<void> _purgeLegacy() async {
    for (final k in await _store.keys()) {
      if (k.startsWith('v1|')) await _store.delete(k);
    }
  }

  /// Reads the snapshot for this title/category, or null when absent,
  /// gated out, expired or corrupt. Never throws.
  Future<DetailOfflineSnapshot?> read({
    required String sourceId,
    required String url,
    required String category,
  }) async {
    try {
      final g = gate;
      // Even under incognito: deleting a legacy entry that carries
      // a raw URL is removing a trace, not reading one. Skipped only
      // before a profile loads, when storage may not be ready at all.
      if (g.profileLoaded) await _purgeLegacy();
      if (!g.allows(adult: false)) return null;
      final key = _key(g.identity, sourceId, url, category);
      final raw = await _store.read(key);
      if (raw == null) return null;
      // Oversize is corrupt by construction (the writer caps at
      // maxEntryBytes): never jsonDecode a tampered multi-MB entry.
      if (raw.length > maxEntryBytes) {
        await _store.delete(key);
        return null;
      }
      final snap = _decode(raw, sourceId, url, category, g.identity);
      if (snap == null) {
        await _store.delete(key);
        return null;
      }
      // Re-gate on the decoded classification, and re-read the gate: a
      // profile/incognito/NSFW flip during the await must not let an
      // adult title (or another profile's entry) through.
      final g2 = gate;
      if (g2.identity != g.identity || !g2.allows(adult: snap.adult)) {
        return null;
      }
      return snap;
    } catch (_) {
      return null;
    }
  }

  /// Persists [detail] under the current identity. Returns false when the
  /// gate is closed for this title, the entry exceeds the size cap, a
  /// newer-stamped entry already sits under the key, or the gate flipped
  /// shut while the write was in flight (the entry is then deleted).
  /// [savedAt] is when the content was fetched, not when this persist
  /// happens — season/progress/enrichment re-persists pass the fetch
  /// stamp so stale content never looks fresh. Never throws.
  Future<bool> write({
    required MediaDetail detail,
    required String category,
    String? keySourceId,
    String? keyUrl,
    required int selectedSeason,
    bool seedAdult = false,
    bool? sourceAdult,
    int? progress,
    DateTime? savedAt,
    String? expectedIdentity,
  }) {
    // Initiation sequence for the equal-stamp tie-break, taken before
    // queueing so call order — not landing order — decides.
    final seq = ++_claimSeq;
    return _serialized(() async {
      try {
        final g0 = gate;
        if (g0.profileLoaded) await _purgeLegacy();
        final srcId = keySourceId ?? detail.sourceId;
        // Both spellings of the source are checked: keySourceId='' (the
        // title was opened without a source id) must not skip the NSFW
        // check for detail.sourceId, the source that served it. An
        // explicit sourceAdult:false cannot downgrade a flagged source.
        final srcAdult =
            (sourceAdult ?? false) ||
            _isAdultSource(srcId) ||
            _isAdultSource(detail.sourceId);
        final adult = detailOfflineIsAdult(
          detail,
          seedAdult: seedAdult,
          sourceAdult: srcAdult,
        );
        final g = gate;
        // Bound to the identity the fetch started under: a flip while
        // the fetch (or this queued persist) was in flight must not
        // write the content into the new identity's bucket.
        if (expectedIdentity != null && g.identity != expectedIdentity) {
          return false;
        }
        if (!g.allows(adult: adult)) return false;
        // A fetch stamp ahead of the clock (clock moved back between
        // fetch and persist) would decode as corrupt; clamp to now.
        final fetchedAt = savedAt ?? _now();
        final stamp = fetchedAt.isAfter(_now()) ? _now() : fetchedAt;
        final encoded = _encode(
          detail: detail,
          category: category,
          selectedSeason: selectedSeason,
          adult: adult,
          seedAdult: seedAdult,
          sourceAdult: srcAdult,
          progress: progress == null
              ? null
              : clampDetailOfflineProgress(progress),
          savedAt: stamp,
          keySourceId: srcId,
          keyUrl: keyUrl ?? detail.url,
        );
        if (utf8.encode(encoded).length > maxEntryBytes) return false;
        final key = _key(g.identity, srcId, keyUrl ?? detail.url, category);
        final stampMs = stamp.millisecondsSinceEpoch;
        // Atomic stamp claim across instances: an older payload must
        // not overwrite a newer snapshot (raced persists, a slow
        // enrichment landing after a refresh), even when the newer
        // payload has claimed but not yet landed.
        final claimed = _latestClaim[_claimKey(key)];
        if (claimed != null && _supersedes(claimed, stampMs, seq)) {
          return false;
        }
        _claim(key, stampMs, seq, encoded);
        final existing = await _store.read(key);
        if (existing != null && _savedAtMsOf(existing) > stampMs) {
          return false;
        }
        await _store.write(key, encoded);
        if (await _restoreIfSuperseded(key, stampMs, seq)) return false;
        final kept = await _evict(keepKey: key);
        if (!kept) return false;
        // Re-gate after the awaits: a profile/incognito/NSFW flip
        // mid-write must not leave this entry behind for the next read.
        final g2 = gate;
        if (g2.identity != g.identity || !g2.allows(adult: adult)) {
          await _store.delete(key);
          return false;
        }
        return true;
      } catch (_) {
        return false;
      }
    });
  }

  /// Updates only the view progress (season / tracker count) of an
  /// existing entry, keeping its original save stamp — moving through a
  /// cached page must not make stale data look fresh. A gate flip during
  /// the update deletes the entry instead of leaving it written.
  Future<void> updateProgress({
    required String sourceId,
    required String url,
    required String category,
    int? selectedSeason,
    int? progress,
    bool clearProgress = false,
  }) async {
    final seq = ++_claimSeq;
    try {
      // Identity of origin, captured before the read: the update may sit
      // in the persist queue while the profile/incognito/NSFW gate
      // flips, and writing then would file this identity's snapshot
      // under the new identity's key.
      final originIdentity = gate.identity;
      final snap = await read(sourceId: sourceId, url: url, category: category);
      if (snap == null) return;
      await _serialized(() async {
        final key = _key(originIdentity, sourceId, url, category);
        final g = gate;
        if (g.identity != originIdentity || !g.allows(adult: snap.adult)) {
          // Flip while queued: cancel, and delete the origin entry
          // rather than leave it written under a gate that just closed
          // (same fail-closed shape as a flip mid-write). Only the exact
          // snapshot we read is deleted — a newer entry that replaced
          // it while we queued is not ours to remove.
          final existing = await _store.read(key);
          if (existing != null &&
              _savedAtMsOf(existing) == snap.savedAt.millisecondsSinceEpoch) {
            await _store.delete(key);
          }
          return;
        }
        // A newer snapshot landed (or claimed) while we queued: our
        // stale copy must not overwrite it with only the progress
        // field moved.
        final snapStampMs = snap.savedAt.millisecondsSinceEpoch;
        final claimed = _latestClaim[_claimKey(key)];
        if (claimed != null && _supersedes(claimed, snapStampMs, seq)) {
          return;
        }
        final existing = await _store.read(key);
        if (existing != null && _savedAtMsOf(existing) > snapStampMs) {
          return;
        }
        final encoded = _encode(
          detail: snap.detail,
          category: category,
          selectedSeason: selectedSeason ?? snap.selectedSeason,
          adult: snap.adult,
          // The snapshot's classification already folds seed/source in;
          // re-assert it so the redundant flags cannot be downgraded by
          // a progress-only rewrite.
          seedAdult: snap.adult,
          sourceAdult: snap.adult,
          progress: clearProgress
              ? null
              : progress == null
              ? snap.progress
              : clampDetailOfflineProgress(progress),
          savedAt: snap.savedAt,
          keySourceId: sourceId,
          keyUrl: url,
        );
        if (utf8.encode(encoded).length > maxEntryBytes) return;
        // Same stamp, newer progress: refresh the claim so a superseded
        // older write restores this version, not the pre-progress one.
        _claim(key, snapStampMs, seq, encoded);
        await _store.write(key, encoded);
        if (await _restoreIfSuperseded(key, snapStampMs, seq)) return;
        final g2 = gate;
        if (g2.identity != originIdentity || !g2.allows(adult: snap.adult)) {
          await _store.delete(key);
        }
      });
    } catch (_) {
      // Best-effort: progress still lives in its own stores.
    }
  }

  /// Eviction is per identity: one profile's browsing must not evict
  /// another's snapshots, and the caps bound each identity separately.
  /// Future-stamped, expired and unparseable entries are deleted outright
  /// — their stamps cannot be honestly labelled or ordered. Key bytes
  /// count toward the total cap.
  /// Returns whether [keepKey] survived: eviction is strictly
  /// oldest-first, so a just-written entry carrying an old fetch stamp
  /// is itself the eviction candidate — newer entries are never
  /// sacrificed to keep the oldest one.
  Future<bool> _evict({required String keepKey}) async {
    final all = await _store.readAll();
    // Only the writer's own identity is evicted/cleaned: another
    // profile's expired/corrupt/over-cap entries are theirs to
    // clean on their own writes, never deleted cross-identity.
    final ownIdentity = keepKey.split('|').length > 1
        ? keepKey.split('|')[1]
        : null;
    final nowMs = _now().millisecondsSinceEpoch;
    final futureLimitMs = nowMs + const Duration(minutes: 5).inMilliseconds;
    final oldestLimitMs = nowMs - maxAge.inMilliseconds;
    final byIdentity =
        <String, List<({String key, int bytes, int savedAtMs})>>{};
    for (final e in all.entries) {
      final parts = e.key.split('|');
      if (parts.length == 5 && parts.first == 'v2' && parts[1] != ownIdentity) {
        continue;
      }
      if (parts.length != 5 || parts.first != 'v2') continue;
      final savedAtMs = _savedAtMsOf(e.value);
      if (parts.length != 5 ||
          parts.first != 'v2' ||
          savedAtMs <= 0 ||
          savedAtMs > futureLimitMs ||
          savedAtMs < oldestLimitMs) {
        await _store.delete(e.key);
        continue;
      }
      final bytes =
          utf8.encode(e.key).length + utf8.encode(e.value).length;
      byIdentity
          .putIfAbsent(parts[1], () => [])
          .add((key: e.key, bytes: bytes, savedAtMs: savedAtMs));
    }
    var keepSurvives = false;
    for (final entries in byIdentity.values) {
      entries.sort((a, b) => a.savedAtMs.compareTo(b.savedAtMs));
      var count = entries.length;
      var total = entries.fold<int>(0, (sum, e) => sum + e.bytes);
      for (final e in entries) {
        if (count <= maxEntries && total <= maxTotalBytes) {
          if (e.key == keepKey) keepSurvives = true;
          continue;
        }
        await _store.delete(e.key);
        count--;
        total -= e.bytes;
      }
    }
    return keepSurvives;
  }

  int _savedAtMsOf(String raw) {
    // The envelope stamp sits in the first bytes as written; read
    // it without decoding the whole (possibly tampered, multi-MB)
    // entry on every eviction pass. Oversize entries report 0 and
    // are deleted by eviction without ever being decoded.
    final head = raw.length > 8192 ? raw.substring(0, 8192) : raw;
    final m = RegExp(r'"savedAtMs"\s*:\s*(\d+)').firstMatch(head);
    if (m != null) return int.tryParse(m.group(1)!) ?? 0;
    if (raw.length > maxEntryBytes) return 0;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map && decoded['savedAtMs'] is int) {
        return decoded['savedAtMs'] as int;
      }
    } catch (_) {
      // Corrupt entries report 0 and are deleted by eviction.
    }
    return 0;
  }

  String _encode({
    required MediaDetail detail,
    required String category,
    required int selectedSeason,
    required bool adult,
    required bool seedAdult,
    required bool sourceAdult,
    required int? progress,
    required DateTime savedAt,
    required String keySourceId,
    required String keyUrl,
  }) {
    final map = detail.toJson();
    // Headers can carry Authorization/Cookie — never persisted.
    map.remove('coverHeaders');
    map['episodes'] = [for (final e in detail.episodes) _episodeToJson(e)];
    return jsonEncode({
      'v': 2,
      'keySourceId': normalizeDetailOfflineSourceId(keySourceId),
      'keyUrlHash': _urlHash(keyUrl),
      'savedAtMs': savedAt.millisecondsSinceEpoch,
      'category': category,
      'selectedSeason': clampDetailOfflineSeason(selectedSeason),
      'adult': adult,
      // Redundant with `adult` on purpose: decode re-derives the
      // classification from all three, so flipping one flag in the file
      // cannot downgrade an adult entry into the general bucket.
      'seedAdult': seedAdult,
      'sourceAdult': sourceAdult,
      'progress': progress,
      'detail': _sanitize(map),
    });
  }

  Map<String, dynamic> _episodeToJson(Episode e) => {
    'id': e.id,
    'title': e.title,
    'number': e.number,
    'url': e.url,
    'date': e.date,
    'thumbnail': e.thumbnail,
    'filler': e.filler,
    'season': e.season,
    'description': e.description,
    'metaTitle': e.metaTitle,
    'scanlator': e.scanlator,
    'rating': e.rating,
    'runtimeMinutes': e.runtimeMinutes,
    'unavailable': e.unavailable,
  };

  DetailOfflineSnapshot? _decode(
    String raw,
    String sourceId,
    String url,
    String category,
    String identity,
  ) {
    if (raw.length > maxEntryBytes) return null;
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return null;
    }
    if (decoded is! Map<String, dynamic>) return null;
    if (decoded['v'] != 2) return null;
    final savedAtMs = decoded['savedAtMs'];
    final cat = decoded['category'];
    final season = decoded['selectedSeason'];
    final adult = decoded['adult'];
    final seedAdult = decoded['seedAdult'];
    final sourceAdult = decoded['sourceAdult'];
    final progress = decoded['progress'];
    final detailRaw = decoded['detail'];
    if (savedAtMs is! int ||
        cat is! String ||
        cat != category ||
        season is! int ||
        adult is! bool ||
        seedAdult is! bool ||
        sourceAdult is! bool ||
        (progress != null && progress is! int) ||
        detailRaw is! Map<String, dynamic>) {
      return null;
    }
    // Tampered season/progress clamp into range rather than being
    // served verbatim (or nuking an otherwise sound snapshot).
    final clampedSeason = clampDetailOfflineSeason(season);
    final clampedProgress = progress == null
        ? null
        : clampDetailOfflineProgress(progress as int);
    final savedAt = DateTime.fromMillisecondsSinceEpoch(savedAtMs);
    final now = _now();
    // A stamp from the future or past the retention cap is not data we
    // can honestly label — treat it as corrupt/expired.
    if (savedAt.isAfter(now.add(const Duration(minutes: 5))) ||
        now.difference(savedAt) > maxAge) {
      return null;
    }
    // Re-sanitize on the way out: the file is not trusted, so a tampered
    // or half-written entry cannot serve back a stream URL, a signed
    // parameter or cover headers the writer would have stripped.
    final detailMap = _sanitize(detailRaw) as Map<String, dynamic>;
    final MediaDetail detail;
    try {
      final episodesRaw = detailMap['episodes'];
      final episodes = <Episode>[];
      if (episodesRaw is List) {
        for (final e in episodesRaw) {
          if (e is! Map<String, dynamic>) return null;
          episodes.add(_episodeFromJson(e));
        }
      } else if (episodesRaw != null) {
        return null;
      }
      final base = Map<String, dynamic>.from(detailMap)
        ..['episodes'] = const []
        ..remove('coverHeaders');
      detail = MediaDetail.fromJson(base).copyWith(episodes: episodes);
    } catch (_) {
      return null;
    }
    // The envelope key must match the lookup: the detail's own url/source
    // may legitimately differ (matched source), the key may not. The URL
    // is compared by hash — it is never stored.
    if (detail.title.isEmpty ||
        decoded['keyUrlHash'] != _urlHash(url) ||
        decoded['keySourceId'] !=
            normalizeDetailOfflineSourceId(sourceId)) {
      return null;
    }
    // Re-derive the classification from content, the redundant envelope
    // flags and the source's CURRENT NSFW flag (a source flagged since
    // the write reclassifies its entries). The stored `adult` flag alone
    // is never trusted downward.
    final effectiveAdult =
        adult ||
        detailOfflineIsAdult(
          detail,
          seedAdult: seedAdult,
          // The detail's own source counts too: an entry keyed under ''
          // (opened without a source id) must not skip the NSFW check
          // for the source that actually served it.
          sourceAdult:
              sourceAdult ||
              _isAdultSource(sourceId) ||
              _isAdultSource(detail.sourceId),
        );
    return DetailOfflineSnapshot(
      detail: detail,
      savedAt: savedAt,
      category: cat,
      selectedSeason: clampedSeason,
      adult: effectiveAdult,
      progress: clampedProgress,
      identity: identity,
    );
  }

  Episode _episodeFromJson(Map<String, dynamic> e) => Episode(
    id: EntityId(e['id'] as String),
    title: e['title'] as String,
    number: (e['number'] as num?)?.toDouble(),
    url: WebUrl(e['url'] as String),
    date: e['date'] as String?,
    thumbnail: e['thumbnail'] == null
        ? null
        : ImageUrl(e['thumbnail'] as String),
    filler: e['filler'] as bool? ?? false,
    season: (e['season'] as num?)?.toInt(),
    description: e['description'] as String?,
    metaTitle: e['metaTitle'] as String?,
    scanlator: e['scanlator'] as String?,
    rating: (e['rating'] as num?)?.toDouble(),
    runtimeMinutes: (e['runtimeMinutes'] as num?)?.toInt(),
    unavailable: e['unavailable'] as String?,
  );
}

final _credentialKey = RegExp(
  r'(token|secret|password|passwd|pwd|credential|authorization|authorisation|cookie|(?:api|access|private|public|session|secret|sign|auth)[_-]?key|key[_-]?pair|google[_-]?access[_-]?id|hdntl|hdnea|hdnts|session|bearer|jwt|signature|signed[_-]?url)',
  caseSensitive: false,
);

/// Query/matrix parameter names that authenticate or sign a URL, compared
/// normalized (camelCase split, lower-case, `-`/`.`→`_`, trailing `[]`
/// dropped, so `accessToken`, `auth-token` and `token[]` all count).
/// Prefixes cover the cloud signers; suffixes cover the long tail of
/// `*_token` / `*_secret` / `*_signature` spellings.
const Set<String> _signedParams = {
  'token',
  'auth_token',
  'access_token',
  'refresh_token',
  'id_token',
  'session_token',
  'jwt',
  'sign',
  'signature',
  'sig',
  'exp',
  'expires',
  'expires_at',
  'expiry',
  'expiration',
  'policy',
  'auth',
  'auth_key',
  'key',
  'api_key',
  'apikey',
  'access_key',
  'access_key_id',
  'aws_access_key_id',
  'secret_key',
  'key_pair_id',
  'password',
  'passwd',
  'secret',
  'client_secret',
  'session',
  'sessionid',
  'cookie',
  'bearer',
  'credential',
  'credentials',
  'hmac',
  'hash',
  'digest',
  'csrf',
  'token_id',
  'session_id',
  'auth_id',
  'access_id',
  'key_id',
  'code_verifier',
  'code_challenge',
  'otp',
  'hdnea',
  'hdntl',
  'hdnts',
  'authorization',
  'authorisation',
  'pwd',
  'passcode',
  'passphrase',
  'google_access_id',
  'client_id',
  'credential_id',
  'token_value',
  'secret_value',
  'pwd_hash',
  'password_hash',
  'otp_code',
  'pin_code',
  'auth_code',
  'access_code',
  'tokens',
  'api_keys',
  'private',
  // One-time / second-factor codes, however the partner is spelled.
  'confirmation_code',
  'email_code',
  'sms_code',
  'mfa_code',
  'totp_code',
  'two_factor_code',
  'recovery_code',
  'backup_code',
  'authenticator_code',
  'mfa',
  'totp',
  'two_factor',
  '2fa',
  // Signed-URL value spellings.
  'sign_value',
  'signed',
  'signed_value',
  'signed_url',
  'master_key',
  'encryption_key',
  'signing_key',
  'session_key',
  'sign_key',
  'verify_code',
  'one_time_code',
  'nonce',
  'ticket',
  'service_ticket',
  'xsrf',
  'signing',
  // Short signed-URL spellings (CDN signatures): md5/st/secure/
  // verify/expire authenticate exactly like signature/expires.
  'md5',
  'st',
  'secure',
  'verify',
  'expire',
  // Non-English password names, as parameters and map keys.
  'kata_sandi',
  'katasandi',
  'mot_de_passe',
  'contrasena',
  'passwort',
  'senha',
  'wachtwoord',
};

/// JSON string escapes decoded for judging: `data[\u0074oken]`,
/// `data[\"token\"]` and `\u0074oken` name the credential exactly
/// like their plain spellings. Bounded: one pass over `\uXXXX`,
/// then any remaining `\x` collapses to `x`.
String _decodeJsonEscapes(String value) {
  if (!value.contains(r'\')) return value;
  final unicode = value.replaceAllMapped(
    RegExp(r'\\u([0-9a-fA-F]{4})'),
    (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)),
  );
  return unicode.replaceAllMapped(
    RegExp(r'\\(.)', dotAll: true),
    (m) => m.group(1)!,
  );
}

bool _isSignedParam(String name) {
  // JSON escapes decode before judging (`\u0074oken`, `\"token\"`);
  // an escaped separator (`token\u003dsekret`) then cuts like a
  // plain one below.
  name = _decodeJsonEscapes(name);
  // An encoded equals/colon decoded into the name (`token%3Dsekret`
  // judged as `token=sekret`, `password%3Asekret`) still names the
  // credential before the separator.
  var rawName = name;
  final sep = rawName.indexOf(RegExp(r'[=:]'));
  if (sep >= 0) rawName = rawName.substring(0, sep);
  // Tabs/newlines/control characters inside a name (`tok\ten`,
  // `%09token`) are stripped the way browsers strip them from URLs —
  // they do not launder a credential parameter into an innocent one.
  // Fullwidth (`ｔｏｋｅｎ`) and zero-width/null (`tok\u200Ben`)
  // spellings fold the same way.
  // camelCase → snake_case before lower-casing: accessToken must land on
  // access_token, Key-Pair-Id on key_pair_id.
  var n = _foldInvisible(rawName)
      // Quoted bracket segments judge by the name inside the quotes,
      // however quoted: `data['token']`, `data["token"]`,
      // data[`token`], `data[“token”]`, `data[‘token’]` and the
      // JSON-escaped `data[\"token\"]` all name the credential
      // exactly like `data[token]`; `page['foo']` stays innocent.
      .replaceAll(RegExp(r'''['"`‘’“”«»‹›\\]'''), '')
      .replaceAll(RegExp(r'[\s\u0000-\u001f\u007f]'), '')
      // Acronym boundary first: AWSAccessKeyId → AWS_Access_Key_Id.
      .replaceAllMapped(
        RegExp(r'([A-Z]+)([A-Z][a-z])'),
        (m) => '${m.group(1)}_${m.group(2)}',
      )
      .replaceAllMapped(
        RegExp(r'(?<=[a-z0-9])(?=[A-Z])'),
        (_) => '_',
      )
      .toLowerCase()
      .replaceAll('-', '_')
      .replaceAll('.', '_');
  if (n.endsWith('[]')) n = n.substring(0, n.length - 2);
  // Named brackets judge by every segment: `token[foo]` and
  // `password[foo]` name the credential before the bracket exactly
  // like `data[token]` names it inside; `page[foo]` stays innocent.
  if (n.contains('[')) {
    final segments = n
        .split(RegExp(r'[\[\]]'))
        .where((part) => part.isNotEmpty && int.tryParse(part) == null);
    if (segments.any(_isSignedParam)) return true;
  }
  // Indexed spellings (`token[0]`, `token[12]`) judge by the name
  // before the index; bracketed spellings (`data[token]`) judge by
  // the name inside.
  n = n.replaceAll(RegExp(r'\[\d+\]'), '');
  n = n.replaceAll(RegExp(r'[\[\]]'), '');
  if (_signedParams.contains(n) ||
      n.startsWith('x_amz_') ||
      n.startsWith('x_goog_') ||
      n.startsWith('x_oss_') ||
      n.endsWith('_token') ||
      n.endsWith('_secret') ||
      n.endsWith('_signature') ||
      n.endsWith('_credential') ||
      n.endsWith('_credentials') ||
      n.endsWith('_key') ||
      n.endsWith('_access_id') ||
      n.endsWith('_access_key_id')) {
    return true;
  }
  // A credential word as one snake_case part authenticates wherever
  // it sits: credential_id, token_value, secret_value, pwd_hash,
  // password_hash, otp_code, pin_code, auth_code, tokens, api_keys,
  // is_private. Whole parts only — `author`, `pinned` and `monkey`
  // are innocent. `code` counts with an access/verification partner
  // (access_code), not alone (episode codes are metadata).
  final parts = n.split('_').where((p) => p.isNotEmpty).toSet();
  const credentialParts = {
    'token',
    'tokens',
    'secret',
    'secrets',
    'password',
    'passwords',
    'passwd',
    'pwd',
    'credential',
    'credentials',
    'authorization',
    'authorisation',
    'auth',
    'oauth',
    'otp',
    'pin',
    'bearer',
    'cookie',
    'session',
    'signature',
    'passcode',
    'passphrase',
    'private',
    'apikey',
    'apikeys',
    'keys',
    'signed',
    'mfa',
    'totp',
    'nonce',
    'ticket',
    'xsrf',
    'signing',
  };
  if (parts.any(credentialParts.contains)) return true;
  if (parts.contains('code') &&
      parts.intersection({
        'access',
        'verification',
        'security',
        'login',
        'reset',
        'activation',
        'confirm',
        'confirmation',
        'email',
        'sms',
        'mfa',
        'totp',
        'factor',
        'recovery',
        'backup',
        'authenticator',
        'verify',
        'onetime',
        'one',
      }).isNotEmpty) {
    return true;
  }
  // The same compounds without any separator: authkey, accesskey,
  // privatekey, sessionkey, secretkey, signkey, accesstoken,
  // clientsecret, userpassword, googleaccessid, … A credential word
  // glued to anything still authenticates.
  // Trailing digits do not launder either: `token2`, `auth1`.
  final compact =
      n.replaceAll('_', '').replaceAll(RegExp(r'\d+$'), '');
  const compactExact = {
    'authorization',
    'pwd',
    'auth',
    'oauth',
    'bearer',
    'cookie',
    'session',
    'jwt',
    'otp',
    'hmac',
    'csrf',
    'googleaccessid',
    'accessid',
    'authid',
    'tokenid',
    'sessionid',
    'keyid',
    'clientid',
    'key',
    'pass',
    'pin',
    'authorisation',
    'tokens',
    'apikeys',
    'private',
    'credentialid',
    'tokenvalue',
    'secretvalue',
    'pwdhash',
    'passwordhash',
    'otpcode',
    'pincode',
    'authcode',
    'accesscode',
    'confirmationcode',
    'emailcode',
    'smscode',
    'mfacode',
    'totpcode',
    'twofactorcode',
    'recoverycode',
    'backupcode',
    'authenticatorcode',
    'mfa',
    'totp',
    'twofactor',
    'signvalue',
    'signed',
    'signedvalue',
    'signedurl',
    'masterkey',
    'encryptionkey',
    'signingkey',
    'verifycode',
    'onetimecode',
    'nonce',
    'ticket',
    'serviceticket',
    'xsrf',
    'signing',
    'tokenhash',
    'secrethash',
  };
  if (compactExact.contains(compact)) return true;
  // Glued head+tail with no separator and no camelCase to split on
  // (all-lowercase `tokenvalue`, `usertokenvalue`): a credential head
  // with a value/hash/code/id tail, anchored so `secretary` and
  // `pinterest` stay innocent.
  if (RegExp(
    r'^(token|secret|password|passwd|pwd|credential|otp)(value|hash|code|id|key|s)$|^(sign|signed)(value|url)$',
  ).hasMatch(compact)) {
    return true;
  }
  if (RegExp(
    r'(token|secret|password|credential|otp|pin|auth|access|confirmation|email|sms|mfa|totp|twofactor|recovery|backup|authenticator|sign|signed|master|encryption|signing)(value|hash|code|id|key|url)$',
  ).hasMatch(compact)) {
    return true;
  }
  const compactSuffixes = [
    'token',
    'secret',
    'password',
    'passwd',
    'pwd',
    'passcode',
    'passphrase',
    'credential',
    'credentials',
    'signature',
    'authorization',
    'authorisation',
    'apikey',
    'accesskey',
    'privatekey',
    'publickey',
    'sessionkey',
    'secretkey',
    'signkey',
    'authkey',
    'accessid',
    'authid',
    'sessionid',
    'tokenid',
    'signedvalue',
    'signvalue',
    'signedurl',
    'masterkey',
    'encryptionkey',
    'signingkey',
    'nonce',
    'ticket',
    'xsrf',
    'signing',
    'verifycode',
    'onetimecode',
  ];
  return compactSuffixes.any(compact.endsWith);
}

/// Percent-decode repeatedly (bounded): `%2574oken` is `token` wearing
/// two layers, and one decode must not be the whole wall.
String _decodeRepeated(String value, {bool query = false}) {
  var v = value;
  for (var i = 0; i < 3; i++) {
    try {
      final decoded = query
          ? Uri.decodeQueryComponent(v)
          : Uri.decodeComponent(v);
      if (decoded == v) break;
      v = decoded;
    } catch (_) {
      break;
    }
  }
  return v;
}

/// Playable-stream extensions. A URL ending in one of these is never
/// persisted, wherever a source chose to put it.
const List<String> _streamExtensions = [
  '.m3u8',
  '.m3u',
  '.pls',
  '.hls',
  '.srt',
  '.vtt',
  '.ass',
  '.ssa',
  '.xspf',
  '.asx',
  '.mpd',
  '.m4s',
  '.mp4',
  '.m4v',
  '.mpg',
  '.mpeg',
  '.mkv',
  '.webm',
  '.ogv',
  '.ts',
  '.m2ts',
  '.mts',
  '.avi',
  '.mov',
  '.flv',
  '.wmv',
  '.asf',
  '.divx',
  '.ism',
  '.isma',
  '.ismv',
  '.3gp',
  '.mp3',
  '.m4a',
  '.aac',
  '.ogg',
  '.opus',
  '.flac',
  '.wav',
  '.wma',
  '.f4v',
  '.3gpp',
  '.m2v',
  '.sub',
  '.swf',
  '.rmvb',
  '.mp2',
  '.wax',
  '.smil',
  '.f4m',
  '.f4f',
  '.isml',
  '.vob',
  '.mka',
  '.3g2',
  '.rm',
  '.dts',
  '.ac3',
];

bool _isStreamPath(String path) {
  // Trailing slashes/dots do not launder a stream: /live.m3u8/ and
  // live.m3u8. are still one. Fullwidth/zero-width/word-joiner
  // spellings (`live．ｍ３ｕ`) fold first.
  // Double-encoded paths (`live%252Em3u8`) decode before judging.
  var p = _foldInvisible(_decodeRepeated(path)).toLowerCase();
  while (p.endsWith('/') || p.endsWith('.')) {
    p = p.substring(0, p.length - 1);
  }
  return _streamExtensions.any(p.endsWith);
}

/// Schemes that are never a safe page address: local files, script,
/// Android intent/content providers, session blobs and the streaming
/// transports. Only http/https (and relative/protocol-relative page
/// paths) are kept as addresses; everything else blanks.
const List<String> _dangerousSchemes = [
  'file',
  'javascript',
  'vbscript',
  'intent',
  'content',
  'android-app',
  'chrome',
  'view-source',
  'blob',
  'magnet',
  'ftp',
  'ftps',
  'ws',
  'wss',
  'smb',
  'ssh',
  'rtsp',
  'rtmp',
  'rtmps',
];

bool _hasDangerousScheme(String lower) =>
    _dangerousSchemes.any((s) => lower.startsWith('$s:'));

/// Whether a query VALUE smuggles a stream (`?file=video.mp4`,
/// `?file=live.m3u`, `?url=https://cdn.example/live.m3u8`,
/// `?next=file:///etc/passwd`, percent-encoded or not).
bool _valueIsStream(String value) {
  final lower = _foldInvisible(_decodeRepeated(value)).toLowerCase().trim();
  if (_hasDangerousScheme(lower)) return true;
  if (_isPlayableDataUri(lower)) return true;
  return _streamExtensions.any(
    (ext) =>
        RegExp('${RegExp.escape(ext)}' r'\.*($|[/?#&])').hasMatch(lower),
  );
}

/// A query VALUE that itself carries a credential assignment
/// (`?next=/home%3Ftoken%3D…`, `?next=password%3A…`, JSON
/// `{"password":"…"}` nested in a value, double-encoded or not): the
/// outer parameter looks innocent, the nested one authenticates.
bool _valueHasCredential(String value) {
  final decoded = _foldInvisible(_decodeRepeated(value));
  for (final m
      in RegExp(
        r'''(?<![A-Za-z0-9_\-.%\[\]'"])([A-Za-z0-9_\-.%\[\]'"]{1,512})\s*(?:=>|=)''',
      )
          .allMatches(decoded)) {
    if (_isSignedParam(_decodeRepeated(m.group(1)!, query: true))) {
      return true;
    }
  }
  // Colon/JSON form: `password: …`, `"api_key": "…"`, nested
  // brackets included (`token[foo][bar]: …`, `data[token]: …`).
  // The name must judge credential-shaped, so `https://…` and
  // `12:30` stay innocent.
  for (final m in RegExp(
    r'''(?<![A-Za-z0-9_\-])["']?([A-Za-z][A-Za-z0-9_\-]{0,255}(?:\[[^\[\]\s]{0,256}\]){0,64})["']?\s*:\s*\S''',
  ).allMatches(decoded)) {
    if (_isSignedParam(m.group(1)!)) return true;
  }
  // Bracketed assignments however spaced/quoted/escaped, colon or
  // equals: `data[ oauth_token ]: …`, data[`session_token`]=…,
  // `data[“x-api-key”]: …`, `data[\u0074oken]: …`. The bracket
  // segment judges by the same wall as a signed parameter, so a
  // compound segment (`oauth_token`, `sessionToken`) counts
  // exactly like the bare parameter; `page[ foo ]: 2` stands.
  for (final m in RegExp(
    r'''(?<![A-Za-z0-9_\-])([A-Za-z][A-Za-z0-9_\-]{0,255}(?:\s{0,8}\[[^\[\]]{0,256}\]){1,64})\\?["'`“”‘’]?\s*(?::|=>|=)\s*\S''',
  ).allMatches(decoded)) {
    if (_isSignedParam(m.group(1)!)) return true;
  }
  if (RegExp(
    r'\b(proxy-authorization|authorization|authorisation)["'
    r"']?\s*(?::\s*|=>\s*|=\s*|\s+)"
    r'(?!(?:the|is|was|are|a|an|required|missing|failed|error)\b)'
    r'(?:[A-Za-z][A-Za-z0-9._-]*\s+)?\S',
    caseSensitive: false,
  ).hasMatch(decoded)) {
    return true;
  }
  if (RegExp(
    r'\b(passwords?|passwd|pwd|tokens?|secrets?|api[_ -]?keys?)\s+is\s*:?\s*\S',
    caseSensitive: false,
  ).hasMatch(decoded)) {
    return true;
  }
  // Digest header parameters (`Digest username="…", response="…"`)
  // authenticate as a set; the response value is the credential.
  if (RegExp(
    r'\bdigest\b[^\n]{0,1024}?\bresponse\s*=',
    caseSensitive: false,
  ).hasMatch(decoded)) {
    return true;
  }
  return false;
}

/// `data:video/…`, `data:audio/…` and the streaming-manifest data URIs
/// are playable addresses, not metadata. `data:image/…` is not.
bool _isPlayableDataUri(String lower) {
  if (!lower.startsWith('data:')) return false;
  final mime = lower.substring(5).split(RegExp(r'[;,]')).first.trim();
  return mime.startsWith('video/') ||
      mime.startsWith('audio/') ||
      mime == 'application/x-mpegurl' ||
      mime == 'application/vnd.apple.mpegurl' ||
      mime == 'application/dash+xml' ||
      mime.endsWith('mpegurl') ||
      // An HTML/script/octet-stream data URI is a document or a
      // download wearing an address, not metadata: it blanks like a
      // stream. data:image/… still stands.
      mime == 'text/html' ||
      mime == 'application/xhtml+xml' ||
      mime == 'text/javascript' ||
      mime == 'application/javascript' ||
      mime.contains('octet-stream');
}

/// Recursive sanitizer: drops credential-shaped keys anywhere in the
/// payload and strips signed/credential parameters (query, fragment and
/// matrix `;` params) plus any userinfo from every URL-shaped string.
/// Stream URLs never enter the snapshot in the first place; this is the
/// second wall.
Object? _sanitize(Object? value) {
  if (value is Map) {
    return {
      for (final e in value.entries)
        // Map keys judge by the same wall as parameters (decoded,
        // folded): authorisation, credentialId, tokenValue,
        // otpCode, accessCode, tokens, apiKeys, private all drop.
        if (!_credentialKey.hasMatch(_foldInvisible('${e.key}')) &&
            !_isSignedParam(_decodeRepeated('${e.key}', query: true)))
          '${e.key}': _sanitize(e.value),
    };
  }
  if (value is List) return [for (final v in value) _sanitize(v)];
  if (value is String) return _sanitizeString(value);
  return value;
}

/// Credential names as they appear in prose/JSON, longest first so
/// `access_token` wins over `token`.
const String _credentialProseName =
    r'(?:proxy-authorization|authorization|authorisation'
    r'|access[_-]?token|refresh[_-]?token|id[_-]?token|auth[_-]?token'
    r'|oauth[_-]?token|session[_-]?token|bearer[_-]?token|api[_-]?token'
    r'|csrf[_-]?token|accessToken|refreshToken|idToken|authToken'
    r'|oauthToken|sessionToken|bearerToken|apiToken'
    r'|x[_-]?(?:api[_-]?key|auth[_-]?token|access[_-]?token|session[_-]?token)'
    r'|api[_-]?keys?|apiKeys?|client[_-]?secret'
    r'|private[_-]?key|access[_-]?key|secret[_-]?key'
    r'|master[_-]?key|encryption[_-]?key|signing[_-]?key'
    r'|auth[_-]?key|session[_-]?key|sign[_-]?key'
    r'|signed[_-]?url|signed[_-]?value|sign[_-]?value|signed'
    r'|token[_-]?id|session[_-]?id|auth[_-]?id|access[_-]?id|key[_-]?id'
    r'|credentialId|tokenValue|secretValue|passwordHash|pwdHash'
    r'|confirmation[_-]?code|email[_-]?code|sms[_-]?code|mfa[_-]?code'
    r'|totp[_-]?code|two[_-]?factor[_-]?code|recovery[_-]?code'
    r'|backup[_-]?code|authenticator[_-]?code'
    r'|otpCode|pinCode|authCode|accessCode'
    r'|verify[_-]?code|verifyCode|one[_-]?time[_-]?code|oneTimeCode'
    r'|token[_-]?hash|tokenHash|secret[_-]?hash|secretHash'
    r'|service[_-]?ticket|serviceTicket|ticket|nonce|xsrf|signing'
    r'|tokens?|passwords?|passwd|pwd|secrets?|credentials?'
    r'|cookie|session|signature|passcode|passphrase|otp|pin|bearer'
    r'|jwt|hmac|csrf|mfa|totp'
    // Short / colon-form names the signed-parameter wall already
    // judges (`{"auth":"…"}`, `sig: …`, `hash: …`,
    // `credential_id: …`, `2fa: …`) and non-English password
    // prose (`kata sandi: …`, `mot de passe: …`, `contrasena: …`,
    // `passwort: …`).
    r'|credential[_-]?id|auth|sig|hash|2fa'
    r'|kata[_ ]?sandi|mot[_ ]de[_ ]passe|contrase(?:n|ñ)a|passwort'
    r'|senha|wachtwoord)';

/// Bracket-only credential vocabulary: `data[auth]`, `data[oauth]`,
/// `data[key]`, `data[pass]` and `data[private]` name a credential
/// inside brackets (the query wall already judges them so), while
/// bare prose `key:` / `private:` stays narrative.
const String _credentialBracketVocab =
    '(?:$_credentialProseName|auth|oauth|key|pass|private)';

/// A credential name wearing bracket segments, however deep:
/// `token[foo][bar]` names the credential before the brackets,
/// `data[foo][token][bar]` names it inside one, quoted or not
/// (`data['token']`, `data["token"]`). An innocent
/// `page[foo][bar]` matches neither shape and stands.
// Bracket segments are bounded in length and count and may not
// contain a nested `[`: an unclosed-bracket description
// (`a[a[a[...`, 40 KB) then scans a bounded window per position
// instead of rescanning to the end of the string from every
// position (quadratic freeze). Real credential segments are
// short names; 256 chars / 64 segments is generous headroom.
const String _credentialProseBracketName =
    '(?:$_credentialProseName(?:\\[[^\\[\\]\\s]{0,256}\\]){0,64}'
    '|(?:auth|oauth|key|pass|private)(?:\\[[^\\[\\]\\s]{0,256}\\]){1,64}'
    '|(?<![A-Za-z0-9_-])[A-Za-z][A-Za-z0-9_-]{0,255}(?:\\[[^\\[\\]\\s]{0,256}\\]){0,64}'
    '\\[["\']?$_credentialBracketVocab["\']?\\]'
    '(?:\\[[^\\[\\]\\s]{0,256}\\]){0,64})';

/// A bracketed name in prose, however spaced/quoted/escaped:
/// `data[oauth_token]`, `data[ session_token ]`, data[`bearer_token`],
/// `data[“x-api-key”]`, `data[\"api_token\"]`, `data[\u0074oken]`.
/// Group 1 is the name; the segment inside the brackets judges by
/// the same wall as a signed parameter, so compound segments count
/// exactly like the bare parameter and `page[foo]` stands.
const String _bracketProseName =
    r'''[A-Za-z][A-Za-z0-9_\-]{0,255}(?:\s{0,8}\[[^\[\]]{0,256}\]){1,64}''';

/// Strips credential assignments written as prose or JSON rather than
/// as URL parameters: `Authorization: Bearer …`, `password: …`,
/// `token: …`, `api_key: …`, `"password": "…"`, `"api_key"="…"`.
/// Innocent colon prose (`Episode: 1`, `Title: Foo`) stands — only a
/// credential-shaped name loses its value.
String _stripCredentialProse(String value) {
  // Generic bracketed assignments first, judged segment by segment
  // through the signed-parameter wall (compound segments such as
  // `oauth_token`/`sessionToken`/`x-api-key`, spaced segments,
  // backtick/curly-quoted segments and JSON escapes included).
  // Colon and equals forms alike, URL query included: what remains
  // re-enters the URL/embedded wall, so a stream address that merely
  // carried the pair still blanks whole instead of returning
  // mutilated, and innocent neighbours (`page=2`) survive rebuild.
  var bracketStripped = value.replaceAllMapped(
    RegExp(
      '(?<![A-Za-z0-9_\\-"\'`“”‘’\\\\])(?:\\\\?["\'`“”‘’])?($_bracketProseName)(?:\\\\?["\'`“”‘’])?\\s*:\\s*'
      '(?:\\\\?"(?:[^"\\\\]|\\\\.)*\\\\?"|"[^"]*"|\'[^\']*\'|[^\\s,;]+)',
      caseSensitive: false,
    ),
    (m) => _isSignedParam(m.group(1)!) ? '' : m.group(0)!,
  );
  bracketStripped = bracketStripped.replaceAllMapped(
    RegExp(
      '(?<![A-Za-z0-9_\\-"\'`“”‘’\\\\])(?:\\\\?["\'`“”‘’])?($_bracketProseName)(?:\\\\?["\'`“”‘’])?'
      '(?:\\s*(?:=>|=)\\s*(?:\\\\?"(?:[^"\\\\]|\\\\.)*\\\\?"|"[^"]*"|\'[^\']*\')'
      '|(?:\\s+=>\\s*|\\s*=>\\s+|=>|\\s+=\\s*|\\s*=\\s+|(?<=\\])=)'
      '(?:[^\\s&;,]+))',
      caseSensitive: false,
    ),
    (m) => _isSignedParam(m.group(1)!) ? '' : m.group(0)!,
  );
  value = bracketStripped;
  // Digest authentication first: the generic Authorization rule below
  // would eat only the word Digest and leave username/response behind.
  // The whole parameter set goes, quoted or not, comma- or
  // space-separated; a bare `Digest response="…"` counts too.
  var out = value.replaceAll(
    RegExp(
      r'''\b(?:(?:proxy-authorization|authorization|authorisation|www-authenticate)["']?\s*(?::\s*|=>\s*|=\s*|\s+)Digest\b|Digest\b)(?:\s*[\w-]+\s*=\s*(?:"[^"]*"|'[^']*'|[^\s,]+),?)+''',
      caseSensitive: false,
    ),
    '',
  );
  // Generic scheme: `Authorization: Token …`, `Authorization ApiKey …`
  // and any other scheme word carry the credential after them, not
  // only Bearer/Basic. Stopwords are not schemes, so narrative
  // `Authorization is required` stands. The space separator must
  // not swallow an equals sign (`Authorization = Bearer …` is the
  // equals rule below, not a scheme named `=`).
  out = out.replaceAll(
    RegExp(
      r'\b(?:proxy-authorization|authorization|authorisation)["'
      r"']?\s*(?::\s*|\s+(?!=))"
      r'(?!(?:the|is|was|are|a|an|required|missing|failed|error)\b)'
      r'''(?:[A-Za-z][A-Za-z0-9._-]*\s+)?(?:"[^"]*"|'[^']*'|\S+)''',
      caseSensitive: false,
    ),
    '',
  );
  // Equals/arrow separator with a generic scheme: `Authorization=
  // Bearer …`, `Authorization = Token …`, `Proxy-Authorization=>
  // Basic …` carry scheme and credential as two tokens. The plain
  // equals rule below would eat only the scheme word and leave the
  // credential standing, and the embedded-assignment wall only sees
  // the first token. Requiring the scheme+space+credential shape
  // keeps a URL query (`?authorization=Bearer%20…&page=2`, one
  // token) on the URL wall, which drops the parameter whole and
  // keeps its innocent neighbours.
  out = out.replaceAll(
    RegExp(
      r'\b(?:proxy-authorization|authorization|authorisation)["'
      r"']?\s*(?:=>|=)\s*"
      r'(?!(?:the|is|was|are|a|an|required|missing|failed|error)\b)'
      r'''[A-Za-z][A-Za-z0-9._-]*\s+(?:"[^"]*"|'[^']*'|\S+)''',
      caseSensitive: false,
    ),
    '',
  );
  out = out.replaceAll(
    RegExp(
      '["\']?$_credentialProseBracketName["\']?\\s*:\\s*(?:"[^"]*"|\'[^\']*\'|[^\\s,;]+)',
      caseSensitive: false,
    ),
    '',
  );
  // Equals/arrow assignments in their prose spellings: quoted
  // JSON-style (`"password"="…"`, `"password" => "…"`), a quoted
  // value (`token="…"`), spaces around the separator
  // (`password = …`), or an arrow (`password => …`,
  // `password=>…`). A bare contiguous `token=…` is deliberately
  // NOT stripped here: inside a URL it belongs to the URL wall
  // (which also blanks the stream, drops `token[]=` and decodes
  // `%2574oken=`), and as a bare prose assignment the
  // embedded-assignment wall drops it by the same signed-param
  // judgement. Stripping it here first would return the mutilated
  // URL (`live.m3u8?`, `?&page=2`) before that wall ever saw it.
  out = out.replaceAll(
    RegExp(
      '(?:["\']$_credentialProseBracketName["\']\\s*(?:=>|=)\\s*(?:"[^"]*"|\'[^\']*\'|[^\\s&;,]+)'
      '|$_credentialProseBracketName\\s*(?:=>|=)\\s*(?:"[^"]*"|\'[^\']*\')'
      '|$_credentialProseBracketName(?:\\s+=>\\s*|\\s*=>\\s+|=>|\\s+=\\s*|\\s*=\\s+)(?:[^\\s&;,]+))',
      caseSensitive: false,
    ),
    '',
  );
  // `password is …` / `token is …` / `api key is …` are assignments
  // wearing prose clothes.
  out = out.replaceAll(
    RegExp(
      r'''\b(?:passwords?|passwd|pwd|tokens?|secrets?|api[_ -]?keys?)\s+is\s*:?\s*(?:"[^"]*"|'[^']*'|\S+)''',
      caseSensitive: false,
    ),
    '',
  );
  // A bare Bearer credential with no header name in front of it.
  // Token-shaped only (digit/dot/underscore/hyphen inside, or long),
  // so narrative `bearer bonds` stands.
  out = out.replaceAll(
    RegExp(
      r'\bBearer\s+(?:(?=[A-Za-z0-9._\-~+/=]*[0-9._\-])[A-Za-z0-9._\-~+/=]{4,}'
      r'|[A-Za-z0-9._\-~+/=]{16,})',
      caseSensitive: false,
    ),
    '',
  );
  return out;
}

/// Embedded links in prose: absolute, protocol-relative and magnet
/// (any case), playable data:/blob: URIs, dangerous schemes
/// (file:/javascript:/intent:/content:/…), bare credential fragments
/// (`#access_token=…`), relative matrix params (`watch;token=…/1`),
/// percent-encoded addresses (`watch%3Ftoken%3D…`, `live.M3U8%3F…`),
/// bare credential assignments (`token=…`) and relative stream paths.
/// The callback decides per match: innocent fragments/assignments/
/// encodings are kept verbatim, credential-shaped ones are stripped
/// or dropped through the same wall as a standalone URL.
/// Alternatives are boundary-anchored with bounded runs, so a
/// 40 KB word/bracket-junk description scans linearly instead
/// of rescanning to the end from every position.
final _embeddedUrl = RegExp(
  r'(?<![A-Za-z0-9_])(?:https?://|//|magnet:)\S+'
  r'|(?<![A-Za-z0-9_])(?:file|javascript|vbscript|intent|content|android-app|chrome|view-source|ftp|ftps|ws|wss|smb|ssh|rtsp|rtmp|rtmps):\S+'
  r'|(?<![A-Za-z0-9_+.\-])[a-z][a-z0-9+.\-]{0,63}://\S+'
  r'|(?<![A-Za-z0-9_])(?:data:|blob:)\S+'
  r'|#[\w\-~%]{1,512}(?:\[[^\[\]\s]{0,256}\]){0,64}=[^\s]*'
  r'|(?<![\w\-~%.])(?:[\w\-~%.]{1,512})?(?:;[\w\-~%]{1,512}(?:\[[^\[\]\s]{0,256}\]){0,64}=[^\s/;]*)+(?:/[^\s]*)?'
  r'|(?<![\w\-~%./])[\w\-~%./:]{0,256}%[0-9a-fA-F]{2}[^\s]*'
  r'|(?<![\w\-~%])[\w\-~%\u200B-\u200D\u2060\uFEFF\u0000]{1,512}(?:\[[^\[\]\s]{0,256}\]){0,64}=[^\s]*'
  r'|(?<![\w\-~%./])(?:\.{1,2}/|/)?[\w\-~%][\w\-./%~]{0,8192}\.(?:m3u8|m3u|pls|hls|srt|vtt|ass|ssa|xspf|asx|mpd|m4s|mp4|m4v|mpg|mpeg|mkv|webm|ogv|m2ts|mts|ts|avi|mov|flv|wmv|asf|divx|isma|ismv|ism|3gpp|3gp|mp3|m4a|aac|ogg|opus|flac|wav|wma|f4v|m2v|sub|swf|rmvb|mp2|wax|smil|f4m|f4f|isml|vob|mka|3g2|rm|dts|ac3)\.*(?:[/?#]\S*)?'
  r'|(?<![\w\-~%.])(?:\.{1,2}/|/)[\w\-./%~]{0,8192}(?:[?#]\S*)?'
  r'|(?<![\w\-~%./])[\w\-~%]{1,512}/[\w\-./%~]{0,2048}[?#]\S+',
  caseSensitive: false,
);

/// The fully-decoded form of [core] when decoding reveals a credential
/// or a playable address (`watch%3Ftoken%3D…`, double-encoded or not);
/// null when the encoding is innocent and the original stands.
String? _decodedCredentialForm(String core) {
  final decoded = _decodeRepeated(core);
  if (decoded == core) return null;
  final lower = decoded.toLowerCase();
  if (_hasDangerousScheme(lower) ||
      _isPlayableDataUri(lower) ||
      _valueIsStream(decoded) ||
      _valueHasCredential(decoded)) {
    return decoded;
  }
  return null;
}

String _sanitizeString(String value) {
  final trimmed = value.trim();
  // A single token is URL-shaped until proven prose: absolute,
  // protocol-relative (//cdn/…), root-relative (/watch/1?token=…) and
  // plain relative (watch/1?token=…, ../live.m3u8) all go through the
  // same wall. Plain words survive it unchanged.
  if (trimmed.isNotEmpty && !trimmed.contains(RegExp(r'\s'))) {
    // Fullwidth/zero-width/null spellings judge folded (`ｔｏｋｅｎ＝…`,
    // `tok\u200Ben=…`, `ｆｉｌｅ：///…`); an innocent folded form
    // (`Ｒｅ：Ｚｅｒｏ`) keeps the original spelling.
    final folded = _foldInvisible(trimmed);
    if (folded != trimmed &&
        (_hasDangerousScheme(folded.toLowerCase()) ||
            _valueHasCredential(folded) ||
            _valueIsStream(folded) ||
            _isStreamPath(folded.split(RegExp(r'[?#]')).first))) {
      return _sanitizeString(folded);
    }
    if (_hasDangerousScheme(trimmed.toLowerCase())) return '';
    // A bare matrix/fragment credential is not an address to keep.
    if (trimmed.startsWith(';')) return '';
    // Colon/JSON credential as a lone token: `password:…`,
    // `"api_key":"…"`, `Authorization:Bearer…`.
    final proseStripped = _stripCredentialProse(trimmed);
    // Re-enter the wall with what remains: a stream address that
    // merely carried a colon credential (`live.m3u8?next=data[token]:…`)
    // must still blank whole, not return mutilated.
    if (proseStripped != trimmed) {
      return _sanitizeString(proseStripped.trim());
    }
    // Percent-encoded address (`watch%3Ftoken%3D…&page=3`,
    // `live.M3U8%3F…`): decode first, then run the decoded form
    // through the same wall, so innocent pairs survive decoding.
    // Absolute URLs skip this — their query values are checked nested
    // inside _sanitizeUrl instead of decoding the whole address.
    if (!trimmed.contains('://')) {
      final decoded = _decodedCredentialForm(trimmed);
      if (decoded != null) return _sanitizeString(decoded);
    }
    // Bare assignment(s) as a lone token: `token=…` / `file=live.m3u`
    // drop, `page=2` stands, `token=…&page=2` keeps the page. (Also
    // where an encoded-equals form lands after decoding:
    // `token%3D…` → `token=…` → here.)
    if (!trimmed.contains('/') &&
        !trimmed.contains('?') &&
        !trimmed.contains('#') &&
        !trimmed.contains(';') &&
        trimmed.contains('=')) {
      final keptPairs = <String>[];
      var dropped = false;
      for (final pair in trimmed.split('&')) {
        final eq = pair.indexOf('=');
        final name = eq < 0 ? pair : pair.substring(0, eq);
        final rest = eq < 0 ? '' : pair.substring(eq + 1);
        if (_isSignedParam(_decodeRepeated(name, query: true)) ||
            _valueIsStream(rest) ||
            _valueHasCredential(rest)) {
          dropped = true;
        } else {
          keptPairs.add(pair);
        }
      }
      return dropped ? keptPairs.join('&') : value;
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return value;
    // Only URL-shaped tokens enter the wall. A bare title/genre/date
    // ('Re:Zero', '18+', '2026-12-18') is prose, not an address, and
    // rebuilding it as a Uri would corrupt it.
    final pathPart = trimmed.split(RegExp(r'[?#]')).first;
    final urlShaped =
        uri.host.isNotEmpty ||
        uri.scheme == 'http' ||
        uri.scheme == 'https' ||
        uri.scheme == 'data' ||
        // Any other hierarchical scheme (intent://, content://,
        // ftp://, ws://, …) enters the wall and blanks there: only
        // http/https page addresses are safe to keep.
        trimmed.contains('://') ||
        trimmed.startsWith('//') ||
        trimmed.startsWith('/') ||
        trimmed.startsWith('./') ||
        trimmed.startsWith('../') ||
        trimmed.contains('?') ||
        trimmed.contains('#') ||
        (trimmed.contains(';') && trimmed.contains('=')) ||
        _isStreamPath(pathPart);
    if (!urlShaped) return value;
    return _sanitizeUrl(uri, original: trimmed);
  }
  // Prose (synopses, descriptions): every embedded link goes through the
  // same wall — stream links blank out, signed parameters strip, and
  // colon/JSON credential assignments (`password: …`,
  // `"api_key": "…"`, `Authorization: Bearer …`) lose their values.
  // Fullwidth/zero-width/null spellings judge folded when folding
  // reveals a credential, a dangerous scheme or a stream; innocent
  // fullwidth prose keeps its original spelling.
  var working = value;
  final foldedProse = _foldInvisible(value, keepWhitespace: true);
  if (foldedProse != value) {
    final foldedLower = foldedProse.toLowerCase();
    if (_valueHasCredential(foldedProse) ||
        _dangerousSchemes.any((s) => foldedLower.contains('$s:')) ||
        foldedLower.contains('data:') ||
        foldedLower.contains('blob:') ||
        _streamExtensions.any(foldedLower.contains)) {
      working = foldedProse;
    }
  }
  // Browsers strip tabs/newlines inside URLs, so `tok\ten=…` in prose
  // is a credential assignment wearing a tab. Join only where an
  // assignment follows — ordinary tabbed prose keeps its whitespace.
  working = working.replaceAllMapped(
    RegExp(r'(?<=[\w%&=/?#;.\-])[\t\r\n]+(?=[\w\-~%]*[=:])'),
    (_) => '',
  );
  working = _stripCredentialProse(working);
  final lower = working.toLowerCase();
  if (!lower.contains('://') &&
      !_dangerousSchemes.any((s) => lower.contains('$s:')) &&
      !lower.contains('//') &&
      !lower.contains('?') &&
      !lower.contains('#') &&
      !lower.contains(';') &&
      !lower.contains('%') &&
      !lower.contains('=') &&
      !lower.contains('data:') &&
      !lower.contains('blob:') &&
      !_streamExtensions.any(lower.contains)) {
    return working;
  }
  final joined = working;
  return joined.replaceAllMapped(_embeddedUrl, (m) {
    final link = m.group(0)!;
    // Trailing sentence punctuation is not part of the link.
    final trail = RegExp(r'[).,;!?]+$').firstMatch(link);
    final core = trail == null ? link : link.substring(0, trail.start);
    final suffix = trail == null ? '' : link.substring(trail.start);
    if (core.isEmpty) return suffix;
    final coreLower = core.toLowerCase();
    // Dangerous schemes blank whole, wherever they hide in prose.
    if (_hasDangerousScheme(coreLower)) return suffix;
    // Bare fragment: `#access_token=…` drops whole (the fragment is
    // where tokens hide); an innocent `#chapter=2` anchor stands.
    if (core.startsWith('#')) {
      final eq = core.indexOf('=');
      final name = eq < 0 ? core.substring(1) : core.substring(1, eq);
      final rest = eq < 0 ? '' : core.substring(eq + 1);
      if (_isSignedParam(_decodeRepeated(name, query: true)) ||
          _valueIsStream(rest) ||
          _valueHasCredential(rest)) {
        return suffix;
      }
      return '$core$suffix';
    }
    // Bare matrix credential: `;token=…` alone is not an address.
    if (core.startsWith(';')) return suffix;
    // Percent-encoded address: only when decoding reveals a credential
    // or a stream; innocent encodings (`hello%20world`) stand verbatim.
    if (core.contains('%') && !core.contains('://')) {
      final decoded = _decodedCredentialForm(core);
      if (decoded != null) return '${_sanitizeString(decoded)}$suffix';
      if (!core.contains('/') &&
          !core.contains('?') &&
          !core.contains('#') &&
          !core.contains(';')) {
        // Bare assignment with an encoded name/value is judged below;
        // anything else encoded and innocent stands.
        if (!core.contains('=')) return '$core$suffix';
      }
    }
    // Bare assignment: `token=…` / `file=video.mp4` drop, `page=2`
    // and other innocent assignments stand.
    if (!core.contains('/') &&
        !core.contains('?') &&
        !core.contains('#') &&
        !core.contains(';') &&
        core.contains('=') &&
        !coreLower.startsWith('data:') &&
        !coreLower.startsWith('blob:')) {
      final eq = core.indexOf('=');
      final name = core.substring(0, eq);
      final rest = core.substring(eq + 1);
      if (_isSignedParam(_decodeRepeated(name, query: true)) ||
          _valueIsStream(rest) ||
          _valueHasCredential(rest)) {
        return suffix;
      }
      return '$core$suffix';
    }
    final parsed = Uri.tryParse(core);
    if (parsed == null) return suffix;
    return '${_sanitizeUrl(parsed, original: core)}$suffix';
  });
}

bool _segmentIsCredential(String segment) {
  final eq = segment.indexOf('=');
  if (eq > 0) {
    final name = segment.substring(0, eq);
    final rest = segment.substring(eq + 1);
    return _isSignedParam(_decodeRepeated(name, query: true)) ||
        _valueIsStream(rest) ||
        _valueHasCredential(rest);
  }
  return _valueHasCredential(segment);
}

String _sanitizeUrl(Uri uri, {required String original}) {
  final scheme = uri.scheme.toLowerCase();
  // data:video/audio and the manifest data URIs are playable by mime
  // type. data:image and friends are metadata and stand.
  if (scheme == 'data') {
    return _isPlayableDataUri(original.toLowerCase()) ? '' : original;
  }
  // Only http/https page addresses (and relative/protocol-relative
  // paths, scheme empty) are safe to keep. Every other scheme —
  // file:, javascript:, intent:, content:, blob:, magnet:, the
  // streaming transports, ftp/ws/… — blanks whole.
  if (scheme.isNotEmpty && scheme != 'http' && scheme != 'https') {
    return '';
  }
  // Matrix parameters (`/watch;token=…/1`) ride in the path; the segment
  // before the first `;` is the address, the rest can authenticate.
  // A whole segment that is itself a credential/stream assignment
  // (`/token=…/1`, `/file=live.m3u`, decoded from `token%3D…` too)
  // drops; an innocent `/genre=action` segment stands.
  final segments = [
    for (final s in uri.pathSegments)
      if (!_segmentIsCredential(s.split(';').first)) s.split(';').first,
  ];
  final path = '/${segments.join('/')}';
  // A playable stream (or torrent magnet) is never persisted, wherever a
  // source chose to put it — episode rows keep page URLs only. Relative
  // and protocol-relative spellings count exactly like absolute ones.
  if (_isStreamPath(path)) return '';
  // YouTube's signed playback endpoint is a stream however its
  // parameters are spelled (`googlevideo.com/videoplayback?…`).
  if ((uri.host == 'googlevideo.com' ||
          uri.host.endsWith('.googlevideo.com')) &&
      path.contains('videoplayback')) {
    return '';
  }
  // Query pairs split on `;` as well as `&`: `?a=1;token=…` is one pair
  // to Uri.queryParameters and would smuggle the token through as a value.
  final kept = <String, String>{};
  for (final pair in uri.query.split(RegExp(r'[&;]'))) {
    if (pair.isEmpty) continue;
    final eq = pair.indexOf('=');
    final name = eq < 0 ? pair : pair.substring(0, eq);
    final decodedName = Uri.decodeQueryComponent(name);
    // Double-encoded and tab-bearing names judge by their fully
    // decoded form; the kept spelling stays the once-decoded one.
    if (_isSignedParam(_decodeRepeated(name, query: true))) continue;
    final rawVal = eq < 0 ? '' : pair.substring(eq + 1);
    final val = eq < 0 ? '' : Uri.decodeQueryComponent(rawVal);
    // `?file=video.mp4` is a stream wearing a page URL's clothes, and
    // `?next=/home%3Ftoken%3D…` is a credential nested in a value.
    if (_valueIsStream(rawVal) || _valueHasCredential(rawVal)) continue;
    kept[decodedName] = val;
  }
  final cleanPath = uri.pathSegments.isEmpty ? uri.path : path;
  if (kept.length == uri.queryParameters.length &&
      uri.userInfo.isEmpty &&
      uri.fragment.isEmpty &&
      cleanPath == uri.path &&
      !uri.query.contains(';') &&
      // A prose-stripped credential pair leaves `?&page=2` behind;
      // that spelling must rebuild clean, not pass as the original.
      !uri.query.startsWith('&') &&
      !uri.query.contains('&&') &&
      !uri.query.endsWith('&') &&
      !_valueIsStream(uri.query) &&
      !_valueHasCredential(uri.query)) {
    return original;
  }
  // Built fresh rather than replace(): replace(fragment: '') leaves a
  // trailing '#', and the fragment is exactly where tokens hide. A
  // protocol-relative URL keeps its `//host` (no scheme is invented);
  // a root-relative path keeps its leading slash.
  final rebuilt = Uri(
    scheme: scheme.isEmpty ? null : scheme,
    host: uri.host.isEmpty ? null : uri.host,
    port: uri.hasPort ? uri.port : null,
    pathSegments: segments.isEmpty ? null : segments,
    queryParameters: kept.isEmpty ? null : kept,
  ).toString();
  if (uri.host.isEmpty && uri.path.startsWith('/') && !rebuilt.startsWith('/')) {
    return '/$rebuilt';
  }
  return rebuilt;
}

/// The live gate, read fresh on every cache access so a profile switch,
/// toggle or incognito flip re-gates immediately. Any unreadable
/// piece closes the gate rather than guessing.
DetailOfflineGate currentDetailOfflineGate() {
  try {
    if (!sl.isRegistered<ViewerProfileStore>()) {
      return DetailOfflineGate.closed;
    }
    final profiles = sl<ViewerProfileStore>();
    var nsfw = false;
    var adultMetadata = false;
    try {
      if (sl.isRegistered<PlaybackPrefs>()) {
        nsfw = sl<PlaybackPrefs>().nsfwSources;
        adultMetadata =
            Hive.isBoxOpen(PlaybackPrefs.boxName) &&
            sl<PlaybackPrefs>().adultMetadata;
      }
    } catch (_) {
      nsfw = false;
      adultMetadata = false;
    }
    return DetailOfflineGate(
      identity: '${profiles.ownerKey}:${profiles.dataProfileId}',
      profileLoaded: profiles.isLoadedForCurrentUser,
      incognito: IncognitoMode.on,
      // Adult is the global adult-metadata switch plus a loaded
      // identity, the same shape because-you/smart facts enforce:
      // no profile-kind leg, switch off/unavailable stays closed.
      adultMetadataAllowed:
          adultMetadata && profiles.isLoadedForCurrentUser,
      nsfwAllowed: nsfw,
    );
  } catch (_) {
    return DetailOfflineGate.closed;
  }
}
