import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/tv/tv_remote_gate_adapter.dart';
import 'package:hutatsu/core/tv/tv_remote_keys.dart';

void main() {
  test('siklus124 seam tv remote gate tanpa gate Kids', () {
    const open = TvRemoteGate(identityLoaded: true, incognito: false);
    expect(open.blockReason(TvRemoteAction.next), isNull);
    expect(open.allows(TvRemoteAction.guide), isTrue);
    // Identity/incognito fail-closed utuh, transport utuh.
    expect(TvRemoteGate.unknown.blockReason(TvRemoteAction.next),
        'identity-not-loaded');
    expect(TvRemoteGate.unknown.allows(TvRemoteAction.pause), isTrue);
    const incognito = TvRemoteGate(identityLoaded: true, incognito: true);
    expect(incognito.blockReason(TvRemoteAction.next), 'incognito');
    expect(incognito.allows(TvRemoteAction.pause), isTrue);
    // Adapter: fakta null fail-closed, fakta terbuka lolos.
    final unknown =
        tvRemoteGateFromProfileFacts(identityLoaded: null, incognito: null);
    expect(unknown.blockReason(TvRemoteAction.next), 'identity-not-loaded');
    final reader = tvRemoteGateReader(
      identityLoaded: () => true,
      incognito: () => false,
    );
    expect(reader().blockReason(TvRemoteAction.next), isNull);
    final throwing = tvRemoteGateReader(
      identityLoaded: () => throw StateError('no store'),
      incognito: () => false,
    );
    expect(throwing().blockReason(TvRemoteAction.next),
        'identity-not-loaded');
    for (final path in [
      'lib/core/tv/tv_remote_keys.dart',
      'lib/core/tv/tv_remote_gate_adapter.dart',
      'lib/core/tv/tv_alert_dialog.dart',
    ]) {
      final source = File(path).readAsStringSync();
      expect(source.contains('isKids'), isFalse, reason: path);
      expect(source.contains('kidsProfile'), isFalse, reason: path);
      expect(source.contains('kids-profile'), isFalse, reason: path);
    }
  });
}
