
import '../stremio/stremio_backup.dart';

import '../collections/smart_collection_store.dart';
import 'dart:typed_data';

import 'backup_payload.dart';
import 'encrypted_backup.dart';
import 'sources_backup.dart';
import 'library_backup.dart';
import 'notifications_backup.dart';
import 'portable_export.dart';
import 'settings_backup.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import '../profiles/profile_sources.dart';
import '../time/clock.dart';

/// Category of a sources-bundle restore failure, structured so the
/// screen can localize the category word instead of showing the
/// core English label. The proper noun ([SourceRestoreFailure.name],
/// e.g. Aniyomi) and the item detail (url, package, title) are shown
/// as-is.
enum SourceRestoreFailureKind {
  profileSourceLists,
  repos,
  repo,
  providerRepo,
  repository,
  extension,
  plugin,
  sourceItem,
  novelSource,
  provider,
  scraper,
  extensionUnclaimed,
}

class SourceRestoreFailure {
  const SourceRestoreFailure(this.kind, {this.name = '', this.detail = ''});
  final SourceRestoreFailureKind kind;

  /// Proper noun of the ecosystem (Aniyomi, CloudStream, ...), or
  /// empty when the category word itself carries the meaning.
  final String name;

  /// Item that failed (url, package, source name), shown as-is.
  final String detail;
}

/// Lifts one English label produced by `SourcesBackup.merge` or a
/// sub-manager `restoreBackupEntries` into a structured failure, or
/// returns null for unknown labels, which stay in
/// [RestoreReport.failures] as-is.
SourceRestoreFailure? parseSourceRestoreFailure(String label) {
  if (label == 'Profile source lists') {
    return const SourceRestoreFailure(
      SourceRestoreFailureKind.profileSourceLists,
    );
  }
  final repos = RegExp(
    r'^(Aniyomi|Mihon|Tsundoku|IReader|Kotatsu|LNReader) repos$',
  ).firstMatch(label);
  if (repos != null) {
    return SourceRestoreFailure(
      SourceRestoreFailureKind.repos,
      name: repos.group(1) ?? '',
    );
  }
  // Sub-manager unclaimed-repository label carries an English
  // sentence suffix; lift it before the plain extension prefixes.
  final unclaimed = RegExp(
    r'^(Seanime|Shosetsu|Hayase|Echo) extension: (.+) '
    r'\(profile has not claimed this repository\)$',
  ).firstMatch(label);
  if (unclaimed != null) {
    return SourceRestoreFailure(
      SourceRestoreFailureKind.extensionUnclaimed,
      name: unclaimed.group(1) ?? '',
      detail: unclaimed.group(2) ?? '',
    );
  }
  const prefixes = <(String, SourceRestoreFailureKind, String)>[
    ('Provider repo: ', SourceRestoreFailureKind.providerRepo, ''),
    ('CloudStream repo: ', SourceRestoreFailureKind.repo, 'CloudStream'),
    ('CloudStream plugin: ', SourceRestoreFailureKind.plugin, 'CloudStream'),
    (
      'Mangayomi repository: ',
      SourceRestoreFailureKind.repository,
      'Mangayomi',
    ),
    ('Mangayomi source: ', SourceRestoreFailureKind.sourceItem, 'Mangayomi'),
    ('Novel source: ', SourceRestoreFailureKind.novelSource, ''),
    ('Aniyomi extension: ', SourceRestoreFailureKind.extension, 'Aniyomi'),
    ('Mihon extension: ', SourceRestoreFailureKind.extension, 'Mihon'),
    ('Tsundoku extension: ', SourceRestoreFailureKind.extension, 'Tsundoku'),
    ('IReader extension: ', SourceRestoreFailureKind.extension, 'IReader'),
    ('Kotatsu extension: ', SourceRestoreFailureKind.extension, 'Kotatsu'),
    ('Nuvio repository: ', SourceRestoreFailureKind.repository, 'Nuvio'),
    ('Seanime repository: ', SourceRestoreFailureKind.repository, 'Seanime'),
    (
      'Shosetsu repository: ',
      SourceRestoreFailureKind.repository,
      'Shosetsu',
    ),
    ('Hayase repository: ', SourceRestoreFailureKind.repository, 'Hayase'),
    ('Echo repository: ', SourceRestoreFailureKind.repository, 'Echo'),
    ('Seanime extension: ', SourceRestoreFailureKind.extension, 'Seanime'),
    ('Shosetsu extension: ', SourceRestoreFailureKind.extension, 'Shosetsu'),
    ('Hayase extension: ', SourceRestoreFailureKind.extension, 'Hayase'),
    ('Echo extension: ', SourceRestoreFailureKind.extension, 'Echo'),
    ('Nuvio scraper: ', SourceRestoreFailureKind.scraper, 'Nuvio'),
    ('Provider: ', SourceRestoreFailureKind.provider, ''),
  ];
  for (final (prefix, kind, name) in prefixes) {
    if (label.startsWith(prefix)) {
      return SourceRestoreFailure(
        kind,
        name: name,
        detail: label.substring(prefix.length),
      );
    }
  }
  return null;
}

