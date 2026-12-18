/// Transport Dio nyata untuk executor host deklaratif
/// Ekstensi Terkelola: satu-satunya jalur network yang
/// boleh dipakai fetch ter-proxy host.
///
/// Isolasi kredensial: Dio dibuat SENDIRI di sini dari
/// profil tanpa interceptor aplikasi — bukan Dio bersama
/// `sl<Dio>` yang interceptornya menyuntik TMDB api_key,
/// header AniList/Simkl, bearer, atau cookie. Pemanggil
/// tidak bisa menyuntik Dio lain; hanya
/// [HttpClientAdapter] yang bisa diganti (test memakai
/// fake adapter, fixture saja). Header permintaan
/// allowlist ketat yang ditetapkan host: ekstensi tidak
/// pernah menentukan header, dan tidak ada
/// Authorization/Cookie/kredensial atas nama ekstensi.
///
/// Dio sendiri melisten stream body segera dan
/// mem-buffer di sink internalnya, jadi cap downstream
/// saja tidak menghentikan byte: adapter dibungkus
/// gerbang yang mem-pause upstream sampai host
/// menerima body, menghitung cap di gerbang, dan
/// membatalkan upstream begitu cap lewat atau body
/// ditolak di header (status gagal/Content-Length
/// berlebih tidak pernah mengalirkan byte).
///
/// Batas keras, ditegakkan transport sendiri (host tetap
/// menghitung ulang): GET persis ke URL yang sudah
/// divalidasi host (diperiksa ulang di sini: HTTPS
/// kanonik, tanpa user-info/fragmen, port 443, bukan
/// blacklist), redirect TIDAK diikuti (3xx dikembalikan
/// apa adanya untuk gagal jujur di host, body tidak
/// dibaca), cap respons maksimum 2 MiB — Content-Length
/// berlebih ditolak sebelum body dibaca, chunk streaming
/// yang melewati cap membatalkan permintaan — deadline
/// total header+body dan sinyal abort host membatalkan
/// sungguhan lewat [CancelToken], 429 dihormati tanpa
/// retry otomatis dengan Retry-After detik/HTTP-date
/// di-parse ketat dan di-cap. Galat selalu
/// [HutatsuExecutorTransportException] tersanitasi:
/// enum + pesan tetap, tanpa URL/judul/query/token/
/// header/rincian asal.
///
/// Yang TIDAK dilakukan: menjalankan kode pihak ketiga,
/// mengikuti redirect ke host lain, retry, cache, atau
/// melewati gate profil/Kids/incognito/NSFW/karantina —
/// gate itu milik host dan tidak disentuh di sini.
/// Batas jujur: resolusi DNS tidak di-pin (hostname
/// publik manifest yang resolve ke alamat privat di
/// luar kendali transport Dio) dan tidak ada
/// certificate pinning; TLS memakai validasi platform.
/// Belum ada pemanggil produksi: registry interpreter +
/// penyedia konteks profil adalah kewajiban integrasi
/// berikutnya; factory di bawah siap disuntik ke host.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../network/network_client.dart';
import '../hutatsu_plugin_url.dart';
import 'hutatsu_plugin_executor_host.dart';

/// Cap Retry-After yang dinyatakan ke host: 1 jam,
/// sama dengan cap host.
const int hutatsuExecutorTransportMaxRetryAfterSeconds =
    3600;

/// Deadline total maksimum transport: plafon kuota
/// runtime host 30 detik; permintaan lebih lama
/// diperketat, tidak pernah dilonggarkan.
const Duration hutatsuExecutorTransportMaxTimeout =
    Duration(seconds: 30);

/// Factory transport produksi untuk disuntik ke
/// [HutatsuExecutorHost]. [adapter] hanya untuk test
/// fake; produksi membiarkannya null (adapter platform).
HutatsuExecutorHostTransport hutatsuExecutorDioTransport({
  HttpClientAdapter? adapter,
  DateTime Function()? nowUtc,
}) {
  return HutatsuExecutorDioTransport(
    adapter: adapter,
    nowUtc: nowUtc,
  ).call;
}

