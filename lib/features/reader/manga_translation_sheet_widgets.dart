// Manga translation settings sheet dialogs and pickers.
// Extracted from manga_page_translation_settings_sheet.dart (god-file split round 3); behaviour unchanged.
import 'package:flutter/material.dart';
import '../../core/reading/manga_translation/manga_translation_languages.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';
import 'reader_chrome.dart';


class MangaTranslationStatusMessage extends StatelessWidget {
  const MangaTranslationStatusMessage({super.key,
    required this.icon,
    required this.message,
    this.color = AppColors.textSecondary,
  });

  final IconData icon;
  final String message;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(message, style: AppText.caption.copyWith(color: color)),
        ),
      ],
    );
  }
}

class MangaTranslationApiKeyDialog extends StatefulWidget {
  const MangaTranslationApiKeyDialog({super.key});

  @override
  State<MangaTranslationApiKeyDialog> createState() =>
      _MangaTranslationApiKeyDialogState();
}

class _MangaTranslationApiKeyDialogState
    extends State<MangaTranslationApiKeyDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.mangaTranslationApiKeyTitle),
      content: TextField(
        key: const ValueKey('manga-translation-api-key-input'),
        controller: _controller,
        autofocus: true,
        obscureText: true,
        autocorrect: false,
        enableSuggestions: false,
        decoration: InputDecoration(
          labelText: l10n.mangaTranslationApiKey,
          hintText: l10n.mangaTranslationApiKeyHint,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const ValueKey('manga-translation-api-key-save'),
          onPressed: () {
            final value = _controller.text.trim();
            if (value.isNotEmpty) Navigator.of(context).pop(value);
          },
          child: Text(l10n.save),
        ),
      ],
    );
  }
}

class MangaTranslationLanguagePicker extends StatefulWidget {
  const MangaTranslationLanguagePicker({super.key,
    required this.languages,
    required this.title,
  });

  final List<MangaTranslationLanguage> languages;
  final String title;

  @override
  State<MangaTranslationLanguagePicker> createState() =>
      _MangaTranslationLanguagePickerState();
}

class _MangaTranslationLanguagePickerState
    extends State<MangaTranslationLanguagePicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final query = _query.trim().toLowerCase();
    final matches = widget.languages
        .where((language) {
          return query.isEmpty ||
              language.englishName.toLowerCase().contains(query) ||
              language.code.toLowerCase().contains(query);
        })
        .toList(growable: false);

    return ReaderSheetShell(
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.72,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  margin: const EdgeInsets.fromLTRB(0, 8, 0, 8),
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.textTertiary.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Text(widget.title, style: AppText.headline),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: TextField(
                  key: const ValueKey('manga-translation-language-search'),
                  autofocus: true,
                  onChanged: (value) => setState(() => _query = value),
                  decoration: InputDecoration(
                    hintText: l10n.mangaTranslationSearchLanguages,
                    prefixIcon: const Icon(Icons.search_rounded),
                    filled: true,
                    fillColor: AppColors.surface2,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: AppColors.hairline),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: AppColors.hairline),
                    ),
                  ),
                ),
              ),
              if (matches.isEmpty)
                Expanded(
                  child: Center(
                    child: Text(
                      l10n.mangaTranslationNoLanguageMatch,
                      style: AppText.body.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                )
              else
                Expanded(
                  child: ListView.builder(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    itemCount: matches.length,
                    itemBuilder: (context, index) {
                      final language = matches[index];
                      return Material(
                        color: Colors.transparent,
                        child: ListTile(
                          key: ValueKey('manga-language-${language.code}'),
                          title: Text(language.englishName),
                          subtitle: Text(language.code),
                          trailing: const Icon(
                            Icons.chevron_right_rounded,
                            color: AppColors.textTertiary,
                          ),
                          onTap: () => Navigator.of(context).pop(language),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

List<MangaTranslationLanguage> uniqueMangaTranslationLanguages(
  Iterable<MangaTranslationLanguage> languages,
) {
  final byCode = <String, MangaTranslationLanguage>{};
  for (final language in languages) {
    final code = language.code.trim();
    if (code.isNotEmpty) byCode.putIfAbsent(code, () => language);
  }
  return byCode.values.toList(growable: false);
}

MangaTranslationLanguage? findMangaTranslationLanguage(
  Iterable<MangaTranslationLanguage> languages,
  String code,
) {
  for (final language in languages) {
    if (language.code == code) return language;
  }
  return null;
}
