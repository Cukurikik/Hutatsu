import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';

/// One-time feedback while a changed auth connection is checked at launch.
enum AuthConnectionPhase { idle, preparing, ready, failed }

class AuthConnectionScreen extends StatelessWidget {
  const AuthConnectionScreen({
    super.key,
    required this.phase,
    this.onContinue,
    this.showContinue = false,
  });
  final AuthConnectionPhase phase;
  final VoidCallback? onContinue;

  /// Forces the Continue escape hatch visible in a phase that normally
  /// resolves on its own (a `preparing` check that outlived its grace
  /// period). `ready`/`failed` always offer it.
  final bool showContinue;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final ready = phase == AuthConnectionPhase.ready;
    final failed = phase == AuthConnectionPhase.failed;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  label: ready
                      ? context.l10n.authConnectionReady
                      : context.l10n.authCheckingConnection,
                  child: SizedBox(
                    width: 80,
                    height: 80,
                    child: ready || failed
                        ? TweenAnimationBuilder<double>(
                            tween: Tween(begin: ready ? 0.8 : 1, end: 1),
                            duration: MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 300),
                            builder: (_, scale, child) =>
                                Transform.scale(scale: scale, child: child),
                            child: Icon(
                              ready
                                  ? Icons.check_circle_rounded
                                  : Icons.cloud_off_rounded,
                              size: 64,
                              color: colors.primary,
                            ),
                          )
                        : const Padding(
                            padding: EdgeInsets.all(16),
                            child: CircularProgressIndicator(strokeWidth: 3),
                          ),
                  ),
                ),
                const SizedBox(height: 24),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    ready
                        ? context.l10n.authAllSetWelcomeBack
                        : failed
                        ? context.l10n.authCouldntFinishConnecting
                        : context.l10n.authGettingThingsReady,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  failed
                      ? context.l10n.authSavedDataStillHere
                      : context.l10n.authAccountListsStay,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                if ((failed || ready || showContinue) &&
                    onContinue != null) ...[
                  const SizedBox(height: 24),
                  FilledButton(
                    autofocus: true,
                    onPressed: onContinue,
                    child: Text(context.l10n.continueLabel),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class AuthConnectionOverlay extends StatefulWidget {
  const AuthConnectionOverlay({
    super.key,
    required this.phase,
    required this.child,
  });
  final ValueNotifier<AuthConnectionPhase> phase;
  final Widget child;

  @override
  State<AuthConnectionOverlay> createState() => _AuthConnectionOverlayState();
}

class _AuthConnectionOverlayState extends State<AuthConnectionOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _confirmation;

  /// How long `preparing` may hold the whole app (focus excluded,
  /// child untappable) before the user gets a Continue escape hatch.
  /// The connection check itself is bounded well under this; anything
  /// longer means boot is waiting on something else — possibly a boot
  /// gate tap that this overlay is covering, which would deadlock:
  /// `preparing` only resolves when boot completes, and boot cannot
  /// complete until the covered gate is tapped (audit R8). Continuing
  /// dismisses only the overlay; boot and the local library proceed.
  static const Duration preparingGrace = Duration(seconds: 6);

  /// `ready` normally dismisses when the confirmation animation
  /// completes, but a muted ticker (backgrounded/offstage) can stall
  /// that forever with no button to escape. This timer is the floor.
  static const Duration readyFallback = Duration(milliseconds: 2500);

  Timer? _escapeTimer;
  final ValueNotifier<bool> _escapeVisible = ValueNotifier<bool>(false);
  Listenable get _overlayListenable =>
      Listenable.merge([widget.phase, _escapeVisible]);

  @override
  void initState() {
    super.initState();
    _confirmation =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 650),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed &&
              widget.phase.value == AuthConnectionPhase.ready) {
            widget.phase.value = AuthConnectionPhase.idle;
          }
        });
    widget.phase.addListener(_update);
    _update();
  }

  void _update() {
    _escapeTimer?.cancel();
    _escapeTimer = null;
    switch (widget.phase.value) {
      case AuthConnectionPhase.ready:
        _confirmation.forward(from: 0);
        _escapeTimer = Timer(readyFallback, () {
          if (mounted &&
              widget.phase.value == AuthConnectionPhase.ready) {
            widget.phase.value = AuthConnectionPhase.idle;
          }
        });
      case AuthConnectionPhase.preparing:
        if (!_escapeVisible.value) {
          _escapeTimer = Timer(preparingGrace, () {
            if (mounted &&
                widget.phase.value == AuthConnectionPhase.preparing) {
              _escapeVisible.value = true;
            }
          });
        }
      case AuthConnectionPhase.idle:
      case AuthConnectionPhase.failed:
        if (_escapeVisible.value) {
          // A later migration check starts with a fresh grace period.
          _escapeVisible.value = false;
        }
    }
  }

  @override
  void dispose() {
    _escapeTimer?.cancel();
    _escapeVisible.dispose();
    widget.phase.removeListener(_update);
    _confirmation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _overlayListenable,
        builder: (context, _) {
          final phase = widget.phase.value;
          return Stack(
          children: [
            ExcludeFocus(
              excluding: phase != AuthConnectionPhase.idle,
              child: ExcludeSemantics(
                excluding: phase != AuthConnectionPhase.idle,
                child: widget.child,
              ),
            ),
            if (phase != AuthConnectionPhase.idle)
              Positioned.fill(
                child: AuthConnectionScreen(
                  phase: phase,
                  showContinue: _escapeVisible.value,
                  onContinue: () =>
                      widget.phase.value = AuthConnectionPhase.idle,
                ),
              ),
          ],
          );
        },
      );
}