/// Adapter transport Dio terisolasi. Instance bisa
/// dipakai ulang antar invokasi; tiap panggilan punya
/// [CancelToken], timer deadline, dan hitungan cap
/// sendiri. Koneksi tidak dipertahankan antar
/// permintaan (`persistentConnection: false`) supaya
/// tidak ada keadaan koneksi yang menyeberang antar
/// ekstensi/host.
class HutatsuExecutorDioTransport {
  HutatsuExecutorDioTransport({
    HttpClientAdapter? adapter,
    DateTime Function()? nowUtc,
  })  : _dio = NetworkClientProfile.unbounded.create(),
        _nowUtc = nowUtc ?? (() => DateTime.now().toUtc()) {
    // Adapter platform (atau fake test) selalu di
    // belakang gerbang cap/pause; tidak ada jalur body
    // yang melewati gerbang.
    _dio.httpClientAdapter = _GatedAdapter(
      adapter ?? _dio.httpClientAdapter,
    );
    // Pertahanan berlapis: profil unbounded memang tanpa
    // interceptor aplikasi, tetapi keadaan awal Dio
    // ditegaskan di sini — tidak ada header bawaan yang
    // bisa ikut terkirim.
    _dio.options.headers.clear();
  }

  final Dio _dio;
  final DateTime Function() _nowUtc;

  /// Tutup adapter transport. Sesudah ini panggilan
  /// baru gagal tersanitasi; invokasi berjalan
  /// dibatalkan paksa bila [force].
  void close({bool force = false}) {
    _dio.close(force: force);
  }

  /// Header allowlist host, tetap untuk semua fetch.
  /// Tanpa Authorization/Cookie/Referer/Origin/bahasa
  /// profil: tidak ada kredensial dan tidak ada sidik
  /// profil pengguna yang menyeberang ke host ekstensi.
  static const Map<String, String> _headers = {
    'Accept': '*/*',
    'User-Agent': 'Hutatsu extension host',
  };

