import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/channel_contract/cast_pip_channel_contract.dart';

void main() {
  group('metode tertutup', () {
    test('sembilan metode cast existing dikenal, lain ditolak', () {
      for (final wire in const [
        'init',
        'loadMedia',
        'play',
        'pause',
        'seek',
        'stop',
        'pickDevice',
        'startDiscovery',
        'stopDiscovery',
      ]) {
        expect(CastChannelMethod.fromWire(wire), isNotNull, reason: wire);
      }
      expect(CastChannelMethod.fromWire('load'), isNull);
      expect(CastChannelMethod.fromWire(null), isNull);
      expect(CastChannelMethod.fromWire(42), isNull);
    });

    test('metode dan kontrol PiP dua arah tertutup', () {
      expect(PipAndroidMethod.fromWire('setAutoPip'), isNotNull);
      expect(PipAndroidMethod.fromWire('setState'), isNotNull);
      expect(PipAndroidMethod.fromWire('enter'), isNotNull);
      expect(PipAndroidMethod.fromWire('play_pause'), isNull);
      expect(PipAndroidControl.fromWire('play_pause'), isNotNull);
      expect(PipAndroidControl.fromWire('dismissed'), isNotNull);
      expect(PipAndroidControl.fromWire('setState'), isNull);
      expect(IosPipMethod.fromWire('supported'), isNotNull);
      expect(IosPipMethod.fromWire('start'), isNotNull);
      expect(IosPipControl.fromWire('setPlaying'), isNotNull);
      expect(IosPipControl.fromWire('skip'), isNotNull);
      expect(IosPipControl.fromWire('playing'), isNull);
    });
  });

  group('handshake versi', () {
    test('versi current diterima', () {
      expect(CastPipChannelProtocol.negotiate(1), isNull);
    });
    test('peer lebih tua ditolak', () {
      expect(
        CastPipChannelProtocol.negotiate(0),
        CastPipChannelReject.protocolTooOld,
      );
    });
    test('peer lebih baru ditolak, bukan diterima diam-diam', () {
      expect(
        CastPipChannelProtocol.negotiate(2),
        CastPipChannelReject.protocolTooNew,
      );
    });
  });

  group('validasi loadMedia', () {
    Map<String, Object?> good() => {
      'url': 'https://cdn.example.com/movie/master.m3u8',
      'mime': 'application/x-mpegURL',
      'headers': {'Referer': 'https://example.com/'},
      'title': 'Contoh',
      'poster': 'https://cdn.example.com/poster.jpg',
      'subtitles': [
        {
          'url': 'https://cdn.example.com/sub/id.vtt',
          'lang': 'id',
          'label': 'Indonesia',
          'format': 'vtt',
        },
      ],
      'startMs': 60000,
      'durationMs': 3600000,
      'hlsSegmentFormat': 'fmp4',
      'hlsVideoSegmentFormat': 'mpeg2_ts',
    };

    CastPipChannelReject? validate(
      Map<String, Object?> args, {
      bool gateOpen = true,
    }) => validateCastChannelCall(
      methodWire: 'loadMedia',
      arguments: args,
      presentationGateOpen: gateOpen,
    );

    test('panggilan sah lolos saat gate terbuka', () {
      expect(validate(good()), isNull);
    });

    test('judul/poster ditolak saat gate presentasi tertutup', () {
      expect(
        validate(good(), gateOpen: false),
        CastPipChannelReject.metadataWhenGateClosed,
      );
      final bare = good()
        ..remove('title')
        ..remove('poster');
      expect(validate(bare, gateOpen: false), isNull);
    });

    test('URL non-http, berkredensial, dan kosong ditolak', () {
      for (final url in const [
        'file:///data/movie.mp4',
        'https://user:secret@cdn.example.com/movie.mp4',
        '',
        'bukan url',
      ]) {
        expect(
          validate(good()..['url'] = url),
          CastPipChannelReject.badUrl,
          reason: url,
        );
      }
    });

    test('MIME di luar daftar tertutup ditolak', () {
      expect(
        validate(good()..['mime'] = 'text/html'),
        CastPipChannelReject.badMime,
      );
    });

    test('header CR/LF dan terlalu banyak ditolak', () {
      expect(
        validate(good()..['headers'] = {'X-Test': 'a\r\nInjected: 1'}),
        CastPipChannelReject.badHeaders,
      );
      expect(
        validate(
          good()
            ..['headers'] = {for (var i = 0; i < 17; i++) 'X-H$i': 'v'},
        ),
        CastPipChannelReject.badHeaders,
      );
    });

    test('subtitle non-VTT dan kunci kurang ditolak', () {
      expect(
        validate(
          good()
            ..['subtitles'] = [
              {
                'url': 'https://cdn.example.com/sub/id.ass',
                'lang': 'id',
                'label': 'Indonesia',
                'format': 'ass',
              },
            ],
        ),
        CastPipChannelReject.badSubtitle,
      );
      expect(
        validate(
          good()
            ..['subtitles'] = [
              {'url': 'https://cdn.example.com/sub/id.vtt', 'lang': 'id'},
            ],
        ),
        CastPipChannelReject.badSubtitle,
      );
    });

    test('posisi negatif, start lewat durasi, format HLS asing ditolak', () {
      expect(
        validate(good()..['startMs'] = -1),
        CastPipChannelReject.badPosition,
      );
      expect(
        validate(good()..['startMs'] = 3600001),
        CastPipChannelReject.badPosition,
      );
      expect(
        validate(good()..['hlsSegmentFormat'] = 'webm'),
        CastPipChannelReject.badArgumentShape,
      );
    });

    test('argumen tak dikenal ditolak, bukan diabaikan', () {
      expect(
        validate(good()..['token'] = 'rahasia'),
        CastPipChannelReject.unexpectedArgument,
      );
    });
  });

  group('validasi transport cast', () {
    test('metode tanpa argumen menolak argumen liar', () {
      expect(
        validateCastChannelCall(
          methodWire: 'play',
          arguments: const {},
          presentationGateOpen: true,
        ),
        isNull,
      );
      expect(
        validateCastChannelCall(
          methodWire: 'play',
          arguments: const {'ms': 1},
          presentationGateOpen: true,
        ),
        CastPipChannelReject.unexpectedArgument,
      );
    });

    test('seek wajib ms dalam batas', () {
      expect(
        validateCastChannelCall(
          methodWire: 'seek',
          arguments: const {'ms': 120000},
          presentationGateOpen: true,
        ),
        isNull,
      );
      expect(
        validateCastChannelCall(
          methodWire: 'seek',
          arguments: const {'ms': -5},
          presentationGateOpen: true,
        ),
        CastPipChannelReject.badPosition,
      );
      expect(
        validateCastChannelCall(
          methodWire: 'seek',
          arguments: const {},
          presentationGateOpen: true,
        ),
        CastPipChannelReject.badPosition,
      );
    });
  });

  group('validasi PiP Android', () {
    test('setAutoPip wajib bool, enter tanpa argumen', () {
      expect(
        validatePipAndroidCall(methodWire: 'setAutoPip', arguments: true),
        isNull,
      );
      expect(
        validatePipAndroidCall(methodWire: 'setAutoPip', arguments: 'ya'),
        CastPipChannelReject.badArgumentShape,
      );
      expect(
        validatePipAndroidCall(methodWire: 'enter', arguments: null),
        isNull,
      );
    });

    test('setState bentuk persis, dimensi setengah ditolak', () {
      expect(
        validatePipAndroidCall(
          methodWire: 'setState',
          arguments: const {'playing': true, 'width': 1920, 'height': 1080},
        ),
        isNull,
      );
      expect(
        validatePipAndroidCall(
          methodWire: 'setState',
          arguments: const {'playing': true, 'width': 0, 'height': 0},
        ),
        isNull,
      );
      expect(
        validatePipAndroidCall(
          methodWire: 'setState',
          arguments: const {'playing': true, 'width': 1920, 'height': 0},
        ),
        CastPipChannelReject.badArgumentShape,
      );
      expect(
        validatePipAndroidCall(
          methodWire: 'setState',
          arguments: const {
            'playing': true,
            'width': 1920,
            'height': 1080,
            'title': 'bocor',
          },
        ),
        CastPipChannelReject.unexpectedArgument,
      );
    });

    test('kontrol balik tanpa argumen saja', () {
      expect(
        validatePipAndroidControl(methodWire: 'rewind', arguments: null),
        isNull,
      );
      expect(
        validatePipAndroidControl(methodWire: 'rewind', arguments: 10),
        CastPipChannelReject.unexpectedArgument,
      );
      expect(
        validatePipAndroidControl(methodWire: 'seek', arguments: null),
        CastPipChannelReject.unknownMethod,
      );
    });
  });

  group('validasi PiP iOS', () {
    test('start bentuk persis, textureId negatif ditolak', () {
      expect(
        validateIosPipCall(
          methodWire: 'start',
          arguments: const {'textureId': 7, 'playing': true},
        ),
        isNull,
      );
      expect(
        validateIosPipCall(
          methodWire: 'start',
          arguments: const {'textureId': -1, 'playing': true},
        ),
        CastPipChannelReject.badArgumentShape,
      );
      expect(
        validateIosPipCall(methodWire: 'playing', arguments: false),
        isNull,
      );
      expect(
        validateIosPipCall(methodWire: 'supported', arguments: true),
        CastPipChannelReject.unexpectedArgument,
      );
    });

    test('kontrol balik: skip terbatas dan finite', () {
      expect(
        validateIosPipControl(methodWire: 'skip', arguments: -10),
        isNull,
      );
      expect(
        validateIosPipControl(methodWire: 'skip', arguments: double.nan),
        CastPipChannelReject.badPosition,
      );
      expect(
        validateIosPipControl(methodWire: 'skip', arguments: 7200),
        CastPipChannelReject.badPosition,
      );
      expect(
        validateIosPipControl(methodWire: 'setPlaying', arguments: true),
        isNull,
      );
      expect(
        validateIosPipControl(methodWire: 'stopped', arguments: null),
        isNull,
      );
    });
  });

  group('validasi event cast', () {
    test('event sah lolos', () {
      expect(
        validateCastEvent(const {
          'state': 'connected',
          'device': 'Ruang Tamu',
          'positionMs': 60000,
          'durationMs': 3600000,
          'playing': true,
          'playerState': 2,
          'idleReason': 0,
        }),
        isNull,
      );
    });

    test('state asing, posisi negatif, kunci liar ditolak', () {
      expect(
        validateCastEvent(const {'state': 'casting'}),
        CastPipChannelReject.badEvent,
      );
      expect(
        validateCastEvent(const {'state': 'connected', 'positionMs': -1}),
        CastPipChannelReject.badEvent,
      );
      expect(
        validateCastEvent(const {'state': 'connected', 'title': 'bocor'}),
        CastPipChannelReject.badEvent,
      );
    });

    test('error event memuat URL ditolak sebagai bocor', () {
      expect(
        validateCastEvent(const {
          'state': 'connected',
          'error': 'gagal https://cdn.example.com/movie.m3u8',
        }),
        CastPipChannelReject.errorMessageLeaks,
      );
    });
  });

  group('pesan error', () {
    test('kode tertutup dan pesan bersih lolos', () {
      expect(
        validateCastPipErrorMessage(
          codeWire: 'cast_error',
          message: 'receiver menolak media',
          sensitiveValues: const ['Judul Rahasia'],
        ),
        isNull,
      );
    });

    test('pesan memuat URL atau nilai sensitif ditolak', () {
      expect(
        validateCastPipErrorMessage(
          codeWire: 'cast_error',
          message: 'gagal di https://cdn.example.com/x',
          sensitiveValues: const [],
        ),
        CastPipChannelReject.errorMessageLeaks,
      );
      expect(
        validateCastPipErrorMessage(
          codeWire: 'cast_error',
          message: 'gagal memuat Judul Rahasia',
          sensitiveValues: const ['Judul Rahasia'],
        ),
        CastPipChannelReject.errorMessageLeaks,
      );
      expect(
        validateCastPipErrorMessage(
          codeWire: 'lainnya',
          message: 'x',
          sensitiveValues: const [],
        ),
        CastPipChannelReject.unknownMethod,
      );
    });
  });

  group('gerbang adopsi pigeon', () {
    test('tertutup bawaan', () {
      expect(const CastPipPigeonGate().isOpen, isFalse);
    });

    test('pin beda satu sisi saja tetap tertutup', () {
      const gate = CastPipPigeonGate(
        dartPin: '30.0.5',
        kotlinPin: '30.0.5',
        swiftPin: '30.0.4',
        resolveProvenOnBaseline: true,
        codegenDiffReviewed: true,
      );
      expect(gate.verdict, CastPipChannelReject.pigeonGateClosed);
    });

    test('terbuka hanya pin tiga sisi sama + resolve + review', () {
      const gate = CastPipPigeonGate(
        dartPin: '30.0.5',
        kotlinPin: '30.0.5',
        swiftPin: '30.0.5',
        resolveProvenOnBaseline: true,
        codegenDiffReviewed: true,
      );
      expect(gate.isOpen, isTrue);
      const exposed = CastPipPigeonGate(
        dartPin: '30.0.5',
        kotlinPin: '30.0.5',
        swiftPin: '30.0.5',
        resolveProvenOnBaseline: true,
        codegenDiffReviewed: true,
        generatedExposedAsPluginApi: true,
      );
      expect(exposed.isOpen, isFalse);
    });
  });
}
