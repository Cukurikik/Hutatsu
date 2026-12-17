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
}

bool hutatsuPluginIsSha256(String value) => hutatsuExtAIsSha256(value);

String hutatsuPluginSha256Hex(List<int> bytes) =>
    hutatsuExtASha256Hex(bytes);

HutatsuPluginHashVerdict hutatsuPluginVerifyArtifact({
  required List<int> bytes,
  required String expectedSha256,
}) {
  if (bytes.length > hutatsuPluginArtifactMaxBytes) {
    return HutatsuPluginHashVerdict.tooLarge;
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
