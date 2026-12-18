// Page/chapter translation actions for the manga reader
// Extracted from manga_reader_screen.dart (god-file split round 3); behaviour unchanged.
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import '../../core/di/injector.dart';
import '../../core/reading/manga_translation/manga_page_translation_models.dart';
import '../../core/reading/manga_translation/manga_page_translation_service.dart';
import '../../core/reading/manga_translation/manga_translation_languages.dart';
import '../../core/models/page_content.dart';
import '../../core/reading/page_file_cache.dart';
import '../../core/ui/app_toast.dart';
import '../../core/reading/reader_prefs.dart';
import '../../l10n/l10n.dart';
import 'manga_page_translation_settings_sheet.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'manga_reader_models.dart';


/// Page/chapter translation actions for the manga reader, extracted from the reader state as its own class
/// (god-file split round 3). Behaviour, text, gestures and focus order
/// are unchanged; everything the state owned arrives as a field,
/// getter, setter or callback, and context/mounted are read live.
class MangaReaderTranslationActions {
  MangaReaderTranslationActions({
    required this.contextOf,
    required this.mountedOf,
    required this.setState,
    required this.indexOf,
    required this.pagesOf,
    required this.pageFilesOf,
    required this.pageIndexOf,
    required this.translationServiceOf,
    required Map<String, MangaPageTranslationResult> translatedPages,
    required Map<String, MangaTranslationPage> failedTranslationPages,
    required this.translationChapterIndexOf,
    required this.assignTranslationChapterIndex,
    required this.translationSourceLanguageOf,
    required this.assignTranslationSourceLanguage,
    required this.translationTargetLanguageOf,
    required this.assignTranslationTargetLanguage,
    required this.translationEngineOf,
    required this.assignTranslationEngine,
    required this.translationOnlineProviderOf,
    required this.assignTranslationOnlineProvider,
    required this.translationCompletedPagesOf,
    required this.assignTranslationCompletedPages,
    required this.assignTranslationTotalPages,
    required this.translationRequestGenerationOf,
    required this.assignTranslationRequestGeneration,
    required this.assignShowFloatingMangaTranslation,
    required this.chapterTranslationRunningOf,
    required this.assignChapterTranslationRunning,
    required this.chapterTranslationStopRequestedOf,
    required this.assignChapterTranslationStopRequested,
    required this.chapterTranslationStoppedOf,
    required this.assignChapterTranslationStopped,
    required this.showChapterTranslationsOf,
    required this.assignShowChapterTranslations,
    required this.decodeWidthFn,
    required this.webtoonDecodeWidthFn,
    required this.fetchPageBytesFn,
    required Map<String, String> pageFile,
    required this.effectiveDirectionFn,
    required this.slotAtFn,
    required this.drawnLocallyFn
  }) : _translatedPages = translatedPages, _failedTranslationPages = failedTranslationPages, _pageFile = pageFile;

  final BuildContext Function() contextOf;
  final bool Function() mountedOf;

