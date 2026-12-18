/// Registry per-situs resmi Hutatsu — Ekstensi Terkelola tahap 6.1
/// gelombang 1 (batch awal).
///
/// Fondasi data murni: tanpa UI, tanpa network, tanpa menjalankan
/// ekstensi/konten nyata. Isi berasal dari inspeksi read-only GET ringan
/// 15 Des 2026 (klaster anime/donghua-1/donghua-2/film+drakor) atas
/// 32 situs target owner. Dua situs TIDAK masuk registry dan tidak boleh
/// di-retry: `animeindo.cloud` (403 Cloudflare, blacklist) dan
/// `myanimeku.com` (halaman DEMO palsu). Sisa 30 situs tercatat apa
/// adanya per aspek validasi — [SiteProof.unknown]/[SiteProof.unproven]
/// bila inspeksi belum membuktikan, tidak dikarang.
///
/// Resmi terkelola otomatis: entri registry ini sumbernya resmi dan
/// pengguna tidak mengisi apa pun ([HutatsuSiteEntry.userInputRequired]
/// selalu false). Jalur komunitas bukan scope registry ini dan manifest
/// komunitas ditolak parser. NSFW: filter default menyembunyikan entri
/// nsfw/belum-dinilai; hanya toggle 18+ profil dewasa yang menampilkannya.
library;

import 'dart:convert';

/// Kategori konten situs.
enum HutatsuSiteCategory { anime, donghua, film, drakor }

/// Bukti validasi satu aspek dari inspeksi GET-only lama.
///
/// * [proven]: terbukti langsung di HTML/respons inspeksi.
/// * [partial]: sebagian terbukti (mis. URL embed terlihat tetapi isi
///   embed/direct stream belum terbukti, atau pencarian flaky).
/// * [unproven]: diperiksa dan belum terbukti (sumber hanya sesudah
///   JS/POST, host embed memutus koneksi, dsb.).
/// * [unknown]: tidak tercatat di inspeksi; jangan dianggap ada.
enum SiteProof { proven, partial, unproven, unknown }

/// Penilaian NSFW per situs. Anime/donghua belum dinilai per situs
/// sehingga fail-closed wajib toggle 18+; film/drakor mengikuti katalog
/// klaster C yang menyatakan eksplisit bukan NSFW.
enum SiteNsfwAssessment { unassessed, notNsfw, nsfw }

/// Satu entri registry per-situs resmi.
class HutatsuSiteEntry {
  const HutatsuSiteEntry({
    required this.id,
    required this.name,
    required this.host,
    required this.category,
    required this.getChain,
    required this.metadata,
    required this.cover,
    required this.video,
    required this.subtitle,
    required this.nsfwAssessment,
    required this.note,
  });

  /// Id stabil unik (huruf kecil, digit, tanda hubung).
  final String id;
  final String name;

  /// Host utama persis dari daftar owner (tanpa skema/path).
  final String host;
  final HutatsuSiteCategory category;

  /// Rantai GET daftar/cari -> detail -> episode/server.
  final SiteProof getChain;
  final SiteProof metadata;
  final SiteProof cover;

  /// URL sumber video: proven hanya direct MP4/HLS terlihat;
  /// embed terlihat = partial; belum terlihat = unproven.
  final SiteProof video;

  /// Subtitle: tidak ada file .srt/.vtt terpisah yang terbukti di situs
  /// mana pun; partial = label hardsub/softsub-UI terlihat saja.
  final SiteProof subtitle;
  final SiteNsfwAssessment nsfwAssessment;

  /// Catatan jujur singkat (mirror, anomali, risiko) dari inspeksi.
  final String note;

  /// Resmi terkelola otomatis: pengguna tidak mengisi apa pun.
  bool get userInputRequired => false;

  /// Ditahan dari aktivasi bila sumber video belum terbukti sama sekali.
  bool get held => video == SiteProof.unproven;

  /// Wajib toggle 18+ profil dewasa (nsfw atau belum dinilai).
  bool get needsAdultToggle =>
      nsfwAssessment != SiteNsfwAssessment.notNsfw;

