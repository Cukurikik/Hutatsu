import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/app_config.dart';
import '../../core/app_mode.dart';
import '../../core/di/injector.dart';
import '../../core/logging/app_logger.dart';
import '../../core/logging/log_report_service.dart';
import '../../core/logging/support_report.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/app_dialog.dart';
import '../../core/ui/settings_widgets.dart';
import '../../l10n/l10n.dart';

/// Support channel (D12, AY19 canonical — the only SupportScreen):
/// write a bug report, preview exactly what context would ride
/// along, and explicitly consent before any log leaves the device.
/// The consent switch is the wire payload: on = scrubbed log +
/// previewed context upload, off = the note alone uploads (or the
/// user shares/copies text themselves). Upload reuses the existing
/// log-intake Worker through [LogReportService]; a failed or
/// unconfigured upload falls back to sharing — the log file only
/// with consent, otherwise the report text. Incognito on or
/// identity not loaded blocks uploading fail-closed.
class SupportScreen extends StatefulWidget {
  const SupportScreen({
    super.key,
    this.sendOverride,
    this.initialContext,
    this.nowMsOverride,
    this.sendBlockedOverride,
  });

  /// Test seam: replaces the Worker upload.
  final Future<String?> Function(SupportReportDraft draft)? sendOverride;

  /// Test seam: replaces async device-context gathering.
  final SupportContext? initialContext;

  /// Test seam: replaces the wall clock for the cooldown gate.
  final int Function()? nowMsOverride;

  /// Test seam: replaces the incognito/identity send gate.
  final bool? sendBlockedOverride;

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  final TextEditingController _note = TextEditingController();
  SupportCategory _category = SupportCategory.bug;
  bool _includeLogs = false;
  bool _sending = false;
  SupportContext? _context;

  int get _nowMs =>
      widget.nowMsOverride?.call() ?? DateTime.now().millisecondsSinceEpoch;

  @override
  void initState() {
    super.initState();
    _context = widget.initialContext;
    if (_context == null) _loadContext();
    _loadLastSent();
    IncognitoMode.notifier.addListener(_onIncognitoChanged);
  }

