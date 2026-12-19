/// PubDev21 `epub_view` adoption foundation (pure policy, no dependency).
///
/// The package is NOT added and no reader surface is wired by this file.
/// Adoption stays closed until every proof below is supplied by a later
/// round: the exact pin resolves on the project baseline, its licence is
/// re-verified for that pin, the reader wiring is reviewed in a free
/// reader territory, and a CFI round-trip is proven on a real book.
/// Until then every decision falls back to the existing HTML reader, so
/// a book is never lost because an unproven renderer was preferred.
///
/// Nothing here logs or persists a title, path, or CFI. Decisions carry
/// only closed reason codes.
library;

/// Exact pin candidate from the pub.dev queue. A different version is a
/// different adoption decision, never a silent upgrade.
const String epubViewPinnedVersion = '3.3.0';

/// Longest CFI accepted. Real CFIs are far shorter; anything longer is
/// treated as corrupt or hostile input, not truncated into validity.
const int epubCfiMaxLength = 512;

/// Spine caps for a render plan. Container-level zip-bomb validation is
/// owned by the local-library validator; these only bound what a
/// renderer may be asked to lay out.
const int epubMaxSpineItems = 2000;
const int epubMaxSpineItemBytes = 32 * 1024 * 1024;

enum EpubRenderRoute { epubView, htmlFallback }

enum EpubDecisionReason {
  adopted,
  gateClosed,
  pinMismatch,
  resolveUnproven,
  licenceUnverified,
  wiringUnreviewed,
  cfiRoundTripUnproven,
  invalidCfi,
  invalidProgress,
  chapterOutOfRange,
  scriptedSpineItem,
  remoteResource,
  spineTooLarge,
  unsupportedMediaType,
}

/// Proofs a later adoption round must supply. All default to unproven,
/// so the default policy can never select the new renderer.
class EpubViewAdoptionGate {
  const EpubViewAdoptionGate({
    this.version = epubViewPinnedVersion,
    this.resolveProven = false,
    this.licenceVerified = false,
    this.wiringReviewed = false,
    this.cfiRoundTripProven = false,
  });

  final String version;
  final bool resolveProven;
  final bool licenceVerified;
  final bool wiringReviewed;
  final bool cfiRoundTripProven;

  /// First unmet proof, or null when adoption may proceed.
  EpubDecisionReason? get blocker {
    if (version != epubViewPinnedVersion) {
      return EpubDecisionReason.pinMismatch;
    }
    if (!resolveProven) return EpubDecisionReason.resolveUnproven;
    if (!licenceVerified) return EpubDecisionReason.licenceUnverified;
    if (!wiringReviewed) return EpubDecisionReason.wiringUnreviewed;
    if (!cfiRoundTripProven) {
      return EpubDecisionReason.cfiRoundTripUnproven;
    }
    return null;
  }

  bool get isOpen => blocker == null;
}

/// A validated EPUB Canonical Fragment Identifier.
///
/// Only the structural subset a resume position needs is accepted:
/// `epubcfi(/step/step[assertion]!/step/step:offset)`. Assertions may
/// hold plain identifiers only. URLs, whitespace, control/bidi
/// characters, parent traversal, and unbalanced brackets are rejected
/// whole rather than repaired.
class EpubCfi {
  const EpubCfi._(this.value, this.spineStep, this.characterOffset);

  final String value;

  /// First step after the package-document step (the spine reference).
  final int spineStep;

  /// Character offset inside the addressed text node, 0 when absent.
  final int characterOffset;

  static final RegExp _step = RegExp(r'^/([1-9][0-9]*)(\[[A-Za-z0-9._-]+\])?$');
  static final RegExp _offset = RegExp(r'^:([0-9]+)$');

