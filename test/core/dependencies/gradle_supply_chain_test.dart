import "dart:io";

import "package:flutter_test/flutter_test.dart";

/// Siklus43: komentar Kotlin tidak boleh memalsukan cakupan
/// exclusiveContent (kelas jarum gate workflow RB2 siklus42).
/// Siklus44 (jarum review43): regex lama gagal tiga arah —
/// blok BERSARANG /* /* */ ... */ bocor includeGroup di dalam
/// sarang, // sesudah kode tanpa spasi tidak ter-strip, dan
/// /* di dalam string literal membuang teks asli. Lexer ini
/// sadar string biasa/raw/char + kedalaman sarang blok; //
/// di dalam string URL (https://) utuh karena string opaque.
/// Komentar diganti spasi, newline dipertahankan. Blok tak
/// tertutup dibuang sampai EOF (Kotlin sendiri menolaknya).
/// Siklus45 (jarum review44): string/raw/template yang
/// dipertahankan lexer membuat includeGroup sebagai TEKS di
/// dalamnya terhitung parser regex lama = cakupan palsu, dan
/// unescape replaceAll melonggarkan titik regex. Ekstraksi
/// cakupan kini token-aware (jitpackGroupFilters): hanya
/// panggilan includeGroup/includeGroupByRegex di kode nyata
/// yang terhitung, pola regex dipertahankan apa adanya
/// sesudah unescape string Kotlin (titik ter-escape tetap
/// literal). stripKotlinComments tinggal untuk pin teks.

/// Lewati ekspresi template ${...} Kotlin (i sesudah "${"):
/// string/raw/char/komentar bersarang di dalamnya dilewati
/// utuh, kurung kurawal dihitung. Kembalikan indeks sesudah
/// "}" penutup (atau EOF). Siklus46 (jarum review45):
/// "${f("x")}" dulu mengakhiri skip string di kutip dalam
/// sehingga sisa teks ter-scan sebagai kode.
int _skipKotlinTemplate(String src, int i) {
  var depth = 1;
  while (i < src.length && depth > 0) {
    if (src.startsWith('//', i)) {
      while (i < src.length && src[i] != '\n') {
        i++;
      }
    } else if (src.startsWith('/*', i)) {
      var d = 0;
      while (i < src.length) {
        if (src.startsWith('/*', i)) {
          d++;
          i += 2;
        } else if (src.startsWith('*/', i)) {
          d--;
          i += 2;
          if (d == 0) break;
        } else {
          i++;
        }
      }
    } else if (src.startsWith('"""', i)) {
      i = _skipKotlinRaw(src, i);
    } else if (src[i] == '"') {
      i = _skipKotlinString(src, i);
    } else if (src[i] == "'" &&
        RegExp(r"^'(?:\\.|[^'\\\n])'").hasMatch(src.substring(i))) {
      i += RegExp(r"^'(?:\\.|[^'\\\n])'")
          .firstMatch(src.substring(i))!
          .group(0)!
          .length;
    } else if (src[i] == '{') {
      depth++;
      i++;
    } else if (src[i] == '}') {
      depth--;
      i++;
    } else {
      i++;
    }
  }
  return i;
}

/// Lewati string biasa Kotlin dari kutip pembuka, sadar
/// template ${} bersarang ber-string.
int _skipKotlinString(String src, int start) {
  var i = start + 1;
  while (i < src.length && src[i] != '\n') {
    if (src[i] == '\\') {
      i += 2;
    } else if (src[i] == '"') {
      return i + 1;
    } else if (src.startsWith(r'${', i)) {
      i = _skipKotlinTemplate(src, i + 2);
    } else {
      i++;
    }
  }
  return i;
}

/// Lewati raw string Kotlin """...""" sadar template ${}.
int _skipKotlinRaw(String src, int start) {
  var i = start + 3;
  while (i < src.length) {
    if (src.startsWith('"""', i)) {
      return i + 3;
    } else if (src.startsWith(r'${', i)) {
      i = _skipKotlinTemplate(src, i + 2);
    } else {
      i++;
    }
  }
  return i;
}

