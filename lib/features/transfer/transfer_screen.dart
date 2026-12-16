import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/app_mode.dart';
import '../../core/backup/backup_service.dart';
import '../../core/di/injector.dart';
import '../../core/locale/locale_controller.dart';
import '../../core/platform/platform_info.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/profile_lock_store.dart';
import '../../core/profiles/profile_scope.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/tv/tv_focusable.dart';
import '../../core/ui/animation_prefs.dart';
import '../../core/ui/nav_prefs.dart';
import '../../l10n/l10n.dart';
import '../companion/companion_catalogue.dart';
import '../profiles/profile_lock_gate.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'transfer_payload.dart';
import 'transfer_protocol.dart';
import 'transfer_session.dart';
import 'transfer_store.dart';

enum _Phase { choose, hostWaiting, working, sas, preview, done, failed }

/// Move library/history/profile between phone and TV over the home
/// LAN. One screen, both roles: the device showing the QR is the
/// host (TV has a screen, no camera), the scanning phone is the
/// guest, and the data direction is chosen up front — so phone→TV
/// and TV→phone both work over the same one-shot sealed session.
/// Every action is a [TvFocusable] button, including refuse/cancel,
/// so the whole flow is D-pad completable on TV.
class TransferScreen extends StatefulWidget {
  const TransferScreen({
    super.key,
    this.isTvOverride,
    this.debugProfiles,
    this.debugScanner,
    this.debugCommitGate,
  });

  /// Test seams; production reads AppMode, the profile store, and
  /// the native QR scanner.
  final bool? isTvOverride;
  final List<Map<String, dynamic>>? debugProfiles;
  final Future<String?> Function()? debugScanner;

  /// Test seam: awaited while the committing state is shown,
  /// before the atomic commit runs.
  final Future<void> Function()? debugCommitGate;

