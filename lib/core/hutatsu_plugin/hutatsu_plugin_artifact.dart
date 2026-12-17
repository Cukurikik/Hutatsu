/// Verifikasi hash SHA-256 artefak plugin terhadap hash
/// manifest. Memakai verifikasi hutatsu_ext_a yang sudah
/// teruji (package:crypto, perbandingan tidak berhenti di
/// beda pertama, artefak kosong ditolak walau hash-nya
/// cocok); tanpa network.
library;

import '../hutatsu_ext_a/hutatsu_ext_a_artifact.dart';

enum HutatsuPluginHashVerdict {
  match,
  mismatch,
  malformedExpected,
  emptyArtifact,
}

bool hutatsuPluginIsSha256(String value) => hutatsuExtAIsSha256(value);

String hutatsuPluginSha256Hex(List<int> bytes) =>
    hutatsuExtASha256Hex(bytes);

HutatsuPluginHashVerdict hutatsuPluginVerifyArtifact({
  required List<int> bytes,
  required String expectedSha256,
}) {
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
