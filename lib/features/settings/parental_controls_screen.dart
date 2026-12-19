import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/di/injector.dart';
import '../../core/parental/parental_admin_gate.dart';
import '../../core/parental/parental_controls.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/app_dialog.dart';
import '../../core/ui/settings_widgets.dart';
import '../../l10n/l10n.dart';

/// Parental-controls settings surface (B18 UI wiring).
///
/// Edits the local per-profile [ParentalPolicy] foundation: default
/// off/opt-in, parent PIN (PBKDF2 verifier), daily limit, allowed
/// window, whitelist switch, age gate, download/extension blocks,
/// and the local aggregate day report (counts only, no titles).
///
/// Fail-closed: only a loaded adult profile may view or change a
/// policy ([parentalAdminBlock]); Kids/incognito/unloaded identity
/// see a locked message and nothing else. When a parent PIN is
/// installed for the target profile, edits stay locked until it is
/// verified for this screen session. Every save re-checks the gate
/// and the PIN state at write time, not only at build time.
///
/// Honest scope: values shown are exactly the stored policy values
/// (no invented presets/defaults). Watch-time enforcement in the
/// player/reader is not wired yet; the download/extension seams
/// from the foundation are what enforce today.
class ParentalControlsScreen extends StatefulWidget {
  const ParentalControlsScreen({super.key, this.store, this.profileStore});

  /// Test seams; production resolves both from the injector.
  final ParentalControlsStore? store;
  final ViewerProfileStore? profileStore;

  @override
  State<ParentalControlsScreen> createState() =>
      _ParentalControlsScreenState();
}

class _ParentalControlsScreenState extends State<ParentalControlsScreen> {
  String? _targetId;

  /// Targets whose parent PIN was verified in this screen session.
  /// Switching target never carries an unlock across profiles.
  final Set<String> _unlockedTargets = {};
  bool _busy = false;

  ParentalControlsStore get _store =>
      widget.store ?? sl<ParentalControlsStore>();
  ViewerProfileStore get _profiles =>
      widget.profileStore ?? sl<ViewerProfileStore>();

  List<ViewerProfile> get _profileList {
    final profiles = _profiles.profiles;
    return profiles.isEmpty ? [_profiles.activeProfile] : profiles;
  }

  String get _target {
    final list = _profileList;
    final chosen = _targetId;
    if (chosen != null && list.any((p) => p.id.value == chosen)) {
      return chosen;
    }
    // Default to the first Kids profile (the usual subject), else
    // the active profile. The parent can switch target explicitly.
    for (final profile in list) {
      if (profile.isKids) return profile.id.value;
    }
    return _profiles.activeProfile.id.value;
  }

  ParentalAdminBlock? _blockFor(String targetId) => parentalAdminBlock(
    identityLoaded: _profiles.isLoadedForCurrentUser,
    actorIsKids: _profiles.activeProfile.isKids,
    incognito: IncognitoMode.on,
    dataProfileId: _profiles.dataProfileId.value,
    targetProfileId: targetId,
  );

  /// PIN state for [targetId]: (verifier, malformed). A malformed
  /// verifier reads as locked forever on this surface, never as
  /// "no PIN, come in".
  (ParentalPinVerifier?, bool) _pinState(String targetId) {
    try {
      return (_store.pinFor(targetId), false);
    } catch (_) {
      return (null, true);
    }
  }

  bool _pinLocked(String targetId) {
    final (verifier, malformed) = _pinState(targetId);
    if (malformed) return true;
    return verifier != null && !_unlockedTargets.contains(targetId);
  }

