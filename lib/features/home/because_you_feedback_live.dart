import 'package:hutatsu/core/types/id_url_types.dart';

import '../../core/di/injector.dart';
import '../../core/models/media_item.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/profile_scope.dart';
import '../../core/profiles/viewer_profile.dart';
import 'because_you_feedback.dart';

/// Live gate + write for UX11 "less like this", shared by the phone
/// and TV long-press sheets so the two can never resolve the gate
/// differently. Kept apart from the pure store (the UX19 pattern):
/// this file reads the injector, the store and the scorer do not.
///
/// The gate is re-read at display time AND again at write time: a
/// profile switch, a Kids profile or an identity change while the
/// sheet is open must not let a stale sheet write for the wrong
/// profile or leak a reason into a Kids surface.
bool _sessionClearHooked = false;

void _hookSessionClear() {
  if (_sessionClearHooked) return;
  _sessionClearHooked = true;
  IncognitoMode.notifier.addListener(() {
    // An incognito rejection must not shape the normal session:
    // session feedback dies with the incognito session.
    if (!IncognitoMode.on) BecauseYouFeedbackStore.clearSession();
  });
}

ViewerProfileStore? get _profiles =>
    sl.isRegistered<ViewerProfileStore>() ? sl<ViewerProfileStore>() : null;

/// The gate as it stands right now. No profile store registered
/// means identity cannot be proven loaded: blocked, fail-closed.
BecauseYouFeedbackMode becauseYouFeedbackModeNow() {
  _hookSessionClear();
  final profiles = _profiles;
  return becauseYouFeedbackMode(
    identityLoaded: profiles?.isLoadedForCurrentUser ?? false,
    isKids: profiles?.activeProfile.isKids ?? false,
    incognito: IncognitoMode.on,
  );
}

/// Record one "less like this" for the active profile. False when
/// the gate blocks it (Kids / identity not loaded) — nothing was
/// written anywhere. Incognito records session-only.
/// [expectedProfileId] is the profile whose rail opened the sheet:
/// a profile switch while the sheet was open must not attribute
/// the rejection to the new profile.
Future<bool> recordBecauseYouLessLikeThis(
  MediaItem item, {
  ProfileId? expectedProfileId,
}) {
  _hookSessionClear();
  final profiles = _profiles;
  final mode = becauseYouFeedbackModeNow();
  if (mode == BecauseYouFeedbackMode.blocked || profiles == null) {
    return Future.value(false);
  }
  if (expectedProfileId != null &&
      expectedProfileId != profiles.dataProfileId) {
    return Future.value(false);
  }
  return BecauseYouFeedbackStore.record(profiles.dataProfileId, mode, item);
}

/// The profile id a write would land on, for callers that must
/// prove the sheet still belongs to the same profile. Null when
/// identity is not proven loaded.
ProfileId? becauseYouFeedbackProfileId() {
  final profiles = _profiles;
  if (profiles == null || !profiles.isLoadedForCurrentUser) return null;
  return profiles.dataProfileId;
}
