// Gate drift dokumentasi publik (P2, audit 20 Des 2026).
//
// README adalah klaim publik: setiap angka dan nama ekosistem di
// sana harus cocok dengan kode pada commit yang sama. Audit P2
// menemukan drift nyata: README menyebut 79 saran satu-ketuk
// padahal kSuggestedRepos berisi 88 (IReader/Shosetsu/Kotatsu/
// Hayase/Echo masuk sesudah angka itu ditulis), dan tabel
// ekosistem belum memuat Kotatsu, Shosetsu, Hayase, Echo.
// Angka lain terverifikasi cocok saat audit: 12 bahasa antarmuka
// (12 berkas ARB), 557 add-on Stremio (557 entri JSON bawaan),
// SDK Dart ^3.11.5 (pubspec), aset brand dan direktori pohon proyek.
//
// Jumlah test README dipin ke hitungan suite penuh nyata terakhir
// (lihat _pinnedTestCount); description pubspec bukan lagi template.
// Klaim gate umur (toggle 18+ penyaring, profil Anak) sudah dicabut
// dari README/PRIVACY mengikuti penghapusan gate umur oleh owner:
// sumber 18+ dilabeli, pilihan tetap di pengguna, tidak ada yang
// dikunci. Gate ini menjaga klaim itu tidak kembali diam-diam.
//
// Aturan: mengubah angka/nama di README tanpa mengubah kode, atau
// sebaliknya, menggagalkan gate ini. Perbarui keduanya dalam
// commit yang sama.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/sources/suggested_repos.dart';
import 'package:hutatsu/core/di/builtin_manga_seed.dart';

String _readme() => File('README.md').readAsStringSync();

/// Potongan dokumen antara dua penanda section. Label wajib harus
/// hidup di section-nya sendiri, bukan sekadar muncul di komentar
/// atau section lain (jarum review40 RB2->RB3 #5).
/// Dokumen sebagaimana terlihat pembaca tanpa interaksi: label wajib
/// tidak boleh bersembunyi di komentar HTML (tertutup maupun tak
/// tertutup — browser menelan sisa dokumen), elemen `hidden`,
/// `<details>` tertutup, atau pagar kode (jarum review41 #1 +
/// review42 #1). `<details open>` terlihat, jadi tidak dibuang.
/// Larangan banned tetap dicek pada teks mentah (lebih ketat).
/// Decode entitas HTML umum: pembaca melihat teksnya, jadi label
/// berentitas terhitung terlihat dan banned berentitas terdeteksi
/// (jarum review43 #1/#4).
String _decodeEntities(String s) {
  // &amp; di-decode TERAKHIR: double-encoded '&amp;#32;' terlihat
  // literal oleh pembaca, bukan spasi (jarum review44 #1).
  var out = s
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&Tab;', '\t')
      .replaceAll('&NewLine;', '\n')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'");
  out = out.replaceAllMapped(RegExp(r'&#(\d+);'), (m) {
    final code = int.tryParse(m.group(1)!);
    return code == null ? m.group(0)! : String.fromCharCode(code);
  });
  out = out.replaceAllMapped(RegExp(r'&#[xX]([0-9a-fA-F]+);'), (m) {
    final code = int.tryParse(m.group(1)!, radix: 16);
    return code == null ? m.group(0)! : String.fromCharCode(code);
  });
  return out.replaceAll('&amp;', '&');
}


/// Evaluasi aritmetika `calc()` sederhana (jarum review51
/// #1): angka berunit (%/px/em/rem/pt), + - * /, kurung.
/// Null bila tak terparse/unit campur/bagi nol — pemanggil
/// fail-closed untuk properti sembunyi langsung.
String? _evalCalc(String expr) {
  try {
    final parser = _CalcParser(expr);
    final (value, unit) = parser.parseExpr();
    parser.skipWs();
    if (parser.pos != expr.length || !value.isFinite) return null;
    if (value == 0) return '0$unit';
    if (value == value.roundToDouble() && value.abs() < 1e15) {
      return '${value.toInt()}$unit';
    }
    return '$value$unit';
  } catch (_) {
    return null;
  }
}

class _CalcParser {
  _CalcParser(this.expr);

  final String expr;
  int pos = 0;

  void skipWs() {
    while (pos < expr.length && ' \t\n\r'.contains(expr[pos])) {
      pos++;
    }
  }

  (double, String) parseExpr() {
    var (value, unit) = parseTerm();
    while (true) {
      skipWs();
      if (pos >= expr.length || (expr[pos] != '+' && expr[pos] != '-')) {
        return (value, unit);
      }
      final op = expr[pos++];
      final (rhs, rhsUnit) = parseTerm();
      if (unit.isNotEmpty && rhsUnit.isNotEmpty && unit != rhsUnit) {
        throw const FormatException('unit campur');
      }
      value = op == '+' ? value + rhs : value - rhs;
      if (unit.isEmpty) unit = rhsUnit;
    }
  }

  (double, String) parseTerm() {
    var (value, unit) = parseFactor();
    while (true) {
      skipWs();
      if (pos >= expr.length || (expr[pos] != '*' && expr[pos] != '/')) {
        return (value, unit);
      }
      final op = expr[pos++];
      final (rhs, rhsUnit) = parseFactor();
      if (op == '*') {
        if (unit.isNotEmpty && rhsUnit.isNotEmpty) {
          throw const FormatException('unit kali unit');
        }
        value *= rhs;
        if (unit.isEmpty) unit = rhsUnit;
      } else {
        if (rhs == 0) throw const FormatException('bagi nol');
        if (rhsUnit.isNotEmpty) {
          if (rhsUnit != unit) {
            throw const FormatException('unit bagi beda');
          }
          unit = '';
        }
        value /= rhs;
      }
    }
  }

  (double, String) parseFactor() {
    skipWs();
    if (pos < expr.length && (expr[pos] == '+' || expr[pos] == '-')) {
      final sign = expr[pos++] == '-' ? -1.0 : 1.0;
      final (value, unit) = parseFactor();
      return (sign * value, unit);
    }
    if (pos < expr.length && expr[pos] == '(') {
      pos++;
      final inner = parseExpr();
      skipWs();
      if (pos >= expr.length || expr[pos] != ')') {
        throw const FormatException('kurung');
      }
      pos++;
      return inner;
    }
    final match = RegExp(r'(\d+(?:\.\d*)?|\.\d+)(deg|grad|rad|turn|vmin|vmax|svh|dvh|lvh|%|px|em|rem|pt|vh|vw|ch|ex|cm|mm|in|pc|q)?')
        .matchAsPrefix(expr, pos);
    if (match == null) throw const FormatException('angka');
    pos = match.end;
    return (double.parse(match.group(1)!), match.group(2) ?? '');
  }
}

/// Resolusi indireksi dalam satu nilai style (jarum
/// review51 #1): custom property yang didefinisikan di
/// style yang sama disubstitusi ke `var()` (fallback bila
/// tak terdefinisi), `calc()` sederhana dievaluasi.
/// `var()`/`calc()` tak teresolusi di properti
/// sembunyi/geometri ditulis ulang jadi display:none
/// — fail-closed (jarum review52 #1: calc unit-campur
/// di geometri ikut, bukan hanya properti langsung),
/// karena definisi/stylesheet di luar atribut tidak
/// terlihat gate. Duplikat custom property bernilai beda
/// juga tak teresolusi (bukan last-wins diam-diam).
/// Warna alpha-nol eksplisit (jarum review54 #1): fungsi
/// rgba/hsla koma-0, slash-0 keluarga modern, hex 4/8
/// ber-alpha 0, kata transparent/currentColor (currentColor
/// mewarisi color:transparent pada rescue bayangan).
List<String> _splitTopLevel(String v) {
  final parts = <String>[];
  var depth = 0;
  var start = 0;
  for (var i = 0; i < v.length; i++) {
    if (v[i] == '(') depth++;
    if (v[i] == ')') depth--;
    if (v[i] == ',' && depth == 0) {
      parts.add(v.substring(start, i).trim());
      start = i + 1;
    }
  }
  parts.add(v.substring(start).trim());
  return parts;
}

/// Pisah deklarasi style pada ';' tingkat-atas saja
/// (siklus69): ';' di dalam string terkutip atau kurung
/// fungsi (content:';', font-family:'a;b', url data:)
/// bukan pemisah deklarasi browser.
List<String> _splitDecls(String v) {
  final parts = <String>[];
  var depth = 0;
  String? quote;
  var start = 0;
  for (var i = 0; i < v.length; i++) {
    final c = v[i];
    if (quote != null) {
      if (c == r'\' && i + 1 < v.length) i++;
      if (c == quote) quote = null;
      continue;
    }
    if (c == "'" || c == '"') {
      quote = c;
    } else if (c == '(') {
      depth++;
    } else if (c == ')') {
      if (depth > 0) depth--;
    } else if (c == ';' && depth == 0) {
      parts.add(v.substring(start, i));
      start = i + 1;
    }
  }
  parts.add(v.substring(start));
  return parts;
}

/// Evaluasi min/max/clamp (siklus69) + round/mod/rem/sign
/// (siklus70 jarum70) + abs/hypot/sqrt/pow/log/exp
/// (siklus71 jarum71) sederhana: argumen angka berunit sama
/// persis dievaluasi seperti calc; unit campur (termasuk
/// tanpa-unit vs berunit, invalid di browser) / tak
/// terparse / bagi-nol = null, pemanggil fail-closed untuk
/// properti penurun (dinyatakan, bukan semantik cascade).
/// round: strategi nearest (default, seri ke +tak-hingga)/
/// up/down/to-zero, interval argumen kedua. mod: tanda
/// pembagi; rem: tanda yang dibagi. sign: -1/0/1 tanpa unit.
/// abs/hypot mempertahankan unit (hypot akar jumlah kuadrat);
/// sqrt/pow/log/exp hanya angka tanpa unit, domain invalid
/// (sqrt negatif, log x<=0/basis<=0/basis 1, pow NaN) = null
/// fail-closed dinyatakan. round interval negatif = null
/// fail-closed dinyatakan, strategi tak dikenal tak terparse.
/// sin/cos/tan (siklus72 jarum72): argumen sudut
/// deg/rad/grad/turn (tanpa unit hanya nol sah), hasil
/// angka tanpa unit; asin/acos/atan/atan2 hasil deg,
/// domain asin/acos di luar [-1,1], atan2(0,0), tan
/// kutub 90deg+k*180deg, unit bukan sudut = null
/// fail-closed dinyatakan. Hasil nyaris nol/bulat
/// di-snap (cos90deg/sin180deg/tan45deg/asin1 persis).
String? _evalMathFn(String name, String args) {
  final rawArgs = _splitTopLevel(args);
  var strategy = 'nearest';
  if (name == 'round' &&
      rawArgs.isNotEmpty &&
      const {'nearest', 'up', 'down', 'to-zero'}
          .contains(rawArgs.first.trim().toLowerCase())) {
    strategy = rawArgs.removeAt(0).trim().toLowerCase();
  }
  final values = <double>[];
  String? unit;
  for (final arg in rawArgs) {
    final evaluated = _evalCalc(arg.trim());
    if (evaluated == null) return null;
    final m = RegExp(r'^([+-]?(?:\d+(?:\.\d*)?|\.\d+)'
            r'(?:e[+-]?\d+)?)([a-z%]*)$')
        .firstMatch(evaluated);
    if (m == null) return null;
    final argUnit = m.group(2)!;
    if (unit != null && unit != argUnit) return null;
    unit = argUnit;
    values.add(double.parse(m.group(1)!));
  }
  if (values.isEmpty) return null;
  unit ??= '';
  double result;
  if (name == 'min') {
    result = values.reduce((a, b) => a < b ? a : b);
  } else if (name == 'max') {
    result = values.reduce((a, b) => a > b ? a : b);
  } else if (name == 'clamp') {
    if (values.length != 3) return null;
    result = values[1].clamp(values[0], values[2]).toDouble();
  } else if (name == 'sign') {
    if (values.length != 1) return null;
    result = values.single.sign;
    unit = '';
  } else if (name == 'abs') {
    if (values.length != 1) return null;
    result = values.single.abs();
  } else if (name == 'hypot') {
    var sum = 0.0;
    for (final v in values) {
      sum += v * v;
    }
    result = math.sqrt(sum);
  } else if (name == 'sqrt') {
    if (values.length != 1 || unit != '' || values.single < 0) {
      return null;
    }
    result = math.sqrt(values.single);
  } else if (name == 'pow') {
    if (values.length != 2 || unit != '') return null;
    result = math.pow(values[0], values[1]).toDouble();
  } else if (name == 'log') {
    if (values.length > 2 || unit != '' || values[0] <= 0) {
      return null;
    }
    if (values.length == 2 && (values[1] <= 0 || values[1] == 1)) {
      return null;
    }
    result = values.length == 2
        ? math.log(values[0]) / math.log(values[1])
        : math.log(values[0]);
  } else if (name == 'exp') {
    if (values.length != 1 || unit != '') return null;
    result = math.exp(values.single);
  } else if (name == 'sin' || name == 'cos' || name == 'tan') {
    if (values.length != 1) return null;
    final factor = switch (unit) {
      'deg' => math.pi / 180,
      'rad' => 1.0,
      'grad' => math.pi / 200,
      'turn' => 2 * math.pi,
      '' => values.single == 0 ? 1.0 : null,
      _ => null,
    };
    if (factor == null) return null;
    final rad = values.single * factor;
    if (name == 'tan' &&
        (rad / math.pi - 0.5).abs() % 1 < 1e-12) {
      return null;
    }
    result = switch (name) {
      'sin' => math.sin(rad),
      'cos' => math.cos(rad),
      _ => math.tan(rad),
    };
    unit = '';
  } else if (name == 'asin' || name == 'acos' || name == 'atan') {
    if (values.length != 1 || unit != '') return null;
    if (name != 'atan' && values.single.abs() > 1) return null;
    result = switch (name) {
      'asin' => math.asin(values.single),
      'acos' => math.acos(values.single),
      _ => math.atan(values.single),
    } *
        180 /
        math.pi;
    unit = 'deg';
  } else if (name == 'atan2') {
    if (values.length != 2 ||
        (values[0] == 0 && values[1] == 0)) {
      return null;
    }
    result = math.atan2(values[0], values[1]) * 180 / math.pi;
    unit = 'deg';
  } else if (name == 'round') {
    if (values.length != 2 || values[1] <= 0) return null;
    final q = values[0] / values[1];
    final steps = switch (strategy) {
      'up' => q.ceilToDouble(),
      'down' => q.floorToDouble(),
      'to-zero' => q.truncateToDouble(),
      _ => (q + 0.5).floorToDouble(),
    };
    result = steps * values[1];
  } else {
    // mod / rem
    if (values.length != 2 || values[1] == 0) return null;
    result = name == 'mod'
        ? values[0] - values[1] * (values[0] / values[1]).floorToDouble()
        : values[0].remainder(values[1]);
  }
  if (!result.isFinite) return null;
  if (result.abs() < 1e-12) result = 0;
  if ((result - result.roundToDouble()).abs() < 1e-9) {
    result = result.roundToDouble();
  }
  if (result == 0) return '0$unit';
  if (result == result.roundToDouble() && result.abs() < 1e15) {
    return '${result.toInt()}$unit';
  }
  return '$result$unit';
}

/// Warna alpha-nol sebagai NILAI UTUH (jarum review58 #1):
/// color-mix/light-dark bersarang dinilai rekursif struktural
/// — regex `[^)]*` lama lolos pada
/// `color-mix(in srgb,rgb(0 0 0/0) 100%,red 0%)` dan
/// `light-dark(rgb(0 0 0/0),hsl(0 0% 0%/0))`. color-mix
/// alpha-nol bila tiap komponen warna alpha-nol atau
/// berbobot 0%; light-dark bila kedua sisi alpha-nol.
bool _isAlphaZeroColorValue(String raw) {
  final v = raw.trim();
  if (v == 'transparent') return true;
  final fn = RegExp(r'^([a-z-]+)\((.*)\)$', dotAll: true).firstMatch(v);
  if (fn == null) return false;
  final name = fn.group(1)!;
  final args = fn.group(2)!;
  // Kurung harus seimbang sampai akhir nilai utuh.
  var depth = 0;
  var seenOpen = false;
  for (var i = 0; i < v.length; i++) {
    if (v[i] == '(') {
      depth++;
      seenOpen = true;
    }
    if (v[i] == ')') depth--;
    if (seenOpen && depth == 0 && i < v.length - 1) return false;
    if (depth < 0) return false;
  }
  if (depth != 0) return false;
  if (name == 'light-dark') {
    final parts = _splitTopLevel(args);
    return parts.length == 2 &&
        parts.every(_isAlphaZeroColorValue);
  }
  if (name == 'color-mix') {
    final parts = _splitTopLevel(args);
    // color-mix sah tepat dua komponen warna; lebih/kurang
    // invalid di browser (deklarasi dibuang, terlihat).
    if (parts.length != 3) return false;
    // parts[0] = prelude ruang warna (in srgb/oklch/...).
    // Jarum review59 #1: bobot implisit — sisi tanpa % =
    // 100 - sisi lain (keduanya tanpa % = 50/50), jadi opak
    // implisit di samping transparent 100% berbobot 0 dan
    // alpha-nol; implisit di samping 90% berbobot 10 tetap
    // terlihat. Bobot negatif hasil implisit (sisi lain
    // >100%) invalid, bukan nol.
    final parsed = <(String, double?)>[];
    for (final part in parts.skip(1)) {
      final pct = RegExp(
              r'\s+([+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)'
              r'(?:e[+-]?\d+)?)%\s*$')
          .firstMatch(part);
      if (pct == null) {
        parsed.add((part, null));
      } else {
        parsed.add((
          part.substring(0, pct.start).trim(),
          double.parse(pct.group(1)!),
        ));
      }
    }
    final weights = <double>[
      parsed[0].$2 ?? (parsed[1].$2 == null ? 50 : 100 - parsed[1].$2!),
      parsed[1].$2 ?? (parsed[0].$2 == null ? 50 : 100 - parsed[0].$2!),
    ];
    for (var i = 0; i < 2; i++) {
      if (weights[i] != 0 &&
          !_isAlphaZeroColorValue(parsed[i].$1)) {
        return false;
      }
    }
    return true;
  }
  // Jarum review59 #1: sintaks warna relatif ber-origin
  // bersarang — alpha slash tingkat-atas nol menyembunyikan
  // apa pun origin-nya (rgb(from color-mix(...) r g b/0),
  // hsl(from light-dark(red,blue) h s l/0%)); regex [^)]*
  // lama berhenti di kurung tutup origin.
  const slashAlphaFns = {
    'rgb', 'rgba', 'hsl', 'hsla', 'hwb', 'lab', 'lch',
    'oklch', 'oklab', 'color',
  };
  if (slashAlphaFns.contains(name)) {
    var slashDepth = 0;
    var slash = -1;
    for (var i = 0; i < args.length; i++) {
      if (args[i] == '(') slashDepth++;
      if (args[i] == ')') slashDepth--;
      if (args[i] == '/' && slashDepth == 0) slash = i;
    }
    if (slash >= 0 &&
        RegExp(r'^[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?%?$')
            .hasMatch(args.substring(slash + 1).trim())) {
      return true;
    }
  }
  return _alphaZeroColorBasic(v);
}

bool _alphaZeroColor(String v) {
  final trimmed = v.trim();
  if (trimmed.startsWith('color-mix(') ||
      trimmed.startsWith('light-dark(') ||
      RegExp(r'^(?:rgb|rgba|hsl|hsla|hwb|lab|lch|oklch|oklab|color)'
              r'\(\s*from\b')
          .hasMatch(trimmed)) {
    return _isAlphaZeroColorValue(trimmed);
  }
  return _alphaZeroColorBasic(v);
}

bool _alphaZeroColorBasic(String v) {
  return RegExp(r'\btransparent\b|\bcurrentcolor\b').hasMatch(v) ||
      RegExp(r'(?:rgba|hsla)\([^)]*,\s*[+-]?(?:0+(?:\.0*)?|\.0+)'
              r'(?:e[+-]?\d+)?\s*%?\)')
          .hasMatch(v) ||
      RegExp(r'(?:rgb|hsl|hwb|lab|lch|oklch|color)\([^)]*/\s*'
              r'[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*%?\)')
          .hasMatch(v) ||
      RegExp(r'#[0-9a-f]{3}0\b|#[0-9a-f]{6}00\b').hasMatch(v) ||
      RegExp(r'color-mix\([^)]*transparent\s+100%\s*,'
              r'[^)]*?(?<![0-9.])0+(?:\.0*)?%\s*\)')
          .hasMatch(v) ||
      RegExp(r'color-mix\([^)]*?(?<![0-9.])0+(?:\.0*)?%\s*,'
              r'\s*transparent\s+100%\s*\)')
          .hasMatch(v) ||
      RegExp(r'light-dark\(\s*transparent\s*,\s*transparent\s*\)')
          .hasMatch(v);
}

/// Buang rentang fungsi warna alpha-nol berkurung seimbang
/// (jarum review57 #1a): nama warna di dalam fungsi
/// alpha-nol (`rgb(from red .../0)`, color-mix 0%,
/// light-dark transparan) bukan warna opak penyelamat.
String _stripAlphaZeroFunctions(String v) {
  const names = [
    'color-mix', 'light-dark', 'rgba', 'hsla', 'rgb', 'hsl',
    'hwb', 'lab', 'lch', 'oklch', 'oklab', 'color',
  ];
  var out = v;
  for (final name in names) {
    var from = 0;
    while (true) {
      final i = out.indexOf('$name(', from);
      if (i < 0) break;
      var depth = 0;
      var end = -1;
      for (var j = i + name.length; j < out.length; j++) {
        if (out[j] == '(') depth++;
        if (out[j] == ')') {
          depth--;
          if (depth == 0) {
            end = j;
            break;
          }
        }
      }
      if (end < 0) break;
      final span = out.substring(i, end + 1);
      if (_alphaZeroColor(span)) {
        out = out.replaceRange(i, end + 1, ' ');
        from = i;
      } else {
        from = end + 1;
      }
    }
  }
  return out;
}


/// Klasifikasi satu nilai warna untuk latar efektif
/// (jarum review60 #1): 'alphaZero', 'dark' (semua kanal
/// gelap / lightness <=15%), 'gray' (abu 50% persis),
/// 'var' (tak teresolusi), 'other' (opak bukan gelap/abu).
String _colorValueClass(String raw) {
  final v = raw
      .trim()
      .replaceAll(
          RegExp(r'!(?:\s|/\*.*?\*/)*important'
              r'(?:\s|/\*.*?\*/)*$',
              caseSensitive: false),
          '')
      .trim();
  if (v.isEmpty) return 'alphaZero';
  if (v.contains('var(')) return 'var';
  if (_isAlphaZeroColorValue(v)) return 'alphaZero';
  if (v == 'transparent') return 'alphaZero';
  const darkNames = {'black', 'navy', 'maroon'};
  const grayNames = {'gray', 'grey'};
  if (RegExp(r'^[a-z-]+$').hasMatch(v)) {
    if (darkNames.contains(v)) return 'dark';
    if (grayNames.contains(v)) return 'gray';
    return 'other';
  }
  final hex = RegExp(r'^#([0-9a-f]+)$').firstMatch(v)?.group(1);
  if (hex != null) {
    if (hex == '808080') return 'gray';
    final channels = switch (hex.length) {
      3 || 4 => [for (var i = 0; i < 3; i++) int.parse(hex[i] * 2, radix: 16)],
      6 || 8 => [
          for (var i = 0; i < 6; i += 2)
            int.parse(hex.substring(i, i + 2), radix: 16)
        ],
      _ => const <int>[],
    };
    if (channels.isNotEmpty && channels.every((c) => c < 96)) {
      return 'dark';
    }
    return 'other';
  }
  final fn = RegExp(r'^([a-z-]+)\((.*)\)$', dotAll: true).firstMatch(v);
  if (fn == null) return 'other';
  final name = fn.group(1)!;
  final args = fn.group(2)!;
  if (name == 'color-mix' || name == 'light-dark') {
    final parts = _splitTopLevel(args);
    final components = name == 'light-dark'
        ? parts
        : parts.skip(1).map((part) {
            final pct = RegExp(
                    r'\s+[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)%\s*$')
                .firstMatch(part);
            return pct == null
                ? part
                : part.substring(0, pct.start).trim();
          }).toList();
    // Bobot 0% komponen color-mix tidak menentukan kelas.
    final weighted = <String>[];
    if (name == 'color-mix') {
      for (final part in parts.skip(1)) {
        final pct = RegExp(
                r'\s+([+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+))%\s*$')
            .firstMatch(part);
        if (pct != null && double.parse(pct.group(1)!) == 0) {
          continue;
        }
        weighted.add(pct == null
            ? part
            : part.substring(0, pct.start).trim());
      }
    } else {
      weighted.addAll(components);
    }
    if (weighted.isEmpty) return 'alphaZero';
    final classes = weighted.map(_colorValueClass).toList();
    if (classes.contains('var')) return 'var';
    if (classes.every((c) => c == 'dark')) return 'dark';
    if (classes.every((c) => c == 'gray')) return 'gray';
    if (classes.every((c) => c == 'alphaZero')) {
      return 'alphaZero';
    }
    return 'other';
  }
  // Warna relatif: kelas origin menentukan (alpha slash
  // nol sudah alphaZero di atas).
  final from = RegExp(r'^from\s+').firstMatch(args.trim());
  if (from != null) {
    final rest = args.trim().substring(from.end).trim();
    final origin = rest.startsWith(RegExp(r'[a-z-]+\('))
        ? _balancedSpan(rest)
        : rest.split(RegExp(r'\s+')).first;
    return _colorValueClass(origin);
  }
  final rgb = RegExp(r'^(\d+)[\s,]+(\d+)[\s,]+(\d+)')
      .firstMatch(args.trim());
  if ((name == 'rgb' || name == 'rgba') && rgb != null) {
    final channels = [
      for (var i = 1; i <= 3; i++) int.parse(rgb.group(i)!)
    ];
    if (channels.every((c) => c == 128)) return 'gray';
    if (channels.every((c) => c < 96)) return 'dark';
    return 'other';
  }
  if (name == 'hsl' || name == 'hsla') {
    final hsl = RegExp(r'([0-9]+(?:\.[0-9]*)?)%\s*(?:/[^)]*)?$')
        .firstMatch(args.trim());
    final sat = RegExp(r'^\S+\s+([0-9]+(?:\.[0-9]*)?)%')
        .firstMatch(args.trim());
    if (hsl != null) {
      final lightness = double.parse(hsl.group(1)!);
      if (lightness <= 15) return 'dark';
      if (lightness == 50 &&
          sat != null &&
          double.parse(sat.group(1)!) == 0) {
        return 'gray';
      }
    }
    return 'other';
  }
  if (name == 'oklch' || name == 'oklab') {
    final m = RegExp(r'^([0-9]+(?:\.[0-9]*)?)(%?)')
        .firstMatch(args.trim());
    if (m != null) {
      final lightness = double.parse(m.group(1)!);
      if (m.group(2) == '%' ? lightness <= 15 : lightness <= 0.15) {
        return 'dark';
      }
    }
    return 'other';
  }
  return 'other';
}

/// Rentang fungsi berkurung seimbang di awal [v].
String _balancedSpan(String v) {
  var depth = 0;
  for (var i = 0; i < v.length; i++) {
    if (v[i] == '(') depth++;
    if (v[i] == ')') {
      depth--;
      if (depth == 0) return v.substring(0, i + 1);
    }
  }
  return v;
}

/// Warna pada shorthand background sesudah membuang
/// rentang gradien/url (layer terakhir boleh ber-warna).
String _shorthandBackgroundColor(String val) {
  var rest = val;
  while (true) {
    final m = RegExp(r'(?:[a-z-]*gradient|url)\(').firstMatch(rest);
    if (m == null) break;
    final span = _balancedSpan(rest.substring(m.start));
    rest = rest.replaceRange(m.start, m.start + span.length, ' ');
  }
  // Siklus69: warna fungsi ber-spasi (hsl(0 0% 0%),
  // rgb(from red ...)) adalah satu token utuh berkurung
  // seimbang — token pertama saja (hsl(0) membuat
  // deklarasi sintetis tak seimbang dan menelan
  // background-size/clip sesudahnya saat split sadar kurung.
  final fn = RegExp(r'[a-z-]+\(').firstMatch(rest);
  if (fn != null) {
    return _balancedSpan(rest.substring(fn.start)).trim();
  }
  for (final token in rest.split(RegExp(r'[\s/]+'))) {
    final t = token.trim();
    if (t.isEmpty) continue;
    if (t.startsWith('#') ||
        t.contains('(') ||
        _colorValueClass(t) != 'other' ||
        RegExp(r'^[a-z-]+$').hasMatch(t) &&
            !{
              'repeat', 'no-repeat', 'repeat-x', 'repeat-y',
              'center', 'top', 'bottom', 'left', 'right',
              'cover', 'contain', 'auto', 'fixed', 'scroll',
              'local', 'border-box', 'padding-box',
              'content-box', 'text', 'none',
            }.contains(t)) {
      return t;
    }
  }
  return 'transparent';
}

/// Size nol (jarum review63 #1): satu dimensi nol per
/// layer = layer image tidak mengecat; semua layer nol
/// baru size menentukan. Warna background tidak terpengaruh
/// size (tetap mengecat, ter-clip text pun terlihat).
bool _sizeZero(String val) {
  final layers = _splitTopLevel(val);
  if (layers.isEmpty) return false;
  return layers.every((layer) => layer
      .trim()
      .split(RegExp(r'\s+'))
      .any((t) => RegExp(
              r'^[+-]?(?:0+(?:\.0*)?|\.0+)'
              r'(?:px|em|rem|%|vw|vh|vmin|vmax|svw|svh|dvw|dvh|'
              r'lvw|lvh|ch|ex|cm|mm|in|pt|pc|q)?$')
          .hasMatch(t)));
}

/// Nilai deklarasi terakhir [prop] di [lowerAll] ternormalisasi
/// (pemenang cascade saja yang tersisa), atau null.
String? _lastDeclValue(String lowerAll, String prop) {
  String? found;
  for (final decl in _splitDecls(lowerAll)) {
    final colon = decl.indexOf(':');
    if (colon <= 0) continue;
    if (decl.substring(0, colon).trim() == prop) {
      found = decl.substring(colon + 1).trim();
    }
  }
  return found;
}

/// Layer background warna murni (tanpa fungsi image):
/// itu komponen background-color shorthand, bukan layer
/// image — warna pemenang cascade yang menentukan.
bool _isPureColorLayer(String layer) =>
    !layer.contains('(') && layer.trim() != 'none';

/// Latar efektif (jarum review60 #1): layer teratas yang
/// opak menentukan gelap/abu — layer terang opak di atas
/// gradien gelap terlihat, shorthand background sesudah
/// background-image mereset image, background-color di
/// bawah image opak tidak menentukan. Layer transparan
/// tembus ke bawahnya; url/var teratas fail-closed gelap
/// (target tak terlihat gate, sama var latar lama).
({bool dark, bool gray}) _effectiveBackground(String lowerAll) {
  var layers = const <String>[];
  String? bgColor;
  for (final decl in _splitDecls(lowerAll)) {
    final colon = decl.indexOf(':');
    if (colon <= 0) continue;
    final prop = decl.substring(0, colon).trim();
    final val = decl.substring(colon + 1).trim();
    if (prop == 'background') {
      layers = _splitTopLevel(val);
    } else if (prop == 'background-image') {
      layers = _splitTopLevel(val);
    } else if (prop == 'background-color') {
      // Jarum review63 #1: hanya pemenang cascade warna
      // yang tersisa sesudah normalisasi (sintetis dari
      // shorthand seposisi+sepenting) — shorthand tidak
      // menimpa background-color !important.
      bgColor = val;
    }
  }
  // Jarum review63 #1: size nol = layer image tidak
  // mengecat, tembus ke warna pemenang di bawahnya.
  final bgSize = _lastDeclValue(lowerAll, 'background-size');
  if (bgSize != null && _sizeZero(bgSize)) {
    layers = const <String>[];
  }
  for (final layer in layers) {
    final l = layer.trim();
    if (l.isEmpty || l == 'none') continue;
    // Warna murni = komponen background-color, dinilai
    // sebagai bgColor pemenang di bawah, bukan layer.
    if (_isPureColorLayer(l)) continue;
    // Jarum review61 #1: var di dalam gradien dinilai
    // per-stop di bawah (stop opak terang menang);
    // var/url sebagai layer utuh tetap fail-closed gelap.
    if (l.contains('url(') ||
        (l.contains('var(') && !l.contains('gradient('))) {
      return (dark: true, gray: false);
    }
    if (l.contains('gradient(')) {
      final open = l.indexOf('(', l.indexOf('gradient('));
      final args = l.substring(open + 1, l.lastIndexOf(')'));
      final segments = _splitTopLevel(args);
      final classes = <String>[];
      for (var i = 0; i < segments.length; i++) {
        final segment = segments[i].trim();
        if (segment.isEmpty) continue;
        // Prelude hint / hint posisi bukan stop warna.
        if (RegExp(r'^[+-]?[0-9.]+(?:%|px|em|rem)?$')
            .hasMatch(segment)) {
          continue;
        }
        if (i == 0 &&
            RegExp(r'\b(?:in|to|circle|ellipse|from|at|'
                    r'closest|farthest)\b|\d+(?:deg|grad|rad|turn)\b')
                .hasMatch(segment) &&
            !RegExp(r'#|\(|\btransparent\b|\bcurrentcolor\b|'
                    r'\b(?:red|blue|green|black|white|yellow|'
                    r'orange|purple|pink|brown|gray|grey|cyan|'
                    r'magenta|lime|navy|teal|olive|maroon|'
                    r'silver|gold)\b')
                .hasMatch(segment)) {
          continue;
        }
        final stop = segment.startsWith(RegExp(r'[a-z-]+\('))
            ? _balancedSpan(segment)
            : segment.split(RegExp(r'\s+')).first;
        classes.add(_colorValueClass(stop));
      }
      if (classes.isEmpty ||
          classes.every((c) => c == 'alphaZero')) {
        continue;
      }
      // Jarum review61 #1: alpha var/calc satu stop tidak
      // membuang stop opak terang se-gradien (sebagian
      // latar terbukti terang); var hanya fail-closed
      // gelap bila stop lain gelap/abu/var semua.
      if (classes.contains('other')) {
        return (dark: false, gray: false);
      }
      if (classes.contains('var')) {
        return (dark: true, gray: false);
      }
      return (
        dark: classes.every((c) => c == 'dark'),
        gray: classes.every((c) => c == 'gray'),
      );
    }
    final cls = _colorValueClass(
        l.startsWith(RegExp(r'[a-z-]+\('))
            ? _balancedSpan(l)
            : l.split(RegExp(r'\s+')).first);
    if (cls == 'alphaZero') continue;
    if (cls == 'var') return (dark: true, gray: false);
    return (dark: cls == 'dark', gray: cls == 'gray');
  }
  if (bgColor == null) return (dark: false, gray: false);
  final cls = _colorValueClass(bgColor);
  if (cls == 'var') return (dark: true, gray: false);
  return (dark: cls == 'dark', gray: cls == 'gray');
}

/// Mask menyembunyikan hanya bila SEMUA layer
/// menyembunyikan (jarum review57 #1c): layer gradien
/// ber-stop opak / none = terlihat (union layer);
/// url() fail-closed; gradien semua stop alpha-nol
/// menyembunyikan; gradien hitam + mask-mode:luminance
/// menyembunyikan (luminansi nol), mode alpha tidak.
bool _maskHides(String val, String lowerAll) {
  // Jarum review63 #1: mask-size nol = mask tidak
  // mengecat, terlihat apa pun layer-nya.
  final maskSize = _lastDeclValue(lowerAll, 'mask-size') ??
      _lastDeclValue(lowerAll, '-webkit-mask-size');
  if (maskSize != null && _sizeZero(maskSize)) return false;
  // Jarum review58/60/63 #1: mask-composite non-add
  // (subtract/intersect/exclude + padanan -webkit- lama)
  // membatalkan logika union per-layer bila >1 layer
  // (satu layer exclude = layer itu sendiri, terlihat).
  // Composite dinilai dari pemenang cascade saja:
  // normalisasi mengekstrak komponen composite shorthand
  // mask jadi mask-composite sintetis seposisi+sepenting,
  // jadi shorthand biasa kalah longhand !important,
  // shorthand !important mereset longhand biasa, dua
  // !important terakhir menang — tanpa cek urutan manual.
  final composite = _lastDeclValue(lowerAll, 'mask-composite') ??
      _lastDeclValue(lowerAll, '-webkit-mask-composite');
  if (composite != null &&
      // Operator standar butuh >1 layer; operator legacy
      // -webkit- source/destination/xor/clear menyembunyikan
      // walau satu layer (source-out di atas elemen opak).
      (_splitTopLevel(val).length > 1 ||
          RegExp(r'\b(?:destination-out|destination-in|'
                  r'source-in|source-out|xor|clear)\b')
              .hasMatch(composite)) &&
      RegExp(r'\b(?:subtract|intersect|exclude|destination-out|'
              r'destination-in|source-in|source-out|xor|clear)\b')
          .hasMatch(composite) &&
      !RegExp(r'^\s*none\b').hasMatch(val)) {
    return true;
  }
  final luminance =
      RegExp(r'mask-mode\s*:\s*luminance\b').hasMatch(lowerAll);
  final layers = <String>[];
  var depth = 0;
  var start = 0;
  for (var i = 0; i < val.length; i++) {
    if (val[i] == '(') depth++;
    if (val[i] == ')') depth--;
    if (val[i] == ',' && depth == 0) {
      layers.add(val.substring(start, i));
      start = i + 1;
    }
  }
  layers.add(val.substring(start));
  var anyLayer = false;
  for (final layer in layers) {
    final l = layer.trim();
    if (l.isEmpty) continue;
    anyLayer = true;
    if (RegExp(r'^none\b').hasMatch(l)) return false;
    if (l.contains('url(')) continue;
    if (l.contains('gradient(')) {
      if (luminance &&
          RegExp(r'gradient\([^)]*\bblack\b').hasMatch(l) &&
          !_hasOpaqueColor(
              l.replaceAll(RegExp(r'\bblack\b'), 'transparent'))) {
        continue;
      }
      if (!_hasOpaqueColor(l)) continue;
      return false;
    }
    return false;
  }
  return anyLayer;
}

/// Ada warna opak terbukti di nilai (jarum review54 #1):
/// hex alpha bukan nol, fungsi warna tanpa alpha nol, atau
/// kata warna. Jarum review55 #1: nama eksotis di luar
/// daftar lama (chartreuse) adalah warna CSS sah opak —
/// kata alfabet sisa sesudah membuang kata kunci sintaks
/// gradien/posisi/var() dihitung opak, bukan fail-closed
/// over-block. Kata kunci transparan/currentColor/none/
/// inherit dan sintaks gradien tidak pernah opak.
/// Jarum review56 #1a: aturan kata-sisa berisiko lubang
/// rescue bila hint gradien di luar daftar kata kunci
/// (interpolasi `longer hue`, ruang `oklab`/`display-p3`)
/// terhitung opak. Akar: segmen prelude gradien (sebelum
/// koma tingkat-atas pertama, berpenanda hint dan tanpa
/// token warna) dibuang struktural sebelum kata sisa
/// dinilai — hint apa pun tidak pernah menyelamatkan;
/// daftar kata kunci tetap sebagai lapis kedua.
/// Awal nama fungsi gradien yang memuat indeks [g]
/// (mis. `repeating-linear-gradient(`).
int _gradientStart(String v, int g) {
  var start = g;
  while (start > 0 && RegExp(r'[a-z-]').hasMatch(v[start - 1])) {
    start--;
  }
  return start;
}

bool _hasOpaqueColor(String input) {
  // Jarum review60 #1: var() tak teresolusi (definisi di
  // luar atribut / tak terdefinisi) dan alpha calc()
  // tak teresolusi bukan warna opak penyelamat —
  // `rgb(from red r g b/var(--a))` atau color-mix
  // komponen var di background clip:text fail-closed,
  // sama kelasnya dengan text-shadow var/calc yang
  // dilewati _shadowRescues. var/calc yang teresolusi
  // sudah disubstitusi _resolveStyleIndirection.
  // Jarum review61 #1: alpha var/calc satu stop gradien
  // tidak membuang stop opak lain se-gradien (mask/
  // background berlapis sebagian terbukti opak) — nilai
  // per-stop dulu; fungsi warna non-gradien ber-var/
  // calc-alpha tetap bukan rescue (color-mix komponen
  // var di bawah).
  if (input.contains('gradient(')) {
    var search = 0;
    while (true) {
      final g = input.indexOf('gradient(', search);
      if (g < 0) break;
      final span =
          _balancedSpan(input.substring(_gradientStart(input, g)));
      final open = span.indexOf('(');
      final args = span.substring(open + 1, span.length - 1);
      for (final segment in _splitTopLevel(args)) {
        final stop = segment.trim().startsWith(RegExp(r'[a-z-]+\('))
            ? _balancedSpan(segment.trim())
            : segment.trim().split(RegExp(r'\s+')).first;
        if (stop.isNotEmpty && _hasOpaqueColor(stop)) {
          return true;
        }
      }
      search = g + 'gradient('.length;
    }
  }
  if (input.contains('var(') ||
      RegExp(r'/\s*calc\(').hasMatch(input) ||
      RegExp(r'(?:rgba|hsla)\([^)]*,\s*calc\(')
          .hasMatch(input)) {
    return false;
  }
  // Jarum review58 #1: kurung tak seimbang = deklarasi
  // invalid di browser (background dibuang, fill
  // transparan clip:text tak terlihat) — kata warna di
  // dalamnya bukan rescue opak, fail-closed.
  var parenDepth = 0;
  for (var i = 0; i < input.length; i++) {
    if (input[i] == '(') parenDepth++;
    if (input[i] == ')') parenDepth--;
    if (parenDepth < 0) return false;
  }
  if (parenDepth != 0) return false;
  var v = _stripAlphaZeroFunctions(input);
  // Buang prelude hint tiap gradien: segmen pertama yang
  // berpenanda sintaks (in/to/circle/ellipse/from/at/
  // closest/farthest/sudut) dan tanpa token warna
  // (hex/fungsi/transparent/currentColor/var/nama dasar)
  // bukan stop warna.
  const hintMarker = r'\b(?:in|to|circle|ellipse|from|at|'
      r'closest|farthest)\b|\d+(?:deg|grad|rad|turn)\b';
  const colorToken = r'#|\(|\btransparent\b|\bcurrentcolor\b|'
      r'\b(?:red|blue|green|black|white|yellow|orange|'
      r'purple|pink|brown|gray|grey|cyan|magenta|lime|'
      r'navy|teal|olive|maroon|silver|gold)\b';
  var searchFrom = 0;
  while (true) {
    final g = v.indexOf('gradient(', searchFrom);
    if (g < 0) break;
    final open = g + 'gradient('.length;
    var depth = 1;
    var comma = -1;
    for (var i = open; i < v.length; i++) {
      if (v[i] == '(') depth++;
      if (v[i] == ')') depth--;
      if (depth == 1 && v[i] == ',') {
        comma = i;
        break;
      }
      if (depth == 0) break;
    }
    if (comma < 0) break;
    final prelude = v.substring(open, comma);
    if (RegExp(hintMarker).hasMatch(prelude) &&
        !RegExp(colorToken).hasMatch(prelude)) {
      v = v.replaceRange(open, comma + 1, '');
      searchFrom = open;
    } else {
      searchFrom = comma + 1;
    }
  }
  for (final m in RegExp(r'#([0-9a-f]+)\b').allMatches(v)) {
    final hex = m.group(1)!;
    if (hex.length == 3 || hex.length == 6) return true;
    if (hex.length == 4 && !hex.endsWith('0')) return true;
    if (hex.length == 8 && !hex.endsWith('00')) return true;
  }
  for (final m in RegExp(
          r'(?:rgba?|hsla?|hwb|lab|lch|oklch|color)\([^)]*\)')
      .allMatches(v)) {
    if (!_alphaZeroColor(m.group(0)!)) return true;
  }
  const named = {
    'red', 'blue', 'green', 'black', 'white', 'yellow',
    'orange', 'purple', 'pink', 'brown', 'gray', 'grey',
    'cyan', 'magenta', 'lime', 'navy', 'teal', 'olive',
    'maroon', 'silver', 'gold', 'indigo', 'violet', 'coral',
    'salmon', 'khaki', 'beige', 'ivory', 'turquoise',
    'crimson', 'lavender', 'plum', 'orchid', 'tan',
    'skyblue', 'rebeccapurple',
  };
  if (RegExp(r'[a-z]+')
      .allMatches(v)
      .any((m) => named.contains(m.group(0)))) {
    return true;
  }
  const keywords = {
    'transparent', 'currentcolor', 'none', 'initial',
    'inherit', 'unset', 'revert', 'linear', 'radial',
    'conic', 'repeating', 'gradient', 'to', 'right',
    'left', 'top', 'bottom', 'center', 'circle', 'ellipse',
    'at', 'from', 'closest', 'farthest', 'side', 'corner',
    'deg', 'grad', 'rad', 'turn', 'px', 'em', 'rem', 'pt',
    'vh', 'vw', 'url', 'repeat', 'no', 'x', 'y', 'cover',
    'contain', 'auto', 'fixed', 'scroll', 'local',
    'border', 'padding', 'content', 'text', 'clip',
    'origin', 'position', 'size', 'image', 'color', 'mix',
    'in', 'srgb', 'oklch', 'lab', 'lch', 'hwb', 'hsl',
    'rgb', 'rgba', 'hsla', 'var', 'calc', 'inset',
    // Jarum review56 #1a lapis kedua: interpolasi hue +
    // ruang warna gradien bukan warna opak.
    'important',
    'longer', 'shorter', 'increasing', 'decreasing',
    'hue', 'oklab', 'xyz', 'display', 'prophoto',
    'light', 'dark',
  };
  final stripped = v
      .replaceAll(RegExp(r'var\([^)]*\)'), '')
      .replaceAll(RegExp(r'#[0-9a-f]+'), '')
      .replaceAll(
          RegExp(r'(?:rgba?|hsla?|hwb|lab|lch|oklch|color)'
              r'\([^)]*\)'),
          '');
  return RegExp(r'[a-z]{3,}')
      .allMatches(stripped)
      .any((m) => !keywords.contains(m.group(0)));
}

/// Rescue bayangan sah (jarum review54 #1): minimal satu
/// bayangan ber-warna opak dengan offset/blur kecil.
/// Bayangan jauh/blur raksasa/alpha-nol/currentColor tidak
/// menyelamatkan color:transparent; bayangan kedua yang
/// sah tetap menyelamatkan.
bool _shadowRescues(String lowerAll) {
  // Jarum review61 #1: cascade — text-shadow terakhir
  // menang; bayangan rescue yang ditimpa `none`
  // berikutnya bukan rescue.
  final shadowDecls =
      RegExp(r'text-shadow\s*:\s*([^;]+)').allMatches(lowerAll).toList();
  for (final decl in shadowDecls.isEmpty
      ? const <RegExpMatch>[]
      : [shadowDecls.last]) {
    final value = decl.group(1)!;
    if (value.contains('var(') || value.contains('calc(')) continue;
    // Pisah daftar bayangan di koma tingkat atas.
    final shadows = <String>[];
    var depth = 0;
    var start = 0;
    for (var i = 0; i < value.length; i++) {
      if (value[i] == '(') depth++;
      if (value[i] == ')') depth--;
      if (value[i] == ',' && depth == 0) {
        shadows.add(value.substring(start, i));
        start = i + 1;
      }
    }
    shadows.add(value.substring(start));
    // Jarum review62 #1: `none` tidak bisa digabung daftar
    // bayangan — deklarasi multi ber-none invalid dibuang
    // browser, bayangan rescue di dalamnya bukan rescue.
    if (shadows.length > 1 &&
        shadows.any((shadow) => shadow.trim().startsWith('none'))) {
      continue;
    }
    for (final shadow in shadows) {
      if (shadow.contains('none') || _alphaZeroColor(shadow)) {
        continue;
      }
      if (!_hasOpaqueColor(shadow)) continue;
      var small = true;
      // Angka di dalam warna hex/fungsi bukan panjang.
      final lengthsOnly = shadow
          .replaceAll(RegExp(r'#[0-9a-f]+'), '')
          .replaceAll(
              RegExp(r'(?:rgba?|hsla?|hwb|lab|lch|oklch|color)'
                  r'\([^)]*\)'),
              '');
      for (final m in RegExp(
              r'([+-]?(?:\d+(?:\.\d*)?|\.\d+))(px|em|rem|pt|%|vh|vw)?\b')
          .allMatches(lengthsOnly)) {
        final n = double.parse(m.group(1)!).abs();
        final unit = m.group(2) ?? '';
        final limit = (unit == 'em' || unit == 'rem') ? 10 : 100;
        if (n > limit) small = false;
      }
      if (small) return true;
    }
  }
  return false;
}

String _resolveStyleIndirection(String value) {
  const direct = {
    'display',
    'visibility',
    'content-visibility',
    'opacity',
    'font-size',
    'color',
    '-webkit-text-fill-color',
    'clip',
    'clip-path',
    'transform',
    '-webkit-transform',
    'filter',
    '-webkit-filter',
    'mask',
    'mask-image',
    '-webkit-mask-image',
    '-webkit-mask',
    // Siklus68: properti individual/shorthand penurun
    // siklus66-67 ikut fail-closed var/calc tak teresolusi.
    'scale',
    'rotate',
    'translate',
    'zoom',
    'font',
    'background-clip',
    '-webkit-background-clip',
    'background-size',
    'mask-composite',
    '-webkit-mask-composite',
    'mask-size',
    '-webkit-mask-size',
    'text-shadow',
  };
  const geometry = {
    'position',
    'left',
    'top',
    'right',
    'bottom',
    'width',
    'height',
    'max-width',
    'max-height',
    'text-indent',
    'margin',
    'margin-left',
    'margin-top',
    'overflow',
    'overflow-x',
    'overflow-y',
    'inset',
    'inset-inline-start',
    'inset-block-start',
    'margin-inline-start',
    'margin-block-start',
    'max-block-size',
    'max-inline-size',
  };
  final props = <String, String>{};
  for (final m
      in RegExp(r'(--[\w-]+)\s*:\s*([^;]+)').allMatches(value)) {
    final name = m.group(1)!.toLowerCase();
    final defined = m.group(2)!.trim();
    final existing = props[name];
    props[name] =
        (existing != null && existing != defined) ? '\u0001' : defined;
  }
  var out = value;
  for (var i = 0; i < 8; i++) {
    var changed = false;
    out = out.replaceAllMapped(
      RegExp(r'var\(\s*(--[\w-]+)\s*(?:,([^()]*))?\)',
          caseSensitive: false),
      (m) {
        final defined = props[m.group(1)!.toLowerCase()];
        if (defined != null && defined != '\u0001') {
          changed = true;
          return defined;
        }
        final fallback = m.group(2);
        if (defined == null && fallback != null) {
          changed = true;
          return fallback.trim();
        }
        return m.group(0)!;
      },
    );
    out = out.replaceAllMapped(
      RegExp(r'calc\(([^()]*)\)', caseSensitive: false),
      (m) {
        final evaluated = _evalCalc(m.group(1)!);
        if (evaluated == null) return m.group(0)!;
        changed = true;
        return evaluated;
      },
    );
    // Siklus69: min/max/clamp sekelas calc — dievaluasi
    // persis, tak teresolusi fail-closed di bawah.
    out = out.replaceAllMapped(
      RegExp(r'\b(min|max|clamp|round|mod|rem|sign|abs|hypot|sqrt|pow|log|exp|sin|cos|tan|asin|acos|atan2|atan)\(([^()]*)\)',
          caseSensitive: false),
      (m) {
        final evaluated =
            _evalMathFn(m.group(1)!.toLowerCase(), m.group(2)!);
        if (evaluated == null) return m.group(0)!;
        changed = true;
        return evaluated;
      },
    );
    if (!changed) break;
  }
  // Jarum review62 #1: cascade !important — deklarasi
  // penting lama menang atas biasa baru untuk komponen
  // background (layer/warna/clip), mask (image/composite),
  // text-shadow dan fill. Normalisasi: hanya pemenang
  // per komponen yang dipertahankan (penting terakhir,
  // else terakhir); shorthand background/mask yang kalah
  // layer/image diturunkan jadi komponen warna/composite
  // pada posisi+penting asalnya, clip box shorthand
  // (background:red text) jadi background-clip sintetis
  // seposisi. Logika terakhir-menang di bawah lalu benar.
  {
    var decls = _splitDecls(out);
    String propOf(String decl) {
      final colon = decl.indexOf(':');
      return colon <= 0
          ? ''
          : decl.substring(0, colon).trim().toLowerCase();
    }

    String valOf(String decl) {
      final colon = decl.indexOf(':');
      return colon <= 0 ? '' : decl.substring(colon + 1).trim();
    }

    bool importantOf(String decl) => RegExp(
            r'!(?:\s|/\*.*?\*/)*important(?:\s|/\*.*?\*/)*$',
            caseSensitive: false)
        .hasMatch(valOf(decl));

    String stripImportant(String val) => val.replaceAll(
        RegExp(r'!(?:\s|/\*.*?\*/)*important'
            r'(?:\s|/\*.*?\*/)*$',
            caseSensitive: false),
        '');

    // Size shorthand sesudah slash di luar span fungsi;
    // tanpa slash shorthand mereset size ke auto.
    String shorthandSize(String val) {
      var rest = stripImportant(val.toLowerCase());
      while (true) {
        final m = RegExp(r'(?:[a-z-]*gradient|url|color-mix|'
                r'light-dark|rgba?|hsla?|hwb|lab|lch|oklch|'
                r'oklab|color)\(')
            .firstMatch(rest);
        if (m == null) break;
        final span = _balancedSpan(rest.substring(m.start));
        rest = rest.replaceRange(m.start, m.start + span.length, ' ');
      }
      final sizes = <String>[];
      for (final layer in _splitTopLevel(rest)) {
        final slash = layer.indexOf('/');
        if (slash < 0) {
          sizes.add('auto');
          continue;
        }
        final tokens = layer
            .substring(slash + 1)
            .trim()
            .split(RegExp(r'\s+'))
            .where((t) => t.isNotEmpty)
            .toList();
        bool sizeLike(String t) =>
            t == 'cover' ||
            t == 'contain' ||
            t == 'auto' ||
            RegExp(r'^[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)'
                    r'(?:px|em|rem|%|vw|vh|vmin|vmax|svw|svh|'
                    r'dvw|dvh|lvw|lvh|ch|ex|cm|mm|in|pt|pc|q)?$')
                .hasMatch(t);
        if (tokens.isEmpty || !sizeLike(tokens.first)) {
          sizes.add('auto');
        } else if (tokens.length > 1 && sizeLike(tokens[1])) {
          sizes.add('${tokens.first} ${tokens[1]}');
        } else {
          sizes.add(tokens.first);
        }
      }
      return sizes.isEmpty ? 'auto' : sizes.join(',');
    }
    int winnerOf(Set<String> props) {
      var winner = -1;
      for (var i = 0; i < decls.length; i++) {
        if (!props.contains(propOf(decls[i]))) continue;
        if (winner < 0 ||
            importantOf(decls[i]) ||
            !importantOf(decls[winner])) {
          winner = i;
        }
      }
      return winner;
    }

    // Jarum review64 #1: sintaks !important ber-sampah
    // ekor (!important foo / !importantx / !important di
    // tengah nilai) = deklarasi invalid yang dibuang
    // browser — komponen gate yang memuat '!' tingkat-atas
    // bukan akhiran important sah dibuang dari cascade,
    // bukan dinilai sebagai nilai biasa (kata sisa
    // important/foo lama terhitung warna opak penyelamat).
    const invalidChecked = {
      'background',
      'background-image',
      'background-color',
      'background-size',
      'background-clip',
      '-webkit-background-clip',
      'mask',
      'mask-image',
      '-webkit-mask',
      '-webkit-mask-image',
      'mask-composite',
      '-webkit-mask-composite',
      'mask-size',
      '-webkit-mask-size',
      'text-shadow',
      '-webkit-text-fill-color',
      // Siklus69: bang invalid di properti penurun lain
      // sama invalidnya (scale/transform !important foo
      // dibuang browser, bukan penyembunyian).
      'color',
      'display',
      'visibility',
      'content-visibility',
      'opacity',
      'font',
      'font-size',
      'transform',
      '-webkit-transform',
      'scale',
      'rotate',
      'translate',
      'zoom',
      'filter',
      '-webkit-filter',
      'clip',
      'clip-path',
      'max-width',
      'max-height',
      'max-block-size',
      'max-inline-size',
      'margin',
      'margin-left',
      'margin-top',
      'margin-inline-start',
      'margin-block-start',
      'text-indent',
      'width',
      'height',
      'position',
      'left',
      'top',
      'right',
      'bottom',
      'inset',
      'inset-inline-start',
      'inset-block-start',
      'overflow',
      'overflow-x',
      'overflow-y',
    };
    for (var i = 0; i < decls.length; i++) {
      if (!invalidChecked.contains(propOf(decls[i])) ||
          importantOf(decls[i])) {
        continue;
      }
      final val = valOf(decls[i]);
      // Siklus69: bang di dalam fungsi bersarang sama
      // invalidnya (color-mix/gradient red !important
      // bukan rescue); bang di dalam string terkutip atau
      // url(...) adalah data, bukan sintaks important.
      var badBang = false;
      String? quote;
      var urlDepth = 0;
      for (var j = 0; j < val.length; j++) {
        final c = val[j];
        if (quote != null) {
          if (c == r'\' && j + 1 < val.length) j++;
          if (c == quote) quote = null;
          continue;
        }
        if (c == "'" || c == '"') {
          quote = c;
          continue;
        }
        if (urlDepth == 0 &&
            val.substring(j).toLowerCase().startsWith('url(')) {
          urlDepth = 1;
          j += 3;
          continue;
        }
        if (urlDepth > 0) {
          if (c == '(') urlDepth++;
          if (c == ')') urlDepth--;
          continue;
        }
        if (c == '!') badBang = true;
      }
      if (badBang) decls[i] = '';
    }

    // Komponen shorthand background -> longhand sintetis
    // seposisi+sepenting (jarum review63 #1): clip box,
    // warna (background-color), size (background-size).
    // Pemenang cascade per komponen lalu benar termasuk
    // dua !important dan longhand !important vs shorthand
    // biasa; position/repeat/origin shorthand yang kalah
    // layer tidak menentukan terlihat/tersembunyi gate
    // (dinyatakan, dipin bentuk cover/no-repeat/origin).
    for (var i = 0; i < decls.length; i++) {
      if (propOf(decls[i]) != 'background') continue;
      // Jarum review64 #1: clip sintetis SELALU per-layer
      // — shorthand tanpa token clip mereset
      // background-clip ke border-box (longhand text
      // sebelumnya tidak selamat), dan asosiasi clip
      // per-layer multi-layer dipertahankan (layer atas
      // padding-box + layer bawah transparent text bukan
      // rescue; layer atas red text adalah rescue).
      final bgLayers = _splitTopLevel(
          stripImportant(valOf(decls[i]).toLowerCase()));
      final clips = <String>[];
      for (final layer in bgLayers) {
        var rest = layer;
        while (true) {
          final m = RegExp(r'(?:[a-z-]*gradient|url|color-mix|'
                  r'light-dark|rgba?|hsla?|hwb|lab|lch|oklch|'
                  r'oklab|color)\(')
              .firstMatch(rest);
          if (m == null) break;
          final span = _balancedSpan(rest.substring(m.start));
          rest =
              rest.replaceRange(m.start, m.start + span.length, ' ');
        }
        final boxes = rest
            .split(RegExp(r'[\s/,]+'))
            .where((t) => const {
                  'text',
                  'padding-box',
                  'border-box',
                  'content-box',
                }.contains(t))
            .toList();
        clips.add(boxes.isEmpty ? 'border-box' : boxes.last);
      }
      final imp = importantOf(decls[i]) ? '!important' : '';
      // Reset border-box tanpa token clip di layer mana
      // pun sintetis biasa (bukan sepenting shorthand):
      // pin lama clip longhand eksplisit sesudah
      // shorthand !important tetap terlihat dipertahankan
      // — dinyatakan, bukan semantik CSS penuh.
      final clipImp =
          clips.any((c) => c != 'border-box') ? imp : '';
      decls[i] = '${decls[i]}'
          ';background-clip:${clips.join(',')}$clipImp'
          ';background-color:'
          '${_shorthandBackgroundColor(stripImportant(valOf(decls[i]).toLowerCase()))}$imp'
          ';background-size:${shorthandSize(valOf(decls[i]))}$imp';
    }
    // Komponen shorthand mask -> mask-composite +
    // mask-size sintetis seposisi+sepenting.
    for (var i = 0; i < decls.length; i++) {
      final prop = propOf(decls[i]);
      if (prop != 'mask' && prop != '-webkit-mask') continue;
      final val = stripImportant(valOf(decls[i]).toLowerCase());
      final layers = _splitTopLevel(val);
      final composite = layers.length > 1 &&
              layers.any((layer) => RegExp(
                      r'\b(?:subtract|intersect|exclude)\b')
                  .hasMatch(layer))
          ? 'exclude'
          : 'add';
      final imp = importantOf(decls[i]) ? '!important' : '';
      decls[i] = '${decls[i]};mask-composite:$composite$imp'
          ';mask-size:${shorthandSize(valOf(decls[i]))}$imp';
    }
    decls = decls.expand(_splitDecls).toList();
    // Layer background: background vs background-image.
    final layerWinner = winnerOf({'background', 'background-image'});
    if (layerWinner >= 0) {
      for (var i = 0; i < decls.length; i++) {
        if (i == layerWinner) continue;
        final prop = propOf(decls[i]);
        if (prop == 'background') {
          decls[i] = 'background-color:'
              '${_shorthandBackgroundColor(stripImportant(valOf(decls[i]).toLowerCase()))}'
              '${importantOf(decls[i]) ? '!important' : ''}';
        } else if (prop == 'background-image') {
          decls[i] = '';
        }
      }
    }
    // Warna background, image mask, composite, shadow,
    // fill, clip: pemenang saja.
    for (final group in <Set<String>>[
      {'background-color'},
      {'background-size'},
      {'mask', 'mask-image', '-webkit-mask', '-webkit-mask-image'},
      {'mask-composite', '-webkit-mask-composite'},
      {'mask-size', '-webkit-mask-size'},
      {'text-shadow'},
      {'-webkit-text-fill-color'},
      {'background-clip', '-webkit-background-clip'},
    ]) {
      final winner = winnerOf(group);
      if (winner < 0) continue;
      for (var i = 0; i < decls.length; i++) {
        if (i == winner || !group.contains(propOf(decls[i]))) {
          continue;
        }
        final prop = propOf(decls[i]);
        if (prop == 'mask' || prop == '-webkit-mask') {
          // Shorthand mask kalah image tetap menyumbang
          // composite-nya pada posisi+penting asal.
          final val = valOf(decls[i]).toLowerCase();
          final layers = _splitTopLevel(val);
          final composite = layers.length > 1 &&
                  layers.any((layer) => RegExp(
                          r'\b(?:subtract|intersect|exclude)\b')
                      .hasMatch(layer))
              ? 'exclude'
              : 'add';
          decls[i] = 'mask-composite:$composite'
              '${importantOf(decls[i]) ? '!important' : ''}';
        } else {
          decls[i] = '';
        }
      }
    }
    out = decls.join(';');
  }
  // Jarum review53 #1: bentuk sembunyi di luar regex utama
  // ditulis ulang display:none di sini (satu tempat, semua
  // bentuk kutip): sudut edge-on grad/rad/turn + rotate3d
  // sumbu-x/y, translate3d z jauh (perspektif induk tak
  // terlihat gate, fail-closed), translate vh/vw negatif
  // besar, color-mix dua transparan, alpha nol
  // hwb/lab/lch/oklch/color(), mask gradien transparan,
  // inset empat-nilai/logical + margin logical negatif
  // besar, overflow:clip + geometri <=1px. Arah terlihat:
  // color:transparent ber-text-shadow opak dan teks
  // gradien background-clip:text TIDAK dibuang.
  final lowerAll = out.toLowerCase();
  // Jarum review54 #1: rescue divalidasi, bukan sekadar
  // ada. Bayangan harus opak + offset/blur kecil;
  // background-clip:text harus ber-background opak
  // (gradien ber-stop opak atau warna latar opak) —
  // gradien alpha-nol semua stop tidak menyelamatkan,
  // background:red menyelamatkan (over-block lama).
  final shadowRescue = _shadowRescues(lowerAll);
  // Jarum review55 #1 precedence: -webkit-text-fill-color
  // opak menang atas color:transparent (teks terlihat);
  // fill transparent/currentColor tidak menyelamatkan.
  // translateZ <=-100px fail-closed dinyatakan (tanpa
  // perspective induk CSS tidak mengubah tampilan; ambang
  // arbitrer -100px, -99px terlihat dipin). brightness(0)
  // siluet hitam: di atas latar gelap eksplisit se-atribut
  // (hex semua kanal <96 atau black) hitam-di-hitam
  // tersembunyi (jarum review56 #1d); latar terang/merah
  // dan tanpa latar eksplisit (asumsi README terang)
  // terlihat. Latar gradien/induk tak terlihat gate —
  // dinyatakan, bukan klaim tuntas.
  // Jarum review59 #1: background-image gradien/var sama
  // gelapnya dengan shorthand background/background-color.
  // Jarum review60 #1: latar efektif berlapis — layer
  // teratas opak menentukan, shorthand sesudah
  // background-image mereset, warna di bawah image opak
  // tidak menentukan (any-match lama membuang layer
  // terang di atas gelap dan shorthand penimpa).
  final effectiveBackground = _effectiveBackground(lowerAll);
  final darkBackground = effectiveBackground.dark;
  // Jarum review61 #1: cascade deklarasi terakhir menang
  // — fill/background rescue yang ditimpa deklarasi
  // berikutnya (alpha var, gradien transparan) bukan
  // rescue; any-match lama meloloskan keduanya.
  final fillDecls = RegExp(r'-webkit-text-fill-color\s*:\s*([^;]+)')
      .allMatches(lowerAll)
      .toList();
  final fillRescue = fillDecls.isNotEmpty &&
      !_alphaZeroColor(fillDecls.last.group(1)!) &&
      _hasOpaqueColor(fillDecls.last.group(1)!);
  var clipLayers = const <String>[];
  String? clipColor;
  for (final decl in _splitDecls(lowerAll)) {
    final colon = decl.indexOf(':');
    if (colon <= 0) continue;
    final prop = decl.substring(0, colon).trim();
    final val = decl.substring(colon + 1).trim();
    if (prop == 'background') {
      clipLayers = _splitTopLevel(val);
    } else if (prop == 'background-image') {
      clipLayers = _splitTopLevel(val);
    } else if (prop == 'background-color') {
      // Pemenang cascade warna saja (sintetis shorthand
      // seposisi+sepenting); shorthand tidak menimpa
      // background-color !important (jarum review63 #1).
      clipColor = val;
    }
  }
  final clipSize = _lastDeclValue(lowerAll, 'background-size');
  final clipSizeZero = clipSize != null && _sizeZero(clipSize);
  // Jarum review64 #1: daftar clip pemenang diasosiasikan
  // per-layer (daftar berulang bila layer lebih banyak) —
  // layer opak ber-clip padding-box di atas layer
  // transparan ber-clip text bukan rescue, layer opak
  // ber-clip text adalah rescue apa pun clip layer lain.
  final clipWinner = _lastDeclValue(lowerAll, 'background-clip') ??
      _lastDeclValue(lowerAll, '-webkit-background-clip');
  final clipList = clipWinner == null
      ? const <String>[]
      : _splitTopLevel(clipWinner
              .replaceAll(RegExp(r'!\s*important\s*$'), ''))
          .map((c) => c.trim())
          .toList();
  var clipLayerRescue = false;
  if (!clipSizeZero && clipList.isNotEmpty) {
    for (var i = 0; i < clipLayers.length; i++) {
      final layer = clipLayers[i].trim();
      if (clipList[i % clipList.length] == 'text' &&
          !_isPureColorLayer(layer) &&
          _hasOpaqueColor(layer)) {
        clipLayerRescue = true;
      }
    }
  }
  final clipRescue = clipLayerRescue ||
      // Layer warna murni bukan layer image — warna
      // pemenang yang menentukan, dan warna opak
      // ter-clip text menyelamatkan apa pun layer di
      // atasnya.
      (clipList.contains('text') &&
          clipColor != null &&
          _hasOpaqueColor(clipColor));
  final positioned =
      RegExp(r'position\s*:\s*(?:absolute|fixed)\b').hasMatch(lowerAll);
  final tinyGeometry = RegExp(
          r'(?:width|height)\s*:\s*(?:0+(?:\.0*)?|\.0+|1(?:\.0*)?px|0\.\d+px)\b')
      .hasMatch(lowerAll);
  // Jarum review55 #1 + review56 #1c: rotate/skew dalam
  // 5 derajat dari edge-on (85-95/265-275deg dan padanan
  // grad/rad/turn) fail-closed dinyatakan — sliver
  // <=8,7% tinggi tak terbaca pembaca; 84deg terlihat
  // dipin di bawah ambang arbitrer ini.
  const edgeAngle = r'[+-]?(?:(?:8[5-9]|9[0-5]|26[5-9]|27[0-5])'
      r'(?:\.\d+)?deg|(?:9[5-9]|10[0-5]|29[5-9]|30[0-5])'
      r'(?:\.\d+)?grad|'
      r'(?:1\.(?:4[8-9]\d*|5\d\d*|6[0-5]\d*)|'
      r'4\.(?:6[2-9]\d*|7\d\d*|80?\d*))rad|'
      r'0?\.(?:2[4-6]\d*|7[4-6]\d*)turn)';
  const alphaZeroStop =
      r'(?:transparent|#[0-9a-f]{3}0|#[0-9a-f]{6}00|'
      r'(?:rgba|hsla)\([^)]*,\s*[+-]?(?:0+(?:\.0*)?|\.0+)\s*%?\)|'
      r'(?:rgb|hsl)\([^)]*/\s*[+-]?(?:0+(?:\.0*)?|\.0+)\s*%?\))';
  // Jarum review55 #1: mask alpha-nol berapa pun stop
  // (>=2) + posisi stop persen, semua keluarga gradien.
  // Jarum review56 #1a/#1b: prelude hint gradien
  // (in oklch/circle at center/from 45deg/to right/sudut)
  // sebelum stop pertama tidak menyelamatkan mask;
  // segmen hint wajib berpenanda sintaks agar stop opak
  // pertama (red) tidak tertelan sebagai hint. Mask
  // url() fail-closed: target mask tak terlihat gate.
  const gradientHint = r'(?:[^,()]*\b(?:in|to|circle|'
      r'ellipse|from|at|closest|farthest)\b[^,()]*,|'
      r'\s*[+-]?(?:\d+(?:\.\d*)?|\.\d+)'
      r'(?:deg|grad|rad|turn)\s*,)?';
  final maskAlphaZero = RegExp('gradient\\(\\s*$gradientHint'
      '\\s*$alphaZeroStop'
      '(?:\\s+[+-]?(?:\\d+(?:\\.\\d*)?|\\.\\d+)%?)?'
      '(?:\\s*,\\s*$alphaZeroStop'
      '(?:\\s+[+-]?(?:\\d+(?:\\.\\d*)?|\\.\\d+)%?)?)+\\s*\\)'
      r'|url\(');
  final extraHidden = <String, RegExp>{
    'transform': RegExp(
        'rotate[xy]\\(\\s*$edgeAngle\\s*\\)'
        '|rotate3d\\(\\s*(?:1\\s*,\\s*0\\s*,\\s*0|0\\s*,\\s*1\\s*,\\s*0)'
        '\\s*,\\s*$edgeAngle\\s*\\)'
        r'|translate3d\([^)]*,\s*-[1-9]\d{2,}(?:px|em|rem)\s*\)'
        r'|translatez\(\s*-[1-9]\d{2,}(?:px|em|rem)\s*\)'
        r'|translate3d\(\s*-[1-9]\d{2,}%'
        r'|translate3d\([^,]+,\s*-[1-9]\d{2,}%'
        r'|translate[xy]?\([^)]*-[1-9]\d{2,}(?:vh|vw|vmin|vmax|svh|dvh|lvh)\b'
        // Jarum review56 #1b: skew edge-on sama degenerat
        // dengan rotate edge-on; scale persen nol.
        '|skew[xy]?\\(\\s*$edgeAngle\\s*\\)'
        r'|scale[xy]?\(\s*[+-]?(?:0+(?:\.0*)?|\.0+)%'),
    'color': RegExp(
        r'(?:hwb|lab|lch|oklch|color)\([^)]*/\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*%?\)'
        r'|color-mix\([^)]*transparent\s*,\s*transparent\s*\)'
        r'|color-mix\([^)]*transparent\s+100%\s*,[^)]*?(?<![0-9.])0+(?:\.0*)?%\s*\)'
        r'|light-dark\(\s*transparent\s*,\s*transparent\s*\)'),
    '-webkit-text-fill-color': RegExp(
        r'(?:hwb|lab|lch|oklch|color)\([^)]*/\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*%?\)'
        r'|color-mix\([^)]*transparent\s*,\s*transparent\s*\)'
        r'|color-mix\([^)]*transparent\s+100%\s*,[^)]*?(?<![0-9.])0+(?:\.0*)?%\s*\)'
        r'|light-dark\(\s*transparent\s*,\s*transparent\s*\)'),
    // Jarum review56 #1c: blur >=5px (atau >=0,3em/rem)
    // fail-closed dinyatakan — teks label kecil tak
    // terbaca; blur(4px)/blur(2px) terlihat dipin.
    'filter': RegExp(
        r'opacity\(\s*[+-]?(?:0+(?:\.0*)?|0\.00\d*|'
        r'0\.01(?:0*)?|\.00\d*|\.01(?:0*)?|'
        r'(?:0+(?:\.\d*)?|1(?:\.0*)?)%)(?:e[+-]?\d+)?\s*\)'
        r'|blur\(\s*(?:[5-9]|[1-9]\d+)(?:\.\d+)?px\s*\)'
        r'|blur\(\s*(?:0?\.[3-9]\d*|[1-9]\d*(?:\.\d+)?)'
        r'(?:em|rem)\s*\)'),
    'mask': maskAlphaZero,
    'mask-image': maskAlphaZero,
    '-webkit-mask-image': maskAlphaZero,
    '-webkit-mask': maskAlphaZero,
    'margin-inline-start': RegExp(r'-[1-9]\d{2,}(?:px|em|rem|%)'),
    'margin-block-start': RegExp(r'-[1-9]\d{2,}(?:px|em|rem|%)'),
  };
  // Siklus74 jarum75: alias -webkit-transform/-webkit-
  // filter dinilai regex penyembunyi yang sama persis.
  extraHidden['-webkit-transform'] = extraHidden['transform']!;
  extraHidden['-webkit-filter'] = extraHidden['filter']!;
  // Jarum review61 #1: cascade mask — hanya deklarasi
  // mask/mask-image terakhir yang menentukan; mask
  // transparan yang ditimpa mask opak berikutnya
  // terlihat (mask-image sesudah shorthand menimpa
  // image-nya), sebaliknya mask opak ditimpa transparan
  // tersembunyi.
  final declList = _splitDecls(out);
  var lastMaskIndex = -1;
  for (var i = 0; i < declList.length; i++) {
    final colon = declList[i].indexOf(':');
    if (colon <= 0) continue;
    final prop = declList[i].substring(0, colon).trim().toLowerCase();
    if (prop == 'mask' ||
        prop == 'mask-image' ||
        prop == '-webkit-mask' ||
        prop == '-webkit-mask-image') {
      lastMaskIndex = i;
    }
  }
  if (_compositeTransformHides(declList)) {
    return 'display:none;${declList.join(';')}';
  }
  var declIndex = -1;
  return declList.map((decl) {
    declIndex++;
    final colon = decl.indexOf(':');
    if (colon <= 0) return decl;
    final prop = decl.substring(0, colon).trim().toLowerCase();
    final val = decl.substring(colon + 1).toLowerCase();
    final unresolvedVar = val.contains('var(') || val.contains('\u0001');
    final unresolvedCalc = val.contains('calc(') ||
        val.contains('min(') ||
        val.contains('max(') ||
        val.contains('clamp(') ||
        val.contains('round(') ||
        val.contains('mod(') ||
        val.contains('rem(') ||
        val.contains('sign(') ||
        val.contains('abs(') ||
        val.contains('hypot(') ||
        val.contains('sqrt(') ||
        val.contains('pow(') ||
        val.contains('log(') ||
        val.contains('exp(') ||
        val.contains('sin(') ||
        val.contains('cos(') ||
        val.contains('tan(') ||
        val.contains('asin(') ||
        val.contains('acos(') ||
        val.contains('atan(') ||
        val.contains('atan2(');
    // Jarum review61 #1: mask ber-alpha var/calc satu
    // stop tetapi stop lain opak terbukti terlihat —
    // dinilai _maskHides per-layer di bawah, bukan
    // fail-closed blanket var/calc.
    final maskOpaqueStop = (prop == 'mask' ||
            prop == 'mask-image' ||
            prop == '-webkit-mask' ||
            prop == '-webkit-mask-image') &&
        _hasOpaqueColor(val);
    if (!maskOpaqueStop &&
        ((unresolvedVar &&
                (direct.contains(prop) || geometry.contains(prop))) ||
            (unresolvedCalc &&
                (direct.contains(prop) || geometry.contains(prop))))) {
      return 'display:none';
    }
    if (prop == 'color' &&
        val.trim().startsWith('transparent') &&
        (shadowRescue || fillRescue || clipRescue)) {
      return 'color:inherit';
    }
    if (prop == '-webkit-text-fill-color' &&
        val.trim().startsWith('transparent') &&
        clipRescue) {
      return '-webkit-text-fill-color:inherit';
    }
    // Jarum review57 #1d: brightness <=0,05 di latar
    // gelap nyaris hitam-di-hitam fail-closed dinyatakan
    // (0,5 terlihat dipin); contrast(0) = abu 50% di
    // atas latar abu eksplisit sama kelasnya.
    final brightness = RegExp(
            r'brightness\(\s*([+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+))%?\s*\)')
        .firstMatch(val);
    if (prop == 'filter' &&
        darkBackground &&
        brightness != null &&
        double.parse(brightness.group(1)!) <=
            (val.contains('brightness(${brightness.group(1)}%') ||
                    RegExp(r'brightness\(\s*[0-9.]+%')
                        .hasMatch(val)
                ? 5
                : 0.05)) {
      return 'display:none';
    }
    if (prop == 'filter' &&
        RegExp(r'contrast\(\s*[+-]?(?:0+(?:\.0*)?|\.0+)%?\s*\)')
            .hasMatch(val) &&
        effectiveBackground.gray) {
      return 'display:none';
    }
    // Jarum review57 #1c: mask dinilai struktural
    // per-layer, bukan regex satu layer.
    if (prop == 'mask' ||
        prop == 'mask-image' ||
        prop == '-webkit-mask' ||
        prop == '-webkit-mask-image') {
      if (declIndex != lastMaskIndex) return decl;
      return _maskHides(val, lowerAll) ? 'display:none' : decl;
    }
    // Jarum review58 #1: warna bersarang alpha-nol nilai
    // utuh (color-mix/light-dark rekursif) menyembunyikan.
    if ((prop == 'color' || prop == '-webkit-text-fill-color') &&
        _isAlphaZeroColorValue(val.trim())) {
      return 'display:none';
    }
    // Jarum review59 #1: kurung tak seimbang pada color/fill
    // = deklarasi invalid dibuang browser (terlihat) —
    // regex extraHidden yang cocok substring di dalamnya
    // (color-mix(...) kurung ekstra) bukan penyembunyian.
    var declDepth = 0;
    var declUnbalanced = false;
    for (var i = 0; i < val.length; i++) {
      if (val[i] == '(') declDepth++;
      if (val[i] == ')') declDepth--;
      if (declDepth < 0) declUnbalanced = true;
    }
    if (declDepth != 0) declUnbalanced = true;
    if (!declUnbalanced &&
        (extraHidden[prop]?.hasMatch(val) ?? false)) {
      return 'display:none';
    }
    if (positioned &&
        (prop == 'inset' ||
            prop == 'inset-inline-start' ||
            prop == 'inset-block-start') &&
        RegExp(r'-(?:\d{3,}(?:px|em|rem)|[1-9]\d{2,}%)').hasMatch(val)) {
      return 'display:none';
    }
    if ((prop == 'overflow' || prop == 'overflow-x' || prop == 'overflow-y') &&
        val.contains('clip') &&
        tinyGeometry) {
      return 'display:none';
    }
    return decl;
  }).join(';');
}

/// Normalisasi nilai atribut style sebelum cek sembunyi
/// (jarum review50 #1): escape CSS di-decode (`\\64 isplay`
/// = display, `\\6e one` = none, `\\:` = titik dua),
/// komentar tertutup dibuang, dan pembuka komentar tak
/// tertutup dibuang dengan sisa nilai dipertahankan —
/// fail-closed, karena browser menelan sisa itu sebagai
/// komentar sedangkan gate memperlakukannya sebagai
/// deklarasi. Hanya nilai style yang disentuh; prosa utuh.
/// Siklus73 jarum73: decode escape CSS sadar string/url.
/// Di luar string, escape di-decode persis lama (nama
/// properti `\73 cale`, bang `\21 important`, titik dua
/// `\3a`). Di dalam string terkutip atau url(...) tak
/// terkutip, hasil decode yang struktural (kutip, titik
/// koma, bang, titik dua, kurung, garis miring, bintang,
/// backslash, kurawal, newline) diganti huruf inert `x`:
/// di browser itu data string, bukan struktur deklarasi
/// (`content:'x\3b opacity:0\3b y'` terlihat, bukan
/// deklarasi opacity). Hasil non-struktural di-decode
/// biasa. Kode tak sah (nol/surrogate/di luar Unicode)
/// jadi U+FFFD di luar string, `x` di dalam.
String _decodeStyleEscapes(String value) {
  const structural = '\'";!:()/*\\{}<>=,\n\r\f';
  final out = StringBuffer();
  String? quote;
  var urlDepth = 0;
  var i = 0;
  while (i < value.length) {
    final c = value[i];
    if (c == r'\' && i + 1 < value.length) {
      var j = i + 1;
      final hexStart = j;
      while (j < value.length &&
          j - hexStart < 6 &&
          RegExp(r'[0-9a-fA-F]').hasMatch(value[j])) {
        j++;
      }
      final String decoded;
      if (j > hexStart) {
        final code = int.parse(value.substring(hexStart, j), radix: 16);
        if (j < value.length && ' \t\n\f'.contains(value[j])) {
          j++;
        } else if (j < value.length && value[j] == '\r') {
          j++;
          if (j < value.length && value[j] == '\n') j++;
        }
        decoded = (code == 0 ||
                code > 0x10FFFF ||
                (code >= 0xD800 && code <= 0xDFFF))
            ? '\uFFFD'
            : String.fromCharCode(code);
      } else {
        decoded = value[j];
        j++;
      }
      final inData = quote != null || urlDepth > 0;
      out.write(inData && structural.contains(decoded) ? 'x' : decoded);
      i = j;
      continue;
    }
    if (quote != null) {
      if (c == quote) quote = null;
      out.write(c);
      i++;
      continue;
    }
    if (c == '\'' || c == '"') {
      quote = c;
      out.write(c);
      i++;
      continue;
    }
    if (urlDepth == 0 &&
        value.substring(i).toLowerCase().startsWith('url(')) {
      urlDepth = 1;
      out.write(value.substring(i, i + 4));
      i += 4;
      continue;
    }
    if (urlDepth > 0) {
      if (c == '(') urlDepth++;
      if (c == ')') urlDepth--;
    }
    out.write(c);
    i++;
  }
  return out.toString();
}

/// Siklus73 jarum73: composite transform cascade.
/// Keputusan semantik eksplisit gate: duplikat properti
/// penurun yang sama fail-closed (deklarasi penyembunyi
/// mana pun membuang elemen, bukan last-wins/
/// important-wins browser — pin transform:scale(0)
/// lalu scale(1)); nilai pemenang per properti
/// (important terakhir, else terakhir) yang berkomposisi
/// antar-properti individual (scale/rotate/translate)
/// dan fungsi transform se-nilai: product scale per
/// sumbu <=0,01, sum rotate sumbu x/y dalam 5 derajat
/// dari edge-on, sum translate sumbu sama <=-100 satuan
/// sama menyembunyikan. Siklus73 jarum74: translate
/// campur satuan dijumlah numerik (ambang -100 gate memang
/// buta satuan: -100em sekelas -100px di bigNeg), matrix/
/// matrix3d diagonal=scale + luar-diagonal=tan(skew) +
/// e/f=translate px, skewX/skewY/skew sum edge-on,
/// zoom ikut product scale, opacity x filter opacity()
/// product <=0,01, dan duplikat composite dinilai per-
/// deklarasi (pemenang terlihat tidak menyelamatkan
/// deklarasi composite tersembunyi lain — fail-closed
/// duplikat di atas; bukan product semua duplikat).
/// Siklus74 jarum75: alias -webkit-transform/-webkit-
/// filter ikut composite (keduanya dinilai, fail-closed
/// alias), komposisi matrix 2D penuh scale/skew/rotate-z/
/// matrix/matrix3d dinilai singular-min <=0,01 (matrix
/// rotasi diag-nol terlihat, determinan/singular
/// collapse tersembunyi; diagonal matrix tidak lagi
/// product scale sumbu), product lintas sumbu-scale-
/// terkecil x alpha (opacity/filter/alpha warna
/// 0<alpha<1 tanpa text-shadow) <=0,01 menyembunyikan.
/// Siklus76 jarum77: perspective(d) x z berjumlah
/// (translateZ/translate3d-z/matrix3d v14) skala
/// d/(d-zSum) <=0,01 atau denominator <=0
/// menyembunyikan; tanpa perspective zSum <=-100
/// sekelas ambang lama; matrix3d v15 nol atau
/// 1/|v15| <=0,01 collapse. Properti perspective
/// induk tidak berlaku ke diri sendiri dan translate
/// individual token-z tidak dihitung (pin lama
/// translate:0 0 -9999px terlihat); calc/var tak
/// terparse numerik tidak dinilai di sini.
/// Siklus77 jarum78: pipeline z order-aware kanan-ke-kiri
/// per nilai transform sebagai detektor tambahan union:
/// titik bidang z=0,w=1 dilewatkan fungsi terdalam dulu
/// (translateZ/translate3d-z menggeser z, scaleZ/
/// scale3d-z dan matrix3d v10 menskalakan z, perspective
/// dan matrix3d v11/v15 mengubah w, matrix3d v14
/// menggeser z) dan skala efektif 1/|w| <=0,01 atau w=0
/// menyembunyikan. Tanda v11 dinilai dua arah fail-closed
/// (pipeline cermin -v11): v11 positif membalik w
/// (mirrored) dan v11 negatif perspective-shrink, dua-
/// duanya tidak menyelamatkan skala <=0,01; pin v11=1 x
/// translateZ(-50px) skala ~1/50 tetap terlihat. Jalur
/// lama zSum/perspective fail-closed urutan terbalik
/// dipertahankan apa adanya di bawah.
/// Siklus78 jarum79: product singular-min komposisi
/// x/y (scale/matrix/zoom/skew) x skala-w pipeline
/// 1/|w| (dua pipeline cermin) <=0,01 menyembunyikan
/// walau tiap komponen sendiri di atas ambang;
/// magnifikasi w tidak menyelamatkan scale kecil
/// (union saja, jalur lama tetap).
/// Siklus83 jarum84: individual rotate/scale/translate
/// x pipeline z urutan CSS — transform list bekerja
/// dulu, lalu scale, rotate, translate individual di
/// luarnya (token-z scale/translate dan Rzz rotate
/// individual kini ikut pipeline; translate-z individual
/// SENDIRI tetap pin terlihat lama, hanya kombinasi
/// dengan pipeline transform yang dinilai). Z akhir
/// pipeline pz/pw <=-100 sekelas translateZ(-100px)
/// menyembunyikan (termasuk scaleZ/rotateX transform
/// saja yang mencapai -100). Calc/var z teresolusi hulu
/// _resolveStyleIndirection sebelum sampai sini.
/// Matrix3d v2/v6 (z dari extent x/y elemen, pusat x=y=0
/// tak dinilai) x v11: |v2*v11| atau |v6*v11| >=10
/// membuat w berbalik/meledak dalam 1px dari pusat —
/// fail-closed dinyatakan; v2/v6 tanpa v11 ortografik
/// terlihat, product di bawah ambang pin terlihat.
/// Siklus84 jarum85: v3/v7 (w langsung dari extent x/y)
/// |v3|/|v7| >=10 gradient w yang sama tanpa v11; v2/v6
/// x perspective(d) fungsi terpisah DI KIRI matrix
/// |v2|/d >=10 sekelas v2*v11 (v11 perspective=-1/d);
/// perspective di kanan matrix bekerja sebelum matrix
/// (z masih 0) pin terlihat.
/// Siklus85 jarum86: scale x/y di KANAN matrix3d bekerja
/// dulu (kanan-ke-kiri), extent masuk matrix diperbesar:
/// gradient efektif |v3|*scaleX-kanan, |v7|*scaleY-kanan,
/// |v2*v11|*scaleX-kanan, |v6*v11|*scaleY-kanan, dan
/// |v2|/d*scaleX-kanan / |v6|/d*scaleY-kanan >=10.
/// Scale di kiri matrix / sumbu silang / individual di
/// luar list tidak memperbesar extent pin terlihat.
/// Ragu = fail-closed hanya lewat jalur penyembunyi lama.
bool _compositeTransformHides(List<String> decls) {
  String? winner(String prop) {
    String? normal;
    String? important;
    for (final decl in decls) {
      final colon = decl.indexOf(':');
      if (colon <= 0) continue;
      if (decl.substring(0, colon).trim().toLowerCase() != prop) {
        continue;
      }
      var val = decl.substring(colon + 1).trim().toLowerCase();
      final imp = RegExp(r'!\s*important\s*$').hasMatch(val);
      if (imp) val = val.replaceAll(RegExp(r'!\s*important\s*$'), '');
      if (imp) {
        important = val.trim();
      } else {
        normal = val.trim();
      }
    }
    return important ?? normal;
  }

  List<String> valuesOf(String prop) {
    final values = <String>[];
    for (final decl in decls) {
      final colon = decl.indexOf(':');
      if (colon <= 0) continue;
      if (decl.substring(0, colon).trim().toLowerCase() != prop) {
        continue;
      }
      var val = decl.substring(colon + 1).trim().toLowerCase();
      val = val.replaceAll(RegExp(r'!\s*important\s*$'), '');
      values.add(val.trim());
    }
    return values;
  }

  bool hidesWith(Map<String, String?> pick) {
    String? picked(String prop) =>
        pick.containsKey(prop) ? pick[prop] : winner(prop);

  double? num(String token, {bool percentScale = false}) {
    final m = RegExp(r'^([+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+))'
            r'(%|px|rem|em|deg|grad|rad|turn|vh|vw|vmin|vmax|'
            r'svh|dvh|lvh|svw|dvw|lvw|ch|ex|cm|mm|in|pt|pc|q)?$')
        .firstMatch(token.trim());
    if (m == null) return null;
    var v = double.parse(m.group(1)!);
    if (percentScale && m.group(2) == '%') v /= 100;
    return v;
  }

  String unitOf(String token) =>
      RegExp(r'(%|px|rem|em|deg|grad|rad|turn|vh|vw|vmin|vmax|'
              r'svh|dvh|lvh|svw|dvw|lvw|ch|ex|cm|mm|in|pt|pc|q)$')
          .firstMatch(token.trim())
          ?.group(1) ??
      '';

  double? angleDeg(String token) {
    final v = num(token);
    if (v == null) return null;
    return switch (unitOf(token)) {
      'deg' => v,
      'grad' => v * 0.9,
      'rad' => v * 180 / math.pi,
      'turn' => v * 360,
      _ => v == 0 ? 0.0 : null,
    };
  }

  var scaleX = 1.0;
  var scaleY = 1.0;
  var hasScale = false;
  var rotateX = 0.0;
  var rotateY = 0.0;
  var hasRotateX = false;
  var hasRotateY = false;
  // Jarum82: rotate3d/rotate sumbu campuran bukan x/y
  // murni — faktor area proyeksi bidang =
  // |cos sudut + u_z^2 (1 - cos sudut)| (normal bidang
  // terotasi, u ternormalisasi); u_z=0 sama |cos| sumbu
  // murni, sumbu z murni faktor 1 dalam bidang.
  var mixedForeshorten = 1.0;
  var hasMixedRotate = false;
  var mixedEdgeOn = false;
  void addMixedRotate(double vx, double vy, double vz, double a) {
    final norm2 = vx * vx + vy * vy + vz * vz;
    if (norm2 == 0) return;
    final cosA = math.cos(a * math.pi / 180);
    final factor = (cosA + (vz * vz / norm2) * (1 - cosA)).abs();
    mixedForeshorten *= factor;
    hasMixedRotate = true;
    // Edge-on sekelas ambang 85deg sumbu murni.
    if (factor <= math.cos(85 * math.pi / 180) + 1e-9) {
      mixedEdgeOn = true;
    }
  }
  var translateX = 0.0;
  var translateY = 0.0;
  String? translateUnitX;
  String? translateUnitY;
  var hasTranslateX = false;
  var hasTranslateY = false;
  // Jarum77: z berjumlah + perspective + baris-w.
  var zSum = 0.0;
  var hasZ = false;
  double? perspectiveD;
  var matrixWHides = false;
  // Jarum78: hasil pipeline z order-aware per nilai
  // transform (union dengan jalur lama di bawah).
  var zPipelineHides = false;
  // Jarum79: |w| tiap pipeline untuk product dengan
  // singular-min komposisi x/y di bawah.
  final zPipelineWs = <double>[];
  void addTranslateZ(String token) {
    final v = num(token);
    final unit = unitOf(token);
    if (v == null || unit.isEmpty || unit == '%') return;
    zSum += v;
    hasZ = true;
  }

  var skewX = 0.0;
  var skewY = 0.0;
  var hasSkewX = false;
  var hasSkewY = false;
  // Jarum75: matrix 2D kumulatif x'=ma*x+mc*y,
  // y'=mb*x+md*y; singular-min komposisi penuh.
  var ma = 1.0;
  var mb = 0.0;
  var mc = 0.0;
  var md = 1.0;
  var hasMatrix = false;
  void mulMatrix(double na, double nb, double nc, double nd) {
    final ta = ma * na + mc * nb;
    final tb = mb * na + md * nb;
    final tc = ma * nc + mc * nd;
    final td = mb * nc + md * nd;
    ma = ta;
    mb = tb;
    mc = tc;
    md = td;
    hasMatrix = true;
  }

  double singularMin() {
    final trace = ma * ma + mb * mb + mc * mc + md * md;
    final det = ma * md - mb * mc;
    final disc = math.max(0.0, trace * trace - 4 * det * det);
    return math.sqrt(math.max(0.0, (trace - math.sqrt(disc)) / 2));
  }

  // Jarum74: campur satuan dijumlah numerik apa adanya —
  // ambang -100 gate buta satuan (bigNeg -100em/-100%/
  // -100px sekelas), jadi -60px + -60% = -120 menyembunyi
  // dan -60px + 60% net nol terlihat. Satuan dicatat
  // hanya untuk jejak, bukan penolak.
  void addTranslate(bool xAxis, String token) {
    final v = num(token);
    final unit = unitOf(token);
    if (v == null || unit.isEmpty) return;
    if (xAxis) {
      translateUnitX ??= unit;
      translateX += v;
      hasTranslateX = true;
    } else {
      translateUnitY ??= unit;
      translateY += v;
      hasTranslateY = true;
    }
  }

  void addTranslatePx(bool xAxis, double v) {
    if (xAxis) {
      translateX += v;
      hasTranslateX = true;
    } else {
      translateY += v;
      hasTranslateY = true;
    }
  }

  // Jarum84: komponen z individual untuk pipeline di
  // bawah (scale token ketiga, Rzz rotate, translate
  // token ketiga); dinilai hanya bila pipeline transform
  // ada, pin individual sendiri utuh.
  double? scaleZProp;
  // Siklus91 jarum92: scale x/y individual + baris-z
  // rotate individual untuk gradient z extent anak
  // sebelum perspective induk (urutan CSS: transform
  // list, lalu scale, rotate, translate individual).
  var scaleXProp = 1.0;
  var scaleYProp = 1.0;
  var rotateRowX = 0.0;
  var rotateRowY = 0.0;
  var rotateRowZ = 1.0;
  // Siklus92 jarum93: zoom anak memperbesar extent
  // dan offset z sebelum perspective induk.
  var zoomFactor = 1.0;
  double? rotateRzzProp;
  double? translateZProp;
  final scaleProp = picked('scale');
  if (scaleProp != null && scaleProp != 'none') {
    final tokens =
        scaleProp.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    if (tokens.isNotEmpty) {
      final x = num(tokens[0], percentScale: true);
      final y = tokens.length > 1 ? num(tokens[1], percentScale: true) : x;
      if (x != null && y != null) {
        scaleX *= x;
        scaleY *= y;
        scaleXProp = x;
        scaleYProp = y;
        hasScale = true;
        mulMatrix(x, 0, 0, y);
      }
      if (tokens.length > 2) {
        scaleZProp = num(tokens[2], percentScale: true);
      }
    }
  }
  final zoomProp = picked('zoom');
  if (zoomProp != null && zoomProp != 'normal') {
    final z = num(zoomProp, percentScale: true);
    if (z != null) {
      zoomFactor = z;
      scaleX *= z;
      scaleY *= z;
      hasScale = true;
      mulMatrix(z, 0, 0, z);
    }
  }
  final rotateProp = picked('rotate');
  if (rotateProp != null && rotateProp != 'none') {
    final tokens =
        rotateProp.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    if (tokens.length == 1) {
      final a = angleDeg(tokens[0]);
      if (a != null) {
        final rad = a * math.pi / 180;
        mulMatrix(math.cos(rad), math.sin(rad), -math.sin(rad),
            math.cos(rad));
      }
    } else if (tokens.length == 2 &&
        (tokens[0] == 'x' || tokens[0] == 'y')) {
      final a = angleDeg(tokens[1]);
      if (a != null) {
        rotateRzzProp = math.cos(a * math.pi / 180);
        final sinA = math.sin(a * math.pi / 180);
        if (tokens[0] == 'x') {
          rotateRowY = sinA;
          rotateRowZ = rotateRzzProp;
        } else {
          rotateRowX = -sinA;
          rotateRowZ = rotateRzzProp;
        }
        if (tokens[0] == 'x') {
          rotateX += a;
          hasRotateX = true;
        } else {
          rotateY += a;
          hasRotateY = true;
        }
      }
    } else if (tokens.length == 4) {
      final vx = num(tokens[0]);
      final vy = num(tokens[1]);
      final vz = num(tokens[2]);
      final a = angleDeg(tokens[3]);
      if (vx != null && vy != null && vz != null && a != null) {
        final norm2 = vx * vx + vy * vy + vz * vz;
        if (norm2 != 0) {
          final cosA = math.cos(a * math.pi / 180);
          rotateRzzProp = cosA + (vz * vz / norm2) * (1 - cosA);
          final len = math.sqrt(norm2);
          final ux = vx / len;
          final uy = vy / len;
          final uz = vz / len;
          final sinA = math.sin(a * math.pi / 180);
          final t = 1 - cosA;
          rotateRowX = t * ux * uz - sinA * uy;
          rotateRowY = t * uy * uz + sinA * ux;
          rotateRowZ = t * uz * uz + cosA;
        }
        if (vx != 0 && vy == 0 && vz == 0) {
          rotateX += a * vx.sign;
          hasRotateX = true;
        } else if (vy != 0 && vx == 0 && vz == 0) {
          rotateY += a * vy.sign;
          hasRotateY = true;
        } else {
          addMixedRotate(vx, vy, vz, a);
        }
      }
    }
  }
  final translateProp = picked('translate');
  if (translateProp != null && translateProp != 'none') {
    final tokens =
        translateProp.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    if (tokens.isNotEmpty) addTranslate(true, tokens[0]);
    if (tokens.length > 1) addTranslate(false, tokens[1]);
    if (tokens.length > 2) {
      final v = num(tokens[2]);
      final unit = unitOf(tokens[2]);
      if (v != null && unit.isNotEmpty && unit != '%') {
        translateZProp = v;
      }
    }
  }
  // Siklus90 jarum91: perspective induk (marker suntikan
  // _injectParentPerspective) di luar individual anak.
  final parentPerspectiveRaw = picked('hutatsu-parent-perspective');
  final parentPerspectiveD = parentPerspectiveRaw == null
      ? null
      : num(parentPerspectiveRaw);
  final parentPerspectiveInv = (parentPerspectiveD != null &&
          parentPerspectiveD > 0)
      ? 1 / parentPerspectiveD
      : 0.0;
  // Siklus91 jarum92: gradient z extent anak (baris-z
  // komposisi transform list a..f, lalu scale x/y/z
  // individual, lalu baris-z rotate individual) x
  // 1/d induk = gradient w; >=10 sekelas matrix
  // v2/v6 siklus84-90. Rotate x/y individual maupun
  // transform yang extent-nya masuk z kini ikut,
  // bukan hanya matrix/translate-z siklus90.
  bool parentGradientHides(
      double a, double b, double c, double d, double e, double f) {
    if (parentPerspectiveInv <= 0) return false;
    final gx = rotateRowX * scaleXProp * a +
        rotateRowY * scaleYProp * b +
        rotateRowZ * (scaleZProp ?? 1) * e;
    final gy = rotateRowX * scaleXProp * c +
        rotateRowY * scaleYProp * d +
        rotateRowZ * (scaleZProp ?? 1) * f;
    // Siklus92 jarum93: extent ter-zoom x gradient.
    return math.sqrt(gx * gx + gy * gy) *
            zoomFactor *
            parentPerspectiveInv >=
        10;
  }
  for (final transform in [
    picked('transform'),
    picked('-webkit-transform'),
  ]) {
    if (transform == null || transform == 'none') continue;
    // Jarum78: scalez masuk regex fungsi (sebelumnya tak
    // ada, jadi scaleZ tak pernah dinilai); sumbu-z
    // scalez/scale3d hanya dinilai pipeline di bawah,
    // bukan product scale x/y (scaleZ(0) pin terlihat).
    final matches = RegExp(
            r'(scale3d|scalex|scaley|scalez|scale|rotate3d|'
            r'rotatex|rotatey|rotate|translate3d|translatez|'
            r'translatex|translatey|translate|perspective|'
            r'matrix3d|matrix|skewx|skewy|skew)\(([^)]*)\)')
        .allMatches(transform)
        .toList();
    {
      // Pipeline z kanan-ke-kiri: fungsi paling kanan
      // bekerja paling dulu pada bidang z=0,w=1.
      var pz = 0.0;
      var pw = 1.0;
      var pzAlt = 0.0;
      var pwAlt = 1.0;
      var hasPipeline = false;
      double? zToken(String token) {
        final v = num(token);
        final unit = unitOf(token);
        if (v == null || unit.isEmpty || unit == '%') return null;
        return v;
      }

      for (var ri = matches.length - 1; ri >= 0; ri--) {
        final m = matches[ri];
        final fn = m.group(1)!;
        final args =
            m.group(2)!.split(',').map((a) => a.trim()).toList();
        switch (fn) {
          case 'translatez':
            final t = zToken(args[0]);
            if (t != null) {
              pz += t * pw;
              pzAlt += t * pwAlt;
              hasPipeline = true;
            }
          case 'translate3d':
            if (args.length > 2) {
              final t = zToken(args[2]);
              if (t != null) {
                pz += t * pw;
                pzAlt += t * pwAlt;
                hasPipeline = true;
              }
            }
          case 'scalez':
            final sz = num(args[0], percentScale: true);
            if (sz != null) {
              pz *= sz;
              pzAlt *= sz;
              hasPipeline = true;
            }
          case 'scale3d':
            if (args.length >= 3) {
              final sz = num(args[2], percentScale: true);
              if (sz != null) {
                pz *= sz;
                pzAlt *= sz;
                hasPipeline = true;
              }
            }
          case 'perspective':
            final d = num(args[0]);
            final unit = unitOf(args[0]);
            if (d != null && d > 0 && unit.isNotEmpty && unit != '%') {
              // Siklus93 jarum94: perspective() paling kiri
              // senilai marker adalah suntikan induk;
              // d induk tidak ter-zoom anak, offset z
              // anak ter-zoom: d efektif d/zoom. Own
              // perspective() ikut ter-zoom, rasio tetap.
              final injected = ri == 0 &&
                  parentPerspectiveD != null &&
                  d == parentPerspectiveD;
              final effD = injected ? d / zoomFactor : d;
              pw -= pz / effD;
              pwAlt -= pzAlt / effD;
              hasPipeline = true;
            }
          case 'rotatex':
          case 'rotatey':
            // Jarum83: rotate sumbu x/y menskalakan z
            // titik pusat dengan cos sudut sebelum
            // perspective di kirinya (180deg membalik
            // tanda z: translateZ negatif jadi di
            // belakang kamera).
            final a = angleDeg(args[0]);
            if (a != null && pz != 0) {
              final c = math.cos(a * math.pi / 180);
              pz *= c;
              pzAlt *= c;
              hasPipeline = true;
            }
          case 'rotate3d':
            // Jarum83: Rzz rotasi sumbu campuran =
            // cos + u_z^2 (1 - cos), u ternormalisasi;
            // sumbu z murni Rzz=1 tak mengubah pz.
            if (args.length >= 4 && pz != 0) {
              final vx = num(args[0]);
              final vy = num(args[1]);
              final vz = num(args[2]);
              final a = angleDeg(args[3]);
              if (vx != null && vy != null && vz != null && a != null) {
                final norm2 = vx * vx + vy * vy + vz * vz;
                if (norm2 != 0) {
                  final cosA = math.cos(a * math.pi / 180);
                  final rzz = cosA + (vz * vz / norm2) * (1 - cosA);
                  pz *= rzz;
                  pzAlt *= rzz;
                  hasPipeline = true;
                }
              }
            }
          case 'matrix3d':
            // v10 skala-z, v11 koefisien w dari z, v14
            // geser-z, v15 skala-w; argumen terpotong
            // lama tanpa v14/v15 memakai 0/1.
            if (args.length >= 12) {
              final v = args.map(num).toList();
              final v10 = v[10];
              final v11 = v[11];
              final v14 = args.length >= 15 ? v[14] : 0.0;
              final v15 = args.length >= 16 ? v[15] : 1.0;
              if (v10 != null && v11 != null && v14 != null && v15 != null) {
                final nz = v10 * pz + v14 * pw;
                final nw = v11 * pz + v15 * pw;
                final nzAlt = v10 * pzAlt + v14 * pwAlt;
                final nwAlt = -v11 * pzAlt + v15 * pwAlt;
                pz = nz;
                pw = nw;
                pzAlt = nzAlt;
                pwAlt = nwAlt;
                hasPipeline = true;
              }
            }
        }
      }
      if (hasPipeline) {
        // Jarum84: urutan CSS sesudah transform list —
        // scale individual, lalu rotate individual (Rzz),
        // lalu translate individual (geser z x pw).
        final pzBeforeIndividual = pz;
        if (scaleZProp != null) {
          pz *= scaleZProp;
          pzAlt *= scaleZProp;
        }
        if (rotateRzzProp != null) {
          pz *= rotateRzzProp;
          pzAlt *= rotateRzzProp;
        }
        if (translateZProp != null) {
          pz += translateZProp * pw;
          pzAlt += translateZProp * pwAlt;
        }
        // Siklus93 jarum94: delta z individual (scale-z/
        // rotate Rzz/translate-z) di luar transform list
        // tetap kena zoom x induk walau transform list
        // ada; suntikan perspective hanya menilai pz
        // transform sebelum individual.
        if (parentPerspectiveInv > 0 && pz != pzBeforeIndividual) {
          final wInd = pw -
              (pz - pzBeforeIndividual) *
                  zoomFactor *
                  parentPerspectiveInv;
          if ((wInd <= 0 && wInd >= -1) ||
              1 / wInd.abs() <= 0.01 + 1e-9) {
            zPipelineHides = true;
          }
        }
        zPipelineWs.addAll([pw, pwAlt]);
        // Jarum84: z akhir pipeline <=-100 (pz/pw, pw
        // positif) sekelas translateZ(-100px) jalur lama.
        if ((pw > 0 && pz / pw <= -100) ||
            (pwAlt > 0 && pzAlt / pwAlt <= -100)) {
          zPipelineHides = true;
        }
        // Jarum80: w negatif kecil -1<=pw<=0 bidang di
        // belakang kamera (perspective translateZ>d
        // sekelas, jalur lama denominator<=0) — hanya
        // pipeline sejati; alt cermin negatif saja tetap
        // terlihat (pin v11=+1) dan pw<<-1 shrink cermin
        // tetap terlihat (pin v11=1 translateZ(-50px)).
        // Jarum83: pw<-1 di DUA pipeline sekaligus
        // bukan sign-ambiguity v11 (cermin -v11 pun
        // <-1) — bidang pasti di belakang kamera
        // (perspective x scaleZ/rotate/matrix3d-v10
        // mengamplifikasi z melewati d); pin v11=1
        // pw=-49/pwAlt=51 tetap terlihat.
        if ((pw <= 0 && pw >= -1) ||
            (pw < -1 && pwAlt < -1) ||
            1 / pw.abs() <= 0.01 + 1e-9 ||
            1 / pwAlt.abs() <= 0.01 + 1e-9) {
          zPipelineHides = true;
        }
      }
    }
    // Jarum85: perspective() di kiri matrix3d dalam
    // daftar yang sama (urutan luar-ke-dalam); jumlah
    // 1/d perspective sebelum matrix.
    // Jarum86: product scale x/y di KANAN tiap fungsi
    // (bekerja dulu, memperbesar extent masuk matrix).
    // Jarum87: bukan hanya scale — skew/matrix/rotate
    // di kanan juga memutar/menggeser extent masuk, dan
    // scale kanan yang diputar rotate bisa TIDAK masuk
    // sumbu v3. Suffix 2x2 penuh S per fungsi (komposisi
    // fungsi kanan, urutan kanan-ke-kiri); gradient
    // w = v3*barisX(S)+v7*barisY(S), z = v2/v6 sama.
    // Jarum88: suffix 3 baris penuh — extent x/y bisa
    // masuk Z dulu di kanan (rotateX/Y, rotate3d
    // campuran, matrix3d v2/v6, scaleZ sesudahnya),
    // lalu v11 matrix kiri mengubah z jadi w dan
    // perspective kiri mengubah z keluar (v10 x
    // barisZ) jadi w. Gradient eksak di cek matrix3d.
    final suffixA = List<double>.filled(matches.length, 1);
    final suffixB = List<double>.filled(matches.length, 0);
    final suffixC = List<double>.filled(matches.length, 0);
    final suffixD = List<double>.filled(matches.length, 1);
    final suffixE = List<double>.filled(matches.length, 0);
    final suffixF = List<double>.filled(matches.length, 0);
    // Jarum89: suffix afin — translasi kanan ikut
    // (translate/matrix v4-v5/matrix3d v12-v14),
    // titik pusat masuk matrix kiri di (tx,ty,tz).
    final suffixTx = List<double>.filled(matches.length, 0);
    final suffixTy = List<double>.filled(matches.length, 0);
    final suffixTz = List<double>.filled(matches.length, 0);
    // Siklus94 jarum95: baris-w suffix (gradient +
    // pusat tw) — perspective() kanan membuat w
    // gradient dari z gradient kanan, matrix kiri
    // mengalikannya lewat v15 (dan v14 ke z).
    final suffixG = List<double>.filled(matches.length, 0);
    final suffixH = List<double>.filled(matches.length, 0);
    final suffixTw = List<double>.filled(matches.length, 1);
    var runTx = 0.0;
    var runTy = 0.0;
    var runTz = 0.0;
    var runG = 0.0;
    var runH = 0.0;
    var runTw = 1.0;
    var runA = 1.0;
    var runB = 0.0;
    var runC = 0.0;
    var runD = 1.0;
    var runE = 0.0;
    var runF = 0.0;
    for (var i = matches.length - 1; i >= 0; i--) {
      suffixA[i] = runA;
      suffixB[i] = runB;
      suffixC[i] = runC;
      suffixD[i] = runD;
      suffixE[i] = runE;
      suffixF[i] = runF;
      suffixTx[i] = runTx;
      suffixTy[i] = runTy;
      suffixTz[i] = runTz;
      suffixG[i] = runG;
      suffixH[i] = runH;
      suffixTw[i] = runTw;
      final fn = matches[i].group(1)!;
      final args =
          matches[i].group(2)!.split(',').map((a) => a.trim()).toList();
      // X'=na X+nc Y+ng Z; Y'=nb X+nd Y+nh Z;
      // Z'=ne X+nf Y+ni Z.
      var na = 1.0;
      var nb = 0.0;
      var nc = 0.0;
      var nd = 1.0;
      var ne = 0.0;
      var nf = 0.0;
      var ng = 0.0;
      var nh = 0.0;
      var ni = 1.0;
      var ntx = 0.0;
      var nty = 0.0;
      var ntz = 0.0;
      // Baris-w fungsi ini: W'=nwx X+nwy Y+nwz Z+nww W.
      var nwx = 0.0;
      var nwy = 0.0;
      var nwz = 0.0;
      var nww = 1.0;
      switch (fn) {
        case 'translate':
          ntx = num(args[0]) ?? 0;
          if (args.length > 1) nty = num(args[1]) ?? 0;
        case 'translatex':
          ntx = num(args[0]) ?? 0;
        case 'translatey':
          nty = num(args[0]) ?? 0;
        case 'translate3d':
          ntx = num(args[0]) ?? 0;
          if (args.length > 1) nty = num(args[1]) ?? 0;
          if (args.length > 2) ntz = num(args[2]) ?? 0;
        case 'translatez':
          ntz = num(args[0]) ?? 0;
        case 'scale':
          final x = num(args[0], percentScale: true);
          final y = args.length > 1 ? num(args[1], percentScale: true) : x;
          if (x != null && y != null) {
            na = x;
            nd = y;
          }
        case 'scalex':
          na = num(args[0], percentScale: true) ?? 1;
        case 'scaley':
          nd = num(args[0], percentScale: true) ?? 1;
        case 'scale3d':
          if (args.length >= 2) {
            final x = num(args[0], percentScale: true);
            final y = num(args[1], percentScale: true);
            if (x != null && y != null) {
              na = x;
              nd = y;
              if (args.length >= 3) {
                ni = num(args[2], percentScale: true) ?? 1;
              }
            }
          }
        case 'scalez':
          ni = num(args[0], percentScale: true) ?? 1;
        case 'rotate':
          final a = angleDeg(args[0]);
          if (a != null) {
            final rad = a * math.pi / 180;
            na = math.cos(rad);
            nb = math.sin(rad);
            nc = -math.sin(rad);
            nd = math.cos(rad);
          }
        case 'rotatex':
          final a = angleDeg(args[0]);
          if (a != null) {
            final rad = a * math.pi / 180;
            nd = math.cos(rad);
            nh = -math.sin(rad);
            nf = math.sin(rad);
            ni = math.cos(rad);
          }
        case 'rotatey':
          final a = angleDeg(args[0]);
          if (a != null) {
            final rad = a * math.pi / 180;
            na = math.cos(rad);
            ng = math.sin(rad);
            ne = -math.sin(rad);
            ni = math.cos(rad);
          }
        case 'rotate3d':
          if (args.length >= 4) {
            final vx = num(args[0]);
            final vy = num(args[1]);
            final vz = num(args[2]);
            final a = angleDeg(args[3]);
            if (vx != null && vy != null && vz != null && a != null) {
              final len = math.sqrt(vx * vx + vy * vy + vz * vz);
              if (len > 0) {
                final x = vx / len;
                final y = vy / len;
                final z = vz / len;
                final rad = a * math.pi / 180;
                final c = math.cos(rad);
                final sn = math.sin(rad);
                final t = 1 - c;
                na = t * x * x + c;
                nb = t * x * y + sn * z;
                nc = t * x * y - sn * z;
                nd = t * y * y + c;
                ne = t * x * z - sn * y;
                nf = t * y * z + sn * x;
                ng = t * x * z + sn * y;
                nh = t * y * z - sn * x;
                ni = t * z * z + c;
              }
            }
          }
        case 'skewx':
          final a = angleDeg(args[0]);
          if (a != null) nc = math.tan(a * math.pi / 180);
        case 'skewy':
          final a = angleDeg(args[0]);
          if (a != null) nb = math.tan(a * math.pi / 180);
        case 'skew':
          final ax = angleDeg(args[0]);
          if (ax != null) {
            nc = math.tan(ax * math.pi / 180);
            if (args.length > 1) {
              final ay = angleDeg(args[1]);
              if (ay != null) nb = math.tan(ay * math.pi / 180);
            }
          }
        case 'perspective':
          final d = num(args[0]);
          final unit = unitOf(args[0]);
          if (d != null && d > 0 && unit.isNotEmpty && unit != '%') {
            nwz = -1 / d;
          }
        case 'matrix':
          if (args.length >= 6) {
            final v = args.map(num).toList();
            if (v.every((e) => e != null)) {
              na = v[0]!;
              nb = v[1]!;
              nc = v[2]!;
              nd = v[3]!;
              ntx = v[4]!;
              nty = v[5]!;
            }
          }
        case 'matrix3d':
          if (args.length >= 14) {
            final v = args.map(num).toList();
            if (v.every((e) => e != null)) {
              na = v[0]!;
              nb = v[1]!;
              ne = v[2]!;
              nc = v[4]!;
              nd = v[5]!;
              nf = v[6]!;
              ng = v[8]!;
              nh = v[9]!;
              ni = v[10]!;
              ntx = v[12]!;
              nty = v[13]!;
              if (args.length >= 15) ntz = v[14]!;
              nwx = v[3]!;
              nwy = v[7]!;
              nwz = v[11]!;
              nww = args.length >= 16 ? v[15]! : 1.0;
            }
          }
      }
      // Komposisi homogen penuh: translasi fungsi
      // adalah koefisien w masuk (ntx x baris-w run),
      // bukan konstanta, bila tw/gradient-w suffix
      // bukan 1/0 (perspective kanan).
      final ta = na * runA + nc * runB + ng * runE + ntx * runG;
      final tb = nb * runA + nd * runB + nh * runE + nty * runG;
      final tc = na * runC + nc * runD + ng * runF + ntx * runH;
      final td = nb * runC + nd * runD + nh * runF + nty * runH;
      final te = ne * runA + nf * runB + ni * runE + ntz * runG;
      final tf = ne * runC + nf * runD + ni * runF + ntz * runH;
      final tg = nwx * runA + nwy * runB + nwz * runE + nww * runG;
      final th = nwx * runC + nwy * runD + nwz * runF + nww * runH;
      runA = ta;
      runB = tb;
      runC = tc;
      runD = td;
      runE = te;
      runF = tf;
      runG = tg;
      runH = th;
      final ttx = na * runTx + nc * runTy + ng * runTz + ntx * runTw;
      final tty = nb * runTx + nd * runTy + nh * runTz + nty * runTw;
      final ttz = ne * runTx + nf * runTy + ni * runTz + ntz * runTw;
      final ttw = nwx * runTx + nwy * runTy + nwz * runTz + nww * runTw;
      runTx = ttx;
      runTy = tty;
      runTz = ttz;
      runTw = ttw;
    }
    // Siklus91 jarum92: gradient z komposisi penuh
    // transform list ini x individual x induk.
    if (parentGradientHides(runA, runB, runC, runD, runE, runF)) {
      matrixWHides = true;
    }
    var perspectiveInvBefore = 0.0;
    var matchIndex = -1;
    for (final m in matches) {
      matchIndex++;
      final fn = m.group(1)!;
      final args = m.group(2)!.split(',').map((a) => a.trim()).toList();
      switch (fn) {
        case 'scale':
          final x = num(args[0], percentScale: true);
          final y = args.length > 1 ? num(args[1], percentScale: true) : x;
          if (x != null && y != null) {
            scaleX *= x;
            scaleY *= y;
            hasScale = true;
            mulMatrix(x, 0, 0, y);
          }
        case 'scalex':
          final x = num(args[0], percentScale: true);
          if (x != null) {
            scaleX *= x;
            hasScale = true;
            mulMatrix(x, 0, 0, 1);
          }
        case 'scaley':
          final y = num(args[0], percentScale: true);
          if (y != null) {
            scaleY *= y;
            hasScale = true;
            mulMatrix(1, 0, 0, y);
          }
        case 'scale3d':
          if (args.length >= 2) {
            final x = num(args[0], percentScale: true);
            final y = num(args[1], percentScale: true);
            if (x != null && y != null) {
              scaleX *= x;
              scaleY *= y;
              hasScale = true;
              mulMatrix(x, 0, 0, y);
            }
          }
        case 'rotate':
          final a = angleDeg(args[0]);
          if (a != null) {
            final rad = a * math.pi / 180;
            mulMatrix(math.cos(rad), math.sin(rad), -math.sin(rad),
                math.cos(rad));
          }
        case 'rotatex':
          final a = angleDeg(args[0]);
          if (a != null) {
            rotateX += a;
            hasRotateX = true;
          }
        case 'rotatey':
          final a = angleDeg(args[0]);
          if (a != null) {
            rotateY += a;
            hasRotateY = true;
          }
        case 'rotate3d':
          if (args.length >= 4) {
            final vx = num(args[0]);
            final vy = num(args[1]);
            final vz = num(args[2]);
            final a = angleDeg(args[3]);
            if (vx != null && vy != null && vz != null && a != null) {
              if (vx != 0 && vy == 0 && vz == 0) {
                rotateX += a * vx.sign;
                hasRotateX = true;
              } else if (vy != 0 && vx == 0 && vz == 0) {
                rotateY += a * vy.sign;
                hasRotateY = true;
              } else {
                addMixedRotate(vx, vy, vz, a);
              }
            }
          }
        case 'translate':
          addTranslate(true, args[0]);
          if (args.length > 1) addTranslate(false, args[1]);
        case 'translatex':
          addTranslate(true, args[0]);
        case 'translatey':
          addTranslate(false, args[0]);
        case 'translate3d':
          addTranslate(true, args[0]);
          if (args.length > 1) addTranslate(false, args[1]);
          if (args.length > 2) addTranslateZ(args[2]);
        case 'translatez':
          addTranslateZ(args[0]);
        case 'perspective':
          final d = num(args[0]);
          final unit = unitOf(args[0]);
          if (d != null && d > 0 && unit.isNotEmpty && unit != '%') {
            // Siklus93 jarum94: suntikan induk paling
            // kiri d efektif d/zoom (lihat pipeline).
            final injected = matchIndex == 0 &&
                parentPerspectiveD != null &&
                d == parentPerspectiveD;
            final effD = injected ? d / zoomFactor : d;
            final pd = perspectiveD;
            perspectiveD =
                pd == null ? effD : 1 / (1 / pd + 1 / effD);
            perspectiveInvBefore += 1 / effD;
          }
        case 'skewx':
          final a = angleDeg(args[0]);
          if (a != null) {
            skewX += a;
            hasSkewX = true;
            mulMatrix(1, 0, math.tan(a * math.pi / 180), 1);
          }
        case 'skewy':
          final a = angleDeg(args[0]);
          if (a != null) {
            skewY += a;
            hasSkewY = true;
            mulMatrix(1, math.tan(a * math.pi / 180), 0, 1);
          }
        case 'skew':
          final ax = angleDeg(args[0]);
          var tanX = 0.0;
          var tanY = 0.0;
          if (ax != null) {
            skewX += ax;
            hasSkewX = true;
            tanX = math.tan(ax * math.pi / 180);
          }
          if (args.length > 1) {
            final ay = angleDeg(args[1]);
            if (ay != null) {
              skewY += ay;
              hasSkewY = true;
              tanY = math.tan(ay * math.pi / 180);
            }
          }
          if (ax != null) mulMatrix(1, tanY, tanX, 1);
        case 'matrix':
          if (args.length >= 6) {
            final v = args.map(num).toList();
            if (v.every((e) => e != null)) {
              mulMatrix(v[0]!, v[1]!, v[2]!, v[3]!);
              if (v[1] != 0) {
                skewY += math.atan(v[1]!) * 180 / math.pi;
                hasSkewY = true;
              }
              if (v[2] != 0) {
                skewX += math.atan(v[2]!) * 180 / math.pi;
                hasSkewX = true;
              }
              addTranslatePx(true, v[4]!);
              addTranslatePx(false, v[5]!);
            }
          }
        case 'matrix3d':
          if (args.length >= 14) {
            final v = args.map(num).toList();
            if (v.every((e) => e != null)) {
              mulMatrix(v[0]!, v[1]!, v[4]!, v[5]!);
              if (v[1] != 0) {
                skewY += math.atan(v[1]!) * 180 / math.pi;
                hasSkewY = true;
              }
              if (v[4] != 0) {
                skewX += math.atan(v[4]!) * 180 / math.pi;
                hasSkewX = true;
              }
              addTranslatePx(true, v[12]!);
              addTranslatePx(false, v[13]!);
              // Jarum77: v14 z-translate ikut zSum, v15
              // baris-w collapse/skala; args 14-15 lama
              // tanpa v14/v15 tidak crash.
              // Jarum84: v2/v6 z dari extent x/y x v11
              // w-dari-z; product >=10 = w berbalik/
              // meledak dalam 1px dari pusat elemen.
              // Jarum86/87: extent masuk matrix sudah
              // ditransformasi suffix kanan S (scale/
              // rotate/skew/matrix). Gradient eksak:
              // w dari v3/v7, z dari v2/v6.
              final sa = suffixA[matchIndex];
              final sb = suffixB[matchIndex];
              final sc = suffixC[matchIndex];
              final sd = suffixD[matchIndex];
              final se = suffixE[matchIndex];
              final sf = suffixF[matchIndex];
              double grad(double cx, double cy) {
                final gx = cx * sa + cy * sb;
                final gy = cx * sc + cy * sd;
                return math.sqrt(gx * gx + gy * gy);
              }

              // Jarum88: gradient eksak termasuk barisZ
              // suffix: w dari v3/v7/v11, z keluar dari
              // v2/v6/v10 (perspective kiri x z keluar).
              double grad3(double cx, double cy, double cz) {
                final gx = cx * sa + cy * sb + cz * se;
                final gy = cx * sc + cy * sd + cz * sf;
                return math.sqrt(gx * gx + gy * gy);
              }

              // Siklus94 jarum95: gradient homogen penuh
              // termasuk baris-w suffix (perspective
              // kanan): w keluar = v3/v7/v11/v15, z
              // keluar = v2/v6/v10/v14.
              final sg = suffixG[matchIndex];
              final sh = suffixH[matchIndex];
              double grad4(
                  double cx, double cy, double cz, double cw) {
                final gx = cx * sa + cy * sb + cz * se + cw * sg;
                final gy = cx * sc + cy * sd + cz * sf + cw * sh;
                return math.sqrt(gx * gx + gy * gy);
              }

              final zGrad = grad(v[2]!, v[6]!);
              if (zGrad * v[11]!.abs() >= 10) {
                matrixWHides = true;
              }
              // Jarum85: v3/v7 w-dari-x/y langsung, dan
              // v2/v6 x perspective() terpisah di kiri.
              if (grad(v[3]!, v[7]!) >= 10 ||
                  zGrad * perspectiveInvBefore >= 10 ||
                  grad3(v[3]!, v[7]!, v[11]!) >= 10 ||
                  grad4(v[3]!, v[7]!, v[11]!,
                          args.length >= 16 ? v[15]! : 1.0) >=
                      10 ||
                  grad3(v[2]!, v[6]!, v[10]!) *
                          perspectiveInvBefore >=
                      10 ||
                  grad4(v[2]!, v[6]!, v[10]!,
                          args.length >= 15 ? v[14]! : 0.0) *
                          perspectiveInvBefore >=
                      10 ||
                  // Siklus90 jarum91: scale-z individual di
                  // luar transform list menskalakan z keluar
                  // matrix sebelum perspective induk.
                  grad4(v[2]!, v[6]!, v[10]!,
                          args.length >= 15 ? v[14]! : 0.0) *
                          (scaleZProp?.abs() ?? 1) *
                          zoomFactor *
                          parentPerspectiveInv >=
                      10) {
                matrixWHides = true;
              }
              // Jarum89: w/z pusat dari translasi kanan
              // (suffix afin): |w| >=100 = skala <=0,01
              // sekelas pipeline; perspective kiri x z
              // pusat keluar |1-z/d| >=100 sekelas.
              final wCenter = v[3]! * suffixTx[matchIndex] +
                  v[7]! * suffixTy[matchIndex] +
                  v[11]! * suffixTz[matchIndex] +
                  (args.length >= 16 ? v[15]! : 1.0) *
                      suffixTw[matchIndex];
              final zCenter = v[2]! * suffixTx[matchIndex] +
                  v[6]! * suffixTy[matchIndex] +
                  v[10]! * suffixTz[matchIndex] +
                  (args.length >= 15 ? v[14]! : 0.0) *
                      suffixTw[matchIndex];
              if (wCenter.abs() >= 100 ||
                  (perspectiveInvBefore > 0 &&
                      (1 - zCenter * perspectiveInvBefore).abs() >=
                          100) ||
                  // Siklus90 jarum91: z pusat keluar diskala
                  // scale-z + digeser translate-z individual
                  // sebelum perspective induk.
                  (parentPerspectiveInv > 0 &&
                      (1 -
                                  (zCenter * (scaleZProp ?? 1) +
                                          (translateZProp ?? 0)) *
                                      zoomFactor *
                                      parentPerspectiveInv)
                              .abs() >=
                          100)) {
                matrixWHides = true;
              }
              if (args.length >= 15) {
                zSum += v[14]!;
                hasZ = true;
              }
              if (args.length >= 16 &&
                  (v[15] == 0 || 1 / v[15]!.abs() <= 0.01 + 1e-9)) {
                matrixWHides = true;
              }
            }
          }
      }
    }
  }
  if (hasScale && (scaleX.abs() <= 0.01 + 1e-9 || scaleY.abs() <= 0.01 + 1e-9)) {
    return true;
  }
  // Jarum75: singular-min komposisi penuh <=0,01 =
  // satu sumbu collapse (determinan nol termasuk),
  // matrix rotasi diag-nol singular-min 1 terlihat.
  if (hasMatrix && singularMin() <= 0.01 + 1e-9) {
    return true;
  }
  bool edgeOn(double sum) {
    final norm = ((sum % 360) + 360) % 360;
    return (norm >= 85 && norm <= 95) || (norm >= 265 && norm <= 275);
  }

  if ((hasRotateX && edgeOn(rotateX)) ||
      (hasRotateY && edgeOn(rotateY)) ||
      mixedEdgeOn) {
    return true;
  }
  // Jarum81: foreshorten rotateX/Y di luar edge-on
  // (84deg cos=0,1045) tetap mengecilkan sumbu efektif;
  // ikut product alpha/font di bawah dan product sumbu
  // scale/matrix x skala-w di sini. Rotate dalam bidang
  // tidak ikut (f=1), pin rotate:x 84deg utuh.
  var foreshorten = 1.0;
  if (hasRotateX) {
    foreshorten *= math.cos(rotateX * math.pi / 180).abs();
  }
  if (hasRotateY) {
    foreshorten *= math.cos(rotateY * math.pi / 180).abs();
  }
  if (hasMixedRotate) {
    foreshorten *= mixedForeshorten;
  }
  final hasForeshorten = hasRotateX || hasRotateY || hasMixedRotate;
  if (hasForeshorten) {
    final axis = foreshorten * (hasMatrix ? singularMin() : 1.0);
    if (axis <= 0.01 + 1e-9 ||
        zPipelineWs.any(
            (w) => w != 0 && axis / w.abs() <= 0.01 + 1e-9)) {
      return true;
    }
  }
  if ((hasTranslateX && translateX <= -100) ||
      (hasTranslateY && translateY <= -100)) {
    return true;
  }
  if ((hasSkewX && edgeOn(skewX)) || (hasSkewY && edgeOn(skewY))) {
    return true;
  }
  // Jarum77: baris-w matrix3d + perspective x zSum.
  // Jarum78: pipeline z order-aware union di sini; jalur
  // zSum lama sesudahnya tetap fail-closed urutan
  // terbalik (tidak diganti pipeline).
  if (matrixWHides || zPipelineHides) return true;
  // Siklus90 jarum91: translate-z individual saja tanpa
  // transform list tetap kena perspective induk
  // (w = 1 - z/d); tanpa induk ortografik pin lama.
  // Dengan transform, pipeline/wCenter di atas menilai.
  // Siklus91 jarum92: tanpa transform list, gradient
  // z individual saja (rotate x/y x scale x/y) x induk.
  final hasTransformList = [picked('transform'), picked('-webkit-transform')]
      .any((t) => t != null && t != 'none');
  if (!hasTransformList && parentGradientHides(1, 0, 0, 1, 0, 0)) {
    return true;
  }
  if (parentPerspectiveD != null &&
      parentPerspectiveD > 0 &&
      translateZProp != null &&
      picked('transform') == null &&
      picked('-webkit-transform') == null) {
    // Siklus92 jarum93: offset z ter-zoom.
    final w = 1 - translateZProp * zoomFactor / parentPerspectiveD;
    if ((w <= 0 && w >= -1) || 1 / w.abs() <= 0.01 + 1e-9) {
      return true;
    }
  }
  // Jarum79: product singular-min x skala-w pipeline.
  if (hasMatrix &&
      zPipelineWs.any((w) =>
          w != 0 && singularMin() / w.abs() <= 0.01 + 1e-9)) {
    return true;
  }
  if (hasZ) {
    final d = perspectiveD;
    if (d != null) {
      final denominator = d - zSum;
      if (denominator <= 0 || d / denominator <= 0.01 + 1e-9) {
        return true;
      }
    } else if (zSum <= -100) {
      return true;
    }
  }
  // Jarum74: opacity x filter opacity() product — tiap
  // komponen di-clamp [0,1] seperti browser, ambang sama
  // tiny <=0,01. Filter tanpa opacity() tidak ikut.
  var alphaProduct = 1.0;
  var hasAlpha = false;
  final opacityProp = picked('opacity');
  if (opacityProp != null) {
    final o = num(opacityProp, percentScale: true);
    if (o != null) {
      alphaProduct *= o.clamp(0.0, 1.0);
      hasAlpha = true;
    }
  }
  for (final filterProp in [
    picked('filter'),
    picked('-webkit-filter'),
  ]) {
    if (filterProp == null) continue;
    for (final m in RegExp(r'opacity\(([^)]*)\)')
        .allMatches(filterProp)) {
      final o = num(m.group(1)!, percentScale: true);
      if (o != null) {
        alphaProduct *= o.clamp(0.0, 1.0);
        hasAlpha = true;
      }
    }
  }
  // Jarum75: alpha warna sebagian (0<alpha<1) ikut
  // product; alpha nol ditangani jalur rescue lama
  // (text-shadow/fill/clip), text-shadow apa pun
  // membatalkan komponen warna di sini.
  if (picked('text-shadow') == null) {
    final colorValue =
        picked('-webkit-text-fill-color') ?? picked('color');
    if (colorValue != null) {
      double? colorAlpha;
      final slash = RegExp(
              r'(?:rgb|hsl)a?\([^)]*/\s*([+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)%?)\s*\)')
          .firstMatch(colorValue);
      final comma = RegExp(
              r'(?:rgba|hsla)\((?:[^,]*,){3}\s*([+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)%?)\s*\)')
          .firstMatch(colorValue);
      final hex = RegExp(r'^#([0-9a-f]{4}|[0-9a-f]{8})$')
          .firstMatch(colorValue.trim());
      final token = slash?.group(1) ?? comma?.group(1);
      if (token != null) {
        colorAlpha = num(token, percentScale: true);
      } else if (hex != null) {
        final digits = hex.group(1)!;
        colorAlpha = digits.length == 4
            ? int.parse(digits[3] * 2, radix: 16) / 255
            : int.parse(digits.substring(6), radix: 16) / 255;
      }
      if (colorAlpha != null && colorAlpha > 0 && colorAlpha < 1) {
        alphaProduct *= colorAlpha;
        hasAlpha = true;
      }
    }
  }
  if (hasAlpha && alphaProduct <= 0.01 + 1e-9) {
    return true;
  }
  // Jarum75: product lintas dimensi — sumbu scale
  // terkecil (atau singular-min komposisi) x alpha
  // <=0,01 sama tak terbaca dengan tiap dimensi
  // <=0,01 sendiri (zoom:0,1 + opacity:0,1).
  if (hasAlpha &&
      (hasScale || hasMatrix || zPipelineWs.isNotEmpty || hasForeshorten)) {
    var minScale = double.infinity;
    if (hasScale) {
      minScale = math.min(scaleX.abs(), scaleY.abs());
    }
    if (hasMatrix) {
      minScale = math.min(minScale, singularMin());
    }
    // Jarum80: alpha x skala-w 1/|w| product sekelas
    // alpha x scale (opacity:0,1 + w=10 = 0,01).
    for (final w in zPipelineWs) {
      if (w != 0) minScale = math.min(minScale, 1 / w.abs());
    }
    // Jarum81: alpha x foreshorten rotateX/Y.
    if (hasForeshorten) {
      minScale = math.min(minScale, foreshorten);
    }
    if (minScale * alphaProduct <= 0.01 + 1e-9) {
      return true;
    }
  }
  // Jarum76: brightness/contrast berulang dalam satu
  // filter berproduct (brightness(0.2) dua kali = 0,04),
  // dan product itu x alpha; ambang sekelas jalur lama
  // (brightness <=0,05 hanya latar gelap efektif,
  // contrast <=0,05 hanya latar abu, contrast x alpha
  // <=0,01 di latar apa pun). Siluet brightness di
  // latar terang tetap terlihat (pin).
  var brightnessProduct = 1.0;
  var hasBrightness = false;
  var contrastProduct = 1.0;
  var hasContrast = false;
  for (final filterProp in [
    picked('filter'),
    picked('-webkit-filter'),
  ]) {
    if (filterProp == null) continue;
    for (final m in RegExp(r'brightness\(([^)]*)\)')
        .allMatches(filterProp)) {
      final b = num(m.group(1)!, percentScale: true);
      if (b != null) {
        brightnessProduct *= math.max(0.0, b);
        hasBrightness = true;
      }
    }
    for (final m in RegExp(r'contrast\(([^)]*)\)')
        .allMatches(filterProp)) {
      final c = num(m.group(1)!, percentScale: true);
      if (c != null) {
        contrastProduct *= math.max(0.0, c);
        hasContrast = true;
      }
    }
  }
  if (hasBrightness || hasContrast) {
    final bg = _effectiveBackground(decls.join(';').toLowerCase());
    if (hasBrightness &&
        bg.dark &&
        brightnessProduct * alphaProduct <= 0.05 + 1e-9) {
      return true;
    }
    if (hasContrast &&
        ((bg.gray && contrastProduct * alphaProduct <= 0.05 + 1e-9) ||
            (hasAlpha && alphaProduct < 1 &&
                contrastProduct * alphaProduct <= 0.01 + 1e-9))) {
      return true;
    }
  }
  // Jarum76: font-size efektif = ukuran x sumbu scale
  // terkecil (zoom/scale/matrix) <=0,25px tak terbaca
  // (font-size:1px;zoom:0.1 = 0,1px); 1px utuh dan
  // 2px x 0,5 = 1px tetap terlihat (pin).
  final fontSize = picked('font-size');
  if (fontSize != null) {
    final f = num(fontSize, percentScale: false);
    if (f != null) {
      final fontPx = switch (unitOf(fontSize)) {
        'em' || 'rem' => f * 16,
        'pt' => f * 4 / 3,
        '%' => f * 16 / 100,
        'px' || '' => f,
        _ => null,
      };
      if (fontPx != null) {
        var minScale = 1.0;
        if (hasScale) {
          minScale = math.min(scaleX.abs(), scaleY.abs());
        }
        if (hasMatrix) {
          minScale = math.min(minScale, singularMin());
        }
        // Jarum80: font efektif ikut skala-w 1/|w|
        // (2px + w=10 = 0,2px tak terbaca).
        for (final w in zPipelineWs) {
          if (w != 0) minScale = math.min(minScale, 1 / w.abs());
        }
        // Jarum81: font efektif ikut foreshorten.
        if (hasForeshorten) {
          minScale = math.min(minScale, foreshorten);
        }
        if (fontPx * minScale <= 0.25 + 1e-9) {
          return true;
        }
      }
    }
  }
  return false;
  }

  // Jarum74: duplikat composite per-deklarasi — tiap
  // deklarasi prop composite dinilai sebagai pemenang
  // prop-nya (prop lain pemenang cascade); satu saja
  // tersembunyi = fail-closed duplikat jarum73.
  final candidates = <Map<String, String?>>[<String, String?>{}];
  for (final prop in const [
    'scale',
    'rotate',
    'translate',
    'transform',
    'zoom',
    'opacity',
    'filter',
    '-webkit-transform',
    '-webkit-filter',
    'color',
    '-webkit-text-fill-color',
    'font-size',
    'background',
    'background-color',
  ]) {
    for (final value in valuesOf(prop)) {
      candidates.add({prop: value});
    }
  }
  return candidates.any(hidesWith);
}


/// Siklus89 jarum90: perspective properti induk berlaku
/// ke anak langsung saja (bukan diri sendiri, bukan
/// cucu tanpa preserve-3d, bukan sibling). Gate lama
/// menilai tiap atribut style sendiri, jadi v2/v6
/// matrix3d anak x 1/d induk lolos walau gradient w
/// >=10 sekelas perspective() fungsi di kiri matrix
/// siklus84. Fix akar satu tempat: suntikkan
/// perspective(d) induk di kiri tiap deklarasi
/// transform anak langsung sebelum normalisasi
/// per-atribut, jalur composite lama yang menilai
/// (termasuk suffix kanan anak). Nilai induk
/// di-decode/resolusi seperti nilai style lain;
/// none/unit % = tidak disuntikkan; var/calc tak
/// teresolusi fail-closed sentinel siklus95.
String? _perspectiveDeclValue(String rawValue) {
  var value = rawValue.replaceAllMapped(
    RegExp(r'&#(\d+);|&#[xX]([0-9a-fA-F]+);|&colon;'),
    (e) {
      if (e.group(0) == '&colon;') return ':';
      final code = e.group(1) != null
          ? int.parse(e.group(1)!)
          : int.parse(e.group(2)!, radix: 16);
      if (code > 0x10FFFF || code == 34 || code == 39) return ' ';
      return String.fromCharCode(code);
    },
  );
  value = _decodeStyleEscapes(value);
  value = value.replaceAll(RegExp(r'/\*.*?\*/', dotAll: true), ' ');
  value = _resolveStyleIndirection(value);
  String? normal;
  String? important;
  for (final decl in _splitDecls(value)) {
    final colon = decl.indexOf(':');
    if (colon <= 0) continue;
    final prop = decl.substring(0, colon).trim().toLowerCase();
    if (prop != 'perspective' && prop != '-webkit-perspective') {
      continue;
    }
    var val = decl.substring(colon + 1).trim().toLowerCase();
    final imp = RegExp(r'!\s*important\s*$').hasMatch(val);
    if (imp) val = val.replaceAll(RegExp(r'!\s*important\s*$'), '').trim();
    if (imp) {
      important = val;
    } else {
      normal = val;
    }
  }
  final winner = important ?? normal;
  if (winner == null) return null;
  // Siklus95 jarum96: perspective induk var/calc
  // tak teresolusi fail-closed sentinel d sangat
  // kecil — nilai bisa terdefinisi di stylesheet
  // luar atribut (sekelas opacity var tak
  // teresolusi); anak polos tanpa z tetap terlihat
  // (marker saja, gradient/w nol), fallback/--d
  // terdefinisi sudah teresolusi di atas utuh.
  if (winner.contains('var(') ||
      winner.contains('\u0001') ||
      RegExp(r'\b(calc|min|max|clamp|round|mod|rem|sign|abs|'
              r'hypot|sqrt|pow|log|exp|sin|cos|tan|asin|acos|'
              r'atan2|atan)\(')
          .hasMatch(winner)) {
    return '0.01px';
  }
  final m = RegExp(
          r'^([0-9]+(?:\.[0-9]*)?|\.[0-9]+)'
          r'(px|em|rem|pt|vh|vw|cm|mm|in|pc|q|ch|ex)$')
      .firstMatch(winner);
  if (m == null || double.parse(m.group(1)!) <= 0) return null;
  return '${m.group(1)}${m.group(2)}';
}

String _injectParentPerspective(String doc) {
  if (!doc.toLowerCase().contains('perspective')) return doc;
  final tagRe = RegExp(
      r'''<(/?)([a-zA-Z][\w-]*)((?:[^>"']|"[^"]*"|'[^']*')*?)(/?)>''');
  final styleRe =
      RegExp(r'''style\s*=\s*("[^"]*"|'[^']*'|[^\s>]+)''',
          caseSensitive: false);
  const voidTags = {
    'area', 'base', 'br', 'col', 'embed', 'hr', 'img',
    'input', 'link', 'meta', 'source', 'track', 'wbr',
  };
  final stack = <({String tag, String? perspective})>[];
  final out = StringBuffer();
  var last = 0;
  for (final m in tagRe.allMatches(doc)) {
    out.write(doc.substring(last, m.start));
    last = m.end;
    var tagText = m.group(0)!;
    final name = m.group(2)!.toLowerCase();
    if (m.group(1) == '/') {
      final idx = stack.lastIndexWhere((e) => e.tag == name);
      if (idx >= 0) stack.removeRange(idx, stack.length);
      out.write(tagText);
      continue;
    }
    final parentPerspective =
        stack.isEmpty ? null : stack.last.perspective;
    String? ownPerspective;
    final styleMatch = styleRe.firstMatch(tagText);
    if (styleMatch != null) {
      final raw = styleMatch.group(1)!;
      final quoted = raw.startsWith('"') || raw.startsWith("'");
      final value = quoted ? raw.substring(1, raw.length - 1) : raw;
      ownPerspective = _perspectiveDeclValue(value);
      if (parentPerspective != null) {
        // Siklus90 jarum91: marker induk selalu ikut,
        // walau anak tanpa deklarasi transform —
        // perspective induk berlaku di luar individual
        // translate/scale anak (urutan CSS), yang tidak
        // terjangkau suntikan perspective() ke transform.
        final withPerspective = value.replaceAllMapped(
          RegExp(r'(^|;)\s*(-webkit-transform|transform)\s*:',
              caseSensitive: false),
          (mm) =>
              '${mm.group(1)}${mm.group(2)}:'
              'perspective($parentPerspective) ',
        );
        final injected =
            '$withPerspective;hutatsu-parent-perspective:'
            '$parentPerspective';
        final quote = injected.contains('"') ? "'" : '"';
        tagText = tagText.replaceRange(styleMatch.start,
            styleMatch.end, 'style=$quote$injected$quote');
      }
    }
    out.write(tagText);
    if (m.group(4) != '/' && !voidTags.contains(name)) {
      stack.add((tag: name, perspective: ownPerspective));
    }
  }
  out.write(doc.substring(last));
  return out.toString();
}

String _normalizeStyleValues(String doc) {
  doc = _injectParentPerspective(doc);
  return doc.replaceAllMapped(
    RegExp(r'''style\s*=\s*("[^"]*"|'[^']*'|[^\s>]+)''',
        caseSensitive: false),
    (m) {
      final raw = m.group(1)!;
      final quoted = raw.startsWith('"') || raw.startsWith("'");
      final quote = quoted ? raw[0] : '';
      var value = quoted ? raw.substring(1, raw.length - 1) : raw;
      // Jarum review51 #1: browser men-decode entitas HTML
      // di atribut sebelum CSS (display&#58;none), jadi
      // gate juga — entitas numerik/hex + &colon; saja;
      // kutip hasil decode jadi spasi agar tak memecah
      // atribut. Double-encoded (&amp;#58;) tidak cocok
      // pola ini dan tetap literal, sama seperti browser.
      value = value.replaceAllMapped(
        RegExp(r'&#(\d+);|&#[xX]([0-9a-fA-F]+);|&colon;'),
        (e) {
          if (e.group(0) == '&colon;') return ':';
          final code = e.group(1) != null
              ? int.parse(e.group(1)!)
              : int.parse(e.group(2)!, radix: 16);
          if (code > 0x10FFFF) return e.group(0)!;
          if (code == 34 || code == 39) return ' ';
          return String.fromCharCode(code);
        },
      );
      // Siklus70 jarum70: string tak tertutup menelan sisa
      // nilai di browser — deklarasi yang memuatnya dibuang
      // utuh, deklarasi sebelumnya berdiri. Dipotong sebelum
      // decode escape agar kutip ter-escape (\') tetap di
      // dalam string, bukan penutup.
      {
        String? openQuote;
        var declStart = 0;
        var quoteDeclStart = 0;
        for (var i = 0; i < value.length; i++) {
          final c = value[i];
          if (c == r'\') {
            i++;
            continue;
          }
          if (openQuote != null) {
            if (c == openQuote) openQuote = null;
          } else if (c == "'" || c == '"') {
            openQuote = c;
            quoteDeclStart = declStart;
          } else if (c == ';') {
            declStart = i + 1;
          }
        }
        if (openQuote != null) {
          value = value.substring(0, quoteDeclStart);
        }
      }
      value = _decodeStyleEscapes(value);
      // Jarum review58 #1: komentar CSS pemisah token —
      // diganti spasi, bukan dihapus (transparent/*x*/100%
      // adalah dua token, bukan ident transparent100%).
      value = value.replaceAll(
          RegExp(r'/\*.*?\*/', dotAll: true), ' ');
      value = value.replaceAll('/*', '');
      value = _resolveStyleIndirection(value);
      // Siklus66: properti transform individual (scale/
      // rotate/translate) + zoom menyembunyikan sama
      // seperti transform/opacity — deklarasi penurun
      // dinormalisasi jadi opacity:0 agar regex _visible
      // yang sama menilai; duplikat fail-closed seperti
      // display ganda. Rotasi dalam bidang (rotate:90deg)
      // dan nilai non-nol tetap terlihat.
      const zero = r'[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?%?';
      // Siklus67: bentuk composite/cascade properti yang
      // sama — fungsi transform penurun bukan pertama dalam
      // daftar, rotate sumbu vektor (z nol, sudut tegak),
      // scale/translate 3 nilai (x/y nol/negatif besar,
      // z saja tetap terlihat), font shorthand ukuran nol,
      // margin shorthand atas/kiri negatif besar (bawah/
      // kanan saja tetap terlihat), max-*-size logis nol.
      const bigNeg = r'-[1-9]\d{2,}(?:px|em|rem|%)';
      // Siklus68: nyaris-nol <=0,01 (atau <=1%) fail-closed
      // dinyatakan — scale/zoom/opacity 0,001 tak terbaca;
      // 0,02 terlihat dipin, cermin -1 terlihat dipin.
      const tiny = r'[+-]?(?:0+(?:\.0*)?|0\.00\d*|'
          r'0\.01(?:0*)?|\.00\d*|\.01(?:0*)?|'
          r'(?:0+(?:\.\d*)?|1(?:\.0*)?)%)(?:e[+-]?\d+)?';
      const upright = r'(?:[+-]?(?:90|270)(?:\.0*)?deg'
          r'|[+-]?0\.25turn|[+-]?(?:100|300)(?:\.0*)?grad)';
      for (final template in const <String>[
        r'scale\s*:\s*(?:TINY(?:\s+\S+){0,2}'
            r'|\S+\s+TINY(?:\s+\S+)?)',
        r'rotate\s*:\s*[xy]\s+UPRIGHT',
        r'rotate\s*:\s*(?:[+-]?(?:\d+(?:\.\d*)?|\.\d+)\s+){2}'
            r'[+-]?0+(?:\.0*)?\s+UPRIGHT',
        r'translate\s*:\s*(?:BIGNEG(?:\s+\S+){0,2}'
            r'|\S+\s+BIGNEG(?:\s+\S+)?)',
        r'zoom\s*:\s*TINY',
        r'opacity\s*:\s*TINY',
        r'transform\s*:[^;]*?(?:scale[xy]?\(\s*TINY\s*'
            r'(?:,[^)]*)?\)|scale\(\s*[^,)]+,\s*TINY\s*\)'
            r'|scale3d\(\s*(?:TINY|[^,)]+,\s*TINY)\s*,[^)]*\)'
            r'|matrix3d\(\s*ZERO(?:\s*,\s*ZERO){10}\s*'
            r'(?:,[^)]*)?\)'
            r'|rotate[xy]\(\s*UPRIGHT\s*\)'
            r'|translate[xy]?\(\s*BIGNEG\s*(?:,[^)]*)?\)'
            r'|translate\(\s*[^,)]+,\s*BIGNEG\s*\)'
            r'|matrix\(\s*ZERO\s*,\s*ZERO\s*,\s*ZERO\s*,'
            r'\s*ZERO\s*(?:,[^)]*)?\))[^;]*',
        r'font\s*:\s*(?:\S+\s+)*?ZERO(?:px|em|rem|pt|%)?'
            r'(?:\s*/\s*\S+)?\s+\S[^;]*',
        r'margin\s*:\s*(?:BIGNEG(?:\s+\S+){0,3}'
            r'|\S+\s+BIGNEG(?:\s+\S+)?'
            r'|\S+\s+\S+\s+\S+\s+BIGNEG)',
        r'max-(?:block|inline)-size\s*:\s*(?:ZERO'
            r'(?:px|em|rem|pt|%)?|1(?:\.0*)?px|0\.\d+px)',
      ]) {
        final expanded = template
            .replaceAll('BIGNEG', bigNeg)
            .replaceAll('UPRIGHT', upright)
            .replaceAll('TINY', tiny);
        final pattern = expanded.replaceAll('ZERO', zero);
        value = value.replaceAllMapped(
          RegExp(
            '(^|;)\\s*$pattern\\s*(?:!\\s*important)?\\s*(?=;|\$)',
            caseSensitive: false,
          ),
          (m) => '${m.group(1)}opacity:0',
        );
      }
      return 'style=$quote$value$quote';
    },
  );
}

String _visible(String doc) {
  var visible =
      _normalizeStyleValues(doc)
          .replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '');
  // Komentar tak tertutup menelan sisa dokumen.
  visible = visible.replaceAll(RegExp(r'<!--.*', dotAll: true), '');
  // Pagar kode berpasangan, lalu pagar tak tertutup sampai akhir.
  visible = visible.replaceAll(RegExp(r'```.*?```', dotAll: true), '');
  visible = visible.replaceAll(RegExp(r'~~~.*?~~~', dotAll: true), '');
  visible = visible.replaceAll(RegExp(r'(```|~~~).*', dotAll: true), '');
  // Blok kode indentasi 4 spasi/tab bukan prosa terlihat
  // (jarum review43 #1).
  visible = visible.replaceAll(
      RegExp(r'^(?: {4}|\t).*$', multiLine: true), '');
  // Details tertutup hanya terlihat sesudah klik.
  visible = visible.replaceAll(
      RegExp(r'<details(?![^>]*\bopen\b)[^>]*>.*?</details>',
          dotAll: true, caseSensitive: false),
      '');
  // Elemen hidden (tag apa pun, termasuk hidden="") dan
  // display:none/visibility:hidden tidak dirender sama sekali
  // (jarum review43 #1). Properti harus di awal nilai style
  // atau sesudah ';' dan nilai harus berakhir ';'/kutip/
  // spasi/'!important' (jarum review48 #1): xdisplay:none,
  // --display:none, display:nonex bukan penyembunyian.
  // Jarum review49 #1: pemisah token boleh whitespace atau
  // komentar CSS, visibility:collapse dan
  // content-visibility:hidden juga menyembunyikan; duplikat
  // display:none;display:block tetap dibuang (fail-closed,
  // bukan last-wins browser).
  // Jarum review50 #1: nilai style dinormalisasi dulu
  // (escape CSS + komentar, lihat _normalizeStyleValues)
  // dan properti sembunyi lain ikut dibuang: opacity:0,
  // font-size:0, color:transparent, clip-path inset>=50%,
  // transform scale(0), posisi off-screen. Nilai terlihat
  // sekelas (opacity:0.5, scale(0.5), inset(10%)) tetap
  // sah terlihat — terminator nilai menjaga batasnya.
  // Jarum review51 #1: varian nol (.0/0e0/0%), alpha nol
  // (rgba/#0000/text-fill), geometri nol, matrix nol,
  // translate/text-indent/margin negatif besar, dan
  // indireksi var/calc/entity (normalisasi di atas).
  // Jarum review52 #1: filter:opacity(0), rotateX/Y
  // 90deg, color-mix 0%, geometri 1px/sub-px + overflow,
  // max- 1px, inset negatif, translate argumen kedua,
  // matrix3d/scale3d nol, polygon nol; calc geometri
  // tak teresolusi fail-closed di normalisasi.
  visible = visible.replaceAll(
      RegExp(
          r'<(\w+)[^>]*\shidden(?:\s*=\s*(?:"[^"]*"|' "'[^']*'" r'|[^\s>]+))?(?=[\s>/])[^>]*>.*?</\1>',
          dotAll: true, caseSensitive: false),
      '');
  visible = visible.replaceAll(
      RegExp(
          r'<(\w+)[^>]*\sstyle\s*=\s*(?:"(?:[^"]*?;)?\s*(?:display(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*none|visibility(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*(?:hidden|collapse)|content-visibility(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*hidden|opacity(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?%?|font-size(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?(?:px|em|rem|pt|%)?|(?:color|-webkit-text-fill-color)(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*(?:transparent|(?:rgba|hsla)\([^)]*,\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*%?\)|(?:rgb|hsl)\([^)]*/\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*%?\)|#[0-9a-fA-F]{3}0|#[0-9a-fA-F]{6}00|color-mix\([^)]*?(?<![0-9.])[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?%\s*,\s*transparent\s*\)|color-mix\([^)]*?transparent\s*,\s*[^)]*?(?<![0-9.])[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?%\s*\))|clip-path(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*(?:inset\(\s*(?:5[0-9]|[6-9][0-9]|100)(?:\.\d+)?%[^)]*\)|circle\(\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*%?(?:\s+at[^)]*)?\)|ellipse\(\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?[^)]*\)|polygon\(\s*(?:[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?%?\s+[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?%?\s*,\s*)+[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?%?\s+[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?%?\s*\))|clip(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*rect\(\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?(?:px|em|rem|%)?(?:[\s,]+[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?(?:px|em|rem|%)?){3}\s*\)|transform(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*(?:scale[xy]?\(\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*(?:,[^)]*)?\)|scale\(\s*[^,)]+,\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*\)|matrix\(\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*,\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*,\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*,\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*(?:,[^)]*)?\)|translate[xy]?\(\s*-[1-9]\d{2,}(?:px|em|rem|%)\s*(?:,[^)]*)?\)|translate\(\s*[^,)]+,\s*-[1-9]\d{2,}(?:px|em|rem|%)\s*\)|rotate[xy]\(\s*[+-]?(?:90|270)(?:\.0*)?deg\s*\)|rotate[xy]\(\s*[+-]?0\.25turn\s*\)|scale3d\(\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*,[^)]*\)|scale3d\(\s*[^,)]+,\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*(?:,[^)]*)?\)|matrix3d\(\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?(?:\s*,\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?){10}\s*(?:,[^)]*)?\))|filter(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*(?:[^;]*?\b)?opacity\(\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?%?\s*\)|max-(?:height|width)(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*(?:[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?(?:px|em|rem|pt|%)?|1(?:\.0*)?px|0\.\d+px)|(?:text-indent|margin(?:-left|-top)?)(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*-[1-9]\d{2,}(?:px|em|rem|%))(?:(?:\s|/\*.*?\*/)*!(?:\s|/\*.*?\*/)*important)?(?:\s*;[^"]*)?\s*"|' r"'(?:[^']*?;)?\s*(?:display(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*none|visibility(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*(?:hidden|collapse)|content-visibility(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*hidden|opacity(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?%?|font-size(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?(?:px|em|rem|pt|%)?|(?:color|-webkit-text-fill-color)(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*(?:transparent|(?:rgba|hsla)\([^)]*,\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*%?\)|(?:rgb|hsl)\([^)]*/\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*%?\)|#[0-9a-fA-F]{3}0|#[0-9a-fA-F]{6}00|color-mix\([^)]*?(?<![0-9.])[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?%\s*,\s*transparent\s*\)|color-mix\([^)]*?transparent\s*,\s*[^)]*?(?<![0-9.])[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?%\s*\))|clip-path(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*(?:inset\(\s*(?:5[0-9]|[6-9][0-9]|100)(?:\.\d+)?%[^)]*\)|circle\(\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*%?(?:\s+at[^)]*)?\)|ellipse\(\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?[^)]*\)|polygon\(\s*(?:[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?%?\s+[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?%?\s*,\s*)+[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?%?\s+[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?%?\s*\))|clip(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*rect\(\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?(?:px|em|rem|%)?(?:[\s,]+[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?(?:px|em|rem|%)?){3}\s*\)|transform(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*(?:scale[xy]?\(\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*(?:,[^)]*)?\)|scale\(\s*[^,)]+,\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*\)|matrix\(\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*,\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*,\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*,\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*(?:,[^)]*)?\)|translate[xy]?\(\s*-[1-9]\d{2,}(?:px|em|rem|%)\s*(?:,[^)]*)?\)|translate\(\s*[^,)]+,\s*-[1-9]\d{2,}(?:px|em|rem|%)\s*\)|rotate[xy]\(\s*[+-]?(?:90|270)(?:\.0*)?deg\s*\)|rotate[xy]\(\s*[+-]?0\.25turn\s*\)|scale3d\(\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*,[^)]*\)|scale3d\(\s*[^,)]+,\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*(?:,[^)]*)?\)|matrix3d\(\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?(?:\s*,\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?){10}\s*(?:,[^)]*)?\))|filter(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*(?:[^;]*?\b)?opacity\(\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?%?\s*\)|max-(?:height|width)(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*(?:[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?(?:px|em|rem|pt|%)?|1(?:\.0*)?px|0\.\d+px)|(?:text-indent|margin(?:-left|-top)?)(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*-[1-9]\d{2,}(?:px|em|rem|%))(?:(?:\s|/\*.*?\*/)*!(?:\s|/\*.*?\*/)*important)?(?:\s*;[^']*)?\s*'" r'|(?:[^\s>]*;)?(?:display(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*none|visibility(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*(?:hidden|collapse)|content-visibility(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*hidden|opacity(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?%?|font-size(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?(?:px|em|rem|pt|%)?|(?:color|-webkit-text-fill-color)(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*(?:transparent|(?:rgba|hsla)\([^)]*,\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*%?\)|(?:rgb|hsl)\([^)]*/\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*%?\)|#[0-9a-fA-F]{3}0|#[0-9a-fA-F]{6}00|color-mix\([^)]*?(?<![0-9.])[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?%\s*,\s*transparent\s*\)|color-mix\([^)]*?transparent\s*,\s*[^)]*?(?<![0-9.])[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?%\s*\))|clip-path(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*(?:inset\(\s*(?:5[0-9]|[6-9][0-9]|100)(?:\.\d+)?%[^)]*\)|circle\(\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*%?(?:\s+at[^)]*)?\)|ellipse\(\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?[^)]*\)|polygon\(\s*(?:[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?%?\s+[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?%?\s*,\s*)+[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?%?\s+[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?%?\s*\))|clip(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*rect\(\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?(?:px|em|rem|%)?(?:[\s,]+[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?(?:px|em|rem|%)?){3}\s*\)|transform(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*(?:scale[xy]?\(\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*(?:,[^)]*)?\)|scale\(\s*[^,)]+,\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*\)|matrix\(\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*,\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*,\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*,\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*(?:,[^)]*)?\)|translate[xy]?\(\s*-[1-9]\d{2,}(?:px|em|rem|%)\s*(?:,[^)]*)?\)|translate\(\s*[^,)]+,\s*-[1-9]\d{2,}(?:px|em|rem|%)\s*\)|rotate[xy]\(\s*[+-]?(?:90|270)(?:\.0*)?deg\s*\)|rotate[xy]\(\s*[+-]?0\.25turn\s*\)|scale3d\(\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*,[^)]*\)|scale3d\(\s*[^,)]+,\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?\s*(?:,[^)]*)?\)|matrix3d\(\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?(?:\s*,\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?){10}\s*(?:,[^)]*)?\))|filter(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*(?:[^;]*?\b)?opacity\(\s*[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?%?\s*\)|max-(?:height|width)(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*(?:[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?(?:px|em|rem|pt|%)?|1(?:\.0*)?px|0\.\d+px)|(?:text-indent|margin(?:-left|-top)?)(?:\s|/\*.*?\*/)*:(?:\s|/\*.*?\*/)*-[1-9]\d{2,}(?:px|em|rem|%))(?:(?:/\*.*?\*/)*!(?:/\*.*?\*/)*important)?(?:;|(?=[\s>/])))[^>]*>.*?</\1>',
          dotAll: true, caseSensitive: false),
      '');
  // Posisi off-screen (jarum review50 #1): position
  // absolute/fixed digabung left/top negatif >=3 digit
  // dalam satu nilai style berkutip, urutan deklarasi
  // bebas. left/top negatif tanpa position tidak
  // menyembunyikan apa pun di layout statis.
  visible = visible.replaceAll(
      RegExp(
          r'<(\w+)[^>]*\sstyle\s*=\s*(?:"[^"]*(?:position\s*:\s*(?:absolute|fixed)\s*;[^"]*?(?:left|top|right|bottom|inset)\s*:\s*-(?:\d{3,}(?:px|em|rem)|[1-9]\d{2,}%)|(?:left|top|right|bottom|inset)\s*:\s*-(?:\d{3,}(?:px|em|rem)|[1-9]\d{2,}%)\s*;[^"]*?position\s*:\s*(?:absolute|fixed))[^"]*"|' r"'[^']*(?:position\s*:\s*(?:absolute|fixed)\s*;[^']*?(?:left|top|right|bottom|inset)\s*:\s*-(?:\d{3,}(?:px|em|rem)|[1-9]\d{2,}%)|(?:left|top|right|bottom|inset)\s*:\s*-(?:\d{3,}(?:px|em|rem)|[1-9]\d{2,}%)\s*;[^']*?position\s*:\s*(?:absolute|fixed))[^']*'" r')[^>]*>.*?</\1>',
          dotAll: true, caseSensitive: false),
      '');
  // Geometri nol + overflow hidden (jarum review51 #1):
  // width/height nol digabung overflow:hidden urutan
  // bebas dalam satu nilai style berkutip. Tanpa overflow
  // isi meluber terlihat, jadi kombinasi saja yang
  // dibuang; max-width/max-height nol dibuang sendiri di
  // regex utama (fail-closed).
  visible = visible.replaceAll(
      RegExp(
          r'<(\w+)[^>]*\sstyle\s*=\s*(?:"[^"]*(?:(?:width|height)\s*:\s*(?:[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?(?:px|em|rem|pt|%)?|1(?:\.0*)?px|0\.\d+px)\s*;[^"]*?overflow(?:-x|-y)?\s*:\s*hidden|overflow(?:-x|-y)?\s*:\s*hidden\s*;[^"]*?(?:width|height)\s*:\s*(?:[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?(?:px|em|rem|pt|%)?|1(?:\.0*)?px|0\.\d+px))[^"]*"|' r"'[^']*(?:(?:width|height)\s*:\s*(?:[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?(?:px|em|rem|pt|%)?|1(?:\.0*)?px|0\.\d+px)\s*;[^']*?overflow(?:-x|-y)?\s*:\s*hidden|overflow(?:-x|-y)?\s*:\s*hidden\s*;[^']*?(?:width|height)\s*:\s*(?:[+-]?(?:0+(?:\.0*)?|\.0+)(?:e[+-]?\d+)?(?:px|em|rem|pt|%)?|1(?:\.0*)?px|0\.\d+px))[^']*'" r')[^>]*>.*?</\1>',
          dotAll: true, caseSensitive: false),
      '');
  // Template tidak dirender; aria-hidden/class-hidden disembunyikan
  // dari pembaca/teknologi bantu — label di dalamnya tidak terhitung
  // (jarum review44 #1; arah ketat, dokumen nyata tetap lolos).
  visible = visible.replaceAll(
      RegExp(r'<template\b[^>]*>.*?</template>',
          dotAll: true, caseSensitive: false),
      '');
  visible = visible.replaceAll(
      RegExp(
          r'<(\w+)[^>]*\saria-hidden\s*=\s*(?:"true"|' "'true'" r'|true(?=[\s>/]))[^>]*>.*?</\1>',
          dotAll: true, caseSensitive: false),
      '');
  visible = visible.replaceAll(
      RegExp(
          r'<(\w+)[^>]*\sclass\s*=\s*(?:"[^"]*\bhidden\b[^"]*"|' "'[^']*\bhidden\b[^']*'" r'|hidden(?=[\s>/]))[^>]*>.*?</\1>',
          dotAll: true, caseSensitive: false),
      '');
  return _decodeEntities(visible);
}

String _section(String doc, String start, String end) {
  final visible = _visible(doc);
  final from = visible.indexOf(start);
  final to = visible.indexOf(end, from + start.length);
  expect(from, isNonNegative, reason: 'section hilang: $start');
  expect(to, isNonNegative, reason: 'section hilang: $end');
  return visible.substring(from, to);
}

/// Front matter terlihat: sebelum section `## ` pertama, komentar
/// HTML tidak dihitung (label prerelease wajib terlihat di muka).
String _frontMatter(String doc) {
  final visible = _visible(doc);
  return visible.substring(0, visible.indexOf('\n## '));
}

/// Pola klaim basi yang dilarang kembali. Daftar ini dibekukan oleh
/// test per pola di bawah: menghapus/melemahkan satu pola membuat
/// gate merah (jarum review41 RB2->RB3 #2, mutation-check per pola).
/// Pemetaan permukaan (jarum review42 #2): _ageGateBannedReadme ->
/// README; _ay12BannedDocs -> README + SECURITY; _ay12BannedReadme
/// -> README; _ay12BannedSecurity -> SECURITY. SUPPORT/PRIVACY
/// dicek terpisah di test gate umur dengan detektor yang sama.
const List<String> _ageGateBannedReadme = <String>[
  '18+ toggle',
  'parental',
  'filtered out of the suggestions',
  'Emuly',
  'zang' 'etsu',
  'spy' 'ou',
  'krish' 'na',
];

const List<String> _ay12BannedDocs = <String>[
  'ships no sources',
  'Sources are added by you',
];

const List<String> _ay12BannedReadme = <String>[
  'github/v/release',
  'github/downloads',
  '/releases/latest',
  'img.shields.io/badge/iOS',
  'img.shields.io/badge/tvOS',
  'on Android, TV and iOS',
  'never enabled without your say-so',
  'nothing is installed or activated behind your back',
];

const List<String> _ay12BannedSecurity = <String>[
  '(Android / TV / iOS)',
  'Android/iOS native code',
];

/// Pola banned yang benar-benar muncul di [doc] (kosong = bersih).
/// Selalu tak peka kapitalisasi dan spasi diringkas: varian awal
/// kalimat atau frasa terbungkus baris tidak mengelabui gate
/// (jarum review42 #2).
List<String> _bannedHits(String doc, List<String> banned) {
  // Normalisasi kedua sisi: kapital, entitas, zero-width dibuang,
  // dan hubung/underscore dilipat jadi spasi — varian
  // '18+-toggle'/'ships_no_sources'/'x&#32;y' tetap terdeteksi
  // (jarum review42 #2 + review43 #4). Tanda baca lain TIDAK
  // dilipat: melipat semua non-alfanumerik terbukti false-positive
  // ('(Android / TV / iOS)' -> 'android tv ios' menabrak teks
  // SECURITY yang sah) — batas detektor disengaja.
  String normalize(String s) => _decodeEntities(s)
      .toLowerCase()
      .replaceAll(
          RegExp(
              '[\u200b-\u200f\u202a-\u202e\u2066-\u2069\u061c\u00ad\ufeff]'),
          '')
      .replaceAll(RegExp(r'[-_\u2010-\u2015]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final haystack = normalize(doc);
  return <String>[
    for (final pattern in banned)
      if (haystack.contains(normalize(pattern))) pattern,
  ];
}

/// Angka test yang boleh diklaim README: hitungan lulus suite penuh
/// nyata terakhir, bukan perkiraan. Provenans: suite penuh di mesin
/// berat 20 Des 2026 pada vc23831 berakhir +14646 ~3 -1 (satu gagal
/// ratchet god-file yang sudah diketahui, bukan dihitung lulus).
/// Perbarui pin ini HANYA dari laporan suite penuh baru, bersama
/// angka README dalam commit yang sama.
const int _pinnedTestCount = 14646;

/// Baris statistik Overview: empat angka tebal sebaris dengan urutan
/// test, bahasa, saran satu-ketuk, direktori Stremio.
List<int> _statRow(String readme) {
  final match = RegExp(
          r'\|\s*\*\*([\d,]+)\*\*\s*\|\s*\*\*(\d+)\*\*\s*\|\s*\*\*(\d+)\*\*\s*\|\s*\*\*(\d+)\*\*')
      .firstMatch(readme);
  if (match == null) return const <int>[];
  return <int>[
    for (var i = 1; i <= 4; i++)
      int.parse(match.group(i)!.replaceAll(',', '')),
  ];
}

/// Semua kemunculan pola klaim [pattern] (satu grup angka).
List<int> _claims(String readme, String pattern) => RegExp(pattern)
    .allMatches(readme)
    .map((m) => int.parse(m.group(1)!.replaceAll(',', '')))
    .toList();

/// Nama tampilan README untuk tiap format saran di kode. Format
/// baru di enum wajib ditambah di sini DAN di tabel README.
const Map<SuggestedRepoFormat, String> _ecosystemNames =
    <SuggestedRepoFormat, String>{
  SuggestedRepoFormat.hutatsu: 'Hutatsu sources',
  SuggestedRepoFormat.mangayomi: 'Mangayomi',
  SuggestedRepoFormat.aniyomi: 'Aniyomi',
  SuggestedRepoFormat.mihon: 'Mihon',
  SuggestedRepoFormat.lnreader: 'LNReader',
  SuggestedRepoFormat.cloudstream: 'CloudStream',
  SuggestedRepoFormat.stremio: 'Stremio',
  SuggestedRepoFormat.nuvio: 'Nuvio',
  SuggestedRepoFormat.seanime: 'SeAnime',
  SuggestedRepoFormat.tsundoku: 'Tsundoku',
  SuggestedRepoFormat.ireader: 'IReader',
  SuggestedRepoFormat.kotatsu: 'Kotatsu',
  SuggestedRepoFormat.shosetsu: 'Shosetsu',
  SuggestedRepoFormat.hayase: 'Hayase',
  SuggestedRepoFormat.echo: 'Echo',
};

void main() {
  group('README claims match the code (P2 drift gate)', () {
    test('one-tap suggestion count equals kSuggestedRepos length', () {
      final readme = _readme();
      final claims = _claims(readme, r'\*\*(\d+) curated one-tap suggestions\*\*');
      expect(claims, hasLength(1),
          reason: 'klaim saran satu-ketuk harus ada tepat satu di prosa');
      expect(claims.single, kSuggestedRepos.length);
      // Tabel statistik di Overview memuat angka yang sama.
      expect(_statRow(readme), hasLength(4));
      expect(_statRow(readme)[2], kSuggestedRepos.length,
          reason: 'angka tabel statistik harus sama dengan kode');
    });

    test('interface language count equals ARB file count', () {
      final arbCount = Directory('lib/l10n')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.arb'))
          .length;
      final claims = _claims(_readme(), r'\*\*(\d+) interface languages\*\*');
      expect(claims, isNotEmpty);
      for (final claim in claims) {
        expect(claim, arbCount);
      }
      expect(_statRow(_readme())[1], arbCount);
    });

    test('Stremio directory count equals bundled JSON entries', () {
      final decoded =
          jsonDecode(File('assets/stremio_directory.json').readAsStringSync());
      expect(decoded, isA<List<dynamic>>());
      final entries = (decoded as List<dynamic>).length;
      final claims = _claims(_readme(), r'\*\*(\d+) add-ons\*\*');
      expect(claims, hasLength(1));
      expect(claims.single, entries);
      expect(_statRow(_readme())[3], entries);
    });

    test('every suggested format is named in the ecosystem table', () {
      final readme = _readme();
      final formatsInCode = kSuggestedRepos.map((r) => r.format).toSet();
      for (final format in formatsInCode) {
        final name = _ecosystemNames[format];
        expect(name, isNotNull,
            reason: 'format $format belum punya nama tampilan di gate');
        expect(readme.contains(name!), isTrue,
            reason: 'ekosistem $name ada di kode tapi tidak di README');
      }
      // Enum tidak boleh tumbuh diam-diam tanpa baris README.
      expect(_ecosystemNames.keys.toSet(), SuggestedRepoFormat.values.toSet());
    });

    test('Dart SDK claim equals pubspec environment constraint', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      final sdk = RegExp(r'^\s*sdk:\s*(\S+)', multiLine: true)
          .firstMatch(pubspec)
          ?.group(1);
      expect(sdk, isNotNull);
      expect(_readme().contains('Dart `$sdk`'), isTrue,
          reason: 'klaim Dart di README harus sama dengan pubspec ($sdk)');
    });

    test('brand assets and project tree in README exist on disk', () {
      final readme = _readme();
      final assets = RegExp(r'(?:src|srcset)="(assets/[^"]+)"')
          .allMatches(readme)
          .map((m) => m.group(1)!)
          .toSet();
      expect(assets, isNotEmpty);
      for (final asset in assets) {
        expect(File(asset).existsSync(), isTrue,
            reason: 'aset README hilang dari disk: $asset');
      }
      for (final dir in const <String>[
        'lib',
        'android',
        'ios',
        'tvos',
        'assets',
        'supabase',
        'cloudflare',
        'test',
      ]) {
        expect(readme.contains('$dir/'), isTrue,
            reason: 'pohon proyek README tidak menyebut $dir/');
        expect(Directory(dir).existsSync(), isTrue,
            reason: 'direktori pohon proyek hilang: $dir');
      }
    });

    test('test count equals pinned real full-suite count', () {
      expect(_statRow(_readme()), hasLength(4));
      expect(_statRow(_readme())[0], _pinnedTestCount,
          reason:
              'angka test README harus sama dengan pin suite nyata '
              '$_pinnedTestCount; perbarui keduanya dari suite penuh baru');
    });

    test('build section warns debug signing and universal target', () {
      final readme = _readme();
      expect(
          readme.contains(
              'flutter build apk --release '
              '--target-platform android-arm,android-arm64,android-x64'),
          isTrue,
          reason: 'perintah build README wajib target universal');
      expect(readme.toLowerCase().contains('debug signing'), isTrue,
          reason: 'README wajib memperingatkan fallback debug signing');
      expect(readme.contains('key.properties'), isTrue);
    });

    test('no age-gate, Emuly or old-name claims in public docs', () {
      final readme = _readme();
      expect(_bannedHits(readme, _ageGateBannedReadme),
          isEmpty,
          reason: 'README tidak boleh memuat klaim basi gate umur');
      final support = File('docs/SUPPORT.md').readAsStringSync();
      expect(_bannedHits(support, const <String>['Emuly']), isEmpty,
          reason: 'SUPPORT tidak boleh menyebut Emuly');
      final privacy = File('docs/PRIVACY.md').readAsStringSync();
      expect(_bannedHits(privacy, const <String>['profil Anak']), isEmpty,
          reason: 'PRIVACY tidak boleh menyebut profil Anak');
    });

    test('adaptive palette license note points at the current path', () {
      final note =
          File('assets/licenses/adaptive_palette.txt').readAsStringSync();
      expect(note.contains('com/hutatsu/app/aniyomi/'), isTrue);
      expect(note.toLowerCase().contains('spy' 'ou'), isFalse);
      expect(
          Directory('android/app/src/main/kotlin/com/hutatsu/app/aniyomi')
              .existsSync(),
          isTrue,
          reason: 'path di catatan lisensi harus ada di disk');
      expect(File('assets/licenses/adaptive_palette.txt').existsSync(),
          isTrue);
    });

    test('AY12: prerelease, platform and built-in source claims honest',
        () {
      final readme = _readme();
      final security = File('SECURITY.md').readAsStringSync();
      // Sembilan sumber manga bawaan nyata (builtin_manga_seed.dart):
      // dokumen publik wajib mengakuinya, bukan "ships no sources".
      expect(builtinMangaSources, hasLength(9),
          reason: 'jumlah sumber manga bawaan berubah; perbarui '
              'README/SECURITY dan gate ini dalam commit yang sama');
      for (final doc in [readme, security]) {
        expect(doc.toLowerCase().contains('nine built-in manga'), isTrue,
            reason: 'dokumen publik wajib menyebut 9 sumber bawaan');
        expect(_bannedHits(doc, _ay12BannedDocs), isEmpty,
            reason: 'klaim basi AY12 tidak boleh kembali');
      }
      // Prerelease debug-signed bukan pengguna umum, dilabeli di muka:
      // label wajib ada di front matter (sebelum section pertama) DAN
      // di section Download, bukan hanya di suatu tempat di dokumen.
      final front = _frontMatter(readme);
      for (final required in const <String>[
        'Pre-release, not for general use',
        'debug-signed',
        'no stable release',
      ]) {
        expect(front.contains(required), isTrue,
            reason: 'front matter README wajib memuat label: $required');
      }
      final download = _section(readme, '## ⬇️ Download', '## 🔨 Build');
      for (final required in const <String>[
        'no stable release',
        'debug-signed pre-releases',
        'no downloadable assets',
      ]) {
        expect(download.contains(required), isTrue,
            reason: 'section Download wajib memuat: $required');
      }
      expect(readme.contains('ready in under a minute'), isFalse);
      // Satu-satunya rilis = prerelease nol aset: badge/link yang
      // menunjuk rilis stabil (mengecualikan prerelease) dilarang.
      // Larangan menarget pola badge/URL, bukan kata iOS/tvOS telanjang
      // (tabel platform jujur wajib menyebut keduanya).
      expect(_bannedHits(readme, _ay12BannedReadme), isEmpty,
          reason: 'klaim basi AY12 tidak boleh kembali ke README');
      // Ekosistem: saran satu-ketuk mati sampai diaktifkan pengguna,
      // TAPI 9 manga bawaan ter-seed aktif secara default — keduanya
      // wajib dinyatakan di section ekosistem itu sendiri.
      final ecosystem =
          _section(readme, '## 🧩 Extension Ecosystems', '## 📱 Platforms');
      expect(ecosystem.contains('stay off until you enable them'), isTrue,
          reason: 'saran satu-ketuk wajib dinyatakan mati secara default');
      expect(
          ecosystem
              .contains('nine built-in manga sources ship enabled by default'),
          isTrue,
          reason: '9 manga bawaan wajib dinyatakan aktif secara default');
      // Platform sesuai pipeline, di section Platforms sendiri:
      // iOS compile-check saja, tvOS probe, Windows tidak ada build.
      final platforms = _section(readme, '## 📱 Platforms', '## ⬇️ Download');
      expect(platforms.contains('no installable iOS build is published'),
          isTrue);
      expect(platforms.contains('no tvOS build is published'), isTrue);
      expect(platforms.contains('there is no Windows build'), isTrue);
      // SECURITY: iOS/tvOS in-development tanpa build terbit, bukan
      // platform rilis; pola lama tidak boleh kembali.
      expect(
          security.contains('iOS is in development with no published build'),
          isTrue);
      expect(security.contains('no published tvOS build'), isTrue);
      expect(_bannedHits(security, _ay12BannedSecurity), isEmpty,
          reason: 'pola platform lama tidak boleh kembali ke SECURITY');
    });

    test('AY12 gate: required label in HTML comment does not count', () {
      const doc = '## ⬇️ Download\n'
          '<!-- no stable release debug-signed pre-releases '
          'no downloadable assets -->\n'
          '## 🔨 Build\n';
      final download = _section(doc, '## ⬇️ Download', '## 🔨 Build');
      expect(download.contains('no stable release'), isFalse,
          reason: 'label wajib tidak boleh lolos lewat komentar HTML');
      expect(download.contains('debug-signed pre-releases'), isFalse);
      expect(download.contains('no downloadable assets'), isFalse);
    });

    test('AY12 gate: every banned pattern is detected on its own', () {
      // Daftar beku: pola yang dihapus dari konstanta menggagalkan
      // containsAll; pola yang salah ketik menggagalkan deteksi
      // sintetisnya. Assert pertama tidak lagi menutupi sisanya.
      expect(
          _ageGateBannedReadme,
          containsAll(<String>[
            '18+ toggle',
            'parental',
            'filtered out of the suggestions',
            'Emuly',
          ]));
      expect(_ay12BannedDocs,
          containsAll(<String>['ships no sources', 'Sources are added by you']));
      expect(
          _ay12BannedReadme,
          containsAll(<String>[
            'github/v/release',
            'github/downloads',
            '/releases/latest',
            'img.shields.io/badge/iOS',
            'img.shields.io/badge/tvOS',
            'on Android, TV and iOS',
            'never enabled without your say-so',
            'nothing is installed or activated behind your back',
          ]));
      expect(
          _ay12BannedSecurity,
          containsAll(
              <String>['(Android / TV / iOS)', 'Android/iOS native code']));
      for (final banned in _ageGateBannedReadme) {
        expect(
            _bannedHits('x ${banned.toUpperCase()} y', _ageGateBannedReadme),
            contains(banned),
            reason: 'pola gate umur wajib terdeteksi sendiri: $banned');
      }
      for (final list in [_ay12BannedDocs, _ay12BannedReadme, _ay12BannedSecurity]) {
        for (final banned in list) {
          expect(_bannedHits('x $banned y', list), contains(banned),
              reason: 'pola AY12 wajib terdeteksi sendiri: $banned');
        }
        expect(_bannedHits('dokumen bersih tanpa klaim basi', list), isEmpty);
      }
    });

    test('AY12 gate: label hidden from readers does not count', () {
      // Jarum review42 #1: komentar tak tertutup, elemen hidden,
      // details tertutup dan pagar kode bukan label terlihat.
      final hiddenFailures = <String>[];
      for (final hidden in const <String>[
        '<!-- no stable release',
        '<div hidden>no stable release</div>',
        '<section hidden>no stable release</section>',
        '<details><summary>x</summary>no stable release</details>',
        '```\nno stable release\n```',
        '~~~\nno stable release\n~~~',
        '```\nno stable release',
        // Jarum review43 #1: elemen lain ber-hidden, hidden="",
        // display:none, dan blok kode indentasi juga bukan label
        // yang terlihat pembaca.
        '<table hidden><tr><td>no stable release</td></tr></table>',
        '<ul hidden><li>no stable release</li></ul>',
        '<h2 hidden>no stable release</h2>',
        '<a hidden href="x">no stable release</a>',
        '<div hidden="">no stable release</div>',
        "<div hidden='hidden'>no stable release</div>",
        '<div style="display:none">no stable release</div>',
        "<span style='display: none;'>no stable release</span>",
        '<p style="visibility:hidden">no stable release</p>',
        'prosa\n\n    no stable release\n\nprosa',
        // Jarum review44 #1: kapital/ber-spasi/!important sudah
        // tertutup regex case-insensitive (dipin di sini);
        // template/aria-hidden/class-hidden dibuang _visible().
        '<div HIDDEN>no stable release</div>',
        '<div hidden = "hidden">no stable release</div>',
        '<div style="display : none !important">no stable release</div>',
        '<div style="DISPLAY:NONE">no stable release</div>',
        '<template>no stable release</template>',
        '<div aria-hidden="true">no stable release</div>',
        "<div aria-hidden='true'>no stable release</div>",
        '<div class="hidden">no stable release</div>',
        "<span class='x hidden y'>no stable release</span>",
        // Jarum review45 #1: tanpa kutip / kapital.
        '<div class=hidden>no stable release</div>',
        '<div class = hidden>no stable release</div>',
        '<div class="Hidden">no stable release</div>',
        '<div aria-hidden=true>no stable release</div>',
        '<div aria-hidden="TRUE">no stable release</div>',
        "<div aria-hidden='TRUE'>no stable release</div>",
        // Jarum review46 #1: varian tepi berikut. Yang sudah
        // tertutup dipin (hidden telanjang, style tanpa spasi
        // berkutip, aria spasi tanpa kutip, class tanpa kutip
        // diikuti atribut lain); lubang: bentuk self-closing
        // `/>` dan style tanpa kutip.
        '<div aria-hidden = true>no stable release</div>',
        '<div class=hidden id=x>no stable release</div>',
        '<div hidden/>no stable release</div>',
        '<div class=hidden/>no stable release</div>',
        '<div aria-hidden=true/>no stable release</div>',
        '<div style=display:none>no stable release</div>',
        '<div style=visibility:hidden>no stable release</div>',
        '<div style=display:none/>no stable release</div>',
        // Jarum review47 #1: spasi sekitar = tanpa kutip,
        // style tanpa kutip diikuti ;/atribut lain, kapital
        // tanpa kutip, hidden=hidden — semua tersembunyi.
        '<div style = display:none>no stable release</div>',
        '<div style=display:none;>no stable release</div>',
        '<div style=display:none id=x>no stable release</div>',
        '<div STYLE=DISPLAY:NONE>no stable release</div>',
        '<div CLASS=HIDDEN/>no stable release</div>',
        '<div hidden=hidden>no stable release</div>',
        // Multi-deklarasi tanpa kutip sekelas jarum47 #1.
        '<div style=display:none;color:red>no stable release</div>',
        '<div style=color:red;display:none>no stable release</div>',
        // Jarum review48 #1: !important tanpa kutip (termasuk
        // tengah multi-deklarasi) adalah CSS sah tersembunyi;
        // berkutip sudah tertutup, dipin juga.
        '<div style=display:none!important>no stable release</div>',
        '<div style=visibility:hidden!important>no stable release</div>',
        '<div style=color:red;display:none!important>no stable release</div>',
        '<div style=display:none!important;color:red>no stable release</div>',
        '<div style="display:none!important">no stable release</div>',
        "<div style='visibility:hidden !important'>no stable release</div>",
        // Jarum review49 #1 ejaan CSS: spasi sebelum !important,
        // !IMPORTANT kapital, spasi sebelum titik dua, tab/newline
        // di nilai, komentar CSS di antara token, duplikat dua
        // arah (fail-closed: display:none di mana pun membuang,
        // walau last-wins browser bisa menampilkannya lagi),
        // visibility:collapse, content-visibility:hidden.
        '<div style="display:none !important">no stable release</div>',
        '<div style="display:none !IMPORTANT">no stable release</div>',
        '<div style=DISPLAY:NONE!IMPORTANT>no stable release</div>',
        '<div style="display :none">no stable release</div>',
        '<div style="display:\tnone">no stable release</div>',
        '<div style="display:none\n!important">no stable release</div>',
        '<div style="display/**/:none">no stable release</div>',
        '<div style="display:/**/none">no stable release</div>',
        '<div style="display:none/**/!important">no stable release</div>',
        '<div style="visibility:collapse">no stable release</div>',
        '<div style=visibility:collapse>no stable release</div>',
        '<div style="content-visibility:hidden">no stable release</div>',
        '<div style=content-visibility:hidden>no stable release</div>',
        '<div style="display:none;display:block">no stable release</div>',
        '<div style="display:block;display:none">no stable release</div>',
        // Jarum review50 #1 tepi ejaan/sembunyi lanjutan:
        // komentar tak tertutup, komentar antara ! dan
        // important, escape CSS, properti sembunyi lain
        // (opacity/font-size/color/clip-path/transform/
        // posisi off-screen) — semua tersembunyi fail-closed.
        '<div style="display/*:none">no stable release</div>',
        '<div style="display:none!/**/important">no stable release</div>',
        '<div style="\\64 isplay:none">no stable release</div>',
        '<div style="display:\\6e one">no stable release</div>',
        '<div style="opacity:0">no stable release</div>',
        '<div style="opacity:0.0">no stable release</div>',
        '<div style=opacity:0>no stable release</div>',
        '<div style="font-size:0">no stable release</div>',
        '<div style="font-size:0px">no stable release</div>',
        '<div style="color:transparent">no stable release</div>',
        '<div style="clip-path:inset(50%)">no stable release</div>',
        '<div style="transform:scale(0)">no stable release</div>',
        '<div style="transform:scaleX(0)">no stable release</div>',
        '<div style="position:absolute;left:-9999px">'
            'no stable release</div>',
        '<div style="left:-9999px;position:fixed">'
            'no stable release</div>',
        // Jarum review51 #1 bentuk di luar enumerasi
        // siklus51: varian nol, alpha nol, geometri nol,
        // indireksi var/calc/entity, escape lanjutan.
        '<div style="opacity:0%">no stable release</div>',
        '<div style="opacity:.0">no stable release</div>',
        '<div style="opacity:0e0">no stable release</div>',
        '<div style="font-size:0em">no stable release</div>',
        '<div style="font-size:0rem">no stable release</div>',
        '<div style="font-size:0%">no stable release</div>',
        '<div style="font-size:0.0px">no stable release</div>',
        '<div style="transform:scale(0.0)">no stable release</div>',
        '<div style="transform:scale(0,1)">no stable release</div>',
        '<div style="transform:scale(1,0)">no stable release</div>',
        '<div style="transform:matrix(0,0,0,0,0,0)">'
            'no stable release</div>',
        '<div style="color:rgba(0,0,0,0)">no stable release</div>',
        '<div style="color:#0000">no stable release</div>',
        '<div style="color:#00000000">no stable release</div>',
        '<div style="-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="color:rgb(0 0 0 / 0)">no stable release</div>',
        '<div style="color:hsla(0,0%,0%,0%)">no stable release</div>',
        '<div style="width:0;height:0;overflow:hidden">'
            'no stable release</div>',
        '<div style="height:0;overflow:hidden">no stable release</div>',
        '<div style="max-height:0">no stable release</div>',
        '<div style="clip:rect(0,0,0,0)">no stable release</div>',
        '<div style="clip-path:circle(0)">no stable release</div>',
        '<div style="text-indent:-9999px">no stable release</div>',
        '<div style="margin-left:-9999px">no stable release</div>',
        '<div style="position:absolute;left:-1000px">'
            'no stable release</div>',
        '<div style="position:absolute;left:-100%">'
            'no stable release</div>',
        '<div style="transform:translateX(-9999px)">'
            'no stable release</div>',
        '<div style="transform:translateY(-9999px)">'
            'no stable release</div>',
        '<div style="--o:0;opacity:var(--o)">no stable release</div>',
        '<div style="--d:none;display:var(--d)">no stable release</div>',
        '<div style="opacity:calc(0)">no stable release</div>',
        '<div style="font-size:calc(0px)">no stable release</div>',
        '<div style="opacity:calc(1 - 1)">no stable release</div>',
        '<div style="display&#58;none">no stable release</div>',
        '<div style="opacity:var(--missing,0)">no stable release</div>',
        // var tak terdefinisi di properti sembunyi:
        // fail-closed (definisi bisa hidup di stylesheet
        // yang gate tidak lihat).
        '<div style="opacity:var(--missing)">no stable release</div>',
        '<div style="\\000064isplay:none">no stable release</div>',
        '<div style="opacity:\\30">no stable release</div>',
        '<div style="\\6f pacity:0">no stable release</div>',
        '<div style="OPACITY:0">no stable release</div>',
        '<div style="opacity:0;opacity:1">no stable release</div>',
        '<div style="opacity:1;opacity:0">no stable release</div>',
        '<div style="opacity:0!important">no stable release</div>',
        '<div style="color:transparent!important">'
            'no stable release</div>',
        // Jarum review52 #1 bentuk di luar enumerasi
        // siklus52. visibility:collapse/content-visibility
        // sudah dipin siklus49 (varian !important di sini);
        // lubang nyata: filter/rotate/color-mix/geometri
        // 1px/inset/translate argumen kedua/matrix3d/
        // polygon-nol/calc geometri tak teresolusi.
        '<div style="visibility:collapse!important">'
            'no stable release</div>',
        '<div style="content-visibility:hidden!important">'
            'no stable release</div>',
        '<div style="filter:opacity(0)">no stable release</div>',
        '<div style="filter:opacity(0%)">no stable release</div>',
        '<div style="filter:blur(2px) opacity(0)">'
            'no stable release</div>',
        '<div style="filter:opacity(0)!important">'
            'no stable release</div>',
        '<div style="filter/**/:/**/opacity(0)">'
            'no stable release</div>',
        '<div style="visibility/**/:/**/collapse">'
            'no stable release</div>',
        '<div style="transform:rotateX(90deg)">'
            'no stable release</div>',
        '<div style="transform:rotateY(90deg)">'
            'no stable release</div>',
        '<div style="transform:rotateX(-90deg)">'
            'no stable release</div>',
        '<div style="transform:rotateX(0.25turn)">'
            'no stable release</div>',
        '<div style="font-size:0;line-height:0">'
            'no stable release</div>',
        '<div style="color:color-mix(in srgb, red 0%, transparent)">'
            'no stable release</div>',
        '<div style="color:color-mix(in srgb, transparent, red 0%)">'
            'no stable release</div>',
        '<div style="-webkit-text-fill-color:'
            'color-mix(in srgb, red 0%, transparent)">'
            'no stable release</div>',
        '<div style="color:rgb(0 0 0/0%)">no stable release</div>',
        '<div style="-webkit-text-fill-color:rgba(0,0,0,0)">'
            'no stable release</div>',
        '<div style="-webkit-text-fill-color:#0000">'
            'no stable release</div>',
        '<div style="height:1px;overflow:hidden">'
            'no stable release</div>',
        '<div style="width:1px;overflow:hidden">'
            'no stable release</div>',
        '<div style="overflow:hidden;height:0.5px">'
            'no stable release</div>',
        '<div style="max-height:1px">no stable release</div>',
        '<div style="max-width:1px">no stable release</div>',
        '<div style="width:0;box-sizing:border-box;padding:0;'
            'overflow:hidden">no stable release</div>',
        '<div style="position:absolute;inset:-9999px">'
            'no stable release</div>',
        '<div style="inset:-9999px;position:fixed">'
            'no stable release</div>',
        '<div style="position:absolute;inset:-100%">'
            'no stable release</div>',
        '<div style="position:absolute;inset:var(--missing)">'
            'no stable release</div>',
        '<div style="filter:var(--missing)">no stable release</div>',
        '<div style="transform:translate(-9999px,-9999px)">'
            'no stable release</div>',
        '<div style="transform:translate(0,-9999px)">'
            'no stable release</div>',
        '<div style="opacity:var(--a,var(--b,0))">'
            'no stable release</div>',
        '<div style="--o:0 !important;opacity:var(--o)">'
            'no stable release</div>',
        '<div style="--o:0!important;opacity:var(--o)">'
            'no stable release</div>',
        '<div style="&#x64;isplay:none">no stable release</div>',
        '<div style="display&#x3a;none">no stable release</div>',
        '<div style="transform:'
            'matrix3d(0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1)">'
            'no stable release</div>',
        '<div style="transform:scale3d(0,1,1)">'
            'no stable release</div>',
        '<div style="transform:scale3d(1,0,1)">'
            'no stable release</div>',
        '<div style="clip-path:polygon(0 0, 0 0, 0 0)">'
            'no stable release</div>',
        '<div style="clip-path:polygon(0% 0%, 0% 0%, 0% 0%)">'
            'no stable release</div>',
        // calc tak teresolusi di geometri: fail-closed
        // (definisi/unit di luar atribut tak terlihat gate).
        '<div style="width:calc(1px - 1em);overflow:hidden">'
            'no stable release</div>',
        '<div style="height:calc(100% - 100px);overflow:hidden">'
            'no stable release</div>',
        // Jarum review53 #1 bentuk di luar enumerasi siklus53.
        // Sudah tertutup, kini dipin: rotate 270/-270deg,
        // hsl slash-0, color-mix 0.0%/00%/calc(0%), var tiga
        // tingkat, indireksi var/calc properti baru,
        // clip-path inset(50%), overflow-x/y terpisah,
        // !important+komentar antar-token.
        '<div style="transform:rotateX(270deg)">no stable release</div>',
        '<div style="transform:rotateX(-270deg)">no stable release</div>',
        '<div style="color:hsl(0 0% 0%/0)">no stable release</div>',
        '<div style="color:color-mix(in srgb, red 0.0%, transparent)">'
            'no stable release</div>',
        '<div style="color:color-mix(in srgb, red 00%, transparent)">'
            'no stable release</div>',
        '<div style="color:color-mix(in srgb, red calc(0%), transparent)">'
            'no stable release</div>',
        '<div style="opacity:var(--a,var(--b,var(--c,0)))">'
            'no stable release</div>',
        '<div style="filter:opacity(var(--x))">no stable release</div>',
        '<div style="filter:opacity(calc(0))">no stable release</div>',
        '<div style="transform:rotateX(var(--x))">no stable release</div>',
        '<div style="clip-path:inset(50%)">no stable release</div>',
        '<div style="width:1px;overflow-x:hidden">no stable release</div>',
        '<div style="height:1px;overflow-y:hidden">no stable release</div>',
        '<div style="height:1px;overflow-x:hidden">no stable release</div>',
        '<div style="filter:/*x*/opacity(0)/*x*/!important">'
            'no stable release</div>',
        '<div style="transform:/*x*/rotateX(90deg) !important">'
            'no stable release</div>',
        '<div style="color:/*x*/color-mix(in srgb, red 0%, transparent)'
            ' !important">no stable release</div>',
        // Lubang nyata siklus54: satuan sudut grad/rad,
        // rotate3d sumbu-x/y, translate3d z jauh (perspektif
        // induk tak terlihat gate, fail-closed), color-mix
        // dua transparan tanpa persen, alpha nol
        // hwb/lab/oklch/color(), overflow:clip, inset
        // empat-nilai, logical inset/margin, translate
        // vh/vw, mask gradien transparan, text-shadow
        // transparan tidak menyelamatkan color:transparent.
        '<div style="transform:rotateY(100grad)">no stable release</div>',
        '<div style="transform:rotateX(1.570796rad)">'
            'no stable release</div>',
        '<div style="transform:rotate3d(1,0,0,90deg)">'
            'no stable release</div>',
        '<div style="transform:rotate3d(0,1,0,0.25turn)">'
            'no stable release</div>',
        '<div style="transform:translate3d(0,0,-9999px)">'
            'no stable release</div>',
        '<div style="color:color-mix(in srgb, transparent, transparent)">'
            'no stable release</div>',
        '<div style="color:hwb(0 0% 0%/0)">no stable release</div>',
        '<div style="color:lab(0% 0 0/0)">no stable release</div>',
        '<div style="color:oklch(0% 0 0/0)">no stable release</div>',
        '<div style="color:color(srgb 0 0 0/0)">no stable release</div>',
        '<div style="height:1px;overflow:clip">no stable release</div>',
        '<div style="position:absolute;inset:0 0 0 -9999px">'
            'no stable release</div>',
        '<div style="position:absolute;inset-inline-start:-9999px">'
            'no stable release</div>',
        '<div style="position:absolute;inset-block-start:-9999px">'
            'no stable release</div>',
        '<div style="margin-inline-start:-9999px">no stable release</div>',
        '<div style="margin-block-start:-9999px">no stable release</div>',
        '<div style="transform:translate(0,-100vh)">'
            'no stable release</div>',
        '<div style="transform:translate(-100vw,0)">'
            'no stable release</div>',
        '<div style="mask:linear-gradient(transparent,transparent)">'
            'no stable release</div>',
        '<div style="mask-image:linear-gradient(transparent,transparent)">'
            'no stable release</div>',
        '<div style="-webkit-mask-image:'
            'linear-gradient(transparent,transparent)">'
            'no stable release</div>',
        '<div style="color:transparent;text-shadow:0 0 0 transparent">'
            'no stable release</div>',
        // Jarum review54 #1 kombinasi: rescue text-shadow/
        // background-clip siklus53 tidak memvalidasi offset/
        // blur/alpha, jadi kombinasi ini lolos terlihat.
        '<div style="color:transparent;text-shadow:-9999px 0 0 #000">'
            'no stable release</div>',
        '<div style="color:transparent;text-shadow:0 0 9999px #000">'
            'no stable release</div>',
        '<div style="color:transparent;text-shadow:0 0 0 rgba(0,0,0,0)">'
            'no stable release</div>',
        '<div style="color:transparent;text-shadow:0 0 0 #0000">'
            'no stable release</div>',
        '<div style="color:transparent;text-shadow:0 0 0 currentColor">'
            'no stable release</div>',
        '<div style="background:linear-gradient(rgba(0,0,0,0),'
            'rgba(0,0,0,0));background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background:linear-gradient(#0000,#00000000);'
            'background-clip:text;-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="transform:translateZ(-9999px)">'
            'no stable release</div>',
        '<div style="transform:translate3d(-100%,0,0)">'
            'no stable release</div>',
        '<div style="transform:translate3d(0,-100%,0)">'
            'no stable release</div>',
        '<div style="transform:rotateX(.25turn)">'
            'no stable release</div>',
        '<div style="mask-image:linear-gradient(rgba(0,0,0,0),'
            'rgba(0,0,0,0))">no stable release</div>',
        // Sudah tertutup, kini dipin (bukan lubang):
        // brightness(0) tidak menyelamatkan color:transparent,
        // sudut varian sintaks, alpha keluarga lain, geometri
        // fisik, color-mix ruang oklch dua transparan.
        '<div style="filter:brightness(0);color:transparent">'
            'no stable release</div>',
        '<div style="transform:rotateX(+90deg)">'
            'no stable release</div>',
        '<div style="transform:rotateX(90.0deg)">'
            'no stable release</div>',
        '<div style="transform:rotateX(calc(90deg))">'
            'no stable release</div>',
        '<div style="transform:rotateX(calc(0.25turn))">'
            'no stable release</div>',
        '<div style="transform:rotateX(45deg) rotateY(90deg)">'
            'no stable release</div>',
        '<div style="color:rgba(0,0,0,0)">no stable release</div>',
        '<div style="color:hsla(0,0%,0%,0)">no stable release</div>',
        '<div style="color:#0000">no stable release</div>',
        '<div style="color:#00000000">no stable release</div>',
        '<div style="-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="color:color-mix(in oklch, transparent, transparent)">'
            'no stable release</div>',
        '<div style="position:absolute;left:-9999px">'
            'no stable release</div>',
        '<div style="position:absolute;top:-9999px">'
            'no stable release</div>',
        '<div style="margin-left:-9999px">no stable release</div>',
        '<div style="margin-top:-9999px">no stable release</div>',
        '<div style="text-indent:-9999px">no stable release</div>',
        '<div style="clip-path:circle(0)">no stable release</div>',
        '<div style="clip-path:inset(50% 50% 50% 50%)">'
            'no stable release</div>',
        '<div style="font-size:0">no stable release</div>',
        '<div style="transform:translateX(-100%)">'
            'no stable release</div>',
        // Jarum review55 #1: var() rescue tak terdefinisi/
        // terdefinisi transparan tidak menyelamatkan; gradien
        // keluarga lain alpha-nol semua stop sama; rantai
        // filter opacity(0) di tengah chain; mask alpha-nol
        // >2 stop + posisi stop + keluarga lain (lubang:
        // regex lama persis dua stop); rotate mendekati
        // edge-on non-eksak (89,9deg sliver tak terbaca,
        // ambang fail-closed 1deg dinyatakan); blur filter
        // raksasa; fill transparent menang atas color opak;
        // fill currentColor mewarisi color transparent.
        '<div style="color:transparent;text-shadow:0 0 0 var(--x)">'
            'no stable release</div>',
        '<div style="--x:transparent;color:transparent;'
            'text-shadow:0 0 0 var(--x)">no stable release</div>',
        '<div style="background:linear-gradient(var(--x),var(--x));'
            'background-clip:text;-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="--x:transparent;'
            'background:linear-gradient(var(--x),var(--x));'
            'background-clip:text;-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background:var(--bg);background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background:repeating-linear-gradient('
            'transparent,transparent);background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background:radial-gradient(circle,'
            'transparent,transparent);background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background:conic-gradient('
            'transparent,transparent);background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background:linear-gradient(to right,'
            'transparent 0%,transparent 100%);background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="filter:brightness(0) opacity(0)">'
            'no stable release</div>',
        '<div style="filter:opacity(0) brightness(0)">'
            'no stable release</div>',
        '<div style="mask-image:linear-gradient(transparent,'
            'transparent,transparent)">no stable release</div>',
        '<div style="mask-image:linear-gradient(rgba(0,0,0,0) 0%,'
            '#0000 50%,transparent 100%)">no stable release</div>',
        '<div style="mask-image:repeating-radial-gradient('
            'transparent,transparent,transparent)">'
            'no stable release</div>',
        '<div style="-webkit-mask-image:conic-gradient('
            'transparent,transparent,transparent,transparent)">'
            'no stable release</div>',
        '<div style="transform:rotateX(89.9deg)">'
            'no stable release</div>',
        '<div style="transform:rotateY(90.5deg)">'
            'no stable release</div>',
        '<div style="transform:rotateX(269.5deg)">'
            'no stable release</div>',
        '<div style="filter:blur(9999px)">no stable release</div>',
        '<div style="color:red;-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="color:transparent;'
            '-webkit-text-fill-color:currentColor">'
            'no stable release</div>',
        '<div style="transform:translateZ(-100px)">'
            'no stable release</div>',
        // Jarum review56 #1a: hint gradien di luar daftar
        // kata kunci lama (interpolasi hue, ruang warna
        // lain) pada gradien alpha-nol semua stop tidak
        // boleh menyelamatkan teks transparan lewat aturan
        // kata-sisa=opak; mask ber-hint sama kelasnya.
        '<div style="background:linear-gradient(in oklch,'
            'transparent,transparent);background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background:linear-gradient(in oklab longer hue,'
            'transparent,transparent);background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background:linear-gradient(in hsl shorter hue,'
            'transparent,transparent);background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background:conic-gradient(from 45deg in oklch '
            'increasing hue,transparent,transparent);'
            'background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background:radial-gradient(ellipse closest-side '
            'at center,transparent,transparent);'
            'background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background:radial-gradient(circle at 50% 50%,'
            'transparent,transparent);background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="mask-image:linear-gradient(in oklch,'
            'transparent,transparent)">no stable release</div>',
        '<div style="mask-image:radial-gradient(circle at center,'
            'transparent,transparent)">no stable release</div>',
        '<div style="mask-image:conic-gradient(from 45deg,'
            'transparent,transparent,transparent)">'
            'no stable release</div>',
        // Jarum review56 #1b: mask var/url/-webkit-mask,
        // scale persen nol, skew edge-on, drop-shadow
        // bukan rescue, opacity persen nol, slash-alpha.
        '<div style="-webkit-mask:linear-gradient(transparent,'
            'transparent)">no stable release</div>',
        '<div style="-webkit-mask:var(--x)">no stable release</div>',
        '<div style="mask:var(--x)">no stable release</div>',
        '<div style="mask:url(#x)">no stable release</div>',
        '<div style="mask-image:url(#x)">no stable release</div>',
        '<div style="transform:scale(0%)">no stable release</div>',
        '<div style="transform:scaleX(0%)">no stable release</div>',
        '<div style="transform:skewX(90deg)">no stable release</div>',
        '<div style="transform:skewY(89.9deg)">'
            'no stable release</div>',
        '<div style="color:transparent;'
            'filter:drop-shadow(0 0 0 red)">no stable release</div>',
        '<div style="opacity:0%">no stable release</div>',
        '<div style="filter:opacity(0%)">no stable release</div>',
        '<div style="color:rgb(0 0 0 / 0)">no stable release</div>',
        '<div style="color:rgb(0 0 0/0%)">no stable release</div>',
        // Jarum review56 #1c/#1d: celah ambang rotate
        // 85-88,9deg + blur font kecil, brightness(0) di
        // atas latar gelap eksplisit (siluet hitam-hitam).
        '<div style="transform:rotateX(85deg)">'
            'no stable release</div>',
        '<div style="transform:rotateX(88.9deg)">'
            'no stable release</div>',
        '<div style="filter:blur(20px)">no stable release</div>',
        '<div style="filter:blur(5px)">no stable release</div>',
        '<div style="background:#000;filter:brightness(0)">'
            'no stable release</div>',
        '<div style="background-color:#111;filter:brightness(0)">'
            'no stable release</div>',
        // Jarum review57 #1a: warna alpha-nol sintaks modern
        // di luar slash-rgb + rescue clip latar sama.
        '<div style="color:oklch(0 0 0/0)">no stable release</div>',
        '<div style="color:color(display-p3 0 0 0/0)">'
            'no stable release</div>',
        '<div style="color:rgb(from red r g b/0)">'
            'no stable release</div>',
        '<div style="color:color-mix(in srgb,transparent 100%,'
            'red 0%)">no stable release</div>',
        '<div style="color:light-dark(transparent,transparent)">'
            'no stable release</div>',
        '<div style="background:linear-gradient(in oklch longer '
            'hue,var(--x,transparent),var(--y,transparent));'
            'background-clip:text;-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background:rgb(from red r g b/0);'
            'background-clip:text;-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background:color-mix(in srgb,transparent '
            '100%,red 0%);background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background:light-dark(transparent,transparent);'
            'background-clip:text;-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        // Jarum review57 #1b: transform degenerat lain +
        // translate/clip/font-size nol.
        '<div style="transform:matrix(0,0,0,0,0,0)">'
            'no stable release</div>',
        '<div style="transform:scale(0,1)">no stable release</div>',
        '<div style="transform:scale3d(0,0,1)">no stable release</div>',
        '<div style="transform:rotateY(85deg)">no stable release</div>',
        '<div style="transform:translate(-9999px)">'
            'no stable release</div>',
        '<div style="clip-path:inset(100%)">no stable release</div>',
        '<div style="font-size:0">no stable release</div>',
        // Jarum review57 #1c: mask lanjutan.
        '<div style="-webkit-mask-image:linear-gradient(transparent,'
            'transparent)">no stable release</div>',
        '<div style="mask:url(x) center/cover">no stable release</div>',
        '<div style="mask-image:linear-gradient(transparent,'
            'transparent),linear-gradient(transparent,transparent)">'
            'no stable release</div>',
        '<div style="mask-mode:luminance;mask-image:'
            'linear-gradient(black,black)">no stable release</div>',
        // Jarum review57 #1d: brightness/contrast latar
        // sintaks lain + nyaris hitam + var latar.
        '<div style="background:hsl(0 0% 0%);filter:brightness(0)">'
            'no stable release</div>',
        '<div style="background:navy;filter:brightness(0)">'
            'no stable release</div>',
        '<div style="background:maroon;filter:brightness(0)">'
            'no stable release</div>',
        '<div style="background:#000;filter:brightness(0.01)">'
            'no stable release</div>',
        '<div style="background:#808080;filter:contrast(0)">'
            'no stable release</div>',
        '<div style="background:var(--bg);filter:brightness(0)">'
            'no stable release</div>',
        // Jarum review58 #1: bersarang/mask-composite/
        // gradien gelap sintaks rgb/oklch + komentar pemisah.
        '<div style="color:color-mix(in srgb,rgb(0 0 0/0) 100%,'
            'red 0%)">no stable release</div>',
        '<div style="color:light-dark(rgb(0 0 0/0),'
            'hsl(0 0% 0%/0))">no stable release</div>',
        '<div style="color:color-mix(in srgb,var(--x,transparent) '
            '100%,red 0%)">no stable release</div>',
        '<div style="color:light-dark(color-mix(in srgb,transparent '
            '100%,red 0%),transparent)">no stable release</div>',
        '<div style="color:rgb(from var(--c,red) r g b/0)">'
            'no stable release</div>',
        '<div style="background:rgb(255 0 0/0%);background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="color:color-mix(in srgb,transparent/*x*/100%,'
            'red 0%)">no stable release</div>',
        '<div style="mask-composite:exclude;mask-image:'
            'linear-gradient(red,red),linear-gradient(red,red)">'
            'no stable release</div>',
        '<div style="mask-composite:intersect;mask-image:'
            'linear-gradient(transparent,transparent),'
            'linear-gradient(red,red)">no stable release</div>',
        '<div style="mask-image:linear-gradient(transparent,'
            'transparent),url(x)">no stable release</div>',
        '<div style="background:linear-gradient(rgb(0,0,0),'
            'rgb(0,0,0));filter:brightness(0)">'
            'no stable release</div>',
        '<div style="background:linear-gradient(oklch(0 0 0),'
            'oklch(0 0 0));filter:brightness(0)">'
            'no stable release</div>',
        '<div style="background:linear-gradient(#808080,#808080);'
            'filter:contrast(0)">no stable release</div>',
        '<div style="background:linear-gradient(color-mix(in srgb,'
            'transparent 100%,red 0%),red;background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        // Jarum review59 #1: bersarang lapis berikut.
        '<div style="color:color-mix(in srgb,color-mix(in srgb,'
            'transparent 100%,red 0%) 100%,blue 0%)">'
            'no stable release</div>',
        '<div style="color:light-dark(color-mix(in srgb,transparent '
            '100%,red 0%),color-mix(in srgb,blue 0%,transparent '
            '100%))">no stable release</div>',
        '<div style="color:rgb(from color-mix(in srgb,transparent '
            '100%,red 0%) r g b/0)">no stable release</div>',
        '<div style="background:rgb(from color-mix(in srgb,'
            'transparent 100%,red 0%) r g b/0);background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="color:rgb(from color-mix(in srgb,red 100%,'
            'transparent 0%) r g b/0)">no stable release</div>',
        '<div style="color:hsl(from light-dark(red,blue) h s l/0%)">'
            'no stable release</div>',
        '<div style="color:var(--a,var(--b,transparent))">'
            'no stable release</div>',
        '<div style="color:color-mix(in srgb,var(--a,var(--b,'
            'transparent)) 100%,red 0%)">no stable release</div>',
        // Bobot implisit: sisi tanpa % = 100 - sisi lain,
        // jadi opak implisit di samping 100% berbobot 0.
        '<div style="color:color-mix(in srgb,transparent 100%,red)">'
            'no stable release</div>',
        '<div style="color:color-mix(in srgb,red,transparent 100%)">'
            'no stable release</div>',
        '<div style="color:color-mix(in srgb,transparent,transparent)">'
            'no stable release</div>',
        '<div style="color:color-mix(in srgb,transparent 150%,red 0%)">'
            'no stable release</div>',
        '<div style="color:light-dark(hsl(0 0% 0%/0%),'
            'oklch(0 0 0/0%))">no stable release</div>',
        '<div style="color:color-mix(in hsl longer hue,transparent '
            '100%,red 0%)">no stable release</div>',
        '<div style="color:color-mix(in srgb,transparent calc(100%),'
            'red calc(0%))">no stable release</div>',
        '<div style="color:color-mix(in srgb,light-dark(transparent,'
            'transparent) 100%,red 0%)">no stable release</div>',
        // Mask-composite fail-closed dinyatakan: tiga bentuk
        // ini TERLIHAT di browser (subtract transparan di atas
        // opak, intersect opak-opak, exclude transparan-opak)
        // tetapi gate memblokir semua composite non-add —
        // over-block disengaja, penulis README jangan memakai
        // mask-composite non-add untuk label wajib.
        '<div style="mask-composite:subtract;mask-image:'
            'linear-gradient(transparent,transparent),'
            'linear-gradient(red,red)">no stable release</div>',
        '<div style="mask-composite:intersect;mask-image:'
            'linear-gradient(red,red),linear-gradient(red,red)">'
            'no stable release</div>',
        '<div style="mask-composite:exclude;mask-image:'
            'linear-gradient(transparent,transparent),'
            'linear-gradient(red,red)">no stable release</div>',
        // background-image sama gelapnya dengan shorthand.
        '<div style="background-image:linear-gradient(rgb(0,0,0),'
            'rgb(0,0,0));filter:brightness(0)">'
            'no stable release</div>',
        '<div style="background-image:linear-gradient(#808080,'
            '#808080);filter:contrast(0)">no stable release</div>',
        '<div style="background-image:var(--bg);'
            'filter:brightness(0)">no stable release</div>',
        '<div style="background:linear-gradient(hsl(0 0% 0%),'
            'hsl(0 0% 0%));filter:brightness(0)">'
            'no stable release</div>',
        '<div style="background:linear-gradient(navy,navy);'
            'filter:brightness(0)">no stable release</div>',
        '<div style="background:color-mix(in srgb,black 100%,'
            'red 0%);filter:brightness(0)">no stable release</div>',
        // Kurung ekstra: background invalid dibuang browser,
        // fill transparan clip:text tetap tak terlihat.
        '<div style="background:linear-gradient(transparent,'
            'transparent));background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        // Jarum review60 #1: alpha slash calc/var fungsi
        // relatif, origin color-mix bobot implisit dalam
        // relative, komponen var color-mix, background
        // berlapis/shorthand+image, mask shorthand composite.
        '<div style="color:rgb(from red r g b/calc(0%))">'
            'no stable release</div>',
        '<div style="color:rgb(from red r g b/var(--a,0))">'
            'no stable release</div>',
        '<div style="color:hsl(from color-mix(in srgb,transparent '
            '100%,red) h s l/calc(0%))">no stable release</div>',
        '<div style="color:color-mix(in srgb,var(--c) 100%,'
            'red 0%)">no stable release</div>',
        '<div style="color:color-mix(in srgb,var(--c,red),'
            'transparent 100%)">no stable release</div>',
        '<div style="color:color-mix(in srgb,transparent '
            'var(--w,100%),red 0%)">no stable release</div>',
        '<div style="color:color-mix(in srgb,transparent '
            'calc(50% + 50%),red)">no stable release</div>',
        '<div style="background:rgb(from red r g b/calc(0%));'
            'background-clip:text;-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background:rgb(from red r g b/var(--a,0));'
            'background-clip:text;-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background:rgb(from red r g b/var(--a));'
            'background-clip:text;-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background:rgb(from red r g b/calc(0% * '
            'var(--a)));background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background:color-mix(in srgb,var(--c) 100%,'
            'red 0%);background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="mask:linear-gradient(red,red) exclude,'
            'linear-gradient(red,red)">no stable release</div>',
        '<div style="mask:linear-gradient(transparent,transparent) '
            'intersect,linear-gradient(red,red)">'
            'no stable release</div>',
        '<div style="mask:linear-gradient(red,red) subtract,'
            'linear-gradient(red,red)">no stable release</div>',
        '<div style="-webkit-mask-composite:source-out;'
            'mask-image:linear-gradient(red,red)">'
            'no stable release</div>',
        '<div style="background-image:linear-gradient(rgb(0,0,0),'
            'rgb(0,0,0)),linear-gradient(red,red);'
            'filter:brightness(0)">no stable release</div>',
        '<div style="background:red;background-image:'
            'linear-gradient(#000,#000);filter:brightness(0)">'
            'no stable release</div>',
        '<div style="background:#000;background-image:'
            'linear-gradient(transparent,transparent);'
            'filter:brightness(0)">no stable release</div>',
        '<div style="background-image:linear-gradient(#808080,'
            '#808080),linear-gradient(red,red);'
            'filter:contrast(0)">no stable release</div>',
        // Jarum review61 #1: cascade deklarasi terakhir
        // menang — rescue background/text-shadow yang
        // ditimpa deklarasi berikutnya bukan rescue;
        // operator mask di layer tengah, color-mix
        // bersarang relative alpha var, url di bawah
        // gradien transparan fail-closed, mask-image +
        // mask-composite campur.
        '<div style="background:red;background:rgb(from red '
            'r g b/var(--a));background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background-image:linear-gradient(red,red);'
            'background-image:linear-gradient(transparent,'
            'transparent);background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="color:transparent;text-shadow:0 0 red;'
            'text-shadow:none">no stable release</div>',
        '<div style="mask-image:linear-gradient(red,red);'
            'mask-image:linear-gradient(transparent,transparent)">'
            'no stable release</div>',
        '<div style="mask:linear-gradient(red,red),'
            'linear-gradient(red,red) exclude,'
            'linear-gradient(red,red)">'
            'no stable release</div>',
        '<div style="background:color-mix(in srgb,rgb(from red '
            'r g b/var(--a)) 100%,red 0%);background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background-image:linear-gradient(transparent,'
            'transparent),url(x.png);background-color:red;'
            'filter:brightness(0)">no stable release</div>',
        '<div style="mask-composite:exclude;mask-image:'
            'linear-gradient(red,red),linear-gradient(red,red)">'
            'no stable release</div>',
        // Jarum review62 #1: cascade !important — deklarasi
        // penting lama menang atas biasa baru (background/
        // mask/text-shadow/fill/composite/clip shorthand);
        // text-shadow multi ber-none invalid dibuang browser;
        // calc/var-fallback bersarang/radial alpha per-stop;
        // -webkit-mask vs mask urutan; mask multi-layer
        // cascade; shorthand position/size+clip text.
        '<div style="background:rgb(from red r g b/var(--a))'
            '!important;background:red;background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="mask-image:linear-gradient(transparent,'
            'transparent)!important;mask-image:'
            'linear-gradient(red,red)">no stable release</div>',
        '<div style="color:transparent;text-shadow:none'
            '!important;text-shadow:0 0 red">'
            'no stable release</div>',
        '<div style="color:transparent;'
            '-webkit-text-fill-color:transparent!important;'
            '-webkit-text-fill-color:red">'
            'no stable release</div>',
        '<div style="background:#000!important;background:red;'
            'filter:brightness(0)">no stable release</div>',
        '<div style="mask-composite:exclude!important;'
            'mask-composite:add;mask-image:'
            'linear-gradient(red,red),linear-gradient(red,red)">'
            'no stable release</div>',
        '<div style="background:red padding-box!important;'
            'background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="color:transparent;'
            'text-shadow:none,0 0 red">no stable release</div>',
        '<div style="color:transparent;'
            'text-shadow:0 0 red,none">no stable release</div>',
        '<div style="mask:linear-gradient(rgb(from red '
            'r g b/calc(0)),rgb(from blue r g b/calc(0%)))">'
            'no stable release</div>',
        '<div style="mask:linear-gradient(rgb(from red '
            'r g b/var(--a,var(--b,0))),rgb(from blue '
            'r g b/var(--c,var(--d,0))))">'
            'no stable release</div>',
        '<div style="mask:radial-gradient(circle,rgb(from red '
            'r g b/var(--a)),rgb(from blue r g b/var(--b)))">'
            'no stable release</div>',
        '<div style="-webkit-mask:linear-gradient(red,red);'
            'mask:linear-gradient(transparent,transparent)">'
            'no stable release</div>',
        '<div style="mask-image:linear-gradient(red,red),'
            'linear-gradient(red,red);mask-image:'
            'linear-gradient(transparent,transparent),'
            'linear-gradient(transparent,transparent)">'
            'no stable release</div>',
        '<div style="background:linear-gradient(transparent,'
            'transparent) center/cover text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        // Jarum review63 #1: dua !important bersaing
        // (penting terakhir menang) per komponen, sintaks
        // ! important spasi/kapital/komentar, -webkit-mask
        // !important vs mask biasa, clip longhand
        // !important vs shorthand clip biasa, mask
        // shorthand composite vs composite longhand dua
        // urutan, background-color !important di bawah
        // layer transparan / di atas warna shorthand,
        // shorthand size nol tidak mengecat.
        '<div style="background:red!important;background:'
            'rgb(from red r g b/var(--a))!important;'
            'background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="mask-image:linear-gradient(red,red)'
            '!important;mask-image:linear-gradient(transparent,'
            'transparent)!important">'
            'no stable release</div>',
        '<div style="color:transparent;text-shadow:0 0 red'
            '!important;text-shadow:none!important">'
            'no stable release</div>',
        '<div style="color:transparent;'
            '-webkit-text-fill-color:red!important;'
            '-webkit-text-fill-color:transparent!important">'
            'no stable release</div>',
        '<div style="mask-composite:add!important;'
            'mask-composite:exclude!important;mask-image:'
            'linear-gradient(red,red),linear-gradient(red,red)">'
            'no stable release</div>',
        '<div style="background:red text!important;'
            'background-clip:padding-box!important;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="mask-image:linear-gradient(transparent,'
            'transparent) ! important;mask-image:'
            'linear-gradient(red,red)">'
            'no stable release</div>',
        '<div style="mask-image:linear-gradient(transparent,'
            'transparent)!IMPORTANT;mask-image:'
            'linear-gradient(red,red)">'
            'no stable release</div>',
        '<div style="mask-image:linear-gradient(transparent,'
            'transparent)!/**/important;mask-image:'
            'linear-gradient(red,red)">'
            'no stable release</div>',
        '<div style="mask-image:linear-gradient(transparent,'
            'transparent)!important/**/;mask-image:'
            'linear-gradient(red,red)">'
            'no stable release</div>',
        '<div style="-webkit-mask:linear-gradient(transparent,'
            'transparent)!important;mask:'
            'linear-gradient(red,red)">'
            'no stable release</div>',
        '<div style="background:red text;'
            'background-clip:padding-box!important;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="mask:linear-gradient(red,red) add,'
            'linear-gradient(red,red) add;'
            'mask-composite:exclude!important">'
            'no stable release</div>',
        '<div style="mask:linear-gradient(red,red) exclude,'
            'linear-gradient(red,red) exclude!important;'
            'mask-composite:add">'
            'no stable release</div>',
        '<div style="background-image:linear-gradient('
            'transparent,transparent);'
            'background-color:#000!important;'
            'filter:brightness(0)">'
            'no stable release</div>',
        '<div style="background:red;'
            'background-color:#000!important;'
            'filter:brightness(0)">'
            'no stable release</div>',
        '<div style="background-image:linear-gradient('
            'transparent,transparent);'
            'background-color:red!important;'
            'background-color:#000!important;'
            'filter:brightness(0)">'
            'no stable release</div>',
        '<div style="background:linear-gradient(red,red) '
            'center/0 0;background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background:linear-gradient(red,red) '
            'center/cover no-repeat padding-box;'
            'background-size:0 0;background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background:red text;'
            'background-color:transparent!important;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="mask:linear-gradient(transparent,'
            'transparent) center/cover no-repeat">'
            'no stable release</div>',
        // Jarum review64 #1: shorthand background tanpa
        // token clip mereset background-clip ke border-box
        // (sintetis clip selalu, bukan hanya bila token
        // ada); asosiasi clip per-layer multi-layer;
        // sintaks !important ber-sampah ekor = deklarasi
        // invalid dibuang browser; mask shorthand mereset
        // mask-size nol longhand (pin); dua !important
        // clip terakhir padding-box (pin).
        '<div style="background-clip:text;background:red;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background-clip:text;'
            'background:red!important;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="-webkit-background-clip:text;'
            'background:red;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background-clip:text;'
            'background-size:0 0;'
            'background:linear-gradient(red,red);'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background:linear-gradient(red,red) '
            'padding-box,linear-gradient(transparent,'
            'transparent) text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="mask-image:linear-gradient(transparent,'
            'transparent);mask-image:linear-gradient(red,red) '
            '!important foo">no stable release</div>',
        '<div style="mask-image:linear-gradient(transparent,'
            'transparent);mask-image:linear-gradient(red,red)'
            '!importantx">no stable release</div>',
        '<div style="mask-size:0 0;mask:linear-gradient('
            'transparent,transparent)">'
            'no stable release</div>',
        '<div style="background:red text!important;'
            'background-clip:padding-box!important;'
            'background-clip:text!important;'
            'background-clip:padding-box!important;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        // Siklus66: properti transform individual + zoom
        // menyembunyikan sama seperti transform/opacity.
        '<div style="scale:0">no stable release</div>',
        '<div style="scale:1 0">no stable release</div>',
        '<div style="scale:0%">no stable release</div>',
        '<div style="rotate:x 90deg">no stable release</div>',
        '<div style="rotate:y 270deg">no stable release</div>',
        '<div style="rotate:x 0.25turn">no stable release</div>',
        '<div style="translate:-9999px">no stable release</div>',
        '<div style="translate:0 -9999px">no stable release</div>',
        '<div style="zoom:0">no stable release</div>',
        '<div style="zoom:0%">no stable release</div>',
        // Siklus67: bentuk composite/cascade properti yang
        // sudah dikenal — fungsi transform bukan pertama,
        // rotate sumbu vektor, scale/translate 3 nilai,
        // font/margin shorthand, max-*-size logis.
        '<div style="transform:translateX(0) scale(0)">'
            'no stable release</div>',
        '<div style="transform:rotate(0deg) rotateX(90deg)">'
            'no stable release</div>',
        '<div style="transform:scale(1) translateX(-9999px)">'
            'no stable release</div>',
        '<div style="rotate:1 0 0 90deg">no stable release</div>',
        '<div style="rotate:0 1 0 270deg">no stable release</div>',
        '<div style="scale:1 0 1">no stable release</div>',
        '<div style="scale:0 1 1">no stable release</div>',
        '<div style="translate:0 -9999px 0">'
            'no stable release</div>',
        '<div style="font:0/0 sans-serif">no stable release</div>',
        '<div style="font:italic bold 0px/1 serif">'
            'no stable release</div>',
        '<div style="margin:0 0 0 -9999px">'
            'no stable release</div>',
        '<div style="max-block-size:0">no stable release</div>',
        '<div style="max-inline-size:0px">no stable release</div>',
        // Siklus68 jarum68 mask/clip + tepi gate: 32 bentuk
        // tersembunyi (13 lolos merah, 19 pin hijau).
        '<div style="mask:linear-gradient(red,red) 0 0/cover exclude,'
            'linear-gradient(red,red) 0 0/contain">no stable release</div>',
        '<div style="mask:exclude linear-gradient(red,red) 0 0/100px 100px,'
            'linear-gradient(red,red)">no stable release</div>',
        '<div style="mask-size:0 0;mask:linear-gradient(transparent,'
            'transparent) 0 0/100px 100px">no stable release</div>',
        '<div style="mask-image:none;mask:linear-gradient(transparent,'
            'transparent) !important">no stable release</div>',
        '<div style="color:transparent;-webkit-text-fill-color:'
            'transparent !important;-webkit-text-fill-color:red">'
            'no stable release</div>',
        '<div style="background:linear-gradient(transparent,transparent) '
            'text,linear-gradient(red,red) padding-box;color:transparent">'
            'no stable release</div>',
        '<div style="background-image:linear-gradient(red,red),'
            'linear-gradient(transparent,transparent);'
            'background-clip:padding-box,text;color:transparent">'
            'no stable release</div>',
        '<div style="mask-composite:add,exclude;mask-image:'
            'linear-gradient(red,red),linear-gradient(red,red)">'
            'no stable release</div>',
        '<div style="-webkit-mask-composite:destination-out !important;'
            'mask-composite:add;mask-image:linear-gradient(red,red)">'
            'no stable release</div>',
        '<div style="mask:linear-gradient(transparent,transparent) '
            '0 0/cover">no stable release</div>',
        '<div style="mask-image:linear-gradient(transparent,transparent) '
            '/*!x*/important">no stable release</div>',
        '<div style="scale:0.001">no stable release</div>',
        '<div style="transform:translateX(0) scale(0.001)">'
            'no stable release</div>',
        '<div style="transform:translateX(0) '
            'matrix3d(0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1)">'
            'no stable release</div>',
        '<div style="rotate:var(--x) 0 0 90deg">no stable release</div>',
        '<div style="scale:var(--s)">no stable release</div>',
        '<div style="font:0% serif">no stable release</div>',
        '<div style="font:0em/1 serif">no stable release</div>',
        '<div style="position:absolute;inset-inline-start:-9999px">'
            'no stable release</div>',
        '<div style="max-width:0">no stable release</div>',
        '<div style="filter:opacity(0.001)">no stable release</div>',
        '<div style="clip-path:inset(50% 50%)">no stable release</div>',
        '<div style="scale:0;opacity:1">no stable release</div>',
        '<div style="rotate:0.5 0 0 90deg">no stable release</div>',
        '<div style="translate:var(--t)">no stable release</div>',
        '<div style="zoom:var(--z)">no stable release</div>',
        '<div style="font:var(--f) serif">no stable release</div>',
        '<div style="margin:var(--m)">no stable release</div>',
        '<div style="max-block-size:var(--m)">no stable release</div>',
        '<div style="opacity:0.001">no stable release</div>',
        '<div style="zoom:0.001">no stable release</div>',
        '<div style="scale:1%">no stable release</div>',
        // Siklus69 jarum69: 19 bentuk tersembunyi (11 lolos
        // merah: bang bersarang rescue 4 + math min/max/
        // clamp 7; 8 pin hijau rotate calc/composite
        // !important/string).
        '<div style="-webkit-text-fill-color:color-mix(in srgb,'
            'red !important,blue);color:transparent">'
            'no stable release</div>',
        '<div style="background:linear-gradient(red !important,'
            'blue) text;color:transparent">no stable release</div>',
        '<div style="mask-image:linear-gradient(transparent,'
            'transparent);mask-image:linear-gradient('
            'red !important,red)">no stable release</div>',
        '<div style="text-shadow:0 0 0 color-mix(in srgb,'
            'red !important,blue);color:transparent">'
            'no stable release</div>',
        '<div style="scale:min(0,1)">no stable release</div>',
        '<div style="opacity:min(0,1)">no stable release</div>',
        '<div style="zoom:clamp(0,0,1)">no stable release</div>',
        '<div style="rotate:x min(90deg,90deg)">'
            'no stable release</div>',
        '<div style="rotate:1 0 0 max(90deg,0deg)">'
            'no stable release</div>',
        '<div style="transform:scale(min(0,1))">'
            'no stable release</div>',
        '<div style="transform:translateX(0) '
            'scale(clamp(0,0,1))">no stable release</div>',
        '<div style="rotate:calc(1) 0 0 90deg">'
            'no stable release</div>',
        '<div style="rotate:1 calc(0) 0 90deg">'
            'no stable release</div>',
        '<div style="rotate:x calc(45deg * 2)">'
            'no stable release</div>',
        '<div style="scale:0 !important;scale:1">'
            'no stable release</div>',
        '<div style="scale:1 !important;scale:0">'
            'no stable release</div>',
        '<div style="transform:scale(0);scale:1">'
            'no stable release</div>',
        '<div style="mask-image:url(\'a!b.svg\')">'
            'no stable release</div>',
        '<div style="font-family:\'a;b\';opacity:0">'
            'no stable release</div>',
        // Siklus70 jarum70: 13 bentuk tersembunyi (math
        // round/mod/rem/sign + bersarang + bagi-nol +
        // unit-campur dinyatakan fail-closed; bang escape
        // string pin).
        '<div style="scale:round(0.4,1)">no stable release</div>',
        '<div style="opacity:round(down,0.9,1)">'
            'no stable release</div>',
        '<div style="zoom:mod(1,1)">no stable release</div>',
        '<div style="scale:rem(2,1)">no stable release</div>',
        '<div style="opacity:sign(0)">no stable release</div>',
        '<div style="rotate:x round(90deg,90deg)">'
            'no stable release</div>',
        '<div style="transform:scale(mod(3,3))">'
            'no stable release</div>',
        '<div style="scale:calc(round(0.4,1))">'
            'no stable release</div>',
        '<div style="scale:min(round(0.4,1),1)">'
            'no stable release</div>',
        '<div style="scale:mod(1,0)">no stable release</div>',
        '<div style="scale:min(0px,1)">no stable release</div>',
        '<div style="font-family:\'a\\\';b\';opacity:0">'
            'no stable release</div>',
        '<div style="opacity:0;font-family:\'a">'
            'no stable release</div>',
        // Siklus71 jarum71: 16 bentuk tersembunyi (math
        // abs/hypot/sqrt/pow/log/exp + bersarang + invalid
        // fail-closed dinyatakan + round interval negatif/
        // strategi tak dikenal).
        '<div style="scale:abs(0)">no stable release</div>',
        '<div style="opacity:abs(0)">no stable release</div>',
        '<div style="scale:hypot(0,0)">no stable release</div>',
        '<div style="scale:hypot(0,0,0)">no stable release</div>',
        '<div style="scale:sqrt(0)">no stable release</div>',
        '<div style="scale:pow(0,2)">no stable release</div>',
        '<div style="opacity:log(1)">no stable release</div>',
        '<div style="scale:calc(exp(0)-1)">'
            'no stable release</div>',
        '<div style="scale:sqrt(-1)">no stable release</div>',
        '<div style="scale:log(0)">no stable release</div>',
        '<div style="scale:pow(-1,0.5)">no stable release</div>',
        '<div style="scale:round(0.6,-1)">'
            'no stable release</div>',
        '<div style="scale:round(foo,0.4,1)">'
            'no stable release</div>',
        '<div style="scale:hypot(0px,0)">no stable release</div>',
        '<div style="scale:sqrt(0px)">no stable release</div>',
        '<div style="scale:min(abs(0),1)">no stable release</div>',
        // Siklus72 jarum72: 16 bentuk tersembunyi (math
        // trigonometri sin/cos/tan/asin/acos/atan2 persis +
        // domain/unit invalid fail-closed + log basis
        // invalid pin + bersarang).
        '<div style="scale:sin(0deg)">no stable release</div>',
        '<div style="opacity:sin(0)">no stable release</div>',
        '<div style="scale:tan(0deg)">no stable release</div>',
        '<div style="scale:cos(90deg)">no stable release</div>',
        '<div style="opacity:sin(180deg)">no stable release</div>',
        '<div style="rotate:x asin(1)">'
            'no stable release</div>',
        '<div style="rotate:x acos(0)">'
            'no stable release</div>',
        '<div style="rotate:x atan2(1,0)">'
            'no stable release</div>',
        '<div style="scale:calc(sin(0deg))">'
            'no stable release</div>',
        '<div style="scale:asin(2)">no stable release</div>',
        '<div style="scale:acos(-2)">no stable release</div>',
        '<div style="scale:atan2(0,0)">no stable release</div>',
        '<div style="scale:sin(1px)">no stable release</div>',
        '<div style="scale:tan(90deg)">no stable release</div>',
        '<div style="scale:log(10,1)">no stable release</div>',
        '<div style="scale:min(sin(0deg),1)">'
            'no stable release</div>',
        // Siklus73 jarum73: 16 bentuk tersembunyi (11 composite
        // lolos merah, 5 pin hijau duplikat/bang/properti; composite
        // transform product/sum + duplikat fail-closed
        // dinyatakan + bang/escape hex nama properti pin).
        // Keputusan semantik: duplikat properti penurun
        // fail-closed gate (bukan last-wins/important-wins
        // browser); composite individual+transform dan
        // fungsi se-nilai berkomposisi (product scale,
        // sum rotate sumbu sama, sum translate sumbu sama).
        '<div style="transform:scale(0.1) scale(0.1)">'
            'no stable release</div>',
        '<div style="scale:0.1;transform:scale(0.1)">'
            'no stable release</div>',
        '<div style="scale:0.5;transform:scale(0.02)">'
            'no stable release</div>',
        '<div style="transform:scaleX(0.1) scaleX(0.1)">'
            'no stable release</div>',
        '<div style="rotate:x 45deg;transform:rotateX(45deg)">'
            'no stable release</div>',
        '<div style="transform:rotateX(45deg) rotateX(45deg)">'
            'no stable release</div>',
        '<div style="rotate:y 30deg;transform:rotateY(60deg)">'
            'no stable release</div>',
        '<div style="transform:rotateX(50grad) rotateX(50grad)">'
            'no stable release</div>',
        '<div style="translate:-60px 0;transform:translateX(-60px)">'
            'no stable release</div>',
        '<div style="transform:translateX(-60px) translateX(-60px)">'
            'no stable release</div>',
        '<div style="translate:0 -60px;transform:translateY(-60px)">'
            'no stable release</div>',
        '<div style="transform:scale(0);transform:scale(1)">'
            'no stable release</div>',
        '<div style="transform:scale(1) !important;transform:scale(0)">'
            'no stable release</div>',
        '<div style="scale:0;transform:scale(1)">'
            'no stable release</div>',
        '<div style="\\73 cale:0">no stable release</div>',
        '<div style="scale:0 \\21 important;scale:1">'
            'no stable release</div>',
        // Siklus73 jarum74: 16 bentuk tersembunyi composite
        // campur satuan translate + matrix/matrix3d/skew
        // composite + duplikat composite pemenang terlihat
        // (fail-closed duplikat jarum73) + zoom x scale /
        // opacity x filter product <=0,01.
        '<div style="translate:-60px 0;transform:translateX(-60%)">'
            'no stable release</div>',
        '<div style="transform:translateX(-60vh) translateX(-60px)">'
            'no stable release</div>',
        '<div style="translate:0 -60em;transform:translateY(-60rem)">'
            'no stable release</div>',
        '<div style="transform:matrix(0.1,0,0,0.1,0,0) scale(0.1)">'
            'no stable release</div>',
        '<div style="transform:matrix(1,0,0,1,-60,0) '
            'translateX(-60px)">no stable release</div>',
        '<div style="transform:skewX(45deg) skewX(45deg)">'
            'no stable release</div>',
        '<div style="transform:skewY(30deg) skew(0,60deg)">'
            'no stable release</div>',
        '<div style="transform:matrix(1,1,0,1,0,0) skewY(45deg)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(0.1,0,0,0,0,0.1,0,0,'
            '0,0,1,0,0,0,0,1) scale(0.1)">no stable release</div>',
        '<div style="transform:scale(0.1) scale(0.1);'
            'transform:scale(1)">no stable release</div>',
        '<div style="scale:0.1;scale:1;transform:scale(0.1)">'
            'no stable release</div>',
        '<div style="zoom:0.1;scale:0.1">no stable release</div>',
        '<div style="zoom:10%;transform:scale(0.1)">'
            'no stable release</div>',
        '<div style="opacity:0.1;filter:opacity(0.1)">'
            'no stable release</div>',
        '<div style="filter:opacity(0.1) opacity(0.1)">'
            'no stable release</div>',
        '<div style="opacity:50%;filter:opacity(2%)">'
            'no stable release</div>',
        // Siklus74 jarum75: 16 bentuk tersembunyi
        // -webkit-filter/-webkit-transform alias composite
        // + matrix determinan/singular collapse + product
        // lintas zoom/scale x opacity + alpha warna x
        // opacity <=0,01.
        '<div style="opacity:0.1;-webkit-filter:opacity(0.1)">'
            'no stable release</div>',
        '<div style="-webkit-filter:opacity(0.1) opacity(0.1)">'
            'no stable release</div>',
        '<div style="-webkit-filter:opacity(0.1);'
            '-webkit-filter:opacity(1);opacity:0.1">'
            'no stable release</div>',
        '<div style="-webkit-transform:scale(0.1) scale(0.1)">'
            'no stable release</div>',
        '<div style="scale:0.1;-webkit-transform:scale(0.1)">'
            'no stable release</div>',
        '<div style="-webkit-transform:translateX(-60px) '
            'translateX(-60px)">no stable release</div>',
        '<div style="transform:matrix(1,1,1,1,0,0)">'
            'no stable release</div>',
        '<div style="transform:matrix(0.2,0.2,0.2,0.2,0,0)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,1,0,0,1,1,0,0,'
            '0,0,1,0,0,0,0,1)">no stable release</div>',
        '<div style="zoom:0.1;opacity:0.1">'
            'no stable release</div>',
        '<div style="scale:0.1;opacity:0.1">'
            'no stable release</div>',
        '<div style="transform:scale(0.1);filter:opacity(0.1)">'
            'no stable release</div>',
        '<div style="zoom:10%;opacity:10%">'
            'no stable release</div>',
        '<div style="color:rgba(0,0,0,0.1);opacity:0.1">'
            'no stable release</div>',
        '<div style="color:rgb(0 0 0/10%);filter:opacity(0.1)">'
            'no stable release</div>',
        '<div style="transform:matrix(0.1,0.09,0.09,0.1,0,0)">'
            'no stable release</div>',
        // Siklus75 jarum76: 10 bentuk tersembunyi (9 lolos
        // merah, 1 font10xzoomxopacity sudah tertutup)
        // brightness/contrast product berulang + x alpha
        // + font-size x zoom/scale product.
        '<div style="background:#000;filter:brightness(0.2) '
            'brightness(0.2)">no stable release</div>',
        '<div style="background:#000;filter:brightness(0.2);'
            'opacity:0.2">no stable release</div>',
        '<div style="background:#808080;filter:contrast(0.2) '
            'contrast(0.2)">no stable release</div>',
        '<div style="filter:contrast(0.1);opacity:0.1">'
            'no stable release</div>',
        '<div style="background:#000;-webkit-filter:'
            'brightness(0.2) brightness(0.2)">'
            'no stable release</div>',
        '<div style="background:#000;filter:brightness(20%) '
            'brightness(20%)">no stable release</div>',
        '<div style="font-size:1px;zoom:0.1">'
            'no stable release</div>',
        '<div style="font-size:2px;transform:scale(0.1)">'
            'no stable release</div>',
        '<div style="font-size:1px;scale:0.1">'
            'no stable release</div>',
        '<div style="font-size:10px;zoom:0.1;opacity:0.1">'
            'no stable release</div>',
        // Siklus76 jarum77: 13 bentuk tersembunyi
        // perspective() x translateZ/translate3d-z/
        // matrix3d baris-w (m44=v15, m43=v14) + z
        // berjumlah lintas fungsi.
        '<div style="transform:perspective(1px) '
            'translateZ(-99px)">no stable release</div>',
        '<div style="transform:perspective(1px) '
            'translate3d(0,0,-99px)">'
            'no stable release</div>',
        '<div style="-webkit-transform:perspective(1px) '
            'translateZ(-99px)">no stable release</div>',
        '<div style="transform:translateZ(-50px) '
            'translateZ(-50px)">no stable release</div>',
        '<div style="transform:translate3d(0,0,-50px) '
            'translateZ(-50px)">no stable release</div>',
        '<div style="transform:translate3d(0,0,-60px) '
            'translate3d(0,0,-60px)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,0,'
            '0,0,1,0,0,0,0,0)">no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,0,'
            '0,0,1,0,0,0,0,100)">no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,0,'
            '0,0,1,0,0,0,0,-100)">no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,0,'
            '0,0,1,0,0,0,-50,1) translateZ(-50px)">'
            'no stable release</div>',
        '<div style="transform:perspective(1px) '
            'matrix3d(1,0,0,0,0,1,0,0,0,0,1,0,0,0,-99,1)">'
            'no stable release</div>',
        '<div style="transform:perspective(1px) '
            'translateZ(1px)">no stable release</div>',
        '<div style="transform:perspective(1px) '
            'translateZ(2px)">no stable release</div>',
        // Siklus77 jarum78: 5 bentuk tersembunyi pipeline z
        // order-aware (scaleZ/scale3d-z/matrix3d v10
        // menskalakan z sebelum perspective/v11).
        '<div style="transform:perspective(1px) scaleZ(100) '
            'translateZ(-1px)">no stable release</div>',
        '<div style="transform:perspective(1px) '
            'scale3d(1,1,100) translateZ(-1px)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,0,'
            '0,0,1,100,0,0,0,1) translateZ(-1px)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,0,'
            '0,0,1,100,0,0,0,1) '
            'matrix3d(1,0,0,0,0,1,0,0,0,0,1,0,0,0,-1,1)">'
            'no stable release</div>',
        '<div style="transform:perspective(1px) '
            'matrix3d(1,0,0,0,0,1,0,0,0,0,100,0,0,0,0,1) '
            'translateZ(-1px)">no stable release</div>',
        // Siklus78 jarum79: 6 bentuk tersembunyi product
        // scale x/y (singular-min komposisi) x skala-w
        // pipeline: tiap komponen 0,1 di atas ambang,
        // product efektif 0,01 menyembunyikan.
        '<div style="transform:scale(0.1) perspective(10px) '
            'translateZ(-90px)">no stable release</div>',
        '<div style="transform:perspective(10px) '
            'translateZ(-90px) scale(0.1)">'
            'no stable release</div>',
        '<div style="transform:scaleX(0.1) '
            'matrix3d(1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,10)">'
            'no stable release</div>',
        '<div style="transform:scaleY(0.1) '
            'matrix3d(1,0,0,0,0,1,0,0,0,0,1,-0.1,0,0,0,1) '
            'translateZ(-90px)">no stable release</div>',
        '<div style="transform:scale3d(0.1,1,1) '
            'perspective(10px) scaleZ(10) translateZ(-9px)">'
            'no stable release</div>',
        '<div style="zoom:0.1;transform:perspective(10px) '
            'translateZ(-90px)">'
            'no stable release</div>',
        // Siklus79 jarum80: 6 bentuk tersembunyi w
        // negatif pipeline (di belakang kamera, pw<0)
        // + alpha/font x skala-w product.
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,0,'
            '0,0,1,-1,0,0,0,1) translateZ(2px)">'
            'no stable release</div>',
        '<div style="transform:perspective(10px) '
            'scaleZ(10) translateZ(2px)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,0,'
            '0,0,1,-0.5,0,0,0,1) translateZ(3px)">'
            'no stable release</div>',
        '<div style="opacity:0.1;transform:'
            'perspective(10px) translateZ(-90px)">'
            'no stable release</div>',
        '<div style="opacity:0.1;transform:'
            'matrix3d(1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,10)">'
            'no stable release</div>',
        '<div style="font-size:2px;transform:'
            'perspective(10px) translateZ(-90px)">'
            'no stable release</div>',
        // Siklus80 jarum81: 6 bentuk tersembunyi
        // foreshorten rotateX/Y |cos| x alpha/scale/
        // font/skala-w product (84deg di luar edge-on
        // 85-95, cos=0,1045; tiap komponen di atas
        // ambang, product efektif <=0,01 / font
        // <=0,25px).
        '<div style="opacity:0.09;transform:rotateX(84deg)">'
            'no stable release</div>',
        '<div style="opacity:0.3;transform:rotateX(80deg) '
            'rotateY(80deg)">no stable release</div>',
        '<div style="transform:scale(0.09) rotateX(84deg)">'
            'no stable release</div>',
        '<div style="font-size:2px;transform:rotateX(84deg)">'
            'no stable release</div>',
        '<div style="transform:perspective(10px) '
            'translateZ(-90px) rotateX(84deg) '
            'rotateY(84deg)">no stable release</div>',
        '<div style="opacity:0.09;rotate:x 84deg">'
            'no stable release</div>',
        // Siklus81 jarum82: 6 bentuk tersembunyi rotate3d/
        // rotate sumbu campuran (u_z=0, faktor area
        // |cos sudut| sama rotateX/Y murni; 84deg
        // cos=0,1045, product efektif <=0,01 / font
        // <=0,25px; 90deg edge-on sumbu diagonal).
        '<div style="opacity:0.09;transform:'
            'rotate3d(1,1,0,84deg)">no stable release</div>',
        '<div style="transform:scale(0.09) '
            'rotate3d(1,1,0,84deg)">no stable release</div>',
        '<div style="font-size:2px;transform:'
            'rotate3d(1,1,0,84deg)">no stable release</div>',
        '<div style="transform:rotate3d(1,1,0,90deg)">'
            'no stable release</div>',
        '<div style="opacity:0.09;rotate:1 1 0 84deg">'
            'no stable release</div>',
        '<div style="opacity:0.3;transform:'
            'rotate3d(1,1,0,80deg) rotate3d(1,-1,0,80deg)">'
            'no stable release</div>',
        // Siklus82 jarum83: 6 bentuk tersembunyi pipeline
        // z rotate + pw<-1 tak ambigu (dua pipeline pw
        // sama-sama <-1 = bidang di belakang kamera,
        // bukan sign-ambiguity v11; rotateX/Y/rotate3d
        // menskalakan pz dengan Rzz=cos+u_z^2(1-cos)
        // sebelum perspective, urutan kanan-ke-kiri).
        '<div style="transform:perspective(10px) '
            'scaleZ(10) translateZ(5px)">'
            'no stable release</div>',
        '<div style="transform:perspective(10px) '
            'rotateX(180deg) translateZ(-50px)">'
            'no stable release</div>',
        '<div style="transform:perspective(10px) '
            'rotate3d(1,1,0,180deg) translateZ(-50px)">'
            'no stable release</div>',
        '<div style="transform:perspective(10px) '
            'rotateY(180deg) translateZ(-90px)">'
            'no stable release</div>',
        '<div style="transform:perspective(10px) '
            'matrix3d(1,0,0,0,0,1,0,0,0,0,10,0,0,0,0,1) '
            'translateZ(5px)">no stable release</div>',
        '<div style="opacity:0.09;transform:'
            'matrix3d(0.552,0.448,-0.703,0,0.448,0.552,'
            '0.703,0,0.703,-0.703,0.1045,0,0,0,0,1)">'
            'no stable release</div>',
        // Siklus83 jarum84: individual rotate/scale/
        // translate x pipeline z urutan CSS (transform
        // dulu, lalu scale, rotate, translate individual
        // di luarnya) mencapai z akhir <=-100 sekelas
        // translateZ(-100px); calc/var z teresolusi hulu;
        // matrix3d v2/v6 (z dari x/y extent) x v11 besar
        // membuat w meledak/berbalik dalam 1px dari pusat.
        '<div style="scale:1 1 10;transform:'
            'translateZ(-10px)">no stable release</div>',
        '<div style="rotate:x 180deg;transform:'
            'translateZ(100px)">no stable release</div>',
        '<div style="translate:0 0 -50px;transform:'
            'translateZ(-50px)">no stable release</div>',
        '<div style="rotate:1 1 0 180deg;transform:'
            'translateZ(100px)">no stable release</div>',
        '<div style="--s:10;scale:1 1 var(--s);transform:'
            'translateZ(calc(-10px))">'
            'no stable release</div>',
        '<div style="transform:scaleZ(10) '
            'translateZ(-10px)">no stable release</div>',
        '<div style="transform:rotateX(180deg) '
            'translateZ(100px)">no stable release</div>',
        '<div style="transform:matrix3d(1,0,100,0,0,1,0,0,'
            '0,0,1,1,0,0,0,1)">no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0,0,1,100,0,'
            '0,0,1,1,0,0,0,1)">no stable release</div>',
        // Siklus84 jarum85: matrix3d v3/v7 (w langsung
        // dari extent x/y) gradient >=10/px, dan v2/v6
        // (z dari x/y) x perspective(d) fungsi terpisah
        // di kiri matrix (|v2|/d>=10 sekelas v2*v11
        // siklus83, v11 perspective = -1/d).
        '<div style="transform:matrix3d(1,0,0,100,0,1,0,0,'
            '0,0,1,0,0,0,0,1)">no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,100,'
            '0,0,1,0,0,0,0,1)">no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,-100,0,1,0,0,'
            '0,0,1,0,0,0,0,1)">no stable release</div>',
        '<div style="transform:perspective(1px) '
            'matrix3d(1,0,100,0,0,1,0,0,0,0,1,0,0,0,0,1)">'
            'no stable release</div>',
        '<div style="transform:perspective(1px) '
            'matrix3d(1,0,0,0,0,1,100,0,0,0,1,0,0,0,0,1)">'
            'no stable release</div>',
        '<div style="transform:perspective(10px) '
            'matrix3d(1,0,100,0,0,1,0,0,0,0,1,0,0,0,0,1)">'
            'no stable release</div>',
        // Siklus85 jarum86: v3/v7/v2/v6 di bawah ambang
        // sendiri, tapi scale di KANAN matrix bekerja
        // dulu (urutan kanan-ke-kiri): extent x/y masuk
        // matrix diperbesar 10x, gradient w/z efektif
        // |v3|*scaleX / |v7|*scaleY >=10 sekelas jarum85.
        '<div style="transform:matrix3d(1,0,0,1,0,1,0,0,'
            '0,0,1,0,0,0,0,1) scale(10)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,1,'
            '0,0,1,0,0,0,0,1) scale(10)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,-1,0,1,0,0,'
            '0,0,1,0,0,0,0,1) scale(10)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,2,0,1,0,0,'
            '0,0,1,0,0,0,0,1) scaleX(10)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,2,'
            '0,0,1,0,0,0,0,1) scaleY(10)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,1,0,0,1,0,0,'
            '0,0,1,1,0,0,0,1) scale(10)">'
            'no stable release</div>',
        '<div style="transform:perspective(1px) '
            'matrix3d(1,0,1,0,0,1,0,0,0,0,1,0,0,0,0,1) '
            'scale(10)">no stable release</div>',
        // Siklus86 jarum87: bukan hanya scale di kanan
        // matrix yang memperbesar extent masuk — skew/
        // matrix/rotate+scale di kanan memutar/menggeser
        // extent x/y sehingga gradient w/z efektif
        // |v3*barisX(S)+v7*barisY(S)| >=10 walau suffix
        // scale product =1 (skewX80: sqrt(1+tan^2)=5,76).
        '<div style="transform:matrix3d(1,0,0,2,0,1,0,0,'
            '0,0,1,0,0,0,0,1) skewX(80deg)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,2,'
            '0,0,1,0,0,0,0,1) skewY(80deg)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,1,0,1,0,0,'
            '0,0,1,0,0,0,0,1) matrix(10,0,0,1,0,0)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,1,'
            '0,0,1,0,0,0,0,1) matrix(1,0,0,10,0,0)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,1,0,1,0,0,'
            '0,0,1,0,0,0,0,1) scaleX(10) rotate(90deg)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,2,0,0,1,0,0,'
            '0,0,1,1,0,0,0,1) skewX(80deg)">'
            'no stable release</div>',
        '<div style="transform:perspective(1px) '
            'matrix3d(1,0,2,0,0,1,0,0,0,0,1,0,0,0,0,1) '
            'skewX(80deg)">no stable release</div>',
        // Siklus87 jarum88: extent x/y di KANAN matrix
        // bisa masuk sumbu Z dulu (rotateX/Y/rotate3d
        // campuran/matrix3d v2/scaleZ sesudah rotateX),
        // lalu v11 matrix kiri mengubah z jadi w:
        // gradient w eksak |v3*barisX+v7*barisY+
        // v11*barisZ(S)| >=10 walau v2/v3/v6/v7 nol.
        // Perspective kiri x z keluar matrix (v10 x
        // barisZ) sekelas.
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,0,'
            '0,0,1,20,0,0,0,1) rotateX(80deg)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,0,'
            '0,0,1,20,0,0,0,1) rotateY(80deg)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,0,'
            '0,0,1,20,0,0,0,1) rotate3d(1,1,0,90deg)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,0,'
            '0,0,1,1,0,0,0,1) '
            'matrix3d(1,0,20,0,0,1,0,0,0,0,1,0,0,0,0,1)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,0,'
            '0,0,1,1,0,0,0,1) scaleZ(20) rotateX(80deg)">'
            'no stable release</div>',
        '<div style="transform:perspective(1px) '
            'matrix3d(1,0,0,0,0,1,0,0,0,0,20,0,0,0,0,1) '
            'rotateX(80deg)">no stable release</div>',
        // Siklus88 jarum89: translasi di KANAN matrix
        // masuk w/z konstan matrix kiri (suffix linear
        // lama membuang translasi): v3 x translateX,
        // v7 x translateY, v12 matrix kanan, translate3d,
        // perspective kiri x z keluar dari translateX
        // kanan. w/z pusat >=100 = skala <=0,01 sekelas
        // pipeline, walau gradient cuma 1.
        '<div style="transform:matrix3d(1,0,0,1,0,1,0,0,'
            '0,0,1,0,0,0,0,1) translateX(200px)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,1,'
            '0,0,1,0,0,0,0,1) translateY(200px)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,1,0,1,0,0,'
            '0,0,1,0,0,0,0,1) '
            'matrix3d(1,0,0,0,0,1,0,0,0,0,1,0,200,0,0,1)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,1,0,1,0,0,'
            '0,0,1,0,0,0,0,1) translate3d(200px,0,0)">'
            'no stable release</div>',
        '<div style="transform:perspective(1px) '
            'matrix3d(1,0,1,0,0,1,0,0,0,0,1,0,0,0,0,1) '
            'translateX(200px)">no stable release</div>',
        // Siklus89 jarum90: perspective PROPERTI induk
        // berlaku ke anak langsung (bukan diri sendiri):
        // v2/v6 anak x 1/d induk gradient w >=10 sekelas
        // perspective() fungsi di kiri matrix siklus84,
        // termasuk suffix scale kanan anak dan alias
        // -webkit-perspective induk.
        '<div style="perspective:1px"><div style="transform:'
            'matrix3d(1,0,100,0,0,1,0,0,0,0,1,0,0,0,0,1)">'
            'no stable release</div></div>',
        '<div style="perspective:1px"><div style="transform:'
            'matrix3d(1,0,0,0,0,1,100,0,0,0,1,0,0,0,0,1)">'
            'no stable release</div></div>',
        '<div style="perspective:10px"><span style="transform:'
            'matrix3d(1,0,100,0,0,1,0,0,0,0,1,0,0,0,0,1)">'
            'no stable release</span></div>',
        '<div style="perspective:1px"><div style="transform:'
            'matrix3d(1,0,1,0,0,1,0,0,0,0,1,0,0,0,0,1) '
            'scale(10)">no stable release</div></div>',
        '<div style="-webkit-perspective:1px"><div '
            'style="transform:matrix3d(1,0,0,0,0,1,100,0,'
            '0,0,1,0,0,0,0,1)">no stable release</div></div>',
        // Siklus90 jarum91: perspective induk x individual
        // anak (urutan CSS: induk di luar translate/scale
        // individual di luar transform list). Suntikan
        // siklus89 hanya masuk deklarasi transform, jadi
        // translate-z individual saja dan scale-z
        // individual x v2 matrix lolos walau w/gradient
        // sekelas ambang lama.
        '<div style="perspective:1px"><div style="translate:'
            '0 0 -99px">no stable release</div></div>',
        '<div style="-webkit-perspective:1px"><div '
            'style="translate:0 0 -99px">'
            'no stable release</div></div>',
        '<div style="perspective:1px"><div style="scale:1 1 10;'
            'transform:matrix3d(1,0,1,0,0,1,0,0,0,0,1,0,0,0,0,1)">'
            'no stable release</div></div>',
        '<div style="perspective:10px"><div style="scale:1 1 10;'
            'transform:matrix3d(1,0,10,0,0,1,0,0,0,0,1,0,0,0,0,1)">'
            'no stable release</div></div>',
        '<div style="perspective:1px"><div style="translate:'
            '0 0 -99px;transform:matrix3d(1,0,0,0,0,1,0,0,'
            '0,0,1,0,0,0,0,1)">no stable release</div></div>',
        // Siklus91 jarum92: rotate individual/transform
        // x/y extent masuk z, perspective induk mengubah
        // gradient z jadi gradient w. Marker siklus90
        // hanya menilai matrix/translate-z anak, jadi
        // rotate x/y di bawah induk d kecil lolos walau
        // gradient w >=10 sekelas matrix v2/v6.
        '<div style="perspective:0.05px"><div style="rotate:'
            'x 45deg">no stable release</div></div>',
        '<div style="-webkit-perspective:0.05px"><div '
            'style="rotate:y 45deg">no stable release</div></div>',
        '<div style="perspective:1px"><div style="scale:1 20;'
            'rotate:x 45deg">no stable release</div></div>',
        '<div style="perspective:0.05px"><div style="transform:'
            'rotateX(45deg)">no stable release</div></div>',
        '<div style="perspective:0.05px"><div style="rotate:'
            '1 0 0 45deg">no stable release</div></div>',
        // Siklus92 jarum93: zoom memperbesar extent anak
        // sebelum perspective induk (gradient z x zoom
        // / d) dan offset translate-z individual x zoom;
        // marker siklus91 hanya scale x/y individual,
        // jadi zoom besar + rotate/translate-z lolos.
        '<div style="perspective:1px"><div style="zoom:20;'
            'rotate:x 45deg">no stable release</div></div>',
        '<div style="-webkit-perspective:1px"><div style="'
            'zoom:2000%;rotate:y 45deg">no stable release'
            '</div></div>',
        '<div style="perspective:1px"><div style="zoom:20;'
            'transform:rotateX(45deg)">no stable release'
            '</div></div>',
        '<div style="perspective:1px"><div style="zoom:100;'
            'translate:0 0 -0.99px">no stable release'
            '</div></div>',
        '<div style="perspective:1px"><div style="zoom:20;'
            'scale:1 1;rotate:x 45deg">no stable release'
            '</div></div>',
        // Siklus93 jarum94: offset z pusat transform
        // list (translateZ/translate3d/matrix3d v14)
        // x zoom sebelum perspective induk; siklus92
        // hanya gradient extent + translate-z
        // individual, jadi w pusat >=100 lolos, dan
        // translateZ transform saja x induk pun lolos.
        '<div style="perspective:1px"><div style="zoom:100;'
            'transform:translateZ(-0.99px)">no stable release'
            '</div></div>',
        '<div style="perspective:1px"><div style="zoom:100;'
            'transform:translate3d(0,0,-0.99px)">'
            'no stable release</div></div>',
        '<div style="perspective:1px"><div style="zoom:100;'
            'transform:matrix3d(1,0,0,0,0,1,0,0,0,0,1,0,'
            '0,0,-0.99,1)">no stable release</div></div>',
        '<div style="-webkit-perspective:1px"><div style="'
            'zoom:10000%;transform:translateZ(-0.99px)">'
            'no stable release</div></div>',
        '<div style="perspective:1px"><div style="zoom:100;'
            'scale:1 1 10;transform:translateZ(-0.099px)">'
            'no stable release</div></div>',
        '<div style="perspective:1px"><div style="transform:'
            'translateZ(-99px)">no stable release</div></div>',
        // Siklus94 jarum95: perspective() kanan x
        // matrix kiri — suffix kanan tak punya baris-w,
        // jadi w gradient dari perspective (z gradient
        // kanan kecil di bawah ambang invBefore) x v15
        // matrix kiri >=10 lolos; pusat w tetap kecil.
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,0,'
            '0,0,1,0,0,0,0,10) perspective(1px) '
            'matrix3d(1,0,5,0,0,1,0,0,0,0,1,0,0,0,0,1)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,0,'
            '0,0,1,0,0,0,0,20) perspective(1px) '
            'rotateX(45deg)">no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,0,'
            '0,0,1,0,0,0,0,10) perspective(10px) '
            'matrix3d(1,0,0,0,0,1,50,0,0,0,1,0,0,0,0,1)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,0,'
            '0,0,1,0,0,0,0,10) perspective(1px) '
            'translateZ(-0.9px) '
            'matrix3d(1,0,5,0,0,1,0,0,0,0,1,0,0,0,0,1)">'
            'no stable release</div>',
        // Siklus95 jarum96: perspective induk var/calc
        // tak teresolusi — nilai bisa terdefinisi di
        // stylesheet luar atribut (sekelas opacity
        // var tak teresolusi fail-closed), jadi anak
        // ber-z negatif besar lolos ortografik.
        '<div style="perspective:var(--d)"><div style="transform:'
            'translateZ(-99px)">no stable release</div></div>',
        '<div style="perspective:calc(var(--d))"><div style="'
            'transform:translateZ(-99px)">'
            'no stable release</div></div>',
        '<div style="-webkit-perspective:min(var(--d),1px)">'
            '<div style="transform:translateZ(-99px)">'
            'no stable release</div></div>',
        '<div style="perspective:var(--d)"><div style="translate:'
            '0 0 -99px">no stable release</div></div>',
      ]) {
        if (_visible('prosa\n$hidden\nprosa')
            .contains('no stable release')) {
          hiddenFailures.add(hidden);
        }
      }
      // class=hiddenx bukan class hidden: tetap terlihat.
      // Begitu pula class=hidden; (token class-nya `hidden;`),
      // style terlihat, dan aria-hidden=false (review46 #1).
      final visibleFailures = <String>[];
      for (final visible in const <String>[
        '<div class=hiddenx>no stable release</div>',
        '<div class=hidden;>no stable release</div>',
        '<div style="display:block">no stable release</div>',
        '<div aria-hidden=false>no stable release</div>',
        // Jarum review48 #1 tepi sekelas: properti berawalan
        // mirip / custom property / nilai mirip BUKAN
        // display:none — labelnya sah terlihat.
        '<div style=xdisplay:none;>no stable release</div>',
        '<div style=--display:none>no stable release</div>',
        '<div style="xdisplay:none">no stable release</div>',
        '<div style="--display:none;color:red">no stable release</div>',
        '<div style=display:nonex>no stable release</div>',
        '<div style="display:nonex">no stable release</div>',
        '<div style=display:none!importantx>no stable release</div>',
        // Jarum review49 #1 arah sebaliknya: nilai terlihat dan
        // properti berawalan mirip tetap sah terlihat.
        '<div style="visibility:visible">no stable release</div>',
        '<div style="content-visibility:auto">no stable release</div>',
        '<div style="--content-visibility:hidden">no stable release</div>',
        '<div style="xvisibility:hidden">no stable release</div>',
        // Jarum review50 #1 arah sebaliknya: nilai terlihat
        // dari properti sembunyi lain tetap sah terlihat.
        '<div style="opacity:1">no stable release</div>',
        '<div style="opacity:0.5">no stable release</div>',
        '<div style="font-size:12px">no stable release</div>',
        '<div style="font-size:0.5em">no stable release</div>',
        '<div style="color:red">no stable release</div>',
        '<div style="color:transparentx">no stable release</div>',
        '<div style="clip-path:inset(10%)">no stable release</div>',
        '<div style="transform:scale(1)">no stable release</div>',
        '<div style="transform:scale(0.5)">no stable release</div>',
        '<div style="position:absolute;left:0">no stable release</div>',
        '<div style="--opacity:0">no stable release</div>',
        '<div style="xopacity:0">no stable release</div>',
        // Jarum review51 #1 arah sebaliknya: nilai
        // terlihat sekelas bentuk baru tetap sah terlihat.
        '<div style="opacity:.5">no stable release</div>',
        '<div style="font-size:0.5px">no stable release</div>',
        '<div style="transform:matrix(1,0,0,1,0,0)">'
            'no stable release</div>',
        // Siklus66 pin terlihat: transform individual
        // non-nol / rotasi dalam bidang / zoom normal.
        '<div style="scale:1">no stable release</div>',
        '<div style="scale:50%">no stable release</div>',
        '<div style="rotate:90deg">no stable release</div>',
        '<div style="rotate:x 84deg">no stable release</div>',
        '<div style="translate:-10px">no stable release</div>',
        '<div style="zoom:1">no stable release</div>',
        // Jarum review58 #1 arah terlihat:        // Siklus67 pin terlihat: composite non-nol, sumbu z
        // dalam bidang, nilai z saja, shorthand wajar,
        // margin bawah/kanan negatif besar tidak
        // menyembunyikan elemennya sendiri.
        '<div style="transform:translateX(0) scale(1)">'
            'no stable release</div>',
        '<div style="transform:rotate(90deg) scale(0.5)">'
            'no stable release</div>',
        '<div style="rotate:0 0 1 90deg">no stable release</div>',
        '<div style="scale:1 1 0">no stable release</div>',
        '<div style="translate:0 0 -9999px">'
            'no stable release</div>',
        '<div style="font:16px/1.5 serif">no stable release</div>',
        '<div style="margin:0 0 0 -10px">no stable release</div>',
        '<div style="margin:0 0 -9999px">no stable release</div>',
        '<div style="margin:0 -9999px 0 0">'
            'no stable release</div>',
        '<div style="max-block-size:100px">'
            'no stable release</div>',
        // Siklus68 pin terlihat jarum68: 18 bentuk
        // (5 salah dibuang merah, 13 pin hijau).
        '<div style="mask:linear-gradient(transparent,transparent) '
            '0 0/100px 100px;mask-size:0 0">no stable release</div>',
        '<div style="mask-image:none !important;mask:'
            'linear-gradient(transparent,transparent)">'
            'no stable release</div>',
        '<div style="color:transparent;-webkit-text-fill-color:'
            'red !important;-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background:linear-gradient(red,red) 0 0/cover text;'
            'color:transparent">no stable release</div>',
        '<div style="background:linear-gradient(red,red) 0 0/contain text;'
            'color:transparent">no stable release</div>',
        '<div style="background-clip:text !important;'
            'background:linear-gradient(red,red);color:transparent">'
            'no stable release</div>',
        '<div style="mask-composite:add !important;'
            '-webkit-mask-composite:destination-out;'
            'mask-image:linear-gradient(red,red)">no stable release</div>',
        '<div style="mask-image:linear-gradient(transparent,transparent) '
            '!important foo">no stable release</div>',
        '<div style="scale:-1">no stable release</div>',
        '<div style="scale:0.02">no stable release</div>',
        '<div style="filter:opacity(0.5)">no stable release</div>',
        '<div style="rotate:var(--x,0) 0 1 90deg">no stable release</div>',
        '<div style="font:caption">no stable release</div>',
        '<div style="background-image:linear-gradient(transparent,'
            'transparent),linear-gradient(transparent,transparent),'
            'linear-gradient(red,red);background-clip:text,padding-box;'
            'color:transparent">no stable release</div>',
        '<div style="mask:linear-gradient(transparent,transparent) '
            '0 0/0 0,linear-gradient(transparent,transparent) 0 0/0 0">'
            'no stable release</div>',
        // Reset clip !important vs longhand: keputusan
        // semantik eksplisit gate (pin lama review62/64) —
        // longhand clip:text eksplisit sesudah shorthand
        // !important tanpa token clip adalah rescue
        // terlihat, dinyatakan bukan semantik CSS penuh.
        '<div style="background:linear-gradient(red,red) !important;'
            'background-clip:text;color:transparent">'
            'no stable release</div>',
        '<div style="opacity:0.02">no stable release</div>',
        '<div style="zoom:0.02">no stable release</div>',
        // Siklus69 jarum69: 10 bentuk terlihat (2 salah
        // dibuang merah bang invalid ekor scale/transform;
        // 8 pin hijau string/math/sumbu z calc).
        '<div style="content:\';\';background:'
            'linear-gradient(red,red) text;color:transparent">'
            'no stable release</div>',
        '<div style="font-family:\'!;\';background:red text;'
            'color:transparent">no stable release</div>',
        '<div style="scale:0 !important foo">'
            'no stable release</div>',
        '<div style="opacity:calc(0) !important foo">'
            'no stable release</div>',
        '<div style="transform:scale(0) !important foo">'
            'no stable release</div>',
        '<div style="background:url(\'!important\');color:red">'
            'no stable release</div>',
        '<div style="rotate:0 0 calc(1) 90deg">'
            'no stable release</div>',
        '<div style="scale:min(1,2)">no stable release</div>',
        '<div style="opacity:max(0,1)">no stable release</div>',
        '<div style="rotate:x min(45deg,90deg)">'
            'no stable release</div>',
        // Siklus70 jarum70: 10 bentuk terlihat (pin math
        // round/mod/rem/sign persis + bersarang calc/min +
        // bang escape/string tak tertutup).
        '<div style="scale:round(0.6,1)">no stable release</div>',
        '<div style="scale:round(up,0.1,1)">'
            'no stable release</div>',
        '<div style="opacity:mod(0.5,1)">no stable release</div>',
        '<div style="scale:rem(3,2)">no stable release</div>',
        '<div style="scale:sign(2)">no stable release</div>',
        '<div style="rotate:x round(down,45deg,90deg)">'
            'no stable release</div>',
        '<div style="scale:calc(min(1,2))">no stable release</div>',
        '<div style="scale:min(calc(1),2)">no stable release</div>',
        '<div style="content:\'\\\';opacity:0\';color:red">'
            'no stable release</div>',
        '<div style="font-family:\'a;opacity:0">'
            'no stable release</div>',
        // Siklus71 jarum71: 12 bentuk terlihat (pin math
        // abs/hypot/sqrt/pow/log/exp persis + bersarang
        // calc/min + round strategi eksplisit).
        '<div style="scale:abs(-1)">no stable release</div>',
        '<div style="scale:hypot(3,4)">no stable release</div>',
        '<div style="scale:sqrt(1)">no stable release</div>',
        '<div style="scale:pow(2,0)">no stable release</div>',
        '<div style="scale:pow(0,0)">no stable release</div>',
        '<div style="opacity:log(10,10)">no stable release</div>',
        '<div style="scale:exp(0)">no stable release</div>',
        '<div style="scale:abs(-0.5)">no stable release</div>',
        '<div style="rotate:x hypot(30deg,40deg)">'
            'no stable release</div>',
        '<div style="scale:round(nearest,0.6,1)">'
            'no stable release</div>',
        '<div style="scale:calc(abs(-1))">'
            'no stable release</div>',
        '<div style="opacity:min(exp(0),1)">'
            'no stable release</div>',
        // Siklus72 jarum72: 12 bentuk terlihat (pin math
        // trigonometri persis + log basis sah + bersarang).
        '<div style="scale:sin(90deg)">no stable release</div>',
        '<div style="scale:cos(0deg)">no stable release</div>',
        '<div style="scale:tan(45deg)">no stable release</div>',
        '<div style="rotate:x asin(0)">'
            'no stable release</div>',
        '<div style="rotate:x acos(1)">'
            'no stable release</div>',
        '<div style="rotate:x atan(0)">'
            'no stable release</div>',
        '<div style="rotate:x atan2(0,1)">'
            'no stable release</div>',
        '<div style="rotate:x atan(1)">'
            'no stable release</div>',
        '<div style="opacity:log(100,10)">'
            'no stable release</div>',
        '<div style="scale:calc(cos(0deg))">'
            'no stable release</div>',
        '<div style="opacity:min(sin(90deg),1)">'
            'no stable release</div>',
        '<div style="scale:cos(0.5turn)">'
            'no stable release</div>',
        // Siklus73 jarum73: 12 bentuk terlihat (2 salah dibuang
        // merah escape hex string/url, 10 pin hijau; escape hex
        // di dalam string/url bukan struktur deklarasi +
        // pin bang invalid/nama properti/composite net).
        '<div style="content:\'\\27;opacity:0\'">'
            'no stable release</div>',
        '<div style="content:\'x\\3b opacity:0\\3b y\'">'
            'no stable release</div>',
        '<div style=\'content:"\\22;opacity:0"\'>'
            'no stable release</div>',
        '<div style="background:url(x\\3b opacity:0\\3b y);color:red">'
            'no stable release</div>',
        '<div style="content:\'\\21 important\';color:red">'
            'no stable release</div>',
        '<div style="scale:0 \\21 foo">no stable release</div>',
        '<div style="scale:0 !\\69 mportantx">'
            'no stable release</div>',
        '<div style="\\73cale:0">no stable release</div>',
        '<div style="transform:scale(2) scale(0.5)">'
            'no stable release</div>',
        '<div style="scale:2;transform:scale(0.5)">'
            'no stable release</div>',
        '<div style="scale:0.2;transform:scale(0.2)">'
            'no stable release</div>',
        '<div style="rotate:x 42deg;transform:rotateX(42deg)">'
            'no stable release</div>',
        // Siklus73 jarum74: 12 bentuk terlihat pin composite
        // net/product/sum di atas ambang + duplikat per-
        // deklarasi (bukan product semua duplikat).
        '<div style="translate:-40px 0;transform:translateX(-40em)">'
            'no stable release</div>',
        '<div style="translate:-60px 0;transform:translateX(60%)">'
            'no stable release</div>',
        '<div style="transform:matrix(0.1,0,0,1,0,0) scale(2)">'
            'no stable release</div>',
        '<div style="transform:matrix(1,0,0,1,-60,0) '
            'translateX(60px)">no stable release</div>',
        '<div style="transform:skewX(42deg) skewX(42deg)">'
            'no stable release</div>',
        '<div style="transform:matrix(1,1,0,1,0,0) skewY(39deg)">'
            'no stable release</div>',
        '<div style="scale:0.1;scale:0.1;transform:scale(1)">'
            'no stable release</div>',
        '<div style="transform:scale(2) scale(0.5);'
            'transform:scale(1)">no stable release</div>',
        '<div style="zoom:0.2;scale:0.2">no stable release</div>',
        '<div style="zoom:2;transform:scale(0.5)">'
            'no stable release</div>',
        '<div style="opacity:0.2;filter:opacity(0.2)">'
            'no stable release</div>',
        '<div style="filter:opacity(0.5) opacity(0.5)">'
            'no stable release</div>',
        // Siklus74 jarum75: 12 bentuk terlihat (matrix
        // rotasi diag-nol salah dibuang merah, 11 pin
        // hijau product/singular di atas ambang).
        '<div style="opacity:0.2;-webkit-filter:opacity(0.2)">'
            'no stable release</div>',
        '<div style="-webkit-filter:opacity(0.5) opacity(0.5)">'
            'no stable release</div>',
        '<div style="-webkit-transform:scale(0.2) scale(0.2)">'
            'no stable release</div>',
        '<div style="scale:2;-webkit-transform:scale(0.5)">'
            'no stable release</div>',
        '<div style="transform:matrix(0,1,-1,0,0,0)">'
            'no stable release</div>',
        '<div style="transform:matrix(1,0.5,0.5,1,0,0)">'
            'no stable release</div>',
        '<div style="transform:matrix(0.2,0,0,0.2,0,0)">'
            'no stable release</div>',
        '<div style="zoom:0.2;opacity:0.2">'
            'no stable release</div>',
        '<div style="scale:2;opacity:0.5">'
            'no stable release</div>',
        '<div style="color:rgba(0,0,0,0.5);opacity:0.5">'
            'no stable release</div>',
        '<div style="color:rgb(0 0 0/50%);filter:opacity(0.5)">'
            'no stable release</div>',
        '<div style="transform:rotate(45deg) skewX(45deg)">'
            'no stable release</div>',
        // Siklus75 jarum76: 6 bentuk terlihat pin product
        // di atas ambang / siluet di latar terang.
        '<div style="background:#000;filter:brightness(0.5) '
            'brightness(0.5)">no stable release</div>',
        '<div style="background:#000;filter:brightness(0.2);'
            'opacity:0.5">no stable release</div>',
        '<div style="filter:contrast(0.5);opacity:0.5">'
            'no stable release</div>',
        '<div style="font-size:16px;zoom:0.5">'
            'no stable release</div>',
        '<div style="font-size:2px;zoom:0.5">'
            'no stable release</div>',
        '<div style="background:#fff;filter:brightness(0.2) '
            'brightness(0.2)">no stable release</div>',
        // Siklus76 jarum77: 7 bentuk terlihat pin
        // perspective/z/w di atas ambang (pin var salah
        // dibuang merah: var fail-closed jalur lama).
        '<div style="transform:perspective(100px) '
            'translateZ(-99px)">no stable release</div>',
        '<div style="transform:scale3d(1,1,0)">'
            'no stable release</div>',
        '<div style="perspective:1px">'
            'no stable release</div>',
        '<div style="transform:translateZ(-99px)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,0,'
            '0,0,1,0,0,0,0,1)">no stable release</div>',
        '<div style="transform:perspective(100px) '
            'translateZ(-50px)">no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,0,'
            '0,0,1,0,0,0,0,2)">no stable release</div>',
        // Siklus77 jarum78: 3 bentuk terlihat pin urutan
        // pipeline z (scaleZ/v11 sesudah translate tidak
        // menskalakan z yang sudah lewat; v11=1 x -50px
        // skala efektif ~1/50 di atas ambang).
        '<div style="transform:perspective(1px) '
            'translateZ(-1px) scaleZ(100)">'
            'no stable release</div>',
        '<div style="transform:translateZ(-1px) '
            'matrix3d(1,0,0,0,0,1,0,0,0,0,1,100,0,0,0,1)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,0,'
            '0,0,1,1,0,0,0,1) translateZ(-50px)">'
            'no stable release</div>',
        // Siklus78 jarum79: 4 pin terlihat product di atas
        // ambang (0,02/0,05) dan magnifikasi w tidak
        // menyembunyikan scale 0,1.
        '<div style="transform:scale(0.2) perspective(10px) '
            'translateZ(-90px)">no stable release</div>',
        '<div style="transform:scale(0.5) '
            'matrix3d(1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,10)">'
            'no stable release</div>',
        '<div style="transform:matrix(0.2,0,0,1,0,0) '
            'perspective(10px) translateZ(-90px)">'
            'no stable release</div>',
        '<div style="transform:scale(0.1) perspective(10px) '
            'translateZ(9px)">no stable release</div>',
        // Siklus79 jarum80: 5 pin terlihat w positif/
        // magnifikasi + product alpha/font di atas ambang;
        // alt cermin negatif saja tidak menyembunyikan.
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,0,'
            '0,0,1,1,0,0,0,1) translateZ(2px)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,0,'
            '0,0,1,-1,0,0,0,1) translateZ(0.5px)">'
            'no stable release</div>',
        '<div style="opacity:0.2;transform:'
            'perspective(10px) translateZ(-90px)">'
            'no stable release</div>',
        '<div style="opacity:0.1;transform:'
            'perspective(10px) translateZ(-40px)">'
            'no stable release</div>',
        '<div style="font-size:4px;transform:'
            'perspective(10px) translateZ(-90px)">'
            'no stable release</div>',
        // Siklus80 jarum81: 5 pin terlihat foreshorten
        // product di atas ambang (0,1 x cos84=0,01045).
        '<div style="opacity:0.1;transform:rotateX(84deg)">'
            'no stable release</div>',
        '<div style="transform:scale(0.1) rotateX(84deg)">'
            'no stable release</div>',
        '<div style="font-size:3px;transform:rotateX(84deg)">'
            'no stable release</div>',
        '<div style="opacity:0.5;transform:rotateX(60deg) '
            'rotateY(60deg)">no stable release</div>',
        '<div style="transform:perspective(10px) '
            'translateZ(-90px) rotateX(60deg)">'
            'no stable release</div>',
        // Siklus81 jarum82: 6 pin terlihat sumbu campuran
        // (product di atas ambang; u_z besar faktor area
        // cos+u_z^2(1-cos) mendekati 1; sumbu z murni
        // dalam bidang; 84deg sendiri di luar edge-on).
        '<div style="opacity:0.1;transform:'
            'rotate3d(1,1,0,84deg)">no stable release</div>',
        '<div style="opacity:0.09;transform:'
            'rotate3d(1,0,1,84deg)">no stable release</div>',
        '<div style="transform:rotate3d(0,0,1,90deg)">'
            'no stable release</div>',
        '<div style="opacity:0.5;transform:'
            'rotate3d(1,1,0,60deg)">no stable release</div>',
        '<div style="font-size:3px;transform:'
            'rotate3d(1,1,0,84deg)">no stable release</div>',
        '<div style="transform:rotate3d(1,1,0,84deg)">'
            'no stable release</div>',
        // Siklus82 jarum83: 6 pin terlihat pipeline
        // rotate/pw (urutan terbalik perspective dulu;
        // rotate sumbu-z Rzz=1; u_z^2=0,5 sudut 90
        // Rzz=0,5 pz separuh; matrix3d rotasi campuran
        // 84deg singular-min 0,104 x alpha 0,1 di atas
        // ambang; pw positif skala wajar).
        '<div style="transform:translateZ(5px) '
            'scaleZ(10) perspective(10px)">'
            'no stable release</div>',
        '<div style="transform:perspective(10px) '
            'rotateX(180deg) translateZ(-5px)">'
            'no stable release</div>',
        '<div style="transform:perspective(10px) '
            'rotate3d(0,0,1,180deg) translateZ(-50px)">'
            'no stable release</div>',
        '<div style="transform:perspective(10px) '
            'rotate3d(1,0,1,90deg) translateZ(-50px)">'
            'no stable release</div>',
        '<div style="opacity:0.1;transform:'
            'matrix3d(0.552,0.448,-0.703,0,0.448,0.552,'
            '0.703,0,0.703,-0.703,0.1045,0,0,0,0,1)">'
            'no stable release</div>',
        '<div style="transform:perspective(10px) '
            'rotateX(60deg) translateZ(-50px)">'
            'no stable release</div>',
        // Siklus83 jarum84: pin terlihat z akhir di atas
        // -100, urutan individual benar (rotate membalik
        // sebelum translate individual), translate-z
        // individual sendiri pin lama, matrix3d v2 tanpa
        // v11 ortografik / product di bawah ambang.
        '<div style="translate:0 0 -9999px">'
            'no stable release</div>',
        '<div style="scale:1 1 10;transform:'
            'translateZ(-5px)">no stable release</div>',
        '<div style="rotate:x 180deg;transform:'
            'translateZ(50px)">no stable release</div>',
        '<div style="translate:0 0 -40px;transform:'
            'translateZ(-50px)">no stable release</div>',
        '<div style="translate:0 0 -90px;rotate:x 180deg;'
            'transform:translateZ(-40px)">'
            'no stable release</div>',
        '<div style="scale:1 1 0;transform:'
            'translateZ(-50px)">no stable release</div>',
        '<div style="transform:matrix3d(1,0,100,0,0,1,0,0,'
            '0,0,1,0,0,0,0,1)">no stable release</div>',
        '<div style="transform:matrix3d(1,0,1,0,0,1,0,0,'
            '0,0,1,1,0,0,0,1)">no stable release</div>',
        // Siklus84 jarum85 pin terlihat: v3/v7 di bawah
        // ambang, perspective di KANAN matrix (bekerja
        // sebelum matrix, z masih 0), |v2|/d di bawah
        // ambang.
        '<div style="transform:matrix3d(1,0,0,1,0,1,0,1,'
            '0,0,1,0,0,0,0,1)">no stable release</div>',
        '<div style="transform:matrix3d(1,0,100,0,0,1,0,0,'
            '0,0,1,0,0,0,0,1) perspective(1px)">'
            'no stable release</div>',
        '<div style="transform:perspective(100px) '
            'matrix3d(1,0,100,0,0,1,0,0,0,0,1,0,0,0,0,1)">'
            'no stable release</div>',
        // Siklus85 jarum86 pin terlihat: scale di KIRI
        // matrix bekerja sesudah matrix (extent masuk
        // matrix utuh), product di bawah ambang, scale
        // sumbu silang tidak memperbesar extent sumbu
        // v3/v7, scale individual di luar transform list.
        '<div style="transform:scale(10) '
            'matrix3d(1,0,0,1,0,1,0,0,0,0,1,0,0,0,0,1)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,1,0,1,0,0,'
            '0,0,1,0,0,0,0,1) scale(2)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,1,0,1,0,0,'
            '0,0,1,0,0,0,0,1) scaleY(10)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,1,'
            '0,0,1,0,0,0,0,1) scaleX(10)">'
            'no stable release</div>',
        '<div style="scale:10;transform:'
            'matrix3d(1,0,0,1,0,1,0,0,0,0,1,0,0,0,0,1)">'
            'no stable release</div>',
        // Siklus86 jarum87 pin terlihat: gradient efektif
        // di bawah ambang (skew80 v3=1 -> 5,76; skew45
        // v3=2 -> 2,83), skew di KIRI matrix tidak masuk
        // extent, urutan rotate/scale kanan yang gradient
        // baris-x-nya 1, matrix kanan product di bawah
        // ambang.
        '<div style="transform:matrix3d(1,0,0,1,0,1,0,0,'
            '0,0,1,0,0,0,0,1) skewX(80deg)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,2,0,1,0,0,'
            '0,0,1,0,0,0,0,1) skewX(45deg)">'
            'no stable release</div>',
        '<div style="transform:skewX(80deg) '
            'matrix3d(1,0,0,2,0,1,0,0,0,0,1,0,0,0,0,1)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,1,0,1,0,0,'
            '0,0,1,0,0,0,0,1) rotate(90deg) scaleX(10)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,1,0,1,0,0,'
            '0,0,1,0,0,0,0,1) matrix(2,0,0,1,0,0)">'
            'no stable release</div>',
        // Siklus87 jarum88 pin terlihat: gradient w/z
        // eksak di bawah ambang, rotateX di KIRI matrix
        // (extent masuk matrix z=0), matrix kanan v2
        // kecil, perspective x v10 kecil.
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,0,'
            '0,0,1,1,0,0,0,1) rotateX(80deg)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,0,'
            '0,0,1,20,0,0,0,1) rotateX(10deg)">'
            'no stable release</div>',
        '<div style="transform:rotateX(80deg) '
            'matrix3d(1,0,0,0,0,1,0,0,0,0,1,20,0,0,0,1)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,0,'
            '0,0,1,1,0,0,0,1) '
            'matrix3d(1,0,2,0,0,1,0,0,0,0,1,0,0,0,0,1)">'
            'no stable release</div>',
        '<div style="transform:perspective(1px) '
            'matrix3d(1,0,0,0,0,1,0,0,0,0,2,0,0,0,0,1) '
            'rotateX(80deg)">no stable release</div>',
        // Siklus88 jarum89 pin terlihat: w pusat di
        // bawah 100 (50, 0,04x200=8), translasi kanan
        // tanpa v3/v7/v11, translateX kiri matrix
        // (di luar, w sudah dihitung).
        '<div style="transform:matrix3d(1,0,0,1,0,1,0,0,'
            '0,0,1,0,0,0,0,1) translateX(50px)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0.04,0,1,0,0,'
            '0,0,1,0,0,0,0,1) translateX(200px)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,0,'
            '0,0,1,0,0,0,0,1) translateX(200px)">'
            'no stable release</div>',
        '<div style="transform:translateX(200px) '
            'matrix3d(1,0,0,1,0,1,0,0,0,0,1,0,0,0,0,1)">'
            'no stable release</div>',
        // Siklus89 jarum90 pin terlihat: gradient induk
        // di bawah ambang (100/100=1), perspective
        // properti se-elemen tidak berlaku ke diri
        // sendiri, cucu bukan anak langsung, sibling
        // sesudah induk tertutup, perspective:none induk.
        '<div style="perspective:100px"><div style="transform:'
            'matrix3d(1,0,100,0,0,1,0,0,0,0,1,0,0,0,0,1)">'
            'no stable release</div></div>',
        '<div style="perspective:1px;transform:'
            'matrix3d(1,0,100,0,0,1,0,0,0,0,1,0,0,0,0,1)">'
            'no stable release</div>',
        '<div style="perspective:1px"><div><div '
            'style="transform:matrix3d(1,0,100,0,0,1,0,0,'
            '0,0,1,0,0,0,0,1)">no stable release</div>'
            '</div></div>',
        '<div style="perspective:1px"></div>'
            '<div style="transform:matrix3d(1,0,100,0,0,1,'
            '0,0,0,0,1,0,0,0,0,1)">no stable release</div>',
        '<div style="perspective:none"><div style="transform:'
            'matrix3d(1,0,100,0,0,1,0,0,0,0,1,0,0,0,0,1)">'
            'no stable release</div></div>',
        // Siklus90 jarum91 pin terlihat: w induk di bawah
        // ambang, translate-z individual tanpa induk
        // ortografik, scale-z individual gradient kecil,
        // scale-x individual tidak memperbesar v2 (di luar
        // transform list), cucu/sibling individual.
        '<div style="perspective:1px"><div style="translate:'
            '0 0 -50px">no stable release</div></div>',
        '<div style="perspective:100px"><div style="translate:'
            '0 0 -99px">no stable release</div></div>',
        '<div style="translate:0 0 -99px">'
            'no stable release</div>',
        '<div style="perspective:1px"><div style="scale:1 1 2;'
            'transform:matrix3d(1,0,1,0,0,1,0,0,0,0,1,0,0,0,0,1)">'
            'no stable release</div></div>',
        '<div style="perspective:1px"><div style="scale:10 1;'
            'transform:matrix3d(1,0,1,0,0,1,0,0,0,0,1,0,0,0,0,1)">'
            'no stable release</div></div>',
        '<div style="perspective:1px"><div><div style="translate:'
            '0 0 -99px">no stable release</div></div></div>',
        '<div style="perspective:1px"></div>'
            '<div style="translate:0 0 -99px">'
            'no stable release</div>',
        // Siklus91 jarum92 pin terlihat: gradient w induk
        // di bawah ambang, rotate dalam bidang, tanpa
        // induk, scale-x tidak memperbesar extent y
        // rotate-x, cucu rotate bukan anak langsung.
        '<div style="perspective:1px"><div style="rotate:'
            'x 45deg">no stable release</div></div>',
        '<div style="perspective:0.05px"><div style="rotate:'
            '45deg">no stable release</div></div>',
        '<div style="rotate:x 45deg">no stable release</div>',
        '<div style="perspective:0.1px"><div style="scale:10 1;'
            'rotate:x 45deg">no stable release</div></div>',
        '<div style="perspective:0.05px"><div><div style="rotate:'
            'x 45deg">no stable release</div></div></div>',
        // Siklus92 jarum93 pin terlihat: zoom kecil
        // gradient di bawah ambang, zoom mengecilkan
        // extent di bawah ambang induk d kecil, tanpa
        // induk, w translate-z x zoom di bawah 100,
        // cucu zoom bukan anak langsung.
        '<div style="perspective:1px"><div style="zoom:2;'
            'rotate:x 45deg">no stable release</div></div>',
        '<div style="perspective:0.05px"><div style="zoom:0.1;'
            'rotate:x 45deg">no stable release</div></div>',
        '<div style="zoom:20;rotate:x 45deg">'
            'no stable release</div>',
        '<div style="perspective:1px"><div style="zoom:100;'
            'translate:0 0 -0.5px">no stable release'
            '</div></div>',
        '<div style="perspective:1px"><div><div style="zoom:20;'
            'rotate:x 45deg">no stable release</div></div></div>',
        // Siklus93 jarum94 pin terlihat: w pusat x zoom
        // di bawah 100, zoom kecil mengecilkan offset
        // matrix/translateZ di bawah ambang induk,
        // tanpa induk ortografik, cucu bukan anak
        // langsung.
        '<div style="perspective:1px"><div style="zoom:100;'
            'transform:translateZ(-0.5px)">no stable release'
            '</div></div>',
        '<div style="perspective:1px"><div style="zoom:0.5;'
            'transform:matrix3d(1,0,0,0,0,1,0,0,0,0,1,0,'
            '0,0,-50,1)">no stable release</div></div>',
        '<div style="perspective:1px"><div style="zoom:0.5;'
            'transform:translateZ(-50px)">no stable release'
            '</div></div>',
        '<div style="zoom:100;transform:translateZ(-0.99px)">'
            'no stable release</div>',
        '<div style="perspective:1px"><div><div style="'
            'zoom:100;transform:translateZ(-0.99px)">'
            'no stable release</div></div></div>',
        // Siklus94 jarum95 pin terlihat: w gradient
        // suffix x v15 di bawah 10 (z kanan kecil,
        // v15 kecil, d besar, rotateX landai).
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,0,'
            '0,0,1,0,0,0,0,10) perspective(1px) '
            'matrix3d(1,0,0.5,0,0,1,0,0,0,0,1,0,0,0,0,1)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,0,'
            '0,0,1,0,0,0,0,1.5) perspective(1px) '
            'matrix3d(1,0,5,0,0,1,0,0,0,0,1,0,0,0,0,1)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,0,'
            '0,0,1,0,0,0,0,10) perspective(100px) '
            'matrix3d(1,0,5,0,0,1,0,0,0,0,1,0,0,0,0,1)">'
            'no stable release</div>',
        '<div style="transform:matrix3d(1,0,0,0,0,1,0,0,'
            '0,0,1,0,0,0,0,10) perspective(1px) '
            'rotateX(10deg)">no stable release</div>',
        // Siklus95 jarum96 pin terlihat: perspective
        // induk var tak teresolusi + anak polos tanpa
        // z, fallback var besar, --d terdefinisi besar.
        '<div style="perspective:var(--d)">'
            'no stable release</div>',
        '<div style="perspective:var(--d,100px)"><div style="'
            'transform:translateZ(-0.99px)">'
            'no stable release</div></div>',
        '<div style="--d:100px;perspective:var(--d)"><div style="'
            'transform:translateZ(-0.99px)">'
            'no stable release</div></div>',
        // Jarum review58 #1 arah terlihat: bersarang alpha
        // sebagian, mask-mode match-source/auto (gradien =
        // alpha, hitam opak), mask-composite add union,
        // strip alpha-nol tidak menelan stop opak sesudahnya.
        '<div style="color:color-mix(in srgb,rgb(255 0 0/50%) '
            '100%,transparent 0%)">no stable release</div>',
        '<div style="color:light-dark(rgb(255 0 0),blue)">'
            'no stable release</div>',
        '<div style="mask-mode:match-source;mask-image:'
            'linear-gradient(black,black)">no stable release</div>',
        '<div style="mask-mode:auto;mask-image:'
            'linear-gradient(black,black)">no stable release</div>',
        '<div style="mask-composite:add;mask-image:'
            'linear-gradient(red,red),'
            'linear-gradient(transparent,transparent)">'
            'no stable release</div>',
        '<div style="background:linear-gradient(color-mix(in srgb,'
            'transparent 100%,red 0%),red);background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        // Jarum review59 #1 arah terlihat: komentar tengah
        // token memecah ident/fungsi (invalid, dibuang
        // browser), bobot negatif invalid, bobot >100% opak,
        // implisit 10% opak, alpha sebagian bersarang,
        // kurung ekstra pada color invalid.
        '<div style="color:trans/**/parent">no stable release</div>',
        '<div style="color:color-mix/**/(in srgb,transparent 100%,'
            'red 0%)">no stable release</div>',
        '<div style="color:color-mix(in srgb,red -50%,transparent '
            '150%)">no stable release</div>',
        '<div style="color:color-mix(in srgb,red 150%,transparent '
            '0%)">no stable release</div>',
        '<div style="color:color-mix(in srgb,transparent 90%,red)">'
            'no stable release</div>',
        '<div style="color:color-mix(in srgb,color-mix(in srgb,red '
            '100%,transparent 0%) 50%,transparent 50%)">'
            'no stable release</div>',
        '<div style="color:rgb(from red r g b/50%)">'
            'no stable release</div>',
        '<div style="background-image:linear-gradient(red,red);'
            'filter:brightness(0)">no stable release</div>',
        '<div style="color:color-mix(in srgb,transparent 100%,'
            'red 0%))">no stable release</div>',
        '<div style="color:rgba(0,0,0,0.5)">no stable release</div>',
        '<div style="color:#000f">no stable release</div>',
        '<div style="color:#000000ff">no stable release</div>',
        '<div style="-webkit-text-fill-color:red">'
            'no stable release</div>',
        // Jarum review60 #1 arah terlihat: layer opak
        // terang di atas gelap/abu, shorthand sesudah
        // background-image menang, gradien gelap-terang
        // sebagian, alpha calc/var sebagian, komponen var
        // color-mix opak, mask shorthand mereset composite,
        // mask none + composite, mask add/satu layer exclude.
        '<div style="background-image:linear-gradient(red,red),'
            'linear-gradient(rgb(0,0,0),rgb(0,0,0));'
            'filter:brightness(0)">no stable release</div>',
        '<div style="background-image:linear-gradient(#000,#000);'
            'background:red;filter:brightness(0)">'
            'no stable release</div>',
        '<div style="background:#000;background-image:'
            'linear-gradient(red,red);filter:brightness(0)">'
            'no stable release</div>',
        '<div style="background-image:linear-gradient(red,red);'
            'background-color:#000;filter:brightness(0)">'
            'no stable release</div>',
        '<div style="background-image:linear-gradient(red,red),'
            'linear-gradient(#808080,#808080);filter:contrast(0)">'
            'no stable release</div>',
        '<div style="background:linear-gradient(#000,#fff);'
            'filter:brightness(0)">no stable release</div>',
        '<div style="color:rgb(from red r g b/calc(50%))">'
            'no stable release</div>',
        '<div style="color:rgb(from red r g b/var(--a,0.5))">'
            'no stable release</div>',
        '<div style="color:color-mix(in srgb,var(--c,red) 100%,'
            'transparent 0%)">no stable release</div>',
        '<div style="color:color-mix(in srgb,var(--c,transparent),'
            'red 100%)">no stable release</div>',
        '<div style="mask-composite:exclude;mask:'
            'linear-gradient(red,red),linear-gradient(red,red)">'
            'no stable release</div>',
        '<div style="mask:none;mask-composite:exclude">'
            'no stable release</div>',
        '<div style="mask:linear-gradient(red,red) add,'
            'linear-gradient(transparent,transparent)">'
            'no stable release</div>',
        '<div style="mask:linear-gradient(red,red) exclude">'
            'no stable release</div>',
        '<div style="background:rgb(from red r g b/calc(50%));'
            'background-clip:text;-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        // Jarum review61 #1 arah terlihat: cascade mask
        // terakhir menang, alpha var satu stop tidak
        // membuang stop opak se-gradien, url di bawah
        // gradien opak, composite add terakhir menang,
        // color-mix bersarang alpha var teresolusi opak,
        // operator add di layer tengah.
        '<div style="mask-image:linear-gradient(transparent,'
            'transparent);mask-image:linear-gradient(red,red)">'
            'no stable release</div>',
        '<div style="mask:linear-gradient(transparent,transparent);'
            'mask-image:linear-gradient(red,red)">'
            'no stable release</div>',
        '<div style="mask:linear-gradient(rgb(from red '
            'r g b/var(--a)),red)">no stable release</div>',
        '<div style="background-image:linear-gradient(rgb(from red '
            'r g b/var(--a)),red);filter:brightness(0)">'
            'no stable release</div>',
        '<div style="background-image:linear-gradient(red,red),'
            'url(x.png);filter:brightness(0)">'
            'no stable release</div>',
        '<div style="mask-composite:exclude;mask-image:'
            'linear-gradient(red,red),linear-gradient(red,red);'
            'mask-composite:add">no stable release</div>',
        '<div style="background:color-mix(in srgb,rgb(from red '
            'r g b/var(--a,1)) 100%,transparent 0%);'
            'background-clip:text;-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="mask:linear-gradient(red,red),'
            'linear-gradient(red,red) add,'
            'linear-gradient(transparent,transparent)">'
            'no stable release</div>',
        '<div style="background:rgb(from red r g b/var(--a));'
            'background:red;background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        // Jarum review62 #1 arah terlihat: !important
        // rescue lama menang, shorthand clip text,
        // calc/var-fallback/radial/conic per-stop opak,
        // -webkit-mask vs mask, mask multi-layer cascade,
        // text-shadow multi rescue sah.
        '<div style="background:red!important;background:'
            'rgb(from red r g b/var(--a));background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="mask-image:linear-gradient(red,red)'
            '!important;mask-image:linear-gradient(transparent,'
            'transparent)">no stable release</div>',
        '<div style="color:transparent;text-shadow:0 0 red'
            '!important;text-shadow:none">'
            'no stable release</div>',
        '<div style="color:transparent;'
            '-webkit-text-fill-color:red!important;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background:red!important;background:#000;'
            'filter:brightness(0)">no stable release</div>',
        '<div style="mask-composite:add!important;'
            'mask-composite:exclude;mask-image:'
            'linear-gradient(red,red),linear-gradient(red,red)">'
            'no stable release</div>',
        '<div style="background:red text!important;'
            'background-clip:padding-box;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background:red text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background:linear-gradient(red,red) '
            'center/cover no-repeat;background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="mask:linear-gradient(rgb(from red '
            'r g b/calc(1)),rgb(from blue r g b/calc(100%)))">'
            'no stable release</div>',
        '<div style="mask:linear-gradient(rgb(from red '
            'r g b/calc(var(--a))),red)">'
            'no stable release</div>',
        '<div style="mask:linear-gradient(rgb(from red '
            'r g b/var(--a,var(--b,1))),red)">'
            'no stable release</div>',
        '<div style="mask:radial-gradient(circle,rgb(from red '
            'r g b/var(--a)),red)">no stable release</div>',
        '<div style="mask:conic-gradient(from 45deg,'
            'rgb(from red r g b/var(--a)) 0 50%,red 50% 100%)">'
            'no stable release</div>',
        '<div style="-webkit-mask:linear-gradient(transparent,'
            'transparent);mask:linear-gradient(red,red)">'
            'no stable release</div>',
        '<div style="mask-image:linear-gradient(transparent,'
            'transparent),linear-gradient(transparent,'
            'transparent);mask-image:linear-gradient(red,red)">'
            'no stable release</div>',
        '<div style="color:transparent;'
            'text-shadow:0 0 transparent,0 0 red">'
            'no stable release</div>',
        '<div style="background-image:linear-gradient('
            'rgb(from red r g b/calc(var(--a))),red);'
            'filter:brightness(0)">no stable release</div>',
        '<div style="mask:linear-gradient(rgb(from red '
            'r g b/var(--a,var(--b))),red)">'
            'no stable release</div>',
        // Jarum review63 #1 arah terlihat: cermin dua
        // !important, sintaks spasi/kapital/komentar,
        // -webkit-mask, clip longhand, mask shorthand
        // composite kalah longhand penting / shorthand
        // penting mereset composite biasa / dua penting
        // terakhir add, background-color !important di
        // bawah layer opak dan menang atas shorthand,
        // shorthand kalah layer position/size/repeat/
        // origin tetap clip longhand + layer pemenang.
        '<div style="background:rgb(from red r g b/var(--a))'
            '!important;background:red!important;'
            'background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="mask-image:linear-gradient(transparent,'
            'transparent)!important;mask-image:'
            'linear-gradient(red,red)!important">'
            'no stable release</div>',
        '<div style="color:transparent;text-shadow:none'
            '!important;text-shadow:0 0 red!important">'
            'no stable release</div>',
        '<div style="color:transparent;'
            '-webkit-text-fill-color:transparent!important;'
            '-webkit-text-fill-color:red!important">'
            'no stable release</div>',
        '<div style="mask-composite:exclude!important;'
            'mask-composite:add!important;mask-image:'
            'linear-gradient(red,red),linear-gradient(red,red)">'
            'no stable release</div>',
        '<div style="background:red padding-box!important;'
            'background-clip:text!important;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="mask-image:linear-gradient(red,red) '
            '! important;mask-image:linear-gradient(transparent,'
            'transparent)">no stable release</div>',
        '<div style="mask-image:linear-gradient(red,red)'
            '!IMPORTANT;mask-image:linear-gradient(transparent,'
            'transparent)">no stable release</div>',
        '<div style="mask-image:linear-gradient(red,red)'
            '!/**/important;mask-image:'
            'linear-gradient(transparent,transparent)">'
            'no stable release</div>',
        '<div style="mask-image:linear-gradient(red,red)'
            '!important/**/;mask-image:'
            'linear-gradient(transparent,transparent)">'
            'no stable release</div>',
        '<div style="-webkit-mask:linear-gradient(red,red)'
            '!important;mask:linear-gradient(transparent,'
            'transparent)">no stable release</div>',
        '<div style="background:red padding-box;'
            'background-clip:text!important;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="mask:linear-gradient(red,red) exclude,'
            'linear-gradient(red,red) exclude;'
            'mask-composite:add!important">'
            'no stable release</div>',
        '<div style="mask:linear-gradient(red,red) add,'
            'linear-gradient(red,red) add!important;'
            'mask-composite:exclude">'
            'no stable release</div>',
        '<div style="mask:linear-gradient(red,red) exclude,'
            'linear-gradient(red,red) exclude!important;'
            'mask-composite:add!important">'
            'no stable release</div>',
        '<div style="mask:linear-gradient(red,red) exclude,'
            'linear-gradient(red,red) exclude;'
            'mask-composite:add">'
            'no stable release</div>',
        '<div style="background-image:linear-gradient(red,red);'
            'background-color:#000!important;'
            'filter:brightness(0)">'
            'no stable release</div>',
        '<div style="background:#000;'
            'background-color:red!important;'
            'filter:brightness(0)">'
            'no stable release</div>',
        '<div style="background-image:linear-gradient('
            'transparent,transparent);'
            'background-color:#000!important;'
            'background-color:red!important;'
            'filter:brightness(0)">'
            'no stable release</div>',
        '<div style="background:red center/cover no-repeat '
            'padding-box;background-image:'
            'linear-gradient(red,red);background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background:red center/cover no-repeat '
            'text;-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="mask:linear-gradient(red,red) '
            'center/cover no-repeat">'
            'no stable release</div>',
        '<div style="background:red center/0 0 text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background:transparent text;'
            'background-color:red!important;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="mask:linear-gradient(transparent,'
            'transparent);mask-size:0 0">'
            'no stable release</div>',
        // Jarum review64 #1 arah terlihat: asosiasi clip
        // per-layer (layer atas text opak), clip longhand
        // !important menang atas reset shorthand biasa,
        // shorthand text !important menang atas reset
        // shorthand biasa berikutnya, !important sampah
        // ekor invalid dibuang, -webkit-mask shorthand
        // mereset composite exclude longhand (pin), daftar
        // clip text pertama satu layer (pin).
        '<div style="background:linear-gradient(red,red) '
            'text,linear-gradient(blue,blue) padding-box;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background-clip:text!important;'
            'background:red;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background:red text!important;'
            'background:blue;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="mask-image:linear-gradient(red,red);'
            'mask-image:linear-gradient(transparent,'
            'transparent) !important foo">'
            'no stable release</div>',
        '<div style="mask-composite:exclude;'
            '-webkit-mask:linear-gradient(red,red),'
            'linear-gradient(red,red)">'
            'no stable release</div>',
        '<div style="background:linear-gradient(red,red);'
            'background-clip:text,padding-box;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        // width/height nol TANPA overflow:hidden: isi
        // meluber terlihat, bukan penyembunyian.
        '<div style="width:0;height:0">no stable release</div>',
        '<div style="max-height:100px">no stable release</div>',
        '<div style="clip:rect(0,100px,100px,0)">'
            'no stable release</div>',
        '<div style="clip-path:circle(50%)">no stable release</div>',
        '<div style="text-indent:-10px">no stable release</div>',
        '<div style="margin-left:-10px">no stable release</div>',
        '<div style="position:absolute;left:-50%">'
            'no stable release</div>',
        '<div style="transform:translateX(-10px)">'
            'no stable release</div>',
        '<div style="--o:1;opacity:var(--o)">no stable release</div>',
        '<div style="--d:block;display:var(--d)">no stable release</div>',
        '<div style="opacity:calc(1)">no stable release</div>',
        '<div style="opacity:calc(0.5)">no stable release</div>',
        '<div style="display&#58;block">no stable release</div>',
        '<div style="--color:transparent">no stable release</div>',
        // Jarum review52 #1 arah sebaliknya: nilai
        // terlihat sekelas bentuk baru tetap sah terlihat.
        // line-height:0/scaleZ(0) sendiri tidak
        // menyembunyikan teks datar; rotate(90deg) miring
        // tetap terbaca.
        '<div style="line-height:0">no stable release</div>',
        '<div style="font-size:12px;line-height:0">'
            'no stable release</div>',
        '<div style="filter:opacity(0.5)">no stable release</div>',
        '<div style="filter:blur(2px)">no stable release</div>',
        '<div style="filter:opacity(0.5)!important">'
            'no stable release</div>',
        '<div style="transform:rotateX(45deg)">'
            'no stable release</div>',
        '<div style="transform:rotate(90deg)">'
            'no stable release</div>',
        '<div style="transform:scaleZ(0)">no stable release</div>',
        '<div style="color:color-mix(in srgb, red 50%, transparent)">'
            'no stable release</div>',
        '<div style="color:rgb(0 0 0/50%)">no stable release</div>',
        '<div style="-webkit-text-fill-color:rgba(0,0,0,0.5)">'
            'no stable release</div>',
        '<div style="height:1px">no stable release</div>',
        '<div style="height:10px;overflow:hidden">'
            'no stable release</div>',
        '<div style="max-height:10px">no stable release</div>',
        '<div style="width:0;box-sizing:border-box;padding:0">'
            'no stable release</div>',
        '<div style="position:absolute;inset:0">'
            'no stable release</div>',
        '<div style="position:absolute;inset:-10px">'
            'no stable release</div>',
        '<div style="transform:translate(0,-10px)">'
            'no stable release</div>',
        '<div style="transform:translate(-10px,-10px)">'
            'no stable release</div>',
        '<div style="opacity:var(--a,var(--b,1))">'
            'no stable release</div>',
        '<div style="--o:1 !important;opacity:var(--o)">'
            'no stable release</div>',
        '<div style="display&#x3a;block">no stable release</div>',
        '<div style="transform:'
            'matrix3d(1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1)">'
            'no stable release</div>',
        '<div style="transform:scale3d(1,1,1)">'
            'no stable release</div>',
        '<div style="clip-path:polygon(0 0, 100% 0, 0 100%)">'
            'no stable release</div>',
        '<div style="width:calc(100px - 50px);overflow:hidden">'
            'no stable release</div>',
        '<div style="visibility:collapsex">no stable release</div>',
        // Jarum review53 #1 arah terlihat: brightness(0)
        // siluet hitam terlihat; color:transparent dengan
        // text-shadow opak terlihat via bayangan;
        // background-clip:text gradien + text-fill
        // transparent adalah teks gradien terlihat.
        '<div style="filter:brightness(0)">no stable release</div>',
        '<div style="color:transparent;text-shadow:0 0 0 #000">'
            'no stable release</div>',
        '<div style="background:linear-gradient(red,blue);'
            '-webkit-background-clip:text;background-clip:text;'
            '-webkit-text-fill-color:transparent">no stable release</div>',
        '<div style="transform:rotateY(50grad)">no stable release</div>',
        '<div style="transform:rotate3d(1,0,0,45deg)">'
            'no stable release</div>',
        '<div style="transform:translate3d(0,0,-10px)">'
            'no stable release</div>',
        '<div style="color:color-mix(in srgb, transparent, red)">'
            'no stable release</div>',
        '<div style="color:hwb(0 0% 0%/0.5)">no stable release</div>',
        '<div style="color:oklch(50% 0.1 0/50%)">no stable release</div>',
        '<div style="height:10px;overflow:clip">no stable release</div>',
        '<div style="position:absolute;inset:0 0 0 -10px">'
            'no stable release</div>',
        '<div style="margin-inline-start:-10px">no stable release</div>',
        '<div style="transform:translate(0,-10vh)">no stable release</div>',
        '<div style="mask-image:linear-gradient(red,red)">'
            'no stable release</div>',
        // Jarum review54 #1 arah terlihat kombinasi:
        // brightness(0) siluet tetap terlihat ber-opacity
        // sebagian; bayangan opak kecil (termasuk bayangan
        // kedua sesudah bayangan jauh) menyelamatkan;
        // background-clip:text ber-background opak/gradien
        // ber-stop opak adalah teks terlihat.
        '<div style="filter:brightness(0);opacity:0.5">'
            'no stable release</div>',
        '<div style="filter:brightness(0);color:transparent;'
            'text-shadow:0 0 0 #000">no stable release</div>',
        '<div style="color:transparent;text-shadow:2px 2px 0 #000">'
            'no stable release</div>',
        '<div style="color:transparent;'
            'text-shadow:-9999px 0 0 #000,0 0 0 #000">'
            'no stable release</div>',
        '<div style="background:red;background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background:linear-gradient(rgba(0,0,0,0),red);'
            'background-clip:text;-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="transform:translateZ(-10px)">'
            'no stable release</div>',
        '<div style="transform:translate3d(-10%,0,0)">'
            'no stable release</div>',
        '<div style="transform:rotateX(.1turn)">'
            'no stable release</div>',
        '<div style="mask-image:linear-gradient(rgba(0,0,0,0.5),'
            'rgba(0,0,0,0.5))">no stable release</div>',
        // Jarum review55 #1 arah terlihat: var terdefinisi
        // opak menyelamatkan rescue; gradien keluarga lain
        // ber-stop opak; rantai filter tanpa opacity-nol
        // (brightness siluet: asumsi latar terang README
        // dinyatakan, latar gelap sisa tertulis); mask
        // sebagian opak; rotate 80deg masih terbaca miring;
        // blur kecil; fill opak menang atas color
        // transparent (precedence -webkit-text-fill-color,
        // over-block lama); fill currentColor mewarisi
        // color opak; warna eksotis di luar daftar lama
        // (chartreuse) opak terbukti; translateZ -99px di
        // bawah ambang fail-closed -100px dinyatakan.
        '<div style="--x:red;color:transparent;'
            'text-shadow:0 0 0 var(--x)">no stable release</div>',
        '<div style="--x:red;background:linear-gradient(var(--x),'
            'var(--x));background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background:conic-gradient(transparent,red);'
            'background-clip:text;-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background:repeating-radial-gradient(red,blue);'
            'background-clip:text;-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="filter:brightness(0) contrast(1)">'
            'no stable release</div>',
        '<div style="filter:brightness(0) invert(0)">'
            'no stable release</div>',
        '<div style="filter:opacity(0.5) brightness(0)">'
            'no stable release</div>',
        '<div style="mask-image:linear-gradient(transparent,red,'
            'transparent)">no stable release</div>',
        '<div style="transform:rotateX(80deg)">'
            'no stable release</div>',
        '<div style="filter:blur(2px)">no stable release</div>',
        '<div style="color:transparent;'
            '-webkit-text-fill-color:red">no stable release</div>',
        '<div style="color:red;-webkit-text-fill-color:currentColor">'
            'no stable release</div>',
        '<div style="background:chartreuse;background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="color:transparent;'
            'text-shadow:0 0 0 chartreuse">no stable release</div>',
        '<div style="transform:translateZ(-99px)">'
            'no stable release</div>',
        // Jarum review56 #1 arah terlihat: gradien
        // ber-hint ber-stop opak tetap teks terlihat,
        // mask none/sebagian opak ber-hint, scale/skew/
        // rotate/blur di bawah ambang fail-closed yang
        // dinyatakan, brightness(0) siluet di latar
        // terang/merah, drop-shadow saja tidak
        // menyembunyikan teks opak.
        '<div style="background:linear-gradient(in oklab longer hue,'
            'red,blue);background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="background:conic-gradient(from 45deg,red,blue);'
            'background-clip:text;'
            '-webkit-text-fill-color:transparent">'
            'no stable release</div>',
        '<div style="mask:none">no stable release</div>',
        '<div style="mask-image:linear-gradient(in oklch,red,red)">'
            'no stable release</div>',
        '<div style="mask-image:radial-gradient(circle at center,'
            'transparent,red)">no stable release</div>',
        '<div style="transform:scale(50%)">no stable release</div>',
        '<div style="transform:skewX(45deg)">no stable release</div>',
        '<div style="transform:rotateX(84deg)">'
            'no stable release</div>',
        '<div style="filter:blur(4px)">no stable release</div>',
        '<div style="background:#fff;filter:brightness(0)">'
            'no stable release</div>',
        '<div style="background:red;filter:brightness(0)">'
            'no stable release</div>',
        '<div style="filter:drop-shadow(0 0 0 red)">'
            'no stable release</div>',
        '<div style="color:rgb(0 0 0/50%)">no stable release</div>',
        // Jarum review57 #1 arah terlihat: warna modern
        // alpha sebagian/opak, mask multi-layer satu opak,
        // mask alpha hitam, brightness/contrast terlihat.
        '<div style="color:oklch(0 0 0/50%)">no stable release</div>',
        '<div style="color:color-mix(in srgb,transparent 50%,'
            'red 50%)">no stable release</div>',
        '<div style="color:light-dark(red,blue)">'
            'no stable release</div>',
        '<div style="color:rgb(from red r g b/50%)">'
            'no stable release</div>',
        '<div style="mask-image:linear-gradient(transparent,'
            'transparent),linear-gradient(red,red)">'
            'no stable release</div>',
        '<div style="mask-mode:alpha;mask-image:'
            'linear-gradient(black,black)">no stable release</div>',
        '<div style="mask-image:linear-gradient(black,black)">'
            'no stable release</div>',
        '<div style="background:#000;filter:brightness(0.5)">'
            'no stable release</div>',
        '<div style="background:#fff;filter:contrast(0)">'
            'no stable release</div>',
        '<div style="background:hsl(0 0% 100%);filter:brightness(0)">'
            'no stable release</div>',
        '<div style="transform:rotateY(84deg)">no stable release</div>',
        '<div style="transform:matrix(1,0,0,1,0,0)">'
            'no stable release</div>',
        // Siklus66 pin terlihat: transform individual
        // non-nol / rotasi dalam bidang / zoom normal.
        '<div style="scale:1">no stable release</div>',
        '<div style="scale:50%">no stable release</div>',
        '<div style="rotate:90deg">no stable release</div>',
        '<div style="rotate:x 84deg">no stable release</div>',
        '<div style="translate:-10px">no stable release</div>',
        '<div style="zoom:1">no stable release</div>',
      ]) {
        if (!_visible(visible).contains('no stable release')) {
          visibleFailures.add(visible);
        }
      }
      expect(hiddenFailures.isEmpty && visibleFailures.isEmpty, isTrue,
          reason: 'tersembunyi lolos=$hiddenFailures '
              'terlihat dibuang=$visibleFailures');
      // Details terbuka memang terlihat pembaca.
      expect(
          _visible('<details open>no stable release</details>')
              .contains('no stable release'),
          isTrue);
      // Entitas HTML dirender pembaca sebagai teks: label
      // berentitas memang terlihat, jadi terhitung (review43 #1).
      expect(_visible('no stable&#32;release').contains('no stable release'),
          isTrue);
      expect(_visible('no stable&nbsp;release').contains('no stable release'),
          isTrue);
      // Jarum review44 #1: entitas hex dirender spasi; &Tab; tab
      // bukan spasi; double-encoded terlihat literal, bukan label.
      expect(_visible('no stable&#x20;release').contains('no stable release'),
          isTrue);
      expect(_visible('no stable&Tab;release').contains('no stable release'),
          isFalse,
          reason: 'tab bukan spasi: label persis tidak terlihat');
      expect(
          _visible('no stable&amp;#32;release').contains('no stable release'),
          isFalse,
          reason: 'double-encoded terlihat literal, bukan label');
    });

    test('AY12 gate: banned patterns match capital/whitespace variants', () {
      // Jarum review42 #2: varian kapitalisasi/spasi (awal kalimat,
      // baris terbungkus) tidak boleh mengelabui daftar banned.
      for (final list in [
        _ageGateBannedReadme,
        _ay12BannedDocs,
        _ay12BannedReadme,
        _ay12BannedSecurity,
      ]) {
        for (final banned in list) {
          final variant = banned.toUpperCase().replaceAll(' ', ' \n  ');
          expect(_bannedHits('x $variant y', list), contains(banned),
              reason: 'varian banned wajib terdeteksi: $banned');
        }
      }
    });

    test('AY12 gate: banned patterns match punctuation/entity variants',
        () {
      // Jarum review43 #4: hubung/underscore/slash/tanda baca,
      // entitas HTML, dan zero-width tidak boleh mengelabui
      // daftar banned; normalisasi melipat semuanya kedua sisi.
      for (final list in [
        _ageGateBannedReadme,
        _ay12BannedDocs,
        _ay12BannedReadme,
        _ay12BannedSecurity,
      ]) {
        for (final banned in list) {
          for (final variant in <String>[
            banned.replaceAll(' ', '-'),
            banned.replaceAll(' ', '_'),
            banned.replaceAll(' ', '&#32;'),
            banned.replaceAll(' ', '\u200b '),
            // Jarum review44 #1: en/em-dash, soft-hyphen, dan
            // bidi-control tidak boleh mengelabui daftar banned.
            banned.replaceAll(' ', '\u2013'),
            banned.replaceAll(' ', '\u2014'),
            banned.replaceAll(' ', '\u00ad '),
            banned.replaceAll(' ', '\u202a \u202c'),
            banned.replaceAll(' ', '\u2066 \u2069'),
          ]) {
            expect(_bannedHits('x $variant y', list), contains(banned),
                reason: 'varian banned wajib terdeteksi: $variant');
          }
        }
      }
    });

    test('license claim matches LICENSE file', () {
      expect(_readme().contains('GPL-3.0'), isTrue);
      final license = File('LICENSE').readAsStringSync();
      expect(license.contains('GNU GENERAL PUBLIC LICENSE'), isTrue);
      expect(license.contains('Version 3'), isTrue);
    });
  });
}
