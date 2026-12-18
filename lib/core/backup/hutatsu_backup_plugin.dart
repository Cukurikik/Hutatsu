import 'dart:convert';

import 'backup_payload.dart';

/// Declarative Backup/Import plugin seam (plugin queue P12).
///
/// A backup plugin is data, never code: a small JSON document that may
/// only declare which host backup bundles it wants to export or import,
/// in the single closed encrypted format, under a byte cap. Nothing here
/// executes third-party code, fetches anything over the network, or
/// accepts credentials; the host owns encryption, decryption, file IO
/// and the actual restore, and a plugin never sees a key.
///
/// Fail-closed invariants:
/// - export and import are separate capabilities, each needing an
///   explicit per-capability grant plus per-operation data approval;
/// - Kids, incognito, an unloaded identity, or a plugin not enabled for
///   the profile reject before any document/candidate field is read;
/// - only [HutatsuBackupPluginFormat.hutatsuEncryptedV1] exists, so a
///   plugin can never ask for a plaintext or foreign-format backup;
/// - import requires an exact user-confirmed sha256 pin, a safe plain
///   file name (no traversal), a size inside the declared cap, and
///   bundles that are a subset of what the document declared;
/// - an acknowledgement must match the host blob hash, size, format,
///   operation and bundle set exactly, re-checked against a fresh
///   context so a profile switch mid-operation holds the result.
enum HutatsuBackupPluginCapability {
  export('backup.export'),
  import('backup.import');

  const HutatsuBackupPluginCapability(this.wireName);
  final String wireName;

  static HutatsuBackupPluginCapability? fromWire(String value) {
    for (final capability in values) {
      if (capability.wireName == value) return capability;
    }
    return null;
  }
}

/// Closed backup format set. There is deliberately no plaintext value.
enum HutatsuBackupPluginFormat {
  hutatsuEncryptedV1('hutatsuEncryptedV1');

  const HutatsuBackupPluginFormat(this.wireName);
  final String wireName;

  static HutatsuBackupPluginFormat? fromWire(String value) {
    for (final format in values) {
      if (format.wireName == value) return format;
    }
    return null;
  }
}

enum HutatsuBackupPluginReject {
  identityNotLoaded,
  kidsProfile,
  incognito,
  notEnabledForProfile,
  capabilityNotGranted,
  capabilityNotDeclared,
  dataNotApproved,
  tooLarge,
  malformed,
  duplicateKey,
  unknownField,
  credentialField,
  badRuntime,
  badKind,
  badSchemaVersion,
  badId,
  badName,
  badVersion,
  badCapability,
  capabilityMismatch,
  badBundles,
  bundleNotDeclared,
  badFormat,
  badMaxBytes,
  sizeOutOfRange,
  badFileName,
  badHash,
  hashMismatch,
  ackMismatch,
  emptyPlan,
}

/// Caller-supplied gate context. Every field defaults to the closed
/// state, so a caller that forgets to fill it in gets a rejection.
class HutatsuBackupPluginContext {
  const HutatsuBackupPluginContext({
    this.identityLoaded = false,
    this.isKidsProfile = true,
    this.incognito = true,
    this.enabledForProfile = false,
    this.grantedCapabilities = const {},
  });

  final bool identityLoaded;
  final bool isKidsProfile;
  final bool incognito;
  final bool enabledForProfile;
  final Set<HutatsuBackupPluginCapability> grantedCapabilities;
}

/// One declared operation (export or import) from the document.
class HutatsuBackupPluginOperationPlan {
  HutatsuBackupPluginOperationPlan._({
    required Set<BackupBundle> bundles,
    required this.format,
    required this.maxBytes,
    required this.suggestedFileName,
  }) : bundles = Set.unmodifiable(bundles);

  final Set<BackupBundle> bundles;
  final HutatsuBackupPluginFormat format;
  final int maxBytes;

  /// Export only; null for import and when not declared.
  final String? suggestedFileName;
}

