/// Pemetaan ID lintas katalog anti-salah-tayang (Audit Skills A1).
///
/// Hanya tiga katalog yang didukung: TMDB, MyAnimeList (MAL), dan
/// Kitsu. Katalog lain sengaja tidak punya representasi di sini —
/// ID dari katalog yang tidak didukung tidak pernah ditebak,
/// dikonversi, atau dianggap setara.
///
/// Prinsip anti-salah-tayang: hasil yang tidak cukup yakin TIDAK
/// boleh ditayangkan. [CatalogMappingDecision.playable] hanya true
/// untuk keputusan [CatalogMappingStatus.confident]; status lain
/// adalah jawaban jujur "tidak yakin / ditolak / terblokir gate",
/// bukan undangan untuk menebak kandidat terdekat.
///
/// Modul ini murni lokal: nol jaringan, nol login, nol kredensial.
library;

/// Katalog yang didukung pemetaan. Urutan tidak bermakna prioritas.
enum CatalogKind { tmdb, mal, kitsu }

/// Jenis karya. Ketidakcocokan jenis adalah sinyal konflik keras:
/// film dan serial dengan judul sama adalah karya berbeda.
enum CatalogMediaType { movie, series, anime, manga, unknown }

/// Status dewasa sebuah entri. [unknown] diperlakukan seperti
/// [adult] oleh gate Kids (fail-closed): yang tidak terbukti aman
/// tidak ditayangkan ke profil anak.
enum CatalogAdultStatus { safe, adult, unknown }

/// Satu referensi ID pada satu katalog, misalnya TMDB 12345.
///
/// ID disimpan sebagai string kanonis digit saja tanpa nol di depan
/// (ketiga katalog memakai ID numerik positif). ID yang tidak valid
/// tidak bisa dibuat lewat [CatalogRef.tryParse].
class CatalogRef {
  const CatalogRef._(this.kind, this.id);

  final CatalogKind kind;

  /// ID kanonis: digit, positif, tanpa nol di depan, maks 12 digit.
  final String id;

  static final RegExp _digits = RegExp(r'^[0-9]{1,12}$');

  /// Parse dari nilai mentah (int atau string digit). Mengembalikan
  /// null untuk nol/negatif, desimal, string berhuruf, string
  /// berawalan nol, atau tipe lain — tidak pernah "memperbaiki"
  /// ID yang meragukan menjadi ID lain.
  static CatalogRef? tryParse(CatalogKind kind, Object? raw) {
    final String text;
    if (raw is int) {
      if (raw <= 0) return null;
      text = raw.toString();
    } else if (raw is String) {
      text = raw.trim();
    } else {
      return null;
    }
    if (!_digits.hasMatch(text)) return null;
    if (text.length > 1 && text.startsWith('0')) return null;
    if (text == '0') return null;
    return CatalogRef._(kind, text);
  }

  String get key => '${kind.name}:$id';

  @override
  bool operator ==(Object other) =>
      other is CatalogRef && other.kind == kind && other.id == id;

  @override
  int get hashCode => Object.hash(kind, id);

  @override
  String toString() => key;
}

/// Identitas satu karya menurut satu sumber katalog: judul, tahun,
/// jenis, status dewasa, dan referensi ID yang diketahui sumber itu.
class CatalogIdentity {
  CatalogIdentity({
    required this.title,
    this.aliases = const [],
    this.year,
    this.mediaType = CatalogMediaType.unknown,
    this.adultStatus = CatalogAdultStatus.unknown,
    Set<CatalogRef> refs = const {},
  }) : refs = Set.unmodifiable(refs);

  final String title;
  final List<String> aliases;

  /// Tahun rilis; null bila sumber tidak tahu. Tahun yang tidak
  /// diketahui menurunkan keyakinan, bukan dianggap cocok.
  final int? year;
  final CatalogMediaType mediaType;
  final CatalogAdultStatus adultStatus;
  final Set<CatalogRef> refs;

  bool sharesRefWith(CatalogIdentity other) =>
      refs.any((ref) => other.refs.contains(ref));
}

/// Konteks gate profil untuk pemetaan dan impor backup.
///
/// Fail-closed: identitas belum termuat, mode incognito, atau
/// profil Kids menghadapi entri dewasa/tidak diketahui semuanya
/// memblokir. Nilai bawaan adalah yang paling tertutup, sehingga
/// pemanggil yang lupa mengisi konteks mendapat penolakan, bukan
/// izin.
class CatalogGateContext {
  const CatalogGateContext({
    this.identityLoaded = false,
    this.isKids = true,
    this.isIncognito = true,
    this.adultToggle18 = false,
  });

