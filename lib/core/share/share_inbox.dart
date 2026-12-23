import 'package:flutter/widgets.dart' show WidgetsBinding;

import '../../l10n/app_localizations.dart';
import '../../l10n/app_localizations_en.dart';
import '../app_intents/app_intent_link.dart';
import '../locale/locale_controller.dart';
import '../environment.dart';
import '../models/media_item.dart';
import 'share_link.dart';

/// iOS Share Extension inbox (ronde 75). The extension can only
/// write capped payloads into the App Group inbox and open the
/// bare `hutatsu://share` link — no query, so nothing in the link
/// itself can name a title, URL or screen. Dart picks the inbox
/// up on init and on every resume and classifies each item here,
/// under gates re-checked live in Dart (the extension's
/// acceptMode snapshot is advisory; this side decides):
///
/// * Incognito: search only — a "save" item is discarded, never
///   persisted under a mode that promises no traces.
/// * Identity not loaded / unknown: saving fails closed (the
///   caller defers pickup until identity loads, so nothing is
///   saved under the wrong profile; search is not forced either).
/// * Opted out in Privacy settings: everything is discarded.
///
/// Classification of an accepted item:
/// * A Hutatsu link (`hutatsu://open?…` or the site `/open/` URL)
///   opens Detail through the existing open-link gate.
/// * Plain text becomes a sanitized search query.
/// * Any other web URL is saved to [SavedLinksStore] — canonical
///   form only (tracking parameters and userinfo stripped). The
///   URL is NEVER fetched: no title scraping, no preview, no
///   Spotlight indexing of saved links.
enum ShareAction { search, save }

/// What the extension may offer, snapshotted into the App Group
/// by Dart so the share sheet itself can refuse early. Unknown /
/// missing snapshot = [searchOnly]: saving fails closed.
enum ShareAcceptMode { full, searchOnly, none }

/// Live gate for share pickup, read at pickup time in Dart.
class ShareGate {
  const ShareGate({
    this.identityLoaded = false,
    this.incognito = false,
    this.optedIn = true,
    this.identityKey = '',
  });

  final bool identityLoaded;
  final bool incognito;

  /// Privacy opt-out (default on).
  final bool optedIn;

  /// Owner+profile identity this gate was read under (fix H4).
  /// Two adult profiles share every other field, so without the
  /// key a mid-pickup profile switch was invisible and the rest
  /// of the inbox saved under the new profile.
  final String identityKey;

  /// The mode Dart snapshots for the extension UI. An unloaded
  /// identity snapshots as search-only, never full.
  ShareAcceptMode get acceptMode {
    if (!optedIn) return ShareAcceptMode.none;
    if (incognito || !identityLoaded) return ShareAcceptMode.searchOnly;
    return ShareAcceptMode.full;
  }

  /// Whether an item with [action] may be processed at all.
  /// Opt-out discards everything; incognito and unknown
  /// identity discard saves (fail-closed). No age gate:
  /// profile kind never blocks share pickup (owner order).
  bool allows(ShareAction action) {
    if (!optedIn) return false;
    if (!identityLoaded) return false;
    if (incognito && action == ShareAction.save) return false;
    return true;
  }
}

/// Whether a pickup that started under [start] may keep going
/// under the live gate [live] (fix H4): any identity change —
/// including adult profile A -> adult profile B, which flips no
/// other field — or gate flip discards the rest of the inbox
/// rather than saving/searching under the new identity.
bool sharePickupStillValid(ShareGate start, ShareGate live) =>
    live.identityLoaded &&
    live.identityKey == start.identityKey &&
    live.incognito == start.incognito &&
    live.optedIn == start.optedIn;

/// How long a Dart-written acceptMode snapshot may be trusted by
/// the extension (fix M5). Dart re-syncs on init/resume/identity
/// change, so a snapshot older than this means the app has not
/// run since — the profile behind a stale `full` may no longer
/// be the active one, and saving must fail closed again.
const Duration shareAcceptModeMaxAge = Duration(hours: 24);

