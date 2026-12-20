import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../core/collections/dedupe.dart';
import '../../core/collections/reconcile_order.dart';
import '../../core/collections/stable_sort.dart';
import '../../core/hive/hive_key.dart';
import '../../core/network/public_https_url.dart';
import '../../core/profiles/profile_scope.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'transfer_protocol.dart';

part 'transfer_payload_clean.dart';
part 'transfer_payload_validate.dart';
part 'transfer_payload_merge.dart';
part 'transfer_payload_adult_markers.dart';
part 'transfer_payload_write_validation.dart';

/// Payload construction, receiver-side validation, and the pure merge
/// plan for LAN device transfer.
///
/// Scope of v1, stated honestly in the UI: the selected profile's
/// library/history/reading rows, the profile definition itself
/// (without any PIN or hash — a transferred profile arrives unlocked
/// and the receiver may lock it locally), and an explicit per-key
/// allowlist of harmless settings. Extension/source bundles are NOT
/// in v1: repo URLs from a peer are a supply-chain decision, so
/// sources stay a separate, deliberate install on the new device.
/// Credentials of every kind are excluded by construction (allowlist
/// building) and refused on receipt (forbidden-field scan), so a
/// crafted payload cannot smuggle tokens into the receiver either.
const int transferPayloadVersion = 1;
const String transferPayloadKind = 'hutatsu-transfer';

/// Caps that keep a hostile or broken peer from exhausting the
/// receiver: rows per collection, total rows, string length, and
/// JSON nesting depth.
const int transferMaxRowsPerCollection = 50000;
const int transferMaxTotalRows = 100000;
const int transferMaxStringLength = 16384;
const int transferMaxDepth = 12;

/// Settings that may move, per box and per key. Anything not listed —
/// incognito (`privacy_prefs`), domain overrides, DNS, external
/// player package, extension auto-update, source order, profile
/// definitions via settings — never leaves the sender and is dropped
/// (and counted) if a crafted payload contains it.
const Map<String, Set<String>> transferSettingsAllowlist = {
  'playback_prefs': {
    'defaultQuality',
    'defaultCategory',
    'autoplayNext',
    'autoplayTrailer',
    'trailerHd',
    'defaultSpeed',
    'seekSeconds',
    'tvSeekSeconds',
    'seekButtons',
    'keepScreenOn',
    'playerOrientation',
    'portraitVideoEdgeToEdge',
    'inAppMiniPlayer',
    'autoPip',
    'autoResume',
    'askOnJump',
    'autoAddToMyList',
    'closeConfirmation',
    'gestureControls',
    'swipeSeek',
  },
  'theme_prefs': {
    'accent',
    'amoled',
    'materialYou',
    'adaptiveColour',
    'posterAccent',
    'titleLogo',
    'backgroundColour',
  },
  'locale_prefs': {'locale'},
  'reader_prefs': {
    'fontSize',
    'lineHeight',
    'theme',
    'marginWidth',
    'direction',
    'paperPageTurn',
    'background',
    'showPageNumber',
    'keepScreenOn',
    'fullscreen',
    'volumeKeyPaging',
    'invertVolumeKeys',
    'overscrollChapter',
    'letterSpacing',
    'wordSpacing',
    'autoWebtoon',
    'novelBgOpacity',
    'autoScrollSpeedScale',
    'preloadCount',
    'readingMode',
    'fitMode',
    'mangaBackground',
    'doublePageLandscape',
    'cropBorders',
    'webtoonPageGap',
    'colorFilter',
    'customColorFilter',
    'customFilterColor',
    'customFilterBlend',
    'brightness',
    'orientation',
    'fontFamily',
    'textAlignJustify',
    'paragraphSpacing',
    'novelPaginated',
    'novelPaperPageTurn',
    'textDirection',
  },
  'nav_prefs': {'tabs', 'start', 'keepDockExpanded', 'style'},
  'ui_prefs': {'listAnimStyle'},
  'search_view_prefs': {'layout', 'sort'},
};

/// Profile fields that may move. No PIN, hash, recovery code, or lock
/// state exists in this list, by design.
const Set<String> transferProfileFields = {
  'id',
  'name',
  'bio',
  'avatar',
  'isKids',
  'photoUrl',
  'coverUrl',
  'accentColor',
  'materialYou',
  'amoled',
};

/// Normalized (lowercase, spaces/symbols removed) key names that must never
/// appear anywhere in a transfer payload, at any depth.
const Set<String> transferForbiddenKeys = {
  'accesstoken',
  'refreshtoken',
  'idtoken',
  'session',
  'supabasesession',
  'authcache',
  'authorization',
  'bearer',
  'cookie',
  'cookies',
  'setcookie',
  'password',
  'passwd',
  'pin',
  'pinhash',
  'recoverycode',
  'secret',
  'qrsecret',
  'pairpin',
  'clienttoken',
  'rememberedtoken',
  'privatekey',
  'apikey',
  'clientsecret',
  'userconfig',
  'providersettings',
  'discord',
  'downloadprefs',
  'trustpin',
  'fcmtoken',
  'pushtoken',
  'deviceid',
};

/// Normalization removes every non-alphanumeric character, so
/// `access token`, `access.token`, `cover-headers`, and
/// `cover headers` cannot slip past the forbidden scan by
/// respelling a credential field with spaces or symbols.
String _normalizeKey(String key) =>
    _foldMarkerText(key).replaceAll(RegExp(r'[^a-z0-9]'), '');

/// Recursive forbidden-field scan used by tests (bait stores) and by
/// receiver validation. Returns the offending normalized keys found.
Set<String> scanForbiddenTransferKeys(Object? node, [int depth = 0]) {
  final found = <String>{};
  if (depth > transferMaxDepth) return found;
  if (node is Map) {
    for (final entry in node.entries) {
      final key = _normalizeKey('${entry.key}');
      if (transferForbiddenKeys.contains(key)) found.add(key);
      found.addAll(scanForbiddenTransferKeys(entry.value, depth + 1));
    }
  } else if (node is List) {
    for (final item in node) {
      found.addAll(scanForbiddenTransferKeys(item, depth + 1));
    }
  }
  return found;
}


