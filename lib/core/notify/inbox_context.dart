import '../privacy/incognito_mode.dart';
import '../profiles/viewer_profile.dart';
import 'inbox_gate.dart';

/// Builds the live [InboxContext] from the profile store and the
/// incognito switch. A missing store (early boot, bare tests)
/// reads as unloaded identity: the inbox hides and records
/// nothing until a real identity exists.
InboxContext inboxContextOf(ViewerProfileStore? profiles) {
  if (profiles == null) return InboxContext.unloaded;
  return InboxContext(
    identityLoaded: profiles.isLoadedForCurrentUser,
    isKids: profiles.activeProfile.isKids,
    incognito: IncognitoMode.on,
    profileId: profiles.dataProfileId.value,
  );
}