/// Immutable, validated backup plugin plan. Only the parser creates one.
class HutatsuBackupPluginPlan {
  HutatsuBackupPluginPlan._({
    required this.id,
    required this.name,
    required this.version,
    required Set<HutatsuBackupPluginCapability> capabilities,
    required this.exportPlan,
    required this.importPlan,
  }) : capabilities = Set.unmodifiable(capabilities);

  final String id;
  final String name;
  final String version;
  final Set<HutatsuBackupPluginCapability> capabilities;
  final HutatsuBackupPluginOperationPlan? exportPlan;
  final HutatsuBackupPluginOperationPlan? importPlan;
}

/// Host-side export request. [dataApproved] is the user's explicit
/// per-operation approval and defaults to false (closed).
class HutatsuBackupPluginExportRequest {
  const HutatsuBackupPluginExportRequest({
    this.bundles = const {},
    this.dataApproved = false,
  });

  final Set<BackupBundle> bundles;
  final bool dataApproved;
}

/// A validated export the host may now produce. Immutable.
class HutatsuBackupPluginValidatedExport {
  HutatsuBackupPluginValidatedExport._({
    required Set<BackupBundle> bundles,
    required this.format,
    required this.maxBytes,
    required this.suggestedFileName,
  }) : bundles = Set.unmodifiable(bundles);

  final Set<BackupBundle> bundles;
  final HutatsuBackupPluginFormat format;
  final int maxBytes;
  final String? suggestedFileName;
}

/// Candidate import blob described by the host/plugin boundary.
/// [expectedSha256] is the pin the user confirmed out of band; it is
/// required and must match [sha256] exactly. Defaults are closed.
class HutatsuBackupPluginImportCandidate {
  const HutatsuBackupPluginImportCandidate({
    this.bundles = const {},
    this.formatWire = '',
    this.sha256 = '',
    this.expectedSha256 = '',
    this.sizeBytes = 0,
    this.fileName = '',
    this.dataApproved = false,
  });

  final Set<BackupBundle> bundles;
  final String formatWire;
  final String sha256;
  final String expectedSha256;
  final int sizeBytes;
  final String fileName;
  final bool dataApproved;
}

/// A validated import the host may now decrypt and apply. Immutable.
class HutatsuBackupPluginValidatedImport {
  HutatsuBackupPluginValidatedImport._({
    required Set<BackupBundle> bundles,
    required this.format,
    required this.sha256,
    required this.sizeBytes,
    required this.fileName,
  }) : bundles = Set.unmodifiable(bundles);

  final Set<BackupBundle> bundles;
  final HutatsuBackupPluginFormat format;
  final String sha256;
  final int sizeBytes;
  final String fileName;
}

/// Plugin acknowledgement of a finished export/import. Every field must
/// match the validated operation exactly; anything else is rejected.
class HutatsuBackupPluginAck {
  const HutatsuBackupPluginAck({
    this.operationWire = '',
    this.bundles = const {},
    this.formatWire = '',
    this.sha256 = '',
    this.sizeBytes = 0,
  });

  /// Exactly `export` or `import`.
  final String operationWire;
  final Set<BackupBundle> bundles;
  final String formatWire;
  final String sha256;
  final int sizeBytes;
}

class HutatsuBackupPluginResult<T> {
  const HutatsuBackupPluginResult.ok(this.value) : reject = null;
  const HutatsuBackupPluginResult.rejected(this.reject) : value = null;

  final T? value;
  final HutatsuBackupPluginReject? reject;
  bool get isOk => value != null;
}

abstract final class HutatsuBackupPlugin {
  static const int maxDocumentBytes = 64 * 1024;
  static const int schemaVersion = 1;

  /// Absolute blob bounds, whatever a document declares.
  static const int minBlobBytes = 32;
  static const int maxBlobBytes = 2 * 1024 * 1024;

  static const String fileNameSuffix = '.hutatsu-backup';

  static const Set<String> _topLevelFields = {
    'schemaVersion',
    'kind',
    'runtime',
    'id',
    'name',
    'version',
    'capabilities',
    'export',
    'import',
  };

  static const Set<String> _exportFields = {
    'bundles',
    'format',
    'maxBytes',
    'suggestedFileName',
  };

