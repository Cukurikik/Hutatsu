import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/app_config.dart';
import '../../core/di/injector.dart';
import '../../core/logging/app_logger.dart';
import '../../core/logging/crash_reports.dart';
import '../../core/logging/log_report_service.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/support/support_report.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/settings_widgets.dart';

/// Sends one report; returns the short reference to quote, or null
/// when it could not be sent. Injectable for tests.
typedef SupportSender = Future<String?> Function({
  required String note,
  required bool includeContext,
  required bool includeLog,
});

/// D12 support channel: report a bug from inside the app, with the
/// version/device context shown BEFORE anything is sent and included
/// only when the user turns it on for that report. The diagnostic log
/// has its own toggle (default off). Crash reporting has its own
/// explicit consent switch (default off, per owner+profile).
///
/// Fail-closed: incognito on or identity not loaded blocks sending
/// and consent changes (revoking consent stays possible in
/// incognito). Nothing here ever attaches a token, a title, a search
/// query or an account id — see `support_report.dart`.
///
/// Text is literal English like the D3 personal-setup page: l10n is
/// another round's territory; localisation is a recorded follow-up.
class SupportScreen extends StatefulWidget {
  const SupportScreen({
    super.key,
    this.contextOverride,
    this.storeOverride,
    this.senderOverride,
    this.deviceLabelLoader,
    this.crashApplyOverride,
  });

  final SupportContext? contextOverride;
  final SupportStore? storeOverride;
  final SupportSender? senderOverride;
  final Future<String> Function()? deviceLabelLoader;
  final Future<void> Function(bool consented)? crashApplyOverride;

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  final TextEditingController _note = TextEditingController();
  bool _includeContext = false;
  bool _includeLog = false;
  bool _sending = false;
  String? _status;
  String? _sentRef;
  String _deviceLabel = '…';

  SupportContext get _ctx =>
      widget.contextOverride ??
      productionSupportContext(
        profiles: sl.isRegistered<ViewerProfileStore>()
            ? sl<ViewerProfileStore>()
            : null,
      );

  SupportStore get _store => widget.storeOverride ?? SupportStore(_ctx);

  String get _versionLabel =>
      kAppBuild.isEmpty ? 'v$kAppVersion' : 'v$kAppVersion+$kAppBuild';

