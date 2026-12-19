import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/cast/media_cast_dlna_policy.dart';

const _udn = '123e4567-e89b-12d3-a456-426614174000';
const _st = 'urn:schemas-upnp-org:device:MediaRenderer:1';

DlnaDiscoveryCandidate candidate({
  String location = 'http://192.168.1.50:49152/description.xml',
  String searchTarget = _st,
  String usn = 'uuid:$_udn::$_st',
  int maxAgeSeconds = 1800,
}) {
  final parsed = DlnaDiscoveryCandidate.tryParse(
    location: location,
    searchTarget: searchTarget,
    usn: usn,
    maxAgeSeconds: maxAgeSeconds,
  );
  expect(parsed, isNotNull);
  return parsed!;
}

DlnaRendererDescription description({
  DlnaDiscoveryCandidate? forCandidate,
  String friendlyName = 'Living Room TV',
  String udn = 'uuid:$_udn',
  Map<String, String> services = const {
    'AVTransport': '/upnp/control/avtransport',
    'RenderingControl': 'http://192.168.1.50:49152/upnp/control/rendering',
  },
  List<String> sink = const [
    'http-get:*:video/mp4:*',
    'http-get:*:audio/mpeg:*',
  ],
}) {
  final parsed = DlnaRendererDescription.tryParse(
    candidate: forCandidate ?? candidate(),
    friendlyName: friendlyName,
    udn: udn,
    serviceControlUrls: services,
    sinkProtocolInfo: sink,
  );
  expect(parsed, isNotNull);
  return parsed!;
}

const _openGate = MediaCastDlnaAdoptionGate(
  pinnedVersion: '1.2.3',
  resolveProven: true,
  licenceVerified: true,
  abiUniversalProven: true,
  discoveryReviewed: true,
  deviceTestProven: true,
);

DlnaCastDecision decide({
  MediaCastDlnaAdoptionGate gate = _openGate,
  DlnaDiscoveryCandidate? cand,
  DlnaRendererDescription? desc,
  bool fresh = true,
  bool identityLoaded = true,
  bool incognito = false,
  bool optedIn = true,
  bool chromecast = false,
  String mime = 'video/mp4',
  bool subtitle = false,
  double position = 42,
  double? duration = 3600,
}) {
  return decideDlnaCast(
    gate: gate,
    candidate: cand ?? candidate(),
    description: desc ?? description(),
    candidateFresh: fresh,
    identityLoaded: identityLoaded,
    incognito: incognito,
    optedIn: optedIn,
    chromecastAvailable: chromecast,
    mimeType: mime,
    subtitleRequired: subtitle,
    positionSeconds: position,
    durationSeconds: duration,
  );
}

