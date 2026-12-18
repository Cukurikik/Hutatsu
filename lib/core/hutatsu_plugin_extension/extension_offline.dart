/// Ketahanan offline index Ekstensi Terkelola (R2.4).
///
/// Rantai sumber: origin utama -> cermin cadangan -> cache index
/// terakhir bagus -> index bawaan aplikasi. SETIAP kandidat,
/// termasuk cache dan bawaan, diverifikasi ulang tanda tangan
/// Ed25519 + pin kunci (R2.2) sebelum dipercaya; kandidat rusak/
/// basi/tidak tepercaya tidak pernah menimpa cache terakhir bagus.
/// Index jaringan yang lebih tua dari cache ditolak (anti
/// rollback), begitu pula index segenerasi sama tetapi isi beda.
/// Bila semua gagal hasilnya jujur kosong + status kegagalan untuk
/// UI, bukan daftar karangan. Nol kredensial di modul ini; fetch
/// dan penyimpanan cache diinjeksi pemanggil.
library;

import 'extension_package_resolver.dart';
import 'extension_signed_index.dart';

typedef HutatsuExtIndexFetcher = Future<String> Function(Uri url);
typedef HutatsuExtIndexCacheRead = Future<String?> Function(
    HutatsuExtPackageChannel channel);
typedef HutatsuExtIndexCacheWrite = Future<void> Function(
    HutatsuExtPackageChannel channel, String indexText);

enum HutatsuExtIndexSource { primary, mirror, cache, bundled, none }

enum HutatsuExtIndexFailure {
  network,
  invalidIndex,
  rollback,
  staleOrInvalidCache,
  noSource,
}

class HutatsuExtIndexStatus {
  const HutatsuExtIndexStatus({
    required this.source,
    required this.generatedAt,
    required this.entryCount,
    required this.failure,
    required this.nextRetryDelay,
  });

  final HutatsuExtIndexSource source;
  final DateTime? generatedAt;
  final int entryCount;

  /// Kegagalan terakhir yang membuat hasil terdegradasi; null bila
  /// index segar dari jaringan.
  final HutatsuExtIndexFailure? failure;

  /// Saran jeda retry latar; null bila tidak perlu retry.
  final Duration? nextRetryDelay;

  bool get degraded => source != HutatsuExtIndexSource.primary &&
      source != HutatsuExtIndexSource.mirror;
}

class HutatsuExtIndexResult {
  const HutatsuExtIndexResult({required this.index, required this.status});

  /// Null hanya bila tidak ada sumber sah sama sekali.
  final HutatsuExtSignedIndex? index;
  final HutatsuExtIndexStatus status;
}

class HutatsuExtOfflineIndex {
  HutatsuExtOfflineIndex({
    required HutatsuExtPackageResolver primary,
    List<HutatsuExtPackageResolver> mirrors = const [],
    String? bundledIndexText,
    required List<int> expectedPublicKey,
    required String expectedKeyId,
    required HutatsuExtIndexFetcher fetcher,
    required HutatsuExtIndexCacheRead readCache,
    required HutatsuExtIndexCacheWrite writeCache,
    DateTime Function()? clock,
  })  : _primary = primary,
        _mirrors = List.unmodifiable(_validateMirrors(primary, mirrors)),
        _bundledIndexText = bundledIndexText,
        _expectedPublicKey = List.unmodifiable(expectedPublicKey),
        _expectedKeyId = expectedKeyId,
        _fetcher = fetcher,
        _readCache = readCache,
        _writeCache = writeCache,
        _clock = clock ?? DateTime.now {
    if (expectedPublicKey.length != 32) {
      throw ArgumentError('pin kunci publik harus 32 byte');
    }
  }

  static const int maxMirrors = 4;

  final HutatsuExtPackageResolver _primary;
  final List<HutatsuExtPackageResolver> _mirrors;
  final String? _bundledIndexText;
  final List<int> _expectedPublicKey;
  final String _expectedKeyId;
  final HutatsuExtIndexFetcher _fetcher;
  final HutatsuExtIndexCacheRead _readCache;
  final HutatsuExtIndexCacheWrite _writeCache;
  final DateTime Function() _clock;

  static List<HutatsuExtPackageResolver> _validateMirrors(
    HutatsuExtPackageResolver primary,
    List<HutatsuExtPackageResolver> mirrors,
  ) {
    if (mirrors.length > maxMirrors) {
      throw ArgumentError('cermin cadangan maks $maxMirrors');
    }
    final seen = <String>{primary.indexUrl(HutatsuExtPackageChannel.official).host};
    for (final mirror in mirrors) {
      final host = mirror.indexUrl(HutatsuExtPackageChannel.official).host;
      if (!seen.add(host)) {
        throw ArgumentError('cermin duplikat/utama: $host');
      }
    }
    return mirrors;
  }

  /// Backoff retry latar: 1 menit berlipat, cap 6 jam.
  /// [retryAfter] dari server dihormati sampai cap 7 hari.
  static Duration retryDelay(int attempt, {Duration? retryAfter}) {
    if (retryAfter != null && retryAfter > Duration.zero) {
      const cap = Duration(days: 7);
      return retryAfter > cap ? cap : retryAfter;
    }
    final shift = attempt < 0 ? 0 : (attempt > 9 ? 9 : attempt);
    final minutes = 1 << shift;
    const capMinutes = 6 * 60;
    return Duration(minutes: minutes > capMinutes ? capMinutes : minutes);
  }

