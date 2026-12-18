import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart' show LogicalKeyboardKey;

/// Declarative TV remote / D-pad plugin seam (plugin queue P15).
///
/// A TV remote plugin is data, never code: a small JSON document that may
/// only (a) map extra remote keys to a closed allowlist of host actions,
/// (b) ask for slower key repeat, and (c) ask for focus-memory / edge-wrap
/// / a larger focus highlight. Nothing here executes third-party code,
/// fetches anything, or accepts credentials.
///
/// Remote invariants are fail-closed and cannot be weakened by a plugin:
/// - the core keys (OK/select/enter, Back/goBack/escape and the four
///   D-pad arrows) are not in the mappable key set at all, so a plugin
///   can never remap, swallow or disable them and trap the user;
/// - actions are a closed enum of playback/navigation intents. There is
///   deliberately no exit, delete, purchase, open-URL or text-input
///   action, so a mapping cannot smuggle one in;
/// - repeat settings only ever slow repeat down relative to the user's
///   own setting (see [HutatsuTvRemotePluginPlan.effectiveRepeat]), so a
///   plugin cannot turn a held key into a seek/scroll cannon;
/// - the focus highlight scale is a floor of at least 1.0, never a shrink.
///
/// Parsing is strict: unknown fields, duplicate keys, credential-looking
/// keys, non-declarative runtimes, ungranted capabilities, Kids/incognito
/// profiles, an unloaded identity, or a plugin that is not enabled for
/// the profile all reject. The host interprets a validated plan; this
/// file never installs a key handler itself.
enum HutatsuTvRemotePluginCapability {
  keyMap('tv.keyMap'),
  repeat('tv.repeat'),
  focus('tv.focus');

  const HutatsuTvRemotePluginCapability(this.wireName);
  final String wireName;

  static HutatsuTvRemotePluginCapability? fromWire(String value) {
    for (final capability in values) {
      if (capability.wireName == value) return capability;
    }
    return null;
  }
}

/// Extra remote keys a plugin may map. Core OK/Back/arrow keys are absent
/// on purpose: they always keep their host meaning.
enum HutatsuTvRemoteKey {
  mediaPlayPause('mediaPlayPause', LogicalKeyboardKey.mediaPlayPause),
  mediaPlay('mediaPlay', LogicalKeyboardKey.mediaPlay),
  mediaPause('mediaPause', LogicalKeyboardKey.mediaPause),
  mediaStop('mediaStop', LogicalKeyboardKey.mediaStop),
  mediaTrackNext('mediaTrackNext', LogicalKeyboardKey.mediaTrackNext),
  mediaTrackPrevious(
    'mediaTrackPrevious',
    LogicalKeyboardKey.mediaTrackPrevious,
  ),
  mediaRewind('mediaRewind', LogicalKeyboardKey.mediaRewind),
  mediaFastForward('mediaFastForward', LogicalKeyboardKey.mediaFastForward),
  mediaSkipForward('mediaSkipForward', LogicalKeyboardKey.mediaSkipForward),
  mediaSkipBackward(
    'mediaSkipBackward',
    LogicalKeyboardKey.mediaSkipBackward,
  ),
  channelUp('channelUp', LogicalKeyboardKey.channelUp),
  channelDown('channelDown', LogicalKeyboardKey.channelDown),
  guide('guide', LogicalKeyboardKey.guide),
  info('info', LogicalKeyboardKey.info),
  colorRed('colorRed', LogicalKeyboardKey.colorF0Red),
  colorGreen('colorGreen', LogicalKeyboardKey.colorF1Green),
  colorYellow('colorYellow', LogicalKeyboardKey.colorF2Yellow),
  colorBlue('colorBlue', LogicalKeyboardKey.colorF3Blue),
  pageUp('pageUp', LogicalKeyboardKey.pageUp),
  pageDown('pageDown', LogicalKeyboardKey.pageDown);

  const HutatsuTvRemoteKey(this.wireName, this.logicalKey);
  final String wireName;
  final LogicalKeyboardKey logicalKey;

  static HutatsuTvRemoteKey? fromWire(String value) {
    for (final key in values) {
      if (key.wireName == value) return key;
    }
    return null;
  }

