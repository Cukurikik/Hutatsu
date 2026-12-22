import '../di/injector_init_once.dart';
import '../hive/safe_box.dart';
import '../logging/error_reporting.dart';
import '../privacy/incognito_mode.dart';
import '../profiles/profile_scope.dart';
import '../profiles/viewer_profile.dart';
import '../reading/reader_prefs.dart';
import '../storage/profile_key_value_store.dart';
import '../supabase/supabase_service.dart';
import 'translation_runtime.dart';
import 'translation_settings.dart';

TranslationRuntime? _shared;

/// AY15: incognito flip counter for the identity epoch.
/// ValueNotifier only notifies on an actual change, so every
/// on/off transition counts exactly once and an on->off round
/// trip during a translation still moves the epoch.
int _incognitoFlips = 0;
bool _incognitoFlipCounterInstalled = false;

void _installIncognitoFlipCounter() {
  if (_incognitoFlipCounterInstalled) return;
  _incognitoFlipCounterInstalled = true;
  IncognitoMode.notifier.addListener(() => _incognitoFlips++);
}

/// Production [TranslationRuntime], wired without touching the
/// injector: settings from the registered [ReaderPrefs],
/// identity read live from the registered profile store +
/// Supabase session + [IncognitoMode] (same fail-closed inputs
/// as the AY8 party-mute wiring: guest, unloaded identity and
/// incognito never write), history in its own Hive box opened
/// lazily through the AY20 profile KV contract.
/// AY10: purge a deleted profile's translation history. Opens
/// the history box the same safe way the runtime does; a box
/// that cannot open purges nothing rather than throwing into
/// the profile-delete path.
/// AY12: returns whether the history row is actually gone.
/// A failed purge is logged, never silent, but still never
/// throws into the profile-delete path.
Future<bool> purgeTranslationHistoryForProfile(
  String ownerKey,
  String profileId,
) async {
  if (ownerKey.trim().isEmpty || profileId.trim().isEmpty) return false;
  try {
    final box = await openBoxSafely(TranslationHistoryStore.boxName);
    final purged = await TranslationHistoryStore(
      HiveProfileKeyValueStore(box),
    ).purgeProfile(ownerKey: ownerKey, profileId: profileId);
    if (!purged) {
      ErrorReporting.error(
        'translation history purge failed for deleted profile',
        context: 'translation',
      );
    }
    return purged;
  } catch (_) {
    // Delete must not fail because history could not be purged,
    // but the failure is reported, not swallowed.
    ErrorReporting.error(
      'translation history purge failed for deleted profile',
      context: 'translation',
    );
    return false;
  }
}

TranslationRuntime productionTranslationRuntime() =>
    _shared ??= TranslationRuntime(
      settingsProvider: () {
        if (!sl.isRegistered<ReaderPrefs>()) {
          return const TranslationSettings();
        }
        return sl<ReaderPrefs>().translationSettings;
      },
      identityProvider: () {
        final profileStore = sl.isRegistered<ViewerProfileStore>()
            ? sl<ViewerProfileStore>()
            : null;
        final loaded =
            profileStore != null && profileStore.isLoadedForCurrentUser;
        final profileId = loaded ? profileStore.dataProfileId : null;
        final owner = sl.isRegistered<SupabaseService>()
            ? sl<SupabaseService>().currentUserId()?.value ?? ''
            : '';
        _installIncognitoFlipCounter();
        return (
          ownerKey: owner,
          profileId: (profileId == null || profileId == kGuestProfileId)
              ? ''
              : profileId.value,
          incognito: IncognitoMode.on,
          // AY15 epoch: contextRevision bumps exactly when the
          // profile context is replaced (switchTo, a load
          // landing on another owner/active profile, guest
          // isolation) and never on a same-identity reload, so
          // a benign cloud merge does not invalidate an
          // in-flight translation while an A->B->A round trip
          // always does. Both counters only grow, so their sum
          // strictly increases on any transition. An
          // unregistered profile store reads 0; registration
          // later moves the epoch once, failing closed.
          epoch: (profileStore?.contextRevision.value ?? 0) + _incognitoFlips,
        );
      },
      historyStoreLoader: () async {
        try {
          final box = await openBoxSafely(TranslationHistoryStore.boxName);
          return TranslationHistoryStore(HiveProfileKeyValueStore(box));
        } catch (_) {
          return null;
        }
      },
    );
