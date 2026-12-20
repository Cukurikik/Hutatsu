// Ronde R-B1 gate: ONE logo — the crescent + katana master mark
// (assets/brand/hutatsu-mark.svg) — on every surface: Home, launcher,
// TV banner, picker, splash, About, iOS/tvOS, web. Pre-R-B1 surfaces
// carried three different marks (play/Z artwork, Z app icon, blue web
// crescent, legacy TV banner text); their hashes are forbidden anywhere
// in the brand roots, and the manifest/alias/picker shape is locked so a
// legacy logo cannot quietly return. Regenerate surfaces with
// tool/generate_brand_assets.py.
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/app_icon/app_icon_service.dart';
import 'package:hutatsu/core/ui/splash_style.dart';
import 'package:hutatsu/features/onboarding/hutatsu_splash.dart';

String _hash(String path) => sha256.convert(File(path).readAsBytesSync()).toString();

/// Hashes of the retired logo artwork (HEAD before R-B1). None may exist
/// on any brand surface again.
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
};

const _brandRoots = [
  'assets/brand',
  'assets/icon',
  'android/app/src/main/res',
  'ios/Runner/Assets.xcassets',
  'tvos/Runner/Assets.xcassets',
  'site',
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

  test('every square surface is the same crescent render', () {
    // App icon, brand icon and iOS 1024 are byte-identical renders of the
    // master; the picker preview matches the xxxhdpi launcher icon.
    final appIcon = _hash('assets/icon/app_icon.png');
    expect(_hash('assets/brand/hutatsu-app-icon.png'), appIcon);
    expect(
      _hash('ios/Runner/Assets.xcassets/AppIcon.appiconset/'
          'Icon-App-1024x1024@1x.png'),
      appIcon,
    );
    expect(
      _hash('assets/brand/icons/ios/AppIcon.appiconset/'
          'Icon-App-1024x1024@1x.png'),
      appIcon,
    );
    expect(
      _hash('assets/icon/preview_crescent.png'),
      _hash('android/app/src/main/res/mipmap-xxxhdpi/ic_launcher_crescent.png'),
    );
    // Every Android alias name carries identical artwork per density.
    for (final dens in ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi']) {
      final base = 'android/app/src/main/res/mipmap-$dens';
      expect(_hash('$base/ic_launcher.png'), _hash('$base/ic_launcher_crescent.png'));
      expect(
          _hash('$base/ic_launcher_classic.png'), _hash('$base/ic_launcher_crescent.png'));
      expect(_hash('$base/ic_launcher_fg.png'),
          _hash('$base/ic_launcher_crescent_fg.png'));
      expect(_hash('$base/ic_launcher_classic_fg.png'),
          _hash('$base/ic_launcher_crescent_fg.png'));
    }
  });

  test('manifest: crescent application icon, banner, aliases anti-orphan', () {
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android:icon="@mipmap/ic_launcher_crescent"'));
    expect(manifest, contains('android:banner="@drawable/tv_banner"'));
    // No surface may name a legacy icon resource.
    expect(manifest, isNot(contains('@mipmap/ic_launcher"')));
    expect(manifest, isNot(contains('@mipmap/ic_launcher_classic"')));
    // Crescent alias ships enabled; legacy aliases ship disabled (kept one
    // release so home-screen shortcuts are not orphaned), same icon.
    final alias = RegExp(
      r'android:name="\.MainActivity(Crescent|Default|Classic)"[^>]*?'
      r'android:enabled="(true|false)"[^>]*?'
      r'android:icon="@mipmap/ic_launcher_crescent"',
      dotAll: true,
    );
    final found = {
      for (final m in alias.allMatches(manifest)) m.group(1): m.group(2),
    };
    expect(found, {'Crescent': 'true', 'Default': 'false', 'Classic': 'false'});
    // Notification small icon is the crescent too.
    final notify =
        File('lib/core/notify/notification_service.dart').readAsStringSync();
    expect(notify, contains("'@mipmap/ic_launcher_crescent'"));
    // Adaptive icons: vector crescent foreground + monochrome, all names.
    for (final name in ['ic_launcher', 'ic_launcher_crescent', 'ic_launcher_classic']) {
      final xml = File('android/app/src/main/res/mipmap-anydpi-v26/$name.xml')
          .readAsStringSync();
      expect(xml, contains('@drawable/ic_launcher_crescent_fg'), reason: name);
      expect(xml, contains('@drawable/ic_launcher_crescent_mono'), reason: name);
    }
  });

  test('picker and splash offer only the crescent (plus wordmark splash)', () {
    expect(AppIconService.options.map((o) => o.id), ['crescent']);
    expect(AppIconService.options.single.asset,
        'assets/icon/preview_crescent.png');
    expect(SplashStyle.options.map((o) => o.id), ['hutatsu', 'wordmark']);
    expect(HutatsuSplash.artworkAsset, 'assets/brand/hutatsu-mark.png');
    // Retired assets are deleted, not merely unreferenced.
    for (final gone in [
      'assets/brand/hutatsu-logo-artwork.png',
      'assets/icon/preview_default.png',
      'assets/icon/preview_classic.png',
    ]) {
      expect(File(gone).existsSync(), isFalse, reason: gone);
    }
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, isNot(contains('preview_default')));
    expect(pubspec, isNot(contains('preview_classic')));
    expect(pubspec, isNot(contains('hutatsu-logo-artwork')));
  });

  test('web surfaces wear the master mark, no legacy brand text', () {
    final icon = File('site/icon.svg').readAsStringSync();
    expect(icon, contains('#F80C19')); // katana slash of the master
    expect(icon, contains('id="mark"'));
    expect(icon, isNot(contains('#38bdf8'))); // old blue crescent
    final reset = File('web_reset/index.html').readAsStringSync();
    expect(reset, contains('HUTA'));
    expect(reset.toLowerCase(), isNot(contains('zange')));
  });

  testWidgets('golden: splash mark and Home-size mark are the crescent',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          backgroundColor: Colors.black,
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
      matchesGoldenFile('../../goldens/logo_crescent.png'),
    );
  });
}
