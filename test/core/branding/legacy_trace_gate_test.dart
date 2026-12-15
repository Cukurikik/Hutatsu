// R66 branding gate: no legacy-project trace on Hutatsu's public surface,
// while GPL attribution (class B) and decided legacy calls (class C) stay.
// Allowlist entries are exact path + exact maximum line count; a stale
// entry (count no longer reached) also fails, so the list must shrink.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/app_config.dart';
import 'package:hutatsu/core/discord/discord_config.dart';
import 'package:hutatsu/core/environment.dart';
import 'package:hutatsu/core/ui/team_section.dart';
import 'package:hutatsu/features/search/bloc/search_state.dart';
import 'package:hutatsu/features/sources/suggested_repos.dart';

final _pattern = RegExp(r'zangetsu|spyou|krishna|watch_app', caseSensitive: false);

int _hits(String content) =>
    content.split('\n').where(_pattern.hasMatch).length;

String _read(String path) => File(path).readAsStringSync();

/// Public surface: path -> exact allowed hit-lines (B/C only, documented
/// inline). Anything not listed here must have zero hits.
const _publicSurface = <String, int>{
  'README.md': 0,
  'SECURITY.md': 0,
  'CONTRIBUTING.md': 0,
  'AI_POLICY.md': 0,
  'CLA.md': 0,
  // B: based-on attribution (2) + Aniyomi path (1); C: legacy avatar
  // host for a runtime-loaded GIF (1), until the asset moves.
  'NOTICE.md': 4,
  // B: GPLv3 section 7 additional terms of the original work, retained.
  'LICENSE': 13,
  // B: third-party path line only.
  'LICENSE-Apache-2.0.txt': 1,
  'assets/licenses/adaptive_palette.txt': 1,
  '.github/ISSUE_TEMPLATE/config.yml': 0,
  '.github/pull_request_template.md': 0,
  // C: source-bridge dependency (2) + tracker redirect comment (1).
  'pubspec.yaml': 3,
  // C: legacy-app card comment naming the package it removes (1).
  'lib/features/settings/settings_about.dart': 1,
  'lib/core/ui/team_section.dart': 0,
  // C: provider index URL is still the legacy provider repo (1); the
  // visible label is Hutatsu. Replaced when the official Hutatsu
  // extension repo exists.
  'lib/features/sources/suggested_repos.dart': 1,
  'lib/features/watch_together/ui/party_bar.dart': 0,
  'lib/features/watch_together/ui/room_panel.dart': 0,
  'lib/core/discord/discord_config.dart': 0,
  // C: kAppId (1) + log-intake worker (1) + avatars host (1) +
  // legacy downloads folder constant (1).
  'lib/core/app_config.dart': 4,
  // C: sync host (1) + siteBaseUrl (1) + tracker scheme value (1).
  // siteBaseUrl stays legacy until
  // hutatsu.vercel.app serves /open/ /pair/ /tv-connect/ (404 on
  // 2026-12-16); flipping it earlier breaks share/pair links.
  'lib/core/environment.dart': 3,
  // C: method channel (2) + keychain service (1) + mDNS type (2) +
  // queue label (1) + legacy scheme accept (1).
  'apple/AppleCompanionServices.swift': 7,
  // C: JWKS path (1).
  'server/sync/klipy_proxy.py': 1,
  // C: JWKS path (1).
  'server/sync/stremio_proxy.py': 1,
  'cloudflare/log-intake/src/index.js': 0,
  // C: deployed worker URL documented as legacy backend (1).
  'cloudflare/log-intake/README.md': 1,
};

