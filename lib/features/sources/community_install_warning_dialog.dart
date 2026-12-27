import 'package:flutter/material.dart';

import '../../core/ui/app_dialog.dart';
import '../../l10n/l10n.dart';

/// Peringatan wajib sebelum memasang ekstensi komunitas (owner
/// 27 Des 2026): sumber komunitas bukan ekstensi resmi Hutatsu,
/// risiko keamanan/konten dinyatakan jelas, nama + penandatangan +
/// repositori ditampilkan, dan pengguna memilih sendiri
/// Lanjut/Batal. Batal (termasuk ketuk luar / tombol kembali)
/// berarti tidak ada yang diunduh atau dipasang. Fokus awal di
/// Batal ([AppDialog.confirm] destructive) supaya ketukan OK
/// sembarangan tidak pernah memasang kode komunitas.
///
/// Dialog ini tidak melemahkan gerbang DEX R52: sesudah Lanjut,
/// pemasang tetap memverifikasi penandatangan — cocok terverifikasi
/// lanjut, berbeda dari yang dinyatakan atau tidak terbaca ditolak,
/// dan TOFU tetap meminta konfirmasi kepercayaan tersendiri.
Future<bool> showCommunityInstallWarning(
  BuildContext context, {
  required String name,
  required String signer,
  required String repo,
}) {
  final l10n = context.l10n;
  final signerLabel = signer.trim().isEmpty
      ? l10n.communityInstallWarningSignerUnknown
      : signer.trim();
  final repoLabel = repo.trim().isEmpty ? '-' : repo.trim();
  return AppDialog.confirm(
    context,
    title: l10n.communityInstallWarningTitle,
    message: l10n.communityInstallWarningBody(name, signerLabel, repoLabel),
    confirmLabel: l10n.communityInstallContinue,
    cancelLabel: l10n.cancel,
    destructive: true,
  );
}

/// Label repositori dari URL paket index untuk dialog peringatan:
/// host + path tanpa nama berkas, jujur apa adanya dari index.
String communityRepoLabel(String packageUrl) {
  final uri = Uri.tryParse(packageUrl);
  if (uri == null || uri.host.isEmpty) return packageUrl;
  final segments = uri.pathSegments;
  final dir = segments.length > 1
      ? segments.sublist(0, segments.length - 1).join('/')
      : '';
  return dir.isEmpty ? uri.host : '${uri.host}/$dir';
}
