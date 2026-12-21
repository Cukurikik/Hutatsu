import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../core/echo/echo_track.dart';
import '../../core/echo/music_library_store.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';
import '../sources/echo_mini_bar.dart';

/// Album/artist detail from search results: the tracks the source
/// actually returned for that album/artist, play-all + per-track.
class MusicGroupDetailScreen extends StatelessWidget {
  // App-lifetime, never notified: exists only so ListenableBuilder has
  // a listenable when no MusicLibraryStore is registered. Static, so
  // build does not mint an undisposed ValueNotifier per repaint.
  static final _neverChanges = ValueNotifier<int>(0);

  const MusicGroupDetailScreen({
    super.key,
    required this.title,
    required this.tracks,
    required this.onPlay,
  });

  final String title;
  final List<EchoTrack> tracks;
  final Future<void> Function(List<EchoTrack> tracks, int index) onPlay;

  @override
  Widget build(BuildContext context) {
    final store = sl.isRegistered<MusicLibraryStore>()
        ? sl<MusicLibraryStore>()
        : null;
    return Scaffold(
      backgroundColor: AppColors.bg,
      bottomNavigationBar: const EchoMiniBar(),
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        title: Text(title, style: AppText.barTitle),
      ),
      body: ListenableBuilder(
        listenable: store ?? _neverChanges,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
          children: [
            if (tracks.isNotEmpty)
              FilledButton.icon(
                onPressed: () => unawaited(onPlay(tracks, 0)),
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(context.l10n.echoPlayAll),
              ),
            const SizedBox(height: 12),
            for (var i = 0; i < tracks.length; i++)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  tracks[i].title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  tracks[i].artistLine,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: IconButton(
                  tooltip: context.l10n.musicFavorites,
                  icon: Icon(
                    store != null && store.isFavorite(tracks[i])
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                  ),
                  onPressed: store == null
                      ? null
                      : () => unawaited(store.toggleFavorite(tracks[i])),
                ),
                onTap: () => unawaited(onPlay(tracks, i)),
              ),
          ],
        ),
      ),
    );
  }
}

/// User playlist detail: ordered saved refs, tap to play (re-resolve
/// through the owning extension), play-all resolves up to 20 refs
/// sequentially on the explicit tap, remove per track, delete list.
class MusicPlaylistDetailScreen extends StatefulWidget {
  const MusicPlaylistDetailScreen({
    super.key,
    required this.playlistId,
    required this.resolveRef,
    required this.onPlay,
  });

  final String playlistId;
  final Future<EchoTrack?> Function(MusicTrackRef ref) resolveRef;
  final Future<void> Function(List<EchoTrack> tracks, int index) onPlay;

  @override
  State<MusicPlaylistDetailScreen> createState() =>
      _MusicPlaylistDetailScreenState();
}

class _MusicPlaylistDetailScreenState extends State<MusicPlaylistDetailScreen> {
  // See MusicGroupDetailScreen._neverChanges.
  static final _neverChanges = ValueNotifier<int>(0);

  var _resolvingAll = false;

  MusicLibraryStore? get _store =>
      sl.isRegistered<MusicLibraryStore>() ? sl<MusicLibraryStore>() : null;

  Future<void> _playAll(MusicPlaylist playlist) async {
    if (_resolvingAll) return;
    setState(() => _resolvingAll = true);
    final tracks = <EchoTrack>[];
    for (final ref in playlist.tracks.take(20)) {
      final track = await widget.resolveRef(ref);
      if (track != null) tracks.add(track);
    }
    if (!mounted) return;
    setState(() => _resolvingAll = false);
    if (tracks.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.echoRequestFailed)));
      return;
    }
    await widget.onPlay(tracks, 0);
  }

  @override
  Widget build(BuildContext context) {
    final store = _store;
    return Scaffold(
      backgroundColor: AppColors.bg,
      bottomNavigationBar: const EchoMiniBar(),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: store ?? _neverChanges,
          builder: (context, _) {
            final playlist = store?.playlists
                .where((p) => p.id == widget.playlistId)
                .firstOrNull;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppBar(
                  backgroundColor: AppColors.bg,
                  title: Text(
                    playlist?.name ?? context.l10n.echoKindPlaylist,
                    style: AppText.barTitle,
                  ),
                  actions: [
                    if (playlist != null)
                      IconButton(
                        tooltip: MaterialLocalizations.of(
                          context,
                        ).deleteButtonTooltip,
                        icon: const Icon(Icons.delete_outline_rounded),
                        onPressed: () async {
                          await store?.deletePlaylist(playlist.id);
                          if (context.mounted) {
                            Navigator.of(context).pop();
                          }
                        },
                      ),
                  ],
                ),
                Expanded(
                  child: playlist == null || playlist.tracks.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(20),
                          child: Text(
                            context.l10n.echoCatalogEmpty,
                            style: AppText.caption,
                          ),
                        )
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
                          children: [
                            FilledButton.icon(
                              onPressed: _resolvingAll
                                  ? null
                                  : () => unawaited(_playAll(playlist)),
                              icon: const Icon(Icons.play_arrow_rounded),
                              label: Text(
                                _resolvingAll ? '…' : context.l10n.echoPlayAll,
                              ),
                            ),
                            const SizedBox(height: 12),
                            for (final ref in playlist.tracks)
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  ref.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Text(
                                  ref.artistLine,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing: IconButton(
                                  icon: const Icon(Icons.close_rounded),
                                  onPressed: () => unawaited(
                                    store?.removeFromPlaylist(playlist.id, ref),
                                  ),
                                ),
                                onTap: () async {
                                  final track = await widget.resolveRef(ref);
                                  if (track != null) {
                                    await widget.onPlay([track], 0);
                                  }
                                },
                              ),
                          ],
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
