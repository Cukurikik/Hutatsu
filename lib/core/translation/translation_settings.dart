import 'dart:convert';

import 'package:dio/dio.dart';

import '../net/host_guard.dart';
import '../storage/profile_key_value_store.dart';
import 'translator_chain.dart';

/// AY20: one translation setting for subtitle, manga and novel,
/// pointing at the owner's own translator instance, plus a
/// per-profile history that incognito never writes.
///
/// Before this, the three surfaces each had (or lacked) their own
/// setting: subtitle target in PlaybackPrefs, manga source/target/
/// engine/provider in ReaderPrefs, novel nothing — and the owner
/// translator chain could only be configured by dart-define, so a
/// user could not point the app at their own Lingva /
/// deep-translator / google-translate-api-x instance at all.
///
/// Rules kept from TranslatorChain: no public endpoint is ever
/// baked in or fallen back to. An unset/invalid instance means
/// [buildChain] returns null (fail-closed), never a stranger's
/// public instance. Only the owner's existing translator kinds
/// exist here; no new service is introduced.

/// Surface a translation belongs to.
enum TranslationSurface { subtitle, manga, novel }

class TranslationSettings {
  const TranslationSettings({
    this.sourceLanguage = 'auto',
    this.targetLanguage = '',
    this.providerKind = TranslatorProviderKind.lingva,
    this.instanceBaseUrl = '',
    this.historyEnabled = true,
    this.surfaces = const {
      TranslationSurface.subtitle,
      TranslationSurface.manga,
      TranslationSurface.novel,
    },
  });

  /// Source language code, or 'auto'.
  final String sourceLanguage;

  /// Target language code; '' = not set (legacy per-surface value wins).
  final String targetLanguage;

  /// Which of the owner's translator kinds the instance speaks.
  final TranslatorProviderKind providerKind;

  /// Base URL of the user's own instance; '' = none configured.
  final String instanceBaseUrl;

  /// Whether successful translations are recorded per profile.
  final bool historyEnabled;

  /// Surfaces this one setting governs.
  final Set<TranslationSurface> surfaces;

  static final RegExp _languageCode =
      RegExp(r'^[a-zA-Z]{2,3}(-[a-zA-Z0-9]{2,8})?$');

  /// Normalized language code (primary subtag lowercased), or null
  /// when [raw] is not a plausible code. 'auto' only when allowed.
  static String? normalizeLanguageCode(String? raw,
      {bool allowAuto = false}) {
    final value = raw?.trim() ?? '';
    if (allowAuto && value.toLowerCase() == 'auto') return 'auto';
    if (!_languageCode.hasMatch(value)) return null;
    final parts = value.split('-');
    parts[0] = parts[0].toLowerCase();
    return parts.join('-');
  }

  /// Normalized own-instance base URL, or null when unusable:
  /// HTTPS only (HTTP only for localhost dev), no credentials in
  /// the URL, no query/fragment (tokens do not ride URLs), no
  /// trailing slash.
  static String? normalizeInstanceBaseUrl(String? raw) {
    final value = raw?.trim() ?? '';
    if (value.isEmpty) return null;
    final uri = Uri.tryParse(value);
    if (uri == null || uri.host.isEmpty) return null;
    if (isBlockedMetadataHost(uri.host)) return null;
    if (uri.userInfo.isNotEmpty || uri.hasQuery || uri.hasFragment) {
      return null;
    }
    final isLocalhost = uri.host == 'localhost' || uri.host == '127.0.0.1';
    if (uri.scheme != 'https' && !(uri.scheme == 'http' && isLocalhost)) {
      return null;
    }
    return value.replaceAll(RegExp(r'/+$'), '');
  }

  bool get hasOwnInstance => normalizeInstanceBaseUrl(instanceBaseUrl) != null;

  TranslationSettings copyWith({
    String? sourceLanguage,
    String? targetLanguage,
    TranslatorProviderKind? providerKind,
    String? instanceBaseUrl,
    bool? historyEnabled,
    Set<TranslationSurface>? surfaces,
  }) => TranslationSettings(
    sourceLanguage: sourceLanguage ?? this.sourceLanguage,
    targetLanguage: targetLanguage ?? this.targetLanguage,
    providerKind: providerKind ?? this.providerKind,
    instanceBaseUrl: instanceBaseUrl ?? this.instanceBaseUrl,
    historyEnabled: historyEnabled ?? this.historyEnabled,
    surfaces: surfaces ?? this.surfaces,
  );

