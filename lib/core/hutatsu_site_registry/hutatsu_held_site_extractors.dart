/// Seam extractor fixture-only untuk 6 situs DITAHAN gelombang 1:
/// animesub + animeplay (anime) dan lk21 + klikxxi-app + klikxxi-cc +
/// indoxxidlix (film MuviPro POST ajax).
///
/// Batas jujur ronde ini: planner hanya menyusun rencana request inert
/// dan parser hanya membaca fixture buatan sendiri di test. Nol probe
/// situs nyata, nol unduh/eksekusi ekstensi/konten/JS, nol klaim bisa
/// diputar. Keenam situs TETAP ditahan ([SiteProof.unproven] untuk
/// video di registry) sampai ada bukti dari situs asli pada ronde
/// probe tersendiri yang diizinkan owner; rencana di sini tidak pernah
/// mengaktifkan situs ([HeldSitePlan.executionAllowed] dan
/// [HeldSitePlan.playable] selalu false, gate registry tetap
/// [HutatsuSiteGateDecision.heldUnprovenVideo]).
///
/// Dasar bentuk request adalah inspeksi GET-only 15 Des 2026, bukan
/// tebakan bebas:
/// * MuviPro: halaman film/episode memuat kontainer player ajax dan
///   tab Server 1..N; file tema menunjukkan sumber dimuat via POST
///   `wp-admin/admin-ajax.php` body
///   `action=muvipro_player_content&tab=pN&post_id=<id>` tanpa
///   nonce/token/cookie khusus yang terlihat. GET ke endpoint itu
///   menjawab 200/0 byte, jadi isi respons POST belum terbukti.
/// * AnimeSub: Next.js, detail `/anime/<slug>-sub-indo`, episode
///   in-page via JS state, tidak ada iframe/mp4/m3u8 di HTML; hanya
///   hint dns-prefetch `video.animesub.web.id` dan
///   `firestore.googleapis.com`. Discovery API/JS belum terbukti.
/// * AnimePlay: iframe embed `byseqekaho.com/e/<id>` terlihat di
///   halaman episode, tetapi host embed memutus koneksi probe
///   (HEAD maupun GET+Referer), jadi keterputaran belum terbukti.
///
/// Gate fail-closed sebelum rencana dibuat: identitas belum termuat,
/// profil Kids, dan mode incognito menolak total; situs nsfw/belum
/// dinilai (animesub, animeplay) wajib toggle 18+ profil dewasa.
/// Host blacklist (`animeindo.cloud`, `myanimeku.com`, termasuk
/// subdomain) tidak pernah direncanakan maupun diterima parser.
library;

import 'dart:convert';

import 'hutatsu_site_registry.dart';

/// Mekanisme extractor situs ditahan.
enum HeldSiteMechanism { muviProAjax, animeSubDiscovery, animePlayEmbed }

/// Alasan planner/parser menolak; tidak ada rencana/kandidat keluar.
enum HeldSiteReject {
  identityNotLoaded,
  kidsProfile,
  incognitoMode,
  adultToggleRequired,
  unknownSite,
  notHeldSite,
  wrongMechanism,
  badInput,
  blacklistHost,
  tooLarge,
  malformedFixture,
  unsafeFixture,
  noCandidate,
}

/// Situs ditahan beserta mekanisme dan batas tab server teramati
/// inspeksi (MuviPro saja; 0 = tidak berlaku).
class HeldSiteSpec {
  const HeldSiteSpec(this.siteId, this.mechanism, this.maxServerTab);

  final String siteId;
  final HeldSiteMechanism mechanism;

  /// Tab server terbanyak yang terlihat saat inspeksi: lk21 4,
  /// klikxxi-app 5, klikxxi-cc 3, indoxxidlix 3.
  final int maxServerTab;
}

const List<HeldSiteSpec> hutatsuHeldSiteSpecs = <HeldSiteSpec>[
  HeldSiteSpec('animesub', HeldSiteMechanism.animeSubDiscovery, 0),
  HeldSiteSpec('animeplay', HeldSiteMechanism.animePlayEmbed, 0),
  HeldSiteSpec('lk21', HeldSiteMechanism.muviProAjax, 4),
  HeldSiteSpec('klikxxi-app', HeldSiteMechanism.muviProAjax, 5),
  HeldSiteSpec('klikxxi-cc', HeldSiteMechanism.muviProAjax, 3),
  HeldSiteSpec('indoxxidlix', HeldSiteMechanism.muviProAjax, 3),
];

