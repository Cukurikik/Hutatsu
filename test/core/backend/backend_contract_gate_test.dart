// Gate drift kontrak backend 5 permukaan (docs/BACKEND-CONTRACT.md).
//
// Client yang memanggil fungsi/RPC/tabel/bucket/rute yang tidak ada
// lawanannya di server = drift yang harus gagal di sini, bukan di
// perangkat pengguna. Permukaan server baru yang tidak masuk
// inventaris juga gagal. Permukaan deprecated tidak boleh mendapat
// pemanggil client baru.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _read(String path) => File(path).readAsStringSync();

List<File> _dartFiles(String root) => Directory(root)
    .listSync(recursive: true)
    .whereType<File>()
    .where((f) => f.path.endsWith('.dart'))
    .toList();

Set<String> _matches(RegExp re, Iterable<File> files) {
  final out = <String>{};
  for (final f in files) {
    for (final m in re.allMatches(f.readAsStringSync())) {
      out.add(m.group(1)!);
    }
  }
  return out;
}

void main() {
  final lib = _dartFiles('lib');
  final inventory = _read('docs/BACKEND-CONTRACT.md');
  final migrations = Directory('supabase/migrations')
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.sql'))
      .map((f) => f.readAsStringSync().toLowerCase())
      .join('\n');

  group('kontrak backend: supabase', () {
    test('setiap functions.invoke client ada Edge Function-nya', () {
      final invoked = _matches(
        RegExp(r"functions\.invoke\(\s*'([^']+)'"),
        lib,
      );
      expect(invoked, isNotEmpty);
      for (final name in invoked) {
        expect(
          File('supabase/functions/$name/index.ts').existsSync(),
          isTrue,
          reason: 'client invoke $name tanpa supabase/functions/$name',
        );
        expect(inventory, contains('`$name`'), reason: '$name di inventaris');
      }
    });

    test('migrate-account deprecated: tanpa pemanggil client, terandai', () {
      final invoked = _matches(
        RegExp(r"functions\.invoke\(\s*'([^']+)'"),
        lib,
      );
      expect(invoked, isNot(contains('migrate-account')));
      expect(
        _read('supabase/functions/migrate-account/index.ts'),
        contains('DEPRECATED'),
      );
      expect(inventory, contains('`migrate-account`'));
    });

    test('setiap RPC client ada definisinya (migrasi / server-sync)', () {
      final rpcs = <String>{
        ..._matches(RegExp(r"\.rpc\(\s*'([^']+)'"), lib),
        ..._matches(RegExp(r"_rpc\(\s*'([^']+)'"), lib),
        ..._matches(RegExp(r"rpcName\s*=\s*'([^']+)'"), lib),
      };
      expect(rpcs, isNotEmpty);
      // Satu-satunya pengecualian terdaftar: profile_lock di
      // server/sync (VPS lama), bukan migrasi Supabase.
      const serverSyncRpcs = {'profile_lock'};
      for (final rpc in rpcs) {
        if (serverSyncRpcs.contains(rpc)) {
          expect(
            _read('server/sync/sql/013_profile_pin_locks.sql'),
            contains(rpc),
            reason: '$rpc harus ada di server/sync sql',
          );
        } else {
          expect(
            migrations,
            contains(RegExp('function (public\\.)?$rpc\\b')),
            reason: 'RPC client $rpc tanpa definisi migrasi',
          );
        }
        expect(inventory, contains('`$rpc`'), reason: '$rpc di inventaris');
      }
    });

    test('tabel + bucket client ada di migrasi', () {
      final tables = _matches(
        RegExp(r"(?<!storage)\.from\(\s*'([^']+)'\)"),
        lib,
      )..remove('avatars'); // bucket, dicek di bawah
      for (final table in tables) {
        expect(
          migrations,
          contains(
            RegExp('create table (if not exists )?(public\\.)?$table\\b'),
          ),
          reason: 'tabel client $table tanpa migrasi',
        );
      }
      final buckets = _matches(
        RegExp(r"storage\.from\(\s*'([^']+)'\)"),
        lib,
      );
      expect(buckets, isNotEmpty);
      for (final bucket in buckets) {
        expect(migrations, contains("'$bucket'"),
            reason: 'bucket $bucket tanpa migrasi storage');
      }
    });
  });

  group('kontrak backend: cloudflare + rute client', () {
    test('setiap Worker ber-wrangler masuk inventaris', () {
      final dirs = Directory('cloudflare')
          .listSync()
          .whereType<Directory>()
          .toList();
      expect(dirs, isNotEmpty);
      for (final dir in dirs) {
        final name = dir.path.split('/').last;
        expect(inventory, contains('`$name/`'),
            reason: 'cloudflare/$name belum di inventaris');
        final wrangler = File('${dir.path}/wrangler.toml');
        if (wrangler.existsSync()) {
          final m = RegExp(r'^name\s*=\s*"([^"]+)"', multiLine: true)
              .firstMatch(wrangler.readAsStringSync());
          expect(m, isNotNull, reason: '$name wrangler tanpa name');
          expect(inventory, contains('`${m!.group(1)}`'),
              reason: 'worker ${m.group(1)} belum di inventaris');
        }
      }
    });

    test('rute Worker yang dipanggil client ada di src Worker', () {
      final cases = <String, String>{
        '/sync/push': 'cloudflare/sync-jwt/src/index.js',
        '/sync/pull': 'cloudflare/sync-jwt/src/index.js',
        '/v1/logs': 'cloudflare/log-intake/src/index.js',
        '/v1/avatar-slot': 'cloudflare/log-intake/src/index.js',
      };
      final libText = lib.map((f) => f.readAsStringSync()).join('\n');
      cases.forEach((route, src) {
        expect(libText, contains(route), reason: 'client memanggil $route');
        expect(_read(src), contains(route),
            reason: '$route ada di $src');
        expect(inventory, contains(route), reason: '$route di inventaris');
      });
      // RPC di belakang Worker sync/keepalive ada di migrasi.
      for (final rpc in ['sync_push', 'sync_pull', 'keepalive_ping']) {
        expect(migrations, contains(RegExp('function (public\\.)?$rpc\\b')),
            reason: '$rpc di migrasi');
      }
    });
  });

  group('kontrak backend: vercel + site + server/sync', () {
    test('setiap paket vercel masuk inventaris, klaim basi nol', () {
      final dirs =
          Directory('vercel').listSync().whereType<Directory>().toList();
      expect(dirs, isNotEmpty);
      for (final dir in dirs) {
        final name = dir.path.split('/').last;
        expect(inventory, contains('`$name/`'),
            reason: 'vercel/$name belum di inventaris');
        final readme = File('${dir.path}/README.md');
        if (readme.existsSync()) {
          expect(
            readme.readAsStringSync(),
            isNot(contains('branch situs yang belum merge')),
            reason: 'vercel/$name masih mengklaim branch situs belum merge '
                '(site/ sudah di branch utama)',
          );
        }
      }
      expect(
        _read('vercel/custom-domain/README.md'),
        contains('DEPRECATED'),
        reason: 'custom-domain deprecated (owner: tanpa domain sendiri)',
      );
    });

    test('rute API site ada file-nya dan masuk inventaris', () {
      for (final route in ['translate', 'languages', 'health']) {
        expect(File('site/api/v1/$route.js').existsSync(), isTrue,
            reason: 'site/api/v1/$route.js');
        expect(inventory, contains('/api/v1/$route'));
      }
    });

    test('rute server/sync yang dipanggil client terdaftar', () {
      final caddy = _read('server/sync/Caddyfile');
      for (final route in [
        '/klipy/v1/gifs/search',
        '/stremio/v1/configuration',
        '/auth-routing/v1.json',
      ]) {
        expect(caddy, contains(route), reason: '$route di Caddyfile');
      }
      expect(inventory, contains('/klipy/v1/'));
      expect(inventory, contains('/stremio/v1/'));
      expect(inventory, contains('deprecated/gerbang-owner'));
    });
  });
}