  static const Set<String> _importFields = {'bundles', 'format', 'maxBytes'};

  static final RegExp _idPattern =
      RegExp(r'^[a-z][a-z0-9]*(\.[a-z][a-z0-9-]*){2,}$');
  static final RegExp _versionPattern = RegExp(r'^\d+\.\d+\.\d+$');
  static final RegExp _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');
  static final RegExp _fileNamePattern =
      RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*$');

  /// Full gate: context first (Kids/incognito/unloaded identity never
  /// even parse untrusted bytes), then strict parse, then grants.
  static HutatsuBackupPluginResult<HutatsuBackupPluginPlan> prepare(
    List<int> bytes,
    HutatsuBackupPluginContext context,
  ) {
    final contextReject = _checkContext(context);
    if (contextReject != null) {
      return HutatsuBackupPluginResult.rejected(contextReject);
    }
    final parsed = parse(bytes);
    final plan = parsed.value;
    if (plan == null) return parsed;
    final grantReject = _checkGrants(plan, context);
    if (grantReject != null) {
      return HutatsuBackupPluginResult.rejected(grantReject);
    }
    return parsed;
  }

  /// Re-check a parsed plan against a fresh context before use.
  static HutatsuBackupPluginReject? evaluate(
    HutatsuBackupPluginPlan plan,
    HutatsuBackupPluginContext context,
  ) {
    return _checkContext(context) ?? _checkGrants(plan, context);
  }

  /// Validate an export request against the plan and a fresh context.
  /// Data approval is checked before any request field is read.
  static HutatsuBackupPluginResult<HutatsuBackupPluginValidatedExport>
      prepareExport(
    HutatsuBackupPluginPlan plan,
    HutatsuBackupPluginContext context,
    HutatsuBackupPluginExportRequest request,
  ) {
    HutatsuBackupPluginResult<HutatsuBackupPluginValidatedExport> reject(
      HutatsuBackupPluginReject reason,
    ) =>
        HutatsuBackupPluginResult.rejected(reason);

    final gate = _checkOperation(
      plan,
      context,
      HutatsuBackupPluginCapability.export,
    );
    if (gate != null) return reject(gate);
    if (!request.dataApproved) {
      return reject(HutatsuBackupPluginReject.dataNotApproved);
    }
    final operation = plan.exportPlan!;
    final bundleReject = _checkBundles(request.bundles, operation);
    if (bundleReject != null) return reject(bundleReject);
    return HutatsuBackupPluginResult.ok(
      HutatsuBackupPluginValidatedExport._(
        bundles: request.bundles,
        format: operation.format,
        maxBytes: operation.maxBytes,
        suggestedFileName: operation.suggestedFileName,
      ),
    );
  }

  /// Validate the plugin's export acknowledgement against the blob the
  /// host actually produced ([hostSha256]/[hostSizeBytes]). The ack
  /// must match operation, bundles, format, hash and size exactly, and
  /// the host blob itself must be inside the declared cap.
  static HutatsuBackupPluginReject? validateExportAck(
    HutatsuBackupPluginPlan plan,
    HutatsuBackupPluginContext context,
    HutatsuBackupPluginValidatedExport validated,
    String hostSha256,
    int hostSizeBytes,
    HutatsuBackupPluginAck ack,
  ) {
    final gate = _checkOperation(
      plan,
      context,
      HutatsuBackupPluginCapability.export,
    );
    if (gate != null) return gate;
    if (!_sha256Pattern.hasMatch(hostSha256)) {
      return HutatsuBackupPluginReject.badHash;
    }
    if (hostSizeBytes < minBlobBytes || hostSizeBytes > validated.maxBytes) {
      return HutatsuBackupPluginReject.sizeOutOfRange;
    }
    return _checkAck(
      ack,
      operationWire: 'export',
      bundles: validated.bundles,
      format: validated.format,
      sha256: hostSha256,
      sizeBytes: hostSizeBytes,
    );
  }