  Uri get baseUrl => Uri.https(host);

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'name': name,
        'host': host,
        'category': category.name,
        'getChain': getChain.name,
        'metadata': metadata.name,
        'cover': cover.name,
        'video': video.name,
        'subtitle': subtitle.name,
        'nsfwAssessment': nsfwAssessment.name,
        'note': note,
      };
}

/// Host blacklist tetap termasuk subdomainnya; tidak di-retry.
const Set<String> hutatsuSiteBlacklistedHosts = <String>{
  'animeindo.cloud',
  'myanimeku.com',
};

bool isHutatsuSiteBlacklistedHost(String host) {
  final normalized = host.toLowerCase().replaceAll(RegExp(r'\.+$'), '');
  return hutatsuSiteBlacklistedHosts.any(
    (blocked) => normalized == blocked || normalized.endsWith('.$blocked'),
  );
}

const SiteProof _p = SiteProof.proven;
const SiteProof _pa = SiteProof.partial;
const SiteProof _u = SiteProof.unproven;
const SiteProof _k = SiteProof.unknown;
const SiteNsfwAssessment _un = SiteNsfwAssessment.unassessed;
const SiteNsfwAssessment _nn = SiteNsfwAssessment.notNsfw;

HutatsuSiteEntry _e(
  String id,
  String name,
  String host,
  HutatsuSiteCategory category,
  SiteProof getChain,
  SiteProof metadata,
  SiteProof cover,
  SiteProof video,
  SiteProof subtitle,
  SiteNsfwAssessment nsfw,
  String note,
) =>
    HutatsuSiteEntry(
      id: id,
      name: name,
      host: host,
      category: category,
      getChain: getChain,
      metadata: metadata,
      cover: cover,
      video: video,
      subtitle: subtitle,
      nsfwAssessment: nsfw,
      note: note,
    );

