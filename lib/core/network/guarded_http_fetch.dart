import 'package:dio/dio.dart';

import 'public_https_url.dart';

/// JUNI-SEC2: one response-reading fetch for third-party-chosen
/// URLs (LNReader plugin fetch + plugin-code download). The
/// initial URL and every redirect hop must be a public
/// http/https host; redirects are followed by hand so a
/// private/loopback/link-local target is refused BEFORE its
/// body is read, never after. Sensitive headers are stripped
/// when a redirect crosses hosts. Status is never thrown —
/// fetch() semantics: the caller inspects it.
Future<Response<String>> guardedPublicHttpFetch(
  Dio dio,
  String url, {
  String method = 'GET',
  Map<String, String> headers = const {},
  Object? body,
  int maxRedirects = 5,
}) async {
  final parsed = Uri.tryParse(url);
  if (parsed == null || !isPublicHttpUrl(parsed)) {
    throw StateError('Fetch blocked: non-public URL');
  }
  var current = parsed;
  var currentMethod = method.toUpperCase();
  Object? currentBody = body;
  var currentHeaders = headers;
  for (var hop = 0; ; hop++) {
    final res = await dio.requestUri<String>(
      current,
      data: currentBody,
      options: Options(
        method: currentMethod,
        headers: currentHeaders,
        responseType: ResponseType.plain,
        followRedirects: false,
        validateStatus: (_) => true,
      ),
    );
    final status = res.statusCode ?? 0;
    final location = res.headers.value('location');
    final isRedirect =
        status >= 300 &&
        status < 400 &&
        location != null &&
        location.isNotEmpty;
    if (!isRedirect) return res;
    if (hop >= maxRedirects) {
      throw StateError('Fetch blocked: too many redirects');
    }
    final next = current.resolve(location);
    if (!isPublicHttpUrl(next)) {
      throw StateError('Fetch blocked: non-public redirect');
    }
    if (next.host.toLowerCase() != current.host.toLowerCase()) {
      currentHeaders = {
        for (final e in currentHeaders.entries)
          if (!const {
            'authorization',
            'cookie',
            'proxy-authorization',
          }.contains(e.key.toLowerCase()))
            e.key: e.value,
      };
    }
    if (status == 303 ||
        ((status == 301 || status == 302) &&
            currentMethod != 'GET' &&
            currentMethod != 'HEAD')) {
      currentMethod = 'GET';
      currentBody = null;
    }
    current = next;
  }
}