  /// Validate an import candidate. Context, grant and data approval
  /// are checked before any candidate field is read; then format,
  /// bundles, file name, size and the exact hash pin.
  static HutatsuBackupPluginResult<HutatsuBackupPluginValidatedImport>
      prepareImport(
    HutatsuBackupPluginPlan plan,
    HutatsuBackupPluginContext context,
    HutatsuBackupPluginImportCandidate candidate,
  ) {
    HutatsuBackupPluginResult<HutatsuBackupPluginValidatedImport> reject(
      HutatsuBackupPluginReject reason,
    ) =>
        HutatsuBackupPluginResult.rejected(reason);

    final gate = _checkOperation(
      plan,
      context,
      HutatsuBackupPluginCapability.import,
    );
    if (gate != null) return reject(gate);
    if (!candidate.dataApproved) {
      return reject(HutatsuBackupPluginReject.dataNotApproved);
    }
    final operation = plan.importPlan!;
    final format = HutatsuBackupPluginFormat.fromWire(candidate.formatWire);
    if (format == null || format != operation.format) {
      return reject(HutatsuBackupPluginReject.badFormat);
    }
    final bundleReject = _checkBundles(candidate.bundles, operation);
    if (bundleReject != null) return reject(bundleReject);
    if (!isSafeBackupFileName(candidate.fileName)) {
      return reject(HutatsuBackupPluginReject.badFileName);
    }
    if (candidate.sizeBytes < minBlobBytes ||
        candidate.sizeBytes > operation.maxBytes) {
      return reject(HutatsuBackupPluginReject.sizeOutOfRange);
    }
    if (!_sha256Pattern.hasMatch(candidate.sha256) ||
        !_sha256Pattern.hasMatch(candidate.expectedSha256)) {
      return reject(HutatsuBackupPluginReject.badHash);
    }
    if (candidate.sha256 != candidate.expectedSha256) {
      return reject(HutatsuBackupPluginReject.hashMismatch);
    }
    return HutatsuBackupPluginResult.ok(
      HutatsuBackupPluginValidatedImport._(
        bundles: candidate.bundles,
        format: format,
        sha256: candidate.sha256,
        sizeBytes: candidate.sizeBytes,
        fileName: candidate.fileName,
      ),
    );
  }

  /// Validate the plugin's import acknowledgement; it must match the
  /// validated import exactly, re-checked against a fresh context.
  static HutatsuBackupPluginReject? validateImportAck(
    HutatsuBackupPluginPlan plan,
    HutatsuBackupPluginContext context,
    HutatsuBackupPluginValidatedImport validated,
    HutatsuBackupPluginAck ack,
  ) {
    final gate = _checkOperation(
      plan,
      context,
      HutatsuBackupPluginCapability.import,
    );
    if (gate != null) return gate;
    return _checkAck(
      ack,
      operationWire: 'import',
      bundles: validated.bundles,
      format: validated.format,
      sha256: validated.sha256,
      sizeBytes: validated.sizeBytes,
    );
  }

  /// A plain backup file name: no separators, traversal, drive letter,
  /// control/bidi characters, leading dot, or foreign extension. The
  /// host must still store by hash, never by this name alone.
  static bool isSafeBackupFileName(String fileName) {
    if (fileName.length < fileNameSuffix.length + 1 ||
        fileName.length > 96 ||
        !fileName.endsWith(fileNameSuffix) ||
        fileName.contains('..') ||
        !_fileNamePattern.hasMatch(fileName)) {
      return false;
    }
    for (final rune in fileName.runes) {
      if (rune < 0x20 ||
          (rune >= 0x7F && rune <= 0x9F) ||
          (rune >= 0x202A && rune <= 0x202E) ||
          (rune >= 0x2066 && rune <= 0x2069) ||
          rune == 0x200B ||
          rune == 0xFEFF) {
        return false;
      }
    }
    return true;
  }