/// Registry gelombang 1: 30 dari 32 situs target owner (2 blacklist di
/// luar). Urutan mengikuti daftar owner sebisa mungkin per klaster.
final List<HutatsuSiteEntry> hutatsuSiteRegistry =
    List<HutatsuSiteEntry>.unmodifiable(<HutatsuSiteEntry>[
  // Anime (inspeksi klaster anime; 6 terbukti, 2 ditahan).
  _e('samehadaku', 'Samehadaku', 'samehadaku.li', HutatsuSiteCategory.anime,
      _p, _p, _p, _pa, _pa, _un, 'Embed Blogger terlihat; direct belum.'),
  _e('anoboy', 'Anoboy', 'anoboy.be', HutatsuSiteCategory.anime, _pa, _pa,
      _k, _pa, _k, _un, 'Pencarian 525 saat probe; origin flaky.'),
  _e('animesub', 'AnimeSub', 'animesub.web.id', HutatsuSiteCategory.anime,
      _pa, _p, _p, _u, _k, _un, 'Sumber hanya sesudah JS/API; ditahan.'),
  _e('animeplay', 'AnimePlay', 'animeplay.org', HutatsuSiteCategory.anime,
      _p, _p, _p, _u, _k, _un, 'Host embed memutus koneksi; ditahan.'),
  _e('anime-indo', 'Anime-Indo', 'anime-indo.lol',
      HutatsuSiteCategory.anime, _p, _pa, _u, _pa, _k, _un,
      'Embed wajib Referer; tanpa og:image.'),
  _e('otakudesu-monster', 'Otakudesu', 'otakudesu.monster',
      HutatsuSiteCategory.anime, _p, _p, _p, _pa, _k, _un,
      'Embed terlihat; sinopsis boilerplate.'),
  _e('otakudesu-me-uk', 'Otakudesu UK', 'otakudesu.me.uk',
      HutatsuSiteCategory.anime, _p, _pa, _k, _pa, _k, _un,
      'Server base64; lambat saat probe.'),
  _e('nontonanimeid', 'NontonAnimeID', 'www.nontonanimeid.my.id',
      HutatsuSiteCategory.anime, _p, _p, _p, _p, _k, _un,
      'Direct MP4 terlihat, HEAD 200.'),
  // Donghua klaster 1 (7/7 rantai GET terbukti sampai embed).
  _e('anichin-my', 'Anichin', 'anichin.my', HutatsuSiteCategory.donghua, _p,
      _p, _p, _pa, _pa, _un, 'Mirror anichin.co; embed base64.'),
  _e('animexin', 'AnimeXin', 'animexin.dev', HutatsuSiteCategory.donghua,
      _p, _p, _p, _pa, _pa, _un, 'Server terbanyak; token ambil segar.'),
  _e('nontondonghua', 'NontonDonghua', 'nontondonghua.com',
      HutatsuSiteCategory.donghua, _p, _p, _p, _pa, _pa, _un,
      'Sumber tunggal Dailymotion.'),
  _e('anichin-co-uk', 'Anichin UK', 'anichin.co.uk',
      HutatsuSiteCategory.donghua, _p, _p, _p, _pa, _k, _un,
      'Bukan mirror; hop trembed ekstra.'),
  _e('anichin-co', 'Anichin CO', 'anichin.co', HutatsuSiteCategory.donghua,
      _p, _p, _p, _pa, _pa, _un, 'Mirror anichin.my; cadangan domain.'),
  _e('donghuanation', 'DonghuaNation', 'donghuanation.com',
      HutatsuSiteCategory.donghua, _pa, _pa, _p, _pa, _pa, _un,
      'API player-config; cari kata kunci belum terbukti.'),
  _e('donghuazone', 'DonghuaZone', 'www.donghuazone.com',
      HutatsuSiteCategory.donghua, _pa, _pa, _p, _pa, _pa, _un,
      'Blogger berat; detail tanpa daftar episode.'),
  // Donghua klaster 2 (7/7 rantai GET; pencarian animekhor 429 sekali).
  _e('animechina', 'AnimeChina', 'animechina.ws',
      HutatsuSiteCategory.donghua, _p, _p, _p, _p, _k, _un,
      'Direct MP4 HEAD 200 video/mp4.'),
  _e('lmanime', 'LMAnime', 'lmanime.com', HutatsuSiteCategory.donghua, _p,
      _p, _p, _pa, _k, _un, 'Mirror donghuaria; embed Dailymotion.'),
  _e('anichin-help', 'Anichin Help', 'anichin.help',
      HutatsuSiteCategory.donghua, _p, _p, _p, _pa, _pa, _un,
      'App custom; iframe server langsung.'),
  _e('anichin-space', 'Anichin Space', 'v1.anichin.space',
      HutatsuSiteCategory.donghua, _pa, _p, _p, _pa, _k, _un,
      'Pencarian live-search JS belum terbukti.'),
  _e('animekhor', 'AnimeKhor', 'animekhor.org',
      HutatsuSiteCategory.donghua, _pa, _p, _p, _pa, _k, _un,
      'Pencarian 429 sekali; jangan retry paksa.'),
  _e('donghuaria', 'Donghuaria', 'donghuaria.com',
      HutatsuSiteCategory.donghua, _p, _p, _p, _pa, _k, _un,
      'Mirror lmanime; satu implementasi.'),
  _e('misterdonghua', 'MisterDonghua', 'misterdonghua.com',
      HutatsuSiteCategory.donghua, _p, _p, _p, _pa, _k, _un,
      'Meta embedUrl Dailymotion.'),
  // Film + drakor klaster C (rantai GET 8/8; MuviPro-ajax sumber belum).
  _e('lk21', 'LK21 Layarkaca', 'lk21layarkacafilm.net',
      HutatsuSiteCategory.film, _p, _p, _p, _u, _k, _nn,
      'MuviPro POST ajax belum diuji; ditahan.'),
  _e('klikxxi-app', 'KlikXXi App', 'klikxxi.app', HutatsuSiteCategory.film,
      _p, _pa, _pa, _u, _k, _nn, 'MuviPro POST ajax belum diuji; ditahan.'),
  _e('bioskopkeren', 'BioskopKeren', 'bioskopkeren.top',
      HutatsuSiteCategory.film, _p, _p, _p, _pa, _pa, _nn,
      'Embed putarin terlihat; direct belum.'),
  _e('kitanonton', 'KitaNonton', 'kitanonton2.living',
      HutatsuSiteCategory.film, _p, _p, _p, _pa, _pa, _nn,
      'Embed base64; softsub UI tanpa URL file.'),
  _e('idlix', 'Idlix', 'idlix.casa', HutatsuSiteCategory.film, _p, _p, _p,
      _pa, _k, _nn, 'Embed terlihat; isi redirect iklan saat probe.'),
  _e('klikxxi-cc', 'KlikXXi CC', 'klikxxi.cc', HutatsuSiteCategory.film, _p,
      _p, _p, _u, _k, _nn, 'MuviPro POST ajax belum diuji; ditahan.'),
  _e('indoxxidlix', 'IndoXXi Idlix', 'indoxxidlix.tech',
      HutatsuSiteCategory.film, _p, _p, _k, _u, _k, _nn,
      'Mirror lk21; MuviPro POST belum diuji; ditahan.'),
  _e('drakorid', 'Drakor.id', 'drakorid.to', HutatsuSiteCategory.drakor, _p,
      _p, _p, _p, _k, _nn, 'HLS langsung terlihat; token ber-expiry.'),
]);