  static HutatsuTvRemoteKey? fromLogicalKey(LogicalKeyboardKey key) {
    for (final candidate in values) {
      if (candidate.logicalKey == key) return candidate;
    }
    return null;
  }
}

/// Closed allowlist of host actions a mapped key may request. Playback and
/// in-app navigation only; nothing destructive, commercial or external.
enum HutatsuTvRemoteAction {
  playPause('playPause'),
  play('play'),
  pause('pause'),
  stop('stop'),
  seekForward('seekForward'),
  seekBackward('seekBackward'),
  next('next'),
  previous('previous'),
  toggleSubtitles('toggleSubtitles'),
  toggleAudioTrack('toggleAudioTrack'),
  showInfo('showInfo'),
  showGuide('showGuide'),
  pageUp('pageUp'),
  pageDown('pageDown');

  const HutatsuTvRemoteAction(this.wireName);
  final String wireName;

  static HutatsuTvRemoteAction? fromWire(String value) {
    for (final action in values) {
      if (action.wireName == value) return action;
    }
    return null;
  }
}

enum HutatsuTvRemotePluginReject {
  identityNotLoaded,
  kidsProfile,
  incognito,
  notEnabledForProfile,
  tooLarge,
  malformed,
  duplicateKey,
  unknownField,
  credentialField,
  badRuntime,
  badKind,
  badSchemaVersion,
  badId,
  badName,
  badVersion,
  badCapability,
  capabilityMismatch,
  capabilityNotGranted,
  badKeyMap,
  badRepeat,
  badFocus,
  emptyPlan,
}

/// Caller-supplied gate context. Every field defaults to the closed state,
/// so a caller that forgets to fill it in gets a rejection, not a plan.
class HutatsuTvRemotePluginContext {
  const HutatsuTvRemotePluginContext({
    this.identityLoaded = false,
    this.isKidsProfile = true,
    this.incognito = true,
    this.enabledForProfile = false,
    this.grantedCapabilities = const {},
  });

  final bool identityLoaded;
  final bool isKidsProfile;
  final bool incognito;
  final bool enabledForProfile;
  final Set<HutatsuTvRemotePluginCapability> grantedCapabilities;
}

/// Requested key-repeat timing. Both values are floors: the host applies
/// the slower of the user's setting and the plugin's request.
class HutatsuTvRemoteRepeatPlan {
  const HutatsuTvRemoteRepeatPlan({
    required this.initialDelayMs,
    required this.intervalMs,
  });

  final int initialDelayMs;
  final int intervalMs;
}

/// Focus behaviour a plugin may request. Flags only add memory/wrap; the
/// highlight scale only grows.
class HutatsuTvRemoteFocusPlan {
  const HutatsuTvRemoteFocusPlan({
    this.rememberFocus = false,
    this.wrapEdges = false,
    this.highlightScaleFloor,
  });

  final bool rememberFocus;
  final bool wrapEdges;

  /// Minimum focus-highlight scale, 1.0–1.5, or null when not requested.
  final double? highlightScaleFloor;

  bool get isEmpty =>
      !rememberFocus && !wrapEdges && highlightScaleFloor == null;
}

/// Immutable, validated TV remote plan. Only the parser can create one.
class HutatsuTvRemotePluginPlan {
  HutatsuTvRemotePluginPlan._({
    required this.id,
    required this.name,
    required this.version,
    required Set<HutatsuTvRemotePluginCapability> capabilities,
    required Map<HutatsuTvRemoteKey, HutatsuTvRemoteAction> keyMap,
    required this.repeat,
    required this.focus,
  })  : capabilities = Set.unmodifiable(capabilities),
        keyMap = Map.unmodifiable(keyMap);

  final String id;
  final String name;
  final String version;
  final Set<HutatsuTvRemotePluginCapability> capabilities;

  /// Extra-key mappings; empty when the keyMap capability was not used.
  final Map<HutatsuTvRemoteKey, HutatsuTvRemoteAction> keyMap;
  final HutatsuTvRemoteRepeatPlan? repeat;
  final HutatsuTvRemoteFocusPlan? focus;

  /// Action requested for [key], or null when unmapped. Core OK/Back and
  /// arrow keys are not [HutatsuTvRemoteKey] values, so they can never
  /// resolve to a plugin action here.
  HutatsuTvRemoteAction? actionFor(HutatsuTvRemoteKey key) => keyMap[key];