  @override
  void initState() {
    super.initState();
    (widget.deviceLabelLoader ?? LogReportService.deviceLabel)().then((v) {
      if (mounted) setState(() => _deviceLabel = v);
    });
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<String?> _sendViaService({
    required String note,
    required bool includeContext,
    required bool includeLog,
  }) async {
    if (!sl.isRegistered<LogReportService>()) return null;
    final reporter = sl<LogReportService>();
    if (!reporter.configured) return null;
    return reporter.send(
      note: note,
      includeContext: includeContext,
      includeLog: includeLog,
    );
  }

  Future<void> _send() async {
    final ctx = _ctx;
    final store = _store;
    if (ctx.block != SupportBlock.none || _sending) return;
    final wait = store.cooldownRemaining(DateTime.now());
    if (wait > Duration.zero) {
      setState(
        () => _status =
            'Please wait ${wait.inSeconds + 1}s before sending another report.',
      );
      return;
    }
    final identityAtStart = ctx.identityOf();
    final note = sanitizeSupportNote(_note.text);
    setState(() {
      _sending = true;
      _status = null;
      _sentRef = null;
    });
    final ref = await (widget.senderOverride ?? _sendViaService)(
      note: note,
      includeContext: _includeContext,
      includeLog: _includeLog,
    );
    if (!mounted) return;
    // Identity changed (or incognito flipped on) while sending: do not
    // attribute the send to whoever is active now, and do not start
    // their cooldown.
    final stillSame =
        ctx.block == SupportBlock.none && ctx.identityOf() == identityAtStart;
    if (ref != null && stillSame) await store.markSent(DateTime.now());
    if (!mounted) return;
    setState(() {
      _sending = false;
      _sentRef = ref;
      _status = ref != null
          ? 'Report sent. Quote this code: $ref'
          : 'Could not send. Check your connection, or share the log file instead.';
    });
  }

  Future<void> _shareLogFile() async {
    final file = await AppLogger.instance.exportFile();
    if (!mounted) return;
    if (file == null) {
      setState(() => _status = 'Could not export the log file.');
      return;
    }
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path)], subject: 'Hutatsu logs'),
    );
  }

  Future<void> _setCrashConsent(bool value) async {
    final store = _store;
    final saved = await store.setCrashConsent(value);
    if (!mounted) return;
    if (!saved) {
      setState(
        () => _status =
            'That choice could not be saved right now. Nothing was changed.',
      );
      return;
    }
    await (widget.crashApplyOverride ?? CrashReports.applyConsent)(
      store.crashConsent,
    );
    if (mounted) setState(() => _status = null);
  }

  Widget _switchRow({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) {
    return SettingsTile(
      icon: icon,
      title: title,
      subtitle: subtitle,
      subtitleMaxLines: null,
      trailing: Switch.adaptive(
        value: value,
        activeTrackColor: AppColors.accent,
        activeThumbColor: AppColors.textPrimary,
        inactiveTrackColor: AppColors.surface2,
        inactiveThumbColor: AppColors.textSecondary,
        onChanged: onChanged,
      ),
      onTap: onChanged == null ? null : () => onChanged(!value),
    );
  }

  @override
  Widget build(BuildContext context) {
    final block = _ctx.block;
    final blocked = block != SupportBlock.none;
    final crashConsent = _store.crashConsent;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: settingsAppBar('Support'),
      body: ListView(
        padding: const EdgeInsets.only(top: 8, bottom: 30),
        children: [
          const SettingsSectionLabel('Report a bug', first: true, muted: true),
          if (blocked)
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 0, 22, 12),
              child: Text(
                block == SupportBlock.incognito
                    ? 'Incognito is on, so reports and crash collection '
                          'stay off. Turn incognito off to send a report.'
                    : 'Your profile is still loading, so sending stays '
                          'off until it is ready.',
                style: AppText.body.copyWith(color: AppColors.warning),
              ),
            ),
          SettingsCard(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                child: Text(
                  'Describe what happened. Only what you type here is '
                  'sent, plus anything you switch on below. Your '
                  'account, what you watch or read, and your searches '
                  'are never attached.',
                  style: AppText.body.copyWith(
                    color: AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
                child: TextField(
                  controller: _note,
                  maxLength: 200,
                  maxLines: 3,
                  enabled: !blocked && !_sending,
                  style: AppText.body,
                  decoration: const InputDecoration(
                    hintText: 'What went wrong?',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              _switchRow(
                icon: Icons.phone_android_rounded,
                title: 'Include version & device',
                subtitle:
                    '$_versionLabel · $_deviceLabel, plus form factor, '
                    'mode and source counts. Nothing else.',
                value: _includeContext,
                onChanged: blocked
                    ? null
                    : (v) => setState(() => _includeContext = v),
              ),
              _switchRow(
                icon: Icons.description_outlined,
                title: 'Include diagnostic log',
                subtitle:
                    'The in-app log, with tokens, emails and link '
                    'queries stripped before sending.',
                value: _includeLog,
                onChanged: blocked
                    ? null
                    : (v) => setState(() => _includeLog = v),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FilledButton.icon(
                      onPressed: blocked || _sending ? null : _send,
                      icon: const Icon(Icons.bug_report_outlined),
                      label: Text(_sending ? 'Sending…' : 'Send report'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: blocked ? null : _shareLogFile,
                      icon: const Icon(Icons.share_outlined),
                      label: const Text('Share log file instead'),
                    ),
                    if (_status != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        _status!,
                        style: AppText.body.copyWith(
                          color: AppColors.textSecondary,
                          height: 1.4,
                        ),
                      ),
                    ],
                    if (_sentRef != null) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () =>
                            Clipboard.setData(ClipboardData(text: _sentRef!)),
                        icon: const Icon(Icons.copy_rounded),
                        label: Text('Copy code $_sentRef'),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SettingsSectionLabel('Crash reports', muted: true),
          SettingsCard(
            children: [
              _switchRow(
                icon: Icons.car_crash_outlined,
                title: 'Send crash reports',
                subtitle:
                    'Off unless you turn it on. When on, a crash sends '
                    'the error and stack trace with mode, source type, '
                    'boot stage and screen name — never your account, '
                    'titles or searches. Incognito always pauses it.',
                value: crashConsent,
                // Revoking stays possible in incognito; granting does not.
                onChanged: block == SupportBlock.identityNotLoaded
                    ? null
                    : (v) {
                        if (v && blocked) {
                          setState(
                            () => _status =
                                'Turn incognito off before enabling crash reports.',
                          );
                          return;
                        }
                        _setCrashConsent(v);
                      },
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 14, 22, 0),
            child: Text(
              'App $_versionLabel · $_deviceLabel',
              style: AppText.caption.copyWith(color: AppColors.textTertiary),
            ),
          ),
        ],
      ),
    );
  }
}
