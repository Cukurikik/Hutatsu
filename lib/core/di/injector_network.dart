// Network-convention helpers split out of injector.dart
// (god-file ratchet). Pure request decoration, no
// registration; injector.dart re-exports the public name
// so existing callers and tests are unchanged.

import 'package:dio/dio.dart';

import '../app_config.dart';
import '../environment.dart';

/// Simkl requires these on every request — the API and the static data files
/// alike. Without them our traffic doesn't appear in their debug log at all,
/// so when something breaks on their side they have nothing to look at. The
/// `simkl-api-key` header is separate and stays at the call sites.
/// See https://api.simkl.org/conventions/headers.
void applySimklConventions(RequestOptions options) {
  final host = options.uri.host;
  if (host != Environment.simklApiHost && host != Environment.simklDataHost) {
    return;
  }
  options.queryParameters = {
    ...options.queryParameters,
    'client_id': Environment.simklClientId,
    'app-name': Environment.simklAppName,
    'app-version': kAppVersion,
  };
  options.headers['User-Agent'] = '$kAppName/$kAppVersion';
}
