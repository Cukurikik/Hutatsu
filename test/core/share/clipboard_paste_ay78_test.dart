import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/share/clipboard_paste.dart';
import 'package:hutatsu/core/share/share_inbox.dart';

/// AY78 slice2: pintu tempel clipboard memakai klasifikasi
/// + gate yang persis sama dengan share intent. Clipboard
/// hanya dibaca saat pengguna mengetuk tombol tempel;
/// klasifikasi murni ini tidak membaca apa pun sendiri.
void main() {
  const full = ShareGate(identityLoaded: true, identityKey: 'o:p');

  test('tempel kosong/null ditolak generik AY78', () {
    for (final raw in <String?>[null, '', '   ']) {
      final d = classifyClipboardPaste(raw, full);
      expect(d, isA<ShareDiscard>());
      expect((d as ShareDiscard).reason, ShareDiscardReason.emptyQuery);
    }
  });

  test('tempel oversize ditolak utuh AY78', () {
    final d = classifyClipboardPaste('https://example.com/${'a' * 2100}', full);
    expect(d, isA<ShareDiscard>());
    expect((d as ShareDiscard).reason, ShareDiscardReason.oversize);
  });

  test('tempel URL web disimpan kanonik AY78', () {
    final d = classifyClipboardPaste(
      '  https://Example.com/artikel?utm_source=x&id=7  ',
      full,
    );
    expect(d, isA<ShareSaveLink>());
    expect((d as ShareSaveLink).url, 'https://example.com/artikel?id=7');
  });

  test('tempel skema berbahaya ditolak AY78', () {
    final d = classifyClipboardPaste('javascript:alert(1)', full);
    expect(d, isA<ShareDiscard>());
    expect((d as ShareDiscard).reason, ShareDiscardReason.blockedScheme);
  });

  test('tempel incognito/identitas belum termuat fail-closed AY78', () {
    const url = 'https://example.com/a';
    for (final gate in const [
      ShareGate(identityLoaded: true, incognito: true),
      ShareGate(),
      ShareGate(identityLoaded: true, optedIn: false),
    ]) {
      final d = classifyClipboardPaste(url, gate);
      expect(d, isA<ShareDiscard>(), reason: 'gate $gate harus menolak');
      expect((d as ShareDiscard).reason, ShareDiscardReason.gate);
    }
  });

  test('tempel teks polos jadi cari tersanitasi, bukan simpan AY78', () {
    final d = classifyClipboardPaste('frieren episode 12', full);
    expect(d, isA<ShareSearch>());
    expect((d as ShareSearch).query, contains('frieren'));
  });
}
