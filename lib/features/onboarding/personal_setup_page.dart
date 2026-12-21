import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../core/personal/personal_setup.dart';
import '../../core/playback/list_status_store.dart';
import '../../core/playback/my_list.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tracker/tracker.dart';
import '../../core/tracker/tracker_hub.dart';
import '../../l10n/l10n.dart';
import '../auth/auth_cubit.dart';
import 'onboarding_pages.dart' show OnbReveal;

/// D3 onboarding step after the account page: pick genres, optionally
/// import your own list from a tracker account you already have, then
/// Home grows a personal rail from the picks. Everything here is
/// skippable and nothing traps the user: Skip and Continue always work,
/// a failed save never blocks leaving.
///
/// Strings are localised (onboarding* keys, en + id; other locales
/// fall back to English until translated, tracked by the arb parity
/// baseline).
class PersonalSetupPage extends StatefulWidget {
  const PersonalSetupPage({
    super.key,
    required this.active,
    required this.onNext,
    this.store,
    this.context,
    this.importer,
    this.trackers,
    this.genres,
  });

  final bool active;
  final VoidCallback onNext;

  /// Injection seams for tests; production resolves from DI.
  final PersonalSetupStore? store;
  final PersonalSetupContext? context;
  final TrackerImporter? importer;
  final List<Tracker>? trackers;
  final List<String>? genres;

  @override
  State<PersonalSetupPage> createState() => _PersonalSetupPageState();
}

class _PersonalSetupPageState extends State<PersonalSetupPage> {
  late final PersonalSetupContext _context;
  late final PersonalSetupStore _store;
  late final List<Tracker> _trackers;
  late final List<String> _genres;
  late Set<String> _selected;
  final Map<String, TrackerImportSummary> _summaries = {};
  String? _busyTracker;
  bool _saving = false;
  String? _hint;

  TrackerImporter? get _importer =>
      widget.importer ??
      (sl.isRegistered<MyListStore>() && sl.isRegistered<ListStatusStore>()
          ? TrackerImporter(
              context: _context,
              myList: sl<MyListStore>(),
              statusStore: sl<ListStatusStore>(),
            )
          : null);

  @override
  void initState() {
    super.initState();
    _context = widget.context ?? productionPersonalContext(
      profiles: sl.isRegistered<ViewerProfileStore>()
          ? sl<ViewerProfileStore>()
          : null,
      signedIn: () =>
          sl.isRegistered<AuthCubit>() && sl<AuthCubit>().state.isLoggedIn,
    );
    _store = widget.store ?? PersonalSetupStore(_context);
    _trackers =
        widget.trackers ??
        (sl.isRegistered<TrackerHub>()
            ? importableTrackers(sl<TrackerHub>())
            : const []);
    _genres = widget.genres ?? onboardingGenres();
    _selected = _store.genres.toSet();
    // Identity may finish loading (or incognito flip) while this page
    // is up: re-read the gate instead of pinning a stale blocked state.
    IncognitoMode.notifier.addListener(_refresh);
    if (sl.isRegistered<ViewerProfileStore>()) {
      sl<ViewerProfileStore>().revision.addListener(_refresh);
    }
    for (final t in _trackers) {
      t.addListener(_refresh);
    }
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    IncognitoMode.notifier.removeListener(_refresh);
    if (sl.isRegistered<ViewerProfileStore>()) {
      sl<ViewerProfileStore>().revision.removeListener(_refresh);
    }
    for (final t in _trackers) {
      t.removeListener(_refresh);
    }
    super.dispose();
  }

  void _toggleGenre(String genre) {
    setState(() {
      _hint = null;
      if (_selected.contains(genre)) {
        _selected.remove(genre);
      } else if (_selected.length >= kMaxGenrePicks) {
        _hint = context.l10n.onboardingPickGenresHint(kMaxGenrePicks);
      } else {
        _selected.add(genre);
      }
    });
  }

  Future<void> _connect(Tracker tracker) async {
    setState(() => _busyTracker = tracker.displayName);
    try {
      await tracker.connect();
    } catch (_) {
      // connect() reports its own failure; the row simply stays
      // unconnected and can be retried.
    }
    if (mounted) setState(() => _busyTracker = null);
  }

  Future<void> _import(Tracker tracker) async {
    final importer = _importer;
    if (importer == null) return;
    setState(() => _busyTracker = tracker.displayName);
    final summary = await importer.importFrom(tracker);
    await _store.recordImport(summary);
    if (!mounted) return;
    setState(() {
      _busyTracker = null;
      _summaries[tracker.displayName] = summary;
    });
  }

