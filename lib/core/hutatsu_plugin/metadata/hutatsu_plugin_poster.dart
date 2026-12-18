/// Profil poster/artwork deklaratif plugin metadata Hutatsu.
///
/// Profil adalah DATA di dalam entry terverifikasi hash:
/// sumber artwork yang plugin deklarasikan (jenis artwork,
/// jenis media, host gambar yang diizinkan), format raster,
/// bahasa pilihan, dan batas decode/cache yang hanya boleh
/// memperketat batas host. Ini BUKAN pengambil gambar dan
/// BUKAN kode: plugin tidak menyerahkan URL bebas, template
/// URL, header, kredensial, atau kode; host yang mengambil
/// kandidat artwork dari jalurnya sendiri dan planner
/// poster mencocokkan kandidat itu dengan profil ini.
/// Kandidat dari host yang tidak dinyatakan profil tidak
/// pernah masuk rencana.
///
/// Fail-closed: hanya kind=metadata dengan hook tunggal
/// metadataProvide, field tertutup, tanpa field kredensial,
/// host hanya hostname publik persis (tanpa wildcard, port,
/// IP literal, host privat/blacklist, atau punycode), dan
/// semua batas jumlah/nilai ditegakkan parser. Sumber yang
/// bisa memuat artwork NSFW wajib menyatakan `nsfw: true`
/// eksplisit; planner menyaringnya bila toggle 18+ mati dan
/// profil Kids/incognito tidak pernah sampai ke planner
/// yang lolos.
library;

import '../hutatsu_plugin_manifest.dart';
import '../hutatsu_plugin_strict_json.dart';
import '../hutatsu_plugin_url.dart';
import 'hutatsu_plugin_metadata.dart';

/// Jenis artwork yang boleh dideklarasikan. Poster dan
/// cover potret, backdrop/banner/thumbnail lanskap, logo
/// bebas rasio lebar (planner menegakkan rentang rasio).
enum HutatsuPluginArtworkKind {
  poster,
  backdrop,
  logo,
  banner,
  cover,
  thumbnail,
}

extension HutatsuPluginArtworkKindInfo on HutatsuPluginArtworkKind {
  String get wireName => name;

  /// Rentang rasio lebar/tinggi yang masuk akal untuk
  /// jenis ini; kandidat di luar rentang dianggap salah
  /// label dan dibuang planner, bukan ditampilkan miring.
  (double, double) get aspectRange => switch (this) {
        HutatsuPluginArtworkKind.poster ||
        HutatsuPluginArtworkKind.cover =>
          (0.35, 1.1),
        HutatsuPluginArtworkKind.backdrop ||
        HutatsuPluginArtworkKind.banner ||
        HutatsuPluginArtworkKind.thumbnail =>
          (1.2, 4.0),
        HutatsuPluginArtworkKind.logo => (0.2, 8.0),
      };
}

HutatsuPluginArtworkKind? hutatsuPluginArtworkKindFromWire(
  String raw,
) {
  for (final kind in HutatsuPluginArtworkKind.values) {
    if (kind.wireName == raw) return kind;
  }
  return null;
}

HutatsuMetadataMediaKind? hutatsuPluginPosterMediaKindFromWire(
  String raw,
) {
  for (final kind in HutatsuMetadataMediaKind.values) {
    if (kind.name == raw) return kind;
  }
  return null;
}

/// Format raster yang boleh dideklarasikan; sama dengan
/// ekstensi poster yang diterima dispatcher metadata.
/// SVG tidak ada: artwork tampil bukan dokumen berskrip.
const Set<String> hutatsuPluginPosterFormats = {
  'jpg',
  'jpeg',
  'png',
  'webp',
  'avif',
  'gif',
};

const int hutatsuPluginPosterMaxSources = 8;
const int hutatsuPluginPosterMaxHostsPerSource = 8;
const int hutatsuPluginPosterMaxLabelLength = 64;
const int hutatsuPluginPosterMaxLanguages = 8;
const int hutatsuPluginPosterMinDecodeDimension = 16;
const int hutatsuPluginPosterMaxDecodeDimension = 8000;
const int hutatsuPluginPosterMinCacheBytes = 1024 * 1024;
const int hutatsuPluginPosterMaxCacheBytes = 512 * 1024 * 1024;
const int hutatsuPluginPosterMaxCacheAgeDays = 365;