HeldSiteSpec? hutatsuHeldSiteSpec(String siteId) {
  for (final spec in hutatsuHeldSiteSpecs) {
    if (spec.siteId == siteId) return spec;
  }
  return null;
}

/// Rencana request inert. Bukan izin eksekusi: pemanggil runtime masa
/// depan tetap wajib bukti situs asli + gate aktivasi registry.
class HeldSitePlan {
  HeldSitePlan({
    required this.siteId,
    required this.mechanism,
    required this.method,
    required this.url,
    required Map<String, String> headers,
    required this.body,
    required List<String> steps,
    required this.maxResponseBytes,
    required this.timeoutSeconds,
  })  : headers = Map<String, String>.unmodifiable(headers),
        steps = List<String>.unmodifiable(steps);

  final String siteId;
  final HeldSiteMechanism mechanism;

  /// `POST` untuk MuviPro ajax, `GET` untuk discovery/embed.
  final String method;

  /// URL persis dari host registry/allowlist; input bebas ditolak.
  final Uri url;

  /// Header minimal tanpa cookie/auth/kredensial apa pun.
  final Map<String, String> headers;

  /// Body form MuviPro; null untuk rencana GET.
  final String? body;

  /// Langkah discovery inert (animesub); kosong untuk mekanisme lain.
  final List<String> steps;
  final int maxResponseBytes;
  final int timeoutSeconds;

  /// Selalu true: ronde ini hanya fixture, bukan probe nyata.
  bool get fixtureOnly => true;

  /// Selalu false sampai bukti situs asli mengubah registry.
  bool get executionAllowed => false;

  /// Selalu false: tidak ada klaim bisa diputar dari rencana ini.
  bool get playable => false;

  /// Situs tetap ditahan; gate aktivasi registry tidak berubah.
  bool get held => true;
  SiteProof get videoProof => SiteProof.unproven;
  HutatsuSiteGateDecision get gateDecision =>
      HutatsuSiteGateDecision.heldUnprovenVideo;

  /// Satu percobaan saja; host yang memutus koneksi tidak di-retry.
  int get maxAttempts => 1;
}

class HeldSitePlanResult {
  const HeldSitePlanResult.ok(this.plan) : reject = null;
  const HeldSitePlanResult.rejected(this.reject) : plan = null;

  final HeldSitePlan? plan;
  final HeldSiteReject? reject;
  bool get ok => reject == null;
}

/// Kandidat hasil parser fixture. Tetap bukan sumber terbukti.
class HeldSiteCandidate {
  const HeldSiteCandidate({
    required this.siteId,
    required this.kind,
    required this.url,
  });

  final String siteId;

  /// `embed` (iframe MuviPro/animeplay), `stream` (mp4/m3u8 di fixture
  /// embed), `apiCandidate`/`scriptChunk`/`videoHostHint` (animesub).
  final String kind;
  final Uri url;

  bool get fixtureOnly => true;
  bool get playable => false;
  bool get held => true;
  SiteProof get videoProof => SiteProof.unproven;
}

class HeldSiteParseResult {
  const HeldSiteParseResult.ok(this.candidates) : reject = null;
  const HeldSiteParseResult.rejected(this.reject)
      : candidates = const <HeldSiteCandidate>[];

  final List<HeldSiteCandidate> candidates;
  final HeldSiteReject? reject;
  bool get ok => reject == null;
}

const int heldSiteFixtureMaxBytes = 256 * 1024;
const int heldSiteMaxCandidates = 16;

final RegExp _slugPattern = RegExp(r'^[a-z0-9][a-z0-9-]{0,127}$');
final RegExp _embedIdPattern = RegExp(r'^[A-Za-z0-9_-]{4,64}$');