  /// Action requested for a physical [key], or null for core/unmapped
  /// keys. The host must still run its own core-key handling first.
  HutatsuTvRemoteAction? actionForLogicalKey(LogicalKeyboardKey key) {
    final remoteKey = HutatsuTvRemoteKey.fromLogicalKey(key);
    if (remoteKey == null) return null;
    return keyMap[remoteKey];
  }

  /// Repeat timing the host should apply: never faster than the user's
  /// own [userInitialDelayMs]/[userIntervalMs]. Invalid user values fall
  /// back to the plugin request, then to the host defaults.
  HutatsuTvRemoteRepeatPlan effectiveRepeat({
    required int userInitialDelayMs,
    required int userIntervalMs,
  }) {
    final requested = repeat;
    int resolve(int user, int? plugin, int fallback) {
      final userValid = user > 0;
      if (!userValid) return plugin ?? fallback;
      if (plugin == null) return user;
      return math.max(user, plugin);
    }

    return HutatsuTvRemoteRepeatPlan(
      initialDelayMs: resolve(
        userInitialDelayMs,
        requested?.initialDelayMs,
        HutatsuTvRemotePlugin.defaultInitialDelayMs,
      ),
      intervalMs: resolve(
        userIntervalMs,
        requested?.intervalMs,
        HutatsuTvRemotePlugin.defaultIntervalMs,
      ),
    );
  }

  /// Focus-highlight scale the host should apply: never below the user's
  /// [userScale] and never below 1.0.
  double effectiveHighlightScale(double userScale) {
    final floor = focus?.highlightScaleFloor;
    final userValid = userScale.isFinite && userScale > 0;
    if (!userValid) return floor ?? 1.0;
    return math.max(math.max(userScale, 1.0), floor ?? 1.0);
  }
}

class HutatsuTvRemotePluginResult {
  const HutatsuTvRemotePluginResult.ok(this.plan) : reject = null;
  const HutatsuTvRemotePluginResult.rejected(this.reject) : plan = null;

  final HutatsuTvRemotePluginPlan? plan;
  final HutatsuTvRemotePluginReject? reject;
  bool get isOk => plan != null;
}

abstract final class HutatsuTvRemotePlugin {
  static const int maxDocumentBytes = 64 * 1024;
  static const int schemaVersion = 1;
  static const int maxKeyMappings = 16;

  static const int minInitialDelayMs = 200;
  static const int maxInitialDelayMs = 2000;
  static const int minIntervalMs = 50;
  static const int maxIntervalMs = 1000;
  static const int defaultInitialDelayMs = 400;
  static const int defaultIntervalMs = 100;

  static const double minHighlightScaleFloor = 1.0;
  static const double maxHighlightScaleFloor = 1.5;

  static const Set<String> _topLevelFields = {
    'schemaVersion',
    'kind',
    'runtime',
    'id',
    'name',
    'version',
    'capabilities',
    'keyMap',
    'repeat',
    'focus',
  };

  static const Set<String> _keyMapEntryFields = {'key', 'action'};
  static const Set<String> _repeatFields = {'initialDelayMs', 'intervalMs'};
  static const Set<String> _focusFields = {
    'rememberFocus',
    'wrapEdges',
    'highlightScaleFloor',
  };

  static final RegExp _idPattern =
      RegExp(r'^[a-z][a-z0-9]*(\.[a-z][a-z0-9-]*){2,}$');
  static final RegExp _versionPattern = RegExp(r'^\d+\.\d+\.\d+$');

  /// Full gate: context first (Kids/incognito/unloaded identity never even
  /// parse untrusted bytes), then strict parse, then capability grants.
  static HutatsuTvRemotePluginResult prepare(
    List<int> bytes,
    HutatsuTvRemotePluginContext context,
  ) {
    final contextReject = _checkContext(context);
    if (contextReject != null) {
      return HutatsuTvRemotePluginResult.rejected(contextReject);
    }
    final parsed = parse(bytes);
    final plan = parsed.plan;
    if (plan == null) return parsed;
    final grantReject = _checkGrants(plan, context);
    if (grantReject != null) {
      return HutatsuTvRemotePluginResult.rejected(grantReject);
    }
    return parsed;
  }

