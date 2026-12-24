import 'package:hutatsu/core/types/id_url_types.dart';
const String klipyAvatarPrefix = 'klipy:';
const Set<String> _klipyAvatarHosts = {
  'static.klipy.com',
  'static1.klipy.com',
  'static2.klipy.com',
};

bool isKlipyAvatarReference(String? value) =>
    value?.startsWith(klipyAvatarPrefix) ?? false;

bool isKlipyAvatarMediaUrl(String? value) {
  if (value == null || value.contains(RegExp(r'[\s\x00-\x1f\x7f]'))) {
    return false;
  }
  final uri = Uri.tryParse(value);
  // Fail closed: an allowlisted host alone is not enough — credentials,
  // a non-default port, an empty/root path, or a fragment mean this is
  // not the plain media URL the Klipy API hands out.
  return uri != null &&
      uri.scheme == 'https' &&
      _klipyAvatarHosts.contains(uri.host) &&
      uri.userInfo.isEmpty &&
      !uri.hasPort &&
      uri.path.length > 1 &&
      !uri.hasFragment;
}

String? klipyAvatarSlug(String? value) {
  if (!isKlipyAvatarReference(value)) return null;
  final slug = value!.substring(klipyAvatarPrefix.length);
  return RegExp(r'^[A-Za-z0-9]+(?:-+[A-Za-z0-9]+)*$').hasMatch(slug)
      ? slug
      : null;
}

String klipyAvatarReference(SlugId slug) => '$klipyAvatarPrefix$slug';
