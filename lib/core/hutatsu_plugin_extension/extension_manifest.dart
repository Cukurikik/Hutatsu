/// Manifest plugin ekstensi situs Hutatsu — ketat, fail-closed.
///
/// Plugin ekstensi mendeklarasikan SATU situs (baseUrls + host embed
/// yang diizinkan), kemampuan hook-nya, dan artefaknya. Manifest
/// adalah permukaan kepercayaan: field tak dikenal, kunci JSON
/// duplikat, field kredensial, klaim resmi, teks bidi/invisible,
/// URL non-kanonik/privat/blacklist — semua ditolak. Parser tidak
/// pernah crash: pelanggaran apa pun menjadi
/// [HutatsuExtPluginManifestException] terstruktur.
///
/// Modul ini mandiri (fondasi plugin umum belum merge ke branch ini);
/// adapter ke fondasi itu urusan merge nanti, bukan alasan
/// melonggarkan validasi di sini.
library;

import 'dart:convert';

import 'extension_validation.dart';

/// Satu-satunya versi skema manifest yang dipahami.
const int hutatsuExtPluginSchemaVersion = 1;

/// Batas ukuran manifest JSON (byte UTF-8).
const int hutatsuExtPluginManifestMaxBytes = 64 * 1024;

/// Jenis plugin; modul ini hanya menerima [extension].
enum HutatsuExtPluginKind { extension }

/// Kemampuan hook ekstensi. SEMUA sensitif: hook menerima query
/// pencarian / URL konten pengguna dan mengembalikan URL sumber,
/// jadi semuanya wajib persetujuan eksplisit terikat manifest.
enum HutatsuExtPluginCapability {
  catalog,
  search,
  detail,
  episodes,
  sources,
  subtitles,
}

/// Kategori konten situs (terbatas, selaras katalog hutatsu_ext
/// ditambah anime/manga).
enum HutatsuExtPluginCategory { film, drakor, anime, manga }

/// Mekanisme pengambilan sumber (selaras katalog hutatsu_ext
/// ditambah HTML/API generik).
enum HutatsuExtPluginMechanism {
  muviProAjax,
  embed,
  directHls,
  genericHtml,
  jsonApi,
}

/// Mode subtitle yang dinyatakan situs.
enum HutatsuExtPluginSubtitleMode { hardsub, softsubUi, none }

/// Deklarasi situs yang dilayani plugin.
class HutatsuExtPluginSite {
  const HutatsuExtPluginSite({
    required this.siteId,
    required this.baseUrls,
    required this.embedHosts,
    required this.language,
    required this.category,
    required this.mechanism,
    required this.subtitleMode,
  });

  /// Id situs stabil, mis. `contoh-film`.
  final String siteId;

  /// Base URL https kanonik situs (1-4); pertama utama.
  final List<Uri> baseUrls;

  /// Host embed/sumber pihak ketiga yang dideklarasikan (0-8).
  /// Hook tidak boleh mengembalikan URL sumber di luar host situs
  /// dan daftar ini.
  final List<String> embedHosts;

  /// Bahasa konten BCP-47 sederhana, mis. `id`.
  final String language;

  final HutatsuExtPluginCategory category;
  final HutatsuExtPluginMechanism mechanism;
  final HutatsuExtPluginSubtitleMode subtitleMode;

  /// Host semua baseUrl.
  Set<String> get baseHosts => baseUrls.map((u) => u.host).toSet();

  /// True bila [host] adalah host situs persis (bukan subdomain
  /// liar, bukan domain mirip).
  bool isSiteHost(String host) => baseHosts.contains(host.toLowerCase());

  /// True bila [host] host situs atau host embed terdeklarasi.
  bool isAllowedSourceHost(String host) {
    final normalized = host.toLowerCase();
    return baseHosts.contains(normalized) || embedHosts.contains(normalized);
  }
}