  /// Re-check a previously parsed plan against a fresh context before the
  /// host applies it (profile may have switched to Kids/incognito since).
  static HutatsuTvRemotePluginReject? evaluate(
    HutatsuTvRemotePluginPlan plan,
    HutatsuTvRemotePluginContext context,
  ) {
    return _checkContext(context) ?? _checkGrants(plan, context);
  }

  static HutatsuTvRemotePluginReject? _checkContext(
    HutatsuTvRemotePluginContext context,
  ) {
    if (!context.identityLoaded) {
      return HutatsuTvRemotePluginReject.identityNotLoaded;
    }
    if (context.isKidsProfile) {
      return HutatsuTvRemotePluginReject.kidsProfile;
    }
    if (context.incognito) return HutatsuTvRemotePluginReject.incognito;
    if (!context.enabledForProfile) {
      return HutatsuTvRemotePluginReject.notEnabledForProfile;
    }
    return null;
  }

  static HutatsuTvRemotePluginReject? _checkGrants(
    HutatsuTvRemotePluginPlan plan,
    HutatsuTvRemotePluginContext context,
  ) {
    for (final capability in plan.capabilities) {
      if (!context.grantedCapabilities.contains(capability)) {
        return HutatsuTvRemotePluginReject.capabilityNotGranted;
      }
    }
    return null;
  }

