import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../core/hutatsu_plugin/hutatsu_plugin.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../l10n/app_localizations.dart';
import 'managed_extensions_offline_status.dart';
import 'managed_extensions_tv_screen.dart';

/// Batas sumber yang wiring terima dari seam katalog.
/// Lebih dari ini keadaan host dianggap rusak dan
/// katalog ditutup jujur, bukan dirender tak terbatas.
const int managedExtensionsTvMaxSources = 512;

/// Snapshot katalog terkelola dari host (index resmi +
/// install manager). Layar TV hanya membaca snapshot
/// ini; ia tidak pernah mengambil index, mengunduh,
/// atau memasang sendiri.
class ManagedExtensionsTvCatalogSnapshot {
  const ManagedExtensionsTvCatalogSnapshot({
    this.sources = const [],
    this.statuses = const {},
    this.permissionsBySourceId = const {},
    this.indexState = ManagedExtensionsTvIndexState.notPublished,
    this.offlineStatus = ManagedExtensionsOfflineStatus.unknown,
    this.onRetryIndex,
    this.onInstallCommunity,
    this.onToggleEnabled,
  });

  /// Keadaan produksi sebelum index terbit: kosong
  /// jujur, tanpa daftar karangan dan tanpa callback.
  static const empty = ManagedExtensionsTvCatalogSnapshot();

  final List<HutatsuPluginExtCatalogPlanSource> sources;
  final Map<String, ManagedExtensionTvStatus> statuses;

  /// Id absen = izin belum diketahui (detail memblokir
  /// pasang komunitas, fail-closed).
  final Map<String, Set<HutatsuPluginCapability>>
      permissionsBySourceId;
  final ManagedExtensionsTvIndexState indexState;

  /// Status rantai offline index dari seam fetch:
  /// asal katalog, kegagalan, umur, backoff,
  /// karantina. Disanitasi fail-closed di bawah.
  final ManagedExtensionsOfflineStatus offlineStatus;

  /// Retry manual rantai index milik seam fetch.
  final void Function()? onRetryIndex;

  /// Callback pasang manual komunitas milik install
  /// manager. Wiring hanya meneruskan; lapisan install
  /// wajib mengulang gate/hash/tanda tangan. Resmi
  /// tidak pernah sampai ke callback ini dari layar.
  final void Function(HutatsuPluginExtCatalogPlanSource source)?
      onInstallCommunity;
  final void Function(
    HutatsuPluginExtCatalogPlanSource source,
    bool enable,
  )? onToggleEnabled;
}

/// Seam sumber katalog TV: ronde index/install manager
/// mendaftarkan implementasi ini di DI. Belum ada yang
/// terdaftar berarti index belum terbit — katalog
/// kosong jujur, bukan daftar karangan.
abstract interface class ManagedExtensionsTvCatalogSource {
  ManagedExtensionsTvCatalogSnapshot snapshot();
}

/// Sanitasi snapshot host sebelum sampai layar,
/// fail-closed:
/// - index belum terbit: sumber/callback apa pun yang
///   diklaim seam dibuang (belum terbit = tidak ada
///   daftar dan tidak ada pemasangan);
/// - offline: katalog terakhir boleh tampil, tetapi
///   callback pasang baru dicabut (pemasangan dijeda,
///   sesuai banner layar); toggle lokal tetap boleh;
/// - id ganda dibuang seluruhnya (anti penyamaran
///   resmi), status/izin untuk id tak dikenal dibuang;
/// - melebihi cap: katalog ditutup sebagai belum
///   terbit, bukan dipotong diam-diam.
ManagedExtensionsTvCatalogSnapshot
    sanitizeManagedExtensionsTvSnapshot(
  ManagedExtensionsTvCatalogSnapshot raw, {
  DateTime? now,
}) {
  if (raw.indexState ==
          ManagedExtensionsTvIndexState.notPublished ||
      raw.sources.length > managedExtensionsTvMaxSources) {
    return ManagedExtensionsTvCatalogSnapshot.empty;
  }
  final status = _sanitizeOfflineStatus(raw, now ?? DateTime.now());
  // Semua lapis rantai gagal: klaim katalog apa pun
  // dari seam dibuang — tidak ada daftar karangan,
  // hanya status gagal jujur + retry.
  final allFailed = status.allFailed;
  final counts = <String, int>{};
  for (final source in raw.sources) {
    counts[source.id] = (counts[source.id] ?? 0) + 1;
  }
  final sources = allFailed
      ? const <HutatsuPluginExtCatalogPlanSource>[]
      : [
          for (final source in raw.sources)
            if (counts[source.id] == 1 &&
                  source.id.isNotEmpty &&
                  source.label.isNotEmpty)
                source,
        ];
  final ids = {for (final source in sources) source.id};
  // Asal cache/bawaan berarti offline walau seam
  // mengaku ready: pemasangan baru dijeda.
  final offline =
      raw.indexState == ManagedExtensionsTvIndexState.offline ||
      status.provenance == ManagedExtIndexProvenance.cache ||
      status.provenance == ManagedExtIndexProvenance.bundled ||
      allFailed;
  return ManagedExtensionsTvCatalogSnapshot(
    sources: sources,
    statuses: {
      for (final entry in raw.statuses.entries)
        if (ids.contains(entry.key)) entry.key: entry.value,
    },
    permissionsBySourceId: {
      for (final entry in raw.permissionsBySourceId.entries)
        if (ids.contains(entry.key)) entry.key: entry.value,
    },
    indexState: offline
        ? ManagedExtensionsTvIndexState.offline
        : raw.indexState,
    offlineStatus: status,
    onRetryIndex: raw.onRetryIndex,
    onInstallCommunity: offline ? null : raw.onInstallCommunity,
    onToggleEnabled: raw.onToggleEnabled,
  );
}