/// Satu sumber artwork terdeklarasi; tak bisa diubah.
/// [hosts] adalah hostname gambar persis yang diizinkan
/// untuk sumber ini, bukan pola/wildcard.
class HutatsuPluginPosterSource {
  HutatsuPluginPosterSource({
    required this.id,
    required this.label,
    required Set<HutatsuPluginArtworkKind> kinds,
    required Set<HutatsuMetadataMediaKind> mediaKinds,
    required Set<String> hosts,
    this.nsfw = false,
  })  : kinds = Set.unmodifiable(kinds),
        mediaKinds = Set.unmodifiable(mediaKinds),
        hosts = Set.unmodifiable(hosts);

  final String id;
  final String label;
  final Set<HutatsuPluginArtworkKind> kinds;
  final Set<HutatsuMetadataMediaKind> mediaKinds;
  final Set<String> hosts;

  /// Sumber ini bisa memuat artwork NSFW. Wajib eksplisit
  /// di entry; planner menyaring kandidat sumber ini bila
  /// toggle 18+ mati, apa pun flag kandidatnya.
  final bool nsfw;
}

/// Profil poster terverifikasi dari entry; tak bisa diubah.
/// Urutan [sources] adalah prioritas sumber (pertama
/// menang), bukan urutan abjad.
class HutatsuPluginPosterProfile {
  HutatsuPluginPosterProfile({
    required List<HutatsuPluginPosterSource> sources,
    required this.defaultSourceId,
    required Set<String> formats,
    List<String> preferredLanguages = const [],
    this.maxDecodeWidth,
    this.maxDecodeHeight,
    this.maxCacheBytes,
    this.maxCacheAgeDays,
  })  : sources = List.unmodifiable(sources),
        formats = Set.unmodifiable(formats),
        preferredLanguages = List.unmodifiable(preferredLanguages);

  final List<HutatsuPluginPosterSource> sources;
  final String defaultSourceId;

  /// Ekstensi raster yang diterima profil ini.
  final Set<String> formats;

  /// Tag bahasa BCP 47 terurut pilihan (mis. `id`, `en`);
  /// planner mendahulukan kandidat berbahasa sama persis
  /// di dalam sumber yang sama. Kosong = tanpa pilihan.
  final List<String> preferredLanguages;

  /// Batas decode/cache deklaratif; planner mengambil
  /// minimum dengan batas host, jadi profil hanya bisa
  /// memperketat, tidak pernah melonggarkan host.
  final int? maxDecodeWidth;
  final int? maxDecodeHeight;
  final int? maxCacheBytes;
  final int? maxCacheAgeDays;

  HutatsuPluginPosterSource? sourceById(String id) {
    for (final source in sources) {
      if (source.id == id) return source;
    }
    return null;
  }

  HutatsuPluginPosterSource get defaultSource =>
      sourceById(defaultSourceId) ?? sources.first;

  /// Semua jenis artwork yang dinyatakan sumber mana pun.
  Set<HutatsuPluginArtworkKind> get declaredKinds => {
        for (final source in sources) ...source.kinds,
      };
}

const Set<String> _posterFields = {
  'sources',
  'defaultSourceId',
  'formats',
  'preferredLanguages',
  'maxDecodeWidth',
  'maxDecodeHeight',
  'maxCacheBytes',
  'maxCacheAgeDays',
};

const Set<String> _sourceFields = {
  'id',
  'label',
  'kinds',
  'mediaKinds',
  'hosts',
  'nsfw',
};

final RegExp _sourceIdPattern = RegExp(r'^[a-z][a-z0-9-]{0,47}$');
final RegExp _hostnamePattern = RegExp(
  r'^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?'
  r'(\.[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?)+$',
);
final RegExp _languageTagPattern =
    RegExp(r'^[A-Za-z]{2,3}(-[A-Za-z0-9]{2,8})*$');

bool hutatsuPluginPosterIsValidLanguageTag(String tag) =>
    tag.length <= 35 && _languageTagPattern.hasMatch(tag);