  /// Strict structural parse. Does not check profile context or grants;
  /// use [prepare] for the full gate.
  static HutatsuTvRemotePluginResult parse(List<int> bytes) {
    HutatsuTvRemotePluginResult reject(HutatsuTvRemotePluginReject reason) =>
        HutatsuTvRemotePluginResult.rejected(reason);

    if (bytes.length > maxDocumentBytes) {
      return reject(HutatsuTvRemotePluginReject.tooLarge);
    }
    final String text;
    try {
      text = utf8.decode(bytes);
    } on FormatException {
      return reject(HutatsuTvRemotePluginReject.malformed);
    }

    final scan = _scanKeys(text);
    if (scan == null) return reject(HutatsuTvRemotePluginReject.malformed);
    if (scan.duplicate) {
      return reject(HutatsuTvRemotePluginReject.duplicateKey);
    }
    for (final key in scan.keys) {
      if (_isCredentialKey(key)) {
        return reject(HutatsuTvRemotePluginReject.credentialField);
      }
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      return reject(HutatsuTvRemotePluginReject.malformed);
    }
    if (decoded is! Map<String, dynamic>) {
      return reject(HutatsuTvRemotePluginReject.malformed);
    }
    for (final key in decoded.keys) {
      if (!_topLevelFields.contains(key)) {
        return reject(HutatsuTvRemotePluginReject.unknownField);
      }
    }

    if (decoded['schemaVersion'] is! int ||
        decoded['schemaVersion'] != schemaVersion) {
      return reject(HutatsuTvRemotePluginReject.badSchemaVersion);
    }
    if (decoded['kind'] != 'tvRemote') {
      return reject(HutatsuTvRemotePluginReject.badKind);
    }
    // Data only. Any code runtime is rejected outright; there is no
    // third-party code execution path in this seam.
    if (decoded['runtime'] != 'declarative') {
      return reject(HutatsuTvRemotePluginReject.badRuntime);
    }

    final id = decoded['id'];
    if (id is! String || id.length > 64 || !_idPattern.hasMatch(id)) {
      return reject(HutatsuTvRemotePluginReject.badId);
    }
    final name = decoded['name'];
    if (name is! String || !_isSafeName(name)) {
      return reject(HutatsuTvRemotePluginReject.badName);
    }
    final version = decoded['version'];
    if (version is! String ||
        version.length > 32 ||
        !_versionPattern.hasMatch(version) ||
        version.split('.').any((part) => part.length > 4)) {
      return reject(HutatsuTvRemotePluginReject.badVersion);
    }

    final rawCapabilities = decoded['capabilities'];
    if (rawCapabilities is! List ||
        rawCapabilities.isEmpty ||
        rawCapabilities.length >
            HutatsuTvRemotePluginCapability.values.length) {
      return reject(HutatsuTvRemotePluginReject.badCapability);
    }
    final capabilities = <HutatsuTvRemotePluginCapability>{};
    for (final raw in rawCapabilities) {
      if (raw is! String) {
        return reject(HutatsuTvRemotePluginReject.badCapability);
      }
      final capability = HutatsuTvRemotePluginCapability.fromWire(raw);
      if (capability == null || !capabilities.add(capability)) {
        return reject(HutatsuTvRemotePluginReject.badCapability);
      }
    }

    final keyMap = <HutatsuTvRemoteKey, HutatsuTvRemoteAction>{};
    final rawKeyMap = decoded['keyMap'];
    if (decoded.containsKey('keyMap') && rawKeyMap == null) {
      return reject(HutatsuTvRemotePluginReject.badKeyMap);
    }
    if (rawKeyMap != null) {
      if (rawKeyMap is! List ||
          rawKeyMap.isEmpty ||
          rawKeyMap.length > maxKeyMappings) {
        return reject(HutatsuTvRemotePluginReject.badKeyMap);
      }
      for (final entry in rawKeyMap) {
        if (entry is! Map<String, dynamic>) {
          return reject(HutatsuTvRemotePluginReject.badKeyMap);
        }
        for (final key in entry.keys) {
          if (!_keyMapEntryFields.contains(key)) {
            return reject(HutatsuTvRemotePluginReject.unknownField);
          }
        }
        final rawKey = entry['key'];
        final rawAction = entry['action'];
        if (rawKey is! String || rawAction is! String) {
          return reject(HutatsuTvRemotePluginReject.badKeyMap);
        }
        // Core OK/Back/arrow wire names are not in the enum, so they
        // reject here instead of ever reaching a plan.
        final remoteKey = HutatsuTvRemoteKey.fromWire(rawKey);
        final action = HutatsuTvRemoteAction.fromWire(rawAction);
        if (remoteKey == null || action == null) {
          return reject(HutatsuTvRemotePluginReject.badKeyMap);
        }
        if (keyMap.containsKey(remoteKey)) {
          return reject(HutatsuTvRemotePluginReject.badKeyMap);
        }
        keyMap[remoteKey] = action;
      }
    }

    HutatsuTvRemoteRepeatPlan? repeat;
    final rawRepeat = decoded['repeat'];
    if (decoded.containsKey('repeat') && rawRepeat == null) {
      return reject(HutatsuTvRemotePluginReject.badRepeat);
    }
    if (rawRepeat != null) {
      if (rawRepeat is! Map<String, dynamic> || rawRepeat.isEmpty) {
        return reject(HutatsuTvRemotePluginReject.badRepeat);
      }
      for (final key in rawRepeat.keys) {
        if (!_repeatFields.contains(key)) {
          return reject(HutatsuTvRemotePluginReject.unknownField);
        }
      }
      final delay = rawRepeat['initialDelayMs'];
      final interval = rawRepeat['intervalMs'];
      if (delay is! int ||
          delay < minInitialDelayMs ||
          delay > maxInitialDelayMs ||
          interval is! int ||
          interval < minIntervalMs ||
          interval > maxIntervalMs) {
        return reject(HutatsuTvRemotePluginReject.badRepeat);
      }
      repeat = HutatsuTvRemoteRepeatPlan(
        initialDelayMs: delay,
        intervalMs: interval,
      );
    }

    HutatsuTvRemoteFocusPlan? focus;
    final rawFocus = decoded['focus'];
    if (decoded.containsKey('focus') && rawFocus == null) {
      return reject(HutatsuTvRemotePluginReject.badFocus);
    }
    if (rawFocus != null) {
      if (rawFocus is! Map<String, dynamic> || rawFocus.isEmpty) {
        return reject(HutatsuTvRemotePluginReject.badFocus);
      }
      for (final key in rawFocus.keys) {
        if (!_focusFields.contains(key)) {
          return reject(HutatsuTvRemotePluginReject.unknownField);
        }
      }
      bool? flag(String key) {
        if (!rawFocus.containsKey(key)) return false;
        final value = rawFocus[key];
        return value is bool ? value : null;
      }

      final remember = flag('rememberFocus');
      final wrap = flag('wrapEdges');
      if (remember == null || wrap == null) {
        return reject(HutatsuTvRemotePluginReject.badFocus);
      }
      double? highlightFloor;
      final rawFloor = rawFocus['highlightScaleFloor'];
      if (rawFocus.containsKey('highlightScaleFloor') && rawFloor == null) {
        return reject(HutatsuTvRemotePluginReject.badFocus);
      }
      if (rawFloor != null) {
        if (rawFloor is! num ||
            !rawFloor.isFinite ||
            rawFloor < minHighlightScaleFloor ||
            rawFloor > maxHighlightScaleFloor) {
          return reject(HutatsuTvRemotePluginReject.badFocus);
        }
        highlightFloor = rawFloor.toDouble();
      }
      focus = HutatsuTvRemoteFocusPlan(
        rememberFocus: remember,
        wrapEdges: wrap,
        highlightScaleFloor: highlightFloor,
      );
      if (focus.isEmpty) {
        return reject(HutatsuTvRemotePluginReject.badFocus);
      }
    }

    if (keyMap.isEmpty && repeat == null && focus == null) {
      return reject(HutatsuTvRemotePluginReject.emptyPlan);
    }

    // Declared capabilities must exactly match what the document uses:
    // no consent bait (asking for more than used) and no silent extras.
    final used = <HutatsuTvRemotePluginCapability>{
      if (keyMap.isNotEmpty) HutatsuTvRemotePluginCapability.keyMap,
      if (repeat != null) HutatsuTvRemotePluginCapability.repeat,
      if (focus != null) HutatsuTvRemotePluginCapability.focus,
    };
    if (used.length != capabilities.length ||
        !used.containsAll(capabilities)) {
      return reject(HutatsuTvRemotePluginReject.capabilityMismatch);
    }

    return HutatsuTvRemotePluginResult.ok(
      HutatsuTvRemotePluginPlan._(
        id: id,
        name: name,
        version: version,
        capabilities: capabilities,
        keyMap: keyMap,
        repeat: repeat,
        focus: focus,
      ),
    );
  }

