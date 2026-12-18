// Scroll tracking, progress and chapter navigation for the novel reader
// Extracted from novel_reader_screen.dart (god-file split round 3); behaviour unchanged.
import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/di/injector.dart';
import '../../core/models/episode.dart';
import '../../core/reading/chapter_nav.dart';
import '../../core/models/page_content.dart';
import '../../core/models/provider_info.dart';
import '../../core/reading/read_history.dart';
import '../../core/reading/read_store.dart';
import '../../core/reading/reader_prefs.dart';
import '../../core/tracker/tracker.dart';
import '../../core/tracker/tracker_hub.dart';
import '../tts/tts_cubit.dart';
import 'reader_auto_scroll.dart';
import 'package:hutatsu/core/types/id_url_types.dart';


/// Scroll tracking, progress and chapter navigation for the novel reader, extracted from the reader state as its own class
/// (god-file split round 3). Behaviour, text, gestures and focus order
/// are unchanged; everything the state owned arrives as a field,
/// getter, setter or callback, and context/mounted are read live.
class NovelReaderScrollNav {
  NovelReaderScrollNav({
    required this.mountedOf,
    required this.setState,
    required this.widgetCoverOf,
    required this.widgetMalIdOf,
    required this.widgetPeekOf,
    required this.widgetShowIdOf,
    required this.widgetShowTitleOf,
    required this.widgetShowUrlOf,
    required this.widgetSourceIdOf,
    required this.autoScrollOf,
    required this.indexOf,
    required this.assignIndex,
    required this.chaptersOf,
    required this.scrollControllerOf,
    required this.assignError,
    required this.textOf,
    required this.assignText,
    required ValueNotifier<bool> chromeVisible,
    required this.lastScrollSaveMsOf,
    required this.assignLastScrollSaveMs,
    required this.lastScrollPermilleOf,
    required this.assignLastScrollPermille,
    required this.ttsOf,
    required this.listeningOf,
    required this.ttsChapterIdOf,
    required this.pagesOf,
    required this.assignPages,
    required this.pageIndexOf,
    required this.assignPageIndex,
    required this.assignPaginationKey,
    required Set<String> scrobbled,
    required this.chapterOf,
    required this.loadFn
  }) : _chromeVisible = chromeVisible, _scrobbled = scrobbled;

  final bool Function() mountedOf;

  /// The owning state's mounted flag, read live at each check.
  bool get mounted => mountedOf();
  final void Function(void Function()) setState;
  final ImageUrl? Function() widgetCoverOf;
  ImageUrl? get widgetCover => widgetCoverOf();
  final MalId? Function() widgetMalIdOf;
  MalId? get widgetMalId => widgetMalIdOf();
  final bool Function() widgetPeekOf;
  bool get widgetPeek => widgetPeekOf();
  final ShowId Function() widgetShowIdOf;
  ShowId get widgetShowId => widgetShowIdOf();
  final String Function() widgetShowTitleOf;
  String get widgetShowTitle => widgetShowTitleOf();
  final ShowUrl? Function() widgetShowUrlOf;
  ShowUrl? get widgetShowUrl => widgetShowUrlOf();
  final SourceId Function() widgetSourceIdOf;
  SourceId get widgetSourceId => widgetSourceIdOf();
  final ReaderAutoScroll Function() autoScrollOf;
  ReaderAutoScroll get _autoScroll => autoScrollOf();
  final int Function() indexOf;
  int get _index => indexOf();
  final void Function(int) assignIndex;
  set _index(int value) => assignIndex(value);
  final List<Episode> Function() chaptersOf;
  List<Episode> get _chapters => chaptersOf();
  final ScrollController Function() scrollControllerOf;
  ScrollController get _scrollController => scrollControllerOf();
  final void Function(String?) assignError;
  set _error(String? value) => assignError(value);
  final ChapterText? Function() textOf;
  ChapterText? get _text => textOf();
  final void Function(ChapterText?) assignText;
  set _text(ChapterText? value) => assignText(value);
  final ValueNotifier<bool> _chromeVisible;
  final int Function() lastScrollSaveMsOf;
  int get _lastScrollSaveMs => lastScrollSaveMsOf();
  final void Function(int) assignLastScrollSaveMs;
  set _lastScrollSaveMs(int value) => assignLastScrollSaveMs(value);
  final int Function() lastScrollPermilleOf;
  int get _lastScrollPermille => lastScrollPermilleOf();
  final void Function(int) assignLastScrollPermille;
  set _lastScrollPermille(int value) => assignLastScrollPermille(value);
  final TtsCubit? Function() ttsOf;
  TtsCubit? get _tts => ttsOf();
  final bool Function() listeningOf;
  bool get _listening => listeningOf();
  final ChapterId? Function() ttsChapterIdOf;
  ChapterId? get _ttsChapterId => ttsChapterIdOf();
  final List<TextSpan> Function() pagesOf;
  List<TextSpan> get _pages => pagesOf();
  final void Function(List<TextSpan>) assignPages;
  set _pages(List<TextSpan> value) => assignPages(value);
  final int Function() pageIndexOf;
  int get _pageIndex => pageIndexOf();
  final void Function(int) assignPageIndex;
  set _pageIndex(int value) => assignPageIndex(value);
  final void Function(String?) assignPaginationKey;
  set _paginationKey(String? value) => assignPaginationKey(value);
  final Set<String> _scrobbled;
  final Episode Function() chapterOf;
  Episode get _chapter => chapterOf();
  final Future<void> Function() loadFn;
  Future<void> _load() => loadFn();