/// Hostname gambar sah hanya bila bentuknya hostname
/// publik persis: huruf kecil, minimal dua label, tanpa
/// wildcard/port/user-info/trailing dot, bukan IP literal
/// atau host privat/blacklist menurut klasifikasi URL
/// fondasi, dan bukan punycode (homograf tidak perlu
/// diterima untuk host gambar deklaratif).
bool hutatsuPluginPosterIsValidHost(String host) {
  if (host.length > 253 || !_hostnamePattern.hasMatch(host)) {
    return false;
  }
  if (host.contains('xn--')) return false;
  // Label terakhir wajib TLD huruf minimal dua karakter:
  // bentuk mirip IP (label numerik) dan TLD satu huruf
  // bukan hostname gambar publik yang perlu diterima.
  final tld = host.substring(host.lastIndexOf('.') + 1);
  if (!RegExp(r'^[a-z]{2,63}$').hasMatch(tld)) return false;
  final probe = 'https://$host/';
  final canonical = hutatsuPluginCanonicalHttpsUrl(
    probe,
    role: HutatsuPluginUrlRole.homepage,
  );
  return canonical == probe;
}

/// Parse blok `poster` entry. Null bila bentuk apa pun
/// tidak sah (pemanggil memetakan ke reject entry).
/// [hooks] wajib tepat hook tunggal metadataProvide:
/// hook ekstra (network/notifikasi/unduhan dll.) adalah
/// permukaan pelacakan/phishing yang tidak dibutuhkan
/// deklarasi artwork, jadi ditolak di parser entry.
HutatsuPluginPosterProfile? hutatsuPluginParsePosterProfile(
  Object? raw,
  List<HutatsuPluginCapability> hooks,
) {
  if (hooks.length != 1 ||
      hooks.single != HutatsuPluginCapability.metadataProvide) {
    return null;
  }
  if (raw is! Map<String, dynamic>) return null;
  if (hutatsuPluginHasCredentialField(raw)) return null;
  for (final key in raw.keys) {
    if (!_posterFields.contains(key)) return null;
  }
  final sourcesRaw = raw['sources'];
  if (sourcesRaw is! List ||
      sourcesRaw.isEmpty ||
      sourcesRaw.length > hutatsuPluginPosterMaxSources) {
    return null;
  }
  final sources = <HutatsuPluginPosterSource>[];
  final seenIds = <String>{};
  for (final sourceRaw in sourcesRaw) {
    final source = _parseSource(sourceRaw);
    if (source == null || !seenIds.add(source.id)) return null;
    sources.add(source);
  }
  final defaultSourceId = raw['defaultSourceId'];
  if (defaultSourceId is! String ||
      !seenIds.contains(defaultSourceId)) {
    return null;
  }
  final formats = _parseFormats(raw['formats']);
  if (formats == null) return null;
  final languages = _parseLanguages(raw);
  if (languages == null) return null;
  final maxDecodeWidth = _boundedOptionalInt(
    raw,
    'maxDecodeWidth',
    hutatsuPluginPosterMinDecodeDimension,
    hutatsuPluginPosterMaxDecodeDimension,
  );
  final maxDecodeHeight = _boundedOptionalInt(
    raw,
    'maxDecodeHeight',
    hutatsuPluginPosterMinDecodeDimension,
    hutatsuPluginPosterMaxDecodeDimension,
  );
  final maxCacheBytes = _boundedOptionalInt(
    raw,
    'maxCacheBytes',
    hutatsuPluginPosterMinCacheBytes,
    hutatsuPluginPosterMaxCacheBytes,
  );
  final maxCacheAgeDays = _boundedOptionalInt(
    raw,
    'maxCacheAgeDays',
    1,
    hutatsuPluginPosterMaxCacheAgeDays,
  );
  if (maxDecodeWidth == _invalid ||
      maxDecodeHeight == _invalid ||
      maxCacheBytes == _invalid ||
      maxCacheAgeDays == _invalid) {
    return null;
  }
  return HutatsuPluginPosterProfile(
    sources: sources,
    defaultSourceId: defaultSourceId,
    formats: formats,
    preferredLanguages: languages,
    maxDecodeWidth: maxDecodeWidth,
    maxDecodeHeight: maxDecodeHeight,
    maxCacheBytes: maxCacheBytes,
    maxCacheAgeDays: maxCacheAgeDays,
  );
}

const int _invalid = -1;

