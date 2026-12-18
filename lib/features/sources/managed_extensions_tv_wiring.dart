import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import 'managed_extensions_tv_screen.dart';

/// Gerbang hidup layar Ekstensi Terkelola TV dari store
/// nyata. Store belum terdaftar = tertutup (fail-closed),
/// bukan terbuka. Dibaca ulang tiap build dan tiap aksi
/// Select lewat `gateReader`.
ManagedExtensionsTvGate managedExtensionsTvGate() {
  final profileStore = sl.isRegistered<ViewerProfileStore>()
      ? sl<ViewerProfileStore>()
      : null;
  final prefs =
      sl.isRegistered<PlaybackPrefs>() ? sl<PlaybackPrefs>() : null;
  return ManagedExtensionsTvGate(
    identityLoaded: profileStore?.isLoadedForCurrentUser ?? false,
    // Tanpa store profil, anggap Anak: tertutup.
    isKids: profileStore?.activeProfile.isKids ?? true,
    incognito: IncognitoMode.on,
    adultToggle: prefs?.nsfwSources ?? false,
  );
}

/// Route produksi saat ini: index terkelola resmi belum
/// diterbitkan, jadi katalog kosong jujur dengan status
/// itu — tidak ada daftar karangan dan tidak ada
/// pemasangan. Ronde index/install manager mengisi
/// `sources`/`statuses`/callback dari rencana terverifikasi.
Route<void> managedExtensionsTvRoute() {
  return MaterialPageRoute<void>(
    builder: (_) => ManagedExtensionsTvScreen(
      sources: const [],
      gate: managedExtensionsTvGate(),
      gateReader: managedExtensionsTvGate,
    ),
  );
}
