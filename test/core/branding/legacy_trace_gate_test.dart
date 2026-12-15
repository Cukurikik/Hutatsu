// R66 branding gate: no legacy-project trace on Hutatsu's public surface,
// while GPL attribution (class B) and decided legacy calls (class C) stay.
// The scan is directory-driven over every root in the checkout (lib/**,
// root files, .github/**, android/**, ios/**, tvos/**, server/**,
// cloudflare/**, supabase/**, assets/**, docs/** when present, and any
// other top-level directory), not a frozen file list: a new file or a
// new root with a hit fails by default. Only generated output segments
// (.git, build, .dart_tool, .gradle, Pods, ephemeral, .symlinks,
// node_modules, DerivedData) are skipped. Allowlist / baseline entries
// are exact path + exact line count; a stale entry (count no longer
// reached) also fails, so the lists must shrink. lib/** counts are
// split code vs comment per file, so a visible hit cannot be offset by
// deleting an internal comment (same file or not). Path names are
// checked too, with an exact class-C allowlist for deployed unit files.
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

/// Old-community / donate hosts carry no legacy name, so the name pattern
/// alone missed them (README Discord invite). Invite forms covered:
/// discord.gg/, discord.com/invite/, discordapp.com/invite/, t.me/ and
/// telegram.me/, each with an optional www. prefix. The host must not be
/// any other subdomain: wss://gateway.discord.gg/ is Discord's API
/// gateway, not an invite, and cdn.discordapp.com is an asset host.
/// buymeacoffee targets the donation host; the generic l10n label/key
/// "buyMeACoffee" is not a link and does not match.
final _communityPattern = RegExp(
    r'(^|[^A-Za-z0-9_.])(www\.)?(discord\.gg/|discord\.com/invite/|'
    r'discordapp\.com/invite/|t\.me/|telegram\.me/)|buymeacoffee\.com',
    caseSensitive: false);

int _communityHits(String content) =>
    content.split('\n').where(_communityPattern.hasMatch).length;

bool _isCommentLine(String line) {
  final t = line.trimLeft();
  return t.startsWith('//') ||
      t.startsWith('/*') ||
      t.startsWith('*') ||
      t.startsWith('<!--');
}

/// Name-pattern hit lines split [code, comment]. A visible string hit
/// lands in code; deleting an internal comment only lowers comment, so
/// the two can never cancel each other out.
List<int> _nameHitsSplit(String content) {
  var code = 0;
  var comment = 0;
  for (final line in content.split('\n')) {
    if (!_pattern.hasMatch(line)) continue;
    if (_isCommentLine(line)) {
      comment++;
    } else {
      code++;
    }
  }
  return [code, comment];
}

List<String> _countProblems(
    Map<String, int> actual, Map<String, int> allowed) {
  final problems = <String>[];
  for (final p in {...actual.keys, ...allowed.keys}) {
    final a = actual[p] ?? 0;
    final b = allowed[p] ?? 0;
    if (a != b) problems.add('$p: $a hit-lines, allowlist says $b');
  }
  return problems..sort();
}

List<String> _libProblems(
    Map<String, List<int>> actual, Map<String, List<int>> baseline) {
  final problems = <String>[];
  for (final p in {...actual.keys, ...baseline.keys}) {
    final a = actual[p] ?? const [0, 0];
    final b = baseline[p] ?? const [0, 0];
    if (a[0] != b[0] || a[1] != b[1]) {
      problems.add(
          '$p: code/comment ${a[0]}/${a[1]}, baseline ${b[0]}/${b[1]}');
    }
  }
  return problems..sort();
}

const _binaryExtensions = {
  '.png', '.jpg', '.jpeg', '.gif', '.webp', '.ico',
  '.so', '.jar', '.zip', '.ttf', '.otf', '.mp3', '.mp4',
  '.aab', '.apk', '.woff', '.woff2', '.pdf', '.bin',
  '.dylib', '.dll', '.exe', '.class', '.dex', '.keystore', '.jks',
};

/// Generated output, never public surface: not scanned for content or
/// path names, and not descended into.
const _generatedSegments = {
  '.git', 'build', '.dart_tool', '.gradle', 'Pods', 'ephemeral',
  '.symlinks', 'node_modules', 'DerivedData',
};

