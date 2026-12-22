// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Indonesian (`id`).
class AppLocalizationsId extends AppLocalizations {
  AppLocalizationsId([String locale = 'id']) : super(locale);

  @override
  String get metadataSources => 'Sumber metadata';

  @override
  String get metadataCover => 'Poster';

  @override
  String metadataConflict(String field) {
    return 'Sumber berbeda: $field';
  }

  @override
  String metadataUnknown(String fields) {
    return 'Belum diketahui: $fields';
  }

  @override
  String get cancel => 'Batal';

  @override
  String get ok => 'OK';

  @override
  String get save => 'Simpan';

  @override
  String get close => 'Tutup';

  @override
  String get retry => 'Coba lagi';

  @override
  String get search => 'Cari';

  @override
  String get gifPickerTitle => 'Pilih GIF';

  @override
  String get gifPickerSearchHint => 'Cari di KLIPY';

  @override
  String get gifPickerUnavailable => 'Pencarian GIF tidak tersedia saat ini.';

  @override
  String get gifPickerSignIn => 'Masuk untuk mencari GIF.';

  @override
  String get gifPickerLoadFailed =>
      'Tidak dapat memuat GIF. Periksa koneksimu.';

  @override
  String get gifPickerSearchPrompt => 'Cari GIF';

  @override
  String get gifPickerNoResults => 'Tidak ada GIF ditemukan';

  @override
  String get gifPickerSelect => 'Pilih GIF';

  @override
  String gifPickerSelectTitle(String title) {
    return 'Pilih $title';
  }

  @override
  String get gifPickerPoweredBy => 'Powered by KLIPY';

  @override
  String get off => 'Tidak aktif';

  @override
  String get on => 'Aktif';

  @override
  String get done => 'Selesai';

  @override
  String get next => 'Berikutnya';

  @override
  String get back => 'Kembali';

  @override
  String get bootStageFirebase => 'Firebase';

  @override
  String get bootStageAppleTv => 'Apple TV';

  @override
  String get bootStageOfflineProbe => 'Pemeriksaan koneksi';

  @override
  String get bootStageMediaKit => 'Pemutar media';

  @override
  String get bootStageHive => 'Penyimpanan lokal';

  @override
  String get bootStageSupabase => 'Sinkronisasi cloud';

  @override
  String get bootStageStarting => 'Memulai…';

  @override
  String bootStageFailed(String stage) {
    return 'Tidak dapat memulai $stage';
  }

  @override
  String get bootContinue => 'Lanjutkan';

  @override
  String bootRetryWithCount(int count) {
    return 'Coba lagi ($count tersisa)';
  }

  @override
  String bootFallbackNote(String stage) {
    return 'Melanjutkan tanpa $stage — akan dicoba lagi di latar belakang.';
  }

  @override
  String bootFallbackNoteGeneric(String stage) {
    return 'Melanjutkan tanpa $stage.';
  }

  @override
  String get edit => 'Edit';

  @override
  String get delete => 'Hapus';

  @override
  String get share => 'Bagikan';

  @override
  String get copy => 'Salin';

  @override
  String get play => 'Putar';

  @override
  String get pause => 'Jeda';

  @override
  String get yes => 'Ya';

  @override
  String get no => 'Tidak';

  @override
  String get all => 'Semua';

  @override
  String get none => 'Tidak ada';

  @override
  String get auto => 'Otomatis';

  @override
  String get add => 'Tambah';

  @override
  String get remove => 'Buang';

  @override
  String get install => 'Pasang';

  @override
  String get uninstall => 'Copot';

  @override
  String get reset => 'Atur ulang';

  @override
  String get clear => 'Bersihkan';

  @override
  String get resume => 'Lanjutkan';

  @override
  String get download => 'Unduh';

  @override
  String get update => 'Perbarui';

  @override
  String get apply => 'Terapkan';

  @override
  String get enable => 'Aktifkan';

  @override
  String get create => 'Buat';

  @override
  String get rename => 'Ganti nama';

  @override
  String get move => 'Pindahkan';

  @override
  String get join => 'Gabung';

  @override
  String get leave => 'Keluar';

  @override
  String get skip => 'Lewati';

  @override
  String get later => 'Nanti';

  @override
  String get dismiss => 'Abaikan';

  @override
  String get dragDownToDismiss => 'Drag down to dismiss';

  @override
  String get releaseToDismiss => 'Release to dismiss';

  @override
  String get refresh => 'Muat ulang';

  @override
  String get more => 'Lainnya';

  @override
  String get info => 'Info';

  @override
  String get filter => 'Filter';

  @override
  String get bookmarked => 'Bookmarked';

  @override
  String get bookmarkChapter => 'Bookmark chapter';

  @override
  String get removeChapterBookmark => 'Remove chapter bookmark';

  @override
  String get noBookmarkedChapters => 'No bookmarked chapters';

  @override
  String get connect => 'Hubungkan';

  @override
  String get disconnect => 'Putuskan';

  @override
  String get signIn => 'Masuk';

  @override
  String get logOut => 'Keluar';

  @override
  String get tryAgain => 'Coba lagi';

  @override
  String get showDetails => 'Tampilkan detail';

  @override
  String get hideDetails => 'Sembunyikan detail';

  @override
  String get notNow => 'Nanti dulu';

  @override
  String get change => 'Ubah';

  @override
  String get go => 'Buka';

  @override
  String get read => 'Baca';

  @override
  String get web => 'Web';

  @override
  String get live => 'Live';

  @override
  String get sub => 'Sub';

  @override
  String get dub => 'Dubbing';

  @override
  String get nsfw => 'NSFW';

  @override
  String get system => 'Sistem';

  @override
  String get custom => 'Kustom';

  @override
  String get customRange => 'Custom range';

  @override
  String get defaultLabel => 'Bawaan';

  @override
  String get selected => 'dipilih';

  @override
  String get loading => 'Memuat…';

  @override
  String get searching => 'Mencari';

  @override
  String get searchingEllipsis => 'mencari…';

  @override
  String get downloading => 'Mengunduh…';

  @override
  String get updating => 'Memperbarui…';

  @override
  String get testing => 'Menguji…';

  @override
  String get searchOk => 'Pencarian OK';

  @override
  String get working => 'Berjalan';

  @override
  String get dead => 'Mati';

  @override
  String get error => 'Kesalahan';

  @override
  String get appLanguage => 'Bahasa aplikasi';

  @override
  String get appLanguageSubtitle => 'Bahasa antarmuka';

  @override
  String get appLanguageSystem => 'Sistem (otomatis)';

  @override
  String appLanguageSystemSubtitle(String name) {
    return 'Sistem ($name)';
  }

  @override
  String get appLanguageKeywords =>
      'bahasa lokal terjemahan i18n antarmuka jepang tiongkok spanyol jerman prancis italia';

  @override
  String get settingsTitle => 'Pengaturan';

  @override
  String get settingsSearchHint => 'Cari pengaturan';

  @override
  String settingsNoMatch(String query) {
    return 'Tidak ada pengaturan yang cocok dengan \"$query\"';
  }

  @override
  String get settingsSectionAccount => 'Akun & sinkronisasi';

  @override
  String get settingsSectionSources => 'Sumber';

  @override
  String get settingsSectionPlayback => 'Pemutaran';

  @override
  String get settingsSectionReading => 'Membaca';

  @override
  String get settingsSectionHistory => 'Riwayat';

  @override
  String get settingsSectionDownloads => 'Unduhan';

  @override
  String get settingsSectionInterface => 'Antarmuka';

  @override
  String get settingsSectionNotifications => 'Notifikasi';

  @override
  String get settingsSectionAdvanced => 'Lanjutan';

  @override
  String get settingsSectionAbout => 'Tentang';

  @override
  String get settingsSectionAccountSummary =>
      'Pelacak, Discord, cadangan, sinkronisasi';

  @override
  String get settingsSectionSourcesSummary =>
      'Penyedia, sumber aktif, pembaruan';

  @override
  String get settingsSectionPlaybackSummary =>
      'Kualitas, putar otomatis, kecepatan';

  @override
  String get settingsSectionReadingSummary => 'Bawaan pembaca manga & novel';

  @override
  String get settingsSectionHistorySummary => 'Serial yang pernah kamu tonton';

  @override
  String get settingsSectionDownloadsSummary => 'Unduhan, penyimpanan, torrent';

  @override
  String get settingsSectionInterfaceSummary =>
      'Tampilan, bahasa, tata letak pencarian';

  @override
  String get settingsSectionNotificationsSummary => 'Peringatan episode baru';

  @override
  String get settingsSectionAdvancedSummary => 'DNS, privasi, log';

  @override
  String get settingsSectionAboutSummary => 'Pembaruan, dukungan, versi';

  @override
  String get couldNotExportLogs => 'Tidak dapat mengekspor log';

  @override
  String get logsShareSubject => 'Log Hutatsu';

  @override
  String get signInSubtitle =>
      'Sinkronkan daftar, riwayat & melanjutkan menonton';

  @override
  String get signInSubtitleTv => 'Sinkronkan daftar & melanjutkan menonton';

  @override
  String get connections => 'Koneksi';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => 'Rich Presence — tampilkan statusmu';

  @override
  String get discordActivityStatus => 'Activity status';

  @override
  String get discordOnlineStatus => 'Discord status';

  @override
  String get presenceInvisible => 'Invisible';

  @override
  String get presenceOnline => 'Online';

  @override
  String get presenceIdle => 'Idle';

  @override
  String get presenceDnd => 'Do not disturb';

  @override
  String get presenceNameShows => 'Name shows';

  @override
  String get presenceDetailsShows => 'Details show';

  @override
  String get presenceStateShows => 'State shows';

  @override
  String get presenceSourceApp => 'App name';

  @override
  String get presenceSourceTitle => 'Title';

  @override
  String get presenceSourceEpisode => 'Episode';

  @override
  String get presenceLargeImage => 'Large image';

  @override
  String get presenceSmallImage => 'Small image';

  @override
  String get presenceImagePoster => 'Poster';

  @override
  String get presenceImageLogo => 'App logo';

  @override
  String get presenceImageOff => 'Off';

  @override
  String get presenceShowButton => 'Open button';

  @override
  String get presenceButtonLabel => 'Button label';

  @override
  String get presenceButtonLabelHint => 'Open in Hutatsu';

  @override
  String get presenceShowWhenPaused => 'Show when paused';

  @override
  String get presenceBrowsingTitle => 'Show browsing title';

  @override
  String get presencePreview => 'Preview';

  @override
  String get watchParty => 'Nonton Bareng';

  @override
  String get watchPartySubtitle =>
      'Buat atau gabung nonton bareng dengan teman';

  @override
  String get signInToWatchTogether => 'Masuk untuk menonton bersama';

  @override
  String get syncLibraryToCloud => 'Sinkronkan pustaka ke cloud';

  @override
  String get syncLibraryToCloudSubtitle =>
      'Unggah ulang riwayat & daftar ke akun ini';

  @override
  String get signInFirst => 'Masuk dulu';

  @override
  String get reconnectToSyncLibrary =>
      'Hubungkan kembali untuk menyinkronkan pustaka.';

  @override
  String get syncingLibraryToCloud => 'Menyinkronkan pustaka ke cloud…';

  @override
  String get backupAndRestore => 'Cadangan & Pemulihan';

  @override
  String get backupAndRestoreSubtitle => 'Simpan sumber, daftar & pengaturan';

  @override
  String get providers => 'Penyedia';

  @override
  String providersEnabledCount(int count) {
    return '$count aktif';
  }

  @override
  String get activeSource => 'Sumber aktif';

  @override
  String get streamingServices => 'Layanan Streaming';

  @override
  String get streamingServicesSubtitle =>
      'Jelajahi apa saja yang tersedia di tiap layanan di tempatmu';

  @override
  String get streamingServicesEmpty => 'Tidak ada layanan untuk negara ini';

  @override
  String get streamingServicesMetadataNote =>
      'Hanya menjelajah — judul tetap diputar dari sumbermu';

  @override
  String get pinAsHomeRow => 'Sematkan sebagai baris beranda';

  @override
  String get unpinHomeRow => 'Lepas';

  @override
  String pinLimitReached(int count) {
    return 'Kamu bisa menyematkan $count layanan';
  }

  @override
  String get streamingRegion => 'Wilayah streaming';

  @override
  String get streamingRegionSubtitle => 'Katalog negara mana yang ditampilkan';

  @override
  String get sourceHealth => 'Status sumber';

  @override
  String get sourceHealthSubtitle => 'Uji sumber mana yang berfungsi';

  @override
  String get sourceUpdates => 'Pembaruan sumber';

  @override
  String get sourceUpdatesSubtitle =>
      'Beri tahu saat sumber terpasang punya pembaruan';

  @override
  String get autoUpdateExtensions => 'Perbarui ekstensi otomatis';

  @override
  String get autoUpdateExtensionsSubtitle =>
      'Perbarui sumber terpasang otomatis saat aplikasi dibuka';

  @override
  String get playback => 'Pemutaran';

  @override
  String get playbackSubtitle => 'Kualitas, putar otomatis, kecepatan';

  @override
  String get reader => 'Pembaca';

  @override
  String get readerSubtitle => 'Bawaan pembaca manga & novel';

  @override
  String get history => 'Riwayat';

  @override
  String get historySubtitle => 'Serial yang pernah kamu tonton';

  @override
  String get downloads => 'Unduhan';

  @override
  String get downloadsSubtitle => 'Kelola episode yang kamu unduh';

  @override
  String get downloadsSubtitleTv => 'Tonton luring';

  @override
  String get storage => 'Penyimpanan';

  @override
  String get storageSubtitle => 'Kelola ruang yang dipakai aplikasi';

  @override
  String get torrents => 'Torrent';

  @override
  String get torrentsSubtitle => 'Pengaturan streaming & data';

  @override
  String get appearance => 'Tampilan';

  @override
  String get appearanceSubtitle => 'Warna aksen, lencana poster';

  @override
  String get searchLayout => 'Tata letak pencarian';

  @override
  String get searchLayoutSubtitle => 'Cara hasil lintas sumber ditampilkan';

  @override
  String get searchLayoutBlurb =>
      'Cara hasil lintas sumber ditampilkan. Vertikal = kisi per sumber; Horizontal = baris bergulir per sumber.';

  @override
  String get searchLayoutVertical => 'Vertikal (kisi)';

  @override
  String get searchLayoutHorizontal => 'Horizontal (baris)';

  @override
  String get batchDownloadStyle => 'Gaya unduhan massal';

  @override
  String get batchDownloadStyleSubtitle => 'Tampilan sheet multi-episode';

  @override
  String get batchDownloadStyleBlurb =>
      'Sheet yang muncul saat kamu mengunduh satu musim. Keduanya mengunduh hal yang sama persis — hanya pemilihnya yang berbeda.';

  @override
  String get batchDownloadClassic => 'Klasik';

  @override
  String get batchDownloadClassicBlurb =>
      'Sheet lengkap dengan kisi thumbnail per episode.';

  @override
  String get batchDownloadMinimal => 'Minimal';

  @override
  String get batchDownloadMinimalBlurb =>
      'Roda angka — pilih berapa episode yang diambil.';

  @override
  String get notifications => 'Notifikasi';

  @override
  String get notificationsSubtitle =>
      'Peringatan episode baru untuk serial langganan';

  @override
  String get dns => 'DNS';

  @override
  String get dnsSubtitle => 'Bypass blokir ISP pada sumber CS';

  @override
  String get dnsBlurb =>
      'DNS terenkripsi untuk sumber CloudStream — membantu bypass blokir ISP. Tidak aktif = koneksi normalmu.';

  @override
  String get dnsOffTvSubtitle =>
      'Tidak aktif · bypass blokir ISP pada sumber CS';

  @override
  String get privacy => 'Privasi';

  @override
  String get privacySubtitle => 'Sumber NSFW';

  @override
  String get shareLogs => 'Bagikan log';

  @override
  String get shareLogsSubtitle =>
      'Kirim log diagnostik untuk membantu memperbaiki masalah';

  @override
  String get sendingReport => 'Mengirim laporan…';

  @override
  String get reportSent => 'Laporan terkirim';

  @override
  String reportSentBody(String ref) {
    return 'Terima kasih. Jika kamu memberi tahu kami apa yang terjadi, sebutkan kode ini: $ref';
  }

  @override
  String get about => 'Tentang';

  @override
  String versionLabel(String version) {
    return 'v$version';
  }

  @override
  String get contributors => 'Kontributor';

  @override
  String get website => 'Situs web';

  @override
  String get communityChat => 'Obrolan komunitas';

  @override
  String get joinTheServer => 'Gabung ke server';

  @override
  String get viewTheSourceCode => 'Lihat kode sumber';

  @override
  String get howItWorks => 'Cara kerjanya';

  @override
  String get howItWorksSubtitle => 'Baru di sini? Panduan singkat';

  @override
  String get checkForUpdates => 'Periksa pembaruan';

  @override
  String get checkForUpdatesSubtitle => 'Dapatkan versi terbaru dari GitHub';

  @override
  String get checkingForUpdates => 'Memeriksa pembaruan…';

  @override
  String get betaUpdates => 'Pembaruan beta';

  @override
  String get betaUpdatesSubtitle =>
      'Dapatkan build prarilis lebih awal — mungkin belum stabil';

  @override
  String get supportTheApp => 'Dukung aplikasinya';

  @override
  String get buyMeACoffee => 'Traktir saya kopi';

  @override
  String get leadDeveloper => 'Pengembang Utama';

  @override
  String get addCloudStreamRepository => 'Tambah repositori CloudStream';

  @override
  String get installCloudStreamSources => 'Pasang sumber CloudStream';

  @override
  String get connectionsTvSubtitle => 'AniList, MyAnimeList, Simkl';

  @override
  String get profile => 'Profil';

  @override
  String get profileLock => 'Kunci profil';

  @override
  String get profileLockSubtitle => 'Minta PIN sebelum membuka profil ini';

  @override
  String get unlockProfile => 'Unlock profile';

  @override
  String enterProfilePin(Object name) {
    return 'Enter the PIN for $name';
  }

  @override
  String get wrongPin => 'Wrong PIN, try again';

  @override
  String get setProfilePin => 'Set profile PIN';

  @override
  String get confirmProfilePin => 'Confirm PIN';

  @override
  String get pinMismatch => 'PINs do not match';

  @override
  String get pinTooShort => 'Use at least 4 characters';

  @override
  String get changeProfilePin => 'Change PIN';

  @override
  String get removeProfileLock => 'Remove lock';

  @override
  String get useFingerprint => 'Use fingerprint';

  @override
  String get changeProfile => 'Ganti profil?';

  @override
  String get chooseWhoIsWatching => 'Pilih siapa yang menonton.';

  @override
  String get home => 'Beranda';

  @override
  String get myList => 'My List';

  @override
  String get forYou => 'UNTUKMU';

  @override
  String get browseTab => 'JELAJAH';

  @override
  String get explore => 'Explore';

  @override
  String get menu => 'Menu';

  @override
  String get schedule => 'Jadwal';

  @override
  String get scheduleExportIcs => 'Ekspor kalender (.ics)';

  @override
  String get scheduleExportIcsBlocked =>
      'Ekspor kalender tidak tersedia untuk profil Anak, mode penyamaran, atau sebelum profil termuat.';

  @override
  String get scheduleExportIcsEmpty =>
      'Belum ada jadwal mendatang untuk diekspor.';

  @override
  String get scheduleExportIcsFailed => 'Ekspor kalender gagal.';

  @override
  String get scheduleExportBlocked =>
      'Ekspor kalender tidak tersedia saat ini untuk melindungi privasi profil ini.';

  @override
  String get scheduleExportEmpty =>
      'Belum ada episode yang diikuti untuk diekspor.';

  @override
  String get pressBackAgainToExit => 'Tekan BACK lagi untuk keluar';

  @override
  String get pressBackAgainToExitTv => 'Tekan kembali lagi untuk keluar';

  @override
  String get selectSource => 'Pilih Sumber';

  @override
  String get accentWallpaper => 'Wallpaper';

  @override
  String get accentCoral => 'Koral';

  @override
  String get accentBlue => 'Biru';

  @override
  String get accentViolet => 'Ungu';

  @override
  String get accentEmerald => 'Zamrud';

  @override
  String get accentAmber => 'Amber';

  @override
  String get accentRose => 'Mawar';

  @override
  String get accentCyan => 'Sian';

  @override
  String get accentCrimson => 'Krimson';

  @override
  String get shaderOff => 'Tidak aktif';

  @override
  String get shaderOffDesc => 'Tanpa peningkatan';

  @override
  String get shaderSharpen => 'Pertajam';

  @override
  String get shaderSharpenDesc =>
      'Pulihkan detail — terbaik untuk sumber bersih';

  @override
  String get shaderDeblur => 'Hilangkan blur';

  @override
  String get shaderDeblurDesc =>
      'Pemulihan lebih lembut — untuk sumber buram / lembut';

  @override
  String get shaderDenoise => 'Kurangi derau';

  @override
  String get shaderDenoiseDesc => 'Bersihkan grain — untuk sumber terkompresi';

  @override
  String get shaderTierHigh => 'GPU kelas atas';

  @override
  String get shaderTierHighDesc =>
      'Upscaler VL berat + penskalaan HQ — butuh GPU kuat';

  @override
  String get shaderTierMid => 'GPU kelas menengah';

  @override
  String get shaderTierMidDesc =>
      'Upscaler ringan + deband — halus di sebagian besar ponsel';

  @override
  String get playerInfoResolution => 'Resolusi';

  @override
  String get playerInfoSource => 'Sumber';

  @override
  String get playerInfoQuality => 'Kualitas';

  @override
  String get playerInfoVideoCodec => 'Codec video';

  @override
  String get playerInfoAudioCodec => 'Codec audio';

  @override
  String get playerInfoFrameRate => 'Frame rate';

  @override
  String get playerInfoVideoBitrate => 'Bitrate video';

  @override
  String get playerInfoBuffer => 'Buffer';

  @override
  String get playerInfoDroppedFrames => 'Frame yang terlewat';

  @override
  String get playerInfoDecoder => 'Decoder';

  @override
  String get playerInfoSpeed => 'Kecepatan';

  @override
  String get playerInfoAudioTrack => 'Trek audio';

  @override
  String get playerInfoSubtitleTrack => 'Trek subtitle';

  @override
  String get playerInfoAudioBoost => 'Penguat audio';

  @override
  String get statusPlanToWatch => 'Rencana ditonton';

  @override
  String get statusWatching => 'Sedang ditonton';

  @override
  String get statusCompleted => 'Selesai';

  @override
  String get statusPaused => 'Dijeda';

  @override
  String get statusDropped => 'Berhenti';

  @override
  String get statusPlanning => 'Merencanakan';

  @override
  String get statusReading => 'Sedang dibaca';

  @override
  String get statusPlanToRead => 'Rencana dibaca';

  @override
  String providerHavingAMoment(String name) {
    return '$name sedang bermasalah';
  }

  @override
  String get providerHavingAMomentBody =>
      'Tidak merespons saat ini. Beri waktu sebentar — atau ganti penyedia metadata di Pengaturan.';

  @override
  String sourceNotAnswering(String name) {
    return '$name tidak merespons';
  }

  @override
  String get sourceNotAnsweringBody =>
      'Mungkin sedang mati atau memblokir permintaan. Coba lagi, atau pindah ke sumber lain dari atas.';

  @override
  String providerNeedsBreather(String name) {
    return '$name perlu istirahat';
  }

  @override
  String providerNeedsBreatherBody(int seconds) {
    return 'Kami terlalu sering bertanya. Coba lagi dalam $seconds dtk.';
  }

  @override
  String get showingWhatWeHave =>
      'Mungkin sedang mati, atau jaringanmu memblokirnya. Ini yang sudah kami punya.';

  @override
  String get titleLanguage => 'Bahasa judul';

  @override
  String get titleLanguageSubtitle => 'Cara judul AniList ditampilkan';

  @override
  String get titleLanguageNative => 'Asli';

  @override
  String get homeRowsLayout => 'Menyunting';

  @override
  String get homeRows => 'Atur Beranda';

  @override
  String get homeRowsSubtitle => 'Pilih apa yang tampil di Beranda';

  @override
  String get homeRowsFromYourLists => 'Dari daftarmu';

  @override
  String get homeRowsDiscover => 'Jelajahi';

  @override
  String get homeRowsHelp =>
      'Seret untuk mengurutkan. Matikan baris untuk menyembunyikannya.';

  @override
  String homeRowTrackerContinue(String tracker) {
    return 'Lanjutkan di $tracker';
  }

  @override
  String get trackerCaughtUp => 'Sudah tertinggal';

  @override
  String get homeRowNewEpisodes => 'Episode Baru';

  @override
  String get modeStreaming => 'Streaming';

  @override
  String get modeManga => 'Manga';

  @override
  String get modeNovel => 'Novel';

  @override
  String get relativeToday => 'Hari ini';

  @override
  String get relativeYesterday => 'Kemarin';

  @override
  String relativeDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hari lalu',
      one: '$count hari lalu',
    );
    return '$_temp0';
  }

  @override
  String relativeWeeksAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minggu lalu',
      one: '$count minggu lalu',
    );
    return '$_temp0';
  }

  @override
  String relativeMonthsAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bulan lalu',
      one: '$count bulan lalu',
    );
    return '$_temp0';
  }

  @override
  String relativeYearsAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tahun lalu',
      one: '$count tahun lalu',
    );
    return '$_temp0';
  }

  @override
  String get bootErrorTitle => 'Hutatsu tidak selesai memulai';

  @override
  String get bootErrorBody =>
      'Ada sesuatu yang tersimpan di perangkat ini yang membuatnya tidak bisa terbuka. Tidak ada yang hilang — akunmu dan semua yang tersinkron ke cloud tetap aman.';

  @override
  String get resetAppData => 'Atur ulang data aplikasi';

  @override
  String get resetAppDataTitle => 'Atur ulang data aplikasi?';

  @override
  String get resetAppDataBody =>
      'Ini menghapus yang tersimpan Hutatsu di perangkat ini agar bisa mulai dari awal.\n\nAkunmu dan yang tersinkron ke cloud tidak disentuh — masuk lagi dan pustakamu kembali.';

  @override
  String get resetAppDataDone => 'Tutup Hutatsu sepenuhnya lalu buka lagi.';

  @override
  String get detailsCopied => 'Detail disalin — kirimkan ke kami';

  @override
  String get copyDetails => 'Salin detail';

  @override
  String get goodToHaveYouHere => 'Senang kamu di sini.';

  @override
  String get onboardingIntro =>
      'Anime, manga dan novel — semua dalam satu aplikasi, diatur sesuai caramu.';

  @override
  String get youChooseWhatsInside => 'Kamu yang menentukan isinya';

  @override
  String get addTheSourcesYouWant =>
      'Tambahkan sumber yang kamu mau — begini caranya.';

  @override
  String get openProviders => 'Buka Penyedia';

  @override
  String get pickStreamingMangaOrNovels => 'Pilih streaming, manga atau novel';

  @override
  String get pasteInARepositoryLink => 'Tempel tautan repositori';

  @override
  String get browseAndGrab => 'Jelajahi dan ambil yang bagus';

  @override
  String get readyWhenYouAre => 'Siap kapan pun kamu siap.';

  @override
  String get addSourcesNow => 'Tambahkan sumber sekarang';

  @override
  String get illDoItLater => 'Nanti saja';

  @override
  String get howToUseTheApp => 'Cara memakai aplikasi';

  @override
  String get aFewTapsToAnything => 'Beberapa ketukan ke apa saja.';

  @override
  String get findSomething => 'Cari sesuatu';

  @override
  String get watchIt => 'Tonton';

  @override
  String get ifItWontLoad => 'Kalau tidak mau terbuka';

  @override
  String get saveForOffline => 'Simpan untuk luring';

  @override
  String get commonQuestions => 'Pertanyaan umum';

  @override
  String get noCommunityContributorsYet => 'Belum ada kontributor komunitas.';

  @override
  String get paged => 'Berhalaman';

  @override
  String get vertical => 'Vertikal';

  @override
  String get tapZonesReset => 'Zona sentuh direset';

  @override
  String get noUPIAppFoundUPIIDCopiedPasteItInYourUPIApp =>
      'Tidak ada aplikasi UPI — ID UPI disalin, tempel di aplikasi UPI-mu';

  @override
  String get donateWithPayPal => 'Donasi dengan PayPal';

  @override
  String get payViaUPI => 'Bayar via UPI';

  @override
  String get copyUPIID => 'Salin ID UPI';

  @override
  String get readingMode => 'Mode baca';

  @override
  String get fit => 'Pas';

  @override
  String get paperPageTurn => 'Paper turn (single-page only)';

  @override
  String get background => 'Latar';

  @override
  String get colourFilter => 'Filter warna';

  @override
  String get orientationLock => 'Kunci orientasi';

  @override
  String get openEpisodesIn => 'Open episodes in';

  @override
  String get openingLayoutWatchPage => 'Watch page';

  @override
  String get openingLayoutFullscreen => 'Fullscreen';

  @override
  String get watchServer => 'Server';

  @override
  String get watchUpNext => 'Up next';

  @override
  String watchAllEpisodes(int count) {
    return 'All episodes ($count)';
  }

  @override
  String get watchComments => 'Comments';

  @override
  String get watchEpisodes => 'Episodes';

  @override
  String get watchComingSoon => 'Coming soon';

  @override
  String get watchAutoplay => 'Auto-play';

  @override
  String get watchSeeMore => 'See more';

  @override
  String get watchSeeLess => 'See less';

  @override
  String get watchReverseOrder => 'Reverse order';

  @override
  String get doublePageLandscape => 'Dua halaman (landscape)';

  @override
  String get pairFacingPagesInALandscapeSpread =>
      'Pasangkan halaman yang berhadapan dalam tata letak landscape';

  @override
  String get cropBorders => 'Potong tepi';

  @override
  String get trimNearUniformEdgeMarginsFromAPage =>
      'Pangkas margin tepi yang hampir seragam dari halaman';

  @override
  String get preloadPages => 'Muat awal halaman';

  @override
  String get showPageNumber => 'Show page number';

  @override
  String get keepScreenOn => 'Jaga layar tetap menyala';

  @override
  String get readerFullscreen => 'Layar penuh';

  @override
  String get tapZones => 'Zona sentuh';

  @override
  String get whatTappingEachPartOfThePageDoes =>
      'Fungsi mengetuk tiap bagian halaman';

  @override
  String get font => 'Font';

  @override
  String get addFont => 'Tambah font';

  @override
  String get couldntAddFont => 'Tidak bisa menambahkan font itu';

  @override
  String get theme => 'Tema';

  @override
  String get fontSize => 'Ukuran font';

  @override
  String get lineHeight => 'Tinggi baris';

  @override
  String get margin => 'Margin';

  @override
  String get justifyText => 'Ratakan teks';

  @override
  String get textDirection => 'Arah teks';

  @override
  String get paragraphSpacing => 'Spasi paragraf';

  @override
  String get paginated => 'Berhalaman';

  @override
  String get bookStylePagesInsteadOfAContinuousScroll =>
      'Halaman bergaya buku, bukan gulir terus';

  @override
  String get enableNSFWSources => 'Aktifkan sumber NSFW?';

  @override
  String get showNSFWAniyomiSources => 'Tampilkan sumber NSFW Aniyomi?';

  @override
  String get incognitoMode => 'Mode penyamaran';

  @override
  String get pauseHistoryTrackingDiscordPresence =>
      'Jeda riwayat, pelacakan & Rich Presence Discord';

  @override
  String get enableNSFWSources2 => 'Aktifkan sumber NSFW';

  @override
  String get showSourcesMarked18 => 'Tampilkan sumber bertanda 18+';

  @override
  String get showNSFWSources => 'Tampilkan sumber NSFW';

  @override
  String get adultAniyomiExtensions => 'Ekstensi Aniyomi dewasa';

  @override
  String get opensubtitlesAPIKey => 'Kunci API OpenSubtitles';

  @override
  String get pasteYourKey => 'Tempel kuncimu';

  @override
  String get createAFreeKeyAtOpensubtitlesComConsumers =>
      'Buat kunci gratis di opensubtitles.com → Consumers.';

  @override
  String get shaderDownloadFailedCheckNetwork =>
      'Unduhan shader gagal — cek jaringan';

  @override
  String get anime4kEnhancement => 'Peningkatan Anime4K';

  @override
  String get mpvQualityPreset => 'Preset kualitas mpv';

  @override
  String get mpvQualityPresetDefault => 'Bawaan (pengaturan manual)';

  @override
  String get mpvQualityPresetHemat => 'Hemat - tanpa peningkatan, buffer kecil';

  @override
  String get mpvQualityPresetAnime => 'Anime - peningkatan seimbang';

  @override
  String get mpvQualityPresetMaks => 'Maks - peningkatan terkuat, buffer besar';

  @override
  String get mpvQualityPresetBlocked =>
      'Preset tidak bisa diubah sekarang (profil Anak, incognito, atau profil belum siap)';

  @override
  String get mpvQualityPresetNeedsShaders =>
      'Unduh shader Anime4K dulu (ketuk Peningkatan Anime4K di atas)';

  @override
  String get mpvQualityPresetRollback => 'Kembali ke preset sebelumnya';

  @override
  String get mpvQualityPresetFailed => 'Preset gagal dan sudah dikembalikan';

  @override
  String get anime4kGPUTier => 'Tingkat GPU Anime4K';

  @override
  String get cacheCleared => 'Cache dibersihkan';

  @override
  String get videoBufferSize => 'Ukuran buffer video';

  @override
  String get videoBufferLength => 'Panjang buffer video';

  @override
  String get playerInfoOverlay => 'Overlay info pemutar';

  @override
  String get defaultQuality => 'Kualitas bawaan';

  @override
  String get videoDecoder => 'Decoder video';

  @override
  String get videoRenderer => 'Renderer video';

  @override
  String get defaultAudio => 'Audio bawaan';

  @override
  String get defaultSpeed => 'Kecepatan bawaan';

  @override
  String get doubleTapSkip => 'Lewati dengan ketuk ganda';

  @override
  String get closeConfirmation => 'Konfirmasi keluar';

  @override
  String get megaskipDuration => 'Durasi MegaSkip';

  @override
  String get defaultPlayer => 'Pemutar bawaan';

  @override
  String get defaultAudioAnimeSubDub => 'Audio bawaan (sub/dub anime)';

  @override
  String get builtIn => 'Bawaan';

  @override
  String get playerControls => 'Kontrol pemutar';

  @override
  String get reorderOrHideTheButtonsOnThePlayerBar =>
      'Susun ulang atau sembunyikan tombol di bilah pemutar';

  @override
  String get resumePlayback => 'Lanjutkan pemutaran';

  @override
  String get continueFromWhereYouLeftOff =>
      'Lanjutkan dari tempat kamu berhenti';

  @override
  String get askBeforeJumping => 'Tanya sebelum melompat';

  @override
  String get autoAddToMyList => 'Otomatis tambahkan ke My List';

  @override
  String get addATitleToMyListWhenYouStartWatchingIt =>
      'Tambahkan judul ke My List saat kamu mulai menonton';

  @override
  String get autoTrack => 'Pelacakan otomatis';

  @override
  String get confirm => 'konfirmasi';

  @override
  String get autoplayNextEpisode => 'Putar episode berikutnya otomatis';

  @override
  String get autoSkipFillerEpisodes => 'Lewati episode filler otomatis';

  @override
  String get autoplayTrailer => 'Putar trailer otomatis';

  @override
  String get playATitleSTrailerOnItsDetailPage =>
      'Putar trailer sebuah judul di halaman detailnya';

  @override
  String get playTrailersInHD => 'Putar trailer dalam HD';

  @override
  String get skipIntroButton => 'Tombol Lewati intro';

  @override
  String get showSkipOpeningEndingOnAnimeWhenDetected =>
      'Tampilkan Lewati opening/ending di anime (ketika terdeteksi)';

  @override
  String get autoSkipOpening => 'Lewati opening otomatis';

  @override
  String get jumpPastTheOPOnItsOwnNoTap =>
      'Lompat melewati OP secara otomatis, tanpa ketuk';

  @override
  String get autoSkipRecap => 'Lewati rekap otomatis';

  @override
  String get jumpPastThePreviouslyOnRecapNoTap =>
      'Lompat melewati rekap \"previously on\" secara otomatis, tanpa ketuk';

  @override
  String get autoSkipEnding => 'Lewati ending otomatis';

  @override
  String get jumpPastTheEDOnItsOwnNoTap =>
      'Lompat melewati ED secara otomatis, tanpa ketuk';

  @override
  String get megaskipButton => 'Tombol MegaSkip';

  @override
  String get aJumpForwardButtonInThePlayerAnyVideo =>
      'Tombol lompat maju di pemutar (video apa pun)';

  @override
  String get seekButton => 'Tampilkan tombol lompat video';

  @override
  String get seekButtonDescription =>
      'Tampilkan tombol lompat maju dan mundur di pemutar';

  @override
  String get seekButtonDuration => 'Durasi Lompat';

  @override
  String get selectSeekButtonDurationDescription =>
      'Pilih durasi lompat untuk tombol lompat';

  @override
  String get nativeTVPlayer => 'Pemutar TV bawaan';

  @override
  String get tvDecoderMode => 'TV decoder priority';

  @override
  String get tvDecoderHardwareOnly => 'Hardware only';

  @override
  String get tvDecoderHardwareFirst => 'Hardware first (software fallback)';

  @override
  String get tvDecoderSoftwareFirst => 'Software first (hardware fallback)';

  @override
  String get softwareAudioDolbyDTS => 'Audio perangkat lunak (Dolby/DTS)';

  @override
  String get seekPreviewOnline => 'Pratinjau lompat (online)';

  @override
  String get thumbnailsWhileScrubbingStreamsCostsExtraData =>
      'Thumbnail saat menggeser streaming — memakai data lebih';

  @override
  String get inAppMiniPlayer => 'In-app mini-player';

  @override
  String get inAppMiniPlayerSubtitle =>
      'Keep watching while browsing Hutatsu. Pinch to resize.';

  @override
  String get autoPictureInPicture => 'Gambar dalam gambar otomatis';

  @override
  String get shrinkToAFloatingWindowWhenYouLeaveTheApp =>
      'Perkecil ke jendela mengambang saat kamu keluar dari aplikasi';

  @override
  String get showQualityLabel => 'Tampilkan label kualitas';

  @override
  String get plainQualityTextEG1080pOnTheTopBarRight =>
      'Teks kualitas biasa (mis. 1080p) di kanan bilah atas';

  @override
  String get gestureControls => 'Kontrol gestur';

  @override
  String get swipeLeftForBrightnessRightForVolume =>
      'Geser kiri untuk kecerahan, kanan untuk volume';

  @override
  String get swipeToSeek => 'Geser untuk melompat';

  @override
  String get dragLeftOrRightAcrossTheVideoToScrub =>
      'Seret ke kiri atau kanan di video untuk menggulir';

  @override
  String get holdFor2Speed => 'Tahan untuk kecepatan 2×';

  @override
  String get longPressTheVideoToPlayAt2WhileHeld =>
      'Tekan lama video untuk memutar 2× selama ditahan';

  @override
  String get clearImageVideoCache => 'Bersihkan cache gambar & video';

  @override
  String get styledSubtitlesLibass => 'Subtitle bergaya (libass)';

  @override
  String get subtitleStyle => 'Gaya subtitle';

  @override
  String get requiredForOnlineSubtitleSearch =>
      'Wajib untuk pencarian subtitle online';

  @override
  String get subtitleLanguage => 'Bahasa subtitle';

  @override
  String get autoDownloadSubtitles => 'Unduh subtitle otomatis';

  @override
  String get whenTheSourceHasNoSubtitleInYourLanguage =>
      'Saat sumber tidak punya subtitle dalam bahasamu';

  @override
  String get autoTranslateSubtitles => 'Terjemahkan subtitle otomatis';

  @override
  String get translateToYourLanguageOnPlayWhenTheSourceHasNone =>
      'Terjemahkan ke bahasamu saat diputar (bila sumber tidak punya)';

  @override
  String get translateSubtitlesTo => 'Terjemahkan subtitle ke';

  @override
  String get pickALanguage => 'Pilih bahasa';

  @override
  String get customColour => 'Warna kustom';

  @override
  String get materialYou => 'Material You';

  @override
  String get coloursFromYourWallpaper => 'Warna dari wallpaper-mu';

  @override
  String get pureBlackBackground => 'Latar hitam pekat';

  @override
  String get trueBlackForOLED => 'Hitam pekat untuk OLED';

  @override
  String get posterBadges => 'Lencana poster';

  @override
  String get qualityAndSubDubBadges => 'Lencana skor, kualitas dan Sub/Dub';

  @override
  String get animateLists => 'Animasi daftar';

  @override
  String get cardsFadeInAsYouScroll => 'Kartu memudar saat kamu menggulir';

  @override
  String get animationStyle => 'Gaya animasi';

  @override
  String get turnOffMaterialYouToPickAColourYourself =>
      'Matikan Material You untuk memilih warna sendiri';

  @override
  String get removableDrive => 'Drive yang bisa dilepas';

  @override
  String get chooseFolder => 'Pilih folder…';

  @override
  String get resetToDefault => 'Atur ke bawaan';

  @override
  String get connected => 'Terhubung';

  @override
  String get imageCacheCleared => 'Cache gambar dibersihkan';

  @override
  String get providerCacheCleared => 'Cache penyedia dibersihkan';

  @override
  String get clearImageCache => 'Bersihkan cache gambar';

  @override
  String get clearProviderCache => 'Bersihkan cache penyedia';

  @override
  String get showTitleE2 => 'Tampilkan judul · E2';

  @override
  String get pinned => 'Disematkan';

  @override
  String get exoplayerSpikeDev => 'Uji ExoPlayer (dev)';

  @override
  String get sp0TestSurfaceViewPlaybackSmoothness =>
      'SP0 — uji kelancaran pemutaran SurfaceView';

  @override
  String get pasteDiscordToken => 'Tempel token Discord';

  @override
  String get yourDiscordUserToken => 'Token pengguna Discord-mu';

  @override
  String get pasteToken => 'Tempel token';

  @override
  String get useMobileDataForTorrents => 'Pakai data seluler untuk torrent';

  @override
  String get discordConnected => 'Discord terhubung';

  @override
  String get disconnectDiscord => 'Putuskan Discord?';

  @override
  String get notConfigured => 'Belum dikonfigurasi';

  @override
  String get aDiscordApplicationIDMustBeSetInTheBuildFirst =>
      'ID Aplikasi Discord harus diatur di build terlebih dahulu.';

  @override
  String get richPresence => 'Rich Presence';

  @override
  String get showWhatYouReWatchingOnYourProfile =>
      'Tampilkan yang kamu tonton di profilmu';

  @override
  String get signInToLinkYourAccount => 'Masuk untuk menautkan akunmu';

  @override
  String get autoSync => 'Sinkron otomatis';

  @override
  String
  get disconnectingHereOnlySignsThisTrackerOutOnTheTVYourPhoneStaysConnected =>
      'Memutus di sini hanya mengeluarkan pelacak ini dari TV — ponselmu tetap terhubung.';

  @override
  String get continueWatching => 'Lanjutkan Menonton';

  @override
  String get continueReading => 'Lanjutkan Membaca';

  @override
  String get seeAll => 'Lihat semua';

  @override
  String get libraryLabel => 'Pustaka';

  @override
  String get sortBy => 'Urutkan berdasarkan';

  @override
  String get newEpisodeBadges => 'New episode badges';

  @override
  String get comingSoonShort => 'Soon';

  @override
  String get newCategory => 'Kategori baru';

  @override
  String get personaGym => 'Persona, Gym, …';

  @override
  String get deleteCategory => 'Hapus kategori';

  @override
  String get yourTitlesStayOnlyTheLabelGoes =>
      'Judulmu tetap — hanya labelnya yang hilang';

  @override
  String get renameCategory => 'Ganti nama kategori';

  @override
  String get manageTrackers => 'Kelola pelacak';

  @override
  String get trackers => 'Pelacak';

  @override
  String get showLabel => 'Tampilkan';

  @override
  String get couldnTLoadPullToRefresh =>
      'Tidak bisa memuat — tarik untuk menyegarkan';

  @override
  String get noTitlesInThisList => 'Tidak ada judul dalam daftar ini';

  @override
  String get signInToBuildYourList => 'Masuk untuk menyusun daftarmu';

  @override
  String get signInToBuildYourListDesc =>
      'Simpan dan pantau anime, manga, dan novel favoritmu.';

  @override
  String get titlesYouAddAppearHere =>
      'Judul yang kamu tambahkan akan muncul di sini';

  @override
  String get couldnTLoadTryAgainFromSettings =>
      'Tidak bisa memuat — coba lagi dari Pengaturan';

  @override
  String get search2 => 'Cari…';

  @override
  String get voiceSearch => 'Pencarian suara';

  @override
  String get voiceSearchListening => 'Listening…';

  @override
  String get voiceSearchPreparing => 'Getting ready…';

  @override
  String get voiceSearchProcessing => 'Finding the words…';

  @override
  String get voiceSearchPermission =>
      'Allow microphone access to use voice search.';

  @override
  String get voiceSearchSpeechPermission =>
      'Allow speech recognition in Settings to use voice search.';

  @override
  String get voiceSearchTypingAvailable => 'You can still type your search.';

  @override
  String get voiceSearchServiceNotice =>
      'Voice recognition uses your device’s speech service.';

  @override
  String get voiceSearchFailed => 'Voice search failed. Please try again.';

  @override
  String get voiceSearchNoMatch =>
      'Couldn’t hear a title. Please try speaking again.';

  @override
  String get allSources => 'Semua sumber';

  @override
  String get currentSource => 'Sumber saat ini';

  @override
  String get searchFailedTryAgain => 'Pencarian gagal — coba lagi';

  @override
  String get searchForSomethingToWatch => 'Cari sesuatu untuk ditonton';

  @override
  String get recentSearches => 'Pencarian terakhir';

  @override
  String get clearSearchHistory => 'Bersihkan riwayat pencarian';

  @override
  String get checkTheSpellingOrTryADifferentTitle =>
      'Periksa ejaan atau coba judul lain.';

  @override
  String get browseSources => 'Jelajahi sumber';

  @override
  String get thisSourceHasNoFilters => 'Sumber ini tidak punya filter';

  @override
  String get searchIn => 'Cari di';

  @override
  String get filters => 'Filter';

  @override
  String get sourceFilters => 'Filter sumber';

  @override
  String get clearFilters => 'Bersihkan filter';

  @override
  String get topPicks => 'Pilihan teratas';

  @override
  String get anime => 'Anime';

  @override
  String get moviesSeries => 'Film & Series';

  @override
  String get noSourcesInstalled => 'Belum ada sumber terpasang';

  @override
  String get fromYourResults => '· dari hasilmu';

  @override
  String get any => 'Apa saja';

  @override
  String get someSourcesDonTProvideGenres =>
      'sebagian sumber tidak memberi genre';

  @override
  String get searchInSources => 'Cari di sumber';

  @override
  String get turnAllOff => 'Matikan semua';

  @override
  String get turnedOn => 'Turned on';

  @override
  String get moreSources => 'More sources';

  @override
  String get findASource => 'Find a source';

  @override
  String get infoAndSearch => 'Info & search';

  @override
  String sourcesOnCount(int on, int total) {
    return 'Pick where search looks · $on of $total on';
  }

  @override
  String get extensionsUpdated => 'Ekstensi diperbarui';

  @override
  String get incognito => 'Penyamaran';

  @override
  String get reconnectToSync => 'Hubungkan kembali untuk sinkronkan';

  @override
  String get yourSessionExpiredTapToSignInAndSyncYourLibrary =>
      'Sesi kamu habis — ketuk untuk masuk dan sinkronkan pustakamu.';

  @override
  String get solveCloudflare => 'Selesaikan Cloudflare';

  @override
  String get switchSource => 'Ganti sumber';

  @override
  String get moviesTV => 'Film & TV';

  @override
  String get couldnTLoadComingSoonPullToRefresh =>
      'Tidak bisa memuat yang akan datang — tarik untuk menyegarkan.';

  @override
  String get streamURL => 'URL Streaming';

  @override
  String get exoplayerSurfaceViewSpikeSP0 => 'Uji SurfaceView ExoPlayer (SP0)';

  @override
  String get episodes => 'Episode';

  @override
  String get season => 'Musim';

  @override
  String get jumpToEpisode => 'Lompat ke episode…';

  @override
  String get preferredLanguage => 'Bahasa pilihan…';

  @override
  String get searchOnline => 'Cari online…';

  @override
  String get onlineSubtitles => 'Subtitle online';

  @override
  String get audioSubs => 'Audio & Sub';

  @override
  String get nextEpisode => 'Episode Berikutnya';

  @override
  String get colour => 'Warna';

  @override
  String get snapshot => 'Tangkapan layar';

  @override
  String get sleepTimer => 'Timer tidur';

  @override
  String get pictureInPicture => 'Gambar dalam gambar';

  @override
  String get switchPlayer => 'Switch Player';

  @override
  String get cast => 'Siaran';

  @override
  String get dartCastTitle => 'Cast (AirPlay / DLNA / Chromecast)';

  @override
  String get dartCastSearch => 'Cari perangkat';

  @override
  String get dartCastSearching => 'Mencari perangkat cast…';

  @override
  String get dartCastNotSearched =>
      'Perangkat belum dicari. Tidak ada yang terhubung otomatis.';

  @override
  String get dartCastPickDevice => 'Pilih perangkat untuk mulai cast.';

  @override
  String get dartCastNoneFound => 'Tidak ada perangkat cast ditemukan.';

  @override
  String get dartCastUnknown =>
      'Status perangkat cast tidak diketahui. Cari lagi.';

  @override
  String get dartCastConnecting => 'Menghubungkan…';

  @override
  String dartCastActive(String device) {
    return 'Cast ke $device';
  }

  @override
  String get dartCastBlocked =>
      'Cast tidak tersedia untuk profil atau mode ini.';

  @override
  String get dartCastAdultBlocked =>
      'Konten dewasa butuh toggle 18+ sebelum cast.';

  @override
  String get dartCastNativeActive =>
      'Cast bawaan sudah aktif. Hentikan dulu sebelum memakai jalur cast ini.';

  @override
  String get dartCastNoSource => 'Belum ada sumber yang bisa diputar.';

  @override
  String get dartCastFailed => 'Cast gagal. Coba perangkat atau sumber lain.';

  @override
  String get dartCastDisconnect => 'Putuskan';

  @override
  String get playbackStats => 'Statistik pemutaran';

  @override
  String get sleepTimerOn => 'Timer tidur aktif';

  @override
  String get lockControls => 'Kunci kontrol';

  @override
  String get chat => 'Obrolan';

  @override
  String get previousEpisode => 'Episode sebelumnya';

  @override
  String get nextEpisode2 => 'Episode berikutnya';

  @override
  String get translated => 'Diterjemahkan';

  @override
  String get thisSourceCanTBeCastTryAnotherSource =>
      'Sumber ini tidak bisa disiarkan — coba sumber lain.';

  @override
  String get rewind10Seconds => 'Mundur 10 detik';

  @override
  String get forward10Seconds => 'Maju 10 detik';

  @override
  String get stopCasting => 'Hentikan siaran';

  @override
  String get usingTheBuiltInPlayerForThisSource =>
      'Menggunakan pemutar bawaan untuk sumber ini.';

  @override
  String get closeVideo => 'Tutup video?';

  @override
  String get areYouSureYouWantToCloseTheVideo => 'Yakin mau menutup video?';

  @override
  String get downloadInSettings => 'Unduh di Pengaturan';

  @override
  String get getTheAnime4KShaders06MBThenTurnItOn =>
      'Ambil shader Anime4K (~0,6 MB), lalu nyalakan';

  @override
  String get gpuTIER => 'TINGKAT GPU';

  @override
  String get endOfEpisode => 'Akhir episode';

  @override
  String get closeAppWhenTimerEnds => 'Tutup aplikasi saat timer selesai';

  @override
  String get exitTheAppToSaveBattery =>
      'Keluar dari aplikasi untuk hemat baterai';

  @override
  String get playNow => 'Putar sekarang';

  @override
  String get skipRecap => 'Lewati rekap';

  @override
  String get unlockControls => 'Buka kunci kontrol';

  @override
  String get tapToUnlock => 'Ketuk untuk membuka kunci';

  @override
  String get subtitleDelay => 'Jeda subtitle';

  @override
  String get audioDelay => 'Jeda audio';

  @override
  String get androidPlayer => 'Pemutar Android (Eksperimental)';

  @override
  String get androidPlayerUnavailable => 'Pemutar Android tidak bisa dimulai';

  @override
  String get audioNormalization => 'Normalisasi audio';

  @override
  String get searchSubtitlesOnline => 'Cari subtitle online';

  @override
  String get loadFromFile => 'Muat dari file…';

  @override
  String get translateSubtitles => 'Terjemahkan subtitle…';

  @override
  String get language => 'Bahasa:';

  @override
  String get movieOrShowTitle => 'Judul film atau serial';

  @override
  String get theQuickBrownFox => 'Rubah coklat itu berlari cepat';

  @override
  String get seekBar => 'Bilah lompat';

  @override
  String get autoScrollSettings => 'Pengaturan gulir otomatis';

  @override
  String get autoScroll => 'Gulir otomatis';

  @override
  String get touchThePageToPauseItPicksUpAgainWhenYouLetGo =>
      'Sentuh halaman untuk jeda — lanjut lagi saat kamu lepaskan.';

  @override
  String get floatingButton => 'Tombol mengambang';

  @override
  String get nextChapter => 'Bab berikutnya';

  @override
  String get orKeepPulling => 'atau terus menarik';

  @override
  String get thatSTheLastChapter => 'Itu bab terakhir.';

  @override
  String get readerSettings => 'Pengaturan pembaca';

  @override
  String get noOtherChaptersLoadedYet => 'Belum ada bab lain yang dimuat';

  @override
  String get chapters => 'Bab';

  @override
  String get direction => 'Arah';

  @override
  String get autoWebtoonMode => 'Mode webtoon otomatis';

  @override
  String get pullToChangeChapter => 'Tarik untuk ganti bab';

  @override
  String get volumeKeysTurnPages => 'Tombol volume mengganti halaman';

  @override
  String get invertVolumeKeys => 'Balik tombol volume';

  @override
  String get brightness => 'Kecerahan';

  @override
  String get previousChapter => 'Bab sebelumnya';

  @override
  String get thisTitle => 'Judul ini';

  @override
  String get nextChapter2 => 'Bab berikutnya →';

  @override
  String get textSize => 'Ukuran teks';

  @override
  String get appliesStraightAway => 'Langsung berlaku';

  @override
  String get left => 'Kiri';

  @override
  String get justify => 'Ratakan';

  @override
  String get ltr => 'LTR';

  @override
  String get rtl => 'RTL';

  @override
  String get letterSpacing => 'Spasi huruf';

  @override
  String get wordSpacing => 'Spasi kata';

  @override
  String get alignment => 'Perataan';

  @override
  String get a => 'A';

  @override
  String get searchEpisodes => 'Cari episode';

  @override
  String get titleOrEpisodeNumber => 'Judul atau nomor episode';

  @override
  String get failedToLoadThisTitle => 'Gagal memuat judul ini';

  @override
  String get offlineTitle => 'Kamu sedang luring';

  @override
  String get offlineBody => 'Cek koneksimu lalu coba lagi.';

  @override
  String get backOnline => 'Back online';

  @override
  String get noInternet => 'No internet connection';

  @override
  String get changeStatus => 'Ubah status';

  @override
  String get tracking => 'Pelacakan';

  @override
  String get noEpisodesAvailableFromThisSource =>
      'Tidak ada episode dari sumber ini';

  @override
  String get episodesNotYetAired => 'Episodes not yet aired — check back later';

  @override
  String get noEpisodesMatchYourSearch =>
      'Tidak ada episode yang cocok dengan pencarianmu';

  @override
  String get everyChapterIsAlreadyDownloaded => 'Semua bab sudah diunduh';

  @override
  String get downloadChapters => 'Unduh bab';

  @override
  String get thisWillTakeAWhileAndUseALotOfStorage =>
      'Ini akan memakan waktu lama dan banyak ruang penyimpanan';

  @override
  String get findEpisode => 'Cari episode';

  @override
  String get findChapter => 'Find chapter';

  @override
  String get refreshChapters => 'Muat ulang bab';

  @override
  String get refreshEpisodes => 'Muat ulang episode';

  @override
  String get reverseList => 'Balik urutan daftar';

  @override
  String get seasons => 'Musim';

  @override
  String get goToEpisode => 'Ke episode';

  @override
  String get episodeNumber => 'Nomor episode';

  @override
  String get cancelDownload => 'Batalkan unduhan';

  @override
  String get downloaded => 'Terunduh';

  @override
  String get downloadChapter => 'Unduh bab';

  @override
  String get deleteDownload => 'Hapus unduhan';

  @override
  String get resumeDownload => 'Lanjutkan unduhan';

  @override
  String get status => 'Status';

  @override
  String get year => 'Tahun';

  @override
  String get studio => 'Studio';

  @override
  String get genres => 'Genre';

  @override
  String get synopsis => 'Sinopsis';

  @override
  String get readMore => 'Baca selengkapnya';

  @override
  String get downloadChooseServer => 'Unduh · pilih server';

  @override
  String get noDownloadSourcesFound => 'Tidak ditemukan sumber unduhan';

  @override
  String get audio => 'Audio';

  @override
  String get noEpisodesMatch => 'Tidak ada episode yang cocok';

  @override
  String get selectEpisodes => 'Pilih episode';

  @override
  String get startFrom => 'Mulai dari';

  @override
  String get jumpToEpisode2 => 'Lompat ke episode';

  @override
  String get downloadEpisodes => 'Unduh episode';

  @override
  String get noEpisodes => 'Tidak ada episode';

  @override
  String get dub2 => 'dub';

  @override
  String get autoBestAvailable => 'Otomatis · terbaik yang tersedia';

  @override
  String get linksReloaded => 'Tautan dimuat ulang';

  @override
  String get noSourcesFoundForThisEpisode =>
      'Tidak ditemukan sumber untuk episode ini';

  @override
  String get starring => 'Pemain';

  @override
  String get creators => 'Kreator';

  @override
  String get notify => 'Beri tahu';

  @override
  String get stopAlerts => 'Hentikan peringatan';

  @override
  String get trackedEditStatusScoreProgress =>
      'Dilacak — ubah status, skor & progres';

  @override
  String get openSourceSite => 'Buka situs sumber';

  @override
  String get signInToSource => 'Masuk';

  @override
  String get welcomeBack => 'Selamat datang kembali';

  @override
  String get signInToSyncYourListAcrossDevices =>
      'Masuk untuk menyinkronkan daftarmu di semua perangkat.';

  @override
  String get logIn => 'Masuk';

  @override
  String get passwordMustBeAtLeast8Characters =>
      'Kata sandi minimal 8 karakter';

  @override
  String get createAccount => 'Buat akun';

  @override
  String get saveYourListAndContinueWatchingAnywhere =>
      'Simpan daftarmu dan lanjutkan menonton di mana saja.';

  @override
  String get notSignedIn => 'Belum masuk';

  @override
  String get noAccountConnected => 'Belum ada akun terhubung';

  @override
  String get haveTheApp => 'Punya aplikasinya?';

  @override
  String get noApp => 'Belum punya aplikasi?';

  @override
  String get resetPassword => 'Atur ulang kata sandi';

  @override
  String get youExampleCom => 'you@example.com';

  @override
  String get sendLink => 'Kirim tautan';

  @override
  String get email => 'Email';

  @override
  String get password => 'Kata sandi';

  @override
  String get forgotPassword => 'Lupa kata sandi?';

  @override
  String get name => 'Nama';

  @override
  String get password8Characters => 'Kata sandi (8+ karakter)';

  @override
  String get editName => 'Ubah nama';

  @override
  String get yourName => 'Namamu';

  @override
  String get couldnTUpdateYourName => 'Tidak bisa memperbarui namamu';

  @override
  String get pairATV => 'Pasangkan TV';

  @override
  String get addPhoto => 'Tambah foto';

  @override
  String get backUpBeforeLoggingOut => 'Cadangkan sebelum keluar?';

  @override
  String get logOutAnyway => 'Tetap keluar';

  @override
  String get reconnect => 'Hubungkan kembali';

  @override
  String get signInWithYourPhone => 'Masuk dengan ponselmu';

  @override
  String get signingIn => 'Sedang masuk…';

  @override
  String get getANewCode => 'Ambil kode baru';

  @override
  String get sendTrackers => 'Kirim pelacak';

  @override
  String get chooseTrackersToSend => 'Pilih pelacak yang dikirim';

  @override
  String get sendToTV => 'Kirim ke TV';

  @override
  String get signInToYourAccountFirstNthenPairYourTV =>
      'Masuk ke akunmu dulu,\\nlalu pasangkan TV-mu.';

  @override
  String get enterTheCodeFromYourTV => 'Masukkan kode dari TV-mu';

  @override
  String get abcd2345 => 'ABCD 2345';

  @override
  String get thisTVWillSignIntoYourAccountYouCanSignItOutLater =>
      'TV ini akan masuk ke akunmu. Kamu bisa mengeluarkannya nanti.';

  @override
  String get alsoSendYourTrackersAniListMyAnimeListSimkl =>
      'Kirim juga pelacakmu (AniList, MyAnimeList, Simkl)';

  @override
  String get yourTVIsSignedIn => 'TV-mu sudah masuk';

  @override
  String get itShouldSwitchToYourAccountInAMoment =>
      'Seharusnya langsung beralih ke akunmu.';

  @override
  String get backedUpToCloud => 'Dicadangkan ke cloud';

  @override
  String get couldnTSaveTheBackupFileStoragePermissionMayBeNeeded =>
      'Tidak bisa menyimpan file cadangan — mungkin perlu izin penyimpanan.';

  @override
  String get noCloudBackupFound => 'Tidak ditemukan cadangan cloud';

  @override
  String get thatFileIsnTAValidBackup => 'File itu bukan cadangan yang valid.';

  @override
  String get pickABackup => 'Pilih cadangan';

  @override
  String get couldnTReadThatBackupFile =>
      'Tidak bisa membaca file cadangan itu.';

  @override
  String get restoreComplete => 'Pemulihan selesai';

  @override
  String get saveToAFile => 'Simpan ke file';

  @override
  String get saveABackupFileToYourDownloadsFolder =>
      'Simpan file cadangan ke folder Unduhanmu';

  @override
  String get backUpToCloud => 'Cadangkan ke cloud';

  @override
  String get saveACopyToYourAccountNeedsSignIn =>
      'Simpan salinan ke akunmu · perlu masuk';

  @override
  String get restoreFromAFile => 'Pulihkan dari file';

  @override
  String get pickABackupFileYouSavedEarlier =>
      'Pilih file cadangan yang sebelumnya kamu simpan';

  @override
  String get restoreFromCloud => 'Pulihkan dari cloud';

  @override
  String get bringBackYourLatestCloudBackup =>
      'Kembalikan cadangan cloud terbarumu';

  @override
  String get episodesYouDownloadAppearHere =>
      'Episode yang kamu unduh akan muncul di sini';

  @override
  String get deleteAllEpisodes => 'Hapus semua episode';

  @override
  String get deleteAllDownloads => 'Hapus semua unduhan?';

  @override
  String get deleteAll => 'Hapus semua';

  @override
  String get changeDownloadFolder => 'Ganti folder unduhan';

  @override
  String get savingTo => 'Menyimpan ke';

  @override
  String get needsAFileManagerAppOnTheTV =>
      'Butuh aplikasi pengelola file di TV';

  @override
  String get downloadLocation => 'Lokasi unduhan';

  @override
  String get novelChaptersYouDownloadAppearHere =>
      'Bab novel yang kamu unduh akan muncul di sini';

  @override
  String get stopDownloading => 'Hentikan unduhan?';

  @override
  String get keepGoing => 'Lanjutkan saja';

  @override
  String get stopAll => 'Hentikan semua';

  @override
  String get searchDownloads => 'Cari unduhan';

  @override
  String get deleteAllChapters => 'Hapus semua bab';

  @override
  String get deleteAllChapters2 => 'Hapus semua bab?';

  @override
  String get chapter => 'Bab';

  @override
  String get downloadSettings => 'Pengaturan unduhan';

  @override
  String get parallelDownloads => 'Unduhan paralel';

  @override
  String get connectionsPerDownload => 'Koneksi per unduhan';

  @override
  String get novels => 'Novel';

  @override
  String get noDownloadsMatchYourSearch =>
      'Tidak ada unduhan yang cocok dengan pencarianmu';

  @override
  String get collapseAll => 'Ciutkan semua';

  @override
  String get requestedControl => 'Meminta kendali';

  @override
  String get noParticipantsYet => 'Belum ada peserta';

  @override
  String get guest => 'Tamu';

  @override
  String get wantsControl => 'Ingin kendali';

  @override
  String get giveControl => 'Berikan kendali';

  @override
  String get hostControlsPlayback => 'Host mengendalikan pemutaran';

  @override
  String get requestControl => 'Minta kendali';

  @override
  String get inviteCopied => 'Undangan disalin';

  @override
  String get roomChat => 'Obrolan Ruang';

  @override
  String get noMessagesYet => 'Belum ada pesan';

  @override
  String get message => 'Pesan…';

  @override
  String get invite => 'Undang';

  @override
  String get watchTogether => 'Nonton Bersama';

  @override
  String get createARoom => 'Buat ruang';

  @override
  String get joinWithACode => 'Gabung dengan kode';

  @override
  String get roomNotFound => 'Ruang tidak ditemukan';

  @override
  String get enterRoomCode => 'Masukkan kode ruang';

  @override
  String get eGABC234 => 'mis. ABC234';

  @override
  String get hostIsChoosing => 'Host sedang memilih…';

  @override
  String get youLlStartWatchingAutomaticallyWhenTheHostPlaysSomething =>
      'Kamu akan mulai menonton otomatis saat host memainkan sesuatu.';

  @override
  String get participants => 'Peserta';

  @override
  String get signInToUseWatchParty => 'Masuk untuk memakai Nonton Bareng';

  @override
  String get youReAlreadyInAParty => 'Kamu sudah ada di sebuah sesi';

  @override
  String get watchTogether2 => 'Nonton bersama';

  @override
  String get createAPartyAndInviteFriendsOrJoinAnExistingOneWithACode =>
      'Buat sesi lalu undang teman, atau gabung sesi yang ada dengan kode.';

  @override
  String get aniyomiIsnTAvailableOnThisDevice =>
      'Aniyomi tidak tersedia di perangkat ini.';

  @override
  String get installed => 'Terpasang';

  @override
  String get repositories => 'Repositori';

  @override
  String get languages => 'Bahasa';

  @override
  String get addAniyomiRepo => 'Tambah repo Aniyomi';

  @override
  String get noAniyomiSourcesInstalled => 'Belum ada sumber Aniyomi terpasang.';

  @override
  String get removeRepo => 'Copot repo?';

  @override
  String get noAniyomiReposAddedYetNPressAddAniyomiRepoToAddOne =>
      'Belum ada repo Aniyomi ditambahkan.\\nTekan \"Tambah repo Aniyomi\" untuk menambahnya.';

  @override
  String get addRepository => 'Tambah repositori';

  @override
  String get searchNovelSources => 'Cari sumber novel';

  @override
  String get noSourcesInstalledYet => 'Belum ada sumber terpasang.';

  @override
  String get addNovelRepo => 'Tambah repo novel';

  @override
  String get removeRepository => 'Copot repositori';

  @override
  String get noSourcesInThisRepo => 'Tidak ada sumber di repo ini.';

  @override
  String get addRepo => 'Tambah repo';

  @override
  String get noProvidersInstalled => 'Belum ada penyedia terpasang.';

  @override
  String get noSourcesInThisRepoYet => 'Belum ada sumber di repo ini.';

  @override
  String get leaveBlankToUseTheRepoSOwnName =>
      'Biarkan kosong untuk memakai nama asli repo';

  @override
  String get addCloudStreamRepo => 'Tambah repo CloudStream';

  @override
  String get noCloudStreamSourcesInstalled =>
      'Belum ada sumber CloudStream terpasang.';

  @override
  String get cloudstream => 'cloudstream';

  @override
  String get sourceSettings => 'Pengaturan sumber';

  @override
  String get otherSettings => 'Pengaturan lain';

  @override
  String get otherSettingsSubtitle =>
      'Sumber ini punya pengaturan yang belum bisa ditampilkan di sini';

  @override
  String get sourceDomain => 'Domain sumber';

  @override
  String get sourceDomainHint =>
      'Biarkan kosong untuk memakai domain asli sumber.';

  @override
  String resetSourceDataConfirm(String name) {
    return 'Atur ulang data tersimpan $name? Ini menghapus pengaturan, login, dan cookie yang tersimpan. Daftar, riwayat, dan unduhanmu tidak disentuh.';
  }

  @override
  String get removeRepository2 => 'Copot repositori?';

  @override
  String get removeThisRepositoryAndItsSources =>
      'Copot repositori ini dan sumbernya?';

  @override
  String get removed => 'Dicopot';

  @override
  String get alreadyUpToDate => 'Sudah terbaru';

  @override
  String get removeRepo2 => 'Copot repo';

  @override
  String get noInstallableSourcesFoundInThisRepo =>
      'Tidak ditemukan sumber yang bisa dipasang di repo ini.';

  @override
  String get thisRemovesTheSourceFromYourInstalledList =>
      'Ini mencopot sumber dari daftar terpasangmu.';

  @override
  String get addCSRepo => 'Tambah repo CS';

  @override
  String get cloudstreamIsnTAvailableOnThisDevice =>
      'CloudStream tidak tersedia di perangkat ini.';

  @override
  String get checkUpdates => 'Periksa pembaruan';

  @override
  String get pasteACloudStreamRepositoryURL =>
      'Tempel URL repositori CloudStream.';

  @override
  String get reTest => 'Uji lagi';

  @override
  String get noEnabledSourcesToTest => 'Tidak ada sumber aktif untuk diuji.';

  @override
  String get notSearched => 'Belum dicari';

  @override
  String get thisSourceHasNoSettings => 'Sumber ini tidak punya pengaturan';

  @override
  String get resetToDefaults => 'Atur ke bawaan';

  @override
  String get providerSettings => 'Pengaturan penyedia';

  @override
  String get openThisSourceSOwnSettingsEGServerLanguage =>
      'Buka pengaturan milik sumber ini (mis. server, bahasa)';

  @override
  String get theProviderWillBeRemovedFromYourInstalledSources =>
      'Penyedia akan dicopot dari sumber terpasangmu.';

  @override
  String get addMihonRepo => 'Tambah repo Mihon';

  @override
  String get addTsundokuRepo => 'Tambah repo Tsundoku';

  @override
  String get addIReaderRepo => 'Tambah repo IReader';

  @override
  String get noTsundokuReposAddedYetNTapAddTsundokuRepoToAddOne =>
      'Belum ada repo Tsundoku.\\nKetuk \"Tambah repo Tsundoku\" untuk menambah.';

  @override
  String get noIReaderReposAddedYetNTapAddIReaderRepoToAddOne =>
      'Belum ada repo IReader.\\nKetuk \"Tambah repo IReader\" untuk menambah.';

  @override
  String get noMihonReposAddedYetNTapAddMihonRepoToAddOne =>
      'Belum ada repo Mihon ditambahkan.\\nKetuk \"Tambah repo Mihon\" untuk menambahnya.';

  @override
  String get n1Update => '1 pembaruan';

  @override
  String get noExtensionsFoundInThisRepo =>
      'Tidak ditemukan ekstensi di repo ini.';

  @override
  String get thisRemovesTheExtensionFromYourInstalledSources =>
      'Ini mencopot ekstensi dari sumber terpasangmu.';

  @override
  String get noMihonSourcesInstalled => 'Belum ada sumber Mihon terpasang.';

  @override
  String get noTsundokuSourcesInstalled =>
      'Belum ada sumber Tsundoku terpasang.';

  @override
  String get noIReaderSourcesInstalled => 'Belum ada sumber IReader terpasang.';

  @override
  String get noAniyomiReposAddedYetNTapAddAniyomiRepoToAddOne =>
      'Belum ada repo Aniyomi ditambahkan.\\nKetuk \"Tambah repo Aniyomi\" untuk menambahnya.';

  @override
  String get clearAll => 'Bersihkan semua';

  @override
  String get undo => 'Undo';

  @override
  String get notificationDeleted => 'Notification deleted';

  @override
  String get notificationsCleared => 'Notifications cleared';

  @override
  String get clearAllNotificationsQuestion => 'Clear all notifications?';

  @override
  String get clearAllNotificationsMessage =>
      'This removes every notification from this list for good. The shows you subscribed to stay.';

  @override
  String installSourceForAlerts(String source) {
    return 'Install $source to get alerts';
  }

  @override
  String get installShowSourceForAlerts =>
      'Install this show\'s source to get alerts';

  @override
  String get nothingWatchedYet => 'Belum ada yang ditonton';

  @override
  String get nothingReadYet => 'Belum ada yang dibaca';

  @override
  String get checkingForNewEpisodes => 'Memeriksa episode baru…';

  @override
  String get checkNow => 'Periksa sekarang';

  @override
  String get turnOff => 'Matikan';

  @override
  String get joinBetaUpdates => 'Gabung pembaruan beta?';

  @override
  String get joinBeta => 'Gabung beta';

  @override
  String get whatSNew => 'Apa yang baru';

  @override
  String get categories => 'Kategori';

  @override
  String get moviesSeries2 => 'Film/Series';

  @override
  String get longPressASourceToPinItToTheTop =>
      'Tekan lama sumber untuk menyematkannya di atas';

  @override
  String get searchSources => 'Cari sumber';

  @override
  String get justLook => 'Sekadar lihat';

  @override
  String get moveProgressHere => 'Pindahkan progres ke sini';

  @override
  String get newAniListList => 'Daftar AniList baru';

  @override
  String get rewatchingFavourites => 'Menonton Ulang, Favorit, …';

  @override
  String get anilistCustomLists => 'Daftar kustom AniList';

  @override
  String get savedToYourAniListAccount => 'Disimpan ke akun AniList-mu';

  @override
  String get newList => 'Daftar baru';

  @override
  String get createsItOnAniList => 'Membuatnya di AniList';

  @override
  String get yourTrackersDisagree => 'Pelacakmu tidak cocok';

  @override
  String get applyingSetsThemAllToTheNumberBelow =>
      'Menerapkan akan mengubah semuanya ke angka di bawah.';

  @override
  String get wrongTitleChangeMatch => 'Judul salah? Ubah pencocokan';

  @override
  String get searchTheCorrectTitle => 'Cari judul yang tepat…';

  @override
  String get noMatchesFound => 'Tidak ada yang cocok';

  @override
  String get removeFromMyList => 'Buang dari My List';

  @override
  String get details => 'Detail';

  @override
  String get noDescriptionAvailable => 'Deskripsi tidak tersedia.';

  @override
  String get playWith => 'Putar dengan…';

  @override
  String get playMirror => 'Putar cermin';

  @override
  String get chooseLinkFirst => 'Choose link before playing';

  @override
  String get chooseLinkFirstSubtitle =>
      'Show the link list every time you play an episode';

  @override
  String get chooseTheSourceBeforeItStarts => 'Pilih sumber sebelum mulai';

  @override
  String get reloadLinks => 'Muat ulang tautan';

  @override
  String get fetchFreshStreamsIfPlaybackKeepsFailing =>
      'Ambil streaming baru jika pemutaran terus gagal';

  @override
  String get alsoUpdatesYourConnectedTrackers =>
      'Sekaligus memperbarui pelacak yang terhubung';

  @override
  String get markThisAndAllAboveAsWatched =>
      'Tandai ini dan semua di atasnya sudah ditonton';

  @override
  String get playThisEpisodeWith => 'Putar episode ini dengan';

  @override
  String get builtInPlayer => 'Pemutar bawaan';

  @override
  String get mpvPlayer => 'mpv';

  @override
  String get otherApps => 'Aplikasi lain';

  @override
  String get seeAll2 => 'Lihat Semua';

  @override
  String get webView => 'WebView';

  @override
  String get openInBrowser => 'Buka di browser';

  @override
  String get markAsRead => 'Tandai sudah dibaca';

  @override
  String get copyLink => 'Salin tautan';

  @override
  String get removeTracking => 'Hentikan pelacakan';

  @override
  String get noTrackersConnectedNConnectOneInSettingsConnections =>
      'Belum ada pelacak terhubung.\\nHubungkan di Pengaturan → Koneksi.';

  @override
  String get syncAllAtOnce => 'Sinkronkan sekaligus';

  @override
  String get addTracking => 'Tambahkan pelacakan';

  @override
  String get addToYourList => 'Tambahkan ke daftarmu';

  @override
  String get removeFromList => 'Buang dari daftar';

  @override
  String get customLists => 'Daftar kustom';

  @override
  String get addToSeries => 'Add to series';

  @override
  String get noSeries => 'No series';

  @override
  String get newSeries => 'New series';

  @override
  String get deleteSeries => 'Delete series';

  @override
  String get deleteSeriesConfirm =>
      'Delete this series? Your titles stay on My List.';

  @override
  String get notInAny => 'Tidak ada';

  @override
  String get status2 => 'STATUS';

  @override
  String get applyChanges => 'Terapkan perubahan';

  @override
  String get navigationBar => 'Bilah navigasi';

  @override
  String get navigationBarSubtitle => 'Tab mana yang tampil, dan urutannya';

  @override
  String get navDockBehavior => 'Dock behavior';

  @override
  String get keepDockExpanded => 'Keep dock expanded';

  @override
  String get keepDockExpandedSubtitle =>
      'Keep the labels visible while scrolling';

  @override
  String connectedCount(int count) {
    return '$count terhubung';
  }

  @override
  String get syncLibraryAlreadySynced =>
      'Pustakamu sudah tersinkron ke akun ini.';

  @override
  String syncLibraryPushed(int history, int list) {
    return '$history riwayat + $list item daftar disinkronkan ke akunmu.';
  }

  @override
  String navTabsOnBar(int count, int max) {
    return 'Di bilah · $count/$max';
  }

  @override
  String episodeAirsIn(int episode, String when) {
    return 'Ep $episode · dalam $when';
  }

  @override
  String get duration => 'Durasi';

  @override
  String get score => 'Skor';

  @override
  String get popularity => 'Populeritas';

  @override
  String get favourites => 'Favourites';

  @override
  String get sourceMaterial => 'Materi asal';

  @override
  String get country => 'Negara';

  @override
  String get aired => 'Tayang pada';

  @override
  String get nativeTitle => 'Judul asli';

  @override
  String get alsoKnownAs => 'Dikenal juga sebagai';

  @override
  String get tags => 'Tag';

  @override
  String showSpoilerTags(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Tampilkan # tag spoiler',
      one: 'Tampilkan # tag spoiler',
    );
    return '$_temp0';
  }

  @override
  String get navTabsSwitcher => 'Pemilih mode';

  @override
  String get navTabsSwitcherWhy => 'Mengambil slot tengah';

  @override
  String get navTabsOpensOn => 'Dibuka saat aplikasi dijalankan';

  @override
  String get navTabsNotShown => 'Tidak ditampilkan';

  @override
  String get navTabsEveryTabOnBar => 'Semua tab ada di bilah.';

  @override
  String get searchMovesToHomeInZMode =>
      'Pencarian pindah ke atas Beranda di Z Mode.';

  @override
  String navTabsHelp(int minTabs, int maxTabs) {
    return 'Seret untuk mengurutkan. $minTabs–$maxTabs tab muat di bilah, dengan pemilih mode mengambil slot tengah.\n\nProfil disematkan karena itu satu-satunya jalan ke Pengaturan — menyembunyikannya akan membuat tidak ada jalan kembali ke layar ini. Jadwal hanya muncul di mode Streaming; tidak ada tayangan yang bisa ditampilkan saat kamu membaca.';
  }

  @override
  String get navTabsStreamingOnly => 'khusus Streaming';

  @override
  String get navTabsRemove => 'Hapus';

  @override
  String navTabsKeepMinTabs(int min) {
    return 'Sisakan minimal $min tab';
  }

  @override
  String get navTabsAdd => 'Tambah';

  @override
  String get navTabsBarFull => 'Bilah sudah penuh';

  @override
  String filterShowResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Tampilkan # hasil',
      one: 'Tampilkan # hasil',
    );
    return '$_temp0';
  }

  @override
  String addedCloudStreamSourcesCount(int count) {
    return 'Ditambahkan — $count sumber CloudStream tersedia';
  }

  @override
  String failedToAddRepository(String error) {
    return 'Gagal menambahkan repositori: $error';
  }

  @override
  String get repositoryUrlLabel => 'URL repositori';

  @override
  String noResultsFor(String query) {
    return 'Tidak ada hasil untuk \"$query\"';
  }

  @override
  String get yourSavedTitles => 'Judul yang kamu simpan';

  @override
  String myListPlusTrackers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'pelacak',
      one: 'pelacak',
    );
    return 'My List + $count $_temp0';
  }

  @override
  String get sort => 'Urutkan';

  @override
  String get shuffle => 'Acak';

  @override
  String get giveItAName => 'Beri nama';

  @override
  String get youAlreadyHaveThatOne => 'Kamu sudah punya yang itu';

  @override
  String get thatNameIsTaken => 'Nama itu sudah dipakai';

  @override
  String get notConnected => 'Tidak terhubung';

  @override
  String connectedWithViewer(String name) {
    return 'Terhubung · $name';
  }

  @override
  String get allTypes => 'Semua tipe';

  @override
  String get nothingHereInThisFilter => 'Tidak ada apa-apa di filter ini';

  @override
  String get noMangaHereInThisFilter => 'Tidak ada manga di filter ini';

  @override
  String get noNovelsHereInThisFilter => 'Tidak ada novel di filter ini';

  @override
  String get mangaYouAddAppearHere =>
      'Manga yang kamu tambahkan akan muncul di sini';

  @override
  String get novelsYouAddAppearHere =>
      'Novel yang kamu tambahkan akan muncul di sini';

  @override
  String get relations => 'Relasi';

  @override
  String get overview => 'Overview';

  @override
  String get director => 'Director';

  @override
  String get writer => 'Writer';

  @override
  String get characters => 'Karakter';

  @override
  String get noCastInformation => 'Tidak ada informasi pemain';

  @override
  String get noRelatedTitles => 'Tidak ada judul terkait';

  @override
  String get markedAsWatched => 'Ditandai sudah ditonton';

  @override
  String get markedUnwatched => 'Ditandai belum ditonton';

  @override
  String markedEpisodesAsWatched(int count) {
    return '$count episode ditandai sudah ditonton';
  }

  @override
  String get openInBrowserSubtitle => 'Baca bab ini di situs milik sumber';

  @override
  String get readingSettings => 'Pengaturan baca';

  @override
  String get markedAsRead => 'Ditandai sudah dibaca';

  @override
  String get markedUnread => 'Ditandai belum dibaca';

  @override
  String markedChaptersAsRead(int count) {
    return '$count bab ditandai sudah dibaca';
  }

  @override
  String downloadChaptersQuestion(int count) {
    return 'Unduh $count bab?';
  }

  @override
  String get cachedSourceJsFiles => 'File .js sumber yang tersimpan';

  @override
  String disconnectTrackerQuestion(String name) {
    return 'Putuskan $name?';
  }

  @override
  String trackerDisconnectBody(String name) {
    return 'Sinkron otomatis akan berhenti. Akun $name-mu tidak berubah — kamu bisa menghubungkan kembali kapan saja.';
  }

  @override
  String connectedAs(String name) {
    return 'Terhubung sebagai $name';
  }

  @override
  String trackerConnectionCanceled(String name) {
    return 'Koneksi $name dibatalkan';
  }

  @override
  String connectTracker(String name) {
    return 'Hubungkan $name';
  }

  @override
  String get connectingEllipsis => 'Menghubungkan…';

  @override
  String updateTrackerAsYouWatch(String name) {
    return 'Perbarui $name saat kamu menonton';
  }

  @override
  String findingTitle(String title) {
    return 'Mencari \"$title\"…';
  }

  @override
  String titleIsntOnThisSource(String title) {
    return '\"$title\" tidak ada di sumber ini';
  }

  @override
  String couldntOpenTitle(String title) {
    return 'Tidak bisa membuka \"$title\"';
  }

  @override
  String get noWebPageForThisSource => 'Tidak ada halaman web untuk sumber ini';

  @override
  String get couldNotOpenSourceSite => 'Tidak bisa membuka situs sumber';

  @override
  String notificationsOffFor(String title) {
    return 'Notifikasi mati untuk \"$title\"';
  }

  @override
  String youllBeNotifiedOfNewEpisodesFor(String title) {
    return 'Kamu akan diberi tahu soal episode baru dari \"$title\"';
  }

  @override
  String youllBeNotifiedOfNewChaptersFor(String title) {
    return 'Kamu akan diberi tahu soal bab baru dari \"$title\"';
  }

  @override
  String get external => 'Eksternal';

  @override
  String episodeLabel(int number) {
    return 'Episode $number';
  }

  @override
  String downloadSeasonEpisode(int season, int episode) {
    return 'Unduh S$season:E$episode';
  }

  @override
  String downloadEpisodeLabel(int episode) {
    return 'Unduh E$episode';
  }

  @override
  String get continueLabel => 'Lanjutkan';

  @override
  String continueEpisode(int episode) {
    return 'Lanjutkan E$episode';
  }

  @override
  String get noEpisodesToDownload => 'Tidak ada episode untuk diunduh';

  @override
  String get addedToDownloads => 'Ditambahkan ke unduhan';

  @override
  String downloadingNEpisodes(int count) {
    return 'Mengunduh $count episode';
  }

  @override
  String get addToMyList => 'Tambahkan ke My List';

  @override
  String get notifyOnNewChapters => 'Beri tahu untuk bab baru';

  @override
  String get notifyOnNewEpisodes => 'Beri tahu untuk episode baru';

  @override
  String get allowNotificationsForAlerts =>
      'Allow notifications in Android settings to receive alerts.';

  @override
  String get syncStatusScoreProgress => 'Sinkronkan status, skor & progres';

  @override
  String seasonCount(int count) {
    return '$count Musim';
  }

  @override
  String episodeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Episode',
      one: '1 Episode',
    );
    return '$_temp0';
  }

  @override
  String chapterCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Bab',
      one: '1 Bab',
    );
    return '$_temp0';
  }

  @override
  String get thisSourceNeedsSpecialHeadersUsingBuiltIn =>
      'Sumber ini butuh header khusus yang tidak bisa dikirim pemutar eksternal-mu — memakai pemutar bawaan.';

  @override
  String timerMinutes(int count) {
    return '$count menit';
  }

  @override
  String couldNotLoadSubtitle(String error) {
    return 'Tidak bisa memuat subtitle: $error';
  }

  @override
  String get speed => 'Kecepatan';

  @override
  String get styledSubtitlesLibassSubtitle =>
      'Gaya .ass asli — tanda, karaoke. Buka ulang episode untuk menerapkan.';

  @override
  String couldntDownloadFile(String file) {
    return 'Tidak bisa mengunduh $file';
  }

  @override
  String get audioNormalizationSubtitle =>
      'Meratakan volume — percepat dialog pelan, redam adegan keras';

  @override
  String get playbackSpeed => 'Kecepatan Pemutaran';

  @override
  String get quality => 'Kualitas';

  @override
  String get sources => 'Sumber';

  @override
  String get normalSpeed => 'Normal';

  @override
  String get subtitles => 'Subtitle';

  @override
  String preferredLanguageColon(String name) {
    return 'Bahasa pilihan: $name';
  }

  @override
  String nextCount(int count) {
    return 'Berikutnya $count';
  }

  @override
  String allCount(int count) {
    return 'Semua $count';
  }

  @override
  String notSavedCount(int count) {
    return '$count tidak tersimpan';
  }

  @override
  String get airsIn => 'tayang dalam ';

  @override
  String get selectAll => 'Pilih semua';

  @override
  String get best => 'Terbaik';

  @override
  String get direct => 'Langsung';

  @override
  String get hls => 'HLS';

  @override
  String serverWithHost(int number, String host) {
    return 'Server $number · $host';
  }

  @override
  String serverNumber(int number) {
    return 'Server $number';
  }

  @override
  String downloadCountEpisodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Unduh $count episode',
      one: 'Unduh 1 episode',
    );
    return '$_temp0';
  }

  @override
  String downloadSizeEstimate(String perEpisode, String total) {
    return '$perEpisode / episode · $total total';
  }

  @override
  String get storageLowTitle => 'Not enough space?';

  @override
  String storageLowBody(String need, String free) {
    return 'This needs about $need but only $free is free. Download anyway?';
  }

  @override
  String get downloadAnyway => 'Download anyway';

  @override
  String get chapterOneAtATimeWarning =>
      'Ini berjalan satu bab sekaligus dan bisa memakan waktu lama. Kamu bisa menghentikannya dari Unduhan.';

  @override
  String queuedChapters(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bab',
      one: '1 bab',
    );
    return '$_temp0 dalam antrean';
  }

  @override
  String seasonNumber(int number) {
    return 'Musim $number';
  }

  @override
  String get listView => 'Tampilan daftar';

  @override
  String get gridView => 'Tampilan kisi';

  @override
  String get refreshingChapters => 'Memuat ulang bab…';

  @override
  String get refreshingEpisodes => 'Memuat ulang episode…';

  @override
  String chapterLabel(int number) {
    return 'Bab $number';
  }

  @override
  String get continueBadge => 'LANJUT';

  @override
  String get fillerBadge => 'FILLER';

  @override
  String get downloadUnsupported => 'Unduhan tidak didukung';

  @override
  String get retryDownload => 'Coba lagi unduhnya';

  @override
  String get downloadEpisode => 'Unduh episode';

  @override
  String get pauseDownload => 'Jeda unduhan';

  @override
  String fromEpisode(int episode) {
    return 'Dari E$episode';
  }

  @override
  String episodeWithTitle(int number, String title) {
    return 'E$number  ·  $title';
  }

  @override
  String episodeNumberShort(int number) {
    return 'E$number';
  }

  @override
  String episodeRange(int first, int last) {
    return 'E$first – E$last';
  }

  @override
  String episodeSemanticWithTitle(int number, String title) {
    return 'Episode $number, $title';
  }

  @override
  String searchColon(String query) {
    return 'Cari: $query';
  }

  @override
  String decoderColon(String label) {
    return 'Decoder · $label';
  }

  @override
  String get megaSkipDuration => 'Durasi MegaSkip';

  @override
  String get settingsTooltip => 'Pengaturan';

  @override
  String episodeCountWithRange(int count, String range) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count episode',
      one: '1 episode',
    );
    return '$_temp0 · $range';
  }

  @override
  String get sourceTimedOut => 'Waktu habis';

  @override
  String get blockedByTheSite => 'Diblokir situs';

  @override
  String get sourceCouldntBeReached => 'Tidak bisa dicapai';

  @override
  String get thatSourceCouldNotBeReached => 'Sumber itu tidak bisa dicapai';

  @override
  String get noSourceCouldBeReached => 'Tidak ada sumber yang bisa dicapai';

  @override
  String andNMore(int count) {
    return 'dan $count lainnya';
  }

  @override
  String get tryClearingYourFiltersOrSearchDifferentTitle =>
      'Coba bersihkan filtermu atau cari judul lain.';

  @override
  String noModeSourcesYet(String mode) {
    return 'Belum ada sumber $mode';
  }

  @override
  String get browseRepositories => 'Jelajahi repositori';

  @override
  String filteredSource(String source) {
    return 'Difilter · $source';
  }

  @override
  String get turnAllOn => 'Nyalakan semua';

  @override
  String get sortUpper => 'URUT';

  @override
  String get typeUpper => 'TIPE';

  @override
  String get audioUpper => 'AUDIO';

  @override
  String get genreUpper => 'GENRE';

  @override
  String get searchGroupMyLibrary => 'Pustaka saya';

  @override
  String get searchGroupOffline => 'Offline';

  @override
  String get genreMatchAny => 'Salah satu';

  @override
  String get genreMatchAll => 'Semuanya';

  @override
  String get filterPresets => 'Preset';

  @override
  String get saveFilterPreset => 'Simpan preset';

  @override
  String get presetName => 'Nama preset';

  @override
  String get movieLabel => 'Film';

  @override
  String get speakTheTitle => 'Ucapkan judulnya';

  @override
  String get signedIn => 'Sudah masuk';

  @override
  String get syncYourListNav => 'Sinkronkan daftarmu';

  @override
  String get sourceNavLabel => 'SUMBER';

  @override
  String get activeSourceHint => 'saat ini';

  @override
  String clearKindHistoryTitle(String kind) {
    return 'Bersihkan riwayat $kind?';
  }

  @override
  String clearKindHistoryBody(String noun, String kind) {
    return 'Ini menghapus setiap $noun dari riwayat $kind-mu. Riwayat, daftar, dan unduhanmu yang lain tidak disentuh.';
  }

  @override
  String get showsYouWatchWillAppearHere =>
      'Serial yang kamu tonton akan muncul di sini agar kamu bisa melanjutkan dari tempat berhenti.';

  @override
  String get mangaYouReadWillAppearHere =>
      'Manga yang kamu baca akan muncul di sini agar kamu bisa melanjutkan dari tempat berhenti.';

  @override
  String get novelsYouReadWillAppearHere =>
      'Novel yang kamu baca akan muncul di sini agar kamu bisa melanjutkan dari tempat berhenti.';

  @override
  String episodeWatchedPct(int number, int percent) {
    return 'Episode $number · $percent% ditonton';
  }

  @override
  String percentWatched(int percent) {
    return '$percent% ditonton';
  }

  @override
  String addSourceFromProvidersHint(String content) {
    return 'Tambahkan sumber dari Penyedia dan $content-mu akan muncul di sini.';
  }

  @override
  String continueDotEpisode(int episode) {
    return 'Lanjutkan · E$episode';
  }

  @override
  String sourceNameItemCount(String name, int count) {
    return '$name  ·  $count';
  }

  @override
  String sourceCountBadge(String sourceName, int count) {
    return '$sourceName $count';
  }

  @override
  String get logOutQuestion => 'Keluar?';

  @override
  String get contentShows => 'series';

  @override
  String get contentManga => 'manga';

  @override
  String get contentNovels => 'novel';

  @override
  String get historyKindWatch => 'tonton';

  @override
  String get historyKindManga => 'manga';

  @override
  String get historyKindNovel => 'novel';

  @override
  String get historyNounShow => 'series';

  @override
  String get historyNounMangaItem => 'manga';

  @override
  String get historyNounNovelItem => 'novel';

  @override
  String get qualityAndAudio => 'Kualitas & audio';

  @override
  String get sectionPlayer => 'Pemutar';

  @override
  String get sectionGestures => 'Gesture';

  @override
  String get sectionCache => 'Cache';

  @override
  String get gestures => 'Gesture';

  @override
  String get cache => 'Cache';

  @override
  String get social => 'Sosial';

  @override
  String get appSection => 'Aplikasi';

  @override
  String get team => 'Tim';

  @override
  String get communityContributors => 'Kontributor Komunitas';

  @override
  String get accentColour => 'Warna aksen';

  @override
  String get display => 'Layar';

  @override
  String get appIcon => 'Ikon aplikasi';

  @override
  String get splashStyle => 'Splash';

  @override
  String get splashStyleBlurb => 'Yang diputar saat aplikasi mulai.';

  @override
  String get currentLocation => 'Lokasi saat ini';

  @override
  String get availableDrives => 'Drive yang tersedia';

  @override
  String get dataSection => 'Data';

  @override
  String get modeLabel => 'Mode';

  @override
  String get tapAZoneToChangeIt => 'Ketuk zona untuk mengubahnya';

  @override
  String get supportTitle => 'Dukungan';

  @override
  String enjoyingApp(String appName) {
    return 'Menikmati $appName?';
  }

  @override
  String donateBlurb(String appName) {
    return '$appName gratis dan tanpa iklan. Kalau ia sudah mendapat tempat di layar berandamu, sedikit tip membuatnya terus berkembang — fitur baru, perbaikan, dan pembaruan lebih cepat. Setiap bantuan sangat berarti. Terima kasih! ♥';
  }

  @override
  String get upiIdCopied => 'ID UPI disalin';

  @override
  String get upiIndia => 'UPI · India';

  @override
  String get askBeforeJumpingSubtitle =>
      'Membuka sesuatu yang bukan tempat kamu berhenti menawarkan untuk melihat tanpa menggeser progresmu';

  @override
  String get autoTrackSubtitle =>
      'Perbarui AniList, MyAnimeList dan Simkl saat kamu menonton. Mati pun kamu tetap bisa melacak judul secara manual';

  @override
  String get closeConfirmationAsk => 'Tanya sebelum meninggalkan pemutar';

  @override
  String get closeConfirmationDirect => 'Langsung keluar';

  @override
  String get closeConfirmationDoubleBack =>
      'Tekan kembali dua kali untuk keluar';

  @override
  String get autoSkipFillerSubtitle =>
      'Lompat melewati filler saat ke episode berikutnya (anime saja)';

  @override
  String get playTrailersInHDSubtitle =>
      'Sampai 1080p bila tersedia — kembali ke standar jika tidak. Memakai data lebih';

  @override
  String get nativeTvPlayerSubtitle =>
      'Disarankan. Matikan hanya kalau lebih suka pemutar lama';

  @override
  String get softwareAudioSubtitle =>
      'Nyalakan hanya kalau audio Dolby/DTS tidak bersuara — mungkin tidak stabil di sebagian TV';

  @override
  String get playerInfoOff => 'Tidak aktif';

  @override
  String playerInfoFieldsCount(int count) {
    return '$count kolom (tombol ⓘ)';
  }

  @override
  String downloadingPercent(int percent) {
    return 'Mengunduh… $percent%';
  }

  @override
  String get tapToDownloadShaders => 'Ketuk untuk mengunduh shader (~0,8 MB)';

  @override
  String get noOtherVideoAppsFound =>
      'Tidak ditemukan aplikasi video lain. Pasang MX Player, VLC, mpv, Just Player atau Next Player.';

  @override
  String get externalApp => 'Aplikasi eksternal';

  @override
  String get noSubsResumeSuffix => ' ·  tanpa subtitle/lanjutkan';

  @override
  String get pickWhatShowsOverVideo =>
      'Pilih yang ditampilkan di atas video (muncul bersama kontrol). Seperti \"Stats for nerds\" di YouTube.';

  @override
  String get styledSubtitlesLibassSubtitlePlayback =>
      'Gaya .ass asli — font, posisi, karaoke, tanda. Terbaik untuk anime. Berlaku mulai episode berikutnya.';

  @override
  String get subtitleStyleSubtitle =>
      'Font, warna, garis luar, opasitas, ukuran, posisi — dengan pratinjau langsung';

  @override
  String get keySavedOnlineSearchEnabled =>
      'Kunci disimpan — pencarian online aktif';

  @override
  String get incognitoModeBlurb =>
      'Selama aktif, pencarian, riwayat tontonan, scrobbling pelacak, dan Rich Presence Discord dijeda — tidak ada yang terekam sampai kamu matikan.';

  @override
  String get enableNsfwSourcesBody =>
      'Ini menampilkan sumber bertanda 18+ di daftar dan pemilih sumber. Nyalakan hanya bila kamu ingin konten dewasa.';

  @override
  String get showNsfwAniyomiSourcesBody =>
      'Ini menampilkan ekstensi Aniyomi bertanda 18+ di daftar dan pemilih sumber. Nyalakan hanya bila kamu ingin konten dewasa.';

  @override
  String get sourcesMarked18Hidden =>
      'Sumber bertanda 18+ tetap tersembunyi dari daftar dan pemilih sumber kecuali ini diaktifkan.';

  @override
  String get syncProgressAsYouWatch => 'Sinkronkan progres saat kamu menonton';

  @override
  String get connectionsBlurb =>
      'Sinkronkan progres tontonan dan status daftar ke akunmu. Anime tersinkron ke ketiganya; film dan series tersinkron ke Simkl.';

  @override
  String get connectDiscord => 'Hubungkan Discord';

  @override
  String get signInSoYourStatusCanShow =>
      'Masuk agar statusmu bisa tampil di profilmu';

  @override
  String get disconnectDiscordBody =>
      'Rich Presence berhenti dan tokenmu dihapus dari perangkat ini. Akun Discord-mu tidak berubah — kamu bisa menghubungkan kembali kapan saja.';

  @override
  String get discordPresenceBlurb =>
      'Menampilkan \"Menonton <title> • Episode N\" (dan yang sedang kamu jelajahi) di profil Discord selama aplikasi terbuka. Memakai login Discord-mu, disimpan hanya di perangkat ini. Bisa dimatikan kapan saja.';

  @override
  String get github => 'GitHub';

  @override
  String get telegram => 'Telegram';

  @override
  String get accentColourBlurb =>
      'Warna sorotan yang dipakai di tombol, chip, progres, dan item terpilih.';

  @override
  String get appIconBlurb =>
      'Ikon di layar berandamu. Hutatsu menutup diri saat kamu mengubahnya — Android harus mengganti entri launcher.';

  @override
  String useTheIcon(String label) {
    return 'Pakai ikon $label?';
  }

  @override
  String get useTheIconBody =>
      'Hutatsu akan menutup diri supaya Android bisa menerapkan ikon baru. Buka lagi dari layar berandamu setelahnya.\n\nKalau Hutatsu ada di folder atau dock, kamu mungkin perlu menambahkannya lagi.';

  @override
  String get animRise => 'Naik';

  @override
  String get animRiseDesc => 'Naik dan memudar masuk';

  @override
  String get animFade => 'Fade';

  @override
  String get animFadeDesc => 'Memudar masuk, tanpa gerak';

  @override
  String get animZoom => 'Zoom';

  @override
  String get animZoomDesc => 'Membesar saat muncul';

  @override
  String get usedInVerticalMode =>
      'Dipakai di mode vertikal, di mana bab adalah satu strip panjang.';

  @override
  String get usedWhenPagesTurn =>
      'Dipakai saat halaman berputar kiri dan kanan. Di mode kanan-ke-kiri, kedua zona halaman bertukar.';

  @override
  String get openPullRequestOnGitHub =>
      'Buka pull request di GitHub dan namamu akan muncul di sini otomatis.';

  @override
  String get onThisDevice => 'Di perangkat ini';

  @override
  String get newDownloadsSaveHere =>
      'Unduhan baru disimpan di sini. Unduhan yang sudah selesai tetap di tempat semula.';

  @override
  String get torrentsOffWifiBlurb =>
      'Tidak aktif = torrent hanya jalan di Wi-Fi (hemat data seluler). Streaming torrent memakai banyak data.';

  @override
  String get everyControlIsOnABar => 'Semua kontrol ada di bilah.';

  @override
  String get nothingHereMoveControl =>
      'Tidak ada apa-apa di sini — pindahkan kontrol ke sini dengan Pindahkan.';

  @override
  String get playerControlsHelp =>
      'Seret untuk mengurutkan di dalam bilah. Gunakan Pindahkan untuk mengirim kontrol ke tempat lain. Kontrol yang disembunyikan tetap tersedia di menu ⋮ Lainnya di dalam pemutar.\n\nKembali, Kunci, dan Pengaturan terkunci di bilah atas, dan judul serial berbagi baris itu — semakin banyak yang kamu taruh di sana, semakin sempit ruang untuk judul.';

  @override
  String topBarFull(String label) {
    return '$label (penuh)';
  }

  @override
  String get apiKeyLabel => 'Kunci API';

  @override
  String secondsShort(int count) {
    return '$count dtk';
  }

  @override
  String get gotIt => 'Mengerti';

  @override
  String signInToAction(String action) {
    return 'Masuk untuk $action';
  }

  @override
  String get cloudBackupFailed =>
      'Cadangan cloud gagal. Pastikan kamu online — kalau terus gagal, penyimpanan cadangan cloud mungkin belum disiapkan.';

  @override
  String restoreFailed(String error) {
    return 'Pemulihan gagal: $error';
  }

  @override
  String get noBackupFilesOnDevice =>
      'Tidak ditemukan file cadangan di perangkat ini. Simpan dulu, atau pakai \"Pulihkan dari cloud\".';

  @override
  String get backupScreenBlurb =>
      'Simpan sumber, daftar, dan pengaturanmu — ke file di perangkatmu atau ke akun Hutatsu-mu. Pemulihan hanya menambahkan kembali; tidak pernah menghapus yang sudah kamu punya.';

  @override
  String get includeInTheBackup => 'Masukkan ke cadangan';

  @override
  String get sourcesAndRepos => 'Sumber & repo';

  @override
  String get installedSourcesAndRepoLinks =>
      'Sumber terpasang dan tautan repo-nya';

  @override
  String get libraryBundle => 'Pustaka';

  @override
  String get myListAndContinueWatching => 'My List dan Lanjutkan Menonton';

  @override
  String get appSettingsBundle => 'Pengaturan aplikasi';

  @override
  String get notificationsBundle => 'Notifications';

  @override
  String get subscribedShowsAndNotifications =>
      'Subscribed shows and your notifications list';

  @override
  String get playerSubtitlesQualityPreferences =>
      'Pemutar, subtitle, kualitas, dan preferensi';

  @override
  String lastCloudBackup(String when) {
    return 'Cadangan cloud terakhir: $when';
  }

  @override
  String get never => 'tidak pernah';

  @override
  String restoredColon(String names) {
    return 'Dipulihkan: $names.';
  }

  @override
  String couldnTReinstall(String failures) {
    return 'Tidak bisa memasang ulang:\n$failures';
  }

  @override
  String onLatestVersion(String versionSuffix) {
    return 'Kamu sudah memakai versi terbaru$versionSuffix.';
  }

  @override
  String get joinBetaUpdatesBody =>
      'Kamu akan mendapat build prarilis lebih awal. Build ini bisa tidak stabil — kalau ada yang bermasalah, matikan saja dan kamu kembali ke stabil pada pembaruan berikutnya. Bisa keluar kapan saja.';

  @override
  String get betaUpdateAvailable => 'Pembaruan beta tersedia';

  @override
  String get updateAvailable => 'Pembaruan tersedia';

  @override
  String get startingInstaller => 'Memulai installer…';

  @override
  String get couldnTOpenInstaller =>
      'Tidak bisa membuka installer. Aktifkan \"Pasang aplikasi tidak dikenal\" untuk Hutatsu di pengaturan sistem, lalu coba lagi.';

  @override
  String get downloadFailedCheckConnection =>
      'Unduhan gagal — cek koneksimu lalu coba lagi.';

  @override
  String get libraryIsntSavedReconnect =>
      'Pustakamu belum tersimpan ke cloud, jadi keluar akan menghapusnya dari perangkat ini. Hubungkan kembali untuk mencadangkan dulu?';

  @override
  String sessionExpiredEnterPassword(String account) {
    return 'Sesimu habis. Masukkan kata sandimu untuk menghubungkan kembali $account dan menyinkronkan pustakamu.';
  }

  @override
  String get yourAccount => 'akunmu';

  @override
  String get reconnecting => 'Menghubungkan kembali…';

  @override
  String get wrongPassword => 'Kata sandi salah';

  @override
  String trackersSynced(String list) {
    return 'Pelacak tersinkron: $list';
  }

  @override
  String signInOnDevice(String device) {
    return 'Masuk di $device?';
  }

  @override
  String get thisTV => 'TV ini';

  @override
  String get announcements => 'Pengumuman';

  @override
  String get subscribedShows => 'Serial langganan';

  @override
  String get noNotificationsYet =>
      'Belum ada notifikasi.\nKetuk lonceng pada sebuah serial untuk diberi tahu saat episode baru keluar.';

  @override
  String get hostBadge => 'HOST';

  @override
  String controlGivenTo(String name) {
    return 'Kendali diberikan ke $name';
  }

  @override
  String get youReTheHost => 'Kamu adalah host';

  @override
  String couldnTCreateParty(String error) {
    return 'Tidak bisa membuat sesi: $error';
  }

  @override
  String get series => 'Series';

  @override
  String get movie => 'Film';

  @override
  String epWithTime(String episode, String time) {
    return 'Ep $episode · $time';
  }

  @override
  String chooseChapterSemantic(String title, String subtitle) {
    return '$title, $subtitle. Pilih bab';
  }

  @override
  String chapterProgress(int current, int total) {
    return 'Bab $current / $total';
  }

  @override
  String chapterNumber(int number) {
    return 'Bab $number';
  }

  @override
  String activeSourceColon(String name) {
    return 'Sumber aktif: $name';
  }

  @override
  String settingsSemantic(String name) {
    return '$name, pengaturan';
  }

  @override
  String get enterTheCodeShownOnTV => 'Masukkan kode yang tampil di TV-mu.';

  @override
  String get codeNotFoundExpired =>
      'Kode itu tidak ditemukan — mungkin sudah kedaluwarsa.';

  @override
  String get alsoSendTrackers =>
      'Kirim juga pelacakmu (AniList, MyAnimeList, Simkl)';

  @override
  String get scrollRowsOrSearch =>
      'Gulir baris di Beranda, atau ketuk Cari di bawah.';

  @override
  String get openTitleAndPlay =>
      'Buka sebuah judul lalu ketuk Putar. Untuk series, pilih episode dulu.';

  @override
  String get switchSourceAtTop =>
      'Ketuk nama sumber di atas lalu pindah ke sumber lain.';

  @override
  String get tapDownloadForOffline =>
      'Di sebuah judul, ketuk Unduh — tonton nanti di Unduhan.';

  @override
  String get faqSourceNotWorkingQ => 'Sumber tidak berfungsi?';

  @override
  String get faqSourceNotWorkingA =>
      'Sumber datang dan pergi. Ganti sumber dari atas, atau cek Pengaturan → Status sumber.';

  @override
  String get faqSubOrDubQ => 'Sub atau Dub?';

  @override
  String get faqSubOrDubA => 'Pakai tombol Sub / Dub di judul anime.';

  @override
  String get faqDownloadsQ => 'Di mana unduhanku?';

  @override
  String get faqDownloadsA =>
      'Pengaturan → Unduhan — tonton luring kapan saja.';

  @override
  String get resetPasswordBody =>
      'Masukkan email akunmu dan kami akan mengirim tautan untuk membuat kata sandi baru.';

  @override
  String get couldnTSignIn => 'Tidak bisa masuk';

  @override
  String get aniyomi => 'Aniyomi';

  @override
  String get mihon => 'Mihon';

  @override
  String get tsundoku => 'Tsundoku';

  @override
  String get ireader => 'IReader';

  @override
  String get lnreader => 'LNReader';

  @override
  String get cloudStream => 'CloudStream';

  @override
  String installedCount(int count) {
    return '$count terpasang';
  }

  @override
  String installedName(String name) {
    return '$name terpasang';
  }

  @override
  String uninstalledName(String name) {
    return '$name dicopot';
  }

  @override
  String removedName(String name) {
    return '$name dicopot';
  }

  @override
  String updatedName(String name) {
    return '$name diperbarui';
  }

  @override
  String installFailed(String error) {
    return 'Pasang gagal: $error';
  }

  @override
  String uninstallFailed(String error) {
    return 'Copot gagal: $error';
  }

  @override
  String removeFailed(String error) {
    return 'Buang gagal: $error';
  }

  @override
  String updateFailed(String error) {
    return 'Perbarui gagal: $error';
  }

  @override
  String checkFailed(String error) {
    return 'Pemeriksaan gagal: $error';
  }

  @override
  String failedToAddRepo(String error) {
    return 'Gagal menambahkan repo: $error';
  }

  @override
  String uninstallNameQuestion(String name) {
    return 'Copot $name?';
  }

  @override
  String removeNameQuestion(String name) {
    return 'Buang $name?';
  }

  @override
  String updateNameToVersion(String name, String version) {
    return '$name, perbarui ke v$version';
  }

  @override
  String updateArrowVersion(String version) {
    return 'Perbarui → v$version';
  }

  @override
  String get repoBaseUrl => 'URL dasar repo';

  @override
  String get repoBaseUrlHint => 'https://.../repo';

  @override
  String get pluginIndexUrl => 'URL indeks plugin';

  @override
  String get pluginIndexUrlHint => 'https://.../plugins.min.json';

  @override
  String get manifestUrl => 'URL manifest';

  @override
  String get manifestUrlHint => 'https://.../index.json';

  @override
  String get repoUrl => 'URL repo';

  @override
  String get repoUrlHint => 'https://.../repo.json';

  @override
  String get repoUrlOrShortcodeHint => 'Repository URL or shortcode';

  @override
  String get customNameOptional => 'Nama kustom (opsional)';

  @override
  String get leaveBlankToUseRepo => 'Biarkan kosong untuk memakai repo';

  @override
  String get alreadyInstalledSourcesStay =>
      'Sumber dari repo ini yang sudah terpasang tetap terpasang. ';

  @override
  String get alreadyInstalledExtensionsStay =>
      'Ekstensi dari repo ini yang sudah terpasang tetap terpasang. ';

  @override
  String updateAllCount(int count) {
    return 'Perbarui semua ($count)';
  }

  @override
  String updatedSourcesCount(int done, String suffix) {
    return '$done sumber diperbarui$suffix';
  }

  @override
  String get slow => 'Lambat';

  @override
  String get noResults => 'Tidak ada hasil';

  @override
  String get timedOut => 'Waktu habis';

  @override
  String get blocked => 'Diblokir';

  @override
  String get notUsable => 'Tidak bisa dipakai';

  @override
  String get openThisSource => 'Buka sumber ini';

  @override
  String nameRemovedFromSearch(String name) {
    return '$name dibuang dari pencarian';
  }

  @override
  String connectLabel(String label) {
    return 'Hubungkan $label';
  }

  @override
  String scanToLogInWith(String label) {
    return 'Pindai untuk masuk dengan\n$label di browser-mu';
  }

  @override
  String get anilist => 'AniList';

  @override
  String get myAnimeList => 'MyAnimeList';

  @override
  String get simkl => 'Simkl';

  @override
  String get code => 'KODE';

  @override
  String get signInToBackUpToCloud => 'mencadangkan ke cloud';

  @override
  String get signInToRestoreFromCloud => 'memulihkan dari cloud';

  @override
  String get signInToUseThis => 'memakai ini';

  @override
  String get enabled => 'aktif';

  @override
  String get disabled => 'tidak aktif';

  @override
  String sourcesCount(int count) {
    return '$count sumber';
  }

  @override
  String removeRepoSemantic(String name) {
    return '$name, copot repo';
  }

  @override
  String repoDisplaySemantic(String name) {
    return '$name, ';
  }

  @override
  String entryInstalledSemantic(String name, String state) {
    return '$name, $state';
  }

  @override
  String repoSourcesCount(String name, int count) {
    return '$name, $count sumber';
  }

  @override
  String repoRefreshSemantic(String name) {
    return '$name, muat ulang';
  }

  @override
  String repoUpdateAllSemantic(String name, int count) {
    return '$name, perbarui semua ($count)';
  }

  @override
  String repoRemoveSemantic(String name) {
    return '$name, copot';
  }

  @override
  String sourceUpdateSemantic(String name) {
    return '$name, perbarui';
  }

  @override
  String sourceUninstallSemantic(String name) {
    return '$name, copot';
  }

  @override
  String sourceInstallSemantic(String name) {
    return '$name, pasang';
  }

  @override
  String sourceSettingsSemantic(String name) {
    return '$name, pengaturan';
  }

  @override
  String sourceRemoveSemantic(String name) {
    return '$name, buang';
  }

  @override
  String sourceEnabledSemantic(String name, String state) {
    return '$name, $state';
  }

  @override
  String titleInstalledCount(String title, int count) {
    return '$title, $count terpasang';
  }

  @override
  String titleCheckUpdatesSemantic(String title) {
    return '$title, periksa pembaruan';
  }

  @override
  String titleRemoveRepoSemantic(String title) {
    return '$title, copot repo';
  }

  @override
  String titleApplyUpdatesSemantic(String title, String what) {
    return '$title, terapkan $what';
  }

  @override
  String get oneUpdate => '1 pembaruan';

  @override
  String nUpdates(int count) {
    return '$count pembaruan';
  }

  @override
  String percentRead(int percent) {
    return '$percent% dibaca';
  }

  @override
  String get couldntLoadDownloadOptions => 'Tidak bisa memuat opsi unduhan';

  @override
  String selectedEpisodesOfTotal(int selected, int total) {
    return '$selected dari $total episode';
  }

  @override
  String episodeSemantic(int number) {
    return 'Episode $number';
  }

  @override
  String get textColour => 'Warna teks';

  @override
  String get textOpacity => 'Opasitas teks';

  @override
  String get outlineStyle => 'Gaya garis luar';

  @override
  String get ownStylingKept =>
      'Subtitle dengan gaya sendiri tetap memakai gayanya selama subtitle bergaya aktif';

  @override
  String get outlineColour => 'Warna garis luar';

  @override
  String get outlineWidth => 'Lebar garis luar';

  @override
  String get positionTop => 'Atas';

  @override
  String get positionBottom => 'Bawah';

  @override
  String get subtitleSize => 'Ukuran';

  @override
  String get colourWhite => 'Putih';

  @override
  String get colourYellow => 'Kuning';

  @override
  String get colourGreen => 'Hijau';

  @override
  String get colourRed => 'Merah';

  @override
  String get colourBlack => 'Hitam';

  @override
  String get tapToDownloadFont => 'Ketuk untuk mengunduh';

  @override
  String get subtitleOutlineNone => 'Tidak ada';

  @override
  String get subtitleOutlineSoft => 'Bayangan lembut';

  @override
  String get subtitleOutlineOutline => 'Garis luar';

  @override
  String get subtitleOutlineBold => 'Garis luar tebal';

  @override
  String get subtitleOutlineShadow => 'Bayangan jatuh';

  @override
  String get subtitleOutlineGlow => 'Cahaya';

  @override
  String noSubtitlesFoundFor(String query) {
    return 'Tidak ditemukan subtitle untuk \"$query\".';
  }

  @override
  String searchFailedWithError(String error) {
    return 'Pencarian gagal: $error';
  }

  @override
  String downloadFailedWithError(String error) {
    return 'Unduhan gagal: $error';
  }

  @override
  String decreaseDelay(String label) {
    return 'Kurangi $label';
  }

  @override
  String increaseDelay(String label) {
    return 'Tambah $label';
  }

  @override
  String alignedDelay(String offset) {
    return 'Selaras $offset';
  }

  @override
  String get subtitleSyncVoiceCaptured =>
      'Suara tertangkap ✓ — putar sampai subtitle muncul, lalu ketuk Subtitle terlihat. (Kamu bisa menutup sheet ini sambil menunggu.)';

  @override
  String get subtitleSyncTextCaptured =>
      'Subtitle tertangkap ✓ — sekarang ketuk Suara terdengar saat kamu mendengar kalimatnya.';

  @override
  String get subtitleSyncHint =>
      'Sinkron otomatis: ketuk saat kamu MENDENGAR sebuah kalimat, lalu saat SUBTITLE-nya muncul.';

  @override
  String get voiceHeard => 'Suara terdengar';

  @override
  String get subtitleSeen => 'Subtitle terlihat';

  @override
  String get contrast => 'Kontras';

  @override
  String get saturation => 'Saturasi';

  @override
  String get gamma => 'Gamma';

  @override
  String get hue => 'Rona';

  @override
  String get drm => 'DRM';

  @override
  String get sourceFallback => 'Sumber';

  @override
  String get expandAll => 'Bentangkan semua';

  @override
  String downloadedSummary(int count, String size) {
    return '$count terunduh · $size';
  }

  @override
  String ofTotalDownloaded(int done, int total) {
    return '$done dari $total';
  }

  @override
  String episodesDownloadedOfTotal(int done, int total) {
    return '$done dari $total terunduh';
  }

  @override
  String removeAllEpisodesOfShow(int count, String title) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count episode',
      one: '1 episode',
    );
    return 'Hapus semua $_temp0 dari \"$title\" di perangkat ini?';
  }

  @override
  String get mangaChaptersYouDownloadAppearHere =>
      'Bab manga yang kamu unduh akan muncul di sini';

  @override
  String get parallelDownloadsSubtitle =>
      'Berapa episode yang diunduh sekaligus. Bab selalu diunduh satu per satu.';

  @override
  String get connectionsPerDownloadSubtitle =>
      'Koneksi segmen yang dipakai satu episode, dan halaman yang diambil sekaligus dalam satu bab. Makin tinggi = makin cepat, datanya sekaligus makin banyak.';

  @override
  String get savingToYourFolder => 'Menyimpan ke foldermu…';

  @override
  String get notAvailableOfflineYet => 'Belum tersedia luring';

  @override
  String get downloadFileGone =>
      'That file is gone — it may have been deleted outside the app';

  @override
  String get downloadQueued => 'Dalam antrean';

  @override
  String get downloadPreparing => 'Menyiapkan…';

  @override
  String get downloadFinalizing => 'Memproses…';

  @override
  String downloadPausedProgress(int percent) {
    return 'Dijeda · $percent%';
  }

  @override
  String downloadProgressPercent(int percent) {
    return '$percent%';
  }

  @override
  String downloadProgressPercentOfSize(int percent, String size) {
    return '$percent% dari $size';
  }

  @override
  String get downloadCanceled => 'Dibatalkan';

  @override
  String get downloadFailedStatus => 'Gagal';

  @override
  String peerCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count peer',
      one: '1 peer',
    );
    return '$_temp0';
  }

  @override
  String downloadSpeedMbps(String speed) {
    return '$speed MB/s';
  }

  @override
  String downloadSpeedKbps(int speed) {
    return '$speed KB/s';
  }

  @override
  String episodeWithTitleDot(int number, String title) {
    return 'E$number · $title';
  }

  @override
  String get mangaDownloads => 'Unduhan manga';

  @override
  String get novelDownloads => 'Unduhan novel';

  @override
  String get downloadingSection => 'Mengunduh';

  @override
  String stopAllCount(int count) {
    return 'Hentikan semua ($count)';
  }

  @override
  String clearFailedCount(int count) {
    return 'Bersihkan yang gagal ($count)';
  }

  @override
  String stopDownloadingBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bab dalam antrean',
      one: '1 bab dalam antrean',
    );
    return 'Batalkan $_temp0. Bab yang sudah diunduh tetap disimpan.';
  }

  @override
  String clearedFailedCount(int count) {
    return '$count yang gagal dibersihkan';
  }

  @override
  String chapterPagesProgress(int done, int total) {
    return '$done/$total halaman';
  }

  @override
  String showTitleQueued(String title) {
    return '$title · Dalam antrean';
  }

  @override
  String showTitleDownloading(String title) {
    return '$title · Mengunduh…';
  }

  @override
  String showTitleWithError(String title, String error) {
    return '$title · $error';
  }

  @override
  String removeAllChaptersOfShow(int count, String title) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bab',
      one: '1 bab',
    );
    return 'Hapus semua $_temp0 dari \"$title\" di perangkat ini?';
  }

  @override
  String chaptersWithSize(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bab',
      one: '1 bab',
    );
    return '$_temp0 · $size';
  }

  @override
  String get deleteAllEpisodesTooltip => 'Hapus semua episode';

  @override
  String get deleteAllChaptersTooltip => 'Hapus semua bab';

  @override
  String get cancelDownloadTooltip => 'Batal';

  @override
  String get removeDownloadTooltip => 'Buang';

  @override
  String get positionLabel => 'Posisi';

  @override
  String get relativeTomorrow => 'Besok';

  @override
  String get scheduleSlotMorning => 'PAGI';

  @override
  String get scheduleSlotAfternoon => 'SIANG';

  @override
  String get scheduleSlotEvening => 'SORE';

  @override
  String get scheduleSlotLateNight => 'MALAM HARI';

  @override
  String get nothingAiringOnThisDay => 'Tidak ada tayangan di hari ini.';

  @override
  String get nothingReleasingOnThisDay => 'Tidak ada rilis di hari ini.';

  @override
  String get noneOfFollowedAirOnThisDay =>
      'Tidak ada anime yang kamu ikuti yang tayang di hari ini.';

  @override
  String get scheduleAired => 'Tayang';

  @override
  String get scheduleLive => '● LIVE';

  @override
  String get scheduleSoon => 'Segera';

  @override
  String scheduleInHours(int hours) {
    return 'dalam $hours j';
  }

  @override
  String scheduleInDays(int days) {
    return 'dalam $days h';
  }

  @override
  String scheduleCountDot(int count, String noun) {
    return '· $count $noun';
  }

  @override
  String get scheduleNounAiring => 'tayang';

  @override
  String get scheduleNounReleasing => 'rilis';

  @override
  String seriesWithDate(String date) {
    return 'Series · $date';
  }

  @override
  String movieWithDate(String date) {
    return 'Film · $date';
  }

  @override
  String todayWithDate(String date) {
    return 'Hari ini, $date';
  }

  @override
  String extensionCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ekstensi',
      one: '1 ekstensi',
    );
    return '$_temp0';
  }

  @override
  String get pasteRepoBaseUrlMihon =>
      'Tempel URL dasar repo — aplikasinya mencari file indeksnya sendiri. Tautan langsung ke index.pb atau index.json juga bisa.';

  @override
  String get pasteRepoBaseUrlTsundoku =>
      'Tempel URL dasar repo — aplikasi menemukan file indeksnya sendiri. Tautan langsung ke index.pb atau index.json juga bisa.';

  @override
  String get pasteRepoBaseUrlIReader =>
      'Tempel URL dasar repo — aplikasi menemukan file index.min.json-nya sendiri. Tautan langsung ke index.min.json juga bisa.';

  @override
  String get pasteRepoBaseUrlAniyomi =>
      'Tempel URL dasar repo — aplikasinya otomatis menambahkan \"/index.min.json\".';

  @override
  String get pasteRepoBaseUrlAniyomiTv =>
      'Tempel URL dasar repo — aplikasinya otomatis menambahkan \"/index.min.json\".';

  @override
  String get pasteRepoIndexJsonUrl =>
      'Tempel URL index.json repo — file JSON yang mendaftarkan setiap sumber di repo itu, bukan satu URL .js penyedia.';

  @override
  String get pasteRepoIndexJsonUrlShort => 'Tempel URL index.json repo.';

  @override
  String get pasteCloudStreamRepoUrlFull =>
      'Tempel URL repositori CloudStream — aplikasinya memuat setiap sumber yang terdaftar.';

  @override
  String get youCanAddRepoBackLater =>
      'Kamu bisa menambahkan repo itu lagi nanti.';

  @override
  String get failedToLoad => 'Gagal memuat';

  @override
  String failedToLoadError(String error) {
    return 'Gagal memuat: $error';
  }

  @override
  String get noSourceLoaded =>
      'Tidak ada sumber yang termuat — ekstensinya mungkin tidak kompatibel atau unduhannya gagal.';

  @override
  String get repoAdded => 'Repo ditambahkan.';

  @override
  String repoAddedWithSources(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'sumber',
      one: 'sumber',
    );
    return 'Repo ditambahkan — $count $_temp0';
  }

  @override
  String repoAddedWithSourcesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'sumber',
      one: 'sumber',
    );
    return 'Repo ditambahkan — $count $_temp0 tersedia. Pasang yang kamu mau.';
  }

  @override
  String get upToDate => 'Sudah terbaru';

  @override
  String updatedNSources(int count) {
    return '$count sumber diperbarui';
  }

  @override
  String get enterManifestUrl => 'Masukkan URL manifest.';

  @override
  String get approve => 'Setujui';

  @override
  String get changePhoto => 'Ubah foto';

  @override
  String get typingIsAPain => 'Susah mengetik?';

  @override
  String get dontHaveAnAccount => 'Belum punya akun?';

  @override
  String get signUp => 'Daftar';

  @override
  String get resetLinkSent => 'Tautan reset terkirim — cek emailmu (dan spam).';

  @override
  String get codeExpired => 'Kode kedaluwarsa';

  @override
  String get somethingWentWrong => 'Terjadi kesalahan';

  @override
  String get pairingCodeTimedOut =>
      'Kode penyandingan kedaluwarsa. Ambil yang baru.';

  @override
  String get couldntStartPairing =>
      'Tidak bisa memulai penyandingan — cek koneksimu.';

  @override
  String get approvalFailed => 'Persetujuan gagal. Coba lagi.';

  @override
  String get pickAtLeastOneTracker =>
      'Pilih minimal satu pelacak yang terhubung.';

  @override
  String get sendFailedTryAgain => 'Pengiriman gagal. Coba lagi.';

  @override
  String get signUpFailed => 'Pendaftaran gagal';

  @override
  String get invalidEmailOrPassword => 'Email atau kata sandi tidak valid';

  @override
  String get authenticationFailed => 'Autentikasi gagal';

  @override
  String get couldNotReconnect => 'Tidak bisa menghubungkan kembali';

  @override
  String get couldntUpdatePhoto => 'Tidak bisa memperbarui foto';

  @override
  String welcomeToApp(String appName) {
    return 'Selamat datang di $appName';
  }

  @override
  String onboardingTvSubtitle(String appName) {
    return '$appName datang dengan sumber bawaan, jadi konten langsung siap. Kamu bisa menambah repositori lain kapan saja dari Pengaturan → Penyedia.';
  }

  @override
  String get onboardingBuiltInReady =>
      'Sumber bawaan siap ditonton, dibaca, dan didengar';

  @override
  String get onboardingAddMoreAnytime =>
      'Tambah repositori lain kapan pun kamu mau';

  @override
  String get onboardingManageProviders =>
      'Kelola sumber kapan saja dari Pengaturan → Penyedia';

  @override
  String get providersWaitingInSettings =>
      'Tambahkan sumber sekarang, atau lihat-lihat dulu — Penyedia selalu menunggumu di Pengaturan.';

  @override
  String get bufferSizeLow => 'Rendah (32 MB) — RAM rendah / TV';

  @override
  String get bufferSizeDefault => 'Bawaan (128 MB)';

  @override
  String get bufferSizeHigh => 'Tinggi (512 MB) — lebih halus';

  @override
  String get bufferLengthLow => 'Rendah (15 dtk) — RAM rendah / TV';

  @override
  String get bufferLengthDefault => 'Bawaan (60 dtk)';

  @override
  String get bufferLengthHigh => 'Tinggi (120 dtk) — lebih halus';

  @override
  String get bufferLengthMax => 'Maks (300 dtk) — terlama';

  @override
  String nUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pembaruan tersedia',
      one: '1 pembaruan tersedia',
    );
    return '$_temp0';
  }

  @override
  String languageCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bahasa',
      one: '1 bahasa',
    );
    return '$_temp0';
  }

  @override
  String noExtensionsMatchQuery(String query) {
    return 'Tidak ada ekstensi yang cocok dengan \"$query\".';
  }

  @override
  String noCloudStreamReposAddedYetTap(String add) {
    return 'Belum ada repo CloudStream ditambahkan.\nKetuk $add untuk menambahnya.';
  }

  @override
  String noCloudStreamReposAddedYetPress(String add) {
    return 'Belum ada repo CloudStream ditambahkan.\nTekan $add untuk menambahnya.';
  }

  @override
  String noProvidersMatchQuery(String query) {
    return 'Tidak ada penyedia yang cocok dengan \"$query\".';
  }

  @override
  String noInstalledProvidersMatchQuery(String query) {
    return 'Tidak ada penyedia terpasang yang cocok dengan \"$query\".';
  }

  @override
  String noReposAddedYetTap(String add) {
    return 'Belum ada repo ditambahkan.\nKetuk $add untuk menambahnya.';
  }

  @override
  String noReposAddedYetPress(String add) {
    return 'Belum ada repo ditambahkan.\nTekan $add untuk menambahnya.';
  }

  @override
  String get showingEveryInstalledProvider =>
      'Menampilkan semua penyedia terpasang';

  @override
  String get showingMangaNovelProviders => 'Menampilkan penyedia manga & novel';

  @override
  String get mangaNovelOnly => 'Manga & Novel saja';

  @override
  String get showAllProviders => 'Tampilkan semua';

  @override
  String get noMangaNovelProvidersInstalled =>
      'Belum ada penyedia manga/novel terpasang.';

  @override
  String alreadyInstalledSourcesFromRepoStay(String name) {
    return 'Sumber dari \"$name\" yang sudah terpasang tetap terpasang. ';
  }

  @override
  String get pluginIndexPasteHelp =>
      'Tempel URL indeks plugin — array JSON berisi entri plugin (id, name, site, lang, version, url, iconUrl).';

  @override
  String get loadingTrailer => 'Memuat trailer…';

  @override
  String get trailerUnavailable => 'Trailer tidak tersedia';

  @override
  String get decoderHardwareRecommended => 'Hardware+ (disarankan)';

  @override
  String get decoderHardwareFaster => 'Hardware (lebih cepat)';

  @override
  String get decoderSoftwareCompatible => 'Software (paling kompatibel)';

  @override
  String get decoderAuto => 'Otomatis';

  @override
  String get rendererAutoRecommended => 'Otomatis (disarankan)';

  @override
  String get rendererGpuStandard => 'GPU — renderer standar';

  @override
  String get rendererGpuNextExperimental => 'GPU Next — Vulkan, eksperimental';

  @override
  String get rendererMediacodecEmbed =>
      'MediaCodec Embed — memperbaiki video hitam';

  @override
  String get shaderStyleSharpenClean => 'Pertajam — sumber 1080p bersih';

  @override
  String get shaderStyleDeblurSoft => 'Hilangkan blur — sumber buram / lembut';

  @override
  String get shaderStyleDenoiseGrainy => 'Kurangi derau — grainy / terkompresi';

  @override
  String get shaderTierMidLight => 'GPU kelas menengah — ringan, halus';

  @override
  String get shaderTierHighHeavy =>
      'GPU kelas atas — lebih berat, paling tajam';

  @override
  String get closeConfirmDoubleBackLabel =>
      'Kembali dua kali — tekan kembali dua kali untuk keluar';

  @override
  String get closeConfirmAskLabel =>
      'Konfirmasi keluar — tanya sebelum meninggalkan';

  @override
  String get closeConfirmExitImmediatelyLabel =>
      'Tutup langsung — keluar seketika';

  @override
  String get zMode => 'Z Mode';

  @override
  String get zModeSubtitle =>
      'Jelajahi dari AniList dan TMDb, putar dari sumbermu';

  @override
  String get metadata => 'Metadata';

  @override
  String get metadataSubtitle => 'Cover, judul, dan deskripsi';

  @override
  String get animeMetadata => 'Metadata anime';

  @override
  String get animeMetadataSubtitle => 'Asal informasi anime dan manga';

  @override
  String get videoMetadata => 'Metadata film & TV';

  @override
  String get videoMetadataSubtitle => 'Asal informasi film dan series';

  @override
  String get malLoginForLists =>
      'Masuk ke MyAnimeList di Pelacak untuk menyinkronkan daftarmu';

  @override
  String get zModeExperimental => 'Eksperimental';

  @override
  String get modeAnime => 'Anime';

  @override
  String get modeMovieTv => 'Film/TV';

  @override
  String sourceLabel(String name) {
    return 'Sumber: $name';
  }

  @override
  String get wrongTitle => 'Judul salah?';

  @override
  String get noSourceHasThisYet => 'Belum ada sumber yang punya ini';

  @override
  String get checkedTopSources =>
      'Sumber teratasmu sudah dicek — tidak satu pun punya ini';

  @override
  String get pickTheRightTitle => 'Pilih judul yang tepat';

  @override
  String get searchThisSource => 'Cari di sumber ini';

  @override
  String matchSaved(String name) {
    return 'Tersimpan. Sekarang cocok dengan $name.';
  }

  @override
  String get chooseSource => 'Pilih sumber';

  @override
  String get whichOneIsIt => 'Yang mana?';

  @override
  String searchingSourceShort(String name) {
    return 'Mencari $name';
  }

  @override
  String matchResultCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hasil',
      one: '1 hasil',
    );
    return '$_temp0';
  }

  @override
  String nothingOnSource(String name) {
    return 'Tidak ada di $name';
  }

  @override
  String get sourceMayNotCarryIt =>
      'Sumber ini mungkin tidak mempunya. Coba yang lain.';

  @override
  String get currentMatchBadge => 'SEKARANG';

  @override
  String get scheduleAndLists => 'Jadwal & daftar';

  @override
  String get scheduleHubDesc => 'Apa yang tayang, hari demi hari';

  @override
  String get trackerCoversVideo => 'Film dan series';

  @override
  String get listKindManga => 'Manga';

  @override
  String get listKindNovel => 'Novel';

  @override
  String get listKindAnimeDesc => 'Menonton, selesai, merencanakan';

  @override
  String get listKindMangaDesc => 'Membaca, selesai, merencanakan';

  @override
  String get listKindNovelDesc => 'Light novel di akun ini';

  @override
  String get sortPopularity => 'Populer';

  @override
  String get sortScore => 'Rating tertinggi';

  @override
  String get sortTrending => 'Sedang tren';

  @override
  String get sortNewest => 'Terbaru';

  @override
  String get sortTitle => 'A-Z';

  @override
  String filtersNeedProvider(String provider) {
    return 'Filter butuh $provider. Ganti di Pengaturan.';
  }

  @override
  String get format => 'Format';

  @override
  String get minimumScore => 'Skor minimum';

  @override
  String get searchAnime => 'Cari anime';

  @override
  String get searchMoviesTv => 'Cari film & TV';

  @override
  String get searchManga => 'Cari manga';

  @override
  String get searchNovels => 'Cari novel';

  @override
  String get adultCatalogue => 'Judul dewasa di katalog';

  @override
  String get adultCatalogueSubtitle =>
      'Biarkan AniList, MyAnimeList dan TMDb mengembalikan hasil 18+';

  @override
  String get enableAdultCatalogue => 'Tampilkan judul dewasa?';

  @override
  String get enableAdultCatalogueBody =>
      'Pencarian dan penjelajahan mungkin mengembalikan judul 18+ dari penyedia metadata-mu. Simkl tidak punya pengaturan seperti ini dan tidak terpengaruh.';

  @override
  String get adultOnly => 'Dewasa';

  @override
  String get yourSavedAnimeList => 'Daftar anime yang kamu simpan';

  @override
  String get yourSavedMangaList => 'Daftar manga yang kamu simpan';

  @override
  String get yourSavedNovelList => 'Daftar novel yang kamu simpan';

  @override
  String get epub => 'EPUB';

  @override
  String get exportAsEpub => 'Ekspor sebagai EPUB';

  @override
  String chaptersDownloadedCount(int done, int total) {
    return '$done dari $total bab terunduh';
  }

  @override
  String get noChaptersDownloadedToExport =>
      'Belum ada bab terunduh — unduh dulu beberapa.';

  @override
  String get allChapters => 'Semua bab';

  @override
  String get startChapter => 'Awal';

  @override
  String get endChapter => 'Akhir';

  @override
  String get includeChapterNumber => 'Sertakan nomor bab';

  @override
  String get includeChapterNumberSubtitle =>
      '\"Bab 5: Judul\" alih-alih hanya \"Judul\"';

  @override
  String get fileNameLabel => 'Nama file';

  @override
  String get folderLabel => 'Folder';

  @override
  String exportingChapterProgress(int done, int total) {
    return 'Bab $done dari $total';
  }

  @override
  String exportedToFolder(String folder) {
    return 'Diekspor ke $folder';
  }

  @override
  String get epubExportFailed => 'Tidak bisa menyimpan EPUB';

  @override
  String get export => 'Ekspor';

  @override
  String get keepDownloadsPrivate => 'Jaga unduhan tetap privat';

  @override
  String get keepDownloadsPrivateSubtitle =>
      'Unduhan video baru tetap di dalam Hutatsu, bukan di folder Unduhan. Unduhan itu dihapus saat kamu mencopot Hutatsu. Bab dan hasil ekspor tidak terpengaruh.';

  @override
  String get mangaPageTranslationTitle => 'Translate page';

  @override
  String get mangaTranslationSourceLanguage => 'Source language';

  @override
  String get mangaTranslationTargetLanguage => 'Target language';

  @override
  String get mangaTranslationEngine => 'Engine';

  @override
  String get mangaTranslationSection => 'Translation';

  @override
  String get mangaTranslationSettings => 'Manga page translation';

  @override
  String get mangaTranslationProvider => 'Online provider';

  @override
  String get mangaTranslationGoogle => 'Google';

  @override
  String get mangaTranslationGemini => 'Gemini';

  @override
  String get mangaTranslationGroq => 'Groq';

  @override
  String get mangaTranslationApiKey => 'API key';

  @override
  String get mangaTranslationApiKeyTitle => 'Set API key';

  @override
  String get mangaTranslationApiKeyHint => 'Paste your provider API key';

  @override
  String get mangaTranslationAddApiKey => 'Add API key';

  @override
  String get mangaTranslationChangeApiKey => 'Change key';

  @override
  String get mangaTranslationRemoveApiKey => 'Remove API key';

  @override
  String get mangaTranslationApiKeySaved => 'API key saved securely';

  @override
  String get mangaTranslationApiKeyMissing =>
      'Add an API key for this provider to translate.';

  @override
  String get mangaTranslationProviderBillingNote =>
      'Only recognized text is sent to this provider. Usage may be subject to your provider account\'s limits and charges.';

  @override
  String get mangaTranslationInvalidApiKey =>
      'The provider rejected this API key. Check it and try again.';

  @override
  String get mangaTranslationRateLimited =>
      'The provider limit was reached. Check your provider account or try again later.';

  @override
  String get mangaTranslationProviderError =>
      'The provider could not translate this page. Check your connection and provider setup.';

  @override
  String get mangaTranslationInvalidResponse =>
      'The provider returned an unreadable translation. Try again.';

  @override
  String get mangaTranslationApiKeySaveFailed =>
      'Could not save the API key securely. Try again.';

  @override
  String get mangaTranslationOnline => 'Online';

  @override
  String get mangaTranslationOffline => 'Offline';

  @override
  String get mangaTranslationAction => 'Translate chapter';

  @override
  String get mangaTranslationTurnOff => 'Turn translation off';

  @override
  String get mangaTranslationRetryFailed => 'Retry failed pages';

  @override
  String get mangaTranslationContinue => 'Continue translation';

  @override
  String get mangaTranslationStop => 'Stop translation';

  @override
  String get mangaTranslationInProgress => 'Translating…';

  @override
  String get mangaTranslationSuccess => 'Translation ready';

  @override
  String get mangaTranslationError => 'Translation failed';

  @override
  String get mangaTranslationNoResult => 'No translation result was returned';

  @override
  String get mangaTranslationModelConsentTitle => 'Prepare translation?';

  @override
  String get mangaTranslationOnlineModelConsent =>
      'The on-device OCR component may need to download before this page can be read. The page image stays on your device. Online translation sends only recognized text to the translation service.';

  @override
  String get mangaTranslationOfflineModelConsent =>
      'On-device OCR and language models may need to download. The page image and recognized text stay on your device, and translation runs offline.';

  @override
  String get mangaTranslationDownloadingOcr => 'Downloading OCR';

  @override
  String get mangaTranslationDownloadingOfflineModels =>
      'Downloading OCR and translation models';

  @override
  String get mangaTranslationDownloadingMessage =>
      'This may take a little while. Translation will start automatically when the download finishes.';

  @override
  String get mangaTranslationRestartRequiredTitle => 'Restart required';

  @override
  String get mangaTranslationRestartRequiredMessage =>
      'Close and reopen Hutatsu to finish setting up on-device OCR, then try again.';

  @override
  String get mangaTranslationSearchLanguages => 'Search languages';

  @override
  String get mangaTranslationNoLanguages => 'No languages available';

  @override
  String get mangaTranslationNoLanguageMatch => 'No matching languages';

  @override
  String get mangaTranslationAppearance => 'Manga translation appearance';

  @override
  String get mangaTranslationAppearanceSubtitle =>
      'Text size, text colour and background';

  @override
  String get mangaTranslationBackgroundColour => 'Background colour';

  @override
  String get mangaTranslationBackgroundOpacity => 'Background opacity';

  @override
  String get mangaTranslationPreview => 'Translation preview';

  @override
  String get mangaTranslationAppearanceFitNote =>
      'Long text may scale down to stay inside its detected area and avoid overlap.';

  @override
  String get mangaTranslationShowOriginal => 'Show original page';

  @override
  String get mangaTranslationShowTranslations => 'Show translations';

  @override
  String get androidPlayerCache => 'Android player cache';

  @override
  String get androidPlayerCacheSummary => 'Optional memory and storage caching';

  @override
  String get androidPlayerCacheNote =>
      'Normal buffering is automatic; extra cache is separate. Applies to direct video streams in the experimental Android player. HLS/DASH keep their current buffering. Changes apply when you open the player again.';

  @override
  String get androidNativeCache =>
      'Android Player Native Memory (Experimental)';

  @override
  String get androidNativeCacheDescription =>
      'Keep playback buffers in native memory instead of the Java heap, so large files can buffer further without memory pressure. Use more RAM.';

  @override
  String get androidNativeCacheUnavailable =>
      'Native memory caching is unavailable on this device.';

  @override
  String get androidDiskCache => 'VOD Disk Cache';

  @override
  String get androidDiskCacheDescription =>
      'Save the current progressive stream to disk. Seek-back stays instant past the memory buffer and short network drops keep playing. HLS and DASH are not cached.';

  @override
  String get androidCacheClear => 'Clear playback cache';

  @override
  String get androidCacheClearBusy =>
      'Close the Android player before clearing its playback cache.';

  @override
  String get androidCacheUnavailable =>
      'Could not read the playback cache. Try opening this page again.';

  @override
  String get autoPlayerFallback => 'Auto-switch player';

  @override
  String get autoPlayerFallbackDescription =>
      'Experimental · Retry failed playback';

  @override
  String get ambientPlayer => 'Ambient player screen';

  @override
  String get ambientPlayerDescription =>
      'Tinted glow behind the portrait player, matched to the video';

  @override
  String get danmakuComments => 'Komentar danmaku';

  @override
  String get danmakuCommentsSubtitle =>
      'Komentar melayang di atas video. Mati secara default; tidak pernah tampil untuk profil Anak atau mode incognito.';

  @override
  String get danmakuCommentsUnavailableSubtitle =>
      'Tidak tersedia untuk profil Anak, mode incognito, atau sebelum profilmu termuat.';

  @override
  String get danmakuNoSourceSubtitle =>
      'Belum ada sumber komentar yang tersedia, jadi danmaku belum bisa dinyalakan.';

  @override
  String get portraitVideoEdgeToEdge => 'Edge-to-edge portrait video';

  @override
  String get customPosterSection => 'Custom Poster Source';

  @override
  String get customPosterUse => 'Use custom posters';

  @override
  String get customPosterUseSub =>
      'Replace posters with art from an external service';

  @override
  String get customPosterHideLabels => 'Hide labels on custom posters';

  @override
  String get customPosterHideLabelsSub =>
      'Custom art often includes its own ratings — hide our badges so they do not overlap';

  @override
  String customPosterHelp(String examples) {
    return 'Enter a poster URL pattern from an external service (e.g. RPDB, PostersPlus). Placeholders like $examples are replaced per title. If a placeholder has no value, the original poster is kept.';
  }

  @override
  String get customPosterUrlLabel => 'URL pattern';

  @override
  String get customPosterActive => 'Custom poster source is active';

  @override
  String get customPosterApplyTo => 'Apply custom posters to';

  @override
  String customPosterPlaceholders(String list, String optional, String pipe) {
    return 'Supported placeholders: $list. Optional form: $optional. Pipe syntax: $pipe.';
  }

  @override
  String get customPosterSurfaceHome => 'Home rows';

  @override
  String get customPosterSurfaceContinue => 'Continue Watching';

  @override
  String get customPosterSurfaceCollections => 'Collections';

  @override
  String get customPosterSurfaceLibrary => 'My List / Library';

  @override
  String get customPosterSurfaceSearch => 'Search results';

  @override
  String get customPosterSurfaceDetails =>
      'Detail screen (Recommendations, Relations)';

  @override
  String get customBuffer => 'Custom Playback Buffers';

  @override
  String get customBufferSummaryOn => 'On — your own values';

  @override
  String get customBufferSummaryOff => 'Off — default buffer';

  @override
  String get customBufferDescription =>
      'Override the player buffer. When off, the player uses its normal buffer.';

  @override
  String get customBufferWarning =>
      'These values change how much is buffered before and during playback. A value that is too small can stall, and one that is too large can use more memory.';

  @override
  String get customBufMin => 'Min Buffer';

  @override
  String get customBufMax => 'Max Buffer';

  @override
  String get customBufStart => 'Start Buffer';

  @override
  String get customBufRebuffer => 'Buffer After Stall';

  @override
  String get customBufBack => 'Back Buffer';

  @override
  String get customBufMemory => 'Target Buffer Size';

  @override
  String get customBufNote =>
      'Start buffer and buffer after a stall apply to the Android player. The mpv player uses the maximum buffer and the memory limit.';

  @override
  String get bufferAndCache => 'Buffer and cache';

  @override
  String get bufferAndCacheSummary => 'Memory, buffering, and disk cache';

  @override
  String get bufferSectionMemory => 'Memory cache';

  @override
  String get bufferSectionBuffer => 'Buffer';

  @override
  String get bufferSectionDisk => 'Disk cache';

  @override
  String bufferMemoryInfo(String gb, String mb) {
    return 'Device memory: $gb GB. Safe buffer limit: $mb MB.';
  }

  @override
  String get bufferCacheSize => 'Cache Size';

  @override
  String get bufferResetDefaults => 'Reset to defaults';

  @override
  String get ttsListen => 'Listen';

  @override
  String get ttsBackToReading => 'Back to reading';

  @override
  String get ttsPreviousSentence => 'Previous sentence';

  @override
  String get ttsNextSentence => 'Next sentence';

  @override
  String get ttsPlaybackSpeed => 'Playback speed';

  @override
  String ttsMinutes(int count) {
    return '$count minutes';
  }

  @override
  String get ttsEndOfChapter => 'End of chapter';

  @override
  String get ttsNamePronunciations => 'Name pronunciations';

  @override
  String get ttsNameHint => 'Name=pronunciation';

  @override
  String get ttsVoiceFailed => 'Couldn’t start the system voice.';

  @override
  String get ttsVoiceFailedRetry =>
      'Couldn’t start the system voice. Tap Play to retry.';

  @override
  String get ttsNoText => 'This chapter has no text to read aloud.';

  @override
  String get ttsVoice => 'Voice';

  @override
  String get ttsSystemVoice => 'Phone voice';

  @override
  String get ttsVoiceDownloadFailed =>
      'Couldn’t download the voice. Check your connection and try again.';

  @override
  String get ttsVoiceUnavailable =>
      'This voice isn’t available on this device. Using the phone voice.';

  @override
  String get ttsFemale => 'Female';

  @override
  String get ttsMale => 'Male';

  @override
  String get ttsNeutral => 'Neutral';

  @override
  String get ttsAllVoices => 'All';

  @override
  String get ttsRemoveVoice => 'Remove download';

  @override
  String ttsVoiceSheetHint(int mb) {
    return 'Each voice downloads once (about $mb MB) and then works offline.';
  }

  @override
  String ttsEngineNote(int mb) {
    return 'The first one also downloads a $mb MB engine.';
  }

  @override
  String get ttsDownload => 'Download';

  @override
  String get ttsNames => 'Names';

  @override
  String get ttsReader => 'Reader';

  @override
  String get ttsUnpacking => 'Unpacking…';

  @override
  String get ttsStartingVoice => 'Starting voice…';

  @override
  String ttsDownloadingPercent(int percent) {
    return 'Downloading $percent%';
  }

  @override
  String get bufferSectionPrefetch => 'Prapengambilan & pra-cache';

  @override
  String get cacheNextEpisodeEarly => 'Cache next episode early';

  @override
  String get cacheNextEpisodeEarlyDescription =>
      'Get the next episode ready near the end of this one so it starts faster. Uses a little data.';

  @override
  String nextUpHeader(int seconds) {
    return 'BERIKUTNYA · ${seconds}d';
  }

  @override
  String nextUpEpisodePrefix(String number) {
    return 'Ep $number';
  }

  @override
  String get nextEpisodeCountdown => 'Hitung mundur Episode Berikutnya';

  @override
  String get showNextEpisodePopup => 'Tampilkan popup Episode Berikutnya';

  @override
  String get showNextEpisodePopupDescription =>
      'Show a countdown card near the end of an episode, before the next one starts. Needs autoplay next.';

  @override
  String remainingMinutesLeft(int minutes) {
    return 'sisa ${minutes}m';
  }

  @override
  String remainingHoursMinutesLeft(int hours, int minutes) {
    return 'sisa ${hours}j ${minutes}m';
  }

  @override
  String remainingHoursLeft(int hours) {
    return 'sisa ${hours}j';
  }

  @override
  String continueSeasonEpisode(int season, String episode) {
    return 'S$season E$episode';
  }

  @override
  String get watchNow => 'Watch Now';

  @override
  String get viewDetails => 'View Details';

  @override
  String get suggestedRepositories => 'Repositori disarankan';

  @override
  String get suggestedRepoAlreadyAdded => 'Sudah ditambah';

  @override
  String get suggestedRepoContainsNsfw => 'Mengandung 18+';

  @override
  String get suggestedRepoNsfwUnmarked => '18+ tidak ditandai';

  @override
  String get suggestedKindStreaming => 'Streaming';

  @override
  String get suggestedKindManga => 'Manga';

  @override
  String get suggestedKindNovel => 'Novel';

  @override
  String get suggestedGroupIndonesia => 'Indonesia';

  @override
  String get suggestedGroupArabic => 'Arab';

  @override
  String get suggestedGroupFrench => 'Prancis';

  @override
  String get suggestedGroupItalian => 'Italia';

  @override
  String get suggestedGroupGerman => 'Jerman';

  @override
  String get suggestedGroupUkrainian => 'Ukraina';

  @override
  String get suggestedGroupTurkish => 'Turki';

  @override
  String get suggestedGroupPortuguese => 'Portugis';

  @override
  String get suggestedGroupSpanish => 'Spanyol';

  @override
  String get suggestedGroupHindi => 'Hindi';

  @override
  String get suggestedGroupBengali => 'Bengali';

  @override
  String get suggestedGroupNordic => 'Nordik';

  @override
  String get suggestedGroupGeneral => 'Umum';

  @override
  String get suggestedGroupSpecial => 'Khusus';

  @override
  String get suggestedAddons => 'Add-on disarankan';

  @override
  String get suggestedStremioFunctionCatalog => 'Katalog';

  @override
  String get suggestedStremioFunctionStream => 'Stream';

  @override
  String get suggestedStremioFunctionSubtitles => 'Subtitle';

  @override
  String get suggestedStremioFunctionMeta => 'Metadata';

  @override
  String get suggestedStremioConfigurable => 'Bisa dikonfigurasi';

  @override
  String get suggestedStremioFreemium => 'Freemium';

  @override
  String get suggestedStremioPrivacyNote =>
      'Add-on melihat permintaan dan alamat IP Anda. Pasang hanya add-on yang Anda percaya.';

  @override
  String get suggestedGroupVietnamese => 'Vietnam';

  @override
  String get suggestedRepoCheckAvailability => 'Periksa ketersediaan';

  @override
  String get suggestedRepoChecking => 'Memeriksa…';

  @override
  String get suggestedRepoAvailable => 'Tersedia';

  @override
  String get suggestedRepoUnavailable => 'Tidak tersedia';

  @override
  String get suggestedRepoAvailabilityUnknown => 'Ketersediaan tidak diketahui';

  @override
  String get communityExtensionsTitle => 'Ekstensi komunitas';

  @override
  String get communityExtensionsUnverifiedNotice =>
      'Belum terverifikasi: ekstensi komunitas tidak diperiksa Hutatsu dan tidak pernah terpasang otomatis. Unduh dan pasang hanya yang kamu pilih, satu per satu.';

  @override
  String get communityExtensionUnverified => 'Belum terverifikasi';

  @override
  String get communityExtensionDownloadInstall => 'Unduh & pasang';

  @override
  String communityExtensionConfirmTitle(String name) {
    return 'Pasang $name?';
  }

  @override
  String get communityExtensionConfirmBody =>
      'Ekstensi komunitas ini belum terverifikasi. Hutatsu hanya memeriksa hash paket, konsistensi tanda tangan, dan pindai dasarnya. Lanjutkan hanya bila kamu percaya repositori asalnya.';

  @override
  String get communityCatalogFailed => 'Katalog komunitas gagal dimuat.';

  @override
  String get communityCatalogEmpty =>
      'Tidak ada ekstensi komunitas untuk ditampilkan.';

  @override
  String get communityCatalogHidden =>
      'Ekstensi komunitas tidak tersedia untuk profil ini.';

  @override
  String communityQuarantinedCount(int count) {
    return '$count dikarantina sesudah pindai dasar';
  }

  @override
  String communityHiddenNsfwCount(int count) {
    return '$count disembunyikan filter 18+';
  }

  @override
  String get communityBlockScanPending => 'Menunggu pindai dasar';

  @override
  String get communityBlockSignerChanged =>
      'Kunci penandatangan berubah — pemasangan diblokir';

  @override
  String get communityBlockSignerUnchecked =>
      'Konsistensi tanda tangan belum dicek';

  @override
  String get communityBlockHashMissing =>
      'Hash paket tidak ada — pemasangan diblokir';

  @override
  String get communityBlockInstallerUnavailable => 'Pemasang belum tersedia';

  @override
  String get communityBlockNsfw => 'Disembunyikan filter 18+';

  @override
  String get communityScanPassed => 'Pindai dasar lolos';

  @override
  String get communityHashPresent => 'Hash tercantum';

  @override
  String get communitySignerConsistent => 'Penandatangan konsisten';

  @override
  String get nuvioPlugins => 'Plugin Nuvio';

  @override
  String get nuvioAddRepository => 'Tambah repositori';

  @override
  String get nuvioRepositoryUrl => 'URL manifest repositori';

  @override
  String get nuvioPrivacyNote =>
      'Scraper Nuvio adalah kode pihak ketiga. Mereka hanya berjalan saat kamu menyalakannya, melihat judul yang kamu putar, dan dapat menghubungi server mereka sendiri. Nyalakan hanya scraper yang kamu percaya.';

  @override
  String get nuvioScrapersEnabled => 'Aktifkan scraper Nuvio';

  @override
  String get nuvioNoRepositories =>
      'Belum ada repositori. Tambahkan satu untuk memulai.';

  @override
  String get nuvioRepositoryAdded => 'Repositori ditambahkan';

  @override
  String get nuvioRepositoryRemoved => 'Repositori dihapus';

  @override
  String get nuvioRepositoryRefreshed => 'Repositori diperbarui';

  @override
  String get nuvioDisabledByRepository => 'Dinonaktifkan oleh repositori';

  @override
  String get nuvioLimited => 'Terbatas';

  @override
  String get nuvioOwnSettingsUnsupported => 'Pengaturan sendiri belum didukung';

  @override
  String get nuvioRequestFailed => 'Permintaan Nuvio gagal';

  @override
  String get nuvioInstallInvalidUrl => 'Masukkan URL manifest https publik.';

  @override
  String get nuvioInstallNoUsableScrapers =>
      'Manifest itu tidak mencantumkan scraper yang dapat digunakan.';

  @override
  String get nuvioInstallScraperDisabled =>
      'Scraper ini dinonaktifkan oleh repositorinya.';

  @override
  String get nuvioInstallNotManifest =>
      'URL itu tidak mengembalikan manifest plugin Nuvio.';

  @override
  String get nuvioInstallNotRepositoryManifest =>
      'URL itu bukan manifest repositori plugin Nuvio.';

  @override
  String get nuvioInstallStremioManifest =>
      'URL itu bukan manifest repositori plugin Nuvio. Manifest addon gaya Stremio termasuk di addon Stremio.';

  @override
  String get nuvioInstallOnlyPublicHttps =>
      'Hanya URL https publik yang dapat ditambahkan.';

  @override
  String get nuvioInstallRateLimited =>
      'Host membatasi laju permintaan. Coba lagi nanti.';

  @override
  String get nuvioInstallTimedOut => 'Permintaan kehabisan waktu.';

  @override
  String get nuvioInstallFileTooLarge => 'File itu terlalu besar.';

  @override
  String nuvioInstallHttpStatus(int status) {
    return 'Host menjawab HTTP $status.';
  }

  @override
  String get nuvioInstallRequestFailed => 'Permintaan gagal.';

  @override
  String get nuvioInstallTooManyRedirects => 'Terlalu banyak pengalihan.';

  @override
  String get hayaseInstallNotIndex =>
      'URL itu tidak mengembalikan indeks ekstensi Hayase.';

  @override
  String get hayaseInstallInvalidUrl =>
      'Masukkan URL indeks Hayase https publik.';

  @override
  String hayaseInstallNoSupportedFiltered(int count) {
    return 'Indeks itu tidak mencantumkan ekstensi yang didukung ($count tersaring: hanya ekstensi torrent yang didukung; NZB, subtitle, dan WebSeed tidak).';
  }

  @override
  String get hayaseInstallNoSupported =>
      'Indeks itu tidak mencantumkan ekstensi yang didukung.';

  @override
  String get hayaseInstallRefreshKept =>
      'Indeks itu tidak dapat diperbarui; salinan terpasang dipertahankan.';

  @override
  String get hayaseInstallRepositoryRemoved => 'Repositori ini telah dihapus.';

  @override
  String get hayaseInstallExtensionGone =>
      'Ekstensi ini tidak lagi ada di repositori.';

  @override
  String get hayaseInstallFlaggedToggleOff =>
      'Ekstensi ini ditandai 18+ dan tombol sumber 18+ mati.';

  @override
  String get hayaseInstallCodeTooLarge => 'Kode ekstensi terlalu besar.';

  @override
  String get hayaseInstallNoSourceExport =>
      'Ekstensi ini tidak mengekspor sumber Hayase.';

  @override
  String get hayaseInstallOnlyPublicHttps =>
      'Hanya URL https publik yang dapat ditambahkan.';

  @override
  String get hayaseInstallRateLimited =>
      'Host membatasi laju permintaan. Coba lagi nanti.';

  @override
  String get hayaseInstallTimedOut => 'Permintaan kehabisan waktu.';

  @override
  String get hayaseInstallFileTooLarge => 'File itu terlalu besar.';

  @override
  String hayaseInstallHttpStatus(int status) {
    return 'Host menjawab HTTP $status.';
  }

  @override
  String get hayaseInstallRequestFailed => 'Permintaan gagal.';

  @override
  String get hayaseInstallTooManyRedirects => 'Terlalu banyak pengalihan.';

  @override
  String get seanimeInstallInvalidUrl =>
      'Masukkan URL marketplace atau manifes https publik.';

  @override
  String get seanimeInstallNotMarketplace =>
      'URL itu tidak mengembalikan marketplace Seanime.';

  @override
  String seanimeInstallNoSupportedFiltered(int count) {
    return 'Marketplace itu tidak mencantumkan ekstensi yang didukung ($count tersaring: hanya penyedia streaming online dan manga yang didukung).';
  }

  @override
  String get seanimeInstallNoSupported =>
      'Marketplace itu tidak mencantumkan ekstensi yang didukung.';

  @override
  String get seanimeInstallNotManifest =>
      'URL itu tidak mengembalikan manifes ekstensi Seanime.';

  @override
  String get seanimeInstallManifestRefreshKept =>
      'Manifes itu tidak dapat diperbarui; salinan terpasang dipertahankan.';

  @override
  String get seanimeInstallMarketplaceRefreshKept =>
      'Marketplace itu tidak dapat diperbarui; salinan terpasang dipertahankan.';

  @override
  String get seanimeInstallRepositoryRemoved => 'Repositori ini telah dihapus.';

  @override
  String get seanimeInstallExtensionGone =>
      'Ekstensi ini tidak lagi ada di repositori.';

  @override
  String seanimeInstallUnsupportedLanguage(String detail) {
    return 'Bahasa ekstensi tidak didukung: $detail.';
  }

  @override
  String get seanimeInstallFlaggedToggleOff =>
      'Ekstensi ini ditandai 18+ dan tombol sumber 18+ mati.';

  @override
  String get seanimeInstallManifestNotJson =>
      'Manifes ekstensi bukan JSON yang valid.';

  @override
  String get seanimeInstallCodeTooLarge => 'Kode ekstensi terlalu besar.';

  @override
  String seanimeInstallUnsupportedType(String detail) {
    return 'Jenis ekstensi Seanime tidak didukung: $detail. Hanya penyedia streaming online dan manga yang didukung.';
  }

  @override
  String get seanimeInstallUnsupportedTypeUnknown =>
      'Jenis ekstensi Seanime tidak didukung.';

  @override
  String get seanimeInstallManifestTypeMismatch =>
      'Jenis manifes ekstensi tidak cocok dengan entri marketplace-nya.';

  @override
  String get seanimeInstallManifestNoId =>
      'Manifes ekstensi tidak memiliki id.';

  @override
  String get seanimeInstallManifestIdMismatch =>
      'Id manifes ekstensi tidak cocok dengan entri marketplace-nya.';

  @override
  String get seanimeInstallManifestNoCode =>
      'Manifes ekstensi tidak membawa kode.';

  @override
  String get seanimeInstallCodeUrlNotPublicHttps =>
      'URL kode ekstensi bukan URL https publik.';

  @override
  String get seanimeInstallOnlyPublicHttps =>
      'Hanya URL https publik yang dapat ditambahkan.';

  @override
  String get seanimeInstallRateLimited =>
      'Host membatasi laju permintaan. Coba lagi nanti.';

  @override
  String get seanimeInstallTimedOut => 'Permintaan kehabisan waktu.';

  @override
  String get seanimeInstallFileTooLarge => 'File itu terlalu besar.';

  @override
  String seanimeInstallHttpStatus(int status) {
    return 'Host menjawab HTTP $status.';
  }

  @override
  String get seanimeInstallRequestFailed => 'Permintaan gagal.';

  @override
  String get seanimeInstallTooManyRedirects => 'Terlalu banyak pengalihan.';

  @override
  String get shosetsuInstallInvalidUrl =>
      'Masukkan URL repositori Shosetsu https publik.';

  @override
  String get shosetsuInstallNoUsable =>
      'Repositori itu tidak mencantumkan ekstensi Shosetsu yang dapat digunakan.';

  @override
  String get shosetsuInstallRefreshKept =>
      'Repositori itu tidak dapat diperbarui; salinan terpasang dipertahankan.';

  @override
  String get shosetsuInstallRepositoryRemoved =>
      'Repositori ini telah dihapus.';

  @override
  String get shosetsuInstallExtensionGone =>
      'Ekstensi ini tidak lagi ada di repositori.';

  @override
  String shosetsuInstallLibraryVersionUnsupported(
    String version,
    String supported,
  ) {
    return 'Ekstensi ini membutuhkan pustaka Shosetsu $version; host ini mendukung $supported.';
  }

  @override
  String get shosetsuInstallFlaggedToggleOff =>
      'Ekstensi ini ditandai 18+ dan tombol sumber 18+ mati.';

  @override
  String get shosetsuInstallExtensionHashMismatch =>
      'Ekstensi yang diunduh tidak cocok dengan hash yang dinyatakannya.';

  @override
  String get shosetsuInstallLibraryHashMismatch =>
      'Pustaka yang diunduh tidak cocok dengan hash yang dinyatakannya.';

  @override
  String get shosetsuInstallNoUsableDownloadUrl =>
      'Ekstensi ini tidak memiliki URL unduhan yang dapat digunakan.';

  @override
  String get shosetsuInstallNoHeader =>
      'Ekstensi ini tidak memiliki header Shosetsu.';

  @override
  String get shosetsuInstallHeaderIncomplete =>
      'Header ekstensi tidak menyatakan id, versi, dan versi pustakanya.';

  @override
  String get shosetsuInstallHeaderIdMismatch =>
      'Id header ekstensi tidak cocok dengan indeks.';

  @override
  String get shosetsuInstallHeaderVersionMismatch =>
      'Versi header ekstensi tidak cocok dengan indeks.';

  @override
  String get shosetsuInstallHeaderLibraryVersionMismatch =>
      'Versi pustaka header ekstensi tidak cocok dengan indeks.';

  @override
  String shosetsuInstallMissingLibrary(String detail) {
    return 'MissingExtensionLibrary: $detail';
  }

  @override
  String get shosetsuInstallNotIndex =>
      'URL itu tidak mengembalikan indeks repositori Shosetsu.';

  @override
  String get shosetsuInstallOnlyPublicHttps =>
      'Hanya URL https publik yang dapat ditambahkan.';

  @override
  String get shosetsuInstallRateLimited =>
      'Host membatasi laju permintaan. Coba lagi nanti.';

  @override
  String get shosetsuInstallTimedOut => 'Permintaan kehabisan waktu.';

  @override
  String get shosetsuInstallFileTooLarge => 'File itu terlalu besar.';

  @override
  String shosetsuInstallHttpStatus(int status) {
    return 'Host menjawab HTTP $status.';
  }

  @override
  String get shosetsuInstallRequestFailed => 'Permintaan gagal.';

  @override
  String get shosetsuInstallTooManyRedirects => 'Terlalu banyak pengalihan.';

  @override
  String nuvioScrapersCount(int count) {
    return '$count scraper';
  }

  @override
  String get stremioDirectoryTitle => 'Direktori add-on';

  @override
  String get stremioDirectoryBrowse => 'Jelajahi direktori add-on';

  @override
  String get stremioDirectoryNote =>
      'Daftar add-on terdokumentasi yang bisa dicari. Tidak ada yang terpasang atau diambil sampai kamu mengetuk add-on atau tombol Periksa-nya. Badge bertanda diduga berasal dari nama saja dan belum terverifikasi.';

  @override
  String get stremioDirectorySearchHint => 'Cari nama atau host';

  @override
  String stremioDirectoryCount(int count) {
    return '$count add-on';
  }

  @override
  String get stremioDirectoryEmpty => 'Direktori add-on kosong.';

  @override
  String get stremioDirectoryNoResults =>
      'Tidak ada add-on yang cocok dengan pencarian atau filtermu.';

  @override
  String get stremioDirectoryLoadFailed =>
      'Direktori add-on tidak bisa dimuat. Menambah add-on lewat URL tetap bisa.';

  @override
  String get stremioDirectoryChipIndonesia => 'Indonesia (dari nama)';

  @override
  String get stremioDirectoryChipSubtitles => 'Subtitle (dari nama)';

  @override
  String get stremioDirectoryBadgeRecommended => 'Disarankan';

  @override
  String get stremioDirectoryBadgeAdult => '18+';

  @override
  String get stremioDirectoryBadgeAdultSuspected => '18+ (diduga)';

  @override
  String get stremioDirectoryBadgeP2p => 'P2P';

  @override
  String get stremioDirectoryBadgeP2pSuspected => 'P2P (diduga)';

  @override
  String get stremioDirectoryBadgeConfig => 'Perlu konfigurasi';

  @override
  String get stremioDirectoryBadgeConfigSuspected =>
      'Perlu konfigurasi (diduga)';

  @override
  String get stremioDirectoryBadgeOutdated => 'Usang (dari nama)';

  @override
  String get stremioDirectoryCheck => 'Periksa';

  @override
  String get stremioDirectoryPlaceholderTitle => 'Konfigurasi placeholder';

  @override
  String get stremioDirectoryPlaceholderBody =>
      'URL terdokumentasi add-on ini berisi konfigurasi placeholder kosong, jadi mungkin tidak jalan sampai kamu mengonfigurasinya di halaman pengaturan add-on itu sendiri. Tetap pasang?';

  @override
  String get stremioDirectoryInstallAnyway => 'Tetap pasang';

  @override
  String get suggestedKindAnimeManga => 'Anime & manga';

  @override
  String get seanimeExtensions => 'Ekstensi Seanime';

  @override
  String get seanimeAddMarketplace => 'Tambah marketplace';

  @override
  String get seanimeMarketplaceUrl => 'URL marketplace atau manifest';

  @override
  String get seanimePrivacyNote =>
      'Ekstensi Seanime adalah kode pihak ketiga. Hanya provider online-stream dan manga yang didukung; entri torrent, plugin, dan custom-source disaring keluar. Ekstensi hanya berjalan saat kamu menyalakannya, melihat judul yang kamu cari, putar, atau baca, dan dapat menghubungi servernya sendiri. Konten 18+ tidak selalu ditandai. Hanya nyalakan ekstensi yang kamu percaya.';

  @override
  String get seanimeExtensionsEnabled => 'Aktifkan ekstensi Seanime';

  @override
  String get seanimeNoRepositories =>
      'Belum ada marketplace. Tambahkan satu untuk memulai.';

  @override
  String get seanimeRepositoryAdded => 'Marketplace ditambahkan';

  @override
  String get seanimeRepositoryRemoved => 'Marketplace dihapus';

  @override
  String get seanimeRepositoryRefreshed => 'Marketplace diperbarui';

  @override
  String get seanimeRequestFailed => 'Permintaan Seanime gagal';

  @override
  String seanimeExtensionsCount(int count) {
    return '$count ekstensi';
  }

  @override
  String seanimeFilteredCount(int count) {
    return '$count tidak didukung (torrent/plugin/custom-source)';
  }

  @override
  String seanimeHiddenNsfwCount(int count) {
    return '$count disembunyikan (toggle 18+ mati)';
  }

  @override
  String get seanimeOnlineStream => 'Stream online';

  @override
  String get seanimeConfigure => 'Konfigurasi ekstensi';

  @override
  String get seanimeNeedsConfig => 'Butuh konfigurasi';

  @override
  String get seanimeUnsupportedLanguage => 'Bahasa tidak didukung';

  @override
  String get shosetsuExtensions => 'Ekstensi Shosetsu';

  @override
  String get shosetsuAddRepository => 'Tambah repositori';

  @override
  String get shosetsuRepositoryUrl => 'URL dasar repositori';

  @override
  String get shosetsuPrivacyNote =>
      'Ekstensi Shosetsu adalah kode Lua pihak ketiga. Ekstensi hanya berjalan saat kamu menyalakannya, melihat novel yang kamu jelajahi dan baca, dan dapat menghubungi servernya sendiri. Konten 18+ tidak ditandai di repositori Shosetsu, dan sebagian ekstensi tidak membawa hash integritas untuk diverifikasi. Hanya nyalakan ekstensi yang kamu percaya.';

  @override
  String get shosetsuExtensionsEnabled => 'Aktifkan ekstensi Shosetsu';

  @override
  String get shosetsuNoRepositories =>
      'Belum ada repositori. Tambahkan satu untuk mulai.';

  @override
  String get shosetsuRepositoryAdded => 'Repositori ditambahkan';

  @override
  String get shosetsuRepositoryRemoved => 'Repositori dihapus';

  @override
  String get shosetsuRepositoryRefreshed => 'Repositori disegarkan';

  @override
  String get shosetsuRequestFailed => 'Permintaan Shosetsu gagal';

  @override
  String shosetsuExtensionsCount(int count) {
    return '$count ekstensi';
  }

  @override
  String shosetsuHiddenNsfwCount(int count) {
    return '$count tersembunyi (toggle 18+ mati)';
  }

  @override
  String get shosetsuConfigure => 'Atur ekstensi';

  @override
  String get shosetsuNeedsConfig => 'Punya pengaturan';

  @override
  String shosetsuUnsupportedLibVer(String libVer) {
    return 'Butuh library Shosetsu $libVer';
  }

  @override
  String get shosetsuStaleIndex =>
      'Menampilkan indeks tersimpan — gagal menyegarkan';

  @override
  String get dexTrustTitle => 'Verifikasi ekstensi';

  @override
  String dexTrustFirstInstall(String name) {
    return '$name belum pernah diverifikasi di perangkat ini. Repositorinya tidak menyatakan penandatangan atau hash untuk diperiksa, jadi instalasi mencatat sidik jarinya sekarang dan perubahan berikutnya akan dipertanyakan.';
  }

  @override
  String dexTrustSignerChanged(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name kini ditandatangani penandatangan berbeda dari yang pernah Anda terima (versi $oldVersion ke $newVersion). Lanjutkan hanya bila Anda memang mengharapkan penerbit berganti.';
  }

  @override
  String dexTrustSignerMissing(String name) {
    return 'Penandatangan $name tidak bisa dibaca, jadi kontinuitas dengan versi yang pernah Anda terima tidak bisa dibuktikan.';
  }

  @override
  String dexTrustUnsignedUpdate(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name tidak punya penandatangan untuk diperiksa, dan filenya berubah pada update ini (versi $oldVersion ke $newVersion). Menerima akan mencatat sidik jari baru.';
  }

  @override
  String dexTrustHashChangedUpdate(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name berubah pada update ini (versi $oldVersion ke $newVersion). Repositorinya tidak membuktikan file baru, jadi menerima akan mencatat sidik jari baru.';
  }

  @override
  String dexTrustLegacy(String name) {
    return '$name terpasang sebelum verifikasi ada dan belum pernah diverifikasi di perangkat ini. Ekstensi ini tidak dimuat sampai Anda menerimanya di sini.';
  }

  @override
  String dexTrustHashMismatch(String name) {
    return 'File $name di perangkat ini tidak lagi cocok dengan sidik jari yang pernah Anda terima. File tidak dimuat sampai Anda menerima file yang berubah di sini.';
  }

  @override
  String get dexTrustFullAccess =>
      'Ekstensi berjalan dengan akses penuh di dalam aplikasi. Verifikasi hanya membuktikan kontinuitas, bukan bahwa ekstensi itu baik.';

  @override
  String get dexTrustPermissions => 'Izin yang dinyatakan:';

  @override
  String get dexTrustNoPermissions =>
      'Tidak ada izin yang dinyatakan yang bisa dibaca untuk ekstensi ini.';

  @override
  String dexTrustFileHash(String hash) {
    return 'Sidik jari file: $hash';
  }

  @override
  String dexTrustSigner(String hash) {
    return 'Sidik jari penandatangan: $hash';
  }

  @override
  String dexTrustRepo(String repo) {
    return 'Repositori: $repo';
  }

  @override
  String get dexTrustAccept => 'Percaya dan pasang';

  @override
  String get dexTrustRefusedHash =>
      'Diblokir: file yang diunduh tidak cocok dengan sidik jari yang dinyatakan repositorinya.';

  @override
  String get dexTrustRefusedSigner =>
      'Diblokir: ekstensi ini tidak ditandatangani penandatangan yang dinyatakan repositorinya.';

  @override
  String get dexTrustRefusedDowngrade =>
      'Diblokir: menurunkan ekstensi ke versi lebih lama tidak diizinkan.';

  @override
  String get dexTrustRefusedUnreadable =>
      'Diblokir: file ekstensi tidak bisa dibaca atau diverifikasi.';

  @override
  String get dexTrustRefusedGeneric =>
      'Diblokir gerbang kepercayaan ekstensi. Versi sebelumnya dipertahankan.';

  @override
  String get dexQuarantineTitle => 'Ekstensi perlu verifikasi';

  @override
  String get dexQuarantineBody =>
      'Ekstensi ini ada di perangkat ini tetapi tidak dimuat sampai Anda memverifikasi masing-masing.';

  @override
  String get dexQuarantineVerify => 'Verifikasi';

  @override
  String get dexVerifying => 'Memverifikasi ekstensi…';

  @override
  String get dexTrustUpdateDeferred =>
      'Beberapa update ekstensi perlu verifikasi Anda di Sumber sebelum bisa terpasang.';

  @override
  String get dexQuarantineReasonLegacy =>
      'Terpasang sebelum verifikasi ada; tidak dimuat sampai Anda menerimanya.';

  @override
  String get dexQuarantineReasonHashMismatch =>
      'File berubah sejak Anda menerimanya; tidak dimuat sampai Anda menerima perubahan itu.';

  @override
  String get dexQuarantineReasonSignerChanged =>
      'Ditandatangani penandatangan berbeda dari yang Anda terima; tidak dimuat sampai Anda menerimanya.';

  @override
  String get dexQuarantineReasonSignerMissing =>
      'Penandatangannya tidak terbaca, jadi kontinuitas tidak bisa dibuktikan; tidak dimuat sampai Anda menerimanya.';

  @override
  String get dexQuarantineReasonUnreadable =>
      'File ini tidak bisa dibaca atau diverifikasi, jadi tidak bisa dimuat. Copot lalu pasang ulang dari repositorinya.';

  @override
  String get dexQuarantineReasonCorrupt =>
      'Catatan verifikasi tidak bisa dibaca; tidak dimuat sampai Anda menerimanya lagi.';

  @override
  String get indexCacheStale =>
      'Menampilkan salinan tersimpan — gagal memperbarui';

  @override
  String get updateCheckUnknown =>
      'Gagal memeriksa pembaruan — menampilkan informasi tersimpan';

  @override
  String get stremioBadgeConfigurationRequired => 'Perlu penyiapan';

  @override
  String get kotatsu => 'Kotatsu';

  @override
  String get addKotatsuRepo => 'Tambah repo Kotatsu';

  @override
  String get pasteRepoBaseUrlKotatsu =>
      'Tempel URL dasar repo — aplikasi menemukan index.min.json-nya sendiri. Tautan langsung ke index.min.json juga bisa.';

  @override
  String get kotatsuUnsupportedRepo =>
      'Bentuk repositori Kotatsu tidak didukung. Hanya indeks plugin JAR klasik (index.min.json berisi entri plugin) yang didukung.';

  @override
  String get kotatsuRepoLoadFailed => 'Repositori ini tidak bisa dimuat.';

  @override
  String get kotatsuInstallFailed =>
      'Plugin ini tidak bisa dipasang. Versi sebelumnya dipertahankan.';

  @override
  String kotatsuInstalledSources(int n) {
    return 'Plugin terpasang: $n sumber. Aktifkan yang diinginkan di Terpasang.';
  }

  @override
  String kotatsuEntrySummary(String version, int manga, int novel) {
    return 'v$version · $manga sumber manga · $novel novel (dilewati)';
  }

  @override
  String get kotatsuNoRepos =>
      'Belum ada repo Kotatsu.\nKetuk \"Tambah repo Kotatsu\" untuk menambah.';

  @override
  String get kotatsuNoInstalled => 'Tidak ada sumber Kotatsu terpasang.';

  @override
  String get hayaseExtensions => 'Ekstensi Hayase';

  @override
  String get hayaseAddIndex => 'Tambah indeks';

  @override
  String get hayaseIndexUrl => 'URL indeks Hayase';

  @override
  String get hayasePrivacyNote =>
      'Ekstensi Hayase adalah kode pihak ketiga yang mencari rilis torrent. Hanya ekstensi torrent yang didukung; entri NZB, subtitle, dan WebSeed disaring keluar. Ekstensi hanya jalan saat kamu menyalakannya, melihat judul yang kamu cari dan putar, dan dapat menghubungi servernya sendiri. Pemutaran torrent bersifat peer-to-peer dan butuh peringatan privasi diterima dulu. Konten 18+ tidak selalu ditandai. Hanya aktifkan ekstensi yang kamu percaya.';

  @override
  String get hayaseExtensionsEnabled => 'Aktifkan ekstensi Hayase';

  @override
  String get hayaseNoRepositories =>
      'Belum ada indeks. Tambahkan satu untuk memulai.';

  @override
  String get hayaseRepositoryAdded => 'Indeks ditambahkan';

  @override
  String get hayaseRepositoryRemoved => 'Indeks dihapus';

  @override
  String get hayaseRepositoryRefreshed => 'Indeks disegarkan';

  @override
  String get hayaseRequestFailed => 'Permintaan Hayase gagal';

  @override
  String hayaseExtensionsCount(int count) {
    return '$count ekstensi';
  }

  @override
  String hayaseFilteredCount(int count) {
    return '$count tidak didukung (NZB/subtitle/WebSeed)';
  }

  @override
  String hayaseHiddenNsfwCount(int count) {
    return '$count disembunyikan (toggle 18+ mati)';
  }

  @override
  String get hayaseAndroidOnly =>
      'Pemutaran dan unduhan torrent butuh mesin torrent Android, yang tidak ada di platform ini. Indeks dan ekstensi bisa dikelola di sini, tetapi sumber Hayase tidak akan tampil atau bisa diputar di perangkat ini.';

  @override
  String hayaseCredentialOptions(int count) {
    return '$count opsi kredensial diabaikan';
  }

  @override
  String get torrentPrivacyTitle => 'Privasi peer-to-peer';

  @override
  String get torrentPrivacyBody =>
      'Torrent terhubung langsung ke orang lain (peer). Alamat IP kamu akan terlihat oleh peer, tracker, dan DHT, dan perangkatmu mengunggah potongan selama torrent diputar atau diunduh. Menghentikan pemutaran, menjeda atau membatalkan unduhan, mematikan peer-to-peer, atau berganti profil menutup koneksi; tidak ada seeding di latar sesudahnya. Unduhan yang terputus karena aplikasi ditutup hanya dilanjutkan untuk profil yang sama yang mengizinkan peer-to-peer, dan unduhan yang dijeda tidak pernah lanjut sendiri. Apakah penggunaan torrent diizinkan di jaringanmu dan menurut hukum setempat adalah tanggung jawabmu. Izinkan peer-to-peer untuk profil ini?';

  @override
  String get torrentPrivacyAllow => 'Izinkan peer-to-peer';

  @override
  String get torrentPrivacyDecline => 'Tidak sekarang';

  @override
  String get torrentPrivacyAllowed => 'Peer-to-peer diizinkan untuk profil ini';

  @override
  String get torrentPrivacyOff => 'Peer-to-peer mati untuk profil ini';

  @override
  String get torrentClearCache => 'Bersihkan cache torrent';

  @override
  String get torrentCacheCleared => 'Cache torrent dibersihkan';

  @override
  String get suggestedKindMusic => 'Musik';

  @override
  String get echoExtensions => 'Ekstensi Echo';

  @override
  String get echoMusicExtensions => 'Ekstensi musik';

  @override
  String get echoMusicExtensionsAndroidOnly =>
      'Ekstensi musik (khusus Android)';

  @override
  String get echoAddIndex => 'Tambah indeks';

  @override
  String get echoIndexUrl => 'URL indeks Echo';

  @override
  String get echoPrivacyNote =>
      'Ekstensi Echo adalah kode Android pihak ketiga dengan akses penuh ke aplikasi. Hanya ekstensi musik yang didukung; tracker, pengunduh, dan entri bukan musik disaring. Ekstensi hanya diunduh saat Anda menyalakannya, setelah konfirmasi kepercayaan, dan melihat lagu yang Anda cari dan putar. Tidak ada login dan tidak ada kredensial yang diberikan ke ekstensi, jadi ekstensi yang butuh akun mungkin tidak bisa memutar. Konten 18+ tidak selalu ditandai. Hanya aktifkan ekstensi yang Anda percaya. Ekstensi lirik juga didukung; mengetuk Lirik mengirim lagu yang diputar ke ekstensi lirik yang Anda aktifkan.';

  @override
  String get echoExtensionsEnabled => 'Aktifkan ekstensi Echo';

  @override
  String get echoNoRepositories =>
      'Belum ada indeks. Tambahkan satu untuk memulai.';

  @override
  String get echoRepositoryAdded => 'Indeks ditambahkan';

  @override
  String get repositoryAlreadyInProfile =>
      'Repositori ini sudah ada di profil Anda.';

  @override
  String get removeRepositoryLastOwner =>
      'Ini profil terakhir yang memakai repositori ini, jadi repositori akan dihapus dari perangkat ini dan ekstensi terpasangnya akan dilepas.';

  @override
  String get removeRepositoryOtherProfilesKeep =>
      'Profil lain masih memakai repositori ini, jadi repositori dan ekstensi terpasangnya tetap di perangkat ini untuk mereka.';

  @override
  String get echoRepositoryRemoved => 'Indeks dihapus';

  @override
  String get echoRepositoryRefreshed => 'Indeks diperbarui';

  @override
  String get echoRequestFailed => 'Permintaan Echo gagal';

  @override
  String get stremioRequestFailed => 'Permintaan Stremio gagal';

  @override
  String echoExtensionsCount(int count) {
    return '$count ekstensi';
  }

  @override
  String echoFilteredCount(int count) {
    return '$count tidak didukung (tracker/lainnya/bukan musik)';
  }

  @override
  String echoHiddenNsfwCount(int count) {
    return '$count disembunyikan (toggle 18+ mati)';
  }

  @override
  String get echoAndroidOnly =>
      'Ekstensi Echo adalah kode Android dan tidak dapat berjalan di platform ini. Indeks dapat dikelola di sini, tetapi ekstensi tidak akan terpasang atau memutar di perangkat ini.';

  @override
  String get echoSearchTracks => 'Cari lagu';

  @override
  String get echoLyrics => 'Lirik';

  @override
  String get echoLyricsLoading => 'Memuat lirik…';

  @override
  String get echoLyricsNone => 'Lirik tidak ditemukan untuk lagu ini.';

  @override
  String get echoSearchHint => 'Lagu atau artis';

  @override
  String get echoNoTracks => 'Belum ada lagu. Cari dengan ekstensi aktif.';

  @override
  String get echoNoActiveExtensions =>
      'Tidak ada ekstensi Echo aktif. Tambah indeks dan nyalakan satu di bawah.';

  @override
  String get echoInstalled => 'terpasang';

  @override
  String get echoUpdateExtension => 'Perbarui ekstensi';

  @override
  String get echoBrowseCatalog => 'Jelajahi katalog';

  @override
  String get echoCatalogUnavailable =>
      'Katalog tidak tersedia untuk profil ini.';

  @override
  String get echoCatalogUnsupported =>
      'Ekstensi ini tidak punya katalog untuk dijelajahi.';

  @override
  String get echoCatalogEmpty => 'Belum ada apa-apa di sini.';

  @override
  String get echoPlayAll => 'Putar semua';

  @override
  String get echoRadio => 'Radio';

  @override
  String get echoKindTrack => 'Lagu';

  @override
  String get echoKindAlbum => 'Album';

  @override
  String get echoKindArtist => 'Artis';

  @override
  String get echoKindPlaylist => 'Playlist';

  @override
  String get echoLibrary => 'Pustaka musik';

  @override
  String get echoFavorites => 'Favorit';

  @override
  String get echoPlaylists => 'Playlist';

  @override
  String get echoHistory => 'Riwayat dengar';

  @override
  String get echoNoFavorites => 'Belum ada favorit. Ketuk hati pada lagu.';

  @override
  String get echoNoPlaylists => 'Belum ada playlist.';

  @override
  String get echoNoHistory => 'Belum ada yang diputar.';

  @override
  String get echoCreatePlaylist => 'Playlist baru';

  @override
  String get echoPlaylistName => 'Nama playlist';

  @override
  String get echoAddToPlaylist => 'Tambah ke playlist';

  @override
  String get echoPlayNext => 'Putar berikutnya';

  @override
  String get echoAddToQueue => 'Tambah ke antrean';

  @override
  String get echoQueue => 'Antrean';

  @override
  String get echoShuffle => 'Acak';

  @override
  String get echoRepeatOff => 'Ulang mati';

  @override
  String get echoRepeatAll => 'Ulang semua';

  @override
  String get echoRepeatOne => 'Ulang satu';

  @override
  String get echoClearHistory => 'Hapus riwayat';

  @override
  String get echoClearUpcoming => 'Hapus antrean berikutnya';

  @override
  String get echoRemoveFromQueue => 'Hapus dari antrean';

  @override
  String get echoDeletePlaylist => 'Hapus playlist';

  @override
  String get echoRenamePlaylist => 'Ganti nama playlist';

  @override
  String get echoAddFavorite => 'Tambah ke favorit';

  @override
  String get echoRemoveFavorite => 'Hapus dari favorit';

  @override
  String get echoLibraryIncognito =>
      'Mode penyamaran aktif: riwayat dengar tidak dicatat dan simpanan pustaka dibuang.';

  @override
  String get echoLibrarySaveFailed => 'Tidak bisa menyimpan ke pustaka musik.';

  @override
  String get echoRemoveFromPlaylist => 'Hapus dari playlist';

  @override
  String get echoNowPlaying => 'Sedang diputar';

  @override
  String get echoOpenPlayer => 'Buka pemutar';

  @override
  String get echoResolving => 'Memuat lagu…';

  @override
  String get echoPlaybackError => 'Lagu ini tidak dapat diputar.';

  @override
  String get echoSeekBack => 'Mundur 10 detik';

  @override
  String get echoSeekForward => 'Maju 10 detik';

  @override
  String get echoLyricsNotFound =>
      'Lirik sinkron tidak ditemukan untuk trek ini.';

  @override
  String get echoLyricsRateLimited =>
      'Pencarian lirik dibatasi. Coba lagi nanti.';

  @override
  String get echoLyricsUnavailable => 'Lirik tidak tersedia saat ini.';

  @override
  String get echoLyricsKaraoke => 'Karaoke';

  @override
  String get echoVisualizer => 'Visualizer';

  @override
  String get echoSmartQueue => 'Antrean pintar';

  @override
  String get echoUpNext => 'Berikutnya dalam antrean';

  @override
  String get echoPreviouslyPlayed => 'Sudah diputar';

  @override
  String get echoMoveUp => 'Pindah ke atas';

  @override
  String get echoMoveDown => 'Pindah ke bawah';

  @override
  String get echoCurrentTrack => 'Lagu saat ini';

  @override
  String echoQueuePosition(int current, int total) {
    return '$current dari $total';
  }

  @override
  String get echoPrevious => 'Sebelumnya';

  @override
  String get echoStop => 'Berhenti';

  @override
  String get statistics => 'Statistik';

  @override
  String get statisticsSubtitle => 'Wrapped lokal kamu';

  @override
  String statsSinceRecording(String date) {
    return 'Sejak pencatatan dimulai $date';
  }

  @override
  String get statsLocalOnly =>
      'Tersimpan hanya di perangkat ini. Tidak ada yang dikirim atau disinkronkan.';

  @override
  String get statsPeriodMonth => 'Bulan';

  @override
  String get statsPeriodYear => 'Tahun';

  @override
  String get statsPeriodAll => 'Semua';

  @override
  String get statsRecordedTime => 'Waktu tercatat';

  @override
  String get statsEstimatedTime => 'Waktu estimasi';

  @override
  String get statsUnknownDuration => 'Selesai, durasi tidak diketahui';

  @override
  String statsEpisodesFinished(int count) {
    return 'Episode selesai: $count';
  }

  @override
  String statsChaptersFinished(int count) {
    return 'Chapter selesai: $count';
  }

  @override
  String statsPagesRead(int count) {
    return 'Halaman dibaca: $count';
  }

  @override
  String statsCurrentStreak(int count) {
    return 'Streak berjalan (hari): $count';
  }

  @override
  String statsLongestStreak(int count) {
    return 'Streak terpanjang (hari): $count';
  }

  @override
  String get statsTopGenre => 'Genre teratas';

  @override
  String statsGenreCoverage(int percent) {
    return 'Genre diketahui untuk $percent% waktu tercatat';
  }

  @override
  String get statsTopFormat => 'Format teratas';

  @override
  String get statsTopTitle => 'Judul teratas';

  @override
  String get statsNoGenreData => 'Belum diketahui';

  @override
  String get statsEmpty =>
      'Belum ada aktivitas tercatat. Tonton atau baca sesuatu dan akan muncul di sini.';

  @override
  String get statsEmptyPeriod =>
      'Tidak ada aktivitas tercatat pada periode ini.';

  @override
  String get statsLegacyTitle => 'Riwayat di perangkat ini';

  @override
  String statsLegacyBody(int watch, int read) {
    return '$watch judul ditonton dan $read judul dibaca ada di riwayatmu, termasuk judul dari sebelum pencatatan dimulai. Waktu lama tidak bisa direkonstruksi, jadi tidak ditambahkan ke angka di atas.';
  }

  @override
  String get statsDownloadsDeferred =>
      'Unduhan belum termasuk: unduhan milik seluruh perangkat, bukan satu profil.';

  @override
  String get statsShareWrapped => 'Bagikan Wrapped';

  @override
  String get statsWrappedTitle => 'Hutatsu Wrapped saya';

  @override
  String statsInvalidEntries(int count) {
    return '$count catatan tidak terbaca dilewati.';
  }

  @override
  String statsDurationSeconds(int count) {
    return '$count dtk';
  }

  @override
  String statsDurationMinutes(int count) {
    return '$count mnt';
  }

  @override
  String statsDurationHoursMinutes(int hours, int minutes) {
    return '$hours jam $minutes mnt';
  }

  @override
  String get statsRecordedCaveat =>
      'Waktu tercatat menghitung detik konten: pemutaran hingga 2x dihitung penuh, pemutaran lebih cepat dihitung paling banyak dua kali waktu nyata secara total di semua judul, dan lompatan (seek) tidak dihitung. Waktu manga diperkirakan 20 detik per halaman, paling banyak satu halaman terhitung per dua detik secara total.';

  @override
  String get statsSharePeriodMonth => 'Periode: bulan ini';

  @override
  String get statsSharePeriodYear => 'Periode: tahun ini';

  @override
  String get statsSharePeriodAll => 'Periode: seluruh waktu tercatat';

  @override
  String statsCurrentStreakAllTime(int count) {
    return 'Runtutan saat ini, sepanjang waktu (hari): $count';
  }

  @override
  String statsLongestStreakAllTime(int count) {
    return 'Runtutan terpanjang, sepanjang waktu (hari): $count';
  }

  @override
  String get smartDownloads => 'Unduh pintar';

  @override
  String get smartDownloadsSubtitle =>
      'Otomatis siapkan episode atau chapter berikutnya dari judul yang kamu ikuti, hanya untuk profil ini.';

  @override
  String smartNextCount(int count) {
    return 'Siapkan $count berikutnya';
  }

  @override
  String get smartWifiOnly => 'Wi-Fi saja';

  @override
  String get smartWifiOnlySubtitle =>
      'Unduh pintar hanya mulai di jaringan tanpa kuota. Unduhan yang sudah berjalan tidak dihentikan bila jaringan berubah.';

  @override
  String get smartStorageCap => 'Batas penyimpanan pintar';

  @override
  String get smartNoCap => 'Tanpa batas';

  @override
  String smartCapGb(int gb) {
    return '$gb GB';
  }

  @override
  String smartPoolUsage(String used, String cap) {
    return 'Unduhan pintar: $used dari $cap (unduhan manual tidak dihitung)';
  }

  @override
  String smartPoolUsageNoCap(String used) {
    return 'Unduhan pintar: $used (unduhan manual tidak dihitung)';
  }

  @override
  String get smartDeleteFinished => 'Hapus setelah selesai';

  @override
  String get smartDeleteFinishedSubtitle =>
      'Hapus unduhan pintar setelah kamu selesai menonton/membacanya. Unduhan yang dipin dan manual tidak pernah dihapus otomatis.';

  @override
  String get smartWaitingWifi => 'Menunggu Wi-Fi';

  @override
  String get smartStorageFull =>
      'Penyimpanan pintar penuh — hapus manual atau naikkan batas. Unduhan manual tetap bisa.';

  @override
  String get smartUnknownSize =>
      'Sebagian unduhan pintar ukurannya belum diketahui (folder khusus), jadi unduhan pintar baru ditahan sampai ukurannya diketahui. Hapus unduhan yang ukurannya belum diketahui untuk melepas tahanannya.';

  @override
  String get smartBudget => 'Budget penyimpanan unduhan';

  @override
  String smartBudgetUsage(String used, String budget, String remaining) {
    return 'Semua unduhan: $used dari $budget (sisa $remaining, unduhan manual ikut dihitung)';
  }

  @override
  String smartBudgetUsageNoLimit(String used) {
    return 'Semua unduhan: $used (unduhan manual ikut dihitung)';
  }

  @override
  String smartBudgetUnknown(int count) {
    return '$count ukurannya belum diketahui';
  }

  @override
  String get smartBudgetExceeded =>
      'Budget unduhan tercapai — unduhan pintar ditahan. Hapus sendiri atau naikkan budget; tidak ada yang dihapus otomatis. Unduhan manual tetap bisa.';

  @override
  String get smartBudgetUnknownSize =>
      'Sebagian unduhan ukurannya belum diketahui, jadi unduhan pintar ditahan sampai ukurannya diketahui atau budget dimatikan. Unduhan manual tetap bisa. Hapus unduhan yang ukurannya belum diketahui untuk melepas tahanannya.';

  @override
  String get smartCapCorrupt =>
      'Batas penyimpanan pintar tersimpan tidak bisa dibaca, jadi unduhan pintar ditahan. Pakai tombol − / + untuk memasang batas baru atau mematikannya. Unduhan manual tetap bisa.';

  @override
  String get smartBudgetCorrupt =>
      'Budget unduhan tersimpan tidak bisa dibaca, jadi unduhan pintar ditahan. Pakai tombol − / + untuk memasang budget baru atau mematikannya. Unduhan manual tetap bisa.';

  @override
  String get smartLimitsNote =>
      'Berjalan saat aplikasi terbuka. Chapter diunduh satu per satu di latar depan. Sumber torrent dan DASH mengikuti batas yang sama seperti unduhan manual.';

  @override
  String get smartPin => 'Pin (simpan)';

  @override
  String get smartUnpin => 'Lepas pin';

  @override
  String get transferTitle => 'Pindah ke perangkat lain';

  @override
  String get transferSubtitle =>
      'Library, riwayat, dan profil lewat Wi-Fi rumah';

  @override
  String get transferReceiveHere => 'Terima di perangkat ini';

  @override
  String get transferSendFromHere => 'Kirim dari perangkat ini';

  @override
  String get transferSendToDevice => 'Kirim ke perangkat yang menampilkan QR';

  @override
  String get transferReceiveFromDevice =>
      'Terima dari perangkat yang menampilkan QR';

  @override
  String get transferChooseProfile => 'Profil yang dikirim';

  @override
  String get transferSourcesNote =>
      'Ekstensi dan sumber tidak ikut pindah. Pasang lagi di perangkat baru. Login dan token tidak pernah pindah.';

  @override
  String get transferIncognitoNote =>
      'Incognito aktif. Riwayat lama tetap akan dikirim bila dilanjutkan.';

  @override
  String get transferScanQr => 'Pindai kode QR';

  @override
  String get transferShowQrHint =>
      'Di perangkat lain, buka Pindah ke perangkat lain lalu pindai kode ini.';

  @override
  String transferExpiresIn(int seconds) {
    return 'Kode kedaluwarsa dalam $seconds detik';
  }

  @override
  String get transferWaiting => 'Menunggu perangkat lain…';

  @override
  String get transferSasTitle => 'Periksa kode';

  @override
  String transferSasBody(String peer) {
    return 'Kedua perangkat harus menampilkan kode yang sama. Terhubung ke $peer.';
  }

  @override
  String get transferSasMatch => 'Kode sama';

  @override
  String get transferSasReject => 'Kode tidak sama';

  @override
  String get transferPreviewTitle => 'Tinjau sebelum pindah';

  @override
  String transferPreviewNew(int count) {
    return '$count item baru';
  }

  @override
  String transferPreviewUpdated(int count) {
    return '$count diperbarui riwayat lebih baru';
  }

  @override
  String transferPreviewExisting(int count) {
    return '$count sudah ada di sini';
  }

  @override
  String transferPreviewConflicts(int count) {
    return '$count konflik dibiarkan seperti di sini';
  }

  @override
  String transferPreviewRejected(int count) {
    return '$count item ditolak';
  }

  @override
  String transferPreviewSettings(int count) {
    return '$count pengaturan berbeda';
  }

  @override
  String get transferApplySettings => 'Terapkan juga pengaturan yang berbeda';

  @override
  String get transferTargetProfile => 'Masukkan item ke profil';

  @override
  String transferCreateProfile(String name) {
    return 'Buat profil $name';
  }

  @override
  String get transferProfileNoPin =>
      'Profil pindahan datang tanpa PIN. Kunci lagi di perangkat ini bila mau.';

  @override
  String get transferCommit => 'Pindahkan item ke sini';

  @override
  String get transferCancel => 'Batal';

  @override
  String transferWorking(int done, int total) {
    return 'Memindahkan… $done/$total';
  }

  @override
  String get transferDone =>
      'Selesai. Item digabung; tidak ada yang dihapus di sini.';

  @override
  String get transferDoneAlready =>
      'Sudah pernah dipindah. Tidak ada yang diterapkan dua kali.';

  @override
  String get transferFailed => 'Pindahan gagal. Tidak ada yang berubah.';

  @override
  String get transferErrorExpired =>
      'Kode pindahan ini kedaluwarsa atau sudah dipakai. Buat kode QR baru.';

  @override
  String get transferErrorRefused =>
      'Pindahan ditolak. Tidak ada yang berubah.';

  @override
  String get transferErrorTimeout =>
      'Pindahan kehabisan waktu. Tidak ada yang berubah.';

  @override
  String get transferErrorBadQr =>
      'Kode QR itu tidak cocok. Buat kode QR baru.';

  @override
  String get transferErrorUpdate =>
      'Perbarui Hutatsu di kedua perangkat untuk memindahkan data.';

  @override
  String get transferErrorTooLarge =>
      'Library ini terlalu besar untuk dipindah dalam satu kali pindahan.';

  @override
  String get transferErrorDisconnected =>
      'Perangkat lain terputus. Tidak ada yang berubah.';

  @override
  String get transferErrorNoNetwork => 'Hubungkan perangkat ini ke Wi-Fi dulu.';

  @override
  String get transferNothing => 'Tidak ada yang baru untuk dipindah.';

  @override
  String transferDirectionSend(String peer) {
    return 'Mengirim ke $peer';
  }

  @override
  String transferDirectionReceive(String peer) {
    return 'Menerima dari $peer';
  }

  @override
  String get transferCommitting =>
      'Menyimpan di perangkat ini… Langkah ini tidak bisa dibatalkan.';

  @override
  String get transferErrorAdoptFailed =>
      'Item tersimpan, tetapi profil tidak bisa ditambahkan. Mulai ulang aplikasi dan periksa profilmu.';

  @override
  String get transferGuestBucketNote =>
      'Kamu belum masuk: item masuk ke data tamu di perangkat ini, dan tidak ada profil akun yang dibuat.';

  @override
  String transferPreviewAdultRejected(int count) {
    return '$count item dewasa ditolak untuk profil Anak';
  }

  @override
  String transferPreviewSenderKids(String value) {
    return 'Profil pengirim Anak: $value';
  }

  @override
  String transferPreviewTargetKids(String value) {
    return 'Profil tujuan Anak: $value';
  }

  @override
  String get transferErrorPreviewStale =>
      'Data di perangkat ini berubah saat pratinjau. Tidak ada yang diubah; mulai transfer lagi.';

  @override
  String get transferPairNote =>
      'Satu perangkat menampilkan kode QR dan perangkat lain memindainya dengan kamera HP. TV-ke-TV dan desktop tidak didukung.';

  @override
  String get smartCollections => 'Koleksi cerdas';

  @override
  String get newSmartCollection => 'Koleksi cerdas baru';

  @override
  String get editSmartCollection => 'Ubah koleksi cerdas';

  @override
  String get smartCollectionNameHint => 'mis. Aksi belum ditonton';

  @override
  String get smartLocalOnlyNote =>
      'Koleksi cerdas hanya ada di perangkat ini untuk profil ini. Koleksi ini tidak tersinkron ke akunmu.';

  @override
  String get smartMatchAll => 'Cocok semua aturan';

  @override
  String get smartMatchAny => 'Cocok aturan mana pun';

  @override
  String get smartAddRule => 'Tambah aturan';

  @override
  String get smartNoRules =>
      'Belum ada aturan. Koleksi tanpa aturan tidak cocok dengan apa pun — tambah aturan untuk mengisinya.';

  @override
  String get smartRuleGenre => 'Genre';

  @override
  String get smartRuleWatchStatus => 'Status saya';

  @override
  String get smartRulePublicationStatus => 'Status publikasi';

  @override
  String get smartRuleCatalogueScore => 'Skor katalog (0-100)';

  @override
  String get smartRuleUserScore => 'Skor saya';

  @override
  String get smartRuleYear => 'Tahun rilis';

  @override
  String get smartRuleSource => 'Sumber';

  @override
  String get smartRuleSavedFrom => 'Disimpan dari';

  @override
  String get smartRuleMediaType => 'Jenis';

  @override
  String get smartRuleUnwatched => 'Belum dimulai';

  @override
  String get smartRuleStaleDays => 'Tidak disentuh selama hari';

  @override
  String smartStaleSummary(int days) {
    return 'Tidak disentuh setidaknya $days hari';
  }

  @override
  String get smartGenreAnyNote =>
      'Judul cocok jika memiliki salah satu genre yang dipilih.';

  @override
  String get smartYearUnknownNote =>
      'Judul tersimpan yang tahun rilisnya diketahui bisa dinilai; judul lama tanpa tahun dihitung tidak diketahui sampai detailnya dibuka lagi. Judul yang disimpan sebelumnya, atau yang sumbernya tidak memberi tahun rilis, belum bisa dinilai aturan tahun. Judul yang baru disimpan membawa tahunnya bila sumber menyediakannya.';

  @override
  String get smartPreviewTitle => 'Pratinjau';

  @override
  String smartPreviewMatched(int count) {
    return '$count judul cocok';
  }

  @override
  String smartPreviewUnknown(int count) {
    return '$count judul tidak bisa dinilai (data kosong)';
  }

  @override
  String smartPreviewGated(int count) {
    return '$count judul dewasa disembunyikan profil ini';
  }

  @override
  String get smartPreviewEmpty =>
      'Belum ada judul yang cocok dengan aturan ini.';

  @override
  String get smartPreviewAllUnknown =>
      'Tidak ada yang cocok, dan sebagian judul tidak bisa dinilai karena datanya kosong.';

  @override
  String get smartDeleteCollection => 'Hapus koleksi cerdas';

  @override
  String smartDeleteConfirm(String name) {
    return 'Hapus $name? Judulmu tetap; hanya set aturan ini yang hilang.';
  }

  @override
  String get smartSaveFailed =>
      'Tidak bisa menyimpan. Nama mungkin sudah dipakai, atau batas tercapai.';

  @override
  String smartRuleLimit(int count) {
    return 'Maksimal $count aturan per koleksi.';
  }

  @override
  String get smartMin => 'Min';

  @override
  String get smartMax => 'Maks';

  @override
  String get smartDays => 'Hari';

  @override
  String get smartInvalidRange =>
      'Masukkan rentang yang valid (min tidak di atas maks).';

  @override
  String get smartPickValues => 'Pilih nilai';

  @override
  String get smartCustomValueHint => 'Tambah nilai sendiri';

  @override
  String get smartRemoveRule => 'Hapus aturan';

  @override
  String smartMoreTitles(int count) {
    return 'dan $count lagi';
  }

  @override
  String get smartPubOngoing => 'Berlangsung';

  @override
  String get smartPubCompleted => 'Selesai';

  @override
  String get smartPubHiatus => 'Hiatus';

  @override
  String get smartPubCancelled => 'Dibatalkan';

  @override
  String get smartPubUnknown => 'Tidak diketahui';

  @override
  String get smartTypeManga => 'Manga';

  @override
  String get smartTypeNovel => 'Novel';

  @override
  String get smartUnreadableNote =>
      'Koleksi cerdas di perangkat ini tidak dapat dibaca (mungkin dari versi yang lebih baru). Koleksi dipertahankan apa adanya; membuat atau mengubah dijeda.';

  @override
  String get smartCorruptNote =>
      'Sebagian koleksi cerdas di perangkat ini tidak dapat dibaca dan dipertahankan apa adanya. Koleksi yang tampil tetap berfungsi, dan membuat atau mengubah tidak dijeda.';

  @override
  String smartOrderTruncated(int count) {
    return '$count judul yang cocok tidak dapat dimasukkan ke urutan yang diingat (batas tercapai atau id tidak dapat dipakai).';
  }

  @override
  String get becauseYou => 'Karena Kamu…';

  @override
  String becauseYouFinished(String title, String genres) {
    return 'Karena kamu menyelesaikan $title · $genres';
  }

  @override
  String becauseYouWatching(String title, String genres) {
    return 'Karena kamu sedang menonton $title · $genres';
  }

  @override
  String becauseYouReading(String title, String genres) {
    return 'Karena kamu sedang membaca $title · $genres';
  }

  @override
  String get becauseYouToggleSubtitle =>
      'Pilihan personal dari genre yang kamu selesaikan, ikuti, atau tinggalkan, dihitung di perangkat ini.';

  @override
  String get liveActivityDownloading => 'Mengunduh';

  @override
  String get liveActivityNowPlaying => 'Sedang diputar';

  @override
  String get liveActivityPaused => 'Dijeda';

  @override
  String get liveActivityQueued => 'Menunggu unduhan';

  @override
  String liveActivityDownloadsCount(int count) {
    return '$count unduhan';
  }

  @override
  String get liveActivityShowTitles => 'Tampilkan judul di Live Activity';

  @override
  String get liveActivityShowTitlesBody =>
      'Izinkan judul yang terbukti aman di Lock Screen dan Dynamic Island iOS. Unduhan dan judul sensitif selalu generik.';

  @override
  String get liveActivityFinalizing => 'Memproses…';

  @override
  String get liveActivityStale => 'Buka Hutatsu untuk menyegarkan';

  @override
  String get liveActivityReconnect => 'Buka Hutatsu untuk menyambung lagi';

  @override
  String get liveActivityTvRemote => 'Remote TV';

  @override
  String get siriSpotlightTitle => 'Siri & Spotlight';

  @override
  String get siriSpotlightBody =>
      'Biarkan Siri dan Shortcuts melanjutkan tontonan atau mencari judul, dan indeks library kamu di Spotlight. Judul dewasa, judul yang belum terbukti aman untuk Kids, dan mode incognito tidak pernah diindeks.';

  @override
  String get spotlightInLibrary => 'Di library Hutatsu kamu';

  @override
  String get siriNothingToContinue => 'Belum ada yang bisa dilanjutkan';

  @override
  String get bgTasksTitle => 'Cek & unduh latar belakang';

  @override
  String get bgTasksBody =>
      'Biarkan iOS membangunkan Hutatsu untuk cek episode baru dan melanjutkan unduh pintar. iOS yang memutuskan apakah dan kapan ini berjalan — waktunya tidak pernah dijamin, dan tidak pernah berjalan untuk profil Kids atau incognito.';

  @override
  String get bgWifiOnlyTitle => 'Unduh latar belakang hanya Wi-Fi';

  @override
  String get bgWifiOnlyBody =>
      'Lanjutkan unduhan di latar belakang hanya lewat Wi-Fi, dan jeda saat baterai rendah atau Mode Daya Rendah.';

  @override
  String get widgetShowTitles => 'Tampilkan judul di widget';

  @override
  String get widgetShowTitlesBody =>
      'Izinkan widget lanjut menonton menampilkan judul dan sampul. Profil Kids dan judul sensitif selalu generik; incognito mengosongkannya.';

  @override
  String get widgetAddTitle => 'Tambah widget Lanjut';

  @override
  String get widgetAddBody =>
      'Minta launcher memasang widget lanjut menonton. Sebagian launcher tidak mendukungnya; profil Kids dan incognito tidak bisa menambahkannya.';

  @override
  String get widgetAddUnsupported =>
      'Launcher ini tidak bisa menambah widget. Tekan lama layar utama lalu tambahkan dari daftar widget.';

  @override
  String get widgetStatusChecking => 'Memeriksa widget terpasang…';

  @override
  String get widgetStatusUnknown => 'Widget terpasang: tidak diketahui';

  @override
  String widgetInstalledCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count widget Lanjutkan terpasang',
      one: '$count widget Lanjutkan terpasang',
    );
    return '$_temp0';
  }

  @override
  String get widgetAddRequested =>
      'Launcher sudah diminta — konfirmasi di sana untuk menambah widget. Widget belum terpasang.';

  @override
  String get shareExtensionTitle => 'Bagikan ke Hutatsu';

  @override
  String get shareExtensionBody =>
      'Izinkan lembar bagikan mengirim tautan dan teks ke Hutatsu untuk dicari atau disimpan. Profil Kids tidak menerima apa pun; incognito hanya bisa mencari, tidak pernah menyimpan.';

  @override
  String get savedLinksTitle => 'Tautan tersimpan';

  @override
  String get savedLinksEmpty =>
      'Belum ada tautan tersimpan. Bagikan tautan ke Hutatsu dari aplikasi lain lalu pilih Simpan.';

  @override
  String get savedLinkSaved => 'Tautan disimpan';

  @override
  String get widgetOpenToContinue => 'Buka Hutatsu untuk melanjutkan';

  @override
  String get widgetEpisode => 'Episode';

  @override
  String widgetEpisodeNumber(String number) {
    return 'Episode $number';
  }

  @override
  String widgetMinutesLeft(int minutes) {
    return '$minutes mnt lagi';
  }

  @override
  String get widgetUnderMinuteLeft => 'kurang dari semenit lagi';

  @override
  String get analyticsTitle => 'Analitik penggunaan';

  @override
  String get analyticsBody =>
      'Nama layar plus data aplikasi/perangkat/sesi Firebase; berlaku se-perangkat, mati untuk tamu, Kids, dan incognito';

  @override
  String get analyticsDisclosure =>
      'Saat aktif dan kamu masuk dengan profil non-Kids, Hutatsu mengirim ke Google Firebase nama layar aplikasi (misalnya /settings) plus data otomatis aplikasi, perangkat, dan sesi dari Firebase. Hutatsu juga mengirim tahap funnel halaman detail (lihat/putar/unduh/favorit, hasil, kategori konten, ponsel/TV, hero/episode/halaman detail) hanya sebagai label tetap; label yang sama dapat muncul sebagai breadcrumb di laporan crash. Judul, pencarian, nama atau ID akun, dan ID profil tidak dikirim. Tamu, profil Kids, dan incognito selalu mati. Mematikan ini menghentikan pengumpulan berikutnya dan membersihkan data Analytics yang antre di perangkat ini; data yang sudah terkirim ke Google tidak bisa ditarik dari aplikasi. Mengaktifkan opt-out laporan crash juga menghentikan tahap funnel dan breadcrumb ini, dan mematikan sakelar ini juga menghentikan breadcrumb funnel di laporan crash. Sakelar ini mengontrol Analytics dan Pemantauan Performa, bukan laporan crash atau notifikasi.';

  @override
  String get appCheckTitle => 'Pemeriksaan integritas aplikasi (mode pantau)';

  @override
  String get appCheckBody =>
      'Firebase App Check memverifikasi ini aplikasi Hutatsu asli; hanya memantau, tidak pernah memblokir fitur';

  @override
  String get appCheckDisclosure =>
      'Saat kamu masuk dengan profil non-Kids dan incognito mati, Hutatsu meminta Google Firebase App Check memverifikasi bahwa permintaan berasal dari aplikasi asli yang tidak diubah (Play Integrity di Android, App Attest/DeviceCheck di iOS). Ini hanya mode pantau: tidak ada yang diblokir, dan bila verifikasi gagal aplikasi tetap berjalan seperti biasa. Judul, pencarian, serta ID akun atau profil tidak dikirim. Tamu, profil Kids, dan incognito tidak pernah memulainya; bila kamu beralih ke salah satunya setelah pemeriksaan berjalan, Hutatsu berhenti meminta token baru sampai kamu kembali atau memulai ulang aplikasi. Di Apple TV fitur ini tidak tersedia dan tetap mati.';

  @override
  String get performanceTitle => 'Pemantauan performa';

  @override
  String get performanceBody =>
      'Jejak waktu statis untuk startup dan render layar; sakelar yang sama dengan Analytics, mati untuk tamu, Kids, dan incognito';

  @override
  String get performanceDisclosure =>
      'Saat kamu masuk dengan profil non-Kids, incognito mati, dan sakelar Analytics di atas aktif, Hutatsu mengirim ke Google Firebase Performance Monitoring jejak waktu dengan nama statis saja (startup aplikasi dan render layar) plus data performa otomatis aplikasi dan perangkat dari Firebase. Pemantauan otomatis permintaan jaringan dinonaktifkan, dan judul, pencarian, URL, ID akun atau profil, serta atribut kustom tidak dikirim. Tamu, profil Kids, incognito, dan mematikan sakelar Analytics selalu membuatnya mati; beralih ke salah satunya menghentikan pengumpulan dan membuang jejak yang sedang berjalan, tetapi data yang sudah terkirim ke Google tidak bisa ditarik dari aplikasi. Di Apple TV fitur ini tidak tersedia dan tetap mati.';

  @override
  String get sourceTransparencyTitle => 'Sumber & kualitas';

  @override
  String get sourceTransparencyBody =>
      'Yang dilaporkan tiap sumber untuk episode ini. Tidak diketahui berarti belum diperiksa, bukan berarti tidak ada.';

  @override
  String get checkSources => 'Periksa sumber';

  @override
  String get checkingSources => 'Memeriksa sumber…';

  @override
  String get sourceAvailable => 'Tersedia';

  @override
  String get sourceUnavailable => 'Tidak tersedia';

  @override
  String get sourceHealthUnknown => 'Belum diperiksa';

  @override
  String get sourceResponding => 'Merespons';

  @override
  String get sourceRespondingSlowly => 'Merespons lambat';

  @override
  String get sourceSkipped => 'Dilewati untuk saat ini';

  @override
  String get sourceRateLimited => 'Kena batas laju — coba lagi nanti';

  @override
  String get sourceQualityUnknown => 'Kualitas tidak diketahui';

  @override
  String sourceQualityList(String qualities) {
    return 'Kualitas: $qualities';
  }

  @override
  String get sourceSubtitlesUnknown => 'Subtitle tidak diketahui';

  @override
  String get sourceSubtitlesNone => 'Tidak ada subtitle yang dilaporkan';

  @override
  String sourceSubtitlesList(String languages) {
    return 'Subtitle: $languages';
  }

  @override
  String get lastSuccessfulSource => 'Sumber terakhir yang berhasil';

  @override
  String lastSuccessfulSourceValue(String name, String time) {
    return '$name · $time';
  }

  @override
  String lastSuccessfulSourceQuality(String name, String quality, String time) {
    return '$name · $quality · $time';
  }

  @override
  String get sourceTransparencyEmpty => 'Belum ada sumber untuk ditampilkan';

  @override
  String sourceTransparencyRetryAt(String time) {
    return 'Coba lagi sesudah $time';
  }

  @override
  String sourceRowSemantic(
    String name,
    String status,
    String quality,
    String subtitles,
  ) {
    return '$name. $status. $quality. $subtitles.';
  }

  @override
  String sourceCheckedAt(String time) {
    return 'Diperiksa $time';
  }

  @override
  String get detailHandoffOffer =>
      'Lanjut dari posisi terakhir di perangkat lain';

  @override
  String get detailHandoffFromTv => 'Dari TV kamu';

  @override
  String get detailHandoffFromPhone => 'Dari HP kamu';

  @override
  String get detailHandoffOpen => 'Buka';

  @override
  String get detailHandoffConflict =>
      'Kedua perangkat menyimpan posisi berbeda. Mana yang dipakai?';

  @override
  String get detailHandoffKeepMine => 'Pakai perangkat ini';

  @override
  String get detailHandoffKeepOther => 'Pakai perangkat lain';

  @override
  String get webtoonPageGap => 'Jarak halaman webtoon';

  @override
  String get findInChapter => 'Cari dalam bab';

  @override
  String get findInChapterHint => 'Cari di bab ini…';

  @override
  String get findInChapterNoResults => 'Tidak ada hasil di bab ini';

  @override
  String findInChapterResults(int count) {
    return '$count hasil';
  }

  @override
  String get plugins => 'Plugin';

  @override
  String get pluginsSubtitle => 'Pasang dan kelola plugin untuk profil ini';

  @override
  String get pluginNotRunningYet =>
      'Plugin terpasang belum dijalankan. Eksekusi menyusul di pembaruan berikutnya; pemasangan hanya mencatat dan memverifikasi plugin.';

  @override
  String get pluginInstalledEmpty => 'Belum ada plugin terpasang.';

  @override
  String get pluginOfficialRepo => 'Repo resmi Hutatsu';

  @override
  String get pluginOfficialRepoSubtitle => 'Plugin yang diterbitkan Hutatsu';

  @override
  String get pluginAddFromIndex => 'Tambah dari indeks';

  @override
  String get pluginSideload => 'Pasang manual (sideload)';

  @override
  String get pluginIndexUrlLabel => 'URL indeks (https)';

  @override
  String get pluginFetchIndex => 'Ambil indeks';

  @override
  String get pluginChooseFromIndex => 'Pilih plugin';

  @override
  String get pluginManifestPasteLabel => 'Tempel manifest plugin (JSON)';

  @override
  String get pluginExpectedHashLabel => 'Hash SHA-256 yang diharapkan';

  @override
  String get pluginSideloadWarning =>
      'Pemasangan manual berasal dari luar indeks mana pun. Lanjutkan hanya bila Anda percaya sumbernya dan hash-nya sama dengan yang diberikan penerbit.';

  @override
  String get pluginSideloadAck => 'Saya memahami risiko pemasangan manual';

  @override
  String get pluginConsentTitle => 'Izin plugin';

  @override
  String get pluginConsentBody =>
      'Plugin ini meminta izin di bawah. Izin sensitif butuh persetujuan eksplisit Anda, satu per satu.';

  @override
  String get pluginSensitive => 'Sensitif';

  @override
  String get pluginUpdateConsentAck =>
      'Saya memahami pembaruan ini mengubah plugin dan izinnya, dan plugin akan nonaktif untuk semua profil.';

  @override
  String get pluginEnableForProfile => 'Aktif untuk profil ini';

  @override
  String get pluginDisabled => 'Nonaktif';

  @override
  String get pluginUninstallTitle => 'Copot plugin?';

  @override
  String get pluginUninstallBody =>
      'Plugin, artefak terverifikasinya, dan sakelar per profilnya akan dihapus.';

  @override
  String get pluginProvenanceOfficial => 'Indeks resmi';

  @override
  String get pluginProvenanceCommunity => 'Indeks komunitas';

  @override
  String get pluginProvenanceSideload => 'Pemasangan manual';

  @override
  String get pluginKindExtension => 'Ekstensi';

  @override
  String get pluginKindPlayer => 'Pemutar';

  @override
  String get pluginKindReader => 'Pembaca';

  @override
  String get pluginKindMetadata => 'Metadata';

  @override
  String get pluginKindSync => 'Sinkron';

  @override
  String get pluginCapCatalogProvide => 'Menyediakan katalog';

  @override
  String get pluginCapSearchProvide => 'Menyediakan pencarian';

  @override
  String get pluginCapMediaResolve => 'Menguraikan URL media';

  @override
  String get pluginCapPlaybackProvide => 'Menyediakan pemutaran';

  @override
  String get pluginCapSubtitleProvide => 'Menyediakan subtitle';

  @override
  String get pluginCapChapterProvide => 'Menyediakan bab';

  @override
  String get pluginCapPageProvide => 'Menyediakan halaman';

  @override
  String get pluginCapTtsProvide => 'Menyediakan text-to-speech';

  @override
  String get pluginCapDictionaryProvide => 'Menyediakan kamus';

  @override
  String get pluginCapReadingModeProvide => 'Menyediakan mode baca';

  @override
  String get pluginCapMetadataProvide => 'Menyediakan metadata';

  @override
  String get pluginCapSyncRead => 'Membaca data sinkronisasi';

  @override
  String get pluginCapSyncWrite => 'Menulis data sinkronisasi';

  @override
  String get pluginCapTrackerSyncProvide => 'Sinkron dengan tracker';

  @override
  String get pluginCapBackupProvide => 'Menyediakan cadangan';

  @override
  String get pluginCapNetworkFetch => 'Mengambil data dari jaringan';

  @override
  String get pluginCapOwnStorage => 'Penyimpanan khusus plugin ini';

  @override
  String get pluginCapDownloadWrite => 'Menulis unduhan';

  @override
  String get pluginCapNotificationShow => 'Menampilkan notifikasi';

  @override
  String get pluginKidsBlocked => 'Plugin tidak tersedia untuk profil Anak.';

  @override
  String get pluginIncognitoBlocked =>
      'Plugin tidak bisa dipasang atau diaktifkan dalam mode samaran.';

  @override
  String get pluginIdentityBlocked =>
      'Profil Anda belum termuat, jadi plugin belum tersedia.';

  @override
  String get pluginAdultToggleNeeded =>
      'Plugin ini khusus dewasa. Aktifkan sakelar 18+ di Privasi dulu.';

  @override
  String get pluginHashMismatch =>
      'Berkas unduhan tidak cocok dengan hash SHA-256-nya, jadi tidak ada yang dipasang.';

  @override
  String get pluginFetchFailed =>
      'Sumber plugin tidak bisa dijangkau. Tidak ada yang diubah.';

  @override
  String get pluginIndexInvalid =>
      'Indeks itu bukan indeks plugin yang sah. Tidak ada yang dipasang.';

  @override
  String get pluginManifestInvalid =>
      'Manifest itu tidak sah. Tidak ada yang dipasang.';

  @override
  String get pluginAlreadyInstalled => 'Plugin ini sudah terpasang.';

  @override
  String get pluginNotInstalled => 'Plugin ini tidak terpasang.';

  @override
  String get pluginTooMany =>
      'Terlalu banyak plugin terpasang. Copot satu dulu.';

  @override
  String get pluginInstalledBadge => 'Terpasang';

  @override
  String get pluginUpdateBadge => 'Pembaruan tersedia';

  @override
  String get pluginDetailManifestHash => 'SHA-256 manifest';

  @override
  String get pluginDetailArtifactHash => 'SHA-256 artefak';

  @override
  String get pluginDetailEntryHash => 'SHA-256 entry (terpin)';

  @override
  String get pluginDetailIndexSource => 'Sumber indeks';

  @override
  String get pluginDetailAuthor => 'Penulis';

  @override
  String get pluginUnknownAuthor => 'Tidak diketahui';

  @override
  String get pluginNsfwBadge => '18+';

  @override
  String get pluginStoreCorrupt =>
      'Sebagian catatan plugin tersimpan rusak. Pemasangan, pembaruan, dan pengaktifan dijeda, tetapi menonaktifkan dan menghapus pemasangan tetap bisa.';

  @override
  String get pluginNoChange => 'Plugin ini sudah terbaru.';

  @override
  String get pluginConsentNeeded =>
      'Setujui setiap izin sensitif untuk melanjutkan.';

  @override
  String get pluginGateRejected =>
      'Plugin ini ditolak pemeriksaan keamanan. Tidak ada yang diubah.';

  @override
  String get pluginVersionTooOld =>
      'Plugin ini butuh versi Hutatsu yang lebih baru.';

  @override
  String get pluginUrlRejected =>
      'Alamat itu bukan alamat https publik yang diizinkan.';

  @override
  String get pluginSideloadHashNeeded =>
      'Pemasangan manual butuh hash SHA-256 persis dari penerbit.';

  @override
  String get pluginWorking => 'Memproses…';

  @override
  String get pluginDetailVersion => 'Versi';

  @override
  String get pluginDetailKind => 'Jenis';

  @override
  String get pluginDetailSource => 'Sumber';

  @override
  String get pluginDisableAction => 'Nonaktifkan';

  @override
  String get pluginDetailArtifactHost => 'Host artefak';

  @override
  String get pluginDetailEntryHost => 'Host entry';

  @override
  String get pluginDetailHomepage => 'Halaman utama';

  @override
  String get pluginDetailArtifactPath => 'Path artefak';

  @override
  String get pluginDetailEntryPath => 'Path entry';

  @override
  String get trailer => 'Trailer';

  @override
  String get gallery => 'Galeri';

  @override
  String get posterArtwork => 'Gambar poster';

  @override
  String get backdropArtwork => 'Gambar latar';

  @override
  String get personalNotesTitle => 'Catatan & rating kamu';

  @override
  String get personalLocalOnly =>
      'Hanya di perangkat ini, hanya untuk profil ini. Tidak pernah disinkronkan atau dikirim ke mana pun.';

  @override
  String get personalRating => 'Rating kamu';

  @override
  String get personalNotRated => 'Belum dirating';

  @override
  String get personalNote => 'Catatan';

  @override
  String get personalNoteEmpty =>
      'Belum ada catatan. Tambahkan hal yang ingin kamu ingat tentang judul ini.';

  @override
  String get personalTags => 'Tag kamu';

  @override
  String get personalTagsHint =>
      'Pisahkan dengan koma, mis. favorit, tonton ulang';

  @override
  String get personalEpisodeNotes => 'Catatan episode';

  @override
  String get personalChapterNotes => 'Catatan chapter';

  @override
  String get personalEdit => 'Ubah catatan & rating';

  @override
  String get personalDeleteConfirm =>
      'Hapus rating, catatan, dan tag kamu untuk judul ini? Ini hanya menghapusnya dari profil ini di perangkat ini.';

  @override
  String get statsPersonalTitle =>
      'Rating & catatan kamu (sepanjang waktu, profil ini)';

  @override
  String statsPersonalRated(int count) {
    return 'Judul yang kamu rating: $count';
  }

  @override
  String statsPersonalAverage(String value) {
    return 'Rata-rata rating kamu: $value / 10';
  }

  @override
  String statsPersonalNotes(int count) {
    return 'Catatan yang kamu tulis: $count';
  }

  @override
  String get detailWatched => 'Sudah ditonton';

  @override
  String get detailNotWatched => 'Belum ditonton';

  @override
  String get detailRead => 'Sudah dibaca';

  @override
  String get detailNotRead => 'Belum dibaca';

  @override
  String get detailMute => 'Bisukan';

  @override
  String get detailUnmute => 'Bunyikan';

  @override
  String get detailPlayTrailer => 'Putar trailer';

  @override
  String get detailPauseTrailer => 'Jeda trailer';

  @override
  String get detailTrailerFullscreen => 'Buka trailer layar penuh';

  @override
  String detailRating(String value) {
    return 'Rating $value';
  }

  @override
  String get detailRatingUnknown => 'Rating belum diketahui';

  @override
  String get detailYearUnknown => 'Tahun belum diketahui';

  @override
  String get detailGenreUnknown => 'Genre belum diketahui';

  @override
  String detailRatingValue(String value) {
    return 'Rating $value';
  }

  @override
  String detailYearValue(String value) {
    return 'Tahun $value';
  }

  @override
  String detailGenresValue(String value) {
    return 'Genre $value';
  }

  @override
  String get detailKidsBlockedTitle => 'Tidak tersedia untuk profil Anak';

  @override
  String get detailKidsBlockedBody =>
      'Judul ini ditandai untuk dewasa, jadi tetap disembunyikan di profil Anak.';

  @override
  String get unwatchedOnly => 'Hanya yang belum ditonton';

  @override
  String get unreadOnly => 'Hanya yang belum dibaca';

  @override
  String get sortAscending => 'Urut naik';

  @override
  String get sortDescending => 'Urut turun';

  @override
  String get previousSeason => 'Musim sebelumnya';

  @override
  String get nextSeason => 'Musim berikutnya';

  @override
  String get markAllWatched => 'Tandai semua sudah ditonton';

  @override
  String get markAllRead => 'Tandai semua sudah dibaca';

  @override
  String markAllWatchedQuestion(int count) {
    return 'Tandai $count episode sebagai sudah ditonton?';
  }

  @override
  String markAllReadQuestion(int count) {
    return 'Tandai $count chapter sebagai sudah dibaca?';
  }

  @override
  String bulkMarkSeasonWarning(int season) {
    return 'Ini menandai semua episode musim $season yang tersedia dan belum ditonton. Kamu bisa membatalkannya dari menu sesudahnya, tetapi progres tracker, bila tersinkron, tidak ikut dibatalkan.';
  }

  @override
  String get bulkMarkListWarning =>
      'Ini menandai semua item di daftar ini yang tersedia dan belum selesai. Kamu bisa membatalkannya dari menu sesudahnya, tetapi progres tracker, bila tersinkron, tidak ikut dibatalkan.';

  @override
  String get undoBulkMark => 'Batalkan tanda massal';

  @override
  String get bulkMarkUndone => 'Tanda massal dibatalkan';

  @override
  String get undoBulkMarkUnavailable =>
      'Pembatalan tanda itu sudah tidak tersedia';

  @override
  String get allEpisodesWatched => 'Semua episode sudah ditonton';

  @override
  String get allChaptersRead => 'Semua chapter sudah dibaca';

  @override
  String get remoteConfigTitle => 'Konfigurasi jarak jauh';

  @override
  String get remoteConfigDisclosure =>
      'Hutatsu dapat mengunduh feature flag dan kill switch non-personal (misalnya sakelar pemeliharaan) dari Firebase Remote Config. Tidak ada data akun, profil, judul, atau pencarian yang dikirim, dan tidak ada yang ditargetkan ke kamu secara pribadi. Pengunduhan hanya terjadi untuk profil dewasa yang masuk dengan mode penyamaran mati; tamu, Anak, dan penyamaran tidak pernah mengunduh. Firebase menerima instalasi aplikasi dan detail perangkat dasar yang dibutuhkan untuk menyajikan konfigurasi. Matikan untuk menghentikan unduhan di perangkat ini — aplikasi lalu memakai nilai bawaan lokal yang aman. Menyalakannya kembali butuh profil dewasa yang masuk. Sakelar ini hanya mengontrol Remote Config, bukan laporan crash atau notifikasi.';

  @override
  String get remoteConfigStatusActive =>
      'Aktif — sudah diperiksa untuk profil ini';

  @override
  String get remoteConfigStatusClosed =>
      'Mati saat ini — nilai bawaan lokal dipakai';

  @override
  String get remoteConfigStatusFetching => 'Memeriksa pembaruan…';

  @override
  String get remoteConfigStatusFailed =>
      'Gagal mengunduh — nilai bawaan lokal dipakai';

  @override
  String get remoteConfigStatusUnsupported => 'Tidak tersedia di perangkat ini';

  @override
  String get crashReportsTitle => 'Laporan crash';

  @override
  String get crashReportsDisclosure =>
      'Jika Hutatsu crash atau mengalami error serius, laporan dikirim ke Google Firebase Crashlytics berisi jenis error saja, stack trace, versi aplikasi, model perangkat dan OS, serta konteks statis seperti nama layar saat ini dan mode konten. Judul, pencarian, URL, dan ID akun atau profil tidak dikirim. Pelaporan hanya terjadi untuk profil dewasa yang masuk dengan mode penyamaran mati; tamu, Anak, dan penyamaran tidak pernah melapor. Matikan untuk menghentikan laporan crash di perangkat ini dan menghapus laporan yang belum terkirim; laporan yang sudah terkirim tidak bisa ditarik. Menyalakannya kembali butuh profil dewasa yang masuk. Sakelar ini hanya mengontrol laporan crash.';

  @override
  String get crashReportsStatusActive => 'Aktif — melapor untuk profil ini';

  @override
  String get crashReportsStatusClosed =>
      'Mati saat ini — tidak ada yang dilaporkan';

  @override
  String get crashReportsStatusFailed =>
      'Gagal mulai — tidak ada yang dilaporkan';

  @override
  String get crashReportsStatusUnsupported => 'Tidak tersedia di perangkat ini';

  @override
  String get pushNotificationsTitle => 'Notifikasi push';

  @override
  String get pushNotificationsDisclosure =>
      'Hutatsu dapat menerima notifikasi siaran (berita dan pembaruan) melalui Firebase Cloud Messaging. Perangkat ini berlangganan topik pengumuman umum; tidak ada data akun, profil, judul, atau pencarian yang dikirim, dan notifikasi tidak ditargetkan ke kamu secara pribadi. Firebase menerima instalasi aplikasi dan detail perangkat dasar yang diperlukan untuk mengirim notifikasi. Berlangganan hanya terjadi untuk profil dewasa yang masuk dengan mode penyamaran mati; tamu, Anak, dan penyamaran tidak pernah berlangganan, dan beralih ke sana membatalkan langganan perangkat ini serta menghapus token notifikasinya. Matikan untuk menghentikan notifikasi siaran di perangkat ini. Menyalakannya kembali butuh profil dewasa yang masuk. Sakelar ini hanya mengontrol notifikasi siaran, bukan peringatan episode, laporan crash, atau Remote Config.';

  @override
  String get pushNotificationsStatusActive =>
      'Aktif — berlangganan untuk profil ini';

  @override
  String get pushNotificationsStatusClosed =>
      'Mati saat ini — tidak berlangganan';

  @override
  String get pushNotificationsStatusPermissionDenied =>
      'Terblokir — izin notifikasi ditolak di pengaturan sistem';

  @override
  String get pushNotificationsStatusFailed =>
      'Gagal mulai — tidak berlangganan';

  @override
  String get pushNotificationsStatusUnsupported =>
      'Tidak tersedia di perangkat ini';

  @override
  String get releaseScheduleTitle => 'Jadwal rilis';

  @override
  String get releaseScheduleUnknown =>
      'Belum ada jadwal rilis terkonfirmasi dari sumber.';

  @override
  String releaseScheduleNext(int episode, String when) {
    return 'Episode $episode · $when';
  }

  @override
  String releaseScheduleIn(String countdown) {
    return 'dalam $countdown';
  }

  @override
  String get releaseScheduleReleased =>
      'Sudah rilis — jadwal berikutnya belum diketahui.';

  @override
  String releaseScheduleSource(String source) {
    return 'Sumber: $source';
  }

  @override
  String get releaseScheduleStale => 'Data jadwal ini mungkin sudah basi.';

  @override
  String get releaseScheduleFreshnessUnknown =>
      'Kesegaran jadwal ini tidak diketahui.';

  @override
  String get releaseScheduleNotify => 'Beri tahu saya saat rilis';

  @override
  String get releaseScheduleNotifyOn =>
      'Notifikasi rilis aktif untuk profil ini.';

  @override
  String get releaseScheduleNotifyOff => 'Notifikasi rilis mati.';

  @override
  String get releaseScheduleNotifyUnavailable =>
      'Masuk dengan profil non-Anak dan mode penyamaran mati untuk notifikasi rilis.';

  @override
  String get releaseScheduleGenericTitle =>
      'Episode yang kamu langgani sudah rilis';

  @override
  String releaseScheduleBody(int episode) {
    return 'Episode $episode sudah rilis';
  }

  @override
  String becauseYouWatched(String title, String genres) {
    return 'Karena kamu pernah menonton $title · $genres';
  }

  @override
  String becauseYouRead(String title, String genres) {
    return 'Karena kamu pernah membaca $title · $genres';
  }

  @override
  String get statsBusiestDay => 'Hari tersibuk';

  @override
  String get statsFavoriteWeekday => 'Hari favorit dalam seminggu';

  @override
  String get statsAveragePerActiveDay => 'Rata-rata per hari aktif';

  @override
  String statsActiveDays(int count) {
    return 'Hari aktif: $count';
  }

  @override
  String get statsPrevPeriodTitle =>
      'Dibandingkan rentang yang sama di periode sebelumnya';

  @override
  String statsPrevDeltaPercent(String percent) {
    return '$percent% total waktu terkredit (tercatat + estimasi) sejauh ini, vs rentang yang sama di periode sebelumnya';
  }

  @override
  String get statsPrevNoComparison =>
      'Belum ada waktu terkredit pada rentang yang sama di periode sebelumnya untuk dibandingkan.';

  @override
  String statsPrevRecorded(String duration) {
    return 'Rentang yang sama periode sebelumnya, waktu tercatat: $duration';
  }

  @override
  String statsPrevEstimated(String duration) {
    return 'Rentang yang sama periode sebelumnya, waktu estimasi: $duration';
  }

  @override
  String statsPrevEpisodes(int count) {
    return 'Rentang yang sama periode sebelumnya, episode selesai: $count';
  }

  @override
  String statsPrevChapters(int count) {
    return 'Rentang yang sama periode sebelumnya, bab selesai: $count';
  }

  @override
  String get statsMonthlyTrend =>
      '6 bulan terakhir (bulan berjalan sejauh ini)';

  @override
  String statsTrendMonthLabel(String month, String recorded, String estimated) {
    return '$month: tercatat $recorded, estimasi $estimated';
  }

  @override
  String get statsTopGenres => 'Genre teratas';

  @override
  String get statsTopTitles => 'Judul teratas';

  @override
  String get statsKidsGateNote =>
      'Profil Kids: hanya judul yang terverifikasi bukan dewasa yang dihitung. Judul dewasa dan yang belum terverifikasi dikeluarkan, riwayat perangkat disembunyikan, dan berbagi dimatikan.';

  @override
  String statsKidsExcluded(int count) {
    return '$count catatan dewasa atau belum terverifikasi pada periode ini dikeluarkan.';
  }

  @override
  String get statsIncognitoNote =>
      'Incognito aktif: angka ini dari sebelum incognito, tidak ada pencatatan baru, dan berbagi dimatikan.';

  @override
  String get echoSleepEndOfTrack => 'Akhir trek';

  @override
  String get echoEq => 'Equalizer';

  @override
  String get echoEqFlat => 'Datar';

  @override
  String get echoEqBass => 'Bass';

  @override
  String get echoEqVocal => 'Vokal';

  @override
  String get echoEqBright => 'Cerah';

  @override
  String get echoEqPodcast => 'Podcast';

  @override
  String get echoEqNight => 'Malam';

  @override
  String get echoCrossfade => 'Crossfade';

  @override
  String echoCrossfadeSeconds(int count) {
    return '$count dtk';
  }

  @override
  String get echoGapless => 'Tanpa Jeda';

  @override
  String get echoReplayGain => 'Normalisasi Volume';

  @override
  String get echoLoudnessIntegrated => 'Loudness terintegrasi';

  @override
  String get echoLoudnessTruePeak => 'Puncak sejati';

  @override
  String get echoLoudnessRange => 'Rentang loudness';

  @override
  String echoSleepRemaining(String time) {
    return 'Tidur dalam $time';
  }

  @override
  String get ratingUpper => 'RATING';

  @override
  String get sortHighestRated => 'Rating tertinggi';

  @override
  String get searchRatingUnknownNote => 'sebagian hasil tidak memiliki rating';

  @override
  String get profileEditProfile => 'Edit profil';

  @override
  String get profileKidsProfile => 'Profil Anak';

  @override
  String get profileAddBio => 'Tambahkan bio';

  @override
  String get profileInProgress => 'Sedang berlangsung';

  @override
  String get profileRemote => 'Remote';

  @override
  String get profileRemoteHint => 'Kendalikan TV Anda dengan ponsel ini';

  @override
  String profileSwitchProfile(String name) {
    return 'Ganti profil: $name';
  }

  @override
  String profileAvatarSemantics(String name) {
    return 'Avatar $name';
  }

  @override
  String get profileMyListHint => 'Buka daftar tersimpan Anda';

  @override
  String get profileHistoryHint => 'Buka riwayat tontonan dan bacaan Anda';

  @override
  String get profileChooseAvatar => 'Pilih avatar';

  @override
  String get profileChangeAvatar => 'Ganti avatar';

  @override
  String get profileRemoveAvatar => 'Hapus avatar';

  @override
  String get profileAvatarLabel => 'Avatar profil';

  @override
  String get profilePhotoFromGallery => 'Foto dari galeri';

  @override
  String get profilePhotoFromGallerySubtitle => 'Pilih gambar di perangkat ini';

  @override
  String get profileAnimatedGifFile => 'File GIF animasi';

  @override
  String get profileAnimatedGifFileSubtitle => 'Pilih GIF di perangkat ini';

  @override
  String get profileSearchGifs => 'Cari GIF';

  @override
  String get profileSearchGifsSubtitle =>
      'Temukan avatar animasi secara online';

  @override
  String get profileAddProfile => 'Tambah profil';

  @override
  String get profileNewProfile => 'Profil baru';

  @override
  String get profileUploading => 'Mengunggah…';

  @override
  String get profileBio => 'Bio';

  @override
  String get profileBioHint => 'Tambahkan bio singkat';

  @override
  String get profileBioTooLong => 'Bio terlalu panjang';

  @override
  String get profileCover => 'Sampul profil';

  @override
  String get profileCoverSubtitle => 'Gambar opsional untuk profil Anda';

  @override
  String get profileAddCover => 'Tambah sampul';

  @override
  String get profileChangeCover => 'Ganti sampul';

  @override
  String get profileRemoveCover => 'Hapus sampul';

  @override
  String get profileKidsSubtitle =>
      'Sembunyikan judul katalog berperingkat dewasa';

  @override
  String get profileUsePrimarySources => 'Gunakan sumber utama';

  @override
  String get profileUsePrimarySourcesOnSubtitle =>
      'Berbagi sumber profil utama. Hanya profil utama yang dapat menambah atau menghapusnya.';

  @override
  String get profileUsePrimarySourcesOffSubtitle =>
      'Profil ini memiliki daftar sumbernya sendiri, dimulai dari kosong.';

  @override
  String get profileKidsDisclaimer =>
      'Profil Anak menyembunyikan judul katalog berperingkat dewasa hanya bila peringkat tersedia. Ini bukan kunci orang tua.';

  @override
  String get profileDeleteProfile => 'Hapus profil';

  @override
  String get profileLockRequiredSubtitle =>
      'PIN diperlukan untuk membuka profil ini';

  @override
  String get profileCouldNotUpdateAccountName =>
      'Tidak dapat memperbarui nama akun';

  @override
  String get profileCouldNotUpdateProfileName =>
      'Tidak dapat memperbarui nama profil';

  @override
  String get profileCouldNotRestoreAccountName =>
      'Tidak dapat memulihkan nama akun; periksa koneksi Anda';

  @override
  String get profileSavedOnDeviceSyncRetry =>
      'Tersimpan di perangkat ini; sinkronisasi cloud akan mencoba lagi.';

  @override
  String get profileGifTooLarge =>
      'GIF ini terlalu besar untuk dioptimalkan dengan aman. Coba file yang lebih kecil.';

  @override
  String get profileGifProcessFailed =>
      'Tidak dapat memproses atau mengunggah GIF ini. Coba file yang lebih kecil atau periksa koneksi Anda.';

  @override
  String get profileGifReadFailed => 'Tidak dapat membaca file GIF itu.';

  @override
  String get profilePhotoUploadFailed => 'Tidak dapat mengunggah foto';

  @override
  String get profileCoverSignIn => 'Masuk untuk mengunggah sampul';

  @override
  String get profileCoverUploadFailed =>
      'Tidak dapat mengunggah sampul. Coba gambar lain.';

  @override
  String get profileActionChangeAvatar => 'mengubah avatar profil';

  @override
  String get profileActionUploadAvatar => 'mengunggah avatar profil';

  @override
  String get profileActionUploadCover => 'mengunggah sampul profil';

  @override
  String get downloadStorageBudget => 'Budget penyimpanan';

  @override
  String get downloadBudgetNoLimit => 'Tanpa batas';

  @override
  String get downloadSkipsWatched =>
      'Episode yang sudah ditonton dan terunduh dilewati';

  @override
  String downloadBudgetTrimmed(int count) {
    return '$count ditinggalkan karena budget';
  }

  @override
  String get downloadBlockedKids =>
      'Unduh batch mati untuk profil Kids pada judul ini';

  @override
  String get downloadBlockedAdult =>
      'Aktifkan judul dewasa di Pengaturan untuk mengunduh batch judul ini';

  @override
  String downloadNextVolume(int volume, int count) {
    return 'Volume $volume · $count bab';
  }

  @override
  String get pluginKindDownload => 'Unduhan';

  @override
  String get pluginCapDownloadPolicyProvide => 'Menyediakan kebijakan unduhan';

  @override
  String get pluginExecutorTitle => 'Executor ekstensi';

  @override
  String get pluginExecutorDeclarativeOnly =>
      'Deklaratif saja: rencana terverifikasi ditafsirkan Hutatsu; kode pihak ketiga tidak pernah dijalankan.';

  @override
  String get pluginExecutorStatusIdle => 'Siaga';

  @override
  String get pluginExecutorStatusRunning => 'Berjalan';

  @override
  String get pluginExecutorStatusSucceeded => 'Berhasil';

  @override
  String get pluginExecutorStatusFailed => 'Gagal';

  @override
  String get pluginExecutorStatusBlocked => 'Ditahan';

  @override
  String get pluginExecutorLastOperation => 'Operasi terakhir';

  @override
  String get pluginExecutorOperationSearch => 'Pencarian';

  @override
  String get pluginExecutorOperationDetail => 'Detail';

  @override
  String get pluginExecutorOperationEpisodes => 'Episode';

  @override
  String get pluginKindNotification => 'Notifikasi';

  @override
  String get pluginKindProfileSecurity => 'Keamanan profil';

  @override
  String get pluginCapNotificationPolicyProvide =>
      'Mengatur kebijakan notifikasi';

  @override
  String get pluginCapLockPolicyProvide => 'Mengatur kebijakan kunci profil';

  @override
  String get pluginKindCast => 'Cast';

  @override
  String get pluginCapCastProvide => 'Menyediakan cast';

  @override
  String get suggestedRepoRateLimited => 'Dibatasi (429)';

  @override
  String get suggestedRepoBlocked => 'Diblokir';

  @override
  String get fineSpeed => 'Kecepatan halus';

  @override
  String get audioEqualizer => 'Equalizer';

  @override
  String get eqPresetFlat => 'Datar';

  @override
  String get eqPresetBass => 'Bass';

  @override
  String get eqPresetVoice => 'Suara';

  @override
  String get eqPresetTreble => 'Treble';

  @override
  String get eqPresetNight => 'Malam';

  @override
  String get eqPresetAnime => 'Anime';

  @override
  String get eqPresetCustom => 'Kustom';

  @override
  String get abRepeat => 'Ulang A–B';

  @override
  String get abRepeatOff => 'Ulangi bagian pilihan dari episode ini.';

  @override
  String get abRepeatStartSet => 'Awal diatur';

  @override
  String get abRepeatSetStart => 'Atur awal (A)';

  @override
  String get abRepeatSetEnd => 'Atur akhir (B)';

  @override
  String get abRepeatClear => 'Hapus ulangan';

  @override
  String abRepeatLoops(int count) {
    return '$count ulangan';
  }

  @override
  String get managedExtensions => 'Ekstensi terkelola';

  @override
  String get managedExtensionsDesc =>
      'Ekstensi resmi Hutatsu dan ekstensi komunitas dalam satu katalog.';

  @override
  String get managedExtensionsOfficial => 'Resmi';

  @override
  String get managedExtensionsCommunity => 'Komunitas';

  @override
  String get managedExtensionsSearch => 'Cari ekstensi';

  @override
  String get managedExtensionsOfficialNote =>
      'Ekstensi resmi per-situs dikelola otomatis. Anda tidak perlu mengisi apa pun.';

  @override
  String get managedExtensionsCommunityNote =>
      'Ekstensi komunitas tidak terpasang otomatis. Pilih sendiri yang ingin diunduh dan dipasang dari aplikasi ini.';

  @override
  String get managedExtensionsUnavailable =>
      'Ekstensi tidak tersedia untuk profil atau mode ini.';

  @override
  String get managedExtensionsIndexUnavailable =>
      'Index ekstensi terkelola belum tersedia. Tidak ada yang terpasang otomatis.';

  @override
  String get managedExtensionsNoMatches =>
      'Tidak ada ekstensi yang cocok dengan pencarian atau filter Anda.';

  @override
  String get managedExtensionsManagedAutomatically => 'Dikelola otomatis';

  @override
  String get managedExtensionsUnverified => 'Belum terverifikasi';

  @override
  String get managedExtensionsAdult => '18+';

  @override
  String get managedExtTitle => 'Ekstensi Terkelola';

  @override
  String managedExtHubCount(int count) {
    return '$count sumber ekstensi';
  }

  @override
  String get managedExtBlocked => 'Ekstensi tidak tersedia untuk profil ini.';

  @override
  String get managedExtOffline =>
      'Offline: menampilkan katalog terakhir yang diketahui. Pemasangan baru dijeda.';

  @override
  String get managedExtNotPublished =>
      'Index ekstensi terkelola belum diterbitkan.';

  @override
  String get managedExtEmpty => 'Belum ada sumber ekstensi di sini.';

  @override
  String get managedExtOfficial => 'Resmi · terkelola otomatis';

  @override
  String get managedExtUnverified => 'Komunitas · belum terverifikasi';

  @override
  String get managedExtOfficialFilter => 'Resmi';

  @override
  String get managedExtCommunityFilter => 'Komunitas';

  @override
  String get managedExtOfficialSection =>
      'Resmi per situs — terkelola otomatis, tidak perlu mengisi apa pun';

  @override
  String get managedExtCommunitySection =>
      'Komunitas — belum terverifikasi, pasang sendiri saja';

  @override
  String get managedExtAutoManaged => 'Dikelola otomatis';

  @override
  String get managedExtNotInstalled => 'Belum terpasang';

  @override
  String get managedExtEnabled => 'Aktif';

  @override
  String get managedExtDisabled => 'Nonaktif';

  @override
  String get managedExtInstalling => 'Memasang…';

  @override
  String get managedExtFailed => 'Pemasangan gagal';

  @override
  String get managedExtHealthUnknown => 'Kesehatan belum diketahui';

  @override
  String get managedExtHealthHealthy => 'Sehat';

  @override
  String get managedExtHealthDegraded => 'Menurun';

  @override
  String get managedExtHealthDown => 'Mati';

  @override
  String get managedExtHealthBlocked => 'Diblokir';

  @override
  String get managedExtSelectInstall =>
      'Tekan OK untuk memasang sendiri (belum terverifikasi)';

  @override
  String get managedExtSelectUpdate => 'Tekan OK untuk memperbarui sendiri';

  @override
  String get managedExtSelectRetry => 'Tekan OK untuk mencoba lagi';

  @override
  String get managedExtSelectEnable => 'Tekan OK untuk mengaktifkan';

  @override
  String get managedExtSelectDisable => 'Tekan OK untuk menonaktifkan';

  @override
  String get managedExtInconsistent =>
      'Sumber tidak konsisten — aksi dimatikan';

  @override
  String get managedExtDetailTitle => 'Detail ekstensi';

  @override
  String get managedExtDetailSelect => 'Tekan OK untuk detail dan izin';

  @override
  String get managedExtTrust => 'Kepercayaan';

  @override
  String get managedExtSourceId => 'ID sumber';

  @override
  String get managedExtSiteId => 'ID situs';

  @override
  String get managedExtIndexHost => 'Host index';

  @override
  String get managedExtIndexUrl => 'URL index';

  @override
  String get managedExtAdultContent => 'Konten dewasa (18+)';

  @override
  String get managedExtAutoUpdate => 'Pembaruan otomatis';

  @override
  String get managedExtManualOnly => 'Hanya pasang manual';

  @override
  String get managedExtRefreshHours => 'Interval refresh (jam)';

  @override
  String get managedExtPermissions => 'Izin';

  @override
  String get managedExtPermissionsUnknown =>
      'Izin belum diketahui — akses ekstensi ini belum dinyatakan. Pemasangan diblokir sampai izin diketahui.';

  @override
  String get managedExtPermissionsNone => 'Tidak ada izin terdeklarasi.';

  @override
  String get managedExtPermissionSensitive => 'Sensitif';

  @override
  String get managedExtSensitiveWarning =>
      'Peringatan: ekstensi ini meminta izin sensitif, ditandai di bawah. Izin itu butuh persetujuan eksplisit Anda.';

  @override
  String get managedExtCommunityWarning =>
      'Ekstensi komunitas — belum terverifikasi. Hutatsu belum meninjaunya. Pasang hanya bila Anda percaya sumbernya.';

  @override
  String get managedExtOfficialNote =>
      'Ekstensi resmi per-situs — terverifikasi Hutatsu dan terkelola otomatis. Tidak perlu mengisi apa pun.';

  @override
  String get managedExtActionInstall => 'Pasang sendiri (belum terverifikasi)';

  @override
  String get managedExtActionUpdate => 'Perbarui sendiri';

  @override
  String get managedExtActionRetry => 'Coba pasang lagi';

  @override
  String get managedExtActionEnable => 'Aktifkan';

  @override
  String get managedExtActionDisable => 'Nonaktifkan';

  @override
  String get managedExtPermCatalogProvide => 'Menyediakan katalog';

  @override
  String get managedExtPermSearchProvide => 'Menyediakan pencarian';

  @override
  String get managedExtPermMediaResolve => 'Menyelesaikan tautan media';

  @override
  String get managedExtPermPlaybackProvide => 'Menyediakan pemutaran';

  @override
  String get managedExtPermSubtitleProvide => 'Menyediakan subtitle';

  @override
  String get managedExtPermChapterProvide => 'Menyediakan bab';

  @override
  String get managedExtPermPageProvide => 'Menyediakan halaman';

  @override
  String get managedExtPermTtsProvide =>
      'Text-to-speech (membaca teks Anda saat ini)';

  @override
  String get managedExtPermDictionaryProvide =>
      'Kamus (melihat kata yang Anda cari)';

  @override
  String get managedExtPermReadingModeProvide =>
      'Mode baca (melihat yang Anda baca)';

  @override
  String get managedExtPermMetadataProvide => 'Menyediakan metadata';

  @override
  String get managedExtPermSyncRead => 'Membaca data sinkronisasi Anda';

  @override
  String get managedExtPermSyncWrite => 'Menulis data sinkronisasi Anda';

  @override
  String get managedExtPermTrackerSyncProvide =>
      'Sinkronisasi tracker (status tonton/baca)';

  @override
  String get managedExtPermBackupProvide =>
      'Akses cadangan (data cadangan terenkripsi)';

  @override
  String get managedExtPermNetworkFetch => 'Akses jaringan';

  @override
  String get managedExtPermOwnStorage => 'Penyimpanan sendiri';

  @override
  String get managedExtPermDownloadWrite => 'Menulis unduhan';

  @override
  String get managedExtPermDownloadPolicyProvide =>
      'Kebijakan unduhan (antrean dan budget, hanya memperketat)';

  @override
  String get managedExtPermNotificationPolicyProvide =>
      'Kebijakan notifikasi (pemicu dan jam tenang)';

  @override
  String get managedExtPermNotificationShow => 'Menampilkan notifikasi';

  @override
  String get managedExtPermCastProvide =>
      'Cast ke perangkat (mengirim media dan judul)';

  @override
  String get managedExtPermLockPolicyProvide =>
      'Kebijakan kunci profil (hanya memperketat)';

  @override
  String get pluginInstallBannerTitle => 'Ekstensi terkelola';

  @override
  String get pluginInstallBannerBody =>
      'Hanya entry deklaratif terverifikasi hash yang ditafsirkan Hutatsu. Kode pihak ketiga tidak pernah dijalankan. Ekstensi tetap nonaktif sampai diaktifkan per profil, dan pemasangan tertutup untuk profil Anak dan mode samaran.';

  @override
  String get detailSubtitleMatrixTitle => 'Bahasa subtitle';

  @override
  String detailSubtitleMatrixKnown(int known, int total) {
    return '$known dari $total episode sudah dicek';
  }

  @override
  String get detailSubtitleMatrixNote =>
      'Bahasa muncul setelah sumber episode ter-resolve atau episode diunduh. Episode yang belum dicek berarti belum diketahui, bukan tanpa subtitle.';

  @override
  String get detailSubtitleFavourite => 'Bahasa subtitle favorit';

  @override
  String get detailSubtitleNoFavourite => 'Tanpa favorit';

  @override
  String detailSubtitleOnlyFavourite(String language) {
    return 'Hanya episode yang diketahui punya $language';
  }

  @override
  String get detailSubtitleOnlyFavouriteGeneric =>
      'Hanya episode dengan bahasa favorit saya';

  @override
  String get detailSubtitleLanguageUnknown => 'Bahasa belum diketahui';

  @override
  String get detailSubtitleNoneKnown =>
      'Tidak ada track subtitle pada sumber yang sudah dicek';

  @override
  String detailSubtitleNoFavouriteEpisodes(String language) {
    return 'Belum ada episode tercek yang diketahui punya subtitle $language';
  }

  @override
  String get managedExtIndexLive => 'Katalog mutakhir dari index utama.';

  @override
  String get managedExtIndexMirror =>
      'Index utama tidak terjangkau — katalog dari cermin cadangan.';

  @override
  String get managedExtIndexCache =>
      'Offline — katalog terakhir terverifikasi yang tersimpan di perangkat ini.';

  @override
  String get managedExtIndexBundled =>
      'Offline — katalog bawaan aplikasi yang ditampilkan.';

  @override
  String get managedExtIndexAllFailed =>
      'Katalog ekstensi tidak dapat dimuat dari sumber mana pun.';

  @override
  String get managedExtIndexLoading => 'Memuat katalog ekstensi…';

  @override
  String managedExtIndexAgeHours(int hours) {
    return 'Data katalog berumur $hours jam.';
  }

  @override
  String managedExtIndexAgeDays(int days) {
    return 'Data katalog berumur $days hari.';
  }

  @override
  String get managedExtIndexStale => 'Katalog ini mungkin sudah basi.';

  @override
  String get managedExtRetryIndex => 'Coba muat katalog lagi';

  @override
  String managedExtRetryInMinutes(int minutes) {
    return 'Coba lagi berikutnya sekitar $minutes menit lagi.';
  }

  @override
  String managedExtRetryInHours(int hours) {
    return 'Coba lagi berikutnya sekitar $hours jam lagi.';
  }

  @override
  String get managedExtRetryAutomatic => 'Hutatsu akan mencoba lagi otomatis.';

  @override
  String managedExtQuarantinedCount(int count) {
    return '$count entri dikarantina dan disembunyikan sampai terverifikasi.';
  }

  @override
  String get managedExtFailureNetwork => 'Index tidak dapat dijangkau.';

  @override
  String get managedExtFailureInvalid => 'Index gagal verifikasi dan ditolak.';

  @override
  String get managedExtFailureRollback =>
      'Index yang lebih tua ditawarkan dan ditolak.';

  @override
  String get managedExtFailureStaleCache =>
      'Katalog tersimpan terlalu tua atau rusak untuk dipakai.';

  @override
  String get managedExtFailureNoSource =>
      'Tidak ada sumber katalog yang tersedia.';

  @override
  String get managedExtPhoneSearchHint => 'Cari sumber ekstensi';

  @override
  String get managedExtConfirmInstallTitle =>
      'Pasang ekstensi belum terverifikasi?';

  @override
  String get backupIncognitoClosed =>
      'Matikan mode penyamaran untuk mengekspor atau memulihkan backup.';

  @override
  String get backupProfileStillLoading =>
      'Profilmu masih dimuat. Coba lagi sebentar lagi.';

  @override
  String get backupWrongPasswordOrChanged =>
      'Kata sandi salah, atau berkas backup telah diubah. Tidak ada yang dipulihkan.';

  @override
  String get backupFingerprintMismatchNothingRestored =>
      'Sidik jari tidak cocok. Tidak ada yang dipulihkan.';

  @override
  String get backupContainsCredentialFieldsRefused =>
      'Backup berisi kolom kredensial dan ditolak.';

  @override
  String get backupEncryptedCouldNotBeUsed =>
      'Backup terenkripsi itu tidak dapat digunakan. Tidak ada yang diubah.';

  @override
  String get encryptedBackupSavedTitle => 'Backup terenkripsi tersimpan';

  @override
  String get encryptedBackupKeepFingerprint =>
      'Simpan sidik jari SHA-256 ini bersama berkasnya. Pemulihan akan memintamu mengetiknya persis.';

  @override
  String backupCredentialFieldsExcluded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count kolom kredensial dikecualikan dari backup.',
      one: '$count kolom kredensial dikecualikan dari backup.',
    );
    return '$_temp0';
  }

  @override
  String get backupCouldNotSaveUnchanged =>
      'Tidak dapat menyimpan backup. Data kamu saat ini tidak berubah.';

  @override
  String get saveLegacyPlaintextTitle => 'Simpan backup plaintext lama?';

  @override
  String get saveLegacyPlaintextWarning =>
      'Berkas ini TIDAK terenkripsi: siapa pun yang mendapatkannya dapat membaca sumber, daftar, dan pengaturanmu. Gunakan backup terenkripsi kecuali kamu membutuhkan format lama.';

  @override
  String get savePlaintextLabel => 'Simpan plaintext';

  @override
  String get restoreLegacyPlaintextTitle => 'Pulihkan backup plaintext lama?';

  @override
  String get restoreLegacyPlaintextWarning =>
      'Ini berkas backup lama yang tidak terenkripsi. Pulihkan hanya jika kamu membuatnya sendiri dan percaya asal-usulnya.';

  @override
  String get restoreLabel => 'Pulihkan';

  @override
  String get createBackupSection => 'Buat backup';

  @override
  String get saveEncryptedBackupFile => 'Simpan berkas backup terenkripsi';

  @override
  String get saveEncryptedBackupSubtitle =>
      'Berkas dilindungi kata sandi dengan sidik jari SHA-256 untuk diverifikasi saat pemulihan';

  @override
  String get saveLegacyPlaintextFile => 'Simpan berkas plaintext lama';

  @override
  String get saveLegacyPlaintextSubtitle =>
      'Format lama tidak terenkripsi — siapa pun yang memiliki berkasnya dapat membacanya';

  @override
  String get restoreBackupSection => 'Pulihkan backup';

  @override
  String get passwordsDoNotMatch => 'Kata sandi tidak cocok.';

  @override
  String get encryptedBackupPasswordTitle => 'Kata sandi backup terenkripsi';

  @override
  String get unlockEncryptedBackupTitle => 'Buka backup terenkripsi';

  @override
  String get encryptedBackupPasswordBody =>
      'Kata sandi ini mengenkripsi seluruh berkas backup. Hutatsu tidak menyimpannya dan tidak dapat memulihkannya — tanpanya backup tidak dapat dipulihkan.';

  @override
  String get unlockEncryptedBackupBody =>
      'Masukkan kata sandi yang digunakan saat backup terenkripsi ini disimpan. Belum ada yang dipulihkan.';

  @override
  String get confirmPasswordLabel => 'Konfirmasi kata sandi';

  @override
  String get backupPinMismatchError =>
      'Itu tidak cocok dengan sidik jari backup. Tidak ada yang dipulihkan.';

  @override
  String get backupPinFieldLabel => 'Ketik sidik jari SHA-256 untuk menerapkan';

  @override
  String get confirmEncryptedBackupTitle => 'Konfirmasi backup terenkripsi';

  @override
  String get confirmEncryptedBackupBody =>
      'Backup telah didekripsi tetapi TIDAK diterapkan. Periksa sidik jari SHA-256 ini terhadap yang ditampilkan saat backup dibuat, lalu ketik persis untuk memulihkan.';

  @override
  String get protectAddonBackupTitle => 'Lindungi backup addon';

  @override
  String get unlockAddonBackupTitle => 'Buka backup addon';

  @override
  String get protectAddonBackupBody =>
      'URL addon mungkin berisi token akun pribadi. Simpan kata sandi ini untuk memulihkannya di perangkat lain.';

  @override
  String get unlockAddonBackupBody =>
      'Masukkan kata sandi yang digunakan saat backup ini disimpan.';

  @override
  String get backupFormatNotHutatsu => 'Ini bukan backup Hutatsu.';

  @override
  String get backupFormatNewerVersion =>
      'Dibuat oleh versi Hutatsu yang lebih baru.';

  @override
  String get backupFormatAddonUnsupported =>
      'Build ini tidak dapat memulihkan backup addon.';

  @override
  String continueWithProvider(String provider) {
    return 'Lanjutkan dengan $provider';
  }

  @override
  String get orDivider => 'atau';

  @override
  String get providerSignInUnavailable =>
      'Opsi masuk itu tidak tersedia. Gunakan email saja.';

  @override
  String get providerSignInFailed =>
      'Tidak bisa memulai masuk itu. Coba lagi atau gunakan email.';

  @override
  String get completeVerification => 'Selesaikan verifikasi di bawah ini';

  @override
  String get tooManyAuthAttempts =>
      'Terlalu banyak percobaan. Coba lagi nanti.';

  @override
  String get signOutOtherDevices => 'Keluar dari perangkat lain';

  @override
  String get signOutOtherDevicesConfirm =>
      'Ini mengeluarkan akunmu dari semua perangkat lain, termasuk TV. Perangkat ini tetap masuk. Perangkat lain mungkin masih bisa mengakses sampai token sesi mereka kedaluwarsa.';

  @override
  String get signOutEverywhere => 'Keluar dari semua perangkat';

  @override
  String get signOutEverywhereConfirm =>
      'Ini mengeluarkan akunmu dari semua perangkat, termasuk yang ini. Perangkat lain mungkin masih bisa mengakses sampai token sesi mereka kedaluwarsa.';

  @override
  String get otherDevicesSignedOut => 'Perangkat lain sudah dikeluarkan';

  @override
  String get sessionRevokeFailed =>
      'Tidak bisa mengeluarkan perangkat lain. Periksa koneksimu dan coba lagi.';

  @override
  String get downloadsHutatsu => 'Unduhan › Hutatsu';

  @override
  String get openHutatsuOnYourNphoneAndScan =>
      'Buka Hutatsu di\\nponselmu dan pindai';

  @override
  String
  get onTheHutatsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR =>
      'Di aplikasi Hutatsu di ponselmu, buka\\n\"Pasangkan TV\" lalu masukkan kode ini — atau pindai QR-nya.';

  @override
  String get openHutatsuOnYourTVAndSignInWithYourPhoneToSeeIt =>
      'Buka Hutatsu di TV-mu dan masuk dengan ponselmu untuk melihatnya.';

  @override
  String get reopenHutatsuToSeeRestoredLibrarySources =>
      'Buka lagi Hutatsu untuk melihat pustaka & sumber yang dipulihkan.';

  @override
  String get hutatsuProviders => 'Penyedia Hutatsu';

  @override
  String get addHutatsuRepo => 'Tambah repo Hutatsu';

  @override
  String get savedToDownloadsHutatsu => 'Disimpan ke Unduhan › Hutatsu';

  @override
  String get hutatsu => 'Hutatsu';

  @override
  String get danmakuShortLabel => 'Danmaku';

  @override
  String get mfaTitle => 'Autentikasi dua faktor';

  @override
  String get mfaSubtitle => 'Lindungi proses masuk dengan kode autentikator';

  @override
  String get mfaStatusOn => 'Aktif — kode wajib saat masuk';

  @override
  String get mfaStatusOff => 'Nonaktif';

  @override
  String get mfaStatusUnknown => 'Status tidak tersedia';

  @override
  String get mfaEnable => 'Aktifkan';

  @override
  String get mfaDisable => 'Nonaktifkan';

  @override
  String get mfaEnabledMessage =>
      'Autentikasi dua faktor aktif. Perangkat lain sudah dikeluarkan.';

  @override
  String get mfaDisabledMessage => 'Autentikasi dua faktor nonaktif.';

  @override
  String get mfaScanQr =>
      'Pindai kode QR ini dengan aplikasi autentikatormu, lalu masukkan kode 6 digit yang ditampilkan. Secret hanya ditampilkan sekali.';

  @override
  String get mfaManualSecret => 'Atau masukkan secret ini secara manual:';

  @override
  String get mfaCodeHint => 'Kode 6 digit';

  @override
  String get mfaVerify => 'Verifikasi';

  @override
  String get mfaChallengeTitle => 'Masukkan kodemu';

  @override
  String get mfaChallengeBody =>
      'Masukkan kode 6 digit dari aplikasi autentikatormu untuk menyelesaikan proses masuk.';

  @override
  String get mfaChallengeUnsupported =>
      'Akun ini memakai metode verifikasi masuk yang tidak bisa diselesaikan Hutatsu di sini. Batalkan untuk keluar di perangkat ini.';

  @override
  String get mfaInvalidCode =>
      'Kode itu tidak diterima. Periksa aplikasi autentikatormu dan coba lagi.';

  @override
  String get mfaMalformedCode => 'Masukkan kode 6 digit.';

  @override
  String get mfaCooldown => 'Terlalu banyak percobaan kode. Coba lagi nanti.';

  @override
  String get mfaNotEnabledOnServer =>
      'Autentikasi dua faktor belum diaktifkan untuk Hutatsu. Fitur ini harus diaktifkan dulu di dashboard Supabase.';

  @override
  String get mfaGateBlocked =>
      'Pengaturan dua faktor tidak tersedia untuk profil ini.';

  @override
  String get mfaUnavailable =>
      'Tidak bisa menyelesaikan itu. Periksa koneksimu dan coba lagi.';

  @override
  String get mfaAlreadyEnabled => 'Autentikasi dua faktor sudah aktif.';

  @override
  String get mfaNotEnabledOnAccount =>
      'Autentikasi dua faktor tidak aktif untuk akun ini.';

  @override
  String get mfaDisableBody =>
      'Masukkan kata sandi dan kode autentikator terkini. Akun yang hanya masuk lewat provider tidak punya kata sandi dan tidak bisa menonaktifkan ini di sini.';

  @override
  String get mfaWrongPassword => 'Kata sandi itu tidak diterima.';

  @override
  String get mfaEnableWarning =>
      'Sesudah verifikasi, perangkat lain dikeluarkan dan kode akan wajib di setiap proses masuk.';

  @override
  String get mfaCancelEnrollment => 'Batalkan penyiapan';

  @override
  String get statsShareBlocked =>
      'Berbagi tidak tersedia saat ini untuk melindungi privasi profil ini.';

  @override
  String get aspectRatio => 'Rasio aspek';

  @override
  String get portrait => 'Potret';

  @override
  String get controlSlotTop => 'Bilah atas';

  @override
  String get controlSlotLeft => 'Sisi kiri';

  @override
  String get controlSlotRight => 'Sisi kanan';

  @override
  String get controlSlotHidden => 'Tersembunyi';

  @override
  String get settingsProfiles => 'Profil';

  @override
  String settingsWatchingAs(String name) {
    return 'Menonton sebagai $name';
  }

  @override
  String get settingsSignInToSync => 'Masuk untuk sinkronisasi';

  @override
  String get settingsTvRemoteControlSubtitle =>
      'Kendalikan TV ini dengan ponsel Anda';

  @override
  String get settingsTvRemoteConnectSubtitle => 'Hubungkan ke TV Anda';

  @override
  String get settingsLinkService => 'Tautkan layanan';

  @override
  String settingsTrackersConnected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pelacak terhubung',
      one: '1 pelacak terhubung',
    );
    return '$_temp0';
  }

  @override
  String get settingsSourcePriority => 'Prioritas Sumber';

  @override
  String get settingsSourcePrioritySubtitle =>
      'Urutan Auto Resolve mencoba sumber';

  @override
  String get settingsThemeColour => 'Tema & warna';

  @override
  String get settingsThemeColourSubtitle => 'Warna aksen, mode gelap, dan font';

  @override
  String get settingsAppFace => 'Ikon, splash & banner';

  @override
  String get settingsAppFaceSubtitle =>
      'Tampilan aplikasi sebelum Anda membukanya';

  @override
  String get settingsPosterCards => 'Kartu poster';

  @override
  String get settingsPosterCardsSubtitle => 'Bentuk dan label kartu judul';

  @override
  String get settingsHomeRowsSubtitle =>
      'Baris yang tampil di Beranda dan urutannya';

  @override
  String get settingsSearchStyle => 'Gaya pencarian';

  @override
  String get settingsSearchStyleSubtitle =>
      'Pilih Klasik atau Baru untuk pencarian';

  @override
  String get settingsSearchStyleNew => 'Baru';

  @override
  String get settingsSearchLayoutSubtitle =>
      'Cara hasil dari berbagai sumber sejajar';

  @override
  String get settingsBatchDownloadStyleSubtitle =>
      'Tampilan lembar saat mengambil beberapa episode sekaligus';

  @override
  String get settingsHomeBanner => 'Banner Beranda';

  @override
  String get settingsHomeBannerBlurb =>
      'Cara judul unggulan tampil di Beranda.';

  @override
  String get settingsHutatsuLogs => 'Log Hutatsu';

  @override
  String get meteredPolicyTitle => 'Unduhan berkuota';

  @override
  String get meteredPolicySubtitle =>
      'Perilaku unduhan manual di data seluler. Roaming selalu bertanya dulu; unduhan otomatis tidak pernah memakai roaming.';

  @override
  String get meteredPolicyWarn => 'Tanya dulu';

  @override
  String get meteredPolicyWifiOnly => 'Wi-Fi saja';

  @override
  String get meteredPolicyAllow => 'Izinkan';

  @override
  String get meteredWarnTitle => 'Unduh di koneksi ini?';

  @override
  String get meteredWarnBody =>
      'Koneksi ini berkuota atau tidak terbukti tanpa kuota, jadi unduhan dapat memakai jatah data Anda.';

  @override
  String get roamingWarnBody =>
      'Anda tampaknya sedang roaming. Unduhan saat roaming bisa mahal.';

  @override
  String get offlineWarnBody =>
      'Anda tampaknya offline. Unduhan akan menunggu di antrean sampai koneksi kembali.';

  @override
  String get meteredDownloadAnyway => 'Tetap unduh';

  @override
  String get meteredWaitWifi => 'Tunggu Wi-Fi';

  @override
  String offlineReadySummary(int ready, int attention) {
    return '$ready siap offline · $attention perlu perhatian';
  }

  @override
  String get echoLyricsEmpty =>
      'Belum ada lirik. Impor file .lrc untuk lagu ini.';

  @override
  String get echoLyricsImport => 'Impor .lrc';

  @override
  String get echoLyricsInvalid => 'File itu tidak bisa dibaca sebagai lirik.';

  @override
  String get echoLyricsPlain => 'Lirik polos (tanpa waktu)';

  @override
  String get echoLyricsBlocked => 'Lirik tidak tersedia untuk lagu ini.';

  @override
  String get echoLyricsNotSaved =>
      'Tidak disimpan dalam mode ini: lirik impor hanya di memori.';

  @override
  String get betaSeriesNotConfigured =>
      'BetaSeries belum terkonfigurasi di build ini';

  @override
  String get spoilerShield => 'Perisai spoiler';

  @override
  String get spoilerShieldSubtitle =>
      'Buramkan sinopsis dan gambar episode yang belum ditonton; ketuk untuk membuka';

  @override
  String get spoilerHiddenTapToReveal =>
      'Spoiler tersembunyi — ketuk untuk membuka';

  @override
  String get echoPersonalRadio => 'Radio personal';

  @override
  String get portableExportFile => 'Ekspor format terbuka (JSON + CSV)';

  @override
  String get portableExportSubtitle =>
      'Data kamu sebagai tabel polos yang bisa dibaca aplikasi apa pun';

  @override
  String get portableExportTitle => 'Ekspor format terbuka?';

  @override
  String get portableExportWarning =>
      'Berkas ini TIDAK terenkripsi: siapa pun yang mendapatkannya bisa membaca daftar, riwayat, dan pengaturan kamu. Kata sandi dan token tidak disertakan.';

  @override
  String portableExportSaved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count berkas ekspor tersimpan di Downloads/Hutatsu.',
      one: '$count berkas ekspor tersimpan di Downloads/Hutatsu.',
    );
    return '$_temp0';
  }

  @override
  String get humanErrorOffline =>
      'Tidak ada koneksi. Periksa internetmu, lalu coba lagi.';

  @override
  String get humanErrorTimeout =>
      'Terlalu lama. Periksa koneksimu, lalu coba lagi.';

  @override
  String get humanErrorRateLimited =>
      'Terlalu banyak permintaan saat ini. Tunggu sebentar, lalu coba lagi.';

  @override
  String get humanErrorBlocked =>
      'Sumber ini memblokir permintaan. Buka di browser atau coba sumber lain.';

  @override
  String get humanErrorNotFound =>
      'Tidak ditemukan. Periksa tautannya, atau coba sumber lain.';

  @override
  String get humanErrorServer =>
      'Server sumber bermasalah. Tunggu sebentar, lalu coba lagi.';

  @override
  String get humanErrorInvalid =>
      'Data itu tidak bisa dibaca. Periksa tautannya, atau coba sumber lain.';

  @override
  String get humanErrorStorage =>
      'Hutatsu tidak bisa menyimpan ke perangkat ini. Bebaskan ruang, lalu coba lagi.';

  @override
  String get humanErrorUnknown =>
      'Terjadi kesalahan. Coba lagi, atau coba sumber lain.';

  @override
  String get brightnessSwipe => 'Geser kecerahan';

  @override
  String get volumeSwipe => 'Geser volume';

  @override
  String get swapBrightnessVolumeSides => 'Tukar sisi kecerahan dan volume';

  @override
  String get gestureSensitivity => 'Sensitivitas gestur';

  @override
  String get gestureSensitivityLow => 'Rendah';

  @override
  String get gestureSensitivityNormal => 'Normal';

  @override
  String get gestureSensitivityHigh => 'Tinggi';

  @override
  String get modePresetTitle => 'Mode preset';

  @override
  String get detailOfflineTitle => 'Luring — menampilkan detail tersimpan';

  @override
  String detailOfflineBody(String saved) {
    return 'Tersimpan $saved. Episode, chapter, dan progres mungkin belum terbaru sampai kamu terhubung lagi.';
  }

  @override
  String get detailOfflineJustNow => 'baru saja';

  @override
  String detailOfflineMinutesAgo(int minutes) {
    return '$minutes mnt lalu';
  }

  @override
  String detailOfflineHoursAgo(int hours) {
    return '$hours jam lalu';
  }

  @override
  String detailOfflineDaysAgo(int days) {
    return '$days hari lalu';
  }

  @override
  String get bulkSelect => 'Pilih massal';

  @override
  String get newSmartList => 'Daftar pintar baru';

  @override
  String get smartListName => 'Nama daftar pintar';

  @override
  String get addToCategory => 'Tambah ke kategori';

  @override
  String bulkRemoveConfirm(int count) {
    return 'Hapus $count judul dari daftar Anda?';
  }

  @override
  String get deleteSmartListConfirm =>
      'Hapus daftar pintar ini? Judul Anda tetap di daftar.';

  @override
  String get music => 'Musik';

  @override
  String get musicContinueListening => 'Lanjut dengar';

  @override
  String get musicFavorites => 'Favorit';

  @override
  String get musicPlaylists => 'Playlist kamu';

  @override
  String get musicCreatePlaylist => 'Buat playlist';

  @override
  String get musicPlaylistName => 'Nama playlist';

  @override
  String get musicAddToPlaylist => 'Tambah ke playlist';

  @override
  String get musicNoSource =>
      'Belum ada sumber musik yang menyala. Tambahkan indeks Echo dan nyalakan ekstensi musik untuk mengisi dashboard ini.';

  @override
  String get musicManageSources => 'Kelola sumber';

  @override
  String get musicSearchHint => 'Lagu, album, artis, atau playlist';

  @override
  String get musicAll => 'Semua';

  @override
  String get musicSongs => 'Lagu';

  @override
  String get musicEmptyFavorites =>
      'Belum ada favorit. Ketuk hati pada lagu untuk menyimpannya di sini.';

  @override
  String get musicEmptyHistory =>
      'Belum ada yang diputar. Lagu yang kamu putar akan muncul di sini.';

  @override
  String get musicEmptyPlaylists =>
      'Belum ada playlist. Buat satu lalu tambahkan lagu dari pencarian.';

  @override
  String get musicDownloadsNote =>
      'Belum ada unduhan. Unduh audiobook LibriVox dari menunya dan bab-babnya akan tinggal di sini untuk didengar offline.';

  @override
  String get musicDownloadUnavailable => 'Unduh (belum aktif)';

  @override
  String get musicClearHistory => 'Hapus';

  @override
  String get parentalControlsTitle => 'Kontrol orang tua';

  @override
  String get parentalControlsSubtitle =>
      'Batas lokal per profil, mati sampai orang tua menyalakannya';

  @override
  String get parentalControlsBlurb =>
      'Disimpan hanya di perangkat ini dan mati sampai orang tua menyalakannya untuk sebuah profil. Unduhan dan pemasangan ekstensi ditegakkan sekarang; penegakan waktu tonton di player dan reader belum terpasang.';

  @override
  String get parentalAdminBlocked =>
      'Hanya profil dewasa yang sudah termuat yang bisa mengubah kontrol orang tua. Profil Kids, incognito, bucket tamu, dan profil yang belum termuat diblokir.';

  @override
  String get parentalKidsProfile => 'Profil Kids';

  @override
  String get parentalNoPinWarning =>
      'PIN orang tua belum terpasang untuk profil ini. Siapa pun di profil dewasa bisa mengubah pengaturan ini.';

  @override
  String get parentalDailyLimit => 'Batas harian';

  @override
  String get parentalDailyLimitHint =>
      'Menit per hari. Nol adalah batas nyata: tidak ada apa pun hari ini. Menghapus batas berarti tanpa batas.';

  @override
  String get parentalMinutesPerDay => 'menit per hari';

  @override
  String get parentalNoLimit => 'Tanpa batas';

  @override
  String get parentalRemoveLimit => 'Hapus batas';

  @override
  String get parentalWindow => 'Jam yang diizinkan';

  @override
  String get parentalWindowHint =>
      'Mulai dan selesai sebagai HH:MM. Jendela boleh melewati tengah malam. Mulai dan selesai tidak boleh sama.';

  @override
  String get parentalWindowStart => 'Mulai';

  @override
  String get parentalWindowEnd => 'Selesai';

  @override
  String get parentalWindowAnyTime => 'Kapan saja';

  @override
  String get parentalRemoveWindow => 'Hapus jendela';

  @override
  String get parentalWhitelist => 'Hanya whitelist';

  @override
  String get parentalWhitelistSubtitle =>
      'Hanya judul di whitelist yang boleh ditonton atau diunduh. Whitelist kosong memblokir semuanya.';

  @override
  String get parentalWhitelistTitles => 'Judul';

  @override
  String get parentalWhitelistSources => 'Sumber';

  @override
  String get parentalAgeGate => 'Batas umur';

  @override
  String get parentalNoAgeGate => 'Tanpa batas umur';

  @override
  String get parentalAgeAll => 'Hanya semua umur';

  @override
  String get parentalAgeUpTo => 'Sampai umur';

  @override
  String get parentalBlockDownloads => 'Blokir unduhan';

  @override
  String get parentalBlockExtensions => 'Blokir pemasangan ekstensi';

  @override
  String get parentalReport => 'Laporan aktivitas lokal';

  @override
  String get parentalReportSubtitle =>
      'Hanya hitungan, disimpan di perangkat ini. Tanpa judul, tidak dikirim ke mana pun.';

  @override
  String get parentalReportEmpty => 'Belum ada hari laporan.';

  @override
  String get parentalReportSessions => 'sesi';

  @override
  String get parentalReportBlocked => 'terblokir';

  @override
  String get parentalPin => 'PIN orang tua';

  @override
  String get parentalPinSet => 'Pasang PIN orang tua';

  @override
  String get parentalPinChange => 'Ubah PIN orang tua';

  @override
  String get parentalPinEnter => 'Masukkan PIN orang tua';

  @override
  String get parentalPinUnlock => 'Buka kunci';

  @override
  String get parentalPinRequired =>
      'PIN orang tua melindungi pengaturan profil ini. Masukkan untuk melihat atau mengubahnya.';

  @override
  String get parentalPinFormat => 'Pakai PIN 4 atau 6 digit.';

  @override
  String get parentalPinLocked =>
      'PIN orang tua terkunci atau tidak terbaca. Pengaturan ini tetap terkunci.';

  @override
  String get parentalInvalidValue =>
      'Nilai itu tidak valid. Tidak ada yang diubah.';

  @override
  String get parentalReasonIdentity => 'profil belum termuat';

  @override
  String get parentalReasonWindow => 'di luar jam yang diizinkan';

  @override
  String get parentalReasonDailyLimit => 'batas harian tercapai';

  @override
  String get parentalReasonAgeGate => 'batas umur';

  @override
  String get parentalReasonWhitelist => 'tidak di whitelist';

  @override
  String get parentalReasonDownloads => 'unduhan diblokir';

  @override
  String get parentalReasonExtensions => 'ekstensi diblokir';

  @override
  String notificationsUnread(int count) {
    return 'Notifikasi, $count belum dibaca';
  }

  @override
  String get markRead => 'Tandai dibaca';

  @override
  String get inboxDownloadDone => 'Unduhan selesai';

  @override
  String get inboxDownloadFailed => 'Unduhan gagal';

  @override
  String inboxExtensionsUpdatedBody(int updated, int deferred) {
    return '$updated diperbarui · $deferred perlu konfirmasi di Sumber';
  }

  @override
  String get inboxPrivateHidden => 'Notifikasi disembunyikan dalam mode ini.';

  @override
  String get syncCenterTitle => 'Sinkronisasi';

  @override
  String get syncCenterTileHint => 'Status dan konflik sinkronisasi';

  @override
  String get syncCenterThisDevice => 'Perangkat ini';

  @override
  String get syncCenterOtherDevices => 'Perangkat lain';

  @override
  String get syncCenterOtherDevicesBody =>
      'Perangkat lain tidak terdaftar di aplikasi ini, jadi tidak bisa didaftar di sini. Perubahan dari perangkat lain muncul di bawah sebagai konflik, atau menahan lease profil selama perangkat itu menyinkronkan.';

  @override
  String get syncCenterLastSyncNever => 'Belum pernah sinkron di perangkat ini';

  @override
  String syncCenterLastSync(String time) {
    return 'Terakhir sinkron $time';
  }

  @override
  String syncCenterPending(int count) {
    return '$count menunggu sinkron';
  }

  @override
  String syncCenterConflicts(int count) {
    return 'Konflik ($count)';
  }

  @override
  String get syncCenterUpToDate => 'Semua sudah sinkron';

  @override
  String get syncCenterSyncNow => 'Sinkronkan sekarang';

  @override
  String get syncCenterSyncing => 'Menyinkronkan…';

  @override
  String get syncCenterPausedKids => 'Sinkronisasi dijeda untuk profil Anak.';

  @override
  String get syncCenterPausedIncognito =>
      'Sinkronisasi mati selama incognito menyala. Tidak ada yang sinkron saat incognito.';

  @override
  String get syncCenterPausedGuest =>
      'Sinkronisasi dijeda untuk penggunaan tamu. Masuk untuk menyinkronkan.';

  @override
  String get syncCenterPausedIdentity =>
      'Sinkronisasi dijeda sampai profil selesai dimuat.';

  @override
  String get syncCenterPausedSignIn => 'Masuk untuk sinkron antar perangkat.';

  @override
  String get syncCenterUnavailable => 'Sinkronisasi tidak tersedia saat ini.';

  @override
  String get syncCenterNoConflicts =>
      'Tidak ada konflik. Perubahan dari perangkat lain yang bentrok dengan perangkat ini akan muncul di sini untuk kamu pilih.';

  @override
  String get syncCenterConflictTitle => 'Selesaikan konflik';

  @override
  String get syncCenterConflictBody =>
      'Item ini berubah di perangkat ini dan di perangkat lain. Tidak ada versi yang ditimpa.';

  @override
  String get syncCenterKeepThisDevice => 'Pakai versi perangkat ini';

  @override
  String get syncCenterKeepOtherDevice => 'Pakai versi perangkat lain';

  @override
  String get syncCenterConfirmKeepThis =>
      'Versi perangkat ini akan menggantikan versi perangkat lain saat sinkron.';

  @override
  String get syncCenterConfirmKeepOther =>
      'Versi perangkat lain tetap dipakai dan perubahan perangkat ini dibuang.';

  @override
  String get syncCenterDeleted => 'dihapus';

  @override
  String get syncCenterEdited => 'diubah';

  @override
  String syncCenterServerVersion(int version) {
    return 'versi $version';
  }

  @override
  String syncCenterDetected(String time) {
    return 'terdeteksi $time';
  }

  @override
  String get syncCenterLeaseHeld =>
      'Sebuah profil sedang dipakai di perangkat lain; sebagian perubahan menunggu.';

  @override
  String get syncCenterErrorGeneric =>
      'Sinkron terakhir tidak selesai. Perubahan tetap antre di perangkat ini.';

  @override
  String get syncCollectionReadingHistory => 'Riwayat bacaan';

  @override
  String get syncCollectionSeriesGroups => 'Grup seri';

  @override
  String get syncCollectionSubscriptions => 'Langganan';

  @override
  String get syncCollectionBackup => 'Cadangan';

  @override
  String get accessibilityTitle => 'Aksesibilitas';

  @override
  String get accessibilitySubtitle =>
      'Ukuran font, kontras, gerak, dan subtitle';

  @override
  String get accessibilityBlurb =>
      'Coba tiap perubahan di pratinjau dulu. Tidak ada yang berubah sampai kamu ketuk Terapkan dan konfirmasi; Batal membuang draf.';

  @override
  String get accessibilityPreview => 'Pratinjau';

  @override
  String get accessibilityPreviewSample =>
      'Rubah cokelat cepat melompati anjing malas';

  @override
  String get accessibilityFontSize => 'Ukuran font';

  @override
  String get accessibilityFontSizeHint =>
      'Ukuran teks aplikasi, di atas ukuran teks sistem';

  @override
  String get accessibilityHighContrast => 'Kontras tinggi';

  @override
  String get accessibilityHighContrastHint =>
      'Teks sekunder dan pembatas lebih kuat';

  @override
  String get accessibilityReduceMotion => 'Kurangi gerak';

  @override
  String get accessibilityReduceMotionHint =>
      'Matikan animasi daftar dan gerakan lain';

  @override
  String get accessibilitySubtitleSize => 'Ukuran subtitle';

  @override
  String get accessibilitySubtitleSizeHint =>
      'Ukuran teks subtitle di pemutar; gaya lengkap tetap di pemutar';

  @override
  String get accessibilityConfirmTitle => 'Terapkan perubahan ini?';

  @override
  String get accessibilityConfirmBody =>
      'Pengaturan aksesibilitas ini akan disimpan di perangkat ini.';

  @override
  String get accessibilityConfirmSessionBody =>
      'Incognito aktif, jadi pengaturan ini hanya berlaku sesi ini dan tidak disimpan.';

  @override
  String get accessibilityBlocked =>
      'Hanya profil dewasa yang sudah termuat yang bisa mengubah pengaturan aksesibilitas. Profil Kids dan profil yang belum termuat diblokir.';

  @override
  String get accessibilitySessionOnly =>
      'Incognito aktif: perubahan hanya berlaku sesi ini dan tidak disimpan.';

  @override
  String get accessibilitySaved => 'Pengaturan aksesibilitas disimpan';

  @override
  String get accessibilitySessionApplied => 'Diterapkan hanya untuk sesi ini';

  @override
  String get accessibilityUnsaved =>
      'Perubahan belum disimpan — hanya pratinjau sampai diterapkan';

  @override
  String get dataSaver => 'Hemat Data';

  @override
  String get dataSaverSubtitle =>
      'Satu saklar membatasi pemakaian data di semua permukaan';

  @override
  String get dataSaverBlurb =>
      'Selama Hemat Data aktif, Hutatsu memakai lebih sedikit kuota di semua permukaan di bawah. Pengaturan tersimpanmu tidak diubah — mematikan Hemat Data mengembalikannya persis seperti semula.';

  @override
  String get dataSaverEffectQuality => 'Kualitas stream otomatis dibatasi 480p';

  @override
  String get dataSaverEffectPrefetch =>
      'Tidak ada prefetch spekulatif di halaman Detail';

  @override
  String get dataSaverEffectImages =>
      'Poster dan backdrop dimuat satu ukuran lebih kecil';

  @override
  String get dataSaverEffectDownloads =>
      'Unduhan pintar dan torrent menunggu Wi-Fi';

  @override
  String get dataSaverEffectTrailer => 'Trailer Detail tidak putar otomatis';

  @override
  String get dataSaverManualNote =>
      'Memilih kualitas lebih tinggi manual di player tetap bisa — Hemat Data hanya membatasi pilihan otomatis.';

  @override
  String get scheduleExportFailed =>
      'Kalender tidak dapat diekspor di perangkat ini.';

  @override
  String get managedExtensionsChangelog => 'Catatan perubahan';

  @override
  String get echoLyricsTranslate => 'Terjemahan';

  @override
  String get echoLyricsOffset => 'Offset';

  @override
  String get echoLyricsTranslateFailed =>
      'Terjemahan tidak tersedia untuk lirik ini.';

  @override
  String get audioEq => 'EQ Audio';

  @override
  String get audioEqPresetFlat => 'Datar';

  @override
  String get audioEqPresetDialog => 'Dialog';

  @override
  String get audioEqPresetBass => 'Bass';

  @override
  String get audioEqPresetDetail => 'Detail';

  @override
  String get audioEqPresetNight => 'Malam';

  @override
  String audioEqToast(String preset) {
    return 'EQ Audio: $preset';
  }

  @override
  String get haptics => 'Getaran sentuh';

  @override
  String get hapticIntensityLight => 'Ringan';

  @override
  String get hapticIntensityFull => 'Penuh';

  @override
  String get spoilerShieldUnavailableSubtitle =>
      'Tidak tersedia sebelum profilmu termuat.';

  @override
  String get spoilerShieldReveal => 'Ketuk untuk membuka spoiler';

  @override
  String get modeIndicatorOffline => 'Luring';

  @override
  String get themeAndColour => 'Tema & warna';

  @override
  String get backgroundColour => 'Warna latar';

  @override
  String get backgroundColourSubtitle =>
      'Di belakang setiap layar; Beranda dan Detail memakai rona adaptif saat aktif. Tetap gelap agar teks terbaca';

  @override
  String get adaptiveColour => 'Warna adaptif';

  @override
  String get adaptiveColourSubtitle =>
      'Memberi rona latar Beranda dan Detail dari warna poster';

  @override
  String get posterAccent => 'Aksen poster';

  @override
  String get posterAccentSubtitle =>
      'Warna aksen mengikuti poster di Beranda dan Detail. Mati berarti aksen pilihanmu tetap dipakai. Tidak dipakai di TV, profil Anak, atau mode incognito.';

  @override
  String get titleArtwork => 'Karya judul';

  @override
  String get titleArtworkSubtitle =>
      'Tampilkan logo judul resmi, bukan teks biasa, di Detail';

  @override
  String get appFont => 'Font aplikasi';

  @override
  String get appFontSubtitle => 'Semua isi aplikasi digambar dengan font ini';

  @override
  String get behaviour => 'Perilaku';

  @override
  String get reverseEpisodeListAlwaysOn => 'Selalu balik daftar episode';

  @override
  String get reverseEpisodeListSubtitle =>
      'Setiap layar detail terbuka dari yang terbaru; tombol daftar tetap membaliknya untuk kunjungan itu';

  @override
  String get hapticFeedback => 'Umpan balik haptik';

  @override
  String get hapticFeedbackSubtitle =>
      'Getaran kecil saat ketukan dan gestur; tidak pernah di profil Anak atau incognito';

  @override
  String get turnOffPureBlackBackgroundFirst =>
      'Matikan Latar hitam pekat dulu';

  @override
  String backgroundColourPreview(String hueName) {
    return '$hueName · pratinjau';
  }

  @override
  String get colourOrange => 'Oranye';

  @override
  String get colourLime => 'Limau';

  @override
  String get colourTeal => 'Toska';

  @override
  String get colourCyan => 'Sian';

  @override
  String get colourAzure => 'Biru langit';

  @override
  String get colourBlue => 'Biru';

  @override
  String get colourIndigo => 'Nila';

  @override
  String get colourViolet => 'Ungu';

  @override
  String get colourMagenta => 'Magenta';

  @override
  String get colourMuted => 'Redup';

  @override
  String get colourSoft => 'Lembut';

  @override
  String get colourRich => 'Kaya';

  @override
  String get colourFull => 'Penuh';

  @override
  String get colourDim => 'Gelap lembut';

  @override
  String get colourDeep => 'Dalam';

  @override
  String get colourMax => 'Maks';

  @override
  String get systemDefaultFontSubtitle => 'Font bawaan ponselmu';

  @override
  String get fontPreviewSubtitle => 'Tonton anime, film, dan serial';

  @override
  String get downloadsOnFirstUse => 'Diunduh saat pertama dipakai';

  @override
  String get fontDownloadFailed => 'Font tidak bisa diunduh — masih online?';

  @override
  String get posterCardsTitle => 'Kartu poster';

  @override
  String get posterCardsSubtitle => 'Bentuk dan label kartu judul';

  @override
  String get posterCardShape => 'Bentuk';

  @override
  String get posterCardPortrait => 'Potret';

  @override
  String get posterCardLandscape => 'Lanskap';

  @override
  String get posterCardLandscapeNote =>
      'Lanskap memakai backdrop bila tersedia. Jika tidak, poster penuh ditampilkan tanpa dipotong.';

  @override
  String get posterCardSizeSection => 'Ukuran';

  @override
  String get posterPortraitCardSize => 'Ukuran kartu potret';

  @override
  String get posterLandscapeCardSize => 'Ukuran kartu lanskap';

  @override
  String get posterCardSizeNote =>
      'Ukuran kartu berlaku untuk baris dan kisi poster di seluruh aplikasi.';

  @override
  String get posterCardTitleSection => 'Judul';

  @override
  String get posterTitlePlacement => 'Posisi judul';

  @override
  String get posterTitlePlacementAutomatic => 'Otomatis';

  @override
  String get posterTitlePlacementInside => 'Di dalam gambar';

  @override
  String get posterTitlePlacementBelow => 'Di bawah gambar';

  @override
  String get posterCardTitleArtwork => 'Karya seni judul';

  @override
  String get posterCardTitleArtworkSubtitle =>
      'Pakai logo asli bila tersedia; jika tidak, tampilkan teks';

  @override
  String get posterCardLabels => 'Label';

  @override
  String get posterSourceReportedSubtitle =>
      'Ditampilkan bila sumber melaporkannya';

  @override
  String get posterSubDubBadge => 'Sub / dub';

  @override
  String get posterScoreBadgeSubtitle => 'Nilai katalog bila tersedia';

  @override
  String get posterGenreBadgeSubtitle => 'Genre pertama yang tersedia';

  @override
  String get posterGenreLandscapeOnlySubtitle =>
      'Hanya tersedia pada kartu lanskap';

  @override
  String get posterAdultBadge => 'Rating 18+';

  @override
  String get posterAdultBadgeSubtitle =>
      'Hanya untuk judul yang secara eksplisit ditandai dewasa';

  @override
  String get posterWatchProgressBadge => 'Progres tontonan';

  @override
  String get posterWatchProgressBadgeSubtitle =>
      'Hanya bila tracker menyediakan jumlah yang sudah ditonton';

  @override
  String get posterCardSizeSmall => 'Kecil';

  @override
  String get posterCardSizeLarge => 'Besar';

  @override
  String get modeKids => 'Anak';

  @override
  String get modeKidsActive => 'Mode anak aktif';

  @override
  String get modeOffline => 'Luring';

  @override
  String get modeOfflineActive => 'Luring, tidak ada koneksi internet';

  @override
  String get coachMarkGotIt => 'Mengerti';

  @override
  String get coachMarksSetting => 'Petunjuk fitur';

  @override
  String get coachMarksSettingSubtitle =>
      'Tampilkan petunjuk sekali muncul saat fitur pertama kali tampil';

  @override
  String get coachMarkSettingsSearchTitle => 'Temukan pengaturan dengan cepat';

  @override
  String get coachMarkSettingsSearchBody =>
      'Ketik di kotak pencarian di atas untuk langsung menuju pengaturan tanpa membuka semua bagian.';

  @override
  String get coachMarkDownloadsTitle => 'Unduhanmu ada di sini';

  @override
  String get coachMarkDownloadsBody =>
      'Episode dan bab yang kamu unduh tampil di sini dan bisa diputar offline. Buka judul untuk mengelola episodenya.';

  @override
  String get globalCatalog => 'Katalog global';

  @override
  String get globalCatalogUnavailable =>
      'Katalog global tidak dapat dijangkau.';

  @override
  String get detailEpisodeSourceMatrixTitle => 'Ketersediaan episode × sumber';

  @override
  String get detailEpisodeSourceMatrixNote =>
      'Sumber muncul setelah episode ter-resolve atau terunduh. Episode yang belum dicek berarti belum diketahui, bukan tidak tersedia, dan sumber yang tidak ada di daftar hasil resolve bukan bukti sumber itu tidak punya episodenya.';

  @override
  String get detailEpisodeSourceAvailable => 'Tersedia';

  @override
  String get detailEpisodeSourceNotInResolve => 'Tidak ada di hasil resolve';

  @override
  String get detailEpisodeSourceUnknown => 'Belum diketahui';

  @override
  String get detailEpisodeSourceSubtitle => 'Subtitle';

  @override
  String get detailEpisodeSourceSubtitleUnknown => 'belum diketahui';

  @override
  String get detailEpisodeSourceSubtitleNone => 'tidak ada di sumber ini';

  @override
  String get detailEpisodeSourceAudioUnknown => 'belum diketahui';

  @override
  String detailEpisodeSourceUnknownEpisodes(int count) {
    return '$count episode belum dicek';
  }

  @override
  String detailEpisodeSourceMoreSources(int count) {
    return '$count sumber lain yang diketahui tidak ditampilkan';
  }

  @override
  String get localLibraryTitle => 'Perpustakaan lokal';

  @override
  String get localLibrarySubtitle =>
      'Berkas EPUB, CBZ, dan PDF di perangkat ini';

  @override
  String get localLibraryImport => 'Impor buku';

  @override
  String get localLibraryEmpty =>
      'Belum ada buku lokal. Impor berkas EPUB, CBZ, atau PDF.';

  @override
  String get localLibraryGateClosed =>
      'Perpustakaan lokal tidak tersedia untuk profil ini saat ini.';

  @override
  String localLibraryNoReader(String format) {
    return 'Belum ada pembaca untuk $format. Berkas tetap tersimpan di perpustakaan lokalmu.';
  }

  @override
  String get localLibraryDeleteTitle => 'Hapus buku ini?';

  @override
  String get localLibraryDeleteBody =>
      'Berkas hasil impor akan dihapus dari perangkat ini.';

  @override
  String get localLibraryDeleteFailed => 'Buku itu tidak bisa dihapus.';

  @override
  String get localLibraryImportFailed => 'Berkas itu tidak bisa diimpor.';

  @override
  String get localLibraryImported => 'Buku terimpor';

  @override
  String get localLibraryAlreadyPresent =>
      'Buku itu sudah ada di perpustakaan lokalmu.';

  @override
  String get localLibraryOpenFailed => 'Buku itu tidak bisa dibuka.';

  @override
  String get subtitleStyleLocked =>
      'Gaya subtitle terkunci untuk profil Anak, incognito, atau saat profil masih dimuat.';

  @override
  String get supportSubtitle =>
      'Laporkan masalah dan pratinjau persis apa yang dikirim. Tidak ada yang meninggalkan perangkat ini tanpa persetujuanmu.';

  @override
  String get supportCategory => 'Kategori';

  @override
  String get supportCategoryBug => 'Bug';

  @override
  String get supportCategoryCrash => 'Crash';

  @override
  String get supportCategoryPlayback => 'Pemutaran';

  @override
  String get supportCategoryReader => 'Pembaca';

  @override
  String get supportCategoryOther => 'Lainnya';

  @override
  String get supportNote => 'Apa yang terjadi?';

  @override
  String get supportNoteHint =>
      'Jelaskan masalahnya, dan apa yang kamu harapkan.';

  @override
  String get supportContextTitle => 'Konteks yang akan dikirim';

  @override
  String get supportIncludeLogs => 'Sertakan log diagnostik';

  @override
  String get supportIncludeLogsBody =>
      'Lampirkan log dalam aplikasi dan konteks di atas agar masalah bisa direproduksi. Rahasia disamarkan sebelum dikirim.';

  @override
  String get supportSend => 'Kirim laporan';

  @override
  String get supportShareText => 'Bagikan sebagai teks';

  @override
  String supportCooldown(int seconds) {
    return 'Tunggu $seconds dtk';
  }

  @override
  String get crashReportsBody => 'Kirim laporan crash anonim';

  @override
  String get statsStreakToggle => 'Tampilkan runtutan';

  @override
  String get statsStreakToggleHint =>
      'Menyembunyikan runtutan tidak menghentikan pencatatan atau menghapus riwayat. Nyalakan lagi untuk melihat hitungan sebenarnya.';

  @override
  String get becauseYouLessLikeThis => 'Kurangi seperti ini';

  @override
  String get becauseYouLessLikeThisDone =>
      'Siap — kami akan mengurangi yang seperti ini.';

  @override
  String get scheduleViewList => 'Daftar';

  @override
  String get scheduleViewCalendar => 'Kalender';

  @override
  String get scheduleWeekPrevious => 'Minggu sebelumnya';

  @override
  String get scheduleWeekNext => 'Minggu berikutnya';

  @override
  String get scheduleWeekCurrent => 'Minggu ini';

  @override
  String get scheduleCalendarEmptyDay => 'Tidak ada episode yang diikuti';

  @override
  String get scheduleCalendarEmptyWeek =>
      'Tidak ada episode yang diikuti minggu ini';

  @override
  String get scheduleCalendarHidden =>
      'Kalender mingguan disembunyikan untuk profil Anak dan mode samaran.';

  @override
  String get schedulePartialAiring =>
      'Sebagian jadwal tayang gagal dimuat — daftar ini mungkin tidak lengkap.';

  @override
  String get modeIndicatorKids => 'Anak';

  @override
  String get emailRequired => 'Email wajib diisi';

  @override
  String get invalidEmail => 'Masukkan alamat email yang valid';

  @override
  String get passwordRequired => 'Kata sandi wajib diisi';

  @override
  String get nameRequired => 'Nama wajib diisi';

  @override
  String get passwordWeak => 'Lemah';

  @override
  String get passwordFair => 'Cukup';

  @override
  String get passwordStrong => 'Kuat';

  @override
  String get passwordVeryStrong => 'Sangat kuat';

  @override
  String get navStyleSection => 'Gaya navigasi';

  @override
  String get navStyleDock => 'Dock';

  @override
  String get navStyleLiquidGlass => 'Kaca cair';

  @override
  String get navGlassQualitySection => 'Kualitas kaca';

  @override
  String get navGlassQualityPremium => 'Premium';

  @override
  String get navGlassQualityStandard => 'Standar';

  @override
  String get navGlassQualityPremiumSubtitle => 'Efek kaca paling detail';

  @override
  String get navGlassQualityStandardSubtitle =>
      'Efek lebih ringan agar gulir lebih mulus';

  @override
  String get navGlassBlurBackground => 'Blur latar belakang';

  @override
  String get navGlassBlurBackgroundSubtitle =>
      'Melembutkan artwork di belakang navbar cair';

  @override
  String get navLiquidBehavior => 'Perilaku navigasi';

  @override
  String get navKeepExpanded => 'Jaga navigasi tetap terbuka';

  @override
  String get navKeepExpandedSubtitle =>
      'Jaga tab dan label tetap terlihat saat menggulir';

  @override
  String get navNavbarVisibility => 'Visibilitas navbar';

  @override
  String get navVisibilityOffDefault => 'Mati (bawaan)';

  @override
  String get navVisibilityOff => 'Mati';

  @override
  String get navVisibilitySubtitle =>
      'Menggelapkan seluruh latar kaca agar ikon lebih jelas.';

  @override
  String get navChangeContentMode => 'Ganti mode konten';

  @override
  String get navGlassTint => 'Warna kaca';

  @override
  String get navGlassTintSubtitle => 'Atur tab bar dan tombol mode bersamaan.';

  @override
  String get navGlassTintWhite => 'Putih';

  @override
  String get navGlassTintBlack => 'Hitam';

  @override
  String navGlassTintBlackPercent(int percent) {
    return '$percent% warna hitam';
  }

  @override
  String get downloadQueueTitle => 'Antrean unduhan';

  @override
  String get downloadQueueDragPriority => 'Seret untuk mengatur prioritas';

  @override
  String get downloadQueueWaitingWifi => 'Menunggu Wi-Fi (koneksi bermeter)';

  @override
  String get downloadQueueQueued => 'Dalam antrean';

  @override
  String get downloadQueueFailedNoReason =>
      'Unduhan gagal. Alasan tidak tercatat.';

  @override
  String downloadQueueSpaceDownloaded(String size) {
    return 'Terunduh $size';
  }

  @override
  String downloadQueueSpaceNeedsMore(String size) {
    return 'antrean butuh sekitar $size lagi';
  }

  @override
  String downloadQueueUnknownSizeQueued(int count) {
    return '$count dalam antrean, ukuran tidak diketahui';
  }

  @override
  String downloadQueueUnknownSizeDownloaded(int count) {
    return '$count terunduh, ukuran tidak diketahui';
  }

  @override
  String get downloadQueueBlockedIdentity =>
      'Antrean unduhan belum tersedia sampai profil Anda termuat.';

  @override
  String get downloadQueueBlockedIncognito =>
      'Antrean unduhan tidak tersedia saat mode incognito aktif.';

  @override
  String get readerBookmarksNotes => 'Penanda & catatan';

  @override
  String get readerMarksSessionOnly =>
      'Hanya sesi ini — tidak ada yang disimpan.';

  @override
  String get readerMarksEmpty => 'Belum ada halaman bertanda di bab ini.';

  @override
  String readerMarkPage(int page) {
    return 'Halaman $page';
  }

  @override
  String get readerMarkEditNote => 'Ubah catatan';

  @override
  String get readerMarkRemove => 'Hapus tanda';

  @override
  String readerMarkNoteOnPage(int page) {
    return 'Catatan di halaman $page';
  }

  @override
  String get readerBookmarkPage => 'Tandai halaman';

  @override
  String get readerRemovePageBookmark => 'Hapus penanda halaman';

  @override
  String readerMarkNoteTitle(int page) {
    return 'Catatan · halaman $page';
  }

  @override
  String get readerMarkNoteHint => 'Tulis catatan untuk halaman ini';

  @override
  String get onboardingReplay => 'Putar ulang onboarding';

  @override
  String get onboardingYouAreSignedIn => 'Kamu sudah masuk';

  @override
  String get onboardingContinueWithoutAccount => 'Lanjut tanpa akun';

  @override
  String get onboardingContinueWithoutAccountBody =>
      'Datamu hanya disimpan di ponsel ini. Akun menyinkronkan Daftar Saya dan riwayat antarperangkat.';

  @override
  String get onboardingMakeItYours => 'Buat jadi milikmu';

  @override
  String onboardingPersonalIntro(int max) {
    return 'Pilih hingga $max genre dan Beranda akan menyiapkan baris khusus untuknya. Sudah mencatat daftarmu di tempat lain? Hubungkan akun itu dan bawa daftarmu sendiri.';
  }

  @override
  String onboardingPickGenresHint(int max) {
    return 'Pilih hingga $max genre.';
  }

  @override
  String get onboardingBringYourList => 'Bawa daftarmu';

  @override
  String get onboardingBringYourListBody =>
      'Hanya daftarmu sendiri yang dibaca, entri privat dilewati, dan tidak ada isi Daftar Saya yang ditimpa.';

  @override
  String get onboardingImportMyList => 'Impor daftar saya';

  @override
  String get onboardingSkipForNow => 'Lewati dulu';

  @override
  String get onboardingBlockIncognito =>
      'Mode penyamaran aktif, jadi tidak ada data pribadi yang disimpan atau diimpor. Kamu bisa mengaturnya nanti dari Pengaturan.';

  @override
  String get onboardingBlockIdentityLoading =>
      'Profilmu masih dimuat, jadi penyiapan pribadi berhenti sejenak. Lanjut sekarang dan atur nanti dari Pengaturan.';

  @override
  String get onboardingBlockNeedsAccount =>
      'Mengimpor ke Daftar Saya butuh akun Hutatsu. Pilihan genre tetap bekerja tanpa akun.';

  @override
  String get onboardingImportEmpty =>
      'Tidak ada yang diimpor: daftarnya kosong, atau tidak bisa dibaca. Kamu bisa mencoba lagi nanti.';

  @override
  String onboardingImportAdded(int count) {
    return '$count ditambahkan ke Daftar Saya';
  }

  @override
  String onboardingImportAlreadyThere(int count) {
    return '$count sudah ada';
  }

  @override
  String onboardingImportPrivateSkipped(int count) {
    return '$count entri privat dilewati';
  }

  @override
  String onboardingImportLeftForLater(int count) {
    return '$count ditinggalkan untuk impor berikutnya (terbaru dulu)';
  }

  @override
  String onboardingImportFailed(int count) {
    return '$count gagal';
  }

  @override
  String get onboardingImportStoppedEarly =>
      'berhenti lebih awal — tidak ada hal lain yang diubah';

  @override
  String get profileTurnOffWhoWatchingTitle =>
      'Matikan \"Siapa yang menonton?\"';

  @override
  String get profileTurnOffWhoWatchingBody =>
      'Aplikasi akan langsung membuka profil aktif — tanpa PIN saat dibuka. PIN profil tetap aktif untuk berganti profil di dalam aplikasi.';

  @override
  String get profileDeleteTitle => 'Hapus profil?';

  @override
  String profileDeleteBody(String name) {
    return 'Hapus $name beserta daftar tersimpan dan progresnya dari akun ini?';
  }

  @override
  String profileRecoveryTitle(String name) {
    return '$name hanya ada di ponsel ini';
  }

  @override
  String get profileRecoveryBody =>
      'Profil ini tidak ada di sinkronisasi cloud. Mungkin dibuat saat offline atau dihapus di perangkat lain. Pulihkan hanya jika kamu ingin profil ini ada di semua perangkatmu. Data lokalnya aman apa pun pilihanmu.';

  @override
  String get profileDontAskAgain => 'Jangan tanya lagi';

  @override
  String get profileRestoreToCloud => 'Pulihkan ke cloud';

  @override
  String get profileRestoreFailed =>
      'Tidak dapat memulihkan profil. Coba lagi nanti.';

  @override
  String get profileWhoWatching => 'Siapa yang menonton?';

  @override
  String get profilePickUpLeftOff => 'Lanjutkan dari tempat terakhir.';

  @override
  String profileReadyNextWatch(String name) {
    return 'Siap menonton berikutnya, $name?';
  }

  @override
  String get profileChooseWhoWatching =>
      'Pilih siapa yang menonton. Setiap profil punya daftar dan progresnya sendiri.';

  @override
  String get profileAskWhoOnLaunch =>
      'Tanya siapa yang menonton saat aplikasi dibuka';

  @override
  String get profileAskWhoOnLaunchSubtitle =>
      'Jika mati, aplikasi langsung membuka profil aktif, meskipun punya PIN.';

  @override
  String get profileAskOnLaunch => 'Tanya saat aplikasi dibuka';

  @override
  String get profileAskOnLaunchSubtitle =>
      'Tampilkan pemilih profil saat aplikasi dibuka.';

  @override
  String get profileCreateAnother => 'Buat profil lain di akun ini';

  @override
  String profileMaxReachedCount(int max) {
    return 'Maksimum $max profil tercapai';
  }

  @override
  String get profileMaxReached => 'Jumlah profil maksimum tercapai';

  @override
  String get profileManageProfiles => 'Kelola profil';

  @override
  String get profileOtherProfiles => 'Profil lain';

  @override
  String get profileCurrentProfile => 'Profil saat ini';

  @override
  String get profileSwitchProfileAction => 'Ganti profil';

  @override
  String profileRecover(String name) {
    return 'Pulihkan $name';
  }

  @override
  String get profileAvailableDeviceOnly => 'Hanya tersedia di perangkat ini';

  @override
  String get profileLockedProfile => 'Profil terkunci';

  @override
  String profileSelectProfile(String name) {
    return 'Pilih profil $name';
  }

  @override
  String profileEditNamed(String name) {
    return 'Edit $name';
  }

  @override
  String profileDeleteNamed(String name) {
    return 'Hapus $name';
  }

  @override
  String get profileDefaultProfile => 'Profil bawaan';

  @override
  String get profileLockSaveRecoveryCode => 'Simpan kode pemulihan Anda';

  @override
  String get profileLockRecoveryCodePrivateBody =>
      'Jaga kode ini tetap rahasia. Anda memerlukannya jika lupa PIN profil ini. Mengganti PIN akan mengganti kode ini.';

  @override
  String get profileLockSavedIt => 'Sudah saya simpan';

  @override
  String profileLockDigitsEntered(int count) {
    return '$count digit dimasukkan';
  }

  @override
  String get profileLockBackspace => 'Hapus mundur';

  @override
  String get profileLockEnter46DigitPin => 'Masukkan PIN 4 atau 6 digit.';

  @override
  String get profileLockPreviousPinBody =>
      'Jika perangkat ini memakai PIN berbeda sebelum sinkronisasi, masukkan PIN sebelumnya juga.';

  @override
  String get profileLockPreviousPinHint => 'PIN sebelumnya di perangkat ini';

  @override
  String get profileLockForgotPin => 'Lupa PIN?';

  @override
  String get profileLockEnterCurrentPin => 'Masukkan PIN Anda saat ini.';

  @override
  String profileLockEnterAllDigits(int length) {
    return 'Masukkan semua $length digit.';
  }

  @override
  String get profileLockChoose46DigitPin => 'Pilih PIN 4 atau 6 digit.';

  @override
  String get profileLockRemoveTitle => 'Hapus kunci profil';

  @override
  String get profileLockEnableFingerprint => 'Aktifkan sidik jari';

  @override
  String get profileLockCurrentPin => 'PIN saat ini';

  @override
  String get profileLockEnterNewPin => 'Masukkan PIN baru';

  @override
  String get profileLockChooseNew46DigitPin => 'Pilih PIN baru 4 atau 6 digit';

  @override
  String get profileLockUseFingerprintOnPhone =>
      'Gunakan sidik jari di ponsel ini';

  @override
  String get profileLockFingerprintBody =>
      'PIN Anda tetap berfungsi. Perangkat lain mempertahankan pengaturannya sendiri.';

  @override
  String get profileLockChoosePinLength => 'Pilih panjang PIN Anda';

  @override
  String profileLockDigitsCount(int length) {
    return '$length digit';
  }

  @override
  String get profileLockUseKeypad => 'Gunakan keypad PIN';

  @override
  String get profileLockUseLegacyPin => 'Gunakan PIN lama';

  @override
  String get profileLockEditCurrentPin => 'Edit PIN saat ini';

  @override
  String get profileLockChangePinLength => 'Ubah panjang PIN';

  @override
  String get profileLockRecoverTitle => 'Pulihkan PIN profil';

  @override
  String get profileLockRecoverBody =>
      'Gunakan kode pemulihan rahasia yang disimpan saat PIN profil ini dibuat.';

  @override
  String get profileLockRecoveryCodeHint => 'Kode pemulihan';

  @override
  String get profileLockNewPinHint => 'PIN baru (4 atau 6 digit)';

  @override
  String get profileLockResetPin => 'Atur ulang PIN';

  @override
  String get accountExportTitle => 'Ekspor data saya';

  @override
  String get accountExportBody =>
      'Membuat file JSON berisi akun, profil, perpustakaan, riwayat, pengaturan, dan notifikasi Anda. Kata sandi, token, dan rahasia tidak pernah disertakan. Konfigurasi sumber ditinggalkan karena dapat berisi kredensial — gunakan Cadangan & Pulihkan untuk itu.';

  @override
  String get accountExportUnavailable =>
      'Ekspor tidak tersedia saat ini. Tidak ada yang diekspor.';

  @override
  String get accountExportShareSubject => 'Ekspor data Hutatsu';

  @override
  String get accountExportShareFailed => 'Tidak dapat membagikan file ekspor.';

  @override
  String get accountDeleted => 'Akun Anda telah dihapus.';

  @override
  String get accountDeleteReauthFailed =>
      'Autentikasi ulang gagal. Akun Anda tidak dihapus.';

  @override
  String get accountDeleteServerUnavailable =>
      'Penghapusan akun belum tersedia di server. Akun Anda tidak dihapus.';

  @override
  String get accountDeleteServerFailed =>
      'Server tidak dapat menghapus akun Anda. Akun tidak dihapus — coba lagi nanti.';

  @override
  String get accountDeleteMfaUnknown =>
      'Tidak dapat memeriksa status dua faktor. Akun Anda tidak dihapus.';

  @override
  String get accountDeleteUnavailableProfile =>
      'Penghapusan tidak tersedia di profil atau mode ini. Akun Anda tidak dihapus.';

  @override
  String get accountDeleteTitle => 'Hapus akun';

  @override
  String accountDeleteBody(String email) {
    return 'Ini menghapus permanen akun Hutatsu Anda ($email), semua profil, perpustakaan, riwayat, dan data cloud, serta menghapus akun ini dari perangkat ini. Ini tidak dapat dibatalkan. Ekspor data Anda dulu jika ingin salinannya.';
  }

  @override
  String get accountDeleteTypeEmail => 'Ketik email Anda untuk konfirmasi';

  @override
  String get accountDeleteTwoFactorCode => 'Kode dua faktor';

  @override
  String get accountDeleteMfaUnavailable =>
      'Tidak dapat memeriksa status dua faktor, jadi penghapusan tidak tersedia saat ini. Akun Anda tidak dihapus.';

  @override
  String get accountDeleting => 'Menghapus…';

  @override
  String get accountDeleteMyAccount => 'Hapus akun saya';

  @override
  String get modePresetCinema => 'Sinema';

  @override
  String get modePresetSaver => 'Hemat';

  @override
  String get modePresetLight => 'Ringan';

  @override
  String modePresetApplyTitle(String name) {
    return 'Mode $name';
  }

  @override
  String get modePresetApplyBody =>
      'Terapkan preset ini ke kualitas pemutaran, putar otomatis, trailer, dan pengaturan lompat? Baris individual tetap bisa diubah sesudahnya.';

  @override
  String modePresetApplied(String name) {
    return 'Mode $name diterapkan';
  }

  @override
  String get modePresetLocked => 'Preset mode terkunci untuk profil ini';

  @override
  String get modePresetIncognito => 'Preset tidak disimpan dalam mode samaran.';

  @override
  String get modePresetSomeLocked =>
      'Beberapa preset terkunci untuk profil ini.';

  @override
  String get settingsResetSection => 'Atur ulang bagian ini';

  @override
  String get settingsResetSectionTitle => 'Atur ulang bagian ini?';

  @override
  String get settingsResetSectionDone => 'Bagian diatur ulang ke bawaan';

  @override
  String get settingsResetSectionLocked =>
      'Atur ulang terkunci untuk profil ini';

  @override
  String get settingsPluginsSubtitle =>
      'Plugin deklaratif untuk pemutar, pembaca, dan lainnya';

  @override
  String get settingsSourceSetupWizard => 'Panduan penyiapan sumber';

  @override
  String get settingsSourceSetupWizardSubtitle =>
      'Pasang ekstensi, periksa kesehatan, urutan cadangan';

  @override
  String get settingsSourceHealthDashboard => 'Dasbor kesehatan sumber';

  @override
  String get settingsSourceHealthDashboardSubtitle =>
      'Status, latensi, dan terakhir kali tiap sumber bekerja';

  @override
  String get settingsSourceCatalogue => 'Katalog Sumber';

  @override
  String get hutatsuAccount => 'Akun Hutatsu';

  @override
  String get accountSyncCollectionsSubtitle =>
      'Pilih yang disinkronkan, atau hapus dari server';

  @override
  String get accountPairTvSubtitle => 'Masukkan TV ke akun ini dengan kode';

  @override
  String get accountExportSubtitle =>
      'Salinan JSON data akun Anda, tanpa rahasia';

  @override
  String get accountDeleteSubtitle =>
      'Hapus akun dan data cloud secara permanen';

  @override
  String get sourcePriorityDeadReason => 'belum lama ini tidak bekerja';

  @override
  String sourcePriorityPlayedTimes(int count) {
    return 'diputar $count kali';
  }

  @override
  String get sourcePrioritySlow => 'lambat';

  @override
  String get sourcePriorityMoveFootnote =>
      'Pindahkan sumber untuk mempertahankannya di posisi yang kamu letakkan. Sisanya diurutkan menurut yang benar-benar bekerja untukmu. Judul yang disematkan dari layar Detail-nya sendiri mengabaikan daftar ini.';

  @override
  String get sourcePriorityDragFootnote =>
      'Seret sumber untuk mempertahankannya di posisi yang kamu letakkan. Sisanya diurutkan menurut yang benar-benar bekerja untukmu. Judul yang disematkan dari layar Detail-nya sendiri mengabaikan daftar ini.';

  @override
  String get sourcePriorityTryTopPrefix => 'Coba yang teratas: ';

  @override
  String get sourcePrioritySourceSingular => ' sumber';

  @override
  String get sourcePrioritySourcePlural => ' sumber';

  @override
  String get sourcePriorityTryFewer => 'Coba lebih sedikit sumber';

  @override
  String get sourcePriorityTryMore => 'Coba lebih banyak sumber';

  @override
  String get sourcePriorityAutoResolveNote =>
      'Auto Resolve mencobanya berurutan dan berhenti pada yang pertama memiliki judul itu. Lebih sedikit berarti Putar mulai lebih cepat saat tidak ada yang memilikinya.';

  @override
  String get sourcePriorityUnpinAll => 'Lepas semua sematan';

  @override
  String get sourcePriorityNoSources => 'Tidak ada sumber terpasang';

  @override
  String get sourcePriorityStopsHereMove =>
      'Auto Resolve berhenti di sini · pindahkan satu ke atas untuk memakainya';

  @override
  String get sourcePriorityStopsHereDrag =>
      'Auto Resolve berhenti di sini · seret satu ke atas untuk memakainya';

  @override
  String sourcePriorityMoveUp(String name) {
    return 'Pindahkan $name ke atas';
  }

  @override
  String sourcePriorityMoveDown(String name) {
    return 'Pindahkan $name ke bawah';
  }

  @override
  String get authVerificationMisconfigured =>
      'Verifikasi masuk tidak dikonfigurasi dengan benar';

  @override
  String get authLoadSignInOptionsFailed =>
      'Tidak bisa memuat pilihan masuk. Periksa koneksi lalu coba lagi.';

  @override
  String get authCheckEmailConfirm =>
      'Periksa email untuk mengonfirmasi akun, lalu masuk.';

  @override
  String get authTooManyResetEmails =>
      'Terlalu banyak email reset. Coba lagi nanti.';

  @override
  String get authResetEmailFailed => 'Tidak bisa mengirim email reset';

  @override
  String get authConfirmEmailFirst => 'Konfirmasi email dulu, lalu masuk.';

  @override
  String get authReconnectNewServer =>
      'Tidak bisa masuk. Jika ini pertama kali di server baru, buat akun lagi.';

  @override
  String get authAccountMayExist =>
      'Akun dengan email ini mungkin sudah ada. Coba masuk.';

  @override
  String get authChooseStrongerPassword => 'Pilih kata sandi yang lebih kuat.';

  @override
  String get settingsWatchTracking => 'Pelacakan tontonan';

  @override
  String get settingsActivitySharing => 'Berbagi aktivitas';

  @override
  String get settingsDiscordPresenceSubtitle =>
      'Tampilkan yang kamu tonton di Discord';

  @override
  String get contentWarningsTitle => 'Peringatan konten';

  @override
  String get contentWarningsSubtitle =>
      'Kartu singkat (kekerasan, kata kasar…) saat film atau acara dimulai. Bertanya ke situs komunitas gratis, hanya memakai id IMDb judulnya';

  @override
  String get watchPartyPresenceSubtitle =>
      'Tampilkan saya sedang menonton di watch party (mati secara bawaan)';

  @override
  String get discordLoginIncomplete =>
      'Tidak bisa menyelesaikan masuk Discord. Coba lagi.';

  @override
  String get discordLoginFailed => 'Masuk Discord gagal';

  @override
  String trackerAutoSyncBlurb(String name) {
    return 'Saat kamu mulai anime, statusnya ditandai Menonton, tiap episode yang selesai memperbarui hitungan, dan status yang kamu atur pada judul dikirim ke $name. Hanya anime.';
  }

  @override
  String get authGifTooLarge =>
      'GIF ini terlalu besar untuk dioptimalkan dengan aman. Coba file yang lebih kecil.';

  @override
  String get authGifReadFailed => 'Tidak bisa membaca file GIF itu.';

  @override
  String get readerLeftToRight => 'Kiri ke kanan';

  @override
  String get readerRightToLeft => 'Kanan ke kiri';

  @override
  String get readerFitContain => 'Muat';

  @override
  String get readerFitWidth => 'Lebar';

  @override
  String get readerFitHeight => 'Tinggi';

  @override
  String get readerFitOriginal => 'Asli';

  @override
  String get readerFitSmart => 'Pintar';

  @override
  String get readerColorBlack => 'Hitam';

  @override
  String get readerColorWhite => 'Putih';

  @override
  String get readerColorGray => 'Abu-abu';

  @override
  String get readerColorSepia => 'Sepia';

  @override
  String get readerColorDark => 'Gelap';

  @override
  String get readerColorPaper => 'Kertas';

  @override
  String get readerFilterGrayscale => 'Skala abu-abu';

  @override
  String get readerFilterInvert => 'Balik warna';

  @override
  String get readerLandscape => 'Lanskap';

  @override
  String get readerFontSerif => 'Serif';

  @override
  String get authPhotoFromGallery => 'Foto dari galeri';

  @override
  String get authAnimatedGifFile => 'File GIF animasi';

  @override
  String get authAlreadyHaveAccount => 'Sudah punya akun?';

  @override
  String get authCouldNotRestoreNames =>
      'Tidak bisa memulihkan kedua nama. Periksa koneksimu.';

  @override
  String authCouldNotOpenProviderSignIn(String provider) {
    return 'Tidak bisa membuka masuk $provider. Periksa koneksimu lalu coba lagi.';
  }

  @override
  String get authCouldNotLoadOtherSignIn =>
      'Tidak bisa memuat opsi masuk lainnya.';

  @override
  String get authOrContinueWith => 'atau lanjutkan dengan';

  @override
  String get authLibraryBackupIncomplete =>
      'Cadangan perpustakaan belum lengkap. Coba lagi.';

  @override
  String get authLibrarySyncIncomplete =>
      'Sinkronisasi perpustakaan belum lengkap. Coba lagi.';

  @override
  String authSessionExpiredReconnect(String account) {
    return 'Sesimu kedaluwarsa. Masukkan kata sandimu untuk menyambungkan lagi $account dan menyinkronkan perpustakaanmu.';
  }

  @override
  String get authConnectionReady => 'Koneksi siap';

  @override
  String get authCheckingConnection => 'Memeriksa koneksi';

  @override
  String get authAllSetWelcomeBack => 'Semua siap. Selamat datang kembali!';

  @override
  String get authCouldntFinishConnecting => 'Tidak bisa menyelesaikan koneksi';

  @override
  String get authGettingThingsReady => 'Menyiapkan semuanya…';

  @override
  String get authSavedDataStillHere =>
      'Data tersimpanmu masih ada di sini. Coba lagi saat kamu online.';

  @override
  String get authAccountListsStay => 'Akun dan daftarmu tetap bersamamu.';

  @override
  String get authTrackerConnectStartFailed => 'Tidak bisa memulai. Coba lagi.';

  @override
  String get authTrackerConnectReadFailed =>
      'Tidak bisa membaca tracker. Coba lagi.';

  @override
  String get authCompleteSignInFailed =>
      'Tidak bisa menyelesaikan masuk. Ambil kode baru dan coba lagi.';

  @override
  String get foreignImportUnavailableNoProfile =>
      'Tidak tersedia sampai profil dimuat; profil tamu tidak bisa mengimpor';

  @override
  String get foreignImportUnavailableIncognito =>
      'Tidak tersedia saat mode incognito menyala';

  @override
  String get foreignImportSubtitleKidsBlocked =>
      'Pratinjau dulu; entri dewasa atau tanpa rating tetap diblokir di profil Anak';

  @override
  String get foreignImportSubtitleToggleOff =>
      'Pratinjau dulu; entri dewasa atau tanpa rating tetap diblokir sampai toggle 18+ di Privasi menyala';

  @override
  String get foreignImportSubtitleToggleOn =>
      'Pratinjau dulu; entri dewasa bisa ditambahkan karena toggle 18+ menyala';

  @override
  String get backupFileTooLargeToImport =>
      'File itu terlalu besar untuk diimpor.';

  @override
  String get backupCouldNotReadThatFile => 'Tidak bisa membaca file itu.';

  @override
  String get importFromAnotherAppQuestion => 'Impor dari aplikasi lain?';

  @override
  String get importFromAnotherApp => 'Impor dari aplikasi lain';

  @override
  String get addEntriesLabel => 'Tambahkan entri';

  @override
  String foreignImportPreviewCounts(
    int entries,
    int duplicates,
    int invalid,
    int unsupported,
    int blocked,
    int total,
  ) {
    return '$entries entri siap ditambahkan.\n$duplicates duplikat, $invalid tidak valid, $unsupported katalog tidak didukung, $blocked diblokir gerbang profil dari $total yang terlihat.';
  }

  @override
  String get backupProfileChangedPreviewAgain =>
      'Profil berubah; pratinjau file itu lagi.';

  @override
  String get importWasNotApplied => 'Impor tidak diterapkan.';

  @override
  String foreignImportAddedReport(int added, int alreadyPresent, int blocked) {
    return 'Ditambahkan $added, sudah ada $alreadyPresent, diblokir $blocked.';
  }

  @override
  String get restoreStremioAddonsFailed =>
      'Addon Stremio tidak bisa dipulihkan. Addon saat ini dipertahankan.';

  @override
  String get restoreSourcesLockedFailed =>
      'Profil ini menggunakan sumber profil utama.';

  @override
  String get restoreSubscribedShowFailed => 'Acara yang dilanggan';

  @override
  String get restoreDeletedNotificationFailed => 'Notifikasi yang dihapus';

  @override
  String get restoreNotificationFailed => 'Sebuah notifikasi';

  @override
  String get restoreProfileSourceListsFailed => 'Daftar sumber profil';

  @override
  String restoreSourceReposFailed(String name) {
    return 'Repo $name';
  }

  @override
  String restoreSourceRepoFailed(String name, String detail) {
    return 'Repo $name: $detail';
  }

  @override
  String restoreProviderRepoFailed(String detail) {
    return 'Repo penyedia: $detail';
  }

  @override
  String restoreSourceRepositoryFailed(String name, String detail) {
    return 'Repositori $name: $detail';
  }

  @override
  String restoreSourceExtensionFailed(String name, String detail) {
    return 'Ekstensi $name: $detail';
  }

  @override
  String restoreSourceScraperFailed(String name, String detail) {
    return 'Scraper $name: $detail';
  }

  @override
  String restoreSourceExtensionUnclaimedFailed(String name, String detail) {
    return 'Ekstensi $name: $detail (profil belum mengklaim repositori ini)';
  }

  @override
  String restoreSourcePluginFailed(String name, String detail) {
    return 'Plugin $name: $detail';
  }

  @override
  String restoreSourceItemFailed(String name, String detail) {
    return 'Sumber $name: $detail';
  }

  @override
  String restoreNovelSourceFailed(String detail) {
    return 'Sumber novel: $detail';
  }

  @override
  String restoreProviderFailed(String detail) {
    return 'Penyedia: $detail';
  }

  @override
  String restoreSmartCollectionsRefused(int imported, int refused) {
    return 'Koleksi pintar: $imported dipulihkan, $refused ditolak (profil lain, rusak, atau melebihi batas).';
  }

  @override
  String get stremioInstallInvalidUrl => 'URL addon tidak valid';

  @override
  String get stremioInstallUrlScheme =>
      'URL addon harus diawali http:// atau https://';

  @override
  String get stremioInstallAlreadyInstalled => 'addon sudah terpasang';

  @override
  String get stremioInstallCatalogueUnavailable => 'katalog tidak tersedia';

  @override
  String get stremioInstallManifestIdentityChanged =>
      'Addon ini kini melaporkan identitas berbeda. Konfigurasi ulang atau hapus di Sumber.';

  @override
  String get stremioInstallManifestRefreshFailed =>
      'Manifes addon ini tidak dapat diperbarui.';

  @override
  String get stremioInstallAddonNotInstalled => 'addon belum terpasang';

  @override
  String get stremioInstallAddonUrlUnavailable => 'URL addon tidak tersedia';

  @override
  String get stremioInstallSecureStorageUnavailable =>
      'penyimpanan aman tidak tersedia';

  @override
  String get stremioInstallAddonNoLongerAvailable =>
      'Addon tidak lagi tersedia';

  @override
  String get stremioInstallCatalogueNoLongerAvailable =>
      'Katalog tidak lagi tersedia';

  @override
  String get stremioInstallGenreNoLongerAvailable =>
      'Genre tidak lagi tersedia';

  @override
  String get stremioInstallAddonChangedWhileLoading =>
      'Addon berubah saat dimuat';

  @override
  String get stremioInstallTitleUnavailable => 'judul tidak tersedia';

  @override
  String get stremioInstallConfigurationSwitchFailed =>
      'tidak dapat beralih konfigurasi addon';

  @override
  String get stremioInstallConfigurationChangedRetry =>
      'konfigurasi addon berubah; coba lagi';

  @override
  String get stremioInstallInvalidConfiguration =>
      'konfigurasi addon tidak valid';

  @override
  String get stremioInstallConfigurationSaveFailed =>
      'tidak dapat menyimpan konfigurasi addon';

  @override
  String get stremioInstallRequestFailed => 'Permintaan addon gagal';

  @override
  String get novelTranslationTitle => 'Terjemahan novel';

  @override
  String get novelTranslationChapterAction => 'Terjemahkan bab';

  @override
  String get novelTranslationSelectionAction => 'Terjemahkan pilihan';

  @override
  String get novelTranslationNoTargetLanguage =>
      'Pilih bahasa target di pengaturan terjemahan terlebih dahulu.';

  @override
  String get novelTranslationSurfaceDisabled =>
      'Terjemahan novel dimatikan di pengaturan terjemahan.';

  @override
  String get novelTranslationEmptyText => 'Tidak ada teks untuk diterjemahkan.';

  @override
  String get novelTranslationProviderError =>
      'Penyedia tidak dapat menerjemahkan teks ini. Periksa koneksi dan pengaturan penyedia.';

  @override
  String get novelTranslationTruncated =>
      'Hanya awal bab ini yang diterjemahkan karena babnya sangat panjang.';

  @override
  String get translationSection => 'Terjemahan';

  @override
  String get translationSourceLanguage => 'Bahasa sumber';

  @override
  String get translationTargetLanguage => 'Bahasa target';

  @override
  String get translationProvider => 'Penyedia online';

  @override
  String get translationInvalidInstanceUrl =>
      'Masukkan URL instance yang valid (https://…) atau kosongkan.';

  @override
  String get updateCheckFailed => 'Update check failed — try again';

  @override
  String updateReceiptFailed(String names) {
    return 'Failed: $names';
  }

  @override
  String updateReceiptSkipped(String names) {
    return 'Skipped: $names';
  }

  @override
  String get skipThisUpdate => 'Skip this update';

  @override
  String get updateAllConfirmTitle => 'Update extensions';

  @override
  String get sourceSettingsScope =>
      'Berlaku untuk sumber ini saja, untuk semua profil di perangkat ini. Atur ulang mengembalikan bawaan sumber.';

  @override
  String get sourcePrefsScope =>
      'Disimpan oleh sumber ini sendiri dan dipakai bersama semua profil di perangkat ini.';

  @override
  String get couldNotLoadSourceSettings =>
      'Tidak dapat memuat pengaturan sumber ini. Pastikan sumber aktif, lalu coba lagi.';

  @override
  String get sourceSettingsSaveFailed =>
      'Tidak dapat menyimpan pengaturan sumber ini. Coba lagi.';

  @override
  String get sourceSettingsCheckFailed =>
      'Tidak dapat memeriksa pengaturan sumber ini. Ketuk untuk mencoba lagi.';

  @override
  String nSelected(int count) {
    return '$count dipilih';
  }

  @override
  String get linkCopied => 'Tautan tersalin';

  @override
  String get shareIncognitoWarning =>
      'Mode penyamaran menyala — tautan ini tetap keluar dari aplikasi.';

  @override
  String bulkMarkAborted(int count) {
    return 'Berhenti di tengah — profil berubah, $count ditandai';
  }
}
