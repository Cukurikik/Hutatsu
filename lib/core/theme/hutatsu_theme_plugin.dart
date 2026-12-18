import 'dart:convert';
import 'dart:math' as math;

/// Declarative theme plugin seam.
///
/// A theme plugin is data, never code: a small JSON document that may only
/// ask the host for accent/background/surface colours, a text scale and a
/// corner radius. Nothing here executes third-party code, fetches anything,
/// or accepts credentials. Parsing is strict and every gate is fail-closed:
/// unknown fields, duplicate keys, credential-looking keys, non-declarative
/// runtimes, ungranted capabilities, Kids/incognito profiles, an unloaded
/// identity, or a plugin that is not enabled for the profile all reject.
///
/// The host interprets a validated [HutatsuThemePluginPlan]; this file never
/// mutates global theme state itself, so the merge with the plugin install
/// manager / ThemeController precedence stays the single place that applies
/// colours.
enum HutatsuThemePluginCapability {
  accent('theme.accent'),
  background('theme.background'),
  surface('theme.surface'),
  textScale('theme.textScale'),
  cornerRadius('theme.cornerRadius');

  const HutatsuThemePluginCapability(this.wireName);
  final String wireName;

  static HutatsuThemePluginCapability? fromWire(String value) {
    for (final capability in values) {
      if (capability.wireName == value) return capability;
    }
    return null;
  }
}

enum HutatsuThemePluginReject {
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
  badColor,
  lowContrast,
  badSize,
  emptyTheme,
}