/// The acceptMode the extension may act on for a snapshot
/// written at [writtenAtMs] read at [nowMs] (fix M5, mirrored in
/// ShareViewController): an expired, missing or future-dated
/// `full` degrades to searchOnly; `none`/`searchOnly` never
/// upgrade with age.
ShareAcceptMode effectiveShareAcceptMode(
  ShareAcceptMode mode, {
  required int? writtenAtMs,
  required int nowMs,
}) {
  if (mode != ShareAcceptMode.full) return mode;
  if (writtenAtMs == null || writtenAtMs <= 0) {
    return ShareAcceptMode.searchOnly;
  }
  final ageMs = nowMs - writtenAtMs;
  if (ageMs < 0 || ageMs > shareAcceptModeMaxAge.inMilliseconds) {
    return ShareAcceptMode.searchOnly;
  }
  return ShareAcceptMode.full;
}

/// One capped inbox payload as written by the extension.
class ShareInboxItem {
  const ShareInboxItem({
    required this.id,
    required this.value,
    required this.action,
    required this.createdAtMs,
  });

  final String id;

  /// URL string or plain text, already capped by the extension
  /// and re-capped here (native caps are not trusted).
  final String value;
  final ShareAction action;
  final int createdAtMs;

  static const int maxUrlLength = 2048;
  static const int maxTextLength = 500;
  static const int maxInboxItems = 20;

  /// Parses one raw bridge map, or null when malformed/oversize.
  static ShareInboxItem? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final value = raw['value'];
    final action = raw['action'];
    final created = raw['createdAtMs'];
    if (id is! String || id.isEmpty || id.length > 64) return null;
    if (value is! String || value.trim().isEmpty) return null;
    if (value.length > maxUrlLength) return null;
    final parsedAction = switch (action) {
      'search' => ShareAction.search,
      'save' => ShareAction.save,
      _ => null,
    };
    if (parsedAction == null) return null;
    return ShareInboxItem(
      id: id,
      value: value.trim(),
      action: parsedAction,
      createdAtMs: created is num ? created.toInt() : 0,
    );
  }

  /// Parses the whole inbox: malformed entries dropped, deduped
  /// by value+action (the extension dedupes too; re-check here),
  /// oldest first, capped.
  static List<ShareInboxItem> parseInbox(Object? raw) =>
      parseInboxReport(raw).items;

  /// AY78: parse with a receipt — malformed/oversize entries
  /// are counted, never silently dropped, so the caller can
  /// show one generic blocked toast without payload content.
  static ({List<ShareInboxItem> items, int dropped}) parseInboxReport(
    Object? raw,
  ) {
    if (raw is! List) return (items: const [], dropped: 0);
    final seen = <String>{};
    final items = <ShareInboxItem>[];
    var dropped = 0;
    for (final entry in raw) {
      final item = fromMap(entry);
      if (item == null) {
        dropped++;
        continue;
      }
      if (!seen.add('${item.action.name}|${item.value}')) continue;
      items.add(item);
      if (items.length >= maxInboxItems) break;
    }
    items.sort((a, b) {
      final byTime = a.createdAtMs.compareTo(b.createdAtMs);
      return byTime != 0 ? byTime : a.id.compareTo(b.id);
    });
    return (items: items, dropped: dropped);
  }
}

/// What Dart should do with one accepted item.
sealed class ShareDecision {
  const ShareDecision();
}

/// Open Detail for a Hutatsu link (existing gate applies).
/// Carries the whole [ShareTarget] so an exact-episode link
/// shared into the inbox still lands on that episode.
final class ShareOpenDetail extends ShareDecision {
  const ShareOpenDetail(this.target);
  final ShareTarget target;
  MediaItem get item => target.item;
}

/// Open Search with a sanitized query.
final class ShareSearch extends ShareDecision {
  const ShareSearch(this.query);
  final String query;
}

/// Persist a canonical web URL in SavedLinksStore.
final class ShareSaveLink extends ShareDecision {
  const ShareSaveLink(this.url);
  final String url;
}

/// Why a share was dropped. Generic classes only — never
/// payload, profile, or which exact check failed (AY78
/// receipt: one localized blocked toast for all of them).
enum ShareDiscardReason { gate, blockedScheme, oversize, emptyQuery }

/// Drop the item (gate, malformed, or nothing usable).
final class ShareDiscard extends ShareDecision {
  const ShareDiscard([this.reason = ShareDiscardReason.gate]);
  final ShareDiscardReason reason;
}