/// Gate sebelum rencana: identitas -> Kids -> incognito -> NSFW.
/// Status ditahan BUKAN penolak rencana inert (rencana justru untuk
/// situs ditahan), tetapi rencana tidak mengaktifkan apa pun.
/// Gate global paling dulu, sebelum situs apa pun diperiksa, agar
/// Kids/incognito/identitas tidak membedakan situs ada/tidak.
HeldSiteReject? _globalGateReject(HutatsuSiteGateContext context) {
  if (!context.identityLoaded) return HeldSiteReject.identityNotLoaded;
  if (context.isKids) return HeldSiteReject.kidsProfile;
  if (context.incognito) return HeldSiteReject.incognitoMode;
  return null;
}

HeldSiteReject? _preGateReject(
  HutatsuSiteEntry entry,
  HutatsuSiteGateContext context,
) {
  final global = _globalGateReject(context);
  if (global != null) return global;
  if (entry.needsAdultToggle && !context.adultToggleOn) {
    return HeldSiteReject.adultToggleRequired;
  }
  return null;
}

/// Validasi situs adalah tepat satu dari 6 ditahan dan registry masih
/// menyatakan video belum terbukti. Bila registry kelak berubah
/// (bukti asli), seam fixture ini menolak agar jalur aktivasi normal
/// yang dipakai, bukan rencana inert lama.
(HeldSiteSpec, HutatsuSiteEntry)? _heldEntry(
  String siteId,
  HeldSiteMechanism mechanism,
  void Function(HeldSiteReject) onReject,
) {
  final spec = hutatsuHeldSiteSpec(siteId);
  final entry = hutatsuSiteById(siteId);
  if (spec == null || entry == null) {
    onReject(
      entry == null && spec == null
          ? HeldSiteReject.unknownSite
          : HeldSiteReject.notHeldSite,
    );
    return null;
  }
  if (isHutatsuSiteBlacklistedHost(entry.host)) {
    onReject(HeldSiteReject.blacklistHost);
    return null;
  }
  if (!entry.held || entry.video != SiteProof.unproven) {
    onReject(HeldSiteReject.notHeldSite);
    return null;
  }
  if (spec.mechanism != mechanism) {
    onReject(HeldSiteReject.wrongMechanism);
    return null;
  }
  return (spec, entry);
}

/// Planner MuviPro POST ajax untuk 4 situs film ditahan.
///
/// [postId] adalah `data-id` kontainer player dari halaman detail/
/// episode; [serverTab] 1..tab terbanyak teramati per situs. Body
/// persis bentuk tema yang terbaca saat inspeksi; tanpa nonce,
/// cookie, atau header kredensial. Rencana inert fixture-only.
HeldSitePlanResult planMuviProAjax({
  required String siteId,
  required int postId,
  required int serverTab,
  required HutatsuSiteGateContext context,
}) {
  final global = _globalGateReject(context);
  if (global != null) {
    return HeldSitePlanResult.rejected(global);
  }
  HeldSiteReject? reject;
  final held = _heldEntry(
    siteId,
    HeldSiteMechanism.muviProAjax,
    (r) => reject = r,
  );
  if (held == null) return HeldSitePlanResult.rejected(reject);
  final (spec, entry) = held;
  final gate = _preGateReject(entry, context);
  if (gate != null) return HeldSitePlanResult.rejected(gate);
  if (postId < 1 || postId > 999999999) {
    return const HeldSitePlanResult.rejected(HeldSiteReject.badInput);
  }
  if (serverTab < 1 || serverTab > spec.maxServerTab) {
    return const HeldSitePlanResult.rejected(HeldSiteReject.badInput);
  }
  return HeldSitePlanResult.ok(
    HeldSitePlan(
      siteId: siteId,
      mechanism: HeldSiteMechanism.muviProAjax,
      method: 'POST',
      url: Uri.https(entry.host, '/wp-admin/admin-ajax.php'),
      headers: const <String, String>{
        'Content-Type': 'application/x-www-form-urlencoded',
        'Accept': 'text/html',
      },
      body: 'action=muvipro_player_content&tab=p$serverTab&post_id=$postId',
      steps: const <String>[],
      maxResponseBytes: heldSiteFixtureMaxBytes,
      timeoutSeconds: 15,
    ),
  );
}

