import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/app_icon/app_icon_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  late AppIconService icons;

  /// What the stand-in PackageManager reports as actually enabled. Null means
  /// the native side is unreadable (the channel throws).
  String? nativeAlias;

  /// Ids the service asked the native side to enable, in order.
  final setCalls = <String>[];

  /// Installed once in setUp so `select()` can reach the channel too — its
  /// 'set' call would otherwise throw MissingPluginException.
  void installNativeStub() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('hutatsu/app_icon'), (
          call,
        ) async {
          if (call.method == 'set') {
            setCalls.add((call.arguments as Map)['id'] as String);
            return true;
          }
          if (call.method != 'current') return null;
          if (nativeAlias == null) throw PlatformException(code: 'unavailable');
          return nativeAlias;
        });
  }

  void nativeSays(String? alias) => nativeAlias = alias;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('app_icon');
    Hive.init(tmp.path);
    await Hive.openBox(AppIconService.boxName);
    AppIconService.isSupported = () => true; // reach the Android-only paths
    nativeAlias = null;
    setCalls.clear();
    installNativeStub();
    icons = AppIconService();
  });

  tearDown(() async {
    AppIconService.resetSupportedForTest();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('hutatsu/app_icon'),
          null,
        );
    await Hive.deleteFromDisk();
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  group('AppIconService.selectedId', () {
    test('defaults to the new logo when nothing has been chosen', () {
      expect(icons.selectedId, AppIconService.defaultId);
    });

    test(
      'falls back to the default for an id this build no longer ships',
      () async {
        // A pref written by a build that offered an icon we since removed. The
        // picker must still show a selection rather than nothing.
        await Hive.box(AppIconService.boxName).put('appIconId', 'retired-icon');

        expect(icons.selectedId, AppIconService.defaultId);
      },
    );

    test('falls back to the default for a non-string value', () async {
      await Hive.box(AppIconService.boxName).put('appIconId', 42);

      expect(icons.selectedId, AppIconService.defaultId);
    });
  });

  group('options', () {
    test('the default option exists and leads the list', () {
      expect(AppIconService.options.first.id, AppIconService.defaultId);
    });

    test('ids are unique — they key the native aliases', () {
      final ids = AppIconService.options.map((o) => o.id).toList();
      expect(ids.toSet().length, ids.length);
    });

    test('every option ships a preview asset', () {
      for (final o in AppIconService.options) {
        expect(
          File(o.asset).existsSync(),
          isTrue,
          reason: '${o.id} points at a missing preview: ${o.asset}',
        );
      }
    });
  });

  group('reconciledId — Settings must show what the launcher shows', () {
    test(
      'a stale pref is corrected to the alias Android has enabled',
      () async {
        // The exact reported bug: an update changed which alias ships enabled,
        // so the pref still said 'classic' while the torii was on screen.
        // 'classic' is no longer offered, so the stale pref is written
        // directly into the box (select() would refuse an unknown id).
        await Hive.box(
          AppIconService.boxName,
        ).put('appIconId', 'classic');
        nativeSays('torii');
        expect(await icons.reconciledId(), 'torii');
        expect(
          icons.selectedId,
          'torii',
          reason: 'the pref is rewritten too',
        );
      },
    );

    test('an agreeing pref is left alone', () async {
      await icons.select(EntityId('torii'));
      nativeSays('torii');
      expect(await icons.reconciledId(), 'torii');
      expect(icons.selectedId, 'torii');
    });

    test('an unreadable native side never clobbers a good pref', () async {
      await icons.select(EntityId('torii'));
      nativeSays(null);
      expect(await icons.reconciledId(), 'torii');
      expect(icons.selectedId, 'torii');
    });

    test('a live legacy alias is migrated to the torii', () async {
      // Update from a build where the user had picked Classic: the alias
      // is still enabled and the pref still names it. Reconciling must
      // rewrite the pref AND ask native to enable the torii, not just
      // read back as the default while Classic stays on the home screen.
      await Hive.box(AppIconService.boxName).put('appIconId', 'classic');
      nativeSays('classic');
      expect(await icons.reconciledId(), 'torii');
      expect(Hive.box(AppIconService.boxName).get('appIconId'), 'torii');
      expect(setCalls, ['torii']);
    });

    test('a legacy pref migrates even when native already moved (R-B1)',
        () async {
      await Hive.box(AppIconService.boxName).put('appIconId', 'default');
      nativeSays('torii');
      expect(await icons.reconciledId(), 'torii');
      expect(Hive.box(AppIconService.boxName).get('appIconId'), 'torii');
      expect(setCalls, ['torii']);
    });

    test('a crescent pref from the pre-torii build migrates to torii',
        () async {
      await Hive.box(AppIconService.boxName).put('appIconId', 'crescent');
      nativeSays('torii');
      expect(await icons.reconciledId(), 'torii');
      expect(Hive.box(AppIconService.boxName).get('appIconId'), 'torii');
      expect(setCalls, ['torii']);
    });

    test('an alias this build does not ship is ignored', () async {
      // 'classic' is no longer offered, so the stale pref is written
      // directly into the box; the pref falls back to the default, and an
      // unknown native alias never rewrites it.
      await Hive.box(
        AppIconService.boxName,
      ).put('appIconId', 'classic');
      nativeSays('some-removed-icon');
      expect(await icons.reconciledId(), 'torii');
      expect(icons.selectedId, 'torii');
    });
  });
}
