import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/channel_contract/dex_channel_contract.dart';

void main() {
  const root = '/data/user/0/com.hutatsu.app/files/ext';

  group('metode tertutup', () {
    test('dua metode existing dikenal, lain ditolak', () {
      expect(DexChannelMethod.fromWire('loadDex'), DexChannelMethod.loadDex);
      expect(
        DexChannelMethod.fromWire('apkTrustInfo'),
        DexChannelMethod.apkTrustInfo,
      );
      expect(DexChannelMethod.fromWire('load'), isNull);
      expect(DexChannelMethod.fromWire(null), isNull);
      expect(DexChannelMethod.fromWire(42), isNull);
    });
  });

  group('handshake versi', () {
    test('versi current diterima', () {
      expect(DexChannelProtocol.negotiate(1), isNull);
    });
    test('peer lebih tua ditolak', () {
      expect(
        DexChannelProtocol.negotiate(0),
        DexChannelReject.protocolTooOld,
      );
    });
    test('peer lebih baru ditolak, bukan diterima diam-diam', () {
      expect(
        DexChannelProtocol.negotiate(2),
        DexChannelReject.protocolTooNew,
      );
    });
  });

  group('validasi panggilan loadDex', () {
    Map<String, Object?> good() => {
      'identity': 'official.example-site',
      'path': '$root/pkg/classes.dex',
      'className': 'com.example.Entry',
    };

    test('panggilan sah lolos', () {
      expect(
        validateDexChannelCall(
          methodWire: 'loadDex',
          arguments: good(),
          allowedRoot: root,
        ),
        isNull,
      );
    });
    test('className null lolos', () {
      final args = good()..['className'] = null;
      expect(
        validateDexChannelCall(
          methodWire: 'loadDex',
          arguments: args,
          allowedRoot: root,
        ),
        isNull,
      );
    });
    test('metode tak dikenal ditolak', () {
      expect(
        validateDexChannelCall(
          methodWire: 'exec',
          arguments: good(),
          allowedRoot: root,
        ),
        DexChannelReject.unknownMethod,
      );
    });
    test('argumen tak dikenal ditolak', () {
      final args = good()..['extra'] = true;
      expect(
        validateDexChannelCall(
          methodWire: 'loadDex',
          arguments: args,
          allowedRoot: root,
        ),
        DexChannelReject.unexpectedArgument,
      );
    });
    test('identity buruk ditolak', () {
      for (final bad in ['', 'A B', '../x', 'a/b', null]) {
        final args = good()..['identity'] = bad;
        expect(
          validateDexChannelCall(
            methodWire: 'loadDex',
            arguments: args,
            allowedRoot: root,
          ),
          DexChannelReject.badIdentity,
          reason: '$bad',
        );
      }
    });
    test('path relatif ditolak', () {
      final args = good()..['path'] = 'pkg/classes.dex';
      expect(
        validateDexChannelCall(
          methodWire: 'loadDex',
          arguments: args,
          allowedRoot: root,
        ),
        DexChannelReject.pathNotAbsolute,
      );
    });
    test('path kabur root lewat .. ditolak', () {
      final args = good()..['path'] = '$root/../secret.dex';
      expect(
        validateDexChannelCall(
          methodWire: 'loadDex',
          arguments: args,
          allowedRoot: root,
        ),
        DexChannelReject.pathEscapesRoot,
      );
    });
    test('path di luar root ditolak', () {
      final args = good()..['path'] = '/sdcard/Download/classes.dex';
      expect(
        validateDexChannelCall(
          methodWire: 'loadDex',
          arguments: args,
          allowedRoot: root,
        ),
        DexChannelReject.pathEscapesRoot,
      );
    });
    test('ekstensi salah ditolak', () {
      final args = good()..['path'] = '$root/pkg/script.sh';
      expect(
        validateDexChannelCall(
          methodWire: 'loadDex',
          arguments: args,
          allowedRoot: root,
        ),
        DexChannelReject.pathWrongExtension,
      );
    });
    test('className bukan FQCN ditolak', () {
      for (final bad in ['Entry', 'com..Entry', 'com.example.', 7]) {
        final args = good()..['className'] = bad;
        expect(
          validateDexChannelCall(
            methodWire: 'loadDex',
            arguments: args,
            allowedRoot: root,
          ),
          DexChannelReject.badClassName,
          reason: '$bad',
        );
      }
    });
  });

  group('validasi apkTrustInfo', () {
    test('apk di root lolos, dex ditolak', () {
      expect(
        validateDexChannelCall(
          methodWire: 'apkTrustInfo',
          arguments: {'path': '$root/pkg/app.apk'},
          allowedRoot: root,
        ),
        isNull,
      );
      expect(
        validateDexChannelCall(
          methodWire: 'apkTrustInfo',
          arguments: {'path': '$root/pkg/classes.dex'},
          allowedRoot: root,
        ),
        DexChannelReject.pathWrongExtension,
      );
    });
  });

  group('pesan error', () {
    test('kode tertutup + pesan bersih lolos', () {
      expect(
        validateDexChannelErrorMessage(
          codeWire: 'dex_load_failed',
          message: 'Extension could not be loaded.',
          sensitiveValues: const ['official.example-site'],
        ),
        isNull,
      );
    });
    test('pesan memuat path ditolak', () {
      expect(
        validateDexChannelErrorMessage(
          codeWire: 'bad_args',
          message: 'bad path /data/user/0/x.dex',
          sensitiveValues: const [],
        ),
        DexChannelReject.errorMessageLeaks,
      );
    });
    test('pesan memuat identity ditolak', () {
      expect(
        validateDexChannelErrorMessage(
          codeWire: 'dex_load_failed',
          message: 'failed for official.example-site',
          sensitiveValues: const ['official.example-site'],
        ),
        DexChannelReject.errorMessageLeaks,
      );
    });
    test('kode tak dikenal ditolak', () {
      expect(
        validateDexChannelErrorMessage(
          codeWire: 'whatever',
          message: 'x',
          sensitiveValues: const [],
        ),
        DexChannelReject.unknownMethod,
      );
    });
  });

  group('gerbang adopsi pigeon', () {
    test('tertutup bawaan', () {
      expect(const PigeonAdoptionGate().isOpen, isFalse);
    });
    test('pin beda sisi tertutup', () {
      const gate = PigeonAdoptionGate(
        dartPin: '30.0.5',
        kotlinPin: '29.0.0',
        resolveProvenOnBaseline: true,
        codegenDiffReviewed: true,
      );
      expect(gate.isOpen, isFalse);
    });
    test('resolve belum terbukti tertutup', () {
      const gate = PigeonAdoptionGate(
        dartPin: '30.0.5',
        kotlinPin: '30.0.5',
        codegenDiffReviewed: true,
      );
      expect(gate.isOpen, isFalse);
    });
    test('generate jadi API plugin tertutup', () {
      const gate = PigeonAdoptionGate(
        dartPin: '30.0.5',
        kotlinPin: '30.0.5',
        resolveProvenOnBaseline: true,
        codegenDiffReviewed: true,
        generatedExposedAsPluginApi: true,
      );
      expect(gate.isOpen, isFalse);
    });
    test('semua syarat terpenuhi terbuka', () {
      const gate = PigeonAdoptionGate(
        dartPin: '30.0.5',
        kotlinPin: '30.0.5',
        resolveProvenOnBaseline: true,
        codegenDiffReviewed: true,
      );
      expect(gate.isOpen, isTrue);
    });
  });
}