/// Planner discovery JS/API animesub (Next.js).
///
/// Tidak mengarang endpoint API: rencana hanya menunjuk halaman
/// detail same-host sebagai titik mulai discovery fixture dan
/// mencatat langkah pemeriksaan inert (chunk script same-host,
/// payload data Next.js, kandidat path API same-host dari fixture).
/// Hint `firestore.googleapis.com` sengaja BUKAN target rencana
/// (butuh kredensial proyek pihak ketiga, di luar scope) dan hint
/// host video hanya dicatat sebagai observasi, bukan sumber.
HeldSitePlanResult planAnimeSubDiscovery({
  required String slug,
  required int episode,
  required HutatsuSiteGateContext context,
}) {
  final global = _globalGateReject(context);
  if (global != null) {
    return HeldSitePlanResult.rejected(global);
  }
  HeldSiteReject? reject;
  final held = _heldEntry(
    'animesub',
    HeldSiteMechanism.animeSubDiscovery,
    (r) => reject = r,
  );
  if (held == null) return HeldSitePlanResult.rejected(reject);
  final (_, entry) = held;
  final gate = _preGateReject(entry, context);
  if (gate != null) return HeldSitePlanResult.rejected(gate);
  if (!_slugPattern.hasMatch(slug) || slug.endsWith('-')) {
    return const HeldSitePlanResult.rejected(HeldSiteReject.badInput);
  }
  if (episode < 1 || episode > 9999) {
    return const HeldSitePlanResult.rejected(HeldSiteReject.badInput);
  }
  return HeldSitePlanResult.ok(
    HeldSitePlan(
      siteId: 'animesub',
      mechanism: HeldSiteMechanism.animeSubDiscovery,
      method: 'GET',
      url: Uri.https(entry.host, '/anime/$slug-sub-indo'),
      headers: const <String, String>{'Accept': 'text/html'},
      body: null,
      steps: List<String>.unmodifiable(<String>[
        'fixture: baca HTML detail same-host, jangan jalankan JS',
        'fixture: inventaris chunk script same-host /_next/static/',
        'fixture: periksa payload data Next.js untuk kandidat API '
            'same-host; endpoint belum terbukti',
        'episode $episode dipilih via JS state in-page; URL episode '
            'tidak dikarang',
        'hint video.animesub.web.id hanya observasi; '
            'firestore.googleapis.com bukan target (kredensial pihak '
            'ketiga di luar scope)',
      ]),
      maxResponseBytes: heldSiteFixtureMaxBytes,
      timeoutSeconds: 15,
    ),
  );
}

/// Host embed animeplay yang terlihat saat inspeksi dan memutus
/// koneksi probe. Allowlist persis satu host ini.
const String animePlayEmbedHost = 'byseqekaho.com';

/// Planner host embed animeplay.
///
/// [embedId] dari path iframe `/e/<id>` halaman episode; referer
/// dibangun dari slug/season/episode terstruktur, bukan URL bebas.
/// Satu percobaan, tanpa retry: host yang memutus koneksi membuat
/// situs tetap ditahan, bukan diulang paksa.
HeldSitePlanResult planAnimePlayEmbed({
  required String embedId,
  required String episodeSlug,
  required int season,
  required int episode,
  required HutatsuSiteGateContext context,
}) {
  final global = _globalGateReject(context);
  if (global != null) {
    return HeldSitePlanResult.rejected(global);
  }
  HeldSiteReject? reject;
  final held = _heldEntry(
    'animeplay',
    HeldSiteMechanism.animePlayEmbed,
    (r) => reject = r,
  );
  if (held == null) return HeldSitePlanResult.rejected(reject);
  final (_, entry) = held;
  final gate = _preGateReject(entry, context);
  if (gate != null) return HeldSitePlanResult.rejected(gate);
  if (!_embedIdPattern.hasMatch(embedId) ||
      !_slugPattern.hasMatch(episodeSlug) ||
      episodeSlug.endsWith('-') ||
      season < 1 ||
      season > 99 ||
      episode < 1 ||
      episode > 9999) {
    return const HeldSitePlanResult.rejected(HeldSiteReject.badInput);
  }
  final referer = Uri.https(
    entry.host,
    '/eps/$episodeSlug-season-$season-episode-$episode/',
  );
  return HeldSitePlanResult.ok(
    HeldSitePlan(
      siteId: 'animeplay',
      mechanism: HeldSiteMechanism.animePlayEmbed,
      method: 'GET',
      url: Uri.https(animePlayEmbedHost, '/e/$embedId'),
      headers: <String, String>{
        'Accept': 'text/html',
        'Referer': referer.toString(),
      },
      body: null,
      steps: const <String>[],
      maxResponseBytes: heldSiteFixtureMaxBytes,
      timeoutSeconds: 10,
    ),
  );
}

