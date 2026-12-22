import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/di/injector.dart';
import '../../core/share/pair_link.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tracker/relay/tracker_blob.dart';
import '../../core/tracker/relay/tracker_relay.dart';
import '../../core/tracker/relay/tracker_relay_crypto.dart';
import '../../core/tv/tv_back_button.dart';
import '../../core/tv/tv_focusable.dart';
import 'auth_cubit.dart';
import 'mfa_screen.dart';
import 'tv_pairing_service.dart';
import '../../l10n/l10n.dart';
import '../../l10n/ui_strings.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// One TV pairing sign-in attempt (AY11 jarum siklus39): the
/// verifyOTP session must be expected or AuthCubit purges it as
/// an unsolicited deep-link session, and every failure — an
/// error result or a throw — closes that adoption window at
/// once instead of admitting a foreign session for the rest of
/// its two minutes. Success leaves the window open for
/// [AuthCubit.adoptCurrentSession]; the screen closes it if
/// adoption fails or the screen goes away unadopted.
Future<String?> runTvPairSignInAttempt(
  AuthCubit auth,
  Future<String?> Function() complete,
) async {
  auth.expectSignIn();
  String? err;
  try {
    err = await complete();
  } catch (_) {
    err = "Couldn't complete sign-in. Get a new code and try again.";
  }
  if (err != null) auth.cancelSignInExpectation();
  return err;
}

/// TV device-pairing: shows a QR + short code, the user approves on their
/// already-signed-in phone, and the TV signs itself in. TV-only, no typing.
class TvPairScreen extends StatefulWidget {
  const TvPairScreen({super.key});
  @override
  State<TvPairScreen> createState() => _TvPairScreenState();
}

enum _Phase { loading, ready, signingIn, expired, error }

class _TvPairScreenState extends State<TvPairScreen> {
  final _svc = sl<TvPairingService>();
  String? _code;
  String? _tvSecret;
  String? _nonce;
  Timer? _poll;
  DateTime? _expiresAt;
  _Phase _phase = _Phase.loading;
  String? _errMsg;
  AuthCubit? _signInWindowAuth;
  bool _signInAdopted = false;

  @override
  void initState() {
    super.initState();
    _create();
  }

  @override
  void dispose() {
    _poll?.cancel();
    // Leaving mid-sign-in must not leave the unbound adoption
    // window open behind us.
    if (!_signInAdopted) _signInWindowAuth?.cancelSignInExpectation();
    super.dispose();
  }

  Future<void> _create() async {
    _poll?.cancel();
    setState(() {
      _phase = _Phase.loading;
      _errMsg = null;
    });
    try {
      final r = await _svc.startPairing('Android TV');
      if (!mounted) return;
      setState(() {
        _code = r.code;
        _tvSecret = r.tvSecret;
        _nonce = r.nonce;
        _expiresAt = DateTime.now().add(const Duration(minutes: 5));
        _phase = _Phase.ready;
      });
      _poll = Timer.periodic(const Duration(seconds: 3), (_) => _tick());
    } catch (_) {
      if (mounted) setState(() => _phase = _Phase.error);
    }
  }

  Future<void> _tick() async {
    if (_phase != _Phase.ready) return;
    if (_expiresAt != null && DateTime.now().isAfter(_expiresAt!)) {
      _poll?.cancel();
      if (mounted) setState(() => _phase = _Phase.expired);
      return;
    }
    // Poll errors are transient (not-yet-approved / network) — keep polling.
    PairPoll res;
    try {
      res = await _svc.poll(_code!, _tvSecret!);
    } catch (_) {
      return;
    }
    // Server says the code lapsed (e.g. a skewed device clock beat our own
    // timer) → stop and show "timed out" with a fresh-code button.
    if (res.expired) {
      _poll?.cancel();
      if (mounted) setState(() => _phase = _Phase.expired);
      return;
    }
    if (!res.approved || !mounted) return;
    // Approved → stop polling and complete sign-in. Surface any error HERE
    // instead of hanging forever on context.l10n.signingIn.
    _poll?.cancel();
    setState(() => _phase = _Phase.signingIn);
    final auth = context.read<AuthCubit>();
    _signInWindowAuth = auth;
    final err = await runTvPairSignInAttempt(
      auth,
      () => _svc.completeSignIn(res.appSecret ?? ''),
    );
    if (!mounted) return;
    if (err == null) {
      var adopted = await auth.adoptCurrentSession();
      if (!adopted && auth.state.mfaChallengeRequired && mounted) {
        // Pairing proved only the first factor: the TV
        // collects the TOTP code with the remote; cancelling
        // signs the paired session out.
        adopted = await showMfaChallengeDialog(context);
      }
      if (!adopted) {
        auth.cancelSignInExpectation();
        if (mounted) {
          setState(() {
            _phase = _Phase.error;
            _errMsg = null;
          });
        }
        return;
      }
      _signInAdopted = true;
      await _applyRelayedTrackers(res.trackerBlob);
      if (mounted) Navigator.of(context).maybePop(true);
    } else {
      setState(() {
        _phase = _Phase.error;
        _errMsg = err;
      });
    }
  }

