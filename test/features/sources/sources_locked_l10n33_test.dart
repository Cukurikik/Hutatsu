import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Siklus33 jarum review silang32 RB6-review-RB1: CloudStream TV was the
// last sources screen snacking the raw '$e', so a locked profile saw the
// English SourcesLockedException message. The TV view only builds on
// Android (Platform.isAndroid gate), so a widget render of the locked
// branch is not reachable in host tests; this guard pins the source
// shape instead, and the 12-locale key itself is proven by
// sources_locked_l10n32_test.dart.
void main() {
  test('cloudstream TV snacks never show the raw exception', () {
    final tv = File(
      'lib/features/sources/cloudstream_sources_screen_tv.dart',
    ).readAsStringSync();
    expect(tv, isNot(contains("('\$e')")));
    expect(tv, contains('_csTvFailureMessage'));
    expect(tv, contains('l10n.restoreSourcesLockedFailed'));
    expect(tv, contains('humanErrorMessage'));
    // deleteRepo throws the locked exception too: _removeRepo must catch
    // it and snack, not let it escape unhandled.
    expect(tv, contains('await sl<CloudStreamManager>().deleteRepo'));
    final remove = tv.substring(tv.indexOf('Future<void> _removeRepo'));
    expect(remove.substring(0, remove.indexOf('@override')), contains('catch'));
  });

  test('cloudstream screen imports the locked exception type', () {
    final main = File(
      'lib/features/sources/cloudstream_sources_screen.dart',
    ).readAsStringSync();
    expect(
      main,
      contains("import '../../core/profiles/profile_sources.dart';"),
    );
  });

  test('stremio locked refusal is typed and localized on screen', () {
    final manager = File(
      'lib/core/stremio/stremio_manager.dart',
    ).readAsStringSync();
    expect(manager, contains('throw const SourcesLockedException();'));
    expect(
      manager,
      isNot(contains("This profile uses the main profile's sources.")),
    );
    final screen = File(
      'lib/features/sources/stremio_sources_screen.dart',
    ).readAsStringSync();
    expect(screen, contains('error is SourcesLockedException'));
    expect(screen, contains('l10n.restoreSourcesLockedFailed'));
  });
}