/// Manifest plugin ekstensi yang sudah (atau akan) divalidasi.
///
/// Konstruktor publik sengaja tidak memvalidasi: pemanggil tepercaya
/// boleh menyusunnya di kode, tetapi gate/registry SELALU
/// memvalidasi ulang lewat [hutatsuExtPluginManifestProblems]
/// sebelum percaya.
class HutatsuExtPluginManifest {
  const HutatsuExtPluginManifest({
    required this.schemaVersion,
    required this.kind,
    required this.id,
    required this.name,
    required this.author,
    required this.version,
    required this.minAppVersion,
    required this.site,
    required this.capabilities,
    required this.entryUrl,
    required this.artifactUrl,
    required this.sha256,
    required this.nsfw,
  });

  final int schemaVersion;
  final HutatsuExtPluginKind kind;
  final String id;
  final String name;
  final String author;

  /// Semver ketat versi plugin.
  final String version;

  /// Semver ketat versi aplikasi minimum.
  final String minAppVersion;

  final HutatsuExtPluginSite site;

  /// Kemampuan terdeklarasi; tidak kosong, tanpa duplikat.
  final List<HutatsuExtPluginCapability> capabilities;

  /// URL entry https kanonik.
  final Uri entryUrl;

  /// URL artefak https kanonik.
  final Uri artifactUrl;

  /// SHA-256 artefak, 64 hex huruf kecil.
  final String sha256;

  /// Eksplisit; tidak ada default.
  final bool nsfw;

  bool hasCapability(HutatsuExtPluginCapability capability) =>
      capabilities.contains(capability);

  /// Sidik jari kanonik manifest untuk ikatan persetujuan: semua
  /// field kepercayaan ikut (termasuk name/author yang dilihat
  /// pengguna saat menyetujui). Urutan baseUrls TIDAK
  /// dinormalisasi — yang pertama adalah primary, urutan berbeda
  /// berarti kepercayaan berbeda. Capability/embedHost adalah
  /// himpunan, urutannya dinormalisasi.
  String get fingerprint {
    String lp(String value) => '${value.length}:$value';
    // Tiap elemen list di-panjang-prefiks sendiri + jumlah elemen:
    // satu URL berisi koma tidak bisa bertabrakan dengan dua URL
    // terpisah (join(',') lama tabrakan).
    String lpList(List<String> values) =>
        '${values.length}[${values.map(lp).join(',')}]';
    final caps = capabilities.map((c) => c.name).toList()..sort();
    final embeds = List<String>.of(site.embedHosts)..sort();
    final parts = <String>[
      'v$schemaVersion',
      kind.name,
      id,
      name,
      author,
      version,
      minAppVersion,
      site.siteId,
      lpList(site.baseUrls.map((u) => u.toString()).toList()),
      lpList(embeds),
      site.language,
      site.category.name,
      site.mechanism.name,
      site.subtitleMode.name,
      lpList(caps),
      entryUrl.toString(),
      artifactUrl.toString(),
      sha256,
      nsfw ? 'nsfw' : 'sfw',
    ];
    // Panjang-prefiks agar pemisah di dalam nilai tidak bisa
    // menggeser batas field (tabrakan sidik jari).
    return parts.map(lp).join('|');
  }
}

/// Alasan penolakan manifest.
enum HutatsuExtPluginManifestReject {
  malformedJson,
  duplicateKey,
  notAnObject,
  unknownField,
  credentialField,
  missingField,
  wrongType,
  tooLarge,
  unsupportedSchemaVersion,
  unsupportedKind,
  badId,
  badName,
  badAuthor,
  officialClaim,
  badVersion,
  badSite,
  badCapability,
  badUrl,
  privateHost,
  blacklistedHost,
  badSha256,
}

/// Penolakan manifest terstruktur.
class HutatsuExtPluginManifestException implements Exception {
  const HutatsuExtPluginManifestException(this.reason, this.detail);

  final HutatsuExtPluginManifestReject reason;
  final String detail;

  @override
  String toString() =>
      'HutatsuExtPluginManifestException(${reason.name}: $detail)';
}

Never _reject(HutatsuExtPluginManifestReject reason, String detail) =>
    throw HutatsuExtPluginManifestException(reason, detail);

final RegExp _idPattern = RegExp(r'^[a-z0-9][a-z0-9._-]{1,79}$');
final RegExp _languagePattern = RegExp(r'^[a-z]{2,3}(-[A-Z]{2})?$');
final RegExp _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');

