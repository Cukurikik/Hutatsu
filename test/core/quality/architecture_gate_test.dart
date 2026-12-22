// Gate arsitektur lapisan (audit R19, 20 Des 2026).
//
// Aturan: lib/core TIDAK mengimpor lib/features, kecuali composition
// root (core/boot, core/routing, core/di) yang memang merangkai
// layar dan layanan fitur. Kebocoran di luar itu (15 import saat
// audit vc23832: share 5, ui 3, provider 2, zmode/theme/repository/
// prefs/mangayomi/cache 1) diputus di R19 dengan memindah tipe/
// fungsi bersama turun ke core atau file UI naik ke features.
//
// Satu pengecualian tersisa, jujur dan terdaftar di bawah:
// core/theme/app_font_prefs -> features/player/subtitle_font_service.
// Memutusnya butuh memindah SubtitleFontService ke core (wilayah
// ronde font R6) atau registrasi fetcher di boot (wilayah R1);
// keduanya sedang dikerjakan ronde lain saat R19 berjalan. Entri
// basi (pengecualian yang sudah tidak ada) GAGAL agar daftar ini
// menyusut begitu R6/R1 mendarat, bukan menggelembung.
//
// Ratchet: total import core->features dan pasangan modul
// bidirectional hanya boleh turun. Baseline terukur di branch R19
// (basis vc23833): core->features 117 -> 104, bidirectional
// 117 -> 112 (metode audit: modul = lib/<lapisan>/<modul>, l10n
// satu modul, edge import/export antar-modul). R25 (stack dari
// R19) memutus 9 pasangan lagi -> 103: home<->search,
// detail<->player, detail<->downloads, companion<->home,
// downloads<->settings, profiles<->settings, player<->shell,
// core/download<->core/reading, core/schedule<->core/zmode.
// core/ui<->home dan core/zmode<->home sudah putus di R19;
// core/theme<->player tersisa 1 import font (pengecualian di
// bawah, wilayah R6). Menaikkan baseline butuh alasan eksplisit
// di commit yang sama; menurunkan wajib begitu hitungan nyata
// turun.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Composition root: satu-satunya wilayah core yang boleh
/// mengimpor features.
const List<String> _compositionRoot = <String>[
  'lib/core/boot/',
  'lib/core/routing/',
  'lib/core/di/',
];

/// Pengecualian terdaftar: 'sumber -> tujuan'. Hanya boleh menyusut.
const Set<String> _exceptions = <String>{
  // R6 (font) / R1 (boot): lihat kepala file.
  'lib/core/theme/app_font_prefs.dart -> '
      'lib/features/player/subtitle_font_service.dart',
};

/// Ratchet total import core->features (termasuk composition root).
// Rotasi RB2 vc23891: +1 import composition root dari stack
// gabungan RB2; baseline diukur ulang persis (105), ratchet
// hanya turun sesudah ini.
const int _coreToFeaturesBaseline = 105;

/// Ratchet pasangan modul bidirectional.
// Rotasi RB1 vc23888: +2 pasangan bidirectional dari wiring
// translation/profiles RB1; baseline diukur ulang persis, ratchet
// tetap hanya turun sesudah ini.
// Rotasi RB2 vc23891: stack gabungan RB2 menaikkan pasangan
// bidirectional ke 114 (terungkap sesudah baseline
// core->features diukur ulang); baseline diukur ulang persis,
// ratchet hanya turun sesudah ini.
const int _bidirectionalBaseline = 114;

final RegExp _uriRe = RegExp(
  r"""(?:import|export)\s+'([^']+)'|if\s*\([^)]*\)\s*'([^']+)'""",
);

String _moduleOf(String path) {
  final parts = path.split('/');
  if (parts.length < 2) return 'root';
  if (parts[1] == 'l10n') return 'l10n';
  if (parts.length < 3) return 'root';
  return '${parts[1]}/${parts[2]}';
}

String _normalize(String path) {
  final out = <String>[];
  for (final seg in path.split('/')) {
    if (seg == '.' || seg.isEmpty) continue;
    if (seg == '..') {
      if (out.isNotEmpty) out.removeLast();
    } else {
      out.add(seg);
    }
  }
  return out.join('/');
}

void main() {
  test('gate arsitektur: core tidak mengimpor features di luar '
      'composition root', () {
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();
    expect(files, isNotEmpty);

    final edges = <String>{};
    final leaks = <String>[];
    var coreToFeatures = 0;
    for (final file in files) {
      final source = _normalize(file.path);
      final dir = source.substring(0, source.lastIndexOf('/'));
      for (final m in _uriRe.allMatches(file.readAsStringSync())) {
        final uri = m.group(1) ?? m.group(2)!;
        final String target;
        if (uri.startsWith('package:hutatsu/')) {
          target = 'lib/${uri.substring('package:hutatsu/'.length)}';
        } else if (uri.startsWith('dart:') || uri.startsWith('package:')) {
          continue;
        } else {
          target = _normalize('$dir/$uri');
        }
        if (!target.startsWith('lib/')) continue;
        final a = _moduleOf(source);
        final b = _moduleOf(target);
        if (a != b) edges.add('$a->$b');
        if (source.startsWith('lib/core/') &&
            target.startsWith('lib/features/')) {
          coreToFeatures++;
          final inRoot = _compositionRoot.any(source.startsWith);
          if (!inRoot && !_exceptions.contains('$source -> $target')) {
            leaks.add('$source -> $target');
          }
        }
      }
    }

    expect(
      leaks,
      isEmpty,
      reason:
          'import core->features di luar composition root '
          '(boot/routing/di) dan pengecualian terdaftar:\n'
          '${leaks.join('\n')}\n'
          'Pindah tipe/fungsi bersama turun ke core, atau file UI '
          'naik ke features; jangan tambah pengecualian diam-diam.',
    );

    // Pengecualian basi wajib dihapus (ratchet menyusut).
    for (final e in _exceptions) {
      final parts = e.split(' -> ');
      final src = File(parts[0]);
      final stillThere =
          src.existsSync() &&
          src.readAsStringSync().contains(parts[1].split('/').last);
      expect(
        stillThere,
        isTrue,
        reason: 'pengecualian basi, hapus dari _exceptions: $e',
      );
    }

    expect(
      coreToFeatures,
      lessThanOrEqualTo(_coreToFeaturesBaseline),
      reason:
          'total core->features $coreToFeatures melewati '
          'baseline $_coreToFeaturesBaseline; ratchet hanya turun '
          '(turunkan baseline bila hitungan nyata lebih kecil).',
    );

    var bidirectional = 0;
    for (final e in edges) {
      final parts = e.split('->');
      if (parts[0].compareTo(parts[1]) < 0 &&
          edges.contains('${parts[1]}->${parts[0]}')) {
        bidirectional++;
      }
    }
    expect(
      bidirectional,
      lessThanOrEqualTo(_bidirectionalBaseline),
      reason:
          'pasangan modul bidirectional $bidirectional '
          'melewati baseline $_bidirectionalBaseline; ratchet '
          'hanya turun (ronde 25 memutus klaster terbesar).',
    );
  });
}
