import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin.dart';

final artifactBytes = utf8.encode('artefak-plugin-cast-fixture');
final artifactHash = hutatsuPluginSha256Hex(artifactBytes);

Map<String, dynamic> castBlock({
  List<Object?>? targets,
  Object? defaultTargetId = 'tv-ruang-tamu',
}) {
  return {
    'targets': targets ??
        [
          {
            'id': 'tv-ruang-tamu',
            'label': 'TV Ruang Tamu',
            'protocol': 'googleCast',
            'maxWidth': 3840,
            'maxHeight': 2160,
            'maxFps': 60,
            'maxBitrateKbps': 50000,
            'containers': ['hls', 'mp4'],
            'subtitleFormats': ['vtt', 'srt'],
            'hdr': true,
          },
          {
            'id': 'speaker-dapur',
            'label': 'Speaker Dapur',
            'protocol': 'dlna',
            'maxWidth': 1920,
            'maxHeight': 1080,
            'maxFps': 30,
            'containers': ['mp4'],
            'subtitleFormats': <String>[],
          },
        ],
    'defaultTargetId': defaultTargetId,
  };
}

Map<String, dynamic> entryJson({
  String kind = 'cast',
  List<Object?> hooks = const ['castProvide'],
  Map<String, dynamic>? cast,
  bool includeCast = true,
}) {
  return {
    'schemaVersion': 1,
    'id': 'contoh.cast',
    'version': '1.0.0',
    'kind': kind,
    'runtime': 'declarative',
    'hooks': hooks,
    if (includeCast) 'cast': cast ?? castBlock(),
  };
}

List<int> entryBytesOf([Map<String, dynamic>? map]) =>
    utf8.encode(jsonEncode(map ?? entryJson()));

HutatsuPluginManifest manifest({
  List<int>? entry,
  bool nsfw = false,
  List<HutatsuPluginCapability> capabilities = const [
    HutatsuPluginCapability.castProvide,
  ],
}) {
  return HutatsuPluginManifest(
    schemaVersion: 1,
    id: 'contoh.cast',
    name: 'Contoh Cast',
    version: '1.0.0',
    kind: HutatsuPluginKind.cast,
    capabilities: capabilities,
    entryUrl: 'https://plugins.example.com/cast/entry.json',
    artifactUrl: 'https://cdn.example.com/cast.zip',
    sha256: artifactHash,
    entrySha256: hutatsuPluginSha256Hex(entry ?? entryBytesOf()),
    nsfw: nsfw,
    minAppVersion: '2.3.0',
  );
}

HutatsuPluginGateContext context({
  bool identityLoaded = true,
  bool isKids = false,
  bool isIncognito = false,
  bool adultToggle18 = false,
  Set<HutatsuPluginCapability> approved = const {
    HutatsuPluginCapability.castProvide,
  },
}) {
  return HutatsuPluginGateContext(
    identityLoaded: identityLoaded,
    isKids: isKids,
    isIncognito: isIncognito,
    adultToggle18: adultToggle18,
    currentAppVersion: '2.3.7',
    approvedCapabilities: approved,
  );
}

HutatsuPluginDeclarativePlan loadPlan({
  HutatsuPluginGateContext? ctx,
  HutatsuPluginManifest? plugin,
  List<int>? entry,
}) {
  final effective = plugin ?? manifest(entry: entry);
  final result = hutatsuPluginPrepareExecution(
    ctx ?? context(),
    HutatsuPluginExecutionRequest(
      manifest: effective,
      artifactBytes: artifactBytes,
      entryBytes: entry ?? entryBytesOf(),
      consentBinding: HutatsuPluginConsentBinding.fromManifest(effective),
      enabledForProfile: true,
    ),
    phase: HutatsuPluginExecutionPhase.load,
  );
  expect(result.isAllowed, isTrue, reason: result.message);
  return result.plan!;
}

