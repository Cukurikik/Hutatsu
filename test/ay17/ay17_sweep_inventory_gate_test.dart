import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';

/// AY17 RB2: gate inventaris sapuan anti-drift (jarum P1 #2 review
/// AY15). Daftar box sapuan hapus-profil dulu hard-coded di dalam
/// metode tanpa pin ke deklarasi pemakai profileScopedKey, dan
/// pendefinisi purge per-profil tidak terpin ke wiring
/// onProfileDataDeleted — store per-profil baru bisa lahir yatim
/// senyap persis SmartListStore sebelum AY16. Gate ini merah bila:
/// (1) file lib memakai profileScopedKey/profileScopePrefix tapi
/// tidak ada di inventaris file->box di bawah, atau box-nya tidak
/// ada di profileSweepBoxNames; (2) file lib mendefinisikan purge
/// per-profil tapi disposisinya (wired injector / ter-cover
/// sapuan / subclass / pemanggil lain) tidak terdaftar+terbukti.
void main() {
  // File pemakai kunci scoped -> box Hive tempat kunci itu hidup.
  // Box wajib ada di profileSweepBoxNames. File baru yang menulis
  // kunci scoped WAJIB ditambah di sini + box-nya ke sapuan (atau
  // wiring forgetProfile), kalau tidak gate ini merah.
  const scopedFileBoxes = <String, List<String>>{
    'lib/core/backup/foreign_import_library_sink.dart': [
      'foreign_import_library',
    ],
    'lib/core/backup/library_backup.dart': [
      'my_list',
      'watch_history',
      'read_history',
      'read_positions',
      'list_status',
      'smart_collections',
    ],
    'lib/core/collections/smart_collection_store.dart': [
      'smart_collections',
    ],
    'lib/core/download/download_prefs.dart': ['download_prefs'],
    'lib/core/echo/echo_library.dart': ['echo_library'],
    // AY20 hashed owner+profile stores (rotasi RB2 vc23891):
    // box terinventaris di sapuan, barisnya dipurge eksplisit
    // per identitas (hash tidak terjangkau prefix p:<id>::).
    'lib/core/local_library/epub_metadata.dart': ['reader_prefs'],
    'lib/core/translation/translation_settings.dart': [
      'translation_history',
    ],
    'lib/core/personal/personal_setup.dart': ['app_prefs'],
    'lib/core/playback/category_store.dart': [
      'list_categories',
      'library_sync_meta',
    ],
    'lib/core/playback/list_status_store.dart': ['list_status'],
    'lib/core/playback/my_list.dart': ['my_list', 'library_sync_meta'],
    'lib/core/playback/resume_store.dart': ['resume_positions'],
    'lib/core/playback/search_history.dart': ['search_history'],
    'lib/core/playback/search_prefs.dart': ['search_view_prefs'],
    'lib/core/playback/title_prefs.dart': ['title_prefs'],
    'lib/core/playback/watch_history.dart': [
      'watch_history',
      'library_sync_meta',
    ],
    'lib/core/reading/page_mark_store.dart': ['read_positions'],
    'lib/core/reading/read_history.dart': [
      'read_history',
      'library_sync_meta',
    ],
    'lib/core/reading/read_store.dart': ['read_positions'],
    'lib/core/search/saved_search.dart': ['saved_searches'],
    'lib/core/search/search_filter_preset.dart': [
      'search_filter_presets',
    ],
    'lib/core/share/saved_links_store.dart': ['saved_links'],
    'lib/core/state/session_snapshot.dart': ['session_snapshot'],
    'lib/core/stats/activity_ledger.dart': ['activity_ledger'],
    'lib/core/stats/streak_prefs.dart': ['ui_prefs'],
    'lib/core/ui/chapter_list_prefs.dart': ['ui_prefs'],
    'lib/core/prefs/home_rows_prefs.dart': ['home_rows_prefs'],
    'lib/core/ui/spoiler_shield.dart': ['ui_prefs'],
    'lib/features/home/because_you_feedback.dart': ['home_rows_prefs'],
    'lib/features/home/because_you_prefs.dart': ['home_rows_prefs'],
    'lib/features/home/library_filter.dart': ['ui_prefs'],
    'lib/features/transfer/transfer_payload_merge.dart': [
      'my_list',
      'watch_history',
      'read_history',
      'read_positions',
      'list_status',
    ],
    'lib/features/watch_together/watch_chat_moderation.dart': [
      'watch_chat_mute',
    ],
    'lib/features/transfer/transfer_store.dart': [
      'my_list',
      'watch_history',
      'read_history',
      'read_positions',
      'list_status',
    ],
  };

  // Pemakai scoped-key yang sah tanpa box sendiri: definisi kunci,
  // sapuan itu sendiri, dan perencana murni tanpa Hive.
  const scopedExempt = <String, String>{
    'lib/core/identity/profile_scope.dart': 'definisi profileScopedKey',
    'lib/core/profiles/viewer_profile.dart': 'pemilik sapuan',
    'lib/core/guest/guest_session.dart': 'perencana murni, nol Hive',
    'lib/core/storage/profile_key_value_store.dart':
        'definisi profileScopedKey hash AY20',
  };

  List<File> libDartFiles() => Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList();

  String rel(File f) => f.path.replaceAll('\\', '/');

  test('daftar sapuan 26 box unik, pin persis', () {
    expect(profileSweepBoxNames.length, 26);
    expect(profileSweepBoxNames.toSet().length, 26, reason: 'duplikat');
    expect(profileSweepBoxNames.toSet(), {
      'my_list',
      'watch_history',
      'read_history',
      'resume_positions',
      'read_positions',
      'list_status',
      'list_categories',
      'library_sync_meta',
      'activity_ledger',
      'home_rows_prefs',
      'saved_searches',
      'ui_prefs',
      'title_prefs',
      'foreign_import_library',
      'search_history',
      'search_view_prefs',
      'search_filter_presets',
      'saved_links',
      'session_snapshot',
      'download_prefs',
      'smart_collections',
      'echo_library',
      'app_prefs',
      'translation_history',
      'watch_chat_mute',
      'reader_prefs',
    });
  });

  test('setiap pemakai profileScopedKey terinventaris + box tersapu',
      () {
    final sweep = profileSweepBoxNames.toSet();
    final users = <String>{};
    for (final f in libDartFiles()) {
      final src = f.readAsStringSync();
      if (src.contains('profileScopedKey(') ||
          src.contains('profileScopePrefix(')) {
        users.add(rel(f));
      }
    }
    final uninventoried = users
        .difference(scopedFileBoxes.keys.toSet())
        .difference(scopedExempt.keys.toSet());
    expect(
      uninventoried,
      isEmpty,
      reason: 'file scoped-key baru belum diinventaris: '
          '$uninventoried — daftarkan box-nya + pastikan tersapu',
    );
    final stale = scopedFileBoxes.keys.toSet().difference(users);
    expect(stale, isEmpty, reason: 'inventaris basi: $stale');
    for (final entry in scopedFileBoxes.entries) {
      for (final box in entry.value) {
        expect(
          sweep,
          contains(box),
          reason: '${entry.key} menulis kunci scoped di box $box '
              'yang tidak tersapu hapus-profil',
        );
      }
    }
  });

  test('gate bisa merah: box yatim sintetis terdeteksi drift', () {
    // Bukti gate bukan pin mati: inventaris sintetis dengan box di
    // luar sapuan harus menghasilkan drift non-kosong.
    final sweep = profileSweepBoxNames.toSet();
    const synthetic = {
      'lib/fake/new_store.dart': ['box_yatim_baru'],
    };
    final drift = [
      for (final e in synthetic.entries)
        for (final box in e.value)
          if (!sweep.contains(box)) '${e.key}:$box',
    ];
    expect(drift, ['lib/fake/new_store.dart:box_yatim_baru']);
  });

  test('setiap pendefinisi purge per-profil terdisposisi terbukti',
      () {
    // file -> daftar disposisi terbukti. 'wired:Kelas.metode' =
    // blok onProfileDataDeleted injector memanggilnya;
    // 'sweep:box' = box-nya tersapu prefix; 'subclass:Kelas' =
    // mewarisi wiring kelas induk; 'caller:path.metode' =
    // pemanggil produksi lain di luar injector.
    const dispositions = <String, List<String>>{
      'lib/core/announce/announcement.dart': [
        'wired:AnnouncementStore.purgeProfile',
      ],
      'lib/core/backup/foreign_import_library_sink.dart': [
        'sweep:foreign_import_library',
      ],
      'lib/core/collections/smart_collection_store.dart': [
        'wired:SmartCollectionStore.forgetProfile',
      ],
      'lib/core/echo/echo_library.dart': [
        'wired:EchoLibraryStore.forgetProfile',
      ],
      'lib/core/echo/echo_manager.dart': [
        'wired:EchoManager.forgetProfile',
      ],
      'lib/core/echo/echo_rate_store.dart': [
        'wired:EchoRateStore.forgetProfile',
      ],
      'lib/core/echo/music_library_store.dart': [
        'wired:MusicLibraryStore.forgetProfile',
      ],
      'lib/core/hutatsu_plugin/consent/'
          'hutatsu_plugin_sensitive_consent.dart': [
        'wired:HutatsuSensitiveConsentSessionStore.clearProfile',
      ],
      'lib/core/hutatsu_plugin/install/'
          'hutatsu_plugin_installed_record_store.dart': [
        'wired:HutatsuInstalledRecordStore.forgetProfile',
        'caller:lib/core/hutatsu_plugin/install/'
            'hutatsu_plugin_install_writer.dart.purgeProfileApprovals',
      ],
      'lib/core/local_library/local_library_store.dart': [
        'wired:LocalLibraryStore.forgetProfile',
      ],
      'lib/core/personal/personal_title_store.dart': [
        'wired:PersonalTitleStore.forgetProfile',
      ],
      'lib/core/playback/title_prefs.dart': ['sweep:title_prefs'],
      'lib/core/profiles/profile_lock_store.dart': [
        'wired:ProfileLockStore.forgetDeletedProfile',
      ],
      'lib/core/profiles/profile_sources.dart': [
        'wired:ProfileSources.forgetProfile',
      ],
      'lib/core/profiles/synced_profile_lock_store.dart': [
        'subclass:ProfileLockStore',
      ],
      'lib/core/schedule/release_subscription_store.dart': [
        'wired:ReleaseSubscriptionStore.forgetProfile',
      ],
      'lib/core/seanime/seanime_manager.dart': [
        'wired:SeanimeManager.forgetProfile',
      ],
      'lib/core/share/saved_links_store.dart': [
        'wired:SavedLinksStore.purgeProfile',
      ],
      'lib/core/state/session_snapshot.dart': [
        'wired:SessionSnapshotStore.purgeProfile',
      ],
      'lib/core/stats/activity_ledger.dart': ['sweep:activity_ledger'],
      'lib/core/sync/personal_annotation_sync.dart': [
        'wired:PersonalAnnotationStore.purgeProfile',
      ],
      'lib/features/home/library_bulk_smart.dart': [
        'wired:SmartListStore.forgetProfile',
      ],
      'lib/features/sources/managed_extensions_transport_cache.dart': [
        'caller:lib/core/di/managed_extensions_production_di.dart'
            '.purgeProfileScope',
      ],
      // AY20 hashed stores: purge identitas persis di jalur
      // hapus profil (translation lewat viewer_profile ->
      // purgeTranslationHistoryForProfile; watch-mute + EPUB
      // lewat onProfileDataDeleted injector).
      'lib/core/translation/translation_settings.dart': [
        'caller:lib/core/translation/'
            'translation_runtime_production.dart.purgeProfile',
      ],
      'lib/features/watch_together/watch_chat_moderation.dart': [
        'caller:lib/core/di/injector.dart.purgeProfile',
      ],
      'lib/core/local_library/epub_metadata.dart': [
        'caller:lib/core/di/injector.dart.purgeProfile',
      ],
    };

    final defRe = RegExp(
      r'^\s+(?:Future<.+>|void)\s+'
      r'(?:forgetProfile|purgeProfile|forgetDeletedProfile|'
      r'clearProfile|purgeProfileScope|purgeProfileApprovals)\s*\(',
      multiLine: true,
    );
    final definers = <String>{};
    for (final f in libDartFiles()) {
      if (defRe.hasMatch(f.readAsStringSync())) definers.add(rel(f));
    }
    expect(
      definers.difference(dispositions.keys.toSet()),
      isEmpty,
      reason: 'pendefinisi purge baru belum terdisposisi — '
          'wire di onProfileDataDeleted atau buktikan sapuan',
    );
    expect(
      dispositions.keys.toSet().difference(definers),
      isEmpty,
      reason: 'disposisi basi',
    );

    final injector = File('lib/core/di/injector.dart')
        .readAsStringSync()
        .replaceAll(RegExp(r'\s+'), '');
    final sweep = profileSweepBoxNames.toSet();
    for (final entry in dispositions.entries) {
      for (final d in entry.value) {
        if (d.startsWith('wired:')) {
          final target = d.substring(6);
          final dot = target.lastIndexOf('.');
          final cls = target.substring(0, dot);
          final method = target.substring(dot + 1);
          expect(
            injector,
            contains('sl<$cls>().$method('),
            reason: '${entry.key}: $target tidak ter-wire injector',
          );
        } else if (d.startsWith('sweep:')) {
          expect(sweep, contains(d.substring(6)), reason: entry.key);
        } else if (d.startsWith('subclass:')) {
          expect(
            File(entry.key).readAsStringSync(),
            contains('extends ${d.substring(9)}'),
            reason: entry.key,
          );
        } else if (d.startsWith('caller:')) {
          final target = d.substring(7);
          final dot = target.lastIndexOf('.');
          final caller = target.substring(0, dot);
          final method = target.substring(dot + 1);
          expect(
            File(caller).readAsStringSync(),
            contains('$method('),
            reason: '${entry.key}: pemanggil $caller tidak ada',
          );
        }
      }
    }
  });
}