  /// Apply [edit] to the *currently stored* policy for [targetId]
  /// after re-checking the admin gate and PIN lock at write time.
  /// Editing from a fresh read (not the build-time snapshot) means
  /// a whitelist or limit changed while a dialog was open is never
  /// silently overwritten by a stale copy. Returns false when
  /// refused.
  Future<bool> _save(
    String targetId,
    ParentalPolicy Function(ParentalPolicy current) edit,
  ) async {
    if (_busy || _blockFor(targetId) != null || _pinLocked(targetId)) {
      return false;
    }
    setState(() => _busy = true);
    try {
      await _store.savePolicy(targetId, edit(_store.policyFor(targetId)));
      return true;
    } catch (_) {
      if (mounted) _toast(context.l10n.parentalInvalidValue);
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Switch _switch(bool value, ValueChanged<bool>? onChanged) => Switch.adaptive(
    value: value,
    activeTrackColor: AppColors.accent,
    activeThumbColor: AppColors.textPrimary,
    inactiveTrackColor: AppColors.surface2,
    inactiveThumbColor: AppColors.textSecondary,
    onChanged: onChanged,
  );

  String _formatMinute(int minute) =>
      '${(minute ~/ 60).toString().padLeft(2, '0')}:'
      '${(minute % 60).toString().padLeft(2, '0')}';

  int? _parseMinute(String raw) {
    final match = RegExp(r'^([0-9]{1,2}):([0-9]{2})$').firstMatch(raw.trim());
    if (match == null) return null;
    final hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    if (hour > 23 || minute > 59) return null;
    return hour * 60 + minute;
  }

  Future<void> _editDailyLimit(String targetId, ParentalPolicy policy) async {
    var text = policy.dailyLimitMinutes?.toString() ?? '';
    // (action, text): 'clear' removes the cap, 'save' parses text.
    final result = await AppDialog.show<(String, String)>(
      context,
      title: context.l10n.parentalDailyLimit,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l10n.parentalDailyLimitHint, style: AppText.caption),
          const SizedBox(height: 12),
          _DialogTextField(
            initialText: text,
            autofocus: true,
            keyboardType: TextInputType.number,
            digitsOnly: true,
            labelText: context.l10n.parentalMinutesPerDay,
            onChanged: (v) => text = v,
          ),
        ],
      ),
      actions: [
        TvAlertAction(
          label: context.l10n.parentalRemoveLimit,
          onTap: () => Navigator.of(context).pop(('clear', '')),
        ),
        TvAlertAction(
          label: context.l10n.cancel,
          onTap: () => Navigator.of(context).pop(),
        ),
        TvAlertAction(
          label: context.l10n.save,
          primary: true,
          onTap: () => Navigator.of(context).pop(('save', text)),
        ),
      ],
    );
    if (result == null || !mounted) return;
    if (result.$1 == 'clear') {
      await _save(targetId, (c) => c.copyWith(dailyLimitMinutes: null));
      return;
    }
    final minutes = int.tryParse(result.$2.trim());
    // Same bound the stored-policy decoder accepts (0..1440);
    // anything else changes nothing.
    if (minutes == null || minutes < 0 || minutes > 1440) {
      _toast(context.l10n.parentalInvalidValue);
      return;
    }
    await _save(targetId, (c) => c.copyWith(dailyLimitMinutes: minutes));
  }

  Future<void> _editWindow(String targetId, ParentalPolicy policy) async {
    var startText = policy.windowStartMinute == null
        ? ''
        : _formatMinute(policy.windowStartMinute!);
    var endText = policy.windowEndMinute == null
        ? ''
        : _formatMinute(policy.windowEndMinute!);
    final result = await AppDialog.show<(String, String, String)>(
      context,
      title: context.l10n.parentalWindow,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l10n.parentalWindowHint, style: AppText.caption),
          const SizedBox(height: 12),
          _DialogTextField(
            initialText: startText,
            autofocus: true,
            keyboardType: TextInputType.datetime,
            labelText: context.l10n.parentalWindowStart,
            hintText: 'HH:MM',
            onChanged: (v) => startText = v,
          ),
          const SizedBox(height: 12),
          _DialogTextField(
            initialText: endText,
            keyboardType: TextInputType.datetime,
            labelText: context.l10n.parentalWindowEnd,
            hintText: 'HH:MM',
            onChanged: (v) => endText = v,
          ),
        ],
      ),
      actions: [
        TvAlertAction(
          label: context.l10n.parentalRemoveWindow,
          onTap: () => Navigator.of(context).pop(('clear', '', '')),
        ),
        TvAlertAction(
          label: context.l10n.cancel,
          onTap: () => Navigator.of(context).pop(),
        ),
        TvAlertAction(
          label: context.l10n.save,
          primary: true,
          onTap: () =>
              Navigator.of(context).pop(('save', startText, endText)),
        ),
      ],
    );
    if (result == null || !mounted) return;
    if (result.$1 == 'clear') {
      await _save(
        targetId,
        (c) => c.copyWith(windowStartMinute: null, windowEndMinute: null),
      );
      return;
    }
    final start = _parseMinute(result.$2);
    final end = _parseMinute(result.$3);
    // start == end is malformed in the stored policy, never
    // "all day"; refuse it here instead of saving a strictest
    // decode later.
    if (start == null || end == null || start == end) {
      _toast(context.l10n.parentalInvalidValue);
      return;
    }
    await _save(
      targetId,
      (c) => c.copyWith(windowStartMinute: start, windowEndMinute: end),
    );
  }

  Future<void> _editAgeGate(String targetId, ParentalPolicy policy) async {
    final l10n = context.l10n;
    String label(ParentalAgeRating? rating) => switch (rating) {
      null => l10n.parentalNoAgeGate,
      ParentalAgeRating.all => l10n.parentalAgeAll,
      _ => '${l10n.parentalAgeUpTo} ${rating.years}',
    };
    // Wrapped so "no gate" (null) is distinguishable from cancel.
    final result = await AppDialog.show<(ParentalAgeRating?,)>(
      context,
      title: l10n.parentalAgeGate,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final rating in <ParentalAgeRating?>[
            null,
            ParentalAgeRating.all,
            ParentalAgeRating.seven,
            ParentalAgeRating.thirteen,
            ParentalAgeRating.sixteen,
            ParentalAgeRating.eighteen,
          ])
            ListTile(
              title: Text(label(rating)),
              trailing: policy.maxAgeRating == rating
                  ? Icon(Icons.check_rounded, color: AppColors.accent)
                  : null,
              onTap: () => Navigator.of(context).pop((rating,)),
            ),
        ],
      ),
      actions: [
        TvAlertAction(
          label: l10n.cancel,
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
    );
    if (result == null || !mounted) return;
    await _save(targetId, (c) => c.copyWith(maxAgeRating: result.$1));
  }

  Future<void> _enterPin(String targetId) async {
    if (_busy) return;
    final (verifier, malformed) = _pinState(targetId);
    if (malformed || verifier == null) {
      _toast(context.l10n.parentalPinLocked);
      return;
    }
    var pinText = '';
    final pin = await AppDialog.show<String>(
      context,
      title: context.l10n.parentalPinEnter,
      body: _DialogTextField(
        autofocus: true,
        obscureText: true,
        keyboardType: TextInputType.number,
        digitsOnly: true,
        labelText: context.l10n.parentalPin,
        onChanged: (v) => pinText = v,
      ),
      actions: [
        TvAlertAction(
          label: context.l10n.cancel,
          onTap: () => Navigator.of(context).pop(),
        ),
        TvAlertAction(
          label: context.l10n.parentalPinUnlock,
          primary: true,
          onTap: () => Navigator.of(context).pop(pinText),
        ),
      ],
    );
    if (pin == null || !mounted || _busy) return;
    if (_blockFor(targetId) != null) return;
    // Re-read at verify time: a verifier changed while the dialog
    // was open (new PIN, fresh attempts) must not be overwritten
    // by this stale snapshot, which would reset the rate limit.
    final (current, currentMalformed) = _pinState(targetId);
    if (currentMalformed || current == null) {
      _toast(context.l10n.parentalPinLocked);
      return;
    }
    setState(() => _busy = true);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final outcome = await current.verify(pin, nowMs);
    // Persist attempt counting/lockout even on failure, so the
    // rate limit survives restarts.
    try {
      await _store.savePin(targetId, outcome.verifier);
    } catch (_) {
      // A failed persist must not unlock anything.
      if (mounted) {
        setState(() => _busy = false);
        _toast(context.l10n.parentalPinLocked);
      }
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    // Gate may have closed during verification (profile switch,
    // incognito): attempt counting above still persisted, but the
    // unlock must not land for a now-blocked actor.
    if (outcome.ok && _blockFor(targetId) == null) {
      setState(() => _unlockedTargets.add(targetId));
    } else if (outcome.verifier.lockedUntilMs > nowMs) {
      _toast(context.l10n.parentalPinLocked);
    } else {
      _toast(context.l10n.wrongPin);
    }
  }

  Future<void> _setPin(String targetId) async {
    if (_busy || _blockFor(targetId) != null || _pinLocked(targetId)) {
      return;
    }
    var newText = '';
    var confirmText = '';
    final result = await AppDialog.show<(String, String)>(
      context,
      title: context.l10n.parentalPinSet,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(context.l10n.parentalPinFormat, style: AppText.caption),
          const SizedBox(height: 12),
          _DialogTextField(
            autofocus: true,
            obscureText: true,
            keyboardType: TextInputType.number,
            digitsOnly: true,
            labelText: context.l10n.parentalPin,
            onChanged: (v) => newText = v,
          ),
          const SizedBox(height: 12),
          _DialogTextField(
            obscureText: true,
            keyboardType: TextInputType.number,
            digitsOnly: true,
            labelText: context.l10n.confirmProfilePin,
            onChanged: (v) => confirmText = v,
          ),
        ],
      ),
      actions: [
        TvAlertAction(
          label: context.l10n.cancel,
          onTap: () => Navigator.of(context).pop(),
        ),
        TvAlertAction(
          label: context.l10n.save,
          primary: true,
          onTap: () =>
              Navigator.of(context).pop((newText, confirmText)),
        ),
      ],
    );
    if (result == null || !mounted) return;
    if (!ParentalPinVerifier.isValidPinFormat(result.$1)) {
      _toast(context.l10n.parentalPinFormat);
      return;
    }
    if (result.$1 != result.$2) {
      _toast(context.l10n.pinMismatch);
      return;
    }
    if (_busy || _blockFor(targetId) != null || _pinLocked(targetId)) {
      return;
    }
    setState(() => _busy = true);
    try {
      final verifier = await ParentalPinVerifier.create(result.$1);
      // Re-check after the derive await, before persisting: a gate
      // that closed meanwhile must not receive a new PIN.
      if (_blockFor(targetId) != null || _pinLocked(targetId)) return;
      await _store.savePin(targetId, verifier);
    } catch (_) {
      if (mounted) _toast(context.l10n.parentalInvalidValue);
      return;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted && _blockFor(targetId) == null) {
      setState(() => _unlockedTargets.add(targetId));
    }
  }

  String _blockReasonLabel(ParentalBlock block) {
    final l10n = context.l10n;
    return switch (block) {
      ParentalBlock.identityNotLoaded => l10n.parentalReasonIdentity,
      ParentalBlock.outsideAllowedWindow => l10n.parentalReasonWindow,
      ParentalBlock.dailyLimitReached => l10n.parentalReasonDailyLimit,
      ParentalBlock.ageGate => l10n.parentalReasonAgeGate,
      ParentalBlock.notWhitelisted => l10n.parentalReasonWhitelist,
      ParentalBlock.downloadsBlocked => l10n.parentalReasonDownloads,
      ParentalBlock.extensionsBlocked => l10n.parentalReasonExtensions,
    };
  }

  Widget _profileSelector(String targetId) {
    return SettingsCard(
      children: [
        for (final profile in _profileList)
          SettingsTile(
            icon: profile.isKids
                ? Icons.child_care_outlined
                : Icons.person_outline,
            title: profile.name,
            subtitle: profile.isKids
                ? context.l10n.parentalKidsProfile
                : context.l10n.profile,
            trailing: profile.id.value == targetId
                ? Icon(Icons.check_rounded, color: AppColors.accent)
                : null,
            onTap: () => setState(() => _targetId = profile.id.value),
          ),
      ],
    );
  }

  Widget _lockedBody(String targetId, {required bool malformed}) {
    final l10n = context.l10n;
    return ListView(
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      children: [
        _profileSelector(targetId),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 12),
          child: Text(
            malformed ? l10n.parentalPinLocked : l10n.parentalPinRequired,
            style: AppText.caption,
          ),
        ),
        if (!malformed)
          SettingsCard(
            children: [
              SettingsTile(
                autofocus: true,
                icon: Icons.lock_outline,
                title: l10n.parentalPinEnter,
                onTap: () => unawaited(_enterPin(targetId)),
              ),
            ],
          ),
      ],
    );
  }

  Widget _editorBody(String targetId, ParentalPolicy policy) {
    final l10n = context.l10n;
    final (verifier, _) = _pinState(targetId);
    final hasPin = verifier != null;
    final reports = [..._store.reportsFor(targetId)]
      ..sort((a, b) => b.dayKey.compareTo(a.dayKey));
    final limit = policy.dailyLimitMinutes;
    final windowStart = policy.windowStartMinute;
    final windowEnd = policy.windowEndMinute;
    final age = policy.maxAgeRating;

    void save(ParentalPolicy Function(ParentalPolicy) edit) =>
        unawaited(_save(targetId, edit));

    return ListView(
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      children: [
        _profileSelector(targetId),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
          child: Text(l10n.parentalControlsBlurb, style: AppText.caption),
        ),
        SettingsCard(
          children: [
            SettingsTile(
              autofocus: true,
              icon: Icons.family_restroom_outlined,
              title: l10n.parentalControlsTitle,
              subtitle: hasPin
                  ? l10n.parentalControlsSubtitle
                  : l10n.parentalNoPinWarning,
              subtitleMaxLines: null,
              onTap: () => save((c) => c.copyWith(enabled: !c.enabled)),
              trailing: _switch(
                policy.enabled,
                (v) => save((c) => c.copyWith(enabled: v)),
              ),
            ),
            SettingsTile(
              icon: Icons.timer_outlined,
              title: l10n.parentalDailyLimit,
              subtitle: limit == null
                  ? l10n.parentalNoLimit
                  : '$limit ${l10n.parentalMinutesPerDay}',
              onTap: () => unawaited(_editDailyLimit(targetId, policy)),
            ),
            SettingsTile(
              icon: Icons.schedule_outlined,
              title: l10n.parentalWindow,
              subtitle: windowStart == null || windowEnd == null
                  ? l10n.parentalWindowAnyTime
                  : '${_formatMinute(windowStart)}–'
                        '${_formatMinute(windowEnd)}',
              onTap: () => unawaited(_editWindow(targetId, policy)),
            ),
            SettingsTile(
              icon: Icons.playlist_add_check_outlined,
              title: l10n.parentalWhitelist,
              subtitle:
                  '${l10n.parentalWhitelistSubtitle} '
                  '${l10n.parentalWhitelistTitles}: '
                  '${policy.whitelistTitleIds.length} · '
                  '${l10n.parentalWhitelistSources}: '
                  '${policy.whitelistSourceIds.length}',
              subtitleMaxLines: null,
              onTap: () => save(
                (c) => c.copyWith(whitelistEnabled: !c.whitelistEnabled),
              ),
              trailing: _switch(
                policy.whitelistEnabled,
                (v) => save((c) => c.copyWith(whitelistEnabled: v)),
              ),
            ),
            SettingsTile(
              icon: Icons.verified_user_outlined,
              title: l10n.parentalAgeGate,
              subtitle: switch (age) {
                null => l10n.parentalNoAgeGate,
                ParentalAgeRating.all => l10n.parentalAgeAll,
                _ => '${l10n.parentalAgeUpTo} ${age.years}',
              },
              onTap: () => unawaited(_editAgeGate(targetId, policy)),
            ),
            SettingsTile(
              icon: Icons.download_outlined,
              title: l10n.parentalBlockDownloads,
              onTap: () =>
                  save((c) => c.copyWith(blockDownloads: !c.blockDownloads)),
              trailing: _switch(
                policy.blockDownloads,
                (v) => save((c) => c.copyWith(blockDownloads: v)),
              ),
            ),
            SettingsTile(
              icon: Icons.extension_outlined,
              title: l10n.parentalBlockExtensions,
              onTap: () => save(
                (c) => c.copyWith(blockExtensions: !c.blockExtensions),
              ),
              trailing: _switch(
                policy.blockExtensions,
                (v) => save((c) => c.copyWith(blockExtensions: v)),
              ),
            ),
            SettingsTile(
              icon: Icons.assessment_outlined,
              title: l10n.parentalReport,
              subtitle: l10n.parentalReportSubtitle,
              subtitleMaxLines: null,
              onTap: () =>
                  save((c) => c.copyWith(reportEnabled: !c.reportEnabled)),
              trailing: _switch(
                policy.reportEnabled,
                (v) => save((c) => c.copyWith(reportEnabled: v)),
              ),
            ),
            SettingsTile(
              icon: Icons.pin_outlined,
              title: hasPin ? l10n.parentalPinChange : l10n.parentalPinSet,
              subtitle: l10n.parentalPinFormat,
              onTap: () => unawaited(_setPin(targetId)),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
          child: Text(l10n.parentalReport, style: AppText.title),
        ),
        if (reports.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
            child: Text(l10n.parentalReportEmpty, style: AppText.caption),
          )
        else
          SettingsCard(
            children: [
              for (final report in reports)
                SettingsTile(
                  icon: Icons.calendar_today_outlined,
                  title: report.dayKey,
                  subtitle:
                      '${report.minutesUsed} ${l10n.parentalMinutesPerDay} · '
                      '${report.sessions} ${l10n.parentalReportSessions}'
                      '${report.blocked.isEmpty ? '' : ' · ${l10n.parentalReportBlocked}: ${report.blocked.entries.map((e) => '${_blockReasonLabel(e.key)} ×${e.value}').join(', ')}'}',
                  subtitleMaxLines: null,
                ),
            ],
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        _profiles.active,
        _profiles.revision,
        IncognitoMode.notifier,
      ]),
      builder: (context, _) {
        final targetId = _target;
        final block = _blockFor(targetId);
        return Scaffold(
          backgroundColor: AppColors.bg,
          appBar: settingsAppBar(context.l10n.parentalControlsTitle),
          body: block != null
              ? Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    context.l10n.parentalAdminBlocked,
                    style: AppText.caption,
                  ),
                )
              : _pinLocked(targetId)
              ? _lockedBody(targetId, malformed: _pinState(targetId).$2)
              : _editorBody(targetId, _store.policyFor(targetId)),
        );
      },
    );
  }
}

/// Dialog text field that owns its controller: disposing a
/// controller as soon as the dialog future completes races the
/// route exit animation, which still rebuilds the field.
class _DialogTextField extends StatefulWidget {
  const _DialogTextField({
    required this.labelText,
    required this.onChanged,
    this.initialText = '',
    this.hintText,
    this.autofocus = false,
    this.obscureText = false,
    this.digitsOnly = false,
    this.keyboardType,
  });

  final String labelText;
  final ValueChanged<String> onChanged;
  final String initialText;
  final String? hintText;
  final bool autofocus;
  final bool obscureText;
  final bool digitsOnly;
  final TextInputType? keyboardType;

  @override
  State<_DialogTextField> createState() => _DialogTextFieldState();
}

class _DialogTextFieldState extends State<_DialogTextField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialText,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _controller,
    autofocus: widget.autofocus,
    obscureText: widget.obscureText,
    keyboardType: widget.keyboardType,
    inputFormatters: widget.digitsOnly
        ? [FilteringTextInputFormatter.digitsOnly]
        : null,
    decoration: InputDecoration(
      labelText: widget.labelText,
      hintText: widget.hintText,
    ),
    onChanged: widget.onChanged,
  );
}