HutatsuPluginCastMedia media({
  String url = 'https://cdn.example.com/film/master.m3u8',
  HutatsuPluginCastContainer container = HutatsuPluginCastContainer.hls,
  String? title = 'Film Contoh',
  String? posterUrl = 'https://cdn.example.com/poster.jpg',
  bool nsfw = false,
  List<HutatsuPluginCastSubtitle> subtitles = const [],
  int? width = 1920,
  int? height = 1080,
  int? fps = 24,
  int? bitrateKbps = 8000,
  bool hdr = false,
}) {
  return HutatsuPluginCastMedia(
    url: url,
    container: container,
    title: title,
    posterUrl: posterUrl,
    nsfw: nsfw,
    subtitles: subtitles,
    startMs: 60000,
    durationMs: 3600000,
    width: width,
    height: height,
    fps: fps,
    bitrateKbps: bitrateKbps,
    hdr: hdr,
  );
}

const discoveryOk = HutatsuPluginCastDiscovery(
  state: HutatsuPluginCastDiscoveryState.connected,
  protocol: HutatsuPluginCastProtocol.googleCast,
  deviceLabel: 'TV Ruang Tamu',
);

HutatsuPluginCastResult planSession({
  HutatsuPluginGateContext? ctx,
  HutatsuPluginDeclarativePlan? plan,
  HutatsuPluginCastMedia? mediaValue,
  HutatsuPluginCastDiscovery discovery = discoveryOk,
  String? targetId,
}) {
  return hutatsuPluginPlanCastSession(
    context: ctx ?? context(),
    plan: plan ?? loadPlan(),
    media: mediaValue ?? media(),
    discovery: discovery,
    targetId: targetId,
  );
}