/// URL kandidat fixture yang aman dicatat: https, host bernama
/// (bukan IP/localhost), tanpa userinfo, port hanya 443/bawaan,
/// bukan blacklist. Skema javascript/data/file/blob ditolak.
Uri? _safeCandidateUrl(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null || uri.scheme != 'https') return null;
  if (uri.userInfo.isNotEmpty) return null;
  if (uri.hasPort && uri.port != 443) return null;
  final host = uri.host.toLowerCase();
  if (host.isEmpty || host == 'localhost' || host.endsWith('.local')) {
    return null;
  }
  if (RegExp(r'^\d{1,3}(\.\d{1,3}){3}$').hasMatch(host)) return null;
  if (host.contains(':')) return null;
  if (!RegExp(r'^([a-z0-9-]+\.)+[a-z]{2,}$').hasMatch(host)) return null;
  if (isHutatsuSiteBlacklistedHost(host)) return null;
  return uri;
}

/// Komentar HTML dibuang sebelum pemindaian agar kandidat di dalam
/// komentar tidak disalahbaca sebagai markup/kode nyata fixture.
String _stripHtmlComments(String raw) => raw.replaceAll(
      RegExp(r'<!--.*?-->', dotAll: true),
      '',
    ).replaceAll(RegExp(r'<!--.*$', dotAll: true), '');

bool _fixtureTooLarge(String raw) =>
    utf8.encode(raw).length > heldSiteFixtureMaxBytes;

/// Markup berbahaya di fixture respons: script/object/embed/form/
/// base/meta-refresh/srcdoc/handler inline tidak pernah diterima,
/// karena parser ini tidak menjalankan apa pun dan kandidat dari
/// markup seperti itu tidak bisa dipercaya bentuknya.
bool _hasUnsafeMarkup(String raw, {bool allowScript = false}) {
  final lower = raw.toLowerCase();
  for (final marker in <String>[
    if (!allowScript) '<script',
    '<object',
    '<embed',
    '<form',
    '<base',
    'srcdoc=',
    'http-equiv="refresh"',
    "http-equiv='refresh'",
    'javascript:',
  ]) {
    if (lower.contains(marker)) return true;
  }
  return RegExp(r'\son[a-z]+\s*=').hasMatch(lower);
}

