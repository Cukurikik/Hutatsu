// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Turkish (`tr`).
class AppLocalizationsTr extends AppLocalizations {
  AppLocalizationsTr([String locale = 'tr']) : super(locale);

  @override
  String get metadataSources => 'Meta veri kaynakları';

  @override
  String get metadataCover => 'Poster';

  @override
  String metadataConflict(String field) {
    return 'Kaynaklar farklı: $field';
  }

  @override
  String metadataUnknown(String fields) {
    return 'Henüz bilinmiyor: $fields';
  }

  @override
  String get cancel => 'İptal';

  @override
  String get ok => 'OK';

  @override
  String get save => 'Kaydet';

  @override
  String get close => 'Kapat';

  @override
  String get retry => 'Yeniden dene';

  @override
  String get search => 'Ara';

  @override
  String get gifPickerTitle => 'GIF seç';

  @override
  String get gifPickerSearchHint => 'KLIPY\'de ara';

  @override
  String get gifPickerUnavailable => 'GIF arama şu anda kullanılamıyor.';

  @override
  String get gifPickerSignIn => 'GIF aramak için giriş yap.';

  @override
  String get gifPickerLoadFailed =>
      'GIF\'ler yüklenemedi. Bağlantını kontrol et.';

  @override
  String get gifPickerSearchPrompt => 'GIF ara';

  @override
  String get gifPickerNoResults => 'GIF bulunamadı';

  @override
  String get gifPickerSelect => 'GIF seç';

  @override
  String gifPickerSelectTitle(String title) {
    return '$title seç';
  }

  @override
  String get gifPickerPoweredBy => 'Powered by KLIPY';

  @override
  String get off => 'Kapalı';

  @override
  String get on => 'Açık';

  @override
  String get done => 'Bitti';

  @override
  String get next => 'İleri';

  @override
  String get back => 'Geri';

  @override
  String get bootStageFirebase => 'Firebase';

  @override
  String get bootStageAppleTv => 'Apple TV';

  @override
  String get bootStageOfflineProbe => 'Bağlantı denetimi';

  @override
  String get bootStageMediaKit => 'Medya oynatıcı';

  @override
  String get bootStageHive => 'Yerel depolama';

  @override
  String get bootStageSupabase => 'Bulut senkronizasyonu';

  @override
  String get bootStageStarting => 'Başlatılıyor…';

  @override
  String bootStageFailed(String stage) {
    return '$stage başlatılamadı';
  }

  @override
  String get bootContinue => 'Devam et';

  @override
  String bootRetryWithCount(int count) {
    return 'Yeniden dene ($count kaldı)';
  }

  @override
  String bootFallbackNote(String stage) {
    return '$stage olmadan devam ediliyor — arka planda yeniden denenecek.';
  }

  @override
  String bootFallbackNoteGeneric(String stage) {
    return '$stage olmadan devam ediliyor.';
  }

  @override
  String get edit => 'Düzenle';

  @override
  String get delete => 'Sil';

  @override
  String get share => 'Paylaş';

  @override
  String get copy => 'Kopyala';

  @override
  String get play => 'Oynat';

  @override
  String get pause => 'Duraklat';

  @override
  String get yes => 'Evet';

  @override
  String get no => 'Hayır';

  @override
  String get all => 'Tümü';

  @override
  String get none => 'Yok';

  @override
  String get auto => 'Otomatik';

  @override
  String get add => 'Ekle';

  @override
  String get remove => 'Çıkar';

  @override
  String get install => 'Kur';

  @override
  String get uninstall => 'Kaldır';

  @override
  String get reset => 'Sıfırla';

  @override
  String get clear => 'Temizle';

  @override
  String get resume => 'Devam et';

  @override
  String get download => 'İndir';

  @override
  String get update => 'Güncelle';

  @override
  String get apply => 'Uygula';

  @override
  String get enable => 'Etkinleştir';

  @override
  String get create => 'Oluştur';

  @override
  String get rename => 'Yeniden adlandır';

  @override
  String get move => 'Taşı';

  @override
  String get join => 'Katıl';

  @override
  String get leave => 'Ayrıl';

  @override
  String get skip => 'Atla';

  @override
  String get later => 'Sonra';

  @override
  String get dismiss => 'Yok say';

  @override
  String get dragDownToDismiss => 'Drag down to dismiss';

  @override
  String get releaseToDismiss => 'Release to dismiss';

  @override
  String get refresh => 'Yenile';

  @override
  String get more => 'Daha fazla';

  @override
  String get info => 'Bilgi';

  @override
  String get filter => 'Filtre';

  @override
  String get bookmarked => 'Bookmarked';

  @override
  String get bookmarkChapter => 'Bookmark chapter';

  @override
  String get removeChapterBookmark => 'Remove chapter bookmark';

  @override
  String get noBookmarkedChapters => 'No bookmarked chapters';

  @override
  String get connect => 'Bağlan';

  @override
  String get disconnect => 'Bağlantıyı kes';

  @override
  String get signIn => 'Oturum aç';

  @override
  String get logOut => 'Oturumu kapat';

  @override
  String get tryAgain => 'Tekrar dene';

  @override
  String get showDetails => 'Ayrıntıları göster';

  @override
  String get hideDetails => 'Ayrıntıları gizle';

  @override
  String get notNow => 'Şimdi değil';

  @override
  String get change => 'Değiştir';

  @override
  String get go => 'Git';

  @override
  String get read => 'Oku';

  @override
  String get web => 'Web';

  @override
  String get live => 'Canlı';

  @override
  String get sub => 'Altyazılı';

  @override
  String get dub => 'Dublaj';

  @override
  String get nsfw => 'NSFW';

  @override
  String get system => 'Sistem';

  @override
  String get custom => 'Özel';

  @override
  String get customRange => 'Custom range';

  @override
  String get defaultLabel => 'Varsayılan';

  @override
  String get selected => 'seçildi';

  @override
  String get loading => 'Yükleniyor…';

  @override
  String get searching => 'Aranıyor';

  @override
  String get searchingEllipsis => 'aranıyor…';

  @override
  String get downloading => 'İndiriliyor…';

  @override
  String get updating => 'Güncelleniyor…';

  @override
  String get testing => 'Test ediliyor…';

  @override
  String get searchOk => 'Arama başarılı';

  @override
  String get working => 'Çalışıyor';

  @override
  String get dead => 'Çalışmıyor';

  @override
  String get error => 'Hata';

  @override
  String get appLanguage => 'Uygulama dili';

  @override
  String get appLanguageSubtitle => 'Arayüz dili';

  @override
  String get appLanguageSystem => 'Sistem (otomatik)';

  @override
  String appLanguageSystemSubtitle(String name) {
    return 'Sistem ($name)';
  }

  @override
  String get appLanguageKeywords =>
      'dil arayüz çeviri i18n türkçe japanese chinese spanish german french italian';

  @override
  String get settingsTitle => 'Ayarlar';

  @override
  String get settingsSearchHint => 'Ayarlarda ara';

  @override
  String settingsNoMatch(String query) {
    return '\"$query\" ile eşleşen ayar yok';
  }

  @override
  String get settingsSectionAccount => 'Hesap ve eşitleme';

  @override
  String get settingsSectionSources => 'Kaynaklar';

  @override
  String get settingsSectionPlayback => 'Oynatma';

  @override
  String get settingsSectionReading => 'Okuma';

  @override
  String get settingsSectionHistory => 'Geçmiş';

  @override
  String get settingsSectionDownloads => 'İndirilenler';

  @override
  String get settingsSectionInterface => 'Arayüz';

  @override
  String get settingsSectionNotifications => 'Bildirimler';

  @override
  String get settingsSectionAdvanced => 'Gelişmiş';

  @override
  String get settingsSectionAbout => 'Hakkında';

  @override
  String get settingsSectionAccountSummary =>
      'İzleyiciler, Discord, yedekleme, eşitleme';

  @override
  String get settingsSectionSourcesSummary =>
      'Sağlayıcılar, etkin kaynak, güncellemeler';

  @override
  String get settingsSectionPlaybackSummary => 'Kalite, otomatik oynatma, hız';

  @override
  String get settingsSectionReadingSummary =>
      'Manga ve roman okuyucu varsayılanları';

  @override
  String get settingsSectionHistorySummary => 'İzlediğin diziler';

  @override
  String get settingsSectionDownloadsSummary =>
      'İndirilenler, depolama, torrentler';

  @override
  String get settingsSectionInterfaceSummary => 'Görünüm, dil, arama düzeni';

  @override
  String get settingsSectionNotificationsSummary => 'Yeni bölüm uyarıları';

  @override
  String get settingsSectionAdvancedSummary => 'DNS, gizlilik, günlükler';

  @override
  String get settingsSectionAboutSummary => 'Güncellemeler, destek, sürüm';

  @override
  String get couldNotExportLogs => 'Günlükler dışa aktarılamadı';

  @override
  String get logsShareSubject => 'Hutatsu günlükleri';

  @override
  String get signInSubtitle =>
      'Listeni, geçmişini ve izlemeye devam etme akışını eşitle';

  @override
  String get signInSubtitleTv =>
      'Listeni ve izlemeye devam etme akışını eşitle';

  @override
  String get connections => 'Bağlantılar';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => 'Rich Presence — durumunu göster';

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
  String get watchParty => 'İzleme Partisi';

  @override
  String get watchPartySubtitle =>
      'Arkadaşlarınla bir izleme partisi oluştur veya katıl';

  @override
  String get signInToWatchTogether => 'Birlikte izlemek için oturum aç';

  @override
  String get syncLibraryToCloud => 'Kitaplığı buluta eşitle';

  @override
  String get syncLibraryToCloudSubtitle =>
      'Geçmişini ve listeni bu hesaba yeniden yükle';

  @override
  String get signInFirst => 'Önce oturum aç';

  @override
  String get reconnectToSyncLibrary =>
      'Kitaplığını eşitlemek için yeniden bağlan.';

  @override
  String get syncingLibraryToCloud => 'Kitaplığın buluta eşitleniyor…';

  @override
  String get backupAndRestore => 'Yedekle ve Geri Yükle';

  @override
  String get backupAndRestoreSubtitle =>
      'Kaynaklarını, listeni ve ayarlarını kaydet';

  @override
  String get providers => 'Sağlayıcılar';

  @override
  String providersEnabledCount(int count) {
    return '$count etkin';
  }

  @override
  String get activeSource => 'Etkin kaynak';

  @override
  String get streamingServices => 'Yayın Hizmetleri';

  @override
  String get streamingServicesSubtitle =>
      'Her hizmetin neleri sunduğuna göz at';

  @override
  String get streamingServicesEmpty => 'Bu ülke için listelenen hizmet yok';

  @override
  String get streamingServicesMetadataNote =>
      'Yalnızca göz atma — diziler yine kendi kaynaklarından oynatılır';

  @override
  String get pinAsHomeRow => 'Ana sayfa satırı olarak sabitle';

  @override
  String get unpinHomeRow => 'Sabitlemeyi kaldır';

  @override
  String pinLimitReached(int count) {
    return 'En fazla $count hizmet sabitleyebilirsin';
  }

  @override
  String get streamingRegion => 'Yayın bölgesi';

  @override
  String get streamingRegionSubtitle => 'Hangi ülkenin kataloğu gösterilsin';

  @override
  String get sourceHealth => 'Kaynak durumu';

  @override
  String get sourceHealthSubtitle => 'Hangi kaynakların çalıştığını test et';

  @override
  String get sourceUpdates => 'Kaynak güncellemeleri';

  @override
  String get sourceUpdatesSubtitle =>
      'Kurulu kaynakların güncellemesi olduğunda bildir';

  @override
  String get autoUpdateExtensions => 'Uzantıları otomatik güncelle';

  @override
  String get autoUpdateExtensionsSubtitle =>
      'Kurulu kaynakları açılışta otomatik güncelle';

  @override
  String get playback => 'Oynatma';

  @override
  String get playbackSubtitle => 'Kalite, otomatik oynatma, hız';

  @override
  String get reader => 'Okuyucu';

  @override
  String get readerSubtitle => 'Manga ve roman okuma varsayılanları';

  @override
  String get history => 'Geçmiş';

  @override
  String get historySubtitle => 'İzlediğin diziler';

  @override
  String get downloads => 'İndirilenler';

  @override
  String get downloadsSubtitle => 'İndirdiğin bölümleri yönet';

  @override
  String get downloadsSubtitleTv => 'Çevrimdışı izle';

  @override
  String get storage => 'Depolama';

  @override
  String get storageSubtitle => 'Uygulamanın kullandığı alanı yönet';

  @override
  String get torrents => 'Torrentler';

  @override
  String get torrentsSubtitle => 'Yayın ve veri ayarları';

  @override
  String get appearance => 'Görünüm';

  @override
  String get appearanceSubtitle => 'Vurgu rengi, afiş rozetleri';

  @override
  String get searchLayout => 'Arama düzeni';

  @override
  String get searchLayoutSubtitle =>
      'Kaynaklar arası sonuçlar nasıl gösterilsin';

  @override
  String get searchLayoutBlurb =>
      'Kaynaklar arası sonuçların gösterimi. Dikey = her kaynak için ızgara; Yatay = her kaynak için kaydırmalı satır.';

  @override
  String get searchLayoutVertical => 'Dikey (ızgara)';

  @override
  String get searchLayoutHorizontal => 'Yatay (satırlar)';

  @override
  String get batchDownloadStyle => 'Toplu indirme stili';

  @override
  String get batchDownloadStyleSubtitle => 'Çoklu bölüm sayfası nasıl görünsün';

  @override
  String get batchDownloadStyleBlurb =>
      'Bir sezonun tamamını indirdiğinde açılan sayfa. İkisi de aynı şeyi indirir — yalnızca seçici farklı görünür.';

  @override
  String get batchDownloadClassic => 'Klasik';

  @override
  String get batchDownloadClassicBlurb =>
      'Her bölüm için küçük görsel ızgarası olan tam sayfa.';

  @override
  String get batchDownloadMinimal => 'Sade';

  @override
  String get batchDownloadMinimalBlurb =>
      'Bir sayı çarkı — kaç bölüm alınacağını seç.';

  @override
  String get notifications => 'Bildirimler';

  @override
  String get notificationsSubtitle =>
      'Takip ettiğin diziler için yeni bölüm uyarıları';

  @override
  String get dns => 'DNS';

  @override
  String get dnsSubtitle => 'CS kaynaklarında ISP engellerini aş';

  @override
  String get dnsBlurb =>
      'CloudStream kaynakları için şifreli DNS — ISP engellerini aşmayı kolaylaştırır. Kapalı = normal bağlantın.';

  @override
  String get dnsOffTvSubtitle => 'Kapalı · CS kaynaklarında ISP engellerini aş';

  @override
  String get privacy => 'Gizlilik';

  @override
  String get privacySubtitle => 'NSFW kaynakları';

  @override
  String get shareLogs => 'Günlükleri paylaş';

  @override
  String get shareLogsSubtitle =>
      'Bir sorunu çözmeye yardımcı olması için tanılama günlüğü gönder';

  @override
  String get sendingReport => 'Rapor gönderiliyor…';

  @override
  String get reportSent => 'Rapor gönderildi';

  @override
  String reportSentBody(String ref) {
    return 'Teşekkürler. Ne olduğunu anlatırsan bu kodu belirt: $ref';
  }

  @override
  String get about => 'Hakkında';

  @override
  String versionLabel(String version) {
    return 'v$version';
  }

  @override
  String get contributors => 'Katkıda bulunanlar';

  @override
  String get website => 'Web sitesi';

  @override
  String get communityChat => 'Topluluk sohbeti';

  @override
  String get joinTheServer => 'Sunucuya katıl';

  @override
  String get viewTheSourceCode => 'Kaynak koduna göz at';

  @override
  String get howItWorks => 'Nasıl çalışır';

  @override
  String get howItWorksSubtitle => 'Yeni misin? Kısa bir rehber';

  @override
  String get checkForUpdates => 'Güncellemeleri denetle';

  @override
  String get checkForUpdatesSubtitle => 'GitHub\'dan en son sürümü al';

  @override
  String get checkingForUpdates => 'Güncellemeler denetleniyor…';

  @override
  String get betaUpdates => 'Beta güncellemeleri';

  @override
  String get betaUpdatesSubtitle =>
      'Sürüm öncesi derlemeleri erkenden al — kararsız olabilir';

  @override
  String get supportTheApp => 'Uygulamayı destekle';

  @override
  String get buyMeACoffee => 'Bana bir kahve ısmarla';

  @override
  String get leadDeveloper => 'Ana Geliştirici';

  @override
  String get addCloudStreamRepository => 'CloudStream deposu ekle';

  @override
  String get installCloudStreamSources => 'CloudStream kaynaklarını kur';

  @override
  String get connectionsTvSubtitle => 'AniList, MyAnimeList, Simkl';

  @override
  String get profile => 'Profil';

  @override
  String get profileLock => 'Profil kilidi';

  @override
  String get profileLockSubtitle => 'Bu profili açmadan önce PIN iste';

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
  String get changeProfile => 'Profil değiştirilsin mi?';

  @override
  String get chooseWhoIsWatching => 'Kimin izlediğini seçin.';

  @override
  String get home => 'Ana sayfa';

  @override
  String get myList => 'My List';

  @override
  String get forYou => 'SENİN İÇİN';

  @override
  String get browseTab => 'GÖZ AT';

  @override
  String get explore => 'Explore';

  @override
  String get menu => 'Menu';

  @override
  String get schedule => 'Yayın akışı';

  @override
  String get scheduleExportIcs => 'Takvimi dışa aktar (.ics)';

  @override
  String get scheduleExportIcsBlocked =>
      'Takvim dışa aktarma, Çocuk profilleri, gizli mod veya profiliniz yüklenmeden önce kullanılamaz.';

  @override
  String get scheduleExportIcsEmpty =>
      'Henüz dışa aktarılacak yaklaşan bir şey yok.';

  @override
  String get scheduleExportIcsFailed => 'Takvim dışa aktarma başarısız oldu.';

  @override
  String get scheduleExportBlocked =>
      'Bu profilin gizliliğini korumak için takvim dışa aktarma şu anda kullanılamıyor.';

  @override
  String get scheduleExportEmpty =>
      'Henüz dışa aktarılacak takip edilen bölüm yok.';

  @override
  String get pressBackAgainToExit => 'Çıkmak için GERİ tuşuna tekrar bas';

  @override
  String get pressBackAgainToExitTv => 'Çıkmak için geri tuşuna tekrar bas';

  @override
  String get selectSource => 'Kaynak Seç';

  @override
  String get accentWallpaper => 'Duvar kağıdı';

  @override
  String get accentCoral => 'Mercan';

  @override
  String get accentBlue => 'Mavi';

  @override
  String get accentViolet => 'Menekşe';

  @override
  String get accentEmerald => 'Zümrüt';

  @override
  String get accentAmber => 'Kehribar';

  @override
  String get accentRose => 'Gül';

  @override
  String get accentCyan => 'Camgöbeği';

  @override
  String get accentCrimson => 'Kızıl';

  @override
  String get shaderOff => 'Kapalı';

  @override
  String get shaderOffDesc => 'Geliştirme yok';

  @override
  String get shaderSharpen => 'Keskinleştir';

  @override
  String get shaderSharpenDesc =>
      'Detayları geri kazan — temiz kaynaklar için en iyisi';

  @override
  String get shaderDeblur => 'Bulanıklığı gider';

  @override
  String get shaderDeblurDesc =>
      'Daha yumuşak toparlama — bulanık / yumuşak kaynaklar için';

  @override
  String get shaderDenoise => 'Gürültüyü azalt';

  @override
  String get shaderDenoiseDesc =>
      'Grenli görüntüyü temizle — sıkıştırılmış kaynaklar için';

  @override
  String get shaderTierHigh => 'Üst düzey GPU';

  @override
  String get shaderTierHighDesc =>
      'Ağır VL yükselticiler + yüksek kaliteli ölçekleme — güçlü GPU gerekir';

  @override
  String get shaderTierMid => 'Orta düzey GPU';

  @override
  String get shaderTierMidDesc =>
      'Hafif yükselticiler + bant düzeltme — çoğu telefonda akıcı';

  @override
  String get playerInfoResolution => 'Çözünürlük';

  @override
  String get playerInfoSource => 'Kaynak';

  @override
  String get playerInfoQuality => 'Kalite';

  @override
  String get playerInfoVideoCodec => 'Video kodeki';

  @override
  String get playerInfoAudioCodec => 'Ses kodeki';

  @override
  String get playerInfoFrameRate => ' Kare hızı';

  @override
  String get playerInfoVideoBitrate => 'Video bit hızı';

  @override
  String get playerInfoBuffer => 'Tampon';

  @override
  String get playerInfoDroppedFrames => 'Düşen kareler';

  @override
  String get playerInfoDecoder => 'Çözücü';

  @override
  String get playerInfoSpeed => 'Hız';

  @override
  String get playerInfoAudioTrack => 'Ses izi';

  @override
  String get playerInfoSubtitleTrack => 'Altyazı izi';

  @override
  String get playerInfoAudioBoost => 'Ses yükseltme';

  @override
  String get statusPlanToWatch => 'İzlemeyi planla';

  @override
  String get statusWatching => 'İzleniyor';

  @override
  String get statusCompleted => 'Tamamlandı';

  @override
  String get statusPaused => 'Duraklatıldı';

  @override
  String get statusDropped => 'Bırakıldı';

  @override
  String get statusPlanning => 'Planlanıyor';

  @override
  String get statusReading => 'Okunuyor';

  @override
  String get statusPlanToRead => 'Okumayı planla';

  @override
  String providerHavingAMoment(String name) {
    return '$name biraz meşgul';
  }

  @override
  String get providerHavingAMomentBody =>
      'Şu anda yanıt vermiyor. Biraz bekle — ya da Ayarlar\'dan meta veri sağlayıcısını değiştir.';

  @override
  String sourceNotAnswering(String name) {
    return '$name yanıt vermiyor';
  }

  @override
  String get sourceNotAnsweringBody =>
      'Çevrimdışı olabilir veya istekleri engelliyor olabilir. Tekrar dene, ya da üstten başka bir kaynağa geç.';

  @override
  String providerNeedsBreather(String name) {
    return '$name bir nefes aldırmak istiyor';
  }

  @override
  String providerNeedsBreatherBody(int seconds) {
    return 'Biraz fazla sık sordun. $seconds sn sonra tekrar dene.';
  }

  @override
  String get showingWhatWeHave =>
      'Çevrimdışı olabilir ya da ağın engelliyor olabilir. Elimizde olanlar şunlar.';

  @override
  String get titleLanguage => 'Başlık dili';

  @override
  String get titleLanguageSubtitle => 'AniList başlıkları nasıl gösterilsin';

  @override
  String get titleLanguageNative => 'Yerel';

  @override
  String get homeRowsLayout => 'Düzenleniyor';

  @override
  String get homeRows => 'Ana Sayfayı Özelleştir';

  @override
  String get homeRowsSubtitle => 'Ana sayfada ne görüneceğini seç';

  @override
  String get homeRowsFromYourLists => 'Listelerinden';

  @override
  String get homeRowsDiscover => 'Keşfet';

  @override
  String get homeRowsHelp =>
      'Sıralamak için sürükle. Bir satırı kapatarak gizle.';

  @override
  String homeRowTrackerContinue(String tracker) {
    return '$tracker üzerinden devam et';
  }

  @override
  String get trackerCaughtUp => 'Yetiştin';

  @override
  String get homeRowNewEpisodes => 'Yeni Bölümler';

  @override
  String get modeStreaming => 'Yayın';

  @override
  String get modeManga => 'Manga';

  @override
  String get modeNovel => 'Roman';

  @override
  String get relativeToday => 'Bugün';

  @override
  String get relativeYesterday => 'Dün';

  @override
  String relativeDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count gün önce',
      one: '$count gün önce',
    );
    return '$_temp0';
  }

  @override
  String relativeWeeksAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hafta önce',
      one: '$count hafta önce',
    );
    return '$_temp0';
  }

  @override
  String relativeMonthsAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ay önce',
      one: '$count ay önce',
    );
    return '$_temp0';
  }

  @override
  String relativeYearsAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count yıl önce',
      one: '$count yıl önce',
    );
    return '$_temp0';
  }

  @override
  String get bootErrorTitle => 'Hutatsu açılışını tamamlayamadı';

  @override
  String get bootErrorBody =>
      'Bu cihazda kayıtlı bir şey açılmasını engelliyor. Hiçbir şey kaybolmadı — hesabın ve buluta eşitlenen her şey güvende.';

  @override
  String get resetAppData => 'Uygulama verilerini sıfırla';

  @override
  String get resetAppDataTitle => 'Uygulama verileri sıfırlansın mı?';

  @override
  String get resetAppDataBody =>
      'Hutatsu\'nun bu cihazda kaydettiği her şeyi temizler, böylece sıfırdan başlar.\n\nHesabın ve buluta eşitlenen hiçbir şey etkilenmez — tekrar oturum aç, kitaplığın geri gelir.';

  @override
  String get resetAppDataDone => 'Hutatsu\'yu tamamen kapat ve yeniden aç.';

  @override
  String get detailsCopied => 'Ayrıntılar kopyalandı — bize gönder';

  @override
  String get copyDetails => 'Ayrıntıları kopyala';

  @override
  String get goodToHaveYouHere => 'Burada olduğuna sevindik.';

  @override
  String get onboardingIntro =>
      'Anime, manga ve roman — hepsi tek uygulamada, kendi düzenin gibi ayarla.';

  @override
  String get youChooseWhatsInside => 'İçinde ne olacağına sen karar verirsin';

  @override
  String get addTheSourcesYouWant =>
      'İstediğin kaynakları ekle — nasıl yapılır, şöyle.';

  @override
  String get openProviders => 'Sağlayıcıları Aç';

  @override
  String get pickStreamingMangaOrNovels => 'Yayın, manga veya roman seç';

  @override
  String get pasteInARepositoryLink => 'Bir depo bağlantısı yapıştır';

  @override
  String get browseAndGrab => 'İçinde gez ve hoşuna gideni al';

  @override
  String get readyWhenYouAre => 'Hazır olduğunda başlarız.';

  @override
  String get addSourcesNow => 'Şimdi kaynak ekle';

  @override
  String get illDoItLater => 'Sonra yaparım';

  @override
  String get howToUseTheApp => 'Uygulamayı nasıl kullanırım';

  @override
  String get aFewTapsToAnything => 'Her şeye birkaç dokunuş.';

  @override
  String get findSomething => 'Bir şey bul';

  @override
  String get watchIt => 'İzle';

  @override
  String get ifItWontLoad => 'Yüklenmezse';

  @override
  String get saveForOffline => 'Çevrimdışı için kaydet';

  @override
  String get commonQuestions => 'Sık sorulanlar';

  @override
  String get noCommunityContributorsYet => 'Henüz topluluk katkıcısı yok.';

  @override
  String get paged => 'Sayfalı';

  @override
  String get vertical => 'Dikey';

  @override
  String get tapZonesReset => 'Dokunma bölgeleri sıfırlandı';

  @override
  String get noUPIAppFoundUPIIDCopiedPasteItInYourUPIApp =>
      'UPI uygulaması bulunamadı — UPI kimliği kopyalandı, UPI uygulana yapıştır';

  @override
  String get donateWithPayPal => 'PayPal ile bağış yap';

  @override
  String get payViaUPI => 'UPI ile öde';

  @override
  String get copyUPIID => 'UPI kimliğini kopyala';

  @override
  String get readingMode => 'Okuma modu';

  @override
  String get fit => 'Sığdır';

  @override
  String get paperPageTurn => 'Paper turn (single-page only)';

  @override
  String get background => 'Arka plan';

  @override
  String get colourFilter => 'Renk filtresi';

  @override
  String get orientationLock => 'Yön kilidi';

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
  String get doublePageLandscape => 'Çift sayfa (yatay)';

  @override
  String get pairFacingPagesInALandscapeSpread =>
      'Yatay açılışta karşılıklı sayfaları eşleştir';

  @override
  String get cropBorders => 'Kenarları kırp';

  @override
  String get trimNearUniformEdgeMarginsFromAPage =>
      'Sayfadaki neredeyse eşit kenar boşluklarını kırp';

  @override
  String get preloadPages => 'Sayfaları önden yükle';

  @override
  String get showPageNumber => 'Show page number';

  @override
  String get keepScreenOn => 'Ekranı açık tut';

  @override
  String get readerFullscreen => 'Tam ekran';

  @override
  String get tapZones => 'Dokunma bölgeleri';

  @override
  String get whatTappingEachPartOfThePageDoes =>
      'Sayfanın her bölümüne dokununca ne olur';

  @override
  String get font => 'Yazı tipi';

  @override
  String get addFont => 'Yazı tipi ekle';

  @override
  String get couldntAddFont => 'Bu yazı tipi eklenemedi';

  @override
  String get theme => 'Tema';

  @override
  String get fontSize => 'Yazı tipi boyutu';

  @override
  String get lineHeight => 'Satır yüksekliği';

  @override
  String get margin => 'Kenar boşluğu';

  @override
  String get justifyText => 'Metni iki yana yasla';

  @override
  String get textDirection => 'Metin yönü';

  @override
  String get paragraphSpacing => 'Paragraf aralığı';

  @override
  String get paginated => 'Sayfalanmış';

  @override
  String get bookStylePagesInsteadOfAContinuousScroll =>
      'Sürekli kaydırma yerine kitap düzeninde sayfalar';

  @override
  String get enableNSFWSources => 'NSFW kaynakları etkinleştirilsin mi?';

  @override
  String get showNSFWAniyomiSources =>
      'NSFW Aniyomi kaynakları gösterilsin mi?';

  @override
  String get incognitoMode => 'Gizli mod';

  @override
  String get pauseHistoryTrackingDiscordPresence =>
      'Geçmiş, izleyici ve Discord durumunu duraklat';

  @override
  String get enableNSFWSources2 => 'NSFW kaynaklarını etkinleştir';

  @override
  String get showSourcesMarked18 => '18+ olarak işaretli kaynakları göster';

  @override
  String get showNSFWSources => 'NSFW kaynaklarını göster';

  @override
  String get adultAniyomiExtensions => 'Yetişkin Aniyomi uzantıları';

  @override
  String get opensubtitlesAPIKey => 'OpenSubtitles API anahtarı';

  @override
  String get pasteYourKey => 'Anahtarını yapıştır';

  @override
  String get createAFreeKeyAtOpensubtitlesComConsumers =>
      'opensubtitles.com → Consumers bölümünden ücretsiz bir anahtar oluştur.';

  @override
  String get shaderDownloadFailedCheckNetwork =>
      'Gölgelendirici indirilemedi — ağı kontrol et';

  @override
  String get anime4kEnhancement => 'Anime4K Geliştirme';

  @override
  String get mpvQualityPreset => 'mpv quality preset';

  @override
  String get mpvQualityPresetDefault => 'Default (manual settings)';

  @override
  String get mpvQualityPresetHemat => 'Saver - no enhancement, small buffer';

  @override
  String get mpvQualityPresetAnime => 'Anime - balanced enhancement';

  @override
  String get mpvQualityPresetMaks =>
      'Max - strongest enhancement, large buffer';

  @override
  String get mpvQualityPresetBlocked =>
      'Preset cannot be changed right now (Kids profile, incognito, or profile not ready)';

  @override
  String get mpvQualityPresetNeedsShaders =>
      'Download the Anime4K shaders first (tap Anime4K Enhancement above)';

  @override
  String get mpvQualityPresetRollback => 'Roll back to previous preset';

  @override
  String get mpvQualityPresetFailed => 'Preset failed and was rolled back';

  @override
  String get anime4kGPUTier => 'Anime4K GPU seviyesi';

  @override
  String get cacheCleared => 'Önbellek temizlendi';

  @override
  String get videoBufferSize => 'Video tampon boyutu';

  @override
  String get videoBufferLength => 'Video tampon uzunluğu';

  @override
  String get playerInfoOverlay => 'Oynatıcı bilgi katmanı';

  @override
  String get defaultQuality => 'Varsayılan kalite';

  @override
  String get videoDecoder => 'Video çözücü';

  @override
  String get videoRenderer => 'Video işleyici';

  @override
  String get defaultAudio => 'Varsayılan ses';

  @override
  String get defaultSpeed => 'Varsayılan hız';

  @override
  String get doubleTapSkip => 'Çift dokunuşla atla';

  @override
  String get closeConfirmation => 'Kapatma onayı';

  @override
  String get megaskipDuration => 'MegaSkip süresi';

  @override
  String get defaultPlayer => 'Varsayılan oynatıcı';

  @override
  String get defaultAudioAnimeSubDub => 'Varsayılan ses (anime altyazı/dublaj)';

  @override
  String get builtIn => 'Yerleşik';

  @override
  String get playerControls => 'Oynatıcı kontrolleri';

  @override
  String get reorderOrHideTheButtonsOnThePlayerBar =>
      'Oynatıcı çubuğundaki düğmeleri sırala veya gizle';

  @override
  String get resumePlayback => 'Oynatmaya devam et';

  @override
  String get continueFromWhereYouLeftOff => 'Kaldığın yerden devam et';

  @override
  String get askBeforeJumping => 'Atlarken sor';

  @override
  String get autoAddToMyList => 'My List\'e otomatik ekle';

  @override
  String get addATitleToMyListWhenYouStartWatchingIt =>
      'Bir diziyi izlemeye başladığında My List\'e ekle';

  @override
  String get autoTrack => 'Otomatik izle';

  @override
  String get confirm => 'onayla';

  @override
  String get autoplayNextEpisode => 'Sonraki bölümü otomatik oynat';

  @override
  String get autoSkipFillerEpisodes => 'Filler bölümleri otomatik atla';

  @override
  String get autoplayTrailer => 'Fragmanı otomatik oynat';

  @override
  String get playATitleSTrailerOnItsDetailPage =>
      'Bir dizinin fragmanını detay sayfasında oynat';

  @override
  String get playTrailersInHD => 'Fragmanları HD oynat';

  @override
  String get skipIntroButton => 'Opening atla düğmesi';

  @override
  String get showSkipOpeningEndingOnAnimeWhenDetected =>
      'Anime\'de Opening/Ending atla seçeneğini göster (algılandığında)';

  @override
  String get autoSkipOpening => 'Opening\'i otomatik atla';

  @override
  String get jumpPastTheOPOnItsOwnNoTap =>
      'Opening\'i kendi bitince otomatik atla, dokunmana gerek yok';

  @override
  String get autoSkipRecap => 'Özeti otomatik atla';

  @override
  String get jumpPastThePreviouslyOnRecapNoTap =>
      '\"Previously on\" özetini kendi bitince atla, dokunmana gerek yok';

  @override
  String get autoSkipEnding => 'Ending\'i otomatik atla';

  @override
  String get jumpPastTheEDOnItsOwnNoTap =>
      'Ending\'i kendi bitince otomatik atla, dokunmana gerek yok';

  @override
  String get megaskipButton => 'MegaSkip düğmesi';

  @override
  String get aJumpForwardButtonInThePlayerAnyVideo =>
      'Oynatıcıda bir ileri atlama düğmesi (her video)';

  @override
  String get seekButton => 'Video atlama düğmelerini göster';

  @override
  String get seekButtonDescription =>
      'Oynatıcıda ileri ve geri atlama düğmelerini göster';

  @override
  String get seekButtonDuration => 'Atlama süresi';

  @override
  String get selectSeekButtonDurationDescription =>
      'Atlama düğmeleri için atlama süresini seç';

  @override
  String get nativeTVPlayer => 'Yerel TV oynatıcısı';

  @override
  String get tvDecoderMode => 'TV decoder priority';

  @override
  String get tvDecoderHardwareOnly => 'Hardware only';

  @override
  String get tvDecoderHardwareFirst => 'Hardware first (software fallback)';

  @override
  String get tvDecoderSoftwareFirst => 'Software first (hardware fallback)';

  @override
  String get softwareAudioDolbyDTS => 'Yazılımsal ses (Dolby/DTS)';

  @override
  String get seekPreviewOnline => 'Atlama önizlemesi (çevrimiçi)';

  @override
  String get thumbnailsWhileScrubbingStreamsCostsExtraData =>
      'Akışlarda kaydırırken küçük görseller — ek veri harcar';

  @override
  String get inAppMiniPlayer => 'In-app mini-player';

  @override
  String get inAppMiniPlayerSubtitle =>
      'Keep watching while browsing Hutatsu. Pinch to resize.';

  @override
  String get autoPictureInPicture => 'Otomatik resim içinde resim';

  @override
  String get shrinkToAFloatingWindowWhenYouLeaveTheApp =>
      'Uygulamadan çıkınca küçük yüzen pencereye dönüş';

  @override
  String get showQualityLabel => 'Kalite etiketini göster';

  @override
  String get plainQualityTextEG1080pOnTheTopBarRight =>
      'Düz kalite yazısı (örn. 1080p) üst çubuğun sağında';

  @override
  String get gestureControls => 'Hareket kontrolleri';

  @override
  String get swipeLeftForBrightnessRightForVolume =>
      'Parlaklık için sola, ses için sağa kaydır';

  @override
  String get swipeToSeek => 'Atlamak için kaydır';

  @override
  String get dragLeftOrRightAcrossTheVideoToScrub =>
      'Videoyu ileri geri sürükleyerek gez';

  @override
  String get holdFor2Speed => '2× hız için basılı tut';

  @override
  String get longPressTheVideoToPlayAt2WhileHeld =>
      'Basılı tutarken videoyu 2× hızda oynatmak için uzun bas';

  @override
  String get clearImageVideoCache => 'Görsel ve video önbelleğini temizle';

  @override
  String get styledSubtitlesLibass => 'Biçimlendirilmiş altyazılar (libass)';

  @override
  String get subtitleStyle => 'Altyazı stili';

  @override
  String get requiredForOnlineSubtitleSearch =>
      'Çevrimiçi altyazı araması için gerekli';

  @override
  String get subtitleLanguage => 'Altyazı dili';

  @override
  String get autoDownloadSubtitles => 'Altyazıları otomatik indir';

  @override
  String get whenTheSourceHasNoSubtitleInYourLanguage =>
      'Kaynakta senin dilinde altyazı yoksa';

  @override
  String get autoTranslateSubtitles => 'Altyazıları otomatik çevir';

  @override
  String get translateToYourLanguageOnPlayWhenTheSourceHasNone =>
      'Kaynakta yoksa oynatırken senin diline çevir';

  @override
  String get translateSubtitlesTo => 'Altyazıları çevir';

  @override
  String get pickALanguage => 'Bir dil seç';

  @override
  String get customColour => 'Özel renk';

  @override
  String get materialYou => 'Material You';

  @override
  String get coloursFromYourWallpaper => 'Duvar kağıdından renkler';

  @override
  String get pureBlackBackground => 'Saf siyah arka plan';

  @override
  String get trueBlackForOLED => 'OLED için gerçek siyah';

  @override
  String get posterBadges => 'Afiş rozetleri';

  @override
  String get qualityAndSubDubBadges =>
      'Puan, kalite ve Altyazı/Dublaj rozetleri';

  @override
  String get animateLists => 'Listeleri canlandır';

  @override
  String get cardsFadeInAsYouScroll => 'Kaydırdıkça kartlar belirir';

  @override
  String get animationStyle => 'Animasyon stili';

  @override
  String get turnOffMaterialYouToPickAColourYourself =>
      'Kendi rengini seçmek için Material You\'u kapat';

  @override
  String get removableDrive => 'Çıkarılabilir sürücü';

  @override
  String get chooseFolder => 'Klasör seç…';

  @override
  String get resetToDefault => 'Varsayılana sıfırla';

  @override
  String get connected => 'Bağlandı';

  @override
  String get imageCacheCleared => 'Görsel önbelleği temizlendi';

  @override
  String get providerCacheCleared => 'Sağlayıcı önbelleği temizlendi';

  @override
  String get clearImageCache => 'Görsel önbelleğini temizle';

  @override
  String get clearProviderCache => 'Sağlayıcı önbelleğini temizle';

  @override
  String get showTitleE2 => 'Başlığı göster · E2';

  @override
  String get pinned => 'Sabitlendi';

  @override
  String get exoplayerSpikeDev => 'ExoPlayer denemesi (geliştirici)';

  @override
  String get sp0TestSurfaceViewPlaybackSmoothness =>
      'SP0 — SurfaceView oynatma akıcılığını test et';

  @override
  String get pasteDiscordToken => 'Discord belirtecini yapıştır';

  @override
  String get yourDiscordUserToken => 'Discord kullanıcı belirtecin';

  @override
  String get pasteToken => 'Belirteci yapıştır';

  @override
  String get useMobileDataForTorrents => 'Torrentler için mobil veri kullan';

  @override
  String get discordConnected => 'Discord bağlandı';

  @override
  String get disconnectDiscord => 'Discord bağlantısı kesilsin mi?';

  @override
  String get notConfigured => 'Yapılandırılmadı';

  @override
  String get aDiscordApplicationIDMustBeSetInTheBuildFirst =>
      'Önce derlemede bir Discord Application ID ayarlanmalı.';

  @override
  String get richPresence => 'Rich Presence';

  @override
  String get showWhatYouReWatchingOnYourProfile =>
      'Ne izlediğini profilinde göster';

  @override
  String get signInToLinkYourAccount => 'Hesabını bağlamak için oturum aç';

  @override
  String get autoSync => 'Otomatik eşitleme';

  @override
  String
  get disconnectingHereOnlySignsThisTrackerOutOnTheTVYourPhoneStaysConnected =>
      'Buradan bağlantıyı kesmek bu izleyiciyi yalnızca TV\'de oturumu kapatır — telefonun bağlı kalır.';

  @override
  String get continueWatching => 'İzlemeye Devam Et';

  @override
  String get continueReading => 'Okumaya Devam Et';

  @override
  String get seeAll => 'Tümünü gör';

  @override
  String get libraryLabel => 'Kitaplık';

  @override
  String get sortBy => 'Sıralama ölçütü';

  @override
  String get newEpisodeBadges => 'New episode badges';

  @override
  String get comingSoonShort => 'Soon';

  @override
  String get newCategory => 'Yeni kategori';

  @override
  String get personaGym => 'Kişi, Salon, …';

  @override
  String get deleteCategory => 'Kategoriyi sil';

  @override
  String get yourTitlesStayOnlyTheLabelGoes =>
      'Dizilerin kalır — yalnızca etiket gider';

  @override
  String get renameCategory => 'Kategoriyi yeniden adlandır';

  @override
  String get manageTrackers => 'İzleyicileri yönet';

  @override
  String get trackers => 'İzleyiciler';

  @override
  String get showLabel => 'Göster';

  @override
  String get couldnTLoadPullToRefresh => 'Yüklenemedi — yenilemek için çek';

  @override
  String get noTitlesInThisList => 'Bu listede dizi yok';

  @override
  String get signInToBuildYourList => 'Listeni oluşturmak için oturum aç';

  @override
  String get signInToBuildYourListDesc =>
      'Save and track your favourite anime, manga, and novels.';

  @override
  String get titlesYouAddAppearHere => 'Eklediğin diziler burada görünür';

  @override
  String get couldnTLoadTryAgainFromSettings =>
      'Yüklenemedi — Ayarlar\'dan tekrar dene';

  @override
  String get search2 => 'Ara…';

  @override
  String get voiceSearch => 'Sesli arama';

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
  String get allSources => 'Tüm kaynaklar';

  @override
  String get currentSource => 'Geçerli kaynak';

  @override
  String get searchFailedTryAgain => 'Arama başarısız — tekrar dene';

  @override
  String get searchForSomethingToWatch => 'İzlenecek bir şey ara';

  @override
  String get recentSearches => 'Son aramalar';

  @override
  String get clearSearchHistory => 'Arama geçmişini temizle';

  @override
  String get checkTheSpellingOrTryADifferentTitle =>
      'Yazımı denetle ya da farklı bir başlık dene.';

  @override
  String get browseSources => 'Kaynaklara göz at';

  @override
  String get thisSourceHasNoFilters => 'Bu kaynakta filtre yok';

  @override
  String get searchIn => 'Şurada ara';

  @override
  String get filters => 'Filtreler';

  @override
  String get sourceFilters => 'Kaynak filtreleri';

  @override
  String get clearFilters => 'Filtreleri temizle';

  @override
  String get topPicks => 'Öne çıkanlar';

  @override
  String get anime => 'Anime';

  @override
  String get moviesSeries => 'Filmler ve Diziler';

  @override
  String get noSourcesInstalled => 'Kurulu kaynak yok';

  @override
  String get fromYourResults => '· sonuçlarından';

  @override
  String get any => 'Herhangi';

  @override
  String get someSourcesDonTProvideGenres => 'bazı kaynaklar tür sağlamıyor';

  @override
  String get searchInSources => 'Kaynaklarda ara';

  @override
  String get turnAllOff => 'Tümünü kapat';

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
  String get extensionsUpdated => 'Uzantılar güncellendi';

  @override
  String get incognito => 'Gizli';

  @override
  String get reconnectToSync => 'Eşitlemek için yeniden bağlan';

  @override
  String get yourSessionExpiredTapToSignInAndSyncYourLibrary =>
      'Oturumun sona erdi — oturum açıp kitaplığını eşitlemek için dokun.';

  @override
  String get solveCloudflare => 'Cloudflare\'ı çöz';

  @override
  String get switchSource => 'Kaynağı değiştir';

  @override
  String get moviesTV => 'Filmler ve TV';

  @override
  String get couldnTLoadComingSoonPullToRefresh =>
      'Yaklaşanlar yüklenemedi — yenilemek için çek.';

  @override
  String get streamURL => 'Akış URL\'si';

  @override
  String get exoplayerSurfaceViewSpikeSP0 =>
      'ExoPlayer SurfaceView denemesi (SP0)';

  @override
  String get episodes => 'Bölümler';

  @override
  String get season => 'Sezon';

  @override
  String get jumpToEpisode => 'Bölüme atla…';

  @override
  String get preferredLanguage => 'Tercih edilen dil…';

  @override
  String get searchOnline => 'Çevrimiçi ara…';

  @override
  String get onlineSubtitles => 'Çevrimiçi altyazılar';

  @override
  String get audioSubs => 'Ses ve Altyazılar';

  @override
  String get nextEpisode => 'Sonraki Bölüm';

  @override
  String get colour => 'Renk';

  @override
  String get snapshot => 'Anlık görüntü';

  @override
  String get sleepTimer => 'Uyku zamanlayıcı';

  @override
  String get pictureInPicture => 'Resim içinde resim';

  @override
  String get switchPlayer => 'Switch Player';

  @override
  String get cast => 'Yayınla';

  @override
  String get dartCastTitle => 'Cast (AirPlay / DLNA / Chromecast)';

  @override
  String get dartCastSearch => 'Search for devices';

  @override
  String get dartCastSearching => 'Searching for cast devices…';

  @override
  String get dartCastNotSearched =>
      'Devices have not been searched yet. Nothing connects automatically.';

  @override
  String get dartCastPickDevice => 'Pick a device to start casting.';

  @override
  String get dartCastNoneFound => 'No cast devices found.';

  @override
  String get dartCastUnknown => 'Cast device status is unknown. Search again.';

  @override
  String get dartCastConnecting => 'Connecting…';

  @override
  String dartCastActive(String device) {
    return 'Casting to $device';
  }

  @override
  String get dartCastBlocked =>
      'Casting is unavailable for this profile or mode.';

  @override
  String get dartCastAdultBlocked =>
      'Adult content needs the 18+ toggle before casting.';

  @override
  String get dartCastNativeActive =>
      'Built-in casting is already active. Stop it before using this cast path.';

  @override
  String get dartCastNoSource => 'No playable source is loaded yet.';

  @override
  String get dartCastFailed => 'Casting failed. Try another device or source.';

  @override
  String get dartCastDisconnect => 'Disconnect';

  @override
  String get playbackStats => 'Oynatma istatistikleri';

  @override
  String get sleepTimerOn => 'Uyku zamanlayıcı açık';

  @override
  String get lockControls => 'Kontrolleri kilitle';

  @override
  String get chat => 'Sohbet';

  @override
  String get previousEpisode => 'Önceki bölüm';

  @override
  String get nextEpisode2 => 'Sonraki bölüm';

  @override
  String get translated => 'Çevrildi';

  @override
  String get thisSourceCanTBeCastTryAnotherSource =>
      'Bu kaynak yayınlanamıyor — başka bir kaynak dene.';

  @override
  String get rewind10Seconds => '10 saniye geri sar';

  @override
  String get forward10Seconds => '10 saniye ileri sar';

  @override
  String get stopCasting => 'Yayını durdur';

  @override
  String get usingTheBuiltInPlayerForThisSource =>
      'Bu kaynak için yerleşik oynatıcı kullanılıyor.';

  @override
  String get closeVideo => 'Video kapatılsın mı?';

  @override
  String get areYouSureYouWantToCloseTheVideo =>
      'Videoyu kapatmak istediğine emin misin?';

  @override
  String get downloadInSettings => 'Ayarlar\'dan indir';

  @override
  String get getTheAnime4KShaders06MBThenTurnItOn =>
      'Anime4K gölgelendiricilerini indir (~0.6 MB), sonra aç';

  @override
  String get gpuTIER => 'GPU SEVİYESİ';

  @override
  String get endOfEpisode => 'Bölüm sonu';

  @override
  String get closeAppWhenTimerEnds => 'Zamanlayıcı bitince uygulamayı kapat';

  @override
  String get exitTheAppToSaveBattery => 'Pili korumak için uygulamadan çık';

  @override
  String get playNow => 'Şimdi oynat';

  @override
  String get skipRecap => 'Özeti atla';

  @override
  String get unlockControls => 'Kontrollerin kilidini aç';

  @override
  String get tapToUnlock => 'Kilit açmak için dokun';

  @override
  String get subtitleDelay => 'Altyazı gecikmesi';

  @override
  String get audioDelay => 'Ses gecikmesi';

  @override
  String get androidPlayer => 'Android Oynatıcı (Deneysel)';

  @override
  String get androidPlayerUnavailable => 'Android Oynatıcı başlatılamadı';

  @override
  String get audioNormalization => 'Ses normalleştirme';

  @override
  String get searchSubtitlesOnline => 'Altyazıları çevrimiçi ara';

  @override
  String get loadFromFile => 'Dosyadan yükle…';

  @override
  String get translateSubtitles => 'Altyazıları çevir…';

  @override
  String get language => 'Dil:';

  @override
  String get movieOrShowTitle => 'Film veya dizi başlığı';

  @override
  String get theQuickBrownFox => 'Hızlı kahverengi tilki';

  @override
  String get seekBar => 'Atlama çubuğu';

  @override
  String get autoScrollSettings => 'Otomatik kaydırma ayarları';

  @override
  String get autoScroll => 'Otomatik kaydırma';

  @override
  String get touchThePageToPauseItPicksUpAgainWhenYouLetGo =>
      'Duraklatmak için sayfaya dokun — bıraktığında kaldığı yerden devam eder.';

  @override
  String get floatingButton => 'Yüzen düğme';

  @override
  String get nextChapter => 'Sonraki bölüm';

  @override
  String get orKeepPulling => 'ya da çekmeye devam et';

  @override
  String get thatSTheLastChapter => 'Bu son bölüm.';

  @override
  String get readerSettings => 'Okuyucu ayarları';

  @override
  String get noOtherChaptersLoadedYet => 'Başka bölüm henüz yüklenmedi';

  @override
  String get chapters => 'Bölümler';

  @override
  String get direction => 'Yön';

  @override
  String get autoWebtoonMode => 'Otomatik webtoon modu';

  @override
  String get pullToChangeChapter => 'Bölüm değiştirmek için çek';

  @override
  String get volumeKeysTurnPages => 'Ses tuşları sayfa çevirir';

  @override
  String get invertVolumeKeys => 'Ses tuşlarını ters çevir';

  @override
  String get brightness => 'Parlaklık';

  @override
  String get previousChapter => 'Önceki bölüm';

  @override
  String get thisTitle => 'Bu başlık';

  @override
  String get nextChapter2 => 'Sonraki bölüm →';

  @override
  String get textSize => 'Metin boyutu';

  @override
  String get appliesStraightAway => 'Hemen uygulanır';

  @override
  String get left => 'Sol';

  @override
  String get justify => 'İki yana yasla';

  @override
  String get ltr => 'LTR';

  @override
  String get rtl => 'RTL';

  @override
  String get letterSpacing => 'Harf aralığı';

  @override
  String get wordSpacing => 'Kelime aralığı';

  @override
  String get alignment => 'Hizalama';

  @override
  String get a => 'A';

  @override
  String get searchEpisodes => 'Bölümlerde ara';

  @override
  String get titleOrEpisodeNumber => 'Başlık veya bölüm numarası';

  @override
  String get failedToLoadThisTitle => 'Bu başlık yüklenemedi';

  @override
  String get offlineTitle => 'Çevrimdışısın';

  @override
  String get offlineBody => 'Bağlantını denetle ve tekrar dene.';

  @override
  String get backOnline => 'Back online';

  @override
  String get noInternet => 'No internet connection';

  @override
  String get changeStatus => 'Durumu değiştir';

  @override
  String get tracking => 'İzleme';

  @override
  String get noEpisodesAvailableFromThisSource => 'Bu kaynaktan bölüm yok';

  @override
  String get episodesNotYetAired => 'Episodes not yet aired — check back later';

  @override
  String get noEpisodesMatchYourSearch => 'Aramana uyan bölüm yok';

  @override
  String get everyChapterIsAlreadyDownloaded => 'Her bölüm zaten indirilmiş';

  @override
  String get downloadChapters => 'Bölümleri indir';

  @override
  String get thisWillTakeAWhileAndUseALotOfStorage =>
      'Bu biraz sürer ve çok yer kaplar';

  @override
  String get findEpisode => 'Bölüm bul';

  @override
  String get findChapter => 'Find chapter';

  @override
  String get refreshChapters => 'Bölümleri yenile';

  @override
  String get refreshEpisodes => 'Bölümleri yenile';

  @override
  String get reverseList => 'Listeyi ters çevir';

  @override
  String get seasons => 'Sezonlar';

  @override
  String get goToEpisode => 'Bölüme git';

  @override
  String get episodeNumber => 'Bölüm numarası';

  @override
  String get cancelDownload => 'İndirmeyi iptal et';

  @override
  String get downloaded => 'İndirildi';

  @override
  String get downloadChapter => 'Bölümü indir';

  @override
  String get deleteDownload => 'İndirmeyi sil';

  @override
  String get resumeDownload => 'İndirmeye devam et';

  @override
  String get status => 'Durum';

  @override
  String get year => 'Yıl';

  @override
  String get studio => 'Stüdyo';

  @override
  String get genres => 'Türler';

  @override
  String get synopsis => 'Konu';

  @override
  String get readMore => 'Devamını oku';

  @override
  String get downloadChooseServer => 'İndir · sunucu seç';

  @override
  String get noDownloadSourcesFound => 'İndirme kaynağı bulunamadı';

  @override
  String get audio => 'Ses';

  @override
  String get noEpisodesMatch => 'Eşleşen bölüm yok';

  @override
  String get selectEpisodes => 'Bölüm seç';

  @override
  String get startFrom => 'Buradan başla';

  @override
  String get jumpToEpisode2 => 'Bölüme atla';

  @override
  String get downloadEpisodes => 'Bölümleri indir';

  @override
  String get noEpisodes => 'Bölüm yok';

  @override
  String get dub2 => 'dublaj';

  @override
  String get autoBestAvailable => 'Otomatik · en iyisi';

  @override
  String get linksReloaded => 'Bağlantılar yenilendi';

  @override
  String get noSourcesFoundForThisEpisode => 'Bu bölüm için kaynak bulunamadı';

  @override
  String get starring => 'Oyuncular';

  @override
  String get creators => 'Yaratıcılar';

  @override
  String get notify => 'Bildir';

  @override
  String get stopAlerts => 'Uyarıları durdur';

  @override
  String get trackedEditStatusScoreProgress =>
      'İzleniyor — durum, puan ve ilerlemeyi düzenle';

  @override
  String get openSourceSite => 'Kaynak sitesini aç';

  @override
  String get signInToSource => 'Oturum aç';

  @override
  String get welcomeBack => 'Tekrar hoş geldin';

  @override
  String get signInToSyncYourListAcrossDevices =>
      'Listeni cihazlar arasında eşitlemek için oturum aç.';

  @override
  String get logIn => 'Giriş yap';

  @override
  String get passwordMustBeAtLeast8Characters =>
      'Şifre en az 8 karakter olmalı';

  @override
  String get createAccount => 'Hesap oluştur';

  @override
  String get saveYourListAndContinueWatchingAnywhere =>
      'Listeni kaydet, her yerden izlemeye devam et.';

  @override
  String get notSignedIn => 'Oturum açık değil';

  @override
  String get noAccountConnected => 'Bağlı hesap yok';

  @override
  String get haveTheApp => 'Uygulamayı indirdin mi?';

  @override
  String get noApp => 'Uygulama yok mu?';

  @override
  String get resetPassword => 'Şifreyi sıfırla';

  @override
  String get youExampleCom => 'sen@ornek.com';

  @override
  String get sendLink => 'Bağlantı gönder';

  @override
  String get email => 'E-posta';

  @override
  String get password => 'Şifre';

  @override
  String get forgotPassword => 'Şifreni mi unuttun?';

  @override
  String get name => 'Ad';

  @override
  String get password8Characters => 'Şifre (8+ karakter)';

  @override
  String get editName => 'Adı düzenle';

  @override
  String get yourName => 'Adın';

  @override
  String get couldnTUpdateYourName => 'Adın güncellenemedi';

  @override
  String get pairATV => 'TV\'yi eşle';

  @override
  String get addPhoto => 'Fotoğraf ekle';

  @override
  String get backUpBeforeLoggingOut => 'Çıkmadan önce yedeklensin mi?';

  @override
  String get logOutAnyway => 'Yine de çık';

  @override
  String get reconnect => 'Yeniden bağlan';

  @override
  String get signInWithYourPhone => 'Telefonunla oturum aç';

  @override
  String get signingIn => 'Oturum açılıyor…';

  @override
  String get getANewCode => 'Yeni kod al';

  @override
  String get sendTrackers => 'İzleyicileri gönder';

  @override
  String get chooseTrackersToSend => 'Gönderilecek izleyicileri seç';

  @override
  String get sendToTV => 'TV\'ye gönder';

  @override
  String get signInToYourAccountFirstNthenPairYourTV =>
      'Önce hesabına oturum aç,\nsonra TV\'ni eşle.';

  @override
  String get enterTheCodeFromYourTV => 'TV\'ndeki kodu gir';

  @override
  String get abcd2345 => 'ABCD 2345';

  @override
  String get thisTVWillSignIntoYourAccountYouCanSignItOutLater =>
      'Bu TV hesabına oturum açacak. Daha sonra oturumu kapatabilirsin.';

  @override
  String get alsoSendYourTrackersAniListMyAnimeListSimkl =>
      'İzleyicilerini de gönder (AniList, MyAnimeList, Simkl)';

  @override
  String get yourTVIsSignedIn => 'TV\'n oturum açtı';

  @override
  String get itShouldSwitchToYourAccountInAMoment =>
      'Kısa süre içinde hesabına geçecek.';

  @override
  String get backedUpToCloud => 'Buluta yedeklendi';

  @override
  String get couldnTSaveTheBackupFileStoragePermissionMayBeNeeded =>
      'Yedek dosyası kaydedilemedi — depolama izni gerekebilir.';

  @override
  String get noCloudBackupFound => 'Bulut yedeği bulunamadı';

  @override
  String get thatFileIsnTAValidBackup => 'Bu dosya geçerli bir yedek değil.';

  @override
  String get pickABackup => 'Bir yedek seç';

  @override
  String get couldnTReadThatBackupFile => 'Bu yedek dosyası okunamadı.';

  @override
  String get restoreComplete => 'Geri yükleme tamamlandı';

  @override
  String get saveToAFile => 'Bir dosyaya kaydet';

  @override
  String get saveABackupFileToYourDownloadsFolder =>
      'Yedek dosyasını İndirilenler klasörüne kaydet';

  @override
  String get backUpToCloud => 'Buluta yedekle';

  @override
  String get saveACopyToYourAccountNeedsSignIn =>
      'Hesabına bir kopya kaydet · oturum açman gerekir';

  @override
  String get restoreFromAFile => 'Bir dosyadan geri yükle';

  @override
  String get pickABackupFileYouSavedEarlier =>
      'Daha önce kaydettiğin bir yedek dosyası seç';

  @override
  String get restoreFromCloud => 'Bulutdan geri yükle';

  @override
  String get bringBackYourLatestCloudBackup =>
      'En son bulut yedeğini geri getir';

  @override
  String get episodesYouDownloadAppearHere =>
      'İndirdiğin bölümler burada görünür';

  @override
  String get deleteAllEpisodes => 'Tüm bölümleri sil';

  @override
  String get deleteAllDownloads => 'Tüm indirilenler silinsin mi?';

  @override
  String get deleteAll => 'Tümünü sil';

  @override
  String get changeDownloadFolder => 'İndirme klasörünü değiştir';

  @override
  String get savingTo => 'Şuraya kaydediliyor';

  @override
  String get needsAFileManagerAppOnTheTV =>
      'TV\'de bir dosya yöneticisi uygulaması gerekir';

  @override
  String get downloadLocation => 'İndirme konumu';

  @override
  String get novelChaptersYouDownloadAppearHere =>
      'İndirdiğin roman bölümleri burada görünür';

  @override
  String get stopDownloading => 'İndirme durdurulsun mu?';

  @override
  String get keepGoing => 'Devam et';

  @override
  String get stopAll => 'Tümünü durdur';

  @override
  String get searchDownloads => 'İndirilenlerde ara';

  @override
  String get deleteAllChapters => 'Tüm bölümleri sil';

  @override
  String get deleteAllChapters2 => 'Tüm bölümler silinsin mi?';

  @override
  String get chapter => 'Bölüm';

  @override
  String get downloadSettings => 'İndirme ayarları';

  @override
  String get parallelDownloads => 'Paralel indirme';

  @override
  String get connectionsPerDownload => 'İndirme başına bağlantı';

  @override
  String get novels => 'Romanlar';

  @override
  String get noDownloadsMatchYourSearch => 'Aramana uyan indirme yok';

  @override
  String get collapseAll => 'Tümünü daralt';

  @override
  String get requestedControl => 'Kontrol istedi';

  @override
  String get noParticipantsYet => 'Henüz katılımcı yok';

  @override
  String get guest => 'Misafir';

  @override
  String get wantsControl => 'Kontrol istiyor';

  @override
  String get giveControl => 'Kontrolü ver';

  @override
  String get hostControlsPlayback => 'Ev sahibi oynatmayı kontrol ediyor';

  @override
  String get requestControl => 'Kontrol iste';

  @override
  String get inviteCopied => 'Davet kopyalandı';

  @override
  String get roomChat => 'Oda Sohbeti';

  @override
  String get noMessagesYet => 'Henüz mesaj yok';

  @override
  String get message => 'Mesaj…';

  @override
  String get invite => 'Davet et';

  @override
  String get watchTogether => 'Birlikte İzle';

  @override
  String get createARoom => 'Oda oluştur';

  @override
  String get joinWithACode => 'Kodla katıl';

  @override
  String get roomNotFound => 'Oda bulunamadı';

  @override
  String get enterRoomCode => 'Oda kodunu gir';

  @override
  String get eGABC234 => 'örn. ABC234';

  @override
  String get hostIsChoosing => 'Ev sahibi seçiyor…';

  @override
  String get youLlStartWatchingAutomaticallyWhenTheHostPlaysSomething =>
      'Ev sahibi bir şey oynattığında izlemeye otomatik başlayacaksın.';

  @override
  String get participants => 'Katılımcılar';

  @override
  String get signInToUseWatchParty =>
      'İzleme Partisi\'ni kullanmak için oturum aç';

  @override
  String get youReAlreadyInAParty => 'Zaten bir partidesin';

  @override
  String get watchTogether2 => 'Birlikte izle';

  @override
  String get createAPartyAndInviteFriendsOrJoinAnExistingOneWithACode =>
      'Bir parti oluştur ve arkadaşlarını davet et, ya da bir kodla var olan bir partiye katıl.';

  @override
  String get aniyomiIsnTAvailableOnThisDevice =>
      'Aniyomi bu cihazda kullanılamıyor.';

  @override
  String get installed => 'Kuruldu';

  @override
  String get repositories => 'Depolar';

  @override
  String get languages => 'Diller';

  @override
  String get addAniyomiRepo => 'Aniyomi deposu ekle';

  @override
  String get noAniyomiSourcesInstalled => 'Kurulu Aniyomi kaynağı yok.';

  @override
  String get removeRepo => 'Depo kaldırılsın mı?';

  @override
  String get noAniyomiReposAddedYetNPressAddAniyomiRepoToAddOne =>
      'Henüz Aniyomi deposu eklenmedi.\nEklemek için \"Aniyomi deposu ekle\"ye bas.';

  @override
  String get addRepository => 'Depo ekle';

  @override
  String get searchNovelSources => 'Roman kaynaklarında ara';

  @override
  String get noSourcesInstalledYet => 'Henüz kaynak kurulmadı.';

  @override
  String get addNovelRepo => 'Roman deposu ekle';

  @override
  String get removeRepository => 'Depoyu kaldır';

  @override
  String get noSourcesInThisRepo => 'Bu depoda kaynak yok.';

  @override
  String get addRepo => 'Depo ekle';

  @override
  String get noProvidersInstalled => 'Kurulu sağlayıcı yok.';

  @override
  String get noSourcesInThisRepoYet => 'Bu depoda henüz kaynak yok.';

  @override
  String get leaveBlankToUseTheRepoSOwnName =>
      'Deponun kendi adını kullanmak için boş bırak';

  @override
  String get addCloudStreamRepo => 'CloudStream deposu ekle';

  @override
  String get noCloudStreamSourcesInstalled => 'Kurulu CloudStream kaynağı yok.';

  @override
  String get cloudstream => 'cloudstream';

  @override
  String get sourceSettings => 'Kaynak ayarları';

  @override
  String get otherSettings => 'Diğer ayarlar';

  @override
  String get otherSettingsSubtitle =>
      'Bu kaynağın burada henüz gösteremediğimiz ayarları var';

  @override
  String get sourceDomain => 'Kaynak alan adı';

  @override
  String get sourceDomainHint =>
      'Kaynağın kendi alan adını kullanmak için boş bırak.';

  @override
  String resetSourceDataConfirm(String name) {
    return '$name kaydedilmiş verisi sıfırlansın mı? Bu, kaydedilmiş ayarlarını, oturumunu ve çerezlerini temizler. Listen, geçmişin ve indirilenlerin etkilenmez.';
  }

  @override
  String get removeRepository2 => 'Depo kaldırılsın mı?';

  @override
  String get removeThisRepositoryAndItsSources =>
      'Bu depo ve kaynakları kaldırılsın mı?';

  @override
  String get removed => 'Çıkarıldı';

  @override
  String get alreadyUpToDate => 'Zaten güncel';

  @override
  String get removeRepo2 => 'Depoyu kaldır';

  @override
  String get noInstallableSourcesFoundInThisRepo =>
      'Bu depoda kurulabilir kaynak bulunamadı.';

  @override
  String get thisRemovesTheSourceFromYourInstalledList =>
      'Bu, kaynağı kurulu listenin dışına çıkarır.';

  @override
  String get addCSRepo => 'CS deposu ekle';

  @override
  String get cloudstreamIsnTAvailableOnThisDevice =>
      'CloudStream bu cihazda kullanılamıyor.';

  @override
  String get checkUpdates => 'Güncellemeleri denetle';

  @override
  String get pasteACloudStreamRepositoryURL =>
      'Bir CloudStream depo URL\'si yapıştır.';

  @override
  String get reTest => 'Yeniden test et';

  @override
  String get noEnabledSourcesToTest => 'Test edilecek etkin kaynak yok.';

  @override
  String get notSearched => 'Aranmadı';

  @override
  String get thisSourceHasNoSettings => 'Bu kaynağın ayarı yok';

  @override
  String get resetToDefaults => 'Varsayılanlara sıfırla';

  @override
  String get providerSettings => 'Sağlayıcı ayarları';

  @override
  String get openThisSourceSOwnSettingsEGServerLanguage =>
      'Bu kaynağın kendi ayarlarını aç (örn. sunucu, dil)';

  @override
  String get theProviderWillBeRemovedFromYourInstalledSources =>
      'Sağlayıcı kurulu kaynakların arasından çıkarılacak.';

  @override
  String get addMihonRepo => 'Mihon deposu ekle';

  @override
  String get addTsundokuRepo => 'Tsundoku deposu ekle';

  @override
  String get addIReaderRepo => 'IReader deposu ekle';

  @override
  String get noTsundokuReposAddedYetNTapAddTsundokuRepoToAddOne =>
      'Henüz Tsundoku deposu yok.\\nEklemek için \"Tsundoku deposu ekle\"ye dokunun.';

  @override
  String get noIReaderReposAddedYetNTapAddIReaderRepoToAddOne =>
      'Henüz IReader deposu yok.\\nEklemek için \"IReader deposu ekle\"ye dokunun.';

  @override
  String get noMihonReposAddedYetNTapAddMihonRepoToAddOne =>
      'Henüz Mihon deposu eklenmedi.\nEklemek için \"Mihon deposu ekle\"ye dokun.';

  @override
  String get n1Update => '1 güncelleme';

  @override
  String get noExtensionsFoundInThisRepo => 'Bu depoda uzantı bulunamadı.';

  @override
  String get thisRemovesTheExtensionFromYourInstalledSources =>
      'Bu, uzantıyı kurulu kaynakların arasından çıkarır.';

  @override
  String get noMihonSourcesInstalled => 'Kurulu Mihon kaynağı yok.';

  @override
  String get noTsundokuSourcesInstalled => 'Kurulu Tsundoku kaynağı yok.';

  @override
  String get noIReaderSourcesInstalled => 'Kurulu IReader kaynağı yok.';

  @override
  String get noAniyomiReposAddedYetNTapAddAniyomiRepoToAddOne =>
      'Henüz Aniyomi deposu eklenmedi.\nEklemek için \"Aniyomi deposu ekle\"ye dokun.';

  @override
  String get clearAll => 'Tümünü temizle';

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
  String get nothingWatchedYet => 'Henüz izlenen bir şey yok';

  @override
  String get nothingReadYet => 'Henüz okunan bir şey yok';

  @override
  String get checkingForNewEpisodes => 'Yeni bölümler aranıyor…';

  @override
  String get checkNow => 'Şimdi denetle';

  @override
  String get turnOff => 'Kapat';

  @override
  String get joinBetaUpdates => 'Beta güncellemelerine katılınsın mı?';

  @override
  String get joinBeta => 'Beta\'ya katıl';

  @override
  String get whatSNew => 'Yenilikler';

  @override
  String get categories => 'Kategoriler';

  @override
  String get moviesSeries2 => 'Film/Dizi';

  @override
  String get longPressASourceToPinItToTheTop =>
      'Bir kaynağı üste sabitlemek için uzun bas';

  @override
  String get searchSources => 'Kaynaklarda ara';

  @override
  String get justLook => 'Sadece göz at';

  @override
  String get moveProgressHere => 'İlerlemeyi buraya taşı';

  @override
  String get newAniListList => 'Yeni AniList listesi';

  @override
  String get rewatchingFavourites => 'Tekrar izleme, Favoriler, …';

  @override
  String get anilistCustomLists => 'AniList özel listeleri';

  @override
  String get savedToYourAniListAccount => 'AniList hesabına kaydedildi';

  @override
  String get newList => 'Yeni liste';

  @override
  String get createsItOnAniList => 'AniList\'de oluşturur';

  @override
  String get yourTrackersDisagree => 'İzleyicilerin anlaşmıyor';

  @override
  String get applyingSetsThemAllToTheNumberBelow =>
      'Uygulamak hepsini aşağıdaki sayıya ayarlar.';

  @override
  String get wrongTitleChangeMatch => 'Yanlış başlık mı? Eşleşmeyi değiştir';

  @override
  String get searchTheCorrectTitle => 'Doğru başlığı ara…';

  @override
  String get noMatchesFound => 'Eşleşme bulunamadı';

  @override
  String get removeFromMyList => 'My List\'ten çıkar';

  @override
  String get details => 'Ayrıntılar';

  @override
  String get noDescriptionAvailable => 'Açıklama yok.';

  @override
  String get playWith => 'Şununla oynat…';

  @override
  String get playMirror => 'Aynayı oynat';

  @override
  String get chooseLinkFirst => 'Choose link before playing';

  @override
  String get chooseLinkFirstSubtitle =>
      'Show the link list every time you play an episode';

  @override
  String get chooseTheSourceBeforeItStarts => 'Başlamadan önce kaynağı seç';

  @override
  String get reloadLinks => 'Bağlantıları yenile';

  @override
  String get fetchFreshStreamsIfPlaybackKeepsFailing =>
      'Oynatma sürekli başarısız olursa yeni akışlar getir';

  @override
  String get alsoUpdatesYourConnectedTrackers =>
      'Bağlı izleyicilerini de günceller';

  @override
  String get markThisAndAllAboveAsWatched =>
      'Bunu ve üsttekilerin tümünü izlendi işaretle';

  @override
  String get playThisEpisodeWith => 'Bu bölümü şununla oynat';

  @override
  String get builtInPlayer => 'Yerleşik oynatıcı';

  @override
  String get mpvPlayer => 'mpv';

  @override
  String get otherApps => 'Diğer uygulamalar';

  @override
  String get seeAll2 => 'Tümünü Gör';

  @override
  String get webView => 'WebView';

  @override
  String get openInBrowser => 'Tarayıcıda aç';

  @override
  String get markAsRead => 'Okundu işaretle';

  @override
  String get copyLink => 'Bağlantıyı kopyala';

  @override
  String get removeTracking => 'İzlemeyi kaldır';

  @override
  String get noTrackersConnectedNConnectOneInSettingsConnections =>
      'Bağlı izleyici yok.\nAyarlar → Bağlantılar\'dan birine bağlan.';

  @override
  String get syncAllAtOnce => 'Hepsini bir kerede eşitle';

  @override
  String get addTracking => 'İzlemeye ekle';

  @override
  String get addToYourList => 'Listene ekle';

  @override
  String get removeFromList => 'Listeden çıkar';

  @override
  String get customLists => 'Özel listeler';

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
  String get notInAny => 'Hiçbirinde değil';

  @override
  String get status2 => 'DURUM';

  @override
  String get applyChanges => 'Değişiklikleri uygula';

  @override
  String get navigationBar => 'Gezinme çubuğu';

  @override
  String get navigationBarSubtitle =>
      'Hangi sekmeler görünsün ve sıralaması ne olsun';

  @override
  String get navDockBehavior => 'Dock behavior';

  @override
  String get keepDockExpanded => 'Keep dock expanded';

  @override
  String get keepDockExpandedSubtitle =>
      'Keep the labels visible while scrolling';

  @override
  String connectedCount(int count) {
    return '$count bağlı';
  }

  @override
  String get syncLibraryAlreadySynced =>
      'Kitaplığın zaten bu hesaba eşitlenmiş.';

  @override
  String syncLibraryPushed(int history, int list) {
    return '$history geçmiş ve $list liste öğesi hesabına eşitlendi.';
  }

  @override
  String navTabsOnBar(int count, int max) {
    return 'Çubukta · $count/$max';
  }

  @override
  String episodeAirsIn(int episode, String when) {
    return 'B $episode · $when içinde';
  }

  @override
  String get duration => 'Süre';

  @override
  String get score => 'Puan';

  @override
  String get popularity => 'Popülerlik';

  @override
  String get favourites => 'Favourites';

  @override
  String get sourceMaterial => 'Kaynak eser';

  @override
  String get country => 'Ülke';

  @override
  String get aired => 'Yayınlandı';

  @override
  String get nativeTitle => 'Yerel başlık';

  @override
  String get alsoKnownAs => 'Şu adlarla bilinir';

  @override
  String get tags => 'Etiketler';

  @override
  String showSpoilerTags(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# spoiler etiketi göster',
      one: '# spoiler etiketi göster',
    );
    return '$_temp0';
  }

  @override
  String get navTabsSwitcher => 'Mod değiştirici';

  @override
  String get navTabsSwitcherWhy => 'Ortadaki yeri alır';

  @override
  String get navTabsOpensOn => 'Açılışta açılır';

  @override
  String get navTabsNotShown => 'Gösterilmez';

  @override
  String get navTabsEveryTabOnBar => 'Her sekme çubukta.';

  @override
  String get searchMovesToHomeInZMode =>
      'Z Mode\'da arama, Ana sayfanın en üstüne taşınır.';

  @override
  String navTabsHelp(int minTabs, int maxTabs) {
    return 'Sıralamak için sürükle. Çubuğa $minTabs–$maxTabs sekme sığar; mod değiştirici ortadaki yeri alır.\n\nProfil sabitlenir, çünkü Ayarlar\'a giden tek yol odur — gizlersen bu ekrana dönecek yol kalmaz. Yayın akışı yalnızca Yayın modunda görünür; okurken gösterilecek bir yayın akışı yoktur.';
  }

  @override
  String get navTabsStreamingOnly => 'Yalnızca Yayın';

  @override
  String get navTabsRemove => 'Çıkar';

  @override
  String navTabsKeepMinTabs(int min) {
    return 'En az $min sekme kalsın';
  }

  @override
  String get navTabsAdd => 'Ekle';

  @override
  String get navTabsBarFull => 'Çubuk dolu';

  @override
  String filterShowResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '# sonuç göster',
      one: '# sonuç göster',
    );
    return '$_temp0';
  }

  @override
  String addedCloudStreamSourcesCount(int count) {
    return 'Eklendi — $count CloudStream kaynağı kullanılabilir';
  }

  @override
  String failedToAddRepository(String error) {
    return 'Depo eklenemedi: $error';
  }

  @override
  String get repositoryUrlLabel => 'Depo URL\'si';

  @override
  String noResultsFor(String query) {
    return '\"$query\" için sonuç yok';
  }

  @override
  String get yourSavedTitles => 'Kaydettiğin diziler';

  @override
  String myListPlusTrackers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'İzleyici',
      one: 'İzleyici',
    );
    return 'My List + $count $_temp0';
  }

  @override
  String get sort => 'Sırala';

  @override
  String get shuffle => 'Rastgele seç';

  @override
  String get giveItAName => 'Bir ad ver';

  @override
  String get youAlreadyHaveThatOne => 'Böyle bir tane zaten var';

  @override
  String get thatNameIsTaken => 'Bu ad alınmış';

  @override
  String get notConnected => 'Bağlı değil';

  @override
  String connectedWithViewer(String name) {
    return 'Bağlandı · $name';
  }

  @override
  String get allTypes => 'Tüm türler';

  @override
  String get nothingHereInThisFilter => 'Bu filtrede hiçbir şey yok';

  @override
  String get noMangaHereInThisFilter => 'Bu filtrede manga yok';

  @override
  String get noNovelsHereInThisFilter => 'Bu filtrede roman yok';

  @override
  String get mangaYouAddAppearHere => 'Eklediğin manga burada görünür';

  @override
  String get novelsYouAddAppearHere => 'Eklediğin romanlar burada görünür';

  @override
  String get relations => 'İlişkiler';

  @override
  String get overview => 'Overview';

  @override
  String get director => 'Director';

  @override
  String get writer => 'Writer';

  @override
  String get characters => 'Karakterler';

  @override
  String get noCastInformation => 'Oyuncu bilgisi yok';

  @override
  String get noRelatedTitles => 'İlgili başlık yok';

  @override
  String get markedAsWatched => 'İzlenildi olarak işaretlendi';

  @override
  String get markedUnwatched => 'İzlenmedi olarak işaretlendi';

  @override
  String markedEpisodesAsWatched(int count) {
    return '$count bölüm izlendi olarak işaretlendi';
  }

  @override
  String get openInBrowserSubtitle => 'Bu bölümü kaynağın kendi sitesinde oku';

  @override
  String get readingSettings => 'Okuma ayarları';

  @override
  String get markedAsRead => 'Okundu olarak işaretlendi';

  @override
  String get markedUnread => 'Okunmadı olarak işaretlendi';

  @override
  String markedChaptersAsRead(int count) {
    return '$count bölüm okundu olarak işaretlendi';
  }

  @override
  String downloadChaptersQuestion(int count) {
    return '$count bölüm indirilsin mi?';
  }

  @override
  String get cachedSourceJsFiles => 'Önbelleğe alınmış kaynak .js dosyaları';

  @override
  String disconnectTrackerQuestion(String name) {
    return '$name bağlantısı kesilsin mi?';
  }

  @override
  String trackerDisconnectBody(String name) {
    return 'Otomatik eşitleme durur. $name hesabın değişmez — istediğin zaman yeniden bağlanabilirsin.';
  }

  @override
  String connectedAs(String name) {
    return '$name olarak bağlandı';
  }

  @override
  String trackerConnectionCanceled(String name) {
    return '$name bağlantısı iptal edildi';
  }

  @override
  String connectTracker(String name) {
    return '$name bağla';
  }

  @override
  String get connectingEllipsis => 'Bağlanıyor…';

  @override
  String updateTrackerAsYouWatch(String name) {
    return 'İzledikçe $name hesabını güncelle';
  }

  @override
  String findingTitle(String title) {
    return '\"$title\" aranıyor…';
  }

  @override
  String titleIsntOnThisSource(String title) {
    return '\"$title\" bu kaynakta yok';
  }

  @override
  String couldntOpenTitle(String title) {
    return '\"$title\" açılamadı';
  }

  @override
  String get noWebPageForThisSource => 'Bu kaynak için web sayfası yok';

  @override
  String get couldNotOpenSourceSite => 'Kaynak sitesi açılamadı';

  @override
  String notificationsOffFor(String title) {
    return '\"$title\" için bildirimler kapalı';
  }

  @override
  String youllBeNotifiedOfNewEpisodesFor(String title) {
    return '\"$title\" için yeni bölümlerde haber vereceğiz';
  }

  @override
  String youllBeNotifiedOfNewChaptersFor(String title) {
    return '\"$title\" için yeni bölümlerde haber vereceğiz';
  }

  @override
  String get external => 'Harici';

  @override
  String episodeLabel(int number) {
    return 'Bölüm $number';
  }

  @override
  String downloadSeasonEpisode(int season, int episode) {
    return 'S$season:E$episode indir';
  }

  @override
  String downloadEpisodeLabel(int episode) {
    return 'E$episode indir';
  }

  @override
  String get continueLabel => 'Devam et';

  @override
  String continueEpisode(int episode) {
    return 'E$episode devam et';
  }

  @override
  String get noEpisodesToDownload => 'İndirilecek bölüm yok';

  @override
  String get addedToDownloads => 'İndirilenlere eklendi';

  @override
  String downloadingNEpisodes(int count) {
    return '$count bölüm indiriliyor';
  }

  @override
  String get addToMyList => 'My List\'e ekle';

  @override
  String get notifyOnNewChapters => 'Yeni bölümlerde haber ver';

  @override
  String get notifyOnNewEpisodes => 'Yeni bölümlerde haber ver';

  @override
  String get allowNotificationsForAlerts =>
      'Allow notifications in Android settings to receive alerts.';

  @override
  String get syncStatusScoreProgress => 'Durum, puan ve ilerlemeyi eşitle';

  @override
  String seasonCount(int count) {
    return '$count Sezon';
  }

  @override
  String episodeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Bölüm',
      one: '1 Bölüm',
    );
    return '$_temp0';
  }

  @override
  String chapterCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Bölüm',
      one: '1 Bölüm',
    );
    return '$_temp0';
  }

  @override
  String get thisSourceNeedsSpecialHeadersUsingBuiltIn =>
      'Bu kaynak, harici oynatıcının gönderemeyeceği özel başlıklar istiyor — yerleşik oynatıcı kullanılıyor.';

  @override
  String timerMinutes(int count) {
    return '$count dakika';
  }

  @override
  String couldNotLoadSubtitle(String error) {
    return 'Altyazı yüklenemedi: $error';
  }

  @override
  String get speed => 'Hız';

  @override
  String get styledSubtitlesLibassSubtitle =>
      'Gerçek .ass biçimlendirme — işaretler, karaoke. Uygulamak için bölümü yeniden aç.';

  @override
  String couldntDownloadFile(String file) {
    return '$file indirilemedi';
  }

  @override
  String get audioNormalizationSubtitle =>
      'Ses seviyesini dengeler — kısık diyaloğu yükseltir, yüksek sahneleri dizginler';

  @override
  String get playbackSpeed => 'Oynatma Hızı';

  @override
  String get quality => 'Kalite';

  @override
  String get sources => 'Kaynaklar';

  @override
  String get normalSpeed => 'Normal';

  @override
  String get subtitles => 'Altyazılar';

  @override
  String preferredLanguageColon(String name) {
    return 'Tercih edilen dil: $name';
  }

  @override
  String nextCount(int count) {
    return 'Sonraki $count';
  }

  @override
  String allCount(int count) {
    return 'Tümü $count';
  }

  @override
  String notSavedCount(int count) {
    return '$count kaydedilmedi';
  }

  @override
  String get airsIn => 'yayınlanıyor: ';

  @override
  String get selectAll => 'Tümünü seç';

  @override
  String get best => 'En iyi';

  @override
  String get direct => 'Doğrudan';

  @override
  String get hls => 'HLS';

  @override
  String serverWithHost(int number, String host) {
    return 'Sunucu $number · $host';
  }

  @override
  String serverNumber(int number) {
    return 'Sunucu $number';
  }

  @override
  String downloadCountEpisodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bölüm indir',
      one: '1 bölüm indir',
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
      'Bu işlem bölümleri tek tek yapar ve uzun sürebilir. İndirilenler ekranından durdurabilirsin.';

  @override
  String queuedChapters(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bölüm',
      one: '1 bölüm',
    );
    return '$_temp0 kuyrukta';
  }

  @override
  String seasonNumber(int number) {
    return 'Sezon $number';
  }

  @override
  String get listView => 'Liste görünümü';

  @override
  String get gridView => 'Izgara görünümü';

  @override
  String get refreshingChapters => 'Bölümler yenileniyor…';

  @override
  String get refreshingEpisodes => 'Bölümler yenileniyor…';

  @override
  String chapterLabel(int number) {
    return 'Bölüm $number';
  }

  @override
  String get continueBadge => 'DEVAM ET';

  @override
  String get fillerBadge => 'FILLER';

  @override
  String get downloadUnsupported => 'İndirme desteklenmiyor';

  @override
  String get retryDownload => 'İndirmeyi yeniden dene';

  @override
  String get downloadEpisode => 'Bölümü indir';

  @override
  String get pauseDownload => 'İndirmeyi duraklat';

  @override
  String fromEpisode(int episode) {
    return 'E$episode bölümünden';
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
    return 'Bölüm $number, $title';
  }

  @override
  String searchColon(String query) {
    return 'Arama: $query';
  }

  @override
  String decoderColon(String label) {
    return 'Çözücü · $label';
  }

  @override
  String get megaSkipDuration => 'MegaSkip süresi';

  @override
  String get settingsTooltip => 'Ayarlar';

  @override
  String episodeCountWithRange(int count, String range) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bölüm',
      one: '1 bölüm',
    );
    return '$_temp0 · $range';
  }

  @override
  String get sourceTimedOut => 'Zaman aşımı';

  @override
  String get blockedByTheSite => 'Site tarafından engellendi';

  @override
  String get sourceCouldntBeReached => 'Ulaşılamadı';

  @override
  String get thatSourceCouldNotBeReached => 'O kaynağa ulaşılamadı';

  @override
  String get noSourceCouldBeReached => 'Hiçbir kaynağa ulaşılamadı';

  @override
  String andNMore(int count) {
    return 've $count tane daha';
  }

  @override
  String get tryClearingYourFiltersOrSearchDifferentTitle =>
      'Filtrelerini temizlemeyi ya da farklı bir başlık aramayı dene.';

  @override
  String noModeSourcesYet(String mode) {
    return 'Henüz $mode kaynağı yok';
  }

  @override
  String get browseRepositories => 'Depolara göz at';

  @override
  String filteredSource(String source) {
    return 'Filtreli · $source';
  }

  @override
  String get turnAllOn => 'Tümünü aç';

  @override
  String get sortUpper => 'SIRALA';

  @override
  String get typeUpper => 'TÜR';

  @override
  String get audioUpper => 'SES';

  @override
  String get genreUpper => 'TÜR';

  @override
  String get searchGroupMyLibrary => 'Kitaplığım';

  @override
  String get searchGroupOffline => 'Çevrimdışı';

  @override
  String get genreMatchAny => 'Bunlardan biri';

  @override
  String get genreMatchAll => 'Bunların tümü';

  @override
  String get filterPresets => 'Ön ayarlar';

  @override
  String get saveFilterPreset => 'Ön ayarı kaydet';

  @override
  String get presetName => 'Ön ayar adı';

  @override
  String get movieLabel => 'Film';

  @override
  String get speakTheTitle => 'Başlığı oku';

  @override
  String get signedIn => 'Oturum açıldı';

  @override
  String get syncYourListNav => 'Listeni eşitle';

  @override
  String get sourceNavLabel => 'KAYNAK';

  @override
  String get activeSourceHint => 'geçerli';

  @override
  String clearKindHistoryTitle(String kind) {
    return '$kind geçmişi temizlensin mi?';
  }

  @override
  String clearKindHistoryBody(String noun, String kind) {
    return 'Bu, $kind geçmişindeki her $noun kaydını kaldırır. Diğer geçmişin, listen ve indirilenlerin etkilenmez.';
  }

  @override
  String get showsYouWatchWillAppearHere =>
      'İzlediğin diziler burada görünür, kaldığın yerden devam edebilesin.';

  @override
  String get mangaYouReadWillAppearHere =>
      'Okuduğun manga burada görünür, kaldığın yerden devam edebilesin.';

  @override
  String get novelsYouReadWillAppearHere =>
      'Okuduğun romanlar burada görünür, kaldığın yerden devam edebilesin.';

  @override
  String episodeWatchedPct(int number, int percent) {
    return 'Bölüm $number · % $percent izlendi';
  }

  @override
  String percentWatched(int percent) {
    return '% $percent izlendi';
  }

  @override
  String addSourceFromProvidersHint(String content) {
    return 'Sağlayıcılardan bir kaynak ekle, $content burada görünür.';
  }

  @override
  String continueDotEpisode(int episode) {
    return 'Devam et · E$episode';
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
  String get logOutQuestion => 'Çıkılsın mı?';

  @override
  String get contentShows => 'diziler';

  @override
  String get contentManga => 'manga';

  @override
  String get contentNovels => 'romanlar';

  @override
  String get historyKindWatch => 'izleme';

  @override
  String get historyKindManga => 'manga';

  @override
  String get historyKindNovel => 'roman';

  @override
  String get historyNounShow => 'dizi';

  @override
  String get historyNounMangaItem => 'manga';

  @override
  String get historyNounNovelItem => 'roman';

  @override
  String get qualityAndAudio => 'Kalite ve ses';

  @override
  String get sectionPlayer => 'Oynatıcı';

  @override
  String get sectionGestures => 'Hareketler';

  @override
  String get sectionCache => 'Önbellek';

  @override
  String get gestures => 'Hareketler';

  @override
  String get cache => 'Önbellek';

  @override
  String get social => 'Sosyal';

  @override
  String get appSection => 'Uygulama';

  @override
  String get team => 'Ekip';

  @override
  String get communityContributors => 'Topluluk Katkıcıları';

  @override
  String get accentColour => 'Vurgu rengi';

  @override
  String get display => 'Ekran';

  @override
  String get appIcon => 'Uygulama simgesi';

  @override
  String get splashStyle => 'Açılış';

  @override
  String get splashStyleBlurb => 'Uygulama açılırken ne görünür.';

  @override
  String get currentLocation => 'Geçerli konum';

  @override
  String get availableDrives => 'Kullanılabilir sürücüler';

  @override
  String get dataSection => 'Veri';

  @override
  String get modeLabel => 'Mod';

  @override
  String get tapAZoneToChangeIt => 'Değiştirmek için bir bölgeye dokun';

  @override
  String get supportTitle => 'Destek';

  @override
  String enjoyingApp(String appName) {
    return '$appName hoşuna gitti mi?';
  }

  @override
  String donateBlurb(String appName) {
    return '$appName ücretsiz ve reklamsız. Ana ekranında yerini hak ettiyse küçük bir bahşiş büyümesini sağlar — yeni özellikler, hata düzeltmeleri ve daha hızlı güncellemeler. Her yardım gerçekten işe yarıyor. Teşekkürler! ♥';
  }

  @override
  String get upiIdCopied => 'UPI kimliği kopyalandı';

  @override
  String get upiIndia => 'UPI · Hindistan';

  @override
  String get askBeforeJumpingSubtitle =>
      'Kaldığın yer dışında bir şey açmak, ilerlemeni bozmadan önce bakmayı teklif eder';

  @override
  String get autoTrackSubtitle =>
      'İzledikçe AniList, MyAnimeList ve Simkl güncellenir. Kapalıyken bir diziyi elle de izleyebilirsin';

  @override
  String get closeConfirmationAsk => 'Oynatıcıdan çıkmadan önce sor';

  @override
  String get closeConfirmationDirect => 'Hemen çık';

  @override
  String get closeConfirmationDoubleBack =>
      'Çıkmak için geri tuşuna iki kez bas';

  @override
  String get autoSkipFillerSubtitle =>
      'Sonraki bölüme geçerken filler\'ı atla (yalnızca anime)';

  @override
  String get playTrailersInHDSubtitle =>
      'Mümkün olduğunda 1080p\'ye kadar — yoksa standarta düşer. Daha fazla veri kullanır';

  @override
  String get nativeTvPlayerSubtitle =>
      'Önerilir. Yalnızca eski oynatıcıyı tercih ediyorsan kapat';

  @override
  String get softwareAudioSubtitle =>
      'Yalnızca Dolby/DTS sesi yoksa aç — bazı TV\'lerde kararsız olabilir';

  @override
  String get playerInfoOff => 'Kapalı';

  @override
  String playerInfoFieldsCount(int count) {
    return '$count alan (ⓘ düğmesi)';
  }

  @override
  String downloadingPercent(int percent) {
    return 'İndiriliyor… %$percent';
  }

  @override
  String get tapToDownloadShaders => 'İndirmek için dokun (~0.8 MB)';

  @override
  String get noOtherVideoAppsFound =>
      'Başka video uygulaması bulunamadı. MX Player, VLC, mpv, Just Player veya Next Player kur.';

  @override
  String get externalApp => 'Harici uygulama';

  @override
  String get noSubsResumeSuffix => ' ·  altyazı/kaldığı yer yok';

  @override
  String get pickWhatShowsOverVideo =>
      'Videonun üzerinde ne gösterilsin (kontrollerle birlikte görünür). YouTube\'daki \"Stats for nerds\" gibi.';

  @override
  String get styledSubtitlesLibassSubtitlePlayback =>
      'Gerçek .ass biçimlendirme — yazı tipleri, konumlar, karaoke, işaretler. Anime için en iyisi. Sonraki bölümden itibaren geçerlidir.';

  @override
  String get subtitleStyleSubtitle =>
      'Yazı tipi, renk, kenar çizgisi, saydamlık, boyut, konum — canlı önizlemeyle';

  @override
  String get keySavedOnlineSearchEnabled =>
      'Anahtar kaydedildi — çevrimiçi arama açık';

  @override
  String get incognitoModeBlurb =>
      'Açıkken aramalar, izleme geçmişi, izleyici kaydı ve Discord durumu duraklar — kapatana kadar hiçbir şey kaydedilmez.';

  @override
  String get enableNsfwSourcesBody =>
      'Bu, 18+ olarak işaretli kaynakları kaynak listesinde ve değiştiricide gösterir. Yetişkin içerik istiyorsan yalnızca o zaman aç.';

  @override
  String get showNsfwAniyomiSourcesBody =>
      'Bu, 18+ olarak işaretli Aniyomi uzantılarını kaynak listesinde ve değiştiricide gösterir. Yetişkin içerik istiyorsan yalnızca o zaman aç.';

  @override
  String get sourcesMarked18Hidden =>
      '18+ olarak işaretli kaynaklar, bu açık değilse kaynak listesinde ve değiştiricide gizli kalır.';

  @override
  String get syncProgressAsYouWatch => 'İzledikçe ilerlemeyi eşitle';

  @override
  String get connectionsBlurb =>
      'İzleme ilerlemesini ve liste durumunu hesaplarına eşitle. Anime üçüne de, filmler ve diziler yalnızca Simkl\'a eşitlenir.';

  @override
  String get connectDiscord => 'Discord\'a bağlan';

  @override
  String get signInSoYourStatusCanShow =>
      'Durumun profilinde görünebilsin diye oturum aç';

  @override
  String get disconnectDiscordBody =>
      'Rich Presence durur ve belirtecin bu cihazdan kaldırılır. Discord hesabın değişmez — istediğin zaman yeniden bağlanabilirsin.';

  @override
  String get discordPresenceBlurb =>
      'Uygulama açıkken Discord profilinde \"X izleniyor • Bölüm N\" (ve ne gözdüğünü) gösterir. Discord oturumunu kullanır, yalnızca bu cihazda saklanır. İstediğin zaman kapat.';

  @override
  String get github => 'GitHub';

  @override
  String get telegram => 'Telegram';

  @override
  String get accentColourBlurb =>
      'Düğmelerde, etiketlerde, ilerlemede ve seçili öğelerde kullanılan vurgu rengi.';

  @override
  String get appIconBlurb =>
      'Ana ekranındaki simge. Simgeyi değiştirince Hutatsu kapanır — Android başlatıcı girdisini değiştirmeli.';

  @override
  String useTheIcon(String label) {
    return '$label simgesi kullanılsın mı?';
  }

  @override
  String get useTheIconBody =>
      'Android yeni simgeyi uygulayabilsin diye Hutatsu kapanacak. Sonra ana ekranından yeniden aç.\n\nHutatsu bir klasörde ya da uygulama çubuğundaysa yeniden eklemen gerekebilir.';

  @override
  String get animRise => 'Yüksel';

  @override
  String get animRiseDesc => 'Yukarı kalkar ve belirir';

  @override
  String get animFade => 'Belir';

  @override
  String get animFadeDesc => 'Hareketsizce belirir';

  @override
  String get animZoom => 'Yakınlaş';

  @override
  String get animZoomDesc => 'Belirirken büyür';

  @override
  String get usedInVerticalMode =>
      'Bölümün tek bir sürekli şerit olduğu dikey modda kullanılır.';

  @override
  String get usedWhenPagesTurn =>
      'Sayfalar sağa sola dönerken kullanılır. Sağdan sola modda iki sayfalama bölgesi yer değiştirir.';

  @override
  String get openPullRequestOnGitHub =>
      'GitHub\'da bir pull request aç, adın burada otomatik görünür.';

  @override
  String get onThisDevice => 'Bu cihazda';

  @override
  String get newDownloadsSaveHere =>
      'Yeni indirmeler buraya kaydedilir. Zaten tamamlanmış indirmeler yerinde kalır.';

  @override
  String get torrentsOffWifiBlurb =>
      'Kapalı = torrentler yalnızca Wi-Fi\'de çalışır (mobil veriden tasarruf). Torrent yayınlamak çok veri harcar.';

  @override
  String get everyControlIsOnABar => 'Her kontrol bir çubukta.';

  @override
  String get nothingHereMoveControl =>
      'Burada hiçbir şey yok — bir kontrolü Taşı ile buraya getir.';

  @override
  String get playerControlsHelp =>
      'Bir çubuk içinde sıralamak için sürükle. Bir kontrolü başka yere göndermek için Taşı\'yı kullan. Gizlenen kontroller oynatıcı içindeki ⋮ Daha fazla menüsünde hâlâ bulunur.\n\nGeri, Kilitle ve Ayarlar üst çubukta sabittir ve dizi başlığı da o satırı paylaşır — oraya ne çok koyarsan başlığa o kadar az yer kalır.';

  @override
  String topBarFull(String label) {
    return '$label (dolu)';
  }

  @override
  String get apiKeyLabel => 'API anahtarı';

  @override
  String secondsShort(int count) {
    return '${count}sn';
  }

  @override
  String get gotIt => 'Anladım';

  @override
  String signInToAction(String action) {
    return '$action için oturum aç';
  }

  @override
  String get cloudBackupFailed =>
      'Bulut yedeği başarısız. Çevrimiçi olduğunu denetle — hâlâ başarısızsa bulut yedeği deposu henüz kurulmamış olabilir.';

  @override
  String restoreFailed(String error) {
    return 'Geri yükleme başarısız: $error';
  }

  @override
  String get noBackupFilesOnDevice =>
      'Bu cihazda yedek dosyası bulunamadı. Önce bir tane kaydet ya da \"Buluttan geri yükle\"\'yi kullan.';

  @override
  String get backupScreenBlurb =>
      'Kaynaklarını, listeni ve ayarlarını kaydet — cihazındaki bir dosyaya ya da Hutatsu hesabına. Geri yükleme yalnızca geri ekler; elinde olanları asla silmez.';

  @override
  String get includeInTheBackup => 'Yedeğe dahil et';

  @override
  String get sourcesAndRepos => 'Kaynaklar ve depolar';

  @override
  String get installedSourcesAndRepoLinks =>
      'Kurulu kaynaklar ve depo bağlantıları';

  @override
  String get libraryBundle => 'Kitaplık';

  @override
  String get myListAndContinueWatching => 'My List ve İzlemeye Devam Et';

  @override
  String get appSettingsBundle => 'Uygulama ayarları';

  @override
  String get notificationsBundle => 'Notifications';

  @override
  String get subscribedShowsAndNotifications =>
      'Subscribed shows and your notifications list';

  @override
  String get playerSubtitlesQualityPreferences =>
      'Oynatıcı, altyazılar, kalite ve tercihler';

  @override
  String lastCloudBackup(String when) {
    return 'Son bulut yedeği: $when';
  }

  @override
  String get never => 'hiç';

  @override
  String restoredColon(String names) {
    return 'Geri yüklendi: $names.';
  }

  @override
  String couldnTReinstall(String failures) {
    return 'Yeniden kurulamadı:\n$failures';
  }

  @override
  String onLatestVersion(String versionSuffix) {
    return 'En son sürümdesin$versionSuffix.';
  }

  @override
  String get joinBetaUpdatesBody =>
      'Sürüm öncesi derlemeleri erkenden alırsın. Kararsız olabilirler — biri takılırsa bunu kapat, bir sonraki güncellemede kararlı sürüme dönersin. İstediğin zaman ayrılabilirsin.';

  @override
  String get betaUpdateAvailable => 'Beta güncellemesi var';

  @override
  String get updateAvailable => 'Güncelleme var';

  @override
  String get startingInstaller => 'Kurulum sihirbazı başlatılıyor…';

  @override
  String get couldnTOpenInstaller =>
      'Kurulum sihirbazı açılamadı. Sistem ayarlarında Hutatsu için \"Bilinmeyen uygulamaları yükle\"yi etkinleştir, sonra tekrar dene.';

  @override
  String get downloadFailedCheckConnection =>
      'İndirme başarısız — bağlantını denetle ve tekrar dene.';

  @override
  String get libraryIsntSavedReconnect =>
      'Kitaplığın henüz buluta kaydedilmedi, bu yüzden çıkınca bu cihazdan silinecek. Önce yedeklemek için yeniden bağlanılsın mı?';

  @override
  String sessionExpiredEnterPassword(String account) {
    return 'Oturumun sona erdi. $account hesabına yeniden bağlanıp kitaplığını eşitlemek için şifreni gir.';
  }

  @override
  String get yourAccount => 'hesabına';

  @override
  String get reconnecting => 'Yeniden bağlanılıyor…';

  @override
  String get wrongPassword => 'Yanlış şifre';

  @override
  String trackersSynced(String list) {
    return 'İzleyiciler eşitlendi: $list';
  }

  @override
  String signInOnDevice(String device) {
    return '$device üzerinde oturum açılsın mı?';
  }

  @override
  String get thisTV => 'bu TV';

  @override
  String get announcements => 'Duyurular';

  @override
  String get subscribedShows => 'Takip edilen diziler';

  @override
  String get noNotificationsYet =>
      'Henüz bildirim yok.\nYeni bir bölüm çıktığında uyarı almak için bir dizideki zili aç.';

  @override
  String get hostBadge => 'EV SAHİBİ';

  @override
  String controlGivenTo(String name) {
    return 'Kontrol $name kişisine verildi';
  }

  @override
  String get youReTheHost => 'Ev sahibisin';

  @override
  String couldnTCreateParty(String error) {
    return 'Parti oluşturulamadı: $error';
  }

  @override
  String get series => 'Diziler';

  @override
  String get movie => 'Film';

  @override
  String epWithTime(String episode, String time) {
    return 'B $episode · $time';
  }

  @override
  String chooseChapterSemantic(String title, String subtitle) {
    return '$title, $subtitle. Bölüm seç';
  }

  @override
  String chapterProgress(int current, int total) {
    return 'Bölüm $current / $total';
  }

  @override
  String chapterNumber(int number) {
    return 'Bölüm $number';
  }

  @override
  String activeSourceColon(String name) {
    return 'Etkin kaynak: $name';
  }

  @override
  String settingsSemantic(String name) {
    return '$name, ayarlar';
  }

  @override
  String get enterTheCodeShownOnTV => 'TV\'nde gösterilen kodu gir.';

  @override
  String get codeNotFoundExpired =>
      'Bu kod bulunamadı — süresi dolmuş olabilir.';

  @override
  String get alsoSendTrackers =>
      'İzleyicilerini de gönder (AniList, MyAnimeList, Simkl)';

  @override
  String get scrollRowsOrSearch =>
      'Ana sayfadaki satırları kaydır ya da alttaki Ara\'ya dokun.';

  @override
  String get openTitleAndPlay =>
      'Bir dizi aç ve Oynat\'a dokun. Dizilerde önce bir bölüm seç.';

  @override
  String get switchSourceAtTop =>
      'Üstteki kaynak adına dokun ve başka bir kaynağa geç.';

  @override
  String get tapDownloadForOffline =>
      'Bir dizide İndir\'e dokun — sonra İndirilenler\'den izle.';

  @override
  String get faqSourceNotWorkingQ => 'Bir kaynak çalışmıyor mu?';

  @override
  String get faqSourceNotWorkingA =>
      'Kaynaklar gelip gider. Üstten kaynağı değiştir ya da Ayarlar → Kaynak durumu\'na bak.';

  @override
  String get faqSubOrDubQ => 'Altyazılı mı, dublaj mı?';

  @override
  String get faqSubOrDubA =>
      'Anime başlıklarındaki Altyazı / Dublaj düğmesini kullan.';

  @override
  String get faqDownloadsQ => 'İndirilenlerim nerede?';

  @override
  String get faqDownloadsA =>
      'Ayarlar → İndirilenler — istediğin zaman çevrimdışı izle.';

  @override
  String get resetPasswordBody =>
      'Hesabının e-postasını gir, yeni bir şifre belirlemek için bağlantı gönderelim.';

  @override
  String get couldnTSignIn => 'Oturum açılamadı';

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
    return '$count kurulu';
  }

  @override
  String installedName(String name) {
    return '$name kuruldu';
  }

  @override
  String uninstalledName(String name) {
    return '$name kaldırıldı';
  }

  @override
  String removedName(String name) {
    return '$name çıkarıldı';
  }

  @override
  String updatedName(String name) {
    return '$name güncellendi';
  }

  @override
  String installFailed(String error) {
    return 'Kurulum başarısız: $error';
  }

  @override
  String uninstallFailed(String error) {
    return 'Kaldırma başarısız: $error';
  }

  @override
  String removeFailed(String error) {
    return 'Çıkarma başarısız: $error';
  }

  @override
  String updateFailed(String error) {
    return 'Güncelleme başarısız: $error';
  }

  @override
  String checkFailed(String error) {
    return 'Denetim başarısız: $error';
  }

  @override
  String failedToAddRepo(String error) {
    return 'Depo eklenemedi: $error';
  }

  @override
  String uninstallNameQuestion(String name) {
    return '$name kaldırılsın mı?';
  }

  @override
  String removeNameQuestion(String name) {
    return '$name çıkarılsın mı?';
  }

  @override
  String updateNameToVersion(String name, String version) {
    return '$name, v$version sürümüne güncelle';
  }

  @override
  String updateArrowVersion(String version) {
    return 'Güncelle → v$version';
  }

  @override
  String get repoBaseUrl => 'Depo temel URL\'si';

  @override
  String get repoBaseUrlHint => 'https://.../repo';

  @override
  String get pluginIndexUrl => 'Eklenti dizini URL\'si';

  @override
  String get pluginIndexUrlHint => 'https://.../plugins.min.json';

  @override
  String get manifestUrl => 'Manifest URL\'si';

  @override
  String get manifestUrlHint => 'https://.../index.json';

  @override
  String get repoUrl => 'Depo URL\'si';

  @override
  String get repoUrlHint => 'https://.../repo.json';

  @override
  String get repoUrlOrShortcodeHint => 'Repository URL or shortcode';

  @override
  String get customNameOptional => 'Özel ad (isteğe bağlı)';

  @override
  String get leaveBlankToUseRepo => 'Depoyu kullanmak için boş bırak';

  @override
  String get alreadyInstalledSourcesStay =>
      'Bu depodan zaten kurulu olan kaynaklar kurulu kalır. ';

  @override
  String get alreadyInstalledExtensionsStay =>
      'Bu depodan zaten kurulu olan uzantılar kurulu kalır. ';

  @override
  String updateAllCount(int count) {
    return 'Tümünü güncelle ($count)';
  }

  @override
  String updatedSourcesCount(int done, String suffix) {
    return '$done kaynak güncellendi$suffix';
  }

  @override
  String get slow => 'Yavaş';

  @override
  String get noResults => 'Sonuç yok';

  @override
  String get timedOut => 'Zaman aşımı';

  @override
  String get blocked => 'Engelli';

  @override
  String get notUsable => 'Kullanılamıyor';

  @override
  String get openThisSource => 'Bu kaynağı aç';

  @override
  String nameRemovedFromSearch(String name) {
    return '$name aramadan çıkarıldı';
  }

  @override
  String connectLabel(String label) {
    return '$label bağla';
  }

  @override
  String scanToLogInWith(String label) {
    return 'Tarayıcında $label ile oturum açmak için\ntara';
  }

  @override
  String get anilist => 'AniList';

  @override
  String get myAnimeList => 'MyAnimeList';

  @override
  String get simkl => 'Simkl';

  @override
  String get code => 'KOD';

  @override
  String get signInToBackUpToCloud => 'buluta yedeklemek için';

  @override
  String get signInToRestoreFromCloud => 'buluttan geri yüklemek için';

  @override
  String get signInToUseThis => 'bunu kullanmak için';

  @override
  String get enabled => 'Açık';

  @override
  String get disabled => 'Kapalı';

  @override
  String sourcesCount(int count) {
    return '$count kaynak';
  }

  @override
  String removeRepoSemantic(String name) {
    return '$name, depoyu kaldır';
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
    return '$name, $count kaynak';
  }

  @override
  String repoRefreshSemantic(String name) {
    return '$name, yenile';
  }

  @override
  String repoUpdateAllSemantic(String name, int count) {
    return '$name, tümünü güncelle ($count)';
  }

  @override
  String repoRemoveSemantic(String name) {
    return '$name, çıkar';
  }

  @override
  String sourceUpdateSemantic(String name) {
    return '$name, güncelle';
  }

  @override
  String sourceUninstallSemantic(String name) {
    return '$name, kaldır';
  }

  @override
  String sourceInstallSemantic(String name) {
    return '$name, kur';
  }

  @override
  String sourceSettingsSemantic(String name) {
    return '$name, ayarlar';
  }

  @override
  String sourceRemoveSemantic(String name) {
    return '$name, çıkar';
  }

  @override
  String sourceEnabledSemantic(String name, String state) {
    return '$name, $state';
  }

  @override
  String titleInstalledCount(String title, int count) {
    return '$title, $count kurulu';
  }

  @override
  String titleCheckUpdatesSemantic(String title) {
    return '$title, güncellemeleri denetle';
  }

  @override
  String titleRemoveRepoSemantic(String title) {
    return '$title, depoyu kaldır';
  }

  @override
  String titleApplyUpdatesSemantic(String title, String what) {
    return '$title, $what uygula';
  }

  @override
  String get oneUpdate => '1 güncelleme';

  @override
  String nUpdates(int count) {
    return '$count güncelleme';
  }

  @override
  String percentRead(int percent) {
    return '% $percent okundu';
  }

  @override
  String get couldntLoadDownloadOptions => 'İndirme seçenekleri yüklenemedi';

  @override
  String selectedEpisodesOfTotal(int selected, int total) {
    return '$total bölümden $selected tanesi seçildi';
  }

  @override
  String episodeSemantic(int number) {
    return 'Bölüm $number';
  }

  @override
  String get textColour => 'Metin rengi';

  @override
  String get textOpacity => 'Metin saydamlığı';

  @override
  String get outlineStyle => 'Kenar çizgisi stili';

  @override
  String get ownStylingKept =>
      'Kendi biçimlendirmesi olan altyazılar, biçimlendirilmiş altyazılar açıkken onu korur';

  @override
  String get outlineColour => 'Kenar çizgisi rengi';

  @override
  String get outlineWidth => 'Kenar çizgisi kalınlığı';

  @override
  String get positionTop => 'Üst';

  @override
  String get positionBottom => 'Alt';

  @override
  String get subtitleSize => 'Boyut';

  @override
  String get colourWhite => 'Beyaz';

  @override
  String get colourYellow => 'Sarı';

  @override
  String get colourGreen => 'Yeşil';

  @override
  String get colourRed => 'Kırmızı';

  @override
  String get colourBlack => 'Siyah';

  @override
  String get tapToDownloadFont => 'İndirmek için dokun';

  @override
  String get subtitleOutlineNone => 'Yok';

  @override
  String get subtitleOutlineSoft => 'Yumuşak gölge';

  @override
  String get subtitleOutlineOutline => 'Kenar çizgisi';

  @override
  String get subtitleOutlineBold => 'Kalın kenar çizgisi';

  @override
  String get subtitleOutlineShadow => 'Düşen gölge';

  @override
  String get subtitleOutlineGlow => 'Parlama';

  @override
  String noSubtitlesFoundFor(String query) {
    return '\"$query\" için altyazı bulunamadı.';
  }

  @override
  String searchFailedWithError(String error) {
    return 'Arama başarısız: $error';
  }

  @override
  String downloadFailedWithError(String error) {
    return 'İndirme başarısız: $error';
  }

  @override
  String decreaseDelay(String label) {
    return '$label azalt';
  }

  @override
  String increaseDelay(String label) {
    return '$label artır';
  }

  @override
  String alignedDelay(String offset) {
    return 'Hizalı: $offset';
  }

  @override
  String get subtitleSyncVoiceCaptured =>
      'Ses yakalandı ✓ — altyazı görünene kadar oynat, sonra Altyazı göründü\'ye dokun. (Bu arada bu sayfayı kapatabilirsin.)';

  @override
  String get subtitleSyncTextCaptured =>
      'Altyazı yakalandı ✓ — repliği duyduğunda Ses duydum\'a dokun.';

  @override
  String get subtitleSyncHint =>
      'Otomatik eşitleme: bir repliği DUYduğunda, sonra ALTYAZISI göründüğünde dokun.';

  @override
  String get voiceHeard => 'Ses duydum';

  @override
  String get subtitleSeen => 'Altyazı göründü';

  @override
  String get contrast => 'Karşıtlık';

  @override
  String get saturation => 'Doygunluk';

  @override
  String get gamma => 'Gamma';

  @override
  String get hue => 'Ton';

  @override
  String get drm => 'DRM';

  @override
  String get sourceFallback => 'Kaynak';

  @override
  String get expandAll => 'Tümünü genişlet';

  @override
  String downloadedSummary(int count, String size) {
    return '$count indirildi · $size';
  }

  @override
  String ofTotalDownloaded(int done, int total) {
    return '$done / $total';
  }

  @override
  String episodesDownloadedOfTotal(int done, int total) {
    return '$total bölümden $done tanesi indirildi';
  }

  @override
  String removeAllEpisodesOfShow(int count, String title) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bölümün',
      one: '1 bölümün',
    );
    return '$_temp0 tümünü \"$title\" için bu cihazdan kaldır?';
  }

  @override
  String get mangaChaptersYouDownloadAppearHere =>
      'İndirdiğin manga bölümleri burada görünür';

  @override
  String get parallelDownloadsSubtitle =>
      'Aynı anda kaç bölümün indirileceği. Kitap bölümleri her zaman teker teker indirilir.';

  @override
  String get connectionsPerDownloadSubtitle =>
      'Bir bölümün kullandığı segment bağlantıları ve bir kitap bölümünde aynı anda çekilen sayfalar. Yüksek = daha hızlı, daha fazla veri birden.';

  @override
  String get savingToYourFolder => 'Klasörüne kaydediliyor…';

  @override
  String get notAvailableOfflineYet => 'Henüz çevrimdışı kullanılamıyor';

  @override
  String get downloadFileGone =>
      'That file is gone — it may have been deleted outside the app';

  @override
  String get downloadQueued => 'Kuyrukta';

  @override
  String get downloadPreparing => 'Hazırlanıyor…';

  @override
  String get downloadFinalizing => 'İşleniyor…';

  @override
  String downloadPausedProgress(int percent) {
    return 'Duraklatıldı · %$percent';
  }

  @override
  String downloadProgressPercent(int percent) {
    return '% $percent';
  }

  @override
  String downloadProgressPercentOfSize(int percent, String size) {
    return '$size boyutunun %$percent kadarı';
  }

  @override
  String get downloadCanceled => 'İptal edildi';

  @override
  String get downloadFailedStatus => 'Başarısız';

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
  String get mangaDownloads => 'Manga indirmeleri';

  @override
  String get novelDownloads => 'Roman indirmeleri';

  @override
  String get downloadingSection => 'İndiriliyor';

  @override
  String stopAllCount(int count) {
    return 'Tümünü durdur ($count)';
  }

  @override
  String clearFailedCount(int count) {
    return 'Başarısızları temizle ($count)';
  }

  @override
  String stopDownloadingBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Kuyruktaki $count bölümü',
      one: 'Kuyruktaki 1 bölümü',
    );
    return '$_temp0 iptal et. Zaten indirilmiş bölümler korunur.';
  }

  @override
  String clearedFailedCount(int count) {
    return '$count başarısız temizlendi';
  }

  @override
  String chapterPagesProgress(int done, int total) {
    return '$done/$total sayfa';
  }

  @override
  String showTitleQueued(String title) {
    return '$title · Kuyrukta';
  }

  @override
  String showTitleDownloading(String title) {
    return '$title · İndiriliyor…';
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
      other: '$count bölümün',
      one: '1 bölümün',
    );
    return '$_temp0 tümünü \"$title\" için bu cihazdan kaldır?';
  }

  @override
  String chaptersWithSize(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bölüm',
      one: '1 bölüm',
    );
    return '$_temp0 · $size';
  }

  @override
  String get deleteAllEpisodesTooltip => 'Tüm bölümleri sil';

  @override
  String get deleteAllChaptersTooltip => 'Tüm bölümleri sil';

  @override
  String get cancelDownloadTooltip => 'İptal';

  @override
  String get removeDownloadTooltip => 'Çıkar';

  @override
  String get positionLabel => 'Konum';

  @override
  String get relativeTomorrow => 'Yarın';

  @override
  String get scheduleSlotMorning => 'SABAH';

  @override
  String get scheduleSlotAfternoon => 'ÖĞLEDEN SONRA';

  @override
  String get scheduleSlotEvening => 'AKŞAM';

  @override
  String get scheduleSlotLateNight => 'GECE';

  @override
  String get nothingAiringOnThisDay => 'Bu gün gösterim yok.';

  @override
  String get nothingReleasingOnThisDay => 'Bu gün yayın yok.';

  @override
  String get noneOfFollowedAirOnThisDay =>
      'Takip ettiğin hiçbir anime bu gün gösterimde değil.';

  @override
  String get scheduleAired => 'Yayınlandı';

  @override
  String get scheduleLive => '● CANLI';

  @override
  String get scheduleSoon => 'Yakında';

  @override
  String scheduleInHours(int hours) {
    return '$hours saat içinde';
  }

  @override
  String scheduleInDays(int days) {
    return '$days gün içinde';
  }

  @override
  String scheduleCountDot(int count, String noun) {
    return '· $count $noun';
  }

  @override
  String get scheduleNounAiring => 'gösterimde';

  @override
  String get scheduleNounReleasing => 'yayında';

  @override
  String seriesWithDate(String date) {
    return 'Diziler · $date';
  }

  @override
  String movieWithDate(String date) {
    return 'Film · $date';
  }

  @override
  String todayWithDate(String date) {
    return 'Bugün, $date';
  }

  @override
  String extensionCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count eklenti',
      one: '1 eklenti',
    );
    return '$_temp0';
  }

  @override
  String get pasteRepoBaseUrlMihon =>
      'Deponun temel URL\'sini yapıştır — uygulama dizin dosyasını kendisi bulur. Doğrudan index.pb ya da index.json bağlantısı da olur.';

  @override
  String get pasteRepoBaseUrlTsundoku =>
      'Deponun temel URL\'sini yapıştırın — uygulama dizin dosyasını kendisi bulur. index.pb veya index.json bağlantısı da çalışır.';

  @override
  String get pasteRepoBaseUrlIReader =>
      'Deponun temel URL\'sini yapıştırın — uygulama index.min.json dosyasını kendisi bulur. index.min.json dosyasına doğrudan bağlantı da çalışır.';

  @override
  String get pasteRepoBaseUrlAniyomi =>
      'Deponun temel URL\'sini yapıştır — uygulama \"/index.min.json\" dosyasını otomatik olarak ekler.';

  @override
  String get pasteRepoBaseUrlAniyomiTv =>
      'Depo temel URL\'sini yapıştır — uygulama \"/index.min.json\" dosyasını otomatik olarak ekler.';

  @override
  String get pasteRepoIndexJsonUrl =>
      'Deponun index.json URL\'sini yapıştır — depodaki her kaynağı listeleyen JSON dosyası, tek bir sağlayıcı .js URL\'si değil.';

  @override
  String get pasteRepoIndexJsonUrlShort =>
      'Deponun index.json URL\'sini yapıştır.';

  @override
  String get pasteCloudStreamRepoUrlFull =>
      'Bir CloudStream depo URL\'si yapıştır — uygulama listelediği her kaynağı yükler.';

  @override
  String get youCanAddRepoBackLater => 'Depoyu sonra yeniden ekleyebilirsin.';

  @override
  String get failedToLoad => 'Yüklenemedi';

  @override
  String failedToLoadError(String error) {
    return 'Yüklenemedi: $error';
  }

  @override
  String get noSourceLoaded =>
      'Kaynak yüklenmedi — eklenti uyumsuz olabilir ya da indirme başarısız olmuş olabilir.';

  @override
  String get repoAdded => 'Depo eklendi.';

  @override
  String repoAddedWithSources(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'kaynak',
      one: 'kaynak',
    );
    return 'Depo eklendi — $count $_temp0';
  }

  @override
  String repoAddedWithSourcesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'kaynak',
      one: 'kaynak',
    );
    return 'Depo eklendi — $count $_temp0 kullanılabilir. İstediklerini kur.';
  }

  @override
  String get upToDate => 'Güncel';

  @override
  String updatedNSources(int count) {
    return '$count kaynak güncellendi';
  }

  @override
  String get enterManifestUrl => 'Bir manifest URL\'si gir.';

  @override
  String get approve => 'Onayla';

  @override
  String get changePhoto => 'Fotoğrafı değiştir';

  @override
  String get typingIsAPain => 'Yazmak zor mu?';

  @override
  String get dontHaveAnAccount => 'Hesabın yok mu?';

  @override
  String get signUp => 'Kayıt ol';

  @override
  String get resetLinkSent =>
      'Sıfırlama bağlantısı gönderildi — e-postana (ve spam) bak.';

  @override
  String get codeExpired => 'Kodun süresi doldu';

  @override
  String get somethingWentWrong => 'Bir şeyler ters gitti';

  @override
  String get pairingCodeTimedOut => 'Eşleme kodunun süresi doldu. Yenisini al.';

  @override
  String get couldntStartPairing =>
      'Eşleme başlatılamadı — bağlantını denetle.';

  @override
  String get approvalFailed => 'Onay başarısız. Tekrar dene.';

  @override
  String get pickAtLeastOneTracker => 'En az bir bağlı izleyici seç.';

  @override
  String get sendFailedTryAgain => 'Gönderme başarısız. Tekrar dene.';

  @override
  String get signUpFailed => 'Kayıt başarısız';

  @override
  String get invalidEmailOrPassword => 'Geçersiz e-posta veya şifre';

  @override
  String get authenticationFailed => 'Kimlik doğrulama başarısız';

  @override
  String get couldNotReconnect => 'Yeniden bağlanılamadı';

  @override
  String get couldntUpdatePhoto => 'Fotoğraf güncellenemedi';

  @override
  String welcomeToApp(String appName) {
    return '$appName uygulamasına hoş geldin';
  }

  @override
  String onboardingTvSubtitle(String appName) {
    return '$appName yerleşik kaynaklarla gelir, içerik hemen hazırdır. İstediğin zaman Ayarlar → Sağlayıcılar\'dan daha fazla depo ekleyebilirsin.';
  }

  @override
  String get onboardingBuiltInReady =>
      'Yerleşik kaynaklar izlemeye, okumaya ve dinlemeye hazır';

  @override
  String get onboardingAddMoreAnytime => 'İstediğin zaman daha fazla depo ekle';

  @override
  String get onboardingManageProviders =>
      'Kaynakları istediğin zaman Ayarlar → Sağlayıcılar\'dan yönet';

  @override
  String get providersWaitingInSettings =>
      'Şimdi bir kaynak ekle ya da önce biraz gez — Sağlayıcılar her zaman Ayarlar\'da seni bekliyor.';

  @override
  String get bufferSizeLow => 'Düşük (32 MB) — düşük RAM / TV';

  @override
  String get bufferSizeDefault => 'Varsayılan (128 MB)';

  @override
  String get bufferSizeHigh => 'Yüksek (512 MB) — daha akıcı';

  @override
  String get bufferLengthLow => 'Düşük (15sn) — düşük RAM / TV';

  @override
  String get bufferLengthDefault => 'Varsayılan (60sn)';

  @override
  String get bufferLengthHigh => 'Yüksek (120sn) — daha akıcı';

  @override
  String get bufferLengthMax => 'En fazla (300sn) — en uzun';

  @override
  String nUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count güncelleme var',
      one: '1 güncelleme var',
    );
    return '$_temp0';
  }

  @override
  String languageCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dil',
      one: '1 dil',
    );
    return '$_temp0';
  }

  @override
  String noExtensionsMatchQuery(String query) {
    return '\"$query\" ile eşleşen eklenti yok.';
  }

  @override
  String noCloudStreamReposAddedYetTap(String add) {
    return 'Henüz CloudStream deposu eklenmedi.\nDepo eklemek için $add öğesine dokun.';
  }

  @override
  String noCloudStreamReposAddedYetPress(String add) {
    return 'Henüz CloudStream deposu eklenmedi.\nDepo eklemek için $add öğesine bas.';
  }

  @override
  String noProvidersMatchQuery(String query) {
    return '\"$query\" ile eşleşen sağlayıcı yok.';
  }

  @override
  String noInstalledProvidersMatchQuery(String query) {
    return '\"$query\" ile eşleşen kurulu sağlayıcı yok.';
  }

  @override
  String noReposAddedYetTap(String add) {
    return 'Henüz depo eklenmedi.\nDepo eklemek için $add öğesine dokun.';
  }

  @override
  String noReposAddedYetPress(String add) {
    return 'Henüz depo eklenmedi.\nDepo eklemek için $add öğesine bas.';
  }

  @override
  String get showingEveryInstalledProvider =>
      'Kurulu tüm sağlayıcılar gösteriliyor';

  @override
  String get showingMangaNovelProviders =>
      'Manga ve roman sağlayıcıları gösteriliyor';

  @override
  String get mangaNovelOnly => 'Yalnızca Manga ve Roman';

  @override
  String get showAllProviders => 'Tümünü göster';

  @override
  String get noMangaNovelProvidersInstalled =>
      'Kurulu manga/roman sağlayıcısı yok.';

  @override
  String alreadyInstalledSourcesFromRepoStay(String name) {
    return '\"$name\" deposundan zaten kurulu olan kaynaklar kurulu kalır. ';
  }

  @override
  String get pluginIndexPasteHelp =>
      'Bir eklenti dizininin URL\'sini yapıştır — eklenti girdilerinden oluşan bir JSON dizisi (id, name, site, lang, version, url, iconUrl).';

  @override
  String get loadingTrailer => 'Fragman yükleniyor…';

  @override
  String get trailerUnavailable => 'Fragman kullanılamıyor';

  @override
  String get decoderHardwareRecommended => 'Donanım+ (önerilir)';

  @override
  String get decoderHardwareFaster => 'Donanım (daha hızlı)';

  @override
  String get decoderSoftwareCompatible => 'Yazılım (en uyumlu)';

  @override
  String get decoderAuto => 'Otomatik';

  @override
  String get rendererAutoRecommended => 'Otomatik (önerilir)';

  @override
  String get rendererGpuStandard => 'GPU — standart işleyici';

  @override
  String get rendererGpuNextExperimental => 'GPU Next — Vulkan, deneysel';

  @override
  String get rendererMediacodecEmbed =>
      'MediaCodec Embed — siyah videoyu düzeltir';

  @override
  String get shaderStyleSharpenClean => 'Keskinleştir — temiz 1080p kaynaklar';

  @override
  String get shaderStyleDeblurSoft =>
      'Bulanıklığı gider — bulanık / yumuşak kaynaklar';

  @override
  String get shaderStyleDenoiseGrainy =>
      'Gürültüyü azalt — grenli / sıkıştırılmış';

  @override
  String get shaderTierMidLight => 'Orta düzey GPU — hafif, akıcı';

  @override
  String get shaderTierHighHeavy => 'Üst düzey GPU — ağır, en keskin';

  @override
  String get closeConfirmDoubleBackLabel =>
      'Çift geri — çıkmak için geri tuşuna iki kez bas';

  @override
  String get closeConfirmAskLabel => 'Kapatma onayı — çıkmadan önce sor';

  @override
  String get closeConfirmExitImmediatelyLabel => 'Doğrudan kapat — hemen çık';

  @override
  String get zMode => 'Z Mode';

  @override
  String get zModeSubtitle =>
      'AniList ve TMDB\'de göz at, kendi kaynaklarından oynat';

  @override
  String get metadata => 'Meta veri';

  @override
  String get metadataSubtitle => 'Kapaklar, başlıklar ve açıklamalar';

  @override
  String get animeMetadata => 'Anime meta verisi';

  @override
  String get animeMetadataSubtitle => 'Anime ve manga bilgisi nereden geliyor';

  @override
  String get videoMetadata => 'Film ve TV meta verisi';

  @override
  String get videoMetadataSubtitle => 'Film ve dizi bilgisi nereden geliyor';

  @override
  String get malLoginForLists =>
      'Listelerini eşitlemek için İzleyiciler\'den MyAnimeList\'e giriş yap';

  @override
  String get zModeExperimental => 'Deneysel';

  @override
  String get modeAnime => 'Anime';

  @override
  String get modeMovieTv => 'Film/TV';

  @override
  String sourceLabel(String name) {
    return 'Kaynak: $name';
  }

  @override
  String get wrongTitle => 'Yanlış başlık mı?';

  @override
  String get noSourceHasThisYet => 'Bunu henüz hiçbir kaynak sağlamıyor';

  @override
  String get checkedTopSources =>
      'En çok kullandığın kaynaklar denetlendi — hiçbirinde yoktu';

  @override
  String get pickTheRightTitle => 'Doğru başlığı seç';

  @override
  String get searchThisSource => 'Bu kaynakta ara';

  @override
  String matchSaved(String name) {
    return 'Kaydedildi. Artık $name ile eşleşiyor.';
  }

  @override
  String get chooseSource => 'Bir kaynak seç';

  @override
  String get whichOneIsIt => 'Hangisi?';

  @override
  String searchingSourceShort(String name) {
    return '$name aranıyor';
  }

  @override
  String matchResultCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sonuç',
      one: '1 sonuç',
    );
    return '$_temp0';
  }

  @override
  String nothingOnSource(String name) {
    return '$name üzerinde hiçbir şey yok';
  }

  @override
  String get sourceMayNotCarryIt =>
      'Bu kaynak taşıyor olmayabilir. Başka bir kaynak dene.';

  @override
  String get currentMatchBadge => 'GEÇERLİ';

  @override
  String get scheduleAndLists => 'Yayın akışı ve listeler';

  @override
  String get scheduleHubDesc => 'Gün gün ne gösterimde';

  @override
  String get trackerCoversVideo => 'Filmler ve diziler';

  @override
  String get listKindManga => 'Manga';

  @override
  String get listKindNovel => 'Roman';

  @override
  String get listKindAnimeDesc => 'İzleniyor, tamamlandı, planlanıyor';

  @override
  String get listKindMangaDesc => 'Okunuyor, tamamlandı, planlanıyor';

  @override
  String get listKindNovelDesc => 'Bu hesaptaki hafif romanlar';

  @override
  String get sortPopularity => 'Popüler';

  @override
  String get sortScore => 'En yüksek puanlı';

  @override
  String get sortTrending => 'Trend';

  @override
  String get sortNewest => 'En yeni';

  @override
  String get sortTitle => 'A-Z';

  @override
  String filtersNeedProvider(String provider) {
    return 'Filtreler $provider gerektirir. Ayarlar\'dan değiştir.';
  }

  @override
  String get format => 'Biçim';

  @override
  String get minimumScore => 'En düşük puan';

  @override
  String get searchAnime => 'Anime ara';

  @override
  String get searchMoviesTv => 'Film ve TV ara';

  @override
  String get searchManga => 'Manga ara';

  @override
  String get searchNovels => 'Roman ara';

  @override
  String get adultCatalogue => 'Katalogda yetişkin başlıklar';

  @override
  String get adultCatalogueSubtitle =>
      'AniList, MyAnimeList ve TMDB\'nin 18+ sonuçlarını döndürmesine izin ver';

  @override
  String get enableAdultCatalogue => 'Yetişkin başlıklar gösterilsin mi?';

  @override
  String get enableAdultCatalogueBody =>
      'Arama ve göz atma, meta veri sağlayıcından 18+ başlıklar döndürebilir. Simkl\'da böyle bir ayar yoktur ve etkilenmez.';

  @override
  String get adultOnly => 'Yetişkin';

  @override
  String get yourSavedAnimeList => 'Kaydettiğin anime listesi';

  @override
  String get yourSavedMangaList => 'Kaydettiğin manga listesi';

  @override
  String get yourSavedNovelList => 'Kaydettiğin roman listesi';

  @override
  String get epub => 'EPUB';

  @override
  String get exportAsEpub => 'EPUB olarak dışa aktar';

  @override
  String chaptersDownloadedCount(int done, int total) {
    return '$total bölümden $done tanesi indirildi';
  }

  @override
  String get noChaptersDownloadedToExport =>
      'Henüz indirilmiş bölüm yok — önce birkaç tane indir.';

  @override
  String get allChapters => 'Tüm bölümler';

  @override
  String get startChapter => 'Başlangıç';

  @override
  String get endChapter => 'Bitiş';

  @override
  String get includeChapterNumber => 'Bölüm numarasını dahil et';

  @override
  String get includeChapterNumberSubtitle =>
      'Yalnızca \"Başlık\" yerine \"Bölüm 5: Başlık\"';

  @override
  String get fileNameLabel => 'Dosya adı';

  @override
  String get folderLabel => 'Klasör';

  @override
  String exportingChapterProgress(int done, int total) {
    return 'Bölüm $total / $done';
  }

  @override
  String exportedToFolder(String folder) {
    return '$folder klasörüne aktarıldı';
  }

  @override
  String get epubExportFailed => 'EPUB kaydedilemedi';

  @override
  String get export => 'Dışa aktar';

  @override
  String get keepDownloadsPrivate => 'İndirilenleri gizli tut';

  @override
  String get keepDownloadsPrivateSubtitle =>
      'Yeni video indirmeleri İndirilenler klasörü yerine Hutatsu içinde kalır. Hutatsu\'yu kaldırdığında silinirler. Kitap bölümleri ve dışa aktarmalar etkilenmez.';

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
  String get danmakuComments => 'Danmaku yorumları';

  @override
  String get danmakuCommentsSubtitle =>
      'Videonun üzerinde kayan yorumlar. Varsayılan olarak kapalı; Çocuk profillerinde veya gizli modda asla gösterilmez.';

  @override
  String get danmakuCommentsUnavailableSubtitle =>
      'Çocuk profillerinde, gizli modda veya profiliniz yüklenmeden önce kullanılamaz.';

  @override
  String get danmakuNoSourceSubtitle =>
      'Henüz bir yorum kaynağı yok, bu yüzden danmaku açılamıyor.';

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
  String get bufferSectionPrefetch => 'Ön getirme ve ön önbellekleme';

  @override
  String get cacheNextEpisodeEarly => 'Cache next episode early';

  @override
  String get cacheNextEpisodeEarlyDescription =>
      'Get the next episode ready near the end of this one so it starts faster. Uses a little data.';

  @override
  String nextUpHeader(int seconds) {
    return 'SIRADAKİ · ${seconds}sn';
  }

  @override
  String nextUpEpisodePrefix(String number) {
    return 'Bölüm $number';
  }

  @override
  String get nextEpisodeCountdown => 'Sonraki Bölüm geri sayımı';

  @override
  String get showNextEpisodePopup => 'Sonraki Bölüm açılır penceresini göster';

  @override
  String get showNextEpisodePopupDescription =>
      'Show a countdown card near the end of an episode, before the next one starts. Needs autoplay next.';

  @override
  String remainingMinutesLeft(int minutes) {
    return '$minutes dk kaldı';
  }

  @override
  String remainingHoursMinutesLeft(int hours, int minutes) {
    return '$hours sa $minutes dk kaldı';
  }

  @override
  String remainingHoursLeft(int hours) {
    return '$hours sa kaldı';
  }

  @override
  String continueSeasonEpisode(int season, String episode) {
    return 'S$season B$episode';
  }

  @override
  String get watchNow => 'Watch Now';

  @override
  String get viewDetails => 'View Details';

  @override
  String get suggestedRepositories => 'Önerilen depolar';

  @override
  String get suggestedRepoAlreadyAdded => 'Eklendi';

  @override
  String get suggestedRepoContainsNsfw => '18+ içerir';

  @override
  String get suggestedRepoNsfwUnmarked => '18+ işaretli değil';

  @override
  String get suggestedKindStreaming => 'Yayın';

  @override
  String get suggestedKindManga => 'Manga';

  @override
  String get suggestedKindNovel => 'Roman';

  @override
  String get suggestedGroupIndonesia => 'Endonezce';

  @override
  String get suggestedGroupArabic => 'Arapça';

  @override
  String get suggestedGroupFrench => 'Fransızca';

  @override
  String get suggestedGroupItalian => 'İtalyanca';

  @override
  String get suggestedGroupGerman => 'Almanca';

  @override
  String get suggestedGroupUkrainian => 'Ukraynaca';

  @override
  String get suggestedGroupTurkish => 'Türkçe';

  @override
  String get suggestedGroupPortuguese => 'Portekizce';

  @override
  String get suggestedGroupSpanish => 'İspanyolca';

  @override
  String get suggestedGroupHindi => 'Hintçe';

  @override
  String get suggestedGroupBengali => 'Bengalce';

  @override
  String get suggestedGroupNordic => 'İskandinav';

  @override
  String get suggestedGroupGeneral => 'Genel';

  @override
  String get suggestedGroupSpecial => 'Özel';

  @override
  String get suggestedAddons => 'Önerilen eklentiler';

  @override
  String get suggestedStremioFunctionCatalog => 'Kataloglar';

  @override
  String get suggestedStremioFunctionStream => 'Yayınlar';

  @override
  String get suggestedStremioFunctionSubtitles => 'Altyazılar';

  @override
  String get suggestedStremioFunctionMeta => 'Meta veriler';

  @override
  String get suggestedStremioConfigurable => 'Yapılandırılabilir';

  @override
  String get suggestedStremioFreemium => 'Freemium';

  @override
  String get suggestedStremioPrivacyNote =>
      'Eklentiler isteklerinizi ve IP adresinizi görür. Yalnızca güvendiğiniz eklentileri yükleyin.';

  @override
  String get suggestedGroupVietnamese => 'Vietnamca';

  @override
  String get suggestedRepoCheckAvailability => 'Kullanılabilirliği kontrol et';

  @override
  String get suggestedRepoChecking => 'Kontrol ediliyor…';

  @override
  String get suggestedRepoAvailable => 'Kullanılabilir';

  @override
  String get suggestedRepoUnavailable => 'Kullanılamaz';

  @override
  String get suggestedRepoAvailabilityUnknown => 'Kullanılabilirlik bilinmiyor';

  @override
  String get communityExtensionsTitle => 'Topluluk uzantıları';

  @override
  String get communityExtensionsUnverifiedNotice =>
      'Doğrulanmamış: topluluk uzantıları Hutatsu tarafından denetlenmez ve asla otomatik kurulmaz. Yalnızca seçtiklerinizi tek tek indirip kurun.';

  @override
  String get communityExtensionUnverified => 'Doğrulanmamış';

  @override
  String get communityExtensionDownloadInstall => 'İndir ve kur';

  @override
  String communityExtensionConfirmTitle(String name) {
    return '$name kurulsun mu?';
  }

  @override
  String get communityExtensionConfirmBody =>
      'Bu topluluk uzantısı doğrulanmamış. Hutatsu yalnızca paket karmasını, imza tutarlılığını ve temel taramayı denetledi. Yalnızca kaynak deposuna güveniyorsanız devam edin.';

  @override
  String get communityCatalogFailed => 'Topluluk kataloğu yüklenemedi.';

  @override
  String get communityCatalogEmpty => 'Gösterilecek topluluk uzantısı yok.';

  @override
  String get communityCatalogHidden =>
      'Topluluk uzantıları bu profil için kullanılamıyor.';

  @override
  String communityQuarantinedCount(int count) {
    return '$count tanesi temel tarama sonrası karantinada';
  }

  @override
  String communityHiddenNsfwCount(int count) {
    return '$count tanesi 18+ filtresiyle gizlendi';
  }

  @override
  String get communityBlockScanPending => 'Temel tarama bekleniyor';

  @override
  String get communityBlockSignerChanged =>
      'İmza anahtarı değişti — kurulum engellendi';

  @override
  String get communityBlockSignerUnchecked =>
      'İmza tutarlılığı henüz denetlenmedi';

  @override
  String get communityBlockHashMissing =>
      'Paket karması eksik — kurulum engellendi';

  @override
  String get communityBlockInstallerUnavailable =>
      'Yükleyici henüz kullanılamıyor';

  @override
  String get communityBlockNsfw => '18+ filtresiyle gizlendi';

  @override
  String get communityScanPassed => 'Temel tarama geçti';

  @override
  String get communityHashPresent => 'Karma listelenmiş';

  @override
  String get communitySignerConsistent => 'İmza tutarlı';

  @override
  String get nuvioPlugins => 'Nuvio Eklentileri';

  @override
  String get nuvioAddRepository => 'Depo ekle';

  @override
  String get nuvioRepositoryUrl => 'Depo manifest URL\'si';

  @override
  String get nuvioPrivacyNote =>
      'Nuvio kazıyıcıları üçüncü taraf kodudur. Yalnızca açtığınızda çalışır, oynattığınız başlıkları görür ve kendi sunucularıyla iletişim kurabilir. Yalnızca güvendiğiniz kazıyıcıları etkinleştirin.';

  @override
  String get nuvioScrapersEnabled => 'Nuvio kazıyıcılarını etkinleştir';

  @override
  String get nuvioNoRepositories =>
      'Henüz depo yok. Başlamak için bir tane ekleyin.';

  @override
  String get nuvioRepositoryAdded => 'Depo eklendi';

  @override
  String get nuvioRepositoryRemoved => 'Depo kaldırıldı';

  @override
  String get nuvioRepositoryRefreshed => 'Depo yenilendi';

  @override
  String get nuvioDisabledByRepository => 'Depo tarafından devre dışı';

  @override
  String get nuvioLimited => 'Sınırlı';

  @override
  String get nuvioOwnSettingsUnsupported =>
      'Kendi ayarları henüz desteklenmiyor';

  @override
  String get nuvioRequestFailed => 'Nuvio isteği başarısız';

  @override
  String get nuvioInstallInvalidUrl =>
      'Herkese açık bir https manifest URL\'si girin.';

  @override
  String get nuvioInstallNoUsableScrapers =>
      'Bu manifest kullanılabilir scraper listelemiyor.';

  @override
  String get nuvioInstallScraperDisabled =>
      'Bu scraper deposu tarafından devre dışı bırakılmış.';

  @override
  String get nuvioInstallNotManifest =>
      'Bu URL bir Nuvio eklenti manifesti döndürmedi.';

  @override
  String get nuvioInstallNotRepositoryManifest =>
      'Bu URL bir Nuvio eklenti deposu manifesti değil.';

  @override
  String get nuvioInstallStremioManifest =>
      'Bu URL bir Nuvio eklenti deposu manifesti değil. Stremio tarzı eklenti manifestleri Stremio eklentilerine aittir.';

  @override
  String get nuvioInstallOnlyPublicHttps =>
      'Yalnızca herkese açık https URL\'leri eklenebilir.';

  @override
  String get nuvioInstallRateLimited =>
      'Sunucu istekleri sınırlıyor. Daha sonra tekrar deneyin.';

  @override
  String get nuvioInstallTimedOut => 'İstek zaman aşımına uğradı.';

  @override
  String get nuvioInstallFileTooLarge => 'Bu dosya çok büyük.';

  @override
  String nuvioInstallHttpStatus(int status) {
    return 'Sunucu HTTP $status yanıtı verdi.';
  }

  @override
  String get nuvioInstallRequestFailed => 'İstek başarısız oldu.';

  @override
  String get nuvioInstallTooManyRedirects => 'Çok fazla yönlendirme.';

  @override
  String get hayaseInstallNotIndex =>
      'Bu URL bir Hayase uzantı dizini döndürmedi.';

  @override
  String get hayaseInstallInvalidUrl =>
      'Genel bir https Hayase dizin URL\'si girin.';

  @override
  String hayaseInstallNoSupportedFiltered(int count) {
    return 'Bu dizin desteklenen uzantı listelemiyor ($count filtrelendi: yalnızca torrent uzantıları desteklenir; NZB, altyazı ve WebSeed desteklenmez).';
  }

  @override
  String get hayaseInstallNoSupported =>
      'Bu dizin desteklenen uzantı listelemiyor.';

  @override
  String get hayaseInstallRefreshKept =>
      'Bu dizin yenilenemedi; yüklü kopya korundu.';

  @override
  String get hayaseInstallRepositoryRemoved => 'Bu depo kaldırıldı.';

  @override
  String get hayaseInstallExtensionGone => 'Bu uzantı artık depoda değil.';

  @override
  String get hayaseInstallFlaggedToggleOff =>
      'Bu uzantı 18+ işaretli ve 18+ kaynak düğmesi kapalı.';

  @override
  String get hayaseInstallCodeTooLarge => 'Uzantı kodu çok büyük.';

  @override
  String get hayaseInstallNoSourceExport =>
      'Bu uzantı bir Hayase kaynağı dışa aktarmıyor.';

  @override
  String get hayaseInstallOnlyPublicHttps =>
      'Yalnızca herkese açık https URL\'leri eklenebilir.';

  @override
  String get hayaseInstallRateLimited =>
      'Sunucu istekleri sınırlıyor. Daha sonra tekrar deneyin.';

  @override
  String get hayaseInstallTimedOut => 'İstek zaman aşımına uğradı.';

  @override
  String get hayaseInstallFileTooLarge => 'Bu dosya çok büyük.';

  @override
  String hayaseInstallHttpStatus(int status) {
    return 'Sunucu HTTP $status yanıtı verdi.';
  }

  @override
  String get hayaseInstallRequestFailed => 'İstek başarısız oldu.';

  @override
  String get hayaseInstallTooManyRedirects => 'Çok fazla yönlendirme.';

  @override
  String get seanimeInstallInvalidUrl =>
      'Herkese açık bir https pazar yeri veya manifest URL\'si girin.';

  @override
  String get seanimeInstallNotMarketplace =>
      'Bu URL bir Seanime pazar yeri döndürmedi.';

  @override
  String seanimeInstallNoSupportedFiltered(int count) {
    return 'Bu pazar yeri desteklenen uzantı listelemiyor ($count filtrelendi: yalnızca çevrimiçi yayın ve manga sağlayıcıları desteklenir).';
  }

  @override
  String get seanimeInstallNoSupported =>
      'Bu pazar yeri desteklenen uzantı listelemiyor.';

  @override
  String get seanimeInstallNotManifest =>
      'Bu URL bir Seanime uzantı manifesti döndürmedi.';

  @override
  String get seanimeInstallManifestRefreshKept =>
      'Bu manifest yenilenemedi; yüklü kopya korundu.';

  @override
  String get seanimeInstallMarketplaceRefreshKept =>
      'Bu pazar yeri yenilenemedi; yüklü kopya korundu.';

  @override
  String get seanimeInstallRepositoryRemoved => 'Bu depo kaldırıldı.';

  @override
  String get seanimeInstallExtensionGone => 'Bu uzantı artık depoda değil.';

  @override
  String seanimeInstallUnsupportedLanguage(String detail) {
    return 'Desteklenmeyen uzantı dili: $detail.';
  }

  @override
  String get seanimeInstallFlaggedToggleOff =>
      'Bu uzantı 18+ işaretli ve 18+ kaynak düğmesi kapalı.';

  @override
  String get seanimeInstallManifestNotJson =>
      'Uzantı manifesti geçerli JSON değil.';

  @override
  String get seanimeInstallCodeTooLarge => 'Uzantı kodu çok büyük.';

  @override
  String seanimeInstallUnsupportedType(String detail) {
    return 'Desteklenmeyen Seanime uzantı türü: $detail. Yalnızca çevrimiçi yayın ve manga sağlayıcıları desteklenir.';
  }

  @override
  String get seanimeInstallUnsupportedTypeUnknown =>
      'Desteklenmeyen Seanime uzantı türü.';

  @override
  String get seanimeInstallManifestTypeMismatch =>
      'Uzantı manifesti türü pazar yeri kaydıyla eşleşmiyor.';

  @override
  String get seanimeInstallManifestNoId => 'Uzantı manifestinin id\'si yok.';

  @override
  String get seanimeInstallManifestIdMismatch =>
      'Uzantı manifesti id\'si pazar yeri kaydıyla eşleşmiyor.';

  @override
  String get seanimeInstallManifestNoCode => 'Uzantı manifesti kod içermiyor.';

  @override
  String get seanimeInstallCodeUrlNotPublicHttps =>
      'Uzantı kodu URLsi herkese açık bir https URLsi değil.';

  @override
  String get seanimeInstallOnlyPublicHttps =>
      'Yalnızca herkese açık https URL\'leri eklenebilir.';

  @override
  String get seanimeInstallRateLimited =>
      'Sunucu istekleri sınırlıyor. Daha sonra tekrar deneyin.';

  @override
  String get seanimeInstallTimedOut => 'İstek zaman aşımına uğradı.';

  @override
  String get seanimeInstallFileTooLarge => 'Bu dosya çok büyük.';

  @override
  String seanimeInstallHttpStatus(int status) {
    return 'Sunucu HTTP $status yanıtı verdi.';
  }

  @override
  String get seanimeInstallRequestFailed => 'İstek başarısız oldu.';

  @override
  String get seanimeInstallTooManyRedirects => 'Çok fazla yönlendirme.';

  @override
  String get shosetsuInstallInvalidUrl =>
      'Herkese açık bir https Shosetsu depo URL\'si girin.';

  @override
  String get shosetsuInstallNoUsable =>
      'Bu depo kullanılabilir Shosetsu uzantısı listelemiyor.';

  @override
  String get shosetsuInstallRefreshKept =>
      'Bu depo yenilenemedi; yüklü kopya korundu.';

  @override
  String get shosetsuInstallRepositoryRemoved => 'Bu depo kaldırıldı.';

  @override
  String get shosetsuInstallExtensionGone => 'Bu uzantı artık depoda değil.';

  @override
  String shosetsuInstallLibraryVersionUnsupported(
    String version,
    String supported,
  ) {
    return 'Bu uzantı Shosetsu kitaplığı $version gerektiriyor; bu ana makine $supported destekliyor.';
  }

  @override
  String get shosetsuInstallFlaggedToggleOff =>
      'Bu uzantı 18+ işaretli ve 18+ kaynak düğmesi kapalı.';

  @override
  String get shosetsuInstallExtensionHashMismatch =>
      'İndirilen uzantı bildirilen karmasıyla eşleşmiyor.';

  @override
  String get shosetsuInstallLibraryHashMismatch =>
      'İndirilen kitaplık bildirilen karmasıyla eşleşmiyor.';

  @override
  String get shosetsuInstallNoUsableDownloadUrl =>
      'Bu uzantının kullanılabilir indirme URL\'si yok.';

  @override
  String get shosetsuInstallNoHeader => 'Bu uzantının Shosetsu başlığı yok.';

  @override
  String get shosetsuInstallHeaderIncomplete =>
      'Uzantı başlığı id\'sini, sürümünü ve kitaplık sürümünü bildirmiyor.';

  @override
  String get shosetsuInstallHeaderIdMismatch =>
      'Uzantı başlığı id\'si dizinle eşleşmiyor.';

  @override
  String get shosetsuInstallHeaderVersionMismatch =>
      'Uzantı başlığı sürümü dizinle eşleşmiyor.';

  @override
  String get shosetsuInstallHeaderLibraryVersionMismatch =>
      'Uzantı başlığı kitaplık sürümü dizinle eşleşmiyor.';

  @override
  String shosetsuInstallMissingLibrary(String detail) {
    return 'MissingExtensionLibrary: $detail';
  }

  @override
  String get shosetsuInstallNotIndex =>
      'Bu URL bir Shosetsu depo dizini döndürmedi.';

  @override
  String get shosetsuInstallOnlyPublicHttps =>
      'Yalnızca herkese açık https URL\'leri eklenebilir.';

  @override
  String get shosetsuInstallRateLimited =>
      'Sunucu istekleri sınırlıyor. Daha sonra tekrar deneyin.';

  @override
  String get shosetsuInstallTimedOut => 'İstek zaman aşımına uğradı.';

  @override
  String get shosetsuInstallFileTooLarge => 'Bu dosya çok büyük.';

  @override
  String shosetsuInstallHttpStatus(int status) {
    return 'Sunucu HTTP $status yanıtı verdi.';
  }

  @override
  String get shosetsuInstallRequestFailed => 'İstek başarısız oldu.';

  @override
  String get shosetsuInstallTooManyRedirects => 'Çok fazla yönlendirme.';

  @override
  String nuvioScrapersCount(int count) {
    return '$count kazıyıcı';
  }

  @override
  String get stremioDirectoryTitle => 'Eklenti dizini';

  @override
  String get stremioDirectoryBrowse => 'Eklenti dizinine göz at';

  @override
  String get stremioDirectoryNote =>
      'Belgelenmiş eklentilerin aranabilir listesi. Bir eklentiye veya Denetle düğmesine dokunana kadar hiçbir şey kurulmaz veya getirilmez. Şüpheli olarak işaretlenen rozetler yalnızca addan gelir ve doğrulanmamıştır.';

  @override
  String get stremioDirectorySearchHint => 'Ad veya ana bilgisayar ara';

  @override
  String stremioDirectoryCount(int count) {
    return '$count eklenti';
  }

  @override
  String get stremioDirectoryEmpty => 'Eklenti dizini boş.';

  @override
  String get stremioDirectoryNoResults =>
      'Aramanız veya filtrenizle eşleşen eklenti yok.';

  @override
  String get stremioDirectoryLoadFailed =>
      'Eklenti dizini yüklenemedi. URL ile eklenti eklemek hâlâ çalışıyor.';

  @override
  String get stremioDirectoryChipIndonesia => 'Endonezya (addan)';

  @override
  String get stremioDirectoryChipSubtitles => 'Altyazı (addan)';

  @override
  String get stremioDirectoryBadgeRecommended => 'Önerilen';

  @override
  String get stremioDirectoryBadgeAdult => '18+';

  @override
  String get stremioDirectoryBadgeAdultSuspected => '18+ (şüpheli)';

  @override
  String get stremioDirectoryBadgeP2p => 'P2P';

  @override
  String get stremioDirectoryBadgeP2pSuspected => 'P2P (şüpheli)';

  @override
  String get stremioDirectoryBadgeConfig => 'Yapılandırma gerekli';

  @override
  String get stremioDirectoryBadgeConfigSuspected =>
      'Yapılandırma gerekli (şüpheli)';

  @override
  String get stremioDirectoryBadgeOutdated => 'Eski (addan)';

  @override
  String get stremioDirectoryCheck => 'Denetle';

  @override
  String get stremioDirectoryPlaceholderTitle => 'Yer tutucu yapılandırma';

  @override
  String get stremioDirectoryPlaceholderBody =>
      'Bu eklentinin belgelenmiş URL\'si boş bir yer tutucu yapılandırma içeriyor, bu yüzden kendi ayarlar sayfasında yapılandırana kadar çalışmayabilir. Yine de kurulsun mu?';

  @override
  String get stremioDirectoryInstallAnyway => 'Yine de kur';

  @override
  String get suggestedKindAnimeManga => 'Anime ve manga';

  @override
  String get seanimeExtensions => 'Seanime Uzantıları';

  @override
  String get seanimeAddMarketplace => 'Pazar yeri ekle';

  @override
  String get seanimeMarketplaceUrl => 'Pazar yeri veya manifest URL\'si';

  @override
  String get seanimePrivacyNote =>
      'Seanime uzantıları üçüncü taraf kodudur. Yalnızca çevrimiçi yayın ve manga sağlayıcıları desteklenir; torrent, eklenti ve özel kaynak girişleri filtrelenir. Bir uzantı yalnızca açtığınızda çalışır, aradığınız, oynattığınız veya okuduğunuz başlıkları görür ve kendi sunucularına bağlanabilir. 18+ içerik her zaman işaretlenmez. Yalnızca güvendiğiniz uzantıları etkinleştirin.';

  @override
  String get seanimeExtensionsEnabled => 'Seanime uzantılarını etkinleştir';

  @override
  String get seanimeNoRepositories =>
      'Henüz pazar yeri yok. Başlamak için bir tane ekleyin.';

  @override
  String get seanimeRepositoryAdded => 'Pazar yeri eklendi';

  @override
  String get seanimeRepositoryRemoved => 'Pazar yeri kaldırıldı';

  @override
  String get seanimeRepositoryRefreshed => 'Pazar yeri yenilendi';

  @override
  String get seanimeRequestFailed => 'Seanime isteği başarısız oldu';

  @override
  String seanimeExtensionsCount(int count) {
    return '$count uzantı';
  }

  @override
  String seanimeFilteredCount(int count) {
    return '$count desteklenmiyor (torrent/eklenti/özel kaynak)';
  }

  @override
  String seanimeHiddenNsfwCount(int count) {
    return '$count gizli (18+ düğmesi kapalı)';
  }

  @override
  String get seanimeOnlineStream => 'Çevrimiçi yayın';

  @override
  String get seanimeConfigure => 'Uzantıyı yapılandır';

  @override
  String get seanimeNeedsConfig => 'Yapılandırma gerekli';

  @override
  String get seanimeUnsupportedLanguage => 'Desteklenmeyen dil';

  @override
  String get shosetsuExtensions => 'Shosetsu Uzantıları';

  @override
  String get shosetsuAddRepository => 'Depo ekle';

  @override
  String get shosetsuRepositoryUrl => 'Depo temel URL\'si';

  @override
  String get shosetsuPrivacyNote =>
      'Shosetsu uzantıları üçüncü taraf Lua kodudur. Bir uzantı yalnızca açtığınızda çalışır, göz attığınız ve okuduğunuz romanları görür ve kendi sunucularına bağlanabilir. 18+ içerik Shosetsu depolarında işaretlenmez ve bazı uzantılarda doğrulanacak bütünlük karması yoktur. Yalnızca güvendiğiniz uzantıları etkinleştirin.';

  @override
  String get shosetsuExtensionsEnabled => 'Shosetsu uzantılarını etkinleştir';

  @override
  String get shosetsuNoRepositories =>
      'Henüz depo yok. Başlamak için bir tane ekleyin.';

  @override
  String get shosetsuRepositoryAdded => 'Depo eklendi';

  @override
  String get shosetsuRepositoryRemoved => 'Depo kaldırıldı';

  @override
  String get shosetsuRepositoryRefreshed => 'Depo yenilendi';

  @override
  String get shosetsuRequestFailed => 'Shosetsu isteği başarısız';

  @override
  String shosetsuExtensionsCount(int count) {
    return '$count uzantı';
  }

  @override
  String shosetsuHiddenNsfwCount(int count) {
    return '$count gizli (18+ anahtarı kapalı)';
  }

  @override
  String get shosetsuConfigure => 'Uzantıyı yapılandır';

  @override
  String get shosetsuNeedsConfig => 'Ayarları var';

  @override
  String shosetsuUnsupportedLibVer(String libVer) {
    return 'Shosetsu kitaplığı $libVer gerekli';
  }

  @override
  String get shosetsuStaleIndex =>
      'Kaydedilmiş dizin gösteriliyor — yenilenemedi';

  @override
  String get dexTrustTitle => 'Uzantıyı doğrula';

  @override
  String dexTrustFirstInstall(String name) {
    return '$name bu cihazda daha önce hiç doğrulanmadı. Deposu, karşılaştırılacak bir imzalayan veya karma bildirmiyor; kurulum parmak izini şimdi kaydedecek ve sonraki değişiklikler sorgulanacaktır.';
  }

  @override
  String dexTrustSignerChanged(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name artık daha önce kabul ettiğinizden farklı bir imzalayan tarafından imzalanıyor (sürüm $oldVersion → $newVersion). Yalnızca yayıncı değişikliği bekliyorsanız devam edin.';
  }

  @override
  String dexTrustSignerMissing(String name) {
    return '$name imzalayanı okunamadı, bu nedenle kabul ettiğiniz sürümle süreklilik kanıtlanamıyor.';
  }

  @override
  String dexTrustUnsignedUpdate(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name için kontrol edilecek imzalayan yok ve dosyası bu güncellemede değişti (sürüm $oldVersion → $newVersion). Kabul etmek yeni parmak izini kaydedecektir.';
  }

  @override
  String dexTrustHashChangedUpdate(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name bu güncellemede değişti (sürüm $oldVersion → $newVersion). Deposu yeni dosyayı kanıtlamıyor, kabul etmek yeni parmak izini kaydedecektir.';
  }

  @override
  String dexTrustLegacy(String name) {
    return '$name, doğrulama var olmadan önce kuruldu ve bu cihazda hiç doğrulanmadı. Burada kabul edene kadar yüklenmeyecektir.';
  }

  @override
  String dexTrustHashMismatch(String name) {
    return 'Bu cihazdaki $name dosyası artık kabul ettiğiniz parmak iziyle eşleşmiyor. Değişen dosyayı burada kabul edene kadar yüklenmeyecektir.';
  }

  @override
  String get dexTrustFullAccess =>
      'Uzantılar uygulama içinde tam erişimle çalışır. Doğrulama yalnızca sürekliliği kanıtlar, uzantının iyi olduğunu değil.';

  @override
  String get dexTrustPermissions => 'Bildirilen izinler:';

  @override
  String get dexTrustNoPermissions =>
      'Bu uzantı için bildirilen izinler okunamadı.';

  @override
  String dexTrustFileHash(String hash) {
    return 'Dosya parmak izi: $hash';
  }

  @override
  String dexTrustSigner(String hash) {
    return 'İmzalayan parmak izi: $hash';
  }

  @override
  String dexTrustRepo(String repo) {
    return 'Depo: $repo';
  }

  @override
  String get dexTrustAccept => 'Güven ve kur';

  @override
  String get dexTrustRefusedHash =>
      'Engellendi: indirilen dosya, deposunun bildirdiği parmak iziyle eşleşmiyor.';

  @override
  String get dexTrustRefusedSigner =>
      'Engellendi: bu uzantı, deposunun bildirdiği imzalayan tarafından imzalanmamış.';

  @override
  String get dexTrustRefusedDowngrade =>
      'Engellendi: bir uzantıyı eski sürüme düşürmeye izin verilmiyor.';

  @override
  String get dexTrustRefusedUnreadable =>
      'Engellendi: uzantı dosyası okunamadı veya doğrulanamadı.';

  @override
  String get dexTrustRefusedGeneric =>
      'Uzantı güven kapısı tarafından engellendi. Önceki sürüm korundu.';

  @override
  String get dexQuarantineTitle => 'Doğrulama gereken uzantılar';

  @override
  String get dexQuarantineBody =>
      'Bu uzantılar bu cihazda ancak her birini doğrulayana kadar yüklenmez.';

  @override
  String get dexQuarantineVerify => 'Doğrula';

  @override
  String get dexVerifying => 'Uzantılar doğrulanıyor…';

  @override
  String get dexTrustUpdateDeferred =>
      'Bazı uzantı güncellemeleri kurulmadan önce Kaynaklar\'da doğrulamanızı gerektirir.';

  @override
  String get dexQuarantineReasonLegacy =>
      'Doğrulama yokken kuruldu; siz kabul edene kadar yüklenmez.';

  @override
  String get dexQuarantineReasonHashMismatch =>
      'Dosya, kabul ettiğinizden beri değişti; değişikliği kabul edene kadar yüklenmez.';

  @override
  String get dexQuarantineReasonSignerChanged =>
      'Kabul ettiğinizden farklı bir imzalayan tarafından imzalandı; kabul edene kadar yüklenmez.';

  @override
  String get dexQuarantineReasonSignerMissing =>
      'İmzalayanı okunamadı, bu yüzden süreklilik kanıtlanamıyor; kabul edene kadar yüklenmez.';

  @override
  String get dexQuarantineReasonUnreadable =>
      'Bu dosya okunamadı veya doğrulanamadı, bu yüzden yüklenemez. Kaldırıp deposundan yeniden kurun.';

  @override
  String get dexQuarantineReasonCorrupt =>
      'Doğrulama kayıtları okunamadı; yeniden kabul edene kadar yüklenmez.';

  @override
  String get indexCacheStale => 'Kaydedilmiş kopya gösteriliyor — yenilenemedi';

  @override
  String get updateCheckUnknown =>
      'Güncellemeler denetlenemedi — kaydedilmiş bilgiler gösteriliyor';

  @override
  String get stremioBadgeConfigurationRequired => 'Kurulum gerekli';

  @override
  String get kotatsu => 'Kotatsu';

  @override
  String get addKotatsuRepo => 'Kotatsu deposu ekle';

  @override
  String get pasteRepoBaseUrlKotatsu =>
      'Deponun temel URL’sini yapıştırın — uygulama index.min.json dosyasını kendisi bulur. index.min.json’a doğrudan bağlantı da çalışır.';

  @override
  String get kotatsuUnsupportedRepo =>
      'Desteklenmeyen Kotatsu depo biçimi. Yalnızca klasik eklenti JAR dizini (eklenti girdileri içeren index.min.json) desteklenir.';

  @override
  String get kotatsuRepoLoadFailed => 'Bu depo yüklenemedi.';

  @override
  String get kotatsuInstallFailed =>
      'Bu eklenti kurulamadı. Önceki sürüm korundu.';

  @override
  String kotatsuInstalledSources(int n) {
    return 'Eklenti kuruldu: $n kaynak. İstediğiniz kaynakları Yüklü bölümünden etkinleştirin.';
  }

  @override
  String kotatsuEntrySummary(String version, int manga, int novel) {
    return 'v$version · $manga manga kaynağı · $novel roman (atlanır)';
  }

  @override
  String get kotatsuNoRepos =>
      'Henüz Kotatsu deposu eklenmedi.\nEklemek için \"Kotatsu deposu ekle\"ye dokunun.';

  @override
  String get kotatsuNoInstalled => 'Yüklü Kotatsu kaynağı yok.';

  @override
  String get hayaseExtensions => 'Hayase Uzantıları';

  @override
  String get hayaseAddIndex => 'Dizin ekle';

  @override
  String get hayaseIndexUrl => 'Hayase dizin URL\'si';

  @override
  String get hayasePrivacyNote =>
      'Hayase uzantıları, torrent sürümleri bulan üçüncü taraf kodlardır. Yalnızca torrent uzantıları desteklenir; NZB, altyazı ve WebSeed girdileri filtrelenir. Bir uzantı yalnızca açtığınızda çalışır, aradığınız ve oynattığınız başlıkları görür ve kendi sunucularıyla iletişim kurabilir. Torrent oynatma eşler arasıdır ve önce gizlilik uyarısının kabul edilmesini gerektirir. 18+ içerik her zaman işaretlenmez. Yalnızca güvendiğiniz uzantıları etkinleştirin.';

  @override
  String get hayaseExtensionsEnabled => 'Hayase uzantılarını etkinleştir';

  @override
  String get hayaseNoRepositories =>
      'Henüz dizin yok. Başlamak için bir tane ekleyin.';

  @override
  String get hayaseRepositoryAdded => 'Dizin eklendi';

  @override
  String get hayaseRepositoryRemoved => 'Dizin kaldırıldı';

  @override
  String get hayaseRepositoryRefreshed => 'Dizin yenilendi';

  @override
  String get hayaseRequestFailed => 'Hayase isteği başarısız oldu';

  @override
  String hayaseExtensionsCount(int count) {
    return '$count uzantı';
  }

  @override
  String hayaseFilteredCount(int count) {
    return '$count desteklenmiyor (NZB/altyazı/WebSeed)';
  }

  @override
  String hayaseHiddenNsfwCount(int count) {
    return '$count gizli (18+ düğmesi kapalı)';
  }

  @override
  String get hayaseAndroidOnly =>
      'Torrent oynatma ve indirmeler, bu platformda olmayan Android torrent motorunu gerektirir. Dizinler ve uzantılar burada yönetilebilir, ancak Hayase kaynakları bu cihazda görünmez ve oynatılamaz.';

  @override
  String hayaseCredentialOptions(int count) {
    return '$count kimlik bilgisi seçeneği yok sayıldı';
  }

  @override
  String get torrentPrivacyTitle => 'Eşler arası gizlilik';

  @override
  String get torrentPrivacyBody =>
      'Torrentler doğrudan diğer kişilerle (eşlerle) bağlantı kurar. IP adresiniz eşlere, izleyicilere ve DHT\'ye görünür olur ve bir torrent oynatılırken veya indirilirken cihazınız parça yükler. Oynatmayı durdurmak, bir indirmeyi duraklatmak veya iptal etmek, eşler arası bağlantıyı kapatmak ya da profil değiştirmek bağlantıları kapatır; sonrasında arka planda hiçbir şey paylaşılmaz. Uygulama kapatıldığı için kesilen bir indirme yalnızca eşler arası bağlantıya izin veren aynı profil için devam eder ve duraklatılan bir indirme asla kendiliğinden devam etmez. Torrent kullanımının ağınızda ve yerel yasalarınıza göre izinli olup olmadığı sizin sorumluluğunuzdadır. Bu profil için eşler arası bağlantıya izin verilsin mi?';

  @override
  String get torrentPrivacyAllow => 'Eşler arası bağlantıya izin ver';

  @override
  String get torrentPrivacyDecline => 'Şimdi değil';

  @override
  String get torrentPrivacyAllowed =>
      'Bu profil için eşler arası bağlantıya izin verildi';

  @override
  String get torrentPrivacyOff => 'Bu profil için eşler arası bağlantı kapalı';

  @override
  String get torrentClearCache => 'Torrent önbelleğini temizle';

  @override
  String get torrentCacheCleared => 'Torrent önbelleği temizlendi';

  @override
  String get suggestedKindMusic => 'Müzik';

  @override
  String get echoExtensions => 'Echo Uzantıları';

  @override
  String get echoMusicExtensions => 'Müzik uzantıları';

  @override
  String get echoMusicExtensionsAndroidOnly =>
      'Müzik uzantıları (yalnızca Android)';

  @override
  String get echoAddIndex => 'Dizin ekle';

  @override
  String get echoIndexUrl => 'Echo dizin URL\'si';

  @override
  String get echoPrivacyNote =>
      'Echo uzantıları, uygulamaya tam erişimi olan üçüncü taraf Android kodudur. Yalnızca müzik uzantıları desteklenir; söz, izleyici, indirici ve müzik dışı girdiler filtrelenir. Bir uzantı yalnızca güven onayından sonra açıldığında indirilir ve aradığınız/çaldığınız parçaları görür. Giriş yapılmaz ve uzantılara kimlik bilgisi verilmez; hesap gerektiren uzantılar çalmayabilir. 18+ içerik her zaman işaretli değildir. Yalnızca güvendiğiniz uzantıları etkinleştirin. Şarkı sözü uzantıları da desteklenir; Sözler’e dokunmak çalan parçayı etkinleştirdiğiniz bir söz uzantısına gönderir.';

  @override
  String get echoExtensionsEnabled => 'Echo uzantılarını etkinleştir';

  @override
  String get echoNoRepositories =>
      'Henüz dizin yok. Başlamak için bir tane ekleyin.';

  @override
  String get echoRepositoryAdded => 'Dizin eklendi';

  @override
  String get repositoryAlreadyInProfile => 'Bu depo zaten profilinizde.';

  @override
  String get removeRepositoryLastOwner =>
      'Bu depoyu kullanan son profil bu olduğundan, depo bu cihazdan kaldırılacak ve yüklü uzantıları kaldırılacaktır.';

  @override
  String get removeRepositoryOtherProfilesKeep =>
      'Diğer profiller bu depoyu hâlâ kullanıyor; bu nedenle depo ve yüklü uzantıları onlar için bu cihazda kalacak.';

  @override
  String get echoRepositoryRemoved => 'Dizin kaldırıldı';

  @override
  String get echoRepositoryRefreshed => 'Dizin yenilendi';

  @override
  String get echoRequestFailed => 'Echo isteği başarısız';

  @override
  String get stremioRequestFailed => 'Stremio isteği başarısız';

  @override
  String echoExtensionsCount(int count) {
    return '$count uzantı';
  }

  @override
  String echoFilteredCount(int count) {
    return '$count desteklenmiyor (izleyici/diğer/müzik dışı)';
  }

  @override
  String echoHiddenNsfwCount(int count) {
    return '$count gizli (18+ anahtarı kapalı)';
  }

  @override
  String get echoAndroidOnly =>
      'Echo uzantıları Android kodudur ve bu platformda çalışamaz. Dizinler burada yönetilebilir ancak uzantılar bu cihazda kurulmaz veya çalmaz.';

  @override
  String get echoSearchTracks => 'Parça ara';

  @override
  String get echoLyrics => 'Şarkı sözleri';

  @override
  String get echoLyricsLoading => 'Şarkı sözleri yükleniyor…';

  @override
  String get echoLyricsNone => 'Bu parça için şarkı sözü bulunamadı.';

  @override
  String get echoSearchHint => 'Şarkı veya sanatçı';

  @override
  String get echoNoTracks => 'Henüz parça yok. Etkin bir uzantıyla arayın.';

  @override
  String get echoNoActiveExtensions =>
      'Etkin Echo uzantısı yok. Aşağıdan bir dizin ekleyip birini açın.';

  @override
  String get echoInstalled => 'kurulu';

  @override
  String get echoUpdateExtension => 'Uzantıyı güncelle';

  @override
  String get echoBrowseCatalog => 'Kataloğa göz at';

  @override
  String get echoCatalogUnavailable => 'Katalog bu profil için kullanılamıyor.';

  @override
  String get echoCatalogUnsupported =>
      'Bu uzantının göz atılacak bir kataloğu yok.';

  @override
  String get echoCatalogEmpty => 'Henüz burada bir şey yok.';

  @override
  String get echoPlayAll => 'Tümünü çal';

  @override
  String get echoRadio => 'Radyo';

  @override
  String get echoKindTrack => 'Parça';

  @override
  String get echoKindAlbum => 'Albüm';

  @override
  String get echoKindArtist => 'Sanatçı';

  @override
  String get echoKindPlaylist => 'Çalma listesi';

  @override
  String get echoLibrary => 'Müzik kitaplığı';

  @override
  String get echoFavorites => 'Favoriler';

  @override
  String get echoPlaylists => 'Çalma listeleri';

  @override
  String get echoHistory => 'Dinleme geçmişi';

  @override
  String get echoNoFavorites => 'Henüz favori yok. Bir parçadaki kalbe dokun.';

  @override
  String get echoNoPlaylists => 'Henüz çalma listesi yok.';

  @override
  String get echoNoHistory => 'Henüz bir şey çalınmadı.';

  @override
  String get echoCreatePlaylist => 'Yeni çalma listesi';

  @override
  String get echoPlaylistName => 'Çalma listesi adı';

  @override
  String get echoAddToPlaylist => 'Çalma listesine ekle';

  @override
  String get echoPlayNext => 'Sıradaki çal';

  @override
  String get echoAddToQueue => 'Sıraya ekle';

  @override
  String get echoQueue => 'Sıra';

  @override
  String get echoShuffle => 'Karıştır';

  @override
  String get echoRepeatOff => 'Tekrar kapalı';

  @override
  String get echoRepeatAll => 'Tümünü tekrarla';

  @override
  String get echoRepeatOne => 'Birini tekrarla';

  @override
  String get echoClearHistory => 'Geçmişi temizle';

  @override
  String get echoClearUpcoming => 'Sıradakileri temizle';

  @override
  String get echoRemoveFromQueue => 'Sıradan kaldır';

  @override
  String get echoDeletePlaylist => 'Çalma listesini sil';

  @override
  String get echoRenamePlaylist => 'Çalma listesini yeniden adlandır';

  @override
  String get echoAddFavorite => 'Favorilere ekle';

  @override
  String get echoRemoveFavorite => 'Favorilerden kaldır';

  @override
  String get echoLibraryIncognito =>
      'Gizli mod açık: dinleme geçmişi kaydedilmez ve kitaplık kayıtları atılır.';

  @override
  String get echoLibrarySaveFailed => 'Müzik kitaplığına kaydedilemedi.';

  @override
  String get echoRemoveFromPlaylist => 'Çalma listesinden kaldır';

  @override
  String get echoNowPlaying => 'Şimdi çalıyor';

  @override
  String get echoOpenPlayer => 'Oynatıcıyı aç';

  @override
  String get echoResolving => 'Parça yükleniyor…';

  @override
  String get echoPlaybackError => 'Bu parça çalınamadı.';

  @override
  String get echoSeekBack => '10 saniye geri';

  @override
  String get echoSeekForward => '10 saniye ileri';

  @override
  String get echoLyricsNotFound =>
      'Bu parça için senkronize şarkı sözü bulunamadı.';

  @override
  String get echoLyricsRateLimited =>
      'Şarkı sözü araması hız sınırlı. Daha sonra tekrar deneyin.';

  @override
  String get echoLyricsUnavailable => 'Şarkı sözleri şu anda kullanılamıyor.';

  @override
  String get echoLyricsKaraoke => 'Karaoke';

  @override
  String get echoVisualizer => 'Görselleştirici';

  @override
  String get echoSmartQueue => 'Akıllı kuyruk';

  @override
  String get echoUpNext => 'Sıradaki';

  @override
  String get echoPreviouslyPlayed => 'Daha önce çalındı';

  @override
  String get echoMoveUp => 'Yukarı taşı';

  @override
  String get echoMoveDown => 'Aşağı taşı';

  @override
  String get echoCurrentTrack => 'Geçerli parça';

  @override
  String echoQueuePosition(int current, int total) {
    return '$total parçadan $current.';
  }

  @override
  String get echoPrevious => 'Önceki';

  @override
  String get echoStop => 'Durdur';

  @override
  String get statistics => 'İstatistikler';

  @override
  String get statisticsSubtitle => 'Yerel Wrapped özetin';

  @override
  String statsSinceRecording(String date) {
    return 'Kayıt başladığından beri $date';
  }

  @override
  String get statsLocalOnly =>
      'Yalnızca bu cihazda saklanır. Hiçbir şey gönderilmez veya eşitlenmez.';

  @override
  String get statsPeriodMonth => 'Ay';

  @override
  String get statsPeriodYear => 'Yıl';

  @override
  String get statsPeriodAll => 'Tümü';

  @override
  String get statsRecordedTime => 'Kaydedilen süre';

  @override
  String get statsEstimatedTime => 'Tahmini süre';

  @override
  String get statsUnknownDuration => 'Bitti, süresi bilinmiyor';

  @override
  String statsEpisodesFinished(int count) {
    return 'Bitirilen bölümler: $count';
  }

  @override
  String statsChaptersFinished(int count) {
    return 'Bitirilen bölümler: $count';
  }

  @override
  String statsPagesRead(int count) {
    return 'Okunan sayfalar: $count';
  }

  @override
  String statsCurrentStreak(int count) {
    return 'Güncel seri (gün): $count';
  }

  @override
  String statsLongestStreak(int count) {
    return 'En uzun seri (gün): $count';
  }

  @override
  String get statsTopGenre => 'En çok izlenen tür';

  @override
  String statsGenreCoverage(int percent) {
    return 'Kaydedilen sürenin %$percent kadarı için tür biliniyor';
  }

  @override
  String get statsTopFormat => 'En çok kullanılan biçim';

  @override
  String get statsTopTitle => 'En çok izlenen başlık';

  @override
  String get statsNoGenreData => 'Henüz bilinmiyor';

  @override
  String get statsEmpty =>
      'Henüz kaydedilmiş etkinlik yok. Bir şey izle veya oku, burada görünsün.';

  @override
  String get statsEmptyPeriod => 'Bu dönemde kaydedilmiş etkinlik yok.';

  @override
  String get statsLegacyTitle => 'Bu cihazdaki geçmiş';

  @override
  String statsLegacyBody(int watch, int read) {
    return 'Geçmişinde $watch izlenen ve $read okunan başlık var, kayıt başlamadan önceki başlıklar dahil. Eski süre yeniden oluşturulamadığı için yukarıdaki sayılara eklenmez.';
  }

  @override
  String get statsDownloadsDeferred =>
      'İndirilenler henüz dahil değil: tek profile değil tüm cihaza aitler.';

  @override
  String get statsShareWrapped => 'Wrapped paylaş';

  @override
  String get statsWrappedTitle => 'Hutatsu Wrapped özetim';

  @override
  String statsInvalidEntries(int count) {
    return '$count okunamayan kayıt atlandı.';
  }

  @override
  String statsDurationSeconds(int count) {
    return '$count sn';
  }

  @override
  String statsDurationMinutes(int count) {
    return '$count dk';
  }

  @override
  String statsDurationHoursMinutes(int hours, int minutes) {
    return '$hours sa $minutes dk';
  }

  @override
  String get statsRecordedCaveat =>
      'Kaydedilen süre içerik saniyelerini sayar: 2x\'e kadar oynatma tam sayılır, daha hızlı oynatma tüm başlıklarda toplamda en fazla gerçek sürenin iki katı sayılır ve atlamalar sayılmaz. Manga süresi sayfa başına 20 saniye olarak tahmin edilir, toplamda iki saniyede en fazla bir sayfa sayılır.';

  @override
  String get statsSharePeriodMonth => 'Dönem: bu ay';

  @override
  String get statsSharePeriodYear => 'Dönem: bu yıl';

  @override
  String get statsSharePeriodAll => 'Dönem: kaydedilen tüm süre';

  @override
  String statsCurrentStreakAllTime(int count) {
    return 'Güncel seri, tüm zamanlar (gün): $count';
  }

  @override
  String statsLongestStreakAllTime(int count) {
    return 'En uzun seri, tüm zamanlar (gün): $count';
  }

  @override
  String get smartDownloads => 'Akıllı indirmeler';

  @override
  String get smartDownloadsSubtitle =>
      'Takip ettiğiniz başlıkların sonraki bölüm veya kısımlarını yalnızca bu profil için otomatik hazır tutun.';

  @override
  String smartNextCount(int count) {
    return 'Sonraki $count taneyi tut';
  }

  @override
  String get smartWifiOnly => 'Yalnızca Wi-Fi';

  @override
  String get smartWifiOnlySubtitle =>
      'Akıllı indirmeler yalnızca kotasız ağda başlar. Ağ değişirse süren indirme durdurulmaz.';

  @override
  String get smartStorageCap => 'Akıllı depolama sınırı';

  @override
  String get smartNoCap => 'Sınır yok';

  @override
  String smartCapGb(int gb) {
    return '$gb GB';
  }

  @override
  String smartPoolUsage(String used, String cap) {
    return 'Akıllı indirmeler: $cap içinde $used (manuel indirmeler sayılmaz)';
  }

  @override
  String smartPoolUsageNoCap(String used) {
    return 'Akıllı indirmeler: $used (manuel indirmeler sayılmaz)';
  }

  @override
  String get smartDeleteFinished => 'Bitirdikten sonra sil';

  @override
  String get smartDeleteFinishedSubtitle =>
      'Akıllı indirmeleri bitirince kaldırır. Sabitlenen ve manuel indirmeler asla otomatik kaldırılmaz.';

  @override
  String get smartWaitingWifi => 'Wi-Fi bekleniyor';

  @override
  String get smartStorageFull =>
      'Akıllı depolama dolu — manuel silin veya sınırı yükseltin. Manuel indirmeler çalışmaya devam eder.';

  @override
  String get smartUnknownSize =>
      'Bazı akıllı indirmelerin boyutu bilinmiyor (özel klasör); boyutlar bilinene kadar yenileri bekletilir. Bekletmeyi kaldırmak için boyutu bilinmeyen indirmeyi silin.';

  @override
  String get smartBudget => 'İndirme depolama bütçesi';

  @override
  String smartBudgetUsage(String used, String budget, String remaining) {
    return 'Tüm indirmeler: $budget içinde $used ($remaining kaldı, manuel de sayılır)';
  }

  @override
  String smartBudgetUsageNoLimit(String used) {
    return 'Tüm indirmeler: $used (manuel de sayılır)';
  }

  @override
  String smartBudgetUnknown(int count) {
    return '$count tanesinin boyutu bilinmiyor';
  }

  @override
  String get smartBudgetExceeded =>
      'İndirme bütçesine ulaşıldı — akıllı indirmeler bekletiliyor. Kendin bir şey sil veya bütçeyi artır; hiçbir şey otomatik silinmez. Manuel indirmeler çalışır.';

  @override
  String get smartBudgetUnknownSize =>
      'Bazı indirmelerin boyutu bilinmiyor; boyutlar bilinene veya bütçe kapatılana kadar akıllılar bekletilir. Manuel indirmeler çalışır. Bekletmeyi kaldırmak için boyutu bilinmeyen indirmeyi silin.';

  @override
  String get smartCapCorrupt =>
      'Kaydedilen akıllı depolama sınırı okunamadı, bu yüzden akıllı indirmeler bekletiliyor. Yeni sınır ayarlamak veya kapatmak için − / + düğmelerini kullanın. Manuel indirmeler çalışır.';

  @override
  String get smartBudgetCorrupt =>
      'Kaydedilen indirme bütçesi okunamadı, bu yüzden akıllı indirmeler bekletiliyor. Yeni bütçe ayarlamak veya kapatmak için − / + düğmelerini kullanın. Manuel indirmeler çalışır.';

  @override
  String get smartLimitsNote =>
      'Uygulama açıkken çalışır. Kısımlar ön planda tek tek indirilir. Torrent ve DASH, manuel indirmelerle aynı sınırlara tabidir.';

  @override
  String get smartPin => 'Sabitle (sakla)';

  @override
  String get smartUnpin => 'Sabitlemeyi kaldır';

  @override
  String get transferTitle => 'Başka bir cihaza taşı';

  @override
  String get transferSubtitle =>
      'Kitaplık, geçmiş ve profil ev Wi-Fi\'ı üzerinden';

  @override
  String get transferReceiveHere => 'Bu cihazda al';

  @override
  String get transferSendFromHere => 'Bu cihazdan gönder';

  @override
  String get transferSendToDevice => 'QR kodu gösteren bir cihaza gönder';

  @override
  String get transferReceiveFromDevice => 'QR kodu gösteren bir cihazdan al';

  @override
  String get transferChooseProfile => 'Gönderilecek profil';

  @override
  String get transferSourcesNote =>
      'Uzantılar ve kaynaklar taşınmaz. Yeni cihaza yeniden kurun. Girişler ve tokenlar asla taşınmaz.';

  @override
  String get transferIncognitoNote =>
      'Gizli mod açık. Devam ederseniz mevcut geçmişiniz yine gönderilir.';

  @override
  String get transferScanQr => 'QR kodunu tara';

  @override
  String get transferShowQrHint =>
      'Diğer cihazda Başka bir cihaza taşı\'yı açın ve bu kodu tarayın.';

  @override
  String transferExpiresIn(int seconds) {
    return 'Kod $seconds saniye içinde sona eriyor';
  }

  @override
  String get transferWaiting => 'Diğer cihaz bekleniyor…';

  @override
  String get transferSasTitle => 'Kodu kontrol edin';

  @override
  String transferSasBody(String peer) {
    return 'Her iki cihaz da aynı kodu göstermelidir. $peer cihazına bağlı.';
  }

  @override
  String get transferSasMatch => 'Kodlar eşleşiyor';

  @override
  String get transferSasReject => 'Kodlar eşleşmiyor';

  @override
  String get transferPreviewTitle => 'Taşımadan önce gözden geçir';

  @override
  String transferPreviewNew(int count) {
    return '$count yeni öğe';
  }

  @override
  String transferPreviewUpdated(int count) {
    return '$count daha yeni geçmişle güncellendi';
  }

  @override
  String transferPreviewExisting(int count) {
    return '$count zaten burada';
  }

  @override
  String transferPreviewConflicts(int count) {
    return '$count çakışma buradaki haliyle bırakıldı';
  }

  @override
  String transferPreviewRejected(int count) {
    return '$count öğe reddedildi';
  }

  @override
  String transferPreviewSettings(int count) {
    return '$count ayar farklı';
  }

  @override
  String get transferApplySettings => 'Farklı ayarları da uygula';

  @override
  String get transferTargetProfile => 'Öğeleri profile koy';

  @override
  String transferCreateProfile(String name) {
    return '$name profilini oluştur';
  }

  @override
  String get transferProfileNoPin =>
      'Taşınan profil PIN\'siz gelir. İsterseniz bu cihazda yeniden kilitleyin.';

  @override
  String get transferCommit => 'Öğeleri buraya taşı';

  @override
  String get transferCancel => 'İptal';

  @override
  String transferWorking(int done, int total) {
    return 'Taşınıyor… $done/$total';
  }

  @override
  String get transferDone =>
      'Bitti. Öğeler birleştirildi; burada hiçbir şey silinmedi.';

  @override
  String get transferDoneAlready =>
      'Daha önce taşındı. Hiçbir şey iki kez uygulanmadı.';

  @override
  String get transferFailed => 'Taşıma başarısız oldu. Hiçbir şey değişmedi.';

  @override
  String get transferErrorExpired =>
      'Bu aktarım kodunun süresi doldu veya zaten kullanıldı. Yeni bir QR kodu oluşturun.';

  @override
  String get transferErrorRefused =>
      'Aktarım reddedildi. Hiçbir şey değişmedi.';

  @override
  String get transferErrorTimeout =>
      'Aktarım zaman aşımına uğradı. Hiçbir şey değişmedi.';

  @override
  String get transferErrorBadQr =>
      'Bu QR kodu eşleşmiyor. Yeni bir QR kodu oluşturun.';

  @override
  String get transferErrorUpdate =>
      'Veri taşımak için Hutatsu\'yu her iki cihazda da güncelleyin.';

  @override
  String get transferErrorTooLarge =>
      'Bu kitaplık tek seferde taşınamayacak kadar büyük.';

  @override
  String get transferErrorDisconnected =>
      'Diğer cihaz bağlantıyı kesti. Hiçbir şey değişmedi.';

  @override
  String get transferErrorNoNetwork => 'Önce bu cihazı Wi-Fi\'a bağlayın.';

  @override
  String get transferNothing => 'Taşınacak yeni bir şey yok.';

  @override
  String transferDirectionSend(String peer) {
    return '$peer cihazına gönderiliyor';
  }

  @override
  String transferDirectionReceive(String peer) {
    return '$peer cihazından alınıyor';
  }

  @override
  String get transferCommitting =>
      'Bu cihaza kaydediliyor… Bu adım iptal edilemez.';

  @override
  String get transferErrorAdoptFailed =>
      'Öğeler kaydedildi ancak profil eklenemedi. Uygulamayı yeniden başlatıp profillerinizi kontrol edin.';

  @override
  String get transferGuestBucketNote =>
      'Oturumunuz kapalı: öğeler bu cihazda misafir verilerine gider ve hesap profili oluşturulmaz.';

  @override
  String transferPreviewAdultRejected(int count) {
    return 'Çocuk profili için $count yetişkin öğesi reddedildi';
  }

  @override
  String transferPreviewSenderKids(String value) {
    return 'Gönderen profil Çocuk profili: $value';
  }

  @override
  String transferPreviewTargetKids(String value) {
    return 'Hedef profil Çocuk profili: $value';
  }

  @override
  String get transferErrorPreviewStale =>
      'İnceleme sırasında bu cihazdaki veriler değişti. Hiçbir şey değiştirilmedi; aktarımı yeniden başlatın.';

  @override
  String get transferPairNote =>
      'Bir cihaz QR kodunu gösterir, diğeri telefon kamerasıyla tarar. TV\'den TV\'ye ve masaüstü desteklenmez.';

  @override
  String get smartCollections => 'Akıllı koleksiyonlar';

  @override
  String get newSmartCollection => 'Yeni akıllı koleksiyon';

  @override
  String get editSmartCollection => 'Akıllı koleksiyonu düzenle';

  @override
  String get smartCollectionNameHint => 'örn. İzlenmemiş aksiyon';

  @override
  String get smartLocalOnlyNote =>
      'Akıllı koleksiyonlar yalnızca bu profil için bu cihazda bulunur. Hesabınızla senkronize edilmez.';

  @override
  String get smartMatchAll => 'Tüm kurallarla eşleş';

  @override
  String get smartMatchAny => 'Herhangi bir kuralla eşleş';

  @override
  String get smartAddRule => 'Kural ekle';

  @override
  String get smartNoRules =>
      'Henüz kural yok. Kuralsız bir koleksiyon hiçbir şeyle eşleşmez — doldurmak için kural ekleyin.';

  @override
  String get smartRuleGenre => 'Tür';

  @override
  String get smartRuleWatchStatus => 'Durumum';

  @override
  String get smartRulePublicationStatus => 'Yayın durumu';

  @override
  String get smartRuleCatalogueScore => 'Katalog puanı (0-100)';

  @override
  String get smartRuleUserScore => 'Puanım';

  @override
  String get smartRuleYear => 'Çıkış yılı';

  @override
  String get smartRuleSource => 'Kaynak';

  @override
  String get smartRuleSavedFrom => 'Kaydedildiği yer';

  @override
  String get smartRuleMediaType => 'Tür';

  @override
  String get smartRuleUnwatched => 'Henüz başlanmadı';

  @override
  String get smartRuleStaleDays => 'Günlerdir dokunulmadı';

  @override
  String smartStaleSummary(int days) {
    return 'En az $days gündür dokunulmadı';
  }

  @override
  String get smartGenreAnyNote =>
      'Bir başlık, seçilen türlerden herhangi birine sahipse eşleşir.';

  @override
  String get smartYearUnknownNote =>
      'Çıkış yılı bilinen kaydedilmiş başlıklar değerlendirilebilir; yılı olmayan eski başlıklar, ayrıntılarını yeniden açana kadar bilinmiyor sayılır. Daha önce kaydedilen veya kaynağı çıkış yılı vermeyen başlıkları yıl kuralı değerlendiremez. Yeni kaydedilen başlıklar, kaynak verdiğinde yılını taşır.';

  @override
  String get smartPreviewTitle => 'Önizleme';

  @override
  String smartPreviewMatched(int count) {
    return '$count başlık eşleşiyor';
  }

  @override
  String smartPreviewUnknown(int count) {
    return '$count başlık değerlendirilemedi (eksik veri)';
  }

  @override
  String smartPreviewGated(int count) {
    return '$count yetişkin başlığı bu profil tarafından gizlendi';
  }

  @override
  String get smartPreviewEmpty =>
      'Henüz hiçbir başlık bu kurallarla eşleşmiyor.';

  @override
  String get smartPreviewAllUnknown =>
      'Hiçbir şey eşleşmedi ve bazı başlıklar verileri eksik olduğu için değerlendirilemedi.';

  @override
  String get smartDeleteCollection => 'Akıllı koleksiyonu sil';

  @override
  String smartDeleteConfirm(String name) {
    return '$name silinsin mi? Başlıklarınız kalır; yalnızca bu kural kümesi gider.';
  }

  @override
  String get smartSaveFailed =>
      'Kaydedilemedi. Ad kullanılıyor olabilir veya bir sınıra ulaşıldı.';

  @override
  String smartRuleLimit(int count) {
    return 'Koleksiyon başına en fazla $count kural.';
  }

  @override
  String get smartMin => 'Min';

  @override
  String get smartMax => 'Maks';

  @override
  String get smartDays => 'Gün';

  @override
  String get smartInvalidRange =>
      'Geçerli bir aralık girin (min, maksın üstünde olmamalı).';

  @override
  String get smartPickValues => 'Değerleri seç';

  @override
  String get smartCustomValueHint => 'Kendi değerinizi ekleyin';

  @override
  String get smartRemoveRule => 'Kuralı kaldır';

  @override
  String smartMoreTitles(int count) {
    return 've $count tane daha';
  }

  @override
  String get smartPubOngoing => 'Devam ediyor';

  @override
  String get smartPubCompleted => 'Tamamlandı';

  @override
  String get smartPubHiatus => 'Ara verildi';

  @override
  String get smartPubCancelled => 'İptal edildi';

  @override
  String get smartPubUnknown => 'Bilinmiyor';

  @override
  String get smartTypeManga => 'Manga';

  @override
  String get smartTypeNovel => 'Roman';

  @override
  String get smartUnreadableNote =>
      'Bu cihazdaki akıllı koleksiyonlar okunamadı (daha yeni bir sürümden geliyor olabilirler). Olduğu gibi korunuyorlar; oluşturma ve düzenleme duraklatıldı.';

  @override
  String get smartCorruptNote =>
      'Bu cihazdaki bazı akıllı koleksiyonlar okunamadı ve olduğu gibi korunuyor. Gösterilenler çalışmaya devam ediyor; oluşturma ve düzenleme duraklatılmadı.';

  @override
  String smartOrderTruncated(int count) {
    return '$count eşleşen başlık hatırlanan sıraya dahil edilemedi (sınıra ulaşıldı veya kimlik kullanılamıyor).';
  }

  @override
  String get becauseYou => 'Çünkü sen…';

  @override
  String becauseYouFinished(String title, String genres) {
    return '$title bitirdiğin için · $genres';
  }

  @override
  String becauseYouWatching(String title, String genres) {
    return '$title izlediğin için · $genres';
  }

  @override
  String becauseYouReading(String title, String genres) {
    return '$title okuduğun için · $genres';
  }

  @override
  String get becauseYouToggleSubtitle =>
      'Bitirdiğin, takip ettiğin veya bıraktığın türlerden kişisel seçimler, bu cihazda hesaplanır.';

  @override
  String get liveActivityDownloading => 'İndiriliyor';

  @override
  String get liveActivityNowPlaying => 'Oynatılıyor';

  @override
  String get liveActivityPaused => 'Duraklatıldı';

  @override
  String get liveActivityQueued => 'İndirme bekleniyor';

  @override
  String liveActivityDownloadsCount(int count) {
    return '$count indirme';
  }

  @override
  String get liveActivityShowTitles => 'Live Activity\'de başlıkları göster';

  @override
  String get liveActivityShowTitlesBody =>
      'Güvenli olduğu kanıtlanan başlıkların iOS Kilit Ekranı ve Dynamic Island\'da görünmesine izin ver. İndirmeler ve hassas başlıklar her zaman genel kalır.';

  @override
  String get liveActivityFinalizing => 'İşleniyor…';

  @override
  String get liveActivityStale => 'Yenilemek için Hutatsu\'yu aç';

  @override
  String get liveActivityReconnect => 'Yeniden bağlanmak için Hutatsu\'yu aç';

  @override
  String get liveActivityTvRemote => 'TV kumandası';

  @override
  String get siriSpotlightTitle => 'Siri ve Spotlight';

  @override
  String get siriSpotlightBody =>
      'Siri ve Kısayollar\'ın izlemeye devam etmesine veya başlık aramasına izin verin ve kitaplığınızı Spotlight\'ta dizine ekleyin. Yetişkin başlıkları, çocuklar için doğrulanmamış başlıklar ve gizli mod asla dizine eklenmez.';

  @override
  String get spotlightInLibrary => 'Hutatsu kitaplığınızda';

  @override
  String get siriNothingToContinue => 'Henüz devam edecek bir şey yok';

  @override
  String get bgTasksTitle => 'Arka plan kontrolleri ve indirmeler';

  @override
  String get bgTasksBody =>
      'iOS\'un yeni bölümleri kontrol etmek ve akıllı indirmeleri sürdürmek için Hutatsu\'yu uyandırmasına izin verin. Çalışıp çalışmayacağına ve ne zaman çalışacağına iOS karar verir — zamanlama asla garanti edilmez ve Çocuk profilleri veya gizli modda asla çalışmaz.';

  @override
  String get bgWifiOnlyTitle => 'Arka plan indirmeleri yalnızca Wi-Fi ile';

  @override
  String get bgWifiOnlyBody =>
      'Arka plan indirmelerini yalnızca Wi-Fi ile sürdürün, düşük pilde veya Düşük Güç Modunda duraklatın.';

  @override
  String get widgetShowTitles => 'Widget\'ta başlıkları göster';

  @override
  String get widgetShowTitlesBody =>
      'İzlemeye devam et widget\'ının başlığı ve kapağı göstermesine izin ver. Çocuk profilleri ve hassas başlıklar her zaman genel kalır; gizli mod onu temizler.';

  @override
  String get widgetAddTitle => 'Devam Et widget\'ını ekle';

  @override
  String get widgetAddBody =>
      'Başlatıcıdan izlemeye devam widget\'ını sabitlemesini isteyin. Bazı başlatıcılar bunu desteklemez; Kids profilleri ve gizli mod ekleyemez.';

  @override
  String get widgetAddUnsupported =>
      'Bu başlatıcı widget\'ı ekleyemiyor. Ana ekrana uzun basın ve widget listesinden ekleyin.';

  @override
  String get widgetStatusChecking => 'Yüklü widget\'lar denetleniyor…';

  @override
  String get widgetStatusUnknown => 'Yüklü widget\'lar: bilinmiyor';

  @override
  String widgetInstalledCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Devam widget\'ı yüklü',
      one: '$count Devam widget\'ı yüklü',
    );
    return '$_temp0';
  }

  @override
  String get widgetAddRequested =>
      'Başlatıcıya soruldu — widget\'ı eklemek için orada onaylayın. Henüz yüklü değil.';

  @override
  String get shareExtensionTitle => 'Hutatsu\'ya paylaş';

  @override
  String get shareExtensionBody =>
      'paylaşım sayfasının arama veya kaydetme için Hutatsu\'ya bağlantı ve metin göndermesine izin ver. Çocuk profilleri hiçbir şey almaz; gizli mod arayabilir ama asla kaydedemez.';

  @override
  String get savedLinksTitle => 'Kaydedilen bağlantılar';

  @override
  String get savedLinksEmpty =>
      'Henüz kaydedilen bağlantı yok. Başka bir uygulamadan Hutatsu\'ya bağlantı paylaşıp Kaydet\'i seç.';

  @override
  String get savedLinkSaved => 'Bağlantı kaydedildi';

  @override
  String get widgetOpenToContinue => 'Devam etmek için Hutatsu\'yu aç';

  @override
  String get widgetEpisode => 'Bölüm';

  @override
  String widgetEpisodeNumber(String number) {
    return 'Bölüm $number';
  }

  @override
  String widgetMinutesLeft(int minutes) {
    return '$minutes dk kaldı';
  }

  @override
  String get widgetUnderMinuteLeft => 'Bir dakikadan az kaldı';

  @override
  String get analyticsTitle => 'Kullanım analitiği';

  @override
  String get analyticsBody =>
      'Ekran adları ve Firebase uygulama/cihaz/oturum verileri; cihaz genelinde, misafirler, Kids ve gizli modda kapalı';

  @override
  String get analyticsDisclosure =>
      'Bu açıkken ve Kids olmayan bir profille giriş yaptığınızda Hutatsu, Google Firebase\'e uygulama ekranlarının adlarını (örneğin /settings) ve Firebase\'in otomatik uygulama, cihaz ve oturum verilerini gönderir. Ayrıca ayrıntı sayfası hunisi aşamalarını (görüntüleme/oynatma/indirme/favori, sonuç, içerik kategorisi, telefon/TV, ana bölüm/bölüm/ayrıntı sayfası) yalnızca sabit etiketler olarak gönderir; aynı etiketler kilitlenme raporlarında breadcrumb olarak görünebilir. Başlıklar, aramalar, hesap adları veya kimlikleri ve profil kimlikleri gönderilmez. Misafirler, Kids profilleri ve gizli mod her zaman kapalı kalır. Kapatmak sonraki toplamayı durdurur ve bu cihazdaki bekleyen Analytics verilerini temizler; Google\'a zaten gönderilmiş veriler uygulamadan geri alınamaz. Kilitlenme raporu vazgeçmesini açmak bu huni aşamalarını ve breadcrumb\'ları da durdurur; bu anahtarı kapatmak kilitlenme raporlarındaki huni breadcrumb\'larını da durdurur. Bu anahtar Analytics\'i ve Performans İzlemeyi kontrol eder; kilitlenme raporlarını veya bildirimleri değil.';

  @override
  String get appCheckTitle => 'Uygulama bütünlüğü denetimi (izleme modu)';

  @override
  String get appCheckBody =>
      'Firebase App Check bunun gerçek bir Hutatsu uygulaması olduğunu doğrular; yalnızca izler, özellikleri asla engellemez';

  @override
  String get appCheckDisclosure =>
      'Kids olmayan bir profille giriş yaptığınızda ve gizli mod kapalıyken Hutatsu, isteklerin uygulamanın gerçek ve değiştirilmemiş bir kopyasından geldiğini doğrulamasını Google Firebase App Check\'ten ister (Android\'de Play Integrity, iOS\'ta App Attest/DeviceCheck). Bu yalnızca bir izleme modudur: hiçbir şey engellenmez ve doğrulama başarısız olursa uygulama her zamanki gibi çalışmaya devam eder. Başlıklar, aramalar, hesap veya profil kimlikleri gönderilmez. Misafirler, Kids profilleri ve gizli mod bunu asla başlatmaz; başladıktan sonra bunlardan birine geçerseniz Hutatsu, geri dönene veya uygulamayı yeniden başlatana kadar yeni belirteç istemeyi durdurur. Apple TV\'de kullanılamaz ve kapalı kalır.';

  @override
  String get performanceTitle => 'Performans izleme';

  @override
  String get performanceBody =>
      'Statik başlatma ve ekran oluşturma zaman izleri; Analytics ile aynı anahtar, misafirler, Kids ve gizli mod için kapalı';

  @override
  String get performanceDisclosure =>
      'Kids olmayan bir profille giriş yaptığınızda, gizli mod kapalıyken ve yukarıdaki Analytics anahtarı açıkken Hutatsu, Google Firebase Performance Monitoring\'e yalnızca statik adlı zaman izleri (uygulama başlatma ve ekran oluşturma) ile Firebase\'in otomatik uygulama ve cihaz performans verilerini gönderir. Otomatik ağ isteği izleme devre dışıdır; başlıklar, aramalar, URL\'ler, hesap veya profil kimlikleri ve özel öznitelikler gönderilmez. Misafirler, Kids profilleri, gizli mod ve Analytics anahtarını kapatmak bunu her zaman kapalı tutar; bunlardan birine geçmek toplamayı durdurur ve devam eden izleri atar, ancak Google\'a zaten gönderilmiş veriler uygulamadan geri alınamaz. Apple TV\'de kullanılamaz ve kapalı kalır.';

  @override
  String get sourceTransparencyTitle => 'Kaynaklar ve kalite';

  @override
  String get sourceTransparencyBody =>
      'Her kaynağın bu bölüm için bildirdikleri. Bilinmiyor, henüz kontrol edilmediği anlamına gelir, eksik olduğu anlamına gelmez.';

  @override
  String get checkSources => 'Kaynakları kontrol et';

  @override
  String get checkingSources => 'Kaynaklar kontrol ediliyor…';

  @override
  String get sourceAvailable => 'Mevcut';

  @override
  String get sourceUnavailable => 'Mevcut değil';

  @override
  String get sourceHealthUnknown => 'Henüz kontrol edilmedi';

  @override
  String get sourceResponding => 'Yanıt veriyor';

  @override
  String get sourceRespondingSlowly => 'Yavaş yanıt veriyor';

  @override
  String get sourceSkipped => 'Şimdilik atlandı';

  @override
  String get sourceRateLimited => 'Hız sınırlı — daha sonra tekrar deneyin';

  @override
  String get sourceQualityUnknown => 'Kalite bilinmiyor';

  @override
  String sourceQualityList(String qualities) {
    return 'Kalite: $qualities';
  }

  @override
  String get sourceSubtitlesUnknown => 'Altyazılar bilinmiyor';

  @override
  String get sourceSubtitlesNone => 'Altyazı bildirilmedi';

  @override
  String sourceSubtitlesList(String languages) {
    return 'Altyazılar: $languages';
  }

  @override
  String get lastSuccessfulSource => 'Son başarılı kaynak';

  @override
  String lastSuccessfulSourceValue(String name, String time) {
    return '$name · $time';
  }

  @override
  String lastSuccessfulSourceQuality(String name, String quality, String time) {
    return '$name · $quality · $time';
  }

  @override
  String get sourceTransparencyEmpty => 'Henüz gösterilecek kaynak yok';

  @override
  String sourceTransparencyRetryAt(String time) {
    return '$time sonrasında tekrar deneyin';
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
    return 'Kontrol edildi $time';
  }

  @override
  String get detailHandoffOffer => 'Diğer cihazında kaldığın yerden devam et';

  @override
  String get detailHandoffFromTv => 'TV\'nden';

  @override
  String get detailHandoffFromPhone => 'Telefonundan';

  @override
  String get detailHandoffOpen => 'Aç';

  @override
  String get detailHandoffConflict =>
      'İki cihaz da farklı bir konum kaydetti. Hangisi geçerli olsun?';

  @override
  String get detailHandoffKeepMine => 'Bu cihazı kullan';

  @override
  String get detailHandoffKeepOther => 'Diğer cihazı kullan';

  @override
  String get webtoonPageGap => 'Webtoon sayfa aralığı';

  @override
  String get findInChapter => 'Bölümde ara';

  @override
  String get findInChapterHint => 'Bu bölümde ara…';

  @override
  String get findInChapterNoResults => 'Bu bölümde sonuç yok';

  @override
  String findInChapterResults(int count) {
    return '$count sonuç';
  }

  @override
  String get plugins => 'Eklentiler';

  @override
  String get pluginsSubtitle =>
      'Bu profil için eklentileri yükleyin ve yönetin';

  @override
  String get pluginNotRunningYet =>
      'Yüklenen eklentiler henüz çalışmıyor. Çalıştırma sonraki bir güncellemeyle gelecek; yükleme yalnızca eklentiyi kaydeder ve doğrular.';

  @override
  String get pluginInstalledEmpty => 'Henüz yüklü eklenti yok.';

  @override
  String get pluginOfficialRepo => 'Resmi Hutatsu deposu';

  @override
  String get pluginOfficialRepoSubtitle =>
      'Hutatsu tarafından yayınlanan eklentiler';

  @override
  String get pluginAddFromIndex => 'Dizinden ekle';

  @override
  String get pluginSideload => 'Elle yükle';

  @override
  String get pluginIndexUrlLabel => 'Dizin URL\'si (https)';

  @override
  String get pluginFetchIndex => 'Dizini getir';

  @override
  String get pluginChooseFromIndex => 'Bir eklenti seçin';

  @override
  String get pluginManifestPasteLabel =>
      'Eklenti bildirimini yapıştırın (JSON)';

  @override
  String get pluginExpectedHashLabel => 'Beklenen SHA-256 özeti';

  @override
  String get pluginSideloadWarning =>
      'Elle yüklemeler herhangi bir dizinin dışından gelir. Yalnızca kaynağa güveniyorsanız ve özet yayıncının verdiğiyle eşleşiyorsa devam edin.';

  @override
  String get pluginSideloadAck => 'Elle yüklemenin riskini anlıyorum';

  @override
  String get pluginConsentTitle => 'Eklenti izinleri';

  @override
  String get pluginConsentBody =>
      'Bu eklenti aşağıdaki izinleri istiyor. Hassas izinler tek tek açık onayınızı gerektirir.';

  @override
  String get pluginSensitive => 'Hassas';

  @override
  String get pluginUpdateConsentAck =>
      'Bu güncellemenin eklentiyi ve izinlerini değiştirdiğini ve her profil için kapatılacağını anlıyorum.';

  @override
  String get pluginEnableForProfile => 'Bu profil için etkin';

  @override
  String get pluginDisabled => 'Kapalı';

  @override
  String get pluginUninstallTitle => 'Eklenti kaldırılsın mı?';

  @override
  String get pluginUninstallBody =>
      'Eklenti, doğrulanmış dosyası ve profil başına anahtarları kaldırılacak.';

  @override
  String get pluginProvenanceOfficial => 'Resmi dizin';

  @override
  String get pluginProvenanceCommunity => 'Topluluk dizini';

  @override
  String get pluginProvenanceSideload => 'Elle yükleme';

  @override
  String get pluginKindExtension => 'Uzantı';

  @override
  String get pluginKindPlayer => 'Oynatıcı';

  @override
  String get pluginKindReader => 'Okuyucu';

  @override
  String get pluginKindMetadata => 'Üst veri';

  @override
  String get pluginKindSync => 'Eşitleme';

  @override
  String get pluginCapCatalogProvide => 'Katalog sağla';

  @override
  String get pluginCapSearchProvide => 'Arama sağla';

  @override
  String get pluginCapMediaResolve => 'Medya URL\'lerini çöz';

  @override
  String get pluginCapPlaybackProvide => 'Oynatma sağla';

  @override
  String get pluginCapSubtitleProvide => 'Altyazı sağla';

  @override
  String get pluginCapChapterProvide => 'Bölüm sağla';

  @override
  String get pluginCapPageProvide => 'Sayfa sağla';

  @override
  String get pluginCapTtsProvide => 'Metinden konuşmaya sağla';

  @override
  String get pluginCapDictionaryProvide => 'Sözlük sağla';

  @override
  String get pluginCapReadingModeProvide => 'Okuma modları sağla';

  @override
  String get pluginCapMetadataProvide => 'Üst veri sağla';

  @override
  String get pluginCapSyncRead => 'Eşitleme verilerini oku';

  @override
  String get pluginCapSyncWrite => 'Eşitleme verilerini yaz';

  @override
  String get pluginCapTrackerSyncProvide => 'İzleyicilerle eşitle';

  @override
  String get pluginCapBackupProvide => 'Yedek sağla';

  @override
  String get pluginCapNetworkFetch => 'Ağdan veri getir';

  @override
  String get pluginCapOwnStorage => 'Kendi depolamasını kullan';

  @override
  String get pluginCapDownloadWrite => 'İndirmeleri yaz';

  @override
  String get pluginCapNotificationShow => 'Bildirimleri göster';

  @override
  String get pluginKidsBlocked =>
      'Eklentiler Çocuk profillerinde kullanılamaz.';

  @override
  String get pluginIncognitoBlocked =>
      'Eklentiler gizli modda yüklenemez veya açılamaz.';

  @override
  String get pluginIdentityBlocked =>
      'Profiliniz henüz yüklenmedi, bu yüzden eklentiler kullanılamıyor.';

  @override
  String get pluginAdultToggleNeeded =>
      'Bu eklenti yetişkinler içindir. Önce Gizlilik\'teki 18+ anahtarlarını açın.';

  @override
  String get pluginHashMismatch =>
      'İndirilen dosya SHA-256 özetiyle eşleşmiyor, bu yüzden hiçbir şey yüklenmedi.';

  @override
  String get pluginFetchFailed =>
      'Eklenti kaynağına ulaşılamadı. Hiçbir şey değişmedi.';

  @override
  String get pluginIndexInvalid =>
      'Bu dizin geçerli bir eklenti dizini değil. Hiçbir şey yüklenmedi.';

  @override
  String get pluginManifestInvalid =>
      'Bu bildirim geçerli değil. Hiçbir şey yüklenmedi.';

  @override
  String get pluginAlreadyInstalled => 'Bu eklenti zaten yüklü.';

  @override
  String get pluginNotInstalled => 'Bu eklenti yüklü değil.';

  @override
  String get pluginTooMany => 'Çok fazla eklenti yüklü. Önce birini kaldırın.';

  @override
  String get pluginInstalledBadge => 'Yüklü';

  @override
  String get pluginUpdateBadge => 'Güncelleme var';

  @override
  String get pluginDetailManifestHash => 'Bildirim SHA-256';

  @override
  String get pluginDetailArtifactHash => 'Dosya SHA-256';

  @override
  String get pluginDetailEntryHash => 'Giriş SHA-256 (sabitlendi)';

  @override
  String get pluginDetailIndexSource => 'Dizin kaynağı';

  @override
  String get pluginDetailAuthor => 'Yazar';

  @override
  String get pluginUnknownAuthor => 'Bilinmiyor';

  @override
  String get pluginNsfwBadge => '18+';

  @override
  String get pluginStoreCorrupt =>
      'Kaydedilen bazı eklenti kayıtları bozuk. Yükleme, güncelleme ve etkinleştirme duraklatıldı, ancak devre dışı bırakma ve kaldırma hâlâ çalışıyor.';

  @override
  String get pluginNoChange => 'Bu eklenti zaten güncel.';

  @override
  String get pluginConsentNeeded =>
      'Devam etmek için her hassas izni onaylayın.';

  @override
  String get pluginGateRejected =>
      'Bu eklenti güvenlik denetimleri tarafından reddedildi. Hiçbir şey değişmedi.';

  @override
  String get pluginVersionTooOld =>
      'Bu eklenti Hutatsu\'nun daha yeni bir sürümünü gerektiriyor.';

  @override
  String get pluginUrlRejected =>
      'Bu adres izin verilen genel bir https adresi değil.';

  @override
  String get pluginSideloadHashNeeded =>
      'Elle yükleme, yayıncının tam SHA-256 özetini gerektirir.';

  @override
  String get pluginWorking => 'Çalışıyor…';

  @override
  String get pluginDetailVersion => 'Sürüm';

  @override
  String get pluginDetailKind => 'Tür';

  @override
  String get pluginDetailSource => 'Kaynak';

  @override
  String get pluginDisableAction => 'Kapat';

  @override
  String get pluginDetailArtifactHost => 'Artefakt sunucusu';

  @override
  String get pluginDetailEntryHost => 'Giriş sunucusu';

  @override
  String get pluginDetailHomepage => 'Ana sayfa';

  @override
  String get pluginDetailArtifactPath => 'Artefakt yolu';

  @override
  String get pluginDetailEntryPath => 'Giriş yolu';

  @override
  String get trailer => 'Fragman';

  @override
  String get gallery => 'Galeri';

  @override
  String get posterArtwork => 'Poster';

  @override
  String get backdropArtwork => 'Arka plan görseli';

  @override
  String get personalNotesTitle => 'Notların ve puanın';

  @override
  String get personalLocalOnly =>
      'Yalnızca bu cihazda, yalnızca bu profil için. Asla senkronize edilmez veya bir yere gönderilmez.';

  @override
  String get personalRating => 'Puanın';

  @override
  String get personalNotRated => 'Henüz puanlanmadı';

  @override
  String get personalNote => 'Not';

  @override
  String get personalNoteEmpty =>
      'Henüz not yok. Bu başlık hakkında hatırlamak istediğini ekle.';

  @override
  String get personalTags => 'Etiketlerin';

  @override
  String get personalTagsHint => 'Virgülle ayır, örn. favori, tekrar izle';

  @override
  String get personalEpisodeNotes => 'Bölüm notları';

  @override
  String get personalChapterNotes => 'Bölüm notları';

  @override
  String get personalEdit => 'Notları ve puanı düzenle';

  @override
  String get personalDeleteConfirm =>
      'Bu başlık için puanını, notlarını ve etiketlerini silmek istiyor musun? Bu yalnızca bu cihazdaki bu profilden kaldırır.';

  @override
  String get statsPersonalTitle =>
      'Puanların ve notların (tüm zamanlar, bu profil)';

  @override
  String statsPersonalRated(int count) {
    return 'Puanladığın başlıklar: $count';
  }

  @override
  String statsPersonalAverage(String value) {
    return 'Ortalama puanın: $value / 10';
  }

  @override
  String statsPersonalNotes(int count) {
    return 'Yazdığın notlar: $count';
  }

  @override
  String get detailWatched => 'İzlendi';

  @override
  String get detailNotWatched => 'İzlenmedi';

  @override
  String get detailRead => 'Okundu';

  @override
  String get detailNotRead => 'Okunmadı';

  @override
  String get detailMute => 'Sessize al';

  @override
  String get detailUnmute => 'Sesi aç';

  @override
  String get detailPlayTrailer => 'Fragmanı oynat';

  @override
  String get detailPauseTrailer => 'Fragmanı duraklat';

  @override
  String get detailTrailerFullscreen => 'Fragmanı tam ekran aç';

  @override
  String detailRating(String value) {
    return 'Puan $value';
  }

  @override
  String get detailRatingUnknown => 'Puan bilinmiyor';

  @override
  String get detailYearUnknown => 'Yıl bilinmiyor';

  @override
  String get detailGenreUnknown => 'Tür bilinmiyor';

  @override
  String detailRatingValue(String value) {
    return 'Puan $value';
  }

  @override
  String detailYearValue(String value) {
    return 'Yıl $value';
  }

  @override
  String detailGenresValue(String value) {
    return 'Türler $value';
  }

  @override
  String get detailKidsBlockedTitle => 'Kids profilleri için kullanılamaz';

  @override
  String get detailKidsBlockedBody =>
      'Bu başlık yetişkinler için işaretlendiğinden Kids profilinde gizli kalır.';

  @override
  String get unwatchedOnly => 'Yalnızca izlenmeyenler';

  @override
  String get unreadOnly => 'Yalnızca okunmayanlar';

  @override
  String get sortAscending => 'Artan sırala';

  @override
  String get sortDescending => 'Azalan sırala';

  @override
  String get previousSeason => 'Önceki sezon';

  @override
  String get nextSeason => 'Sonraki sezon';

  @override
  String get markAllWatched => 'Tümünü izlendi işaretle';

  @override
  String get markAllRead => 'Tümünü okundu işaretle';

  @override
  String markAllWatchedQuestion(int count) {
    return '$count bölüm izlendi olarak işaretlensin mi?';
  }

  @override
  String markAllReadQuestion(int count) {
    return '$count bölüm okundu olarak işaretlensin mi?';
  }

  @override
  String bulkMarkSeasonWarning(int season) {
    return 'Bu, $season. sezondaki henüz izlenmemiş tüm kullanılabilir bölümleri işaretler. Sonrasında menüden geri alabilirsiniz, ancak senkronize edilmişse takipçi ilerlemesi geri alınmaz.';
  }

  @override
  String get bulkMarkListWarning =>
      'Bu, bu listedeki henüz bitirilmemiş tüm kullanılabilir öğeleri işaretler. Sonrasında menüden geri alabilirsiniz, ancak senkronize edilmişse takipçi ilerlemesi geri alınmaz.';

  @override
  String get undoBulkMark => 'Toplu işareti geri al';

  @override
  String get bulkMarkUndone => 'Toplu işaret geri alındı';

  @override
  String get undoBulkMarkUnavailable =>
      'Bu işaret için geri alma artık kullanılamıyor';

  @override
  String get allEpisodesWatched => 'Tüm bölümler izlendi';

  @override
  String get allChaptersRead => 'Tüm bölümler okundu';

  @override
  String get remoteConfigTitle => 'Uzaktan yapılandırma';

  @override
  String get remoteConfigDisclosure =>
      'Hutatsu, Firebase Remote Config\'den kişisel olmayan özellik bayrakları ve acil durdurma anahtarları (örneğin bir bakım anahtarı) indirebilir. Hesap, profil, başlık veya arama verisi gönderilmez ve hiçbir şey kişisel olarak sana hedeflenmez. İndirme yalnızca gizli mod kapalıyken oturum açmış bir yetişkin profili için olur; misafir, Çocuk ve gizli mod asla indirmez. Firebase, yapılandırmayı sunmak için gereken uygulama kurulumunu ve temel cihaz ayrıntılarını alır. Bu cihazdaki indirmeleri durdurmak için bunu kapat — uygulama güvenli yerel varsayılanları kullanır. Geri açmak oturum açmış bir yetişkin profili gerektirir. Bu anahtar yalnızca Remote Config\'i kontrol eder, çökme raporlarını veya bildirimleri değil.';

  @override
  String get remoteConfigStatusActive => 'Etkin — bu profil için denetlendi';

  @override
  String get remoteConfigStatusClosed =>
      'Şu an kapalı — yerel varsayılanlar kullanılıyor';

  @override
  String get remoteConfigStatusFetching => 'Güncellemeler denetleniyor…';

  @override
  String get remoteConfigStatusFailed =>
      'İndirilemedi — yerel varsayılanlar kullanılıyor';

  @override
  String get remoteConfigStatusUnsupported => 'Bu cihazda kullanılamıyor';

  @override
  String get crashReportsTitle => 'Kilitlenme raporları';

  @override
  String get crashReportsDisclosure =>
      'Hutatsu kilitlenirse veya ciddi bir hatayla karşılaşırsa yalnızca hata türü, yığın izi, uygulama sürümü, cihaz modeli ve işletim sistemi ile geçerli ekran adı ve içerik modu gibi statik bağlam Google Firebase Crashlytics\'e gönderilir. Başlıklar, aramalar, URL\'ler ve hesap veya profil kimlikleri gönderilmez. Raporlama yalnızca gizli mod kapalıyken oturum açmış yetişkin profili için olur; misafir, Çocuklar ve gizli mod asla raporlamaz. Bu cihazda kilitlenme raporlarını durdurmak ve gönderilmemiş raporları silmek için bunu kapatın; gönderilmiş raporlar geri alınamaz. Yeniden açmak oturum açmış yetişkin profili gerektirir. Bu anahtar yalnızca kilitlenme raporlarını denetler.';

  @override
  String get crashReportsStatusActive => 'Etkin — bu profil için raporluyor';

  @override
  String get crashReportsStatusClosed =>
      'Şu anda kapalı — hiçbir şey raporlanmıyor';

  @override
  String get crashReportsStatusFailed =>
      'Başlatılamadı — hiçbir şey raporlanmıyor';

  @override
  String get crashReportsStatusUnsupported => 'Bu cihazda kullanılamıyor';

  @override
  String get pushNotificationsTitle => 'Anlık bildirimler';

  @override
  String get pushNotificationsDisclosure =>
      'Hutatsu, Firebase Cloud Messaging üzerinden yayın bildirimleri (haberler ve güncellemeler) alabilir. Bu cihaz genel bir duyuru konusuna abone olur; hesap, profil, başlık veya arama verisi gönderilmez ve bildirimler kişisel olarak size hedeflenmez. Firebase, bildirimleri iletmek için gereken uygulama kurulumunu ve temel cihaz ayrıntılarını alır. Abonelik yalnızca gizli mod kapalıyken oturum açmış bir yetişkin profili için gerçekleşir; misafir, Çocuklar ve gizli mod asla abone olmaz ve bunlara geçmek bu cihazın aboneliğini iptal edip bildirim belirtecini siler. Bu cihazdaki yayın bildirimlerini durdurmak için bunu kapatın. Yeniden açmak, oturum açmış bir yetişkin profili gerektirir. Bu anahtar yalnızca yayın bildirimlerini denetler; bölüm uyarılarını, kilitlenme raporlarını veya Remote Config\'i denetlemez.';

  @override
  String get pushNotificationsStatusActive => 'Etkin — bu profil için abone';

  @override
  String get pushNotificationsStatusClosed => 'Şu anda kapalı — abone değil';

  @override
  String get pushNotificationsStatusPermissionDenied =>
      'Engellendi — bildirim izni sistem ayarlarında reddedilmiş';

  @override
  String get pushNotificationsStatusFailed => 'Başlatılamadı — abone değil';

  @override
  String get pushNotificationsStatusUnsupported => 'Bu cihazda kullanılamıyor';

  @override
  String get releaseScheduleTitle => 'Yayın takvimi';

  @override
  String get releaseScheduleUnknown =>
      'Kaynaktan henüz onaylanmış bir yayın takvimi yok.';

  @override
  String releaseScheduleNext(int episode, String when) {
    return 'Bölüm $episode · $when';
  }

  @override
  String releaseScheduleIn(String countdown) {
    return '$countdown içinde';
  }

  @override
  String get releaseScheduleReleased =>
      'Zaten yayınlandı — sonraki takvim henüz bilinmiyor.';

  @override
  String releaseScheduleSource(String source) {
    return 'Kaynak: $source';
  }

  @override
  String get releaseScheduleStale => 'Bu takvim verileri güncel olmayabilir.';

  @override
  String get releaseScheduleFreshnessUnknown =>
      'Bu takvimin ne kadar güncel olduğu bilinmiyor.';

  @override
  String get releaseScheduleNotify => 'Yayınlandığında bildir';

  @override
  String get releaseScheduleNotifyOn => 'Bu profil için yayın bildirimi açık.';

  @override
  String get releaseScheduleNotifyOff => 'Yayın bildirimi kapalı.';

  @override
  String get releaseScheduleNotifyUnavailable =>
      'Yayın bildirimleri için Çocuk olmayan bir profille ve gizli mod kapalıyken giriş yapın.';

  @override
  String get releaseScheduleGenericTitle =>
      'Abone olduğunuz bir bölüm yayınlandı';

  @override
  String releaseScheduleBody(int episode) {
    return 'Bölüm $episode yayınlandı';
  }

  @override
  String becauseYouWatched(String title, String genres) {
    return '$title izlediğin için · $genres';
  }

  @override
  String becauseYouRead(String title, String genres) {
    return '$title okuduğun için · $genres';
  }

  @override
  String get statsBusiestDay => 'En yoğun gün';

  @override
  String get statsFavoriteWeekday => 'Haftanın favori günü';

  @override
  String get statsAveragePerActiveDay => 'Aktif gün başına ortalama';

  @override
  String statsActiveDays(int count) {
    return 'Aktif günler: $count';
  }

  @override
  String get statsPrevPeriodTitle =>
      'Önceki dönemin aynı bölümüyle karşılaştırma';

  @override
  String statsPrevDeltaPercent(String percent) {
    return 'Önceki dönemin aynı bölümüne göre şimdiye kadar toplam kredili süre (kaydedilen + tahmini) %$percent';
  }

  @override
  String get statsPrevNoComparison =>
      'Karşılaştıracak, önceki dönemin aynı bölümünde kredili süre henüz yok.';

  @override
  String statsPrevRecorded(String duration) {
    return 'Önceki dönemin aynı bölümü, kaydedilen süre: $duration';
  }

  @override
  String statsPrevEstimated(String duration) {
    return 'Önceki dönemin aynı bölümü, tahmini süre: $duration';
  }

  @override
  String statsPrevEpisodes(int count) {
    return 'Önceki dönemin aynı bölümü, bitirilen bölümler: $count';
  }

  @override
  String statsPrevChapters(int count) {
    return 'Önceki dönemin aynı bölümü, bitirilen kısımlar: $count';
  }

  @override
  String get statsMonthlyTrend =>
      'Son 6 ay (içinde bulunulan ay şimdiye kadar)';

  @override
  String statsTrendMonthLabel(String month, String recorded, String estimated) {
    return '$month: kaydedilen $recorded, tahmini $estimated';
  }

  @override
  String get statsTopGenres => 'En iyi türler';

  @override
  String get statsTopTitles => 'En iyi başlıklar';

  @override
  String get statsKidsGateNote =>
      'Kids profili: Yalnızca yetişkin olmadığı doğrulanmış başlıklar sayılır. Yetişkin ve doğrulanmamış başlıklar hariç tutulur, cihaz geçmişi gizlenir ve paylaşım kapalıdır.';

  @override
  String statsKidsExcluded(int count) {
    return 'Bu dönemde $count yetişkin veya doğrulanmamış kayıt hariç tutuldu.';
  }

  @override
  String get statsIncognitoNote =>
      'Gizli mod açık: Bu sayılar gizli moddan öncesine ait, yeni bir şey kaydedilmiyor ve paylaşım kapalı.';

  @override
  String get echoSleepEndOfTrack => 'Parçanın sonu';

  @override
  String get echoEq => 'Ekolayzer';

  @override
  String get echoEqFlat => 'Düz';

  @override
  String get echoEqBass => 'Bas';

  @override
  String get echoEqVocal => 'Vokal';

  @override
  String get echoEqBright => 'Parlak';

  @override
  String get echoEqPodcast => 'Podcast';

  @override
  String get echoEqNight => 'Gece';

  @override
  String get echoCrossfade => 'Çapraz geçiş';

  @override
  String echoCrossfadeSeconds(int count) {
    return '$count sn';
  }

  @override
  String get echoGapless => 'Kesintisiz';

  @override
  String get echoReplayGain => 'Ses Dengeleme';

  @override
  String get echoLoudnessIntegrated => 'Entegre ses yüksekliği';

  @override
  String get echoLoudnessTruePeak => 'Gerçek tepe';

  @override
  String get echoLoudnessRange => 'Ses yüksekliği aralığı';

  @override
  String echoSleepRemaining(String time) {
    return '$time içinde uyku';
  }

  @override
  String get ratingUpper => 'PUAN';

  @override
  String get sortHighestRated => 'En yüksek puanlı';

  @override
  String get searchRatingUnknownNote => 'bazı sonuçların puanı yok';

  @override
  String get profileEditProfile => 'Profili düzenle';

  @override
  String get profileKidsProfile => 'Çocuk profili';

  @override
  String get profileAddBio => 'Biyografi ekle';

  @override
  String get profileInProgress => 'Devam ediyor';

  @override
  String get profileRemote => 'Kumanda';

  @override
  String get profileRemoteHint => 'TV\'nizi bu telefonla kontrol edin';

  @override
  String profileSwitchProfile(String name) {
    return 'Profil değiştir: $name';
  }

  @override
  String profileAvatarSemantics(String name) {
    return '$name avatarı';
  }

  @override
  String get profileMyListHint => 'Kaydedilen listenizi açın';

  @override
  String get profileHistoryHint => 'İzleme ve okuma geçmişinizi açın';

  @override
  String get profileChooseAvatar => 'Avatar seç';

  @override
  String get profileChangeAvatar => 'Avatarı değiştir';

  @override
  String get profileRemoveAvatar => 'Avatarı kaldır';

  @override
  String get profileAvatarLabel => 'Profil avatarı';

  @override
  String get profilePhotoFromGallery => 'Galeriden fotoğraf';

  @override
  String get profilePhotoFromGallerySubtitle => 'Bu cihazdaki bir resmi seçin';

  @override
  String get profileAnimatedGifFile => 'Animasyonlu GIF dosyası';

  @override
  String get profileAnimatedGifFileSubtitle => 'Bu cihazdaki bir GIF seçin';

  @override
  String get profileSearchGifs => 'GIF ara';

  @override
  String get profileSearchGifsSubtitle =>
      'Çevrimiçi animasyonlu bir avatar bulun';

  @override
  String get profileAddProfile => 'Profil ekle';

  @override
  String get profileNewProfile => 'Yeni profil';

  @override
  String get profileUploading => 'Yükleniyor…';

  @override
  String get profileBio => 'Biyografi';

  @override
  String get profileBioHint => 'Kısa bir biyografi ekleyin';

  @override
  String get profileBioTooLong => 'Biyografi çok uzun';

  @override
  String get profileCover => 'Profil kapağı';

  @override
  String get profileCoverSubtitle => 'Profiliniz için isteğe bağlı resim';

  @override
  String get profileAddCover => 'Kapak ekle';

  @override
  String get profileChangeCover => 'Kapağı değiştir';

  @override
  String get profileRemoveCover => 'Kapağı kaldır';

  @override
  String get profileKidsSubtitle =>
      'Yetişkin dereceli katalog başlıklarını gizle';

  @override
  String get profileUsePrimarySources => 'Birincil kaynakları kullan';

  @override
  String get profileUsePrimarySourcesOnSubtitle =>
      'Ana profilin kaynaklarını paylaşır. Yalnızca ana profil bunları ekleyebilir veya kaldırabilir.';

  @override
  String get profileUsePrimarySourcesOffSubtitle =>
      'Bu profil kendi kaynak listesini tutar; liste başlangıçta boştur.';

  @override
  String get profileKidsDisclaimer =>
      'Çocuk profilleri, yetişkin dereceli katalog başlıklarını yalnızca derecelendirmeler mevcut olduğunda gizler. Bu bir ebeveyn kilidi değildir.';

  @override
  String get profileDeleteProfile => 'Profili sil';

  @override
  String get profileLockRequiredSubtitle => 'Bu profili açmak için PIN gerekli';

  @override
  String get profileCouldNotUpdateAccountName => 'Hesap adı güncellenemedi';

  @override
  String get profileCouldNotUpdateProfileName => 'Profil adı güncellenemedi';

  @override
  String get profileCouldNotRestoreAccountName =>
      'Hesap adı geri yüklenemedi; bağlantınızı kontrol edin';

  @override
  String get profileSavedOnDeviceSyncRetry =>
      'Bu cihaza kaydedildi; bulut eşitleme yeniden deneyecek.';

  @override
  String get profileGifTooLarge =>
      'Bu GIF güvenli şekilde iyileştirilemeyecek kadar büyük. Daha küçük bir dosya deneyin.';

  @override
  String get profileGifProcessFailed =>
      'Bu GIF işlenemedi veya yüklenemedi. Daha küçük bir dosya deneyin veya bağlantınızı kontrol edin.';

  @override
  String get profileGifReadFailed => 'Bu GIF dosyası okunamadı.';

  @override
  String get profilePhotoUploadFailed => 'Fotoğraf yüklenemedi';

  @override
  String get profileCoverSignIn => 'Kapak yüklemek için oturum açın';

  @override
  String get profileCoverUploadFailed =>
      'Kapak yüklenemedi. Başka bir resim deneyin.';

  @override
  String get profileActionChangeAvatar => 'profil avatarını değiştirmek';

  @override
  String get profileActionUploadAvatar => 'profil avatarı yüklemek';

  @override
  String get profileActionUploadCover => 'profil kapağı yüklemek';

  @override
  String get downloadStorageBudget => 'Depolama bütçesi';

  @override
  String get downloadBudgetNoLimit => 'Sınırsız';

  @override
  String get downloadSkipsWatched => 'İzlenen ve indirilen bölümler atlanır';

  @override
  String downloadBudgetTrimmed(int count) {
    return 'Bütçe nedeniyle $count bölüm dışarıda bırakıldı';
  }

  @override
  String get downloadBlockedKids =>
      'Bu başlıkta Çocuk profilleri için toplu indirme kapalı';

  @override
  String get downloadBlockedAdult =>
      'Bu başlığı toplu indirmek için Ayarlar\'da yetişkin başlıklarını açın';

  @override
  String downloadNextVolume(int volume, int count) {
    return 'Cilt $volume · $count bölüm';
  }

  @override
  String get pluginKindDownload => 'İndirme';

  @override
  String get pluginCapDownloadPolicyProvide => 'İndirme politikası sağla';

  @override
  String get pluginExecutorTitle => 'Uzantı yürütücü';

  @override
  String get pluginExecutorDeclarativeOnly =>
      'Yalnızca bildirimsel: doğrulanmış planı Hutatsu yorumlar; üçüncü taraf kodu asla çalıştırılmaz.';

  @override
  String get pluginExecutorStatusIdle => 'Beklemede';

  @override
  String get pluginExecutorStatusRunning => 'Çalışıyor';

  @override
  String get pluginExecutorStatusSucceeded => 'Başarılı';

  @override
  String get pluginExecutorStatusFailed => 'Başarısız';

  @override
  String get pluginExecutorStatusBlocked => 'Engellendi';

  @override
  String get pluginExecutorLastOperation => 'Son işlem';

  @override
  String get pluginExecutorOperationSearch => 'Arama';

  @override
  String get pluginExecutorOperationDetail => 'Ayrıntı';

  @override
  String get pluginExecutorOperationEpisodes => 'Bölümler';

  @override
  String get pluginKindNotification => 'Notification';

  @override
  String get pluginKindProfileSecurity => 'Profile security';

  @override
  String get pluginCapNotificationPolicyProvide =>
      'Provide notification policy';

  @override
  String get pluginCapLockPolicyProvide => 'Provide profile lock policy';

  @override
  String get pluginKindCast => 'Yayınla';

  @override
  String get pluginCapCastProvide => 'Yayın sağla';

  @override
  String get suggestedRepoRateLimited => 'Hız sınırlı (429)';

  @override
  String get suggestedRepoBlocked => 'Engellendi';

  @override
  String get fineSpeed => 'İnce hız';

  @override
  String get audioEqualizer => 'Ekolayzer';

  @override
  String get eqPresetFlat => 'Düz';

  @override
  String get eqPresetBass => 'Bas';

  @override
  String get eqPresetVoice => 'Ses';

  @override
  String get eqPresetTreble => 'Tiz';

  @override
  String get eqPresetNight => 'Gece';

  @override
  String get eqPresetAnime => 'Anime';

  @override
  String get eqPresetCustom => 'Özel';

  @override
  String get abRepeat => 'A–B tekrarı';

  @override
  String get abRepeatOff => 'Bu bölümün seçilen bir kısmını tekrarla.';

  @override
  String get abRepeatStartSet => 'Başlangıç ayarlandı';

  @override
  String get abRepeatSetStart => 'Başlangıcı ayarla (A)';

  @override
  String get abRepeatSetEnd => 'Bitişi ayarla (B)';

  @override
  String get abRepeatClear => 'Tekrarı temizle';

  @override
  String abRepeatLoops(int count) {
    return '$count tekrar';
  }

  @override
  String get managedExtensions => 'Yönetilen uzantılar';

  @override
  String get managedExtensionsDesc =>
      'Resmi Hutatsu uzantıları ve topluluk uzantıları tek katalogda.';

  @override
  String get managedExtensionsOfficial => 'Resmi';

  @override
  String get managedExtensionsCommunity => 'Topluluk';

  @override
  String get managedExtensionsSearch => 'Uzantı ara';

  @override
  String get managedExtensionsOfficialNote =>
      'Site başına resmi uzantılar otomatik yönetilir. Bir şey girmeniz gerekmez.';

  @override
  String get managedExtensionsCommunityNote =>
      'Topluluk uzantıları otomatik kurulmaz. Bu uygulamadan indirip kuracağınızı kendiniz seçin.';

  @override
  String get managedExtensionsUnavailable =>
      'Uzantılar bu profil veya mod için kullanılamıyor.';

  @override
  String get managedExtensionsIndexUnavailable =>
      'Yönetilen uzantı dizini henüz kullanılamıyor. Otomatik olarak hiçbir şey kurulmadı.';

  @override
  String get managedExtensionsNoMatches =>
      'Aramanız veya filtrenizle eşleşen uzantı yok.';

  @override
  String get managedExtensionsManagedAutomatically => 'Otomatik yönetilir';

  @override
  String get managedExtensionsUnverified => 'Doğrulanmamış';

  @override
  String get managedExtensionsAdult => '18+';

  @override
  String get managedExtTitle => 'Yönetilen uzantılar';

  @override
  String managedExtHubCount(int count) {
    return '$count uzantı kaynağı';
  }

  @override
  String get managedExtBlocked => 'Uzantılar bu profil için kullanılamıyor.';

  @override
  String get managedExtOffline =>
      'Çevrimdışı: bilinen son katalog gösteriliyor. Yeni kurulumlar duraklatıldı.';

  @override
  String get managedExtNotPublished =>
      'Yönetilen uzantı dizini henüz yayımlanmadı.';

  @override
  String get managedExtEmpty => 'Burada henüz uzantı kaynağı yok.';

  @override
  String get managedExtOfficial => 'Resmi · otomatik yönetilir';

  @override
  String get managedExtUnverified => 'Topluluk · doğrulanmamış';

  @override
  String get managedExtOfficialFilter => 'Resmi';

  @override
  String get managedExtCommunityFilter => 'Topluluk';

  @override
  String get managedExtOfficialSection =>
      'Site başına resmi — otomatik yönetilir, bir şey girmeniz gerekmez';

  @override
  String get managedExtCommunitySection =>
      'Topluluk — doğrulanmamış, yalnızca kendiniz kurun';

  @override
  String get managedExtAutoManaged => 'Otomatik yönetilir';

  @override
  String get managedExtNotInstalled => 'Kurulu değil';

  @override
  String get managedExtEnabled => 'Etkin';

  @override
  String get managedExtDisabled => 'Devre dışı';

  @override
  String get managedExtInstalling => 'Kuruluyor…';

  @override
  String get managedExtFailed => 'Kurulum başarısız';

  @override
  String get managedExtHealthUnknown => 'Sağlık bilinmiyor';

  @override
  String get managedExtHealthHealthy => 'Sağlıklı';

  @override
  String get managedExtHealthDegraded => 'Bozulmuş';

  @override
  String get managedExtHealthDown => 'Çalışmıyor';

  @override
  String get managedExtHealthBlocked => 'Engellendi';

  @override
  String get managedExtSelectInstall =>
      'Kendiniz kurmak için OK\'a basın (doğrulanmamış)';

  @override
  String get managedExtSelectUpdate => 'Kendiniz güncellemek için OK\'a basın';

  @override
  String get managedExtSelectRetry => 'Yeniden denemek için OK\'a basın';

  @override
  String get managedExtSelectEnable => 'Etkinleştirmek için OK\'a basın';

  @override
  String get managedExtSelectDisable => 'Devre dışı bırakmak için OK\'a basın';

  @override
  String get managedExtInconsistent => 'Tutarsız kaynak — eylemler devre dışı';

  @override
  String get managedExtDetailTitle => 'Eklenti ayrıntıları';

  @override
  String get managedExtDetailSelect =>
      'Ayrıntılar ve izinler için OK\'ye basın';

  @override
  String get managedExtTrust => 'Güven';

  @override
  String get managedExtSourceId => 'Kaynak kimliği';

  @override
  String get managedExtSiteId => 'Site kimliği';

  @override
  String get managedExtIndexHost => 'Dizin ana bilgisayarı';

  @override
  String get managedExtIndexUrl => 'Dizin URL\'si';

  @override
  String get managedExtAdultContent => 'Yetişkin içeriği (18+)';

  @override
  String get managedExtAutoUpdate => 'Otomatik güncellemeler';

  @override
  String get managedExtManualOnly => 'Yalnızca elle kurulum';

  @override
  String get managedExtRefreshHours => 'Yenileme aralığı (saat)';

  @override
  String get managedExtPermissions => 'İzinler';

  @override
  String get managedExtPermissionsUnknown =>
      'İzinler bilinmiyor — bu eklentinin neye erişebileceği bildirilmedi. Bilinene kadar kurulum engellendi.';

  @override
  String get managedExtPermissionsNone => 'Bildirilen izin yok.';

  @override
  String get managedExtPermissionSensitive => 'Hassas';

  @override
  String get managedExtSensitiveWarning =>
      'Uyarı: bu eklenti aşağıda işaretli hassas izinler istiyor. Açık onayınızı gerektirir.';

  @override
  String get managedExtCommunityWarning =>
      'Topluluk eklentisi — doğrulanmamış. Hutatsu incelemedi. Yalnızca kaynağına güveniyorsanız kurun.';

  @override
  String get managedExtOfficialNote =>
      'Site başına resmi eklenti — Hutatsu tarafından doğrulandı ve otomatik yönetiliyor. Girilecek bir şey yok.';

  @override
  String get managedExtActionInstall => 'Kendiniz kurun (doğrulanmamış)';

  @override
  String get managedExtActionUpdate => 'Kendiniz güncelleyin';

  @override
  String get managedExtActionRetry => 'Kurulumu yeniden dene';

  @override
  String get managedExtActionEnable => 'Etkinleştir';

  @override
  String get managedExtActionDisable => 'Devre dışı bırak';

  @override
  String get managedExtPermCatalogProvide => 'Katalog sağlama';

  @override
  String get managedExtPermSearchProvide => 'Arama sağlama';

  @override
  String get managedExtPermMediaResolve => 'Medya bağlantılarını çözümleme';

  @override
  String get managedExtPermPlaybackProvide => 'Oynatma sağlama';

  @override
  String get managedExtPermSubtitleProvide => 'Altyazı sağlama';

  @override
  String get managedExtPermChapterProvide => 'Bölüm sağlama';

  @override
  String get managedExtPermPageProvide => 'Sayfa sağlama';

  @override
  String get managedExtPermTtsProvide => 'Metin okuma (geçerli metninizi okur)';

  @override
  String get managedExtPermDictionaryProvide =>
      'Sözlük (aradığınız kelimeleri görür)';

  @override
  String get managedExtPermReadingModeProvide =>
      'Okuma modları (okuduğunuzu görür)';

  @override
  String get managedExtPermMetadataProvide => 'Üst veri sağlama';

  @override
  String get managedExtPermSyncRead => 'Senkronizasyon verilerinizi okuma';

  @override
  String get managedExtPermSyncWrite => 'Senkronizasyon verilerinizi yazma';

  @override
  String get managedExtPermTrackerSyncProvide =>
      'Takipçilerle senkronizasyon (durum)';

  @override
  String get managedExtPermBackupProvide => 'Yedek erişimi (şifreli veri)';

  @override
  String get managedExtPermNetworkFetch => 'Ağ erişimi';

  @override
  String get managedExtPermOwnStorage => 'Kendi depolaması';

  @override
  String get managedExtPermDownloadWrite => 'İndirmeleri yazma';

  @override
  String get managedExtPermDownloadPolicyProvide =>
      'Download policy (queue and budget, can only tighten)';

  @override
  String get managedExtPermNotificationPolicyProvide =>
      'Notification policy (triggers and quiet hours)';

  @override
  String get managedExtPermNotificationShow => 'Bildirim gösterme';

  @override
  String get managedExtPermCastProvide =>
      'Cihazlara yayınlama (medya ve başlık)';

  @override
  String get managedExtPermLockPolicyProvide =>
      'Profil kilit ilkesi (yalnızca sıkılaştırma)';

  @override
  String get pluginInstallBannerTitle => 'Yönetilen uzantılar';

  @override
  String get pluginInstallBannerBody =>
      'Hutatsu yalnızca karma ile doğrulanmış bildirimsel girişleri yorumlar. Üçüncü taraf kodu asla çalıştırılmaz. Uzantılar profil başına etkinleştirilene kadar kapalı kalır ve kurulum Çocuk ve gizli profiller için kapalıdır.';

  @override
  String get detailSubtitleMatrixTitle => 'Altyazı dilleri';

  @override
  String detailSubtitleMatrixKnown(int known, int total) {
    return '$total bölümden $known tanesi kontrol edildi';
  }

  @override
  String get detailSubtitleMatrixNote =>
      'Diller, bir bölümün kaynağı çözüldüğünde veya bölüm indirildiğinde görünür. Kontrol edilmeyen bölümler bilinmiyor demektir, altyazısız demek değildir.';

  @override
  String get detailSubtitleFavourite => 'Favori altyazı dili';

  @override
  String get detailSubtitleNoFavourite => 'Favori yok';

  @override
  String detailSubtitleOnlyFavourite(String language) {
    return 'Yalnızca $language içerdiği bilinen bölümler';
  }

  @override
  String get detailSubtitleOnlyFavouriteGeneric =>
      'Yalnızca favori dilimdeki bölümler';

  @override
  String get detailSubtitleLanguageUnknown => 'Bilinmeyen dil';

  @override
  String get detailSubtitleNoneKnown =>
      'Kontrol edilen kaynakta altyazı parçası yok';

  @override
  String detailSubtitleNoFavouriteEpisodes(String language) {
    return 'Henüz $language altyazısı olduğu bilinen kontrol edilmiş bölüm yok';
  }

  @override
  String get managedExtIndexLive => 'Katalog ana dizinden güncel.';

  @override
  String get managedExtIndexMirror =>
      'Ana dizine ulaşılamıyor — katalog yedek aynadan gösteriliyor.';

  @override
  String get managedExtIndexCache =>
      'Çevrimdışı — bu cihazda kayıtlı son doğrulanmış katalog gösteriliyor.';

  @override
  String get managedExtIndexBundled =>
      'Çevrimdışı — uygulamayla gelen katalog gösteriliyor.';

  @override
  String get managedExtIndexAllFailed =>
      'Uzantı kataloğu hiçbir kaynaktan yüklenemedi.';

  @override
  String get managedExtIndexLoading => 'Uzantı kataloğu yükleniyor…';

  @override
  String managedExtIndexAgeHours(int hours) {
    return 'Katalog verisi $hours saatlik.';
  }

  @override
  String managedExtIndexAgeDays(int days) {
    return 'Katalog verisi $days günlük.';
  }

  @override
  String get managedExtIndexStale => 'Bu katalog güncel olmayabilir.';

  @override
  String get managedExtRetryIndex => 'Kataloğu yüklemeyi yeniden dene';

  @override
  String managedExtRetryInMinutes(int minutes) {
    return 'Sonraki deneme yaklaşık $minutes dakika içinde.';
  }

  @override
  String managedExtRetryInHours(int hours) {
    return 'Sonraki deneme yaklaşık $hours saat içinde.';
  }

  @override
  String get managedExtRetryAutomatic =>
      'Hutatsu otomatik olarak yeniden deneyecek.';

  @override
  String managedExtQuarantinedCount(int count) {
    return '$count kayıt karantinada ve doğrulanana kadar gizli.';
  }

  @override
  String get managedExtFailureNetwork => 'Dizine ulaşılamadı.';

  @override
  String get managedExtFailureInvalid =>
      'Dizin doğrulamayı geçemedi ve reddedildi.';

  @override
  String get managedExtFailureRollback =>
      'Daha eski bir dizin sunuldu ve reddedildi.';

  @override
  String get managedExtFailureStaleCache =>
      'Kayıtlı katalog çok eski veya bozuktu.';

  @override
  String get managedExtFailureNoSource => 'Kullanılabilir katalog kaynağı yok.';

  @override
  String get managedExtPhoneSearchHint => 'Uzantı kaynaklarını ara';

  @override
  String get managedExtConfirmInstallTitle =>
      'Doğrulanmamış uzantı kurulsun mu?';

  @override
  String get backupIncognitoClosed =>
      'Yedeği dışa aktarmak veya geri yüklemek için gizli modu kapatın.';

  @override
  String get backupProfileStillLoading =>
      'Profiliniz hâlâ yükleniyor. Birazdan tekrar deneyin.';

  @override
  String get backupWrongPasswordOrChanged =>
      'Parola yanlış veya yedek dosyası değiştirilmiş. Hiçbir şey geri yüklenmedi.';

  @override
  String get backupFingerprintMismatchNothingRestored =>
      'Parmak izi eşleşmedi. Hiçbir şey geri yüklenmedi.';

  @override
  String get backupContainsCredentialFieldsRefused =>
      'Yedek, kimlik bilgisi alanları içeriyor ve reddedildi.';

  @override
  String get backupEncryptedCouldNotBeUsed =>
      'Bu şifreli yedek kullanılamadı. Hiçbir şey değiştirilmedi.';

  @override
  String get encryptedBackupSavedTitle => 'Şifreli yedek kaydedildi';

  @override
  String get encryptedBackupKeepFingerprint =>
      'Bu SHA-256 parmak izini dosyayla birlikte saklayın. Geri yükleme, onu aynen yazmanızı isteyecektir.';

  @override
  String backupCredentialFieldsExcluded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count kimlik bilgisi alanı yedekten çıkarıldı.',
      one: '$count kimlik bilgisi alanı yedekten çıkarıldı.',
    );
    return '$_temp0';
  }

  @override
  String get backupCouldNotSaveUnchanged =>
      'Yedek kaydedilemedi. Mevcut verileriniz değişmedi.';

  @override
  String get saveLegacyPlaintextTitle =>
      'Eski düz metin yedeği kaydedilsin mi?';

  @override
  String get saveLegacyPlaintextWarning =>
      'Bu dosya şifreli DEĞİLDİR: onu ele geçiren herkes kaynaklarınızı, listenizi ve ayarlarınızı okuyabilir. Eski biçime ihtiyacınız yoksa şifreli yedeği kullanın.';

  @override
  String get savePlaintextLabel => 'Düz metin kaydet';

  @override
  String get restoreLegacyPlaintextTitle =>
      'Eski düz metin yedeği geri yüklensin mi?';

  @override
  String get restoreLegacyPlaintextWarning =>
      'Bu, şifresiz eski bir yedek dosyasıdır. Yalnızca kendiniz oluşturduysanız ve kaynağına güveniyorsanız geri yükleyin.';

  @override
  String get restoreLabel => 'Geri yükle';

  @override
  String get createBackupSection => 'Yedek oluştur';

  @override
  String get saveEncryptedBackupFile => 'Şifreli yedek dosyası kaydet';

  @override
  String get saveEncryptedBackupSubtitle =>
      'Geri yüklemede doğrulamak için SHA-256 parmak izi olan, parolayla korunan dosya';

  @override
  String get saveLegacyPlaintextFile => 'Eski düz metin dosyası kaydet';

  @override
  String get saveLegacyPlaintextSubtitle =>
      'Şifresiz eski biçim — dosyaya sahip herkes onu okuyabilir';

  @override
  String get restoreBackupSection => 'Yedeği geri yükle';

  @override
  String get passwordsDoNotMatch => 'Parolalar eşleşmiyor.';

  @override
  String get encryptedBackupPasswordTitle => 'Şifreli yedek parolası';

  @override
  String get unlockEncryptedBackupTitle => 'Şifreli yedeğin kilidini aç';

  @override
  String get encryptedBackupPasswordBody =>
      'Bu parola, yedek dosyasının tamamını şifreler. Hutatsu onu saklamaz ve kurtaramaz — onsuz yedek geri yüklenemez.';

  @override
  String get unlockEncryptedBackupBody =>
      'Bu şifreli yedek kaydedilirken kullanılan parolayı girin. Henüz hiçbir şey geri yüklenmiyor.';

  @override
  String get confirmPasswordLabel => 'Parolayı onayla';

  @override
  String get backupPinMismatchError =>
      'Bu, yedek parmak iziyle eşleşmiyor. Hiçbir şey geri yüklenmedi.';

  @override
  String get backupPinFieldLabel => 'Uygulamak için SHA-256 parmak izini yazın';

  @override
  String get confirmEncryptedBackupTitle => 'Şifreli yedeği onayla';

  @override
  String get confirmEncryptedBackupBody =>
      'Yedeğin şifresi çözüldü ancak UYGULANMADI. Bu SHA-256 parmak izini, yedek oluşturulurken gösterilenle karşılaştırın, ardından geri yüklemek için aynen yazın.';

  @override
  String get protectAddonBackupTitle => 'Eklenti yedeğini koru';

  @override
  String get unlockAddonBackupTitle => 'Eklenti yedeğinin kilidini aç';

  @override
  String get protectAddonBackupBody =>
      'Eklenti URL\'leri özel hesap belirteçleri içerebilir. Bunları başka bir cihazda geri yüklemek için bu parolayı saklayın.';

  @override
  String get unlockAddonBackupBody =>
      'Bu yedek kaydedilirken kullanılan parolayı girin.';

  @override
  String get backupFormatNotHutatsu => 'Bu bir Hutatsu yedeği değil.';

  @override
  String get backupFormatNewerVersion =>
      'Daha yeni bir Hutatsu sürümüyle oluşturulmuş.';

  @override
  String get backupFormatAddonUnsupported =>
      'Bu sürüm eklenti yedeğini geri yükleyemez.';

  @override
  String continueWithProvider(String provider) {
    return '$provider ile devam et';
  }

  @override
  String get orDivider => 'veya';

  @override
  String get providerSignInUnavailable =>
      'Bu giriş seçeneği kullanılamıyor. E-posta kullan.';

  @override
  String get providerSignInFailed =>
      'Bu giriş başlatılamadı. Tekrar dene veya e-posta kullan.';

  @override
  String get completeVerification => 'Lütfen aşağıdaki doğrulamayı tamamlayın';

  @override
  String get tooManyAuthAttempts =>
      'Çok fazla deneme. Lütfen daha sonra tekrar deneyin.';

  @override
  String get signOutOtherDevices => 'Diğer cihazlardan çıkış yap';

  @override
  String get signOutOtherDevicesConfirm =>
      'Bu, hesabınızı TV\'ler dahil diğer tüm cihazlardan çıkarır. Bu cihazda oturum açık kalır. Diğer cihazlar, oturum belirteçleri dolana kadar erişimi koruyabilir.';

  @override
  String get signOutEverywhere => 'Her yerden çıkış yap';

  @override
  String get signOutEverywhereConfirm =>
      'Bu, hesabınızı bu cihaz dahil tüm cihazlardan çıkarır. Diğer cihazlar, oturum belirteçleri dolana kadar erişimi koruyabilir.';

  @override
  String get otherDevicesSignedOut => 'Diğer cihazlardan çıkış yapıldı';

  @override
  String get sessionRevokeFailed =>
      'Diğer cihazlardan çıkış yapılamadı. Bağlantınızı kontrol edip tekrar deneyin.';

  @override
  String get downloadsHutatsu => 'İndirilenler › Hutatsu';

  @override
  String get openHutatsuOnYourNphoneAndScan =>
      'Telefonunda Hutatsu\'yu aç ve tara';

  @override
  String
  get onTheHutatsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR =>
      'Telefonundaki Hutatsu uygulamasında \"TV\'yi eşle\" ekranını aç ve bu kodu gir — ya da QR kodunu tara.';

  @override
  String get openHutatsuOnYourTVAndSignInWithYourPhoneToSeeIt =>
      'TV\'nde Hutatsu\'yu aç ve görünmesi için telefonunla oturum aç.';

  @override
  String get reopenHutatsuToSeeRestoredLibrarySources =>
      'Geri yüklenen kitaplığı ve kaynakları görmek için Hutatsu\'yu yeniden aç.';

  @override
  String get hutatsuProviders => 'Hutatsu sağlayıcıları';

  @override
  String get addHutatsuRepo => 'Hutatsu deposu ekle';

  @override
  String get savedToDownloadsHutatsu => 'İndirilenler › Hutatsu\'ya kaydedildi';

  @override
  String get hutatsu => 'Hutatsu';

  @override
  String get danmakuShortLabel => 'Danmaku';

  @override
  String get mfaTitle => 'İki faktörlü kimlik doğrulama';

  @override
  String get mfaSubtitle => 'Girişi kimlik doğrulama koduyla koruyun';

  @override
  String get mfaStatusOn => 'Açık — girişte kod gerekli';

  @override
  String get mfaStatusOff => 'Kapalı';

  @override
  String get mfaStatusUnknown => 'Durum kullanılamıyor';

  @override
  String get mfaEnable => 'Aç';

  @override
  String get mfaDisable => 'Kapat';

  @override
  String get mfaEnabledMessage =>
      'İki faktörlü kimlik doğrulama açık. Diğer cihazların oturumu kapatıldı.';

  @override
  String get mfaDisabledMessage => 'İki faktörlü kimlik doğrulama kapalı.';

  @override
  String get mfaScanQr =>
      'Bu QR kodunu kimlik doğrulama uygulamanızla tarayın, ardından gösterilen 6 haneli kodu girin. Gizli anahtar yalnızca bir kez gösterilir.';

  @override
  String get mfaManualSecret => 'Veya bu gizli anahtarı elle girin:';

  @override
  String get mfaCodeHint => '6 haneli kod';

  @override
  String get mfaVerify => 'Doğrula';

  @override
  String get mfaChallengeTitle => 'Kodunuzu girin';

  @override
  String get mfaChallengeBody =>
      'Girişi tamamlamak için kimlik doğrulama uygulamanızdaki 6 haneli kodu girin.';

  @override
  String get mfaChallengeUnsupported =>
      'Bu hesap, Hutatsu\'nun burada tamamlayamayacağı bir giriş doğrulama yöntemi kullanıyor. Bu cihazda çıkış yapmak için iptal edin.';

  @override
  String get mfaInvalidCode =>
      'Bu kod kabul edilmedi. Kimlik doğrulama uygulamanızı denetleyip tekrar deneyin.';

  @override
  String get mfaMalformedCode => '6 haneli kodu girin.';

  @override
  String get mfaCooldown =>
      'Çok fazla kod denemesi. Daha sonra tekrar deneyin.';

  @override
  String get mfaNotEnabledOnServer =>
      'İki faktörlü kimlik doğrulama Hutatsu için henüz etkin değil. Önce Supabase panelinde açılmalıdır.';

  @override
  String get mfaGateBlocked =>
      'İki faktör ayarları bu profil için kullanılamıyor.';

  @override
  String get mfaUnavailable =>
      'Bu tamamlanamadı. Bağlantınızı denetleyip tekrar deneyin.';

  @override
  String get mfaAlreadyEnabled => 'İki faktörlü kimlik doğrulama zaten açık.';

  @override
  String get mfaNotEnabledOnAccount =>
      'İki faktörlü kimlik doğrulama bu hesap için açık değil.';

  @override
  String get mfaDisableBody =>
      'Parolanızı ve güncel bir kimlik doğrulama kodu girin. Yalnızca sağlayıcıyla giriş yapan hesapların parolası yoktur ve bunu burada kapatamaz.';

  @override
  String get mfaWrongPassword => 'Bu parola kabul edilmedi.';

  @override
  String get mfaEnableWarning =>
      'Doğrulamadan sonra diğer cihazların oturumu kapatılır ve her girişte kod istenir.';

  @override
  String get mfaCancelEnrollment => 'Kurulumu iptal et';

  @override
  String get statsShareBlocked =>
      'Bu profilin gizliliğini korumak için paylaşım şu anda kullanılamıyor.';

  @override
  String get aspectRatio => 'En-boy oranı';

  @override
  String get portrait => 'Dikey';

  @override
  String get controlSlotTop => 'Üst çubuk';

  @override
  String get controlSlotLeft => 'Sol taraf';

  @override
  String get controlSlotRight => 'Sağ taraf';

  @override
  String get controlSlotHidden => 'Gizli';

  @override
  String get settingsProfiles => 'Profiller';

  @override
  String settingsWatchingAs(String name) {
    return '$name olarak izleniyor';
  }

  @override
  String get settingsSignInToSync => 'Senkronize etmek için giriş yap';

  @override
  String get settingsTvRemoteControlSubtitle =>
      'Bu TV\'yi telefonunla kontrol et';

  @override
  String get settingsTvRemoteConnectSubtitle => 'TV\'ne bağlan';

  @override
  String get settingsLinkService => 'Bir hizmet bağla';

  @override
  String settingsTrackersConnected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count takipçi bağlı',
    );
    return '$_temp0';
  }

  @override
  String get settingsSourcePriority => 'Kaynak Önceliği';

  @override
  String get settingsSourcePrioritySubtitle =>
      'Auto Resolve\'un kaynakları deneme sırası';

  @override
  String get settingsThemeColour => 'Tema ve renk';

  @override
  String get settingsThemeColourSubtitle =>
      'Vurgu rengi, koyu mod ve yazı tipi';

  @override
  String get settingsAppFace => 'Simge, açılış ve afiş';

  @override
  String get settingsAppFaceSubtitle => 'Uygulamanın açılmadan önceki görünümü';

  @override
  String get settingsPosterCards => 'Afiş kartları';

  @override
  String get settingsPosterCardsSubtitle =>
      'Başlık kartlarının şekli ve etiketleri';

  @override
  String get settingsHomeRowsSubtitle =>
      'Ana sayfada hangi satırların göründüğü ve sıraları';

  @override
  String get settingsSearchStyle => 'Arama stili';

  @override
  String get settingsSearchStyleSubtitle =>
      'Arama için Klasik veya Yeni\'yi seç';

  @override
  String get settingsSearchStyleNew => 'Yeni';

  @override
  String get settingsSearchLayoutSubtitle =>
      'Farklı kaynaklardan sonuçların nasıl sıralandığı';

  @override
  String get settingsBatchDownloadStyleSubtitle =>
      'Bir grup bölüm alırken sayfanın görünümü';

  @override
  String get settingsHomeBanner => 'Ana sayfa afişi';

  @override
  String get settingsHomeBannerBlurb =>
      'Öne çıkan başlığın Ana sayfada nasıl göründüğü.';

  @override
  String get settingsHutatsuLogs => 'Hutatsu günlükleri';

  @override
  String get meteredPolicyTitle => 'Metered downloads';

  @override
  String get meteredPolicySubtitle =>
      'What manual downloads do on mobile data. Roaming always asks first; automatic downloads never use roaming.';

  @override
  String get meteredPolicyWarn => 'Ask first';

  @override
  String get meteredPolicyWifiOnly => 'Wi-Fi only';

  @override
  String get meteredPolicyAllow => 'Allow';

  @override
  String get meteredWarnTitle => 'Download on this connection?';

  @override
  String get meteredWarnBody =>
      'This connection is metered or could not be proven unmetered, so the download may use your data allowance.';

  @override
  String get roamingWarnBody =>
      'You appear to be roaming. Downloads while roaming can be expensive.';

  @override
  String get offlineWarnBody =>
      'You appear to be offline. The download will wait in the queue until a connection returns.';

  @override
  String get meteredDownloadAnyway => 'Download anyway';

  @override
  String get meteredWaitWifi => 'Wait for Wi-Fi';

  @override
  String offlineReadySummary(int ready, int attention) {
    return '$ready ready offline · $attention need attention';
  }

  @override
  String get echoLyricsEmpty =>
      'Henüz söz yok. Bu parça için bir .lrc dosyası içe aktar.';

  @override
  String get echoLyricsImport => '.lrc içe aktar';

  @override
  String get echoLyricsInvalid => 'Bu dosya söz olarak okunamadı.';

  @override
  String get echoLyricsPlain => 'Zamanlamasız sözler';

  @override
  String get echoLyricsBlocked => 'Bu parça için sözler kullanılamıyor.';

  @override
  String get echoLyricsNotSaved =>
      'Bu modda kaydedilmez: içe aktarılan sözler yalnızca bellekte kalır.';

  @override
  String get betaSeriesNotConfigured =>
      'BetaSeries is not configured in this build yet';

  @override
  String get spoilerShield => 'Spoiler kalkanı';

  @override
  String get spoilerShieldSubtitle =>
      'Henüz izlemediğin özetleri ve bölüm görsellerini bulanıklaştır; göstermek için dokun';

  @override
  String get spoilerHiddenTapToReveal => 'Spoiler gizli — göstermek için dokun';

  @override
  String get echoPersonalRadio => 'Kişisel radyo';

  @override
  String get portableExportFile => 'Açık biçimde dışa aktar (JSON + CSV)';

  @override
  String get portableExportSubtitle =>
      'Verileriniz her uygulamanın okuyabileceği düz tablolar olarak';

  @override
  String get portableExportTitle => 'Açık biçimde dışa aktarılsın mı?';

  @override
  String get portableExportWarning =>
      'Bu dosyalar şifreli DEĞİLDİR: ele geçiren kişi listenizi, geçmişinizi ve ayarlarınızı okuyabilir. Parolalar ve belirteçler dahil edilmez.';

  @override
  String portableExportSaved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count dışa aktarma dosyası Downloads/Hutatsu klasörüne kaydedildi.',
      one:
          '$count dışa aktarma dosyası Downloads/Hutatsu klasörüne kaydedildi.',
    );
    return '$_temp0';
  }

  @override
  String get humanErrorOffline =>
      'Bağlantı yok. İnternetinizi kontrol edip tekrar deneyin.';

  @override
  String get humanErrorTimeout =>
      'Çok uzun sürdü. Bağlantınızı kontrol edip tekrar deneyin.';

  @override
  String get humanErrorRateLimited =>
      'Şu anda çok fazla istek var. Bir süre bekleyip tekrar deneyin.';

  @override
  String get humanErrorBlocked =>
      'Bu kaynak isteği engelliyor. Tarayıcıda açın veya başka bir kaynak deneyin.';

  @override
  String get humanErrorNotFound =>
      'Bulunamadı. Bağlantıyı kontrol edin veya başka bir kaynak deneyin.';

  @override
  String get humanErrorServer =>
      'Kaynak sunucusunda bir sorun oluştu. Bir süre bekleyip tekrar deneyin.';

  @override
  String get humanErrorInvalid =>
      'Bu veriler okunamadı. Bağlantıyı kontrol edin veya başka bir kaynak deneyin.';

  @override
  String get humanErrorStorage =>
      'Hutatsu bu cihaza kaydedemedi. Alan açıp tekrar deneyin.';

  @override
  String get humanErrorUnknown =>
      'Bir şeyler ters gitti. Tekrar deneyin veya başka bir kaynak deneyin.';

  @override
  String get brightnessSwipe => 'Parlaklık kaydırma';

  @override
  String get volumeSwipe => 'Ses kaydırma';

  @override
  String get swapBrightnessVolumeSides =>
      'Parlaklık ve ses taraflarını değiştir';

  @override
  String get gestureSensitivity => 'Hareket hassasiyeti';

  @override
  String get gestureSensitivityLow => 'Düşük';

  @override
  String get gestureSensitivityNormal => 'Normal';

  @override
  String get gestureSensitivityHigh => 'Yüksek';

  @override
  String get modePresetTitle => 'Mode preset';

  @override
  String get detailOfflineTitle => 'Çevrimdışı — kayıtlı ayrıntılar';

  @override
  String detailOfflineBody(String saved) {
    return 'Kaydedildi $saved. Yeniden bağlanana kadar bölümler, kısımlar ve ilerleme güncel olmayabilir.';
  }

  @override
  String get detailOfflineJustNow => 'az önce';

  @override
  String detailOfflineMinutesAgo(int minutes) {
    return '$minutes dk önce';
  }

  @override
  String detailOfflineHoursAgo(int hours) {
    return '$hours sa önce';
  }

  @override
  String detailOfflineDaysAgo(int days) {
    return '$days g önce';
  }

  @override
  String get bulkSelect => 'Çoklu seçim';

  @override
  String get newSmartList => 'Yeni akıllı liste';

  @override
  String get smartListName => 'Akıllı liste adı';

  @override
  String get addToCategory => 'Kategoriye ekle';

  @override
  String bulkRemoveConfirm(int count) {
    return '$count başlık listenizden kaldırılsın mı?';
  }

  @override
  String get deleteSmartListConfirm =>
      'Bu akıllı liste silinsin mi? Başlıklarınız listenizde kalır.';

  @override
  String get music => 'Müzik';

  @override
  String get musicContinueListening => 'Dinlemeye devam et';

  @override
  String get musicFavorites => 'Favoriler';

  @override
  String get musicPlaylists => 'Çalma listelerin';

  @override
  String get musicCreatePlaylist => 'Çalma listesi oluştur';

  @override
  String get musicPlaylistName => 'Çalma listesi adı';

  @override
  String get musicAddToPlaylist => 'Çalma listesine ekle';

  @override
  String get musicNoSource =>
      'Henüz açık bir müzik kaynağı yok. Bu panoyu doldurmak için bir Echo dizini ekleyin ve bir müzik uzantısını açın.';

  @override
  String get musicManageSources => 'Kaynakları yönet';

  @override
  String get musicSearchHint => 'Şarkı, albüm, sanatçı veya çalma listesi';

  @override
  String get musicAll => 'Tümü';

  @override
  String get musicSongs => 'Şarkılar';

  @override
  String get musicEmptyFavorites =>
      'Henüz favori yok. Burada tutmak için bir şarkıdaki kalbe dokunun.';

  @override
  String get musicEmptyHistory =>
      'Henüz hiçbir şey çalınmadı. Çaldığınız şarkılar burada görünecek.';

  @override
  String get musicEmptyPlaylists =>
      'Henüz çalma listesi yok. Bir tane oluşturun ve aramadan şarkı ekleyin.';

  @override
  String get musicDownloadsNote =>
      'Henüz indirme yok. Bir LibriVox sesli kitabını menüsünden indirin, bölümleri çevrimdışı dinlemek için burada yaşasın.';

  @override
  String get musicDownloadUnavailable => 'İndir (henüz etkin değil)';

  @override
  String get musicClearHistory => 'Temizle';

  @override
  String get parentalControlsTitle => 'Parental controls';

  @override
  String get parentalControlsSubtitle =>
      'Local limits per profile, off until a parent turns them on';

  @override
  String get parentalControlsBlurb =>
      'Stored only on this device and off until a parent turns them on for a profile. Downloads and extension installs are enforced now; watch-time enforcement in the player and reader is not wired yet.';

  @override
  String get parentalAdminBlocked =>
      'Only a loaded adult profile can change parental controls. Kids profiles, incognito, the guest bucket, and a profile that has not loaded yet are blocked.';

  @override
  String get parentalKidsProfile => 'Kids profile';

  @override
  String get parentalNoPinWarning =>
      'No parent PIN is set for this profile yet. Anyone on an adult profile could change these settings.';

  @override
  String get parentalDailyLimit => 'Daily limit';

  @override
  String get parentalDailyLimitHint =>
      'Minutes per day. Zero is a real cap: nothing today. Removing the limit means no cap.';

  @override
  String get parentalMinutesPerDay => 'minutes per day';

  @override
  String get parentalNoLimit => 'No limit';

  @override
  String get parentalRemoveLimit => 'Remove limit';

  @override
  String get parentalWindow => 'Allowed hours';

  @override
  String get parentalWindowHint =>
      'Start and end as HH:MM. A window may wrap past midnight. Start and end cannot be the same.';

  @override
  String get parentalWindowStart => 'Start';

  @override
  String get parentalWindowEnd => 'End';

  @override
  String get parentalWindowAnyTime => 'Any time';

  @override
  String get parentalRemoveWindow => 'Remove window';

  @override
  String get parentalWhitelist => 'Whitelist only';

  @override
  String get parentalWhitelistSubtitle =>
      'Only whitelisted titles may be watched or downloaded. An empty whitelist blocks everything.';

  @override
  String get parentalWhitelistTitles => 'Titles';

  @override
  String get parentalWhitelistSources => 'Sources';

  @override
  String get parentalAgeGate => 'Age gate';

  @override
  String get parentalNoAgeGate => 'No age gate';

  @override
  String get parentalAgeAll => 'All ages only';

  @override
  String get parentalAgeUpTo => 'Up to age';

  @override
  String get parentalBlockDownloads => 'Block downloads';

  @override
  String get parentalBlockExtensions => 'Block extension installs';

  @override
  String get parentalReport => 'Local activity report';

  @override
  String get parentalReportSubtitle =>
      'Counts only, stored on this device. No titles, nothing sent anywhere.';

  @override
  String get parentalReportEmpty => 'No report days yet.';

  @override
  String get parentalReportSessions => 'sessions';

  @override
  String get parentalReportBlocked => 'blocked';

  @override
  String get parentalPin => 'Parent PIN';

  @override
  String get parentalPinSet => 'Set parent PIN';

  @override
  String get parentalPinChange => 'Change parent PIN';

  @override
  String get parentalPinEnter => 'Enter parent PIN';

  @override
  String get parentalPinUnlock => 'Unlock';

  @override
  String get parentalPinRequired =>
      'A parent PIN protects this profile\'s settings. Enter it to view or change them.';

  @override
  String get parentalPinFormat => 'Use a 4- or 6-digit PIN.';

  @override
  String get parentalPinLocked =>
      'The parent PIN is locked or unreadable. These settings stay locked.';

  @override
  String get parentalInvalidValue =>
      'That value is not valid. Nothing was changed.';

  @override
  String get parentalReasonIdentity => 'profile not loaded';

  @override
  String get parentalReasonWindow => 'outside allowed hours';

  @override
  String get parentalReasonDailyLimit => 'daily limit reached';

  @override
  String get parentalReasonAgeGate => 'age gate';

  @override
  String get parentalReasonWhitelist => 'not whitelisted';

  @override
  String get parentalReasonDownloads => 'downloads blocked';

  @override
  String get parentalReasonExtensions => 'extensions blocked';

  @override
  String notificationsUnread(int count) {
    return 'Bildirimler, $count okunmamış';
  }

  @override
  String get markRead => 'Okundu işaretle';

  @override
  String get inboxDownloadDone => 'İndirme tamamlandı';

  @override
  String get inboxDownloadFailed => 'İndirme başarısız';

  @override
  String inboxExtensionsUpdatedBody(int updated, int deferred) {
    return '$updated güncellendi · $deferred Kaynaklar\'da onay bekliyor';
  }

  @override
  String get inboxPrivateHidden => 'Bildirimler bu modda gizli.';

  @override
  String get syncCenterTitle => 'Senkronizasyon';

  @override
  String get syncCenterTileHint => 'Senkronizasyon durumu ve çakışmalar';

  @override
  String get syncCenterThisDevice => 'Bu cihaz';

  @override
  String get syncCenterOtherDevices => 'Diğer cihazlar';

  @override
  String get syncCenterOtherDevicesBody =>
      'Diğer cihazlar bu uygulamada kayıtlı olmadığı için burada listelenemez. Başka bir cihazın değişiklikleri aşağıda çakışma olarak görünür veya o cihaz senkronize olurken profil kilidini tutar.';

  @override
  String get syncCenterLastSyncNever => 'Bu cihazda henüz senkronize edilmedi';

  @override
  String syncCenterLastSync(String time) {
    return 'Son senkronizasyon $time';
  }

  @override
  String syncCenterPending(int count) {
    return '$count senkronizasyon bekliyor';
  }

  @override
  String syncCenterConflicts(int count) {
    return 'Çakışmalar ($count)';
  }

  @override
  String get syncCenterUpToDate => 'Her şey senkronize';

  @override
  String get syncCenterSyncNow => 'Şimdi senkronize et';

  @override
  String get syncCenterSyncing => 'Senkronize ediliyor…';

  @override
  String get syncCenterPausedKids =>
      'Çocuk profilleri için senkronizasyon duraklatıldı.';

  @override
  String get syncCenterPausedIncognito =>
      'Gizli mod açıkken senkronizasyon kapalıdır. Gizli modda hiçbir şey senkronize edilmez.';

  @override
  String get syncCenterPausedGuest =>
      'Misafir kullanımı için senkronizasyon duraklatıldı. Senkronize etmek için giriş yapın.';

  @override
  String get syncCenterPausedIdentity =>
      'Profiliniz yüklenene kadar senkronizasyon duraklatıldı.';

  @override
  String get syncCenterPausedSignIn =>
      'Cihazlar arasında senkronize etmek için giriş yapın.';

  @override
  String get syncCenterUnavailable => 'Senkronizasyon şu anda kullanılamıyor.';

  @override
  String get syncCenterNoConflicts =>
      'Çakışma yok. Bu cihazla çakışan başka cihaz değişiklikleri seçmeniz için burada görünür.';

  @override
  String get syncCenterConflictTitle => 'Çakışmayı çöz';

  @override
  String get syncCenterConflictBody =>
      'Bu öğe hem bu cihazda hem başka bir cihazda değişti. Hiçbir sürümün üzerine yazılmadı.';

  @override
  String get syncCenterKeepThisDevice => 'Bu cihazın sürümünü koru';

  @override
  String get syncCenterKeepOtherDevice => 'Diğer cihazın sürümünü koru';

  @override
  String get syncCenterConfirmKeepThis =>
      'Bu cihazın sürümü, senkronizasyonda diğer cihazın sürümünün yerini alacak.';

  @override
  String get syncCenterConfirmKeepOther =>
      'Diğer cihazın sürümü kalır, bu cihazın değişikliği atılır.';

  @override
  String get syncCenterDeleted => 'silindi';

  @override
  String get syncCenterEdited => 'düzenlendi';

  @override
  String syncCenterServerVersion(int version) {
    return 'sürüm $version';
  }

  @override
  String syncCenterDetected(String time) {
    return 'tespit $time';
  }

  @override
  String get syncCenterLeaseHeld =>
      'Bir profil başka cihazda kullanılıyor; bazı değişiklikler bekliyor.';

  @override
  String get syncCenterErrorGeneric =>
      'Son senkronizasyon tamamlanmadı. Değişiklikler bu cihazda kuyrukta kalır.';

  @override
  String get syncCollectionReadingHistory => 'Okuma geçmişi';

  @override
  String get syncCollectionSeriesGroups => 'Seri grupları';

  @override
  String get syncCollectionSubscriptions => 'Abonelikler';

  @override
  String get syncCollectionBackup => 'Yedek';

  @override
  String get accessibilityTitle => 'Erişilebilirlik';

  @override
  String get accessibilitySubtitle =>
      'Yazı boyutu, kontrast, hareket ve altyazı';

  @override
  String get accessibilityBlurb =>
      'Her değişikliği önce önizlemede deneyin. Uygula’ya dokunup onaylayana kadar hiçbir şey değişmez; İptal taslağı atar.';

  @override
  String get accessibilityPreview => 'Önizleme';

  @override
  String get accessibilityPreviewSample =>
      'Hızlı kahverengi tilki tembel köpeğin üzerinden atlar';

  @override
  String get accessibilityFontSize => 'Yazı boyutu';

  @override
  String get accessibilityFontSizeHint =>
      'Sistem yazı boyutuna ek uygulama yazı boyutu';

  @override
  String get accessibilityHighContrast => 'Yüksek kontrast';

  @override
  String get accessibilityHighContrastHint =>
      'Daha güçlü ikincil metin ve ayırıcılar';

  @override
  String get accessibilityReduceMotion => 'Hareketi azalt';

  @override
  String get accessibilityReduceMotionHint =>
      'Liste animasyonlarını ve diğer hareketi kapat';

  @override
  String get accessibilitySubtitleSize => 'Altyazı boyutu';

  @override
  String get accessibilitySubtitleSizeHint =>
      'Oynatıcıda altyazı metin boyutu; tam stil oynatıcıda kalır';

  @override
  String get accessibilityConfirmTitle => 'Bu değişiklikler uygulansın mı?';

  @override
  String get accessibilityConfirmBody =>
      'Bu erişilebilirlik ayarları bu cihazda saklanacak.';

  @override
  String get accessibilityConfirmSessionBody =>
      'Gizli mod açık, bu yüzden bu ayarlar yalnızca bu oturum için geçerli ve saklanmaz.';

  @override
  String get accessibilityBlocked =>
      'Erişilebilirlik ayarlarını yalnızca yüklenmiş bir yetişkin profili değiştirebilir. Çocuk profilleri ve henüz yüklenmemiş profil engellidir.';

  @override
  String get accessibilitySessionOnly =>
      'Gizli mod açık: değişiklikler yalnızca bu oturum için, saklanmaz.';

  @override
  String get accessibilitySaved => 'Erişilebilirlik ayarları saklandı';

  @override
  String get accessibilitySessionApplied => 'Yalnızca bu oturum için uygulandı';

  @override
  String get accessibilityUnsaved =>
      'Kaydedilmemiş değişiklikler — uygulayana kadar yalnızca önizleme';

  @override
  String get dataSaver => 'Veri Tasarrufu';

  @override
  String get dataSaverSubtitle =>
      'Tek düğme her yerde veri kullanımını sınırlar';

  @override
  String get dataSaverBlurb =>
      'Veri Tasarrufu açıkken Hutatsu aşağıdaki her yüzeyde daha az veri harcar. Kaydedilmiş ayarların değişmez — kapatmak onları aynen geri getirir.';

  @override
  String get dataSaverEffectQuality =>
      'Otomatik yayın kalitesi 480p ile sınırlı';

  @override
  String get dataSaverEffectPrefetch =>
      'Detay sayfalarında spekülatif ön yükleme yok';

  @override
  String get dataSaverEffectImages => 'Posterler ve arka planlar bir boy küçük';

  @override
  String get dataSaverEffectDownloads =>
      'Akıllı indirmeler ve torrentler Wi-Fi bekler';

  @override
  String get dataSaverEffectTrailer => 'Detay fragmanları otomatik oynamaz';

  @override
  String get dataSaverManualNote =>
      'Oynatıcıda elle daha yüksek kalite seçmek hâlâ çalışır — yalnızca otomatik seçimler sınırlanır.';

  @override
  String get scheduleExportFailed => 'Takvim bu cihazda dışa aktarılamadı.';

  @override
  String get managedExtensionsChangelog => 'Değişiklik günlüğü';

  @override
  String get echoLyricsTranslate => 'Çeviri';

  @override
  String get echoLyricsOffset => 'Kaydırma';

  @override
  String get echoLyricsTranslateFailed =>
      'Bu sözler için çeviri kullanılamıyor.';

  @override
  String get audioEq => 'Ses EQ';

  @override
  String get audioEqPresetFlat => 'Düz';

  @override
  String get audioEqPresetDialog => 'Diyalog';

  @override
  String get audioEqPresetBass => 'Bas';

  @override
  String get audioEqPresetDetail => 'Detay';

  @override
  String get audioEqPresetNight => 'Gece';

  @override
  String audioEqToast(String preset) {
    return 'Ses EQ: $preset';
  }

  @override
  String get haptics => 'Titreşim';

  @override
  String get hapticIntensityLight => 'Hafif';

  @override
  String get hapticIntensityFull => 'Tam';

  @override
  String get spoilerShieldUnavailableSubtitle =>
      'Profilin yüklenmeden kullanılamaz.';

  @override
  String get spoilerShieldReveal => 'Spoilerı göstermek için dokun';

  @override
  String get modeIndicatorOffline => 'Çevrimdışı';

  @override
  String get themeAndColour => 'Tema ve renk';

  @override
  String get backgroundColour => 'Arka plan rengi';

  @override
  String get backgroundColourSubtitle =>
      'Her ekranın arkasında; açıkken Ana Sayfa ve Ayrıntılar uyarlanabilir tonu kullanır. Okunaklı metin için koyu kalır';

  @override
  String get adaptiveColour => 'Uyarlanabilir renk';

  @override
  String get adaptiveColourSubtitle =>
      'Ana Sayfa ve Ayrıntılar arka planını poster rengiyle boyar';

  @override
  String get posterAccent => 'Poster vurgusu';

  @override
  String get posterAccentSubtitle =>
      'Vurgu rengi Ana Sayfa ve Ayrıntıda posteri izler. Kapalı, seçtiğiniz rengi korur. TV, Çocuk profilleri veya gizli modda kullanılmaz.';

  @override
  String get titleArtwork => 'Başlık görseli';

  @override
  String get titleArtworkSubtitle =>
      'Ayrıntılarda düz metin yerine resmi başlık logosunu göster';

  @override
  String get appFont => 'Uygulama yazı tipi';

  @override
  String get appFontSubtitle => 'Uygulamadaki her şey bu yazı tipiyle çizilir';

  @override
  String get behaviour => 'Davranış';

  @override
  String get reverseEpisodeListAlwaysOn =>
      'Bölüm listesini her zaman ters çevir';

  @override
  String get reverseEpisodeListSubtitle =>
      'Her ayrıntı ekranı en yeni önce açılır; liste düğmesi o ziyarette yine ters çevirir';

  @override
  String get hapticFeedback => 'Dokunsal geri bildirim';

  @override
  String get hapticFeedbackSubtitle =>
      'Dokunma ve hareketlerde küçük titreşimler; Çocuk profilinde veya gizli modda asla';

  @override
  String get turnOffPureBlackBackgroundFirst =>
      'Önce saf siyah arka planı kapatın';

  @override
  String backgroundColourPreview(String hueName) {
    return '$hueName · önizleme';
  }

  @override
  String get colourOrange => 'Turuncu';

  @override
  String get colourLime => 'Limon yeşili';

  @override
  String get colourTeal => 'Deniz yeşili';

  @override
  String get colourCyan => 'Camgöbeği';

  @override
  String get colourAzure => 'Gök mavisi';

  @override
  String get colourBlue => 'Mavi';

  @override
  String get colourIndigo => 'Çivit';

  @override
  String get colourViolet => 'Menekşe';

  @override
  String get colourMagenta => 'Macenta';

  @override
  String get colourMuted => 'Soluk';

  @override
  String get colourSoft => 'Yumuşak';

  @override
  String get colourRich => 'Zengin';

  @override
  String get colourFull => 'Tam';

  @override
  String get colourDim => 'Kısık';

  @override
  String get colourDeep => 'Derin';

  @override
  String get colourMax => 'Maks.';

  @override
  String get systemDefaultFontSubtitle => 'Telefonunuzun varsayılan yazı tipi';

  @override
  String get fontPreviewSubtitle => 'Anime, film ve diziler izleyin';

  @override
  String get downloadsOnFirstUse => 'İlk kullanımda indirilir';

  @override
  String get fontDownloadFailed =>
      'Yazı tipi indirilemedi — hâlâ çevrimiçi misiniz?';

  @override
  String get posterCardsTitle => 'Poster kartları';

  @override
  String get posterCardsSubtitle => 'Başlık kartlarının şekli ve etiketleri';

  @override
  String get posterCardShape => 'Şekil';

  @override
  String get posterCardPortrait => 'Dikey';

  @override
  String get posterCardLandscape => 'Yatay';

  @override
  String get posterCardLandscapeNote =>
      'Yatay, varsa arka plan görseli kullanır. Yoksa posterin tamamı kırpılmadan gösterilir.';

  @override
  String get posterCardSizeSection => 'Boyut';

  @override
  String get posterPortraitCardSize => 'Dikey kart boyutu';

  @override
  String get posterLandscapeCardSize => 'Yatay kart boyutu';

  @override
  String get posterCardSizeNote =>
      'Kart boyutu uygulamadaki tüm poster satırları ve ızgaraları için geçerlidir.';

  @override
  String get posterCardTitleSection => 'Başlık';

  @override
  String get posterTitlePlacement => 'Başlık konumu';

  @override
  String get posterTitlePlacementAutomatic => 'Otomatik';

  @override
  String get posterTitlePlacementInside => 'Görselin içinde';

  @override
  String get posterTitlePlacementBelow => 'Görselin altında';

  @override
  String get posterCardTitleArtwork => 'Başlık görseli';

  @override
  String get posterCardTitleArtworkSubtitle =>
      'Varsa gerçek logoyu kullan; yoksa metni göster';

  @override
  String get posterCardLabels => 'Etiketler';

  @override
  String get posterSourceReportedSubtitle => 'Kaynak bildirdiğinde gösterilir';

  @override
  String get posterSubDubBadge => 'Altyazı / dublaj';

  @override
  String get posterScoreBadgeSubtitle => 'Varsa katalog puanı';

  @override
  String get posterGenreBadgeSubtitle => 'Kullanılabilir ilk tür';

  @override
  String get posterGenreLandscapeOnlySubtitle =>
      'Yalnızca yatay kartlarda kullanılabilir';

  @override
  String get posterAdultBadge => '18+ derecelendirmesi';

  @override
  String get posterAdultBadgeSubtitle =>
      'Yalnızca açıkça yetişkin olarak işaretlenen başlıklar için';

  @override
  String get posterWatchProgressBadge => 'İzleme ilerlemesi';

  @override
  String get posterWatchProgressBadgeSubtitle =>
      'Yalnızca takipçiniz izlenen sayıyı sağladığında';

  @override
  String get posterCardSizeSmall => 'Küçük';

  @override
  String get posterCardSizeLarge => 'Büyük';

  @override
  String get modeKids => 'Çocuklar';

  @override
  String get modeKidsActive => 'Çocuk modu açık';

  @override
  String get modeOffline => 'Çevrimdışı';

  @override
  String get modeOfflineActive => 'Çevrimdışı, internet bağlantısı yok';

  @override
  String get coachMarkGotIt => 'Anladım';

  @override
  String get coachMarksSetting => 'Özellik ipuçları';

  @override
  String get coachMarksSettingSubtitle =>
      'Bir özellik ilk kez göründüğünde tek seferlik ipuçları göster';

  @override
  String get coachMarkSettingsSearchTitle => 'Her ayarı hızlıca bul';

  @override
  String get coachMarkSettingsSearchBody =>
      'Tüm bölümleri gezmek yerine yukarıdaki aramaya yazarak doğrudan bir ayara git.';

  @override
  String get coachMarkDownloadsTitle => 'İndirdiklerin burada';

  @override
  String get coachMarkDownloadsBody =>
      'İndirdiğin bölümler ve kısımlar burada görünür ve çevrimdışı oynatılır. Bölümlerini yönetmek için bir başlık aç.';

  @override
  String get globalCatalog => 'Küresel katalog';

  @override
  String get globalCatalogUnavailable => 'Küresel kataloğa ulaşılamadı.';

  @override
  String get detailEpisodeSourceMatrixTitle =>
      'Bölüm × kaynak kullanılabilirliği';

  @override
  String get detailEpisodeSourceMatrixNote =>
      'Kaynaklar, bir bölüm çözüldükten veya indirildikten sonra görünür. Kontrol edilmemiş bölümler bilinmiyor demektir, kullanılamıyor demek değildir; bir kaynağın çözülmüş listede olmaması, bölüme sahip olmadığının kanıtı değildir.';

  @override
  String get detailEpisodeSourceAvailable => 'Kullanılabilir';

  @override
  String get detailEpisodeSourceNotInResolve => 'Çözülmüş listede yok';

  @override
  String get detailEpisodeSourceUnknown => 'Bilinmiyor';

  @override
  String get detailEpisodeSourceSubtitle => 'Altyazılar';

  @override
  String get detailEpisodeSourceSubtitleUnknown => 'bilinmiyor';

  @override
  String get detailEpisodeSourceSubtitleNone => 'bu kaynakta yok';

  @override
  String get detailEpisodeSourceAudioUnknown => 'bilinmiyor';

  @override
  String detailEpisodeSourceUnknownEpisodes(int count) {
    return '$count bölüm henüz kontrol edilmedi';
  }

  @override
  String detailEpisodeSourceMoreSources(int count) {
    return '$count bilinen kaynak daha gösterilmiyor';
  }

  @override
  String get localLibraryTitle => 'Yerel kitaplık';

  @override
  String get localLibrarySubtitle => 'Bu cihazdaki EPUB, CBZ ve PDF dosyaları';

  @override
  String get localLibraryImport => 'Kitap içe aktar';

  @override
  String get localLibraryEmpty =>
      'Henüz yerel kitap yok. EPUB, CBZ veya PDF dosyası içe aktarın.';

  @override
  String get localLibraryGateClosed =>
      'Yerel kitaplık bu profil için şu anda kullanılamıyor.';

  @override
  String localLibraryNoReader(String format) {
    return '$format için henüz okuyucu yok. Dosya yerel kitaplığınızda kalır.';
  }

  @override
  String get localLibraryDeleteTitle => 'Bu kitap silinsin mi?';

  @override
  String get localLibraryDeleteBody =>
      'İçe aktarılan dosya bu cihazdan kaldırılacak.';

  @override
  String get localLibraryDeleteFailed => 'Bu kitap silinemedi.';

  @override
  String get localLibraryImportFailed => 'Bu dosya içe aktarılamadı.';

  @override
  String get localLibraryImported => 'Kitap içe aktarıldı';

  @override
  String get localLibraryAlreadyPresent =>
      'Bu kitap zaten yerel kitaplığınızda.';

  @override
  String get localLibraryOpenFailed => 'Bu kitap açılamadı.';

  @override
  String get subtitleStyleLocked =>
      'Altyazı stili; Çocuk profilleri, gizli mod veya profiliniz yüklenirken kilitlidir.';

  @override
  String get supportSubtitle =>
      'Bir sorun bildirin ve tam olarak neyin gönderileceğini önizleyin. Onayınız olmadan bu cihazdan hiçbir şey ayrılmaz.';

  @override
  String get supportCategory => 'Kategori';

  @override
  String get supportCategoryBug => 'Hata';

  @override
  String get supportCategoryCrash => 'Çökme';

  @override
  String get supportCategoryPlayback => 'Oynatma';

  @override
  String get supportCategoryReader => 'Okuyucu';

  @override
  String get supportCategoryOther => 'Diğer';

  @override
  String get supportNote => 'Ne oldu?';

  @override
  String get supportNoteHint =>
      'Sorunu ve bunun yerine ne beklediğinizi açıklayın.';

  @override
  String get supportContextTitle => 'Gönderilecek bağlam';

  @override
  String get supportIncludeLogs => 'Tanılama günlüğünü ekle';

  @override
  String get supportIncludeLogsBody =>
      'Sorunun yeniden üretilebilmesi için uygulama günlüğünü ve yukarıdaki bağlamı ekleyin. Gizli bilgiler gönderilmeden önce gizlenir.';

  @override
  String get supportSend => 'Raporu gönder';

  @override
  String get supportShareText => 'Metin olarak paylaş';

  @override
  String supportCooldown(int seconds) {
    return '$seconds sn bekleyin';
  }

  @override
  String get crashReportsBody => 'Anonim çökme raporları gönder';

  @override
  String get statsStreakToggle => 'Seriyi göster';

  @override
  String get statsStreakToggleHint =>
      'Seriyi gizlemek kaydı durdurmaz ve geçmişi silmez. Gerçek sayıyı görmek için tekrar açın.';

  @override
  String get becauseYouLessLikeThis => 'Bunun gibi daha az';

  @override
  String get becauseYouLessLikeThisDone =>
      'Anlaşıldı — bunun gibi daha az göstereceğiz.';

  @override
  String get scheduleViewList => 'Liste';

  @override
  String get scheduleViewCalendar => 'Takvim';

  @override
  String get scheduleWeekPrevious => 'Önceki hafta';

  @override
  String get scheduleWeekNext => 'Sonraki hafta';

  @override
  String get scheduleWeekCurrent => 'Bu hafta';

  @override
  String get scheduleCalendarEmptyDay => 'Takip edilen bölüm yok';

  @override
  String get scheduleCalendarEmptyWeek => 'Bu hafta takip edilen bölüm yok';

  @override
  String get scheduleCalendarHidden =>
      'Haftalık takvim Çocuk ve gizli profillerde gizlidir.';

  @override
  String get schedulePartialAiring =>
      'Bazı yayınlar yüklenemedi — bu liste eksik olabilir.';

  @override
  String get modeIndicatorKids => 'Çocuk';

  @override
  String get emailRequired => 'E-posta gerekli';

  @override
  String get invalidEmail => 'Geçerli bir e-posta adresi girin';

  @override
  String get passwordRequired => 'Şifre gerekli';

  @override
  String get nameRequired => 'Ad gerekli';

  @override
  String get passwordWeak => 'Zayıf';

  @override
  String get passwordFair => 'Orta';

  @override
  String get passwordStrong => 'Güçlü';

  @override
  String get passwordVeryStrong => 'Çok güçlü';

  @override
  String get navStyleSection => 'Gezinme stili';

  @override
  String get navStyleDock => 'Dock';

  @override
  String get navStyleLiquidGlass => 'Sıvı cam';

  @override
  String get navGlassQualitySection => 'Cam kalitesi';

  @override
  String get navGlassQualityPremium => 'Premium';

  @override
  String get navGlassQualityStandard => 'Standart';

  @override
  String get navGlassQualityPremiumSubtitle => 'En ayrıntılı cam efekti';

  @override
  String get navGlassQualityStandardSubtitle =>
      'Daha akıcı kaydırma için daha hafif efekt';

  @override
  String get navGlassBlurBackground => 'Arka planı bulanıklaştır';

  @override
  String get navGlassBlurBackgroundSubtitle =>
      'Sıvı gezinme çubuğunun arkasındaki görseli yumuşatır';

  @override
  String get navLiquidBehavior => 'Gezinme davranışı';

  @override
  String get navKeepExpanded => 'Gezinmeyi genişletilmiş tut';

  @override
  String get navKeepExpandedSubtitle =>
      'Kaydırırken sekmeleri ve etiketleri görünür tut';

  @override
  String get navNavbarVisibility => 'Gezinme çubuğu görünürlüğü';

  @override
  String get navVisibilityOffDefault => 'Kapalı (varsayılan)';

  @override
  String get navVisibilityOff => 'Kapalı';

  @override
  String get navVisibilitySubtitle =>
      'Daha net simgeler için tüm cam arka planı karartır.';

  @override
  String get navChangeContentMode => 'İçerik modunu değiştir';

  @override
  String get navGlassTint => 'Cam tonu';

  @override
  String get navGlassTintSubtitle =>
      'Sekme çubuğunu ve mod düğmesini birlikte ayarla.';

  @override
  String get navGlassTintWhite => 'Beyaz';

  @override
  String get navGlassTintBlack => 'Siyah';

  @override
  String navGlassTintBlackPercent(int percent) {
    return '%$percent siyah ton';
  }

  @override
  String get downloadQueueTitle => 'İndirme kuyruğu';

  @override
  String get downloadQueueDragPriority => 'Önceliği ayarlamak için sürükleyin';

  @override
  String get downloadQueueWaitingWifi => 'Wi-Fi bekleniyor (kotalı bağlantı)';

  @override
  String get downloadQueueQueued => 'Kuyrukta';

  @override
  String get downloadQueueFailedNoReason =>
      'İndirme başarısız oldu. Neden kaydedilmedi.';

  @override
  String downloadQueueSpaceDownloaded(String size) {
    return 'İndirildi $size';
  }

  @override
  String downloadQueueSpaceNeedsMore(String size) {
    return 'kuyruk yaklaşık $size daha istiyor';
  }

  @override
  String downloadQueueUnknownSizeQueued(int count) {
    return '$count kuyrukta, boyut bilinmiyor';
  }

  @override
  String downloadQueueUnknownSizeDownloaded(int count) {
    return '$count indirildi, boyut bilinmiyor';
  }

  @override
  String get downloadQueueBlockedIdentity =>
      'Profiliniz yüklenene kadar indirme kuyruğu kullanılamaz.';

  @override
  String get downloadQueueBlockedIncognito =>
      'Gizli mod açıkken indirme kuyruğu kullanılamaz.';

  @override
  String get readerBookmarksNotes => 'Yer işaretleri ve notlar';

  @override
  String get readerMarksSessionOnly =>
      'Yalnızca bu oturum — hiçbir şey kaydedilmez.';

  @override
  String get readerMarksEmpty => 'Bu bölümde henüz işaretli sayfa yok.';

  @override
  String readerMarkPage(int page) {
    return 'Sayfa $page';
  }

  @override
  String get readerMarkEditNote => 'Notu düzenle';

  @override
  String get readerMarkRemove => 'İşareti kaldır';

  @override
  String readerMarkNoteOnPage(int page) {
    return 'Sayfa $page için not';
  }

  @override
  String get readerBookmarkPage => 'Sayfayı işaretle';

  @override
  String get readerRemovePageBookmark => 'Sayfa işaretini kaldır';

  @override
  String readerMarkNoteTitle(int page) {
    return 'Not · sayfa $page';
  }

  @override
  String get readerMarkNoteHint => 'Bu sayfa için bir not yazın';

  @override
  String get onboardingReplay => 'Replay onboarding';

  @override
  String get onboardingYouAreSignedIn => 'You are signed in';

  @override
  String get onboardingContinueWithoutAccount => 'Continue without account';

  @override
  String get onboardingContinueWithoutAccountBody =>
      'Your data will only be stored on this phone. An account syncs My List and history across devices.';

  @override
  String get onboardingMakeItYours => 'Make it yours';

  @override
  String onboardingPersonalIntro(int max) {
    return 'Pick up to $max genres and Home will keep a rail for them. Already track your list somewhere? Connect that account and bring your own list with you.';
  }

  @override
  String onboardingPickGenresHint(int max) {
    return 'Pick up to $max genres.';
  }

  @override
  String get onboardingBringYourList => 'Bring your list';

  @override
  String get onboardingBringYourListBody =>
      'Only your own list is read, private entries are skipped, and nothing already in My List is overwritten.';

  @override
  String get onboardingImportMyList => 'Import my list';

  @override
  String get onboardingSkipForNow => 'Skip for now';

  @override
  String get onboardingBlockIncognito =>
      'Incognito is on, so nothing personal is saved or imported. You can set this up later from Settings.';

  @override
  String get onboardingBlockIdentityLoading =>
      'Your profile is still loading, so personal setup is paused for a moment. Continue now and set it up later from Settings.';

  @override
  String get onboardingBlockNeedsAccount =>
      'Importing into My List needs a Hutatsu account. Genre picks still work without one.';

  @override
  String get onboardingImportEmpty =>
      'Nothing was imported: the list was empty, or it could not be read. You can try again later.';

  @override
  String onboardingImportAdded(int count) {
    return '$count added to My List';
  }

  @override
  String onboardingImportAlreadyThere(int count) {
    return '$count already there';
  }

  @override
  String onboardingImportPrivateSkipped(int count) {
    return '$count private entries skipped';
  }

  @override
  String onboardingImportLeftForLater(int count) {
    return '$count left for a later import (newest first)';
  }

  @override
  String onboardingImportFailed(int count) {
    return '$count failed';
  }

  @override
  String get onboardingImportStoppedEarly =>
      'stopped early — nothing else was touched';

  @override
  String get profileTurnOffWhoWatchingTitle => '“Kim izliyor?” kapatılsın mı?';

  @override
  String get profileTurnOffWhoWatchingBody =>
      'Uygulama doğrudan etkin profille açılır; açılışta PIN istenmez. Uygulama içinde profil değiştirirken profil PIN’leri etkin kalır.';

  @override
  String get profileDeleteTitle => 'Profil silinsin mi?';

  @override
  String profileDeleteBody(String name) {
    return '$name ile kayıtlı listeleri ve ilerlemesi bu hesaptan silinsin mi?';
  }

  @override
  String profileRecoveryTitle(String name) {
    return '$name yalnızca bu telefonda';
  }

  @override
  String get profileRecoveryBody =>
      'Bu profil bulut senkronizasyonunda yok. Çevrimdışı oluşturulmuş veya başka bir cihazda silinmiş olabilir. Yalnızca tüm cihazlarında olmasını istiyorsan geri yükle. Yerel verileri her durumda güvende.';

  @override
  String get profileDontAskAgain => 'Bir daha sorma';

  @override
  String get profileRestoreToCloud => 'Buluta geri yükle';

  @override
  String get profileRestoreFailed =>
      'Profil geri yüklenemedi. Daha sonra tekrar dene.';

  @override
  String get profileWhoWatching => 'Kim izliyor?';

  @override
  String get profilePickUpLeftOff => 'Kaldığın yerden devam et.';

  @override
  String profileReadyNextWatch(String name) {
    return 'Sıradaki izlemeye hazır mısın, $name?';
  }

  @override
  String get profileChooseWhoWatching =>
      'Kimin izlediğini seç. Her profil kendi listesini ve ilerlemesini korur.';

  @override
  String get profileAskWhoOnLaunch => 'Açılışta kimin izlediğini sor';

  @override
  String get profileAskWhoOnLaunchSubtitle =>
      'Kapalıyken, PIN\'i olsa bile doğrudan aktif profili açar.';

  @override
  String get profileAskOnLaunch => 'Açılışta sor';

  @override
  String get profileAskOnLaunchSubtitle =>
      'Uygulama açıldığında profil seçiciyi göster.';

  @override
  String get profileCreateAnother => 'Bu hesapta başka bir profil oluştur';

  @override
  String profileMaxReachedCount(int max) {
    return 'Maksimum $max profile ulaşıldı';
  }

  @override
  String get profileMaxReached => 'Maksimum profile ulaşıldı';

  @override
  String get profileManageProfiles => 'Profilleri yönet';

  @override
  String get profileOtherProfiles => 'Diğer profiller';

  @override
  String get profileCurrentProfile => 'Geçerli profil';

  @override
  String get profileSwitchProfileAction => 'Profil değiştir';

  @override
  String profileRecover(String name) {
    return '$name profilini kurtar';
  }

  @override
  String get profileAvailableDeviceOnly => 'Yalnızca bu cihazda kullanılabilir';

  @override
  String get profileLockedProfile => 'Kilitli profil';

  @override
  String profileSelectProfile(String name) {
    return '$name profilini seç';
  }

  @override
  String profileEditNamed(String name) {
    return '$name profilini düzenle';
  }

  @override
  String profileDeleteNamed(String name) {
    return '$name profilini sil';
  }

  @override
  String get profileDefaultProfile => 'Varsayılan profil';

  @override
  String get profileLockSaveRecoveryCode => 'Kurtarma kodunuzu kaydedin';

  @override
  String get profileLockRecoveryCodePrivateBody =>
      'Bu kodu gizli tutun. Bu profilin PIN’ini unutursanız gerekli olacak. PIN’i değiştirmek bu kodu yeniler.';

  @override
  String get profileLockSavedIt => 'Kaydettim';

  @override
  String profileLockDigitsEntered(int count) {
    return '$count rakam girildi';
  }

  @override
  String get profileLockBackspace => 'Geri sil';

  @override
  String get profileLockEnter46DigitPin => '4 veya 6 rakamlı bir PIN girin.';

  @override
  String get profileLockPreviousPinBody =>
      'Bu cihaz eşitlemeden önce farklı bir PIN kullanıyorsa o önceki PIN’i de girin.';

  @override
  String get profileLockPreviousPinHint => 'Bu cihazdaki önceki PIN';

  @override
  String get profileLockForgotPin => 'PIN’i mi unuttunuz?';

  @override
  String get profileLockEnterCurrentPin => 'Geçerli PIN’inizi girin.';

  @override
  String profileLockEnterAllDigits(int length) {
    return '$length rakamın tümünü girin.';
  }

  @override
  String get profileLockChoose46DigitPin => '4 veya 6 rakamlı bir PIN seçin.';

  @override
  String get profileLockRemoveTitle => 'Profil kilidini kaldır';

  @override
  String get profileLockEnableFingerprint => 'Parmak izini etkinleştir';

  @override
  String get profileLockCurrentPin => 'Geçerli PIN';

  @override
  String get profileLockEnterNewPin => 'Yeni bir PIN girin';

  @override
  String get profileLockChooseNew46DigitPin =>
      'Yeni 4 veya 6 rakamlı bir PIN seçin';

  @override
  String get profileLockUseFingerprintOnPhone =>
      'Bu telefonda parmak izi kullan';

  @override
  String get profileLockFingerprintBody =>
      'PIN’iniz çalışmaya devam eder. Diğer cihazlar kendi ayarını korur.';

  @override
  String get profileLockChoosePinLength => 'PIN uzunluğunuzu seçin';

  @override
  String profileLockDigitsCount(int length) {
    return '$length rakam';
  }

  @override
  String get profileLockUseKeypad => 'PIN tuş takımını kullan';

  @override
  String get profileLockUseLegacyPin => 'Eski PIN’i kullan';

  @override
  String get profileLockEditCurrentPin => 'Geçerli PIN’i düzenle';

  @override
  String get profileLockChangePinLength => 'PIN uzunluğunu değiştir';

  @override
  String get profileLockRecoverTitle => 'Profil PIN’ini kurtar';

  @override
  String get profileLockRecoverBody =>
      'Bu profilin PIN’i ayarlanırken kaydedilen gizli kurtarma kodunu kullanın.';

  @override
  String get profileLockRecoveryCodeHint => 'Kurtarma kodu';

  @override
  String get profileLockNewPinHint => 'Yeni PIN (4 veya 6 rakam)';

  @override
  String get profileLockResetPin => 'PIN’i sıfırla';

  @override
  String get accountExportTitle => 'Verilerimi dışa aktar';

  @override
  String get accountExportBody =>
      'Hesabınızı, profillerinizi, kitaplığınızı, geçmişinizi, ayarlarınızı ve bildirimlerinizi içeren bir JSON dosyası oluşturur. Parolalar, belirteçler ve gizli bilgiler asla dahil edilmez. Kaynak yapılandırması kimlik bilgileri içerebileceği için hariç tutulur — bunun için Yedekleme ve Geri Yükleme kullanın.';

  @override
  String get accountExportUnavailable =>
      'Dışa aktarma şu anda kullanılamıyor. Hiçbir şey dışa aktarılmadı.';

  @override
  String get accountExportShareSubject => 'Hutatsu veri dışa aktarımı';

  @override
  String get accountExportShareFailed => 'Dışa aktarma dosyası paylaşılamadı.';

  @override
  String get accountDeleted => 'Hesabınız silindi.';

  @override
  String get accountDeleteReauthFailed =>
      'Yeniden kimlik doğrulama başarısız oldu. Hesabınız silinmedi.';

  @override
  String get accountDeleteServerUnavailable =>
      'Hesap silme sunucuda henüz kullanılamıyor. Hesabınız silinmedi.';

  @override
  String get accountDeleteServerFailed =>
      'Sunucu hesabınızı silemedi. Silinmedi — lütfen daha sonra tekrar deneyin.';

  @override
  String get accountDeleteMfaUnknown =>
      'İki faktör durumu kontrol edilemedi. Hesabınız silinmedi.';

  @override
  String get accountDeleteUnavailableProfile =>
      'Silme bu profilde veya modda kullanılamıyor. Hesabınız silinmedi.';

  @override
  String get accountDeleteTitle => 'Hesabı sil';

  @override
  String accountDeleteBody(String email) {
    return 'Bu, Hutatsu hesabınızı ($email), tüm profilleri, kitaplığı, geçmişi ve bulut verilerini kalıcı olarak siler ve bu hesabı bu cihazdan kaldırır. Bu geri alınamaz. Bir kopya istiyorsanız önce verilerinizi dışa aktarın.';
  }

  @override
  String get accountDeleteTypeEmail => 'Onaylamak için e-postanızı yazın';

  @override
  String get accountDeleteTwoFactorCode => 'İki faktör kodu';

  @override
  String get accountDeleteMfaUnavailable =>
      'İki faktör durumu kontrol edilemedi, bu nedenle silme şu anda kullanılamıyor. Hesabınız silinmedi.';

  @override
  String get accountDeleting => 'Siliniyor…';

  @override
  String get accountDeleteMyAccount => 'Hesabımı sil';

  @override
  String get modePresetCinema => 'Sinema';

  @override
  String get modePresetSaver => 'Tasarruf';

  @override
  String get modePresetLight => 'Hafif';

  @override
  String modePresetApplyTitle(String name) {
    return '$name modu';
  }

  @override
  String get modePresetApplyBody =>
      'Bu ön ayar oynatma kalitesi, otomatik oynatma, fragman ve atlama ayarlarına uygulansın mı? Tek tek satırlar sonra değiştirilebilir.';

  @override
  String modePresetApplied(String name) {
    return '$name modu uygulandı';
  }

  @override
  String get modePresetLocked => 'Mod ön ayarı bu profil için kilitli';

  @override
  String get modePresetIncognito => 'Ön ayarlar gizli modda kaydedilmez.';

  @override
  String get modePresetSomeLocked => 'Bazı ön ayarlar bu profil için kilitli.';

  @override
  String get settingsResetSection => 'Bu bölümü sıfırla';

  @override
  String get settingsResetSectionTitle => 'Bu bölüm sıfırlansın mı?';

  @override
  String get settingsResetSectionDone => 'Bölüm varsayılanlara sıfırlandı';

  @override
  String get settingsResetSectionLocked => 'Sıfırlama bu profil için kilitli';

  @override
  String get settingsPluginsSubtitle =>
      'Oynatıcı, okuyucu ve daha fazlası için bildirimsel eklentiler';

  @override
  String get settingsSourceSetupWizard => 'Kaynak kurulum sihirbazı';

  @override
  String get settingsSourceSetupWizardSubtitle =>
      'Uzantıları kur, durumu kontrol et, yedek sırası';

  @override
  String get settingsSourceHealthDashboard => 'Kaynak durumu paneli';

  @override
  String get settingsSourceHealthDashboardSubtitle =>
      'Her kaynağın durumu, gecikmesi ve son çalışma zamanı';

  @override
  String get settingsSourceCatalogue => 'Kaynak Kataloğu';

  @override
  String get hutatsuAccount => 'Hutatsu hesabı';

  @override
  String get accountSyncCollectionsSubtitle =>
      'Neyin senkronize edileceğini seç veya sunucudan sil';

  @override
  String get accountPairTvSubtitle => 'Bir TV\'yi kodla bu hesaba giriş yap';

  @override
  String get accountExportSubtitle =>
      'Hesap verilerinin JSON kopyası, gizli bilgi yok';

  @override
  String get accountDeleteSubtitle =>
      'Hesabı ve bulut verilerini kalıcı olarak sil';

  @override
  String get sourcePriorityDeadReason => 'son zamanlarda çalışmadı';

  @override
  String sourcePriorityPlayedTimes(int count) {
    return '$count kez oynatıldı';
  }

  @override
  String get sourcePrioritySlow => 'yavaş';

  @override
  String get sourcePriorityMoveFootnote =>
      'Bir kaynağı koyduğun yerde tutmak için taşı. Geri kalan her şey senin için gerçekten işe yarayanlara göre sıralanır. Kendi Ayrıntı ekranından sabitlenen bir başlık bu listeyi yok sayar.';

  @override
  String get sourcePriorityDragFootnote =>
      'Bir kaynağı koyduğun yerde tutmak için sürükle. Geri kalan her şey senin için gerçekten işe yarayanlara göre sıralanır. Kendi Ayrıntı ekranından sabitlenen bir başlık bu listeyi yok sayar.';

  @override
  String get sourcePriorityTryTopPrefix => 'İlk ';

  @override
  String get sourcePrioritySourceSingular => ' kaynağı dene';

  @override
  String get sourcePrioritySourcePlural => ' kaynağı dene';

  @override
  String get sourcePriorityTryFewer => 'Daha az kaynak dene';

  @override
  String get sourcePriorityTryMore => 'Daha çok kaynak dene';

  @override
  String get sourcePriorityAutoResolveNote =>
      'Auto Resolve bunları sırayla dener ve başlığa sahip ilk kaynakta durur. Daha az, hiçbiri sahip olmadığında Oynat\'ın daha erken başlaması demektir.';

  @override
  String get sourcePriorityUnpinAll => 'Tüm sabitlemeleri kaldır';

  @override
  String get sourcePriorityNoSources => 'Yüklü kaynak yok';

  @override
  String get sourcePriorityStopsHereMove =>
      'Auto Resolve burada durur · kullanmak için birini yukarı taşı';

  @override
  String get sourcePriorityStopsHereDrag =>
      'Auto Resolve burada durur · kullanmak için birini yukarı sürükle';

  @override
  String sourcePriorityMoveUp(String name) {
    return '$name kaynağını yukarı taşı';
  }

  @override
  String sourcePriorityMoveDown(String name) {
    return '$name kaynağını aşağı taşı';
  }

  @override
  String get authVerificationMisconfigured =>
      'Oturum açma doğrulaması doğru yapılandırılmamış';

  @override
  String get authLoadSignInOptionsFailed =>
      'Oturum açma seçenekleri yüklenemedi. Bağlantınızı kontrol edip tekrar deneyin.';

  @override
  String get authCheckEmailConfirm =>
      'Hesabınızı onaylamak için e-postanızı kontrol edin, ardından oturum açın.';

  @override
  String get authTooManyResetEmails =>
      'Çok fazla sıfırlama e-postası. Lütfen daha sonra tekrar deneyin.';

  @override
  String get authResetEmailFailed => 'Sıfırlama e-postası gönderilemedi';

  @override
  String get authConfirmEmailFirst =>
      'Önce e-postanızı onaylayın, ardından oturum açın.';

  @override
  String get authReconnectNewServer =>
      'Oturum açılamadı. Yeni sunucuda ilk kezseniz hesabınızı yeniden oluşturun.';

  @override
  String get authAccountMayExist =>
      'Bu e-postayla bir hesap zaten olabilir. Oturum açmayı deneyin.';

  @override
  String get authChooseStrongerPassword => 'Daha güçlü bir parola seçin.';

  @override
  String get settingsWatchTracking => 'İzleme takibi';

  @override
  String get settingsActivitySharing => 'Etkinlik paylaşımı';

  @override
  String get settingsDiscordPresenceSubtitle => 'İzlediğini Discord’da göster';

  @override
  String get contentWarningsTitle => 'İçerik uyarıları';

  @override
  String get contentWarningsSubtitle =>
      'Film veya dizi başladığında kısa bir kart (şiddet, küfür…). Yalnızca başlığın IMDb kimliğiyle ücretsiz bir topluluk sitesine sorar';

  @override
  String get watchPartyPresenceSubtitle =>
      'Watch party’lerde izliyor olarak göster (varsayılan kapalı)';

  @override
  String get discordLoginIncomplete =>
      'Discord girişi tamamlanamadı. Lütfen tekrar deneyin.';

  @override
  String get discordLoginFailed => 'Discord girişi başarısız';

  @override
  String trackerAutoSyncBlurb(String name) {
    return 'Bir animeye başladığında İzleniyor olarak işaretlenir, bitirdiğin her bölüm sayacı günceller ve bir başlığa koyduğun durum $name’e gönderilir. Yalnızca anime.';
  }

  @override
  String get authGifTooLarge =>
      'Bu GIF güvenli şekilde optimize edilemeyecek kadar büyük. Daha küçük bir dosya deneyin.';

  @override
  String get authGifReadFailed => 'O GIF dosyası okunamadı.';

  @override
  String get readerLeftToRight => 'Soldan sağa';

  @override
  String get readerRightToLeft => 'Sağdan sola';

  @override
  String get readerFitContain => 'Sığdır';

  @override
  String get readerFitWidth => 'Genişlik';

  @override
  String get readerFitHeight => 'Yükseklik';

  @override
  String get readerFitOriginal => 'Orijinal';

  @override
  String get readerFitSmart => 'Akıllı';

  @override
  String get readerColorBlack => 'Siyah';

  @override
  String get readerColorWhite => 'Beyaz';

  @override
  String get readerColorGray => 'Gri';

  @override
  String get readerColorSepia => 'Sepya';

  @override
  String get readerColorDark => 'Koyu';

  @override
  String get readerColorPaper => 'Kâğıt';

  @override
  String get readerFilterGrayscale => 'Gri tonlama';

  @override
  String get readerFilterInvert => 'Ters çevir';

  @override
  String get readerLandscape => 'Yatay';

  @override
  String get readerFontSerif => 'Serif';

  @override
  String get authPhotoFromGallery => 'Galeriden fotoğraf';

  @override
  String get authAnimatedGifFile => 'Animasyonlu GIF dosyası';

  @override
  String get authAlreadyHaveAccount => 'Zaten bir hesabın var mı?';

  @override
  String get authCouldNotRestoreNames =>
      'İki ad da geri yüklenemedi. Bağlantını kontrol et.';

  @override
  String authCouldNotOpenProviderSignIn(String provider) {
    return '$provider oturum açma ekranı açılamadı. Bağlantını kontrol edip tekrar dene.';
  }

  @override
  String get authCouldNotLoadOtherSignIn =>
      'Diğer oturum açma seçenekleri yüklenemedi.';

  @override
  String get authOrContinueWith => 'veya şununla devam et';

  @override
  String get authLibraryBackupIncomplete =>
      'Kitaplık yedeği eksik. Lütfen tekrar dene.';

  @override
  String get authLibrarySyncIncomplete =>
      'Kitaplık eşitlemesi eksik. Lütfen tekrar dene.';

  @override
  String authSessionExpiredReconnect(String account) {
    return 'Oturumun sona erdi. $account hesabını yeniden bağlamak ve kitaplığını eşitlemek için parolanı gir.';
  }

  @override
  String get authConnectionReady => 'Bağlantı hazır';

  @override
  String get authCheckingConnection => 'Bağlantı kontrol ediliyor';

  @override
  String get authAllSetWelcomeBack => 'Her şey hazır. Tekrar hoş geldin!';

  @override
  String get authCouldntFinishConnecting => 'Bağlantı tamamlanamadı';

  @override
  String get authGettingThingsReady => 'Her şey hazırlanıyor…';

  @override
  String get authSavedDataStillHere =>
      'Kaydedilmiş verilerin hâlâ burada. Çevrimiçi olduğunda tekrar dene.';

  @override
  String get authAccountListsStay => 'Hesabın ve listelerin seninle kalır.';

  @override
  String get authTrackerConnectStartFailed => 'Başlatılamadı. Tekrar dene.';

  @override
  String get authTrackerConnectReadFailed => 'İzleyici okunamadı. Tekrar dene.';

  @override
  String get authCompleteSignInFailed =>
      'Oturum açma tamamlanamadı. Yeni bir kod alıp tekrar dene.';

  @override
  String get foreignImportUnavailableNoProfile =>
      'Bir profil yüklenene kadar kullanılamaz; misafir profilleri içe aktaramaz';

  @override
  String get foreignImportUnavailableIncognito =>
      'Gizli mod açıkken kullanılamaz';

  @override
  String get foreignImportSubtitleKidsBlocked =>
      'Önce önizleme; yetişkin veya derecelendirilmemiş girişler Çocuk profillerinde engelli kalır';

  @override
  String get foreignImportSubtitleToggleOff =>
      'Önce önizleme; Gizlilik\'te bir 18+ düğmesi açılana kadar yetişkin veya derecelendirilmemiş girişler engelli kalır';

  @override
  String get foreignImportSubtitleToggleOn =>
      'Önce önizleme; bir 18+ düğmesi açık olduğu için yetişkin girişleri eklenebilir';

  @override
  String get backupFileTooLargeToImport =>
      'Bu dosya içe aktarılamayacak kadar büyük.';

  @override
  String get backupCouldNotReadThatFile => 'Bu dosya okunamadı.';

  @override
  String get importFromAnotherAppQuestion =>
      'Başka bir uygulamadan içe aktarılsın mı?';

  @override
  String get importFromAnotherApp => 'Başka bir uygulamadan içe aktar';

  @override
  String get addEntriesLabel => 'Girişleri ekle';

  @override
  String foreignImportPreviewCounts(
    int entries,
    int duplicates,
    int invalid,
    int unsupported,
    int blocked,
    int total,
  ) {
    return '$entries giriş eklenmeye hazır.\n$duplicates yinelenen, $invalid geçersiz, $unsupported desteklenmeyen katalog, $blocked profil kapısı tarafından engellendi ($total görülen içinde).';
  }

  @override
  String get backupProfileChangedPreviewAgain =>
      'Profil değişti; dosyayı yeniden önizleyin.';

  @override
  String get importWasNotApplied => 'İçe aktarma uygulanmadı.';

  @override
  String foreignImportAddedReport(int added, int alreadyPresent, int blocked) {
    return 'Eklenen $added, zaten var olan $alreadyPresent, engellenen $blocked.';
  }

  @override
  String get restoreStremioAddonsFailed =>
      'Stremio eklentileri geri yüklenemedi. Mevcut eklentiler korundu.';

  @override
  String get restoreSourcesLockedFailed =>
      'Bu profil, ana profilin kaynaklarını kullanıyor.';

  @override
  String get restoreSubscribedShowFailed => 'Abone olunan bir dizi';

  @override
  String get restoreDeletedNotificationFailed => 'Silinmiş bir bildirim';

  @override
  String get restoreNotificationFailed => 'Bir bildirim';

  @override
  String get restoreProfileSourceListsFailed => 'Profil kaynak listeleri';

  @override
  String restoreSourceReposFailed(String name) {
    return '$name depoları';
  }

  @override
  String restoreSourceRepoFailed(String name, String detail) {
    return '$name deposu: $detail';
  }

  @override
  String restoreProviderRepoFailed(String detail) {
    return 'Sağlayıcı deposu: $detail';
  }

  @override
  String restoreSourceRepositoryFailed(String name, String detail) {
    return '$name deposu: $detail';
  }

  @override
  String restoreSourceExtensionFailed(String name, String detail) {
    return '$name uzantısı: $detail';
  }

  @override
  String restoreSourceScraperFailed(String name, String detail) {
    return '$name kazıyıcısı: $detail';
  }

  @override
  String restoreSourceExtensionUnclaimedFailed(String name, String detail) {
    return '$name uzantısı: $detail (profil bu depoyu sahiplenmedi)';
  }

  @override
  String restoreSourcePluginFailed(String name, String detail) {
    return '$name eklentisi: $detail';
  }

  @override
  String restoreSourceItemFailed(String name, String detail) {
    return '$name kaynağı: $detail';
  }

  @override
  String restoreNovelSourceFailed(String detail) {
    return 'Novel kaynağı: $detail';
  }

  @override
  String restoreProviderFailed(String detail) {
    return 'Sağlayıcı: $detail';
  }

  @override
  String restoreSmartCollectionsRefused(int imported, int refused) {
    return 'Akıllı koleksiyonlar: $imported geri yüklendi, $refused reddedildi (başka profil, bozuk veya sınırın üzerinde).';
  }

  @override
  String get stremioInstallInvalidUrl => 'Geçersiz eklenti URL\'si';

  @override
  String get stremioInstallUrlScheme =>
      'Eklenti URL\'si http:// veya https:// ile başlamalıdır';

  @override
  String get stremioInstallAlreadyInstalled => 'Eklenti zaten yüklü';

  @override
  String get stremioInstallCatalogueUnavailable => 'Katalog kullanılamıyor';

  @override
  String get stremioInstallManifestIdentityChanged =>
      'Bu eklenti artık farklı bir kimlik bildiriyor. Kaynaklar\'da yeniden yapılandırın veya kaldırın.';

  @override
  String get stremioInstallManifestRefreshFailed =>
      'Bu eklentinin manifestosu yenilenemedi.';

  @override
  String get stremioInstallAddonNotInstalled => 'Eklenti yüklü değil';

  @override
  String get stremioInstallAddonUrlUnavailable =>
      'Eklenti URL\'si kullanılamıyor';

  @override
  String get stremioInstallSecureStorageUnavailable =>
      'Güvenli depolama kullanılamıyor';

  @override
  String get stremioInstallAddonNoLongerAvailable =>
      'Eklenti artık kullanılamıyor';

  @override
  String get stremioInstallCatalogueNoLongerAvailable =>
      'Katalog artık kullanılamıyor';

  @override
  String get stremioInstallGenreNoLongerAvailable => 'Tür artık kullanılamıyor';

  @override
  String get stremioInstallAddonChangedWhileLoading =>
      'Eklenti yüklenirken değişti';

  @override
  String get stremioInstallTitleUnavailable => 'Başlık kullanılamıyor';

  @override
  String get stremioInstallConfigurationSwitchFailed =>
      'Eklenti yapılandırması değiştirilemedi';

  @override
  String get stremioInstallConfigurationChangedRetry =>
      'Eklenti yapılandırması değişti; yeniden deneyin';

  @override
  String get stremioInstallInvalidConfiguration =>
      'Geçersiz eklenti yapılandırması';

  @override
  String get stremioInstallConfigurationSaveFailed =>
      'Eklenti yapılandırması kaydedilemedi';

  @override
  String get stremioInstallRequestFailed => 'Eklenti isteği başarısız oldu';

  @override
  String get novelTranslationTitle => 'Roman çevirisi';

  @override
  String get novelTranslationChapterAction => 'Bölümü çevir';

  @override
  String get novelTranslationSelectionAction => 'Seçimi çevir';

  @override
  String get novelTranslationNoTargetLanguage =>
      'Önce çeviri ayarlarından bir hedef dil seç.';

  @override
  String get novelTranslationSurfaceDisabled =>
      'Roman çevirisi, çeviri ayarlarında kapalı.';

  @override
  String get novelTranslationEmptyText => 'Çevrilecek metin yok.';

  @override
  String get novelTranslationProviderError =>
      'Sağlayıcı bu metni çeviremedi. Bağlantını ve sağlayıcı ayarını kontrol et.';

  @override
  String get novelTranslationTruncated =>
      'Bu bölüm çok uzun olduğu için yalnızca başı çevrildi.';

  @override
  String get translationSection => 'Çeviri';

  @override
  String get translationSourceLanguage => 'Kaynak dil';

  @override
  String get translationTargetLanguage => 'Hedef dil';

  @override
  String get translationProvider => 'Çevrimiçi sağlayıcı';

  @override
  String get translationInvalidInstanceUrl =>
      'Geçerli bir örnek URL\'si (https://…) gir veya boş bırak.';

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
      'Yalnızca bu kaynağa uygulanır, bu cihazdaki her profil için geçerlidir. Sıfırlama, kaynağın varsayılanlarına döner.';

  @override
  String get sourcePrefsScope =>
      'Bu kaynağın kendisi tarafından saklanır ve bu cihazdaki her profille paylaşılır.';

  @override
  String get couldNotLoadSourceSettings =>
      'Bu kaynağın ayarları yüklenemedi. Kaynağın etkin olduğunu kontrol edip tekrar deneyin.';

  @override
  String get sourceSettingsSaveFailed =>
      'Bu kaynağın ayarları kaydedilemedi. Tekrar deneyin.';

  @override
  String get sourceSettingsCheckFailed =>
      'Bu kaynağın ayarları kontrol edilemedi. Tekrar denemek için dokunun.';

  @override
  String nSelected(int count) {
    return '$count seçili';
  }

  @override
  String get linkCopied => 'Bağlantı kopyalandı';

  @override
  String get shareIncognitoWarning =>
      'Gizli mod açık — bu bağlantı yine de uygulamadan çıkıyor.';

  @override
  String bulkMarkAborted(int count) {
    return 'Yarıda durdu — profil değişti, $count işaretlendi';
  }
}