String stripKotlinComments(String src) {
  final out = StringBuffer();
  var i = 0;
  bool at(String t) => src.startsWith(t, i);
  while (i < src.length) {
    if (at('//')) {
      while (i < src.length && src[i] != '\n') {
        out.write(' ');
        i++;
      }
    } else if (at('/*')) {
      var depth = 0;
      while (i < src.length) {
        if (at('/*')) {
          depth++;
          out.write('  ');
          i += 2;
        } else if (at('*/')) {
          depth--;
          out.write('  ');
          i += 2;
          if (depth == 0) break;
        } else {
          out.write(src[i] == '\n' ? '\n' : ' ');
          i++;
        }
      }
    } else if (at('"""')) {
      final stop = _skipKotlinRaw(src, i);
      out.write(src.substring(i, stop));
      i = stop;
    } else if (src[i] == '"') {
      final stop = _skipKotlinString(src, i);
      out.write(src.substring(i, stop));
      i = stop;
    } else if (src[i] == "'" &&
        RegExp(r"^'(?:\\.|[^'\\\n])'").hasMatch(src.substring(i))) {
      final m = RegExp(r"^'(?:\\.|[^'\\\n])'").firstMatch(src.substring(i))!;
      out.write(m.group(0));
      i += m.group(0)!.length;
    } else {
      out.write(src[i]);
      i++;
    }
  }
  return out.toString();
}

