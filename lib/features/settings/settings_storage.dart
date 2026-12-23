// Storage settings: cache and space used by the app.
part of 'settings_screen.dart';

// ---------------------------------------------------------------------------
// Storage
// ---------------------------------------------------------------------------

class StorageSettingsScreen extends StatefulWidget {
  const StorageSettingsScreen({
    super.key,
    this.clearTimeout = const Duration(seconds: 30),
    this.imageCacheClearer,
    this.providerCacheClearer,
  });

  /// Deadline for a cache clear. A hung disk/cache layer must not
  /// leave the tap without any feedback forever (or let the row be
  /// spammed while it runs); seam so tests prove the timeout path.
  final Duration clearTimeout;

  /// Test seams for the two clears; null uses the real cache layers.
  @visibleForTesting
  final Future<void> Function()? imageCacheClearer;
  @visibleForTesting
  final Future<void> Function()? providerCacheClearer;

  @override
  State<StorageSettingsScreen> createState() => _StorageSettingsScreenState();
}

class _StorageSettingsScreenState extends State<StorageSettingsScreen> {
  bool _clearingImage = false;
  bool _clearingProvider = false;

  Future<void> _clear({
    required bool image,
    required Future<void> Function() action,
    required String clearedMessage,
  }) async {
    if (image ? _clearingImage : _clearingProvider) return;
    setState(() {
      if (image) {
        _clearingImage = true;
      } else {
        _clearingProvider = true;
      }
    });
    var ok = true;
    try {
      await action().timeout(widget.clearTimeout);
    } catch (_) {
      // Includes the deadline and a throwing cache layer: say so
      // instead of claiming the cache was cleared.
      ok = false;
    } finally {
      if (mounted) {
        setState(() {
          if (image) {
            _clearingImage = false;
          } else {
            _clearingProvider = false;
          }
        });
      }
    }
    if (!mounted) return;
    final l10n = context.l10n;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok ? clearedMessage : '${l10n.somethingWentWrong} — ${l10n.tryAgain}',
        ),
      ),
    );
  }

  Future<void> _clearImageCache() => _clear(
    image: true,
    clearedMessage: context.l10n.imageCacheCleared,
    action: () async {
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
      final clearer = widget.imageCacheClearer;
      if (clearer != null) {
        await clearer();
      } else {
        await DefaultCacheManager().emptyCache();
      }
    },
  );

  Future<void> _clearProviderCache() => _clear(
    image: false,
    clearedMessage: context.l10n.providerCacheCleared,
    action: () async {
      final clearer = widget.providerCacheClearer;
      if (clearer != null) {
        await clearer();
      } else {
        await sl<ProviderDownloader>().clear();
      }
    },
  );

  Widget _busyTrailing() => const SizedBox(
    width: 20,
    height: 20,
    child: CircularProgressIndicator(strokeWidth: 2),
  );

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
                trailing: _clearingImage ? _busyTrailing() : null,
                onTap: _clearingImage ? null : _clearImageCache,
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
                trailing: _clearingProvider ? _busyTrailing() : null,
                onTap: _clearingProvider ? null : _clearProviderCache,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