  Future<HutatsuExecutorHostFetchResponse> call(
    Uri url, {
    required Duration timeout,
    required int maxResponseBytes,
    required Future<void> abortSignal,
  }) async {
    if (maxResponseBytes <= 0 ||
        timeout <= Duration.zero ||
        !_urlAllowed(url)) {
      throw const HutatsuExecutorTransportException(
        HutatsuExecutorTransportErrorKind.invalidRequest,
      );
    }
    final cap = maxResponseBytes >
            hutatsuExecutorHostMaxFetchBytes
        ? hutatsuExecutorHostMaxFetchBytes
        : maxResponseBytes;
    final deadline =
        timeout > hutatsuExecutorTransportMaxTimeout
            ? hutatsuExecutorTransportMaxTimeout
            : timeout;

    final token = CancelToken();
    final gate = _Gate(cap);
    HutatsuExecutorTransportErrorKind? abortKind;
    var finished = false;
    StreamController<List<int>>? controller;
    StreamSubscription<Uint8List>? upstream;

    void failBody() {
      final sink = controller;
      if (sink == null || finished) return;
      finished = true;
      sink.addError(
        HutatsuExecutorTransportException(
          abortKind ??
              HutatsuExecutorTransportErrorKind.cancelled,
        ),
      );
      unawaited(sink.close());
      unawaited(upstream?.cancel());
    }

    final timer = Timer(deadline, () {
      abortKind ??=
          HutatsuExecutorTransportErrorKind.timedOut;
      if (!token.isCancelled) token.cancel();
      failBody();
    });
    unawaited(
      abortSignal.then<void>(
        (_) {
          abortKind ??=
              HutatsuExecutorTransportErrorKind.cancelled;
          if (!token.isCancelled) token.cancel();
          failBody();
        },
        onError: (Object _) {
          // Sinyal abort yang error tetap abort:
          // fail-closed, rincian tidak diteruskan.
          abortKind ??=
              HutatsuExecutorTransportErrorKind.cancelled;
          if (!token.isCancelled) token.cancel();
          failBody();
        },
      ),
    );

    final Response<ResponseBody> response;
    try {
      response = await _dio.getUri<ResponseBody>(
        url,
        cancelToken: token,
        options: Options(
          method: 'GET',
          headers: Map<String, String>.of(_headers),
          responseType: ResponseType.stream,
          followRedirects: false,
          maxRedirects: 0,
          persistentConnection: false,
          // Semua status dikembalikan apa adanya: 3xx
          // gagal jujur di host, 429 dihormati host,
          // tidak ada status yang memicu retry/redirect.
          validateStatus: (status) => status != null,
          connectTimeout: deadline,
          receiveTimeout: deadline,
          sendTimeout: deadline,
          extra: {
            'hutatsu.executorHost': true,
            _Gate.extraKey: gate,
          },
        ),
      );
    } on DioException catch (error) {
      timer.cancel();
      finished = true;
      throw HutatsuExecutorTransportException(
        _kindForDio(error, abortKind),
      );
    } catch (_) {
      timer.cancel();
      finished = true;
      throw HutatsuExecutorTransportException(
        abortKind ??
            HutatsuExecutorTransportErrorKind.network,
      );
    }

    final statusCode = response.statusCode;
    final body = response.data;
    if (statusCode == null || body == null) {
      timer.cancel();
      finished = true;
      gate.cancel();
      if (!token.isCancelled) token.cancel();
      throw const HutatsuExecutorTransportException(
        HutatsuExecutorTransportErrorKind.network,
      );
    }

    final int? declaredLength;
    try {
      declaredLength =
          _declaredLength(response.headers.map);
    } on HutatsuExecutorTransportException {
      timer.cancel();
      finished = true;
      gate.cancel();
      if (!token.isCancelled) token.cancel();
      rethrow;
    }
    final retryAfterSeconds = statusCode == 429
        ? _retryAfterSeconds(response.headers.map)
        : null;

    if (abortKind != null) {
      // Deadline/abort jatuh tepat sesudah header:
      // jangan kembalikan respons seolah masih sah.
      timer.cancel();
      finished = true;
      gate.cancel();
      if (!token.isCancelled) token.cancel();
      throw HutatsuExecutorTransportException(abortKind!);
    }

    if (statusCode != 200 ||
        (declaredLength != null && declaredLength > cap)) {
      // Body status gagal/3xx/429 dan body yang
      // dinyatakan melebihi cap TIDAK dibaca sama
      // sekali: permintaan dibatalkan di header.
      timer.cancel();
      finished = true;
      gate.cancel();
      if (!token.isCancelled) token.cancel();
      return HutatsuExecutorHostFetchResponse(
        statusCode: statusCode,
        declaredLength: declaredLength,
        retryAfterSeconds: retryAfterSeconds,
        body: const Stream<List<int>>.empty(),
      );
    }

    var seen = 0;
    late final StreamController<List<int>> sink;
    sink = StreamController<List<int>>(
      onListen: () {
        if (finished) return;
        gate.release();
        upstream = body.stream.listen(
          (chunk) {
            if (finished) return;
            seen += chunk.length;
            if (seen > cap) {
              // Chunk penyeberang cap tidak diteruskan;
              // permintaan dibatalkan sungguhan.
              finished = true;
              timer.cancel();
              if (!token.isCancelled) token.cancel();
              sink.addError(
                const HutatsuExecutorTransportException(
                  HutatsuExecutorTransportErrorKind
                      .responseTooLarge,
                ),
              );
              unawaited(sink.close());
              unawaited(upstream?.cancel());
              return;
            }
            sink.add(chunk);
          },
          onError: (Object error) {
            if (finished) return;
            finished = true;
            timer.cancel();
            gate.cancel();
            if (!token.isCancelled) token.cancel();
            sink.addError(
              HutatsuExecutorTransportException(
                abortKind ??
                    (error
                            is HutatsuExecutorTransportException
                        ? error.kind
                        : HutatsuExecutorTransportErrorKind
                            .network),
              ),
            );
            unawaited(sink.close());
          },
          onDone: () {
            if (finished) return;
            finished = true;
            timer.cancel();
            unawaited(sink.close());
          },
          cancelOnError: true,
        );
      },
      onPause: () {
        upstream?.pause();
        gate.pause();
      },
      onResume: () {
        upstream?.resume();
        gate.release();
      },
      onCancel: () async {
        // Host membatalkan langganan (dispose/timeout/
        // cap lease): batalkan permintaan sungguhan.
        if (!finished) {
          finished = true;
          timer.cancel();
          gate.cancel();
          if (!token.isCancelled) token.cancel();
        }
        await upstream?.cancel();
      },
    );
    controller = sink;
    // Deadline/abort yang jatuh di antara header dan
    // body terpasang tetap menggagalkan stream.
    if (abortKind != null) failBody();

    return HutatsuExecutorHostFetchResponse(
      statusCode: statusCode,
      declaredLength: declaredLength,
      retryAfterSeconds: retryAfterSeconds,
      body: sink.stream,
    );
  }