/// Normalisasi confusable untuk deteksi klaim resmi: huruf
/// Kiril/Yunani mirip Latin, leet digit, dan fullwidth
/// (Ｈｕｔａｔｓｕ -> Hutatsu) dipetakan ke Latin; karakter
/// invisible (Off\u180bicial -> Official) dibuang. Kapitalisasi
/// dipertahankan agar batas camelCase senyawa (OfficialPlugin)
/// masih terlihat. `Hut\u0430tsu` (а Kiril) -> `Hutatsu`.
String _normalizeConfusables(String text) {
  const map = <int, String>{
    0x0430: 'a', 0x0435: 'e', 0x043e: 'o', 0x0440: 'p',
    0x0441: 'c', 0x0445: 'x', 0x0443: 'y', 0x0456: 'i',
    0x0458: 'j', 0x0455: 's', 0x04bb: 'h', 0x043a: 'k',
    0x043c: 'm', 0x0442: 't', 0x043d: 'h', 0x0432: 'b',
    0x0410: 'A', 0x0412: 'B', 0x0415: 'E', 0x041a: 'K',
    0x041c: 'M', 0x041d: 'H', 0x041e: 'O', 0x0420: 'P',
    0x0421: 'C', 0x0422: 'T', 0x0425: 'X',
    0x03b1: 'a', 0x03b5: 'e', 0x03bf: 'o', 0x03c1: 'p',
    0x03c4: 't', 0x03c5: 'u', 0x03c7: 'x', 0x03bc: 'm',
    0x03b9: 'i', 0x039f: 'O', 0x03a4: 'T', 0x039c: 'M',
    0x30: 'o', 0x31: 'i', 0x33: 'e', 0x34: 'a',
    0x35: 's', 0x37: 't',
  };
  // Invisible/format yang dibuang agar tidak memecah kata klaim:
  // soft hyphen, CGJ, arabic letter mark, hangul filler, ogham
  // space, khmer inherent, mongolian FVS, zero-width/bidi,
  // word joiner + format usang, braille blank, variation
  // selector, BOM, annotation anchor, object replacement.
  bool invisible(int unit) =>
      unit == 0x00ad ||
      unit == 0x034f ||
      unit == 0x061c ||
      unit == 0x115f ||
      unit == 0x1160 ||
      unit == 0x1680 ||
      unit == 0x17b4 ||
      unit == 0x17b5 ||
      (unit >= 0x180b && unit <= 0x180f) ||
      (unit >= 0x200b && unit <= 0x200f) ||
      (unit >= 0x202a && unit <= 0x202e) ||
      (unit >= 0x2060 && unit <= 0x206f) ||
      unit == 0x2800 ||
      unit == 0x3164 ||
      (unit >= 0xfe00 && unit <= 0xfe0f) ||
      unit == 0xfeff ||
      unit == 0xffa0 ||
      (unit >= 0xfff9 && unit <= 0xfffc);
  final buffer = StringBuffer();
  for (final rawUnit in text.codeUnits) {
    if (invisible(rawUnit)) continue;
    var unit = rawUnit;
    // Fullwidth ASCII (！-～) -> ASCII; spasi ideografik -> spasi.
    if (unit >= 0xff01 && unit <= 0xff5e) unit -= 0xfee0;
    if (unit == 0x3000) unit = 0x20;
    buffer.write(map[unit] ?? String.fromCharCode(unit));
  }
  return buffer.toString();
}