  static bool _isSafeName(String name) {
    if (name.isEmpty || name.length > 64 || name.trim() != name) return false;
    for (final rune in name.runes) {
      if (rune < 0x20 ||
          (rune >= 0x7F && rune <= 0x9F) ||
          (rune >= 0x202A && rune <= 0x202E) ||
          (rune >= 0x2066 && rune <= 0x2069) ||
          rune == 0x200B ||
          rune == 0xFEFF) {
        return false;
      }
    }
    return true;
  }

  static bool _isCredentialKey(String key) {
    final normalized = key.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    const markers = [
      'password',
      'passwd',
      'token',
      'secret',
      'apikey',
      'credential',
      'authorization',
      'cookie',
      'session',
      'privatekey',
      'auth',
    ];
    return markers.any(normalized.contains);
  }

  /// Collects every object key in the document (any nesting) and detects
  /// duplicate keys inside one object, which jsonDecode would silently
  /// collapse. Returns null on structurally impossible input; jsonDecode
  /// remains the authority on JSON validity.
  static ({List<String> keys, bool duplicate})? _scanKeys(String text) {
    final keys = <String>[];
    var duplicate = false;
    final stack = <Set<String>?>[];
    var i = 0;
    while (i < text.length) {
      final char = text[i];
      if (char == '"') {
        final end = _stringEnd(text, i);
        if (end == null) return null;
        var j = end + 1;
        while (j < text.length && ' \t\n\r'.contains(text[j])) {
          j++;
        }
        if (j < text.length && text[j] == ':') {
          final String key;
          try {
            key = jsonDecode(text.substring(i, end + 1)) as String;
          } on FormatException {
            return null;
          }
          keys.add(key);
          if (stack.isNotEmpty && stack.last != null) {
            if (!stack.last!.add(key)) duplicate = true;
          }
        }
        i = end + 1;
      } else if (char == '{') {
        if (stack.length >= 32) return null;
        stack.add(<String>{});
        i++;
      } else if (char == '[') {
        if (stack.length >= 32) return null;
        stack.add(null);
        i++;
      } else if (char == '}' || char == ']') {
        if (stack.isEmpty) return null;
        stack.removeLast();
        i++;
      } else {
        i++;
      }
    }
    if (stack.isNotEmpty) return null;
    return (keys: keys, duplicate: duplicate);
  }

  static int? _stringEnd(String text, int start) {
    var i = start + 1;
    while (i < text.length) {
      final char = text[i];
      if (char == r'\') {
        i += 2;
        continue;
      }
      if (char == '"') return i;
      i++;
    }
    return null;
  }
}
