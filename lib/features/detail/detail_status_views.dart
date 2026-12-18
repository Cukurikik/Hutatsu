// Detail loading / Cloudflare-blocked / load-failure views and app spinner.
// Extracted from detail_screen.dart and detail_tabs.dart (god-file split
// round 2); behaviour unchanged.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/di/injector.dart';
import '../../core/mihon/mihon_extension_service.dart';
import '../../core/mangayomi/mangayomi_cloudflare.dart';
import '../home/search_screen.dart';
import 'title_search_popup.dart';
import '../../core/stremio/stremio_ref.dart';
import '../../core/provider/cf_solve_needed.dart';
import '../../core/provider/provider_manager.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import 'cubit/detail_cubit.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Shown instead of the detail body when the title's source needs a
/// Cloudflare challenge solved — the Detail-path counterpart of Home's
/// Cloudflare-blocked state (`_SourceUnavailable` in home_screen.dart), so a
/// title opened from AniList/TMDB (Z Mode) offers the same solve instead of
/// failing silently. Uses the SAME solver Home does and reloads on success.
class DetailCloudflareBlocked extends StatefulWidget {
  const DetailCloudflareBlocked({super.key, required this.url, this.isMangayomi = false});

  final WebUrl url;
  final bool isMangayomi;

  @override
  State<DetailCloudflareBlocked> createState() =>
      _DetailCloudflareBlockedState();
}

class _DetailCloudflareBlockedState extends State<DetailCloudflareBlocked> {
  static const Color _cloudflareOrange = Color(0xFFF48120);

  bool _solving = false;

  Future<void> _solve() async {
    setState(() => _solving = true);
    // A Z Mode candidate flagged by CfSolveNeeded is a JS provider: that
    // runs on Dio, not the Mihon/Aniyomi native bridges, so it needs the
    // matching solve (the cookie has to land in THIS host's own cache, not
    // just the system-wide one MihonExtensionService's solve populates).
    final host = Uri.tryParse(widget.url)?.host ?? '';
    if (widget.isMangayomi) {
      await MangayomiCloudflare.solve(widget.url);
    } else if (CfSolveNeeded.hostFlagged(HostName(host))) {
      await sl<ProviderManager>().solveCloudflareForHost(HostName(host), widget.url);
    } else {
      await MihonExtensionService.solveCloudflare(widget.url);
    }
    if (!mounted) return;
    setState(() => _solving = false);
    context.read<DetailCubit>().load();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(36, 40, 36, 56),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: _cloudflareOrange.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.shield_rounded,
                size: 40,
                color: _cloudflareOrange,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'This source is protected by Cloudflare',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Complete the Cloudflare check once and this title will load '
              'normally from then on.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 14,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _solving ? null : _solve,
              icon: _solving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.shield_rounded, size: 20),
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
              ),
            ),
          ],
        ),
      ),
    );
  }
}

SearchScreen detailTitleSearchScreen({
  required String title,
  required SourceId sourceId,
  required TitleSearchChoice choice,
}) => SearchScreen(
  initialQuery: title,
  forceSources: choice == TitleSearchChoice.searchAll,
  fixedSourceId:
      choice == TitleSearchChoice.search && sourceId == stremioSourceId
      ? stremioSourceId
      : null,
);


///
/// It stays invisible for the first moments and only fades in if the wait is
/// real — a title that loads straight away never flashes a spinner.
class AppSpinner extends StatefulWidget {
  const AppSpinner({super.key});

  @override
  State<AppSpinner> createState() => _AppSpinnerState();
}

class _AppSpinnerState extends State<AppSpinner> {
  /// How long a load may take before it is worth showing anything.
  static const _grace = Duration(milliseconds: 400);

