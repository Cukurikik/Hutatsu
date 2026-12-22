import 'package:flutter/material.dart';

import '../../core/reading/manga_translation/manga_translation_languages.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/translation/translation_settings.dart';
import '../../core/translation/translator_chain.dart';
import '../../l10n/l10n.dart';

/// AY9: the one door for the AY20 translation setting — one
/// source/target, the owner's translator kind, the user's own
/// instance URL, history on/off, which surfaces it governs —
/// plus the per-profile history itself. Before this sheet the
/// setting existed only in code: no user could fill in their
/// own instance and history was never shown. AY13: generic
/// translation labels (not manga-named keys) in all 12
/// locales; an invalid instance URL names that problem.
class TranslationSettingsSheet extends StatefulWidget {
  const TranslationSettingsSheet({
    super.key,
    required this.initial,
    required this.onSave,
    required this.loadHistory,
    required this.onClearHistory,
  });

  final TranslationSettings initial;
  final Future<void> Function(TranslationSettings settings) onSave;
  final Future<List<TranslationHistoryEntry>> Function() loadHistory;
  final Future<bool> Function() onClearHistory;

  @override
  State<TranslationSettingsSheet> createState() =>
      _TranslationSettingsSheetState();
}

class _TranslationSettingsSheetState extends State<TranslationSettingsSheet> {
  String _source = 'auto';
  String _target = '';
  TranslatorProviderKind _kind = TranslatorProviderKind.deepTranslator;
  final TextEditingController _instance = TextEditingController();
  bool _historyEnabled = false;
  Set<TranslationSurface> _surfaces = {};
  bool _instanceInvalid = false;
  bool _clearFailed = false;
  List<TranslationHistoryEntry> _history = const [];

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _source = initial.sourceLanguage;
    _target = initial.targetLanguage;
    _kind = initial.providerKind;
    _instance.text = initial.instanceBaseUrl;
    _historyEnabled = initial.historyEnabled;
    _surfaces = {...initial.surfaces};
    _reloadHistory();
  }

  @override
  void dispose() {
    _instance.dispose();
    super.dispose();
  }

  Future<void> _reloadHistory() async {
    final history = await widget.loadHistory();
    if (mounted) setState(() => _history = history);
  }

  List<DropdownMenuItem<String>> _languageItems(
    AppLocalizations l10n, {
    required bool allowAuto,
    required bool allowNone,
    required String current,
  }) {
    final codes = <String>{
      if (allowAuto) 'auto',
      if (allowNone) '',
      for (final language in MangaTranslationLanguages.online) language.code,
      if (current.isNotEmpty) current,
    };
    String label(String code) {
      if (code == 'auto') return l10n.auto;
      if (code.isEmpty) return l10n.none;
      for (final language in MangaTranslationLanguages.online) {
        if (language.code == code) return '${language.englishName} ($code)';
      }
      return code;
    }

    return [
      for (final code in codes)
        DropdownMenuItem(value: code, child: Text(label(code))),
    ];
  }

  String _kindLabel(TranslatorProviderKind kind) => switch (kind) {
    TranslatorProviderKind.lingva => 'Lingva',
    TranslatorProviderKind.deepTranslator => 'deep-translator',
    TranslatorProviderKind.googleTranslateApiX => 'API-X',
  };

  String _surfaceLabel(AppLocalizations l10n, TranslationSurface surface) =>
      switch (surface) {
        TranslationSurface.subtitle => l10n.subtitles,
        TranslationSurface.manga => l10n.modeManga,
        TranslationSurface.novel => l10n.modeNovel,
      };

  Future<void> _save() async {
    final rawInstance = _instance.text.trim();
    final normalized = rawInstance.isEmpty
        ? ''
        : TranslationSettings.normalizeInstanceBaseUrl(rawInstance);
    if (normalized == null) {
      // Fail-closed: an unusable instance is never persisted, so
      // translation can never silently fall back to a stranger's
      // public endpoint the user did not choose.
      setState(() => _instanceInvalid = true);
      return;
    }
    await widget.onSave(
      widget.initial.copyWith(
        sourceLanguage: _source,
        targetLanguage: _target,
        providerKind: _kind,
        instanceBaseUrl: normalized,
        historyEnabled: _historyEnabled,
        surfaces: _surfaces,
      ),
    );
    if (mounted) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.translationSection, style: AppText.headline),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              key: const Key('translation-source-field'),
              initialValue: _source,
              decoration: InputDecoration(
                labelText: l10n.translationSourceLanguage,
              ),
              items: _languageItems(
                l10n,
                allowAuto: true,
                allowNone: false,
                current: _source,
              ),
              onChanged: (value) =>
                  setState(() => _source = value ?? 'auto'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: const Key('translation-target-field'),
              initialValue: _target,
              decoration: InputDecoration(
                labelText: l10n.translationTargetLanguage,
              ),
              items: _languageItems(
                l10n,
                allowAuto: false,
                allowNone: true,
                current: _target,
              ),
              onChanged: (value) => setState(() => _target = value ?? ''),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<TranslatorProviderKind>(
              key: const Key('translation-provider-field'),
              initialValue: _kind,
              decoration: InputDecoration(
                labelText: l10n.translationProvider,
              ),
              items: [
                for (final kind in TranslatorProviderKind.values)
                  DropdownMenuItem(value: kind, child: Text(_kindLabel(kind))),
              ],
              onChanged: (value) => setState(
                () => _kind = value ?? TranslatorProviderKind.lingva,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('translation-instance-field'),
              controller: _instance,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: l10n.providers,
                hintText: 'https://…',
                errorText: _instanceInvalid
                    ? l10n.translationInvalidInstanceUrl
                    : null,
              ),
              onChanged: (_) {
                if (_instanceInvalid) {
                  setState(() => _instanceInvalid = false);
                }
              },
            ),
            SwitchListTile(
              key: const Key('translation-history-toggle'),
              title: Text(l10n.history),
              value: _historyEnabled,
              onChanged: (value) =>
                  setState(() => _historyEnabled = value),
            ),
            for (final surface in TranslationSurface.values)
              SwitchListTile(
                key: Key('translation-surface-${surface.name}'),
                title: Text(_surfaceLabel(l10n, surface)),
                value: _surfaces.contains(surface),
                onChanged: (value) => setState(() {
                  if (value) {
                    _surfaces.add(surface);
                  } else {
                    _surfaces.remove(surface);
                  }
                }),
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: Text(l10n.history, style: AppText.headline)),
                if (_history.isNotEmpty)
                  TextButton(
                    key: const Key('translation-history-clear'),
                    onPressed: () async {
                      // AY12: a failed clear is shown, never
                      // silent — the history below is still
                      // there and the user must know why.
                      final cleared = await widget.onClearHistory();
                      if (mounted) {
                        setState(() => _clearFailed = !cleared);
                      }
                      await _reloadHistory();
                    },
                    child: Text(l10n.clear),
                  ),
              ],
            ),
            if (_clearFailed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  '${l10n.error}. ${l10n.tryAgain}',
                  key: const Key('translation-history-clear-failed'),
                  style: AppText.caption.copyWith(
                    color: AppColors.danger,
                  ),
                ),
              ),
            if (_history.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  l10n.none,
                  style: AppText.caption.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              )
            else
              for (var i = 0; i < _history.length; i++)
                ListTile(
                  key: Key(
                    'translation-history-$i-${_history[i].atEpochMs}',
                  ),
                  title: Text(_history[i].translatedText, maxLines: 2),
                  subtitle: Text(
                    '${_surfaceLabel(l10n, _history[i].surface)} · '
                    '${_history[i].sourceLanguage} → '
                    '${_history[i].targetLanguage} · '
                    '${_history[i].sourceText}',
                    maxLines: 2,
                  ),
                ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: Text(l10n.cancel),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: const Key('translation-save'),
                  onPressed: _save,
                  child: Text(l10n.save),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
