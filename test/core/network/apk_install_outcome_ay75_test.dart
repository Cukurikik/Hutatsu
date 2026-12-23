import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/network/update_service.dart';
import 'package:open_filex/open_filex.dart';

void main() {
  group('AY75 status instal APK jujur', () {
    test('hasil installer dipetakan beda, bukan bool campur', () {
      expect(
        UpdateService.apkInstallOutcomeForResult(ResultType.done),
        ApkInstallOutcome.launched,
      );
      expect(
        UpdateService.apkInstallOutcomeForResult(
          ResultType.permissionDenied,
        ),
        ApkInstallOutcome.permissionDenied,
      );
      expect(
        UpdateService.apkInstallOutcomeForResult(ResultType.noAppToOpen),
        ApkInstallOutcome.installerUnavailable,
      );
      expect(
        UpdateService.apkInstallOutcomeForResult(ResultType.fileNotFound),
        ApkInstallOutcome.fileMissing,
      );
      expect(
        UpdateService.apkInstallOutcomeForResult(ResultType.error),
        ApkInstallOutcome.failed,
      );
    });

    test('hanya launched yang dianggap installer terbuka', () {
      expect(ApkInstallOutcome.launched.isLaunched, isTrue);
      for (final outcome in ApkInstallOutcome.values.skip(1)) {
        expect(outcome.isLaunched, isFalse, reason: outcome.name);
      }
    });
  });
}
