/// Layar consent izin sensitif Ekstensi
/// Terkelola/plugin (ponsel + TV D-pad).
///
/// Menampilkan izin sensitif manifest secara jujur
/// dan spesifik sebelum pasang/aktifkan; setiap
/// izin sensitif wajib disetujui sendiri-sendiri
/// (tidak ada terima-semua, tidak ada tercentang
/// bawaan), tombol lanjut mati sampai semuanya
/// disetujui, dan Tolak/kembali = tidak ada grant
/// = tidak terpasang/tidak aktif fail-closed.
/// Gate umur tidak ada; hanya identitas belum
/// termuat yang tidak melihat nama plugin maupun
/// daftar izin. Tiap izin menampilkan tujuan,
/// retensi, dan kuota host nyata. Komunitas selalu
/// berlabel belum
/// terverifikasi + karantina ditampilkan apa
/// adanya. Incognito: persetujuan sesi-saja,
/// tidak persist. Cabut persetujuan tersedia bila
/// sudah pernah menyetujui dan langsung
/// menonaktifkan lewat callback pemanggil
/// (penulis store). Nol secret/token/URL/hash
/// ditampilkan; kode arbitrer tidak dijalankan.
///
/// Teks mengikuti pola layar hub deklaratif
/// (Bahasa Indonesia langsung + labelId kemampuan)
/// — kunci l10n baru belum ditambah ronde ini.
library;

import 'package:flutter/material.dart';

import '../../core/hutatsu_plugin/hutatsu_plugin.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_list_focusable.dart';

/// Hasil layar consent: grant eksplisit, tolak
/// (grant null, tidak dicabut), atau cabut
/// persetujuan yang sudah ada.
class SensitiveConsentOutcome {
  const SensitiveConsentOutcome._({
    this.grant,
    this.revoked = false,
  });

  const SensitiveConsentOutcome.granted(
    HutatsuSensitiveConsentGrant grant,
  ) : this._(grant: grant);

  const SensitiveConsentOutcome.rejected() : this._();

  const SensitiveConsentOutcome.revoked()
      : this._(revoked: true);

  final HutatsuSensitiveConsentGrant? grant;
  final bool revoked;

  bool get isGranted => grant != null;
}

/// Dorong layar consent dan kembalikan hasilnya;
/// kembali/tolak = [SensitiveConsentOutcome.rejected].
Future<SensitiveConsentOutcome> showSensitiveConsent(
  BuildContext context, {
  required HutatsuPluginManifest manifest,
  required HutatsuExtensionProvenance provenance,
  int? quarantineUntilWallClockMs,
  required HutatsuPluginGateContext Function()
      contextProvider,
  required String? Function() profileKeyProvider,
  bool isTv = false,
  Listenable? gateListenable,
  HutatsuSensitiveConsentSessionStore? sessionStore,
  bool initiallyConsented = false,
  Future<bool> Function()? onRevoke,
  int Function()? wallClockMs,
  bool quarantineSatisfied = false,
}) async {
  final outcome =
      await Navigator.of(context).push<
          SensitiveConsentOutcome>(
    MaterialPageRoute(
      builder: (_) => SensitiveConsentScreen(
        manifest: manifest,
        provenance: provenance,
        quarantineUntilWallClockMs:
            quarantineUntilWallClockMs,
        contextProvider: contextProvider,
        profileKeyProvider: profileKeyProvider,
        isTv: isTv,
        gateListenable: gateListenable,
        sessionStore: sessionStore,
        initiallyConsented: initiallyConsented,
        onRevoke: onRevoke,
        wallClockMs: wallClockMs,
        quarantineSatisfied: quarantineSatisfied,
      ),
    ),
  );
  return outcome ??
      const SensitiveConsentOutcome.rejected();
}

class SensitiveConsentScreen extends StatefulWidget {
  const SensitiveConsentScreen({
    super.key,
    required this.manifest,
    required this.provenance,
    this.quarantineUntilWallClockMs,
    required this.contextProvider,
    required this.profileKeyProvider,
    this.isTv = false,
    this.gateListenable,
    this.sessionStore,
    this.initiallyConsented = false,
    this.onRevoke,
    this.wallClockMs,
    this.quarantineSatisfied = false,
  });

  final HutatsuPluginManifest manifest;
  final HutatsuExtensionProvenance provenance;
  final int? quarantineUntilWallClockMs;
  final HutatsuPluginGateContext Function()
      contextProvider;
  final String? Function() profileKeyProvider;

  /// Baris fokus D-pad TV bila benar.
  final bool isTv;

  /// Sinyal flip gate (incognito/toggle/profil):
  /// presentasi dibangun ulang dan approvals
  /// dibuang, supaya izin tidak tampil/sah untuk
  /// keadaan profil yang sudah berubah.
  final Listenable? gateListenable;

