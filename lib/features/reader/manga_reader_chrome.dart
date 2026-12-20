// Top/bottom bars, error/message views and chapter sheet for the manga reader
// Extracted from manga_reader_screen.dart (god-file split round 3); behaviour unchanged.
import 'dart:async';
import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../core/di/injector.dart';
import '../../core/mangayomi/mangayomi_cloudflare.dart';
import '../../core/models/episode.dart';
import '../../core/reading/chapter_nav.dart';
import '../../core/reading/manga_translation/manga_page_translation_models.dart';
import '../../core/ui/native_page_provider.dart';
import '../../core/download/cbz_image.dart';
import '../../core/models/page_content.dart';
import '../../core/repository/source_actions.dart' as source_actions;
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/reading/page_mark_store.dart';
import '../../core/reading/reader_prefs.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import 'reader_chrome.dart';
import 'reader_tap_zone_overlay.dart';
import 'reader_auto_scroll.dart';
import 'reader_auto_scroll_ui.dart';
import '../../l10n/l10n.dart';
import 'manga_translation_floating_control.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'manga_reader_models.dart';
import 'reader_scrubber_marks.dart';


/// Top/bottom bars, error/message views and chapter sheet for the manga reader, extracted from the reader state as its own class
/// (god-file split round 3). Behaviour, text, gestures and focus order
/// are unchanged; everything the state owned arrives as a field,
/// getter, setter or callback, and context/mounted are read live.
class MangaReaderChrome {
  MangaReaderChrome({
    required this.contextOf,
    required this.mountedOf,
    required this.setState,
    required this.widgetShowTitleOf,
    required this.widgetShowIdOf,
    required this.peekOf,
    required this.widgetSourceIdOf,
    required this.autoScrollOf,
    required GlobalKey menuButtonKey,
    required this.indexOf,
    required this.chaptersOf,
    required this.pageControllerOf,
    required this.verticalControllerOf,
    required this.errorOf,
    required this.cloudflareUrlOf,
    required this.solvingCloudflareOf,
    required this.assignSolvingCloudflare,
    required this.pagesOf,
    required ValueNotifier<int> pageIndexVN,
    required this.pageIndexOf,
    required Map<String, MangaPageTranslationResult> translatedPages,
    required Map<String, MangaTranslationPage> failedTranslationPages,
    required this.translationChapterIndexOf,
    required this.translationCompletedPagesOf,
    required this.translationTotalPagesOf,
    required this.chapterTranslationRunningOf,
    required this.chapterTranslationStopRequestedOf,
    required this.chapterTranslationStoppedOf,
    required this.showChapterTranslationsOf,
    required this.assignShowChapterTranslations,
    required this.chromeVisibleOf,
    required this.assignChromeVisible,
    required this.assignSeeking,
    required this.chapterOf,
    required this.nextIndexOf,
    required this.prevIndexOf,
    required this.loadFn,
    required this.requestMangaTranslationStopFn,
    required this.onFloatingMangaTranslationTapFn,
    required this.goToChapterFn,
    required this.seekToPageFn,
    required this.commitSeekFn,
    required this.effectiveDirectionFn,
    required this.slotAtFn,
    required this.openReaderMenuFn
  }) : _menuButtonKey = menuButtonKey, _pageIndexVN = pageIndexVN, _translatedPages = translatedPages, _failedTranslationPages = failedTranslationPages;

  final BuildContext Function() contextOf;
  final bool Function() mountedOf;