  void _onIncognitoChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    IncognitoMode.notifier.removeListener(_onIncognitoChanged);
    _note.dispose();
    super.dispose();
  }

  Future<void> _loadLastSent() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() => _lastSentMs = prefs.getInt('support_last_sent_ms'));
    } catch (_) {
      // Cooldown is anti-spam, not a gate: unreadable prefs send anyway.
    }
  }

  Future<void> _loadContext() async {
    final device = await LogReportService.deviceLabel();
    if (!mounted) return;
    setState(() {
      _context = SupportContext(
        appVersion: kAppVersion,
        build: kAppBuild,
        device: device,
        form: sl.isRegistered<AppMode>() && sl<AppMode>().isTv
            ? 'tv'
            : 'phone',
        locale: Localizations.localeOf(context).toLanguageTag(),
      );
    });
  }

  SupportReportDraft get _draft => SupportReportDraft(
        category: _category,
        note: _note.text,
        includeLogs: _includeLogs,
        context: _context ??
            const SupportContext(
              appVersion: '',
              build: '',
              device: '',
              form: '',
              locale: '',
            ),
      );

  int? _lastSentMs;

  /// Fail-closed: incognito on, or the profile store unregistered /
  /// not loaded for the current user, blocks uploading.
  bool get _sendBlocked =>
      widget.sendBlockedOverride ??
      supportSendBlocked(
        incognitoOn: IncognitoMode.on,
        identityLoaded: sl.isRegistered<ViewerProfileStore>() &&
            sl<ViewerProfileStore>().isLoadedForCurrentUser,
      );

  bool get _canSend =>
      !_sending &&
      !_sendBlocked &&
      _draft.canUpload &&
      SupportSendGate.canSendAt(lastSentMs: _lastSentMs, nowMs: _nowMs);

  String _categoryLabel(BuildContext context, SupportCategory category) {
    final l10n = context.l10n;
    return switch (category) {
      SupportCategory.bug => l10n.supportCategoryBug,
      SupportCategory.crash => l10n.supportCategoryCrash,
      SupportCategory.playback => l10n.supportCategoryPlayback,
      SupportCategory.reader => l10n.supportCategoryReader,
      SupportCategory.other => l10n.supportCategoryOther,
    };
  }

  Future<void> _send() async {
    final draft = _draft;
    if (!draft.canUpload || _sending || _sendBlocked) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _sending = true);
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(context.l10n.sendingReport)));
    String? ref;
    try {
      ref = widget.sendOverride != null
          ? await widget.sendOverride!(draft)
          : await sl<LogReportService>().send(
              note: draft.noteForWorker,
              includeContext: draft.wireIncludeContext,
              includeLog: draft.wireIncludeLog,
            );
    } catch (_) {
      ref = null;
    }
    if (!mounted) return;
    setState(() => _sending = false);
    messenger.clearSnackBars();
    if (ref == null) {
      // Upload unavailable (unconfigured build, offline, blocked
      // network): the share-sheet path so the report is not lost.
      // The log FILE only rides with consent; a note-only report
      // falls back to sharing its text, never the log.
      if (draft.includeLogs) {
        await _shareLogFile(draft);
      } else {
        await _shareText();
      }
      return;
    }
    _lastSentMs = _nowMs;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('support_last_sent_ms', _lastSentMs!);
    } catch (_) {
      // In-memory cooldown above still applies this session.
    }
    if (!mounted) return;
    setState(() {});
    await AppDialog.show<void>(
      context,
      title: context.l10n.reportSent,
      body: Text(context.l10n.reportSentBody(ref)),
      actions: [
        TvAlertAction(
          label: context.l10n.copy,
          onTap: () {
            Clipboard.setData(ClipboardData(text: ref!));
            Navigator.of(context, rootNavigator: true).pop();
          },
        ),
        TvAlertAction(
          label: context.l10n.ok,
          primary: true,
          autofocus: true,
          onTap: () => Navigator.of(context, rootNavigator: true).pop(),
        ),
      ],
    );
  }

  Future<void> _shareLogFile(SupportReportDraft draft) async {
    final file = await AppLogger.instance.exportFile();
    if (!mounted) return;
    if (file == null) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(content: Text(context.l10n.couldNotExportLogs)),
        );
      return;
    }
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        subject: 'Hutatsu logs',
        text: draft.shareText(),
      ),
    );
  }

  Future<void> _shareText() async {
    await SharePlus.instance.share(
      ShareParams(subject: 'Hutatsu support report', text: _draft.shareText()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final contextMap = _draft.context.toMap();
    final cooldown = SupportSendGate.cooldownRemainingSeconds(
      lastSentMs: _lastSentMs,
      nowMs: _nowMs,
    );
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: settingsAppBar(l10n.supportTitle),
      body: ListView(
        padding: const EdgeInsets.only(top: 16, bottom: 30),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(l10n.supportSubtitle, style: AppText.caption),
          ),
          SettingsSectionLabel(l10n.supportCategory, muted: true),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final category in SupportCategory.values)
                  ChoiceChip(
                    label: Text(_categoryLabel(context, category)),
                    selected: _category == category,
                    onSelected: (_) => setState(() => _category = category),
                  ),
              ],
            ),
          ),
          SettingsSectionLabel(l10n.supportNote, muted: true),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _note,
              maxLength: supportNoteMaxLength,
              maxLines: 5,
              minLines: 3,
              style: AppText.body,
              decoration: InputDecoration(
                hintText: l10n.supportNoteHint,
                filled: true,
                fillColor: AppColors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          SettingsSectionLabel(l10n.supportContextTitle, muted: true),
          SettingsCard(
            children: [
              for (final entry in contextMap.entries)
                SettingsTile(
                  icon: Icons.info_outline_rounded,
                  title: entry.key,
                  subtitle: entry.value,
                ),
            ],
          ),
          const SizedBox(height: 12),
          SettingsCard(
            children: [
              SettingsTile(
                icon: Icons.description_outlined,
                title: l10n.supportIncludeLogs,
                subtitle: l10n.supportIncludeLogsBody,
                subtitleMaxLines: null,
                onTap: () => setState(() => _includeLogs = !_includeLogs),
                trailing: Switch.adaptive(
                  value: _includeLogs,
                  activeTrackColor: AppColors.accent,
                  activeThumbColor: AppColors.textPrimary,
                  inactiveTrackColor: AppColors.surface2,
                  inactiveThumbColor: AppColors.textSecondary,
                  onChanged: (v) => setState(() => _includeLogs = v),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: FilledButton(
              onPressed: _canSend ? _send : null,
              child: Text(
                cooldown > 0
                    ? l10n.supportCooldown(cooldown)
                    : l10n.supportSend,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: OutlinedButton(
              onPressed: _shareText,
              child: Text(l10n.supportShareText),
            ),
          ),
        ],
      ),
    );
  }
}