  static HutatsuBackupPluginReject? _checkAck(
    HutatsuBackupPluginAck ack, {
    required String operationWire,
    required Set<BackupBundle> bundles,
    required HutatsuBackupPluginFormat format,
    required String sha256,
    required int sizeBytes,
  }) {
    if (ack.operationWire != operationWire ||
        ack.formatWire != format.wireName ||
        ack.sha256 != sha256 ||
        ack.sizeBytes != sizeBytes ||
        ack.bundles.length != bundles.length ||
        !ack.bundles.containsAll(bundles)) {
      return HutatsuBackupPluginReject.ackMismatch;
    }
    return null;
  }

  static HutatsuBackupPluginReject? _checkBundles(
    Set<BackupBundle> bundles,
    HutatsuBackupPluginOperationPlan operation,
  ) {
    if (bundles.isEmpty) return HutatsuBackupPluginReject.badBundles;
    if (!operation.bundles.containsAll(bundles)) {
      return HutatsuBackupPluginReject.bundleNotDeclared;
    }
    return null;
  }

  static HutatsuBackupPluginReject? _checkOperation(
    HutatsuBackupPluginPlan plan,
    HutatsuBackupPluginContext context,
    HutatsuBackupPluginCapability capability,
  ) {
    final contextReject = _checkContext(context);
    if (contextReject != null) return contextReject;
    if (!plan.capabilities.contains(capability)) {
      return HutatsuBackupPluginReject.capabilityNotDeclared;
    }
    if (!context.grantedCapabilities.contains(capability)) {
      return HutatsuBackupPluginReject.capabilityNotGranted;
    }
    return null;
  }

  static HutatsuBackupPluginReject? _checkContext(
    HutatsuBackupPluginContext context,
  ) {
    if (!context.identityLoaded) {
      return HutatsuBackupPluginReject.identityNotLoaded;
    }
    if (context.isKidsProfile) {
      return HutatsuBackupPluginReject.kidsProfile;
    }
    if (context.incognito) return HutatsuBackupPluginReject.incognito;
    if (!context.enabledForProfile) {
      return HutatsuBackupPluginReject.notEnabledForProfile;
    }
    return null;
  }

  static HutatsuBackupPluginReject? _checkGrants(
    HutatsuBackupPluginPlan plan,
    HutatsuBackupPluginContext context,
  ) {
    for (final capability in plan.capabilities) {
      if (!context.grantedCapabilities.contains(capability)) {
        return HutatsuBackupPluginReject.capabilityNotGranted;
      }
    }
    return null;
  }

