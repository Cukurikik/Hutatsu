// Q3 gate: no empty catch without a stated reason in player/reader/detail.
// A swallowed error must either log (ErrorReporting, redacted in AppLogger)
// or carry a comment inside the catch body explaining why silence is safe.
// The scan is directory-driven so a new file is covered by default.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Returns 1-based line numbers of catch blocks whose body is empty
/// (comments aside) and carries no comment at all.
List<int> uncommentedEmptyCatches(String source) {
  final hits = <int>[];
  final catchRe = RegExp(r'\bcatch\s*\([^)]*\)\s*\{');
  for (final m in catchRe.allMatches(source)) {
    var depth = 1;
    var i = m.end;
    var inLineComment = false;
    var inBlockComment = false;
    String? quote;
    while (i < source.length && depth > 0) {
      final c = source[i];
      final next = i + 1 < source.length ? source[i + 1] : '';
      if (inLineComment) {
        if (c == '\n') inLineComment = false;
      } else if (inBlockComment) {
        if (c == '*' && next == '/') {
          inBlockComment = false;
          i++;
        }
      } else if (quote != null) {
        if (c == r'\') {
          i++;
        } else if (c == quote) {
          quote = null;
        }
      } else if (c == '/' && next == '/') {
        inLineComment = true;
        i++;
      } else if (c == '/' && next == '*') {
        inBlockComment = true;
        i++;
      } else if (c == "'" || c == '"') {
        quote = c;
      } else if (c == '{') {
        depth++;
      } else if (c == '}') {
        depth--;
      }
      i++;
    }
    final body = source.substring(m.end, i - 1);
    final hasComment = body.contains('//') || body.contains('/*');
    final code = body
        .replaceAll(RegExp(r'//[^\n]*'), '')
        .replaceAll(RegExp(r'/\*.*?\*/', dotAll: true), '')
        .trim();
    if (code.isEmpty && !hasComment) {
      hits.add(source.substring(0, m.start).split('\n').length);
    }
  }
  return hits;
}

void main() {
  group('scanner', () {
    test('flags empty catch without comment', () {
      expect(uncommentedEmptyCatches('try {} catch (_) {}'), [1]);
      expect(
        uncommentedEmptyCatches('try {\n} catch (e) {\n}\n'),
        [2],
      );
    });

    test('allows commented empty catch', () {
      expect(
        uncommentedEmptyCatches('try {} catch (_) {\n  // best effort\n}'),
        isEmpty,
      );
      expect(
        uncommentedEmptyCatches('try {} catch (_) {/* keep going */}'),
        isEmpty,
      );
    });

    test('allows logging and non-empty catch', () {
      expect(
        uncommentedEmptyCatches(
          "try {} catch (e) { ErrorReporting.warning('x: \$e'); }",
        ),
        isEmpty,
      );
      expect(
        uncommentedEmptyCatches("try {} catch (_) { x = '}'; }"),
        isEmpty,
      );
    });
  });

  test('player/reader/detail have no uncommented empty catch', () {
    final violations = <String>[];
    for (final dir in [
      'lib/features/player',
      'lib/features/reader',
      'lib/features/detail',
    ]) {
      for (final entity in Directory(dir).listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        for (final line in uncommentedEmptyCatches(
          entity.readAsStringSync(),
        )) {
          violations.add('${entity.path}:$line');
        }
      }
    }
    expect(
      violations,
      isEmpty,
      reason: 'Swallowed errors must log or state why silence is safe: '
          '$violations',
    );
  });
}
