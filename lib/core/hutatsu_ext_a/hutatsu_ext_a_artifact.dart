/// Verifikasi SHA-256 artefak ekstensi klaster A terhadap
/// hash di index. Memakai package:crypto yang sudah ada;
/// tanpa dependensi baru, tanpa network.
library;

import 'package:crypto/crypto.dart';

enum HutatsuExtAHashVerdict { match, mismatch, malformedExpected, emptyArtifact }

final RegExp hutatsuExtASha256Pattern = RegExp(r'^[0-9a-f]{64}$');

bool hutatsuExtAIsSha256(String value) =>
    hutatsuExtASha256Pattern.hasMatch(value);

String hutatsuExtASha256Hex(List<int> bytes) =>
    sha256.convert(bytes).toString();

HutatsuExtAHashVerdict hutatsuExtAVerifyArtifact({
  required List<int> bytes,
  required String expectedSha256,
}) {
  if (!hutatsuExtAIsSha256(expectedSha256)) {
    return HutatsuExtAHashVerdict.malformedExpected;
  }
  // Artefak kosong ditolak walau hash-nya cocok dengan
  // hash string kosong: tidak ada ekstensi 0 byte yang sah.
  if (bytes.isEmpty) return HutatsuExtAHashVerdict.emptyArtifact;
  final actual = hutatsuExtASha256Hex(bytes);
  // Perbandingan tidak berhenti di beda pertama.
  var diff = 0;
  for (var i = 0; i < actual.length; i++) {
    diff |= actual.codeUnitAt(i) ^ expectedSha256.codeUnitAt(i);
  }
  return diff == 0
      ? HutatsuExtAHashVerdict.match
      : HutatsuExtAHashVerdict.mismatch;
}
