import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/di/injector.dart';
import '../../core/share/saved_links_store.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';

/// Saved links from the iOS Share Extension (ronde 75), active
/// profile only. Links are never fetched or previewed — the row
/// shows the canonical URL as saved; tap copies it, the trash
/// button deletes it. Opening/searching a link is the user's
/// explicit next step elsewhere, not something this screen does
/// silently with an untrusted URL.
class SavedLinksScreen extends StatelessWidget {
  const SavedLinksScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = sl<SavedLinksStore>();
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        title: Text(context.l10n.savedLinksTitle, style: AppText.headline),
      ),
      body: ValueListenableBuilder<int>(
        valueListenable: store.revision,
        builder: (context, _, _) {
          final links = store.all();
          if (links.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  context.l10n.savedLinksEmpty,
                  style: AppText.caption,
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: links.length,
            separatorBuilder: (_, _) =>
                Divider(color: AppColors.surface2, height: 1),
            itemBuilder: (context, index) {
              final link = links[index];
              return ListTile(
                leading: const Icon(
                  Icons.link_outlined,
                  color: AppColors.textSecondary,
                ),
                title: Text(
                  link.host,
                  style: AppText.body,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  link.url,
                  style: AppText.caption,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: IconButton(
                  icon: const Icon(
                    Icons.delete_outline,
                    color: AppColors.textSecondary,
                  ),
                  tooltip: context.l10n.delete,
                  onPressed: () => store.remove(link.url),
                ),
                onTap: () async {
                  await Clipboard.setData(ClipboardData(text: link.url));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(context.l10n.copy)),
                    );
                  }
                },
              );
            },
          );
        },
      ),
    );
  }
}
