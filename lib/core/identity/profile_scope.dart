import 'dart:convert';

import '../hive/hive_key.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

const ProfileId kDefaultProfileId = ProfileId('default');
const ProfileId kGuestProfileId = ProfileId('__device_guest__');

/// A profile id that may be created or adopted from another device
/// (LAN transfer). Strict charset on purpose: scoped Hive keys are
/// `p:<id>::<legacy>`, so an id containing `:` (let alone `::`)
/// prefix-collides with another profile's bucket (`a` vs `a::b`),
/// and the reserved guest bucket must never be claimed as a real
/// profile. Locally created ids are UUIDs or `default`, both inside
/// this charset.
final RegExp _validProfileIdPattern = RegExp(
  r'^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$',
);

bool isValidProfileId(Object? id) =>
    id is String &&
    id != kGuestProfileId &&
    _validProfileIdPattern.hasMatch(id);

/// Control or bidi-override characters that must never ride in a
/// profile name/bio from a peer: they can spoof the confirmation
/// and preview layouts on TV and phone (RTL override tricks).
bool profileTextHasUnsafeChars(String text) => text.runes.any(
  (r) =>
      r < 0x20 ||
      (r >= 0x7f && r <= 0x9f) ||
      r == 0x061c ||
      r == 0x200e ||
      r == 0x200f ||
      (r >= 0x202a && r <= 0x202e) ||
      (r >= 0x2066 && r <= 0x2069) ||
      r == 0xfeff,
);

String stripUnsafeProfileChars(String text) => String.fromCharCodes(
  text.runes.where(
    (r) =>
        !(r < 0x20 ||
            (r >= 0x7f && r <= 0x9f) ||
            r == 0x061c ||
            r == 0x200e ||
            r == 0x200f ||
            (r >= 0x202a && r <= 0x202e) ||
            (r >= 0x2066 && r <= 0x2069) ||
            r == 0xfeff),
  ),
);

String profileScopePrefix(ProfileId profileId) =>
    'p:${hiveKey(profileId, maxBytes: 96)}::';

String profileScopedKey(ProfileId profileId, String legacyKey) {
  if (profileId == kDefaultProfileId) return legacyKey;
  final prefix = profileScopePrefix(profileId);
  return '$prefix${hiveKey(legacyKey, maxBytes: 255 - utf8.encode(prefix).length)}';
}

bool profileOwnsKey(Object? key, ProfileId profileId) {
  if (key is! String) return false;
  if (profileId == kDefaultProfileId) return !key.startsWith('p:');
  return key.startsWith(profileScopePrefix(profileId));
}