  /// The owning state's mounted flag, read live at each check.
  bool get mounted => mountedOf();
  final void Function(void Function()) setState;
  final int Function() indexOf;
  int get _index => indexOf();
  final List<PageImage>? Function() pagesOf;
  List<PageImage>? get _pages => pagesOf();
  final PageFileCache Function() pageFilesOf;
  PageFileCache get _pageFiles => pageFilesOf();
  final int Function() pageIndexOf;
  int get _pageIndex => pageIndexOf();
  final MangaPageTranslationService Function() translationServiceOf;
  MangaPageTranslationService get _translationService => translationServiceOf();
  final Map<String, MangaPageTranslationResult> _translatedPages;
  final Map<String, MangaTranslationPage> _failedTranslationPages;
  final int? Function() translationChapterIndexOf;
  int? get _translationChapterIndex => translationChapterIndexOf();
  final void Function(int?) assignTranslationChapterIndex;
  set _translationChapterIndex(int? value) => assignTranslationChapterIndex(value);
  final String? Function() translationSourceLanguageOf;
  String? get _translationSourceLanguage => translationSourceLanguageOf();
  final void Function(String?) assignTranslationSourceLanguage;
  set _translationSourceLanguage(String? value) => assignTranslationSourceLanguage(value);
  final String? Function() translationTargetLanguageOf;
  String? get _translationTargetLanguage => translationTargetLanguageOf();
  final void Function(String?) assignTranslationTargetLanguage;
  set _translationTargetLanguage(String? value) => assignTranslationTargetLanguage(value);
  final MangaTranslationEngine? Function() translationEngineOf;
  MangaTranslationEngine? get _translationEngine => translationEngineOf();
  final void Function(MangaTranslationEngine?) assignTranslationEngine;
  set _translationEngine(MangaTranslationEngine? value) => assignTranslationEngine(value);
  final MangaOnlineTranslationProvider? Function() translationOnlineProviderOf;
  MangaOnlineTranslationProvider? get _translationOnlineProvider => translationOnlineProviderOf();
  final void Function(MangaOnlineTranslationProvider?) assignTranslationOnlineProvider;
  set _translationOnlineProvider(MangaOnlineTranslationProvider? value) => assignTranslationOnlineProvider(value);
  final int Function() translationCompletedPagesOf;
  int get _translationCompletedPages => translationCompletedPagesOf();
  final void Function(int) assignTranslationCompletedPages;
  set _translationCompletedPages(int value) => assignTranslationCompletedPages(value);
  final void Function(int) assignTranslationTotalPages;
  set _translationTotalPages(int value) => assignTranslationTotalPages(value);
  final int Function() translationRequestGenerationOf;
  int get _translationRequestGeneration => translationRequestGenerationOf();
  final void Function(int) assignTranslationRequestGeneration;
  set _translationRequestGeneration(int value) => assignTranslationRequestGeneration(value);
  final void Function(bool) assignShowFloatingMangaTranslation;
  set _showFloatingMangaTranslation(bool value) => assignShowFloatingMangaTranslation(value);
  final bool Function() chapterTranslationRunningOf;
  bool get _chapterTranslationRunning => chapterTranslationRunningOf();
  final void Function(bool) assignChapterTranslationRunning;
  set _chapterTranslationRunning(bool value) => assignChapterTranslationRunning(value);
  final bool Function() chapterTranslationStopRequestedOf;
  bool get _chapterTranslationStopRequested => chapterTranslationStopRequestedOf();
  final void Function(bool) assignChapterTranslationStopRequested;
  set _chapterTranslationStopRequested(bool value) => assignChapterTranslationStopRequested(value);
  final bool Function() chapterTranslationStoppedOf;
  bool get _chapterTranslationStopped => chapterTranslationStoppedOf();
  final void Function(bool) assignChapterTranslationStopped;
  set _chapterTranslationStopped(bool value) => assignChapterTranslationStopped(value);
  final bool Function() showChapterTranslationsOf;
  bool get _showChapterTranslations => showChapterTranslationsOf();
  final void Function(bool) assignShowChapterTranslations;
  set _showChapterTranslations(bool value) => assignShowChapterTranslations(value);
  final int Function(BuildContext context) decodeWidthFn;
  int _decodeWidth(BuildContext context) => decodeWidthFn(context);
  final int Function(BuildContext context) webtoonDecodeWidthFn;
  int _webtoonDecodeWidth(BuildContext context) => webtoonDecodeWidthFn(context);
  final Future<void> Function(PageImage p, int index, int width) fetchPageBytesFn;
  Future<void> _fetchPageBytes(PageImage p, int index, int width) => fetchPageBytesFn(p, index, width);
  final Map<String, String> _pageFile;
  final String Function(ReaderPrefs prefs) effectiveDirectionFn;
  String _effectiveDirection(ReaderPrefs prefs) => effectiveDirectionFn(prefs);
  final MangaPageSlot? Function(int i) slotAtFn;
  MangaPageSlot? _slotAt(int i) => slotAtFn(i);
  final bool Function(PageImage page) drawnLocallyFn;
  bool _drawnLocally(PageImage page) => drawnLocallyFn(page);

  void refreshTranslationForPageChanges() {
    if (!mounted || (_translatedPages.isEmpty && !_chapterTranslationRunning)) {
      return;
    }
    // Page changes only select which retained result is visible. They must not
    // cancel the chapter queue or discard pages that already finished.
    setState(() {});
  }