/// Token kata sesudah normalisasi: pisah non-huruf dan batas
/// camelCase (`OfficialPlugin` -> [official, plugin],
/// `PluginResmi` -> [plugin, resmi]).
List<String> _claimTokens(String normalized) {
  final tokens = <String>[];
  final buffer = StringBuffer();
  void flush() {
    if (buffer.isNotEmpty) {
      tokens.add(buffer.toString().toLowerCase());
      buffer.clear();
    }
  }

  final units = normalized.codeUnits;
  for (var i = 0; i < units.length; i++) {
    final unit = units[i];
    final isUpper = unit >= 0x41 && unit <= 0x5a;
    final isLower = unit >= 0x61 && unit <= 0x7a;
    if (!isUpper && !isLower) {
      flush();
      continue;
    }
    if (buffer.isNotEmpty && isUpper) {
      final prev = buffer.toString().codeUnits.last;
      final prevLower = prev >= 0x61 && prev <= 0x7a;
      final prevUpper = prev >= 0x41 && prev <= 0x5a;
      final nextIsLower =
          i + 1 < units.length && units[i + 1] >= 0x61 && units[i + 1] <= 0x7a;
      if (prevLower || (prevUpper && nextIsLower)) flush();
    }
    buffer.writeCharCode(unit);
  }
  flush();
  return tokens;
}

bool _claimsOfficial(String text) {
  final normalized = _normalizeConfusables(text);
  // Token kata utuh (termasuk senyawa camelCase): `Official`,
  // `Resmi`, `Hutatsu`, `OfficialPlugin`, `PluginResmi` klaim;
  // `Resmiyati` dan `Unofficial` BUKAN klaim.
  for (final token in _claimTokens(normalized)) {
    if (token == 'official' || token == 'resmi' || token == 'hutatsu') {
      return true;
    }
  }
  // Senyawa tanpa pemisah/kapital pun tidak boleh menyusup
  // (`officialplugin`, `pluginresmi`, `HutatsuFilm`,
  // `h.u.t.a.t.s.u`, fullwidth sesudah normalisasi). Kata jinak
  // yang memuat substring klaim dibuang dulu agar tidak
  // false-positive: unofficial, resmiyati, peresmian/keresmian.
  var squashed =
      normalized.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
  for (final benign in const <String>[
    'unofficial',
    'resmiyati',
    'peresmian',
    'keresmian',
  ]) {
    squashed = squashed.replaceAll(benign, '');
  }
  return squashed.contains('official') ||
      squashed.contains('resmi') ||
      squashed.contains('hutatsu');
}

bool _idClaimsOfficial(String id) => _claimsOfficial(id);

