// R31 gate: dispose/leak stays drained.
//
// The audit queue claimed 61 State classes without dispose(); a recount
// on vc23834 found 151 of 414. Almost all hold only plain fields
// (bool/String/List/Future) and need no dispose. The real leaks were:
// dialog TextEditingControllers never disposed (7 sites), fallback
// ValueNotifiers minted in build per repaint (mirror sheet, music
// detail), a Turnstile WebView whose JS channel stayed attached after
// unmount, ProviderRegistry._watch with no cancel path, and Kotlin
// GlobalScope launchers whose only caller was a toast.
//
// This gate pins the drained state:
//  1. A State class that creates a disposable resource (controller,
//     focus node, notifier, timer, subscription, observer, ticker)
//     must either override dispose() or clean the resource up locally
//     (.dispose()/.cancel()/removeObserver/removeListener in the class
//     body, e.g. a dialog controller disposed after the dialog closes).
//     `static final` app-lifetime listenables are exempt: one instance
//     for the process, documented at the declaration.
//  2. A file that creates a TextEditingController outside a State
//     (dialog helper functions) must dispose it in the same file.
//  3. No GlobalScope anywhere in the Android Kotlin sources: launch on
//     a scope with an owner, or post on the main looper.
//  4. Ratchet: State classes without dispose() only go down from the
//     vc23835 count. Adding a resource-free State is fine, but bump
//     the number consciously in the same change.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Creation of a resource that needs an explicit teardown.
final _resourceCreation = RegExp(
  r'=\s*(?:TextEditingController|ScrollController|PageController|'
  r'TabController|AnimationController|TransformationController|'
  r'DraggableScrollableController|SearchController|MenuController|'
  r'OverlayPortalController|VideoPlayerController|WebViewController|'
  r'FocusNode|ValueNotifier|StreamController)\s*[<(]'
  r'|\bTimer\s*(?:\.periodic)?\s*\('
  r'|\.listen\s*\('
  r'|\.addListener\s*\('
  r'|\baddObserver\s*\('
  r'|\.subscribe\s*\('
  r'|\bcreateTicker\s*\('
  r'|\bAppLifecycleListener\s*\(',
);

final _localCleanup = RegExp(
  r'\.dispose\s*\(|\.cancel\s*\(|removeObserver|removeListener',
);

/// App-lifetime static listenable declaration (exempt, see header).
final _staticLifetime = RegExp(
  r'^\s*static\s+final\s+\w+\s*=\s*ValueNotifier[^\n]*$',
  multiLine: true,
);

class _StateClass {
  _StateClass(this.path, this.name, this.line, this.body);
  final String path;
  final String name;
  final int line;
  final String body;
  bool get hasDispose => RegExp(r'\bvoid\s+dispose\s*\(').hasMatch(body);
}

List<_StateClass> _scanStates() {
  final out = <_StateClass>[];
  for (final entity in Directory('lib').listSync(recursive: true)) {
    if (entity is! File ||
        !entity.path.endsWith('.dart') ||
        entity.path.endsWith('.g.dart')) {
      continue;
    }
    final text = entity.readAsStringSync();
    for (final m in RegExp(
      r'class\s+(\w+)\s+extends\s+State<',
    ).allMatches(text)) {
      final open = text.indexOf('{', m.end);
      if (open < 0) continue;
      var depth = 0;
      var j = open;
      while (j < text.length) {
        if (text[j] == '{') depth++;
        if (text[j] == '}') {
          depth--;
          if (depth == 0) break;
        }
        j++;
      }
      final line = '\n'.allMatches(text.substring(0, m.start)).length + 1;
      out.add(
        _StateClass(entity.path, m.group(1)!, line, text.substring(open, j)),
      );
    }
  }
  return out;
}

void main() {
  test('patterns catch resource creation, ignore plain fields', () {
    expect(
      _resourceCreation.hasMatch('final _c = TextEditingController();'),
      isTrue,
    );
    expect(_resourceCreation.hasMatch('_t = Timer.periodic(d, f);'), isTrue);
    expect(_resourceCreation.hasMatch('sub = stream.listen(f);'), isTrue);
    expect(
      _resourceCreation.hasMatch('WidgetsBinding.instance.addObserver(this);'),
      isTrue,
    );
    expect(_resourceCreation.hasMatch('bool _busy = false;'), isFalse);
    expect(
      _resourceCreation.hasMatch('late Future<int> _future = load();'),
      isFalse,
    );
    expect(_localCleanup.hasMatch('ctrl.dispose();'), isTrue);
    expect(_localCleanup.hasMatch('setState(() {});'), isFalse);
  });

  test('every State holding a resource disposes or cleans it up', () {
    final violations = <String>[];
    for (final s in _scanStates()) {
      if (s.hasDispose) continue;
      final body = s.body.replaceAll(_staticLifetime, '');
      if (!_resourceCreation.hasMatch(body)) continue;
      if (_localCleanup.hasMatch(body)) continue;
      violations.add('${s.path}:${s.line} ${s.name}');
    }
    expect(
      violations,
      isEmpty,
      reason:
          'State classes creating a disposable resource without '
          'dispose()/local cleanup:\n${violations.join('\n')}',
    );
  });

  test('dialog TextEditingControllers are disposed in the same file', () {
    final violations = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final text = entity.readAsStringSync();
      if (!text.contains('= TextEditingController(')) continue;
      if (!text.contains('.dispose()')) violations.add(entity.path);
    }
    expect(
      violations,
      isEmpty,
      reason:
          'files creating a TextEditingController with no dispose '
          'anywhere in the file:\n${violations.join('\n')}',
    );
  });

  test('no GlobalScope in Android Kotlin sources', () {
    final violations = <String>[];
    final root = Directory('android/app/src/main/kotlin');
    if (!root.existsSync()) return;
    for (final entity in root.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.kt')) continue;
      final text = entity.readAsStringSync();
      // Mentions in comments explaining the removal are fine; an import
      // or a launch on it is not.
      if (text.contains('import kotlinx.coroutines.GlobalScope') ||
          text.contains('GlobalScope.launch') ||
          text.contains('GlobalScope.async')) {
        violations.add(entity.path);
      }
    }
    expect(
      violations,
      isEmpty,
      reason: 'GlobalScope is back in:\n${violations.join('\n')}',
    );
  });

  test('ratchet: State without dispose only goes down', () {
    final states = _scanStates();
    final noDispose = states.where((s) => !s.hasDispose).length;
    // vc23834 recount: 151 of 414. vc23835 after R31: 149 (mirror
    // Rotasi RB1 vc23888: 151 of 425 — 2 State layar RB1 baru tanpa
    // resource (sheet translation/settings), ratchet diukur ulang.
    // Rotasi RB4 vc23896: 157 of 433 — stack gabungan durian+yuzu
    // menambah State UI tanpa resource yang wajib dispose; controller
    // dialog watch-together kini dispose eksplisit. Diukur ulang persis.
    // Rotasi RB2 vc23891: 154 of 429 — stack gabungan RB2
    // (reader komik/detail) menambah 3 State tanpa resource;
    // baseline diukur ulang persis, ratchet hanya turun sesudah ini.
    // sheet + Turnstile gained dispose). Resource-free States do not
    // need dispose, but the count must not creep back up silently.
    expect(
      noDispose,
      lessThanOrEqualTo(157),
      reason:
          '$noDispose of ${states.length} State classes have no '
          'dispose() (ratchet 157). If the new State is resource-free, '
          'lower/raise this consciously with the reason in the commit.',
    );
  });
}
