import 'package:flutter/material.dart';

import 'package:hutatsu/core/extensions/secondary_extension_client.dart';

/// Baris manager untuk satu extension APK sekunder terpasang.
///
/// Extension yang tidak kompatibel tetap terlihat beserta alasan
/// versi API-nya, dan tombol bind-nya nonaktif — pengguna tahu
/// kenapa extension tidak bisa dipakai, bukan extension hilang
/// diam-diam dari daftar.
class SecondaryExtensionCompatibilityTile extends StatelessWidget {
  const SecondaryExtensionCompatibilityTile({
    super.key,
    required this.extension,
    required this.onBind,
  });

  final DiscoveredSecondaryExtension extension;
  final VoidCallback onBind;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reason = extension.incompatibilityReason;
    return ListTile(
      leading: Icon(
        extension.canBind
            ? Icons.extension_outlined
            : Icons.extension_off_outlined,
        color: extension.canBind
            ? theme.colorScheme.primary
            : theme.colorScheme.error,
      ),
      title: Text(extension.extensionId),
      subtitle: Text(
        reason ??
            'API ${extension.apiVersion} · ${extension.category}'
                '${extension.language.isEmpty ? '' : ' · ${extension.language}'}',
        style: reason == null
            ? null
            : TextStyle(color: theme.colorScheme.error),
      ),
      trailing: FilledButton(
        onPressed: extension.canBind ? onBind : null,
        child: const Text('Hubungkan'),
      ),
    );
  }
}