/// Masalah validasi manifest yang disusun di kode (bukan dari JSON).
/// Daftar kosong berarti layak dipercaya gate/registry. Urutan:
/// struktural dulu, lalu URL, lalu blacklist — gate memakai urutan
/// ini untuk alasan penolakannya.
List<HutatsuExtPluginManifestReject> hutatsuExtPluginManifestProblems(
  HutatsuExtPluginManifest manifest,
) {
  final problems = <HutatsuExtPluginManifestReject>[];
  void add(HutatsuExtPluginManifestReject reason) {
    if (!problems.contains(reason)) problems.add(reason);
  }

  if (manifest.schemaVersion != hutatsuExtPluginSchemaVersion) {
    add(HutatsuExtPluginManifestReject.unsupportedSchemaVersion);
  }
  if (!_idPattern.hasMatch(manifest.id)) {
    add(HutatsuExtPluginManifestReject.badId);
  }
  if (_idClaimsOfficial(manifest.id) ||
      _idClaimsOfficial(manifest.site.siteId)) {
    add(HutatsuExtPluginManifestReject.officialClaim);
  }
  // Klaim resmi dicek sebelum kebersihan teks: nama menyamar
  // dengan invisible (Off\u180bicial) dilaporkan officialClaim,
  // bukan sekadar badName.
  if (_claimsOfficial(manifest.name) || _claimsOfficial(manifest.author)) {
    add(HutatsuExtPluginManifestReject.officialClaim);
  }
  if (!hutatsuExtPluginTextClean(manifest.name, maxLength: 120)) {
    add(HutatsuExtPluginManifestReject.badName);
  }
  if (!hutatsuExtPluginTextClean(manifest.author, maxLength: 120)) {
    add(HutatsuExtPluginManifestReject.badAuthor);
  }
  if (!hutatsuExtPluginIsSemver(manifest.version) ||
      !hutatsuExtPluginIsSemver(manifest.minAppVersion)) {
    add(HutatsuExtPluginManifestReject.badVersion);
  }
  final site = manifest.site;
  if (!_idPattern.hasMatch(site.siteId) ||
      site.baseUrls.isEmpty ||
      site.baseUrls.length > 4 ||
      site.embedHosts.length > 8 ||
      !_languagePattern.hasMatch(site.language)) {
    add(HutatsuExtPluginManifestReject.badSite);
  }
  final baseUrlStrings = site.baseUrls.map((u) => u.toString()).toList();
  if (baseUrlStrings.toSet().length != baseUrlStrings.length) {
    add(HutatsuExtPluginManifestReject.badSite);
  }
  if (site.embedHosts.toSet().length != site.embedHosts.length) {
    add(HutatsuExtPluginManifestReject.badSite);
  }
  if (manifest.capabilities.isEmpty ||
      manifest.capabilities.toSet().length != manifest.capabilities.length) {
    add(HutatsuExtPluginManifestReject.badCapability);
  }
  if (!_sha256Pattern.hasMatch(manifest.sha256)) {
    add(HutatsuExtPluginManifestReject.badSha256);
  }

  // URL: kanonik + privat, blacklist terakhir agar gate bisa
  // melaporkan urutan yang dijanjikan.
  var sawBlacklist = false;
  void checkUrl(Uri url, {required bool allowQuery}) {
    final problem = hutatsuExtPluginUrlProblem(url, allowQuery: allowQuery);
    if (problem == null) return;
    if (problem == HutatsuExtPluginUrlProblem.blacklistedHost) {
      sawBlacklist = true;
    } else if (problem == HutatsuExtPluginUrlProblem.privateHost) {
      add(HutatsuExtPluginManifestReject.privateHost);
    } else {
      add(HutatsuExtPluginManifestReject.badUrl);
    }
  }

  for (final baseUrl in site.baseUrls) {
    checkUrl(baseUrl, allowQuery: false);
  }
  for (final host in site.embedHosts) {
    if (hutatsuExtPluginHostBlacklisted(host)) {
      sawBlacklist = true;
    } else if (hutatsuExtPluginHostIsPrivate(host)) {
      add(HutatsuExtPluginManifestReject.privateHost);
    } else if (!hutatsuExtPluginHostCanonical(host)) {
      add(HutatsuExtPluginManifestReject.badSite);
    }
  }
  checkUrl(manifest.entryUrl, allowQuery: true);
  checkUrl(manifest.artifactUrl, allowQuery: true);
  if (sawBlacklist) {
    add(HutatsuExtPluginManifestReject.blacklistedHost);
  }
  return problems;
}

const Set<String> _manifestFields = <String>{
  'schemaVersion',
  'kind',
  'id',
  'name',
  'author',
  'version',
  'minAppVersion',
  'site',
  'capabilities',
  'entryUrl',
  'artifactUrl',
  'sha256',
  'nsfw',
};

const Set<String> _siteFields = <String>{
  'siteId',
  'baseUrls',
  'embedHosts',
  'language',
  'category',
  'mechanism',
  'subtitleMode',
};

/// True bila teks JSON mengandung kunci duplikat di objek mana pun.
///
/// Pemindai struktural sederhana: melacak tumpukan objek/array dan
/// set kunci per objek; string di-decode agar `"\u0069d"` dan `"id"`
/// terdeteksi sama. JSON rusak mengembalikan false — penolakannya
/// urusan jsonDecode sesudahnya.
bool hutatsuExtPluginJsonHasDuplicateKeys(String jsonText) {
  final stack = <Set<String>?>[];
  var i = 0;
  final length = jsonText.length;

  String? readString() {
    if (i >= length || jsonText[i] != '"') return null;
    final start = i;
    i++;
    while (i < length) {
      final char = jsonText[i];
      if (char == '\\') {
        i += 2;
        continue;
      }
      if (char == '"') {
        i++;
        try {
          final decoded = jsonDecode(jsonText.substring(start, i));
          return decoded is String ? decoded : null;
        } on FormatException {
          return null;
        }
      }
      i++;
    }
    return null;
  }

  void skipWhitespaceAndColon() {
    while (i < length &&
        (jsonText[i] == ' ' ||
            jsonText[i] == '\t' ||
            jsonText[i] == '\n' ||
            jsonText[i] == '\r' ||
            jsonText[i] == ':')) {
      i++;
    }
  }

  while (i < length) {
    final char = jsonText[i];
    if (char == '{') {
      stack.add(<String>{});
      i++;
    } else if (char == '[') {
      stack.add(null);
      i++;
    } else if (char == '}' || char == ']') {
      if (stack.isNotEmpty) stack.removeLast();
      i++;
    } else if (char == '"') {
      final value = readString();
      if (value == null) return false;
      final saved = i;
      skipWhitespaceAndColon();
      final isKey = saved < length &&
          i > saved &&
          jsonText.substring(saved, i).contains(':');
      if (isKey && stack.isNotEmpty && stack.last != null) {
        if (!stack.last!.add(value)) return true;
      }
    } else {
      i++;
    }
  }
  return false;
}

