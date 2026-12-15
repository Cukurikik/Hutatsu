// R66 branding gate: no legacy-project trace on Hutatsu's public surface,
// while GPL attribution (class B) and decided legacy calls (class C) stay.
// The scan is directory-driven over every root in the checkout (lib/**,
// root files, .github/**, android/**, ios/**, tvos/**, server/**,
// cloudflare/**, supabase/**, assets/**, docs/** when present, and any
// other top-level directory), not a frozen file list: a new file or a
// new root with a hit fails by default. Only known generated roots
// (build/, .dart_tool/, ios/Pods/, android/.gradle/, ...; see
// _generatedRoots) are skipped: a build/ or Pods/ segment anywhere
// else (lib/build/, server/node_modules/) is scanned like any source.
// Allowlist / baseline entries are exact path + exact hit-line content
// (trimmed), never count alone: substituting a different hit line in
// an allowlisted file at the same count fails, and a stale entry also
// fails, so the lists must shrink. lib/** lines are split code vs
// comment per file, so a visible hit cannot be offset by deleting an
// internal comment (same file or not). Path names are
// checked too, with an exact class-C allowlist for deployed unit files.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/app_config.dart';
import 'package:hutatsu/core/discord/discord_config.dart';
import 'package:hutatsu/core/environment.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/team_section.dart';
import 'package:hutatsu/features/search/bloc/search_state.dart';
import 'package:hutatsu/features/sources/suggested_repos.dart';

final _pattern = RegExp(r'zangetsu|spyou|krishna|watch_app', caseSensitive: false);

int _hits(String content) =>
    content.split('\n').where(_pattern.hasMatch).length;

String _read(String path) => File(path).readAsStringSync();

/// Old-community / donate hosts carry no legacy name, so the name pattern
/// alone missed them (README Discord invite). Official invite/donate
/// host variants covered: discord.gg/, discord.com/invite/ and
/// discordapp.com/invite/ with www./canary./ptb. prefixes, t.me/,
/// telegram.me/ and telegram.dog/ with optional www., buymeacoffee.com
/// and its bmc.link short host. The host must not be any other
/// subdomain: wss://gateway.discord.gg/ is Discord's API gateway, not
/// an invite, and cdn.discordapp.com is an asset host. The generic l10n
/// label/key "buyMeACoffee" is not a link and does not match.
final _communityPattern = RegExp(
    r'(^|[^A-Za-z0-9_.])((www\.|canary\.|ptb\.)?'
    r'(discord\.com/invite/|discordapp\.com/invite/)|'
    r'(www\.)?(discord\.gg/|t\.me/|telegram\.me/|telegram\.dog/))|'
    r'buymeacoffee\.com|'
    r'(^|[^A-Za-z0-9_.])(www\.)?bmc\.link(/|[^A-Za-z0-9-]|$)',
    caseSensitive: false);

int _communityHits(String content) =>
    content.split('\n').where(_communityPattern.hasMatch).length;

/// Trimmed lines matching [pattern], in file order: the unit every
/// allowlist binds, so content substitution at equal count fails.
List<String> _hitLines(String content, RegExp pattern) => [
      for (final line in content.split('\n'))
        if (pattern.hasMatch(line)) line.trim(),
    ];

bool _isCommentLine(String line) {
  final t = line.trimLeft();
  return t.startsWith('//') ||
      t.startsWith('/*') ||
      t.startsWith('*') ||
      t.startsWith('<!--');
}

/// Name-pattern hit lines split [code, comment], exact trimmed content.
List<List<String>> _nameLinesSplit(String content) {
  final code = <String>[];
  final comment = <String>[];
  for (final line in content.split('\n')) {
    if (!_pattern.hasMatch(line)) continue;
    ( _isCommentLine(line) ? comment : code).add(line.trim());
  }
  return [code, comment];
}

bool _sameLines(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  final sa = [...a]..sort();
  final sb = [...b]..sort();
  for (var i = 0; i < sa.length; i++) {
    if (sa[i] != sb[i]) return false;
  }
  return true;
}

/// Exact-content allowlist check: same path and same count is not
/// enough; the hit lines themselves must match as a multiset.
List<String> _lineProblems(
    Map<String, List<String>> actual, Map<String, List<String>> allowed) {
  final problems = <String>[];
  for (final p in {...actual.keys, ...allowed.keys}) {
    final a = actual[p] ?? const <String>[];
    final b = allowed[p] ?? const <String>[];
    if (!_sameLines(a, b)) {
      problems.add('$p: hit lines differ '
          '(actual ${a.length}, allowlist ${b.length}): '
          'actual-only ${a.where((l) => !b.contains(l)).toList()} '
          'allowlist-only ${b.where((l) => !a.contains(l)).toList()}');
    }
  }
  return problems..sort();
}

