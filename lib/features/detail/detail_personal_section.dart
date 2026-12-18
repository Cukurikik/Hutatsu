// Detail personal rating / note / tags section (phone Overview + TV).
//
// The data is the viewer's own, per profile and local only (see
// PersonalTitleStore): no sync, no tracker write, no analytics.
// Privacy is fail-closed and live: incognito hides the section,
// a profile that has not loaded yet hides it (identity unknown must
// not read the default bucket), and an adult title additionally
// needs the same adultMetadata && !Kids gate as cast/trailer.
// Opening the editor and saving both re-check the gate, and the
// store rolls back if the gate closes mid-write.
import 'package:flutter/material.dart';
import 'package:hive/hive.dart';

import '../../core/di/injector.dart';
import '../../core/models/episode.dart';
import '../../core/models/media_item.dart';
import '../../core/personal/personal_title_store.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_focusable.dart';
import '../../core/ui/app_dialog.dart';
import '../../core/ui/app_toast.dart';
import '../../l10n/l10n.dart';
import 'detail_media_gallery.dart';

/// Production gate, read live. Unregistered prefs/profile and a
/// profile that has not loaded for the current user all count as
/// closed, never as permission.
bool detailPersonalAllowedNow({required bool isAdult}) =>
    personalTitleAllowed(
      isAdult: isAdult,
      adultMetadata:
          sl.isRegistered<PlaybackPrefs>() &&
              Hive.isBoxOpen(PlaybackPrefs.boxName)
          ? sl<PlaybackPrefs>().adultMetadata
          : false,
      profileLoaded:
          sl.isRegistered<ViewerProfileStore>() &&
          sl<ViewerProfileStore>().isLoadedForCurrentUser,
      isKids: sl.isRegistered<ViewerProfileStore>()
          ? sl<ViewerProfileStore>().activeProfile.isKids
          : true,
      incognito: IncognitoMode.on,
    );

class DetailPersonalSection extends StatelessWidget {
  const DetailPersonalSection({
    super.key,
    required this.item,
    required this.isAdult,
    required this.episodes,
    required this.isReading,
    this.tv = false,
    this.store,
    this.allowedOverride,
  });

  final MediaItem item;

  /// detail.isAdult || item.isAdult, as the cast/trailer gate seeds it.
  final bool isAdult;
  final List<Episode> episodes;
  final bool isReading;

  /// TV layout: wider padding, D-pad focusable actions.
  final bool tv;

  /// Test seams only; production resolves the registered store and
  /// the live gate.
  final PersonalTitleStore? store;
  final bool Function()? allowedOverride;

  PersonalTitleStore? get _store =>
      store ??
      (sl.isRegistered<PersonalTitleStore>()
          ? sl<PersonalTitleStore>()
          : null);

  bool get _allowed =>
      allowedOverride?.call() ?? detailPersonalAllowedNow(isAdult: isAdult);

