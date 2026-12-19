/// Registrasi DI seam fetch Ekstensi Terkelola.
///
/// Semua registrasi GetIt hidup di `lib/core/di/`
/// (kontrak inventaris injector_test), jadi fungsi
/// registrasi seam fetch ada di sini, sedangkan
/// kelas sumber + kontrak hasilnya di
/// `features/sources/managed_extensions_fetch_registration.dart`.
///
/// Nol fetch dimulai di sini — refresh pertama milik
/// hub/UI sesudah gerbang profil termuat. Adapter
/// merge menyerahkan rantai fetch/cache produksi
/// sebagai [ManagedExtensionsIndexFetch]; sampai
/// itu tidak ada yang memanggil fungsi ini di boot
/// dan katalog tetap kosong jujur belum terbit.
library;

import 'package:get_it/get_it.dart';

import '../../features/sources/managed_extensions_fetch_registration.dart';
import '../../features/sources/managed_extensions_tv_screen.dart';
import '../../features/sources/managed_extensions_tv_wiring.dart';
import '../hutatsu_plugin/hutatsu_plugin.dart';
import 'injector.dart';

/// Daftarkan seam fetch sebagai sumber katalog
/// TV/phone. Idempoten dan tidak menimpa:
/// registrasi yang sudah ada (penulis/ronde lain)
/// dibiarkan, fungsi mengembalikan null.
ManagedExtensionsFetchCatalogSource?
    registerManagedExtensionsFetchSeam({
  required ManagedExtensionsIndexFetch fetch,
  ManagedExtensionsTvGate Function()? gateReader,
  void Function(HutatsuPluginExtCatalogPlanSource source)?
      onInstallCommunity,
  void Function(
    HutatsuPluginExtCatalogPlanSource source,
    bool enable,
  )?
      onToggleEnabled,
  DateTime Function()? now,
  GetIt? locator,
}) {
  final getIt = locator ?? sl;
  if (getIt.isRegistered<ManagedExtensionsTvCatalogSource>()) {
    return null;
  }
  final source = ManagedExtensionsFetchCatalogSource(
    fetch: fetch,
    gateReader: gateReader,
    onInstallCommunity: onInstallCommunity,
    onToggleEnabled: onToggleEnabled,
    now: now,
  );
  getIt.registerSingleton<ManagedExtensionsTvCatalogSource>(
    source,
  );
  return source;
}
