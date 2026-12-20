import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// R13 gate: no `.invalid` host in production code unless explicitly
// allowlisted here with a reason. A `.invalid` URL can never
// resolve, so in production it is either a dead UI choice, a doomed
// fetch, or a placeholder whose consumers must be proven
// fail-closed. New entries need that proof in the reason; entries
// whose host disappears must be removed (the stale check below
// fails until they are).
void main() {
  // path -> why this `.invalid` host is proven fail-closed / owned
  // by another round. Keep reasons factual and removable.
  const allowlist = <String, String>{
    // R1 (boot watchdog, hutatsu-box3) owns auth_route.dart. The vps
    // branch is unreachable today: AuthRoute.parse rejects any
    // authority other than 'cloud', AuthRouteResolver always
    // returns AuthRoute.cloud, and AuthRoute.active starts as
    // cloud. Only manual construction with authority 'vps' could
    // reach the dead host, and nothing in lib/ does that. Remove
    // the branch (and this entry) when R1 lands or in its follow-up.
    'lib/core/supabase/auth_route.dart':
        'unreachable vps branch, R1 owns the file',
    // R6 (font non-bundled, yuzu) owns subtitle_font_service.dart
    // and is replacing/removing the dead font download there.
    // Remove this entry when R6 lands.
    'lib/features/player/subtitle_font_service.dart':
        'dead font host, R6 owns the file',
    // Log-intake Worker vars: avatar upload/delete and the
    // profile-lock RPC base stay unconfigured until a Hutatsu
    // deployment exists; the app reports those unavailable instead
    // of posting to the previous backend (see kLogIntakeUrl).
    // Backend/Cloudflare round owns pointing these at real hosts.
    'cloudflare/log-intake/wrangler.toml':
        'unconfigured Worker vars, backend round owns',
  };

  // A host ending in `.invalid`, followed by a path, quote, or
  // whitespace/end. Deliberately does not match identifiers such as
  // `invalidInput` or `invalidate()`.
  final invalidHost = RegExp(r'://[^\s/]+?\.invalid(?=/|["\x27\s]|$)');

  Map<String, List<String>> scan() {
    final hits = <String, List<String>>{};
    for (final root in ['lib', 'cloudflare']) {
      final dir = Directory(root);
      if (!dir.existsSync()) continue;
      for (final entity in dir.listSync(recursive: true)) {
        if (entity is! File) continue;
        final path = entity.path.replaceAll('\\', '/');
        // Test fixtures may use `.invalid` freely; production may not.
        if (path.contains('.test.') ||
            path.contains('/test/') ||
            path.contains('node_modules/')) {
          continue;
        }
        if (!RegExp(r'\.(dart|js|mjs|toml|json|yaml|yml)$')
            .hasMatch(path)) {
          continue;
        }
        final lines = entity.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          if (invalidHost.hasMatch(lines[i])) {
            hits.putIfAbsent(path, () => []).add('${i + 1}: ${lines[i].trim()}');
          }
        }
      }
    }
    return hits;
  }

  test('no unregistered .invalid host in production code', () {
    final hits = scan();
    final offenders = <String>[
      for (final entry in hits.entries)
        if (!allowlist.containsKey(entry.key))
          for (final line in entry.value) '${entry.key}:$line',
    ];
    expect(
      offenders,
      isEmpty,
      reason:
          'Production code must not point at a host that can never '
          'resolve. Point it at a real deployment, remove the dead '
          'choice honestly, or prove fail-closed and allowlist it '
          'with a reason in this gate:\n${offenders.join('\n')}',
    );
  });

  test('allowlist has no stale entries', () {
    final hits = scan();
    final stale = allowlist.keys.where((path) => !hits.containsKey(path));
    expect(
      stale,
      isEmpty,
      reason:
          'These allowlisted files no longer contain a .invalid '
          'host; remove their entries so the gate stays honest: '
          '${stale.join(', ')}',
    );
  });
}
