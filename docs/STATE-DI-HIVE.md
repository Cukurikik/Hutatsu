# Aturan state/DI + inventaris Hive

Dokumen ini adalah aturan pola state dan dependency injection (DI)
Hutatsu, plus inventaris semua box Hive dan pemiliknya. Gate
`test/core/quality/state_di_hive_ratchet_gate_test.dart` menjaga
inventaris ini tetap sinkron dengan kode dan mengunci ratchet
hitungan di bawah: hanya boleh turun.

Baseline antrean audit pada vc23832 (hitungan kasar): GetIt
2.810/360 berkas, `setState` 1.766/291, `Hive.box` langsung
347/158. Baseline gate terukur ulang pada head vc23835 dengan
metode gate (komentar dan literal string dibuang, berkas
generated dilewati); tabel di bawah hitungan gate terkini
vc23863 (1.431 berkas `lib/**/*.dart`):

| Pola | Hitungan gate vc23863 | Berkas |
| --- | ---: | ---: |
| Lookup GetIt (`sl<`, `getIt<`, `GetIt.instance`) | 2.708 | 347 |
| `setState(` | 1.764 | 291 |
| `Hive.box` semua | 338 | 158 |
| `Hive.box` di luar store/repository | 308 | 135 |

Ronde yang menurunkan hitungan wajib menurunkan baseline gate ke
angka baru pada ronde yang sama. Menaikkan baseline hanya boleh
dengan alasan tertulis di laporan ronde; gate tidak boleh
dilonggarkan diam-diam.

## Pola state mana untuk apa

Keadaan hari ini campuran yang disengaja, bukan satu pola untuk
semua: 14 Cubit + 2 Bloc, 39 kelas `ChangeNotifier`, dan
`setState` di 291 berkas. Aturan untuk kode baru dan migrasi:

| Kebutuhan | Pola | Contoh yang sudah ada |
| --- | --- | --- |
| State layar/fitur dengan transisi bernama, dimuat async, diuji tanpa widget, atau dibagi beberapa widget | Cubit; Bloc hanya bila event-nya sendiri bermakna (antrean, debounce, transformasi event) | `HomeCubit`, `DetailCubit`, `SettingsCubit`, `SearchBloc`, `SourcesBloc` |
| Layanan/manager berumur panjang yang dimiliki DI, berubah dari banyak pemicu, dan didengarkan UI lewat `ListenableBuilder` | `ChangeNotifier` | manager ekstensi (`MihonManager`, `KotatsuManager`, dst.), `DownloadManager`, `EchoPlayer`, prefs yang hidup di DI |
| Satu nilai reaktif kecil yang dimiliki satu objek/widget | `ValueNotifier` | dipakai luas (230 kemunculan/84 berkas); jangan naikkan jadi Cubit hanya demi seragam |
| State murni lokal satu widget: tab terpilih, hover/fokus, teks sementara, animasi, buka/tutup panel | `setState` | tetap sah; jangan pindahkan ke Cubit/DI |
| State yang harus selamat dari rebuild dan dibagi antar-layar | Cubit/`ChangeNotifier` di DI, bukan `setState` di widget induk yang diteruskan berantai | mode konten, sumber aktif, unduhan |

Aturan turunannya:

- Jangan buat Cubit baru untuk state yang hanya dibaca satu
  widget dan mati bersama widget itu; `setState`/`ValueNotifier`
  lebih jujur dan lebih murah.
- Jangan pakai `setState` untuk menampung hasil async yang
  dimiliki layanan (unduhan, sinkronisasi, pemutaran); pemiliknya
  manager/Cubit, widget hanya mendengarkan.
- `ChangeNotifier` wajib `dispose` oleh pemiliknya; yang
  didaftarkan sebagai singleton DI tidak di-dispose widget.
- Emit/notify sesudah dispose adalah bug; jaga dengan cek
  `isClosed`/`mounted` di batas async, bukan try/catch kosong.

## GetIt: composition root dan batas modul

`sl` adalah `GetIt.instance` yang dideklarasikan satu kali di
`lib/core/di/injector_init_once.dart`. Composition root resmi hanya:

- `lib/core/di/injector.dart` (registrasi utama),
- `lib/core/di/injector_init_once.dart` (definisi `sl` + init-once), dan
- `lib/core/di/managed_extensions_*_di.dart` (registrasi ekstensi
  terkelola).

Aturan untuk kode baru:

1. **Constructor injection adalah bawaan.** Kelas core
   (layanan, store, repository, Cubit) menerima dependensinya
   lewat konstruktor; ia tidak memanggil `sl<...>()` sendiri.
   Pengecualian lama yang terdaftar di kode (dependensi opsional
   yang terdaftar belakangan, dijaga `sl.isRegistered`) tidak
   ditambah tanpa alasan tertulis di titik itu.
2. **Lookup `sl<...>()` hanya di batas modul:** composition
   root, titik masuk rute/layar (resolve sekali lalu teruskan
   lewat konstruktor/parameter), dan boot. Widget daun tidak
   resolve layanan sendiri bila induknya bisa meneruskan.
3. **Registrasi hanya di composition root.** Modul fitur/core
   lain tidak mendaftarkan singleton/factory ke `sl`; mereka
   menyediakan kelasnya, injector yang mengikat.
4. **Test memakai konstruktor dan fake**, bukan mengisi ulang
   `sl`, kecuali test injector itu sendiri dan test yang memang
   menguji wiring boot.
5. Ratchet lookup GetIt (2.708) hanya turun. Fitur baru yang
   butuh layanan baru menambah registrasi di injector dan
   menerima layanan itu lewat konstruktor, bukan menambah
   panggilan `sl<` di tengah logika.

## Hive: pemilik box dan ratchet akses langsung

Aturan:

1. **Setiap box punya satu pemilik deklaratif**: konstanta
   `boxName` (atau nama setara) di berkas pemiliknya. Pemakai
   lain merujuk konstanta itu, bukan menulis ulang literal nama
   box. Gate menggagalkan literal pemakaian tanpa deklarasi.
2. **Akses `Hive.box` langsung hanya di store/repository**
   (berkas `*store*.dart`, `*repository*.dart`, dan
   `lib/core/hive/`). Di luar itu, baca/tulis lewat API pemilik
   box. Ratchet akses langsung di luar store/repository:
   308 kemunculan/135 berkas, hanya turun.
3. **Box bersama yang sudah ada** (`app_prefs`, `ui_prefs`,
   `privacy_prefs`, `library_sync_meta`, `cloud_sync_v1`,
   `lnreader_repos`) adalah utang terdaftar: banyak berkas
   mendeklarasikan nama yang sama. Gate mengunci jumlah
   deklarasi per box bersama; menambah deklarasi baru untuk box
   bersama dilarang — rujuk pemilik yang ada. Box baru wajib
   satu deklarasi.
4. Pembaca backup (`settings_backup.dart`,
   `sources_backup.dart`, `library_backup.dart`) boleh menyebut
   nama box untuk ekspor/impor; itu bukan kepemilikan dan tidak
   dihitung sebagai deklarasi pemilik.
5. Membuka box lewat `openBoxSafely` (`lib/core/hive/safe_box.dart`)
   supaya berkas rusak dikarantina, bukan menghangkan boot.
   `Hive.openBox` langsung yang sudah ada hanya di
   `safe_box.dart` sendiri, `transfer_store.dart` (protokol
   jurnal), `foreign_import_library_sink.dart`, dan
   `sync_collection_prefs.dart`; titik baru wajib
   `openBoxSafely`.

## Inventaris box (128 nama)

Kolom pemilik adalah berkas yang mendeklarasikan nama box;
kolom literal adalah berkas yang masih menulis nama box sebagai
literal di titik pakai (utang kecil yang boleh menyusut).
Inventaris dihasilkan dari kode dan dijaga gate:
box baru tanpa baris di tabel ini menggagalkan test, begitu juga
baris basi untuk box yang sudah hilang.