/// This gate file holds the probe strings, so it is the one file the
/// whole-checkout scans exclude (exact path; siblings are scanned).
const _gateFile = 'test/core/branding/legacy_trace_gate_test.dart';

bool _isGenerated(String path) =>
    path.split('/').any(_generatedSegments.contains);

String _norm(String path) =>
    path.startsWith('./') ? path.substring(2) : path;

/// Every text file in the checkout: root files plus every top-level
/// directory, tracked or newly added, minus generated output and this
/// gate file. A hit in any root (android, ios, tvos, server,
/// cloudflare, supabase, assets, docs, ...) is seen.
Map<String, String> _scanAll() {
  final out = <String, String>{};
  void walk(Directory dir) {
    for (final entity in dir.listSync()) {
      final path = _norm(entity.path);
      if (_isGenerated(path)) continue;
      if (entity is Directory) {
        walk(entity);
      } else if (entity is File) {
        if (path == _gateFile) continue;
        final dot = path.lastIndexOf('.');
        if (dot >= 0 &&
            _binaryExtensions.contains(path.substring(dot).toLowerCase())) {
          continue;
        }
        try {
          out[path] = entity.readAsStringSync();
        } on FileSystemException {
          continue;
        } on FormatException {
          continue;
        }
      }
    }
  }

  walk(Directory('.'));
  return out;
}

/// Every path (files and directories) in the checkout, minus generated
/// output, for the legacy path-name check.
List<String> _listAllPaths() {
  final out = <String>[];
  void walk(Directory dir) {
    for (final entity in dir.listSync()) {
      final path = _norm(entity.path);
      if (_isGenerated(path)) continue;
      out.add(path);
      if (entity is Directory) walk(entity);
    }
  }

  walk(Directory('.'));
  return out;
}

/// Root files: exact allowed name-pattern hit-lines (B/C only). Every
/// other root file is scanned and must have zero. Community hosts are
/// checked over every root against _communityAllowlist below.
const _rootAllowlist = <String, int>{
  // B: based-on attribution (2) + Aniyomi path (1); C: legacy avatar
  // host for a runtime-loaded GIF (1), until the asset moves.
  'NOTICE.md': 4,
  // B: GPLv3 section 7 additional terms of the original work, retained.
  'LICENSE': 13,
  // B: third-party path line only.
  'LICENSE-Apache-2.0.txt': 1,
  // C: source-bridge dependency (2) + tracker redirect comment (1).
  'pubspec.yaml': 3,
  // C: source-bridge lock entries (2).
  'pubspec.lock': 2,
};

/// Scanned surfaces outside lib/**, root and .github/**: exact B/C counts.
const _extraSurface = <String, int>{
  // B: third-party path line only.
  'assets/licenses/adaptive_palette.txt': 1,
  // C: method channel (2) + keychain service (1) + mDNS type (2) +
  // queue label (1) + legacy scheme accept (1).
  'apple/AppleCompanionServices.swift': 7,
  // C: JWKS path (1) each.
  'server/sync/klipy_proxy.py': 1,
  'server/sync/stremio_proxy.py': 1,
  'cloudflare/log-intake/src/index.js': 0,
  // C: deployed worker URL documented as legacy backend (1).
  'cloudflare/log-intake/README.md': 1,
};