  /// Strict structural parse. Does not check profile context or
  /// grants; use [prepare] for the full gate.
  static HutatsuBackupPluginResult<HutatsuBackupPluginPlan> parse(
    List<int> bytes,
  ) {
    HutatsuBackupPluginResult<HutatsuBackupPluginPlan> reject(
      HutatsuBackupPluginReject reason,
    ) =>
        HutatsuBackupPluginResult.rejected(reason);

    if (bytes.length > maxDocumentBytes) {
      return reject(HutatsuBackupPluginReject.tooLarge);
    }
    final String text;
    try {
      text = utf8.decode(bytes);
    } on FormatException {
      return reject(HutatsuBackupPluginReject.malformed);
    }

    final scan = _scanKeys(text);
    if (scan == null) return reject(HutatsuBackupPluginReject.malformed);
    if (scan.duplicate) {
      return reject(HutatsuBackupPluginReject.duplicateKey);
    }
    for (final key in scan.keys) {
      if (_isCredentialKey(key)) {
        return reject(HutatsuBackupPluginReject.credentialField);
      }
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      return reject(HutatsuBackupPluginReject.malformed);
    }
    if (decoded is! Map<String, dynamic>) {
      return reject(HutatsuBackupPluginReject.malformed);
    }
    for (final key in decoded.keys) {
      if (!_topLevelFields.contains(key)) {
        return reject(HutatsuBackupPluginReject.unknownField);
      }
    }

    if (decoded['schemaVersion'] is! int ||
        decoded['schemaVersion'] != schemaVersion) {
      return reject(HutatsuBackupPluginReject.badSchemaVersion);
    }
    if (decoded['kind'] != 'backup') {
      return reject(HutatsuBackupPluginReject.badKind);
    }
    // Data only. Any code runtime is rejected outright; there is no
    // third-party code execution path in this seam.
    if (decoded['runtime'] != 'declarative') {
      return reject(HutatsuBackupPluginReject.badRuntime);
    }

    final id = decoded['id'];
    if (id is! String || id.length > 64 || !_idPattern.hasMatch(id)) {
      return reject(HutatsuBackupPluginReject.badId);
    }
    final name = decoded['name'];
    if (name is! String || !_isSafeName(name)) {
      return reject(HutatsuBackupPluginReject.badName);
    }
    final version = decoded['version'];
    if (version is! String ||
        version.length > 32 ||
        !_versionPattern.hasMatch(version) ||
        version.split('.').any((part) => part.length > 4)) {
      return reject(HutatsuBackupPluginReject.badVersion);
    }

    final rawCapabilities = decoded['capabilities'];
    if (rawCapabilities is! List ||
        rawCapabilities.isEmpty ||
        rawCapabilities.length >
            HutatsuBackupPluginCapability.values.length) {
      return reject(HutatsuBackupPluginReject.badCapability);
    }
    final capabilities = <HutatsuBackupPluginCapability>{};
    for (final raw in rawCapabilities) {
      if (raw is! String) {
        return reject(HutatsuBackupPluginReject.badCapability);
      }
      final capability = HutatsuBackupPluginCapability.fromWire(raw);
      if (capability == null || !capabilities.add(capability)) {
        return reject(HutatsuBackupPluginReject.badCapability);
      }
    }

    final exportResult = _parseOperation(
      decoded,
      'export',
      _exportFields,
      allowSuggestedFileName: true,
    );
    if (exportResult.reject != null) return reject(exportResult.reject!);
    final importResult = _parseOperation(
      decoded,
      'import',
      _importFields,
      allowSuggestedFileName: false,
    );
    if (importResult.reject != null) return reject(importResult.reject!);

    final exportPlan = exportResult.value;
    final importPlan = importResult.value;
    if (exportPlan == null && importPlan == null) {
      return reject(HutatsuBackupPluginReject.emptyPlan);
    }

    // Declared capabilities must exactly match what the document
    // uses: no consent bait and no silent extras.
    final used = <HutatsuBackupPluginCapability>{
      if (exportPlan != null) HutatsuBackupPluginCapability.export,
      if (importPlan != null) HutatsuBackupPluginCapability.import,
    };
    if (used.length != capabilities.length ||
        !used.containsAll(capabilities)) {
      return reject(HutatsuBackupPluginReject.capabilityMismatch);
    }

    return HutatsuBackupPluginResult.ok(
      HutatsuBackupPluginPlan._(
        id: id,
        name: name,
        version: version,
        capabilities: capabilities,
        exportPlan: exportPlan,
        importPlan: importPlan,
      ),
    );
  }

