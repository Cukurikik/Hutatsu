// Siklus253: posterAccent bool nyata theme_prefs ada di
// allowlist transfer tapi tanpa spec payload, jadi
// snapshot membawanya lalu payload membuangnya diam-diam.
// Spec bool yang sama harus mempertahankannya persis dan
// salah-tipe fail-closed seperti kunci bool lain.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/features/transfer/transfer_payload.dart';
import 'package:hutatsu/features/transfer/transfer_protocol.dart';
import 'package:hutatsu/features/transfer/transfer_store.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp();
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  TransferSnapshot snap() => TransferHiveStore().snapshot(
        profile: const {'id': 'default', 'name': 'Home'},
      );

  test('pin253 posterAccent sah bertahan snapshot ke payload', () async {
    final box = await Hive.openBox('theme_prefs');
    await box.put('posterAccent', true);
    await box.put('amoled', true);
    final out = snap();
    expect(out.settings['theme_prefs']?['posterAccent'], isTrue);
    final validated = validateTransferPayload(
      utf8.encode(
        jsonEncode(
          buildTransferPayload(
            snapshot: out,
            transferId: 'a' * 64,
            createdAtMs: 1,
          ),
        ),
      ),
    );
    expect(
      validated.snapshot.settings['theme_prefs']?['posterAccent'],
      isTrue,
    );
    expect(validated.snapshot.settings['theme_prefs']?['amoled'], isTrue);
  });

  test('pin253 posterAccent salah-tipe fail-closed utuh', () async {
    final box = await Hive.openBox('theme_prefs');
    await box.put('posterAccent', 'yes');
    expect(snap, throwsA(isA<TransferException>()));
    expect(box.length, 1);
    await box.put('posterAccent', false);
    expect(snap().settings['theme_prefs']?['posterAccent'], isFalse);
  });
}
