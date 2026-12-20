import '../profiles/viewer_profile.dart';
import 'injector_init_once.dart';

/// Download gate sesudah Mode Anak/kontrol ortu dihapus
/// (owner 20 Des 2026): unduhan hanya tertutup bila identitas
/// belum termuat (fail-closed identitas). Incognito tidak
/// melonggarkan identitas.
bool parentalDownloadsBlocked() {
  try {
    final profileStore = sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>()
        : null;
    return !(profileStore?.isLoadedForCurrentUser ?? false);
  } catch (_) {
    return true;
  }
}