  final bool identityLoaded;
  final bool isKids;
  final bool isIncognito;

  /// Toggle 18+ eksplisit pada profil dewasa.
  final bool adultToggle18;

  /// Alasan blokir untuk [status], atau null bila diizinkan.
  CatalogBlockReason? blockReasonFor(CatalogAdultStatus status) {
    if (!identityLoaded) return CatalogBlockReason.identityNotLoaded;
    if (isIncognito) return CatalogBlockReason.incognito;
    if (status != CatalogAdultStatus.safe) {
      if (isKids) return CatalogBlockReason.kidsProfile;
      if (!adultToggle18) return CatalogBlockReason.adultToggleOff;
    }
    return null;
  }

  bool allows(CatalogAdultStatus status) => blockReasonFor(status) == null;
}

enum CatalogBlockReason {
  identityNotLoaded,
  incognito,
  kidsProfile,
  adultToggleOff,
}

enum CatalogMappingStatus {
  /// Cukup yakin dan unggul jelas dari kandidat lain: boleh tayang.
  confident,

  /// Ada kandidat mirip tetapi bukti kurang/ambigu: tidak tayang.
  uncertain,

  /// Tidak ada kandidat yang cukup mirip: tidak tayang.
  rejected,

  /// Gate profil memblokir sebelum penilaian: tidak tayang.
  blocked,
}

/// Hasil penilaian satu kandidat terhadap identitas sumber.
class CatalogCandidateScore {
  const CatalogCandidateScore({
    required this.candidate,
    required this.confidence,
    required this.reasons,
    required this.hardConflict,
  });

  final CatalogIdentity candidate;

  /// 0.0–1.0.
  final double confidence;

  /// Alasan yang bisa ditampilkan jujur ke pengguna/log.
  final List<String> reasons;

  /// Konflik keras (jenis berbeda, tahun jauh, ID sama tetapi
  /// judul/tahun bertentangan): kandidat tidak boleh tayang
  /// berapa pun skor mentahnya.
  final bool hardConflict;
}

/// Keputusan akhir pemetaan.
class CatalogMappingDecision {
  const CatalogMappingDecision({
    required this.status,
    required this.confidence,
    required this.reasons,
    this.candidate,
    this.blockReason,
  });

  final CatalogMappingStatus status;

  /// Keyakinan kandidat terpilih (0 bila tidak ada kandidat).
  final double confidence;
  final List<String> reasons;

  /// Kandidat terpilih; hanya terisi pada status confident dan
  /// uncertain (untuk ditampilkan sebagai "belum yakin", bukan
  /// untuk ditayangkan).
  final CatalogIdentity? candidate;
  final CatalogBlockReason? blockReason;

  /// Satu-satunya izin tayang. Semua status selain confident
  /// adalah tidak tayang.
  bool get playable => status == CatalogMappingStatus.confident;
}

/// Penilai pemetaan lintas katalog.
///
/// Ambang sengaja tinggi: salah tayang (memutar karya lain) lebih
/// buruk daripada jujur tidak yakin.
class CatalogIdMapper {
  const CatalogIdMapper();

  /// Skor minimum untuk confident.
  static const double confidentThreshold = 0.85;

  /// Di bawah ini kandidat dianggap bukan karya yang sama.
  static const double uncertainThreshold = 0.60;

  /// Keunggulan minimum kandidat terbaik atas peringkat kedua.
  /// Dua kandidat sama-sama mirip = ambigu = tidak tayang, meski
  /// keduanya melewati ambang confident.
  static const double ambiguityMargin = 0.08;

  /// Normalisasi judul untuk perbandingan: huruf kecil, diakritik
  /// umum dilipat, tanda baca dibuang, artikel awal dibuang,
  /// spasi dirapikan. Tidak membuang kata bermakna seperti
  /// "season"/angka musim — musim berbeda adalah karya berbeda
  /// untuk tujuan tayang.
  static String normalizeTitle(String raw) {
    var text = raw.toLowerCase();
    const fold = {
      'à': 'a', 'á': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', 'å': 'a',
      'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e',
      'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i',
      'ò': 'o', 'ó': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o', 'ø': 'o',
      'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u',
      'ý': 'y', 'ÿ': 'y', 'ñ': 'n', 'ç': 'c', 'ß': 'ss', 'æ': 'ae',
      'œ': 'oe',
    };
    fold.forEach((from, to) => text = text.replaceAll(from, to));
    text = text.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
    for (final article in const ['the ', 'a ', 'an ']) {
      if (text.startsWith(article)) {
        text = text.substring(article.length);
        break;
      }
    }
    return text.replaceAll(RegExp(r'\s+'), ' ');
  }