const _trackingParams = {
  'fbclid',
  'gclid',
  'dclid',
  'msclkid',
  'mc_cid',
  'mc_eid',
  'igshid',
  'ref_src',
  'ref_url',
  '_ga',
  'yclid',
  'twclid',
};

/// Query keys that carry a secret and must never persist in a
/// saved link (fix M3): exact names after normalizing case and
/// `-`/`_` away, plus any key containing a secret marker
/// (`csrf_token`, `x-api-key`, `client_secret`, `auth_key`,
/// `session_key`, `x-jwt`, `hmac_sha256`, ...). Short markers
/// that hide inside benign words stay exact-only (`pwd`,
/// `sign` — `design` is not a signature — `access_key`,
/// `x-sig`). A saved link is shown, copied and kept per
/// profile — a token in it would outlive the session it
/// belonged to.
const _secretParams = {
  'auth',
  'authorization',
  'sig',
  'signature',
  'key',
  'session',
  'sessionid',
  'sid',
  'otp',
  'credential',
  'credentials',
  'code',
  'pwd',
  'sign',
  'accesskey',
  'xsig',
};

/// Benign keys that contain the `auth` marker: who wrote the
/// page is page identity, not a credential. Exact names only,
/// checked after the hard markers so `author_token` still
/// strips; `author_key` falls to the `auth` marker below.
const _authorParams = {'author', 'authors', 'authorid', 'authorname'};

bool _isSecretParam(String key) {
  final normalized = key.toLowerCase().replaceAll(RegExp(r'[-_]'), '');
  if (_secretParams.contains(normalized)) return true;
  if (normalized.contains('token') ||
      normalized.contains('secret') ||
      normalized.contains('password') ||
      normalized.contains('passwd') ||
      normalized.contains('apikey') ||
      normalized.contains('privatekey') ||
      normalized.contains('signature') ||
      normalized.contains('bearer') ||
      normalized.contains('jwt') ||
      normalized.contains('hmac')) {
    return true;
  }
  if (_authorParams.contains(normalized)) return false;
  return normalized.contains('auth') || normalized.contains('session');
}

/// Canonical form of a web URL for saving, or null when it is not
/// a plain http/https URL. Strips userinfo (credentials must
/// never persist), the fragment, tracking parameters (`utm_*`
/// and known click ids) and secret parameters (fix M3: token /
/// api_key / auth / session / bearer / jwt / hmac / signature
/// family plus exact pwd / sign / access_key / x-sig,
/// duplicates included, benign `author` kept); lowercases
/// scheme/host and drops default ports.
/// Duplicate non-secret parameters keep their distinct values
/// (`?a=1&a=2` identifies a different page than `?a=2`), exact
/// duplicate pairs collapse to one. The path/query that identify
/// the page stay. Never fetched — this is string surgery only.
String? canonicalSavedUrl(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null) return null;
  if (uri.scheme != 'http' && uri.scheme != 'https') return null;
  if (uri.host.isEmpty) return null;
  final params = <String, List<String>>{};
  final seenPairs = <String>{};
  for (final e in uri.queryParametersAll.entries) {
    final key = e.key.toLowerCase();
    if (key.startsWith('utm_') ||
        _trackingParams.contains(key) ||
        _isSecretParam(e.key)) {
      continue;
    }
    for (final value in e.value) {
      if (!seenPairs.add('${e.key}\u0000$value')) continue;
      params.putIfAbsent(e.key, () => []).add(value);
    }
  }
  final isDefaultPort =
      (uri.scheme == 'https' && uri.port == 443) ||
      (uri.scheme == 'http' && uri.port == 80);
  final out = Uri(
    scheme: uri.scheme.toLowerCase(),
    host: uri.host.toLowerCase(),
    port: uri.hasPort && !isDefaultPort ? uri.port : null,
    path: uri.path.isEmpty ? '/' : uri.path,
    queryParameters: params.isEmpty ? null : params,
  );
  final text = out.toString();
  return text.length <= ShareInboxItem.maxUrlLength ? text : null;
}