  void onMangaTranslationSelectionChanged(
    String sourceLanguage,
    String targetLanguage,
    MangaTranslationEngine engine,
    MangaOnlineTranslationProvider provider,
  ) {
    invalidateMangaTranslationRequests();
    setState(() {
      _translatedPages.clear();
      _failedTranslationPages.clear();
      _translationChapterIndex = null;
      _translationSourceLanguage = null;
      _translationTargetLanguage = null;
      _translationEngine = null;
      _translationOnlineProvider = null;
      _translationCompletedPages = 0;
      _translationTotalPages = 0;
      _chapterTranslationRunning = false;
      _chapterTranslationStopRequested = false;
      _chapterTranslationStopped = false;
      _showChapterTranslations = true;
    });
    unawaited(
      persistMangaTranslationSelection(
        sourceLanguage,
        targetLanguage,
        engine,
        provider,
      ),
    );
  }

  Future<void> persistMangaTranslationSelection(
    String sourceLanguage,
    String targetLanguage,
    MangaTranslationEngine engine,
    MangaOnlineTranslationProvider provider,
  ) async {
    try {
      final prefs = sl<ReaderPrefs>();
      await prefs.setMangaTranslationSourceLanguage(sourceLanguage);
      await prefs.setMangaTranslationTargetLanguage(targetLanguage);
      await prefs.setMangaTranslationEngine(engine);
      await prefs.setMangaOnlineTranslationProvider(provider);
    } catch (_) {
      // Translation remains usable for this session if a preference write
      // fails; no reader or page-loading behavior depends on these values.
    }
  }

  Future<void> openMangaTranslationSheet() async {
    try {
      final sourceLanguages = MangaTranslationLanguages.ocrIntersection(
        await _translationService.supportedOcrLanguages(),
      );
      final offlineLanguages = MangaTranslationLanguages.offlineIntersection(
        await _translationService.supportedOfflineLanguages(),
      );
      if (!mounted) return;
      if (sourceLanguages.isEmpty) {
        showAppToast(contextOf(), contextOf().l10n.mangaTranslationError);
        return;
      }

      setState(() => _showFloatingMangaTranslation = true);
      final prefs = sl<ReaderPrefs>();
      await showModalBottomSheet<void>(
        context: contextOf(),
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        builder: (context) => MangaPageTranslationSettingsSheet(
          sourceLanguages: sourceLanguages,
          onlineTargetLanguages: MangaTranslationLanguages.online,
          offlineTargetLanguages: offlineLanguages,
          initialSourceLanguage: prefs.mangaTranslationSourceLanguage,
          initialTargetLanguage: prefs.mangaTranslationTargetLanguage,
          initialEngine: prefs.mangaTranslationEngine,
          initialProvider: prefs.mangaOnlineTranslationProvider,
          closeOnSuccess: true,
          onSelectionChanged: onMangaTranslationSelectionChanged,
          onTranslate: translateMangaChapter,
          onCheckProviderKey: _translationService.isProviderConfigured,
          onSaveProviderKey: _translationService.saveProviderKey,
          onDeleteProviderKey: _translationService.removeProviderKey,
        ),
      );
    } on Object {
      if (mounted) showAppToast(contextOf(), contextOf().l10n.mangaTranslationError);
    }
  }

