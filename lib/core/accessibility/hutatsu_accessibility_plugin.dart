import 'dart:convert';
import 'dart:math' as math;

/// Declarative accessibility plugin seam (plugin queue P16).
///
/// An accessibility plugin is data, never code: a small JSON document that
/// may only ask the host for a text-scale floor, a minimum text-contrast
/// level, and semantics behaviour flags. Nothing here executes third-party
/// code, fetches anything, or accepts credentials.
///
/// Accessibility invariants are fail-closed and cannot be weakened by a
/// plugin:
/// - the text-scale floor is at least 1.0 and [HutatsuAccessibilityPluginPlan]
///   never resolves below the system scale, so a plugin cannot shrink text
///   the user already asked the OS for;
/// - contrast requests are WCAG AA/AAA floors, never below AA;
/// - semantics flags can only add announcements/verbosity or reduce
///   decorative nodes. There is deliberately no label-override field, so a
///   plugin cannot rename controls and spoof what a screen reader says.
///
/// Parsing is strict: unknown fields, duplicate keys, credential-looking
/// keys, non-declarative runtimes, ungranted capabilities, Kids/incognito
/// profiles, an unloaded identity, or a plugin that is not enabled for the
/// profile all reject. The host interprets a validated plan; this file
/// never mutates global accessibility state itself.
enum HutatsuAccessibilityPluginCapability {
  textScale('a11y.textScale'),
  contrast('a11y.contrast'),
  semantics('a11y.semantics');

  const HutatsuAccessibilityPluginCapability(this.wireName);
  final String wireName;

  static HutatsuAccessibilityPluginCapability? fromWire(String value) {
    for (final capability in values) {
      if (capability.wireName == value) return capability;
    }
    return null;
  }
}

enum HutatsuAccessibilityContrastLevel {
  aa('aa', normalText: 4.5, largeText: 3.0),
  aaa('aaa', normalText: 7.0, largeText: 4.5);

  const HutatsuAccessibilityContrastLevel(
    this.wireName, {
    required this.normalText,
    required this.largeText,
  });

  final String wireName;

  /// WCAG minimum contrast ratio for normal text at this level.
  final double normalText;

  /// WCAG minimum contrast ratio for large text at this level.
  final double largeText;

  static HutatsuAccessibilityContrastLevel? fromWire(String value) {
    for (final level in values) {
      if (level.wireName == value) return level;
    }
    return null;
  }
}

enum HutatsuAccessibilityPluginReject {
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
  badTextScale,
  badContrast,
  badSemantics,
  emptyPlan,
}

