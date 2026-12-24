import '../app_intents/app_intent_link.dart';
import 'android_share_intent.dart';
import 'share_inbox.dart';
import 'share_link.dart';

/// Android share-target (Audit Skills B1): `ACTION_SEND` with
/// `text/plain` only. The manifest deliberately does not claim
/// http/https VIEW (that would put Hutatsu in every web-link
/// chooser) and no file/stream extra is ever read.
///
/// Native code only parks the capped text; every decision is
/// re-made here in Dart under the same live [ShareGate] as the
/// iOS share inbox (ronde 75):
/// * identity not loaded -> defer, payload stays parked native;
/// * Opted out -> discard, generic notice, no title leak;
/// * incognito -> search-only preview, never save, and a Hutatsu
///   title link previews generically (no title shown);
/// * a web URL is never fetched — preview shows the canonical
///   form (userinfo/tracking/secret params stripped) and the
///   user confirms Search or Save explicitly;
/// * plain text previews sanitized and confirms into Search;
/// * a Hutatsu link confirms into Detail through the existing
///   open-link gate (incognito verdicts unchanged).
enum AndroidShareVerdict { deferIdentity, discard, preview }

enum AndroidShareKind { hutatsuTitle, webUrl, searchText }

/// One parked share as handed over by the native bridge.
class AndroidShareItem {
  const AndroidShareItem({required this.value, required this.createdAtMs});

  final String value;
  final int createdAtMs;

  static const int maxPending = 5;

  /// Parses the bridge payload: malformed/oversize entries drop,
  /// exact duplicates collapse, oldest first, capped. Native
  /// caps are re-checked, never trusted.
  static List<AndroidShareItem> parsePending(Object? raw) {
    if (raw is! List) return const [];
    final seen = <String>{};
    final items = <AndroidShareItem>[];
    for (final entry in raw) {
      if (entry is! Map) continue;
      // Wave10 B1 unify (box1 validation): stream/oversize/mime
      // refusal flags drop the entry whole, never partially.
      if (entry['hasStream'] == true || entry['oversize'] == true) {
        continue;
      }
      final mime = entry['mime'];
      if (mime != null &&
          (mime is! String ||
              mime.split(';').first.trim().toLowerCase() != 'text/plain')) {
        continue;
      }
      final value = entry['value'];
      if (value is! String || value.trim().isEmpty) continue;
      if (value.length > ShareInboxItem.maxUrlLength) continue;
      final trimmed = value.trim();
      if (!seen.add(trimmed)) continue;
      final created = entry['createdAtMs'];
      items.add(
        AndroidShareItem(
          value: trimmed,
          // A corrupt bridge timestamp must never kill the whole
          // pending list: non-finite toInt() throws, and a negative
          // value would poison the oldest-first order. Fail closed
          // to 0 per item; legitimate values pass through exact.
          createdAtMs: (created is num && created.isFinite && created >= 0)
              ? created.toInt()
              : 0,
        ),
      );
      if (items.length >= maxPending) break;
    }
    items.sort((a, b) => a.createdAtMs.compareTo(b.createdAtMs));
    return items;
  }
}

/// Session dedupe key: the same share re-delivered on warm start
/// (or cold + resume) must not preview twice.
String androidShareDedupeKey(String value) =>
    value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

/// Extracts the first shareable URL token from shared text such
/// as "Title https://example.com/x" (browsers share that shape).
/// Only http/https and hutatsu://open tokens qualify; anything
/// else stays plain text. Trailing sentence punctuation is not
/// part of the URL. Returns null when no URL token exists.
String? extractSharedUrl(String value) {
  for (final token in value.split(RegExp(r'\s+'))) {
    var candidate = token.trim();
    while (candidate.isNotEmpty && "([{“‘".contains(candidate[0])) {
      candidate = candidate.substring(1);
    }
    while (candidate.isNotEmpty &&
        '.,;:!?)\u201d\u2019'.contains(candidate[candidate.length - 1])) {
      candidate = candidate.substring(0, candidate.length - 1);
    }
    final lower = candidate.toLowerCase();
    if (lower.startsWith('https://') ||
        lower.startsWith('http://') ||
        lower.startsWith('hutatsu://open')) {
      return candidate;
    }
  }
  return null;
}

