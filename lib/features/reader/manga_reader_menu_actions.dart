// Overflow menu and per-page actions for the manga reader
// Extracted from manga_reader_screen.dart (god-file split round 3); behaviour unchanged.
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:gal/gal.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/di/injector.dart';
import '../../core/models/episode.dart';
import '../../core/models/page_content.dart';
import '../../core/reading/read_store.dart';
import '../../core/ui/app_toast.dart';
import '../../core/repository/source_actions.dart' as source_actions;
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import 'reader_chrome.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'manga_reader_models.dart';


/// Overflow menu and per-page actions for the manga reader, extracted from the reader state as its own class
/// (god-file split round 3). Behaviour, text, gestures and focus order
/// are unchanged; everything the state owned arrives as a field,
/// getter, setter or callback, and context/mounted are read live.
class MangaReaderMenuActions {
  MangaReaderMenuActions({
    required this.contextOf,
    required this.mountedOf,
    required this.setState,
    required this.widgetShowIdOf,
    required this.widgetShowTitleOf,
    required this.widgetSourceIdOf,
    required GlobalKey menuButtonKey,
    required this.pagesOf,
    required this.pageIndexOf,
    required this.chapterOf,
    required this.openMangaTranslationSheetFn,
    required this.openSettingsSheetFn
  }) : _menuButtonKey = menuButtonKey;

  final BuildContext Function() contextOf;
  final bool Function() mountedOf;

  /// The owning state's mounted flag, read live at each check.
  bool get mounted => mountedOf();
  final void Function(void Function()) setState;
  final ShowId Function() widgetShowIdOf;
  ShowId get widgetShowId => widgetShowIdOf();
  final String Function() widgetShowTitleOf;
  String get widgetShowTitle => widgetShowTitleOf();
  final SourceId Function() widgetSourceIdOf;
  SourceId get widgetSourceId => widgetSourceIdOf();
  final GlobalKey _menuButtonKey;
  final List<PageImage>? Function() pagesOf;
  List<PageImage>? get _pages => pagesOf();
  final int Function() pageIndexOf;
  int get _pageIndex => pageIndexOf();
  final Episode Function() chapterOf;
  Episode get _chapter => chapterOf();
  final Future<void> Function() openMangaTranslationSheetFn;
  Future<void> _openMangaTranslationSheet() => openMangaTranslationSheetFn();
  final Future<void> Function() openSettingsSheetFn;
  Future<void> _openSettingsSheet() => openSettingsSheetFn();

  /// Direction/Fit/Background/Filter/Comfort, live-applied — mirrors the
  /// shape of NovelReaderScreen's settings sheet (StatefulBuilder + an
  /// `apply` helper that writes to prefs and rebuilds both the sheet and the
  /// reader). Every row is built from reader_chrome.dart's shared
  /// readerSheetRow/ReaderSegmentedControl/readerSheetGroup pieces, so this
  /// sheet, the novel reader's, and Settings -> Reader all read as one
  /// design instead of three different layouts.