  /// The one target for [surface]: this setting when it governs the
  /// surface and a target is set, else the legacy per-surface value.
  String resolveTarget(TranslationSurface surface, String legacy) {
    final own = normalizeLanguageCode(targetLanguage);
    if (own != null && surfaces.contains(surface)) return own;
    return legacy.trim();
  }

  /// The one source for [surface], same rule as [resolveTarget].
  String resolveSource(TranslationSurface surface, String legacy) {
    final own = normalizeLanguageCode(sourceLanguage, allowAuto: true);
    if (own != null && own != 'auto' && surfaces.contains(surface)) {
      return own;
    }
    return legacy.trim();
  }

  /// Chain against the user's own instance, or null when none is
  /// configured/valid — fail-closed, no public fallback.
  TranslatorChain? buildChain({bool Function()? isAllowed, Dio? dio}) {
    final base = normalizeInstanceBaseUrl(instanceBaseUrl);
    if (base == null) return null;
    return TranslatorChain(
      providers: [
        HttpTranslatorProvider(kind: providerKind, baseUrl: base, dio: dio),
      ],
      cache: MemoryTranslatorCache(),
      isAllowed: isAllowed,
    );
  }

  Map<String, Object?> toMap() => {
        'sourceLanguage': sourceLanguage,
        'targetLanguage': targetLanguage,
        'providerKind': providerKind.name,
        'instanceBaseUrl': instanceBaseUrl,
        'historyEnabled': historyEnabled,
        'surfaces': [for (final s in surfaces) s.name],
      };

  /// Junk-tolerant restore: unknown/wrong-typed values fall back to
  /// defaults instead of trusting a tampered backup.
  factory TranslationSettings.fromMap(Map<Object?, Object?>? raw) {
    if (raw == null) return const TranslationSettings();
    final surfaces = <TranslationSurface>{};
    final rawSurfaces = raw['surfaces'];
    if (rawSurfaces is List) {
      for (final name in rawSurfaces) {
        for (final surface in TranslationSurface.values) {
          if (surface.name == name) surfaces.add(surface);
        }
      }
    }
    return TranslationSettings(
      sourceLanguage:
          normalizeLanguageCode(raw['sourceLanguage']?.toString(),
                  allowAuto: true) ??
              'auto',
      targetLanguage:
          normalizeLanguageCode(raw['targetLanguage']?.toString()) ?? '',
      providerKind: TranslatorProviderKind.values.firstWhere(
        (kind) => kind.name == raw['providerKind'],
        orElse: () => TranslatorProviderKind.lingva,
      ),
      instanceBaseUrl:
          normalizeInstanceBaseUrl(raw['instanceBaseUrl']?.toString()) ?? '',
      historyEnabled: raw['historyEnabled'] != false,
      surfaces: surfaces.isEmpty
          ? const {
              TranslationSurface.subtitle,
              TranslationSurface.manga,
              TranslationSurface.novel,
            }
          : surfaces,
    );
  }
}

/// One recorded translation. Texts are truncated on record so a
/// whole subtitle file never lands in history.
class TranslationHistoryEntry {
  const TranslationHistoryEntry({
    required this.surface,
    required this.sourceLanguage,
    required this.targetLanguage,
    required this.sourceText,
    required this.translatedText,
    required this.provider,
    required this.atEpochMs,
  });

  final TranslationSurface surface;
  final String sourceLanguage;
  final String targetLanguage;
  final String sourceText;
  final String translatedText;
  final String provider;
  final int atEpochMs;

  static const int maxTextChars = 500;

  TranslationHistoryEntry truncated() => TranslationHistoryEntry(
        surface: surface,
        sourceLanguage: sourceLanguage,
        targetLanguage: targetLanguage,
        sourceText: _cut(sourceText),
        translatedText: _cut(translatedText),
        provider: provider,
        atEpochMs: atEpochMs,
      );

  static String _cut(String value) =>
      value.length <= maxTextChars ? value : value.substring(0, maxTextChars);

  Map<String, Object?> toMap() => {
        'surface': surface.name,
        'sourceLanguage': sourceLanguage,
        'targetLanguage': targetLanguage,
        'sourceText': sourceText,
        'translatedText': translatedText,
        'provider': provider,
        'atEpochMs': atEpochMs,
      };