/// lib/** exact per-file [code, comment] name-pattern baseline: class C
/// calls/persisted/wire values (channels, tracker scheme, siteBaseUrl
/// in environment.dart until hutatsu.vercel.app serves /open/ /pair/
/// /tv-connect/, kAppId + legacy hosts/folder in app_config.dart,
/// legacy-app package, provider index URL in suggested_repos.dart,
/// legacy card comment in settings_about.dart) plus class D internal
/// names not mass-renamed (l10n keys/generated, identifiers). Files not
/// listed must have zero; any increase, new file, or stale decrease
/// fails. Lower an entry in the same change that sweeps it.
const _libBaseline = <String, List<int>>{
  'lib/core/anilist/anilist_graphql.dart': [0, 1],
  'lib/core/anilist/anilist_service.dart': [0, 1],
  'lib/core/aniyomi/aniyomi_extension_service.dart': [1, 1],
  'lib/core/aniyomi/aniyomi_image_provider.dart': [1, 1],
  'lib/core/aniyomi/aniyomi_provider.dart': [1, 1],
  'lib/core/app_config.dart': [4, 0],
  'lib/core/app_icon/app_icon_service.dart': [1, 0],
  'lib/core/backup/backup_payload.dart': [1, 0],
  'lib/core/backup/sources_backup.dart': [1, 0],
  'lib/core/cast/cast_controller.dart': [2, 1],
  'lib/core/dexgate/dex_trust.dart': [1, 0],
  'lib/core/di/injector.dart': [4, 2],
  'lib/core/discord/discord_sdk_gateway.dart': [1, 0],
  'lib/core/download/download_manager.dart': [3, 0],
  'lib/core/download/download_service.dart': [2, 0],
  'lib/core/echo/echo_extension_service.dart': [1, 0],
  'lib/core/environment.dart': [3, 0],
  'lib/core/ireader/ireader_extension_service.dart': [1, 1],
  'lib/core/ireader/ireader_provider.dart': [1, 1],
  'lib/core/kotatsu/kotatsu_extension_service.dart': [1, 1],
  'lib/core/kotatsu/kotatsu_image_provider.dart': [1, 0],
  'lib/core/kotatsu/kotatsu_provider.dart': [1, 0],
  'lib/core/legacy_app/legacy_app_service.dart': [1, 2],
  'lib/core/mangayomi/mangayomi_cloudflare.dart': [1, 0],
  'lib/core/mangayomi/mangayomi_manager.dart': [1, 0],
  'lib/core/mangayomi/mangayomi_provider.dart': [2, 0],
  'lib/core/mangayomi/mangayomi_source_id.dart': [1, 0],
  'lib/core/mihon/mihon_extension_service.dart': [1, 1],
  'lib/core/mihon/mihon_image_provider.dart': [1, 1],
  'lib/core/mihon/mihon_provider.dart': [1, 1],
  'lib/core/mode/content_mode.dart': [1, 0],
  'lib/core/network/network_client.dart': [2, 0],
  'lib/core/notify/cs_notify.dart': [1, 0],
  'lib/core/notify/notification_service.dart': [1, 1],
  'lib/core/platform/android_mpv.dart': [1, 0],
  'lib/core/platform/apple_tv.dart': [1, 0],
  'lib/core/playback/external_player.dart': [1, 1],
  'lib/core/playback/playback_prefs.dart': [1, 2],
  'lib/core/playback/subtitle_search_service.dart': [1, 0],
  'lib/core/profiles/profile_sources.dart': [0, 2],
  'lib/core/provider/cloudstream_provider.dart': [1, 0],
  'lib/core/provider/cs_dns.dart': [1, 0],
  'lib/core/provider/cs_repo_url.dart': [1, 0],
  'lib/core/provider/provider_manager.dart': [1, 3],
  'lib/core/provider/provider_registry.dart': [0, 1],
  'lib/core/reading/manga_translation/manga_translation_platform.dart': [1, 0],
  'lib/core/reading/page_file_cache.dart': [1, 0],
  'lib/core/reading/tiles/tile_decoder.dart': [1, 1],
  'lib/core/reading/volume_keys.dart': [1, 0],
  'lib/core/repository/source_actions.dart': [0, 2],
  'lib/core/share/open_link_service.dart': [1, 4],
  'lib/core/share/pair_link.dart': [0, 4],
  'lib/core/share/share_link.dart': [0, 2],
  'lib/core/storage/storage_info.dart': [1, 0],
  'lib/core/stremio/stremio_link_session.dart': [1, 0],
  'lib/core/stremio/stremio_manager.dart': [1, 0],
  'lib/core/stremio/stremio_provider.dart': [1, 0],
  'lib/core/stremio/stremio_stream_mapping.dart': [1, 0],
  'lib/core/stremio/stremio_subtitles.dart': [1, 0],
  'lib/core/supabase/auth_route.dart': [1, 0],
  'lib/core/torrent/torrent_download_service.dart': [2, 0],
  'lib/core/torrent/torrent_service.dart': [2, 0],
  'lib/core/tsundoku/tsundoku_extension_service.dart': [1, 1],
  'lib/core/tsundoku/tsundoku_provider.dart': [1, 1],
  'lib/core/tv/tv_keyboard_bridge.dart': [1, 0],
  'lib/core/tv/tv_text_field.dart': [1, 0],
  'lib/core/ui/source_switcher.dart': [1, 0],
  'lib/core/update/update_service.dart': [0, 3],
  'lib/core/widget/continue_widget_service.dart': [1, 0],
  'lib/core/zmode/metadata_repository.dart': [0, 1],
  'lib/features/auth/pair_tv_screen.dart': [1, 1],
  'lib/features/auth/tv_pair_screen.dart': [1, 0],
  'lib/features/auth/tv_tracker_connect_screen.dart': [1, 0],
  'lib/features/backup/backup_screen.dart': [2, 1],
  'lib/features/companion/apple_companion.dart': [4, 2],
  'lib/features/companion/companion_settings_screen.dart': [2, 1],
  'lib/features/companion/companion_wire.dart': [2, 0],
  'lib/features/companion/remote_session.dart': [1, 1],
  'lib/features/detail/detail_screen.dart': [0, 2],
  'lib/features/detail/epub_export_sheet.dart': [2, 0],
  'lib/features/detail/stremio_episode_links_sheet.dart': [1, 0],
  'lib/features/downloads/downloads_screen.dart': [1, 0],
  'lib/features/downloads/downloads_screen_tv.dart': [2, 0],
  'lib/features/home/home_screen.dart': [1, 1],
  'lib/features/home/phone_voice_search_sheet.dart': [1, 0],
  'lib/features/home/search_screen.dart': [1, 0],
  'lib/features/home/search_screen_tv.dart': [1, 0],
  'lib/features/home/stremio_discover_sheet.dart': [1, 0],
  'lib/features/home/voice_search_artwork.dart': [1, 0],
  'lib/features/player/drm_player_screen.dart': [2, 0],
  'lib/features/player/next_up_helpers.dart': [0, 1],
  'lib/features/player/phone_playback_launch.dart': [2, 1],
  'lib/features/player/player_controller.dart': [0, 1],
  'lib/features/player/player_screen.dart': [4, 0],
  'lib/features/player/seek_preview.dart': [2, 2],
  'lib/features/player/subtitle_font_service.dart': [1, 0],
  'lib/features/player/tv_av_native_player.dart': [1, 2],
  'lib/features/player/tv_exo_controller.dart': [2, 0],
  'lib/features/player/tv_exo_player_screen.dart': [2, 0],
  'lib/features/player/tv_exo_spike_screen.dart': [3, 0],
  'lib/features/player/tv_native_player.dart': [1, 1],
  'lib/features/settings/buffer_cache_screen.dart': [1, 0],
  'lib/features/settings/download_location_screen.dart': [1, 0],
  'lib/features/settings/settings_about.dart': [0, 1],
  'lib/features/settings/settings_screen.dart': [0, 1],
  'lib/features/settings/tracker_settings_screen.dart': [0, 1],
  'lib/features/sources/hutatsu_sources_screen_phone.dart': [2, 0],
  'lib/features/sources/hutatsu_sources_screen_tv.dart': [1, 0],
  'lib/features/sources/manage_source_route.dart': [0, 1],
  'lib/features/sources/mangayomi_sources_screen.dart': [1, 0],
  'lib/features/sources/providers_hub_screen.dart': [2, 0],
  'lib/features/sources/suggested_repo_section.dart': [1, 0],
  'lib/features/sources/suggested_repos.dart': [1, 0],
  'lib/features/tts/system_tts.dart': [1, 0],
  'lib/l10n/_en_keys.json': [7, 0],
  'lib/l10n/app_ar.arb': [9, 0],
  'lib/l10n/app_de.arb': [9, 0],
  'lib/l10n/app_en.arb': [12, 0],
  'lib/l10n/app_es.arb': [9, 0],
  'lib/l10n/app_fr.arb': [9, 0],
  'lib/l10n/app_id.arb': [12, 0],
  'lib/l10n/app_it.arb': [9, 0],
  'lib/l10n/app_ja.arb': [9, 0],
  'lib/l10n/app_localizations.dart': [9, 12],
  'lib/l10n/app_localizations_ar.dart': [12, 0],
  'lib/l10n/app_localizations_de.dart': [12, 0],
  'lib/l10n/app_localizations_en.dart': [12, 0],
  'lib/l10n/app_localizations_es.dart': [12, 0],
  'lib/l10n/app_localizations_fr.dart': [12, 0],
  'lib/l10n/app_localizations_id.dart': [12, 0],
  'lib/l10n/app_localizations_it.dart': [12, 0],
  'lib/l10n/app_localizations_ja.dart': [12, 0],
  'lib/l10n/app_localizations_pt.dart': [12, 0],
  'lib/l10n/app_localizations_tr.dart': [12, 0],
  'lib/l10n/app_localizations_zh.dart': [21, 0],
  'lib/l10n/app_pt.arb': [9, 0],
  'lib/l10n/app_tr.arb': [9, 0],
  'lib/l10n/app_zh.arb': [9, 0],
  'lib/l10n/app_zh_TW.arb': [9, 0],
};