/// Ekstrak filter exclusiveContent dari kode Kotlin nyata:
/// komentar (bersarang), string biasa/raw (termasuk template
/// ${} di dalamnya) dan char literal dilewati utuh, jadi
/// includeGroup sebagai teks tidak memalsukan cakupan.
/// Siklus46: template bersarang, receiver, raw-string,
/// named-arg, komentar antar-token, unescape Kotlin benar.
({Set<String> exact, List<RegExp> regexes}) jitpackGroupFilters(
    String src) {
  final exact = <String>{};
  final regexes = <RegExp>[];
  var i = 0;
  bool at(String t) => src.startsWith(t, i);
  // Spasi + komentar (bersarang) di antara token panggilan:
  // includeGroup /* x */ ("...") tetap panggilan nyata
  // (siklus46, jarum review45 arah gagal-merah).
  void skipWsComments() {
    while (i < src.length) {
      if (' \t\n\r'.contains(src[i])) {
        i++;
      } else if (at('//')) {
        while (i < src.length && src[i] != '\n') {
          i++;
        }
      } else if (at('/*')) {
        var depth = 0;
        while (i < src.length) {
          if (at('/*')) {
            depth++;
            i += 2;
          } else if (at('*/')) {
            depth--;
            i += 2;
            if (depth == 0) break;
          } else {
            i++;
          }
        }
      } else {
        break;
      }
    }
  }

  // Unescape string Kotlin yang benar (siklus46): \n newline,
  // \t tab, dst; escape tak dikenal (mis. \. di pola regex)
  // dipertahankan apa adanya supaya titik tetap literal.
  String unescapeKotlin(String raw) {
    final buf = StringBuffer();
    var j = 0;
    while (j < raw.length) {
      if (raw[j] == '\\' && j + 1 < raw.length) {
        final c = raw[j + 1];
        const map = {
          't': '\t',
          'b': '\b',
          'n': '\n',
          'r': '\r',
          "'": "'",
          '"': '"',
          '\\': '\\',
          r'$': r'$',
        };
        if (c == 'u' &&
            j + 5 < raw.length &&
            RegExp(r'^[0-9a-fA-F]{4}$')
                .hasMatch(raw.substring(j + 2, j + 6))) {
          buf.writeCharCode(
              int.parse(raw.substring(j + 2, j + 6), radix: 16));
          j += 6;
        } else if (map.containsKey(c)) {
          buf.write(map[c]);
          j += 2;
        } else {
          buf.write('\\');
          buf.write(c);
          j += 2;
        }
      } else {
        buf.write(raw[j]);
        j++;
      }
    }
    return buf.toString();
  }

  while (i < src.length) {
    if (at('//') || at('/*')) {
      skipWsComments();
    } else if (at('"""')) {
      i = _skipKotlinRaw(src, i);
    } else if (src[i] == '"') {
      i = _skipKotlinString(src, i);
    } else if (src[i] == "'" &&
        RegExp(r"^'(?:\\.|[^'\\\n])'").hasMatch(src.substring(i))) {
      i += RegExp(r"^'(?:\\.|[^'\\\n])'")
          .firstMatch(src.substring(i))!
          .group(0)!
          .length;
    } else if (RegExp(r'[A-Za-z_]').hasMatch(src[i])) {
      final start = i;
      while (i < src.length &&
          RegExp(r'[A-Za-z0-9_]').hasMatch(src[i])) {
        i++;
      }
      final word = src.substring(start, i);
      if (word != 'includeGroup' && word != 'includeGroupByRegex') {
        continue;
      }
      // Receiver eksplisit foo.includeGroup(...) bukan filter
      // exclusiveContent (siklus46): karakter non-spasi
      // sebelumnya '.' = bukan panggilan filter.
      var p = start - 1;
      while (p >= 0 && ' \t\n\r'.contains(src[p])) {
        p--;
      }
      if (p >= 0 && src[p] == '.') continue;
      // Method reference ::includeGroup / obj::includeGroup
      // bukan panggilan filter (siklus47, jarum review46).
      if (p >= 1 && src[p] == ':' && src[p - 1] == ':') continue;
      final save = i;
      skipWsComments();
      if (i >= src.length || src[i] != '(') {
        i = save;
        continue;
      }
      i++;
      skipWsComments();
      // Named arg hanya nama parameter sah (siklus47, jarum
      // review46): group= untuk includeGroup, groupRegex=
      // untuk includeGroupByRegex. Nama lain bukan pin.
      final named = RegExp(
              r'^([A-Za-z_][A-Za-z0-9_]*)\s*=(?!=)')
          .firstMatch(src.substring(i));
      if (named != null) {
        final param = named.group(1);
        final sah = word == 'includeGroup'
            ? param == 'group'
            : param == 'groupRegex';
        if (!sah) {
          i = save;
          continue;
        }
        i += named.group(0)!.length;
        skipWsComments();
      }
      String? value;
      if (at('"""')) {
        // Argumen raw-string: nilai literal, template di
        // dalamnya = bukan pin eksak (gagal merah).
        final stop = _skipKotlinRaw(src, i);
        final inner = src.substring(i + 3, stop - 3);
        if (!inner.contains(r'${')) value = inner;
        i = stop;
      } else if (i < src.length && src[i] == '"') {
        final stop = _skipKotlinString(src, i);
        if (stop > i + 1 && src[stop - 1] == '"') {
          final inner = src.substring(i + 1, stop - 1);
          if (!inner.contains(r'${')) value = unescapeKotlin(inner);
        }
        i = stop;
      }
      if (value == null) {
        i = save;
        continue;
      }
      if (word == 'includeGroup') {
        exact.add(value);
      } else {
        // Pola apa adanya: com\\.github tetap titik literal,
        // bukan karakter apa pun (jarum review44).
        regexes.add(RegExp('^(?:$value)\$'));
      }
    } else {
      i++;
    }
  }
  return (exact: exact, regexes: regexes);
}

