// F2/R30 gate: no dead UI handlers — zero, no allowlist.
//
// An empty `onX: () {}` on a tappable/focusable control reads to the user
// as a broken button. Every UI handler in lib/ must either be wired to
// real behaviour or made honestly non-interactive (disabled row with a
// null handler, passive preview miniature, focus-only target with no
// handler). R30 drained the former exact-count allowlist to zero: do
// not re-add entries — fix the handler instead. Comment-only bodies and
// `=> null` arrows count as empty too.
//
// Non-UI swallows (onError/onTimeout/onChannel) are F1 territory and are
// deliberately not scanned here.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Empty closure assigned to an `onX:` handler, single- or multi-line,
/// including comment-only bodies.
final _emptyHandler = RegExp(
  r'\b(on[A-Z]\w*)\s*:\s*(?:\([^)]*\)|_\w*)\s*(?:async\s*)?\{\s*(?://[^\n]*\s*)*\}',
);

/// `onX: (...) => null` — an arrow that does nothing is just as dead.
final _nullArrowHandler = RegExp(
  r'\b(on[A-Z]\w*)\s*:\s*\([^)]*\)\s*=>\s*null\b',
);

/// Empty closure in the disabled branch of a ternary handler,
/// e.g. `onTap: enabled ? onTap : () {}`.
final _emptyTernaryHandler = RegExp(r'\?\s*[^:\n]+:\s*\(\)\s*\{\s*\}');

const _nonUiHandlers = {'onError', 'onTimeout', 'onChannel'};

/// Empty since R30 and it stays empty: every former entry was wired to
/// real behaviour or made honestly non-interactive. The scan below
/// still honours exact counts so re-adding an entry without a matching
/// handler (or vice versa) fails loudly instead of rotting.
const _allowlist = <String, int>{};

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
    for (final m in _nullArrowHandler.allMatches(text)) {
      if (_nonUiHandlers.contains(m.group(1))) continue;
      if (!seenEnds.add(m.end)) continue;
      final line = '\n'.allMatches(text.substring(0, m.start)).length + 1;
      hits.add('${entity.path}:$line ${m.group(1)} (null arrow)');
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
    expect(_emptyHandler.hasMatch('onTap: () { // later\n},'), isTrue);
    expect(_nullArrowHandler.hasMatch('onTap: () => null,'), isTrue);
    expect(_nullArrowHandler.hasMatch('onTap: () => go(),'), isFalse);
    expect(_emptyTernaryHandler.hasMatch('onTap: ok ? go : () {},'), isTrue);
  });

  test('no empty UI handler anywhere in lib (F2/R30, zero)', () {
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
          'Wire the handler to real behaviour or make the control '
          'honestly non-interactive (null handler / passive miniature / '
          'focus-only with no handler). The allowlist stays empty (R30):'
          '\n${problems.join('\n')}',
    );
  });
}