/// What the confirmation dialog may offer for one share.
class AndroidSharePreview {
  const AndroidSharePreview({
    required this.kind,
    required this.previewText,
    required this.canSearch,
    required this.canSave,
    required this.canOpen,
    this.query,
    this.saveUrl,
    this.target,
  });

  final AndroidShareKind kind;

  /// Sanitized, capped text safe to show. Empty means show a
  /// generic label instead (incognito title link).
  final String previewText;
  final bool canSearch;
  final bool canSave;
  final bool canOpen;
  final String? query;
  final String? saveUrl;
  final ShareTarget? target;
}

const int _previewCap = 160;

String _capPreview(String text) {
  final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  return clean.length <= _previewCap
      ? clean
      : '${clean.substring(0, _previewCap - 1)}\u2026';
}

/// Gate verdict before any preview is built. Opt-out
/// discard without the payload ever reaching a dialog.
AndroidShareVerdict androidShareVerdict(ShareGate gate) {
  if (!gate.identityLoaded) return AndroidShareVerdict.deferIdentity;
  if (!gate.optedIn) return AndroidShareVerdict.discard;
  return AndroidShareVerdict.preview;
}

/// Builds the preview for [item] under [gate], or null when the
/// payload has nothing usable (blocked scheme, oversize text,
/// empty after sanitizing). Pure: no fetch, no navigation, no
/// persistence. Callers must check [androidShareVerdict] first.
AndroidSharePreview? buildAndroidSharePreview(
  AndroidShareItem item,
  ShareGate gate,
) {
  if (androidShareVerdict(gate) != AndroidShareVerdict.preview) return null;
  final extracted = extractSharedUrl(item.value);
  final value = extracted ?? item.value;

  final hutatsu = hutatsuLinkTarget(value);
  if (hutatsu != null) {
    return AndroidSharePreview(
      kind: AndroidShareKind.hutatsuTitle,
      // Incognito: the title itself is not shown back.
      previewText: gate.incognito ? '' : _capPreview(hutatsu.item.title),
      canSearch: false,
      canSave: false,
      canOpen: true,
      target: hutatsu,
    );
  }

  // Dangerous/non-web schemes are discarded whole, never
  // reinterpreted as a search query (same list as classify).
  final lower = value.toLowerCase();
  const blockedSchemes = [
    'javascript:', 'data:', 'file:', 'ftp:', 'blob:',
    'about:', 'chrome:', 'intent:', 'market:', 'tel:',
    'sms:', 'mailto:', 'vbscript:',
  ];
  if (blockedSchemes.any(lower.startsWith)) return null;

  final canonical = canonicalSavedUrl(value);
  if (canonical != null) {
    // Wave10 B1 unify (box1 host validation): loopback/LAN/
    // credential-bearing URLs are refused, never saved/shown.
    final uri = Uri.tryParse(value);
    if (uri != null &&
        (uri.userInfo.isNotEmpty || isLocalOrPrivateShareHost(uri.host))) {
      return null;
    }
    final searchDecision = classifyShareItem(
      ShareInboxItem(
        id: 'android-share',
        value: canonical,
        action: ShareAction.search,
        createdAtMs: item.createdAtMs,
      ),
      gate,
    );
    final query = searchDecision is ShareSearch ? searchDecision.query : null;
    return AndroidSharePreview(
      kind: AndroidShareKind.webUrl,
      // Canonical form only: secrets/userinfo never preview.
      previewText: _capPreview(canonical),
      canSearch: query != null,
      canSave: !gate.incognito,
      canOpen: false,
      query: query,
      saveUrl: gate.incognito ? null : canonical,
    );
  }

  if (item.value.length > ShareInboxItem.maxTextLength) return null;
  final query = AppIntentLinks.sanitizeQuery(item.value);
  if (query == null) return null;
  return AndroidSharePreview(
    kind: AndroidShareKind.searchText,
    previewText: _capPreview(query),
    canSearch: true,
    canSave: false,
    canOpen: false,
    query: query,
  );
}
