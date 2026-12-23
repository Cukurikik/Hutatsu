import 'share_inbox.dart';

/// AY78 slice2: pintu tempel clipboard.
///
/// Clipboard HANYA dibaca pemanggil saat pengguna mengetuk
/// tombol tempel secara eksplisit — tidak pernah otomatis
/// saat resume/boot. Fungsi murni ini mengklasifikasikan
/// teks yang sudah dibaca dengan gate + klasifikasi yang
/// persis sama dengan share intent ([classifyShareItem]
/// aksi simpan): identitas belum termuat/opt-out menolak,
/// incognito menolak simpan, skema berbahaya dibuang,
/// URL web disimpan dalam bentuk kanonik (tracking/rahasia
/// dibuang), teks polos menjadi cari tersanitasi.
/// Oversize ditolak utuh dengan tanda terima, bukan
/// dipotong diam-diam menjadi URL lain.
ShareDecision classifyClipboardPaste(String? raw, ShareGate gate) {
  final value = raw?.trim() ?? '';
  if (value.isEmpty) {
    return const ShareDiscard(ShareDiscardReason.emptyQuery);
  }
  if (value.length > ShareInboxItem.maxUrlLength) {
    return const ShareDiscard(ShareDiscardReason.oversize);
  }
  return classifyShareItem(
    ShareInboxItem(
      id: 'clipboard-paste',
      value: value,
      action: ShareAction.save,
      createdAtMs: 0,
    ),
    gate,
  );
}
