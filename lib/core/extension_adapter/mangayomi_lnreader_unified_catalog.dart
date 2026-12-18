/// Penyatuan katalog komunitas Mangayomi + LNReader menjadi satu
/// daftar katalog Ekstensi Terkelola.
///
/// Dua ekosistem ini komunitas (keputusan owner: tidak otomatis,
/// pengguna memilih sendiri, label belum terverifikasi). Lapisan
/// ini murni deklaratif: ia menyatukan entri katalog yang sudah
/// ter-parse (permukaan lama Mangayomi via bridge dan metadata
/// LNReader) ke satu model, menolak entri tidak aman secara
/// fail-closed, mendeteksi identitas ganda/konflik, dan hanya
/// melahirkan rencana pasang dari pilihan eksplisit pengguna.
/// Entri Mangayomi masuk lewat adapter di mangayomi_manager.dart
/// (permukaan yang sudah memegang tipe bridge).
/// Tidak ada unduhan, pemasangan, atau eksekusi kode pihak ketiga
/// di lapisan ini; gerbang sandbox tetap wajib sebelum kode apa
/// pun dijalankan.
library;

import '../hutatsu_plugin_extension/extension_gate.dart';
import '../lnreader/lnreader_extension_service.dart';

/// Ekosistem asal entri katalog.
enum UnifiedCatalogEcosystem { mangayomi, lnReader }

/// Jenis konten entri katalog gabungan.
enum UnifiedCatalogKind { manga, anime, novel }

/// Alasan entri dibuang saat penyatuan.
enum UnifiedCatalogDrop {
  invalidIdentity,
  invalidName,
  invalidVersion,
  unsafeUrl,
  blacklistedHost,
  identityConflict,
  overCap,
}

/// Satu entri katalog gabungan Mangayomi/LNReader.
class UnifiedCatalogEntry {
  const UnifiedCatalogEntry({
    required this.ecosystem,
    required this.id,
    required this.name,
    required this.lang,
    required this.version,
    required this.kind,
    required this.siteUrl,
    required this.codeUrl,
    this.iconUrl,
    this.repositoryUrl,
    this.nsfw = true,
    this.nsfwDeclared = false,
  });

  /// Dari metadata LNReader lama. Katalog LNReader tidak membawa
  /// sinyal NSFW, jadi entri diperlakukan dewasa (fail-closed)
  /// sampai repo menyatakan sebaliknya.
  factory UnifiedCatalogEntry.fromLnReader(
    LnReaderPluginMeta meta, {
    String? repositoryUrl,
  }) {
    return UnifiedCatalogEntry(
      ecosystem: UnifiedCatalogEcosystem.lnReader,
      id: '${meta.id}',
      name: meta.name,
      lang: meta.lang,
      version: meta.version,
      kind: UnifiedCatalogKind.novel,
      siteUrl: meta.site,
      codeUrl: '${meta.url}',
      iconUrl: '${meta.iconUrl}'.isEmpty ? null : '${meta.iconUrl}',
      repositoryUrl: repositoryUrl,
      nsfw: true,
      nsfwDeclared: false,
    );
  }

  final UnifiedCatalogEcosystem ecosystem;

  /// Identitas stabil di dalam ekosistemnya (Mangayomi: id numerik
  /// sebagai teks; LNReader: id plugin).
  final String id;
  final String name;

  /// Bahasa ternormalisasi huruf kecil saat penyatuan.
  final String lang;
  final String version;
  final UnifiedCatalogKind kind;

  /// Situs sumber (bukan berkas kode).
  final String siteUrl;

  /// Berkas kode ekstensi. Hanya rencana; tidak pernah diunduh
  /// atau dijalankan oleh lapisan ini.
  final String codeUrl;
  final String? iconUrl;
  final String? repositoryUrl;

  /// Dewasa menurut katalog, atau tidak diketahui (= dewasa).
  final bool nsfw;

  /// Apakah katalog menyatakan sinyal NSFW secara eksplisit.
  final bool nsfwDeclared;

  /// Kunci identitas gabungan: ekosistem + id + bahasa. Id yang
  /// sama di ekosistem berbeda adalah entri berbeda.
  String get identityKey =>
      '${ecosystem.name}:${id.trim().toLowerCase()}:${lang.trim().toLowerCase()}';

  /// Label komunitas selalu belum terverifikasi.
  bool get verified => false;

  UnifiedCatalogEntry _normalized() => UnifiedCatalogEntry(
    ecosystem: ecosystem,
    id: id.trim(),
    name: name.trim(),
    lang: lang.trim().toLowerCase(),
    version: version.trim(),
    kind: kind,
    siteUrl: siteUrl.trim(),
    codeUrl: codeUrl.trim(),
    iconUrl: iconUrl?.trim(),
    repositoryUrl: repositoryUrl?.trim(),
    nsfw: nsfw,
    nsfwDeclared: nsfwDeclared,
  );
}

/// Hasil penyatuan: entri sah terurut + hitungan buangan jujur.
class UnifiedCatalog {
  const UnifiedCatalog({
    required this.entries,
    required this.dropped,
    required this.mergedDuplicates,
  });