  HutatsuExtSignedIndex? _verify(
    String? text,
    HutatsuExtPackageChannel channel,
    DateTime now,
  ) {
    if (text == null || text.isEmpty) return null;
    try {
      return parseHutatsuExtSignedIndex(
        text,
        expectedPublicKey: _expectedPublicKey,
        expectedKeyId: _expectedKeyId,
        expectedChannel: channel,
        now: now,
      );
    } on HutatsuExtSignedIndexException {
      return null;
    }
  }

  static bool _sameEntries(
    HutatsuExtSignedIndex a,
    HutatsuExtSignedIndex b,
  ) {
    if (a.entries.length != b.entries.length) return false;
    for (var i = 0; i < a.entries.length; i++) {
      final x = a.entries[i];
      final y = b.entries[i];
      if (x.key != y.key || x.sha256 != y.sha256 || x.size != y.size) {
        return false;
      }
    }
    return true;
  }

  Future<HutatsuExtIndexResult> load(
    HutatsuExtPackageChannel channel, {
    bool allowNetwork = true,
    int retryAttempt = 0,
  }) async {
    final now = _clock().toUtc();
    String? cacheText;
    try {
      cacheText = await _readCache(channel);
    } catch (_) {
      cacheText = null;
    }
    final cached = _verify(cacheText, channel, now);
    HutatsuExtIndexFailure? failure =
        cacheText != null && cached == null
            ? HutatsuExtIndexFailure.staleOrInvalidCache
            : null;

    if (allowNetwork) {
      final sources = <(HutatsuExtIndexSource, HutatsuExtPackageResolver)>[
        (HutatsuExtIndexSource.primary, _primary),
        for (final mirror in _mirrors)
          (HutatsuExtIndexSource.mirror, mirror),
      ];
      for (final (source, resolver) in sources) {
        String text;
        try {
          text = await _fetcher(resolver.indexUrl(channel));
        } catch (_) {
          failure = HutatsuExtIndexFailure.network;
          continue;
        }
        final candidate = _verify(text, channel, now);
        if (candidate == null) {
          failure = HutatsuExtIndexFailure.invalidIndex;
          continue;
        }
        if (cached != null &&
            (candidate.generatedAt.isBefore(cached.generatedAt) ||
                (candidate.generatedAt.isAtSameMomentAs(cached.generatedAt) &&
                    !_sameEntries(candidate, cached)))) {
          failure = HutatsuExtIndexFailure.rollback;
          continue;
        }
        if (cached == null ||
            candidate.generatedAt.isAfter(cached.generatedAt)) {
          try {
            await _writeCache(channel, text);
          } catch (_) {
            // Cache gagal ditulis tidak membatalkan index sah;
            // hasil tetap segar, retry berikutnya menulis lagi.
          }
        }
        return HutatsuExtIndexResult(
          index: candidate,
          status: HutatsuExtIndexStatus(
            source: source,
            generatedAt: candidate.generatedAt,
            entryCount: candidate.entries.length,
            failure: null,
            nextRetryDelay: null,
          ),
        );
      }
    }

    final bundledEarly = _verify(_bundledIndexText, channel, now);
    if (cached != null &&
        bundledEarly != null &&
        bundledEarly.generatedAt.isAfter(cached.generatedAt)) {
      return HutatsuExtIndexResult(
        index: bundledEarly,
        status: HutatsuExtIndexStatus(
          source: HutatsuExtIndexSource.bundled,
          generatedAt: bundledEarly.generatedAt,
          entryCount: bundledEarly.entries.length,
          failure: failure ?? HutatsuExtIndexFailure.network,
          nextRetryDelay: retryDelay(retryAttempt),
        ),
      );
    }
    if (cached != null) {
      return HutatsuExtIndexResult(
        index: cached,
        status: HutatsuExtIndexStatus(
          source: HutatsuExtIndexSource.cache,
          generatedAt: cached.generatedAt,
          entryCount: cached.entries.length,
          failure: failure ?? HutatsuExtIndexFailure.network,
          nextRetryDelay: retryDelay(retryAttempt),
        ),
      );
    }

    final bundled = _verify(_bundledIndexText, channel, now);
    if (bundled != null) {
      return HutatsuExtIndexResult(
        index: bundled,
        status: HutatsuExtIndexStatus(
          source: HutatsuExtIndexSource.bundled,
          generatedAt: bundled.generatedAt,
          entryCount: bundled.entries.length,
          failure: failure ?? HutatsuExtIndexFailure.network,
          nextRetryDelay: retryDelay(retryAttempt),
        ),
      );
    }

    return HutatsuExtIndexResult(
      index: null,
      status: HutatsuExtIndexStatus(
        source: HutatsuExtIndexSource.none,
        generatedAt: null,
        entryCount: 0,
        failure: failure ?? HutatsuExtIndexFailure.noSource,
        nextRetryDelay: retryDelay(retryAttempt),
      ),
    );
  }

  /// Entri yang boleh tampil: identitas belum termuat/Kids/
  /// incognito = kosong total; nsfw hanya dengan toggle 18+.
  static List<HutatsuExtSignedEntry> visibleEntries(
    HutatsuExtSignedIndex index, {
    required bool identityLoaded,
    required bool kidsProfile,
    required bool incognito,
    required bool adultToggleOn,
  }) {
    if (!identityLoaded || kidsProfile || incognito) return const [];
    return List.unmodifiable(
      index.entries.where((entry) => !entry.nsfw || adultToggleOn),
    );
  }
}
