// IK1 gate (21 Dec 2026): ONE logo — the owner-chosen torii master mark
// (assets/brand/hutatsu-mark.svg: vermilion torii gate + white play on
// cream) — on every surface: Home, launcher, TV banner, picker, splash,
// About, iOS/tvOS, web. The crescent + katana mark is retired by the
// owner; its hashes are forbidden anywhere in the brand roots, the old
// flutter_launcher_icons / assets/icon/app_icon.png system must stay
// deleted, and the manifest/alias/picker shape is locked so a retired
// logo cannot quietly return. Regenerate surfaces with
// tool/generate_brand_assets.py.
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/app_icon/app_icon_service.dart';
import 'package:hutatsu/core/ui/splash_style.dart';
import 'package:hutatsu/features/onboarding/hutatsu_splash.dart';

String _hash(String path) => sha256.convert(File(path).readAsBytesSync()).toString();

/// Hashes of retired logo artwork. None may exist on any brand surface
/// again: the pre-R-B1 marks, and the crescent + katana renders that
/// IK1 replaced with the torii (HEAD before IK1).
const _forbiddenHashes = <String>{
  // Z app icon / play-era brand icon (assets/icon/app_icon.png et al.)
  '35b6b1ea519b05ed452f004e908d0239d94c5ab87a27717baebf854d894b7aed',
  // Old small mark render (assets/icon/logo_mark.png 192px)
  '4218faf4c928ec486dc84a086f76b15326e4c700da3e14f8510ffe1c9b68bb5e',
  // Old picker previews (all three identical Z renders)
  '0277326c7bbd7cd5b28a4589016a231e725764e8f5bb9c094ccec346989a1e5a',
  // Crescent + katana + Z artwork (splash/About/onboarding/launcher fg)
  '283c4f6375e0046a1dd531096d0242f3f29f9031a1c9ed216536c8e50ec902c5',
  // Play-triangle brand SVG
  '076eb3361a6788d01b1958bc6e9bf1a88f094f511f5556192ff028aecbaf5767',
  // Legacy TV banner text
  'e9dcf4f1c3e4ba873ea9c35685818c82b463f52988ce633d67a782a39d4fafe6',
  // Blue-crescent web OG / favicon
  '575915b578b3537f4afc749312be264d45918b5e53d6a5cd148832539c05249f',
  'e39776376365509501a4678f11a45459992dd31b028823cf62ac81880b70350e',
  // iOS Z icon + brand-mirror artwork icon (1024)
  '1388ecdf410849bd375106e181ec2e2e13f9c5f7c89bddad96b0afb5d4902c3d',
  '76c728ea69c1d21aaee34ce8fcb7cf552c888d8180d22ecffdd016a45a3e90d3',
  // Launcher artwork renders (xxxhdpi legacy + foreground)
  'e9ca9a5d9d1fac088dd89c9540a19499c7ee467ae23f84bb9a790034de84ee64',
  '9bc6123e7a77058da81c7e28323b26c939ae037bea6a2aeda098e21eb9e71d6a',
  // Crescent + katana master SVG / mark render / small mark (pre-IK1)
  'cc62a859caa27395a01c13576031305452968cf03c437d98d0c8777136a9faf4',
  '7bbbdfa2ee7670bf5bcce2d6a30d1c1d254f3a2224baf83c54b0c44786e3377c',
  '1c93aa10b93863ad0a17aa64090c21f99414d8f643c47e93c4fca66300a945c2',
  // Crescent app icon on black (app_icon.png / hutatsu-app-icon / iOS 1024)
  'd3bff7d99ac3dbfb42352df168e86eefd59d3fa2fd73e39911b004e2e45961d7',
  // Crescent picker preview + xxxhdpi launcher icon
  '812738f4bdf1160bf33df44431810c9858f06b6d820a30a34aaed9db86b74a22',
  // Crescent adaptive foreground bitmap + vector
  'ddaeb2457c8a83e7dfb262b0c7efcdc655967b4306b2aca4a126a731f9b246d3',
  '37722109854a1426b99321ced89b47278cd8d9bfa4c65af019b3964159ed7b82',
  // Crescent web favicon SVG + OG image
  '725f8da942fb6663f8bc50c9d6373a282f069735b7aed30a561ad85c016f5ff7',
  '76d9493ac8e04b8307b2b374893c9222ceb875c22f200852900a5398ea2c3bfa',
};

