import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:hutatsu/core/theme/app_colors.dart';
import 'package:hutatsu/features/onboarding/hutatsu_splash.dart';
import 'package:hutatsu/l10n/l10n.dart';

import 'boot_progress.dart';

/// Minimal pre-boot shell: the first thing the user sees, shown by an early
/// [runApp] in `bootHutatsu()` while the real boot stages still run.
///
/// [HutatsuApp] and its [MaterialApp] are untouched — this shell only covers
/// the window before them, then it is replaced by `runApp(HutatsuApp(...))`.
class BootSplashApp extends StatelessWidget {
  const BootSplashApp({
    super.key,
    required this.progress,
    required this.onRetry,
    required this.onContinue,
    this.dismissed = const <BootStage>{},
  });

  final BootProgressController progress;
  final ValueChanged<BootStage> onRetry;
  final ValueChanged<BootStage> onContinue;

  /// Stages a gate already decided (Continued, or retries ran out). Their
  /// failure blocks stay hidden, so a tap on one cannot be consumed as the
  /// decision for the stage a later gate is asking about.
  final Set<BootStage> dismissed;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: ThemeData.dark(useMaterial3: true),
      debugShowCheckedModeBanner: false,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: BootSplashScreen(
        progress: progress,
        onRetry: onRetry,
        onContinue: onContinue,
        dismissed: dismissed,
      ),
    );
  }
}

/// Splash bound to a [BootProgressController]: artwork, a progress bar with
/// a numeric percent, and the name of the stage actually running — plus, when
/// a stage fails, one Retry button (re-runs only that stage) and a Continue
/// button (boots with the existing fallback).
///
/// Progress shown here is real: the bar moves only when a stage completes.
/// The artwork has its own short entrance (fade-in on mount) so the screen
/// is never blank while the first stage is still running; the bar, percent,
/// and stage label carry the honest progress.
class BootSplashScreen extends StatelessWidget {
  const BootSplashScreen({
    super.key,
    required this.progress,
    required this.onRetry,
    required this.onContinue,
    this.dismissed = const <BootStage>{},
  });

  final BootProgressController progress;
  final ValueChanged<BootStage> onRetry;
  final ValueChanged<BootStage> onContinue;
  final Set<BootStage> dismissed;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return ValueListenableBuilder<BootProgress>(
              valueListenable: progress,
              builder: (context, state, _) {
                // The failure block (Retry/Continue) must stay
                // reachable on short surfaces — TV 960x540 logical,
                // foldable cover, font 200% — because boot never
                // auto-continues: a clipped Continue button is a
                // stuck boot. Cap the artwork by height as well as
                // width, and let the body scroll when even that is
                // not enough. When height is not the binding
                // constraint (the common case) the artwork size and
                // centred layout are exactly as before.
                return SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints:
                        BoxConstraints(minHeight: constraints.maxHeight),
                    child: Center(
                      child: _BootSplashBody(
                        progress: state,
                        reduceMotion: reduceMotion,
                        size: math.min(
                          math.min(constraints.maxWidth * 0.62, 320),
                          constraints.maxHeight * 0.45,
                        ),
                        onRetry: onRetry,
                        onContinue: onContinue,
                        dismissed: dismissed,
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _BootSplashBody extends StatelessWidget {
  const _BootSplashBody({
    required this.progress,
    required this.reduceMotion,
    required this.size,
    required this.onRetry,
    required this.onContinue,
    required this.dismissed,
  });

  final BootProgress progress;
  final bool reduceMotion;
  final double size;
  final ValueChanged<BootStage> onRetry;
  final ValueChanged<BootStage> onContinue;
  final Set<BootStage> dismissed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final failedStage = progress.firstFailedStageExcluding(dismissed);
    final label = _stageLabel(l10n, progress, dismissed);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Artwork entrance: fades in once on mount. HutatsuSplash's
          // fade segment saturates at 0.55, so the artwork is fully
          // visible once the entrance finishes, whatever the real
          // fraction is -- the entrance floor is not progress. The bar,
          // percent, and stage label carry the honest progress.
          // Reduced motion: the finished artwork appears at once.
          TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0.0, end: 1.0),
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 700),
            curve: Curves.easeOut,
            builder: (context, entrance, _) {
              // Real progress smooths toward its new value instead of
              // jumping; the artwork never shows more than the real
              // fraction once the entrance is done.
              // Bar/percent use the real fraction directly: a tween
              // restarting at 0 on every rebuild made progress run
              // backwards to 0% mid-boot (owner log 2:02, "Penyimpanan
              // lokal"). Only the artwork keeps its entrance fade.
              return Builder(
                builder: (context) {
                  final animatedFraction = progress.fraction;
                  final artworkProgress = math.max(
                    animatedFraction,
                    entrance * 0.55,
                  );
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      HutatsuSplash(progress: artworkProgress, size: size),
                      const SizedBox(height: 28),
                      _ProgressBar(fraction: animatedFraction),
                      const SizedBox(height: 10),
                      // One small status line under the logo from the
                      // first frame (owner vc23956): stage + percent,
                      // e.g. "Penyimpanan lokal · 67%". Separate Text
                      // widgets keep the percent/label findable; the
                      // line is never inside the artwork fade.
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: _StageLabel(
                              label: label,
                              reduceMotion: reduceMotion,
                            ),
                          ),
                          Text(
                            ' · ',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: AppColors.textSecondary),
                          ),
                          Text(
                            '${(animatedFraction * 100).round()}%',
                            key: const Key('boot-progress-percent'),
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: AppColors.textPrimary),
                          ),
                        ],
                      ),
                      if (failedStage != null) ...[
                        const SizedBox(height: 16),
                        _FailureBlock(
                          failedStage: failedStage,
                          retriesLeft: progress.retriesLeft(failedStage),
                          isRetrying: progress.current == failedStage,
                          onRetry: onRetry,
                          onContinue: onContinue,
                        ),
                      ],
                    ],
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Human-readable label for a stage, localized (English fallback elsewhere).
String bootStageName(AppLocalizations l10n, BootStage stage) {
  return switch (stage) {
    BootStage.firebase => l10n.bootStageFirebase,
    BootStage.appleTv => l10n.bootStageAppleTv,
    BootStage.offlineProbe => l10n.bootStageOfflineProbe,
    BootStage.mediaKit => l10n.bootStageMediaKit,
    BootStage.hiveSplashBox => l10n.bootStageHive,
    BootStage.supabase => l10n.bootStageSupabase,
  };
}

String _stageLabel(
  AppLocalizations l10n,
  BootProgress progress,
  Set<BootStage> dismissed,
) {
  // The failure block below already states "Tidak dapat memulai X"
  // with Retry/Continue; repeating it as the stage label showed the
  // same sentence twice on the owner's phone (27 Dec). The label
  // keeps naming the stage actually running / last completed.
  final current = progress.current;
  if (current != null) return bootStageName(l10n, current);
  final last = progress.lastCompletedStage;
  if (last != null) return bootStageName(l10n, last);
  return l10n.bootStageStarting;
}

/// The stage label cross-fades when the stage changes, and is a live region
/// so screen readers announce it. Status is never carried by color alone:
/// the label text + percent always say where boot is.
class _StageLabel extends StatelessWidget {
  const _StageLabel({required this.label, required this.reduceMotion});

