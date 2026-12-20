import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/di/injector.dart';
import '../../core/echo/echo_lrclib.dart';
import '../../core/echo/echo_lyrics.dart';
import '../../core/echo/echo_lyrics_cache.dart';
import '../../core/echo/echo_manager.dart';
import '../../core/echo/echo_player.dart';
import '../../core/echo/echo_track.dart';
import '../../core/theme/app_colors.dart';
import '../../core/translation/plain_text_translation_service.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';

/// Echo lyrics sheet (Audit Skills B7): synced lines with
/// per-word karaoke highlight and bilingual second line,
/// plain-lyrics fallback when no stamps exist, and `.lrc`
/// import into the profile-scoped sidecar cache.
///
/// Fail-closed gates, re-checked on every build so a gate
/// flip under an open sheet takes effect immediately:
/// explicit/adult-signal tracks need the 18+ gate open,
/// unknown-explicit is blocked for Kids and before the
/// identity loads, and incognito/guest/unloaded contexts
/// never read or write the sidecar cache (an import there
/// lives in memory only).
///
/// EA4: when the cache has no synced lyrics, LRCLIB is
/// queried automatically — but only with the display gate
/// open and incognito off, because the query itself would
/// tell a third party what is playing. Manual offset,
/// a karaoke highlight toggle, and per-line translation
/// (existing plain-text translation service, no account)
/// complete the sheet; translation sends lyric lines only
/// after the user taps the chip.
Future<void> showEchoLyricsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    builder: (_) => const EchoLyricsSheet(),
  );
}

class EchoLyricsSheet extends StatefulWidget {
  const EchoLyricsSheet({super.key, this.cache, this.lrclib, this.translator});

  /// Injectable for tests; production uses app support dir.
  final EchoLyricsSidecarCache? cache;
  final EchoLrclibClient? lrclib;
  final EchoLyricTranslator? translator;

  @override
  State<EchoLyricsSheet> createState() => _EchoLyricsSheetState();
}

class _EchoLyricsSheetState extends State<EchoLyricsSheet> {
  late final EchoLyricsSidecarCache _cache =
      widget.cache ??
      EchoLyricsSidecarCache(
        directoryProvider: () async {
          final base = await getApplicationSupportDirectory();
          return Directory('${base.path}/echo_lyrics');
        },
      );

  EchoLyrics? _lyrics;
  String? _loadedTrackKey;
  String? _importedTrackKey;
  String? _fetchedTrackKey;
  EchoLyrics? _translated;
  String? _translatedTrackKey;
  int _offsetMs = 0;
  bool _karaoke = true;
  bool _showTranslation = false;
  bool _translating = false;
  bool _loading = false;
  int _lastScrolledLine = -2;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  String _trackKey(EchoTrack track) =>
      '${track.extensionKey}\u0000${track.id}';

  bool get _cacheAllowed {
    if (!sl.isRegistered<EchoManager>()) return false;
    final manager = sl<EchoManager>();
    return echoLyricsCacheAllowed(
      incognito: manager.incognito,
      identityLoaded: manager.identityLoaded,
      isGuest: manager.isGuest,
    );
  }

  bool _displayAllowed(EchoTrack track) {
    if (!sl.isRegistered<EchoManager>()) return false;
    final manager = sl<EchoManager>();
    return echoLyricsDisplayAllowed(
      isKids: manager.isKids,
      identityLoaded: manager.identityLoaded,
      nsfwAllowed: manager.nsfwAllowed,
      trackExplicit: track.isExplicit,
      explicitUnknown: track.explicitUnknown,
      hasAdultSignal: track.hasAdultSignal,
    );
  }

  bool _fetchAllowed(EchoTrack track) {
    if (!sl.isRegistered<EchoManager>()) return false;
    // Identity must be loaded too: it may still resolve
    // to Kids, and the query itself leaks what is playing.
    if (!sl<EchoManager>().identityLoaded) return false;
    return echoLyricsFetchAllowed(
      incognito: sl<EchoManager>().incognito,
      displayAllowed: _displayAllowed(track),
    );
  }

  String _cacheKey(EchoTrack track) => EchoLyricsSidecarCache.keyFor(
    profileId: sl<EchoManager>().captureContext().sourceProfileId,
    extensionKey: track.extensionKey,
    trackId: track.id,
  );

