// Detail trailer/gallery gate + artwork gallery.
//
// The trailer itself is resolved elsewhere from metadata the app already
// queries (AniList/TMDB via TrailerService); this file only decides whether
// sensitive media may be shown/opened and renders the poster/backdrop art
// the detail page already has. No new source is scraped and no trailer URL
// is ever invented here: no resolved id means no trailer button.
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:hive/hive.dart';

import '../../core/di/injector.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';

import '../../core/aniyomi/aniyomi_image_provider.dart';
import '../../core/kotatsu/kotatsu_image_provider.dart';
import '../../core/mihon/mihon_image_provider.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/types/id_url_types.dart';
import '../../l10n/l10n.dart';

/// Fail-closed gate for sensitive (adult) trailer/gallery media.
///
/// Non-adult media is not sensitive and stays available in Kids/incognito.
/// Adult media needs every gate open at once: the adult-metadata (18+
/// catalogue) toggle on, a loaded non-Kids profile, and incognito off.
/// Any single closed gate hides it entirely — no autoplay, no button, no
/// gallery thumbnail, no fullscreen open. This is the catalogue toggle
/// ([PlaybackPrefs.adultMetadata]), NOT the NSFW-sources toggle: trailer
/// and gallery art come from AniList/TMDB metadata, and every other adult
/// catalogue gate in the app keys on `adultMetadata && !Kids`.
bool detailSensitiveMediaAllowed({
  required bool isAdult,
  required bool adultMetadata,
  required bool isKids,
  required bool incognito,
}) => !isAdult || (adultMetadata && !isKids && !incognito);

/// Production wiring of [detailSensitiveMediaAllowed]: reads the
/// adult-metadata toggle off the real [PlaybackPrefs] (a null [prefs] —
/// unregistered or box not open yet — counts as closed, never as
/// permission; the NSFW-sources toggle on the same prefs object is
/// deliberately not consulted). A profile that has not loaded for the
/// current user yet also counts as closed: until load lands the active
/// profile falls back to a non-Kids default, which must not open the
/// gate for a stored Kids profile.
bool detailSensitiveMediaAllowedForPrefs({
  required bool isAdult,
  required PlaybackPrefs? prefs,
  required bool profileLoaded,
  required bool isKids,
  required bool incognito,
}) => detailSensitiveMediaAllowed(
  isAdult: isAdult,
  adultMetadata: prefs?.adultMetadata ?? false,
  isKids: !profileLoaded || isKids,
  incognito: incognito,
);

/// Production gate, read live: unregistered prefs/profile and a profile
/// that has not loaded yet all count as closed. Shared by the trailer/
/// gallery, the cast/relations rows (phone + TV) and the extras fetch, so
/// every sensitive-metadata surface keys on exactly the same rule.
bool detailSensitiveMediaAllowedNow({required bool isAdult}) =>
    detailSensitiveMediaAllowedForPrefs(
      isAdult: isAdult,
      prefs:
          sl.isRegistered<PlaybackPrefs>() &&
              Hive.isBoxOpen(PlaybackPrefs.boxName)
          ? sl<PlaybackPrefs>()
          : null,
      profileLoaded:
          sl.isRegistered<ViewerProfileStore>() &&
          sl<ViewerProfileStore>().isLoadedForCurrentUser,
      isKids: sl.isRegistered<ViewerProfileStore>()
          ? sl<ViewerProfileStore>().activeProfile.isKids
          : true,
      incognito: IncognitoMode.on,
    );

/// Fires the moment any gate input flips (incognito, adult-metadata
/// toggle, profile switch/load), so gated rows hide/show live instead of
/// at the next unrelated rebuild.
Listenable detailSensitiveMediaGateChanges() => Listenable.merge([
  IncognitoMode.notifier,
  PlaybackPrefs.adultMetadataChanges,
  if (sl.isRegistered<ViewerProfileStore>()) ...[
    sl<ViewerProfileStore>().active,
    // Owner/profile identity can land or switch without the active
    // profile object changing (account switch, guest isolation,
    // first load): gated surfaces must re-check then too, not only
    // on a profile-object swap.
    sl<ViewerProfileStore>().contextRevision,
    sl<ViewerProfileStore>().identityRevision,
  ],
]);

