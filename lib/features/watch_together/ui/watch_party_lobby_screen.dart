// lib/features/watch_together/ui/watch_party_lobby_screen.dart
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/di/injector.dart';
import '../../../core/error/human_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../auth/auth_cubit.dart';
import '../model/room_state.dart';
import '../watch_together_controller.dart';
import 'host_choosing_screen.dart';
import '../../../l10n/l10n.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Create/Join entry screen for Watch Party.
///
/// - Create a party: login-gated; hosts a content-less lobby room then pops
///   (the party bar appears and the user browses normally as host).
/// - Join with a code: login-gated; joins via [WatchTogetherController.join]
///   and routes to the content player (mode `playing`) or
///   [HostChoosingScreen] (mode `lobby`).
class WatchPartyLobbyScreen extends StatefulWidget {
  const WatchPartyLobbyScreen({
    super.key,
    this.actionTimeout = const Duration(seconds: 30),
    this.isLoggedInOverride,
    this.hostOverride,
    this.joinOverride,
    this.inPartyOverride,
  });

  /// Deadline for a create/join round-trip. A hung room service must
  /// not leave _busy (and both buttons) dead forever; seam so tests
  /// prove the timeout path.
  final Duration actionTimeout;

  /// Test seams; null uses the real auth/controller from DI.
  @visibleForTesting
  final bool Function()? isLoggedInOverride;
  @visibleForTesting
  final Future<void> Function(RoomState initial)? hostOverride;
  @visibleForTesting
  final Future<bool> Function(String code)? joinOverride;
  @visibleForTesting
  final bool Function()? inPartyOverride;

  @override
  State<WatchPartyLobbyScreen> createState() => _WatchPartyLobbyScreenState();
}

class _WatchPartyLobbyScreenState extends State<WatchPartyLobbyScreen> {
  // True while a create/join request is in flight — drives the button spinner
  // ("Creating…") and blocks double-taps so the user knows it's working.
  bool _busy = false;

  // ── helpers ──────────────────────────────────────────────────────────────

  bool _isLoggedIn() =>
      widget.isLoggedInOverride?.call() ?? sl<AuthCubit>().state.user != null;