List<String> _libLineProblems(Map<String, List<List<String>>> actual,
    Map<String, List<List<String>>> baseline) {
  final problems = <String>[];
  for (final p in {...actual.keys, ...baseline.keys}) {
    final a = actual[p] ?? const [<String>[], <String>[]];
    final b = baseline[p] ?? const [<String>[], <String>[]];
    if (!_sameLines(a[0], b[0]) || !_sameLines(a[1], b[1])) {
      problems.add('$p: code/comment hit lines differ '
          '(actual ${a[0].length}/${a[1].length}, '
          'baseline ${b[0].length}/${b[1].length})');
    }
  }
  return problems..sort();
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

const _binaryExtensions = {
  '.png', '.jpg', '.jpeg', '.gif', '.webp', '.ico',
  '.so', '.jar', '.zip', '.ttf', '.otf', '.mp3', '.mp4',
  '.aab', '.apk', '.woff', '.woff2', '.pdf', '.bin',
  '.dylib', '.dll', '.exe', '.class', '.dex', '.keystore', '.jks',
};

/// Known generated roots, never public surface: not scanned for
/// content or path names, and not descended into. Exclusion is by
/// exact root path only: a segment named build/Pods/node_modules/etc.
/// at any other position (lib/build/, server/node_modules/,
/// lib/Pods/) is ordinary source and is scanned.
const _generatedRoots = {
  '.git',
  'build',
  '.dart_tool',
  '.gradle',
  'DerivedData',
  'node_modules',
  'android/.gradle',
  'android/build',
  'android/app/build',
  'ios/Pods',
  'ios/Flutter/ephemeral',
  'ios/.symlinks',
  'ios/build',
  'tvos/Pods',
  'tvos/Flutter/ephemeral',
  'tvos/.symlinks',
  'macos/Pods',
  'macos/Flutter/ephemeral',
  'macos/.symlinks',
  'linux/flutter/ephemeral',
  'windows/flutter/ephemeral',
};

/// This gate file holds the probe strings, so it is the one file the
/// whole-checkout scans exclude (exact path; siblings are scanned).
const _gateFile = 'test/core/branding/legacy_trace_gate_test.dart';

bool _isGenerated(String path) {
  final p = path.startsWith('./') ? path.substring(2) : path;
  return _generatedRoots.any((r) => p == r || p.startsWith('$r/'));
}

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

/// Root files: exact allowed name-pattern hit lines (B/C only), bound
/// by content, not count: substituting a different hit line in the
/// same file at the same count still fails. Every other root file is
/// scanned and must have zero. Community hosts are checked over
/// every root against _communityAllowlist below.
const _rootAllowlist = <String, List<String>>{
  // B: based-on attribution (2) + Aniyomi path (1); C: legacy avatar
  // host for a runtime-loaded GIF (1), until the asset moves.
  "NOTICE.md": [
    "Hutatsu is based on Zangetsu. Original work:",
    "Copyright (C) 2026 Krishna Vishwakarma (https://github.com/Spyou),",
    "android/app/src/main/kotlin/com/spyou/watch_app/aniyomi/) are derived from",
    "https://avatars.zangetsu.online/voice-search/zoro-hearing-bf88c2298404.gif",
  ],
  // B: GPLv3 section 7 additional terms of the original work, retained.
  "LICENSE": [
    "ADDITIONAL TERMS UNDER GPLv3 SECTION 7 — SPECIFIC TO ZANGETSU",
    "The following additional terms apply to Zangetsu, as permitted under",
    "This License does not grant any right to use the name \"Zangetsu\",",
    "advertised under the name \"Zangetsu\" or any confusingly similar name",
    "official Zangetsu project, or as being endorsed, certified, or",
    "unofficial, or forked version, distinct from the original Zangetsu.",
    "retain a clearly visible statement crediting the original Zangetsu",
    "You may not use the name of the original author(s) of Zangetsu to",
    "agree to indemnify the original author(s) of Zangetsu for any",
    "How to Apply This License to Zangetsu",
    "Zangetsu",
    "Copyright (C) 2026  Spyou",
    "Original work contact: @Spyou (https://github.com/Spyou)",
  ],
  // B: third-party path line only.
  "LICENSE-Apache-2.0.txt": [
    "android/app/src/main/kotlin/com/spyou/watch_app/aniyomi/",
  ],
  // C: source-bridge dependency (2) + tracker redirect comment (1).
  "pubspec.yaml": [
    "zangetsu_source_bridge:",
    "url: https://github.com/Spyou/Zangetsu-Source-Bridge.git",
    "# Capture the OAuth redirect (zangetsu://anilist-auth) back into the app for",
  ],
  // C: source-bridge lock entries (2).
  "pubspec.lock": [
    "zangetsu_source_bridge:",
    "url: \"https://github.com/Spyou/Zangetsu-Source-Bridge.git\"",
  ],
};

/// Scanned surfaces outside lib/**, root and .github/**: exact B/C
/// hit lines, bound by content like _rootAllowlist.
const _extraSurface = <String, List<String>>{
  // B: third-party path line only.
  "assets/licenses/adaptive_palette.txt": [
    "android/app/src/main/kotlin/com/spyou/watch_app/aniyomi/",
  ],
  // C: method channel (2) + keychain service (1) + mDNS type (2) +
  // queue label (1) + legacy scheme accept (1).
  "apple/AppleCompanionServices.swift": [
    "/// Dart talks to it over the `zangetsu/apple_companion` method channel; every",
    "/// The TV's advertised `_zangetsu-remote._tcp` service, if published.",
    "let channel = FlutterMethodChannel(name: \"zangetsu/apple_companion\", binaryMessenger: messenger)",
    "kSecAttrService as String: \"zangetsu.companion\", kSecAttrAccount as String: \"pairing\"]",
    "browser?.searchForServices(ofType: \"_zangetsu-remote._tcp.\", inDomain: \"local.\")",
    "let service = NetService(domain: \"local.\", type: \"_zangetsu-remote._tcp.\", name: \"Hutatsu Apple TV\", port: Int32(port))",
    "let url = URL(string: raw), url.scheme == \"zangetsu-remote\", url.host == \"remote\" else { return }",
  ],
  // C: JWKS path (1).
  "server/sync/klipy_proxy.py": [
    "\"SUPABASE_JWKS_PATH\", \"/etc/zangetsu-sync/jwks.json\"",
  ],
  // C: JWKS path (1).
  "server/sync/stremio_proxy.py": [
    "os.environ.get('SUPABASE_JWKS_PATH', '/etc/zangetsu-sync/jwks.json'),",
  ],
  // Swept clean; kept so a reintroduced hit is named here.
  "cloudflare/log-intake/src/index.js": [],
  // C: deployed worker URL documented as legacy backend (1).
  "cloudflare/log-intake/README.md": [
    "Deployed at `https://zangetsu-logs.log-intake.workers.dev` — that URL is",
  ],
};

/// lib/** exact per-file [code, comment] name-pattern hit lines:
/// class C calls/persisted/wire values (channels, tracker scheme,
/// siteBaseUrl in environment.dart until hutatsu.vercel.app serves
/// /open/ /pair/ /tv-connect/, kAppId + legacy hosts/folder in
/// app_config.dart, legacy-app package, provider index URL in
/// suggested_repos.dart, legacy card comment in
/// settings_about.dart) plus class D internal names not
/// mass-renamed (l10n keys/generated, identifiers). Lines are bound
/// by exact content (trimmed), split code vs comment: swapping a
/// visible hit for a different line at the same count, or trading
/// a comment for code, fails. Files not listed must have zero; any
/// new hit, new file, or stale entry fails. Edit an entry in the
/// same change that sweeps or legitimately changes its line.
const _libBaseline = <String, List<List<String>>>{
  "lib/core/anilist/anilist_graphql.dart": [
    [],
    [
      "/// AniList 403s the app-wide Dio User-Agent (`WATCH_APP`) and anonymous calls",
    ],
  ],
  "lib/core/anilist/anilist_service.dart": [
    [],
    [
      "//   zangetsu://anilist-auth#access_token=...&token_type=Bearer&expires_in=NNN",
    ],
  ],
  "lib/core/aniyomi/aniyomi_extension_service.dart": [
    [
      "static const MethodChannel _channel = MethodChannel('zangetsu/aniyomi');",
    ],
    [
      "/// Dart-side wrapper around the `zangetsu/aniyomi` [MethodChannel].",
    ],
  ],
  "lib/core/aniyomi/aniyomi_image_provider.dart": [
    [
      "const MethodChannel _kAniChannel = MethodChannel('zangetsu/aniyomi');",
    ],
    [
      "// browsing/playback) via the `zangetsu/aniyomi` method channel's `getImage`",
    ],
  ],
  "lib/core/aniyomi/aniyomi_provider.dart": [
    [
      "const MethodChannel _aniChannel = MethodChannel('zangetsu/aniyomi');",
    ],
    [
      "/// All data methods forward to the `zangetsu/aniyomi` channel, which Task 7",
    ],
  ],
  "lib/core/app_config.dart": [
    [
      "const AppId kAppId = AppId('watch_app');",
      "const ApiUrl kLogIntakeUrl = ApiUrl('https://zangetsu-logs.log-intake.workers.dev');",
      "WebUrl('https://avatars.zangetsu.online/profile-picker/manifest.json');",
      "const String kLegacyDownloadsFolder = 'Zangetsu';",
    ],
    [],
  ],
  "lib/core/app_icon/app_icon_service.dart": [
    [
      "static const _ch = MethodChannel('zangetsu/app_icon');",
    ],
    [],
  ],
  "lib/core/backup/backup_payload.dart": [
    [
      "const _kApp = 'zangetsu';",
    ],
    [],
  ],
  "lib/core/backup/sources_backup.dart": [
    [
      "import 'package:zangetsu_source_bridge/zangetsu_source_bridge.dart';",
    ],
    [],
  ],
  "lib/core/cast/cast_controller.dart": [
    [
      "static const _method = MethodChannel('zangetsu/cast');",
      "static const _events = EventChannel('zangetsu/cast/events');",
    ],
    [
      "/// Thin Flutter wrapper around the `zangetsu/cast` native MethodChannel.",
    ],
  ],
  "lib/core/dexgate/dex_trust.dart": [
    [
      "const channel = MethodChannel('zangetsu/aniyomi');",
    ],
    [],
  ],
  "lib/core/di/injector.dart": [
    [
      "import 'package:zangetsu_source_bridge/zangetsu_source_bridge.dart';",
      "const MethodChannel _novelHttp = MethodChannel('zangetsu/novel_http');",
      "const _deviceChannel = MethodChannel('com.spyou.watch_app/device');",
      "forceTvPreview: const bool.fromEnvironment('ZANGETSU_TV_PREVIEW'),",
    ],
    [
      "// Share deep links (hutatsu://open?… — legacy zangetsu://open also",
      "// Chromecast session controller. Wraps the native zangetsu/cast channel.",
    ],
  ],
  "lib/core/discord/discord_sdk_gateway.dart": [
    [
      "static const _channel = MethodChannel('zangetsu/discord_presence');",
    ],
    [],
  ],
  "lib/core/download/download_manager.dart": [
    [
      "static const String _sharedDir = 'Zangetsu';",
      "'zangetsu/download',",
      "'com.spyou.watch_app/device',",
    ],
    [],
  ],
  "lib/core/download/download_service.dart": [
    [
      "static const ChannelId channelId = ChannelId('zangetsu_downloads');",
      "static const String sharedDir = 'Zangetsu';",
    ],
    [],
  ],
  "lib/core/echo/echo_extension_service.dart": [
    [
      "static const MethodChannel _channel = MethodChannel('zangetsu/echo');",
    ],
    [],
  ],
  "lib/core/environment.dart": [
    [
      "defaultValue: 'https://sync.zangetsu.online',",
      "static const BaseUrl siteBaseUrl = BaseUrl('https://zangetsu.online');",
      "static const String trackerRedirectScheme = 'zangetsu';",
    ],
    [],
  ],
  "lib/core/ireader/ireader_extension_service.dart": [
    [
      "static const MethodChannel _channel = MethodChannel('zangetsu/ireader');",
    ],
    [
      "/// Dart-side wrapper around the `zangetsu/ireader` [MethodChannel].",
    ],
  ],
  "lib/core/ireader/ireader_provider.dart": [
    [
      "const MethodChannel _ireaderChannel = MethodChannel('zangetsu/ireader');",
    ],
    [
      "/// All data methods forward to the `zangetsu/ireader` channel. The bridge's",
    ],
  ],
  "lib/core/kotatsu/kotatsu_extension_service.dart": [
    [
      "static const MethodChannel _channel = MethodChannel('zangetsu/kotatsu');",
    ],
    [
      "/// Dart side of the `zangetsu/kotatsu` channel (ronde 57):",
    ],
  ],
  "lib/core/kotatsu/kotatsu_image_provider.dart": [
    [
      "const MethodChannel _channel = MethodChannel('zangetsu/kotatsu');",
    ],
    [],
  ],
  "lib/core/kotatsu/kotatsu_provider.dart": [
    [
      "const MethodChannel kotatsuChannel = MethodChannel('zangetsu/kotatsu');",
    ],
    [],
  ],
  "lib/core/legacy_app/legacy_app_service.dart": [
    [
      "static const String legacyPackage = 'com.spyou.watch_app';",
    ],
    [
      "/// Detects the legacy Zangetsu app (package `com.spyou.watch_app`) and",
      "/// old Zangetsu install, so installing Hutatsu can never replace or remove",
    ],
  ],
  "lib/core/mangayomi/mangayomi_cloudflare.dart": [
    [
      "static const MethodChannel _channel = MethodChannel('zangetsu/mihon');",
    ],
    [],
  ],
  "lib/core/mangayomi/mangayomi_manager.dart": [
    [
      "import 'package:zangetsu_source_bridge/zangetsu_source_bridge.dart';",
    ],
    [],
  ],
  "lib/core/mangayomi/mangayomi_provider.dart": [
    [
      "import 'package:zangetsu_source_bridge/zangetsu_source_bridge.dart';",
      "'zangetsu/mihon',",
    ],
    [],
  ],
  "lib/core/mangayomi/mangayomi_source_id.dart": [
    [
      "import 'package:zangetsu_source_bridge/zangetsu_source_bridge.dart';",
    ],
    [],
  ],
  "lib/core/mihon/mihon_extension_service.dart": [
    [
      "static const MethodChannel _channel = MethodChannel('zangetsu/mihon');",
    ],
    [
      "/// Dart-side wrapper around the `zangetsu/mihon` [MethodChannel].",
    ],
  ],
  "lib/core/mihon/mihon_image_provider.dart": [
    [
      "const MethodChannel _kMihonChannel = MethodChannel('zangetsu/mihon');",
    ],
    [
      "// cookie the browse path uses) via the `zangetsu/mihon` channel's `getImage`",
    ],
  ],
  "lib/core/mihon/mihon_provider.dart": [
    [
      "const MethodChannel _mihonChannel = MethodChannel('zangetsu/mihon');",
    ],
    [
      "/// All data methods forward to the `zangetsu/mihon` channel. The bridge's",
    ],
  ],
  "lib/core/mode/content_mode.dart": [
    [
      "import 'package:zangetsu_source_bridge/zangetsu_source_bridge.dart';",
    ],
    [],
  ],
  "lib/core/network/network_client.dart": [
    [
      "userAgent: 'Mozilla/5.0 (WATCH_APP) Chrome/120.0',",
      "userAgent: 'Mozilla/5.0 (Zangetsu) Chrome/120.0',",
    ],
    [],
  ],
  "lib/core/notify/cs_notify.dart": [
    [
      "static const MethodChannel _ch = MethodChannel('zangetsu/cloudstream');",
    ],
    [],
  ],
  "lib/core/notify/notification_service.dart": [
    [
      "'zangetsu/notifications',",
    ],
    [
      "///   • Native worker (CS): the zangetsu/notifications channel — openShow for",
    ],
  ],
  "lib/core/platform/android_mpv.dart": [
    [
      "const device = MethodChannel('com.spyou.watch_app/device');",
    ],
    [],
  ],
  "lib/core/platform/apple_tv.dart": [
    [
      "final v = await const MethodChannel('com.spyou.watch_app/device')",
    ],
    [],
  ],
  "lib/core/playback/external_player.dart": [
    [
      "static const MethodChannel _ch = MethodChannel('zangetsu/external_player');",
    ],
    [
      "/// Bridge to the native `zangetsu/external_player` channel: lists installed",
    ],
  ],
  "lib/core/playback/playback_prefs.dart": [
    [
      "static const PlayerId androidPlayerId = PlayerId('zangetsu.android.player');",
    ],
    [
      "/// Whether installed extensions (Zangetsu / CloudStream / Aniyomi) auto-update",
      "/// `zangetsu/exoplayer_view` PlatformView's `creationParams` and for the",
    ],
  ],
  "lib/core/playback/subtitle_search_service.dart": [
    [
      "static const String _userAgent = 'Zangetsu v1.0.0';",
    ],
    [],
  ],
  "lib/core/profiles/profile_sources.dart": [
    [],
    [
      "/// Zangetsu (JS) sources, by `providerKey(repoUrl, sourceId)`.",
      "/// Zangetsu (JS) repos, by manifest url.",
    ],
  ],
  "lib/core/provider/cloudstream_provider.dart": [
    [
      "const MethodChannel _csChannel = MethodChannel('zangetsu/cloudstream');",
    ],
    [],
  ],
  "lib/core/provider/cs_dns.dart": [
    [
      "static const MethodChannel _ch = MethodChannel('zangetsu/cloudstream');",
    ],
    [],
  ],
  "lib/core/provider/cs_repo_url.dart": [
    [
      "const String _lookupUserAgent = 'Mozilla/5.0 (Android) Zangetsu';",
    ],
    [],
  ],
  "lib/core/provider/provider_manager.dart": [
    [
      "static const MethodChannel _cf = MethodChannel('zangetsu/cloudstream');",
    ],
    [
      "// OWNER-DISABLED 2026-10-03: Zangetsu-provider Cloudflare handling is",
      "// `chapters`; Zangetsu's MediaDetail reads `episodes` (Task E4 compat",
      "// alias). Only fills in when `episodes` is absent, so a Zangetsu-shaped",
    ],
  ],
  "lib/core/provider/provider_registry.dart": [
    [],
    [
      "/// Empty when the manifest declares no `logo`, which is every Zangetsu source",
    ],
  ],
  "lib/core/reading/manga_translation/manga_translation_platform.dart": [
    [
      "'zangetsu/manga_translation',",
    ],
    [],
  ],
  "lib/core/reading/page_file_cache.dart": [
    [
      "final channel = mihonId != null ? 'zangetsu/mihon' : 'zangetsu/aniyomi';",
    ],
    [],
  ],
  "lib/core/reading/tiles/tile_decoder.dart": [
    [
      "static const _channel = MethodChannel('zangetsu/tiles');",
    ],
    [
      "/// Decodes tiles via the native `zangetsu/tiles` MethodChannel",
    ],
  ],
  "lib/core/reading/volume_keys.dart": [
    [
      "static const MethodChannel _ch = MethodChannel('zangetsu/volume_keys');",
    ],
    [],
  ],
  "lib/core/repository/source_actions.dart": [
    [],
    [
      "// Zangetsu (JS) sources: settings exist when the provider publishes a schema.",
      "// Zangetsu (JS) source: the same screen the Sources page opens, keyed by the",
    ],
  ],
  "lib/core/share/open_link_service.dart": [
    [
      "if ((uri.scheme == 'hutatsu-remote' || uri.scheme == 'zangetsu-remote') &&",
    ],
    [
      "/// (`hutatsu://pair?…` or `https://zangetsu.online/pair/?…`) and opens the",
      "/// `zangetsu` scheme is still accepted for legacy links and tracker OAuth",
      "// `zangetsu-remote` scheme (older TVs still emit the legacy one).",
      "// landing page). Same payload either way. Legacy zangetsu://pair links",
    ],
  ],
  "lib/core/share/pair_link.dart": [
    [],
    [
      "/// website (`https://zangetsu.online/pair/…`) or the `hutatsu://pair` /",
      "/// `zangetsu://pair` deeplink.",
      "/// Accepts `hutatsu://pair?…`, `zangetsu://pair?…` and the configured [Environment.sitePairUrl].",
      "// `hutatsu` scheme (share/open links) or the legacy `zangetsu` scheme",
    ],
  ],
  "lib/core/share/share_link.dart": [
    [],
    [
      "///   `https://…/Zangetsu-Site/open/?s=<source>&u=<url>&t=<title>&y=<a|m>&c=<cover>`",
      "/// The legacy `zangetsu://open` scheme is still accepted, the same way",
    ],
  ],
  "lib/core/storage/storage_info.dart": [
    [
      "static const MethodChannel _channel = MethodChannel('zangetsu/storage');",
    ],
    [],
  ],
  "lib/core/stremio/stremio_link_session.dart": [
    [
      "import 'package:zangetsu_source_bridge/stremio.dart';",
    ],
    [],
  ],
  "lib/core/stremio/stremio_manager.dart": [
    [
      "import 'package:zangetsu_source_bridge/stremio.dart';",
    ],
    [],
  ],
  "lib/core/stremio/stremio_provider.dart": [
    [
      "import 'package:zangetsu_source_bridge/stremio.dart';",
    ],
    [],
  ],
  "lib/core/stremio/stremio_stream_mapping.dart": [
    [
      "import 'package:zangetsu_source_bridge/stremio.dart';",
    ],
    [],
  ],
  "lib/core/stremio/stremio_subtitles.dart": [
    [
      "import 'package:zangetsu_source_bridge/stremio.dart';",
    ],
    [],
  ],
  "lib/core/supabase/auth_route.dart": [
    [
      "? 'https://sb.zangetsu.online'",
    ],
    [],
  ],
  "lib/core/torrent/torrent_download_service.dart": [
    [
      "MethodChannel('com.spyou.watch_app/torrent_download');",
      "EventChannel('com.spyou.watch_app/torrent_download/events');",
    ],
    [],
  ],
  "lib/core/torrent/torrent_service.dart": [
    [
      "'com.spyou.watch_app/torrent',",
      "'com.spyou.watch_app/torrent/events',",
    ],
    [],
  ],
  "lib/core/tsundoku/tsundoku_extension_service.dart": [
    [
      "static const MethodChannel _channel = MethodChannel('zangetsu/tsundoku');",
    ],
    [
      "/// Dart-side wrapper around the `zangetsu/tsundoku` [MethodChannel].",
    ],
  ],
  "lib/core/tsundoku/tsundoku_provider.dart": [
    [
      "const MethodChannel _tsundokuChannel = MethodChannel('zangetsu/tsundoku');",
    ],
    [
      "/// All data methods forward to the `zangetsu/tsundoku` channel. The bridge's",
    ],
  ],
  "lib/core/tv/tv_keyboard_bridge.dart": [
    [
      "static const _channel = MethodChannel('zangetsu/companion');",
    ],
    [],
  ],
  "lib/core/tv/tv_text_field.dart": [
    [
      "static const _imeChannel = MethodChannel('zangetsu/ime');",
    ],
    [],
  ],
  "lib/core/ui/source_switcher.dart": [
    [
      "import 'package:zangetsu_source_bridge/zangetsu_source_bridge.dart';",
    ],
    [],
  ],
  "lib/core/update/update_service.dart": [
    [],
    [
      "/// would silently \"update\" Hutatsu installs back to Zangetsu.",
      "// (VIP-Potato/Zangetsu) as a fallback — removed here, because falling back",
      "// to it would \"update\" Hutatsu installs to upstream Zangetsu releases.",
    ],
  ],
  "lib/core/widget/continue_widget_service.dart": [
    [
      "static const _channel = MethodChannel('zangetsu/widget');",
    ],
    [],
  ],
  "lib/core/zmode/metadata_repository.dart": [
    [],
    [
      "// [category] matters for the same reason. Zangetsu JS and CloudStream",
    ],
  ],
  "lib/features/auth/pair_tv_screen.dart": [
    [
      "Text(context.l10n.openZangetsuOnYourTVAndSignInWithYourPhoneToSeeIt,",
    ],
    [
      "/// via the pairing QR — `zangetsu://pair?code=…`, or an https `/pair/` link",
    ],
  ],
  "lib/features/auth/tv_pair_screen.dart": [
    [
      ".onTheZangetsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR,",
    ],
    [],
  ],
  "lib/features/auth/tv_tracker_connect_screen.dart": [
    [
      "subtitle: context.l10n.openZangetsuOnYourNphoneAndScan,",
    ],
    [],
  ],
  "lib/features/backup/backup_screen.dart": [
    [
      ": context.l10n.savedToDownloadsZangetsu,",
      "Text(l10n.reopenZangetsuToSeeRestoredLibrarySources),",
    ],
    [
      "/// `zangetsu-backup-YYYYMMDD-HHMM.json` name (falls back to the raw name).",
    ],
  ],
  "lib/features/companion/apple_companion.dart": [
    [
      "const CompanionChannel() : super('zangetsu/companion');",
      "static const native = MethodChannel('zangetsu/apple_companion');",
      "static const _probe = 'ZANGETSU_DISCOVER_V1';",
      "if (data is! Map || data['service'] != 'zangetsu-remote') return;",
    ],
    [
      "/// Creates the shared `zangetsu/companion` channel.",
      "/// Unicast ZANGETSU_DISCOVER_V1 to each local /24; broadcast would need",
    ],
  ],
  "lib/features/companion/companion_settings_screen.dart": [
    [
      "scheme: 'zangetsu-remote',",
      "'zangetsu/voice_search',",
    ],
    [
      "/// (zangetsu-remote://remote?v=1&address=..&qr=..), PIN, address,",
    ],
  ],
  "lib/features/companion/companion_wire.dart": [
    [
      "'zangetsu-pair-v\$companionPairingVersion|\$label|\$mode|\$nonce|\$tvKey|\$clientKey|\$clientId';",
      "companionProof(shared, 'zangetsu-token|\$nonce|\$clientId');",
    ],
    [],
  ],
  "lib/features/companion/remote_session.dart": [
    [
      "uri.scheme != 'zangetsu-remote' ||",
    ],
    [
      "/// Expects `zangetsu-remote://remote?v=1&address=IP:PORT` with a 6-digit",
    ],
  ],
  "lib/features/detail/detail_screen.dart": [
    [],
    [
      "// Native OS share sheet with a Zangetsu deep link: on tap it opens the app",
      "// straight to this title (on its source) if installed, else the Zangetsu",
    ],
  ],
  "lib/features/detail/epub_export_sheet.dart": [
    [
      "sl<DownloadPrefs>().locationLabel ?? context.l10n.downloadsZangetsu;",
      "sl<DownloadPrefs>().locationLabel ?? l10n.downloadsZangetsu;",
    ],
    [],
  ],
  "lib/features/detail/stremio_episode_links_sheet.dart": [
    [
      "import 'package:zangetsu_source_bridge/stremio.dart';",
    ],
    [],
  ],
  "lib/features/downloads/downloads_screen.dart": [
    [
      "publicFallback: l10n.downloadsZangetsu,",
    ],
    [],
  ],
  "lib/features/downloads/downloads_screen_tv.dart": [
    [
      "publicFallback: l10n.downloadsZangetsu,",
      "publicFallback: l10n.downloadsZangetsu,",
    ],
    [],
  ],
  "lib/features/home/home_screen.dart": [
    [
      "if (uri.scheme != 'zangetsu' || uri.host != 'resume' || !mounted) return;",
    ],
    [
      "// The Continue Watching widget opens zangetsu://resume?s=<source>&id=<show>.",
    ],
  ],
  "lib/features/home/phone_voice_search_sheet.dart": [
    [
      "static const _channel = MethodChannel('zangetsu/phone_voice_search');",
    ],
    [],
  ],
  "lib/features/home/search_screen.dart": [
    [
      "static const _voiceChannel = MethodChannel('zangetsu/phone_voice_search');",
    ],
    [],
  ],
  "lib/features/home/search_screen_tv.dart": [
    [
      "static const _voiceChannel = MethodChannel('zangetsu/voice_search');",
    ],
    [],
  ],
  "lib/features/home/stremio_discover_sheet.dart": [
    [
      "import 'package:zangetsu_source_bridge/stremio.dart';",
    ],
    [],
  ],
  "lib/features/home/voice_search_artwork.dart": [
    [
      "'https://avatars.zangetsu.online/voice-search/zoro-hearing-bf88c2298404.gif',",
    ],
    [],
  ],
  "lib/features/player/drm_player_screen.dart": [
    [
      "viewType: 'zangetsu/exoplayer_view',",
      "viewType: 'zangetsu/exoplayer_view',",
    ],
    [],
  ],
  "lib/features/player/next_up_helpers.dart": [
    [],
    [
      "/// The two texts the native card needs, handed over `zangetsu/phone_player`.",
    ],
  ],
  "lib/features/player/phone_playback_launch.dart": [
    [
      "static const _ch = MethodChannel('zangetsu/phone_player');",
      "viewType: 'zangetsu/phone_player_dock',",
    ],
    [
      "/// Drives [PhonePlayerActivity] over `zangetsu/phone_player`.",
    ],
  ],
  "lib/features/player/player_controller.dart": [
    [],
    [
      "// Friend tapping \"Open in Zangetsu\" lands on this exact title (or the",
    ],
  ],
  "lib/features/player/player_screen.dart": [
    [
      "static const MethodChannel _pipChannel = MethodChannel('zangetsu/pip');",
      "static const _iosPipChannel = MethodChannel('zangetsu/ios_pip');",
      "_orientationTurns = const EventChannel('zangetsu/player_orientation')",
      "'com.spyou.watch_app/device',",
    ],
    [],
  ],
  "lib/features/player/seek_preview.dart": [
    [
      "static const MethodChannel _localCh = MethodChannel('zangetsu/seek_preview');",
      "'zangetsu/keyframe_thumbs',",
    ],
    [
      "///   `zangetsu/seek_preview` channel. Instant, free, reliable for files.",
      "///   keyframe needed) via the `zangetsu/keyframe_thumbs` channel. Replaces an",
    ],
  ],
  "lib/features/player/subtitle_font_service.dart": [
    [
      "'https://raw.githubusercontent.com/Spyou/Zangetsu/main/assets/fonts/';",
    ],
    [],
  ],
  "lib/features/player/tv_av_native_player.dart": [
    [
      "static const _ch = MethodChannel('zangetsu/tv_player');",
    ],
    [
      "/// Launches the Apple TV native player over `zangetsu/tv_player`.",
      "/// Channel contract mirrors Android [TvNativePlayer] on `zangetsu/tv_player`:",
    ],
  ],
  "lib/features/player/tv_exo_controller.dart": [
    [
      ": _method = MethodChannel('zangetsu/exoplayer_\$viewId'),",
      "_events = EventChannel('zangetsu/exoplayer_events_\$viewId') {",
    ],
    [],
  ],
  "lib/features/player/tv_exo_player_screen.dart": [
    [
      "viewType: 'zangetsu/exoplayer_view',",
      "viewType: 'zangetsu/exoplayer_view',",
    ],
    [],
  ],
  "lib/features/player/tv_exo_spike_screen.dart": [
    [
      "_ch = MethodChannel('zangetsu/exoplayer_\$id');",
      "viewType: 'zangetsu/exoplayer_view',",
      "viewType: 'zangetsu/exoplayer_view',",
    ],
    [],
  ],
  "lib/features/player/tv_native_player.dart": [
    [
      "static const _ch = MethodChannel('zangetsu/tv_player');",
    ],
    [
      "/// The channel is bidirectional on `zangetsu/tv_player`:",
    ],
  ],
  "lib/features/settings/buffer_cache_screen.dart": [
    [
      "static const _channel = MethodChannel('zangetsu/phone_player');",
    ],
    [],
  ],
  "lib/features/settings/download_location_screen.dart": [
    [
      "publicFallback: context.l10n.downloadsZangetsu,",
    ],
    [],
  ],
  "lib/features/settings/settings_about.dart": [
    [],
    [
      "/// One-tap removal of the legacy Zangetsu app (`com.spyou.watch_app`).",
    ],
  ],
  "lib/features/settings/settings_screen.dart": [
    [],
    [
      "/// The metadata provider store is registered by `registerZangetsuMode`,",
    ],
  ],
  "lib/features/settings/tracker_settings_screen.dart": [
    [],
    [
      "/// the token returns via the `zangetsu://…` deep link captured by the service.",
    ],
  ],
  "lib/features/sources/hutatsu_sources_screen_phone.dart": [
    [
      ": context.l10n.zangetsuProviders,",
      "label: context.l10n.addZangetsuRepo,",
    ],
    [],
  ],
  "lib/features/sources/hutatsu_sources_screen_tv.dart": [
    [
      "context.l10n.zangetsuProviders,",
    ],
    [],
  ],
  "lib/features/sources/manage_source_route.dart": [
    [],
    [
      "// Everything else is a JS provider from the Zangetsu repo — those ids carry",
    ],
  ],
  "lib/features/sources/mangayomi_sources_screen.dart": [
    [
      "import 'package:zangetsu_source_bridge/zangetsu_source_bridge.dart';",
    ],
    [],
  ],
  "lib/features/sources/providers_hub_screen.dart": [
    [
      "title: context.l10n.zangetsu,",
      "title: context.l10n.zangetsuProviders,",
    ],
    [],
  ],
  "lib/features/sources/suggested_repo_section.dart": [
    [
      "SuggestedRepoFormat.hutatsu => l10n.zangetsu,",
    ],
    [],
  ],
  "lib/features/sources/suggested_repos.dart": [
    [
      "'https://raw.githubusercontent.com/Spyou/zangetsu-providers/main/index.json',",
    ],
    [],
  ],
  "lib/features/tts/system_tts.dart": [
    [
      "androidNotificationChannelId: 'com.spyou.watch_app.novel_tts',",
    ],
    [],
  ],
  "lib/l10n/_en_keys.json": [
    [
      "\"downloadsZangetsu\": \"Downloads › Hutatsu\",",
      "\"openZangetsuOnYourNphoneAndScan\": \"Open Hutatsu on your\\\\nphone and scan\",",
      "\"onTheZangetsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR\": \"On the Hutatsu app on your phone, open\\\\n\\\"Pair a TV\\\" and enter this code — or scan the QR.\",",
      "\"openZangetsuOnYourTVAndSignInWithYourPhoneToSeeIt\": \"Open Hutatsu on your TV and sign in with your phone to see it.\",",
      "\"reopenZangetsuToSeeRestoredLibrarySources\": \"Reopen Hutatsu to see restored library & sources.\",",
      "\"zangetsuProviders\": \"Hutatsu providers\",",
      "\"addZangetsuRepo\": \"Add Hutatsu repo\",",
    ],
    [],
  ],
  "lib/l10n/app_ar.arb": [
    [
      "\"downloadsZangetsu\": \"التنزيلات › Hutatsu\",",
      "\"openZangetsuOnYourNphoneAndScan\": \"افتح Hutatsu على\\nهاتفك وامسح الرمز\",",
      "\"onTheZangetsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR\": \"في تطبيق Hutatsu على هاتفك، افتح\\n«إقران تلفاز» وأدخل هذا الرمز — أو امسح رمز QR.\",",
      "\"openZangetsuOnYourTVAndSignInWithYourPhoneToSeeIt\": \"افتح Hutatsu على تلفازك وسجّل الدخول بهاتفك لتظهر له.\",",
      "\"reopenZangetsuToSeeRestoredLibrarySources\": \"أعد فتح Hutatsu لرؤية المكتبة والمصادر المستعادة.\",",
      "\"zangetsuProviders\": \"مزوّدات Hutatsu\",",
      "\"addZangetsuRepo\": \"إضافة مستودع Hutatsu\",",
      "\"savedToDownloadsZangetsu\": \"حُفظ في التنزيلات › Hutatsu\",",
      "\"zangetsu\": \"Hutatsu\",",
    ],
    [],
  ],
  "lib/l10n/app_de.arb": [
    [
      "\"downloadsZangetsu\": \"Downloads › Hutatsu\",",
      "\"openZangetsuOnYourNphoneAndScan\": \"Öffne Hutatsu auf deinem\\\\nHandy und scanne\",",
      "\"onTheZangetsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR\": \"In der Hutatsu-App auf dem Handy öffne\\\\n„TV koppeln“ und gib diesen Code ein — oder scanne den QR.\",",
      "\"openZangetsuOnYourTVAndSignInWithYourPhoneToSeeIt\": \"Öffne Hutatsu auf der TV und melde dich mit dem Handy an, um es zu sehen.\",",
      "\"reopenZangetsuToSeeRestoredLibrarySources\": \"Hutatsu erneut öffnen, um Bibliothek & Quellen zu sehen.\",",
      "\"zangetsuProviders\": \"Hutatsu-Anbieter\",",
      "\"addZangetsuRepo\": \"Hutatsu-Repo hinzufügen\",",
      "\"savedToDownloadsZangetsu\": \"Unter Downloads gespeichert › Hutatsu\",",
      "\"zangetsu\": \"Hutatsu\",",
    ],
    [],
  ],
  "lib/l10n/app_en.arb": [
    [
      "\"legacyAppDetectedTitle\": \"Old Zangetsu app detected\",",
      "\"legacyAppDetectedBody\": \"Hutatsu replaces the old Zangetsu app. You can remove the old app — nothing in Hutatsu is affected.\",",
      "\"legacyAppRemoveButton\": \"Remove Old Zangetsu\",",
      "\"downloadsZangetsu\": \"Downloads › Hutatsu\",",
      "\"openZangetsuOnYourNphoneAndScan\": \"Open Hutatsu on your\\\\nphone and scan\",",
      "\"onTheZangetsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR\": \"On the Hutatsu app on your phone, open\\\\n\\\"Pair a TV\\\" and enter this code — or scan the QR.\",",
      "\"openZangetsuOnYourTVAndSignInWithYourPhoneToSeeIt\": \"Open Hutatsu on your TV and sign in with your phone to see it.\",",
      "\"reopenZangetsuToSeeRestoredLibrarySources\": \"Reopen Hutatsu to see restored library & sources.\",",
      "\"zangetsuProviders\": \"Hutatsu providers\",",
      "\"addZangetsuRepo\": \"Add Hutatsu repo\",",
      "\"savedToDownloadsZangetsu\": \"Saved to Downloads › Hutatsu\",",
      "\"zangetsu\": \"Hutatsu\",",
    ],
    [],
  ],
  "lib/l10n/app_es.arb": [
    [
      "\"downloadsZangetsu\": \"Descargas › Hutatsu\",",
      "\"openZangetsuOnYourNphoneAndScan\": \"Abre Hutatsu en tu\\\\nteléfono y escanea\",",
      "\"onTheZangetsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR\": \"En la app Hutatsu del teléfono, abre\\\\n«Emparejar una TV» e introduce este código — o escanea el QR.\",",
      "\"openZangetsuOnYourTVAndSignInWithYourPhoneToSeeIt\": \"Abre Hutatsu en tu TV e inicia sesión con el teléfono para verlo.\",",
      "\"reopenZangetsuToSeeRestoredLibrarySources\": \"Vuelve a abrir Hutatsu para ver la biblioteca y fuentes restauradas.\",",
      "\"zangetsuProviders\": \"Proveedores Hutatsu\",",
      "\"addZangetsuRepo\": \"Añadir repo Hutatsu\",",
      "\"savedToDownloadsZangetsu\": \"Guardado en Descargas › Hutatsu\",",
      "\"zangetsu\": \"Hutatsu\",",
    ],
    [],
  ],
  "lib/l10n/app_fr.arb": [
    [
      "\"downloadsZangetsu\": \"Téléchargements › Hutatsu\",",
      "\"openZangetsuOnYourNphoneAndScan\": \"Ouvre Hutatsu sur ton\\\\ntéléphone et scanne\",",
      "\"onTheZangetsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR\": \"Dans l’app Hutatsu sur ton téléphone, ouvre\\\\n« Associer une TV » et entre ce code — ou scanne le QR.\",",
      "\"openZangetsuOnYourTVAndSignInWithYourPhoneToSeeIt\": \"Ouvre Hutatsu sur ta TV et connecte-toi avec ton téléphone pour le voir.\",",
      "\"reopenZangetsuToSeeRestoredLibrarySources\": \"Rouvre Hutatsu pour voir la bibliothèque et les sources restaurées.\",",
      "\"zangetsuProviders\": \"Fournisseurs Hutatsu\",",
      "\"addZangetsuRepo\": \"Ajouter un dépôt Hutatsu\",",
      "\"savedToDownloadsZangetsu\": \"Enregistré dans Téléchargements › Hutatsu\",",
      "\"zangetsu\": \"Hutatsu\",",
    ],
    [],
  ],
  "lib/l10n/app_id.arb": [
    [
      "\"legacyAppDetectedTitle\": \"Aplikasi Zangetsu lama terdeteksi\",",
      "\"legacyAppDetectedBody\": \"Hutatsu menggantikan aplikasi Zangetsu lama. Kamu bisa menghapus aplikasi lama — tidak ada yang berubah di Hutatsu.\",",
      "\"legacyAppRemoveButton\": \"Hapus Zangetsu Lama\",",
      "\"downloadsZangetsu\": \"Unduhan › Hutatsu\",",
      "\"openZangetsuOnYourNphoneAndScan\": \"Buka Hutatsu di\\\\nponselmu dan pindai\",",
      "\"onTheZangetsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR\": \"Di aplikasi Hutatsu di ponselmu, buka\\\\n\\\"Pasangkan TV\\\" lalu masukkan kode ini — atau pindai QR-nya.\",",
      "\"openZangetsuOnYourTVAndSignInWithYourPhoneToSeeIt\": \"Buka Hutatsu di TV-mu dan masuk dengan ponselmu untuk melihatnya.\",",
      "\"reopenZangetsuToSeeRestoredLibrarySources\": \"Buka lagi Hutatsu untuk melihat pustaka & sumber yang dipulihkan.\",",
      "\"zangetsuProviders\": \"Penyedia Hutatsu\",",
      "\"addZangetsuRepo\": \"Tambah repo Hutatsu\",",
      "\"savedToDownloadsZangetsu\": \"Disimpan ke Unduhan › Hutatsu\",",
      "\"zangetsu\": \"Hutatsu\",",
    ],
    [],
  ],
  "lib/l10n/app_it.arb": [
    [
      "\"downloadsZangetsu\": \"Download › Hutatsu\",",
      "\"openZangetsuOnYourNphoneAndScan\": \"Apri Hutatsu sul tuo\\\\ntelefono e scansiona\",",
      "\"onTheZangetsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR\": \"Nell’app Hutatsu sul telefono, apri\\\\n«Associa una TV» e inserisci questo codice — oppure scansiona il QR.\",",
      "\"openZangetsuOnYourTVAndSignInWithYourPhoneToSeeIt\": \"Apri Hutatsu sulla TV e accedi con il telefono per vederlo.\",",
      "\"reopenZangetsuToSeeRestoredLibrarySources\": \"Riapri Hutatsu per vedere libreria e sorgenti ripristinate.\",",
      "\"zangetsuProviders\": \"Provider Hutatsu\",",
      "\"addZangetsuRepo\": \"Aggiungi repo Hutatsu\",",
      "\"savedToDownloadsZangetsu\": \"Salvato in Download › Hutatsu\",",
      "\"zangetsu\": \"Hutatsu\",",
    ],
    [],
  ],
  "lib/l10n/app_ja.arb": [
    [
      "\"downloadsZangetsu\": \"ダウンロード › Hutatsu\",",
      "\"openZangetsuOnYourNphoneAndScan\": \"スマホで Hutatsu を開き、\\\\nスキャンしてください\",",
      "\"onTheZangetsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR\": \"スマホの Hutatsu で「テレビをペアリング」を開き、\\\\nこのコードを入力するか、QR をスキャンしてください。\",",
      "\"openZangetsuOnYourTVAndSignInWithYourPhoneToSeeIt\": \"テレビで Hutatsu を開き、スマホでサインインすると表示されます。\",",
      "\"reopenZangetsuToSeeRestoredLibrarySources\": \"Hutatsu を開き直すと、復元したライブラリとソースが表示されます。\",",
      "\"zangetsuProviders\": \"Hutatsu プロバイダー\",",
      "\"addZangetsuRepo\": \"Hutatsu リポジトリを追加\",",
      "\"savedToDownloadsZangetsu\": \"ダウンロードに保存済み › Hutatsu\",",
      "\"zangetsu\": \"Hutatsu\",",
    ],
    [],
  ],
  "lib/l10n/app_localizations.dart": [
    [
      "String get downloadsZangetsu;",
      "String get openZangetsuOnYourNphoneAndScan;",
      "String get onTheZangetsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR;",
      "String get openZangetsuOnYourTVAndSignInWithYourPhoneToSeeIt;",
      "String get reopenZangetsuToSeeRestoredLibrarySources;",
      "String get zangetsuProviders;",
      "String get addZangetsuRepo;",
      "String get savedToDownloadsZangetsu;",
      "String get zangetsu;",
    ],
    [
      "/// **'Old Zangetsu app detected'**",
      "/// **'Hutatsu replaces the old Zangetsu app. You can remove the old app — nothing in Hutatsu is affected.'**",
      "/// **'Remove Old Zangetsu'**",
      "/// No description provided for @downloadsZangetsu.",
      "/// No description provided for @openZangetsuOnYourNphoneAndScan.",
      "/// No description provided for @onTheZangetsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR.",
      "/// No description provided for @openZangetsuOnYourTVAndSignInWithYourPhoneToSeeIt.",
      "/// No description provided for @reopenZangetsuToSeeRestoredLibrarySources.",
      "/// No description provided for @zangetsuProviders.",
      "/// No description provided for @addZangetsuRepo.",
      "/// No description provided for @savedToDownloadsZangetsu.",
      "/// No description provided for @zangetsu.",
    ],
  ],
  "lib/l10n/app_localizations_ar.dart": [
    [
      "String get legacyAppDetectedTitle => 'Old Zangetsu app detected';",
      "'Hutatsu replaces the old Zangetsu app. You can remove the old app — nothing in Hutatsu is affected.';",
      "String get legacyAppRemoveButton => 'Remove Old Zangetsu';",
      "String get downloadsZangetsu => 'التنزيلات › Hutatsu';",
      "String get openZangetsuOnYourNphoneAndScan =>",
      "get onTheZangetsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR =>",
      "String get openZangetsuOnYourTVAndSignInWithYourPhoneToSeeIt =>",
      "String get reopenZangetsuToSeeRestoredLibrarySources =>",
      "String get zangetsuProviders => 'مزوّدات Hutatsu';",
      "String get addZangetsuRepo => 'إضافة مستودع Hutatsu';",
      "String get savedToDownloadsZangetsu => 'حُفظ في التنزيلات › Hutatsu';",
      "String get zangetsu => 'Hutatsu';",
    ],
    [],
  ],
  "lib/l10n/app_localizations_de.dart": [
    [
      "String get legacyAppDetectedTitle => 'Old Zangetsu app detected';",
      "'Hutatsu replaces the old Zangetsu app. You can remove the old app — nothing in Hutatsu is affected.';",
      "String get legacyAppRemoveButton => 'Remove Old Zangetsu';",
      "String get downloadsZangetsu => 'Downloads › Hutatsu';",
      "String get openZangetsuOnYourNphoneAndScan =>",
      "get onTheZangetsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR =>",
      "String get openZangetsuOnYourTVAndSignInWithYourPhoneToSeeIt =>",
      "String get reopenZangetsuToSeeRestoredLibrarySources =>",
      "String get zangetsuProviders => 'Hutatsu-Anbieter';",
      "String get addZangetsuRepo => 'Hutatsu-Repo hinzufügen';",
      "String get savedToDownloadsZangetsu =>",
      "String get zangetsu => 'Hutatsu';",
    ],
    [],
  ],
  "lib/l10n/app_localizations_en.dart": [
    [
      "String get legacyAppDetectedTitle => 'Old Zangetsu app detected';",
      "'Hutatsu replaces the old Zangetsu app. You can remove the old app — nothing in Hutatsu is affected.';",
      "String get legacyAppRemoveButton => 'Remove Old Zangetsu';",
      "String get downloadsZangetsu => 'Downloads › Hutatsu';",
      "String get openZangetsuOnYourNphoneAndScan =>",
      "get onTheZangetsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR =>",
      "String get openZangetsuOnYourTVAndSignInWithYourPhoneToSeeIt =>",
      "String get reopenZangetsuToSeeRestoredLibrarySources =>",
      "String get zangetsuProviders => 'Hutatsu providers';",
      "String get addZangetsuRepo => 'Add Hutatsu repo';",
      "String get savedToDownloadsZangetsu => 'Saved to Downloads › Hutatsu';",
      "String get zangetsu => 'Hutatsu';",
    ],
    [],
  ],
  "lib/l10n/app_localizations_es.dart": [
    [
      "String get legacyAppDetectedTitle => 'Old Zangetsu app detected';",
      "'Hutatsu replaces the old Zangetsu app. You can remove the old app — nothing in Hutatsu is affected.';",
      "String get legacyAppRemoveButton => 'Remove Old Zangetsu';",
      "String get downloadsZangetsu => 'Descargas › Hutatsu';",
      "String get openZangetsuOnYourNphoneAndScan =>",
      "get onTheZangetsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR =>",
      "String get openZangetsuOnYourTVAndSignInWithYourPhoneToSeeIt =>",
      "String get reopenZangetsuToSeeRestoredLibrarySources =>",
      "String get zangetsuProviders => 'Proveedores Hutatsu';",
      "String get addZangetsuRepo => 'Añadir repo Hutatsu';",
      "String get savedToDownloadsZangetsu => 'Guardado en Descargas › Hutatsu';",
      "String get zangetsu => 'Hutatsu';",
    ],
    [],
  ],
  "lib/l10n/app_localizations_fr.dart": [
    [
      "String get legacyAppDetectedTitle => 'Old Zangetsu app detected';",
      "'Hutatsu replaces the old Zangetsu app. You can remove the old app — nothing in Hutatsu is affected.';",
      "String get legacyAppRemoveButton => 'Remove Old Zangetsu';",
      "String get downloadsZangetsu => 'Téléchargements › Hutatsu';",
      "String get openZangetsuOnYourNphoneAndScan =>",
      "get onTheZangetsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR =>",
      "String get openZangetsuOnYourTVAndSignInWithYourPhoneToSeeIt =>",
      "String get reopenZangetsuToSeeRestoredLibrarySources =>",
      "String get zangetsuProviders => 'Fournisseurs Hutatsu';",
      "String get addZangetsuRepo => 'Ajouter un dépôt Hutatsu';",
      "String get savedToDownloadsZangetsu =>",
      "String get zangetsu => 'Hutatsu';",
    ],
    [],
  ],
  "lib/l10n/app_localizations_id.dart": [
    [
      "String get legacyAppDetectedTitle => 'Aplikasi Zangetsu lama terdeteksi';",
      "'Hutatsu menggantikan aplikasi Zangetsu lama. Kamu bisa menghapus aplikasi lama — tidak ada yang berubah di Hutatsu.';",
      "String get legacyAppRemoveButton => 'Hapus Zangetsu Lama';",
      "String get downloadsZangetsu => 'Unduhan › Hutatsu';",
      "String get openZangetsuOnYourNphoneAndScan =>",
      "get onTheZangetsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR =>",
      "String get openZangetsuOnYourTVAndSignInWithYourPhoneToSeeIt =>",
      "String get reopenZangetsuToSeeRestoredLibrarySources =>",
      "String get zangetsuProviders => 'Penyedia Hutatsu';",
      "String get addZangetsuRepo => 'Tambah repo Hutatsu';",
      "String get savedToDownloadsZangetsu => 'Disimpan ke Unduhan › Hutatsu';",
      "String get zangetsu => 'Hutatsu';",
    ],
    [],
  ],
  "lib/l10n/app_localizations_it.dart": [
    [
      "String get legacyAppDetectedTitle => 'Old Zangetsu app detected';",
      "'Hutatsu replaces the old Zangetsu app. You can remove the old app — nothing in Hutatsu is affected.';",
      "String get legacyAppRemoveButton => 'Remove Old Zangetsu';",
      "String get downloadsZangetsu => 'Download › Hutatsu';",
      "String get openZangetsuOnYourNphoneAndScan =>",
      "get onTheZangetsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR =>",
      "String get openZangetsuOnYourTVAndSignInWithYourPhoneToSeeIt =>",
      "String get reopenZangetsuToSeeRestoredLibrarySources =>",
      "String get zangetsuProviders => 'Provider Hutatsu';",
      "String get addZangetsuRepo => 'Aggiungi repo Hutatsu';",
      "String get savedToDownloadsZangetsu => 'Salvato in Download › Hutatsu';",
      "String get zangetsu => 'Hutatsu';",
    ],
    [],
  ],
  "lib/l10n/app_localizations_ja.dart": [
    [
      "String get legacyAppDetectedTitle => 'Old Zangetsu app detected';",
      "'Hutatsu replaces the old Zangetsu app. You can remove the old app — nothing in Hutatsu is affected.';",
      "String get legacyAppRemoveButton => 'Remove Old Zangetsu';",
      "String get downloadsZangetsu => 'ダウンロード › Hutatsu';",
      "String get openZangetsuOnYourNphoneAndScan =>",
      "get onTheZangetsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR =>",
      "String get openZangetsuOnYourTVAndSignInWithYourPhoneToSeeIt =>",
      "String get reopenZangetsuToSeeRestoredLibrarySources =>",
      "String get zangetsuProviders => 'Hutatsu プロバイダー';",
      "String get addZangetsuRepo => 'Hutatsu リポジトリを追加';",
      "String get savedToDownloadsZangetsu => 'ダウンロードに保存済み › Hutatsu';",
      "String get zangetsu => 'Hutatsu';",
    ],
    [],
  ],
  "lib/l10n/app_localizations_pt.dart": [
    [
      "String get legacyAppDetectedTitle => 'Old Zangetsu app detected';",
      "'Hutatsu replaces the old Zangetsu app. You can remove the old app — nothing in Hutatsu is affected.';",
      "String get legacyAppRemoveButton => 'Remove Old Zangetsu';",
      "String get downloadsZangetsu => 'Downloads › Hutatsu';",
      "String get openZangetsuOnYourNphoneAndScan =>",
      "get onTheZangetsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR =>",
      "String get openZangetsuOnYourTVAndSignInWithYourPhoneToSeeIt =>",
      "String get reopenZangetsuToSeeRestoredLibrarySources =>",
      "String get zangetsuProviders => 'Provedores do Hutatsu';",
      "String get addZangetsuRepo => 'Adicionar repo do Hutatsu';",
      "String get savedToDownloadsZangetsu => 'Salvo em Downloads › Hutatsu';",
      "String get zangetsu => 'Hutatsu';",
    ],
    [],
  ],
  "lib/l10n/app_localizations_tr.dart": [
    [
      "String get legacyAppDetectedTitle => 'Old Zangetsu app detected';",
      "'Hutatsu replaces the old Zangetsu app. You can remove the old app — nothing in Hutatsu is affected.';",
      "String get legacyAppRemoveButton => 'Remove Old Zangetsu';",
      "String get downloadsZangetsu => 'İndirilenler › Hutatsu';",
      "String get openZangetsuOnYourNphoneAndScan =>",
      "get onTheZangetsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR =>",
      "String get openZangetsuOnYourTVAndSignInWithYourPhoneToSeeIt =>",
      "String get reopenZangetsuToSeeRestoredLibrarySources =>",
      "String get zangetsuProviders => 'Hutatsu sağlayıcıları';",
      "String get addZangetsuRepo => 'Hutatsu deposu ekle';",
      "String get savedToDownloadsZangetsu =>",
      "String get zangetsu => 'Hutatsu';",
    ],
    [],
  ],
  "lib/l10n/app_localizations_zh.dart": [
    [
      "String get legacyAppDetectedTitle => 'Old Zangetsu app detected';",
      "'Hutatsu replaces the old Zangetsu app. You can remove the old app — nothing in Hutatsu is affected.';",
      "String get legacyAppRemoveButton => 'Remove Old Zangetsu';",
      "String get downloadsZangetsu => '下载 › Hutatsu';",
      "String get openZangetsuOnYourNphoneAndScan => '在手机上打开 Hutatsu\\\\n并扫描';",
      "get onTheZangetsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR =>",
      "String get openZangetsuOnYourTVAndSignInWithYourPhoneToSeeIt =>",
      "String get reopenZangetsuToSeeRestoredLibrarySources =>",
      "String get zangetsuProviders => 'Hutatsu 扩展';",
      "String get addZangetsuRepo => '添加 Hutatsu 仓库';",
      "String get savedToDownloadsZangetsu => '已保存至下载 › Hutatsu';",
      "String get zangetsu => 'Hutatsu';",
      "String get downloadsZangetsu => '下載 › Hutatsu';",
      "String get openZangetsuOnYourNphoneAndScan => '在手機開啟 Hutatsu\\\\n並掃描';",
      "get onTheZangetsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR =>",
      "String get openZangetsuOnYourTVAndSignInWithYourPhoneToSeeIt =>",
      "String get reopenZangetsuToSeeRestoredLibrarySources =>",
      "String get zangetsuProviders => 'Hutatsu 擴充套件';",
      "String get addZangetsuRepo => '新增 Hutatsu 儲庫';",
      "String get savedToDownloadsZangetsu => '已儲存至下載 › Hutatsu';",
      "String get zangetsu => 'Hutatsu';",
    ],
    [],
  ],
  "lib/l10n/app_pt.arb": [
    [
      "\"downloadsZangetsu\": \"Downloads › Hutatsu\",",
      "\"openZangetsuOnYourNphoneAndScan\": \"Abra o Hutatsu no seu\\\\ncelular e escaneie\",",
      "\"onTheZangetsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR\": \"No app Hutatsu no seu celular, abra\\\\n\\\"Parear uma TV\\\" e digite este código — ou escaneie o QR.\",",
      "\"openZangetsuOnYourTVAndSignInWithYourPhoneToSeeIt\": \"Abra o Hutatsu na sua TV e entre com o celular para vê-lo.\",",
      "\"reopenZangetsuToSeeRestoredLibrarySources\": \"Abra o Hutatsu de novo para ver a biblioteca e as fontes restauradas.\",",
      "\"zangetsuProviders\": \"Provedores do Hutatsu\",",
      "\"addZangetsuRepo\": \"Adicionar repo do Hutatsu\",",
      "\"savedToDownloadsZangetsu\": \"Salvo em Downloads › Hutatsu\",",
      "\"zangetsu\": \"Hutatsu\",",
    ],
    [],
  ],
  "lib/l10n/app_tr.arb": [
    [
      "\"downloadsZangetsu\": \"İndirilenler › Hutatsu\",",
      "\"openZangetsuOnYourNphoneAndScan\": \"Telefonunda Hutatsu'yu aç ve tara\",",
      "\"onTheZangetsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR\": \"Telefonundaki Hutatsu uygulamasında \\\"TV'yi eşle\\\" ekranını aç ve bu kodu gir — ya da QR kodunu tara.\",",
      "\"openZangetsuOnYourTVAndSignInWithYourPhoneToSeeIt\": \"TV'nde Hutatsu'yu aç ve görünmesi için telefonunla oturum aç.\",",
      "\"reopenZangetsuToSeeRestoredLibrarySources\": \"Geri yüklenen kitaplığı ve kaynakları görmek için Hutatsu'yu yeniden aç.\",",
      "\"zangetsuProviders\": \"Hutatsu sağlayıcıları\",",
      "\"addZangetsuRepo\": \"Hutatsu deposu ekle\",",
      "\"savedToDownloadsZangetsu\": \"İndirilenler › Hutatsu'ya kaydedildi\",",
      "\"zangetsu\": \"Hutatsu\",",
    ],
    [],
  ],
  "lib/l10n/app_zh.arb": [
    [
      "\"downloadsZangetsu\": \"下载 › Hutatsu\",",
      "\"openZangetsuOnYourNphoneAndScan\": \"在手机上打开 Hutatsu\\\\n并扫描\",",
      "\"onTheZangetsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR\": \"在手机上的 Hutatsu 中打开「配对电视」，\\\\n输入此代码或扫描二维码。\",",
      "\"openZangetsuOnYourTVAndSignInWithYourPhoneToSeeIt\": \"在电视上打开 Hutatsu，并用手机登录即可看到。\",",
      "\"reopenZangetsuToSeeRestoredLibrarySources\": \"重新打开 Hutatsu 即可看到还原的资料库和来源。\",",
      "\"zangetsuProviders\": \"Hutatsu 扩展\",",
      "\"addZangetsuRepo\": \"添加 Hutatsu 仓库\",",
      "\"savedToDownloadsZangetsu\": \"已保存至下载 › Hutatsu\",",
      "\"zangetsu\": \"Hutatsu\",",
    ],
    [],
  ],
  "lib/l10n/app_zh_TW.arb": [
    [
      "\"downloadsZangetsu\": \"下載 › Hutatsu\",",
      "\"openZangetsuOnYourNphoneAndScan\": \"在手機開啟 Hutatsu\\\\n並掃描\",",
      "\"onTheZangetsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR\": \"在手機上的 Hutatsu 開啟「配對電視」，\\\\n輸入此代碼或掃描 QR。\",",
      "\"openZangetsuOnYourTVAndSignInWithYourPhoneToSeeIt\": \"在電視開啟 Hutatsu，並用手機登入即可看到。\",",
      "\"reopenZangetsuToSeeRestoredLibrarySources\": \"重新開啟 Hutatsu 即可看到還原的收藏庫與來源。\",",
      "\"zangetsuProviders\": \"Hutatsu 擴充套件\",",
      "\"addZangetsuRepo\": \"新增 Hutatsu 儲庫\",",
      "\"savedToDownloadsZangetsu\": \"已儲存至下載 › Hutatsu\",",
      "\"zangetsu\": \"Hutatsu\",",
    ],
    [],
  ],
};

/// Community-host hit lines allowed anywhere in the checkout: exact
/// path + exact line content. The keiyoushi fixture is a verbatim
/// third-party extension index (its own Discord), not a Hutatsu
/// community link; substituting a different invite at the same
/// count, a second hit line, or a hit anywhere else fails.
const _communityAllowlist = <String, List<String>>{
  'test/fixtures/keiyoushi_index.json': [
    "\"discord\": \"https://discord.gg/3FbCpdKbdY\"",
  ],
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

    Map<String, List<String>> nameLines(Map<String, String> files) => {
          for (final e in files.entries)
            if (_hits(e.value) > 0) e.key: _hitLines(e.value, _pattern),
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

    test('lib/** name hits match exact per-file code/comment lines', () {
      final actual = <String, List<List<String>>>{};
      scanDir('lib').forEach((p, content) {
        final hits = _nameLinesSplit(content);
        if (hits[0].isNotEmpty || hits[1].isNotEmpty) actual[p] = hits;
      });
      final problems = _libLineProblems(actual, _libBaseline);
      expect(problems, isEmpty, reason: problems.join('\n'));
    });

    test('root + .github + extra name hits match exact B/C allowlist', () {
      final problems = <String>[
        ..._lineProblems(nameLines(scanRoot()), _rootAllowlist),
        // .github has no B/C allowance: every file must be zero.
        ..._lineProblems(nameLines(scanDir('.github')), const {}),
        ..._lineProblems(
            nameLines({for (final p in _extraSurface.keys) p: _read(p)}),
            _extraSurface),
      ];
      expect(problems, isEmpty, reason: problems.join('\n'));
    });

    test('old community/donate hosts match exact allowlist on every root',
        () {
      final actual = <String, List<String>>{};
      _scanAll().forEach((p, content) {
        final lines = _hitLines(content, _communityPattern);
        if (lines.isNotEmpty) actual[p] = lines;
      });
      final problems = _lineProblems(actual, _communityAllowlist);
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
      expect(
          _communityHits('https://canary.discord.com/invite/abc123'), 1);
      expect(_communityHits('https://ptb.discord.com/invite/abc123'), 1);
      expect(
          _communityHits('https://canary.discordapp.com/invite/abc'), 1);
      expect(_communityHits('https://telegram.dog/SomeChannel'), 1);
      expect(_communityHits('https://www.telegram.dog/SomeChannel'), 1);
      expect(_communityHits('https://bmc.link/someone'), 1);
      expect(_communityHits('https://www.bmc.link/someone'), 1);
      expect(_communityHits('donate: bmc.link/someone'), 1);
      expect(_communityHits('https://canary.discord.com/api/v10'), 0);
      expect(_communityHits('https://bmc.linker.example/x'), 0);
      expect(_communityHits('wss://gateway.discord.gg/?v=10'), 0);
      expect(_communityHits('https://gateway.discord.gg/?v=10'), 0);
      expect(
          _communityHits('https://cdn.discordapp.com/avatars/1/a.png'), 0);
      expect(_communityHits('"buyMeACoffee": "Buy me a coffee"'), 0);
      expect(_hits('clean Hutatsu text'), 0);
      expect(_hits('${_read('NOTICE.md')}\nZangetsu'),
          _rootAllowlist['NOTICE.md']!.length + 1);
    });

    test('swap cannot pass: visible hit traded for a comment still fails',
        () {
      // Same aggregate total (1) on both sides, different file and kind:
      // per-file exact code/comment lines flag both sides of the swap.
      final swapped = _libLineProblems(
        {
          'lib/visible.dart': [
            ['const x = \'Zangetsu\';'],
            <String>[],
          ],
        },
        {
          'lib/internal.dart': [
            <String>[],
            ['// Zangetsu internal note'],
          ],
        },
      );
      expect(swapped.length, 2, reason: swapped.join('\n'));
      // Same file, internal comment traded for a visible code hit.
      expect(
          _libLineProblems({
            'lib/a.dart': [
              ['const x = \'Zangetsu\';'],
              <String>[],
            ]
          }, {
            'lib/a.dart': [
              <String>[],
              ['// Zangetsu internal note'],
            ]
          }).length,
          1);
      // Same file, same count, different hit-line content: the
      // allowlist binds content, so substitution still fails.
      expect(
          _lineProblems({
            'NOTICE.md': ['Join the Zangetsu community']
          }, {
            'NOTICE.md': ['based on Zangetsu']
          }).length,
          1);
      expect(
          _libLineProblems({
            'lib/a.dart': [
              ['const x = \'Zangetsu community\';'],
              <String>[],
            ]
          }, {
            'lib/a.dart': [
              ['const x = \'zangetsu/mihon\';'],
              <String>[],
            ]
          }).length,
          1);
      // Identical content passes; a brand-new public file has no
      // allowance.
      expect(
          _lineProblems({
            'NOTICE.md': ['based on Zangetsu']
          }, {
            'NOTICE.md': ['based on Zangetsu']
          }),
          isEmpty);
      expect(_lineProblems({'README.md': ['Zangetsu']}, const {}),
          hasLength(1));
      expect(
          _libLineProblems({
            'lib/new_file.dart': [
              ['const x = \'Zangetsu\';'],
              <String>[],
            ]
          }, const {}),
          hasLength(1));
    });

    test('generated exclusion only at known generated roots', () {
      expect(_isGenerated('build/app/outputs/x.apk'), isTrue);
      expect(_isGenerated('.dart_tool/package_config.json'), isTrue);
      expect(_isGenerated('android/.gradle/x'), isTrue);
      expect(_isGenerated('android/app/build/x'), isTrue);
      expect(_isGenerated('ios/Pods/x'), isTrue);
      expect(_isGenerated('ios/Flutter/ephemeral/x'), isTrue);
      expect(_isGenerated('./build/x'), isTrue);
      // Same segment names anywhere else are scanned source.
      expect(_isGenerated('lib/build/probe.dart'), isFalse);
      expect(_isGenerated('lib/Pods/probe.dart'), isFalse);
      expect(_isGenerated('server/node_modules/probe.js'), isFalse);
      expect(_isGenerated('lib/features/build/x.dart'), isFalse);
      expect(_isGenerated('test/ephemeral/x.dart'), isFalse);
      expect(_isGenerated('lib/.gradle/x'), isFalse);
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
      // Numeric ID gate: 17-20 digits only; unset/non-numeric stays off.
      expect(DiscordConfig.configuredFor(const AppId('0')), isFalse);
      expect(
          DiscordConfig.configuredFor(const AppId('12345678901234567')),
          isTrue);
      expect(
          DiscordConfig.configuredFor(
              const AppId('12345678901234567890')),
          isTrue);
      expect(
          DiscordConfig.configuredFor(const AppId('1234567890123456')),
          isFalse);
      expect(
          DiscordConfig.configuredFor(
              const AppId('123456789012345678901')),
          isFalse);
      expect(
          DiscordConfig.configuredFor(const AppId('abcdefghijklmnopq')),
          isFalse);
      expect(
          DiscordConfig.configuredFor(const AppId('1234567890123456a')),
          isFalse);
    });

    test('discord callback scheme is parameterized, old ID nowhere', () {
      final manifest = _read('android/app/src/main/AndroidManifest.xml');
      expect(manifest, contains('discord-\${discordApplicationId}'));
      final plist = _read('ios/Runner/Info.plist');
      expect(plist, contains('discord-\$(DISCORD_APPLICATION_ID)'));
      final gradle = _read('android/app/build.gradle.kts');
      expect(gradle, contains('manifestPlaceholders["discordApplicationId"]'));
      expect(gradle, contains('DISCORD_APPLICATION_ID'));
      for (final xc in [
        'ios/Flutter/Debug.xcconfig',
        'ios/Flutter/Release.xcconfig',
      ]) {
        expect(
            RegExp(r'^DISCORD_APPLICATION_ID = (0|[0-9]{17,20})$',
                    multiLine: true)
                .hasMatch(_read(xc)),
            isTrue,
            reason: xc);
      }
      // No hardcoded numeric discord-<ID> scheme on any build surface,
      // and the previous application's ID appears nowhere in the tree.
      final hardcoded = RegExp(r'discord-[0-9]{17,20}');
      for (final p in [
        'android/app/src/main/AndroidManifest.xml',
        'ios/Runner/Info.plist',
        'android/app/build.gradle.kts',
        'ios/Flutter/Debug.xcconfig',
        'ios/Flutter/Release.xcconfig',
        'lib/core/discord/discord_config.dart',
      ]) {
        expect(hardcoded.hasMatch(_read(p)), isFalse, reason: p);
      }
      final oldId = ['1518610045', '422665748'].join();
      _scanAll().forEach((p, content) {
        expect(content.contains(oldId), isFalse, reason: p);
      });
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
    // lower its number in the same change. Known generated roots are
    // skipped (see _generatedRoots); this gate file is excluded.
    test('legacy pattern lines per root do not move (ratchet 1035)', () {
      const expected = <String, int>{
        '(root)': 23,
        'lib': 483,
        'test': 267,
        'android/app/src/main': 96,
        'android (outside main)': 3,
        'apple': 7,
        'server': 114,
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