HutatsuSiteEntry? hutatsuSiteById(String id) {
  for (final entry in hutatsuSiteRegistry) {
    if (entry.id == id) return entry;
  }
  return null;
}

/// Konteks profil untuk gate; dipasok pemanggil dari profil nyata.
class HutatsuSiteGateContext {
  const HutatsuSiteGateContext({
    required this.identityLoaded,
    required this.isKids,
    required this.incognito,
    required this.adultToggleOn,
  });

  final bool identityLoaded;
  final bool isKids;
  final bool incognito;

  /// Toggle 18+ profil dewasa (default mati = filter NSFW aktif).
  final bool adultToggleOn;
}

enum HutatsuSiteGateDecision {
  allowed,
  identityNotLoaded,
  kidsProfile,
  incognitoMode,
  heldUnprovenVideo,
  adultToggleRequired,
}

/// Gate aktivasi fail-closed berurutan: identitas -> Kids -> incognito
/// -> ditahan (video belum terbukti) -> NSFW/belum-dinilai tanpa 18+.
HutatsuSiteGateDecision evaluateHutatsuSiteGate(
  HutatsuSiteEntry entry,
  HutatsuSiteGateContext context,
) {
  if (!context.identityLoaded) {
    return HutatsuSiteGateDecision.identityNotLoaded;
  }
  if (context.isKids) return HutatsuSiteGateDecision.kidsProfile;
  if (context.incognito) return HutatsuSiteGateDecision.incognitoMode;
  if (entry.held) return HutatsuSiteGateDecision.heldUnprovenVideo;
  if (entry.needsAdultToggle && !context.adultToggleOn) {
    return HutatsuSiteGateDecision.adultToggleRequired;
  }
  return HutatsuSiteGateDecision.allowed;
}

/// Entri yang boleh tampil: identitas belum termuat/Kids/incognito =
/// kosong total; nsfw/belum-dinilai hanya dengan toggle 18+.
List<HutatsuSiteEntry> visibleHutatsuSites(
  HutatsuSiteGateContext context, {
  List<HutatsuSiteEntry>? entries,
}) {
  if (!context.identityLoaded || context.isKids || context.incognito) {
    return const <HutatsuSiteEntry>[];
  }
  return List<HutatsuSiteEntry>.unmodifiable(
    (entries ?? hutatsuSiteRegistry).where(
      (entry) => !entry.needsAdultToggle || context.adultToggleOn,
    ),
  );
}

/// Validasi integritas registry bawaan; kosong = sah.
List<String> validateHutatsuSiteRegistry(List<HutatsuSiteEntry> entries) {
  final problems = <String>[];
  final ids = <String>{};
  final hosts = <String>{};
  final idPattern = RegExp(r'^[a-z0-9][a-z0-9-]{1,63}$');
  final hostPattern = RegExp(
    r'^(?=.{4,253}$)([a-z0-9-]+\.)+[a-z]{2,}$',
  );
  for (final entry in entries) {
    if (!idPattern.hasMatch(entry.id)) problems.add('id:${entry.id}');
    if (!ids.add(entry.id)) problems.add('dup-id:${entry.id}');
    final host = entry.host.toLowerCase();
    if (entry.host != host || !hostPattern.hasMatch(host)) {
      problems.add('host:${entry.id}');
    }
    if (!hosts.add(host)) problems.add('dup-host:$host');
    if (isHutatsuSiteBlacklistedHost(host)) {
      problems.add('blacklist:$host');
    }
    if (entry.name.trim().isEmpty || entry.note.trim().isEmpty) {
      problems.add('empty:${entry.id}');
    }
  }
  return problems;
}

