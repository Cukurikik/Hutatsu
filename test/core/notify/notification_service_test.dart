// Firebase F4 review fixes: push big-picture download must
// never fetch a private host (initial URL or redirect hop),
// and the display must drop if the gate closes mid-download.
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/app_logger.dart';
import 'package:hutatsu/core/notify/notification_service.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.handler);

  final Future<ResponseBody> Function(Uri uri) handler;
  final List<Uri> requested = [];

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requested.add(options.uri);
    return handler(options.uri);
  }
}

ResponseBody _redirect(String location) => ResponseBody.fromBytes(
  const [],
  302,
  headers: {
    'location': [location],
  },
);

ResponseBody _image() => ResponseBody.fromBytes(const [1, 2, 3], 200);

void main() {
  NotificationService service(
    _Adapter adapter,
    List<NotificationDetails> shown, {
    Future<void> Function()? initializer,
  }) {
    final dio = Dio()..httpClientAdapter = adapter;
    return NotificationService.withPlatform(
      const PlatformInfo.android(),
      dio: dio,
      initializer: initializer ?? () async {},
      pluginShow: (id, title, body, details, payload) async {
        shown.add(details);
      },
    );
  }

  Future<void> show(
    NotificationService svc, {
    String imageUrl = 'https://cdn.example.com/x.png',
    bool Function()? shouldShow,
  }) => svc.showMessage(
    id: const EntityNumericId(1),
    title: 'News',
    body: 'Body',
    imageUrl: ImageUrl(imageUrl),
    shouldShow: shouldShow,
  );

  test('redirect to a private host is never requested (M1)', () async {
    final adapter = _Adapter(
      (_) async => _redirect('https://169.254.169.254/latest/meta-data'),
    );
    final shown = <NotificationDetails>[];
    await show(service(adapter, shown));
    // Only the public first hop was fetched; the notification
    // still shows, as text.
    expect(adapter.requested, [Uri.parse('https://cdn.example.com/x.png')]);
    expect(shown, hasLength(1));
    expect(shown.single.android?.styleInformation, isNull);
  });

  test('redirect to a public host is followed and shown (M1)', () async {
    final adapter = _Adapter((uri) async {
      if (uri.host == 'cdn.example.com') {
        return _redirect('https://images.example.net/y.png');
      }
      return _image();
    });
    final shown = <NotificationDetails>[];
    await show(service(adapter, shown));
    expect(adapter.requested.map((u) => u.host), [
      'cdn.example.com',
      'images.example.net',
    ]);
    expect(
      shown.single.android?.styleInformation,
      isA<BigPictureStyleInformation>(),
    );
  });

  test('private initial image URL is never requested (M1)', () async {
    final adapter = _Adapter((_) async => _image());
    final shown = <NotificationDetails>[];
    await show(
      service(adapter, shown),
      imageUrl: 'https://127.0.0.1:8443/x.png',
    );
    expect(adapter.requested, isEmpty);
    expect(shown, hasLength(1));
    expect(shown.single.android?.styleInformation, isNull);
  });

  test('gate closing during image download drops the show (M3)', () async {
    final downloadGate = Completer<ResponseBody>();
    final adapter = _Adapter((_) => downloadGate.future);
    final shown = <NotificationDetails>[];
    var allow = true;
    final showing = show(
      service(adapter, shown),
      shouldShow: () => allow,
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(adapter.requested, hasLength(1));
    // Kids/opt-out switch lands mid-download.
    allow = false;
    downloadGate.complete(_image());
    await showing;
    expect(shown, isEmpty);
  });

  test('gate closing during init drops before any fetch (M3)', () async {
    final adapter = _Adapter((_) async => _image());
    final shown = <NotificationDetails>[];
    var allow = true;
    await show(
      service(
        adapter,
        shown,
        initializer: () async {
          allow = false;
        },
      ),
      shouldShow: () => allow,
    );
    expect(adapter.requested, isEmpty);
    expect(shown, isEmpty);
  });

  // AY11 just-in-time: the alert permission is asked only
  // from an explicit subscribe action, never from init/boot.
  test('init never requests the alert permission', () async {
    var requests = 0;
    final svc = NotificationService.withPlatform(
      const PlatformInfo.android(),
      initializer: () async {},
      permissionRequester: () async {
        requests++;
        return true;
      },
    );
    await svc.init();
    expect(requests, 0);
  });

  test('requestAlertPermission reports grant and denial', () async {
    for (final granted in [true, false]) {
      var requests = 0;
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async {},
        permissionRequester: () async {
          requests++;
          return granted;
        },
      );
      expect(await svc.requestAlertPermission(), granted);
      expect(requests, 1);
    }
  });

  // Review39 needle: a throwing plugin must not escape into
  // the subscribe tap; the answer falls back to what the OS
  // currently allows (false here: no plugin registered).
  test('requestAlertPermission survives a throwing requester', () async {
    AppLogger.instance.clearForTest();
    final svc = NotificationService.withPlatform(
      const PlatformInfo.android(),
      initializer: () async {},
      permissionRequester: () async => throw StateError('no activity'),
    );
    expect(await svc.requestAlertPermission(), isFalse);
    // Review40 needle: the swallowed throw must be diagnosable,
    // not silent — it lands in the log via ErrorReporting.
    expect(AppLogger.instance.contents, contains('requestAlertPermission'));
  });

  test('requestAlertPermission is false off mobile', () async {
    final svc = NotificationService.withPlatform(
      const PlatformInfo.other(),
      initializer: () async {},
    );
    expect(await svc.requestAlertPermission(), isFalse);
  });
}
