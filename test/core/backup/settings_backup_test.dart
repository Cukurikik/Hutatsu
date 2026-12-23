import 'dart:io';
import 'package:hive/hive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/backup/settings_backup.dart';

void main() {
  _driftGuard();
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp();
    Hive.init(dir.path);
    await Hive.openBox('playback_prefs');
    await Hive.openBox('viewer_profiles');
    // A typed Box<Map> — the codec must read/write it without a type-mismatch.
    await Hive.openBox<Map>('title_prefs');
  });
  tearDown(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  test('build dumps open boxes and merge overwrites them', () async {
    Hive.box('playback_prefs').put('defaultSpeed', 1.5);
    final data = SettingsBackup().build();
    await Hive.box('playback_prefs').clear();
    await SettingsBackup().merge(data);
    expect(Hive.box('playback_prefs').get('defaultSpeed'), 1.5);
  });

  test('merge skips boxes that are not open (no throw)', () async {
    await SettingsBackup().merge({
      'not_open_box': {'x': 1},
    });
  });

  test(
    'restores the last tracker view without backing up sign-in data',
    () async {
      final selection = await Hive.openBox('tracker_switch_prefs');
      await selection.put('lastTracker', 'AniList');
      final auth = await Hive.openBox('anilist');
      await auth.put('token', 'test-only-token');

      final backup = SettingsBackup().build();
      expect(backup['tracker_switch_prefs'], {'lastTracker': 'AniList'});
      expect(backup.containsKey('anilist'), isFalse);
      await selection.clear();
      await SettingsBackup().merge(backup);
      expect(selection.get('lastTracker'), 'AniList');
      expect(auth.get('token'), 'test-only-token');
    },
  );

  test('backs up viewer profile metadata', () async {
    final profile = {
      'id': 'default',
      'name': 'Home',
      'avatar': 0,
      'isKids': false,
    };
    Hive.box('viewer_profiles').put('profiles:local', [profile]);

    final data = SettingsBackup().build();
    await Hive.box('viewer_profiles').clear();
    await SettingsBackup().merge(data);

    expect(Hive.box('viewer_profiles').get('profiles:local'), [profile]);
  });


  test('merge refuses boxes outside the backup allowlist', () async {
    final ledger = await Hive.openBox<Map>('activity_ledger');
    final auth = await Hive.openBox('auth_cache');
    await SettingsBackup().merge({
      'activity_ledger': {
        'injected': {'recordedMs': 999999},
      },
      'auth_cache': {'token': 'injected'},
      'playback_prefs': {'defaultSpeed': 2.0},
    });
    expect(ledger.containsKey('injected'), isFalse);
    expect(auth.containsKey('token'), isFalse);
    expect(Hive.box('playback_prefs').get('defaultSpeed'), 2.0);
  });

  // Regression: title_prefs is opened as Box<Map>; an untyped Hive.box() throws.
  test('handles a Box<Map>-typed box without a type mismatch', () async {
    Hive.box<Map>('title_prefs').put('src::1', {'quality': '720p'});
    final data = SettingsBackup().build(); // must NOT throw
    expect(data['title_prefs'], {
      'src::1': {'quality': '720p'},
    });
    await Hive.box<Map>('title_prefs').clear();
    await SettingsBackup().merge(data);
    expect(Hive.box<Map>('title_prefs').get('src::1'), {'quality': '720p'});
  });
}

