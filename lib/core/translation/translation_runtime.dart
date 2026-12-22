import '../storage/profile_key_value_store.dart';
import 'plain_text_translation_service.dart';
import 'translation_settings.dart';

/// Live identity for translation history, re-read on every
/// record/list/clear: the runtime is born before login/profile
/// load, so a snapshot would write under the wrong profile (or
/// never write at all). Empty owner/profile (guest, unloaded)
/// and incognito are fail-closed.
typedef TranslationIdentity = ({
  String ownerKey,
  String profileId,
  bool incognito,

  /// AY15: monotonic context epoch. Value equality alone
  /// cannot see an A->B->A round trip (profile switch and
  /// back, incognito on and off) during the network call or
  /// while the history box opens: the live identity ends up
  /// value-identical to the captured one, yet the context
  /// the text was produced under was replaced twice. The
  /// production provider derives this from
  /// ViewerProfileStore.contextRevision (bumps exactly on
  /// context replacement, never on a same-identity reload)
  /// plus an incognito flip counter, so any round trip
  /// changes the epoch and the rechecks below fail closed.
  int epoch,
});

/// AY9 wiring for the AY20 one-door translation setting: resolves
/// the live [TranslationSettings] for real consumers (subtitle,
/// manga) and records/lists/clears the per-profile history.
/// Before this, the setting and the history store had no UI and
/// no consumer at all, so a user could not point the app at
/// their own translator instance and history was never written.
class TranslationRuntime {
  TranslationRuntime({
    required TranslationSettings Function() settingsProvider,
    required TranslationIdentity Function() identityProvider,
    required Future<TranslationHistoryStore?> Function() historyStoreLoader,
    int Function()? nowMs,
  }) : _settingsProvider = settingsProvider,
       _identityProvider = identityProvider,
       _historyStoreLoader = historyStoreLoader,
       _nowMs = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch);

  final TranslationSettings Function() _settingsProvider;
  final TranslationIdentity Function() _identityProvider;
  final Future<TranslationHistoryStore?> Function() _historyStoreLoader;
  final int Function() _nowMs;

  Future<TranslationHistoryStore?>? _storeFuture;

  /// Live settings; a provider that throws (prefs box not open
  /// yet) degrades to defaults instead of breaking translation.
  TranslationSettings get settings {
    try {
      return _settingsProvider();
    } catch (_) {
      return const TranslationSettings();
    }
  }

  /// Plain-text service honouring the live setting: the user's
  /// own instance wins, the dart-define owner chain is next, and
  /// the legacy endpoint is untouched when neither is configured.
  PlainTextTranslationService serviceFor([TranslationSettings? snapshot]) =>
      PlainTextTranslationService.withTranslationSettings(
        snapshot ?? settings,
      );

  String resolveTarget(TranslationSurface surface, String legacy) =>
      settings.resolveTarget(surface, legacy);

  String resolveSource(TranslationSurface surface, String legacy) =>
      settings.resolveSource(surface, legacy);

  /// Honest provider label for history entries.
  String get providerLabel => providerLabelFor(settings);

  String providerLabelFor(TranslationSettings snapshot) =>
      snapshot.hasOwnInstance ? snapshot.providerKind.name : 'legacy';

  Future<TranslationHistoryStore?> _store() async {
    final cached = _storeFuture;
    if (cached != null) return cached;
    final future = _historyStoreLoader();
    _storeFuture = future;
    final store = await future;
    // A failed open is not cached forever: the next call retries
    // instead of history staying dead for the whole session.
    if (store == null && identical(_storeFuture, future)) {
      _storeFuture = null;
    }
    return store;
  }

  bool _canPersist(TranslationIdentity identity) => canPersistForProfile(
    ownerKey: identity.ownerKey,
    profileId: identity.profileId,
    incognito: identity.incognito,
  );

  /// AY11: identity captured when a translation STARTS. Consumers
  /// pass it back to [record] as expectedIdentity, so a profile
  /// switch (or incognito turning on) during the network call can
  /// never file profile A's text under profile B's history.
  TranslationIdentity captureIdentity() => _identityProvider();

  /// Whether [identity] may persist anything (history/cache).
  bool identityCanPersist(TranslationIdentity identity) =>
      _canPersist(identity);

  static bool _sameIdentity(
    TranslationIdentity a,
    TranslationIdentity b,
  ) =>
      a.ownerKey == b.ownerKey &&
      a.profileId == b.profileId &&
      a.incognito == b.incognito &&
      // AY15: an A->B->A round trip is a different context
      // even though every value matches again.
      a.epoch == b.epoch;

  /// Records one successful translation. Returns whether it
  /// wrote. History-off, a surface the one setting does not
  /// govern, empty/unchanged text, guest/unloaded identity and
  /// incognito all write nothing — checked before store access.
  Future<bool> record({
    required TranslationSurface surface,
    required String sourceLanguage,
    required String targetLanguage,
    required String sourceText,
    required String translatedText,
    required String provider,
    TranslationIdentity? expectedIdentity,
  }) async {
    final current = settings;
    if (!current.historyEnabled || !current.surfaces.contains(surface)) {
      return false;
    }
    final source = sourceText.trim();
    final translated = translatedText.trim();
    if (source.isEmpty || translated.isEmpty || source == translated) {
      return false;
    }
    final identity = expectedIdentity ?? _identityProvider();
    if (!_canPersist(identity)) return false;
    // AY11: the live identity must still be the one that started
    // the translation; a switch during the network call (or
    // incognito turning on) records nothing anywhere.
    final live = _identityProvider();
    if (!_sameIdentity(live, identity) || !_canPersist(live)) {
      return false;
    }
    try {
      final store = await _store();
      if (store == null) return false;
      // Identity may have switched while the box opened: never
      // write the old profile's translation under the new one.
      final now = _identityProvider();
      if (!_sameIdentity(now, identity) || !_canPersist(now)) {
        return false;
      }
      return await store.record(
        ownerKey: identity.ownerKey,
        profileId: identity.profileId,
        incognito: identity.incognito,
        settings: current,
        entry: TranslationHistoryEntry(
          surface: surface,
          sourceLanguage: sourceLanguage,
          targetLanguage: targetLanguage,
          sourceText: source,
          translatedText: translated,
          provider: provider,
          atEpochMs: _nowMs(),
        ),
      );
    } catch (_) {
      return false;
    }
  }

  /// History for the live profile. Incognito, guest and
  /// unloaded identity see nothing: showing a previous
  /// profile's history on screen would leak it.
  Future<List<TranslationHistoryEntry>> listHistory() async {
    final identity = _identityProvider();
    if (!_canPersist(identity)) return const [];
    try {
      final store = await _store();
      if (store == null) return const [];
      // AY11: switched profile/incognito while the box opened:
      // the old profile's history must not surface on screen.
      final now = _identityProvider();
      if (!_sameIdentity(now, identity) || !_canPersist(now)) {
        return const [];
      }
      return await store.list(
        ownerKey: identity.ownerKey,
        profileId: identity.profileId,
      );
    } catch (_) {
      return const [];
    }
  }

  /// Clears only the live profile's history. Incognito/guest/
  /// unloaded clear nothing (there is no profile to clear).
  Future<bool> clearHistory() async {
    final identity = _identityProvider();
    if (!_canPersist(identity)) return false;
    try {
      final store = await _store();
      if (store == null) return false;
      // AY11: switched profile/incognito while the box opened:
      // never delete the old profile's history from the new one.
      // Incognito from the start is already a no-op above.
      final now = _identityProvider();
      if (!_sameIdentity(now, identity) || !_canPersist(now)) {
        return false;
      }
      await store.clear(
        ownerKey: identity.ownerKey,
        profileId: identity.profileId,
      );
      return true;
    } catch (_) {
      return false;
    }
  }
}
