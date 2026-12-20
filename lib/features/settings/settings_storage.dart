// Storage settings: cache and space used by the app.
part of 'settings_screen.dart';

// ---------------------------------------------------------------------------
// Storage
// ---------------------------------------------------------------------------

class StorageSettingsScreen extends StatelessWidget {
  const StorageSettingsScreen({super.key});

  Future<void> _clearImageCache(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    try {
      await DefaultCacheManager().emptyCache();
    } catch (_) {
      // Best-effort — clearing the live image cache above is the part
      // that matters for freeing memory immediately.
    }
    if (!context.mounted) return;
    final l10n = context.l10n;
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.imageCacheCleared)),
    );
  }

  Future<void> _clearProviderCache(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    await sl<ProviderDownloader>().clear();
    if (!context.mounted) return;
    final l10n = context.l10n;
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.providerCacheCleared)),
    );
  }

  /// P0 PX4: prove write/read/delete on Hive,
  /// SharedPreferences, secure storage and the download
  /// directory, and name the failing surface honestly
  /// instead of one vague "storage unavailable".
  Future<void> _checkLocalStorage(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final results = await LocalStorageHealth().run();
    String label(StorageSurface surface) => switch (surface) {
      StorageSurface.hive => 'Hive',
      StorageSurface.sharedPreferences => 'SharedPreferences',
      StorageSurface.secureStorage => 'Secure storage',
      StorageSurface.downloadDir => 'Downloads',
    };
    final summary = results
        .map((r) => '${label(r.surface)} ${r.ok ? '✓' : '✗'}')
        .join(' · ');
    final failures = results.where((r) => !r.ok).toList();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          failures.isEmpty
              ? summary
              : '$summary\n${failures.map((r) => '${label(r.surface)}: ${r.error}').join('\n')}',
        ),
        duration: const Duration(seconds: 8),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: settingsAppBar(context.l10n.storage),
      body: SettingsSearchList(
        clipBehavior: sl<AppMode>().isTv ? Clip.none : Clip.hardEdge,
        padding: const EdgeInsets.only(top: 8),
        children: [
          SettingsCard(
            children: [
              SettingsTile(
                autofocus: true,
                icon: Icons.image_outlined,
                title: context.l10n.clearImageCache,
                onTap: () => _clearImageCache(context),
              ),
              SettingsTile(
                icon: Icons.health_and_safety_outlined,
                title: context.l10n.storage,
                subtitle:
                    'Hive · SharedPreferences · Secure storage · Downloads',
                onTap: () => _checkLocalStorage(context),
              ),
              SettingsTile(
                icon: Icons.cleaning_services_outlined,
                title: context.l10n.clearProviderCache,
                subtitle: context.l10n.cachedSourceJsFiles,
                onTap: () => _clearProviderCache(context),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