void main() {
  group('kemampuan + manifest cast', () {
    test('castProvide sensitif dan hanya untuk kind cast', () {
      expect(HutatsuPluginCapability.castProvide.isSensitive, isTrue);
      expect(
        HutatsuPluginCapability.castProvide.allowedKinds,
        {HutatsuPluginKind.cast},
      );
      expect(
        hutatsuPluginCapabilityFromWire('castProvide'),
        HutatsuPluginCapability.castProvide,
      );
      expect(hutatsuPluginKindFromWire('cast'), HutatsuPluginKind.cast);
    });

    test('manifest cast lolos parser, kind lain ditolak', () {
      Map<String, dynamic> map(String kind) => {
            'schemaVersion': 1,
            'id': 'contoh.cast',
            'name': 'Contoh Cast',
            'version': '1.0.0',
            'kind': kind,
            'capabilities': ['castProvide'],
            'entry': 'https://plugins.example.com/cast/entry.json',
            'artifact': 'https://cdn.example.com/cast.zip',
            'sha256': artifactHash,
            'entrySha256': hutatsuPluginSha256Hex(entryBytesOf()),
            'nsfw': false,
            'minAppVersion': '2.3.0',
          };
      expect(hutatsuPluginParseManifest(jsonEncode(map('cast'))).isOk,
          isTrue);
      expect(hutatsuPluginParseManifest(jsonEncode(map('player'))).isOk,
          isFalse);
    });
  });

  group('entry profil cast deklaratif', () {
    test('entry cast sah terparse dengan profil lengkap', () {
      final result = hutatsuPluginParseEntry(entryBytesOf());
      expect(result.isOk, isTrue);
      final profile = result.entry!.castProfile!;
      expect(profile.targets, hasLength(2));
      expect(profile.defaultTarget.id, 'tv-ruang-tamu');
      expect(profile.defaultTarget.hdr, isTrue);
      expect(
        profile.targetById('speaker-dapur')!.protocol,
        HutatsuPluginCastProtocol.dlna,
      );
      expect(profile.targetById('tidak-ada'), isNull);
    });

    test('kind cast tanpa blok cast ditolak', () {
      final result =
          hutatsuPluginParseEntry(entryBytesOf(entryJson(includeCast: false)));
      expect(result.reject, HutatsuPluginEntryReject.badCast);
    });

    test('blok cast pada kind lain ditolak', () {
      final result = hutatsuPluginParseEntry(
        entryBytesOf(entryJson(kind: 'player', hooks: ['playbackProvide'])),
      );
      expect(result.reject, HutatsuPluginEntryReject.badCast);
    });

    test('profil tanpa hook castProvide ditolak', () {
      final result = hutatsuPluginParseEntry(
        entryBytesOf(entryJson(hooks: ['ownStorage'])),
      );
      expect(result.reject, HutatsuPluginEntryReject.badCast);
    });

    test('target duplikat, default asing, dan daftar kosong ditolak', () {
      final dup = castBlock();
      (dup['targets'] as List).add({
        'id': 'tv-ruang-tamu',
        'label': 'Duplikat',
        'protocol': 'airPlay',
        'maxWidth': 1920,
        'maxHeight': 1080,
        'maxFps': 30,
        'containers': ['mp4'],
        'subtitleFormats': <String>[],
      });
      expect(
        hutatsuPluginParseEntry(entryBytesOf(entryJson(cast: dup))).reject,
        HutatsuPluginEntryReject.badCast,
      );
      expect(
        hutatsuPluginParseEntry(
          entryBytesOf(
            entryJson(cast: castBlock(defaultTargetId: 'asing')),
          ),
        ).reject,
        HutatsuPluginEntryReject.badCast,
      );
      expect(
        hutatsuPluginParseEntry(
          entryBytesOf(entryJson(cast: castBlock(targets: const []))),
        ).reject,
        HutatsuPluginEntryReject.badCast,
      );
    });

    test('field alamat/kredensial/asing di target ditolak', () {
      for (final extra in [
        {'host': '192.168.1.10'},
        {'url': 'https://receiver.example.com'},
        {'apiKey': 'rahasia'},
        {'token': 'rahasia'},
      ]) {
        final block = castBlock();
        ((block['targets'] as List).first as Map).addAll(extra);
        final result =
            hutatsuPluginParseEntry(entryBytesOf(entryJson(cast: block)));
        expect(result.isOk, isFalse, reason: '$extra');
      }
    });

    test('nilai batas rusak ditolak (fps, lebar, kontainer, subtitle)',
        () {
      Map<String, dynamic> mutated(String key, Object? value) {
        final block = castBlock();
        ((block['targets'] as List).first as Map)[key] = value;
        return block;
      }

      for (final block in [
        mutated('maxFps', 0),
        mutated('maxFps', 121),
        mutated('maxFps', 60.0),
        mutated('maxWidth', 100),
        mutated('maxWidth', 99999),
        mutated('containers', ['mkv']),
        mutated('containers', ['hls', 'hls']),
        mutated('subtitleFormats', ['ass']),
        mutated('hdr', 'ya'),
        mutated('protocol', 'miracast'),
        mutated('label', 'TV\u202e jahat'),
        mutated('id', 'TV Ruang Tamu'),
      ]) {
        expect(
          hutatsuPluginParseEntry(entryBytesOf(entryJson(cast: block)))
              .isOk,
          isFalse,
        );
      }
    });

    test('runtime non-deklaratif tetap ditolak untuk cast', () {
      final map = entryJson()..['runtime'] = 'dart';
      expect(
        hutatsuPluginParseEntry(entryBytesOf(map)).reject,
        HutatsuPluginEntryReject.runtimeNotDeclarative,
      );
    });
  });

  group('seam eksekusi membawa profil cast', () {
    test('load terverifikasi menghasilkan rencana berprofil', () {
      final plan = loadPlan();
      expect(plan.kind, HutatsuPluginKind.cast);
      expect(plan.castProfile, isNotNull);
      expect(plan.allowsHook(HutatsuPluginCapability.castProvide), isTrue);
    });

    test('hash entry tidak cocok ditolak sebelum parse', () {
      final plugin = manifest(entry: entryBytesOf());
      final tampered = entryBytesOf(
        entryJson(cast: castBlock(defaultTargetId: 'speaker-dapur')),
      );
      final result = hutatsuPluginPrepareExecution(
        context(),
        HutatsuPluginExecutionRequest(
          manifest: plugin,
          artifactBytes: artifactBytes,
          entryBytes: tampered,
          consentBinding: HutatsuPluginConsentBinding.fromManifest(plugin),
          enabledForProfile: true,
        ),
        phase: HutatsuPluginExecutionPhase.load,
      );
      expect(
        result.decision,
        HutatsuPluginExecutionDecision.entryHashMismatch,
      );
    });

    test('Kids ditolak gate fondasi', () {
      final plugin = manifest();
      final result = hutatsuPluginPrepareExecution(
        context(isKids: true),
        HutatsuPluginExecutionRequest(
          manifest: plugin,
          artifactBytes: artifactBytes,
          entryBytes: entryBytesOf(),
          consentBinding: HutatsuPluginConsentBinding.fromManifest(plugin),
          enabledForProfile: true,
        ),
        phase: HutatsuPluginExecutionPhase.load,
      );
      expect(result.isAllowed, isFalse);
    });
  });

  group('planner sesi cast', () {
    test('sesi sah: permintaan lengkap + log aman', () {
      final result = planSession(
        mediaValue: media(subtitles: const [
          HutatsuPluginCastSubtitle(
            url: 'https://cdn.example.com/sub/id.srt',
            format: 'srt',
            languageTag: 'id',
          ),
          HutatsuPluginCastSubtitle(
            url: 'https://cdn.example.com/sub/en.ass',
            format: 'ass',
            languageTag: 'en',
          ),
        ]),
      );
      expect(result.isAllowed, isTrue, reason: result.message);
      final session = result.session!;
      expect(session.targetId, 'tv-ruang-tamu');
      expect(session.mimeType, 'application/x-mpegURL');
      expect(session.title, 'Film Contoh');
      expect(session.subtitles, hasLength(1));
      expect(session.subtitles.single.format, 'vtt');
      expect(result.droppedSubtitleCount, 1);
      expect(session.capabilityProven, isTrue);
      expect(session.logSummary, isNot(contains('Film Contoh')));
      expect(session.logSummary, isNot(contains('cdn.example.com')));
      expect(session.logSummary, contains('target=tv-ruang-tamu'));
    });

    test('discovery unknown jujur ditahan, bukan dianggap tersedia', () {
      final result = planSession(
        discovery: const HutatsuPluginCastDiscovery(),
      );
      expect(
        result.decision,
        HutatsuPluginCastDecision.discoveryUnknown,
      );
      expect(result.session, isNull);
    });

    test('target tidak tersedia dan protokol beda ditahan', () {
      expect(
        planSession(
          discovery: const HutatsuPluginCastDiscovery(
            state: HutatsuPluginCastDiscoveryState.unavailable,
            protocol: HutatsuPluginCastProtocol.googleCast,
          ),
        ).decision,
        HutatsuPluginCastDecision.targetUnavailable,
      );
      expect(
        planSession(
          discovery: const HutatsuPluginCastDiscovery(
            state: HutatsuPluginCastDiscoveryState.available,
            protocol: HutatsuPluginCastProtocol.airPlay,
          ),
        ).decision,
        HutatsuPluginCastDecision.protocolMismatch,
      );
      // Protokol tidak dilaporkan host = belum terbukti cocok.
      expect(
        planSession(
          discovery: const HutatsuPluginCastDiscovery(
            state: HutatsuPluginCastDiscoveryState.available,
          ),
        ).decision,
        HutatsuPluginCastDecision.protocolMismatch,
      );
    });

    test('konteks umur tidak memblokir; incognito/identitas '
        'belum termuat fail-closed', () {
      // Siklus84: gate umur dicabut dari seam cast —
      // konteks umur lama boleh cast, incognito tetap
      // memblokir termasuk pada konteks itu.
      expect(
        planSession(ctx: context(isKids: true)).isAllowed,
        isTrue,
      );
      expect(
        planSession(ctx: context(isKids: true, isIncognito: true))
            .decision,
        HutatsuPluginCastDecision.incognito,
      );
      expect(
        planSession(ctx: context(isIncognito: true)).decision,
        HutatsuPluginCastDecision.incognito,
      );
      expect(
        planSession(ctx: context(identityLoaded: false)).decision,
        HutatsuPluginCastDecision.identityNotLoaded,
      );
    });

    test('tanpa persetujuan castProvide eksplisit ditahan', () {
      expect(
        planSession(ctx: context(approved: const {})).decision,
        HutatsuPluginCastDecision.capabilityNotApproved,
      );
    });

    test('target di luar profil ditahan; target kedua bisa dipilih', () {
      expect(
        planSession(targetId: 'tv-tetangga').decision,
        HutatsuPluginCastDecision.targetNotInProfile,
      );
      final result = planSession(
        targetId: 'speaker-dapur',
        mediaValue: media(
          url: 'https://cdn.example.com/film.mp4',
          container: HutatsuPluginCastContainer.mp4,
          bitrateKbps: null,
        ),
        discovery: const HutatsuPluginCastDiscovery(
          state: HutatsuPluginCastDiscoveryState.available,
          protocol: HutatsuPluginCastProtocol.dlna,
        ),
      );
      expect(result.isAllowed, isTrue, reason: result.message);
      expect(result.session!.mimeType, 'video/mp4');
    });

    test('media dewasa tanpa toggle ditahan; dengan toggle judul '
        'tidak bocor ke target/log', () {
      final adult = media(nsfw: true, title: 'Judul Dewasa Rahasia');
      expect(
        planSession(mediaValue: adult).decision,
        HutatsuPluginCastDecision.mediaNsfwBlocked,
      );
      final result = planSession(
        ctx: context(adultToggle18: true),
        mediaValue: adult,
      );
      expect(result.isAllowed, isTrue, reason: result.message);
      expect(result.session!.title, isNull);
      expect(result.session!.posterUrl, isNull);
      expect(
        result.session!.logSummary,
        isNot(contains('Judul Dewasa Rahasia')),
      );
    });

    test('plugin NSFW tanpa toggle ditahan di planner', () {
      final plan = loadPlan(
        ctx: context(adultToggle18: true),
        plugin: manifest(nsfw: true),
      );
      expect(
        planSession(plan: plan).decision,
        HutatsuPluginCastDecision.pluginNsfwBlocked,
      );
    });

    test('kontainer/HDR/batas kemampuan target ditegakkan', () {
      expect(
        planSession(
          targetId: 'speaker-dapur',
          discovery: const HutatsuPluginCastDiscovery(
            state: HutatsuPluginCastDiscoveryState.available,
            protocol: HutatsuPluginCastProtocol.dlna,
          ),
        ).decision,
        HutatsuPluginCastDecision.containerNotSupported,
      );
      expect(
        planSession(mediaValue: media(width: 7680)).decision,
        HutatsuPluginCastDecision.exceedsTargetCapability,
      );
      expect(
        planSession(mediaValue: media(fps: 120)).decision,
        HutatsuPluginCastDecision.exceedsTargetCapability,
      );
      expect(
        planSession(mediaValue: media(bitrateKbps: 90000)).decision,
        HutatsuPluginCastDecision.exceedsTargetCapability,
      );
      final noHdr = loadPlan(
        entry: entryBytesOf(
          entryJson(
            cast: castBlock(targets: [
              {
                'id': 'tv-ruang-tamu',
                'label': 'TV Ruang Tamu',
                'protocol': 'googleCast',
                'maxWidth': 3840,
                'maxHeight': 2160,
                'maxFps': 60,
                'containers': ['hls'],
                'subtitleFormats': ['vtt'],
              },
            ]),
          ),
        ),
      );
      expect(
        planSession(plan: noHdr, mediaValue: media(hdr: true)).decision,
        HutatsuPluginCastDecision.hdrNotSupported,
      );
    });

    test('dimensi tak diketahui jujur capabilityProven=false', () {
      final result = planSession(
        mediaValue: media(width: null, height: null, fps: null),
      );
      expect(result.isAllowed, isTrue);
      expect(result.session!.capabilityProven, isFalse);
    });

    test('URL tidak aman ditolak; proxy LAN privat diterima', () {
      for (final url in [
        'http://cdn.example.com/film.m3u8',
        'https://user:pass@cdn.example.com/film.m3u8',
        'https://cdn.example.com/film.m3u8?token=rahasia',
        'https://127.0.0.1:8080/film.m3u8',
        'http://169.254.1.1/film.m3u8',
        'file:///etc/passwd',
      ]) {
        expect(
          planSession(mediaValue: media(url: url)).decision,
          HutatsuPluginCastDecision.unsafeMediaUrl,
          reason: url,
        );
      }
      final lan = planSession(
        mediaValue: media(url: 'http://192.168.1.20:8765/stream.m3u8'),
      );
      expect(lan.isAllowed, isTrue, reason: lan.message);
    });

    test('judul kotor dibuang, label perangkat kotor dibuang', () {
      final result = planSession(
        mediaValue: media(title: 'Film\u202e jahat'),
        discovery: const HutatsuPluginCastDiscovery(
          state: HutatsuPluginCastDiscoveryState.connected,
          protocol: HutatsuPluginCastProtocol.googleCast,
          deviceLabel: 'TV\u200b tersembunyi',
        ),
      );
      expect(result.isAllowed, isTrue);
      expect(result.session!.title, isNull);
      expect(result.session!.deviceLabel, isNull);
    });

    test('media tidak sah ditolak (posisi, subtitle berlebih)', () {
      expect(
        planSession(
          mediaValue: const HutatsuPluginCastMedia(
            url: 'https://cdn.example.com/film.m3u8',
            container: HutatsuPluginCastContainer.hls,
            startMs: 5000,
            durationMs: 1000,
          ),
        ).decision,
        HutatsuPluginCastDecision.invalidMedia,
      );
    });
    test('probe: subtitle URL kredensial dibuang, poster kotor dibuang',
        () {
      final result = planSession(
        mediaValue: media(
          posterUrl: 'http://cdn.example.com/poster.jpg',
          subtitles: const [
            HutatsuPluginCastSubtitle(
              url: 'https://cdn.example.com/sub.vtt?token=rahasia',
              format: 'vtt',
              languageTag: 'id',
            ),
            HutatsuPluginCastSubtitle(
              url: 'https://cdn.example.com/sub.vtt',
              format: 'vtt',
              languageTag: 'bukan-tag!',
            ),
          ],
        ),
      );
      expect(result.isAllowed, isTrue);
      expect(result.session!.posterUrl, isNull);
      expect(result.session!.subtitles, isEmpty);
      expect(result.droppedSubtitleCount, 2);
    });

    test('probe: lebih dari 8 target dan label kosong ditolak', () {
      final many = castBlock(targets: [
        for (var i = 0; i < 9; i++)
          {
            'id': 'target-$i',
            'label': 'Target $i',
            'protocol': 'googleCast',
            'maxWidth': 1920,
            'maxHeight': 1080,
            'maxFps': 30,
            'containers': ['mp4'],
            'subtitleFormats': <String>[],
          },
      ], defaultTargetId: 'target-0');
      expect(
        hutatsuPluginParseEntry(entryBytesOf(entryJson(cast: many))).isOk,
        isFalse,
      );
      final emptyLabel = castBlock();
      ((emptyLabel['targets'] as List).first as Map)['label'] = '   ';
      expect(
        hutatsuPluginParseEntry(
          entryBytesOf(entryJson(cast: emptyLabel)),
        ).isOk,
        isFalse,
      );
    });

  });
}