import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// IOS7DAY-TESTINGBOT (26-27 Des 2026): apple-build cron tiap 6 hari
// (sebelum sertifikasi otomatis 7 hari kedaluwarsa) + workflow
// TestingBot fresh-install emulator/perangkat fisik. Pin ini menjaga
// gate secret fail-closed, split per ABI, fullReset nol input, dan
// kredensial yang tidak pernah dicetak.
void main() {
  final apple = File('.github/workflows/apple-build.yml').readAsStringSync();
  final tb = File('.github/workflows/testingbot.yml').readAsStringSync();
  final tool = File('tool/testingbot_device_test.py').readAsStringSync();

  group('apple-build cron 6 hari', () {
    test('cron tiap 6 hari, bukan harian', () {
      expect(apple, contains('- cron: "47 3 */6 * *"'));
      expect(apple, isNot(contains('- cron: "47 3 * * *"')));
    });
  });

  group('testingbot.yml gate + build', () {
    test('dispatch saja, cron mati (owner skip TestingBot), timeout ada',
        () {
      expect(tb, contains('workflow_dispatch:'));
      // 28 Des 2026: kredit habis (run 52287278915 HTTP 402),
      // owner melewati TestingBot; cron mingguan dimatikan.
      expect(tb, isNot(contains('- cron:')));
      expect(tb, contains(RegExp(r'\n    timeout-minutes: \d+')));
    });

    test('gate TB_KEY/TB_SECRET absen notice, sebagian gagal', () {
      expect(tb, contains('secrets.TB_KEY'));
      expect(tb, contains('secrets.TB_SECRET'));
      expect(tb, contains('mode=absent'));
      expect(tb, contains('fail-closed'));
    });

    test('build debug split per ABI x64 emulator + arm64 fisik', () {
      expect(tb, contains('--split-per-abi'));
      expect(tb, contains('android-arm,android-arm64,android-x64'));
      expect(tb, contains('app-x86_64-debug.apk'));
      expect(tb, contains('app-arm64-v8a-debug.apk'));
      expect(tb, contains('sha256sum'));
    });

    test('toolchain dipin sama ci.yml, artefak verdict retensi 14', () {
      expect(tb, contains('distribution: zulu'));
      expect(tb, contains('java-version: "17.0.13"'));
      expect(tb, contains('flutter-version: "3.44.7"'));
      expect(tb, contains('retention-days: 14'));
      expect(tb, contains(r'hutatsu-testingbot-${{ github.sha }}'));
    });
  });

  group('tool/testingbot_device_test.py sesi jujur', () {
    test('upload storage + sesi UiAutomator2 fullReset fresh-install', () {
      expect(tool, contains('api.testingbot.com/v1/storage'));
      expect(tool, contains('hub.testingbot.com/wd/hub'));
      expect(tool, contains('UiAutomator2'));
      expect(tool, contains('"appium:fullReset": True'));
      expect(tool, contains('"appium:noReset": False'));
      expect(tool, contains('"appium:autoGrantPermissions": True'));
      expect(tool, contains('com.hutatsu.app'));
    });

    test('emulator dulu, fallback perangkat fisik, verdict jujur', () {
      expect(tool, contains('"emulator"'));
      expect(tool, contains('"real-device"'));
      expect(tool, contains('verdict.json'));
      expect(tool, contains('screenshot'));
      expect(tool, contains('logcat'));
    });

    test('kredensial hanya env, tidak dicetak', () {
      expect(tool, contains('os.environ.get("TB_KEY"'));
      expect(tool, contains('os.environ.get("TB_SECRET"'));
      expect(tool, isNot(contains('print(key')));
      expect(tool, isNot(contains('print(secret')));
    });
  });
}