  bool _show = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(_grace, () {
      if (mounted) setState(() => _show = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: _show ? 1 : 0,
    duration: const Duration(milliseconds: 250),
    curve: Curves.easeOut,
    child: SizedBox(
      width: 40,
      height: 40,
      child: CircularProgressIndicator(
        strokeWidth: 3.2,
        color: AppColors.accent,
      ),
    ),
  );
}


/// What a detail page shows until it has loaded: the page colour and one
/// circular loader in the middle of the whole screen.
class DetailLoading extends StatelessWidget {
  const DetailLoading({super.key});

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: AppColors.bg,
    child: const Center(child: AppSpinner()),
  );
}

/// The bar shown when a detail page only half-loaded.
///
/// Named after the service that actually failed, not the app: "couldn't load"
/// on its own reads as Hutatsu being broken, when the usual causes are
/// AniList rate-limiting or a source being down. It sits over the page rather
/// than replacing it — the row you tapped already had a cover and a title, and
/// throwing those away to show an error helps nobody.
///
/// It tells you and gets out of the way. No retry button: the page has two
/// recoveries already — switching source re-runs the fetch, and reopening it
/// starts clean — and a button that mostly cannot help (a rate limit rejects
/// it before it leaves the device) is worse than no button.
class LoadFailureBanner extends StatefulWidget {
  const LoadFailureBanner({super.key, 
    required this.service,
    required this.isMetadataProvider,
    required this.error,
  });

  /// What failed, in the user's terms — "AniList", "Simkl", "AniKoto".
  final String service;

  /// A metadata catalogue rather than an installed source.
  final bool isMetadataProvider;

  final String? error;

  @override
  State<LoadFailureBanner> createState() => _LoadFailureBannerState();
}

class _LoadFailureBannerState extends State<LoadFailureBanner> {
  /// It sits over the scroll view, so it hides the last of the page while it
  /// is up. Long enough to read, short enough not to be in the way.
  static const Duration _visibleFor = Duration(seconds: 4);

  bool _dismissed = false;
  Timer? _hide;

  @override
  void initState() {
    super.initState();
    _armAutoHide();
  }

  @override
  void didUpdateWidget(LoadFailureBanner old) {
    super.didUpdateWidget(old);
    if (old.error != widget.error) _armAutoHide(); // a new failure, shown again
  }

  @override
  void dispose() {
    _hide?.cancel();
    super.dispose();
  }

  void _armAutoHide() {
    _hide?.cancel();
    _dismissed = false;
    _hide = Timer(_visibleFor, () {
      if (mounted) setState(() => _dismissed = true);
    });
  }

  int? get _limitSeconds {
    final e = widget.error;
    return e != null && e.startsWith('rate_limited:')
        ? int.tryParse(e.substring('rate_limited:'.length))
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final secs = _limitSeconds;
    final offline = widget.error == 'offline';
    // Same words Home uses for the same failure — one voice, so the app does
    // not describe an AniList outage two different ways depending on where you
    // happen to be standing.
    final (icon, title, body) = offline
        ? (Icons.wifi_off_rounded, l10n.offlineTitle, l10n.offlineBody)
        : secs != null
        ? (
            Icons.hourglass_bottom_rounded,
            l10n.providerNeedsBreather(widget.service),
            l10n.providerNeedsBreatherBody(secs),
          )
        : (
            Icons.cloud_off_rounded,
            widget.isMetadataProvider
                ? l10n.providerHavingAMoment(widget.service)
                : l10n.sourceNotAnswering(widget.service),
            l10n.showingWhatWeHave,
          );
    return IgnorePointer(
      ignoring: _dismissed,
      child: AnimatedOpacity(
        opacity: _dismissed ? 0 : 1,
        duration: const Duration(milliseconds: 220),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.settingsCard,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.hairline),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x66000000),
                    blurRadius: 16,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
                child: Row(
                  // Centred against the whole text block. Top-aligned, the
                  // icon sat level with the title and looked adrift once the
                  // body wrapped to a second line.
                  children: [
                    Icon(icon, size: 20, color: AppColors.accent),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.body.copyWith(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(body, style: AppText.caption),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.dismiss,
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(
                        width: 32,
                        height: 32,
                      ),
                      icon: const Icon(Icons.close_rounded, size: 18),
                      color: AppColors.textTertiary,
                      onPressed: () {
                        _hide?.cancel();
                        setState(() => _dismissed = true);
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