  Future<void> _loadFor(EchoTrack track) async {
    final key = _trackKey(track);
    _loadedTrackKey = key;
    _lastScrolledLine = -2;
    _offsetMs = 0;
    _translated = null;
    _translatedTrackKey = null;
    _showTranslation = false;
    if (!_displayAllowed(track)) {
      if (mounted) {
        setState(() {
          _lyrics = null;
          _loading = false;
        });
      }
      return;
    }
    setState(() => _loading = true);
    EchoLyrics? cached;
    if (_cacheAllowed) {
      cached = await _cache.read(_cacheKey(track));
      if (!mounted || _loadedTrackKey != key) return;
      _offsetMs = await _cache.readOffsetMs(_cacheKey(track));
      if (!mounted || _loadedTrackKey != key) return;
    }
    if ((cached != null && cached.isSynced) || !_fetchAllowed(track)) {
      setState(() {
        _lyrics = cached;
        _loading = false;
      });
      return;
    }
    // EA4 automatic LRCLIB sync. The gate is re-checked
    // after the await: a flip to incognito/Kids/18+-closed
    // or a track change discards the result entirely.
    final fetched = await (widget.lrclib ?? EchoLrclibClient()).fetch(track);
    if (!mounted || _loadedTrackKey != key) return;
    // An import during the fetch wins; never overwrite it.
    if (_importedTrackKey == key) {
      setState(() => _loading = false);
      return;
    }
    if (!_fetchAllowed(track)) {
      setState(() {
        _lyrics = cached;
        _loading = false;
      });
      return;
    }
    final merged = resolveEchoLyrics(primary: fetched, fallback: cached);
    setState(() {
      _lyrics = merged;
      _loading = false;
      if (fetched != null) _fetchedTrackKey = key;
    });
    if (fetched != null && _cacheAllowed && _loadedTrackKey == key) {
      await _cache.write(_cacheKey(track), merged!);
    }
  }

  void _setOffset(EchoTrack track, int offsetMs) {
    final clamped = offsetMs.clamp(-30000, 30000);
    setState(() => _offsetMs = clamped);
    _lastScrolledLine = -2;
    if (_cacheAllowed && _loadedTrackKey == _trackKey(track)) {
      // Fire-and-forget: the session offset already applies.
      _cache.writeOffsetMs(_cacheKey(track), clamped);
    }
  }