  @override
  Widget build(BuildContext context) {
    final store = _store;
    if (store == null) return const SizedBox.shrink();
    return AnimatedBuilder(
      animation: Listenable.merge([
        detailSensitiveMediaGateChanges(),
        store.revision,
      ]),
      builder: (context, _) {
        if (!_allowed) return const SizedBox.shrink();
        final entry = store.entryFor(item);
        final l10n = context.l10n;
        final pad = tv ? 48.0 : 16.0;
        return Padding(
          padding: EdgeInsets.fromLTRB(pad, tv ? 8 : 24, pad, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  l10n.personalNotesTitle,
                  style: AppText.headline.copyWith(
                    color: AppColors.textPrimary,
                    fontSize: tv ? 24 : 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                l10n.personalLocalOnly,
                style: AppText.caption.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(
                    Icons.star_rounded,
                    size: 20,
                    color: entry?.rating == null
                        ? AppColors.textTertiary
                        : AppColors.star,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    entry?.rating == null
                        ? l10n.personalNotRated
                        : '${l10n.personalRating}: ${entry!.rating}/10',
                    style: AppText.body.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                (entry?.note.isNotEmpty ?? false)
                    ? entry!.note
                    : l10n.personalNoteEmpty,
                style: AppText.body.copyWith(
                  color: (entry?.note.isNotEmpty ?? false)
                      ? AppColors.textPrimary
                      : AppColors.textSecondary,
                ),
              ),
              if (entry != null && entry.tags.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final tag in entry.tags)
                      Chip(
                        label: Text('#$tag'),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
              ],
              if (entry != null && entry.episodeNotes.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  isReading
                      ? l10n.personalChapterNotes
                      : l10n.personalEpisodeNotes,
                  style: AppText.body.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                for (final note in entry.episodeNotes.entries) ...[
                  const SizedBox(height: 6),
                  Text(
                    entry.episodeLabels[note.key] ??
                        (isReading
                            ? l10n.personalChapterNotes
                            : l10n.personalEpisodeNotes),
                    style: AppText.caption.copyWith(
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    note.value,
                    style: AppText.body.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _action(
                    context,
                    key: const ValueKey('personal-edit'),
                    icon: Icons.edit_note_rounded,
                    label: l10n.personalEdit,
                    primary: true,
                    onTap: () => _openEditor(context, store, entry),
                  ),
                  if (entry != null)
                    _action(
                      context,
                      key: const ValueKey('personal-delete'),
                      icon: Icons.delete_outline_rounded,
                      label: l10n.delete,
                      primary: false,
                      onTap: () => _confirmDelete(context, store),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _action(
    BuildContext context, {
    required Key key,
    required IconData icon,
    required String label,
    required bool primary,
    required VoidCallback onTap,
  }) {
    if (tv) {
      return TvFocusable(
        key: key,
        variant: TvFocusVariant.pill,
        borderRadius: 999,
        semanticLabel: label,
        onTap: onTap,
        builder: (focused) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          decoration: BoxDecoration(
            color: focused
                ? Colors.white
                : (primary ? AppColors.accentSoft : AppColors.surface2),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: AppColors.hairline),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 18,
                color: focused ? Colors.black : AppColors.textPrimary,
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: AppText.body.copyWith(
                  color: focused ? Colors.black : AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return primary
        ? FilledButton.icon(
            key: key,
            onPressed: onTap,
            icon: Icon(icon),
            label: Text(label),
          )
        : OutlinedButton.icon(
            key: key,
            onPressed: onTap,
            icon: Icon(icon),
            label: Text(label),
          );
  }

  Future<void> _openEditor(
    BuildContext context,
    PersonalTitleStore store,
    PersonalTitleEntry? entry,
  ) async {
    if (!_allowed) return;
    // Bind the editor to the owner+profile identity it opened
    // under. If the profile/account switches while the dialog is
    // open, the draft text is pulled from the tree and save is
    // refused: profile A's note must never land in profile B's
    // bucket (or be read by B while typing).
    final boundIdentity = store.currentIdentity;
    if (boundIdentity == null) return;
    bool stillBound() =>
        _allowed && store.currentIdentity == boundIdentity;
    final editorKey = GlobalKey<_PersonalEditorState>();
    final l10n = context.l10n;
    await AppDialog.show<void>(
      context,
      title: l10n.personalNotesTitle,
      body: AnimatedBuilder(
        animation: Listenable.merge([
          detailSensitiveMediaGateChanges(),
          store.revision,
        ]),
        builder: (context, _) {
          // Gate closed or identity switched while the editor is
          // open (async profile merge landing as Kids, incognito
          // flip, account/profile switch): pull the note text out
          // of the tree at once. Save re-checks too.
          if (!stillBound()) return const SizedBox.shrink();
          return _PersonalEditor(
            key: editorKey,
            entry: entry,
            episodes: episodes,
            isReading: isReading,
          );
        },
      ),
      actions: [
        TvAlertAction(
          label: l10n.cancel,
          onTap: () =>
              Navigator.of(context, rootNavigator: true).pop(),
        ),
        TvAlertAction(
          label: l10n.save,
          primary: true,
          autofocus: true,
          onTap: () async {
            final draft = editorKey.currentState?.draft(isAdult: isAdult);
            if (draft == null || !stillBound()) {
              // Gate closed / identity switched / editor pulled:
              // say so and stay open (fail-closed, body already
              // empty) instead of closing silently as if saved.
              // Cancel remains the way out.
              if (context.mounted) {
                showAppToast(context, l10n.somethingWentWrong);
              }
              return;
            }
            bool saved;
            try {
              saved = await store.save(
                item,
                draft,
                stillAllowed: stillBound,
              );
            } catch (_) {
              saved = false;
            }
            if (!context.mounted) return;
            if (!saved) {
              // Gate closed mid-write (rolled back) or box not
              // ready: nothing was kept. Toast and keep the editor
              // open so the draft is not silently discarded.
              showAppToast(context, l10n.somethingWentWrong);
              return;
            }
            Navigator.of(context, rootNavigator: true).pop();
          },
        ),
      ],
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    PersonalTitleStore store,
  ) async {
    if (!_allowed) return;
    // Same identity binding as the editor: confirming a delete
    // opened under profile A must never delete profile B's entry
    // after an async switch while the dialog was open.
    final boundIdentity = store.currentIdentity;
    if (boundIdentity == null) return;
    bool stillBound() =>
        _allowed && store.currentIdentity == boundIdentity;
    final l10n = context.l10n;
    final confirmed = await AppDialog.confirm(
      context,
      title: l10n.personalNotesTitle,
      message: l10n.personalDeleteConfirm,
      confirmLabel: l10n.delete,
      destructive: true,
    );
    if (!confirmed) return;
    bool deleted;
    try {
      deleted =
          stillBound() &&
          await store.delete(item, stillAllowed: stillBound);
    } catch (_) {
      deleted = false;
    }
    if (!deleted && context.mounted) {
      // Gate closed / identity switched / write failed: the entry
      // is still there — say so instead of silent no-op.
      showAppToast(context, l10n.somethingWentWrong);
    }
  }
}

class _PersonalEditor extends StatefulWidget {
  const _PersonalEditor({
    super.key,
    required this.entry,
    required this.episodes,
    required this.isReading,
  });

  final PersonalTitleEntry? entry;
  final List<Episode> episodes;
  final bool isReading;

  @override
  State<_PersonalEditor> createState() => _PersonalEditorState();
}

class _PersonalEditorState extends State<_PersonalEditor> {
  late int? _rating = widget.entry?.rating;
  late final _note = TextEditingController(text: widget.entry?.note ?? '');
  late final _tags = TextEditingController(
    text: (widget.entry?.tags ?? const []).join(', '),
  );
  late final Map<String, String> _episodeNotes = {
    ...?widget.entry?.episodeNotes,
  };
  late final Map<String, String> _episodeLabels = {
    ...?widget.entry?.episodeLabels,
  };
  final _episodeNote = TextEditingController();
  String? _selectedEpisodeId;

  @override
  void dispose() {
    _note.dispose();
    _tags.dispose();
    _episodeNote.dispose();
    super.dispose();
  }

  void _flushEpisodeNote() {
    final id = _selectedEpisodeId;
    if (id == null) return;
    final text = sanitizeEpisodeNote(_episodeNote.text);
    if (text.isEmpty) {
      _episodeNotes.remove(id);
      _episodeLabels.remove(id);
    } else {
      _episodeNotes[id] = text;
    }
  }

  void _selectEpisode(Episode episode, int index) {
    _flushEpisodeNote();
    final id = personalEpisodeKey('${episode.id}');
    setState(() {
      _selectedEpisodeId = id;
      _episodeNote.text = _episodeNotes[id] ?? '';
      final number = episode.number?.toInt() ?? index + 1;
      _episodeLabels[id] = widget.isReading
          ? '${context.l10n.chapter} $number'
          : context.l10n.episodeLabel(number);
    });
  }

  PersonalTitleEntry draft({required bool isAdult}) {
    _flushEpisodeNote();
    return PersonalTitleEntry(
      rating: _rating,
      note: _note.text,
      tags: parsePersonalTags(_tags.text),
      episodeNotes: _episodeNotes,
      episodeLabels: {
        for (final e in _episodeLabels.entries)
          if (_episodeNotes.containsKey(e.key)) e.key: e.value,
      },
      isAdult: isAdult,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.personalRating,
              style: AppText.body.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ChoiceChip(
                  label: Text(l10n.personalNotRated),
                  selected: _rating == null,
                  onSelected: (_) => setState(() => _rating = null),
                ),
                for (var value = 1; value <= 10; value++)
                  ChoiceChip(
                    label: Text('$value'),
                    selected: _rating == value,
                    onSelected: (_) => setState(() => _rating = value),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _note,
              maxLines: 4,
              maxLength: maxPersonalNoteRunes,
              style: AppText.body,
              decoration: InputDecoration(
                labelText: l10n.personalNote,
                hintText: l10n.personalNoteEmpty,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _tags,
              style: AppText.body,
              decoration: InputDecoration(
                labelText: l10n.personalTags,
                hintText: l10n.personalTagsHint,
                border: const OutlineInputBorder(),
              ),
            ),
            if (widget.episodes.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                widget.isReading
                    ? l10n.personalChapterNotes
                    : l10n.personalEpisodeNotes,
                style: AppText.body.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                // 48dp so the episode/chapter chips keep a full
                // touch target.
                height: 48,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: widget.episodes.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (context, index) {
                    final episode = widget.episodes[index];
                    final number = episode.number?.toInt() ?? index + 1;
                    final id = personalEpisodeKey('${episode.id}');
                    return ChoiceChip(
                      label: Text(
                        widget.isReading
                            ? '${l10n.chapter} $number'
                            : l10n.episodeLabel(number),
                      ),
                      selected: _selectedEpisodeId == id,
                      onSelected: (_) => _selectEpisode(episode, index),
                    );
                  },
                ),
              ),
              if (_selectedEpisodeId != null) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _episodeNote,
                  maxLines: 3,
                  maxLength: maxEpisodeNoteRunes,
                  style: AppText.body,
                  decoration: InputDecoration(
                    labelText: widget.isReading
                        ? l10n.personalChapterNotes
                        : l10n.personalEpisodeNotes,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