/// A resolved trailer id, trimmed. Null/blank/whitespace-only metadata
/// yields null — no trailer button, no player — instead of a button that
/// only fails inside the player.
String? detailTrailerId(String? raw) {
  final id = raw?.trim();
  return id == null || id.isEmpty ? null : id;
}

/// Hero backdrop branch for the gated trailer.
///
/// When [allowed] is false (or no lookup exists yet) this returns [cover]
/// directly WITHOUT mounting a [FutureBuilder]: feeding a null future to
/// the same FutureBuilder that already resolved an id keeps the stale
/// snapshot data alive in Flutter, so the player would stay mounted and
/// autoplaying under a closed gate. Returning the cover branch instead
/// unmounts the player subtree, which disposes it. Reopening remounts
/// the FutureBuilder on the same (already resolved) future.
class DetailGatedTrailerBackdrop extends StatelessWidget {
  const DetailGatedTrailerBackdrop({
    super.key,
    required this.allowed,
    required this.trailer,
    required this.cover,
    required this.playerBuilder,
  });

  final bool allowed;
  final Future<String?>? trailer;
  final Widget cover;
  final Widget Function(String id) playerBuilder;

  @override
  Widget build(BuildContext context) {
    final future = trailer;
    if (!allowed || future == null) return cover;
    return FutureBuilder<String?>(
      future: future,
      builder: (context, snapshot) {
        final id = detailTrailerId(snapshot.data);
        if (id == null) return cover;
        return playerBuilder(id);
      },
    );
  }
}

enum DetailArtKind { poster, backdrop }

class DetailArt {
  const DetailArt({required this.url, required this.kind});

  final String url;
  final DetailArtKind kind;
}

/// The artwork the detail page already carries, deduplicated. Empty or
/// blank metadata yields no entry — the gallery is then absent, never a
/// placeholder pretending art exists.
List<DetailArt> detailGalleryArt({String? poster, String? backdrop}) {
  final seen = <String>{};
  final art = <DetailArt>[];
  for (final (raw, kind) in [
    (poster, DetailArtKind.poster),
    (backdrop, DetailArtKind.backdrop),
  ]) {
    final url = raw?.trim() ?? '';
    if (url.isEmpty || !seen.add(url)) continue;
    art.add(DetailArt(url: url, kind: kind));
  }
  return art;
}

/// Poster/backdrop strip on the detail page. Tapping a thumbnail opens the
/// fullscreen viewer (pinch zoom, swipe between the two). [canOpen] is
/// re-checked at tap time so a gate that closed after this section was
/// built still refuses the open.
class DetailGallerySection extends StatelessWidget {
  const DetailGallerySection({
    super.key,
    required this.art,
    required this.headers,
    required this.canOpen,
    this.gateChanges,
  });

  final List<DetailArt> art;
  final Map<String, String>? headers;
  final bool Function() canOpen;

  /// Fires when the sensitive-media gate may have flipped. Forwarded to
  /// the fullscreen viewer so an already-open viewer withdraws the art
  /// the moment the gate closes, instead of at the next swipe/rebuild.
  final Listenable? gateChanges;

