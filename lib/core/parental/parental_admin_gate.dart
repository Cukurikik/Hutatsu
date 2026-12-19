/// Who may open/edit the parental-controls settings surface (B18 UI).
///
/// Fail-closed, mirroring the enforcement gate in
/// `parental_controls.dart`: only a loaded adult profile may change
/// a policy. A Kids actor, incognito, an unloaded identity, the
/// isolated guest bucket, or an invalid target profile id all keep
/// the surface locked — a child must not be able to weaken or
/// switch off their own limits, and incognito must not become a
/// side door around the PIN.
library;

import '../profiles/profile_scope.dart';

/// Why the parental settings surface is locked, in check order.
enum ParentalAdminBlock {
  /// Profile identity has not loaded for the current user.
  identityNotLoaded,

  /// The active (actor) profile is a Kids profile.
  kidsActor,

  /// Incognito is on; editing is refused, not merely unrecorded.
  incognito,

  /// The isolated guest bucket can never hold a parent policy, so
  /// there is nothing honest to edit.
  guestBucket,

  /// The target profile id is not a valid profile id.
  invalidTarget,
}

/// Returns the first block, or null when [targetProfileId]'s policy
/// may be viewed/edited by the current actor. The parent PIN (when
/// one is installed for the target) is checked separately by the
/// settings surface before any edit is saved.
ParentalAdminBlock? parentalAdminBlock({
  required bool identityLoaded,
  required bool actorIsKids,
  required bool incognito,
  required String dataProfileId,
  required String targetProfileId,
}) {
  if (!identityLoaded) return ParentalAdminBlock.identityNotLoaded;
  if (actorIsKids) return ParentalAdminBlock.kidsActor;
  if (incognito) return ParentalAdminBlock.incognito;
  if (dataProfileId == kGuestProfileId.value) {
    return ParentalAdminBlock.guestBucket;
  }
  if (!isValidProfileId(targetProfileId)) {
    return ParentalAdminBlock.invalidTarget;
  }
  return null;
}