class RestoreReport {
  const RestoreReport({
    required this.restored,
    required this.failures,
    this.smartCollections,
    this.stremioAddonsFailed = false,
    this.sourcesLockedFailed = false,
    this.subscribedShowFailures = 0,
    this.deletedNotificationFailures = 0,
    this.notificationFailures = 0,
    this.sourceFailures = const [],
  });
  final Set<BackupBundle> restored;

  /// Item names that could not be reinstalled (proper nouns, shown
  /// as-is). Sentence-shaped failures are NOT stored here: they are
  /// structured ([stremioAddonsFailed], [sourcesLockedFailed],
  /// [subscribedShowFailures], [deletedNotificationFailures],
  /// [notificationFailures], [sourceFailures], [smartCollections])
  /// so the
  /// screen can localize them instead of showing core English.
  final List<String> failures;

  /// The Stremio addon envelope failed to restore; the addons that
  /// were already installed were kept.
  final bool stremioAddonsFailed;

  /// The active profile uses the main profile's source list, so the
  /// sources bundle could not be restored into it.
  final bool sourcesLockedFailed;

  /// Generic notification-bundle items that could not be restored,
  /// counted by kind. The core merge reports them as English labels
  /// ("A subscribed show", ...); they are lifted into counts here so
  /// the screen renders one localized line per failed item, exactly
  /// as many lines as before.
  final int subscribedShowFailures;
  final int deletedNotificationFailures;
  final int notificationFailures;

  /// Sources-bundle items that could not be restored, structured by
  /// category (see [SourceRestoreFailureKind]) so the screen renders
  /// one localized line per failed item, exactly as many lines as
  /// the English labels they replace.
  final List<SourceRestoreFailure> sourceFailures;

  /// Smart-collection import outcome when the library bundle was
  /// restored: what landed in the active profile and what was
  /// refused (foreign profile, corrupt, over cap). Null when the
  /// library bundle was not part of this restore.
  final SmartImportReport? smartCollections;
  bool get hasFailures =>
      failures.isNotEmpty ||
      stremioAddonsFailed ||
      sourcesLockedFailed ||
      subscribedShowFailures > 0 ||
      deletedNotificationFailures > 0 ||
      notificationFailures > 0 ||
      sourceFailures.isNotEmpty ||
      (smartCollections?.refused ?? 0) > 0;

  /// Total failed items across every structured kind above,
  /// including refused smart collections. Single source for the
  /// restore log line so it cannot drift from [hasFailures]: a
  /// restore whose only failures are refused smart collections
  /// must not log "0 failed".
  int get failedCount =>
      failures.length +
      sourceFailures.length +
      subscribedShowFailures +
      deletedNotificationFailures +
      notificationFailures +
      (stremioAddonsFailed ? 1 : 0) +
      (sourcesLockedFailed ? 1 : 0) +
      (smartCollections?.refused ?? 0);
}

/// Result of an encrypted file export: exact envelope [bytes] to
/// write, its [sha256Hex] pin to show the user, and how many
/// credential-shaped fields were excluded at the source.
class EncryptedBackupExport {
  const EncryptedBackupExport({
    required this.bytes,
    required this.sha256Hex,
    required this.excludedCredentialFields,
  });
  final Uint8List bytes;
  final String sha256Hex;
  final int excludedCredentialFields;
}

class BackupService {
  BackupService(
    this._sources,
    this._library,
    this._settings, {
    Clock? clock,
    Future<void> Function()? authorize,
    StremioBackup Function()? stremio,
    NotificationsBackup? notifications,
    EncryptedBackup encryptedBackup = const EncryptedBackup(),
  }) : _clock = clock ?? const SystemClock(),
       _authorize = authorize,
       _stremio = stremio,
       _notifications = notifications,
       _encrypted = encryptedBackup;
  final StremioBackup Function()? _stremio;
  final SourcesBackup _sources;
  final LibraryBackup _library;
  final SettingsBackup _settings;
  final NotificationsBackup? _notifications;
  final EncryptedBackup _encrypted;
  final Clock _clock;
  final Future<void> Function()? _authorize;
  bool _authorized = false;

  Future<void> authorize() async {
    _authorized = false;
    await _authorize?.call();
    _authorized = true;
  }