/// AY6 gate: rantai pasok Gradle tidak boleh kembali longgar diam-diam.
/// Sebelum AY6 tidak ada lockfile/verification metadata, JitPack
/// terdaftar untuk semua grup, dan wrapper tanpa distributionSha256Sum.
/// Grup komponen verification-metadata.xml (siklus48,
/// jarum review47): permukaan metadata-only/classpath di
/// luar lockfile app. Komentar XML dibuang dulu supaya
/// komponen di komentar tidak memalsukan grup; atribut
/// group boleh kutip ganda/tunggal, urutan bebas.
String _xmlUnescape(String v) => v
    .replaceAllMapped(RegExp(r"&#x([0-9a-fA-F]+);"),
        (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)))
    .replaceAllMapped(RegExp(r"&#(\d+);"),
        (m) => String.fromCharCode(int.parse(m.group(1)!)))
    .replaceAll("&lt;", "<")
    .replaceAll("&gt;", ">")
    .replaceAll("&quot;", '"')
    .replaceAll("&apos;", "'")
    .replaceAll("&amp;", "&");

Set<String> verificationMetadataGroups(String meta) {
  final stripped = meta.replaceAll(RegExp(r"<!--[\s\S]*?-->"), " ");
  // Siklus49 (jarum review48): nilai atribut berkutip
  // sebelum group= boleh memuat '>'; entitas XML di nama
  // grup di-unescape supaya tidak kurang-lapor.
  return RegExp(
          r'<component\b(?:[^>"' "'" r']|"[^"]*"|'
          "'[^']*'" r')*?\bgroup\s*=\s*(?:"([^"]+)"|'
          "'([^']+)'" r')')
      .allMatches(stripped)
      .map((m) => _xmlUnescape(m.group(1) ?? m.group(2)!))
      .toSet();
}