  static HutatsuBackupPluginResult<HutatsuBackupPluginOperationPlan?>
      _parseOperation(
    Map<String, dynamic> decoded,
    String field,
    Set<String> allowedFields, {
    required bool allowSuggestedFileName,
  }) {
    HutatsuBackupPluginResult<HutatsuBackupPluginOperationPlan?> reject(
      HutatsuBackupPluginReject reason,
    ) =>
        HutatsuBackupPluginResult.rejected(reason);

    if (!decoded.containsKey(field)) {
      return const HutatsuBackupPluginResult.ok(null);
    }
    final raw = decoded[field];
    if (raw is! Map<String, dynamic> || raw.isEmpty) {
      return reject(HutatsuBackupPluginReject.malformed);
    }
    for (final key in raw.keys) {
      if (!allowedFields.contains(key)) {
        return reject(HutatsuBackupPluginReject.unknownField);
      }
    }

    final rawBundles = raw['bundles'];
    if (rawBundles is! List ||
        rawBundles.isEmpty ||
        rawBundles.length > BackupBundle.values.length) {
      return reject(HutatsuBackupPluginReject.badBundles);
    }
    final bundles = <BackupBundle>{};
    for (final entry in rawBundles) {
      if (entry is! String) {
        return reject(HutatsuBackupPluginReject.badBundles);
      }
      BackupBundle? bundle;
      for (final candidate in BackupBundle.values) {
        if (candidate.name == entry) bundle = candidate;
      }
      if (bundle == null || !bundles.add(bundle)) {
        return reject(HutatsuBackupPluginReject.badBundles);
      }
    }

    final rawFormat = raw['format'];
    final format =
        rawFormat is String ? HutatsuBackupPluginFormat.fromWire(rawFormat) : null;
    if (format == null) {
      return reject(HutatsuBackupPluginReject.badFormat);
    }

    final maxBytes = raw['maxBytes'];
    if (maxBytes is! int || maxBytes < minBlobBytes || maxBytes > maxBlobBytes) {
      return reject(HutatsuBackupPluginReject.badMaxBytes);
    }

    String? suggestedFileName;
    if (allowSuggestedFileName && raw.containsKey('suggestedFileName')) {
      final rawName = raw['suggestedFileName'];
      if (rawName is! String || !isSafeBackupFileName(rawName)) {
        return reject(HutatsuBackupPluginReject.badFileName);
      }
      suggestedFileName = rawName;
    }

    return HutatsuBackupPluginResult.ok(
      HutatsuBackupPluginOperationPlan._(
        bundles: bundles,
        format: format,
        maxBytes: maxBytes,
        suggestedFileName: suggestedFileName,
      ),
    );
  }

  static bool _isSafeName(String name) {
    if (name.isEmpty || name.length > 64 || name.trim() != name) return false;
    for (final rune in name.runes) {
      if (rune < 0x20 ||
          (rune >= 0x7F && rune <= 0x9F) ||
          (rune >= 0x202A && rune <= 0x202E) ||
          (rune >= 0x2066 && rune <= 0x2069) ||
          rune == 0x200B ||
          rune == 0xFEFF) {
        return false;
      }
    }
    return true;
  }

  static bool _isCredentialKey(String key) {
    final normalized = key.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    const markers = [
      'password',
      'passwd',
      'token',
      'secret',
      'apikey',
      'credential',
      'authorization',
      'cookie',
      'session',
      'privatekey',
      'encryptionkey',
      'auth',
      'url',
      'endpoint',
      'webhook',
    ];
    return markers.any(normalized.contains);
  }

  /// Collects every object key in the document (any nesting) and
  /// detects duplicate keys inside one object, which jsonDecode would
  /// silently collapse. Returns null on structurally impossible
  /// input; jsonDecode remains the authority on JSON validity.
  static ({List<String> keys, bool duplicate})? _scanKeys(String text) {
    final keys = <String>[];
    var duplicate = false;
    final stack = <Set<String>?>[];
    var i = 0;
    while (i < text.length) {
      final char = text[i];
      if (char == '"') {
        final end = _stringEnd(text, i);
        if (end == null) return null;
        var j = end + 1;
        while (j < text.length && ' \t\n\r'.contains(text[j])) {
          j++;
        }
        if (j < text.length && text[j] == ':') {
          final String key;
          try {
            key = jsonDecode(text.substring(i, end + 1)) as String;
          } on FormatException {
            return null;
          }
          keys.add(key);
          if (stack.isNotEmpty && stack.last != null) {
            if (!stack.last!.add(key)) duplicate = true;
          }
        }
        i = end + 1;
      } else if (char == '{') {
        if (stack.length >= 32) return null;
        stack.add(<String>{});
        i++;
      } else if (char == '[') {
        if (stack.length >= 32) return null;
        stack.add(null);
        i++;
      } else if (char == '}' || char == ']') {
        if (stack.isEmpty) return null;
        stack.removeLast();
        i++;
      } else {
        i++;
      }
    }
    if (stack.isNotEmpty) return null;
    return (keys: keys, duplicate: duplicate);
  }

  static int? _stringEnd(String text, int start) {
    var i = start + 1;
    while (i < text.length) {
      final char = text[i];
      if (char == r'\') {
        i += 2;
        continue;
      }
      if (char == '"') return i;
      i++;
    }
    return null;
  }
}
