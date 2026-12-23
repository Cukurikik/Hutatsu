import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// IK3 gate: every secondary brand surface wears the one Hutatsu mark
/// (torii master from IK1) through the shared resource names, so the
/// artwork swap in IK1 reaches tv_banner, splash, notifications,
/// shortcuts, widgets, favicon and README with no surface left on a
/// private copy of an older mark.
void main() {
  String read(String path) => File(path).readAsStringSync();

  test('tv banner: manifest points at the shared banner artwork', () {
    expect(
      read('android/app/src/main/AndroidManifest.xml'),
      contains('android:banner="@drawable/tv_banner"'),
    );
    expect(
      File('android/app/src/main/res/drawable-xhdpi/tv_banner.png')
          .existsSync(),
      isTrue,
    );
  });

  test('splash: native launch window centres the one mark', () {
    for (final path in [
      'android/app/src/main/res/drawable/launch_background.xml',
      'android/app/src/main/res/drawable-v21/launch_background.xml',
    ]) {
      expect(read(path), contains('@mipmap/ic_launcher_torii'),
          reason: path);
    }
    expect(
      read('lib/features/onboarding/hutatsu_splash.dart'),
      contains("artworkAsset = 'assets/brand/hutatsu-mark.png'"),
    );
  });

  test('notifications: small icon is the monochrome mark silhouette', () {
    expect(
      read('lib/core/notify/notification_service.dart'),
      contains('@drawable/ic_launcher_torii_mono'),
    );
    for (final path in [
      'android/app/src/main/kotlin/com/hutatsu/app/TorrentDownloadService.kt',
      'android/app/src/main/kotlin/com/hutatsu/app/cloudstream/SubscriptionWorker.kt',
      'android/app/src/main/java/com/hutatsu/app/RemoteConnectionService.java',
    ]) {
      final source = read(path);
      expect(source, contains('R.drawable.ic_launcher_torii_mono'),
          reason: path);
      expect(source, isNot(contains('setSmallIcon(android.R.drawable')),
          reason: path);
      expect(source, isNot(contains('setSmallIcon(ctx.applicationInfo.icon)')),
          reason: path);
    }
  });

  test('shortcuts: no private icon override, app mark is inherited', () {
    final source = read('lib/core/app_intents/quick_actions_service.dart');
    expect(source, contains('ShortcutItem(type: action.type'));
    expect(source, isNot(contains('icon:')));
  });

  test('widgets: every layout + preview carries the mark', () {
    final layouts = Directory('android/app/src/main/res/layout')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.split('/').last.startsWith('widget_'))
        .toList();
    expect(layouts, isNotEmpty);
    for (final layout in layouts) {
      expect(layout.readAsStringSync(),
          contains('@mipmap/ic_launcher_torii'),
          reason: layout.path);
    }
  });

  test('favicon: landing wears the torii mark, no older private copy', () {
    final favicon = read('cloudflare/pages-landing/public/favicon.svg');
    expect(favicon, contains('#CD3A26'));
    expect(favicon, contains('#F3EAD8'));
    expect(favicon, isNot(contains('#10131f')));
    expect(favicon, isNot(contains('#ff4d57')));
  });

  test('README: lockups and mark resolve to the shared brand assets', () {
    final readme = read('README.md');
    for (final asset in [
      'assets/brand/hutatsu-logo-for-dark.png',
      'assets/brand/hutatsu-logo-for-light.png',
      'assets/brand/hutatsu-mark.png',
    ]) {
      expect(readme, contains(asset), reason: asset);
      expect(File(asset).existsSync(), isTrue, reason: asset);
    }
  });
}
