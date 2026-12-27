// Part of the providers hub: section label + active-source name.
part of 'providers_hub_screen.dart';

/// Small all-caps label that groups the ecosystem rows into Streaming vs
/// Manga & Novel. Uses the same [AppText.overline] the tracker sheet's section
/// labels use, so the hub matches the rest of the app.
class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(start: 4),
    child: Text(text, style: AppText.overline),
  );
}

/// Resolves an active-source id to its display name, mirroring the Settings
/// screen's `_activeLabel` (cs:/ani: prefixes route to their managers).
String _activeSourceLabel(EntityId id) {
  if (id.startsWith('cs:')) {
    return sl<CloudStreamManager>().get(SourceId(id))?.displayName ?? id;
  }
  if (id.startsWith('ani:')) {
    return sl<AniyomiManager>().get(SourceId(id))?.displayName ?? id;
  }
  if (id.startsWith('mihon:')) {
    return sl<MihonManager>().get(SourceId(id))?.displayName ?? id;
  }
  if (id.startsWith('tsun:')) {
    return sl.isRegistered<TsundokuManager>()
        ? sl<TsundokuManager>().get(SourceId(id))?.displayName ?? id
        : id;
  }
  if (id.startsWith('iread:')) {
    return sl.isRegistered<IReaderManager>()
        ? sl<IReaderManager>().get(SourceId(id))?.displayName ?? id
        : id;
  }
  if (id.startsWith('kota:')) {
    return sl.isRegistered<KotatsuManager>()
        ? sl<KotatsuManager>().get(SourceId(id))?.displayName ?? id
        : id;
  }
  if (id.startsWith('lnr:')) {
    return sl.isRegistered<LnReaderManager>()
        ? (sl<LnReaderManager>().metaFor(PluginId(id.substring(4)))?.name ?? id)
        : id;
  }
  final e = sl<ProviderRegistry>().entryFor(SourceId(id));
  if (e == null) return id;
  return e.displayName.isNotEmpty ? e.displayName : e.name;
}