  /// Entri sah, terurut nama → ekosistem → bahasa → id.
  final List<UnifiedCatalogEntry> entries;

  /// Jumlah entri dibuang per alasan.
  final Map<UnifiedCatalogDrop, int> dropped;

  /// Duplikat identitas persis (kode sama) yang digabung,
  /// versi tertinggi menang.
  final int mergedDuplicates;

  int get droppedCount => dropped.values.fold(0, (a, b) => a + b);

  /// Entri yang boleh terlihat pada konteks profil ini. Gate
  /// mendahului pencarian: identitas belum termuat/Kids/incognito
  /// melihat nol entri; NSFW hanya dengan toggle 18+.
  List<UnifiedCatalogEntry> visibleEntries(
    HutatsuExtPluginGateContext context, {
    String query = '',
    UnifiedCatalogKind? kind,
  }) {
    if (!context.identityLoaded || context.isKids || context.incognito) {
      return const [];
    }
    final q = query.trim().toLowerCase();
    return [
      for (final e in entries)
        if ((!e.nsfw || context.adultToggleEnabled) &&
            (kind == null || e.kind == kind) &&
            (q.isEmpty ||
                e.name.toLowerCase().contains(q) ||
                e.lang.contains(q) ||
                _hostOf(e.siteUrl).contains(q)))
          e,
    ];
  }

  /// Rencana pasang komunitas: hanya dari pilihan eksplisit
  /// pengguna + pengakuan label belum terverifikasi, dan hanya
  /// untuk entri yang terlihat pada konteks ini. Rencana tidak
  /// pernah otomatis/terverifikasi/mengizinkan eksekusi.
  UnifiedCatalogInstallPlan? installPlan(
    HutatsuExtPluginGateContext context, {
    required String identityKey,
    required bool explicitUserChoice,
    required bool unverifiedAcknowledged,
  }) {
    if (!explicitUserChoice || !unverifiedAcknowledged) return null;
    for (final e in visibleEntries(context)) {
      if (e.identityKey == identityKey) {
        return UnifiedCatalogInstallPlan(entry: e);
      }
    }
    return null;
  }
}

/// Rencana pasang komunitas immutable.
class UnifiedCatalogInstallPlan {
  const UnifiedCatalogInstallPlan({required this.entry});

  final UnifiedCatalogEntry entry;

  /// Komunitas tidak pernah terpasang otomatis.
  bool get automatic => false;

  /// Label selalu belum terverifikasi.
  bool get verified => false;

  /// Kode JS tak tepercaya wajib gerbang sandbox.
  bool get requiresSandboxGate => true;

  /// Katalog tidak mengizinkan eksekusi apa pun.
  bool get executionAllowed => false;

  /// Katalog tidak membuktikan kapabilitas isi berkas kode.
  bool get capabilityDeclared => false;
}

const _blacklistedHosts = {'animeindo.cloud', 'myanimeku.com'};
const _maxEntries = 10000;
final _idPattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$');
final _langPattern = RegExp(r'^[^\s/\\]{2,40}$|^[a-z][a-z ]{1,40}$');
final _versionPattern = RegExp(r'^\d+(\.\d+){0,3}([+-][0-9A-Za-z.-]+)?$');

/// Menyatukan katalog Mangayomi + LNReader menjadi satu daftar.
///
/// Entri tidak sah dibuang dan terhitung jujur per alasan.
/// Identitas ganda dengan berkas kode yang sama digabung (versi
/// tertinggi menang); identitas ganda dengan berkas kode berbeda
/// adalah konflik — keduanya dibuang (fail-closed), bukan dipilih
/// diam-diam.
UnifiedCatalog unifyMangayomiLnReaderCatalogs({
  Iterable<UnifiedCatalogEntry> mangayomi = const [],
  Iterable<LnReaderPluginMeta> lnReader = const [],
  String? lnReaderRepositoryUrl,
  Iterable<UnifiedCatalogEntry> extra = const [],
}) {
  final input = <UnifiedCatalogEntry>[
    ...mangayomi,
    for (final m in lnReader)
      UnifiedCatalogEntry.fromLnReader(
        m,
        repositoryUrl: lnReaderRepositoryUrl,
      ),
    ...extra,
  ];
  final dropped = <UnifiedCatalogDrop, int>{};
  void drop(UnifiedCatalogDrop reason) =>
      dropped[reason] = (dropped[reason] ?? 0) + 1;

  final byIdentity = <String, UnifiedCatalogEntry>{};
  final conflicted = <String>{};
  var mergedDuplicates = 0;
  var seen = 0;
  for (final raw in input) {
    seen++;
    if (seen > _maxEntries) {
      drop(UnifiedCatalogDrop.overCap);
      continue;
    }
    final entry = raw._normalized();
    final reason = _rejectReason(entry);
    if (reason != null) {
      drop(reason);
      continue;
    }
    final key = entry.identityKey;
    if (conflicted.contains(key)) {
      drop(UnifiedCatalogDrop.identityConflict);
      continue;
    }
    final existing = byIdentity[key];
    if (existing == null) {
      byIdentity[key] = entry;
    } else if (existing.codeUrl != entry.codeUrl ||
        existing.kind != entry.kind) {
      byIdentity.remove(key);
      conflicted.add(key);
      drop(UnifiedCatalogDrop.identityConflict);
      drop(UnifiedCatalogDrop.identityConflict);
    } else {
      mergedDuplicates++;
      // NSFW tidak pernah turun karena duplikat: sinyal dewasa
      // dari salinan mana pun menang (fail-closed).
      final winner =
          _compareVersion(entry.version, existing.version) > 0
              ? entry
              : existing;
      byIdentity[key] = UnifiedCatalogEntry(
        ecosystem: winner.ecosystem,
        id: winner.id,
        name: winner.name,
        lang: winner.lang,
        version: winner.version,
        kind: winner.kind,
        siteUrl: winner.siteUrl,
        codeUrl: winner.codeUrl,
        iconUrl: winner.iconUrl,
        repositoryUrl: winner.repositoryUrl,
        nsfw: existing.nsfw || entry.nsfw,
        nsfwDeclared: existing.nsfwDeclared && entry.nsfwDeclared,
      );
    }
  }

  final entries = byIdentity.values.toList()
    ..sort((a, b) {
      final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      if (byName != 0) return byName;
      final byEco = a.ecosystem.name.compareTo(b.ecosystem.name);
      if (byEco != 0) return byEco;
      final byLang = a.lang.compareTo(b.lang);
      if (byLang != 0) return byLang;
      return a.id.compareTo(b.id);
    });
  return UnifiedCatalog(
    entries: List.unmodifiable(entries),
    dropped: Map.unmodifiable(dropped),
    mergedDuplicates: mergedDuplicates,
  );
}