  Future<void> _toggleTranslation(EchoTrack track, EchoLyrics lyrics) async {
    final key = _trackKey(track);
    if (_showTranslation) {
      setState(() => _showTranslation = false);
      return;
    }
    if (_translated != null && _translatedTrackKey == key) {
      setState(() => _showTranslation = true);
      return;
    }
    if (_translating) return;
    final target = Localizations.localeOf(context).languageCode;
    setState(() => _translating = true);
    final translator =
        widget.translator ??
        (String text, String lang) => PlainTextTranslationService.withOwnerChain().translate(
          text,
          sourceLanguage: 'auto',
          targetLanguage: lang,
        );
    final translated = await translateEchoLyrics(
      lyrics,
      translator: translator,
      targetLanguage: target,
    );
    if (!mounted || _loadedTrackKey != key) return;
    // Lyrics replaced (import/fetch) while translating:
    // the translation belongs to the old text, drop it.
    if (!identical(_lyrics, lyrics)) {
      setState(() => _translating = false);
      return;
    }
    setState(() => _translating = false);
    if (translated == null || !_displayAllowed(track)) {
      if (translated == null) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text(context.l10n.echoLyricsTranslateFailed)),
        );
      }
      return;
    }
    setState(() {
      _translated = translated;
      _translatedTrackKey = key;
      _showTranslation = true;
    });
  }

  Future<void> _import(EchoTrack track) async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['lrc', 'txt'],
    );
    final path = picked?.path;
    if (path == null || !mounted) return;
    EchoLyrics? parsed;
    try {
      final file = File(path);
      // Cap is enforced on the file size before any read.
      if (await file.length() <= echoLyricsMaxBytes) {
        parsed = parseEchoLyricsBytes(await file.readAsBytes());
      }
    } on FileSystemException {
      parsed = null;
    }
    if (!mounted) return;
    if (parsed == null) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(context.l10n.echoLyricsInvalid)),
      );
      return;
    }
    // Track changed while the picker was open: the import
    // belongs to the old track, never shown for the new one.
    if (_loadedTrackKey != _trackKey(track)) return;
    final merged = resolveEchoLyrics(primary: parsed, fallback: _lyrics);
    setState(() {
      _lyrics = merged;
      _importedTrackKey = _trackKey(track);
      _translated = null;
      _translatedTrackKey = null;
      _showTranslation = false;
    });
    // The track may have changed while the picker was open:
    // only persist against the track the import was for,
    // and only when the cache gate allows it.
    if (_cacheAllowed && _loadedTrackKey == _trackKey(track)) {
      await _cache.write(_cacheKey(track), merged!);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!sl.isRegistered<EchoPlayer>()) return const SizedBox.shrink();
    final player = sl<EchoPlayer>();
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final track = player.current;
        if (track == null) return const SizedBox.shrink();
        if (_loadedTrackKey != _trackKey(track) && !_loading) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _loadFor(track);
          });
        }
        final l10n = context.l10n;
        final allowed = _displayAllowed(track);
        final lyrics =
            allowed &&
                    (_cacheAllowed ||
                        _importedTrackKey == _trackKey(track) ||
                        _fetchedTrackKey == _trackKey(track))
                ? _lyrics
                : null;
        final base =
            _showTranslation &&
                    _translatedTrackKey == _trackKey(track) &&
                    _translated != null
                ? _translated
                : lyrics;
        final display = base?.shiftedBy(Duration(milliseconds: _offsetMs));
        return SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.7,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.echoLyrics,
                          style: AppText.headline,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (allowed)
                        TextButton.icon(
                          onPressed: () => _import(track),
                          icon: const Icon(Icons.file_upload_outlined),
                          label: Text(l10n.echoLyricsImport),
                        ),
                    ],
                  ),
                ),
                if (allowed && !_cacheAllowed)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      l10n.echoLyricsNotSaved,
                      style: AppText.caption,
                    ),
                  ),
                if (allowed && lyrics != null)
                  _controls(track, lyrics),
                Expanded(
                  child: !allowed
                      ? _message(l10n.echoLyricsBlocked)
                      : _loading
                      ? const Center(child: CircularProgressIndicator())
                      : display == null
                      ? _message(l10n.echoLyricsEmpty)
                      : display.isSynced
                      ? _syncedList(player, display)
                      : _plainList(display),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _controls(EchoTrack track, EchoLyrics lyrics) {
    final l10n = context.l10n;
    final seconds = (_offsetMs / 1000).toStringAsFixed(1);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          if (lyrics.isSynced) ...[
            FilterChip(
              label: Text(l10n.echoLyricsKaraoke),
              selected: _karaoke,
              onSelected: (v) => setState(() => _karaoke = v),
            ),
            const SizedBox(width: 8),
          ],
          FilterChip(
            label: Text(l10n.echoLyricsTranslate),
            selected: _showTranslation,
            onSelected: _translating
                ? null
                : (_) => _toggleTranslation(track, lyrics),
          ),
          if (_translating) ...[
            const SizedBox(width: 8),
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ],
          if (lyrics.isSynced) ...[
            const SizedBox(width: 16),
            Text(l10n.echoLyricsOffset, style: AppText.caption),
            IconButton(
              icon: const Icon(Icons.remove),
              tooltip: '-0.5s',
              onPressed: () => _setOffset(track, _offsetMs - 500),
            ),
            Text(
              '${_offsetMs > 0 ? '+' : ''}${seconds}s',
              style: AppText.caption,
            ),
            IconButton(
              icon: const Icon(Icons.add),
              tooltip: '+0.5s',
              onPressed: () => _setOffset(track, _offsetMs + 500),
            ),
            IconButton(
              icon: const Icon(Icons.restart_alt),
              tooltip: '0s',
              onPressed: _offsetMs == 0
                  ? null
                  : () => _setOffset(track, 0),
            ),
          ],
        ],
      ),
    );
  }

  Widget _message(String text) => Padding(
    padding: const EdgeInsets.all(24),
    child: Center(child: Text(text, style: AppText.body)),
  );

  Widget _plainList(EchoLyrics lyrics) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            context.l10n.echoLyricsPlain,
            style: AppText.caption,
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: lyrics.lines.length,
            itemBuilder: (_, i) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(lyrics.lines[i].text, style: AppText.body),
                  if (lyrics.lines[i].secondary != null)
                    Text(lyrics.lines[i].secondary!, style: AppText.caption),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _syncedList(EchoPlayer player, EchoLyrics lyrics) {
    final active = lyrics.lineIndexAt(player.position);
    if (active != _lastScrolledLine && active >= 0) {
      _lastScrolledLine = active;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_scroll.hasClients) return;
        final target = (active * 64.0 - 128).clamp(
          0.0,
          _scroll.position.maxScrollExtent,
        );
        _scroll.animateTo(
          target,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      });
    }
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.all(16),
      itemExtent: 64,
      itemCount: lyrics.lines.length,
      itemBuilder: (_, i) {
        final line = lyrics.lines[i];
        final isActive = i == active;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            isActive
                ? _karaokeLine(lyrics, i, player)
                : Text(
                    line.text,
                    style: AppText.body.copyWith(
                      color: AppColors.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
            if (line.secondary != null)
              Text(
                line.secondary!,
                style: AppText.caption,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        );
      },
    );
  }

  Widget _karaokeLine(EchoLyrics lyrics, int index, EchoPlayer player) {
    final line = lyrics.lines[index];
    final progress = lyrics.wordProgressAt(
      index,
      player.position,
      trackDuration: player.duration > Duration.zero
          ? player.duration
          : null,
    );
    if (!_karaoke || line.words.isEmpty) {
      return Text(
        line.text,
        style: AppText.headline,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }
    return RichText(
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      text: TextSpan(
        style: AppText.headline,
        children: [
          for (var i = 0; i < line.words.length; i++) ...[
            TextSpan(
              text: line.words[i].text,
              style: TextStyle(
                color: i <= progress.wordIndex
                    ? AppColors.accent
                    : AppColors.textSecondary,
              ),
            ),
            if (i + 1 < line.words.length) const TextSpan(text: ' '),
          ],
        ],
      ),
    );
  }
}
