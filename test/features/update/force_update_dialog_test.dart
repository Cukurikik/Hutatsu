import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/update/force_update_gate.dart';
import 'package:hutatsu/core/update/update_service.dart';
import 'package:hutatsu/features/update/update_dialog.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _FakeUpdateService extends UpdateService {
  _FakeUpdateService({this.info});

  final UpdateInfo? info;
  final skipped = <String>[];
  ApkInstallOutcome installOutcome = ApkInstallOutcome.launched;

  @override
  Future<UpdateInfo?> checkForUpdate({bool respectSkip = false}) async => info;

  @override
  Future<UpdateInfo?> checkForUpdateStrict({bool respectSkip = false}) async =>
      info;

  @override
  Future<String> currentVersion() async => '2.3.7';

  @override
  Future<void> skipVersion(String version) async => skipped.add(version);

  @override
  Future<File> downloadApk(
    WebUrl url, {
    int expectedSize = 0,
    String? expectedSha256,
    void Function(double progress)? onProgress,
  }) async {
    onProgress?.call(1);
    return File('unused.apk');
  }

  @override
  Future<ApkInstallOutcome> installApk(File apk) async => installOutcome;
}

class _Source implements MinimumVersionSource {
  _Source(this.value);
  final String? value;
  @override
  Future<String?> fetchMinimumVersion() async => value;
}

const _info = UpdateInfo(
  version: '2.4.0',
  notes: '',
  apkUrl: DownloadUrl('https://example.invalid/app.apk'),
  assetName: 'app.apk',
  apkSize: 0,
);

void main() {
  late BuildContext homeContext;

  Future<void> pumpHome(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            homeContext = context;
            return const Scaffold(body: Text('Home'));
          },
        ),
      ),
    );
  }

  testWidgets('forced dialog has no Skip or Later and cannot be dismissed', (
    tester,
  ) async {
    await pumpHome(tester);
    showUpdateDialog(
      homeContext,
      info: _info,
      service: _FakeUpdateService(info: _info),
      forced: true,
    );
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('Update'), findsOneWidget);
    expect(find.text('Skip'), findsNothing);
    expect(find.text('Later'), findsNothing);

    // Barrier tap does not dismiss it.
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);

    // System back does not dismiss it either.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
  });

  testWidgets('forced dialog stays up after the installer launches', (
    tester,
  ) async {
    await pumpHome(tester);
    showUpdateDialog(
      homeContext,
      info: _info,
      service: _FakeUpdateService(info: _info),
      forced: true,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Update'));
    await tester.pumpAndSettle();
    // Cancelling the system install must not return to the too-old build:
    // the dialog is still there and Update can be retried.
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('Update'), findsOneWidget);
  });

  testWidgets('optional dialog still offers Skip and Later', (tester) async {
    await pumpHome(tester);
    showUpdateDialog(
      homeContext,
      info: _info,
      service: _FakeUpdateService(info: _info),
    );
    await tester.pumpAndSettle();

    expect(find.text('Skip'), findsOneWidget);
    expect(find.text('Later'), findsOneWidget);
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('below-minimum launch check shows the forced dialog', (
    tester,
  ) async {
    await pumpHome(tester);
    unawaited(
      maybeShowUpdateDialog(
        homeContext,
        service: _FakeUpdateService(info: _info),
        minimumVersionSource: _Source('2.4.0'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('Later'), findsNothing);
    expect(find.text('Skip'), findsNothing);
  });

  testWidgets('blocked but no downloadable update fails open', (tester) async {
    await pumpHome(tester);
    await maybeShowUpdateDialog(
      homeContext,
      service: _FakeUpdateService(info: null),
      minimumVersionSource: _Source('2.4.0'),
    );
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('no minimum configured keeps the optional prompt', (
    tester,
  ) async {
    await pumpHome(tester);
    unawaited(
      maybeShowUpdateDialog(
        homeContext,
        service: _FakeUpdateService(info: _info),
        minimumVersionSource: _Source(null),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('Later'), findsOneWidget);
  });

  testWidgets('AY75 permission denied shows permission guidance', (
    tester,
  ) async {
    await pumpHome(tester);
    final service = _FakeUpdateService(info: _info)
      ..installOutcome = ApkInstallOutcome.permissionDenied;
    showUpdateDialog(homeContext, info: _info, service: service);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Update'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Install unknown apps'), findsOneWidget);
    expect(find.textContaining('installerUnavailable'), findsNothing);
  });

  testWidgets('AY75 installer unavailable is not blamed on permission', (
    tester,
  ) async {
    await pumpHome(tester);
    final service = _FakeUpdateService(info: _info)
      ..installOutcome = ApkInstallOutcome.installerUnavailable;
    showUpdateDialog(homeContext, info: _info, service: service);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Update'));
    await tester.pumpAndSettle();
    expect(find.textContaining('installerUnavailable'), findsOneWidget);
    expect(find.textContaining('Install unknown apps'), findsNothing);
  });
}
