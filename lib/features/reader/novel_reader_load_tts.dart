// Chapter loading and text-to-speech listening for the novel reader
// Extracted from novel_reader_screen.dart (god-file split round 3); behaviour unchanged.
import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/di/injector.dart';
import '../../core/models/episode.dart';
import '../../core/models/page_content.dart';
import '../../core/reading/read_store.dart';
import '../../core/reading/reader_prefs.dart';
import '../../core/repository/source_repository.dart';
import '../tts/novel_speech_text.dart';
import '../tts/system_tts.dart';
import '../tts/tts_cubit.dart';
import 'reader_auto_scroll.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';


/// Chapter loading and text-to-speech listening for the novel reader, extracted from the reader state as its own class
/// (god-file split round 3). Behaviour, text, gestures and focus order
/// are unchanged; everything the state owned arrives as a field,
/// getter, setter or callback, and context/mounted are read live.
class NovelReaderLoadTts {
  NovelReaderLoadTts({
    required this.contextOf,
    required this.mountedOf,
    required this.setState,
    required this.widgetCreateTtsOf,
    required this.widgetResolveChaptersOf,
    required this.widgetShowIdOf,
    required this.widgetShowTitleOf,
    required this.widgetSourceIdOf,
    required this.autoScrollOf,
    required this.indexOf,
    required this.assignIndex,
    required this.chaptersOf,
    required this.assignChapters,
    required this.assignLoading,
    required this.assignError,
    required this.textOf,
    required this.assignText,
    required this.assignLastScrollPermille,
    required this.voiceOf,
    required this.assignVoice,
    required this.ttsOf,
    required this.assignTts,
    required this.ttsSubscriptionOf,
    required this.assignTtsSubscription,
    required this.startingTtsOf,
    required this.assignStartingTts,
    required this.cancelledTtsStartOf,
    required this.assignCancelledTtsStart,
    required this.listeningOf,
    required this.assignListening,
    required this.ttsChapterIdOf,
    required this.assignTtsChapterId,
    required this.previousSpeechOf,
    required this.assignPreviousSpeech,
    required this.loadRequestOf,
    required this.assignLoadRequest,
    required this.chapterOf,
    required this.restoreScrollPositionFn,
    required this.currentPermilleFn,
    required this.saveProgressFn,
    required this.flushProgressFn,
    required this.nextIndexOf,
    required this.goToChapterFn,
    required this.chapterLabelFn,
  });

  final BuildContext Function() contextOf;
  final bool Function() mountedOf;