  Future<MangaPageTranslationResult?> translateMangaChapter(
    String sourceLanguage,
    String targetLanguage,
    MangaTranslationEngine engine,
    MangaOnlineTranslationProvider provider,
  ) async {
    final pages = _pages;
    final pageIndex = _pageIndex;
    if (pages == null || pageIndex < 0 || pageIndex >= pages.length) {
      throw StateError('There is no visible manga page to translate.');
    }
    final page = pages[pageIndex];
    final chapterIndex = _slotAt(pageIndex)?.chapterIdx ?? _index;
    final orderedTargets = chapterTranslationTargets(
      pages,
      chapterIndex,
      pageIndex,
    );
    if (orderedTargets.isEmpty) {
      throw StateError('There are no pages in the current manga chapter.');
    }
    if (_chapterTranslationRunning) {
      return _translatedPages[page.url];
    }

    final sameSession =
        _translationChapterIndex == chapterIndex &&
        _translationSourceLanguage == sourceLanguage &&
        _translationTargetLanguage == targetLanguage &&
        _translationEngine == engine &&
        _translationOnlineProvider == provider;
    if (sameSession && _failedTranslationPages.isEmpty) {
      final hasEveryPage = orderedTargets.every(
        (target) => _translatedPages.containsKey(target.page.url),
      );
      if (hasEveryPage) {
        if (!_showChapterTranslations) {
          setState(() => _showChapterTranslations = true);
        }
        return _translatedPages[page.url];
      }
    }

    final targets = sameSession
        ? orderedTargets
              .where((target) => !_translatedPages.containsKey(target.page.url))
              .toList(growable: false)
        : orderedTargets;
    if (targets.isEmpty) return _translatedPages[page.url];

    invalidateMangaTranslationRequests();
    final requestGeneration = _translationRequestGeneration;
    final status = await _translationService.modelStatus(
      sourceLanguage: sourceLanguage,
      targetLanguage: targetLanguage,
      engine: engine,
    );
    if (!isCurrentMangaTranslationSetup(requestGeneration)) {
      return null;
    }
    if (status.requiresConsentFor(engine)) {
      final consent = await confirmMangaTranslationModelDownload(engine);
      if (!isCurrentMangaTranslationSetup(requestGeneration) ||
          consent != true) {
        return null;
      }
      await downloadMangaTranslationModels(
        sourceLanguage: sourceLanguage,
        targetLanguage: targetLanguage,
        engine: engine,
      );
    }
    if (!isCurrentMangaTranslationSetup(requestGeneration)) {
      return null;
    }

    final firstResult = Completer<MangaPageTranslationResult?>();
    setState(() {
      if (!sameSession) {
        _translatedPages.clear();
        _failedTranslationPages.clear();
      }
      _translationChapterIndex = chapterIndex;
      _translationSourceLanguage = sourceLanguage;
      _translationTargetLanguage = targetLanguage;
      _translationEngine = engine;
      _translationOnlineProvider = provider;
      _translationTotalPages = orderedTargets.length;
      _translationCompletedPages = _translatedPages.length;
      _chapterTranslationRunning = true;
      _chapterTranslationStopRequested = false;
      _chapterTranslationStopped = false;
      _showChapterTranslations = true;
    });

    final alreadyTranslated = _translatedPages[page.url];
    if (alreadyTranslated != null) firstResult.complete(alreadyTranslated);
    unawaited(
      runMangaChapterTranslation(
        targets: targets,
        chapterIndex: chapterIndex,
        sourceLanguage: sourceLanguage,
        targetLanguage: targetLanguage,
        engine: engine,
        provider: provider,
        generation: requestGeneration,
        firstPageResult: firstResult,
      ),
    );
    return firstResult.future;
  }

  List<MangaTranslationPage> chapterTranslationTargets(
    List<PageImage> pages,
    int chapterIndex,
    int startingPageIndex,
  ) {
    final pageIndices = [
      for (var index = 0; index < pages.length; index++)
        if ((_slotAt(index)?.chapterIdx ?? _index) == chapterIndex) index,
    ];
    final orderedIndices = [
      ...pageIndices.where((index) => index >= startingPageIndex),
      ...pageIndices.where((index) => index < startingPageIndex),
    ];
    return [
      for (final index in orderedIndices)
        MangaTranslationPage(index: index, page: pages[index]),
    ];
  }

  Future<void> runMangaChapterTranslation({
    required List<MangaTranslationPage> targets,
    required int chapterIndex,
    required String sourceLanguage,
    required String targetLanguage,
    required MangaTranslationEngine engine,
    required MangaOnlineTranslationProvider provider,
    required int generation,
    required Completer<MangaPageTranslationResult?> firstPageResult,
  }) async {
    var stoppedBeforeQueueFinished = false;
    try {
      for (final target in targets) {
        if (!isCurrentMangaTranslation(generation, chapterIndex)) break;
        if (_chapterTranslationStopRequested) {
          stoppedBeforeQueueFinished = true;
          break;
        }
        try {
          final file = await translationPageFile(target);
          if (!isCurrentMangaTranslation(generation, chapterIndex)) break;
          final result = await _translationService.translatePage(
            pageUrl: PageUrl(target.page.url),
            filePath: file.path,
            sourceLanguage: sourceLanguage,
            targetLanguage: targetLanguage,
            engine: engine,
            onlineProvider: provider,
          );
          if (!isCurrentMangaTranslation(generation, chapterIndex)) break;
          if (result == null) {
            throw StateError('Manga page translation was cancelled.');
          }
          setState(() {
            _translatedPages[target.page.url] = result;
            _failedTranslationPages.remove(target.page.url);
            _translationCompletedPages++;
          });
          if (!firstPageResult.isCompleted) firstPageResult.complete(result);
        } on Object catch (error, stackTrace) {
          if (!isCurrentMangaTranslation(generation, chapterIndex)) break;
          setState(() {
            _failedTranslationPages[target.page.url] = target;
            _translationCompletedPages++;
          });
          if (!firstPageResult.isCompleted) {
            firstPageResult.completeError(error, stackTrace);
          }
        }
      }
    } finally {
      if (!firstPageResult.isCompleted) firstPageResult.complete(null);
      if (isCurrentMangaTranslation(generation, chapterIndex)) {
        setState(() {
          _chapterTranslationRunning = false;
          _chapterTranslationStopRequested = false;
          _chapterTranslationStopped = stoppedBeforeQueueFinished;
        });
      }
    }
  }