void main() {
  group('adoption gate', () {
    test('closed by default: no pin in the queue yet', () {
      const gate = MediaCastDlnaAdoptionGate();
      expect(gate.isOpen, isFalse);
      expect(gate.blocker, DlnaDecisionReason.pinMissing);
      final decision = decide(gate: gate, chromecast: true);
      expect(decision.route, DlnaCastRoute.chromecastFallback);
      expect(decision.reason, DlnaDecisionReason.pinMissing);
    });

    test('caret range is not an exact pin', () {
      const gate = MediaCastDlnaAdoptionGate(pinnedVersion: '^1.2.3');
      expect(gate.blocker, DlnaDecisionReason.pinMissing);
    });

    test('blockers report in proof order', () {
      const base = MediaCastDlnaAdoptionGate(pinnedVersion: '1.2.3');
      expect(base.blocker, DlnaDecisionReason.resolveUnproven);
      const resolved = MediaCastDlnaAdoptionGate(
        pinnedVersion: '1.2.3',
        resolveProven: true,
      );
      expect(resolved.blocker, DlnaDecisionReason.licenceUnverified);
      const licensed = MediaCastDlnaAdoptionGate(
        pinnedVersion: '1.2.3',
        resolveProven: true,
        licenceVerified: true,
      );
      expect(licensed.blocker, DlnaDecisionReason.abiUnproven);
      expect(_openGate.isOpen, isTrue);
      expect(_openGate.blocker, isNull);
    });
  });

  group('discovery candidate', () {
    test('valid MediaRenderer answer parses', () {
      final parsed = candidate();
      expect(parsed.udn, _udn);
      expect(parsed.location.host, '192.168.1.50');
    });

    test('hostile locations are refused whole', () {
      for (final location in [
        'http://8.8.8.8:49152/description.xml', // public
        'http://127.0.0.1:49152/description.xml', // loopback
        'http://169.254.1.1/description.xml', // link-local
        'https://192.168.1.50/description.xml', // not http
        'http://user:pass@192.168.1.50/description.xml', // userinfo
        'http://192.168.1.50/description.xml#frag',
        'http://0177.0.0.1/description.xml', // octal alias
        'http://3232235777/description.xml', // integer alias
        'http://tv.example.com/description.xml', // public name
      ]) {
        expect(
          DlnaDiscoveryCandidate.tryParse(
            location: location,
            searchTarget: _st,
            usn: 'uuid:$_udn::$_st',
            maxAgeSeconds: 1800,
          ),
          isNull,
          reason: location,
        );
      }
    });

    test('mDNS .local renderer is allowed, other answers are not', () {
      expect(
        candidate(location: 'http://living-tv.local:8080/desc.xml').udn,
        _udn,
      );
      expect(
        DlnaDiscoveryCandidate.tryParse(
          location: 'http://192.168.1.50/desc.xml',
          searchTarget: 'urn:schemas-upnp-org:device:MediaServer:1',
          usn: 'uuid:$_udn::urn:schemas-upnp-org:device:MediaServer:1',
          maxAgeSeconds: 1800,
        ),
        isNull,
      );
    });

    test('max-age outside trusted bounds is refused', () {
      for (final maxAge in [0, 59, 86401, -5]) {
        expect(
          DlnaDiscoveryCandidate.tryParse(
            location: 'http://192.168.1.50/desc.xml',
            searchTarget: _st,
            usn: 'uuid:$_udn::$_st',
            maxAgeSeconds: maxAge,
          ),
          isNull,
        );
      }
    });

    test('freshness window and backwards clock', () {
      final parsed = candidate();
      final seen = DateTime.utc(2026, 12, 20, 6);
      expect(
        parsed.isFresh(seenAt: seen, now: seen.add(Duration(minutes: 10))),
        isTrue,
      );
      expect(
        parsed.isFresh(seenAt: seen, now: seen.add(Duration(hours: 2))),
        isFalse,
      );
      expect(
        parsed.isFresh(
          seenAt: seen,
          now: seen.subtract(Duration(minutes: 1)),
        ),
        isFalse,
      );
    });

    test('dedupe by UDN keeps first origin and caps the set', () {
      final first = candidate();
      final moved = candidate(
        location: 'http://192.168.1.99:49152/description.xml',
      );
      final kept = dlnaDedupeCandidates([first, moved]);
      expect(kept, hasLength(1));
      expect(kept.single.location.host, '192.168.1.50');
    });
  });

  group('renderer description', () {
    test('valid description resolves same-origin control URLs', () {
      final parsed = description();
      expect(
        parsed.avTransportControlUrl.toString(),
        'http://192.168.1.50:49152/upnp/control/avtransport',
      );
      expect(parsed.friendlyName, 'Living Room TV');
    });

    test('SSRF control URLs and identity swap are refused', () {
      for (final services in [
        {
          'AVTransport': 'http://8.8.8.8/control',
          'RenderingControl': '/rendering',
        },
        {
          'AVTransport': 'http://192.168.1.51:49152/control',
          'RenderingControl': '/rendering',
        },
        {
          'AVTransport': 'http://192.168.1.50:9999/control',
          'RenderingControl': '/rendering',
        },
        {'AVTransport': '/only-this-one'},
      ]) {
        expect(
          DlnaRendererDescription.tryParse(
            candidate: candidate(),
            friendlyName: 'TV',
            udn: 'uuid:$_udn',
            serviceControlUrls: services,
            sinkProtocolInfo: const ['http-get:*:video/mp4:*'],
          ),
          isNull,
        );
      }
      expect(
        DlnaRendererDescription.tryParse(
          candidate: candidate(),
          friendlyName: 'TV',
          udn: 'uuid:123e4567-e89b-12d3-a456-426614174001',
          serviceControlUrls: const {
            'AVTransport': '/a',
            'RenderingControl': '/r',
          },
          sinkProtocolInfo: const ['http-get:*:video/mp4:*'],
        ),
        isNull,
      );
    });

    test('description XML with entities is refused before parsing', () {
      expect(dlnaDescriptionXmlSafe('<root><device/></root>'), isTrue);
      expect(
        dlnaDescriptionXmlSafe(
          '<!DOCTYPE r [<!ENTITY x SYSTEM "file:///etc/passwd">]><r/>',
        ),
        isFalse,
      );
      expect(dlnaDescriptionXmlSafe(''), isFalse);
    });

    test('protocolInfo matching is exact or DLNA wildcard only', () {
      final parsed = description();
      expect(parsed.supportsMimeType('video/mp4'), isTrue);
      expect(parsed.supportsMimeType('VIDEO/MP4'), isTrue);
      expect(parsed.supportsMimeType('video/x-matroska'), isFalse);
      expect(parsed.supportsMimeType('mp4'), isFalse);
      final wildcard = description(sink: const ['http-get:*:video/*:*']);
      expect(wildcard.supportsMimeType('video/x-matroska'), isTrue);
      expect(wildcard.supportsMimeType('audio/mpeg'), isFalse);
    });
  });

  group('cast decision', () {
    test('full adoption path selects DLNA', () {
      final decision = decide();
      expect(decision.route, DlnaCastRoute.dlna);
      expect(decision.reason, DlnaDecisionReason.adopted);
    });

    test('privacy holds before any title reaches the LAN', () {
      expect(
        decide(identityLoaded: false).reason,
        DlnaDecisionReason.identityNotLoaded,
      );
      expect(decide(incognito: true).reason, DlnaDecisionReason.incognito);
      expect(decide(optedIn: false).reason, DlnaDecisionReason.notOptedIn);
      expect(decide(incognito: true).route, DlnaCastRoute.localFallback);
    });

    test('stale candidate and unsupported media fall back', () {
      expect(decide(fresh: false).reason, DlnaDecisionReason.staleCandidate);
      expect(
        decide(mime: 'video/x-matroska').reason,
        DlnaDecisionReason.unsupportedMediaType,
      );
      expect(
        decide(subtitle: true).reason,
        DlnaDecisionReason.subtitleUnsupported,
      );
    });

    test('invalid position is refused, not repaired', () {
      expect(
        decide(position: -1).reason,
        DlnaDecisionReason.invalidPosition,
      );
      expect(
        decide(position: double.nan).reason,
        DlnaDecisionReason.invalidPosition,
      );
      expect(
        decide(position: 7200).reason,
        DlnaDecisionReason.invalidPosition,
      );
      // Live/unknown duration with a sane position is allowed.
      expect(decide(duration: null).route, DlnaCastRoute.dlna);
    });
  });
}