  static EpubCfi? tryParse(String? raw) {
    if (raw == null || raw.isEmpty || raw.length > epubCfiMaxLength) {
      return null;
    }
    if (!raw.startsWith('epubcfi(') || !raw.endsWith(')')) return null;
    final inner = raw.substring('epubcfi('.length, raw.length - 1);
    if (inner.isEmpty || inner.contains('..') || inner.contains('://')) {
      return null;
    }
    for (final unit in inner.codeUnits) {
      // Printable ASCII only: no whitespace, controls, or bidi marks.
      if (unit < 0x21 || unit > 0x7e) return null;
    }
    final bang = inner.indexOf('!');
    if (bang <= 0 || bang != inner.lastIndexOf('!')) return null;
    final packagePart = inner.substring(0, bang);
    var contentPart = inner.substring(bang + 1);
    if (contentPart.isEmpty) return null;

    var offset = 0;
    final colon = contentPart.lastIndexOf(':');
    if (colon >= 0) {
      final match = _offset.firstMatch(contentPart.substring(colon));
      if (match == null) return null;
      offset = int.tryParse(match.group(1)!) ?? -1;
      if (offset < 0) return null;
      contentPart = contentPart.substring(0, colon);
      if (contentPart.isEmpty) return null;
    }

    final packageSteps = _parseSteps(packagePart);
    final contentSteps = _parseSteps(contentPart);
    if (packageSteps == null || contentSteps == null) return null;
    // Package part addresses the spine item: /6/<spine step>.
    if (packageSteps.length < 2) return null;
    return EpubCfi._(raw, packageSteps[1], offset);
  }

  static List<int>? _parseSteps(String part) {
    if (!part.startsWith('/')) return null;
    final pieces = part.substring(1).split('/');
    if (pieces.isEmpty || pieces.any((p) => p.isEmpty)) return null;
    final steps = <int>[];
    for (final piece in pieces) {
      final match = _step.firstMatch('/$piece');
      if (match == null) return null;
      final value = int.tryParse(match.group(1)!);
      if (value == null || value <= 0) return null;
      steps.add(value);
    }
    return steps;
  }
}

/// One spine item as the renderer would receive it.
class EpubSpineItem {
  const EpubSpineItem({
    required this.mediaType,
    required this.byteLength,
    this.scripted = false,
    this.remoteResources = const [],
  });

  final String mediaType;
  final int byteLength;
  final bool scripted;

  /// Absolute URLs the item would fetch. Any entry blocks the new
  /// renderer: a local book must render fully offline.
  final List<String> remoteResources;
}

class EpubRenderDecision {
  const EpubRenderDecision(this.route, this.reason, {this.cfi});

  final EpubRenderRoute route;
  final EpubDecisionReason reason;

  /// Validated resume CFI, present only on the epubView route.
  final EpubCfi? cfi;

  bool get usesEpubView => route == EpubRenderRoute.epubView;
}

/// Decide how a book opens. Every failure is a fallback to the HTML
/// reader at a safe position, never a refusal to open the book.
EpubRenderDecision decideEpubRender({
  required EpubViewAdoptionGate gate,
  required List<EpubSpineItem> spine,
  required int chapterIndex,
  String? resumeCfi,
  double? progress,
}) {
  EpubRenderDecision fallback(EpubDecisionReason reason) =>
      EpubRenderDecision(EpubRenderRoute.htmlFallback, reason);

  final blocker = gate.blocker;
  if (blocker != null) return fallback(blocker);
  if (spine.isEmpty || spine.length > epubMaxSpineItems) {
    return fallback(EpubDecisionReason.spineTooLarge);
  }
  if (chapterIndex < 0 || chapterIndex >= spine.length) {
    return fallback(EpubDecisionReason.chapterOutOfRange);
  }
  if (progress != null &&
      (!progress.isFinite || progress < 0 || progress > 1)) {
    return fallback(EpubDecisionReason.invalidProgress);
  }
  for (final item in spine) {
    if (item.byteLength < 0 || item.byteLength > epubMaxSpineItemBytes) {
      return fallback(EpubDecisionReason.spineTooLarge);
    }
    if (item.mediaType != 'application/xhtml+xml' &&
        item.mediaType != 'text/html') {
      return fallback(EpubDecisionReason.unsupportedMediaType);
    }
    if (item.scripted) {
      return fallback(EpubDecisionReason.scriptedSpineItem);
    }
    if (item.remoteResources.isNotEmpty) {
      return fallback(EpubDecisionReason.remoteResource);
    }
  }
  EpubCfi? cfi;
  if (resumeCfi != null) {
    cfi = EpubCfi.tryParse(resumeCfi);
    if (cfi == null) return fallback(EpubDecisionReason.invalidCfi);
  }
  return EpubRenderDecision(
    EpubRenderRoute.epubView,
    EpubDecisionReason.adopted,
    cfi: cfi,
  );
}

/// Whether a reading position may be persisted. Incognito and an
/// unloaded identity both fail closed; the position itself (CFI) is
/// reading history and is never written in either state.
bool epubPositionMayPersist({
  required bool incognito,
  required bool identityLoaded,
}) =>
    !incognito && identityLoaded;
