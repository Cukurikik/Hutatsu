import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/tv/tv_capabilities.dart';
import 'package:hutatsu/core/tv/tv_native_contract.dart';
import 'package:hutatsu/core/tv/tv_playback_prefs.dart';
import 'package:hutatsu/core/tv/watch_next_payload.dart';

const tvCaps = TvCapabilities(
  isTv: true,
  refreshRatesHz: [23.976, 24, 25, 50, 59.94, 60, 120],
  hdrFormats: {TvHdrFormat.sdr, TvHdrFormat.hdr10},
  passthroughCodecs: {TvAudioCodec.ac3, TvAudioCodec.eac3},
  watchNextSupported: true,
);

const allOn = TvPlaybackChoices(
  matchFrameRate: true,
  preferHdr: true,
  audioPassthrough: true,
  watchNextOptIn: true,
);

WatchNextCandidate candidate({
  String id = 'show-1',
  String title = 'A Show',
  bool? isAdult = false,
  String? deepLink = 'hutatsu://watch/show-1',
  double? progressFraction = 0.4,
  String? posterUrl = 'https://cdn.example/poster.jpg',
  String? subtitle,
}) => WatchNextCandidate(
  id: id,
  title: title,
  isAdult: isAdult,
  deepLink: deepLink,
  progressFraction: progressFraction,
  posterUrl: posterUrl,
  subtitle: subtitle,
);

WatchNextGate gate({
  bool identityLoaded = true,
  bool isKids = false,
  bool incognito = false,
  TvCapabilities capabilities = tvCaps,
  TvPlaybackChoices choices = allOn,
}) => WatchNextGate(
  identityLoaded: identityLoaded,
  isKids: isKids,
  incognito: incognito,
  capabilities: capabilities,
  choices: choices,
);

