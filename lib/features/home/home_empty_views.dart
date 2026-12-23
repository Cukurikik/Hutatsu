import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderProxyBox;
import '../../core/mode/content_mode.dart';
import '../../core/models/episode.dart';
import '../../core/models/provider_info.dart';
import '../../core/reading/read_history.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/zmode/zmode_prefs.dart';
import '../../l10n/l10n.dart';
import '../reader/manga_reader_screen.dart';
import '../reader/novel_reader_screen.dart';
import '../../core/hutatsu_ext/hutatsu_ext.dart';
import '../../core/ui/source_switcher.dart';
import '../sources/novel_catalog_screen.dart';
import '../../core/ui/states.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Home's "provider returned no sections" branch. A reading mode with
/// literally nothing installed for it gets a message that says so, with an
/// action into the install flow — today's [SourceUnavailable] ("couldn't
/// load, try again") is flat wrong there, since nothing failed, there's just
/// nothing set up. Anime mode (and a reading mode whose installed source
/// failed to load) keeps [SourceUnavailable] exactly as before.
///
/// Extracted as its own widget — rather than inlined in [_HomeViewState]'s
/// build — so this decision is testable without pumping the real
/// [HomeScreen], whose `initState` fires a real network call.
class HomeLoadedEmptyView extends StatelessWidget {
  const HomeLoadedEmptyView({
    super.key,
    required this.mode,
    required this.sourceName,
    required this.onRetry,
    required this.onInstallSources,
    this.cloudflareUrl,
    this.onSolveCloudflare,
    this.cloudflareUnsupported = false,
    this.offline = false,
    this.isMetadataProvider = false,
    this.rateLimitedSeconds,
    this.novelClient,
  });

  final ContentMode mode;
  final String sourceName;

  /// Whether [sourceName] is a metadata catalogue (AniList, TMDB…) rather than
  /// an installed source. They fail the same way but the remedy differs, and
  /// telling someone to "switch source at the top" when the catalogue is down
  /// points at a control that has nothing to do with it.
  final bool isMetadataProvider;

  /// Seconds until it will answer again, when the failure was a rate limit.
  final int? rateLimitedSeconds;
  final VoidCallback onRetry;

  /// Nothing reached the network. Takes priority over the no-sources guide:
  /// offering to install extensions is useless advice when the problem is the
  /// connection, and it is the wrong thing to blame.
  final bool offline;
  final VoidCallback onInstallSources;

  /// Injeksi test katalog novel bawaan; bawaan klien produksi.
  final HutatsuNovelClient? novelClient;

  /// Non-null when the active source is blocked by a Cloudflare challenge;
  /// [onSolveCloudflare] opens the visible solve WebView and reloads after.
  final CloudflareUrl? cloudflareUrl;
  final Future<void> Function()? onSolveCloudflare;
  final bool cloudflareUnsupported;

  @override
  Widget build(BuildContext context) {
    // A Cloudflare block takes priority over the no-sources guide: the source
    // IS installed, it's just gated behind a challenge the user can solve.
    if (cloudflareUrl != null &&
        (onSolveCloudflare != null || cloudflareUnsupported)) {
      return SourceUnavailable(
        sourceName: sourceName,
        onRetry: onRetry,
        onSolveCloudflare: onSolveCloudflare,
        cloudflareUnsupported: cloudflareUnsupported,
      );
    }
    if (offline) {
      return SourceUnavailable(
        sourceName: sourceName,
        onRetry: onRetry,
        offline: true,
      );
    }
    // Metadata catalogue (Z Mode) browses AniList/TMDB/MAL — installed
    // streaming extensions are only needed at play time, so an empty home
    // here means the catalogue fetch failed, not "nothing installed". His
    // guard, kept on top of this screen.
    if (!ZModePrefs.enabled && !hasSourcesFor(mode)) {
      // Novel punya ekstensi bawaan terbukti (NovelBin): fresh
      // install nol input langsung katalog nyata yang bisa dibuka
      // sampai teks chapter, bukan guide "belum ada sumber".
      if (mode == ContentMode.novel && hutatsuNovelSites.isNotEmpty) {
        return NovelCatalogScreen(
          site: hutatsuNovelSites.first,
          client: novelClient,
          embedded: true,
        );
      }
      return NoSourcesGuide(mode: mode, onBrowse: onInstallSources);
    }
    return SourceUnavailable(
      sourceName: sourceName,
      onRetry: onRetry,
      offline: offline,
      isMetadataProvider: isMetadataProvider,
      rateLimitedSeconds: rateLimitedSeconds,
    );
  }
}

