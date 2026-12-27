import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/ui/motion_transition.dart';
import '../../core/ui/splash_style.dart';
import 'hutatsu_splash.dart';
import 'package:hive/hive.dart';

import '../../core/app_mode.dart';
import '../../core/di/injector.dart';
import '../../core/state/active_source_cubit.dart';
import '../../core/theme/app_colors.dart';
import '../../l10n/l10n.dart';
import '../auth/auth_cubit.dart';
import 'onboarding_pages.dart';
import 'personal_setup_page.dart';
import 'onboarding_screen_tv.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';

/// First-run flag, stored in the shared 'app_prefs' Hive box (opened during
/// [initDependencies]). True once the user has completed onboarding.
/// Siklus231: app_prefs bisa terbuka dynamic/Object?/Object jalur lain
/// atau tipe asing (String/int); Hive.box polos throw saat boot/shell.
/// Whitelist tiga tipe sah; asing/tertutup fail-closed inert zero-write,
/// box asing utuh tanpa reopen.
class _OnboardedBox {
  _OnboardedBox(this.get, this.put);
  static _OnboardedBox of<E>(Box<E> box) => _OnboardedBox(
        (key) => box.get(key as E),
        (key, value) => box.put(key as E, value as E),
      );
  final Object? Function(String key) get;
  final Future<void> Function(String key, Object? value) put;
}

_OnboardedBox? _onboardedBox() {
  if (!Hive.isBoxOpen(ActiveSourceCubit.boxName)) return null;
  for (final open in <_OnboardedBox Function()>[
    () => _OnboardedBox.of(Hive.box<dynamic>(ActiveSourceCubit.boxName)),
    () => _OnboardedBox.of(Hive.box<Object?>(ActiveSourceCubit.boxName)),
    () => _OnboardedBox.of(Hive.box<Object>(ActiveSourceCubit.boxName)),
  ]) {
    try {
      return open();
    } on HiveError {
      continue;
    }
  }
  return null;
}

bool isOnboarded() {
  // R3: a pref stored under the wrong type is "not onboarded", not a
  // boot crash from a cast in _run / shell build.
  final value = _onboardedBox()?.get('onboarded');
  return value is bool && value;
}

/// Bound on the background done-flag write. Emuly 21 Dec: with
/// local storage broken, the unbounded Hive put behind Skip never
/// completed and the app never reached Home.
/// The write may still land after the timeout; worst case the flag
/// is missing next launch and fresh-install auto-complete runs
/// again, which is harmless now that it asks nothing.
const Duration kOnboardingPersistTimeout = Duration(seconds: 2);

Future<void> _markOnboarded() async {
  // Siklus236: only a box already open as dynamic/Object?/Object
  // is written (whitelist, same as the isOnboarded read side);
  // a foreign-typed or closed box is left untouched instead of
  // throwing into _complete. Still bounded so broken storage
  // cannot trap Skip.
  if (!Hive.isBoxOpen(ActiveSourceCubit.boxName)) return;
  for (final open in <Future<void> Function(String, Object) Function()>[
    () => Hive.box<dynamic>(ActiveSourceCubit.boxName).put,
    () => Hive.box<Object?>(ActiveSourceCubit.boxName).put,
    () => Hive.box<Object>(ActiveSourceCubit.boxName).put,
  ]) {
    try {
      await open()('onboarded', true).timeout(kOnboardingPersistTimeout);
      return;
    } catch (_) {}
  }
}

@visibleForTesting
Future<void> markOnboardedForTest() => _markOnboarded();