void main() {
  group('capability parsing fails closed', () {
    test('non-map and garbage yield unknown', () {
      expect(TvCapabilities.fromNativeMap(null).isTv, isNull);
      expect(TvCapabilities.fromNativeMap('tv').refreshRatesHz, isEmpty);
      final caps = TvCapabilities.fromNativeMap({
        'isTv': 'yes',
        'refreshRatesHz': [24, 'fast', -60, 9999, double.nan, 24],
        'hdrFormats': ['hdr10', 'bogus', 'unknown', 42],
        'passthroughCodecs': ['eac3', 'pcm', 'unknown'],
        'watchNextSupported': 1,
      });
      expect(caps.isTv, isNull);
      expect(caps.refreshRatesHz, [24]);
      expect(caps.hdrFormats, {TvHdrFormat.hdr10});
      expect(caps.passthroughCodecs, {TvAudioCodec.eac3});
      expect(caps.watchNextSupported, isNull);
    });
  });

  group('24p refresh matching', () {
    test('23.976 content matches 23.976 before 120', () {
      expect(matchRefreshRate(23.976, tvCaps.refreshRatesHz), 23.976);
    });
    test('24 content matches 24, and 120 when only multiples exist', () {
      expect(matchRefreshRate(24, tvCaps.refreshRatesHz), 24);
      expect(matchRefreshRate(24, [60, 120]), 120);
    });
    test('23.976 content accepts a 24.000 display pairing', () {
      expect(matchRefreshRate(23.976, [24, 60]), 24);
    });
    test('near misses and unknown fps never match', () {
      expect(matchRefreshRate(24, [25, 50, 60]), isNull);
      expect(matchRefreshRate(0, tvCaps.refreshRatesHz), isNull);
      expect(matchRefreshRate(double.nan, tvCaps.refreshRatesHz), isNull);
    });
  });

  group('playback plan', () {
    test('unknown capabilities plan nothing and claim nothing', () {
      final plan = planTvPlayback(
        capabilities: TvCapabilities.unknown,
        choices: allOn,
        contentFps: 23.976,
        contentHdr: TvHdrFormat.hdr10,
        contentAudio: TvAudioCodec.eac3,
      );
      expect(plan.targetRefreshHz, isNull);
      expect(plan.hdr, TvHdrDecision.unknownNoClaim);
      expect(plan.audio, TvAudioDecision.decodePcm);
    });

    test('safe defaults never switch, prefer HDR or pass through', () {
      final plan = planTvPlayback(
        capabilities: tvCaps,
        choices: TvPlaybackChoices.safeDefaults,
        contentFps: 24,
        contentHdr: TvHdrFormat.hdr10,
        contentAudio: TvAudioCodec.eac3,
      );
      expect(plan.targetRefreshHz, isNull);
      expect(plan.hdr, TvHdrDecision.useSdr);
      expect(plan.audio, TvAudioDecision.decodePcm);
    });

    test('opted-in known TV gets 24p + HDR10 + passthrough', () {
      final plan = planTvPlayback(
        capabilities: tvCaps,
        choices: allOn,
        contentFps: 23.976,
        contentHdr: TvHdrFormat.hdr10,
        contentAudio: TvAudioCodec.eac3,
      );
      expect(plan.targetRefreshHz, 23.976);
      expect(plan.hdr, TvHdrDecision.useHdr);
      expect(plan.audio, TvAudioDecision.passthrough);
    });

    test('unsupported HDR format and codec fall back honestly', () {
      final plan = planTvPlayback(
        capabilities: tvCaps,
        choices: allOn,
        contentFps: 24,
        contentHdr: TvHdrFormat.dolbyVision,
        contentAudio: TvAudioCodec.trueHd,
      );
      expect(plan.hdr, TvHdrDecision.useSdr);
      expect(plan.audio, TvAudioDecision.decodePcm);
      expect(plan.reasons, contains('hdr-format-unsupported'));
      expect(plan.reasons, contains('passthrough-unreported'));
    });

    test('unknown content facts claim nothing', () {
      final plan = planTvPlayback(capabilities: tvCaps, choices: allOn);
      expect(plan.targetRefreshHz, isNull);
      expect(plan.hdr, TvHdrDecision.unknownNoClaim);
      expect(plan.audio, TvAudioDecision.decodePcm);
    });
  });

  group('watch next gate', () {
    test('identity, Kids, incognito and opt-in each block alone', () {
      final candidates = [candidate()];
      expect(
        buildWatchNextEntries(
          gate: gate(identityLoaded: false),
          candidates: candidates,
        ),
        isEmpty,
      );
      expect(
        buildWatchNextEntries(gate: gate(isKids: true), candidates: candidates),
        isEmpty,
      );
      expect(
        buildWatchNextEntries(
          gate: gate(incognito: true),
          candidates: candidates,
        ),
        isEmpty,
      );
      expect(
        buildWatchNextEntries(
          gate: gate(choices: TvPlaybackChoices.safeDefaults),
          candidates: candidates,
        ),
        isEmpty,
      );
      expect(
        buildWatchNextEntries(
          gate: gate(capabilities: TvCapabilities.unknown),
          candidates: candidates,
        ),
        isEmpty,
      );
    });

    test('adult and adult-unknown titles never publish', () {
      final entries = buildWatchNextEntries(
        gate: gate(),
        candidates: [
          candidate(id: 'a', isAdult: true),
          candidate(id: 'b', isAdult: null),
          candidate(id: 'c', isAdult: false),
        ],
      );
      expect(entries.map((e) => e.id), ['c']);
    });

    test('sanitises titles, links, posters, progress; dedupes; caps', () {
      final entries = buildWatchNextEntries(
        gate: gate(),
        candidates: [
          candidate(
            id: 'x',
            title: '  Evil\u202eTitle\nHere  ',
            posterUrl: 'http://insecure.example/p.jpg',
            progressFraction: -1,
          ),
          candidate(id: 'x', title: 'Duplicate'),
          candidate(id: 'y', deepLink: 'https://evil.example/watch'),
          candidate(id: 'z', deepLink: 'hutatsu://auth/callback'),
          candidate(id: 'tok', deepLink: 'hutatsu://watch/x?token=secret'),
          candidate(id: 'done', progressFraction: 0.95),
          candidate(id: 'nan', progressFraction: double.nan),
          for (var i = 0; i < 30; i++) candidate(id: 's$i'),
        ],
      );
      expect(entries.first.title, 'EvilTitle Here');
      expect(entries.first.posterUrl, isNull);
      expect(entries.first.progressFraction, 0);
      expect(entries.map((e) => e.id), isNot(contains('y')));
      expect(entries.map((e) => e.id), isNot(contains('z')));
      expect(entries.map((e) => e.id), isNot(contains('tok')));
      expect(entries.map((e) => e.id), isNot(contains('done')));
      expect(entries.map((e) => e.id), isNot(contains('nan')));
      expect(entries.length, kWatchNextMaxEntries);
    });
  });

  group('native contract fallback is honest', () {
    test('missing handler yields unknown caps and failed publish', () async {
      final client = TvNativeClient(
        invoker: (method, args) async => throw Exception('no handler'),
      );
      expect((await client.probeCapabilities()).isTv, isNull);
      expect(await client.publishWatchNext(const []), isFalse);
      expect(await client.clearWatchNext(), isFalse);
    });

    test('positive ack and probe map round-trip', () async {
      Object? seenArgs;
      final client = TvNativeClient(
        invoker: (method, args) async {
          seenArgs = args;
          if (method == 'getCapabilities') {
            return {
              'isTv': true,
              'refreshRatesHz': [24, 60],
              'hdrFormats': ['hdr10'],
              'passthroughCodecs': ['ac3'],
              'watchNextSupported': true,
            };
          }
          return true;
        },
      );
      final caps = await client.probeCapabilities();
      expect(caps.isKnownTv, isTrue);
      expect(caps.refreshRatesHz, [24, 60]);
      final entries = buildWatchNextEntries(
        gate: gate(),
        candidates: [candidate()],
      );
      expect(await client.publishWatchNext(entries), isTrue);
      final args = seenArgs as Map;
      expect(args['version'], kTvContractVersion);
      expect((args['entries'] as List).single['title'], 'A Show');
    });

    test('non-true ack is not a success', () async {
      final client = TvNativeClient(invoker: (m, a) async => 'ok');
      expect(await client.publishWatchNext(const []), isFalse);
    });
  });

  group('per-profile prefs', () {
    late Directory dir;
    var profile = 'default';
    var owner = 'owner-a';

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('tv_prefs');
      Hive.init(dir.path);
      await TvPlaybackPrefs.init();
      profile = 'default';
      owner = 'owner-a';
    });

    tearDown(() async {
      await Hive.deleteFromDisk();
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    TvPlaybackPrefs prefs() => TvPlaybackPrefs(
      currentProfileId: () => profile,
      ownerId: () => owner,
    );

    test('defaults are safe and choices persist per profile', () async {
      expect(prefs().choices.watchNextOptIn, isFalse);
      await prefs().setWatchNextOptIn(true);
      await prefs().setMatchFrameRate(true);
      expect(prefs().choices.watchNextOptIn, isTrue);
      profile = 'kids-1';
      expect(prefs().choices.watchNextOptIn, isFalse);
      expect(prefs().choices.matchFrameRate, isFalse);
    });

    test('another account does not inherit the opt-in', () async {
      await prefs().setAudioPassthrough(true);
      owner = 'owner-b';
      expect(prefs().choices.audioPassthrough, isFalse);
    });

    test('unloaded identity reads safe and writes are dropped', () async {
      owner = '';
      await prefs().setWatchNextOptIn(true);
      expect(prefs().choices.watchNextOptIn, isFalse);
      owner = 'owner-a';
      expect(prefs().choices.watchNextOptIn, isFalse);
    });

    test('clear drops the current profile choices', () async {
      await prefs().setPreferHdr(true);
      await prefs().clearCurrentProfile();
      expect(prefs().choices.preferHdr, isFalse);
    });
  });
}