void main() {
  group('public surface grep gate', () {
    test('sentinel files exist and are non-empty', () {
      for (final path in _publicSurface.keys) {
        final f = File(path);
        expect(f.existsSync(), isTrue, reason: '$path missing');
        expect(f.lengthSync(), greaterThan(0), reason: '$path empty');
      }
      expect(Directory('lib/l10n').listSync().whereType<File>().length,
          greaterThan(12));
    });

    test('hit counts match the exact B/C allowlist (no more, no stale)', () {
      final problems = <String>[];
      _publicSurface.forEach((path, allowed) {
        final actual = _hits(_read(path));
        if (actual != allowed) {
          problems.add('$path: $actual hit-lines, allowlist says $allowed');
        }
      });
      expect(problems, isEmpty, reason: problems.join('\n'));
    });

    test('scan flags a synthetic extra hit in an allowlisted file', () {
      final notice = _read('NOTICE.md');
      expect(_hits('$notice\nZangetsu'), _publicSurface['NOTICE.md']! + 1);
      expect(_hits('clean Hutatsu text'), 0);
    });

    test('community and donate surfaces are gone, not replaced', () {
      expect(File('lib/features/community/community_sheet.dart').existsSync(),
          isFalse);
      expect(File('lib/features/settings/donate_screen.dart').existsSync(),
          isFalse);
      final about = _read('lib/features/settings/settings_about.dart');
      expect(about, isNot(contains('t.me')));
      expect(about, isNot(contains('discord.gg')));
      expect(about, isNot(contains('buymeacoffee')));
      expect(about, contains('https://hutatsu.vercel.app'));
      expect(about, contains('hutatsu.vercel.app'));
      expect(_read('lib/features/home/home_screen.dart'),
          isNot(contains('CommunitySheet')));
    });
  });

  group('owner identity', () {
    test('core team is ANDIKA only, lead, Cukurikik link', () {
      expect(kCoreTeam.length, 1);
      final lead = kCoreTeam.single;
      expect(lead.name, 'ANDIKA');
      expect(lead.role, contains('Lead'));
      expect(lead.github, 'Cukurikik');
      expect(lead.link, 'https://github.com/Cukurikik');
      expect(kFixedCommunity, isEmpty);
      expect(kExcludedFromCommunity, {'cukurikik'});
    });

    test('contributors API points at Cukurikik/Hutatsu', () {
      expect(kContributorsApiUrl,
          'https://api.github.com/repos/Cukurikik/Hutatsu/contributors');
    });

    test('parseCommunity renders exactly the fixture logins', () {
      final out = parseCommunity([
        {'login': 'Cukurikik', 'type': 'User'},
        {'login': 'helperOne', 'type': 'User', 'html_url': 'h1'},
        {'login': 'dependabot[bot]', 'type': 'Bot'},
      ]);
      expect(out.map((m) => m.name), ['helperOne']);
      expect(parseCommunity(const []), isEmpty);
    });

    test('suggested Hutatsu providers label is Hutatsu', () {
      final entry = kSuggestedRepos.firstWhere(
          (r) => r.format == SuggestedRepoFormat.hutatsu);
      expect(entry.name, 'Hutatsu JS providers');
    });

    test('discord rich presence is not configured under the old app', () {
      expect(DiscordConfig.configured, isFalse);
      expect(DiscordConfig.appName, 'Hutatsu');
    });
  });

  group('docs', () {
    test('SECURITY reports to Cukurikik/Hutatsu advisories', () {
      final s = _read('SECURITY.md');
      expect(s, contains('Hutatsu'));
      expect(s,
          contains('https://github.com/Cukurikik/Hutatsu/security/advisories/new'));
    });

    test('CONTRIBUTING clones Cukurikik/Hutatsu', () {
      final s = _read('CONTRIBUTING.md');
      expect(s, contains('# Contributing to Hutatsu'));
      expect(s, contains('git clone https://github.com/Cukurikik/Hutatsu.git'));
    });

    test('CLA is the owner agreement, no India/@Spyou', () {
      final s = _read('CLA.md');
      expect(s, contains('ANDIKA'));
      expect(s, contains('Hutatsu'));
      expect(s, isNot(contains('India')));
      expect(s, contains('I agree to the Hutatsu CLA'));
    });

    test('AI_POLICY is Hutatsu', () {
      expect(_read('AI_POLICY.md'), contains('# AI Usage Policy for Hutatsu'));
    });

    test('NOTICE: Hutatsu title + owner copyright + based-on attribution', () {
      final s = _read('NOTICE.md');
      final lines = s.split('\n');
      expect(lines.first.trim(), 'Hutatsu');
      expect(s, contains('Copyright (C) 2026 ANDIKA'));
      expect(s, contains('based on Zangetsu'));
      expect(
          'Krishna Vishwakarma'.allMatches(s).length, 1,
          reason: 'original-work attribution exactly once');
      expect(s, contains('Hutatsu bundles the CloudStream'));
      expect(s, contains('Hutatsu as a combined work'));
      expect(s, isNot(contains('contact Spyou')));
      expect(s, contains('https://github.com/Cukurikik/Hutatsu'));
      // Third-party attribution retained.
      for (final name in ['Aniyomi', 'CloudStream', 'Nuvio']) {
        expect(s, contains(name));
      }
    });

    test('LICENSE keeps section 7 terms and adds Hutatsu contact', () {
      final s = _read('LICENSE');
      expect(s, contains('ADDITIONAL TERMS UNDER GPLv3 SECTION 7'));
      expect(s, contains('Copyright (C) 2026 ANDIKA'));
      expect(s, contains('https://github.com/Cukurikik/Hutatsu'));
    });

    test('issue template links the Hutatsu site', () {
      final s = _read('.github/ISSUE_TEMPLATE/config.yml');
      expect(s, contains('https://hutatsu.vercel.app'));
    });
  });

  group('ARB branding', () {
    final arbFiles = Directory('lib/l10n')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.arb'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));

    test('exactly 12 locales', () {
      expect(arbFiles.length, 12);
    });

    test('values clean except legacy-app keys; branding keys say Hutatsu', () {
      const branding = [
        'downloadsZangetsu',
        'zangetsuProviders',
        'addZangetsuRepo',
        'savedToDownloadsZangetsu',
        'zangetsu',
      ];
      for (final f in arbFiles) {
        final map = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
        for (final key in branding) {
          expect(map[key], isA<String>(), reason: '${f.path} missing $key');
          expect(map[key] as String, contains('Hutatsu'),
              reason: '${f.path} $key');
        }
        expect(map['zangetsu'], 'Hutatsu', reason: f.path);
        map.forEach((key, value) {
          if (key.startsWith('@') || value is! String) return;
          if (_pattern.hasMatch(value)) {
            expect(key.startsWith('legacyApp'), isTrue,
                reason: '${f.path} $key = $value');
          }
        });
      }
    });

    test('branding placeholder sets match English', () {
      Set<String> placeholders(String s) =>
          RegExp(r'\{(\w+)\}').allMatches(s).map((m) => m.group(1)!).toSet();
      final en = jsonDecode(_read('lib/l10n/app_en.arb')) as Map<String, dynamic>;
      for (final f in arbFiles) {
        final map = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
        for (final key in ['zangetsuProviders', 'addZangetsuRepo']) {
          expect(placeholders(map[key] as String),
              placeholders(en[key] as String),
              reason: '${f.path} $key');
        }
      }
    });
  });

  group('class C preserved', () {
    test('tracker scheme and kAppId unchanged', () {
      expect(Environment.trackerRedirectScheme, 'zangetsu');
      expect(kAppId, 'watch_app');
      expect(Environment.anilistRedirectUri.toString(),
          'zangetsu://anilist-auth');
    });

    test('siteBaseUrl stays legacy until web routes exist (documented C)', () {
      // hutatsu.vercel.app returned 404 for /open/ /pair/ /tv-connect/
      // on 2026-12-16; flipping would break share/pair links.
      expect(Environment.siteBaseUrl, 'https://zangetsu.online');
      expect(Environment.siteOpenUrl, 'https://zangetsu.online/open/');
      expect(Environment.sitePairUrl, 'https://zangetsu.online/pair/');
    });

    test('legacy uninstall target unchanged, Hutatsu never targeted', () {
      final s = _read('lib/core/legacy_app/legacy_app_service.dart');
      expect(s, contains("legacyPackage = 'com.spyou.watch_app'"));
      expect(s, isNot(contains("legacyPackage = 'com.hutatsu")));
    });

    test('source bridge dependency retained', () {
      final s = _read('pubspec.yaml');
      expect(s, contains('zangetsu_source_bridge'));
      expect(s, contains('Spyou/Zangetsu-Source-Bridge'));
    });
  });

  group('downloads write Hutatsu, read legacy', () {
    test('folder constants', () {
      expect(kDownloadsFolder, 'Hutatsu');
      expect(kLegacyDownloadsFolder, 'Zangetsu');
      expect(publicDownloadsSubDir('Show'), 'Hutatsu/Show');
    });

    test('legacy subdir normalizes to Hutatsu, others untouched', () {
      expect(normalizePublicDownloadsSubDir('Zangetsu/Show'), 'Hutatsu/Show');
      expect(normalizePublicDownloadsSubDir('Zangetsu'), 'Hutatsu');
      expect(normalizePublicDownloadsSubDir('Hutatsu/Show'), 'Hutatsu/Show');
      expect(normalizePublicDownloadsSubDir(null), 'Hutatsu');
      expect(normalizePublicDownloadsSubDir(''), 'Hutatsu');
      expect(normalizePublicDownloadsSubDir('Other/Show'), 'Other/Show');
    });

    test('backup writes Hutatsu and scans legacy before Hutatsu', () {
      final s = _read('lib/core/backup/backup_file.dart');
      expect(s, contains('directory: kDownloadsFolder'));
      final legacy = s.indexOf('Download/\$kLegacyDownloadsFolder');
      final current = s.indexOf('Download/\$kDownloadsFolder');
      expect(legacy, greaterThan(-1));
      expect(current, greaterThan(legacy),
          reason: 'Hutatsu scanned last so it wins name dedupe');
    });

    test('chapter publish writes Hutatsu folder', () {
      final s = _read('lib/core/download/chapter_download_store.dart');
      expect(s, contains("'\$kDownloadsFolder/"));
      expect(s, isNot(contains("'Zangetsu/")));
    });
  });

  group('class D ratchet', () {
    // Exact remaining legacy-pattern lines in the scanned scope after
    // R66: class B attribution + class C calls/persisted/wire + class D
    // internal names deliberately not mass-renamed (l10n keys/generated,
    // channel names, fixtures). Any increase fails; a sweep that lowers
    // it must lower this number in the same change.
    test('legacy pattern lines do not increase (ratchet 980)', () {
      const roots = [
        'lib',
        'test',
        'android/app/src/main',
        'apple',
        'server',
        'cloudflare',
      ];
      const binary = {'.png', '.jpg', '.so', '.jar', '.zip', '.gif', '.webp', '.ttf', '.otf'};
      var total = 0;
      var files = 0;
      for (final root in roots) {
        for (final entity in Directory(root).listSync(recursive: true)) {
          if (entity is! File) continue;
          if (entity.path.contains('test/core/branding')) continue;
          final dot = entity.path.lastIndexOf('.');
          if (dot >= 0 && binary.contains(entity.path.substring(dot).toLowerCase())) {
            continue;
          }
          String content;
          try {
            content = entity.readAsStringSync();
          } on FileSystemException {
            continue;
          }
          files++;
          total += _hits(content);
        }
      }
      expect(files, greaterThan(2000), reason: 'ratchet sentinel');
      expect(total, 980);
    });
  });

  group('class D swept identifiers', () {
    test('SearchEcosystem.hutatsu label Hutatsu', () {
      expect(SearchEcosystem.hutatsu.label, 'Hutatsu');
      expect(ecosystemOf, isNotNull);
    });

    test('clipboard room links use hutatsu scheme', () {
      expect(_read('lib/features/watch_together/ui/party_bar.dart'),
          contains('hutatsu://room/'));
      expect(_read('lib/features/watch_together/ui/room_panel.dart'),
          contains('hutatsu://room/'));
    });

    test('mDNS service name is Hutatsu, type stays legacy protocol', () {
      final s = _read('apple/AppleCompanionServices.swift');
      expect(s, contains('"Hutatsu Apple TV"'));
      expect(s, contains('_zangetsu-remote._tcp'));
    });

    test('server headers and webhook username are Hutatsu', () {
      expect(_read('server/sync/klipy_proxy.py'),
          contains('server_version = "Hutatsu"'));
      expect(_read('server/sync/stremio_proxy.py'),
          contains("server_version = 'Hutatsu'"));
      expect(_read('cloudflare/log-intake/src/index.js'),
          contains("username: 'Hutatsu logs'"));
    });
  });
}
