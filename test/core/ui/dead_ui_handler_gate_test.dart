// F2 gate: no dead UI handlers.
//
// An empty `onX: () {}` on a tappable/focusable control reads to the user
// as a broken button. Every empty UI handler in lib/ must either be wired
// to real behaviour, made honestly non-interactive (disabled row,
// IgnorePointer preview, focus-only target with no handler), or listed in
// [_allowlist] with the territory/reason it stays. Counts are exact: fixing
// an allowlisted handler must shrink the list, and adding a new empty
// handler anywhere fails this test.
//
// Non-UI swallows (onError/onTimeout/onChannel) are F1 territory and are
// deliberately not scanned here.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Empty closure assigned to an `onX:` handler, single- or multi-line.
final _emptyHandler = RegExp(
  r'\b(on[A-Z]\w*)\s*:\s*(?:\([^)]*\)|_\w*)\s*(?:async\s*)?\{\s*\}',
);

/// Empty closure in the disabled branch of a ternary handler,
/// e.g. `onTap: enabled ? onTap : () {}`.
final _emptyTernaryHandler = RegExp(r'\?\s*[^:\n]+:\s*\(\)\s*\{\s*\}');

const _nonUiHandlers = {'onError', 'onTimeout', 'onChannel'};

/// path -> exact count of empty UI handlers allowed to remain, with reason.
const _allowlist = <String, int>{
  // Static miniature preview under IgnorePointer+ExcludeSemantics; the
  // glass widgets require handlers that must never act (F2).
  'lib/features/settings/nav_tabs_screen.dart': 2,
  // Audio territory (parallel round): sole Default track row, selected.
  'lib/features/player/player_sheets_audio.dart': 1,
  // Catalogue territory: TV focus stop for action-less rows, isButton false.
  'lib/features/sources/source_health_screen.dart': 1,
  // Source territory: disabled move pill at list ends (ternary branch).
  'lib/features/settings/source_priority_screen.dart': 1,
  // Auth territory: Enter in PIN-recovery fields before the confirm field.
  'lib/features/profiles/profile_lock_gate.dart': 3,
  // Intentional: PopScope blocks Back; leaving is via the party bar.
  'lib/features/watch_together/ui/party_player_route.dart': 1,
  // Catalogue territory: pull-to-refresh no-op + debug test seam onRemove.
  'lib/features/sources/aniyomi_repo_tab.dart': 2,
  'lib/features/sources/ireader_repo_tab.dart': 2,
  'lib/features/sources/mihon_repo_tab.dart': 2,
  'lib/features/sources/tsundoku_repo_tab.dart': 2,
  // TV territory: Close row dismisses the context menu itself.
  'lib/core/tv/tv_focus_preview.dart': 1,
  // Player territory: disabled danmaku TV bar keeps its focus stop.
  'lib/features/player/danmaku_quick_button.dart': 1,
  // Catalogue territory: refresh focus stop while retry is blocked.
  'lib/features/sources/hutatsu_plugin_index_hub_screen.dart': 1,
};

Map<String, List<String>> _scan() {
  final found = <String, List<String>>{};
  for (final entity in Directory('lib').listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    final text = entity.readAsStringSync();
    final hits = <String>[];
    // Dedupe by closure end offset: `onTap: enabled ? onTap : () {}` is
    // matched by both patterns but is one dead handler.
    final seenEnds = <int>{};
    for (final m in _emptyHandler.allMatches(text)) {
      if (_nonUiHandlers.contains(m.group(1))) continue;
      if (!seenEnds.add(m.end)) continue;
      final line = '\n'.allMatches(text.substring(0, m.start)).length + 1;
      hits.add('${entity.path}:$line ${m.group(1)}');
    }
    for (final m in _emptyTernaryHandler.allMatches(text)) {
      if (!seenEnds.add(m.end)) continue;
      final line = '\n'.allMatches(text.substring(0, m.start)).length + 1;
      hits.add('${entity.path}:$line (ternary disabled branch)');
    }
    if (hits.isNotEmpty) found[entity.path] = hits;
  }
  return found;
}

void main() {
  test('pattern catches empty UI handlers, ignores non-UI swallows', () {
    expect(_emptyHandler.hasMatch('onTap: () {},'), isTrue);
    expect(_emptyHandler.hasMatch('onRefresh: () async {},'), isTrue);
    expect(_emptyHandler.hasMatch('onChanged: (_) {\n},'), isTrue);
    expect(_emptyHandler.hasMatch('onTap: () => go(),'), isFalse);
    expect(_emptyTernaryHandler.hasMatch('onTap: ok ? go : () {},'), isTrue);
  });

  test('no empty UI handler outside the exact allowlist (F2)', () {
    final found = _scan();
    final problems = <String>[];
    for (final entry in found.entries) {
      final allowed = _allowlist[entry.key] ?? 0;
      if (entry.value.length != allowed) {
        problems.add(
          '${entry.key}: ${entry.value.length} empty UI handler(s), '
          'allowlist says $allowed\n  ${entry.value.join('\n  ')}',
        );
      }
    }
    for (final path in _allowlist.keys) {
      if (!found.containsKey(path)) {
        problems.add('$path: allowlisted but clean — shrink the allowlist');
      }
    }
    expect(
      problems,
      isEmpty,
      reason:
          'Wire the handler, make the control honestly non-interactive '
          '(disabled / IgnorePointer / no handler), or allowlist it with a '
          'territory reason:\n${problems.join('\n')}',
    );
  });
}
