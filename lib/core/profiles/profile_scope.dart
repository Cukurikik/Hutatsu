import 'dart:convert';

import '../hive/hive_key.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

const ProfileId kDefaultProfileId = ProfileId('default');
const ProfileId kGuestProfileId = ProfileId('__device_guest__');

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
