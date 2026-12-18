/// Verifikasi SHA-256 artefak ekstensi klaster B terhadap
/// hash di index. Memakai package:crypto yang sudah ada;
/// tanpa dependensi baru, tanpa network.
library;

import 'package:crypto/crypto.dart';

enum HutatsuExtBHashVerdict { match, mismatch, malformedExpected, emptyArtifact }

final RegExp hutatsuExtBSha256Pattern = RegExp(r'^[0-9a-f]{64}$');

bool hutatsuExtBIsSha256(String value) =>
    hutatsuExtBSha256Pattern.hasMatch(value);

String hutatsuExtBSha256Hex(List<int> bytes) =>
    sha256.convert(bytes).toString();

HutatsuExtBHashVerdict hutatsuExtBVerifyArtifact({
  required List<int> bytes,
  required String expectedSha256,
}) {
  if (!hutatsuExtBIsSha256(expectedSha256)) {
    return HutatsuExtBHashVerdict.malformedExpected;
  }
  // Artefak kosong ditolak walau hash-nya cocok dengan
  // hash string kosong: tidak ada ekstensi 0 byte yang sah.
  if (bytes.isEmpty) return HutatsuExtBHashVerdict.emptyArtifact;
  final actual = hutatsuExtBSha256Hex(bytes);
  // Perbandingan tidak berhenti di beda pertama.
  var diff = 0;
  for (var i = 0; i < actual.length; i++) {
    diff |= actual.codeUnitAt(i) ^ expectedSha256.codeUnitAt(i);
  }
  return diff == 0
      ? HutatsuExtBHashVerdict.match
      : HutatsuExtBHashVerdict.mismatch;
}
