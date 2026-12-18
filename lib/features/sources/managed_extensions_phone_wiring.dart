import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import 'managed_extensions_phone_screen.dart';
import 'managed_extensions_tv_screen.dart';
import 'managed_extensions_tv_wiring.dart';

/// Wiring katalog Ekstensi Terkelola phone.
///
/// Snapshot, seam sumber katalog, sanitasi fail-closed,
/// dan gerbang hidup dipakai bersama dengan TV
/// ([ManagedExtensionsTvCatalogSnapshot],
/// [sanitizeManagedExtensionsTvSnapshot],
/// [managedExtensionsTvGate]) supaya phone dan TV tidak
/// pernah berbeda cerita soal asal katalog, keadaan
/// offline, atau klaim yang dibuang. Ronde fetch/cache
/// dan executor mendaftarkan seam yang sama; permukaan
/// phone ini hanya membaca snapshot tersanitasi.
///
/// Caveat merge jujur: katalog phone box1 belum ada di
/// branch ini, jadi layar phone ini adalah permukaan
/// siap wiring di features/sources yang terhubung ke
/// hub Providers phone produksi lewat route di bawah;
/// saat merge menyatukan katalog box1, satu permukaan
/// phone harus dipilih dan suite penuh diulang.
ManagedExtensionsTvCatalogSnapshot
    sanitizeManagedExtensionsPhoneSnapshot(
  ManagedExtensionsTvCatalogSnapshot raw, {
  DateTime? now,
}) =>
    sanitizeManagedExtensionsTvSnapshot(raw, now: now);

/// Snapshot hidup untuk phone dari seam terdaftar yang
/// sama dengan TV. Seam belum terdaftar/melempar =
/// kosong jujur belum terbit (fail-closed).
ManagedExtensionsTvCatalogSnapshot
    managedExtensionsPhoneCatalogSnapshot() =>
        managedExtensionsTvCatalogSnapshot();

/// Gerbang hidup phone dari store nyata yang sama
/// dengan TV; store belum terdaftar = tertutup.
ManagedExtensionsTvGate managedExtensionsPhoneGate() =>
    managedExtensionsTvGate();

/// Subtitle baris hub Providers phone. Gerbang tertutup
/// tidak membocorkan jumlah/asal/karantina katalog;
/// gerbang terbuka menyatakan keadaan index jujur
/// (cache/bawaan/semua-gagal), sama seperti hub TV.
String managedExtensionsPhoneHubSubtitle(
  AppLocalizations l10n,
  ManagedExtensionsTvGate gate,
  ManagedExtensionsTvCatalogSnapshot snapshot,
) =>
    managedExtensionsTvHubSubtitle(l10n, gate, snapshot);

/// Route produksi phone: katalog dari seam terdaftar
/// (kosong jujur "index belum diterbitkan" sampai
/// ronde fetch/index mendaftarkannya), gerbang hidup
/// dari store nyata, retry/pasang diteruskan apa
/// adanya dari snapshot tersanitasi.
Route<void> managedExtensionsPhoneRoute() {
  return MaterialPageRoute<void>(
    builder: (_) {
      final snapshot = managedExtensionsPhoneCatalogSnapshot();
      return ManagedExtensionsPhoneScreen(
        sources: snapshot.sources,
        statuses: snapshot.statuses,
        permissionsBySourceId: snapshot.permissionsBySourceId,
        gate: managedExtensionsPhoneGate(),
        gateReader: managedExtensionsPhoneGate,
        indexState: snapshot.indexState,
        offlineStatus: snapshot.offlineStatus,
        onRetryIndex: snapshot.onRetryIndex,
        onInstallCommunity: snapshot.onInstallCommunity,
        onToggleEnabled: snapshot.onToggleEnabled,
      );
    },
  );
}