/// A Hutatsu title link in either shape: `hutatsu://open?…`
/// (legacy scheme too, via [ShareLink.parse]) or the site
/// `/open/` https URL carrying the same query. Anything else is
/// not a Hutatsu link, however similar it looks.
ShareTarget? hutatsuLinkTarget(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null) return null;
  final direct = ShareLink.parseTarget(uri);
  if (direct != null) return direct;
  final site = Uri.parse(Environment.siteOpenUrl);
  final isSiteOpen =
      uri.scheme == 'https' &&
      uri.host == site.host &&
      (uri.path == '/open/' || uri.path == '/open') &&
      uri.userInfo.isEmpty &&
      !uri.hasPort;
  if (!isSiteOpen) return null;
  // Rebuild through queryParametersAll so a duplicated identity
  // parameter stays duplicated and parseTarget can refuse it,
  // instead of queryParameters silently collapsing it first.
  return ShareLink.parseTarget(
    Uri(
      scheme: Environment.openLinkScheme,
      host: Environment.openLinkHost,
      queryParameters: uri.queryParametersAll,
    ),
  );
}

MediaItem? hutatsuLinkItem(String raw) => hutatsuLinkTarget(raw)?.item;

/// Classifies one item under [gate]. Pure: navigation and
/// persistence happen in the caller, fetching never happens.
ShareDecision classifyShareItem(ShareInboxItem item, ShareGate gate) {
  if (!gate.allows(item.action)) return const ShareDiscard();
  final value = item.value;
  final hutatsu = hutatsuLinkTarget(value);
  if (hutatsu != null) return ShareOpenDetail(hutatsu);
  // Dangerous/non-web schemes are discarded whole, never
  // reinterpreted as a search query. (A title like "Re:Zero"
  // has no such scheme prefix and still searches fine.)
  final lower = value.toLowerCase();
  const blockedSchemes = [
    'javascript:', 'data:', 'file:', 'ftp:', 'blob:',
    'about:', 'chrome:', 'intent:', 'market:', 'tel:',
    'sms:', 'mailto:', 'vbscript:',
  ];
  if (blockedSchemes.any(lower.startsWith)) {
    return const ShareDiscard(ShareDiscardReason.blockedScheme);
  }
  final canonical = canonicalSavedUrl(value);
  if (canonical != null) {
    // A web URL the user asked to search: search its host/path
    // words, never fetch it. Saving stores the canonical form.
    if (item.action == ShareAction.save) return ShareSaveLink(canonical);
    final query = AppIntentLinks.sanitizeQuery(
      Uri.parse(canonical).pathSegments.join(' ').replaceAll(
        RegExp(r'[-_]+'),
        ' ',
      ),
    );
    return query == null
        ? const ShareDiscard(ShareDiscardReason.emptyQuery)
        : ShareSearch(query);
  }
  // Plain text (capped tighter than URLs): search, sanitized.
  // Text asked to be "saved" has no URL to save; searching it is
  // the honest interpretation of the share-sheet intent.
  // AY78 one fate for long text: search the head, capped —
  // never whole-discard what classification promised to use.
  final head = value.length > ShareInboxItem.maxTextLength
      ? value.substring(0, ShareInboxItem.maxTextLength)
      : value;
  final query = AppIntentLinks.sanitizeQuery(head);
  return query == null
      ? const ShareDiscard(ShareDiscardReason.emptyQuery)
      : ShareSearch(query);
}

/// Localized share toast, resolved in Dart (12 ARB files).
class ShareLabels {
  const ShareLabels({required this.linkSaved, required this.blocked});
  final String linkSaved;

  /// Generic refusal for a share the gate or validator turned
  /// away. Deliberately says nothing about the shared content,
  /// the profile, or which check failed — an
  /// opt-out and a malformed payload all read the same.
  final String blocked;

  factory ShareLabels.current() {
    try {
      final locale =
          LocaleController.locale ??
          WidgetsBinding.instance.platformDispatcher.locale;
      final l10n = lookupAppLocalizations(locale);
      return ShareLabels(
        linkSaved: l10n.savedLinkSaved,
        blocked: l10n.statsShareBlocked,
      );
    } catch (_) {
      final en = AppLocalizationsEn();
      return ShareLabels(
        linkSaved: en.savedLinkSaved,
        blocked: en.statsShareBlocked,
      );
    }
  }
}
