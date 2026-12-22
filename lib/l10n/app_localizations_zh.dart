// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get metadataSources => '元数据来源';

  @override
  String get metadataCover => '海报';

  @override
  String metadataConflict(String field) {
    return '来源不一致：$field';
  }

  @override
  String metadataUnknown(String fields) {
    return '尚不清楚：$fields';
  }

  @override
  String get cancel => '取消';

  @override
  String get ok => '好的';

  @override
  String get save => '保存';

  @override
  String get close => '关闭';

  @override
  String get retry => '重试';

  @override
  String get search => '搜索';

  @override
  String get gifPickerTitle => '选择 GIF';

  @override
  String get gifPickerSearchHint => '搜索 KLIPY';

  @override
  String get gifPickerUnavailable => 'GIF 搜索暂时不可用。';

  @override
  String get gifPickerSignIn => '登录后搜索 GIF。';

  @override
  String get gifPickerLoadFailed => '无法加载 GIF，请检查网络连接。';

  @override
  String get gifPickerSearchPrompt => '搜索 GIF';

  @override
  String get gifPickerNoResults => '未找到 GIF';

  @override
  String get gifPickerSelect => '选择 GIF';

  @override
  String gifPickerSelectTitle(String title) {
    return '选择 $title';
  }

  @override
  String get gifPickerPoweredBy => 'Powered by KLIPY';

  @override
  String get off => '关';

  @override
  String get on => '开';

  @override
  String get done => '完成';

  @override
  String get next => '下一步';

  @override
  String get back => '返回';

  @override
  String get bootStageFirebase => 'Firebase';

  @override
  String get bootStageAppleTv => 'Apple TV';

  @override
  String get bootStageOfflineProbe => '连接检查';

  @override
  String get bootStageMediaKit => '媒体播放器';

  @override
  String get bootStageHive => '本地存储';

  @override
  String get bootStageSupabase => '云同步';

  @override
  String get bootStageStarting => '正在启动…';

  @override
  String bootStageFailed(String stage) {
    return '无法启动$stage';
  }

  @override
  String get bootContinue => '继续';

  @override
  String bootRetryWithCount(int count) {
    return '重试（还剩 $count 次）';
  }

  @override
  String bootFallbackNote(String stage) {
    return '将在没有$stage的情况下继续 — 会在后台重试。';
  }

  @override
  String bootFallbackNoteGeneric(String stage) {
    return '将在没有$stage的情况下继续。';
  }

  @override
  String get edit => '编辑';

  @override
  String get delete => '删除';

  @override
  String get share => '分享';

  @override
  String get copy => '复制';

  @override
  String get play => '播放';

  @override
  String get pause => '暂停';

  @override
  String get yes => '是';

  @override
  String get no => '不';

  @override
  String get all => '全部';

  @override
  String get none => '无';

  @override
  String get auto => '汽车';

  @override
  String get add => '添加';

  @override
  String get remove => '移除';

  @override
  String get install => '安装';

  @override
  String get uninstall => '卸载';

  @override
  String get reset => '重置';

  @override
  String get clear => '清除';

  @override
  String get resume => '继续';

  @override
  String get download => '下载';

  @override
  String get update => '更新';

  @override
  String get apply => '应用';

  @override
  String get enable => '启用';

  @override
  String get create => '创建';

  @override
  String get rename => '重命名';

  @override
  String get move => '移动';

  @override
  String get join => '加入';

  @override
  String get leave => '退出';

  @override
  String get skip => '跳过';

  @override
  String get later => '稍后';

  @override
  String get dismiss => '忽略';

  @override
  String get dragDownToDismiss => 'Drag down to dismiss';

  @override
  String get releaseToDismiss => 'Release to dismiss';

  @override
  String get refresh => '刷新';

  @override
  String get more => '更多';

  @override
  String get info => '信息';

  @override
  String get filter => '筛选';

  @override
  String get bookmarked => 'Bookmarked';

  @override
  String get bookmarkChapter => 'Bookmark chapter';

  @override
  String get removeChapterBookmark => 'Remove chapter bookmark';

  @override
  String get noBookmarkedChapters => 'No bookmarked chapters';

  @override
  String get connect => '连接';

  @override
  String get disconnect => '断开';

  @override
  String get signIn => '登录';

  @override
  String get logOut => '退出登录';

  @override
  String get tryAgain => '再试一次';

  @override
  String get showDetails => '显示详情';

  @override
  String get hideDetails => '隐藏详情';

  @override
  String get notNow => '暂不';

  @override
  String get change => '更改';

  @override
  String get go => '前往';

  @override
  String get read => '阅读';

  @override
  String get web => '网页';

  @override
  String get live => '居住';

  @override
  String get sub => '子';

  @override
  String get dub => '配音';

  @override
  String get nsfw => 'NSFW';

  @override
  String get system => '系统';

  @override
  String get custom => '自定义';

  @override
  String get customRange => 'Custom range';

  @override
  String get defaultLabel => '默认';

  @override
  String get selected => '已选';

  @override
  String get loading => '加载中…';

  @override
  String get searching => '搜索中';

  @override
  String get searchingEllipsis => '搜索中…';

  @override
  String get downloading => '下载中…';

  @override
  String get updating => '更新中…';

  @override
  String get testing => '测试中…';

  @override
  String get searchOk => 'Search OK';

  @override
  String get working => '正常';

  @override
  String get dead => '失效';

  @override
  String get error => '错误';

  @override
  String get appLanguage => '应用语言';

  @override
  String get appLanguageSubtitle => '界面语言';

  @override
  String get appLanguageSystem => '系统（自动）';

  @override
  String appLanguageSystemSubtitle(String name) {
    return '系统（$name）';
  }

  @override
  String get appLanguageKeywords =>
      '语言 区域 翻译 i18n 界面 日语 中文 西班牙语 德语 法语 意大利语 language locale translation japanese chinese spanish german french italian';

  @override
  String get settingsTitle => '设置';

  @override
  String get settingsSearchHint => '搜索设置';

  @override
  String settingsNoMatch(String query) {
    return '没有与“$query”匹配的设置';
  }

  @override
  String get settingsSectionAccount => '账号与同步';

  @override
  String get settingsSectionSources => '来源';

  @override
  String get settingsSectionPlayback => '播放';

  @override
  String get settingsSectionReading => '阅读';

  @override
  String get settingsSectionHistory => '历史';

  @override
  String get settingsSectionDownloads => '下载';

  @override
  String get settingsSectionInterface => '界面';

  @override
  String get settingsSectionNotifications => '通知';

  @override
  String get settingsSectionAdvanced => '高级';

  @override
  String get settingsSectionAbout => '关于';

  @override
  String get settingsSectionAccountSummary => '追番、Discord、备份、同步';

  @override
  String get settingsSectionSourcesSummary => '扩展、当前来源、更新';

  @override
  String get settingsSectionPlaybackSummary => '画质、自动播放、速度';

  @override
  String get settingsSectionReadingSummary => '漫画与小说阅读默认项';

  @override
  String get settingsSectionHistorySummary => '看过的作品';

  @override
  String get settingsSectionDownloadsSummary => '下载、存储、种子';

  @override
  String get settingsSectionInterfaceSummary => '外观、语言、搜索布局';

  @override
  String get settingsSectionNotificationsSummary => '新剧集提醒';

  @override
  String get settingsSectionAdvancedSummary => 'DNS、隐私、日志';

  @override
  String get settingsSectionAboutSummary => '更新、支持、版本';

  @override
  String get couldNotExportLogs => '无法导出日志';

  @override
  String get logsShareSubject => 'Hutatsu 日志';

  @override
  String get signInSubtitle => '同步列表、历史和继续观看';

  @override
  String get signInSubtitleTv => '同步列表和继续观看';

  @override
  String get connections => '关联账号';

  @override
  String get discord => '不和谐';

  @override
  String get discordSubtitle => 'Rich Presence — 显示正在观看';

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
  String get watchParty => '一起看';

  @override
  String get watchPartySubtitle => '创建或加入好友一起看房间';

  @override
  String get signInToWatchTogether => '登录后一起观看';

  @override
  String get syncLibraryToCloud => '将库同步到云端';

  @override
  String get syncLibraryToCloudSubtitle => '将历史和列表重新上传到此账号';

  @override
  String get signInFirst => '请先登录';

  @override
  String get reconnectToSyncLibrary => '请重新连接以同步资料库。';

  @override
  String get syncingLibraryToCloud => '正在将库同步到云端…';

  @override
  String get backupAndRestore => '备份与还原';

  @override
  String get backupAndRestoreSubtitle => '保存来源、列表和设置';

  @override
  String get providers => '扩展';

  @override
  String providersEnabledCount(int count) {
    return '已启用 $count 个';
  }

  @override
  String get activeSource => '当前来源';

  @override
  String get streamingServices => 'Streaming Services';

  @override
  String get streamingServicesSubtitle =>
      'Browse what each service carries where you are';

  @override
  String get streamingServicesEmpty => 'No services listed for this country';

  @override
  String get streamingServicesMetadataNote =>
      'Browsing only — titles still play through your own sources';

  @override
  String get pinAsHomeRow => 'Pin as home row';

  @override
  String get unpinHomeRow => 'Unpin';

  @override
  String pinLimitReached(int count) {
    return 'You can pin up to $count services';
  }

  @override
  String get streamingRegion => 'Streaming region';

  @override
  String get streamingRegionSubtitle => 'Which country\'s catalogue to show';

  @override
  String get sourceHealth => '来源状态';

  @override
  String get sourceHealthSubtitle => '测试哪些来源可用';

  @override
  String get sourceUpdates => '来源更新';

  @override
  String get sourceUpdatesSubtitle => '已安装来源有更新时通知';

  @override
  String get autoUpdateExtensions => '自动更新扩展';

  @override
  String get autoUpdateExtensionsSubtitle => '启动时自动更新已安装来源';

  @override
  String get playback => '播放';

  @override
  String get playbackSubtitle => '画质、自动播放、速度';

  @override
  String get reader => '阅读器';

  @override
  String get readerSubtitle => '漫画与小说阅读默认项';

  @override
  String get history => '历史';

  @override
  String get historySubtitle => '看过的作品';

  @override
  String get downloads => '下载';

  @override
  String get downloadsSubtitle => '管理已下载的剧集';

  @override
  String get downloadsSubtitleTv => '离线观看';

  @override
  String get storage => '存储';

  @override
  String get storageSubtitle => '管理应用占用空间';

  @override
  String get torrents => '种子';

  @override
  String get torrentsSubtitle => '串流与流量设置';

  @override
  String get appearance => '外观';

  @override
  String get appearanceSubtitle => '强调色、海报角标';

  @override
  String get searchLayout => '搜索布局';

  @override
  String get searchLayoutSubtitle => '跨来源结果的展示方式';

  @override
  String get searchLayoutBlurb => '跨来源结果的展示方式。纵向＝每个来源一个网格；横向＝每个来源一行可滚动列表。';

  @override
  String get searchLayoutVertical => '纵向（网格）';

  @override
  String get searchLayoutHorizontal => '横向（行）';

  @override
  String get batchDownloadStyle => '批量下载样式';

  @override
  String get batchDownloadStyleSubtitle => '多集下载面板的外观';

  @override
  String get batchDownloadStyleBlurb => '下载整季时显示的面板。下载内容完全相同，只是选择界面不同。';

  @override
  String get batchDownloadClassic => '经典';

  @override
  String get batchDownloadClassicBlurb => '带每集缩略图网格的完整面板。';

  @override
  String get batchDownloadMinimal => '最小';

  @override
  String get batchDownloadMinimalBlurb => '用数字滚轮选择要下载的集数。';

  @override
  String get notifications => '通知';

  @override
  String get notificationsSubtitle => '已订阅作品的新剧集提醒';

  @override
  String get dns => 'DNS';

  @override
  String get dnsSubtitle => '绕过 CS 来源的 ISP 封锁';

  @override
  String get dnsBlurb => '用于 CloudStream 来源的加密 DNS，有助于绕过 ISP 封锁。关＝使用普通连接。';

  @override
  String get dnsOffTvSubtitle => '关 · 绕过 CS 来源的 ISP 封锁';

  @override
  String get privacy => '隐私';

  @override
  String get privacySubtitle => 'NSFW 来源';

  @override
  String get shareLogs => '分享日志';

  @override
  String get shareLogsSubtitle => '发送诊断日志以协助排查问题';

  @override
  String get sendingReport => 'Sending report…';

  @override
  String get reportSent => 'Report sent';

  @override
  String reportSentBody(String ref) {
    return 'Thanks. If you tell us what happened, quote this code: $ref';
  }

  @override
  String get about => '关于';

  @override
  String versionLabel(String version) {
    return 'v$version';
  }

  @override
  String get contributors => '贡献者';

  @override
  String get website => '网站';

  @override
  String get communityChat => '社区聊天';

  @override
  String get joinTheServer => '加入服务器';

  @override
  String get viewTheSourceCode => '查看源代码';

  @override
  String get howItWorks => '使用方法';

  @override
  String get howItWorksSubtitle => '新用户快速指南';

  @override
  String get checkForUpdates => '检查更新';

  @override
  String get checkForUpdatesSubtitle => '从 GitHub 获取最新版本';

  @override
  String get checkingForUpdates => '正在检查更新…';

  @override
  String get betaUpdates => '测试版更新';

  @override
  String get betaUpdatesSubtitle => '提前获取预发布版本 — 可能不稳定';

  @override
  String get supportTheApp => '支持应用';

  @override
  String get buyMeACoffee => '请我喝杯咖啡';

  @override
  String get leadDeveloper => '首席开发者';

  @override
  String get addCloudStreamRepository => '添加 CloudStream 仓库';

  @override
  String get installCloudStreamSources => '安装 CloudStream 来源';

  @override
  String get connectionsTvSubtitle => 'AniList、MyAnimeList、Simkl';

  @override
  String get profile => '个人资料';

  @override
  String get profileLock => '个人资料锁';

  @override
  String get profileLockSubtitle => '打开此个人资料前要求输入 PIN';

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
  String get changeProfile => '切换个人资料？';

  @override
  String get chooseWhoIsWatching => '选择观看者。';

  @override
  String get home => '首页';

  @override
  String get myList => '我的列表';

  @override
  String get forYou => '为你';

  @override
  String get browseTab => '浏览';

  @override
  String get explore => 'Explore';

  @override
  String get menu => 'Menu';

  @override
  String get schedule => '日程';

  @override
  String get scheduleExportIcs => '导出日历 (.ics)';

  @override
  String get scheduleExportIcsBlocked => '儿童档案、无痕模式或档案加载完成前无法导出日历。';

  @override
  String get scheduleExportIcsEmpty => '暂无即将到来的内容可导出。';

  @override
  String get scheduleExportIcsFailed => '日历导出失败。';

  @override
  String get scheduleExportBlocked => '为保护此个人资料的隐私，日历导出目前不可用。';

  @override
  String get scheduleExportEmpty => '暂无可导出的已关注剧集。';

  @override
  String get pressBackAgainToExit => '再按一次返回键退出';

  @override
  String get pressBackAgainToExitTv => '再按一次返回退出';

  @override
  String get selectSource => '选择来源';

  @override
  String get accentWallpaper => '壁纸';

  @override
  String get accentCoral => '珊瑚';

  @override
  String get accentBlue => '蓝色';

  @override
  String get accentViolet => '紫色';

  @override
  String get accentEmerald => '翠绿';

  @override
  String get accentAmber => '琥珀';

  @override
  String get accentRose => '玫瑰';

  @override
  String get accentCyan => '青色';

  @override
  String get accentCrimson => '深红';

  @override
  String get shaderOff => '关';

  @override
  String get shaderOffDesc => '不增强';

  @override
  String get shaderSharpen => '锐化';

  @override
  String get shaderSharpenDesc => '恢复细节 — 适合清晰片源';

  @override
  String get shaderDeblur => '去模糊';

  @override
  String get shaderDeblurDesc => '柔和还原 — 适合模糊片源';

  @override
  String get shaderDenoise => '降噪';

  @override
  String get shaderDenoiseDesc => '去除噪点 — 适合压缩片源';

  @override
  String get shaderTierHigh => '高端 GPU';

  @override
  String get shaderTierHighDesc => '较重的 VL 超分 + HQ 缩放 — 需要强劲 GPU';

  @override
  String get shaderTierMid => '中端 GPU';

  @override
  String get shaderTierMidDesc => '轻度超分 + 去色带 — 多数手机可流畅运行';

  @override
  String get playerInfoResolution => '分辨率';

  @override
  String get playerInfoSource => '来源';

  @override
  String get playerInfoQuality => '画质';

  @override
  String get playerInfoVideoCodec => '视频编码';

  @override
  String get playerInfoAudioCodec => '音频编码';

  @override
  String get playerInfoFrameRate => '帧率';

  @override
  String get playerInfoVideoBitrate => '视频比特率';

  @override
  String get playerInfoBuffer => '缓冲';

  @override
  String get playerInfoDroppedFrames => '丢帧';

  @override
  String get playerInfoDecoder => '解码器';

  @override
  String get playerInfoSpeed => '速度';

  @override
  String get playerInfoAudioTrack => '音轨';

  @override
  String get playerInfoSubtitleTrack => '字幕轨';

  @override
  String get playerInfoAudioBoost => '音频增强';

  @override
  String get statusPlanToWatch => '计划观看';

  @override
  String get statusWatching => '正在观看';

  @override
  String get statusCompleted => '已看完';

  @override
  String get statusPaused => '已暂停';

  @override
  String get statusDropped => '已放弃';

  @override
  String get statusPlanning => '计划中';

  @override
  String get statusReading => '正在阅读';

  @override
  String get statusPlanToRead => '计划阅读';

  @override
  String providerHavingAMoment(String name) {
    return '$name 需要缓一缓';
  }

  @override
  String get providerHavingAMomentBody => '现在没有响应。稍等片刻，或在设置中切换元数据提供方。';

  @override
  String sourceNotAnswering(String name) {
    return '$name 没有响应';
  }

  @override
  String get sourceNotAnsweringBody => '可能已宕机或拒绝请求。请重试，或在顶部切换其他来源。';

  @override
  String providerNeedsBreather(String name) {
    return '$name 需要喘口气';
  }

  @override
  String providerNeedsBreatherBody(int seconds) {
    return '我们请求得有点频繁。请在 $seconds 秒后重试。';
  }

  @override
  String get showingWhatWeHave => '可能已宕机，或被你的网络拦截。这是我们已经拿到的内容。';

  @override
  String get titleLanguage => '标题语言';

  @override
  String get titleLanguageSubtitle => 'AniList 标题的显示方式';

  @override
  String get titleLanguageNative => '原文';

  @override
  String get homeRowsLayout => '正在编辑';

  @override
  String get homeRows => '自定义主页';

  @override
  String get homeRowsSubtitle => '选择主页上显示的内容';

  @override
  String get homeRowsFromYourLists => '来自你的列表';

  @override
  String get homeRowsDiscover => '发现';

  @override
  String get homeRowsHelp => '拖动可重新排序。关闭开关即可隐藏该行。';

  @override
  String homeRowTrackerContinue(String tracker) {
    return '在$tracker上继续';
  }

  @override
  String get trackerCaughtUp => '已追平';

  @override
  String get homeRowNewEpisodes => '新集数';

  @override
  String get modeStreaming => '流媒体';

  @override
  String get modeManga => '漫画';

  @override
  String get modeNovel => '小说';

  @override
  String get relativeToday => '今天';

  @override
  String get relativeYesterday => '昨天';

  @override
  String relativeDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 天前',
      one: '$count 天前',
    );
    return '$_temp0';
  }

  @override
  String relativeWeeksAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 周前',
      one: '$count 周前',
    );
    return '$_temp0';
  }

  @override
  String relativeMonthsAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个月前',
      one: '$count 个月前',
    );
    return '$_temp0';
  }

  @override
  String relativeYearsAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 年前',
      one: '$count 年前',
    );
    return '$_temp0';
  }

  @override
  String get bootErrorTitle => 'Hutatsu 未能完成启动';

  @override
  String get bootErrorBody => '此设备上保存的数据导致无法打开。内容没有丢失 — 账号和已同步到云端的数据都是安全的。';

  @override
  String get resetAppData => '重置应用数据';

  @override
  String get resetAppDataTitle => '要重置应用数据吗？';

  @override
  String get resetAppDataBody =>
      '这将清除 Hutatsu 在此设备上保存的数据，以便重新启动。\n\n不会改动你的账号和已同步到云端的内容 — 重新登录后资料库就会回来。';

  @override
  String get resetAppDataDone => '请完全关闭 Hutatsu 后再打开。';

  @override
  String get detailsCopied => '已复制详情 — 发给我们即可';

  @override
  String get copyDetails => '复制详情';

  @override
  String get goodToHaveYouHere => '很高兴你来了。';

  @override
  String get onboardingIntro => '动画、漫画和小说 — 都在一个应用里，按你的方式设置。';

  @override
  String get youChooseWhatsInside => '内容由你决定';

  @override
  String get addTheSourcesYouWant => '添加想用的来源 — 方法如下。';

  @override
  String get openProviders => '打开扩展';

  @override
  String get pickStreamingMangaOrNovels => '选择在线观看、漫画或小说';

  @override
  String get pasteInARepositoryLink => '粘贴仓库链接';

  @override
  String get browseAndGrab => '浏览并挑选喜欢的';

  @override
  String get readyWhenYouAre => '准备好了就开始。';

  @override
  String get addSourcesNow => '现在添加来源';

  @override
  String get illDoItLater => '稍后再说';

  @override
  String get howToUseTheApp => '如何使用应用';

  @override
  String get aFewTapsToAnything => '点几下就能开始。';

  @override
  String get findSomething => '找点东西';

  @override
  String get watchIt => '观看';

  @override
  String get ifItWontLoad => '加载不出来时';

  @override
  String get saveForOffline => '保存以便离线观看';

  @override
  String get commonQuestions => '常见问题';

  @override
  String get noCommunityContributorsYet => '还没有社区贡献者。';

  @override
  String get paged => '分页';

  @override
  String get vertical => '垂直的';

  @override
  String get tapZonesReset => '已重置点按区域';

  @override
  String get noUPIAppFoundUPIIDCopiedPasteItInYourUPIApp =>
      '未找到 UPI 应用 — 已复制 UPI ID，请粘贴到你的 UPI 应用中';

  @override
  String get donateWithPayPal => '通过 PayPal 捐赠';

  @override
  String get payViaUPI => '通过 UPI 支付';

  @override
  String get copyUPIID => '复制 UPI ID';

  @override
  String get readingMode => '阅读模式';

  @override
  String get fit => '适应';

  @override
  String get paperPageTurn => 'Paper turn (single-page only)';

  @override
  String get background => '背景';

  @override
  String get colourFilter => '颜色滤镜';

  @override
  String get orientationLock => '锁定方向';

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
  String get doublePageLandscape => '双页（横屏）';

  @override
  String get pairFacingPagesInALandscapeSpread => '横屏时将相对页配对成跨页';

  @override
  String get cropBorders => '裁剪边距';

  @override
  String get trimNearUniformEdgeMarginsFromAPage => '裁掉页面边缘接近均匀的空白';

  @override
  String get preloadPages => '预加载页面';

  @override
  String get showPageNumber => 'Show page number';

  @override
  String get keepScreenOn => '保持屏幕常亮';

  @override
  String get readerFullscreen => 'Fullscreen';

  @override
  String get tapZones => '点按区域';

  @override
  String get whatTappingEachPartOfThePageDoes => '点击页面各区域时的作用';

  @override
  String get font => '字体';

  @override
  String get addFont => '添加字体';

  @override
  String get couldntAddFont => '无法添加该字体';

  @override
  String get theme => '主题';

  @override
  String get fontSize => '字号';

  @override
  String get lineHeight => '行高';

  @override
  String get margin => '边距';

  @override
  String get justifyText => '两端对齐';

  @override
  String get textDirection => '文字方向';

  @override
  String get paragraphSpacing => '段落间距';

  @override
  String get paginated => '分页';

  @override
  String get bookStylePagesInsteadOfAContinuousScroll => '像翻书一样分页，而不是连续滚动';

  @override
  String get enableNSFWSources => '要启用 NSFW 来源吗？';

  @override
  String get showNSFWAniyomiSources => '要显示 NSFW 的 Aniyomi 来源吗？';

  @override
  String get incognitoMode => '无痕模式';

  @override
  String get pauseHistoryTrackingDiscordPresence => '暂停历史、追番和 Discord 状态';

  @override
  String get enableNSFWSources2 => '启用 NSFW 来源';

  @override
  String get showSourcesMarked18 => '显示标为 18+ 的来源';

  @override
  String get showNSFWSources => '显示 NSFW 来源';

  @override
  String get adultAniyomiExtensions => '成人向 Aniyomi 扩展';

  @override
  String get opensubtitlesAPIKey => 'OpenSubtitles API 密钥';

  @override
  String get pasteYourKey => '粘贴密钥';

  @override
  String get createAFreeKeyAtOpensubtitlesComConsumers =>
      '在 opensubtitles.com → Consumers 免费创建密钥。';

  @override
  String get shaderDownloadFailedCheckNetwork => '着色器下载失败 — 请检查网络';

  @override
  String get anime4kEnhancement => 'Anime4K 增强';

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
  String get anime4kGPUTier => 'Anime4K GPU 档位';

  @override
  String get cacheCleared => '已清除缓存';

  @override
  String get videoBufferSize => '视频缓冲大小';

  @override
  String get videoBufferLength => '视频缓冲时长';

  @override
  String get playerInfoOverlay => '播放器信息浮层';

  @override
  String get defaultQuality => '默认画质';

  @override
  String get videoDecoder => '视频解码器';

  @override
  String get videoRenderer => '视频渲染器';

  @override
  String get defaultAudio => '默认音轨';

  @override
  String get defaultSpeed => '默认速度';

  @override
  String get doubleTapSkip => '双击跳转';

  @override
  String get closeConfirmation => '关闭确认';

  @override
  String get megaskipDuration => 'MegaSkip 时长';

  @override
  String get defaultPlayer => '默认播放器';

  @override
  String get defaultAudioAnimeSubDub => '默认音轨（动画字幕/配音）';

  @override
  String get builtIn => '内置';

  @override
  String get playerControls => '播放器控件';

  @override
  String get reorderOrHideTheButtonsOnThePlayerBar => '重新排序或隐藏播放栏按钮';

  @override
  String get resumePlayback => '继续播放';

  @override
  String get continueFromWhereYouLeftOff => '从上次停下的地方继续';

  @override
  String get askBeforeJumping => '跳转前询问';

  @override
  String get autoAddToMyList => '自动加入我的列表';

  @override
  String get addATitleToMyListWhenYouStartWatchingIt => '开始观看时将作品加入我的列表';

  @override
  String get autoTrack => '自动追番';

  @override
  String get confirm => '确认';

  @override
  String get autoplayNextEpisode => '自动播放下一集';

  @override
  String get autoSkipFillerEpisodes => '自动跳过填充集';

  @override
  String get autoplayTrailer => '自动播放预告';

  @override
  String get playATitleSTrailerOnItsDetailPage => '在详情页播放作品预告';

  @override
  String get playTrailersInHD => '以 HD 播放预告';

  @override
  String get skipIntroButton => '跳过片头按钮';

  @override
  String get showSkipOpeningEndingOnAnimeWhenDetected => '检测到时显示跳过片头/片尾';

  @override
  String get autoSkipOpening => '自动跳过 OP';

  @override
  String get jumpPastTheOPOnItsOwnNoTap => '自动跳过 OP，无需点按';

  @override
  String get autoSkipRecap => '自动跳过前情提要';

  @override
  String get jumpPastThePreviouslyOnRecapNoTap => '自动跳过“上次回顾”，无需点按';

  @override
  String get autoSkipEnding => '自动跳过 ED';

  @override
  String get jumpPastTheEDOnItsOwnNoTap => '自动跳过 ED，无需点按';

  @override
  String get megaskipButton => 'MegaSkip 按钮';

  @override
  String get aJumpForwardButtonInThePlayerAnyVideo => '播放器中的快进按钮（任意视频）';

  @override
  String get seekButton => '显示视频快进快退按钮';

  @override
  String get seekButtonDescription => '在播放器中显示快进和快退按钮';

  @override
  String get seekButtonDuration => '快进时长';

  @override
  String get selectSeekButtonDurationDescription => '选择快进按钮的跳转时长';

  @override
  String get nativeTVPlayer => '系统电视播放器';

  @override
  String get tvDecoderMode => 'TV decoder priority';

  @override
  String get tvDecoderHardwareOnly => 'Hardware only';

  @override
  String get tvDecoderHardwareFirst => 'Hardware first (software fallback)';

  @override
  String get tvDecoderSoftwareFirst => 'Software first (hardware fallback)';

  @override
  String get softwareAudioDolbyDTS => '软件音频（Dolby/DTS）';

  @override
  String get seekPreviewOnline => '进度预览（在线）';

  @override
  String get thumbnailsWhileScrubbingStreamsCostsExtraData =>
      '拖动进度时显示缩略图 — 会多用流量';

  @override
  String get inAppMiniPlayer => 'In-app mini-player';

  @override
  String get inAppMiniPlayerSubtitle =>
      'Keep watching while browsing Hutatsu. Pinch to resize.';

  @override
  String get autoPictureInPicture => '自动画中画';

  @override
  String get shrinkToAFloatingWindowWhenYouLeaveTheApp => '离开应用时缩小为浮动窗口';

  @override
  String get showQualityLabel => '显示画质标签';

  @override
  String get plainQualityTextEG1080pOnTheTopBarRight => '顶栏右侧显示画质文字（如 1080p）';

  @override
  String get gestureControls => '手势控制';

  @override
  String get swipeLeftForBrightnessRightForVolume => '左侧滑动调亮度，右侧调音量';

  @override
  String get swipeToSeek => '滑动快进/快退';

  @override
  String get dragLeftOrRightAcrossTheVideoToScrub => '在画面上左右拖动以调整进度';

  @override
  String get holdFor2Speed => '长按 2× 倍速';

  @override
  String get longPressTheVideoToPlayAt2WhileHeld => '长按画面时以 2× 播放';

  @override
  String get clearImageVideoCache => '清除图片和视频缓存';

  @override
  String get styledSubtitlesLibass => '样式字幕（libass）';

  @override
  String get subtitleStyle => '字幕样式';

  @override
  String get requiredForOnlineSubtitleSearch => '在线搜索字幕时需要';

  @override
  String get subtitleLanguage => '字幕语言';

  @override
  String get autoDownloadSubtitles => '自动下载字幕';

  @override
  String get whenTheSourceHasNoSubtitleInYourLanguage => '来源没有你所用语言的字幕时';

  @override
  String get autoTranslateSubtitles => '自动翻译字幕';

  @override
  String get translateToYourLanguageOnPlayWhenTheSourceHasNone =>
      '来源没有字幕时，播放时翻译成你的语言';

  @override
  String get translateSubtitlesTo => '将字幕翻译为';

  @override
  String get pickALanguage => '选择语言';

  @override
  String get customColour => '自定义颜色';

  @override
  String get materialYou => '材料你';

  @override
  String get coloursFromYourWallpaper => '取自壁纸的颜色';

  @override
  String get pureBlackBackground => '纯黑背景';

  @override
  String get trueBlackForOLED => 'OLED 真黑';

  @override
  String get posterBadges => '海报角标';

  @override
  String get qualityAndSubDubBadges => '画质与字幕/配音角标';

  @override
  String get animateLists => '列表动画';

  @override
  String get cardsFadeInAsYouScroll => '滚动时卡片淡入';

  @override
  String get animationStyle => '动画风格';

  @override
  String get turnOffMaterialYouToPickAColourYourself =>
      '关闭 Material You 后可自选颜色';

  @override
  String get removableDrive => '可移动存储';

  @override
  String get chooseFolder => '选择文件夹…';

  @override
  String get resetToDefault => '恢复默认';

  @override
  String get connected => '已连接';

  @override
  String get imageCacheCleared => '已清除图片缓存';

  @override
  String get providerCacheCleared => '已清除扩展缓存';

  @override
  String get clearImageCache => '清除图片缓存';

  @override
  String get clearProviderCache => '清除扩展缓存';

  @override
  String get showTitleE2 => '显示标题 · E2';

  @override
  String get pinned => '已固定';

  @override
  String get exoplayerSpikeDev => 'ExoPlayer 试验（开发）';

  @override
  String get sp0TestSurfaceViewPlaybackSmoothness =>
      'SP0 — 测试 SurfaceView 播放流畅度';

  @override
  String get pasteDiscordToken => '粘贴 Discord 令牌';

  @override
  String get yourDiscordUserToken => '你的 Discord 用户令牌';

  @override
  String get pasteToken => '粘贴令牌';

  @override
  String get useMobileDataForTorrents => '使用移动数据下载种子';

  @override
  String get discordConnected => '已连接 Discord';

  @override
  String get disconnectDiscord => '要断开 Discord 吗？';

  @override
  String get notConfigured => '未配置';

  @override
  String get aDiscordApplicationIDMustBeSetInTheBuildFirst =>
      '必须先在构建中设置 Discord Application ID。';

  @override
  String get richPresence => '丰富的存在感';

  @override
  String get showWhatYouReWatchingOnYourProfile => '在个人资料中显示正在观看的内容';

  @override
  String get signInToLinkYourAccount => '登录以关联账号';

  @override
  String get autoSync => '自动同步';

  @override
  String
  get disconnectingHereOnlySignsThisTrackerOutOnTheTVYourPhoneStaysConnected =>
      '此处断开只会退出电视上的追番账号 — 手机仍保持连接。';

  @override
  String get continueWatching => '继续观看';

  @override
  String get continueReading => '继续阅读';

  @override
  String get seeAll => '查看全部';

  @override
  String get libraryLabel => '资料库';

  @override
  String get sortBy => '排序';

  @override
  String get newEpisodeBadges => 'New episode badges';

  @override
  String get comingSoonShort => 'Soon';

  @override
  String get newCategory => '新分类';

  @override
  String get personaGym => 'Persona、健身房、…';

  @override
  String get deleteCategory => '删除分类';

  @override
  String get yourTitlesStayOnlyTheLabelGoes => '作品会保留 — 只去掉分类名';

  @override
  String get renameCategory => '重命名分类';

  @override
  String get manageTrackers => '管理追番';

  @override
  String get trackers => '追踪器';

  @override
  String get showLabel => '作品';

  @override
  String get couldnTLoadPullToRefresh => '无法加载 — 下拉刷新';

  @override
  String get noTitlesInThisList => '此列表中没有作品';

  @override
  String get signInToBuildYourList => '登录以建立列表';

  @override
  String get signInToBuildYourListDesc =>
      'Save and track your favourite anime, manga, and novels.';

  @override
  String get titlesYouAddAppearHere => '你添加的作品会出现在这里';

  @override
  String get couldnTLoadTryAgainFromSettings => '无法加载 — 请到设置中重试';

  @override
  String get search2 => '搜索…';

  @override
  String get voiceSearch => '语音搜索';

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
  String get allSources => '全部来源';

  @override
  String get currentSource => '当前来源';

  @override
  String get searchFailedTryAgain => '搜索失败 — 请重试';

  @override
  String get searchForSomethingToWatch => '搜索想看的内容';

  @override
  String get recentSearches => '最近搜索';

  @override
  String get clearSearchHistory => '清除搜索历史';

  @override
  String get checkTheSpellingOrTryADifferentTitle => '请检查拼写，或换个标题试试。';

  @override
  String get browseSources => '浏览来源';

  @override
  String get thisSourceHasNoFilters => '此来源没有筛选';

  @override
  String get searchIn => '搜索范围';

  @override
  String get filters => '筛选';

  @override
  String get sourceFilters => '来源筛选';

  @override
  String get clearFilters => '清除筛选';

  @override
  String get topPicks => '精选';

  @override
  String get anime => '日本动画片';

  @override
  String get moviesSeries => '电影与剧集';

  @override
  String get noSourcesInstalled => '尚未安装来源';

  @override
  String get fromYourResults => '· 来自搜索结果';

  @override
  String get any => '不限';

  @override
  String get someSourcesDonTProvideGenres => '部分来源不提供类型';

  @override
  String get searchInSources => '在来源中搜索';

  @override
  String get turnAllOff => '全部关闭';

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
  String get extensionsUpdated => '扩展已更新';

  @override
  String get incognito => '隐身';

  @override
  String get reconnectToSync => '重新连接以同步';

  @override
  String get yourSessionExpiredTapToSignInAndSyncYourLibrary =>
      '登录已过期 — 点按以登录并同步资料库。';

  @override
  String get solveCloudflare => '通过 Cloudflare 验证';

  @override
  String get switchSource => '切换来源';

  @override
  String get moviesTV => '电影与电视';

  @override
  String get couldnTLoadComingSoonPullToRefresh => '无法加载即将上线 — 请下拉刷新。';

  @override
  String get streamURL => '串流网址';

  @override
  String get exoplayerSurfaceViewSpikeSP0 => 'ExoPlayer SurfaceView 试验（SP0）';

  @override
  String get episodes => '剧集';

  @override
  String get season => '季';

  @override
  String get jumpToEpisode => '跳转到集数…';

  @override
  String get preferredLanguage => '首选语言…';

  @override
  String get searchOnline => '在线搜索…';

  @override
  String get onlineSubtitles => '在线字幕';

  @override
  String get audioSubs => '音轨与字幕';

  @override
  String get nextEpisode => '下一集';

  @override
  String get colour => '颜色';

  @override
  String get snapshot => '截图';

  @override
  String get sleepTimer => '睡眠定时';

  @override
  String get pictureInPicture => '画中画';

  @override
  String get switchPlayer => 'Switch Player';

  @override
  String get cast => '投屏';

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
  String get playbackStats => '播放统计';

  @override
  String get sleepTimerOn => '睡眠定时已开';

  @override
  String get lockControls => '锁定控件';

  @override
  String get chat => '聊天';

  @override
  String get previousEpisode => '上一集';

  @override
  String get nextEpisode2 => '下一集';

  @override
  String get translated => '已翻译';

  @override
  String get thisSourceCanTBeCastTryAnotherSource => '此来源无法投屏 — 请换一个来源。';

  @override
  String get rewind10Seconds => '后退 10 秒';

  @override
  String get forward10Seconds => '前进 10 秒';

  @override
  String get stopCasting => '停止投屏';

  @override
  String get usingTheBuiltInPlayerForThisSource => '此来源将使用内置播放器。';

  @override
  String get closeVideo => '要关闭视频吗？';

  @override
  String get areYouSureYouWantToCloseTheVideo => '确定要关闭视频吗？';

  @override
  String get downloadInSettings => '在设置中下载';

  @override
  String get getTheAnime4KShaders06MBThenTurnItOn =>
      '获取 Anime4K 着色器（约 0.6 MB），然后再打开';

  @override
  String get gpuTIER => 'GPU 层级';

  @override
  String get endOfEpisode => '本集结束';

  @override
  String get closeAppWhenTimerEnds => '计时结束时关闭应用';

  @override
  String get exitTheAppToSaveBattery => '退出应用以节省电量';

  @override
  String get playNow => '立即播放';

  @override
  String get skipRecap => '跳过前情';

  @override
  String get unlockControls => '解锁控件';

  @override
  String get tapToUnlock => '点按解锁';

  @override
  String get subtitleDelay => '字幕延迟';

  @override
  String get audioDelay => '音频延迟';

  @override
  String get androidPlayer => 'Android Player';

  @override
  String get androidPlayerUnavailable => 'Android Player could not start';

  @override
  String get audioNormalization => '音频响度均衡';

  @override
  String get searchSubtitlesOnline => '在线搜索字幕';

  @override
  String get loadFromFile => '从文件加载…';

  @override
  String get translateSubtitles => '翻译字幕…';

  @override
  String get language => '语言：';

  @override
  String get movieOrShowTitle => '电影或剧集标题';

  @override
  String get theQuickBrownFox => '敏捷的棕色狐狸';

  @override
  String get seekBar => '进度条';

  @override
  String get autoScrollSettings => '自动滚动设置';

  @override
  String get autoScroll => '自动滚动';

  @override
  String get touchThePageToPauseItPicksUpAgainWhenYouLetGo =>
      '按住页面可暂停 — 松开后继续滚动。';

  @override
  String get floatingButton => '悬浮按钮';

  @override
  String get nextChapter => '下一章';

  @override
  String get orKeepPulling => '或继续下拉';

  @override
  String get thatSTheLastChapter => '这是最后一章。';

  @override
  String get readerSettings => '阅读器设置';

  @override
  String get noOtherChaptersLoadedYet => '尚未加载其他章节';

  @override
  String get chapters => '章节';

  @override
  String get direction => '方向';

  @override
  String get autoWebtoonMode => '自动条漫模式';

  @override
  String get pullToChangeChapter => '下拉切换章节';

  @override
  String get volumeKeysTurnPages => '音量键翻页';

  @override
  String get invertVolumeKeys => '反转音量键';

  @override
  String get brightness => '亮度';

  @override
  String get previousChapter => '上一章';

  @override
  String get thisTitle => '这部作品';

  @override
  String get nextChapter2 => '下一章 →';

  @override
  String get textSize => '文字大小';

  @override
  String get appliesStraightAway => '立即生效';

  @override
  String get left => '左对齐';

  @override
  String get justify => '两端对齐';

  @override
  String get ltr => '长期';

  @override
  String get rtl => '右向左';

  @override
  String get letterSpacing => '字距';

  @override
  String get wordSpacing => '词距';

  @override
  String get alignment => '对齐';

  @override
  String get a => 'A';

  @override
  String get searchEpisodes => '搜索剧集';

  @override
  String get titleOrEpisodeNumber => '标题或集数';

  @override
  String get failedToLoadThisTitle => '无法加载这部作品';

  @override
  String get offlineTitle => '你已离线';

  @override
  String get offlineBody => 'Check your connection and try again.';

  @override
  String get backOnline => 'Back online';

  @override
  String get noInternet => 'No internet connection';

  @override
  String get changeStatus => '更改状态';

  @override
  String get tracking => '追踪';

  @override
  String get noEpisodesAvailableFromThisSource => '此来源没有可用剧集';

  @override
  String get episodesNotYetAired => 'Episodes not yet aired — check back later';

  @override
  String get noEpisodesMatchYourSearch => '没有符合搜索的剧集';

  @override
  String get everyChapterIsAlreadyDownloaded => '所有章节均已下载';

  @override
  String get downloadChapters => '下载章节';

  @override
  String get thisWillTakeAWhileAndUseALotOfStorage => '这需要较长时间并占用大量存储';

  @override
  String get findEpisode => '查找剧集';

  @override
  String get findChapter => 'Find chapter';

  @override
  String get refreshChapters => '刷新章节';

  @override
  String get refreshEpisodes => '刷新剧集';

  @override
  String get reverseList => '反向排列列表';

  @override
  String get seasons => '季';

  @override
  String get goToEpisode => '转到该集';

  @override
  String get episodeNumber => '集数';

  @override
  String get cancelDownload => '取消下载';

  @override
  String get downloaded => '已下载';

  @override
  String get downloadChapter => '下载章节';

  @override
  String get deleteDownload => '删除下载';

  @override
  String get resumeDownload => '继续下载';

  @override
  String get status => '地位';

  @override
  String get year => '年份';

  @override
  String get studio => '工作室';

  @override
  String get genres => '类型';

  @override
  String get synopsis => '概要';

  @override
  String get readMore => '阅读更多';

  @override
  String get downloadChooseServer => '下载 · 选择服务器';

  @override
  String get noDownloadSourcesFound => '未找到下载来源';

  @override
  String get audio => '声音的';

  @override
  String get noEpisodesMatch => '没有匹配的剧集';

  @override
  String get selectEpisodes => '选择剧集';

  @override
  String get startFrom => '起始于';

  @override
  String get jumpToEpisode2 => '跳转到集数';

  @override
  String get downloadEpisodes => '下载剧集';

  @override
  String get noEpisodes => '没有剧集';

  @override
  String get dub2 => '配音';

  @override
  String get autoBestAvailable => '自动 · 最佳可用';

  @override
  String get linksReloaded => '已重新加载链接';

  @override
  String get noSourcesFoundForThisEpisode => '未找到此集的来源';

  @override
  String get starring => '主演';

  @override
  String get creators => '创作者';

  @override
  String get notify => '提醒';

  @override
  String get stopAlerts => '停止提醒';

  @override
  String get trackedEditStatusScoreProgress => '已追番 — 编辑状态、评分和进度';

  @override
  String get openSourceSite => '打开来源网站';

  @override
  String get signInToSource => 'Sign in';

  @override
  String get welcomeBack => '欢迎回来';

  @override
  String get signInToSyncYourListAcrossDevices => '登录以在多台设备间同步列表。';

  @override
  String get logIn => '登录';

  @override
  String get passwordMustBeAtLeast8Characters => '密码至少需要 8 个字符';

  @override
  String get createAccount => '创建账号';

  @override
  String get saveYourListAndContinueWatchingAnywhere => '保存列表，随时随地继续观看。';

  @override
  String get notSignedIn => '未登录';

  @override
  String get noAccountConnected => '未连接任何账户';

  @override
  String get haveTheApp => '已有应用？';

  @override
  String get noApp => '没有应用？';

  @override
  String get resetPassword => '重置密码';

  @override
  String get youExampleCom => 'you@example.com';

  @override
  String get sendLink => '发送链接';

  @override
  String get email => '电子邮件';

  @override
  String get password => '密码';

  @override
  String get forgotPassword => '忘记密码？';

  @override
  String get name => '姓名';

  @override
  String get password8Characters => '密码（8 个字符以上）';

  @override
  String get editName => '编辑名称';

  @override
  String get yourName => '你的名称';

  @override
  String get couldnTUpdateYourName => '无法更新名称';

  @override
  String get pairATV => '配对电视';

  @override
  String get addPhoto => '添加照片';

  @override
  String get backUpBeforeLoggingOut => '退出登录前要备份吗？';

  @override
  String get logOutAnyway => '仍然退出';

  @override
  String get reconnect => '重新连接';

  @override
  String get signInWithYourPhone => '用手机登录';

  @override
  String get signingIn => '正在登录…';

  @override
  String get getANewCode => '获取新代码';

  @override
  String get sendTrackers => '发送追番账号';

  @override
  String get chooseTrackersToSend => '选择要发送的追番';

  @override
  String get sendToTV => '发送到电视';

  @override
  String get signInToYourAccountFirstNthenPairYourTV => '请先登录账号，\\n然后再配对电视。';

  @override
  String get enterTheCodeFromYourTV => '输入电视上的代码';

  @override
  String get abcd2345 => 'ABCD 2345';

  @override
  String get thisTVWillSignIntoYourAccountYouCanSignItOutLater =>
      '这台电视将登录你的账号。之后可以再退出。';

  @override
  String get alsoSendYourTrackersAniListMyAnimeListSimkl =>
      '同时发送追番账号（AniList、MyAnimeList、Simkl）';

  @override
  String get yourTVIsSignedIn => '电视已登录';

  @override
  String get itShouldSwitchToYourAccountInAMoment => '稍后就会切换到你的账号。';

  @override
  String get backedUpToCloud => '已备份到云端';

  @override
  String get couldnTSaveTheBackupFileStoragePermissionMayBeNeeded =>
      '无法保存备份文件 — 可能需要存储权限。';

  @override
  String get noCloudBackupFound => '未找到云端备份';

  @override
  String get thatFileIsnTAValidBackup => '该文件不是有效的备份。';

  @override
  String get pickABackup => '选择备份';

  @override
  String get couldnTReadThatBackupFile => '无法读取该备份文件。';

  @override
  String get restoreComplete => '还原完成';

  @override
  String get saveToAFile => '保存到文件';

  @override
  String get saveABackupFileToYourDownloadsFolder => '将备份文件保存到下载文件夹';

  @override
  String get backUpToCloud => '备份到云端';

  @override
  String get saveACopyToYourAccountNeedsSignIn => '保存副本到账号 · 需要登录';

  @override
  String get restoreFromAFile => '从文件还原';

  @override
  String get pickABackupFileYouSavedEarlier => '选择之前保存的备份文件';

  @override
  String get restoreFromCloud => '从云端还原';

  @override
  String get bringBackYourLatestCloudBackup => '恢复最新的云端备份';

  @override
  String get episodesYouDownloadAppearHere => '下载的剧集会出现在这里';

  @override
  String get deleteAllEpisodes => '删除全部剧集';

  @override
  String get deleteAllDownloads => '要删除全部下载吗？';

  @override
  String get deleteAll => '全部删除';

  @override
  String get changeDownloadFolder => '更改下载文件夹';

  @override
  String get savingTo => '保存到';

  @override
  String get needsAFileManagerAppOnTheTV => '电视上需要文件管理应用';

  @override
  String get downloadLocation => '下载位置';

  @override
  String get novelChaptersYouDownloadAppearHere => '下载的小说章节会出现在这里';

  @override
  String get stopDownloading => '要停止下载吗？';

  @override
  String get keepGoing => '继续';

  @override
  String get stopAll => '全部停止';

  @override
  String get searchDownloads => '搜索下载';

  @override
  String get deleteAllChapters => '删除全部章节';

  @override
  String get deleteAllChapters2 => '要删除全部章节吗？';

  @override
  String get chapter => '章节';

  @override
  String get downloadSettings => '下载设置';

  @override
  String get parallelDownloads => '并行下载';

  @override
  String get connectionsPerDownload => '每个下载的连接数';

  @override
  String get novels => '小说';

  @override
  String get noDownloadsMatchYourSearch => '没有符合搜索的下载';

  @override
  String get collapseAll => '全部折叠';

  @override
  String get requestedControl => '已请求控制';

  @override
  String get noParticipantsYet => '还没有参与者';

  @override
  String get guest => '访客';

  @override
  String get wantsControl => '想要控制';

  @override
  String get giveControl => '交出控制';

  @override
  String get hostControlsPlayback => '房主控制播放';

  @override
  String get requestControl => '请求控制';

  @override
  String get inviteCopied => '已复制邀请';

  @override
  String get roomChat => '房间聊天';

  @override
  String get noMessagesYet => '还没有消息';

  @override
  String get message => '信息…';

  @override
  String get invite => '邀请';

  @override
  String get watchTogether => '一起看';

  @override
  String get createARoom => '创建房间';

  @override
  String get joinWithACode => '用代码加入';

  @override
  String get roomNotFound => '未找到房间';

  @override
  String get enterRoomCode => '输入房间代码';

  @override
  String get eGABC234 => '例如 ABC234';

  @override
  String get hostIsChoosing => '房主正在选择…';

  @override
  String get youLlStartWatchingAutomaticallyWhenTheHostPlaysSomething =>
      '房主开始播放后，你会自动一起看。';

  @override
  String get participants => '參與者';

  @override
  String get signInToUseWatchParty => '登录以使用一起看';

  @override
  String get youReAlreadyInAParty => '你已在一个房间中';

  @override
  String get watchTogether2 => '一起看';

  @override
  String get createAPartyAndInviteFriendsOrJoinAnExistingOneWithACode =>
      '创建房间并邀请好友，或用代码加入已有房间。';

  @override
  String get aniyomiIsnTAvailableOnThisDevice => '此设备不支持 Aniyomi。';

  @override
  String get installed => '已安装';

  @override
  String get repositories => '仓库';

  @override
  String get languages => '语言';

  @override
  String get addAniyomiRepo => '添加 Aniyomi 仓库';

  @override
  String get noAniyomiSourcesInstalled => '尚未安装 Aniyomi 来源。';

  @override
  String get removeRepo => '要移除仓库吗？';

  @override
  String get noAniyomiReposAddedYetNPressAddAniyomiRepoToAddOne =>
      '尚未添加 Aniyomi 仓库。\\n请按「添加 Aniyomi 仓库」来添加。';

  @override
  String get addRepository => '添加仓库';

  @override
  String get searchNovelSources => '搜索小说来源';

  @override
  String get noSourcesInstalledYet => '尚未安装来源。';

  @override
  String get addNovelRepo => '添加小说仓库';

  @override
  String get removeRepository => '移除仓库';

  @override
  String get noSourcesInThisRepo => '此仓库中没有来源。';

  @override
  String get addRepo => '添加仓库';

  @override
  String get noProvidersInstalled => '尚未安装扩展。';

  @override
  String get noSourcesInThisRepoYet => '此仓库中还没有来源。';

  @override
  String get leaveBlankToUseTheRepoSOwnName => '留空则使用仓库自带名称';

  @override
  String get addCloudStreamRepo => '添加 CloudStream 仓库';

  @override
  String get noCloudStreamSourcesInstalled => '尚未安装 CloudStream 来源。';

  @override
  String get cloudstream => '云流';

  @override
  String get sourceSettings => '来源设置';

  @override
  String get otherSettings => '其他设置';

  @override
  String get otherSettingsSubtitle => '此来源有一些设置暂时无法在此显示';

  @override
  String get sourceDomain => '来源域名';

  @override
  String get sourceDomainHint => '留空则使用来源自带的域名。';

  @override
  String resetSourceDataConfirm(String name) {
    return '重置$name的已保存数据?这会清除它保存的设置、登录状态和 Cookie。你的列表、历史记录和下载不受影响。';
  }

  @override
  String get removeRepository2 => '要移除仓库吗？';

  @override
  String get removeThisRepositoryAndItsSources => '要移除此仓库及其来源吗？';

  @override
  String get removed => '已移除';

  @override
  String get alreadyUpToDate => '已是最新';

  @override
  String get removeRepo2 => '移除仓库';

  @override
  String get noInstallableSourcesFoundInThisRepo => '此仓库中没有可安装的来源。';

  @override
  String get thisRemovesTheSourceFromYourInstalledList => '这将从来源安装列表中移除该来源。';

  @override
  String get addCSRepo => '添加 CS 仓库';

  @override
  String get cloudstreamIsnTAvailableOnThisDevice => '此设备不支持 CloudStream。';

  @override
  String get checkUpdates => '检查更新';

  @override
  String get pasteACloudStreamRepositoryURL => '粘贴 CloudStream 仓库网址。';

  @override
  String get reTest => '重新测试';

  @override
  String get noEnabledSourcesToTest => '没有已启用来测试的来源。';

  @override
  String get notSearched => '未搜索';

  @override
  String get thisSourceHasNoSettings => '此来源没有设置';

  @override
  String get resetToDefaults => '恢复默认';

  @override
  String get providerSettings => '扩展设置';

  @override
  String get openThisSourceSOwnSettingsEGServerLanguage =>
      '打开此来源自己的设置（如服务器、语言）';

  @override
  String get theProviderWillBeRemovedFromYourInstalledSources =>
      '该扩展将从已安装来源中移除。';

  @override
  String get addMihonRepo => '添加 Mihon 仓库';

  @override
  String get addTsundokuRepo => '添加 Tsundoku 仓库';

  @override
  String get addIReaderRepo => '添加 IReader 仓库';

  @override
  String get noTsundokuReposAddedYetNTapAddTsundokuRepoToAddOne =>
      '尚未添加 Tsundoku 仓库。\\n点按“添加 Tsundoku 仓库”来添加。';

  @override
  String get noIReaderReposAddedYetNTapAddIReaderRepoToAddOne =>
      '尚未添加 IReader 仓库。\\n点按“添加 IReader 仓库”来添加。';

  @override
  String get noMihonReposAddedYetNTapAddMihonRepoToAddOne =>
      '尚未添加 Mihon 仓库。\\n点按「添加 Mihon 仓库」来添加。';

  @override
  String get n1Update => '1 个更新';

  @override
  String get noExtensionsFoundInThisRepo => '此仓库中没有扩展。';

  @override
  String get thisRemovesTheExtensionFromYourInstalledSources =>
      '这将从已安装来源中移除此扩展。';

  @override
  String get noMihonSourcesInstalled => '尚未安装 Mihon 来源。';

  @override
  String get noTsundokuSourcesInstalled => '尚未安装 Tsundoku 来源。';

  @override
  String get noIReaderSourcesInstalled => '尚未安装 IReader 来源。';

  @override
  String get noAniyomiReposAddedYetNTapAddAniyomiRepoToAddOne =>
      '尚未添加 Aniyomi 仓库。\\n点按「添加 Aniyomi 仓库」来添加。';

  @override
  String get clearAll => '全部清除';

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
  String get nothingWatchedYet => '还没有观看记录';

  @override
  String get nothingReadYet => '还没有阅读记录';

  @override
  String get checkingForNewEpisodes => '正在检查新剧集…';

  @override
  String get checkNow => '立即检查';

  @override
  String get turnOff => '关闭';

  @override
  String get joinBetaUpdates => '要加入测试版更新吗？';

  @override
  String get joinBeta => '加入测试版';

  @override
  String get whatSNew => '新功能';

  @override
  String get categories => '分类';

  @override
  String get moviesSeries2 => '电影/剧集';

  @override
  String get longPressASourceToPinItToTheTop => '长按来源可将其固定到顶部';

  @override
  String get searchSources => '搜索来源';

  @override
  String get justLook => '先看看';

  @override
  String get moveProgressHere => '将进度移到这里';

  @override
  String get newAniListList => '新建 AniList 列表';

  @override
  String get rewatchingFavourites => '重看、收藏、…';

  @override
  String get anilistCustomLists => 'AniList 自定义列表';

  @override
  String get savedToYourAniListAccount => '已保存到你的 AniList 账号';

  @override
  String get newList => '新建列表';

  @override
  String get createsItOnAniList => '会在 AniList 上创建';

  @override
  String get yourTrackersDisagree => '各追番记录不一致';

  @override
  String get applyingSetsThemAllToTheNumberBelow => '应用后会把它们全部设为下面的数字。';

  @override
  String get wrongTitleChangeMatch => '标题不对？  更改匹配';

  @override
  String get searchTheCorrectTitle => '搜索正确的标题…';

  @override
  String get noMatchesFound => '未找到匹配项';

  @override
  String get removeFromMyList => '从我的列表移除';

  @override
  String get details => '细节';

  @override
  String get noDescriptionAvailable => '暂无简介。';

  @override
  String get playWith => '用此播放…';

  @override
  String get playMirror => '播放镜像';

  @override
  String get chooseLinkFirst => 'Choose link before playing';

  @override
  String get chooseLinkFirstSubtitle =>
      'Show the link list every time you play an episode';

  @override
  String get chooseTheSourceBeforeItStarts => '开始前选择来源';

  @override
  String get reloadLinks => '重新加载链接';

  @override
  String get fetchFreshStreamsIfPlaybackKeepsFailing => '播放一直失败时获取新的串流';

  @override
  String get alsoUpdatesYourConnectedTrackers => '同时更新已关联的追番';

  @override
  String get markThisAndAllAboveAsWatched => '将此项及上方全部标为已看';

  @override
  String get playThisEpisodeWith => '用此播放本集';

  @override
  String get builtInPlayer => '内置播放器';

  @override
  String get mpvPlayer => 'mpv';

  @override
  String get otherApps => '其他应用';

  @override
  String get seeAll2 => '查看全部';

  @override
  String get webView => 'WebView';

  @override
  String get openInBrowser => '在浏览器中打开';

  @override
  String get markAsRead => 'Mark as read';

  @override
  String get copyLink => '复制链接';

  @override
  String get removeTracking => '取消追番';

  @override
  String get noTrackersConnectedNConnectOneInSettingsConnections =>
      '尚未关联追番。\\n请到设置 → 关联账号 中连接。';

  @override
  String get syncAllAtOnce => '一次性全部同步';

  @override
  String get addTracking => '添加追番';

  @override
  String get addToYourList => '加入列表';

  @override
  String get removeFromList => '从列表移除';

  @override
  String get customLists => '自定义列表';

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
  String get notInAny => '未加入任何';

  @override
  String get status2 => '地位';

  @override
  String get applyChanges => '应用更改';

  @override
  String get navigationBar => '导航栏';

  @override
  String get navigationBarSubtitle => '显示哪些标签及顺序';

  @override
  String get navDockBehavior => 'Dock behavior';

  @override
  String get keepDockExpanded => 'Keep dock expanded';

  @override
  String get keepDockExpandedSubtitle =>
      'Keep the labels visible while scrolling';

  @override
  String connectedCount(int count) {
    return '已连接 $count 个';
  }

  @override
  String get syncLibraryAlreadySynced => '你的库已与该账户同步。';

  @override
  String syncLibraryPushed(int history, int list) {
    return '已将 $history 条观看记录和 $list 个列表项同步到账户。';
  }

  @override
  String navTabsOnBar(int count, int max) {
    return '在酒吧 · $count/$max';
  }

  @override
  String episodeAirsIn(int episode, String when) {
    return 'Ep $episode · in $when';
  }

  @override
  String get duration => 'Duration';

  @override
  String get score => 'Score';

  @override
  String get popularity => 'Popularity';

  @override
  String get favourites => 'Favourites';

  @override
  String get sourceMaterial => 'Source';

  @override
  String get country => 'Country';

  @override
  String get aired => 'Aired';

  @override
  String get nativeTitle => 'Native title';

  @override
  String get alsoKnownAs => 'Also known as';

  @override
  String get tags => 'Tags';

  @override
  String showSpoilerTags(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Show # spoiler tags',
      one: 'Show # spoiler tag',
    );
    return '$_temp0';
  }

  @override
  String get navTabsSwitcher => 'Mode switcher';

  @override
  String get navTabsSwitcherWhy => 'Takes the middle slot';

  @override
  String get navTabsOpensOn => 'Opens on launch';

  @override
  String get navTabsNotShown => '未显示';

  @override
  String get navTabsEveryTabOnBar => '所有标签页都在工具栏上。';

  @override
  String get searchMovesToHomeInZMode =>
      'Search moves to the top of Home in Z Mode.';

  @override
  String navTabsHelp(int minTabs, int maxTabs) {
    return '拖动即可重新排序。工具栏最多可容纳 $minTabs–$maxTabs 个标签页。\n\n个人资料页面已置顶，因为它是进入“设置”的唯一入口——隐藏它将导致无法返回此屏幕。节目表仅在流媒体模式下显示；阅读时不会显示播出时间表。';
  }

  @override
  String get navTabsStreamingOnly => '仅限流媒体播放';

  @override
  String get navTabsRemove => '消除';

  @override
  String navTabsKeepMinTabs(int min) {
    return '至少保留 $min 个标签页';
  }

  @override
  String get navTabsAdd => '添加';

  @override
  String get navTabsBarFull => '酒吧客满了';

  @override
  String filterShowResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Show # results',
      one: 'Show # result',
    );
    return '$_temp0';
  }

  @override
  String addedCloudStreamSourcesCount(int count) {
    return '已添加 — $count 个 CloudStream 源可用';
  }

  @override
  String failedToAddRepository(String error) {
    return '添加仓库失败： $error';
  }

  @override
  String get repositoryUrlLabel => '存储库 URL';

  @override
  String noResultsFor(String query) {
    return '没有找到“$query”的结果';
  }

  @override
  String get yourSavedTitles => '您保存的标题';

  @override
  String myListPlusTrackers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'trackers',
      one: 'tracker',
    );
    return '我的列表 + $count $_temp0';
  }

  @override
  String get sort => '种类';

  @override
  String get shuffle => '随机选择';

  @override
  String get giveItAName => '给它起个名字';

  @override
  String get youAlreadyHaveThatOne => '你已经有那个了。';

  @override
  String get thatNameIsTaken => '这个名字已被占用';

  @override
  String get notConnected => '未连接';

  @override
  String connectedWithViewer(String name) {
    return '已连接 · $name';
  }

  @override
  String get allTypes => '所有类型';

  @override
  String get nothingHereInThisFilter => '此筛选器中没有任何内容';

  @override
  String get noMangaHereInThisFilter => '此筛选条件中不包含漫画。';

  @override
  String get noNovelsHereInThisFilter => '此筛选条件中没有小说';

  @override
  String get mangaYouAddAppearHere => '您添加的漫画会显示在这里。';

  @override
  String get novelsYouAddAppearHere => '您添加的小说会显示在这里。';

  @override
  String get relations => '关系';

  @override
  String get overview => 'Overview';

  @override
  String get director => 'Director';

  @override
  String get writer => 'Writer';

  @override
  String get characters => '人物';

  @override
  String get noCastInformation => '无演员信息';

  @override
  String get noRelatedTitles => '没有相关标题';

  @override
  String get markedAsWatched => '已关注';

  @override
  String get markedUnwatched => '标记为无人看管';

  @override
  String markedEpisodesAsWatched(int count) {
    return '已观看 $count 集';
  }

  @override
  String get openInBrowserSubtitle =>
      'Read this chapter on the source\'s own site';

  @override
  String get readingSettings => 'Reading settings';

  @override
  String get markedAsRead => 'Marked as read';

  @override
  String get markedUnread => 'Marked unread';

  @override
  String markedChaptersAsRead(int count) {
    return 'Marked $count chapters as read';
  }

  @override
  String downloadChaptersQuestion(int count) {
    return '下载 $count 章？';
  }

  @override
  String get cachedSourceJsFiles => '缓存的源 .js 文件';

  @override
  String disconnectTrackerQuestion(String name) {
    return '断开连接 $name？';
  }

  @override
  String trackerDisconnectBody(String name) {
    return '自动同步将停止。您的 $name 帐户不会更改——您可以随时重新连接。';
  }

  @override
  String connectedAs(String name) {
    return '已连接为 $name';
  }

  @override
  String trackerConnectionCanceled(String name) {
    return '$name 连接已取消';
  }

  @override
  String connectTracker(String name) {
    return '连接 $name';
  }

  @override
  String get connectingEllipsis => '正在连接...';

  @override
  String updateTrackerAsYouWatch(String name) {
    return '观看时更新 $name ';
  }

  @override
  String findingTitle(String title) {
    return '找到“$title”…';
  }

  @override
  String titleIsntOnThisSource(String title) {
    return '此源中不包含“$title”。';
  }

  @override
  String couldntOpenTitle(String title) {
    return '无法打开“$title”';
  }

  @override
  String get noWebPageForThisSource => '此来源没有网页。';

  @override
  String get couldNotOpenSourceSite => '无法打开源网站';

  @override
  String notificationsOffFor(String title) {
    return '已关闭“$title”的通知';
  }

  @override
  String youllBeNotifiedOfNewEpisodesFor(String title) {
    return '您将收到“$title”新剧集的通知';
  }

  @override
  String youllBeNotifiedOfNewChaptersFor(String title) {
    return '您将收到“$title”新章节的通知';
  }

  @override
  String get external => '外部的';

  @override
  String episodeLabel(int number) {
    return '第 $number集';
  }

  @override
  String downloadSeasonEpisode(int season, int episode) {
    return '下载 S$season:E$episode';
  }

  @override
  String downloadEpisodeLabel(int episode) {
    return '下载 E$episode';
  }

  @override
  String get continueLabel => '继续';

  @override
  String continueEpisode(int episode) {
    return '继续 E$episode';
  }

  @override
  String get noEpisodesToDownload => '没有剧集可供下载';

  @override
  String get addedToDownloads => '已添加到下载列表';

  @override
  String downloadingNEpisodes(int count) {
    return '正在下载 $count 集';
  }

  @override
  String get addToMyList => '添加到我的列表';

  @override
  String get notifyOnNewChapters => '新章节发布时通知';

  @override
  String get notifyOnNewEpisodes => '新剧集上线时通知我';

  @override
  String get allowNotificationsForAlerts =>
      'Allow notifications in Android settings to receive alerts.';

  @override
  String get syncStatusScoreProgress => '同步状态、分数和进度';

  @override
  String seasonCount(int count) {
    return '$count 季节';
  }

  @override
  String episodeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Episodes',
      one: '1 Episode',
    );
    return '$_temp0';
  }

  @override
  String chapterCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Chapters',
      one: '1 Chapter',
    );
    return '$_temp0';
  }

  @override
  String get thisSourceNeedsSpecialHeadersUsingBuiltIn =>
      '使用内置播放器时，此源需要外部播放器无法发送的特殊标头。';

  @override
  String timerMinutes(int count) {
    return '$count minutes';
  }

  @override
  String couldNotLoadSubtitle(String error) {
    return '无法加载字幕： $error';
  }

  @override
  String get speed => '速度';

  @override
  String get styledSubtitlesLibassSubtitle =>
      '真正的.ass造型——标语、卡拉OK。重新开启本期节目即可申请。';

  @override
  String couldntDownloadFile(String file) {
    return '无法下载 $file';
  }

  @override
  String get audioNormalizationSubtitle => '平衡音量——增强轻声对话，降低嘈杂场景的音量';

  @override
  String get playbackSpeed => '播放速度';

  @override
  String get quality => '质量';

  @override
  String get sources => '来源';

  @override
  String get normalSpeed => '普通的';

  @override
  String get subtitles => '字幕';

  @override
  String preferredLanguageColon(String name) {
    return '首选语言： $name';
  }

  @override
  String nextCount(int count) {
    return '下一个 $count';
  }

  @override
  String allCount(int count) {
    return '所有 $count';
  }

  @override
  String notSavedCount(int count) {
    return '$count 未保存';
  }

  @override
  String get airsIn => '播出';

  @override
  String get selectAll => '全选';

  @override
  String get best => '最好的';

  @override
  String get direct => '直接的';

  @override
  String get hls => 'HLS';

  @override
  String serverWithHost(int number, String host) {
    return '服务器 $number · $host';
  }

  @override
  String serverNumber(int number) {
    return '服务器 $number';
  }

  @override
  String downloadCountEpisodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Download $count episodes',
      one: 'Download 1 episode',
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
  String get chapterOneAtATimeWarning => '它一次只运行一个章节，可能需要很长时间。您可以从“下载”中停止运行。';

  @override
  String queuedChapters(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count chapters',
      one: '1 chapter',
    );
    return '已排队 $_temp0';
  }

  @override
  String seasonNumber(int number) {
    return '第 $number季';
  }

  @override
  String get listView => '列表显示';

  @override
  String get gridView => '网格视图';

  @override
  String get refreshingChapters => '令人耳目一新的章节……';

  @override
  String get refreshingEpisodes => '令人耳目一新的剧集……';

  @override
  String chapterLabel(int number) {
    return '第 $number章';
  }

  @override
  String get continueBadge => '继续';

  @override
  String get fillerBadge => '填料';

  @override
  String get downloadUnsupported => '下载不支持的';

  @override
  String get retryDownload => '重试下载';

  @override
  String get downloadEpisode => '下载剧集';

  @override
  String get pauseDownload => '暂停下载';

  @override
  String fromEpisode(int episode) {
    return '来自 E$episode';
  }

  @override
  String episodeWithTitle(int number, String title) {
    return 'E$number · $title';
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
    return '第 $number集， $title集';
  }

  @override
  String searchColon(String query) {
    return '搜索： $query';
  }

  @override
  String decoderColon(String label) {
    return '解码器 · $label';
  }

  @override
  String get megaSkipDuration => 'MegaSkip 时长';

  @override
  String get settingsTooltip => '设置';

  @override
  String episodeCountWithRange(int count, String range) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count episodes',
      one: '1 episode',
    );
    return '$_temp0 · $range';
  }

  @override
  String get sourceTimedOut => '超时';

  @override
  String get blockedByTheSite => '已被网站屏蔽';

  @override
  String get sourceCouldntBeReached => '无法联系到';

  @override
  String get thatSourceCouldNotBeReached => '无法联系到该消息来源。';

  @override
  String get noSourceCouldBeReached => '无法联系到任何消息来源。';

  @override
  String andNMore(int count) {
    return '还有 $count 个';
  }

  @override
  String get tryClearingYourFiltersOrSearchDifferentTitle => '尝试清除筛选条件或搜索其他标题。';

  @override
  String noModeSourcesYet(String mode) {
    return '目前尚无 $mode 个来源';
  }

  @override
  String get browseRepositories => '浏览存储库';

  @override
  String filteredSource(String source) {
    return '已筛选 · $source';
  }

  @override
  String get turnAllOn => '全部开启';

  @override
  String get sortUpper => '种类';

  @override
  String get typeUpper => '类型';

  @override
  String get audioUpper => '声音的';

  @override
  String get genreUpper => '类型';

  @override
  String get searchGroupMyLibrary => '我的资料库';

  @override
  String get searchGroupOffline => '离线';

  @override
  String get genreMatchAny => '任一';

  @override
  String get genreMatchAll => '全部';

  @override
  String get filterPresets => '预设';

  @override
  String get saveFilterPreset => '保存预设';

  @override
  String get presetName => '预设名称';

  @override
  String get movieLabel => '电影';

  @override
  String get speakTheTitle => '说出标题';

  @override
  String get signedIn => '登录';

  @override
  String get syncYourListNav => '同步您的列表';

  @override
  String get sourceNavLabel => '来源';

  @override
  String get activeSourceHint => '当前的';

  @override
  String clearKindHistoryTitle(String kind) {
    return '清除 $kind 历史记录？';
  }

  @override
  String clearKindHistoryBody(String noun, String kind) {
    return '这将删除您 $kind 历史记录中的所有 $noun 。您的其他历史记录、列表和下载内容将保持不变。';
  }

  @override
  String get showsYouWatchWillAppearHere => '您观看的节目将显示在此处，以便您可以从上次中断的地方继续观看。';

  @override
  String get mangaYouReadWillAppearHere => '你读过的漫画会出现在这里，方便你从上次中断的地方继续阅读。';

  @override
  String get novelsYouReadWillAppearHere => '你读过的小说会出现在这里，方便你下次继续阅读。';

  @override
  String episodeWatchedPct(int number, int percent) {
    return 'Episode $number · $percent% watched';
  }

  @override
  String percentWatched(int percent) {
    return '$percent% 观看';
  }

  @override
  String addSourceFromProvidersHint(String content) {
    return '从提供商处添加来源，您的 $content 将显示在此处。';
  }

  @override
  String continueDotEpisode(int episode) {
    return '继续 · E$episode';
  }

  @override
  String sourceNameItemCount(String name, int count) {
    return '$name · $count';
  }

  @override
  String sourceCountBadge(String sourceName, int count) {
    return '$sourceName $count';
  }

  @override
  String get logOutQuestion => '退出登录？';

  @override
  String get contentShows => '演出';

  @override
  String get contentManga => '漫画';

  @override
  String get contentNovels => '小说';

  @override
  String get historyKindWatch => '手表';

  @override
  String get historyKindManga => '漫画';

  @override
  String get historyKindNovel => '小说';

  @override
  String get historyNounShow => '展示';

  @override
  String get historyNounMangaItem => '漫画';

  @override
  String get historyNounNovelItem => '小说';

  @override
  String get qualityAndAudio => '音质与音频';

  @override
  String get sectionPlayer => '玩家';

  @override
  String get sectionGestures => '手势';

  @override
  String get sectionCache => '缓存';

  @override
  String get gestures => '手势';

  @override
  String get cache => '缓存';

  @override
  String get social => '社会的';

  @override
  String get appSection => '应用程序';

  @override
  String get team => '团队';

  @override
  String get communityContributors => '社区贡献者';

  @override
  String get accentColour => '强调色';

  @override
  String get display => '展示';

  @override
  String get appIcon => '应用程序图标';

  @override
  String get splashStyle => 'Splash';

  @override
  String get splashStyleBlurb => 'What plays while the app starts up.';

  @override
  String get currentLocation => '当前位置';

  @override
  String get availableDrives => '可用驱动器';

  @override
  String get dataSection => '数据';

  @override
  String get modeLabel => '模式';

  @override
  String get tapAZoneToChangeIt => '点击区域即可更改';

  @override
  String get supportTitle => '支持';

  @override
  String enjoyingApp(String appName) {
    return '享受 $appName吗？';
  }

  @override
  String donateBlurb(String appName) {
    return '$appName 完全免费且无广告。如果它已经赢得了你手机主屏幕的一席之地，不妨打赏一点小费，让它发展得更好——用于添加新功能、修复漏洞和加快更新速度。你的每一份支持都弥足珍贵。谢谢！♥';
  }

  @override
  String get upiIdCopied => 'UPI ID 已复制';

  @override
  String get upiIndia => 'UPI · 印度';

  @override
  String get askBeforeJumpingSubtitle => '打开与上次离开位置不同的页面，可以在不中断进度的情况下查看其他内容。';

  @override
  String get autoTrackSubtitle =>
      '观看动画时，请同时更新 AniList、MyAnimeList 和 Simkl。即使关闭此功能，您仍然可以手动追踪动画。';

  @override
  String get closeConfirmationAsk => '离开玩家前请询问。';

  @override
  String get closeConfirmationDirect => '立即离开';

  @override
  String get closeConfirmationDoubleBack => '按两次返回键退出';

  @override
  String get autoSkipFillerSubtitle => '跳过填充剧情直接进入下一集（仅限动画）';

  @override
  String get playTrailersInHDSubtitle => '最高支持 1080p 分辨率（如有），否则回退到标清。消耗更多流量';

  @override
  String get nativeTvPlayerSubtitle => '推荐。仅当您更喜欢旧版播放器时才可关闭。';

  @override
  String get softwareAudioSubtitle => '仅当杜比/DTS音频无声时才开启——在某些电视上可能不稳定。';

  @override
  String get playerInfoOff => '离开';

  @override
  String playerInfoFieldsCount(int count) {
    return '$count 个字段（ⓘ 按钮）';
  }

  @override
  String downloadingPercent(int percent) {
    return '正在下载… $percent%';
  }

  @override
  String get tapToDownloadShaders => '点击下载着色器（约0.8 MB）';

  @override
  String get noOtherVideoAppsFound =>
      '未找到其他视频应用。请安装 MX Player、VLC、mpv、Just Player 或 Next Player。';

  @override
  String get externalApp => '外部应用程序';

  @override
  String get noSubsResumeSuffix => '· 无字幕/简历';

  @override
  String get pickWhatShowsOverVideo =>
      '选择视频上方显示的内容（与控制按钮一起显示）。类似于 YouTube 的“极客统计”。';

  @override
  String get styledSubtitlesLibassSubtitlePlayback =>
      '真正的 .ass 风格化——字体、位置、卡拉OK、标志。最适合动漫。从下一集开始生效。';

  @override
  String get subtitleStyleSubtitle => '字体、颜色、轮廓、不透明度、大小、位置——实时预览';

  @override
  String get keySavedOnlineSearchEnabled => '密钥已保存 — 已启用在线搜索';

  @override
  String get incognitoModeBlurb =>
      '开启此功能后，搜索记录、观看历史、追踪器记录和 Discord 在线状态都会暂停——直到您将其关闭，才会记录任何内容。';

  @override
  String get enableNsfwSourcesBody =>
      '这会将来源列表和切换器中标记为 18+ 的来源显示出来。仅当您想要访问成人内容时才启用此功能。';

  @override
  String get showNsfwAniyomiSourcesBody =>
      '这会将 Aniyomi 扩展程序标记为 18+，并在源列表和切换器中显示。仅当您想要访问成人内容时才启用此选项。';

  @override
  String get sourcesMarked18Hidden => '除非启用此功能，否则标记为 18+ 的来源将从来源列表和切换器中隐藏。';

  @override
  String get syncProgressAsYouWatch => '观看时同步进度';

  @override
  String get connectionsBlurb =>
      '将观看进度和列表状态同步到您的帐户。动漫同步到所有三个平台；电影和剧集同步到 Simkl。';

  @override
  String get connectDiscord => '连接 Discord';

  @override
  String get signInSoYourStatusCanShow => '登录后，您的状态即可显示在您的个人资料中。';

  @override
  String get disconnectDiscordBody =>
      'Rich Presence 功能已停止，您的令牌已从此设备中移除。您的 Discord 帐户不会更改，您可以随时重新连接。';

  @override
  String get discordPresenceBlurb =>
      '应用开启时，会在你的 Discord 个人资料页面显示“正在观看 <title> • 第 N 集”（以及你正在浏览的内容）。使用你的 Discord 登录信息，仅存储在此设备上。可随时关闭此功能。';

  @override
  String get github => 'GitHub';

  @override
  String get telegram => '电报';

  @override
  String get accentColourBlurb => '用于按钮、芯片、进度和选定项目的突出显示颜色。';

  @override
  String get appIconBlurb => '主屏幕上的图标。更改图标时，Hutatsu 会关闭——Android 需要切换启动器条目。';

  @override
  String useTheIcon(String label) {
    return '使用 $label 图标？';
  }

  @override
  String get useTheIconBody =>
      'Hutatsu应用将会关闭，以便 Android 应用新的图标。之后请从主屏幕重新打开它。\n\n如果您已将Hutatsu应用添加到文件夹或 Dock 栏中，则可能需要重新添加。';

  @override
  String get animRise => '上升';

  @override
  String get animRiseDesc => '升起并逐渐淡入';

  @override
  String get animFade => '褪色';

  @override
  String get animFadeDesc => '画面淡入，无动作';

  @override
  String get animZoom => '飞涨';

  @override
  String get animZoomDesc => '随着出现而放大';

  @override
  String get usedInVerticalMode => '用于竖屏模式，其中章节是一条连续的条带。';

  @override
  String get usedWhenPagesTurn => '用于页面左右翻页。在从右到左的模式下，两个翻页区域会互换。';

  @override
  String get openPullRequestOnGitHub =>
      '在 GitHub 上提交 pull request，你的名字就会自动显示在这里。';

  @override
  String get onThisDevice => '在这个设备上';

  @override
  String get newDownloadsSaveHere => '新下载的文件会保存到这里。已完成的下载文件会保留在原来的位置。';

  @override
  String get torrentsOffWifiBlurb =>
      '关闭后，BT下载将仅在Wi-Fi网络下运行（节省流量）。在线下载BT会消耗大量流量。';

  @override
  String get everyControlIsOnABar => '所有控制项都在一个工具栏上。';

  @override
  String get nothingHereMoveControl => '这里什么都没有——使用 Move 移动控件。';

  @override
  String get playerControlsHelp =>
      '拖动即可在工具栏内重新排序。使用“移动”按钮可将控件移至其他位置。隐藏的控件仍然可在播放器内的“更多”菜单中找到。\n\n“返回”、“锁定”和“设置”按钮固定在顶部工具栏中，节目标题也位于该行——顶部工具栏的内容越多，节目标题的可用空间就越少。';

  @override
  String topBarFull(String label) {
    return '$label （完整）';
  }

  @override
  String get apiKeyLabel => 'API 密钥';

  @override
  String secondsShort(int count) {
    return '$count秒';
  }

  @override
  String get gotIt => '知道了';

  @override
  String signInToAction(String action) {
    return '登录到 $action';
  }

  @override
  String get cloudBackupFailed =>
      '云备份失败。请检查您的网络连接是否正常——如果备份持续失败，则可能是云备份存储尚未设置完成。';

  @override
  String restoreFailed(String error) {
    return '恢复失败： $error';
  }

  @override
  String get noBackupFilesOnDevice => '此设备上未找到备份文件。请先保存备份，或使用“从云端恢复”。';

  @override
  String get backupScreenBlurb =>
      '将您的资源、列表和设置保存到设备上的文件或您的Hutatsu帐户。恢复操作只会添加新内容，绝不会删除您已有的内容。';

  @override
  String get includeInTheBackup => '包含在备份中';

  @override
  String get sourcesAndRepos => '来源与存储库';

  @override
  String get installedSourcesAndRepoLinks => '已安装的源及其仓库链接';

  @override
  String get libraryBundle => '图书馆';

  @override
  String get myListAndContinueWatching => '我的列表和继续观看';

  @override
  String get appSettingsBundle => '应用程序设置';

  @override
  String get notificationsBundle => 'Notifications';

  @override
  String get subscribedShowsAndNotifications =>
      'Subscribed shows and your notifications list';

  @override
  String get playerSubtitlesQualityPreferences => '播放器、字幕、质量和偏好设置';

  @override
  String lastCloudBackup(String when) {
    return '上次云备份： $when';
  }

  @override
  String get never => '绝不';

  @override
  String restoredColon(String names) {
    return '已恢复： $names。';
  }

  @override
  String couldnTReinstall(String failures) {
    return '无法重新安装：\n$failures';
  }

  @override
  String onLatestVersion(String versionSuffix) {
    return '您使用的是最新版本$versionSuffix。';
  }

  @override
  String get joinBetaUpdatesBody =>
      '您将提前获得预发布版本。这些版本可能不稳定——如果某个版本出现问题，只需关闭此功能，下次更新时您将自动切换回稳定版。您可以随时退出。';

  @override
  String get betaUpdateAvailable => 'Beta 版更新已发布';

  @override
  String get updateAvailable => '有可用更新';

  @override
  String get startingInstaller => '正在启动安装程序……';

  @override
  String get couldnTOpenInstaller =>
      '安装程序无法打开。请在系统设置中为 Hutatsu 启用“安装未知应用”，然后重试。';

  @override
  String get downloadFailedCheckConnection => '下载失败——请检查您的网络连接并重试。';

  @override
  String get libraryIsntSavedReconnect =>
      '您的图书馆尚未保存到云端，因此退出登录会将其从此设备中删除。是否需要先重新连接进行备份？';

  @override
  String sessionExpiredEnterPassword(String account) {
    return '您的会话已过期。请输入密码重新连接 $account 并同步您的媒体库。';
  }

  @override
  String get yourAccount => '您的帐户';

  @override
  String get reconnecting => '正在重新连接...';

  @override
  String get wrongPassword => '密码错误';

  @override
  String trackersSynced(String list) {
    return '已同步的追踪器： $list';
  }

  @override
  String signInOnDevice(String device) {
    return '登录 $device？';
  }

  @override
  String get thisTV => '这台电视';

  @override
  String get announcements => '公告';

  @override
  String get subscribedShows => '订阅节目';

  @override
  String get noNotificationsYet => '暂无通知。\n\n点击节目旁边的铃铛图标，即可在新剧集上线时收到提醒。';

  @override
  String get hostBadge => '主持人';

  @override
  String controlGivenTo(String name) {
    return '控制权交给 $name';
  }

  @override
  String get youReTheHost => '你是主持人';

  @override
  String couldnTCreateParty(String error) {
    return '无法创建政党： $error';
  }

  @override
  String get series => '系列';

  @override
  String get movie => '电影';

  @override
  String epWithTime(String episode, String time) {
    return 'Ep $episode · $time';
  }

  @override
  String chooseChapterSemantic(String title, String subtitle) {
    return '$title， $subtitle。选择章节';
  }

  @override
  String chapterProgress(int current, int total) {
    return '第 $current / $total章';
  }

  @override
  String chapterNumber(int number) {
    return '第 $number章';
  }

  @override
  String activeSourceColon(String name) {
    return '活动源： $name';
  }

  @override
  String settingsSemantic(String name) {
    return '$name，设置';
  }

  @override
  String get enterTheCodeShownOnTV => '输入电视屏幕上显示的代码。';

  @override
  String get codeNotFoundExpired => '未找到该代码——它可能已过期。';

  @override
  String get alsoSendTrackers => '也请发送您的追踪器（AniList、MyAnimeList、Simkl）';

  @override
  String get scrollRowsOrSearch => '在“首页”页面滚动浏览，或点击底部的“搜索”。';

  @override
  String get openTitleAndPlay => '打开影片并点击播放。如果是剧集，请先选择一集。';

  @override
  String get switchSourceAtTop => '点击顶部的来源名称，切换到其他来源。';

  @override
  String get tapDownloadForOffline => '在标题上点击“下载”——稍后在“下载”下观看。';

  @override
  String get faqSourceNotWorkingQ => '某个数据源无法正常工作？';

  @override
  String get faqSourceNotWorkingA =>
      '信息源会不时更新或关闭。您可以从顶部菜单切换信息源，或查看“设置”→“信息源健康状况”。';

  @override
  String get faqSubOrDubQ => '字幕还是配音？';

  @override
  String get faqSubOrDubA => '在动漫标题上使用字幕/配音切换功能。';

  @override
  String get faqDownloadsQ => '我的下载文件在哪里？';

  @override
  String get faqDownloadsA => '设置 → 下载 — 随时离线观看。';

  @override
  String get resetPasswordBody => '请输入您的账户邮箱，我们将发送一个链接供您设置新密码。';

  @override
  String get couldnTSignIn => '无法登录';

  @override
  String get aniyomi => '阿尼约米';

  @override
  String get mihon => '米洪';

  @override
  String get tsundoku => 'Tsundoku';

  @override
  String get ireader => 'IReader';

  @override
  String get lnreader => 'LNReader';

  @override
  String get cloudStream => '云流';

  @override
  String installedCount(int count) {
    return '已安装$count ';
  }

  @override
  String installedName(String name) {
    return '已安装 $name';
  }

  @override
  String uninstalledName(String name) {
    return '已卸载 $name';
  }

  @override
  String removedName(String name) {
    return '已移除 $name';
  }

  @override
  String updatedName(String name) {
    return '已更新 $name';
  }

  @override
  String installFailed(String error) {
    return '安装失败： $error';
  }

  @override
  String uninstallFailed(String error) {
    return '卸载失败： $error';
  }

  @override
  String removeFailed(String error) {
    return '移除失败： $error';
  }

  @override
  String updateFailed(String error) {
    return '更新失败： $error';
  }

  @override
  String checkFailed(String error) {
    return '检查失败： $error';
  }

  @override
  String failedToAddRepo(String error) {
    return '添加仓库失败： $error';
  }

  @override
  String uninstallNameQuestion(String name) {
    return '卸载 $name？';
  }

  @override
  String removeNameQuestion(String name) {
    return '移除 $name？';
  }

  @override
  String updateNameToVersion(String name, String version) {
    return '$name，更新至 v$version';
  }

  @override
  String updateArrowVersion(String version) {
    return '更新 → v$version';
  }

  @override
  String get repoBaseUrl => '仓库基本 URL';

  @override
  String get repoBaseUrlHint => 'https://.../repo';

  @override
  String get pluginIndexUrl => '插件索引 URL';

  @override
  String get pluginIndexUrlHint => 'https://.../plugins.min.json';

  @override
  String get manifestUrl => '清单网址';

  @override
  String get manifestUrlHint => 'https://.../index.json';

  @override
  String get repoUrl => '仓库网址';

  @override
  String get repoUrlHint => 'https://.../repo.json';

  @override
  String get repoUrlOrShortcodeHint => 'Repository URL or shortcode';

  @override
  String get customNameOptional => '自定义名称（可选）';

  @override
  String get leaveBlankToUseRepo => '留空则使用仓库';

  @override
  String get alreadyInstalledSourcesStay => '此仓库中已安装的源代码将保持安装状态。';

  @override
  String get alreadyInstalledExtensionsStay => '从该仓库已安装的扩展程序将保持安装状态。';

  @override
  String updateAllCount(int count) {
    return '更新所有（$count）';
  }

  @override
  String updatedSourcesCount(int done, String suffix) {
    return '更新 $done 来源$suffix';
  }

  @override
  String get slow => '慢的';

  @override
  String get noResults => '没有结果';

  @override
  String get timedOut => '超时';

  @override
  String get blocked => '已阻止';

  @override
  String get notUsable => '无法使用';

  @override
  String get openThisSource => '打开此源代码';

  @override
  String nameRemovedFromSearch(String name) {
    return '从搜索中移除$name ';
  }

  @override
  String connectLabel(String label) {
    return '连接 $label';
  }

  @override
  String scanToLogInWith(String label) {
    return '在浏览器中扫描\n$label 登录';
  }

  @override
  String get anilist => '动画列表';

  @override
  String get myAnimeList => '我的动漫列表';

  @override
  String get simkl => '西姆克尔';

  @override
  String get code => '代码';

  @override
  String get signInToBackUpToCloud => '恢复到云端';

  @override
  String get signInToRestoreFromCloud => '从云端恢复';

  @override
  String get signInToUseThis => '使用此';

  @override
  String get enabled => '已启用';

  @override
  String get disabled => '已禁用';

  @override
  String sourcesCount(int count) {
    return '$count 个来源';
  }

  @override
  String removeRepoSemantic(String name) {
    return '$name，移除仓库';
  }

  @override
  String repoDisplaySemantic(String name) {
    return '$name，';
  }

  @override
  String entryInstalledSemantic(String name, String state) {
    return '$name， $state';
  }

  @override
  String repoSourcesCount(String name, int count) {
    return '$name， $count 个来源';
  }

  @override
  String repoRefreshSemantic(String name) {
    return '$name，刷新';
  }

  @override
  String repoUpdateAllSemantic(String name, int count) {
    return '$name，更新所有（$count）';
  }

  @override
  String repoRemoveSemantic(String name) {
    return '$name，移除';
  }

  @override
  String sourceUpdateSemantic(String name) {
    return '$name，更新';
  }

  @override
  String sourceUninstallSemantic(String name) {
    return '$name，卸载';
  }

  @override
  String sourceInstallSemantic(String name) {
    return '$name，安装';
  }

  @override
  String sourceSettingsSemantic(String name) {
    return '$name，设置';
  }

  @override
  String sourceRemoveSemantic(String name) {
    return '$name，移除';
  }

  @override
  String sourceEnabledSemantic(String name, String state) {
    return '$name， $state';
  }

  @override
  String titleInstalledCount(String title, int count) {
    return '已安装$title、 $count ';
  }

  @override
  String titleCheckUpdatesSemantic(String title) {
    return '$title，检查更新';
  }

  @override
  String titleRemoveRepoSemantic(String title) {
    return '$title，移除仓库';
  }

  @override
  String titleApplyUpdatesSemantic(String title, String what) {
    return '$title，应用 $what';
  }

  @override
  String get oneUpdate => '1 次更新';

  @override
  String nUpdates(int count) {
    return '$count 更新';
  }

  @override
  String percentRead(int percent) {
    return '$percent% 读取';
  }

  @override
  String get couldntLoadDownloadOptions => '无法加载下载选项';

  @override
  String selectedEpisodesOfTotal(int selected, int total) {
    return '$selected 共 $total 集';
  }

  @override
  String episodeSemantic(int number) {
    return '第 $number集';
  }

  @override
  String get textColour => '文字颜色';

  @override
  String get textOpacity => '文本不透明度';

  @override
  String get outlineStyle => '轮廓样式';

  @override
  String get ownStylingKept => '启用样式字幕时，自带样式的字幕会保留其样式';

  @override
  String get outlineColour => '轮廓颜色';

  @override
  String get outlineWidth => '轮廓宽度';

  @override
  String get positionTop => '顶部';

  @override
  String get positionBottom => '底部';

  @override
  String get subtitleSize => '尺寸';

  @override
  String get colourWhite => '白色的';

  @override
  String get colourYellow => '黄色的';

  @override
  String get colourGreen => '绿色的';

  @override
  String get colourRed => '红色的';

  @override
  String get colourBlack => '黑色的';

  @override
  String get tapToDownloadFont => '点击下载';

  @override
  String get subtitleOutlineNone => '没有任何';

  @override
  String get subtitleOutlineSoft => '柔和的阴影';

  @override
  String get subtitleOutlineOutline => '大纲';

  @override
  String get subtitleOutlineBold => '粗体轮廓';

  @override
  String get subtitleOutlineShadow => '阴影';

  @override
  String get subtitleOutlineGlow => '辉光';

  @override
  String noSubtitlesFoundFor(String query) {
    return '未找到“$query”的字幕。';
  }

  @override
  String searchFailedWithError(String error) {
    return '搜索失败： $error';
  }

  @override
  String downloadFailedWithError(String error) {
    return '下载失败： $error';
  }

  @override
  String decreaseDelay(String label) {
    return '减少 $label';
  }

  @override
  String increaseDelay(String label) {
    return '增加 $label';
  }

  @override
  String alignedDelay(String offset) {
    return '对齐 $offset';
  }

  @override
  String get subtitleSyncVoiceCaptured =>
      '语音已录制 ✓ — 播放直到字幕出现，然后点击“字幕已显示”。（您可以同时关闭此窗口。）';

  @override
  String get subtitleSyncTextCaptured => '字幕已捕获 ✓ — 现在，当您听到该台词时，点击“听到的声音”。';

  @override
  String get subtitleSyncHint => '自动同步：听到台词时点击，然后字幕出现时点击。';

  @override
  String get voiceHeard => '听到声音';

  @override
  String get subtitleSeen => '字幕已显示';

  @override
  String get contrast => '对比';

  @override
  String get saturation => '饱和';

  @override
  String get gamma => '伽玛';

  @override
  String get hue => '色调';

  @override
  String get drm => '数字版权管理';

  @override
  String get sourceFallback => '来源';

  @override
  String get expandAll => '展开全部';

  @override
  String downloadedSummary(int count, String size) {
    return '$count downloaded · $size';
  }

  @override
  String ofTotalDownloaded(int done, int total) {
    return '$done （共 $total个）';
  }

  @override
  String episodesDownloadedOfTotal(int done, int total) {
    return '已下载$done / $total ';
  }

  @override
  String removeAllEpisodesOfShow(int count, String title) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count episodes',
      one: '1 episode',
    );
    return '从此设备中移除所有“$title”中的 $_temp0 ？';
  }

  @override
  String get mangaChaptersYouDownloadAppearHere => '您下载的漫画章节会显示在这里。';

  @override
  String get parallelDownloadsSubtitle => '同时下载多少集？章节总是逐章下载。';

  @override
  String get connectionsPerDownloadSubtitle =>
      '剧集使用的片段连接数，以及章节中一次获取的页面数。数值越高，速度越快，一次获取的数据量也越大。';

  @override
  String get savingToYourFolder => '正在保存到您的文件夹…';

  @override
  String get notAvailableOfflineYet => '尚不支持离线使用';

  @override
  String get downloadFileGone =>
      'That file is gone — it may have been deleted outside the app';

  @override
  String get downloadQueued => '排队';

  @override
  String get downloadPreparing => '正在准备…';

  @override
  String get downloadFinalizing => 'Processing…';

  @override
  String downloadPausedProgress(int percent) {
    return '已暂停 · $percent%';
  }

  @override
  String downloadProgressPercent(int percent) {
    return '$percent%';
  }

  @override
  String downloadProgressPercentOfSize(int percent, String size) {
    return '$percent% 的 $size';
  }

  @override
  String get downloadCanceled => '取消';

  @override
  String get downloadFailedStatus => '失败的';

  @override
  String peerCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count peers',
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
  String get mangaDownloads => '漫画下载';

  @override
  String get novelDownloads => '小说下载';

  @override
  String get downloadingSection => '下载';

  @override
  String stopAllCount(int count) {
    return '全部停止（$count）';
  }

  @override
  String clearFailedCount(int count) {
    return '清除失败（$count）';
  }

  @override
  String stopDownloadingBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count queued chapters',
      one: '1 queued chapter',
    );
    return '取消 $_temp0。已下载的章节将保留。';
  }

  @override
  String clearedFailedCount(int count) {
    return '清除 $count 失败';
  }

  @override
  String chapterPagesProgress(int done, int total) {
    return '$done/$total pages';
  }

  @override
  String showTitleQueued(String title) {
    return '$title · 已排队';
  }

  @override
  String showTitleDownloading(String title) {
    return '$title · 正在下载…';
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
      other: '$count chapters',
      one: '1 chapter',
    );
    return '从此设备中移除所有“$title”中的 $_temp0 ？';
  }

  @override
  String chaptersWithSize(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count chapters',
      one: '1 chapter',
    );
    return '$_temp0 · $size';
  }

  @override
  String get deleteAllEpisodesTooltip => '删除所有剧集';

  @override
  String get deleteAllChaptersTooltip => '删除所有章节';

  @override
  String get cancelDownloadTooltip => '取消';

  @override
  String get removeDownloadTooltip => '消除';

  @override
  String get positionLabel => '位置';

  @override
  String get relativeTomorrow => '明天';

  @override
  String get scheduleSlotMorning => '早晨';

  @override
  String get scheduleSlotAfternoon => '下午';

  @override
  String get scheduleSlotEvening => '晚上';

  @override
  String get scheduleSlotLateNight => '深夜';

  @override
  String get nothingAiringOnThisDay => '今天没有节目播出。';

  @override
  String get nothingReleasingOnThisDay => '今天没有新片发布。';

  @override
  String get noneOfFollowedAirOnThisDay => '你追的动画今天都没有播出。';

  @override
  String get scheduleAired => '已播出';

  @override
  String get scheduleLive => '● 直播';

  @override
  String get scheduleSoon => '很快';

  @override
  String scheduleInHours(int hours) {
    return '在 $hours小时';
  }

  @override
  String scheduleInDays(int days) {
    return '在 ${days}d';
  }

  @override
  String scheduleCountDot(int count, String noun) {
    return '· $count $noun';
  }

  @override
  String get scheduleNounAiring => '晾晒';

  @override
  String get scheduleNounReleasing => '释放';

  @override
  String seriesWithDate(String date) {
    return '系列 · $date';
  }

  @override
  String movieWithDate(String date) {
    return '电影 · $date';
  }

  @override
  String todayWithDate(String date) {
    return '今天， $date';
  }

  @override
  String extensionCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count extensions',
      one: '1 extension',
    );
    return '$_temp0';
  }

  @override
  String get pasteRepoBaseUrlMihon =>
      '粘贴仓库的根 URL——应用会自动找到索引文件。直接提供 index.pb 或 index.json 的链接也可以。';

  @override
  String get pasteRepoBaseUrlTsundoku =>
      '粘贴仓库的基础 URL — 应用会自行找到索引文件。直接链接 index.pb 或 index.json 也可以。';

  @override
  String get pasteRepoBaseUrlIReader =>
      '粘贴仓库的基础 URL——应用会自行找到其 index.min.json。直接链接到 index.min.json 也可以。';

  @override
  String get pasteRepoBaseUrlAniyomi =>
      '粘贴仓库的基本 URL — 应用程序会自动附加“/index.min.json”。';

  @override
  String get pasteRepoBaseUrlAniyomiTv =>
      '粘贴仓库基本 URL — 应用程序会自动附加“/index.min.json”。';

  @override
  String get pasteRepoIndexJsonUrl =>
      '粘贴仓库的 index.json URL——该 JSON 文件列出了仓库中的每个源，而不是单个 provider.js URL。';

  @override
  String get pasteRepoIndexJsonUrlShort => '粘贴仓库的 index.json URL。';

  @override
  String get pasteCloudStreamRepoUrlFull =>
      '粘贴 CloudStream 存储库 URL — 该应用程序会加载它列出的每个源。';

  @override
  String get youCanAddRepoBackLater => '您可以稍后再添加该仓库。';

  @override
  String get failedToLoad => '加载失败';

  @override
  String failedToLoadError(String error) {
    return '加载失败： $error';
  }

  @override
  String get noSourceLoaded => '未加载源——扩展程序可能不兼容或下载失败。';

  @override
  String get repoAdded => '仓库已添加。';

  @override
  String repoAddedWithSources(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'sources',
      one: 'source',
    );
    return '仓库已添加 — $count $_temp0';
  }

  @override
  String repoAddedWithSourcesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'sources',
      one: 'source',
    );
    return '已添加仓库—— $count $_temp0 个可用。安装您需要的仓库。';
  }

  @override
  String get upToDate => '最新';

  @override
  String updatedNSources(int count) {
    return '已更新 $count 个来源';
  }

  @override
  String get enterManifestUrl => '请输入清单文件的URL。';

  @override
  String get approve => '批准';

  @override
  String get changePhoto => '更换照片';

  @override
  String get typingIsAPain => '打字很麻烦吗？';

  @override
  String get dontHaveAnAccount => '沒有帳戶？';

  @override
  String get signUp => '报名';

  @override
  String get resetLinkSent => '重置链接已发送——请检查您的电子邮件（包括垃圾邮件）。';

  @override
  String get codeExpired => '代码已过期';

  @override
  String get somethingWentWrong => '出了些问题';

  @override
  String get pairingCodeTimedOut => '配对码已过期，请重新获取。';

  @override
  String get couldntStartPairing => '无法开始配对——请检查您的连接。';

  @override
  String get approvalFailed => '审批失败，请重试。';

  @override
  String get pickAtLeastOneTracker => '至少选择一个已连接的追踪器。';

  @override
  String get sendFailedTryAgain => '发送失败，请重试。';

  @override
  String get signUpFailed => '注册失败';

  @override
  String get invalidEmailOrPassword => '无效的电子邮件或密码';

  @override
  String get authenticationFailed => '身份验证失败';

  @override
  String get couldNotReconnect => '无法重新连接';

  @override
  String get couldntUpdatePhoto => '无法更新照片';

  @override
  String welcomeToApp(String appName) {
    return '欢迎来到 $appName';
  }

  @override
  String onboardingTvSubtitle(String appName) {
    return '$appName 内置了资源，内容可立即使用。你可以随时在“设置”→“提供程序”中添加更多资源库。';
  }

  @override
  String get onboardingBuiltInReady => '内置资源可直接观看、阅读和收听';

  @override
  String get onboardingAddMoreAnytime => '随时添加更多资源库';

  @override
  String get onboardingManageProviders => '随时在“设置”→“提供程序”中管理资源';

  @override
  String get providersWaitingInSettings => '立即添加来源，或者先四处看看——“提供商”始终在“设置”中等待着您。';

  @override
  String get bufferSizeLow => '低（32 MB）— 低内存/电视';

  @override
  String get bufferSizeDefault => '默认（128 MB）';

  @override
  String get bufferSizeHigh => '高画质（512 MB）— 更流畅';

  @override
  String get bufferLengthLow => '低（15秒）— 低内存/电视';

  @override
  String get bufferLengthDefault => '默认值（60秒）';

  @override
  String get bufferLengthHigh => '高（120）—更平滑';

  @override
  String get bufferLengthMax => '最大（300秒）——最长';

  @override
  String nUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count updates available',
      one: '1 update available',
    );
    return '$_temp0';
  }

  @override
  String languageCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count languages',
      one: '1 language',
    );
    return '$_temp0';
  }

  @override
  String noExtensionsMatchQuery(String query) {
    return '没有扩展名与“$query”匹配。';
  }

  @override
  String noCloudStreamReposAddedYetTap(String add) {
    return '尚未添加任何 CloudStream 存储库。\n\n点击 $add 添加一个。';
  }

  @override
  String noCloudStreamReposAddedYetPress(String add) {
    return '尚未添加任何 CloudStream 存储库。\n\n按 $add 添加一个。';
  }

  @override
  String noProvidersMatchQuery(String query) {
    return '没有提供商与“$query”匹配。';
  }

  @override
  String noInstalledProvidersMatchQuery(String query) {
    return '没有已安装的提供商与“$query”匹配。';
  }

  @override
  String noReposAddedYetTap(String add) {
    return '尚未添加任何仓库。\n\n点击 $add 添加一个。';
  }

  @override
  String noReposAddedYetPress(String add) {
    return '尚未添加任何仓库。\n\n按 $add 添加一个。';
  }

  @override
  String get showingEveryInstalledProvider => '显示所有已安装的提供商';

  @override
  String get showingMangaNovelProviders => '显示漫画和小说提供商';

  @override
  String get mangaNovelOnly => '仅限漫画和小说';

  @override
  String get showAllProviders => '显示所有';

  @override
  String get noMangaNovelProvidersInstalled => '未安装漫画/小说提供商。';

  @override
  String alreadyInstalledSourcesFromRepoStay(String name) {
    return '来自“$name”的已安装源将保持安装状态。';
  }

  @override
  String get pluginIndexPasteHelp =>
      '粘贴插件索引的 URL——插件条目的 JSON 数组（id、名称、站点、语言、版本、url、iconUrl）。';

  @override
  String get loadingTrailer => '正在装载拖车……';

  @override
  String get trailerUnavailable => '预告片暂不可用';

  @override
  String get decoderHardwareRecommended => '硬件+（推荐）';

  @override
  String get decoderHardwareFaster => '硬件（速度更快）';

  @override
  String get decoderSoftwareCompatible => '软件（兼容性最强）';

  @override
  String get decoderAuto => '汽车';

  @override
  String get rendererAutoRecommended => '自动（推荐）';

  @override
  String get rendererGpuStandard => 'GPU——标准渲染器';

  @override
  String get rendererGpuNextExperimental => 'GPU Next——Vulkan，实验性';

  @override
  String get rendererMediacodecEmbed => 'MediaCodec 嵌入 — 修复黑屏视频';

  @override
  String get shaderStyleSharpenClean => '锐化——清晰的 1080p 源';

  @override
  String get shaderStyleDeblurSoft => '消除模糊——模糊/柔和源';

  @override
  String get shaderStyleDenoiseGrainy => '降噪——颗粒感/压缩感';

  @override
  String get shaderTierMidLight => '中端显卡——轻巧流畅';

  @override
  String get shaderTierHighHeavy => '高端GPU——更重，更锐利';

  @override
  String get closeConfirmDoubleBackLabel => '返回 — 按两次返回键退出';

  @override
  String get closeConfirmAskLabel => '最后确认——离开前务必询问。';

  @override
  String get closeConfirmExitImmediatelyLabel => '直接关闭——立即出口';

  @override
  String get zMode => 'Z Mode';

  @override
  String get zModeSubtitle =>
      'Browse from AniList and TMDB, play from your sources';

  @override
  String get metadata => 'Metadata';

  @override
  String get metadataSubtitle => 'Covers, titles and descriptions';

  @override
  String get animeMetadata => 'Anime metadata';

  @override
  String get animeMetadataSubtitle => 'Where anime and manga info comes from';

  @override
  String get videoMetadata => 'Movie & TV metadata';

  @override
  String get videoMetadataSubtitle => 'Where movie and series info comes from';

  @override
  String get malLoginForLists =>
      'Log in to MyAnimeList in Trackers to sync your lists';

  @override
  String get zModeExperimental => 'Experimental';

  @override
  String get modeAnime => 'Anime';

  @override
  String get modeMovieTv => 'Movie/TV';

  @override
  String sourceLabel(String name) {
    return 'Source: $name';
  }

  @override
  String get wrongTitle => 'Wrong title?';

  @override
  String get noSourceHasThisYet => 'No source has this yet';

  @override
  String get checkedTopSources => 'Checked your top sources — none had this';

  @override
  String get pickTheRightTitle => 'Pick the right title';

  @override
  String get searchThisSource => 'Search this source';

  @override
  String matchSaved(String name) {
    return 'Saved. Matched to $name now.';
  }

  @override
  String get chooseSource => 'Choose a source';

  @override
  String get whichOneIsIt => 'Which one is it?';

  @override
  String searchingSourceShort(String name) {
    return 'Searching $name';
  }

  @override
  String matchResultCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count results',
      one: '1 result',
    );
    return '$_temp0';
  }

  @override
  String nothingOnSource(String name) {
    return 'Nothing on $name';
  }

  @override
  String get sourceMayNotCarryIt =>
      'This source may not carry it. Try another.';

  @override
  String get currentMatchBadge => 'CURRENT';

  @override
  String get scheduleAndLists => 'Schedule & lists';

  @override
  String get scheduleHubDesc => 'What is airing, day by day';

  @override
  String get trackerCoversVideo => 'Movies and series';

  @override
  String get listKindManga => 'Manga';

  @override
  String get listKindNovel => 'Novel';

  @override
  String get listKindAnimeDesc => 'Watching, completed, planning';

  @override
  String get listKindMangaDesc => 'Reading, completed, planning';

  @override
  String get listKindNovelDesc => 'Light novels on this account';

  @override
  String get sortPopularity => 'Popular';

  @override
  String get sortScore => 'Top rated';

  @override
  String get sortTrending => 'Trending';

  @override
  String get sortNewest => 'Newest';

  @override
  String get sortTitle => 'A-Z';

  @override
  String filtersNeedProvider(String provider) {
    return 'Filters need $provider. Switch it in Settings.';
  }

  @override
  String get format => 'Format';

  @override
  String get minimumScore => 'Minimum score';

  @override
  String get searchAnime => 'Search anime';

  @override
  String get searchMoviesTv => 'Search movies & TV';

  @override
  String get searchManga => 'Search manga';

  @override
  String get searchNovels => 'Search novels';

  @override
  String get adultCatalogue => 'Adult titles in catalogue';

  @override
  String get adultCatalogueSubtitle =>
      'Let AniList, MyAnimeList and TMDB return 18+ results';

  @override
  String get enableAdultCatalogue => 'Show adult titles?';

  @override
  String get enableAdultCatalogueBody =>
      'Search and browse may return 18+ titles from your metadata provider. Simkl has no such setting and is unaffected.';

  @override
  String get adultOnly => 'Adult';

  @override
  String get yourSavedAnimeList => 'Your saved anime list';

  @override
  String get yourSavedMangaList => 'Your saved manga list';

  @override
  String get yourSavedNovelList => 'Your saved novel list';

  @override
  String get epub => 'EPUB';

  @override
  String get exportAsEpub => 'Export as EPUB';

  @override
  String chaptersDownloadedCount(int done, int total) {
    return '$done of $total chapters downloaded';
  }

  @override
  String get noChaptersDownloadedToExport =>
      'No chapters downloaded yet — download some first.';

  @override
  String get allChapters => 'All chapters';

  @override
  String get startChapter => 'Start';

  @override
  String get endChapter => 'End';

  @override
  String get includeChapterNumber => 'Include chapter number';

  @override
  String get includeChapterNumberSubtitle =>
      '\"Chapter 5: Title\" instead of just \"Title\"';

  @override
  String get fileNameLabel => 'File name';

  @override
  String get folderLabel => 'Folder';

  @override
  String exportingChapterProgress(int done, int total) {
    return 'Chapter $done of $total';
  }

  @override
  String exportedToFolder(String folder) {
    return 'Exported to $folder';
  }

  @override
  String get epubExportFailed => 'Couldn\'t save the EPUB';

  @override
  String get export => 'Export';

  @override
  String get keepDownloadsPrivate => 'Keep downloads private';

  @override
  String get keepDownloadsPrivateSubtitle =>
      'New video downloads stay inside Hutatsu instead of the Downloads folder. They are deleted when you uninstall Hutatsu. Chapters and exports are unaffected.';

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
  String get danmakuComments => '弹幕评论';

  @override
  String get danmakuCommentsSubtitle => '在视频上滚动的评论。默认关闭；儿童资料或无痕模式下永不显示。';

  @override
  String get danmakuCommentsUnavailableSubtitle => '儿童资料、无痕模式或您的资料加载之前不可用。';

  @override
  String get danmakuNoSourceSubtitle => '尚无可用的评论来源，因此无法开启弹幕。';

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
  String get bufferSectionPrefetch => '预读取与预缓存';

  @override
  String get cacheNextEpisodeEarly => 'Cache next episode early';

  @override
  String get cacheNextEpisodeEarlyDescription =>
      'Get the next episode ready near the end of this one so it starts faster. Uses a little data.';

  @override
  String nextUpHeader(int seconds) {
    return '即将播放 · $seconds秒';
  }

  @override
  String nextUpEpisodePrefix(String number) {
    return '第$number集';
  }

  @override
  String get nextEpisodeCountdown => '下一集倒计时';

  @override
  String get showNextEpisodePopup => '显示下一集弹窗';

  @override
  String get showNextEpisodePopupDescription =>
      'Show a countdown card near the end of an episode, before the next one starts. Needs autoplay next.';

  @override
  String remainingMinutesLeft(int minutes) {
    return '剩余 $minutes 分钟';
  }

  @override
  String remainingHoursMinutesLeft(int hours, int minutes) {
    return '剩余 $hours 小时 $minutes 分钟';
  }

  @override
  String remainingHoursLeft(int hours) {
    return '剩余 $hours 小时';
  }

  @override
  String continueSeasonEpisode(int season, String episode) {
    return '第$season季 第$episode集';
  }

  @override
  String get watchNow => 'Watch Now';

  @override
  String get viewDetails => 'View Details';

  @override
  String get suggestedRepositories => '推荐仓库';

  @override
  String get suggestedRepoAlreadyAdded => '已添加';

  @override
  String get suggestedRepoContainsNsfw => '包含18+';

  @override
  String get suggestedRepoNsfwUnmarked => '18+未标记';

  @override
  String get suggestedKindStreaming => '流媒体';

  @override
  String get suggestedKindManga => '漫画';

  @override
  String get suggestedKindNovel => '小说';

  @override
  String get suggestedGroupIndonesia => '印度尼西亚语';

  @override
  String get suggestedGroupArabic => '阿拉伯语';

  @override
  String get suggestedGroupFrench => '法语';

  @override
  String get suggestedGroupItalian => '意大利语';

  @override
  String get suggestedGroupGerman => '德语';

  @override
  String get suggestedGroupUkrainian => '乌克兰语';

  @override
  String get suggestedGroupTurkish => '土耳其语';

  @override
  String get suggestedGroupPortuguese => '葡萄牙语';

  @override
  String get suggestedGroupSpanish => '西班牙语';

  @override
  String get suggestedGroupHindi => '印地语';

  @override
  String get suggestedGroupBengali => '孟加拉语';

  @override
  String get suggestedGroupNordic => '北欧';

  @override
  String get suggestedGroupGeneral => '通用';

  @override
  String get suggestedGroupSpecial => '特殊';

  @override
  String get suggestedAddons => '推荐插件';

  @override
  String get suggestedStremioFunctionCatalog => '目录';

  @override
  String get suggestedStremioFunctionStream => '流媒体';

  @override
  String get suggestedStremioFunctionSubtitles => '字幕';

  @override
  String get suggestedStremioFunctionMeta => '元数据';

  @override
  String get suggestedStremioConfigurable => '可配置';

  @override
  String get suggestedStremioFreemium => '免费增值';

  @override
  String get suggestedStremioPrivacyNote => '插件会看到您的请求和 IP 地址。仅安装您信任的插件。';

  @override
  String get suggestedGroupVietnamese => '越南语';

  @override
  String get suggestedRepoCheckAvailability => '检查可用性';

  @override
  String get suggestedRepoChecking => '检查中…';

  @override
  String get suggestedRepoAvailable => '可用';

  @override
  String get suggestedRepoUnavailable => '不可用';

  @override
  String get suggestedRepoAvailabilityUnknown => '可用性未知';

  @override
  String get communityExtensionsTitle => '社区扩展';

  @override
  String get communityExtensionsUnverifiedNotice =>
      '未验证：社区扩展未经 Hutatsu 检查，绝不会自动安装。仅下载并安装你选择的扩展，逐个进行。';

  @override
  String get communityExtensionUnverified => '未验证';

  @override
  String get communityExtensionDownloadInstall => '下载并安装';

  @override
  String communityExtensionConfirmTitle(String name) {
    return '安装 $name？';
  }

  @override
  String get communityExtensionConfirmBody =>
      '此社区扩展未经验证。Hutatsu 仅检查了其包哈希、签名一致性和基本扫描。仅当你信任其来源仓库时才继续。';

  @override
  String get communityCatalogFailed => '无法加载社区目录。';

  @override
  String get communityCatalogEmpty => '没有可显示的社区扩展。';

  @override
  String get communityCatalogHidden => '此个人资料无法使用社区扩展。';

  @override
  String communityQuarantinedCount(int count) {
    return '$count 个在基本扫描后被隔离';
  }

  @override
  String communityHiddenNsfwCount(int count) {
    return '$count 个被 18+ 过滤器隐藏';
  }

  @override
  String get communityBlockScanPending => '等待基本扫描';

  @override
  String get communityBlockSignerChanged => '签名密钥已变更 — 已阻止安装';

  @override
  String get communityBlockSignerUnchecked => '尚未检查签名一致性';

  @override
  String get communityBlockHashMissing => '缺少包哈希 — 已阻止安装';

  @override
  String get communityBlockInstallerUnavailable => '安装程序尚不可用';

  @override
  String get communityBlockNsfw => '被 18+ 过滤器隐藏';

  @override
  String get communityScanPassed => '基本扫描通过';

  @override
  String get communityHashPresent => '已列出哈希';

  @override
  String get communitySignerConsistent => '签名一致';

  @override
  String get nuvioPlugins => 'Nuvio 插件';

  @override
  String get nuvioAddRepository => '添加仓库';

  @override
  String get nuvioRepositoryUrl => '仓库清单 URL';

  @override
  String get nuvioPrivacyNote =>
      'Nuvio 抓取器是第三方代码。它们仅在你开启时运行，能看到你播放的标题，并可连接自己的服务器。只启用你信任的抓取器。';

  @override
  String get nuvioScrapersEnabled => '启用 Nuvio 抓取器';

  @override
  String get nuvioNoRepositories => '尚无仓库。添加一个即可开始。';

  @override
  String get nuvioRepositoryAdded => '仓库已添加';

  @override
  String get nuvioRepositoryRemoved => '仓库已移除';

  @override
  String get nuvioRepositoryRefreshed => '仓库已刷新';

  @override
  String get nuvioDisabledByRepository => '已被仓库禁用';

  @override
  String get nuvioLimited => '受限';

  @override
  String get nuvioOwnSettingsUnsupported => '尚不支持自有设置';

  @override
  String get nuvioRequestFailed => 'Nuvio 请求失败';

  @override
  String get nuvioInstallInvalidUrl => '请输入公开的 https 清单 URL。';

  @override
  String get nuvioInstallNoUsableScrapers => '该清单未列出可用的抓取器。';

  @override
  String get nuvioInstallScraperDisabled => '此抓取器已被其仓库禁用。';

  @override
  String get nuvioInstallNotManifest => '该 URL 未返回 Nuvio 插件清单。';

  @override
  String get nuvioInstallNotRepositoryManifest => '该 URL 不是 Nuvio 插件仓库清单。';

  @override
  String get nuvioInstallStremioManifest =>
      '该 URL 不是 Nuvio 插件仓库清单。Stremio 风格的插件清单属于 Stremio 插件。';

  @override
  String get nuvioInstallOnlyPublicHttps => '只能添加公开的 https URL。';

  @override
  String get nuvioInstallRateLimited => '主机正在限制请求速率。请稍后再试。';

  @override
  String get nuvioInstallTimedOut => '请求超时。';

  @override
  String get nuvioInstallFileTooLarge => '该文件太大。';

  @override
  String nuvioInstallHttpStatus(int status) {
    return '主机返回了 HTTP $status。';
  }

  @override
  String get nuvioInstallRequestFailed => '请求失败。';

  @override
  String get nuvioInstallTooManyRedirects => '重定向过多。';

  @override
  String get hayaseInstallNotIndex => '该URL未返回Hayase扩展索引。';

  @override
  String get hayaseInstallInvalidUrl => '请输入公开https的Hayase索引URL。';

  @override
  String hayaseInstallNoSupportedFiltered(int count) {
    return '该索引未列出受支持的扩展（已过滤$count个：仅支持种子扩展；不支持NZB、字幕和WebSeed）。';
  }

  @override
  String get hayaseInstallNoSupported => '该索引未列出受支持的扩展。';

  @override
  String get hayaseInstallRefreshKept => '该索引无法刷新；已保留已安装的副本。';

  @override
  String get hayaseInstallRepositoryRemoved => '此仓库已被移除。';

  @override
  String get hayaseInstallExtensionGone => '此扩展已不在仓库中。';

  @override
  String get hayaseInstallFlaggedToggleOff => '此扩展标记为18+，且18+来源开关已关闭。';

  @override
  String get hayaseInstallCodeTooLarge => '扩展代码过大。';

  @override
  String get hayaseInstallNoSourceExport => '此扩展未导出Hayase来源。';

  @override
  String get hayaseInstallOnlyPublicHttps => '只能添加公开的 https URL。';

  @override
  String get hayaseInstallRateLimited => '主机正在限制请求速率。请稍后再试。';

  @override
  String get hayaseInstallTimedOut => '请求超时。';

  @override
  String get hayaseInstallFileTooLarge => '该文件太大。';

  @override
  String hayaseInstallHttpStatus(int status) {
    return '主机返回了 HTTP $status。';
  }

  @override
  String get hayaseInstallRequestFailed => '请求失败。';

  @override
  String get hayaseInstallTooManyRedirects => '重定向过多。';

  @override
  String get seanimeInstallInvalidUrl => '请输入公开 https 的市场或清单 URL。';

  @override
  String get seanimeInstallNotMarketplace => '该 URL 未返回 Seanime 市场。';

  @override
  String seanimeInstallNoSupportedFiltered(int count) {
    return '该市场未列出受支持的扩展（已过滤 $count 个：仅支持在线流媒体和漫画提供商）。';
  }

  @override
  String get seanimeInstallNoSupported => '该市场未列出受支持的扩展。';

  @override
  String get seanimeInstallNotManifest => '该 URL 未返回 Seanime 扩展清单。';

  @override
  String get seanimeInstallManifestRefreshKept => '该清单无法刷新；已保留已安装的副本。';

  @override
  String get seanimeInstallMarketplaceRefreshKept => '该市场无法刷新；已保留已安装的副本。';

  @override
  String get seanimeInstallRepositoryRemoved => '此仓库已被移除。';

  @override
  String get seanimeInstallExtensionGone => '此扩展已不在仓库中。';

  @override
  String seanimeInstallUnsupportedLanguage(String detail) {
    return '不支持的扩展语言：$detail。';
  }

  @override
  String get seanimeInstallFlaggedToggleOff => '此扩展标记为18+，且18+来源开关已关闭。';

  @override
  String get seanimeInstallManifestNotJson => '扩展清单不是有效的 JSON。';

  @override
  String get seanimeInstallCodeTooLarge => '扩展代码过大。';

  @override
  String seanimeInstallUnsupportedType(String detail) {
    return '不支持的 Seanime 扩展类型：$detail。仅支持在线流媒体和漫画提供商。';
  }

  @override
  String get seanimeInstallUnsupportedTypeUnknown => '不支持的 Seanime 扩展类型。';

  @override
  String get seanimeInstallManifestTypeMismatch => '扩展清单类型与其市场条目不匹配。';

  @override
  String get seanimeInstallManifestNoId => '扩展清单没有 id。';

  @override
  String get seanimeInstallManifestIdMismatch => '扩展清单 id 与其市场条目不匹配。';

  @override
  String get seanimeInstallManifestNoCode => '扩展清单不包含代码。';

  @override
  String get seanimeInstallCodeUrlNotPublicHttps => '扩展代码 URL 不是公开 https URL。';

  @override
  String get seanimeInstallOnlyPublicHttps => '只能添加公开的 https URL。';

  @override
  String get seanimeInstallRateLimited => '主机正在限制请求速率。请稍后再试。';

  @override
  String get seanimeInstallTimedOut => '请求超时。';

  @override
  String get seanimeInstallFileTooLarge => '该文件太大。';

  @override
  String seanimeInstallHttpStatus(int status) {
    return '主机返回了 HTTP $status。';
  }

  @override
  String get seanimeInstallRequestFailed => '请求失败。';

  @override
  String get seanimeInstallTooManyRedirects => '重定向过多。';

  @override
  String get shosetsuInstallInvalidUrl => '请输入公开 https 的 Shosetsu 仓库 URL。';

  @override
  String get shosetsuInstallNoUsable => '该仓库未列出可用的 Shosetsu 扩展。';

  @override
  String get shosetsuInstallRefreshKept => '该仓库无法刷新；已保留已安装的副本。';

  @override
  String get shosetsuInstallRepositoryRemoved => '此仓库已被移除。';

  @override
  String get shosetsuInstallExtensionGone => '此扩展已不在仓库中。';

  @override
  String shosetsuInstallLibraryVersionUnsupported(
    String version,
    String supported,
  ) {
    return '此扩展需要 Shosetsu 库 $version；此主机支持 $supported。';
  }

  @override
  String get shosetsuInstallFlaggedToggleOff => '此扩展标记为18+，且18+来源开关已关闭。';

  @override
  String get shosetsuInstallExtensionHashMismatch => '下载的扩展与其声明的哈希不匹配。';

  @override
  String get shosetsuInstallLibraryHashMismatch => '下载的库与其声明的哈希不匹配。';

  @override
  String get shosetsuInstallNoUsableDownloadUrl => '此扩展没有可用的下载 URL。';

  @override
  String get shosetsuInstallNoHeader => '此扩展没有 Shosetsu 标头。';

  @override
  String get shosetsuInstallHeaderIncomplete => '扩展标头未声明其 id、版本和库版本。';

  @override
  String get shosetsuInstallHeaderIdMismatch => '扩展标头 id 与索引不匹配。';

  @override
  String get shosetsuInstallHeaderVersionMismatch => '扩展标头版本与索引不匹配。';

  @override
  String get shosetsuInstallHeaderLibraryVersionMismatch => '扩展标头库版本与索引不匹配。';

  @override
  String shosetsuInstallMissingLibrary(String detail) {
    return 'MissingExtensionLibrary: $detail';
  }

  @override
  String get shosetsuInstallNotIndex => '该 URL 未返回 Shosetsu 仓库索引。';

  @override
  String get shosetsuInstallOnlyPublicHttps => '只能添加公开的 https URL。';

  @override
  String get shosetsuInstallRateLimited => '主机正在限制请求速率。请稍后再试。';

  @override
  String get shosetsuInstallTimedOut => '请求超时。';

  @override
  String get shosetsuInstallFileTooLarge => '该文件太大。';

  @override
  String shosetsuInstallHttpStatus(int status) {
    return '主机返回了 HTTP $status。';
  }

  @override
  String get shosetsuInstallRequestFailed => '请求失败。';

  @override
  String get shosetsuInstallTooManyRedirects => '重定向过多。';

  @override
  String nuvioScrapersCount(int count) {
    return '$count 个抓取器';
  }

  @override
  String get stremioDirectoryTitle => '插件目录';

  @override
  String get stremioDirectoryBrowse => '浏览插件目录';

  @override
  String get stremioDirectoryNote =>
      '可搜索的已记录插件列表。在您点按某个插件或其检查按钮之前，不会安装或获取任何内容。标记为疑似的徽章仅来自名称，未经验证。';

  @override
  String get stremioDirectorySearchHint => '搜索名称或主机';

  @override
  String stremioDirectoryCount(int count) {
    return '$count 个插件';
  }

  @override
  String get stremioDirectoryEmpty => '插件目录为空。';

  @override
  String get stremioDirectoryNoResults => '没有插件与您的搜索或筛选匹配。';

  @override
  String get stremioDirectoryLoadFailed => '无法加载插件目录。通过 URL 添加插件仍然可用。';

  @override
  String get stremioDirectoryChipIndonesia => '印度尼西亚（根据名称）';

  @override
  String get stremioDirectoryChipSubtitles => '字幕（根据名称）';

  @override
  String get stremioDirectoryBadgeRecommended => '推荐';

  @override
  String get stremioDirectoryBadgeAdult => '18+';

  @override
  String get stremioDirectoryBadgeAdultSuspected => '18+（疑似）';

  @override
  String get stremioDirectoryBadgeP2p => 'P2P';

  @override
  String get stremioDirectoryBadgeP2pSuspected => 'P2P（疑似）';

  @override
  String get stremioDirectoryBadgeConfig => '需要配置';

  @override
  String get stremioDirectoryBadgeConfigSuspected => '需要配置（疑似）';

  @override
  String get stremioDirectoryBadgeOutdated => '已过时（根据名称）';

  @override
  String get stremioDirectoryCheck => '检查';

  @override
  String get stremioDirectoryPlaceholderTitle => '占位配置';

  @override
  String get stremioDirectoryPlaceholderBody =>
      '此插件的记录 URL 包含空的占位配置，因此在您在其自己的设置页面中配置之前可能无法工作。仍要安装吗？';

  @override
  String get stremioDirectoryInstallAnyway => '仍要安装';

  @override
  String get suggestedKindAnimeManga => '动漫与漫画';

  @override
  String get seanimeExtensions => 'Seanime 扩展';

  @override
  String get seanimeAddMarketplace => '添加市场';

  @override
  String get seanimeMarketplaceUrl => '市场或清单 URL';

  @override
  String get seanimePrivacyNote =>
      'Seanime 扩展是第三方代码。仅支持在线流媒体和漫画提供者；种子、插件和自定义源条目会被过滤。扩展仅在您开启时运行，会看到您搜索、播放或阅读的标题，并可联系其自己的服务器。18+ 内容并不总是标明。仅启用您信任的扩展。';

  @override
  String get seanimeExtensionsEnabled => '启用 Seanime 扩展';

  @override
  String get seanimeNoRepositories => '尚无市场。添加一个以开始。';

  @override
  String get seanimeRepositoryAdded => '市场已添加';

  @override
  String get seanimeRepositoryRemoved => '市场已移除';

  @override
  String get seanimeRepositoryRefreshed => '市场已刷新';

  @override
  String get seanimeRequestFailed => 'Seanime 请求失败';

  @override
  String seanimeExtensionsCount(int count) {
    return '$count 个扩展';
  }

  @override
  String seanimeFilteredCount(int count) {
    return '$count 个不受支持（种子/插件/自定义源）';
  }

  @override
  String seanimeHiddenNsfwCount(int count) {
    return '$count 个已隐藏（18+ 开关关闭）';
  }

  @override
  String get seanimeOnlineStream => '在线流媒体';

  @override
  String get seanimeConfigure => '配置扩展';

  @override
  String get seanimeNeedsConfig => '需要配置';

  @override
  String get seanimeUnsupportedLanguage => '不支持的语言';

  @override
  String get shosetsuExtensions => 'Shosetsu 扩展';

  @override
  String get shosetsuAddRepository => '添加仓库';

  @override
  String get shosetsuRepositoryUrl => '仓库基础 URL';

  @override
  String get shosetsuPrivacyNote =>
      'Shosetsu 扩展是第三方 Lua 代码。扩展仅在你开启时运行，会看到你浏览和阅读的小说，并可联系其自己的服务器。Shosetsu 仓库不标记 18+ 内容，有些扩展没有可验证的完整性哈希。只启用你信任的扩展。';

  @override
  String get shosetsuExtensionsEnabled => '启用 Shosetsu 扩展';

  @override
  String get shosetsuNoRepositories => '尚无仓库。添加一个开始使用。';

  @override
  String get shosetsuRepositoryAdded => '仓库已添加';

  @override
  String get shosetsuRepositoryRemoved => '仓库已移除';

  @override
  String get shosetsuRepositoryRefreshed => '仓库已刷新';

  @override
  String get shosetsuRequestFailed => 'Shosetsu 请求失败';

  @override
  String shosetsuExtensionsCount(int count) {
    return '$count 个扩展';
  }

  @override
  String shosetsuHiddenNsfwCount(int count) {
    return '$count 个已隐藏（18+ 开关关闭）';
  }

  @override
  String get shosetsuConfigure => '配置扩展';

  @override
  String get shosetsuNeedsConfig => '有设置';

  @override
  String shosetsuUnsupportedLibVer(String libVer) {
    return '需要 Shosetsu 库 $libVer';
  }

  @override
  String get shosetsuStaleIndex => '显示已保存索引 — 无法刷新';

  @override
  String get dexTrustTitle => '验证扩展';

  @override
  String dexTrustFirstInstall(String name) {
    return '$name 从未在此设备上验证过。其仓库未声明可核对的签名者或哈希，因此安装时会记录其指纹，今后的变更将被询问。';
  }

  @override
  String dexTrustSignerChanged(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name 现在的签名者与您之前接受的不同（版本 $oldVersion 到 $newVersion）。仅当您预期发布者变更时才继续。';
  }

  @override
  String dexTrustSignerMissing(String name) {
    return '无法读取 $name 的签名者，因此无法证明与您接受的版本连续。';
  }

  @override
  String dexTrustUnsignedUpdate(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name 没有可核对的签名者，且其文件在此次更新中已变更（版本 $oldVersion 到 $newVersion）。接受将记录新指纹。';
  }

  @override
  String dexTrustHashChangedUpdate(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name 在此次更新中已变更（版本 $oldVersion 到 $newVersion）。其仓库无法证明新文件，接受将记录新指纹。';
  }

  @override
  String dexTrustLegacy(String name) {
    return '$name 在验证功能存在之前已安装，且从未在此设备上验证。在您在此接受之前不会加载。';
  }

  @override
  String dexTrustHashMismatch(String name) {
    return '此设备上 $name 的文件与您接受的指纹不再匹配。在您在此接受变更后的文件之前不会加载。';
  }

  @override
  String get dexTrustFullAccess => '扩展在应用内以完全访问权限运行。验证仅证明连续性，并不证明扩展是好的。';

  @override
  String get dexTrustPermissions => '声明的权限：';

  @override
  String get dexTrustNoPermissions => '无法读取此扩展声明的权限。';

  @override
  String dexTrustFileHash(String hash) {
    return '文件指纹：$hash';
  }

  @override
  String dexTrustSigner(String hash) {
    return '签名者指纹：$hash';
  }

  @override
  String dexTrustRepo(String repo) {
    return '仓库：$repo';
  }

  @override
  String get dexTrustAccept => '信任并安装';

  @override
  String get dexTrustRefusedHash => '已阻止：下载的文件与仓库声明的指纹不匹配。';

  @override
  String get dexTrustRefusedSigner => '已阻止：此扩展并非由仓库声明的签名者签署。';

  @override
  String get dexTrustRefusedDowngrade => '已阻止：不允许将扩展降级到旧版本。';

  @override
  String get dexTrustRefusedUnreadable => '已阻止：无法读取或验证扩展文件。';

  @override
  String get dexTrustRefusedGeneric => '已被扩展信任门阻止。已保留之前的版本。';

  @override
  String get dexQuarantineTitle => '需要验证的扩展';

  @override
  String get dexQuarantineBody => '这些扩展在此设备上，但在您逐一验证之前不会加载。';

  @override
  String get dexQuarantineVerify => '验证';

  @override
  String get dexVerifying => '正在验证扩展…';

  @override
  String get dexTrustUpdateDeferred => '某些扩展更新在安装前需要您在“来源”中验证。';

  @override
  String get dexQuarantineReasonLegacy => '在验证功能出现之前安装；在您接受之前不会加载。';

  @override
  String get dexQuarantineReasonHashMismatch => '文件在您接受后已更改；在您接受更改之前不会加载。';

  @override
  String get dexQuarantineReasonSignerChanged => '由与您接受的不同的签名者签名；在您接受之前不会加载。';

  @override
  String get dexQuarantineReasonSignerMissing =>
      '无法读取其签名者，因此无法证明连续性；在您接受之前不会加载。';

  @override
  String get dexQuarantineReasonUnreadable => '此文件无法读取或验证，因此无法加载。请卸载后从其仓库重新安装。';

  @override
  String get dexQuarantineReasonCorrupt => '无法读取验证记录；在您再次接受之前不会加载。';

  @override
  String get indexCacheStale => '正在显示已保存副本 — 无法刷新';

  @override
  String get updateCheckUnknown => '无法检查更新 — 正在显示已保存信息';

  @override
  String get stremioBadgeConfigurationRequired => '需要设置';

  @override
  String get kotatsu => 'Kotatsu';

  @override
  String get addKotatsuRepo => '添加 Kotatsu 仓库';

  @override
  String get pasteRepoBaseUrlKotatsu =>
      '粘贴仓库的基础 URL，应用会自行找到其 index.min.json。直接指向 index.min.json 的链接也可以。';

  @override
  String get kotatsuUnsupportedRepo =>
      '不支持的 Kotatsu 仓库格式。仅支持经典插件 JAR 索引（包含插件条目的 index.min.json）。';

  @override
  String get kotatsuRepoLoadFailed => '无法加载此仓库。';

  @override
  String get kotatsuInstallFailed => '无法安装此插件。已保留之前的版本。';

  @override
  String kotatsuInstalledSources(int n) {
    return '插件已安装：$n 个来源。在“已安装”中启用你需要的来源。';
  }

  @override
  String kotatsuEntrySummary(String version, int manga, int novel) {
    return 'v$version · $manga 个漫画来源 · $novel 个小说（跳过）';
  }

  @override
  String get kotatsuNoRepos => '尚未添加 Kotatsu 仓库。\n点按“添加 Kotatsu 仓库”来添加。';

  @override
  String get kotatsuNoInstalled => '未安装 Kotatsu 来源。';

  @override
  String get hayaseExtensions => 'Hayase 扩展';

  @override
  String get hayaseAddIndex => '添加索引';

  @override
  String get hayaseIndexUrl => 'Hayase 索引 URL';

  @override
  String get hayasePrivacyNote =>
      'Hayase 扩展是查找种子发布的第三方代码。仅支持种子扩展；NZB、字幕和 WebSeed 条目会被过滤。扩展仅在您开启时运行，会看到您搜索和播放的标题，并可联系其自己的服务器。种子播放是点对点的，需要先接受隐私警告。18+ 内容并不总是标明。仅启用您信任的扩展。';

  @override
  String get hayaseExtensionsEnabled => '启用 Hayase 扩展';

  @override
  String get hayaseNoRepositories => '尚无索引。添加一个即可开始。';

  @override
  String get hayaseRepositoryAdded => '索引已添加';

  @override
  String get hayaseRepositoryRemoved => '索引已移除';

  @override
  String get hayaseRepositoryRefreshed => '索引已刷新';

  @override
  String get hayaseRequestFailed => 'Hayase 请求失败';

  @override
  String hayaseExtensionsCount(int count) {
    return '$count 个扩展';
  }

  @override
  String hayaseFilteredCount(int count) {
    return '$count 个不受支持（NZB/字幕/WebSeed）';
  }

  @override
  String hayaseHiddenNsfwCount(int count) {
    return '$count 个已隐藏（18+ 开关关闭）';
  }

  @override
  String get hayaseAndroidOnly =>
      '种子播放和下载需要 Android 种子引擎，而此平台没有。可以在此管理索引和扩展，但 Hayase 来源不会在此设备上出现或播放。';

  @override
  String hayaseCredentialOptions(int count) {
    return '已忽略 $count 个凭据选项';
  }

  @override
  String get torrentPrivacyTitle => '点对点隐私';

  @override
  String get torrentPrivacyBody =>
      '种子会直接与其他人（对等节点）连接。您的 IP 地址将对对等节点、跟踪器和 DHT 可见，并且在种子播放或下载期间，您的设备会上传数据块。停止播放、暂停或取消下载、关闭点对点连接或切换个人资料都会关闭连接；之后不会在后台继续做种。因关闭应用而中断的下载只会为允许点对点连接的同一个人资料恢复，已暂停的下载绝不会自行恢复。您的网络和当地法律是否允许使用种子，由您负责。允许此个人资料使用点对点连接吗？';

  @override
  String get torrentPrivacyAllow => '允许点对点';

  @override
  String get torrentPrivacyDecline => '暂不';

  @override
  String get torrentPrivacyAllowed => '此个人资料已允许点对点';

  @override
  String get torrentPrivacyOff => '此个人资料已关闭点对点';

  @override
  String get torrentClearCache => '清除种子缓存';

  @override
  String get torrentCacheCleared => '种子缓存已清除';

  @override
  String get suggestedKindMusic => '音乐';

  @override
  String get echoExtensions => 'Echo 扩展';

  @override
  String get echoMusicExtensions => '音乐扩展';

  @override
  String get echoMusicExtensionsAndroidOnly => '音乐扩展（仅 Android）';

  @override
  String get echoAddIndex => '添加索引';

  @override
  String get echoIndexUrl => 'Echo 索引 URL';

  @override
  String get echoPrivacyNote =>
      'Echo 扩展是具有完整应用访问权限的第三方 Android 代码。仅支持音乐扩展；歌词、跟踪器、下载器和非音乐条目会被过滤。扩展仅在您开启并确认信任后下载，并能看到您搜索和播放的曲目。不会进行登录，也不会向扩展提供凭据，因此需要账户的扩展可能无法播放。18+ 内容并非总是标明。仅启用您信任的扩展。 也支持歌词扩展；点按“歌词”会将正在播放的曲目发送到你启用的歌词扩展。';

  @override
  String get echoExtensionsEnabled => '启用 Echo 扩展';

  @override
  String get echoNoRepositories => '尚无索引。添加一个开始使用。';

  @override
  String get echoRepositoryAdded => '已添加索引';

  @override
  String get repositoryAlreadyInProfile => '此仓库已在您的个人资料中。';

  @override
  String get removeRepositoryLastOwner =>
      '这是使用此仓库的最后一个个人资料，因此它将从此设备中删除，其已安装的扩展也将被卸载。';

  @override
  String get removeRepositoryOtherProfilesKeep =>
      '其他个人资料仍在使用此仓库，因此它及其已安装的扩展将保留在此设备上供他们使用。';

  @override
  String get echoRepositoryRemoved => '已删除索引';

  @override
  String get echoRepositoryRefreshed => '已刷新索引';

  @override
  String get echoRequestFailed => 'Echo 请求失败';

  @override
  String get stremioRequestFailed => 'Stremio 请求失败';

  @override
  String echoExtensionsCount(int count) {
    return '$count 个扩展';
  }

  @override
  String echoFilteredCount(int count) {
    return '$count 个不受支持（跟踪器/其他/非音乐）';
  }

  @override
  String echoHiddenNsfwCount(int count) {
    return '$count 个已隐藏（18+ 开关关闭）';
  }

  @override
  String get echoAndroidOnly =>
      'Echo 扩展是 Android 代码，无法在此平台上运行。可以在此处管理索引，但扩展不会在此设备上安装或播放。';

  @override
  String get echoSearchTracks => '搜索曲目';

  @override
  String get echoLyrics => '歌词';

  @override
  String get echoLyricsLoading => '正在加载歌词…';

  @override
  String get echoLyricsNone => '未找到这首歌的歌词。';

  @override
  String get echoSearchHint => '歌曲或艺人';

  @override
  String get echoNoTracks => '尚无曲目。使用已启用的扩展搜索。';

  @override
  String get echoNoActiveExtensions => '没有已启用的 Echo 扩展。在下方添加索引并开启一个。';

  @override
  String get echoInstalled => '已安装';

  @override
  String get echoUpdateExtension => '更新扩展';

  @override
  String get echoBrowseCatalog => '浏览目录';

  @override
  String get echoCatalogUnavailable => '此个人资料无法使用目录。';

  @override
  String get echoCatalogUnsupported => '此扩展没有可浏览的目录。';

  @override
  String get echoCatalogEmpty => '这里还没有内容。';

  @override
  String get echoPlayAll => '全部播放';

  @override
  String get echoRadio => '电台';

  @override
  String get echoKindTrack => '歌曲';

  @override
  String get echoKindAlbum => '专辑';

  @override
  String get echoKindArtist => '艺人';

  @override
  String get echoKindPlaylist => '播放列表';

  @override
  String get echoLibrary => '音乐库';

  @override
  String get echoFavorites => '收藏';

  @override
  String get echoPlaylists => '播放列表';

  @override
  String get echoHistory => '播放历史';

  @override
  String get echoNoFavorites => '暂无收藏。点按歌曲上的爱心。';

  @override
  String get echoNoPlaylists => '暂无播放列表。';

  @override
  String get echoNoHistory => '尚未播放任何内容。';

  @override
  String get echoCreatePlaylist => '新建播放列表';

  @override
  String get echoPlaylistName => '播放列表名称';

  @override
  String get echoAddToPlaylist => '添加到播放列表';

  @override
  String get echoPlayNext => '下一首播放';

  @override
  String get echoAddToQueue => '添加到队列';

  @override
  String get echoQueue => '队列';

  @override
  String get echoShuffle => '随机播放';

  @override
  String get echoRepeatOff => '关闭重复';

  @override
  String get echoRepeatAll => '重复全部';

  @override
  String get echoRepeatOne => '单曲循环';

  @override
  String get echoClearHistory => '清除历史';

  @override
  String get echoClearUpcoming => '清除后续队列';

  @override
  String get echoRemoveFromQueue => '从队列移除';

  @override
  String get echoDeletePlaylist => '删除播放列表';

  @override
  String get echoRenamePlaylist => '重命名播放列表';

  @override
  String get echoAddFavorite => '添加到收藏';

  @override
  String get echoRemoveFavorite => '从收藏移除';

  @override
  String get echoLibraryIncognito => '无痕模式已开启：不记录播放历史，音乐库保存会被丢弃。';

  @override
  String get echoLibrarySaveFailed => '无法保存到音乐库。';

  @override
  String get echoRemoveFromPlaylist => '从播放列表移除';

  @override
  String get echoNowPlaying => '正在播放';

  @override
  String get echoOpenPlayer => '打开播放器';

  @override
  String get echoResolving => '正在加载歌曲…';

  @override
  String get echoPlaybackError => '无法播放这首歌曲。';

  @override
  String get echoSeekBack => '后退10秒';

  @override
  String get echoSeekForward => '前进10秒';

  @override
  String get echoLyricsNotFound => '未找到此曲目的同步歌词。';

  @override
  String get echoLyricsRateLimited => '歌词查找受到速率限制。请稍后再试。';

  @override
  String get echoLyricsUnavailable => '歌词暂时不可用。';

  @override
  String get echoLyricsKaraoke => '卡拉OK';

  @override
  String get echoVisualizer => '可视化';

  @override
  String get echoSmartQueue => '智能队列';

  @override
  String get echoUpNext => '接下来播放';

  @override
  String get echoPreviouslyPlayed => '之前播放';

  @override
  String get echoMoveUp => '上移';

  @override
  String get echoMoveDown => '下移';

  @override
  String get echoCurrentTrack => '当前曲目';

  @override
  String echoQueuePosition(int current, int total) {
    return '第$current首，共$total首';
  }

  @override
  String get echoPrevious => '上一首';

  @override
  String get echoStop => '停止';

  @override
  String get statistics => '统计';

  @override
  String get statisticsSubtitle => '你的本地 Wrapped';

  @override
  String statsSinceRecording(String date) {
    return '自 $date 开始记录以来';
  }

  @override
  String get statsLocalOnly => '仅存储在此设备上。不会发送或同步任何数据。';

  @override
  String get statsPeriodMonth => '本月';

  @override
  String get statsPeriodYear => '本年';

  @override
  String get statsPeriodAll => '全部';

  @override
  String get statsRecordedTime => '记录时间';

  @override
  String get statsEstimatedTime => '估计时间';

  @override
  String get statsUnknownDuration => '已完成，时长未知';

  @override
  String statsEpisodesFinished(int count) {
    return '已完成剧集：$count';
  }

  @override
  String statsChaptersFinished(int count) {
    return '已完成章节：$count';
  }

  @override
  String statsPagesRead(int count) {
    return '已读页数：$count';
  }

  @override
  String statsCurrentStreak(int count) {
    return '当前连续天数：$count';
  }

  @override
  String statsLongestStreak(int count) {
    return '最长连续天数：$count';
  }

  @override
  String get statsTopGenre => '最常看的类型';

  @override
  String statsGenreCoverage(int percent) {
    return '$percent% 的记录时间有类型信息';
  }

  @override
  String get statsTopFormat => '最常看的形式';

  @override
  String get statsTopTitle => '最常看的作品';

  @override
  String get statsNoGenreData => '尚不清楚';

  @override
  String get statsEmpty => '尚无记录。观看或阅读后会显示在这里。';

  @override
  String get statsEmptyPeriod => '此期间没有记录。';

  @override
  String get statsLegacyTitle => '此设备上的历史';

  @override
  String statsLegacyBody(int watch, int read) {
    return '历史中有 $watch 部看过的和 $read 部读过的作品，包括开始记录之前的作品。过去的时间无法重建，因此不计入上面的数字。';
  }

  @override
  String get statsDownloadsDeferred => '下载尚未包含：它们属于整个设备，而非单个资料。';

  @override
  String get statsShareWrapped => '分享 Wrapped';

  @override
  String get statsWrappedTitle => '我的 Hutatsu Wrapped';

  @override
  String statsInvalidEntries(int count) {
    return '跳过了 $count 条无法读取的记录。';
  }

  @override
  String statsDurationSeconds(int count) {
    return '$count 秒';
  }

  @override
  String statsDurationMinutes(int count) {
    return '$count 分钟';
  }

  @override
  String statsDurationHoursMinutes(int hours, int minutes) {
    return '$hours 小时 $minutes 分钟';
  }

  @override
  String get statsRecordedCaveat =>
      '记录时间按内容秒数计算：2倍速以内全额计算，更快的播放最多按真实时间的两倍计算（所有标题合计），拖动进度不计算。漫画时间按每页20秒估算，合计每两秒最多计算一页。';

  @override
  String get statsSharePeriodMonth => '周期：本月';

  @override
  String get statsSharePeriodYear => '周期：今年';

  @override
  String get statsSharePeriodAll => '周期：全部记录时间';

  @override
  String statsCurrentStreakAllTime(int count) {
    return '当前连续记录，全时段（天）：$count';
  }

  @override
  String statsLongestStreakAllTime(int count) {
    return '最长连续记录，全时段（天）：$count';
  }

  @override
  String get smartDownloads => '智能下载';

  @override
  String get smartDownloadsSubtitle => '自动准备你追更作品的下一集或下一章，仅限此个人资料。';

  @override
  String smartNextCount(int count) {
    return '保留接下来 $count 个';
  }

  @override
  String get smartWifiOnly => '仅 Wi-Fi';

  @override
  String get smartWifiOnlySubtitle => '智能下载仅在非计费网络上开始。网络变化时不会停止正在进行的下载。';

  @override
  String get smartStorageCap => '智能存储上限';

  @override
  String get smartNoCap => '无上限';

  @override
  String smartCapGb(int gb) {
    return '$gb GB';
  }

  @override
  String smartPoolUsage(String used, String cap) {
    return '智能下载：$cap 中的 $used（不计手动下载）';
  }

  @override
  String smartPoolUsageNoCap(String used) {
    return '智能下载：$used（不计手动下载）';
  }

  @override
  String get smartDeleteFinished => '看完后删除';

  @override
  String get smartDeleteFinishedSubtitle => '看完后删除智能下载。置顶和手动下载永不自动删除。';

  @override
  String get smartWaitingWifi => '等待 Wi-Fi';

  @override
  String get smartStorageFull => '智能存储已满——请手动删除或提高上限。手动下载仍可使用。';

  @override
  String get smartUnknownSize =>
      '部分智能下载大小未知（自定义文件夹），在大小确定前暂停新的智能下载。 删除大小未知的下载即可解除暂停。';

  @override
  String get smartBudget => '下载存储预算';

  @override
  String smartBudgetUsage(String used, String budget, String remaining) {
    return '全部下载：$used / $budget（剩余 $remaining，手动下载也计入）';
  }

  @override
  String smartBudgetUsageNoLimit(String used) {
    return '全部下载：$used（手动下载也计入）';
  }

  @override
  String smartBudgetUnknown(int count) {
    return '$count 个大小未知';
  }

  @override
  String get smartBudgetExceeded =>
      '已达到下载预算——智能下载已暂停。请自行删除或提高预算；不会自动删除任何文件。手动下载仍可使用。';

  @override
  String get smartBudgetUnknownSize =>
      '部分下载大小未知，在大小确定或关闭预算前智能下载暂停。手动下载仍可使用。 删除大小未知的下载即可解除暂停。';

  @override
  String get smartCapCorrupt =>
      '无法读取已保存的智能存储上限，智能下载因此暂停。使用 − / + 按钮设置新上限或将其关闭。手动下载仍可使用。';

  @override
  String get smartBudgetCorrupt =>
      '无法读取已保存的下载预算，智能下载因此暂停。使用 − / + 按钮设置新预算或将其关闭。手动下载仍可使用。';

  @override
  String get smartLimitsNote => '应用打开时运行。章节在前台逐个下载。Torrent 和 DASH 与手动下载遵循相同限制。';

  @override
  String get smartPin => '置顶（保留）';

  @override
  String get smartUnpin => '取消置顶';

  @override
  String get transferTitle => '转移到另一台设备';

  @override
  String get transferSubtitle => '通过家庭 Wi-Fi 转移媒体库、历史和个人资料';

  @override
  String get transferReceiveHere => '在此设备上接收';

  @override
  String get transferSendFromHere => '从此设备发送';

  @override
  String get transferSendToDevice => '发送到显示二维码的设备';

  @override
  String get transferReceiveFromDevice => '从显示二维码的设备接收';

  @override
  String get transferChooseProfile => '要发送的个人资料';

  @override
  String get transferSourcesNote => '扩展和来源不会转移。请在新设备上重新安装。登录和令牌永不转移。';

  @override
  String get transferIncognitoNote => '无痕模式已开启。如果继续，现有的历史仍会被发送。';

  @override
  String get transferScanQr => '扫描二维码';

  @override
  String get transferShowQrHint => '在另一台设备上打开“转移到另一台设备”并扫描此码。';

  @override
  String transferExpiresIn(int seconds) {
    return '代码将在 $seconds 秒后过期';
  }

  @override
  String get transferWaiting => '正在等待另一台设备…';

  @override
  String get transferSasTitle => '核对代码';

  @override
  String transferSasBody(String peer) {
    return '两台设备必须显示相同的代码。已连接到 $peer。';
  }

  @override
  String get transferSasMatch => '代码一致';

  @override
  String get transferSasReject => '代码不一致';

  @override
  String get transferPreviewTitle => '转移前预览';

  @override
  String transferPreviewNew(int count) {
    return '$count 个新项目';
  }

  @override
  String transferPreviewUpdated(int count) {
    return '$count 个被更新的历史更新';
  }

  @override
  String transferPreviewExisting(int count) {
    return '$count 个已在此处';
  }

  @override
  String transferPreviewConflicts(int count) {
    return '$count 个冲突保持此处原样';
  }

  @override
  String transferPreviewRejected(int count) {
    return '$count 个项目被拒绝';
  }

  @override
  String transferPreviewSettings(int count) {
    return '$count 项设置不同';
  }

  @override
  String get transferApplySettings => '同时应用不同的设置';

  @override
  String get transferTargetProfile => '将项目放入个人资料';

  @override
  String transferCreateProfile(String name) {
    return '创建个人资料 $name';
  }

  @override
  String get transferProfileNoPin => '转移的个人资料到达时没有 PIN。如需要，请在此设备上重新锁定。';

  @override
  String get transferCommit => '将项目转移到此处';

  @override
  String get transferCancel => '取消';

  @override
  String transferWorking(int done, int total) {
    return '正在转移… $done/$total';
  }

  @override
  String get transferDone => '完成。项目已合并；此处未删除任何内容。';

  @override
  String get transferDoneAlready => '此前已转移。没有任何内容被应用两次。';

  @override
  String get transferFailed => '转移失败。没有任何更改。';

  @override
  String get transferErrorExpired => '此转移代码已过期或已被使用。请创建新的二维码。';

  @override
  String get transferErrorRefused => '转移已被拒绝。没有任何更改。';

  @override
  String get transferErrorTimeout => '转移超时。没有任何更改。';

  @override
  String get transferErrorBadQr => '该二维码不匹配。请创建新的二维码。';

  @override
  String get transferErrorUpdate => '请在两台设备上更新 Hutatsu 以转移数据。';

  @override
  String get transferErrorTooLarge => '此资料库太大，无法一次转移。';

  @override
  String get transferErrorDisconnected => '另一台设备已断开连接。没有任何更改。';

  @override
  String get transferErrorNoNetwork => '请先将此设备连接到 Wi-Fi。';

  @override
  String get transferNothing => '没有新内容可转移。';

  @override
  String transferDirectionSend(String peer) {
    return '正在发送到 $peer';
  }

  @override
  String transferDirectionReceive(String peer) {
    return '正在从 $peer 接收';
  }

  @override
  String get transferCommitting => '正在保存到此设备…此步骤无法取消。';

  @override
  String get transferErrorAdoptFailed => '项目已保存，但无法添加个人资料。请重启应用并检查您的个人资料。';

  @override
  String get transferGuestBucketNote => '您尚未登录：项目将进入此设备上的访客数据，不会创建账户个人资料。';

  @override
  String transferPreviewAdultRejected(int count) {
    return '已为儿童个人资料拒绝 $count 个成人项目';
  }

  @override
  String transferPreviewSenderKids(String value) {
    return '发送方资料为儿童：$value';
  }

  @override
  String transferPreviewTargetKids(String value) {
    return '目标资料为儿童：$value';
  }

  @override
  String get transferErrorPreviewStale => '审查期间此设备上的数据发生了变化。未做任何更改；请重新开始传输。';

  @override
  String get transferPairNote => '一台设备显示二维码，另一台用手机摄像头扫描。不支持电视到电视和桌面端。';

  @override
  String get smartCollections => '智能收藏';

  @override
  String get newSmartCollection => '新建智能收藏';

  @override
  String get editSmartCollection => '编辑智能收藏';

  @override
  String get smartCollectionNameHint => '例如：未看的动作';

  @override
  String get smartLocalOnlyNote => '智能收藏仅保存在此设备上供此个人资料使用，不会同步到你的账户。';

  @override
  String get smartMatchAll => '匹配全部规则';

  @override
  String get smartMatchAny => '匹配任一规则';

  @override
  String get smartAddRule => '添加规则';

  @override
  String get smartNoRules => '尚无规则。没有规则的收藏不匹配任何内容——添加一条规则来填充它。';

  @override
  String get smartRuleGenre => '类型';

  @override
  String get smartRuleWatchStatus => '我的状态';

  @override
  String get smartRulePublicationStatus => '发布状态';

  @override
  String get smartRuleCatalogueScore => '目录评分 (0-100)';

  @override
  String get smartRuleUserScore => '我的评分';

  @override
  String get smartRuleYear => '发行年份';

  @override
  String get smartRuleSource => '来源';

  @override
  String get smartRuleSavedFrom => '保存自';

  @override
  String get smartRuleMediaType => '类型';

  @override
  String get smartRuleUnwatched => '尚未开始';

  @override
  String get smartRuleStaleDays => '多日未触碰';

  @override
  String smartStaleSummary(int days) {
    return '至少 $days 天未触碰';
  }

  @override
  String get smartGenreAnyNote => '如果标题具有所选类型中的任意一种，则匹配。';

  @override
  String get smartYearUnknownNote =>
      '已知发行年份的已保存标题可以被判断；没有年份的旧标题在你再次打开其详情之前计为未知。 以前保存的标题，或来源未提供发行年份的标题，无法被年份规则判断。现在保存的标题会在来源提供时带上年份。';

  @override
  String get smartPreviewTitle => '预览';

  @override
  String smartPreviewMatched(int count) {
    return '$count 个标题匹配';
  }

  @override
  String smartPreviewUnknown(int count) {
    return '$count 个标题无法判断（缺少数据）';
  }

  @override
  String smartPreviewGated(int count) {
    return '此个人资料隐藏了 $count 个成人标题';
  }

  @override
  String get smartPreviewEmpty => '尚无标题匹配这些规则。';

  @override
  String get smartPreviewAllUnknown => '没有匹配项，且一些标题因缺少数据无法判断。';

  @override
  String get smartDeleteCollection => '删除智能收藏';

  @override
  String smartDeleteConfirm(String name) {
    return '删除 $name？你的标题会保留；只有这组规则会消失。';
  }

  @override
  String get smartSaveFailed => '无法保存。名称可能已被使用，或已达到上限。';

  @override
  String smartRuleLimit(int count) {
    return '每个收藏最多 $count 条规则。';
  }

  @override
  String get smartMin => '最小';

  @override
  String get smartMax => '最大';

  @override
  String get smartDays => '天';

  @override
  String get smartInvalidRange => '输入有效范围（最小值不高于最大值）。';

  @override
  String get smartPickValues => '选择值';

  @override
  String get smartCustomValueHint => '添加你自己的值';

  @override
  String get smartRemoveRule => '删除规则';

  @override
  String smartMoreTitles(int count) {
    return '还有 $count 个';
  }

  @override
  String get smartPubOngoing => '连载中';

  @override
  String get smartPubCompleted => '已完结';

  @override
  String get smartPubHiatus => '休刊';

  @override
  String get smartPubCancelled => '已取消';

  @override
  String get smartPubUnknown => '未知';

  @override
  String get smartTypeManga => '漫画';

  @override
  String get smartTypeNovel => '小说';

  @override
  String get smartUnreadableNote =>
      '无法读取此设备上的智能收藏（可能来自较新的版本）。它们将被原样保留；创建和编辑已暂停。';

  @override
  String get smartCorruptNote => '此设备上的部分智能收藏无法读取，已原样保留。显示的收藏仍可使用，创建和编辑未暂停。';

  @override
  String smartOrderTruncated(int count) {
    return '$count 个匹配的标题无法纳入记住的顺序（已达上限或 id 不可用）。';
  }

  @override
  String get becauseYou => '因为你…';

  @override
  String becauseYouFinished(String title, String genres) {
    return '因为你看完了$title · $genres';
  }

  @override
  String becauseYouWatching(String title, String genres) {
    return '因为你正在看$title · $genres';
  }

  @override
  String becauseYouReading(String title, String genres) {
    return '因为你正在读$title · $genres';
  }

  @override
  String get becauseYouToggleSubtitle => '根据你看完、正在追或已弃的类型，在本机计算的个人推荐。';

  @override
  String get liveActivityDownloading => '正在下载';

  @override
  String get liveActivityNowPlaying => '正在播放';

  @override
  String get liveActivityPaused => '已暂停';

  @override
  String get liveActivityQueued => '等待下载';

  @override
  String liveActivityDownloadsCount(int count) {
    return '$count 个下载';
  }

  @override
  String get liveActivityShowTitles => '在实时活动中显示标题';

  @override
  String get liveActivityShowTitlesBody =>
      '允许已确认安全的标题显示在 iOS 锁定屏幕和灵动岛上。下载和敏感标题始终使用通用名称。';

  @override
  String get liveActivityFinalizing => '处理中…';

  @override
  String get liveActivityStale => '打开 Hutatsu 刷新';

  @override
  String get liveActivityReconnect => '打开 Hutatsu 重新连接';

  @override
  String get liveActivityTvRemote => '电视遥控';

  @override
  String get siriSpotlightTitle => 'Siri 与 Spotlight';

  @override
  String get siriSpotlightBody =>
      '让 Siri 和快捷指令继续观看或搜索标题，并将你的媒体库索引到 Spotlight。成人标题、未确认适合儿童的标题和无痕模式永远不会被索引。';

  @override
  String get spotlightInLibrary => '在你的 Hutatsu 媒体库中';

  @override
  String get siriNothingToContinue => '暂无可继续观看的内容';

  @override
  String get bgTasksTitle => '后台检查与下载';

  @override
  String get bgTasksBody =>
      '让 iOS 唤醒 Hutatsu 检查新剧集并继续智能下载。是否运行以及何时运行由 iOS 决定，时间从不保证；儿童资料和无痕模式下永不运行。';

  @override
  String get bgWifiOnlyTitle => '后台下载仅限 Wi-Fi';

  @override
  String get bgWifiOnlyBody => '仅在 Wi-Fi 下继续后台下载，电量低或低电量模式时暂停。';

  @override
  String get widgetShowTitles => '在小组件中显示标题';

  @override
  String get widgetShowTitlesBody =>
      '允许继续观看小组件显示标题和封面。儿童资料和敏感标题始终为通用显示；无痕模式会清空它。';

  @override
  String get widgetAddTitle => '添加继续观看小组件';

  @override
  String get widgetAddBody => '请启动器固定继续观看小组件。部分启动器不支持此功能；Kids 个人资料和无痕模式无法添加。';

  @override
  String get widgetAddUnsupported => '此启动器无法添加小组件。请长按主屏幕，并从小组件列表中添加。';

  @override
  String get widgetStatusChecking => '正在检查已安装的小部件…';

  @override
  String get widgetStatusUnknown => '已安装的小部件：未知';

  @override
  String widgetInstalledCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个继续观看小部件已安装',
      one: '$count 个继续观看小部件已安装',
    );
    return '$_temp0';
  }

  @override
  String get widgetAddRequested => '已向启动器发出请求——请在那里确认添加小部件。它尚未安装。';

  @override
  String get shareExtensionTitle => '分享到 Hutatsu';

  @override
  String get shareExtensionBody =>
      '允许 分享表单将链接和文本发送到 Hutatsu 进行搜索或保存。儿童资料不会接收任何内容；无痕模式只能搜索，永不保存。';

  @override
  String get savedLinksTitle => '已保存的链接';

  @override
  String get savedLinksEmpty => '尚无已保存的链接。从其他应用将链接分享到 Hutatsu 并选择保存。';

  @override
  String get savedLinkSaved => '链接已保存';

  @override
  String get widgetOpenToContinue => '打开 Hutatsu 继续观看';

  @override
  String get widgetEpisode => '剧集';

  @override
  String widgetEpisodeNumber(String number) {
    return '第 $number 集';
  }

  @override
  String widgetMinutesLeft(int minutes) {
    return '还剩 $minutes 分钟';
  }

  @override
  String get widgetUnderMinuteLeft => '还剩不到一分钟';

  @override
  String get analyticsTitle => '使用分析';

  @override
  String get analyticsBody =>
      '屏幕名称加 Firebase 应用/设备/会话数据；适用于整个设备，访客、Kids 和无痕模式下关闭';

  @override
  String get analyticsDisclosure =>
      '开启且你以非 Kids 个人资料登录时，Hutatsu 会向 Google Firebase 发送应用屏幕名称（例如 /settings）以及 Firebase 的自动应用、设备和会话数据。还会仅以固定标签发送详情页漏斗阶段（查看/播放/下载/收藏、结果、内容类别、手机/TV、主视觉/剧集/详情页）；相同标签可能作为面包屑出现在崩溃报告中。不会发送标题、搜索、帐户名称或 ID 以及个人资料 ID。访客、Kids 个人资料和无痕模式始终关闭。关闭后会停止后续收集并清除此设备上排队的 Analytics 数据；已发送给 Google 的数据无法从应用中撤回。开启崩溃报告退出也会停止这些漏斗阶段和面包屑，关闭此开关也会停止崩溃报告中的漏斗面包屑。此开关控制 Analytics 和性能监控，不控制崩溃报告或通知。';

  @override
  String get appCheckTitle => '应用完整性检查（监控模式）';

  @override
  String get appCheckBody => 'Firebase App Check 会验证这是正版 Hutatsu 应用；仅监控，绝不阻止功能';

  @override
  String get appCheckDisclosure =>
      '当你使用非 Kids 资料登录且无痕模式关闭时，Hutatsu 会请 Google Firebase App Check 验证请求来自未经篡改的正版应用（Android 上为 Play Integrity，iOS 上为 App Attest/DeviceCheck）。这只是监控模式：不会阻止任何内容，验证失败时应用仍照常工作。不会发送标题、搜索记录、账号或资料 ID。访客、Kids 资料和无痕模式永远不会启动它；如果在启动后切换到其中之一，Hutatsu 会停止请求新令牌，直到你切回或重启应用。在 Apple TV 上不可用并保持关闭。';

  @override
  String get performanceTitle => '性能监控';

  @override
  String get performanceBody =>
      '静态的启动和屏幕渲染计时跟踪；与 Analytics 使用同一开关，访客、Kids 和无痕模式下关闭';

  @override
  String get performanceDisclosure =>
      '当您使用非 Kids 个人资料登录、无痕模式关闭且上方 Analytics 开关打开时，Hutatsu 会向 Google Firebase Performance Monitoring 发送仅带静态名称的计时跟踪（应用启动和屏幕渲染）以及 Firebase 的自动应用和设备性能数据。自动网络请求监控已禁用，不会发送标题、搜索、URL、帐户或个人资料 ID 以及自定义属性。访客、Kids 个人资料、无痕模式和关闭 Analytics 开关始终使其保持关闭；切换到其中任一状态会停止收集并丢弃进行中的跟踪，但已发送给 Google 的数据无法从应用中撤回。在 Apple TV 上不可用并保持关闭。';

  @override
  String get sourceTransparencyTitle => '来源与画质';

  @override
  String get sourceTransparencyBody => '每个来源对本集的报告。未知表示尚未检查，并不表示缺失。';

  @override
  String get checkSources => '检查来源';

  @override
  String get checkingSources => '正在检查来源…';

  @override
  String get sourceAvailable => '可用';

  @override
  String get sourceUnavailable => '不可用';

  @override
  String get sourceHealthUnknown => '尚未检查';

  @override
  String get sourceResponding => '有响应';

  @override
  String get sourceRespondingSlowly => '响应缓慢';

  @override
  String get sourceSkipped => '暂时跳过';

  @override
  String get sourceRateLimited => '已限速 — 请稍后再试';

  @override
  String get sourceQualityUnknown => '画质未知';

  @override
  String sourceQualityList(String qualities) {
    return '画质：$qualities';
  }

  @override
  String get sourceSubtitlesUnknown => '字幕未知';

  @override
  String get sourceSubtitlesNone => '未报告字幕';

  @override
  String sourceSubtitlesList(String languages) {
    return '字幕：$languages';
  }

  @override
  String get lastSuccessfulSource => '上次成功的来源';

  @override
  String lastSuccessfulSourceValue(String name, String time) {
    return '$name · $time';
  }

  @override
  String lastSuccessfulSourceQuality(String name, String quality, String time) {
    return '$name · $quality · $time';
  }

  @override
  String get sourceTransparencyEmpty => '暂无可显示的来源';

  @override
  String sourceTransparencyRetryAt(String time) {
    return '请在 $time 后重试';
  }

  @override
  String sourceRowSemantic(
    String name,
    String status,
    String quality,
    String subtitles,
  ) {
    return '$name。$status。$quality。$subtitles。';
  }

  @override
  String sourceCheckedAt(String time) {
    return '已检查 $time';
  }

  @override
  String get detailHandoffOffer => '从你在另一台设备上停下的地方继续';

  @override
  String get detailHandoffFromTv => '来自你的电视';

  @override
  String get detailHandoffFromPhone => '来自你的手机';

  @override
  String get detailHandoffOpen => '打开';

  @override
  String get detailHandoffConflict => '两台设备保存了不同的位置。应该使用哪一个？';

  @override
  String get detailHandoffKeepMine => '使用这台设备';

  @override
  String get detailHandoffKeepOther => '使用另一台设备';

  @override
  String get webtoonPageGap => '条漫页面间距';

  @override
  String get findInChapter => '在章节中查找';

  @override
  String get findInChapterHint => '搜索本章…';

  @override
  String get findInChapterNoResults => '本章无结果';

  @override
  String findInChapterResults(int count) {
    return '$count 个结果';
  }

  @override
  String get plugins => '插件';

  @override
  String get pluginsSubtitle => '为此个人资料安装和管理插件';

  @override
  String get pluginNotRunningYet => '已安装的插件尚不会运行。执行功能将在后续更新中提供；安装仅记录并验证插件。';

  @override
  String get pluginInstalledEmpty => '尚未安装任何插件。';

  @override
  String get pluginOfficialRepo => 'Hutatsu 官方仓库';

  @override
  String get pluginOfficialRepoSubtitle => '由 Hutatsu 发布的插件';

  @override
  String get pluginAddFromIndex => '从索引添加';

  @override
  String get pluginSideload => '手动安装';

  @override
  String get pluginIndexUrlLabel => '索引 URL (https)';

  @override
  String get pluginFetchIndex => '获取索引';

  @override
  String get pluginChooseFromIndex => '选择插件';

  @override
  String get pluginManifestPasteLabel => '粘贴插件清单 (JSON)';

  @override
  String get pluginExpectedHashLabel => '预期的 SHA-256 哈希';

  @override
  String get pluginSideloadWarning => '手动安装来自索引之外。仅当您信任来源且哈希与发布者提供的一致时才继续。';

  @override
  String get pluginSideloadAck => '我了解手动安装的风险';

  @override
  String get pluginConsentTitle => '插件权限';

  @override
  String get pluginConsentBody => '此插件请求以下权限。敏感权限需要您逐项明确批准。';

  @override
  String get pluginSensitive => '敏感';

  @override
  String get pluginUpdateConsentAck => '我了解此更新会更改插件及其权限，并且它将对所有个人资料关闭。';

  @override
  String get pluginEnableForProfile => '已为此个人资料启用';

  @override
  String get pluginDisabled => '已关闭';

  @override
  String get pluginUninstallTitle => '卸载插件？';

  @override
  String get pluginUninstallBody => '插件、其已验证的工件及其每个个人资料的开关将被删除。';

  @override
  String get pluginProvenanceOfficial => '官方索引';

  @override
  String get pluginProvenanceCommunity => '社区索引';

  @override
  String get pluginProvenanceSideload => '手动安装';

  @override
  String get pluginKindExtension => '扩展';

  @override
  String get pluginKindPlayer => '播放器';

  @override
  String get pluginKindReader => '阅读器';

  @override
  String get pluginKindMetadata => '元数据';

  @override
  String get pluginKindSync => '同步';

  @override
  String get pluginCapCatalogProvide => '提供目录';

  @override
  String get pluginCapSearchProvide => '提供搜索';

  @override
  String get pluginCapMediaResolve => '解析媒体 URL';

  @override
  String get pluginCapPlaybackProvide => '提供播放';

  @override
  String get pluginCapSubtitleProvide => '提供字幕';

  @override
  String get pluginCapChapterProvide => '提供章节';

  @override
  String get pluginCapPageProvide => '提供页面';

  @override
  String get pluginCapTtsProvide => '提供文字转语音';

  @override
  String get pluginCapDictionaryProvide => '提供词典';

  @override
  String get pluginCapReadingModeProvide => '提供阅读模式';

  @override
  String get pluginCapMetadataProvide => '提供元数据';

  @override
  String get pluginCapSyncRead => '读取同步数据';

  @override
  String get pluginCapSyncWrite => '写入同步数据';

  @override
  String get pluginCapTrackerSyncProvide => '与追踪器同步';

  @override
  String get pluginCapBackupProvide => '提供备份';

  @override
  String get pluginCapNetworkFetch => '从网络获取数据';

  @override
  String get pluginCapOwnStorage => '使用其自己的存储';

  @override
  String get pluginCapDownloadWrite => '写入下载';

  @override
  String get pluginCapNotificationShow => '显示通知';

  @override
  String get pluginKidsBlocked => '儿童个人资料无法使用插件。';

  @override
  String get pluginIncognitoBlocked => '隐身模式下无法安装或启用插件。';

  @override
  String get pluginIdentityBlocked => '您的个人资料尚未加载，因此插件不可用。';

  @override
  String get pluginAdultToggleNeeded => '此插件面向成人。请先在隐私中打开 18+ 开关。';

  @override
  String get pluginHashMismatch => '下载的文件与其 SHA-256 哈希不匹配，因此未安装任何内容。';

  @override
  String get pluginFetchFailed => '无法访问插件来源。未做任何更改。';

  @override
  String get pluginIndexInvalid => '该索引不是有效的插件索引。未安装任何内容。';

  @override
  String get pluginManifestInvalid => '该清单无效。未安装任何内容。';

  @override
  String get pluginAlreadyInstalled => '此插件已安装。';

  @override
  String get pluginNotInstalled => '此插件未安装。';

  @override
  String get pluginTooMany => '安装的插件过多。请先卸载一个。';

  @override
  String get pluginInstalledBadge => '已安装';

  @override
  String get pluginUpdateBadge => '有可用更新';

  @override
  String get pluginDetailManifestHash => '清单 SHA-256';

  @override
  String get pluginDetailArtifactHash => '工件 SHA-256';

  @override
  String get pluginDetailEntryHash => '入口 SHA-256（已固定）';

  @override
  String get pluginDetailIndexSource => '索引来源';

  @override
  String get pluginDetailAuthor => '作者';

  @override
  String get pluginUnknownAuthor => '未知';

  @override
  String get pluginNsfwBadge => '18+';

  @override
  String get pluginStoreCorrupt => '部分已保存的插件记录已损坏。安装、更新和启用已暂停，但禁用和卸载仍可使用。';

  @override
  String get pluginNoChange => '此插件已是最新。';

  @override
  String get pluginConsentNeeded => '批准每个敏感权限以继续。';

  @override
  String get pluginGateRejected => '此插件被安全检查拒绝。未做任何更改。';

  @override
  String get pluginVersionTooOld => '此插件需要更新版本的 Hutatsu。';

  @override
  String get pluginUrlRejected => '该地址不是允许的公共 https 地址。';

  @override
  String get pluginSideloadHashNeeded => '手动安装需要发布者提供的确切 SHA-256 哈希。';

  @override
  String get pluginWorking => '处理中…';

  @override
  String get pluginDetailVersion => '版本';

  @override
  String get pluginDetailKind => '类型';

  @override
  String get pluginDetailSource => '来源';

  @override
  String get pluginDisableAction => '关闭';

  @override
  String get pluginDetailArtifactHost => '制品主机';

  @override
  String get pluginDetailEntryHost => '入口主机';

  @override
  String get pluginDetailHomepage => '主页';

  @override
  String get pluginDetailArtifactPath => '工件路径';

  @override
  String get pluginDetailEntryPath => '入口路径';

  @override
  String get trailer => '预告片';

  @override
  String get gallery => '图库';

  @override
  String get posterArtwork => '海报';

  @override
  String get backdropArtwork => '背景图';

  @override
  String get personalNotesTitle => '你的笔记与评分';

  @override
  String get personalLocalOnly => '仅在此设备上，仅属于此档案。永不同步或发送到任何地方。';

  @override
  String get personalRating => '你的评分';

  @override
  String get personalNotRated => '尚未评分';

  @override
  String get personalNote => '笔记';

  @override
  String get personalNoteEmpty => '还没有笔记。添加你想记住的关于这部作品的内容。';

  @override
  String get personalTags => '你的标签';

  @override
  String get personalTagsHint => '用逗号分隔，例如：最爱、重温';

  @override
  String get personalEpisodeNotes => '剧集笔记';

  @override
  String get personalChapterNotes => '章节笔记';

  @override
  String get personalEdit => '编辑笔记与评分';

  @override
  String get personalDeleteConfirm => '删除你对这部作品的评分、笔记和标签吗？这只会从此设备上的此档案中移除。';

  @override
  String get statsPersonalTitle => '你的评分与笔记（全部时间，此档案）';

  @override
  String statsPersonalRated(int count) {
    return '你评分过的作品：$count';
  }

  @override
  String statsPersonalAverage(String value) {
    return '你的平均评分：$value / 10';
  }

  @override
  String statsPersonalNotes(int count) {
    return '你写的笔记：$count';
  }

  @override
  String get detailWatched => '已观看';

  @override
  String get detailNotWatched => '未观看';

  @override
  String get detailRead => '已读';

  @override
  String get detailNotRead => '未读';

  @override
  String get detailMute => '静音';

  @override
  String get detailUnmute => '取消静音';

  @override
  String get detailPlayTrailer => '播放预告片';

  @override
  String get detailPauseTrailer => '暂停预告片';

  @override
  String get detailTrailerFullscreen => '全屏打开预告片';

  @override
  String detailRating(String value) {
    return '评分 $value';
  }

  @override
  String get detailRatingUnknown => '评分未知';

  @override
  String get detailYearUnknown => '年份未知';

  @override
  String get detailGenreUnknown => '类型未知';

  @override
  String detailRatingValue(String value) {
    return '评分 $value';
  }

  @override
  String detailYearValue(String value) {
    return '年份 $value';
  }

  @override
  String detailGenresValue(String value) {
    return '类型 $value';
  }

  @override
  String get detailKidsBlockedTitle => 'Kids 个人资料不可用';

  @override
  String get detailKidsBlockedBody => '此作品标记为成人内容，因此在 Kids 个人资料中保持隐藏。';

  @override
  String get unwatchedOnly => '仅未观看';

  @override
  String get unreadOnly => '仅未阅读';

  @override
  String get sortAscending => '升序排序';

  @override
  String get sortDescending => '降序排序';

  @override
  String get previousSeason => '上一季';

  @override
  String get nextSeason => '下一季';

  @override
  String get markAllWatched => '全部标为已观看';

  @override
  String get markAllRead => '全部标为已阅读';

  @override
  String markAllWatchedQuestion(int count) {
    return '将 $count 集标为已观看？';
  }

  @override
  String markAllReadQuestion(int count) {
    return '将 $count 话标为已阅读？';
  }

  @override
  String bulkMarkSeasonWarning(int season) {
    return '这会将第 $season 季所有可用且尚未观看的剧集标为已观看。之后可从菜单撤销，但已同步的追踪进度不会撤销。';
  }

  @override
  String get bulkMarkListWarning =>
      '这会将此列表中所有可用且尚未完成的项目标为已完成。之后可从菜单撤销，但已同步的追踪进度不会撤销。';

  @override
  String get undoBulkMark => '撤销批量标记';

  @override
  String get bulkMarkUndone => '已撤销批量标记';

  @override
  String get undoBulkMarkUnavailable => '该标记已无法撤销';

  @override
  String get allEpisodesWatched => '全部剧集已观看';

  @override
  String get allChaptersRead => '全部话已阅读';

  @override
  String get remoteConfigTitle => '远程配置';

  @override
  String get remoteConfigDisclosure =>
      'Hutatsu 可以从 Firebase Remote Config 下载非个人化的功能开关和紧急停用开关（例如维护开关）。不会发送任何账户、个人资料、标题或搜索数据，也没有任何针对你个人的内容。只有在隐身模式关闭且已登录的成人资料下才会下载；访客、儿童和隐身模式永不下载。Firebase 会收到提供配置所需的应用程序安装信息和基本设备详情。关闭此项可停止此设备上的下载——应用将使用安全的本地默认值。重新开启需要已登录的成人资料。此开关仅控制 Remote Config，不控制崩溃报告或通知。';

  @override
  String get remoteConfigStatusActive => '已启用 — 已为此资料检查';

  @override
  String get remoteConfigStatusClosed => '当前已关闭 — 正在使用本地默认值';

  @override
  String get remoteConfigStatusFetching => '正在检查更新…';

  @override
  String get remoteConfigStatusFailed => '无法下载 — 正在使用本地默认值';

  @override
  String get remoteConfigStatusUnsupported => '此设备上不可用';

  @override
  String get crashReportsTitle => '崩溃报告';

  @override
  String get crashReportsDisclosure =>
      '如果 Hutatsu 崩溃或出现严重错误，报告将发送到 Google Firebase Crashlytics，仅包含错误类型、堆栈跟踪、应用版本、设备型号和操作系统，以及当前屏幕名称和内容模式等静态上下文。标题、搜索、URL 以及账户或资料 ID 不会发送。仅当已登录的成人资料且无痕模式关闭时才会报告；访客、儿童和无痕模式从不报告。关闭此项可停止此设备上的崩溃报告并删除未发送的报告；已发送的报告无法撤回。重新开启需要已登录的成人资料。此开关仅控制崩溃报告。';

  @override
  String get crashReportsStatusActive => '已启用 — 正在为此资料报告';

  @override
  String get crashReportsStatusClosed => '当前关闭 — 不报告任何内容';

  @override
  String get crashReportsStatusFailed => '无法启动 — 不报告任何内容';

  @override
  String get crashReportsStatusUnsupported => '此设备上不可用';

  @override
  String get pushNotificationsTitle => '推送通知';

  @override
  String get pushNotificationsDisclosure =>
      'Hutatsu 可以通过 Firebase Cloud Messaging 接收广播通知（新闻和更新）。此设备订阅一个通用公告主题；不会发送帐户、资料、标题或搜索数据，通知也不会针对你个人。Firebase 会接收投递通知所需的应用安装信息和基本设备详情。只有在隐身模式关闭且已登录的成人资料下才会订阅；访客、儿童和隐身模式永远不会订阅，切换到它们会取消此设备的订阅并删除其通知令牌。关闭此项可停止此设备上的广播通知。重新打开需要已登录的成人资料。此开关仅控制广播通知，不控制剧集提醒、崩溃报告或 Remote Config。';

  @override
  String get pushNotificationsStatusActive => '已启用 — 正在为此资料订阅';

  @override
  String get pushNotificationsStatusClosed => '当前关闭 — 未订阅';

  @override
  String get pushNotificationsStatusPermissionDenied => '已阻止 — 系统设置中已拒绝通知权限';

  @override
  String get pushNotificationsStatusFailed => '无法启动 — 未订阅';

  @override
  String get pushNotificationsStatusUnsupported => '此设备上不可用';

  @override
  String get releaseScheduleTitle => '播出时间表';

  @override
  String get releaseScheduleUnknown => '来源尚未提供确认的播出时间表。';

  @override
  String releaseScheduleNext(int episode, String when) {
    return '第$episode集 · $when';
  }

  @override
  String releaseScheduleIn(String countdown) {
    return '还有$countdown';
  }

  @override
  String get releaseScheduleReleased => '已播出——下一集时间表尚不清楚。';

  @override
  String releaseScheduleSource(String source) {
    return '来源：$source';
  }

  @override
  String get releaseScheduleStale => '此时间表数据可能已过期。';

  @override
  String get releaseScheduleFreshnessUnknown => '此时间表的新鲜程度未知。';

  @override
  String get releaseScheduleNotify => '播出时通知我';

  @override
  String get releaseScheduleNotifyOn => '已为此个人资料开启播出通知。';

  @override
  String get releaseScheduleNotifyOff => '播出通知已关闭。';

  @override
  String get releaseScheduleNotifyUnavailable => '使用非儿童个人资料登录并关闭无痕模式，即可接收播出通知。';

  @override
  String get releaseScheduleGenericTitle => '您订阅的一集已播出';

  @override
  String releaseScheduleBody(int episode) {
    return '第$episode集已播出';
  }

  @override
  String becauseYouWatched(String title, String genres) {
    return '因为你看过$title · $genres';
  }

  @override
  String becauseYouRead(String title, String genres) {
    return '因为你读过$title · $genres';
  }

  @override
  String get statsBusiestDay => '最忙的一天';

  @override
  String get statsFavoriteWeekday => '最喜欢的星期几';

  @override
  String get statsAveragePerActiveDay => '每个活跃日的平均值';

  @override
  String statsActiveDays(int count) {
    return '活跃天数：$count';
  }

  @override
  String get statsPrevPeriodTitle => '与上一周期相同时间段相比';

  @override
  String statsPrevDeltaPercent(String percent) {
    return '与上一周期相同时间段相比，至今总计入时间（记录+估计）$percent%';
  }

  @override
  String get statsPrevNoComparison => '上一周期相同时间段尚无计入时间可供比较。';

  @override
  String statsPrevRecorded(String duration) {
    return '上一周期相同时间段，记录时间：$duration';
  }

  @override
  String statsPrevEstimated(String duration) {
    return '上一周期相同时间段，估计时间：$duration';
  }

  @override
  String statsPrevEpisodes(int count) {
    return '上一周期相同时间段，看完的剧集：$count';
  }

  @override
  String statsPrevChapters(int count) {
    return '上一周期相同时间段，看完的章节：$count';
  }

  @override
  String get statsMonthlyTrend => '最近 6 个月（本月至今）';

  @override
  String statsTrendMonthLabel(String month, String recorded, String estimated) {
    return '$month：记录 $recorded，估计 $estimated';
  }

  @override
  String get statsTopGenres => '热门类型';

  @override
  String get statsTopTitles => '热门作品';

  @override
  String get statsKidsGateNote =>
      'Kids 个人资料：仅统计已验证为非成人内容的作品。成人和未验证作品将被排除，设备历史将被隐藏，分享已关闭。';

  @override
  String statsKidsExcluded(int count) {
    return '本周期已排除 $count 条成人或未验证记录。';
  }

  @override
  String get statsIncognitoNote => '无痕模式已开启：这些数字来自无痕模式之前，不会记录新内容，分享已关闭。';

  @override
  String get echoSleepEndOfTrack => '曲目结束';

  @override
  String get echoEq => '均衡器';

  @override
  String get echoEqFlat => '平坦';

  @override
  String get echoEqBass => '低音';

  @override
  String get echoEqVocal => '人声';

  @override
  String get echoEqBright => '明亮';

  @override
  String get echoEqPodcast => '播客';

  @override
  String get echoEqNight => '夜间';

  @override
  String get echoCrossfade => '交叉淡入淡出';

  @override
  String echoCrossfadeSeconds(int count) {
    return '$count 秒';
  }

  @override
  String get echoGapless => '无缝播放';

  @override
  String get echoReplayGain => '音量均衡';

  @override
  String get echoLoudnessIntegrated => '综合响度';

  @override
  String get echoLoudnessTruePeak => '真峰值';

  @override
  String get echoLoudnessRange => '响度范围';

  @override
  String echoSleepRemaining(String time) {
    return '$time后睡眠';
  }

  @override
  String get ratingUpper => '评分';

  @override
  String get sortHighestRated => '评分最高';

  @override
  String get searchRatingUnknownNote => '部分结果没有评分';

  @override
  String get profileEditProfile => '编辑个人资料';

  @override
  String get profileKidsProfile => '儿童资料';

  @override
  String get profileAddBio => '添加简介';

  @override
  String get profileInProgress => '进行中';

  @override
  String get profileRemote => '遥控器';

  @override
  String get profileRemoteHint => '用这部手机控制您的电视';

  @override
  String profileSwitchProfile(String name) {
    return '切换个人资料：$name';
  }

  @override
  String profileAvatarSemantics(String name) {
    return '$name的头像';
  }

  @override
  String get profileMyListHint => '打开您保存的列表';

  @override
  String get profileHistoryHint => '打开您的观看和阅读历史';

  @override
  String get profileChooseAvatar => '选择头像';

  @override
  String get profileChangeAvatar => '更换头像';

  @override
  String get profileRemoveAvatar => '移除头像';

  @override
  String get profileAvatarLabel => '个人资料头像';

  @override
  String get profilePhotoFromGallery => '从相册选择照片';

  @override
  String get profilePhotoFromGallerySubtitle => '选择此设备上的图片';

  @override
  String get profileAnimatedGifFile => '动态 GIF 文件';

  @override
  String get profileAnimatedGifFileSubtitle => '选择此设备上的 GIF';

  @override
  String get profileSearchGifs => '搜索 GIF';

  @override
  String get profileSearchGifsSubtitle => '在线查找动态头像';

  @override
  String get profileAddProfile => '添加个人资料';

  @override
  String get profileNewProfile => '新个人资料';

  @override
  String get profileUploading => '上传中…';

  @override
  String get profileBio => '简介';

  @override
  String get profileBioHint => '添加简短简介';

  @override
  String get profileBioTooLong => '简介太长';

  @override
  String get profileCover => '个人资料封面';

  @override
  String get profileCoverSubtitle => '个人资料的可选图片';

  @override
  String get profileAddCover => '添加封面';

  @override
  String get profileChangeCover => '更换封面';

  @override
  String get profileRemoveCover => '移除封面';

  @override
  String get profileKidsSubtitle => '隐藏成人分级的目录标题';

  @override
  String get profileUsePrimarySources => '使用主要来源';

  @override
  String get profileUsePrimarySourcesOnSubtitle =>
      '共享主个人资料的来源。只有主个人资料可以添加或移除它们。';

  @override
  String get profileUsePrimarySourcesOffSubtitle => '此个人资料保留自己的来源列表，初始为空。';

  @override
  String get profileKidsDisclaimer => '儿童资料仅在有分级信息时隐藏成人分级的目录标题。这不是家长锁。';

  @override
  String get profileDeleteProfile => '删除个人资料';

  @override
  String get profileLockRequiredSubtitle => '打开此个人资料需要 PIN';

  @override
  String get profileCouldNotUpdateAccountName => '无法更新帐户名称';

  @override
  String get profileCouldNotUpdateProfileName => '无法更新个人资料名称';

  @override
  String get profileCouldNotRestoreAccountName => '无法恢复帐户名称；请检查您的连接';

  @override
  String get profileSavedOnDeviceSyncRetry => '已保存在此设备上；云同步将重试。';

  @override
  String get profileGifTooLarge => '此 GIF 太大，无法安全优化。请尝试较小的文件。';

  @override
  String get profileGifProcessFailed => '无法处理或上传此 GIF。请尝试较小的文件或检查您的连接。';

  @override
  String get profileGifReadFailed => '无法读取该 GIF 文件。';

  @override
  String get profilePhotoUploadFailed => '无法上传照片';

  @override
  String get profileCoverSignIn => '登录以上传封面';

  @override
  String get profileCoverUploadFailed => '无法上传封面。请尝试其他图片。';

  @override
  String get profileActionChangeAvatar => '更改个人资料头像';

  @override
  String get profileActionUploadAvatar => '上传个人资料头像';

  @override
  String get profileActionUploadCover => '上传个人资料封面';

  @override
  String get downloadStorageBudget => '存储预算';

  @override
  String get downloadBudgetNoLimit => '无限制';

  @override
  String get downloadSkipsWatched => '已观看和已下载的剧集将被跳过';

  @override
  String downloadBudgetTrimmed(int count) {
    return '因预算排除了 $count 集';
  }

  @override
  String get downloadBlockedKids => '此标题对儿童资料关闭了批量下载';

  @override
  String get downloadBlockedAdult => '在设置中开启成人标题以批量下载此标题';

  @override
  String downloadNextVolume(int volume, int count) {
    return '第 $volume 卷 · $count 章';
  }

  @override
  String get pluginKindDownload => '下载';

  @override
  String get pluginCapDownloadPolicyProvide => '提供下载策略';

  @override
  String get pluginExecutorTitle => '扩展执行器';

  @override
  String get pluginExecutorDeclarativeOnly =>
      '仅声明式：由 Hutatsu 解释已验证的计划；从不运行第三方代码。';

  @override
  String get pluginExecutorStatusIdle => '空闲';

  @override
  String get pluginExecutorStatusRunning => '运行中';

  @override
  String get pluginExecutorStatusSucceeded => '成功';

  @override
  String get pluginExecutorStatusFailed => '失败';

  @override
  String get pluginExecutorStatusBlocked => '已阻止';

  @override
  String get pluginExecutorLastOperation => '上次操作';

  @override
  String get pluginExecutorOperationSearch => '搜索';

  @override
  String get pluginExecutorOperationDetail => '详情';

  @override
  String get pluginExecutorOperationEpisodes => '剧集';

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
  String get pluginKindCast => '投屏';

  @override
  String get pluginCapCastProvide => '提供投屏';

  @override
  String get suggestedRepoRateLimited => '已限流 (429)';

  @override
  String get suggestedRepoBlocked => '已屏蔽';

  @override
  String get fineSpeed => '精细速度';

  @override
  String get audioEqualizer => '均衡器';

  @override
  String get eqPresetFlat => '平坦';

  @override
  String get eqPresetBass => '低音';

  @override
  String get eqPresetVoice => '人声';

  @override
  String get eqPresetTreble => '高音';

  @override
  String get eqPresetNight => '夜间';

  @override
  String get eqPresetAnime => '动漫';

  @override
  String get eqPresetCustom => '自定义';

  @override
  String get abRepeat => 'A–B 循环';

  @override
  String get abRepeatOff => '循环播放本集选定的一段。';

  @override
  String get abRepeatStartSet => '已设置起点';

  @override
  String get abRepeatSetStart => '设置起点 (A)';

  @override
  String get abRepeatSetEnd => '设置终点 (B)';

  @override
  String get abRepeatClear => '清除循环';

  @override
  String abRepeatLoops(int count) {
    return '已循环 $count 次';
  }

  @override
  String get managedExtensions => '受管理扩展';

  @override
  String get managedExtensionsDesc => 'Hutatsu 官方扩展和社区扩展位于同一目录中。';

  @override
  String get managedExtensionsOfficial => '官方';

  @override
  String get managedExtensionsCommunity => '社区';

  @override
  String get managedExtensionsSearch => '搜索扩展';

  @override
  String get managedExtensionsOfficialNote => '每个站点的官方扩展都会自动管理。您无需输入任何内容。';

  @override
  String get managedExtensionsCommunityNote =>
      '社区扩展不会自动安装。请自行选择要在此应用中下载和安装的内容。';

  @override
  String get managedExtensionsUnavailable => '此个人资料或模式无法使用扩展。';

  @override
  String get managedExtensionsIndexUnavailable => '受管理扩展索引尚不可用。没有自动安装任何内容。';

  @override
  String get managedExtensionsNoMatches => '没有扩展与您的搜索或筛选条件匹配。';

  @override
  String get managedExtensionsManagedAutomatically => '自动管理';

  @override
  String get managedExtensionsUnverified => '未经验证';

  @override
  String get managedExtensionsAdult => '18+';

  @override
  String get managedExtTitle => '受管理扩展';

  @override
  String managedExtHubCount(int count) {
    return '$count 个扩展来源';
  }

  @override
  String get managedExtBlocked => '此个人资料无法使用扩展。';

  @override
  String get managedExtOffline => '离线：显示上次已知的目录。新安装已暂停。';

  @override
  String get managedExtNotPublished => '受管理扩展索引尚未发布。';

  @override
  String get managedExtEmpty => '此处尚无扩展来源。';

  @override
  String get managedExtOfficial => '官方 · 自动管理';

  @override
  String get managedExtUnverified => '社区 · 未验证';

  @override
  String get managedExtOfficialFilter => '官方';

  @override
  String get managedExtCommunityFilter => '社区';

  @override
  String get managedExtOfficialSection => '各站点官方 — 自动管理，无需输入任何内容';

  @override
  String get managedExtCommunitySection => '社区 — 未验证，只能自行安装';

  @override
  String get managedExtAutoManaged => '自动管理';

  @override
  String get managedExtNotInstalled => '未安装';

  @override
  String get managedExtEnabled => '已启用';

  @override
  String get managedExtDisabled => '已禁用';

  @override
  String get managedExtInstalling => '正在安装…';

  @override
  String get managedExtFailed => '安装失败';

  @override
  String get managedExtHealthUnknown => '健康状态未知';

  @override
  String get managedExtHealthHealthy => '健康';

  @override
  String get managedExtHealthDegraded => '降级';

  @override
  String get managedExtHealthDown => '已停机';

  @override
  String get managedExtHealthBlocked => '已阻止';

  @override
  String get managedExtSelectInstall => '按确定自行安装（未验证）';

  @override
  String get managedExtSelectUpdate => '按确定自行更新';

  @override
  String get managedExtSelectRetry => '按确定重试';

  @override
  String get managedExtSelectEnable => '按确定启用';

  @override
  String get managedExtSelectDisable => '按确定禁用';

  @override
  String get managedExtInconsistent => '来源不一致 — 操作已禁用';

  @override
  String get managedExtDetailTitle => '扩展详情';

  @override
  String get managedExtDetailSelect => '按确定查看详情和权限';

  @override
  String get managedExtTrust => '信任级别';

  @override
  String get managedExtSourceId => '来源 ID';

  @override
  String get managedExtSiteId => '站点 ID';

  @override
  String get managedExtIndexHost => '索引主机';

  @override
  String get managedExtIndexUrl => '索引 URL';

  @override
  String get managedExtAdultContent => '成人内容 (18+)';

  @override
  String get managedExtAutoUpdate => '自动更新';

  @override
  String get managedExtManualOnly => '仅手动安装';

  @override
  String get managedExtRefreshHours => '刷新间隔（小时）';

  @override
  String get managedExtPermissions => '权限';

  @override
  String get managedExtPermissionsUnknown => '权限未知——尚未声明此扩展可访问的内容。在权限明确之前禁止安装。';

  @override
  String get managedExtPermissionsNone => '未声明任何权限。';

  @override
  String get managedExtPermissionSensitive => '敏感';

  @override
  String get managedExtSensitiveWarning => '警告：此扩展请求敏感权限（见下方标记），需要您的明确批准。';

  @override
  String get managedExtCommunityWarning =>
      '社区扩展——未经验证。Hutatsu 未对其进行审查。仅在您信任其来源时安装。';

  @override
  String get managedExtOfficialNote => '官方站点扩展——经 Hutatsu 验证并自动管理，无需填写任何内容。';

  @override
  String get managedExtActionInstall => '自行安装（未经验证）';

  @override
  String get managedExtActionUpdate => '自行更新';

  @override
  String get managedExtActionRetry => '重试安装';

  @override
  String get managedExtActionEnable => '启用';

  @override
  String get managedExtActionDisable => '停用';

  @override
  String get managedExtPermCatalogProvide => '提供目录';

  @override
  String get managedExtPermSearchProvide => '提供搜索';

  @override
  String get managedExtPermMediaResolve => '解析媒体链接';

  @override
  String get managedExtPermPlaybackProvide => '提供播放';

  @override
  String get managedExtPermSubtitleProvide => '提供字幕';

  @override
  String get managedExtPermChapterProvide => '提供章节';

  @override
  String get managedExtPermPageProvide => '提供页面';

  @override
  String get managedExtPermTtsProvide => '文本转语音（朗读您当前文本）';

  @override
  String get managedExtPermDictionaryProvide => '词典查询（查看您查询的词）';

  @override
  String get managedExtPermReadingModeProvide => '阅读模式（查看您阅读的内容）';

  @override
  String get managedExtPermMetadataProvide => '提供元数据';

  @override
  String get managedExtPermSyncRead => '读取您的同步数据';

  @override
  String get managedExtPermSyncWrite => '写入您的同步数据';

  @override
  String get managedExtPermTrackerSyncProvide => '与追踪器同步（观看/阅读状态）';

  @override
  String get managedExtPermBackupProvide => '备份访问（加密备份数据）';

  @override
  String get managedExtPermNetworkFetch => '网络访问';

  @override
  String get managedExtPermOwnStorage => '自有存储';

  @override
  String get managedExtPermDownloadWrite => '写入下载内容';

  @override
  String get managedExtPermDownloadPolicyProvide =>
      'Download policy (queue and budget, can only tighten)';

  @override
  String get managedExtPermNotificationPolicyProvide =>
      'Notification policy (triggers and quiet hours)';

  @override
  String get managedExtPermNotificationShow => '显示通知';

  @override
  String get managedExtPermCastProvide => '投屏到设备（发送媒体和标题）';

  @override
  String get managedExtPermLockPolicyProvide => '个人资料锁定策略（只能加强）';

  @override
  String get pluginInstallBannerTitle => '受管理的扩展';

  @override
  String get pluginInstallBannerBody =>
      'Hutatsu 仅解释经过哈希验证的声明式条目。从不运行第三方代码。扩展在按个人资料启用之前保持关闭，儿童和无痕个人资料无法安装。';

  @override
  String get detailSubtitleMatrixTitle => '字幕语言';

  @override
  String detailSubtitleMatrixKnown(int known, int total) {
    return '已检查 $total 集中的 $known 集';
  }

  @override
  String get detailSubtitleMatrixNote =>
      '剧集来源解析完成或剧集下载后会显示语言。未检查的剧集是未知，并非没有字幕。';

  @override
  String get detailSubtitleFavourite => '偏好字幕语言';

  @override
  String get detailSubtitleNoFavourite => '无偏好';

  @override
  String detailSubtitleOnlyFavourite(String language) {
    return '仅显示已知有$language的剧集';
  }

  @override
  String get detailSubtitleOnlyFavouriteGeneric => '仅显示我偏好语言的剧集';

  @override
  String get detailSubtitleLanguageUnknown => '未知语言';

  @override
  String get detailSubtitleNoneKnown => '已检查来源中没有字幕轨';

  @override
  String detailSubtitleNoFavouriteEpisodes(String language) {
    return '尚无已检查剧集已知有$language字幕';
  }

  @override
  String get managedExtIndexLive => '目录已从主索引更新。';

  @override
  String get managedExtIndexMirror => '主索引无法访问 — 显示备用镜像的目录。';

  @override
  String get managedExtIndexCache => '离线 — 显示此设备上保存的最近已验证目录。';

  @override
  String get managedExtIndexBundled => '离线 — 显示应用内置的目录。';

  @override
  String get managedExtIndexAllFailed => '无法从任何来源加载扩展目录。';

  @override
  String get managedExtIndexLoading => '正在加载扩展目录…';

  @override
  String managedExtIndexAgeHours(int hours) {
    return '目录数据已是 $hours 小时前。';
  }

  @override
  String managedExtIndexAgeDays(int days) {
    return '目录数据已是 $days 天前。';
  }

  @override
  String get managedExtIndexStale => '此目录可能已过时。';

  @override
  String get managedExtRetryIndex => '重试加载目录';

  @override
  String managedExtRetryInMinutes(int minutes) {
    return '约 $minutes 分钟后重试。';
  }

  @override
  String managedExtRetryInHours(int hours) {
    return '约 $hours 小时后重试。';
  }

  @override
  String get managedExtRetryAutomatic => 'Hutatsu 将自动重试。';

  @override
  String managedExtQuarantinedCount(int count) {
    return '$count 个条目已被隔离，验证前隐藏。';
  }

  @override
  String get managedExtFailureNetwork => '无法访问索引。';

  @override
  String get managedExtFailureInvalid => '索引验证失败，已被拒绝。';

  @override
  String get managedExtFailureRollback => '提供的索引较旧，已被拒绝。';

  @override
  String get managedExtFailureStaleCache => '保存的目录太旧或已损坏，无法使用。';

  @override
  String get managedExtFailureNoSource => '没有可用的目录来源。';

  @override
  String get managedExtPhoneSearchHint => '搜索扩展来源';

  @override
  String get managedExtConfirmInstallTitle => '安装未经验证的扩展？';

  @override
  String get backupIncognitoClosed => '请关闭无痕模式以导出或恢复备份。';

  @override
  String get backupProfileStillLoading => '你的资料仍在加载中。请稍后再试。';

  @override
  String get backupWrongPasswordOrChanged => '密码错误，或备份文件已被更改。未恢复任何内容。';

  @override
  String get backupFingerprintMismatchNothingRestored => '指纹不匹配。未恢复任何内容。';

  @override
  String get backupContainsCredentialFieldsRefused => '该备份包含凭据字段，已被拒绝。';

  @override
  String get backupEncryptedCouldNotBeUsed => '无法使用该加密备份。未更改任何内容。';

  @override
  String get encryptedBackupSavedTitle => '加密备份已保存';

  @override
  String get encryptedBackupKeepFingerprint =>
      '请将此 SHA-256 指纹与文件一起保存。恢复时会要求你准确输入它。';

  @override
  String backupCredentialFieldsExcluded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已从备份中排除 $count 个凭据字段。',
      one: '已从备份中排除 $count 个凭据字段。',
    );
    return '$_temp0';
  }

  @override
  String get backupCouldNotSaveUnchanged => '无法保存备份。你当前的数据未更改。';

  @override
  String get saveLegacyPlaintextTitle => '保存旧版明文备份？';

  @override
  String get saveLegacyPlaintextWarning =>
      '此文件未加密：任何获得它的人都可以读取你的来源、列表和设置。除非你需要旧格式，否则请使用加密备份。';

  @override
  String get savePlaintextLabel => '保存明文';

  @override
  String get restoreLegacyPlaintextTitle => '恢复旧版明文备份？';

  @override
  String get restoreLegacyPlaintextWarning =>
      '这是一个未加密的旧备份文件。仅当你亲自创建它并信任其来源时才恢复它。';

  @override
  String get restoreLabel => '恢复';

  @override
  String get createBackupSection => '创建备份';

  @override
  String get saveEncryptedBackupFile => '保存加密备份文件';

  @override
  String get saveEncryptedBackupSubtitle => '受密码保护的文件，带有用于恢复时验证的 SHA-256 指纹';

  @override
  String get saveLegacyPlaintextFile => '保存旧版明文文件';

  @override
  String get saveLegacyPlaintextSubtitle => '未加密的旧格式——任何拥有该文件的人都可以读取它';

  @override
  String get restoreBackupSection => '恢复备份';

  @override
  String get passwordsDoNotMatch => '两次输入的密码不一致。';

  @override
  String get encryptedBackupPasswordTitle => '加密备份密码';

  @override
  String get unlockEncryptedBackupTitle => '解锁加密备份';

  @override
  String get encryptedBackupPasswordBody =>
      '此密码会加密整个备份文件。Hutatsu 不会存储它，也无法找回它——没有它就无法恢复备份。';

  @override
  String get unlockEncryptedBackupBody => '输入保存此加密备份时使用的密码。尚未恢复任何内容。';

  @override
  String get confirmPasswordLabel => '确认密码';

  @override
  String get backupPinMismatchError => '这与备份指纹不匹配。未恢复任何内容。';

  @override
  String get backupPinFieldLabel => '输入 SHA-256 指纹以应用';

  @override
  String get confirmEncryptedBackupTitle => '确认加密备份';

  @override
  String get confirmEncryptedBackupBody =>
      '备份已解密但尚未应用。请将此 SHA-256 指纹与创建备份时显示的指纹核对，然后准确输入它以恢复。';

  @override
  String get protectAddonBackupTitle => '保护插件备份';

  @override
  String get unlockAddonBackupTitle => '解锁插件备份';

  @override
  String get protectAddonBackupBody =>
      '插件 URL 可能包含私人帐户令牌。请保存此密码，以便在另一台设备上恢复它们。';

  @override
  String get unlockAddonBackupBody => '输入保存此备份时使用的密码。';

  @override
  String get backupFormatNotHutatsu => '这不是 Hutatsu 备份。';

  @override
  String get backupFormatNewerVersion => '由更新版本的 Hutatsu 创建。';

  @override
  String get backupFormatAddonUnsupported => '此版本无法恢复插件备份。';

  @override
  String continueWithProvider(String provider) {
    return '使用 $provider 继续';
  }

  @override
  String get orDivider => '或';

  @override
  String get providerSignInUnavailable => '该登录方式不可用。请改用邮箱。';

  @override
  String get providerSignInFailed => '无法开始该登录。请重试或使用邮箱。';

  @override
  String get completeVerification => '请完成下面的验证';

  @override
  String get tooManyAuthAttempts => '尝试次数过多，请稍后再试。';

  @override
  String get signOutOtherDevices => '退出其他设备';

  @override
  String get signOutOtherDevicesConfirm =>
      '这将使您的账户在包括电视在内的所有其他设备上退出登录。此设备将保持登录。其他设备在当前会话令牌过期前可能仍可访问。';

  @override
  String get signOutEverywhere => '退出所有设备';

  @override
  String get signOutEverywhereConfirm =>
      '这将使您的账户在包括此设备在内的所有设备上退出登录。其他设备在当前会话令牌过期前可能仍可访问。';

  @override
  String get otherDevicesSignedOut => '已退出其他设备';

  @override
  String get sessionRevokeFailed => '无法退出其他设备。请检查连接后重试。';

  @override
  String get downloadsHutatsu => '下载 › Hutatsu';

  @override
  String get openHutatsuOnYourNphoneAndScan => '在手机上打开 Hutatsu\\n并扫描';

  @override
  String
  get onTheHutatsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR =>
      '在手机上的 Hutatsu 中打开「配对电视」，\\n输入此代码或扫描二维码。';

  @override
  String get openHutatsuOnYourTVAndSignInWithYourPhoneToSeeIt =>
      '在电视上打开 Hutatsu，并用手机登录即可看到。';

  @override
  String get reopenHutatsuToSeeRestoredLibrarySources =>
      '重新打开 Hutatsu 即可看到还原的资料库和来源。';

  @override
  String get hutatsuProviders => 'Hutatsu 扩展';

  @override
  String get addHutatsuRepo => '添加 Hutatsu 仓库';

  @override
  String get savedToDownloadsHutatsu => '已保存至下载 › Hutatsu';

  @override
  String get hutatsu => 'Hutatsu';

  @override
  String get danmakuShortLabel => '弹幕';

  @override
  String get mfaTitle => '双重身份验证';

  @override
  String get mfaSubtitle => '用身份验证器代码保护登录';

  @override
  String get mfaStatusOn => '已开启 — 登录时需要代码';

  @override
  String get mfaStatusOff => '关闭';

  @override
  String get mfaStatusUnknown => '状态不可用';

  @override
  String get mfaEnable => '开启';

  @override
  String get mfaDisable => '关闭';

  @override
  String get mfaEnabledMessage => '双重身份验证已开启。其他设备已退出登录。';

  @override
  String get mfaDisabledMessage => '双重身份验证已关闭。';

  @override
  String get mfaScanQr => '用身份验证器应用扫描此二维码，然后输入显示的 6 位代码。密钥仅显示一次。';

  @override
  String get mfaManualSecret => '或手动输入此密钥：';

  @override
  String get mfaCodeHint => '6 位代码';

  @override
  String get mfaVerify => '验证';

  @override
  String get mfaChallengeTitle => '输入你的代码';

  @override
  String get mfaChallengeBody => '输入身份验证器应用中的 6 位代码以完成登录。';

  @override
  String get mfaChallengeUnsupported =>
      '此帐户使用的登录验证方法 Hutatsu 无法在此完成。取消以在此设备上退出登录。';

  @override
  String get mfaInvalidCode => '该代码未被接受。请检查身份验证器应用并重试。';

  @override
  String get mfaMalformedCode => '输入 6 位代码。';

  @override
  String get mfaCooldown => '代码尝试次数过多。请稍后再试。';

  @override
  String get mfaNotEnabledOnServer =>
      '双重身份验证尚未为 Hutatsu 启用。必须先在 Supabase 控制台中开启。';

  @override
  String get mfaGateBlocked => '此个人资料无法使用双重验证设置。';

  @override
  String get mfaUnavailable => '无法完成。请检查连接并重试。';

  @override
  String get mfaAlreadyEnabled => '双重身份验证已开启。';

  @override
  String get mfaNotEnabledOnAccount => '此帐户未开启双重身份验证。';

  @override
  String get mfaDisableBody => '输入你的密码和当前身份验证器代码。仅通过提供商登录的帐户没有密码，无法在此关闭此功能。';

  @override
  String get mfaWrongPassword => '该密码未被接受。';

  @override
  String get mfaEnableWarning => '验证后，其他设备将被退出登录，每次登录都需要代码。';

  @override
  String get mfaCancelEnrollment => '取消设置';

  @override
  String get statsShareBlocked => '为保护此个人资料的隐私，当前无法分享。';

  @override
  String get aspectRatio => '宽高比';

  @override
  String get portrait => '竖屏';

  @override
  String get controlSlotTop => '顶栏';

  @override
  String get controlSlotLeft => '左侧';

  @override
  String get controlSlotRight => '右侧';

  @override
  String get controlSlotHidden => '已隐藏';

  @override
  String get settingsProfiles => '个人资料';

  @override
  String settingsWatchingAs(String name) {
    return '以$name身份观看';
  }

  @override
  String get settingsSignInToSync => '登录以同步';

  @override
  String get settingsTvRemoteControlSubtitle => '用手机控制这台电视';

  @override
  String get settingsTvRemoteConnectSubtitle => '连接到你的电视';

  @override
  String get settingsLinkService => '关联服务';

  @override
  String settingsTrackersConnected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个跟踪器已连接',
    );
    return '$_temp0';
  }

  @override
  String get settingsSourcePriority => '来源优先级';

  @override
  String get settingsSourcePrioritySubtitle => 'Auto Resolve 尝试来源的顺序';

  @override
  String get settingsThemeColour => '主题与颜色';

  @override
  String get settingsThemeColourSubtitle => '强调色、深色模式和字体';

  @override
  String get settingsAppFace => '图标、启动屏与横幅';

  @override
  String get settingsAppFaceSubtitle => '打开应用前的外观';

  @override
  String get settingsPosterCards => '海报卡片';

  @override
  String get settingsPosterCardsSubtitle => '标题卡片的形状与标签';

  @override
  String get settingsHomeRowsSubtitle => '主页显示哪些行及其顺序';

  @override
  String get settingsSearchStyle => '搜索样式';

  @override
  String get settingsSearchStyleSubtitle => '为搜索选择经典或新样式';

  @override
  String get settingsSearchStyleNew => '新样式';

  @override
  String get settingsSearchLayoutSubtitle => '不同来源的结果如何排列';

  @override
  String get settingsBatchDownloadStyleSubtitle => '批量获取剧集时面板的外观';

  @override
  String get settingsHomeBanner => '主页横幅';

  @override
  String get settingsHomeBannerBlurb => '精选标题在主页的显示方式。';

  @override
  String get settingsHutatsuLogs => 'Hutatsu 日志';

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
  String get echoLyricsEmpty => '暂无歌词。为这首歌导入 .lrc 文件。';

  @override
  String get echoLyricsImport => '导入 .lrc';

  @override
  String get echoLyricsInvalid => '无法将该文件读作歌词。';

  @override
  String get echoLyricsPlain => '纯歌词（无时间轴）';

  @override
  String get echoLyricsBlocked => '这首歌的歌词不可用。';

  @override
  String get echoLyricsNotSaved => '此模式下不保存：导入的歌词仅保留在内存中。';

  @override
  String get betaSeriesNotConfigured =>
      'BetaSeries is not configured in this build yet';

  @override
  String get spoilerShield => '剧透防护';

  @override
  String get spoilerShieldSubtitle => '模糊尚未观看的简介和剧集图片；点按显示';

  @override
  String get spoilerHiddenTapToReveal => '剧透已隐藏 — 点按显示';

  @override
  String get echoPersonalRadio => '个人电台';

  @override
  String get portableExportFile => '导出开放格式 (JSON + CSV)';

  @override
  String get portableExportSubtitle => '你的数据以任何应用都能读取的纯表格形式导出';

  @override
  String get portableExportTitle => '导出开放格式？';

  @override
  String get portableExportWarning =>
      '这些文件未加密：任何获得它们的人都能读取你的列表、历史记录和设置。密码和令牌不会包含在内。';

  @override
  String portableExportSaved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已将 $count 个导出文件保存到 Downloads/Hutatsu。',
      one: '已将 $count 个导出文件保存到 Downloads/Hutatsu。',
    );
    return '$_temp0';
  }

  @override
  String get humanErrorOffline => '没有连接。请检查网络后重试。';

  @override
  String get humanErrorTimeout => '耗时太长。请检查连接后重试。';

  @override
  String get humanErrorRateLimited => '当前请求过多。请稍等片刻后重试。';

  @override
  String get humanErrorBlocked => '此来源正在阻止请求。请在浏览器中打开，或尝试其他来源。';

  @override
  String get humanErrorNotFound => '未找到。请检查链接，或尝试其他来源。';

  @override
  String get humanErrorServer => '来源服务器出现问题。请稍等片刻后重试。';

  @override
  String get humanErrorInvalid => '无法读取该数据。请检查链接，或尝试其他来源。';

  @override
  String get humanErrorStorage => 'Hutatsu 无法保存到此设备。请释放空间后重试。';

  @override
  String get humanErrorUnknown => '出现问题。请重试，或尝试其他来源。';

  @override
  String get brightnessSwipe => '滑动调亮度';

  @override
  String get volumeSwipe => '滑动调音量';

  @override
  String get swapBrightnessVolumeSides => '交换亮度与音量两侧';

  @override
  String get gestureSensitivity => '手势灵敏度';

  @override
  String get gestureSensitivityLow => '低';

  @override
  String get gestureSensitivityNormal => '正常';

  @override
  String get gestureSensitivityHigh => '高';

  @override
  String get modePresetTitle => 'Mode preset';

  @override
  String get detailOfflineTitle => '离线 — 正在显示已保存的详情';

  @override
  String detailOfflineBody(String saved) {
    return '保存于 $saved。重新连接前，剧集、章节和进度可能不是最新的。';
  }

  @override
  String get detailOfflineJustNow => '刚刚';

  @override
  String detailOfflineMinutesAgo(int minutes) {
    return '$minutes 分钟前';
  }

  @override
  String detailOfflineHoursAgo(int hours) {
    return '$hours 小时前';
  }

  @override
  String detailOfflineDaysAgo(int days) {
    return '$days 天前';
  }

  @override
  String get bulkSelect => '多选';

  @override
  String get newSmartList => '新建智能列表';

  @override
  String get smartListName => '智能列表名称';

  @override
  String get addToCategory => '添加到分类';

  @override
  String bulkRemoveConfirm(int count) {
    return '从列表中移除 $count 个标题？';
  }

  @override
  String get deleteSmartListConfirm => '删除此智能列表？标题仍保留在列表中。';

  @override
  String get music => '音乐';

  @override
  String get musicContinueListening => '继续收听';

  @override
  String get musicFavorites => '收藏';

  @override
  String get musicPlaylists => '你的歌单';

  @override
  String get musicCreatePlaylist => '创建歌单';

  @override
  String get musicPlaylistName => '歌单名称';

  @override
  String get musicAddToPlaylist => '添加到歌单';

  @override
  String get musicNoSource => '尚无音乐源处于开启状态。添加 Echo 索引并开启音乐扩展，以填充此仪表板。';

  @override
  String get musicManageSources => '管理来源';

  @override
  String get musicSearchHint => '歌曲、专辑、艺人或歌单';

  @override
  String get musicAll => '全部';

  @override
  String get musicSongs => '歌曲';

  @override
  String get musicEmptyFavorites => '尚无收藏。点按歌曲上的爱心将其保存在这里。';

  @override
  String get musicEmptyHistory => '尚未播放任何内容。你播放的歌曲将显示在这里。';

  @override
  String get musicEmptyPlaylists => '尚无歌单。创建一个并从搜索中添加歌曲。';

  @override
  String get musicDownloadsNote => '尚无下载。从菜单下载 LibriVox 有声书，其章节将存放在这里以便离线收听。';

  @override
  String get musicDownloadUnavailable => '下载（尚未启用）';

  @override
  String get musicClearHistory => '清除';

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
    return '通知，$count 条未读';
  }

  @override
  String get markRead => '标为已读';

  @override
  String get inboxDownloadDone => '下载完成';

  @override
  String get inboxDownloadFailed => '下载失败';

  @override
  String inboxExtensionsUpdatedBody(int updated, int deferred) {
    return '$updated 个已更新 · $deferred 个需在来源中确认';
  }

  @override
  String get inboxPrivateHidden => '此模式下通知已隐藏。';

  @override
  String get syncCenterTitle => '同步';

  @override
  String get syncCenterTileHint => '同步状态与冲突';

  @override
  String get syncCenterThisDevice => '此设备';

  @override
  String get syncCenterOtherDevices => '其他设备';

  @override
  String get syncCenterOtherDevicesBody =>
      '其他设备未在此应用中注册，因此无法在此列出。其他设备的更改会作为冲突显示在下方，或在该设备同步时持有个人资料租约。';

  @override
  String get syncCenterLastSyncNever => '此设备尚未同步';

  @override
  String syncCenterLastSync(String time) {
    return '上次同步 $time';
  }

  @override
  String syncCenterPending(int count) {
    return '$count 项等待同步';
  }

  @override
  String syncCenterConflicts(int count) {
    return '冲突 ($count)';
  }

  @override
  String get syncCenterUpToDate => '全部已同步';

  @override
  String get syncCenterSyncNow => '立即同步';

  @override
  String get syncCenterSyncing => '同步中…';

  @override
  String get syncCenterPausedKids => '儿童个人资料的同步已暂停。';

  @override
  String get syncCenterPausedIncognito => '无痕模式开启时同步已关闭。无痕模式下不会同步任何内容。';

  @override
  String get syncCenterPausedGuest => '访客使用的同步已暂停。登录后即可同步。';

  @override
  String get syncCenterPausedIdentity => '同步已暂停，直到个人资料加载完成。';

  @override
  String get syncCenterPausedSignIn => '登录后可在设备间同步。';

  @override
  String get syncCenterUnavailable => '同步目前不可用。';

  @override
  String get syncCenterNoConflicts => '没有冲突。与此设备冲突的其他设备更改将显示在此处供你选择。';

  @override
  String get syncCenterConflictTitle => '解决冲突';

  @override
  String get syncCenterConflictBody => '此项目在此设备和其他设备上都已更改。两个版本均未被覆盖。';

  @override
  String get syncCenterKeepThisDevice => '保留此设备的版本';

  @override
  String get syncCenterKeepOtherDevice => '保留其他设备的版本';

  @override
  String get syncCenterConfirmKeepThis => '同步时，此设备的版本将替换其他设备的版本。';

  @override
  String get syncCenterConfirmKeepOther => '保留其他设备的版本，此设备的更改将被丢弃。';

  @override
  String get syncCenterDeleted => '已删除';

  @override
  String get syncCenterEdited => '已编辑';

  @override
  String syncCenterServerVersion(int version) {
    return '版本 $version';
  }

  @override
  String syncCenterDetected(String time) {
    return '检测于 $time';
  }

  @override
  String get syncCenterLeaseHeld => '某个个人资料正在其他设备上使用；部分更改正在等待。';

  @override
  String get syncCenterErrorGeneric => '上次同步未完成。更改仍在此设备上排队。';

  @override
  String get syncCollectionReadingHistory => '阅读历史';

  @override
  String get syncCollectionSeriesGroups => '系列分组';

  @override
  String get syncCollectionSubscriptions => '订阅';

  @override
  String get syncCollectionBackup => '备份';

  @override
  String get accessibilityTitle => '无障碍';

  @override
  String get accessibilitySubtitle => '字体大小、对比度、动态效果和字幕';

  @override
  String get accessibilityBlurb => '先在预览中试每个更改。在点按应用并确认之前不会改变任何内容；取消会丢弃草稿。';

  @override
  String get accessibilityPreview => '预览';

  @override
  String get accessibilityPreviewSample => '敏捷的棕色狐狸跳过懒狗';

  @override
  String get accessibilityFontSize => '字体大小';

  @override
  String get accessibilityFontSizeHint => '应用文字大小，叠加在系统文字大小之上';

  @override
  String get accessibilityHighContrast => '高对比度';

  @override
  String get accessibilityHighContrastHint => '更强的次要文字和分隔线';

  @override
  String get accessibilityReduceMotion => '减少动态效果';

  @override
  String get accessibilityReduceMotionHint => '关闭列表动画和其他动态';

  @override
  String get accessibilitySubtitleSize => '字幕大小';

  @override
  String get accessibilitySubtitleSizeHint => '播放器中的字幕文字大小；完整样式保留在播放器中';

  @override
  String get accessibilityConfirmTitle => '应用这些更改吗？';

  @override
  String get accessibilityConfirmBody => '这些无障碍设置将保存在此设备上。';

  @override
  String get accessibilityConfirmSessionBody => '无痕模式已开启，因此这些设置仅适用于本次会话，不会保存。';

  @override
  String get accessibilityBlocked => '只有已加载的成人资料才能更改无障碍设置。儿童资料和尚未加载的资料会被阻止。';

  @override
  String get accessibilitySessionOnly => '无痕模式已开启：更改仅适用于本次会话，不会保存。';

  @override
  String get accessibilitySaved => '无障碍设置已保存';

  @override
  String get accessibilitySessionApplied => '仅应用于本次会话';

  @override
  String get accessibilityUnsaved => '未保存的更改 — 应用前仅为预览';

  @override
  String get dataSaver => '省流量模式';

  @override
  String get dataSaverSubtitle => '一个开关在所有界面限制流量使用';

  @override
  String get dataSaverBlurb =>
      '省流量模式开启时，Hutatsu 在以下所有界面都会少用流量。你保存的设置不会被改动——关闭后会完全恢复原样。';

  @override
  String get dataSaverEffectQuality => '自动画质上限 480p';

  @override
  String get dataSaverEffectPrefetch => '详情页不做投机预加载';

  @override
  String get dataSaverEffectImages => '海报和背景图加载小一号尺寸';

  @override
  String get dataSaverEffectDownloads => '智能下载和种子等待 Wi-Fi';

  @override
  String get dataSaverEffectTrailer => '详情页预告片不自动播放';

  @override
  String get dataSaverManualNote => '在播放器里手动选择更高画质仍然可以——省流量只限制自动选择。';

  @override
  String get scheduleExportFailed => '无法在此设备上导出日历。';

  @override
  String get managedExtensionsChangelog => '更新日志';

  @override
  String get echoLyricsTranslate => '翻译';

  @override
  String get echoLyricsOffset => '偏移';

  @override
  String get echoLyricsTranslateFailed => '此歌词无法翻译。';

  @override
  String get audioEq => '音频均衡器';

  @override
  String get audioEqPresetFlat => '平坦';

  @override
  String get audioEqPresetDialog => '对话';

  @override
  String get audioEqPresetBass => '低音';

  @override
  String get audioEqPresetDetail => '细节';

  @override
  String get audioEqPresetNight => '夜间';

  @override
  String audioEqToast(String preset) {
    return '音频均衡器：$preset';
  }

  @override
  String get haptics => '触感反馈';

  @override
  String get hapticIntensityLight => '轻';

  @override
  String get hapticIntensityFull => '强';

  @override
  String get spoilerShieldUnavailableSubtitle => '个人资料加载前不可用。';

  @override
  String get spoilerShieldReveal => '点按显示剧透';

  @override
  String get modeIndicatorOffline => '离线';

  @override
  String get themeAndColour => '主题与颜色';

  @override
  String get backgroundColour => '背景颜色';

  @override
  String get backgroundColourSubtitle => '位于每个屏幕之后；开启时主页和详情使用自适应色调。保持深色以便文字可读';

  @override
  String get adaptiveColour => '自适应颜色';

  @override
  String get adaptiveColourSubtitle => '用海报颜色为主页和详情背景着色';

  @override
  String get posterAccent => '海报强调色';

  @override
  String get posterAccentSubtitle =>
      '强调色会跟随主页和详情页的海报。关闭则保留你选择的颜色。电视、儿童档案或无痕模式下不使用。';

  @override
  String get titleArtwork => '标题图';

  @override
  String get titleArtworkSubtitle => '在详情中显示官方标题标志，而不是纯文本';

  @override
  String get appFont => '应用字体';

  @override
  String get appFontSubtitle => '应用中的所有内容都用此字体绘制';

  @override
  String get behaviour => '行为';

  @override
  String get reverseEpisodeListAlwaysOn => '始终反转剧集列表';

  @override
  String get reverseEpisodeListSubtitle => '每个详情屏幕都从最新开始；列表按钮仍可为本次访问反转';

  @override
  String get hapticFeedback => '触觉反馈';

  @override
  String get hapticFeedbackSubtitle => '点按和手势时轻微振动；儿童档案或无痕模式下绝不振动';

  @override
  String get turnOffPureBlackBackgroundFirst => '请先关闭纯黑背景';

  @override
  String backgroundColourPreview(String hueName) {
    return '$hueName · 预览';
  }

  @override
  String get colourOrange => '橙';

  @override
  String get colourLime => '青柠绿';

  @override
  String get colourTeal => '蓝绿';

  @override
  String get colourCyan => '青';

  @override
  String get colourAzure => '天蓝';

  @override
  String get colourBlue => '蓝';

  @override
  String get colourIndigo => '靛';

  @override
  String get colourViolet => '紫';

  @override
  String get colourMagenta => '品红';

  @override
  String get colourMuted => '低饱和';

  @override
  String get colourSoft => '柔和';

  @override
  String get colourRich => '浓郁';

  @override
  String get colourFull => '饱满';

  @override
  String get colourDim => '暗';

  @override
  String get colourDeep => '深';

  @override
  String get colourMax => '最大';

  @override
  String get systemDefaultFontSubtitle => '手机默认字体';

  @override
  String get fontPreviewSubtitle => '观看动漫、电影和剧集';

  @override
  String get downloadsOnFirstUse => '首次使用时下载';

  @override
  String get fontDownloadFailed => '无法下载该字体——仍在线吗？';

  @override
  String get posterCardsTitle => '海报卡片';

  @override
  String get posterCardsSubtitle => '标题卡片的形状和标签';

  @override
  String get posterCardShape => '形状';

  @override
  String get posterCardPortrait => '竖版';

  @override
  String get posterCardLandscape => '横版';

  @override
  String get posterCardLandscapeNote => '横版会在可用时使用背景图。否则完整显示海报，不裁剪。';

  @override
  String get posterCardSizeSection => '大小';

  @override
  String get posterPortraitCardSize => '竖版卡片大小';

  @override
  String get posterLandscapeCardSize => '横版卡片大小';

  @override
  String get posterCardSizeNote => '卡片大小适用于应用中的所有海报行和网格。';

  @override
  String get posterCardTitleSection => '标题';

  @override
  String get posterTitlePlacement => '标题位置';

  @override
  String get posterTitlePlacementAutomatic => '自动';

  @override
  String get posterTitlePlacementInside => '图片内';

  @override
  String get posterTitlePlacementBelow => '图片下方';

  @override
  String get posterCardTitleArtwork => '标题美术字';

  @override
  String get posterCardTitleArtworkSubtitle => '可用时使用真实标志，否则显示文本';

  @override
  String get posterCardLabels => '标签';

  @override
  String get posterSourceReportedSubtitle => '来源提供时显示';

  @override
  String get posterSubDubBadge => '字幕 / 配音';

  @override
  String get posterScoreBadgeSubtitle => '可用时的目录评分';

  @override
  String get posterGenreBadgeSubtitle => '第一个可用类型';

  @override
  String get posterGenreLandscapeOnlySubtitle => '仅横版卡片可用';

  @override
  String get posterAdultBadge => '18+ 分级';

  @override
  String get posterAdultBadgeSubtitle => '仅适用于明确标记为成人的标题';

  @override
  String get posterWatchProgressBadge => '观看进度';

  @override
  String get posterWatchProgressBadgeSubtitle => '仅当追踪器提供已观看数量时';

  @override
  String get posterCardSizeSmall => '小';

  @override
  String get posterCardSizeLarge => '大';

  @override
  String get modeKids => '儿童';

  @override
  String get modeKidsActive => '儿童模式已开启';

  @override
  String get modeOffline => '离线';

  @override
  String get modeOfflineActive => '离线，无网络连接';

  @override
  String get coachMarkGotIt => '知道了';

  @override
  String get coachMarksSetting => '功能提示';

  @override
  String get coachMarksSettingSubtitle => '功能首次出现时显示一次性提示';

  @override
  String get coachMarkSettingsSearchTitle => '快速找到任何设置';

  @override
  String get coachMarkSettingsSearchBody => '在上方搜索框输入，即可直接跳到某个设置，无需浏览所有部分。';

  @override
  String get coachMarkDownloadsTitle => '你的下载在这里';

  @override
  String get coachMarkDownloadsBody => '下载的剧集和章节会显示在这里，可离线播放。打开标题可管理其剧集。';

  @override
  String get globalCatalog => '全球目录';

  @override
  String get globalCatalogUnavailable => '无法连接全球目录。';

  @override
  String get detailEpisodeSourceMatrixTitle => '剧集 × 来源可用性';

  @override
  String get detailEpisodeSourceMatrixNote =>
      '剧集被解析或下载后，来源才会出现。未检查的剧集是未知，而非不可用；来源未出现在已解析列表中，并不证明它没有该剧集。';

  @override
  String get detailEpisodeSourceAvailable => '可用';

  @override
  String get detailEpisodeSourceNotInResolve => '不在已解析列表中';

  @override
  String get detailEpisodeSourceUnknown => '未知';

  @override
  String get detailEpisodeSourceSubtitle => '字幕';

  @override
  String get detailEpisodeSourceSubtitleUnknown => '未知';

  @override
  String get detailEpisodeSourceSubtitleNone => '此来源无字幕';

  @override
  String get detailEpisodeSourceAudioUnknown => '未知';

  @override
  String detailEpisodeSourceUnknownEpisodes(int count) {
    return '$count 集尚未检查';
  }

  @override
  String detailEpisodeSourceMoreSources(int count) {
    return '另有 $count 个已知来源未显示';
  }

  @override
  String get localLibraryTitle => '本地书库';

  @override
  String get localLibrarySubtitle => '此设备上的 EPUB、CBZ 和 PDF 文件';

  @override
  String get localLibraryImport => '导入书籍';

  @override
  String get localLibraryEmpty => '尚无本地书籍。导入 EPUB、CBZ 或 PDF 文件。';

  @override
  String get localLibraryGateClosed => '此个人资料目前无法使用本地书库。';

  @override
  String localLibraryNoReader(String format) {
    return '尚无 $format 阅读器。文件仍保留在本地书库中。';
  }

  @override
  String get localLibraryDeleteTitle => '删除这本书？';

  @override
  String get localLibraryDeleteBody => '导入的文件将从此设备中删除。';

  @override
  String get localLibraryDeleteFailed => '无法删除这本书。';

  @override
  String get localLibraryImportFailed => '无法导入该文件。';

  @override
  String get localLibraryImported => '书籍已导入';

  @override
  String get localLibraryAlreadyPresent => '这本书已在本地书库中。';

  @override
  String get localLibraryOpenFailed => '无法打开这本书。';

  @override
  String get subtitleStyleLocked => '儿童资料、无痕模式或资料加载期间，字幕样式已锁定。';

  @override
  String get supportSubtitle => '报告问题并准确预览将发送的内容。未经您的同意，任何内容都不会离开此设备。';

  @override
  String get supportCategory => '类别';

  @override
  String get supportCategoryBug => '缺陷';

  @override
  String get supportCategoryCrash => '崩溃';

  @override
  String get supportCategoryPlayback => '播放';

  @override
  String get supportCategoryReader => '阅读器';

  @override
  String get supportCategoryOther => '其他';

  @override
  String get supportNote => '发生了什么？';

  @override
  String get supportNoteHint => '描述问题，以及您原本期望的结果。';

  @override
  String get supportContextTitle => '将发送的上下文';

  @override
  String get supportIncludeLogs => '包含诊断日志';

  @override
  String get supportIncludeLogsBody => '附上应用内日志和上述上下文，以便重现问题。秘密信息会在发送前被隐藏。';

  @override
  String get supportSend => '发送报告';

  @override
  String get supportShareText => '以文本分享';

  @override
  String supportCooldown(int seconds) {
    return '等待 $seconds 秒';
  }

  @override
  String get crashReportsBody => '发送匿名崩溃报告';

  @override
  String get statsStreakToggle => '显示连续记录';

  @override
  String get statsStreakToggleHint => '隐藏连续记录不会停止记录，也不会删除历史。重新打开即可看到真实天数。';

  @override
  String get becauseYouLessLikeThis => '减少这类推荐';

  @override
  String get becauseYouLessLikeThisDone => '好的，我们会减少这类推荐。';

  @override
  String get scheduleViewList => '列表';

  @override
  String get scheduleViewCalendar => '日历';

  @override
  String get scheduleWeekPrevious => '上一周';

  @override
  String get scheduleWeekNext => '下一周';

  @override
  String get scheduleWeekCurrent => '本周';

  @override
  String get scheduleCalendarEmptyDay => '没有关注的剧集';

  @override
  String get scheduleCalendarEmptyWeek => '本周没有关注的剧集';

  @override
  String get scheduleCalendarHidden => '儿童和无痕模式下不显示周历。';

  @override
  String get schedulePartialAiring => '部分播出信息未能加载 — 此列表可能不完整。';

  @override
  String get modeIndicatorKids => '儿童';

  @override
  String get emailRequired => '邮箱为必填项';

  @override
  String get invalidEmail => '请输入有效的邮箱地址';

  @override
  String get passwordRequired => '密码为必填项';

  @override
  String get nameRequired => '姓名为必填项';

  @override
  String get passwordWeak => '弱';

  @override
  String get passwordFair => '一般';

  @override
  String get passwordStrong => '强';

  @override
  String get passwordVeryStrong => '非常强';

  @override
  String get navStyleSection => '导航样式';

  @override
  String get navStyleDock => 'Dock';

  @override
  String get navStyleLiquidGlass => '液态玻璃';

  @override
  String get navGlassQualitySection => '玻璃质量';

  @override
  String get navGlassQualityPremium => '高级';

  @override
  String get navGlassQualityStandard => '标准';

  @override
  String get navGlassQualityPremiumSubtitle => '最细致的玻璃效果';

  @override
  String get navGlassQualityStandardSubtitle => '更轻的效果，滚动更流畅';

  @override
  String get navGlassBlurBackground => '模糊背景';

  @override
  String get navGlassBlurBackgroundSubtitle => '柔化液态导航栏后面的图稿';

  @override
  String get navLiquidBehavior => '导航行为';

  @override
  String get navKeepExpanded => '保持导航展开';

  @override
  String get navKeepExpandedSubtitle => '滚动时保持标签页和标签可见';

  @override
  String get navNavbarVisibility => '导航栏可见性';

  @override
  String get navVisibilityOffDefault => '关（默认）';

  @override
  String get navVisibilityOff => '关';

  @override
  String get navVisibilitySubtitle => '使整个玻璃背景变暗，让图标更清晰。';

  @override
  String get navChangeContentMode => '更改内容模式';

  @override
  String get navGlassTint => '玻璃色调';

  @override
  String get navGlassTintSubtitle => '一起调整标签栏和模式按钮。';

  @override
  String get navGlassTintWhite => '白色';

  @override
  String get navGlassTintBlack => '黑色';

  @override
  String navGlassTintBlackPercent(int percent) {
    return '$percent% 黑色色调';
  }

  @override
  String get downloadQueueTitle => '下载队列';

  @override
  String get downloadQueueDragPriority => '拖动以设置优先级';

  @override
  String get downloadQueueWaitingWifi => '等待 Wi-Fi（计量连接）';

  @override
  String get downloadQueueQueued => '排队中';

  @override
  String get downloadQueueFailedNoReason => '下载失败。未记录原因。';

  @override
  String downloadQueueSpaceDownloaded(String size) {
    return '已下载 $size';
  }

  @override
  String downloadQueueSpaceNeedsMore(String size) {
    return '队列还需要约 $size';
  }

  @override
  String downloadQueueUnknownSizeQueued(int count) {
    return '$count 个排队中，大小未知';
  }

  @override
  String downloadQueueUnknownSizeDownloaded(int count) {
    return '$count 个已下载，大小未知';
  }

  @override
  String get downloadQueueBlockedIdentity => '个人资料加载完成前，下载队列不可用。';

  @override
  String get downloadQueueBlockedIncognito => '无痕模式开启时，下载队列不可用。';

  @override
  String get readerBookmarksNotes => '书签与笔记';

  @override
  String get readerMarksSessionOnly => '仅限本次会话 — 不会保存。';

  @override
  String get readerMarksEmpty => '本章尚无标记页面。';

  @override
  String readerMarkPage(int page) {
    return '第 $page 页';
  }

  @override
  String get readerMarkEditNote => '编辑笔记';

  @override
  String get readerMarkRemove => '移除标记';

  @override
  String readerMarkNoteOnPage(int page) {
    return '在第 $page 页添加笔记';
  }

  @override
  String get readerBookmarkPage => '标记此页';

  @override
  String get readerRemovePageBookmark => '移除页面书签';

  @override
  String readerMarkNoteTitle(int page) {
    return '笔记 · 第 $page 页';
  }

  @override
  String get readerMarkNoteHint => '为此页写一条笔记';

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
  String get profileTurnOffWhoWatchingTitle => '关闭“谁在观看”？';

  @override
  String get profileTurnOffWhoWatchingBody =>
      '应用将直接打开当前个人资料，启动时不要求 PIN。在应用内切换个人资料时，PIN 仍保持启用。';

  @override
  String get profileDeleteTitle => '删除个人资料？';

  @override
  String profileDeleteBody(String name) {
    return '要从此帐户中删除 $name 及其保存的列表和进度吗？';
  }

  @override
  String profileRecoveryTitle(String name) {
    return '$name 仅在此手机上';
  }

  @override
  String get profileRecoveryBody =>
      '此个人资料不在云同步中。它可能是在离线时创建的，或已在另一台设备上删除。仅当你希望它出现在所有设备上时才恢复它。无论如何，其本地数据都是安全的。';

  @override
  String get profileDontAskAgain => '不再询问';

  @override
  String get profileRestoreToCloud => '恢复到云端';

  @override
  String get profileRestoreFailed => '无法恢复个人资料。请稍后再试。';

  @override
  String get profileWhoWatching => '谁在观看？';

  @override
  String get profilePickUpLeftOff => '从上次停下的地方继续。';

  @override
  String profileReadyNextWatch(String name) {
    return '准备好下一次观看了吗，$name？';
  }

  @override
  String get profileChooseWhoWatching => '选择谁在观看。每个个人资料都有自己的列表和进度。';

  @override
  String get profileAskWhoOnLaunch => '启动时询问谁在观看';

  @override
  String get profileAskWhoOnLaunchSubtitle => '关闭后会直接打开当前个人资料，即使它有 PIN 码。';

  @override
  String get profileAskOnLaunch => '启动时询问';

  @override
  String get profileAskOnLaunchSubtitle => '应用打开时显示个人资料选择器。';

  @override
  String get profileCreateAnother => '在此帐户上创建另一个个人资料';

  @override
  String profileMaxReachedCount(int max) {
    return '已达到 $max 个个人资料上限';
  }

  @override
  String get profileMaxReached => '已达到个人资料上限';

  @override
  String get profileManageProfiles => '管理个人资料';

  @override
  String get profileOtherProfiles => '其他个人资料';

  @override
  String get profileCurrentProfile => '当前个人资料';

  @override
  String get profileSwitchProfileAction => '切换个人资料';

  @override
  String profileRecover(String name) {
    return '恢复 $name';
  }

  @override
  String get profileAvailableDeviceOnly => '仅在此设备上可用';

  @override
  String get profileLockedProfile => '已锁定的个人资料';

  @override
  String profileSelectProfile(String name) {
    return '选择个人资料 $name';
  }

  @override
  String profileEditNamed(String name) {
    return '编辑 $name';
  }

  @override
  String profileDeleteNamed(String name) {
    return '删除 $name';
  }

  @override
  String get profileDefaultProfile => '默认个人资料';

  @override
  String get profileLockSaveRecoveryCode => '保存您的恢复代码';

  @override
  String get profileLockRecoveryCodePrivateBody =>
      '请保密此代码。如果忘记此个人资料的 PIN，您将需要它。更改 PIN 会替换此代码。';

  @override
  String get profileLockSavedIt => '我已保存';

  @override
  String profileLockDigitsEntered(int count) {
    return '已输入 $count 位数字';
  }

  @override
  String get profileLockBackspace => '退格';

  @override
  String get profileLockEnter46DigitPin => '输入 4 位或 6 位 PIN。';

  @override
  String get profileLockPreviousPinBody => '如果此设备在同步前使用不同的 PIN，也请输入之前的 PIN。';

  @override
  String get profileLockPreviousPinHint => '此设备之前的 PIN';

  @override
  String get profileLockForgotPin => '忘记 PIN？';

  @override
  String get profileLockEnterCurrentPin => '输入您当前的 PIN。';

  @override
  String profileLockEnterAllDigits(int length) {
    return '输入全部 $length 位数字。';
  }

  @override
  String get profileLockChoose46DigitPin => '选择 4 位或 6 位 PIN。';

  @override
  String get profileLockRemoveTitle => '移除个人资料锁定';

  @override
  String get profileLockEnableFingerprint => '启用指纹';

  @override
  String get profileLockCurrentPin => '当前 PIN';

  @override
  String get profileLockEnterNewPin => '输入新 PIN';

  @override
  String get profileLockChooseNew46DigitPin => '选择新的 4 位或 6 位 PIN';

  @override
  String get profileLockUseFingerprintOnPhone => '在此手机上使用指纹';

  @override
  String get profileLockFingerprintBody => '您的 PIN 仍可使用。其他设备保留各自的设置。';

  @override
  String get profileLockChoosePinLength => '选择 PIN 长度';

  @override
  String profileLockDigitsCount(int length) {
    return '$length 位数字';
  }

  @override
  String get profileLockUseKeypad => '使用 PIN 键盘';

  @override
  String get profileLockUseLegacyPin => '使用旧 PIN';

  @override
  String get profileLockEditCurrentPin => '编辑当前 PIN';

  @override
  String get profileLockChangePinLength => '更改 PIN 长度';

  @override
  String get profileLockRecoverTitle => '恢复个人资料 PIN';

  @override
  String get profileLockRecoverBody => '使用设置此个人资料 PIN 时保存的私密恢复代码。';

  @override
  String get profileLockRecoveryCodeHint => '恢复代码';

  @override
  String get profileLockNewPinHint => '新 PIN（4 位或 6 位数字）';

  @override
  String get profileLockResetPin => '重置 PIN';

  @override
  String get accountExportTitle => '导出我的数据';

  @override
  String get accountExportBody =>
      '创建包含您的账户、个人资料、资料库、历史记录、设置和通知的 JSON 文件。密码、令牌和秘密永不包含在内。来源配置因可能包含凭据而被省略——请使用备份与恢复处理。';

  @override
  String get accountExportUnavailable => '目前无法导出。未导出任何内容。';

  @override
  String get accountExportShareSubject => 'Hutatsu 数据导出';

  @override
  String get accountExportShareFailed => '无法分享导出文件。';

  @override
  String get accountDeleted => '您的账户已被删除。';

  @override
  String get accountDeleteReauthFailed => '重新验证失败。您的账户未被删除。';

  @override
  String get accountDeleteServerUnavailable => '服务器上尚不支持删除账户。您的账户未被删除。';

  @override
  String get accountDeleteServerFailed => '服务器无法删除您的账户。账户未被删除——请稍后再试。';

  @override
  String get accountDeleteMfaUnknown => '无法检查双重验证状态。您的账户未被删除。';

  @override
  String get accountDeleteUnavailableProfile => '此个人资料或模式下无法删除。您的账户未被删除。';

  @override
  String get accountDeleteTitle => '删除账户';

  @override
  String accountDeleteBody(String email) {
    return '这将永久删除您的 Hutatsu 账户（$email）、所有个人资料、资料库、历史记录和云端数据，并从此设备移除此账户。此操作无法撤销。如需副本，请先导出您的数据。';
  }

  @override
  String get accountDeleteTypeEmail => '输入您的电子邮件以确认';

  @override
  String get accountDeleteTwoFactorCode => '双重验证码';

  @override
  String get accountDeleteMfaUnavailable => '无法检查双重验证状态，因此目前无法删除。您的账户未被删除。';

  @override
  String get accountDeleting => '正在删除…';

  @override
  String get accountDeleteMyAccount => '删除我的账户';

  @override
  String get modePresetCinema => '影院';

  @override
  String get modePresetSaver => '省流';

  @override
  String get modePresetLight => '轻量';

  @override
  String modePresetApplyTitle(String name) {
    return '$name模式';
  }

  @override
  String get modePresetApplyBody => '将此预设应用于播放质量、自动播放、预告片和快进设置？之后仍可单独修改各项。';

  @override
  String modePresetApplied(String name) {
    return '已应用$name模式';
  }

  @override
  String get modePresetLocked => '此个人资料已锁定模式预设';

  @override
  String get modePresetIncognito => '无痕模式下不会保存预设。';

  @override
  String get modePresetSomeLocked => '部分预设已对此个人资料锁定。';

  @override
  String get settingsResetSection => '重置此部分';

  @override
  String get settingsResetSectionTitle => '重置此部分？';

  @override
  String get settingsResetSectionDone => '已将此部分重置为默认值';

  @override
  String get settingsResetSectionLocked => '此个人资料已锁定重置';

  @override
  String get settingsPluginsSubtitle => '用于播放器、阅读器等的声明式插件';

  @override
  String get settingsSourceSetupWizard => '来源设置向导';

  @override
  String get settingsSourceSetupWizardSubtitle => '安装扩展、检查状态、备用顺序';

  @override
  String get settingsSourceHealthDashboard => '来源状态面板';

  @override
  String get settingsSourceHealthDashboardSubtitle => '每个来源的状态、延迟和上次可用时间';

  @override
  String get settingsSourceCatalogue => '来源目录';

  @override
  String get hutatsuAccount => 'Hutatsu 账户';

  @override
  String get accountSyncCollectionsSubtitle => '选择要同步的内容，或从服务器删除';

  @override
  String get accountPairTvSubtitle => '使用代码将电视登录到此账户';

  @override
  String get accountExportSubtitle => '账户数据的 JSON 副本，不含秘密';

  @override
  String get accountDeleteSubtitle => '永久删除账户和云端数据';

  @override
  String get sourcePriorityDeadReason => '最近无法使用';

  @override
  String sourcePriorityPlayedTimes(int count) {
    return '已播放$count次';
  }

  @override
  String get sourcePrioritySlow => '慢';

  @override
  String get sourcePriorityMoveFootnote =>
      '移动来源可将其固定在你放置的位置。其余按实际对你有效的顺序排序。在其详情页面固定的标题会忽略此列表。';

  @override
  String get sourcePriorityDragFootnote =>
      '拖动来源可将其固定在你放置的位置。其余按实际对你有效的顺序排序。在其详情页面固定的标题会忽略此列表。';

  @override
  String get sourcePriorityTryTopPrefix => '尝试前';

  @override
  String get sourcePrioritySourceSingular => ' 个来源';

  @override
  String get sourcePrioritySourcePlural => ' 个来源';

  @override
  String get sourcePriorityTryFewer => '尝试更少的来源';

  @override
  String get sourcePriorityTryMore => '尝试更多的来源';

  @override
  String get sourcePriorityAutoResolveNote =>
      'Auto Resolve会按顺序尝试，并在第一个拥有该标题的来源处停止。数量越少，当没有任何来源拥有时播放开始得越快。';

  @override
  String get sourcePriorityUnpinAll => '取消全部固定';

  @override
  String get sourcePriorityNoSources => '未安装来源';

  @override
  String get sourcePriorityStopsHereMove => 'Auto Resolve在此停止 · 将一个上移即可使用';

  @override
  String get sourcePriorityStopsHereDrag => 'Auto Resolve在此停止 · 将一个向上拖动即可使用';

  @override
  String sourcePriorityMoveUp(String name) {
    return '上移$name';
  }

  @override
  String sourcePriorityMoveDown(String name) {
    return '下移$name';
  }

  @override
  String get authVerificationMisconfigured => '登录验证配置不正确';

  @override
  String get authLoadSignInOptionsFailed => '无法加载登录选项。请检查连接后重试。';

  @override
  String get authCheckEmailConfirm => '请查看邮箱确认账户，然后登录。';

  @override
  String get authTooManyResetEmails => '重置邮件过多。请稍后再试。';

  @override
  String get authResetEmailFailed => '无法发送重置邮件';

  @override
  String get authConfirmEmailFirst => '请先确认邮箱，然后登录。';

  @override
  String get authReconnectNewServer => '无法登录。如果这是您第一次使用新服务器，请重新创建账户。';

  @override
  String get authAccountMayExist => '使用此邮箱的账户可能已存在。请尝试登录。';

  @override
  String get authChooseStrongerPassword => '请选择更强的密码。';

  @override
  String get settingsWatchTracking => '观看追踪';

  @override
  String get settingsActivitySharing => '活动分享';

  @override
  String get settingsDiscordPresenceSubtitle => '在 Discord 上显示你正在观看的内容';

  @override
  String get contentWarningsTitle => '内容警告';

  @override
  String get contentWarningsSubtitle =>
      '电影或剧集开始时显示一张简短卡片（暴力、粗口…）。仅用该标题的 IMDb id 查询免费社区网站';

  @override
  String get watchPartyPresenceSubtitle => '在观影派对中显示我正在观看（默认关闭）';

  @override
  String get discordLoginIncomplete => '无法完成 Discord 登录。请重试。';

  @override
  String get discordLoginFailed => 'Discord 登录失败';

  @override
  String trackerAutoSyncBlurb(String name) {
    return '开始看一部动漫时它会被标记为“在看”，每看完一集计数都会更新，你为标题设置的状态会推送到 $name。仅限动漫。';
  }

  @override
  String get authGifTooLarge => '这个 GIF 太大，无法安全优化。请尝试更小的文件。';

  @override
  String get authGifReadFailed => '无法读取该 GIF 文件。';

  @override
  String get readerLeftToRight => '从左到右';

  @override
  String get readerRightToLeft => '从右到左';

  @override
  String get readerFitContain => '完整显示';

  @override
  String get readerFitWidth => '宽度';

  @override
  String get readerFitHeight => '高度';

  @override
  String get readerFitOriginal => '原始';

  @override
  String get readerFitSmart => '智能';

  @override
  String get readerColorBlack => '黑色';

  @override
  String get readerColorWhite => '白色';

  @override
  String get readerColorGray => '灰色';

  @override
  String get readerColorSepia => '棕褐色';

  @override
  String get readerColorDark => '深色';

  @override
  String get readerColorPaper => '纸张';

  @override
  String get readerFilterGrayscale => '灰度';

  @override
  String get readerFilterInvert => '反色';

  @override
  String get readerLandscape => '横屏';

  @override
  String get readerFontSerif => '衬线';

  @override
  String get authPhotoFromGallery => '从相册选择照片';

  @override
  String get authAnimatedGifFile => '动态 GIF 文件';

  @override
  String get authAlreadyHaveAccount => '已经有账号了？';

  @override
  String get authCouldNotRestoreNames => '无法恢复两个名称。请检查你的连接。';

  @override
  String authCouldNotOpenProviderSignIn(String provider) {
    return '无法打开 $provider 登录。请检查连接后重试。';
  }

  @override
  String get authCouldNotLoadOtherSignIn => '无法加载其他登录选项。';

  @override
  String get authOrContinueWith => '或使用以下方式继续';

  @override
  String get authLibraryBackupIncomplete => '资料库备份未完成。请重试。';

  @override
  String get authLibrarySyncIncomplete => '资料库同步未完成。请重试。';

  @override
  String authSessionExpiredReconnect(String account) {
    return '你的会话已过期。输入密码以重新连接 $account 并同步你的资料库。';
  }

  @override
  String get authConnectionReady => '连接已就绪';

  @override
  String get authCheckingConnection => '正在检查连接';

  @override
  String get authAllSetWelcomeBack => '一切就绪。欢迎回来！';

  @override
  String get authCouldntFinishConnecting => '无法完成连接';

  @override
  String get authGettingThingsReady => '正在准备…';

  @override
  String get authSavedDataStillHere => '你保存的数据仍在这里。联网后请重试。';

  @override
  String get authAccountListsStay => '你的账号和列表会一直保留。';

  @override
  String get authTrackerConnectStartFailed => '无法开始。请重试。';

  @override
  String get authTrackerConnectReadFailed => '无法读取追踪器。请重试。';

  @override
  String get authCompleteSignInFailed => '无法完成登录。请获取新代码后重试。';

  @override
  String get foreignImportUnavailableNoProfile => '个人资料加载前不可用；访客个人资料无法导入';

  @override
  String get foreignImportUnavailableIncognito => '隐身模式开启时不可用';

  @override
  String get foreignImportSubtitleKidsBlocked => '先预览；成人或未评级条目在儿童个人资料中仍被阻止';

  @override
  String get foreignImportSubtitleToggleOff => '先预览；在隐私中开启18+开关之前，成人或未评级条目仍被阻止';

  @override
  String get foreignImportSubtitleToggleOn => '先预览；由于18+开关已开启，可以添加成人条目';

  @override
  String get backupFileTooLargeToImport => '该文件太大，无法导入。';

  @override
  String get backupCouldNotReadThatFile => '无法读取该文件。';

  @override
  String get importFromAnotherAppQuestion => '从其他应用导入？';

  @override
  String get importFromAnotherApp => '从其他应用导入';

  @override
  String get addEntriesLabel => '添加条目';

  @override
  String foreignImportPreviewCounts(
    int entries,
    int duplicates,
    int invalid,
    int unsupported,
    int blocked,
    int total,
  ) {
    return '$entries个条目可添加。\n$duplicates个重复，$invalid个无效，$unsupported个不受支持的目录，$blocked个被个人资料门阻止（共查看$total个）。';
  }

  @override
  String get backupProfileChangedPreviewAgain => '个人资料已更改；请重新预览该文件。';

  @override
  String get importWasNotApplied => '导入未应用。';

  @override
  String foreignImportAddedReport(int added, int alreadyPresent, int blocked) {
    return '已添加$added个，已存在$alreadyPresent个，已阻止$blocked个。';
  }

  @override
  String get restoreStremioAddonsFailed => '无法恢复 Stremio 插件。已保留当前插件。';

  @override
  String get restoreSourcesLockedFailed => '此配置文件使用主配置文件的来源。';

  @override
  String get restoreSubscribedShowFailed => '一个订阅的节目';

  @override
  String get restoreDeletedNotificationFailed => '一条已删除的通知';

  @override
  String get restoreNotificationFailed => '一条通知';

  @override
  String get restoreProfileSourceListsFailed => '个人资料来源列表';

  @override
  String restoreSourceReposFailed(String name) {
    return '$name 仓库';
  }

  @override
  String restoreSourceRepoFailed(String name, String detail) {
    return '$name 仓库：$detail';
  }

  @override
  String restoreProviderRepoFailed(String detail) {
    return '提供商仓库：$detail';
  }

  @override
  String restoreSourceRepositoryFailed(String name, String detail) {
    return '$name 仓库：$detail';
  }

  @override
  String restoreSourceExtensionFailed(String name, String detail) {
    return '$name 扩展：$detail';
  }

  @override
  String restoreSourceScraperFailed(String name, String detail) {
    return '$name 抓取器：$detail';
  }

  @override
  String restoreSourceExtensionUnclaimedFailed(String name, String detail) {
    return '$name 扩展：$detail（个人资料尚未认领此仓库）';
  }

  @override
  String restoreSourcePluginFailed(String name, String detail) {
    return '$name 插件：$detail';
  }

  @override
  String restoreSourceItemFailed(String name, String detail) {
    return '$name 来源：$detail';
  }

  @override
  String restoreNovelSourceFailed(String detail) {
    return '小说来源：$detail';
  }

  @override
  String restoreProviderFailed(String detail) {
    return '提供商：$detail';
  }

  @override
  String restoreSmartCollectionsRefused(int imported, int refused) {
    return '智能收藏：已恢复 $imported 个，拒绝 $refused 个（其他个人资料、损坏或超出上限）。';
  }

  @override
  String get stremioInstallInvalidUrl => '插件 URL 无效';

  @override
  String get stremioInstallUrlScheme => '插件 URL 必须以 http:// 或 https:// 开头';

  @override
  String get stremioInstallAlreadyInstalled => '插件已安装';

  @override
  String get stremioInstallCatalogueUnavailable => '目录不可用';

  @override
  String get stremioInstallManifestIdentityChanged =>
      '此插件现在报告不同的身份。请在“来源”中重新配置或删除它。';

  @override
  String get stremioInstallManifestRefreshFailed => '无法刷新此插件的清单。';

  @override
  String get stremioInstallAddonNotInstalled => '插件未安装';

  @override
  String get stremioInstallAddonUrlUnavailable => '插件 URL 不可用';

  @override
  String get stremioInstallSecureStorageUnavailable => '安全存储不可用';

  @override
  String get stremioInstallAddonNoLongerAvailable => '插件已不可用';

  @override
  String get stremioInstallCatalogueNoLongerAvailable => '目录已不可用';

  @override
  String get stremioInstallGenreNoLongerAvailable => '类型已不可用';

  @override
  String get stremioInstallAddonChangedWhileLoading => '插件在加载期间发生了变化';

  @override
  String get stremioInstallTitleUnavailable => '标题不可用';

  @override
  String get stremioInstallConfigurationSwitchFailed => '无法切换插件配置';

  @override
  String get stremioInstallConfigurationChangedRetry => '插件配置已更改；请重试';

  @override
  String get stremioInstallInvalidConfiguration => '插件配置无效';

  @override
  String get stremioInstallConfigurationSaveFailed => '无法保存插件配置';

  @override
  String get stremioInstallRequestFailed => '插件请求失败';

  @override
  String get novelTranslationTitle => '小说翻译';

  @override
  String get novelTranslationChapterAction => '翻译本章';

  @override
  String get novelTranslationSelectionAction => '翻译所选文本';

  @override
  String get novelTranslationNoTargetLanguage => '请先在翻译设置中选择目标语言。';

  @override
  String get novelTranslationSurfaceDisabled => '小说翻译已在翻译设置中关闭。';

  @override
  String get novelTranslationEmptyText => '没有可翻译的文本。';

  @override
  String get novelTranslationProviderError => '提供方无法翻译此文本。请检查连接和提供方设置。';

  @override
  String get novelTranslationTruncated => '本章很长，因此只翻译了开头部分。';

  @override
  String get translationSection => '翻译';

  @override
  String get translationSourceLanguage => '源语言';

  @override
  String get translationTargetLanguage => '目标语言';

  @override
  String get translationProvider => '在线提供方';

  @override
  String get translationInvalidInstanceUrl => '请输入有效的实例 URL（https://…），或留空。';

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
  String get sourceSettingsScope => '仅适用于此来源，对此设备上的每个个人资料都有效。重置将恢复来源的默认值。';

  @override
  String get sourcePrefsScope => '由该来源本身存储，并由此设备上的每个个人资料共享。';

  @override
  String get couldNotLoadSourceSettings => '无法加载此来源的设置。请确认来源已启用，然后重试。';

  @override
  String get sourceSettingsSaveFailed => '无法保存此来源的设置。请重试。';

  @override
  String get sourceSettingsCheckFailed => '无法检查此来源的设置。点按重试。';

  @override
  String nSelected(int count) {
    return '已选 $count 项';
  }

  @override
  String get linkCopied => '链接已复制';

  @override
  String get shareIncognitoWarning => '无痕模式已开启——此链接仍会离开应用。';

  @override
  String bulkMarkAborted(int count) {
    return '中途停止——个人资料已更改，已标记 $count 项';
  }
}

/// The translations for Chinese, as used in Taiwan (`zh_TW`).
class AppLocalizationsZhTw extends AppLocalizationsZh {
  AppLocalizationsZhTw() : super('zh_TW');

  @override
  String get metadataSources => '中繼資料來源';

  @override
  String get metadataCover => '海報';

  @override
  String metadataConflict(String field) {
    return '來源不一致：$field';
  }

  @override
  String metadataUnknown(String fields) {
    return '尚不清楚：$fields';
  }

  @override
  String get cancel => '取消';

  @override
  String get ok => '好的';

  @override
  String get save => '儲存';

  @override
  String get close => '關閉';

  @override
  String get retry => '重試';

  @override
  String get search => '搜尋';

  @override
  String get gifPickerTitle => '選擇 GIF';

  @override
  String get gifPickerSearchHint => '搜尋 KLIPY';

  @override
  String get gifPickerUnavailable => 'GIF 搜尋暫時無法使用。';

  @override
  String get gifPickerSignIn => '登入後搜尋 GIF。';

  @override
  String get gifPickerLoadFailed => '無法載入 GIF，請檢查網路連線。';

  @override
  String get gifPickerSearchPrompt => '搜尋 GIF';

  @override
  String get gifPickerNoResults => '找不到 GIF';

  @override
  String get gifPickerSelect => '選擇 GIF';

  @override
  String gifPickerSelectTitle(String title) {
    return '選擇 $title';
  }

  @override
  String get gifPickerPoweredBy => 'Powered by KLIPY';

  @override
  String get off => '關';

  @override
  String get on => '開';

  @override
  String get done => '完成';

  @override
  String get next => '下一步';

  @override
  String get back => '返回';

  @override
  String get bootStageFirebase => 'Firebase';

  @override
  String get bootStageAppleTv => 'Apple TV';

  @override
  String get bootStageOfflineProbe => '連線檢查';

  @override
  String get bootStageMediaKit => '媒體播放器';

  @override
  String get bootStageHive => '本機儲存';

  @override
  String get bootStageSupabase => '雲端同步';

  @override
  String get bootStageStarting => '正在啟動…';

  @override
  String bootStageFailed(String stage) {
    return '無法啟動$stage';
  }

  @override
  String get bootContinue => '繼續';

  @override
  String bootRetryWithCount(int count) {
    return '重試（還剩 $count 次）';
  }

  @override
  String bootFallbackNote(String stage) {
    return '將在沒有$stage的情況下繼續 — 會在背景重試。';
  }

  @override
  String bootFallbackNoteGeneric(String stage) {
    return '將在沒有$stage的情況下繼續。';
  }

  @override
  String get edit => '編輯';

  @override
  String get delete => '刪除';

  @override
  String get share => '分享';

  @override
  String get copy => '複製';

  @override
  String get play => '播放';

  @override
  String get pause => '暫停';

  @override
  String get yes => '是';

  @override
  String get no => '不';

  @override
  String get all => '全部';

  @override
  String get none => '無';

  @override
  String get auto => '汽車';

  @override
  String get add => '新增';

  @override
  String get remove => '移除';

  @override
  String get install => '安裝';

  @override
  String get uninstall => '解除安裝';

  @override
  String get reset => '重設';

  @override
  String get clear => '清除';

  @override
  String get resume => '繼續';

  @override
  String get download => '下載';

  @override
  String get update => '更新';

  @override
  String get apply => '套用';

  @override
  String get enable => '啟用';

  @override
  String get create => '建立';

  @override
  String get rename => '重新命名';

  @override
  String get move => '移動';

  @override
  String get join => '加入';

  @override
  String get leave => '離開';

  @override
  String get skip => '跳過';

  @override
  String get later => '稍後';

  @override
  String get dismiss => '關閉';

  @override
  String get refresh => '重新整理';

  @override
  String get more => '更多';

  @override
  String get info => '資訊';

  @override
  String get filter => '篩選';

  @override
  String get connect => '連線';

  @override
  String get disconnect => '中斷連線';

  @override
  String get signIn => '登入';

  @override
  String get logOut => '登出';

  @override
  String get tryAgain => '再試一次';

  @override
  String get showDetails => '顯示詳細資料';

  @override
  String get hideDetails => '隱藏詳細資料';

  @override
  String get notNow => '現在不要';

  @override
  String get change => '變更';

  @override
  String get go => '前往';

  @override
  String get read => '閱讀';

  @override
  String get web => '網路';

  @override
  String get live => '居住';

  @override
  String get sub => '子';

  @override
  String get dub => '配音';

  @override
  String get nsfw => 'NSFW';

  @override
  String get system => '系統';

  @override
  String get custom => '自訂';

  @override
  String get defaultLabel => '預設';

  @override
  String get selected => '已選';

  @override
  String get loading => '載入中…';

  @override
  String get searching => '搜尋中';

  @override
  String get searchingEllipsis => '搜尋中…';

  @override
  String get downloading => '下載中…';

  @override
  String get updating => '更新中…';

  @override
  String get testing => '測試中…';

  @override
  String get working => '正常';

  @override
  String get dead => '失效';

  @override
  String get error => '錯誤';

  @override
  String get appLanguage => 'App 語言';

  @override
  String get appLanguageSubtitle => '介面語言';

  @override
  String get appLanguageSystem => '系統（自動）';

  @override
  String appLanguageSystemSubtitle(String name) {
    return '系統（$name）';
  }

  @override
  String get appLanguageKeywords =>
      '語言 地區 翻譯 i18n 介面 日語 中文 西班牙語 德語 法語 義大利語 language locale translation japanese chinese spanish german french italian';

  @override
  String get settingsTitle => '設定';

  @override
  String get settingsSearchHint => '搜尋設定';

  @override
  String settingsNoMatch(String query) {
    return '沒有與「$query」相符的設定';
  }

  @override
  String get settingsSectionAccount => '帳號與同步';

  @override
  String get settingsSectionSources => '來源';

  @override
  String get settingsSectionPlayback => '播放';

  @override
  String get settingsSectionReading => '閱讀';

  @override
  String get settingsSectionHistory => '紀錄';

  @override
  String get settingsSectionDownloads => '下載';

  @override
  String get settingsSectionInterface => '介面';

  @override
  String get settingsSectionNotifications => '通知';

  @override
  String get settingsSectionAdvanced => '進階';

  @override
  String get settingsSectionAbout => '關於';

  @override
  String get settingsSectionAccountSummary => '追蹤、Discord、備份、同步';

  @override
  String get settingsSectionSourcesSummary => '擴充套件、目前來源、更新';

  @override
  String get settingsSectionPlaybackSummary => '畫質、自動播放、速度';

  @override
  String get settingsSectionReadingSummary => '漫畫與小說閱讀預設';

  @override
  String get settingsSectionHistorySummary => '看過的作品';

  @override
  String get settingsSectionDownloadsSummary => '下載、儲存空間、種子';

  @override
  String get settingsSectionInterfaceSummary => '外觀、語言、搜尋版面';

  @override
  String get settingsSectionNotificationsSummary => '新一集通知';

  @override
  String get settingsSectionAdvancedSummary => 'DNS、隱私、紀錄檔';

  @override
  String get settingsSectionAboutSummary => '更新、支援、版本';

  @override
  String get couldNotExportLogs => '無法匯出紀錄檔';

  @override
  String get logsShareSubject => 'Hutatsu 紀錄檔';

  @override
  String get signInSubtitle => '同步清單、紀錄與繼續觀看';

  @override
  String get signInSubtitleTv => '同步清單與繼續觀看';

  @override
  String get connections => '連線';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => 'Rich Presence — 顯示正在觀看';

  @override
  String get watchParty => '一起看';

  @override
  String get watchPartySubtitle => '建立或加入好友一起看房間';

  @override
  String get signInToWatchTogether => '登入後一起觀看';

  @override
  String get syncLibraryToCloud => '將收藏庫同步到雲端';

  @override
  String get syncLibraryToCloudSubtitle => '將紀錄與清單重新上傳到此帳號';

  @override
  String get signInFirst => '請先登入';

  @override
  String get reconnectToSyncLibrary => '請重新連線以同步收藏庫。';

  @override
  String get syncingLibraryToCloud => '正在將收藏庫同步到雲端…';

  @override
  String get backupAndRestore => '備份與還原';

  @override
  String get backupAndRestoreSubtitle => '儲存來源、清單與設定';

  @override
  String get providers => '擴充套件';

  @override
  String providersEnabledCount(int count) {
    return '已啟用 $count 個';
  }

  @override
  String get activeSource => '使用中的來源';

  @override
  String get sourceHealth => '來源狀態';

  @override
  String get sourceHealthSubtitle => '測試哪些來源可用';

  @override
  String get sourceUpdates => '來源更新';

  @override
  String get sourceUpdatesSubtitle => '已安裝來源有更新時通知';

  @override
  String get autoUpdateExtensions => '自動更新擴充功能';

  @override
  String get autoUpdateExtensionsSubtitle => '啟動時自動更新已安裝來源';

  @override
  String get playback => '播放';

  @override
  String get playbackSubtitle => '畫質、自動播放、速度';

  @override
  String get reader => '閱讀器';

  @override
  String get readerSubtitle => '漫畫與小說閱讀預設';

  @override
  String get history => '紀錄';

  @override
  String get historySubtitle => '看過的作品';

  @override
  String get downloads => '下載';

  @override
  String get downloadsSubtitle => '管理已下載的集數';

  @override
  String get downloadsSubtitleTv => '離線觀看';

  @override
  String get storage => '儲存空間';

  @override
  String get storageSubtitle => '管理 App 使用空間';

  @override
  String get torrents => '種子';

  @override
  String get torrentsSubtitle => '串流與流量設定';

  @override
  String get appearance => '外觀';

  @override
  String get appearanceSubtitle => '強調色、海報徽章';

  @override
  String get searchLayout => '搜尋版面';

  @override
  String get searchLayoutSubtitle => '跨來源結果的顯示方式';

  @override
  String get searchLayoutBlurb => '跨來源結果的顯示方式。直向＝每個來源一個格狀；橫向＝每個來源一列可捲動。';

  @override
  String get searchLayoutVertical => '直向（格狀）';

  @override
  String get searchLayoutHorizontal => '橫向（列）';

  @override
  String get batchDownloadStyle => '批次下載樣式';

  @override
  String get batchDownloadStyleSubtitle => '多集下載面板的外觀';

  @override
  String get batchDownloadStyleBlurb => '下載整季時顯示的面板。下載內容完全相同，只有選擇介面不同。';

  @override
  String get batchDownloadClassic => '經典';

  @override
  String get batchDownloadClassicBlurb => '含每集縮圖網格的完整面板。';

  @override
  String get batchDownloadMinimal => '極簡主義';

  @override
  String get batchDownloadMinimalBlurb => '用數字滾輪選擇要下載的集數。';

  @override
  String get notifications => '通知';

  @override
  String get notificationsSubtitle => '已訂閱作品的新一集通知';

  @override
  String get dns => 'DNS';

  @override
  String get dnsSubtitle => '繞過 CS 來源的 ISP 封鎖';

  @override
  String get dnsBlurb => '用於 CloudStream 來源的加密 DNS，有助繞過 ISP 封鎖。關＝使用一般連線。';

  @override
  String get dnsOffTvSubtitle => '關 · 繞過 CS 來源的 ISP 封鎖';

  @override
  String get privacy => '隱私';

  @override
  String get privacySubtitle => 'NSFW 來源';

  @override
  String get shareLogs => '分享紀錄檔';

  @override
  String get shareLogsSubtitle => '傳送診斷紀錄檔以協助排除問題';

  @override
  String get about => '關於';

  @override
  String versionLabel(String version) {
    return 'v$version';
  }

  @override
  String get contributors => '貢獻者';

  @override
  String get website => '網站';

  @override
  String get communityChat => '社群聊天';

  @override
  String get joinTheServer => '加入伺服器';

  @override
  String get viewTheSourceCode => '查看原始碼';

  @override
  String get howItWorks => '使用方式';

  @override
  String get howItWorksSubtitle => '新手快速指南';

  @override
  String get checkForUpdates => '檢查更新';

  @override
  String get checkForUpdatesSubtitle => '從 GitHub 取得最新版本';

  @override
  String get checkingForUpdates => '正在檢查更新…';

  @override
  String get betaUpdates => '測試版更新';

  @override
  String get betaUpdatesSubtitle => '提前取得預先發布版本 — 可能不穩定';

  @override
  String get supportTheApp => '支持此 App';

  @override
  String get buyMeACoffee => '請我喝杯咖啡';

  @override
  String get leadDeveloper => '主要開發者';

  @override
  String get addCloudStreamRepository => '新增 CloudStream 儲庫';

  @override
  String get installCloudStreamSources => '安裝 CloudStream 來源';

  @override
  String get connectionsTvSubtitle => 'AniList、MyAnimeList、Simkl';

  @override
  String get profile => '個人檔案';

  @override
  String get profileLock => '個人檔案鎖';

  @override
  String get profileLockSubtitle => '開啟此個人檔案前要求輸入 PIN';

  @override
  String get changeProfile => '切換個人檔案？';

  @override
  String get chooseWhoIsWatching => '選擇觀看者。';

  @override
  String get home => '首頁';

  @override
  String get myList => '我的清單';

  @override
  String get forYou => '為你';

  @override
  String get browseTab => '瀏覽';

  @override
  String get schedule => '日程';

  @override
  String get scheduleExportIcs => '匯出行事曆 (.ics)';

  @override
  String get scheduleExportIcsBlocked => '兒童檔案、無痕模式或檔案載入完成前無法匯出行事曆。';

  @override
  String get scheduleExportIcsEmpty => '尚無即將到來的內容可匯出。';

  @override
  String get scheduleExportIcsFailed => '行事曆匯出失敗。';

  @override
  String get scheduleExportBlocked => '為保護此個人檔案的隱私，日曆匯出目前無法使用。';

  @override
  String get scheduleExportEmpty => '尚無可匯出的已追蹤集數。';

  @override
  String get pressBackAgainToExit => '再按一次返回鍵結束';

  @override
  String get pressBackAgainToExitTv => '再按一次返回結束';

  @override
  String get selectSource => '選擇來源';

  @override
  String get accentWallpaper => '桌布';

  @override
  String get accentCoral => '珊瑚';

  @override
  String get accentBlue => '藍色';

  @override
  String get accentViolet => '紫色';

  @override
  String get accentEmerald => '翠綠';

  @override
  String get accentAmber => '琥珀';

  @override
  String get accentRose => '玫瑰';

  @override
  String get accentCyan => '青色';

  @override
  String get accentCrimson => '深紅';

  @override
  String get shaderOff => '關';

  @override
  String get shaderOffDesc => '不增強';

  @override
  String get shaderSharpen => '銳化';

  @override
  String get shaderSharpenDesc => '還原細節 — 適合清晰來源';

  @override
  String get shaderDeblur => '去模糊';

  @override
  String get shaderDeblurDesc => '較柔和的還原 — 適合模糊來源';

  @override
  String get shaderDenoise => '降噪';

  @override
  String get shaderDenoiseDesc => '去除雜訊 — 適合壓縮來源';

  @override
  String get shaderTierHigh => '高階 GPU';

  @override
  String get shaderTierHighDesc => '較重的 VL 超分 + HQ 縮放 — 需要強勁 GPU';

  @override
  String get shaderTierMid => '中階 GPU';

  @override
  String get shaderTierMidDesc => '輕量超分 + 去色帶 — 多數手機可順暢執行';

  @override
  String get playerInfoResolution => '解析度';

  @override
  String get playerInfoSource => '來源';

  @override
  String get playerInfoQuality => '畫質';

  @override
  String get playerInfoVideoCodec => '視訊編碼';

  @override
  String get playerInfoAudioCodec => '音訊編碼';

  @override
  String get playerInfoFrameRate => '幀率';

  @override
  String get playerInfoVideoBitrate => '視訊位元率';

  @override
  String get playerInfoBuffer => '緩衝';

  @override
  String get playerInfoDroppedFrames => '掉幀';

  @override
  String get playerInfoDecoder => '解碼器';

  @override
  String get playerInfoSpeed => '速度';

  @override
  String get playerInfoAudioTrack => '音軌';

  @override
  String get playerInfoSubtitleTrack => '字幕軌';

  @override
  String get playerInfoAudioBoost => '音量增益';

  @override
  String get statusPlanToWatch => '打算觀看';

  @override
  String get statusWatching => '正在觀看';

  @override
  String get statusCompleted => '已看完';

  @override
  String get statusPaused => '已暫停';

  @override
  String get statusDropped => '已放棄';

  @override
  String get statusPlanning => '計畫中';

  @override
  String get statusReading => '正在閱讀';

  @override
  String get statusPlanToRead => '打算閱讀';

  @override
  String providerHavingAMoment(String name) {
    return '$name 需要緩一緩';
  }

  @override
  String get providerHavingAMomentBody => '現在沒有回應。稍等片刻，或在設定中切換中繼資料提供者。';

  @override
  String sourceNotAnswering(String name) {
    return '$name 沒有回應';
  }

  @override
  String get sourceNotAnsweringBody => '可能已當機或拒絕請求。請重試，或在頂部切換其他來源。';

  @override
  String providerNeedsBreather(String name) {
    return '$name 需要喘口氣';
  }

  @override
  String providerNeedsBreatherBody(int seconds) {
    return '我們請求得有點頻繁。請在 $seconds 秒後重試。';
  }

  @override
  String get showingWhatWeHave => '可能已當機，或被你的網路攔截。這是我們已經拿到的內容。';

  @override
  String get titleLanguage => '標題語言';

  @override
  String get titleLanguageSubtitle => 'AniList 標題的顯示方式';

  @override
  String get titleLanguageNative => '原文';

  @override
  String get homeRowsLayout => '正在編輯';

  @override
  String get homeRows => '自訂首頁';

  @override
  String get homeRowsSubtitle => '選擇首頁上顯示的內容';

  @override
  String get homeRowsFromYourLists => '來自你的清單';

  @override
  String get homeRowsDiscover => '探索';

  @override
  String get homeRowsHelp => '拖曳可重新排序。關閉開關即可隱藏該列。';

  @override
  String homeRowTrackerContinue(String tracker) {
    return '在 $tracker 上繼續';
  }

  @override
  String get trackerCaughtUp => '已追完';

  @override
  String get homeRowNewEpisodes => '新集數';

  @override
  String get modeStreaming => '串流媒體';

  @override
  String get modeManga => '漫畫';

  @override
  String get modeNovel => '小說';

  @override
  String get relativeToday => '今天';

  @override
  String get relativeYesterday => '昨天';

  @override
  String relativeDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 天前',
      one: '$count 天前',
    );
    return '$_temp0';
  }

  @override
  String relativeWeeksAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 週前',
      one: '$count 週前',
    );
    return '$_temp0';
  }

  @override
  String relativeMonthsAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個月前',
      one: '$count 個月前',
    );
    return '$_temp0';
  }

  @override
  String relativeYearsAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 年前',
      one: '$count 年前',
    );
    return '$_temp0';
  }

  @override
  String get bootErrorTitle => 'Hutatsu 未能完成啟動';

  @override
  String get bootErrorBody => '此裝置上儲存的資料導致無法開啟。內容沒有遺失 — 帳號與已同步到雲端的資料都安全。';

  @override
  String get resetAppData => '重設 App 資料';

  @override
  String get resetAppDataTitle => '要重設 App 資料嗎？';

  @override
  String get resetAppDataBody =>
      '這會清除 Hutatsu 在此裝置上儲存的資料，以便重新啟動。\n\n不會更動你的帳號與已同步到雲端的內容 — 重新登入後收藏庫就會回來。';

  @override
  String get resetAppDataDone => '請完全關閉 Hutatsu 後再開啟。';

  @override
  String get detailsCopied => '已複製詳細資料 — 傳給我們即可';

  @override
  String get copyDetails => '複製詳細資料';

  @override
  String get goodToHaveYouHere => '很高興你來了。';

  @override
  String get onboardingIntro => '動畫、漫畫和小說 — 都在一個 App 裡，照你的方式設定。';

  @override
  String get youChooseWhatsInside => '內容由你決定';

  @override
  String get addTheSourcesYouWant => '新增想用的來源 — 方法如下。';

  @override
  String get openProviders => '開啟擴充套件';

  @override
  String get pickStreamingMangaOrNovels => '選擇串流、漫畫或小說';

  @override
  String get pasteInARepositoryLink => '貼上儲庫連結';

  @override
  String get browseAndGrab => '瀏覽並挑選喜歡的';

  @override
  String get readyWhenYouAre => '準備好了就開始。';

  @override
  String get addSourcesNow => '現在新增來源';

  @override
  String get illDoItLater => '稍後再說';

  @override
  String get howToUseTheApp => '如何使用 App';

  @override
  String get aFewTapsToAnything => '點幾下就能開始。';

  @override
  String get findSomething => '找作品';

  @override
  String get watchIt => '觀看';

  @override
  String get ifItWontLoad => '無法載入時';

  @override
  String get saveForOffline => '儲存以便離線觀看';

  @override
  String get commonQuestions => '常見問題';

  @override
  String get noCommunityContributorsYet => '還沒有社群貢獻者。';

  @override
  String get paged => '分頁';

  @override
  String get vertical => '垂直的';

  @override
  String get tapZonesReset => '已重設點按區域';

  @override
  String get noUPIAppFoundUPIIDCopiedPasteItInYourUPIApp =>
      '找不到 UPI App — 已複製 UPI ID，請貼到你的 UPI App';

  @override
  String get donateWithPayPal => '透過 PayPal 捐款';

  @override
  String get payViaUPI => '透過 UPI 付款';

  @override
  String get copyUPIID => '複製 UPI ID';

  @override
  String get readingMode => '閱讀模式';

  @override
  String get fit => '符合畫面';

  @override
  String get background => '背景';

  @override
  String get colourFilter => '顏色濾鏡';

  @override
  String get orientationLock => '鎖定方向';

  @override
  String get doublePageLandscape => '雙頁（橫向）';

  @override
  String get pairFacingPagesInALandscapeSpread => '橫向時將左右頁配對成跨頁';

  @override
  String get cropBorders => '裁切邊距';

  @override
  String get trimNearUniformEdgeMarginsFromAPage => '裁掉頁面邊緣接近均勻的空白';

  @override
  String get preloadPages => '預先載入頁面';

  @override
  String get keepScreenOn => '保持螢幕常亮';

  @override
  String get tapZones => '點按區域';

  @override
  String get whatTappingEachPartOfThePageDoes => '點選頁面各區域時的作用';

  @override
  String get font => '字型';

  @override
  String get addFont => '新增字型';

  @override
  String get couldntAddFont => '無法新增該字型';

  @override
  String get theme => '主題';

  @override
  String get fontSize => '字級';

  @override
  String get lineHeight => '行高';

  @override
  String get margin => '邊界';

  @override
  String get justifyText => '左右對齊';

  @override
  String get textDirection => '文字方向';

  @override
  String get paragraphSpacing => '段落間距';

  @override
  String get paginated => '分頁';

  @override
  String get bookStylePagesInsteadOfAContinuousScroll => '像翻書一樣分頁，而不是連續捲動';

  @override
  String get enableNSFWSources => '要啟用 NSFW 來源嗎？';

  @override
  String get showNSFWAniyomiSources => '要顯示 NSFW 的 Aniyomi 來源嗎？';

  @override
  String get incognitoMode => '無痕模式';

  @override
  String get pauseHistoryTrackingDiscordPresence => '暫停紀錄、追蹤與 Discord 狀態';

  @override
  String get enableNSFWSources2 => '啟用 NSFW 來源';

  @override
  String get showSourcesMarked18 => '顯示標示 18+ 的來源';

  @override
  String get showNSFWSources => '顯示 NSFW 來源';

  @override
  String get adultAniyomiExtensions => '成人向 Aniyomi 擴充功能';

  @override
  String get opensubtitlesAPIKey => 'OpenSubtitles API 金鑰';

  @override
  String get pasteYourKey => '貼上金鑰';

  @override
  String get createAFreeKeyAtOpensubtitlesComConsumers =>
      '在 opensubtitles.com → Consumers 免費建立金鑰。';

  @override
  String get shaderDownloadFailedCheckNetwork => '著色器下載失敗 — 請檢查網路';

  @override
  String get anime4kEnhancement => 'Anime4K 增強';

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
  String get anime4kGPUTier => 'Anime4K GPU 等級';

  @override
  String get cacheCleared => '已清除快取';

  @override
  String get videoBufferSize => '視訊緩衝大小';

  @override
  String get videoBufferLength => '視訊緩衝時長';

  @override
  String get playerInfoOverlay => '播放器資訊浮層';

  @override
  String get defaultQuality => '預設畫質';

  @override
  String get videoDecoder => '視訊解碼器';

  @override
  String get videoRenderer => '視訊渲染器';

  @override
  String get defaultAudio => '預設音訊';

  @override
  String get defaultSpeed => '預設速度';

  @override
  String get doubleTapSkip => '點兩下跳轉';

  @override
  String get closeConfirmation => '關閉確認';

  @override
  String get megaskipDuration => 'MegaSkip 時長';

  @override
  String get defaultPlayer => '預設播放器';

  @override
  String get defaultAudioAnimeSubDub => '預設音訊（動畫字幕／配音）';

  @override
  String get builtIn => '內建';

  @override
  String get playerControls => '播放器控制項';

  @override
  String get reorderOrHideTheButtonsOnThePlayerBar => '重新排序或隱藏播放列按鈕';

  @override
  String get resumePlayback => '繼續播放';

  @override
  String get continueFromWhereYouLeftOff => '從上次停下的地方繼續';

  @override
  String get askBeforeJumping => '跳轉前詢問';

  @override
  String get autoAddToMyList => '自動加入我的清單';

  @override
  String get addATitleToMyListWhenYouStartWatchingIt => '開始觀看時將作品加入我的清單';

  @override
  String get autoTrack => '自動追蹤';

  @override
  String get confirm => '確認';

  @override
  String get autoplayNextEpisode => '自動播放下一集';

  @override
  String get autoSkipFillerEpisodes => '自動跳過過場集';

  @override
  String get autoplayTrailer => '自動播放預告';

  @override
  String get playATitleSTrailerOnItsDetailPage => '在詳細頁播放作品預告';

  @override
  String get playTrailersInHD => '以 HD 播放預告';

  @override
  String get skipIntroButton => '跳過片頭按鈕';

  @override
  String get showSkipOpeningEndingOnAnimeWhenDetected => '偵測到時顯示跳過片頭／片尾';

  @override
  String get autoSkipOpening => '自動跳過 OP';

  @override
  String get jumpPastTheOPOnItsOwnNoTap => '自動跳過 OP，無需點按';

  @override
  String get autoSkipRecap => '自動跳過前情提要';

  @override
  String get jumpPastThePreviouslyOnRecapNoTap => '自動跳過「上次回顧」，無需點按';

  @override
  String get autoSkipEnding => '自動跳過 ED';

  @override
  String get jumpPastTheEDOnItsOwnNoTap => '自動跳過 ED，無需點按';

  @override
  String get megaskipButton => 'MegaSkip 按鈕';

  @override
  String get aJumpForwardButtonInThePlayerAnyVideo => '播放器中的快轉按鈕（任何影片）';

  @override
  String get seekButton => '顯示影片快轉快退按鈕';

  @override
  String get seekButtonDescription => '在播放器中顯示快轉與快退按鈕';

  @override
  String get seekButtonDuration => '快轉時長';

  @override
  String get selectSeekButtonDurationDescription => '選擇快轉按鈕的跳轉時長';

  @override
  String get nativeTVPlayer => '系統電視播放器';

  @override
  String get softwareAudioDolbyDTS => '軟體音訊（Dolby/DTS）';

  @override
  String get seekPreviewOnline => '進度預覽（線上）';

  @override
  String get thumbnailsWhileScrubbingStreamsCostsExtraData =>
      '拖曳進度時顯示縮圖 — 會多用流量';

  @override
  String get autoPictureInPicture => '自動子母畫面';

  @override
  String get shrinkToAFloatingWindowWhenYouLeaveTheApp => '離開 App 時縮小為浮動視窗';

  @override
  String get showQualityLabel => '顯示畫質標籤';

  @override
  String get plainQualityTextEG1080pOnTheTopBarRight => '頂端列右側顯示畫質文字（如 1080p）';

  @override
  String get gestureControls => '手勢控制';

  @override
  String get swipeLeftForBrightnessRightForVolume => '左側滑動調亮度，右側調音量';

  @override
  String get swipeToSeek => '滑動快轉／倒轉';

  @override
  String get dragLeftOrRightAcrossTheVideoToScrub => '在畫面上左右拖曳以調整進度';

  @override
  String get holdFor2Speed => '長按 2× 倍速';

  @override
  String get longPressTheVideoToPlayAt2WhileHeld => '長按畫面時以 2× 播放';

  @override
  String get clearImageVideoCache => '清除圖片與影片快取';

  @override
  String get styledSubtitlesLibass => '樣式字幕（libass）';

  @override
  String get subtitleStyle => '字幕樣式';

  @override
  String get requiredForOnlineSubtitleSearch => '線上搜尋字幕時需要';

  @override
  String get subtitleLanguage => '字幕語言';

  @override
  String get autoDownloadSubtitles => '自動下載字幕';

  @override
  String get whenTheSourceHasNoSubtitleInYourLanguage => '來源沒有你使用語言的字幕時';

  @override
  String get autoTranslateSubtitles => '自動翻譯字幕';

  @override
  String get translateToYourLanguageOnPlayWhenTheSourceHasNone =>
      '來源沒有字幕時，播放時翻譯成你的語言';

  @override
  String get translateSubtitlesTo => '將字幕翻譯為';

  @override
  String get pickALanguage => '選擇語言';

  @override
  String get customColour => '自訂顏色';

  @override
  String get materialYou => '材料你';

  @override
  String get coloursFromYourWallpaper => '取自桌布的顏色';

  @override
  String get pureBlackBackground => '純黑背景';

  @override
  String get trueBlackForOLED => 'OLED 真黑';

  @override
  String get posterBadges => '海報徽章';

  @override
  String get qualityAndSubDubBadges => '畫質與字幕／配音徽章';

  @override
  String get animateLists => '清單動畫';

  @override
  String get cardsFadeInAsYouScroll => '捲動時卡片淡入';

  @override
  String get animationStyle => '動畫風格';

  @override
  String get turnOffMaterialYouToPickAColourYourself =>
      '關閉 Material You 後可自選顏色';

  @override
  String get removableDrive => '可移除磁碟';

  @override
  String get chooseFolder => '選擇資料夾…';

  @override
  String get resetToDefault => '恢復預設';

  @override
  String get connected => '已連線';

  @override
  String get imageCacheCleared => '已清除圖片快取';

  @override
  String get providerCacheCleared => '已清除擴充套件快取';

  @override
  String get clearImageCache => '清除圖片快取';

  @override
  String get clearProviderCache => '清除擴充套件快取';

  @override
  String get showTitleE2 => '顯示標題 · E2';

  @override
  String get pinned => '已釘選';

  @override
  String get exoplayerSpikeDev => 'ExoPlayer 試驗（開發）';

  @override
  String get sp0TestSurfaceViewPlaybackSmoothness =>
      'SP0 — 測試 SurfaceView 播放順暢度';

  @override
  String get pasteDiscordToken => '貼上 Discord 權杖';

  @override
  String get yourDiscordUserToken => '你的 Discord 使用者權杖';

  @override
  String get pasteToken => '貼上權杖';

  @override
  String get useMobileDataForTorrents => '使用行動數據下載種子';

  @override
  String get discordConnected => '已連線 Discord';

  @override
  String get disconnectDiscord => '要中斷 Discord 連線嗎？';

  @override
  String get notConfigured => '尚未設定';

  @override
  String get aDiscordApplicationIDMustBeSetInTheBuildFirst =>
      '必須先在建置中設定 Discord Application ID。';

  @override
  String get richPresence => '豐富的存在感';

  @override
  String get showWhatYouReWatchingOnYourProfile => '在個人檔案顯示正在觀看的內容';

  @override
  String get signInToLinkYourAccount => '登入以連結帳號';

  @override
  String get autoSync => '自動同步';

  @override
  String
  get disconnectingHereOnlySignsThisTrackerOutOnTheTVYourPhoneStaysConnected =>
      '此處中斷只會登出電視上的追蹤帳號 — 手機仍保持連線。';

  @override
  String get continueWatching => '繼續觀看';

  @override
  String get continueReading => '繼續閱讀';

  @override
  String get seeAll => '查看全部';

  @override
  String get libraryLabel => '收藏庫';

  @override
  String get sortBy => '排序';

  @override
  String get newCategory => '新分類';

  @override
  String get personaGym => 'Persona、健身房、…';

  @override
  String get deleteCategory => '刪除分類';

  @override
  String get yourTitlesStayOnlyTheLabelGoes => '作品會保留 — 只去掉分類名稱';

  @override
  String get renameCategory => '重新命名分類';

  @override
  String get manageTrackers => '管理追蹤';

  @override
  String get trackers => '追蹤器';

  @override
  String get showLabel => '作品';

  @override
  String get couldnTLoadPullToRefresh => '無法載入 — 下拉重新整理';

  @override
  String get noTitlesInThisList => '此清單中沒有作品';

  @override
  String get signInToBuildYourList => '登入以建立清單';

  @override
  String get titlesYouAddAppearHere => '你新增的作品會出現在這裡';

  @override
  String get couldnTLoadTryAgainFromSettings => '無法載入 — 請到設定中重試';

  @override
  String get search2 => '搜尋…';

  @override
  String get voiceSearch => '語音搜尋';

  @override
  String get allSources => '全部來源';

  @override
  String get currentSource => '目前來源';

  @override
  String get searchFailedTryAgain => '搜尋失敗 — 請重試';

  @override
  String get searchForSomethingToWatch => '搜尋想看的內容';

  @override
  String get recentSearches => '最近搜尋';

  @override
  String get clearSearchHistory => '清除搜尋紀錄';

  @override
  String get checkTheSpellingOrTryADifferentTitle => '請檢查拼字，或換個標題試試。';

  @override
  String get browseSources => '瀏覽來源';

  @override
  String get thisSourceHasNoFilters => '此來源沒有篩選';

  @override
  String get searchIn => '搜尋範圍';

  @override
  String get filters => '篩選';

  @override
  String get sourceFilters => '來源篩選';

  @override
  String get clearFilters => '清除篩選';

  @override
  String get topPicks => '精選';

  @override
  String get anime => '日本卡通';

  @override
  String get moviesSeries => '電影與影集';

  @override
  String get noSourcesInstalled => '尚未安裝來源';

  @override
  String get fromYourResults => '· 來自搜尋結果';

  @override
  String get any => '不限';

  @override
  String get someSourcesDonTProvideGenres => '部分來源不提供類型';

  @override
  String get searchInSources => '在來源中搜尋';

  @override
  String get turnAllOff => '全部關閉';

  @override
  String get extensionsUpdated => '擴充功能已更新';

  @override
  String get incognito => '隱身';

  @override
  String get reconnectToSync => '重新連線以同步';

  @override
  String get yourSessionExpiredTapToSignInAndSyncYourLibrary =>
      '登入已過期 — 點一下以登入並同步收藏庫。';

  @override
  String get solveCloudflare => '通過 Cloudflare 驗證';

  @override
  String get switchSource => '切換來源';

  @override
  String get moviesTV => '電影與電視';

  @override
  String get couldnTLoadComingSoonPullToRefresh => '無法載入即將上線 — 請下拉重新整理。';

  @override
  String get streamURL => '串流網址';

  @override
  String get exoplayerSurfaceViewSpikeSP0 => 'ExoPlayer SurfaceView 試驗（SP0）';

  @override
  String get episodes => '集數';

  @override
  String get season => '季';

  @override
  String get jumpToEpisode => '跳到集數…';

  @override
  String get preferredLanguage => '偏好語言…';

  @override
  String get searchOnline => '線上搜尋…';

  @override
  String get onlineSubtitles => '線上字幕';

  @override
  String get audioSubs => '音訊與字幕';

  @override
  String get nextEpisode => '下一集';

  @override
  String get colour => '顏色';

  @override
  String get snapshot => '截圖';

  @override
  String get sleepTimer => '睡眠計時';

  @override
  String get pictureInPicture => '子母畫面';

  @override
  String get cast => '投射';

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
  String get playbackStats => '播放統計';

  @override
  String get sleepTimerOn => '睡眠計時已開';

  @override
  String get lockControls => '鎖定控制';

  @override
  String get chat => '聊天';

  @override
  String get previousEpisode => '上一集';

  @override
  String get nextEpisode2 => '下一集';

  @override
  String get translated => '已翻譯';

  @override
  String get thisSourceCanTBeCastTryAnotherSource => '此來源無法投射 — 請換一個來源。';

  @override
  String get rewind10Seconds => '倒轉 10 秒';

  @override
  String get forward10Seconds => '快轉 10 秒';

  @override
  String get stopCasting => '停止投射';

  @override
  String get usingTheBuiltInPlayerForThisSource => '此來源將使用內建播放器。';

  @override
  String get closeVideo => '要關閉影片嗎？';

  @override
  String get areYouSureYouWantToCloseTheVideo => '確定要關閉影片嗎？';

  @override
  String get downloadInSettings => '在設定中下載';

  @override
  String get getTheAnime4KShaders06MBThenTurnItOn =>
      '取得 Anime4K 著色器（約 0.6 MB），然後再開啟';

  @override
  String get gpuTIER => 'GPU 層級';

  @override
  String get endOfEpisode => '本集結束';

  @override
  String get closeAppWhenTimerEnds => '計時結束時關閉 App';

  @override
  String get exitTheAppToSaveBattery => '離開 App 以節省電量';

  @override
  String get playNow => '立即播放';

  @override
  String get skipRecap => '跳過前情';

  @override
  String get unlockControls => '解鎖控制';

  @override
  String get tapToUnlock => '點一下解鎖';

  @override
  String get subtitleDelay => '字幕延遲';

  @override
  String get audioDelay => '音訊延遲';

  @override
  String get audioNormalization => '音訊響度均衡';

  @override
  String get searchSubtitlesOnline => '線上搜尋字幕';

  @override
  String get loadFromFile => '從檔案載入…';

  @override
  String get translateSubtitles => '翻譯字幕…';

  @override
  String get language => '語言：';

  @override
  String get movieOrShowTitle => '電影或影集標題';

  @override
  String get theQuickBrownFox => '敏捷的棕色狐狸';

  @override
  String get seekBar => '進度列';

  @override
  String get autoScrollSettings => '自動捲動設定';

  @override
  String get autoScroll => '自動捲動';

  @override
  String get touchThePageToPauseItPicksUpAgainWhenYouLetGo =>
      '按住頁面可暫停 — 放開後繼續捲動。';

  @override
  String get floatingButton => '浮動按鈕';

  @override
  String get nextChapter => '下一章';

  @override
  String get orKeepPulling => '或繼續下拉';

  @override
  String get thatSTheLastChapter => '這是最後一章。';

  @override
  String get readerSettings => '閱讀器設定';

  @override
  String get noOtherChaptersLoadedYet => '尚未載入其他章節';

  @override
  String get chapters => '章節';

  @override
  String get direction => '方向';

  @override
  String get autoWebtoonMode => '自動條漫模式';

  @override
  String get pullToChangeChapter => '下拉切換章節';

  @override
  String get volumeKeysTurnPages => '音量鍵翻頁';

  @override
  String get invertVolumeKeys => '反轉音量鍵';

  @override
  String get brightness => '亮度';

  @override
  String get previousChapter => '上一章';

  @override
  String get thisTitle => '這部作品';

  @override
  String get nextChapter2 => '下一章 →';

  @override
  String get textSize => '文字大小';

  @override
  String get appliesStraightAway => '立即生效';

  @override
  String get left => '靠左';

  @override
  String get justify => '左右對齊';

  @override
  String get ltr => '長期';

  @override
  String get rtl => '右向左';

  @override
  String get letterSpacing => '字距';

  @override
  String get wordSpacing => '詞距';

  @override
  String get alignment => '對齊';

  @override
  String get a => '一個';

  @override
  String get searchEpisodes => '搜尋集數';

  @override
  String get titleOrEpisodeNumber => '標題或集數';

  @override
  String get failedToLoadThisTitle => '無法載入這部作品';

  @override
  String get offlineTitle => '你已離線';

  @override
  String get changeStatus => '變更狀態';

  @override
  String get tracking => '追蹤';

  @override
  String get noEpisodesAvailableFromThisSource => '此來源沒有可用集數';

  @override
  String get noEpisodesMatchYourSearch => '沒有符合搜尋的集數';

  @override
  String get everyChapterIsAlreadyDownloaded => '所有章節均已下載';

  @override
  String get downloadChapters => '下載章節';

  @override
  String get thisWillTakeAWhileAndUseALotOfStorage => '這需要較長時間並佔用大量儲存空間';

  @override
  String get findEpisode => '尋找集數';

  @override
  String get refreshChapters => '重新整理章節';

  @override
  String get refreshEpisodes => '刷新劇集';

  @override
  String get reverseList => '反向排列清單';

  @override
  String get seasons => '季';

  @override
  String get goToEpisode => '前往該集';

  @override
  String get episodeNumber => '集數';

  @override
  String get cancelDownload => '取消下載';

  @override
  String get downloaded => '已下載';

  @override
  String get downloadChapter => '下載章節';

  @override
  String get deleteDownload => '刪除下載';

  @override
  String get resumeDownload => '繼續下載';

  @override
  String get status => '地位';

  @override
  String get year => '年份';

  @override
  String get studio => '工作室';

  @override
  String get genres => '類型';

  @override
  String get synopsis => '概要';

  @override
  String get readMore => '閱讀更多';

  @override
  String get downloadChooseServer => '下載 · 選擇伺服器';

  @override
  String get noDownloadSourcesFound => '找不到下載來源';

  @override
  String get audio => '聲音的';

  @override
  String get noEpisodesMatch => '沒有相符的集數';

  @override
  String get selectEpisodes => '選擇集數';

  @override
  String get startFrom => '開始於';

  @override
  String get jumpToEpisode2 => '跳到集數';

  @override
  String get downloadEpisodes => '下載集數';

  @override
  String get noEpisodes => '沒有集數';

  @override
  String get dub2 => '配音';

  @override
  String get autoBestAvailable => '自動 · 最佳可用';

  @override
  String get linksReloaded => '已重新載入連結';

  @override
  String get noSourcesFoundForThisEpisode => '找不到此集的來源';

  @override
  String get starring => '主演';

  @override
  String get creators => '創作者';

  @override
  String get notify => '通知';

  @override
  String get stopAlerts => '停止通知';

  @override
  String get trackedEditStatusScoreProgress => '已追蹤 — 編輯狀態、評分與進度';

  @override
  String get openSourceSite => '開啟來源網站';

  @override
  String get welcomeBack => '歡迎回來';

  @override
  String get signInToSyncYourListAcrossDevices => '登入以在多台裝置間同步清單。';

  @override
  String get logIn => '登入';

  @override
  String get passwordMustBeAtLeast8Characters => '密碼至少需要 8 個字元';

  @override
  String get createAccount => '建立帳號';

  @override
  String get saveYourListAndContinueWatchingAnywhere => '儲存清單，隨時隨地繼續觀看。';

  @override
  String get notSignedIn => '尚未登入';

  @override
  String get noAccountConnected => '未連接任何帳戶';

  @override
  String get haveTheApp => '已有 App？';

  @override
  String get noApp => '沒有 App？';

  @override
  String get resetPassword => '重設密碼';

  @override
  String get youExampleCom => 'you@example.com';

  @override
  String get sendLink => '傳送連結';

  @override
  String get email => '電子郵件';

  @override
  String get password => '密碼';

  @override
  String get forgotPassword => '忘記密碼？';

  @override
  String get name => '姓名';

  @override
  String get password8Characters => '密碼（8 個字元以上）';

  @override
  String get editName => '編輯名稱';

  @override
  String get yourName => '你的名稱';

  @override
  String get couldnTUpdateYourName => '無法更新名稱';

  @override
  String get pairATV => '配對電視';

  @override
  String get addPhoto => '新增照片';

  @override
  String get backUpBeforeLoggingOut => '登出前要備份嗎？';

  @override
  String get logOutAnyway => '仍要登出';

  @override
  String get reconnect => '重新連線';

  @override
  String get signInWithYourPhone => '用手機登入';

  @override
  String get signingIn => '正在登入…';

  @override
  String get getANewCode => '取得新代碼';

  @override
  String get sendTrackers => '傳送追蹤帳號';

  @override
  String get chooseTrackersToSend => '選擇要傳送的追蹤';

  @override
  String get sendToTV => '傳送到電視';

  @override
  String get signInToYourAccountFirstNthenPairYourTV => '請先登入帳號，\\n然後再配對電視。';

  @override
  String get enterTheCodeFromYourTV => '輸入電視上的代碼';

  @override
  String get abcd2345 => 'ABCD 2345';

  @override
  String get thisTVWillSignIntoYourAccountYouCanSignItOutLater =>
      '這台電視將登入你的帳號。之後可以再登出。';

  @override
  String get alsoSendYourTrackersAniListMyAnimeListSimkl =>
      '同時傳送追蹤帳號（AniList、MyAnimeList、Simkl）';

  @override
  String get yourTVIsSignedIn => '電視已登入';

  @override
  String get itShouldSwitchToYourAccountInAMoment => '稍後就會切換到你的帳號。';

  @override
  String get backedUpToCloud => '已備份到雲端';

  @override
  String get couldnTSaveTheBackupFileStoragePermissionMayBeNeeded =>
      '無法儲存備份檔 — 可能需要儲存權限。';

  @override
  String get noCloudBackupFound => '找不到雲端備份';

  @override
  String get thatFileIsnTAValidBackup => '該檔案不是有效的備份。';

  @override
  String get pickABackup => '選擇備份';

  @override
  String get couldnTReadThatBackupFile => '無法讀取該備份檔。';

  @override
  String get restoreComplete => '還原完成';

  @override
  String get saveToAFile => '儲存成檔案';

  @override
  String get saveABackupFileToYourDownloadsFolder => '將備份檔儲存到下載資料夾';

  @override
  String get backUpToCloud => '備份到雲端';

  @override
  String get saveACopyToYourAccountNeedsSignIn => '儲存副本到帳號 · 需要登入';

  @override
  String get restoreFromAFile => '從檔案還原';

  @override
  String get pickABackupFileYouSavedEarlier => '選擇先前儲存的備份檔';

  @override
  String get restoreFromCloud => '從雲端還原';

  @override
  String get bringBackYourLatestCloudBackup => '還原最新的雲端備份';

  @override
  String get episodesYouDownloadAppearHere => '下載的集數會出現在這裡';

  @override
  String get deleteAllEpisodes => '刪除全部集數';

  @override
  String get deleteAllDownloads => '要刪除全部下載嗎？';

  @override
  String get deleteAll => '全部刪除';

  @override
  String get changeDownloadFolder => '變更下載資料夾';

  @override
  String get savingTo => '儲存至';

  @override
  String get needsAFileManagerAppOnTheTV => '電視上需要檔案管理 App';

  @override
  String get downloadLocation => '下載位置';

  @override
  String get novelChaptersYouDownloadAppearHere => '下載的小說章節會出現在這裡';

  @override
  String get stopDownloading => '要停止下載嗎？';

  @override
  String get keepGoing => '繼續';

  @override
  String get stopAll => '全部停止';

  @override
  String get searchDownloads => '搜尋下載';

  @override
  String get deleteAllChapters => '刪除全部章節';

  @override
  String get deleteAllChapters2 => '要刪除全部章節嗎？';

  @override
  String get chapter => '章節';

  @override
  String get downloadSettings => '下載設定';

  @override
  String get parallelDownloads => '平行下載';

  @override
  String get connectionsPerDownload => '每個下載的連線數';

  @override
  String get novels => '小說';

  @override
  String get noDownloadsMatchYourSearch => '沒有符合搜尋的下載';

  @override
  String get collapseAll => '全部收合';

  @override
  String get requestedControl => '已請求控制';

  @override
  String get noParticipantsYet => '還沒有參與者';

  @override
  String get guest => '訪客';

  @override
  String get wantsControl => '想要控制';

  @override
  String get giveControl => '交出控制';

  @override
  String get hostControlsPlayback => '房主控制播放';

  @override
  String get requestControl => '請求控制';

  @override
  String get inviteCopied => '已複製邀請';

  @override
  String get roomChat => '房間聊天';

  @override
  String get noMessagesYet => '還沒有訊息';

  @override
  String get message => '訊息…';

  @override
  String get invite => '邀請';

  @override
  String get watchTogether => '一起看';

  @override
  String get createARoom => '建立房間';

  @override
  String get joinWithACode => '用代碼加入';

  @override
  String get roomNotFound => '找不到房間';

  @override
  String get enterRoomCode => '輸入房間代碼';

  @override
  String get eGABC234 => '例如 ABC234';

  @override
  String get hostIsChoosing => '房主正在選擇…';

  @override
  String get youLlStartWatchingAutomaticallyWhenTheHostPlaysSomething =>
      '房主開始播放後，你會自動一起看。';

  @override
  String get participants => '參加者';

  @override
  String get signInToUseWatchParty => '登入以使用一起看';

  @override
  String get youReAlreadyInAParty => '你已在一個房間中';

  @override
  String get watchTogether2 => '一起看';

  @override
  String get createAPartyAndInviteFriendsOrJoinAnExistingOneWithACode =>
      '建立房間並邀請好友，或用代碼加入現有房間。';

  @override
  String get aniyomiIsnTAvailableOnThisDevice => '此裝置不支援 Aniyomi。';

  @override
  String get installed => '已安裝';

  @override
  String get repositories => '儲庫';

  @override
  String get languages => '語言';

  @override
  String get addAniyomiRepo => '新增 Aniyomi 儲庫';

  @override
  String get noAniyomiSourcesInstalled => '尚未安裝 Aniyomi 來源。';

  @override
  String get removeRepo => '要移除儲庫嗎？';

  @override
  String get noAniyomiReposAddedYetNPressAddAniyomiRepoToAddOne =>
      '尚未新增 Aniyomi 儲庫。\\n請按「新增 Aniyomi 儲庫」來新增。';

  @override
  String get addRepository => '新增儲庫';

  @override
  String get searchNovelSources => '搜尋小說來源';

  @override
  String get noSourcesInstalledYet => '尚未安裝來源。';

  @override
  String get addNovelRepo => '新增小說儲庫';

  @override
  String get removeRepository => '移除儲庫';

  @override
  String get noSourcesInThisRepo => '此儲庫中沒有來源。';

  @override
  String get addRepo => '新增儲庫';

  @override
  String get noProvidersInstalled => '尚未安裝擴充套件。';

  @override
  String get noSourcesInThisRepoYet => '此儲庫中還沒有來源。';

  @override
  String get leaveBlankToUseTheRepoSOwnName => '留空則使用儲庫自帶名稱';

  @override
  String get addCloudStreamRepo => '新增 CloudStream 儲庫';

  @override
  String get noCloudStreamSourcesInstalled => '尚未安裝 CloudStream 來源。';

  @override
  String get cloudstream => '雲端';

  @override
  String get sourceSettings => '來源設定';

  @override
  String get otherSettings => '其他設定';

  @override
  String get otherSettingsSubtitle => '此來源有一些設定暫時無法在此顯示';

  @override
  String get sourceDomain => '來源網域';

  @override
  String get sourceDomainHint => '留空則使用來源自帶的網域。';

  @override
  String resetSourceDataConfirm(String name) {
    return '重設$name的已儲存資料?這會清除它儲存的設定、登入狀態和 Cookie。你的清單、記錄和下載不受影響。';
  }

  @override
  String get removeRepository2 => '要移除儲庫嗎？';

  @override
  String get removeThisRepositoryAndItsSources => '要移除此儲庫及其來源嗎？';

  @override
  String get removed => '已移除';

  @override
  String get alreadyUpToDate => '已是最新';

  @override
  String get removeRepo2 => '移除儲庫';

  @override
  String get noInstallableSourcesFoundInThisRepo => '此儲庫中沒有可安裝的來源。';

  @override
  String get thisRemovesTheSourceFromYourInstalledList => '這會從來源安裝清單中移除此來源。';

  @override
  String get addCSRepo => '新增 CS 儲庫';

  @override
  String get cloudstreamIsnTAvailableOnThisDevice => '此裝置不支援 CloudStream。';

  @override
  String get checkUpdates => '檢查更新';

  @override
  String get pasteACloudStreamRepositoryURL => '貼上 CloudStream 儲庫網址。';

  @override
  String get reTest => '重新測試';

  @override
  String get noEnabledSourcesToTest => '沒有已啟用來測試的來源。';

  @override
  String get notSearched => '未搜尋';

  @override
  String get thisSourceHasNoSettings => '此來源沒有設定';

  @override
  String get resetToDefaults => '恢復預設';

  @override
  String get providerSettings => '擴充套件設定';

  @override
  String get openThisSourceSOwnSettingsEGServerLanguage =>
      '開啟此來源自己的設定（如伺服器、語言）';

  @override
  String get theProviderWillBeRemovedFromYourInstalledSources =>
      '此擴充套件將從已安裝來源中移除。';

  @override
  String get addMihonRepo => '新增 Mihon 儲庫';

  @override
  String get addTsundokuRepo => '新增 Tsundoku 儲庫';

  @override
  String get addIReaderRepo => '新增 IReader 儲庫';

  @override
  String get noTsundokuReposAddedYetNTapAddTsundokuRepoToAddOne =>
      '尚未新增 Tsundoku 儲庫。\\n點按「新增 Tsundoku 儲庫」來新增。';

  @override
  String get noIReaderReposAddedYetNTapAddIReaderRepoToAddOne =>
      '尚未新增 IReader 儲庫。\\n點按「新增 IReader 儲庫」來新增。';

  @override
  String get noMihonReposAddedYetNTapAddMihonRepoToAddOne =>
      '尚未新增 Mihon 儲庫。\\n點一下「新增 Mihon 儲庫」來新增。';

  @override
  String get n1Update => '1 個更新';

  @override
  String get noExtensionsFoundInThisRepo => '此儲庫中沒有擴充功能。';

  @override
  String get thisRemovesTheExtensionFromYourInstalledSources =>
      '這會從已安裝來源中移除此擴充功能。';

  @override
  String get noMihonSourcesInstalled => '尚未安裝 Mihon 來源。';

  @override
  String get noTsundokuSourcesInstalled => '尚未安裝 Tsundoku 來源。';

  @override
  String get noIReaderSourcesInstalled => '尚未安裝 IReader 來源。';

  @override
  String get noAniyomiReposAddedYetNTapAddAniyomiRepoToAddOne =>
      '尚未新增 Aniyomi 儲庫。\\n點一下「新增 Aniyomi 儲庫」來新增。';

  @override
  String get clearAll => '全部清除';

  @override
  String get nothingWatchedYet => '還沒有觀看紀錄';

  @override
  String get nothingReadYet => '還沒有閱讀紀錄';

  @override
  String get checkingForNewEpisodes => '正在檢查新一集…';

  @override
  String get checkNow => '立即檢查';

  @override
  String get turnOff => '關閉';

  @override
  String get joinBetaUpdates => '要加入測試版更新嗎？';

  @override
  String get joinBeta => '加入測試版';

  @override
  String get whatSNew => '新功能';

  @override
  String get categories => '分類';

  @override
  String get moviesSeries2 => '電影／影集';

  @override
  String get longPressASourceToPinItToTheTop => '長按來源可將其釘到頂端';

  @override
  String get searchSources => '搜尋來源';

  @override
  String get justLook => '先看看';

  @override
  String get moveProgressHere => '將進度移到這裡';

  @override
  String get newAniListList => '新增 AniList 清單';

  @override
  String get rewatchingFavourites => '重看、收藏、…';

  @override
  String get anilistCustomLists => 'AniList 自訂清單';

  @override
  String get savedToYourAniListAccount => '已儲存到你的 AniList 帳號';

  @override
  String get newList => '新增清單';

  @override
  String get createsItOnAniList => '會在 AniList 上建立';

  @override
  String get yourTrackersDisagree => '各追蹤紀錄不一致';

  @override
  String get applyingSetsThemAllToTheNumberBelow => '套用後會把它們全部設為下面的數字。';

  @override
  String get wrongTitleChangeMatch => '標題不對？  變更配對';

  @override
  String get searchTheCorrectTitle => '搜尋正確的標題…';

  @override
  String get noMatchesFound => '找不到相符項目';

  @override
  String get removeFromMyList => '從我的清單移除';

  @override
  String get details => '細節';

  @override
  String get noDescriptionAvailable => '暫無簡介。';

  @override
  String get playWith => '用此播放…';

  @override
  String get playMirror => '播放鏡像';

  @override
  String get chooseTheSourceBeforeItStarts => '開始前選擇來源';

  @override
  String get reloadLinks => '重新載入連結';

  @override
  String get fetchFreshStreamsIfPlaybackKeepsFailing => '播放一直失敗時取得新的串流';

  @override
  String get alsoUpdatesYourConnectedTrackers => '同時更新已連結的追蹤';

  @override
  String get markThisAndAllAboveAsWatched => '將此項及上方全部標為已看';

  @override
  String get playThisEpisodeWith => '用此播放本集';

  @override
  String get builtInPlayer => '內建播放器';

  @override
  String get otherApps => '其他 App';

  @override
  String get seeAll2 => '查看全部';

  @override
  String get webView => 'WebView';

  @override
  String get openInBrowser => '在瀏覽器開啟';

  @override
  String get copyLink => '複製連結';

  @override
  String get removeTracking => '取消追蹤';

  @override
  String get noTrackersConnectedNConnectOneInSettingsConnections =>
      '尚未連結追蹤。\\n請到設定 → 連線 中連接。';

  @override
  String get syncAllAtOnce => '一次全部同步';

  @override
  String get addTracking => '新增追蹤';

  @override
  String get addToYourList => '加入清單';

  @override
  String get removeFromList => '從清單移除';

  @override
  String get customLists => '自訂清單';

  @override
  String get notInAny => '未加入任何';

  @override
  String get status2 => '地位';

  @override
  String get applyChanges => '套用變更';

  @override
  String get navigationBar => '導覽列';

  @override
  String get navigationBarSubtitle => '顯示哪些分頁及順序';

  @override
  String connectedCount(int count) {
    return '已連線 $count 個';
  }

  @override
  String get syncLibraryAlreadySynced => '你的媒體庫已與此帳戶同步。';

  @override
  String syncLibraryPushed(int history, int list) {
    return '已將 $history 筆觀看紀錄和 $list 個清單項目同步到帳戶。';
  }

  @override
  String navTabsOnBar(int count, int max) {
    return '在酒吧 · $count/$max';
  }

  @override
  String get navTabsNotShown => '未顯示';

  @override
  String get navTabsEveryTabOnBar => '所有標籤頁都在工具列上。';

  @override
  String navTabsHelp(int minTabs, int maxTabs) {
    return '拖曳即可重新排序。工具列最多可容納 $minTabs–$maxTabs 個標籤頁。\n\n個人資料頁面已置頂，因為它是進入「設定」的唯一入口——隱藏它將導致無法返回此畫面。節目表僅在串流模式下顯示；閱讀時不會顯示播出時間表。';
  }

  @override
  String get navTabsStreamingOnly => '僅限串流媒體播放';

  @override
  String get navTabsRemove => '消除';

  @override
  String navTabsKeepMinTabs(int min) {
    return '至少保留 $min 個標籤頁';
  }

  @override
  String get navTabsAdd => '添加';

  @override
  String get navTabsBarFull => '酒吧客滿了';

  @override
  String filterShowResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Show # results',
      one: 'Show # result',
    );
    return '$_temp0';
  }

  @override
  String addedCloudStreamSourcesCount(int count) {
    return '已新增 — $count 個 CloudStream 來源可用';
  }

  @override
  String failedToAddRepository(String error) {
    return '新增倉庫失敗： $error';
  }

  @override
  String get repositoryUrlLabel => '儲存庫 URL';

  @override
  String noResultsFor(String query) {
    return '沒有找到「$query」的結果';
  }

  @override
  String get yourSavedTitles => '您儲存的標題';

  @override
  String myListPlusTrackers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'trackers',
      one: 'tracker',
    );
    return '我的列表 + $count $_temp0';
  }

  @override
  String get sort => '種類';

  @override
  String get shuffle => '隨機選擇';

  @override
  String get giveItAName => '給它取個名字';

  @override
  String get youAlreadyHaveThatOne => '你已經有那個了。';

  @override
  String get thatNameIsTaken => '這個名字已被佔用';

  @override
  String get notConnected => '未連接';

  @override
  String connectedWithViewer(String name) {
    return '已連接 · $name';
  }

  @override
  String get allTypes => '所有類型';

  @override
  String get nothingHereInThisFilter => '此篩選器中沒有任何內容';

  @override
  String get noMangaHereInThisFilter => '此篩選條件中不包含漫畫。';

  @override
  String get noNovelsHereInThisFilter => '此篩選條件中沒有小說';

  @override
  String get mangaYouAddAppearHere => '您新增的漫畫會顯示在這裡。';

  @override
  String get novelsYouAddAppearHere => '您新增的小說會顯示在這裡。';

  @override
  String get relations => '關係';

  @override
  String get characters => '人物';

  @override
  String get noCastInformation => '無演員訊息';

  @override
  String get noRelatedTitles => '沒有相關標題';

  @override
  String get markedAsWatched => '已關注';

  @override
  String get markedUnwatched => '標記為無人看管';

  @override
  String markedEpisodesAsWatched(int count) {
    return '已觀看 $count 集';
  }

  @override
  String downloadChaptersQuestion(int count) {
    return '下載 $count 章？';
  }

  @override
  String get cachedSourceJsFiles => '快取的來源 .js 文件';

  @override
  String disconnectTrackerQuestion(String name) {
    return '斷開連接 $name？';
  }

  @override
  String trackerDisconnectBody(String name) {
    return '自動同步將停止。您的 $name 帳戶不會變更－您可以隨時重新連線。';
  }

  @override
  String connectedAs(String name) {
    return '已連接為 $name';
  }

  @override
  String trackerConnectionCanceled(String name) {
    return '$name 連線已取消';
  }

  @override
  String connectTracker(String name) {
    return '連接 $name';
  }

  @override
  String get connectingEllipsis => '連接...';

  @override
  String updateTrackerAsYouWatch(String name) {
    return '觀看時更新 $name ';
  }

  @override
  String findingTitle(String title) {
    return '找到“$title”…';
  }

  @override
  String titleIsntOnThisSource(String title) {
    return '此來源中不包含“$title”。';
  }

  @override
  String couldntOpenTitle(String title) {
    return '無法打開“$title”';
  }

  @override
  String get noWebPageForThisSource => '此來源沒有網頁。';

  @override
  String get couldNotOpenSourceSite => '無法開啟來源網站';

  @override
  String notificationsOffFor(String title) {
    return '已關閉「$title」的通知';
  }

  @override
  String youllBeNotifiedOfNewEpisodesFor(String title) {
    return '您將收到「$title」新集數的通知';
  }

  @override
  String youllBeNotifiedOfNewChaptersFor(String title) {
    return '您將收到「$title」新章節的通知';
  }

  @override
  String get external => '外部的';

  @override
  String episodeLabel(int number) {
    return '第 $number集';
  }

  @override
  String downloadSeasonEpisode(int season, int episode) {
    return '下載 S$season:E$episode';
  }

  @override
  String downloadEpisodeLabel(int episode) {
    return '下載 E$episode';
  }

  @override
  String get continueLabel => '繼續';

  @override
  String continueEpisode(int episode) {
    return '繼續 E$episode';
  }

  @override
  String get noEpisodesToDownload => '沒有劇集可供下載';

  @override
  String get addedToDownloads => '已新增至下載列表';

  @override
  String downloadingNEpisodes(int count) {
    return '正在下載 $count 集';
  }

  @override
  String get addToMyList => '添加到我的列表';

  @override
  String get notifyOnNewChapters => '新章節發佈時通知';

  @override
  String get notifyOnNewEpisodes => '新劇集上線時通知我';

  @override
  String get syncStatusScoreProgress => '同步狀態、分數和進度';

  @override
  String seasonCount(int count) {
    return '$count 季節';
  }

  @override
  String episodeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Episodes',
      one: '1 Episode',
    );
    return '$_temp0';
  }

  @override
  String chapterCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Chapters',
      one: '1 Chapter',
    );
    return '$_temp0';
  }

  @override
  String get thisSourceNeedsSpecialHeadersUsingBuiltIn =>
      '使用內建播放器時，此來源需要外部播放器無法傳送的特殊標頭。';

  @override
  String timerMinutes(int count) {
    return '$count minutes';
  }

  @override
  String couldNotLoadSubtitle(String error) {
    return '無法載入字幕： $error';
  }

  @override
  String get speed => '速度';

  @override
  String get styledSubtitlesLibassSubtitle => '真正的.ass造型－標語、卡拉OK。重新開啟本集節目即可申請。';

  @override
  String couldntDownloadFile(String file) {
    return '無法下載 $file';
  }

  @override
  String get audioNormalizationSubtitle => '平衡音量－增強輕聲對話，降低吵雜場景的音量';

  @override
  String get playbackSpeed => '播放速度';

  @override
  String get quality => '品質';

  @override
  String get sources => '來源';

  @override
  String get normalSpeed => '普通的';

  @override
  String get subtitles => '字幕';

  @override
  String preferredLanguageColon(String name) {
    return '首選語言： $name';
  }

  @override
  String nextCount(int count) {
    return '下一個 $count';
  }

  @override
  String allCount(int count) {
    return '所有 $count';
  }

  @override
  String notSavedCount(int count) {
    return '$count 未儲存';
  }

  @override
  String get airsIn => '播出';

  @override
  String get selectAll => '選擇全部';

  @override
  String get best => '最好的';

  @override
  String get direct => '直接的';

  @override
  String get hls => 'HLS';

  @override
  String serverWithHost(int number, String host) {
    return '伺服器 $number · $host';
  }

  @override
  String serverNumber(int number) {
    return '伺服器 $number';
  }

  @override
  String downloadCountEpisodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Download $count episodes',
      one: 'Download 1 episode',
    );
    return '$_temp0';
  }

  @override
  String get chapterOneAtATimeWarning => '它一次只運行一個章節，可能需要很長時間。您可以從“下載”中停止運行。';

  @override
  String queuedChapters(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count chapters',
      one: '1 chapter',
    );
    return '已排隊 $_temp0';
  }

  @override
  String seasonNumber(int number) {
    return '第 $number季';
  }

  @override
  String get listView => '清單顯示';

  @override
  String get gridView => '網格視圖';

  @override
  String get refreshingChapters => '令人耳目一新的章節…';

  @override
  String get refreshingEpisodes => '令人耳目一新的劇集…';

  @override
  String chapterLabel(int number) {
    return '第 $number章';
  }

  @override
  String get continueBadge => '繼續';

  @override
  String get fillerBadge => '填料';

  @override
  String get downloadUnsupported => '下載不支援的';

  @override
  String get retryDownload => '重試下載';

  @override
  String get downloadEpisode => '下載劇集';

  @override
  String get pauseDownload => '暫停下載';

  @override
  String fromEpisode(int episode) {
    return '來自 E$episode';
  }

  @override
  String episodeWithTitle(int number, String title) {
    return 'E$number · $title';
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
    return '第 $number集， $title集';
  }

  @override
  String searchColon(String query) {
    return '搜尋： $query';
  }

  @override
  String decoderColon(String label) {
    return '解碼器 · $label';
  }

  @override
  String get megaSkipDuration => 'MegaSkip 時長';

  @override
  String get settingsTooltip => '設定';

  @override
  String episodeCountWithRange(int count, String range) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count episodes',
      one: '1 episode',
    );
    return '$_temp0 · $range';
  }

  @override
  String get sourceTimedOut => '超時';

  @override
  String get blockedByTheSite => '已被網站封鎖';

  @override
  String get sourceCouldntBeReached => '無法聯繫到';

  @override
  String get thatSourceCouldNotBeReached => '無法聯繫到該消息來源。';

  @override
  String get noSourceCouldBeReached => '無法聯繫到任何消息來源。';

  @override
  String andNMore(int count) {
    return '還有 $count 個';
  }

  @override
  String get tryClearingYourFiltersOrSearchDifferentTitle =>
      '請嘗試清除篩選條件或搜尋其他標題。';

  @override
  String noModeSourcesYet(String mode) {
    return '目前尚無 $mode 個來源';
  }

  @override
  String get browseRepositories => '瀏覽儲存庫';

  @override
  String filteredSource(String source) {
    return '已篩選 · $source';
  }

  @override
  String get turnAllOn => '全部開啟';

  @override
  String get sortUpper => '種類';

  @override
  String get typeUpper => '類型';

  @override
  String get audioUpper => '聲音的';

  @override
  String get genreUpper => '類型';

  @override
  String get searchGroupMyLibrary => '我的資料庫';

  @override
  String get searchGroupOffline => '離線';

  @override
  String get genreMatchAny => '任一';

  @override
  String get genreMatchAll => '全部';

  @override
  String get filterPresets => '預設';

  @override
  String get saveFilterPreset => '儲存預設';

  @override
  String get presetName => '預設名稱';

  @override
  String get movieLabel => '電影';

  @override
  String get speakTheTitle => '說出標題';

  @override
  String get signedIn => '已登入';

  @override
  String get syncYourListNav => '同步您的列表';

  @override
  String get sourceNavLabel => '來源';

  @override
  String get activeSourceHint => '目前的';

  @override
  String clearKindHistoryTitle(String kind) {
    return '清除 $kind 歷史記錄？';
  }

  @override
  String clearKindHistoryBody(String noun, String kind) {
    return '這將刪除您 $kind 歷史記錄中的所有 $noun 。您的其他歷史記錄、清單和下載內容將保持不變。';
  }

  @override
  String get showsYouWatchWillAppearHere => '您觀看的節目將顯示在此處，以便您可以從上次中斷的地方繼續觀看。';

  @override
  String get mangaYouReadWillAppearHere => '你讀過的漫畫會出現在這裡，方便你從上次中斷的地方繼續閱讀。';

  @override
  String get novelsYouReadWillAppearHere => '你讀過的小說會出現在這裡，方便下次再繼續閱讀。';

  @override
  String episodeWatchedPct(int number, int percent) {
    return 'Episode $number · $percent% watched';
  }

  @override
  String percentWatched(int percent) {
    return '$percent% 觀看';
  }

  @override
  String addSourceFromProvidersHint(String content) {
    return '從提供者處新增來源，您的 $content 將顯示在此。';
  }

  @override
  String continueDotEpisode(int episode) {
    return '繼續 · E$episode';
  }

  @override
  String sourceNameItemCount(String name, int count) {
    return '$name · $count';
  }

  @override
  String sourceCountBadge(String sourceName, int count) {
    return '$sourceName $count';
  }

  @override
  String get logOutQuestion => '登出登入？';

  @override
  String get contentShows => '演出';

  @override
  String get contentManga => '漫畫';

  @override
  String get contentNovels => '小說';

  @override
  String get historyKindWatch => '手錶';

  @override
  String get historyKindManga => '漫畫';

  @override
  String get historyKindNovel => '小說';

  @override
  String get historyNounShow => '展示';

  @override
  String get historyNounMangaItem => '漫畫';

  @override
  String get historyNounNovelItem => '小說';

  @override
  String get qualityAndAudio => '音質與音訊';

  @override
  String get sectionPlayer => '玩家';

  @override
  String get sectionGestures => '手勢';

  @override
  String get sectionCache => '快取';

  @override
  String get gestures => '手勢';

  @override
  String get cache => '快取';

  @override
  String get social => '社會的';

  @override
  String get appSection => '應用程式';

  @override
  String get team => '團隊';

  @override
  String get communityContributors => '社區貢獻者';

  @override
  String get accentColour => '強調色';

  @override
  String get display => '展示';

  @override
  String get appIcon => '應用程式圖標';

  @override
  String get currentLocation => '目前位置';

  @override
  String get availableDrives => '可用驅動器';

  @override
  String get dataSection => '數據';

  @override
  String get modeLabel => '模式';

  @override
  String get tapAZoneToChangeIt => '點擊區域即可更改';

  @override
  String get supportTitle => '支援';

  @override
  String enjoyingApp(String appName) {
    return '享受 $appName嗎？';
  }

  @override
  String donateBlurb(String appName) {
    return '$appName 完全免費且無廣告。如果它已經贏得了你手機主螢幕的一席之地，不妨打賞一點小費，讓它發展得更好——用於添加新功能、修復漏洞和加快更新速度。你的每一份支持都彌足珍貴。謝謝！ ♥';
  }

  @override
  String get upiIdCopied => 'UPI ID 已複製';

  @override
  String get upiIndia => 'UPI · 印度';

  @override
  String get askBeforeJumpingSubtitle => '開啟與上次離開位置不同的頁面，可以在不中斷進度的情況下查看其他內容。';

  @override
  String get autoTrackSubtitle =>
      '觀看動畫時，請同時更新 AniList、MyAnimeList 和 Simkl。即使關閉此功能，您仍然可以手動追蹤動畫。';

  @override
  String get closeConfirmationAsk => '離開玩家前請詢問。';

  @override
  String get closeConfirmationDirect => '立即離開';

  @override
  String get closeConfirmationDoubleBack => '按兩次返回鍵退出';

  @override
  String get autoSkipFillerSubtitle => '跳過填充劇情直接進入下一集（僅限動畫）';

  @override
  String get playTrailersInHDSubtitle => '最高支援 1080p 解析度（如有），否則回退到標清。消耗更多流量';

  @override
  String get nativeTvPlayerSubtitle => '推薦。僅當您喜歡舊版播放器時才可關閉。';

  @override
  String get softwareAudioSubtitle => '僅當杜比/DTS音訊無聲時才開啟—在某些電視上可能不穩定。';

  @override
  String get playerInfoOff => '離開';

  @override
  String playerInfoFieldsCount(int count) {
    return '$count 個欄位（ⓘ 按鈕）';
  }

  @override
  String downloadingPercent(int percent) {
    return '正在下載… $percent%';
  }

  @override
  String get tapToDownloadShaders => '點選下載著色器（約0.8 MB）';

  @override
  String get noOtherVideoAppsFound =>
      '未找到其他視訊應用。請安裝 MX Player、VLC、mpv、Just Player 或 Next Player。';

  @override
  String get externalApp => '外部應用程式';

  @override
  String get noSubsResumeSuffix => '· 無字幕/履歷';

  @override
  String get pickWhatShowsOverVideo =>
      '選擇影片上方顯示的內容（與控制鈕一起顯示）。類似於 YouTube 的「極客統計」。';

  @override
  String get styledSubtitlesLibassSubtitlePlayback =>
      '真正的 .ass 風格化——字體、位置、卡拉OK、標誌。最適合動漫。從下一集開始生效。';

  @override
  String get subtitleStyleSubtitle => '字體、顏色、輪廓、不透明度、大小、位置——即時預覽';

  @override
  String get keySavedOnlineSearchEnabled => '密鑰已儲存 — 已啟用線上搜索';

  @override
  String get incognitoModeBlurb =>
      '開啟此功能後，搜尋記錄、觀看歷史記錄、追蹤器記錄和 Discord 線上狀態都會暫停——直到您將其關閉，才會記錄任何內容。';

  @override
  String get enableNsfwSourcesBody =>
      '這會將來源清單和切換器中標記為 18+ 的來源顯示出來。僅當您想要存取成人內容時才啟用此功能。';

  @override
  String get showNsfwAniyomiSourcesBody =>
      '這會將 Aniyomi 擴充功能標記為 18+，並在來源清單和切換器中顯示。僅當您想要存取成人內容時才啟用此選項。';

  @override
  String get sourcesMarked18Hidden => '除非啟用此功能，否則標記為 18+ 的來源將從來源清單和切換器中隱藏。';

  @override
  String get syncProgressAsYouWatch => '觀看時同步進度';

  @override
  String get connectionsBlurb =>
      '將觀看進度和清單狀態同步到您的帳戶。動畫同步到所有三個平台；電影和劇集同步到 Simkl。';

  @override
  String get connectDiscord => '連結 Discord';

  @override
  String get signInSoYourStatusCanShow => '登入後，您的狀態即可顯示在您的個人資料中。';

  @override
  String get disconnectDiscordBody =>
      'Rich Presence 功能已停止，您的代幣已從此裝置移除。您的 Discord 帳戶不會更改，您可以隨時重新連線。';

  @override
  String get discordPresenceBlurb =>
      '當應用程式開啟時，會在你的 Discord 個人資料頁面顯示「正在觀看 <title> • 第 N 集」（以及你正在瀏覽的內容）。使用你的 Discord 登入訊息，僅儲存在此裝置上。可隨時關閉此功能。';

  @override
  String get github => 'GitHub';

  @override
  String get telegram => '電報';

  @override
  String get accentColourBlurb => '用於按鈕、晶片、進度和選定項目的突出顯示顏色。';

  @override
  String get appIconBlurb => '主畫面上的圖示。更改圖示時，Hutatsu 會關閉－Android 需要切換啟動器項目。';

  @override
  String useTheIcon(String label) {
    return '使用 $label 圖示？';
  }

  @override
  String get useTheIconBody =>
      'Hutatsu應用程式將會關閉，以便 Android 應用新的圖示。之後請從主畫面重新打開它。\n\n如果您已將Hutatsu應用程式新增至資料夾或 Dock 欄中，則可能需要重新新增。';

  @override
  String get animRise => '上升';

  @override
  String get animRiseDesc => '升起並逐漸淡入';

  @override
  String get animFade => '褪色';

  @override
  String get animFadeDesc => '畫面淡入，無動作';

  @override
  String get animZoom => '飛漲';

  @override
  String get animZoomDesc => '隨著出現而放大';

  @override
  String get usedInVerticalMode => '採用垂直螢幕模式，章節為一條連續的條帶。';

  @override
  String get usedWhenPagesTurn => '用於頁面左右翻頁。在從右到左的模式下，兩個翻頁區域會互換。';

  @override
  String get openPullRequestOnGitHub =>
      '在 GitHub 上提交 pull request，你的名字就會自動顯示在這裡。';

  @override
  String get onThisDevice => '在這個設備上';

  @override
  String get newDownloadsSaveHere => '新下載的檔案會儲存到這裡。已完成的下載檔案會保留在原來的位置。';

  @override
  String get torrentsOffWifiBlurb =>
      '關閉後，BT下載將僅在Wi-Fi網路下運作（節省行動數據流量）。在線下載BT檔案會消耗大量數據流量。';

  @override
  String get everyControlIsOnABar => '所有控制項都在一個工具列上。';

  @override
  String get nothingHereMoveControl => '這裡什麼都沒有——使用 Move 移動控制。';

  @override
  String get playerControlsHelp =>
      '拖曳即可在工具列內重新排序。使用「移動」按鈕可將控制項移至其他位置。隱藏的控制項仍然可以在播放器內的“更多”選單中找到。\n\n「返回」、「鎖定」和「設定」按鈕固定在頂部工具列中，節目標題也位於該行——頂部工具列的內容越多，節目標題的可用空間就越少。';

  @override
  String topBarFull(String label) {
    return '$label （完整）';
  }

  @override
  String get apiKeyLabel => 'API金鑰';

  @override
  String secondsShort(int count) {
    return '$count秒';
  }

  @override
  String get gotIt => '知道了';

  @override
  String signInToAction(String action) {
    return '登入 $action';
  }

  @override
  String get cloudBackupFailed =>
      '雲端備份失敗。請檢查您的網路連線是否正常—如果備份持續失敗，則可能是雲端備份儲存尚未設定完成。';

  @override
  String restoreFailed(String error) {
    return '恢復失敗： $error';
  }

  @override
  String get noBackupFilesOnDevice => '此設備上未找到備份檔案。請先儲存備份，或使用「從雲端恢復」。';

  @override
  String get backupScreenBlurb =>
      '將您的資源、清單和設定儲存到裝置上的檔案或您的Hutatsu帳戶。恢復操作只會新增內容，絕不會刪除您已有的內容。';

  @override
  String get includeInTheBackup => '包含在備份中';

  @override
  String get sourcesAndRepos => '資源與儲存庫';

  @override
  String get installedSourcesAndRepoLinks => '已安裝的來源及其倉庫鏈接';

  @override
  String get libraryBundle => '圖書館';

  @override
  String get myListAndContinueWatching => '我的清單和繼續觀看';

  @override
  String get appSettingsBundle => '應用程式設定';

  @override
  String get playerSubtitlesQualityPreferences => '播放器、字幕、品質和偏好設定';

  @override
  String lastCloudBackup(String when) {
    return '上次雲端備份： $when';
  }

  @override
  String get never => '絕不';

  @override
  String restoredColon(String names) {
    return '已恢復： $names。';
  }

  @override
  String couldnTReinstall(String failures) {
    return '無法重新安裝：\n$failures';
  }

  @override
  String onLatestVersion(String versionSuffix) {
    return '您使用的是最新版本$versionSuffix。';
  }

  @override
  String get joinBetaUpdatesBody =>
      '您將提前獲得預發布版本。這些版本可能不穩定—如果某個版本出現問題，只需關閉此功能，下次更新時您將自動切換回穩定版。您可以隨時退出。';

  @override
  String get betaUpdateAvailable => 'Beta 版更新已發布';

  @override
  String get updateAvailable => '更新可用';

  @override
  String get startingInstaller => '正在啟動安裝程式…';

  @override
  String get couldnTOpenInstaller =>
      '安裝程式無法開啟。請在系統設定中為 Hutatsu 啟用「安裝未知應用程式」選項，然後重試。';

  @override
  String get downloadFailedCheckConnection => '下載失敗—請檢查您的網路連線並重試。';

  @override
  String get libraryIsntSavedReconnect =>
      '您的圖書館尚未儲存到雲端，因此登出登入會將其從此裝置中刪除。是否需要先重新連線進行備份？';

  @override
  String sessionExpiredEnterPassword(String account) {
    return '您的會話已過期。請輸入密碼重新連線 $account 並同步您的媒體庫。';
  }

  @override
  String get yourAccount => '您的帳戶';

  @override
  String get reconnecting => '重新連線…';

  @override
  String get wrongPassword => '密碼錯誤';

  @override
  String trackersSynced(String list) {
    return '已同步的追蹤器： $list';
  }

  @override
  String signInOnDevice(String device) {
    return '登入 $device？';
  }

  @override
  String get thisTV => '這台電視';

  @override
  String get announcements => '公告';

  @override
  String get subscribedShows => '訂閱節目';

  @override
  String get noNotificationsYet => '暫無通知。\n\n點擊節目旁邊的鈴鐺圖標，即可在新劇集上線時收到提醒。';

  @override
  String get hostBadge => '主持人';

  @override
  String controlGivenTo(String name) {
    return '控制權交給 $name';
  }

  @override
  String get youReTheHost => '你是主持人';

  @override
  String couldnTCreateParty(String error) {
    return '無法創建政黨： $error';
  }

  @override
  String get series => '系列';

  @override
  String get movie => '電影';

  @override
  String epWithTime(String episode, String time) {
    return 'Ep $episode · $time';
  }

  @override
  String chooseChapterSemantic(String title, String subtitle) {
    return '$title， $subtitle。選擇章節';
  }

  @override
  String chapterProgress(int current, int total) {
    return '第 $current / $total章';
  }

  @override
  String chapterNumber(int number) {
    return '第 $number章';
  }

  @override
  String activeSourceColon(String name) {
    return '活動源： $name';
  }

  @override
  String settingsSemantic(String name) {
    return '$name，設定';
  }

  @override
  String get enterTheCodeShownOnTV => '輸入電視螢幕上顯示的代碼。';

  @override
  String get codeNotFoundExpired => '未找到該代碼——它可能已過期。';

  @override
  String get alsoSendTrackers => '也請發送您的追蹤器（AniList、MyAnimeList、Simkl）';

  @override
  String get scrollRowsOrSearch => '在「首頁」頁面捲動瀏覽，或點擊底部的「搜尋」。';

  @override
  String get openTitleAndPlay => '打開影片並點擊播放。如果是劇集，請先選擇一集。';

  @override
  String get switchSourceAtTop => '點擊頂部的來源名稱，切換到其他來源。';

  @override
  String get tapDownloadForOffline => '點選標題，點選「下載」－稍後可在「下載」中觀看。';

  @override
  String get faqSourceNotWorkingQ => '某個資料來源無法正常運作？';

  @override
  String get faqSourceNotWorkingA =>
      '資訊來源會不時更新或關閉。您可以從頂部選單切換資訊來源，或查看「設定」→「資訊來源運作狀況」。';

  @override
  String get faqSubOrDubQ => '字幕還是配音？';

  @override
  String get faqSubOrDubA => '在動漫標題上使用字幕/配音切換功能。';

  @override
  String get faqDownloadsQ => '我的下載檔案在哪裡？';

  @override
  String get faqDownloadsA => '設定 → 下載 — 隨時離線觀看。';

  @override
  String get resetPasswordBody => '請輸入您的帳戶郵箱，我們將發送一個連結供您設定新密碼。';

  @override
  String get couldnTSignIn => '無法登入';

  @override
  String get aniyomi => '阿尼約米';

  @override
  String get mihon => '米洪';

  @override
  String get tsundoku => 'Tsundoku';

  @override
  String get ireader => 'IReader';

  @override
  String get lnreader => 'LNReader';

  @override
  String get cloudStream => '雲端';

  @override
  String installedCount(int count) {
    return '已安裝$count ';
  }

  @override
  String installedName(String name) {
    return '已安裝 $name';
  }

  @override
  String uninstalledName(String name) {
    return '已卸載 $name';
  }

  @override
  String removedName(String name) {
    return '已移除 $name';
  }

  @override
  String updatedName(String name) {
    return '更新了 $name';
  }

  @override
  String installFailed(String error) {
    return '安裝失敗： $error';
  }

  @override
  String uninstallFailed(String error) {
    return '卸載失敗： $error';
  }

  @override
  String removeFailed(String error) {
    return '移除失敗： $error';
  }

  @override
  String updateFailed(String error) {
    return '更新失敗： $error';
  }

  @override
  String checkFailed(String error) {
    return '檢查失敗： $error';
  }

  @override
  String failedToAddRepo(String error) {
    return '新增倉庫失敗： $error';
  }

  @override
  String uninstallNameQuestion(String name) {
    return '卸載 $name？';
  }

  @override
  String removeNameQuestion(String name) {
    return '移除 $name？';
  }

  @override
  String updateNameToVersion(String name, String version) {
    return '$name，更新至 v$version';
  }

  @override
  String updateArrowVersion(String version) {
    return '更新 → v$version';
  }

  @override
  String get repoBaseUrl => '倉庫基本 URL';

  @override
  String get repoBaseUrlHint => 'https://.../repo';

  @override
  String get pluginIndexUrl => '插件索引 URL';

  @override
  String get pluginIndexUrlHint => 'https://.../plugins.min.json';

  @override
  String get manifestUrl => '清單網址';

  @override
  String get manifestUrlHint => 'https://.../index.json';

  @override
  String get repoUrl => '倉庫網址';

  @override
  String get repoUrlHint => 'https://.../repo.json';

  @override
  String get customNameOptional => '自訂名稱（可選）';

  @override
  String get leaveBlankToUseRepo => '留空則使用倉庫';

  @override
  String get alreadyInstalledSourcesStay => '此倉庫中已安裝的原始程式碼將保持安裝狀態。';

  @override
  String get alreadyInstalledExtensionsStay => '從該倉庫已安裝的擴充功能將保持安裝狀態。';

  @override
  String updateAllCount(int count) {
    return '更新所有（$count）';
  }

  @override
  String updatedSourcesCount(int done, String suffix) {
    return '更新 $done 來源$suffix';
  }

  @override
  String get slow => '慢的';

  @override
  String get noResults => '沒有結果';

  @override
  String get timedOut => '超時';

  @override
  String get blocked => '已屏蔽';

  @override
  String get notUsable => '無法使用';

  @override
  String get openThisSource => '開啟此原始碼';

  @override
  String nameRemovedFromSearch(String name) {
    return '從搜尋移除$name ';
  }

  @override
  String connectLabel(String label) {
    return '連接 $label';
  }

  @override
  String scanToLogInWith(String label) {
    return '在瀏覽器中掃描\n$label 登入';
  }

  @override
  String get anilist => '動畫列表';

  @override
  String get myAnimeList => '我的動漫列表';

  @override
  String get simkl => '西姆克爾';

  @override
  String get code => '程式碼';

  @override
  String get signInToBackUpToCloud => '恢復到雲端';

  @override
  String get signInToRestoreFromCloud => '從雲端恢復';

  @override
  String get signInToUseThis => '使用這個';

  @override
  String get enabled => '啟用';

  @override
  String get disabled => '殘障人士';

  @override
  String sourcesCount(int count) {
    return '$count 個來源';
  }

  @override
  String removeRepoSemantic(String name) {
    return '$name，移除倉庫';
  }

  @override
  String repoDisplaySemantic(String name) {
    return '$name，';
  }

  @override
  String entryInstalledSemantic(String name, String state) {
    return '$name， $state';
  }

  @override
  String repoSourcesCount(String name, int count) {
    return '$name， $count 個來源';
  }

  @override
  String repoRefreshSemantic(String name) {
    return '$name，重新整理';
  }

  @override
  String repoUpdateAllSemantic(String name, int count) {
    return '$name，更新所有（$count）';
  }

  @override
  String repoRemoveSemantic(String name) {
    return '$name，移除';
  }

  @override
  String sourceUpdateSemantic(String name) {
    return '$name，更新';
  }

  @override
  String sourceUninstallSemantic(String name) {
    return '$name，卸載';
  }

  @override
  String sourceInstallSemantic(String name) {
    return '$name，安裝';
  }

  @override
  String sourceSettingsSemantic(String name) {
    return '$name，設定';
  }

  @override
  String sourceRemoveSemantic(String name) {
    return '$name，移除';
  }

  @override
  String sourceEnabledSemantic(String name, String state) {
    return '$name， $state';
  }

  @override
  String titleInstalledCount(String title, int count) {
    return '已安裝$title、 $count ';
  }

  @override
  String titleCheckUpdatesSemantic(String title) {
    return '$title，檢查更新';
  }

  @override
  String titleRemoveRepoSemantic(String title) {
    return '$title，移除倉庫';
  }

  @override
  String titleApplyUpdatesSemantic(String title, String what) {
    return '$title，應用 $what';
  }

  @override
  String get oneUpdate => '1 次更新';

  @override
  String nUpdates(int count) {
    return '$count 更新';
  }

  @override
  String percentRead(int percent) {
    return '$percent% 讀取';
  }

  @override
  String get couldntLoadDownloadOptions => '無法載入下載選項';

  @override
  String selectedEpisodesOfTotal(int selected, int total) {
    return '$selected 共 $total 集';
  }

  @override
  String episodeSemantic(int number) {
    return '第 $number集';
  }

  @override
  String get textColour => '文字顏色';

  @override
  String get textOpacity => '文字不透明度';

  @override
  String get outlineStyle => '輪廓樣式';

  @override
  String get ownStylingKept => '啟用樣式字幕時，自帶樣式的字幕會保留其樣式';

  @override
  String get outlineColour => '輪廓顏色';

  @override
  String get outlineWidth => '輪廓寬度';

  @override
  String get positionTop => '頂部';

  @override
  String get positionBottom => '底部';

  @override
  String get subtitleSize => '尺寸';

  @override
  String get colourWhite => '白色的';

  @override
  String get colourYellow => '黃色的';

  @override
  String get colourGreen => '綠色的';

  @override
  String get colourRed => '紅色的';

  @override
  String get colourBlack => '黑色的';

  @override
  String get tapToDownloadFont => '點擊下載';

  @override
  String get subtitleOutlineNone => '沒有任何';

  @override
  String get subtitleOutlineSoft => '柔和的陰影';

  @override
  String get subtitleOutlineOutline => '大綱';

  @override
  String get subtitleOutlineBold => '粗體輪廓';

  @override
  String get subtitleOutlineShadow => '陰影';

  @override
  String get subtitleOutlineGlow => '輝光';

  @override
  String noSubtitlesFoundFor(String query) {
    return '未找到「$query」的字幕。';
  }

  @override
  String searchFailedWithError(String error) {
    return '搜尋失敗： $error';
  }

  @override
  String downloadFailedWithError(String error) {
    return '下載失敗： $error';
  }

  @override
  String decreaseDelay(String label) {
    return '減少 $label';
  }

  @override
  String increaseDelay(String label) {
    return '增加 $label';
  }

  @override
  String alignedDelay(String offset) {
    return '對齊 $offset';
  }

  @override
  String get subtitleSyncVoiceCaptured =>
      '語音已錄製 ✓ — 播放直到字幕出現，然後點選「字幕已顯示」。 （您可以同時關閉此視窗。）';

  @override
  String get subtitleSyncTextCaptured => '字幕已擷取 ✓ — 現在，當您聽到該台詞時，請點擊「聽到的聲音」。';

  @override
  String get subtitleSyncHint => '自動同步：聽到台詞時點擊，然後字幕出現時點擊。';

  @override
  String get voiceHeard => '聽到聲音';

  @override
  String get subtitleSeen => '字幕已顯示';

  @override
  String get contrast => '對比';

  @override
  String get saturation => '飽和';

  @override
  String get gamma => '伽瑪';

  @override
  String get hue => '色調';

  @override
  String get drm => '數位版權管理';

  @override
  String get sourceFallback => '來源';

  @override
  String get expandAll => '全部展開';

  @override
  String downloadedSummary(int count, String size) {
    return '$count downloaded · $size';
  }

  @override
  String ofTotalDownloaded(int done, int total) {
    return ' 第$done 個（共 $total個） ';
  }

  @override
  String episodesDownloadedOfTotal(int done, int total) {
    return '已下載$done / $total ';
  }

  @override
  String removeAllEpisodesOfShow(int count, String title) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count episodes',
      one: '1 episode',
    );
    return '從此裝置移除所有「$title」中的 $_temp0 ？';
  }

  @override
  String get mangaChaptersYouDownloadAppearHere => '您下載的漫畫章節會顯示在這裡。';

  @override
  String get parallelDownloadsSubtitle => '同時下載多少集？章節總是逐章下載。';

  @override
  String get connectionsPerDownloadSubtitle =>
      '劇集使用的片段連結數，以及章節中一次取得的頁數。數值越高，速度越快，一次取得的資料量也越大。';

  @override
  String get savingToYourFolder => '正在儲存到您的資料夾…';

  @override
  String get notAvailableOfflineYet => '尚不支援離線使用';

  @override
  String get downloadQueued => '已排隊';

  @override
  String get downloadPreparing => '準備中…';

  @override
  String downloadPausedProgress(int percent) {
    return '已暫停 · $percent%';
  }

  @override
  String downloadProgressPercent(int percent) {
    return '$percent%';
  }

  @override
  String downloadProgressPercentOfSize(int percent, String size) {
    return '$percent% 的 $size';
  }

  @override
  String get downloadCanceled => '取消';

  @override
  String get downloadFailedStatus => '失敗的';

  @override
  String peerCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count peers',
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
  String get mangaDownloads => '漫畫下載';

  @override
  String get novelDownloads => '小說下載';

  @override
  String get downloadingSection => '正在下載';

  @override
  String stopAllCount(int count) {
    return '全部停止（$count）';
  }

  @override
  String clearFailedCount(int count) {
    return '清除失敗（$count）';
  }

  @override
  String stopDownloadingBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count queued chapters',
      one: '1 queued chapter',
    );
    return '取消 $_temp0。已下載的章節將保留。';
  }

  @override
  String clearedFailedCount(int count) {
    return '清除 $count 失敗';
  }

  @override
  String chapterPagesProgress(int done, int total) {
    return '$done/$total pages';
  }

  @override
  String showTitleQueued(String title) {
    return '$title · 已排隊';
  }

  @override
  String showTitleDownloading(String title) {
    return '$title · 正在下載…';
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
      other: '$count chapters',
      one: '1 chapter',
    );
    return '從此裝置移除所有「$title」中的 $_temp0 ？';
  }

  @override
  String chaptersWithSize(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count chapters',
      one: '1 chapter',
    );
    return '$_temp0 · $size';
  }

  @override
  String get deleteAllEpisodesTooltip => '刪除所有劇集';

  @override
  String get deleteAllChaptersTooltip => '刪除所有章節';

  @override
  String get cancelDownloadTooltip => '取消';

  @override
  String get removeDownloadTooltip => '消除';

  @override
  String get positionLabel => '位置';

  @override
  String get relativeTomorrow => '明天';

  @override
  String get scheduleSlotMorning => '早晨';

  @override
  String get scheduleSlotAfternoon => '午安';

  @override
  String get scheduleSlotEvening => '晚上';

  @override
  String get scheduleSlotLateNight => '深夜';

  @override
  String get nothingAiringOnThisDay => '今天沒有節目播出。';

  @override
  String get nothingReleasingOnThisDay => '今天沒有新片發布。';

  @override
  String get noneOfFollowedAirOnThisDay => '你追的動畫今天都沒有播出。';

  @override
  String get scheduleAired => '播出';

  @override
  String get scheduleLive => '● 直播';

  @override
  String get scheduleSoon => '很快';

  @override
  String scheduleInHours(int hours) {
    return '在 $hours小時';
  }

  @override
  String scheduleInDays(int days) {
    return '在 ${days}d';
  }

  @override
  String scheduleCountDot(int count, String noun) {
    return '· $count $noun';
  }

  @override
  String get scheduleNounAiring => '播出';

  @override
  String get scheduleNounReleasing => '發布';

  @override
  String seriesWithDate(String date) {
    return '系列 · $date';
  }

  @override
  String movieWithDate(String date) {
    return '電影 · $date';
  }

  @override
  String todayWithDate(String date) {
    return '今天， $date';
  }

  @override
  String extensionCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count extensions',
      one: '1 extension',
    );
    return '$_temp0';
  }

  @override
  String get pasteRepoBaseUrlMihon =>
      '貼上倉庫的根 URL－應用程式會自動找到索引檔。直接提供 index.pb 或 index.json 的連結也可以。';

  @override
  String get pasteRepoBaseUrlTsundoku =>
      '貼上儲庫的基礎 URL — 應用程式會自行找到索引檔案。直接連結 index.pb 或 index.json 也可以。';

  @override
  String get pasteRepoBaseUrlIReader =>
      '貼上儲庫的基礎 URL——應用程式會自行找到其 index.min.json。直接連結到 index.min.json 也可以。';

  @override
  String get pasteRepoBaseUrlAniyomi =>
      '貼上倉庫的基本 URL — 應用程式會自動附加「/index.min.json」。';

  @override
  String get pasteRepoBaseUrlAniyomiTv =>
      '貼上倉庫基本 URL — 應用程式會自動附加「/index.min.json」。';

  @override
  String get pasteRepoIndexJsonUrl =>
      '貼上倉庫的 index.json URL——該 JSON 檔案列出了倉庫中的每個來源，而不是單一 provider.js URL。';

  @override
  String get pasteRepoIndexJsonUrlShort => '貼上倉庫的 index.json URL。';

  @override
  String get pasteCloudStreamRepoUrlFull =>
      '貼上 CloudStream 儲存庫 URL — 該應用程式會載入它列出的每個來源。';

  @override
  String get youCanAddRepoBackLater => '您可以稍後再新增該倉庫。';

  @override
  String get failedToLoad => '載入失敗';

  @override
  String failedToLoadError(String error) {
    return '載入失敗： $error';
  }

  @override
  String get noSourceLoaded => '未載入來源－擴充功能可能不相容或下載失敗。';

  @override
  String get repoAdded => '倉庫已新增。';

  @override
  String repoAddedWithSources(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'sources',
      one: 'source',
    );
    return '倉庫已新增 — $count $_temp0';
  }

  @override
  String repoAddedWithSourcesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'sources',
      one: 'source',
    );
    return '已新增倉庫－ $count $_temp0 個可用。安裝您需要的倉庫。';
  }

  @override
  String get upToDate => '最新';

  @override
  String updatedNSources(int count) {
    return '已更新 $count 個來源';
  }

  @override
  String get enterManifestUrl => '請輸入清單檔案的URL。';

  @override
  String get approve => '核准';

  @override
  String get changePhoto => '更換照片';

  @override
  String get typingIsAPain => '打字很麻煩嗎？';

  @override
  String get dontHaveAnAccount => '沒有帳戶？';

  @override
  String get signUp => '報名';

  @override
  String get resetLinkSent => '重置連結已發送－請檢查您的電子郵件（包括垃圾郵件）。';

  @override
  String get codeExpired => '代碼已過期';

  @override
  String get somethingWentWrong => '出了點問題';

  @override
  String get pairingCodeTimedOut => '配對碼已過期，請重新取得。';

  @override
  String get couldntStartPairing => '無法開始配對—請檢查您的連線。';

  @override
  String get approvalFailed => '審批失敗，請重試。';

  @override
  String get pickAtLeastOneTracker => '至少選擇一個已連接的追蹤器。';

  @override
  String get sendFailedTryAgain => '發送失敗，請重試。';

  @override
  String get signUpFailed => '註冊失敗';

  @override
  String get invalidEmailOrPassword => '無效的電子郵件或密碼';

  @override
  String get authenticationFailed => '身份驗證失敗';

  @override
  String get couldNotReconnect => '無法重新連接';

  @override
  String get couldntUpdatePhoto => '無法更新照片';

  @override
  String welcomeToApp(String appName) {
    return '歡迎來到 $appName';
  }

  @override
  String onboardingTvSubtitle(String appName) {
    return '$appName 內建了資源，內容可立即使用。你可以隨時在「設定」→「提供者」中新增更多資源庫。';
  }

  @override
  String get onboardingBuiltInReady => '內建資源可直接觀看、閱讀和收聽';

  @override
  String get onboardingAddMoreAnytime => '隨時新增更多資源庫';

  @override
  String get onboardingManageProviders => '隨時在「設定」→「提供者」中管理資源';

  @override
  String get providersWaitingInSettings => '立即新增來源，或先四處看看—「提供者」始終在「設定」中等待著您。';

  @override
  String get bufferSizeLow => '低（32 MB）— 低記憶體/電視';

  @override
  String get bufferSizeDefault => '預設（128 MB）';

  @override
  String get bufferSizeHigh => '高畫質（512 MB）— 更流暢';

  @override
  String get bufferLengthLow => '低（15秒）— 低內存/電視';

  @override
  String get bufferLengthDefault => '預設值（60秒）';

  @override
  String get bufferLengthHigh => '高（120）—更平滑';

  @override
  String get bufferLengthMax => '最大（300秒）－最長';

  @override
  String nUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count updates available',
      one: '1 update available',
    );
    return '$_temp0';
  }

  @override
  String languageCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count languages',
      one: '1 language',
    );
    return '$_temp0';
  }

  @override
  String noExtensionsMatchQuery(String query) {
    return '沒有副檔名與「$query」相符。';
  }

  @override
  String noCloudStreamReposAddedYetTap(String add) {
    return '尚未新增任何 CloudStream 儲存庫。\n\n點選 $add 新增一個。';
  }

  @override
  String noCloudStreamReposAddedYetPress(String add) {
    return '尚未新增任何 CloudStream 儲存庫。\n\n按 $add 新增一個。';
  }

  @override
  String noProvidersMatchQuery(String query) {
    return '沒有提供者與「$query」相符。';
  }

  @override
  String noInstalledProvidersMatchQuery(String query) {
    return '沒有已安裝的提供者與“$query”相符。';
  }

  @override
  String noReposAddedYetTap(String add) {
    return '尚未新增任何倉庫。\n\n點選 $add 新增一個。';
  }

  @override
  String noReposAddedYetPress(String add) {
    return '尚未新增任何倉庫。\n\n按 $add 新增一個。';
  }

  @override
  String get showingEveryInstalledProvider => '顯示所有已安裝的提供者';

  @override
  String get showingMangaNovelProviders => '顯示漫畫和小說提供者';

  @override
  String get mangaNovelOnly => '限漫畫和小說';

  @override
  String get showAllProviders => '顯示所有';

  @override
  String get noMangaNovelProvidersInstalled => '未安裝漫畫/小說提供者。';

  @override
  String alreadyInstalledSourcesFromRepoStay(String name) {
    return '來自「$name」的已安裝來源將保持安裝狀態。';
  }

  @override
  String get pluginIndexPasteHelp =>
      '貼上外掛程式索引的 URL——外掛程式條目的 JSON 陣列（id、名稱、網站、語言、版本、url、iconUrl）。';

  @override
  String get loadingTrailer => '正在裝載拖車…';

  @override
  String get trailerUnavailable => '預告片暫不可用';

  @override
  String get decoderHardwareRecommended => '硬體+（建議）';

  @override
  String get decoderHardwareFaster => '硬體（速度更快）';

  @override
  String get decoderSoftwareCompatible => '軟體（相容性最強）';

  @override
  String get decoderAuto => '汽車';

  @override
  String get rendererAutoRecommended => '自動（建議）';

  @override
  String get rendererGpuStandard => 'GPU－標準渲染器';

  @override
  String get rendererGpuNextExperimental => 'GPU Next－Vulkan，實驗性';

  @override
  String get rendererMediacodecEmbed => 'MediaCodec 嵌入 — 修復黑屏視頻';

  @override
  String get shaderStyleSharpenClean => '銳利化－清晰的 1080p 源';

  @override
  String get shaderStyleDeblurSoft => '消除模糊—模糊/柔和源';

  @override
  String get shaderStyleDenoiseGrainy => '降噪——顆粒感/壓縮感';

  @override
  String get shaderTierMidLight => '中階顯示卡－輕巧流暢';

  @override
  String get shaderTierHighHeavy => '高階GPU－更重，更銳利';

  @override
  String get closeConfirmDoubleBackLabel => '返回 — 按兩次返回鍵退出';

  @override
  String get closeConfirmAskLabel => '最後確認——離開前請再詢問';

  @override
  String get closeConfirmExitImmediatelyLabel => '直接關閉－立即出口';

  @override
  String get danmakuComments => '彈幕評論';

  @override
  String get danmakuCommentsSubtitle => '在影片上捲動的評論。預設關閉；兒童資料或無痕模式下永不顯示。';

  @override
  String get danmakuCommentsUnavailableSubtitle => '兒童資料、無痕模式或您的資料載入之前無法使用。';

  @override
  String get danmakuNoSourceSubtitle => '尚無可用的評論來源，因此無法開啟彈幕。';

  @override
  String get bufferSectionPrefetch => '預讀取與預快取';

  @override
  String nextUpHeader(int seconds) {
    return '即將播放 · $seconds秒';
  }

  @override
  String nextUpEpisodePrefix(String number) {
    return '第$number集';
  }

  @override
  String get nextEpisodeCountdown => '下一集倒數時間';

  @override
  String get showNextEpisodePopup => '顯示下一集彈窗';

  @override
  String remainingMinutesLeft(int minutes) {
    return '剩餘 $minutes 分鐘';
  }

  @override
  String remainingHoursMinutesLeft(int hours, int minutes) {
    return '剩餘 $hours 小時 $minutes 分鐘';
  }

  @override
  String remainingHoursLeft(int hours) {
    return '剩餘 $hours 小時';
  }

  @override
  String continueSeasonEpisode(int season, String episode) {
    return '第$season季 第$episode集';
  }

  @override
  String get suggestedRepositories => '推薦倉庫';

  @override
  String get suggestedRepoAlreadyAdded => '已新增';

  @override
  String get suggestedRepoContainsNsfw => '包含18+';

  @override
  String get suggestedRepoNsfwUnmarked => '18+未標記';

  @override
  String get suggestedKindStreaming => '串流';

  @override
  String get suggestedKindManga => '漫畫';

  @override
  String get suggestedKindNovel => '小說';

  @override
  String get suggestedGroupIndonesia => '印尼語';

  @override
  String get suggestedGroupArabic => '阿拉伯語';

  @override
  String get suggestedGroupFrench => '法語';

  @override
  String get suggestedGroupItalian => '義大利語';

  @override
  String get suggestedGroupGerman => '德語';

  @override
  String get suggestedGroupUkrainian => '烏克蘭語';

  @override
  String get suggestedGroupTurkish => '土耳其語';

  @override
  String get suggestedGroupPortuguese => '葡萄牙語';

  @override
  String get suggestedGroupSpanish => '西班牙語';

  @override
  String get suggestedGroupHindi => '印地語';

  @override
  String get suggestedGroupBengali => '孟加拉語';

  @override
  String get suggestedGroupNordic => '北歐';

  @override
  String get suggestedGroupGeneral => '通用';

  @override
  String get suggestedGroupSpecial => '特殊';

  @override
  String get suggestedAddons => '推薦外掛';

  @override
  String get suggestedStremioFunctionCatalog => '目錄';

  @override
  String get suggestedStremioFunctionStream => '串流';

  @override
  String get suggestedStremioFunctionSubtitles => '字幕';

  @override
  String get suggestedStremioFunctionMeta => '中繼資料';

  @override
  String get suggestedStremioConfigurable => '可設定';

  @override
  String get suggestedStremioFreemium => '免費增值';

  @override
  String get suggestedStremioPrivacyNote => '外掛會看到您的請求和 IP 位址。僅安裝您信任的外掛。';

  @override
  String get suggestedGroupVietnamese => '越南語';

  @override
  String get suggestedRepoCheckAvailability => '檢查可用性';

  @override
  String get suggestedRepoChecking => '檢查中…';

  @override
  String get suggestedRepoAvailable => '可用';

  @override
  String get suggestedRepoUnavailable => '不可用';

  @override
  String get suggestedRepoAvailabilityUnknown => '可用性未知';

  @override
  String get communityExtensionsTitle => '社群擴充功能';

  @override
  String get communityExtensionsUnverifiedNotice =>
      '未驗證：社群擴充功能未經 Hutatsu 檢查，絕不會自動安裝。僅下載並安裝你選擇的擴充功能，逐個進行。';

  @override
  String get communityExtensionUnverified => '未驗證';

  @override
  String get communityExtensionDownloadInstall => '下載並安裝';

  @override
  String communityExtensionConfirmTitle(String name) {
    return '安裝 $name？';
  }

  @override
  String get communityExtensionConfirmBody =>
      '此社群擴充功能未經驗證。Hutatsu 僅檢查了其套件雜湊、簽署一致性和基本掃描。僅當你信任其來源儲存庫時才繼續。';

  @override
  String get communityCatalogFailed => '無法載入社群目錄。';

  @override
  String get communityCatalogEmpty => '沒有可顯示的社群擴充功能。';

  @override
  String get communityCatalogHidden => '此個人檔案無法使用社群擴充功能。';

  @override
  String communityQuarantinedCount(int count) {
    return '$count 個在基本掃描後被隔離';
  }

  @override
  String communityHiddenNsfwCount(int count) {
    return '$count 個被 18+ 篩選器隱藏';
  }

  @override
  String get communityBlockScanPending => '等待基本掃描';

  @override
  String get communityBlockSignerChanged => '簽署金鑰已變更 — 已封鎖安裝';

  @override
  String get communityBlockSignerUnchecked => '尚未檢查簽署一致性';

  @override
  String get communityBlockHashMissing => '缺少套件雜湊 — 已封鎖安裝';

  @override
  String get communityBlockInstallerUnavailable => '安裝程式尚不可用';

  @override
  String get communityBlockNsfw => '被 18+ 篩選器隱藏';

  @override
  String get communityScanPassed => '基本掃描通過';

  @override
  String get communityHashPresent => '已列出雜湊';

  @override
  String get communitySignerConsistent => '簽署一致';

  @override
  String get nuvioPlugins => 'Nuvio 外掛';

  @override
  String get nuvioAddRepository => '新增儲存庫';

  @override
  String get nuvioRepositoryUrl => '儲存庫清單 URL';

  @override
  String get nuvioPrivacyNote =>
      'Nuvio 抓取器是第三方程式碼。它們僅在你開啟時執行，能看到你播放的標題，並可連線自己的伺服器。只啟用你信任的抓取器。';

  @override
  String get nuvioScrapersEnabled => '啟用 Nuvio 抓取器';

  @override
  String get nuvioNoRepositories => '尚無儲存庫。新增一個即可開始。';

  @override
  String get nuvioRepositoryAdded => '儲存庫已新增';

  @override
  String get nuvioRepositoryRemoved => '儲存庫已移除';

  @override
  String get nuvioRepositoryRefreshed => '儲存庫已重新整理';

  @override
  String get nuvioDisabledByRepository => '已被儲存庫停用';

  @override
  String get nuvioLimited => '受限';

  @override
  String get nuvioOwnSettingsUnsupported => '尚不支援自有設定';

  @override
  String get nuvioRequestFailed => 'Nuvio 請求失敗';

  @override
  String get nuvioInstallInvalidUrl => '請輸入公開的 https 資訊清單 URL。';

  @override
  String get nuvioInstallNoUsableScrapers => '該資訊清單未列出可用的擷取器。';

  @override
  String get nuvioInstallScraperDisabled => '此擷取器已被其存放庫停用。';

  @override
  String get nuvioInstallNotManifest => '該 URL 未傳回 Nuvio 外掛資訊清單。';

  @override
  String get nuvioInstallNotRepositoryManifest => '該 URL 不是 Nuvio 外掛存放庫資訊清單。';

  @override
  String get nuvioInstallStremioManifest =>
      '該 URL 不是 Nuvio 外掛存放庫資訊清單。Stremio 風格的附加元件資訊清單屬於 Stremio 附加元件。';

  @override
  String get nuvioInstallOnlyPublicHttps => '只能新增公開的 https URL。';

  @override
  String get nuvioInstallRateLimited => '主機正在限制請求速率。請稍後再試。';

  @override
  String get nuvioInstallTimedOut => '請求逾時。';

  @override
  String get nuvioInstallFileTooLarge => '該檔案太大。';

  @override
  String nuvioInstallHttpStatus(int status) {
    return '主機回應了 HTTP $status。';
  }

  @override
  String get nuvioInstallRequestFailed => '請求失敗。';

  @override
  String get nuvioInstallTooManyRedirects => '重新導向過多。';

  @override
  String get hayaseInstallNotIndex => '該URL未返回Hayase擴充功能索引。';

  @override
  String get hayaseInstallInvalidUrl => '請輸入公開https的Hayase索引URL。';

  @override
  String hayaseInstallNoSupportedFiltered(int count) {
    return '該索引未列出受支援的擴充功能（已過濾$count個：僅支援種子擴充功能；不支援NZB、字幕和WebSeed）。';
  }

  @override
  String get hayaseInstallNoSupported => '該索引未列出受支援的擴充功能。';

  @override
  String get hayaseInstallRefreshKept => '該索引無法重新整理；已保留已安裝的副本。';

  @override
  String get hayaseInstallRepositoryRemoved => '此儲存庫已被移除。';

  @override
  String get hayaseInstallExtensionGone => '此擴充功能已不在儲存庫中。';

  @override
  String get hayaseInstallFlaggedToggleOff => '此擴充功能標記為18+，且18+來源開關已關閉。';

  @override
  String get hayaseInstallCodeTooLarge => '擴充功能程式碼過大。';

  @override
  String get hayaseInstallNoSourceExport => '此擴充功能未匯出Hayase來源。';

  @override
  String get hayaseInstallOnlyPublicHttps => '只能新增公開的 https URL。';

  @override
  String get hayaseInstallRateLimited => '主機正在限制請求速率。請稍後再試。';

  @override
  String get hayaseInstallTimedOut => '請求逾時。';

  @override
  String get hayaseInstallFileTooLarge => '該檔案太大。';

  @override
  String hayaseInstallHttpStatus(int status) {
    return '主機回應了 HTTP $status。';
  }

  @override
  String get hayaseInstallRequestFailed => '請求失敗。';

  @override
  String get hayaseInstallTooManyRedirects => '重新導向過多。';

  @override
  String get seanimeInstallInvalidUrl => '請輸入公開 https 的市集或清單 URL。';

  @override
  String get seanimeInstallNotMarketplace => '該 URL 未傳回 Seanime 市集。';

  @override
  String seanimeInstallNoSupportedFiltered(int count) {
    return '該市集未列出受支援的擴充功能（已過濾 $count 個：僅支援線上串流和漫畫提供者）。';
  }

  @override
  String get seanimeInstallNoSupported => '該市集未列出受支援的擴充功能。';

  @override
  String get seanimeInstallNotManifest => '該 URL 未傳回 Seanime 擴充功能清單。';

  @override
  String get seanimeInstallManifestRefreshKept => '該清單無法重新整理；已保留已安裝的副本。';

  @override
  String get seanimeInstallMarketplaceRefreshKept => '該市集無法重新整理；已保留已安裝的副本。';

  @override
  String get seanimeInstallRepositoryRemoved => '此儲存庫已被移除。';

  @override
  String get seanimeInstallExtensionGone => '此擴充功能已不在儲存庫中。';

  @override
  String seanimeInstallUnsupportedLanguage(String detail) {
    return '不支援的擴充功能語言：$detail。';
  }

  @override
  String get seanimeInstallFlaggedToggleOff => '此擴充功能標記為18+，且18+來源開關已關閉。';

  @override
  String get seanimeInstallManifestNotJson => '擴充功能清單不是有效的 JSON。';

  @override
  String get seanimeInstallCodeTooLarge => '擴充功能程式碼過大。';

  @override
  String seanimeInstallUnsupportedType(String detail) {
    return '不支援的 Seanime 擴充功能類型：$detail。僅支援線上串流和漫畫提供者。';
  }

  @override
  String get seanimeInstallUnsupportedTypeUnknown => '不支援的 Seanime 擴充功能類型。';

  @override
  String get seanimeInstallManifestTypeMismatch => '擴充功能清單類型與其市集項目不符。';

  @override
  String get seanimeInstallManifestNoId => '擴充功能清單沒有 id。';

  @override
  String get seanimeInstallManifestIdMismatch => '擴充功能清單 id 與其市集項目不符。';

  @override
  String get seanimeInstallManifestNoCode => '擴充功能清單不包含程式碼。';

  @override
  String get seanimeInstallCodeUrlNotPublicHttps =>
      '擴充功能程式碼 URL 不是公開 https URL。';

  @override
  String get seanimeInstallOnlyPublicHttps => '只能新增公開的 https URL。';

  @override
  String get seanimeInstallRateLimited => '主機正在限制請求速率。請稍後再試。';

  @override
  String get seanimeInstallTimedOut => '請求逾時。';

  @override
  String get seanimeInstallFileTooLarge => '該檔案太大。';

  @override
  String seanimeInstallHttpStatus(int status) {
    return '主機回應了 HTTP $status。';
  }

  @override
  String get seanimeInstallRequestFailed => '請求失敗。';

  @override
  String get seanimeInstallTooManyRedirects => '重新導向過多。';

  @override
  String get shosetsuInstallInvalidUrl => '請輸入公開 https 的 Shosetsu 儲存庫 URL。';

  @override
  String get shosetsuInstallNoUsable => '該儲存庫未列出可用的 Shosetsu 擴充功能。';

  @override
  String get shosetsuInstallRefreshKept => '該儲存庫無法重新整理；已保留已安裝的副本。';

  @override
  String get shosetsuInstallRepositoryRemoved => '此儲存庫已被移除。';

  @override
  String get shosetsuInstallExtensionGone => '此擴充功能已不在儲存庫中。';

  @override
  String shosetsuInstallLibraryVersionUnsupported(
    String version,
    String supported,
  ) {
    return '此擴充功能需要 Shosetsu 程式庫 $version；此主機支援 $supported。';
  }

  @override
  String get shosetsuInstallFlaggedToggleOff => '此擴充功能標記為18+，且18+來源開關已關閉。';

  @override
  String get shosetsuInstallExtensionHashMismatch => '下載的擴充功能與其宣告的雜湊不符。';

  @override
  String get shosetsuInstallLibraryHashMismatch => '下載的程式庫與其宣告的雜湊不符。';

  @override
  String get shosetsuInstallNoUsableDownloadUrl => '此擴充功能沒有可用的下載 URL。';

  @override
  String get shosetsuInstallNoHeader => '此擴充功能沒有 Shosetsu 標頭。';

  @override
  String get shosetsuInstallHeaderIncomplete => '擴充功能標頭未宣告其 id、版本和程式庫版本。';

  @override
  String get shosetsuInstallHeaderIdMismatch => '擴充功能標頭 id 與索引不符。';

  @override
  String get shosetsuInstallHeaderVersionMismatch => '擴充功能標頭版本與索引不符。';

  @override
  String get shosetsuInstallHeaderLibraryVersionMismatch => '擴充功能標頭程式庫版本與索引不符。';

  @override
  String shosetsuInstallMissingLibrary(String detail) {
    return 'MissingExtensionLibrary: $detail';
  }

  @override
  String get shosetsuInstallNotIndex => '該 URL 未傳回 Shosetsu 儲存庫索引。';

  @override
  String get shosetsuInstallOnlyPublicHttps => '只能新增公開的 https URL。';

  @override
  String get shosetsuInstallRateLimited => '主機正在限制請求速率。請稍後再試。';

  @override
  String get shosetsuInstallTimedOut => '請求逾時。';

  @override
  String get shosetsuInstallFileTooLarge => '該檔案太大。';

  @override
  String shosetsuInstallHttpStatus(int status) {
    return '主機回應了 HTTP $status。';
  }

  @override
  String get shosetsuInstallRequestFailed => '請求失敗。';

  @override
  String get shosetsuInstallTooManyRedirects => '重新導向過多。';

  @override
  String nuvioScrapersCount(int count) {
    return '$count 個抓取器';
  }

  @override
  String get stremioDirectoryTitle => '外掛目錄';

  @override
  String get stremioDirectoryBrowse => '瀏覽外掛目錄';

  @override
  String get stremioDirectoryNote =>
      '可搜尋的已記錄外掛列表。在您點按某個外掛或其檢查按鈕之前，不會安裝或擷取任何內容。標記為疑似的徽章僅來自名稱，未經驗證。';

  @override
  String get stremioDirectorySearchHint => '搜尋名稱或主機';

  @override
  String stremioDirectoryCount(int count) {
    return '$count 個外掛';
  }

  @override
  String get stremioDirectoryEmpty => '外掛目錄為空。';

  @override
  String get stremioDirectoryNoResults => '沒有外掛與您的搜尋或篩選相符。';

  @override
  String get stremioDirectoryLoadFailed => '無法載入外掛目錄。透過 URL 新增外掛仍然可用。';

  @override
  String get stremioDirectoryChipIndonesia => '印尼（根據名稱）';

  @override
  String get stremioDirectoryChipSubtitles => '字幕（根據名稱）';

  @override
  String get stremioDirectoryBadgeRecommended => '推薦';

  @override
  String get stremioDirectoryBadgeAdult => '18+';

  @override
  String get stremioDirectoryBadgeAdultSuspected => '18+（疑似）';

  @override
  String get stremioDirectoryBadgeP2p => 'P2P';

  @override
  String get stremioDirectoryBadgeP2pSuspected => 'P2P（疑似）';

  @override
  String get stremioDirectoryBadgeConfig => '需要設定';

  @override
  String get stremioDirectoryBadgeConfigSuspected => '需要設定（疑似）';

  @override
  String get stremioDirectoryBadgeOutdated => '已過時（根據名稱）';

  @override
  String get stremioDirectoryCheck => '檢查';

  @override
  String get stremioDirectoryPlaceholderTitle => '預留位置設定';

  @override
  String get stremioDirectoryPlaceholderBody =>
      '此外掛的記錄 URL 包含空的預留位置設定，因此在您在其自己的設定頁面中設定之前可能無法運作。仍要安裝嗎？';

  @override
  String get stremioDirectoryInstallAnyway => '仍要安裝';

  @override
  String get suggestedKindAnimeManga => '動漫與漫畫';

  @override
  String get seanimeExtensions => 'Seanime 擴充功能';

  @override
  String get seanimeAddMarketplace => '新增市集';

  @override
  String get seanimeMarketplaceUrl => '市集或清單 URL';

  @override
  String get seanimePrivacyNote =>
      'Seanime 擴充功能是第三方程式碼。僅支援線上串流與漫畫提供者；種子、插件與自訂來源條目會被過濾。擴充功能僅在您開啟時執行，會看到您搜尋、播放或閱讀的標題，並可聯絡其自己的伺服器。18+ 內容並不總是標明。僅啟用您信任的擴充功能。';

  @override
  String get seanimeExtensionsEnabled => '啟用 Seanime 擴充功能';

  @override
  String get seanimeNoRepositories => '尚無市集。新增一個以開始。';

  @override
  String get seanimeRepositoryAdded => '市集已新增';

  @override
  String get seanimeRepositoryRemoved => '市集已移除';

  @override
  String get seanimeRepositoryRefreshed => '市集已重新整理';

  @override
  String get seanimeRequestFailed => 'Seanime 請求失敗';

  @override
  String seanimeExtensionsCount(int count) {
    return '$count 個擴充功能';
  }

  @override
  String seanimeFilteredCount(int count) {
    return '$count 個不受支援（種子/插件/自訂來源）';
  }

  @override
  String seanimeHiddenNsfwCount(int count) {
    return '$count 個已隱藏（18+ 開關關閉）';
  }

  @override
  String get seanimeOnlineStream => '線上串流';

  @override
  String get seanimeConfigure => '設定擴充功能';

  @override
  String get seanimeNeedsConfig => '需要設定';

  @override
  String get seanimeUnsupportedLanguage => '不支援的語言';

  @override
  String get shosetsuExtensions => 'Shosetsu 擴充功能';

  @override
  String get shosetsuAddRepository => '新增儲存庫';

  @override
  String get shosetsuRepositoryUrl => '儲存庫基礎 URL';

  @override
  String get shosetsuPrivacyNote =>
      'Shosetsu 擴充功能是第三方 Lua 程式碼。擴充功能僅在你開啟時執行，會看到你瀏覽和閱讀的小說，並可聯絡其自己的伺服器。Shosetsu 儲存庫不標記 18+ 內容，有些擴充功能沒有可驗證的完整性雜湊。只啟用你信任的擴充功能。';

  @override
  String get shosetsuExtensionsEnabled => '啟用 Shosetsu 擴充功能';

  @override
  String get shosetsuNoRepositories => '尚無儲存庫。新增一個開始使用。';

  @override
  String get shosetsuRepositoryAdded => '儲存庫已新增';

  @override
  String get shosetsuRepositoryRemoved => '儲存庫已移除';

  @override
  String get shosetsuRepositoryRefreshed => '儲存庫已重新整理';

  @override
  String get shosetsuRequestFailed => 'Shosetsu 請求失敗';

  @override
  String shosetsuExtensionsCount(int count) {
    return '$count 個擴充功能';
  }

  @override
  String shosetsuHiddenNsfwCount(int count) {
    return '$count 個已隱藏（18+ 開關關閉）';
  }

  @override
  String get shosetsuConfigure => '設定擴充功能';

  @override
  String get shosetsuNeedsConfig => '有設定';

  @override
  String shosetsuUnsupportedLibVer(String libVer) {
    return '需要 Shosetsu 函式庫 $libVer';
  }

  @override
  String get shosetsuStaleIndex => '顯示已儲存索引 — 無法重新整理';

  @override
  String get dexTrustTitle => '驗證擴充功能';

  @override
  String dexTrustFirstInstall(String name) {
    return '$name 從未在此裝置上驗證過。其儲存庫未宣告可核對的簽署者或雜湊，因此安裝時會記錄其指紋，今後的變更將被詢問。';
  }

  @override
  String dexTrustSignerChanged(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name 現在的簽署者與您之前接受的不同（版本 $oldVersion 到 $newVersion）。僅當您預期發行者變更時才繼續。';
  }

  @override
  String dexTrustSignerMissing(String name) {
    return '無法讀取 $name 的簽署者，因此無法證明與您接受的版本連續。';
  }

  @override
  String dexTrustUnsignedUpdate(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name 沒有可核對的簽署者，且其檔案在此次更新中已變更（版本 $oldVersion 到 $newVersion）。接受將記錄新指紋。';
  }

  @override
  String dexTrustHashChangedUpdate(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name 在此次更新中已變更（版本 $oldVersion 到 $newVersion）。其儲存庫無法證明新檔案，接受將記錄新指紋。';
  }

  @override
  String dexTrustLegacy(String name) {
    return '$name 在驗證功能存在之前已安裝，且從未在此裝置上驗證。在您在此接受之前不會載入。';
  }

  @override
  String dexTrustHashMismatch(String name) {
    return '此裝置上 $name 的檔案與您接受的指紋不再匹配。在您在此接受變更後的檔案之前不會載入。';
  }

  @override
  String get dexTrustFullAccess => '擴充功能在應用程式內以完全存取權限執行。驗證僅證明連續性，並不證明擴充功能是好的。';

  @override
  String get dexTrustPermissions => '宣告的權限：';

  @override
  String get dexTrustNoPermissions => '無法讀取此擴充功能宣告的權限。';

  @override
  String dexTrustFileHash(String hash) {
    return '檔案指紋：$hash';
  }

  @override
  String dexTrustSigner(String hash) {
    return '簽署者指紋：$hash';
  }

  @override
  String dexTrustRepo(String repo) {
    return '儲存庫：$repo';
  }

  @override
  String get dexTrustAccept => '信任並安裝';

  @override
  String get dexTrustRefusedHash => '已阻止：下載的檔案與儲存庫宣告的指紋不匹配。';

  @override
  String get dexTrustRefusedSigner => '已阻止：此擴充功能並非由儲存庫宣告的簽署者簽署。';

  @override
  String get dexTrustRefusedDowngrade => '已阻止：不允許將擴充功能降級到舊版本。';

  @override
  String get dexTrustRefusedUnreadable => '已阻止：無法讀取或驗證擴充功能檔案。';

  @override
  String get dexTrustRefusedGeneric => '已被擴充功能信任門阻止。已保留之前的版本。';

  @override
  String get dexQuarantineTitle => '需要驗證的擴充功能';

  @override
  String get dexQuarantineBody => '這些擴充功能在此裝置上，但在您逐一驗證之前不會載入。';

  @override
  String get dexQuarantineVerify => '驗證';

  @override
  String get dexVerifying => '正在驗證擴充功能…';

  @override
  String get dexTrustUpdateDeferred => '某些擴充功能更新在安裝前需要您在「來源」中驗證。';

  @override
  String get dexQuarantineReasonLegacy => '在驗證功能出現之前安裝；在您接受之前不會載入。';

  @override
  String get dexQuarantineReasonHashMismatch => '檔案在您接受後已變更；在您接受變更之前不會載入。';

  @override
  String get dexQuarantineReasonSignerChanged => '由與您接受的不同的簽署者簽署；在您接受之前不會載入。';

  @override
  String get dexQuarantineReasonSignerMissing =>
      '無法讀取其簽署者，因此無法證明連續性；在您接受之前不會載入。';

  @override
  String get dexQuarantineReasonUnreadable =>
      '此檔案無法讀取或驗證，因此無法載入。請解除安裝後從其儲存庫重新安裝。';

  @override
  String get dexQuarantineReasonCorrupt => '無法讀取驗證記錄；在您再次接受之前不會載入。';

  @override
  String get indexCacheStale => '正在顯示已儲存副本 — 無法重新整理';

  @override
  String get updateCheckUnknown => '無法檢查更新 — 正在顯示已儲存資訊';

  @override
  String get stremioBadgeConfigurationRequired => '需要設定';

  @override
  String get kotatsu => 'Kotatsu';

  @override
  String get addKotatsuRepo => '新增 Kotatsu 儲存庫';

  @override
  String get pasteRepoBaseUrlKotatsu =>
      '貼上儲存庫的基礎 URL，應用程式會自行找到其 index.min.json。直接指向 index.min.json 的連結也可以。';

  @override
  String get kotatsuUnsupportedRepo =>
      '不支援的 Kotatsu 儲存庫格式。僅支援經典外掛 JAR 索引（包含外掛條目的 index.min.json）。';

  @override
  String get kotatsuRepoLoadFailed => '無法載入此儲存庫。';

  @override
  String get kotatsuInstallFailed => '無法安裝此外掛。已保留先前的版本。';

  @override
  String kotatsuInstalledSources(int n) {
    return '外掛已安裝：$n 個來源。在「已安裝」中啟用你需要的來源。';
  }

  @override
  String kotatsuEntrySummary(String version, int manga, int novel) {
    return 'v$version · $manga 個漫畫來源 · $novel 個小說（略過）';
  }

  @override
  String get kotatsuNoRepos => '尚未新增 Kotatsu 儲存庫。\n點按「新增 Kotatsu 儲存庫」來新增。';

  @override
  String get kotatsuNoInstalled => '未安裝 Kotatsu 來源。';

  @override
  String get hayaseExtensions => 'Hayase 擴充功能';

  @override
  String get hayaseAddIndex => '新增索引';

  @override
  String get hayaseIndexUrl => 'Hayase 索引 URL';

  @override
  String get hayasePrivacyNote =>
      'Hayase 擴充功能是尋找種子發布的第三方程式碼。僅支援種子擴充功能；NZB、字幕和 WebSeed 項目會被過濾。擴充功能僅在您開啟時執行，會看到您搜尋和播放的標題，並可聯絡其自己的伺服器。種子播放是點對點的，需要先接受隱私警告。18+ 內容並不總是標明。僅啟用您信任的擴充功能。';

  @override
  String get hayaseExtensionsEnabled => '啟用 Hayase 擴充功能';

  @override
  String get hayaseNoRepositories => '尚無索引。新增一個即可開始。';

  @override
  String get hayaseRepositoryAdded => '索引已新增';

  @override
  String get hayaseRepositoryRemoved => '索引已移除';

  @override
  String get hayaseRepositoryRefreshed => '索引已重新整理';

  @override
  String get hayaseRequestFailed => 'Hayase 請求失敗';

  @override
  String hayaseExtensionsCount(int count) {
    return '$count 個擴充功能';
  }

  @override
  String hayaseFilteredCount(int count) {
    return '$count 個不受支援（NZB/字幕/WebSeed）';
  }

  @override
  String hayaseHiddenNsfwCount(int count) {
    return '$count 個已隱藏（18+ 開關關閉）';
  }

  @override
  String get hayaseAndroidOnly =>
      '種子播放和下載需要 Android 種子引擎，而此平台沒有。可以在此管理索引和擴充功能，但 Hayase 來源不會在此裝置上出現或播放。';

  @override
  String hayaseCredentialOptions(int count) {
    return '已忽略 $count 個憑據選項';
  }

  @override
  String get torrentPrivacyTitle => '點對點隱私';

  @override
  String get torrentPrivacyBody =>
      '種子會直接與其他人（對等節點）連線。您的 IP 位址將對對等節點、追蹤器和 DHT 可見，並且在種子播放或下載期間，您的裝置會上傳資料塊。停止播放、暫停或取消下載、關閉點對點連線或切換個人資料都會關閉連線；之後不會在背景繼續做種。因關閉應用程式而中斷的下載只會為允許點對點連線的同一個人資料恢復，已暫停的下載絕不會自行恢復。您的網路和當地法律是否允許使用種子，由您負責。允許此個人資料使用點對點連線嗎？';

  @override
  String get torrentPrivacyAllow => '允許點對點';

  @override
  String get torrentPrivacyDecline => '暫不';

  @override
  String get torrentPrivacyAllowed => '此個人資料已允許點對點';

  @override
  String get torrentPrivacyOff => '此個人資料已關閉點對點';

  @override
  String get torrentClearCache => '清除種子快取';

  @override
  String get torrentCacheCleared => '種子快取已清除';

  @override
  String get suggestedKindMusic => '音樂';

  @override
  String get echoExtensions => 'Echo 擴充功能';

  @override
  String get echoMusicExtensions => '音樂擴充功能';

  @override
  String get echoMusicExtensionsAndroidOnly => '音樂擴充功能（僅 Android）';

  @override
  String get echoAddIndex => '新增索引';

  @override
  String get echoIndexUrl => 'Echo 索引 URL';

  @override
  String get echoPrivacyNote =>
      'Echo 擴充功能是具有完整應用程式存取權的第三方 Android 程式碼。僅支援音樂擴充功能；歌詞、追蹤器、下載器與非音樂項目會被篩除。擴充功能僅在您開啟並確認信任後下載，並能看到您搜尋和播放的曲目。不會進行登入，也不會向擴充功能提供憑證，因此需要帳戶的擴充功能可能無法播放。18+ 內容並非總是標明。僅啟用您信任的擴充功能。 也支援歌詞擴充功能；點按「歌詞」會將正在播放的曲目傳送到你啟用的歌詞擴充功能。';

  @override
  String get echoExtensionsEnabled => '啟用 Echo 擴充功能';

  @override
  String get echoNoRepositories => '尚無索引。新增一個開始使用。';

  @override
  String get echoRepositoryAdded => '已新增索引';

  @override
  String get repositoryAlreadyInProfile => '此儲存庫已在您的個人資料中。';

  @override
  String get removeRepositoryLastOwner =>
      '這是使用此儲存庫的最後一個個人資料，因此它將從此裝置中刪除，其已安裝的擴充功能也將被解除安裝。';

  @override
  String get removeRepositoryOtherProfilesKeep =>
      '其他個人資料仍在使用此儲存庫，因此它及其已安裝的擴充功能將保留在此裝置上供他們使用。';

  @override
  String get echoRepositoryRemoved => '已刪除索引';

  @override
  String get echoRepositoryRefreshed => '已重新整理索引';

  @override
  String get echoRequestFailed => 'Echo 請求失敗';

  @override
  String get stremioRequestFailed => 'Stremio 請求失敗';

  @override
  String echoExtensionsCount(int count) {
    return '$count 個擴充功能';
  }

  @override
  String echoFilteredCount(int count) {
    return '$count 個不受支援（追蹤器/其他/非音樂）';
  }

  @override
  String echoHiddenNsfwCount(int count) {
    return '$count 個已隱藏（18+ 開關關閉）';
  }

  @override
  String get echoAndroidOnly =>
      'Echo 擴充功能是 Android 程式碼，無法在此平台上執行。可以在此管理索引，但擴充功能不會在此裝置上安裝或播放。';

  @override
  String get echoSearchTracks => '搜尋曲目';

  @override
  String get echoLyrics => '歌詞';

  @override
  String get echoLyricsLoading => '正在載入歌詞…';

  @override
  String get echoLyricsNone => '找不到這首歌的歌詞。';

  @override
  String get echoSearchHint => '歌曲或藝人';

  @override
  String get echoNoTracks => '尚無曲目。使用已啟用的擴充功能搜尋。';

  @override
  String get echoNoActiveExtensions => '沒有已啟用的 Echo 擴充功能。在下方新增索引並開啟一個。';

  @override
  String get echoInstalled => '已安裝';

  @override
  String get echoUpdateExtension => '更新擴充功能';

  @override
  String get echoBrowseCatalog => '瀏覽目錄';

  @override
  String get echoCatalogUnavailable => '此個人檔案無法使用目錄。';

  @override
  String get echoCatalogUnsupported => '此擴充功能沒有可瀏覽的目錄。';

  @override
  String get echoCatalogEmpty => '這裡還沒有內容。';

  @override
  String get echoPlayAll => '全部播放';

  @override
  String get echoRadio => '電台';

  @override
  String get echoKindTrack => '歌曲';

  @override
  String get echoKindAlbum => '專輯';

  @override
  String get echoKindArtist => '藝人';

  @override
  String get echoKindPlaylist => '播放清單';

  @override
  String get echoLibrary => '音樂庫';

  @override
  String get echoFavorites => '收藏';

  @override
  String get echoPlaylists => '播放清單';

  @override
  String get echoHistory => '播放紀錄';

  @override
  String get echoNoFavorites => '尚無收藏。點按歌曲上的愛心。';

  @override
  String get echoNoPlaylists => '尚無播放清單。';

  @override
  String get echoNoHistory => '尚未播放任何內容。';

  @override
  String get echoCreatePlaylist => '新增播放清單';

  @override
  String get echoPlaylistName => '播放清單名稱';

  @override
  String get echoAddToPlaylist => '加入播放清單';

  @override
  String get echoPlayNext => '下一首播放';

  @override
  String get echoAddToQueue => '加入佇列';

  @override
  String get echoQueue => '佇列';

  @override
  String get echoShuffle => '隨機播放';

  @override
  String get echoRepeatOff => '關閉重複';

  @override
  String get echoRepeatAll => '重複全部';

  @override
  String get echoRepeatOne => '單曲循環';

  @override
  String get echoClearHistory => '清除紀錄';

  @override
  String get echoClearUpcoming => '清除後續佇列';

  @override
  String get echoRemoveFromQueue => '從佇列移除';

  @override
  String get echoDeletePlaylist => '刪除播放清單';

  @override
  String get echoRenamePlaylist => '重新命名播放清單';

  @override
  String get echoAddFavorite => '加入收藏';

  @override
  String get echoRemoveFavorite => '從收藏移除';

  @override
  String get echoLibraryIncognito => '無痕模式已開啟：不記錄播放紀錄，音樂庫儲存會被捨棄。';

  @override
  String get echoLibrarySaveFailed => '無法儲存到音樂庫。';

  @override
  String get echoRemoveFromPlaylist => '從播放清單移除';

  @override
  String get echoNowPlaying => '正在播放';

  @override
  String get echoOpenPlayer => '開啟播放器';

  @override
  String get echoResolving => '正在載入歌曲…';

  @override
  String get echoPlaybackError => '無法播放這首歌曲。';

  @override
  String get echoSeekBack => '倒退10秒';

  @override
  String get echoSeekForward => '快進10秒';

  @override
  String get echoLyricsNotFound => '未找到此曲目的同步歌詞。';

  @override
  String get echoLyricsRateLimited => '歌詞查找受到速率限制。請稍後再試。';

  @override
  String get echoLyricsUnavailable => '歌詞暫時不可用。';

  @override
  String get echoLyricsKaraoke => '卡拉OK';

  @override
  String get echoVisualizer => '視覺化';

  @override
  String get echoSmartQueue => '智慧佇列';

  @override
  String get echoUpNext => '接下來播放';

  @override
  String get echoPreviouslyPlayed => '之前播放';

  @override
  String get echoMoveUp => '上移';

  @override
  String get echoMoveDown => '下移';

  @override
  String get echoCurrentTrack => '目前曲目';

  @override
  String echoQueuePosition(int current, int total) {
    return '第$current首，共$total首';
  }

  @override
  String get echoPrevious => '上一首';

  @override
  String get echoStop => '停止';

  @override
  String get statistics => '統計';

  @override
  String get statisticsSubtitle => '你的本地 Wrapped';

  @override
  String statsSinceRecording(String date) {
    return '自 $date 開始記錄以來';
  }

  @override
  String get statsLocalOnly => '僅儲存在此裝置上。不會傳送或同步任何資料。';

  @override
  String get statsPeriodMonth => '本月';

  @override
  String get statsPeriodYear => '本年';

  @override
  String get statsPeriodAll => '全部';

  @override
  String get statsRecordedTime => '記錄時間';

  @override
  String get statsEstimatedTime => '估計時間';

  @override
  String get statsUnknownDuration => '已完成，時長未知';

  @override
  String statsEpisodesFinished(int count) {
    return '已完成集數：$count';
  }

  @override
  String statsChaptersFinished(int count) {
    return '已完成章節：$count';
  }

  @override
  String statsPagesRead(int count) {
    return '已讀頁數：$count';
  }

  @override
  String statsCurrentStreak(int count) {
    return '目前連續天數：$count';
  }

  @override
  String statsLongestStreak(int count) {
    return '最長連續天數：$count';
  }

  @override
  String get statsTopGenre => '最常看的類型';

  @override
  String statsGenreCoverage(int percent) {
    return '$percent% 的記錄時間有類型資訊';
  }

  @override
  String get statsTopFormat => '最常看的形式';

  @override
  String get statsTopTitle => '最常看的作品';

  @override
  String get statsNoGenreData => '尚不清楚';

  @override
  String get statsEmpty => '尚無記錄。觀看或閱讀後會顯示在這裡。';

  @override
  String get statsEmptyPeriod => '此期間沒有記錄。';

  @override
  String get statsLegacyTitle => '此裝置上的歷史';

  @override
  String statsLegacyBody(int watch, int read) {
    return '歷史中有 $watch 部看過的和 $read 部讀過的作品，包括開始記錄之前的作品。過去的時間無法重建，因此不計入上面的數字。';
  }

  @override
  String get statsDownloadsDeferred => '下載尚未包含：它們屬於整個裝置，而非單一資料。';

  @override
  String get statsShareWrapped => '分享 Wrapped';

  @override
  String get statsWrappedTitle => '我的 Hutatsu Wrapped';

  @override
  String statsInvalidEntries(int count) {
    return '跳過了 $count 條無法讀取的記錄。';
  }

  @override
  String statsDurationSeconds(int count) {
    return '$count 秒';
  }

  @override
  String statsDurationMinutes(int count) {
    return '$count 分鐘';
  }

  @override
  String statsDurationHoursMinutes(int hours, int minutes) {
    return '$hours 小時 $minutes 分鐘';
  }

  @override
  String get statsRecordedCaveat =>
      '記錄時間按內容秒數計算：2倍速以內全額計算，更快的播放最多按真實時間的兩倍計算（所有標題合計），拖動進度不計算。漫畫時間按每頁20秒估算，合計每兩秒最多計算一頁。';

  @override
  String get statsSharePeriodMonth => '週期：本月';

  @override
  String get statsSharePeriodYear => '週期：今年';

  @override
  String get statsSharePeriodAll => '週期：全部記錄時間';

  @override
  String statsCurrentStreakAllTime(int count) {
    return '目前連續記錄，全時段（天）：$count';
  }

  @override
  String statsLongestStreakAllTime(int count) {
    return '最長連續記錄，全時段（天）：$count';
  }

  @override
  String get smartDownloads => '智慧下載';

  @override
  String get smartDownloadsSubtitle => '自動準備你追蹤作品的下一集或下一章，僅限此個人資料。';

  @override
  String smartNextCount(int count) {
    return '保留接下來 $count 個';
  }

  @override
  String get smartWifiOnly => '僅 Wi-Fi';

  @override
  String get smartWifiOnlySubtitle => '智慧下載僅在非計費網路上開始。網路變化時不會停止正在進行的下載。';

  @override
  String get smartStorageCap => '智慧儲存上限';

  @override
  String get smartNoCap => '無上限';

  @override
  String smartCapGb(int gb) {
    return '$gb GB';
  }

  @override
  String smartPoolUsage(String used, String cap) {
    return '智慧下載：$cap 中的 $used（不計手動下載）';
  }

  @override
  String smartPoolUsageNoCap(String used) {
    return '智慧下載：$used（不計手動下載）';
  }

  @override
  String get smartDeleteFinished => '看完後刪除';

  @override
  String get smartDeleteFinishedSubtitle => '看完後刪除智慧下載。釘選和手動下載永不自動刪除。';

  @override
  String get smartWaitingWifi => '等待 Wi-Fi';

  @override
  String get smartStorageFull => '智慧儲存已滿——請手動刪除或提高上限。手動下載仍可使用。';

  @override
  String get smartUnknownSize =>
      '部分智慧下載大小未知（自訂資料夾），在大小確定前暫停新的智慧下載。 刪除大小未知的下載即可解除暫停。';

  @override
  String get smartBudget => '下載儲存預算';

  @override
  String smartBudgetUsage(String used, String budget, String remaining) {
    return '全部下載：$used / $budget（剩餘 $remaining，手動下載也計入）';
  }

  @override
  String smartBudgetUsageNoLimit(String used) {
    return '全部下載：$used（手動下載也計入）';
  }

  @override
  String smartBudgetUnknown(int count) {
    return '$count 個大小未知';
  }

  @override
  String get smartBudgetExceeded =>
      '已達到下載預算——智慧下載已暫停。請自行刪除或提高預算；不會自動刪除任何檔案。手動下載仍可使用。';

  @override
  String get smartBudgetUnknownSize =>
      '部分下載大小未知，在大小確定或關閉預算前智慧下載暫停。手動下載仍可使用。 刪除大小未知的下載即可解除暫停。';

  @override
  String get smartCapCorrupt =>
      '無法讀取已儲存的智慧儲存上限，智慧下載因此暫停。使用 − / + 按鈕設定新上限或將其關閉。手動下載仍可使用。';

  @override
  String get smartBudgetCorrupt =>
      '無法讀取已儲存的下載預算，智慧下載因此暫停。使用 − / + 按鈕設定新預算或將其關閉。手動下載仍可使用。';

  @override
  String get smartLimitsNote =>
      '應用程式開啟時運行。章節在前景逐個下載。Torrent 和 DASH 與手動下載遵循相同限制。';

  @override
  String get smartPin => '釘選（保留）';

  @override
  String get smartUnpin => '取消釘選';

  @override
  String get transferTitle => '轉移到另一台裝置';

  @override
  String get transferSubtitle => '透過家庭 Wi-Fi 轉移媒體庫、歷史和個人資料';

  @override
  String get transferReceiveHere => '在此裝置上接收';

  @override
  String get transferSendFromHere => '從此裝置傳送';

  @override
  String get transferSendToDevice => '傳送到顯示 QR 碼的裝置';

  @override
  String get transferReceiveFromDevice => '從顯示 QR 碼的裝置接收';

  @override
  String get transferChooseProfile => '要傳送的個人資料';

  @override
  String get transferSourcesNote => '擴充功能和來源不會轉移。請在新裝置上重新安裝。登入和權杖永不轉移。';

  @override
  String get transferIncognitoNote => '無痕模式已開啟。如果繼續，現有的歷史仍會被傳送。';

  @override
  String get transferScanQr => '掃描 QR 碼';

  @override
  String get transferShowQrHint => '在另一台裝置上開啟「轉移到另一台裝置」並掃描此碼。';

  @override
  String transferExpiresIn(int seconds) {
    return '代碼將在 $seconds 秒後過期';
  }

  @override
  String get transferWaiting => '正在等待另一台裝置…';

  @override
  String get transferSasTitle => '核對代碼';

  @override
  String transferSasBody(String peer) {
    return '兩台裝置必須顯示相同的代碼。已連接到 $peer。';
  }

  @override
  String get transferSasMatch => '代碼一致';

  @override
  String get transferSasReject => '代碼不一致';

  @override
  String get transferPreviewTitle => '轉移前預覽';

  @override
  String transferPreviewNew(int count) {
    return '$count 個新項目';
  }

  @override
  String transferPreviewUpdated(int count) {
    return '$count 個被更新的歷史更新';
  }

  @override
  String transferPreviewExisting(int count) {
    return '$count 個已在此處';
  }

  @override
  String transferPreviewConflicts(int count) {
    return '$count 個衝突保持此處原樣';
  }

  @override
  String transferPreviewRejected(int count) {
    return '$count 個項目被拒絕';
  }

  @override
  String transferPreviewSettings(int count) {
    return '$count 項設定不同';
  }

  @override
  String get transferApplySettings => '同時套用不同的設定';

  @override
  String get transferTargetProfile => '將項目放入個人資料';

  @override
  String transferCreateProfile(String name) {
    return '建立個人資料 $name';
  }

  @override
  String get transferProfileNoPin => '轉移的個人資料到達時沒有 PIN。如需要，請在此裝置上重新鎖定。';

  @override
  String get transferCommit => '將項目轉移到此處';

  @override
  String get transferCancel => '取消';

  @override
  String transferWorking(int done, int total) {
    return '正在轉移… $done/$total';
  }

  @override
  String get transferDone => '完成。項目已合併；此處未刪除任何內容。';

  @override
  String get transferDoneAlready => '此前已轉移。沒有任何內容被套用兩次。';

  @override
  String get transferFailed => '轉移失敗。沒有任何更改。';

  @override
  String get transferErrorExpired => '此轉移代碼已過期或已被使用。請建立新的 QR 碼。';

  @override
  String get transferErrorRefused => '轉移已被拒絕。沒有任何更改。';

  @override
  String get transferErrorTimeout => '轉移逾時。沒有任何更改。';

  @override
  String get transferErrorBadQr => '該 QR 碼不相符。請建立新的 QR 碼。';

  @override
  String get transferErrorUpdate => '請在兩台裝置上更新 Hutatsu 以轉移資料。';

  @override
  String get transferErrorTooLarge => '此資料庫太大，無法一次轉移。';

  @override
  String get transferErrorDisconnected => '另一台裝置已中斷連線。沒有任何更改。';

  @override
  String get transferErrorNoNetwork => '請先將此裝置連接到 Wi-Fi。';

  @override
  String get transferNothing => '沒有新內容可轉移。';

  @override
  String transferDirectionSend(String peer) {
    return '正在傳送到 $peer';
  }

  @override
  String transferDirectionReceive(String peer) {
    return '正在從 $peer 接收';
  }

  @override
  String get transferCommitting => '正在儲存到此裝置…此步驟無法取消。';

  @override
  String get transferErrorAdoptFailed => '項目已儲存，但無法新增個人資料。請重新啟動應用程式並檢查您的個人資料。';

  @override
  String get transferGuestBucketNote => '您尚未登入：項目將進入此裝置上的訪客資料，不會建立帳戶個人資料。';

  @override
  String transferPreviewAdultRejected(int count) {
    return '已為兒童個人資料拒絕 $count 個成人項目';
  }

  @override
  String transferPreviewSenderKids(String value) {
    return '發送方資料為兒童：$value';
  }

  @override
  String transferPreviewTargetKids(String value) {
    return '目標資料為兒童：$value';
  }

  @override
  String get transferErrorPreviewStale => '檢閱期間此裝置上的資料發生了變化。未做任何變更；請重新開始傳輸。';

  @override
  String get transferPairNote => '一台裝置顯示 QR 碼，另一台用手機相機掃描。不支援電視對電視和桌面端。';

  @override
  String get smartCollections => '智慧收藏';

  @override
  String get newSmartCollection => '新增智慧收藏';

  @override
  String get editSmartCollection => '編輯智慧收藏';

  @override
  String get smartCollectionNameHint => '例如：未看的動作';

  @override
  String get smartLocalOnlyNote => '智慧收藏僅保存在此裝置上供此個人檔案使用，不會同步到你的帳戶。';

  @override
  String get smartMatchAll => '符合全部規則';

  @override
  String get smartMatchAny => '符合任一規則';

  @override
  String get smartAddRule => '新增規則';

  @override
  String get smartNoRules => '尚無規則。沒有規則的收藏不匹配任何內容——新增一條規則來填充它。';

  @override
  String get smartRuleGenre => '類型';

  @override
  String get smartRuleWatchStatus => '我的狀態';

  @override
  String get smartRulePublicationStatus => '發布狀態';

  @override
  String get smartRuleCatalogueScore => '目錄評分 (0-100)';

  @override
  String get smartRuleUserScore => '我的評分';

  @override
  String get smartRuleYear => '發行年份';

  @override
  String get smartRuleSource => '來源';

  @override
  String get smartRuleSavedFrom => '儲存自';

  @override
  String get smartRuleMediaType => '類型';

  @override
  String get smartRuleUnwatched => '尚未開始';

  @override
  String get smartRuleStaleDays => '多日未觸碰';

  @override
  String smartStaleSummary(int days) {
    return '至少 $days 天未觸碰';
  }

  @override
  String get smartGenreAnyNote => '如果標題具有所選類型中的任意一種，則符合。';

  @override
  String get smartYearUnknownNote =>
      '已知發行年份的已儲存標題可以被判斷；沒有年份的舊標題在你再次開啟其詳情之前計為未知。 以前儲存的標題，或來源未提供發行年份的標題，無法被年份規則判斷。現在儲存的標題會在來源提供時帶上年份。';

  @override
  String get smartPreviewTitle => '預覽';

  @override
  String smartPreviewMatched(int count) {
    return '$count 個標題符合';
  }

  @override
  String smartPreviewUnknown(int count) {
    return '$count 個標題無法判斷（缺少資料）';
  }

  @override
  String smartPreviewGated(int count) {
    return '此個人檔案隱藏了 $count 個成人標題';
  }

  @override
  String get smartPreviewEmpty => '尚無標題符合這些規則。';

  @override
  String get smartPreviewAllUnknown => '沒有符合項，且一些標題因缺少資料無法判斷。';

  @override
  String get smartDeleteCollection => '刪除智慧收藏';

  @override
  String smartDeleteConfirm(String name) {
    return '刪除 $name？你的標題會保留；只有這組規則會消失。';
  }

  @override
  String get smartSaveFailed => '無法儲存。名稱可能已被使用，或已達到上限。';

  @override
  String smartRuleLimit(int count) {
    return '每個收藏最多 $count 條規則。';
  }

  @override
  String get smartMin => '最小';

  @override
  String get smartMax => '最大';

  @override
  String get smartDays => '天';

  @override
  String get smartInvalidRange => '輸入有效範圍（最小值不高於最大值）。';

  @override
  String get smartPickValues => '選擇值';

  @override
  String get smartCustomValueHint => '新增你自己的值';

  @override
  String get smartRemoveRule => '刪除規則';

  @override
  String smartMoreTitles(int count) {
    return '還有 $count 個';
  }

  @override
  String get smartPubOngoing => '連載中';

  @override
  String get smartPubCompleted => '已完結';

  @override
  String get smartPubHiatus => '休刊';

  @override
  String get smartPubCancelled => '已取消';

  @override
  String get smartPubUnknown => '未知';

  @override
  String get smartTypeManga => '漫畫';

  @override
  String get smartTypeNovel => '小說';

  @override
  String get smartUnreadableNote =>
      '無法讀取此裝置上的智慧收藏（可能來自較新的版本）。它們將被原樣保留；建立和編輯已暫停。';

  @override
  String get smartCorruptNote => '此裝置上的部分智慧收藏無法讀取，已原樣保留。顯示的收藏仍可使用，建立和編輯未暫停。';

  @override
  String smartOrderTruncated(int count) {
    return '$count 個符合的標題無法納入記住的順序（已達上限或 id 不可用）。';
  }

  @override
  String get becauseYou => '因為你…';

  @override
  String becauseYouFinished(String title, String genres) {
    return '因為你看完了$title · $genres';
  }

  @override
  String becauseYouWatching(String title, String genres) {
    return '因為你正在看$title · $genres';
  }

  @override
  String becauseYouReading(String title, String genres) {
    return '因為你正在讀$title · $genres';
  }

  @override
  String get becauseYouToggleSubtitle => '根據你看完、正在追或已棄的類型，在本機計算的個人推薦。';

  @override
  String get liveActivityDownloading => '正在下載';

  @override
  String get liveActivityNowPlaying => '正在播放';

  @override
  String get liveActivityPaused => '已暫停';

  @override
  String get liveActivityQueued => '等待下載';

  @override
  String liveActivityDownloadsCount(int count) {
    return '$count 個下載';
  }

  @override
  String get liveActivityShowTitles => '在即時活動中顯示標題';

  @override
  String get liveActivityShowTitlesBody =>
      '允許已確認安全的標題顯示在 iOS 鎖定畫面和動態島上。下載和敏感標題始終使用通用名稱。';

  @override
  String get liveActivityFinalizing => '處理中…';

  @override
  String get liveActivityStale => '開啟 Hutatsu 重新整理';

  @override
  String get liveActivityReconnect => '開啟 Hutatsu 重新連線';

  @override
  String get liveActivityTvRemote => '電視遙控';

  @override
  String get siriSpotlightTitle => 'Siri 與 Spotlight';

  @override
  String get siriSpotlightBody =>
      '讓 Siri 和捷徑繼續觀看或搜尋標題，並將你的媒體庫索引到 Spotlight。成人標題、未確認適合兒童的標題和無痕模式永遠不會被索引。';

  @override
  String get spotlightInLibrary => '在你的 Hutatsu 媒體庫中';

  @override
  String get siriNothingToContinue => '暫無可繼續觀看的內容';

  @override
  String get bgTasksTitle => '背景檢查與下載';

  @override
  String get bgTasksBody =>
      '讓 iOS 喚醒 Hutatsu 檢查新集數並繼續智慧下載。是否執行以及何時執行由 iOS 決定，時間從不保證；兒童設定檔和無痕模式下永不執行。';

  @override
  String get bgWifiOnlyTitle => '背景下載僅限 Wi-Fi';

  @override
  String get bgWifiOnlyBody => '僅在 Wi-Fi 下繼續背景下載，電量低或低耗電模式時暫停。';

  @override
  String get widgetShowTitles => '在小工具中顯示標題';

  @override
  String get widgetShowTitlesBody =>
      '允許繼續觀看小工具顯示標題和封面。兒童設定檔和敏感標題始終為通用顯示；無痕模式會清空它。';

  @override
  String get widgetAddTitle => '新增繼續觀看小工具';

  @override
  String get widgetAddBody => '請啟動器固定繼續觀看小工具。部分啟動器不支援此功能；Kids 個人檔案和無痕模式無法新增。';

  @override
  String get widgetAddUnsupported => '此啟動器無法新增小工具。請長按主畫面，並從小工具清單中新增。';

  @override
  String get widgetStatusChecking => '正在檢查已安裝的小工具…';

  @override
  String get widgetStatusUnknown => '已安裝的小工具：未知';

  @override
  String widgetInstalledCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個繼續觀看小工具已安裝',
      one: '$count 個繼續觀看小工具已安裝',
    );
    return '$_temp0';
  }

  @override
  String get widgetAddRequested => '已向啟動器提出請求——請在那裡確認新增小工具。它尚未安裝。';

  @override
  String get shareExtensionTitle => '分享到 Hutatsu';

  @override
  String get shareExtensionBody =>
      '允許 分享表單將連結和文字傳送到 Hutatsu 進行搜尋或儲存。兒童設定檔不會接收任何內容；無痕模式只能搜尋，永不儲存。';

  @override
  String get savedLinksTitle => '已儲存的連結';

  @override
  String get savedLinksEmpty => '尚無已儲存的連結。從其他應用程式將連結分享到 Hutatsu 並選擇儲存。';

  @override
  String get savedLinkSaved => '連結已儲存';

  @override
  String get widgetOpenToContinue => '開啟 Hutatsu 繼續觀看';

  @override
  String get widgetEpisode => '集數';

  @override
  String widgetEpisodeNumber(String number) {
    return '第 $number 集';
  }

  @override
  String widgetMinutesLeft(int minutes) {
    return '還剩 $minutes 分鐘';
  }

  @override
  String get widgetUnderMinuteLeft => '還剩不到一分鐘';

  @override
  String get analyticsTitle => '使用分析';

  @override
  String get analyticsBody =>
      '畫面名稱加 Firebase 應用程式/裝置/工作階段資料；適用於整個裝置，訪客、Kids 和無痕模式下關閉';

  @override
  String get analyticsDisclosure =>
      '開啟且你以非 Kids 個人檔案登入時，Hutatsu 會向 Google Firebase 傳送應用程式畫面名稱（例如 /settings）以及 Firebase 的自動應用程式、裝置和工作階段資料。還會僅以固定標籤傳送詳細頁面漏斗階段（查看/播放/下載/收藏、結果、內容類別、手機/TV、主視覺/劇集/詳細頁面）；相同標籤可能作為麵包屑出現在當機報告中。不會傳送標題、搜尋、帳戶名稱或 ID 以及個人檔案 ID。訪客、Kids 個人檔案和無痕模式始終關閉。關閉後會停止後續收集並清除此裝置上排隊的 Analytics 資料；已傳送給 Google 的資料無法從應用程式中撤回。開啟當機報告退出也會停止這些漏斗階段和麵包屑，關閉此開關也會停止當機報告中的漏斗麵包屑。此開關控制 Analytics 和效能監控，不控制當機報告或通知。';

  @override
  String get appCheckTitle => '應用程式完整性檢查（監控模式）';

  @override
  String get appCheckBody =>
      'Firebase App Check 會驗證這是正版 Hutatsu 應用程式；僅監控，絕不阻擋功能';

  @override
  String get appCheckDisclosure =>
      '當你使用非 Kids 個人檔案登入且無痕模式關閉時，Hutatsu 會請 Google Firebase App Check 驗證請求來自未經竄改的正版應用程式（Android 上為 Play Integrity，iOS 上為 App Attest/DeviceCheck）。這只是監控模式：不會阻擋任何內容，驗證失敗時應用程式仍照常運作。不會傳送標題、搜尋記錄、帳號或個人檔案 ID。訪客、Kids 個人檔案和無痕模式永遠不會啟動它；如果在啟動後切換到其中之一，Hutatsu 會停止請求新權杖，直到你切回或重新啟動應用程式。在 Apple TV 上無法使用並保持關閉。';

  @override
  String get performanceTitle => '效能監控';

  @override
  String get performanceBody =>
      '靜態的啟動和畫面渲染計時追蹤；與 Analytics 使用同一開關，訪客、Kids 和無痕模式下關閉';

  @override
  String get performanceDisclosure =>
      '當您使用非 Kids 個人檔案登入、無痕模式關閉且上方 Analytics 開關開啟時，Hutatsu 會向 Google Firebase Performance Monitoring 傳送僅帶靜態名稱的計時追蹤（應用程式啟動和畫面渲染）以及 Firebase 的自動應用程式和裝置效能資料。自動網路請求監控已停用，不會傳送標題、搜尋、URL、帳戶或個人檔案 ID 以及自訂屬性。訪客、Kids 個人檔案、無痕模式和關閉 Analytics 開關始終使其保持關閉；切換到其中任一狀態會停止收集並丟棄進行中的追蹤，但已傳送給 Google 的資料無法從應用程式中撤回。在 Apple TV 上無法使用並保持關閉。';

  @override
  String get sourceTransparencyTitle => '來源與畫質';

  @override
  String get sourceTransparencyBody => '每個來源對本集的報告。未知表示尚未檢查，並不表示缺失。';

  @override
  String get checkSources => '檢查來源';

  @override
  String get checkingSources => '正在檢查來源…';

  @override
  String get sourceAvailable => '可用';

  @override
  String get sourceUnavailable => '不可用';

  @override
  String get sourceHealthUnknown => '尚未檢查';

  @override
  String get sourceResponding => '有回應';

  @override
  String get sourceRespondingSlowly => '回應緩慢';

  @override
  String get sourceSkipped => '暫時跳過';

  @override
  String get sourceRateLimited => '已限速 — 請稍後再試';

  @override
  String get sourceQualityUnknown => '畫質未知';

  @override
  String sourceQualityList(String qualities) {
    return '畫質：$qualities';
  }

  @override
  String get sourceSubtitlesUnknown => '字幕未知';

  @override
  String get sourceSubtitlesNone => '未報告字幕';

  @override
  String sourceSubtitlesList(String languages) {
    return '字幕：$languages';
  }

  @override
  String get lastSuccessfulSource => '上次成功的來源';

  @override
  String lastSuccessfulSourceValue(String name, String time) {
    return '$name · $time';
  }

  @override
  String lastSuccessfulSourceQuality(String name, String quality, String time) {
    return '$name · $quality · $time';
  }

  @override
  String get sourceTransparencyEmpty => '暫無可顯示的來源';

  @override
  String sourceTransparencyRetryAt(String time) {
    return '請在 $time 後重試';
  }

  @override
  String sourceRowSemantic(
    String name,
    String status,
    String quality,
    String subtitles,
  ) {
    return '$name。$status。$quality。$subtitles。';
  }

  @override
  String sourceCheckedAt(String time) {
    return '已檢查 $time';
  }

  @override
  String get detailHandoffOffer => '從你在另一台裝置上停下的地方繼續';

  @override
  String get detailHandoffFromTv => '來自你的電視';

  @override
  String get detailHandoffFromPhone => '來自你的手機';

  @override
  String get detailHandoffOpen => '開啟';

  @override
  String get detailHandoffConflict => '兩台裝置保存了不同的位置。應該使用哪一個？';

  @override
  String get detailHandoffKeepMine => '使用這台裝置';

  @override
  String get detailHandoffKeepOther => '使用另一台裝置';

  @override
  String get webtoonPageGap => '條漫頁面間距';

  @override
  String get findInChapter => '在章節中尋找';

  @override
  String get findInChapterHint => '搜尋本章…';

  @override
  String get findInChapterNoResults => '本章無結果';

  @override
  String findInChapterResults(int count) {
    return '$count 個結果';
  }

  @override
  String get plugins => '外掛程式';

  @override
  String get pluginsSubtitle => '為此個人檔案安裝和管理外掛程式';

  @override
  String get pluginNotRunningYet => '已安裝的外掛程式尚不會執行。執行功能將在後續更新中提供；安裝僅記錄並驗證外掛程式。';

  @override
  String get pluginInstalledEmpty => '尚未安裝任何外掛程式。';

  @override
  String get pluginOfficialRepo => 'Hutatsu 官方儲存庫';

  @override
  String get pluginOfficialRepoSubtitle => '由 Hutatsu 發布的外掛程式';

  @override
  String get pluginAddFromIndex => '從索引新增';

  @override
  String get pluginSideload => '手動安裝';

  @override
  String get pluginIndexUrlLabel => '索引 URL (https)';

  @override
  String get pluginFetchIndex => '取得索引';

  @override
  String get pluginChooseFromIndex => '選擇外掛程式';

  @override
  String get pluginManifestPasteLabel => '貼上外掛程式清單 (JSON)';

  @override
  String get pluginExpectedHashLabel => '預期的 SHA-256 雜湊';

  @override
  String get pluginSideloadWarning => '手動安裝來自索引之外。僅當您信任來源且雜湊與發布者提供的一致時才繼續。';

  @override
  String get pluginSideloadAck => '我了解手動安裝的風險';

  @override
  String get pluginConsentTitle => '外掛程式權限';

  @override
  String get pluginConsentBody => '此外掛程式請求以下權限。敏感權限需要您逐項明確批准。';

  @override
  String get pluginSensitive => '敏感';

  @override
  String get pluginUpdateConsentAck => '我了解此更新會更改外掛程式及其權限，並且它將對所有個人檔案關閉。';

  @override
  String get pluginEnableForProfile => '已為此個人檔案啟用';

  @override
  String get pluginDisabled => '已關閉';

  @override
  String get pluginUninstallTitle => '解除安裝外掛程式？';

  @override
  String get pluginUninstallBody => '外掛程式、其已驗證的成品及其每個個人檔案的開關將被刪除。';

  @override
  String get pluginProvenanceOfficial => '官方索引';

  @override
  String get pluginProvenanceCommunity => '社群索引';

  @override
  String get pluginProvenanceSideload => '手動安裝';

  @override
  String get pluginKindExtension => '擴充功能';

  @override
  String get pluginKindPlayer => '播放器';

  @override
  String get pluginKindReader => '閱讀器';

  @override
  String get pluginKindMetadata => '中繼資料';

  @override
  String get pluginKindSync => '同步';

  @override
  String get pluginCapCatalogProvide => '提供目錄';

  @override
  String get pluginCapSearchProvide => '提供搜尋';

  @override
  String get pluginCapMediaResolve => '解析媒體 URL';

  @override
  String get pluginCapPlaybackProvide => '提供播放';

  @override
  String get pluginCapSubtitleProvide => '提供字幕';

  @override
  String get pluginCapChapterProvide => '提供章節';

  @override
  String get pluginCapPageProvide => '提供頁面';

  @override
  String get pluginCapTtsProvide => '提供文字轉語音';

  @override
  String get pluginCapDictionaryProvide => '提供字典';

  @override
  String get pluginCapReadingModeProvide => '提供閱讀模式';

  @override
  String get pluginCapMetadataProvide => '提供中繼資料';

  @override
  String get pluginCapSyncRead => '讀取同步資料';

  @override
  String get pluginCapSyncWrite => '寫入同步資料';

  @override
  String get pluginCapTrackerSyncProvide => '與追蹤器同步';

  @override
  String get pluginCapBackupProvide => '提供備份';

  @override
  String get pluginCapNetworkFetch => '從網路取得資料';

  @override
  String get pluginCapOwnStorage => '使用其自己的儲存空間';

  @override
  String get pluginCapDownloadWrite => '寫入下載';

  @override
  String get pluginCapNotificationShow => '顯示通知';

  @override
  String get pluginKidsBlocked => '兒童個人檔案無法使用外掛程式。';

  @override
  String get pluginIncognitoBlocked => '無痕模式下無法安裝或啟用外掛程式。';

  @override
  String get pluginIdentityBlocked => '您的個人檔案尚未載入，因此外掛程式無法使用。';

  @override
  String get pluginAdultToggleNeeded => '此外掛程式面向成人。請先在隱私中開啟 18+ 開關。';

  @override
  String get pluginHashMismatch => '下載的檔案與其 SHA-256 雜湊不相符，因此未安裝任何內容。';

  @override
  String get pluginFetchFailed => '無法存取外掛程式來源。未做任何變更。';

  @override
  String get pluginIndexInvalid => '該索引不是有效的外掛程式索引。未安裝任何內容。';

  @override
  String get pluginManifestInvalid => '該清單無效。未安裝任何內容。';

  @override
  String get pluginAlreadyInstalled => '此外掛程式已安裝。';

  @override
  String get pluginNotInstalled => '此外掛程式未安裝。';

  @override
  String get pluginTooMany => '安裝的外掛程式過多。請先解除安裝一個。';

  @override
  String get pluginInstalledBadge => '已安裝';

  @override
  String get pluginUpdateBadge => '有可用更新';

  @override
  String get pluginDetailManifestHash => '清單 SHA-256';

  @override
  String get pluginDetailArtifactHash => '成品 SHA-256';

  @override
  String get pluginDetailEntryHash => '入口 SHA-256（已固定）';

  @override
  String get pluginDetailIndexSource => '索引來源';

  @override
  String get pluginDetailAuthor => '作者';

  @override
  String get pluginUnknownAuthor => '未知';

  @override
  String get pluginNsfwBadge => '18+';

  @override
  String get pluginStoreCorrupt => '部分已儲存的外掛程式記錄已損壞。安裝、更新和啟用已暫停，但停用和解除安裝仍可使用。';

  @override
  String get pluginNoChange => '此外掛程式已是最新。';

  @override
  String get pluginConsentNeeded => '批准每個敏感權限以繼續。';

  @override
  String get pluginGateRejected => '此外掛程式被安全檢查拒絕。未做任何變更。';

  @override
  String get pluginVersionTooOld => '此外掛程式需要更新版本的 Hutatsu。';

  @override
  String get pluginUrlRejected => '該位址不是允許的公共 https 位址。';

  @override
  String get pluginSideloadHashNeeded => '手動安裝需要發布者提供的確切 SHA-256 雜湊。';

  @override
  String get pluginWorking => '處理中…';

  @override
  String get pluginDetailVersion => '版本';

  @override
  String get pluginDetailKind => '類型';

  @override
  String get pluginDetailSource => '來源';

  @override
  String get pluginDisableAction => '關閉';

  @override
  String get pluginDetailArtifactHost => '成品主機';

  @override
  String get pluginDetailEntryHost => '入口主機';

  @override
  String get pluginDetailHomepage => '主頁';

  @override
  String get pluginDetailArtifactPath => '工件路徑';

  @override
  String get pluginDetailEntryPath => '入口路徑';

  @override
  String get trailer => '預告片';

  @override
  String get gallery => '圖庫';

  @override
  String get posterArtwork => '海報';

  @override
  String get backdropArtwork => '背景圖';

  @override
  String get personalNotesTitle => '你的筆記與評分';

  @override
  String get personalLocalOnly => '僅在此裝置上，僅屬於此個人檔案。永不同步或傳送到任何地方。';

  @override
  String get personalRating => '你的評分';

  @override
  String get personalNotRated => '尚未評分';

  @override
  String get personalNote => '筆記';

  @override
  String get personalNoteEmpty => '還沒有筆記。新增你想記住的關於這部作品的內容。';

  @override
  String get personalTags => '你的標籤';

  @override
  String get personalTagsHint => '用逗號分隔，例如：最愛、重溫';

  @override
  String get personalEpisodeNotes => '集數筆記';

  @override
  String get personalChapterNotes => '章節筆記';

  @override
  String get personalEdit => '編輯筆記與評分';

  @override
  String get personalDeleteConfirm => '刪除你對這部作品的評分、筆記和標籤嗎？這只會從此裝置上的此個人檔案中移除。';

  @override
  String get statsPersonalTitle => '你的評分與筆記（全部時間，此個人檔案）';

  @override
  String statsPersonalRated(int count) {
    return '你評分過的作品：$count';
  }

  @override
  String statsPersonalAverage(String value) {
    return '你的平均評分：$value / 10';
  }

  @override
  String statsPersonalNotes(int count) {
    return '你寫的筆記：$count';
  }

  @override
  String get detailWatched => '已觀看';

  @override
  String get detailNotWatched => '未觀看';

  @override
  String get detailRead => '已讀';

  @override
  String get detailNotRead => '未讀';

  @override
  String get detailMute => '靜音';

  @override
  String get detailUnmute => '取消靜音';

  @override
  String get detailPlayTrailer => '播放預告片';

  @override
  String get detailPauseTrailer => '暫停預告片';

  @override
  String get detailTrailerFullscreen => '全螢幕開啟預告片';

  @override
  String detailRating(String value) {
    return '評分 $value';
  }

  @override
  String get detailRatingUnknown => '評分未知';

  @override
  String get detailYearUnknown => '年份未知';

  @override
  String get detailGenreUnknown => '類型未知';

  @override
  String detailRatingValue(String value) {
    return '評分 $value';
  }

  @override
  String detailYearValue(String value) {
    return '年份 $value';
  }

  @override
  String detailGenresValue(String value) {
    return '類型 $value';
  }

  @override
  String get detailKidsBlockedTitle => 'Kids 個人資料不可用';

  @override
  String get detailKidsBlockedBody => '此作品標記為成人內容，因此在 Kids 個人資料中保持隱藏。';

  @override
  String get unwatchedOnly => '僅未觀看';

  @override
  String get unreadOnly => '僅未閱讀';

  @override
  String get sortAscending => '升冪排序';

  @override
  String get sortDescending => '降冪排序';

  @override
  String get previousSeason => '上一季';

  @override
  String get nextSeason => '下一季';

  @override
  String get markAllWatched => '全部標為已觀看';

  @override
  String get markAllRead => '全部標為已閱讀';

  @override
  String markAllWatchedQuestion(int count) {
    return '將 $count 集標為已觀看？';
  }

  @override
  String markAllReadQuestion(int count) {
    return '將 $count 話標為已閱讀？';
  }

  @override
  String bulkMarkSeasonWarning(int season) {
    return '這會將第 $season 季所有可用且尚未觀看的劇集標為已觀看。之後可從選單復原，但已同步的追蹤進度不會復原。';
  }

  @override
  String get bulkMarkListWarning =>
      '這會將此清單中所有可用且尚未完成的項目標為已完成。之後可從選單復原，但已同步的追蹤進度不會復原。';

  @override
  String get undoBulkMark => '復原批量標記';

  @override
  String get bulkMarkUndone => '已復原批量標記';

  @override
  String get undoBulkMarkUnavailable => '該標記已無法復原';

  @override
  String get allEpisodesWatched => '全部劇集已觀看';

  @override
  String get allChaptersRead => '全部話已閱讀';

  @override
  String get remoteConfigTitle => '遠端設定';

  @override
  String get remoteConfigDisclosure =>
      'Hutatsu 可以從 Firebase Remote Config 下載非個人化的功能開關和緊急停用開關（例如維護開關）。不會傳送任何帳戶、個人檔案、標題或搜尋資料，也沒有任何針對你個人的內容。只有在無痕模式關閉且已登入的成人檔案下才會下載；訪客、兒童和無痕模式永不下載。Firebase 會收到提供設定所需的應用程式安裝資訊和基本裝置詳情。關閉此項可停止此裝置上的下載——應用程式將使用安全的本機預設值。重新開啟需要已登入的成人檔案。此開關僅控制 Remote Config，不控制當機報告或通知。';

  @override
  String get remoteConfigStatusActive => '已啟用 — 已為此檔案檢查';

  @override
  String get remoteConfigStatusClosed => '目前已關閉 — 正在使用本機預設值';

  @override
  String get remoteConfigStatusFetching => '正在檢查更新…';

  @override
  String get remoteConfigStatusFailed => '無法下載 — 正在使用本機預設值';

  @override
  String get remoteConfigStatusUnsupported => '此裝置上不可用';

  @override
  String get crashReportsTitle => '當機報告';

  @override
  String get crashReportsDisclosure =>
      '如果 Hutatsu 當機或出現嚴重錯誤，報告將傳送到 Google Firebase Crashlytics，僅包含錯誤類型、堆疊追蹤、應用程式版本、裝置型號和作業系統，以及目前畫面名稱和內容模式等靜態內容。標題、搜尋、URL 以及帳戶或個人檔案 ID 不會傳送。僅當已登入的成人個人檔案且無痕模式關閉時才會報告；訪客、兒童和無痕模式從不報告。關閉此項可停止此裝置上的當機報告並刪除未傳送的報告；已傳送的報告無法撤回。重新開啟需要已登入的成人個人檔案。此開關僅控制當機報告。';

  @override
  String get crashReportsStatusActive => '已啟用 — 正在為此個人檔案報告';

  @override
  String get crashReportsStatusClosed => '目前關閉 — 不報告任何內容';

  @override
  String get crashReportsStatusFailed => '無法啟動 — 不報告任何內容';

  @override
  String get crashReportsStatusUnsupported => '此裝置上不可用';

  @override
  String get pushNotificationsTitle => '推播通知';

  @override
  String get pushNotificationsDisclosure =>
      'Hutatsu 可以透過 Firebase Cloud Messaging 接收廣播通知（新聞和更新）。此裝置訂閱一個通用公告主題；不會傳送帳戶、個人檔案、標題或搜尋資料，通知也不會針對你個人。Firebase 會接收傳遞通知所需的應用程式安裝資訊和基本裝置詳情。只有在無痕模式關閉且已登入的成人個人檔案下才會訂閱；訪客、兒童和無痕模式永遠不會訂閱，切換到它們會取消此裝置的訂閱並刪除其通知權杖。關閉此項可停止此裝置上的廣播通知。重新開啟需要已登入的成人個人檔案。此開關僅控制廣播通知，不控制集數提醒、當機報告或 Remote Config。';

  @override
  String get pushNotificationsStatusActive => '已啟用 — 正在為此個人檔案訂閱';

  @override
  String get pushNotificationsStatusClosed => '目前關閉 — 未訂閱';

  @override
  String get pushNotificationsStatusPermissionDenied => '已封鎖 — 系統設定中已拒絕通知權限';

  @override
  String get pushNotificationsStatusFailed => '無法啟動 — 未訂閱';

  @override
  String get pushNotificationsStatusUnsupported => '此裝置上不可用';

  @override
  String get releaseScheduleTitle => '播出時間表';

  @override
  String get releaseScheduleUnknown => '來源尚未提供確認的播出時間表。';

  @override
  String releaseScheduleNext(int episode, String when) {
    return '第$episode集 · $when';
  }

  @override
  String releaseScheduleIn(String countdown) {
    return '還有$countdown';
  }

  @override
  String get releaseScheduleReleased => '已播出——下一集時間表尚不清楚。';

  @override
  String releaseScheduleSource(String source) {
    return '來源：$source';
  }

  @override
  String get releaseScheduleStale => '此時間表資料可能已過期。';

  @override
  String get releaseScheduleFreshnessUnknown => '此時間表的新鮮程度未知。';

  @override
  String get releaseScheduleNotify => '播出時通知我';

  @override
  String get releaseScheduleNotifyOn => '已為此個人檔案開啟播出通知。';

  @override
  String get releaseScheduleNotifyOff => '播出通知已關閉。';

  @override
  String get releaseScheduleNotifyUnavailable => '使用非兒童個人檔案登入並關閉無痕模式，即可接收播出通知。';

  @override
  String get releaseScheduleGenericTitle => '您訂閱的一集已播出';

  @override
  String releaseScheduleBody(int episode) {
    return '第$episode集已播出';
  }

  @override
  String becauseYouWatched(String title, String genres) {
    return '因為你看過$title · $genres';
  }

  @override
  String becauseYouRead(String title, String genres) {
    return '因為你讀過$title · $genres';
  }

  @override
  String get statsBusiestDay => '最忙的一天';

  @override
  String get statsFavoriteWeekday => '最喜歡的星期幾';

  @override
  String get statsAveragePerActiveDay => '每個活躍日的平均值';

  @override
  String statsActiveDays(int count) {
    return '活躍天數：$count';
  }

  @override
  String get statsPrevPeriodTitle => '與上一週期相同時間段相比';

  @override
  String statsPrevDeltaPercent(String percent) {
    return '與上一週期相同時間段相比，至今總計入時間（記錄+估計）$percent%';
  }

  @override
  String get statsPrevNoComparison => '上一週期相同時間段尚無計入時間可供比較。';

  @override
  String statsPrevRecorded(String duration) {
    return '上一週期相同時間段，記錄時間：$duration';
  }

  @override
  String statsPrevEstimated(String duration) {
    return '上一週期相同時間段，估計時間：$duration';
  }

  @override
  String statsPrevEpisodes(int count) {
    return '上一週期相同時間段，看完的劇集：$count';
  }

  @override
  String statsPrevChapters(int count) {
    return '上一週期相同時間段，看完的章節：$count';
  }

  @override
  String get statsMonthlyTrend => '最近 6 個月（本月至今）';

  @override
  String statsTrendMonthLabel(String month, String recorded, String estimated) {
    return '$month：記錄 $recorded，估計 $estimated';
  }

  @override
  String get statsTopGenres => '熱門類型';

  @override
  String get statsTopTitles => '熱門作品';

  @override
  String get statsKidsGateNote =>
      'Kids 個人檔案：僅統計已驗證為非成人內容的作品。成人和未驗證作品將被排除，裝置歷史將被隱藏，分享已關閉。';

  @override
  String statsKidsExcluded(int count) {
    return '本週期已排除 $count 條成人或未驗證記錄。';
  }

  @override
  String get statsIncognitoNote => '無痕模式已開啟：這些數字來自無痕模式之前，不會記錄新內容，分享已關閉。';

  @override
  String get echoSleepEndOfTrack => '曲目結束';

  @override
  String get echoEq => '等化器';

  @override
  String get echoEqFlat => '平坦';

  @override
  String get echoEqBass => '低音';

  @override
  String get echoEqVocal => '人聲';

  @override
  String get echoEqBright => '明亮';

  @override
  String get echoEqPodcast => 'Podcast';

  @override
  String get echoEqNight => '夜間';

  @override
  String get echoCrossfade => '交叉淡入淡出';

  @override
  String echoCrossfadeSeconds(int count) {
    return '$count 秒';
  }

  @override
  String get echoGapless => '無縫播放';

  @override
  String get echoReplayGain => '音量均衡';

  @override
  String get echoLoudnessIntegrated => '綜合響度';

  @override
  String get echoLoudnessTruePeak => '真峰值';

  @override
  String get echoLoudnessRange => '響度範圍';

  @override
  String echoSleepRemaining(String time) {
    return '$time後睡眠';
  }

  @override
  String get ratingUpper => '評分';

  @override
  String get sortHighestRated => '評分最高';

  @override
  String get searchRatingUnknownNote => '部分結果沒有評分';

  @override
  String get profileEditProfile => '編輯個人檔案';

  @override
  String get profileKidsProfile => '兒童檔案';

  @override
  String get profileAddBio => '新增簡介';

  @override
  String get profileInProgress => '進行中';

  @override
  String get profileRemote => '遙控器';

  @override
  String get profileRemoteHint => '用這支手機控制您的電視';

  @override
  String profileSwitchProfile(String name) {
    return '切換個人檔案：$name';
  }

  @override
  String profileAvatarSemantics(String name) {
    return '$name的大頭貼';
  }

  @override
  String get profileMyListHint => '開啟您儲存的清單';

  @override
  String get profileHistoryHint => '開啟您的觀看與閱讀紀錄';

  @override
  String get profileChooseAvatar => '選擇大頭貼';

  @override
  String get profileChangeAvatar => '更換大頭貼';

  @override
  String get profileRemoveAvatar => '移除大頭貼';

  @override
  String get profileAvatarLabel => '個人檔案大頭貼';

  @override
  String get profilePhotoFromGallery => '從相簿選擇照片';

  @override
  String get profilePhotoFromGallerySubtitle => '選擇此裝置上的圖片';

  @override
  String get profileAnimatedGifFile => '動畫 GIF 檔案';

  @override
  String get profileAnimatedGifFileSubtitle => '選擇此裝置上的 GIF';

  @override
  String get profileSearchGifs => '搜尋 GIF';

  @override
  String get profileSearchGifsSubtitle => '線上尋找動畫大頭貼';

  @override
  String get profileAddProfile => '新增個人檔案';

  @override
  String get profileNewProfile => '新個人檔案';

  @override
  String get profileUploading => '上傳中…';

  @override
  String get profileBio => '簡介';

  @override
  String get profileBioHint => '新增簡短簡介';

  @override
  String get profileBioTooLong => '簡介太長';

  @override
  String get profileCover => '個人檔案封面';

  @override
  String get profileCoverSubtitle => '個人檔案的選用圖片';

  @override
  String get profileAddCover => '新增封面';

  @override
  String get profileChangeCover => '更換封面';

  @override
  String get profileRemoveCover => '移除封面';

  @override
  String get profileKidsSubtitle => '隱藏成人分級的目錄標題';

  @override
  String get profileUsePrimarySources => '使用主要來源';

  @override
  String get profileUsePrimarySourcesOnSubtitle =>
      '共用主要個人檔案的來源。只有主要個人檔案可以新增或移除它們。';

  @override
  String get profileUsePrimarySourcesOffSubtitle => '此個人檔案保留自己的來源清單，初始為空。';

  @override
  String get profileKidsDisclaimer => '兒童檔案僅在有分級資訊時隱藏成人分級的目錄標題。這不是家長鎖。';

  @override
  String get profileDeleteProfile => '刪除個人檔案';

  @override
  String get profileLockRequiredSubtitle => '開啟此個人檔案需要 PIN';

  @override
  String get profileCouldNotUpdateAccountName => '無法更新帳戶名稱';

  @override
  String get profileCouldNotUpdateProfileName => '無法更新個人檔案名稱';

  @override
  String get profileCouldNotRestoreAccountName => '無法還原帳戶名稱；請檢查您的連線';

  @override
  String get profileSavedOnDeviceSyncRetry => '已儲存在此裝置上；雲端同步將重試。';

  @override
  String get profileGifTooLarge => '此 GIF 太大，無法安全最佳化。請嘗試較小的檔案。';

  @override
  String get profileGifProcessFailed => '無法處理或上傳此 GIF。請嘗試較小的檔案或檢查您的連線。';

  @override
  String get profileGifReadFailed => '無法讀取該 GIF 檔案。';

  @override
  String get profilePhotoUploadFailed => '無法上傳照片';

  @override
  String get profileCoverSignIn => '登入以上傳封面';

  @override
  String get profileCoverUploadFailed => '無法上傳封面。請嘗試其他圖片。';

  @override
  String get profileActionChangeAvatar => '變更個人檔案大頭貼';

  @override
  String get profileActionUploadAvatar => '上傳個人檔案大頭貼';

  @override
  String get profileActionUploadCover => '上傳個人檔案封面';

  @override
  String get downloadStorageBudget => '儲存預算';

  @override
  String get downloadBudgetNoLimit => '無限制';

  @override
  String get downloadSkipsWatched => '已觀看和已下載的集數將被略過';

  @override
  String downloadBudgetTrimmed(int count) {
    return '因預算排除了 $count 集';
  }

  @override
  String get downloadBlockedKids => '此標題對兒童設定檔關閉了批次下載';

  @override
  String get downloadBlockedAdult => '在設定中開啟成人標題以批次下載此標題';

  @override
  String downloadNextVolume(int volume, int count) {
    return '第 $volume 卷 · $count 章';
  }

  @override
  String get pluginKindDownload => '下載';

  @override
  String get pluginCapDownloadPolicyProvide => '提供下載策略';

  @override
  String get pluginExecutorTitle => '擴充功能執行器';

  @override
  String get pluginExecutorDeclarativeOnly =>
      '僅宣告式：由 Hutatsu 解釋已驗證的計劃；從不執行第三方程式碼。';

  @override
  String get pluginExecutorStatusIdle => '閒置';

  @override
  String get pluginExecutorStatusRunning => '執行中';

  @override
  String get pluginExecutorStatusSucceeded => '成功';

  @override
  String get pluginExecutorStatusFailed => '失敗';

  @override
  String get pluginExecutorStatusBlocked => '已封鎖';

  @override
  String get pluginExecutorLastOperation => '上次操作';

  @override
  String get pluginExecutorOperationSearch => '搜尋';

  @override
  String get pluginExecutorOperationDetail => '詳情';

  @override
  String get pluginExecutorOperationEpisodes => '集數';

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
  String get pluginKindCast => '投放';

  @override
  String get pluginCapCastProvide => '提供投放';

  @override
  String get suggestedRepoRateLimited => '已限流 (429)';

  @override
  String get suggestedRepoBlocked => '已封鎖';

  @override
  String get fineSpeed => '精細速度';

  @override
  String get audioEqualizer => '等化器';

  @override
  String get eqPresetFlat => '平坦';

  @override
  String get eqPresetBass => '低音';

  @override
  String get eqPresetVoice => '人聲';

  @override
  String get eqPresetTreble => '高音';

  @override
  String get eqPresetNight => '夜間';

  @override
  String get eqPresetAnime => '動漫';

  @override
  String get eqPresetCustom => '自訂';

  @override
  String get abRepeat => 'A–B 循環';

  @override
  String get abRepeatOff => '循環播放本集選定的一段。';

  @override
  String get abRepeatStartSet => '已設定起點';

  @override
  String get abRepeatSetStart => '設定起點 (A)';

  @override
  String get abRepeatSetEnd => '設定終點 (B)';

  @override
  String get abRepeatClear => '清除循環';

  @override
  String abRepeatLoops(int count) {
    return '已循環 $count 次';
  }

  @override
  String get managedExtensions => '受管理擴充功能';

  @override
  String get managedExtensionsDesc => 'Hutatsu 官方擴充功能和社群擴充功能位於同一目錄中。';

  @override
  String get managedExtensionsOfficial => '官方';

  @override
  String get managedExtensionsCommunity => '社群';

  @override
  String get managedExtensionsSearch => '搜尋擴充功能';

  @override
  String get managedExtensionsOfficialNote => '每個網站的官方擴充功能都會自動管理。您無需輸入任何內容。';

  @override
  String get managedExtensionsCommunityNote =>
      '社群擴充功能不會自動安裝。請自行選擇要在此應用程式中下載和安裝的內容。';

  @override
  String get managedExtensionsUnavailable => '此個人檔案或模式無法使用擴充功能。';

  @override
  String get managedExtensionsIndexUnavailable => '受管理擴充功能索引尚無法使用。沒有自動安裝任何內容。';

  @override
  String get managedExtensionsNoMatches => '沒有擴充功能符合您的搜尋或篩選條件。';

  @override
  String get managedExtensionsManagedAutomatically => '自動管理';

  @override
  String get managedExtensionsUnverified => '未驗證';

  @override
  String get managedExtensionsAdult => '18+';

  @override
  String get managedExtTitle => '受管理擴充功能';

  @override
  String managedExtHubCount(int count) {
    return '$count 個擴充來源';
  }

  @override
  String get managedExtBlocked => '此個人資料無法使用擴充功能。';

  @override
  String get managedExtOffline => '離線：顯示上次已知的目錄。新安裝已暫停。';

  @override
  String get managedExtNotPublished => '受管理擴充功能索引尚未發布。';

  @override
  String get managedExtEmpty => '此處尚無擴充功能來源。';

  @override
  String get managedExtOfficial => '官方 · 自動管理';

  @override
  String get managedExtUnverified => '社群 · 未驗證';

  @override
  String get managedExtOfficialFilter => '官方';

  @override
  String get managedExtCommunityFilter => '社群';

  @override
  String get managedExtOfficialSection => '各站點官方 — 自動管理，無需輸入任何內容';

  @override
  String get managedExtCommunitySection => '社群 — 未驗證，只能自行安裝';

  @override
  String get managedExtAutoManaged => '自動管理';

  @override
  String get managedExtNotInstalled => '未安裝';

  @override
  String get managedExtEnabled => '已啟用';

  @override
  String get managedExtDisabled => '已停用';

  @override
  String get managedExtInstalling => '正在安裝…';

  @override
  String get managedExtFailed => '安裝失敗';

  @override
  String get managedExtHealthUnknown => '健康狀態未知';

  @override
  String get managedExtHealthHealthy => '健康';

  @override
  String get managedExtHealthDegraded => '降級';

  @override
  String get managedExtHealthDown => '已停機';

  @override
  String get managedExtHealthBlocked => '已阻止';

  @override
  String get managedExtSelectInstall => '按確定自行安裝（未驗證）';

  @override
  String get managedExtSelectUpdate => '按確定自行更新';

  @override
  String get managedExtSelectRetry => '按確定重試';

  @override
  String get managedExtSelectEnable => '按確定啟用';

  @override
  String get managedExtSelectDisable => '按確定停用';

  @override
  String get managedExtInconsistent => '來源不一致 — 操作已停用';

  @override
  String get managedExtDetailTitle => '擴充功能詳細資料';

  @override
  String get managedExtDetailSelect => '按確定查看詳細資料與權限';

  @override
  String get managedExtTrust => '信任等級';

  @override
  String get managedExtSourceId => '來源 ID';

  @override
  String get managedExtSiteId => '站點 ID';

  @override
  String get managedExtIndexHost => '索引主機';

  @override
  String get managedExtIndexUrl => '索引 URL';

  @override
  String get managedExtAdultContent => '成人內容 (18+)';

  @override
  String get managedExtAutoUpdate => '自動更新';

  @override
  String get managedExtManualOnly => '僅手動安裝';

  @override
  String get managedExtRefreshHours => '重新整理間隔（小時）';

  @override
  String get managedExtPermissions => '權限';

  @override
  String get managedExtPermissionsUnknown =>
      '權限未知——尚未聲明此擴充功能可存取的內容。在權限明確之前禁止安裝。';

  @override
  String get managedExtPermissionsNone => '未聲明任何權限。';

  @override
  String get managedExtPermissionSensitive => '敏感';

  @override
  String get managedExtSensitiveWarning => '警告：此擴充功能要求敏感權限（見下方標記），需要您的明確批准。';

  @override
  String get managedExtCommunityWarning =>
      '社群擴充功能——未經驗證。Hutatsu 未對其進行審查。僅在您信任其來源時安裝。';

  @override
  String get managedExtOfficialNote => '官方站點擴充功能——經 Hutatsu 驗證並自動管理，無需填寫任何內容。';

  @override
  String get managedExtActionInstall => '自行安裝（未經驗證）';

  @override
  String get managedExtActionUpdate => '自行更新';

  @override
  String get managedExtActionRetry => '重試安裝';

  @override
  String get managedExtActionEnable => '啟用';

  @override
  String get managedExtActionDisable => '停用';

  @override
  String get managedExtPermCatalogProvide => '提供目錄';

  @override
  String get managedExtPermSearchProvide => '提供搜尋';

  @override
  String get managedExtPermMediaResolve => '解析媒體連結';

  @override
  String get managedExtPermPlaybackProvide => '提供播放';

  @override
  String get managedExtPermSubtitleProvide => '提供字幕';

  @override
  String get managedExtPermChapterProvide => '提供章節';

  @override
  String get managedExtPermPageProvide => '提供頁面';

  @override
  String get managedExtPermTtsProvide => '文字轉語音（朗讀您目前文字）';

  @override
  String get managedExtPermDictionaryProvide => '字典查詢（查看您查詢的詞）';

  @override
  String get managedExtPermReadingModeProvide => '閱讀模式（查看您閱讀的內容）';

  @override
  String get managedExtPermMetadataProvide => '提供中繼資料';

  @override
  String get managedExtPermSyncRead => '讀取您的同步資料';

  @override
  String get managedExtPermSyncWrite => '寫入您的同步資料';

  @override
  String get managedExtPermTrackerSyncProvide => '與追蹤器同步（觀看/閱讀狀態）';

  @override
  String get managedExtPermBackupProvide => '備份存取（加密備份資料）';

  @override
  String get managedExtPermNetworkFetch => '網路存取';

  @override
  String get managedExtPermOwnStorage => '自有儲存空間';

  @override
  String get managedExtPermDownloadWrite => '寫入下載內容';

  @override
  String get managedExtPermDownloadPolicyProvide =>
      'Download policy (queue and budget, can only tighten)';

  @override
  String get managedExtPermNotificationPolicyProvide =>
      'Notification policy (triggers and quiet hours)';

  @override
  String get managedExtPermNotificationShow => '顯示通知';

  @override
  String get managedExtPermCastProvide => '投放至裝置（傳送媒體與標題）';

  @override
  String get managedExtPermLockPolicyProvide => '個人資料鎖定策略（只能加強）';

  @override
  String get pluginInstallBannerTitle => '受管理的擴充功能';

  @override
  String get pluginInstallBannerBody =>
      'Hutatsu 僅解釋經過雜湊驗證的宣告式項目。從不執行第三方程式碼。擴充功能在依個人檔案啟用之前保持關閉，兒童和無痕個人檔案無法安裝。';

  @override
  String get detailSubtitleMatrixTitle => '字幕語言';

  @override
  String detailSubtitleMatrixKnown(int known, int total) {
    return '已檢查 $total 集中的 $known 集';
  }

  @override
  String get detailSubtitleMatrixNote =>
      '劇集來源解析完成或劇集下載後會顯示語言。未檢查的劇集是未知，並非沒有字幕。';

  @override
  String get detailSubtitleFavourite => '偏好字幕語言';

  @override
  String get detailSubtitleNoFavourite => '無偏好';

  @override
  String detailSubtitleOnlyFavourite(String language) {
    return '僅顯示已知有$language的劇集';
  }

  @override
  String get detailSubtitleOnlyFavouriteGeneric => '僅顯示我偏好語言的劇集';

  @override
  String get detailSubtitleLanguageUnknown => '未知語言';

  @override
  String get detailSubtitleNoneKnown => '已檢查來源中沒有字幕軌';

  @override
  String detailSubtitleNoFavouriteEpisodes(String language) {
    return '尚無已檢查劇集已知有$language字幕';
  }

  @override
  String get managedExtIndexLive => '目錄已從主索引更新。';

  @override
  String get managedExtIndexMirror => '主索引無法存取 — 顯示備用鏡像的目錄。';

  @override
  String get managedExtIndexCache => '離線 — 顯示此裝置上保存的最近已驗證目錄。';

  @override
  String get managedExtIndexBundled => '離線 — 顯示應用程式內建的目錄。';

  @override
  String get managedExtIndexAllFailed => '無法從任何來源載入擴充功能目錄。';

  @override
  String get managedExtIndexLoading => '正在載入擴充功能目錄…';

  @override
  String managedExtIndexAgeHours(int hours) {
    return '目錄資料已是 $hours 小時前。';
  }

  @override
  String managedExtIndexAgeDays(int days) {
    return '目錄資料已是 $days 天前。';
  }

  @override
  String get managedExtIndexStale => '此目錄可能已過時。';

  @override
  String get managedExtRetryIndex => '重試載入目錄';

  @override
  String managedExtRetryInMinutes(int minutes) {
    return '約 $minutes 分鐘後重試。';
  }

  @override
  String managedExtRetryInHours(int hours) {
    return '約 $hours 小時後重試。';
  }

  @override
  String get managedExtRetryAutomatic => 'Hutatsu 將自動重試。';

  @override
  String managedExtQuarantinedCount(int count) {
    return '$count 個條目已被隔離，驗證前隱藏。';
  }

  @override
  String get managedExtFailureNetwork => '無法存取索引。';

  @override
  String get managedExtFailureInvalid => '索引驗證失敗，已被拒絕。';

  @override
  String get managedExtFailureRollback => '提供的索引較舊，已被拒絕。';

  @override
  String get managedExtFailureStaleCache => '保存的目錄太舊或已損壞，無法使用。';

  @override
  String get managedExtFailureNoSource => '沒有可用的目錄來源。';

  @override
  String get managedExtPhoneSearchHint => '搜尋擴充功能來源';

  @override
  String get managedExtConfirmInstallTitle => '安裝未驗證的擴充功能？';

  @override
  String get backupIncognitoClosed => '請關閉無痕模式以匯出或還原備份。';

  @override
  String get backupProfileStillLoading => '你的設定檔仍在載入中。請稍後再試。';

  @override
  String get backupWrongPasswordOrChanged => '密碼錯誤，或備份檔案已被變更。未還原任何內容。';

  @override
  String get backupFingerprintMismatchNothingRestored => '指紋不相符。未還原任何內容。';

  @override
  String get backupContainsCredentialFieldsRefused => '該備份包含憑證欄位，已被拒絕。';

  @override
  String get backupEncryptedCouldNotBeUsed => '無法使用該加密備份。未變更任何內容。';

  @override
  String get encryptedBackupSavedTitle => '加密備份已儲存';

  @override
  String get encryptedBackupKeepFingerprint =>
      '請將此 SHA-256 指紋與檔案一起保存。還原時會要求你準確輸入它。';

  @override
  String backupCredentialFieldsExcluded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已從備份中排除 $count 個憑證欄位。',
      one: '已從備份中排除 $count 個憑證欄位。',
    );
    return '$_temp0';
  }

  @override
  String get backupCouldNotSaveUnchanged => '無法儲存備份。你目前的資料未變更。';

  @override
  String get saveLegacyPlaintextTitle => '儲存舊版明文備份？';

  @override
  String get saveLegacyPlaintextWarning =>
      '此檔案未加密：任何取得它的人都可以讀取你的來源、清單和設定。除非你需要舊格式，否則請使用加密備份。';

  @override
  String get savePlaintextLabel => '儲存明文';

  @override
  String get restoreLegacyPlaintextTitle => '還原舊版明文備份？';

  @override
  String get restoreLegacyPlaintextWarning =>
      '這是一個未加密的舊備份檔案。僅當你親自建立它並信任其來源時才還原它。';

  @override
  String get restoreLabel => '還原';

  @override
  String get createBackupSection => '建立備份';

  @override
  String get saveEncryptedBackupFile => '儲存加密備份檔案';

  @override
  String get saveEncryptedBackupSubtitle => '受密碼保護的檔案，帶有供還原時驗證的 SHA-256 指紋';

  @override
  String get saveLegacyPlaintextFile => '儲存舊版明文檔案';

  @override
  String get saveLegacyPlaintextSubtitle => '未加密的舊格式——任何擁有該檔案的人都可以讀取它';

  @override
  String get restoreBackupSection => '還原備份';

  @override
  String get passwordsDoNotMatch => '兩次輸入的密碼不一致。';

  @override
  String get encryptedBackupPasswordTitle => '加密備份密碼';

  @override
  String get unlockEncryptedBackupTitle => '解鎖加密備份';

  @override
  String get encryptedBackupPasswordBody =>
      '此密碼會加密整個備份檔案。Hutatsu 不會儲存它，也無法找回它——沒有它就無法還原備份。';

  @override
  String get unlockEncryptedBackupBody => '輸入儲存此加密備份時使用的密碼。尚未還原任何內容。';

  @override
  String get confirmPasswordLabel => '確認密碼';

  @override
  String get backupPinMismatchError => '這與備份指紋不相符。未還原任何內容。';

  @override
  String get backupPinFieldLabel => '輸入 SHA-256 指紋以套用';

  @override
  String get confirmEncryptedBackupTitle => '確認加密備份';

  @override
  String get confirmEncryptedBackupBody =>
      '備份已解密但尚未套用。請將此 SHA-256 指紋與建立備份時顯示的指紋核對，然後準確輸入它以還原。';

  @override
  String get protectAddonBackupTitle => '保護外掛備份';

  @override
  String get unlockAddonBackupTitle => '解鎖外掛備份';

  @override
  String get protectAddonBackupBody =>
      '外掛 URL 可能包含私人帳戶權杖。請保存此密碼，以便在另一台裝置上還原它們。';

  @override
  String get unlockAddonBackupBody => '輸入儲存此備份時使用的密碼。';

  @override
  String get backupFormatNotHutatsu => '這不是 Hutatsu 備份。';

  @override
  String get backupFormatNewerVersion => '由更新版本的 Hutatsu 建立。';

  @override
  String get backupFormatAddonUnsupported => '此版本無法還原外掛備份。';

  @override
  String continueWithProvider(String provider) {
    return '使用 $provider 繼續';
  }

  @override
  String get orDivider => '或';

  @override
  String get providerSignInUnavailable => '該登入方式不可用。請改用電子郵件。';

  @override
  String get providerSignInFailed => '無法開始該登入。請重試或使用電子郵件。';

  @override
  String get completeVerification => '請完成下面的驗證';

  @override
  String get tooManyAuthAttempts => '嘗試次數過多，請稍後再試。';

  @override
  String get signOutOtherDevices => '登出其他裝置';

  @override
  String get signOutOtherDevicesConfirm =>
      '這將使您的帳戶在包括電視在內的所有其他裝置上登出。此裝置將保持登入。其他裝置在目前工作階段權杖過期前可能仍可存取。';

  @override
  String get signOutEverywhere => '登出所有裝置';

  @override
  String get signOutEverywhereConfirm =>
      '這將使您的帳戶在包括此裝置在內的所有裝置上登出。其他裝置在目前工作階段權杖過期前可能仍可存取。';

  @override
  String get otherDevicesSignedOut => '已登出其他裝置';

  @override
  String get sessionRevokeFailed => '無法登出其他裝置。請檢查連線後重試。';

  @override
  String get downloadsHutatsu => '下載 › Hutatsu';

  @override
  String get openHutatsuOnYourNphoneAndScan => '在手機開啟 Hutatsu\\n並掃描';

  @override
  String
  get onTheHutatsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR =>
      '在手機上的 Hutatsu 開啟「配對電視」，\\n輸入此代碼或掃描 QR。';

  @override
  String get openHutatsuOnYourTVAndSignInWithYourPhoneToSeeIt =>
      '在電視開啟 Hutatsu，並用手機登入即可看到。';

  @override
  String get reopenHutatsuToSeeRestoredLibrarySources =>
      '重新開啟 Hutatsu 即可看到還原的收藏庫與來源。';

  @override
  String get hutatsuProviders => 'Hutatsu 擴充套件';

  @override
  String get addHutatsuRepo => '新增 Hutatsu 儲庫';

  @override
  String get savedToDownloadsHutatsu => '已儲存至下載 › Hutatsu';

  @override
  String get hutatsu => 'Hutatsu';

  @override
  String get danmakuShortLabel => '彈幕';

  @override
  String get mfaTitle => '雙重驗證';

  @override
  String get mfaSubtitle => '用驗證器代碼保護登入';

  @override
  String get mfaStatusOn => '已開啟 — 登入時需要代碼';

  @override
  String get mfaStatusOff => '關閉';

  @override
  String get mfaStatusUnknown => '狀態不可用';

  @override
  String get mfaEnable => '開啟';

  @override
  String get mfaDisable => '關閉';

  @override
  String get mfaEnabledMessage => '雙重驗證已開啟。其他裝置已登出。';

  @override
  String get mfaDisabledMessage => '雙重驗證已關閉。';

  @override
  String get mfaScanQr => '用驗證器應用程式掃描此 QR 碼，然後輸入顯示的 6 位代碼。密鑰僅顯示一次。';

  @override
  String get mfaManualSecret => '或手動輸入此密鑰：';

  @override
  String get mfaCodeHint => '6 位代碼';

  @override
  String get mfaVerify => '驗證';

  @override
  String get mfaChallengeTitle => '輸入你的代碼';

  @override
  String get mfaChallengeBody => '輸入驗證器應用程式中的 6 位代碼以完成登入。';

  @override
  String get mfaChallengeUnsupported =>
      '此帳戶使用的登入驗證方法 Hutatsu 無法在此完成。取消以在此裝置上登出。';

  @override
  String get mfaInvalidCode => '該代碼未被接受。請檢查驗證器應用程式並重試。';

  @override
  String get mfaMalformedCode => '輸入 6 位代碼。';

  @override
  String get mfaCooldown => '代碼嘗試次數過多。請稍後再試。';

  @override
  String get mfaNotEnabledOnServer =>
      '雙重驗證尚未為 Hutatsu 啟用。必須先在 Supabase 主控台中開啟。';

  @override
  String get mfaGateBlocked => '此個人檔案無法使用雙重驗證設定。';

  @override
  String get mfaUnavailable => '無法完成。請檢查連線並重試。';

  @override
  String get mfaAlreadyEnabled => '雙重驗證已開啟。';

  @override
  String get mfaNotEnabledOnAccount => '此帳戶未開啟雙重驗證。';

  @override
  String get mfaDisableBody => '輸入你的密碼和目前驗證器代碼。僅透過提供者登入的帳戶沒有密碼，無法在此關閉此功能。';

  @override
  String get mfaWrongPassword => '該密碼未被接受。';

  @override
  String get mfaEnableWarning => '驗證後，其他裝置將被登出，每次登入都需要代碼。';

  @override
  String get mfaCancelEnrollment => '取消設定';

  @override
  String get statsShareBlocked => '為保護此個人資料的隱私，目前無法分享。';

  @override
  String get aspectRatio => '長寬比';

  @override
  String get portrait => '直向';

  @override
  String get controlSlotTop => '頂欄';

  @override
  String get controlSlotLeft => '左側';

  @override
  String get controlSlotRight => '右側';

  @override
  String get controlSlotHidden => '已隱藏';

  @override
  String get settingsProfiles => '個人資料';

  @override
  String settingsWatchingAs(String name) {
    return '以$name身分觀看';
  }

  @override
  String get settingsSignInToSync => '登入以同步';

  @override
  String get settingsTvRemoteControlSubtitle => '用手機控制這台電視';

  @override
  String get settingsTvRemoteConnectSubtitle => '連接到你的電視';

  @override
  String get settingsLinkService => '連結服務';

  @override
  String settingsTrackersConnected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 個追蹤器已連接',
    );
    return '$_temp0';
  }

  @override
  String get settingsSourcePriority => '來源優先順序';

  @override
  String get settingsSourcePrioritySubtitle => 'Auto Resolve 嘗試來源的順序';

  @override
  String get settingsThemeColour => '主題與顏色';

  @override
  String get settingsThemeColourSubtitle => '強調色、深色模式與字型';

  @override
  String get settingsAppFace => '圖示、啟動畫面與橫幅';

  @override
  String get settingsAppFaceSubtitle => '開啟應用程式前的外觀';

  @override
  String get settingsPosterCards => '海報卡片';

  @override
  String get settingsPosterCardsSubtitle => '標題卡片的形狀與標籤';

  @override
  String get settingsHomeRowsSubtitle => '首頁顯示哪些列及其順序';

  @override
  String get settingsSearchStyle => '搜尋樣式';

  @override
  String get settingsSearchStyleSubtitle => '為搜尋選擇經典或新樣式';

  @override
  String get settingsSearchStyleNew => '新樣式';

  @override
  String get settingsSearchLayoutSubtitle => '不同來源的結果如何排列';

  @override
  String get settingsBatchDownloadStyleSubtitle => '批量取得劇集時面板的外觀';

  @override
  String get settingsHomeBanner => '首頁橫幅';

  @override
  String get settingsHomeBannerBlurb => '精選標題在首頁的顯示方式。';

  @override
  String get settingsHutatsuLogs => 'Hutatsu 日誌';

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
  String get echoLyricsEmpty => '尚無歌詞。為這首歌匯入 .lrc 檔案。';

  @override
  String get echoLyricsImport => '匯入 .lrc';

  @override
  String get echoLyricsInvalid => '無法將該檔案讀作歌詞。';

  @override
  String get echoLyricsPlain => '純歌詞（無時間軸）';

  @override
  String get echoLyricsBlocked => '這首歌的歌詞無法使用。';

  @override
  String get echoLyricsNotSaved => '此模式下不儲存：匯入的歌詞僅保留在記憶體中。';

  @override
  String get spoilerShield => '劇透防護';

  @override
  String get spoilerShieldSubtitle => '模糊尚未觀看的簡介和劇集圖片；點按顯示';

  @override
  String get spoilerHiddenTapToReveal => '劇透已隱藏 — 點按顯示';

  @override
  String get echoPersonalRadio => '個人電台';

  @override
  String get portableExportFile => '匯出開放格式 (JSON + CSV)';

  @override
  String get portableExportSubtitle => '你的資料以任何應用程式都能讀取的純表格形式匯出';

  @override
  String get portableExportTitle => '匯出開放格式？';

  @override
  String get portableExportWarning =>
      '這些檔案未加密：任何取得它們的人都能讀取你的清單、歷史記錄和設定。密碼和權杖不會包含在內。';

  @override
  String portableExportSaved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已將 $count 個匯出檔案儲存到 Downloads/Hutatsu。',
      one: '已將 $count 個匯出檔案儲存到 Downloads/Hutatsu。',
    );
    return '$_temp0';
  }

  @override
  String get humanErrorOffline => '沒有連線。請檢查網路後重試。';

  @override
  String get humanErrorTimeout => '耗時太長。請檢查連線後重試。';

  @override
  String get humanErrorRateLimited => '目前請求過多。請稍等片刻後重試。';

  @override
  String get humanErrorBlocked => '此來源正在阻擋請求。請在瀏覽器中開啟，或嘗試其他來源。';

  @override
  String get humanErrorNotFound => '未找到。請檢查連結，或嘗試其他來源。';

  @override
  String get humanErrorServer => '來源伺服器出現問題。請稍等片刻後重試。';

  @override
  String get humanErrorInvalid => '無法讀取該資料。請檢查連結，或嘗試其他來源。';

  @override
  String get humanErrorStorage => 'Hutatsu 無法儲存到此裝置。請釋放空間後重試。';

  @override
  String get humanErrorUnknown => '出現問題。請重試，或嘗試其他來源。';

  @override
  String get brightnessSwipe => '滑動調亮度';

  @override
  String get volumeSwipe => '滑動調音量';

  @override
  String get swapBrightnessVolumeSides => '交換亮度與音量兩側';

  @override
  String get gestureSensitivity => '手勢靈敏度';

  @override
  String get gestureSensitivityLow => '低';

  @override
  String get gestureSensitivityNormal => '正常';

  @override
  String get gestureSensitivityHigh => '高';

  @override
  String get modePresetTitle => 'Mode preset';

  @override
  String get detailOfflineTitle => '離線 — 正在顯示已儲存的詳情';

  @override
  String detailOfflineBody(String saved) {
    return '儲存於 $saved。重新連線前，集數、章節和進度可能不是最新的。';
  }

  @override
  String get detailOfflineJustNow => '剛剛';

  @override
  String detailOfflineMinutesAgo(int minutes) {
    return '$minutes 分鐘前';
  }

  @override
  String detailOfflineHoursAgo(int hours) {
    return '$hours 小時前';
  }

  @override
  String detailOfflineDaysAgo(int days) {
    return '$days 天前';
  }

  @override
  String get bulkSelect => '多選';

  @override
  String get newSmartList => '新增智慧清單';

  @override
  String get smartListName => '智慧清單名稱';

  @override
  String get addToCategory => '加入分類';

  @override
  String bulkRemoveConfirm(int count) {
    return '從清單中移除 $count 個標題？';
  }

  @override
  String get deleteSmartListConfirm => '刪除此智慧清單？標題仍保留在清單中。';

  @override
  String get music => '音樂';

  @override
  String get musicContinueListening => '繼續收聽';

  @override
  String get musicFavorites => '收藏';

  @override
  String get musicPlaylists => '你的播放清單';

  @override
  String get musicCreatePlaylist => '建立播放清單';

  @override
  String get musicPlaylistName => '播放清單名稱';

  @override
  String get musicAddToPlaylist => '加入播放清單';

  @override
  String get musicNoSource => '尚無音樂來源處於開啟狀態。加入 Echo 索引並開啟音樂擴充功能，以填滿此儀表板。';

  @override
  String get musicManageSources => '管理來源';

  @override
  String get musicSearchHint => '歌曲、專輯、藝人或播放清單';

  @override
  String get musicAll => '全部';

  @override
  String get musicSongs => '歌曲';

  @override
  String get musicEmptyFavorites => '尚無收藏。點按歌曲上的愛心將其保存在這裡。';

  @override
  String get musicEmptyHistory => '尚未播放任何內容。你播放的歌曲將顯示在這裡。';

  @override
  String get musicEmptyPlaylists => '尚無播放清單。建立一個並從搜尋中加入歌曲。';

  @override
  String get musicDownloadsNote => '尚無下載。從選單下載 LibriVox 有聲書，其章節將存放在這裡以便離線收聽。';

  @override
  String get musicDownloadUnavailable => '下載（尚未啟用）';

  @override
  String get musicClearHistory => '清除';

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
    return '通知，$count 則未讀';
  }

  @override
  String get markRead => '標為已讀';

  @override
  String get inboxDownloadDone => '下載完成';

  @override
  String get inboxDownloadFailed => '下載失敗';

  @override
  String inboxExtensionsUpdatedBody(int updated, int deferred) {
    return '$updated 個已更新 · $deferred 個需在來源中確認';
  }

  @override
  String get inboxPrivateHidden => '此模式下通知已隱藏。';

  @override
  String get syncCenterTitle => '同步';

  @override
  String get syncCenterTileHint => '同步狀態與衝突';

  @override
  String get syncCenterThisDevice => '此裝置';

  @override
  String get syncCenterOtherDevices => '其他裝置';

  @override
  String get syncCenterOtherDevicesBody =>
      '其他裝置未在此應用程式中註冊，因此無法在此列出。其他裝置的變更會作為衝突顯示在下方，或在該裝置同步時持有個人檔案租約。';

  @override
  String get syncCenterLastSyncNever => '此裝置尚未同步';

  @override
  String syncCenterLastSync(String time) {
    return '上次同步 $time';
  }

  @override
  String syncCenterPending(int count) {
    return '$count 項等待同步';
  }

  @override
  String syncCenterConflicts(int count) {
    return '衝突 ($count)';
  }

  @override
  String get syncCenterUpToDate => '全部已同步';

  @override
  String get syncCenterSyncNow => '立即同步';

  @override
  String get syncCenterSyncing => '同步中…';

  @override
  String get syncCenterPausedKids => '兒童個人檔案的同步已暫停。';

  @override
  String get syncCenterPausedIncognito => '無痕模式開啟時同步已關閉。無痕模式下不會同步任何內容。';

  @override
  String get syncCenterPausedGuest => '訪客使用的同步已暫停。登入後即可同步。';

  @override
  String get syncCenterPausedIdentity => '同步已暫停，直到個人檔案載入完成。';

  @override
  String get syncCenterPausedSignIn => '登入後可在裝置間同步。';

  @override
  String get syncCenterUnavailable => '同步目前無法使用。';

  @override
  String get syncCenterNoConflicts => '沒有衝突。與此裝置衝突的其他裝置變更將顯示在此處供你選擇。';

  @override
  String get syncCenterConflictTitle => '解決衝突';

  @override
  String get syncCenterConflictBody => '此項目在此裝置和其他裝置上都已變更。兩個版本均未被覆寫。';

  @override
  String get syncCenterKeepThisDevice => '保留此裝置的版本';

  @override
  String get syncCenterKeepOtherDevice => '保留其他裝置的版本';

  @override
  String get syncCenterConfirmKeepThis => '同步時，此裝置的版本將取代其他裝置的版本。';

  @override
  String get syncCenterConfirmKeepOther => '保留其他裝置的版本，此裝置的變更將被捨棄。';

  @override
  String get syncCenterDeleted => '已刪除';

  @override
  String get syncCenterEdited => '已編輯';

  @override
  String syncCenterServerVersion(int version) {
    return '版本 $version';
  }

  @override
  String syncCenterDetected(String time) {
    return '偵測於 $time';
  }

  @override
  String get syncCenterLeaseHeld => '某個個人檔案正在其他裝置上使用；部分變更正在等待。';

  @override
  String get syncCenterErrorGeneric => '上次同步未完成。變更仍在此裝置上排隊。';

  @override
  String get syncCollectionReadingHistory => '閱讀歷史';

  @override
  String get syncCollectionSeriesGroups => '系列分組';

  @override
  String get syncCollectionSubscriptions => '訂閱';

  @override
  String get syncCollectionBackup => '備份';

  @override
  String get accessibilityTitle => '無障礙';

  @override
  String get accessibilitySubtitle => '字體大小、對比度、動態效果和字幕';

  @override
  String get accessibilityBlurb => '先在預覽中試每個變更。在點按套用並確認之前不會改變任何內容；取消會捨棄草稿。';

  @override
  String get accessibilityPreview => '預覽';

  @override
  String get accessibilityPreviewSample => '敏捷的棕色狐狸跳過懶狗';

  @override
  String get accessibilityFontSize => '字體大小';

  @override
  String get accessibilityFontSizeHint => '應用程式文字大小，疊加在系統文字大小之上';

  @override
  String get accessibilityHighContrast => '高對比度';

  @override
  String get accessibilityHighContrastHint => '更強的次要文字和分隔線';

  @override
  String get accessibilityReduceMotion => '減少動態效果';

  @override
  String get accessibilityReduceMotionHint => '關閉清單動畫和其他動態';

  @override
  String get accessibilitySubtitleSize => '字幕大小';

  @override
  String get accessibilitySubtitleSizeHint => '播放器中的字幕文字大小；完整樣式保留在播放器中';

  @override
  String get accessibilityConfirmTitle => '套用這些變更嗎？';

  @override
  String get accessibilityConfirmBody => '這些無障礙設定將保存在此裝置上。';

  @override
  String get accessibilityConfirmSessionBody =>
      '無痕模式已開啟，因此這些設定僅適用於本次工作階段，不會儲存。';

  @override
  String get accessibilityBlocked => '只有已載入的成人設定檔才能變更無障礙設定。兒童設定檔和尚未載入的設定檔會被封鎖。';

  @override
  String get accessibilitySessionOnly => '無痕模式已開啟：變更僅適用於本次工作階段，不會儲存。';

  @override
  String get accessibilitySaved => '無障礙設定已儲存';

  @override
  String get accessibilitySessionApplied => '僅套用於本次工作階段';

  @override
  String get accessibilityUnsaved => '未儲存的變更 — 套用前僅為預覽';

  @override
  String get dataSaver => '省流量模式';

  @override
  String get dataSaverSubtitle => '一個開關在所有介面限制流量使用';

  @override
  String get dataSaverBlurb =>
      '省流量模式開啟時，Hutatsu 在以下所有介面都會少用流量。你儲存的設定不會被更動——關閉後會完全恢復原樣。';

  @override
  String get dataSaverEffectQuality => '自動畫質上限 480p';

  @override
  String get dataSaverEffectPrefetch => '詳情頁不做投機預載';

  @override
  String get dataSaverEffectImages => '海報和背景圖載入小一號尺寸';

  @override
  String get dataSaverEffectDownloads => '智慧下載和種子等待 Wi-Fi';

  @override
  String get dataSaverEffectTrailer => '詳情頁預告片不自動播放';

  @override
  String get dataSaverManualNote => '在播放器裡手動選擇更高畫質仍然可以——省流量只限制自動選擇。';

  @override
  String get scheduleExportFailed => '無法在此裝置上匯出日曆。';

  @override
  String get managedExtensionsChangelog => '更新日誌';

  @override
  String get echoLyricsTranslate => '翻譯';

  @override
  String get echoLyricsOffset => '偏移';

  @override
  String get echoLyricsTranslateFailed => '此歌詞無法翻譯。';

  @override
  String get audioEq => '音訊等化器';

  @override
  String get audioEqPresetFlat => '平坦';

  @override
  String get audioEqPresetDialog => '對話';

  @override
  String get audioEqPresetBass => '低音';

  @override
  String get audioEqPresetDetail => '細節';

  @override
  String get audioEqPresetNight => '夜間';

  @override
  String audioEqToast(String preset) {
    return '音訊等化器：$preset';
  }

  @override
  String get haptics => '觸感回饋';

  @override
  String get hapticIntensityLight => '輕';

  @override
  String get hapticIntensityFull => '強';

  @override
  String get spoilerShieldUnavailableSubtitle => '個人資料載入前無法使用。';

  @override
  String get spoilerShieldReveal => '點按顯示劇透';

  @override
  String get modeIndicatorOffline => '離線';

  @override
  String get themeAndColour => '主題與顏色';

  @override
  String get backgroundColour => '背景顏色';

  @override
  String get backgroundColourSubtitle => '位於每個畫面之後；開啟時首頁和詳情使用自適應色調。保持深色以便文字可讀';

  @override
  String get adaptiveColour => '自適應顏色';

  @override
  String get adaptiveColourSubtitle => '用海報顏色為首頁和詳情背景著色';

  @override
  String get posterAccent => '海報強調色';

  @override
  String get posterAccentSubtitle =>
      '強調色會跟隨首頁和詳情頁的海報。關閉則保留你選擇的顏色。電視、兒童檔案或無痕模式下不使用。';

  @override
  String get titleArtwork => '標題圖';

  @override
  String get titleArtworkSubtitle => '在詳情中顯示官方標題標誌，而不是純文字';

  @override
  String get appFont => '應用程式字型';

  @override
  String get appFontSubtitle => '應用程式中的所有內容都用此字型繪製';

  @override
  String get behaviour => '行為';

  @override
  String get reverseEpisodeListAlwaysOn => '一律反轉劇集清單';

  @override
  String get reverseEpisodeListSubtitle => '每個詳情畫面都從最新開始；清單按鈕仍可為本次造訪反轉';

  @override
  String get hapticFeedback => '觸覺回饋';

  @override
  String get hapticFeedbackSubtitle => '點按和手勢時輕微震動；兒童檔案或無痕模式下絕不震動';

  @override
  String get turnOffPureBlackBackgroundFirst => '請先關閉純黑背景';

  @override
  String backgroundColourPreview(String hueName) {
    return '$hueName · 預覽';
  }

  @override
  String get colourOrange => '橙';

  @override
  String get colourLime => '青檸綠';

  @override
  String get colourTeal => '藍綠';

  @override
  String get colourCyan => '青';

  @override
  String get colourAzure => '天藍';

  @override
  String get colourBlue => '藍';

  @override
  String get colourIndigo => '靛';

  @override
  String get colourViolet => '紫';

  @override
  String get colourMagenta => '洋紅';

  @override
  String get colourMuted => '低飽和';

  @override
  String get colourSoft => '柔和';

  @override
  String get colourRich => '濃郁';

  @override
  String get colourFull => '飽滿';

  @override
  String get colourDim => '暗';

  @override
  String get colourDeep => '深';

  @override
  String get colourMax => '最大';

  @override
  String get systemDefaultFontSubtitle => '手機預設字型';

  @override
  String get fontPreviewSubtitle => '觀看動畫、電影和影集';

  @override
  String get downloadsOnFirstUse => '首次使用時下載';

  @override
  String get fontDownloadFailed => '無法下載該字型——仍在線上嗎？';

  @override
  String get posterCardsTitle => '海報卡片';

  @override
  String get posterCardsSubtitle => '標題卡片的形狀和標籤';

  @override
  String get posterCardShape => '形狀';

  @override
  String get posterCardPortrait => '直式';

  @override
  String get posterCardLandscape => '橫式';

  @override
  String get posterCardLandscapeNote => '橫式會在可用時使用背景圖。否則完整顯示海報，不裁剪。';

  @override
  String get posterCardSizeSection => '大小';

  @override
  String get posterPortraitCardSize => '直式卡片大小';

  @override
  String get posterLandscapeCardSize => '橫式卡片大小';

  @override
  String get posterCardSizeNote => '卡片大小適用於應用程式中的所有海報列和網格。';

  @override
  String get posterCardTitleSection => '標題';

  @override
  String get posterTitlePlacement => '標題位置';

  @override
  String get posterTitlePlacementAutomatic => '自動';

  @override
  String get posterTitlePlacementInside => '圖片內';

  @override
  String get posterTitlePlacementBelow => '圖片下方';

  @override
  String get posterCardTitleArtwork => '標題美術字';

  @override
  String get posterCardTitleArtworkSubtitle => '可用時使用真實標誌，否則顯示文字';

  @override
  String get posterCardLabels => '標籤';

  @override
  String get posterSourceReportedSubtitle => '來源提供時顯示';

  @override
  String get posterSubDubBadge => '字幕 / 配音';

  @override
  String get posterScoreBadgeSubtitle => '可用時的目錄評分';

  @override
  String get posterGenreBadgeSubtitle => '第一個可用類型';

  @override
  String get posterGenreLandscapeOnlySubtitle => '僅橫式卡片可用';

  @override
  String get posterAdultBadge => '18+ 分級';

  @override
  String get posterAdultBadgeSubtitle => '僅適用於明確標記為成人的標題';

  @override
  String get posterWatchProgressBadge => '觀看進度';

  @override
  String get posterWatchProgressBadgeSubtitle => '僅當追蹤器提供已觀看數量時';

  @override
  String get posterCardSizeSmall => '小';

  @override
  String get posterCardSizeLarge => '大';

  @override
  String get modeKids => '兒童';

  @override
  String get modeKidsActive => '兒童模式已開啟';

  @override
  String get modeOffline => '離線';

  @override
  String get modeOfflineActive => '離線，無網路連線';

  @override
  String get coachMarkGotIt => '知道了';

  @override
  String get coachMarksSetting => '功能提示';

  @override
  String get coachMarksSettingSubtitle => '功能首次出現時顯示一次性提示';

  @override
  String get coachMarkSettingsSearchTitle => '快速找到任何設定';

  @override
  String get coachMarkSettingsSearchBody => '在上方搜尋框輸入，即可直接跳到某個設定，無需瀏覽所有部分。';

  @override
  String get coachMarkDownloadsTitle => '你的下載在這裡';

  @override
  String get coachMarkDownloadsBody => '下載的劇集和章節會顯示在這裡，可離線播放。開啟標題可管理其劇集。';

  @override
  String get globalCatalog => '全球目錄';

  @override
  String get globalCatalogUnavailable => '無法連線全球目錄。';

  @override
  String get detailEpisodeSourceMatrixTitle => '集數 × 來源可用性';

  @override
  String get detailEpisodeSourceMatrixNote =>
      '集數被解析或下載後，來源才會出現。未檢查的集數是未知，而非不可用；來源未出現在已解析清單中，並不證明它沒有該集。';

  @override
  String get detailEpisodeSourceAvailable => '可用';

  @override
  String get detailEpisodeSourceNotInResolve => '不在已解析清單中';

  @override
  String get detailEpisodeSourceUnknown => '未知';

  @override
  String get detailEpisodeSourceSubtitle => '字幕';

  @override
  String get detailEpisodeSourceSubtitleUnknown => '未知';

  @override
  String get detailEpisodeSourceSubtitleNone => '此來源無字幕';

  @override
  String get detailEpisodeSourceAudioUnknown => '未知';

  @override
  String detailEpisodeSourceUnknownEpisodes(int count) {
    return '$count 集尚未檢查';
  }

  @override
  String detailEpisodeSourceMoreSources(int count) {
    return '另有 $count 個已知來源未顯示';
  }

  @override
  String get localLibraryTitle => '本機書庫';

  @override
  String get localLibrarySubtitle => '此裝置上的 EPUB、CBZ 和 PDF 檔案';

  @override
  String get localLibraryImport => '匯入書籍';

  @override
  String get localLibraryEmpty => '尚無本機書籍。匯入 EPUB、CBZ 或 PDF 檔案。';

  @override
  String get localLibraryGateClosed => '此設定檔目前無法使用本機書庫。';

  @override
  String localLibraryNoReader(String format) {
    return '尚無 $format 閱讀器。檔案仍保留在本機書庫中。';
  }

  @override
  String get localLibraryDeleteTitle => '刪除這本書？';

  @override
  String get localLibraryDeleteBody => '匯入的檔案將從此裝置中刪除。';

  @override
  String get localLibraryDeleteFailed => '無法刪除這本書。';

  @override
  String get localLibraryImportFailed => '無法匯入該檔案。';

  @override
  String get localLibraryImported => '書籍已匯入';

  @override
  String get localLibraryAlreadyPresent => '這本書已在本機書庫中。';

  @override
  String get localLibraryOpenFailed => '無法開啟這本書。';

  @override
  String get subtitleStyleLocked => '兒童設定檔、無痕模式或設定檔載入期間，字幕樣式已鎖定。';

  @override
  String get supportSubtitle => '回報問題並準確預覽將傳送的內容。未經您的同意，任何內容都不會離開此裝置。';

  @override
  String get supportCategory => '類別';

  @override
  String get supportCategoryBug => '錯誤';

  @override
  String get supportCategoryCrash => '當機';

  @override
  String get supportCategoryPlayback => '播放';

  @override
  String get supportCategoryReader => '閱讀器';

  @override
  String get supportCategoryOther => '其他';

  @override
  String get supportNote => '發生了什麼？';

  @override
  String get supportNoteHint => '描述問題，以及您原本期望的結果。';

  @override
  String get supportContextTitle => '將傳送的內容資訊';

  @override
  String get supportIncludeLogs => '包含診斷記錄';

  @override
  String get supportIncludeLogsBody => '附上應用程式內記錄和上述內容資訊，以便重現問題。秘密資訊會在傳送前被隱藏。';

  @override
  String get supportSend => '傳送回報';

  @override
  String get supportShareText => '以文字分享';

  @override
  String supportCooldown(int seconds) {
    return '等待 $seconds 秒';
  }

  @override
  String get crashReportsBody => '傳送匿名當機回報';

  @override
  String get statsStreakToggle => '顯示連續紀錄';

  @override
  String get statsStreakToggleHint => '隱藏連續紀錄不會停止記錄，也不會刪除歷史。重新開啟即可看到真實天數。';

  @override
  String get becauseYouLessLikeThis => '減少這類推薦';

  @override
  String get becauseYouLessLikeThisDone => '好的，我們會減少這類推薦。';

  @override
  String get scheduleViewList => '列表';

  @override
  String get scheduleViewCalendar => '行事曆';

  @override
  String get scheduleWeekPrevious => '上一週';

  @override
  String get scheduleWeekNext => '下一週';

  @override
  String get scheduleWeekCurrent => '本週';

  @override
  String get scheduleCalendarEmptyDay => '沒有追蹤的集數';

  @override
  String get scheduleCalendarEmptyWeek => '本週沒有追蹤的集數';

  @override
  String get scheduleCalendarHidden => '兒童與無痕模式下不顯示週曆。';

  @override
  String get schedulePartialAiring => '部分播出資訊未能載入 — 此清單可能不完整。';

  @override
  String get modeIndicatorKids => '兒童';

  @override
  String get emailRequired => '電子郵件為必填';

  @override
  String get invalidEmail => '請輸入有效的電子郵件地址';

  @override
  String get passwordRequired => '密碼為必填';

  @override
  String get nameRequired => '姓名為必填';

  @override
  String get passwordWeak => '弱';

  @override
  String get passwordFair => '普通';

  @override
  String get passwordStrong => '強';

  @override
  String get passwordVeryStrong => '非常強';

  @override
  String get navStyleSection => '導覽樣式';

  @override
  String get navStyleDock => 'Dock';

  @override
  String get navStyleLiquidGlass => '液態玻璃';

  @override
  String get navGlassQualitySection => '玻璃品質';

  @override
  String get navGlassQualityPremium => '進階';

  @override
  String get navGlassQualityStandard => '標準';

  @override
  String get navGlassQualityPremiumSubtitle => '最細緻的玻璃效果';

  @override
  String get navGlassQualityStandardSubtitle => '更輕的效果，捲動更流暢';

  @override
  String get navGlassBlurBackground => '模糊背景';

  @override
  String get navGlassBlurBackgroundSubtitle => '柔化液態導覽列後面的圖稿';

  @override
  String get navLiquidBehavior => '導覽行為';

  @override
  String get navKeepExpanded => '保持導覽展開';

  @override
  String get navKeepExpandedSubtitle => '捲動時保持分頁和標籤可見';

  @override
  String get navNavbarVisibility => '導覽列可見性';

  @override
  String get navVisibilityOffDefault => '關（預設）';

  @override
  String get navVisibilityOff => '關';

  @override
  String get navVisibilitySubtitle => '使整個玻璃背景變暗，讓圖示更清晰。';

  @override
  String get navChangeContentMode => '變更內容模式';

  @override
  String get navGlassTint => '玻璃色調';

  @override
  String get navGlassTintSubtitle => '一起調整分頁列和模式按鈕。';

  @override
  String get navGlassTintWhite => '白色';

  @override
  String get navGlassTintBlack => '黑色';

  @override
  String navGlassTintBlackPercent(int percent) {
    return '$percent% 黑色色調';
  }

  @override
  String get downloadQueueTitle => '下載佇列';

  @override
  String get downloadQueueDragPriority => '拖曳以設定優先順序';

  @override
  String get downloadQueueWaitingWifi => '等待 Wi-Fi（計量連線）';

  @override
  String get downloadQueueQueued => '排隊中';

  @override
  String get downloadQueueFailedNoReason => '下載失敗。未記錄原因。';

  @override
  String downloadQueueSpaceDownloaded(String size) {
    return '已下載 $size';
  }

  @override
  String downloadQueueSpaceNeedsMore(String size) {
    return '佇列還需要約 $size';
  }

  @override
  String downloadQueueUnknownSizeQueued(int count) {
    return '$count 個排隊中，大小未知';
  }

  @override
  String downloadQueueUnknownSizeDownloaded(int count) {
    return '$count 個已下載，大小未知';
  }

  @override
  String get downloadQueueBlockedIdentity => '個人資料載入完成前，下載佇列無法使用。';

  @override
  String get downloadQueueBlockedIncognito => '無痕模式開啟時，下載佇列無法使用。';

  @override
  String get readerBookmarksNotes => '書籤與筆記';

  @override
  String get readerMarksSessionOnly => '僅限本次工作階段 — 不會儲存。';

  @override
  String get readerMarksEmpty => '本章尚無標記頁面。';

  @override
  String readerMarkPage(int page) {
    return '第 $page 頁';
  }

  @override
  String get readerMarkEditNote => '編輯筆記';

  @override
  String get readerMarkRemove => '移除標記';

  @override
  String readerMarkNoteOnPage(int page) {
    return '在第 $page 頁新增筆記';
  }

  @override
  String get readerBookmarkPage => '標記此頁';

  @override
  String get readerRemovePageBookmark => '移除頁面書籤';

  @override
  String readerMarkNoteTitle(int page) {
    return '筆記 · 第 $page 頁';
  }

  @override
  String get readerMarkNoteHint => '為此頁寫一則筆記';

  @override
  String get profileTurnOffWhoWatchingTitle => '關閉「誰在觀看」？';

  @override
  String get profileTurnOffWhoWatchingBody =>
      '應用程式將直接開啟目前的個人資料，啟動時不要求 PIN。在應用程式內切換個人資料時，PIN 仍保持啟用。';

  @override
  String get profileDeleteTitle => '刪除個人資料？';

  @override
  String profileDeleteBody(String name) {
    return '要從此帳戶中刪除 $name 及其儲存的清單和進度嗎？';
  }

  @override
  String profileRecoveryTitle(String name) {
    return '$name 僅在此手機上';
  }

  @override
  String get profileRecoveryBody =>
      '此個人資料不在雲端同步中。它可能是在離線時建立的，或已在另一台裝置上刪除。僅當你希望它出現在所有裝置上時才還原它。無論如何，其本機資料都是安全的。';

  @override
  String get profileDontAskAgain => '不再詢問';

  @override
  String get profileRestoreToCloud => '還原到雲端';

  @override
  String get profileRestoreFailed => '無法還原個人資料。請稍後再試。';

  @override
  String get profileWhoWatching => '誰在觀看？';

  @override
  String get profilePickUpLeftOff => '從上次停下的地方繼續。';

  @override
  String profileReadyNextWatch(String name) {
    return '準備好下一次觀看了嗎，$name？';
  }

  @override
  String get profileChooseWhoWatching => '選擇誰在觀看。每個個人資料都有自己的列表和進度。';

  @override
  String get profileAskWhoOnLaunch => '啟動時詢問誰在觀看';

  @override
  String get profileAskWhoOnLaunchSubtitle => '關閉後會直接開啟目前個人資料，即使它有 PIN 碼。';

  @override
  String get profileAskOnLaunch => '啟動時詢問';

  @override
  String get profileAskOnLaunchSubtitle => '應用程式開啟時顯示個人資料選擇器。';

  @override
  String get profileCreateAnother => '在此帳戶上建立另一個個人資料';

  @override
  String profileMaxReachedCount(int max) {
    return '已達到 $max 個個人資料上限';
  }

  @override
  String get profileMaxReached => '已達到個人資料上限';

  @override
  String get profileManageProfiles => '管理個人資料';

  @override
  String get profileOtherProfiles => '其他個人資料';

  @override
  String get profileCurrentProfile => '目前個人資料';

  @override
  String get profileSwitchProfileAction => '切換個人資料';

  @override
  String profileRecover(String name) {
    return '復原 $name';
  }

  @override
  String get profileAvailableDeviceOnly => '僅在此裝置上可用';

  @override
  String get profileLockedProfile => '已鎖定的個人資料';

  @override
  String profileSelectProfile(String name) {
    return '選擇個人資料 $name';
  }

  @override
  String profileEditNamed(String name) {
    return '編輯 $name';
  }

  @override
  String profileDeleteNamed(String name) {
    return '刪除 $name';
  }

  @override
  String get profileDefaultProfile => '預設個人資料';

  @override
  String get profileLockSaveRecoveryCode => '儲存您的復原代碼';

  @override
  String get profileLockRecoveryCodePrivateBody =>
      '請保密此代碼。如果忘記此個人檔案的 PIN，您將需要它。變更 PIN 會取代此代碼。';

  @override
  String get profileLockSavedIt => '我已儲存';

  @override
  String profileLockDigitsEntered(int count) {
    return '已輸入 $count 位數字';
  }

  @override
  String get profileLockBackspace => '退格';

  @override
  String get profileLockEnter46DigitPin => '輸入 4 位或 6 位 PIN。';

  @override
  String get profileLockPreviousPinBody => '如果此裝置在同步前使用不同的 PIN，也請輸入之前的 PIN。';

  @override
  String get profileLockPreviousPinHint => '此裝置之前的 PIN';

  @override
  String get profileLockForgotPin => '忘記 PIN？';

  @override
  String get profileLockEnterCurrentPin => '輸入您目前的 PIN。';

  @override
  String profileLockEnterAllDigits(int length) {
    return '輸入全部 $length 位數字。';
  }

  @override
  String get profileLockChoose46DigitPin => '選擇 4 位或 6 位 PIN。';

  @override
  String get profileLockRemoveTitle => '移除個人檔案鎖定';

  @override
  String get profileLockEnableFingerprint => '啟用指紋';

  @override
  String get profileLockCurrentPin => '目前 PIN';

  @override
  String get profileLockEnterNewPin => '輸入新 PIN';

  @override
  String get profileLockChooseNew46DigitPin => '選擇新的 4 位或 6 位 PIN';

  @override
  String get profileLockUseFingerprintOnPhone => '在此手機上使用指紋';

  @override
  String get profileLockFingerprintBody => '您的 PIN 仍可使用。其他裝置保留各自的設定。';

  @override
  String get profileLockChoosePinLength => '選擇 PIN 長度';

  @override
  String profileLockDigitsCount(int length) {
    return '$length 位數字';
  }

  @override
  String get profileLockUseKeypad => '使用 PIN 鍵盤';

  @override
  String get profileLockUseLegacyPin => '使用舊 PIN';

  @override
  String get profileLockEditCurrentPin => '編輯目前 PIN';

  @override
  String get profileLockChangePinLength => '變更 PIN 長度';

  @override
  String get profileLockRecoverTitle => '復原個人檔案 PIN';

  @override
  String get profileLockRecoverBody => '使用設定此個人檔案 PIN 時儲存的私密復原代碼。';

  @override
  String get profileLockRecoveryCodeHint => '復原代碼';

  @override
  String get profileLockNewPinHint => '新 PIN（4 位或 6 位數字）';

  @override
  String get profileLockResetPin => '重設 PIN';

  @override
  String get accountExportTitle => '匯出我的資料';

  @override
  String get accountExportBody =>
      '建立包含您的帳戶、個人資料、資料庫、歷史記錄、設定和通知的 JSON 檔案。密碼、權杖和秘密永不包含在內。來源設定因可能包含憑證而被省略——請使用備份與還原處理。';

  @override
  String get accountExportUnavailable => '目前無法匯出。未匯出任何內容。';

  @override
  String get accountExportShareSubject => 'Hutatsu 資料匯出';

  @override
  String get accountExportShareFailed => '無法分享匯出檔案。';

  @override
  String get accountDeleted => '您的帳戶已被刪除。';

  @override
  String get accountDeleteReauthFailed => '重新驗證失敗。您的帳戶未被刪除。';

  @override
  String get accountDeleteServerUnavailable => '伺服器上尚不支援刪除帳戶。您的帳戶未被刪除。';

  @override
  String get accountDeleteServerFailed => '伺服器無法刪除您的帳戶。帳戶未被刪除——請稍後再試。';

  @override
  String get accountDeleteMfaUnknown => '無法檢查雙重驗證狀態。您的帳戶未被刪除。';

  @override
  String get accountDeleteUnavailableProfile => '此個人資料或模式下無法刪除。您的帳戶未被刪除。';

  @override
  String get accountDeleteTitle => '刪除帳戶';

  @override
  String accountDeleteBody(String email) {
    return '這將永久刪除您的 Hutatsu 帳戶（$email）、所有個人資料、資料庫、歷史記錄和雲端資料，並從此裝置移除此帳戶。此操作無法復原。如需副本，請先匯出您的資料。';
  }

  @override
  String get accountDeleteTypeEmail => '輸入您的電子郵件以確認';

  @override
  String get accountDeleteTwoFactorCode => '雙重驗證碼';

  @override
  String get accountDeleteMfaUnavailable => '無法檢查雙重驗證狀態，因此目前無法刪除。您的帳戶未被刪除。';

  @override
  String get accountDeleting => '正在刪除…';

  @override
  String get accountDeleteMyAccount => '刪除我的帳戶';

  @override
  String get modePresetCinema => '影院';

  @override
  String get modePresetSaver => '省流';

  @override
  String get modePresetLight => '輕量';

  @override
  String modePresetApplyTitle(String name) {
    return '$name模式';
  }

  @override
  String get modePresetApplyBody => '將此預設套用到播放品質、自動播放、預告片與快轉設定？之後仍可個別修改各項。';

  @override
  String modePresetApplied(String name) {
    return '已套用$name模式';
  }

  @override
  String get modePresetLocked => '此個人資料已鎖定模式預設';

  @override
  String get modePresetIncognito => '無痕模式下不會儲存預設。';

  @override
  String get modePresetSomeLocked => '部分預設已對此個人資料鎖定。';

  @override
  String get settingsResetSection => '重設此部分';

  @override
  String get settingsResetSectionTitle => '重設此部分？';

  @override
  String get settingsResetSectionDone => '已將此部分重設為預設值';

  @override
  String get settingsResetSectionLocked => '此個人資料已鎖定重設';

  @override
  String get settingsPluginsSubtitle => '用於播放器、閱讀器等的宣告式外掛';

  @override
  String get settingsSourceSetupWizard => '來源設定精靈';

  @override
  String get settingsSourceSetupWizardSubtitle => '安裝擴充功能、檢查狀態、備援順序';

  @override
  String get settingsSourceHealthDashboard => '來源狀態面板';

  @override
  String get settingsSourceHealthDashboardSubtitle => '每個來源的狀態、延遲和上次可用時間';

  @override
  String get settingsSourceCatalogue => '來源目錄';

  @override
  String get hutatsuAccount => 'Hutatsu 帳戶';

  @override
  String get accountSyncCollectionsSubtitle => '選擇要同步的內容，或從伺服器刪除';

  @override
  String get accountPairTvSubtitle => '使用代碼將電視登入此帳戶';

  @override
  String get accountExportSubtitle => '帳戶資料的 JSON 副本，不含秘密';

  @override
  String get accountDeleteSubtitle => '永久刪除帳戶和雲端資料';

  @override
  String get sourcePriorityDeadReason => '最近無法使用';

  @override
  String sourcePriorityPlayedTimes(int count) {
    return '已播放$count次';
  }

  @override
  String get sourcePrioritySlow => '慢';

  @override
  String get sourcePriorityMoveFootnote =>
      '移動來源可將其固定在你放置的位置。其餘按實際對你有效的順序排序。在其詳情頁面固定的標題會忽略此清單。';

  @override
  String get sourcePriorityDragFootnote =>
      '拖動來源可將其固定在你放置的位置。其餘按實際對你有效的順序排序。在其詳情頁面固定的標題會忽略此清單。';

  @override
  String get sourcePriorityTryTopPrefix => '嘗試前';

  @override
  String get sourcePrioritySourceSingular => ' 個來源';

  @override
  String get sourcePrioritySourcePlural => ' 個來源';

  @override
  String get sourcePriorityTryFewer => '嘗試更少的來源';

  @override
  String get sourcePriorityTryMore => '嘗試更多的來源';

  @override
  String get sourcePriorityAutoResolveNote =>
      'Auto Resolve會按順序嘗試，並在第一個擁有該標題的來源處停止。數量越少，當沒有任何來源擁有時播放開始得越快。';

  @override
  String get sourcePriorityUnpinAll => '取消全部固定';

  @override
  String get sourcePriorityNoSources => '未安裝來源';

  @override
  String get sourcePriorityStopsHereMove => 'Auto Resolve在此停止 · 將一個上移即可使用';

  @override
  String get sourcePriorityStopsHereDrag => 'Auto Resolve在此停止 · 將一個向上拖動即可使用';

  @override
  String sourcePriorityMoveUp(String name) {
    return '上移$name';
  }

  @override
  String sourcePriorityMoveDown(String name) {
    return '下移$name';
  }

  @override
  String get authVerificationMisconfigured => '登入驗證設定不正確';

  @override
  String get authLoadSignInOptionsFailed => '無法載入登入選項。請檢查連線後再試。';

  @override
  String get authCheckEmailConfirm => '請查看信箱確認帳戶，然後登入。';

  @override
  String get authTooManyResetEmails => '重設郵件過多。請稍後再試。';

  @override
  String get authResetEmailFailed => '無法傳送重設郵件';

  @override
  String get authConfirmEmailFirst => '請先確認信箱，然後登入。';

  @override
  String get authReconnectNewServer => '無法登入。如果這是您第一次使用新伺服器，請重新建立帳戶。';

  @override
  String get authAccountMayExist => '使用此信箱的帳戶可能已存在。請嘗試登入。';

  @override
  String get authChooseStrongerPassword => '請選擇更強的密碼。';

  @override
  String get settingsWatchTracking => '觀看追蹤';

  @override
  String get settingsActivitySharing => '活動分享';

  @override
  String get settingsDiscordPresenceSubtitle => '在 Discord 上顯示你正在觀看的內容';

  @override
  String get contentWarningsTitle => '內容警告';

  @override
  String get contentWarningsSubtitle =>
      '電影或影集開始時顯示一張簡短卡片（暴力、粗口…）。僅用該標題的 IMDb id 查詢免費社群網站';

  @override
  String get watchPartyPresenceSubtitle => '在觀影派對中顯示我正在觀看（預設關閉）';

  @override
  String get discordLoginIncomplete => '無法完成 Discord 登入。請重試。';

  @override
  String get discordLoginFailed => 'Discord 登入失敗';

  @override
  String trackerAutoSyncBlurb(String name) {
    return '開始看一部動畫時它會被標記為「在看」，每看完一集計數都會更新，你為標題設定的狀態會推送到 $name。僅限動畫。';
  }

  @override
  String get authGifTooLarge => '這個 GIF 太大，無法安全最佳化。請嘗試更小的檔案。';

  @override
  String get authGifReadFailed => '無法讀取該 GIF 檔案。';

  @override
  String get readerLeftToRight => '從左到右';

  @override
  String get readerRightToLeft => '從右到左';

  @override
  String get readerFitContain => '完整顯示';

  @override
  String get readerFitWidth => '寬度';

  @override
  String get readerFitHeight => '高度';

  @override
  String get readerFitOriginal => '原始';

  @override
  String get readerFitSmart => '智慧';

  @override
  String get readerColorBlack => '黑色';

  @override
  String get readerColorWhite => '白色';

  @override
  String get readerColorGray => '灰色';

  @override
  String get readerColorSepia => '棕褐色';

  @override
  String get readerColorDark => '深色';

  @override
  String get readerColorPaper => '紙張';

  @override
  String get readerFilterGrayscale => '灰階';

  @override
  String get readerFilterInvert => '反色';

  @override
  String get readerLandscape => '橫向';

  @override
  String get readerFontSerif => '襯線';

  @override
  String get authPhotoFromGallery => '從相簿選擇照片';

  @override
  String get authAnimatedGifFile => '動態 GIF 檔案';

  @override
  String get authAlreadyHaveAccount => '已經有帳號了？';

  @override
  String get authCouldNotRestoreNames => '無法還原兩個名稱。請檢查你的連線。';

  @override
  String authCouldNotOpenProviderSignIn(String provider) {
    return '無法開啟 $provider 登入。請檢查連線後再試一次。';
  }

  @override
  String get authCouldNotLoadOtherSignIn => '無法載入其他登入選項。';

  @override
  String get authOrContinueWith => '或使用以下方式繼續';

  @override
  String get authLibraryBackupIncomplete => '資料庫備份未完成。請再試一次。';

  @override
  String get authLibrarySyncIncomplete => '資料庫同步未完成。請再試一次。';

  @override
  String authSessionExpiredReconnect(String account) {
    return '你的工作階段已過期。輸入密碼以重新連接 $account 並同步你的資料庫。';
  }

  @override
  String get authConnectionReady => '連線已就緒';

  @override
  String get authCheckingConnection => '正在檢查連線';

  @override
  String get authAllSetWelcomeBack => '一切就緒。歡迎回來！';

  @override
  String get authCouldntFinishConnecting => '無法完成連線';

  @override
  String get authGettingThingsReady => '正在準備…';

  @override
  String get authSavedDataStillHere => '你儲存的資料仍在這裡。連上網路後請再試一次。';

  @override
  String get authAccountListsStay => '你的帳號和清單會一直保留。';

  @override
  String get authTrackerConnectStartFailed => '無法開始。請再試一次。';

  @override
  String get authTrackerConnectReadFailed => '無法讀取追蹤器。請再試一次。';

  @override
  String get authCompleteSignInFailed => '無法完成登入。請取得新代碼後重試。';

  @override
  String get foreignImportUnavailableNoProfile => '個人資料載入前無法使用；訪客個人資料無法匯入';

  @override
  String get foreignImportUnavailableIncognito => '無痕模式開啟時無法使用';

  @override
  String get foreignImportSubtitleKidsBlocked => '先預覽；成人或未分級項目在兒童個人資料中仍被封鎖';

  @override
  String get foreignImportSubtitleToggleOff => '先預覽；在隱私中開啟18+開關之前，成人或未分級項目仍被封鎖';

  @override
  String get foreignImportSubtitleToggleOn => '先預覽；由於18+開關已開啟，可以新增成人項目';

  @override
  String get backupFileTooLargeToImport => '該檔案太大，無法匯入。';

  @override
  String get backupCouldNotReadThatFile => '無法讀取該檔案。';

  @override
  String get importFromAnotherAppQuestion => '從其他應用程式匯入？';

  @override
  String get importFromAnotherApp => '從其他應用程式匯入';

  @override
  String get addEntriesLabel => '新增項目';

  @override
  String foreignImportPreviewCounts(
    int entries,
    int duplicates,
    int invalid,
    int unsupported,
    int blocked,
    int total,
  ) {
    return '$entries個項目可新增。\n$duplicates個重複，$invalid個無效，$unsupported個不受支援的目錄，$blocked個被個人資料門封鎖（共查看$total個）。';
  }

  @override
  String get backupProfileChangedPreviewAgain => '個人資料已變更；請重新預覽該檔案。';

  @override
  String get importWasNotApplied => '匯入未套用。';

  @override
  String foreignImportAddedReport(int added, int alreadyPresent, int blocked) {
    return '已新增$added個，已存在$alreadyPresent個，已封鎖$blocked個。';
  }

  @override
  String get restoreStremioAddonsFailed => '無法還原 Stremio 附加元件。已保留目前的附加元件。';

  @override
  String get restoreSourcesLockedFailed => '此設定檔使用主設定檔的來源。';

  @override
  String get restoreSubscribedShowFailed => '一個訂閱的節目';

  @override
  String get restoreDeletedNotificationFailed => '一則已刪除的通知';

  @override
  String get restoreNotificationFailed => '一則通知';

  @override
  String get restoreProfileSourceListsFailed => '個人資料來源列表';

  @override
  String restoreSourceReposFailed(String name) {
    return '$name 倉庫';
  }

  @override
  String restoreSourceRepoFailed(String name, String detail) {
    return '$name 倉庫：$detail';
  }

  @override
  String restoreProviderRepoFailed(String detail) {
    return '供應商倉庫：$detail';
  }

  @override
  String restoreSourceRepositoryFailed(String name, String detail) {
    return '$name 倉庫：$detail';
  }

  @override
  String restoreSourceExtensionFailed(String name, String detail) {
    return '$name 擴充功能：$detail';
  }

  @override
  String restoreSourceScraperFailed(String name, String detail) {
    return '$name 擷取器：$detail';
  }

  @override
  String restoreSourceExtensionUnclaimedFailed(String name, String detail) {
    return '$name 擴充功能：$detail（個人檔案尚未認領此倉庫）';
  }

  @override
  String restoreSourcePluginFailed(String name, String detail) {
    return '$name 外掛：$detail';
  }

  @override
  String restoreSourceItemFailed(String name, String detail) {
    return '$name 來源：$detail';
  }

  @override
  String restoreNovelSourceFailed(String detail) {
    return '小說來源：$detail';
  }

  @override
  String restoreProviderFailed(String detail) {
    return '供應商：$detail';
  }

  @override
  String restoreSmartCollectionsRefused(int imported, int refused) {
    return '智慧收藏：已還原 $imported 個，拒絕 $refused 個（其他個人檔案、損壞或超出上限）。';
  }

  @override
  String get stremioInstallInvalidUrl => '外掛 URL 無效';

  @override
  String get stremioInstallUrlScheme => '外掛 URL 必須以 http:// 或 https:// 開頭';

  @override
  String get stremioInstallAlreadyInstalled => '外掛已安裝';

  @override
  String get stremioInstallCatalogueUnavailable => '目錄無法使用';

  @override
  String get stremioInstallManifestIdentityChanged =>
      '此外掛現在回報不同的身分。請在「來源」中重新設定或刪除它。';

  @override
  String get stremioInstallManifestRefreshFailed => '無法重新整理此外掛的資訊清單。';

  @override
  String get stremioInstallAddonNotInstalled => '外掛尚未安裝';

  @override
  String get stremioInstallAddonUrlUnavailable => '外掛 URL 無法使用';

  @override
  String get stremioInstallSecureStorageUnavailable => '安全儲存空間無法使用';

  @override
  String get stremioInstallAddonNoLongerAvailable => '外掛已無法使用';

  @override
  String get stremioInstallCatalogueNoLongerAvailable => '目錄已無法使用';

  @override
  String get stremioInstallGenreNoLongerAvailable => '類型已無法使用';

  @override
  String get stremioInstallAddonChangedWhileLoading => '外掛在載入期間發生變化';

  @override
  String get stremioInstallTitleUnavailable => '標題無法使用';

  @override
  String get stremioInstallConfigurationSwitchFailed => '無法切換外掛設定';

  @override
  String get stremioInstallConfigurationChangedRetry => '外掛設定已變更；請重試';

  @override
  String get stremioInstallInvalidConfiguration => '外掛設定無效';

  @override
  String get stremioInstallConfigurationSaveFailed => '無法儲存外掛設定';

  @override
  String get stremioInstallRequestFailed => '外掛請求失敗';

  @override
  String get novelTranslationTitle => '小說翻譯';

  @override
  String get novelTranslationChapterAction => '翻譯本章';

  @override
  String get novelTranslationSelectionAction => '翻譯所選文字';

  @override
  String get novelTranslationNoTargetLanguage => '請先在翻譯設定中選擇目標語言。';

  @override
  String get novelTranslationSurfaceDisabled => '小說翻譯已在翻譯設定中關閉。';

  @override
  String get novelTranslationEmptyText => '沒有可翻譯的文字。';

  @override
  String get novelTranslationProviderError => '提供方無法翻譯此文字。請檢查連線和提供方設定。';

  @override
  String get novelTranslationTruncated => '本章很長，因此只翻譯了開頭部分。';

  @override
  String get translationSection => '翻譯';

  @override
  String get translationSourceLanguage => '來源語言';

  @override
  String get translationTargetLanguage => '目標語言';

  @override
  String get translationProvider => '線上提供方';

  @override
  String get translationInvalidInstanceUrl => '請輸入有效的實例 URL（https://…），或留空。';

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
  String get sourceSettingsScope => '僅適用於此來源，對此裝置上的每個個人資料都有效。重設將恢復來源的預設值。';

  @override
  String get sourcePrefsScope => '由該來源本身儲存，並由此裝置上的每個個人資料共享。';

  @override
  String get couldNotLoadSourceSettings => '無法載入此來源的設定。請確認來源已啟用，然後重試。';

  @override
  String get sourceSettingsSaveFailed => '無法儲存此來源的設定。請重試。';

  @override
  String get sourceSettingsCheckFailed => '無法檢查此來源的設定。點按重試。';

  @override
  String nSelected(int count) {
    return '已選 $count 項';
  }

  @override
  String get linkCopied => '連結已複製';

  @override
  String get shareIncognitoWarning => '無痕模式已開啟——此連結仍會離開應用程式。';

  @override
  String bulkMarkAborted(int count) {
    return '中途停止——個人資料已變更，已標記 $count 項';
  }
}