  /// Grant hasil konfirmasi diingat di memori
  /// sesi (incognito tidak pernah persist).
  final HutatsuSensitiveConsentSessionStore?
      sessionStore;

  /// Profil aktif sudah pernah menyetujui:
  /// tombol cabut ditampilkan bila [onRevoke] ada.
  final bool initiallyConsented;

  /// Cabut persetujuan persisten (penulis store):
  /// true = tercabut, kemampuan langsung nonaktif.
  final Future<bool> Function()? onRevoke;

  final int Function()? wallClockMs;
  final bool quarantineSatisfied;

  @override
  State<SensitiveConsentScreen> createState() =>
      _SensitiveConsentScreenState();
}

class _SensitiveConsentScreenState
    extends State<SensitiveConsentScreen> {
  late HutatsuSensitiveConsentSession _session;
  bool _busy = false;

  int _now() =>
      widget.wallClockMs?.call() ??
      DateTime.now().millisecondsSinceEpoch;

  HutatsuSensitiveConsentSession _newSession() {
    HutatsuPluginGateContext context;
    String? profileKey;
    try {
      context = widget.contextProvider();
      profileKey = widget.profileKeyProvider();
    } catch (_) {
      // Konteks tidak terbaca = fail-closed.
      context = HutatsuPluginGateContext(
        identityLoaded: false,
        isKids: true,
        isIncognito: false,
        adultToggle18: false,
        currentAppVersion: '',
      );
      profileKey = null;
    }
    return HutatsuSensitiveConsentSession(
      presentation:
          HutatsuSensitiveConsentPresentation.evaluate(
        manifest: widget.manifest,
        provenance: widget.provenance,
        quarantineUntilWallClockMs:
            widget.quarantineUntilWallClockMs,
        context: context,
        profileKey: profileKey,
        nowWallClockMs: _now(),
        quarantineSatisfied: widget.quarantineSatisfied,
      ),
      contextProvider: widget.contextProvider,
      profileKeyProvider: widget.profileKeyProvider,
      wallClockMs: _now,
    );
  }

  @override
  void initState() {
    super.initState();
    _session = _newSession();
    widget.gateListenable?.addListener(_gateFlipped);
  }

  @override
  void dispose() {
    widget.gateListenable?.removeListener(_gateFlipped);
    super.dispose();
  }

  void _gateFlipped() {
    if (!mounted) return;
    setState(() => _session = _newSession());
  }

  void _toggle(
    HutatsuPluginCapability capability,
    bool approved,
  ) {
    setState(
      () => _session.setApproved(capability, approved),
    );
  }

  void _reject() {
    _session.reject();
    Navigator.of(context).pop(
      const SensitiveConsentOutcome.rejected(),
    );
  }

  void _confirm() {
    final grant = _session.confirm();
    if (grant == null) {
      // Flip gate di tengah layar: bangun ulang
      // presentasi jujur, jangan beri grant basi.
      setState(() => _session = _newSession());
      return;
    }
    widget.sessionStore?.remember(grant);
    Navigator.of(context).pop(
      SensitiveConsentOutcome.granted(grant),
    );
  }

  Future<void> _revoke() async {
    final onRevoke = widget.onRevoke;
    if (onRevoke == null || _busy) return;
    setState(() => _busy = true);
    var revoked = false;
    try {
      revoked = await onRevoke();
    } catch (_) {
      revoked = false;
    }
    if (!mounted) return;
    if (revoked) {
      widget.sessionStore?.revoke(
        profileKey: _session.presentation.profileKey,
        pluginId: widget.manifest.id,
      );
      Navigator.of(context).pop(
        const SensitiveConsentOutcome.revoked(),
      );
      return;
    }
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final presentation = _session.presentation;
    final blockedIdentity = presentation.block ==
        HutatsuSensitiveConsentBlock.identityNotLoaded;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: const Text('Izin sensitif'),
      ),
      body: _buildBody(presentation),
      // Aksi selalu terlihat (ponsel + TV) walau
      // daftar izin panjang.
      bottomNavigationBar: blockedIdentity
          ? null
          : SafeArea(
              child: Padding(
                padding:
                    const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _busy ? null : _reject,
                            child: const Text('Tolak'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton(
                            onPressed:
                                _session.canConfirm && !_busy
                                    ? _confirm
                                    : null,
                            child: Text(
                              presentation.sessionOnly
                                  ? 'Setujui sesi ini'
                                  : 'Setujui & lanjutkan',
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (widget.initiallyConsented &&
                        widget.onRevoke != null) ...[
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: _busy ? null : _revoke,
                        child: const Text(
                          'Cabut persetujuan & nonaktifkan',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildBody(
    HutatsuSensitiveConsentPresentation presentation,
  ) {
    final block = presentation.block;
    if (block ==
        HutatsuSensitiveConsentBlock.identityNotLoaded) {
      // Nama + izin sensitif tidak tampil sebelum
      // identitas termuat; pesan generik saja.
      const message =
          'Profil belum termuat. Coba lagi '
          'setelah profil siap.';
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                message,
                textAlign: TextAlign.center,
                style: AppText.body,
              ),
              const SizedBox(height: 16),
              FilledButton(
                autofocus: widget.isTv,
                onPressed: _reject,
                child: const Text('Tutup'),
              ),
            ],
          ),
        ),
      );
    }

    final permissions =
        presentation.sensitivePermissions;
    final quarantineUntil =
        presentation.quarantineUntilWallClockMs;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
      children: [
        Text(
          presentation.visibleName ?? '',
          style: AppText.headline,
        ),
        const SizedBox(height: 4),
        Text(
          'Versi ${widget.manifest.version} · '
          '${presentation.provenanceLabel}',
          style: AppText.caption,
        ),
        const SizedBox(height: 4),
        Text(
          'Persetujuan hanya untuk profil aktif dan '
          'manifest versi ini; profil lain wajib '
          'menyetujui sendiri.',
          style: AppText.caption,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (presentation.isCommunityUnverified)
              const Chip(
                label: Text('Belum terverifikasi'),
                visualDensity: VisualDensity.compact,
              ),
            if (widget.manifest.nsfw)
              const Chip(
                label: Text('18+'),
                visualDensity: VisualDensity.compact,
              ),
            if (presentation.sessionOnly)
              const Chip(
                label: Text('Incognito · sesi ini saja'),
                visualDensity: VisualDensity.compact,
              ),
          ],
        ),
        if (presentation.isCommunityUnverified) ...[
          const SizedBox(height: 12),
          Text(
            quarantineUntil == null
                ? 'Ekstensi komunitas wajib masa '
                    'karantina; karantina belum '
                    'ditetapkan, jadi belum bisa '
                    'dipasang/diaktifkan.'
                : 'Ekstensi komunitas dalam masa '
                    'karantina sampai '
                    '${DateTime.fromMillisecondsSinceEpoch(quarantineUntil).toLocal()}'
                    '; selama karantina kemampuannya '
                    'ditahan host.',
            style: AppText.body,
          ),
        ],
        if (presentation.sessionOnly) ...[
          const SizedBox(height: 12),
          Text(
            'Mode incognito: persetujuan hanya '
            'berlaku untuk sesi ini dan tidak '
            'disimpan. Pemasangan persisten tetap '
            'diblokir selama incognito.',
            style: AppText.body,
          ),
        ],
        const SizedBox(height: 16),
        if (permissions.isEmpty)
          Text(
            'Ekstensi ini tidak meminta izin '
            'sensitif.',
            style: AppText.body,
          )
        else ...[
          Text(
            'Setujui setiap izin sensitif satu per '
            'satu. Tidak ada tombol terima semua; '
            'menolak satu izin berarti ekstensi '
            'tidak dipasang/diaktifkan.',
            style: AppText.body,
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < permissions.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            _permissionRow(permissions[i], i == 0),
          ],
        ],
        if (permissions.isNotEmpty) ...[
          const SizedBox(height: 16),
          // Retensi + kuota nyata sekali untuk semua
          // izin di atas, bukan diulang per baris.
          Text(
            permissions.first.retentionId,
            style: AppText.caption,
          ),
          const SizedBox(height: 4),
          Text(
            permissions.first.quotaId,
            style: AppText.caption,
          ),
        ],
        if (presentation
            .nonSensitiveCapabilities.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Izin lain (tidak sensitif): '
            '${presentation.nonSensitiveCapabilities.map((c) => c.labelId).join(', ')}',
            style: AppText.caption,
          ),
        ],
      ],
    );
  }

  Widget _permissionRow(
    HutatsuSensitivePermissionInfo info,
    bool first,
  ) {
    final approved =
        _session.isApproved(info.capability);
    final content = Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 20,
        vertical: 16,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(info.labelId, style: AppText.headline),
                const SizedBox(height: 3),
                Text(
                  '${info.purposeId} ${info.riskId}',
                  style: AppText.caption,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          // TV: baris TvListFocusable yang memegang
          // fokus D-pad; Switch hanya indikator
          // supaya fokus tidak dobel.
          Focus(
            canRequestFocus: !widget.isTv,
            child: Switch(
              value: approved,
              onChanged: (value) =>
                  _toggle(info.capability, value),
            ),
          ),
        ],
      ),
    );
    if (widget.isTv) {
      return TvListFocusable(
        autofocus: first,
        semanticLabel:
            '${info.labelId}. ${info.purposeId} '
            '${info.riskId}',
        onTap: () =>
            _toggle(info.capability, !approved),
        child: content,
      );
    }
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => _toggle(info.capability, !approved),
      child: content,
    );
  }
}
