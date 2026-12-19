import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/di/injector.dart';
import '../../core/echo/echo_lyrics.dart';
import '../../core/echo/echo_lyrics_cache.dart';
import '../../core/echo/echo_manager.dart';
import '../../core/echo/echo_player.dart';
import '../../core/echo/echo_track.dart';
import '../../core/theme/app_colors.dart';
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
/// lives in memory only). No network is used.
Future<void> showEchoLyricsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    builder: (_) => const EchoLyricsSheet(),
  );
}

class EchoLyricsSheet extends StatefulWidget {
  const EchoLyricsSheet({super.key, this.cache});

  /// Injectable for tests; production uses app support dir.
  final EchoLyricsSidecarCache? cache;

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

  String _cacheKey(EchoTrack track) => EchoLyricsSidecarCache.keyFor(
    profileId: sl<EchoManager>().captureContext().sourceProfileId,
    extensionKey: track.extensionKey,
    trackId: track.id,
  );

  Future<void> _loadFor(EchoTrack track) async {
    final key = _trackKey(track);
    _loadedTrackKey = key;
    _lastScrolledLine = -2;
    if (!_cacheAllowed || !_displayAllowed(track)) {
      if (mounted) {
        setState(() {
          _lyrics = null;
          _loading = false;
        });
      }
      return;
    }
    setState(() => _loading = true);
    final cached = await _cache.read(_cacheKey(track));
    if (!mounted || _loadedTrackKey != key) return;
    setState(() {
      _lyrics = cached;
      _loading = false;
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
                        _importedTrackKey == _trackKey(track))
                ? _lyrics
                : null;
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
                Expanded(
                  child: !allowed
                      ? _message(l10n.echoLyricsBlocked)
                      : _loading
                      ? const Center(child: CircularProgressIndicator())
                      : lyrics == null
                      ? _message(l10n.echoLyricsEmpty)
                      : lyrics.isSynced
                      ? _syncedList(player, lyrics)
                      : _plainList(lyrics),
                ),
              ],
            ),
          ),
        );
      },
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
              child: Text(lyrics.lines[i].text, style: AppText.body),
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
    if (line.words.isEmpty) {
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