  /// The owning state's mounted flag, read live at each check.
  bool get mounted => mountedOf();
  final void Function(void Function()) setState;
  final String Function() widgetShowTitleOf;
  String get widgetShowTitle => widgetShowTitleOf();
  final ShowId Function() widgetShowIdOf;
  ShowId get widgetShowId => widgetShowIdOf();
  final bool Function() peekOf;
  bool get _peek => peekOf();
  final SourceId Function() widgetSourceIdOf;
  SourceId get widgetSourceId => widgetSourceIdOf();
  final ReaderAutoScroll Function() autoScrollOf;
  ReaderAutoScroll get _autoScroll => autoScrollOf();
  final GlobalKey _menuButtonKey;
  final int Function() indexOf;
  int get _index => indexOf();
  final List<Episode> Function() chaptersOf;
  List<Episode> get _chapters => chaptersOf();
  final PageController Function() pageControllerOf;
  PageController get _pageController => pageControllerOf();
  final ScrollController Function() verticalControllerOf;
  ScrollController get _verticalController => verticalControllerOf();
  final String? Function() errorOf;
  String? get _error => errorOf();
  final CloudflareUrl? Function() cloudflareUrlOf;
  CloudflareUrl? get _cloudflareUrl => cloudflareUrlOf();
  final bool Function() solvingCloudflareOf;
  bool get _solvingCloudflare => solvingCloudflareOf();
  final void Function(bool) assignSolvingCloudflare;
  set _solvingCloudflare(bool value) => assignSolvingCloudflare(value);
  final List<PageImage>? Function() pagesOf;
  List<PageImage>? get _pages => pagesOf();
  final ValueNotifier<int> _pageIndexVN;
  final int Function() pageIndexOf;
  int get _pageIndex => pageIndexOf();
  final Map<String, MangaPageTranslationResult> _translatedPages;
  final Map<String, MangaTranslationPage> _failedTranslationPages;
  final int? Function() translationChapterIndexOf;
  int? get _translationChapterIndex => translationChapterIndexOf();
  final int Function() translationCompletedPagesOf;
  int get _translationCompletedPages => translationCompletedPagesOf();
  final int Function() translationTotalPagesOf;
  int get _translationTotalPages => translationTotalPagesOf();
  final bool Function() chapterTranslationRunningOf;
  bool get _chapterTranslationRunning => chapterTranslationRunningOf();
  final bool Function() chapterTranslationStopRequestedOf;
  bool get _chapterTranslationStopRequested => chapterTranslationStopRequestedOf();
  final bool Function() chapterTranslationStoppedOf;
  bool get _chapterTranslationStopped => chapterTranslationStoppedOf();
  final bool Function() showChapterTranslationsOf;
  bool get _showChapterTranslations => showChapterTranslationsOf();
  final void Function(bool) assignShowChapterTranslations;
  set _showChapterTranslations(bool value) => assignShowChapterTranslations(value);
  final bool Function() chromeVisibleOf;
  bool get _chromeVisible => chromeVisibleOf();
  final void Function(bool) assignChromeVisible;
  set _chromeVisible(bool value) => assignChromeVisible(value);
  final void Function(bool) assignSeeking;
  set _seeking(bool value) => assignSeeking(value);
  final Episode Function() chapterOf;
  Episode get _chapter => chapterOf();
  final int? Function() nextIndexOf;
  int? get _nextIndex => nextIndexOf();
  final int? Function() prevIndexOf;
  int? get _prevIndex => prevIndexOf();
  final Future<void> Function() loadFn;
  Future<void> _load() => loadFn();
  final void Function() requestMangaTranslationStopFn;
  void _requestMangaTranslationStop() => requestMangaTranslationStopFn();
  final Future<void> Function() onFloatingMangaTranslationTapFn;
  Future<void> _onFloatingMangaTranslationTap() => onFloatingMangaTranslationTapFn();
  final void Function(int? newIndex) goToChapterFn;
  void _goToChapter(int? newIndex) => goToChapterFn(newIndex);
  final void Function(int page) seekToPageFn;
  void _seekToPage(int page) => seekToPageFn(page);
  final void Function(int page) commitSeekFn;
  void _commitSeek(int page) => commitSeekFn(page);
  final String Function(ReaderPrefs prefs) effectiveDirectionFn;
  String _effectiveDirection(ReaderPrefs prefs) => effectiveDirectionFn(prefs);
  final MangaPageSlot? Function(int i) slotAtFn;
  MangaPageSlot? _slotAt(int i) => slotAtFn(i);
  final Future<void> Function() openReaderMenuFn;
  Future<void> _openReaderMenu() => openReaderMenuFn();

  // ── UX16 page marks (bookmark/catatan halaman) ──────────────────
  // Session marks for incognito/peek, keyed source::show::chapter.
  // They die with this reader and are never written to disk.
  final Map<String, List<PageMark>> _sessionMarks = {};
  final ValueNotifier<int> _marksRevision = ValueNotifier<int>(0);

  PageMarkStore get _markStore => PageMarkStore(
    currentProfileId: () => sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>().dataProfileId
        : null,
  );