void main() {
  test("jitpack exclusiveContent hanya grup yang dipakai", () {
    final root = File("android/build.gradle.kts").readAsStringSync();
    expect(root, contains("exclusiveContent"));
    expect(root, contains("com.github.Blatzar"));
    expect(root, contains(r"com\\.github\\.recloudstream"));
    // Registrasi JitPack polos untuk semua grup tidak boleh kembali.
    expect(
      root,
      isNot(contains('maven { url = uri("https://jitpack.io") } //')),
    );
    // Locking hanya konfigurasi shipped/unit; lockAllConfigurations
    // terbukti memecah debugAndroidTest consistent-resolution.
    expect(root, contains("activateDependencyLocking"));
    expect(root, isNot(contains("lockAllConfigurations()")));
    expect(root, contains('"releaseRuntimeClasspath"'));
  });

  test("mirror maven central sebelum mavenCentral settings+root", () {
    // Native CI a01e12a2: repo.maven.apache.org 429 pada POM
    // kotlin-stdlib/plugin lewat plugins.gradle.org. Mirror
    // Google-hosted wajib sebelum mavenCentral di kedua
    // permukaan resolusi (pluginManagement + allprojects).
    const mirror =
        'maven { url = uri("https://maven-central.'
        'storage-download.googleapis.com/maven2") }';
    for (final path in <String>[
      "android/settings.gradle.kts",
      "android/build.gradle.kts",
    ]) {
      final gradle = File(path).readAsStringSync();
      expect(gradle, contains(mirror), reason: path);
      expect(gradle.indexOf(mirror),
          lessThan(gradle.indexOf("mavenCentral()")),
          reason: path);
    }
    final settings =
        File("android/settings.gradle.kts").readAsStringSync();
    expect(settings, contains("gradlePluginPortal()"));
  });

  test("wrapper distribution sha256 terpin resmi 8.14-all", () {
    final props =
        File("android/gradle/wrapper/gradle-wrapper.properties")
            .readAsStringSync();
    expect(props, contains("gradle-8.14-all.zip"));
    expect(
      props,
      contains(
        "distributionSha256Sum="
        "efe9a3d147d948d7528a9887fa35abcf24ca1a43ad06439996490f77569b02d1",
      ),
    );
  });

  test("lockfile membekukan graf termasuk jitpack", () {
    final lock = File("android/app/gradle.lockfile").readAsStringSync();
    final entries =
        lock.split("\n").where((l) => l.contains("=")).length;
    expect(entries, greaterThan(400),
        reason: "graf transitif menyusut drastis = lockfile rusak");
    expect(lock,
        contains("com.github.recloudstream.cloudstream:library:v4.8.0="));
    expect(lock, contains("com.github.Blatzar:NiceHttp:"));
    expect(lock, contains("releaseRuntimeClasspath"));
    // androidTest sengaja di luar lock (consistent-resolution).
    expect(lock, isNot(contains("debugAndroidTestRuntimeClasspath")));
  });

  test("verification metadata sha256 untuk jitpack + aapt2", () {
    final meta =
        File("android/gradle/verification-metadata.xml")
            .readAsStringSync();
    expect(meta, contains("<verify-metadata>true</verify-metadata>"));
    // Siklus42: verify-signatures diaktifkan sesudah generate
    // pgp,sha256 (trusted-keys ter-embed) dan resolve
    // release/debug/unitTest + compileDebugKotlin hijau di lemon.
    // Artefak tak bertanda tangan + kunci tak terunduh (ignored-keys)
    // tetap lolos checksum; jangan turunkan diam-diam ke false.
    expect(meta, contains("<verify-signatures>true</verify-signatures>"));
    // Rotasi RB6 vc23905: keyserver bawaan Gradle gagal
    // mengunduh kunci plugin Kotlin/AGP/error_prone di runner
    // bersih (CI vc23901 merah Build debug APK + Native),
    // walau checksum cocok. Keyserver ubuntu/openpgp wajib
    // terdaftar agar trusted-keys bisa diverifikasi.
    expect(meta, contains("https://keyserver.ubuntu.com"));
    expect(meta, contains("https://keys.openpgp.org"));
    expect(meta, contains("<trusted-keys>"));
    expect(meta, contains('group="com.github.recloudstream.cloudstream"'));
    expect(meta, contains('group="com.github.Blatzar"'));
    // aapt2 hanya ter-resolve saat build nyata, bukan task
    // dependencies; metadata tanpa entri ini memecah CI.
    expect(meta, contains("aapt2-8.11.1-12782657-linux.jar"));
    final components = "<component ".allMatches(meta).length;
    expect(components, greaterThan(2000));
  });

  test("semua grup jitpack di lockfile tercakup exclusiveContent", () {
    // Review40: filter hanya memuat grup langsung, grup transitif
    // JitPack (teamnewpipe/TeamNewPipe/fast-development) di lockfile
    // di luar filter -> runner bersih gagal resolve, cache lokal
    // menutupi. Guard ini memparse lockfile + filter, bukan daftar
    // tetap, supaya grup transitif baru ikut tertangkap.
    // Siklus45: ekstraksi token-aware; pola regex full-match
    // (review41) dengan titik ter-escape tetap literal.
    final filters = jitpackGroupFilters(
        File("android/build.gradle.kts").readAsStringSync());
    final exact = filters.exact;
    final regexes = filters.regexes;
    final lock = File("android/app/gradle.lockfile").readAsStringSync();
    final groups = lock
        .split("\n")
        .where((l) => l.startsWith("com.github.") && l.contains("="))
        .map((l) => l.split(":").first)
        .toSet();
    expect(groups, isNotEmpty);
    final uncovered = groups
        .where((g) =>
            !exact.contains(g) && !regexes.any((r) => r.hasMatch(g)))
        .toList()
      ..sort();
    expect(uncovered, isEmpty,
        reason: "grup JitPack lockfile di luar exclusiveContent: "
            "$uncovered");
  });

  test("grup com.github metadata tercakup filter atau pengecualian", () {
    // Jarum review47: guard siklus45-47 hanya lockfile app;
    // grup classpath/plugin/metadata-only (absen lockfile)
    // hanya tertangkap resolve cache bersih/CI. Verification
    // metadata memuat semua komponen ter-resolve: grup
    // com.github di sana wajib tercakup exclusiveContent
    // JitPack atau pengecualian non-JitPack eksplisit
    // (terbukti resolve CI bersih tanpa JitPack: repo
    // settings hanya google/mavenCentral/gradlePluginPortal
    // + exclusiveContent 5 filter). Grup com.github baru di
    // metadata = merah sampai diklasifikasi, bukan diam.
    const nonJitpack = {
      "com.github.ben-manes.caffeine",
      "com.github.shyiko.klob",
    };
    final filters = jitpackGroupFilters(
        File("android/build.gradle.kts").readAsStringSync());
    final meta = File("android/gradle/verification-metadata.xml")
        .readAsStringSync();
    final groups = verificationMetadataGroups(meta)
        .where((g) => g.startsWith("com.github."))
        .toSet();
    expect(groups, isNotEmpty);
    final uncovered = groups
        .where((g) =>
            !nonJitpack.contains(g) &&
            !filters.exact.contains(g) &&
            !filters.regexes.any((r) => r.hasMatch(g)))
        .toList()
      ..sort();
    expect(uncovered, isEmpty,
        reason: "grup com.github metadata di luar filter/"
            "pengecualian: $uncovered");
    // Siklus49 (jarum review48): pengecualian non-JitPack
    // basi tidak boleh menutupi grup yang kelak benar-benar
    // dari JitPack — wajib masih ada di metadata.
    expect(nonJitpack.difference(groups), isEmpty,
        reason: "pengecualian non-JitPack basi: "
            "${nonJitpack.difference(groups)}");
    // Siklus49 (jarum review48): regex filter wajib
    // full-match, bukan substring — recloudstreamx /
    // recloudstream-evil tidak tercakup filter Gradle.
    // Konstruksi ter-anchor ^(?:...)$ sejak siklus45;
    // pin ini membuktikannya tetap begitu.
    bool tercakup(String g) =>
        filters.exact.contains(g) ||
        filters.regexes.any((r) => r.hasMatch(g));
    expect(tercakup("com.github.recloudstream.cloudstream"), isTrue);
    expect(tercakup("com.github.recloudstream"), isTrue);
    expect(tercakup("com.github.recloudstreamx"), isFalse);
    expect(tercakup("com.github.recloudstream-evil"), isFalse);
    expect(tercakup("xcom.github.recloudstream"), isFalse);
    // Fixture parser: atribut urutan bebas, kutip tunggal,
    // komentar XML tidak memalsukan grup.
    const fixture = '<component name="a" group="com.github.x" '
        'version="1"/>\n'
        "<component group='com.github.y' name='b'/>\n"
        '<!-- <component group="com.github.evil"/> -->\n'
        '<component group="org.example.z" name="c"/>';
    expect(verificationMetadataGroups(fixture),
        {"com.github.x", "com.github.y", "org.example.z"});
    // Siklus49 (jarum review48): '>' di nilai atribut
    // sebelum group= dan entitas XML di nama grup tidak
    // boleh melewatkan komponen (kurang-lapor).
    const fixture2 = '<component name="a>b" '
        'group="com.github.gt" version="1"/>\n'
        "<component name='c>d' group='com.github.sq'/>\n"
        '<component group="com.github.a&amp;b" name="e"/>\n'
        '<component group="com.github.num&#46;x" name="f"/>';
    expect(verificationMetadataGroups(fixture2), {
      "com.github.gt",
      "com.github.sq",
      "com.github.a&b",
      "com.github.num.x",
    });
  });

  test("release.yml permissions persis read read write", () {
    // Papan RB2 siklus48 wilayah RB6: blok permissions job
    // release belum dipin. Top-level + verify read-only,
    // release satu-satunya contents: write.
    final yml =
        File(".github/workflows/release.yml").readAsStringSync();
    final blocks = <String>[];
    final lines = yml.split("\n");
    for (var i = 0; i < lines.length; i++) {
      final m = RegExp(r"^(\s*)permissions:\s*$").firstMatch(lines[i]);
      if (m == null) continue;
      final indent = m.group(1)!.length;
      final scopes = <String>[];
      for (var j = i + 1; j < lines.length; j++) {
        final sm = RegExp(r"^(\s+)([A-Za-z-]+):\s*(\S+)\s*$")
            .firstMatch(lines[j]);
        if (sm == null || sm.group(1)!.length <= indent) break;
        scopes.add("${sm.group(2)}: ${sm.group(3)}");
      }
      blocks.add("$indent|${scopes.join(",")}");
    }
    expect(blocks, [
      "0|contents: read",
      "4|contents: read",
      "4|contents: write",
    ]);
    expect(yml, isNot(contains('"permissions"')));
    expect(yml, isNot(contains("'permissions'")));
    expect(yml, isNot(contains("write-all")));
    expect(RegExp(r":\s*write\b").allMatches(yml).length, 1,
        reason: "scope write selain contents release");
  });

  test("komentar includeGroup tidak memalsukan cakupan jitpack", () {
    const fixture = '// includeGroup("com.github.evil")\n'
        '/* includeGroup("com.github.blok") */\n'
        'includeGroup("com.github.Blatzar")\n'
        'maven { url = uri("https://jitpack.io") }';
    final stripped = stripKotlinComments(fixture);
    expect(jitpackGroupFilters(fixture).exact, {"com.github.Blatzar"});
    expect(stripped, contains("https://jitpack.io"));
  });

  test("komentar bersarang nospace dan string tidak memalsukan", () {
    // Jarum review43: tiga arah gagal regex siklus43.
    const fixture =
        '/* luar /* dalam */ includeGroup("com.github.sarang")'
        ' masih komentar */\n'
        'val x = 1// includeGroup("com.github.nospace")\n'
        'val s = "/* bukan komentar"\n'
        'includeGroup("com.github.Blatzar")\n'
        'val t = "tutup */"\n'
        'val raw = """/* raw */ // raw"""\n'
        "val c = '/'\n"
        'includeGroup("com.github.After")\n'
        'maven { url = uri("https://jitpack.io") }';
    final stripped = stripKotlinComments(fixture);
    expect(jitpackGroupFilters(fixture).exact,
        {"com.github.Blatzar", "com.github.After"});
    expect(stripped, contains("https://jitpack.io"));
    expect(stripped, contains("/* bukan komentar"));
    expect(stripped, contains("/* raw */ // raw"));
  });

  test("teks string raw template tidak memalsukan cakupan", () {
    // Jarum review44 residual: includeGroup sebagai TEKS di
    // dalam string/raw/template dipertahankan lexer lama
    // sehingga terhitung parser = cakupan palsu; dan
    // unescape replaceAll("\\", "") melonggarkan titik
    // regex (com\\.github -> com.github, titik = karakter
    // apa pun) sehingga grup comXgithubY lolos pola.
    const fixture =
        'val s = "includeGroup(\\"com.github.string\\")"\n'
        'val raw = """includeGroup("com.github.raw")"""\n'
        'val t = "x \${includeGroup("com.github.template")}"\n'
        'includeGroup("com.github.Blatzar")\n'
        'includeGroupByRegex("com\\\\.github\\\\.evil")\n';
    final filters = jitpackGroupFilters(fixture);
    expect(filters.exact, {"com.github.Blatzar"});
    final regexes = filters.regexes;
    expect(regexes.single.hasMatch("com.github.evil"), isTrue);
    expect(regexes.single.hasMatch("comXgithubYevil"), isFalse);
  });

  test("template bersarang receiver raw named-arg jitpack", () {
    // Jarum review45 residual: (a) template bersarang
    // ber-string "\${f("x")}" mengakhiri skip string di kutip
    // dalam, sisa teks ter-scan sebagai kode = cakupan palsu;
    // (b) receiver foo.includeGroup(...) ikut terhitung;
    // (c) unescape generik \\x->x menyimpang Kotlin (\\n jadi
    // n, bukan newline); (d) raw-string/named-arg/komentar
    // antara nama dan "(" tidak diparse (gagal merah).
    const fixture =
        'val s = "\${f("x")} includeGroup(\\"com.github.nested\\")"\n'
        'val u = "\${f("x")} includeGroup("com.github.textual")"\n'
        'foo.includeGroup("com.github.receiver")\n'
        'includeGroup /* komentar */ (group = "com.github.named")\n'
        'includeGroup("""com.github.rawarg""")\n'
        'includeGroup("com.github.Blatzar")\n'
        'includeGroupByRegex("com\\\\.github\\\\.evil")\n';
    final filters = jitpackGroupFilters(fixture);
    expect(filters.exact, {
      "com.github.named",
      "com.github.rawarg",
      "com.github.Blatzar",
    });
    expect(filters.regexes.single.hasMatch("com.github.evil"), isTrue);
    expect(filters.regexes.single.hasMatch("comXgithubYevil"), isFalse);
    // \\n di string Kotlin adalah newline, bukan huruf n:
    // grup dengan newline tidak sama dengan grup "comngithub".
    const esc = 'includeGroup("com\\ngithub")\n';
    expect(jitpackGroupFilters(esc).exact, {"com\ngithub"});
  });

  test("named-arg salah dan method-reference jitpack ditolak", () {
    // Jarum review46 residual: named-arg diterima nama apa
    // pun (bukan hanya group=) dan receiver method-reference
    // ::includeGroup belum ditolak eksplisit — keduanya
    // cakupan palsu di berkas tak terkompilasi. Template di
    // argumen tetap bukan pin eksak (gagal merah, dipin).
    const fixture =
        'includeGroup(foo = "com.github.wrongnamed")\n'
        'includeGroupByRegex(foo = "com\\\\.github\\\\.wrong")\n'
        'val ref = ::includeGroup\n'
        'val ref2 = obj::includeGroup("com.github.methodref")\n'
        'includeGroup("com.github.\${x}")\n'
        'includeGroup("""com.github.\${y}""")\n'
        'includeGroup(group = "com.github.named")\n'
        'includeGroupByRegex(groupRegex = "com\\\\.github\\\\.ok")\n'
        'includeGroup("com.github.Blatzar")\n';
    final filters = jitpackGroupFilters(fixture);
    expect(filters.exact, {"com.github.named", "com.github.Blatzar"});
    expect(filters.regexes.single.hasMatch("com.github.ok"), isTrue);
  });

  test("channel apple companion identik dart alias swift", () {
    // Review42 jarum: konstanta core/platform hasil pindah
    // siklus42 wajib identik string lama + sisi Swift; satu
    // karakter beda = companion Apple putus diam-diam.
    final channel =
        File("lib/core/platform/apple_companion_channel.dart")
            .readAsStringSync();
    expect(channel,
        contains("MethodChannel('hutatsu/apple_companion')"));
    final companion =
        File("lib/features/companion/apple_companion.dart")
            .readAsStringSync();
    expect(companion,
        contains("static const native = appleCompanionChannel;"));
    final swift =
        File("apple/AppleCompanionServices.swift").readAsStringSync();
    expect(
        swift,
        contains(
            'FlutterMethodChannel(name: "hutatsu/apple_companion"'));
  });

  test("ignored-keys verification metadata tidak bertambah", () {
    // Siklus43 hitung ulang lemon: komponen 2507, ignored-key
    // 41 (kunci tak terunduh, artefak lolos checksum saja),
    // trusted-key 95. Plafon: lubang PGP baru wajib merah,
    // menyusut sesudah retry key server tetap hijau.
    // Rotasi RB6 vc23905: regenerasi bersih + keyserver
    // ubuntu/openpgp, trusted-key 135, ignored-key 3 (38 kunci
    // lama kini trusted, dihapus dari ignored agar tidak
    // bertentangan), komponen 2510 (+guava-parent/groovy checksum).
    final meta =
        File("android/gradle/verification-metadata.xml")
            .readAsStringSync();
    final ignored = "<ignored-key".allMatches(meta).length;
    expect(ignored, lessThanOrEqualTo(41),
        reason: "ignored-keys bertambah: $ignored > 41");
    final trusted = "<trusted-key".allMatches(meta).length;
    expect(trusted, greaterThanOrEqualTo(95),
        reason: "trusted-keys menyusut: $trusted < 95");
  });
}
