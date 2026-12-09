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
  });

  final BootProgressController progress;
  final VoidCallback onRetry;
  final VoidCallback onContinue;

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
  });

  final BootProgressController progress;
  final VoidCallback onRetry;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Center(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return ValueListenableBuilder<BootProgress>(
                valueListenable: progress,
                builder: (context, state, _) {
                  return _BootSplashBody(
                    progress: state,
                    reduceMotion: reduceMotion,
                    size: math.min(constraints.maxWidth * 0.62, 320),
                    onRetry: onRetry,
                    onContinue: onContinue,
                  );
                },
              );
            },
          ),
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
  });

  final BootProgress progress;
  final bool reduceMotion;
  final double size;
  final VoidCallback onRetry;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final failedStage = progress.firstFailedStage;
    final label = _stageLabel(l10n, progress);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Artwork entrance: fades in once on mount (0.55 = fully visible
          // in HutatsuSplash's fade segment), then follows real progress.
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
              return TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0.0, end: progress.fraction),
                duration: reduceMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 450),
                curve: Curves.easeOutCubic,
                builder: (context, animatedFraction, _) {
                  final artworkProgress = math.max(
                    animatedFraction,
                    entrance * 0.55,
                  );
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      HutatsuSplash(progress: artworkProgress, size: size),
                      const SizedBox(height: 32),
                      _ProgressBar(
                        fraction: animatedFraction,
                        reduceMotion: reduceMotion,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '${(animatedFraction * 100).round()}%',
                        key: const Key('boot-progress-percent'),
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _StageLabel(label: label, reduceMotion: reduceMotion),
                      if (failedStage != null) ...[
                        const SizedBox(height: 16),
                        _FailureBlock(
                          failedStage: failedStage,
                          retriesLeft: progress.retriesLeft(failedStage),
                          reduceMotion: reduceMotion,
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

String _stageLabel(AppLocalizations l10n, BootProgress progress) {
  final failed = progress.firstFailedStage;
  if (failed != null) {
    return l10n.bootStageFailed(bootStageName(l10n, failed));
  }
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
          ).textTheme.bodyMedium?.copyWith(color: AppColors.textPrimary),
        ),
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.fraction, required this.reduceMotion});

  final double fraction;
  final bool reduceMotion;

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
    required this.reduceMotion,
    required this.onRetry,
    required this.onContinue,
  });

  final BootStage failedStage;
  final int retriesLeft;
  final bool reduceMotion;
  final VoidCallback onRetry;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    const buttonStyle = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(0, 48)),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_rounded,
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
            style: buttonStyle,
            onPressed: onRetry,
            child: Text(l10n.bootRetryWithCount(retriesLeft)),
          )
        else
          Text(
            l10n.bootFallbackNote(bootStageName(l10n, failedStage)),
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AppColors.textPrimary),
          ),
        const SizedBox(height: 12),
        OutlinedButton(
          key: const Key('boot-continue-button'),
          style: buttonStyle,
          onPressed: onContinue,
          child: Text(l10n.bootContinue),
        ),
      ],
    );
  }
}
