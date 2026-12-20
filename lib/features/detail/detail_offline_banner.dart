import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../core/theme/app_colors.dart';

/// Honest stale-data banner for a Detail page served from the offline
/// cache: says it is offline, when the snapshot was saved, and that
/// episodes/progress may be out of date. Shared by phone and TV; on TV it
/// is display-only (never focusable, so D-pad traversal is unchanged).
/// The relative age ticks while the page stays open, so "just now" does
/// not sit there for an hour. Callers place it in the layout flow (below
/// the body), never overlaid on content.
class DetailOfflineBanner extends StatefulWidget {
  const DetailOfflineBanner({
    super.key,
    required this.savedAt,
    this.tv = false,
    this.now,
  });

  final DateTime savedAt;
  final bool tv;

  /// Injectable for tests; defaults to the wall clock (and disables the
  /// tick, so a test's fixed clock stays fixed).
  final DateTime? now;

  @override
  State<DetailOfflineBanner> createState() => _DetailOfflineBannerState();
}

class _DetailOfflineBannerState extends State<DetailOfflineBanner> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    if (widget.now == null) {
      _tick = Timer.periodic(const Duration(seconds: 30), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final savedAt = widget.savedAt;
    final tv = widget.tv;
    final l10n = context.l10n;
    final age = detailOfflineAgeLabel(
      savedAt,
      widget.now ?? DateTime.now(),
      justNow: l10n.detailOfflineJustNow,
      minutesAgo: l10n.detailOfflineMinutesAgo,
      hoursAgo: l10n.detailOfflineHoursAgo,
      daysAgo: l10n.detailOfflineDaysAgo,
    );
    final stamp =
        '${savedAt.year}-${_two(savedAt.month)}-${_two(savedAt.day)} '
        '${_two(savedAt.hour)}:${_two(savedAt.minute)}';
    return ExcludeFocus(
      child: Container(
        margin: EdgeInsets.fromLTRB(tv ? 48 : 16, 0, tv ? 48 : 16, tv ? 32 : 16),
        padding: EdgeInsets.symmetric(
          horizontal: tv ? 20 : 14,
          vertical: tv ? 14 : 10,
        ),
        decoration: BoxDecoration(
          color: AppColors.surface.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(tv ? 16 : 14),
          border: Border.all(color: AppColors.hairline),
        ),
        child: Row(
          children: [
            Icon(
              Icons.wifi_off_rounded,
              size: tv ? 26 : 20,
              color: AppColors.textSecondary,
            ),
            SizedBox(width: tv ? 14 : 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    l10n.detailOfflineTitle,
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: tv ? 19 : 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l10n.detailOfflineBody('$stamp ($age)'),
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: tv ? 16 : 12.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _two(int v) => v.toString().padLeft(2, '0');
}

/// Relative age of a cached snapshot, worded by the caller's l10n.
String detailOfflineAgeLabel(
  DateTime savedAt,
  DateTime now, {
  required String justNow,
  required String Function(int minutes) minutesAgo,
  required String Function(int hours) hoursAgo,
  required String Function(int days) daysAgo,
}) {
  final age = now.difference(savedAt);
  // A stamp slightly ahead of the clock is skew (decode rejects anything
  // beyond five minutes); the absolute stamp beside this label stays the
  // honest reference either way.
  if (age.isNegative || age.inMinutes < 1) return justNow;
  if (age.inMinutes < 60) return minutesAgo(age.inMinutes);
  if (age.inHours < 24) return hoursAgo(age.inHours);
  return daysAgo(age.inDays);
}