  /// Fresh gate read — never cached, so a profile switch or an
  /// incognito toggle mid-chapter takes effect on the next frame
  /// and before the next mark action.
  PageMarkAccess _marksAccess() {
    if (!sl.isRegistered<ViewerProfileStore>()) {
      return PageMarkAccess.blocked;
    }
    final profiles = sl<ViewerProfileStore>();
    return pageMarkAccess(
      identityLoaded: profiles.isLoadedForCurrentUser,
      isKids: profiles.activeProfile.isKids,
      incognito: IncognitoMode.on,
      peek: _peek,
    );
  }

  String _sessionKey(Episode chapter) =>
      '$widgetSourceId::$widgetShowId::${chapter.id}';

  List<PageMark> _marksFor(Episode chapter, PageMarkAccess access) {
    return switch (access) {
      PageMarkAccess.blocked => const [],
      PageMarkAccess.sessionOnly =>
        _sessionMarks[_sessionKey(chapter)] ?? const [],
      PageMarkAccess.persistent => _markStore.marksFor(
        widgetSourceId,
        widgetShowId,
        ChapterId(chapter.id),
      ),
    };
  }

  void _applyMark(
    Episode chapter,
    List<PageMark> Function(List<PageMark>) update,
    Future<bool> Function() persist,
  ) {
    // Re-check the gate at action time: the sheet/dialog may have
    // been open across a profile or incognito change.
    final access = _marksAccess();
    if (access == PageMarkAccess.blocked) return;
    if (access == PageMarkAccess.sessionOnly) {
      final key = _sessionKey(chapter);
      _sessionMarks[key] = update(_sessionMarks[key] ?? const []);
      _marksRevision.value++;
      return;
    }
    unawaited(persist().then((_) => _marksRevision.value++));
  }

  void _togglePageBookmark(Episode chapter, int page) {
    _applyMark(
      chapter,
      (marks) => togglePageMarkInList(
        marks,
        page,
        nowMs: DateTime.now().millisecondsSinceEpoch,
      ),
      () => _markStore.toggleBookmark(
        widgetSourceId,
        widgetShowId,
        ChapterId(chapter.id),
        page,
      ),
    );
  }

  void _setPageNote(Episode chapter, int page, String note) {
    _applyMark(
      chapter,
      (marks) => setPageMarkNoteInList(
        marks,
        page,
        note,
        nowMs: DateTime.now().millisecondsSinceEpoch,
      ),
      () => _markStore.setNote(
        widgetSourceId,
        widgetShowId,
        ChapterId(chapter.id),
        page,
        note,
      ),
    );
  }

  void _removePageMark(Episode chapter, int page) {
    _applyMark(
      chapter,
      (marks) => marks.where((m) => m.page != page).toList(),
      () => _markStore.removeMark(
        widgetSourceId,
        widgetShowId,
        ChapterId(chapter.id),
        page,
      ),
    );
  }

