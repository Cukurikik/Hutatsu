// Siklus137 RB4 yuzu: concurrent ensure() calls for the same family must
// share one download. Production callers overlap (an unawaited ensure at
// player setup, the style sheet pick, TV paths), and without in-flight
// dedupe both calls pass the empty-cache check, both download, and both
// writeAsBytes the same cache path -- one truncates while the other
// registers, so registration can read a partial file. Sequential and
// different-family ensures behave exactly as before.
import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/theme/subtitle_font_service.dart';

class _FakeHeaders extends Fake implements HttpHeaders {
  final Map<String, List<String>> _values = {};
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    _values[name] = ['$value'];
  }

  @override
  void forEach(void Function(String name, List<String> values) action) {
    _values.forEach(action);
  }
}

class _FakeResponse extends Stream<List<int>> implements HttpClientResponse {
  _FakeResponse(this._bytes);
  final List<int> _bytes;
  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) =>
      Stream<List<int>>.fromFuture(
        Future<List<int>>.delayed(
          const Duration(milliseconds: 200),
          () => _bytes,
        ),
      ).listen(
        onData,
        onError: onError,
        onDone: onDone,
        cancelOnError: cancelOnError,
      );
  @override
  int get statusCode => 200;
  @override
  HttpHeaders get headers =>
      _FakeHeaders()..set(HttpHeaders.contentLengthHeader, _bytes.length);
  @override
  bool get isRedirect => false;
  @override
  List<RedirectInfo> get redirects => const [];
  @override
  String get reasonPhrase => 'OK';
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

class _FakeRequest extends Fake implements HttpClientRequest {
  _FakeRequest(this._bytes);
  final List<int> _bytes;
  @override
  HttpHeaders get headers => _FakeHeaders();
  @override
  set followRedirects(bool value) {}
  @override
  set maxRedirects(int value) {}
  @override
  set persistentConnection(bool value) {}
  @override
  Future<void> addStream(Stream<List<int>> stream) async {
    await stream.drain<void>();
  }

  @override
  void add(List<int> data) {}
  @override
  Future<void> flush() async {}
  @override
  Future<HttpClientResponse> close() async => _FakeResponse(_bytes);
  @override
  void abort([Object? exception, StackTrace? stackTrace]) {}
}

class _FakeClient extends Fake implements HttpClient {
  static List<int> servedBytes = const [];
  static int fetches = 0;
  @override
  set connectionTimeout(Duration? value) {}
  @override
  set idleTimeout(Duration value) {}
  @override
  set autoUncompress(bool value) {}
  @override
  set userAgent(String? value) {}
  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    fetches++;
    return _FakeRequest(servedBytes);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late Directory dir;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    dir = await Directory.systemTemp.createTemp('siklus137_font');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => dir.path,
    );
    Hive.init(dir.path);
    await PlaybackPrefs.init();
    GetIt.instance.registerSingleton<PlaybackPrefs>(PlaybackPrefs());
    await Directory('${dir.path}/sub_fonts').create(recursive: true);
    _FakeClient.fetches = 0;
    _FakeClient.servedBytes =
        Uint8List.fromList(File('assets/fonts/Roboto-Regular.ttf').readAsBytesSync());
  });

  tearDown(() async {
    SubtitleFontService.instance.resetForTest();
    await GetIt.instance.reset();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<List<bool>> ensureConcurrent(List<String> families) {
    return HttpOverrides.runZoned(
      () => Future.wait([
        for (final family in families)
          SubtitleFontService.instance
              .ensure(family)
              .timeout(const Duration(seconds: 10)),
      ]),
      createHttpClient: (_) => _FakeClient(),
    );
  }

  test('concurrent ensure of one family downloads only once', () async {
    final results = await ensureConcurrent(['Roboto', 'Roboto']);
    expect(results, [true, true]);
    expect(_FakeClient.fetches, 1);
    final cached = File('${dir.path}/sub_fonts/Roboto-Regular.ttf');
    expect(cached.lengthSync(), _FakeClient.servedBytes.length);
    expect(await SubtitleFontService.instance.isAvailable('Roboto'), isTrue);
  });

  test('sequential ensure after caching still fetches only once', () async {
    expect(await ensureConcurrent(['Roboto']), [true]);
    expect(await ensureConcurrent(['Roboto']), [true]);
    expect(_FakeClient.fetches, 1);
  });

  test('concurrent ensure of different families still fetches each',
      () async {
    final results = await ensureConcurrent(['Roboto', 'Rubik']);
    expect(results, [true, true]);
    expect(_FakeClient.fetches, 2);
  });
}