  bool _urlAllowed(Uri url) {
    if (url.scheme != 'https' ||
        url.host.isEmpty ||
        url.userInfo.isNotEmpty ||
        url.hasFragment ||
        (url.hasPort && url.port != 443) ||
        hutatsuPluginIsBlacklistedHost(url.host)) {
      return false;
    }
    // Kanonik persis + query/path kredensial + host
    // privat/blacklist varian: classifier fondasi yang
    // sama dengan gate host, diperiksa ulang di sini.
    return hutatsuPluginCanonicalHttpsUrl(
          url.toString(),
          role: HutatsuPluginUrlRole.homepage,
        ) ==
        url.toString();
  }

  HutatsuExecutorTransportErrorKind _kindForDio(
    DioException error,
    HutatsuExecutorTransportErrorKind? abortKind,
  ) {
    if (abortKind != null) return abortKind;
    return switch (error.type) {
      DioExceptionType.cancel =>
        HutatsuExecutorTransportErrorKind.cancelled,
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout =>
        HutatsuExecutorTransportErrorKind.timedOut,
      DioExceptionType.badCertificate ||
      DioExceptionType.badResponse ||
      DioExceptionType.connectionError ||
      DioExceptionType.unknown =>
        HutatsuExecutorTransportErrorKind.network,
    };
  }

  /// Content-Length ketat: satu nilai digit saja
  /// (duplikat identik boleh, duplikat berbeda =
  /// penyelundupan header, gagal tertutup). Nilai
  /// raksasa di-clamp jauh di atas cap, bukan overflow.
  int? _declaredLength(Map<String, List<String>> headers) {
    final values = headers[Headers.contentLengthHeader];
    if (values == null || values.isEmpty) return null;
    final parts = <String>{
      for (final value in values)
        for (final part in value.split(',')) part.trim(),
    };
    if (parts.length != 1) {
      throw const HutatsuExecutorTransportException(
        HutatsuExecutorTransportErrorKind.network,
      );
    }
    final raw = parts.single;
    if (!RegExp(r'^[0-9]+$').hasMatch(raw)) {
      throw const HutatsuExecutorTransportException(
        HutatsuExecutorTransportErrorKind.network,
      );
    }
    if (raw.length > 15) return 1 << 62;
    return int.parse(raw);
  }

  /// Retry-After ketat: detik digit saja atau
  /// IMF-fixdate GMT persis; selain itu null (host
  /// tidak mengarang tunggu). Hasil di-cap 1 jam,
  /// tanggal lewat = 0.
  int? _retryAfterSeconds(
    Map<String, List<String>> headers,
  ) {
    final values = headers['retry-after'];
    if (values == null || values.isEmpty) return null;
    final distinct = values.map((v) => v.trim()).toSet();
    if (distinct.length != 1) return null;
    final raw = distinct.single;
    if (RegExp(r'^[0-9]+$').hasMatch(raw)) {
      if (raw.length > 10) {
        return hutatsuExecutorTransportMaxRetryAfterSeconds;
      }
      final seconds = int.parse(raw);
      return seconds >
              hutatsuExecutorTransportMaxRetryAfterSeconds
          ? hutatsuExecutorTransportMaxRetryAfterSeconds
          : seconds;
    }
    final date = _parseHttpDate(raw);
    if (date == null) return null;
    final diffMs =
        date.difference(_nowUtc()).inMilliseconds;
    if (diffMs <= 0) return 0;
    final seconds = (diffMs + 999) ~/ 1000;
    return seconds >
            hutatsuExecutorTransportMaxRetryAfterSeconds
        ? hutatsuExecutorTransportMaxRetryAfterSeconds
        : seconds;
  }

  static const Map<String, int> _months = {
    'Jan': 1,
    'Feb': 2,
    'Mar': 3,
    'Apr': 4,
    'May': 5,
    'Jun': 6,
    'Jul': 7,
    'Aug': 8,
    'Sep': 9,
    'Oct': 10,
    'Nov': 11,
    'Dec': 12,
  };
  static const Map<String, int> _weekdays = {
    'Mon': DateTime.monday,
    'Tue': DateTime.tuesday,
    'Wed': DateTime.wednesday,
    'Thu': DateTime.thursday,
    'Fri': DateTime.friday,
    'Sat': DateTime.saturday,
    'Sun': DateTime.sunday,
  };
  static final RegExp _httpDate = RegExp(
    r'^(Mon|Tue|Wed|Thu|Fri|Sat|Sun), ([0-9]{2}) '
    r'(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec) '
    r'([0-9]{4}) ([0-9]{2}):([0-9]{2}):([0-9]{2}) GMT$',
  );