Map<String, Object?> _asObject(Object? value, String where) {
  if (value is! Map) {
    _reject(HutatsuExtPluginManifestReject.notAnObject,
        '$where: bukan objek JSON');
  }
  final result = <String, Object?>{};
  for (final entry in value.entries) {
    final key = entry.key;
    if (key is! String) {
      _reject(HutatsuExtPluginManifestReject.wrongType,
          '$where: kunci bukan string');
    }
    result[key] = entry.value;
  }
  return result;
}

void _checkFields(
  Map<String, Object?> object,
  Set<String> allowed,
  String where,
) {
  for (final key in object.keys) {
    if (hutatsuExtPluginFieldIsCredential(key)) {
      _reject(HutatsuExtPluginManifestReject.credentialField,
          '$where: field kredensial "$key" dilarang di manifest');
    }
    if (!allowed.contains(key)) {
      _reject(HutatsuExtPluginManifestReject.unknownField,
          '$where: field tak dikenal "$key" (fail-closed)');
    }
  }
  for (final field in allowed) {
    if (!object.containsKey(field)) {
      _reject(HutatsuExtPluginManifestReject.missingField,
          '$where: field wajib "$field" hilang');
    }
  }
}

String _asString(Map<String, Object?> object, String field, String where) {
  final value = object[field];
  if (value is! String) {
    _reject(HutatsuExtPluginManifestReject.wrongType,
        '$where: "$field" harus string');
  }
  return value;
}

T _asEnum<T extends Enum>(
  Map<String, Object?> object,
  String field,
  List<T> values,
  String where,
  HutatsuExtPluginManifestReject reason,
) {
  final raw = _asString(object, field, where);
  for (final value in values) {
    if (value.name == raw) return value;
  }
  _reject(reason, '$where: "$field" nilai tak dikenal "$raw"');
}

Uri _asUrl(
  Map<String, Object?> object,
  String field,
  String where, {
  required bool allowQuery,
}) {
  final raw = _asString(object, field, where);
  final uri = hutatsuExtPluginParseCanonicalUrl(raw, allowQuery: allowQuery);
  if (uri == null) {
    final parsed = Uri.tryParse(raw.trim());
    if (parsed != null && hutatsuExtPluginHostBlacklisted(parsed.host)) {
      _reject(HutatsuExtPluginManifestReject.blacklistedHost,
          '$where: "$field" domain blacklist: ${parsed.host}');
    }
    if (parsed != null && hutatsuExtPluginHostIsPrivate(parsed.host)) {
      _reject(HutatsuExtPluginManifestReject.privateHost,
          '$where: "$field" host privat: ${parsed.host}');
    }
    _reject(HutatsuExtPluginManifestReject.badUrl,
        '$where: "$field" wajib https kanonik: "$raw"');
  }
  return uri;
}

