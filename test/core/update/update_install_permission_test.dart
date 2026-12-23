// RB4 siklus41 audit UI/izin: a throwing install-packages
// permission (or installer opener) must read as "couldn't
// open installer" (installApk false), never escape into the
// update dialog where its catch-all blames the download that
// already succeeded.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/app_logger.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/update/update_service.dart';

void main() {
  final apk = File('hutatsu-update.apk');

  test('installApk survives a throwing permission request', () async {
    AppLogger.instance.clearForTest();
    var opened = false;
    final svc = UpdateService(
      platform: const PlatformInfo.android(),
      installPermissionRequester: () async =>
          throw StateError('no activity'),
      installerOpener: (_) async {
        opened = true;
        return true;
      },
    );
    expect(await svc.installApk(apk), ApkInstallOutcome.failed);
    expect(opened, isFalse);
    expect(AppLogger.instance.contents, contains('installApk'));
  });

  test('installApk denied permission never opens installer', () async {
    var opened = false;
    final svc = UpdateService(
      platform: const PlatformInfo.android(),
      installPermissionRequester: () async => false,
      installerOpener: (_) async {
        opened = true;
        return true;
      },
    );
    expect(await svc.installApk(apk), ApkInstallOutcome.permissionDenied);
    expect(opened, isFalse);
  });

  test('installApk granted opens installer, throw reads false', () async {
    final ok = UpdateService(
      platform: const PlatformInfo.android(),
      installPermissionRequester: () async => true,
      installerOpener: (_) async => true,
    );
    expect(await ok.installApk(apk), ApkInstallOutcome.launched);
    final throwing = UpdateService(
      platform: const PlatformInfo.android(),
      installPermissionRequester: () async => true,
      installerOpener: (_) async => throw StateError('no installer'),
    );
    expect(await throwing.installApk(apk), ApkInstallOutcome.failed);
  });
}
