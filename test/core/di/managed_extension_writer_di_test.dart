// DI penulis store Ekstensi Terkelola: konteks gate
// + kunci profil bersama yang didaftarkan injector
// untuk HutatsuInstallStoreWriter harus fail-closed
// (identitas belum termuat/Kids/incognito/toggle 18+
// mati), segar per panggilan, dan penulis yang
// dibangun persis seperti registrasi DI hanya
// memasang record resmi deklaratif berpin cocok —
// kemampuan sensitif tanpa persetujuan UI ditolak,
// pin rusak ditolak sebelum parse, gate tertutup
// nol byte tersimpan. Sumber belum ada record =
// kosong jujur, tidak dikarang.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/app_config.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/hutatsu_plugin/'
    'hutatsu_plugin.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _FakeProfileStore implements ViewerProfileStore {
  _FakeProfileStore({
    required this.loaded,
    required this.kids,
    required this.identity,
  });

  final bool loaded;
  final bool kids;
  final String identity;

  @override
  bool get isLoadedForCurrentUser => loaded;

  @override
  ViewerProfile get activeProfile => ViewerProfile(
        id: const EntityId('default'),
        name: 'Home',
        isKids: kids,
      );

  @override
  String get torrentIdentity => identity;

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakePlaybackPrefs implements PlaybackPrefs {
  _FakePlaybackPrefs(this.nsfw);

  final bool nsfw;

  @override
  bool get nsfwSources => nsfw;

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

String _manifestJson({
  required String entrySha256,
  String id = 'contoh.resmi',
  List<String> capabilities = const ['catalogProvide'],
}) {
  return jsonEncode({
    'schemaVersion': 1,
    'id': id,
    'name': 'Contoh $id',
    'version': '1.0.0',
    'kind': 'extension',
    'capabilities': capabilities,
    'entry': 'https://plugins.example.com/entry.json',
    'artifact': 'https://cdn.example.com/plugin.zip',
    'sha256': hutatsuPluginSha256Hex(
      utf8.encode('artefak-$id'),
    ),
    'entrySha256': entrySha256,
    'nsfw': false,
    'minAppVersion': '2.3.0',
  });
}

HutatsuInstallWriteRequest _request({
  String id = 'contoh.resmi',
  List<String> capabilities = const ['catalogProvide'],
  String? pin,
}) {
  final entryBytes = utf8.encode(
    jsonEncode({
      'schemaVersion': 1,
      'runtime': 'declarative',
      'hooks': {
        'catalogProvide': {
          'endpoint':
              'https://plugins.example.com/catalog'
                  '?page={page}',
        },
      },
    }),
  );
  final manifestBytes = utf8.encode(
    _manifestJson(
      entrySha256: hutatsuPluginSha256Hex(entryBytes),
      id: id,
      capabilities: capabilities,
    ),
  );
  final manifest = hutatsuPluginParseManifest(
    utf8.decode(manifestBytes),
  ).manifest!;
  return HutatsuInstallWriteRequest(
    manifestBytes: manifestBytes,
    entryBytes: entryBytes,
    entrySha256Pin:
        pin ?? hutatsuPluginSha256Hex(entryBytes),
    provenance: HutatsuExtensionProvenance.official,
    enabledForProfile: true,
    consentBinding:
        HutatsuPluginConsentBinding.fromManifest(manifest),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late Box<String> box;

  void registerProfile({
    bool loaded = true,
    bool kids = false,
    String identity = 'owner-a:default',
    bool nsfwToggle = false,
  }) {
    sl.registerSingleton<ViewerProfileStore>(
      _FakeProfileStore(
        loaded: loaded,
        kids: kids,
        identity: identity,
      ),
    );
    sl.registerSingleton<PlaybackPrefs>(
      _FakePlaybackPrefs(nsfwToggle),
    );
  }

  // Penulis dibangun persis seperti registrasi DI:
  // store + konteks gate bersama + kunci profil
  // bersama.
  HutatsuInstallStoreWriter diWriter(
    HutatsuInstalledRecordStore store,
  ) {
    return HutatsuInstallStoreWriter(
      store: store,
      contextProvider: managedExtensionGateContext,
      profileKeyProvider: managedExtensionProfileKey,
    );
  }

  HutatsuInstalledRecordStore diStore() {
    return HutatsuInstalledRecordStore(
      box,
      profileKeyProvider: managedExtensionProfileKey,
    );
  }

  setUp(() async {
    // PackageInfo memperbarui kAppVersion saat boot;
    // literal awal 1.0.0 fail-closed minAppVersion.
    kAppVersion = '2.3.7';
    await sl.reset();
    IncognitoMode.notifier.value = false;
    tempDir = await Directory.systemTemp.createTemp(
      'hutatsu_writer_di_',
    );
    Hive.init(tempDir.path);
    box = await Hive.openBox<String>('test_writer_di');
  });

  tearDown(() async {
    kAppVersion = '1.0.0';
    IncognitoMode.notifier.value = false;
    await sl.reset();
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  group('DI penulis store Ekstensi Terkelola', () {
    test(
        'tanpa registrasi konteks fail-closed dan '
        'kunci profil null', () {
      final context = managedExtensionGateContext();
      expect(context.identityLoaded, isFalse);
      expect(context.isKids, isTrue);
      expect(context.isIncognito, isFalse);
      expect(context.adultToggle18, isFalse);
      expect(context.approvedCapabilities, isEmpty);
      expect(managedExtensionProfileKey(), isNull);
    });

    test(
        'konteks segar mengikuti profil, toggle 18+, '
        'dan incognito', () {
      registerProfile(nsfwToggle: true);
      var context = managedExtensionGateContext();
      expect(context.identityLoaded, isTrue);
      expect(context.isKids, isFalse);
      expect(context.adultToggle18, isTrue);
      expect(
        managedExtensionProfileKey(),
        'owner-a:default',
      );

      IncognitoMode.notifier.value = true;
      context = managedExtensionGateContext();
      expect(context.isIncognito, isTrue);
    });

    test(
        'identitas belum termuat: kunci null walau '
        'profil terdaftar', () {
      registerProfile(loaded: false);
      expect(
        managedExtensionGateContext().identityLoaded,
        isFalse,
      );
      expect(managedExtensionProfileKey(), isNull);
    });

    test(
        'penulis DI memasang resmi deklaratif dan '
        'store membacanya untuk profil aktif',
        () async {
      registerProfile();
      final store = diStore();
      expect(await store.loadRecords(), isEmpty);

      final result = await diWriter(store).install(
        _request(),
      );
      expect(result.isInstalled, isTrue);
      expect(box.keys, ['contoh.resmi']);

      final raw = await store.loadRecords();
      expect(raw, hasLength(1));
      expect(raw.single.enabledForProfile, isTrue);
      expect(raw.single.consentBinding, isNotNull);
    });

    test(
        'incognito memblokir, flag kids lama tidak '
        'tanpa byte tersimpan', () async {
      registerProfile();
      IncognitoMode.notifier.value = true;
      var result = await diWriter(diStore()).install(
        _request(),
      );
      expect(
        result.decision,
        HutatsuInstallWriteDecision.blockedGate,
      );
      expect(box.keys, isEmpty);

      IncognitoMode.notifier.value = false;
      await sl.reset();
      registerProfile(kids: true);
      result = await diWriter(diStore()).install(
        _request(),
      );
      // Mode Anak dihapus: flag lama tidak memblokir penulis.
      expect(
        result.decision,
        isNot(HutatsuInstallWriteDecision.blockedGate),
      );
    });

    test(
        'kemampuan sensitif tanpa persetujuan UI '
        'ditolak fail-closed', () async {
      registerProfile();
      final result = await diWriter(diStore()).install(
        _request(
          capabilities: const [
            'catalogProvide',
            'networkFetch',
          ],
        ),
      );
      expect(result.isInstalled, isFalse);
      expect(
        result.decision,
        HutatsuInstallWriteDecision.rejectedManifest,
      );
      expect(box.keys, isEmpty);
    });

    test('pin rusak ditolak sebelum parse', () async {
      registerProfile();
      final result = await diWriter(diStore()).install(
        _request(
          pin: hutatsuPluginSha256Hex(
            utf8.encode('lain'),
          ),
        ),
      );
      expect(
        result.decision,
        HutatsuInstallWriteDecision.rejectedPin,
      );
      expect(box.keys, isEmpty);
    });

    test(
        'injector mendaftarkan penulis tepat satu '
        'kali di situs store', () {
      final source = File(
        'lib/core/di/injector.dart',
      ).readAsStringSync();
      expect(
        'registerSingleton<HutatsuInstallStoreWriter>'
            .allMatches(source)
            .length,
        1,
      );
      expect(
        source.contains(
          'contextProvider: '
          'managedExtensionGateContext',
        ),
        isTrue,
      );
      expect(
        source.contains(
          'profileKeyProvider: '
          'managedExtensionProfileKey',
        ),
        isTrue,
      );
    });
  });
}