/// Caller-supplied gate context. Every field defaults to the closed state,
/// so a caller that forgets to fill it in gets a rejection, not a theme.
class HutatsuThemePluginContext {
  const HutatsuThemePluginContext({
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
  final Set<HutatsuThemePluginCapability> grantedCapabilities;
}

/// Immutable, validated theme plan. Only the parser can create one.
class HutatsuThemePluginPlan {
  HutatsuThemePluginPlan._({
    required this.id,
    required this.name,
    required this.version,
    required Set<HutatsuThemePluginCapability> capabilities,
    required this.accentArgb,
    required this.backgroundArgb,
    required this.surfaceArgb,
    required this.surface2Argb,
    required this.textScale,
    required this.cornerRadius,
  }) : capabilities = Set.unmodifiable(capabilities);

  final String id;
  final String name;
  final String version;
  final Set<HutatsuThemePluginCapability> capabilities;

  /// Opaque ARGB colours (alpha is always 0xFF; translucent colours are
  /// rejected at parse time so a theme cannot hide UI under alpha tricks).
  final int? accentArgb;
  final int? backgroundArgb;
  final int? surfaceArgb;
  final int? surface2Argb;

  final double? textScale;
  final double? cornerRadius;
}

class HutatsuThemePluginResult {
  const HutatsuThemePluginResult.ok(this.plan) : reject = null;
  const HutatsuThemePluginResult.rejected(this.reject) : plan = null;

  final HutatsuThemePluginPlan? plan;
  final HutatsuThemePluginReject? reject;
  bool get isOk => plan != null;
}

abstract final class HutatsuThemePlugin {
  static const int maxDocumentBytes = 64 * 1024;
  static const int schemaVersion = 1;

  static const double minTextScale = 0.85;
  static const double maxTextScale = 1.30;
  static const double minCornerRadius = 0;
  static const double maxCornerRadius = 32;

  // Effective defaults mirror AppColors so contrast is checked against what
  // the user actually sees when a theme overrides only some colours.
  static const int _defaultBackground = 0xFF0B0B0F;
  static const int _defaultSurface = 0xFF16161C;
  static const int _defaultSurface2 = 0xFF20212A;
  static const int _textPrimary = 0xFFFFFFFF;
  static const int _textSecondary = 0xFFA7A7B2;

  static const Set<String> _topLevelFields = {
    'schemaVersion',
    'kind',
    'runtime',
    'id',
    'name',
    'version',
    'capabilities',
    'colors',
    'textScale',
    'cornerRadius',
  };

  static const Set<String> _colorFields = {
    'accent',
    'background',
    'surface',
    'surface2',
  };

  static final RegExp _idPattern =
      RegExp(r'^[a-z][a-z0-9]*(\.[a-z][a-z0-9-]*){2,}$');
  static final RegExp _versionPattern = RegExp(r'^\d+\.\d+\.\d+$');
  static final RegExp _colorPattern = RegExp(r'^#[0-9A-Fa-f]{6}$');

  /// Full gate: context first (Kids/incognito/unloaded identity never even
  /// parse untrusted bytes), then strict parse, then capability grants.
  static HutatsuThemePluginResult prepare(
    List<int> bytes,
    HutatsuThemePluginContext context,
  ) {
    final contextReject = _checkContext(context);
    if (contextReject != null) {
      return HutatsuThemePluginResult.rejected(contextReject);
    }
    final parsed = parse(bytes);
    final plan = parsed.plan;
    if (plan == null) return parsed;
    final grantReject = _checkGrants(plan, context);
    if (grantReject != null) {
      return HutatsuThemePluginResult.rejected(grantReject);
    }
    return parsed;
  }

  /// Re-check a previously parsed plan against a fresh context before the
  /// host applies it (profile may have switched to Kids/incognito since).
  static HutatsuThemePluginReject? evaluate(
    HutatsuThemePluginPlan plan,
    HutatsuThemePluginContext context,
  ) {
    return _checkContext(context) ?? _checkGrants(plan, context);
  }

  static HutatsuThemePluginReject? _checkContext(
    HutatsuThemePluginContext context,
  ) {
    if (!context.identityLoaded) {
      return HutatsuThemePluginReject.identityNotLoaded;
    }
    if (context.isKidsProfile) return HutatsuThemePluginReject.kidsProfile;
    if (context.incognito) return HutatsuThemePluginReject.incognito;
    if (!context.enabledForProfile) {
      return HutatsuThemePluginReject.notEnabledForProfile;
    }
    return null;
  }

  static HutatsuThemePluginReject? _checkGrants(
    HutatsuThemePluginPlan plan,
    HutatsuThemePluginContext context,
  ) {
    for (final capability in plan.capabilities) {
      if (!context.grantedCapabilities.contains(capability)) {
        return HutatsuThemePluginReject.capabilityNotGranted;
      }
    }
    return null;
  }

  /// Strict structural parse. Does not check profile context or grants;
  /// use [prepare] for the full gate.
  static HutatsuThemePluginResult parse(List<int> bytes) {
    HutatsuThemePluginResult reject(HutatsuThemePluginReject reason) =>
        HutatsuThemePluginResult.rejected(reason);

    if (bytes.length > maxDocumentBytes) {
      return reject(HutatsuThemePluginReject.tooLarge);
    }
    final String text;
    try {
      text = utf8.decode(bytes);
    } on FormatException {
      return reject(HutatsuThemePluginReject.malformed);
    }

    final scan = _scanKeys(text);
    if (scan == null) return reject(HutatsuThemePluginReject.malformed);
    if (scan.duplicate) return reject(HutatsuThemePluginReject.duplicateKey);
    for (final key in scan.keys) {
      if (_isCredentialKey(key)) {
        return reject(HutatsuThemePluginReject.credentialField);
      }
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      return reject(HutatsuThemePluginReject.malformed);
    }
    if (decoded is! Map<String, dynamic>) {
      return reject(HutatsuThemePluginReject.malformed);
    }
    for (final key in decoded.keys) {
      if (!_topLevelFields.contains(key)) {
        return reject(HutatsuThemePluginReject.unknownField);
      }
    }

    if (decoded['schemaVersion'] is! int ||
        decoded['schemaVersion'] != schemaVersion) {
      return reject(HutatsuThemePluginReject.badSchemaVersion);
    }
    if (decoded['kind'] != 'theme') {
      return reject(HutatsuThemePluginReject.badKind);
    }
    // Data only. Any code runtime is rejected outright; there is no
    // third-party code execution path in this seam.
    if (decoded['runtime'] != 'declarative') {
      return reject(HutatsuThemePluginReject.badRuntime);
    }

    final id = decoded['id'];
    if (id is! String || id.length > 64 || !_idPattern.hasMatch(id)) {
      return reject(HutatsuThemePluginReject.badId);
    }
    final name = decoded['name'];
    if (name is! String || !_isSafeName(name)) {
      return reject(HutatsuThemePluginReject.badName);
    }
    final version = decoded['version'];
    if (version is! String ||
        version.length > 32 ||
        !_versionPattern.hasMatch(version) ||
        version.split('.').any((part) => int.parse(part) > 9999)) {
      return reject(HutatsuThemePluginReject.badVersion);
    }

    final rawCapabilities = decoded['capabilities'];
    if (rawCapabilities is! List ||
        rawCapabilities.isEmpty ||
        rawCapabilities.length > HutatsuThemePluginCapability.values.length) {
      return reject(HutatsuThemePluginReject.badCapability);
    }
    final capabilities = <HutatsuThemePluginCapability>{};
    for (final raw in rawCapabilities) {
      if (raw is! String) {
        return reject(HutatsuThemePluginReject.badCapability);
      }
      final capability = HutatsuThemePluginCapability.fromWire(raw);
      if (capability == null || !capabilities.add(capability)) {
        return reject(HutatsuThemePluginReject.badCapability);
      }
    }

    int? accent;
    int? background;
    int? surface;
    int? surface2;
    final rawColors = decoded['colors'];
    if (rawColors != null) {
      if (rawColors is! Map<String, dynamic> || rawColors.isEmpty) {
        return reject(HutatsuThemePluginReject.badColor);
      }
      for (final entry in rawColors.entries) {
        if (!_colorFields.contains(entry.key)) {
          return reject(HutatsuThemePluginReject.unknownField);
        }
        final value = entry.value;
        if (value is! String || !_colorPattern.hasMatch(value)) {
          return reject(HutatsuThemePluginReject.badColor);
        }
        final argb = 0xFF000000 | int.parse(value.substring(1), radix: 16);
        switch (entry.key) {
          case 'accent':
            accent = argb;
          case 'background':
            background = argb;
          case 'surface':
            surface = argb;
          case 'surface2':
            surface2 = argb;
        }
      }
    }

    double? textScale;
    final rawTextScale = decoded['textScale'];
    if (rawTextScale != null) {
      if (rawTextScale is! num ||
          !rawTextScale.isFinite ||
          rawTextScale < minTextScale ||
          rawTextScale > maxTextScale) {
        return reject(HutatsuThemePluginReject.badSize);
      }
      textScale = rawTextScale.toDouble();
    }

    double? cornerRadius;
    final rawCornerRadius = decoded['cornerRadius'];
    if (rawCornerRadius != null) {
      if (rawCornerRadius is! num ||
          !rawCornerRadius.isFinite ||
          rawCornerRadius < minCornerRadius ||
          rawCornerRadius > maxCornerRadius) {
        return reject(HutatsuThemePluginReject.badSize);
      }
      cornerRadius = rawCornerRadius.toDouble();
    }

    if (accent == null &&
        background == null &&
        surface == null &&
        surface2 == null &&
        textScale == null &&
        cornerRadius == null) {
      return reject(HutatsuThemePluginReject.emptyTheme);
    }

    // Declared capabilities must exactly match what the document uses:
    // no consent bait (asking for more than used) and no silent extras.
    final used = <HutatsuThemePluginCapability>{
      if (accent != null) HutatsuThemePluginCapability.accent,
      if (background != null) HutatsuThemePluginCapability.background,
      if (surface != null || surface2 != null)
        HutatsuThemePluginCapability.surface,
      if (textScale != null) HutatsuThemePluginCapability.textScale,
      if (cornerRadius != null) HutatsuThemePluginCapability.cornerRadius,
    };
    if (used.length != capabilities.length ||
        !used.containsAll(capabilities)) {
      return reject(HutatsuThemePluginReject.capabilityMismatch);
    }

    if (!_contrastOk(
      accent: accent,
      background: background,
      surface: surface,
      surface2: surface2,
    )) {
      return reject(HutatsuThemePluginReject.lowContrast);
    }

    return HutatsuThemePluginResult.ok(
      HutatsuThemePluginPlan._(
        id: id,
        name: name,
        version: version,
        capabilities: capabilities,
        accentArgb: accent,
        backgroundArgb: background,
        surfaceArgb: surface,
        surface2Argb: surface2,
        textScale: textScale,
        cornerRadius: cornerRadius,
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

  /// WCAG contrast against the effective palette. The app is a dark theme
  /// with white primary text, so backgrounds must stay dark enough for
  /// 7:1 primary / 4.5:1 secondary text, surfaces must not invert order,
  /// and the accent must stay visible (3:1 non-text) on the background.
  static bool _contrastOk({
    required int? accent,
    required int? background,
    required int? surface,
    required int? surface2,
  }) {
    final bg = background ?? _defaultBackground;
    final sf = surface ?? _defaultSurface;
    final sf2 = surface2 ?? _defaultSurface2;
    if (_luminance(bg) > _luminance(sf) ||
        _luminance(sf) > _luminance(sf2)) {
      return false;
    }
    for (final base in [bg, sf, sf2]) {
      if (_contrast(_textPrimary, base) < 7.0) return false;
      if (_contrast(_textSecondary, base) < 4.5) return false;
    }
    if (accent != null &&
        (_contrast(accent, bg) < 3.0 || _contrast(accent, sf2) < 3.0)) {
      return false;
    }
    return true;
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

  static double _contrast(int a, int b) {
    final la = _luminance(a);
    final lb = _luminance(b);
    final lighter = math.max(la, lb);
    final darker = math.min(la, lb);
    return (lighter + 0.05) / (darker + 0.05);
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