  /// The ⋮ menu — a popup anchored to the button, not a bottom sheet.
  ///
  /// A sheet climbing up over the page you're reading is a lot of motion for
  /// three short rows. Reader settings still gets a sheet, because it IS a
  /// panel; this is just the way in.
  Future<void> openReaderMenu() async {
    final chapter = _chapter;
    final pages = _pages;
    final canTranslatePage =
        pages != null && pages.isNotEmpty && _pageIndex < pages.length;
    final canBrowse = source_actions.canOpenInBrowser(
      widgetSourceId,
      ChapterUrl(chapter.url),
    );
    final box = _menuButtonKey.currentContext?.findRenderObject() as RenderBox?;
    final overlay =
        Overlay.of(contextOf()).context.findRenderObject() as RenderBox?;
    if (box == null || overlay == null) return;
    // Anchored under the button it came from, which is what makes it read as
    // that button's menu rather than a new screen.
    final origin = box.localToGlobal(Offset.zero, ancestor: overlay);
    final position = RelativeRect.fromLTRB(
      origin.dx,
      origin.dy + box.size.height + 4,
      overlay.size.width - origin.dx - box.size.width,
      0,
    );

    final picked = await showMenu<MangaReaderMenuAction>(
      context: contextOf(),
      position: position,
      color: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      items: [
        // Hidden rather than greyed when the source has no page for this
        // chapter — see source_actions.chapterWebUrl.
        if (canBrowse) ...[
          PopupMenuItem(
            value: MangaReaderMenuAction.openInWebView,
            child: menuRow(Icons.public_rounded, contextOf().l10n.webView),
          ),
          PopupMenuItem(
            value: MangaReaderMenuAction.openInBrowser,
            child: menuRow(
              Icons.open_in_new_rounded,
              contextOf().l10n.openInBrowser,
            ),
          ),
        ],
        if (canTranslatePage)
          PopupMenuItem(
            key: const ValueKey('reader-menu-translate-page'),
            value: MangaReaderMenuAction.translatePage,
            child: menuRow(
              Icons.translate_rounded,
              contextOf().l10n.mangaPageTranslationTitle,
            ),
          ),
        PopupMenuItem(
          value: MangaReaderMenuAction.toggleRead,
          child: menuRow(
            markedRead
                ? Icons.remove_done_rounded
                : Icons.check_circle_outline_rounded,
            markedRead ? contextOf().l10n.markedUnread : contextOf().l10n.markAsRead,
          ),
        ),
        PopupMenuItem(
          key: const ValueKey('reader-menu-settings'),
          value: MangaReaderMenuAction.settings,
          child: menuRow(Icons.tune_rounded, contextOf().l10n.readingSettings),
        ),
      ],
    );
    if (!mounted || picked == null) return;

    switch (picked) {
      case MangaReaderMenuAction.openInWebView:
        await source_actions.openUrlInSourceWebView(
          WebUrl(await source_actions.resolveChapterWebUrl(
                widgetSourceId,
                ChapterUrl(chapter.url),
              ) ??
              ''),
          title: widgetShowTitle,
        );
      case MangaReaderMenuAction.openInBrowser:
        await openChapterInBrowser(chapter);
      case MangaReaderMenuAction.toggleRead:
        await toggleReadFromMenu();
      case MangaReaderMenuAction.settings:
        await _openSettingsSheet();
      case MangaReaderMenuAction.translatePage:
        await _openMangaTranslationSheet();
    }
  }

