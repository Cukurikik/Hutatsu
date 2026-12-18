import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';

/// Banner jujur ekstensi terkelola di Settings (2.1):
/// hanya entry deklaratif terverifikasi hash yang
/// ditafsirkan Hutatsu, kode pihak ketiga tidak pernah
/// dijalankan, pemasangan nonaktif sampai diaktifkan per
/// profil dan tertutup untuk Kids/incognito.
class HutatsuPluginInstallBanner extends StatelessWidget {
  const HutatsuPluginInstallBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      label: context.l10n.pluginInstallBannerTitle,
      child: Card(
        margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.extension_outlined),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.pluginInstallBannerTitle,
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      context.l10n.pluginInstallBannerBody,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
