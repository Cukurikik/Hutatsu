import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// AY3 (22 Dec 2026): OAuth tokens sit in plain Hive boxes
/// (anilist/mangabaka/simkl/mal/betaseries/discord) and the
/// Supabase session sits in SharedPreferences. None of those
/// may ride Auto Backup (cloud) or device transfer to another
/// device/account. The session on this device is untouched:
/// exclusion only stops the copy leaving.
void main() {
  const credentialBoxes = [
    'anilist',
    'mangabaka',
    'simkl',
    'mal',
    'betaseries',
    'discord',
    // cf_clearance cookies + per-host UA are short-lived session
    // credentials in a plain Hive box (review silang 39 jarum).
    'cf_clearance',
  ];

  Set<String> excludesIn(String xml) {
    return RegExp(r'<exclude\s+domain="([^"]+)"\s+path="([^"]+)"\s*/>')
        .allMatches(xml)
        .map((m) => '${m.group(1)}:${m.group(2)}')
        .toSet();
  }

  Set<String> requiredExcludes() {
    final required = <String>{
      // Supabase session (SharedPreferencesLocalStorage) lives in
      // the Flutter shared-prefs file; there is no per-key
      // exclusion in backup rules, so the whole file stays home.
      'sharedpref:FlutterSharedPreferences.xml',
      'sharedpref:companion_pairing.xml',
    };
    for (final box in credentialBoxes) {
      required.addAll([
        'root:app_flutter/$box.hive',
        'root:app_flutter/$box.lock',
        'root:app_flutter/$box.hive.corrupt',
      ]);
    }
    // Pre-existing local-only exclusions must not regress.
    for (final box in [
      'personal_titles',
      'release_subscriptions',
      'detail_offline_cache',
    ]) {
      required.addAll([
        'root:app_flutter/$box.hive',
        'root:app_flutter/$box.lock',
      ]);
    }
    return required;
  }

  test('full-backup rules exclude every credential store', () {
    final xml = File(
      'android/app/src/main/res/xml/companion_backup_rules.xml',
    ).readAsStringSync();
    expect(excludesIn(xml), containsAll(requiredExcludes()));
  });

  test('extraction rules exclude credentials from cloud and transfer', () {
    final xml = File(
      'android/app/src/main/res/xml/companion_extraction_rules.xml',
    ).readAsStringSync();
    final cloud = xml.split('<cloud-backup>')[1].split('</cloud-backup>')[0];
    final transfer =
        xml.split('<device-transfer>')[1].split('</device-transfer>')[0];
    expect(excludesIn(cloud), containsAll(requiredExcludes()),
        reason: 'cloud-backup section');
    expect(excludesIn(transfer), containsAll(requiredExcludes()),
        reason: 'device-transfer section');
  });

  test('manifest wires both rule files', () {
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('@xml/companion_backup_rules'));
    expect(manifest, contains('@xml/companion_extraction_rules'));
  });
}
