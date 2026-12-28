import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Gerbang WORKFLOW-INDEX (25 Des 2026): publish index plugin
/// resmi ke R2 gagal SignatureDoesNotMatch (run 50803858072,
/// 21 Des 2026) karena aws-cli runner tanpa region auto,
/// checksum when_required, dan transfer client classic.
/// Pin disjoint dari ci_hardening_gate_test (AY83): file ini
/// hanya memin kontrak publish R2 + gerbang dry-run dispatch.
void main() {
  final text = File('.github/workflows/'
          'official-plugin-index-republish.yml')
      .readAsStringSync();

  test('dispatch polos dry-run, publish hanya schedule/execute', () {
    expect(text, contains('execute:'));
    expect(text, contains('default: false'));
    expect(
      "github.event_name == 'schedule' || inputs.execute"
          .allMatches(text)
          .length,
      greaterThanOrEqualTo(4),
      reason: 'publish/verify-live/upload/commit wajib tergerbang',
    );
  });

  test('aws-cli R2: region auto + checksum when_required', () {
    expect(text, contains('AWS_DEFAULT_REGION: auto'));
    expect(
        text,
        contains(
            'AWS_REQUEST_CHECKSUM_CALCULATION: when_required'));
    expect(
        text,
        contains(
            'AWS_RESPONSE_CHECKSUM_VALIDATION: when_required'));
    expect(text, contains('AWS_EC2_METADATA_DISABLED: "true"'));
    expect(text, contains('preferred_transfer_client = classic'));
  });

  test('secret dibersihkan whitespace + account id divalidasi', () {
    expect(text, contains("tr -d '[:space:]'"));
    expect(text, contains('[0-9a-f]{32}'));
    expect(
      text,
      contains('bucket="\${R2_BUCKET:-hutatsu-public-assets}"'),
    );
  });

  test('account id dinormalisasi: kutip, huruf besar, endpoint', () {
    // Run 52319695645: validator rapuh ^[0-9a-f]{32}$ menolak
    // account id benar yang ter-paste berbentuk lain.
    expect(text, contains('r2.cloudflarestorage.com'));
    expect(text, contains("tr '[:upper:]' '[:lower:]'"));
    expect(text, contains('[0-9a-f]{32}'));
  });

  test('commit index best-effort saat ruleset menolak GH013', () {
    // Run 52321587529: republish+verify live sukses, push
    // github-actions[bot] ditolak GH013 required checks
    // build+sbom (bypass hanya admin). Index live otoritatif.
    expect(text, contains('GH013'));
    expect(text, contains('::warning::commit index repo ditolak'));
    expect(text, contains('otoritatif'));
  });

  test('preflight 403 write-only lolos, bukti di unggahan pertama', () {
    // Run 52286312409: HeadObject 403 Forbidden padahal objek
    // index ada di bucket; token R2 write-only sah publish.
    expect(text, contains('*403*|*Forbidden*)'));
    expect(text, contains('write-only'));
  });

  test('preflight head-object sebelum unggahan pertama', () {
    final preflight = text.indexOf('head-object');
    final upload = text.indexOf('aws s3 cp');
    expect(preflight, greaterThan(0));
    expect(upload, greaterThan(preflight));
    // Index tetap unggahan terakhir (tidak pernah menunjuk
    // objek yang belum naik).
    expect(
      text.lastIndexOf('aws s3 cp'),
      greaterThan(text.indexOf('done < /tmp/seed-paths.txt')),
    );
  });
}