/// Community-host hits allowed anywhere in the checkout: exact path +
/// exact hit-lines. The keiyoushi fixture is a verbatim third-party
/// extension index (its own Discord), not a Hutatsu community link;
/// any second hit-line in it, or a hit anywhere else, fails.
const _communityAllowlist = <String, int>{
  'test/fixtures/keiyoushi_index.json': 1,
};

/// Path names matching the legacy pattern, exact paths only: deployed
/// systemd unit names under server/sync (class C calls; renaming the
/// units would break the running sync/bridge services). A copy of one
/// of these names anywhere else, or any other legacy-named path, fails.
const _pathAllowlist = <String>{
  'server/sync/zangetsu-content-bridge.service',
  'server/sync/zangetsu-db-backup.service',
  'server/sync/zangetsu-db-backup.timer',
  'server/sync/zangetsu-history-bridge.service',
  'server/sync/zangetsu-jwks-refresh.service',
  'server/sync/zangetsu-jwks-refresh.timer',
  'server/sync/zangetsu-klipy-proxy.service',
  'server/sync/zangetsu-library-bridge.service',
  'server/sync/zangetsu-stremio-proxy.service',
  'server/sync/zangetsu-sync-stage.service',
};

void main() {
  group('public surface grep gate', () {
    Map<String, String> scanDir(String root) {
      final out = <String, String>{};
      for (final entity in Directory(root).listSync(recursive: true)) {
        if (entity is! File) continue;
        if (_isGenerated(entity.path)) continue;
        final dot = entity.path.lastIndexOf('.');
        if (dot >= 0 &&
            _binaryExtensions
                .contains(entity.path.substring(dot).toLowerCase())) {
          continue;
        }
        try {
          out[entity.path] = entity.readAsStringSync();
        } on FileSystemException {
          continue;
        } on FormatException {
          continue;
        }
      }
      return out;
    }

    Map<String, String> scanRoot() {
      final out = <String, String>{};
      for (final entity in Directory('.').listSync()) {
        if (entity is! File) continue;
        final p = entity.path.startsWith('./')
            ? entity.path.substring(2)
            : entity.path;
        try {
          out[p] = entity.readAsStringSync();
        } on FileSystemException {
          continue;
        } on FormatException {
          continue;
        }
      }
      return out;
    }

    Map<String, int> nameCounts(Map<String, String> files) => {
          for (final e in files.entries)
            if (_hits(e.value) > 0) e.key: _hits(e.value),
        };

    test('sentinel: directory scan covers every root', () {
      expect(scanDir('lib').length, greaterThan(700),
          reason: 'lib scan sentinel');
      expect(scanRoot().length, greaterThanOrEqualTo(15),
          reason: 'root scan sentinel');
      expect(scanDir('.github').length, greaterThanOrEqualTo(10),
          reason: '.github scan sentinel');
      final all = _scanAll();
      expect(all.length, greaterThan(2000), reason: 'scanAll sentinel');
      for (final root in [
        'lib', 'test', 'android', 'ios', 'tvos', 'apple', 'server',
        'cloudflare', 'supabase', 'assets', 'extractors', 'providers',
        'tool', 'js_harness', 'scripts', 'tools', 'third_party',
        'web_reset', '.github', '.vscode',
      ]) {
        expect(all.keys.any((p) => p.startsWith('$root/')), isTrue,
            reason: '$root not covered by scanAll');
      }
      // docs/ is gitignored internal docs: covered when present.
      if (Directory('docs').existsSync() &&
          Directory('docs')
              .listSync(recursive: true)
              .whereType<File>()
              .isNotEmpty) {
        expect(_listAllPaths().any((p) => p.startsWith('docs/')), isTrue,
            reason: 'docs not covered by path scan');
      }
      for (final p in [
        ..._rootAllowlist.keys,
        ..._extraSurface.keys,
        ..._libBaseline.keys,
        ..._communityAllowlist.keys,
        ..._pathAllowlist,
      ]) {
        expect(File(p).existsSync(), isTrue, reason: '$p missing');
      }
    });

    test('lib/** name hits match exact per-file code/comment baseline', () {
      final actual = <String, List<int>>{};
      scanDir('lib').forEach((p, content) {
        final hits = _nameHitsSplit(content);
        if (hits[0] + hits[1] > 0) actual[p] = hits;
      });
      final problems = _libProblems(actual, _libBaseline);
      expect(problems, isEmpty, reason: problems.join('\n'));
    });

    test('root + .github + extra name hits match exact B/C allowlist', () {
      final problems = <String>[
        ..._countProblems(nameCounts(scanRoot()), _rootAllowlist),
        // .github has no B/C allowance: every file must be zero.
        ..._countProblems(nameCounts(scanDir('.github')), const {}),
        ..._countProblems(
            nameCounts({for (final p in _extraSurface.keys) p: _read(p)}),
            _extraSurface),
      ];
      expect(problems, isEmpty, reason: problems.join('\n'));
    });

    test('old community/donate hosts match exact allowlist on every root',
        () {
      final actual = <String, int>{};
      _scanAll().forEach((p, content) {
        final n = _communityHits(content);
        if (n > 0) actual[p] = n;
      });
      final problems = _countProblems(actual, _communityAllowlist);
      expect(problems, isEmpty, reason: problems.join('\n'));
    });

    test('legacy pattern in path names matches exact class-C allowlist', () {
      final problems = <String>[
        for (final p in _listAllPaths())
          if (_pattern.hasMatch(p) && !_pathAllowlist.contains(p)) p,
      ]..sort();
      expect(problems, isEmpty, reason: problems.join('\n'));
      for (final p in _pathAllowlist) {
        expect(File(p).existsSync(), isTrue, reason: '$p missing (stale)');
      }
      // JS templates are Hutatsu, not the legacy WATCH_APP name.
      for (final p in ['extractors/_template.js', 'providers/_template.js']) {
        expect(_read(p), contains('HUTATSU'), reason: p);
        expect(_read(p), isNot(contains('WATCH_APP')), reason: p);
      }
      // tvos lockfile points at the in-repo pod by relative path; pod
      // name, version and checksum resolution is unchanged.
      final lock = _read('tvos/Podfile.lock');
      expect(lock, contains('../third_party/sqflite_tvos/tvos'));
      expect(_pattern.hasMatch(lock), isFalse, reason: 'tvos/Podfile.lock');
    });

    test('community pattern flags invites, not gateway or coffee label',
        () {
      expect(_communityHits('join https://discord.gg/abc123'), 1);
      expect(_communityHits('https://t.me/SomeChannel'), 1);
      expect(_communityHits('https://buymeacoffee.com/someone'), 1);
      expect(_communityHits('join https://www.discord.gg/abc123'), 1);
      expect(_communityHits('https://www.t.me/SomeChannel'), 1);
      expect(_communityHits('https://discord.com/invite/abc123'), 1);
      expect(_communityHits('https://www.discord.com/invite/abc123'), 1);
      expect(_communityHits('https://telegram.me/SomeChannel'), 1);
      expect(_communityHits('https://www.telegram.me/SomeChannel'), 1);
      expect(_communityHits('https://discordapp.com/invite/abc123'), 1);
      expect(_communityHits('wss://gateway.discord.gg/?v=10'), 0);
      expect(_communityHits('https://gateway.discord.gg/?v=10'), 0);
      expect(
          _communityHits('https://cdn.discordapp.com/avatars/1/a.png'), 0);
      expect(_communityHits('"buyMeACoffee": "Buy me a coffee"'), 0);
      expect(_hits('clean Hutatsu text'), 0);
      expect(_hits('${_read('NOTICE.md')}\nZangetsu'),
          _rootAllowlist['NOTICE.md']! + 1);
    });

    test('swap cannot pass: visible hit traded for a comment still fails',
        () {
      // Same aggregate total (1) on both sides, different file and kind:
      // per-file exact code/comment counts flag both sides of the swap.
      final swapped = _libProblems(
        {
          'lib/visible.dart': [1, 0],
        },
        {
          'lib/internal.dart': [0, 1],
        },
      );
      expect(swapped.length, 2, reason: swapped.join('\n'));
      // Same file, internal comment traded for a visible code hit.
      expect(
          _libProblems({
            'lib/a.dart': [1, 0]
          }, {
            'lib/a.dart': [0, 1]
          }).length,
          1);
      // A brand-new public file with a hit has no allowance.
      expect(_countProblems({'README.md': 1}, const {}), hasLength(1));
      expect(
          _libProblems({
            'lib/new_file.dart': [1, 0]
          }, const {}),
          hasLength(1));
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
      final readme = _read('README.md');
      expect(readme.toLowerCase(), isNot(contains('discord.gg/')));
      expect(readme.toLowerCase(), isNot(contains('t.me/')));
      expect(readme.toLowerCase(), isNot(contains('buymeacoffee.com')));
      expect(readme, isNot(contains('JOIN_DISCORD')));
      expect(readme, isNot(contains('## 🌐 Communities')));
      // Orphan release script and its workflow comment are gone.
      expect(File('.github/scripts/codeberg-release.sh').existsSync(),
          isFalse);
      expect(_read('.github/workflows/ci.yml').toLowerCase(),
          isNot(contains('codeberg')));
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
    // Exact remaining legacy-pattern lines per root after R66: class B
    // attribution + class C calls/persisted/wire + class D internal
    // names deliberately not mass-renamed (l10n keys/generated, channel
    // names, fixtures, deployed unit names). Every root in the checkout
    // is locked, including zero roots and root files: an increase in
    // one root cannot be offset by a decrease in another, a hit in a
    // brand-new root has no allowance, and lib/** is also exact per
    // file code/comment above, so a visible lib hit cannot be offset
    // by deleting an internal comment. A sweep that lowers a root must
    // lower its number in the same change. Generated output segments
    // are skipped (see _scanAll); this gate file is excluded (probes).
    test('legacy pattern lines per root do not move (ratchet 1037)', () {
      const expected = <String, int>{
        '(root)': 23,
        'lib': 483,
        'test': 267,
        'android/app/src/main': 96,
        'android (outside main)': 3,
        'apple': 7,
        'server': 116,
        'cloudflare': 11,
        'ios': 14,
        'tvos': 9,
        'supabase': 5,
        'assets': 1,
        'extractors': 0,
        'providers': 0,
        'tool': 1,
        'js_harness': 1,
        'docs': 0,
        'scripts': 0,
        'tools': 0,
        'third_party': 0,
        'web_reset': 0,
        '.github': 0,
        '.vscode': 0,
      };
      final actual = <String, int>{};
      var files = 0;
      _scanAll().forEach((path, content) {
        files++;
        final n = _hits(content);
        if (n == 0) return;
        final root = !path.contains('/')
            ? '(root)'
            : path.startsWith('android/app/src/main/')
                ? 'android/app/src/main'
                : path.startsWith('android/')
                    ? 'android (outside main)'
                    : path.split('/').first;
        actual[root] = (actual[root] ?? 0) + n;
      });
      expect(files, greaterThan(2000), reason: 'ratchet sentinel');
      final problems = _countProblems(actual, expected);
      expect(problems, isEmpty, reason: problems.join('\n'));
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
