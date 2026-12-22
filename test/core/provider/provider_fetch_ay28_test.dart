import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/network/public_https_url.dart';

/// AY28 RB2: a regular JS provider/extractor fetch is third-party
/// code choosing the URL. It must not reach loopback/LAN/cloud
/// metadata (SSRF), must not carry Hutatsu's own credentials
/// (TMDB api_key / AniList / Simkl conventions), and its URL must
/// not be logged (it can carry a session token). The Nuvio
/// scraper lane already had all three; the provider lane did not.
void main() {
  group('isPublicHttpUrl (provider fetch boundary)', () {
    test('public http/https stream and catalogue hosts pass', () {
      for (final url in [
        'https://example.com/watch/1',
        'http://cdn.example.com:8080/v/playlist.m3u8',
        'https://api.themoviedb.org/3/search/movie?query=x',
        'https://8.8.8.8/x',
      ]) {
        expect(isPublicHttpUrl(Uri.parse(url)), isTrue, reason: url);
      }
    });

    test('loopback, LAN, link-local and metadata targets are refused', () {
      for (final url in [
        'http://127.0.0.1/admin',
        'https://localhost:8443/x',
        'http://192.168.1.1/router',
        'http://10.0.0.5/x',
        'http://172.16.0.1/x',
        'http://169.254.169.254/latest/meta-data/',
        'https://metadata.google.internal/computeMetadata/v1/',
        'http://[::1]/x',
        'http://[fe80::1]/x',
        'https://nas.local/x',
        'https://router/admin',
        'http://2130706433/x',
      ]) {
        expect(isPublicHttpUrl(Uri.parse(url)), isFalse, reason: url);
      }
    });

    test('non-http schemes and embedded userinfo are refused', () {
      for (final url in [
        'file:///etc/passwd',
        'ftp://example.com/x',
        'https://user:pass@example.com/x',
      ]) {
        expect(isPublicHttpUrl(Uri.parse(url)), isFalse, reason: url);
      }
    });
  });

  group('provider fetch wiring pins', () {
    final manager =
        File('lib/core/provider/provider_manager.dart').readAsStringSync();
    final injector = File('lib/core/di/injector.dart').readAsStringSync();
    final fallback =
        File('lib/core/metadata/tmdb_fallback.dart').readAsStringSync();
    final aniListPolicy = File('lib/core/anilist/anilist_network_policy.dart')
        .readAsStringSync();

    test('provider fetch is marked so app credentials never attach', () {
      expect(manager, contains("'hutatsu.providerFetch': true"));
      expect(injector, contains("options.extra['hutatsu.providerFetch']"));
      expect(fallback, contains("o.extra['hutatsu.providerFetch']"));
      expect(aniListPolicy, contains("'hutatsu.providerFetch'"));
    });

    test('provider fetch validates the public-http boundary per hop', () {
      expect(manager, contains('isPublicHttpUrl'));
      // Redirects are followed by hand so every hop is
      // re-validated; Dio-internal following cannot be.
      expect(manager, contains('followRedirects: false'));
    });

    test('provider fetch logs carry no URL and no raw error', () {
      expect(manager, isNot(contains(r"'[fetch] $method $url")));
      expect(manager, isNot(contains(r"'[fetch] FAILED $e'")));
      expect(manager, isNot(contains(r"B $url'")));
    });
  });
}
