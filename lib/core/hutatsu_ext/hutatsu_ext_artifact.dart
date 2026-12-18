/// Verifikasi hash artefak ekstensi resmi terhadap index.
///
/// Memakai `package:crypto` yang sudah jadi dependensi langsung di
/// pubspec — tidak ada dependensi baru (build offline). Hash yang cocok
/// hanya membuktikan byte artefak sama dengan yang dinyatakan index,
/// bukan bahwa ekstensinya aman; gate pasang/aktifkan tetap wajib.
library;

import 'package:crypto/crypto.dart';

/// Hasil verifikasi hash artefak.
enum HutatsuExtHashVerdict {
  /// SHA-256 byte artefak sama persis dengan index.
  match,

  /// Hash terbaca tetapi tidak sama — artefak ditolak.
  mismatch,

  /// Hash dari index rusak formatnya — artefak ditolak (fail-closed),
  /// tidak pernah dianggap cocok.
  malformedExpected,
}

final RegExp _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');

/// SHA-256 [bytes] sebagai 64 hex huruf kecil.
String hutatsuExtSha256Hex(List<int> bytes) =>
    sha256.convert(bytes).toString();

/// Bandingkan SHA-256 [bytes] dengan [expectedSha256] dari index.
///
/// Perbandingan tidak keluar lebih awal pada beda pertama, dan hash
/// harapan yang rusak formatnya menghasilkan
/// [HutatsuExtHashVerdict.malformedExpected], bukan pengecualian.
HutatsuExtHashVerdict verifyHutatsuExtArtifactHash(
  List<int> bytes,
  String expectedSha256,
) {
  if (!_sha256Pattern.hasMatch(expectedSha256)) {
    return HutatsuExtHashVerdict.malformedExpected;
  }
  final actual = hutatsuExtSha256Hex(bytes);
  var diff = 0;
  for (var i = 0; i < actual.length; i++) {
    diff |= actual.codeUnitAt(i) ^ expectedSha256.codeUnitAt(i);
  }
  return diff == 0
      ? HutatsuExtHashVerdict.match
      : HutatsuExtHashVerdict.mismatch;
}