| Box | Pemilik deklaratif | Literal di titik pakai |
| --- | --- | --- |
| `accessibility_prefs` | lib/core/accessibility/accessibility_prefs.dart (boxName); lib/core/backup/settings_backup.dart (boxNames) | - |
| `account_tombstones` | lib/core/privacy/account_data.dart (boxName) | - |
| `activity_ledger` | lib/core/stats/activity_ledger.dart (boxName) | - |
| `anilist` | lib/core/anilist/anilist_store.dart (boxName) | - |
| `aniyomi_installed` | lib/core/aniyomi/aniyomi_extension_service.dart (installedBoxName) | - |
| `aniyomi_repos` | lib/core/backup/sources_backup.dart (_aniReposBoxName); lib/features/sources/aniyomi_repo_tab.dart (kAniyomiReposBoxName) | lib/core/di/injector.dart |
| `announcements` | lib/core/announce/announcement.dart (boxName) | - |
| `app_font_prefs` | lib/core/backup/settings_backup.dart (boxNames); lib/core/theme/app_font_prefs.dart (boxName) | - |
| `app_prefs` | lib/core/app_icon/app_icon_service.dart (boxName); lib/core/backup/settings_backup.dart (boxNames); lib/core/personal/personal_setup.dart (boxName); lib/core/state/active_source_cubit.dart (boxName); lib/core/support/support_report.dart (boxName); lib/core/ui/banner_style.dart (boxName); lib/core/ui/splash_style.dart (boxName); lib/features/home/home_catalogue_prefs.dart (boxName) | - |
| `auth_cache` | lib/features/auth/auth_cubit.dart (cacheBoxName) | - |
| `betaseries` | lib/core/tracker/betaseries_service.dart (boxName) | - |
| `catalog_http_cache` | lib/core/network/catalog_http_cache.dart (boxName) | - |
| `cf_clearance` | lib/core/provider/cf_clearance_store.dart (boxName) | - |
| `chapter_downloads` | lib/core/download/chapter_download_store.dart (boxName) | - |
| `cloud_sync_v1` | lib/core/sync/sync_lease.dart (_boxName); lib/core/sync/sync_store.dart (boxName) | - |
| `content_mode` | lib/core/mode/content_mode_cubit.dart (boxName) | - |
| `cs_repos` | lib/core/provider/cloudstream_manager.dart (boxName) | - |
| `custom_poster_source` | lib/core/poster_source/custom_poster_prefs.dart (boxName) | - |
| `data_saver_prefs` | lib/core/backup/settings_backup.dart (boxNames); lib/core/ui/data_saver_prefs.dart (boxName) | - |
| `default_repo_seed` | lib/core/provider/default_repo_seed.dart (boxName lokal) | - |
| `detail_handoff_local` | lib/core/sync/detail_handoff.dart (boxName) | - |
| `detail_offline_cache` | lib/features/detail/detail_offline_cache.dart (boxName) | - |
| `detail_restoration` | lib/features/detail/detail_restoration.dart (boxName) | - |
| `detail_source_transparency` | lib/core/playback/source_transparency.dart (boxName) | - |
| `dex_trust_pins` | lib/core/dexgate/dex_trust.dart (boxName) | - |
| `discord` | lib/core/discord/discord_rpc.dart (boxName) | - |
| `download_prefs` | lib/core/download/download_prefs.dart (boxName) | - |
| `downloads` | lib/core/download/download_manager.dart (boxName) | - |
| `echo_library` | lib/core/echo/echo_library.dart (boxName) | - |
| `echo_repos` | lib/core/echo/echo_manager.dart (boxName) | - |
| `episode_meta` | lib/core/metadata/episode_metadata_service.dart (boxName) | - |
| `foreign_import_library` | lib/core/backup/foreign_import_library_sink.dart (boxName) | - |
| `genre_catalog` | lib/core/zmode/genre_catalog.dart (boxName) | - |
| `hayase_repos` | lib/core/hayase/hayase_manager.dart (boxName) | - |
| `home_cache` | lib/features/home/cubit/home_cache.dart (boxName) | - |
| `home_rows_prefs` | lib/core/backup/settings_backup.dart (boxNames); lib/core/ui/home_rows_prefs.dart (boxName) | - |
| `hutatsu_managed_extensions` | lib/core/hutatsu_plugin/install/hutatsu_plugin_installed_record_store.dart (boxName) | - |
| `hutatsu_meta` | lib/core/hive/data_catalog.dart (name); lib/core/hive/storage_version.dart (metaBoxName) | - |
| `hutatsu_plugins` | lib/core/hutatsu_plugin/install/hutatsu_plugin_install_io.dart (boxName) | - |
| `hutatsu_site_ext` | lib/core/hutatsu_site_ext/hutatsu_site_ext_hive.dart (boxName) | - |
| `index_cache` | lib/core/cache/index_cache.dart (boxName) | - |
| `ireader_installed` | lib/core/ireader/ireader_extension_service.dart (installedBoxName) | - |
| `ireader_nsfw` | lib/core/ireader/ireader_extension_service.dart (nsfwBoxName) | - |
| `ireader_repos` | lib/core/backup/sources_backup.dart (_ireaderReposBoxName); lib/features/sources/ireader_repo_tab.dart (kIReaderReposBoxName) | lib/core/di/injector.dart |
| `kotatsu_enabled` | lib/core/kotatsu/kotatsu_manager.dart (enabledBoxName) | - |
| `kotatsu_installed` | lib/core/kotatsu/kotatsu_extension_service.dart (installedBoxName) | - |
| `kotatsu_nsfw` | lib/core/kotatsu/kotatsu_extension_service.dart (nsfwBoxName) | - |
| `kotatsu_repos` | lib/core/backup/sources_backup.dart (_kotatsuReposBoxName); lib/features/sources/kotatsu_repo_tab.dart (kKotatsuReposBoxName) | lib/core/di/injector.dart |
| `library_smart_lists` | lib/features/home/library_bulk_smart.dart (boxName) | - |
| `library_sync_meta` | lib/core/notify/notify_sync.dart (_metaBox); lib/core/playback/category_store.dart (syncMetaBox); lib/core/playback/my_list.dart (syncMetaBox); lib/core/playback/series_groups.dart (syncMetaBox); lib/core/playback/watch_history.dart (syncMetaBox); lib/core/reading/read_history.dart (syncMetaBox); lib/core/sync/sync_collection_prefs.dart (boxName) | - |
| `list_categories` | lib/core/playback/category_store.dart (boxName) | lib/core/collections/smart_collection_store.dart |
| `list_status` | lib/core/backup/library_backup.dart (_listStatusBox); lib/core/playback/list_status_store.dart (boxName) | - |
| `lnreader_plugins` | lib/core/lnreader/lnreader_extension_service.dart (boxName) | - |
| `lnreader_repos` | lib/core/backup/sources_backup.dart (_lnrReposBoxName); lib/core/update/extension_auto_updater.dart (_lnrReposBox); lib/features/sources/lnreader_sources_screen.dart (kLnReaderReposBoxName) | lib/core/di/injector.dart |
| `locale_prefs` | lib/core/backup/settings_backup.dart (boxNames); lib/core/locale/locale_controller.dart (boxName) | - |
| `logo_cache` | lib/core/metadata/title_logo_service.dart (_boxName) | - |
| `mal` | lib/core/tracker/mal_service.dart (boxName) | - |
| `mangabaka` | lib/core/tracker/mangabaka_service.dart (boxName) | - |
| `metadata_provider` | lib/core/backup/settings_backup.dart (boxNames); lib/core/zmode/metadata_provider_prefs.dart (boxName) | - |
| `mihon_installed` | lib/core/mihon/mihon_extension_service.dart (installedBoxName) | - |
| `mihon_repos` | lib/core/backup/sources_backup.dart (_mihonReposBoxName); lib/features/sources/mihon_repo_tab.dart (kMihonReposBoxName) | lib/core/di/injector.dart |
| `music_library` | lib/core/echo/music_library_store.dart (boxName) | - |
| `my_list` | lib/core/backup/library_backup.dart (_myListBox); lib/core/playback/my_list.dart (boxName) | - |
| `my_list_series_groups` | lib/core/playback/series_groups.dart (boxName) | - |
| `nav_prefs` | lib/core/backup/settings_backup.dart (boxNames); lib/core/ui/nav_prefs.dart (boxName) | - |
| `novel_lang_prefs` | lib/core/backup/settings_backup.dart (boxNames); lib/core/lnreader/novel_lang_prefs.dart (boxName) | - |
| `nuvio_repos` | lib/core/nuvio/nuvio_manager.dart (boxName) | - |
| `offline_catalog_cache` | lib/core/offline/hive_offline_kv_store.dart (boxName) | - |
| `personal_annotation_sync_v1` | lib/core/sync/personal_annotation_sync.dart (boxName) | - |
| `personal_titles` | lib/core/personal/personal_title_store.dart (boxName) | - |
| `pinned_sources` | lib/core/playback/pinned_sources.dart (boxName) | - |
| `playback_prefs` | lib/core/backup/settings_backup.dart (boxNames); lib/core/playback/playback_prefs.dart (boxName) | lib/core/ui/haptics.dart |
| `privacy_prefs` | lib/core/backup/settings_backup.dart (boxNames); lib/core/logging/crash_reports.dart (boxName); lib/core/notify/push_service.dart (boxName); lib/core/privacy/incognito_mode.dart (boxName); lib/core/remote_config/remote_config_service.dart (boxName); lib/features/watch_together/watch_presence_prefs.dart (boxName) | - |
| `profile_orphan_sweep` | lib/core/profiles/profile_orphan_sweep.dart (ledgerBoxName) | - |
| `profile_sources` | lib/core/profiles/profile_sources.dart (boxName) | - |
| `provider_js_cache` | lib/core/provider/provider_downloader.dart (boxName) | - |
| `provider_registry` | lib/core/provider/provider_registry.dart (boxName) | - |
| `provider_repos` | lib/core/provider/provider_repo_registry.dart (boxName) | - |
| `provider_settings` | lib/core/backup/sources_backup.dart (_psBoxName); lib/core/repository/provider_settings_repository.dart (boxName) | - |
| `read_history` | lib/core/backup/library_backup.dart (_readHistoryBox); lib/core/reading/read_history.dart (boxName) | - |
| `read_positions` | lib/core/backup/library_backup.dart (_readPositionsBox); lib/core/reading/read_store.dart (boxName) | - |
| `reader_overrides` | lib/core/reading/reader_overrides.dart (boxName) | - |
| `reader_prefs` | lib/core/backup/settings_backup.dart (boxNames); lib/core/reading/reader_prefs.dart (boxName) | - |
| `release_subscriptions` | lib/core/schedule/release_subscription_store.dart (boxName) | - |
| `remote_prefs` | lib/core/backup/settings_backup.dart (boxNames); lib/features/companion/remote_prefs.dart (boxName) | - |
| `repo_extractor_cache` | lib/core/provider/default_repo_seed.dart (kRepoExtractorCacheBox) | - |
| `resume_positions` | lib/core/playback/resume_store.dart (boxName) | - |
| `saved_links` | lib/core/share/saved_links_store.dart (boxName) | - |
| `saved_searches` | lib/core/backup/settings_backup.dart (boxNames); lib/core/search/saved_search.dart (boxName) | - |
| `seanime_repos` | lib/core/seanime/seanime_manager.dart (boxName) | - |
| `search_filter_presets` | lib/core/backup/settings_backup.dart (boxNames); lib/core/search/search_filter_preset.dart (boxName) | - |
| `search_history` | lib/core/playback/search_history.dart (boxName) | - |
| `search_prefs` | lib/core/backup/settings_backup.dart (boxNames); lib/core/playback/search_source_prefs.dart (boxName) | - |
| `search_view_prefs` | lib/core/backup/settings_backup.dart (boxNames); lib/core/playback/search_prefs.dart (boxName) | - |
| `session_snapshot` | lib/core/state/session_snapshot.dart (boxName) | - |
| `shosetsu_repos` | lib/core/shosetsu/shosetsu_manager.dart (boxName) | - |
| `simkl` | lib/core/tracker/simkl_service.dart (boxName) | - |
| `smart_collections` | lib/core/collections/smart_collection_store.dart (boxName) | - |
| `source_domain_overrides` | lib/core/backup/settings_backup.dart (boxNames); lib/core/repository/source_domain_overrides.dart (boxName) | - |
| `source_health` | lib/core/playback/source_health_store.dart (boxName) | - |
| `source_icons` | lib/core/hive/source_icon_store.dart (boxName) | - |
| `streaming_prefs` | lib/core/backup/settings_backup.dart (boxNames); lib/core/ui/streaming_prefs.dart (boxName) | - |
| `stremio_home_cache` | lib/core/stremio/stremio_home_cache.dart (boxName) | - |
| `stremio_installations` | lib/core/stremio/stremio_manager.dart (boxName) | - |
| `subscriptions` | lib/core/notify/subscription_store.dart (boxName) | - |
| `theme_prefs` | lib/core/backup/settings_backup.dart (boxNames); lib/core/theme/theme_controller.dart (boxName) | - |
| `title_prefs` | lib/core/backup/settings_backup.dart (boxNames); lib/core/playback/title_prefs.dart (boxName) | - |
| `tmdb_banner_cache_v4` | lib/core/metadata/title_logo_service.dart (_bannerBoxName) | - |
| `torrent_prefs` | lib/core/backup/settings_backup.dart (boxNames); lib/core/torrent/torrent_prefs.dart (boxName) | - |
| `torrent_privacy` | lib/core/torrent/torrent_privacy.dart (boxName) | - |
| `tracker_bindings` | lib/core/tracker/tracker_binding_store.dart (boxName) | - |
| `tracker_retry_queue` | lib/core/tracker/tracker_retry_store.dart (boxName) | - |
| `tracker_switch_prefs` | lib/core/backup/settings_backup.dart (boxNames); lib/core/tracker/tracker_switch_prefs.dart (boxName) | - |
| `translation_history` | lib/core/translation/translation_settings.dart (boxName) | - |
| `transfer_journal` | lib/features/transfer/transfer_store.dart (journalBoxName) | - |
| `tsundoku_installed` | lib/core/tsundoku/tsundoku_extension_service.dart (installedBoxName) | - |
| `tsundoku_repos` | lib/core/backup/sources_backup.dart (_tsundokuReposBoxName); lib/features/sources/tsundoku_repo_tab.dart (kTsundokuReposBoxName) | lib/core/di/injector.dart |
| `tv_playback_prefs` | lib/core/tv/tv_playback_prefs.dart (boxName) | - |
| `ui_prefs` | lib/core/backup/settings_backup.dart (boxNames); lib/core/stats/streak_prefs.dart (boxName); lib/core/ui/animation_prefs.dart (boxName); lib/core/ui/chapter_list_prefs.dart (boxName); lib/core/ui/coach_marks.dart (boxName); lib/core/ui/detail_prefs.dart (boxName); lib/core/ui/haptics.dart (boxName); lib/core/ui/spoiler_shield.dart (boxName) | lib/features/home/library_filter.dart |
| `update_optout_aniyomi` | lib/core/provider/provider_manager.dart (_optOutBox) | - |
| `update_optout_ireader` | lib/core/ireader/ireader_manager.dart (_optOutBox) | - |
| `update_optout_mihon` | lib/core/mihon/mihon_manager.dart (_optOutBox) | - |
| `update_optout_tsundoku` | lib/core/tsundoku/tsundoku_manager.dart (_optOutBox) | - |
| `updates` | lib/core/update/update_service.dart (_boxName) | - |
| `viewer_profiles` | lib/core/backup/settings_backup.dart (boxNames); lib/core/profiles/viewer_profile.dart (boxName) | - |
| `watch_chat_mute` | lib/features/watch_together/watch_chat_moderation.dart (boxName) | - |
| `watch_history` | lib/core/backup/library_backup.dart (_historyBox); lib/core/playback/watch_history.dart (boxName) | - |
| `zmode_matches` | lib/core/zmode/match_store.dart (boxName) | - |
| `zmode_prefs` | lib/core/backup/settings_backup.dart (boxNames); lib/core/zmode/zmode_prefs.dart (boxName) | - |
| `zmode_source` | lib/core/backup/settings_backup.dart (boxNames); lib/core/zmode/zmode_source_prefs.dart (boxName) | - |
| `zmode_source_order` | lib/core/backup/settings_backup.dart (boxNames); lib/core/zmode/source_order_prefs.dart (boxName) | - |
| `zmode_source_score` | lib/core/zmode/source_score_store.dart (boxName) | - |