  DateTime? _parseHttpDate(String raw) {
    final match = _httpDate.firstMatch(raw);
    if (match == null) return null;
    final day = int.parse(match.group(2)!);
    final month = _months[match.group(3)!]!;
    final year = int.parse(match.group(4)!);
    final hour = int.parse(match.group(5)!);
    final minute = int.parse(match.group(6)!);
    final second = int.parse(match.group(7)!);
    if (hour > 23 || minute > 59 || second > 60) {
      return null;
    }
    // Detik kabisat 60 dinyatakan 59: tidak mengarang
    // tunggu lebih lama dari yang hulu minta.
    final date = DateTime.utc(
      year,
      month,
      day,
      hour,
      minute,
      second == 60 ? 59 : second,
    );
    // Overflow tanggal (31 Feb dsb.) dan hari yang
    // tidak cocok = bukan HTTP-date sah.
    if (date.year != year ||
        date.month != month ||
        date.day != day ||
        date.weekday != _weekdays[match.group(1)!]) {
      return null;
    }
    return date;
  }
}

/// Keadaan gerbang satu permintaan: upstream di-pause
/// sampai [release], dihitung terhadap cap, dan
/// dibatalkan sungguhan saat cap lewat/ditolak/batal.
class _Gate {
  _Gate(this.cap);

  static const String extraKey = 'hutatsu.executorHost.gate';

  final int cap;
  int seen = 0;
  bool released = false;
  bool done = false;
  StreamSubscription<Uint8List>? subscription;
  StreamController<Uint8List>? sink;

  void release() {
    released = true;
    if (!done) subscription?.resume();
  }

  void pause() {
    if (!done) subscription?.pause();
  }

  void cancel() {
    if (done) return;
    done = true;
    unawaited(subscription?.cancel());
    final controller = sink;
    if (controller != null && !controller.isClosed) {
      unawaited(controller.close());
    }
  }
}

/// Pembungkus adapter: satu-satunya jalur body.
/// Tanpa gerbang di `extra` (bukan permintaan host)
/// body ditolak tertutup, tidak diteruskan.
class _GatedAdapter implements HttpClientAdapter {
  _GatedAdapter(this._inner);

  final HttpClientAdapter _inner;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final gate = options.extra[_Gate.extraKey];
    if (gate is! _Gate) {
      throw const HutatsuExecutorTransportException(
        HutatsuExecutorTransportErrorKind.invalidRequest,
      );
    }
    final inner = await _inner.fetch(
      options,
      requestStream,
      cancelFuture,
    );
    unawaited(
      cancelFuture?.then<void>(
        (_) => gate.cancel(),
        onError: (Object _) => gate.cancel(),
      ),
    );
    late final StreamController<Uint8List> controller;
    controller = StreamController<Uint8List>(
      onListen: () {
        gate.sink = controller;
        gate.subscription = inner.stream.listen(
          (chunk) {
            if (gate.done) return;
            gate.seen += chunk.length;
            if (gate.seen > gate.cap) {
              gate.done = true;
              unawaited(gate.subscription?.cancel());
              controller.addError(
                const HutatsuExecutorTransportException(
                  HutatsuExecutorTransportErrorKind
                      .responseTooLarge,
                ),
              );
              unawaited(controller.close());
              return;
            }
            controller.add(chunk);
          },
          onError: (Object error) {
            if (gate.done) return;
            gate.done = true;
            controller.addError(error);
            unawaited(controller.close());
          },
          onDone: () {
            if (gate.done) return;
            gate.done = true;
            unawaited(controller.close());
          },
          cancelOnError: true,
        );
        // Byte tidak mengalir sebelum transport
        // memutuskan status/Content-Length dan host
        // benar-benar melisten body.
        if (!gate.released) gate.subscription?.pause();
      },
      onCancel: () async {
        gate.done = true;
        await gate.subscription?.cancel();
      },
    );
    return ResponseBody(
      controller.stream,
      inner.statusCode,
      statusMessage: inner.statusMessage,
      isRedirect: inner.isRedirect,
      headers: inner.headers,
      redirects: inner.redirects,
    );
  }

  @override
  void close({bool force = false}) =>
      _inner.close(force: force);
}