  static TranslationHistoryEntry? tryFromMap(Object? raw) {
    if (raw is! Map) return null;
    final surface = TranslationSurface.values
        .where((s) => s.name == raw['surface'])
        .firstOrNull;
    final sourceText = raw['sourceText'];
    final translatedText = raw['translatedText'];
    final at = raw['atEpochMs'];
    if (surface == null ||
        sourceText is! String ||
        translatedText is! String ||
        at is! int) {
      return null;
    }
    return TranslationHistoryEntry(
      surface: surface,
      sourceLanguage: raw['sourceLanguage']?.toString() ?? 'auto',
      targetLanguage: raw['targetLanguage']?.toString() ?? '',
      sourceText: sourceText,
      translatedText: translatedText,
      provider: raw['provider']?.toString() ?? '',
      atEpochMs: at,
    );
  }
}

/// Per-profile translation history. Incognito, history-off and an
/// empty identity write nothing — checked before any store access.
class TranslationHistoryStore {
  TranslationHistoryStore(this._store, {this.maxEntries = 50});

  /// Own Hive box (hashed owner+profile keys; see purgeProfile).
  static const String boxName = 'translation_history';

  final ProfileKeyValueStore _store;
  final int maxEntries;

  String _key(String ownerKey, String profileId) => profileScopedKey(
        namespace: 'translation_history',
        ownerKey: ownerKey,
        profileId: profileId,
      );

  /// Records [entry] newest-first, deduped by surface+direction+
  /// source text, capped at [maxEntries]. Returns whether it wrote.
  Future<bool> record({
    required String ownerKey,
    required String profileId,
    required bool incognito,
    required TranslationSettings settings,
    required TranslationHistoryEntry entry,
  }) async {
    if (!settings.historyEnabled ||
        !canPersistForProfile(
            ownerKey: ownerKey, profileId: profileId, incognito: incognito)) {
      return false;
    }
    final existing = await list(ownerKey: ownerKey, profileId: profileId);
    final kept = existing.where((e) =>
        !(e.surface == entry.surface &&
            e.sourceLanguage == entry.sourceLanguage &&
            e.targetLanguage == entry.targetLanguage &&
            e.sourceText == entry.sourceText));
    final next = [entry.truncated(), ...kept].take(maxEntries).toList();
    await _store.write(
        _key(ownerKey, profileId),
        jsonEncode([for (final e in next) e.toMap()]));
    return true;
  }

  Future<List<TranslationHistoryEntry>> list({
    required String ownerKey,
    required String profileId,
  }) async {
    if (ownerKey.trim().isEmpty || profileId.trim().isEmpty) return const [];
    final raw = await _store.read(_key(ownerKey, profileId));
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      // AY12: cap on read too — a restored or hand-edited row
      // must not resurrect unbounded plaintext history past the
      // record-time caps.
      return [
        for (final row in decoded)
          ?TranslationHistoryEntry.tryFromMap(row)?.truncated(),
      ].take(maxEntries).toList();
    } catch (_) {
      return const [];
    }
  }

  /// AY12: scrub before delete. The row is plaintext, so a
  /// delete that fails must not leave the history alive: the
  /// value is overwritten with an empty list first, then the
  /// key is deleted. Either step succeeding means the history
  /// is gone; only both failing throws.
  Future<void> _scrub(String key) async {
    Object? failure;
    var scrubbed = false;
    try {
      await _store.write(key, '[]');
      scrubbed = true;
    } catch (error) {
      failure = error;
    }
    var deleted = false;
    try {
      await _store.delete(key);
      deleted = true;
    } catch (error) {
      failure ??= error;
    }
    if (scrubbed || deleted) return;
    final error = failure;
    if (error != null) throw error;
    throw StateError('translation history scrub failed');
  }


  Future<void> clear({
    required String ownerKey,
    required String profileId,
  }) =>
      _scrub(_key(ownerKey, profileId));

  /// AY10: profile-deletion purge. The history key is a hash of
  /// owner+profile, so the orphan sweep can never name its
  /// owner from the key alone — the delete path, which knows
  /// both, must remove the row here or it outlives the profile
  /// and resurrects under a recycled profile id. An empty
  /// identity purges nothing (no wildcard delete).
  /// AY12: returns whether the row is actually gone (scrubbed
  /// or deleted) so a failed purge is never silent; never
  /// throws into the profile-delete path.
  Future<bool> purgeProfile({
    required String ownerKey,
    required String profileId,
  }) async {
    if (ownerKey.trim().isEmpty || profileId.trim().isEmpty) return false;
    try {
      await _scrub(_key(ownerKey, profileId));
      return true;
    } catch (_) {
      return false;
    }
  }
}
