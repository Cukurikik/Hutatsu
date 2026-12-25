import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hive/hive.dart';

import '../../core/app_config.dart';
import '../../core/state/active_source_cubit.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_focusable.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';

/// Bounded like the phone screen: a broken local-storage write must
/// never trap the user on this page (Emuly 21 Dec Skip hang).
Future<void> _markOnboarded() async {
  // Whitelist like the phone screen: only a box already open as
  // dynamic/Object?/Object is written; foreign/closed untouched.
  // Still bounded so broken storage cannot trap the user.
  if (!Hive.isBoxOpen(ActiveSourceCubit.boxName)) return;
  for (final open in <Future<void> Function(String, Object) Function()>[
    () => Hive.box<dynamic>(ActiveSourceCubit.boxName).put,
    () => Hive.box<Object?>(ActiveSourceCubit.boxName).put,
    () => Hive.box<Object>(ActiveSourceCubit.boxName).put,
  ]) {
    try {
      await open()('onboarded', true).timeout(const Duration(seconds: 2));
      return;
    } catch (_) {}
  }
}

/// TV-adapted first-run onboarding. Same no-install, "add your own sources"
/// copy as the phone [OnboardingScreen] — only the interaction model changes:
/// every action button is a [TvFocusable] so the D-pad reaches it and OK
/// activates it.
class OnboardingScreenTv extends StatefulWidget {
  const OnboardingScreenTv({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<OnboardingScreenTv> createState() => _OnboardingScreenTvState();
}

class _OnboardingScreenTvState extends State<OnboardingScreenTv> {
  bool _finishing = false;

  /// Marks onboarding done, hands off to the app, then opens Providers so the
  /// user lands right where they add a repository. No network call, no
  /// install — the app just navigates. A failed or hung flag write
  /// never traps the user here.
  void _persistInBackground() {
    // Never gates leaving: a hung/failed flag write only means
    // onboarding replays once next launch.
    unawaited(_markOnboarded().catchError((Object _) {}));
  }

  void _addSourcesNow() {
    if (_finishing) return;
    _finishing = true;
    _persistInBackground();
    widget.onDone();
    Navigator.of(
      context,
    ).pushProvidersHub<void>();
  }

  void _later() {
    if (_finishing) return;
    _finishing = true;
    _persistInBackground();
    widget.onDone();
  }

  Widget _bullet(IconData icon, String label) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      children: [
        Icon(icon, color: AppColors.accent, size: 20),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            label,
            style: AppText.body.copyWith(color: AppColors.textPrimary),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Center(
          child: SizedBox(
            width: 560,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const Spacer(flex: 2),
                Text(
                  context.l10n.welcomeToApp(kAppName),
                  style: AppText.title,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 10),
                Text(
                  context.l10n.onboardingTvSubtitle(kAppName),
                  style: AppText.body.copyWith(color: AppColors.textSecondary),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 26),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _bullet(Icons.explore_outlined, context.l10n.openProviders),
                    _bullet(
                      Icons.category_outlined,
                      context.l10n.onboardingBuiltInReady,
                    ),
                    _bullet(
                      Icons.link_rounded,
                      context.l10n.onboardingAddMoreAnytime,
                    ),
                    _bullet(
                      Icons.download_outlined,
                      context.l10n.onboardingManageProviders,
                    ),
                  ],
                ),
                const Spacer(flex: 3),
                TvFocusable(
                  autofocus: true,
                  onTap: _addSourcesNow,
                  // ExcludeFocus: a Flutter button is focusable in its own
                  // right, so without this the D-pad stops on the inner button
                  // as well as the TvFocusable around it — down from here would
                  // land on itself instead of the next action. Every other TV
                  // screen wraps a plain Container for the same reason.
                  child: ExcludeFocus(
                    child: SizedBox(
                      width: double.infinity,
                      height: 56,
                      child: FilledButton(
                        onPressed: _addSourcesNow,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.accent,
                          foregroundColor: AppColors.textPrimary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: Text(
                          context.l10n.addSourcesNow,
                          style: AppText.button.copyWith(color: AppColors.textPrimary),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TvFocusable(
                  autofocus: false,
                  onTap: _later,
                  child: ExcludeFocus(
                    child: SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: TextButton(
                        onPressed: _later,
                        child: Text(
                          context.l10n.illDoItLater,
                          style: AppText.caption.copyWith(
                            color: AppColors.textTertiary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 40),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