/// Manifest registry resmi (JSON) untuk index/publish kelak.
Map<String, Object?> hutatsuSiteManifestJson() => <String, Object?>{
      'schemaVersion': 1,
      'source': 'official',
      'wave': 1,
      'entries': hutatsuSiteRegistry.map((e) => e.toJson()).toList(),
    };

enum HutatsuSiteManifestReject {
  tooLarge,
  malformed,
  unknownField,
  wrongSchema,
  notOfficial,
  tooManyEntries,
  duplicate,
  blacklist,
  badEntry,
}

class HutatsuSiteManifestResult {
  const HutatsuSiteManifestResult.ok(this.entries) : reject = null;
  const HutatsuSiteManifestResult.rejected(this.reject)
      : entries = const <HutatsuSiteEntry>[];

  final List<HutatsuSiteEntry> entries;
  final HutatsuSiteManifestReject? reject;
  bool get ok => reject == null;
}

const int hutatsuSiteManifestMaxBytes = 256 * 1024;
const int hutatsuSiteManifestMaxEntries = 128;

const Set<String> _manifestFields = <String>{
  'schemaVersion',
  'source',
  'wave',
  'entries',
};
const Set<String> _entryFields = <String>{
  'id',
  'name',
  'host',
  'category',
  'getChain',
  'metadata',
  'cover',
  'video',
  'subtitle',
  'nsfwAssessment',
  'note',
};

T? _enumByName<T extends Enum>(List<T> values, Object? raw) {
  if (raw is! String) return null;
  for (final value in values) {
    if (value.name == raw) return value;
  }
  return null;
}


/// True bila ada kunci JSON duplikat di objek mana pun (jsonDecode
/// diam-diam mengambil yang terakhir; manifest kepercayaan menolaknya).
bool _hasDuplicateJsonKeys(String raw) {
  final stack = <Set<String>?>[];
  var i = 0;
  while (i < raw.length) {
    final ch = raw[i];
    if (ch == '"') {
      final buf = StringBuffer();
      i++;
      while (i < raw.length && raw[i] != '"') {
        if (raw[i] == '\\' && i + 1 < raw.length) {
          buf.write(raw[i + 1]);
          i += 2;
        } else {
          buf.write(raw[i]);
          i++;
        }
      }
      i++;
      var j = i;
      while (j < raw.length && ' \t\n\r'.contains(raw[j])) {
        j++;
      }
      if (j < raw.length && raw[j] == ':' && stack.isNotEmpty) {
        final keys = stack.last;
        if (keys != null && !keys.add(buf.toString())) return true;
      }
      continue;
    }
    if (ch == '{') stack.add(<String>{});
    if (ch == '[') stack.add(null);
    if (ch == '}' || ch == ']') {
      if (stack.isEmpty) return false;
      stack.removeLast();
    }
    i++;
  }
  return false;
}