  Future<File> translationPageFile(MangaTranslationPage target) async {
    final cachedPath = _pageFile[target.page.url];
    if (cachedPath != null) {
      final cachedFile = File(cachedPath);
      if (await cachedFile.exists()) return cachedFile;
      // PageFileCache trims old files independently from this reader's
      // in-memory path map. Do not hand OCR a path that was evicted; clear it
      // so the normal cache lookup/recovery path below can resolve the page.
      _pageFile.remove(target.page.url);
      if (!mounted) {
        throw StateError('The manga reader closed while resolving a page.');
      }
    }

    final width = _effectiveDirection(sl<ReaderPrefs>()) == 'vertical'
        ? _webtoonDecodeWidth(contextOf())
        : _decodeWidth(contextOf());
    var file = await _pageFiles.fileFor(target.page.url, target.page.headers);
    if (file == null &&
        target.page.url.startsWith('http') &&
        !_drawnLocally(target.page)) {
      // Warm through the same cache manager used by the reader. PageFileCache
      // deliberately does not fetch ordinary network pages itself, because a
      // second independent fetch would download every page twice.
      await _fetchPageBytes(target.page, target.index, width);
      file = await _pageFiles.fileFor(target.page.url, target.page.headers);
    }
    if (file == null) {
      throw StateError('The manga page is not available for OCR.');
    }
    _pageFile[target.page.url] = file.path;
    return file;
  }

  bool isCurrentMangaTranslationSetup(int generation) =>
      mounted && generation == _translationRequestGeneration;

  bool isCurrentMangaTranslation(int generation, int chapterIndex) =>
      isCurrentMangaTranslationSetup(generation) &&
      _translationChapterIndex == chapterIndex;

  void invalidateMangaTranslationRequests() {
    _translationRequestGeneration++;
    _translationService.invalidatePendingRequests();
  }

  void requestMangaTranslationStop() {
    if (!_chapterTranslationRunning || _chapterTranslationStopRequested) return;
    setState(() => _chapterTranslationStopRequested = true);
  }

  Future<void> onFloatingMangaTranslationTap() async {
    if (_chapterTranslationRunning) return;
    final pages = _pages;
    final pageIndex = _pageIndex;
    if (pages == null || pageIndex < 0 || pageIndex >= pages.length) return;

    final chapterIndex = _slotAt(pageIndex)?.chapterIdx ?? _index;
    final hasCurrentChapterSession = _translationChapterIndex == chapterIndex;
    final prefs = sl<ReaderPrefs>();
    if (hasCurrentChapterSession && _chapterTranslationStopped) {
      if (!await ensureMangaTranslationProviderConfigured(prefs)) return;
      try {
        await translateMangaChapter(
          prefs.mangaTranslationSourceLanguage,
          prefs.mangaTranslationTargetLanguage,
          prefs.mangaTranslationEngine,
          prefs.mangaOnlineTranslationProvider,
        );
      } on Object {
        if (mounted) showAppToast(contextOf(), contextOf().l10n.mangaTranslationError);
      }
      return;
    }
    if (hasCurrentChapterSession && _failedTranslationPages.isNotEmpty) {
      if (!await ensureMangaTranslationProviderConfigured(prefs)) return;
      try {
        await retryFailedMangaTranslationPages(
          pages,
          chapterIndex,
          prefs.mangaTranslationSourceLanguage,
          prefs.mangaTranslationTargetLanguage,
          prefs.mangaTranslationEngine,
          prefs.mangaOnlineTranslationProvider,
        );
      } on Object {
        if (mounted) showAppToast(contextOf(), contextOf().l10n.mangaTranslationError);
      }
      return;
    }
    if (hasCurrentChapterSession && _translatedPages.isNotEmpty) {
      setState(() => _showChapterTranslations = !_showChapterTranslations);
      return;
    }
    if (!await ensureMangaTranslationProviderConfigured(prefs)) return;
    try {
      await translateMangaChapter(
        prefs.mangaTranslationSourceLanguage,
        prefs.mangaTranslationTargetLanguage,
        prefs.mangaTranslationEngine,
        prefs.mangaOnlineTranslationProvider,
      );
    } on Object {
      if (mounted) showAppToast(contextOf(), contextOf().l10n.mangaTranslationError);
    }
  }

