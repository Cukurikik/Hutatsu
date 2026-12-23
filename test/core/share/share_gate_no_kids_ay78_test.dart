import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/share/share_inbox.dart';

/// AY78 slice4: gate umur dihapus total owner — ShareGate
/// (share intent + clipboard) tidak boleh lagi memblokir
/// berdasarkan profil Anak. Identitas/incognito/opt-out
/// fail-closed tetap.
void main() {
  test('jalur ShareGate nol isKids AY78 slice4', () {
    for (final path in [
      'lib/core/share/share_inbox.dart',
      'lib/core/share/android_share_target.dart',
      'lib/features/settings/saved_links_screen.dart',
    ]) {
      final text = File(path).readAsStringSync();
      expect(text.contains('isKids'), isFalse,
          reason: '$path masih gate umur isKids');
    }
    final openLink =
        File('lib/features/share/open_link_service.dart')
            .readAsStringSync();
    final gateStart = openLink.indexOf('ShareGate _shareGate()');
    final gateEnd = openLink.indexOf('syncShareGate', gateStart);
    expect(
        openLink.substring(gateStart, gateEnd).contains('isKids'),
        isFalse,
        reason: '_shareGate masih mengirim isKids');
  });

  test('gate penuh tetap full, opt-out tetap none', () {
    const full = ShareGate(identityLoaded: true, identityKey: 'o:p');
    expect(full.acceptMode, ShareAcceptMode.full);
    expect(full.allows(ShareAction.save), isTrue);
    const optedOut = ShareGate(identityLoaded: true, optedIn: false);
    expect(optedOut.acceptMode, ShareAcceptMode.none);
    expect(optedOut.allows(ShareAction.search), isFalse);
  });
}