/// Parser manifest fail-closed: schema tertutup, hanya sumber resmi
/// (komunitas bukan scope otomatis), cap ukuran/jumlah, duplikat dan
/// blacklist ditolak. Fixture sendiri saja di test; tanpa network.
HutatsuSiteManifestResult parseHutatsuSiteManifest(String raw) {
  if (utf8.encode(raw).length > hutatsuSiteManifestMaxBytes) {
    return const HutatsuSiteManifestResult.rejected(
      HutatsuSiteManifestReject.tooLarge,
    );
  }
  if (_hasDuplicateJsonKeys(raw)) {
    return const HutatsuSiteManifestResult.rejected(
      HutatsuSiteManifestReject.malformed,
    );
  }
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return const HutatsuSiteManifestResult.rejected(
      HutatsuSiteManifestReject.malformed,
    );
  }
  if (decoded is! Map<String, dynamic>) {
    return const HutatsuSiteManifestResult.rejected(
      HutatsuSiteManifestReject.malformed,
    );
  }
  if (decoded.keys.any((k) => !_manifestFields.contains(k))) {
    return const HutatsuSiteManifestResult.rejected(
      HutatsuSiteManifestReject.unknownField,
    );
  }
  if (decoded['schemaVersion'] != 1 || decoded['wave'] != 1) {
    return const HutatsuSiteManifestResult.rejected(
      HutatsuSiteManifestReject.wrongSchema,
    );
  }
  if (decoded['source'] != 'official') {
    return const HutatsuSiteManifestResult.rejected(
      HutatsuSiteManifestReject.notOfficial,
    );
  }
  final rawEntries = decoded['entries'];
  if (rawEntries is! List) {
    return const HutatsuSiteManifestResult.rejected(
      HutatsuSiteManifestReject.malformed,
    );
  }
  if (rawEntries.isEmpty) {
    return const HutatsuSiteManifestResult.rejected(
      HutatsuSiteManifestReject.badEntry,
    );
  }
  if (rawEntries.length > hutatsuSiteManifestMaxEntries) {
    return const HutatsuSiteManifestResult.rejected(
      HutatsuSiteManifestReject.tooManyEntries,
    );
  }
  final entries = <HutatsuSiteEntry>[];
  for (final rawEntry in rawEntries) {
    if (rawEntry is! Map<String, dynamic>) {
      return const HutatsuSiteManifestResult.rejected(
        HutatsuSiteManifestReject.badEntry,
      );
    }
    if (rawEntry.keys.any((k) => !_entryFields.contains(k)) ||
        rawEntry.length != _entryFields.length) {
      return const HutatsuSiteManifestResult.rejected(
        HutatsuSiteManifestReject.unknownField,
      );
    }
    final id = rawEntry['id'];
    final name = rawEntry['name'];
    final host = rawEntry['host'];
    final note = rawEntry['note'];
    final category =
        _enumByName(HutatsuSiteCategory.values, rawEntry['category']);
    final getChain = _enumByName(SiteProof.values, rawEntry['getChain']);
    final metadata = _enumByName(SiteProof.values, rawEntry['metadata']);
    final cover = _enumByName(SiteProof.values, rawEntry['cover']);
    final video = _enumByName(SiteProof.values, rawEntry['video']);
    final subtitle = _enumByName(SiteProof.values, rawEntry['subtitle']);
    final nsfw =
        _enumByName(SiteNsfwAssessment.values, rawEntry['nsfwAssessment']);
    if (id is! String ||
        name is! String ||
        host is! String ||
        note is! String ||
        name.length > 80 ||
        note.length > 200 ||
        category == null ||
        getChain == null ||
        metadata == null ||
        cover == null ||
        video == null ||
        subtitle == null ||
        nsfw == null) {
      return const HutatsuSiteManifestResult.rejected(
        HutatsuSiteManifestReject.badEntry,
      );
    }
    if (isHutatsuSiteBlacklistedHost(host)) {
      return const HutatsuSiteManifestResult.rejected(
        HutatsuSiteManifestReject.blacklist,
      );
    }
    entries.add(
      HutatsuSiteEntry(
        id: id,
        name: name,
        host: host,
        category: category,
        getChain: getChain,
        metadata: metadata,
        cover: cover,
        video: video,
        subtitle: subtitle,
        nsfwAssessment: nsfw,
        note: note,
      ),
    );
  }
  final problems = validateHutatsuSiteRegistry(entries);
  if (problems.any((p) => p.startsWith('dup-'))) {
    return const HutatsuSiteManifestResult.rejected(
      HutatsuSiteManifestReject.duplicate,
    );
  }
  if (problems.isNotEmpty) {
    return const HutatsuSiteManifestResult.rejected(
      HutatsuSiteManifestReject.badEntry,
    );
  }
  return HutatsuSiteManifestResult.ok(
    List<HutatsuSiteEntry>.unmodifiable(entries),
  );
}
