// P0 RB4 isi ulang 12: manual update check feedback/deadline/honest
// failure, Skip throw honesty, APK download stall watchdog.
import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/update/update_service.dart';
import 'package:hutatsu/features/update/update_dialog.dart';
import 'package:hutatsu/l10n/app_localizations.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _Fake extends UpdateService {
  _Fake({this.strictHang = false, this.skipError = false});
  final bool strictHang;
  final bool skipError;
  int strictCalls = 0;

  @override
  Future<UpdateInfo?> checkForUpdateStrict({bool respectSkip = false}) {
    strictCalls++;
    if (strictHang) return Completer<UpdateInfo?>().future;
    return Future.value(null);
  }

  @override
  Future<String> currentVersion() async => '2.3.7';

  @override
  Future<void> skipVersion(String v) async {
    if (skipError) throw StateError('hive closed');
  }

  @override
  Future<File> downloadApk(WebUrl url,
          {int expectedSize = 0, String? expectedSha256, void Function(double)? onProgress}) async =>
      File('unused.apk');

  @override
  Future<ApkInstallOutcome> installApk(File f) async =>
      ApkInstallOutcome.launched;
}

const _info = UpdateInfo(
  version: '2.4.0',
  notes: '',
  apkUrl: DownloadUrl('https://example.invalid/app.apk'),
  assetName: 'app.apk',
  apkSize: 0,
);

Future<BuildContext> _pumpHome(WidgetTester tester) async {
  late BuildContext ctx;
  await tester.pumpWidget(MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: Builder(builder: (c) {
      ctx = c;
      return const Text('Home');
    })),
  ));
  return ctx;
}

class _StallAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? s,
    Future<void>? c,
  ) async {
    // One chunk, then silence forever: a stalled body.
    Stream<Uint8List> body() async* {
      yield Uint8List.fromList([1, 2, 3]);
      await Completer<void>().future;
    }

    return ResponseBody(body(), 200, headers: {
      Headers.contentLengthHeader: ['100'],
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  testWidgets('manual check unreachable: checking, then Failed, '
      'never latest-version claim', (tester) async {
    final ctx = await _pumpHome(tester);
    final fake = _Fake(strictHang: true);
    final done = maybeShowUpdateDialog(
      ctx,
      manual: true,
      service: fake,
      checkTimeout: const Duration(milliseconds: 200),
    );
    await tester.pump();
    expect(find.textContaining('Checking for updates'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 250));
    await done;
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Failed to load'), findsOneWidget);
    expect(find.textContaining('latest version'), findsNothing);
  });

  testWidgets('manual check hang hits deadline and reports Failed',
      (tester) async {
    final ctx = await _pumpHome(tester);
    final fake = _Fake(strictHang: true);
    final done = maybeShowUpdateDialog(
      ctx,
      manual: true,
      service: fake,
      checkTimeout: const Duration(milliseconds: 200),
    );
    await tester.pump(const Duration(milliseconds: 250));
    await done;
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Failed to load'), findsOneWidget);
  });

  testWidgets('manual check up to date still says latest version',
      (tester) async {
    final ctx = await _pumpHome(tester);
    await maybeShowUpdateDialog(ctx, manual: true, service: _Fake());
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('latest version'), findsOneWidget);
    expect(find.text('Failed to load'), findsNothing);
  });

  testWidgets('Skip throw stays open with error, Later still closes',
      (tester) async {
    final ctx = await _pumpHome(tester);
    showUpdateDialog(ctx, info: _info, service: _Fake(skipError: true));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('Failed to load'), findsOneWidget);
    expect(find.text('Update available'), findsOneWidget);
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    expect(find.text('Update available'), findsNothing);
  });

  test('APK download stall is cancelled by watchdog', () async {
    final dir = await Directory.systemTemp.createTemp('upd12');
    addTearDown(() => dir.delete(recursive: true));
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => dir.path,
    );
    final svc = UpdateService(
      dio: Dio()..httpClientAdapter = _StallAdapter(),
      downloadStallTimeout: const Duration(milliseconds: 300),
    );
    expect(UpdateService().downloadStallTimeout,
        const Duration(seconds: 60));
    await expectLater(
      svc.downloadApk(const WebUrl('https://example.invalid/app.apk')),
      throwsA(isA<DioException>()),
    );
  });
}