// ─────────────────────────────────────────────────────────────────────────────
// Splash — shown while initDependencies() runs.
// ─────────────────────────────────────────────────────────────────────────────

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..forward();

  // Glow eases in; the wordmark fades in and "draws" left→right (wipe reveal)
  // while settling up to full scale; the loader appears last.
  late final Animation<double> _glow = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.0, 0.55, curve: Curves.easeOut),
  );
  late final Animation<double> _fade = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.12, 0.5, curve: Curves.easeOut),
  );
  late final Animation<double> _reveal = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.12, 1.0, curve: Curves.easeOutCubic),
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// Read once, at the start of the animation — the picker writes the box, and
  /// re-reading mid-build would let a change take effect halfway through a run.
  late final bool _hutatsuMark = SplashStyle.selectedId == SplashStyle.hutatsuId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          // The mark being cut in, driven by the same controller — one ticker
          // either way, so picking it costs nothing the wordmark did not.
          // Reduced motion: show the finished mark at once, no animation.
          // Small status line under the logo, visible from the first
          // frame (owner vc23956): this second splash used to be logo
          // only — a black/empty beat after the boot splash. It is
          // outside every fade so it never waits for the entrance.
          final status = Text(
            context.l10n.bootStageStarting,
            key: const Key('splash-status'),
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
          );
          if (_hutatsuMark) {
            final reduceMotion = MediaQuery.disableAnimationsOf(context);
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LayoutBuilder(
                    builder: (context, box) => HutatsuSplash(
                      // Floor at the fade's saturation point: the mark
                      // is visible on frame one, never a blank screen.
                      progress: reduceMotion ? 1.0 : 0.55 + 0.45 * _c.value,
                      size: math.min(box.maxWidth * 0.62, 320),
                    ),
                  ),
                  const SizedBox(height: 16),
                  status,
                ],
              ),
            );
          }
          final r = _reveal.value;
          return Stack(
            children: [
              // Soft coral glow behind the wordmark — echoes the logo's circle.
              Center(
                child: Opacity(
                  opacity: _glow.value,
                  child: Container(
                    width: 460,
                    height: 460,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          AppColors.accent.withValues(alpha: 0.18),
                          AppColors.accent.withValues(alpha: 0.05),
                          Colors.transparent,
                        ],
                        stops: const [0.0, 0.45, 1.0],
                      ),
                    ),
                  ),
                ),
              ),
              // Wordmark — wipe reveal (left→right) + fade + slight scale settle.
              Center(
                child: FractionallySizedBox(
                  widthFactor: 0.62,
                  child: Opacity(
                    opacity: _fade.value,
                    child: Transform.scale(
                      scale: 0.94 + 0.06 * r,
                      child: ShaderMask(
                        blendMode: BlendMode.dstIn,
                        shaderCallback: (rect) => LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: const [
                            AppColors.textPrimary,
                            AppColors.textPrimary,
                            Colors.transparent,
                          ],
                          stops: [
                            0.0,
                            (r - 0.07).clamp(0.0, 1.0),
                            r.clamp(0.0001, 1.0),
                          ],
                        ).createShader(rect),
                        child: Image.asset(
                          'assets/icon/wordmark.png',
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Align(alignment: const Alignment(0, 0.35), child: status),
            ],
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Onboarding — first launch asks nothing: a fresh install hands off
// straight to the app as a guest (zero input, content first; login is
// optional later from Home/Settings). The full account + personal
// setup flow below only runs on replay from Settings -> How it works.
// Nothing here downloads or installs anything.
// ─────────────────────────────────────────────────────────────────────────────

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.onDone,
    this.replay = false,
  });

  /// Called once setup completes — the boot gate then shows the profile
  /// picker and the app.
  final VoidCallback onDone;

  /// Opened from Settings → How it works: runs the account + personal
  /// setup screens. False (fresh install) never shows them: the screen
  /// marks onboarding done and hands off immediately, so first launch
  /// lands on Home content with no login wall and no input.
  final bool replay;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

enum _OnbStep { intro, account, personal }

class _OnboardingScreenState extends State<OnboardingScreen> {
  _OnbStep _step = _OnbStep.intro;
  bool get _introDone => _step != _OnbStep.intro;
  bool _finished = false;
  Timer? _introTimer;
  List<String> _posters = const [];

  /// The account screen only appears when sign-in exists and nobody is signed
  /// in already (or when replaying from Settings).
  bool get _needsAccount =>
      sl.isRegistered<AuthCubit>() &&
      (widget.replay || !sl<AuthCubit>().state.isLoggedIn);

  /// D3 personal setup (genres + tracker import) runs whenever the
  /// real auth stack exists — signed in, guest, or replaying from
  /// Settings. Without an AuthCubit there is no identity to save
  /// personal data under, so the flow hands off exactly as before.
  bool get _needsPersonal => sl.isRegistered<AuthCubit>();

  @override
  void initState() {
    super.initState();
    if (!widget.replay) {
      // Fresh install: guest straight to Home. No account page, no
      // personal setup, no input — login stays optional afterwards.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _complete();
      });
      return;
    }
    unawaited(
      fetchOnboardingPosters().then((p) {
        if (mounted && p.isNotEmpty) setState(() => _posters = p);
      }),
    );
    // A short logo moment, then the account screen (or straight on when
    // there's nothing to ask).
    _introTimer = Timer(const Duration(milliseconds: 1500), () {
      if (!mounted) return;
      if (_needsAccount) {
        setState(() => _step = _OnbStep.account);
      } else if (_needsPersonal) {
        setState(() => _step = _OnbStep.personal);
      } else {
        _complete();
      }
    });
  }

  @override
  void dispose() {
    _introTimer?.cancel();
    super.dispose();
  }

  /// Marks onboarding done and hands over. Runs once, however it's reached
  /// (fresh-install auto-complete, guest button, sign-in or sign-up).
  /// The flag write runs in the background and never gates the
  /// hand-off: Emuly 21 Dec, awaiting a Hive write with local storage
  /// broken kept Home from ever appearing. Worst case the flag is
  /// missing next launch and fresh-install auto-complete runs again.
  void _complete() {
    if (_finished) return;
    _finished = true;
    unawaited(
      _markOnboarded().catchError((Object e) {
        ErrorReporting.debug(
          'could not save the done flag: $e',
          context: 'onboarding',
        );
      }),
    );
    if (mounted) widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.replay) {
      // One brand frame while _complete hands off; never the account
      // page and never the TV add-sources page on a fresh install.
      return Scaffold(
        backgroundColor: AppColors.bg,
        body: const OnbBrandPage(active: true),
      );
    }
    if (sl<AppMode>().isTv) return OnboardingScreenTv(onDone: widget.onDone);
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Stack(
        children: [
          Positioned.fill(
            child: OnbPosterWall(posters: _posters, animate: !_introDone),
          ),
          // Dims the wall behind the form. A plain colour overlay, not an
          // Opacity layer, so the huge wall isn't rendered off-screen.
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 450),
                color: AppColors.bg.withValues(alpha: _introDone ? 0.75 : 0.15),
              ),
            ),
          ),
          // Soft edges: posters dissolve into the background all round.
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0, -0.25),
                    radius: 1.0,
                    colors: [
                      Colors.transparent,
                      AppColors.bg.withValues(alpha: 0.55),
                      AppColors.bg.withValues(alpha: 0.95),
                    ],
                    stops: const [0.35, 0.75, 1.0],
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    AppColors.bg.withValues(alpha: 0.2),
                    AppColors.bg.withValues(alpha: 0.78),
                    AppColors.bg,
                  ],
                  stops: const [0, 0.45, 0.78],
                ),
              ),
            ),
          ),
          SafeArea(
            // Intro -> account is a forward step: shared-axis horizontal.
            // MotionSwitcher swaps instantly under reduced-motion or with
            // in-app animations off.
            child: MotionSwitcher(
              duration: const Duration(milliseconds: 450),
              // Fill the screen: the default layout sizes the stack to its
              // child, which pinned the intro to a narrow strip on the left.
              layoutBuilder: (entries) => Stack(
                fit: StackFit.expand,
                children: entries,
              ),
              child: switch (_step) {
                _OnbStep.intro =>
                  const OnbBrandPage(key: ValueKey('intro'), active: true),
                _OnbStep.account => OnbAccountPage(
                  key: const ValueKey('account'),
                  active: true,
                  onNext: () {
                    if (_step == _OnbStep.account) {
                      setState(() => _step = _OnbStep.personal);
                    }
                  },
                ),
                _OnbStep.personal => PersonalSetupPage(
                  key: const ValueKey('personal'),
                  active: true,
                  onNext: _complete,
                ),
              },
            ),
          ),
        ],
      ),
    );
  }
}
