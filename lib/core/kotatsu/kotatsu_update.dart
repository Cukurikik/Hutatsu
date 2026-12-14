import 'kotatsu_repo.dart';

/// One available update for an installed Kotatsu plugin artifact.
/// [artifactKey] is `<repoTag>@<pkg>`; comparison is by integer
/// index `code`.
class KotatsuUpdate {
  const KotatsuUpdate({
    required this.artifactKey,
    required this.name,
    required this.installedCode,
    required this.availableCode,
    required this.availableVersion,
    required this.entry,
  }) : assert(
         installedCode >= 0 && availableCode > installedCode,
         'an update only exists when available > installed',
       );

  final String artifactKey;
  final String name;
  final int installedCode;
  final int availableCode;
  final String availableVersion;
  final KotatsuRepoEntry entry;
}
