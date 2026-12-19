import 'dart:convert';

import 'package:flutter/services.dart';

import '../platform/platform_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Native MethodChannel bridging to the CloudStream plugin host. All methods
/// are async, Android-only, and return JSON-shaped collections. Every call is
/// guarded by [PlatformInfo.isAndroid] at the call site; the channel itself never
/// throws past the guards below (failures degrade to empty/safe values).
const MethodChannel csChannel = MethodChannel('zangetsu/cloudstream');

/// Keeps the provider's category name and opaque data intact for pagination.
CategoryId csMainPageCategoryId(String name, String data) =>
    CategoryId(jsonEncode([name, data]));

({String name, String data}) csMainPageCategory(EntityId id) {
  try {
    final parts = jsonDecode(id);
    if (parts is List &&
        parts.length == 2 &&
        parts[0] is String &&
        parts[1] is String) {
      return (name: parts[0] as String, data: parts[1] as String);
    }
  } on FormatException {
    // Accept category IDs produced by older app builds.
  }
  final separator = id.indexOf(' ');
  return (
    name: separator < 0 ? id : id.substring(0, separator),
    data: separator < 0 ? '' : id.substring(separator + 1),
  );
}

/// Whether the CloudStream source [apiName] exposes its OWN settings UI
/// (the plugin's `openSettings`, e.g. AnimePahe's server picker). Android-only;
/// any failure degrades to `false`.
Future<bool> csPluginHasSettings(
  String apiName, {
  PlatformInfo? platform,
}) async {
  if (!((platform ?? PlatformInfo.system()).isAndroid)) return false;
  try {
    return await csChannel.invokeMethod<bool>('hasPluginSettings', {
          'name': apiName,
        }) ??
        false;
  } catch (_) {
    return false;
  }
}

/// Opens the CloudStream source [apiName]'s OWN settings UI in the native host
/// activity (the plugin renders its bottom sheet / dialog). Android-only; safe
/// no-op on failure or other platforms.
Future<void> csPluginOpenSettings(
  String apiName, {
  PlatformInfo? platform,
}) async {
  if (!((platform ?? PlatformInfo.system()).isAndroid)) return;
  try {
    await csChannel.invokeMethod('openPluginSettings', {'name': apiName});
  } catch (_) {}
}

/// Clears the CloudStream source [apiName]'s OWN stored state — its
/// DataStore-backed settings and any cookies for its site — without touching
/// any other plugin. Android-only; returns false on any failure or other
/// platform, so a caller can tell "nothing to clear" and "couldn't clear"
/// apart from a genuine success.
Future<bool> csPluginResetData(
  String apiName, {
  PlatformInfo? platform,
}) async {
  if (!((platform ?? PlatformInfo.system()).isAndroid)) return false;
  try {
    return await csChannel.invokeMethod<bool>('resetPluginData', {
          'name': apiName,
        }) ??
        false;
  } catch (_) {
    return false;
  }
}

/// The CloudStream source [apiName]'s CURRENT `MainAPI.mainUrl`, read fresh
/// off the loaded native plugin — NOT the value captured when the source was
/// last listed. `mainUrl` is mutable; a plugin rewrites it in place once it
/// resolves its live domain (e.g. by fetching a redirect list at runtime), so
/// the listing-time snapshot a [CloudStreamProvider] carries can point at a
/// domain the plugin has already moved off by the time the user acts on it.
/// No native solver on this platform (iOS / not wired) or the plugin isn't
/// loaded → the channel throws/answers null, same as [ProviderManager]'s own
/// Cloudflare channel call — this degrades to null either way, and callers
/// fall back to the cached listing value.
Future<String?> csPluginLiveMainUrl(String apiName) async {
  try {
    final url = await csChannel.invokeMethod<String>('liveMainUrl', {
      'name': apiName,
    });
    return (url != null && url.isNotEmpty) ? url : null;
  } catch (_) {
    return null;
  }
}

/// Per-repo cache-file tag — derived from the REPOSITORY URL the user added
/// (NOT the .cs3 file URL), exactly like CloudStream keys its plugin folders on
/// the repo url. This is what lets two repos that serve the SAME plugin file
/// (same internalName, even the same .cs3 URL) install independently: different
/// repo url → different tag → different cache file. MUST match the native
/// `RepoManager.repoTag` (Java `String.hashCode` then `Integer.toHexString`).
String csRepoTag(RepoUrl repoUrl) {
  final s = repoUrl.toLowerCase();
  var h = 0;
  for (var i = 0; i < s.length; i++) {
    h = (31 * h + s.codeUnitAt(i)) & 0xFFFFFFFF; // 32-bit wrap, like Java int
  }
  return h.toRadixString(
    16,
  ); // unsigned hex, lowercase — like Integer.toHexString
}

/// Version-agnostic key of a plugin file: `internalName@repoTag`, or just the
/// name for a legacy un-tagged file. The version is left out so an update
/// (new version in the file id) keeps its owners.
String csPluginKey(String sourcePlugin) {
  final parts = sourcePlugin.split('@');
  final tag = parts.length > 2 ? parts.sublist(2).join('@') : '';
  return tag.isEmpty ? parts[0] : '${parts[0]}@$tag';
}

/// Repo/version-agnostic identity token of a `cs:` source id — the
/// internalName (first `@`-segment of the plugin id) or the bare name.
String csSourceIdentity(SourceId sourceId) {
  final body = sourceId.startsWith('cs:') ? sourceId.substring(3) : sourceId;
  final at = body.indexOf('@');
  return (at >= 0 ? body.substring(0, at) : body).toLowerCase();
}

/// Plugins for comic sites that declare a video type (Comix says Anime).
const _kComicHosts = {'comix.to'};

/// Whether [mainUrl] is one of [_kComicHosts] or a subdomain of one.
bool csIsComicSite(WebUrl mainUrl) {
  final host = Uri.tryParse(mainUrl)?.host.toLowerCase() ?? '';
  return _kComicHosts.any((h) => host == h || host.endsWith('.$h'));
}
