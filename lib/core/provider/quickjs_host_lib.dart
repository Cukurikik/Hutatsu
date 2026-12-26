import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

/// Makes flutter_js's QuickJS native library loadable on a Linux host.
///
/// flutter_js opens `libquickjs_c_bridge_plugin.so` by bare soname. That
/// resolves inside a built Linux app (the plugin CMake bundles the .so next
/// to the executable), but NOT under `flutter test` on a Linux host: the
/// test runner builds no plugin native code, so every JS provider/LNReader
/// test died with "Failed to load dynamic library
/// 'libquickjs_c_bridge_plugin.so'" even though the identical prebuilt .so
/// sits in the pub cache at `flutter_js-<version>/linux/shared/`.
///
/// Fix: preload that exact .so by full path before flutter_js first touches
/// its lazy `_qjsLib`. The library's SONAME is
/// `libquickjs_c_bridge_plugin.so`, so glibc then satisfies flutter_js's
/// by-name dlopen from the already-loaded object (verified on host).
///
/// No-op everywhere else: non-Linux platforms never enter, a Linux app whose
/// bundled .so already resolves by name returns immediately, and an explicit
/// LIBQUICKJSC_TEST_PATH / LIBQUICKJSC_PATH (flutter_js's own overrides) is
/// left for flutter_js to honour. If no candidate loads (e.g. an arm64 host
/// with only the x86-64 prebuilt in cache), this stays silent and flutter_js
/// surfaces its original load error — nothing is masked or faked.
///
/// Ported from Hutatsu baru (27 Dec 2026) so JS provider/extractor
/// tests can run on a Linux host in the fleet.
bool _attempted = false;

void ensureQuickJsHostLibrary() {
  if (_attempted || !Platform.isLinux) return;
  _attempted = true;

  final env = Platform.environment;
  if ((env['LIBQUICKJSC_TEST_PATH'] ?? '').isNotEmpty ||
      (env['LIBQUICKJSC_PATH'] ?? '').isNotEmpty) {
    return;
  }

  try {
    DynamicLibrary.open('libquickjs_c_bridge_plugin.so');
    return; // Bundled/system copy already resolves by name.
  } catch (_) {
    // Fall through to the pub-cache copy below.
  }

  for (final candidate in _candidates()) {
    try {
      DynamicLibrary.open(candidate);
      return;
    } catch (_) {
      // Wrong arch or unreadable — try the next candidate.
    }
  }
}

/// Candidate paths for the prebuilt .so, best first: the exact flutter_js
/// version this package resolved (from `.dart_tool/package_config.json`),
/// then any flutter_js in the pub cache.
Iterable<String> _candidates() sync* {
  const rel = 'linux/shared/libquickjs_c_bridge_plugin.so';

  var dir = Directory.current;
  for (var depth = 0; depth < 8; depth++) {
    final config = File('${dir.path}/.dart_tool/package_config.json');
    if (config.existsSync()) {
      try {
        final decoded = jsonDecode(config.readAsStringSync()) as Map;
        for (final pkg in decoded['packages'] as List) {
          final map = pkg as Map;
          if (map['name'] != 'flutter_js') continue;
          final root = config.uri.resolve(map['rootUri'] as String);
          yield '${root.toFilePath()}/$rel';
        }
      } catch (_) {
        // Unreadable config — the pub-cache scan below still applies.
      }
      break;
    }
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }

  final env = Platform.environment;
  final cacheRoots = <String>[
    if ((env['PUB_CACHE'] ?? '').isNotEmpty) env['PUB_CACHE']!,
    if ((env['HOME'] ?? '').isNotEmpty) '${env['HOME']}/.pub-cache',
  ];
  for (final cache in cacheRoots) {
    final hosted = Directory('$cache/hosted/pub.dev');
    if (!hosted.existsSync()) continue;
    final versions = hosted
        .listSync()
        .whereType<Directory>()
        .where((d) => d.path.split('/').last.startsWith('flutter_js-'))
        .map((d) => d.path)
        .toList()
      ..sort((a, b) => b.compareTo(a));
    for (final version in versions) {
      yield '$version/$rel';
    }
  }
}