/// Parser respons fixture MuviPro ajax, ketat.
///
/// Bentuk yang diterima hanya fragmen HTML berisi tepat satu iframe
/// dengan `src` https aman (bentuk yang diharapkan dari handler
/// player; belum terbukti dari situs asli). Respons kosong (bentuk
/// GET 0 byte yang teramati), JSON, banyak iframe, markup berbahaya,
/// atau src tidak aman ditolak. Kandidat tetap embed belum terbukti.
HeldSiteParseResult parseMuviProAjaxFixture({
  required String siteId,
  required String raw,
  required HutatsuSiteGateContext context,
}) {
  final global = _globalGateReject(context);
  if (global != null) {
    return HeldSiteParseResult.rejected(global);
  }
  HeldSiteReject? reject;
  final held = _heldEntry(
    siteId,
    HeldSiteMechanism.muviProAjax,
    (r) => reject = r,
  );
  if (held == null) return HeldSiteParseResult.rejected(reject);
  final (_, entry) = held;
  final gate = _preGateReject(entry, context);
  if (gate != null) return HeldSiteParseResult.rejected(gate);
  if (_fixtureTooLarge(raw)) {
    return const HeldSiteParseResult.rejected(HeldSiteReject.tooLarge);
  }
  raw = _stripHtmlComments(raw);
  final trimmed = raw.trim();
  if (trimmed.isEmpty || trimmed.startsWith('{') || trimmed.startsWith('[')) {
    return const HeldSiteParseResult.rejected(
      HeldSiteReject.malformedFixture,
    );
  }
  if (_hasUnsafeMarkup(raw)) {
    return const HeldSiteParseResult.rejected(HeldSiteReject.unsafeFixture);
  }
  final iframes = RegExp(
    r'<iframe\b[^>]*>',
    caseSensitive: false,
  ).allMatches(raw).toList();
  if (iframes.isEmpty) {
    return const HeldSiteParseResult.rejected(HeldSiteReject.noCandidate);
  }
  if (iframes.length != 1) {
    return const HeldSiteParseResult.rejected(
      HeldSiteReject.malformedFixture,
    );
  }
  final tag = iframes.single.group(0)!;
  if (RegExp(r'\bsrc\s*=', caseSensitive: false).allMatches(tag).length !=
      1) {
    return const HeldSiteParseResult.rejected(
      HeldSiteReject.malformedFixture,
    );
  }
  final src = RegExp(
    r'''\bsrc\s*=\s*(?:"([^"]+)"|'([^']+)')''',
    caseSensitive: false,
  ).firstMatch(tag);
  final rawSrc = src?.group(1) ?? src?.group(2);
  if (rawSrc == null) {
    return const HeldSiteParseResult.rejected(
      HeldSiteReject.malformedFixture,
    );
  }
  final url = _safeCandidateUrl(rawSrc.replaceAll('&amp;', '&'));
  if (url == null) {
    return const HeldSiteParseResult.rejected(HeldSiteReject.unsafeFixture);
  }
  return HeldSiteParseResult.ok(
    List<HeldSiteCandidate>.unmodifiable(<HeldSiteCandidate>[
      HeldSiteCandidate(siteId: siteId, kind: 'embed', url: url),
    ]),
  );
}

/// Parser fixture discovery animesub: inventaris inert dari HTML
/// detail buatan sendiri.
///
/// Mengumpulkan hanya: chunk script same-host `/_next/static/`,
/// kandidat path API same-host `/api/...` yang tertulis di fixture,
/// dan hint host video bila tertulis. URL pihak ketiga (termasuk
/// firestore) diabaikan sebagai target; tidak ada JS dijalankan dan
/// tidak ada endpoint diklaim terbukti. Tanpa kandidat sama sekali
/// ditolak [HeldSiteReject.noCandidate] agar discovery kosong tidak
/// disalahbaca sebagai keberhasilan.
HeldSiteParseResult parseAnimeSubDiscoveryFixture({
  required String raw,
  required HutatsuSiteGateContext context,
}) {
  final global = _globalGateReject(context);
  if (global != null) {
    return HeldSiteParseResult.rejected(global);
  }
  HeldSiteReject? reject;
  final held = _heldEntry(
    'animesub',
    HeldSiteMechanism.animeSubDiscovery,
    (r) => reject = r,
  );
  if (held == null) return HeldSiteParseResult.rejected(reject);
  final (_, entry) = held;
  final gate = _preGateReject(entry, context);
  if (gate != null) return HeldSiteParseResult.rejected(gate);
  if (_fixtureTooLarge(raw)) {
    return const HeldSiteParseResult.rejected(HeldSiteReject.tooLarge);
  }
  if (raw.trim().isEmpty) {
    return const HeldSiteParseResult.rejected(
      HeldSiteReject.malformedFixture,
    );
  }
  raw = _stripHtmlComments(raw);
  final candidates = <HeldSiteCandidate>[];
  final seen = <String>{};
  void add(String kind, Uri url) {
    if (candidates.length >= heldSiteMaxCandidates) return;
    if (!seen.add('$kind|$url')) return;
    candidates.add(
      HeldSiteCandidate(siteId: 'animesub', kind: kind, url: url),
    );
  }

  // Chunk script: hanya path same-host persis pola Next.js.
  for (final match in RegExp(
    r'''<script\b[^>]*\bsrc\s*=\s*(?:"([^"]+)"|'([^']+)')''',
    caseSensitive: false,
  ).allMatches(raw)) {
    final src = match.group(1) ?? match.group(2) ?? '';
    final uri = Uri.tryParse(src);
    if (uri == null) continue;
    final path = uri.hasScheme ? uri.path : src;
    if (uri.hasScheme &&
        (uri.scheme != 'https' || uri.host.toLowerCase() != entry.host)) {
      continue;
    }
    if (!path.startsWith('/_next/static/') ||
        path.contains('..') ||
        !path.endsWith('.js')) {
      continue;
    }
    add('scriptChunk', Uri.https(entry.host, path));
  }
  // Kandidat API same-host yang tertulis di fixture (belum terbukti).
  for (final match in RegExp(r'''["'](/api/[A-Za-z0-9/_.\-]{1,128})["']''')
      .allMatches(raw)) {
    final path = match.group(1)!;
    if (path.contains('..')) continue;
    add('apiCandidate', Uri.https(entry.host, path));
  }
  // Hint host video: observasi saja, bukan kandidat sumber.
  if (raw.contains('video.animesub.web.id')) {
    add('videoHostHint', Uri.https('video.animesub.web.id'));
  }
  if (candidates.isEmpty) {
    return const HeldSiteParseResult.rejected(HeldSiteReject.noCandidate);
  }
  return HeldSiteParseResult.ok(
    List<HeldSiteCandidate>.unmodifiable(candidates),
  );
}