/// Caller-supplied gate context. Every field defaults to the closed state,
/// so a caller that forgets to fill it in gets a rejection, not a plan.
class HutatsuAccessibilityPluginContext {
  const HutatsuAccessibilityPluginContext({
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
  final Set<HutatsuAccessibilityPluginCapability> grantedCapabilities;
}

/// Semantics behaviour a plugin may request. Every flag only adds
/// information or removes decorative noise; none can hide a control or
/// change its label.
class HutatsuAccessibilitySemanticsPlan {
  const HutatsuAccessibilitySemanticsPlan({
    this.announceRouteChanges = false,
    this.verboseLabels = false,
    this.reduceDecorativeSemantics = false,
  });

  final bool announceRouteChanges;
  final bool verboseLabels;
  final bool reduceDecorativeSemantics;

  bool get isEmpty =>
      !announceRouteChanges && !verboseLabels && !reduceDecorativeSemantics;
}

/// Immutable, validated accessibility plan. Only the parser can create one.
class HutatsuAccessibilityPluginPlan {
  HutatsuAccessibilityPluginPlan._({
    required this.id,
    required this.name,
    required this.version,
    required Set<HutatsuAccessibilityPluginCapability> capabilities,
    required this.textScaleFloor,
    required this.contrastLevel,
    required this.minimumTextContrast,
    required this.semantics,
  }) : capabilities = Set.unmodifiable(capabilities);

  final String id;
  final String name;
  final String version;
  final Set<HutatsuAccessibilityPluginCapability> capabilities;

  /// Requested minimum text scale, 1.0–2.0, or null when not requested.
  final double? textScaleFloor;

  final HutatsuAccessibilityContrastLevel? contrastLevel;

  /// Explicitly requested minimum text contrast ratio, at least the level
  /// normal-text floor, or null when only the level was requested.
  final double? minimumTextContrast;

  final HutatsuAccessibilitySemanticsPlan? semantics;

  /// Semantics flags with the all-off default when not requested.
  HutatsuAccessibilitySemanticsPlan get effectiveSemantics =>
      semantics ?? const HutatsuAccessibilitySemanticsPlan();

  /// Resolve the text scale the host should apply.
  ///
  /// Never below [systemScale]: a plugin may raise the floor but can never
  /// shrink text below what the user set in the OS. An invalid system
  /// scale (non-finite or non-positive) falls back to the floor, or 1.0
  /// when the plugin requested no floor.
  double effectiveTextScale(double systemScale) {
    final floor = textScaleFloor;
    if (!systemScale.isFinite || systemScale <= 0) {
      return floor ?? 1.0;
    }
    if (floor == null) return systemScale;
    return math.max(systemScale, floor);
  }

  /// Required contrast ratio for text, or null when the plugin requested
  /// no contrast capability. [minimumTextContrast] applies to all text,
  /// so it also raises the large-text requirement when set higher.
  double? requiredTextContrast({bool largeText = false}) {
    final level = contrastLevel;
    if (level == null) return null;
    final levelFloor = largeText ? level.largeText : level.normalText;
    return math.max(levelFloor, minimumTextContrast ?? 0);
  }

  /// Whether opaque [foregroundArgb] on opaque [backgroundArgb] meets the
  /// requested contrast. Returns null when no contrast was requested and
  /// false for translucent colours, whose effective contrast cannot be
  /// proven without knowing what is behind them.
  bool? meetsTextContrast(
    int foregroundArgb,
    int backgroundArgb, {
    bool largeText = false,
  }) {
    final required = requiredTextContrast(largeText: largeText);
    if (required == null) return null;
    final ratio = HutatsuAccessibilityPlugin.contrastRatio(
      foregroundArgb,
      backgroundArgb,
    );
    if (ratio == null) return false;
    return ratio >= required;
  }
}

class HutatsuAccessibilityPluginResult {
  const HutatsuAccessibilityPluginResult.ok(this.plan) : reject = null;
  const HutatsuAccessibilityPluginResult.rejected(this.reject) : plan = null;

  final HutatsuAccessibilityPluginPlan? plan;
  final HutatsuAccessibilityPluginReject? reject;
  bool get isOk => plan != null;
}

abstract final class HutatsuAccessibilityPlugin {
  static const int maxDocumentBytes = 64 * 1024;
  static const int schemaVersion = 1;

  /// A plugin may only raise text scale, never shrink it.
  static const double minTextScaleFloor = 1.0;
  static const double maxTextScaleFloor = 2.0;

  /// Cap on a requested minimum contrast so a plugin cannot demand a
  /// palette no real theme can satisfy (WCAG AAA normal text is 7:1).
  static const double maxMinimumTextContrast = 10.0;

  static const Set<String> _topLevelFields = {
    'schemaVersion',
    'kind',
    'runtime',
    'id',
    'name',
    'version',
    'capabilities',
    'textScaleFloor',
    'contrast',
    'semantics',
  };

  static const Set<String> _contrastFields = {
    'level',
    'minimumTextContrast',
  };

  static const Set<String> _semanticsFields = {
    'announceRouteChanges',
    'verboseLabels',
    'reduceDecorativeSemantics',
  };

  static final RegExp _idPattern =
      RegExp(r'^[a-z][a-z0-9]*(\.[a-z][a-z0-9-]*){2,}$');
  static final RegExp _versionPattern = RegExp(r'^\d+\.\d+\.\d+$');

  /// Full gate: context first (Kids/incognito/unloaded identity never even
  /// parse untrusted bytes), then strict parse, then capability grants.
  static HutatsuAccessibilityPluginResult prepare(
    List<int> bytes,
    HutatsuAccessibilityPluginContext context,
  ) {
    final contextReject = _checkContext(context);
    if (contextReject != null) {
      return HutatsuAccessibilityPluginResult.rejected(contextReject);
    }
    final parsed = parse(bytes);
    final plan = parsed.plan;
    if (plan == null) return parsed;
    final grantReject = _checkGrants(plan, context);
    if (grantReject != null) {
      return HutatsuAccessibilityPluginResult.rejected(grantReject);
    }
    return parsed;
  }

  /// Re-check a previously parsed plan against a fresh context before the
  /// host applies it (profile may have switched to Kids/incognito since).
  static HutatsuAccessibilityPluginReject? evaluate(
    HutatsuAccessibilityPluginPlan plan,
    HutatsuAccessibilityPluginContext context,
  ) {
    return _checkContext(context) ?? _checkGrants(plan, context);
  }

  static HutatsuAccessibilityPluginReject? _checkContext(
    HutatsuAccessibilityPluginContext context,
  ) {
    if (!context.identityLoaded) {
      return HutatsuAccessibilityPluginReject.identityNotLoaded;
    }
    if (context.isKidsProfile) {
      return HutatsuAccessibilityPluginReject.kidsProfile;
    }
    if (context.incognito) return HutatsuAccessibilityPluginReject.incognito;
    if (!context.enabledForProfile) {
      return HutatsuAccessibilityPluginReject.notEnabledForProfile;
    }
    return null;
  }

  static HutatsuAccessibilityPluginReject? _checkGrants(
    HutatsuAccessibilityPluginPlan plan,
    HutatsuAccessibilityPluginContext context,
  ) {
    for (final capability in plan.capabilities) {
      if (!context.grantedCapabilities.contains(capability)) {
        return HutatsuAccessibilityPluginReject.capabilityNotGranted;
      }
    }
    return null;
  }

  /// WCAG contrast ratio between two opaque ARGB colours, or null when
  /// either colour is translucent and the ratio cannot be proven.
  static double? contrastRatio(int foregroundArgb, int backgroundArgb) {
    if (foregroundArgb < 0 ||
        foregroundArgb > 0xFFFFFFFF ||
        backgroundArgb < 0 ||
        backgroundArgb > 0xFFFFFFFF ||
        ((foregroundArgb >> 24) & 0xFF) != 0xFF ||
        ((backgroundArgb >> 24) & 0xFF) != 0xFF) {
      return null;
    }
    final foreground = _luminance(foregroundArgb);
    final background = _luminance(backgroundArgb);
    final lighter = math.max(foreground, background);
    final darker = math.min(foreground, background);
    return (lighter + 0.05) / (darker + 0.05);
  }

  /// Strict structural parse. Does not check profile context or grants;
  /// use [prepare] for the full gate.
  static HutatsuAccessibilityPluginResult parse(List<int> bytes) {
    HutatsuAccessibilityPluginResult reject(
      HutatsuAccessibilityPluginReject reason,
    ) =>
        HutatsuAccessibilityPluginResult.rejected(reason);

    if (bytes.length > maxDocumentBytes) {
      return reject(HutatsuAccessibilityPluginReject.tooLarge);
    }
    final String text;
    try {
      text = utf8.decode(bytes);
    } on FormatException {
      return reject(HutatsuAccessibilityPluginReject.malformed);
    }

    final scan = _scanKeys(text);
    if (scan == null) return reject(HutatsuAccessibilityPluginReject.malformed);
    if (scan.duplicate) {
      return reject(HutatsuAccessibilityPluginReject.duplicateKey);
    }
    for (final key in scan.keys) {
      if (_isCredentialKey(key)) {
        return reject(HutatsuAccessibilityPluginReject.credentialField);
      }
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      return reject(HutatsuAccessibilityPluginReject.malformed);
    }
    if (decoded is! Map<String, dynamic>) {
      return reject(HutatsuAccessibilityPluginReject.malformed);
    }
    for (final key in decoded.keys) {
      if (!_topLevelFields.contains(key)) {
        return reject(HutatsuAccessibilityPluginReject.unknownField);
      }
    }

    if (decoded['schemaVersion'] is! int ||
        decoded['schemaVersion'] != schemaVersion) {
      return reject(HutatsuAccessibilityPluginReject.badSchemaVersion);
    }
    if (decoded['kind'] != 'accessibility') {
      return reject(HutatsuAccessibilityPluginReject.badKind);
    }
    // Data only. Any code runtime is rejected outright; there is no
    // third-party code execution path in this seam.
    if (decoded['runtime'] != 'declarative') {
      return reject(HutatsuAccessibilityPluginReject.badRuntime);
    }

    final id = decoded['id'];
    if (id is! String || id.length > 64 || !_idPattern.hasMatch(id)) {
      return reject(HutatsuAccessibilityPluginReject.badId);
    }
    final name = decoded['name'];
    if (name is! String || !_isSafeName(name)) {
      return reject(HutatsuAccessibilityPluginReject.badName);
    }
    final version = decoded['version'];
    if (version is! String ||
        version.length > 32 ||
        !_versionPattern.hasMatch(version) ||
        version.split('.').any((part) => part.length > 4)) {
      return reject(HutatsuAccessibilityPluginReject.badVersion);
    }

    final rawCapabilities = decoded['capabilities'];
    if (rawCapabilities is! List ||
        rawCapabilities.isEmpty ||
        rawCapabilities.length >
            HutatsuAccessibilityPluginCapability.values.length) {
      return reject(HutatsuAccessibilityPluginReject.badCapability);
    }
    final capabilities = <HutatsuAccessibilityPluginCapability>{};
    for (final raw in rawCapabilities) {
      if (raw is! String) {
        return reject(HutatsuAccessibilityPluginReject.badCapability);
      }
      final capability = HutatsuAccessibilityPluginCapability.fromWire(raw);
      if (capability == null || !capabilities.add(capability)) {
        return reject(HutatsuAccessibilityPluginReject.badCapability);
      }
    }

    double? textScaleFloor;
    final rawTextScaleFloor = decoded['textScaleFloor'];
    if (decoded.containsKey('textScaleFloor') && rawTextScaleFloor == null) {
      return reject(HutatsuAccessibilityPluginReject.badTextScale);
    }
    if (rawTextScaleFloor != null) {
      if (rawTextScaleFloor is! num ||
          !rawTextScaleFloor.isFinite ||
          rawTextScaleFloor < minTextScaleFloor ||
          rawTextScaleFloor > maxTextScaleFloor) {
        return reject(HutatsuAccessibilityPluginReject.badTextScale);
      }
      textScaleFloor = rawTextScaleFloor.toDouble();
    }

    HutatsuAccessibilityContrastLevel? contrastLevel;
    double? minimumTextContrast;
    final rawContrast = decoded['contrast'];
    if (decoded.containsKey('contrast') && rawContrast == null) {
      return reject(HutatsuAccessibilityPluginReject.badContrast);
    }
    if (rawContrast != null) {
      if (rawContrast is! Map<String, dynamic> || rawContrast.isEmpty) {
        return reject(HutatsuAccessibilityPluginReject.badContrast);
      }
      for (final key in rawContrast.keys) {
        if (!_contrastFields.contains(key)) {
          return reject(HutatsuAccessibilityPluginReject.unknownField);
        }
      }
      final rawLevel = rawContrast['level'];
      if (rawLevel is! String) {
        return reject(HutatsuAccessibilityPluginReject.badContrast);
      }
      contrastLevel = HutatsuAccessibilityContrastLevel.fromWire(rawLevel);
      if (contrastLevel == null) {
        return reject(HutatsuAccessibilityPluginReject.badContrast);
      }
      final rawMinimum = rawContrast['minimumTextContrast'];
      if (rawContrast.containsKey('minimumTextContrast') &&
          rawMinimum == null) {
        return reject(HutatsuAccessibilityPluginReject.badContrast);
      }
      if (rawMinimum != null) {
        if (rawMinimum is! num ||
            !rawMinimum.isFinite ||
            rawMinimum < contrastLevel.normalText ||
            rawMinimum > maxMinimumTextContrast) {
          return reject(HutatsuAccessibilityPluginReject.badContrast);
        }
        minimumTextContrast = rawMinimum.toDouble();
      }
    }

    HutatsuAccessibilitySemanticsPlan? semantics;
    final rawSemantics = decoded['semantics'];
    if (decoded.containsKey('semantics') && rawSemantics == null) {
      return reject(HutatsuAccessibilityPluginReject.badSemantics);
    }
    if (rawSemantics != null) {
      if (rawSemantics is! Map<String, dynamic> || rawSemantics.isEmpty) {
        return reject(HutatsuAccessibilityPluginReject.badSemantics);
      }
      for (final key in rawSemantics.keys) {
        if (!_semanticsFields.contains(key)) {
          return reject(HutatsuAccessibilityPluginReject.unknownField);
        }
      }
      bool? flag(String key) {
        if (!rawSemantics.containsKey(key)) return false;
        final value = rawSemantics[key];
        return value is bool ? value : null;
      }

      final announce = flag('announceRouteChanges');
      final verbose = flag('verboseLabels');
      final reduceDecorative = flag('reduceDecorativeSemantics');
      if (announce == null || verbose == null || reduceDecorative == null) {
        return reject(HutatsuAccessibilityPluginReject.badSemantics);
      }
      semantics = HutatsuAccessibilitySemanticsPlan(
        announceRouteChanges: announce,
        verboseLabels: verbose,
        reduceDecorativeSemantics: reduceDecorative,
      );
      if (semantics.isEmpty) {
        return reject(HutatsuAccessibilityPluginReject.badSemantics);
      }
    }

    if (textScaleFloor == null && contrastLevel == null && semantics == null) {
      return reject(HutatsuAccessibilityPluginReject.emptyPlan);
    }

    // Declared capabilities must exactly match what the document uses:
    // no consent bait (asking for more than used) and no silent extras.
    final used = <HutatsuAccessibilityPluginCapability>{
      if (textScaleFloor != null)
        HutatsuAccessibilityPluginCapability.textScale,
      if (contrastLevel != null) HutatsuAccessibilityPluginCapability.contrast,
      if (semantics != null) HutatsuAccessibilityPluginCapability.semantics,
    };
    if (used.length != capabilities.length ||
        !used.containsAll(capabilities)) {
      return reject(HutatsuAccessibilityPluginReject.capabilityMismatch);
    }

    return HutatsuAccessibilityPluginResult.ok(
      HutatsuAccessibilityPluginPlan._(
        id: id,
        name: name,
        version: version,
        capabilities: capabilities,
        textScaleFloor: textScaleFloor,
        contrastLevel: contrastLevel,
        minimumTextContrast: minimumTextContrast,
        semantics: semantics,
      ),
    );
  }

  static bool _isSafeName(String name) {
    if (name.isEmpty || name.length > 64 || name.trim() != name) return false;
    for (final rune in name.runes) {
      // Control chars, bidi overrides/isolates and zero-width chars can
      // spoof the name shown in a consent dialog.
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

  static double _luminance(int argb) {
    double channel(int value) {
      final srgb = value / 255.0;
      return srgb <= 0.03928
          ? srgb / 12.92
          : math.pow((srgb + 0.055) / 1.055, 2.4).toDouble();
    }

    return 0.2126 * channel((argb >> 16) & 0xFF) +
        0.7152 * channel((argb >> 8) & 0xFF) +
        0.0722 * channel(argb & 0xFF);
  }

  /// Collects every object key in the document (any nesting) and detects
  /// duplicate keys inside one object, which jsonDecode would silently
  /// collapse. Returns null on structurally impossible input; jsonDecode
  /// remains the authority on JSON validity.
  static ({List<String> keys, bool duplicate})? _scanKeys(String text) {
    final keys = <String>[];
    var duplicate = false;
    // Stack of key-sets, one per open object; null marks an array frame.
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