/// Parse + validasi manifest dari objek JSON yang sudah ter-decode
/// (dipakai index). [where] untuk pesan, mis. `entries[2]`.
HutatsuExtPluginManifest hutatsuExtPluginManifestFromJson(
  Object? decoded, {
  String where = 'manifest',
}) {
  final root = _asObject(decoded, where);
  _checkFields(root, _manifestFields, where);

  final schemaVersion = root['schemaVersion'];
  if (schemaVersion is! int) {
    _reject(HutatsuExtPluginManifestReject.wrongType,
        '$where: "schemaVersion" harus int');
  }
  if (schemaVersion != hutatsuExtPluginSchemaVersion) {
    _reject(
        HutatsuExtPluginManifestReject.unsupportedSchemaVersion,
        '$where: schemaVersion $schemaVersion tidak didukung '
        '(hanya $hutatsuExtPluginSchemaVersion)');
  }
  final kindRaw = _asString(root, 'kind', where);
  if (kindRaw != HutatsuExtPluginKind.extension.name) {
    _reject(HutatsuExtPluginManifestReject.unsupportedKind,
        '$where: kind "$kindRaw" bukan extension');
  }

  final siteObject = _asObject(root['site'], '$where.site');
  _checkFields(siteObject, _siteFields, '$where.site');

  final rawBaseUrls = siteObject['baseUrls'];
  if (rawBaseUrls is! List || rawBaseUrls.isEmpty || rawBaseUrls.length > 4) {
    _reject(HutatsuExtPluginManifestReject.badSite,
        '$where.site: "baseUrls" wajib array 1-4 URL');
  }
  final baseUrls = <Uri>[];
  for (final raw in rawBaseUrls) {
    if (raw is! String) {
      _reject(HutatsuExtPluginManifestReject.wrongType,
          '$where.site: baseUrls harus string');
    }
    final uri = hutatsuExtPluginParseCanonicalUrl(raw, allowQuery: false);
    if (uri == null) {
      final parsed = Uri.tryParse(raw.trim());
      if (parsed != null && hutatsuExtPluginHostBlacklisted(parsed.host)) {
        _reject(HutatsuExtPluginManifestReject.blacklistedHost,
            '$where.site: baseUrl domain blacklist: ${parsed.host}');
      }
      if (parsed != null && hutatsuExtPluginHostIsPrivate(parsed.host)) {
        _reject(HutatsuExtPluginManifestReject.privateHost,
            '$where.site: baseUrl host privat: ${parsed.host}');
      }
      _reject(HutatsuExtPluginManifestReject.badUrl,
          '$where.site: baseUrl wajib https kanonik tanpa query: "$raw"');
    }
    baseUrls.add(uri);
  }

  final rawEmbedHosts = siteObject['embedHosts'];
  if (rawEmbedHosts is! List || rawEmbedHosts.length > 8) {
    _reject(HutatsuExtPluginManifestReject.badSite,
        '$where.site: "embedHosts" wajib array 0-8 host');
  }
  final embedHosts = <String>[];
  for (final raw in rawEmbedHosts) {
    if (raw is! String) {
      _reject(HutatsuExtPluginManifestReject.wrongType,
          '$where.site: embedHosts harus string');
    }
    if (hutatsuExtPluginHostBlacklisted(raw)) {
      _reject(HutatsuExtPluginManifestReject.blacklistedHost,
          '$where.site: embedHost blacklist: $raw');
    }
    if (hutatsuExtPluginHostIsPrivate(raw)) {
      _reject(HutatsuExtPluginManifestReject.privateHost,
          '$where.site: embedHost privat: $raw');
    }
    if (!hutatsuExtPluginHostCanonical(raw)) {
      _reject(HutatsuExtPluginManifestReject.badSite,
          '$where.site: embedHost tidak kanonik: "$raw"');
    }
    embedHosts.add(raw);
  }

  final site = HutatsuExtPluginSite(
    siteId: _asString(siteObject, 'siteId', '$where.site'),
    baseUrls: List<Uri>.unmodifiable(baseUrls),
    embedHosts: List<String>.unmodifiable(embedHosts),
    language: _asString(siteObject, 'language', '$where.site'),
    category: _asEnum(siteObject, 'category',
        HutatsuExtPluginCategory.values, '$where.site',
        HutatsuExtPluginManifestReject.badSite),
    mechanism: _asEnum(siteObject, 'mechanism',
        HutatsuExtPluginMechanism.values, '$where.site',
        HutatsuExtPluginManifestReject.badSite),
    subtitleMode: _asEnum(siteObject, 'subtitleMode',
        HutatsuExtPluginSubtitleMode.values, '$where.site',
        HutatsuExtPluginManifestReject.badSite),
  );

  final rawCapabilities = root['capabilities'];
  if (rawCapabilities is! List ||
      rawCapabilities.isEmpty ||
      rawCapabilities.length > HutatsuExtPluginCapability.values.length) {
    _reject(HutatsuExtPluginManifestReject.badCapability,
        '$where: "capabilities" wajib array tidak kosong');
  }
  final capabilities = <HutatsuExtPluginCapability>[];
  for (final raw in rawCapabilities) {
    if (raw is! String) {
      _reject(HutatsuExtPluginManifestReject.wrongType,
          '$where: capabilities harus string');
    }
    HutatsuExtPluginCapability? capability;
    for (final value in HutatsuExtPluginCapability.values) {
      if (value.name == raw) capability = value;
    }
    if (capability == null) {
      _reject(HutatsuExtPluginManifestReject.badCapability,
          '$where: capability tak dikenal "$raw"');
    }
    if (capabilities.contains(capability)) {
      _reject(HutatsuExtPluginManifestReject.badCapability,
          '$where: capability duplikat "$raw"');
    }
    capabilities.add(capability);
  }

  final nsfw = root['nsfw'];
  if (nsfw is! bool) {
    _reject(HutatsuExtPluginManifestReject.wrongType,
        '$where: "nsfw" harus bool eksplisit');
  }

  final manifest = HutatsuExtPluginManifest(
    schemaVersion: schemaVersion,
    kind: HutatsuExtPluginKind.extension,
    id: _asString(root, 'id', where),
    name: _asString(root, 'name', where),
    author: _asString(root, 'author', where),
    version: _asString(root, 'version', where),
    minAppVersion: _asString(root, 'minAppVersion', where),
    site: site,
    capabilities: List<HutatsuExtPluginCapability>.unmodifiable(capabilities),
    entryUrl: _asUrl(root, 'entryUrl', where, allowQuery: true),
    artifactUrl: _asUrl(root, 'artifactUrl', where, allowQuery: true),
    sha256: _asString(root, 'sha256', where),
    nsfw: nsfw,
  );

  final problems = hutatsuExtPluginManifestProblems(manifest);
  if (problems.isNotEmpty) {
    _reject(problems.first, '$where: manifest tidak valid '
        '(${problems.map((p) => p.name).join(', ')})');
  }
  return manifest;
}