/// Parser fixture halaman embed animeplay: cari kandidat stream
/// https `.m3u8`/`.mp4` yang tertulis di fixture buatan sendiri.
///
/// Fixture dengan markup berbahaya ditolak; kandidat dibatasi,
/// didedupe, dan tetap belum terbukti (host asli memutus koneksi
/// probe). Tanpa kandidat ditolak, bukan diklaim berhasil.
HeldSiteParseResult parseAnimePlayEmbedFixture({
  required String raw,
  required HutatsuSiteGateContext context,
}) {
  final global = _globalGateReject(context);
  if (global != null) {
    return HeldSiteParseResult.rejected(global);
  }
  HeldSiteReject? reject;
  final held = _heldEntry(
    'animeplay',
    HeldSiteMechanism.animePlayEmbed,
    (r) => reject = r,
  );
  if (held == null) return HeldSiteParseResult.rejected(reject);
  final (_, entry) = held;
  final gate = _preGateReject(entry, context);
  if (gate != null) return HeldSiteParseResult.rejected(gate);
  if (_fixtureTooLarge(raw)) {
    return const HeldSiteParseResult.rejected(HeldSiteReject.tooLarge);
  }
  if (raw.trim().isEmpty) {
    return const HeldSiteParseResult.rejected(
      HeldSiteReject.malformedFixture,
    );
  }
  // Halaman embed nyata lazim memuat <script> player; fixture hanya
  // dibaca sebagai teks (tidak dijalankan), markup aktif lain tetap
  // ditolak.
  if (_hasUnsafeMarkup(raw, allowScript: true)) {
    return const HeldSiteParseResult.rejected(HeldSiteReject.unsafeFixture);
  }
  raw = _stripHtmlComments(raw);
  final candidates = <HeldSiteCandidate>[];
  final seen = <String>{};
  for (final match in RegExp(
    r'''https://[^\s"'<>\\]+?\.(?:m3u8|mp4)(?=[?#\s"'<>\\]|$)(?:\?[^\s"'<>\\]*)?''',
    caseSensitive: false,
  ).allMatches(raw)) {
    if (candidates.length >= heldSiteMaxCandidates) break;
    final url = _safeCandidateUrl(match.group(0)!.replaceAll('&amp;', '&'));
    if (url == null) continue;
    if (!seen.add(url.toString())) continue;
    candidates.add(
      HeldSiteCandidate(siteId: 'animeplay', kind: 'stream', url: url),
    );
  }
  if (candidates.isEmpty) {
    return const HeldSiteParseResult.rejected(HeldSiteReject.noCandidate);
  }
  return HeldSiteParseResult.ok(
    List<HeldSiteCandidate>.unmodifiable(candidates),
  );
}
