import 'package:flutter/material.dart';


/// A video file handed to the app from outside — a file manager, Downloads, a
/// share sheet — via `ACTION_VIEW` on a `file://` or `content://` URI.
///
/// Deliberately narrow. This is not a source, has no episode list, no chapter
/// list, no resume mark and nothing to scrobble; it is one file and a play
/// button. Everything the app normally hangs off a [MediaItem] is simply
/// absent, so nothing about the source/tracker paths is involved.
class LocalVideoLink {
  /// Schemes the manifest's video intent-filter claims. `http`/`https` are NOT
  /// claimed — see the filter's comment — so a web video link never lands here.
  static const Set<String> _schemes = {'file', 'content'};

  /// Extensions treated as playable when the URI carries no usable mime type.
  /// `content://` URIs from a document provider often have an opaque path, in
  /// which case this misses and we fall back to the intent's own mime type
  /// having already matched the filter.
  static const Set<String> _exts = {
    'mp4', 'mkv', 'webm', 'avi', 'mov', 'm4v', 'ts', 'm3u8', 'mpd', 'flv',
    '3gp', 'wmv', 'mpg', 'mpeg', 'ogv',
  };

  /// True when [uri] is a local video the player should open.
  ///
  /// Returns false for anything else so [OpenLinkService] can keep handing the
  /// URI to the tracker-OAuth and share-link handlers exactly as before — this
  /// check is additive and never swallows a link another handler owns.
  static bool matches(Uri uri) {
    if (!_schemes.contains(uri.scheme)) return false;
    final path = uri.path.toLowerCase();
    final dot = path.lastIndexOf('.');
    if (dot < 0 || dot == path.length - 1) {
      // No extension to judge by. A content:// URI only reaches us because the
      // manifest's video/* filter already matched, so trust that.
      return uri.scheme == 'content';
    }
    return _exts.contains(path.substring(dot + 1));
  }

  /// A human-ish title for the player bar: the file name, undecorated.
  static String titleFor(Uri uri) {
    final segs = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segs.isEmpty) return 'Video';
    // pathSegments are already percent-decoded once. Decoding again
    // throws on a literal percent in a real file name (100%.mkv) and
    // double-decodes escapes the sender deliberately encoded (%2520).
    final last = segs.last;
    final slash = last.lastIndexOf('/');
    final name = slash >= 0 ? last.substring(slash + 1) : last;
    return name.isEmpty ? 'Video' : name;
  }

  /// Builds the player route for [uri]. Registered by the
  /// composition root (core/di) with the features/player builder;
  /// core/share itself must not import the player screen (audit
  /// R19 layer gate). Null until boot wiring runs.
  static Route<void> Function(Uri uri, {RouteSettings? settings})?
      routeBuilder;

  /// The player route for exactly this one file, via [routeBuilder].
  static Route<void> route(Uri uri, {RouteSettings? settings}) {
    final builder = routeBuilder;
    if (builder == null) {
      throw StateError(
        'LocalVideoLink.routeBuilder not registered: boot wiring '
        '(core/di) must register the features/player builder first',
      );
    }
    return builder(uri, settings: settings);
  }
}