/// Centers [child] when it fits and lets it scroll when it does not
/// (small phone, large system font, Continue row above eating the
/// remaining sliver height). A plain centered Column overflowed by
/// 69px at 320x568/textScale 1.3 and pushed Retry off-screen (P0).
class _ScrollableCenter extends StatelessWidget {
  const _ScrollableCenter({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    // RB4 siklus67: home puts this inside
    // SliverFillRemaining(hasScrollBody: false), which
    // queries the child's intrinsic height every layout.
    // LayoutBuilder has no intrinsic dimensions and
    // asserts in debug (the root_shell_tv harness hung
    // in pumpAndSettle spamming that assertion), so
    // report zero intrinsic size: the sliver extent
    // is the remaining viewport space, and the inner
    // scroll view handles content taller than that.
    // Width too (siklus68): LayoutBuilder supports no
    // intrinsic width either, so an IntrinsicWidth host
    // asserted the same way. Boundary: this view is for
    // bounded hosts only (SliverFillRemaining, Scaffold
    // body on TV) -- never put it under IntrinsicHeight/
    // IntrinsicWidth/dialog/table sizing, which would
    // measure it as zero and collapse it silently.
    return _ZeroIntrinsicSize(
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}

/// Reports zero intrinsic size so a
/// SliverFillRemaining(hasScrollBody: false) parent
/// sizes this to the remaining viewport space instead
/// of asking a LayoutBuilder for intrinsics it does
/// not support (height siklus67, width siklus68).
/// Bounded hosts only: an intrinsic-sizing parent
/// (IntrinsicHeight/IntrinsicWidth/dialog/table)
/// measures this as zero -- see _ScrollableCenter.
class _ZeroIntrinsicSize extends SingleChildRenderObjectWidget {
  const _ZeroIntrinsicSize({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderZeroIntrinsicSize();
}

class _RenderZeroIntrinsicSize extends RenderProxyBox {
  @override
  double computeMinIntrinsicWidth(double height) => 0;

  @override
  double computeMaxIntrinsicWidth(double height) => 0;

  @override
  double computeMinIntrinsicHeight(double width) => 0;

  @override
  double computeMaxIntrinsicHeight(double width) => 0;

  // Siklus69 (jarum69): dry layout too -- a dialog/table
  // host may ask before real layout, and LayoutBuilder
  // supports no dry layout either (proved red). Zero,
  // consistent with the intrinsic size above.
  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      constraints.constrain(Size.zero);
}

/// Friendly "nothing installed for this mode yet" state — a mode-aware icon in
/// a soft accent circle, a warm one-liner, and a single rounded button into
/// Providers. Replaces the bare [EmptyState] so an empty manga/novel/streaming
/// home reads as "let's set this up" rather than an error.
class NoSourcesGuide extends StatelessWidget {
  const NoSourcesGuide({super.key, required this.mode, required this.onBrowse});

  final ContentMode mode;
  final VoidCallback onBrowse;

  @override
  Widget build(BuildContext context) {
    final label = mode.label; // Streaming / Manga / Novel
    final (icon, noun) = switch (mode) {
      ContentMode.anime => (Icons.live_tv_rounded, 'shows'),
      ContentMode.manga => (Icons.auto_stories_rounded, 'manga'),
      ContentMode.novel => (Icons.menu_book_rounded, 'novels'),
    };
    return _ScrollableCenter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(40, 24, 40, 48),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 104,
              height: 104,
              decoration: BoxDecoration(
                color: AppColors.accent.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 46, color: AppColors.accent),
            ),
            const SizedBox(height: 22),
            Text(
              'No $label sources yet',
              textAlign: TextAlign.center,
              style: AppText.headline.copyWith(fontSize: 20),
            ),
            const SizedBox(height: 10),
            Text(
              'Add a source from Providers and your $noun will show up here.',
              textAlign: TextAlign.center,
              style: AppText.body.copyWith(
                color: AppColors.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 26),
            FilledButton.icon(
              onPressed: onBrowse,
              icon: const Icon(Icons.add_rounded, size: 20),
              label: Text(context.l10n.browseSources),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 26,
                  vertical: 13,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(28),
                ),
                textStyle: AppText.button.copyWith(color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown on Home when the active source finished loading but returned no rows —
/// typically a dead/blocked site. Offers a retry and points to the source
/// switcher. Continue Watching (app-side) still renders above this.
class SourceUnavailable extends StatelessWidget {
  const SourceUnavailable({
    super.key,
    required this.sourceName,
    required this.onRetry,
    this.onSolveCloudflare,
    this.cloudflareUnsupported = false,
    this.offline = false,
    this.isMetadataProvider = false,
    this.rateLimitedSeconds,
  });

  final String sourceName;
  final VoidCallback onRetry;

  /// See [HomeLoadedEmptyView.isMetadataProvider].
  final bool isMetadataProvider;

  /// See [HomeLoadedEmptyView.rateLimitedSeconds].
  final int? rateLimitedSeconds;

  /// The request never left the device. Says so instead of blaming the source
  /// — telling someone in a tunnel that their extension is down is how people
  /// end up reinstalling working extensions.
  final bool offline;

  /// When set, this is a Cloudflare block (not a generic outage): show a shield
  /// + a primary "Solve Cloudflare" action that opens the visible solve WebView.
  final Future<void> Function()? onSolveCloudflare;
  final bool cloudflareUnsupported;

  static const Color _cloudflareOrange = Color(0xFFF48120);

  @override
  Widget build(BuildContext context) {
    final isCloudflare = onSolveCloudflare != null || cloudflareUnsupported;
    return _ScrollableCenter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(36, 40, 36, 56),
        child: Column(
          mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              color: isCloudflare
                  ? _cloudflareOrange.withValues(alpha: 0.14)
                  : AppColors.surface,
              shape: BoxShape.circle,
            ),
            child: Icon(
              isCloudflare
                  ? Icons.shield_rounded
                  : offline
                  ? Icons.wifi_off_rounded
                  : Icons.cloud_off_rounded,
              size: 40,
              color: isCloudflare ? _cloudflareOrange : AppColors.textTertiary,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            isCloudflare
                ? '$sourceName is protected by Cloudflare'
                : offline
                ? context.l10n.offlineTitle
                : rateLimitedSeconds != null
                ? context.l10n.providerNeedsBreather(sourceName)
                : isMetadataProvider
                ? context.l10n.providerHavingAMoment(sourceName)
                : context.l10n.sourceNotAnswering(sourceName),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            isCloudflare
                ? cloudflareUnsupported
                      ? 'Cloudflare verification for Mangayomi sources is not '
                            'available on iOS yet. Unprotected sources still work.'
                      : 'Complete the Cloudflare check once and this source will '
                            'load normally from then on.'
                : offline
                ? "Nothing could reach the network. Check your connection "
                      "and try again — $sourceName is probably fine."
                : rateLimitedSeconds != null
                ? context.l10n.providerNeedsBreatherBody(rateLimitedSeconds!)
                : isMetadataProvider
                ? context.l10n.providerHavingAMomentBody
                : context.l10n.sourceNotAnsweringBody,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 14,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 24),
          if (isCloudflare) ...[
            if (!cloudflareUnsupported) ...[
              ElevatedButton.icon(
                onPressed: () => onSolveCloudflare!(),
                icon: const Icon(Icons.shield_rounded, size: 20),
                label: Text(context.l10n.solveCloudflare),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _cloudflareOrange,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 30,
                    vertical: 13,
                  ),
                  textStyle: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(26),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              TextButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(context.l10n.retry),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.textSecondary,
                ),
              ),
            ],
          ] else
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 20),
              label: Text(context.l10n.retry),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(
                  horizontal: 30,
                  vertical: 13,
                ),
                textStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(26),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The reader `_resumeReading` pushes for a resumed
/// [ReadEntry]: [MangaReaderScreen] for [ProviderType.manga], otherwise
/// [NovelReaderScreen] (novel, and [ReadEntry.type]'s legacy-row default).
/// Pulled out as a plain top-level function so the routing decision is
/// testable without pumping the whole [HomeScreen] (whose initState makes a
/// real update-check network call and opens announcement Hive
/// boxes).
Widget readerFor(ReadEntry e, Episode chapter) {
  if (e.type == ProviderType.manga) {
    return MangaReaderScreen(
      sourceId: e.sourceId,
      showId: ShowId(e.showId),
      showUrl: ShowUrl(e.detailUrl),
      showTitle: e.title,
      cover: e.cover,
      chapters: [chapter],
      startIndex: 0,
      resolveChapters: true,
    );
  }
  return NovelReaderScreen(
    sourceId: e.sourceId,
    showId: ShowId(e.showId),
    showUrl: ShowUrl(e.detailUrl),
    showTitle: e.title,
    cover: e.cover,
    chapters: [chapter],
    startIndex: 0,
    resolveChapters: true,
  );
}
