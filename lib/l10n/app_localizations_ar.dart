// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get metadataSources => 'مصادر البيانات الوصفية';

  @override
  String get metadataCover => 'الملصق';

  @override
  String metadataConflict(String field) {
    return 'تختلف المصادر: $field';
  }

  @override
  String metadataUnknown(String fields) {
    return 'غير معروف بعد: $fields';
  }

  @override
  String get cancel => 'إلغاء';

  @override
  String get ok => 'موافق';

  @override
  String get save => 'حفظ';

  @override
  String get close => 'إغلاق';

  @override
  String get retry => 'إعادة المحاولة';

  @override
  String get search => 'بحث';

  @override
  String get gifPickerTitle => 'اختر صورة GIF';

  @override
  String get gifPickerSearchHint => 'ابحث في KLIPY';

  @override
  String get gifPickerUnavailable => 'بحث GIF غير متاح حاليًا.';

  @override
  String get gifPickerSignIn => 'سجّل الدخول للبحث عن صور GIF.';

  @override
  String get gifPickerLoadFailed => 'تعذّر تحميل صور GIF. تحقق من اتصالك.';

  @override
  String get gifPickerSearchPrompt => 'ابحث عن صورة GIF';

  @override
  String get gifPickerNoResults => 'لم يتم العثور على صور GIF';

  @override
  String get gifPickerSelect => 'اختر صورة GIF';

  @override
  String gifPickerSelectTitle(String title) {
    return 'اختر $title';
  }

  @override
  String get gifPickerPoweredBy => 'Powered by KLIPY';

  @override
  String get off => 'معطّل';

  @override
  String get on => 'مفعّل';

  @override
  String get done => 'تم';

  @override
  String get next => 'التالي';

  @override
  String get back => 'رجوع';

  @override
  String get bootStageFirebase => 'Firebase';

  @override
  String get bootStageAppleTv => 'Apple TV';

  @override
  String get bootStageOfflineProbe => 'فحص الاتصال';

  @override
  String get bootStageMediaKit => 'مشغّل الوسائط';

  @override
  String get bootStageHive => 'التخزين المحلي';

  @override
  String get bootStageSupabase => 'المزامنة السحابية';

  @override
  String get bootStageStarting => 'جارٍ البدء…';

  @override
  String bootStageFailed(String stage) {
    return 'تعذّر بدء $stage';
  }

  @override
  String get bootContinue => 'متابعة';

  @override
  String bootRetryWithCount(int count) {
    return 'إعادة المحاولة (تبقّى $count)';
  }

  @override
  String bootFallbackNote(String stage) {
    return 'المتابعة بدون $stage — ستتم إعادة المحاولة في الخلفية.';
  }

  @override
  String bootFallbackNoteGeneric(String stage) {
    return 'المتابعة بدون $stage.';
  }

  @override
  String get edit => 'تعديل';

  @override
  String get delete => 'حذف';

  @override
  String get share => 'مشاركة';

  @override
  String get copy => 'نسخ';

  @override
  String get play => 'تشغيل';

  @override
  String get pause => 'إيقاف مؤقت';

  @override
  String get yes => 'نعم';

  @override
  String get no => 'لا';

  @override
  String get all => 'الكل';

  @override
  String get none => 'لا شيء';

  @override
  String get auto => 'تلقائي';

  @override
  String get add => 'إضافة';

  @override
  String get remove => 'إزالة';

  @override
  String get install => 'تثبيت';

  @override
  String get uninstall => 'إلغاء التثبيت';

  @override
  String get reset => 'إعادة تعيين';

  @override
  String get clear => 'مسح';

  @override
  String get resume => 'متابعة';

  @override
  String get download => 'تنزيل';

  @override
  String get update => 'تحديث';

  @override
  String get apply => 'تطبيق';

  @override
  String get enable => 'تفعيل';

  @override
  String get create => 'إنشاء';

  @override
  String get rename => 'إعادة تسمية';

  @override
  String get move => 'نقل';

  @override
  String get join => 'انضمام';

  @override
  String get leave => 'مغادرة';

  @override
  String get skip => 'تخطَّ';

  @override
  String get later => 'لاحقًا';

  @override
  String get dismiss => 'تجاهل';

  @override
  String get dragDownToDismiss => 'Drag down to dismiss';

  @override
  String get releaseToDismiss => 'Release to dismiss';

  @override
  String get refresh => 'تحديث';

  @override
  String get more => 'المزيد';

  @override
  String get info => 'معلومات';

  @override
  String get filter => 'تصفية';

  @override
  String get bookmarked => 'Bookmarked';

  @override
  String get bookmarkChapter => 'Bookmark chapter';

  @override
  String get removeChapterBookmark => 'Remove chapter bookmark';

  @override
  String get noBookmarkedChapters => 'No bookmarked chapters';

  @override
  String get connect => 'اتصال';

  @override
  String get disconnect => 'قطع الاتصال';

  @override
  String get signIn => 'تسجيل الدخول';

  @override
  String get logOut => 'تسجيل الخروج';

  @override
  String get tryAgain => 'إعادة المحاولة';

  @override
  String get showDetails => 'عرض التفاصيل';

  @override
  String get hideDetails => 'إخفاء التفاصيل';

  @override
  String get notNow => 'ليس الآن';

  @override
  String get change => 'تغيير';

  @override
  String get go => 'انتقال';

  @override
  String get read => 'قراءة';

  @override
  String get web => 'الويب';

  @override
  String get live => 'مباشر';

  @override
  String get sub => 'مترجم';

  @override
  String get dub => 'مدبلج';

  @override
  String get nsfw => 'NSFW';

  @override
  String get system => 'النظام';

  @override
  String get custom => 'مخصص';

  @override
  String get customRange => 'Custom range';

  @override
  String get defaultLabel => 'الافتراضي';

  @override
  String get selected => 'محدَّد';

  @override
  String get loading => 'جارٍ التحميل…';

  @override
  String get searching => 'جارٍ البحث';

  @override
  String get searchingEllipsis => 'جارٍ البحث…';

  @override
  String get downloading => 'جارٍ التنزيل…';

  @override
  String get updating => 'جارٍ التحديث…';

  @override
  String get testing => 'جارٍ الاختبار…';

  @override
  String get searchOk => 'البحث ناجح';

  @override
  String get working => 'تعمل';

  @override
  String get dead => 'معطّلة';

  @override
  String get error => 'خطأ';

  @override
  String get appLanguage => 'لغة التطبيق';

  @override
  String get appLanguageSubtitle => 'لغة الواجهة';

  @override
  String get appLanguageSystem => 'النظام (تلقائي)';

  @override
  String appLanguageSystemSubtitle(String name) {
    return 'النظام ($name)';
  }

  @override
  String get appLanguageKeywords =>
      'لغة locale ترجمة i18n واجهة عربية إنجليزية يابانية صينية إسبانية ألمانية فرنسية إيطالية';

  @override
  String get settingsTitle => 'الإعدادات';

  @override
  String get settingsSearchHint => 'ابحث في الإعدادات';

  @override
  String settingsNoMatch(String query) {
    return 'لا توجد إعدادات تطابق \"$query\"';
  }

  @override
  String get settingsSectionAccount => 'الحساب والمزامنة';

  @override
  String get settingsSectionSources => 'المصادر';

  @override
  String get settingsSectionPlayback => 'التشغيل';

  @override
  String get settingsSectionReading => 'القراءة';

  @override
  String get settingsSectionHistory => 'السجل';

  @override
  String get settingsSectionDownloads => 'التنزيلات';

  @override
  String get settingsSectionInterface => 'الواجهة';

  @override
  String get settingsSectionNotifications => 'الإشعارات';

  @override
  String get settingsSectionAdvanced => 'متقدم';

  @override
  String get settingsSectionAbout => 'حول';

  @override
  String get settingsSectionAccountSummary =>
      'المتتبعات وDiscord والنسخ الاحتياطي والمزامنة';

  @override
  String get settingsSectionSourcesSummary =>
      'المزوّدات والمصدر النشط والتحديثات';

  @override
  String get settingsSectionPlaybackSummary =>
      'الجودة والتشغيل التلقائي والسرعة';

  @override
  String get settingsSectionReadingSummary =>
      'إعدادات القارئ الافتراضية للمانغا والروايات';

  @override
  String get settingsSectionHistorySummary => 'العروض التي شاهدتها';

  @override
  String get settingsSectionDownloadsSummary => 'التنزيلات والتخزين والتورنت';

  @override
  String get settingsSectionInterfaceSummary => 'المظهر واللغة وتخطيط البحث';

  @override
  String get settingsSectionNotificationsSummary => 'تنبيهات الحلقات الجديدة';

  @override
  String get settingsSectionAdvancedSummary => 'DNS والخصوصية والسجلات';

  @override
  String get settingsSectionAboutSummary => 'التحديثات والدعم والإصدار';

  @override
  String get couldNotExportLogs => 'تعذّر تصدير السجلات';

  @override
  String get logsShareSubject => 'سجلات Hutatsu';

  @override
  String get signInSubtitle => 'زامن قائمتك وسجلك ومتابعة المشاهدة';

  @override
  String get signInSubtitleTv => 'زامن قائمتك ومتابعة المشاهدة';

  @override
  String get connections => 'الاتصالات';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => 'الحضور الغني — اعرض حالتك';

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
  String get watchParty => 'المشاهدة الجماعية';

  @override
  String get watchPartySubtitle =>
      'أنشئ جلسة مشاهدة جماعية أو انضم إلى واحدة مع أصدقائك';

  @override
  String get signInToWatchTogether => 'سجّل الدخول للمشاهدة معًا';

  @override
  String get syncLibraryToCloud => 'مزامنة المكتبة مع السحابة';

  @override
  String get syncLibraryToCloudSubtitle =>
      'أعد رفع السجل والقائمة إلى هذا الحساب';

  @override
  String get signInFirst => 'سجّل الدخول أولًا';

  @override
  String get reconnectToSyncLibrary => 'أعد الاتصال لمزامنة مكتبتك.';

  @override
  String get syncingLibraryToCloud => 'جارٍ مزامنة مكتبتك مع السحابة…';

  @override
  String get backupAndRestore => 'النسخ الاحتياطي والاستعادة';

  @override
  String get backupAndRestoreSubtitle => 'احفظ مصادرك وقائمتك وإعداداتك';

  @override
  String get providers => 'المزوّدات';

  @override
  String providersEnabledCount(int count) {
    return '$count مفعّلة';
  }

  @override
  String get activeSource => 'المصدر النشط';

  @override
  String get streamingServices => 'خدمات البث';

  @override
  String get streamingServicesSubtitle => 'تصفّح ما تقدّمه كل خدمة في منطقتك';

  @override
  String get streamingServicesEmpty => 'لا توجد خدمات مدرجة لهذا البلد';

  @override
  String get streamingServicesMetadataNote =>
      'للتصفّح فقط — تظل العروض تُشغَّل عبر مصادرك';

  @override
  String get pinAsHomeRow => 'تثبيت كصف في الرئيسية';

  @override
  String get unpinHomeRow => 'إلغاء التثبيت';

  @override
  String pinLimitReached(int count) {
    return 'يمكنك تثبيت $count خدمة كحد أقصى';
  }

  @override
  String get streamingRegion => 'منطقة البث';

  @override
  String get streamingRegionSubtitle => 'كتالوج أي بلد تريد عرضه';

  @override
  String get sourceHealth => 'حالة المصادر';

  @override
  String get sourceHealthSubtitle => 'اختبر المصادر التي تعمل';

  @override
  String get sourceUpdates => 'تحديثات المصادر';

  @override
  String get sourceUpdatesSubtitle => 'أعلم عند توفر تحديثات للمصادر المثبّتة';

  @override
  String get autoUpdateExtensions => 'تحديث الإضافات تلقائيًا';

  @override
  String get autoUpdateExtensionsSubtitle =>
      'حدّث المصادر المثبّتة تلقائيًا عند تشغيل التطبيق';

  @override
  String get playback => 'التشغيل';

  @override
  String get playbackSubtitle => 'الجودة والتشغيل التلقائي والسرعة';

  @override
  String get reader => 'القارئ';

  @override
  String get readerSubtitle => 'إعدادات القراءة الافتراضية للمانغا والروايات';

  @override
  String get history => 'السجل';

  @override
  String get historySubtitle => 'العروض التي شاهدتها';

  @override
  String get downloads => 'التنزيلات';

  @override
  String get downloadsSubtitle => 'أدر حلقاتك المنزّلة';

  @override
  String get downloadsSubtitleTv => 'شاهد بدون اتصال';

  @override
  String get storage => 'التخزين';

  @override
  String get storageSubtitle => 'أدر المساحة التي يستخدمها التطبيق';

  @override
  String get torrents => 'التورنت';

  @override
  String get torrentsSubtitle => 'إعدادات البث والبيانات';

  @override
  String get appearance => 'المظهر';

  @override
  String get appearanceSubtitle => 'لون التمييز وشارات الأغلفة';

  @override
  String get searchLayout => 'تخطيط البحث';

  @override
  String get searchLayoutSubtitle => 'كيف تُعرض نتائج البحث عبر المصادر';

  @override
  String get searchLayoutBlurb =>
      'كيف تُعرض نتائج البحث عبر المصادر. عمودي = شبكة لكل مصدر؛ أفقي = صف قابل للتمرير لكل مصدر.';

  @override
  String get searchLayoutVertical => 'عمودي (شبكة)';

  @override
  String get searchLayoutHorizontal => 'أفقي (صفوف)';

  @override
  String get batchDownloadStyle => 'نمط التنزيل بالجملة';

  @override
  String get batchDownloadStyleSubtitle =>
      'كيف تبدو لوحة اختيار الحلقات المتعددة';

  @override
  String get batchDownloadStyleBlurb =>
      'اللوحة التي تظهر عند تنزيل موسم كامل. كلاهما ينزّل المحتوى نفسه تمامًا — الفرق في شكل أداة الاختيار فقط.';

  @override
  String get batchDownloadClassic => 'كلاسيكي';

  @override
  String get batchDownloadClassicBlurb =>
      'اللوحة الكاملة مع شبكة صور مصغّرة لكل حلقة.';

  @override
  String get batchDownloadMinimal => 'مبسّط';

  @override
  String get batchDownloadMinimalBlurb =>
      'عجلة رقمية — حدّد عدد الحلقات المطلوب تنزيلها.';

  @override
  String get notifications => 'الإشعارات';

  @override
  String get notificationsSubtitle =>
      'تنبيهات الحلقات الجديدة للعروض المتابَعة';

  @override
  String get dns => 'DNS';

  @override
  String get dnsSubtitle => 'تجاوز حجب مزوّدي الخدمة على مصادر CS';

  @override
  String get dnsBlurb =>
      '‏DNS مشفّر لمصادر CloudStream — يساعد في تجاوز حجب مزوّدي الخدمة. معطّل = اتصالك المعتاد.';

  @override
  String get dnsOffTvSubtitle => 'معطّل · تجاوز حجب مزوّدي الخدمة على مصادر CS';

  @override
  String get privacy => 'الخصوصية';

  @override
  String get privacySubtitle => 'مصادر محتوى البالغين';

  @override
  String get shareLogs => 'مشاركة السجلات';

  @override
  String get shareLogsSubtitle => 'أرسل سجل تشخيصي للمساعدة في حل المشكلة';

  @override
  String get sendingReport => 'جارٍ إرسال التقرير…';

  @override
  String get reportSent => 'تم إرسال التقرير';

  @override
  String reportSentBody(String ref) {
    return 'شكرًا لك. إن أخبرتنا بما حدث، فاذكر هذا الرمز: $ref';
  }

  @override
  String get about => 'حول التطبيق';

  @override
  String versionLabel(String version) {
    return 'v$version';
  }

  @override
  String get contributors => 'المساهمون';

  @override
  String get website => 'الموقع الإلكتروني';

  @override
  String get communityChat => 'دردشة المجتمع';

  @override
  String get joinTheServer => 'انضم إلى الخادم';

  @override
  String get viewTheSourceCode => 'عرض الشيفرة المصدرية';

  @override
  String get howItWorks => 'كيف يعمل';

  @override
  String get howItWorksSubtitle => 'جديد هنا؟ دليل سريع';

  @override
  String get checkForUpdates => 'التحقق من التحديثات';

  @override
  String get checkForUpdatesSubtitle => 'احصل على أحدث إصدار من GitHub';

  @override
  String get checkingForUpdates => 'جارٍ التحقق من التحديثات…';

  @override
  String get betaUpdates => 'تحديثات تجريبية';

  @override
  String get betaUpdatesSubtitle =>
      'احصل على إصدارات ما قبل الإصدار مبكرًا — قد تكون غير مستقرة';

  @override
  String get supportTheApp => 'ادعم التطبيق';

  @override
  String get buyMeACoffee => 'اشترِ لي فنجان قهوة';

  @override
  String get leadDeveloper => 'المطوّر الرئيسي';

  @override
  String get addCloudStreamRepository => 'إضافة مستودع CloudStream';

  @override
  String get installCloudStreamSources => 'تثبيت مصادر CloudStream';

  @override
  String get connectionsTvSubtitle => '‏AniList وMyAnimeList وSimkl';

  @override
  String get profile => 'الملف الشخصي';

  @override
  String get profileLock => 'قفل الملف الشخصي';

  @override
  String get profileLockSubtitle => 'طلب رمز PIN قبل فتح هذا الملف الشخصي';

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
  String get changeProfile => 'تغيير الملف الشخصي؟';

  @override
  String get chooseWhoIsWatching => 'اختر من يشاهد.';

  @override
  String get home => 'الرئيسية';

  @override
  String get myList => 'My List';

  @override
  String get forYou => 'من أجلك';

  @override
  String get browseTab => 'تصفّح';

  @override
  String get explore => 'Explore';

  @override
  String get menu => 'Menu';

  @override
  String get schedule => 'جدول البث';

  @override
  String get scheduleExportIcs => 'تصدير التقويم (.ics)';

  @override
  String get scheduleExportIcsBlocked =>
      'تصدير التقويم غير متاح لملفات الأطفال أو وضع التصفح الخفي أو قبل تحميل ملفك.';

  @override
  String get scheduleExportIcsEmpty => 'لا يوجد شيء قادم لتصديره بعد.';

  @override
  String get scheduleExportIcsFailed => 'فشل تصدير التقويم.';

  @override
  String get scheduleExportBlocked =>
      'تصدير التقويم غير متاح الآن لحماية خصوصية هذا الملف الشخصي.';

  @override
  String get scheduleExportEmpty => 'لا توجد حلقات متابَعة للتصدير بعد.';

  @override
  String get pressBackAgainToExit => 'اضغط زر الرجوع مرة أخرى للخروج';

  @override
  String get pressBackAgainToExitTv => 'اضغط رجوع مرة أخرى للخروج';

  @override
  String get selectSource => 'اختر المصدر';

  @override
  String get accentWallpaper => 'الخلفية';

  @override
  String get accentCoral => 'مرجاني';

  @override
  String get accentBlue => 'أزرق';

  @override
  String get accentViolet => 'بنفسجي';

  @override
  String get accentEmerald => 'زمردي';

  @override
  String get accentAmber => 'كهرماني';

  @override
  String get accentRose => 'وردي';

  @override
  String get accentCyan => 'سماوي';

  @override
  String get accentCrimson => 'قرمزي';

  @override
  String get shaderOff => 'معطّل';

  @override
  String get shaderOffDesc => 'بلا تحسين';

  @override
  String get shaderSharpen => 'حدّة';

  @override
  String get shaderSharpenDesc => 'استعادة التفاصيل — الأفضل للمصادر النظيفة';

  @override
  String get shaderDeblur => 'إزالة الضبابية';

  @override
  String get shaderDeblurDesc => 'استعادة أنعم — للمصادر الضبابية أو الناعمة';

  @override
  String get shaderDenoise => 'تقليل التشويش';

  @override
  String get shaderDenoiseDesc => 'تنقية الحبيبات — للمصادر المضغوطة';

  @override
  String get shaderTierHigh => '‏GPU رائدة';

  @override
  String get shaderTierHighDesc =>
      'معالجات رفع دقة أثقل + تكبير عالي الجودة — تحتاج بطاقة GPU قوية';

  @override
  String get shaderTierMid => '‏GPU متوسطة الفئة';

  @override
  String get shaderTierMidDesc =>
      'معالجات رفع دقة خفيفة + إزالة التشريط — سلس على معظم الهواتف';

  @override
  String get playerInfoResolution => 'الدقة';

  @override
  String get playerInfoSource => 'المصدر';

  @override
  String get playerInfoQuality => 'الجودة';

  @override
  String get playerInfoVideoCodec => 'ترميز الفيديو';

  @override
  String get playerInfoAudioCodec => 'ترميز الصوت';

  @override
  String get playerInfoFrameRate => 'معدل الإطارات';

  @override
  String get playerInfoVideoBitrate => 'معدل بت الفيديو';

  @override
  String get playerInfoBuffer => 'التخزين المؤقت';

  @override
  String get playerInfoDroppedFrames => 'إطارات مفقودة';

  @override
  String get playerInfoDecoder => 'وحدة فك الترميز';

  @override
  String get playerInfoSpeed => 'السرعة';

  @override
  String get playerInfoAudioTrack => 'المسار الصوتي';

  @override
  String get playerInfoSubtitleTrack => 'مسار الترجمة';

  @override
  String get playerInfoAudioBoost => 'تعزيز الصوت';

  @override
  String get statusPlanToWatch => 'مخطط للمشاهدة';

  @override
  String get statusWatching => 'أشاهد';

  @override
  String get statusCompleted => 'مكتمل';

  @override
  String get statusPaused => 'متوقف مؤقتًا';

  @override
  String get statusDropped => 'متروك';

  @override
  String get statusPlanning => 'مخطط';

  @override
  String get statusReading => 'أقرأ';

  @override
  String get statusPlanToRead => 'مخطط للقراءة';

  @override
  String providerHavingAMoment(String name) {
    return 'لدى $name مشكلة مؤقتة';
  }

  @override
  String get providerHavingAMomentBody =>
      'لا يستجيب الآن. امنحه دقيقة — أو بدّل مزوّد البيانات الوصفية في الإعدادات.';

  @override
  String sourceNotAnswering(String name) {
    return 'لا يستجيب $name';
  }

  @override
  String get sourceNotAnsweringBody =>
      'قد يكون معطّلًا أو يحجب الطلبات. أعد المحاولة، أو بدّل إلى مصدر آخر من الأعلى.';

  @override
  String providerNeedsBreather(String name) {
    return 'يحتاج $name إلى استراحة';
  }

  @override
  String providerNeedsBreatherBody(int seconds) {
    return 'طلبنا كثيرًا في وقت قصير. أعد المحاولة بعد $seconds ثانية.';
  }

  @override
  String get showingWhatWeHave =>
      'ربما يكون معطّلًا، أو تحجب شبكتك الوصول إليه. إليك ما كان لدينا بالفعل.';

  @override
  String get titleLanguage => 'لغة العنوان';

  @override
  String get titleLanguageSubtitle => 'كيف تُعرض عناوين AniList';

  @override
  String get titleLanguageNative => 'الأصلية';

  @override
  String get homeRowsLayout => 'تحرير';

  @override
  String get homeRows => 'تخصيص الرئيسية';

  @override
  String get homeRowsSubtitle => 'اختر ما يظهر في الرئيسية';

  @override
  String get homeRowsFromYourLists => 'من قوائمك';

  @override
  String get homeRowsDiscover => 'اكتشف';

  @override
  String get homeRowsHelp => 'اسحب لإعادة الترتيب. أطفئ الصف لإخفائه.';

  @override
  String homeRowTrackerContinue(String tracker) {
    return 'تابع على $tracker';
  }

  @override
  String get trackerCaughtUp => 'على اطلاع';

  @override
  String get homeRowNewEpisodes => 'حلقات جديدة';

  @override
  String get modeStreaming => 'بث';

  @override
  String get modeManga => 'مانغا';

  @override
  String get modeNovel => 'رواية';

  @override
  String get relativeToday => 'اليوم';

  @override
  String get relativeYesterday => 'أمس';

  @override
  String relativeDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'مضى $count يوم',
      many: 'مضى $count يومًا',
      few: 'مضى $count أيام',
      two: 'مضى يومان',
      one: 'مضى $count يوم',
      zero: 'مضى $count يوم',
    );
    return '$_temp0';
  }

  @override
  String relativeWeeksAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'مضى $count أسبوع',
      many: 'مضى $count أسبوعًا',
      few: 'مضى $count أسابيع',
      two: 'مضى أسبوعان',
      one: 'مضى $count أسبوع',
      zero: 'مضى $count أسبوع',
    );
    return '$_temp0';
  }

  @override
  String relativeMonthsAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'مضى $count شهر',
      many: 'مضى $count شهرًا',
      few: 'مضى $count أشهر',
      two: 'مضى شهران',
      one: 'مضى $count شهر',
      zero: 'مضى $count شهر',
    );
    return '$_temp0';
  }

  @override
  String relativeYearsAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'مضى $count سنة',
      many: 'مضى $count سنة',
      few: 'مضى $count سنوات',
      two: 'مضى سنتان',
      one: 'مضى $count سنة',
      zero: 'مضى $count سنة',
    );
    return '$_temp0';
  }

  @override
  String get bootErrorTitle => 'لم يكتمل تشغيل Hutatsu';

  @override
  String get bootErrorBody =>
      'هناك شيء محفوظ على هذا الجهاز يمنع فتحه. لا شيء ضائع — حسابك وكل ما زُمن إلى السحابة بأمان.';

  @override
  String get resetAppData => 'إعادة تعيين بيانات التطبيق';

  @override
  String get resetAppDataTitle => 'إعادة تعيين بيانات التطبيق؟';

  @override
  String get resetAppDataBody =>
      'سيؤدي هذا إلى مسح ما حفظه Hutatsu على هذا الجهاز ليبدأ من جديد.\n\nلن يُمس حسابك ولا ما زُمن إلى السحابة — سجّل الدخول من جديد وستعود مكتبتك.';

  @override
  String get resetAppDataDone => 'أغلق Hutatsu تمامًا ثم افتحه من جديد.';

  @override
  String get detailsCopied => 'نُسخت التفاصيل — أرسلها إلينا';

  @override
  String get copyDetails => 'نسخ التفاصيل';

  @override
  String get goodToHaveYouHere => 'سعداء بوجودك هنا.';

  @override
  String get onboardingIntro =>
      'أنمي ومانغا وروايات — كل ذلك في تطبيق واحد، اضبطه كما تريد.';

  @override
  String get youChooseWhatsInside => 'أنت تختار ما بداخله';

  @override
  String get addTheSourcesYouWant => 'أضف المصادر التي تريد — إليك الطريقة.';

  @override
  String get openProviders => 'افتح المزوّدات';

  @override
  String get pickStreamingMangaOrNovels => 'اختر البث أو المانغا أو الروايات';

  @override
  String get pasteInARepositoryLink => 'الصق رابط مستودع';

  @override
  String get browseAndGrab => 'تصفّحه والتقط ما يعجبك';

  @override
  String get readyWhenYouAre => 'جاهز عندما تكون مستعدًا.';

  @override
  String get addSourcesNow => 'أضف المصادر الآن';

  @override
  String get illDoItLater => 'سأفعل ذلك لاحقًا';

  @override
  String get howToUseTheApp => 'كيفية استخدام التطبيق';

  @override
  String get aFewTapsToAnything => 'بضع نقرات تصلك بكل شيء.';

  @override
  String get findSomething => 'اعثر على شيء';

  @override
  String get watchIt => 'شاهده';

  @override
  String get ifItWontLoad => 'إذا لم يُحمَّل';

  @override
  String get saveForOffline => 'احفظ للعرض بدون اتصال';

  @override
  String get commonQuestions => 'الأسئلة الشائعة';

  @override
  String get noCommunityContributorsYet => 'لا يوجد مساهمون من المجتمع بعد.';

  @override
  String get paged => 'مقسّم إلى صفحات';

  @override
  String get vertical => 'عمودي';

  @override
  String get tapZonesReset => 'إعادة تعيين مناطق اللمس';

  @override
  String get noUPIAppFoundUPIIDCopiedPasteItInYourUPIApp =>
      'لم يُعثر على تطبيق UPI — نُسخ معرّف UPI، الصقه في تطبيق UPI لديك';

  @override
  String get donateWithPayPal => 'تبرّع عبر PayPal';

  @override
  String get payViaUPI => 'ادفع عبر UPI';

  @override
  String get copyUPIID => 'نسخ معرّف UPI';

  @override
  String get readingMode => 'وضع القراءة';

  @override
  String get fit => 'ملاءمة';

  @override
  String get paperPageTurn => 'Paper turn (single-page only)';

  @override
  String get background => 'الخلفية';

  @override
  String get colourFilter => 'مرشّح الألوان';

  @override
  String get orientationLock => 'قفل الاتجاه';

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
  String get doublePageLandscape => 'صفحتان متجاورتان (أفقي)';

  @override
  String get pairFacingPagesInALandscapeSpread =>
      'اقتران الصفحات المتقابلة في عرض أفقي';

  @override
  String get cropBorders => 'قصّ الحدود';

  @override
  String get trimNearUniformEdgeMarginsFromAPage =>
      'اقتطاع هوامش الحواف المتشابهة من الصفحة';

  @override
  String get preloadPages => 'تحميل الصفحات مسبقًا';

  @override
  String get showPageNumber => 'Show page number';

  @override
  String get keepScreenOn => 'إبقاء الشاشة مضاءة';

  @override
  String get readerFullscreen => 'ملء الشاشة';

  @override
  String get tapZones => 'مناطق اللمس';

  @override
  String get whatTappingEachPartOfThePageDoes =>
      'وظيفة اللمس على كل جزء من الصفحة';

  @override
  String get font => 'الخط';

  @override
  String get addFont => 'إضافة خط';

  @override
  String get couldntAddFont => 'تعذّرت إضافة هذا الخط';

  @override
  String get theme => 'السمة';

  @override
  String get fontSize => 'حجم الخط';

  @override
  String get lineHeight => 'ارتفاع السطر';

  @override
  String get margin => 'الهامش';

  @override
  String get justifyText => 'ضبط النص';

  @override
  String get textDirection => 'اتجاه النص';

  @override
  String get paragraphSpacing => 'تباعد الفقرات';

  @override
  String get paginated => 'مقسّم إلى صفحات';

  @override
  String get bookStylePagesInsteadOfAContinuousScroll =>
      'صفحات بأسلوب الكتاب بدل التمرير المتصل';

  @override
  String get enableNSFWSources => 'تفعيل مصادر محتوى البالغين؟';

  @override
  String get showNSFWAniyomiSources =>
      'إظهار مصادر Aniyomi المحتوىية للبالغين؟';

  @override
  String get incognitoMode => 'وضع التصفح الخفي';

  @override
  String get pauseHistoryTrackingDiscordPresence =>
      'إيقاف السجل والتتبّع وحضور Discord مؤقتًا';

  @override
  String get enableNSFWSources2 => 'تفعيل مصادر محتوى البالغين';

  @override
  String get showSourcesMarked18 => 'إظهار المصادر المصنّفة 18+';

  @override
  String get showNSFWSources => 'إظهار مصادر محتوى البالغين';

  @override
  String get adultAniyomiExtensions => 'إضافات Aniyomi للبالغين';

  @override
  String get opensubtitlesAPIKey => 'مفتاح OpenSubtitles API';

  @override
  String get pasteYourKey => 'الصق مفتاحك';

  @override
  String get createAFreeKeyAtOpensubtitlesComConsumers =>
      'أنشئ مفتاحًا مجانيًا في opensubtitles.com ← Consumers.';

  @override
  String get shaderDownloadFailedCheckNetwork =>
      'فشل تنزيل الشيدر — تحقق من الشبكة';

  @override
  String get anime4kEnhancement => 'تحسين Anime4K';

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
  String get anime4kGPUTier => 'مستوى بطاقة GPU في Anime4K';

  @override
  String get cacheCleared => 'تم مسح ذاكرة التخزين المؤقت';

  @override
  String get videoBufferSize => 'حجم التخزين المؤقت للفيديو';

  @override
  String get videoBufferLength => 'مدة التخزين المؤقت للفيديو';

  @override
  String get playerInfoOverlay => 'طبقة معلومات المشغّل';

  @override
  String get defaultQuality => 'الجودة الافتراضية';

  @override
  String get videoDecoder => 'وحدة فك ترميز الفيديو';

  @override
  String get videoRenderer => 'عارض الفيديو';

  @override
  String get defaultAudio => 'الصوت الافتراضي';

  @override
  String get defaultSpeed => 'السرعة الافتراضية';

  @override
  String get doubleTapSkip => 'التخطي بالنقر المزدوج';

  @override
  String get closeConfirmation => 'تأكيد قبل الخروج';

  @override
  String get megaskipDuration => 'مدة التخطي السريع';

  @override
  String get defaultPlayer => 'المشغّل الافتراضي';

  @override
  String get defaultAudioAnimeSubDub => 'الصوت الافتراضي (أنمي مترجم/مدبلج)';

  @override
  String get builtIn => 'مدمج';

  @override
  String get playerControls => 'عناصر تحكم المشغّل';

  @override
  String get reorderOrHideTheButtonsOnThePlayerBar =>
      'أعد ترتيب أزرار شريط المشغّل أو أخفها';

  @override
  String get resumePlayback => 'استئناف التشغيل';

  @override
  String get continueFromWhereYouLeftOff => 'تابع من حيث توقفت';

  @override
  String get askBeforeJumping => 'اسأل قبل الانتقال';

  @override
  String get autoAddToMyList => 'الإضافة التلقائية إلى My List';

  @override
  String get addATitleToMyListWhenYouStartWatchingIt =>
      'أضف العرض إلى My List عند بدء مشاهدته';

  @override
  String get autoTrack => 'تتبّع تلقائي';

  @override
  String get confirm => 'تأكيد';

  @override
  String get autoplayNextEpisode => 'تشغيل الحلقة التالية تلقائيًا';

  @override
  String get autoSkipFillerEpisodes => 'تخطّي حلقات الحشو تلقائيًا';

  @override
  String get autoplayTrailer => 'تشغيل التريلر تلقائيًا';

  @override
  String get playATitleSTrailerOnItsDetailPage =>
      'تشغيل تريلر العرض في صفحة تفاصيله';

  @override
  String get playTrailersInHD => 'تشغيل التريلرات بدقة HD';

  @override
  String get skipIntroButton => 'زر تخطّي المقدمة';

  @override
  String get showSkipOpeningEndingOnAnimeWhenDetected =>
      'إظهار زر تخطّي المقدمة/النهاية في الأنمي (عند التعرّف عليها)';

  @override
  String get autoSkipOpening => 'تخطّي المقدمة تلقائيًا';

  @override
  String get jumpPastTheOPOnItsOwnNoTap => 'تخطّي المقدمة تلقائيًا دون لمس';

  @override
  String get autoSkipRecap => 'تخطّي الملخص تلقائيًا';

  @override
  String get jumpPastThePreviouslyOnRecapNoTap =>
      'تخطّي ملخص «ماذا سبق» تلقائيًا دون لمس';

  @override
  String get autoSkipEnding => 'تخطّي النهاية تلقائيًا';

  @override
  String get jumpPastTheEDOnItsOwnNoTap => 'تخطّي النهاية تلقائيًا دون لمس';

  @override
  String get megaskipButton => 'زر التخطي السريع';

  @override
  String get aJumpForwardButtonInThePlayerAnyVideo =>
      'زر تقديم داخل المشغّل (أي فيديو)';

  @override
  String get seekButton => 'إظهار أزرار الانتقال في الفيديو';

  @override
  String get seekButtonDescription => 'إظهار أزرار التقديم والرجوع في المشغّل';

  @override
  String get seekButtonDuration => 'مدة الانتقال';

  @override
  String get selectSeekButtonDurationDescription =>
      'حدّد مدة الانتقال لأزرار الانتقال';

  @override
  String get nativeTVPlayer => 'مشغّل التلفاز الأصلي';

  @override
  String get tvDecoderMode => 'TV decoder priority';

  @override
  String get tvDecoderHardwareOnly => 'Hardware only';

  @override
  String get tvDecoderHardwareFirst => 'Hardware first (software fallback)';

  @override
  String get tvDecoderSoftwareFirst => 'Software first (hardware fallback)';

  @override
  String get softwareAudioDolbyDTS => 'صوت برمجي (Dolby/DTS)';

  @override
  String get seekPreviewOnline => 'معاينة الانتقال (أونلاين)';

  @override
  String get thumbnailsWhileScrubbingStreamsCostsExtraData =>
      'صور مصغّرة أثناء التصفّح في البث — تستهلك بيانات إضافية';

  @override
  String get inAppMiniPlayer => 'In-app mini-player';

  @override
  String get inAppMiniPlayerSubtitle =>
      'Keep watching while browsing Hutatsu. Pinch to resize.';

  @override
  String get autoPictureInPicture => 'صورة داخل صورة تلقائيًا';

  @override
  String get shrinkToAFloatingWindowWhenYouLeaveTheApp =>
      'تصغيره إلى نافذة عائمة عند مغادرة التطبيق';

  @override
  String get showQualityLabel => 'إظهار شارة الجودة';

  @override
  String get plainQualityTextEG1080pOnTheTopBarRight =>
      'نص الجودة المجرّد (مثل 1080p) في الطرف الأيمن من الشريط العلوي';

  @override
  String get gestureControls => 'التحكم بالإيماءات';

  @override
  String get swipeLeftForBrightnessRightForVolume =>
      'اسحب لليسار للسطوع، ولليمين لمستوى الصوت';

  @override
  String get swipeToSeek => 'اسحب للانتقال';

  @override
  String get dragLeftOrRightAcrossTheVideoToScrub =>
      'اسحب يمينًا أو يسارًا فوق الفيديو للتنقل داخله';

  @override
  String get holdFor2Speed => 'اضغط مطولًا لسرعة ×2';

  @override
  String get longPressTheVideoToPlayAt2WhileHeld =>
      'اضغط مطولًا على الفيديو للتشغيل بسرعة ×2 أثناء الضغط';

  @override
  String get clearImageVideoCache => 'مسح ذاكرة تخزين الصور والفيديو المؤقتة';

  @override
  String get styledSubtitlesLibass => 'ترجمة منسّقة (libass)';

  @override
  String get subtitleStyle => 'نمط الترجمة';

  @override
  String get requiredForOnlineSubtitleSearch =>
      'مطلوب للبحث عن الترجمة عبر الإنترنت';

  @override
  String get subtitleLanguage => 'لغة الترجمة';

  @override
  String get autoDownloadSubtitles => 'تنزيل الترجمة تلقائيًا';

  @override
  String get whenTheSourceHasNoSubtitleInYourLanguage =>
      'عندما لا تتوفّر في المصدر ترجمة بلغتك';

  @override
  String get autoTranslateSubtitles => 'ترجمة الترجمة تلقائيًا';

  @override
  String get translateToYourLanguageOnPlayWhenTheSourceHasNone =>
      'ترجمة إلى لغتك عند التشغيل (عندما لا تتوفّر في المصدر)';

  @override
  String get translateSubtitlesTo => 'ترجمة الترجمة إلى';

  @override
  String get pickALanguage => 'اختر لغة';

  @override
  String get customColour => 'لون مخصص';

  @override
  String get materialYou => 'Material You';

  @override
  String get coloursFromYourWallpaper => 'ألوان من خلفيتك';

  @override
  String get pureBlackBackground => 'خلفية سوداء تمامًا';

  @override
  String get trueBlackForOLED => 'سواد تام لأجهزة OLED';

  @override
  String get posterBadges => 'شارات الأغلفة';

  @override
  String get qualityAndSubDubBadges => 'شارات التقييم والجودة ومترجم/مدبلج';

  @override
  String get animateLists => 'تحريك القوائم';

  @override
  String get cardsFadeInAsYouScroll => 'تتلاشى البطاقات للداخل أثناء التمرير';

  @override
  String get animationStyle => 'نمط الحركة';

  @override
  String get turnOffMaterialYouToPickAColourYourself =>
      'أوقف Material You لتختار اللون بنفسك';

  @override
  String get removableDrive => 'وحدة تخزين قابلة للإزالة';

  @override
  String get chooseFolder => 'اختر مجلدًا…';

  @override
  String get resetToDefault => 'إعادة التعيين إلى الافتراضي';

  @override
  String get connected => 'متصل';

  @override
  String get imageCacheCleared => 'تم مسح ذاكرة صور التخزين المؤقت';

  @override
  String get providerCacheCleared => 'تم مسح ذاكرة تخزين المزوّد المؤقتة';

  @override
  String get clearImageCache => 'مسح ذاكرة الصور المؤقتة';

  @override
  String get clearProviderCache => 'مسح ذاكرة المزوّد المؤقتة';

  @override
  String get showTitleE2 => 'عنوان العرض · الحلقة 2';

  @override
  String get pinned => 'مثبَّت';

  @override
  String get exoplayerSpikeDev => 'تجربة ExoPlayer (تطوير)';

  @override
  String get sp0TestSurfaceViewPlaybackSmoothness =>
      'SP0 — اختبار سلاسة التشغيل عبر SurfaceView';

  @override
  String get pasteDiscordToken => 'الصق رمز Discord';

  @override
  String get yourDiscordUserToken => 'رمز مستخدم Discord الخاص بك';

  @override
  String get pasteToken => 'الصق الرمز';

  @override
  String get useMobileDataForTorrents => 'استخدام بيانات الجوال للتورنت';

  @override
  String get discordConnected => 'تم اتصال Discord';

  @override
  String get disconnectDiscord => 'قطع اتصال Discord؟';

  @override
  String get notConfigured => 'غير مُهيّأ';

  @override
  String get aDiscordApplicationIDMustBeSetInTheBuildFirst =>
      'يجب ضبط معرّف تطبيق Discord في النسخة أولًا.';

  @override
  String get richPresence => 'الحضور الغني';

  @override
  String get showWhatYouReWatchingOnYourProfile =>
      'اعرض ما تشاهده في ملفك الشخصي';

  @override
  String get signInToLinkYourAccount => 'سجّل الدخول لربط حسابك';

  @override
  String get autoSync => 'مزامنة تلقائية';

  @override
  String
  get disconnectingHereOnlySignsThisTrackerOutOnTheTVYourPhoneStaysConnected =>
      'قطع الاتصال من هنا يُخرج هذا المتتبع من التلفاز فقط — يبقى هاتفك متصلًا.';

  @override
  String get continueWatching => 'متابعة المشاهدة';

  @override
  String get continueReading => 'متابعة القراءة';

  @override
  String get seeAll => 'عرض الكل';

  @override
  String get libraryLabel => 'المكتبة';

  @override
  String get sortBy => 'ترتيب حسب';

  @override
  String get newEpisodeBadges => 'New episode badges';

  @override
  String get comingSoonShort => 'Soon';

  @override
  String get newCategory => 'فئة جديدة';

  @override
  String get personaGym => 'شخصيات، صالات رياضية، …';

  @override
  String get deleteCategory => 'حذف الفئة';

  @override
  String get yourTitlesStayOnlyTheLabelGoes =>
      'عناوينك تبقى — التسمية وحدها هي التي تُحذف';

  @override
  String get renameCategory => 'إعادة تسمية الفئة';

  @override
  String get manageTrackers => 'إدارة المتتبعات';

  @override
  String get trackers => 'المتتبعات';

  @override
  String get showLabel => 'إظهار';

  @override
  String get couldnTLoadPullToRefresh => 'تعذّر التحميل — اسحب للتحديث';

  @override
  String get noTitlesInThisList => 'لا توجد عناوين في هذه القائمة';

  @override
  String get signInToBuildYourList => 'سجّل الدخول لبناء قائمتك';

  @override
  String get signInToBuildYourListDesc =>
      'Save and track your favourite anime, manga, and novels.';

  @override
  String get titlesYouAddAppearHere => 'العناوين التي تضيفها تظهر هنا';

  @override
  String get couldnTLoadTryAgainFromSettings =>
      'تعذّر التحميل — أعد المحاولة من الإعدادات';

  @override
  String get search2 => 'بحث…';

  @override
  String get voiceSearch => 'البحث الصوتي';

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
  String get allSources => 'كل المصادر';

  @override
  String get currentSource => 'المصدر الحالي';

  @override
  String get searchFailedTryAgain => 'فشل البحث — أعد المحاولة';

  @override
  String get searchForSomethingToWatch => 'ابحث عن شيء لمشاهدته';

  @override
  String get recentSearches => 'عمليات البحث الأخيرة';

  @override
  String get clearSearchHistory => 'مسح سجل البحث';

  @override
  String get checkTheSpellingOrTryADifferentTitle =>
      'تحقق من الإملاء أو جرّب عنوانًا مختلفًا.';

  @override
  String get browseSources => 'تصفح المصادر';

  @override
  String get thisSourceHasNoFilters => 'لا يحتوي هذا المصدر على عوامل تصفية';

  @override
  String get searchIn => 'البحث في';

  @override
  String get filters => 'عوامل التصفية';

  @override
  String get sourceFilters => 'تصفية المصدر';

  @override
  String get clearFilters => 'مسح عوامل التصفية';

  @override
  String get topPicks => 'الاختيار الأفضل';

  @override
  String get anime => 'أنمي';

  @override
  String get moviesSeries => 'أفلام ومسلسلات';

  @override
  String get noSourcesInstalled => 'لا توجد مصادر مثبّتة';

  @override
  String get fromYourResults => '· من نتائجك';

  @override
  String get any => 'أي';

  @override
  String get someSourcesDonTProvideGenres => 'بعض المصادر لا توفّر التصنيفات';

  @override
  String get searchInSources => 'البحث في المصادر';

  @override
  String get turnAllOff => 'إيقاف الكل';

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
  String get extensionsUpdated => 'تم تحديث الإضافات';

  @override
  String get incognito => 'تصفّح خفي';

  @override
  String get reconnectToSync => 'أعد الاتصال للمزامنة';

  @override
  String get yourSessionExpiredTapToSignInAndSyncYourLibrary =>
      'انتهت جلستك — اضغط لتسجيل الدخول ومزامنة مكتبتك.';

  @override
  String get solveCloudflare => 'حل تحدي Cloudflare';

  @override
  String get switchSource => 'تبديل المصدر';

  @override
  String get moviesTV => 'أفلام وتلفاز';

  @override
  String get couldnTLoadComingSoonPullToRefresh =>
      'تعذّر تحميل «قريبًا» — اسحب للتحديث.';

  @override
  String get streamURL => 'رابط البث';

  @override
  String get exoplayerSurfaceViewSpikeSP0 =>
      'تجربة ExoPlayer مع SurfaceView (SP0)';

  @override
  String get episodes => 'الحلقات';

  @override
  String get season => 'الموسم';

  @override
  String get jumpToEpisode => 'انتقل إلى الحلقة…';

  @override
  String get preferredLanguage => 'اللغة المفضّلة…';

  @override
  String get searchOnline => 'بحث عبر الإنترنت…';

  @override
  String get onlineSubtitles => 'ترجمة عبر الإنترنت';

  @override
  String get audioSubs => 'الصوت والترجمة';

  @override
  String get nextEpisode => 'الحلقة التالية';

  @override
  String get colour => 'اللون';

  @override
  String get snapshot => 'لقطة شاشة';

  @override
  String get sleepTimer => 'مؤقّت النوم';

  @override
  String get pictureInPicture => 'صورة داخل صورة';

  @override
  String get switchPlayer => 'Switch Player';

  @override
  String get cast => 'البث';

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
  String get playbackStats => 'إحصاءات التشغيل';

  @override
  String get sleepTimerOn => 'مؤقّت النوم مُفعّل';

  @override
  String get lockControls => 'قفل عناصر التحكم';

  @override
  String get chat => 'الدردشة';

  @override
  String get previousEpisode => 'الحلقة السابقة';

  @override
  String get nextEpisode2 => 'الحلقة التالية';

  @override
  String get translated => 'مترجمة';

  @override
  String get thisSourceCanTBeCastTryAnotherSource =>
      'لا يمكن بث هذا المصدر — جرّب مصدرًا آخر.';

  @override
  String get rewind10Seconds => 'رجوع 10 ثوانٍ';

  @override
  String get forward10Seconds => 'تقديم 10 ثوانٍ';

  @override
  String get stopCasting => 'إيقاف البث';

  @override
  String get usingTheBuiltInPlayerForThisSource =>
      'يجري استخدام المشغّل المدمج لهذا المصدر.';

  @override
  String get closeVideo => 'إغلاق الفيديو؟';

  @override
  String get areYouSureYouWantToCloseTheVideo =>
      'هل أنت متأكد من إغلاق الفيديو؟';

  @override
  String get downloadInSettings => 'التنزيل في الإعدادات';

  @override
  String get getTheAnime4KShaders06MBThenTurnItOn =>
      'احصل على ملفات Anime4K (~0.6 ميغابايت) ثم فعّلها';

  @override
  String get gpuTIER => 'مستوى GPU';

  @override
  String get endOfEpisode => 'نهاية الحلقة';

  @override
  String get closeAppWhenTimerEnds => 'إغلاق التطبيق عند انتهاء المؤقّت';

  @override
  String get exitTheAppToSaveBattery => 'اخرج من التطبيق لتوفير البطارية';

  @override
  String get playNow => 'شغّل الآن';

  @override
  String get skipRecap => 'تخطَّ الملخص';

  @override
  String get unlockControls => 'فتح قفل عناصر التحكم';

  @override
  String get tapToUnlock => 'اضغط لفتح القفل';

  @override
  String get subtitleDelay => 'تأخير الترجمة';

  @override
  String get audioDelay => 'تأخير الصوت';

  @override
  String get androidPlayer => 'مشغّل Android (تجريبي)';

  @override
  String get androidPlayerUnavailable => 'تعذّر تشغيل مشغّل Android';

  @override
  String get audioNormalization => 'تطبيع الصوت';

  @override
  String get searchSubtitlesOnline => 'ابحث عن ترجمة عبر الإنترنت';

  @override
  String get loadFromFile => 'تحميل من ملف…';

  @override
  String get translateSubtitles => 'ترجمة إلى…';

  @override
  String get language => 'اللغة:';

  @override
  String get movieOrShowTitle => 'عنوان الفيلم أو المسلسل';

  @override
  String get theQuickBrownFox => 'الثعلب البني السريع';

  @override
  String get seekBar => 'شريط الانتقال';

  @override
  String get autoScrollSettings => 'إعدادات التمرير التلقائي';

  @override
  String get autoScroll => 'تمرير تلقائي';

  @override
  String get touchThePageToPauseItPicksUpAgainWhenYouLetGo =>
      'المس الصفحة للإيقاف المؤقت — ويستأنف عند رفع إصبعك.';

  @override
  String get floatingButton => 'الزر العائم';

  @override
  String get nextChapter => 'الفصل التالي';

  @override
  String get orKeepPulling => 'أو اسحب مجددًا';

  @override
  String get thatSTheLastChapter => 'هذا هو الفصل الأخير.';

  @override
  String get readerSettings => 'إعدادات القارئ';

  @override
  String get noOtherChaptersLoadedYet => 'لم تُحمَّل فصول أخرى بعد';

  @override
  String get chapters => 'الفصول';

  @override
  String get direction => 'الاتجاه';

  @override
  String get autoWebtoonMode => 'وضع الويبتون التلقائي';

  @override
  String get pullToChangeChapter => 'اسحب لتغيير الفصل';

  @override
  String get volumeKeysTurnPages => 'أزرار الصوت تقلّب الصفحات';

  @override
  String get invertVolumeKeys => 'عكس أزرار الصوت';

  @override
  String get brightness => 'السطوع';

  @override
  String get previousChapter => 'الفصل السابق';

  @override
  String get thisTitle => 'هذا العنوان';

  @override
  String get nextChapter2 => 'الفصل التالي →';

  @override
  String get textSize => 'حجم النص';

  @override
  String get appliesStraightAway => 'يُطبَّق فورًا';

  @override
  String get left => 'اليسار';

  @override
  String get justify => 'ضبط';

  @override
  String get ltr => 'LTR';

  @override
  String get rtl => 'RTL';

  @override
  String get letterSpacing => 'تباعد الأحرف';

  @override
  String get wordSpacing => 'تباعد الكلمات';

  @override
  String get alignment => 'المحاذاة';

  @override
  String get a => 'A';

  @override
  String get searchEpisodes => 'ابحث في الحلقات';

  @override
  String get titleOrEpisodeNumber => 'العنوان أو رقم الحلقة';

  @override
  String get failedToLoadThisTitle => 'تعذّر تحميل هذا العنوان';

  @override
  String get offlineTitle => 'أنت غير متصل';

  @override
  String get offlineBody => 'تحقق من اتصالك وأعد المحاولة.';

  @override
  String get backOnline => 'Back online';

  @override
  String get noInternet => 'No internet connection';

  @override
  String get changeStatus => 'تغيير الحالة';

  @override
  String get tracking => 'التتبّع';

  @override
  String get noEpisodesAvailableFromThisSource =>
      'لا توجد حلقات متاحة من هذا المصدر';

  @override
  String get episodesNotYetAired => 'Episodes not yet aired — check back later';

  @override
  String get noEpisodesMatchYourSearch => 'لا توجد حلقات تطابق بحثك';

  @override
  String get everyChapterIsAlreadyDownloaded => 'كل الفصول منزّلة بالفعل';

  @override
  String get downloadChapters => 'تنزيل الفصول';

  @override
  String get thisWillTakeAWhileAndUseALotOfStorage =>
      'سيستغرق هذا وقتًا طويلًا ويستهلك مساحة تخزين كبيرة';

  @override
  String get findEpisode => 'ابحث عن حلقة';

  @override
  String get findChapter => 'Find chapter';

  @override
  String get refreshChapters => 'تحديث الفصول';

  @override
  String get refreshEpisodes => 'تحديث الحلقات';

  @override
  String get reverseList => 'عكس ترتيب القائمة';

  @override
  String get seasons => 'المواسم';

  @override
  String get goToEpisode => 'اذهب إلى الحلقة';

  @override
  String get episodeNumber => 'رقم الحلقة';

  @override
  String get cancelDownload => 'إلغاء التنزيل';

  @override
  String get downloaded => 'تم التنزيل';

  @override
  String get downloadChapter => 'تنزيل الفصل';

  @override
  String get deleteDownload => 'حذف التنزيل';

  @override
  String get resumeDownload => 'استئناف التنزيل';

  @override
  String get status => 'الحالة';

  @override
  String get year => 'السنة';

  @override
  String get studio => 'الاستوديو';

  @override
  String get genres => 'التصنيفات';

  @override
  String get synopsis => 'نبذة';

  @override
  String get readMore => 'اقرأ المزيد';

  @override
  String get downloadChooseServer => 'تنزيل · اختر خادمًا';

  @override
  String get noDownloadSourcesFound => 'لم يُعثر على مصادر للتنزيل';

  @override
  String get audio => 'الصوت';

  @override
  String get noEpisodesMatch => 'لا توجد حلقات مطابقة';

  @override
  String get selectEpisodes => 'اختر الحلقات';

  @override
  String get startFrom => 'ابدأ من';

  @override
  String get jumpToEpisode2 => 'انتقل إلى الحلقة';

  @override
  String get downloadEpisodes => 'تنزيل الحلقات';

  @override
  String get noEpisodes => 'لا توجد حلقات';

  @override
  String get dub2 => 'مدبلج';

  @override
  String get autoBestAvailable => 'تلقائي · الأفضل المتاح';

  @override
  String get linksReloaded => 'أُعيد تحميل الروابط';

  @override
  String get noSourcesFoundForThisEpisode => 'لم يُعثر على مصادر لهذه الحلقة';

  @override
  String get starring => 'طاقم العمل';

  @override
  String get creators => 'صنّاع العمل';

  @override
  String get notify => 'إشعار';

  @override
  String get stopAlerts => 'إيقاف التنبيهات';

  @override
  String get trackedEditStatusScoreProgress =>
      'متتبَّع — عدّل الحالة والتقييم والتقدّم';

  @override
  String get openSourceSite => 'فتح موقع المصدر';

  @override
  String get signInToSource => 'تسجيل الدخول';

  @override
  String get welcomeBack => 'مرحبًا بعودتك';

  @override
  String get signInToSyncYourListAcrossDevices =>
      'سجّل الدخول لمزامنة قائمتك عبر أجهزتك.';

  @override
  String get logIn => 'تسجيل الدخول';

  @override
  String get passwordMustBeAtLeast8Characters =>
      'يجب أن تتكوّن كلمة المرور من 8 أحرف على الأقل';

  @override
  String get createAccount => 'إنشاء حساب';

  @override
  String get saveYourListAndContinueWatchingAnywhere =>
      'احفظ قائمتك وتابع المشاهدة من أي مكان.';

  @override
  String get notSignedIn => 'غير مسجّل الدخول';

  @override
  String get noAccountConnected => 'لا يوجد حساب متصل';

  @override
  String get haveTheApp => 'لديك التطبيق؟';

  @override
  String get noApp => 'ليس لديك التطبيق؟';

  @override
  String get resetPassword => 'إعادة تعيين كلمة المرور';

  @override
  String get youExampleCom => 'you@example.com';

  @override
  String get sendLink => 'إرسال الرابط';

  @override
  String get email => 'البريد الإلكتروني';

  @override
  String get password => 'كلمة المرور';

  @override
  String get forgotPassword => 'نسيت كلمة المرور؟';

  @override
  String get name => 'الاسم';

  @override
  String get password8Characters => 'كلمة المرور (8 أحرف فأكثر)';

  @override
  String get editName => 'تعديل الاسم';

  @override
  String get yourName => 'اسمك';

  @override
  String get couldnTUpdateYourName => 'تعذّر تحديث اسمك';

  @override
  String get pairATV => 'إقران تلفاز';

  @override
  String get addPhoto => 'إضافة صورة';

  @override
  String get backUpBeforeLoggingOut =>
      'هل تريد إنشاء نسخة احتياطية قبل تسجيل الخروج؟';

  @override
  String get logOutAnyway => 'سجّل الخروج على أي حال';

  @override
  String get reconnect => 'إعادة الاتصال';

  @override
  String get signInWithYourPhone => 'سجّل الدخول بهاتفك';

  @override
  String get signingIn => 'جارٍ تسجيل الدخول…';

  @override
  String get getANewCode => 'احصل على رمز جديد';

  @override
  String get sendTrackers => 'إرسال المتتبعات';

  @override
  String get chooseTrackersToSend => 'اختر المتتبعات المراد إرسالها';

  @override
  String get sendToTV => 'إرسال إلى التلفاز';

  @override
  String get signInToYourAccountFirstNthenPairYourTV =>
      'سجّل الدخول إلى حسابك أولًا،\nثم أقرن تلفازك.';

  @override
  String get enterTheCodeFromYourTV => 'أدخل الرمز الظاهر على تلفازك';

  @override
  String get abcd2345 => 'ABCD 2345';

  @override
  String get thisTVWillSignIntoYourAccountYouCanSignItOutLater =>
      'سيُسجَّل هذا التلفاز في حسابك. ويمكنك إخراجه لاحقًا.';

  @override
  String get alsoSendYourTrackersAniListMyAnimeListSimkl =>
      'إرسال متتبعاتك أيضًا (AniList، MyAnimeList، Simkl)';

  @override
  String get yourTVIsSignedIn => 'تلفازك مسجّل الدخول';

  @override
  String get itShouldSwitchToYourAccountInAMoment =>
      'سيتحوّل إلى حسابك بعد لحظات.';

  @override
  String get backedUpToCloud => 'تم إنشاء نسخة احتياطية في السحابة';

  @override
  String get couldnTSaveTheBackupFileStoragePermissionMayBeNeeded =>
      'تعذّر حفظ ملف النسخة الاحتياطية — قد يلزم إذن التخزين.';

  @override
  String get noCloudBackupFound => 'لم يُعثر على نسخة احتياطية في السحابة';

  @override
  String get thatFileIsnTAValidBackup => 'هذا الملف ليس نسخة احتياطية صالحة.';

  @override
  String get pickABackup => 'اختر نسخة احتياطية';

  @override
  String get couldnTReadThatBackupFile => 'تعذّرت قراءة ملف النسخة الاحتياطية.';

  @override
  String get restoreComplete => 'اكتملت الاستعادة';

  @override
  String get saveToAFile => 'حفظ في ملف';

  @override
  String get saveABackupFileToYourDownloadsFolder =>
      'احفظ ملف نسخة احتياطية في مجلد التنزيلات';

  @override
  String get backUpToCloud => 'إنشاء نسخة احتياطية في السحابة';

  @override
  String get saveACopyToYourAccountNeedsSignIn =>
      'احفظ نسخة في حسابك · يتطلب تسجيل الدخول';

  @override
  String get restoreFromAFile => 'استعادة من ملف';

  @override
  String get pickABackupFileYouSavedEarlier =>
      'اختر ملف نسخة احتياطية حفظته سابقًا';

  @override
  String get restoreFromCloud => 'استعادة من السحابة';

  @override
  String get bringBackYourLatestCloudBackup =>
      'استعد آخر نسخة احتياطية في السحابة';

  @override
  String get episodesYouDownloadAppearHere => 'الحلقات التي تنزّلها تظهر هنا';

  @override
  String get deleteAllEpisodes => 'حذف كل الحلقات';

  @override
  String get deleteAllDownloads => 'حذف كل التنزيلات؟';

  @override
  String get deleteAll => 'حذف الكل';

  @override
  String get changeDownloadFolder => 'تغيير مجلد التنزيل';

  @override
  String get savingTo => 'يُحفظ في';

  @override
  String get needsAFileManagerAppOnTheTV =>
      'يتطلب تطبيق إدارة ملفات على التلفاز';

  @override
  String get downloadLocation => 'موقع التنزيل';

  @override
  String get novelChaptersYouDownloadAppearHere =>
      'فصول الروايات التي تنزّلها تظهر هنا';

  @override
  String get stopDownloading => 'إيقاف التنزيل؟';

  @override
  String get keepGoing => 'متابعة';

  @override
  String get stopAll => 'إيقاف الكل';

  @override
  String get searchDownloads => 'ابحث في التنزيلات';

  @override
  String get deleteAllChapters => 'حذف كل الفصول';

  @override
  String get deleteAllChapters2 => 'حذف كل الفصول؟';

  @override
  String get chapter => 'الفصل';

  @override
  String get downloadSettings => 'إعدادات التنزيل';

  @override
  String get parallelDownloads => 'تنزيلات متوازية';

  @override
  String get connectionsPerDownload => 'الاتصالات لكل تنزيل';

  @override
  String get novels => 'الروايات';

  @override
  String get noDownloadsMatchYourSearch => 'لا توجد تنزيلات تطابق بحثك';

  @override
  String get collapseAll => 'طيّ الكل';

  @override
  String get requestedControl => 'طُلب التحكم';

  @override
  String get noParticipantsYet => 'لا يوجد مشاركون بعد';

  @override
  String get guest => 'ضيف';

  @override
  String get wantsControl => 'يطلب التحكم';

  @override
  String get giveControl => 'منح التحكم';

  @override
  String get hostControlsPlayback => 'المضيف يتحكم في التشغيل';

  @override
  String get requestControl => 'طلب التحكم';

  @override
  String get inviteCopied => 'نُسخت الدعوة';

  @override
  String get roomChat => 'دردشة الغرفة';

  @override
  String get noMessagesYet => 'لا توجد رسائل بعد';

  @override
  String get message => 'رسالة…';

  @override
  String get invite => 'دعوة';

  @override
  String get watchTogether => 'المشاهدة معًا';

  @override
  String get createARoom => 'إنشاء غرفة';

  @override
  String get joinWithACode => 'الانضمام برمز';

  @override
  String get roomNotFound => 'لم يُعثر على الغرفة';

  @override
  String get enterRoomCode => 'أدخل رمز الغرفة';

  @override
  String get eGABC234 => 'مثال: ABC234';

  @override
  String get hostIsChoosing => 'المضيف يختار…';

  @override
  String get youLlStartWatchingAutomaticallyWhenTheHostPlaysSomething =>
      'ستبدأ المشاهدة تلقائيًا عندما يشغّل المضيف شيئًا.';

  @override
  String get participants => 'المشاركون';

  @override
  String get signInToUseWatchParty => 'سجّل الدخول لاستخدام المشاهدة الجماعية';

  @override
  String get youReAlreadyInAParty => 'أنت بالفعل داخل جلسة';

  @override
  String get watchTogether2 => 'شاهد معًا';

  @override
  String get createAPartyAndInviteFriendsOrJoinAnExistingOneWithACode =>
      'أنشئ جلسة وادعُ أصدقاءك، أو انضم إلى جلسة موجودة برمز.';

  @override
  String get aniyomiIsnTAvailableOnThisDevice =>
      'Aniyomi غير متاح على هذا الجهاز.';

  @override
  String get installed => 'مثبَّتة';

  @override
  String get repositories => 'المستودعات';

  @override
  String get languages => 'اللغات';

  @override
  String get addAniyomiRepo => 'إضافة مستودع Aniyomi';

  @override
  String get noAniyomiSourcesInstalled => 'لا توجد مصادر Aniyomi مثبّتة.';

  @override
  String get removeRepo => 'إزالة المستودع؟';

  @override
  String get noAniyomiReposAddedYetNPressAddAniyomiRepoToAddOne =>
      'لم تُضَف أي مستودعات Aniyomi بعد.\nاضغط «إضافة مستودع Aniyomi» لإضافة واحد.';

  @override
  String get addRepository => 'إضافة مستودع';

  @override
  String get searchNovelSources => 'ابحث في مصادر الروايات';

  @override
  String get noSourcesInstalledYet => 'لا توجد مصادر مثبّتة بعد.';

  @override
  String get addNovelRepo => 'إضافة مستودع روايات';

  @override
  String get removeRepository => 'إزالة المستودع';

  @override
  String get noSourcesInThisRepo => 'لا توجد مصادر في هذا المستودع.';

  @override
  String get addRepo => 'إضافة مستودع';

  @override
  String get noProvidersInstalled => 'لا توجد مزوّدات مثبّتة.';

  @override
  String get noSourcesInThisRepoYet => 'لا توجد مصادر في هذا المستودع بعد.';

  @override
  String get leaveBlankToUseTheRepoSOwnName =>
      'اتركه فارغًا لاستخدام اسم المستودع نفسه';

  @override
  String get addCloudStreamRepo => 'إضافة مستودع CloudStream';

  @override
  String get noCloudStreamSourcesInstalled =>
      'لا توجد مصادر CloudStream مثبّتة.';

  @override
  String get cloudstream => 'cloudstream';

  @override
  String get sourceSettings => 'إعدادات المصدر';

  @override
  String get otherSettings => 'إعدادات أخرى';

  @override
  String get otherSettingsSubtitle =>
      'لهذا المصدر إعدادات لا يمكننا عرضها هنا بعد';

  @override
  String get sourceDomain => 'نطاق المصدر';

  @override
  String get sourceDomainHint => 'اتركه فارغًا لاستخدام نطاق المصدر نفسه.';

  @override
  String resetSourceDataConfirm(String name) {
    return 'إعادة تعيين البيانات المحفوظة لـ $name؟ سيؤدي هذا إلى مسح إعداداته المحفوظة وتسجيل دخوله وملفات تعريف الارتباط. تبقى قائمتك وسجلك وتنزيلاتك دون مساس.';
  }

  @override
  String get removeRepository2 => 'إزالة المستودع؟';

  @override
  String get removeThisRepositoryAndItsSources => 'إزالة هذا المستودع ومصادره؟';

  @override
  String get removed => 'تمت الإزالة';

  @override
  String get alreadyUpToDate => 'محدَّث بالفعل';

  @override
  String get removeRepo2 => 'إزالة المستودع';

  @override
  String get noInstallableSourcesFoundInThisRepo =>
      'لم يُعثر على مصادر قابلة للتثبيت في هذا المستودع.';

  @override
  String get thisRemovesTheSourceFromYourInstalledList =>
      'سيؤدي هذا إلى إزالة المصدر من قائمة المصادر المثبّتة لديك.';

  @override
  String get addCSRepo => 'إضافة مستودع CS';

  @override
  String get cloudstreamIsnTAvailableOnThisDevice =>
      'CloudStream غير متاح على هذا الجهاز.';

  @override
  String get checkUpdates => 'التحقق من التحديثات';

  @override
  String get pasteACloudStreamRepositoryURL => 'الصق رابط مستودع CloudStream.';

  @override
  String get reTest => 'إعادة الاختبار';

  @override
  String get noEnabledSourcesToTest => 'لا توجد مصادر مفعّلة للاختبار.';

  @override
  String get notSearched => 'لم يُبحث';

  @override
  String get thisSourceHasNoSettings => 'لا إعدادات لهذا المصدر';

  @override
  String get resetToDefaults => 'إعادة التعيين إلى الافتراضيات';

  @override
  String get providerSettings => 'إعدادات المزوّد';

  @override
  String get openThisSourceSOwnSettingsEGServerLanguage =>
      'افتح إعدادات هذا المصدر الخاصة (مثل الخادم واللغة)';

  @override
  String get theProviderWillBeRemovedFromYourInstalledSources =>
      'سيُزال المزوّد من مصادرك المثبّتة.';

  @override
  String get addMihonRepo => 'إضافة مستودع Mihon';

  @override
  String get addTsundokuRepo => 'إضافة مستودع Tsundoku';

  @override
  String get addIReaderRepo => 'إضافة مستودع IReader';

  @override
  String get noTsundokuReposAddedYetNTapAddTsundokuRepoToAddOne =>
      'لا توجد مستودعات Tsundoku بعد.\\nاضغط \"إضافة مستودع Tsundoku\" للإضافة.';

  @override
  String get noIReaderReposAddedYetNTapAddIReaderRepoToAddOne =>
      'لا توجد مستودعات IReader بعد.\\nاضغط \"إضافة مستودع IReader\" للإضافة.';

  @override
  String get noMihonReposAddedYetNTapAddMihonRepoToAddOne =>
      'لم تُضَف أي مستودعات Mihon بعد.\nاضغط «إضافة مستودع Mihon» لإضافة واحد.';

  @override
  String get n1Update => 'تحديث واحد';

  @override
  String get noExtensionsFoundInThisRepo =>
      'لم يُعثر على إضافات في هذا المستودع.';

  @override
  String get thisRemovesTheExtensionFromYourInstalledSources =>
      'سيؤدي هذا إلى إزالة الإضافة من مصادرك المثبّتة.';

  @override
  String get noMihonSourcesInstalled => 'لا توجد مصادر Mihon مثبّتة.';

  @override
  String get noTsundokuSourcesInstalled => 'لا توجد مصادر Tsundoku مثبّتة.';

  @override
  String get noIReaderSourcesInstalled => 'لا توجد مصادر IReader مثبّتة.';

  @override
  String get noAniyomiReposAddedYetNTapAddAniyomiRepoToAddOne =>
      'لم تُضَف أي مستودعات Aniyomi بعد.\nاضغط «إضافة مستودع Aniyomi» لإضافة واحد.';

  @override
  String get clearAll => 'مسح الكل';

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
  String get nothingWatchedYet => 'لم تشاهد شيئًا بعد';

  @override
  String get nothingReadYet => 'لم تقرأ شيئًا بعد';

  @override
  String get checkingForNewEpisodes => 'جارٍ البحث عن حلقات جديدة…';

  @override
  String get checkNow => 'تحقّق الآن';

  @override
  String get turnOff => 'إيقاف';

  @override
  String get joinBetaUpdates => 'الانضمام إلى التحديثات التجريبية؟';

  @override
  String get joinBeta => 'انضم إلى النسخة التجريبية';

  @override
  String get whatSNew => 'ما الجديد';

  @override
  String get categories => 'الفئات';

  @override
  String get moviesSeries2 => 'أفلام/مسلسلات';

  @override
  String get longPressASourceToPinItToTheTop =>
      'اضغط مطولًا على مصدر لتثبيته في الأعلى';

  @override
  String get searchSources => 'ابحث في المصادر';

  @override
  String get justLook => 'مجرد معاينة';

  @override
  String get moveProgressHere => 'انقل التقدّم إلى هنا';

  @override
  String get newAniListList => 'قائمة AniList جديدة';

  @override
  String get rewatchingFavourites => 'إعادة المشاهدة، المفضلة، …';

  @override
  String get anilistCustomLists => 'قوائم AniList المخصّصة';

  @override
  String get savedToYourAniListAccount => 'حُفظ في حساب AniList الخاص بك';

  @override
  String get newList => 'قائمة جديدة';

  @override
  String get createsItOnAniList => 'ينشئها على AniList';

  @override
  String get yourTrackersDisagree => 'متتبعاتك غير متفقة';

  @override
  String get applyingSetsThemAllToTheNumberBelow =>
      'سيضبط التطبيق جميعها على الرقم أدناه.';

  @override
  String get wrongTitleChangeMatch => 'عنوان خاطئ؟ غيّر المطابقة';

  @override
  String get searchTheCorrectTitle => 'ابحث عن العنوان الصحيح…';

  @override
  String get noMatchesFound => 'لم يُعثر على مطابقات';

  @override
  String get removeFromMyList => 'إزالة من My List';

  @override
  String get details => 'التفاصيل';

  @override
  String get noDescriptionAvailable => 'لا يتوفّر وصف.';

  @override
  String get playWith => 'التشغيل باستخدام…';

  @override
  String get playMirror => 'تشغيل المرآة';

  @override
  String get chooseLinkFirst => 'Choose link before playing';

  @override
  String get chooseLinkFirstSubtitle =>
      'Show the link list every time you play an episode';

  @override
  String get chooseTheSourceBeforeItStarts => 'اختر المصدر قبل بدء التشغيل';

  @override
  String get reloadLinks => 'إعادة تحميل الروابط';

  @override
  String get fetchFreshStreamsIfPlaybackKeepsFailing =>
      'اجلب بثودًا جديدة إذا فشل التشغيل一再ًا';

  @override
  String get alsoUpdatesYourConnectedTrackers => 'يحدّث متتبعاتك المتصلة أيضًا';

  @override
  String get markThisAndAllAboveAsWatched =>
      'ضع علامة «تمت مشاهدته» لهذه الحلقة وما فوقها';

  @override
  String get playThisEpisodeWith => 'تشغيل هذه الحلقة باستخدام';

  @override
  String get builtInPlayer => 'المشغّل المدمج';

  @override
  String get mpvPlayer => 'mpv';

  @override
  String get otherApps => 'تطبيقات أخرى';

  @override
  String get seeAll2 => 'عرض الكل';

  @override
  String get webView => 'WebView';

  @override
  String get openInBrowser => 'فتح في المتصفّح';

  @override
  String get markAsRead => 'وضع علامة مقروء';

  @override
  String get copyLink => 'نسخ الرابط';

  @override
  String get removeTracking => 'إزالة التتبّع';

  @override
  String get noTrackersConnectedNConnectOneInSettingsConnections =>
      'لا يوجد متتبعات متصلة.\nوصّل واحدًا في الإعدادات ← الاتصالات.';

  @override
  String get syncAllAtOnce => 'مزامنة الكل دفعة واحدة';

  @override
  String get addTracking => 'إضافة تتبّع';

  @override
  String get addToYourList => 'إضافة إلى قائمتك';

  @override
  String get removeFromList => 'إزالة من القائمة';

  @override
  String get customLists => 'قوائم مخصّصة';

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
  String get notInAny => 'ليس في أيٍّ منها';

  @override
  String get status2 => 'الحالة';

  @override
  String get applyChanges => 'تطبيق التغييرات';

  @override
  String get navigationBar => 'شريط التنقل';

  @override
  String get navigationBarSubtitle => 'علامات التبويب المعروضة وترتيبها';

  @override
  String get navDockBehavior => 'Dock behavior';

  @override
  String get keepDockExpanded => 'Keep dock expanded';

  @override
  String get keepDockExpandedSubtitle =>
      'Keep the labels visible while scrolling';

  @override
  String connectedCount(int count) {
    return '$count متصلة';
  }

  @override
  String get syncLibraryAlreadySynced => 'مكتبتك متزامنة بالفعل مع هذا الحساب.';

  @override
  String syncLibraryPushed(int history, int list) {
    return 'زُمن $history من السجل + $list عنصر قائمة إلى حسابك.';
  }

  @override
  String navTabsOnBar(int count, int max) {
    return 'على الشريط · $count/$max';
  }

  @override
  String episodeAirsIn(int episode, String when) {
    return 'الحلقة $episode · $when';
  }

  @override
  String get duration => 'المدة';

  @override
  String get score => 'التقييم';

  @override
  String get popularity => 'الشعبية';

  @override
  String get favourites => 'Favourites';

  @override
  String get sourceMaterial => 'العمل الأصلي';

  @override
  String get country => 'البلد';

  @override
  String get aired => 'بُث في';

  @override
  String get nativeTitle => 'العنوان الأصلي';

  @override
  String get alsoKnownAs => 'معروف أيضًا بـ';

  @override
  String get tags => 'الوسوم';

  @override
  String showSpoilerTags(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'إظهار # وسم حرق',
      many: 'إظهار # وسم حرق',
      few: 'إظهار # وسوم حرق',
      two: 'إظهار # وسمَي حرق',
      one: 'إظهار # وسم حرق',
      zero: 'إظهار # وسم حرق',
    );
    return '$_temp0';
  }

  @override
  String get navTabsSwitcher => 'مبدّل الوضع';

  @override
  String get navTabsSwitcherWhy => 'يأخذ المقعد الأوسط';

  @override
  String get navTabsOpensOn => 'يُفتح عند بدء التشغيل';

  @override
  String get navTabsNotShown => 'غير معروض';

  @override
  String get navTabsEveryTabOnBar => 'كل علامات التبويب موجودة على الشريط.';

  @override
  String get searchMovesToHomeInZMode =>
      'ينتقل البحث إلى أعلى الرئيسية في Z Mode.';

  @override
  String navTabsHelp(int minTabs, int maxTabs) {
    return 'اسحب لإعادة الترتيب. تتّسع $minTabs–$maxTabs من علامات التبويب على الشريط، مع أخذ مبدّل الوضع المقعد الأوسط.\n\nالملف الشخصي مثبَّت لأنه المدخل الوحيد إلى الإعدادات — وإخفاؤه سيتركك دون طريق للعودة إلى هذه الشاشة. ويظهر جدول البث في وضع البث فقط؛ فليس هناك مواعيد بث تُعرض أثناء القراءة.';
  }

  @override
  String get navTabsStreamingOnly => 'وضع البث فقط';

  @override
  String get navTabsRemove => 'إزالة';

  @override
  String navTabsKeepMinTabs(int min) {
    return 'أبقِ $min من علامات التبويب على الأقل';
  }

  @override
  String get navTabsAdd => 'إضافة';

  @override
  String get navTabsBarFull => 'الشريط ممتلئ';

  @override
  String filterShowResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'إظهار # نتيجة',
      many: 'إظهار # نتيجة',
      few: 'إظهار # نتائج',
      two: 'إظهار # نتيجتين',
      one: 'إظهار # نتيجة',
      zero: 'إظهار # نتيجة',
    );
    return '$_temp0';
  }

  @override
  String addedCloudStreamSourcesCount(int count) {
    return 'تمت الإضافة — $count مصدر CloudStream متاح';
  }

  @override
  String failedToAddRepository(String error) {
    return 'تعذّرت إضافة المستودع: $error';
  }

  @override
  String get repositoryUrlLabel => 'رابط المستودع';

  @override
  String noResultsFor(String query) {
    return 'لا نتائج لـ «$query»';
  }

  @override
  String get yourSavedTitles => 'عناوينك المحفوظة';

  @override
  String myListPlusTrackers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'متتبع',
      many: 'متتبعًا',
      few: 'متتبعات',
      two: 'متتبعين',
      one: 'متتبع',
      zero: 'متتبع',
    );
    return 'My List + $count $_temp0';
  }

  @override
  String get sort => 'ترتيب';

  @override
  String get shuffle => 'اختر عشوائيًا';

  @override
  String get giveItAName => 'امنحها اسمًا';

  @override
  String get youAlreadyHaveThatOne => 'لديك واحد بهذا الاسم بالفعل';

  @override
  String get thatNameIsTaken => 'هذا الاسم محجوز';

  @override
  String get notConnected => 'غير متصل';

  @override
  String connectedWithViewer(String name) {
    return 'متصل · $name';
  }

  @override
  String get allTypes => 'كل الأنواع';

  @override
  String get nothingHereInThisFilter => 'لا شيء هنا ضمن هذا التصفية';

  @override
  String get noMangaHereInThisFilter => 'لا مانغا هنا ضمن هذا التصفية';

  @override
  String get noNovelsHereInThisFilter => 'لا روايات هنا ضمن هذا التصفية';

  @override
  String get mangaYouAddAppearHere => 'المانغا التي تضيفها تظهر هنا';

  @override
  String get novelsYouAddAppearHere => 'الروايات التي تضيفها تظهر هنا';

  @override
  String get relations => 'العلاقات';

  @override
  String get overview => 'Overview';

  @override
  String get director => 'Director';

  @override
  String get writer => 'Writer';

  @override
  String get characters => 'الشخصيات';

  @override
  String get noCastInformation => 'لا توجد معلومات عن طاقم العمل';

  @override
  String get noRelatedTitles => 'لا توجد عناوين ذات صلة';

  @override
  String get markedAsWatched => 'وُضعت علامة «تمت المشاهدة»';

  @override
  String get markedUnwatched => 'أُزيلت علامة المشاهدة';

  @override
  String markedEpisodesAsWatched(int count) {
    return 'وُضعت علامة «تمت المشاهدة» على $count حلقة';
  }

  @override
  String get openInBrowserSubtitle => 'اقرأ هذا الفصل على موقع المصدر نفسه';

  @override
  String get readingSettings => 'إعدادات القراءة';

  @override
  String get markedAsRead => 'وُضعت علامة «مقروء»';

  @override
  String get markedUnread => 'أُزيلت علامة القراءة';

  @override
  String markedChaptersAsRead(int count) {
    return 'وُضعت علامة «مقروء» على $count فصل';
  }

  @override
  String downloadChaptersQuestion(int count) {
    return 'تنزيل $count فصل؟';
  }

  @override
  String get cachedSourceJsFiles => 'ملفات .js للمصادر المخزّنة مؤقتًا';

  @override
  String disconnectTrackerQuestion(String name) {
    return 'قطع اتصال $name؟';
  }

  @override
  String trackerDisconnectBody(String name) {
    return 'ستتوقف المزامنة التلقائية. لن يتغيّر حسابك في $name — ويمكنك إعادة الاتصال في أي وقت.';
  }

  @override
  String connectedAs(String name) {
    return 'متصل باسم $name';
  }

  @override
  String trackerConnectionCanceled(String name) {
    return 'أُلغي الاتصال بـ $name';
  }

  @override
  String connectTracker(String name) {
    return 'اتصال $name';
  }

  @override
  String get connectingEllipsis => 'جارٍ الاتصال…';

  @override
  String updateTrackerAsYouWatch(String name) {
    return 'حدّث $name أثناء المشاهدة';
  }

  @override
  String findingTitle(String title) {
    return 'جارٍ البحث عن «$title»…';
  }

  @override
  String titleIsntOnThisSource(String title) {
    return '«$title» غير متاح في هذا المصدر';
  }

  @override
  String couldntOpenTitle(String title) {
    return 'تعذّر فتح «$title»';
  }

  @override
  String get noWebPageForThisSource => 'لا توجد صفحة ويب لهذا المصدر';

  @override
  String get couldNotOpenSourceSite => 'تعذّر فتح موقع المصدر';

  @override
  String notificationsOffFor(String title) {
    return 'الإشعارات موقوفة لـ «$title»';
  }

  @override
  String youllBeNotifiedOfNewEpisodesFor(String title) {
    return 'سيصلك إشعار بالحلقات الجديدة لـ «$title»';
  }

  @override
  String youllBeNotifiedOfNewChaptersFor(String title) {
    return 'سيصلك إشعار بالفصول الجديدة لـ «$title»';
  }

  @override
  String get external => 'خارجي';

  @override
  String episodeLabel(int number) {
    return 'الحلقة $number';
  }

  @override
  String downloadSeasonEpisode(int season, int episode) {
    return 'تنزيل S$season:E$episode';
  }

  @override
  String downloadEpisodeLabel(int episode) {
    return 'تنزيل E$episode';
  }

  @override
  String get continueLabel => 'متابعة';

  @override
  String continueEpisode(int episode) {
    return 'متابعة E$episode';
  }

  @override
  String get noEpisodesToDownload => 'لا توجد حلقات للتنزيل';

  @override
  String get addedToDownloads => 'أُضيفت إلى التنزيلات';

  @override
  String downloadingNEpisodes(int count) {
    return 'جارٍ تنزيل $count حلقة';
  }

  @override
  String get addToMyList => 'إضافة إلى My List';

  @override
  String get notifyOnNewChapters => 'إشعار عند الفصول الجديدة';

  @override
  String get notifyOnNewEpisodes => 'إشعار عند الحلقات الجديدة';

  @override
  String get allowNotificationsForAlerts =>
      'Allow notifications in Android settings to receive alerts.';

  @override
  String get syncStatusScoreProgress => 'مزامنة الحالة والتقييم والتقدّم';

  @override
  String seasonCount(int count) {
    return '$count مواسم';
  }

  @override
  String episodeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count حلقة',
      many: '$count حلقة',
      few: '$count حلقات',
      two: 'حلقتان',
      one: '$count حلقة',
      zero: '$count حلقة',
    );
    return '$_temp0';
  }

  @override
  String chapterCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count فصل',
      many: '$count فصلًا',
      few: '$count فصول',
      two: 'فصلان',
      one: '$count فصل',
      zero: '$count فصل',
    );
    return '$_temp0';
  }

  @override
  String get thisSourceNeedsSpecialHeadersUsingBuiltIn =>
      'يحتاج هذا المصدر إلى ترويسات خاصة لا يستطيع مشغّلك الخارجي إرسالها — يجري استخدام المشغّل المدمج.';

  @override
  String timerMinutes(int count) {
    return '$count دقيقة';
  }

  @override
  String couldNotLoadSubtitle(String error) {
    return 'تعذّر تحميل الترجمة: $error';
  }

  @override
  String get speed => 'السرعة';

  @override
  String get styledSubtitlesLibassSubtitle =>
      'تنسيق .ass أصلي — لافتات وكار يونغ. أعد فتح الحلقة لتطبيقه.';

  @override
  String couldntDownloadFile(String file) {
    return 'تعذّر تنزيل $file';
  }

  @override
  String get audioNormalizationSubtitle =>
      'يوازن مستوى الصوت — يعزّز الحوار الهادئ ويخفّض المشاهد الصاخبة';

  @override
  String get playbackSpeed => 'سرعة التشغيل';

  @override
  String get quality => 'الجودة';

  @override
  String get sources => 'المصادر';

  @override
  String get normalSpeed => 'عادية';

  @override
  String get subtitles => 'الترجمة';

  @override
  String preferredLanguageColon(String name) {
    return 'اللغة المفضّلة: $name';
  }

  @override
  String nextCount(int count) {
    return 'التالي $count';
  }

  @override
  String allCount(int count) {
    return 'الكل $count';
  }

  @override
  String notSavedCount(int count) {
    return '$count غير محفوظ';
  }

  @override
  String get airsIn => 'يُعرض بعد ';

  @override
  String get selectAll => 'تحديد الكل';

  @override
  String get best => 'الأفضل';

  @override
  String get direct => 'مستقيم';

  @override
  String get hls => 'HLS';

  @override
  String serverWithHost(int number, String host) {
    return 'خادم $number · $host';
  }

  @override
  String serverNumber(int number) {
    return 'خادم $number';
  }

  @override
  String downloadCountEpisodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تنزيل $count حلقة',
      many: 'تنزيل $count حلقة',
      few: 'تنزيل $count حلقات',
      two: 'تنزيل حلقتين',
      one: 'تنزيل حلقة واحدة',
      zero: 'تنزيل $count حلقة',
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
      'يعمل هذا فصلًا واحدًا في كل مرة وقد يستغرق وقتًا طويلًا. يمكنك إيقافه من التنزيلات.';

  @override
  String queuedChapters(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count فصل',
      many: '$count فصلًا',
      few: '$count فصول',
      two: 'فصلان',
      one: '$count فصل',
      zero: '$count فصل',
    );
    return 'في قائمة الانتظار: $_temp0';
  }

  @override
  String seasonNumber(int number) {
    return 'الموسم $number';
  }

  @override
  String get listView => 'عرض قائمة';

  @override
  String get gridView => 'عرض شبكي';

  @override
  String get refreshingChapters => 'جارٍ تحديث الفصول…';

  @override
  String get refreshingEpisodes => 'جارٍ تحديث الحلقات…';

  @override
  String chapterLabel(int number) {
    return 'الفصل $number';
  }

  @override
  String get continueBadge => 'متابعة';

  @override
  String get fillerBadge => 'حشو';

  @override
  String get downloadUnsupported => 'التنزيل غير مدعوم';

  @override
  String get retryDownload => 'إعادة محاولة التنزيل';

  @override
  String get downloadEpisode => 'تنزيل الحلقة';

  @override
  String get pauseDownload => 'إيقاف التنزيل مؤقتًا';

  @override
  String fromEpisode(int episode) {
    return 'من E$episode';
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
    return 'الحلقة $number، $title';
  }

  @override
  String searchColon(String query) {
    return 'بحث: $query';
  }

  @override
  String decoderColon(String label) {
    return 'وحدة فك الترميز · $label';
  }

  @override
  String get megaSkipDuration => 'مدة التخطي السريع';

  @override
  String get settingsTooltip => 'الإعدادات';

  @override
  String episodeCountWithRange(int count, String range) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count حلقة',
      many: '$count حلقة',
      few: '$count حلقات',
      two: 'حلقتان',
      one: '$count حلقة',
      zero: '$count حلقة',
    );
    return '$_temp0 · $range';
  }

  @override
  String get sourceTimedOut => 'انتهت المهلة';

  @override
  String get blockedByTheSite => 'محظور من الموقع';

  @override
  String get sourceCouldntBeReached => 'تعذّر الوصول إليه';

  @override
  String get thatSourceCouldNotBeReached => 'تعذّر الوصول إلى ذلك المصدر';

  @override
  String get noSourceCouldBeReached => 'تعذّر الوصول إلى أي مصدر';

  @override
  String andNMore(int count) {
    return 'و$count أخرى';
  }

  @override
  String get tryClearingYourFiltersOrSearchDifferentTitle =>
      'جرّب مسح عوامل التصفية أو البحث عن عنوان مختلف.';

  @override
  String noModeSourcesYet(String mode) {
    return 'لا توجد مصادر $mode بعد';
  }

  @override
  String get browseRepositories => 'تصفح المستودعات';

  @override
  String filteredSource(String source) {
    return 'مفلتر · $source';
  }

  @override
  String get turnAllOn => 'تشغيل الكل';

  @override
  String get sortUpper => 'ترتيب';

  @override
  String get typeUpper => 'النوع';

  @override
  String get audioUpper => 'الصوت';

  @override
  String get genreUpper => 'التصنيف';

  @override
  String get searchGroupMyLibrary => 'مكتبتي';

  @override
  String get searchGroupOffline => 'غير متصل';

  @override
  String get genreMatchAny => 'أيٌّ منها';

  @override
  String get genreMatchAll => 'كلها';

  @override
  String get filterPresets => 'قوالب جاهزة';

  @override
  String get saveFilterPreset => 'حفظ القالب';

  @override
  String get presetName => 'اسم القالب';

  @override
  String get movieLabel => 'فيلم';

  @override
  String get speakTheTitle => 'انطق العنوان';

  @override
  String get signedIn => 'مسجّل الدخول';

  @override
  String get syncYourListNav => 'زامن قائمتك';

  @override
  String get sourceNavLabel => 'المصدر';

  @override
  String get activeSourceHint => 'الحالي';

  @override
  String clearKindHistoryTitle(String kind) {
    return 'مسح سجل $kind؟';
  }

  @override
  String clearKindHistoryBody(String noun, String kind) {
    return 'سيؤدي هذا إلى إزالة كل $noun من سجل $kind. ويبقى سجلك الآخر وقائمتك وتنزيلاتك دون مساس.';
  }

  @override
  String get showsYouWatchWillAppearHere =>
      'العروض التي تشاهدها تظهر هنا لتتابع من حيث توقفت.';

  @override
  String get mangaYouReadWillAppearHere =>
      'المانغا التي تقرأها تظهر هنا لتتابع من حيث توقفت.';

  @override
  String get novelsYouReadWillAppearHere =>
      'الروايات التي تقرأها تظهر هنا لتتابع من حيث توقفت.';

  @override
  String episodeWatchedPct(int number, int percent) {
    return 'الحلقة $number · تمت مشاهدة $percent%';
  }

  @override
  String percentWatched(int percent) {
    return 'تمت مشاهدة $percent%';
  }

  @override
  String addSourceFromProvidersHint(String content) {
    return 'أضف مصدرًا من المزوّدات وسيظهر $content هنا.';
  }

  @override
  String continueDotEpisode(int episode) {
    return 'متابعة · E$episode';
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
  String get logOutQuestion => 'تسجيل الخروج؟';

  @override
  String get contentShows => 'عروض';

  @override
  String get contentManga => 'مانغا';

  @override
  String get contentNovels => 'روايات';

  @override
  String get historyKindWatch => 'المشاهدة';

  @override
  String get historyKindManga => 'المانغا';

  @override
  String get historyKindNovel => 'الرواية';

  @override
  String get historyNounShow => 'عرض';

  @override
  String get historyNounMangaItem => 'مانغا';

  @override
  String get historyNounNovelItem => 'رواية';

  @override
  String get qualityAndAudio => 'الجودة والصوت';

  @override
  String get sectionPlayer => 'المشغّل';

  @override
  String get sectionGestures => 'الإيماءات';

  @override
  String get sectionCache => 'ذاكرة التخزين المؤقت';

  @override
  String get gestures => 'الإيماءات';

  @override
  String get cache => 'ذاكرة التخزين المؤقت';

  @override
  String get social => 'الاجتماعي';

  @override
  String get appSection => 'التطبيق';

  @override
  String get team => 'الفريق';

  @override
  String get communityContributors => 'المساهمون من المجتمع';

  @override
  String get accentColour => 'لون التمييز';

  @override
  String get display => 'الشاشة';

  @override
  String get appIcon => 'أيقونة التطبيق';

  @override
  String get splashStyle => 'شاشة البداية';

  @override
  String get splashStyleBlurb => 'ما يُعرض أثناء بدء تشغيل التطبيق.';

  @override
  String get currentLocation => 'الموقع الحالي';

  @override
  String get availableDrives => 'وحدات التخزين المتاحة';

  @override
  String get dataSection => 'البيانات';

  @override
  String get modeLabel => 'الوضع';

  @override
  String get tapAZoneToChangeIt => 'اضغط على منطقة لتغييرها';

  @override
  String get supportTitle => 'الدعم';

  @override
  String enjoyingApp(String appName) {
    return 'هل تستمتع بـ $appName؟';
  }

  @override
  String donateBlurb(String appName) {
    return '$appName مجاني وخالٍ من الإعلانات. إن استحق مكانًا على شاشتك الرئيسية، فتبرّع صغيرًا يبقيه ينمو — ميزات جديدة وإصلاحات وتحديثات أسرع. كل مساهمة تفيد فعلًا. شكرًا لك! ♥';
  }

  @override
  String get upiIdCopied => 'نُسخ معرّف UPI';

  @override
  String get upiIndia => 'UPI · الهند';

  @override
  String get askBeforeJumpingSubtitle =>
      'فتح عنصر غير ذاك الذي توقفت عنده يعرض عليك المشاهدة دون تحريك تقدّمك';

  @override
  String get autoTrackSubtitle =>
      'حدّث AniList وMyAnimeList وSimkl أثناء مشاهدتك. وحتى مع الإيقاف يمكنك تتبّع عنوان يدويًا';

  @override
  String get closeConfirmationAsk => 'اسأل قبل مغادرة المشغّل';

  @override
  String get closeConfirmationDirect => 'اخرج فورًا';

  @override
  String get closeConfirmationDoubleBack => 'اضغط رجوع مرتين للخروج';

  @override
  String get autoSkipFillerSubtitle =>
      'تخطَّ حلقات الحشو عند الانتقال إلى الحلقة التالية (للأنمي فقط)';

  @override
  String get playTrailersInHDSubtitle =>
      'حتى 1080p عند التوفّر — ويرجع إلى الجودة القياسية عند عدمه. يستهلك بيانات أكثر';

  @override
  String get nativeTvPlayerSubtitle =>
      'موصى به. أوقفه فقط إن كنت تفضّل المشغّل القديم';

  @override
  String get softwareAudioSubtitle =>
      'شغّله فقط إذا كان صوت Dolby/DTS صامتًا — قد يكون غير مستقر على بعض أجهزة التلفاز';

  @override
  String get playerInfoOff => 'معطّل';

  @override
  String playerInfoFieldsCount(int count) {
    return '$count حقلًا (زر ⓘ)';
  }

  @override
  String downloadingPercent(int percent) {
    return 'جارٍ التنزيل… $percent%';
  }

  @override
  String get tapToDownloadShaders => 'اضغط لتنزيل ملفات الشيدر (~0.8 ميغابايت)';

  @override
  String get noOtherVideoAppsFound =>
      'لم يُعثر على تطبيقات فيديو أخرى. ثبّت MX Player أو VLC أو mpv أو Just Player أو Next Player.';

  @override
  String get externalApp => 'تطبيق خارجي';

  @override
  String get noSubsResumeSuffix => ' ·  بلا ترجمة/استئناف';

  @override
  String get pickWhatShowsOverVideo =>
      'اختر ما يظهر فوق الفيديو (يظهر مع عناصر التحكم). مثل خاصية «الإحصاءات المتقدّمة» في YouTube.';

  @override
  String get styledSubtitlesLibassSubtitlePlayback =>
      'تنسيق .ass أصلي — خطوط ومواضع وكار يونغ ولافتات. الأفضل للأنمي. ويُطبَّق من الحلقة التالية.';

  @override
  String get subtitleStyleSubtitle =>
      'الخط واللون والمحدّد والشفافية والحجم والموضع — مع معاينة مباشرة';

  @override
  String get keySavedOnlineSearchEnabled =>
      'حُفظ المفتاح — البحث عبر الإنترنت مُفعّل';

  @override
  String get incognitoModeBlurb =>
      'أثناء تفعيله تتوقف عمليات البحث وسجل المشاهدة وتسجيل التتبّع في المتتبعات وحضور Discord — ولا يُسجَّل أي شيء حتى تعطّله.';

  @override
  String get enableNsfwSourcesBody =>
      'يعرض هذا المصادر المصنّفة 18+ في قائمة المصادر ومبدّلها. لا تفعّله إلا إذا كنت تريد محتوى للبالغين.';

  @override
  String get showNsfwAniyomiSourcesBody =>
      'يعرض هذا إضافات Aniyomi المصنّفة 18+ في قائمة المصادر ومبدّلها. لا تفعّله إلا إذا كنت تريد محتوى للبالغين.';

  @override
  String get sourcesMarked18Hidden =>
      'تبقى المصادر المصنّفة 18+ مخفية في قائمة المصادر ومبدّلها ما لم يكن هذا مُفعّلًا.';

  @override
  String get syncProgressAsYouWatch => 'زامن التقدّم أثناء المشاهدة';

  @override
  String get connectionsBlurb =>
      'زامن تقدّم المشاهدة وحالة القوائم مع حساباتك. يُزامن الأنمي مع الثلاثة كلها؛ أما الأفلام والمسلسلات فتُزامن مع Simkl.';

  @override
  String get connectDiscord => 'اتصال Discord';

  @override
  String get signInSoYourStatusCanShow =>
      'سجّل الدخول ليظهر حالتك في ملفك الشخصي';

  @override
  String get disconnectDiscordBody =>
      'يتوقف الحضور الغني ويُزال رمزك من هذا الجهاز. ولن يتغيّر حسابك في Discord — ويمكنك إعادة الاتصال في أي وقت.';

  @override
  String get discordPresenceBlurb =>
      'يعرض «تشاهد <title> • الحلقة N» (وما تتصفّحه) في ملف Discord الخاص بك أثناء فتح التطبيق. ويستخدم تسجيل دخول Discord، ويُخزَّن على هذا الجهاز فقط. ويمكنك إيقافه في أي وقت.';

  @override
  String get github => 'GitHub';

  @override
  String get telegram => 'Telegram';

  @override
  String get accentColourBlurb =>
      'لون التمييز المستخدم في الأزرار والرقائق وأشرطة التقدّم والعناصر المحدّدة.';

  @override
  String get appIconBlurb =>
      'الأيقونة على شاشتك الرئيسية. يُغلق Hutatsu عند تغييرها — لأن Android يحتاج إلى تبديل مُشغّل التطبيقات.';

  @override
  String useTheIcon(String label) {
    return 'استخدام أيقونة $label؟';
  }

  @override
  String get useTheIconBody =>
      'سيُغلق Hutatsu ليطبّق Android الأيقونة الجديدة. افتحه مجددًا من شاشتك الرئيسية بعد ذلك.\n\nإذا كان Hutatsu داخل مجلد أو على شريط التحميل، فقد تحتاج إلى إضافته من جديد.';

  @override
  String get animRise => 'صعود';

  @override
  String get animRiseDesc => 'يرتفع ويظهر تدريجيًا';

  @override
  String get animFade => 'تلاشٍ';

  @override
  String get animFadeDesc => 'يظهر تدريجيًا بلا حركة';

  @override
  String get animZoom => 'تكبير';

  @override
  String get animZoomDesc => 'يكبر أثناء ظهوره';

  @override
  String get usedInVerticalMode =>
      'يُستخدم في الوضع العمودي، حيث يكون الفصل شريطًا متصلًا واحدًا.';

  @override
  String get usedWhenPagesTurn =>
      'يُستخدم عند تقليب الصفحات يمينًا ويسارًا. وفي وضع من اليمين إلى اليسار تتبادل منطقتا التقليب مكانهما.';

  @override
  String get openPullRequestOnGitHub =>
      'افتح طلب سحب على GitHub وسيظهر اسمك هنا تلقائيًا.';

  @override
  String get onThisDevice => 'على هذا الجهاز';

  @override
  String get newDownloadsSaveHere =>
      'تُحفظ التنزيلات الجديدة هنا. وتبقى التنزيلات التي اكتملت في مكانها.';

  @override
  String get torrentsOffWifiBlurb =>
      'معطّل = لا يعمل التورنت إلا على Wi-Fi (يوفّر بيانات الجوال). وبثّ التورنت يستهلك بيانات كثيرة.';

  @override
  String get everyControlIsOnABar => 'كل عناصر التحكم موجودة على شريط.';

  @override
  String get nothingHereMoveControl =>
      'لا شيء هنا — انقل عنصر تحكم إلى هنا باستخدام «نقل».';

  @override
  String get playerControlsHelp =>
      'اسحب لإعادة الترتيب داخل الشريط. واستخدم «نقل» لإرسال عنصر تحكم إلى مكان آخر. وتظل عناصر التحكم المخفية متاحة في قائمة ⋮ المزيد داخل المشغّل.\n\n«رجوع» و«قفل» و«الإعدادات» ثابتة في الشريط العلوي، ويشارك عنوان العرض الصف نفسه — كلما زاد ما تضعه هناك، قلّت المساحة المتاحة للعنوان.';

  @override
  String topBarFull(String label) {
    return '$label (ممتلئ)';
  }

  @override
  String get apiKeyLabel => 'مفتاح API';

  @override
  String secondsShort(int count) {
    return '$count ث';
  }

  @override
  String get gotIt => 'فهمت';

  @override
  String signInToAction(String action) {
    return 'سجّل الدخول لـ $action';
  }

  @override
  String get cloudBackupFailed =>
      'فشل النسخ الاحتياطي في السحابة. تحقق من اتصالك — إن استمر الفشل، فقد لا يكون مخزن النسخ الاحتياطي في السحابة مُهيّأً بعد.';

  @override
  String restoreFailed(String error) {
    return 'فشلت الاستعادة: $error';
  }

  @override
  String get noBackupFilesOnDevice =>
      'لم يُعثر على ملفات نسخ احتياطية على هذا الجهاز. احفظ واحدة أولًا، أو استخدم «الاستعادة من السحابة».';

  @override
  String get backupScreenBlurb =>
      'احفظ مصادرك وقائمتك وإعداداتك — في ملف على جهازك أو في حساب Hutatsu. والاستعادة تضيف العناصر المفقودة فقط؛ ولا تحذف ما لديك إطلاقًا.';

  @override
  String get includeInTheBackup => 'تضمين في النسخة الاحتياطية';

  @override
  String get sourcesAndRepos => 'المصادر والمستودعات';

  @override
  String get installedSourcesAndRepoLinks =>
      'المصادر المثبّتة وروابط مستودعاتها';

  @override
  String get libraryBundle => 'المكتبة';

  @override
  String get myListAndContinueWatching => 'My List ومتابعة المشاهدة';

  @override
  String get appSettingsBundle => 'إعدادات التطبيق';

  @override
  String get notificationsBundle => 'Notifications';

  @override
  String get subscribedShowsAndNotifications =>
      'Subscribed shows and your notifications list';

  @override
  String get playerSubtitlesQualityPreferences =>
      'المشغّل والترجمة والجودة والتفضيلات';

  @override
  String lastCloudBackup(String when) {
    return 'آخر نسخة احتياطية في السحابة: $when';
  }

  @override
  String get never => 'أبدًا';

  @override
  String restoredColon(String names) {
    return 'تمت الاستعادة: $names.';
  }

  @override
  String couldnTReinstall(String failures) {
    return 'تعذّرت إعادة التثبيت:\n$failures';
  }

  @override
  String onLatestVersion(String versionSuffix) {
    return 'أنت على أحدث إصدار$versionSuffix.';
  }

  @override
  String get joinBetaUpdatesBody =>
      'ستحصل على إصدارات ما قبل الإصدار مبكرًا. وقد تكون غير مستقرة — إن وُجد خلل في أحدها، فأوقف هذا الخيار وستعود إلى الإصدار المستقر عند التحديث التالي. ويمكنك الانسحاب في أي وقت.';

  @override
  String get betaUpdateAvailable => 'يتوفر تحديث تجريبي';

  @override
  String get updateAvailable => 'يتوفر تحديث';

  @override
  String get startingInstaller => 'جارٍ بدء المُثبِّت…';

  @override
  String get couldnTOpenInstaller =>
      'تعذّر فتح المُثبِّت. فعّل «تثبيت التطبيقات غير المعروفة» لـ Hutatsu في إعدادات النظام ثم أعد المحاولة.';

  @override
  String get downloadFailedCheckConnection =>
      'فشل التنزيل — تحقق من اتصالك وأعد المحاولة.';

  @override
  String get libraryIsntSavedReconnect =>
      'لم تُحفظ مكتبتك في السحابة بعد، لذا سيؤدي تسجيل الخروج إلى إزالتها من هذا الجهاز. هل تريد إعادة الاتصال لإنشاء نسخة احتياطية أولًا؟';

  @override
  String sessionExpiredEnterPassword(String account) {
    return 'انتهت جلستك. أدخل كلمة المرور لإعادة الاتصال بـ $account ومزامنة مكتبتك.';
  }

  @override
  String get yourAccount => 'حسابك';

  @override
  String get reconnecting => 'جارٍ إعادة الاتصال…';

  @override
  String get wrongPassword => 'كلمة مرور خاطئة';

  @override
  String trackersSynced(String list) {
    return 'تمت مزامنة المتتبعات: $list';
  }

  @override
  String signInOnDevice(String device) {
    return 'تسجيل الدخول على $device؟';
  }

  @override
  String get thisTV => 'هذا التلفاز';

  @override
  String get announcements => 'الإعلانات';

  @override
  String get subscribedShows => 'العروض المتابَعة';

  @override
  String get noNotificationsYet =>
      'لا توجد إشعارات بعد.\nاضغط الجرس على أي عرض لتصلك تنبيهات عند صدور حلقة جديدة.';

  @override
  String get hostBadge => 'مضيف';

  @override
  String controlGivenTo(String name) {
    return 'مُنح التحكم إلى $name';
  }

  @override
  String get youReTheHost => 'أنت المضيف';

  @override
  String couldnTCreateParty(String error) {
    return 'تعذّر إنشاء الجلسة: $error';
  }

  @override
  String get series => 'مسلسل';

  @override
  String get movie => 'فيلم';

  @override
  String epWithTime(String episode, String time) {
    return 'الحلقة $episode · $time';
  }

  @override
  String chooseChapterSemantic(String title, String subtitle) {
    return '$title، $subtitle. اختر الفصل';
  }

  @override
  String chapterProgress(int current, int total) {
    return 'الفصل $current / $total';
  }

  @override
  String chapterNumber(int number) {
    return 'الفصل $number';
  }

  @override
  String activeSourceColon(String name) {
    return 'المصدر النشط: $name';
  }

  @override
  String settingsSemantic(String name) {
    return '$name، الإعدادات';
  }

  @override
  String get enterTheCodeShownOnTV => 'أدخل الرمز الظاهر على تلفازك.';

  @override
  String get codeNotFoundExpired =>
      'لم يُعثر على هذا الرمز — ربما انتهت صلاحيته.';

  @override
  String get alsoSendTrackers =>
      'إرسال متتبعاتك أيضًا (AniList، MyAnimeList، Simkl)';

  @override
  String get scrollRowsOrSearch =>
      'مرّر الصفوف في الرئيسية، أو اضغط «بحث» في الأسفل.';

  @override
  String get openTitleAndPlay =>
      'افتح عنوانًا واضغط «تشغيل». أما المسلسل فاختر حلقة أولًا.';

  @override
  String get switchSourceAtTop =>
      'اضغط اسم المصدر في الأعلى وبدّل إلى مصدر آخر.';

  @override
  String get tapDownloadForOffline =>
      'في صفحة أي عرض، اضغط «تنزيل» — وشاهده لاحقًا من التنزيلات.';

  @override
  String get faqSourceNotWorkingQ => 'أحد المصادر لا يعمل؟';

  @override
  String get faqSourceNotWorkingA =>
      'المصادر تظهر وتختفي. بدّل المصدر من الأعلى، أو تحقق من الإعدادات ← حالة المصادر.';

  @override
  String get faqSubOrDubQ => 'مترجم أم مدبلج؟';

  @override
  String get faqSubOrDubA => 'استخدم مبدّل مترجم/مدبلج في صفحة أي عمل أنمي.';

  @override
  String get faqDownloadsQ => 'أين تنزيلاتي؟';

  @override
  String get faqDownloadsA =>
      'الإعدادات ← التنزيلات — شاهدها بدون اتصال في أي وقت.';

  @override
  String get resetPasswordBody =>
      'أدخل بريد حسابك الإلكتروني وسنرسل لك رابطًا لتعيين كلمة مرور جديدة.';

  @override
  String get couldnTSignIn => 'تعذّر تسجيل الدخول';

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
    return '$count مثبَّتة';
  }

  @override
  String installedName(String name) {
    return 'تم تثبيت $name';
  }

  @override
  String uninstalledName(String name) {
    return 'تم إلغاء تثبيت $name';
  }

  @override
  String removedName(String name) {
    return 'تمت إزالة $name';
  }

  @override
  String updatedName(String name) {
    return 'تم تحديث $name';
  }

  @override
  String installFailed(String error) {
    return 'فشل التثبيت: $error';
  }

  @override
  String uninstallFailed(String error) {
    return 'فشل إلغاء التثبيت: $error';
  }

  @override
  String removeFailed(String error) {
    return 'فشلت الإزالة: $error';
  }

  @override
  String updateFailed(String error) {
    return 'فشل التحديث: $error';
  }

  @override
  String checkFailed(String error) {
    return 'فشل الفحص: $error';
  }

  @override
  String failedToAddRepo(String error) {
    return 'تعذّرت إضافة المستودع: $error';
  }

  @override
  String uninstallNameQuestion(String name) {
    return 'إلغاء تثبيت $name؟';
  }

  @override
  String removeNameQuestion(String name) {
    return 'إزالة $name؟';
  }

  @override
  String updateNameToVersion(String name, String version) {
    return '$name، تحديث إلى v$version';
  }

  @override
  String updateArrowVersion(String version) {
    return 'تحديث → v$version';
  }

  @override
  String get repoBaseUrl => 'الرابط الأساسي للمستودع';

  @override
  String get repoBaseUrlHint => 'https://.../repo';

  @override
  String get pluginIndexUrl => 'رابط فهرس الإضافات';

  @override
  String get pluginIndexUrlHint => 'https://.../plugins.min.json';

  @override
  String get manifestUrl => 'رابط البيان';

  @override
  String get manifestUrlHint => 'https://.../index.json';

  @override
  String get repoUrl => 'رابط المستودع';

  @override
  String get repoUrlHint => 'https://.../repo.json';

  @override
  String get repoUrlOrShortcodeHint => 'Repository URL or shortcode';

  @override
  String get customNameOptional => 'اسم مخصّص (اختياري)';

  @override
  String get leaveBlankToUseRepo => 'اتركه فارغًا لاستخدام اسم المستودع';

  @override
  String get alreadyInstalledSourcesStay =>
      'تبقى المصادر المثبّتة مسبقًا من هذا المستودع مثبّتة. ';

  @override
  String get alreadyInstalledExtensionsStay =>
      'تبقى الإضافات المثبّتة مسبقًا من هذا المستودع مثبّتة. ';

  @override
  String updateAllCount(int count) {
    return 'تحديث الكل ($count)';
  }

  @override
  String updatedSourcesCount(int done, String suffix) {
    return 'تم تحديث $done مصدر$suffix';
  }

  @override
  String get slow => 'بطيء';

  @override
  String get noResults => 'لا توجد نتائج';

  @override
  String get timedOut => 'انتهت المهلة';

  @override
  String get blocked => 'محظور';

  @override
  String get notUsable => 'غير قابل للاستخدام';

  @override
  String get openThisSource => 'افتح هذا المصدر';

  @override
  String nameRemovedFromSearch(String name) {
    return 'تمت إزالة $name من البحث';
  }

  @override
  String connectLabel(String label) {
    return 'اتصال $label';
  }

  @override
  String scanToLogInWith(String label) {
    return 'امسح الرمز لتسجيل الدخول عبر\n$label في متصفّحك';
  }

  @override
  String get anilist => 'AniList';

  @override
  String get myAnimeList => 'MyAnimeList';

  @override
  String get simkl => 'Simkl';

  @override
  String get code => 'الرمز';

  @override
  String get signInToBackUpToCloud => 'إنشاء نسخة احتياطية في السحابة';

  @override
  String get signInToRestoreFromCloud => 'استعادة من السحابة';

  @override
  String get signInToUseThis => 'استخدام هذا';

  @override
  String get enabled => 'مفعّل';

  @override
  String get disabled => 'معطّل';

  @override
  String sourcesCount(int count) {
    return '$count مصدر';
  }

  @override
  String removeRepoSemantic(String name) {
    return '$name، إزالة المستودع';
  }

  @override
  String repoDisplaySemantic(String name) {
    return '$name، ';
  }

  @override
  String entryInstalledSemantic(String name, String state) {
    return '$name، $state';
  }

  @override
  String repoSourcesCount(String name, int count) {
    return '$name، $count مصدر';
  }

  @override
  String repoRefreshSemantic(String name) {
    return '$name، تحديث';
  }

  @override
  String repoUpdateAllSemantic(String name, int count) {
    return '$name، تحديث الكل ($count)';
  }

  @override
  String repoRemoveSemantic(String name) {
    return '$name، إزالة';
  }

  @override
  String sourceUpdateSemantic(String name) {
    return '$name، تحديث';
  }

  @override
  String sourceUninstallSemantic(String name) {
    return '$name، إلغاء التثبيت';
  }

  @override
  String sourceInstallSemantic(String name) {
    return '$name، تثبيت';
  }

  @override
  String sourceSettingsSemantic(String name) {
    return '$name، الإعدادات';
  }

  @override
  String sourceRemoveSemantic(String name) {
    return '$name، إزالة';
  }

  @override
  String sourceEnabledSemantic(String name, String state) {
    return '$name، $state';
  }

  @override
  String titleInstalledCount(String title, int count) {
    return '$title، $count مثبَّتة';
  }

  @override
  String titleCheckUpdatesSemantic(String title) {
    return '$title، التحقق من التحديثات';
  }

  @override
  String titleRemoveRepoSemantic(String title) {
    return '$title، إزالة المستودع';
  }

  @override
  String titleApplyUpdatesSemantic(String title, String what) {
    return '$title، تطبيق $what';
  }

  @override
  String get oneUpdate => 'تحديث واحد';

  @override
  String nUpdates(int count) {
    return '$count تحديثًا';
  }

  @override
  String percentRead(int percent) {
    return 'تمت قراءة $percent%';
  }

  @override
  String get couldntLoadDownloadOptions => 'تعذّر تحميل خيارات التنزيل';

  @override
  String selectedEpisodesOfTotal(int selected, int total) {
    return '$selected من $total حلقة';
  }

  @override
  String episodeSemantic(int number) {
    return 'الحلقة $number';
  }

  @override
  String get textColour => 'لون النص';

  @override
  String get textOpacity => 'شفافية النص';

  @override
  String get outlineStyle => 'نمط المحدّد';

  @override
  String get ownStylingKept =>
      'الترجمات ذات التنسيق الخاص تحتفظ به ما دامت الترجمة المنسّقة مُفعّلة';

  @override
  String get outlineColour => 'لون المحدّد';

  @override
  String get outlineWidth => 'سماكة المحدّد';

  @override
  String get positionTop => 'الأعلى';

  @override
  String get positionBottom => 'الأسفل';

  @override
  String get subtitleSize => 'الحجم';

  @override
  String get colourWhite => 'أبيض';

  @override
  String get colourYellow => 'أصفر';

  @override
  String get colourGreen => 'أخضر';

  @override
  String get colourRed => 'أحمر';

  @override
  String get colourBlack => 'أسود';

  @override
  String get tapToDownloadFont => 'اضغط للتنزيل';

  @override
  String get subtitleOutlineNone => 'بلا';

  @override
  String get subtitleOutlineSoft => 'ظل ناعم';

  @override
  String get subtitleOutlineOutline => 'محدّد';

  @override
  String get subtitleOutlineBold => 'محدّد سميك';

  @override
  String get subtitleOutlineShadow => 'ظل إسقاطي';

  @override
  String get subtitleOutlineGlow => 'توهّج';

  @override
  String noSubtitlesFoundFor(String query) {
    return 'لم يُعثر على ترجمة لـ «$query».';
  }

  @override
  String searchFailedWithError(String error) {
    return 'فشل البحث: $error';
  }

  @override
  String downloadFailedWithError(String error) {
    return 'فشل التنزيل: $error';
  }

  @override
  String decreaseDelay(String label) {
    return 'تقليل $label';
  }

  @override
  String increaseDelay(String label) {
    return 'زيادة $label';
  }

  @override
  String alignedDelay(String offset) {
    return 'مُحاذى $offset';
  }

  @override
  String get subtitleSyncVoiceCaptured =>
      'تم التقاط الصوت ✓ — شغّل حتى تظهر الترجمة، ثم اضغط «ظهرت الترجمة». (يمكنك إغلاق هذه اللوحة في الأثناء.)';

  @override
  String get subtitleSyncTextCaptured =>
      'تم التقاط الترجمة ✓ — اضغط الآن «سمعت الصوت» عندما تسمع السطر.';

  @override
  String get subtitleSyncHint =>
      'مزامنة تلقائية: اضغط عندما تسمع السطر، ثم عندما تظهر ترجمته.';

  @override
  String get voiceHeard => 'سمعت الصوت';

  @override
  String get subtitleSeen => 'ظهرت الترجمة';

  @override
  String get contrast => 'التباين';

  @override
  String get saturation => 'التشبّع';

  @override
  String get gamma => 'غاما';

  @override
  String get hue => 'درجة اللون';

  @override
  String get drm => 'DRM';

  @override
  String get sourceFallback => 'المصدر';

  @override
  String get expandAll => 'توسيع الكل';

  @override
  String downloadedSummary(int count, String size) {
    return '$count منزّلة · $size';
  }

  @override
  String ofTotalDownloaded(int done, int total) {
    return '$done من $total';
  }

  @override
  String episodesDownloadedOfTotal(int done, int total) {
    return '$done من $total منزّلة';
  }

  @override
  String removeAllEpisodesOfShow(int count, String title) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count حلقة',
      many: '$count حلقة',
      few: '$count حلقات',
      two: 'حلقتين',
      one: '$count حلقة',
      zero: '$count حلقة',
    );
    return 'إزالة كل $_temp0 من «$title» من هذا الجهاز؟';
  }

  @override
  String get mangaChaptersYouDownloadAppearHere =>
      'فصول المانغا التي تنزّلها تظهر هنا';

  @override
  String get parallelDownloadsSubtitle =>
      'عدد الحلقات التي تُنزَّل في وقت واحد. وتُنزَّل الفصول دائمًا واحدًا تلو الآخر.';

  @override
  String get connectionsPerDownloadSubtitle =>
      'عدد اتصالات المقاطع التي تستخدمها الحلقة، وعدد الصفحات التي تُجلب دفعة واحدة في الفصل. القيمة الأعلى = أسرع، مع بيانات أكثر دفعة واحدة.';

  @override
  String get savingToYourFolder => 'جارٍ الحفظ في مجلدك…';

  @override
  String get notAvailableOfflineYet => 'غير متاح بدون اتصال بعد';

  @override
  String get downloadFileGone =>
      'That file is gone — it may have been deleted outside the app';

  @override
  String get downloadQueued => 'في قائمة الانتظار';

  @override
  String get downloadPreparing => 'جارٍ التحضير…';

  @override
  String get downloadFinalizing => 'جارٍ المعالجة…';

  @override
  String downloadPausedProgress(int percent) {
    return 'متوقف مؤقتًا · $percent%';
  }

  @override
  String downloadProgressPercent(int percent) {
    return '$percent%';
  }

  @override
  String downloadProgressPercentOfSize(int percent, String size) {
    return '$percent% من $size';
  }

  @override
  String get downloadCanceled => 'أُلغي';

  @override
  String get downloadFailedStatus => 'فشل';

  @override
  String peerCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count طرف',
      many: '$count طرفًا',
      few: '$count أطراف',
      two: 'طرفان',
      one: '$count طرف',
      zero: '$count طرف',
    );
    return '$_temp0';
  }

  @override
  String downloadSpeedMbps(String speed) {
    return '$speed ميغابايت/ث';
  }

  @override
  String downloadSpeedKbps(int speed) {
    return '$speed كيلوبايت/ث';
  }

  @override
  String episodeWithTitleDot(int number, String title) {
    return 'E$number · $title';
  }

  @override
  String get mangaDownloads => 'تنزيلات المانغا';

  @override
  String get novelDownloads => 'تنزيلات الروايات';

  @override
  String get downloadingSection => 'قيد التنزيل';

  @override
  String stopAllCount(int count) {
    return 'إيقاف الكل ($count)';
  }

  @override
  String clearFailedCount(int count) {
    return 'مسح الفاشل ($count)';
  }

  @override
  String stopDownloadingBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count فصل في قائمة الانتظار',
      many: '$count فصلًا في قائمة الانتظار',
      few: '$count فصول في قائمة الانتظار',
      two: 'فصلين في قائمة الانتظار',
      one: 'فصل واحد في قائمة الانتظار',
      zero: '$count فصل في قائمة الانتظار',
    );
    return 'إلغاء $_temp0. الفصول المنزّلة بالفعل محفوظة.';
  }

  @override
  String clearedFailedCount(int count) {
    return 'تم مسح $count فاشل';
  }

  @override
  String chapterPagesProgress(int done, int total) {
    return '$done/$total صفحة';
  }

  @override
  String showTitleQueued(String title) {
    return '$title · في قائمة الانتظار';
  }

  @override
  String showTitleDownloading(String title) {
    return '$title · جارٍ التنزيل…';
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
      other: '$count فصل',
      many: '$count فصلًا',
      few: '$count فصول',
      two: 'فصلين',
      one: '$count فصل',
      zero: '$count فصل',
    );
    return 'إزالة كل $_temp0 من «$title» من هذا الجهاز؟';
  }

  @override
  String chaptersWithSize(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count فصل',
      many: '$count فصلًا',
      few: '$count فصول',
      two: 'فصلان',
      one: '$count فصل',
      zero: '$count فصل',
    );
    return '$_temp0 · $size';
  }

  @override
  String get deleteAllEpisodesTooltip => 'حذف كل الحلقات';

  @override
  String get deleteAllChaptersTooltip => 'حذف كل الفصول';

  @override
  String get cancelDownloadTooltip => 'إلغاء';

  @override
  String get removeDownloadTooltip => 'إزالة';

  @override
  String get positionLabel => 'الموضع';

  @override
  String get relativeTomorrow => 'غدًا';

  @override
  String get scheduleSlotMorning => 'الصباح';

  @override
  String get scheduleSlotAfternoon => 'بعد الظهر';

  @override
  String get scheduleSlotEvening => 'المساء';

  @override
  String get scheduleSlotLateNight => 'وقت متأخر من الليل';

  @override
  String get nothingAiringOnThisDay => 'لا شيء يُعرض في هذا اليوم.';

  @override
  String get nothingReleasingOnThisDay => 'لا شيء يُنشر في هذا اليوم.';

  @override
  String get noneOfFollowedAirOnThisDay =>
      'لا شيء من الأنمي الذي تتابعه يُعرض في هذا اليوم.';

  @override
  String get scheduleAired => 'بُث';

  @override
  String get scheduleLive => '● مباشر';

  @override
  String get scheduleSoon => 'قريبًا';

  @override
  String scheduleInHours(int hours) {
    return 'خلال $hours س';
  }

  @override
  String scheduleInDays(int days) {
    return 'خلال $days يوم';
  }

  @override
  String scheduleCountDot(int count, String noun) {
    return '· $count $noun';
  }

  @override
  String get scheduleNounAiring => 'يُعرض';

  @override
  String get scheduleNounReleasing => 'يُنشر';

  @override
  String seriesWithDate(String date) {
    return 'مسلسل · $date';
  }

  @override
  String movieWithDate(String date) {
    return 'فيلم · $date';
  }

  @override
  String todayWithDate(String date) {
    return 'اليوم، $date';
  }

  @override
  String extensionCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count إضافة',
      many: '$count إضافة',
      few: '$count إضافات',
      two: 'إضافتان',
      one: '$count إضافة',
      zero: '$count إضافة',
    );
    return '$_temp0';
  }

  @override
  String get pasteRepoBaseUrlMihon =>
      'الصق الرابط الأساسي للمستودع — يبحث التطبيق عن ملف الفهرس بنفسه. والرابط المباشر إلى index.pb أو index.json يعمل أيضًا.';

  @override
  String get pasteRepoBaseUrlTsundoku =>
      'الصق عنوان URL الأساسي للمستودع — سيجد التطبيق ملف الفهرس بنفسه. يعمل الرابط المباشر إلى index.pb أو index.json أيضًا.';

  @override
  String get pasteRepoBaseUrlIReader =>
      'الصق عنوان URL الأساسي للمستودع — يعثر التطبيق على ملف index.min.json بنفسه. يعمل أيضًا رابط مباشر إلى index.min.json.';

  @override
  String get pasteRepoBaseUrlAniyomi =>
      'الصق الرابط الأساسي للمستودع — يضيف التطبيق «/index.min.json» تلقائيًا.';

  @override
  String get pasteRepoBaseUrlAniyomiTv =>
      'الصق الرابط الأساسي للمستودع — يضيف التطبيق «/index.min.json» تلقائيًا.';

  @override
  String get pasteRepoIndexJsonUrl =>
      'الصق رابط index.json للمستودع — ملف JSON الذي يسرد كل مصدر في المستودع، وليس رابط ملف .js واحدًا.';

  @override
  String get pasteRepoIndexJsonUrlShort => 'الصق رابط index.json للمستودع.';

  @override
  String get pasteCloudStreamRepoUrlFull =>
      'الصق رابط مستودع CloudStream — يحمّل التطبيق كل المصادر التي يسردها.';

  @override
  String get youCanAddRepoBackLater => 'يمكنك إعادة إضافة المستودع لاحقًا.';

  @override
  String get failedToLoad => 'تعذّر التحميل';

  @override
  String failedToLoadError(String error) {
    return 'تعذّر التحميل: $error';
  }

  @override
  String get noSourceLoaded =>
      'لم يُحمَّل أي مصدر — قد تكون الإضافة غير متوافقة أو فشل التنزيل.';

  @override
  String get repoAdded => 'تمت إضافة المستودع.';

  @override
  String repoAddedWithSources(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'مصدر',
      many: 'مصدرًا',
      few: 'مصادر',
      two: 'مصدرين',
      one: 'مصدر',
      zero: 'مصدر',
    );
    return 'تمت إضافة المستودع — $count $_temp0';
  }

  @override
  String repoAddedWithSourcesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'مصدر متاح',
      many: 'مصدرًا متاحًا',
      few: 'مصادر متاحة',
      two: 'مصدرين متاحين',
      one: 'مصدر متاح',
      zero: 'مصدر متاح',
    );
    return 'تمت إضافة المستودع — $count $_temp0. ثبّت ما تريد منها.';
  }

  @override
  String get upToDate => 'محدَّث';

  @override
  String updatedNSources(int count) {
    return 'تم تحديث $count مصدر';
  }

  @override
  String get enterManifestUrl => 'أدخل رابط البيان.';

  @override
  String get approve => 'موافقة';

  @override
  String get changePhoto => 'تغيير الصورة';

  @override
  String get typingIsAPain => 'الكتابة مرهقة؟';

  @override
  String get dontHaveAnAccount => 'ليس لديك حساب؟';

  @override
  String get signUp => 'إنشاء حساب';

  @override
  String get resetLinkSent =>
      'أُرسل رابط إعادة التعيين — تحقّق من بريدك الإلكتروني (ومجلد الرسائل غير المرغوبة).';

  @override
  String get codeExpired => 'انتهت صلاحية الرمز';

  @override
  String get somethingWentWrong => 'حدث خطأ ما';

  @override
  String get pairingCodeTimedOut =>
      'انتهت مهلة رمز الإقران. احصل على رمز جديد.';

  @override
  String get couldntStartPairing => 'تعذّر بدء الإقران — تحقق من اتصالك.';

  @override
  String get approvalFailed => 'فشلت الموافقة. أعد المحاولة.';

  @override
  String get pickAtLeastOneTracker => 'اختر متتبعًا متصلًا واحدًا على الأقل.';

  @override
  String get sendFailedTryAgain => 'فشل الإرسال. أعد المحاولة.';

  @override
  String get signUpFailed => 'فشل إنشاء الحساب';

  @override
  String get invalidEmailOrPassword => 'بريد إلكتروني أو كلمة مرور غير صالحة';

  @override
  String get authenticationFailed => 'فشل المصادقة';

  @override
  String get couldNotReconnect => 'تعذّرت إعادة الاتصال';

  @override
  String get couldntUpdatePhoto => 'تعذّر تحديث الصورة';

  @override
  String welcomeToApp(String appName) {
    return 'مرحبًا بك في $appName';
  }

  @override
  String onboardingTvSubtitle(String appName) {
    return 'يأتي $appName بمصادر مدمجة، فالمحتوى جاهز فورًا. يمكنك إضافة مستودعات أخرى في أي وقت من الإعدادات ← المزوّدات.';
  }

  @override
  String get onboardingBuiltInReady =>
      'المصادر المدمجة جاهزة للمشاهدة والقراءة والاستماع';

  @override
  String get onboardingAddMoreAnytime => 'أضف مستودعات أخرى متى شئت';

  @override
  String get onboardingManageProviders =>
      'أدر المصادر في أي وقت من الإعدادات ← المزوّدات';

  @override
  String get providersWaitingInSettings =>
      'أضف مصدرًا الآن، أو تصفّح قليلًا أولًا — المزوّدات تنتظرك دائمًا في الإعدادات.';

  @override
  String get bufferSizeLow =>
      'منخفض (32 ميغابايت) — أجهزة منخفضة الذاكرة / التلفاز';

  @override
  String get bufferSizeDefault => 'الافتراضي (128 ميغابايت)';

  @override
  String get bufferSizeHigh => 'مرتفع (512 ميغابايت) — أنعم';

  @override
  String get bufferLengthLow =>
      'منخفض (15 ثانية) — أجهزة منخفضة الذاكرة / التلفاز';

  @override
  String get bufferLengthDefault => 'الافتراضي (60 ثانية)';

  @override
  String get bufferLengthHigh => 'مرتفع (120 ثانية) — أنعم';

  @override
  String get bufferLengthMax => 'الأقصى (300 ثانية) — الأطول';

  @override
  String nUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count تحديث متاح',
      many: '$count تحديثًا متاحًا',
      few: '$count تحديثات متاحة',
      two: 'تحديثان متاحان',
      one: '$count تحديث متاح',
      zero: '$count تحديث متاح',
    );
    return '$_temp0';
  }

  @override
  String languageCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count لغة',
      many: '$count لغة',
      few: '$count لغات',
      two: 'لغتان',
      one: '$count لغة',
      zero: '$count لغة',
    );
    return '$_temp0';
  }

  @override
  String noExtensionsMatchQuery(String query) {
    return 'لا توجد إضافات تطابق «$query».';
  }

  @override
  String noCloudStreamReposAddedYetTap(String add) {
    return 'لم تُضَف أي مستودعات CloudStream بعد.\nاضغط $add لإضافة واحد.';
  }

  @override
  String noCloudStreamReposAddedYetPress(String add) {
    return 'لم تُضَف أي مستودعات CloudStream بعد.\nاضغط $add لإضافة واحد.';
  }

  @override
  String noProvidersMatchQuery(String query) {
    return 'لا توجد مزوّدات تطابق «$query».';
  }

  @override
  String noInstalledProvidersMatchQuery(String query) {
    return 'لا توجد مزوّدات مثبّتة تطابق «$query».';
  }

  @override
  String noReposAddedYetTap(String add) {
    return 'لم تُضَف أي مستودعات بعد.\nاضغط $add لإضافة واحد.';
  }

  @override
  String noReposAddedYetPress(String add) {
    return 'لم تُضَف أي مستودعات بعد.\nاضغط $add لإضافة واحد.';
  }

  @override
  String get showingEveryInstalledProvider => 'عرض كل مزوّد مثبَّت';

  @override
  String get showingMangaNovelProviders => 'عرض مزوّدات المانغا والروايات';

  @override
  String get mangaNovelOnly => 'المانغا والروايات فقط';

  @override
  String get showAllProviders => 'عرض الكل';

  @override
  String get noMangaNovelProvidersInstalled =>
      'لا توجد مزوّدات مانغا/روايات مثبّتة.';

  @override
  String alreadyInstalledSourcesFromRepoStay(String name) {
    return 'تبقى المصادر المثبّتة مسبقًا من «$name» مثبّتة. ';
  }

  @override
  String get pluginIndexPasteHelp =>
      'الصق رابط فهرس إضافات — مصفوفة JSON من مدخلات الإضافات (id، name، site، lang، version، url، iconUrl).';

  @override
  String get loadingTrailer => 'جارٍ تحميل التريلر…';

  @override
  String get trailerUnavailable => 'التريلر غير متاح';

  @override
  String get decoderHardwareRecommended => 'العتادي+ (موصى به)';

  @override
  String get decoderHardwareFaster => 'العتادي (أسرع)';

  @override
  String get decoderSoftwareCompatible => 'البرمجي (الأكثر توافقًا)';

  @override
  String get decoderAuto => 'تلقائي';

  @override
  String get rendererAutoRecommended => 'تلقائي (موصى به)';

  @override
  String get rendererGpuStandard => 'GPU — العارض القياسي';

  @override
  String get rendererGpuNextExperimental => 'GPU Next — Vulkan، تجريبي';

  @override
  String get rendererMediacodecEmbed =>
      'MediaCodec Embed — يعالج الفيديو الأسود';

  @override
  String get shaderStyleSharpenClean => 'حدّة — مصادر 1080p نظيفة';

  @override
  String get shaderStyleDeblurSoft => 'إزالة الضبابية — مصادر ضبابية أو ناعمة';

  @override
  String get shaderStyleDenoiseGrainy =>
      'تقليل التشويش — مصادر حبيبية أو مضغوطة';

  @override
  String get shaderTierMidLight => 'GPU متوسطة الفئة — خفيف وسلس';

  @override
  String get shaderTierHighHeavy => 'GPU رائدة — أثقل وأحدّ';

  @override
  String get closeConfirmDoubleBackLabel =>
      'نقر مزدوج — اضغط رجوع مرتين للخروج';

  @override
  String get closeConfirmAskLabel => 'تأكيد قبل الخروج — اسأل قبل المغادرة';

  @override
  String get closeConfirmExitImmediatelyLabel => 'إغلاق مباشر — اخرج فورًا';

  @override
  String get zMode => 'Z Mode';

  @override
  String get zModeSubtitle => 'تصفّح من AniList وTMDB، وشغّل من مصادرك';

  @override
  String get metadata => 'البيانات الوصفية';

  @override
  String get metadataSubtitle => 'الأغلفة والعناوين والأوصاف';

  @override
  String get animeMetadata => 'بيانات الأنمي الوصفية';

  @override
  String get animeMetadataSubtitle => 'مصدر معلومات الأنمي والمانغا';

  @override
  String get videoMetadata => 'بيانات الأفلام والتلفاز الوصفية';

  @override
  String get videoMetadataSubtitle => 'مصدر معلومات الأفلام والمسلسلات';

  @override
  String get malLoginForLists =>
      'سجّل الدخول إلى MyAnimeList من المتتبعات لمزامنة قوائمك';

  @override
  String get zModeExperimental => 'تجريبي';

  @override
  String get modeAnime => 'أنمي';

  @override
  String get modeMovieTv => 'فيلم/تلفاز';

  @override
  String sourceLabel(String name) {
    return 'المصدر: $name';
  }

  @override
  String get wrongTitle => 'عنوان خاطئ؟';

  @override
  String get noSourceHasThisYet => 'لا يوجد مصدر يملك هذا بعد';

  @override
  String get checkedTopSources => 'فحصنا أفضل مصادرك — ولم يكن أي منها يملكه';

  @override
  String get pickTheRightTitle => 'اختر العنوان الصحيح';

  @override
  String get searchThisSource => 'ابحث في هذا المصدر';

  @override
  String matchSaved(String name) {
    return 'حُفظ. تمت المطابقة مع $name الآن.';
  }

  @override
  String get chooseSource => 'اختر مصدرًا';

  @override
  String get whichOneIsIt => 'أيّها هو؟';

  @override
  String searchingSourceShort(String name) {
    return 'جارٍ البحث في $name';
  }

  @override
  String matchResultCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count نتيجة',
      many: '$count نتيجة',
      few: '$count نتائج',
      two: 'نتيجتان',
      one: '$count نتيجة',
      zero: '$count نتيجة',
    );
    return '$_temp0';
  }

  @override
  String nothingOnSource(String name) {
    return 'لا شيء في $name';
  }

  @override
  String get sourceMayNotCarryIt =>
      'قد لا يحتوي هذا المصدر عليه. جرّب مصدرًا آخر.';

  @override
  String get currentMatchBadge => 'الحالي';

  @override
  String get scheduleAndLists => 'جدول البث والقوائم';

  @override
  String get scheduleHubDesc => 'ما يُعرض يومًا بيوم';

  @override
  String get trackerCoversVideo => 'الأفلام والمسلسلات';

  @override
  String get listKindManga => 'مانغا';

  @override
  String get listKindNovel => 'رواية';

  @override
  String get listKindAnimeDesc => 'أشاهد، مكتمل، مخطط';

  @override
  String get listKindMangaDesc => 'أقرأ، مكتمل، مخطط';

  @override
  String get listKindNovelDesc => 'روايات خفيفة في هذا الحساب';

  @override
  String get sortPopularity => 'الأكثر شعبية';

  @override
  String get sortScore => 'الأعلى تقييمًا';

  @override
  String get sortTrending => 'الرائج';

  @override
  String get sortNewest => 'الأحدث';

  @override
  String get sortTitle => 'أ-ي';

  @override
  String filtersNeedProvider(String provider) {
    return 'تحتاج عوامل التصفية إلى $provider. بدّله في الإعدادات.';
  }

  @override
  String get format => 'الصيغة';

  @override
  String get minimumScore => 'الحد الأدنى للتقييم';

  @override
  String get searchAnime => 'ابحث في الأنمي';

  @override
  String get searchMoviesTv => 'ابحث في الأفلام والتلفاز';

  @override
  String get searchManga => 'ابحث في المانغا';

  @override
  String get searchNovels => 'ابحث في الروايات';

  @override
  String get adultCatalogue => 'عناوين للبالغين في الكتالوج';

  @override
  String get adultCatalogueSubtitle =>
      'اسمح لـ AniList وMyAnimeList وTMDB بإرجاع نتائج 18+';

  @override
  String get enableAdultCatalogue => 'إظهار عناوين للبالغين؟';

  @override
  String get enableAdultCatalogueBody =>
      'قد يُرجع البحث والتصفّح عناوين 18+ من مزوّد البيانات الوصفية لديك. ولا يملك Simkl هذا الإعداد ولا يتأثر به.';

  @override
  String get adultOnly => 'للبالغين';

  @override
  String get yourSavedAnimeList => 'قائمة الأنمي المحفوظة لديك';

  @override
  String get yourSavedMangaList => 'قائمة المانغا المحفوظة لديك';

  @override
  String get yourSavedNovelList => 'قائمة الروايات المحفوظة لديك';

  @override
  String get epub => 'EPUB';

  @override
  String get exportAsEpub => 'تصدير بصيغة EPUB';

  @override
  String chaptersDownloadedCount(int done, int total) {
    return '$done من $total فصلًا منزّلًا';
  }

  @override
  String get noChaptersDownloadedToExport =>
      'لم تُنزَّل فصول بعد — نزّل بعضها أولًا.';

  @override
  String get allChapters => 'كل الفصول';

  @override
  String get startChapter => 'البداية';

  @override
  String get endChapter => 'النهاية';

  @override
  String get includeChapterNumber => 'تضمين رقم الفصل';

  @override
  String get includeChapterNumberSubtitle =>
      '«الفصل 5: العنوان» بدل «العنوان» فقط';

  @override
  String get fileNameLabel => 'اسم الملف';

  @override
  String get folderLabel => 'المجلد';

  @override
  String exportingChapterProgress(int done, int total) {
    return 'الفصل $done من $total';
  }

  @override
  String exportedToFolder(String folder) {
    return 'صُدِّر إلى $folder';
  }

  @override
  String get epubExportFailed => 'تعذّر حفظ ملف EPUB';

  @override
  String get export => 'تصدير';

  @override
  String get keepDownloadsPrivate => 'إبقاء التنزيلات خاصة';

  @override
  String get keepDownloadsPrivateSubtitle =>
      'تبقى تنزيلات الفيديو الجديدة داخل Hutatsu بدل مجلد التنزيلات. وتُحذف عند إلغاء تثبيت Hutatsu. أما الفصول والملفات المصدَّرة فلا تتأثر.';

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
  String get danmakuComments => 'تعليقات دانماكو';

  @override
  String get danmakuCommentsSubtitle =>
      'تعليقات متدفقة فوق الفيديو. معطّلة افتراضيًا؛ لا تظهر أبدًا لملفات الأطفال أو في وضع التصفح الخفي.';

  @override
  String get danmakuCommentsUnavailableSubtitle =>
      'غير متاح لملفات الأطفال، أو في وضع التصفح الخفي، أو قبل تحميل ملفك الشخصي.';

  @override
  String get danmakuNoSourceSubtitle =>
      'لا يتوفر مصدر تعليقات بعد، لذا لا يمكن تفعيل الدانماكو.';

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
  String get bufferSectionPrefetch => 'الجلب المسبق والتخزين المؤقت';

  @override
  String get cacheNextEpisodeEarly => 'Cache next episode early';

  @override
  String get cacheNextEpisodeEarlyDescription =>
      'Get the next episode ready near the end of this one so it starts faster. Uses a little data.';

  @override
  String nextUpHeader(int seconds) {
    return 'التالي · $secondsث';
  }

  @override
  String nextUpEpisodePrefix(String number) {
    return 'ح $number';
  }

  @override
  String get nextEpisodeCountdown => 'عدّاد الحلقة التالية';

  @override
  String get showNextEpisodePopup => 'إظهار نافذة الحلقة التالية';

  @override
  String get showNextEpisodePopupDescription =>
      'Show a countdown card near the end of an episode, before the next one starts. Needs autoplay next.';

  @override
  String remainingMinutesLeft(int minutes) {
    return 'متبقي $minutes د';
  }

  @override
  String remainingHoursMinutesLeft(int hours, int minutes) {
    return 'متبقي $hours س $minutes د';
  }

  @override
  String remainingHoursLeft(int hours) {
    return 'متبقي $hours س';
  }

  @override
  String continueSeasonEpisode(int season, String episode) {
    return 'م$season ح$episode';
  }

  @override
  String get watchNow => 'Watch Now';

  @override
  String get viewDetails => 'View Details';

  @override
  String get suggestedRepositories => 'مستودعات مقترحة';

  @override
  String get suggestedRepoAlreadyAdded => 'تمت الإضافة';

  @override
  String get suggestedRepoContainsNsfw => 'يحتوي على محتوى 18+';

  @override
  String get suggestedRepoNsfwUnmarked => 'محتوى 18+ غير موسوم';

  @override
  String get suggestedKindStreaming => 'بث';

  @override
  String get suggestedKindManga => 'مانغا';

  @override
  String get suggestedKindNovel => 'رواية';

  @override
  String get suggestedGroupIndonesia => 'الإندونيسية';

  @override
  String get suggestedGroupArabic => 'العربية';

  @override
  String get suggestedGroupFrench => 'الفرنسية';

  @override
  String get suggestedGroupItalian => 'الإيطالية';

  @override
  String get suggestedGroupGerman => 'الألمانية';

  @override
  String get suggestedGroupUkrainian => 'الأوكرانية';

  @override
  String get suggestedGroupTurkish => 'التركية';

  @override
  String get suggestedGroupPortuguese => 'البرتغالية';

  @override
  String get suggestedGroupSpanish => 'الإسبانية';

  @override
  String get suggestedGroupHindi => 'الهندية';

  @override
  String get suggestedGroupBengali => 'البنغالية';

  @override
  String get suggestedGroupNordic => 'النوردية';

  @override
  String get suggestedGroupGeneral => 'عام';

  @override
  String get suggestedGroupSpecial => 'خاص';

  @override
  String get suggestedAddons => 'إضافات مقترحة';

  @override
  String get suggestedStremioFunctionCatalog => 'كتالوجات';

  @override
  String get suggestedStremioFunctionStream => 'بث';

  @override
  String get suggestedStremioFunctionSubtitles => 'ترجمات';

  @override
  String get suggestedStremioFunctionMeta => 'بيانات وصفية';

  @override
  String get suggestedStremioConfigurable => 'قابل للتهيئة';

  @override
  String get suggestedStremioFreemium => 'مجاني جزئيًا';

  @override
  String get suggestedStremioPrivacyNote =>
      'ترى الإضافات طلباتك وعنوان IP الخاص بك. ثبّت فقط الإضافات التي تثق بها.';

  @override
  String get suggestedGroupVietnamese => 'الفيتنامية';

  @override
  String get suggestedRepoCheckAvailability => 'التحقق من التوفر';

  @override
  String get suggestedRepoChecking => 'جارٍ التحقق…';

  @override
  String get suggestedRepoAvailable => 'متاح';

  @override
  String get suggestedRepoUnavailable => 'غير متاح';

  @override
  String get suggestedRepoAvailabilityUnknown => 'التوفر غير معروف';

  @override
  String get communityExtensionsTitle => 'إضافات المجتمع';

  @override
  String get communityExtensionsUnverifiedNotice =>
      'غير موثّقة: إضافات المجتمع لا يفحصها Hutatsu ولا تُثبّت تلقائيًا أبدًا. نزّل وثبّت فقط ما تختاره، واحدًا تلو الآخر.';

  @override
  String get communityExtensionUnverified => 'غير موثّقة';

  @override
  String get communityExtensionDownloadInstall => 'تنزيل وتثبيت';

  @override
  String communityExtensionConfirmTitle(String name) {
    return 'تثبيت $name؟';
  }

  @override
  String get communityExtensionConfirmBody =>
      'هذه الإضافة المجتمعية غير موثّقة. تحقق Hutatsu فقط من بصمة حزمتها واتساق توقيعها وفحص أساسي. تابع فقط إذا كنت تثق بمستودع مصدرها.';

  @override
  String get communityCatalogFailed => 'تعذّر تحميل كتالوج المجتمع.';

  @override
  String get communityCatalogEmpty => 'لا توجد إضافات مجتمع لعرضها.';

  @override
  String get communityCatalogHidden =>
      'إضافات المجتمع غير متاحة لهذا الملف الشخصي.';

  @override
  String communityQuarantinedCount(int count) {
    return '$count في الحجر بعد الفحص الأساسي';
  }

  @override
  String communityHiddenNsfwCount(int count) {
    return '$count مخفية بواسطة مرشح 18+';
  }

  @override
  String get communityBlockScanPending => 'بانتظار الفحص الأساسي';

  @override
  String get communityBlockSignerChanged =>
      'تغيّر مفتاح التوقيع — تم حظر التثبيت';

  @override
  String get communityBlockSignerUnchecked =>
      'لم يتم التحقق من اتساق التوقيع بعد';

  @override
  String get communityBlockHashMissing => 'بصمة الحزمة مفقودة — تم حظر التثبيت';

  @override
  String get communityBlockInstallerUnavailable => 'المثبّت غير متاح بعد';

  @override
  String get communityBlockNsfw => 'مخفي بواسطة مرشح 18+';

  @override
  String get communityScanPassed => 'اجتاز الفحص الأساسي';

  @override
  String get communityHashPresent => 'البصمة مدرجة';

  @override
  String get communitySignerConsistent => 'التوقيع متسق';

  @override
  String get nuvioPlugins => 'إضافات Nuvio';

  @override
  String get nuvioAddRepository => 'إضافة مستودع';

  @override
  String get nuvioRepositoryUrl => 'رابط بيان المستودع';

  @override
  String get nuvioPrivacyNote =>
      'أدوات Nuvio هي كود من طرف ثالث. تعمل فقط عند تشغيلها، وترى العناوين التي تشغّلها، ويمكنها الاتصال بخوادمها الخاصة. فعّل فقط الأدوات التي تثق بها.';

  @override
  String get nuvioScrapersEnabled => 'تفعيل أدوات Nuvio';

  @override
  String get nuvioNoRepositories => 'لا توجد مستودعات بعد. أضف واحدًا للبدء.';

  @override
  String get nuvioRepositoryAdded => 'تمت إضافة المستودع';

  @override
  String get nuvioRepositoryRemoved => 'تمت إزالة المستودع';

  @override
  String get nuvioRepositoryRefreshed => 'تم تحديث المستودع';

  @override
  String get nuvioDisabledByRepository => 'معطّل من المستودع';

  @override
  String get nuvioLimited => 'محدود';

  @override
  String get nuvioOwnSettingsUnsupported => 'الإعدادات الخاصة غير مدعومة بعد';

  @override
  String get nuvioRequestFailed => 'فشل طلب Nuvio';

  @override
  String get nuvioInstallInvalidUrl =>
      'أدخل عنوان URL عامًا لملف manifest عبر https.';

  @override
  String get nuvioInstallNoUsableScrapers =>
      'لا يسرد ملف manifest هذا أي أدوات كشط قابلة للاستخدام.';

  @override
  String get nuvioInstallScraperDisabled =>
      'أداة الكشط هذه معطلة بواسطة مستودعها.';

  @override
  String get nuvioInstallNotManifest =>
      'لم يُرجع عنوان URL هذا ملف manifest لإضافة Nuvio.';

  @override
  String get nuvioInstallNotRepositoryManifest =>
      'عنوان URL هذا ليس ملف manifest لمستودع إضافات Nuvio.';

  @override
  String get nuvioInstallStremioManifest =>
      'عنوان URL هذا ليس ملف manifest لمستودع إضافات Nuvio. ملفات manifest للإضافات بأسلوب Stremio تنتمي إلى إضافات Stremio.';

  @override
  String get nuvioInstallOnlyPublicHttps =>
      'يمكن إضافة عناوين URL العامة عبر https فقط.';

  @override
  String get nuvioInstallRateLimited =>
      'يحدّ المضيف من معدل الطلبات. حاول مرة أخرى لاحقًا.';

  @override
  String get nuvioInstallTimedOut => 'انتهت مهلة الطلب.';

  @override
  String get nuvioInstallFileTooLarge => 'هذا الملف كبير جدًا.';

  @override
  String nuvioInstallHttpStatus(int status) {
    return 'رد المضيف بـ HTTP $status.';
  }

  @override
  String get nuvioInstallRequestFailed => 'فشل الطلب.';

  @override
  String get nuvioInstallTooManyRedirects =>
      'عدد كبير جدًا من عمليات إعادة التوجيه.';

  @override
  String get hayaseInstallNotIndex => 'لم يُرجع ذلك الرابط فهرس إضافات Hayase.';

  @override
  String get hayaseInstallInvalidUrl =>
      'أدخل رابط فهرس Hayase عامًا عبر https.';

  @override
  String hayaseInstallNoSupportedFiltered(int count) {
    return 'لا يدرج ذلك الفهرس أي إضافات مدعومة ($count تمت تصفيتها: تُدعم إضافات التورنت فقط؛ NZB والترجمة وWebSeed غير مدعومة).';
  }

  @override
  String get hayaseInstallNoSupported => 'لا يدرج ذلك الفهرس أي إضافات مدعومة.';

  @override
  String get hayaseInstallRefreshKept =>
      'تعذّر تحديث ذلك الفهرس؛ تم الاحتفاظ بالنسخة المثبتة.';

  @override
  String get hayaseInstallRepositoryRemoved => 'تمت إزالة هذا المستودع.';

  @override
  String get hayaseInstallExtensionGone => 'لم تعد هذه الإضافة في المستودع.';

  @override
  String get hayaseInstallFlaggedToggleOff =>
      'هذه الإضافة موسومة 18+ ومفتاح مصادر 18+ متوقف.';

  @override
  String get hayaseInstallCodeTooLarge => 'كود الإضافة كبير جدًا.';

  @override
  String get hayaseInstallNoSourceExport =>
      'لا تُصدّر هذه الإضافة مصدر Hayase.';

  @override
  String get hayaseInstallOnlyPublicHttps =>
      'يمكن إضافة عناوين URL العامة عبر https فقط.';

  @override
  String get hayaseInstallRateLimited =>
      'يحدّ المضيف من معدل الطلبات. حاول مرة أخرى لاحقًا.';

  @override
  String get hayaseInstallTimedOut => 'انتهت مهلة الطلب.';

  @override
  String get hayaseInstallFileTooLarge => 'هذا الملف كبير جدًا.';

  @override
  String hayaseInstallHttpStatus(int status) {
    return 'رد المضيف بـ HTTP $status.';
  }

  @override
  String get hayaseInstallRequestFailed => 'فشل الطلب.';

  @override
  String get hayaseInstallTooManyRedirects =>
      'عدد كبير جدًا من عمليات إعادة التوجيه.';

  @override
  String get seanimeInstallInvalidUrl =>
      'أدخل عنوان URL عامًا بصيغة https لسوق أو بيان Seanime.';

  @override
  String get seanimeInstallNotMarketplace =>
      'لم يُرجع عنوان URL ذلك سوق Seanime.';

  @override
  String seanimeInstallNoSupportedFiltered(int count) {
    return 'لا يدرج ذلك السوق أي إضافات مدعومة (تمت تصفية $count: تُدعم فقط موفّرات البث عبر الإنترنت والمانغا).';
  }

  @override
  String get seanimeInstallNoSupported => 'لا يدرج ذلك السوق أي إضافات مدعومة.';

  @override
  String get seanimeInstallNotManifest =>
      'لم يُرجع عنوان URL ذلك بيان إضافة Seanime.';

  @override
  String get seanimeInstallManifestRefreshKept =>
      'تعذّر تحديث ذلك البيان؛ تم الاحتفاظ بالنسخة المثبتة.';

  @override
  String get seanimeInstallMarketplaceRefreshKept =>
      'تعذّر تحديث ذلك السوق؛ تم الاحتفاظ بالنسخة المثبتة.';

  @override
  String get seanimeInstallRepositoryRemoved => 'تمت إزالة هذا المستودع.';

  @override
  String get seanimeInstallExtensionGone => 'لم تعد هذه الإضافة في المستودع.';

  @override
  String seanimeInstallUnsupportedLanguage(String detail) {
    return 'لغة إضافة غير مدعومة: $detail.';
  }

  @override
  String get seanimeInstallFlaggedToggleOff =>
      'هذه الإضافة موسومة 18+ ومفتاح مصادر 18+ متوقف.';

  @override
  String get seanimeInstallManifestNotJson => 'بيان الإضافة ليس JSON صالحًا.';

  @override
  String get seanimeInstallCodeTooLarge => 'كود الإضافة كبير جدًا.';

  @override
  String seanimeInstallUnsupportedType(String detail) {
    return 'نوع إضافة Seanime غير مدعوم: $detail. تُدعم فقط موفّرات البث عبر الإنترنت والمانغا.';
  }

  @override
  String get seanimeInstallUnsupportedTypeUnknown =>
      'نوع إضافة Seanime غير مدعوم.';

  @override
  String get seanimeInstallManifestTypeMismatch =>
      'نوع بيان الإضافة لا يطابق إدخاله في السوق.';

  @override
  String get seanimeInstallManifestNoId => 'بيان الإضافة ليس له معرّف.';

  @override
  String get seanimeInstallManifestIdMismatch =>
      'معرّف بيان الإضافة لا يطابق إدخاله في السوق.';

  @override
  String get seanimeInstallManifestNoCode => 'بيان الإضافة لا يحمل أي كود.';

  @override
  String get seanimeInstallCodeUrlNotPublicHttps =>
      'عنوان URL لكود الإضافة ليس عنوان https عامًا.';

  @override
  String get seanimeInstallOnlyPublicHttps =>
      'يمكن إضافة عناوين URL العامة عبر https فقط.';

  @override
  String get seanimeInstallRateLimited =>
      'يحدّ المضيف من معدل الطلبات. حاول مرة أخرى لاحقًا.';

  @override
  String get seanimeInstallTimedOut => 'انتهت مهلة الطلب.';

  @override
  String get seanimeInstallFileTooLarge => 'هذا الملف كبير جدًا.';

  @override
  String seanimeInstallHttpStatus(int status) {
    return 'رد المضيف بـ HTTP $status.';
  }

  @override
  String get seanimeInstallRequestFailed => 'فشل الطلب.';

  @override
  String get seanimeInstallTooManyRedirects =>
      'عدد كبير جدًا من عمليات إعادة التوجيه.';

  @override
  String get shosetsuInstallInvalidUrl =>
      'أدخل عنوان URL عامًا بصيغة https لمستودع Shosetsu.';

  @override
  String get shosetsuInstallNoUsable =>
      'لا يدرج ذلك المستودع أي إضافات Shosetsu قابلة للاستخدام.';

  @override
  String get shosetsuInstallRefreshKept =>
      'تعذّر تحديث ذلك المستودع؛ تم الاحتفاظ بالنسخة المثبتة.';

  @override
  String get shosetsuInstallRepositoryRemoved => 'تمت إزالة هذا المستودع.';

  @override
  String get shosetsuInstallExtensionGone => 'لم تعد هذه الإضافة في المستودع.';

  @override
  String shosetsuInstallLibraryVersionUnsupported(
    String version,
    String supported,
  ) {
    return 'تحتاج هذه الإضافة إلى مكتبة Shosetsu $version؛ يدعم هذا المضيف $supported.';
  }

  @override
  String get shosetsuInstallFlaggedToggleOff =>
      'هذه الإضافة موسومة 18+ ومفتاح مصادر 18+ متوقف.';

  @override
  String get shosetsuInstallExtensionHashMismatch =>
      'الإضافة التي تم تنزيلها لا تطابق التجزئة المعلنة لها.';

  @override
  String get shosetsuInstallLibraryHashMismatch =>
      'المكتبة التي تم تنزيلها لا تطابق التجزئة المعلنة لها.';

  @override
  String get shosetsuInstallNoUsableDownloadUrl =>
      'هذه الإضافة ليس لها عنوان URL تنزيل قابل للاستخدام.';

  @override
  String get shosetsuInstallNoHeader => 'هذه الإضافة ليس لها ترويسة Shosetsu.';

  @override
  String get shosetsuInstallHeaderIncomplete =>
      'ترويسة الإضافة لا تعلن معرّفها وإصدارها وإصدار مكتبتها.';

  @override
  String get shosetsuInstallHeaderIdMismatch =>
      'معرّف ترويسة الإضافة لا يطابق الفهرس.';

  @override
  String get shosetsuInstallHeaderVersionMismatch =>
      'إصدار ترويسة الإضافة لا يطابق الفهرس.';

  @override
  String get shosetsuInstallHeaderLibraryVersionMismatch =>
      'إصدار مكتبة ترويسة الإضافة لا يطابق الفهرس.';

  @override
  String shosetsuInstallMissingLibrary(String detail) {
    return 'MissingExtensionLibrary: $detail';
  }

  @override
  String get shosetsuInstallNotIndex =>
      'لم يُرجع عنوان URL ذلك فهرس مستودع Shosetsu.';

  @override
  String get shosetsuInstallOnlyPublicHttps =>
      'يمكن إضافة عناوين URL العامة عبر https فقط.';

  @override
  String get shosetsuInstallRateLimited =>
      'يحدّ المضيف من معدل الطلبات. حاول مرة أخرى لاحقًا.';

  @override
  String get shosetsuInstallTimedOut => 'انتهت مهلة الطلب.';

  @override
  String get shosetsuInstallFileTooLarge => 'هذا الملف كبير جدًا.';

  @override
  String shosetsuInstallHttpStatus(int status) {
    return 'رد المضيف بـ HTTP $status.';
  }

  @override
  String get shosetsuInstallRequestFailed => 'فشل الطلب.';

  @override
  String get shosetsuInstallTooManyRedirects =>
      'عدد كبير جدًا من عمليات إعادة التوجيه.';

  @override
  String nuvioScrapersCount(int count) {
    return '$count أداة';
  }

  @override
  String get stremioDirectoryTitle => 'دليل الإضافات';

  @override
  String get stremioDirectoryBrowse => 'تصفح دليل الإضافات';

  @override
  String get stremioDirectoryNote =>
      'قائمة قابلة للبحث بالإضافات الموثقة. لا يتم تثبيت أو جلب أي شيء حتى تنقر على إضافة أو زر التحقق الخاص بها. الشارات المميزة كمشتبه بها تأتي من الاسم فقط وليست موثقة.';

  @override
  String get stremioDirectorySearchHint => 'ابحث عن الاسم أو المضيف';

  @override
  String stremioDirectoryCount(int count) {
    return '$count إضافة';
  }

  @override
  String get stremioDirectoryEmpty => 'دليل الإضافات فارغ.';

  @override
  String get stremioDirectoryNoResults =>
      'لا توجد إضافات تطابق بحثك أو عامل التصفية.';

  @override
  String get stremioDirectoryLoadFailed =>
      'تعذر تحميل دليل الإضافات. ما زال بإمكانك إضافة إضافة عبر URL.';

  @override
  String get stremioDirectoryChipIndonesia => 'إندونيسيا (من الاسم)';

  @override
  String get stremioDirectoryChipSubtitles => 'الترجمة (من الاسم)';

  @override
  String get stremioDirectoryBadgeRecommended => 'موصى به';

  @override
  String get stremioDirectoryBadgeAdult => '18+';

  @override
  String get stremioDirectoryBadgeAdultSuspected => '18+ (مشتبه به)';

  @override
  String get stremioDirectoryBadgeP2p => 'P2P';

  @override
  String get stremioDirectoryBadgeP2pSuspected => 'P2P (مشتبه به)';

  @override
  String get stremioDirectoryBadgeConfig => 'يحتاج إلى إعداد';

  @override
  String get stremioDirectoryBadgeConfigSuspected =>
      'يحتاج إلى إعداد (مشتبه به)';

  @override
  String get stremioDirectoryBadgeOutdated => 'قديم (من الاسم)';

  @override
  String get stremioDirectoryCheck => 'تحقق';

  @override
  String get stremioDirectoryPlaceholderTitle => 'إعداد مؤقت';

  @override
  String get stremioDirectoryPlaceholderBody =>
      'يحتوي URL الموثق لهذه الإضافة على إعداد مؤقت فارغ، لذا قد لا تعمل حتى تقوم بإعدادها في صفحة إعداداتها الخاصة. هل تريد تثبيتها على أي حال؟';

  @override
  String get stremioDirectoryInstallAnyway => 'التثبيت على أي حال';

  @override
  String get suggestedKindAnimeManga => 'أنمي ومانغا';

  @override
  String get seanimeExtensions => 'إضافات Seanime';

  @override
  String get seanimeAddMarketplace => 'إضافة سوق';

  @override
  String get seanimeMarketplaceUrl => 'رابط السوق أو البيان';

  @override
  String get seanimePrivacyNote =>
      'إضافات Seanime هي كود من طرف ثالث. تُدعم فقط موفّرات البث عبر الإنترنت والمانغا؛ وتُستبعد إدخالات التورنت والمكونات والمصادر المخصصة. تعمل الإضافة فقط عند تشغيلها، وترى العناوين التي تبحث عنها أو تشغّلها أو تقرأها، ويمكنها الاتصال بخوادمها. محتوى 18+ لا يُعلَّم دائمًا. فعّل فقط الإضافات التي تثق بها.';

  @override
  String get seanimeExtensionsEnabled => 'تفعيل إضافات Seanime';

  @override
  String get seanimeNoRepositories => 'لا توجد أسواق بعد. أضف واحدًا للبدء.';

  @override
  String get seanimeRepositoryAdded => 'تمت إضافة السوق';

  @override
  String get seanimeRepositoryRemoved => 'تمت إزالة السوق';

  @override
  String get seanimeRepositoryRefreshed => 'تم تحديث السوق';

  @override
  String get seanimeRequestFailed => 'فشل طلب Seanime';

  @override
  String seanimeExtensionsCount(int count) {
    return '$count إضافة';
  }

  @override
  String seanimeFilteredCount(int count) {
    return '$count غير مدعوم (تورنت/مكون/مصدر مخصص)';
  }

  @override
  String seanimeHiddenNsfwCount(int count) {
    return '$count مخفي (مفتاح 18+ متوقف)';
  }

  @override
  String get seanimeOnlineStream => 'بث عبر الإنترنت';

  @override
  String get seanimeConfigure => 'تكوين الإضافة';

  @override
  String get seanimeNeedsConfig => 'يحتاج إلى تكوين';

  @override
  String get seanimeUnsupportedLanguage => 'لغة غير مدعومة';

  @override
  String get shosetsuExtensions => 'إضافات Shosetsu';

  @override
  String get shosetsuAddRepository => 'إضافة مستودع';

  @override
  String get shosetsuRepositoryUrl => 'رابط قاعدة المستودع';

  @override
  String get shosetsuPrivacyNote =>
      'إضافات Shosetsu هي كود Lua من طرف ثالث. تعمل الإضافة فقط عند تشغيلها، وترى الروايات التي تتصفحها وتقرأها، ويمكنها الاتصال بخوادمها. محتوى 18+ غير مُعلَّم في مستودعات Shosetsu، وبعض الإضافات لا تحمل بصمة سلامة للتحقق. فعّل فقط الإضافات التي تثق بها.';

  @override
  String get shosetsuExtensionsEnabled => 'تفعيل إضافات Shosetsu';

  @override
  String get shosetsuNoRepositories => 'لا مستودعات بعد. أضف واحدًا للبدء.';

  @override
  String get shosetsuRepositoryAdded => 'تمت إضافة المستودع';

  @override
  String get shosetsuRepositoryRemoved => 'تم حذف المستودع';

  @override
  String get shosetsuRepositoryRefreshed => 'تم تحديث المستودع';

  @override
  String get shosetsuRequestFailed => 'فشل طلب Shosetsu';

  @override
  String shosetsuExtensionsCount(int count) {
    return '$count إضافة';
  }

  @override
  String shosetsuHiddenNsfwCount(int count) {
    return '$count مخفية (مفتاح 18+ متوقف)';
  }

  @override
  String get shosetsuConfigure => 'إعداد الإضافة';

  @override
  String get shosetsuNeedsConfig => 'لديها إعدادات';

  @override
  String shosetsuUnsupportedLibVer(String libVer) {
    return 'تحتاج مكتبة Shosetsu $libVer';
  }

  @override
  String get shosetsuStaleIndex => 'عرض الفهرس المحفوظ — تعذّر التحديث';

  @override
  String get dexTrustTitle => 'التحقق من الإضافة';

  @override
  String dexTrustFirstInstall(String name) {
    return 'لم يتم التحقق من $name على هذا الجهاز من قبل. لا يعلن مستودعه عن موقّع أو بصمة للتحقق منها، لذا سيتم تسجيل بصمته الآن وسيتم الاستفسار عن أي تغييرات لاحقة.';
  }

  @override
  String dexTrustSignerChanged(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return 'يتم الآن توقيع $name من قبل موقّع مختلف عن الذي قبلته من قبل (الإصدار $oldVersion إلى $newVersion). تابع فقط إذا كنت تتوقع تغيير الناشر.';
  }

  @override
  String dexTrustSignerMissing(String name) {
    return 'تعذر قراءة موقّع $name، لذا لا يمكن إثبات الاستمرارية مع الإصدار الذي قبلته.';
  }

  @override
  String dexTrustUnsignedUpdate(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return 'لا يوجد موقّع للتحقق منه في $name، وقد تغير ملفه في هذا التحديث (الإصدار $oldVersion إلى $newVersion). القبول سيسجل البصمة الجديدة.';
  }

  @override
  String dexTrustHashChangedUpdate(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return 'تغير $name في هذا التحديث (الإصدار $oldVersion إلى $newVersion). مستودعه لا يثبت الملف الجديد، لذا فإن القبول سيسجل البصمة الجديدة.';
  }

  @override
  String dexTrustLegacy(String name) {
    return 'تم تثبيت $name قبل وجود التحقق ولم يتم التحقق منه على هذا الجهاز من قبل. لن يتم تحميله حتى تقبله هنا.';
  }

  @override
  String dexTrustHashMismatch(String name) {
    return 'لم يعد ملف $name على هذا الجهاز يطابق البصمة التي قبلتها. لن يتم تحميله حتى تقبل الملف المتغير هنا.';
  }

  @override
  String get dexTrustFullAccess =>
      'تعمل الإضافات بصلاحيات كاملة داخل التطبيق. التحقق يثبت الاستمرارية فقط، وليس أن الإضافة جيدة.';

  @override
  String get dexTrustPermissions => 'الأذونات المعلنة:';

  @override
  String get dexTrustNoPermissions =>
      'تعذر قراءة أي أذونات معلنة لهذه الإضافة.';

  @override
  String dexTrustFileHash(String hash) {
    return 'بصمة الملف: $hash';
  }

  @override
  String dexTrustSigner(String hash) {
    return 'بصمة الموقّع: $hash';
  }

  @override
  String dexTrustRepo(String repo) {
    return 'المستودع: $repo';
  }

  @override
  String get dexTrustAccept => 'الثقة والتثبيت';

  @override
  String get dexTrustRefusedHash =>
      'محظور: الملف الذي تم تنزيله لا يطابق البصمة المعلنة من مستودعه.';

  @override
  String get dexTrustRefusedSigner =>
      'محظور: هذه الإضافة غير موقعة من قبل الموقّع الذي يعلنه مستودعها.';

  @override
  String get dexTrustRefusedDowngrade =>
      'محظور: لا يُسمح بخفض إصدار الإضافة إلى إصدار أقدم.';

  @override
  String get dexTrustRefusedUnreadable =>
      'محظور: تعذر قراءة ملف الإضافة أو التحقق منه.';

  @override
  String get dexTrustRefusedGeneric =>
      'محظور بواسطة بوابة ثقة الإضافات. تم الاحتفاظ بالإصدار السابق.';

  @override
  String get dexQuarantineTitle => 'إضافات تحتاج إلى التحقق';

  @override
  String get dexQuarantineBody =>
      'هذه الإضافات موجودة على هذا الجهاز لكنها لا تُحمّل حتى تتحقق من كل واحدة.';

  @override
  String get dexQuarantineVerify => 'تحقق';

  @override
  String get dexVerifying => 'جارٍ التحقق من الإضافات…';

  @override
  String get dexTrustUpdateDeferred =>
      'تحتاج بعض تحديثات الإضافات إلى التحقق منك في المصادر قبل أن تتمكن من التثبيت.';

  @override
  String get dexQuarantineReasonLegacy =>
      'تم تثبيته قبل وجود التحقق؛ لا يُحمَّل حتى تقبله.';

  @override
  String get dexQuarantineReasonHashMismatch =>
      'تغيّر الملف منذ قبولك له؛ لا يُحمَّل حتى تقبل التغيير.';

  @override
  String get dexQuarantineReasonSignerChanged =>
      'موقّع من موقّع مختلف عن الذي قبلته؛ لا يُحمَّل حتى تقبله.';

  @override
  String get dexQuarantineReasonSignerMissing =>
      'تعذّرت قراءة موقّعه، فلا يمكن إثبات الاستمرارية؛ لا يُحمَّل حتى تقبله.';

  @override
  String get dexQuarantineReasonUnreadable =>
      'تعذّرت قراءة هذا الملف أو التحقق منه، فلا يمكن تحميله. ألغِ تثبيته وأعد تثبيته من مستودعه.';

  @override
  String get dexQuarantineReasonCorrupt =>
      'تعذّرت قراءة سجلات التحقق؛ لا يُحمَّل حتى تقبله مجددًا.';

  @override
  String get indexCacheStale => 'يتم عرض النسخة المحفوظة — تعذّر التحديث';

  @override
  String get updateCheckUnknown =>
      'تعذّر التحقق من التحديثات — يتم عرض المعلومات المحفوظة';

  @override
  String get stremioBadgeConfigurationRequired => 'الإعداد مطلوب';

  @override
  String get kotatsu => 'Kotatsu';

  @override
  String get addKotatsuRepo => 'إضافة مستودع Kotatsu';

  @override
  String get pasteRepoBaseUrlKotatsu =>
      'الصق عنوان URL الأساسي للمستودع — سيجد التطبيق ملف index.min.json بنفسه. يعمل الرابط المباشر إلى index.min.json أيضًا.';

  @override
  String get kotatsuUnsupportedRepo =>
      'شكل مستودع Kotatsu غير مدعوم. يُدعم فقط فهرس إضافات JAR الكلاسيكي (index.min.json مع إدخالات الإضافات).';

  @override
  String get kotatsuRepoLoadFailed => 'تعذّر تحميل هذا المستودع.';

  @override
  String get kotatsuInstallFailed =>
      'تعذّر تثبيت هذه الإضافة. تم الاحتفاظ بالإصدار السابق.';

  @override
  String kotatsuInstalledSources(int n) {
    return 'تم تثبيت الإضافة: $n مصدرًا. فعّل ما تريده في «المثبتة».';
  }

  @override
  String kotatsuEntrySummary(String version, int manga, int novel) {
    return 'v$version · $manga مصدر مانغا · $novel رواية (يتم تخطيها)';
  }

  @override
  String get kotatsuNoRepos =>
      'لم تتم إضافة مستودعات Kotatsu بعد.\nاضغط «إضافة مستودع Kotatsu» لإضافة واحد.';

  @override
  String get kotatsuNoInstalled => 'لا توجد مصادر Kotatsu مثبتة.';

  @override
  String get hayaseExtensions => 'إضافات Hayase';

  @override
  String get hayaseAddIndex => 'إضافة فهرس';

  @override
  String get hayaseIndexUrl => 'رابط فهرس Hayase';

  @override
  String get hayasePrivacyNote =>
      'إضافات Hayase هي كود من جهات خارجية يعثر على إصدارات التورنت. تُدعم إضافات التورنت فقط؛ وتُصفّى إدخالات NZB والترجمة وWebSeed. لا تعمل الإضافة إلا عند تشغيلها، وترى العناوين التي تبحث عنها وتشغّلها، ويمكنها الاتصال بخوادمها الخاصة. تشغيل التورنت هو نظير لنظير ويتطلب قبول تحذير الخصوصية أولًا. محتوى 18+ ليس موسومًا دائمًا. فعّل فقط الإضافات التي تثق بها.';

  @override
  String get hayaseExtensionsEnabled => 'تفعيل إضافات Hayase';

  @override
  String get hayaseNoRepositories => 'لا توجد فهارس بعد. أضف واحدًا للبدء.';

  @override
  String get hayaseRepositoryAdded => 'تمت إضافة الفهرس';

  @override
  String get hayaseRepositoryRemoved => 'تمت إزالة الفهرس';

  @override
  String get hayaseRepositoryRefreshed => 'تم تحديث الفهرس';

  @override
  String get hayaseRequestFailed => 'فشل طلب Hayase';

  @override
  String hayaseExtensionsCount(int count) {
    return '$count إضافة';
  }

  @override
  String hayaseFilteredCount(int count) {
    return '$count غير مدعومة (NZB/ترجمة/WebSeed)';
  }

  @override
  String hayaseHiddenNsfwCount(int count) {
    return '$count مخفية (مفتاح 18+ متوقف)';
  }

  @override
  String get hayaseAndroidOnly =>
      'يتطلب تشغيل التورنت وتنزيلاته محرك تورنت أندرويد، وهو غير موجود على هذه المنصة. يمكن إدارة الفهارس والإضافات هنا، لكن مصادر Hayase لن تظهر أو تعمل على هذا الجهاز.';

  @override
  String hayaseCredentialOptions(int count) {
    return 'تم تجاهل $count من خيارات بيانات الاعتماد';
  }

  @override
  String get torrentPrivacyTitle => 'خصوصية النظير لنظير';

  @override
  String get torrentPrivacyBody =>
      'تتصل التورنتات مباشرة بأشخاص آخرين (أقران). سيكون عنوان IP الخاص بك مرئيًا للأقران والمتتبعات وDHT، ويرفع جهازك أجزاء أثناء تشغيل تورنت أو تنزيله. إيقاف التشغيل أو إيقاف التنزيل مؤقتًا أو إلغاؤه أو إيقاف النظير لنظير أو تبديل الملف الشخصي يغلق الاتصالات؛ ولا يستمر أي بذر في الخلفية بعد ذلك. التنزيل الذي انقطع بسبب إغلاق التطبيق لا يُستأنف إلا للملف الشخصي نفسه الذي سمح بالنظير لنظير، والتنزيل المتوقف مؤقتًا لا يُستأنف أبدًا من تلقاء نفسه. ما إذا كان استخدام التورنت مسموحًا على شبكتك وبموجب قانونك المحلي هو مسؤوليتك. السماح بالنظير لنظير لهذا الملف الشخصي؟';

  @override
  String get torrentPrivacyAllow => 'السماح بالنظير لنظير';

  @override
  String get torrentPrivacyDecline => 'ليس الآن';

  @override
  String get torrentPrivacyAllowed => 'النظير لنظير مسموح لهذا الملف الشخصي';

  @override
  String get torrentPrivacyOff => 'النظير لنظير متوقف لهذا الملف الشخصي';

  @override
  String get torrentClearCache => 'مسح ذاكرة التورنت المؤقتة';

  @override
  String get torrentCacheCleared => 'تم مسح ذاكرة التورنت المؤقتة';

  @override
  String get suggestedKindMusic => 'موسيقى';

  @override
  String get echoExtensions => 'إضافات Echo';

  @override
  String get echoMusicExtensions => 'إضافات الموسيقى';

  @override
  String get echoMusicExtensionsAndroidOnly => 'إضافات الموسيقى (أندرويد فقط)';

  @override
  String get echoAddIndex => 'إضافة فهرس';

  @override
  String get echoIndexUrl => 'رابط فهرس Echo';

  @override
  String get echoPrivacyNote =>
      'إضافات Echo هي كود أندرويد من طرف ثالث مع وصول كامل إلى التطبيق. تُدعم إضافات الموسيقى فقط؛ وتُصفّى كلمات الأغاني والمتعقبات وأدوات التنزيل والعناصر غير الموسيقية. لا تُنزَّل الإضافة إلا عند تشغيلها بعد تأكيد الثقة، وترى المقاطع التي تبحث عنها وتشغلها. لا يتم تسجيل الدخول ولا تُعطى بيانات اعتماد للإضافات، لذا قد لا تعمل الإضافات التي تحتاج إلى حساب. محتوى 18+ ليس موسومًا دائمًا. فعّل فقط الإضافات التي تثق بها. مدعومة أيضًا إضافات كلمات الأغاني؛ النقر على كلمات الأغاني يرسل المقطع المشغّل إلى إضافة كلمات فعّلتها.';

  @override
  String get echoExtensionsEnabled => 'تفعيل إضافات Echo';

  @override
  String get echoNoRepositories => 'لا توجد فهارس بعد. أضف واحدًا للبدء.';

  @override
  String get echoRepositoryAdded => 'تمت إضافة الفهرس';

  @override
  String get repositoryAlreadyInProfile =>
      'هذا المستودع موجود بالفعل في ملفك الشخصي.';

  @override
  String get removeRepositoryLastOwner =>
      'هذا آخر ملف شخصي يستخدم هذا المستودع، لذا سيتم حذفه من هذا الجهاز وإلغاء تثبيت إضافاته.';

  @override
  String get removeRepositoryOtherProfilesKeep =>
      'ما تزال ملفات شخصية أخرى تستخدم هذا المستودع، لذا سيبقى هو وإضافاته المثبتة على هذا الجهاز من أجلها.';

  @override
  String get echoRepositoryRemoved => 'تمت إزالة الفهرس';

  @override
  String get echoRepositoryRefreshed => 'تم تحديث الفهرس';

  @override
  String get echoRequestFailed => 'فشل طلب Echo';

  @override
  String get stremioRequestFailed => 'فشل طلب Stremio';

  @override
  String echoExtensionsCount(int count) {
    return '$count إضافة';
  }

  @override
  String echoFilteredCount(int count) {
    return '$count غير مدعومة (متعقب/أخرى/غير موسيقى)';
  }

  @override
  String echoHiddenNsfwCount(int count) {
    return '$count مخفية (مفتاح 18+ متوقف)';
  }

  @override
  String get echoAndroidOnly =>
      'إضافات Echo هي كود أندرويد ولا يمكنها العمل على هذه المنصة. يمكن إدارة الفهارس هنا، لكن الإضافات لن تُثبَّت أو تُشغَّل على هذا الجهاز.';

  @override
  String get echoSearchTracks => 'بحث المقاطع';

  @override
  String get echoLyrics => 'كلمات الأغنية';

  @override
  String get echoLyricsLoading => 'جارٍ تحميل الكلمات…';

  @override
  String get echoLyricsNone => 'لم يتم العثور على كلمات لهذا المقطع.';

  @override
  String get echoSearchHint => 'أغنية أو فنان';

  @override
  String get echoNoTracks => 'لا توجد مقاطع بعد. ابحث بإضافة نشطة.';

  @override
  String get echoNoActiveExtensions =>
      'لا توجد إضافة Echo نشطة. أضف فهرسًا وشغّل واحدة أدناه.';

  @override
  String get echoInstalled => 'مثبتة';

  @override
  String get echoUpdateExtension => 'تحديث الإضافة';

  @override
  String get echoBrowseCatalog => 'تصفح الكتالوج';

  @override
  String get echoCatalogUnavailable => 'الكتالوج غير متاح لهذا الملف الشخصي.';

  @override
  String get echoCatalogUnsupported =>
      'لا يحتوي هذا الامتداد على كتالوج للتصفح.';

  @override
  String get echoCatalogEmpty => 'لا شيء هنا بعد.';

  @override
  String get echoPlayAll => 'تشغيل الكل';

  @override
  String get echoRadio => 'راديو';

  @override
  String get echoKindTrack => 'أغنية';

  @override
  String get echoKindAlbum => 'ألبوم';

  @override
  String get echoKindArtist => 'فنان';

  @override
  String get echoKindPlaylist => 'قائمة تشغيل';

  @override
  String get echoLibrary => 'مكتبة الموسيقى';

  @override
  String get echoFavorites => 'المفضلة';

  @override
  String get echoPlaylists => 'قوائم التشغيل';

  @override
  String get echoHistory => 'سجل الاستماع';

  @override
  String get echoNoFavorites => 'لا مفضلة بعد. اضغط على القلب في مقطع.';

  @override
  String get echoNoPlaylists => 'لا قوائم تشغيل بعد.';

  @override
  String get echoNoHistory => 'لم يُشغَّل شيء بعد.';

  @override
  String get echoCreatePlaylist => 'قائمة تشغيل جديدة';

  @override
  String get echoPlaylistName => 'اسم قائمة التشغيل';

  @override
  String get echoAddToPlaylist => 'إضافة إلى قائمة تشغيل';

  @override
  String get echoPlayNext => 'تشغيل التالي';

  @override
  String get echoAddToQueue => 'إضافة إلى قائمة الانتظار';

  @override
  String get echoQueue => 'قائمة الانتظار';

  @override
  String get echoShuffle => 'خلط';

  @override
  String get echoRepeatOff => 'التكرار متوقف';

  @override
  String get echoRepeatAll => 'تكرار الكل';

  @override
  String get echoRepeatOne => 'تكرار واحد';

  @override
  String get echoClearHistory => 'مسح السجل';

  @override
  String get echoClearUpcoming => 'مسح القادم';

  @override
  String get echoRemoveFromQueue => 'إزالة من قائمة الانتظار';

  @override
  String get echoDeletePlaylist => 'حذف قائمة التشغيل';

  @override
  String get echoRenamePlaylist => 'إعادة تسمية قائمة التشغيل';

  @override
  String get echoAddFavorite => 'إضافة إلى المفضلة';

  @override
  String get echoRemoveFavorite => 'إزالة من المفضلة';

  @override
  String get echoLibraryIncognito =>
      'وضع التصفح المتخفي مفعّل: لا يُسجَّل سجل الاستماع وتُهمل عمليات حفظ المكتبة.';

  @override
  String get echoLibrarySaveFailed => 'تعذّر الحفظ في مكتبة الموسيقى.';

  @override
  String get echoRemoveFromPlaylist => 'إزالة من قائمة التشغيل';

  @override
  String get echoNowPlaying => 'يُشغَّل الآن';

  @override
  String get echoOpenPlayer => 'فتح المشغّل';

  @override
  String get echoResolving => 'جارٍ تحميل المقطع…';

  @override
  String get echoPlaybackError => 'تعذّر تشغيل هذا المقطع.';

  @override
  String get echoSeekBack => 'رجوع 10 ثوانٍ';

  @override
  String get echoSeekForward => 'تقديم 10 ثوانٍ';

  @override
  String get echoLyricsNotFound =>
      'لم يتم العثور على كلمات متزامنة لهذا المقطع.';

  @override
  String get echoLyricsRateLimited =>
      'البحث عن الكلمات محدود المعدل. حاول لاحقًا.';

  @override
  String get echoLyricsUnavailable => 'الكلمات غير متاحة الآن.';

  @override
  String get echoLyricsKaraoke => 'كاريوكي';

  @override
  String get echoVisualizer => 'المؤثرات البصرية';

  @override
  String get echoSmartQueue => 'قائمة ذكية';

  @override
  String get echoUpNext => 'التالي في القائمة';

  @override
  String get echoPreviouslyPlayed => 'تم تشغيله سابقًا';

  @override
  String get echoMoveUp => 'نقل لأعلى';

  @override
  String get echoMoveDown => 'نقل لأسفل';

  @override
  String get echoCurrentTrack => 'المقطع الحالي';

  @override
  String echoQueuePosition(int current, int total) {
    return '$current من $total';
  }

  @override
  String get echoPrevious => 'السابق';

  @override
  String get echoStop => 'إيقاف';

  @override
  String get statistics => 'الإحصائيات';

  @override
  String get statisticsSubtitle => 'ملخصك المحلي';

  @override
  String statsSinceRecording(String date) {
    return 'منذ بدء التسجيل $date';
  }

  @override
  String get statsLocalOnly =>
      'محفوظة على هذا الجهاز فقط. لا يُرسل أو يُزامن شيء.';

  @override
  String get statsPeriodMonth => 'الشهر';

  @override
  String get statsPeriodYear => 'السنة';

  @override
  String get statsPeriodAll => 'الكل';

  @override
  String get statsRecordedTime => 'الوقت المسجل';

  @override
  String get statsEstimatedTime => 'الوقت التقديري';

  @override
  String get statsUnknownDuration => 'اكتمل، المدة غير معروفة';

  @override
  String statsEpisodesFinished(int count) {
    return 'الحلقات المكتملة: $count';
  }

  @override
  String statsChaptersFinished(int count) {
    return 'الفصول المكتملة: $count';
  }

  @override
  String statsPagesRead(int count) {
    return 'الصفحات المقروءة: $count';
  }

  @override
  String statsCurrentStreak(int count) {
    return 'السلسلة الحالية (أيام): $count';
  }

  @override
  String statsLongestStreak(int count) {
    return 'أطول سلسلة (أيام): $count';
  }

  @override
  String get statsTopGenre => 'النوع الأبرز';

  @override
  String statsGenreCoverage(int percent) {
    return 'النوع معروف لـ $percent٪ من الوقت المحسوب';
  }

  @override
  String get statsTopFormat => 'الصيغة الأبرز';

  @override
  String get statsTopTitle => 'العنوان الأبرز';

  @override
  String get statsNoGenreData => 'غير معروف بعد';

  @override
  String get statsEmpty => 'لا نشاط مسجل بعد. شاهد أو اقرأ شيئًا وسيظهر هنا.';

  @override
  String get statsEmptyPeriod => 'لا نشاط مسجل في هذه الفترة.';

  @override
  String get statsLegacyTitle => 'السجل على هذا الجهاز';

  @override
  String statsLegacyBody(int watch, int read) {
    return 'يوجد $watch عنوانًا شاهدته و$read عنوانًا قرأته في سجلك، بما في ذلك عناوين من قبل بدء التسجيل. لا يمكن إعادة بناء الوقت القديم، لذا لا يُضاف إلى الأرقام أعلاه.';
  }

  @override
  String get statsDownloadsDeferred =>
      'التنزيلات غير مشمولة بعد: فهي تخص الجهاز بأكمله لا ملفًا واحدًا.';

  @override
  String get statsShareWrapped => 'مشاركة الملخص';

  @override
  String get statsWrappedTitle => 'ملخص Hutatsu الخاص بي';

  @override
  String statsInvalidEntries(int count) {
    return 'تم تخطي $count سجل غير قابل للقراءة.';
  }

  @override
  String statsDurationSeconds(int count) {
    return '$count ث';
  }

  @override
  String statsDurationMinutes(int count) {
    return '$count د';
  }

  @override
  String statsDurationHoursMinutes(int hours, int minutes) {
    return '$hours س $minutes د';
  }

  @override
  String get statsRecordedCaveat =>
      'الوقت المسجل يحسب ثواني المحتوى: التشغيل حتى 2x يُحسب كاملًا، والتشغيل الأسرع يُحسب بحد أقصى ضعف الوقت الحقيقي إجمالًا عبر كل العناوين، والقفزات لا تُحسب. وقت المانغا يُقدَّر بـ20 ثانية لكل صفحة، وبحد أقصى صفحة واحدة محسوبة كل ثانيتين إجمالًا.';

  @override
  String get statsSharePeriodMonth => 'الفترة: هذا الشهر';

  @override
  String get statsSharePeriodYear => 'الفترة: هذا العام';

  @override
  String get statsSharePeriodAll => 'الفترة: كل الوقت المسجل';

  @override
  String statsCurrentStreakAllTime(int count) {
    return 'السلسلة الحالية، منذ البداية (أيام): $count';
  }

  @override
  String statsLongestStreakAllTime(int count) {
    return 'أطول سلسلة، منذ البداية (أيام): $count';
  }

  @override
  String get smartDownloads => 'التنزيلات الذكية';

  @override
  String get smartDownloadsSubtitle =>
      'جهّز تلقائيًا الحلقات أو الفصول التالية للعناوين التي تتابعها، لهذا الملف الشخصي فقط.';

  @override
  String smartNextCount(int count) {
    return 'احتفظ بالتالية $count';
  }

  @override
  String get smartWifiOnly => 'Wi-Fi فقط';

  @override
  String get smartWifiOnlySubtitle =>
      'تبدأ التنزيلات الذكية فقط على شبكة غير محدودة. لا يتوقف تنزيل جارٍ إذا تغيّرت الشبكة.';

  @override
  String get smartStorageCap => 'حد التخزين الذكي';

  @override
  String get smartNoCap => 'بدون حد';

  @override
  String smartCapGb(int gb) {
    return '$gb GB';
  }

  @override
  String smartPoolUsage(String used, String cap) {
    return 'التنزيلات الذكية: $used من $cap (لا تُحسب اليدوية)';
  }

  @override
  String smartPoolUsageNoCap(String used) {
    return 'التنزيلات الذكية: $used (لا تُحسب اليدوية)';
  }

  @override
  String get smartDeleteFinished => 'الحذف بعد الانتهاء';

  @override
  String get smartDeleteFinishedSubtitle =>
      'يزيل التنزيلات الذكية بعد إنهائها. لا تُزال المثبتة واليدوية تلقائيًا أبدًا.';

  @override
  String get smartWaitingWifi => 'بانتظار Wi-Fi';

  @override
  String get smartStorageFull =>
      'التخزين الذكي ممتلئ — احذف يدويًا أو ارفع الحد. التنزيلات اليدوية ما تزال تعمل.';

  @override
  String get smartUnknownSize =>
      'بعض التنزيلات الذكية حجمها غير معروف (مجلد مخصص)، لذا تتوقف الجديدة حتى تُعرف الأحجام. احذف التنزيل غير معروف الحجم لإلغاء التوقف.';

  @override
  String get smartBudget => 'ميزانية تخزين التنزيلات';

  @override
  String smartBudgetUsage(String used, String budget, String remaining) {
    return 'كل التنزيلات: $used من $budget (المتبقي $remaining، وتُحسب اليدوية أيضًا)';
  }

  @override
  String smartBudgetUsageNoLimit(String used) {
    return 'كل التنزيلات: $used (تُحسب اليدوية أيضًا)';
  }

  @override
  String smartBudgetUnknown(int count) {
    return '$count بحجم غير معروف';
  }

  @override
  String get smartBudgetExceeded =>
      'تم بلوغ ميزانية التنزيلات — التنزيلات الذكية متوقفة. احذف شيئًا بنفسك أو ارفع الميزانية؛ لا يُحذف شيء تلقائيًا. اليدوية ما تزال تعمل.';

  @override
  String get smartBudgetUnknownSize =>
      'بعض التنزيلات حجمها غير معروف، لذا تتوقف الذكية حتى تُعرف الأحجام أو تُعطَّل الميزانية. اليدوية ما تزال تعمل. احذف التنزيل غير معروف الحجم لإلغاء التوقف.';

  @override
  String get smartCapCorrupt =>
      'تعذّرت قراءة حد تخزين التنزيلات الذكية المحفوظ، لذا تتوقف التنزيلات الذكية. استخدم زري − / + لتعيين حد جديد أو إيقافه. التنزيلات اليدوية ما تزال تعمل.';

  @override
  String get smartBudgetCorrupt =>
      'تعذّرت قراءة ميزانية التنزيل المحفوظة، لذا تتوقف التنزيلات الذكية. استخدم زري − / + لتعيين ميزانية جديدة أو إيقافها. التنزيلات اليدوية ما تزال تعمل.';

  @override
  String get smartLimitsNote =>
      'يعمل أثناء فتح التطبيق. تُنزَّل الفصول واحدًا تلو الآخر في المقدمة. يخضع التورنت وDASH لنفس حدود التنزيلات اليدوية.';

  @override
  String get smartPin => 'تثبيت (احتفاظ)';

  @override
  String get smartUnpin => 'إلغاء التثبيت';

  @override
  String get transferTitle => 'النقل إلى جهاز آخر';

  @override
  String get transferSubtitle =>
      'المكتبة والسجل والملف الشخصي عبر Wi-Fi المنزل';

  @override
  String get transferReceiveHere => 'الاستلام على هذا الجهاز';

  @override
  String get transferSendFromHere => 'الإرسال من هذا الجهاز';

  @override
  String get transferSendToDevice => 'الإرسال إلى جهاز يعرض رمز QR';

  @override
  String get transferReceiveFromDevice => 'الاستلام من جهاز يعرض رمز QR';

  @override
  String get transferChooseProfile => 'الملف الشخصي المراد إرساله';

  @override
  String get transferSourcesNote =>
      'الإضافات والمصادر لا تنتقل. ثبّتها مجددًا على الجهاز الجديد. تسجيلات الدخول والرموز لا تنتقل أبدًا.';

  @override
  String get transferIncognitoNote =>
      'وضع التخفي مفعّل. سيظل سجلك الحالي يُرسل إذا تابعت.';

  @override
  String get transferScanQr => 'مسح رمز QR';

  @override
  String get transferShowQrHint =>
      'على الجهاز الآخر، افتح النقل إلى جهاز آخر وامسح هذا الرمز.';

  @override
  String transferExpiresIn(int seconds) {
    return 'ينتهي الرمز خلال $seconds ثانية';
  }

  @override
  String get transferWaiting => 'في انتظار الجهاز الآخر…';

  @override
  String get transferSasTitle => 'تحقق من الرمز';

  @override
  String transferSasBody(String peer) {
    return 'يجب أن يعرض الجهازان الرمز نفسه. متصل بـ $peer.';
  }

  @override
  String get transferSasMatch => 'الرمزان متطابقان';

  @override
  String get transferSasReject => 'الرمزان غير متطابقين';

  @override
  String get transferPreviewTitle => 'المراجعة قبل النقل';

  @override
  String transferPreviewNew(int count) {
    return '$count عنصر جديد';
  }

  @override
  String transferPreviewUpdated(int count) {
    return '$count حُدّث بسجل أحدث';
  }

  @override
  String transferPreviewExisting(int count) {
    return '$count موجود هنا بالفعل';
  }

  @override
  String transferPreviewConflicts(int count) {
    return '$count تعارض بقي كما هو هنا';
  }

  @override
  String transferPreviewRejected(int count) {
    return '$count عنصر رُفض';
  }

  @override
  String transferPreviewSettings(int count) {
    return '$count إعداد مختلف';
  }

  @override
  String get transferApplySettings => 'تطبيق الإعدادات المختلفة أيضًا';

  @override
  String get transferTargetProfile => 'وضع العناصر في الملف الشخصي';

  @override
  String transferCreateProfile(String name) {
    return 'إنشاء الملف الشخصي $name';
  }

  @override
  String get transferProfileNoPin =>
      'يصل الملف الشخصي المنقول دون رقم PIN. اقفله مجددًا على هذا الجهاز إن أردت.';

  @override
  String get transferCommit => 'نقل العناصر إلى هنا';

  @override
  String get transferCancel => 'إلغاء';

  @override
  String transferWorking(int done, int total) {
    return 'جارٍ النقل… $done/$total';
  }

  @override
  String get transferDone => 'تم. دُمجت العناصر؛ لم يُحذف شيء هنا.';

  @override
  String get transferDoneAlready => 'نُقل سابقًا. لم يُطبق شيء مرتين.';

  @override
  String get transferFailed => 'فشل النقل. لم يتغير شيء.';

  @override
  String get transferErrorExpired =>
      'انتهت صلاحية رمز النقل هذا أو تم استخدامه بالفعل. أنشئ رمز QR جديدًا.';

  @override
  String get transferErrorRefused => 'تم رفض النقل. لم يتغير شيء.';

  @override
  String get transferErrorTimeout => 'انتهت مهلة النقل. لم يتغير شيء.';

  @override
  String get transferErrorBadQr => 'رمز QR هذا غير مطابق. أنشئ رمز QR جديدًا.';

  @override
  String get transferErrorUpdate =>
      'حدّث Hutatsu على الجهازين لنقل البيانات بينهما.';

  @override
  String get transferErrorTooLarge =>
      'هذه المكتبة كبيرة جدًا لنقلها في عملية واحدة.';

  @override
  String get transferErrorDisconnected =>
      'انقطع اتصال الجهاز الآخر. لم يتغير شيء.';

  @override
  String get transferErrorNoNetwork => 'صِل هذا الجهاز بشبكة Wi-Fi أولًا.';

  @override
  String get transferNothing => 'لا شيء جديد للنقل.';

  @override
  String transferDirectionSend(String peer) {
    return 'الإرسال إلى $peer';
  }

  @override
  String transferDirectionReceive(String peer) {
    return 'الاستلام من $peer';
  }

  @override
  String get transferCommitting =>
      'جارٍ الحفظ على هذا الجهاز… لا يمكن إلغاء هذه الخطوة.';

  @override
  String get transferErrorAdoptFailed =>
      'تم حفظ العناصر، لكن تعذّرت إضافة الملف الشخصي. أعد تشغيل التطبيق وتحقق من ملفاتك الشخصية.';

  @override
  String get transferGuestBucketNote =>
      'أنت غير مسجل الدخول: تذهب العناصر إلى بيانات الضيف على هذا الجهاز، ولا يتم إنشاء ملف شخصي للحساب.';

  @override
  String transferPreviewAdultRejected(int count) {
    return 'تم رفض $count عنصر للبالغين لملف الأطفال';
  }

  @override
  String transferPreviewSenderKids(String value) {
    return 'ملف المرسل للأطفال: $value';
  }

  @override
  String transferPreviewTargetKids(String value) {
    return 'ملف الوجهة للأطفال: $value';
  }

  @override
  String get transferErrorPreviewStale =>
      'تغيرت البيانات على هذا الجهاز أثناء المراجعة. لم يتغير شيء؛ ابدأ النقل من جديد.';

  @override
  String get transferPairNote =>
      'يعرض أحد الجهازين رمز QR ويمسحه الآخر بكاميرا الهاتف. النقل من تلفاز إلى تلفاز وسطح المكتب غير مدعوم.';

  @override
  String get smartCollections => 'المجموعات الذكية';

  @override
  String get newSmartCollection => 'مجموعة ذكية جديدة';

  @override
  String get editSmartCollection => 'تعديل المجموعة الذكية';

  @override
  String get smartCollectionNameHint => 'مثال: أكشن لم يُشاهد';

  @override
  String get smartLocalOnlyNote =>
      'المجموعات الذكية موجودة على هذا الجهاز لهذا الملف فقط. لا تتم مزامنتها مع حسابك.';

  @override
  String get smartMatchAll => 'مطابقة كل القواعد';

  @override
  String get smartMatchAny => 'مطابقة أي قاعدة';

  @override
  String get smartAddRule => 'إضافة قاعدة';

  @override
  String get smartNoRules =>
      'لا قواعد بعد. مجموعة بلا قواعد لا تطابق شيئًا — أضف قاعدة لملئها.';

  @override
  String get smartRuleGenre => 'النوع';

  @override
  String get smartRuleWatchStatus => 'حالتي';

  @override
  String get smartRulePublicationStatus => 'حالة النشر';

  @override
  String get smartRuleCatalogueScore => 'نتيجة الكتالوج (0-100)';

  @override
  String get smartRuleUserScore => 'نتيجتي';

  @override
  String get smartRuleYear => 'سنة الإصدار';

  @override
  String get smartRuleSource => 'المصدر';

  @override
  String get smartRuleSavedFrom => 'حُفظ من';

  @override
  String get smartRuleMediaType => 'النوع';

  @override
  String get smartRuleUnwatched => 'لم يبدأ بعد';

  @override
  String get smartRuleStaleDays => 'لم يُلمس منذ أيام';

  @override
  String smartStaleSummary(int days) {
    return 'لم يُلمس منذ $days يومًا على الأقل';
  }

  @override
  String get smartGenreAnyNote =>
      'يطابق العنوان إذا كان لديه أي من الأنواع المختارة.';

  @override
  String get smartYearUnknownNote =>
      'يمكن الحكم على العناوين المحفوظة ذات سنة إصدار معروفة؛ أما العناوين القديمة بلا سنة فتُحسب غير معروفة حتى تفتح تفاصيلها مجددًا. العناوين المحفوظة سابقًا، أو التي لا يذكر مصدرها سنة إصدار، لا يمكن لقاعدة السنة الحكم عليها. العناوين المحفوظة حديثًا تحمل سنتها عندما يذكرها المصدر.';

  @override
  String get smartPreviewTitle => 'معاينة';

  @override
  String smartPreviewMatched(int count) {
    return '$count عنوانًا يطابق';
  }

  @override
  String smartPreviewUnknown(int count) {
    return '$count عنوانًا تعذر الحكم عليه (بيانات مفقودة)';
  }

  @override
  String smartPreviewGated(int count) {
    return '$count عنوانًا للبالغين مخفي بواسطة هذا الملف';
  }

  @override
  String get smartPreviewEmpty => 'لا عناوين تطابق هذه القواعد بعد.';

  @override
  String get smartPreviewAllUnknown =>
      'لم يطابق شيء، وبعض العناوين تعذر الحكم عليها لأن بياناتها مفقودة.';

  @override
  String get smartDeleteCollection => 'حذف المجموعة الذكية';

  @override
  String smartDeleteConfirm(String name) {
    return 'حذف $name؟ تبقى عناوينك؛ تختفي مجموعة القواعد هذه فقط.';
  }

  @override
  String get smartSaveFailed =>
      'تعذر الحفظ. قد يكون الاسم مستخدمًا أو تم بلوغ حد.';

  @override
  String smartRuleLimit(int count) {
    return '$count قاعدة كحد أقصى لكل مجموعة.';
  }

  @override
  String get smartMin => 'الأدنى';

  @override
  String get smartMax => 'الأقصى';

  @override
  String get smartDays => 'أيام';

  @override
  String get smartInvalidRange =>
      'أدخل نطاقًا صالحًا (الأدنى لا يتجاوز الأقصى).';

  @override
  String get smartPickValues => 'اختر القيم';

  @override
  String get smartCustomValueHint => 'أضف قيمتك الخاصة';

  @override
  String get smartRemoveRule => 'إزالة القاعدة';

  @override
  String smartMoreTitles(int count) {
    return 'و$count أخرى';
  }

  @override
  String get smartPubOngoing => 'مستمر';

  @override
  String get smartPubCompleted => 'مكتمل';

  @override
  String get smartPubHiatus => 'توقف مؤقت';

  @override
  String get smartPubCancelled => 'ملغي';

  @override
  String get smartPubUnknown => 'غير معروف';

  @override
  String get smartTypeManga => 'مانغا';

  @override
  String get smartTypeNovel => 'رواية';

  @override
  String get smartUnreadableNote =>
      'تعذّرت قراءة المجموعات الذكية على هذا الجهاز (ربما جاءت من إصدار أحدث). تُحفظ كما هي؛ وإنشاءها أو تعديلها متوقف مؤقتًا.';

  @override
  String get smartCorruptNote =>
      'تعذّرت قراءة بعض المجموعات الذكية على هذا الجهاز وتُحفظ كما هي. المجموعات المعروضة تعمل، وإنشاءها أو تعديلها غير متوقف.';

  @override
  String smartOrderTruncated(int count) {
    return 'تعذّر إدراج $count من العناوين المطابقة في الترتيب المحفوظ (تم بلوغ الحد أو المعرّف غير قابل للاستخدام).';
  }

  @override
  String get becauseYou => 'لأنك…';

  @override
  String becauseYouFinished(String title, String genres) {
    return 'لأنك أنهيت $title · $genres';
  }

  @override
  String becauseYouWatching(String title, String genres) {
    return 'لأنك تشاهد $title · $genres';
  }

  @override
  String becauseYouReading(String title, String genres) {
    return 'لأنك تقرأ $title · $genres';
  }

  @override
  String get becauseYouToggleSubtitle =>
      'اختيارات شخصية من الأنواع التي أنهيتها أو تتابعها أو تركتها، تُحسب على هذا الجهاز.';

  @override
  String get liveActivityDownloading => 'جارٍ التنزيل';

  @override
  String get liveActivityNowPlaying => 'يتم التشغيل';

  @override
  String get liveActivityPaused => 'متوقف مؤقتًا';

  @override
  String get liveActivityQueued => 'في انتظار التنزيل';

  @override
  String liveActivityDownloadsCount(int count) {
    return '$count تنزيلات';
  }

  @override
  String get liveActivityShowTitles => 'إظهار العناوين في النشاط المباشر';

  @override
  String get liveActivityShowTitlesBody =>
      'السماح بالعناوين المؤكد أمانها على شاشة قفل iOS وDynamic Island. تبقى التنزيلات والعناوين الحساسة عامة دائمًا.';

  @override
  String get liveActivityFinalizing => 'جارٍ المعالجة…';

  @override
  String get liveActivityStale => 'افتح Hutatsu للتحديث';

  @override
  String get liveActivityReconnect => 'افتح Hutatsu لإعادة الاتصال';

  @override
  String get liveActivityTvRemote => 'جهاز تحكم التلفاز';

  @override
  String get siriSpotlightTitle => 'Siri وSpotlight';

  @override
  String get siriSpotlightBody =>
      'اسمح لـ Siri والاختصارات بمتابعة المشاهدة أو البحث عن العناوين، وفهرس مكتبتك في Spotlight. لا تُفهرس أبدًا عناوين البالغين أو العناوين غير المؤكدة للأطفال أو وضع التصفح الخفي.';

  @override
  String get spotlightInLibrary => 'في مكتبة Hutatsu الخاصة بك';

  @override
  String get siriNothingToContinue => 'لا شيء للمتابعة بعد';

  @override
  String get bgTasksTitle => 'الفحص والتنزيل في الخلفية';

  @override
  String get bgTasksBody =>
      'اسمح لـ iOS بإيقاظ Hutatsu للتحقق من الحلقات الجديدة ومواصلة التنزيلات الذكية. يقرر iOS ما إذا كان هذا يعمل ومتى — التوقيت غير مضمون أبدًا، ولا يعمل أبدًا لملفات Kids أو التصفح الخفي.';

  @override
  String get bgWifiOnlyTitle => 'تنزيلات الخلفية عبر Wi-Fi فقط';

  @override
  String get bgWifiOnlyBody =>
      'واصل التنزيلات في الخلفية عبر Wi-Fi فقط، وأوقفها مؤقتًا عند انخفاض البطارية أو وضع الطاقة المنخفضة.';

  @override
  String get widgetShowTitles => 'إظهار العناوين في الأداة';

  @override
  String get widgetShowTitlesBody =>
      'السماح لأداة متابعة المشاهدة بإظهار العنوان والغلاف. تبقى ملفات Kids والعناوين الحساسة عامة دائمًا؛ والتصفح الخفي يمسحها.';

  @override
  String get widgetAddTitle => 'إضافة عنصر متابعة المشاهدة';

  @override
  String get widgetAddBody =>
      'اطلب من المشغّل تثبيت عنصر متابعة المشاهدة. بعض المشغّلات لا تدعم ذلك؛ ولا يمكن لملفات الأطفال أو وضع التصفح الخفي إضافته.';

  @override
  String get widgetAddUnsupported =>
      'لا يستطيع هذا المشغّل إضافة العنصر. اضغط مطولًا على الشاشة الرئيسية وأضفه من قائمة العناصر.';

  @override
  String get widgetStatusChecking => 'جارٍ التحقق من الأدوات المثبتة…';

  @override
  String get widgetStatusUnknown => 'الأدوات المثبتة: غير معروف';

  @override
  String widgetInstalledCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count أدوات متابعة مثبتة',
      many: '$count أداة متابعة مثبتة',
      few: '$count أدوات متابعة مثبتة',
      two: '$count أداتا متابعة مثبتتان',
      one: '$count أداة متابعة مثبتة',
      zero: 'لا أدوات متابعة مثبتة',
    );
    return '$_temp0';
  }

  @override
  String get widgetAddRequested =>
      'تم سؤال المشغّل — أكّد هناك لإضافة الأداة. لم تُثبّت بعد.';

  @override
  String get shareExtensionTitle => 'المشاركة إلى Hutatsu';

  @override
  String get shareExtensionBody =>
      'السماح لورقة المشاركة بإرسال الروابط والنصوص إلى Hutatsu للبحث أو الحفظ. لا تتلقى ملفات Kids شيئًا؛ ويمكن للتصفح الخفي البحث فقط دون الحفظ أبدًا.';

  @override
  String get savedLinksTitle => 'الروابط المحفوظة';

  @override
  String get savedLinksEmpty =>
      'لا توجد روابط محفوظة بعد. شارك رابطًا إلى Hutatsu من تطبيق آخر واختر حفظ.';

  @override
  String get savedLinkSaved => 'تم حفظ الرابط';

  @override
  String get widgetOpenToContinue => 'افتح Hutatsu للمتابعة';

  @override
  String get widgetEpisode => 'الحلقة';

  @override
  String widgetEpisodeNumber(String number) {
    return 'الحلقة $number';
  }

  @override
  String widgetMinutesLeft(int minutes) {
    return 'تبقى $minutes دقيقة';
  }

  @override
  String get widgetUnderMinuteLeft => 'تبقى أقل من دقيقة';

  @override
  String get analyticsTitle => 'تحليلات الاستخدام';

  @override
  String get analyticsBody =>
      'أسماء الشاشات إضافة إلى بيانات تطبيق/جهاز/جلسة Firebase؛ على مستوى الجهاز، متوقفة للضيوف وKids والتصفح المتخفي';

  @override
  String get analyticsDisclosure =>
      'عند تفعيل هذا الخيار وتسجيل الدخول بملف غير Kids، يرسل Hutatsu إلى Google Firebase أسماء شاشات التطبيق (مثل /settings) إضافة إلى بيانات التطبيق والجهاز والجلسة التلقائية من Firebase. كما يرسل مراحل مسار صفحة التفاصيل (عرض/تشغيل/تنزيل/مفضلة، النتيجة، فئة المحتوى، هاتف/TV، بطل/حلقة/صفحة التفاصيل) كتسميات ثابتة فقط، وقد تظهر التسميات نفسها كمسار في تقارير الأعطال. لا تُرسل العناوين أو عمليات البحث أو أسماء الحسابات أو معرفاتها أو معرفات الملفات. يبقى الضيوف وملفات Kids ووضع التصفح المتخفي متوقفين دائمًا. إيقاف هذا الخيار يوقف الجمع اللاحق ويمسح بيانات Analytics المنتظرة على هذا الجهاز؛ ولا يمكن استرجاع البيانات المرسلة بالفعل إلى Google من التطبيق. تفعيل إيقاف تقارير الأعطال يوقف أيضًا مراحل المسار ومسار التنقل هذه، وإيقاف هذا المفتاح يوقف أيضًا مسار تنقل المسار في تقارير الأعطال. يتحكم هذا المفتاح في Analytics ومراقبة الأداء، لا في تقارير الأعطال أو الإشعارات.';

  @override
  String get appCheckTitle => 'فحص سلامة التطبيق (وضع المراقبة)';

  @override
  String get appCheckBody =>
      'يتحقق Firebase App Check من أن هذا تطبيق Hutatsu أصلي؛ مراقبة فقط، ولا يحظر الميزات أبدًا';

  @override
  String get appCheckDisclosure =>
      'عند تسجيل الدخول بملف شخصي غير مخصص للأطفال وإيقاف وضع التصفح المتخفي، يطلب Hutatsu من Google Firebase App Check التحقق من أن الطلبات تأتي من نسخة أصلية غير معدّلة من التطبيق (Play Integrity على Android وApp Attest/DeviceCheck على iOS). هذا وضع مراقبة فقط: لا يُحظر أي شيء، وإذا فشل التحقق يستمر التطبيق في العمل كالمعتاد. لا تُرسل العناوين أو عمليات البحث أو معرّفات الحساب أو الملف الشخصي. لا يبدأه الضيوف أو ملفات الأطفال أو وضع التصفح المتخفي أبدًا؛ وإذا انتقلت إلى أحدها بعد بدئه، يتوقف Hutatsu عن طلب رموز جديدة حتى تعود أو تعيد تشغيل التطبيق. على Apple TV غير متاح ويبقى متوقفًا.';

  @override
  String get performanceTitle => 'مراقبة الأداء';

  @override
  String get performanceBody =>
      'آثار توقيت ثابتة لبدء التشغيل وعرض الشاشة؛ نفس مفتاح Analytics، ومغلقة للضيوف وKids والتصفح الخفي';

  @override
  String get performanceDisclosure =>
      'عند تسجيل الدخول بملف غير Kids وإيقاف التصفح الخفي وتشغيل مفتاح Analytics أعلاه، يرسل Hutatsu إلى Google Firebase Performance Monitoring آثار توقيت بأسماء ثابتة فقط (بدء تشغيل التطبيق وعرض الشاشة) بالإضافة إلى بيانات أداء التطبيق والجهاز التلقائية من Firebase. المراقبة التلقائية لطلبات الشبكة معطلة، ولا تُرسل العناوين أو عمليات البحث أو عناوين URL أو معرفات الحساب أو الملف الشخصي أو السمات المخصصة. الضيوف وملفات Kids والتصفح الخفي وإيقاف مفتاح Analytics تبقيها مغلقة دائمًا؛ والتبديل إلى أي منها يوقف الجمع ويتجاهل أي أثر قيد التقدم، لكن البيانات المرسلة بالفعل إلى Google لا يمكن استرجاعها من التطبيق. على Apple TV غير متاحة وتبقى مغلقة.';

  @override
  String get sourceTransparencyTitle => 'المصادر والجودة';

  @override
  String get sourceTransparencyBody =>
      'ما يبلغه كل مصدر عن هذه الحلقة. غير معروف يعني لم يتم التحقق بعد، وليس أنه مفقود.';

  @override
  String get checkSources => 'فحص المصادر';

  @override
  String get checkingSources => 'جارٍ فحص المصادر…';

  @override
  String get sourceAvailable => 'متاح';

  @override
  String get sourceUnavailable => 'غير متاح';

  @override
  String get sourceHealthUnknown => 'لم يتم الفحص بعد';

  @override
  String get sourceResponding => 'يستجيب';

  @override
  String get sourceRespondingSlowly => 'يستجيب ببطء';

  @override
  String get sourceSkipped => 'تم التخطي حالياً';

  @override
  String get sourceRateLimited => 'تم تقييد المعدل — حاول لاحقاً';

  @override
  String get sourceQualityUnknown => 'الجودة غير معروفة';

  @override
  String sourceQualityList(String qualities) {
    return 'الجودة: $qualities';
  }

  @override
  String get sourceSubtitlesUnknown => 'الترجمات غير معروفة';

  @override
  String get sourceSubtitlesNone => 'لم يتم الإبلاغ عن ترجمات';

  @override
  String sourceSubtitlesList(String languages) {
    return 'الترجمات: $languages';
  }

  @override
  String get lastSuccessfulSource => 'آخر مصدر ناجح';

  @override
  String lastSuccessfulSourceValue(String name, String time) {
    return '$name · $time';
  }

  @override
  String lastSuccessfulSourceQuality(String name, String quality, String time) {
    return '$name · $quality · $time';
  }

  @override
  String get sourceTransparencyEmpty => 'لا توجد مصادر لعرضها بعد';

  @override
  String sourceTransparencyRetryAt(String time) {
    return 'حاول مرة أخرى بعد $time';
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
    return 'تم الفحص $time';
  }

  @override
  String get detailHandoffOffer => 'تابع من حيث توقفت على جهازك الآخر';

  @override
  String get detailHandoffFromTv => 'من التلفاز';

  @override
  String get detailHandoffFromPhone => 'من الهاتف';

  @override
  String get detailHandoffOpen => 'فتح';

  @override
  String get detailHandoffConflict =>
      'حفظ الجهازان موضعين مختلفين. أيهما تريد؟';

  @override
  String get detailHandoffKeepMine => 'استخدم هذا الجهاز';

  @override
  String get detailHandoffKeepOther => 'استخدم الجهاز الآخر';

  @override
  String get webtoonPageGap => 'فجوة صفحات الويبتون';

  @override
  String get findInChapter => 'البحث في الفصل';

  @override
  String get findInChapterHint => 'ابحث في هذا الفصل…';

  @override
  String get findInChapterNoResults => 'لا نتائج في هذا الفصل';

  @override
  String findInChapterResults(int count) {
    return '$count نتيجة';
  }

  @override
  String get plugins => 'الإضافات';

  @override
  String get pluginsSubtitle => 'ثبّت الإضافات وأدرها لهذا الملف';

  @override
  String get pluginNotRunningYet =>
      'الإضافات المثبتة لا تعمل بعد. سيأتي التشغيل في تحديث لاحق؛ التثبيت يسجّل الإضافة ويتحقق منها فقط.';

  @override
  String get pluginInstalledEmpty => 'لا توجد إضافات مثبتة بعد.';

  @override
  String get pluginOfficialRepo => 'مستودع Hutatsu الرسمي';

  @override
  String get pluginOfficialRepoSubtitle => 'إضافات منشورة من Hutatsu';

  @override
  String get pluginAddFromIndex => 'إضافة من فهرس';

  @override
  String get pluginSideload => 'تثبيت يدوي';

  @override
  String get pluginIndexUrlLabel => 'رابط الفهرس (https)';

  @override
  String get pluginFetchIndex => 'جلب الفهرس';

  @override
  String get pluginChooseFromIndex => 'اختر إضافة';

  @override
  String get pluginManifestPasteLabel => 'الصق بيان الإضافة (JSON)';

  @override
  String get pluginExpectedHashLabel => 'بصمة SHA-256 المتوقعة';

  @override
  String get pluginSideloadWarning =>
      'التثبيت اليدوي يأتي من خارج أي فهرس. تابع فقط إذا كنت تثق بالمصدر وكانت البصمة مطابقة لما أعطاك الناشر.';

  @override
  String get pluginSideloadAck => 'أفهم مخاطر التثبيت اليدوي';

  @override
  String get pluginConsentTitle => 'أذونات الإضافة';

  @override
  String get pluginConsentBody =>
      'تطلب هذه الإضافة الأذونات التالية. الأذونات الحساسة تحتاج موافقتك الصريحة، واحدًا تلو الآخر.';

  @override
  String get pluginSensitive => 'حساس';

  @override
  String get pluginUpdateConsentAck =>
      'أفهم أن هذا التحديث يغيّر الإضافة وأذوناتها، وستتوقف عن كل الملفات.';

  @override
  String get pluginEnableForProfile => 'مفعّلة لهذا الملف';

  @override
  String get pluginDisabled => 'متوقفة';

  @override
  String get pluginUninstallTitle => 'إلغاء تثبيت الإضافة؟';

  @override
  String get pluginUninstallBody =>
      'ستتم إزالة الإضافة وملفها الموثّق ومفاتيحها لكل ملف.';

  @override
  String get pluginProvenanceOfficial => 'فهرس رسمي';

  @override
  String get pluginProvenanceCommunity => 'فهرس مجتمعي';

  @override
  String get pluginProvenanceSideload => 'تثبيت يدوي';

  @override
  String get pluginKindExtension => 'امتداد';

  @override
  String get pluginKindPlayer => 'مشغّل';

  @override
  String get pluginKindReader => 'قارئ';

  @override
  String get pluginKindMetadata => 'بيانات وصفية';

  @override
  String get pluginKindSync => 'مزامنة';

  @override
  String get pluginCapCatalogProvide => 'تقديم كتالوج';

  @override
  String get pluginCapSearchProvide => 'تقديم بحث';

  @override
  String get pluginCapMediaResolve => 'حل روابط الوسائط';

  @override
  String get pluginCapPlaybackProvide => 'تقديم تشغيل';

  @override
  String get pluginCapSubtitleProvide => 'تقديم ترجمة';

  @override
  String get pluginCapChapterProvide => 'تقديم فصول';

  @override
  String get pluginCapPageProvide => 'تقديم صفحات';

  @override
  String get pluginCapTtsProvide => 'توفير تحويل النص إلى كلام';

  @override
  String get pluginCapDictionaryProvide => 'توفير قاموس';

  @override
  String get pluginCapReadingModeProvide => 'توفير أوضاع القراءة';

  @override
  String get pluginCapMetadataProvide => 'تقديم بيانات وصفية';

  @override
  String get pluginCapSyncRead => 'قراءة بيانات المزامنة';

  @override
  String get pluginCapSyncWrite => 'كتابة بيانات المزامنة';

  @override
  String get pluginCapTrackerSyncProvide => 'المزامنة مع المتتبعات';

  @override
  String get pluginCapBackupProvide => 'توفير النسخ الاحتياطي';

  @override
  String get pluginCapNetworkFetch => 'جلب بيانات من الشبكة';

  @override
  String get pluginCapOwnStorage => 'استخدام تخزينه الخاص';

  @override
  String get pluginCapDownloadWrite => 'كتابة تنزيلات';

  @override
  String get pluginCapNotificationShow => 'عرض إشعارات';

  @override
  String get pluginKidsBlocked => 'الإضافات غير متاحة لملفات الأطفال.';

  @override
  String get pluginIncognitoBlocked =>
      'لا يمكن تثبيت الإضافات أو تفعيلها في وضع التخفي.';

  @override
  String get pluginIdentityBlocked =>
      'لم يتم تحميل ملفك بعد، لذا الإضافات غير متاحة.';

  @override
  String get pluginAdultToggleNeeded =>
      'هذه الإضافة للبالغين. فعّل مفاتيح 18+ في الخصوصية أولًا.';

  @override
  String get pluginHashMismatch =>
      'الملف المنزّل لا يطابق بصمة SHA-256، لذا لم يتم تثبيت شيء.';

  @override
  String get pluginFetchFailed => 'تعذر الوصول إلى مصدر الإضافة. لم يتغير شيء.';

  @override
  String get pluginIndexInvalid =>
      'ذلك الفهرس ليس فهرس إضافات صالحًا. لم يتم تثبيت شيء.';

  @override
  String get pluginManifestInvalid => 'ذلك البيان غير صالح. لم يتم تثبيت شيء.';

  @override
  String get pluginAlreadyInstalled => 'هذه الإضافة مثبتة بالفعل.';

  @override
  String get pluginNotInstalled => 'هذه الإضافة غير مثبتة.';

  @override
  String get pluginTooMany =>
      'هناك إضافات مثبتة كثيرة جدًا. ألغِ تثبيت واحدة أولًا.';

  @override
  String get pluginInstalledBadge => 'مثبتة';

  @override
  String get pluginUpdateBadge => 'تحديث متاح';

  @override
  String get pluginDetailManifestHash => 'SHA-256 البيان';

  @override
  String get pluginDetailArtifactHash => 'SHA-256 الملف';

  @override
  String get pluginDetailEntryHash => 'SHA-256 المدخل (مثبّت)';

  @override
  String get pluginDetailIndexSource => 'مصدر الفهرس';

  @override
  String get pluginDetailAuthor => 'المؤلف';

  @override
  String get pluginUnknownAuthor => 'غير معروف';

  @override
  String get pluginNsfwBadge => '18+';

  @override
  String get pluginStoreCorrupt =>
      'بعض سجلات الإضافات المحفوظة تالفة. التثبيت والتحديث والتفعيل متوقفة مؤقتًا، لكن التعطيل وإلغاء التثبيت ما زالا يعملان.';

  @override
  String get pluginNoChange => 'هذه الإضافة محدّثة بالفعل.';

  @override
  String get pluginConsentNeeded => 'وافق على كل إذن حساس للمتابعة.';

  @override
  String get pluginGateRejected =>
      'رفضت فحوصات الأمان هذه الإضافة. لم يتغير شيء.';

  @override
  String get pluginVersionTooOld =>
      'تحتاج هذه الإضافة إلى إصدار أحدث من Hutatsu.';

  @override
  String get pluginUrlRejected => 'ذلك العنوان ليس عنوان https عامًا مسموحًا.';

  @override
  String get pluginSideloadHashNeeded =>
      'التثبيت اليدوي يحتاج بصمة SHA-256 الدقيقة من الناشر.';

  @override
  String get pluginWorking => 'جارٍ العمل…';

  @override
  String get pluginDetailVersion => 'الإصدار';

  @override
  String get pluginDetailKind => 'النوع';

  @override
  String get pluginDetailSource => 'المصدر';

  @override
  String get pluginDisableAction => 'إيقاف';

  @override
  String get pluginDetailArtifactHost => 'مضيف ملف الإضافة';

  @override
  String get pluginDetailEntryHost => 'مضيف نقطة الدخول';

  @override
  String get pluginDetailHomepage => 'الصفحة الرئيسية';

  @override
  String get pluginDetailArtifactPath => 'مسار الحزمة';

  @override
  String get pluginDetailEntryPath => 'مسار الإدخال';

  @override
  String get trailer => 'المقطع الدعائي';

  @override
  String get gallery => 'المعرض';

  @override
  String get posterArtwork => 'صورة الملصق';

  @override
  String get backdropArtwork => 'صورة الخلفية';

  @override
  String get personalNotesTitle => 'ملاحظاتك وتقييمك';

  @override
  String get personalLocalOnly =>
      'على هذا الجهاز فقط، ولهذا الملف الشخصي فقط. لا تتم مزامنته أو إرساله إلى أي مكان أبدًا.';

  @override
  String get personalRating => 'تقييمك';

  @override
  String get personalNotRated => 'لم يتم التقييم بعد';

  @override
  String get personalNote => 'ملاحظة';

  @override
  String get personalNoteEmpty =>
      'لا توجد ملاحظة بعد. أضف ما تريد تذكره عن هذا العنوان.';

  @override
  String get personalTags => 'وسومك';

  @override
  String get personalTagsHint => 'مفصولة بفواصل، مثل: مفضل، إعادة مشاهدة';

  @override
  String get personalEpisodeNotes => 'ملاحظات الحلقات';

  @override
  String get personalChapterNotes => 'ملاحظات الفصول';

  @override
  String get personalEdit => 'تعديل الملاحظات والتقييم';

  @override
  String get personalDeleteConfirm =>
      'حذف تقييمك وملاحظاتك ووسومك لهذا العنوان؟ سيؤدي هذا إلى إزالتها من هذا الملف الشخصي على هذا الجهاز فقط.';

  @override
  String get statsPersonalTitle =>
      'تقييماتك وملاحظاتك (كل الوقت، هذا الملف الشخصي)';

  @override
  String statsPersonalRated(int count) {
    return 'العناوين التي قيّمتها: $count';
  }

  @override
  String statsPersonalAverage(String value) {
    return 'متوسط تقييمك: $value / 10';
  }

  @override
  String statsPersonalNotes(int count) {
    return 'الملاحظات التي كتبتها: $count';
  }

  @override
  String get detailWatched => 'تمت المشاهدة';

  @override
  String get detailNotWatched => 'لم تتم المشاهدة';

  @override
  String get detailRead => 'تمت القراءة';

  @override
  String get detailNotRead => 'لم تتم القراءة';

  @override
  String get detailMute => 'كتم الصوت';

  @override
  String get detailUnmute => 'إلغاء كتم الصوت';

  @override
  String get detailPlayTrailer => 'تشغيل المقطع الدعائي';

  @override
  String get detailPauseTrailer => 'إيقاف المقطع الدعائي مؤقتًا';

  @override
  String get detailTrailerFullscreen => 'فتح المقطع الدعائي بملء الشاشة';

  @override
  String detailRating(String value) {
    return 'التقييم $value';
  }

  @override
  String get detailRatingUnknown => 'التقييم غير معروف';

  @override
  String get detailYearUnknown => 'السنة غير معروفة';

  @override
  String get detailGenreUnknown => 'النوع غير معروف';

  @override
  String detailRatingValue(String value) {
    return 'التقييم $value';
  }

  @override
  String detailYearValue(String value) {
    return 'السنة $value';
  }

  @override
  String detailGenresValue(String value) {
    return 'الأنواع $value';
  }

  @override
  String get detailKidsBlockedTitle => 'غير متاح لملفات Kids';

  @override
  String get detailKidsBlockedBody =>
      'هذا العنوان مخصص للبالغين، لذا يبقى مخفيًا في ملف Kids.';

  @override
  String get unwatchedOnly => 'غير المشاهدة فقط';

  @override
  String get unreadOnly => 'غير المقروءة فقط';

  @override
  String get sortAscending => 'ترتيب تصاعدي';

  @override
  String get sortDescending => 'ترتيب تنازلي';

  @override
  String get previousSeason => 'الموسم السابق';

  @override
  String get nextSeason => 'الموسم التالي';

  @override
  String get markAllWatched => 'تعليم الكل كمشاهَد';

  @override
  String get markAllRead => 'تعليم الكل كمقروء';

  @override
  String markAllWatchedQuestion(int count) {
    return 'تعليم $count حلقة كمشاهدة؟';
  }

  @override
  String markAllReadQuestion(int count) {
    return 'تعليم $count فصل كمقروء؟';
  }

  @override
  String bulkMarkSeasonWarning(int season) {
    return 'يعلّم هذا كل حلقة متاحة في الموسم $season لم تُشاهد بعد. يمكنك التراجع من القائمة بعد ذلك، لكن تقدّم المتعقّب، إن تمت مزامنته، لن يُتراجع عنه.';
  }

  @override
  String get bulkMarkListWarning =>
      'يعلّم هذا كل عنصر متاح في هذه القائمة لم يُنهَ بعد. يمكنك التراجع من القائمة بعد ذلك، لكن تقدّم المتعقّب، إن تمت مزامنته، لن يُتراجع عنه.';

  @override
  String get undoBulkMark => 'التراجع عن التعليم الجماعي';

  @override
  String get bulkMarkUndone => 'تم التراجع عن التعليم الجماعي';

  @override
  String get undoBulkMarkUnavailable => 'التراجع لم يعد متاحًا لذلك التعليم';

  @override
  String get allEpisodesWatched => 'تمت مشاهدة كل الحلقات';

  @override
  String get allChaptersRead => 'تمت قراءة كل الفصول';

  @override
  String get remoteConfigTitle => 'التكوين عن بُعد';

  @override
  String get remoteConfigDisclosure =>
      'يمكن لـ Hutatsu تنزيل أعلام ميزات ومفاتيح إيقاف غير شخصية (مثل مفتاح الصيانة) من Firebase Remote Config. لا تُرسل أي بيانات حساب أو ملف شخصي أو عنوان أو بحث، ولا شيء يستهدفك شخصيًا. يحدث التنزيل فقط لملف بالغ مسجّل الدخول مع إيقاف وضع التخفي؛ الضيف والأطفال والتخفي لا ينزّلون أبدًا. يتلقى Firebase تثبيت التطبيق وتفاصيل الجهاز الأساسية اللازمة لتقديم التكوين. أوقف هذا لإيقاف التنزيلات على هذا الجهاز — سيستخدم التطبيق قيمًا محلية آمنة. إعادة تشغيله تتطلب ملف بالغ مسجّل الدخول. يتحكم هذا المفتاح في Remote Config فقط، وليس تقارير الأعطال أو الإشعارات.';

  @override
  String get remoteConfigStatusActive => 'نشط — تم التحقق لهذا الملف';

  @override
  String get remoteConfigStatusClosed =>
      'متوقف الآن — القيم المحلية قيد الاستخدام';

  @override
  String get remoteConfigStatusFetching => 'جارٍ التحقق من التحديثات…';

  @override
  String get remoteConfigStatusFailed =>
      'تعذّر التنزيل — القيم المحلية قيد الاستخدام';

  @override
  String get remoteConfigStatusUnsupported => 'غير متاح على هذا الجهاز';

  @override
  String get crashReportsTitle => 'تقارير الأعطال';

  @override
  String get crashReportsDisclosure =>
      'إذا تعطّل Hutatsu أو واجه خطأً خطيرًا، يُرسل تقرير إلى Google Firebase Crashlytics يتضمن نوع الخطأ فقط وتتبّع المكدس وإصدار التطبيق وطراز الجهاز ونظام التشغيل وسياقًا ثابتًا مثل اسم الشاشة الحالية ووضع المحتوى. لا تُرسل العناوين أو عمليات البحث أو عناوين URL أو معرّفات الحساب أو الملف الشخصي. يحدث الإبلاغ فقط لملف شخصي بالغ مسجّل الدخول مع إيقاف وضع التخفي؛ الضيف والأطفال والتخفي لا يبلّغون أبدًا. أوقف هذا لإيقاف تقارير الأعطال على هذا الجهاز وحذف التقارير غير المرسلة؛ لا يمكن استرجاع التقارير المرسلة. إعادة التشغيل تحتاج ملفًا شخصيًا بالغًا مسجّل الدخول. هذا المفتاح يتحكم في تقارير الأعطال فقط.';

  @override
  String get crashReportsStatusActive => 'نشط — يبلّغ لهذا الملف الشخصي';

  @override
  String get crashReportsStatusClosed => 'متوقف الآن — لا يُبلَّغ عن شيء';

  @override
  String get crashReportsStatusFailed => 'تعذّر البدء — لا يُبلَّغ عن شيء';

  @override
  String get crashReportsStatusUnsupported => 'غير متاح على هذا الجهاز';

  @override
  String get pushNotificationsTitle => 'الإشعارات الفورية';

  @override
  String get pushNotificationsDisclosure =>
      'يمكن لـ Hutatsu تلقي إشعارات البث (الأخبار والتحديثات) عبر Firebase Cloud Messaging. يشترك هذا الجهاز في موضوع إعلانات عام؛ لا تُرسل أي بيانات حساب أو ملف شخصي أو عنوان أو بحث، ولا تُوجَّه الإشعارات إليك شخصيًا. يتلقى Firebase تثبيت التطبيق وتفاصيل الجهاز الأساسية اللازمة لتوصيل الإشعارات. لا يحدث الاشتراك إلا لملف شخصي بالغ مسجّل الدخول مع إيقاف وضع التخفي؛ فالضيف والأطفال ووضع التخفي لا يشتركون أبدًا، والتبديل إليهم يلغي اشتراك هذا الجهاز ويحذف رمز الإشعارات الخاص به. أوقف هذا لإيقاف إشعارات البث على هذا الجهاز. إعادة تشغيله تحتاج إلى ملف شخصي بالغ مسجّل الدخول. يتحكم هذا المفتاح في إشعارات البث فقط، لا تنبيهات الحلقات أو تقارير الأعطال أو Remote Config.';

  @override
  String get pushNotificationsStatusActive => 'نشط — مشترك لهذا الملف الشخصي';

  @override
  String get pushNotificationsStatusClosed => 'متوقف الآن — غير مشترك';

  @override
  String get pushNotificationsStatusPermissionDenied =>
      'محظور — إذن الإشعارات مرفوض في إعدادات النظام';

  @override
  String get pushNotificationsStatusFailed => 'تعذّر البدء — غير مشترك';

  @override
  String get pushNotificationsStatusUnsupported => 'غير متاح على هذا الجهاز';

  @override
  String get releaseScheduleTitle => 'جدول الإصدار';

  @override
  String get releaseScheduleUnknown => 'لا يوجد جدول إصدار مؤكد من المصدر بعد.';

  @override
  String releaseScheduleNext(int episode, String when) {
    return 'الحلقة $episode · $when';
  }

  @override
  String releaseScheduleIn(String countdown) {
    return 'خلال $countdown';
  }

  @override
  String get releaseScheduleReleased =>
      'صدر بالفعل — الجدول التالي غير معروف بعد.';

  @override
  String releaseScheduleSource(String source) {
    return 'المصدر: $source';
  }

  @override
  String get releaseScheduleStale => 'قد تكون بيانات هذا الجدول قديمة.';

  @override
  String get releaseScheduleFreshnessUnknown =>
      'مدى حداثة هذا الجدول غير معروف.';

  @override
  String get releaseScheduleNotify => 'أعلمني عند الإصدار';

  @override
  String get releaseScheduleNotifyOn =>
      'إشعار الإصدار مفعّل لهذا الملف الشخصي.';

  @override
  String get releaseScheduleNotifyOff => 'إشعار الإصدار متوقف.';

  @override
  String get releaseScheduleNotifyUnavailable =>
      'سجّل الدخول بملف غير مخصص للأطفال مع إيقاف وضع التخفي لتلقي إشعارات الإصدار.';

  @override
  String get releaseScheduleGenericTitle => 'صدرت حلقة مشترك فيها';

  @override
  String releaseScheduleBody(int episode) {
    return 'الحلقة $episode صدرت الآن';
  }

  @override
  String becauseYouWatched(String title, String genres) {
    return 'لأنك شاهدت $title · $genres';
  }

  @override
  String becauseYouRead(String title, String genres) {
    return 'لأنك قرأت $title · $genres';
  }

  @override
  String get statsBusiestDay => 'اليوم الأكثر نشاطًا';

  @override
  String get statsFavoriteWeekday => 'اليوم المفضل في الأسبوع';

  @override
  String get statsAveragePerActiveDay => 'المتوسط لكل يوم نشط';

  @override
  String statsActiveDays(int count) {
    return 'الأيام النشطة: $count';
  }

  @override
  String get statsPrevPeriodTitle => 'مقارنة بالجزء نفسه من الفترة السابقة';

  @override
  String statsPrevDeltaPercent(String percent) {
    return '$percent% إجمالي الوقت المحسوب (المسجل + المقدر) حتى الآن، مقابل الجزء نفسه من الفترة السابقة';
  }

  @override
  String get statsPrevNoComparison =>
      'لا يوجد وقت محسوب في الجزء نفسه من الفترة السابقة للمقارنة بعد.';

  @override
  String statsPrevRecorded(String duration) {
    return 'الجزء نفسه من الفترة السابقة، الوقت المسجل: $duration';
  }

  @override
  String statsPrevEstimated(String duration) {
    return 'الجزء نفسه من الفترة السابقة، الوقت المقدر: $duration';
  }

  @override
  String statsPrevEpisodes(int count) {
    return 'الجزء نفسه من الفترة السابقة، الحلقات المنتهية: $count';
  }

  @override
  String statsPrevChapters(int count) {
    return 'الجزء نفسه من الفترة السابقة، الفصول المنتهية: $count';
  }

  @override
  String get statsMonthlyTrend => 'آخر 6 أشهر (الشهر الحالي حتى الآن)';

  @override
  String statsTrendMonthLabel(String month, String recorded, String estimated) {
    return '$month: مسجل $recorded، مقدر $estimated';
  }

  @override
  String get statsTopGenres => 'الأنواع الأبرز';

  @override
  String get statsTopTitles => 'العناوين الأبرز';

  @override
  String get statsKidsGateNote =>
      'ملف Kids: تُحسب فقط العناوين التي تم التحقق من أنها ليست للبالغين. تُستبعد عناوين البالغين وغير الموثقة، ويُخفى سجل الجهاز، والمشاركة متوقفة.';

  @override
  String statsKidsExcluded(int count) {
    return 'تم استبعاد $count من السجلات البالغة أو غير المؤكدة في هذه الفترة.';
  }

  @override
  String get statsIncognitoNote =>
      'وضع التصفح المتخفي مفعّل: هذه الأرقام من قبل وضع التصفح المتخفي، ولا يُسجل شيء جديد، والمشاركة متوقفة.';

  @override
  String get echoSleepEndOfTrack => 'نهاية المقطع';

  @override
  String get echoEq => 'المعادل';

  @override
  String get echoEqFlat => 'مسطح';

  @override
  String get echoEqBass => 'جهير';

  @override
  String get echoEqVocal => 'صوتي';

  @override
  String get echoEqBright => 'مشرق';

  @override
  String get echoEqPodcast => 'بودكاست';

  @override
  String get echoEqNight => 'ليلي';

  @override
  String get echoCrossfade => 'التلاشي المتقاطع';

  @override
  String echoCrossfadeSeconds(int count) {
    return '$count ث';
  }

  @override
  String get echoGapless => 'بدون فجوات';

  @override
  String get echoReplayGain => 'توازن مستوى الصوت';

  @override
  String get echoLoudnessIntegrated => 'جهارة الصوت المتكاملة';

  @override
  String get echoLoudnessTruePeak => 'الذروة الحقيقية';

  @override
  String get echoLoudnessRange => 'نطاق جهارة الصوت';

  @override
  String echoSleepRemaining(String time) {
    return 'النوم بعد $time';
  }

  @override
  String get ratingUpper => 'التقييم';

  @override
  String get sortHighestRated => 'الأعلى تقييمًا';

  @override
  String get searchRatingUnknownNote => 'بعض النتائج ليس لها تقييم';

  @override
  String get profileEditProfile => 'تعديل الملف الشخصي';

  @override
  String get profileKidsProfile => 'ملف الأطفال';

  @override
  String get profileAddBio => 'أضف نبذة';

  @override
  String get profileInProgress => 'قيد التقدم';

  @override
  String get profileRemote => 'الريموت';

  @override
  String get profileRemoteHint => 'تحكّم في تلفازك بهذا الهاتف';

  @override
  String profileSwitchProfile(String name) {
    return 'تبديل الملف الشخصي: $name';
  }

  @override
  String profileAvatarSemantics(String name) {
    return 'الصورة الرمزية لـ $name';
  }

  @override
  String get profileMyListHint => 'افتح قائمتك المحفوظة';

  @override
  String get profileHistoryHint => 'افتح سجل المشاهدة والقراءة';

  @override
  String get profileChooseAvatar => 'اختر صورة رمزية';

  @override
  String get profileChangeAvatar => 'تغيير الصورة الرمزية';

  @override
  String get profileRemoveAvatar => 'إزالة الصورة الرمزية';

  @override
  String get profileAvatarLabel => 'الصورة الرمزية للملف الشخصي';

  @override
  String get profilePhotoFromGallery => 'صورة من المعرض';

  @override
  String get profilePhotoFromGallerySubtitle => 'اختر صورة على هذا الجهاز';

  @override
  String get profileAnimatedGifFile => 'ملف GIF متحرك';

  @override
  String get profileAnimatedGifFileSubtitle => 'اختر ملف GIF على هذا الجهاز';

  @override
  String get profileSearchGifs => 'البحث عن ملفات GIF';

  @override
  String get profileSearchGifsSubtitle =>
      'ابحث عن صورة رمزية متحركة عبر الإنترنت';

  @override
  String get profileAddProfile => 'إضافة ملف شخصي';

  @override
  String get profileNewProfile => 'ملف شخصي جديد';

  @override
  String get profileUploading => 'جارٍ الرفع…';

  @override
  String get profileBio => 'النبذة';

  @override
  String get profileBioHint => 'أضف نبذة قصيرة';

  @override
  String get profileBioTooLong => 'النبذة طويلة جدًا';

  @override
  String get profileCover => 'غلاف الملف الشخصي';

  @override
  String get profileCoverSubtitle => 'صورة اختيارية لملفك الشخصي';

  @override
  String get profileAddCover => 'إضافة غلاف';

  @override
  String get profileChangeCover => 'تغيير الغلاف';

  @override
  String get profileRemoveCover => 'إزالة الغلاف';

  @override
  String get profileKidsSubtitle => 'إخفاء عناوين الكتالوج المصنفة للبالغين';

  @override
  String get profileUsePrimarySources => 'استخدام المصادر الرئيسية';

  @override
  String get profileUsePrimarySourcesOnSubtitle =>
      'يشارك مصادر الملف الشخصي الرئيسي. وحده يمكنه إضافتها أو إزالتها.';

  @override
  String get profileUsePrimarySourcesOffSubtitle =>
      'يحتفظ هذا الملف الشخصي بقائمة مصادره الخاصة، وتبدأ فارغة.';

  @override
  String get profileKidsDisclaimer =>
      'تخفي ملفات الأطفال عناوين الكتالوج المصنفة للبالغين فقط عندما تتوفر التصنيفات. هذا ليس قفلًا أبويًا.';

  @override
  String get profileDeleteProfile => 'حذف الملف الشخصي';

  @override
  String get profileLockRequiredSubtitle =>
      'يلزم رمز PIN لفتح هذا الملف الشخصي';

  @override
  String get profileCouldNotUpdateAccountName => 'تعذّر تحديث اسم الحساب';

  @override
  String get profileCouldNotUpdateProfileName => 'تعذّر تحديث اسم الملف الشخصي';

  @override
  String get profileCouldNotRestoreAccountName =>
      'تعذّر استعادة اسم الحساب؛ تحقق من اتصالك';

  @override
  String get profileSavedOnDeviceSyncRetry =>
      'تم الحفظ على هذا الجهاز؛ ستعيد المزامنة السحابية المحاولة.';

  @override
  String get profileGifTooLarge =>
      'ملف GIF هذا كبير جدًا لتحسينه بأمان. جرّب ملفًا أصغر.';

  @override
  String get profileGifProcessFailed =>
      'تعذّرت معالجة ملف GIF هذا أو رفعه. جرّب ملفًا أصغر أو تحقق من اتصالك.';

  @override
  String get profileGifReadFailed => 'تعذّرت قراءة ملف GIF ذلك.';

  @override
  String get profilePhotoUploadFailed => 'تعذّر رفع الصورة';

  @override
  String get profileCoverSignIn => 'سجّل الدخول لرفع غلاف';

  @override
  String get profileCoverUploadFailed => 'تعذّر رفع الغلاف. جرّب صورة أخرى.';

  @override
  String get profileActionChangeAvatar => 'تغيير الصورة الرمزية للملف الشخصي';

  @override
  String get profileActionUploadAvatar => 'رفع صورة رمزية للملف الشخصي';

  @override
  String get profileActionUploadCover => 'رفع غلاف ملف شخصي';

  @override
  String get downloadStorageBudget => 'ميزانية التخزين';

  @override
  String get downloadBudgetNoLimit => 'بلا حد';

  @override
  String get downloadSkipsWatched => 'يتم تخطي الحلقات المشاهدة والمنزلة';

  @override
  String downloadBudgetTrimmed(int count) {
    return 'تم استبعاد $count بسبب الميزانية';
  }

  @override
  String get downloadBlockedKids =>
      'التنزيل الجماعي متوقف لملفات الأطفال لهذا العنوان';

  @override
  String get downloadBlockedAdult =>
      'فعّل عناوين البالغين في الإعدادات لتنزيل هذا العنوان جماعيًا';

  @override
  String downloadNextVolume(int volume, int count) {
    return 'المجلد $volume · $count فصل';
  }

  @override
  String get pluginKindDownload => 'تنزيل';

  @override
  String get pluginCapDownloadPolicyProvide => 'توفير سياسة التنزيل';

  @override
  String get pluginExecutorTitle => 'منفّذ الإضافة';

  @override
  String get pluginExecutorDeclarativeOnly =>
      'تصريحي فقط: تفسّر Hutatsu خطة موثّقة؛ لا يُشغَّل كود طرف ثالث أبدًا.';

  @override
  String get pluginExecutorStatusIdle => 'خامل';

  @override
  String get pluginExecutorStatusRunning => 'يعمل';

  @override
  String get pluginExecutorStatusSucceeded => 'نجح';

  @override
  String get pluginExecutorStatusFailed => 'فشل';

  @override
  String get pluginExecutorStatusBlocked => 'محظور';

  @override
  String get pluginExecutorLastOperation => 'آخر عملية';

  @override
  String get pluginExecutorOperationSearch => 'بحث';

  @override
  String get pluginExecutorOperationDetail => 'التفاصيل';

  @override
  String get pluginExecutorOperationEpisodes => 'الحلقات';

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
  String get pluginKindCast => 'بث';

  @override
  String get pluginCapCastProvide => 'توفير البث';

  @override
  String get suggestedRepoRateLimited => 'مقيد المعدل (429)';

  @override
  String get suggestedRepoBlocked => 'محظور';

  @override
  String get fineSpeed => 'سرعة دقيقة';

  @override
  String get audioEqualizer => 'المعادل';

  @override
  String get eqPresetFlat => 'مسطح';

  @override
  String get eqPresetBass => 'جهير';

  @override
  String get eqPresetVoice => 'صوت';

  @override
  String get eqPresetTreble => 'حاد';

  @override
  String get eqPresetNight => 'ليل';

  @override
  String get eqPresetAnime => 'أنمي';

  @override
  String get eqPresetCustom => 'مخصص';

  @override
  String get abRepeat => 'تكرار A–B';

  @override
  String get abRepeatOff => 'كرر جزءًا مختارًا من هذه الحلقة.';

  @override
  String get abRepeatStartSet => 'تم تعيين البداية';

  @override
  String get abRepeatSetStart => 'تعيين البداية (A)';

  @override
  String get abRepeatSetEnd => 'تعيين النهاية (B)';

  @override
  String get abRepeatClear => 'مسح التكرار';

  @override
  String abRepeatLoops(int count) {
    return '$count تكرار';
  }

  @override
  String get managedExtensions => 'الإضافات المُدارة';

  @override
  String get managedExtensionsDesc =>
      'إضافات Hutatsu الرسمية وإضافات المجتمع في كتالوج واحد.';

  @override
  String get managedExtensionsOfficial => 'رسمي';

  @override
  String get managedExtensionsCommunity => 'المجتمع';

  @override
  String get managedExtensionsSearch => 'بحث في الإضافات';

  @override
  String get managedExtensionsOfficialNote =>
      'تُدار الإضافات الرسمية لكل موقع تلقائيًا. لا تحتاج إلى إدخال أي شيء.';

  @override
  String get managedExtensionsCommunityNote =>
      'لا تُثبّت إضافات المجتمع تلقائيًا. اختر ما تريد تنزيله وتثبيته من هذا التطبيق.';

  @override
  String get managedExtensionsUnavailable =>
      'الإضافات غير متاحة لهذا الملف الشخصي أو الوضع.';

  @override
  String get managedExtensionsIndexUnavailable =>
      'فهرس الإضافات المُدارة غير متاح بعد. لم يُثبّت أي شيء تلقائيًا.';

  @override
  String get managedExtensionsNoMatches =>
      'لا توجد إضافات تطابق بحثك أو عامل التصفية.';

  @override
  String get managedExtensionsManagedAutomatically => 'تُدار تلقائيًا';

  @override
  String get managedExtensionsUnverified => 'غير موثّقة';

  @override
  String get managedExtensionsAdult => '18+';

  @override
  String get managedExtTitle => 'الامتدادات المُدارة';

  @override
  String managedExtHubCount(int count) {
    return '$count مصدر إضافة';
  }

  @override
  String get managedExtBlocked => 'الامتدادات غير متاحة لهذا الملف الشخصي.';

  @override
  String get managedExtOffline =>
      'غير متصل: يعرض آخر كتالوج معروف. التثبيتات الجديدة متوقفة.';

  @override
  String get managedExtNotPublished => 'فهرس الامتدادات المُدارة لم يُنشر بعد.';

  @override
  String get managedExtEmpty => 'لا توجد مصادر امتدادات هنا بعد.';

  @override
  String get managedExtOfficial => 'رسمي · مُدار تلقائيًا';

  @override
  String get managedExtUnverified => 'مجتمع · غير مُتحقق منه';

  @override
  String get managedExtOfficialFilter => 'رسمي';

  @override
  String get managedExtCommunityFilter => 'مجتمع';

  @override
  String get managedExtOfficialSection =>
      'رسمي لكل موقع — يُدار تلقائيًا، لا حاجة لإدخال أي شيء';

  @override
  String get managedExtCommunitySection =>
      'مجتمع — غير مُتحقق منه، ثبّته بنفسك فقط';

  @override
  String get managedExtAutoManaged => 'يُدار تلقائيًا';

  @override
  String get managedExtNotInstalled => 'غير مثبّت';

  @override
  String get managedExtEnabled => 'مفعّل';

  @override
  String get managedExtDisabled => 'معطّل';

  @override
  String get managedExtInstalling => 'جارٍ التثبيت…';

  @override
  String get managedExtFailed => 'فشل التثبيت';

  @override
  String get managedExtHealthUnknown => 'الحالة غير معروفة';

  @override
  String get managedExtHealthHealthy => 'سليم';

  @override
  String get managedExtHealthDegraded => 'متدهور';

  @override
  String get managedExtHealthDown => 'متوقف';

  @override
  String get managedExtHealthBlocked => 'محظور';

  @override
  String get managedExtSelectInstall =>
      'اضغط موافق للتثبيت بنفسك (غير مُتحقق منه)';

  @override
  String get managedExtSelectUpdate => 'اضغط موافق للتحديث بنفسك';

  @override
  String get managedExtSelectRetry => 'اضغط موافق لإعادة المحاولة';

  @override
  String get managedExtSelectEnable => 'اضغط موافق للتفعيل';

  @override
  String get managedExtSelectDisable => 'اضغط موافق للتعطيل';

  @override
  String get managedExtInconsistent => 'مصدر غير متسق — الإجراءات معطلة';

  @override
  String get managedExtDetailTitle => 'تفاصيل الإضافة';

  @override
  String get managedExtDetailSelect => 'اضغط موافق للتفاصيل والأذونات';

  @override
  String get managedExtTrust => 'الثقة';

  @override
  String get managedExtSourceId => 'معرّف المصدر';

  @override
  String get managedExtSiteId => 'معرّف الموقع';

  @override
  String get managedExtIndexHost => 'مضيف الفهرس';

  @override
  String get managedExtIndexUrl => 'رابط الفهرس';

  @override
  String get managedExtAdultContent => 'محتوى للبالغين (18+)';

  @override
  String get managedExtAutoUpdate => 'التحديثات التلقائية';

  @override
  String get managedExtManualOnly => 'التثبيت اليدوي فقط';

  @override
  String get managedExtRefreshHours => 'فترة التحديث (ساعات)';

  @override
  String get managedExtPermissions => 'الأذونات';

  @override
  String get managedExtPermissionsUnknown =>
      'الأذونات غير معروفة — لم يُعلن ما يمكن لهذه الإضافة الوصول إليه. التثبيت محظور حتى تُعرف.';

  @override
  String get managedExtPermissionsNone => 'لا توجد أذونات معلنة.';

  @override
  String get managedExtPermissionSensitive => 'حساس';

  @override
  String get managedExtSensitiveWarning =>
      'تحذير: تطلب هذه الإضافة أذونات حساسة، موضحة أدناه. تحتاج إلى موافقتك الصريحة.';

  @override
  String get managedExtCommunityWarning =>
      'إضافة مجتمع — غير موثقة. لم يراجعها Hutatsu. ثبّتها فقط إذا كنت تثق بمصدرها.';

  @override
  String get managedExtOfficialNote =>
      'إضافة رسمية لكل موقع — موثقة من Hutatsu وتُدار تلقائيًا. لا حاجة لإدخال أي شيء.';

  @override
  String get managedExtActionInstall => 'ثبّتها بنفسك (غير موثقة)';

  @override
  String get managedExtActionUpdate => 'حدّثها بنفسك';

  @override
  String get managedExtActionRetry => 'إعادة محاولة التثبيت';

  @override
  String get managedExtActionEnable => 'تفعيل';

  @override
  String get managedExtActionDisable => 'تعطيل';

  @override
  String get managedExtPermCatalogProvide => 'توفير الكتالوج';

  @override
  String get managedExtPermSearchProvide => 'توفير البحث';

  @override
  String get managedExtPermMediaResolve => 'حل روابط الوسائط';

  @override
  String get managedExtPermPlaybackProvide => 'توفير التشغيل';

  @override
  String get managedExtPermSubtitleProvide => 'توفير الترجمة';

  @override
  String get managedExtPermChapterProvide => 'توفير الفصول';

  @override
  String get managedExtPermPageProvide => 'توفير الصفحات';

  @override
  String get managedExtPermTtsProvide =>
      'تحويل النص إلى كلام (يقرأ نصك الحالي)';

  @override
  String get managedExtPermDictionaryProvide =>
      'بحث القاموس (يرى الكلمات التي تبحث عنها)';

  @override
  String get managedExtPermReadingModeProvide => 'أوضاع القراءة (يرى ما تقرأه)';

  @override
  String get managedExtPermMetadataProvide => 'توفير البيانات الوصفية';

  @override
  String get managedExtPermSyncRead => 'قراءة بيانات المزامنة الخاصة بك';

  @override
  String get managedExtPermSyncWrite => 'كتابة بيانات المزامنة الخاصة بك';

  @override
  String get managedExtPermTrackerSyncProvide =>
      'المزامنة مع المتتبعات (حالة المشاهدة/القراءة)';

  @override
  String get managedExtPermBackupProvide =>
      'الوصول إلى النسخ الاحتياطي (بيانات مشفرة)';

  @override
  String get managedExtPermNetworkFetch => 'الوصول إلى الشبكة';

  @override
  String get managedExtPermOwnStorage => 'التخزين الخاص';

  @override
  String get managedExtPermDownloadWrite => 'كتابة التنزيلات';

  @override
  String get managedExtPermDownloadPolicyProvide =>
      'Download policy (queue and budget, can only tighten)';

  @override
  String get managedExtPermNotificationPolicyProvide =>
      'Notification policy (triggers and quiet hours)';

  @override
  String get managedExtPermNotificationShow => 'إظهار الإشعارات';

  @override
  String get managedExtPermCastProvide =>
      'البث إلى الأجهزة (يرسل الوسائط والعنوان)';

  @override
  String get managedExtPermLockPolicyProvide =>
      'سياسة قفل الملف الشخصي (تشديد فقط)';

  @override
  String get pluginInstallBannerTitle => 'الإضافات المُدارة';

  @override
  String get pluginInstallBannerBody =>
      'يفسّر Hutatsu فقط الإدخالات التصريحية المتحقق من بصمتها. لا يتم تشغيل كود طرف ثالث أبدًا. تبقى الإضافات متوقفة حتى يتم تفعيلها لكل ملف شخصي، والتثبيت مغلق لملفات الأطفال والوضع الخفي.';

  @override
  String get detailSubtitleMatrixTitle => 'لغات الترجمة';

  @override
  String detailSubtitleMatrixKnown(int known, int total) {
    return 'تم فحص $known من $total حلقة';
  }

  @override
  String get detailSubtitleMatrixNote =>
      'تظهر اللغات بعد حل مصدر الحلقة أو تنزيلها. الحلقات غير المفحوصة غير معروفة، وليست بلا ترجمة.';

  @override
  String get detailSubtitleFavourite => 'لغة الترجمة المفضلة';

  @override
  String get detailSubtitleNoFavourite => 'بلا مفضلة';

  @override
  String detailSubtitleOnlyFavourite(String language) {
    return 'الحلقات المعروف أنها تحتوي على $language فقط';
  }

  @override
  String get detailSubtitleOnlyFavouriteGeneric => 'حلقات لغتي المفضلة فقط';

  @override
  String get detailSubtitleLanguageUnknown => 'لغة غير معروفة';

  @override
  String get detailSubtitleNoneKnown => 'لا يوجد مسار ترجمة في المصدر المفحوص';

  @override
  String detailSubtitleNoFavouriteEpisodes(String language) {
    return 'لا توجد حلقة مفحوصة معروفة بترجمة $language بعد';
  }

  @override
  String get managedExtIndexLive => 'الكتالوج محدّث من الفهرس الرئيسي.';

  @override
  String get managedExtIndexMirror =>
      'تعذّر الوصول إلى الفهرس الرئيسي — يعرض الكتالوج من المرآة الاحتياطية.';

  @override
  String get managedExtIndexCache =>
      'غير متصل — يعرض آخر كتالوج موثّق محفوظ على هذا الجهاز.';

  @override
  String get managedExtIndexBundled =>
      'غير متصل — يعرض الكتالوج المدمج مع التطبيق.';

  @override
  String get managedExtIndexAllFailed =>
      'تعذّر تحميل كتالوج الإضافات من أي مصدر.';

  @override
  String get managedExtIndexLoading => 'جارٍ تحميل كتالوج الإضافات…';

  @override
  String managedExtIndexAgeHours(int hours) {
    return 'بيانات الكتالوج عمرها $hours ساعة.';
  }

  @override
  String managedExtIndexAgeDays(int days) {
    return 'بيانات الكتالوج عمرها $days يوم.';
  }

  @override
  String get managedExtIndexStale => 'قد يكون هذا الكتالوج قديمًا.';

  @override
  String get managedExtRetryIndex => 'إعادة محاولة تحميل الكتالوج';

  @override
  String managedExtRetryInMinutes(int minutes) {
    return 'المحاولة التالية بعد نحو $minutes دقيقة.';
  }

  @override
  String managedExtRetryInHours(int hours) {
    return 'المحاولة التالية بعد نحو $hours ساعة.';
  }

  @override
  String get managedExtRetryAutomatic => 'سيعيد Hutatsu المحاولة تلقائيًا.';

  @override
  String managedExtQuarantinedCount(int count) {
    return '$count إدخال في الحجر ومخفي حتى يتم التحقق منه.';
  }

  @override
  String get managedExtFailureNetwork => 'تعذّر الوصول إلى الفهرس.';

  @override
  String get managedExtFailureInvalid => 'فشل الفهرس في التحقق وتم رفضه.';

  @override
  String get managedExtFailureRollback => 'تم تقديم فهرس أقدم وتم رفضه.';

  @override
  String get managedExtFailureStaleCache =>
      'الكتالوج المحفوظ قديم جدًا أو تالف.';

  @override
  String get managedExtFailureNoSource => 'لا يتوفر مصدر للكتالوج.';

  @override
  String get managedExtPhoneSearchHint => 'ابحث في مصادر الإضافات';

  @override
  String get managedExtConfirmInstallTitle => 'تثبيت إضافة غير موثقة؟';

  @override
  String get backupIncognitoClosed =>
      'أوقف وضع التصفح الخفي لتصدير نسخة احتياطية أو استعادتها.';

  @override
  String get backupProfileStillLoading =>
      'ما زال ملفك الشخصي يُحمَّل. حاول مرة أخرى بعد لحظة.';

  @override
  String get backupWrongPasswordOrChanged =>
      'كلمة المرور خاطئة، أو تم تغيير ملف النسخة الاحتياطية. لم يتم استعادة أي شيء.';

  @override
  String get backupFingerprintMismatchNothingRestored =>
      'البصمة غير متطابقة. لم يتم استعادة أي شيء.';

  @override
  String get backupContainsCredentialFieldsRefused =>
      'تحتوي النسخة الاحتياطية على حقول بيانات اعتماد وتم رفضها.';

  @override
  String get backupEncryptedCouldNotBeUsed =>
      'تعذّر استخدام تلك النسخة الاحتياطية المشفرة. لم يتغيّر أي شيء.';

  @override
  String get encryptedBackupSavedTitle => 'تم حفظ النسخة الاحتياطية المشفرة';

  @override
  String get encryptedBackupKeepFingerprint =>
      'احتفظ ببصمة SHA-256 هذه مع الملف. ستطلب الاستعادة كتابتها تمامًا كما هي.';

  @override
  String backupCredentialFieldsExcluded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تم استبعاد $count حقل بيانات اعتماد من النسخة الاحتياطية.',
      many: 'تم استبعاد $count حقل بيانات اعتماد من النسخة الاحتياطية.',
      few: 'تم استبعاد $count حقول بيانات اعتماد من النسخة الاحتياطية.',
      two: 'تم استبعاد حقلا بيانات اعتماد من النسخة الاحتياطية.',
      one: 'تم استبعاد حقل بيانات اعتماد واحد من النسخة الاحتياطية.',
      zero: 'تم استبعاد $count حقل بيانات اعتماد من النسخة الاحتياطية.',
    );
    return '$_temp0';
  }

  @override
  String get backupCouldNotSaveUnchanged =>
      'تعذّر حفظ النسخة الاحتياطية. بياناتك الحالية لم تتغيّر.';

  @override
  String get saveLegacyPlaintextTitle => 'حفظ نسخة احتياطية قديمة بنص عادي؟';

  @override
  String get saveLegacyPlaintextWarning =>
      'هذا الملف غير مشفر: أي شخص يحصل عليه يمكنه قراءة مصادرك وقائمتك وإعداداتك. استخدم النسخة الاحتياطية المشفرة ما لم تحتج إلى الصيغة القديمة.';

  @override
  String get savePlaintextLabel => 'حفظ بنص عادي';

  @override
  String get restoreLegacyPlaintextTitle =>
      'استعادة نسخة احتياطية قديمة بنص عادي؟';

  @override
  String get restoreLegacyPlaintextWarning =>
      'هذا ملف نسخة احتياطية قديم غير مشفر. لا تستعده إلا إذا أنشأته بنفسك وتثق بمصدره.';

  @override
  String get restoreLabel => 'استعادة';

  @override
  String get createBackupSection => 'إنشاء نسخة احتياطية';

  @override
  String get saveEncryptedBackupFile => 'حفظ ملف نسخة احتياطية مشفرة';

  @override
  String get saveEncryptedBackupSubtitle =>
      'ملف محمي بكلمة مرور مع بصمة SHA-256 للتحقق عند الاستعادة';

  @override
  String get saveLegacyPlaintextFile => 'حفظ ملف قديم بنص عادي';

  @override
  String get saveLegacyPlaintextSubtitle =>
      'صيغة قديمة غير مشفرة — أي شخص لديه الملف يمكنه قراءته';

  @override
  String get restoreBackupSection => 'استعادة نسخة احتياطية';

  @override
  String get passwordsDoNotMatch => 'كلمتا المرور غير متطابقتين.';

  @override
  String get encryptedBackupPasswordTitle =>
      'كلمة مرور النسخة الاحتياطية المشفرة';

  @override
  String get unlockEncryptedBackupTitle => 'فتح النسخة الاحتياطية المشفرة';

  @override
  String get encryptedBackupPasswordBody =>
      'تشفّر كلمة المرور هذه ملف النسخة الاحتياطية بالكامل. لا يخزّنها Hutatsu ولا يمكنه استعادتها — وبدونها لا يمكن استعادة النسخة الاحتياطية.';

  @override
  String get unlockEncryptedBackupBody =>
      'أدخل كلمة المرور المستخدمة عند حفظ هذه النسخة الاحتياطية المشفرة. لم يتم استعادة أي شيء بعد.';

  @override
  String get confirmPasswordLabel => 'تأكيد كلمة المرور';

  @override
  String get backupPinMismatchError =>
      'هذا لا يطابق بصمة النسخة الاحتياطية. لم يتم استعادة أي شيء.';

  @override
  String get backupPinFieldLabel => 'اكتب بصمة SHA-256 للتطبيق';

  @override
  String get confirmEncryptedBackupTitle => 'تأكيد النسخة الاحتياطية المشفرة';

  @override
  String get confirmEncryptedBackupBody =>
      'تم فك تشفير النسخة الاحتياطية لكن لم يتم تطبيقها. قارن بصمة SHA-256 هذه بالبصمة التي ظهرت عند إنشاء النسخة الاحتياطية، ثم اكتبها تمامًا كما هي للاستعادة.';

  @override
  String get protectAddonBackupTitle => 'حماية نسخة الإضافات الاحتياطية';

  @override
  String get unlockAddonBackupTitle => 'فتح نسخة الإضافات الاحتياطية';

  @override
  String get protectAddonBackupBody =>
      'قد تحتوي عناوين URL للإضافات على رموز حساب خاصة. احتفظ بكلمة المرور هذه لاستعادتها على جهاز آخر.';

  @override
  String get unlockAddonBackupBody =>
      'أدخل كلمة المرور المستخدمة عند حفظ هذه النسخة الاحتياطية.';

  @override
  String get backupFormatNotHutatsu => 'هذه ليست نسخة احتياطية من Hutatsu.';

  @override
  String get backupFormatNewerVersion =>
      'تم إنشاؤها بواسطة إصدار أحدث من Hutatsu.';

  @override
  String get backupFormatAddonUnsupported =>
      'لا يمكن لهذا الإصدار استعادة نسخة الإضافات الاحتياطية.';

  @override
  String continueWithProvider(String provider) {
    return 'المتابعة باستخدام $provider';
  }

  @override
  String get orDivider => 'أو';

  @override
  String get providerSignInUnavailable =>
      'خيار تسجيل الدخول هذا غير متاح. استخدم البريد الإلكتروني بدلاً من ذلك.';

  @override
  String get providerSignInFailed =>
      'تعذر بدء تسجيل الدخول هذا. حاول مرة أخرى أو استخدم البريد الإلكتروني.';

  @override
  String get completeVerification => 'يرجى إكمال التحقق أدناه';

  @override
  String get tooManyAuthAttempts => 'محاولات كثيرة جدًا. حاول مرة أخرى لاحقًا.';

  @override
  String get signOutOtherDevices => 'تسجيل الخروج من الأجهزة الأخرى';

  @override
  String get signOutOtherDevicesConfirm =>
      'سيؤدي هذا إلى تسجيل خروج حسابك من جميع الأجهزة الأخرى، بما في ذلك التلفزيونات. سيبقى هذا الجهاز مسجلًا. قد تحتفظ الأجهزة الأخرى بالوصول حتى تنتهي صلاحية رمز جلستها.';

  @override
  String get signOutEverywhere => 'تسجيل الخروج من كل مكان';

  @override
  String get signOutEverywhereConfirm =>
      'سيؤدي هذا إلى تسجيل خروج حسابك من جميع الأجهزة، بما في ذلك هذا الجهاز. قد تحتفظ الأجهزة الأخرى بالوصول حتى تنتهي صلاحية رمز جلستها.';

  @override
  String get otherDevicesSignedOut => 'تم تسجيل الخروج من الأجهزة الأخرى';

  @override
  String get sessionRevokeFailed =>
      'تعذر تسجيل الخروج من الأجهزة الأخرى. تحقق من اتصالك وحاول مرة أخرى.';

  @override
  String get downloadsHutatsu => 'التنزيلات › Hutatsu';

  @override
  String get openHutatsuOnYourNphoneAndScan =>
      'افتح Hutatsu على\nهاتفك وامسح الرمز';

  @override
  String
  get onTheHutatsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR =>
      'في تطبيق Hutatsu على هاتفك، افتح\n«إقران تلفاز» وأدخل هذا الرمز — أو امسح رمز QR.';

  @override
  String get openHutatsuOnYourTVAndSignInWithYourPhoneToSeeIt =>
      'افتح Hutatsu على تلفازك وسجّل الدخول بهاتفك لتظهر له.';

  @override
  String get reopenHutatsuToSeeRestoredLibrarySources =>
      'أعد فتح Hutatsu لرؤية المكتبة والمصادر المستعادة.';

  @override
  String get hutatsuProviders => 'مزوّدات Hutatsu';

  @override
  String get addHutatsuRepo => 'إضافة مستودع Hutatsu';

  @override
  String get savedToDownloadsHutatsu => 'حُفظ في التنزيلات › Hutatsu';

  @override
  String get hutatsu => 'Hutatsu';

  @override
  String get danmakuShortLabel => 'دانماكو';

  @override
  String get mfaTitle => 'المصادقة الثنائية';

  @override
  String get mfaSubtitle => 'احمِ تسجيل الدخول برمز مصادقة';

  @override
  String get mfaStatusOn => 'مفعّل — الرمز مطلوب عند تسجيل الدخول';

  @override
  String get mfaStatusOff => 'متوقف';

  @override
  String get mfaStatusUnknown => 'الحالة غير متاحة';

  @override
  String get mfaEnable => 'تشغيل';

  @override
  String get mfaDisable => 'إيقاف';

  @override
  String get mfaEnabledMessage =>
      'المصادقة الثنائية مفعّلة. تم تسجيل خروج الأجهزة الأخرى.';

  @override
  String get mfaDisabledMessage => 'المصادقة الثنائية متوقفة.';

  @override
  String get mfaScanQr =>
      'امسح رمز QR هذا بتطبيق المصادقة، ثم أدخل الرمز المكوّن من 6 أرقام الذي يعرضه. يظهر السر مرة واحدة فقط.';

  @override
  String get mfaManualSecret => 'أو أدخل هذا السر يدويًا:';

  @override
  String get mfaCodeHint => 'رمز من 6 أرقام';

  @override
  String get mfaVerify => 'تحقق';

  @override
  String get mfaChallengeTitle => 'أدخل رمزك';

  @override
  String get mfaChallengeBody =>
      'أدخل الرمز المكوّن من 6 أرقام من تطبيق المصادقة لإنهاء تسجيل الدخول.';

  @override
  String get mfaChallengeUnsupported =>
      'يستخدم هذا الحساب طريقة تحقق من تسجيل الدخول لا يستطيع Hutatsu إكمالها هنا. ألغِ لتسجيل الخروج على هذا الجهاز.';

  @override
  String get mfaInvalidCode =>
      'لم يُقبل ذلك الرمز. تحقق من تطبيق المصادقة وحاول مجددًا.';

  @override
  String get mfaMalformedCode => 'أدخل الرمز المكوّن من 6 أرقام.';

  @override
  String get mfaCooldown => 'محاولات رمز كثيرة جدًا. حاول لاحقًا.';

  @override
  String get mfaNotEnabledOnServer =>
      'المصادقة الثنائية غير مفعّلة لـ Hutatsu بعد. يجب تشغيلها في لوحة تحكم Supabase أولًا.';

  @override
  String get mfaGateBlocked =>
      'إعدادات العامل الثاني غير متاحة لهذا الملف الشخصي.';

  @override
  String get mfaUnavailable => 'تعذّر إكمال ذلك. تحقق من اتصالك وحاول مجددًا.';

  @override
  String get mfaAlreadyEnabled => 'المصادقة الثنائية مفعّلة بالفعل.';

  @override
  String get mfaNotEnabledOnAccount =>
      'المصادقة الثنائية غير مفعّلة لهذا الحساب.';

  @override
  String get mfaDisableBody =>
      'أدخل كلمة المرور ورمز مصادقة حاليًا. الحسابات التي تسجل الدخول عبر مزوّد فقط ليس لديها كلمة مرور ولا يمكنها إيقاف هذا هنا.';

  @override
  String get mfaWrongPassword => 'لم تُقبل كلمة المرور تلك.';

  @override
  String get mfaEnableWarning =>
      'بعد التحقق، يتم تسجيل خروج الأجهزة الأخرى وسيُطلب رمز عند كل تسجيل دخول.';

  @override
  String get mfaCancelEnrollment => 'إلغاء الإعداد';

  @override
  String get statsShareBlocked =>
      'المشاركة غير متاحة حاليًا لحماية خصوصية هذا الملف الشخصي.';

  @override
  String get aspectRatio => 'نسبة العرض إلى الارتفاع';

  @override
  String get portrait => 'عمودي';

  @override
  String get controlSlotTop => 'الشريط العلوي';

  @override
  String get controlSlotLeft => 'الجانب الأيسر';

  @override
  String get controlSlotRight => 'الجانب الأيمن';

  @override
  String get controlSlotHidden => 'مخفي';

  @override
  String get settingsProfiles => 'الملفات الشخصية';

  @override
  String settingsWatchingAs(String name) {
    return 'المشاهدة باسم $name';
  }

  @override
  String get settingsSignInToSync => 'سجّل الدخول للمزامنة';

  @override
  String get settingsTvRemoteControlSubtitle => 'تحكّم في هذا التلفاز بهاتفك';

  @override
  String get settingsTvRemoteConnectSubtitle => 'الاتصال بالتلفاز';

  @override
  String get settingsLinkService => 'ربط خدمة';

  @override
  String settingsTrackersConnected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count متتبع متصل',
      many: '$count متتبعًا متصلًا',
      few: '$count متتبعات متصلة',
      two: 'متتبعان متصلان',
      one: 'متتبع واحد متصل',
      zero: 'لا متتبعات متصلة',
    );
    return '$_temp0';
  }

  @override
  String get settingsSourcePriority => 'أولوية المصادر';

  @override
  String get settingsSourcePrioritySubtitle =>
      'ترتيب محاولة Auto Resolve للمصادر';

  @override
  String get settingsThemeColour => 'السمة واللون';

  @override
  String get settingsThemeColourSubtitle => 'لون التمييز والوضع الداكن والخط';

  @override
  String get settingsAppFace => 'الأيقونة وشاشة البدء واللافتة';

  @override
  String get settingsAppFaceSubtitle => 'مظهر التطبيق قبل فتحه';

  @override
  String get settingsPosterCards => 'بطاقات الملصقات';

  @override
  String get settingsPosterCardsSubtitle => 'شكل بطاقات العناوين وملصقاتها';

  @override
  String get settingsHomeRowsSubtitle => 'الصفوف الظاهرة في الرئيسية وترتيبها';

  @override
  String get settingsSearchStyle => 'نمط البحث';

  @override
  String get settingsSearchStyleSubtitle => 'اختر الكلاسيكي أو الجديد للبحث';

  @override
  String get settingsSearchStyleNew => 'جديد';

  @override
  String get settingsSearchLayoutSubtitle =>
      'كيفية ترتيب نتائج المصادر المختلفة';

  @override
  String get settingsBatchDownloadStyleSubtitle =>
      'مظهر الورقة عند أخذ مجموعة حلقات';

  @override
  String get settingsHomeBanner => 'لافتة الرئيسية';

  @override
  String get settingsHomeBannerBlurb =>
      'كيفية ظهور العنوان المميز في الرئيسية.';

  @override
  String get settingsHutatsuLogs => 'سجلات Hutatsu';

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
      'لا توجد كلمات بعد. استورد ملف .lrc لهذا المسار.';

  @override
  String get echoLyricsImport => 'استيراد .lrc';

  @override
  String get echoLyricsInvalid => 'تعذّرت قراءة هذا الملف ككلمات.';

  @override
  String get echoLyricsPlain => 'كلمات بدون توقيت';

  @override
  String get echoLyricsBlocked => 'الكلمات غير متاحة لهذا المسار.';

  @override
  String get echoLyricsNotSaved =>
      'لا يُحفظ في هذا الوضع: تبقى الكلمات المستوردة في الذاكرة فقط.';

  @override
  String get betaSeriesNotConfigured =>
      'BetaSeries is not configured in this build yet';

  @override
  String get spoilerShield => 'درع الحرق';

  @override
  String get spoilerShieldSubtitle =>
      'تمويه الملخصات وصور الحلقات التي لم تشاهدها بعد؛ اضغط للإظهار';

  @override
  String get spoilerHiddenTapToReveal => 'حرق مخفي — اضغط للإظهار';

  @override
  String get echoPersonalRadio => 'راديو شخصي';

  @override
  String get portableExportFile => 'تصدير بصيغة مفتوحة (JSON + CSV)';

  @override
  String get portableExportSubtitle =>
      'بياناتك كجداول بسيطة يمكن لأي تطبيق قراءتها';

  @override
  String get portableExportTitle => 'التصدير بصيغة مفتوحة؟';

  @override
  String get portableExportWarning =>
      'هذه الملفات غير مشفرة: يمكن لأي شخص يحصل عليها قراءة قائمتك وسجلّك وإعداداتك. كلمات المرور والرموز مستبعدة.';

  @override
  String portableExportSaved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تم حفظ $count ملف تصدير في Downloads/Hutatsu.',
      many: 'تم حفظ $count ملف تصدير في Downloads/Hutatsu.',
      few: 'تم حفظ $count ملفات تصدير في Downloads/Hutatsu.',
      two: 'تم حفظ ملفا تصدير في Downloads/Hutatsu.',
      one: 'تم حفظ ملف تصدير واحد في Downloads/Hutatsu.',
      zero: 'تم حفظ $count ملف تصدير في Downloads/Hutatsu.',
    );
    return '$_temp0';
  }

  @override
  String get humanErrorOffline =>
      'لا يوجد اتصال. تحقق من الإنترنت ثم حاول مرة أخرى.';

  @override
  String get humanErrorTimeout =>
      'استغرق ذلك وقتًا طويلاً. تحقق من اتصالك ثم حاول مرة أخرى.';

  @override
  String get humanErrorRateLimited =>
      'طلبات كثيرة جدًا الآن. انتظر قليلاً ثم حاول مرة أخرى.';

  @override
  String get humanErrorBlocked =>
      'هذا المصدر يحظر الطلب. افتحه في المتصفح أو جرّب مصدرًا آخر.';

  @override
  String get humanErrorNotFound =>
      'غير موجود. تحقق من الرابط أو جرّب مصدرًا آخر.';

  @override
  String get humanErrorServer =>
      'حدثت مشكلة في خادم المصدر. انتظر قليلاً ثم حاول مرة أخرى.';

  @override
  String get humanErrorInvalid =>
      'تعذّرت قراءة تلك البيانات. تحقق من الرابط أو جرّب مصدرًا آخر.';

  @override
  String get humanErrorStorage =>
      'تعذّر على Hutatsu الحفظ على هذا الجهاز. حرّر مساحة ثم حاول مرة أخرى.';

  @override
  String get humanErrorUnknown =>
      'حدث خطأ ما. حاول مرة أخرى أو جرّب مصدرًا آخر.';

  @override
  String get brightnessSwipe => 'تمرير السطوع';

  @override
  String get volumeSwipe => 'تمرير مستوى الصوت';

  @override
  String get swapBrightnessVolumeSides => 'تبديل جانبي السطوع والصوت';

  @override
  String get gestureSensitivity => 'حساسية الإيماءات';

  @override
  String get gestureSensitivityLow => 'منخفضة';

  @override
  String get gestureSensitivityNormal => 'عادية';

  @override
  String get gestureSensitivityHigh => 'عالية';

  @override
  String get modePresetTitle => 'Mode preset';

  @override
  String get detailOfflineTitle => 'غير متصل — عرض التفاصيل المحفوظة';

  @override
  String detailOfflineBody(String saved) {
    return 'حُفظ $saved. قد تكون الحلقات والفصول والتقدم غير محدثة حتى تعود للاتصال.';
  }

  @override
  String get detailOfflineJustNow => 'الآن';

  @override
  String detailOfflineMinutesAgo(int minutes) {
    return 'قبل $minutes دقيقة';
  }

  @override
  String detailOfflineHoursAgo(int hours) {
    return 'قبل $hours ساعة';
  }

  @override
  String detailOfflineDaysAgo(int days) {
    return 'قبل $days يوم';
  }

  @override
  String get bulkSelect => 'تحديد متعدد';

  @override
  String get newSmartList => 'قائمة ذكية جديدة';

  @override
  String get smartListName => 'اسم القائمة الذكية';

  @override
  String get addToCategory => 'إضافة إلى فئة';

  @override
  String bulkRemoveConfirm(int count) {
    return 'إزالة $count عنوان من قائمتك؟';
  }

  @override
  String get deleteSmartListConfirm =>
      'حذف هذه القائمة الذكية؟ ستبقى عناوينك في قائمتك.';

  @override
  String get music => 'الموسيقى';

  @override
  String get musicContinueListening => 'متابعة الاستماع';

  @override
  String get musicFavorites => 'المفضلة';

  @override
  String get musicPlaylists => 'قوائم التشغيل';

  @override
  String get musicCreatePlaylist => 'إنشاء قائمة تشغيل';

  @override
  String get musicPlaylistName => 'اسم قائمة التشغيل';

  @override
  String get musicAddToPlaylist => 'إضافة إلى قائمة التشغيل';

  @override
  String get musicNoSource =>
      'لا يوجد مصدر موسيقى قيد التشغيل بعد. أضف فهرس Echo وشغّل إضافة موسيقى لملء هذه اللوحة.';

  @override
  String get musicManageSources => 'إدارة المصادر';

  @override
  String get musicSearchHint => 'أغنية أو ألبوم أو فنان أو قائمة تشغيل';

  @override
  String get musicAll => 'الكل';

  @override
  String get musicSongs => 'الأغاني';

  @override
  String get musicEmptyFavorites =>
      'لا توجد مفضلة بعد. انقر على القلب في أغنية لحفظها هنا.';

  @override
  String get musicEmptyHistory =>
      'لم يُشغَّل شيء بعد. ستظهر الأغاني التي تشغّلها هنا.';

  @override
  String get musicEmptyPlaylists =>
      'لا توجد قوائم تشغيل بعد. أنشئ واحدة وأضف أغاني من البحث.';

  @override
  String get musicDownloadsNote =>
      'لا تنزيلات بعد. نزّل كتابًا صوتيًا من LibriVox من قائمته وستعيش فصوله هنا للاستماع دون اتصال.';

  @override
  String get musicDownloadUnavailable => 'تنزيل (غير نشط بعد)';

  @override
  String get musicClearHistory => 'مسح';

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
    return 'الإشعارات، $count غير مقروءة';
  }

  @override
  String get markRead => 'تعليم كمقروء';

  @override
  String get inboxDownloadDone => 'اكتمل التنزيل';

  @override
  String get inboxDownloadFailed => 'فشل التنزيل';

  @override
  String inboxExtensionsUpdatedBody(int updated, int deferred) {
    return '$updated تم تحديثها · $deferred تحتاج تأكيدًا في المصادر';
  }

  @override
  String get inboxPrivateHidden => 'الإشعارات مخفية في هذا الوضع.';

  @override
  String get syncCenterTitle => 'المزامنة';

  @override
  String get syncCenterTileHint => 'حالة المزامنة والتعارضات';

  @override
  String get syncCenterThisDevice => 'هذا الجهاز';

  @override
  String get syncCenterOtherDevices => 'أجهزة أخرى';

  @override
  String get syncCenterOtherDevicesBody =>
      'الأجهزة الأخرى غير مسجلة في هذا التطبيق، لذا لا يمكن سردها هنا. تظهر تغييرات جهاز آخر أدناه كتعارضات، أو تحتفظ بقفل الملف أثناء مزامنة ذلك الجهاز.';

  @override
  String get syncCenterLastSyncNever => 'لم تتم المزامنة بعد على هذا الجهاز';

  @override
  String syncCenterLastSync(String time) {
    return 'آخر مزامنة $time';
  }

  @override
  String syncCenterPending(int count) {
    return '$count بانتظار المزامنة';
  }

  @override
  String syncCenterConflicts(int count) {
    return 'التعارضات ($count)';
  }

  @override
  String get syncCenterUpToDate => 'كل شيء متزامن';

  @override
  String get syncCenterSyncNow => 'المزامنة الآن';

  @override
  String get syncCenterSyncing => 'جارٍ المزامنة…';

  @override
  String get syncCenterPausedKids => 'المزامنة متوقفة لملفات الأطفال.';

  @override
  String get syncCenterPausedIncognito =>
      'المزامنة متوقفة أثناء وضع التصفح المتخفي. لا شيء يُزامَن في الوضع المتخفي.';

  @override
  String get syncCenterPausedGuest =>
      'المزامنة متوقفة للاستخدام كضيف. سجّل الدخول للمزامنة.';

  @override
  String get syncCenterPausedIdentity =>
      'المزامنة متوقفة حتى يكتمل تحميل ملفك.';

  @override
  String get syncCenterPausedSignIn => 'سجّل الدخول للمزامنة عبر الأجهزة.';

  @override
  String get syncCenterUnavailable => 'المزامنة غير متاحة حاليًا.';

  @override
  String get syncCenterNoConflicts =>
      'لا تعارضات. ستظهر هنا تغييرات جهاز آخر تتعارض مع هذا الجهاز لتختار.';

  @override
  String get syncCenterConflictTitle => 'حل التعارض';

  @override
  String get syncCenterConflictBody =>
      'تغيّر هذا العنصر على هذا الجهاز وعلى جهاز آخر. لم يتم استبدال أي نسخة.';

  @override
  String get syncCenterKeepThisDevice => 'الاحتفاظ بنسخة هذا الجهاز';

  @override
  String get syncCenterKeepOtherDevice => 'الاحتفاظ بنسخة الجهاز الآخر';

  @override
  String get syncCenterConfirmKeepThis =>
      'ستحل نسخة هذا الجهاز محل نسخة الجهاز الآخر عند المزامنة.';

  @override
  String get syncCenterConfirmKeepOther =>
      'تبقى نسخة الجهاز الآخر ويتم تجاهل تغيير هذا الجهاز.';

  @override
  String get syncCenterDeleted => 'محذوف';

  @override
  String get syncCenterEdited => 'معدّل';

  @override
  String syncCenterServerVersion(int version) {
    return 'الإصدار $version';
  }

  @override
  String syncCenterDetected(String time) {
    return 'اكتُشف $time';
  }

  @override
  String get syncCenterLeaseHeld =>
      'ملف قيد الاستخدام على جهاز آخر؛ بعض التغييرات بانتظاره.';

  @override
  String get syncCenterErrorGeneric =>
      'لم تكتمل المزامنة الأخيرة. تبقى التغييرات في الانتظار على هذا الجهاز.';

  @override
  String get syncCollectionReadingHistory => 'سجل القراءة';

  @override
  String get syncCollectionSeriesGroups => 'مجموعات السلاسل';

  @override
  String get syncCollectionSubscriptions => 'الاشتراكات';

  @override
  String get syncCollectionBackup => 'النسخ الاحتياطي';

  @override
  String get accessibilityTitle => 'إمكانية الوصول';

  @override
  String get accessibilitySubtitle => 'حجم الخط والتباين والحركة والترجمة';

  @override
  String get accessibilityBlurb =>
      'جرّب كل تغيير في المعاينة أولاً. لا يتغير شيء حتى تضغط تطبيق وتؤكد؛ الإلغاء يتجاهل المسودة.';

  @override
  String get accessibilityPreview => 'معاينة';

  @override
  String get accessibilityPreviewSample =>
      'الثعلب البني السريع يقفز فوق الكلب الكسول';

  @override
  String get accessibilityFontSize => 'حجم الخط';

  @override
  String get accessibilityFontSizeHint => 'حجم نص التطبيق فوق حجم نص النظام';

  @override
  String get accessibilityHighContrast => 'تباين عالٍ';

  @override
  String get accessibilityHighContrastHint => 'نص ثانوي وفواصل أقوى';

  @override
  String get accessibilityReduceMotion => 'تقليل الحركة';

  @override
  String get accessibilityReduceMotionHint => 'إيقاف حركات القوائم وغيرها';

  @override
  String get accessibilitySubtitleSize => 'حجم الترجمة';

  @override
  String get accessibilitySubtitleSizeHint =>
      'حجم نص الترجمة في المشغل؛ النمط الكامل يبقى في المشغل';

  @override
  String get accessibilityConfirmTitle => 'تطبيق هذه التغييرات؟';

  @override
  String get accessibilityConfirmBody =>
      'ستُحفظ إعدادات إمكانية الوصول هذه على هذا الجهاز.';

  @override
  String get accessibilityConfirmSessionBody =>
      'وضع التصفح المتخفي مفعّل، لذا تنطبق هذه الإعدادات لهذه الجلسة فقط ولا تُحفظ.';

  @override
  String get accessibilityBlocked =>
      'يمكن لملف بالغ محمّل فقط تغيير إعدادات إمكانية الوصول. ملفات الأطفال والملف غير المحمّل محظورة.';

  @override
  String get accessibilitySessionOnly =>
      'التصفح المتخفي مفعّل: التغييرات لهذه الجلسة فقط ولا تُحفظ.';

  @override
  String get accessibilitySaved => 'تم حفظ إعدادات إمكانية الوصول';

  @override
  String get accessibilitySessionApplied => 'طُبّق لهذه الجلسة فقط';

  @override
  String get accessibilityUnsaved =>
      'تغييرات غير محفوظة — معاينة فقط حتى التطبيق';

  @override
  String get dataSaver => 'توفير البيانات';

  @override
  String get dataSaverSubtitle =>
      'مفتاح واحد يحد من استخدام البيانات في كل مكان';

  @override
  String get dataSaverBlurb =>
      'عند تفعيل توفير البيانات، يستهلك Hutatsu بيانات أقل في كل الأسطح التالية. إعداداتك المحفوظة لا تتغير — وإيقافه يعيدها كما كانت تمامًا.';

  @override
  String get dataSaverEffectQuality => 'جودة البث التلقائية محدودة بـ 480p';

  @override
  String get dataSaverEffectPrefetch =>
      'لا تحميل مسبق تخميني في صفحات التفاصيل';

  @override
  String get dataSaverEffectImages => 'الملصقات والخلفيات بحجم أصغر بدرجة';

  @override
  String get dataSaverEffectDownloads =>
      'التنزيلات الذكية والتورنت تنتظر Wi-Fi';

  @override
  String get dataSaverEffectTrailer => 'المقاطع الدعائية لا تعمل تلقائيًا';

  @override
  String get dataSaverManualNote =>
      'اختيار جودة أعلى يدويًا داخل المشغل ما زال يعمل — يُحد فقط الاختيار التلقائي.';

  @override
  String get scheduleExportFailed => 'تعذّر تصدير التقويم على هذا الجهاز.';

  @override
  String get managedExtensionsChangelog => 'سجل التغييرات';

  @override
  String get echoLyricsTranslate => 'الترجمة';

  @override
  String get echoLyricsOffset => 'الإزاحة';

  @override
  String get echoLyricsTranslateFailed => 'الترجمة غير متاحة لهذه الكلمات.';

  @override
  String get audioEq => 'معادل الصوت';

  @override
  String get audioEqPresetFlat => 'مسطح';

  @override
  String get audioEqPresetDialog => 'حوار';

  @override
  String get audioEqPresetBass => 'جهير';

  @override
  String get audioEqPresetDetail => 'تفاصيل';

  @override
  String get audioEqPresetNight => 'ليلي';

  @override
  String audioEqToast(String preset) {
    return 'معادل الصوت: $preset';
  }

  @override
  String get haptics => 'الاهتزاز اللمسي';

  @override
  String get hapticIntensityLight => 'خفيف';

  @override
  String get hapticIntensityFull => 'كامل';

  @override
  String get spoilerShieldUnavailableSubtitle =>
      'غير متاح قبل تحميل ملفك الشخصي.';

  @override
  String get spoilerShieldReveal => 'انقر لكشف الحرق';

  @override
  String get modeIndicatorOffline => 'غير متصل';

  @override
  String get themeAndColour => 'المظهر واللون';

  @override
  String get backgroundColour => 'لون الخلفية';

  @override
  String get backgroundColourSubtitle =>
      'خلف كل شاشة؛ تستخدم الرئيسية والتفاصيل الصبغة التكيفية عند تفعيلها. يبقى داكنًا لنص مقروء';

  @override
  String get adaptiveColour => 'اللون التكيفي';

  @override
  String get adaptiveColourSubtitle =>
      'يصبغ خلفية الرئيسية والتفاصيل من لون الملصق';

  @override
  String get posterAccent => 'لون الملصق المميز';

  @override
  String get posterAccentSubtitle =>
      'يتبع لون التمييز الملصق في الرئيسية والتفاصيل. الإيقاف يُبقي لونك المختار. لا يُستخدم على التلفاز أو ملفات الأطفال أو وضع التخفي.';

  @override
  String get titleArtwork => 'عمل العنوان الفني';

  @override
  String get titleArtworkSubtitle =>
      'إظهار شعار العنوان الرسمي بدل النص العادي في التفاصيل';

  @override
  String get appFont => 'خط التطبيق';

  @override
  String get appFontSubtitle => 'يُرسم كل شيء في التطبيق بهذا الخط';

  @override
  String get behaviour => 'السلوك';

  @override
  String get reverseEpisodeListAlwaysOn => 'عكس قائمة الحلقات دائمًا';

  @override
  String get reverseEpisodeListSubtitle =>
      'تفتح كل شاشة تفاصيل بالأحدث أولًا؛ ما زال زر القائمة يعكسها لتلك الزيارة';

  @override
  String get hapticFeedback => 'الاهتزاز اللمسي';

  @override
  String get hapticFeedbackSubtitle =>
      'اهتزازات صغيرة عند النقر والإيماءات؛ لا يحدث أبدًا في ملف طفل أو وضع التخفي';

  @override
  String get turnOffPureBlackBackgroundFirst =>
      'أوقف الخلفية السوداء تمامًا أولًا';

  @override
  String backgroundColourPreview(String hueName) {
    return '$hueName · معاينة';
  }

  @override
  String get colourOrange => 'برتقالي';

  @override
  String get colourLime => 'ليموني';

  @override
  String get colourTeal => 'أخضر مزرق';

  @override
  String get colourCyan => 'سماوي';

  @override
  String get colourAzure => 'أزرق سماوي';

  @override
  String get colourBlue => 'أزرق';

  @override
  String get colourIndigo => 'نيلي';

  @override
  String get colourViolet => 'بنفسجي';

  @override
  String get colourMagenta => 'أرجواني';

  @override
  String get colourMuted => 'باهت';

  @override
  String get colourSoft => 'ناعم';

  @override
  String get colourRich => 'غني';

  @override
  String get colourFull => 'كامل';

  @override
  String get colourDim => 'خافت';

  @override
  String get colourDeep => 'عميق';

  @override
  String get colourMax => 'أقصى';

  @override
  String get systemDefaultFontSubtitle => 'خط هاتفك الافتراضي';

  @override
  String get fontPreviewSubtitle => 'شاهد الأنمي والأفلام والمسلسلات';

  @override
  String get downloadsOnFirstUse => 'يُنزَّل عند أول استخدام';

  @override
  String get fontDownloadFailed => 'تعذر تنزيل هذا الخط — هل ما زلت متصلًا؟';

  @override
  String get posterCardsTitle => 'بطاقات الملصقات';

  @override
  String get posterCardsSubtitle => 'شكل بطاقات العناوين وملصقاتها';

  @override
  String get posterCardShape => 'الشكل';

  @override
  String get posterCardPortrait => 'عمودي';

  @override
  String get posterCardLandscape => 'أفقي';

  @override
  String get posterCardLandscapeNote =>
      'يستخدم الوضع الأفقي صورة خلفية عند توفرها. وإلا يظهر الملصق كاملاً دون قص.';

  @override
  String get posterCardSizeSection => 'الحجم';

  @override
  String get posterPortraitCardSize => 'حجم البطاقة العمودية';

  @override
  String get posterLandscapeCardSize => 'حجم البطاقة الأفقية';

  @override
  String get posterCardSizeNote =>
      'ينطبق حجم البطاقة على صفوف الملصقات وشبكاتها في التطبيق كله.';

  @override
  String get posterCardTitleSection => 'العنوان';

  @override
  String get posterTitlePlacement => 'موضع العنوان';

  @override
  String get posterTitlePlacementAutomatic => 'تلقائي';

  @override
  String get posterTitlePlacementInside => 'داخل الصورة';

  @override
  String get posterTitlePlacementBelow => 'أسفل الصورة';

  @override
  String get posterCardTitleArtwork => 'رسم العنوان';

  @override
  String get posterCardTitleArtworkSubtitle =>
      'استخدم الشعار الحقيقي عند توفره؛ وإلا اعرض نصاً';

  @override
  String get posterCardLabels => 'الملصقات';

  @override
  String get posterSourceReportedSubtitle => 'يظهر عندما يبلغ المصدر عنه';

  @override
  String get posterSubDubBadge => 'ترجمة / دبلجة';

  @override
  String get posterScoreBadgeSubtitle => 'تقييم الكتالوج عند توفره';

  @override
  String get posterGenreBadgeSubtitle => 'أول نوع متاح';

  @override
  String get posterGenreLandscapeOnlySubtitle =>
      'متاح فقط على البطاقات الأفقية';

  @override
  String get posterAdultBadge => 'تصنيف 18+';

  @override
  String get posterAdultBadgeSubtitle => 'فقط للعناوين المحددة صراحةً للبالغين';

  @override
  String get posterWatchProgressBadge => 'تقدم المشاهدة';

  @override
  String get posterWatchProgressBadgeSubtitle =>
      'فقط عندما يوفر المتعقب عدد ما تمت مشاهدته';

  @override
  String get posterCardSizeSmall => 'صغير';

  @override
  String get posterCardSizeLarge => 'كبير';

  @override
  String get modeKids => 'أطفال';

  @override
  String get modeKidsActive => 'وضع الأطفال مفعّل';

  @override
  String get modeOffline => 'دون اتصال';

  @override
  String get modeOfflineActive => 'دون اتصال، لا يوجد اتصال بالإنترنت';

  @override
  String get coachMarkGotIt => 'فهمت';

  @override
  String get coachMarksSetting => 'تلميحات الميزات';

  @override
  String get coachMarksSettingSubtitle =>
      'إظهار تلميحات لمرة واحدة عند ظهور ميزة لأول مرة';

  @override
  String get coachMarkSettingsSearchTitle => 'اعثر على أي إعداد بسرعة';

  @override
  String get coachMarkSettingsSearchBody =>
      'اكتب في مربع البحث أعلاه للانتقال مباشرة إلى إعداد دون تصفح كل الأقسام.';

  @override
  String get coachMarkDownloadsTitle => 'تنزيلاتك هنا';

  @override
  String get coachMarkDownloadsBody =>
      'تظهر الحلقات والفصول التي تنزّلها هنا وتعمل دون اتصال. افتح عنوانًا لإدارة حلقاته.';

  @override
  String get globalCatalog => 'الكتالوج العالمي';

  @override
  String get globalCatalogUnavailable => 'تعذّر الوصول إلى الكتالوج العالمي.';

  @override
  String get detailEpisodeSourceMatrixTitle => 'توفر الحلقة × المصدر';

  @override
  String get detailEpisodeSourceMatrixNote =>
      'تظهر المصادر بعد حل الحلقة أو تنزيلها. الحلقات غير المفحوصة غير معروفة وليست غير متوفرة، وغياب مصدر من قائمة الحل ليس دليلاً على أنه لا يملك الحلقة.';

  @override
  String get detailEpisodeSourceAvailable => 'متوفر';

  @override
  String get detailEpisodeSourceNotInResolve => 'ليس في قائمة الحل';

  @override
  String get detailEpisodeSourceUnknown => 'غير معروف';

  @override
  String get detailEpisodeSourceSubtitle => 'الترجمة';

  @override
  String get detailEpisodeSourceSubtitleUnknown => 'غير معروفة';

  @override
  String get detailEpisodeSourceSubtitleNone => 'لا توجد في هذا المصدر';

  @override
  String get detailEpisodeSourceAudioUnknown => 'غير معروف';

  @override
  String detailEpisodeSourceUnknownEpisodes(int count) {
    return '$count حلقة لم يتم فحصها بعد';
  }

  @override
  String detailEpisodeSourceMoreSources(int count) {
    return '$count مصدر معروف آخر غير معروض';
  }

  @override
  String get localLibraryTitle => 'المكتبة المحلية';

  @override
  String get localLibrarySubtitle => 'ملفات EPUB وCBZ وPDF على هذا الجهاز';

  @override
  String get localLibraryImport => 'استيراد كتاب';

  @override
  String get localLibraryEmpty =>
      'لا توجد كتب محلية بعد. استورد ملف EPUB أو CBZ أو PDF.';

  @override
  String get localLibraryGateClosed =>
      'المكتبة المحلية غير متاحة لهذا الملف الشخصي الآن.';

  @override
  String localLibraryNoReader(String format) {
    return 'لا يوجد قارئ لملفات $format بعد. يبقى الملف في مكتبتك المحلية.';
  }

  @override
  String get localLibraryDeleteTitle => 'حذف هذا الكتاب؟';

  @override
  String get localLibraryDeleteBody =>
      'ستتم إزالة الملف المستورد من هذا الجهاز.';

  @override
  String get localLibraryDeleteFailed => 'تعذر حذف هذا الكتاب.';

  @override
  String get localLibraryImportFailed => 'تعذر استيراد هذا الملف.';

  @override
  String get localLibraryImported => 'تم استيراد الكتاب';

  @override
  String get localLibraryAlreadyPresent =>
      'هذا الكتاب موجود بالفعل في مكتبتك المحلية.';

  @override
  String get localLibraryOpenFailed => 'تعذر فتح هذا الكتاب.';

  @override
  String get subtitleStyleLocked =>
      'نمط الترجمة مقفل لملفات الأطفال أو التصفح الخفي أو أثناء تحميل ملفك الشخصي.';

  @override
  String get supportSubtitle =>
      'أبلغ عن مشكلة وعاين بالضبط ما سيُرسل. لا شيء يغادر هذا الجهاز دون موافقتك.';

  @override
  String get supportCategory => 'الفئة';

  @override
  String get supportCategoryBug => 'خلل';

  @override
  String get supportCategoryCrash => 'تعطل';

  @override
  String get supportCategoryPlayback => 'التشغيل';

  @override
  String get supportCategoryReader => 'القارئ';

  @override
  String get supportCategoryOther => 'أخرى';

  @override
  String get supportNote => 'ماذا حدث؟';

  @override
  String get supportNoteHint => 'صف المشكلة وما كنت تتوقعه بدلاً من ذلك.';

  @override
  String get supportContextTitle => 'السياق الذي سيُرسل';

  @override
  String get supportIncludeLogs => 'تضمين سجل التشخيص';

  @override
  String get supportIncludeLogsBody =>
      'أرفق سجل التطبيق والسياق أعلاه حتى يمكن إعادة إنتاج المشكلة. تُحجب الأسرار قبل الإرسال.';

  @override
  String get supportSend => 'إرسال التقرير';

  @override
  String get supportShareText => 'مشاركة كنص';

  @override
  String supportCooldown(int seconds) {
    return 'انتظر $seconds ث';
  }

  @override
  String get crashReportsBody => 'إرسال تقارير تعطل مجهولة';

  @override
  String get statsStreakToggle => 'إظهار السلسلة';

  @override
  String get statsStreakToggleHint =>
      'إخفاء السلسلة لا يوقف التسجيل ولا يحذف السجل. أعد تشغيلها لرؤية العدد الحقيقي.';

  @override
  String get becauseYouLessLikeThis => 'أقل مثل هذا';

  @override
  String get becauseYouLessLikeThisDone => 'تم — سنعرض أقل مثل هذا.';

  @override
  String get scheduleViewList => 'قائمة';

  @override
  String get scheduleViewCalendar => 'التقويم';

  @override
  String get scheduleWeekPrevious => 'الأسبوع السابق';

  @override
  String get scheduleWeekNext => 'الأسبوع التالي';

  @override
  String get scheduleWeekCurrent => 'هذا الأسبوع';

  @override
  String get scheduleCalendarEmptyDay => 'لا حلقات متابَعة';

  @override
  String get scheduleCalendarEmptyWeek => 'لا حلقات متابَعة هذا الأسبوع';

  @override
  String get scheduleCalendarHidden =>
      'التقويم الأسبوعي مخفي لملفات الأطفال ووضع التصفح المتخفي.';

  @override
  String get schedulePartialAiring =>
      'تعذّر تحميل بعض مواعيد البث — قد تكون هذه القائمة غير مكتملة.';

  @override
  String get modeIndicatorKids => 'الأطفال';

  @override
  String get emailRequired => 'البريد الإلكتروني مطلوب';

  @override
  String get invalidEmail => 'أدخل عنوان بريد إلكتروني صالحًا';

  @override
  String get passwordRequired => 'كلمة المرور مطلوبة';

  @override
  String get nameRequired => 'الاسم مطلوب';

  @override
  String get passwordWeak => 'ضعيفة';

  @override
  String get passwordFair => 'متوسطة';

  @override
  String get passwordStrong => 'قوية';

  @override
  String get passwordVeryStrong => 'قوية جدًا';

  @override
  String get navStyleSection => 'نمط التنقل';

  @override
  String get navStyleDock => 'Dock';

  @override
  String get navStyleLiquidGlass => 'الزجاج السائل';

  @override
  String get navGlassQualitySection => 'جودة الزجاج';

  @override
  String get navGlassQualityPremium => 'مميز';

  @override
  String get navGlassQualityStandard => 'قياسي';

  @override
  String get navGlassQualityPremiumSubtitle => 'تأثير الزجاج الأكثر تفصيلًا';

  @override
  String get navGlassQualityStandardSubtitle => 'تأثير أخف لتمرير أكثر سلاسة';

  @override
  String get navGlassBlurBackground => 'تمويه الخلفية';

  @override
  String get navGlassBlurBackgroundSubtitle =>
      'يخفف حدة العمل الفني خلف شريط التنقل السائل';

  @override
  String get navLiquidBehavior => 'سلوك التنقل';

  @override
  String get navKeepExpanded => 'إبقاء التنقل موسعًا';

  @override
  String get navKeepExpandedSubtitle =>
      'إبقاء علامات التبويب والتسميات مرئية أثناء التمرير';

  @override
  String get navNavbarVisibility => 'وضوح شريط التنقل';

  @override
  String get navVisibilityOffDefault => 'إيقاف (افتراضي)';

  @override
  String get navVisibilityOff => 'إيقاف';

  @override
  String get navVisibilitySubtitle =>
      'يُعتّم خلفية الزجاج بالكامل لأيقونات أوضح.';

  @override
  String get navChangeContentMode => 'تغيير وضع المحتوى';

  @override
  String get navGlassTint => 'صبغة الزجاج';

  @override
  String get navGlassTintSubtitle => 'اضبط شريط علامات التبويب وزر الوضع معًا.';

  @override
  String get navGlassTintWhite => 'أبيض';

  @override
  String get navGlassTintBlack => 'أسود';

  @override
  String navGlassTintBlackPercent(int percent) {
    return 'صبغة سوداء $percent%';
  }

  @override
  String get downloadQueueTitle => 'قائمة التنزيل';

  @override
  String get downloadQueueDragPriority => 'اسحب لتعيين الأولوية';

  @override
  String get downloadQueueWaitingWifi => 'بانتظار Wi-Fi (اتصال محدود)';

  @override
  String get downloadQueueQueued => 'في الانتظار';

  @override
  String get downloadQueueFailedNoReason => 'فشل التنزيل. لم يُسجَّل سبب.';

  @override
  String downloadQueueSpaceDownloaded(String size) {
    return 'تم تنزيل $size';
  }

  @override
  String downloadQueueSpaceNeedsMore(String size) {
    return 'تحتاج القائمة إلى نحو $size إضافية';
  }

  @override
  String downloadQueueUnknownSizeQueued(int count) {
    return '$count في الانتظار، الحجم غير معروف';
  }

  @override
  String downloadQueueUnknownSizeDownloaded(int count) {
    return '$count تم تنزيلها، الحجم غير معروف';
  }

  @override
  String get downloadQueueBlockedIdentity =>
      'قائمة التنزيل غير متاحة حتى يتم تحميل ملفك الشخصي.';

  @override
  String get downloadQueueBlockedIncognito =>
      'قائمة التنزيل غير متاحة أثناء وضع التصفح المتخفي.';

  @override
  String get readerBookmarksNotes => 'العلامات والملاحظات';

  @override
  String get readerMarksSessionOnly => 'هذه الجلسة فقط — لا يُحفظ شيء.';

  @override
  String get readerMarksEmpty => 'لا صفحات معلّمة في هذا الفصل بعد.';

  @override
  String readerMarkPage(int page) {
    return 'صفحة $page';
  }

  @override
  String get readerMarkEditNote => 'تعديل الملاحظة';

  @override
  String get readerMarkRemove => 'إزالة العلامة';

  @override
  String readerMarkNoteOnPage(int page) {
    return 'ملاحظة على صفحة $page';
  }

  @override
  String get readerBookmarkPage => 'تعليم الصفحة';

  @override
  String get readerRemovePageBookmark => 'إزالة علامة الصفحة';

  @override
  String readerMarkNoteTitle(int page) {
    return 'ملاحظة · صفحة $page';
  }

  @override
  String get readerMarkNoteHint => 'اكتب ملاحظة لهذه الصفحة';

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
  String get profileTurnOffWhoWatchingTitle => 'إيقاف «من يشاهد؟»';

  @override
  String get profileTurnOffWhoWatchingBody =>
      'سيفتح التطبيق مباشرة على الملف الشخصي النشط، دون رمز PIN عند التشغيل. تظل رموز PIN للملفات الشخصية مفعّلة عند تبديل الملفات داخل التطبيق.';

  @override
  String get profileDeleteTitle => 'حذف الملف الشخصي؟';

  @override
  String profileDeleteBody(String name) {
    return 'حذف $name وقوائمه المحفوظة وتقدمه من هذا الحساب؟';
  }

  @override
  String profileRecoveryTitle(String name) {
    return '$name موجود على هذا الهاتف فقط';
  }

  @override
  String get profileRecoveryBody =>
      'هذا الملف الشخصي غير موجود في مزامنة السحابة. ربما أُنشئ دون اتصال أو حُذف على جهاز آخر. استعده فقط إذا أردته على جميع أجهزتك. بياناته المحلية آمنة في كل الأحوال.';

  @override
  String get profileDontAskAgain => 'لا تسأل مرة أخرى';

  @override
  String get profileRestoreToCloud => 'الاستعادة إلى السحابة';

  @override
  String get profileRestoreFailed =>
      'تعذّرت استعادة الملف الشخصي. حاول مرة أخرى لاحقًا.';

  @override
  String get profileWhoWatching => 'من يشاهد؟';

  @override
  String get profilePickUpLeftOff => 'تابع من حيث توقفت.';

  @override
  String profileReadyNextWatch(String name) {
    return 'هل أنت مستعد للمشاهدة التالية، $name؟';
  }

  @override
  String get profileChooseWhoWatching =>
      'اختر من يشاهد. يحتفظ كل ملف شخصي بقائمته وتقدمه الخاص.';

  @override
  String get profileAskWhoOnLaunch => 'اسأل من يشاهد عند التشغيل';

  @override
  String get profileAskWhoOnLaunchSubtitle =>
      'إيقافه يفتح الملف الشخصي النشط مباشرة، حتى لو كان له رمز PIN.';

  @override
  String get profileAskOnLaunch => 'اسأل عند التشغيل';

  @override
  String get profileAskOnLaunchSubtitle =>
      'إظهار منتقي الملف الشخصي عند فتح التطبيق.';

  @override
  String get profileCreateAnother => 'إنشاء ملف شخصي آخر على هذا الحساب';

  @override
  String profileMaxReachedCount(int max) {
    return 'تم الوصول إلى الحد الأقصى $max ملفات شخصية';
  }

  @override
  String get profileMaxReached => 'تم الوصول إلى الحد الأقصى للملفات الشخصية';

  @override
  String get profileManageProfiles => 'إدارة الملفات الشخصية';

  @override
  String get profileOtherProfiles => 'ملفات شخصية أخرى';

  @override
  String get profileCurrentProfile => 'الملف الشخصي الحالي';

  @override
  String get profileSwitchProfileAction => 'تبديل الملف الشخصي';

  @override
  String profileRecover(String name) {
    return 'استعادة $name';
  }

  @override
  String get profileAvailableDeviceOnly => 'متاح على هذا الجهاز فقط';

  @override
  String get profileLockedProfile => 'ملف شخصي مقفل';

  @override
  String profileSelectProfile(String name) {
    return 'تحديد الملف الشخصي $name';
  }

  @override
  String profileEditNamed(String name) {
    return 'تعديل $name';
  }

  @override
  String profileDeleteNamed(String name) {
    return 'حذف $name';
  }

  @override
  String get profileDefaultProfile => 'الملف الشخصي الافتراضي';

  @override
  String get profileLockSaveRecoveryCode => 'احفظ رمز الاسترداد';

  @override
  String get profileLockRecoveryCodePrivateBody =>
      'حافظ على سرية هذا الرمز. ستحتاجه إذا نسيت رقم PIN لهذا الملف الشخصي. تغيير رقم PIN يستبدل هذا الرمز.';

  @override
  String get profileLockSavedIt => 'لقد حفظته';

  @override
  String profileLockDigitsEntered(int count) {
    return 'تم إدخال $count أرقام';
  }

  @override
  String get profileLockBackspace => 'مسافة للخلف';

  @override
  String get profileLockEnter46DigitPin => 'أدخل رقم PIN من 4 أو 6 أرقام.';

  @override
  String get profileLockPreviousPinBody =>
      'إذا كان هذا الجهاز يستخدم رقم PIN مختلفًا قبل المزامنة، فأدخل رقم PIN السابق أيضًا.';

  @override
  String get profileLockPreviousPinHint => 'رقم PIN السابق على هذا الجهاز';

  @override
  String get profileLockForgotPin => 'نسيت رقم PIN؟';

  @override
  String get profileLockEnterCurrentPin => 'أدخل رقم PIN الحالي.';

  @override
  String profileLockEnterAllDigits(int length) {
    return 'أدخل جميع الأرقام الـ$length.';
  }

  @override
  String get profileLockChoose46DigitPin => 'اختر رقم PIN من 4 أو 6 أرقام.';

  @override
  String get profileLockRemoveTitle => 'إزالة قفل الملف الشخصي';

  @override
  String get profileLockEnableFingerprint => 'تفعيل بصمة الإصبع';

  @override
  String get profileLockCurrentPin => 'رقم PIN الحالي';

  @override
  String get profileLockEnterNewPin => 'أدخل رقم PIN جديدًا';

  @override
  String get profileLockChooseNew46DigitPin =>
      'اختر رقم PIN جديدًا من 4 أو 6 أرقام';

  @override
  String get profileLockUseFingerprintOnPhone =>
      'استخدام بصمة الإصبع على هذا الهاتف';

  @override
  String get profileLockFingerprintBody =>
      'سيظل رقم PIN يعمل. تحتفظ الأجهزة الأخرى بإعداداتها الخاصة.';

  @override
  String get profileLockChoosePinLength => 'اختر طول رقم PIN';

  @override
  String profileLockDigitsCount(int length) {
    return '$length أرقام';
  }

  @override
  String get profileLockUseKeypad => 'استخدام لوحة مفاتيح PIN';

  @override
  String get profileLockUseLegacyPin => 'استخدام رقم PIN القديم';

  @override
  String get profileLockEditCurrentPin => 'تحرير رقم PIN الحالي';

  @override
  String get profileLockChangePinLength => 'تغيير طول رقم PIN';

  @override
  String get profileLockRecoverTitle => 'استرداد رقم PIN للملف الشخصي';

  @override
  String get profileLockRecoverBody =>
      'استخدم رمز الاسترداد السري المحفوظ عند تعيين رقم PIN لهذا الملف الشخصي.';

  @override
  String get profileLockRecoveryCodeHint => 'رمز الاسترداد';

  @override
  String get profileLockNewPinHint => 'رقم PIN جديد (4 أو 6 أرقام)';

  @override
  String get profileLockResetPin => 'إعادة تعيين رقم PIN';

  @override
  String get accountExportTitle => 'تصدير بياناتي';

  @override
  String get accountExportBody =>
      'ينشئ ملف JSON يحتوي على حسابك وملفاتك الشخصية ومكتبتك وسجلك وإعداداتك وإشعاراتك. لا تُضمَّن كلمات المرور أو الرموز أو الأسرار أبدًا. يُستبعد إعداد المصادر لأنه قد يحتوي على بيانات اعتماد — استخدم النسخ الاحتياطي والاستعادة لذلك.';

  @override
  String get accountExportUnavailable =>
      'التصدير غير متاح الآن. لم يُصدَّر شيء.';

  @override
  String get accountExportShareSubject => 'تصدير بيانات Hutatsu';

  @override
  String get accountExportShareFailed => 'تعذّرت مشاركة ملف التصدير.';

  @override
  String get accountDeleted => 'تم حذف حسابك.';

  @override
  String get accountDeleteReauthFailed =>
      'فشلت إعادة المصادقة. لم يُحذف حسابك.';

  @override
  String get accountDeleteServerUnavailable =>
      'حذف الحساب غير متاح على الخادم بعد. لم يُحذف حسابك.';

  @override
  String get accountDeleteServerFailed =>
      'تعذّر على الخادم حذف حسابك. لم يُحذف — حاول مرة أخرى لاحقًا.';

  @override
  String get accountDeleteMfaUnknown =>
      'تعذّر التحقق من حالة العاملين. لم يُحذف حسابك.';

  @override
  String get accountDeleteUnavailableProfile =>
      'الحذف غير متاح في هذا الملف الشخصي أو الوضع. لم يُحذف حسابك.';

  @override
  String get accountDeleteTitle => 'حذف الحساب';

  @override
  String accountDeleteBody(String email) {
    return 'يحذف هذا حساب Hutatsu الخاص بك ($email) نهائيًا، وجميع الملفات الشخصية والمكتبة والسجل وبيانات السحابة، ويزيل هذا الحساب من هذا الجهاز. لا يمكن التراجع عن هذا. صدّر بياناتك أولًا إذا أردت نسخة.';
  }

  @override
  String get accountDeleteTypeEmail => 'اكتب بريدك الإلكتروني للتأكيد';

  @override
  String get accountDeleteTwoFactorCode => 'رمز العاملين';

  @override
  String get accountDeleteMfaUnavailable =>
      'تعذّر التحقق من حالة العاملين، لذا الحذف غير متاح الآن. لم يُحذف حسابك.';

  @override
  String get accountDeleting => 'جارٍ الحذف…';

  @override
  String get accountDeleteMyAccount => 'حذف حسابي';

  @override
  String get modePresetCinema => 'سينما';

  @override
  String get modePresetSaver => 'توفير';

  @override
  String get modePresetLight => 'خفيف';

  @override
  String modePresetApplyTitle(String name) {
    return 'وضع $name';
  }

  @override
  String get modePresetApplyBody =>
      'تطبيق هذا الإعداد المسبق على جودة التشغيل والتشغيل التلقائي والمقطع الدعائي وإعدادات التخطي؟ يمكن تغيير الصفوف الفردية لاحقًا.';

  @override
  String modePresetApplied(String name) {
    return 'تم تطبيق وضع $name';
  }

  @override
  String get modePresetLocked => 'الإعداد المسبق للوضع مقفل لهذا الملف الشخصي';

  @override
  String get modePresetIncognito =>
      'لا تُحفظ الإعدادات المسبقة في وضع التصفح المتخفي.';

  @override
  String get modePresetSomeLocked =>
      'بعض الإعدادات المسبقة مقفلة لهذا الملف الشخصي.';

  @override
  String get settingsResetSection => 'إعادة تعيين هذا القسم';

  @override
  String get settingsResetSectionTitle => 'إعادة تعيين هذا القسم؟';

  @override
  String get settingsResetSectionDone =>
      'تمت إعادة تعيين القسم إلى الإعدادات الافتراضية';

  @override
  String get settingsResetSectionLocked =>
      'إعادة التعيين مقفلة لهذا الملف الشخصي';

  @override
  String get settingsPluginsSubtitle => 'إضافات تصريحية للمشغل والقارئ والمزيد';

  @override
  String get settingsSourceSetupWizard => 'معالج إعداد المصدر';

  @override
  String get settingsSourceSetupWizardSubtitle =>
      'تثبيت الإضافات وفحص الحالة وترتيب الاحتياطي';

  @override
  String get settingsSourceHealthDashboard => 'لوحة حالة المصادر';

  @override
  String get settingsSourceHealthDashboardSubtitle =>
      'الحالة وزمن الاستجابة وآخر مرة عمل فيها كل مصدر';

  @override
  String get settingsSourceCatalogue => 'كتالوج المصادر';

  @override
  String get hutatsuAccount => 'حساب Hutatsu';

  @override
  String get accountSyncCollectionsSubtitle =>
      'اختر ما تتم مزامنته، أو احذفه من الخادم';

  @override
  String get accountPairTvSubtitle => 'سجّل دخول تلفاز إلى هذا الحساب برمز';

  @override
  String get accountExportSubtitle => 'نسخة JSON من بيانات حسابك، دون أسرار';

  @override
  String get accountDeleteSubtitle => 'احذف الحساب وبيانات السحابة نهائيًا';

  @override
  String get sourcePriorityDeadReason => 'لم يعمل مؤخرًا';

  @override
  String sourcePriorityPlayedTimes(int count) {
    return 'تم تشغيله $count مرة';
  }

  @override
  String get sourcePrioritySlow => 'بطيء';

  @override
  String get sourcePriorityMoveFootnote =>
      'حرّك مصدرًا لإبقائه حيث وضعته. كل ما عداه مرتّب حسب ما نجح معك فعلًا. العنوان المثبّت من شاشة التفاصيل الخاصة به يتجاهل هذه القائمة.';

  @override
  String get sourcePriorityDragFootnote =>
      'اسحب مصدرًا لإبقائه حيث وضعته. كل ما عداه مرتّب حسب ما نجح معك فعلًا. العنوان المثبّت من شاشة التفاصيل الخاصة به يتجاهل هذه القائمة.';

  @override
  String get sourcePriorityTryTopPrefix => 'جرّب أفضل ';

  @override
  String get sourcePrioritySourceSingular => ' مصدر';

  @override
  String get sourcePrioritySourcePlural => ' مصادر';

  @override
  String get sourcePriorityTryFewer => 'جرّب مصادر أقل';

  @override
  String get sourcePriorityTryMore => 'جرّب مصادر أكثر';

  @override
  String get sourcePriorityAutoResolveNote =>
      'يجرّبها Auto Resolve بالترتيب ويتوقف عند أول مصدر لديه العنوان. العدد الأقل يعني أن التشغيل يبدأ أسرع عندما لا يملكه أي مصدر.';

  @override
  String get sourcePriorityUnpinAll => 'إلغاء تثبيت الكل';

  @override
  String get sourcePriorityNoSources => 'لا توجد مصادر مثبّتة';

  @override
  String get sourcePriorityStopsHereMove =>
      'يتوقف Auto Resolve هنا · حرّك واحدًا لأعلى لاستخدامه';

  @override
  String get sourcePriorityStopsHereDrag =>
      'يتوقف Auto Resolve هنا · اسحب واحدًا لأعلى لاستخدامه';

  @override
  String sourcePriorityMoveUp(String name) {
    return 'حرّك $name لأعلى';
  }

  @override
  String sourcePriorityMoveDown(String name) {
    return 'حرّك $name لأسفل';
  }

  @override
  String get authVerificationMisconfigured =>
      'لم يتم تكوين التحقق من تسجيل الدخول بشكل صحيح';

  @override
  String get authLoadSignInOptionsFailed =>
      'تعذر تحميل خيارات تسجيل الدخول. تحقق من اتصالك وحاول مرة أخرى.';

  @override
  String get authCheckEmailConfirm =>
      'تحقق من بريدك الإلكتروني لتأكيد حسابك، ثم سجل الدخول.';

  @override
  String get authTooManyResetEmails =>
      'عدد كبير جدًا من رسائل إعادة التعيين. حاول مرة أخرى لاحقًا.';

  @override
  String get authResetEmailFailed => 'تعذر إرسال رسالة إعادة التعيين';

  @override
  String get authConfirmEmailFirst =>
      'يرجى تأكيد بريدك الإلكتروني أولاً، ثم سجل الدخول.';

  @override
  String get authReconnectNewServer =>
      'تعذر تسجيل الدخول. إذا كانت هذه أول مرة على الخادم الجديد، فأنشئ حسابك مرة أخرى.';

  @override
  String get authAccountMayExist =>
      'قد يكون هناك حساب بهذا البريد الإلكتروني بالفعل. حاول تسجيل الدخول.';

  @override
  String get authChooseStrongerPassword => 'اختر كلمة مرور أقوى.';

  @override
  String get settingsWatchTracking => 'تتبع المشاهدة';

  @override
  String get settingsActivitySharing => 'مشاركة النشاط';

  @override
  String get settingsDiscordPresenceSubtitle => 'اعرض ما تشاهده على Discord';

  @override
  String get contentWarningsTitle => 'تحذيرات المحتوى';

  @override
  String get contentWarningsSubtitle =>
      'بطاقة قصيرة (عنف، ألفاظ بذيئة…) عند بدء فيلم أو مسلسل. يسأل موقعًا مجتمعيًا مجانيًا باستخدام معرّف IMDb للعنوان فقط';

  @override
  String get watchPartyPresenceSubtitle =>
      'أظهرني كمُشاهد في حفلات المشاهدة (معطّل افتراضيًا)';

  @override
  String get discordLoginIncomplete =>
      'تعذّر إكمال تسجيل دخول Discord. حاول مرة أخرى.';

  @override
  String get discordLoginFailed => 'فشل تسجيل دخول Discord';

  @override
  String trackerAutoSyncBlurb(String name) {
    return 'عند بدء أنمي يُعلَّم كقيد المشاهدة، وكل حلقة تنهيها تحدّث العدد، والحالة التي تعيّنها لعنوان تُرسل إلى $name. أنمي فقط.';
  }

  @override
  String get authGifTooLarge =>
      'ملف GIF هذا كبير جدًا لتحسينه بأمان. جرّب ملفًا أصغر.';

  @override
  String get authGifReadFailed => 'تعذّرت قراءة ملف GIF ذلك.';

  @override
  String get readerLeftToRight => 'من اليسار إلى اليمين';

  @override
  String get readerRightToLeft => 'من اليمين إلى اليسار';

  @override
  String get readerFitContain => 'احتواء';

  @override
  String get readerFitWidth => 'العرض';

  @override
  String get readerFitHeight => 'الارتفاع';

  @override
  String get readerFitOriginal => 'الأصلي';

  @override
  String get readerFitSmart => 'ذكي';

  @override
  String get readerColorBlack => 'أسود';

  @override
  String get readerColorWhite => 'أبيض';

  @override
  String get readerColorGray => 'رمادي';

  @override
  String get readerColorSepia => 'سيبيا';

  @override
  String get readerColorDark => 'داكن';

  @override
  String get readerColorPaper => 'ورقي';

  @override
  String get readerFilterGrayscale => 'تدرج رمادي';

  @override
  String get readerFilterInvert => 'عكس';

  @override
  String get readerLandscape => 'أفقي';

  @override
  String get readerFontSerif => 'سيريف';

  @override
  String get authPhotoFromGallery => 'صورة من المعرض';

  @override
  String get authAnimatedGifFile => 'ملف GIF متحرك';

  @override
  String get authAlreadyHaveAccount => 'لديك حساب بالفعل؟';

  @override
  String get authCouldNotRestoreNames =>
      'تعذّرت استعادة الاسمين. تحقق من اتصالك.';

  @override
  String authCouldNotOpenProviderSignIn(String provider) {
    return 'تعذّر فتح تسجيل الدخول عبر $provider. تحقق من اتصالك وحاول مرة أخرى.';
  }

  @override
  String get authCouldNotLoadOtherSignIn =>
      'تعذّر تحميل خيارات تسجيل الدخول الأخرى.';

  @override
  String get authOrContinueWith => 'أو تابع باستخدام';

  @override
  String get authLibraryBackupIncomplete =>
      'النسخ الاحتياطي للمكتبة غير مكتمل. حاول مرة أخرى.';

  @override
  String get authLibrarySyncIncomplete =>
      'مزامنة المكتبة غير مكتملة. حاول مرة أخرى.';

  @override
  String authSessionExpiredReconnect(String account) {
    return 'انتهت جلستك. أدخل كلمة المرور لإعادة توصيل $account ومزامنة مكتبتك.';
  }

  @override
  String get authConnectionReady => 'الاتصال جاهز';

  @override
  String get authCheckingConnection => 'جارٍ التحقق من الاتصال';

  @override
  String get authAllSetWelcomeBack => 'كل شيء جاهز. مرحبًا بعودتك!';

  @override
  String get authCouldntFinishConnecting => 'تعذّر إكمال الاتصال';

  @override
  String get authGettingThingsReady => 'جارٍ تجهيز كل شيء…';

  @override
  String get authSavedDataStillHere =>
      'بياناتك المحفوظة ما تزال هنا. حاول مرة أخرى عندما تكون متصلًا.';

  @override
  String get authAccountListsStay => 'يبقى حسابك وقوائمك معك.';

  @override
  String get authTrackerConnectStartFailed => 'تعذّر البدء. حاول مرة أخرى.';

  @override
  String get authTrackerConnectReadFailed =>
      'تعذّرت قراءة المتعقّب. حاول مرة أخرى.';

  @override
  String get authCompleteSignInFailed =>
      'تعذّر إكمال تسجيل الدخول. احصل على رمز جديد وحاول مرة أخرى.';

  @override
  String get foreignImportUnavailableNoProfile =>
      'غير متاح حتى يتم تحميل ملف شخصي؛ لا يمكن لملفات الضيوف الاستيراد';

  @override
  String get foreignImportUnavailableIncognito =>
      'غير متاح أثناء تشغيل وضع التصفح المتخفي';

  @override
  String get foreignImportSubtitleKidsBlocked =>
      'المعاينة أولاً؛ تبقى الإدخالات الخاصة بالبالغين أو غير المصنفة محظورة في ملفات الأطفال';

  @override
  String get foreignImportSubtitleToggleOff =>
      'المعاينة أولاً؛ تبقى الإدخالات الخاصة بالبالغين أو غير المصنفة محظورة حتى يتم تشغيل مفتاح 18+ في الخصوصية';

  @override
  String get foreignImportSubtitleToggleOn =>
      'المعاينة أولاً؛ يمكن إضافة إدخالات البالغين لأن مفتاح 18+ يعمل';

  @override
  String get backupFileTooLargeToImport => 'هذا الملف كبير جدًا للاستيراد.';

  @override
  String get backupCouldNotReadThatFile => 'تعذرت قراءة هذا الملف.';

  @override
  String get importFromAnotherAppQuestion => 'الاستيراد من تطبيق آخر؟';

  @override
  String get importFromAnotherApp => 'الاستيراد من تطبيق آخر';

  @override
  String get addEntriesLabel => 'إضافة الإدخالات';

  @override
  String foreignImportPreviewCounts(
    int entries,
    int duplicates,
    int invalid,
    int unsupported,
    int blocked,
    int total,
  ) {
    return '$entries إدخال جاهز للإضافة.\n$duplicates مكرر، $invalid غير صالح، $unsupported كتالوج غير مدعوم، $blocked محظور بواسطة بوابة الملف الشخصي من $total تمت رؤيتها.';
  }

  @override
  String get backupProfileChangedPreviewAgain =>
      'تغير الملف الشخصي؛ عاين الملف مرة أخرى.';

  @override
  String get importWasNotApplied => 'لم يتم تطبيق الاستيراد.';

  @override
  String foreignImportAddedReport(int added, int alreadyPresent, int blocked) {
    return 'تمت إضافة $added، موجود مسبقًا $alreadyPresent، محظور $blocked.';
  }

  @override
  String get restoreStremioAddonsFailed =>
      'تعذّرت استعادة إضافات Stremio. تم الاحتفاظ بالإضافات الحالية.';

  @override
  String get restoreSourcesLockedFailed =>
      'يستخدم هذا الملف الشخصي مصادر الملف الشخصي الرئيسي.';

  @override
  String get restoreSubscribedShowFailed => 'عرض مشترك فيه';

  @override
  String get restoreDeletedNotificationFailed => 'إشعار محذوف';

  @override
  String get restoreNotificationFailed => 'إشعار';

  @override
  String get restoreProfileSourceListsFailed => 'قوائم مصادر الملف الشخصي';

  @override
  String restoreSourceReposFailed(String name) {
    return 'مستودعات $name';
  }

  @override
  String restoreSourceRepoFailed(String name, String detail) {
    return 'مستودع $name: $detail';
  }

  @override
  String restoreProviderRepoFailed(String detail) {
    return 'مستودع المزوّد: $detail';
  }

  @override
  String restoreSourceRepositoryFailed(String name, String detail) {
    return 'مستودع $name: $detail';
  }

  @override
  String restoreSourceExtensionFailed(String name, String detail) {
    return 'إضافة $name: $detail';
  }

  @override
  String restoreSourceScraperFailed(String name, String detail) {
    return 'كاشط $name: $detail';
  }

  @override
  String restoreSourceExtensionUnclaimedFailed(String name, String detail) {
    return 'إضافة $name: $detail (لم يطالب هذا الملف الشخصي بهذا المستودع)';
  }

  @override
  String restoreSourcePluginFailed(String name, String detail) {
    return 'مكون $name الإضافي: $detail';
  }

  @override
  String restoreSourceItemFailed(String name, String detail) {
    return 'مصدر $name: $detail';
  }

  @override
  String restoreNovelSourceFailed(String detail) {
    return 'مصدر رواية: $detail';
  }

  @override
  String restoreProviderFailed(String detail) {
    return 'المزوّد: $detail';
  }

  @override
  String restoreSmartCollectionsRefused(int imported, int refused) {
    return 'المجموعات الذكية: تمت استعادة $imported، ورُفض $refused (ملف تعريف آخر أو تالف أو فوق الحد).';
  }

  @override
  String get stremioInstallInvalidUrl => 'عنوان URL للإضافة غير صالح';

  @override
  String get stremioInstallUrlScheme =>
      'يجب أن يبدأ عنوان URL للإضافة بـ http:// أو https://';

  @override
  String get stremioInstallAlreadyInstalled => 'الإضافة مثبتة بالفعل';

  @override
  String get stremioInstallCatalogueUnavailable => 'الكتالوج غير متاح';

  @override
  String get stremioInstallManifestIdentityChanged =>
      'تُبلغ هذه الإضافة الآن عن هوية مختلفة. أعد تكوينها أو أزلها من المصادر.';

  @override
  String get stremioInstallManifestRefreshFailed =>
      'تعذّر تحديث بيان هذه الإضافة.';

  @override
  String get stremioInstallAddonNotInstalled => 'الإضافة غير مثبتة';

  @override
  String get stremioInstallAddonUrlUnavailable => 'عنوان URL للإضافة غير متاح';

  @override
  String get stremioInstallSecureStorageUnavailable => 'التخزين الآمن غير متاح';

  @override
  String get stremioInstallAddonNoLongerAvailable => 'الإضافة لم تعد متاحة';

  @override
  String get stremioInstallCatalogueNoLongerAvailable =>
      'الكتالوج لم يعد متاحًا';

  @override
  String get stremioInstallGenreNoLongerAvailable => 'النوع لم يعد متاحًا';

  @override
  String get stremioInstallAddonChangedWhileLoading =>
      'تغيّرت الإضافة أثناء التحميل';

  @override
  String get stremioInstallTitleUnavailable => 'العنوان غير متاح';

  @override
  String get stremioInstallConfigurationSwitchFailed =>
      'تعذّر تبديل تكوين الإضافة';

  @override
  String get stremioInstallConfigurationChangedRetry =>
      'تغيّر تكوين الإضافة؛ حاول مرة أخرى';

  @override
  String get stremioInstallInvalidConfiguration => 'تكوين الإضافة غير صالح';

  @override
  String get stremioInstallConfigurationSaveFailed => 'تعذّر حفظ تكوين الإضافة';

  @override
  String get stremioInstallRequestFailed => 'فشل طلب الإضافة';

  @override
  String get novelTranslationTitle => 'ترجمة الرواية';

  @override
  String get novelTranslationChapterAction => 'ترجمة الفصل';

  @override
  String get novelTranslationSelectionAction => 'ترجمة التحديد';

  @override
  String get novelTranslationNoTargetLanguage =>
      'اختر لغة الهدف أولاً من إعدادات الترجمة.';

  @override
  String get novelTranslationSurfaceDisabled =>
      'ترجمة الرواية متوقفة في إعدادات الترجمة.';

  @override
  String get novelTranslationEmptyText => 'لا يوجد نص للترجمة.';

  @override
  String get novelTranslationProviderError =>
      'لم يتمكن المزود من ترجمة هذا النص. تحقق من الاتصال وإعدادات المزود.';

  @override
  String get novelTranslationTruncated =>
      'تُرجم بداية هذا الفصل فقط لأنه طويل جدًا.';

  @override
  String get translationSection => 'الترجمة';

  @override
  String get translationSourceLanguage => 'لغة المصدر';

  @override
  String get translationTargetLanguage => 'لغة الهدف';

  @override
  String get translationProvider => 'المزود عبر الإنترنت';

  @override
  String get translationInvalidInstanceUrl =>
      'أدخل عنوان URL صالحًا للمثيل (https://…) أو اتركه فارغًا.';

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
      'ينطبق على هذا المصدر فقط، لكل ملف شخصي على هذا الجهاز. إعادة التعيين تعيد الإعدادات الافتراضية للمصدر.';

  @override
  String get sourcePrefsScope =>
      'يخزّنه هذا المصدر نفسه ويشترك فيه كل ملف شخصي على هذا الجهاز.';

  @override
  String get couldNotLoadSourceSettings =>
      'تعذّر تحميل إعدادات هذا المصدر. تأكد من تفعيل المصدر ثم حاول مجددًا.';

  @override
  String get sourceSettingsSaveFailed =>
      'تعذّر حفظ إعدادات هذا المصدر. حاول مجددًا.';

  @override
  String get sourceSettingsCheckFailed =>
      'تعذّر التحقق من إعدادات هذا المصدر. انقر للمحاولة مجددًا.';

  @override
  String nSelected(int count) {
    return '$count محدد';
  }

  @override
  String get linkCopied => 'تم نسخ الرابط';

  @override
  String get shareIncognitoWarning =>
      'وضع التخفي يعمل — هذا الرابط يغادر التطبيق رغم ذلك.';

  @override
  String bulkMarkAborted(int count) {
    return 'توقف في المنتصف — تغيّر الملف الشخصي، تم وضع علامة على $count';
  }
}
