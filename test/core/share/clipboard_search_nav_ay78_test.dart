import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/share/clipboard_paste.dart';
import 'package:hutatsu/core/share/share_inbox.dart';

/// AY78 slice3: tempel teks polos di Tautan Tersimpan
/// menghasilkan ShareSearch tersanitasi dan WAJIB membuka
/// Pencarian dengan kueri itu — bukan jatuh ke toast
/// generik seolah ditolak gate.
void main() {
  const full = ShareGate(identityLoaded: true, identityKey: 'o:p');

  test('tempel teks polos jadi ShareSearch AY78 slice3', () {
    final d = classifyClipboardPaste('frieren episode 12', full);
    expect(d, isA<ShareSearch>());
    expect((d as ShareSearch).query, contains('frieren'));
  });

  test('layar tautan tersimpan menavigasi ShareSearch AY78', () {
    final text = File('lib/features/settings/saved_links_screen.dart')
        .readAsStringSync();
    expect(text.contains('ShareSearch'), isTrue,
        reason: 'ShareSearch belum ditangani, jatuh toast generik');
    expect(text.contains('SearchScreen(initialQuery:'), isTrue,
        reason: 'navigasi cari initialQuery belum ada');
  });
}