/// Null = tidak dinyatakan; [_invalid] = dinyatakan tapi
/// di luar batas/bukan int (tolak seluruh profil).
int? _boundedOptionalInt(
  Map<String, dynamic> raw,
  String key,
  int min,
  int max,
) {
  if (!raw.containsKey(key)) return null;
  final value = raw[key];
  if (value is! int || value < min || value > max) return _invalid;
  return value;
}

Set<String>? _parseFormats(Object? raw) {
  if (raw is! List ||
      raw.isEmpty ||
      raw.length > hutatsuPluginPosterFormats.length) {
    return null;
  }
  final formats = <String>{};
  for (final formatRaw in raw) {
    if (formatRaw is! String ||
        !hutatsuPluginPosterFormats.contains(formatRaw) ||
        !formats.add(formatRaw)) {
      return null;
    }
  }
  return formats;
}

List<String>? _parseLanguages(Map<String, dynamic> raw) {
  if (!raw.containsKey('preferredLanguages')) return const [];
  final rawLanguages = raw['preferredLanguages'];
  if (rawLanguages is! List ||
      rawLanguages.length > hutatsuPluginPosterMaxLanguages) {
    return null;
  }
  final languages = <String>[];
  final seen = <String>{};
  for (final languageRaw in rawLanguages) {
    if (languageRaw is! String ||
        !hutatsuPluginPosterIsValidLanguageTag(languageRaw) ||
        !seen.add(languageRaw.toLowerCase())) {
      return null;
    }
    languages.add(languageRaw);
  }
  return languages;
}

HutatsuPluginPosterSource? _parseSource(Object? raw) {
  if (raw is! Map<String, dynamic>) return null;
  if (hutatsuPluginHasCredentialField(raw)) return null;
  for (final key in raw.keys) {
    if (!_sourceFields.contains(key)) return null;
  }
  final id = raw['id'];
  if (id is! String || !_sourceIdPattern.hasMatch(id)) return null;
  final label = raw['label'];
  if (label is! String ||
      !hutatsuPluginIsValidText(
        label,
        hutatsuPluginPosterMaxLabelLength,
      ) ||
      hutatsuPluginIsCredentialName(label)) {
    return null;
  }
  final kinds = _parseKinds(raw['kinds']);
  if (kinds == null) return null;
  final mediaKinds = _parseMediaKinds(raw['mediaKinds']);
  if (mediaKinds == null) return null;
  final hosts = _parseHosts(raw['hosts']);
  if (hosts == null) return null;
  var nsfw = false;
  if (raw.containsKey('nsfw')) {
    final value = raw['nsfw'];
    if (value is! bool) return null;
    nsfw = value;
  }
  return HutatsuPluginPosterSource(
    id: id,
    label: label,
    kinds: kinds,
    mediaKinds: mediaKinds,
    hosts: hosts,
    nsfw: nsfw,
  );
}

Set<HutatsuPluginArtworkKind>? _parseKinds(Object? raw) {
  if (raw is! List ||
      raw.isEmpty ||
      raw.length > HutatsuPluginArtworkKind.values.length) {
    return null;
  }
  final kinds = <HutatsuPluginArtworkKind>{};
  for (final kindRaw in raw) {
    final kind =
        kindRaw is String ? hutatsuPluginArtworkKindFromWire(kindRaw) : null;
    if (kind == null || !kinds.add(kind)) return null;
  }
  return kinds;
}

Set<HutatsuMetadataMediaKind>? _parseMediaKinds(Object? raw) {
  if (raw is! List ||
      raw.isEmpty ||
      raw.length > HutatsuMetadataMediaKind.values.length) {
    return null;
  }
  final mediaKinds = <HutatsuMetadataMediaKind>{};
  for (final mediaRaw in raw) {
    final mediaKind = mediaRaw is String
        ? hutatsuPluginPosterMediaKindFromWire(mediaRaw)
        : null;
    if (mediaKind == null || !mediaKinds.add(mediaKind)) return null;
  }
  return mediaKinds;
}

Set<String>? _parseHosts(Object? raw) {
  if (raw is! List ||
      raw.isEmpty ||
      raw.length > hutatsuPluginPosterMaxHostsPerSource) {
    return null;
  }
  final hosts = <String>{};
  for (final hostRaw in raw) {
    if (hostRaw is! String ||
        !hutatsuPluginPosterIsValidHost(hostRaw) ||
        !hosts.add(hostRaw)) {
      return null;
    }
  }
  return hosts;
}