  void _continue({required bool save}) {
    if (_saving) return;
    setState(() => _saving = true);
    // Persistence runs in the background and never gates leaving:
    // Emuly 21 Dec, Skip awaited a Hive write that never completed
    // with local storage broken, so Home never appeared and both
    // buttons stayed disabled. The write is still bounded, and
    // Hive updates its in-memory box at put() time, so Home reads
    // the picks immediately. Worst case they are asked on replay.
    const persistTimeout = Duration(seconds: 2);
    final write = (save && _selected.isNotEmpty)
        // Order follows the catalogue list, not tap order.
        ? _store.saveGenres([
            for (final g in _genres)
              if (_selected.contains(g)) g,
          ])
        : _store.markSkipped();
    unawaited(write.timeout(persistTimeout).catchError((Object _) => false));
    widget.onNext();
  }

  String _blockText(AppLocalizations l10n, PersonalSetupBlock block) =>
      switch (block) {
        PersonalSetupBlock.incognito => l10n.onboardingBlockIncognito,
        PersonalSetupBlock.identityNotLoaded =>
          l10n.onboardingBlockIdentityLoading,
        PersonalSetupBlock.needsAccount => l10n.onboardingBlockNeedsAccount,
        PersonalSetupBlock.none => '',
      };

  String _summaryText(AppLocalizations l10n, TrackerImportSummary s) {
    if (s.blocked != PersonalSetupBlock.none) {
      return _blockText(l10n, s.blocked);
    }
    if (s.readEmpty) return l10n.onboardingImportEmpty;
    final parts = <String>[
      l10n.onboardingImportAdded(s.added),
      if (s.alreadyListed > 0) l10n.onboardingImportAlreadyThere(s.alreadyListed),
      if (s.skippedPrivate > 0)
        l10n.onboardingImportPrivateSkipped(s.skippedPrivate),
      if (s.overCap > 0) l10n.onboardingImportLeftForLater(s.overCap),
      if (s.failed > 0) l10n.onboardingImportFailed(s.failed),
      if (s.stoppedMidway) l10n.onboardingImportStoppedEarly,
    ];
    return '${parts.join(' · ')}.';
  }

  Widget _trackerRow(Tracker tracker) {
    final busy = _busyTracker == tracker.displayName;
    final importBlock = _context.importBlock;
    final summary = _summaries[tracker.displayName];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.hairline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    tracker.isConnected && tracker.viewerName != null
                        ? '${tracker.displayName} · ${tracker.viewerName}'
                        : tracker.displayName,
                    style: AppText.body.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                if (busy)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.2),
                  )
                else if (!tracker.isConnected)
                  TextButton(
                    onPressed: () => _connect(tracker),
                    child: Text(context.l10n.connect),
                  )
                else
                  TextButton(
                    onPressed: importBlock == PersonalSetupBlock.none
                        ? () => _import(tracker)
                        : null,
                    child: Text(context.l10n.onboardingImportMyList),
                  ),
              ],
            ),
            if (summary != null) ...[
              const SizedBox(height: 6),
              Text(
                _summaryText(context.l10n, summary),
                style: AppText.caption.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.active;
    final block = _context.block;
    final importBlock = _context.importBlock;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(26, 56, 26, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OnbReveal(
            active: a,
            child: Text(context.l10n.onboardingMakeItYours, style: AppText.title),
          ),
          const SizedBox(height: 8),
          OnbReveal(
            active: a,
            order: 1,
            child: Text(
              context.l10n.onboardingPersonalIntro(kMaxGenrePicks),
              style: AppText.body.copyWith(color: AppColors.textSecondary),
            ),
          ),
          const SizedBox(height: 24),
          if (block != PersonalSetupBlock.none) ...[
            Text(
              _blockText(context.l10n, block),
              style: AppText.body.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 24),
          ] else ...[
            OnbReveal(
              active: a,
              order: 2,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final genre in _genres)
                    FilterChip(
                      label: Text(genre),
                      selected: _selected.contains(genre),
                      onSelected: (_) => _toggleGenre(genre),
                    ),
                ],
              ),
            ),
            if (_hint != null) ...[
              const SizedBox(height: 10),
              Text(
                _hint!,
                style: AppText.caption.copyWith(color: AppColors.accent),
              ),
            ],
            const SizedBox(height: 28),
            Text(
              context.l10n.onboardingBringYourList,
              style: AppText.headline.copyWith(color: AppColors.textPrimary),
            ),
            const SizedBox(height: 6),
            Text(
              importBlock == PersonalSetupBlock.needsAccount
                  ? _blockText(context.l10n, PersonalSetupBlock.needsAccount)
                  : context.l10n.onboardingBringYourListBody,
              style: AppText.caption.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 14),
            for (final tracker in _trackers) _trackerRow(tracker),
            const SizedBox(height: 18),
          ],
          SizedBox(
            height: 52,
            width: double.infinity,
            child: FilledButton(
              onPressed: _saving ? null : () => _continue(save: true),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: AppColors.textPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(26),
                ),
              ),
              child: Text(context.l10n.continueLabel),
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: TextButton(
              onPressed: _saving ? null : () => _continue(save: false),
              child: Text(context.l10n.onboardingSkipForNow),
            ),
          ),
        ],
      ),
    );
  }
}