UnifiedCatalogDrop? _rejectReason(UnifiedCatalogEntry e) {
  if (!_idPattern.hasMatch(e.id) || !_langPattern.hasMatch(e.lang)) {
    return UnifiedCatalogDrop.invalidIdentity;
  }
  if (e.name.isEmpty ||
      e.name.length > 200 ||
      e.name.runes.any(_isControlOrBidi) ||
      e.name.toLowerCase().contains('hutatsu official')) {
    return UnifiedCatalogDrop.invalidName;
  }
  if (!_versionPattern.hasMatch(e.version)) {
    return UnifiedCatalogDrop.invalidVersion;
  }
  for (final url in [e.siteUrl, e.codeUrl, e.iconUrl, e.repositoryUrl]) {
    if (url == null || url.isEmpty) continue;
    final host = _safeHost(url, isCode: url == e.codeUrl);
    if (host == null) return UnifiedCatalogDrop.unsafeUrl;
    if (_isBlacklisted(host)) return UnifiedCatalogDrop.blacklistedHost;
  }
  if (e.siteUrl.isEmpty || e.codeUrl.isEmpty) {
    return UnifiedCatalogDrop.unsafeUrl;
  }
  return null;
}

bool _isControlOrBidi(int rune) =>
    rune < 0x20 ||
    rune == 0x7f ||
    (rune >= 0x202a && rune <= 0x202e) ||
    (rune >= 0x2066 && rune <= 0x2069) ||
    rune == 0x200b ||
    rune == 0xfeff;

/// Host HTTPS kanonik publik, atau null bila URL tidak aman.
/// Kurung siku multisrc LNReader (`[madara]`) di path dikanonikkan.
String? _safeHost(String url, {required bool isCode}) {
  final encoded = url.replaceAll('[', '%5B').replaceAll(']', '%5D');
  final uri = Uri.tryParse(encoded);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasFragment ||
      (isCode && uri.hasQuery)) {
    return null;
  }
  final host = uri.host
      .toLowerCase()
      .replaceAll('。', '.')
      .replaceAll('．', '.')
      .replaceAll(RegExp(r'\.$'), '');
  if (host == 'localhost' ||
      host.endsWith('.local') ||
      host.contains(':') ||
      RegExp(r'^\d+\.\d+\.\d+\.\d+$').hasMatch(host) ||
      !host.contains('.')) {
    return null;
  }
  // Query kredensial ditolak di URL mana pun.
  for (final key in uri.queryParameters.keys) {
    final k = key.toLowerCase();
    if (k.contains('token') ||
        k.contains('secret') ||
        k.contains('password') ||
        k.contains('api_key') ||
        k.contains('apikey') ||
        k == 'auth' ||
        k == 'key') {
      return null;
    }
  }
  return host;
}

String _hostOf(String url) => _safeHost(url, isCode: false) ?? '';

bool _isBlacklisted(String host) =>
    _blacklistedHosts.any((b) => host == b || host.endsWith('.$b'));

int _compareVersion(String a, String b) {
  final pa = a.split(RegExp(r'[+-]')).first.split('.').map(int.parse).toList();
  final pb = b.split(RegExp(r'[+-]')).first.split('.').map(int.parse).toList();
  for (var i = 0; i < pa.length || i < pb.length; i++) {
    final va = i < pa.length ? pa[i] : 0;
    final vb = i < pb.length ? pb[i] : 0;
    if (va != vb) return va.compareTo(vb);
  }
  return 0;
}