/// Parse manifest JSON. Tidak pernah crash: semua pelanggaran
/// menjadi [HutatsuExtPluginManifestException].
HutatsuExtPluginManifest parseHutatsuExtPluginManifest(String jsonText) {
  try {
    if (utf8.encode(jsonText).length > hutatsuExtPluginManifestMaxBytes) {
      _reject(HutatsuExtPluginManifestReject.tooLarge,
          'manifest melebihi $hutatsuExtPluginManifestMaxBytes byte');
    }
    if (hutatsuExtPluginJsonHasDuplicateKeys(jsonText)) {
      _reject(HutatsuExtPluginManifestReject.duplicateKey,
          'kunci JSON duplikat ditolak (fail-closed)');
    }
    Object? decoded;
    try {
      decoded = jsonDecode(jsonText);
    } on FormatException catch (e) {
      _reject(HutatsuExtPluginManifestReject.malformedJson, e.message);
    }
    return hutatsuExtPluginManifestFromJson(decoded);
  } on HutatsuExtPluginManifestException {
    rethrow;
  } catch (e) {
    throw HutatsuExtPluginManifestException(
        HutatsuExtPluginManifestReject.malformedJson, 'tidak terbaca: $e');
  }
}

/// Versi tidak-melempar dari [parseHutatsuExtPluginManifest].
HutatsuExtPluginManifest? tryParseHutatsuExtPluginManifest(String jsonText) {
  try {
    return parseHutatsuExtPluginManifest(jsonText);
  } on HutatsuExtPluginManifestException {
    return null;
  }
}