  final String label;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: AnimatedSwitcher(
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 300),
        transitionBuilder: (child, animation) =>
            FadeTransition(opacity: animation, child: child),
        child: Text(
          label,
          key: ValueKey<String>(label),
          textAlign: TextAlign.center,
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: AppColors.textPrimary),
        ),
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.fraction});

  final double fraction;

  @override
  Widget build(BuildContext context) {
    // LinearProgressIndicator carries its own progress semantics; the
    // percent text next to it states the same value in words.
    return SizedBox(
      key: const Key('boot-progress-bar'),
      height: 6,
      child: LinearProgressIndicator(
        value: fraction,
        minHeight: 6,
        borderRadius: BorderRadius.circular(3),
        backgroundColor: AppColors.hairline,
        valueColor: AlwaysStoppedAnimation<Color>(AppColors.accent),
      ),
    );
  }
}

class _FailureBlock extends StatelessWidget {
  const _FailureBlock({
    required this.failedStage,
    required this.retriesLeft,
    required this.isRetrying,
    required this.onRetry,
    required this.onContinue,
  });

  final BootStage failedStage;
  final int retriesLeft;

  /// True while the gate is re-running this stage: both buttons stay
  /// disabled so a second tap cannot be stashed and silently spend
  /// another retry.
  final bool isRetrying;

  /// Called with the stage whose block is showing, so the gate can tell a
  /// tap for this stage apart from a tap for a dismissed one.
  final ValueChanged<BootStage> onRetry;
  final ValueChanged<BootStage> onContinue;

  /// Failure icon per stage: a cloud for the cloud stages, a TV for
  /// Apple TV detection, a play glyph for the media player, storage for
  /// local Hive. A cloud icon on a local failure would blame the network.
  static IconData _failureIcon(BootStage stage) {
    return switch (stage) {
      BootStage.firebase ||
      BootStage.offlineProbe ||
      BootStage.supabase => Icons.cloud_off_rounded,
      BootStage.appleTv => Icons.tv_off_rounded,
      BootStage.mediaKit => Icons.play_disabled_rounded,
      BootStage.hiveSplashBox => Icons.storage_rounded,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    const buttonStyle = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(0, 48)),
    );
    // Brand accent for the primary (retry) action, matching the bar.
    final retryStyle = buttonStyle.copyWith(
      backgroundColor: WidgetStatePropertyAll(AppColors.accent),
      foregroundColor: const WidgetStatePropertyAll(AppColors.textPrimary),
    );
    // Only Supabase retries in the background (the 15x15s auto-retry);
    // the other stages have no background retry, so their note must not
    // promise one.
    final fallbackNote = failedStage == BootStage.supabase
        ? l10n.bootFallbackNote(bootStageName(l10n, failedStage))
        : l10n.bootFallbackNoteGeneric(bootStageName(l10n, failedStage));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _failureIcon(failedStage),
              size: 20,
              color: AppColors.textPrimary,
              semanticLabel: l10n.bootStageFailed(
                bootStageName(l10n, failedStage),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                l10n.bootStageFailed(bootStageName(l10n, failedStage)),
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: AppColors.textPrimary),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (retriesLeft > 0)
          FilledButton(
            key: const Key('boot-retry-button'),
            style: retryStyle,
            onPressed: isRetrying ? null : () => onRetry(failedStage),
            child: Text(l10n.bootRetryWithCount(retriesLeft)),
          )
        else
          Text(
            fallbackNote,
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AppColors.textPrimary),
          ),
        const SizedBox(height: 12),
        OutlinedButton(
          key: const Key('boot-continue-button'),
          style: buttonStyle,
          onPressed: isRetrying ? null : () => onContinue(failedStage),
          child: Text(l10n.bootContinue),
        ),
      ],
    );
  }
}
