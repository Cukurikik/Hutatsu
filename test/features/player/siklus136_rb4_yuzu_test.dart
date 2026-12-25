// Siklus136 RB4 yuzu: a corrupt non-empty download (an HTML error page, a
// truncated proxy body) must not be cached as a built-in font. ensure()
// wrote any non-empty fetched bytes to the cache and returned true; from
// then on _usableFile judged the regular non-empty file usable, so the
// font was never fetched again and registration failed silently forever.
// Downloaded bytes are judged by their sfnt magic before they are cached;
// an already-cached file is judged exactly as before.
import 'dart:async';
import 'dart:convert';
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
      Stream<List<int>>.value(_bytes).listen(
        onData,
        onError: onError,
        onDone: onDone,
        cancelOnError: cancelOnError,
      );
  @override
  int get statusCode => 200;
  @override
  HttpHeaders get headers => _FakeHeaders()
    ..set(HttpHeaders.contentLengthHeader, _bytes.length);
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
  // Dio caches its HttpClient, so the served body lives in a static the
  // test swaps between cases instead of in the client instance.
  static List<int> servedBytes = const [];
  @override
  set connectionTimeout(Duration? value) {}
  @override
  set idleTimeout(Duration value) {}
  @override
  set autoUncompress(bool value) {}
  @override
  set userAgent(String? value) {}
  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async =>
      _FakeRequest(servedBytes);
  @override
  void close({bool force = false}) {}
}

void main() {
  late Directory dir;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    dir = await Directory.systemTemp.createTemp('siklus136_font');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => dir.path,
    );
    Hive.init(dir.path);
    await PlaybackPrefs.init();
    GetIt.instance.registerSingleton<PlaybackPrefs>(PlaybackPrefs());
    await Directory('${dir.path}/sub_fonts').create(recursive: true);
  });

  tearDown(() async {
    SubtitleFontService.instance.resetForTest();
    await GetIt.instance.reset();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<bool> ensureServing(String family, List<int> bytes) {
    _FakeClient.servedBytes = bytes;
    return HttpOverrides.runZoned(
      () => SubtitleFontService.instance
          .ensure(family)
          .timeout(const Duration(seconds: 10)),
      createHttpClient: (_) => _FakeClient(),
    );
  }

  test('HTML error page download is refused and never cached', () async {
    final html = utf8.encode('<!DOCTYPE html><title>404</title>not a font');
    expect(await ensureServing('Roboto', html), isFalse);
    expect(
      File('${dir.path}/sub_fonts/Roboto-Regular.ttf').existsSync(),
      isFalse,
    );
    expect(await SubtitleFontService.instance.isAvailable('Roboto'), isFalse);
  });

  test('non-font download is refused and never cached', () async {
    expect(await ensureServing('Rubik', Uint8List.fromList(List<int>.filled(64, 65))), isFalse);
    expect(
      File('${dir.path}/sub_fonts/Rubik-Regular.ttf').existsSync(),
      isFalse,
    );
  });

  test('real font download still caches and ensures exactly as before',
      () async {
    final real = File('assets/fonts/Roboto-Regular.ttf').readAsBytesSync();
    expect(await ensureServing('Roboto', real), isTrue);
    final cached = File('${dir.path}/sub_fonts/Roboto-Regular.ttf');
    expect(cached.existsSync(), isTrue);
    expect(cached.lengthSync(), real.length);
    expect(await SubtitleFontService.instance.isAvailable('Roboto'), isTrue);
  });
}
