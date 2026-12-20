import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/settings_widgets.dart';
import 'plugin_surface.dart';

/// Permukaan pengguna plugin: ke-16 jenis dalam satu daftar
/// deklaratif di Settings.
///
/// Jujur soal keadaan branch ini: hanya inti deklaratif plugin
/// ekstensi yang siap; jenis lain dinyatakan belum tersedia,
/// bukan diklaim aktif. Layar ini tidak memasang, mengaktifkan,
/// atau menjalankan kode pihak ketiga apa pun — plugin hanya
/// pernah deklaratif dan tanpa kredensial. Gate Kids/incognito/
/// identitas fail-closed: saat terblokir daftar tidak tampil.
class PluginsScreen extends StatelessWidget {
  const PluginsScreen({super.key, this.gateContextOverride});

  /// Hanya untuk test; produksi membaca profil + incognito asli.
  final PluginSurfaceGateContext? gateContextOverride;

  PluginSurfaceGateContext _resolveContext() {
    final override = gateContextOverride;
    if (override != null) return override;
    if (!sl.isRegistered<ViewerProfileStore>()) {
      // Identitas tidak terbukti termuat = terblokir.
      return const PluginSurfaceGateContext(
        identityLoaded: false,
        isKids: true,
        incognito: true,
      );
    }
    final profiles = sl<ViewerProfileStore>();
    return PluginSurfaceGateContext(
      identityLoaded: profiles.isLoadedForCurrentUser,
      isKids: profiles.activeProfile.isKids,
      incognito: IncognitoMode.on,
    );
  }

  IconData _iconFor(PluginSurfaceKind kind) => switch (kind) {
    PluginSurfaceKind.player => Icons.play_circle_outline,
    PluginSurfaceKind.reader => Icons.menu_book_outlined,
    PluginSurfaceKind.metadata => Icons.info_outline,
    PluginSurfaceKind.extension => Icons.extension_outlined,
    PluginSurfaceKind.sync => Icons.sync_outlined,
    PluginSurfaceKind.tracker => Icons.link_outlined,
    PluginSurfaceKind.lyrics => Icons.lyrics_outlined,
    PluginSurfaceKind.recommendations => Icons.recommend_outlined,
    PluginSurfaceKind.downloads => Icons.download_outlined,
    PluginSurfaceKind.cast => Icons.cast_outlined,
    PluginSurfaceKind.theme => Icons.palette_outlined,
    PluginSurfaceKind.accessibility => Icons.accessibility_new_outlined,
    PluginSurfaceKind.backupImport => Icons.backup_outlined,
    PluginSurfaceKind.notifications => Icons.notifications_outlined,
    PluginSurfaceKind.search => Icons.search_outlined,
    PluginSurfaceKind.profileSecurity => Icons.lock_outline,
  };

  @override
  Widget build(BuildContext context) {
    // Re-evaluate the gate live: incognito flips and profile /
    // identity switches must hide the list immediately, not on
    // next navigation.
    final profiles = gateContextOverride == null &&
            sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>()
        : null;
    Widget gated(BuildContext context) {
      return ValueListenableBuilder<bool>(
        valueListenable: IncognitoMode.notifier,
        builder: (context, _, _) => _buildGated(context),
      );
    }

    if (profiles == null) return gated(context);
    return ValueListenableBuilder<int>(
      valueListenable: profiles.revision,
      builder: (context, _, _) => ValueListenableBuilder<int>(
        valueListenable: profiles.identityRevision,
        builder: (context, _, _) => gated(context),
      ),
    );
  }

  Widget _buildGated(BuildContext context) {
    final gateContext = _resolveContext();
    final block = pluginSurfaceBlock(gateContext);
    final entries = visiblePluginSurfaceEntries(gateContext);
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: settingsAppBar('Plugins'),
      body: ListView(
        padding: const EdgeInsets.only(top: 8, bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
            child: Text(
              'Plugins are declarative only: they describe what '
              'they provide and Hutatsu interprets it. Plugin '
              'code is never run, and plugins never receive '
              'your credentials.',
              style: AppText.caption,
            ),
          ),
          if (block != PluginSurfaceBlock.none)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
              child: Text(
                pluginSurfaceBlockMessage(block),
                style: AppText.caption,
              ),
            )
          else
            SettingsCard(
              children: [
                for (final entry in entries)
                  SettingsTile(
                    icon: _iconFor(entry.kind),
                    title: entry.title,
                    subtitle:
                        '${entry.surface} · '
                        '${pluginSurfaceStatusLabel(entry.status)}',
                    subtitleMaxLines: null,
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
