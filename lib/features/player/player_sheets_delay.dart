import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/subtitle_language.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';
import 'player_sheets_color.dart';

class DelayAdjusterState extends State<DelayAdjuster> {
  late int psMs = widget.initial.inMilliseconds;
  static const int psStep = 250;

  // The two-tap captures themselves live on the controller (via [widget.sync])
  // so they survive closing the sheet; here we only hold the transient note.
  String? note;
  Timer? noteTimer;

  @override
  void dispose() {
    noteTimer?.cancel();
    super.dispose();
  }

  void bump(int delta) {
    setState(() => psMs = (psMs + delta).clamp(-30000, 30000));
    widget.onChanged(Duration(milliseconds: psMs));
  }

  void psCapture(bool voice) {
    final delta = widget.sync!.capture(voice);
    if (delta != null) {
      // Both points captured → the controller applied the offset; mirror it.
      setState(() => psMs = widget.sync!.currentMs().clamp(-30000, 30000));
      final s = (delta / 1000).toStringAsFixed(2);
      flashNote(context.l10n.alignedDelay('${delta >= 0 ? '+' : ''}$s'));
    } else {
      setState(() {}); // reflect the single-capture highlight
    }
  }

  void flashNote(String msg) {
    noteTimer?.cancel();
    setState(() => note = msg);
    noteTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => note = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final secs = (psMs / 1000).toStringAsFixed(2);
    final shown = psMs > 0 ? '+${secs}s' : '${secs}s';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.label,
                  style: AppText.body.copyWith(color: AppColors.textPrimary),
                ),
              ),
              stepBtn(
                Icons.remove_rounded,
                () => bump(-psStep),
                semanticLabel: context.l10n.decreaseDelay(
                  widget.label.toLowerCase(),
                ),
              ),
              SizedBox(
                width: 72,
                child: Text(
                  shown,
                  textAlign: TextAlign.center,
                  style: AppText.body.copyWith(
                    color: psMs == 0
                        ? AppColors.textSecondary
                        : AppColors.accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              stepBtn(
                Icons.add_rounded,
                () => bump(psStep),
                semanticLabel: context.l10n.increaseDelay(
                  widget.label.toLowerCase(),
                ),
              ),
              IconButton(
                tooltip: context.l10n.reset,
                icon: const Icon(
                  Icons.restart_alt_rounded,
                  color: AppColors.textSecondary,
                  size: 20,
                ),
                onPressed: psMs == 0 ? null : () => bump(-psMs),
              ),
            ],
          ),
        ),
        if (widget.sync != null) syncSection(),
      ],
    );
  }

  Widget syncSection() {
    final s = widget.sync!;
    final voiceOn = s.voiceOn();
    final textOn = s.textOn();
    // Progress-aware hint so it's obvious what to do next (and that a capture
    // is still pending after you reopen the sheet).
    final hint =
        note ??
        (voiceOn
            ? context.l10n.subtitleSyncVoiceCaptured
            : textOn
            ? context.l10n.subtitleSyncTextCaptured
            : context.l10n.subtitleSyncHint);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  hint,
                  style: AppText.caption.copyWith(
                    color: (note != null || voiceOn || textOn)
                        ? AppColors.accent
                        : AppColors.textTertiary,
                  ),
                ),
              ),
              // Cancel a pending capture without applying anything.
              if (voiceOn || textOn)
                InkWell(
                  onTap: () {
                    s.clear();
                    noteTimer?.cancel();
                    setState(() => note = null);
                  },
                  borderRadius: BorderRadius.circular(6),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    child: Text(
                      context.l10n.clear,
                      style: AppText.caption.copyWith(
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: syncBtn(
                  context.l10n.voiceHeard,
                  Icons.hearing_rounded,
                  voiceOn,
                  () => psCapture(true),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: syncBtn(
                  context.l10n.subtitleSeen,
                  Icons.subtitles_rounded,
                  textOn,
                  () => psCapture(false),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget syncBtn(String label, IconData icon, bool done, VoidCallback onTap) {
    return Material(
      color: done
          ? AppColors.accent.withValues(alpha: 0.18)
          : AppColors.surface2,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
                color: done ? AppColors.accent : AppColors.textSecondary,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.caption.copyWith(
                    color: done ? AppColors.accent : AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget stepBtn(IconData icon, VoidCallback onTap, {String? semanticLabel}) =>
      Semantics(
        button: true,
        label: semanticLabel,
        child: Material(
          color: AppColors.surface2,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Icon(icon, color: AppColors.textPrimary, size: 20),
            ),
          ),
        ),
      );
}
/// "Stats for nerds" info panel — shows the user-selected [fields] (keys from
/// [kPlayerInfoFields]) in a translucent top-left card, refreshed ~1×/sec.
/// Read-only; auto-shown with the controls.
class SheetSectionHeader extends StatelessWidget {
  const SheetSectionHeader(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 2),
      child: Text(
        label.toUpperCase(),
        style: AppText.caption.copyWith(
          color: AppColors.textTertiary,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}
/// What to call a track in the picker: its own name when that name says
/// something, otherwise the language it reports, otherwise [fallback].
///
/// The language is spelled out rather than shown as the code the stream
/// carries, so this reads "English" and not "eng".
///
/// [titleSaysSomething] is [titlesSaySomething] over the whole list, because
/// whether a title is worth showing cannot be judged one track at a time.
String trackLabel(
  String? title,
  String? language,
  String fallback, {
  bool titleSaysSomething = true,
}) {
  final name = title?.trim();
  if (titleSaysSomething && name != null && name.isNotEmpty) return name;
  final lang = language?.trim();
  if (lang != null && lang.isNotEmpty) {
    return languageOfSource(lang)?.name ?? lang;
  }
  return fallback;
}
/// Whether a set of track titles is worth showing at all.
///
/// Two ways they are not. A release can stamp its own branding into every
/// track — one source labels all of its audio AND its subtitles
/// a site name plus a dot, which names nothing and makes two audio tracks look
/// identical — so a title shared by every track is no title. And a title with
/// no spaces but a dot in it is a domain or a filename, not a name, which
/// catches the same thing when there is only one track to compare.
bool titlesSaySomething(Iterable<String?> titles) {
  final named = titles
      .map((t) => t?.trim() ?? '')
      .where((t) => t.isNotEmpty)
      .toList();
  if (named.isEmpty) return false;
  if (named.every((t) => !t.contains(' ') && t.contains('.'))) return false;
  return named.length < 2 || named.toSet().length > 1;
}