  @override
  Widget build(BuildContext context) {
    if (art.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(context.l10n.gallery, style: AppText.sectionTitle),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 132,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: art.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, i) {
                final item = art[i];
                final wide = item.kind == DetailArtKind.backdrop;
                return Semantics(
                  button: true,
                  label: wide
                      ? context.l10n.backdropArtwork
                      : context.l10n.posterArtwork,
                  child: GestureDetector(
                    key: ValueKey('detail-gallery-${item.kind.name}'),
                    onTap: () {
                      if (!canOpen()) return;
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => _DetailArtViewer(
                            art: art,
                            headers: headers,
                            initialIndex: i,
                            canOpen: canOpen,
                            gateChanges: gateChanges,
                          ),
                        ),
                      );
                    },
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        width: wide ? 234 : 88,
                        height: 132,
                        child: _DetailArtImage(
                          url: item.url,
                          headers: headers,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Fullscreen artwork: pinch/double-tap zoom via [InteractiveViewer], swipe
/// between poster and backdrop. If the gate closes while this is open the
/// picture is withdrawn instead of staying on screen.
class _DetailArtViewer extends StatefulWidget {
  const _DetailArtViewer({
    required this.art,
    required this.headers,
    required this.initialIndex,
    required this.canOpen,
    this.gateChanges,
  });

  final List<DetailArt> art;
  final Map<String, String>? headers;
  final int initialIndex;
  final bool Function() canOpen;
  final Listenable? gateChanges;

  @override
  State<_DetailArtViewer> createState() => _DetailArtViewerState();
}

class _DetailArtViewerState extends State<_DetailArtViewer> {
  late final PageController _pages = PageController(
    initialPage: widget.initialIndex,
  );
  late int _index = widget.initialIndex;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The pushed route is not rebuilt by the parent section's
    // AnimatedBuilder, so listen here: a gate flip while the viewer is
    // open (async profile merge landing as Kids, incognito/adult toggle)
    // withdraws the art immediately.
    final changes = widget.gateChanges;
    if (changes == null) return _buildViewer(context);
    return AnimatedBuilder(
      animation: changes,
      builder: (context, _) => _buildViewer(context),
    );
  }

  Widget _buildViewer(BuildContext context) {
    if (!widget.canOpen()) {
      return const Scaffold(backgroundColor: Colors.black);
    }
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          PageView.builder(
            controller: _pages,
            itemCount: widget.art.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (context, i) => InteractiveViewer(
              key: ValueKey('detail-art-zoom-$i'),
              minScale: 1,
              maxScale: 5,
              child: Center(
                child: _DetailArtImage(
                  url: widget.art[i].url,
                  headers: widget.headers,
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ),
          Positioned(
            top: MediaQuery.paddingOf(context).top + 8,
            right: 12,
            child: Semantics(
              button: true,
              label: MaterialLocalizations.of(context).closeButtonTooltip,
              child: IconButton(
                icon: const Icon(Icons.close_rounded, color: Colors.white),
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ),
          ),
          if (widget.art.length > 1)
            Positioned(
              bottom: MediaQuery.paddingOf(context).bottom + 16,
              left: 0,
              right: 0,
              child: Text(
                '${_index + 1} / ${widget.art.length}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70),
              ),
            ),
        ],
      ),
    );
  }
}

/// Same image routing as the hero/poster: source-marker headers fetch bytes
/// through the source's own client, everything else is a cached network
/// image. A malformed marker falls back instead of throwing in build.
class _DetailArtImage extends StatelessWidget {
  const _DetailArtImage({
    required this.url,
    required this.headers,
    required this.fit,
  });

  final String url;
  final Map<String, String>? headers;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final aniSrcId = int.tryParse(headers?['x-ani-src'] ?? '');
    final mihonSrcId = int.tryParse(headers?['x-mihon-src'] ?? '');
    final kotaSrcKey = headers?['x-kota-src'];
    if (aniSrcId != null || mihonSrcId != null || kotaSrcKey != null) {
      return Image(
        image: aniSrcId != null
            ? AniyomiImage(SourceNumericId(aniSrcId), WebUrl(url))
            : mihonSrcId != null
            ? MihonImage(SourceNumericId(mihonSrcId), WebUrl(url))
            : KotatsuImage(kotaSrcKey!, WebUrl(url)),
        fit: fit,
        loadingBuilder: (_, child, progress) =>
            progress == null ? child : ColoredBox(color: AppColors.surface2),
        errorBuilder: (_, _, _) => ColoredBox(color: AppColors.surface2),
      );
    }
    final plainHeaders = headers == null
        ? null
        : Map<String, String>.fromEntries(
            headers!.entries.where((e) => !e.key.startsWith('x-')),
          );
    return CachedNetworkImage(
      imageUrl: url,
      httpHeaders: plainHeaders == null || plainHeaders.isEmpty
          ? null
          : plainHeaders,
      fit: fit,
      placeholder: (_, _) => ColoredBox(color: AppColors.surface2),
      errorWidget: (_, _, _) => ColoredBox(color: AppColors.surface2),
    );
  }
}
