import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';

/// Loading dialog shown while the mirror/source list for another episode
/// is resolved from the watch page.
///
/// Before P0 RB4 isi ulang 6 this was a bare spinner in a
/// `barrierDismissible: false` dialog with no deadline on the resolve:
/// a hanging source trapped the user on a spinner with no visible way
/// out (and no D-pad focus target on TV). The Cancel button is
/// autofocused so touch, D-pad OK and semantics all reach it; the
/// caller also bounds the resolve with a timeout.
class EpisodeSourcesLoadingDialog extends StatelessWidget {
  const EpisodeSourcesLoadingDialog({super.key, required this.onCancel});

  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(color: Colors.white),
          const SizedBox(height: 16),
          FilledButton.tonal(
            key: const ValueKey('episode-sources-cancel'),
            autofocus: true,
            onPressed: onCancel,
            child: Text(context.l10n.cancel),
          ),
        ],
      ),
    );
  }
}