  /// Consumes a granted authorization without building or restoring.
  /// Callers that only needed the profile-lock check itself (the
  /// LAN transfer gate) must call this so the one-shot flag cannot
  /// be spent later by an unrelated backup export.
  void consumeAuthorization() {
    _authorized = false;
  }

  Map<String, dynamic> build(Set<BackupBundle> bundles) {
    if (_authorize != null && !_authorized) {
      throw StateError(
        'Profile authorization is required before exporting a backup',
      );
    }
    _authorized = false;
    final out = <BackupBundle, Map<String, dynamic>>{};
    if (bundles.contains(BackupBundle.sources)) {
      out[BackupBundle.sources] = _sources.build();
    }
    if (bundles.contains(BackupBundle.library)) {
      out[BackupBundle.library] = _library.build();
    }
    if (bundles.contains(BackupBundle.settings)) {
      out[BackupBundle.settings] = _settings.build();
    }
    if (bundles.contains(BackupBundle.notifications) &&
        _notifications != null) {
      out[BackupBundle.notifications] = _notifications.build();
    }
    return wrapPayload(out, createdAtIso: _clock.now().toUtc().toIso8601String());
  }

  Future<Map<String, dynamic>> buildProtected(
    Set<BackupBundle> bundles, {
    String? password,
    bool forFile = false,
  }) async {
    final payload = build(bundles);
    if (bundles.contains(BackupBundle.sources) && _stremio != null) {
      final envelope = await _stremio().encode(
        password: password,
        forFile: forFile,
      );
      (payload['bundles']['sources'] as Map)['stremio'] = envelope;
    }
    return payload;
  }

  /// Encrypted file export (`hutatsuEncryptedV1`). The gate is
  /// checked before any payload is built or authorization consumed,
  /// so incognito/unloaded-identity refusals touch no backup
  /// data. Credential-shaped fields are stripped at the source (and
  /// counted for the user); the envelope scan still runs on the
  /// cleaned payload. One [password] protects both the envelope and
  /// the inner addon envelope, so restore needs that same password.
  /// The password is never stored or logged here.
  Future<EncryptedBackupExport> exportEncrypted(
    Set<BackupBundle> bundles, {
    required String password,
    required EncryptedBackupContext context,
  }) async {
    _encrypted.ensureGateOpen(context);
    final payload = await buildProtected(
      bundles,
      password: password,
      forFile: true,
    );
    final (cleaned, excluded) =
        EncryptedBackup.stripCredentialFields(payload);
    final bytes = await _encrypted.export(
      cleaned,
      password: password,
      context: context,
    );
    return EncryptedBackupExport(
      bytes: bytes,
      sha256Hex: EncryptedBackup.sha256Hex(bytes),
      excludedCredentialFields: excluded,
    );
  }

  /// Open portable export (D5): plain JSON + CSV tables of the
  /// selected bundles, readable without Hutatsu. The same gate as
  /// the encrypted export runs before any payload is built, and
  /// credential fields/values are stripped and counted by
  /// [PortableExporter]. Never includes the addon envelope.
  PortableExport exportPortable(
    Set<BackupBundle> bundles, {
    required EncryptedBackupContext context,
  }) {
    _encrypted.ensureGateOpen(context);
    return const PortableExporter().build(
      build(bundles),
      createdAtIso: _clock.now().toUtc().toIso8601String(),
    );
  }

  /// Decrypts an encrypted backup file into an UNAPPLIED candidate.
  /// Nothing is restored until [restoreEncryptedCandidate] is called
  /// with a fresh gate context and the exact user-confirmed pin.
  Future<DecryptedBackupCandidate> importEncryptedCandidate(
    List<int> envelopeBytes, {
    required String password,
    required EncryptedBackupContext context,
  }) =>
      _encrypted.importCandidate(
        envelopeBytes,
        password: password,
        context: context,
      );

  /// Applies a decrypted [candidate] only after the fresh-context
  /// gate and exact SHA-256 pin check pass; a profile/incognito
  /// flip since decryption therefore still blocks the restore.
  /// [addonPassword] is the export password (it also unlocks the
  /// inner addon envelope). Authorization/profile-lock runs inside
  /// [restore] as usual, after the pin check.
  Future<RestoreReport> restoreEncryptedCandidate(
    DecryptedBackupCandidate candidate,
    Set<BackupBundle> bundles, {
    required EncryptedBackupContext freshContext,
    required String userConfirmedSha256Hex,
    String? addonPassword,
  }) async {
    final payload = _encrypted.authorizeApply(
      candidate,
      freshContext: freshContext,
      userConfirmedSha256Hex: userConfirmedSha256Hex,
    );
    return restore(payload, bundles, password: addonPassword);
  }