  @override
  State<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends State<TransferScreen> {
  _Phase _phase = _Phase.choose;
  String? _error;
  TransferHost? _host;
  TransferGuestSession? _guest;
  bool _isHost = false;
  TransferDirection _direction = TransferDirection.pushToHost;
  int _sessionGen = 0;
  Timer? _countdown;
  int _remainingSeconds = 0;
  String _selectedProfileId = '';
  int _progressDone = 0;
  int _progressTotal = 0;
  TransferResult? _result;

  String _sas = '';
  String _peerName = '';
  Completer<bool>? _sasCompleter;

  ValidatedTransferPayload? _previewPayload;
  TransferMergePlan Function(String, bool)? _planFor;
  String _targetProfileId = '';
  bool _applySettings = false;
  Completer<TransferMergePlan?>? _previewCompleter;

  /// The plan exactly as displayed in the preview, computed once
  /// per (target, settings) choice in an event handler — never
  /// recomputed in build (the 1s countdown rebuild used to drift
  /// the numbers) and committed as-is.
  TransferMergePlan? _cachedPlan;

  /// True while the atomic commit runs: cancel/Back cannot undo
  /// it, so the UI says so and waits for the real result instead
  /// of claiming a cancellation that did not happen.
  bool _committing = false;

  bool get _isTv =>
      widget.isTvOverride ??
      (sl.isRegistered<AppMode>() && sl<AppMode>().isTv);

  List<Map<String, dynamic>> get _profiles {
    if (widget.debugProfiles != null) return widget.debugProfiles!;
    if (sl.isRegistered<ViewerProfileStore>()) {
      return [
        for (final profile in sl<ViewerProfileStore>().profiles)
          profile.toJson(),
      ];
    }
    return const [
      {'id': 'default', 'name': 'Home'},
    ];
  }

  Map<String, dynamic> get _selectedProfile {
    for (final profile in _profiles) {
      if ('${profile['id']}' == _selectedProfileId) return profile;
    }
    return _profiles.first;
  }

  @override
  void initState() {
    super.initState();
    _selectedProfileId = '${_profiles.first['id']}';
    // No recovery here: boot already runs it, and starting a
    // session joins that same in-flight run before any commit.
  }

  @override
  void dispose() {
    _countdown?.cancel();
    _sessionGen++;
    // Settle every pending decision so no session future is left
    // hanging on a completer nobody will ever complete.
    if (_sasCompleter != null && !_sasCompleter!.isCompleted) {
      _sasCompleter!.complete(false);
    }
    if (_previewCompleter != null && !_previewCompleter!.isCompleted) {
      _previewCompleter!.complete(null);
    }
    _host?.cancel();
    _guest?.cancel();
    _consumeBackupAuthorization();
    super.dispose();
  }

  void _consumeBackupAuthorization() {
    if (sl.isRegistered<BackupService>()) {
      sl<BackupService>().consumeAuthorization();
    }
  }

  /// Maps a transfer failure code to a localized message; the
  /// English exception message is never shown raw.
  String _localizedError(TransferException e) {
    final l10n = context.l10n;
    return switch (e.code) {
      'secret_expired' || 'secret_used' => l10n.transferErrorExpired,
      'refused' || 'cancelled' => l10n.transferErrorRefused,
      'timeout' => l10n.transferErrorTimeout,
      'bad_qr' || 'bad_proof' => l10n.transferErrorBadQr,
      'bad_version' || 'direction_mismatch' => l10n.transferErrorUpdate,
      'payload_too_large' => l10n.transferErrorTooLarge,
      'disconnected' => l10n.transferErrorDisconnected,
      'no_network' => l10n.transferErrorNoNetwork,
      'adopt_failed' => l10n.transferErrorAdoptFailed,
      'preview_stale' => l10n.transferErrorPreviewStale,
      _ => l10n.transferFailed,
    };
  }

  /// Same gate as backup export/import: every locked profile must be
  /// opened by its owner first, on whichever side this device is.
  Future<bool> _authorize() async {
    try {
      if (sl.isRegistered<ProfileLockStore>() &&
          sl.isRegistered<ViewerProfileStore>()) {
        final locks = sl<ProfileLockStore>();
        for (final profile in sl<ViewerProfileStore>().profiles) {
          if (await locks.isLocked(ProfileId(profile.id)) &&
              !locks.isUnlocked(ProfileId(profile.id))) {
            if (!mounted || !await ensureProfileUnlocked(context, profile)) {
              return false;
            }
          }
        }
      }
      if (sl.isRegistered<BackupService>()) {
        await sl<BackupService>().authorize();
        // Only the lock check was needed; consume the one-shot
        // flag now so it cannot authorize a later backup export.
        _consumeBackupAuthorization();
      }
      return mounted;
    } catch (_) {
      return false;
    }
  }

  /// Effective data bucket for [profileId] on this device. A
  /// signed-out guest with account data present reads/writes the
  /// guest bucket for every profile choice — never the account
  /// bucket. Otherwise the active profile uses its data bucket
  /// and a non-active choice uses its own scoped bucket.
  String _effectiveBucket(String profileId) {
    if (!sl.isRegistered<ViewerProfileStore>()) return profileId;
    final store = sl<ViewerProfileStore>();
    final dataId = '${store.dataProfileId}';
    if (dataId == kGuestProfileId) return dataId;
    if (profileId == '${store.activeId}') return dataId;
    return profileId;
  }

  /// Signed-out guest with account data present: rows land in
  /// the guest bucket and no account profile is created. The UI
  /// must say so instead of labelling account profiles as the
  /// destination.
  bool get _isGuestBucket =>
      sl.isRegistered<ViewerProfileStore>() &&
      '${sl<ViewerProfileStore>().dataProfileId}' == kGuestProfileId;

  List<int> _providePayload(String transferId) {
    final snapshot = TransferHiveStore().snapshot(
      profile: _selectedProfile,
      // The full profile list lets the exporter tell this
      // profile's keyed rows from a legacy `a::b` bucket's.
      profiles: _profiles,
      dataProfileId: _effectiveBucket(_selectedProfileId),
    );
    return utf8.encode(
      jsonEncode(
        buildTransferPayload(
          snapshot: snapshot,
          transferId: transferId,
          createdAtMs: DateTime.now().millisecondsSinceEpoch,
        ),
      ),
    );
  }

  /// Existing state of the profile rows will land in. [targetId]
  /// may be the sender's profile, which does not exist here yet —
  /// its (possibly orphaned) scoped rows are still the existing
  /// state existing-wins/keep-newer must compare against. Never
  /// the active profile unless it is the chosen target.
  TransferSnapshot _currentSnapshot(String targetId) {
    final store = sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>()
        : null;
    final target = _profiles
        .where((p) => '${p['id']}' == targetId)
        .firstOrNull;
    final profile =
        target ??
        (_previewPayload != null &&
                '${_previewPayload!.profile['id']}' == targetId
            ? _previewPayload!.profile
            : {'id': targetId, 'name': ''});
    return TransferHiveStore().snapshot(
      profile: profile,
      profiles: _profiles,
      profilesKey: 'profiles:${store?.ownerKey ?? 'local'}',
      dataProfileId: _effectiveBucket(targetId),
    );
  }

  /// Atomic commit, then bring the profile store cache/revision in
  /// step when the plan created the sender's profile here.
  Future<bool> _commit(TransferMergePlan plan) async {
    final store = sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>()
        : null;
    // Fail before any row lands if the created profile could not
    // be adopted right now (cap reached during preview, invalid).
    if (plan.preview.profileCreated &&
        _previewPayload != null &&
        store != null &&
        !store.canAdoptTransferredProfile(_previewPayload!.profile)) {
      throw const TransferException(
        'adopt_failed',
        'The transferred profile could not be added. Nothing was changed.',
      );
    }
    // Last-moment revalidation: receiver state that changed
    // after the fresh-plan check must not be silently
    // overwritten by the displayed plan.
    final planFor = _planFor;
    if (planFor != null &&
        planFor(_targetProfileId, _applySettings).planHash !=
            plan.planHash) {
      throw const TransferException(
        'preview_stale',
        'Data on this device changed during review. '
        'Nothing was changed; start the transfer again.',
      );
    }
    if (mounted) {
      setState(() {
        _committing = true;
        _phase = _Phase.working;
      });
    }
    try {
      await widget.debugCommitGate?.call();
      // Revalidation INSIDE the commit lock (twice: before the
      // snapshot and again before the first write, plus a
      // per-key re-read in the store): state that changed while
      // this commit queued must refuse as stale. Honest limit:
      // the lock serializes transfer work only, not other app
      // writers, so the window is narrowed, not eliminated.
      final applied = await TransferHiveStore().commitPlan(
        plan,
        revalidate: () {
          if (plan.preview.profileCreated &&
              _previewPayload != null &&
              store != null &&
              !store.canAdoptTransferredProfile(_previewPayload!.profile)) {
            return false;
          }
          final planForNow = _planFor;
          return planForNow == null ||
              planForNow(_targetProfileId, _applySettings).planHash ==
                  plan.planHash;
        },
      );
      if (applied) _notifySettingsControllers();
      if (applied &&
          plan.preview.profileCreated &&
          _previewPayload != null &&
          store != null) {
        final adopted = await store.adoptTransferredProfile(
          _previewPayload!.profile,
        );
        if (!adopted) {
          // Rows are saved; the profile definition is not in the
          // store cache. Say exactly that, on both devices.
          throw const TransferException(
            'adopt_failed',
            'Items were saved, but the profile could not be added.',
          );
        }
      }
      return applied;
    } finally {
      if (mounted) setState(() => _committing = false);
    }
  }

  /// Settings writes land directly in Hive boxes; bump the
  /// controllers that cache them so theme/locale/nav/animation
  /// apply now instead of at next launch.
  void _notifySettingsControllers() {
    ThemeController.revision.value++;
    LocaleController.revision.value++;
    AnimationPrefs.revision.value++;
    if (sl.isRegistered<NavPrefs>()) sl<NavPrefs>().refreshFromBox();
  }

  Future<bool> _confirmSas(
    String sas,
    String peerName,
    TransferDirection direction,
  ) {
    if (!mounted) return Future<bool>.value(false);
    final completer = Completer<bool>();
    _sasCompleter = completer;
    // The QR countdown only belongs to the waiting phase; leaving
    // it running rebuilt (and recomputed) later phases every
    // second.
    _countdown?.cancel();
    setState(() {
      _sas = sas;
      _peerName = peerName;
      _phase = _Phase.sas;
    });
    return completer.future;
  }

  Future<TransferMergePlan?> _decidePreview(
    ValidatedTransferPayload payload,
    TransferMergePlan Function(String, bool) planFor,
  ) {
    if (!mounted) return Future<TransferMergePlan?>.value(null);
    final completer = Completer<TransferMergePlan?>();
    _previewCompleter = completer;
    final senderId = '${payload.profile['id']}';
    final exists = _profiles.any((p) => '${p['id']}' == senderId);
    // A re-preview of the same transfer (receiver state changed
    // under the first preview) keeps the user's target/settings
    // choices; only the numbers are refreshed.
    final isRepreview = _previewPayload?.transferId == payload.transferId;
    _countdown?.cancel();
    setState(() {
      _previewPayload = payload;
      _planFor = planFor;
      if (!isRepreview) {
        _applySettings = false;
        _targetProfileId = _isGuestBucket
            ? '${_profiles.first['id']}'
            : exists || _profiles.length < ViewerProfileStore.maxProfiles
            ? senderId
            : '${_profiles.first['id']}';
      }
      _cachedPlan = planFor(_targetProfileId, _applySettings);
      _phase = _Phase.preview;
    });
    return completer.future;
  }

  void _completeSas(bool value) {
    final completer = _sasCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete(value);
    }
  }