  Widget menuRow(IconData icon, String label) => Row(
    children: [
      Icon(icon, size: 20, color: AppColors.textSecondary),
      const SizedBox(width: 12),
      Expanded(
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppText.body,
        ),
      ),
    ],
  );

  bool get markedRead =>
      sl<ReadStore>().finished(widgetSourceId, widgetShowId, ChapterId(_chapter.id));

  Future<void> toggleReadFromMenu() async {
    final now = !markedRead;
    await sl<ReadStore>().setRead(
      widgetSourceId,
      widgetShowId,
      ChapterId(_chapter.id),
      read: now,
    );
    if (!mounted) return;
    setState(() {});
    showAppToast(
      contextOf(),
      now ? contextOf().l10n.markedAsRead : contextOf().l10n.markedUnread,
    );
  }

  String directionLabel(String d) => switch (d) {
    'rtl' => 'Right to left',
    'vertical' => contextOf().l10n.vertical,
    _ => 'Left to right',
  };

  String fitLabel(String f) => switch (f) {
    'width' => 'Width',
    'height' => 'Height',
    'original' => 'Original',
    'smart' => 'Smart',
    _ => 'Contain',
  };

  String backgroundLabel(String b) => switch (b) {
    'white' => contextOf().l10n.colourWhite,
    'gray' => 'Gray',
    'system' => contextOf().l10n.theme,
    _ => contextOf().l10n.colourBlack,
  };

  String filterLabel(String f) => switch (f) {
    'grayscale' => 'Grayscale',
    'invert' => 'Invert',
    'sepia' => 'Sepia',
    _ => contextOf().l10n.subtitleOutlineNone,
  };

  /// Custom tint channel helpers (ARGB int like 0xFFFFBA55).
  static String channelLabel(String ch) => switch (ch) {
    'r' => 'Red',
    'g' => 'Green',
    'b' => 'Blue',
    _ => 'Alpha',
  };

  static int channelValue(int color, String ch) => switch (ch) {
    'r' => (color >> 16) & 0xFF,
    'g' => (color >> 8) & 0xFF,
    'b' => color & 0xFF,
    _ => (color >> 24) & 0xFF,
  };

  static int channelSet(int color, String ch, int v) => switch (ch) {
    'r' => (color & 0xFF00FFFF) | ((v & 0xFF) << 16),
    'g' => (color & 0xFFFF00FF) | ((v & 0xFF) << 8),
    'b' => (color & 0xFFFFFF00) | (v & 0xFF),
    _ => (color & 0x00FFFFFF) | ((v & 0xFF) << 24),
  };

  static Widget channelPill(int value) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    decoration: BoxDecoration(
      color: AppColors.surface2,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      '$value',
      style: AppText.body.copyWith(fontWeight: FontWeight.w600),
    ),
  );

  /// Small tappable pill next to the Brightness row — jumps straight to the
  /// OS-managed brightness. Calls the exact same `setBrightness(-1.0)` +
  /// `applyReaderComfort()` pair the old inline contextOf().l10n.system chip did; only the
  /// styling moved (from a chip in the row to a tag beside its label).
  Widget systemBrightnessTag(bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: active
              ? AppColors.accent.withValues(alpha: 0.18)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: active ? AppColors.accent : AppColors.hairline,
          ),
        ),
        child: Text(
          contextOf().l10n.system,
          style: AppText.caption.copyWith(
            color: active ? AppColors.accent : AppColors.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  /// Long-press on a page — a small sheet offering Save/Share. Both actions
  /// read the page's bytes from the disk cache the visible `CachedNetworkImage`
  /// already populated (`DefaultCacheManager().getSingleFile`, with the
  /// page's own CF headers so a protected source resolves the same way the
  /// reader itself does) rather than issuing a second download.
  Future<void> showPageActions(PageImage page) async {
    final action = await showModalBottomSheet<MangaPageAction>(
      context: contextOf(),
      backgroundColor: Colors.transparent,
      builder: (ctx) => ReaderSheetShell(
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.textTertiary.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                pageActionRow(
                  Icons.download_rounded,
                  'Save to gallery',
                  () => Navigator.pop(ctx, MangaPageAction.save),
                ),
                pageActionRow(
                  Icons.ios_share_rounded,
                  contextOf().l10n.share,
                  () => Navigator.pop(ctx, MangaPageAction.share),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (action == null) return;
    switch (action) {
      case MangaPageAction.save:
        await savePage(page);
      case MangaPageAction.share:
        await sharePage(page);
    }
  }

  Widget pageActionRow(IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        child: Row(
          children: [
            Icon(icon, color: AppColors.textPrimary, size: 22),
            const SizedBox(width: 16),
            Text(label, style: AppText.body),
          ],
        ),
      ),
    );
  }

  /// Saves the page to the device gallery — same `gal` call/retry shape as
  /// the player's own screenshot save (`player_controller.dart`'s
  /// `captureScreenshot`): try the write, and only request the runtime
  /// permission on the older-Android/iOS path where it throws.
  Future<void> savePage(PageImage page) async {
    try {
      final file = await DefaultCacheManager().getSingleFile(
        page.url,
        headers: page.headers ?? const {},
      );
      final bytes = await file.readAsBytes();
      final name = 'Hutatsu_${DateTime.now().millisecondsSinceEpoch}';
      try {
        await Gal.putImageBytes(bytes, name: name);
      } on GalException {
        await Gal.requestAccess();
        await Gal.putImageBytes(bytes, name: name);
      }
      toast('Saved to gallery');
    } catch (_) {
      toast('Save failed');
    }
  }

  Future<void> sharePage(PageImage page) async {
    try {
      final file = await DefaultCacheManager().getSingleFile(
        page.url,
        headers: page.headers ?? const {},
      );
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path)]));
    } catch (_) {
      toast('Share failed');
    }
  }

  /// Hand the chapter's page to the system browser.
  ///
  /// `launchUrl` returns false rather than throwing when nothing can open the
  /// link — no browser installed, which is normal on a TV box — so say so
  /// instead of looking like the tap did nothing.
  Future<void> openChapterInBrowser(Episode chapter) async {
    // Ask the source where this chapter actually lives; falls back to the
    // plain join when it can't say (see resolveChapterWebUrl).
    final url = await source_actions.resolveChapterWebUrl(
      widgetSourceId,
      ChapterUrl(chapter.url),
    );
    if (url == null || url.isEmpty) return;
    if (!mounted) return;
    final ok = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!ok) {
      if (!mounted) return;
      toast(contextOf().l10n.couldNotOpenSourceSite);
    }
  }

  void toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(contextOf())
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}
