/// Label kepercayaan katalog Ekstensi (UR9): resmi vs
/// komunitas belum terverifikasi, terbaca sekilas.
///
/// Murni tanpa Flutter supaya keputusan label/progres/
/// changelog teruji tanpa graf widget. Fail-closed:
/// kepercayaan yang tidak terbukti resmi selalu tampil
/// sebagai belum terverifikasi — tidak ada jalur yang
/// menaikkan komunitas menjadi resmi dari UI.
library;

import '../../core/repository/repo_lifecycle.dart';

enum CatalogTrust { official, communityUnverified }

/// Hanya [official] yang terbukti `true` menjadi resmi;
/// `null`/tidak diketahui jatuh ke belum terverifikasi.
CatalogTrust catalogTrustFor({required bool? official}) =>
    official == true
    ? CatalogTrust.official
    : CatalogTrust.communityUnverified;

extension CatalogTrustLabel on CatalogTrust {
  /// Teks chip pendek sekilas pandang.
  String get chipLabel => switch (this) {
    CatalogTrust.official => 'RESMI',
    CatalogTrust.communityUnverified => 'BELUM TERVERIFIKASI',
  };

  /// Label aksesibilitas penuh (chip pendek saja tidak
  /// cukup untuk pembaca layar).
  String get semanticLabel => switch (this) {
    CatalogTrust.official =>
      'Resmi, dikelola otomatis oleh Hutatsu',
    CatalogTrust.communityUnverified =>
      'Komunitas, belum terverifikasi oleh Hutatsu',
  };

  /// True bila chip wajib memakai warna peringatan,
  /// bukan warna sukses.
  bool get isWarning => this != CatalogTrust.official;
}

/// Keadaan progres pemasangan satu entri katalog.
///
/// Pemasang tidak melaporkan persen, jadi progres selalu
/// tak tentu (indeterminate) — UI tidak boleh mengarang
/// angka persen.
class CatalogInstallProgress {
  const CatalogInstallProgress({
    required this.showBar,
    required this.label,
  });

  final bool showBar;
  final String label;
}

CatalogInstallProgress catalogInstallProgress({
  required bool installing,
  required bool installed,
}) {
  final stage = extensionInstallStage(
    installed: installed,
    installing: installing,
  );
  return switch (stage) {
    ExtensionInstallStage.installing => const CatalogInstallProgress(
      showBar: true,
      label: 'Memasang…',
    ),
    ExtensionInstallStage.installedEnabled ||
    ExtensionInstallStage.installedDisabled ||
    ExtensionInstallStage.installedSwitchUnknown ||
    ExtensionInstallStage.updateAvailable => const CatalogInstallProgress(
      showBar: false,
      label: 'Terpasang',
    ),
    _ => const CatalogInstallProgress(showBar: false, label: 'Pasang'),
  };
}

/// Batas baris changelog yang dirender di sheet: teks
/// dari manifest/repo adalah data tak tepercaya, sheet
/// tidak boleh jadi dinding teks tanpa batas.
const int catalogChangelogMaxLines = 20;
const int catalogChangelogMaxLineLength = 200;

/// Baris sheet detail & catatan perubahan satu entri.
///
/// Manifest plugin ketat saat ini tidak punya field
/// changelog (field tak dikenal ditolak parser), jadi
/// tanpa [changelog] sheet menyatakan ketiadaannya
/// dengan jujur — tidak mengarang catatan rilis.
/// Baris kosong dibuang, jumlah/panjang baris dibatasi.
List<String> catalogChangelogLines({
  required String version,
  String? author,
  required String minAppVersion,
  required bool nsfw,
  required List<String> capabilityLabels,
  String? changelog,
}) {
  final lines = <String>[
    'Versi $version'
        '${author == null || author.trim().isEmpty ? '' : ' · ${author.trim()}'}'
        '${nsfw ? ' · 18+' : ''}',
    'Butuh Hutatsu minimal $minAppVersion',
    if (capabilityLabels.isNotEmpty)
      'Kemampuan: ${capabilityLabels.join(', ')}',
  ];
  final raw = changelog?.trim() ?? '';
  if (raw.isEmpty) {
    lines.add(
      'Catatan perubahan tidak disediakan sumber '
      'ekstensi ini.',
    );
    return lines;
  }
  lines.add('Catatan perubahan:');
  var added = 0;
  for (final line in raw.split('\n')) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) continue;
    if (added >= catalogChangelogMaxLines) {
      lines.add('… (catatan dipotong)');
      break;
    }
    lines.add(
      trimmed.length > catalogChangelogMaxLineLength
          ? '${trimmed.substring(0, catalogChangelogMaxLineLength)}…'
          : trimmed,
    );
    added++;
  }
  return lines;
}