  Future<bool> ensureMangaTranslationProviderConfigured(
    ReaderPrefs prefs,
  ) async {
    if (prefs.mangaTranslationEngine == MangaTranslationEngine.offline ||
        prefs.mangaOnlineTranslationProvider ==
            MangaOnlineTranslationProvider.google) {
      return true;
    }
    final configured = await _translationService.isProviderConfigured(
      prefs.mangaOnlineTranslationProvider,
    );
    if (!mounted) return false;
    if (!configured) {
      showAppToast(contextOf(), contextOf().l10n.mangaTranslationApiKeyMissing);
      return false;
    }
    return true;
  }

  Future<void> retryFailedMangaTranslationPages(
    List<PageImage> pages,
    int chapterIndex,
    String sourceLanguage,
    String targetLanguage,
    MangaTranslationEngine engine,
    MangaOnlineTranslationProvider provider,
  ) async {
    if (_translationSourceLanguage != sourceLanguage ||
        _translationTargetLanguage != targetLanguage ||
        _translationEngine != engine ||
        _translationOnlineProvider != provider) {
      return;
    }
    final targets = _failedTranslationPages.values.toList(growable: false);
    if (targets.isEmpty) return;
    invalidateMangaTranslationRequests();
    final generation = _translationRequestGeneration;
    final firstResult = Completer<MangaPageTranslationResult?>();
    setState(() {
      _translationTotalPages = chapterTranslationTargets(
        pages,
        chapterIndex,
        _pageIndex,
      ).length;
      _translationCompletedPages = _translatedPages.length;
      _chapterTranslationRunning = true;
      _chapterTranslationStopRequested = false;
      _chapterTranslationStopped = false;
      _showChapterTranslations = true;
    });
    unawaited(
      runMangaChapterTranslation(
        targets: targets,
        chapterIndex: chapterIndex,
        sourceLanguage: sourceLanguage,
        targetLanguage: targetLanguage,
        engine: engine,
        provider: provider,
        generation: generation,
        firstPageResult: firstResult,
      ),
    );
    await firstResult.future;
  }

  Future<bool> confirmMangaTranslationModelDownload(
    MangaTranslationEngine engine,
  ) async {
    final l10n = contextOf().l10n;
    final message = switch (engine) {
      MangaTranslationEngine.online => l10n.mangaTranslationOnlineModelConsent,
      MangaTranslationEngine.offline =>
        l10n.mangaTranslationOfflineModelConsent,
    };
    return await showDialog<bool>(
          context: contextOf(),
          builder: (context) => AlertDialog(
            title: Text(context.l10n.mangaTranslationModelConsentTitle),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(context.l10n.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: Text(context.l10n.download),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> downloadMangaTranslationModels({
    required String sourceLanguage,
    required String targetLanguage,
    required MangaTranslationEngine engine,
  }) async {
    final l10n = contextOf().l10n;
    final navigator = Navigator.of(contextOf(), rootNavigator: true);
    final progressRoute = DialogRoute<void>(
      context: contextOf(),
      barrierDismissible: false,
      builder: (context) {
        final title = switch (engine) {
          MangaTranslationEngine.online => l10n.mangaTranslationDownloadingOcr,
          MangaTranslationEngine.offline =>
            l10n.mangaTranslationDownloadingOfflineModels,
        };
        return AlertDialog(
          key: const ValueKey('manga-translation-download-dialog'),
          title: Text(title),
          content: Row(
            children: [
              const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
              const SizedBox(width: 16),
              Expanded(child: Text(l10n.mangaTranslationDownloadingMessage)),
            ],
          ),
        );
      },
    );
    unawaited(navigator.push<void>(progressRoute));
    try {
      await _translationService.downloadModels(
        sourceLanguage: sourceLanguage,
        targetLanguage: targetLanguage,
        engine: engine,
      );
    } finally {
      if (progressRoute.isActive) navigator.removeRoute(progressRoute);
    }
  }
}