/// Sanitasi status offline fail-closed:
/// - hitungan karantina negatif ditutup ke nol;
/// - retryAt lebih dari 7 hari ke depan (cap
///   Retry-After rantai offline) dipotong ke cap,
///   bukan dipercaya membabi buta;
/// - katalog live yang mengaku gagal total
///   (provenance none + failure) tetap gagal total;
///   live + failure = kegagalan refresh terakhir,
///   katalog live tetap tampil dengan statusnya.
ManagedExtensionsOfflineStatus _sanitizeOfflineStatus(
  ManagedExtensionsTvCatalogSnapshot raw,
  DateTime now,
) {
  final status = raw.offlineStatus;
  var retryAt = status.retryAt;
  final cap = now.add(const Duration(days: 7));
  if (retryAt != null && retryAt.isAfter(cap)) retryAt = cap;
  // Klaim live di bawah keadaan offline kontradiktif:
  // asal tidak dipercaya, bukan dikarang jadi cache.
  final provenance =
      raw.indexState == ManagedExtensionsTvIndexState.offline &&
              status.isLive
          ? ManagedExtIndexProvenance.none
          : status.provenance;
  return ManagedExtensionsOfflineStatus(
    provenance: provenance,
    failure: status.failure,
    indexGeneratedAt: status.indexGeneratedAt,
    retryAt: retryAt,
    loading: status.loading,
    quarantinedCount:
        status.quarantinedCount < 0 ? 0 : status.quarantinedCount,
  );
}

/// Snapshot hidup dari seam terdaftar. Seam belum
/// terdaftar atau melempar = kosong jujur belum
/// terbit (fail-closed), tidak pernah mengarang.
ManagedExtensionsTvCatalogSnapshot
    managedExtensionsTvCatalogSnapshot() {
  if (!sl.isRegistered<ManagedExtensionsTvCatalogSource>()) {
    return ManagedExtensionsTvCatalogSnapshot.empty;
  }
  try {
    return sanitizeManagedExtensionsTvSnapshot(
      sl<ManagedExtensionsTvCatalogSource>().snapshot(),
    );
  } catch (_) {
    return ManagedExtensionsTvCatalogSnapshot.empty;
  }
}

/// Gerbang hidup layar Ekstensi Terkelola TV dari store
/// nyata. Store belum terdaftar = tertutup (fail-closed),
/// bukan terbuka. Dibaca ulang tiap build dan tiap aksi
/// Select lewat `gateReader`.
ManagedExtensionsTvGate managedExtensionsTvGate() {
  final profileStore = sl.isRegistered<ViewerProfileStore>()
      ? sl<ViewerProfileStore>()
      : null;
  final prefs =
      sl.isRegistered<PlaybackPrefs>() ? sl<PlaybackPrefs>() : null;
  return ManagedExtensionsTvGate(
    identityLoaded: profileStore?.isLoadedForCurrentUser ?? false,
    // Tanpa store profil, anggap Anak: tertutup.
    isKids: profileStore?.activeProfile.isKids ?? true,
    incognito: IncognitoMode.on,
    adultToggle: prefs?.nsfwSources ?? false,
  );
}

/// Subtitle baris hub Providers TV. Gerbang tertutup
/// tidak membocorkan jumlah/keadaan katalog; gerbang
/// terbuka menyatakan keadaan index jujur.
String managedExtensionsTvHubSubtitle(
  AppLocalizations l10n,
  ManagedExtensionsTvGate gate,
  ManagedExtensionsTvCatalogSnapshot snapshot,
) {
  if (!gate.isOpen) return l10n.managedExtBlocked;
  return switch (snapshot.indexState) {
    ManagedExtensionsTvIndexState.notPublished =>
      l10n.managedExtNotPublished,
    ManagedExtensionsTvIndexState.offline =>
      snapshot.offlineStatus.allFailed
          ? l10n.managedExtIndexAllFailed
          : switch (snapshot.offlineStatus.provenance) {
              ManagedExtIndexProvenance.cache =>
                l10n.managedExtIndexCache,
              ManagedExtIndexProvenance.bundled =>
                l10n.managedExtIndexBundled,
              _ => l10n.managedExtOffline,
            },
    // Hitungan hanya sumber yang boleh tampil: 18+
    // tanpa toggle tidak bocor lewat angka hub.
    ManagedExtensionsTvIndexState.ready => () {
        final visible = snapshot.sources
            .where((s) => !s.nsfw || gate.adultToggle)
            .length;
        return visible == 0
            ? l10n.managedExtEmpty
            : l10n.managedExtHubCount(visible);
      }(),
  };
}

/// Route produksi: katalog dari seam terdaftar
/// (kosong jujur "index belum diterbitkan" sampai
/// ronde index/install manager mendaftarkannya),
/// gerbang hidup dari store nyata.
Route<void> managedExtensionsTvRoute() {
  return MaterialPageRoute<void>(
    builder: (_) {
      final snapshot = managedExtensionsTvCatalogSnapshot();
      return ManagedExtensionsTvScreen(
        sources: snapshot.sources,
        statuses: snapshot.statuses,
        permissionsBySourceId: snapshot.permissionsBySourceId,
        gate: managedExtensionsTvGate(),
        gateReader: managedExtensionsTvGate,
        indexState: snapshot.indexState,
        offlineStatus: snapshot.offlineStatus,
        onRetryIndex: snapshot.onRetryIndex,
        onInstallCommunity: snapshot.onInstallCommunity,
        onToggleEnabled: snapshot.onToggleEnabled,
      );
    },
  );
}