  /// The owning state's mounted flag, read live at each check.
  bool get mounted => mountedOf();
  final void Function(void Function()) setState;
  final Future<SystemTts> Function() Function() widgetCreateTtsOf;
  Future<SystemTts> Function() get widgetCreateTts => widgetCreateTtsOf();
  final bool Function() widgetResolveChaptersOf;
  bool get widgetResolveChapters => widgetResolveChaptersOf();
  final ShowId Function() widgetShowIdOf;
  ShowId get widgetShowId => widgetShowIdOf();
  final String Function() widgetShowTitleOf;
  String get widgetShowTitle => widgetShowTitleOf();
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
  final void Function(List<Episode>) assignChapters;
  set _chapters(List<Episode> value) => assignChapters(value);
  final void Function(bool) assignLoading;
  set _loading(bool value) => assignLoading(value);
  final void Function(String?) assignError;
  set _error(String? value) => assignError(value);
  final ChapterText? Function() textOf;
  ChapterText? get _text => textOf();
  final void Function(ChapterText?) assignText;
  set _text(ChapterText? value) => assignText(value);
  final void Function(int) assignLastScrollPermille;
  set _lastScrollPermille(int value) => assignLastScrollPermille(value);
  final SystemTts? Function() voiceOf;
  SystemTts? get _voice => voiceOf();
  final void Function(SystemTts?) assignVoice;
  set _voice(SystemTts? value) => assignVoice(value);
  final TtsCubit? Function() ttsOf;
  TtsCubit? get _tts => ttsOf();
  final void Function(TtsCubit?) assignTts;
  set _tts(TtsCubit? value) => assignTts(value);
  final StreamSubscription<TtsState>? Function() ttsSubscriptionOf;
  StreamSubscription<TtsState>? get _ttsSubscription => ttsSubscriptionOf();
  final void Function(StreamSubscription<TtsState>?) assignTtsSubscription;
  set _ttsSubscription(StreamSubscription<TtsState>? value) => assignTtsSubscription(value);
  final bool Function() startingTtsOf;
  bool get _startingTts => startingTtsOf();
  final void Function(bool) assignStartingTts;
  set _startingTts(bool value) => assignStartingTts(value);
  final bool Function() cancelledTtsStartOf;
  bool get _cancelledTtsStart => cancelledTtsStartOf();
  final void Function(bool) assignCancelledTtsStart;
  set _cancelledTtsStart(bool value) => assignCancelledTtsStart(value);
  final bool Function() listeningOf;
  bool get _listening => listeningOf();
  final void Function(bool) assignListening;
  set _listening(bool value) => assignListening(value);
  final ChapterId? Function() ttsChapterIdOf;
  ChapterId? get _ttsChapterId => ttsChapterIdOf();
  final void Function(ChapterId?) assignTtsChapterId;
  set _ttsChapterId(ChapterId? value) => assignTtsChapterId(value);
  final TtsState? Function() previousSpeechOf;
  TtsState? get _previousSpeech => previousSpeechOf();
  final void Function(TtsState?) assignPreviousSpeech;
  set _previousSpeech(TtsState? value) => assignPreviousSpeech(value);
  final int Function() loadRequestOf;
  int get _loadRequest => loadRequestOf();
  final void Function(int) assignLoadRequest;
  set _loadRequest(int value) => assignLoadRequest(value);
  final Episode Function() chapterOf;
  Episode get _chapter => chapterOf();
  final void Function() restoreScrollPositionFn;
  void _restoreScrollPosition() => restoreScrollPositionFn();
  final int Function() currentPermilleFn;
  int _currentPermille() => currentPermilleFn();
  final void Function({required bool flush}) saveProgressFn;
  void _saveProgress({required bool flush}) => saveProgressFn(flush: flush);
  final void Function() flushProgressFn;
  void _flushProgress() => flushProgressFn();
  final int? Function() nextIndexOf;
  int? get _nextIndex => nextIndexOf();
  final void Function(int? newIndex) goToChapterFn;
  void _goToChapter(int? newIndex) => goToChapterFn(newIndex);
  final String? Function(int? i) chapterLabelFn;
  String? _chapterLabel(int? i) => chapterLabelFn(i);

  /// Background upgrade for a Continue Reading resume: opened with just the
  /// one already-read chapter, this fetches the show's real chapter list
  /// (same repo call the Detail screen uses) and — once it lands — widens
  /// `_chapters` and corrects `_index` to the same chapter's new position,
  /// so prev/next light up without disturbing whatever's already on screen.
  /// Never touches `load()`/scroll state itself. Silent no-op on any
  /// failure, an empty/single-chapter result, or a chapter that can't be
  /// found in the fetched list — the single chapter stays a perfectly usable
  /// reader on its own.
  Future<void> maybeResolveChapters() async {
    if (!widgetResolveChapters || _chapters.length > 1) return;
    final current = _chapter;
    try {
      final fetched = await sl<SourceRepository>().episodes(
        WebUrl(widgetShowId),
        sourceId: widgetSourceId,
      );
      if (!mounted || fetched.length <= 1) return;
      var newIndex = fetched.indexWhere((c) => c.url == current.url);
      if (newIndex < 0) {
        newIndex = fetched.indexWhere((c) => c.id == current.id);
      }
      if (newIndex < 0) return;
      setState(() {
        _chapters = fetched;
        _index = newIndex;
      });
    } catch (_) {
      // Keep the single chapter — no error UI, no regression.
    }
  }

