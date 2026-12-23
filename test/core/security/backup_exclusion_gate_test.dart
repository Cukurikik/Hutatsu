import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// AY58: credential-bearing Hive boxes and the flutter_secure_storage
/// preference files must never ride Android Auto Backup or
/// device-to-device transfer. A restored token on another
/// device/account is a cross-account credential leak.
void main() {
  const credentialBoxes = [
    'anilist',
    'mal',
    'simkl',
    'betaseries',
    'mangabaka',
    'discord',
  ];
  const securePrefs = [
    'FlutterSecureStorage.xml',
    'FlutterSecureKeyStorage.xml',
  ];

  String readXml(String name) =>
      File('android/app/src/main/res/xml/$name').readAsStringSync();

  bool excludes(String xml, String domain, String path) =>
      xml.contains('<exclude domain="$domain" path="$path"/>');

  test('full backup rules exclude every credential box and secure prefs', () {
    final xml = readXml('companion_backup_rules.xml');
    for (final box in credentialBoxes) {
      for (final suffix in ['hive', 'lock', 'hive.corrupt']) {
        expect(
          excludes(xml, 'root', 'app_flutter/$box.$suffix'),
          isTrue,
          reason: '$box.$suffix must be excluded from Auto Backup',
        );
      }
    }
    for (final pref in securePrefs) {
      expect(
        excludes(xml, 'sharedpref', pref),
        isTrue,
        reason: '$pref must be excluded from Auto Backup',
      );
    }
  });

  test('extraction rules exclude credentials from cloud and transfer', () {
    final xml = readXml('companion_extraction_rules.xml');
    final cloud = xml.split('<cloud-backup>')[1].split('</cloud-backup>')[0];
    final transfer =
        xml.split('<device-transfer>')[1].split('</device-transfer>')[0];
    for (final section in [cloud, transfer]) {
      for (final box in credentialBoxes) {
        for (final suffix in ['hive', 'lock', 'hive.corrupt']) {
          expect(
            excludes(section, 'root', 'app_flutter/$box.$suffix'),
            isTrue,
            reason: '$box.$suffix must be excluded',
          );
        }
      }
      for (final pref in securePrefs) {
        expect(excludes(section, 'sharedpref', pref), isTrue, reason: pref);
      }
    }
  });
}
