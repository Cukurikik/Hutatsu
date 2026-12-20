// R29 — catch kosong jujur + ratchet yang hanya turun.
//
// Definisi terukur (lebih ketat dari hitungan mentah audit
// vc23832 = 296 `catch (...) {}`): catch Dart yang badannya
// kosong ATAU hanya komentar, sesudah komentar dan literal
// string dibuang (lexer yang sama dengan gate R21), berkas
// generated dilewati. Baseline sebelum R29: 560 di lib/.
// R29 memberi log diagnosable (ErrorReporting.warning dengan
// runtimeType + operasi + konteks, tanpa isi error) pada 113
// titik di 9 berkas, 1 komentar bukti aman (provider
// _onConsole: kegagalan logging tidak boleh merambat), dan
// komentar bukti pada 11 catch JS di dalam string hardening
// (seanime 8 + provider 3). Sesudah: 447.
//
// auth_cubit.dart (14) TIDAK disentuh R29 — wilayah R8 yang
// sedang berjalan di mesin lain; baseline-nya dikunci di sini
// agar tidak naik, dan R8 yang menurunkannya wajib menurunkan
// baseline ini.
//
// Ronde yang menurunkan hitungan wajib menurunkan baseline ke
// angka baru; menaikkan baseline hanya dengan alasan tertulis
// di laporan ronde.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const int kEmptyCatchBaseline = 447;

/// Baseline per berkas sasaran R29 sesudah ronde ini.
/// provider_manager 1 = komentar bukti _onConsole.
const Map<String, int> kEmptyCatchFileBaseline = <String, int>{
  'lib/core/download/download_manager.dart': 0,
  'lib/core/echo/echo_player.dart': 0,
  'lib/core/backup/sources_backup.dart': 0,
  'lib/core/kotatsu/kotatsu_extension_service.dart': 0,
  'lib/core/seanime/seanime_shim.dart': 0,
  'lib/core/cast/cast_controller.dart': 0,
  'lib/core/cache/media_cache.dart': 0,
  'lib/core/provider/provider_manager.dart': 1,
  'lib/features/companion/remote_session.dart': 0,
  'lib/core/notify/push_service.dart': 0,
  // Dependensi R8 (berjalan): jangan naik, turunkan di R8.
  'lib/features/auth/auth_cubit.dart': 14,
};

bool isGeneratedDart(String path) {
  final name = path.split('/').last;
  return name.endsWith('.g.dart') ||
      name.endsWith('.freezed.dart') ||
      name.endsWith('.gr.dart') ||
      name.endsWith('.mocks.dart');
}

/// Buang komentar dan literal string agar catch di komentar,
/// teks UI, atau JS di dalam string tidak terhitung sebagai
/// catch Dart (lexer yang sama dengan ratchet R21/dynamic).
String stripCommentsAndStrings(String src) {
  final out = StringBuffer();
  var i = 0;
  final n = src.length;
  while (i < n) {
    final c = src[i];
    final next = i + 1 < n ? src[i + 1] : '';
    if (c == '/' && next == '/') {
      while (i < n && src[i] != '\n') {
        i++;
      }
      continue;
    }
    if (c == '/' && next == '*') {
      var depth = 1;
      i += 2;
      while (i < n && depth > 0) {
        if (src[i] == '/' && i + 1 < n && src[i + 1] == '*') {
          depth++;
          i += 2;
        } else if (src[i] == '*' && i + 1 < n && src[i + 1] == '/') {
          depth--;
          i += 2;
        } else {
          i++;
        }
      }
      out.write(' ');
      continue;
    }
    final isRaw = c == 'r' && (next == "'" || next == '"');
    if (c == "'" || c == '"' || isRaw) {
      final quote = isRaw ? next : c;
      var j = isRaw ? i + 2 : i + 1;
      final triple =
          j + 1 < n && src[j] == quote && src[j + 1] == quote;
      if (triple) {
        j += 2;
        while (j < n) {
          if (src[j] == quote &&
              j + 2 < n &&
              src[j + 1] == quote &&
              src[j + 2] == quote) {
            j += 3;
            break;
          }
          j++;
        }
      } else {
        while (j < n) {
          if (!isRaw && src[j] == '\\') {
            j += 2;
            continue;
          }
          if (src[j] == quote || src[j] == '\n') {
            j++;
            break;
          }
          j++;
        }
      }
      out.write("''");
      i = j;
      continue;
    }
    out.write(c);
    i++;
  }
  return out.toString();
}

