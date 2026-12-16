import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/app_mode.dart';
import '../../core/backup/backup_service.dart';
import '../../core/di/injector.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/profile_lock_store.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/theme/app_colors.dart';
import '../../core/tv/tv_focusable.dart';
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
  });

  /// Test seams; production reads AppMode, the profile store, and
  /// the native QR scanner.
  final bool? isTvOverride;
  final List<Map<String, dynamic>>? debugProfiles;
  final Future<String?> Function()? debugScanner;

  @override
  State<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends State<TransferScreen> {
  _Phase _phase = _Phase.choose;
  String? _error;
  TransferHost? _host;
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

  Map<String, dynamic> get _selectedProfile => _profiles.firstWhere(
    (p) => '${p['id']}' == _selectedProfileId,
    orElse: () => _profiles.first,
  );

  @override
  void initState() {
    super.initState();
    _selectedProfileId = '${_profiles.first['id']}';
    unawaited(TransferHiveStore().recoverPending().catchError((_) => null));
  }

  @override
  void dispose() {
    _countdown?.cancel();
    unawaited(_host?.close());
    super.dispose();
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
      }
      return mounted;
    } catch (_) {
      return false;
    }
  }

  List<int> _providePayload(String transferId) {
    final snapshot = TransferHiveStore().snapshot(profile: _selectedProfile);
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

  TransferSnapshot _currentSnapshot() {
    final store = sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>()
        : null;
    final active = store?.activeProfile.toJson() ?? _selectedProfile;
    return TransferHiveStore().snapshot(
      profile: active,
      profiles: _profiles,
      profilesKey: 'profiles:${store?.ownerKey ?? 'local'}',
    );
  }

  Future<bool> _confirmSas(
    String sas,
    String peerName,
    TransferDirection direction,
  ) {
    final completer = Completer<bool>();
    _sasCompleter = completer;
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
    final completer = Completer<TransferMergePlan?>();
    _previewCompleter = completer;
    final senderId = '${payload.profile['id']}';
    final exists = _profiles.any((p) => '${p['id']}' == senderId);
    setState(() {
      _previewPayload = payload;
      _planFor = planFor;
      _applySettings = false;
      _targetProfileId =
          exists || _profiles.length < ViewerProfileStore.maxProfiles
          ? senderId
          : '${_profiles.first['id']}';
      _phase = _Phase.preview;
    });
    return completer.future;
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

  Future<void> _finish(Future<TransferResult> session) async {
    try {
      final result = await session;
      if (!mounted) return;
      setState(() {
        _result = result;
        _phase = _Phase.done;
      });
    } on TransferException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _phase = _Phase.failed;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = context.l10n.transferFailed;
        _phase = _Phase.failed;
      });
    } finally {
      _countdown?.cancel();
      _host = null;
    }
  }

  Future<void> _startHost(TransferDirection direction) async {
    if (!await _authorize()) return;
    setState(() {
      _phase = _Phase.working;
      _error = null;
    });
    try {
      final host = await TransferHost.start();
      _host = host;
      _remainingSeconds = (host.remainingMs / 1000).ceil();
      _countdown = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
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
          commit: TransferHiveStore().commitPlan,
          currentSnapshot: _currentSnapshot,
          onProgress: _onProgress,
        ),
      );
    } on TransferException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _phase = _Phase.failed;
      });
    }
  }

  Future<void> _startGuest(TransferDirection direction) async {
    if (!await _authorize()) return;
    setState(() {
      _phase = _Phase.working;
      _error = null;
    });
    try {
      final raw =
          await (widget.debugScanner?.call() ??
              CompanionCatalogue.channel.invokeMethod<String>('scanPairing'));
      if (raw == null) {
        if (mounted) setState(() => _phase = _Phase.choose);
        return;
      }
      final qr = TransferQr.parse(raw);
      await _finish(
        TransferGuest.run(
          qr: qr,
          direction: direction,
          deviceName: Platform.localHostname,
          confirmSas: _confirmSas,
          providePayload: _providePayload,
          decidePreview: _decidePreview,
          commit: TransferHiveStore().commitPlan,
          currentSnapshot: _currentSnapshot,
          onProgress: _onProgress,
        ),
      );
    } on TransferException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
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
    _countdown?.cancel();
    unawaited(_host?.close());
    _host = null;
    if (_sasCompleter != null && !_sasCompleter!.isCompleted) {
      _sasCompleter!.complete(false);
    }
    if (_previewCompleter != null && !_previewCompleter!.isCompleted) {
      _previewCompleter!.complete(null);
    }
    setState(() => _phase = _Phase.choose);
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
        if (IncognitoMode.on) ...[
          const SizedBox(height: 12),
          Text(l10n.transferIncognitoNote),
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
        if (!_isTv) ...[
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
          () => _sasCompleter?.complete(false),
          autofocus: true,
          key: const Key('transfer-sas-reject'),
        ),
        _button(
          l10n.transferSasMatch,
          () => _sasCompleter?.complete(true),
          key: const Key('transfer-sas-match'),
        ),
      ],
    );
  }

  Widget _previewView(BuildContext context) {
    final l10n = context.l10n;
    final payload = _previewPayload!;
    final plan = _planFor!(_targetProfileId, _applySettings);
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
        Text(l10n.transferPreviewNew(preview.newRows)),
        Text(l10n.transferPreviewUpdated(preview.updatedRows)),
        Text(l10n.transferPreviewExisting(preview.existingRows)),
        Text(l10n.transferPreviewConflicts(preview.conflicts)),
        Text(l10n.transferPreviewRejected(preview.rejected)),
        Text(l10n.transferPreviewSettings(preview.settingsChanged)),
        const SizedBox(height: 12),
        Text(l10n.transferTargetProfile),
        for (final profile in _profiles)
          _button(
            '${profile['name']}${'${profile['id']}' == _targetProfileId ? ' ✓' : ''}',
            () => setState(() => _targetProfileId = '${profile['id']}'),
          ),
        if (!senderExists &&
            _profiles.length < ViewerProfileStore.maxProfiles)
          _button(
            '${l10n.transferCreateProfile('${payload.profile['name']}')}'
            '${_targetProfileId == senderId ? ' ✓' : ''}',
            () => setState(() => _targetProfileId = senderId),
          ),
        Text(l10n.transferProfileNoPin),
        _button(
          '${l10n.transferApplySettings}${_applySettings ? ' ✓' : ''}',
          () => setState(() => _applySettings = !_applySettings),
          key: const Key('transfer-apply-settings'),
        ),
        if (preview.isEmpty && !preview.profileCreated)
          Text(l10n.transferNothing),
        _button(
          l10n.transferCancel,
          () => _previewCompleter?.complete(null),
          autofocus: true,
          key: const Key('transfer-preview-reject'),
        ),
        _button(
          l10n.transferCommit,
          () => _previewCompleter?.complete(
            _planFor!(_targetProfileId, _applySettings),
          ),
          key: const Key('transfer-preview-commit'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(title: Text(l10n.transferTitle)),
      body: switch (_phase) {
        _Phase.choose => _chooseView(context),
        _Phase.hostWaiting => _hostView(context),
        _Phase.sas => _sasView(context),
        _Phase.preview => _previewView(context),
        _Phase.working => Center(
          child: Text(l10n.transferWorking(_progressDone, _progressTotal)),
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
    );
  }
}