// The real bug wasn't any one missing box — it was drift. The list was written
// once and never revisited, so every settings box added afterwards silently
// fell out of backup (nav_prefs was missing the same day it was created).
// This fails when a new `boxName` appears in lib/ and nobody has decided
// whether it belongs in a backup.
void _driftGuard() {
  group('settings backup coverage', () {
    /// Boxes deliberately left out, each with the reason it must stay out.
    /// Adding one here is a decision; leaving a box in neither list is a bug.
    const excluded = <String, String>{
      // Rotasi RB6: marker seed repo bawaan sekali jalan; restore
      // tidak boleh membangkitkan repo yang pengguna hapus.
      'default_repo_seed': 'one-shot default repo seed marker',
      // Meta versi penyimpanan global: device-local, dihitung
      // ulang dari versi aplikasi, bukan pengaturan pengguna.
      'hutatsu_meta': 'device-local storage version meta',
      // Sync cursors/meta are device-local progress markers;
      // restoring stale cursors could skip or replay mutations.
      'library_sync_meta': 'device-local sync cursors and meta',
      // The pattern usually carries a private API key, so a backup file must
      // not copy it around.
      // Entri impor backup aplikasi lain menunggu pencocokan katalog:
      // ter-scope per profil dan bisa diimpor ulang dari file asalnya;
      // backup tidak boleh membangkitkan data profil yang sudah dipurge.
      'foreign_import_library': 'profile-scoped pending import, re-importable',
      'custom_poster_source':
          'Holds a poster-service URL that usually contains a private key',
      // Secrets / tokens — must never leave the device in a backup file.
      'anilist': 'oauth token',
      'mal': 'oauth token',
      'simkl': 'oauth token',
      'mangabaka': 'oauth token',
      'betaseries': 'oauth token',
      'discord': 'rpc token',
      'auth_cache': 'session cache',
      // Device-local deleted-account tombstone: a backup must
      // neither carry it to another device nor restore one.
      'account_tombstones': 'deleted-account tombstone',
      // Parent PIN verifier + child day reports: device-local
      // only, never exported/restored via a settings backup (B18).
      'parental_controls': 'parent PIN verifier and local child reports',
      // Audit skills B17: per-profile offline catalogue cache is
      // device-local and rebuilt from the network; a backup must
      // not carry one profile's cached catalogue to another device.
      'offline_catalog_cache': 'device-local offline cache',
      // C8: TV playback prefs are owner+profile-scoped device
      // choices; restoring raw keys could import another account's.
      'tv_playback_prefs': 'owner+profile-scoped TV playback prefs',
      // BE8/P4: process-death session snapshot is ephemeral and
      // device-local; restoring it elsewhere would offer a stale
      // session from another device.
      'session_snapshot': 'ephemeral process-death session',
      'stremio_installations': 'requires device-local secure addon URLs',
      // Device-specific: holds a SAF content:// URI that is meaningless (and
      // unwritable) on another device.
      'download_prefs': 'device-specific download location',
      // Reference source ids the restoring device may not have installed.
      'pinned_sources': 'source ids',
      // Smart-list rules are keyed by a hash of owner:profile; a restore
      // under another identity could never read them, and copying the
      // names across accounts would leak one profile's lists to another.
      'library_smart_lists': 'identity-bound smart-list rules (UX20)',
      // Carried by the Notifications bundle instead (NotificationsBackup).
      'subscriptions': 'notifications bundle',
      // Per account+profile release opt-ins with scheduled local alerts;
      // restoring them elsewhere would resurrect another profile's alerts.
      'release_subscriptions': 'device-local release alerts',
      // Per-profile detail restore snapshots: ephemeral UI state with
      // a freshness window, device-local like release alerts.
      'detail_restoration': 'device-local detail restore snapshots',
      // Site-extension hash pins + per-profile enable state must not
      // resurrect extensions on another device via restore.
      'hutatsu_site_ext': 'device-local extension pins',
      'zmode_matches': 'source ids',
      // Per-profile last-successful source for Detail transparency:
      // device-local evidence naming source ids, like zmode_matches.
      'detail_source_transparency': 'source ids',
      // Installed sources — carried by the separate Sources bundle.
      'provider_settings': 'sources bundle',
      'provider_registry': 'sources bundle',
      'provider_repos': 'sources bundle',
      // Which profile has which source. Carried in the Sources bundle instead
      // (as a merge), so the lists restore together with the sources they name.
      'profile_sources': 'sources bundle',
      'cs_repos': 'sources bundle',
      'aniyomi_installed': 'sources bundle',
      'lnreader_plugins': 'sources bundle',
      'nuvio_repos': 'sources bundle',
      'seanime_repos': 'sources bundle',
      'shosetsu_repos': 'sources bundle',
      // Ronde 58: Hayase repos ride the Sources bundle (hayaseRepos,
      // no extension code); P2P consent is device-local and must
      // never be restored onto another device/profile.
      'hayase_repos': 'sources bundle',
      'echo_repos': 'sources bundle',
      // Ronde 76: favorites/playlists/history/queue hold
      // extension-opaque trackJson; restoring it onto another
      // device/profile would hand a foreign payload to an
      // extension that never issued it there. Local only.
      'echo_library': 'local per-profile music library, never restored',
      // Ronde 75 drift fix: saved links are local per-profile
      // and never fetched/synced/indexed, so they are not
      // settings and must not ride a settings restore.
      'saved_links': 'local per-profile saved links, never restored',
      // Detail v2: personal rating/notes/tags are local
      // per-profile and never synced, so they must not ride a
      // settings restore into another profile/device.
      'personal_titles': 'local per-profile personal notes, never restored',
      'torrent_privacy': 'device-local P2P consent, never restored',
      // Managed Extensions installed records + per-profile
      // opt-in/explicit-selection/consent: device-local
      // trust state that must never be restored onto
      // another device or profile; extensions reinstall
      // through the verified index instead.
      'hutatsu_managed_extensions':
          'device-local installed records and consent, never restored',
      // User data — carried by the library backup, not settings.
      'my_list': 'library backup',
      'watch_history': 'library backup',
      'read_history': 'library backup',
      'resume_positions': 'library backup',
      'read_positions': 'library backup',
      'list_status': 'library backup',
      'list_categories': 'library backup',
      'tracker_bindings': 'library backup',
      // Offline Detail snapshots: identity-scoped cache, re-fetched online;
      // restoring one onto another device/profile would defeat its gate.
      'detail_offline_cache': 'identity-scoped offline cache, never restored',
      'my_list_series_groups': 'library backup',
      // C5 sync state (queue/mirror/conflicts/cursor + device id):
      // account- and device-scoped engine state, rebuilt by sync;
      // restoring it onto another device would replay mutations
      // under the wrong device identity.
      'cloud_sync_v1': 'sync engine state, device-scoped',
      // Pending tracker writes are account-bound replay state:
      // restoring them under another sign-in could replay a
      // remove/status write against the wrong tracker account.
      'tracker_retry_queue':
          'account-bound pending tracker writes, never restored',
      'detail_handoff_local': 'handoff dismissal memory, device-scoped',
      // Ronde 70: smart collection definitions are backed up by
      // LibraryBackup for the ACTIVE profile only; carrying the
      // whole box in SettingsBackup would duplicate that restore
      // path and break the active-profile-only rule.
      'smart_collections': 'library backup, active profile only',
      'reader_overrides': 'per-title, library-shaped',
      'chapter_downloads': 'downloads, not settings',
      'downloads': 'downloads, not settings',
      // Caches and transient state — regenerated, never restored.
      'logo_cache': 'cache',
      'provider_js_cache': 'cache',
      'episode_meta': 'cache',
      'cf_clearance': 'cache',
      'genre_catalog': 'cache',
      // Legacy name only: StremioHomeCache moved to files and deletes this
      // box on sight, so there is nothing to restore from it.
      'stremio_home_cache': 'legacy cache box, deleted on sight',
      // Icon URLs picked back up the next time a repo index is read.
      'source_icons': 'cache',
      'source_health': 'transient',
      'zmode_source_score': 'derived play counts, rebuilt from use',
      'updates': 'transient',
      'announcements': 'notifications bundle',
      'search_history': 'transient',
      'content_mode': 'restored per device',
      'home_cache': 'cache',
      // Ronde 52: device-local DEX trust pins; restoring pins would
      // import trust decisions made on another device.
      'dex_trust_pins': 'device-local trust pins, never restored',
      // Ronde 55: persistent index cache is device-local cache;
      // restoring it would import freshness claims (and evidence
      // about configured manifest URLs that stay in secure storage).
      'index_cache': 'device-local index cache, never restored',
      // Bounded public catalogue HTTP cache: device-local cache
      // scoped per owner+profile; restoring it would import
      // freshness claims (and another identity's entries).
      'catalog_http_cache': 'device-local catalogue cache, never restored',
      // Ronde 57 review LOW: *BoxName constants (installed/repos/
      // nsfw/enabled per DEX ecosystem) escaped this guard
      // because the scan only matched plain `boxName =`. They
      // are classified here and the scan below now catches
      // every *BoxName constant.
      'aniyomi_repos': 'sources bundle',
      'mihon_installed': 'sources bundle',
      'mihon_repos': 'sources bundle',
      'tsundoku_installed': 'sources bundle',
      'tsundoku_repos': 'sources bundle',
      'ireader_installed': 'sources bundle',
      'ireader_repos': 'sources bundle',
      'lnreader_repos': 'sources bundle',
      'kotatsu_installed': 'sources bundle',
      'kotatsu_repos': 'sources bundle',
      // Sticky NSFW labels are re-derived from the index on
      // restore, never imported from a backup file.
      'ireader_nsfw': 'sources bundle, label re-derived',
      'kotatsu_nsfw': 'sources bundle, label re-derived',
      // Per-source opt-in is a device decision; a restore must
      // not silently enable hundreds of plugin sources.
      'kotatsu_enabled': 'device-local opt-in, never restored',
      // Plugin seam: records pin verified artifact files on
      // this device and carry per-profile consent/enabled
      // switches; restoring them would import install and
      // consent decisions without the verified artifacts.
      'hutatsu_plugins': 'device-local plugin installs + consent, never restored',
      'tmdb_banner_cache_v4': 'cache',
      // Ronde 67: per-profile statistics ledger is device-local by
      // design; restoring it would import another device's (or a
      // locked profile's) activity into this profile.
      'activity_ledger': 'device-local per-profile statistics, never restored',
      // Device-local transfer commit journal/idempotency marks (round 69):
      // restoring them elsewhere would fake applied transfers.
      'transfer_journal': 'device-local transfer journal, never restored',
      // B3: personal rating/note/tags are account+profile-scoped
      // and sync only under per-collection opt-in; restoring raw
      // scoped keys could import another account/profile's notes.
      'personal_annotation_sync_v1':
          'account+profile-scoped personal annotations, opt-in sync only, never restored raw',
      // EA2: music favourites/history/playlists are per-profile user
      // data, not settings; carrying the whole box would restore
      // every profile at once. Library-backup support is a
      // follow-up, so for now it is never settings-restored.
      'music_library': 'per-profile music user data, not settings',
      // AY16: orphan-sweep grace marks are device-local hashes;
      // restoring them elsewhere would import another device's
      // deletion clock and could purge rows without grace here.
      'profile_orphan_sweep':
          'device-local orphan grace marks, never restored',
      // AY20 hashed per-profile rows: restoring raw hashed keys
      // could import another account/profile's plaintext
      // translation history / mute list.
      'translation_history':
          'per-profile plaintext translation history, never restored',
      'watch_chat_mute': 'per-profile party mute list, never restored',
    };

    test('every settings box is either backed up or explicitly excluded', () {
      final declared = <String>{};
      final re = RegExp(r"[A-Za-z]*[Bb]oxName\s*=\s*'([a-z0-9_]+)'");
      for (final f in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        for (final m in re.allMatches(f.readAsStringSync())) {
          declared.add(m.group(1)!);
        }
      }
      expect(declared, isNotEmpty, reason: 'the scan itself must find boxes');

      final unclassified =
          declared
              .where((b) => !SettingsBackup.boxNames.contains(b))
              .where((b) => !excluded.containsKey(b))
              .toList()
            ..sort();

      expect(
        unclassified,
        isEmpty,
        reason:
            'These Hive boxes are neither backed up nor listed as excluded.\n'
            'Add each to SettingsBackup.boxNames if it holds user settings, or\n'
            'to this test\'s `excluded` map with the reason it should not be\n'
            'restored: $unclassified',
      );
    });

    test('no backed-up box is also on the excluded list', () {
      for (final b in SettingsBackup.boxNames) {
        expect(excluded.containsKey(b), isFalse, reason: '$b is in both lists');
      }
    });
  });
}