final RegExp _catchOpen = RegExp(r'catch\s*\([^)]*\)\s*\{');

/// Jumlah catch berbadan kosong/hanya komentar di [src].
int countEmptyCatch(String src) {
  final stripped = stripCommentsAndStrings(src);
  var count = 0;
  for (final match in _catchOpen.allMatches(stripped)) {
    var depth = 0;
    var close = -1;
    for (var k = match.end - 1; k < stripped.length; k++) {
      if (stripped[k] == '{') depth++;
      if (stripped[k] == '}') {
        depth--;
        if (depth == 0) {
          close = k;
          break;
        }
      }
    }
    if (close < 0) continue;
    if (stripped.substring(match.end, close).trim().isEmpty) {
      count++;
    }
  }
  return count;
}

void main() {
  group('R29 catch kosong ratchet', () {
    test('total lib hanya turun dari baseline 447', () {
      final lib = Directory('lib');
      expect(lib.existsSync(), isTrue,
          reason: 'lib/ wajib ada; gate tidak boleh lolos dari '
              'direktori salah');
      var total = 0;
      var files = 0;
      for (final entity in lib.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) {
          continue;
        }
        if (isGeneratedDart(entity.path)) continue;
        files++;
        total += countEmptyCatch(entity.readAsStringSync());
      }
      expect(files, greaterThan(1000),
          reason: 'pemindaian lib/ tampak tidak lengkap: $files');
      expect(total, lessThanOrEqualTo(kEmptyCatchBaseline),
          reason: 'catch kosong/hanya komentar naik: $total > '
              '$kEmptyCatchBaseline; beri log/status diagnosable '
              'atau komentar bukti aman, jangan naikkan baseline '
              'tanpa alasan tertulis di laporan ronde');
    });

    test('berkas sasaran R29 tidak naik dari baseline per berkas',
        () {
      for (final entry in kEmptyCatchFileBaseline.entries) {
        final file = File(entry.key);
        expect(file.existsSync(), isTrue, reason: entry.key);
        final count = countEmptyCatch(file.readAsStringSync());
        expect(count, lessThanOrEqualTo(entry.value),
            reason: '${entry.key}: $count > ${entry.value}');
      }
    });

    test('catch JS hardening tidak kosong tanpa komentar bukti',
        () {
      for (final path in const <String>[
        'lib/core/seanime/seanime_shim.dart',
        'lib/core/provider/provider_manager.dart',
      ]) {
        final src = File(path).readAsStringSync();
        expect(src.contains('catch (e) {}'), isFalse,
            reason: '$path masih punya catch JS kosong mentah');
      }
    });

    test('dispose DownloadManager terdaftar di injector (S6)',
        () {
      final injector =
          File('lib/core/di/injector.dart').readAsStringSync();
      final registration =
          injector.indexOf('registerSingleton<DownloadManager>');
      expect(registration, greaterThanOrEqualTo(0));
      final window = injector.substring(
        registration,
        registration + 600 < injector.length
            ? registration + 600
            : injector.length,
      );
      expect(window.contains('dispose:'), isTrue,
          reason: 'registrasi DownloadManager tanpa dispose: '
              'dispose() di download_manager tidak pernah '
              'dipanggil saat GetIt reset/dispose');
      expect(window.contains('.dispose()'), isTrue);
    });
  });
}
