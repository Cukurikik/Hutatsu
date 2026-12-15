import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hutatsu/core/environment.dart';
import 'package:hutatsu/core/supabase/auth_route.dart';

// R61 contract (replaces the pre-R61 manifest contract on purpose): sign-in
// lives on the owner's Supabase project. The previous backend's routing
// manifest is never fetched, a device cached on the old `vps` authority
// moves to the owner project, and a corrupted legacy cache lands there too
// instead of locking the app. The legacy cache is removed after one read.

String anonKey([String role = 'anon']) =>
    'header.${base64Url.encode(utf8.encode(jsonEncode({'role': role})))}.signature';

String legacyCache({
  int generation = 1,
  String authority = 'vps',
  String? key,
}) => jsonEncode({
  'schema': 1,
  'generation': generation,
  'authority': authority,
  'anonKey': key ?? anonKey(),
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  AuthRouteResolver resolver() => AuthRouteResolver(preferences: prefs);

  test('no legacy cache resolves to the owner project', () async {
    final decision = await resolver().resolve();
    expect(decision.route.url, Environment.supabaseUrl);
    expect(decision.route.anonKey, Environment.supabaseAnonKey);
    expect(decision.route.authority, 'cloud');
    expect(decision.changed, isFalse);
  });

  test('device cached on vps moves to the owner project', () async {
    await prefs.setString(AuthRouteResolver.cacheKey, legacyCache());
    final decision = await resolver().resolve();
    expect(decision.route.authority, 'cloud');
    expect(decision.route.url, Environment.supabaseUrl);
    expect(decision.changed, isTrue);
    expect(prefs.getString(AuthRouteResolver.cacheKey), isNull);
  });

  test('newer legacy generation cannot keep a device on vps', () async {
    await prefs.setString(
      AuthRouteResolver.cacheKey,
      legacyCache(generation: 99),
    );
    final decision = await resolver().resolve();
    expect(decision.route.authority, 'cloud');
    expect(decision.changed, isTrue);
  });

  test('legacy cloud cache needs no transition check', () async {
    await prefs.setString(
      AuthRouteResolver.cacheKey,
      legacyCache(authority: 'cloud'),
    );
    final decision = await resolver().resolve();
    expect(decision.route.authority, 'cloud');
    expect(decision.changed, isFalse);
    expect(prefs.getString(AuthRouteResolver.cacheKey), isNull);
  });

  test('corrupted legacy cache lands on the owner project', () async {
    await prefs.setString(AuthRouteResolver.cacheKey, '{broken');
    final decision = await resolver().resolve();
    expect(decision.route.authority, 'cloud');
    expect(decision.changed, isTrue);
    expect(prefs.getString(AuthRouteResolver.cacheKey), isNull);
  });

  test('oversized legacy cache lands on the owner project', () async {
    await prefs.setString(AuthRouteResolver.cacheKey, 'x' * 17000);
    final decision = await resolver().resolve();
    expect(decision.route.authority, 'cloud');
    expect(decision.changed, isTrue);
  });

  test('legacy cache with a secret key is not trusted', () async {
    await prefs.setString(
      AuthRouteResolver.cacheKey,
      legacyCache(key: 'sb_secret_invalid'),
    );
    final decision = await resolver().resolve();
    expect(decision.route.authority, 'cloud');
    expect(decision.route.anonKey, Environment.supabaseAnonKey);
  });

  test('legacy cache with a service-role key is not trusted', () async {
    await prefs.setString(
      AuthRouteResolver.cacheKey,
      legacyCache(key: anonKey('service_role')),
    );
    final decision = await resolver().resolve();
    expect(decision.route.authority, 'cloud');
    expect(decision.route.anonKey, Environment.supabaseAnonKey);
  });

  test('legacy cache with unknown authority is not trusted', () async {
    await prefs.setString(
      AuthRouteResolver.cacheKey,
      legacyCache(authority: 'https://invalid.example'),
    );
    final decision = await resolver().resolve();
    expect(decision.route.authority, 'cloud');
    expect(decision.changed, isTrue);
  });

  test('legacy cache with unknown schema is not trusted', () async {
    await prefs.setString(
      AuthRouteResolver.cacheKey,
      jsonEncode({
        'schema': 2,
        'generation': 1,
        'authority': 'vps',
        'anonKey': anonKey(),
      }),
    );
    final decision = await resolver().resolve();
    expect(decision.route.authority, 'cloud');
    expect(decision.changed, isTrue);
  });

  test('second launch after migration reports no change', () async {
    await prefs.setString(AuthRouteResolver.cacheKey, legacyCache());
    expect((await resolver().resolve()).changed, isTrue);
    final decision = await resolver().resolve();
    expect(decision.route.authority, 'cloud');
    expect(decision.changed, isFalse);
  });

  test('cloud route is the owner project with a publishable key', () {
    expect(AuthRoute.cloud.authority, 'cloud');
    expect(AuthRoute.cloud.generation, 0);
    expect(
      Uri.parse(AuthRoute.cloud.url).host,
      'zibmauudqtmuxfudfuyc.supabase.co',
    );
    expect(AuthRoute.cloud.anonKey, startsWith('sb_publishable_'));
  });

  test('parse still accepts a publishable-key legacy cache', () {
    final route = AuthRoute.parse(
      legacyCache(authority: 'cloud', key: 'sb_publishable_public-test-key'),
    );
    expect(route.authority, 'cloud');
  });

  test('parse rejects invalid generation and extra fields', () {
    expect(
      () => AuthRoute.parse(legacyCache(generation: 0)),
      throwsFormatException,
    );
    expect(
      () => AuthRoute.parse(
        jsonEncode({
          'schema': 1,
          'generation': 1,
          'authority': 'vps',
          'anonKey': anonKey(),
          'url': 'https://invalid.example',
        }),
      ),
      throwsFormatException,
    );
  });

  test('resolver never fetches a routing manifest', () {
    final source = File(
      'lib/core/supabase/auth_route.dart',
    ).readAsStringSync();
    expect(source.contains('auth-routing'), isFalse);
    expect(source.contains('package:http'), isFalse);
  });
}