  Future<void> load() async {
    final request = ++_loadRequest;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final text = await sl<SourceRepository>().chapterText(
        ChapterUrl(_chapter.url),
        sourceId: widgetSourceId,
      );
      if (!mounted || request != _loadRequest) return;
      setState(() {
        _text = text;
        _loading = false;
      });
      if (_listening) {
        final cubit = _tts!;
        final shouldPlay = cubit.state.continueChapter;
        final loaded = await loadSpeech(text, index: 0);
        if (loaded && mounted && request == _loadRequest && shouldPlay) {
          await cubit.play();
        }
      } else {
        _restoreScrollPosition();
      }
    } catch (_) {
      if (!mounted || request != _loadRequest) return;
      if (_listening) unawaited(_tts?.stop());
      setState(() {
        _error = "Couldn't load this chapter.";
        _loading = false;
      });
    }
  }

  Future<void> startListening() async {
    final text = _text;
    if (text == null || _startingTts) return;
    _autoScroll.stop();
    _lastScrollPermille = _currentPermille();
    setState(() {
      _startingTts = true;
      _cancelledTtsStart = false;
    });
    try {
      // Paint the listening screen before waking the audio service or Piper.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || _cancelledTtsStart || !identical(text, _text)) return;
      final voice = _voice ??= await widgetCreateTts();
      if (!mounted || _cancelledTtsStart || !identical(text, _text)) return;
      final cubit = _tts ??= TtsCubit(voice);
      _ttsSubscription ??= cubit.stream.listen(onSpeechChanged);
      await voice.attach(cubit);
      // The saved voice; falls back to the phone's own if it can't start.
      await voice.useVoice(EntityId(sl<ReaderPrefs>().novelVoice));
      if (!mounted || _cancelledTtsStart || !identical(text, _text)) return;
      final saved = sl<ReadStore>().sentenceIndex(
        widgetSourceId,
        widgetShowId,
        ChapterId(_chapter.id),
      );
      if (await loadSpeech(text, index: saved ?? 0) &&
          mounted &&
          !_cancelledTtsStart) {
        await cubit.play();
      }
    } catch (_) {
      if (mounted && !_cancelledTtsStart) {
        showListenMessage(contextOf().l10n.ttsVoiceFailed);
      }
    } finally {
      if (mounted) {
        setState(() => _startingTts = false);
        if (!_listening && !_cancelledTtsStart) _restoreScrollPosition();
      }
    }
  }

  void leaveListening() {
    if (_listening) _flushProgress();
    setState(() {
      _cancelledTtsStart = _startingTts;
      _listening = false;
    });
    unawaited(_tts?.stop());
    _restoreScrollPosition();
  }

  Future<bool> loadSpeech(ChapterText text, {required int index}) async {
    final cubit = _tts!;
    final chapter = _chapter;
    final paragraphs = novelSpeechParagraphs(
      text.html,
      names: sl<ReaderPrefs>().novelPronunciations,
    );
    if (paragraphs.isEmpty) {
      await cubit.stop();
      if (mounted) {
        showListenMessage(contextOf().l10n.ttsNoText);
      }
      return false;
    }
    _ttsChapterId = null;
    _previousSpeech = null;
    await cubit.load(paragraphs, index: index);
    if (!mounted ||
        (_startingTts && _cancelledTtsStart) ||
        !identical(_text, text) ||
        cubit.state.stopped) {
      return false;
    }
    _voice?.setChapter(chapter.id, widgetShowTitle, _chapterLabel(_index)!);
    setState(() {
      _ttsChapterId = ChapterId(chapter.id);
      _listening = true;
    });
    return true;
  }

  void showListenMessage(String message) {
    ScaffoldMessenger.of(
      contextOf(),
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void onSpeechChanged(TtsState state) {
    if (!mounted || !_listening) return;
    if (state.stopped) {
      setState(() => _listening = false);
      _restoreScrollPosition();
      return;
    }
    if (_ttsChapterId != ChapterId(_chapter.id) || _text == null) return;
    final previous = _previousSpeech;
    _previousSpeech = state;
    if (state.continueChapter && previous?.continueChapter != true) {
      final next = _nextIndex;
      if (next != null) {
        _goToChapter(next); // This flushes progress for the completed chapter.
        return;
      }
      unawaited(_tts?.pause());
    }
    if (state.index != previous?.index ||
        state.completed != previous?.completed ||
        state.playing != previous?.playing) {
      _saveProgress(flush: !state.playing);
    }
  }

  Future<void> changePronunciations(Map<String, String> names) async {
    final cubit = _tts!;
    final text = _text;
    if (text == null) return;
    final wasPlaying = cubit.state.playing;
    await sl<ReaderPrefs>().setNovelPronunciations(names);
    if (!mounted || !_listening || !identical(text, _text)) return;
    final loaded = await loadSpeech(text, index: cubit.state.index);
    if (loaded && mounted && wasPlaying) await cubit.play();
  }
}
