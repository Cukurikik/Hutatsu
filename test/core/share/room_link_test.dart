import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/share/room_link.dart';

void main() {
  group('RoomLink.parse (P8)', () {
    test('accepts the emitted shape, upper-cases the code', () {
      expect(RoomLink.parse(Uri.parse('hutatsu://room/ABC234')), 'ABC234');
      expect(RoomLink.parse(Uri.parse('hutatsu://room/abc234')), 'ABC234');
      expect(RoomLink.parse(Uri.parse('${'zan'}getsu://room/XYZ789')), isNull);
    });

    test('deepLink round-trips and refuses non-codes', () {
      expect(RoomLink.deepLink('abc234'), 'hutatsu://room/ABC234');
      expect(RoomLink.parse(Uri.parse(RoomLink.deepLink('abc234')!)), 'ABC234');
      expect(RoomLink.deepLink('ABC23'), isNull);
      expect(RoomLink.deepLink('ABC2345'), isNull);
      expect(RoomLink.deepLink('ABCI01'), isNull); // lookalikes never emitted
    });

    test('rejects smuggling shapes whole', () {
      for (final raw in [
        'hutatsu://room/',
        'hutatsu://room/ABC234/extra',
        'hutatsu://room/ABC234?next=https://evil.example',
        'hutatsu://room/ABC234#frag',
        'hutatsu://user@room/ABC234',
        'hutatsu://room:8443/ABC234',
        'hutatsu://room/ABCI01',
        'hutatsu://open/ABC234',
        'https://room/ABC234',
      ]) {
        expect(RoomLink.parse(Uri.parse(raw)), isNull, reason: raw);
      }
    });
  });

  group('isBrokenAppLink safe fallback (P8)', () {
    test('unclaimed app-scheme links fall back honestly', () {
      for (final raw in [
        'hutatsu://unknown-host/x',
        'hutatsu://open', // malformed share link, no payload
        'hutatsu://room/NOPE',
        'hutatsu://share?forged=1',
        'hutatsu://continue/evil',
        'hutatsu-remote://other',
      ]) {
        expect(isBrokenAppLink(Uri.parse(raw)), isTrue, reason: raw);
      }
    });

    test('tracker OAuth hosts are never refused here', () {
      for (final host in ['anilist-auth', 'mal-auth', 'auth', 'mangabaka-auth']) {
        expect(isBrokenAppLink(Uri.parse('hutatsu://$host?code=x')), isFalse, reason: host);
      }
    });

    test('provider sign-in callback never draws the blocked toast', () {
      // Cold start (initial link) and warm start (link stream) both
      // funnel into OpenLinkService._route, whose only toast for an
      // unclaimed link is gated on isBrokenAppLink. The callback
      // shapes supabase_flutter returns (query code / fragment
      // tokens) must all stay silent here.
      for (final raw in [
        'hutatsu://auth-callback',
        'hutatsu://auth-callback?code=abc',
        'hutatsu://auth-callback#access_token=x&refresh_token=y',
      ]) {
        expect(isBrokenAppLink(Uri.parse(raw)), isFalse, reason: raw);
      }
    });

    test('foreign schemes are not ours to judge', () {
      for (final raw in [
        'https://example.com/open/?s=x',
        'file:///sdcard/movie.mkv',
        'content://media/external/video/1',
        'discord-0://callback',
      ]) {
        expect(isBrokenAppLink(Uri.parse(raw)), isFalse, reason: raw);
      }
    });
  });

  test('manifest registers every hutatsu host Dart handles (P8 gate)', () {
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    for (final host in ['open', 'room', 'pair', 'continue', 'search', 'share']) {
      expect(
        manifest.contains('android:scheme="hutatsu" android:host="$host"'),
        isTrue,
        reason: 'hutatsu://$host handled in Dart but not in manifest',
      );
    }
    expect(
      manifest.contains('android:scheme="hutatsu-remote" android:host="remote"'),
      isTrue,
    );
  });

  test('manifest disables Flutter built-in deep linking (R4 gate)', () {
    // app_links -> OpenLinkService owns every hutatsu:// link, as
    // on iOS. Without this opt-out Flutter >=3.27 also feeds path
    // links (hutatsu://room/CODE, hutatsu://auth/simkl) to the
    // Navigator as named routes that do not exist, raising
    // unknown-route on cold start and pushRoute on warm start.
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final mainActivity = RegExp(
      r'<activity\s+android:name="\.MainActivity"[\s\S]*?</activity>',
    ).firstMatch(manifest);
    expect(mainActivity, isNotNull, reason: 'MainActivity block missing');
    expect(
      mainActivity!.group(0),
      contains('android:name="flutter_deeplinking_enabled"'),
    );
    expect(
      RegExp(
        r'flutter_deeplinking_enabled"\s+android:value="false"',
      ).hasMatch(mainActivity.group(0)!),
      isTrue,
      reason: 'built-in deep linking must stay disabled on MainActivity',
    );
  });
}