  void _showNotLoggedIn() {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(context.l10n.signInToUseWatchParty)));
  }

  // ── Create ────────────────────────────────────────────────────────────────

  Future<void> _onCreate() async {
    if (_busy) return;
    if (!_isLoggedIn()) {
      _showNotLoggedIn();
      return;
    }

    WatchTogetherController? controller;
    WatchTogetherController ctrl() =>
        controller ??= sl<WatchTogetherController>();
    final messenger = ScaffoldMessenger.of(context);
    if (widget.inPartyOverride?.call() ?? ctrl().room != null) {
      messenger.showSnackBar(
        SnackBar(content: Text(context.l10n.youReAlreadyInAParty)),
      );
      return;
    }

    final nav = Navigator.of(context);
    final l10n = context.l10n;
    setState(() => _busy = true);
    try {
      await (widget.hostOverride ?? ctrl().host)(
        const RoomState(
          code: '',
          hostId: HostId(''),
          hostName: '',
          hostAvatar: ImageUrl(''),
          sourceId: SourceId(''),
          sourceLabel: '',
          showUrl: ShowUrl(''),
          showTitle: '',
          cover: ImageUrl(''),
          episodeId: EpisodeId(''),
          episodeNumber: null,
          episodeUrl: EpisodeUrl(''),
          category: 'sub',
          malId: null,
          tmdbId: null,
          positionMs: 0,
          playing: false,
          rate: 1.0,
          updatedAt: 0,
          status: 'active',
          mode: 'lobby',
        ),
      ).timeout(widget.actionTimeout);
    } catch (e) {
      // host() can throw inside _enter() AFTER the room was created — in that
      // case room != null and we still proceed to pop below. Only surface an
      // error (and stop) when the room was genuinely never created.
      ErrorReporting.debug('[watch-party] create failed: $e');
      if (controller?.room == null) {
        if (mounted) setState(() => _busy = false);
        messenger.showSnackBar(
          SnackBar(
            content: Text(l10n.couldnTCreateParty(humanErrorMessage(l10n, e))),
          ),
        );
        return;
      }
    }
    if (mounted) setState(() => _busy = false);
    if (controller?.room != null && nav.mounted) {
      nav.pop();
    } else if (widget.hostOverride == null && mounted) {
      // host() returned without a room (feature/privacy gate closed):
      // say so instead of a silently dead Create button.
      messenger.showSnackBar(SnackBar(content: Text(l10n.somethingWentWrong)));
    }
  }

  // ── Join ──────────────────────────────────────────────────────────────────

  Future<void> _onJoin() async {
    if (_busy) return;
    if (!_isLoggedIn()) {
      _showNotLoggedIn();
      return;
    }

    final code = await _askCode(context);
    if (code == null || code.trim().isEmpty) return;
    if (!mounted) return;

    WatchTogetherController? controller;
    WatchTogetherController ctrl() =>
        controller ??= sl<WatchTogetherController>();
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    setState(() => _busy = true);
    final bool ok;
    try {
      ok = await (widget.joinOverride ?? ctrl().join)(
        code.trim().toUpperCase(),
      ).timeout(widget.actionTimeout);
    } catch (e) {
      // A throw/hang used to escape unhandled and leave _busy true
      // forever (both buttons dead). Surface it and recover.
      ErrorReporting.debug('[watch-party] join failed: $e');
      if (mounted) setState(() => _busy = false);
      messenger.showSnackBar(SnackBar(content: Text(l10n.somethingWentWrong)));
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);

    if (!ok) {
      messenger.showSnackBar(
        SnackBar(content: Text(context.l10n.roomNotFound)),
      );
      return;
    }

    if (mounted) await routeAfterJoin(context, ctrl());
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        title: Text(
          context.l10n.watchParty,
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Icon.
                Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    color: AppColors.textPrimary.withValues(alpha: 0.07),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.live_tv_outlined,
                    size: 40,
                    color: AppColors.textPrimary.withValues(alpha: 0.54),
                  ),
                ),
                const SizedBox(height: 24),

                Text(
                  context.l10n.watchTogether2,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 10),

                Text(
                  context
                      .l10n
                      .createAPartyAndInviteFriendsOrJoinAnExistingOneWithACode,
                  style: TextStyle(
                    color: AppColors.textPrimary.withValues(alpha: 0.54),
                    fontSize: 14,
                    height: 1.5,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 40),

                // Create button — shows a spinner + "Creating…" while the room
                // is being created (Appwrite round-trip), so the tap has visible
                // feedback instead of feeling unresponsive.
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    icon: _busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.textPrimary,
                            ),
                          )
                        : const Icon(Icons.group_add),
                    label: Text(_busy ? 'Creating…' : 'Create a party'),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onPressed: _busy ? null : _onCreate,
                  ),
                ),
                const SizedBox(height: 12),

                // Join button.
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.login),
                    label: Text(context.l10n.joinWithACode),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.textPrimary,
                      side: BorderSide(
                        color: AppColors.textPrimary.withValues(alpha: 0.25),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onPressed: _busy ? null : _onJoin,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Post-join routing
// ─────────────────────────────────────────────────────────────────────────────

/// After a successful [WatchTogetherController.join], push [HostChoosingScreen]
/// as the party base.  If the host is already playing, the controller's viewer
/// follow-driver ([WatchTogetherController._followHost]) pushes the content
/// player on top immediately (it fires once at the end of [join]).
Future<void> routeAfterJoin(
  BuildContext context,
  WatchTogetherController controller,
) async {
  if (controller.room == null) return;

  final nav = Navigator.of(context, rootNavigator: true);
  nav.pushHostChoosing<void>();
  controller.refollow();
}

// ─────────────────────────────────────────────────────────────────────────────
// Private helpers
// ─────────────────────────────────────────────────────────────────────────────

Future<String?> _askCode(BuildContext context) async {
  final ctrl = TextEditingController();
  final code = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(context.l10n.enterRoomCode),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        textCapitalization: TextCapitalization.characters,
        decoration: InputDecoration(hintText: context.l10n.eGABC234),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(context.l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
          child: Text(context.l10n.join),
        ),
      ],
    ),
  );
  // The dialog exit animation still builds the TextField after the
  // route future completes; disposing now throws "used after disposed".
  Future<void>.delayed(const Duration(milliseconds: 350), () => ctrl.dispose());
  return code;
}
