import 'package:flutter/material.dart';

import '../../core/translation/novel_translation_service.dart';
import '../../core/translation/translation_runtime_production.dart';
import '../../l10n/l10n.dart';

/// AY10: translated-chapter sheet for the novel reader. The
/// chapter plain text is translated through the one-door
/// translation setting (novel surface); the result is
/// selectable so the reader can copy a passage. Labels reuse
/// existing l10n keys — dedicated novel-translation strings
/// wait for the l10n territory to free up.
Future<void> showNovelTranslateSheet(
  BuildContext context, {
  required String plainText,
  NovelTranslationService? service,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => NovelTranslateSheet(
      plainText: plainText,
      service: service,
    ),
  );
}

class NovelTranslateSheet extends StatefulWidget {
  const NovelTranslateSheet({
    super.key,
    required this.plainText,
    this.service,
  });

  final String plainText;

  /// Injectable for tests; production builds the service over
  /// the shared production translation runtime.
  final NovelTranslationService? service;

  @override
  State<NovelTranslateSheet> createState() => _NovelTranslateSheetState();
}

class _NovelTranslateSheetState extends State<NovelTranslateSheet> {
  NovelTranslationResult? _result;
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    final service = widget.service ??
        NovelTranslationService(runtime: productionTranslationRuntime());
    try {
      final result = await service.translate(widget.plainText);
      if (!mounted) return;
      setState(() {
        _result = result;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  String _errorText(BuildContext context) {
    final l10n = context.l10n;
    final error = _error;
    if (error is NovelTranslationException) {
      return switch (error.refusal) {
        NovelTranslationRefusal.noTargetLanguage =>
          l10n.mangaTranslationTargetLanguage,
        NovelTranslationRefusal.surfaceDisabled ||
        NovelTranslationRefusal.emptyText =>
          l10n.mangaTranslationSection,
      };
    }
    return l10n.mangaTranslationProviderError;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final result = _result;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.translate_rounded),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    l10n.mangaTranslationSection,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (result != null)
                  Text(
                    '${result.sourceLanguage} → ${result.targetLanguage}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              Text(_errorText(context))
            else if (result != null)
              Flexible(
                child: SingleChildScrollView(
                  child: SelectableText(result.translatedText),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