  static double _titleSimilarity(CatalogIdentity a, CatalogIdentity b) {
    final titlesA = [a.title, ...a.aliases].map(normalizeTitle).toSet()
      ..remove('');
    final titlesB = [b.title, ...b.aliases].map(normalizeTitle).toSet()
      ..remove('');
    if (titlesA.isEmpty || titlesB.isEmpty) return 0;
    var best = 0.0;
    for (final x in titlesA) {
      for (final y in titlesB) {
        if (x == y) return 1;
        final tokensX = x.split(' ').toSet();
        final tokensY = y.split(' ').toSet();
        final union = tokensX.union(tokensY).length;
        final jaccard =
            union == 0 ? 0.0 : tokensX.intersection(tokensY).length / union;
        // Judul satu memuat judul lain persis sebagai frasa awal
        // (mis. tambahan subjudul) bernilai di tengah, bukan penuh:
        // subjudul sering menandai karya/musim yang berbeda.
        final containment =
            (x.startsWith('$y ') || y.startsWith('$x ')) ? 0.75 : 0.0;
        final score = jaccard > containment ? jaccard : containment;
        if (score > best) best = score;
      }
    }
    return best;
  }

  /// Nilai satu [candidate] terhadap [source].
  CatalogCandidateScore score(
    CatalogIdentity source,
    CatalogIdentity candidate,
  ) {
    final reasons = <String>[];
    var hardConflict = false;

    final sharedRef = source.sharesRefWith(candidate);
    final titleSim = _titleSimilarity(source, candidate);

    // Jenis karya: beda jenis yang sama-sama diketahui = konflik.
    // Anime vs series tidak dianggap beda keras (anime adalah
    // serial/film animasi di katalog lain), tetapi anime vs movie
    // dan manga vs apa pun selain manga adalah beda karya.
    if (source.mediaType != CatalogMediaType.unknown &&
        candidate.mediaType != CatalogMediaType.unknown &&
        source.mediaType != candidate.mediaType) {
      final pair = {source.mediaType, candidate.mediaType};
      // Anime di satu katalog adalah serial atau film animasi di
      // katalog lain; keduanya bukan konflik. Manga vs tontonan
      // dan film vs serial tetap konflik keras.
      final animeCross = pair.length == 2 &&
          pair.contains(CatalogMediaType.anime) &&
          (pair.contains(CatalogMediaType.series) ||
              pair.contains(CatalogMediaType.movie));
      if (!animeCross) {
        hardConflict = true;
        reasons.add('jenis karya berbeda');
      }
    }

    // Tahun: selisih besar = karya lain (remake/reboot berjudul sama).
    int? yearDiff;
    if (source.year != null && candidate.year != null) {
      yearDiff = (source.year! - candidate.year!).abs();
      if (yearDiff >= 3) {
        hardConflict = true;
        reasons.add('tahun rilis berbeda jauh');
      }
    }

    // ID sama tetapi judul sangat berbeda: data pemetaan rusak atau
    // ID dipakai ulang. Jangan percaya ID-nya membabi buta.
    if (sharedRef && titleSim < 0.35) {
      hardConflict = true;
      reasons.add('ID sama tetapi judul bertentangan');
    }
    if (sharedRef && yearDiff != null && yearDiff >= 3) {
      reasons.add('ID sama tetapi tahun bertentangan');
    }

    double confidence;
    if (sharedRef) {
      // Referensi ID yang sama di katalog yang sama adalah bukti
      // terkuat, tetap dibatasi konflik di atas.
      confidence = 0.97;
      reasons.add('referensi ID katalog sama');
      if (titleSim >= 0.9) {
        confidence = 0.99;
        reasons.add('judul cocok');
      } else if (titleSim >= 0.6) {
        reasons.add('judul mirip');
      }
    } else {
      // Lintas katalog tanpa ID bersama: hanya judul+tahun+jenis.
      // Judul persis saja tidak cukup (judul sama banyak), tahun
      // yang tidak diketahui membatasi skor di bawah confident.
      confidence = titleSim * 0.72;
      if (titleSim >= 0.99) {
        reasons.add('judul persis sama');
      } else if (titleSim >= 0.6) {
        reasons.add('judul mirip');
      } else {
        reasons.add('judul tidak cukup mirip');
      }
      if (yearDiff == 0) {
        confidence += 0.20;
        reasons.add('tahun sama');
      } else if (yearDiff == 1) {
        confidence += 0.10;
        reasons.add('tahun selisih satu');
      } else if (yearDiff == 2) {
        confidence += 0.02;
        reasons.add('tahun selisih dua');
      } else if (yearDiff == null) {
        reasons.add('tahun tidak diketahui');
      }
      if (source.mediaType != CatalogMediaType.unknown &&
          source.mediaType == candidate.mediaType) {
        confidence += 0.06;
        reasons.add('jenis sama');
      }
      if (confidence > 0.98) confidence = 0.98;
    }

    if (hardConflict && confidence > uncertainThreshold - 0.01) {
      confidence = uncertainThreshold - 0.01;
    }
    if (confidence < 0) confidence = 0;
    if (confidence > 1) confidence = 1;

    return CatalogCandidateScore(
      candidate: candidate,
      confidence: confidence,
      reasons: List.unmodifiable(reasons),
      hardConflict: hardConflict,
    );
  }

