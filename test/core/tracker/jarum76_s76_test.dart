import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/tracker/mangabaka_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late Box box;
  late MangaBakaService service;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('mangabaka-s76-');
    Hive.init(directory.path);
    box = await Hive.openBox(MangaBakaService.boxName);
    service = MangaBakaService(Dio());
  });

  tearDown(() async {
    service.dispose();
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test('S76 label viewer MangaBaka kontrol/bidi/zero-width/overlong '
      'fail-closed di getter/export/import, isConnected token-only',
      () async {
    final bad = <String>[
      'evil\nadmin',
      'evil\radmin',
      'evil\u{202E}admin',
      'evil\u{2066}admin',
      'evil\u{061C}admin',
      'evil\u{200B}admin',
      'evil\u{FEFF}admin',
      'evil\u{00AD}admin',
      'a' * 65,
    ];
    for (final label in bad) {
      await box.putAll({'accessToken': 'test-token', 'viewerName': label});
      expect(service.viewerName, isNull, reason: label.codeUnits.toString());
      // MangaBaka isConnected is token-only by design (unlike Simkl).
      expect(service.isConnected, isTrue, reason: label);
      expect(service.exportSession()?['viewerName'], isNull, reason: label);
      await service
          .importSession({'accessToken': 'test-token', 'viewerName': label});
      expect(box.get('viewerName'), isNull, reason: label);
      expect(service.viewerName, isNull, reason: label);
    }
  });

  test('S76 label sah termasuk ZWNJ/ZWJ dan 64 rune tetap lolos', () async {
    for (final label in ['tester', 'a\u{200C}b\u{200D}c', 'a' * 64]) {
      await box.putAll({'accessToken': 'test-token', 'viewerName': label});
      expect(service.viewerName, label);
      expect(service.isConnected, isTrue);
      expect(service.exportSession()?['viewerName'], label);
      await service
          .importSession({'accessToken': 'test-token', 'viewerName': ' $label '});
      expect(box.get('viewerName'), label);
    }
  });
}