  Future<void> _applyRelayedTrackers(String? blob) async {
    final nonce = _nonce;
    if (blob == null || blob.isEmpty || nonce == null) return;
    try {
      final json = TrackerRelayCrypto.decrypt(blob, nonce);
      final applied = await sl<TrackerRelay>().unpack(TrackerBlob.decode(json));
      if (applied.isNotEmpty && mounted) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(
              content: Text(
                context.l10n.trackersSynced(
                  applied
                      .map(((String v) => (_label)(EntityId(v))))
                      .join(', '),
                ),
              ),
            ),
          );
      }
    } catch (_) {
      // Decrypt/parse failed → app account is signed in regardless; the user
      // can top up trackers from Settings › Connections.
    }
  }

  String _label(EntityId id) => switch (id) {
    'anilist' => context.l10n.anilist,
    'mal' => context.l10n.myAnimeList,
    'simkl' => context.l10n.simkl,
    _ => id,
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const TvBackHeader(),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: Center(
                  child: switch (_phase) {
                    _Phase.loading => CircularProgressIndicator(
                      color: AppColors.accent,
                    ),
                    _Phase.expired || _Phase.error => _message(),
                    _ => _pairing(),
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pairing() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.textPrimary,
          borderRadius: BorderRadius.circular(16),
        ),
        child: QrImageView(
          // Deeplink so an installed phone app opens Pair a TV directly.
          data: PairLink.deepLink(code: _code ?? '', nonce: _nonce),
          size: 220,
          gapless: true,
        ),
      ),
      const SizedBox(width: 52),
      SizedBox(
        width: 500,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
          Text(context.l10n.signInWithYourPhone, style: AppText.title),
          const SizedBox(height: 14),
          Text(
            context
                .l10n
                .onTheHutatsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR,
            style: AppText.body.copyWith(
              color: AppColors.textSecondary,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 30),
          Text(
            context.l10n.code,
            style: AppText.caption.copyWith(
              letterSpacing: 3,
              color: AppColors.textTertiary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _spacedCode(),
            style: AppText.title.copyWith(
              fontSize: 46,
              letterSpacing: 8,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 14),
          if (_phase == _Phase.signingIn)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.accent,
                  ),
                ),
                const SizedBox(width: 10),
                Text(context.l10n.signingIn, style: AppText.body),
              ],
            ),
          ],
        ),
      ),
    ],
  );

  Widget _message() {
    final expired = _phase == _Phase.expired;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          expired ? context.l10n.codeExpired : context.l10n.somethingWentWrong,
          style: AppText.title,
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 60),
          child: Text(
            expired
                ? context.l10n.pairingCodeTimedOut
                : (localizeAuthError(context.l10n, _errMsg) ??
                    context.l10n.couldntStartPairing),
            textAlign: TextAlign.center,
            style: AppText.body.copyWith(color: AppColors.textSecondary),
          ),
        ),
        const SizedBox(height: 28),
        TvFocusable(
          autofocus: true,
          variant: TvFocusVariant.pill,
          onTap: _create,
          semanticLabel: context.l10n.getANewCode,
          builder: (focused) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
            decoration: BoxDecoration(
              color: focused ? AppColors.textPrimary : AppColors.accent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              context.l10n.getANewCode,
              style: AppText.headline.copyWith(
                color: focused ? Colors.black : AppColors.textPrimary,
              ),
            ),
          ),
        ),
      ],
    );
  }

  String _spacedCode() {
    final c = _code ?? '';
    return c.length == 8 ? '${c.substring(0, 4)} ${c.substring(4)}' : c;
  }
}
