/// Verifikasi artefak plugin ekstensi: cap ukuran SEBELUM hashing,
/// lalu SHA-256 memakai verifikasi hutatsu_ext yang sudah ada.
///
/// Hash cocok hanya membuktikan byte sama dengan manifest, bukan
/// bahwa plugin aman; gate tetap wajib.
library;

import '../hutatsu_ext/hutatsu_ext_artifact.dart';
import 'extension_manifest.dart';

/// Batas ukuran artefak plugin ekstensi (16 MiB).
const int hutatsuExtPluginArtifactMaxBytes = 16 * 1024 * 1024;

/// Hasil verifikasi artefak plugin ekstensi.
enum HutatsuExtPluginHashVerdict {
  match,
  mismatch,
  malformedExpected,
  tooLarge,
}

/// Verifikasi [bytes] terhadap sha256 [manifest]. Artefak melebihi
/// cap ditolak tanpa di-hash sama sekali.
HutatsuExtPluginHashVerdict verifyHutatsuExtPluginArtifact(
  List<int> bytes,
  HutatsuExtPluginManifest manifest,
) {
  if (bytes.length > hutatsuExtPluginArtifactMaxBytes) {
    return HutatsuExtPluginHashVerdict.tooLarge;
  }
  final verdict = verifyHutatsuExtArtifactHash(bytes, manifest.sha256);
  return switch (verdict) {
    HutatsuExtHashVerdict.match => HutatsuExtPluginHashVerdict.match,
    HutatsuExtHashVerdict.mismatch => HutatsuExtPluginHashVerdict.mismatch,
    HutatsuExtHashVerdict.malformedExpected =>
      HutatsuExtPluginHashVerdict.malformedExpected,
  };
}
