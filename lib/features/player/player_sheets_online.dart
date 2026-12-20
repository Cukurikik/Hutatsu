import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/di/injector.dart';
import '../../core/error/human_error.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/subtitle_language.dart';
import '../../core/playback/subtitle_search_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import 'player_controller.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'player_sheets_audio.dart';
import 'player_sheets_style.dart';
import 'player_sheets_color.dart';

class OnlineSubtitleSheetState extends State<OnlineSubtitleSheet> {
  final service = SubtitleSearchService();
  late final TextEditingController query = TextEditingController(
    text: widget.initialQuery,
  );

  /// ISO-639-1 code for the selected search language, or '' = any language.
  late String selectedLang = widget.initialLanguage;

  bool searching = false;
  bool downloading = false;
  String? psError;
  List<SubtitleSearchResult> psResults = const [];

  @override
  void initState() {
    super.initState();
    if (widget.initialQuery.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => search());
    }
  }

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  Future<void> search() async {
    final q = query.text.trim();
    if (q.isEmpty || searching) return;
    FocusScope.of(context).unfocus();
    setState(() {
      searching = true;
      psError = null;
      psResults = const [];
    });
    try {
      final results = await service.search(
        q,
        language: selectedLang.isEmpty ? '' : selectedLang,
        imdbId: widget.imdbId,
        tmdbId: widget.tmdbId,
      );
      if (!mounted) return;
      setState(() {
        psResults = results;
        searching = false;
        if (results.isEmpty) {
          psError = context.l10n.noSubtitlesFoundFor(q);
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        searching = false;
        // SubtitleSearchException messages are specific and human
        // (missing key, quota, rejected key) and stay; anything else
        // is raw system/network text and goes through human_error.
        psError = e is SubtitleSearchException
            ? e.message
            : context.l10n.searchFailedWithError(
                humanErrorMessage(context.l10n, e),
              );
      });
    }
  }

  Future<void> pick(SubtitleSearchResult r) async {
    if (downloading) return;
    setState(() {
      downloading = true;
      psError = null;
    });
    try {
      final path = await service.download(r);
      if (!mounted) return;
      await widget.onApply(path);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        downloading = false;
        psError = e is SubtitleSearchException
            ? e.message
            : context.l10n.downloadFailedWithError(
                humanErrorMessage(context.l10n, e),
              );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.of(context).size.height;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, 10 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            margin: const EdgeInsets.symmetric(vertical: 10),
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.surface2,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Text(
              context.l10n.searchSubtitlesOnline,
              style: AppText.headline,
            ),
          ),
          // Language picker — defaults to the user's preferred subtitle
          // language (when set in Settings) and lets the user change it
          // per-search without leaving the sheet.
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
            child: Row(
              children: [
                Text(
                  context.l10n.language,
                  style: AppText.caption.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(width: 8),
                DropdownButton<String>(
                  value: selectedLang.isEmpty ? '' : selectedLang,
                  dropdownColor: AppColors.surface2,
                  style: AppText.body.copyWith(color: AppColors.textPrimary),
                  underline: const SizedBox.shrink(),
                  items: [
                    DropdownMenuItem(
                      value: '',
                      child: Text(
                        context.l10n.any,
                        style: AppText.body.copyWith(
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    for (final lang in kSubtitleLanguages)
                      DropdownMenuItem(
                        value: lang.iso1,
                        child: Text(
                          lang.name,
                          style: AppText.body.copyWith(
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() => selectedLang = v);
                  },
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: TextField(
              controller: query,
              autofocus: widget.initialQuery.trim().isEmpty,
              textInputAction: TextInputAction.search,
              cursorColor: AppColors.accent,
              style: AppText.body.copyWith(color: AppColors.textPrimary),
              decoration: InputDecoration(
                hintText: context.l10n.movieOrShowTitle,
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.arrow_forward_rounded, size: 20),
                  tooltip: context.l10n.search,
                  onPressed: search,
                ),
              ),
              onSubmitted: (_) => search(),
            ),
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: h * 0.42),
            child: psBody(),
          ),
        ],
      ),
    );
  }

  Widget psBody() {
    if (searching) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: 28),
        child: Center(
          child: SizedBox(
            width: 26,
            height: 26,
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              color: AppColors.accent,
            ),
          ),
        ),
      );
    }
    if (psError != null && psResults.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 22),
        child: Center(
          child: Text(
            psError!,
            textAlign: TextAlign.center,
            style: AppText.body.copyWith(color: AppColors.textSecondary),
          ),
        ),
      );
    }
    return Stack(
      children: [
        ListView(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          children: [
            if (psError != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 6),
                child: Text(
                  psError!,
                  style: AppText.caption.copyWith(color: AppColors.accent),
                ),
              ),
            for (final r in psResults)
              SheetRow(
                label: r.language.isNotEmpty
                    ? '[${r.language.toUpperCase()}] ${r.name}'
                    : r.name,
                active: false,
                onTap: () => pick(r),
              ),
          ],
        ),
        if (downloading)
          Positioned.fill(
            child: ColoredBox(
              color: Color(0x66000000),
              child: Center(
                child: SizedBox(
                  width: 26,
                  height: 26,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: AppColors.accent,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
/// "Translate subtitles to…": the language list as a bottom sheet. Returns the
/// ISO-639-1 code picked, or null when dismissed. Shared by both players.
Future<String?> showTranslateLanguageSheet(
  BuildContext context, {
  required String current,
  ValueChanged<ModalRoute<dynamic>?>? onRoute,
}) {
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (sheetContext) {
      onRoute?.call(ModalRoute.of(sheetContext));
      return SheetSurface(
        child: SafeArea(
          top: false,
          child: SheetColumn(
            header: sheetContext.l10n.translateSubtitlesTo,
            children: [
              for (final lang in kSubtitleLanguages)
                SheetRow(
                  label: lang.name,
                  active: lang.iso1 == current,
                  onTap: () => Navigator.pop(sheetContext, lang.iso1),
                ),
            ],
          ),
        ),
      );
    },
  );
}
/// Opens the online subtitle search (OpenSubtitles) as a bottom sheet. Shared
/// by the MPV player and the native Android player; [onApply] gets the path of
/// the downloaded subtitle file.
Future<void> showOnlineSubtitleSheet(
  BuildContext context, {
  required String initialQuery,
  required Future<void> Function(String localPath) onApply,
  ImdbId? imdbId,
  TmdbId? tmdbId,
  ValueChanged<ModalRoute<dynamic>?>? onRoute,
}) {
  // Default the manual search to the preferred language, falling back to
  // English when none is set.
  final preferred = sl<PlaybackPrefs>().preferredSubtitleLanguage;
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (sheetContext) {
      onRoute?.call(ModalRoute.of(sheetContext));
      return SheetSurface(
        blur: true,
        opacity: 0.82,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        child: SafeArea(
          top: false,
          child: OnlineSubtitleSheet(
            initialQuery: initialQuery,
            initialLanguage: preferred.isEmpty ? 'en' : preferred,
            imdbId: imdbId,
            tmdbId: tmdbId,
            onApply: onApply,
          ),
        ),
      );
    },
  );
}
/// Opens the Subtitle-style sheet (font / colour / background / position /
/// size). Lives over whatever opened it; changes apply live via the controller.
/// Opens the shared Subtitle-style sheet (live preview + all controls). Pass a
/// [controller] from the player so changes apply to the video live; pass null
/// from Settings, where there's no active player and it just persists prefs.
Future<void> openSubtitleStyleSheet(
  BuildContext context,
  PlayerCubit? controller,
  VoidCallback onInteract, {
  Future<void> Function()? onStyleChanged,
  ValueChanged<ModalRoute<dynamic>?>? onRoute,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (sheetContext) {
      onRoute?.call(ModalRoute.of(sheetContext));
      return SheetSurface(
        blur: true,
        opacity: 0.82,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        child: SafeArea(
          top: false,
          child: SubtitleStyleSheet(
            controller: controller,
            onInteract: onInteract,
            onStyleChanged: onStyleChanged,
          ),
        ),
      );
    },
  );
}
/// Live subtitle styling: bundled-font picker, text colour swatches, a
/// background-opacity slider, a vertical-position slider, and size. Each change
/// persists to [PlaybackPrefs] and re-applies via [PlayerCubit.applySubtitleStyle].
class SubtitleStyleSheet extends StatefulWidget {
  const SubtitleStyleSheet({super.key,     required this.controller,
    required this.onInteract,
    this.onStyleChanged,
  });
  final PlayerCubit? controller;
  final VoidCallback onInteract;
  final Future<void> Function()? onStyleChanged;

  @override
  State<SubtitleStyleSheet> createState() => SubtitleStyleSheetState();
}