const _brandRoots = [
  'assets/brand',
  'assets/icon',
  'android/app/src/main/res',
  'ios/Runner/Assets.xcassets',
  'tvos/Runner/Assets.xcassets',
  'site',
  'cloudflare/pages-landing/public',
];

void main() {
  test('no retired logo hash survives on any brand surface', () {
    final offenders = <String>[];
    for (final root in _brandRoots) {
      for (final e in Directory(root).listSync(recursive: true)) {
        if (e is! File) continue;
        if (_forbiddenHashes.contains(_hash(e.path))) offenders.add(e.path);
      }
    }
    expect(offenders, isEmpty, reason: 'retired logo artwork: $offenders');
  });

  test('master is the torii, old icon system is deleted', () {
    final master = File('assets/brand/hutatsu-mark.svg').readAsStringSync();
    expect(master, contains('id="torii"'));
    expect(master, contains('#CD3A26')); // vermilion
    expect(master, contains('id="play"'));
    // Retired system: deleted, not merely unreferenced. The
    // regenerate-launcher-icons workflow exists again since
    // rotasi RB2 vc23891, but it renders the torii master via
    // tool/generate_brand_assets.py — not the retired
    // flutter_launcher_icons / app_icon.png system.
    for (final gone in [
      'assets/icon/app_icon.png',
      'assets/icon/preview_crescent.png',
    ]) {
      expect(File(gone).existsSync(), isFalse, reason: gone);
    }
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, isNot(contains('flutter_launcher_icons:')));
    expect(pubspec, isNot(contains('- assets/icon/app_icon.png')));
    expect(pubspec, isNot(contains('preview_crescent')));
    // No Dart surface may name the deleted asset.
    for (final root in ['lib']) {
      for (final e in Directory(root).listSync(recursive: true)) {
        if (e is! File || !e.path.endsWith('.dart')) continue;
        expect(e.readAsStringSync(), isNot(contains('assets/icon/app_icon.png')),
            reason: e.path);
      }
    }
  });

  test('every square surface is the same torii render', () {
    // Brand icon and iOS 1024 are byte-identical renders of the master;
    // the picker preview matches the xxxhdpi launcher icon.
    // iOS icons are the same torii render but written opaque RGB
    // (PNG color type 2, no alpha plane — App Store marketing icon
    // rejects transparency), so they are byte-identical to the
    // brand mirror, not to the RGBA brand app icon.
    final ios1024 = _hash('ios/Runner/Assets.xcassets/AppIcon.appiconset/'
        'Icon-App-1024x1024@1x.png');
    expect(
      _hash('assets/brand/icons/ios/AppIcon.appiconset/'
          'Icon-App-1024x1024@1x.png'),
      ios1024,
    );
    for (final dir in [
      'ios/Runner/Assets.xcassets/AppIcon.appiconset',
      'assets/brand/icons/ios/AppIcon.appiconset',
    ]) {
      for (final e in Directory(dir).listSync()) {
        if (e is! File || !e.path.endsWith('.png')) continue;
        final head = e.readAsBytesSync().sublist(0, 26);
        // IHDR color type at byte 25: 2 = truecolor, no alpha.
        expect(head[25], 2, reason: '${e.path} must be opaque RGB');
      }
    }
    expect(
      _hash('assets/icon/preview_torii.png'),
      _hash('android/app/src/main/res/mipmap-xxxhdpi/ic_launcher_torii.png'),
    );
    // Every Android alias name carries identical artwork per density.
    // (Alias resource ids are persisted and keep their names; the
    // artwork under them is the torii.)
    for (final dens in ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi']) {
      final base = 'android/app/src/main/res/mipmap-$dens';
      expect(_hash('$base/ic_launcher.png'), _hash('$base/ic_launcher_torii.png'));
      expect(
          _hash('$base/ic_launcher_classic.png'), _hash('$base/ic_launcher_torii.png'));
      expect(_hash('$base/ic_launcher_fg.png'),
          _hash('$base/ic_launcher_torii_fg.png'));
      expect(_hash('$base/ic_launcher_classic_fg.png'),
          _hash('$base/ic_launcher_torii_fg.png'));
    }
  });

  test('manifest: torii application icon, banner, aliases anti-orphan', () {
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android:icon="@mipmap/ic_launcher_torii"'));
    expect(manifest, contains('android:banner="@drawable/tv_banner"'));
    expect(manifest, isNot(contains('@mipmap/ic_launcher"')));
    expect(manifest, isNot(contains('@mipmap/ic_launcher_classic"')));
    // Default alias ships enabled; legacy aliases ship disabled (kept so
    // home-screen shortcuts are not orphaned), same torii icon.
    final alias = RegExp(
      r'android:name="\.MainActivity(Torii|Default|Classic)"[^>]*?'
      r'android:enabled="(true|false)"[^>]*?'
      r'android:icon="@mipmap/ic_launcher_torii"',
      dotAll: true,
    );
    final found = {
      for (final m in alias.allMatches(manifest)) m.group(1): m.group(2),
    };
    expect(found, {'Torii': 'true', 'Default': 'false', 'Classic': 'false'});
    // Notification small icon is the monochrome silhouette of the one
    // mark, not the full-colour launcher tile.
    final notify =
        File('lib/core/notify/notification_service.dart').readAsStringSync();
    expect(notify, contains("'@drawable/ic_launcher_torii_mono'"));
    // Adaptive icons: vector torii foreground + monochrome, all names,
    // on the cream ground of the owner-chosen logo.
    for (final name in ['ic_launcher', 'ic_launcher_torii', 'ic_launcher_classic']) {
      final xml = File('android/app/src/main/res/mipmap-anydpi-v26/$name.xml')
          .readAsStringSync();
      expect(xml, contains('@drawable/ic_launcher_torii_fg'), reason: name);
      expect(xml, contains('@drawable/ic_launcher_torii_mono'), reason: name);
    }
    final fg = File('android/app/src/main/res/drawable/ic_launcher_torii_fg.xml')
        .readAsStringSync();
    expect(fg, contains('#CD3A26'));
    final colors =
        File('android/app/src/main/res/values/colors.xml').readAsStringSync();
    expect(colors, contains('<color name="ic_launcher_bg">#F3EAD8</color>'));
  });

  test('picker and splash offer only the torii (plus wordmark splash)', () {
    expect(AppIconService.options.map((o) => o.id), ['torii']);
    expect(AppIconService.options.single.asset,
        'assets/icon/preview_torii.png');
    expect(SplashStyle.options.map((o) => o.id), ['hutatsu', 'wordmark']);
    expect(HutatsuSplash.artworkAsset, 'assets/brand/hutatsu-mark.png');
    for (final gone in [
      'assets/brand/hutatsu-logo-artwork.png',
      'assets/icon/preview_default.png',
      'assets/icon/preview_classic.png',
    ]) {
      expect(File(gone).existsSync(), isFalse, reason: gone);
    }
  });

  test('web surfaces wear the master mark, no legacy brand text', () {
    final icon = File('site/icon.svg').readAsStringSync();
    expect(icon, contains('#CD3A26')); // vermilion torii of the master
    expect(icon, contains('#F3EAD8')); // cream ground
    expect(icon, contains('id="torii"'));
    expect(icon, isNot(contains('#F80C19'))); // retired katana slash
    final favicon =
        File('cloudflare/pages-landing/public/favicon.svg').readAsStringSync();
    expect(favicon, contains('#CD3A26')); // vermilion torii of the master
    expect(favicon, contains('#F3EAD8')); // cream ground
    expect(favicon, contains('id="torii"'));
    final reset = File('web_reset/index.html').readAsStringSync();
    expect(reset, contains('HUTA'));
    expect(reset.toLowerCase(), isNot(contains('zange')));
  });

  testWidgets('golden: splash mark and Home-size mark are the torii',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          backgroundColor: Color(0xFFF3EAD8),
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                HutatsuSplash(progress: 1, size: 160),
                SizedBox(height: 16),
                Image(
                  image: AssetImage('assets/icon/logo_mark.png'),
                  width: 36,
                  height: 36,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('../../goldens/logo_torii.png'),
    );
  });
}