  Future<RestoreReport> restore(
    Map<String, dynamic> payload,
    Set<BackupBundle> bundles, {
    String? password,
  }) async {
    await authorize();
    _authorized = false;
    final data = unwrapPayload(
      payload,
    ); // throws BackupFormatException on bad app/version
    Map<String, dynamic>? addonConfiguration;
    Future<void> Function(Map<String, dynamic>)? restoreAddons;
    final envelope = data[BackupBundle.sources]?['stremio'];
    if (bundles.contains(BackupBundle.sources) && envelope != null) {
      if (_stremio == null || envelope is! Map) {
        throw const BackupFormatException(
          'This build cannot restore the addon backup.',
          code: BackupFormatException.addonUnsupported,
        );
      }
      restoreAddons = _stremio().guardedRestore();
      addonConfiguration = await _stremio().decode(
        Map<String, dynamic>.from(envelope),
        password: password,
      );
      await _stremio().validate(addonConfiguration);
    }
    final failures = <String>[];
    var stremioAddonsFailed = false;
    var sourcesLockedFailed = false;
    var subscribedShowFailures = 0;
    var deletedNotificationFailures = 0;
    var notificationFailures = 0;
    final sourceFailures = <SourceRestoreFailure>[];
    final restored = <BackupBundle>{};
    SmartImportReport? smartReport;
    if (bundles.isEmpty) {
      failures.add('No backup sections were selected — nothing was restored.');
    }
    for (final b in bundles) {
      final d = data[b];
      if (d == null) {
        // Selected but absent from the file: say so instead of a
        // silent skip that reads as "restored".
        if (b != BackupBundle.notifications || _notifications != null) {
          failures.add('${b.name}: not present in this backup file.');
        }
        continue;
      }
      // One bundle failing must not abort the rest, and must not let
      // the caller claim the whole restore failed when earlier
      // bundles already landed (or vice versa).
      try {
      switch (b) {
        case BackupBundle.sources:
          final rawSourceFailures = await _sources.merge(d);
          // The locked-profile refusal is a sentence, not an item name:
          // structure it so the screen localizes it instead of showing
          // the core English message.
          if (rawSourceFailures.remove(SourcesLockedException.message)) {
            sourcesLockedFailed = true;
          }
          // Category labels from SourcesBackup itself ("Aniyomi
          // repos", "Provider repo: <url>", ...) and sub-manager
          // restore labels ("<Ecosystem> repository/extension:
          // <id>", unclaimed suffix included) are structured so
          // the screen localizes the category word; only labels
          // the parser does not know stay as-is in failures.
          for (final f in rawSourceFailures) {
            final parsed = parseSourceRestoreFailure(f);
            if (parsed != null) {
              sourceFailures.add(parsed);
            } else {
              failures.add(f);
            }
          }
          if (addonConfiguration != null) {
            try {
              await restoreAddons!(addonConfiguration);
            } catch (_) {
              stremioAddonsFailed = true;
            }
          }
          restored.add(b);
        case BackupBundle.library:
          smartReport = await _library.merge(d);
          restored.add(b);
        case BackupBundle.settings:
          await _settings.merge(d);
          restored.add(b);
        case BackupBundle.notifications:
          final n = _notifications;
          if (n == null) continue;
          // Generic English labels, not item names: count them by
          // kind so the screen localizes each line (same pattern as
          // the sources-locked refusal above).
          for (final f in await n.merge(d)) {
            switch (f) {
              case 'A subscribed show':
                subscribedShowFailures++;
              case 'A deleted notification':
                deletedNotificationFailures++;
              case 'A notification':
                notificationFailures++;
              default:
                failures.add(f);
            }
          }
          restored.add(b);
      }
      } catch (e) {
        failures.add('${b.name}: could not be restored ($e).');
      }
    }
    // A restore rewrites sources, library and settings at once. Unlogged, the
    // result looks like the app spontaneously changing state — which is how it
    // read in a shared log until the bundles were named here.
    final report = RestoreReport(
      restored: restored,
      failures: failures,
      smartCollections: smartReport,
      stremioAddonsFailed: stremioAddonsFailed,
      sourcesLockedFailed: sourcesLockedFailed,
      subscribedShowFailures: subscribedShowFailures,
      deletedNotificationFailures: deletedNotificationFailures,
      notificationFailures: notificationFailures,
      sourceFailures: sourceFailures,
    );
    ErrorReporting.debug(
      '[backup] restore · ${restored.map((b) => b.name).join(", ")} '
      '· ${report.failedCount} failed',
    );
    return report;
  }
}