  /// Putuskan pemetaan [source] dari daftar [candidates].
  ///
  /// Gate diperiksa lebih dulu terhadap status dewasa sumber dan
  /// tiap kandidat: kandidat yang terblokir gate tidak ikut dinilai
  /// (judul dewasa tidak bocor lewat alasan/skor), dan sumber yang
  /// terblokir menghentikan seluruh keputusan.
  CatalogMappingDecision resolve(
    CatalogIdentity source,
    List<CatalogIdentity> candidates, {
    required CatalogGateContext gate,
  }) {
    final sourceBlock = gate.blockReasonFor(source.adultStatus);
    if (sourceBlock != null) {
      return CatalogMappingDecision(
        status: CatalogMappingStatus.blocked,
        confidence: 0,
        reasons: const ['terblokir gate profil'],
        blockReason: sourceBlock,
      );
    }

    final allowed = candidates
        .where((c) => gate.allows(c.adultStatus))
        .toList(growable: false);
    // Kandidat terblokir gate tetap dinilai diam-diam untuk satu
    // tujuan: mencegah kandidat aman yang mirip ditayangkan
    // padahal padanan sebenarnya adalah kandidat terblokir itu.
    // Skornya tidak pernah keluar; hanya status tidak-tayang.
    final blockedScores = candidates
        .where((c) => !gate.allows(c.adultStatus))
        .map((c) => score(source, c))
        .where((s) => !s.hardConflict)
        .toList();
    if (allowed.isNotEmpty && blockedScores.isNotEmpty) {
      final bestAllowed = allowed
          .map((c) => score(source, c))
          .fold<double>(0, (m, s) => s.confidence > m ? s.confidence : m);
      final bestBlocked = blockedScores.fold<double>(
        0,
        (m, s) => s.confidence > m ? s.confidence : m,
      );
      if (bestBlocked >= uncertainThreshold &&
          bestBlocked >= bestAllowed - ambiguityMargin) {
        return const CatalogMappingDecision(
          status: CatalogMappingStatus.blocked,
          confidence: 0,
          reasons: ['padanan terdekat terblokir gate profil'],
        );
      }
    }
    if (allowed.isEmpty) {
      return CatalogMappingDecision(
        status: candidates.isEmpty
            ? CatalogMappingStatus.rejected
            : CatalogMappingStatus.blocked,
        confidence: 0,
        reasons: [
          candidates.isEmpty
              ? 'tidak ada kandidat'
              : 'semua kandidat terblokir gate profil',
        ],
        blockReason: candidates.isEmpty
            ? null
            : gate.blockReasonFor(candidates.first.adultStatus),
      );
    }

    final scored = allowed.map((c) => score(source, c)).toList()
      ..sort((a, b) => b.confidence.compareTo(a.confidence));
    final best = scored.first;

    if (best.hardConflict || best.confidence < uncertainThreshold) {
      return CatalogMappingDecision(
        status: CatalogMappingStatus.rejected,
        confidence: best.confidence,
        reasons: best.reasons,
      );
    }
    if (best.confidence < confidentThreshold) {
      return CatalogMappingDecision(
        status: CatalogMappingStatus.uncertain,
        confidence: best.confidence,
        reasons: [...best.reasons, 'bukti belum cukup untuk tayang'],
        candidate: best.candidate,
      );
    }
    if (scored.length > 1) {
      final second = scored[1];
      if (!second.hardConflict &&
          best.confidence - second.confidence < ambiguityMargin) {
        return CatalogMappingDecision(
          status: CatalogMappingStatus.uncertain,
          confidence: best.confidence,
          reasons: [
            ...best.reasons,
            'kandidat lain sama-sama mirip, ambigu',
          ],
          candidate: best.candidate,
        );
      }
    }
    return CatalogMappingDecision(
      status: CatalogMappingStatus.confident,
      confidence: best.confidence,
      reasons: best.reasons,
      candidate: best.candidate,
    );
  }
}
