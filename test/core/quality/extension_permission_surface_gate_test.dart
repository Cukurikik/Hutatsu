import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Gerbang AY13 permukaan izin ekstensi (22 Des 2026 siklus41,
/// diperketat siklus42 jarum review41 RB1->RB2 #1 + siklus43 jarum
/// review42 #4: needle refleksi/native, source-set debug/profile/
/// release, strip nested block comment + triple-quote): resep izin per
/// ekstensi dimulai dari peta permukaan yang persis. Kode ekstensi
/// DEX/.cs3 berjalan in-process izin penuh aplikasi dan WebView
/// unrestricted menjalankan JS situs apa adanya — permukaan baru di
/// kelas ini TIDAK boleh muncul diam-diam. Siklus41 needle hanya
/// DexClassLoader sehingga PathClassLoader PluginHost.kt (load .cs3
/// 2 situs) + DexFile Kotatsu luput peta, dan file yang hanya
/// menyebut loader di komentar (AppInfo + 5 bridge) ikut terhitung.
/// Kini: needle set lengkap classloader DEX, komentar distrip
/// (mention komentar bukan permukaan), peta per needle persis.
/// File loader/unrestricted baru = gerbang merah sampai peta izin
/// per ekosistem diperbarui sadar di sini (review silang menilai
/// izinnya). Ini bukan sandbox kode arbitrer (tahap 4, gerbang
/// owner) dan bukan gate umur; sumber manga bawaan tidak disentuh.
void main() {
  /// Buang komentar blok + baris tanpa membuang isi string, supaya
  /// mention di KDoc/komentar tidak terhitung permukaan loader dan
  /// URL di string tidak memotong baris kode.
  String stripComments(String src) {
    final out = StringBuffer();
    var i = 0;
    while (i < src.length) {
      final c = src[i];
      final next = i + 1 < src.length ? src[i + 1] : '';
      if (c == '/' && next == '*') {
        // Block comment Kotlin BERSARANG: penutup pertama hanya
        // menutup sarang terdalam (siklus43 jarum review42 #4).
        var depth = 1;
        i += 2;
        while (i < src.length && depth > 0) {
          if (src.startsWith('/*', i)) {
            depth++;
            i += 2;
          } else if (src.startsWith('*/', i)) {
            depth--;
            i += 2;
          } else {
            i++;
          }
        }
        out.write(' ');
      } else if (c == '/' && next == '/') {
        final end = src.indexOf('\n', i);
        i = end < 0 ? src.length : end;
      } else if (src.startsWith('"""', i) ||
          src.startsWith("'''", i)) {
        // Triple-quote Kotlin/Dart: salin utuh, kutip tunggal di
        // dalamnya tidak mengakhiri string.
        final q = src.substring(i, i + 3);
        final end = src.indexOf(q, i + 3);
        final stop = end < 0 ? src.length : end + 3;
        out.write(src.substring(i, stop));
        i = stop;
      } else if (c == '"' || c == "'") {
        // String/char literal: salin apa adanya, escape dihormati.
        out.write(c);
        i++;
        while (i < src.length && src[i] != c) {
          if (src[i] == '\\' && i + 1 < src.length) {
            out.write(src.substring(i, i + 2));
            i += 2;
          } else {
            out.write(src[i]);
            i++;
          }
        }
        if (i < src.length) {
          out.write(src[i]);
          i++;
        }
      } else {
        out.write(c);
        i++;
      }
    }
    return out.toString();
  }

  Map<String, Set<String>> filesByNeedle(
      String root, List<String> needles,
      {List<String> extensions = const ['.kt', '.java', '.dart']}) {
    final found = {for (final n in needles) n: <String>{}};
    void walk(Directory dir) {
      for (final e in dir.listSync(followLinks: false)) {
        if (e is Directory) {
          walk(e);
        } else if (e is File &&
            extensions.any((ext) => e.path.endsWith(ext))) {
          final code = stripComments(e.readAsStringSync());
          for (final n in needles) {
            if (code.contains(n)) found[n]!.add(e.path);
          }
        }
      }
    }

    if (Directory(root).existsSync()) walk(Directory(root));
    return found;
  }


  /// Jumlah situs per file per needle (siklus44 jarum review43 #2):
  /// peta file saja meloloskan situs kedua di file yang sama.
  Map<String, Map<String, int>> countsByNeedle(
      String root, List<String> needles) {
    final found = {for (final n in needles) n: <String, int>{}};
    void walk(Directory dir) {
      for (final e in dir.listSync(followLinks: false)) {
        if (e is Directory) {
          walk(e);
        } else if (e is File &&
            (e.path.endsWith('.kt') || e.path.endsWith('.java'))) {
          final code = stripComments(e.readAsStringSync());
          for (final n in needles) {
            final c = n.allMatches(code).length;
            if (c > 0) found[n]![e.path] = c;
          }
        }
      }
    }

    if (Directory(root).existsSync()) walk(Directory(root));
    return found;
  }

  /// Seperti filesByNeedle tapi pola regex (siklus47 jarum
  /// review46 #1): alias/wildcard spasi longgar tidak tertangkap
  /// needle substring persis.
  Map<String, Set<String>> filesByPattern(
      String root, Map<String, RegExp> patterns) {
    final found = {for (final n in patterns.keys) n: <String>{}};
    void walk(Directory dir) {
      for (final e in dir.listSync(followLinks: false)) {
        if (e is Directory) {
          walk(e);
        } else if (e is File &&
            (e.path.endsWith('.kt') || e.path.endsWith('.java'))) {
          final code = stripComments(e.readAsStringSync());
          patterns.forEach((name, re) {
            if (re.hasMatch(code)) found[name]!.add(e.path);
          });
        }
      }
    }

    if (Directory(root).existsSync()) walk(Directory(root));
    return found;
  }

  test('AY13: permukaan classloader DEX produksi persis peta izin', () {
    const base = 'android/app/src/main/kotlin/com/hutatsu/app';
    const needles = [
      'DexClassLoader',
      'PathClassLoader',
      'InMemoryDexClassLoader',
      'DexFile',
      'URLClassLoader',
      // Siklus43 jarum review42 #4: permukaan kode arbitrer bukan
      // hanya classloader — loadClass/refleksi/native ikut dipeta.
      'loadClass',
      'Class.forName',
      'getDeclaredMethod',
      'getDeclaredField',
      'System.load(',
      'System.loadLibrary',
      'defineClass',
      'setAccessible',
    ];
    final found = filesByNeedle('android/app/src/main', needles,
        extensions: const ['.kt', '.java']);
    // Source-set lain yang ikut ter-build produksi/debug/profile:
    // loader di release/ dulu luput gate (M8 reviewer). Kini nol
    // .kt/.java di ketiganya; file baru di sana wajib masuk peta.
    for (final set in const ['debug', 'profile', 'release']) {
      final other = filesByNeedle('android/app/src/$set', needles,
          extensions: const ['.kt', '.java']);
      for (final n in needles) {
        expect(other[n], isEmpty,
            reason: 'permukaan $n di source-set $set di luar peta '
                'izin AY13: ${other[n]}');
      }
    }
    const expected = <String, Set<String>>{
      // 7 loader DEX nyata (import/konstruksi). Bridge yang hanya
      // menyebut DexClassLoader di komentar + AppInfo (komentar
      // MangaDex) TIDAK masuk: bukan permukaan.
      'DexClassLoader': {
        '$base/aniyomi/AniyomiExtensionLoader.kt',
        '$base/dexgate/HutatsuExtDexLoader.kt',
        '$base/echo/EchoBridge.kt',
        '$base/ireader/IReaderExtensionLoader.kt',
        '$base/kotatsu/KotatsuExtensionLoader.kt',
        '$base/mihon/MihonExtensionLoader.kt',
        '$base/tsundoku/TsundokuExtensionLoader.kt',
      },
      // Plugin .cs3 CloudStream: 2 situs konstruksi PluginHost.
      'PathClassLoader': {'$base/cloudstream/PluginHost.kt'},
      'InMemoryDexClassLoader': <String>{},
      // Enumerasi kelas jar Kotatsu.
      'DexFile': {'$base/kotatsu/KotatsuExtensionLoader.kt'},
      'URLClassLoader': <String>{},
      // loadClass: 7 loader DEX + PluginHost .cs3, persis file
      // yang sudah di peta classloader di atas (basis db0a05b4).
      'loadClass': {
        '$base/aniyomi/AniyomiExtensionLoader.kt',
        '$base/cloudstream/PluginHost.kt',
        '$base/dexgate/HutatsuExtDexLoader.kt',
        '$base/echo/EchoBridge.kt',
        '$base/ireader/IReaderExtensionLoader.kt',
        '$base/kotatsu/KotatsuExtensionLoader.kt',
        '$base/mihon/MihonExtensionLoader.kt',
        '$base/tsundoku/TsundokuExtensionLoader.kt',
      },
      'Class.forName': {
        '$base/DiscordPresenceBridge.kt',
        'android/app/src/main/kotlin/eu/kanade/tachiyomi/util/system/DeviceUtil.kt',
      },
      'getDeclaredMethod': {
        '$base/mihon/MihonBridge.kt',
        'android/app/src/main/kotlin/eu/kanade/tachiyomi/util/system/DeviceUtil.kt',
      },
      'getDeclaredField': {
        'android/app/src/main/kotlin/eu/kanade/tachiyomi/util/system/DeviceUtil.kt',
      },
      // System.load( path absolut: nol. loadLibrary nama: Discord
      // RPC + keyframethumbs Native (VendoredAppShims/Clients
      // hanya komentar, keluar peta sesudah strip).
      'System.load(': <String>{},
      'System.loadLibrary': {
        '$base/DiscordPresenceBridge.kt',
        'android/app/src/main/kotlin/keyframethumbs/Native.kt',
      },
      'defineClass': <String>{},
      'setAccessible': <String>{},
    };
    for (final needle in expected.keys) {
      expect(found[needle], expected[needle],
          reason: 'permukaan $needle berubah: loader baru wajib '
              'masuk peta izin per ekstensi AY13 dulu '
              '(signer/TOFU/karantina + review silang), hilang = '
              'perbarui peta sadar. Selisih: '
              'baru=${found[needle]!.difference(expected[needle]!)} '
              'hilang=${expected[needle]!.difference(found[needle]!)}');
    }
    // Jumlah situs per file persis (siklus44 jarum review43 #2,
    // basis a694cf98 strip-komentar): situs refleksi/native/load
    // tambahan di file yang sudah terpetakan = permukaan izin
    // baru, wajib perbarui peta sadar + review silang.
    const deviceUtil =
        'android/app/src/main/kotlin/eu/kanade/tachiyomi/util/system/DeviceUtil.kt';
    const expectedCounts = <String, Map<String, int>>{
      'DexClassLoader': {
        '$base/aniyomi/AniyomiExtensionLoader.kt': 2,
        '$base/dexgate/HutatsuExtDexLoader.kt': 2,
        '$base/echo/EchoBridge.kt': 2,
        '$base/ireader/IReaderExtensionLoader.kt': 2,
        '$base/kotatsu/KotatsuExtensionLoader.kt': 2,
        '$base/mihon/MihonExtensionLoader.kt': 2,
        '$base/tsundoku/TsundokuExtensionLoader.kt': 2,
      },
      // PluginHost: import + 2 situs konstruksi PathClassLoader(.
      'PathClassLoader': {'$base/cloudstream/PluginHost.kt': 3},
      'InMemoryDexClassLoader': {},
      'DexFile': {'$base/kotatsu/KotatsuExtensionLoader.kt': 2},
      'URLClassLoader': {},
      'loadClass': {
        '$base/aniyomi/AniyomiExtensionLoader.kt': 1,
        '$base/cloudstream/PluginHost.kt': 2,
        '$base/dexgate/HutatsuExtDexLoader.kt': 1,
        '$base/echo/EchoBridge.kt': 1,
        '$base/ireader/IReaderExtensionLoader.kt': 1,
        '$base/kotatsu/KotatsuExtensionLoader.kt': 4,
        '$base/mihon/MihonExtensionLoader.kt': 1,
        '$base/tsundoku/TsundokuExtensionLoader.kt': 1,
      },
      'Class.forName': {
        '$base/DiscordPresenceBridge.kt': 1,
        deviceUtil: 2,
      },
      'getDeclaredMethod': {
        '$base/mihon/MihonBridge.kt': 1,
        deviceUtil: 2,
      },
      'getDeclaredField': {deviceUtil: 1},
      'System.load(': {},
      'System.loadLibrary': {
        '$base/DiscordPresenceBridge.kt': 2,
        'android/app/src/main/kotlin/keyframethumbs/Native.kt': 1,
      },
      'defineClass': {},
      'setAccessible': {},
    };
    final counts =
        countsByNeedle('android/app/src/main', needles);
    for (final needle in expectedCounts.keys) {
      expect(counts[needle], expectedCounts[needle],
          reason: 'jumlah situs $needle per file berubah dari peta '
              'izin AY13 siklus44: situs baru/hilang wajib '
              'diperbarui sadar. Aktual: ${counts[needle]}');
    }
    // Situs konstruksi PluginHost persis 2: situs load .cs3 ketiga
    // = permukaan izin baru walau file sama.
    final pluginHost = stripComments(
        File('$base/cloudstream/PluginHost.kt').readAsStringSync());
    expect('PathClassLoader('.allMatches(pluginHost).length, 2,
        reason: 'situs konstruksi PathClassLoader PluginHost '
            'berubah dari 2: perbarui peta izin AY13 sadar');
  });

  test('AY13: permukaan JavaScriptMode.unrestricted persis peta izin', () {
    final found = filesByNeedle('lib', const ['JavaScriptMode.unrestricted'],
        extensions: const ['.dart'])['JavaScriptMode.unrestricted'];
    const expected = {
      // Turnstile auth + embed player film: dua permukaan JS situs
      // yang diketahui di basis lime a92fe750 (angka antar-basis
      // bergerak, wajib dikutip dengan basis).
      'lib/features/auth/turnstile_widget.dart',
      'lib/features/sources/film_embed_player_screen.dart',
    };
    expect(found, expected,
        reason: 'permukaan WebView unrestricted berubah: JS situs '
            'baru wajib masuk peta izin AY13 dulu. Selisih: '
            'baru=${found!.difference(expected)} '
            'hilang=${expected.difference(found)}');
  });

  test('AY13: izin per ekosistem persis peta (manifest + API host)',
      () {
    // Siklus44 jarum review43 #2: izin per ekosistem jadi gate,
    // bukan catatan. Ekstensi DEX/.cs3 berjalan in-process dengan
    // izin aplikasi penuh, jadi (a) uses-permission manifest
    // dipin persis, (b) API host berbahaya nol di semua dir
    // ekosistem, (c) permukaan jaringan/file/prefs/WebView/pkg
    // per ekosistem dipeta per file. Ini bukan sandbox kode
    // arbitrer (gerbang owner) dan bukan gate umur.
    // Siklus45 jarum review44 #5: set nama saja meloloskan
    // maxSdkVersion dinaikkan (BLUETOOTH/BLUETOOTH_ADMIN/
    // ACCESS_FINE_LOCATION 30, WRITE_EXTERNAL_STORAGE 28) dan
    // manifest debug/profile/release tidak dipin. Pin nama ->
    // maxSdkVersion persis (null = tanpa batas) + source-set lain.
    // Siklus46 jarum review45 #4: maxSdk saja meloloskan
    // usesPermissionFlags BLUETOOTH_SCAN (neverForLocation =
    // janji tidak menurunkan lokasi; hilang = izin lokasi
    // implisit) + tools:targetApi berubah diam-diam. Nilai pin
    // = max/flags/target dari tag utuh (urutan atribut bebas).
    Map<String, String> permsOf(String set) {
      final text = File('android/app/src/$set/AndroidManifest.xml')
          .readAsStringSync();
      // Siklus49 jarum review48 #3: atribut kutip-tunggal
      // (XML sah, merger Android menerima) lolos regex
      // kutip-ganda. Terima kedua kutip.
      String? attr(String tag, String name) {
        // Siklus50 jarum review49 #1: spasi sekitar '=' sah
        // di XML (glEsVersion = '0x20000') lolos regex tanpa
        // spasi; batas nama juga dipin (xandroid:name bukan
        // android:name).
        final m = RegExp(
                '(?:^|\\s)$name\\s*=\\s*(?:"([^"]*)"|\'([^\']*)\')')
            .firstMatch(tag);
        return m?.group(1) ?? m?.group(2);
      }

      // Audit siklus49: nilai hanya max/flags/target
      // meloloskan atribut lain uses-permission, mis.
      // tools:node="remove" (merger menghapus izin) —
      // sisa atribut selain name/max/flags/target dipin.
      // Siklus50 jarum review49 #1: tools:node = "remove"
      // (spasi sekitar '=') juga masuk sisa.
      String sisaOf(String tag) {
        const known = {
          'android:name',
          'android:maxSdkVersion',
          'android:usesPermissionFlags',
          'tools:targetApi',
        };
        final pairs =
            RegExp(r'''\s([\w:.-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')''')
                .allMatches(tag)
                .where((a) => !known.contains(a.group(1)))
                .map((a) =>
                    '${a.group(1)}=${a.group(2) ?? a.group(3)}')
                .toList()
              ..sort();
        return pairs.join(' ');
      }
      final tags =
          RegExp(r'<uses-permission[^>]*>').allMatches(text).toList();
      final map = <String, String>{
        for (final m in tags)
          attr(m.group(0)!, 'android:name')!
                  .replaceFirst('android.permission.', ''):
              'max=${attr(m.group(0)!, 'android:maxSdkVersion')} '
                  'flags=${attr(m.group(0)!, 'android:usesPermissionFlags')} '
                  'target=${attr(m.group(0)!, 'tools:targetApi')} '
                  'sisa=${sisaOf(m.group(0)!)}',
      };
      // Siklus47 jarum review46 #3: map last-wins meloloskan tag
      // uses-permission duplikat yang ditimpa tag pin sesudahnya.
      expect(tags.length, map.length,
          reason: 'tag uses-permission duplikat di manifest $set: '
              '${tags.length} tag vs ${map.length} nama');
      return map;
    }

    // Siklus47 jarum review46 #3: permukaan manifest di luar
    // uses-permission belum dipin — <permission> mendeklarasikan
    // izin baru, <uses-feature> required=true menyaring perangkat,
    // <uses-library> memuat library sistem. Pin nama -> required
    // persis per source-set (duplikat juga merah).
    Map<String, String> surfaceOf(String set, String tag) {
      final text = File('android/app/src/$set/AndroidManifest.xml')
          .readAsStringSync();
      String? attr(String t, String name) {
        // Siklus50 jarum review49 #1: spasi sekitar '=' +
        // batas nama, sama seperti permsOf.
        final m = RegExp(
                '(?:^|\\s)$name\\s*=\\s*(?:"([^"]*)"|\'([^\']*)\')')
            .firstMatch(t);
        return m?.group(1) ?? m?.group(2);
      }
      final tags = RegExp('<$tag[\\s>][^>]*>').allMatches(text).toList();
      // Siklus48 jarum review47 #3: nilai hanya required
      // meloloskan atribut lain (android:glEsVersion di
      // uses-feature menyaring perangkat). Nilai = semua
      // atribut selain name, terurut — atribut baru apa pun
      // mengubah peta dan merah.
      String attrsOf(String t) {
        // Siklus49 jarum review48 #3: kutip-tunggal juga
        // masuk peta atribut (glEsVersion='...' merah).
        // Siklus50 jarum review49 #1: spasi sekitar '='
        // (glEsVersion = '...') juga masuk peta.
        final pairs =
            RegExp(r'''\s([\w:.-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')''')
                .allMatches(t)
                .where((a) => a.group(1) != 'android:name')
                .map((a) =>
                    '${a.group(1)}=${a.group(2) ?? a.group(3)}')
            .toList()
          ..sort();
        return pairs.join(' ');
      }

      final map = <String, String>{
        for (final m in tags)
          attr(m.group(0)!, 'android:name')!: attrsOf(m.group(0)!),
      };
      expect(tags.length, map.length,
          reason: 'tag $tag duplikat di manifest $set');
      return map;
    }

    expect(surfaceOf('main', 'permission'), <String, String>{},
        reason: '<permission> baru di manifest main di luar peta AY13');
    expect(surfaceOf('main', 'uses-library'), <String, String>{},
        reason: '<uses-library> baru di manifest main di luar peta AY13');
    expect(surfaceOf('main', 'uses-feature'), {
      'android.hardware.bluetooth': 'android:required=false',
      'android.hardware.camera': 'android:required=false',
      'android.hardware.camera.any': 'android:required=false',
      'android.hardware.camera.autofocus': 'android:required=false',
      'android.hardware.camera.flash': 'android:required=false',
      'android.hardware.camera.front': 'android:required=false',
      'android.hardware.microphone': 'android:required=false',
      'android.hardware.touchscreen': 'android:required=false',
      'android.software.leanback': 'android:required=false',
    }, reason: 'uses-feature manifest main berubah dari peta AY13');
    // Siklus48 jarum review47 #3: <permission-tree>/
    // <permission-group> tidak kena regex <permission[\s>]
    // — pohon/grup izin belum dipin. Keduanya nol di semua
    // source-set basis 92f8426e.
    expect(surfaceOf('main', 'permission-tree'), <String, String>{},
        reason: '<permission-tree> baru di manifest main');
    expect(surfaceOf('main', 'permission-group'), <String, String>{},
        reason: '<permission-group> baru di manifest main');
    for (final set in const ['debug', 'profile', 'release']) {
      for (final tag in const [
        'permission',
        'permission-tree',
        'permission-group',
        'uses-feature',
        'uses-library'
      ]) {
        expect(surfaceOf(set, tag), <String, String>{},
            reason: '<$tag> muncul di manifest $set di luar peta AY13');
      }
    }

    expect(permsOf('main'), {
      'ACCESS_FINE_LOCATION': 'max=30 flags=null target=null sisa=',
      'ACCESS_NETWORK_STATE': 'max=null flags=null target=null sisa=',
      'BLUETOOTH': 'max=30 flags=null target=null sisa=',
      'BLUETOOTH_ADMIN': 'max=30 flags=null target=null sisa=',
      'BLUETOOTH_ADVERTISE': 'max=null flags=null target=null sisa=',
      'BLUETOOTH_CONNECT': 'max=null flags=null target=null sisa=',
      'BLUETOOTH_SCAN': 'max=null flags=neverForLocation target=s sisa=',
      'CAMERA': 'max=null flags=null target=null sisa=',
      'CHANGE_WIFI_MULTICAST_STATE': 'max=null flags=null target=null sisa=',
      'CHANGE_WIFI_STATE': 'max=null flags=null target=null sisa=',
      'FOREGROUND_SERVICE': 'max=null flags=null target=null sisa=',
      'FOREGROUND_SERVICE_CONNECTED_DEVICE': 'max=null flags=null target=null sisa=',
      'FOREGROUND_SERVICE_DATA_SYNC': 'max=null flags=null target=null sisa=',
      'FOREGROUND_SERVICE_MEDIA_PLAYBACK': 'max=null flags=null target=null sisa=',
      'INTERNET': 'max=null flags=null target=null sisa=',
      'POST_NOTIFICATIONS': 'max=null flags=null target=null sisa=',
      'RECORD_AUDIO': 'max=null flags=null target=null sisa=',
      'REQUEST_INSTALL_PACKAGES': 'max=null flags=null target=null sisa=',
      'WAKE_LOCK': 'max=null flags=null target=null sisa=',
      'WRITE_EXTERNAL_STORAGE': 'max=28 flags=null target=null sisa=',
    }, reason: 'uses-permission manifest main berubah (nama, '
        'maxSdkVersion, usesPermissionFlags, atau targetApi): '
        'izin aplikasi baru/lebih luas = izin '
        'baru untuk semua ekstensi in-process, wajib masuk peta '
        'AY13 sadar. Aktual: ${permsOf('main')}');
    expect(permsOf('debug'),
        {'INTERNET': 'max=null flags=null target=null sisa='},
        reason: 'uses-permission debug berubah dari peta AY13');
    expect(permsOf('profile'),
        {'INTERNET': 'max=null flags=null target=null sisa='},
        reason: 'uses-permission profile berubah dari peta AY13');
    expect(permsOf('release'), <String, String>{},
        reason: 'uses-permission release muncul di luar peta AY13');

    // Siklus46 jarum review45 #4 (sebagian): manifest library
    // merged dependensi belum bisa dipin dari gate sumber
    // (butuh merged manifest hasil build), tapi manifest baru
    // di repo tidak boleh luput: set AndroidManifest.xml di
    // android/ persis 4 source-set yang sudah dipin di atas.
    final manifests = Directory('android')
        .listSync(recursive: true, followLinks: false)
        .whereType<File>()
        .map((e) => e.path)
        .where((path) => path.endsWith('/AndroidManifest.xml'))
        .toSet();
    expect(manifests, {
      'android/app/src/main/AndroidManifest.xml',
      'android/app/src/debug/AndroidManifest.xml',
      'android/app/src/profile/AndroidManifest.xml',
      'android/app/src/release/AndroidManifest.xml',
    }, reason: 'AndroidManifest.xml baru di repo di luar peta '
        'AY13: $manifests');

    const base = 'android/app/src/main/kotlin/com/hutatsu/app';
    const danger = [
      'Runtime.getRuntime',
      'ProcessBuilder',
      'ServerSocket',
      'java.net.Socket',
      'TelephonyManager',
      'LocationManager',
      'CameraManager',
      'AudioRecord',
      'MediaRecorder',
      'SmsManager',
      'addJavascriptInterface',
      // Siklus45 jarum review44 #5: Socket polos via wildcard
      // import, layanan sistem lokasi/kamera/telepon, dan alias
      // import loader (DexClassLoader as X) lolos needle lama.
      'Socket',
      'LOCATION_SERVICE',
      'CAMERA_SERVICE',
      'TELEPHONY_SERVICE',
      'DexClassLoader as',
      'PathClassLoader as',
      'InMemoryDexClassLoader as',
      'URLClassLoader as',
      'DexFile as',
      // Siklus46 jarum review45 #4: alias import kategori
      // (OkHttpClient as X) + wildcard import paket kategori
      // melewati needle kategori persis di bawah.
      'OkHttpClient as',
      'HttpURLConnection as',
      'WebView as',
      'PackageManager as',
      'java.io.File as',
      'import okhttp3.*',
      'import java.net.*',
      'import android.webkit.*',
      'import android.content.pm.*',
    ];
    // Siklus47 jarum review46 #1: needle persis 'OkHttpClient as'
    // + 'import okhttp3.*' tidak menangkap spasi ganda/tab atau
    // 'import okhttp3 . *' (Kotlin sah). Pola regex berjangkar
    // baris import (cast 'x as WebView' bukan alias, tidak kena).
    final dangerPatterns = <String, RegExp>{
      'alias kategori/loader': RegExp(
          r'^\s*import\s+.*\b(OkHttpClient|HttpURLConnection|WebView|PackageManager|DexClassLoader|PathClassLoader|InMemoryDexClassLoader|URLClassLoader|DexFile)\s+as\s',
          multiLine: true),
      'alias java.io.File': RegExp(
          r'^\s*import\s+java\.io\.File\s+as\s',
          multiLine: true),
      'wildcard paket kategori': RegExp(
          r'^\s*import\s+(okhttp3|java\.net|java\.io|android\.webkit|android\.content\.pm)\s*\.\s*\*',
          multiLine: true),
      // Siklus48 jarum review47 #4: import java.nio.file.*
      // (Files/Paths/Path/FileSystems, alias maupun wildcard)
      // nol basis 92f8426e — import apa pun dari paket itu
      // merah sampai masuk peta AY13 sadar.
      'import java.nio.file': RegExp(
          r'^\s*import\s+java\.nio\.file',
          multiLine: true),
    };
    const categories = <String, List<String>>{
      'network': ['OkHttpClient', 'HttpURLConnection'],
      // Siklus48 jarum review47 #4: kategori file hanya
      // java.io.File meloloskan java.nio.file.Files/Paths +
      // stream file (RandomAccessFile/FileInputStream/
      // FileOutputStream) — permukaan file yang sama. Basis
      // 92f8426e ketiganya nol di 11 dir ekosistem (grep
      // reviewer + penulis; ByteBuffer tiles/download bukan
      // file, tidak dihitung), jadi peta expected tidak
      // berubah; situs baru apa pun merah.
      'file': [
        'java.io.File',
        'java.nio.file.Files',
        'java.nio.file.Paths',
        // Siklus49 jarum review48 #4: FQ tanpa import
        // java.nio.file.Path.of / FileSystems.getDefault
        // + kotlin.io.path lolos dangerPattern import;
        // basis nol di ekosistem, peta tak berubah.
        'java.nio.file.Path',
        'java.nio.file.FileSystems',
        'kotlin.io.path',
        'RandomAccessFile',
        'FileInputStream',
        'FileOutputStream',
      ],
      'prefs': ['getSharedPreferences'],
      'webview': ['WebView'],
      'pkg': ['PackageManager'],
    };
    // Siklus45 jarum review44 #5: set dir di bawah base
    // dipin persis — dir ekosistem baru (atau cast/download/
    // tiles berubah peran) tidak lagi luput loop 8 ekosistem.
    final dirs = Directory(base)
        .listSync(followLinks: false)
        .whereType<Directory>()
        .map((e) => e.path.split('/').last)
        .toSet();
    expect(dirs, {
      'aniyomi',
      'cast',
      'cloudstream',
      'dexgate',
      'download',
      'echo',
      'extension',
      'extensions',
      'ireader',
      'kotatsu',
      'mihon',
      'tiles',
      'tsundoku',
    }, reason: 'set dir com/hutatsu/app berubah: dir baru wajib '
        'dinilai masuk peta izin ekosistem AY13 dulu. Aktual: $dirs');
    // Peta basis 6f95dc12 strip-komentar: jumlah situs per
    // path relatif per kategori (basename saja meloloskan
    // situs kedua di file sama + tabrakan basename subdir).
    const expected = <String, Map<String, Map<String, int>>>{
      'aniyomi': {
        'network': {
          'AniyomiInjektModules.kt': 4,
          'AniyomiVideoProxy.kt': 3,
        },
        'file': {
          'AniyomiBridge.kt': 1,
          'AniyomiExtensionLoader.kt': 1,
          'AniyomiSourceManager.kt': 2,
        },
        'prefs': {
          'AniyomiBridge.kt': 1,
          'AniyomiInjektModules.kt': 1,
          'AniyomiSourceManager.kt': 1,
        },
        'webview': {},
        'pkg': {
          'AniyomiExtensionLoader.kt': 3,
        },
      },
      'cloudstream': {
        'network': {
          'Doh.kt': 3,
          'RepoManager.kt': 2,
        },
        'file': {
          'CsPluginLoaderActivity.kt': 1,
          'PluginHost.kt': 1,
          'RepoManager.kt': 1,
        },
        'prefs': {
          'CfClearance.kt': 2,
          'DataStore.kt': 1,
          'PluginHost.kt': 1,
          'SubscriptionWorker.kt': 1,
        },
        'webview': {
          'CloudflareKiller.kt': 8,
        },
        'pkg': {},
      },
      'dexgate': {
        'network': {},
        'file': {
          'DexTrust.kt': 1,
          'HutatsuExtDexLoader.kt': 1,
        },
        'prefs': {},
        'webview': {},
        'pkg': {
          'DexTrust.kt': 5,
        },
      },
      'echo': {
        'network': {},
        'file': {
          'EchoBridge.kt': 1,
        },
        'prefs': {
          'EchoBridge.kt': 2,
        },
        'webview': {
          'EchoBridge.kt': 8,
        },
        'pkg': {
          'EchoBridge.kt': 5,
        },
      },
      'ireader': {
        'network': {},
        'file': {
          'IReaderBridge.kt': 1,
          'IReaderExtensionLoader.kt': 1,
        },
        'prefs': {
          'IReaderHost.kt': 1,
        },
        'webview': {
          'IReaderBridge.kt': 4,
          'IReaderHost.kt': 1,
        },
        'pkg': {
          'IReaderExtensionLoader.kt': 3,
        },
      },
      'kotatsu': {
        'network': {
          'KotatsuHost.kt': 3,
        },
        'file': {
          'KotatsuBridge.kt': 4,
          'KotatsuExtensionLoader.kt': 1,
        },
        'prefs': {
          'KotatsuBridge.kt': 1,
          'KotatsuHost.kt': 1,
        },
        'webview': {
          'KotatsuBridge.kt': 4,
          'KotatsuHost.kt': 14,
        },
        'pkg': {},
      },
      'mihon': {
        'network': {},
        'file': {
          'MihonBridge.kt': 1,
          'MihonExtensionLoader.kt': 1,
        },
        'prefs': {},
        'webview': {
          'MihonBridge.kt': 3,
          'SourceWebViewActivity.kt': 17,
        },
        'pkg': {
          'MihonExtensionLoader.kt': 3,
        },
      },
      'tsundoku': {
        'network': {},
        'file': {
          'TsundokuBridge.kt': 1,
          'TsundokuExtensionLoader.kt': 1,
        },
        'prefs': {},
        'webview': {
          'TsundokuBridge.kt': 4,
        },
        'pkg': {
          'TsundokuExtensionLoader.kt': 3,
        },
      },
      // Secondary APK extension (POC): kode ekstensi berjalan
      // out-of-process di APK-nya sendiri, host hanya discovery
      // (queries intent BIND_SERVICE, tanpa uses-permission baru)
      // + bind Binder IPC. Nol loader DEX/refleksi/network/file/
      // prefs/WebView; permukaan pkg = queryIntentServices +
      // getPackageInfo (metadata + signing certificates) di
      // HutatsuExtensionDiscovery.kt, 8 situs PackageManager.
      'extension': {
        'network': {},
        'file': {},
        'prefs': {},
        'webview': {},
        'pkg': {
          'HutatsuExtensionDiscovery.kt': 8,
        },
      },
      // Siklus47 jarum review46 #4: cast/download/tiles dulu hanya
      // dipin nama dir, danger/kategori tidak discan. Kini masuk
      // peta yang sama (basis 2f6b74a9: cast 2 file + tiles 1 file
      // bersih total, download TsRemuxer import java.io.File 1).
      'cast': {
        'network': {},
        'file': {},
        'prefs': {},
        'webview': {},
        'pkg': {},
      },
      'download': {
        'network': {},
        'file': {
          'TsRemuxer.kt': 1,
        },
        'prefs': {},
        'webview': {},
        'pkg': {},
      },
      'tiles': {
        'network': {},
        'file': {},
        'prefs': {},
        'webview': {},
        'pkg': {},
      },
      // Extension APK sekunder (PR #13): klien AIDL/Binder ke
      // aplikasi extension terpasang terpisah. Permukaan izin
      // hanya PackageManager (discovery intent service +
      // verifikasi signature/cert pinning + cek ulang metadata
      // versi API sebelum bind, 10 situs di
      // SecondaryExtensionClient.kt); network/file/prefs/
      // WebView nol — kode extension tidak jalan in-process.
      'extensions': {
        'network': {},
        'file': {},
        'prefs': {},
        'webview': {},
        'pkg': {
          'SecondaryExtensionClient.kt': 10,
        },
      },
    };
    for (final eco in expected.keys) {
      final dir = '$base/$eco';
      final dangerFound = filesByNeedle(dir, danger,
          extensions: const ['.kt', '.java']);
      for (final n in danger) {
        expect(dangerFound[n], isEmpty,
            reason: 'API berbahaya $n muncul di ekosistem $eco: '
                '${dangerFound[n]} — wajib peta izin AY13 + '
                'review silang sebelum mendarat');
      }
      final patternFound = filesByPattern(dir, dangerPatterns);
      for (final n in dangerPatterns.keys) {
        expect(patternFound[n], isEmpty,
            reason: 'pola berbahaya $n (spasi longgar) muncul di '
                'ekosistem $eco: ${patternFound[n]} — wajib peta '
                'izin AY13 + review silang sebelum mendarat');
      }
      for (final cat in categories.keys) {
        final found = countsByNeedle(dir, categories[cat]!);
        final relCounts = <String, int>{};
        for (final perFile in found.values) {
          perFile.forEach((path, c) {
            final rel = path.substring(dir.length + 1);
            relCounts[rel] = (relCounts[rel] ?? 0) + c;
          });
        }
        expect(relCounts, expected[eco]![cat],
            reason: 'permukaan $cat ekosistem $eco (situs per '
                'path) berubah dari peta izin AY13 siklus45. '
                'Aktual: $relCounts');
      }
    }
    // Siklus46 jarum review45 #4: kategori network dijumlah
    // lintas needle meloloskan OkHttpClient diganti
    // HttpURLConnection jumlah sama. Pin per needle persis
    // (satu-satunya kategori multi-needle; basis d87cd882).
    const networkPerNeedle =
        <String, Map<String, Map<String, int>>>{
      'aniyomi': {
        'OkHttpClient': {
          'AniyomiInjektModules.kt': 4,
          'AniyomiVideoProxy.kt': 3,
        },
        'HttpURLConnection': {},
      },
      'cloudstream': {
        'OkHttpClient': {'Doh.kt': 3},
        'HttpURLConnection': {'RepoManager.kt': 2},
      },
      'dexgate': {'OkHttpClient': {}, 'HttpURLConnection': {}},
      'echo': {'OkHttpClient': {}, 'HttpURLConnection': {}},
      'ireader': {'OkHttpClient': {}, 'HttpURLConnection': {}},
      'kotatsu': {
        'OkHttpClient': {'KotatsuHost.kt': 3},
        'HttpURLConnection': {},
      },
      'mihon': {'OkHttpClient': {}, 'HttpURLConnection': {}},
      'tsundoku': {'OkHttpClient': {}, 'HttpURLConnection': {}},
      'extension': {'OkHttpClient': {}, 'HttpURLConnection': {}},
      'cast': {'OkHttpClient': {}, 'HttpURLConnection': {}},
      'download': {'OkHttpClient': {}, 'HttpURLConnection': {}},
      'tiles': {'OkHttpClient': {}, 'HttpURLConnection': {}},
      'extensions': {'OkHttpClient': {}, 'HttpURLConnection': {}},
    };
    for (final eco in networkPerNeedle.keys) {
      final dir = '$base/$eco';
      final found =
          countsByNeedle(dir, categories['network']!);
      for (final needle in categories['network']!) {
        final relCounts = <String, int>{
          for (final e in found[needle]!.entries)
            e.key.substring(dir.length + 1): e.value,
        };
        expect(relCounts, networkPerNeedle[eco]![needle],
            reason: 'permukaan network $needle ekosistem $eco '
                'berubah dari peta per-needle AY13 siklus46 '
                '(tukar needle jumlah sama tidak lolos). '
                'Aktual: $relCounts');
      }
    }
  });
}