  Widget buildError() {
    final url = _cloudflareUrl;
    if (url == null) return buildMessage(_error!);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.shield_outlined,
              size: 40,
              color: AppColors.textTertiary,
            ),
            const SizedBox(height: 12),
            Text(
              'This Mangayomi chapter is protected by Cloudflare.',
              style: AppText.body.copyWith(color: AppColors.textPrimary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _solvingCloudflare
                  ? null
                  : () => unawaited(solveMangayomiCloudflare(WebUrl(url))),
              icon: _solvingCloudflare
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.shield_rounded),
              label: Text(contextOf().l10n.solveCloudflare),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> solveMangayomiCloudflare(WebUrl url) async {
    setState(() => _solvingCloudflare = true);
    await MangayomiCloudflare.solve(url);
    if (!mounted) return;
    setState(() => _solvingCloudflare = false);
    await _load();
  }

  /// Icon, message, and a Retry that re-runs [_load]. Shared by the failure
  /// and the empty-chapter cases — both leave the reader with nothing to show
  /// and both are worth another attempt.
  Widget buildMessage(String text) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline,
              size: 40,
              color: AppColors.textTertiary,
            ),
            const SizedBox(height: 12),
            Text(
              text,
              style: AppText.body.copyWith(color: AppColors.textPrimary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            // Retry alone was a dead end: when a chapter won't render, the
            // thing you actually want is the page on the source's own site.
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TextButton(
                  onPressed: _load,
                  child: Text(
                    contextOf().l10n.retry,
                    style: AppText.body.copyWith(color: AppColors.accent),
                  ),
                ),
                if (source_actions.canOpenInBrowser(
                  widgetSourceId,
                  ChapterUrl(_chapter.url),
                ))
                  TextButton(
                    onPressed: () => unawaited(() async {
                      // Ask the source, same as the overflow menu — a stored
                      // chapter key is not always the page (resolveChapterWebUrl).
                      final url = await source_actions.resolveChapterWebUrl(
                        widgetSourceId,
                        ChapterUrl(_chapter.url),
                      );
                      await source_actions.openUrlInSourceWebView(
                        WebUrl(url ?? ''),
                        title: widgetShowTitle,
                      );
                    }()),
                    child: Text(
                      // The WebView, not the browser — this button has always
                      // opened it in-app, and that is the right choice here:
                      // a Cloudflare challenge can be solved in the WebView,
                      // which is often exactly why the chapter would not load.
                      contextOf().l10n.webView,
                      style: AppText.body.copyWith(color: AppColors.accent),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Visible tap zones (UR6): drawn with the chrome so opening the
  /// controls also shows where prev/menu/next taps land, using the
  /// user's own layout for the current mode. IgnorePointer inside the
  /// overlay keeps page taps untouched.
  Widget buildTapZoneOverlay() {
    final prefs = sl<ReaderPrefs>();
    final mode = _effectiveDirection(prefs);
    // Only in the tree while the chrome is up: hidden zone labels must
    // not linger for finders/screen readers over the page.
    if (!_chromeVisible) return const SizedBox.shrink();
    return Positioned.fill(
      child: IgnorePointer(
        child: ReaderTapZoneOverlay(
          layout: prefs.tapZonesForMode(mode),
          rtl: mode == 'rtl',
        ),
      ),
    );
  }

  Widget buildTopBar() {
    final pages = _pages;
    // IgnorePointer, not the old `if (_chromeVisible) build it at all` — the
    // bar is always in the tree so AnimatedOpacity has something to fade,
    // but that means it'd otherwise sit invisible on top of the page
    // catching taps meant for page-turn/chrome-toggle underneath. Ignoring
    // while hidden keeps every tap zone in `_handleTap`/`_toggleChrome`
    // working exactly as before.
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: IgnorePointer(
        ignoring: !_chromeVisible,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: _chromeVisible ? 1 : 0,
          // Floating pills, no scrim: back · title (tap for chapters) ·
          // settings. The settings button moved up here from the bottom row,
          // which the bottom pill needed the width for.
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 16, 10, 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  ReaderPillIconButton(
                    icon: Icons.arrow_back_rounded,
                    tooltip: contextOf().l10n.back,
                    onTap: () => Navigator.of(contextOf()).maybePop(),
                  ),
                  const SizedBox(width: 9),
                  Flexible(
                    child: ValueListenableBuilder<int>(
                      valueListenable: _pageIndexVN,
                      builder: (context, pageIndex, _) => ReaderTitlePill(
                        title: widgetShowTitle,
                        subtitle: pages == null || pages.isEmpty
                            ? 'Chapter ${chapterNumberLabel(_chapters, _index)}'
                                  ' / ${chapterCountLabel(_chapters)}'
                            // Read off the slot, not the strip: once reading
                            // has run on into the next chapter the strip holds
                            // both, and "pg 30/22" is not a thing.
                            : 'ch ${chapterNumberLabel(_chapters, _slotAt(pageIndex)?.chapterIdx ?? _index)}'
                                  ' · pg ${(_slotAt(pageIndex)?.pageInChapter ?? pageIndex) + 1}'
                                  '/${_slotAt(pageIndex)?.chapterPages ?? pages.length}',
                        onTap: openChapterSheet,
                      ),
                    ),
                  ),
                  const SizedBox(width: 9),
                  ReaderPillIconButton(
                    key: _menuButtonKey,
                    icon: Icons.more_vert_rounded,
                    tooltip: contextOf().l10n.readerSettings,
                    onTap: () => unawaited(_openReaderMenu()),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget buildBottomBar() {
    final pages = _pages;
    final pageCount = pages?.length ?? 0;
    // Same IgnorePointer-while-hidden reasoning as buildTopBar.
    // The listenables keep the UX16 gate live: identity/profile/
    // incognito changes re-evaluate marks without a page turn.
    final profiles = sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>()
        : null;
    return AnimatedBuilder(
      animation: Listenable.merge([
        _marksRevision,
        IncognitoMode.notifier,
        if (profiles != null) profiles.revision,
        if (profiles != null) profiles.identityRevision,
      ]),
      builder: (context, _) => _buildBottomBarInner(pages, pageCount),
    );
  }

  Widget _buildBottomBarInner(List<PageImage>? pages, int pageCount) {
    final hasPrev = _prevIndex != null;
    final hasNext = _nextIndex != null;
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: IgnorePointer(
        ignoring: !_chromeVisible,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: _chromeVisible ? 1 : 0,
          // One floating pill: prev chapter · page slider · page counter
          // · next chapter (UR6 counter back with the toolbar).
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
              child: ReaderBottomPill(
                children: [
                  readerBarButton(
                    Icons.skip_previous_rounded,
                    () => _goToChapter(_prevIndex),
                    label: contextOf().l10n.previousChapter,
                    enabled: hasPrev,
                  ),
                  Expanded(
                    // A chapter with one page has nothing to scrub, so the
                    // slider is replaced by empty space rather than a dead
                    // control pinned at both ends.
                    child: pageCount > 1
                        ? ValueListenableBuilder<int>(
                            valueListenable: _pageIndexVN,
                            builder: (context, pageIndex, _) {
                              // Scrub the CHAPTER, not the strip. The strip
                              // grows as reading runs on into the next
                              // chapter, and a slider that silently got longer
                              // under your thumb would be nonsense.
                              final slot = _slotAt(pageIndex);
                              final inChapter =
                                  slot?.pageInChapter ?? pageIndex;
                              final count = slot?.chapterPages ?? pageCount;
                              final start = pageIndex - inChapter;
                              if (count < 2) return const SizedBox(height: 40);
                              final chapterIdx = slot?.chapterIdx ?? _index;
                              final chapter = chapterIdx >= 0 &&
                                      chapterIdx < _chapters.length
                                  ? _chapters[chapterIdx]
                                  : _chapter;
                              final access = _marksAccess();
                              return ReaderPageScrubber(
                                pages: pages!,
                                start: start,
                                inChapter: inChapter,
                                count: count,
                                marks: _marksFor(chapter, access),
                                access: access,
                                thumbnailProvider: (page) =>
                                    pageProvider(page, 168),
                                onSeek: (stripPage) {
                                  _seeking = true;
                                  _seekToPage(stripPage);
                                },
                                onCommit: (stripPage) {
                                  _seeking = false;
                                  _commitSeek(stripPage);
                                },
                                onToggleBookmark: (page) =>
                                    _togglePageBookmark(chapter, page),
                                onSetNote: (page, note) =>
                                    _setPageNote(chapter, page, note),
                                onRemoveMark: (page) =>
                                    _removePageMark(chapter, page),
                              );
                            },
                          )
                        : const SizedBox(height: 40),
                  ),
                  // Page counter with the toolbar (UR6): the numbers used
                  // to live only in the top title pill's subtitle.
                  if (pageCount > 0) ...[
                    ValueListenableBuilder<int>(
                      valueListenable: _pageIndexVN,
                      builder: (context, pageIndex, _) {
                        final slot = _slotAt(pageIndex);
                        return ReaderPageCounter(
                          page: (slot?.pageInChapter ?? pageIndex) + 1,
                          total: slot?.chapterPages ?? pageCount,
                        );
                      },
                    ),
                    const SizedBox(width: 4),
                  ],
                  readerBarButton(
                    Icons.skip_next_rounded,
                    () => _goToChapter(_nextIndex),
                    label: contextOf().l10n.nextChapter,
                    enabled: hasNext,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget buildFloatingMangaTranslationControl() {
    final pages = _pages;
    if (pages == null || pages.isEmpty) return const SizedBox.shrink();

    final pageIndex = _pageIndex;
    if (pageIndex < 0 || pageIndex >= pages.length) {
      return const SizedBox.shrink();
    }
    final chapterIndex = _slotAt(pageIndex)?.chapterIdx ?? _index;
    final hasCurrentChapterResults =
        _translationChapterIndex == chapterIndex && _translatedPages.isNotEmpty;
    final shouldRetryFailedPages =
        !_chapterTranslationRunning &&
        _translationChapterIndex == chapterIndex &&
        _failedTranslationPages.isNotEmpty;
    final shouldContinueStoppedTranslation =
        !_chapterTranslationRunning &&
        _translationChapterIndex == chapterIndex &&
        _chapterTranslationStopped;
    final label = _chapterTranslationRunning
        ? '${contextOf().l10n.mangaTranslationInProgress} '
              '$_translationCompletedPages/$_translationTotalPages'
        : shouldContinueStoppedTranslation
        ? contextOf().l10n.mangaTranslationContinue
        : shouldRetryFailedPages
        ? contextOf().l10n.mangaTranslationRetryFailed
        : hasCurrentChapterResults && _showChapterTranslations
        ? contextOf().l10n.mangaTranslationTurnOff
        : hasCurrentChapterResults
        ? '${contextOf().l10n.mangaTranslationSuccess} · '
              '${contextOf().l10n.mangaTranslationAction}'
        : contextOf().l10n.mangaTranslationAction;
    return AnimatedPositioned(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      right: 16 + MediaQuery.paddingOf(contextOf()).right,
      bottom: MediaQuery.paddingOf(contextOf()).bottom + (_chromeVisible ? 82 : 16),
      child: MangaTranslationFloatingControl(
        key: const ValueKey('manga-translation-floating-control'),
        label: label,
        stopLabel: contextOf().l10n.mangaTranslationStop,
        showTranslations: _showChapterTranslations,
        showOriginalLabel: contextOf().l10n.mangaTranslationShowOriginal,
        showTranslationsLabel: contextOf().l10n.mangaTranslationShowTranslations,
        active:
            _chapterTranslationRunning ||
            (hasCurrentChapterResults && _showChapterTranslations),
        running: _chapterTranslationRunning,
        stopRequested: _chapterTranslationStopRequested,
        onTap: () => unawaited(_onFloatingMangaTranslationTap()),
        onToggleVisibility: () => setState(
          () => _showChapterTranslations = !_showChapterTranslations,
        ),
        onStop: _requestMangaTranslationStop,
      ),
    );
  }

  /// Start/stop hands-free reading. Works in every mode: the webtoon strip
  /// creeps, the paged views turn a page every so often — a mode where the
  /// feature simply doesn't exist is what made the first attempt feel broken.
  void setAutoScroll(bool on) {
    final prefs = sl<ReaderPrefs>();
    _autoScroll.speed = prefs.autoScrollSpeed;
    if (!on) {
      _autoScroll.stop();
      return;
    }
    if (_effectiveDirection(prefs) == 'vertical') {
      if (!_verticalController.hasClients) return;
      _autoScroll.start(controller: _verticalController);
    } else {
      _autoScroll.start(
        advancePage: () {
          if (!_pageController.hasClients) return false;
          final pos = _pageController.position;
          if (pos.pixels >= pos.maxScrollExtent - 0.5) return false;
          _pageController.nextPage(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOut,
          );
          return true;
        },
      );
    }
    if (_chromeVisible) setState(() => _chromeVisible = false);
  }

  void openAutoScrollSheet() {
    final prefs = sl<ReaderPrefs>();
    showModalBottomSheet<void>(
      context: contextOf(),
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => ReaderAutoScrollSheet(
        running: _autoScroll.running.value,
        speed: prefs.autoScrollSpeed,
        showButton: prefs.autoScrollButton,
        onToggle: setAutoScroll,
        onSpeed: (v) {
          prefs.setAutoScrollSpeed(v);
          _autoScroll.speed = v; // live while running
        },
        onShowButton: (v) {
          prefs.setAutoScrollButton(v);
          if (mounted) setState(() {});
        },
      ),
    );
  }

  /// Chapter list, opened by tapping the title pill. Jumping goes through the
  /// same [_goToChapter] the prev/next buttons use, so progress is saved and
  /// the chapter marked read on the way out exactly as it always was.
  ///
  /// Opens scrolled to the current chapter: these lists run to hundreds of
  /// entries, and landing at the top would mean scrolling to find where you
  /// already are.
  void openChapterSheet() {
    // A resume opened with a one-chapter placeholder hasn't widened yet (see
    // _maybeResolveChapters) — a sheet listing only the chapter you're on is
    // a dead end, so say so instead of opening it.
    if (_chapters.length < 2) {
      ScaffoldMessenger.of(contextOf()).showSnackBar(
        SnackBar(content: Text(contextOf().l10n.noOtherChaptersLoadedYet)),
      );
      return;
    }
    const rowHeight = 52.0;
    showModalBottomSheet<void>(
      context: contextOf(),
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      // Not readerSheetBody: that wraps its children in a SingleChildScrollView,
      // and a lazy ListView inside one has no bounded height — it would try to
      // build all 100+ rows at once. Same grabber and title, own scrolling.
      builder: (ctx) => ReaderSheetShell(
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  margin: const EdgeInsets.fromLTRB(0, 8, 0, 4),
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.textTertiary.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 2),
                child: Text(contextOf().l10n.chapters, style: AppText.headline),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: Text(
                  '${chapterNumberLabel(_chapters, _index)}'
                  ' of ${chapterCountLabel(_chapters)}',
                  style: AppText.caption.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              // Capped at half the screen: a long list would otherwise let the
              // shrink-wrapped ListView grow the sheet to full height, which
              // reads as a new page rather than a sheet over the reader.
              Flexible(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(contextOf()).height * 0.5,
                  ),
                  child: ListView.builder(
                    shrinkWrap: true,
                    controller: ScrollController(
                      // Centre-ish rather than pinned to the top edge, so the
                      // chapters either side are visible too.
                      initialScrollOffset: ((_index - 2) * rowHeight).clamp(
                        0,
                        double.infinity,
                      ),
                    ),
                    itemCount: _chapters.length,
                    itemExtent: rowHeight,
                    itemBuilder: (context, i) {
                      final current = i == _index;
                      return InkWell(
                        onTap: () {
                          Navigator.of(ctx).pop();
                          if (i != _index) _goToChapter(i);
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 46,
                                child: Text(
                                  chapterNumberLabel(_chapters, i),
                                  style: AppText.caption.copyWith(
                                    color: current
                                        ? AppColors.accent
                                        : AppColors.textSecondary,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  _chapters[i].title.trim().isNotEmpty
                                      ? _chapters[i].title
                                      : 'Chapter '
                                            '${chapterNumberLabel(_chapters, i)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppText.body.copyWith(
                                    color: current
                                        ? AppColors.accent
                                        : AppColors.textPrimary,
                                    fontWeight: current
                                        ? FontWeight.w700
                                        : FontWeight.w400,
                                  ),
                                ),
                              ),
                              if (current)
                                Icon(
                                  Icons.play_arrow_rounded,
                                  size: 18,
                                  color: AppColors.accent,
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  /// True for a saved page — those come back from the repository as a file
  /// path, not a URL, and CachedNetworkImage can't load one.
  static bool isLocal(WebUrl url) => !url.startsWith('http');

  /// Pages whose shape must be measured through their image provider.
  static bool drawnLocally(PageImage page) =>
      isLocal(page.url) ||
      CbzImage.tryParse(page.url) != null ||
      nativePageProvider(page.url, page.headers) != null;

  /// Uses the same provider and proportional decode bounds for display and measurement.
  static ImageProvider pageProvider(PageImage page, int width) {
    final cbz = CbzImage.tryParse(page.url);
    // A source that serves its pages scrambled puts the descrambler on its own
    // OkHttp client, and fetching the url ourselves never touches that client —
    // the reader drew the raw scrambled bytes and the page looked torn into
    // squares. The bridge marks those pages, and the fix is the one covers have
    // used all along: go and get them natively instead.
    final native = nativePageProvider(page.url, page.headers);
    final provider =
        cbz ??
        (isLocal(page.url) ? FileImage(File(page.url)) : native) ??
        CachedNetworkImageProvider(page.url, headers: page.headers);
    // Bound both dimensions before GPU upload; width-only decoding squashes tall strips.
    return ResizeImage(
      provider,
      width: width,
      height: 8192,
      policy: ResizeImagePolicy.fit,
    );
  }
}
