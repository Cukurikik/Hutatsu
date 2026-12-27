// Shared accessibility helpers for the Detail screen (phone + TV): the
// muted-text colour that still passes WCAG AA on Detail surfaces, an
// accent fill dark enough for white text, and the spoken status line for
// an episode / chapter (watched, in progress, not started yet) that the
// visual dimming, check mark and progress bar only imply.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';

/// Muted text on Detail surfaces. The old neutral grey (0xFF8E8E99)
/// fell to 4.12:1 on the J Deep Ocean surface2 (#12314D), below AA.
/// This sky-tinted step is 7.87:1 on bg, 6.76:1 on surface and
/// 5.56:1 on surface2 — above AA on every stock surface, above
/// textTertiary (#7FA8C4, 5.28:1 on surface2) and still visibly
/// dimmer than textSecondary (#9FC3DE) so the watched/read
/// hierarchy survives.
const Color detailMutedText = Color(0xFF86ACC8);

/// WCAG contrast ratio between two opaque colours, 1..21.
double detailContrastRatio(Color a, Color b) {
  double luminance(Color c) {
    double channel(double v) =>
        v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * channel(c.r) +
        0.7152 * channel(c.g) +
        0.0722 * channel(c.b);
  }

  final la = luminance(a);
  final lb = luminance(b);
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

/// The accent as a fill behind white text (selected tab / range chip,
/// resume tile, filler badge). The default Deep Ocean accent with
/// white text is 2.77:1 — below AA for the small bold labels these carry — and a
/// user-picked light accent is worse. Darken toward black in small
/// steps, hue preserved, until white text reaches 4.5:1. An accent
/// that already passes is returned untouched.
///
/// NOT for TagBadge: there the colour is the label text itself on a
/// 15% tint of the same colour, so darkening lowers the label's
/// contrast (default accent 5.5:1 plain on its tint, darkened
/// below AA, on the
/// Detail background). Badge labels take the plain accent.
Color detailAccentFill(Color accent) {
  if (detailContrastRatio(Colors.white, accent) >= 4.5) return accent;
  for (var t = 0.05; t < 1.0; t += 0.05) {
    final darkened = Color.lerp(accent, Colors.black, t) ?? accent;
    if (detailContrastRatio(Colors.white, darkened) >= 4.5) return darkened;
  }
  return Colors.black;
}

/// The spoken status of one episode / chapter, for the semantics label
/// of its row, grid tile or TV card: watched/read, the watched percent
/// while in progress, or not started yet — plus the resume, filler and
/// bookmarked marks that are otherwise colour/badge only. Parts are
/// joined with commas; empty parts are dropped.
String detailUnitStatusLabel(
  AppLocalizations l10n, {
  required bool done,
  required bool inProgress,
  required double fraction,
  bool reading = false,
  bool resume = false,
  bool filler = false,
  bool bookmarked = false,
}) {
  final percent = (fraction.clamp(0.0, 1.0) * 100).round();
  final parts = <String>[
    if (done)
      reading ? l10n.detailRead : l10n.detailWatched
    else if (inProgress && percent > 0)
      reading ? l10n.percentRead(percent) : l10n.percentWatched(percent)
    else
      reading ? l10n.detailNotRead : l10n.detailNotWatched,
    if (resume) l10n.continueLabel,
    if (filler) l10n.fillerBadge,
    if (bookmarked) l10n.bookmarked,
  ];
  return parts.join(', ');
}
