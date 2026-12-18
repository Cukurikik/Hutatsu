/// Verifikasi hash SHA-256 artefak plugin terhadap hash
/// manifest. Memakai verifikasi hutatsu_ext_a yang sudah
/// teruji (package:crypto, perbandingan tidak berhenti di
/// beda pertama, artefak kosong ditolak walau hash-nya
/// cocok); tanpa network.
library;

import '../hutatsu_ext_a/hutatsu_ext_a_artifact.dart';

/// Batas ukuran artefak plugin yang wajar: artefak di
/// atas ini ditolak sebelum di-hash, supaya gate tidak
/// bisa dipaksa meng-hash payload raksasa.
const int hutatsuPluginArtifactMaxBytes = 64 * 1024 * 1024;

enum HutatsuPluginHashVerdict {
  match,
  mismatch,
  malformedExpected,
  emptyArtifact,
  tooLarge,

  /// Ada nilai di luar rentang byte 0..255: ditolak,
  /// tidak pernah dilipat modulo 256 oleh hash
  /// (256 tidak boleh terbaca sebagai byte 0).
  invalidBytes,
}

/// True bila semua nilai adalah byte sah 0..255.
bool hutatsuPluginHasValidByteValues(List<int> bytes) =>
    bytes.every((byte) => byte >= 0 && byte <= 255);

bool hutatsuPluginIsSha256(String value) => hutatsuExtAIsSha256(value);

/// Hash SHA-256 hex; melempar [ArgumentError] bila ada
/// nilai di luar rentang byte 0..255.
String hutatsuPluginSha256Hex(List<int> bytes) {
  if (!hutatsuPluginHasValidByteValues(bytes)) {
    // Tanpa nilai bytes di pesan: artefak bisa besar
    // dan tidak boleh bocor ke log lewat error.
    throw ArgumentError('nilai artefak wajib byte 0..255');
  }
  return hutatsuExtASha256Hex(bytes);
}

HutatsuPluginHashVerdict hutatsuPluginVerifyArtifact({
  required List<int> bytes,
  required String expectedSha256,
}) {
  if (bytes.length > hutatsuPluginArtifactMaxBytes) {
    return HutatsuPluginHashVerdict.tooLarge;
  }
  if (!hutatsuPluginHasValidByteValues(bytes)) {
    return HutatsuPluginHashVerdict.invalidBytes;
  }
  return switch (
      hutatsuExtAVerifyArtifact(bytes: bytes, expectedSha256: expectedSha256)) {
    HutatsuExtAHashVerdict.match => HutatsuPluginHashVerdict.match,
    HutatsuExtAHashVerdict.mismatch => HutatsuPluginHashVerdict.mismatch,
    HutatsuExtAHashVerdict.malformedExpected =>
      HutatsuPluginHashVerdict.malformedExpected,
    HutatsuExtAHashVerdict.emptyArtifact =>
      HutatsuPluginHashVerdict.emptyArtifact,
  };
}
