import '../mihon/mihon_source_info.dart';

/// Novel source descriptor from the IReader bridge. Same wire shape
/// as Mihon (`id/name/lang/nsfw/pkg/baseUrl/headers/version/
/// versionCode`), so the type is reused, not duplicated.
typedef IReaderSourceInfo = MihonSourceInfo;

extension IReaderSourceInfoNsfw on IReaderSourceInfo {
  /// Copy with the effective NSFW flag (index label OR manifest
  /// label, ronde 54 fix): every gating surface reads [nsfw], so
  /// the union is applied once here instead of per surface.
  IReaderSourceInfo withNsfw(bool value) => IReaderSourceInfo(
    id: id,
    name: name,
    lang: lang,
    baseUrl: baseUrl,
    pkg: pkg,
    nsfw: value,
    headers: headers,
    version: version,
    versionCode: versionCode,
  );
}