  void _completePreview(TransferMergePlan? plan) {
    final completer = _previewCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete(plan);
    }
  }

  /// Recompute the displayed plan after a preview choice changes.
  /// Event handlers only — build never recomputes.
  void _refreshPlan() {
    final planFor = _planFor;
    if (planFor == null) return;
    _cachedPlan = planFor(_targetProfileId, _applySettings);
  }

  void _onProgress(int done, int total) {
    if (!mounted) return;
    setState(() {
      _progressDone = done;
      _progressTotal = total;
      if (_phase != _Phase.preview && _phase != _Phase.sas) {
        _phase = _Phase.working;
      }
    });
  }

  Future<void> _finish(Future<TransferResult> session, int gen) async {
    try {
      final result = await session;
      if (!mounted || gen != _sessionGen) return;
      setState(() {
        _result = result;
        _phase = _Phase.done;
      });
    } on TransferException catch (e) {
      if (!mounted || gen != _sessionGen) return;
      setState(() {
        _error = _localizedError(e);
        _phase = _Phase.failed;
      });
    } catch (_) {
      if (!mounted || gen != _sessionGen) return;
      setState(() {
        _error = context.l10n.transferFailed;
        _phase = _Phase.failed;
      });
    } finally {
      // A peer disconnect during SAS/preview ends the session
      // here; settle the decision completers so no session
      // future hangs on a decision nobody will make.
      if (_sasCompleter != null && !_sasCompleter!.isCompleted) {
        _sasCompleter!.complete(false);
      }
      if (_previewCompleter != null && !_previewCompleter!.isCompleted) {
        _previewCompleter!.complete(null);
      }
      if (gen == _sessionGen) {
        _countdown?.cancel();
        _host = null;
        _guest = null;
      }
    }
  }

  Future<void> _startHost(TransferDirection direction) async {
    // Claim the generation before any await: a cancel during
    // authorization/recovery must not let the session resurrect.
    final gen = ++_sessionGen;
    _isHost = true;
    _direction = direction;
    setState(() {
      _phase = _Phase.working;
      _error = null;
    });
    if (!await _authorize()) {
      // Authorization failure is shown, not a silent bounce
      // back to the chooser.
      if (mounted && gen == _sessionGen) {
        setState(() {
          _error = context.l10n.transferErrorRefused;
          _phase = _Phase.failed;
        });
      }
      return;
    }
    if (!mounted || gen != _sessionGen) return;
    await TransferHiveStore().recoverPending().catchError((_) => null);
    if (!mounted || gen != _sessionGen) return;
    try {
      final host = await TransferHost.start();
      if (!mounted || gen != _sessionGen) {
        host.cancel();
        return;
      }
      _host = host;
      _remainingSeconds = (host.remainingMs / 1000).ceil();
      _countdown = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || _phase != _Phase.hostWaiting) return;
        setState(() {
          _remainingSeconds = (host.remainingMs / 1000).ceil().clamp(0, 120);
        });
      });
      setState(() => _phase = _Phase.hostWaiting);
      await _finish(
        host.run(
          direction: direction,
          deviceName: Platform.localHostname,
          confirmSas: _confirmSas,
          providePayload: _providePayload,
          decidePreview: _decidePreview,
          commit: _commit,
          currentSnapshot: _currentSnapshot,
          onProgress: _onProgress,
        ),
        gen,
      );
    } on TransferException catch (e) {
      if (!mounted || gen != _sessionGen) return;
      setState(() {
        _error = _localizedError(e);
        _phase = _Phase.failed;
      });
    } catch (_) {
      if (!mounted || gen != _sessionGen) return;
      setState(() {
        _error = context.l10n.transferFailed;
        _phase = _Phase.failed;
      });
    }
  }

  Future<void> _startGuest(TransferDirection direction) async {
    final gen = ++_sessionGen;
    _isHost = false;
    _direction = direction;
    setState(() {
      _phase = _Phase.working;
      _error = null;
    });
    if (!await _authorize()) {
      // Authorization failure is shown, not a silent bounce
      // back to the chooser.
      if (mounted && gen == _sessionGen) {
        setState(() {
          _error = context.l10n.transferErrorRefused;
          _phase = _Phase.failed;
        });
      }
      return;
    }
    if (!mounted || gen != _sessionGen) return;
    await TransferHiveStore().recoverPending().catchError((_) => null);
    if (!mounted || gen != _sessionGen) return;
    try {
      final raw =
          await (widget.debugScanner?.call() ??
              CompanionCatalogue.channel.invokeMethod<String>('scanPairing'));
      // Cancelled (or superseded) while the scanner was open: the
      // scanned code must not resurrect a session.
      if (!mounted || gen != _sessionGen) return;
      if (raw == null) {
        if (mounted) setState(() => _phase = _Phase.choose);
        return;
      }
      final qr = TransferQr.parse(raw);
      final guest = TransferGuestSession();
      _guest = guest;
      await _finish(
        guest.run(
          qr: qr,
          direction: direction,
          deviceName: Platform.localHostname,
          confirmSas: _confirmSas,
          providePayload: _providePayload,
          decidePreview: _decidePreview,
          commit: _commit,
          currentSnapshot: _currentSnapshot,
          onProgress: _onProgress,
        ),
        gen,
      );
    } on TransferException catch (e) {
      if (!mounted || gen != _sessionGen) return;
      setState(() {
        _error = _localizedError(e);
        _phase = _Phase.failed;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = context.l10n.transferFailed;
        _phase = _Phase.failed;
      });
    }
  }

  void _cancel() {
    // A commit in flight cannot be cancelled; the screen stays
    // and reports the real outcome when it lands.
    if (_committing) return;
    _sessionGen++;
    _countdown?.cancel();
    _host?.cancel();
    _host = null;
    _guest?.cancel();
    _guest = null;
    if (_sasCompleter != null && !_sasCompleter!.isCompleted) {
      _sasCompleter!.complete(false);
    }
    if (_previewCompleter != null && !_previewCompleter!.isCompleted) {
      _previewCompleter!.complete(null);
    }
    _consumeBackupAuthorization();
    if (mounted) setState(() => _phase = _Phase.choose);
  }

  Widget _button(
    String label,
    VoidCallback onTap, {
    bool autofocus = false,
    Key? key,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: TvFocusable(
        key: key,
        autofocus: autofocus,
        semanticLabel: label,
        onTap: onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(label, style: const TextStyle(fontSize: 17)),
        ),
      ),
    );
  }

  Widget _chooseView(BuildContext context) {
    final l10n = context.l10n;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(l10n.transferSubtitle),
        const SizedBox(height: 12),
        Text(l10n.transferSourcesNote),
        const SizedBox(height: 12),
        Text(l10n.transferPairNote),
        if (IncognitoMode.on) ...[
          const SizedBox(height: 12),
          Text(l10n.transferIncognitoNote),
        ],
        if (_isGuestBucket) ...[
          const SizedBox(height: 12),
          Text(l10n.transferGuestBucketNote),
        ],
        const SizedBox(height: 20),
        Text(l10n.transferChooseProfile),
        for (final profile in _profiles)
          _button(
            '${profile['name']}${'${profile['id']}' == _selectedProfileId ? ' ✓' : ''}',
            () => setState(() => _selectedProfileId = '${profile['id']}'),
          ),
        const SizedBox(height: 20),
        _button(
          l10n.transferReceiveHere,
          () => unawaited(_startHost(TransferDirection.pushToHost)),
          autofocus: true,
          key: const Key('transfer-receive-here'),
        ),
        _button(
          l10n.transferSendFromHere,
          () => unawaited(_startHost(TransferDirection.exportToGuest)),
          key: const Key('transfer-send-from-here'),
        ),
        if (!_isTv &&
            (widget.debugScanner != null ||
                widget.isTvOverride == false ||
                PlatformInfo.system().isMobile)) ...[
          _button(
            l10n.transferSendToDevice,
            () => unawaited(_startGuest(TransferDirection.pushToHost)),
            key: const Key('transfer-send-to-device'),
          ),
          _button(
            l10n.transferReceiveFromDevice,
            () => unawaited(_startGuest(TransferDirection.exportToGuest)),
            key: const Key('transfer-receive-from-device'),
          ),
        ],
      ],
    );
  }

  Widget _hostView(BuildContext context) {
    final l10n = context.l10n;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(l10n.transferShowQrHint),
        const SizedBox(height: 16),
        Center(
          child: Semantics(
            label: l10n.transferScanQr,
            child: Container(
              color: Colors.white,
              padding: const EdgeInsets.all(12),
              child: QrImageView(
                size: 240,
                data: _host?.qr.encode() ?? '',
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(l10n.transferExpiresIn(_remainingSeconds)),
        Text(l10n.transferWaiting),
        _button(l10n.transferCancel, _cancel, autofocus: true),
      ],
    );
  }

  Widget _sasView(BuildContext context) {
    final l10n = context.l10n;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          l10n.transferSasTitle,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        Text(l10n.transferSasBody(_peerName)),
        const SizedBox(height: 8),
        Text(
          (_isHost && _direction == TransferDirection.exportToGuest) ||
                  (!_isHost && _direction == TransferDirection.pushToHost)
              ? l10n.transferDirectionSend(_peerName)
              : l10n.transferDirectionReceive(_peerName),
        ),
        Text(
          '${l10n.transferChooseProfile}: ${_selectedProfile['name']}',
        ),
        const SizedBox(height: 20),
        Center(
          child: Semantics(
            label: _sas,
            child: Text(
              _sas,
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                fontSize: 48,
                fontWeight: FontWeight.bold,
                letterSpacing: 8,
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
        _button(
          l10n.transferSasReject,
          () => _completeSas(false),
          autofocus: true,
          key: const Key('transfer-sas-reject'),
        ),
        _button(
          l10n.transferSasMatch,
          () => _completeSas(true),
          key: const Key('transfer-sas-match'),
        ),
      ],
    );
  }

  Widget _previewView(BuildContext context) {
    final l10n = context.l10n;
    final payload = _previewPayload!;
    final plan = _cachedPlan!;
    final preview = plan.preview;
    final senderId = '${payload.profile['id']}';
    final senderExists = _profiles.any((p) => '${p['id']}' == senderId);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          l10n.transferPreviewTitle,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        // Name AND id: two profiles can share a name, and the id
        // is what the rows will be scoped to.
        Text('${payload.profile['name']} · ID: $senderId'),
        // Both Kids flags, always: the sender's claim never opens
        // the adult gate, and the receiver must see the target's
        // gate state before approving.
        Text(
          l10n.transferPreviewSenderKids(
            preview.senderIsKids ? l10n.yes : l10n.no,
          ),
        ),
        Text(
          l10n.transferPreviewTargetKids(
            preview.targetIsKids ? l10n.yes : l10n.no,
          ),
        ),
        const SizedBox(height: 12),
        Text(l10n.transferPreviewNew(preview.newRows)),
        Text(l10n.transferPreviewUpdated(preview.updatedRows)),
        Text(l10n.transferPreviewExisting(preview.existingRows)),
        Text(l10n.transferPreviewConflicts(preview.conflicts)),
        Text(l10n.transferPreviewRejected(preview.rejected)),
        if (preview.adultRejected > 0)
          Text(l10n.transferPreviewAdultRejected(preview.adultRejected)),
        if (preview.guestBucket) Text(l10n.transferGuestBucketNote),
        Text(l10n.transferPreviewSettings(preview.settingsChanged)),
        for (final key in preview.settingsKeys.take(24)) Text('• $key'),
        if (preview.settingsKeys.length > 24)
          Text('• … +${preview.settingsKeys.length - 24}'),
        const SizedBox(height: 12),
        // Guest bucket: rows land in the guest bucket whatever
        // label is chosen, so account profiles are not offered
        // as destinations they are not.
        if (!preview.guestBucket) Text(l10n.transferTargetProfile),
        if (!preview.guestBucket)
          for (final profile in _profiles)
          _button(
            '${profile['name']} · ID: ${profile['id']}'
            '${'${profile['id']}' == _targetProfileId ? ' ✓' : ''}',
            () => setState(() {
              _targetProfileId = '${profile['id']}';
              _refreshPlan();
            }),
          ),
        if (!senderExists &&
            !preview.guestBucket &&
            _profiles.length < ViewerProfileStore.maxProfiles)
          _button(
            '${l10n.transferCreateProfile('${payload.profile['name']}')}'
            ' · ID: $senderId'
            '${_targetProfileId == senderId ? ' ✓' : ''}',
            () => setState(() {
              _targetProfileId = senderId;
              _refreshPlan();
            }),
          ),
        Text(l10n.transferProfileNoPin),
        _button(
          '${l10n.transferApplySettings}${_applySettings ? ' ✓' : ''}',
          () => setState(() {
            _applySettings = !_applySettings;
            _refreshPlan();
          }),
          key: const Key('transfer-apply-settings'),
        ),
        if (preview.isEmpty && !preview.profileCreated)
          Text(l10n.transferNothing),
        _button(
          l10n.transferCancel,
          () => _completePreview(null),
          autofocus: true,
          key: const Key('transfer-preview-reject'),
        ),
        _button(
          l10n.transferCommit,
          // Commit the exact plan on display.
          () => _completePreview(_cachedPlan),
          key: const Key('transfer-preview-commit'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // Back (TV remote or phone) during any active phase cancels the
    // session and returns to the chooser; it never approves
    // anything and never leaves a socket running behind the screen.
    return PopScope(
      canPop: _phase == _Phase.choose,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _cancel();
      },
      child: Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(title: Text(l10n.transferTitle)),
        body: switch (_phase) {
          _Phase.choose => _chooseView(context),
          _Phase.hostWaiting => _hostView(context),
          _Phase.sas => _sasView(context),
          _Phase.preview => _previewView(context),
          _Phase.working => ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(l10n.transferWorking(_progressDone, _progressTotal)),
              const SizedBox(height: 20),
              if (_committing)
                Text(l10n.transferCommitting)
              else
                _button(
                  l10n.transferCancel,
                  _cancel,
                  autofocus: true,
                  key: const Key('transfer-working-cancel'),
                ),
            ],
          ),
          _Phase.done => ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                _result?.alreadyApplied == true
                    ? l10n.transferDoneAlready
                    : l10n.transferDone,
              ),
              _button(
                l10n.transferTitle,
                () => setState(() => _phase = _Phase.choose),
                autofocus: true,
              ),
            ],
          ),
          _Phase.failed => ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(_error ?? l10n.transferFailed),
              _button(
                l10n.transferCancel,
                () => setState(() => _phase = _Phase.choose),
                autofocus: true,
              ),
            ],
          ),
        },
      ),
    );
  }
}