  /// Jumps to the chapter's saved scroll permille once the fresh content has
  /// laid out. No-op for a never-read chapter (nothing saved, or saved 0).
  ///
  /// The scroll body is now a lazy `SliverList` (see `_buildBody`), so unlike
  /// the old shrink-wrapped `Text.rich`, `maxScrollExtent` is only an
  /// ESTIMATE until enough items have actually laid out — a single
  /// post-frame `jumpTo` lands short. Poll instead: re-jump to the same
  /// target FRACTION every tick, so each tick corrects the previous one's
  /// guess against the current (better) estimate. Stops once the estimate
  /// stops moving, the user grabs the scrollbar themselves (don't yank
  /// them), or a ~3s ceiling either way.
  void restoreScrollPosition() {
    final saved = sl<ReadStore>().get(
      widgetSourceId,
      widgetShowId,
      ChapterId(_chapter.id),
    );
    if (saved == null || saved.pos <= 0) return;
    // Set now, not after the poll lands — a dispose before the poll settles
    // must not fall back to 0 (see `_lastScrollPermille`'s own doc).
    _lastScrollPermille = saved.pos;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => pollRestoreScroll(saved.pos / 1000),
    );
  }

  Future<void> pollRestoreScroll(double fraction) async {
    // Bounded by a fixed tick count, NOT a DateTime.now() deadline: widget
    // tests run on a faked clock where wall-time barely advances, so a
    // real-clock deadline would never trip and this loop would spin forever
    // (hanging pumpAndSettle). 60 ticks × 50ms ≈ 3s of lazy layout to catch up.
    double? lastMax;
    for (
      var tick = 0;
      tick < 60 && mounted && _scrollController.hasClients;
      tick++
    ) {
      final pos = _scrollController.position;
      // A jump already landed and the user has since dragged away from it —
      // leave them alone instead of yanking them back mid-read.
      if (lastMax != null && (pos.pixels - fraction * lastMax).abs() > 8) {
        return;
      }
      final max = pos.maxScrollExtent;
      if (max > 0) {
        _scrollController.jumpTo((fraction * max).clamp(0, max));
        if (lastMax != null && (max - lastMax).abs() < 1) return; // settled
        lastMax = max;
      }
      await Future.delayed(const Duration(milliseconds: 50));
    }
  }

  void onScroll() {
    if (!_scrollController.hasClients) return;
    // Throttle routine in-chapter saves to ~once/second.
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastScrollSaveMs < 1000) return;
    _lastScrollSaveMs = now;
    saveProgress(flush: false);
  }

  int currentPermille() {
    // Both modes speak the same 0–1000 permille scale, so ReadStore/scrobble/
    // resume semantics are identical — only the source of the number differs.
    if (sl<ReaderPrefs>().novelPaginated) return pagedPermille();
    // Controller already detached (e.g. inside dispose's flush) — reuse the
    // last value captured while scrolling instead of clobbering progress with 0.
    if (!_scrollController.hasClients) return _lastScrollPermille;
    final pos = _scrollController.position;
    // Nothing to scroll means "the whole chapter fits on screen" — finished —
    // but ONLY when there's actually a chapter there. A blank page (a source
    // that returned no text) is unscrollable too, and counting that as read
    // would mark it finished and scrobble it to the user's tracker.
    if (pos.maxScrollExtent <= 0) {
      final hasText = (_text?.html.trim().isNotEmpty ?? false);
      return _lastScrollPermille = hasText ? 1000 : 0;
    }
    final raw = (pos.pixels / pos.maxScrollExtent * 1000).round();
    return _lastScrollPermille = raw.clamp(0, 1000);
  }

  /// Paged-mode permille: the last page is 1000 (= finished, ≥ ReadStore's 950
  /// novel rule), so mark-read + scrobble fire at the end of a paged chapter
  /// exactly like they do when scrolling to the bottom.
  int pagedPermille() {
    final count = _pages.length;
    if (count <= 1) return 1000; // single page = whole chapter on screen
    final raw = (_pageIndex / (count - 1) * 1000).round();
    if (raw < 0) return 0;
    if (raw > 1000) return 1000;
    return raw;
  }

  /// The chapter's saved permille (0 when never read) — the paged analogue of
  /// what `restoreScrollPosition` reads.
  int savedPermille() {
    final saved = sl<ReadStore>().get(
      widgetSourceId,
      widgetShowId,
      ChapterId(_chapter.id),
    );
    if (saved == null) return 0;
    final p = saved.pos;
    if (p < 0) return 0;
    if (p > 1000) return 1000;
    return p;
  }

  /// Converts a saved permille to a starting page, so resuming lands on the
  /// same spot the scroll mode would — and switching modes mid-chapter keeps
  /// the reader at roughly the same place.
  int pageForPermille(int permille, int count) {
    if (count <= 1) return 0;
    final page = (permille / 1000 * (count - 1)).round();
    if (page < 0) return 0;
    if (page >= count) return count - 1;
    return page;
  }

  /// Persists the current chapter's position. `ReadStore.save`/
  /// `ReadHistory.save` both already start with `if (IncognitoMode.on)
  /// return;` internally, so no extra guard belongs here — adding one would
  /// duplicate that check for no behavioral change.
  ///
  /// Fire-and-forget by design: page turns and dispose must not block on
  /// disk/network I/O, and both call sites (`dispose`, chapter change) are
  /// sync anyway.
  void saveProgress({required bool flush}) {
    if (widgetPeek) return; // just looking — leave saved progress alone
    if (_text == null) return; // nothing loaded for this chapter yet
    final ep = _chapter;
    final speech = _listening && _ttsChapterId == ChapterId(ep.id) ? _tts : null;
    final permille = speech == null
        ? currentPermille()
        : speech.state.completed
        ? 1000
        : (speech.state.index / speech.sentenceCount * 1000).floor();
    sl<ReadStore>().save(
      widgetSourceId,
      widgetShowId,
      ChapterId(ep.id),
      pos: permille,
      total: 1000,
      sentenceIndex: speech?.state.index,
    );
    sl<ReadHistory>().save(
      ReadEntry(
        sourceId: widgetSourceId,
        showId: ShowId(widgetShowId),
        // Metadata link when the title has one, so the Continue Reading
        // card reopens the metadata detail like streaming cards do —
        // otherwise it reopens whichever source page the session began on.
        showUrl: ShowUrl(preferredHistoryUrl(
          ProviderType.novel,
          malId: widgetMalId,
          showId: widgetShowId,
          showUrl: widgetShowUrl,
        )),
        title: widgetShowTitle,
        cover: widgetCover,
        chapterId: ChapterId(ep.id),
        chapterNumber: ep.number,
        chapterUrl: ChapterUrl(ep.url),
        pos: permille,
        total: 1000,
        updatedMs: DateTime.now().millisecondsSinceEpoch,
        type: ProviderType.novel,
      ),
      flush: flush,
    );
    if (sl<ReadStore>().finished(widgetSourceId, widgetShowId, ChapterId(ep.id))) {
      maybeScrobble(ep);
    }
  }

  /// Chapter scrobble on completion — mirrors player_controller.dart's
  /// maybeScrobble guard structure exactly (TrackerHub registration check,
  /// a dedupe set, then TrackerHub.scrobble). TrackerHub already gates
  /// incognito internally, so no extra check belongs here.
  void maybeScrobble(Episode ep) {
    if (_scrobbled.contains(ep.id)) return;
    final n = ep.number;
    if (n == null || n <= 0 || n != n.truncateToDouble()) return;
    if (!sl.isRegistered<TrackerHub>()) return;
    _scrobbled.add(ep.id);
    sl<TrackerHub>().scrobble(
      malId: widgetMalId,
      title: widgetShowTitle,
      episode: n.toInt(),
      kind: MediaKind.manga,
      novel: true, // AniList files this under manga+format:NOVEL, not manga
    );
  }

  void flushProgress() => saveProgress(flush: true);

  /// Where next/prev actually go — same multi-group rule the manga reader
  /// uses, so a source that lists several groups doesn't send the reader to
  /// the chapter it just finished under a different name.
  int? get nextIndex => adjacentChapterIndex(_chapters, _index, step: 1);

  int? get prevIndex => adjacentChapterIndex(_chapters, _index, step: -1);

  void goToChapter(int? newIndex) {
    // See the manga reader: a live auto-scroll must not survive into a chapter
    // that hasn't laid out yet.
    _autoScroll.stop();
    if (newIndex == null || newIndex < 0 || newIndex >= _chapters.length) {
      return;
    }
    if (newIndex == _index) return;
    flushProgress(); // chapter change: push the chapter we're leaving now
    setState(() {
      _index = newIndex;
      _text = null;
      _error = null;
      _lastScrollSaveMs = 0;
      _lastScrollPermille = 0; // don't carry the old chapter's progress over
      // Drop the old chapter's pages so paged mode re-paginates the new one
      // and restores from ITS saved permille (empty pages → use saved, below).
      _pages = const [];
      _paginationKey = null;
      _pageIndex = 0;
    });
    _load();
  }

  void toggleChrome() => _chromeVisible.value = !_chromeVisible.value;
}
