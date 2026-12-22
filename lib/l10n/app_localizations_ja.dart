// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Japanese (`ja`).
class AppLocalizationsJa extends AppLocalizations {
  AppLocalizationsJa([String locale = 'ja']) : super(locale);

  @override
  String get metadataSources => 'メタデータの出典';

  @override
  String get metadataCover => 'ポスター';

  @override
  String metadataConflict(String field) {
    return '出典で異なります: $field';
  }

  @override
  String metadataUnknown(String fields) {
    return 'まだ不明: $fields';
  }

  @override
  String get cancel => 'キャンセル';

  @override
  String get ok => 'わかりました';

  @override
  String get save => '保存';

  @override
  String get close => '閉じる';

  @override
  String get retry => '再試行';

  @override
  String get search => '検索';

  @override
  String get gifPickerTitle => 'GIFを選択';

  @override
  String get gifPickerSearchHint => 'KLIPYで検索';

  @override
  String get gifPickerUnavailable => '現在GIF検索は利用できません。';

  @override
  String get gifPickerSignIn => 'GIFを検索するにはログインしてください。';

  @override
  String get gifPickerLoadFailed => 'GIFを読み込めませんでした。接続を確認してください。';

  @override
  String get gifPickerSearchPrompt => 'GIFを検索';

  @override
  String get gifPickerNoResults => 'GIFが見つかりません';

  @override
  String get gifPickerSelect => 'GIFを選択';

  @override
  String gifPickerSelectTitle(String title) {
    return '$titleを選択';
  }

  @override
  String get gifPickerPoweredBy => 'Powered by KLIPY';

  @override
  String get off => 'オフ';

  @override
  String get on => 'オン';

  @override
  String get done => '完了';

  @override
  String get next => '次へ';

  @override
  String get back => '戻る';

  @override
  String get bootStageFirebase => 'Firebase';

  @override
  String get bootStageAppleTv => 'Apple TV';

  @override
  String get bootStageOfflineProbe => '接続確認';

  @override
  String get bootStageMediaKit => 'メディアプレーヤー';

  @override
  String get bootStageHive => 'ローカルストレージ';

  @override
  String get bootStageSupabase => 'クラウド同期';

  @override
  String get bootStageStarting => '起動中…';

  @override
  String bootStageFailed(String stage) {
    return '$stage を開始できませんでした';
  }

  @override
  String get bootContinue => '続ける';

  @override
  String bootRetryWithCount(int count) {
    return '再試行（残り $count 回）';
  }

  @override
  String bootFallbackNote(String stage) {
    return '$stage なしで続行します — バックグラウンドで再試行します。';
  }

  @override
  String bootFallbackNoteGeneric(String stage) {
    return '$stage なしで続行します。';
  }

  @override
  String get edit => '編集';

  @override
  String get delete => '削除';

  @override
  String get share => '共有';

  @override
  String get copy => 'コピー';

  @override
  String get play => '再生';

  @override
  String get pause => '一時停止';

  @override
  String get yes => 'はい';

  @override
  String get no => 'いいえ';

  @override
  String get all => 'すべて';

  @override
  String get none => 'なし';

  @override
  String get auto => 'オート';

  @override
  String get add => '追加';

  @override
  String get remove => '解除';

  @override
  String get install => 'インストール';

  @override
  String get uninstall => 'アンインストール';

  @override
  String get reset => 'リセット';

  @override
  String get clear => 'クリア';

  @override
  String get resume => '再開';

  @override
  String get download => 'ダウンロード';

  @override
  String get update => '更新';

  @override
  String get apply => '適用';

  @override
  String get enable => '有効にする';

  @override
  String get create => '作成';

  @override
  String get rename => '名前を変更';

  @override
  String get move => '移動';

  @override
  String get join => '参加';

  @override
  String get leave => '退出';

  @override
  String get skip => 'スキップ';

  @override
  String get later => '後で';

  @override
  String get dismiss => '閉じる';

  @override
  String get dragDownToDismiss => 'Drag down to dismiss';

  @override
  String get releaseToDismiss => 'Release to dismiss';

  @override
  String get refresh => '更新';

  @override
  String get more => 'その他';

  @override
  String get info => '情報';

  @override
  String get filter => 'フィルター';

  @override
  String get bookmarked => 'Bookmarked';

  @override
  String get bookmarkChapter => 'Bookmark chapter';

  @override
  String get removeChapterBookmark => 'Remove chapter bookmark';

  @override
  String get noBookmarkedChapters => 'No bookmarked chapters';

  @override
  String get connect => '接続';

  @override
  String get disconnect => '切断';

  @override
  String get signIn => 'サインイン';

  @override
  String get logOut => 'ログアウト';

  @override
  String get tryAgain => '再試行';

  @override
  String get showDetails => '詳細を表示';

  @override
  String get hideDetails => '詳細を隠す';

  @override
  String get notNow => '今はしない';

  @override
  String get change => '変更';

  @override
  String get go => '移動';

  @override
  String get read => '読む';

  @override
  String get web => 'ウェブ';

  @override
  String get live => 'ライブ';

  @override
  String get sub => 'サブ';

  @override
  String get dub => '吹き替え版';

  @override
  String get nsfw => 'NSFW';

  @override
  String get system => 'システム';

  @override
  String get custom => 'カスタム';

  @override
  String get customRange => 'Custom range';

  @override
  String get defaultLabel => 'デフォルト';

  @override
  String get selected => '選択中';

  @override
  String get loading => '読み込み中…';

  @override
  String get searching => '検索中';

  @override
  String get searchingEllipsis => '検索中…';

  @override
  String get downloading => 'ダウンロード中…';

  @override
  String get updating => '更新中…';

  @override
  String get testing => 'テスト中…';

  @override
  String get searchOk => 'Search OK';

  @override
  String get working => '正常';

  @override
  String get dead => '不通';

  @override
  String get error => 'エラー';

  @override
  String get appLanguage => 'アプリの言語';

  @override
  String get appLanguageSubtitle => 'インターフェース言語';

  @override
  String get appLanguageSystem => 'システム（自動）';

  @override
  String appLanguageSystemSubtitle(String name) {
    return 'システム（$name）';
  }

  @override
  String get appLanguageKeywords =>
      '言語 ロケール 翻訳 i18n インターフェース 日本語 中国語 スペイン語 ドイツ語 フランス語 イタリア語 language locale translation japanese chinese spanish german french italian';

  @override
  String get settingsTitle => '設定';

  @override
  String get settingsSearchHint => '設定を検索';

  @override
  String settingsNoMatch(String query) {
    return '「$query」に一致する設定はありません';
  }

  @override
  String get settingsSectionAccount => 'アカウントと同期';

  @override
  String get settingsSectionSources => '出典';

  @override
  String get settingsSectionPlayback => '再生';

  @override
  String get settingsSectionReading => '読書';

  @override
  String get settingsSectionHistory => '履歴';

  @override
  String get settingsSectionDownloads => 'ダウンロード';

  @override
  String get settingsSectionInterface => 'インターフェース';

  @override
  String get settingsSectionNotifications => '通知';

  @override
  String get settingsSectionAdvanced => '詳細設定';

  @override
  String get settingsSectionAbout => 'このアプリについて';

  @override
  String get settingsSectionAccountSummary => 'トラッカー、Discord、バックアップ、同期';

  @override
  String get settingsSectionSourcesSummary => 'プロバイダー、使用中のソース、更新';

  @override
  String get settingsSectionPlaybackSummary => '画質、自動再生、速度';

  @override
  String get settingsSectionReadingSummary => 'マンガ・小説リーダーの初期設定';

  @override
  String get settingsSectionHistorySummary => '視聴した作品';

  @override
  String get settingsSectionDownloadsSummary => 'ダウンロード、ストレージ、トレント';

  @override
  String get settingsSectionInterfaceSummary => '外観、言語、検索レイアウト';

  @override
  String get settingsSectionNotificationsSummary => '新エピソードの通知';

  @override
  String get settingsSectionAdvancedSummary => 'DNS、プライバシー、ログ';

  @override
  String get settingsSectionAboutSummary => '更新、サポート、バージョン';

  @override
  String get couldNotExportLogs => 'ログを書き出せませんでした';

  @override
  String get logsShareSubject => 'Hutatsu のログ';

  @override
  String get signInSubtitle => 'リスト・履歴・続きから再生を同期';

  @override
  String get signInSubtitleTv => 'リストと続きから再生を同期';

  @override
  String get connections => '連携';

  @override
  String get discord => '不和';

  @override
  String get discordSubtitle => 'Rich Presence — 視聴中の作品を表示';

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
  String get watchParty => '同時視聴';

  @override
  String get watchPartySubtitle => '友達と同時視聴ルームを作成・参加';

  @override
  String get signInToWatchTogether => 'サインインして一緒に視聴';

  @override
  String get syncLibraryToCloud => 'ライブラリをクラウドに同期';

  @override
  String get syncLibraryToCloudSubtitle => '履歴とリストをこのアカウントへ再アップロード';

  @override
  String get signInFirst => '先にサインインしてください';

  @override
  String get reconnectToSyncLibrary => '再接続してライブラリを同期してください。';

  @override
  String get syncingLibraryToCloud => 'ライブラリをクラウドに同期中…';

  @override
  String get backupAndRestore => 'バックアップと復元';

  @override
  String get backupAndRestoreSubtitle => 'ソース、リスト、設定を保存';

  @override
  String get providers => 'プロバイダー';

  @override
  String providersEnabledCount(int count) {
    return '$count件有効';
  }

  @override
  String get activeSource => '使用中のソース';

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
  String get sourceHealth => 'ソースの状態';

  @override
  String get sourceHealthSubtitle => 'どのソースが使えるか確認';

  @override
  String get sourceUpdates => 'ソースの更新';

  @override
  String get sourceUpdatesSubtitle => 'インストール済みソースに更新があるとき通知';

  @override
  String get autoUpdateExtensions => '拡張機能を自動更新';

  @override
  String get autoUpdateExtensionsSubtitle => '起動時にインストール済みソースを自動更新';

  @override
  String get playback => '再生';

  @override
  String get playbackSubtitle => '画質、自動再生、速度';

  @override
  String get reader => 'リーダー';

  @override
  String get readerSubtitle => 'マンガ・小説の初期設定';

  @override
  String get history => '履歴';

  @override
  String get historySubtitle => '視聴した作品';

  @override
  String get downloads => 'ダウンロード';

  @override
  String get downloadsSubtitle => 'ダウンロードしたエピソードを管理';

  @override
  String get downloadsSubtitleTv => 'オフラインで視聴';

  @override
  String get storage => 'ストレージ';

  @override
  String get storageSubtitle => 'アプリの使用容量を管理';

  @override
  String get torrents => 'トレンド';

  @override
  String get torrentsSubtitle => 'ストリーミングとデータ設定';

  @override
  String get appearance => '外観';

  @override
  String get appearanceSubtitle => 'アクセントカラー、ポスターバッジ';

  @override
  String get searchLayout => '検索レイアウト';

  @override
  String get searchLayoutSubtitle => '複数ソースの結果の表示方法';

  @override
  String get searchLayoutBlurb =>
      '複数ソースの結果の表示方法です。縦＝ソースごとにグリッド、横＝ソースごとに横スクロール行。';

  @override
  String get searchLayoutVertical => '縦（グリッド）';

  @override
  String get searchLayoutHorizontal => '横（行）';

  @override
  String get batchDownloadStyle => '一括ダウンロードの見た目';

  @override
  String get batchDownloadStyleSubtitle => '複数エピソードシートの見た目';

  @override
  String get batchDownloadStyleBlurb =>
      'シーズン全体をダウンロードするときに出るシートです。内容は同じで、選び方だけが違います。';

  @override
  String get batchDownloadClassic => 'クラシック';

  @override
  String get batchDownloadClassicBlurb => 'エピソードごとのサムネイルグリッド付きのフルシート。';

  @override
  String get batchDownloadMinimal => 'ミニマル';

  @override
  String get batchDownloadMinimalBlurb => '数字ホイールで取得する話数を選びます。';

  @override
  String get notifications => '通知';

  @override
  String get notificationsSubtitle => '登録作品の新エピソード通知';

  @override
  String get dns => 'DNS';

  @override
  String get dnsSubtitle => 'CS ソースの ISP ブロックを回避';

  @override
  String get dnsBlurb =>
      'CloudStream ソース向けの暗号化 DNS。ISP のブロック回避に役立ちます。オフ＝通常の接続。';

  @override
  String get dnsOffTvSubtitle => 'オフ · CS ソースの ISP ブロックを回避';

  @override
  String get privacy => 'プライバシー';

  @override
  String get privacySubtitle => 'NSFW ソース';

  @override
  String get shareLogs => 'ログを共有';

  @override
  String get shareLogsSubtitle => '不具合調査用の診断ログを送信';

  @override
  String get sendingReport => 'Sending report…';

  @override
  String get reportSent => 'Report sent';

  @override
  String reportSentBody(String ref) {
    return 'Thanks. If you tell us what happened, quote this code: $ref';
  }

  @override
  String get about => 'このアプリについて';

  @override
  String versionLabel(String version) {
    return 'v$version';
  }

  @override
  String get contributors => '貢献者';

  @override
  String get website => 'ウェブサイト';

  @override
  String get communityChat => 'コミュニティチャット';

  @override
  String get joinTheServer => 'サーバーに参加';

  @override
  String get viewTheSourceCode => 'ソースコードを見る';

  @override
  String get howItWorks => '使い方';

  @override
  String get howItWorksSubtitle => '初めての方向けの短いガイド';

  @override
  String get checkForUpdates => '更新を確認';

  @override
  String get checkForUpdatesSubtitle => 'GitHub から最新版を入手';

  @override
  String get checkingForUpdates => '更新を確認中…';

  @override
  String get betaUpdates => 'ベータ更新';

  @override
  String get betaUpdatesSubtitle => '先行ビルドを早めに入手 — 不安定な場合があります';

  @override
  String get supportTheApp => 'アプリを支援';

  @override
  String get buyMeACoffee => 'コーヒーをおごる';

  @override
  String get leadDeveloper => 'リード開発者';

  @override
  String get addCloudStreamRepository => 'CloudStream リポジトリを追加';

  @override
  String get installCloudStreamSources => 'CloudStream ソースをインストール';

  @override
  String get connectionsTvSubtitle => 'AniList、MyAnimeList、Simkl';

  @override
  String get profile => 'プロフィール';

  @override
  String get profileLock => 'プロフィールロック';

  @override
  String get profileLockSubtitle => 'このプロフィールを開く前にPINを要求';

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
  String get changeProfile => 'プロフィールを切り替えますか？';

  @override
  String get chooseWhoIsWatching => '視聴者を選択してください。';

  @override
  String get home => 'ホーム';

  @override
  String get myList => 'マイリスト';

  @override
  String get forYou => 'あなた向け';

  @override
  String get browseTab => 'ブラウズ';

  @override
  String get explore => 'Explore';

  @override
  String get menu => 'Menu';

  @override
  String get schedule => 'スケジュール';

  @override
  String get scheduleExportIcs => 'カレンダーを書き出す (.ics)';

  @override
  String get scheduleExportIcsBlocked =>
      'キッズプロフィール、シークレットモード、プロフィール読み込み前はカレンダーを書き出せません。';

  @override
  String get scheduleExportIcsEmpty => '書き出す予定はまだありません。';

  @override
  String get scheduleExportIcsFailed => 'カレンダーの書き出しに失敗しました。';

  @override
  String get scheduleExportBlocked =>
      'このプロフィールのプライバシー保護のため、カレンダーの書き出しは現在利用できません。';

  @override
  String get scheduleExportEmpty => '書き出せるフォロー中のエピソードはまだありません。';

  @override
  String get pressBackAgainToExit => 'もう一度 BACK で終了';

  @override
  String get pressBackAgainToExitTv => 'もう一度戻るで終了';

  @override
  String get selectSource => 'ソースを選択';

  @override
  String get accentWallpaper => '壁紙';

  @override
  String get accentCoral => 'コーラル';

  @override
  String get accentBlue => 'ブルー';

  @override
  String get accentViolet => 'バイオレット';

  @override
  String get accentEmerald => 'エメラルド';

  @override
  String get accentAmber => 'アンバー';

  @override
  String get accentRose => '薔薇';

  @override
  String get accentCyan => 'シアン';

  @override
  String get accentCrimson => 'クリムゾン';

  @override
  String get shaderOff => 'オフ';

  @override
  String get shaderOffDesc => '補正なし';

  @override
  String get shaderSharpen => 'シャープ';

  @override
  String get shaderSharpenDesc => '細部を復元 — きれいなソース向き';

  @override
  String get shaderDeblur => 'デブラー';

  @override
  String get shaderDeblurDesc => 'やさしく復元 — ぼやけたソース向き';

  @override
  String get shaderDenoise => 'ノイズ除去';

  @override
  String get shaderDenoiseDesc => '粒子を軽減 — 圧縮ソース向き';

  @override
  String get shaderTierHigh => 'ハイエンド GPU';

  @override
  String get shaderTierHighDesc => '重い VL アップスケーラー＋HQ 拡大 — 高性能 GPU 向け';

  @override
  String get shaderTierMid => 'ミッドレンジ GPU';

  @override
  String get shaderTierMidDesc => '軽いアップスケーラー＋デバンド — 多くの端末で滑らか';

  @override
  String get playerInfoResolution => '解像度';

  @override
  String get playerInfoSource => 'ソース';

  @override
  String get playerInfoQuality => '画質';

  @override
  String get playerInfoVideoCodec => '映像コーデック';

  @override
  String get playerInfoAudioCodec => '音声コーデック';

  @override
  String get playerInfoFrameRate => 'フレームレート';

  @override
  String get playerInfoVideoBitrate => '映像ビットレート';

  @override
  String get playerInfoBuffer => 'バッファ';

  @override
  String get playerInfoDroppedFrames => 'ドロップフレーム';

  @override
  String get playerInfoDecoder => 'デコーダ';

  @override
  String get playerInfoSpeed => '速度';

  @override
  String get playerInfoAudioTrack => '音声トラック';

  @override
  String get playerInfoSubtitleTrack => '字幕トラック';

  @override
  String get playerInfoAudioBoost => '音声ブースト';

  @override
  String get statusPlanToWatch => '視聴予定';

  @override
  String get statusWatching => '視聴中';

  @override
  String get statusCompleted => '完了';

  @override
  String get statusPaused => '一時中断';

  @override
  String get statusDropped => '視聴中止';

  @override
  String get statusPlanning => '予定';

  @override
  String get statusReading => '読書中';

  @override
  String get statusPlanToRead => '読書予定';

  @override
  String providerHavingAMoment(String name) {
    return '$name は少し休憩中です';
  }

  @override
  String get providerHavingAMomentBody =>
      '今は応答していません。少し待つか、設定でメタデータ提供元を切り替えてください。';

  @override
  String sourceNotAnswering(String name) {
    return '$name が応答しません';
  }

  @override
  String get sourceNotAnsweringBody =>
      'ダウンしているか、リクエストを拒否している可能性があります。再試行するか、上部でソースを切り替えてください。';

  @override
  String providerNeedsBreather(String name) {
    return '$name は一息つきたいようです';
  }

  @override
  String providerNeedsBreatherBody(int seconds) {
    return '少し送りすぎました。$seconds秒後に再試行してください。';
  }

  @override
  String get showingWhatWeHave =>
      'ダウンしているか、ネットワークが遮断しているかもしれません。取得済みの情報はこちらです。';

  @override
  String get titleLanguage => 'タイトルの言語';

  @override
  String get titleLanguageSubtitle => 'AniList のタイトルの表示方法';

  @override
  String get titleLanguageNative => '原語';

  @override
  String get homeRowsLayout => '編集中';

  @override
  String get homeRows => 'ホームをカスタマイズ';

  @override
  String get homeRowsSubtitle => 'ホームに表示する行を選択';

  @override
  String get homeRowsFromYourLists => 'リストから';

  @override
  String get homeRowsDiscover => '見つける';

  @override
  String get homeRowsHelp => 'ドラッグで並べ替え。オフにすると行が非表示になります。';

  @override
  String homeRowTrackerContinue(String tracker) {
    return '$trackerで続きを見る';
  }

  @override
  String get trackerCaughtUp => '最新話まで視聴済み';

  @override
  String get homeRowNewEpisodes => '新着エピソード';

  @override
  String get modeStreaming => 'ストリーミング';

  @override
  String get modeManga => 'マンガ';

  @override
  String get modeNovel => '小説';

  @override
  String get relativeToday => '今日';

  @override
  String get relativeYesterday => '昨日';

  @override
  String relativeDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count日前',
      one: '$count日前',
    );
    return '$_temp0';
  }

  @override
  String relativeWeeksAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count週間前',
      one: '$count週間前',
    );
    return '$_temp0';
  }

  @override
  String relativeMonthsAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countか月前',
      one: '$countか月前',
    );
    return '$_temp0';
  }

  @override
  String relativeYearsAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count年前',
      one: '$count年前',
    );
    return '$_temp0';
  }

  @override
  String get bootErrorTitle => 'Hutatsu の起動が完了しませんでした';

  @override
  String get bootErrorBody =>
      'この端末に保存されたデータが原因で開けません。データは失われていません。アカウントとクラウド同期分はそのままです。';

  @override
  String get resetAppData => 'アプリデータをリセット';

  @override
  String get resetAppDataTitle => 'アプリデータをリセットしますか？';

  @override
  String get resetAppDataBody =>
      'Hutatsu がこの端末に保存したデータを消して、まっさらな状態で起動できるようにします。\n\nアカウントとクラウド同期分はそのままです。再サインインすればライブラリが戻ります。';

  @override
  String get resetAppDataDone => 'Hutatsu を完全に終了して、もう一度開いてください。';

  @override
  String get detailsCopied => '詳細をコピーしました — こちらへ送ってください';

  @override
  String get copyDetails => '詳細をコピー';

  @override
  String get goodToHaveYouHere => 'ようこそ。';

  @override
  String get onboardingIntro => 'アニメ、マンガ、小説をひとつのアプリで。好きなように設定できます。';

  @override
  String get youChooseWhatsInside => '中身は自分で選べます';

  @override
  String get addTheSourcesYouWant => '使いたいソースを追加 — 手順はこちら。';

  @override
  String get openProviders => 'プロバイダーを開く';

  @override
  String get pickStreamingMangaOrNovels => '配信、マンガ、小説から選ぶ';

  @override
  String get pasteInARepositoryLink => 'リポジトリのリンクを貼り付ける';

  @override
  String get browseAndGrab => '見て、良さそうなものを入れる';

  @override
  String get readyWhenYouAre => '準備ができたらどうぞ。';

  @override
  String get addSourcesNow => '今すぐソースを追加';

  @override
  String get illDoItLater => '後でする';

  @override
  String get howToUseTheApp => 'アプリの使い方';

  @override
  String get aFewTapsToAnything => '数タップで目的の操作へ。';

  @override
  String get findSomething => '作品を探す';

  @override
  String get watchIt => '視聴する';

  @override
  String get ifItWontLoad => '読み込めないとき';

  @override
  String get saveForOffline => 'オフライン用に保存';

  @override
  String get commonQuestions => 'よくある質問';

  @override
  String get noCommunityContributorsYet => 'コミュニティ貢献者はまだいません。';

  @override
  String get paged => 'ページ送り';

  @override
  String get vertical => '垂直';

  @override
  String get tapZonesReset => 'タップ領域をリセットしました';

  @override
  String get noUPIAppFoundUPIIDCopiedPasteItInYourUPIApp =>
      'UPI アプリが見つかりません — UPI ID をコピーしました。UPI アプリに貼り付けてください';

  @override
  String get donateWithPayPal => 'PayPal で寄付';

  @override
  String get payViaUPI => 'UPI で支払う';

  @override
  String get copyUPIID => 'UPI ID をコピー';

  @override
  String get readingMode => '読書モード';

  @override
  String get fit => 'フィット';

  @override
  String get paperPageTurn => 'Paper turn (single-page only)';

  @override
  String get background => '背景';

  @override
  String get colourFilter => 'カラーフィルター';

  @override
  String get orientationLock => '画面の向きを固定';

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
  String get doublePageLandscape => '見開き（横向き）';

  @override
  String get pairFacingPagesInALandscapeSpread => '横向きで左右のページを見開き表示';

  @override
  String get cropBorders => '余白をカット';

  @override
  String get trimNearUniformEdgeMarginsFromAPage => 'ページ端のほぼ均一な余白を切り落とす';

  @override
  String get preloadPages => 'ページを先読み';

  @override
  String get showPageNumber => 'Show page number';

  @override
  String get keepScreenOn => '画面を消灯しない';

  @override
  String get readerFullscreen => 'Fullscreen';

  @override
  String get tapZones => 'タップ領域';

  @override
  String get whatTappingEachPartOfThePageDoes => 'ページの各部分をタップしたときの動作';

  @override
  String get font => 'フォント';

  @override
  String get addFont => 'フォントを追加';

  @override
  String get couldntAddFont => 'そのフォントを追加できませんでした';

  @override
  String get theme => 'テーマ';

  @override
  String get fontSize => '文字サイズ';

  @override
  String get lineHeight => '行間';

  @override
  String get margin => '余白';

  @override
  String get justifyText => '両端揃え';

  @override
  String get textDirection => '文字の方向';

  @override
  String get paragraphSpacing => '段落の間隔';

  @override
  String get paginated => 'ページ形式';

  @override
  String get bookStylePagesInsteadOfAContinuousScroll =>
      '連続スクロールではなく本のようなページ送り';

  @override
  String get enableNSFWSources => 'NSFW ソースを有効にしますか？';

  @override
  String get showNSFWAniyomiSources => 'NSFW の Aniyomi ソースを表示しますか？';

  @override
  String get incognitoMode => 'シークレットモード';

  @override
  String get pauseHistoryTrackingDiscordPresence => '履歴、トラッキング、Discord の表示を停止';

  @override
  String get enableNSFWSources2 => 'NSFW ソースを有効にする';

  @override
  String get showSourcesMarked18 => '18+ のソースを表示';

  @override
  String get showNSFWSources => 'NSFW ソースを表示';

  @override
  String get adultAniyomiExtensions => '成人向け Aniyomi 拡張機能';

  @override
  String get opensubtitlesAPIKey => 'OpenSubtitles API キー';

  @override
  String get pasteYourKey => 'キーを貼り付け';

  @override
  String get createAFreeKeyAtOpensubtitlesComConsumers =>
      'opensubtitles.com → Consumers で無料キーを作成。';

  @override
  String get shaderDownloadFailedCheckNetwork => 'シェーダーのダウンロードに失敗 — ネットワークを確認';

  @override
  String get anime4kEnhancement => 'Anime4K 補正';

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
  String get anime4kGPUTier => 'Anime4K の GPU ティア';

  @override
  String get cacheCleared => 'キャッシュを削除しました';

  @override
  String get videoBufferSize => '映像バッファサイズ';

  @override
  String get videoBufferLength => '映像バッファ時間';

  @override
  String get playerInfoOverlay => 'プレーヤー情報オーバーレイ';

  @override
  String get defaultQuality => 'デフォルト画質';

  @override
  String get videoDecoder => '映像デコーダー';

  @override
  String get videoRenderer => '映像レンダラー';

  @override
  String get defaultAudio => 'デフォルト音声';

  @override
  String get defaultSpeed => 'デフォルト速度';

  @override
  String get doubleTapSkip => 'ダブルタップでスキップ';

  @override
  String get closeConfirmation => '終了の確認';

  @override
  String get megaskipDuration => 'MegaSkip の時間';

  @override
  String get defaultPlayer => 'デフォルトプレーヤー';

  @override
  String get defaultAudioAnimeSubDub => 'デフォルト音声（アニメ字幕／吹替）';

  @override
  String get builtIn => '内蔵';

  @override
  String get playerControls => 'プレーヤー操作';

  @override
  String get reorderOrHideTheButtonsOnThePlayerBar => 'プレーヤーバーのボタンを並び替え・非表示';

  @override
  String get resumePlayback => '続きから再生';

  @override
  String get continueFromWhereYouLeftOff => '中断した位置から再開';

  @override
  String get askBeforeJumping => 'ジャンプ前に確認';

  @override
  String get autoAddToMyList => 'マイリストへ自動追加';

  @override
  String get addATitleToMyListWhenYouStartWatchingIt => '視聴を始めるとマイリストに追加';

  @override
  String get autoTrack => '自動トラッキング';

  @override
  String get confirm => '確認';

  @override
  String get autoplayNextEpisode => '次の話を自動再生';

  @override
  String get autoSkipFillerEpisodes => 'フィラー話を自動スキップ';

  @override
  String get autoplayTrailer => '予告編を自動再生';

  @override
  String get playATitleSTrailerOnItsDetailPage => '詳細ページで作品の予告編を再生';

  @override
  String get playTrailersInHD => '予告編を HD で再生';

  @override
  String get skipIntroButton => 'イントロスキップボタン';

  @override
  String get showSkipOpeningEndingOnAnimeWhenDetected =>
      '検出時にオープニング／エンディングのスキップを表示';

  @override
  String get autoSkipOpening => 'OP を自動スキップ';

  @override
  String get jumpPastTheOPOnItsOwnNoTap => 'タップなしで OP を飛ばす';

  @override
  String get autoSkipRecap => '前回までのあらすじを自動スキップ';

  @override
  String get jumpPastThePreviouslyOnRecapNoTap => '「前回まで」のあらすじをタップなしで飛ばす';

  @override
  String get autoSkipEnding => 'ED を自動スキップ';

  @override
  String get jumpPastTheEDOnItsOwnNoTap => 'タップなしで ED を飛ばす';

  @override
  String get megaskipButton => 'MegaSkip ボタン';

  @override
  String get aJumpForwardButtonInThePlayerAnyVideo => 'プレーヤーの先送りボタン（どの動画でも）';

  @override
  String get seekButton => 'シークボタンを表示';

  @override
  String get seekButtonDescription => 'プレーヤーに早送り・早戻しボタンを表示します';

  @override
  String get seekButtonDuration => 'シーク時間';

  @override
  String get selectSeekButtonDurationDescription => 'シークボタンの移動時間を選択します';

  @override
  String get nativeTVPlayer => 'TV 標準プレーヤー';

  @override
  String get tvDecoderMode => 'TV decoder priority';

  @override
  String get tvDecoderHardwareOnly => 'Hardware only';

  @override
  String get tvDecoderHardwareFirst => 'Hardware first (software fallback)';

  @override
  String get tvDecoderSoftwareFirst => 'Software first (hardware fallback)';

  @override
  String get softwareAudioDolbyDTS => 'ソフトウェア音声（Dolby/DTS）';

  @override
  String get seekPreviewOnline => 'シークプレビュー（オンライン）';

  @override
  String get thumbnailsWhileScrubbingStreamsCostsExtraData =>
      'ストリーム操作中にサムネイル — 追加通信が発生';

  @override
  String get inAppMiniPlayer => 'In-app mini-player';

  @override
  String get inAppMiniPlayerSubtitle =>
      'Keep watching while browsing Hutatsu. Pinch to resize.';

  @override
  String get autoPictureInPicture => '自動ピクチャーインピクチャー';

  @override
  String get shrinkToAFloatingWindowWhenYouLeaveTheApp => 'アプリを離れると小窓に縮小';

  @override
  String get showQualityLabel => '画質ラベルを表示';

  @override
  String get plainQualityTextEG1080pOnTheTopBarRight =>
      '上部バー右に画質テキスト（例: 1080p）';

  @override
  String get gestureControls => 'ジェスチャー操作';

  @override
  String get swipeLeftForBrightnessRightForVolume => '左スワイプで明るさ、右で音量';

  @override
  String get swipeToSeek => 'スワイプでシーク';

  @override
  String get dragLeftOrRightAcrossTheVideoToScrub => '映像上を左右にドラッグしてシーク';

  @override
  String get holdFor2Speed => '長押しで 2× 速';

  @override
  String get longPressTheVideoToPlayAt2WhileHeld => '映像を長押ししている間 2× で再生';

  @override
  String get clearImageVideoCache => '画像・映像キャッシュを削除';

  @override
  String get styledSubtitlesLibass => '装飾字幕（libass）';

  @override
  String get subtitleStyle => '字幕スタイル';

  @override
  String get requiredForOnlineSubtitleSearch => 'オンライン字幕検索に必要';

  @override
  String get subtitleLanguage => '字幕の言語';

  @override
  String get autoDownloadSubtitles => '字幕を自動ダウンロード';

  @override
  String get whenTheSourceHasNoSubtitleInYourLanguage => 'ソースに希望言語の字幕がないとき';

  @override
  String get autoTranslateSubtitles => '字幕を自動翻訳';

  @override
  String get translateToYourLanguageOnPlayWhenTheSourceHasNone =>
      'ソースに字幕がないとき、再生時に翻訳';

  @override
  String get translateSubtitlesTo => '字幕の翻訳先';

  @override
  String get pickALanguage => '言語を選ぶ';

  @override
  String get customColour => 'カスタムカラー';

  @override
  String get materialYou => '素材';

  @override
  String get coloursFromYourWallpaper => '壁紙から色を取得';

  @override
  String get pureBlackBackground => '純黒の背景';

  @override
  String get trueBlackForOLED => 'OLED 向けの真の黒';

  @override
  String get posterBadges => 'ポスターバッジ';

  @override
  String get qualityAndSubDubBadges => '画質と字幕／吹替のバッジ';

  @override
  String get animateLists => 'リストをアニメーション';

  @override
  String get cardsFadeInAsYouScroll => 'スクロールに合わせてカードがフェードイン';

  @override
  String get animationStyle => 'アニメーションのスタイル';

  @override
  String get turnOffMaterialYouToPickAColourYourself =>
      '自分で色を選ぶには Material You をオフ';

  @override
  String get removableDrive => 'リムーバブルドライブ';

  @override
  String get chooseFolder => 'フォルダーを選択…';

  @override
  String get resetToDefault => 'デフォルトに戻す';

  @override
  String get connected => '接続済み';

  @override
  String get imageCacheCleared => '画像キャッシュを削除しました';

  @override
  String get providerCacheCleared => 'プロバイダーキャッシュを削除しました';

  @override
  String get clearImageCache => '画像キャッシュを削除';

  @override
  String get clearProviderCache => 'プロバイダーキャッシュを削除';

  @override
  String get showTitleE2 => 'タイトルを表示 · E2';

  @override
  String get pinned => 'ピン留め';

  @override
  String get exoplayerSpikeDev => 'ExoPlayer スパイク（開発）';

  @override
  String get sp0TestSurfaceViewPlaybackSmoothness =>
      'SP0 — SurfaceView 再生の滑らかさをテスト';

  @override
  String get pasteDiscordToken => 'Discord トークンを貼り付け';

  @override
  String get yourDiscordUserToken => 'Discord のユーザートークン';

  @override
  String get pasteToken => 'トークンを貼り付け';

  @override
  String get useMobileDataForTorrents => 'トレントにモバイルデータ通信を使う';

  @override
  String get discordConnected => 'Discord に接続しました';

  @override
  String get disconnectDiscord => 'Discord を切断しますか？';

  @override
  String get notConfigured => '未設定';

  @override
  String get aDiscordApplicationIDMustBeSetInTheBuildFirst =>
      '先にビルドで Discord Application ID を設定する必要があります。';

  @override
  String get richPresence => '豊かな存在感';

  @override
  String get showWhatYouReWatchingOnYourProfile => 'プロフィールに視聴中の作品を表示';

  @override
  String get signInToLinkYourAccount => 'サインインしてアカウントを連携';

  @override
  String get autoSync => '自動同期';

  @override
  String
  get disconnectingHereOnlySignsThisTrackerOutOnTheTVYourPhoneStaysConnected =>
      'ここでの切断は TV 側のトラッカーのみ。スマホは接続したままです。';

  @override
  String get continueWatching => '続きから見る';

  @override
  String get continueReading => '続きから読む';

  @override
  String get seeAll => 'すべて見る';

  @override
  String get libraryLabel => 'ライブラリ';

  @override
  String get sortBy => '並び替え';

  @override
  String get newEpisodeBadges => 'New episode badges';

  @override
  String get comingSoonShort => 'Soon';

  @override
  String get newCategory => '新しいカテゴリ';

  @override
  String get personaGym => 'Persona、ジム、…';

  @override
  String get deleteCategory => 'カテゴリを削除';

  @override
  String get yourTitlesStayOnlyTheLabelGoes => '作品はそのまま — ラベルだけ削除されます';

  @override
  String get renameCategory => 'カテゴリ名を変更';

  @override
  String get manageTrackers => 'トラッカーを管理';

  @override
  String get trackers => 'トラッカー';

  @override
  String get showLabel => '作品';

  @override
  String get couldnTLoadPullToRefresh => '読み込めません — 引っ張って更新';

  @override
  String get noTitlesInThisList => 'このリストに作品はありません';

  @override
  String get signInToBuildYourList => 'サインインしてリストを作る';

  @override
  String get signInToBuildYourListDesc =>
      'Save and track your favourite anime, manga, and novels.';

  @override
  String get titlesYouAddAppearHere => '追加した作品がここに表示されます';

  @override
  String get couldnTLoadTryAgainFromSettings => '読み込めません — 設定から再試行';

  @override
  String get search2 => '検索…';

  @override
  String get voiceSearch => '音声検索';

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
  String get allSources => 'すべてのソース';

  @override
  String get currentSource => '現在のソース';

  @override
  String get searchFailedTryAgain => '検索に失敗 — 再試行してください';

  @override
  String get searchForSomethingToWatch => '視聴する作品を検索';

  @override
  String get recentSearches => '最近の検索';

  @override
  String get clearSearchHistory => '検索履歴を消去';

  @override
  String get checkTheSpellingOrTryADifferentTitle =>
      'スペルを確認するか、別のタイトルを試してください。';

  @override
  String get browseSources => 'ソースを見る';

  @override
  String get thisSourceHasNoFilters => 'このソースにフィルターはありません';

  @override
  String get searchIn => '検索対象';

  @override
  String get filters => 'フィルター';

  @override
  String get sourceFilters => 'ソースのフィルター';

  @override
  String get clearFilters => 'フィルターをクリア';

  @override
  String get topPicks => 'おすすめ';

  @override
  String get anime => 'アニメ';

  @override
  String get moviesSeries => '映画・シリーズ';

  @override
  String get noSourcesInstalled => 'ソースがインストールされていません';

  @override
  String get fromYourResults => '· 検索結果から';

  @override
  String get any => '指定なし';

  @override
  String get someSourcesDonTProvideGenres => 'ジャンルを提供しないソースがあります';

  @override
  String get searchInSources => 'ソース内を検索';

  @override
  String get turnAllOff => 'すべてオフ';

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
  String get extensionsUpdated => '拡張機能を更新しました';

  @override
  String get incognito => 'シークレットモード';

  @override
  String get reconnectToSync => '再接続して同期';

  @override
  String get yourSessionExpiredTapToSignInAndSyncYourLibrary =>
      'セッションの期限切れ — タップしてサインインし、ライブラリを同期';

  @override
  String get solveCloudflare => 'Cloudflare を解決';

  @override
  String get switchSource => 'ソースを変更';

  @override
  String get moviesTV => '映画・テレビ';

  @override
  String get couldnTLoadComingSoonPullToRefresh => '近日公開を読み込めません — 引っ張って更新。';

  @override
  String get streamURL => '配信 URL';

  @override
  String get exoplayerSurfaceViewSpikeSP0 => 'ExoPlayer SurfaceView スパイク（SP0）';

  @override
  String get episodes => 'エピソード';

  @override
  String get season => 'シーズン';

  @override
  String get jumpToEpisode => '話へジャンプ…';

  @override
  String get preferredLanguage => '優先する言語…';

  @override
  String get searchOnline => 'オンラインで検索…';

  @override
  String get onlineSubtitles => 'オンライン字幕';

  @override
  String get audioSubs => '音声と字幕';

  @override
  String get nextEpisode => '次の話';

  @override
  String get colour => 'カラー';

  @override
  String get snapshot => 'スナップショット';

  @override
  String get sleepTimer => 'スリープタイマー';

  @override
  String get pictureInPicture => 'ピクチャーインピクチャー';

  @override
  String get switchPlayer => 'Switch Player';

  @override
  String get cast => 'キャスト';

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
  String get playbackStats => '再生統計';

  @override
  String get sleepTimerOn => 'スリープタイマーオン';

  @override
  String get lockControls => '操作をロック';

  @override
  String get chat => 'チャット';

  @override
  String get previousEpisode => '前の話';

  @override
  String get nextEpisode2 => '次の話';

  @override
  String get translated => '翻訳済み';

  @override
  String get thisSourceCanTBeCastTryAnotherSource =>
      'このソースはキャストできません — 別のソースを試してください。';

  @override
  String get rewind10Seconds => '10 秒戻す';

  @override
  String get forward10Seconds => '10 秒進める';

  @override
  String get stopCasting => 'キャストを停止';

  @override
  String get usingTheBuiltInPlayerForThisSource => 'このソースは内蔵プレーヤーを使います。';

  @override
  String get closeVideo => '映像を閉じますか？';

  @override
  String get areYouSureYouWantToCloseTheVideo => '映像を閉じてもよろしいですか？';

  @override
  String get downloadInSettings => '設定でダウンロード';

  @override
  String get getTheAnime4KShaders06MBThenTurnItOn =>
      'Anime4K シェーダー（約 0.6 MB）を入手してからオンにする';

  @override
  String get gpuTIER => 'GPUティア';

  @override
  String get endOfEpisode => '話の終わり';

  @override
  String get closeAppWhenTimerEnds => 'タイマー終了時にアプリを閉じる';

  @override
  String get exitTheAppToSaveBattery => 'アプリを終了してバッテリーを節約';

  @override
  String get playNow => '今すぐ再生';

  @override
  String get skipRecap => 'あらすじをスキップ';

  @override
  String get unlockControls => '操作ロックを解除';

  @override
  String get tapToUnlock => 'タップして解除';

  @override
  String get subtitleDelay => '字幕の遅延';

  @override
  String get audioDelay => '音声の遅延';

  @override
  String get androidPlayer => 'Android Player';

  @override
  String get androidPlayerUnavailable => 'Android Player could not start';

  @override
  String get audioNormalization => '音量の正規化';

  @override
  String get searchSubtitlesOnline => '字幕をオンライン検索';

  @override
  String get loadFromFile => 'ファイルから読み込む…';

  @override
  String get translateSubtitles => '字幕を翻訳…';

  @override
  String get language => '言語:';

  @override
  String get movieOrShowTitle => '映画・番組のタイトル';

  @override
  String get theQuickBrownFox => 'すばやい茶色のキツネ';

  @override
  String get seekBar => 'シークバー';

  @override
  String get autoScrollSettings => '自動スクロール設定';

  @override
  String get autoScroll => '自動スクロール';

  @override
  String get touchThePageToPauseItPicksUpAgainWhenYouLetGo =>
      'ページに触れると一時停止 — 離すと再開します。';

  @override
  String get floatingButton => 'フローティングボタン';

  @override
  String get nextChapter => '次の章';

  @override
  String get orKeepPulling => 'またはそのまま引く';

  @override
  String get thatSTheLastChapter => 'これが最後の章です。';

  @override
  String get readerSettings => 'リーダー設定';

  @override
  String get noOtherChaptersLoadedYet => '他の章はまだ読み込まれていません';

  @override
  String get chapters => '章';

  @override
  String get direction => '方向';

  @override
  String get autoWebtoonMode => '自動ウェブトゥーンモード';

  @override
  String get pullToChangeChapter => '引いて章を切り替え';

  @override
  String get volumeKeysTurnPages => '音量ボタンでページ送り';

  @override
  String get invertVolumeKeys => '音量ボタンを反転';

  @override
  String get brightness => '明るさ';

  @override
  String get previousChapter => '前の章';

  @override
  String get thisTitle => 'この作品';

  @override
  String get nextChapter2 => '次の章 →';

  @override
  String get textSize => '文字サイズ';

  @override
  String get appliesStraightAway => 'すぐに反映されます';

  @override
  String get left => '左揃え';

  @override
  String get justify => '両端揃え';

  @override
  String get ltr => '長期';

  @override
  String get rtl => 'RTL';

  @override
  String get letterSpacing => '文字間隔';

  @override
  String get wordSpacing => '単語間隔';

  @override
  String get alignment => '配置';

  @override
  String get a => 'あ';

  @override
  String get searchEpisodes => 'エピソードを検索';

  @override
  String get titleOrEpisodeNumber => 'タイトルまたは話数';

  @override
  String get failedToLoadThisTitle => 'この作品を読み込めませんでした';

  @override
  String get offlineTitle => 'オフラインです';

  @override
  String get offlineBody => 'Check your connection and try again.';

  @override
  String get backOnline => 'Back online';

  @override
  String get noInternet => 'No internet connection';

  @override
  String get changeStatus => 'ステータスを変更';

  @override
  String get tracking => '追跡';

  @override
  String get noEpisodesAvailableFromThisSource => 'このソースにエピソードがありません';

  @override
  String get episodesNotYetAired => 'Episodes not yet aired — check back later';

  @override
  String get noEpisodesMatchYourSearch => '検索に一致するエピソードがありません';

  @override
  String get everyChapterIsAlreadyDownloaded => 'すべての章はすでにダウンロード済みです';

  @override
  String get downloadChapters => '章をダウンロード';

  @override
  String get thisWillTakeAWhileAndUseALotOfStorage => '時間がかかり、容量を多く使います';

  @override
  String get findEpisode => '話を探す';

  @override
  String get findChapter => 'Find chapter';

  @override
  String get refreshChapters => '章を更新';

  @override
  String get refreshEpisodes => 'エピソードを更新する';

  @override
  String get reverseList => 'リストを逆順にする';

  @override
  String get seasons => 'シーズン';

  @override
  String get goToEpisode => '話へ移動';

  @override
  String get episodeNumber => '話数';

  @override
  String get cancelDownload => 'ダウンロードをキャンセル';

  @override
  String get downloaded => 'ダウンロード済み';

  @override
  String get downloadChapter => '章をダウンロード';

  @override
  String get deleteDownload => 'ダウンロードを削除';

  @override
  String get resumeDownload => 'ダウンロードを再開';

  @override
  String get status => '状態';

  @override
  String get year => '年';

  @override
  String get studio => 'スタジオ';

  @override
  String get genres => 'ジャンル';

  @override
  String get synopsis => 'あらすじ';

  @override
  String get readMore => '続きを読む';

  @override
  String get downloadChooseServer => 'ダウンロード · サーバーを選択';

  @override
  String get noDownloadSourcesFound => 'ダウンロード用ソースが見つかりません';

  @override
  String get audio => 'オーディオ';

  @override
  String get noEpisodesMatch => '一致するエピソードがありません';

  @override
  String get selectEpisodes => 'エピソードを選択';

  @override
  String get startFrom => '開始位置';

  @override
  String get jumpToEpisode2 => '話へジャンプ';

  @override
  String get downloadEpisodes => 'エピソードをダウンロード';

  @override
  String get noEpisodes => 'エピソードがありません';

  @override
  String get dub2 => '吹替';

  @override
  String get autoBestAvailable => '自動 · 利用可能な最高';

  @override
  String get linksReloaded => 'リンクを再読み込みしました';

  @override
  String get noSourcesFoundForThisEpisode => 'この話のソースが見つかりません';

  @override
  String get starring => '出演';

  @override
  String get creators => '制作';

  @override
  String get notify => '通知する';

  @override
  String get stopAlerts => '通知を停止';

  @override
  String get trackedEditStatusScoreProgress => '記録中 — ステータス、スコア、進捗を編集';

  @override
  String get openSourceSite => 'ソースサイトを開く';

  @override
  String get signInToSource => 'Sign in';

  @override
  String get welcomeBack => 'おかえりなさい';

  @override
  String get signInToSyncYourListAcrossDevices => 'サインインして、リストを端末間で同期。';

  @override
  String get logIn => 'ログイン';

  @override
  String get passwordMustBeAtLeast8Characters => 'パスワードは 8 文字以上にしてください';

  @override
  String get createAccount => 'アカウントを作成';

  @override
  String get saveYourListAndContinueWatchingAnywhere => 'リストを保存して、どこでも続きから視聴。';

  @override
  String get notSignedIn => '未サインイン';

  @override
  String get noAccountConnected => '接続中のアカウントはありません';

  @override
  String get haveTheApp => 'アプリをお持ちですか？';

  @override
  String get noApp => 'アプリがありませんか？';

  @override
  String get resetPassword => 'パスワードをリセット';

  @override
  String get youExampleCom => 'あなた@example.com';

  @override
  String get sendLink => 'リンクを送信';

  @override
  String get email => 'Eメール';

  @override
  String get password => 'パスワード';

  @override
  String get forgotPassword => 'パスワードをお忘れですか？';

  @override
  String get name => '名前';

  @override
  String get password8Characters => 'パスワード（8 文字以上）';

  @override
  String get editName => '名前を編集';

  @override
  String get yourName => 'あなたの名前';

  @override
  String get couldnTUpdateYourName => '名前を更新できませんでした';

  @override
  String get pairATV => 'テレビをペアリング';

  @override
  String get addPhoto => '写真を追加';

  @override
  String get backUpBeforeLoggingOut => 'ログアウト前にバックアップしますか？';

  @override
  String get logOutAnyway => 'このままログアウト';

  @override
  String get reconnect => '再接続';

  @override
  String get signInWithYourPhone => 'スマホでサインイン';

  @override
  String get signingIn => 'サインイン中…';

  @override
  String get getANewCode => '新しいコードを取得';

  @override
  String get sendTrackers => 'トラッカーを送信';

  @override
  String get chooseTrackersToSend => '送信するトラッカーを選択';

  @override
  String get sendToTV => 'テレビに送信';

  @override
  String get signInToYourAccountFirstNthenPairYourTV =>
      '先にアカウントにサインインし、\\nテレビをペアリングしてください。';

  @override
  String get enterTheCodeFromYourTV => 'テレビに表示されたコードを入力';

  @override
  String get abcd2345 => 'ABCD 2345';

  @override
  String get thisTVWillSignIntoYourAccountYouCanSignItOutLater =>
      'このテレビがアカウントにサインインします。後から切断できます。';

  @override
  String get alsoSendYourTrackersAniListMyAnimeListSimkl =>
      'トラッカーも送信（AniList、MyAnimeList、Simkl）';

  @override
  String get yourTVIsSignedIn => 'テレビはサインイン済みです';

  @override
  String get itShouldSwitchToYourAccountInAMoment => 'まもなくアカウントに切り替わります。';

  @override
  String get backedUpToCloud => 'クラウドにバックアップしました';

  @override
  String get couldnTSaveTheBackupFileStoragePermissionMayBeNeeded =>
      'バックアップを保存できません — ストレージの許可が必要な場合があります。';

  @override
  String get noCloudBackupFound => 'クラウドのバックアップがありません';

  @override
  String get thatFileIsnTAValidBackup => 'そのファイルは有効なバックアップではありません。';

  @override
  String get pickABackup => 'バックアップを選択';

  @override
  String get couldnTReadThatBackupFile => 'そのバックアップファイルを読めませんでした。';

  @override
  String get restoreComplete => '復元が完了しました';

  @override
  String get saveToAFile => 'ファイルに保存';

  @override
  String get saveABackupFileToYourDownloadsFolder => 'ダウンロードフォルダーにバックアップを保存';

  @override
  String get backUpToCloud => 'クラウドにバックアップ';

  @override
  String get saveACopyToYourAccountNeedsSignIn => 'アカウントにコピーを保存 · サインインが必要';

  @override
  String get restoreFromAFile => 'ファイルから復元';

  @override
  String get pickABackupFileYouSavedEarlier => '以前保存したバックアップを選択';

  @override
  String get restoreFromCloud => 'クラウドから復元';

  @override
  String get bringBackYourLatestCloudBackup => '最新のクラウドバックアップを戻す';

  @override
  String get episodesYouDownloadAppearHere => 'ダウンロードしたエピソードがここに表示されます';

  @override
  String get deleteAllEpisodes => 'すべてのエピソードを削除';

  @override
  String get deleteAllDownloads => 'すべてのダウンロードを削除しますか？';

  @override
  String get deleteAll => 'すべて削除';

  @override
  String get changeDownloadFolder => 'ダウンロードフォルダーを変更';

  @override
  String get savingTo => '保存先';

  @override
  String get needsAFileManagerAppOnTheTV => 'テレビにファイル管理アプリが必要です';

  @override
  String get downloadLocation => 'ダウンロード先';

  @override
  String get novelChaptersYouDownloadAppearHere => 'ダウンロードした小説の章がここに表示されます';

  @override
  String get stopDownloading => 'ダウンロードを止めますか？';

  @override
  String get keepGoing => '続ける';

  @override
  String get stopAll => 'すべて停止';

  @override
  String get searchDownloads => 'ダウンロードを検索';

  @override
  String get deleteAllChapters => 'すべての章を削除';

  @override
  String get deleteAllChapters2 => 'すべての章を削除しますか？';

  @override
  String get chapter => '章';

  @override
  String get downloadSettings => 'ダウンロード設定';

  @override
  String get parallelDownloads => '同時ダウンロード数';

  @override
  String get connectionsPerDownload => 'ダウンロードあたりの接続数';

  @override
  String get novels => '小説';

  @override
  String get noDownloadsMatchYourSearch => '検索に一致するダウンロードがありません';

  @override
  String get collapseAll => 'すべて折りたたむ';

  @override
  String get requestedControl => '操作をリクエストしました';

  @override
  String get noParticipantsYet => 'まだ参加者がいません';

  @override
  String get guest => 'ゲスト';

  @override
  String get wantsControl => '操作を希望';

  @override
  String get giveControl => '操作を渡す';

  @override
  String get hostControlsPlayback => 'ホストが再生を操作';

  @override
  String get requestControl => '操作をリクエスト';

  @override
  String get inviteCopied => '招待をコピーしました';

  @override
  String get roomChat => 'ルームチャット';

  @override
  String get noMessagesYet => 'まだメッセージはありません';

  @override
  String get message => 'メッセージ…';

  @override
  String get invite => '招待';

  @override
  String get watchTogether => '一緒に視聴';

  @override
  String get createARoom => 'ルームを作成';

  @override
  String get joinWithACode => 'コードで参加';

  @override
  String get roomNotFound => 'ルームが見つかりません';

  @override
  String get enterRoomCode => 'ルームコードを入力';

  @override
  String get eGABC234 => '例: ABC234';

  @override
  String get hostIsChoosing => 'ホストが選択中…';

  @override
  String get youLlStartWatchingAutomaticallyWhenTheHostPlaysSomething =>
      'ホストが再生を始めると、自動で視聴が始まります。';

  @override
  String get participants => '参加者';

  @override
  String get signInToUseWatchParty => 'サインインして同時視聴を使う';

  @override
  String get youReAlreadyInAParty => 'すでにパーティに参加しています';

  @override
  String get watchTogether2 => '一緒に視聴';

  @override
  String get createAPartyAndInviteFriendsOrJoinAnExistingOneWithACode =>
      'パーティを作って友達を招待するか、コードで既存のパーティに参加。';

  @override
  String get aniyomiIsnTAvailableOnThisDevice => 'この端末では Aniyomi を利用できません。';

  @override
  String get installed => 'インストール済み';

  @override
  String get repositories => 'リポジトリ';

  @override
  String get languages => '言語';

  @override
  String get addAniyomiRepo => 'Aniyomi リポジトリを追加';

  @override
  String get noAniyomiSourcesInstalled => 'Aniyomi ソースはインストールされていません。';

  @override
  String get removeRepo => 'リポジトリを削除しますか？';

  @override
  String get noAniyomiReposAddedYetNPressAddAniyomiRepoToAddOne =>
      'Aniyomi リポジトリはまだありません。\\n「Aniyomi リポジトリを追加」で追加してください。';

  @override
  String get addRepository => 'リポジトリを追加';

  @override
  String get searchNovelSources => '小説ソースを検索';

  @override
  String get noSourcesInstalledYet => 'ソースはまだインストールされていません。';

  @override
  String get addNovelRepo => '小説リポジトリを追加';

  @override
  String get removeRepository => 'リポジトリを削除';

  @override
  String get noSourcesInThisRepo => 'このリポジトリにソースはありません。';

  @override
  String get addRepo => 'リポジトリを追加';

  @override
  String get noProvidersInstalled => 'プロバイダーはインストールされていません。';

  @override
  String get noSourcesInThisRepoYet => 'このリポジトリにソースはまだありません。';

  @override
  String get leaveBlankToUseTheRepoSOwnName => '空欄のままにするとリポジトリ名を使います';

  @override
  String get addCloudStreamRepo => 'CloudStream リポジトリを追加';

  @override
  String get noCloudStreamSourcesInstalled => 'CloudStream ソースはインストールされていません。';

  @override
  String get cloudstream => 'クラウドストリーム';

  @override
  String get sourceSettings => 'ソース設定';

  @override
  String get otherSettings => 'その他の設定';

  @override
  String get otherSettingsSubtitle => 'このソースには、ここではまだ表示できない設定があります';

  @override
  String get sourceDomain => 'ソースのドメイン';

  @override
  String get sourceDomainHint => '空欄にすると、ソース本来のドメインを使用します。';

  @override
  String resetSourceDataConfirm(String name) {
    return '$nameの保存データをリセットしますか?保存された設定、ログイン情報、Cookieが削除されます。リスト、履歴、ダウンロードには影響しません。';
  }

  @override
  String get removeRepository2 => 'リポジトリを削除しますか？';

  @override
  String get removeThisRepositoryAndItsSources => 'このリポジトリとそのソースを削除しますか？';

  @override
  String get removed => '削除しました';

  @override
  String get alreadyUpToDate => 'すでに最新です';

  @override
  String get removeRepo2 => 'リポジトリを削除';

  @override
  String get noInstallableSourcesFoundInThisRepo =>
      'このリポジトリにインストールできるソースがありません。';

  @override
  String get thisRemovesTheSourceFromYourInstalledList =>
      'インストール済みリストからこのソースを外します。';

  @override
  String get addCSRepo => 'CS リポジトリを追加';

  @override
  String get cloudstreamIsnTAvailableOnThisDevice =>
      'この端末では CloudStream を利用できません。';

  @override
  String get checkUpdates => '更新を確認';

  @override
  String get pasteACloudStreamRepositoryURL =>
      'CloudStream リポジトリの URL を貼り付けてください。';

  @override
  String get reTest => '再テスト';

  @override
  String get noEnabledSourcesToTest => 'テストする有効なソースがありません。';

  @override
  String get notSearched => '未検索';

  @override
  String get thisSourceHasNoSettings => 'このソースに設定はありません';

  @override
  String get resetToDefaults => '初期値に戻す';

  @override
  String get providerSettings => 'プロバイダー設定';

  @override
  String get openThisSourceSOwnSettingsEGServerLanguage =>
      'このソース独自の設定を開く（サーバー、言語など）';

  @override
  String get theProviderWillBeRemovedFromYourInstalledSources =>
      'インストール済みソースからこのプロバイダーを外します。';

  @override
  String get addMihonRepo => 'Mihon リポジトリを追加';

  @override
  String get addTsundokuRepo => 'Tsundoku リポジトリを追加';

  @override
  String get addIReaderRepo => 'IReader リポジトリを追加';

  @override
  String get noTsundokuReposAddedYetNTapAddTsundokuRepoToAddOne =>
      'Tsundoku リポジトリはまだありません。\\n「Tsundoku リポジトリを追加」をタップしてください。';

  @override
  String get noIReaderReposAddedYetNTapAddIReaderRepoToAddOne =>
      'IReader リポジトリはまだありません。\\n「IReader リポジトリを追加」をタップしてください。';

  @override
  String get noMihonReposAddedYetNTapAddMihonRepoToAddOne =>
      'Mihon リポジトリはまだありません。\\n「Mihon リポジトリを追加」をタップしてください。';

  @override
  String get n1Update => '1件の更新';

  @override
  String get noExtensionsFoundInThisRepo => 'このリポジトリに拡張機能がありません。';

  @override
  String get thisRemovesTheExtensionFromYourInstalledSources =>
      'インストール済みソースからこの拡張機能を外します。';

  @override
  String get noMihonSourcesInstalled => 'Mihon ソースはインストールされていません。';

  @override
  String get noTsundokuSourcesInstalled => 'Tsundoku ソースはインストールされていません。';

  @override
  String get noIReaderSourcesInstalled => 'IReader ソースはインストールされていません。';

  @override
  String get noAniyomiReposAddedYetNTapAddAniyomiRepoToAddOne =>
      'Aniyomi リポジトリはまだありません。\\n「Aniyomi リポジトリを追加」をタップしてください。';

  @override
  String get clearAll => 'すべてクリア';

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
  String get nothingWatchedYet => 'まだ視聴した作品はありません';

  @override
  String get nothingReadYet => 'まだ読んだ作品はありません';

  @override
  String get checkingForNewEpisodes => '新しいエピソードを確認中…';

  @override
  String get checkNow => '今すぐ確認';

  @override
  String get turnOff => 'オフにする';

  @override
  String get joinBetaUpdates => 'ベータ更新に参加しますか？';

  @override
  String get joinBeta => 'ベータに参加';

  @override
  String get whatSNew => '更新内容';

  @override
  String get categories => 'カテゴリ';

  @override
  String get moviesSeries2 => '映画／シリーズ';

  @override
  String get longPressASourceToPinItToTheTop => 'ソースを長押しすると上部にピン留め';

  @override
  String get searchSources => 'ソースを検索';

  @override
  String get justLook => '見るだけ';

  @override
  String get moveProgressHere => '進捗をここに移す';

  @override
  String get newAniListList => '新しい AniList リスト';

  @override
  String get rewatchingFavourites => '再視聴、お気に入り、…';

  @override
  String get anilistCustomLists => 'AniList カスタムリスト';

  @override
  String get savedToYourAniListAccount => 'AniList アカウントに保存しました';

  @override
  String get newList => '新しいリスト';

  @override
  String get createsItOnAniList => 'AniList 上に作成します';

  @override
  String get yourTrackersDisagree => 'トラッカーの値が一致しません';

  @override
  String get applyingSetsThemAllToTheNumberBelow => '適用すると、すべて下の数字に揃えます。';

  @override
  String get wrongTitleChangeMatch => '違う作品ですか？  一致を変更';

  @override
  String get searchTheCorrectTitle => '正しいタイトルを検索…';

  @override
  String get noMatchesFound => '一致するものがありません';

  @override
  String get removeFromMyList => 'マイリストから外す';

  @override
  String get details => '詳細';

  @override
  String get noDescriptionAvailable => '説明はありません。';

  @override
  String get playWith => '再生アプリ…';

  @override
  String get playMirror => 'ミラーで再生';

  @override
  String get chooseLinkFirst => 'Choose link before playing';

  @override
  String get chooseLinkFirstSubtitle =>
      'Show the link list every time you play an episode';

  @override
  String get chooseTheSourceBeforeItStarts => '開始前にソースを選ぶ';

  @override
  String get reloadLinks => 'リンクを再読み込み';

  @override
  String get fetchFreshStreamsIfPlaybackKeepsFailing => '再生に失敗し続ける場合は新しい配信を取得';

  @override
  String get alsoUpdatesYourConnectedTrackers => '連携中のトラッカーも更新します';

  @override
  String get markThisAndAllAboveAsWatched => 'これより上をすべて視聴済みにする';

  @override
  String get playThisEpisodeWith => 'この話の再生方法';

  @override
  String get builtInPlayer => '内蔵プレーヤー';

  @override
  String get mpvPlayer => 'mpv';

  @override
  String get otherApps => 'ほかのアプリ';

  @override
  String get seeAll2 => 'すべて見る';

  @override
  String get webView => 'WebView';

  @override
  String get openInBrowser => 'ブラウザで開く';

  @override
  String get markAsRead => 'Mark as read';

  @override
  String get copyLink => 'リンクをコピー';

  @override
  String get removeTracking => 'トラッキングを解除';

  @override
  String get noTrackersConnectedNConnectOneInSettingsConnections =>
      'トラッカーが未接続です。\\n設定 → 連携 で接続してください。';

  @override
  String get syncAllAtOnce => 'まとめて同期';

  @override
  String get addTracking => 'トラッキングを追加';

  @override
  String get addToYourList => 'リストに追加';

  @override
  String get removeFromList => 'リストから外す';

  @override
  String get customLists => 'カスタムリスト';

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
  String get notInAny => '未分類';

  @override
  String get status2 => '状態';

  @override
  String get applyChanges => '変更を適用';

  @override
  String get navigationBar => 'ナビゲーションバー';

  @override
  String get navigationBarSubtitle => '表示するタブと順序';

  @override
  String get navDockBehavior => 'Dock behavior';

  @override
  String get keepDockExpanded => 'Keep dock expanded';

  @override
  String get keepDockExpandedSubtitle =>
      'Keep the labels visible while scrolling';

  @override
  String connectedCount(int count) {
    return '$count件接続済み';
  }

  @override
  String get syncLibraryAlreadySynced => 'ライブラリはこのアカウントと同期済みです。';

  @override
  String syncLibraryPushed(int history, int list) {
    return '履歴$history件・リスト$list件をアカウントに同期しました。';
  }

  @override
  String navTabsOnBar(int count, int max) {
    return 'バー上 · $count/$max';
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
  String get navTabsNotShown => '表示されていません';

  @override
  String get navTabsEveryTabOnBar => 'すべての勘定はバーカウンターに記されている。';

  @override
  String get searchMovesToHomeInZMode =>
      'Search moves to the top of Home in Z Mode.';

  @override
  String navTabsHelp(int minTabs, int maxTabs) {
    return 'ドラッグして並べ替えてください。 $minTabs～$maxTabs 個のタブがバーに表示されます。\n\nプロフィールは設定画面への唯一のアクセス方法であるため、ピン留めされています。非表示にすると、この画面に戻る方法がなくなります。スケジュールはストリーミングモードでのみ表示されます。閲覧中は放送スケジュールは表示されません。';
  }

  @override
  String get navTabsStreamingOnly => 'ストリーミング配信のみ';

  @override
  String get navTabsRemove => '取り除く';

  @override
  String navTabsKeepMinTabs(int min) {
    return '少なくとも $min 個のタブを保持する';
  }

  @override
  String get navTabsAdd => '追加';

  @override
  String get navTabsBarFull => 'バーは満員です';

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
    return '追加済み — 利用可能なCloudStreamソース： $count ';
  }

  @override
  String failedToAddRepository(String error) {
    return 'リポジトリの追加に失敗しました: $error';
  }

  @override
  String get repositoryUrlLabel => 'リポジトリURL';

  @override
  String noResultsFor(String query) {
    return '「$query」の検索結果はありません';
  }

  @override
  String get yourSavedTitles => '保存したタイトル';

  @override
  String myListPlusTrackers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'trackers',
      one: 'tracker',
    );
    return 'マイリスト + $count $_temp0';
  }

  @override
  String get sort => '選別';

  @override
  String get shuffle => 'ランダムに選ぶ';

  @override
  String get giveItAName => '名前を付けて';

  @override
  String get youAlreadyHaveThatOne => 'あなたは既にそれを持っています';

  @override
  String get thatNameIsTaken => 'その名前は既に使われています';

  @override
  String get notConnected => '接続されていません';

  @override
  String connectedWithViewer(String name) {
    return '接続済み · $name';
  }

  @override
  String get allTypes => 'いろんなタイプ';

  @override
  String get nothingHereInThisFilter => 'このフィルターには何も含まれていません';

  @override
  String get noMangaHereInThisFilter => 'このフィルターにはマンガはありません';

  @override
  String get noNovelsHereInThisFilter => 'このフィルターには小説はありません';

  @override
  String get mangaYouAddAppearHere => '追加したマンガはここに表示されます';

  @override
  String get novelsYouAddAppearHere => 'あなたが追加した小説はここに表示されます';

  @override
  String get relations => '関係';

  @override
  String get overview => 'Overview';

  @override
  String get director => 'Director';

  @override
  String get writer => 'Writer';

  @override
  String get characters => 'キャラクター';

  @override
  String get noCastInformation => 'キャスト情報なし';

  @override
  String get noRelatedTitles => '関連タイトルはありません';

  @override
  String get markedAsWatched => '視聴済みとしてマーク';

  @override
  String get markedUnwatched => '未視聴としてマークされました';

  @override
  String markedEpisodesAsWatched(int count) {
    return '視聴済みとして $count エピソードをマークしました';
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
    return ' $count 章をダウンロードしますか？';
  }

  @override
  String get cachedSourceJsFiles => 'キャッシュされたソース.jsファイル';

  @override
  String disconnectTrackerQuestion(String name) {
    return '切断 $name?';
  }

  @override
  String trackerDisconnectBody(String name) {
    return '自動同期は停止します。お客様の $name アカウントは変更されていません。いつでも再接続できます。';
  }

  @override
  String connectedAs(String name) {
    return ' $nameとして接続済み';
  }

  @override
  String trackerConnectionCanceled(String name) {
    return '$name 接続がキャンセルされました';
  }

  @override
  String connectTracker(String name) {
    return '接続 $name';
  }

  @override
  String get connectingEllipsis => '接続中...';

  @override
  String updateTrackerAsYouWatch(String name) {
    return '視聴しながら $name を更新してください';
  }

  @override
  String findingTitle(String title) {
    return '「$title」を検索中…';
  }

  @override
  String titleIsntOnThisSource(String title) {
    return '\"$title\" はこのソースには含まれていません';
  }

  @override
  String couldntOpenTitle(String title) {
    return '\"$title\" を開けませんでした';
  }

  @override
  String get noWebPageForThisSource => 'この情報源のウェブページはありません';

  @override
  String get couldNotOpenSourceSite => 'ソースサイトを開けませんでした';

  @override
  String notificationsOffFor(String title) {
    return '「$title」の通知はオフになっています';
  }

  @override
  String youllBeNotifiedOfNewEpisodesFor(String title) {
    return '「$title」の新しいエピソードが公開されたら通知されます';
  }

  @override
  String youllBeNotifiedOfNewChaptersFor(String title) {
    return '「$title」の新しい章が公開されると通知されます';
  }

  @override
  String get external => '外部の';

  @override
  String episodeLabel(int number) {
    return 'エピソード $number';
  }

  @override
  String downloadSeasonEpisode(int season, int episode) {
    return 'ダウンロード S$season:E$episode';
  }

  @override
  String downloadEpisodeLabel(int episode) {
    return 'E$episodeをダウンロード';
  }

  @override
  String get continueLabel => '続く';

  @override
  String continueEpisode(int episode) {
    return '続行 E$episode';
  }

  @override
  String get noEpisodesToDownload => 'ダウンロードできるエピソードはありません';

  @override
  String get addedToDownloads => 'ダウンロードに追加されました';

  @override
  String downloadingNEpisodes(int count) {
    return ' $count エピソードをダウンロード中';
  }

  @override
  String get addToMyList => 'マイリストに追加';

  @override
  String get notifyOnNewChapters => '新しい章が配信されたら通知を受け取る';

  @override
  String get notifyOnNewEpisodes => '新しいエピソードの通知を受け取る';

  @override
  String get allowNotificationsForAlerts =>
      'Allow notifications in Android settings to receive alerts.';

  @override
  String get syncStatusScoreProgress => '同期状況、スコア、進捗状況';

  @override
  String seasonCount(int count) {
    return '$count Seasons';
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
      'このソースには、外部プレーヤーでは送信できない特別なヘッダーが必要です。そのため、内蔵プレーヤーを使用してください。';

  @override
  String timerMinutes(int count) {
    return '$count 分';
  }

  @override
  String couldNotLoadSubtitle(String error) {
    return '字幕を読み込めませんでした: $error';
  }

  @override
  String get speed => 'スピード';

  @override
  String get styledSubtitlesLibassSubtitle =>
      'リアルな.assスタイリング ― 看板、カラオケ。適用するにはエピソードを再度開いてください。';

  @override
  String couldntDownloadFile(String file) {
    return ' $fileをダウンロードできませんでした';
  }

  @override
  String get audioNormalizationSubtitle => '音量を均一化し、静かな会話を強調し、騒々しいシーンを抑えます。';

  @override
  String get playbackSpeed => '再生速度';

  @override
  String get quality => '品質';

  @override
  String get sources => '出典';

  @override
  String get normalSpeed => '普通';

  @override
  String get subtitles => '字幕';

  @override
  String preferredLanguageColon(String name) {
    return '優先言語: $name';
  }

  @override
  String nextCount(int count) {
    return '次へ $count';
  }

  @override
  String allCount(int count) {
    return 'すべて $count';
  }

  @override
  String notSavedCount(int count) {
    return '$count 保存されませんでした';
  }

  @override
  String get airsIn => '放送日';

  @override
  String get selectAll => 'すべて選択';

  @override
  String get best => '最高';

  @override
  String get direct => '直接';

  @override
  String get hls => 'HLS';

  @override
  String serverWithHost(int number, String host) {
    return 'サーバー $number · $host';
  }

  @override
  String serverNumber(int number) {
    return 'サーバー $number';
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
  String get chapterOneAtATimeWarning =>
      'これは一度に1章ずつ再生されるため、時間がかかる場合があります。ダウンロード画面から停止できます。';

  @override
  String queuedChapters(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count chapters',
      one: '1 chapter',
    );
    return 'キューに追加済み $_temp0';
  }

  @override
  String seasonNumber(int number) {
    return 'シーズン $number';
  }

  @override
  String get listView => 'リストビュー';

  @override
  String get gridView => 'グリッドビュー';

  @override
  String get refreshingChapters => '爽快な章立て…';

  @override
  String get refreshingEpisodes => '爽快なエピソード…';

  @override
  String chapterLabel(int number) {
    return 'Chapter $number';
  }

  @override
  String get continueBadge => '続く';

  @override
  String get fillerBadge => 'フィラー';

  @override
  String get downloadUnsupported => 'ダウンロード対象外';

  @override
  String get retryDownload => 'ダウンロードを再試行';

  @override
  String get downloadEpisode => 'エピソードをダウンロード';

  @override
  String get pauseDownload => 'ダウンロードを一時停止';

  @override
  String fromEpisode(int episode) {
    return 'E$episodeから';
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
    return 'エピソード $number、 $title';
  }

  @override
  String searchColon(String query) {
    return '検索: $query';
  }

  @override
  String decoderColon(String label) {
    return 'デコーダー・ $label';
  }

  @override
  String get megaSkipDuration => 'MegaSkipの期間';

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
  String get sourceTimedOut => 'タイムアウト';

  @override
  String get blockedByTheSite => 'サイトによってブロックされました';

  @override
  String get sourceCouldntBeReached => '連絡が取れませんでした';

  @override
  String get thatSourceCouldNotBeReached => 'その情報源には連絡が取れませんでした';

  @override
  String get noSourceCouldBeReached => '情報源に連絡が取れなかった';

  @override
  String andNMore(int count) {
    return 'その他 $count 件';
  }

  @override
  String get tryClearingYourFiltersOrSearchDifferentTitle =>
      'フィルターを解除するか、別のタイトルで検索してみてください。';

  @override
  String noModeSourcesYet(String mode) {
    return 'まだ $mode ソースがありません';
  }

  @override
  String get browseRepositories => 'リポジトリを閲覧する';

  @override
  String filteredSource(String source) {
    return 'フィルタリング済み · $source';
  }

  @override
  String get turnAllOn => 'すべてオンにする';

  @override
  String get sortUpper => '選別';

  @override
  String get typeUpper => 'タイプ';

  @override
  String get audioUpper => 'オーディオ';

  @override
  String get genreUpper => 'ジャンル';

  @override
  String get searchGroupMyLibrary => 'マイライブラリ';

  @override
  String get searchGroupOffline => 'オフライン';

  @override
  String get genreMatchAny => 'いずれか';

  @override
  String get genreMatchAll => 'すべて';

  @override
  String get filterPresets => 'プリセット';

  @override
  String get saveFilterPreset => 'プリセットを保存';

  @override
  String get presetName => 'プリセット名';

  @override
  String get movieLabel => '映画';

  @override
  String get speakTheTitle => 'タイトルを言ってください';

  @override
  String get signedIn => 'ログイン済み';

  @override
  String get syncYourListNav => 'リストを同期する';

  @override
  String get sourceNavLabel => 'ソース';

  @override
  String get activeSourceHint => '現在';

  @override
  String clearKindHistoryTitle(String kind) {
    return 'Clear $kind history?';
  }

  @override
  String clearKindHistoryBody(String noun, String kind) {
    return 'これにより、 $kind の履歴から $noun がすべて削除されます。その他の履歴、リスト、ダウンロードは影響を受けません。';
  }

  @override
  String get showsYouWatchWillAppearHere =>
      '視聴した番組はここに表示されるので、中断したところから視聴を再開できます。';

  @override
  String get mangaYouReadWillAppearHere =>
      '読んだ漫画はここに表示されるので、中断したところから読み始めることができます。';

  @override
  String get novelsYouReadWillAppearHere =>
      '読んだ小説はここに表示されるので、中断したところから読み始めることができます。';

  @override
  String episodeWatchedPct(int number, int percent) {
    return 'エピソード $number · $percent%視聴済み';
  }

  @override
  String percentWatched(int percent) {
    return '$percent% watched';
  }

  @override
  String addSourceFromProvidersHint(String content) {
    return 'プロバイダーからソースを追加すると、 $content がここに表示されます。';
  }

  @override
  String continueDotEpisode(int episode) {
    return '続行 · E$episode';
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
  String get logOutQuestion => 'ログアウト？';

  @override
  String get contentShows => 'ショー';

  @override
  String get contentManga => 'マンガ';

  @override
  String get contentNovels => '小説';

  @override
  String get historyKindWatch => '時計';

  @override
  String get historyKindManga => 'マンガ';

  @override
  String get historyKindNovel => '小説';

  @override
  String get historyNounShow => '見せる';

  @override
  String get historyNounMangaItem => 'マンガ';

  @override
  String get historyNounNovelItem => '小説';

  @override
  String get qualityAndAudio => '品質とオーディオ';

  @override
  String get sectionPlayer => 'プレーヤー';

  @override
  String get sectionGestures => 'ジェスチャー';

  @override
  String get sectionCache => 'キャッシュ';

  @override
  String get gestures => 'ジェスチャー';

  @override
  String get cache => 'キャッシュ';

  @override
  String get social => '社交';

  @override
  String get appSection => 'アプリ';

  @override
  String get team => 'チーム';

  @override
  String get communityContributors => 'コミュニティ貢献者';

  @override
  String get accentColour => 'アクセントカラー';

  @override
  String get display => '画面';

  @override
  String get appIcon => 'アプリのアイコン';

  @override
  String get splashStyle => 'Splash';

  @override
  String get splashStyleBlurb => 'What plays while the app starts up.';

  @override
  String get currentLocation => '現在位置';

  @override
  String get availableDrives => '利用可能なドライブ';

  @override
  String get dataSection => 'データ';

  @override
  String get modeLabel => 'モード';

  @override
  String get tapAZoneToChangeIt => '変更するにはゾーンをタップしてください';

  @override
  String get supportTitle => 'サポート';

  @override
  String enjoyingApp(String appName) {
    return ' $appNameを楽しんでいますか？';
  }

  @override
  String donateBlurb(String appName) {
    return '$appName は無料で広告も表示されません。もしあなたのホーム画面にこのアプリを置いてくださっているなら、ちょっとしたチップをいただけると、新機能の追加、バグ修正、アップデートの迅速化など、アプリの成長につながります。どんな小さなご支援でも本当に助かります。ありがとうございます！♥';
  }

  @override
  String get upiIdCopied => 'UPI IDがコピーされました';

  @override
  String get upiIndia => 'UPI · インド';

  @override
  String get askBeforeJumpingSubtitle => '中断した場所以外の場所を開くと、進行状況が移動せずに検索できます。';

  @override
  String get autoTrackSubtitle =>
      '視聴しながらAniList、MyAnimeList、Simklを更新してください。Offモードでは、手動でタイトルを追跡できます。';

  @override
  String get closeConfirmationAsk => 'プレイヤーを離れる前に尋ねてください';

  @override
  String get closeConfirmationDirect => 'すぐに退出してください。';

  @override
  String get closeConfirmationDoubleBack => '戻るボタンを2回押して終了します';

  @override
  String get autoSkipFillerSubtitle => '次のエピソードに進む際に、フィラー部分をスキップしてください（アニメのみ）';

  @override
  String get playTrailersInHDSubtitle =>
      '利用可能な場合は最大1080p、利用できない場合は標準画質にフォールバックします。データ使用量が増えます。';

  @override
  String get nativeTvPlayerSubtitle => '推奨。古いプレーヤーの方が好みの場合のみオフにしてください。';

  @override
  String get softwareAudioSubtitle =>
      'Dolby/DTS音声が無音の場合のみオンにしてください。一部のテレビでは不安定になる場合があります。';

  @override
  String get playerInfoOff => 'オフ';

  @override
  String playerInfoFieldsCount(int count) {
    return '$count 個のフィールド（ⓘボタン）';
  }

  @override
  String downloadingPercent(int percent) {
    return 'ダウンロード中… $percent%';
  }

  @override
  String get tapToDownloadShaders => 'タップしてシェーダーをダウンロード（約0.8MB）';

  @override
  String get noOtherVideoAppsFound =>
      '他の動画アプリは見つかりませんでした。MX Player、VLC、mpv、Just Player、またはNext Playerをインストールしてください。';

  @override
  String get externalApp => '外部アプリ';

  @override
  String get noSubsResumeSuffix => '・履歴書/代替案なし';

  @override
  String get pickWhatShowsOverVideo =>
      '動画の上に表示する内容を選択してください（コントロールと一緒に表示されます）。YouTubeの「オタク向け統計情報」のようなものです。';

  @override
  String get styledSubtitlesLibassSubtitlePlayback =>
      'リアルな.assスタイル ― フォント、配置、カラオケ、記号。アニメに最適。次回のエピソードから適用されます。';

  @override
  String get subtitleStyleSubtitle => 'フォント、色、アウトライン、透明度、サイズ、位置 — ライブプレビュー付き';

  @override
  String get keySavedOnlineSearchEnabled => 'キーが保存されました - オンライン検索が有効になりました';

  @override
  String get incognitoModeBlurb =>
      'オンになっている間は、検索、視聴履歴、トラッカーのスクロブリング、Discordのプレゼンスが一時停止され、オフにするまで何も記録されません。';

  @override
  String get enableNsfwSourcesBody =>
      'これは、ソースリストと切り替え画面で18歳以上向けのコンテンツを表示する機能です。成人向けコンテンツを表示したい場合のみ、この機能をオンにしてください。';

  @override
  String get showNsfwAniyomiSourcesBody =>
      'これは、ソースリストとスイッチャーで、Aniyomi拡張機能が18歳以上向けとしてフラグ付けされていることを示します。成人向けコンテンツを表示したい場合のみ、この機能を有効にしてください。';

  @override
  String get sourcesMarked18Hidden =>
      '18歳以上向けのコンテンツとしてマークされたソースは、この設定が有効になっていない限り、ソース一覧とソース切り替え機能から非表示になります。';

  @override
  String get syncProgressAsYouWatch => '視聴しながら進行状況を同期';

  @override
  String get connectionsBlurb =>
      '視聴状況とリストの状態をアカウント間で同期します。アニメは3つのアカウントすべてに同期され、映画とシリーズはSimklに同期されます。';

  @override
  String get connectDiscord => 'Discordに接続する';

  @override
  String get signInSoYourStatusCanShow => 'サインインすると、あなたのステータスがプロフィールに表示されます';

  @override
  String get disconnectDiscordBody =>
      'Rich Presenceは停止し、このデバイスからトークンが削除されます。Discordアカウントは変更されません。いつでも再接続できます。';

  @override
  String get discordPresenceBlurb =>
      'アプリを開いている間、Discordプロフィールに「視聴中： <title> • エピソードN」（および閲覧中のコンテンツ）を表示します。Discordのログイン情報を使用し、このデバイスにのみ保存されます。いつでもオフにできます。';

  @override
  String get github => 'GitHub';

  @override
  String get telegram => '電報';

  @override
  String get accentColourBlurb => 'ボタン、チップ、進行状況、選択されたアイテム全体で使用されるハイライトカラー。';

  @override
  String get appIconBlurb =>
      'ホーム画面上のアイコンです。アイコンを変更するとHutatsuが閉じます。Androidがランチャーのエントリを切り替える必要があるためです。';

  @override
  String useTheIcon(String label) {
    return ' $label アイコンを使用しますか？';
  }

  @override
  String get useTheIconBody =>
      'Androidが新しいアイコンを適用するため、Hutatsuは一時的に閉じます。その後、ホーム画面から再度起動してください。\n\nHutatsuがフォルダやドックにある場合は、再度追加する必要があるかもしれません。';

  @override
  String get animRise => '上昇';

  @override
  String get animRiseDesc => 'リフトとフェードイン';

  @override
  String get animFade => 'フェード';

  @override
  String get animFadeDesc => 'フェードイン、動きなし';

  @override
  String get animZoom => 'ズーム';

  @override
  String get animZoomDesc => '見た目通りに拡大します';

  @override
  String get usedInVerticalMode => '縦型モードで使用する場合、章は1つの連続した帯状部分として表示されます。';

  @override
  String get usedWhenPagesTurn =>
      'ページが左右にめくる際に使用します。右から左への表示モードでは、2つのページングゾーンが入れ替わります。';

  @override
  String get openPullRequestOnGitHub =>
      'GitHubでプルリクエストを作成すると、あなたの名前が自動的にここに表示されます。';

  @override
  String get onThisDevice => 'このデバイスでは';

  @override
  String get newDownloadsSaveHere =>
      '新規ダウンロードはここに保存されます。既に完了したダウンロードは元の場所に残ります。';

  @override
  String get torrentsOffWifiBlurb =>
      'オフ＝トレントはWi-Fi接続時のみ動作します（モバイルデータ通信量を節約できます）。トレントのストリーミング再生は大量のデータ通信量を消費します。';

  @override
  String get everyControlIsOnABar => 'すべての操作部はバー上に配置されています。';

  @override
  String get nothingHereMoveControl => 'ここには何もありません。Moveを使ってコントロールを移動させてください。';

  @override
  String get playerControlsHelp =>
      'バー内でドラッグして並べ替えることができます。移動ボタンを使ってコントロールを別の場所に移動できます。非表示のコントロールは、プレーヤー内の「⋮ その他」メニューから引き続き利用できます。\n\n「戻る」「ロック」「設定」は上部のバーに固定されており、番組タイトルも同じ行に表示されます。上部に要素を追加すればするほど、タイトルの表示スペースは狭くなります。';

  @override
  String topBarFull(String label) {
    return '$label （フル）';
  }

  @override
  String get apiKeyLabel => 'APIキー';

  @override
  String secondsShort(int count) {
    return '$count秒';
  }

  @override
  String get gotIt => 'わかった';

  @override
  String signInToAction(String action) {
    return ' $actionにサインインしてください';
  }

  @override
  String get cloudBackupFailed =>
      'クラウドバックアップに失敗しました。インターネット接続を確認してください。繰り返し失敗する場合は、クラウドバックアップストアがまだ設定されていない可能性があります。';

  @override
  String restoreFailed(String error) {
    return '復元に失敗しました: $error';
  }

  @override
  String get noBackupFilesOnDevice =>
      'このデバイスにはバックアップファイルが見つかりませんでした。まずバックアップファイルを保存するか、「クラウドから復元」を使用してください。';

  @override
  String get backupScreenBlurb =>
      'ソース、リスト、設定を、デバイス上のファイルまたはHutatsuアカウントに保存してください。復元しても、既存のデータは追加されるだけで、削除されることはありません。';

  @override
  String get includeInTheBackup => 'バックアップに含める';

  @override
  String get sourcesAndRepos => 'ソースとリポジトリ';

  @override
  String get installedSourcesAndRepoLinks => 'インストール済みのソースとそのリポジトリへのリンク';

  @override
  String get libraryBundle => '図書館';

  @override
  String get myListAndContinueWatching => 'マイリストと視聴を続ける';

  @override
  String get appSettingsBundle => 'アプリ設定';

  @override
  String get notificationsBundle => 'Notifications';

  @override
  String get subscribedShowsAndNotifications =>
      'Subscribed shows and your notifications list';

  @override
  String get playerSubtitlesQualityPreferences => 'プレーヤー、字幕、画質、設定';

  @override
  String lastCloudBackup(String when) {
    return '最後のクラウドバックアップ: $when';
  }

  @override
  String get never => '一度もない';

  @override
  String restoredColon(String names) {
    return '復元済み: $names。';
  }

  @override
  String couldnTReinstall(String failures) {
    return '再インストールできませんでした:\n$failures';
  }

  @override
  String onLatestVersion(String versionSuffix) {
    return '最新バージョン$versionSuffixを使用しています。';
  }

  @override
  String get joinBetaUpdatesBody =>
      'プレリリース版をいち早く入手できます。不安定な場合もありますので、不具合が発生した場合は、この機能をオフにしてください。次回のアップデートで安定版に戻ります。いつでも利用を停止できます。';

  @override
  String get betaUpdateAvailable => 'ベータ版アップデートが利用可能です';

  @override
  String get updateAvailable => 'アップデートが利用可能';

  @override
  String get startingInstaller => 'インストーラーを起動しています…';

  @override
  String get couldnTOpenInstaller =>
      'インストーラーを開けませんでした。システム設定で「不明なアプリのインストールを許可する」を有効にしてから、もう一度お試しください。';

  @override
  String get downloadFailedCheckConnection =>
      'ダウンロードに失敗しました。接続状況を確認して、もう一度お試しください。';

  @override
  String get libraryIsntSavedReconnect =>
      'ライブラリはまだクラウドに保存されていません。ログアウトすると、このデバイスからライブラリが削除されます。先にバックアップするために再接続しますか？';

  @override
  String sessionExpiredEnterPassword(String account) {
    return 'Your session expired. Enter your password to reconnect $account and sync your library.';
  }

  @override
  String get yourAccount => 'あなたのアカウント';

  @override
  String get reconnecting => '再接続しています...';

  @override
  String get wrongPassword => 'パスワードが間違っています';

  @override
  String trackersSynced(String list) {
    return '同期されたトラッカー数: $list';
  }

  @override
  String signInOnDevice(String device) {
    return ' $deviceにサインインしますか？';
  }

  @override
  String get thisTV => 'このテレビ';

  @override
  String get announcements => 'お知らせ';

  @override
  String get subscribedShows => '購読番組';

  @override
  String get noNotificationsYet =>
      '通知はまだありません。\n\n番組のベルアイコンをタップすると、新しいエピソードが公開された際に通知が届きます。';

  @override
  String get hostBadge => 'ホスト';

  @override
  String controlGivenTo(String name) {
    return ' $nameに制御権が与えられた';
  }

  @override
  String get youReTheHost => 'あなたがホストです';

  @override
  String couldnTCreateParty(String error) {
    return 'パーティを作成できませんでした: $error';
  }

  @override
  String get series => 'シリーズ';

  @override
  String get movie => '映画';

  @override
  String epWithTime(String episode, String time) {
    return 'Ep $episode · $time';
  }

  @override
  String chooseChapterSemantic(String title, String subtitle) {
    return '$title、 $subtitle。章を選択してください';
  }

  @override
  String chapterProgress(int current, int total) {
    return '第 $current 章 / $total章';
  }

  @override
  String chapterNumber(int number) {
    return 'Chapter $number';
  }

  @override
  String activeSourceColon(String name) {
    return 'アクティブなソース: $name';
  }

  @override
  String settingsSemantic(String name) {
    return '$name、設定';
  }

  @override
  String get enterTheCodeShownOnTV => 'テレビ画面に表示されているコードを入力してください。';

  @override
  String get codeNotFoundExpired => 'そのコードは見つかりませんでした。有効期限が切れている可能性があります。';

  @override
  String get alsoSendTrackers => '追跡ツール（AniList、MyAnimeList、Simklなど）も送ってください。';

  @override
  String get scrollRowsOrSearch => 'ホーム画面で各行をスクロールするか、画面下部の検索をタップしてください。';

  @override
  String get openTitleAndPlay =>
      'タイトルを開いて「再生」をタップしてください。シリーズ作品の場合は、まずエピソードを選択してください。';

  @override
  String get switchSourceAtTop => '画面上部のソース名をタップして、別のソースに切り替えてください。';

  @override
  String get tapDownloadForOffline => 'タイトルをタップしてダウンロードすると、「ダウンロード」から後で視聴できます。';

  @override
  String get faqSourceNotWorkingQ => 'ソースが機能していませんか？';

  @override
  String get faqSourceNotWorkingA =>
      'ソースは変更される場合があります。上部からソースを切り替えるか、「設定」→「ソースの状態」を確認してください。';

  @override
  String get faqSubOrDubQ => '字幕版か吹き替え版か？';

  @override
  String get faqSubOrDubA => 'アニメ作品のタイトルにある字幕／吹き替え切り替え機能を使用してください。';

  @override
  String get faqDownloadsQ => 'ダウンロードしたファイルはどこにありますか？';

  @override
  String get faqDownloadsA => '設定 → ダウンロード — いつでもオフラインで視聴できます。';

  @override
  String get resetPasswordBody =>
      'アカウントに登録されているメールアドレスを入力してください。新しいパスワードを設定するためのリンクをお送りします。';

  @override
  String get couldnTSignIn => 'ログインできませんでした';

  @override
  String get aniyomi => 'アニヨミ';

  @override
  String get mihon => 'ミホン';

  @override
  String get tsundoku => 'Tsundoku';

  @override
  String get ireader => 'IReader';

  @override
  String get lnreader => 'LNリーダー';

  @override
  String get cloudStream => 'クラウドストリーム';

  @override
  String installedCount(int count) {
    return '$count インストール済み';
  }

  @override
  String installedName(String name) {
    return 'インストール済み $name';
  }

  @override
  String uninstalledName(String name) {
    return 'アンインストール済み $name';
  }

  @override
  String removedName(String name) {
    return '削除済み $name';
  }

  @override
  String updatedName(String name) {
    return ' $nameを更新しました';
  }

  @override
  String installFailed(String error) {
    return 'インストール失敗: $error';
  }

  @override
  String uninstallFailed(String error) {
    return 'アンインストールに失敗しました: $error';
  }

  @override
  String removeFailed(String error) {
    return '削除に失敗しました: $error';
  }

  @override
  String updateFailed(String error) {
    return '更新に失敗しました: $error';
  }

  @override
  String checkFailed(String error) {
    return 'チェック失敗: $error';
  }

  @override
  String failedToAddRepo(String error) {
    return 'リポジトリの追加に失敗しました: $error';
  }

  @override
  String uninstallNameQuestion(String name) {
    return 'アンインストール $name?';
  }

  @override
  String removeNameQuestion(String name) {
    return ' $nameを削除しますか？';
  }

  @override
  String updateNameToVersion(String name, String version) {
    return '$name、v$versionに更新';
  }

  @override
  String updateArrowVersion(String version) {
    return '更新 → v$version';
  }

  @override
  String get repoBaseUrl => 'リポジトリのベースURL';

  @override
  String get repoBaseUrlHint => 'https://.../repo';

  @override
  String get pluginIndexUrl => 'プラグインインデックスURL';

  @override
  String get pluginIndexUrlHint => 'https://.../plugins.min.json';

  @override
  String get manifestUrl => 'マニフェストURL';

  @override
  String get manifestUrlHint => 'https://.../index.json';

  @override
  String get repoUrl => 'リポジトリURL';

  @override
  String get repoUrlHint => 'https://.../repo.json';

  @override
  String get repoUrlOrShortcodeHint => 'Repository URL or shortcode';

  @override
  String get customNameOptional => 'カスタム名（任意）';

  @override
  String get leaveBlankToUseRepo => 'リポジトリを使用する場合は空欄のままにしてください。';

  @override
  String get alreadyInstalledSourcesStay =>
      'このリポジトリから既にインストールされているソースは、そのままインストールされた状態のままです。';

  @override
  String get alreadyInstalledExtensionsStay =>
      'このリポジトリから既にインストールされている拡張機能は、そのままインストールされたままになります。';

  @override
  String updateAllCount(int count) {
    return 'すべて更新 ($count)';
  }

  @override
  String updatedSourcesCount(int done, String suffix) {
    return '更新されたソース $done $suffix';
  }

  @override
  String get slow => '遅い';

  @override
  String get noResults => '結果がありません';

  @override
  String get timedOut => 'タイムアウト';

  @override
  String get blocked => 'ブロックされました';

  @override
  String get notUsable => '使用できません';

  @override
  String get openThisSource => 'このソースを開く';

  @override
  String nameRemovedFromSearch(String name) {
    return '$name が検索結果から削除されました';
  }

  @override
  String connectLabel(String label) {
    return '接続 $label';
  }

  @override
  String scanToLogInWith(String label) {
    return 'ブラウザで\n$label をスキャンしてログインしてください';
  }

  @override
  String get anilist => 'アニメリスト';

  @override
  String get myAnimeList => 'MyAnimeList';

  @override
  String get simkl => 'シムクル';

  @override
  String get code => 'コード';

  @override
  String get signInToBackUpToCloud => 'クラウドへ戻る';

  @override
  String get signInToRestoreFromCloud => 'クラウドから復元';

  @override
  String get signInToUseThis => 'これを使う';

  @override
  String get enabled => '有効';

  @override
  String get disabled => '無効';

  @override
  String sourcesCount(int count) {
    return '$count ソース';
  }

  @override
  String removeRepoSemantic(String name) {
    return '$name、リポジトリを削除';
  }

  @override
  String repoDisplaySemantic(String name) {
    return '$name、';
  }

  @override
  String entryInstalledSemantic(String name, String state) {
    return '$name、 $state';
  }

  @override
  String repoSourcesCount(String name, int count) {
    return '$name、 $count ソース';
  }

  @override
  String repoRefreshSemantic(String name) {
    return '$name、更新';
  }

  @override
  String repoUpdateAllSemantic(String name, int count) {
    return '$name、すべて更新（$count）';
  }

  @override
  String repoRemoveSemantic(String name) {
    return '$name、削除';
  }

  @override
  String sourceUpdateSemantic(String name) {
    return '$name、更新';
  }

  @override
  String sourceUninstallSemantic(String name) {
    return '$name、アンインストール';
  }

  @override
  String sourceInstallSemantic(String name) {
    return '$name、インストール';
  }

  @override
  String sourceSettingsSemantic(String name) {
    return '$name、設定';
  }

  @override
  String sourceRemoveSemantic(String name) {
    return '$name、削除';
  }

  @override
  String sourceEnabledSemantic(String name, String state) {
    return '$name、 $state';
  }

  @override
  String titleInstalledCount(String title, int count) {
    return '$title、 $count 個インストール済み';
  }

  @override
  String titleCheckUpdatesSemantic(String title) {
    return '$title、アップデートを確認してください';
  }

  @override
  String titleRemoveRepoSemantic(String title) {
    return '$title、リポジトリを削除';
  }

  @override
  String titleApplyUpdatesSemantic(String title, String what) {
    return '$title、 $whatを適用';
  }

  @override
  String get oneUpdate => '1件の更新';

  @override
  String nUpdates(int count) {
    return '$count 件の更新';
  }

  @override
  String percentRead(int percent) {
    return '$percent% read';
  }

  @override
  String get couldntLoadDownloadOptions => 'ダウンロードオプションを読み込めませんでした';

  @override
  String selectedEpisodesOfTotal(int selected, int total) {
    return '$selected of $total episodes';
  }

  @override
  String episodeSemantic(int number) {
    return 'エピソード $number';
  }

  @override
  String get textColour => 'テキストの色';

  @override
  String get textOpacity => 'テキストの不透明度';

  @override
  String get outlineStyle => 'アウトラインスタイル';

  @override
  String get ownStylingKept => '独自のスタイルを持つ字幕は、スタイル付き字幕が有効な間そのまま表示されます';

  @override
  String get outlineColour => '輪郭の色';

  @override
  String get outlineWidth => 'アウトラインの幅';

  @override
  String get positionTop => '上';

  @override
  String get positionBottom => '底';

  @override
  String get subtitleSize => 'サイズ';

  @override
  String get colourWhite => '白';

  @override
  String get colourYellow => '黄色';

  @override
  String get colourGreen => '緑';

  @override
  String get colourRed => '赤';

  @override
  String get colourBlack => '黒';

  @override
  String get tapToDownloadFont => 'タップしてダウンロード';

  @override
  String get subtitleOutlineNone => 'なし';

  @override
  String get subtitleOutlineSoft => 'ソフトシャドウ';

  @override
  String get subtitleOutlineOutline => '概要';

  @override
  String get subtitleOutlineBold => '太字のアウトライン';

  @override
  String get subtitleOutlineShadow => 'ドロップシャドウ';

  @override
  String get subtitleOutlineGlow => '光る';

  @override
  String noSubtitlesFoundFor(String query) {
    return '「$query」の字幕は見つかりませんでした。';
  }

  @override
  String searchFailedWithError(String error) {
    return '検索失敗: $error';
  }

  @override
  String downloadFailedWithError(String error) {
    return 'ダウンロード失敗: $error';
  }

  @override
  String decreaseDelay(String label) {
    return '減少 $label';
  }

  @override
  String increaseDelay(String label) {
    return '増加 $label';
  }

  @override
  String alignedDelay(String offset) {
    return '整列済み $offset';
  }

  @override
  String get subtitleSyncVoiceCaptured =>
      '音声が録音されました✓ — 字幕が表示されるまで再生し、「字幕が表示されました」をタップしてください。（このシートは閉じても構いません。）';

  @override
  String get subtitleSyncTextCaptured =>
      '字幕がキャプチャされました ✓ — セリフが聞こえたら、「音声が聞こえます」をタップします。';

  @override
  String get subtitleSyncHint => '自動同期：セリフが聞こえたらタップし、字幕が表示されたらタップしてください。';

  @override
  String get voiceHeard => '声が聞こえる';

  @override
  String get subtitleSeen => '字幕が表示されました';

  @override
  String get contrast => '対比';

  @override
  String get saturation => '飽和';

  @override
  String get gamma => 'ガンマ';

  @override
  String get hue => '色相';

  @override
  String get drm => 'DRM';

  @override
  String get sourceFallback => 'ソース';

  @override
  String get expandAll => 'すべて展開';

  @override
  String downloadedSummary(int count, String size) {
    return '$count ダウンロード · $size';
  }

  @override
  String ofTotalDownloaded(int done, int total) {
    return ' $total件中$done 件';
  }

  @override
  String episodesDownloadedOfTotal(int done, int total) {
    return '$done / $total ダウンロード済み';
  }

  @override
  String removeAllEpisodesOfShow(int count, String title) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count episodes',
      one: '1 episode',
    );
    return 'このデバイスから「$title」のすべての $_temp0 を削除しますか？';
  }

  @override
  String get mangaChaptersYouDownloadAppearHere =>
      'ダウンロードしたマンガのチャプターはここに表示されます';

  @override
  String get parallelDownloadsSubtitle =>
      '同時にダウンロードできるエピソード数はいくつですか？チャプターは常に1つずつダウンロードされます。';

  @override
  String get connectionsPerDownloadSubtitle =>
      'エピソードで使用されるセグメント接続数と、チャプター内で一度に取得されるページ数。数値が大きいほど高速で、一度に取得されるデータ量が多くなります。';

  @override
  String get savingToYourFolder => 'フォルダに保存しています…';

  @override
  String get notAvailableOfflineYet => 'オフラインではまだ利用できません';

  @override
  String get downloadFileGone =>
      'That file is gone — it may have been deleted outside the app';

  @override
  String get downloadQueued => 'キューに登録';

  @override
  String get downloadPreparing => '準備中…';

  @override
  String get downloadFinalizing => 'Processing…';

  @override
  String downloadPausedProgress(int percent) {
    return '一時停止中 · $percent%';
  }

  @override
  String downloadProgressPercent(int percent) {
    return '$percent%';
  }

  @override
  String downloadProgressPercentOfSize(int percent, String size) {
    return '$percent%の $size';
  }

  @override
  String get downloadCanceled => 'キャンセル';

  @override
  String get downloadFailedStatus => '失敗した';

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
    return '$speed MB/秒';
  }

  @override
  String downloadSpeedKbps(int speed) {
    return '$speed KB/秒';
  }

  @override
  String episodeWithTitleDot(int number, String title) {
    return 'E$number · $title';
  }

  @override
  String get mangaDownloads => 'マンガのダウンロード';

  @override
  String get novelDownloads => '小説のダウンロード';

  @override
  String get downloadingSection => 'ダウンロード中';

  @override
  String stopAllCount(int count) {
    return 'すべて停止 ($count)';
  }

  @override
  String clearFailedCount(int count) {
    return 'クリアに失敗しました（$count）';
  }

  @override
  String stopDownloadingBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count queued chapters',
      one: '1 queued chapter',
    );
    return 'キャンセル $_temp0。既にダウンロード済みのチャプターは保持されます。';
  }

  @override
  String clearedFailedCount(int count) {
    return 'クリア $count 失敗';
  }

  @override
  String chapterPagesProgress(int done, int total) {
    return '$done/$total ページ';
  }

  @override
  String showTitleQueued(String title) {
    return '$title · キューに追加済み';
  }

  @override
  String showTitleDownloading(String title) {
    return '$title · ダウンロード中…';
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
    return 'このデバイスから「$title」のすべての $_temp0 を削除しますか？';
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
  String get deleteAllEpisodesTooltip => 'すべてのエピソードを削除';

  @override
  String get deleteAllChaptersTooltip => 'すべての章を削除';

  @override
  String get cancelDownloadTooltip => 'キャンセル';

  @override
  String get removeDownloadTooltip => '取り除く';

  @override
  String get positionLabel => '位置';

  @override
  String get relativeTomorrow => '明日';

  @override
  String get scheduleSlotMorning => '朝';

  @override
  String get scheduleSlotAfternoon => '午後';

  @override
  String get scheduleSlotEvening => '夕方';

  @override
  String get scheduleSlotLateNight => '深夜';

  @override
  String get nothingAiringOnThisDay => 'この日は何も放送されません。';

  @override
  String get nothingReleasingOnThisDay => 'この日は何もリリースされません。';

  @override
  String get noneOfFollowedAirOnThisDay => 'あなたが観ているアニメは、この日はどれも放送されません。';

  @override
  String get scheduleAired => '放送済み';

  @override
  String get scheduleLive => '● ライブ';

  @override
  String get scheduleSoon => 'すぐ';

  @override
  String scheduleInHours(int hours) {
    return ' $hours時間';
  }

  @override
  String scheduleInDays(int days) {
    return ' ${days}d において';
  }

  @override
  String scheduleCountDot(int count, String noun) {
    return '・ $count $noun';
  }

  @override
  String get scheduleNounAiring => '放送中';

  @override
  String get scheduleNounReleasing => 'リリース';

  @override
  String seriesWithDate(String date) {
    return 'シリーズ · $date';
  }

  @override
  String movieWithDate(String date) {
    return '映画 · $date';
  }

  @override
  String todayWithDate(String date) {
    return '今日、 $date';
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
      'リポジトリのベースURLを貼り付けてください。アプリが自動的にインデックスファイルを見つけます。index.pbまたはindex.jsonへの直接リンクでも問題ありません。';

  @override
  String get pasteRepoBaseUrlTsundoku =>
      'リポジトリのベース URL を貼り付けてください — アプリがインデックスファイルを見つけます。index.pb や index.json への直接リンクでも構いません。';

  @override
  String get pasteRepoBaseUrlIReader =>
      'リポジトリのベース URL を貼り付けてください。アプリが index.min.json を自動で見つけます。index.min.json への直接リンクでも構いません。';

  @override
  String get pasteRepoBaseUrlAniyomi =>
      'リポジトリのベース URL を貼り付けてください。アプリが自動的に「/index.min.json」を追加します。';

  @override
  String get pasteRepoBaseUrlAniyomiTv =>
      'リポジトリのベース URL を貼り付けてください。アプリが自動的に「/index.min.json」を追加します。';

  @override
  String get pasteRepoIndexJsonUrl =>
      'リポジトリのindex.jsonのURLを貼り付けてください。これは、リポジトリ内のすべてのソースを一覧表示するJSONファイルであり、単一のプロバイダーの.js URLではありません。';

  @override
  String get pasteRepoIndexJsonUrlShort =>
      'リポジトリのindex.jsonファイルのURLを貼り付けてください。';

  @override
  String get pasteCloudStreamRepoUrlFull =>
      'CloudStreamリポジトリのURLを貼り付けてください。アプリはそこにリストされているすべてのソースを読み込みます。';

  @override
  String get youCanAddRepoBackLater => 'リポジトリは後で再度追加できます。';

  @override
  String get failedToLoad => '読み込みに失敗しました';

  @override
  String failedToLoadError(String error) {
    return '読み込みに失敗しました: $error';
  }

  @override
  String get noSourceLoaded =>
      'ソースが読み込まれませんでした。拡張機能に互換性がないか、ダウンロードに失敗した可能性があります。';

  @override
  String get repoAdded => 'リポジトリを追加しました。';

  @override
  String repoAddedWithSources(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'sources',
      one: 'source',
    );
    return 'リポジトリが追加されました — $count $_temp0';
  }

  @override
  String repoAddedWithSourcesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'sources',
      one: 'source',
    );
    return 'リポジトリが追加されました — $count $_temp0 が利用可能です。必要なものをインストールしてください。';
  }

  @override
  String get upToDate => '最新の';

  @override
  String updatedNSources(int count) {
    return '更新されたソース： $count ';
  }

  @override
  String get enterManifestUrl => 'マニフェストURLを入力してください。';

  @override
  String get approve => '承認する';

  @override
  String get changePhoto => '写真を変更する';

  @override
  String get typingIsAPain => 'タイピングは面倒くさい？';

  @override
  String get dontHaveAnAccount => 'アカウントをお持ちではありませんか？';

  @override
  String get signUp => 'サインアップ';

  @override
  String get resetLinkSent => 'リセットリンクが送信されました。メール（迷惑メールフォルダも含む）をご確認ください。';

  @override
  String get codeExpired => 'コードの有効期限が切れました';

  @override
  String get somethingWentWrong => '問題が発生しました';

  @override
  String get pairingCodeTimedOut => 'ペアリングコードの有効期限が切れました。新しいコードを取得してください。';

  @override
  String get couldntStartPairing => 'ペアリングを開始できませんでした。接続を確認してください。';

  @override
  String get approvalFailed => '承認に失敗しました。もう一度お試しください。';

  @override
  String get pickAtLeastOneTracker => '接続済みのトラッカーを少なくとも1つ選択してください。';

  @override
  String get sendFailedTryAgain => '送信に失敗しました。もう一度お試しください。';

  @override
  String get signUpFailed => 'サインアップに失敗しました';

  @override
  String get invalidEmailOrPassword => 'メールアドレスまたはパスワードが無効です';

  @override
  String get authenticationFailed => '認証に失敗しました';

  @override
  String get couldNotReconnect => '再接続できませんでした';

  @override
  String get couldntUpdatePhoto => '写真を更新できませんでした';

  @override
  String welcomeToApp(String appName) {
    return ' $appNameへようこそ';
  }

  @override
  String onboardingTvSubtitle(String appName) {
    return '$appName にはソースが組み込まれているので、コンテンツをすぐ楽しめます。設定 → プロバイダーからいつでもリポジトリを追加できます。';
  }

  @override
  String get onboardingBuiltInReady => '組み込みソースですぐ視聴・読書・再生できます';

  @override
  String get onboardingAddMoreAnytime => 'いつでもリポジトリを追加できます';

  @override
  String get onboardingManageProviders => '設定 → プロバイダーからいつでもソースを管理できます';

  @override
  String get providersWaitingInSettings =>
      '今すぐソースを追加するか、まずは周辺情報を確認してみましょう。プロバイダーは設定画面でいつでも利用できます。';

  @override
  String get bufferSizeLow => '低（32MB）—低RAM / TV';

  @override
  String get bufferSizeDefault => 'デフォルト（128MB）';

  @override
  String get bufferSizeHigh => '高 (512 MB) — よりスムーズ';

  @override
  String get bufferLengthLow => '低（15秒）—低RAM / TV';

  @override
  String get bufferLengthDefault => 'デフォルト（60秒）';

  @override
  String get bufferLengthHigh => '高い（120秒）—より滑らか';

  @override
  String get bufferLengthMax => '最大（300秒）—最長';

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
    return '「$query」に一致する拡張子はありません。';
  }

  @override
  String noCloudStreamReposAddedYetTap(String add) {
    return 'CloudStreamリポジトリはまだ追加されていません。\n $add をタップして追加してください。';
  }

  @override
  String noCloudStreamReposAddedYetPress(String add) {
    return 'CloudStreamリポジトリはまだ追加されていません。\n $add を押して追加してください。';
  }

  @override
  String noProvidersMatchQuery(String query) {
    return '「$query」に一致するプロバイダーはありません。';
  }

  @override
  String noInstalledProvidersMatchQuery(String query) {
    return 'インストールされているプロバイダーで「$query」に一致するものはありません。';
  }

  @override
  String noReposAddedYetTap(String add) {
    return 'リポジトリはまだ追加されていません。\n $add をタップして追加してください。';
  }

  @override
  String noReposAddedYetPress(String add) {
    return 'リポジトリはまだ追加されていません。\n $add を押して追加してください。';
  }

  @override
  String get showingEveryInstalledProvider => 'インストールされているすべてのプロバイダーを表示します';

  @override
  String get showingMangaNovelProviders => 'マンガと小説の提供元を表示しています';

  @override
  String get mangaNovelOnly => 'マンガと小説のみ';

  @override
  String get showAllProviders => 'すべて表示する';

  @override
  String get noMangaNovelProvidersInstalled => 'マンガ／小説配信サービスがインストールされていません。';

  @override
  String alreadyInstalledSourcesFromRepoStay(String name) {
    return '既にインストールされている「$name」のソースは、インストールされたままになります。';
  }

  @override
  String get pluginIndexPasteHelp =>
      'プラグインインデックスのURLを貼り付けてください。これは、プラグインエントリ（id、name、site、lang、version、url、iconUrl）のJSON配列です。';

  @override
  String get loadingTrailer => 'トレーラーに積み込み中…';

  @override
  String get trailerUnavailable => '予告編は利用できません';

  @override
  String get decoderHardwareRecommended => 'ハードウェア+（推奨）';

  @override
  String get decoderHardwareFaster => 'ハードウェア（より高速）';

  @override
  String get decoderSoftwareCompatible => 'ソフトウェア（最も互換性が高いもの）';

  @override
  String get decoderAuto => 'オート';

  @override
  String get rendererAutoRecommended => '自動（推奨）';

  @override
  String get rendererGpuStandard => 'GPU - 標準レンダラー';

  @override
  String get rendererGpuNextExperimental => 'GPU Next — Vulkan、実験的機能';

  @override
  String get rendererMediacodecEmbed => 'MediaCodec Embed — 黒い動画を修正';

  @override
  String get shaderStyleSharpenClean => 'シャープ化 - 1080pソースを鮮明化';

  @override
  String get shaderStyleDeblurSoft => 'ぼやけ除去 — ぼやけた/ソフトなソース';

  @override
  String get shaderStyleDenoiseGrainy => 'ノイズ除去 - 粒状/圧縮ノイズ';

  @override
  String get shaderTierMidLight => 'ミドルレンジGPU - 軽量でスムーズ';

  @override
  String get shaderTierHighHeavy => 'ハイエンドGPU - より重く、よりシャープ';

  @override
  String get closeConfirmDoubleBackLabel => '戻る — 戻るボタンを2回押して終了します';

  @override
  String get closeConfirmAskLabel => '最終確認 - 出発前に必ず確認してください';

  @override
  String get closeConfirmExitImmediatelyLabel => 'すぐに閉じて、すぐに退出してください。';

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
  String get danmakuComments => '弾幕コメント';

  @override
  String get danmakuCommentsSubtitle =>
      '動画の上を流れるコメント。デフォルトではオフ。キッズプロフィールやシークレットモードでは表示されません。';

  @override
  String get danmakuCommentsUnavailableSubtitle =>
      'キッズプロフィール、シークレットモード、またはプロフィールが読み込まれる前は利用できません。';

  @override
  String get danmakuNoSourceSubtitle => 'コメントソースがまだ利用できないため、弾幕は有効にできません。';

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
  String get bufferSectionPrefetch => '先読みと事前キャッシュ';

  @override
  String get cacheNextEpisodeEarly => 'Cache next episode early';

  @override
  String get cacheNextEpisodeEarlyDescription =>
      'Get the next episode ready near the end of this one so it starts faster. Uses a little data.';

  @override
  String nextUpHeader(int seconds) {
    return '次は · $seconds秒';
  }

  @override
  String nextUpEpisodePrefix(String number) {
    return '第$number話';
  }

  @override
  String get nextEpisodeCountdown => '次のエピソードのカウントダウン';

  @override
  String get showNextEpisodePopup => '次のエピソードポップアップを表示';

  @override
  String get showNextEpisodePopupDescription =>
      'Show a countdown card near the end of an episode, before the next one starts. Needs autoplay next.';

  @override
  String remainingMinutesLeft(int minutes) {
    return '残り$minutes分';
  }

  @override
  String remainingHoursMinutesLeft(int hours, int minutes) {
    return '残り$hours時間$minutes分';
  }

  @override
  String remainingHoursLeft(int hours) {
    return '残り$hours時間';
  }

  @override
  String continueSeasonEpisode(int season, String episode) {
    return 'S$season 第$episode話';
  }

  @override
  String get watchNow => 'Watch Now';

  @override
  String get viewDetails => 'View Details';

  @override
  String get suggestedRepositories => 'おすすめリポジトリ';

  @override
  String get suggestedRepoAlreadyAdded => '追加済み';

  @override
  String get suggestedRepoContainsNsfw => '18+を含みます';

  @override
  String get suggestedRepoNsfwUnmarked => '18+未表示';

  @override
  String get suggestedKindStreaming => 'ストリーミング';

  @override
  String get suggestedKindManga => '漫画';

  @override
  String get suggestedKindNovel => '小説';

  @override
  String get suggestedGroupIndonesia => 'インドネシア語';

  @override
  String get suggestedGroupArabic => 'アラビア語';

  @override
  String get suggestedGroupFrench => 'フランス語';

  @override
  String get suggestedGroupItalian => 'イタリア語';

  @override
  String get suggestedGroupGerman => 'ドイツ語';

  @override
  String get suggestedGroupUkrainian => 'ウクライナ語';

  @override
  String get suggestedGroupTurkish => 'トルコ語';

  @override
  String get suggestedGroupPortuguese => 'ポルトガル語';

  @override
  String get suggestedGroupSpanish => 'スペイン語';

  @override
  String get suggestedGroupHindi => 'ヒンディー語';

  @override
  String get suggestedGroupBengali => 'ベンガル語';

  @override
  String get suggestedGroupNordic => '北欧';

  @override
  String get suggestedGroupGeneral => '一般';

  @override
  String get suggestedGroupSpecial => '特殊';

  @override
  String get suggestedAddons => 'おすすめアドオン';

  @override
  String get suggestedStremioFunctionCatalog => 'カタログ';

  @override
  String get suggestedStremioFunctionStream => 'ストリーム';

  @override
  String get suggestedStremioFunctionSubtitles => '字幕';

  @override
  String get suggestedStremioFunctionMeta => 'メタデータ';

  @override
  String get suggestedStremioConfigurable => '設定可能';

  @override
  String get suggestedStremioFreemium => 'フリーミアム';

  @override
  String get suggestedStremioPrivacyNote =>
      'アドオンはリクエストとIPアドレスを確認できます。信頼できるアドオンのみをインストールしてください。';

  @override
  String get suggestedGroupVietnamese => 'ベトナム語';

  @override
  String get suggestedRepoCheckAvailability => '利用可否を確認';

  @override
  String get suggestedRepoChecking => '確認中…';

  @override
  String get suggestedRepoAvailable => '利用可能';

  @override
  String get suggestedRepoUnavailable => '利用不可';

  @override
  String get suggestedRepoAvailabilityUnknown => '利用可否不明';

  @override
  String get communityExtensionsTitle => 'コミュニティ拡張機能';

  @override
  String get communityExtensionsUnverifiedNotice =>
      '未検証：コミュニティ拡張機能は Hutatsu による確認を受けておらず、自動でインストールされることはありません。選択したものだけを1つずつダウンロードしてインストールしてください。';

  @override
  String get communityExtensionUnverified => '未検証';

  @override
  String get communityExtensionDownloadInstall => 'ダウンロードしてインストール';

  @override
  String communityExtensionConfirmTitle(String name) {
    return '$name をインストールしますか？';
  }

  @override
  String get communityExtensionConfirmBody =>
      'このコミュニティ拡張機能は未検証です。Hutatsu はパッケージのハッシュ、署名の一貫性、基本スキャンのみ確認しています。ソースリポジトリを信頼できる場合のみ続行してください。';

  @override
  String get communityCatalogFailed => 'コミュニティカタログを読み込めませんでした。';

  @override
  String get communityCatalogEmpty => '表示するコミュニティ拡張機能がありません。';

  @override
  String get communityCatalogHidden => 'このプロフィールではコミュニティ拡張機能を利用できません。';

  @override
  String communityQuarantinedCount(int count) {
    return '$count 件が基本スキャン後に隔離';
  }

  @override
  String communityHiddenNsfwCount(int count) {
    return '$count 件が18+フィルターで非表示';
  }

  @override
  String get communityBlockScanPending => '基本スキャン待ち';

  @override
  String get communityBlockSignerChanged => '署名キーが変更されました — インストールをブロックしました';

  @override
  String get communityBlockSignerUnchecked => '署名の一貫性は未確認です';

  @override
  String get communityBlockHashMissing => 'パッケージのハッシュがありません — インストールをブロックしました';

  @override
  String get communityBlockInstallerUnavailable => 'インストーラーはまだ利用できません';

  @override
  String get communityBlockNsfw => '18+フィルターで非表示';

  @override
  String get communityScanPassed => '基本スキャン合格';

  @override
  String get communityHashPresent => 'ハッシュ記載あり';

  @override
  String get communitySignerConsistent => '署名一貫';

  @override
  String get nuvioPlugins => 'Nuvio プラグイン';

  @override
  String get nuvioAddRepository => 'リポジトリを追加';

  @override
  String get nuvioRepositoryUrl => 'リポジトリマニフェストの URL';

  @override
  String get nuvioPrivacyNote =>
      'Nuvio スクレイパーはサードパーティ製コードです。有効にしたときだけ実行され、再生するタイトルを見て、独自のサーバーに接続できます。信頼できるスクレイパーだけを有効にしてください。';

  @override
  String get nuvioScrapersEnabled => 'Nuvio スクレイパーを有効化';

  @override
  String get nuvioNoRepositories => 'リポジトリはまだありません。追加して始めましょう。';

  @override
  String get nuvioRepositoryAdded => 'リポジトリを追加しました';

  @override
  String get nuvioRepositoryRemoved => 'リポジトリを削除しました';

  @override
  String get nuvioRepositoryRefreshed => 'リポジトリを更新しました';

  @override
  String get nuvioDisabledByRepository => 'リポジトリにより無効';

  @override
  String get nuvioLimited => '制限あり';

  @override
  String get nuvioOwnSettingsUnsupported => '独自設定はまだ未対応';

  @override
  String get nuvioRequestFailed => 'Nuvio リクエストに失敗しました';

  @override
  String get nuvioInstallInvalidUrl => '公開 https マニフェスト URL を入力してください。';

  @override
  String get nuvioInstallNoUsableScrapers => 'そのマニフェストには使用できるスクレイパーがありません。';

  @override
  String get nuvioInstallScraperDisabled => 'このスクレイパーはリポジトリによって無効化されています。';

  @override
  String get nuvioInstallNotManifest => 'その URL は Nuvio プラグインマニフェストを返しませんでした。';

  @override
  String get nuvioInstallNotRepositoryManifest =>
      'その URL は Nuvio プラグインリポジトリのマニフェストではありません。';

  @override
  String get nuvioInstallStremioManifest =>
      'その URL は Nuvio プラグインリポジトリのマニフェストではありません。Stremio 形式のアドオンマニフェストは Stremio アドオンに属します。';

  @override
  String get nuvioInstallOnlyPublicHttps => '追加できるのは公開 https URL のみです。';

  @override
  String get nuvioInstallRateLimited => 'ホストがリクエストを制限しています。後でもう一度お試しください。';

  @override
  String get nuvioInstallTimedOut => 'リクエストがタイムアウトしました。';

  @override
  String get nuvioInstallFileTooLarge => 'そのファイルは大きすぎます。';

  @override
  String nuvioInstallHttpStatus(int status) {
    return 'ホストは HTTP $status を返しました。';
  }

  @override
  String get nuvioInstallRequestFailed => 'リクエストに失敗しました。';

  @override
  String get nuvioInstallTooManyRedirects => 'リダイレクトが多すぎます。';

  @override
  String get hayaseInstallNotIndex => 'そのURLはHayase拡張機能インデックスを返しませんでした。';

  @override
  String get hayaseInstallInvalidUrl => '公開httpsのHayaseインデックスURLを入力してください。';

  @override
  String hayaseInstallNoSupportedFiltered(int count) {
    return 'そのインデックスには対応する拡張機能がありません（$count件が除外されました：対応するのはトレント拡張機能のみで、NZB、字幕、WebSeedは対応していません）。';
  }

  @override
  String get hayaseInstallNoSupported => 'そのインデックスには対応する拡張機能がありません。';

  @override
  String get hayaseInstallRefreshKept =>
      'そのインデックスを更新できませんでした。インストール済みのコピーを保持しました。';

  @override
  String get hayaseInstallRepositoryRemoved => 'このリポジトリは削除されました。';

  @override
  String get hayaseInstallExtensionGone => 'この拡張機能はリポジトリにありません。';

  @override
  String get hayaseInstallFlaggedToggleOff =>
      'この拡張機能は18+と表示されており、18+ソースのトグルがオフです。';

  @override
  String get hayaseInstallCodeTooLarge => '拡張機能のコードが大きすぎます。';

  @override
  String get hayaseInstallNoSourceExport => 'この拡張機能はHayaseソースをエクスポートしません。';

  @override
  String get hayaseInstallOnlyPublicHttps => '追加できるのは公開 https URL のみです。';

  @override
  String get hayaseInstallRateLimited => 'ホストがリクエストを制限しています。後でもう一度お試しください。';

  @override
  String get hayaseInstallTimedOut => 'リクエストがタイムアウトしました。';

  @override
  String get hayaseInstallFileTooLarge => 'そのファイルは大きすぎます。';

  @override
  String hayaseInstallHttpStatus(int status) {
    return 'ホストは HTTP $status を返しました。';
  }

  @override
  String get hayaseInstallRequestFailed => 'リクエストに失敗しました。';

  @override
  String get hayaseInstallTooManyRedirects => 'リダイレクトが多すぎます。';

  @override
  String get seanimeInstallInvalidUrl =>
      '公開 https のマーケットプレイスまたはマニフェスト URL を入力してください。';

  @override
  String get seanimeInstallNotMarketplace =>
      'その URL は Seanime マーケットプレイスを返しませんでした。';

  @override
  String seanimeInstallNoSupportedFiltered(int count) {
    return 'そのマーケットプレイスには対応する拡張機能がありません（$count 件除外：オンラインストリームとマンガのプロバイダーのみ対応）。';
  }

  @override
  String get seanimeInstallNoSupported => 'そのマーケットプレイスには対応する拡張機能がありません。';

  @override
  String get seanimeInstallNotManifest =>
      'その URL は Seanime 拡張機能マニフェストを返しませんでした。';

  @override
  String get seanimeInstallManifestRefreshKept =>
      'そのマニフェストを更新できませんでした。インストール済みのコピーを保持しました。';

  @override
  String get seanimeInstallMarketplaceRefreshKept =>
      'そのマーケットプレイスを更新できませんでした。インストール済みのコピーを保持しました。';

  @override
  String get seanimeInstallRepositoryRemoved => 'このリポジトリは削除されました。';

  @override
  String get seanimeInstallExtensionGone => 'この拡張機能はリポジトリにありません。';

  @override
  String seanimeInstallUnsupportedLanguage(String detail) {
    return '対応していない拡張機能の言語です：$detail。';
  }

  @override
  String get seanimeInstallFlaggedToggleOff =>
      'この拡張機能は18+と表示されており、18+ソースのトグルがオフです。';

  @override
  String get seanimeInstallManifestNotJson => '拡張機能マニフェストは有効な JSON ではありません。';

  @override
  String get seanimeInstallCodeTooLarge => '拡張機能のコードが大きすぎます。';

  @override
  String seanimeInstallUnsupportedType(String detail) {
    return '対応していない Seanime 拡張機能タイプです：$detail。オンラインストリームとマンガのプロバイダーのみ対応しています。';
  }

  @override
  String get seanimeInstallUnsupportedTypeUnknown =>
      '対応していない Seanime 拡張機能タイプです。';

  @override
  String get seanimeInstallManifestTypeMismatch =>
      '拡張機能マニフェストのタイプがマーケットプレイスの項目と一致しません。';

  @override
  String get seanimeInstallManifestNoId => '拡張機能マニフェストに id がありません。';

  @override
  String get seanimeInstallManifestIdMismatch =>
      '拡張機能マニフェストの id がマーケットプレイスの項目と一致しません。';

  @override
  String get seanimeInstallManifestNoCode => '拡張機能マニフェストにコードが含まれていません。';

  @override
  String get seanimeInstallCodeUrlNotPublicHttps =>
      '拡張機能コードの URL は公開 https URL ではありません。';

  @override
  String get seanimeInstallOnlyPublicHttps => '追加できるのは公開 https URL のみです。';

  @override
  String get seanimeInstallRateLimited => 'ホストがリクエストを制限しています。後でもう一度お試しください。';

  @override
  String get seanimeInstallTimedOut => 'リクエストがタイムアウトしました。';

  @override
  String get seanimeInstallFileTooLarge => 'そのファイルは大きすぎます。';

  @override
  String seanimeInstallHttpStatus(int status) {
    return 'ホストは HTTP $status を返しました。';
  }

  @override
  String get seanimeInstallRequestFailed => 'リクエストに失敗しました。';

  @override
  String get seanimeInstallTooManyRedirects => 'リダイレクトが多すぎます。';

  @override
  String get shosetsuInstallInvalidUrl =>
      '公開 https の Shosetsu リポジトリ URL を入力してください。';

  @override
  String get shosetsuInstallNoUsable => 'そのリポジトリには使用できる Shosetsu 拡張機能がありません。';

  @override
  String get shosetsuInstallRefreshKept =>
      'そのリポジトリを更新できませんでした。インストール済みのコピーを保持しました。';

  @override
  String get shosetsuInstallRepositoryRemoved => 'このリポジトリは削除されました。';

  @override
  String get shosetsuInstallExtensionGone => 'この拡張機能はリポジトリにありません。';

  @override
  String shosetsuInstallLibraryVersionUnsupported(
    String version,
    String supported,
  ) {
    return 'この拡張機能には Shosetsu ライブラリ $version が必要です。このホストは $supported に対応しています。';
  }

  @override
  String get shosetsuInstallFlaggedToggleOff =>
      'この拡張機能は18+と表示されており、18+ソースのトグルがオフです。';

  @override
  String get shosetsuInstallExtensionHashMismatch =>
      'ダウンロードした拡張機能が宣言されたハッシュと一致しません。';

  @override
  String get shosetsuInstallLibraryHashMismatch =>
      'ダウンロードしたライブラリが宣言されたハッシュと一致しません。';

  @override
  String get shosetsuInstallNoUsableDownloadUrl =>
      'この拡張機能には使用できるダウンロード URL がありません。';

  @override
  String get shosetsuInstallNoHeader => 'この拡張機能には Shosetsu ヘッダーがありません。';

  @override
  String get shosetsuInstallHeaderIncomplete =>
      '拡張機能ヘッダーに id、バージョン、ライブラリバージョンが宣言されていません。';

  @override
  String get shosetsuInstallHeaderIdMismatch => '拡張機能ヘッダーの id がインデックスと一致しません。';

  @override
  String get shosetsuInstallHeaderVersionMismatch =>
      '拡張機能ヘッダーのバージョンがインデックスと一致しません。';

  @override
  String get shosetsuInstallHeaderLibraryVersionMismatch =>
      '拡張機能ヘッダーのライブラリバージョンがインデックスと一致しません。';

  @override
  String shosetsuInstallMissingLibrary(String detail) {
    return 'MissingExtensionLibrary: $detail';
  }

  @override
  String get shosetsuInstallNotIndex =>
      'その URL は Shosetsu リポジトリインデックスを返しませんでした。';

  @override
  String get shosetsuInstallOnlyPublicHttps => '追加できるのは公開 https URL のみです。';

  @override
  String get shosetsuInstallRateLimited => 'ホストがリクエストを制限しています。後でもう一度お試しください。';

  @override
  String get shosetsuInstallTimedOut => 'リクエストがタイムアウトしました。';

  @override
  String get shosetsuInstallFileTooLarge => 'そのファイルは大きすぎます。';

  @override
  String shosetsuInstallHttpStatus(int status) {
    return 'ホストは HTTP $status を返しました。';
  }

  @override
  String get shosetsuInstallRequestFailed => 'リクエストに失敗しました。';

  @override
  String get shosetsuInstallTooManyRedirects => 'リダイレクトが多すぎます。';

  @override
  String nuvioScrapersCount(int count) {
    return 'スクレイパー $count 件';
  }

  @override
  String get stremioDirectoryTitle => 'アドオンディレクトリ';

  @override
  String get stremioDirectoryBrowse => 'アドオンディレクトリを見る';

  @override
  String get stremioDirectoryNote =>
      'ドキュメント化されたアドオンの検索可能なリストです。アドオンまたはその確認ボタンをタップするまで、何もインストールも取得もされません。疑いと表示されたバッジは名前だけから推測したもので、未確認です。';

  @override
  String get stremioDirectorySearchHint => '名前またはホストを検索';

  @override
  String stremioDirectoryCount(int count) {
    return '$count 件のアドオン';
  }

  @override
  String get stremioDirectoryEmpty => 'アドオンディレクトリは空です。';

  @override
  String get stremioDirectoryNoResults => '検索またはフィルターに一致するアドオンがありません。';

  @override
  String get stremioDirectoryLoadFailed =>
      'アドオンディレクトリを読み込めませんでした。URL によるアドオンの追加は引き続き使えます。';

  @override
  String get stremioDirectoryChipIndonesia => 'インドネシア（名前から）';

  @override
  String get stremioDirectoryChipSubtitles => '字幕（名前から）';

  @override
  String get stremioDirectoryBadgeRecommended => 'おすすめ';

  @override
  String get stremioDirectoryBadgeAdult => '18+';

  @override
  String get stremioDirectoryBadgeAdultSuspected => '18+（疑い）';

  @override
  String get stremioDirectoryBadgeP2p => 'P2P';

  @override
  String get stremioDirectoryBadgeP2pSuspected => 'P2P（疑い）';

  @override
  String get stremioDirectoryBadgeConfig => '設定が必要';

  @override
  String get stremioDirectoryBadgeConfigSuspected => '設定が必要（疑い）';

  @override
  String get stremioDirectoryBadgeOutdated => '古い（名前から）';

  @override
  String get stremioDirectoryCheck => '確認';

  @override
  String get stremioDirectoryPlaceholderTitle => 'プレースホルダー設定';

  @override
  String get stremioDirectoryPlaceholderBody =>
      'このアドオンのドキュメント URL には空のプレースホルダー設定が含まれているため、アドオン自体の設定ページで設定するまで動作しない場合があります。それでもインストールしますか？';

  @override
  String get stremioDirectoryInstallAnyway => 'それでもインストール';

  @override
  String get suggestedKindAnimeManga => 'アニメ＆マンガ';

  @override
  String get seanimeExtensions => 'Seanime 拡張機能';

  @override
  String get seanimeAddMarketplace => 'マーケットプレイスを追加';

  @override
  String get seanimeMarketplaceUrl => 'マーケットプレイスまたはマニフェストのURL';

  @override
  String get seanimePrivacyNote =>
      'Seanime 拡張機能はサードパーティのコードです。対応するのはオンラインストリームとマンガのプロバイダーのみで、トレント・プラグイン・カスタムソースは除外されます。拡張機能は有効にしたときだけ実行され、検索・再生・閲覧するタイトルを見て、自身のサーバーに接続できます。18+ コンテンツは常に表示されるとは限りません。信頼できる拡張機能だけを有効にしてください。';

  @override
  String get seanimeExtensionsEnabled => 'Seanime 拡張機能を有効化';

  @override
  String get seanimeNoRepositories => 'マーケットプレイスはまだありません。追加して始めましょう。';

  @override
  String get seanimeRepositoryAdded => 'マーケットプレイスを追加しました';

  @override
  String get seanimeRepositoryRemoved => 'マーケットプレイスを削除しました';

  @override
  String get seanimeRepositoryRefreshed => 'マーケットプレイスを更新しました';

  @override
  String get seanimeRequestFailed => 'Seanime リクエストに失敗しました';

  @override
  String seanimeExtensionsCount(int count) {
    return '$count 件の拡張機能';
  }

  @override
  String seanimeFilteredCount(int count) {
    return '$count 件は未対応（トレント/プラグイン/カスタムソース）';
  }

  @override
  String seanimeHiddenNsfwCount(int count) {
    return '$count 件を非表示（18+ トグルがオフ）';
  }

  @override
  String get seanimeOnlineStream => 'オンラインストリーム';

  @override
  String get seanimeConfigure => '拡張機能を設定';

  @override
  String get seanimeNeedsConfig => '設定が必要です';

  @override
  String get seanimeUnsupportedLanguage => '未対応の言語';

  @override
  String get shosetsuExtensions => 'Shosetsu拡張機能';

  @override
  String get shosetsuAddRepository => 'リポジトリを追加';

  @override
  String get shosetsuRepositoryUrl => 'リポジトリのベースURL';

  @override
  String get shosetsuPrivacyNote =>
      'Shosetsu拡張機能はサードパーティのLuaコードです。拡張機能はオンにしたときだけ実行され、閲覧・読書する小説を見て、自身のサーバーに接続できます。Shosetsuリポジトリでは18+コンテンツはマークされておらず、整合性ハッシュのない拡張機能もあります。信頼できる拡張機能だけを有効にしてください。';

  @override
  String get shosetsuExtensionsEnabled => 'Shosetsu拡張機能を有効化';

  @override
  String get shosetsuNoRepositories => 'リポジトリはまだありません。追加して始めましょう。';

  @override
  String get shosetsuRepositoryAdded => 'リポジトリを追加しました';

  @override
  String get shosetsuRepositoryRemoved => 'リポジトリを削除しました';

  @override
  String get shosetsuRepositoryRefreshed => 'リポジトリを更新しました';

  @override
  String get shosetsuRequestFailed => 'Shosetsuリクエストに失敗しました';

  @override
  String shosetsuExtensionsCount(int count) {
    return '$count 件の拡張機能';
  }

  @override
  String shosetsuHiddenNsfwCount(int count) {
    return '$count 件非表示（18+トグル オフ）';
  }

  @override
  String get shosetsuConfigure => '拡張機能を設定';

  @override
  String get shosetsuNeedsConfig => '設定があります';

  @override
  String shosetsuUnsupportedLibVer(String libVer) {
    return 'Shosetsuライブラリ $libVer が必要です';
  }

  @override
  String get shosetsuStaleIndex => '保存済みインデックスを表示中 — 更新できませんでした';

  @override
  String get dexTrustTitle => '拡張機能を確認';

  @override
  String dexTrustFirstInstall(String name) {
    return '$name はこのデバイスでまだ検証されていません。リポジトリは照合できる署名者やハッシュを宣言していないため、インストール時にフィンガープリントを記録し、今後の変更は確認されます。';
  }

  @override
  String dexTrustSignerChanged(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name は、以前受け入れた署名者とは異なる署名者によって署名されています（バージョン $oldVersion から $newVersion）。発行者の変更を予期していた場合のみ続行してください。';
  }

  @override
  String dexTrustSignerMissing(String name) {
    return '$name の署名者を読み取れないため、受け入れたバージョンとの継続性を証明できません。';
  }

  @override
  String dexTrustUnsignedUpdate(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name には確認できる署名者がなく、このアップデートでファイルが変更されています（バージョン $oldVersion から $newVersion）。受け入れると新しいフィンガープリントが記録されます。';
  }

  @override
  String dexTrustHashChangedUpdate(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name はこのアップデートで変更されています（バージョン $oldVersion から $newVersion）。リポジトリは新しいファイルを証明しないため、受け入れると新しいフィンガープリントが記録されます。';
  }

  @override
  String dexTrustLegacy(String name) {
    return '$name は検証が存在する前にインストールされ、このデバイスでまだ検証されていません。ここで受け入れるまで読み込まれません。';
  }

  @override
  String dexTrustHashMismatch(String name) {
    return 'このデバイス上の $name のファイルは、受け入れたフィンガープリントと一致しなくなりました。変更されたファイルをここで受け入れるまで読み込まれません。';
  }

  @override
  String get dexTrustFullAccess =>
      '拡張機能はアプリ内で完全なアクセス権で実行されます。検証は継続性のみを証明し、拡張機能が良いことを証明しません。';

  @override
  String get dexTrustPermissions => '宣言された権限：';

  @override
  String get dexTrustNoPermissions => 'この拡張機能の宣言された権限を読み取れませんでした。';

  @override
  String dexTrustFileHash(String hash) {
    return 'ファイルのフィンガープリント：$hash';
  }

  @override
  String dexTrustSigner(String hash) {
    return '署名者のフィンガープリント：$hash';
  }

  @override
  String dexTrustRepo(String repo) {
    return 'リポジトリ：$repo';
  }

  @override
  String get dexTrustAccept => '信頼してインストール';

  @override
  String get dexTrustRefusedHash =>
      'ブロックされました：ダウンロードしたファイルがリポジトリの宣言したフィンガープリントと一致しません。';

  @override
  String get dexTrustRefusedSigner =>
      'ブロックされました：この拡張機能はリポジトリが宣言する署名者によって署名されていません。';

  @override
  String get dexTrustRefusedDowngrade =>
      'ブロックされました：拡張機能を古いバージョンにダウングレードすることは許可されていません。';

  @override
  String get dexTrustRefusedUnreadable => 'ブロックされました：拡張機能ファイルを読み取るか検証できませんでした。';

  @override
  String get dexTrustRefusedGeneric =>
      '拡張機能の信頼ゲートによってブロックされました。以前のバージョンが保持されました。';

  @override
  String get dexQuarantineTitle => '検証が必要な拡張機能';

  @override
  String get dexQuarantineBody => 'これらの拡張機能はこのデバイスにありますが、それぞれを検証するまで読み込まれません。';

  @override
  String get dexQuarantineVerify => '検証';

  @override
  String get dexVerifying => '拡張機能を検証中…';

  @override
  String get dexTrustUpdateDeferred => '一部の拡張機能アップデートは、インストール前にソースでの確認が必要です。';

  @override
  String get dexQuarantineReasonLegacy =>
      '検証が存在する前にインストールされました。承認するまで読み込まれません。';

  @override
  String get dexQuarantineReasonHashMismatch =>
      '承認後にファイルが変更されました。変更を承認するまで読み込まれません。';

  @override
  String get dexQuarantineReasonSignerChanged =>
      '承認した署名者とは異なる署名者によって署名されています。承認するまで読み込まれません。';

  @override
  String get dexQuarantineReasonSignerMissing =>
      '署名者を読み取れないため継続性を証明できません。承認するまで読み込まれません。';

  @override
  String get dexQuarantineReasonUnreadable =>
      'このファイルは読み取りも検証もできないため読み込めません。アンインストールしてリポジトリから再インストールしてください。';

  @override
  String get dexQuarantineReasonCorrupt => '検証記録を読み取れませんでした。再度承認するまで読み込まれません。';

  @override
  String get indexCacheStale => '保存済みコピーを表示中 — 更新できませんでした';

  @override
  String get updateCheckUnknown => 'アップデートを確認できませんでした — 保存済み情報を表示中';

  @override
  String get stremioBadgeConfigurationRequired => '設定が必要です';

  @override
  String get kotatsu => 'Kotatsu';

  @override
  String get addKotatsuRepo => 'Kotatsu リポジトリを追加';

  @override
  String get pasteRepoBaseUrlKotatsu =>
      'リポジトリのベースURLを貼り付けてください。アプリが index.min.json を自動で見つけます。index.min.json への直接リンクも使えます。';

  @override
  String get kotatsuUnsupportedRepo =>
      '未対応の Kotatsu リポジトリ形式です。クラシックなプラグイン JAR インデックス（プラグイン項目を含む index.min.json）のみ対応しています。';

  @override
  String get kotatsuRepoLoadFailed => 'このリポジトリを読み込めませんでした。';

  @override
  String get kotatsuInstallFailed => 'このプラグインをインストールできませんでした。前のバージョンが保持されました。';

  @override
  String kotatsuInstalledSources(int n) {
    return 'プラグインをインストールしました：$n 件のソース。「インストール済み」で使いたいものを有効にしてください。';
  }

  @override
  String kotatsuEntrySummary(String version, int manga, int novel) {
    return 'v$version · マンガソース $manga 件 · 小説 $novel 件（スキップ）';
  }

  @override
  String get kotatsuNoRepos =>
      'Kotatsu リポジトリはまだ追加されていません。\n「Kotatsu リポジトリを追加」をタップしてください。';

  @override
  String get kotatsuNoInstalled => 'Kotatsu ソースはインストールされていません。';

  @override
  String get hayaseExtensions => 'Hayase 拡張機能';

  @override
  String get hayaseAddIndex => 'インデックスを追加';

  @override
  String get hayaseIndexUrl => 'Hayase インデックス URL';

  @override
  String get hayasePrivacyNote =>
      'Hayase 拡張機能は、トレントリリースを探すサードパーティ製コードです。サポートされるのはトレント拡張機能のみで、NZB・字幕・WebSeed の項目は除外されます。拡張機能は有効にしたときだけ実行され、検索・再生するタイトルを見て、独自のサーバーに接続できます。トレント再生はピアツーピアであり、まずプライバシー警告への同意が必要です。18+ コンテンツは常に表示されるとは限りません。信頼できる拡張機能だけを有効にしてください。';

  @override
  String get hayaseExtensionsEnabled => 'Hayase 拡張機能を有効化';

  @override
  String get hayaseNoRepositories => 'インデックスはまだありません。追加して開始してください。';

  @override
  String get hayaseRepositoryAdded => 'インデックスを追加しました';

  @override
  String get hayaseRepositoryRemoved => 'インデックスを削除しました';

  @override
  String get hayaseRepositoryRefreshed => 'インデックスを更新しました';

  @override
  String get hayaseRequestFailed => 'Hayase リクエストに失敗しました';

  @override
  String hayaseExtensionsCount(int count) {
    return '$count 件の拡張機能';
  }

  @override
  String hayaseFilteredCount(int count) {
    return '$count 件は未対応（NZB/字幕/WebSeed）';
  }

  @override
  String hayaseHiddenNsfwCount(int count) {
    return '$count 件を非表示（18+ トグルがオフ）';
  }

  @override
  String get hayaseAndroidOnly =>
      'トレントの再生とダウンロードには、このプラットフォームにない Android トレントエンジンが必要です。インデックスと拡張機能はここで管理できますが、Hayase ソースはこのデバイスに表示されず、再生もできません。';

  @override
  String hayaseCredentialOptions(int count) {
    return '$count 件の認証オプションを無視';
  }

  @override
  String get torrentPrivacyTitle => 'ピアツーピアのプライバシー';

  @override
  String get torrentPrivacyBody =>
      'トレントは他の人（ピア）と直接接続します。あなたの IP アドレスはピア、トラッカー、DHT に見えるようになり、トレントの再生・ダウンロード中はデバイスがピースをアップロードします。再生の停止、ダウンロードの一時停止・キャンセル、ピアツーピアのオフ、プロフィールの切り替えで接続は閉じ、その後バックグラウンドでシードは続行されません。アプリを閉じて中断したダウンロードは、ピアツーピアを許可した同じプロフィールでのみ再開し、一時停止したダウンロードが勝手に再開することはありません。お使いのネットワークと現地の法律でトレントの使用が許可されているかどうかは、あなたの責任です。このプロフィールでピアツーピアを許可しますか？';

  @override
  String get torrentPrivacyAllow => 'ピアツーピアを許可';

  @override
  String get torrentPrivacyDecline => '今はしない';

  @override
  String get torrentPrivacyAllowed => 'このプロフィールではピアツーピアが許可されています';

  @override
  String get torrentPrivacyOff => 'このプロフィールではピアツーピアがオフです';

  @override
  String get torrentClearCache => 'トレントキャッシュを消去';

  @override
  String get torrentCacheCleared => 'トレントキャッシュを消去しました';

  @override
  String get suggestedKindMusic => '音楽';

  @override
  String get echoExtensions => 'Echo 拡張機能';

  @override
  String get echoMusicExtensions => '音楽拡張機能';

  @override
  String get echoMusicExtensionsAndroidOnly => '音楽拡張機能（Android のみ）';

  @override
  String get echoAddIndex => 'インデックスを追加';

  @override
  String get echoIndexUrl => 'Echo インデックス URL';

  @override
  String get echoPrivacyNote =>
      'Echo 拡張機能は、アプリへの完全なアクセスを持つサードパーティ製 Android コードです。対応するのは音楽拡張機能のみで、歌詞・トラッカー・ダウンローダー・音楽以外の項目は除外されます。拡張機能は信頼確認の後にオンにしたときだけダウンロードされ、検索・再生する曲を見ます。ログインは行われず、認証情報も渡されないため、アカウントが必要な拡張機能は再生できない場合があります。18+ コンテンツは常には表示されません。信頼できる拡張機能だけを有効にしてください。 歌詞拡張機能も対応しています。「歌詞」をタップすると、再生中の曲が有効化した歌詞拡張機能に送信されます。';

  @override
  String get echoExtensionsEnabled => 'Echo 拡張機能を有効化';

  @override
  String get echoNoRepositories => 'インデックスはまだありません。追加してください。';

  @override
  String get echoRepositoryAdded => 'インデックスを追加しました';

  @override
  String get repositoryAlreadyInProfile => 'このリポジトリはすでにプロフィールにあります。';

  @override
  String get removeRepositoryLastOwner =>
      'このリポジトリを使う最後のプロフィールなので、デバイスから削除され、インストール済み拡張機能も削除されます。';

  @override
  String get removeRepositoryOtherProfilesKeep =>
      '他のプロフィールがまだこのリポジトリを使っているため、リポジトリとインストール済み拡張機能はそのまま残ります。';

  @override
  String get echoRepositoryRemoved => 'インデックスを削除しました';

  @override
  String get echoRepositoryRefreshed => 'インデックスを更新しました';

  @override
  String get echoRequestFailed => 'Echo リクエストに失敗しました';

  @override
  String get stremioRequestFailed => 'Stremio リクエストに失敗しました';

  @override
  String echoExtensionsCount(int count) {
    return '$count 件の拡張機能';
  }

  @override
  String echoFilteredCount(int count) {
    return '$count 件は未対応（トラッカー/その他/音楽以外）';
  }

  @override
  String echoHiddenNsfwCount(int count) {
    return '$count 件を非表示（18+ トグル オフ）';
  }

  @override
  String get echoAndroidOnly =>
      'Echo 拡張機能は Android コードであり、このプラットフォームでは動作しません。インデックスはここで管理できますが、拡張機能はこのデバイスにインストールも再生もできません。';

  @override
  String get echoSearchTracks => '曲を検索';

  @override
  String get echoLyrics => '歌詞';

  @override
  String get echoLyricsLoading => '歌詞を読み込み中…';

  @override
  String get echoLyricsNone => 'この曲の歌詞が見つかりません。';

  @override
  String get echoSearchHint => '曲名またはアーティスト';

  @override
  String get echoNoTracks => '曲はまだありません。有効な拡張機能で検索してください。';

  @override
  String get echoNoActiveExtensions =>
      '有効な Echo 拡張機能がありません。下でインデックスを追加してオンにしてください。';

  @override
  String get echoInstalled => 'インストール済み';

  @override
  String get echoUpdateExtension => '拡張機能を更新';

  @override
  String get echoBrowseCatalog => 'カタログを見る';

  @override
  String get echoCatalogUnavailable => 'このプロフィールではカタログを利用できません。';

  @override
  String get echoCatalogUnsupported => 'この拡張機能には閲覧できるカタログがありません。';

  @override
  String get echoCatalogEmpty => 'まだ何もありません。';

  @override
  String get echoPlayAll => 'すべて再生';

  @override
  String get echoRadio => 'ラジオ';

  @override
  String get echoKindTrack => '曲';

  @override
  String get echoKindAlbum => 'アルバム';

  @override
  String get echoKindArtist => 'アーティスト';

  @override
  String get echoKindPlaylist => 'プレイリスト';

  @override
  String get echoLibrary => '音楽ライブラリ';

  @override
  String get echoFavorites => 'お気に入り';

  @override
  String get echoPlaylists => 'プレイリスト';

  @override
  String get echoHistory => '再生履歴';

  @override
  String get echoNoFavorites => 'お気に入りはまだありません。曲のハートをタップしてください。';

  @override
  String get echoNoPlaylists => 'プレイリストはまだありません。';

  @override
  String get echoNoHistory => 'まだ再生されていません。';

  @override
  String get echoCreatePlaylist => '新規プレイリスト';

  @override
  String get echoPlaylistName => 'プレイリスト名';

  @override
  String get echoAddToPlaylist => 'プレイリストに追加';

  @override
  String get echoPlayNext => '次に再生';

  @override
  String get echoAddToQueue => 'キューに追加';

  @override
  String get echoQueue => 'キュー';

  @override
  String get echoShuffle => 'シャッフル';

  @override
  String get echoRepeatOff => 'リピート オフ';

  @override
  String get echoRepeatAll => 'すべてリピート';

  @override
  String get echoRepeatOne => '1曲リピート';

  @override
  String get echoClearHistory => '履歴を消去';

  @override
  String get echoClearUpcoming => '次の曲を消去';

  @override
  String get echoRemoveFromQueue => 'キューから削除';

  @override
  String get echoDeletePlaylist => 'プレイリストを削除';

  @override
  String get echoRenamePlaylist => 'プレイリスト名を変更';

  @override
  String get echoAddFavorite => 'お気に入りに追加';

  @override
  String get echoRemoveFavorite => 'お気に入りから削除';

  @override
  String get echoLibraryIncognito => 'シークレットモード中：再生履歴は記録されず、ライブラリへの保存は破棄されます。';

  @override
  String get echoLibrarySaveFailed => '音楽ライブラリに保存できませんでした。';

  @override
  String get echoRemoveFromPlaylist => 'プレイリストから削除';

  @override
  String get echoNowPlaying => '再生中';

  @override
  String get echoOpenPlayer => 'プレーヤーを開く';

  @override
  String get echoResolving => 'トラックを読み込み中…';

  @override
  String get echoPlaybackError => 'このトラックを再生できませんでした。';

  @override
  String get echoSeekBack => '10秒戻る';

  @override
  String get echoSeekForward => '10秒進む';

  @override
  String get echoLyricsNotFound => 'このトラックの同期歌詞が見つかりません。';

  @override
  String get echoLyricsRateLimited => '歌詞検索がレート制限されています。後でもう一度お試しください。';

  @override
  String get echoLyricsUnavailable => '歌詞は現在利用できません。';

  @override
  String get echoLyricsKaraoke => 'カラオケ';

  @override
  String get echoVisualizer => 'ビジュアライザー';

  @override
  String get echoSmartQueue => 'スマートキュー';

  @override
  String get echoUpNext => '次の曲';

  @override
  String get echoPreviouslyPlayed => '再生済み';

  @override
  String get echoMoveUp => '上へ移動';

  @override
  String get echoMoveDown => '下へ移動';

  @override
  String get echoCurrentTrack => '現在の曲';

  @override
  String echoQueuePosition(int current, int total) {
    return '$total曲中$current曲目';
  }

  @override
  String get echoPrevious => '前へ';

  @override
  String get echoStop => '停止';

  @override
  String get statistics => '統計';

  @override
  String get statisticsSubtitle => 'ローカルWrapped';

  @override
  String statsSinceRecording(String date) {
    return '記録開始 $date から';
  }

  @override
  String get statsLocalOnly => 'このデバイスにのみ保存されます。送信も同期もされません。';

  @override
  String get statsPeriodMonth => '月';

  @override
  String get statsPeriodYear => '年';

  @override
  String get statsPeriodAll => 'すべて';

  @override
  String get statsRecordedTime => '記録された時間';

  @override
  String get statsEstimatedTime => '推定時間';

  @override
  String get statsUnknownDuration => '完了、時間不明';

  @override
  String statsEpisodesFinished(int count) {
    return '完了したエピソード: $count';
  }

  @override
  String statsChaptersFinished(int count) {
    return '完了したチャプター: $count';
  }

  @override
  String statsPagesRead(int count) {
    return '読んだページ: $count';
  }

  @override
  String statsCurrentStreak(int count) {
    return '現在の連続日数: $count';
  }

  @override
  String statsLongestStreak(int count) {
    return '最長連続日数: $count';
  }

  @override
  String get statsTopGenre => 'トップジャンル';

  @override
  String statsGenreCoverage(int percent) {
    return '記録時間の$percent%でジャンルが判明';
  }

  @override
  String get statsTopFormat => 'トップ形式';

  @override
  String get statsTopTitle => 'トップタイトル';

  @override
  String get statsNoGenreData => 'まだ不明';

  @override
  String get statsEmpty => 'まだ記録がありません。視聴または読書するとここに表示されます。';

  @override
  String get statsEmptyPeriod => 'この期間の記録はありません。';

  @override
  String get statsLegacyTitle => 'このデバイスの履歴';

  @override
  String statsLegacyBody(int watch, int read) {
    return '履歴に視聴$watch作品・読書$read作品があり、記録開始前の作品も含まれます。過去の時間は再構成できないため、上の数字には加えていません。';
  }

  @override
  String get statsDownloadsDeferred =>
      'ダウンロードはまだ含まれていません。プロフィールではなくデバイス全体のものだからです。';

  @override
  String get statsShareWrapped => 'Wrappedを共有';

  @override
  String get statsWrappedTitle => '私のHutatsu Wrapped';

  @override
  String statsInvalidEntries(int count) {
    return '読み取れない記録$count件をスキップしました。';
  }

  @override
  String statsDurationSeconds(int count) {
    return '$count秒';
  }

  @override
  String statsDurationMinutes(int count) {
    return '$count分';
  }

  @override
  String statsDurationHoursMinutes(int hours, int minutes) {
    return '$hours時間$minutes分';
  }

  @override
  String get statsRecordedCaveat =>
      '記録時間はコンテンツの秒数です。2倍速まではそのまま数え、それより速い再生は全タイトル合計で実時間の最大2倍まで、シークは数えません。マンガの時間は1ページ20秒で推定し、合計で2秒に最大1ページまで数えます。';

  @override
  String get statsSharePeriodMonth => '期間: 今月';

  @override
  String get statsSharePeriodYear => '期間: 今年';

  @override
  String get statsSharePeriodAll => '期間: 記録された全期間';

  @override
  String statsCurrentStreakAllTime(int count) {
    return '現在の連続記録、全期間（日）: $count';
  }

  @override
  String statsLongestStreakAllTime(int count) {
    return '最長連続記録、全期間（日）: $count';
  }

  @override
  String get smartDownloads => 'スマートダウンロード';

  @override
  String get smartDownloadsSubtitle =>
      'フォロー中の作品の次のエピソードやチャプターを、このプロフィール専用に自動で用意します。';

  @override
  String smartNextCount(int count) {
    return '次の$count件を用意';
  }

  @override
  String get smartWifiOnly => 'Wi-Fiのみ';

  @override
  String get smartWifiOnlySubtitle =>
      'スマートダウンロードは従量制でないネットワークでのみ開始します。実行中のダウンロードはネットワークが変わっても停止しません。';

  @override
  String get smartStorageCap => 'スマート保存上限';

  @override
  String get smartNoCap => '上限なし';

  @override
  String smartCapGb(int gb) {
    return '$gb GB';
  }

  @override
  String smartPoolUsage(String used, String cap) {
    return 'スマートダウンロード: $cap中$used（手動ダウンロードは含まれません）';
  }

  @override
  String smartPoolUsageNoCap(String used) {
    return 'スマートダウンロード: $used（手動ダウンロードは含まれません）';
  }

  @override
  String get smartDeleteFinished => '視聴後に削除';

  @override
  String get smartDeleteFinishedSubtitle =>
      '視聴・読了後にスマートダウンロードを削除します。ピン留めと手動ダウンロードは自動削除されません。';

  @override
  String get smartWaitingWifi => 'Wi-Fiを待機中';

  @override
  String get smartStorageFull =>
      'スマート保存容量がいっぱいです。手動で削除するか上限を上げてください。手動ダウンロードは引き続き使えます。';

  @override
  String get smartUnknownSize =>
      '一部のスマートダウンロードはサイズ不明（カスタムフォルダ）のため、サイズが分かるまで新規は一時停止します。 サイズ不明のダウンロードを削除すると保留が解除されます。';

  @override
  String get smartBudget => 'ダウンロード容量の上限';

  @override
  String smartBudgetUsage(String used, String budget, String remaining) {
    return '全ダウンロード：$used / $budget（残り $remaining、手動も含む）';
  }

  @override
  String smartBudgetUsageNoLimit(String used) {
    return '全ダウンロード：$used（手動も含む）';
  }

  @override
  String smartBudgetUnknown(int count) {
    return 'サイズ不明 $count 件';
  }

  @override
  String get smartBudgetExceeded =>
      '容量の上限に達しました。スマートダウンロードは保留中です。自分で削除するか上限を上げてください。自動削除はしません。手動ダウンロードは可能です。';

  @override
  String get smartBudgetUnknownSize =>
      'サイズ不明のダウンロードがあるため、サイズが分かるか上限をオフにするまでスマートダウンロードは保留中です。手動ダウンロードは可能です。 サイズ不明のダウンロードを削除すると保留が解除されます。';

  @override
  String get smartCapCorrupt =>
      '保存されたスマート保存上限を読み取れないため、スマートダウンロードは保留中です。− / + ボタンで新しい上限を設定するか、オフにしてください。手動ダウンロードは可能です。';

  @override
  String get smartBudgetCorrupt =>
      '保存されたダウンロード上限を読み取れないため、スマートダウンロードは保留中です。− / + ボタンで新しい上限を設定するか、オフにしてください。手動ダウンロードは可能です。';

  @override
  String get smartLimitsNote =>
      'アプリを開いている間動作します。チャプターはフォアグラウンドで1つずつダウンロードします。TorrentとDASHは手動ダウンロードと同じ制限に従います。';

  @override
  String get smartPin => 'ピン留め（保持）';

  @override
  String get smartUnpin => 'ピン留め解除';

  @override
  String get transferTitle => '別のデバイスへ移動';

  @override
  String get transferSubtitle => '自宅のWi-Fiでライブラリ・履歴・プロフィールを移動';

  @override
  String get transferReceiveHere => 'このデバイスで受信';

  @override
  String get transferSendFromHere => 'このデバイスから送信';

  @override
  String get transferSendToDevice => 'QRコードを表示中のデバイスへ送信';

  @override
  String get transferReceiveFromDevice => 'QRコードを表示中のデバイスから受信';

  @override
  String get transferChooseProfile => '送信するプロフィール';

  @override
  String get transferSourcesNote =>
      '拡張機能とソースは移動しません。新しいデバイスで入れ直してください。ログインとトークンは決して移動しません。';

  @override
  String get transferIncognitoNote => 'シークレットモードがオンです。続けると既存の履歴も送信されます。';

  @override
  String get transferScanQr => 'QRコードをスキャン';

  @override
  String get transferShowQrHint => 'もう一方のデバイスで「別のデバイスへ移動」を開き、このコードをスキャンしてください。';

  @override
  String transferExpiresIn(int seconds) {
    return 'コードは$seconds秒で期限切れになります';
  }

  @override
  String get transferWaiting => 'もう一方のデバイスを待っています…';

  @override
  String get transferSasTitle => 'コードを確認';

  @override
  String transferSasBody(String peer) {
    return '両方のデバイスに同じコードが表示されている必要があります。$peerに接続中。';
  }

  @override
  String get transferSasMatch => 'コードが一致';

  @override
  String get transferSasReject => 'コードが一致しない';

  @override
  String get transferPreviewTitle => '移動前に確認';

  @override
  String transferPreviewNew(int count) {
    return '新しい項目$count件';
  }

  @override
  String transferPreviewUpdated(int count) {
    return '新しい履歴で更新$count件';
  }

  @override
  String transferPreviewExisting(int count) {
    return 'すでにここにある$count件';
  }

  @override
  String transferPreviewConflicts(int count) {
    return '競合$count件はこちらのまま';
  }

  @override
  String transferPreviewRejected(int count) {
    return '拒否された項目$count件';
  }

  @override
  String transferPreviewSettings(int count) {
    return '異なる設定$count件';
  }

  @override
  String get transferApplySettings => '異なる設定も適用する';

  @override
  String get transferTargetProfile => '項目を入れるプロフィール';

  @override
  String transferCreateProfile(String name) {
    return 'プロフィール$nameを作成';
  }

  @override
  String get transferProfileNoPin =>
      '移動したプロフィールはPINなしで届きます。必要ならこのデバイスで再度ロックしてください。';

  @override
  String get transferCommit => '項目をここへ移動';

  @override
  String get transferCancel => 'キャンセル';

  @override
  String transferWorking(int done, int total) {
    return '移動中… $done/$total';
  }

  @override
  String get transferDone => '完了。項目は統合され、ここでは何も削除されませんでした。';

  @override
  String get transferDoneAlready => '以前に移動済みです。二重に適用されていません。';

  @override
  String get transferFailed => '移動に失敗しました。何も変更されていません。';

  @override
  String get transferErrorExpired => 'この移動コードは期限切れか使用済みです。新しいQRコードを作成してください。';

  @override
  String get transferErrorRefused => '移動は拒否されました。何も変更されていません。';

  @override
  String get transferErrorTimeout => '移動がタイムアウトしました。何も変更されていません。';

  @override
  String get transferErrorBadQr => 'そのQRコードは一致しません。新しいQRコードを作成してください。';

  @override
  String get transferErrorUpdate => 'データを移動するには両方のデバイスでHutatsuを更新してください。';

  @override
  String get transferErrorTooLarge => 'このライブラリは大きすぎて一度に移動できません。';

  @override
  String get transferErrorDisconnected => '相手のデバイスが切断されました。何も変更されていません。';

  @override
  String get transferErrorNoNetwork => 'まずこのデバイスをWi-Fiに接続してください。';

  @override
  String get transferNothing => '移動する新しい項目はありません。';

  @override
  String transferDirectionSend(String peer) {
    return '$peerへ送信中';
  }

  @override
  String transferDirectionReceive(String peer) {
    return '$peerから受信中';
  }

  @override
  String get transferCommitting => 'このデバイスに保存しています…この手順はキャンセルできません。';

  @override
  String get transferErrorAdoptFailed =>
      'アイテムは保存されましたが、プロフィールを追加できませんでした。アプリを再起動してプロフィールを確認してください。';

  @override
  String get transferGuestBucketNote =>
      'サインアウト中です。アイテムはこのデバイスのゲストデータに入り、アカウントプロフィールは作成されません。';

  @override
  String transferPreviewAdultRejected(int count) {
    return 'キッズプロフィール向けに成人向けアイテム $count 件を拒否しました';
  }

  @override
  String transferPreviewSenderKids(String value) {
    return '送信プロフィールはキッズ: $value';
  }

  @override
  String transferPreviewTargetKids(String value) {
    return '送信先プロフィールはキッズ: $value';
  }

  @override
  String get transferErrorPreviewStale =>
      '確認中にこのデバイスのデータが変わりました。何も変更されていません。転送をやり直してください。';

  @override
  String get transferPairNote =>
      '一方のデバイスがQRコードを表示し、もう一方がスマホのカメラで読み取ります。TV同士とデスクトップは未対応です。';

  @override
  String get smartCollections => 'スマートコレクション';

  @override
  String get newSmartCollection => '新しいスマートコレクション';

  @override
  String get editSmartCollection => 'スマートコレクションを編集';

  @override
  String get smartCollectionNameHint => '例：未視聴のアクション';

  @override
  String get smartLocalOnlyNote =>
      'スマートコレクションはこのプロフィール用にこのデバイスにのみ保存されます。アカウントには同期されません。';

  @override
  String get smartMatchAll => 'すべてのルールに一致';

  @override
  String get smartMatchAny => 'いずれかのルールに一致';

  @override
  String get smartAddRule => 'ルールを追加';

  @override
  String get smartNoRules => 'ルールがまだありません。ルールのないコレクションは何にも一致しません。ルールを追加してください。';

  @override
  String get smartRuleGenre => 'ジャンル';

  @override
  String get smartRuleWatchStatus => '自分のステータス';

  @override
  String get smartRulePublicationStatus => '公開ステータス';

  @override
  String get smartRuleCatalogueScore => 'カタログスコア (0-100)';

  @override
  String get smartRuleUserScore => '自分のスコア';

  @override
  String get smartRuleYear => '発売年';

  @override
  String get smartRuleSource => 'ソース';

  @override
  String get smartRuleSavedFrom => '保存元';

  @override
  String get smartRuleMediaType => 'タイプ';

  @override
  String get smartRuleUnwatched => 'まだ開始していない';

  @override
  String get smartRuleStaleDays => '日間未使用';

  @override
  String smartStaleSummary(int days) {
    return '少なくとも$days日間未使用';
  }

  @override
  String get smartGenreAnyNote => '選択したジャンルのいずれかを持つタイトルが一致します。';

  @override
  String get smartYearUnknownNote =>
      '発売年が分かっている保存タイトルは判定できます。年が記録されていない古いタイトルは、詳細を再度開くまで不明として数えられます。 以前に保存したタイトルや、ソースに発売年がないタイトルは、年のルールでは判定できません。新しく保存するタイトルには、ソースが示す場合に年が記録されます。';

  @override
  String get smartPreviewTitle => 'プレビュー';

  @override
  String smartPreviewMatched(int count) {
    return '$count件のタイトルが一致';
  }

  @override
  String smartPreviewUnknown(int count) {
    return '$count件のタイトルは判定できませんでした（データ不足）';
  }

  @override
  String smartPreviewGated(int count) {
    return 'このプロフィールにより$count件の成人向けタイトルが非表示';
  }

  @override
  String get smartPreviewEmpty => 'これらのルールに一致するタイトルはまだありません。';

  @override
  String get smartPreviewAllUnknown => '一致するものはなく、一部のタイトルはデータ不足で判定できませんでした。';

  @override
  String get smartDeleteCollection => 'スマートコレクションを削除';

  @override
  String smartDeleteConfirm(String name) {
    return '$nameを削除しますか？タイトルは残り、このルールセットだけが消えます。';
  }

  @override
  String get smartSaveFailed => '保存できませんでした。名前が使用中か、制限に達している可能性があります。';

  @override
  String smartRuleLimit(int count) {
    return 'コレクションごとに最大$countルール。';
  }

  @override
  String get smartMin => '最小';

  @override
  String get smartMax => '最大';

  @override
  String get smartDays => '日';

  @override
  String get smartInvalidRange => '有効な範囲を入力してください（最小が最大を超えない）。';

  @override
  String get smartPickValues => '値を選択';

  @override
  String get smartCustomValueHint => '自分の値を追加';

  @override
  String get smartRemoveRule => 'ルールを削除';

  @override
  String smartMoreTitles(int count) {
    return '他$count件';
  }

  @override
  String get smartPubOngoing => '連載中';

  @override
  String get smartPubCompleted => '完結';

  @override
  String get smartPubHiatus => '休載';

  @override
  String get smartPubCancelled => '打ち切り';

  @override
  String get smartPubUnknown => '不明';

  @override
  String get smartTypeManga => '漫画';

  @override
  String get smartTypeNovel => '小説';

  @override
  String get smartUnreadableNote =>
      'このデバイスのスマートコレクションを読み取れませんでした（より新しいバージョンのものかもしれません）。そのまま保持され、作成と編集は一時停止しています。';

  @override
  String get smartCorruptNote =>
      'このデバイスの一部のスマートコレクションを読み取れず、そのまま保持しています。表示されているものは引き続き使え、作成と編集は一時停止していません。';

  @override
  String smartOrderTruncated(int count) {
    return '一致したタイトル $count 件を記憶する順序に含められませんでした（上限到達または使用できないID）。';
  }

  @override
  String get becauseYou => 'あなたが…';

  @override
  String becauseYouFinished(String title, String genres) {
    return '$titleを完走したから · $genres';
  }

  @override
  String becauseYouWatching(String title, String genres) {
    return '$titleを視聴中だから · $genres';
  }

  @override
  String becauseYouReading(String title, String genres) {
    return '$titleを読書中だから · $genres';
  }

  @override
  String get becauseYouToggleSubtitle => '完走・視聴中・離脱したジャンルから、この端末で計算したおすすめです。';

  @override
  String get liveActivityDownloading => 'ダウンロード中';

  @override
  String get liveActivityNowPlaying => '再生中';

  @override
  String get liveActivityPaused => '一時停止中';

  @override
  String get liveActivityQueued => 'ダウンロード待ち';

  @override
  String liveActivityDownloadsCount(int count) {
    return '$count 件のダウンロード';
  }

  @override
  String get liveActivityShowTitles => 'Live Activity にタイトルを表示';

  @override
  String get liveActivityShowTitlesBody =>
      '安全が確認できたタイトルのみ iOS のロック画面と Dynamic Island に表示します。ダウンロードとセンシティブなタイトルは常に汎用表示です。';

  @override
  String get liveActivityFinalizing => '処理中…';

  @override
  String get liveActivityStale => 'Hutatsuを開いて更新';

  @override
  String get liveActivityReconnect => 'Hutatsuを開いて再接続';

  @override
  String get liveActivityTvRemote => 'TVリモコン';

  @override
  String get siriSpotlightTitle => 'SiriとSpotlight';

  @override
  String get siriSpotlightBody =>
      'Siriとショートカットで視聴の続きやタイトル検索ができ、ライブラリをSpotlightに登録します。成人向けタイトル、キッズ向けに未確認のタイトル、シークレットモードは登録されません。';

  @override
  String get spotlightInLibrary => 'Hutatsuライブラリ内';

  @override
  String get siriNothingToContinue => '続きはまだありません';

  @override
  String get bgTasksTitle => 'バックグラウンド確認とダウンロード';

  @override
  String get bgTasksBody =>
      'iOSがHutatsuを起こして新エピソードを確認し、スマートダウンロードを続行できるようにします。実行するかどうかとタイミングはiOSが決め、保証されません。キッズプロフィールやシークレットモードでは実行されません。';

  @override
  String get bgWifiOnlyTitle => 'バックグラウンドダウンロードはWi-Fiのみ';

  @override
  String get bgWifiOnlyBody =>
      'バックグラウンドのダウンロードはWi-Fi接続時のみ続行し、バッテリー低下時や低電力モードでは一時停止します。';

  @override
  String get widgetShowTitles => 'ウィジェットにタイトルを表示';

  @override
  String get widgetShowTitlesBody =>
      '続きを見るウィジェットにタイトルとカバーを表示します。キッズプロフィールとセンシティブなタイトルは常に汎用表示で、シークレットでは消去されます。';

  @override
  String get widgetAddTitle => '続きのウィジェットを追加';

  @override
  String get widgetAddBody =>
      'ランチャーに続き再生ウィジェットの固定をリクエストします。一部のランチャーは対応しておらず、Kidsプロフィールとシークレットモードでは追加できません。';

  @override
  String get widgetAddUnsupported =>
      'このランチャーではウィジェットを追加できません。ホーム画面を長押しして、ウィジェット一覧から追加してください。';

  @override
  String get widgetStatusChecking => 'インストール済みウィジェットを確認中…';

  @override
  String get widgetStatusUnknown => 'インストール済みウィジェット: 不明';

  @override
  String widgetInstalledCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 件の続きウィジェットがインストール済み',
      one: '$count 件の続きウィジェットがインストール済み',
    );
    return '$_temp0';
  }

  @override
  String get widgetAddRequested =>
      'ランチャーに依頼しました。そこで確認してウィジェットを追加してください。まだインストールされていません。';

  @override
  String get shareExtensionTitle => 'Hutatsuへ共有';

  @override
  String get shareExtensionBody =>
      '共有シートからリンクやテキストをHutatsuに送って検索・保存できます。キッズプロフィールは受け取らず、シークレットでは検索のみで保存はできません。';

  @override
  String get savedLinksTitle => '保存したリンク';

  @override
  String get savedLinksEmpty =>
      '保存したリンクはまだありません。他のアプリからHutatsuへリンクを共有して「保存」を選んでください。';

  @override
  String get savedLinkSaved => 'リンクを保存しました';

  @override
  String get widgetOpenToContinue => 'Hutatsuを開いて続きを見る';

  @override
  String get widgetEpisode => 'エピソード';

  @override
  String widgetEpisodeNumber(String number) {
    return 'エピソード $number';
  }

  @override
  String widgetMinutesLeft(int minutes) {
    return '残り$minutes分';
  }

  @override
  String get widgetUnderMinuteLeft => '残り1分未満';

  @override
  String get analyticsTitle => '利用状況アナリティクス';

  @override
  String get analyticsBody =>
      '画面名と Firebase のアプリ/端末/セッションデータ。端末全体に適用され、ゲスト、Kids、シークレットではオフ';

  @override
  String get analyticsDisclosure =>
      'オンで、Kids ではないプロフィールでログインしている場合、Hutatsu は Google Firebase にアプリ画面名（例: /settings）と Firebase の自動的なアプリ、端末、セッションデータを送信します。詳細ページのファネル段階（表示/再生/ダウンロード/お気に入り、結果、コンテンツカテゴリ、スマホ/TV、ヒーロー/エピソード/詳細ページ）も固定ラベルとしてのみ送信し、同じラベルがクラッシュレポートのパンくずとして表示される場合があります。タイトル、検索、アカウント名や ID、プロフィール ID は送信されません。ゲスト、Kids プロフィール、シークレットは常にオフです。オフにすると今後の収集が止まり、この端末で待機中の Analytics データが消去されます。すでに Google に送信されたデータはアプリから取り戻せません。クラッシュレポートのオプトアウトをオンにすると、これらのファネル段階とパンくずも止まり、このスイッチをオフにするとクラッシュレポート内のファネルのパンくずも止まります。このスイッチは Analytics とパフォーマンス監視を制御し、クラッシュレポートや通知は対象外です。';

  @override
  String get appCheckTitle => 'アプリ整合性チェック（監視モード）';

  @override
  String get appCheckBody =>
      'Firebase App Check が本物の Hutatsu アプリか確認します。監視のみで、機能をブロックすることはありません';

  @override
  String get appCheckDisclosure =>
      'Kids ではないプロフィールでサインインし、シークレットモードがオフのとき、Hutatsu は Google Firebase App Check に、リクエストが改変されていない本物のアプリから来ているかの確認を依頼します（Android では Play Integrity、iOS では App Attest/DeviceCheck）。これは監視モードのみです。何もブロックされず、確認に失敗してもアプリは通常どおり動作します。タイトル、検索、アカウントやプロフィールの ID は送信されません。ゲスト、Kids プロフィール、シークレットモードでは決して開始されません。開始後にそれらへ切り替えた場合、戻るかアプリを再起動するまで新しいトークンを要求しません。Apple TV では利用できず、オフのままです。';

  @override
  String get performanceTitle => 'パフォーマンス監視';

  @override
  String get performanceBody =>
      '起動と画面描画の静的なタイミングトレース。Analytics と同じスイッチで、ゲスト、Kids、シークレットではオフ';

  @override
  String get performanceDisclosure =>
      'Kids ではないプロフィールでログインし、シークレットがオフで、上記の Analytics スイッチがオンのとき、Hutatsu は Google Firebase Performance Monitoring に静的な名前のみのタイミングトレース（アプリ起動と画面描画）と、Firebase の自動的なアプリおよび端末のパフォーマンスデータを送信します。ネットワークリクエストの自動監視は無効で、タイトル、検索、URL、アカウントやプロフィールの ID、カスタム属性は送信されません。ゲスト、Kids プロフィール、シークレット、Analytics スイッチのオフでは常にオフのままです。これらに切り替えると収集が止まり、進行中のトレースは破棄されますが、すでに Google に送信されたデータはアプリから取り戻せません。Apple TV では利用できず、オフのままです。';

  @override
  String get sourceTransparencyTitle => 'ソースと画質';

  @override
  String get sourceTransparencyBody =>
      'このエピソードについて各ソースが報告する内容です。不明は未確認という意味で、無いという意味ではありません。';

  @override
  String get checkSources => 'ソースを確認';

  @override
  String get checkingSources => 'ソースを確認中…';

  @override
  String get sourceAvailable => '利用可能';

  @override
  String get sourceUnavailable => '利用不可';

  @override
  String get sourceHealthUnknown => '未確認';

  @override
  String get sourceResponding => '応答あり';

  @override
  String get sourceRespondingSlowly => '応答が遅い';

  @override
  String get sourceSkipped => '今回はスキップ';

  @override
  String get sourceRateLimited => 'レート制限中 — 後でもう一度お試しください';

  @override
  String get sourceQualityUnknown => '画質不明';

  @override
  String sourceQualityList(String qualities) {
    return '画質: $qualities';
  }

  @override
  String get sourceSubtitlesUnknown => '字幕不明';

  @override
  String get sourceSubtitlesNone => '字幕の報告なし';

  @override
  String sourceSubtitlesList(String languages) {
    return '字幕: $languages';
  }

  @override
  String get lastSuccessfulSource => '最後に成功したソース';

  @override
  String lastSuccessfulSourceValue(String name, String time) {
    return '$name · $time';
  }

  @override
  String lastSuccessfulSourceQuality(String name, String quality, String time) {
    return '$name · $quality · $time';
  }

  @override
  String get sourceTransparencyEmpty => '表示するソースはまだありません';

  @override
  String sourceTransparencyRetryAt(String time) {
    return '$time 以降にもう一度お試しください';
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
    return '確認 $time';
  }

  @override
  String get detailHandoffOffer => 'もう一方のデバイスで見ていた続きから';

  @override
  String get detailHandoffFromTv => 'テレビから';

  @override
  String get detailHandoffFromPhone => 'スマートフォンから';

  @override
  String get detailHandoffOpen => '開く';

  @override
  String get detailHandoffConflict => '両方のデバイスに異なる位置が保存されています。どちらを使いますか？';

  @override
  String get detailHandoffKeepMine => 'このデバイスを使う';

  @override
  String get detailHandoffKeepOther => 'もう一方のデバイスを使う';

  @override
  String get webtoonPageGap => 'ウェブトゥーンのページ間隔';

  @override
  String get findInChapter => '章内を検索';

  @override
  String get findInChapterHint => 'この章を検索…';

  @override
  String get findInChapterNoResults => 'この章に結果はありません';

  @override
  String findInChapterResults(int count) {
    return '$count 件の結果';
  }

  @override
  String get plugins => 'プラグイン';

  @override
  String get pluginsSubtitle => 'このプロフィールのプラグインを管理';

  @override
  String get pluginNotRunningYet =>
      'インストールしたプラグインはまだ実行されません。実行は今後のアップデートで追加されます。インストールは記録と検証のみを行います。';

  @override
  String get pluginInstalledEmpty => 'インストール済みのプラグインはありません。';

  @override
  String get pluginOfficialRepo => 'Hutatsu公式リポジトリ';

  @override
  String get pluginOfficialRepoSubtitle => 'Hutatsuが公開するプラグイン';

  @override
  String get pluginAddFromIndex => 'インデックスから追加';

  @override
  String get pluginSideload => '手動でインストール';

  @override
  String get pluginIndexUrlLabel => 'インデックス URL (https)';

  @override
  String get pluginFetchIndex => 'インデックスを取得';

  @override
  String get pluginChooseFromIndex => 'プラグインを選択';

  @override
  String get pluginManifestPasteLabel => 'プラグインのマニフェストを貼り付け (JSON)';

  @override
  String get pluginExpectedHashLabel => '期待される SHA-256 ハッシュ';

  @override
  String get pluginSideloadWarning =>
      '手動インストールはインデックス外のものです。ソースを信頼でき、ハッシュが発行者のものと一致する場合のみ続行してください。';

  @override
  String get pluginSideloadAck => '手動インストールのリスクを理解しています';

  @override
  String get pluginConsentTitle => 'プラグインの権限';

  @override
  String get pluginConsentBody =>
      'このプラグインは以下の権限を求めています。機密性の高い権限は1つずつ明示的な承認が必要です。';

  @override
  String get pluginSensitive => '機密';

  @override
  String get pluginUpdateConsentAck =>
      'この更新でプラグインと権限が変更され、すべてのプロフィールでオフになることを理解しています。';

  @override
  String get pluginEnableForProfile => 'このプロフィールで有効';

  @override
  String get pluginDisabled => 'オフ';

  @override
  String get pluginUninstallTitle => 'プラグインをアンインストールしますか？';

  @override
  String get pluginUninstallBody => 'プラグイン、検証済みアーティファクト、プロフィールごとのスイッチが削除されます。';

  @override
  String get pluginProvenanceOfficial => '公式インデックス';

  @override
  String get pluginProvenanceCommunity => 'コミュニティインデックス';

  @override
  String get pluginProvenanceSideload => '手動インストール';

  @override
  String get pluginKindExtension => '拡張機能';

  @override
  String get pluginKindPlayer => 'プレーヤー';

  @override
  String get pluginKindReader => 'リーダー';

  @override
  String get pluginKindMetadata => 'メタデータ';

  @override
  String get pluginKindSync => '同期';

  @override
  String get pluginCapCatalogProvide => 'カタログを提供';

  @override
  String get pluginCapSearchProvide => '検索を提供';

  @override
  String get pluginCapMediaResolve => 'メディア URL を解決';

  @override
  String get pluginCapPlaybackProvide => '再生を提供';

  @override
  String get pluginCapSubtitleProvide => '字幕を提供';

  @override
  String get pluginCapChapterProvide => '章を提供';

  @override
  String get pluginCapPageProvide => 'ページを提供';

  @override
  String get pluginCapTtsProvide => 'テキスト読み上げを提供';

  @override
  String get pluginCapDictionaryProvide => '辞書を提供';

  @override
  String get pluginCapReadingModeProvide => '読書モードを提供';

  @override
  String get pluginCapMetadataProvide => 'メタデータを提供';

  @override
  String get pluginCapSyncRead => '同期データを読み取る';

  @override
  String get pluginCapSyncWrite => '同期データを書き込む';

  @override
  String get pluginCapTrackerSyncProvide => 'トラッカーと同期';

  @override
  String get pluginCapBackupProvide => 'バックアップを提供';

  @override
  String get pluginCapNetworkFetch => 'ネットワークからデータを取得';

  @override
  String get pluginCapOwnStorage => '専用ストレージを使用';

  @override
  String get pluginCapDownloadWrite => 'ダウンロードを書き込む';

  @override
  String get pluginCapNotificationShow => '通知を表示';

  @override
  String get pluginKidsBlocked => 'キッズプロフィールではプラグインを利用できません。';

  @override
  String get pluginIncognitoBlocked => 'シークレットモードではプラグインをインストールしたり有効にしたりできません。';

  @override
  String get pluginIdentityBlocked => 'プロフィールがまだ読み込まれていないため、プラグインは利用できません。';

  @override
  String get pluginAdultToggleNeeded =>
      'このプラグインは成人向けです。まずプライバシーで18+スイッチをオンにしてください。';

  @override
  String get pluginHashMismatch =>
      'ダウンロードしたファイルが SHA-256 ハッシュと一致しないため、何もインストールされませんでした。';

  @override
  String get pluginFetchFailed => 'プラグインのソースに接続できませんでした。何も変更されていません。';

  @override
  String get pluginIndexInvalid =>
      'そのインデックスは有効なプラグインインデックスではありません。何もインストールされませんでした。';

  @override
  String get pluginManifestInvalid => 'そのマニフェストは有効ではありません。何もインストールされませんでした。';

  @override
  String get pluginAlreadyInstalled => 'このプラグインはすでにインストールされています。';

  @override
  String get pluginNotInstalled => 'このプラグインはインストールされていません。';

  @override
  String get pluginTooMany => 'インストール済みプラグインが多すぎます。まず1つアンインストールしてください。';

  @override
  String get pluginInstalledBadge => 'インストール済み';

  @override
  String get pluginUpdateBadge => 'アップデートあり';

  @override
  String get pluginDetailManifestHash => 'マニフェスト SHA-256';

  @override
  String get pluginDetailArtifactHash => 'アーティファクト SHA-256';

  @override
  String get pluginDetailEntryHash => 'エントリ SHA-256（固定）';

  @override
  String get pluginDetailIndexSource => 'インデックスソース';

  @override
  String get pluginDetailAuthor => '作者';

  @override
  String get pluginUnknownAuthor => '不明';

  @override
  String get pluginNsfwBadge => '18+';

  @override
  String get pluginStoreCorrupt =>
      '保存されたプラグイン記録の一部が破損しています。インストール、更新、有効化は一時停止中ですが、無効化とアンインストールは引き続き使えます。';

  @override
  String get pluginNoChange => 'このプラグインはすでに最新です。';

  @override
  String get pluginConsentNeeded => '続行するにはすべての機密権限を承認してください。';

  @override
  String get pluginGateRejected => 'このプラグインは安全チェックで拒否されました。何も変更されていません。';

  @override
  String get pluginVersionTooOld => 'このプラグインには新しいバージョンの Hutatsu が必要です。';

  @override
  String get pluginUrlRejected => 'そのアドレスは許可された公開 https アドレスではありません。';

  @override
  String get pluginSideloadHashNeeded => '手動インストールには発行者の正確な SHA-256 ハッシュが必要です。';

  @override
  String get pluginWorking => '処理中…';

  @override
  String get pluginDetailVersion => 'バージョン';

  @override
  String get pluginDetailKind => '種類';

  @override
  String get pluginDetailSource => 'ソース';

  @override
  String get pluginDisableAction => 'オフにする';

  @override
  String get pluginDetailArtifactHost => 'アーティファクトのホスト';

  @override
  String get pluginDetailEntryHost => 'エントリーのホスト';

  @override
  String get pluginDetailHomepage => 'ホームページ';

  @override
  String get pluginDetailArtifactPath => 'アーティファクトのパス';

  @override
  String get pluginDetailEntryPath => 'エントリーのパス';

  @override
  String get trailer => '予告編';

  @override
  String get gallery => 'ギャラリー';

  @override
  String get posterArtwork => 'ポスター';

  @override
  String get backdropArtwork => '背景画像';

  @override
  String get personalNotesTitle => 'あなたのメモと評価';

  @override
  String get personalLocalOnly => 'このデバイスのみ、このプロフィールのみ。同期も送信もされません。';

  @override
  String get personalRating => 'あなたの評価';

  @override
  String get personalNotRated => 'まだ評価していません';

  @override
  String get personalNote => 'メモ';

  @override
  String get personalNoteEmpty => 'まだメモがありません。このタイトルについて覚えておきたいことを追加しましょう。';

  @override
  String get personalTags => 'あなたのタグ';

  @override
  String get personalTagsHint => 'カンマ区切り（例：お気に入り、再視聴）';

  @override
  String get personalEpisodeNotes => 'エピソードメモ';

  @override
  String get personalChapterNotes => 'チャプターメモ';

  @override
  String get personalEdit => 'メモと評価を編集';

  @override
  String get personalDeleteConfirm =>
      'このタイトルの評価、メモ、タグを削除しますか？このデバイスのこのプロフィールからのみ削除されます。';

  @override
  String get statsPersonalTitle => 'あなたの評価とメモ（全期間、このプロフィール）';

  @override
  String statsPersonalRated(int count) {
    return '評価したタイトル：$count';
  }

  @override
  String statsPersonalAverage(String value) {
    return 'あなたの平均評価：$value / 10';
  }

  @override
  String statsPersonalNotes(int count) {
    return '書いたメモ：$count';
  }

  @override
  String get detailWatched => '視聴済み';

  @override
  String get detailNotWatched => '未視聴';

  @override
  String get detailRead => '既読';

  @override
  String get detailNotRead => '未読';

  @override
  String get detailMute => 'ミュート';

  @override
  String get detailUnmute => 'ミュート解除';

  @override
  String get detailPlayTrailer => 'トレーラーを再生';

  @override
  String get detailPauseTrailer => 'トレーラーを一時停止';

  @override
  String get detailTrailerFullscreen => 'トレーラーを全画面で開く';

  @override
  String detailRating(String value) {
    return '評価 $value';
  }

  @override
  String get detailRatingUnknown => '評価不明';

  @override
  String get detailYearUnknown => '年不明';

  @override
  String get detailGenreUnknown => 'ジャンル不明';

  @override
  String detailRatingValue(String value) {
    return '評価 $value';
  }

  @override
  String detailYearValue(String value) {
    return '年 $value';
  }

  @override
  String detailGenresValue(String value) {
    return 'ジャンル $value';
  }

  @override
  String get detailKidsBlockedTitle => 'Kids プロフィールでは利用できません';

  @override
  String get detailKidsBlockedBody => 'この作品は成人向けのため、Kids プロフィールでは表示されません。';

  @override
  String get unwatchedOnly => '未視聴のみ';

  @override
  String get unreadOnly => '未読のみ';

  @override
  String get sortAscending => '昇順に並べ替え';

  @override
  String get sortDescending => '降順に並べ替え';

  @override
  String get previousSeason => '前のシーズン';

  @override
  String get nextSeason => '次のシーズン';

  @override
  String get markAllWatched => 'すべて視聴済みにする';

  @override
  String get markAllRead => 'すべて既読にする';

  @override
  String markAllWatchedQuestion(int count) {
    return '$count話を視聴済みにしますか？';
  }

  @override
  String markAllReadQuestion(int count) {
    return '$count話を既読にしますか？';
  }

  @override
  String bulkMarkSeasonWarning(int season) {
    return 'シーズン$seasonの未視聴で利用可能なエピソードをすべて視聴済みにします。あとからメニューで取り消せますが、同期済みのトラッカー進捗は取り消されません。';
  }

  @override
  String get bulkMarkListWarning =>
      'このリストの未完了で利用可能な項目をすべて完了済みにします。あとからメニューで取り消せますが、同期済みのトラッカー進捗は取り消されません。';

  @override
  String get undoBulkMark => '一括マークを取り消す';

  @override
  String get bulkMarkUndone => '一括マークを取り消しました';

  @override
  String get undoBulkMarkUnavailable => 'そのマークの取り消しはもうできません';

  @override
  String get allEpisodesWatched => 'すべてのエピソードを視聴済み';

  @override
  String get allChaptersRead => 'すべての話を既読';

  @override
  String get remoteConfigTitle => 'リモート設定';

  @override
  String get remoteConfigDisclosure =>
      'Hutatsu は Firebase Remote Config から、個人情報ではない機能フラグやキルスイッチ（例：メンテナンス用スイッチ）をダウンロードできます。アカウント、プロフィール、タイトル、検索のデータは送信されず、個人を対象にしたものもありません。ダウンロードは、シークレットモードがオフでサインイン済みの大人プロフィールでのみ行われます。ゲスト、キッズ、シークレットモードでは決してダウンロードしません。Firebase は、設定を提供するために必要なアプリのインストール情報と基本的なデバイス情報を受け取ります。これをオフにするとこのデバイスでのダウンロードが止まり、安全なローカル既定値が使われます。再びオンにするにはサインイン済みの大人プロフィールが必要です。このスイッチは Remote Config のみを制御し、クラッシュレポートや通知は制御しません。';

  @override
  String get remoteConfigStatusActive => '有効 — このプロフィール用に確認済み';

  @override
  String get remoteConfigStatusClosed => '現在オフ — ローカル既定値を使用中';

  @override
  String get remoteConfigStatusFetching => '更新を確認中…';

  @override
  String get remoteConfigStatusFailed => 'ダウンロードできません — ローカル既定値を使用中';

  @override
  String get remoteConfigStatusUnsupported => 'このデバイスでは利用できません';

  @override
  String get crashReportsTitle => 'クラッシュレポート';

  @override
  String get crashReportsDisclosure =>
      'Hutatsu がクラッシュしたり重大なエラーが発生したりすると、エラーの種類のみ、スタックトレース、アプリのバージョン、端末モデルと OS、現在の画面名やコンテンツモードなどの静的な情報が Google Firebase Crashlytics に送信されます。タイトル、検索、URL、アカウントやプロフィールの ID は送信されません。送信は、シークレットモードがオフでサインイン中の大人プロフィールでのみ行われます。ゲスト、キッズ、シークレットモードでは送信されません。これをオフにすると、この端末でのクラッシュレポートが停止し、未送信のレポートが削除されます。送信済みのレポートは取り消せません。再度オンにするにはサインイン中の大人プロフィールが必要です。このスイッチはクラッシュレポートのみを制御します。';

  @override
  String get crashReportsStatusActive => '有効 — このプロフィールで送信中';

  @override
  String get crashReportsStatusClosed => '現在オフ — 何も送信されません';

  @override
  String get crashReportsStatusFailed => '開始できません — 何も送信されません';

  @override
  String get crashReportsStatusUnsupported => 'このデバイスでは利用できません';

  @override
  String get pushNotificationsTitle => 'プッシュ通知';

  @override
  String get pushNotificationsDisclosure =>
      'HutatsuはFirebase Cloud Messagingを通じてブロードキャスト通知（ニュースと更新）を受け取ることができます。このデバイスは一般的なお知らせトピックを購読します。アカウント、プロフィール、タイトル、検索のデータは送信されず、通知があなた個人に向けられることはありません。Firebaseは通知の配信に必要なアプリのインストール情報と基本的なデバイス情報を受け取ります。購読は、シークレットモードがオフでサインイン済みの成人プロフィールでのみ行われます。ゲスト、キッズ、シークレットモードでは決して購読せず、それらに切り替えるとこのデバイスの購読が解除され、通知トークンが削除されます。これをオフにすると、このデバイスでのブロードキャスト通知が停止します。再度オンにするにはサインイン済みの成人プロフィールが必要です。このスイッチはブロードキャスト通知のみを制御し、エピソードアラート、クラッシュレポート、Remote Configは制御しません。';

  @override
  String get pushNotificationsStatusActive => '有効 — このプロフィールで購読中';

  @override
  String get pushNotificationsStatusClosed => '現在オフ — 購読していません';

  @override
  String get pushNotificationsStatusPermissionDenied =>
      'ブロック中 — システム設定で通知の許可が拒否されています';

  @override
  String get pushNotificationsStatusFailed => '開始できません — 購読していません';

  @override
  String get pushNotificationsStatusUnsupported => 'このデバイスでは利用できません';

  @override
  String get releaseScheduleTitle => '配信スケジュール';

  @override
  String get releaseScheduleUnknown => 'ソースから確認済みの配信スケジュールはまだありません。';

  @override
  String releaseScheduleNext(int episode, String when) {
    return '第$episode話 · $when';
  }

  @override
  String releaseScheduleIn(String countdown) {
    return 'あと$countdown';
  }

  @override
  String get releaseScheduleReleased => '配信済みです。次回のスケジュールはまだ不明です。';

  @override
  String releaseScheduleSource(String source) {
    return '出典: $source';
  }

  @override
  String get releaseScheduleStale => 'このスケジュール情報は古い可能性があります。';

  @override
  String get releaseScheduleFreshnessUnknown => 'このスケジュールの鮮度は不明です。';

  @override
  String get releaseScheduleNotify => '配信時に通知する';

  @override
  String get releaseScheduleNotifyOn => 'このプロフィールで配信通知が有効です。';

  @override
  String get releaseScheduleNotifyOff => '配信通知はオフです。';

  @override
  String get releaseScheduleNotifyUnavailable =>
      '配信通知には、キッズ以外のプロフィールでサインインし、シークレットモードをオフにしてください。';

  @override
  String get releaseScheduleGenericTitle => '登録したエピソードが配信されました';

  @override
  String releaseScheduleBody(int episode) {
    return '第$episode話が配信されました';
  }

  @override
  String becauseYouWatched(String title, String genres) {
    return '$titleを視聴したから · $genres';
  }

  @override
  String becauseYouRead(String title, String genres) {
    return '$titleを読んだから · $genres';
  }

  @override
  String get statsBusiestDay => '最も忙しかった日';

  @override
  String get statsFavoriteWeekday => 'お気に入りの曜日';

  @override
  String get statsAveragePerActiveDay => 'アクティブ日あたりの平均';

  @override
  String statsActiveDays(int count) {
    return 'アクティブ日数: $count';
  }

  @override
  String get statsPrevPeriodTitle => '前の期間の同じ範囲との比較';

  @override
  String statsPrevDeltaPercent(String percent) {
    return '前の期間の同じ範囲と比べて、ここまでの合計クレジット時間（記録+推定）は $percent%';
  }

  @override
  String get statsPrevNoComparison => '比較できる、前の期間の同じ範囲のクレジット時間はまだありません。';

  @override
  String statsPrevRecorded(String duration) {
    return '前の期間の同じ範囲、記録時間: $duration';
  }

  @override
  String statsPrevEstimated(String duration) {
    return '前の期間の同じ範囲、推定時間: $duration';
  }

  @override
  String statsPrevEpisodes(int count) {
    return '前の期間の同じ範囲、完了したエピソード: $count';
  }

  @override
  String statsPrevChapters(int count) {
    return '前の期間の同じ範囲、完了したチャプター: $count';
  }

  @override
  String get statsMonthlyTrend => '直近6か月（今月はここまで）';

  @override
  String statsTrendMonthLabel(String month, String recorded, String estimated) {
    return '$month: 記録 $recorded、推定 $estimated';
  }

  @override
  String get statsTopGenres => 'トップジャンル';

  @override
  String get statsTopTitles => 'トップタイトル';

  @override
  String get statsKidsGateNote =>
      'Kidsプロフィール: 成人向けでないことが確認されたタイトルのみが数えられます。成人向けおよび未確認のタイトルは除外され、デバイスの履歴は非表示になり、共有はオフです。';

  @override
  String statsKidsExcluded(int count) {
    return 'この期間の成人向けまたは未確認の記録 $count 件を除外しました。';
  }

  @override
  String get statsIncognitoNote =>
      'シークレットモードがオンです: これらの数値はシークレットモード前のもので、新しい記録は行われず、共有はオフです。';

  @override
  String get echoSleepEndOfTrack => '曲の終わり';

  @override
  String get echoEq => 'イコライザー';

  @override
  String get echoEqFlat => 'フラット';

  @override
  String get echoEqBass => '低音';

  @override
  String get echoEqVocal => 'ボーカル';

  @override
  String get echoEqBright => 'ブライト';

  @override
  String get echoEqPodcast => 'ポッドキャスト';

  @override
  String get echoEqNight => 'ナイト';

  @override
  String get echoCrossfade => 'クロスフェード';

  @override
  String echoCrossfadeSeconds(int count) {
    return '$count秒';
  }

  @override
  String get echoGapless => 'ギャップレス';

  @override
  String get echoReplayGain => '音量の均一化';

  @override
  String get echoLoudnessIntegrated => '統合ラウドネス';

  @override
  String get echoLoudnessTruePeak => 'トゥルーピーク';

  @override
  String get echoLoudnessRange => 'ラウドネスレンジ';

  @override
  String echoSleepRemaining(String time) {
    return '$time後にスリープ';
  }

  @override
  String get ratingUpper => '評価';

  @override
  String get sortHighestRated => '評価順';

  @override
  String get searchRatingUnknownNote => '評価のない結果もあります';

  @override
  String get profileEditProfile => 'プロフィールを編集';

  @override
  String get profileKidsProfile => 'キッズプロフィール';

  @override
  String get profileAddBio => '自己紹介を追加';

  @override
  String get profileInProgress => '進行中';

  @override
  String get profileRemote => 'リモコン';

  @override
  String get profileRemoteHint => 'このスマートフォンでテレビを操作';

  @override
  String profileSwitchProfile(String name) {
    return 'プロフィールを切り替え: $name';
  }

  @override
  String profileAvatarSemantics(String name) {
    return '$nameのアバター';
  }

  @override
  String get profileMyListHint => '保存したリストを開く';

  @override
  String get profileHistoryHint => '視聴・読書履歴を開く';

  @override
  String get profileChooseAvatar => 'アバターを選択';

  @override
  String get profileChangeAvatar => 'アバターを変更';

  @override
  String get profileRemoveAvatar => 'アバターを削除';

  @override
  String get profileAvatarLabel => 'プロフィールアバター';

  @override
  String get profilePhotoFromGallery => 'ギャラリーから写真';

  @override
  String get profilePhotoFromGallerySubtitle => 'このデバイスの画像を選択';

  @override
  String get profileAnimatedGifFile => 'アニメーションGIFファイル';

  @override
  String get profileAnimatedGifFileSubtitle => 'このデバイスのGIFを選択';

  @override
  String get profileSearchGifs => 'GIFを検索';

  @override
  String get profileSearchGifsSubtitle => 'オンラインでアニメーションアバターを探す';

  @override
  String get profileAddProfile => 'プロフィールを追加';

  @override
  String get profileNewProfile => '新しいプロフィール';

  @override
  String get profileUploading => 'アップロード中…';

  @override
  String get profileBio => '自己紹介';

  @override
  String get profileBioHint => '短い自己紹介を追加';

  @override
  String get profileBioTooLong => '自己紹介が長すぎます';

  @override
  String get profileCover => 'プロフィールカバー';

  @override
  String get profileCoverSubtitle => 'プロフィールの任意の画像';

  @override
  String get profileAddCover => 'カバーを追加';

  @override
  String get profileChangeCover => 'カバーを変更';

  @override
  String get profileRemoveCover => 'カバーを削除';

  @override
  String get profileKidsSubtitle => '成人向け評価のカタログタイトルを非表示';

  @override
  String get profileUsePrimarySources => 'メインのソースを使用';

  @override
  String get profileUsePrimarySourcesOnSubtitle =>
      'メインプロフィールのソースを共有します。追加・削除できるのはメインプロフィールだけです。';

  @override
  String get profileUsePrimarySourcesOffSubtitle =>
      'このプロフィールは独自のソースリストを持ち、最初は空です。';

  @override
  String get profileKidsDisclaimer =>
      'キッズプロフィールは、評価がある場合にのみ成人向け評価のカタログタイトルを非表示にします。これは保護者ロックではありません。';

  @override
  String get profileDeleteProfile => 'プロフィールを削除';

  @override
  String get profileLockRequiredSubtitle => 'このプロフィールを開くにはPINが必要です';

  @override
  String get profileCouldNotUpdateAccountName => 'アカウント名を更新できませんでした';

  @override
  String get profileCouldNotUpdateProfileName => 'プロフィール名を更新できませんでした';

  @override
  String get profileCouldNotRestoreAccountName =>
      'アカウント名を復元できませんでした。接続を確認してください';

  @override
  String get profileSavedOnDeviceSyncRetry => 'このデバイスに保存されました。クラウド同期を再試行します。';

  @override
  String get profileGifTooLarge => 'このGIFは安全に最適化するには大きすぎます。小さいファイルを試してください。';

  @override
  String get profileGifProcessFailed =>
      'このGIFを処理またはアップロードできませんでした。小さいファイルを試すか、接続を確認してください。';

  @override
  String get profileGifReadFailed => 'そのGIFファイルを読み取れませんでした。';

  @override
  String get profilePhotoUploadFailed => '写真をアップロードできませんでした';

  @override
  String get profileCoverSignIn => 'カバーをアップロードするにはサインインしてください';

  @override
  String get profileCoverUploadFailed => 'カバーをアップロードできませんでした。別の画像を試してください。';

  @override
  String get profileActionChangeAvatar => 'プロフィールアバターを変更';

  @override
  String get profileActionUploadAvatar => 'プロフィールアバターをアップロード';

  @override
  String get profileActionUploadCover => 'プロフィールカバーをアップロード';

  @override
  String get downloadStorageBudget => 'ストレージバジェット';

  @override
  String get downloadBudgetNoLimit => '制限なし';

  @override
  String get downloadSkipsWatched => '視聴済み・ダウンロード済みのエピソードはスキップされます';

  @override
  String downloadBudgetTrimmed(int count) {
    return 'バジェットにより$count件を除外';
  }

  @override
  String get downloadBlockedKids => 'このタイトルではキッズプロフィールのバッチダウンロードはオフです';

  @override
  String get downloadBlockedAdult =>
      'このタイトルをバッチダウンロードするには設定で成人向けタイトルをオンにしてください';

  @override
  String downloadNextVolume(int volume, int count) {
    return '第$volume巻 · $count話';
  }

  @override
  String get pluginKindDownload => 'ダウンロード';

  @override
  String get pluginCapDownloadPolicyProvide => 'ダウンロードポリシーを提供';

  @override
  String get pluginExecutorTitle => '拡張機能エグゼキュータ';

  @override
  String get pluginExecutorDeclarativeOnly =>
      '宣言型のみ：検証済みプランをHutatsuが解釈します。サードパーティのコードは実行されません。';

  @override
  String get pluginExecutorStatusIdle => '待機中';

  @override
  String get pluginExecutorStatusRunning => '実行中';

  @override
  String get pluginExecutorStatusSucceeded => '成功';

  @override
  String get pluginExecutorStatusFailed => '失敗';

  @override
  String get pluginExecutorStatusBlocked => 'ブロック';

  @override
  String get pluginExecutorLastOperation => '直近の操作';

  @override
  String get pluginExecutorOperationSearch => '検索';

  @override
  String get pluginExecutorOperationDetail => '詳細';

  @override
  String get pluginExecutorOperationEpisodes => 'エピソード';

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
  String get pluginKindCast => 'キャスト';

  @override
  String get pluginCapCastProvide => 'キャストを提供';

  @override
  String get suggestedRepoRateLimited => 'レート制限中 (429)';

  @override
  String get suggestedRepoBlocked => 'ブロック済み';

  @override
  String get fineSpeed => '細かい速度';

  @override
  String get audioEqualizer => 'イコライザー';

  @override
  String get eqPresetFlat => 'フラット';

  @override
  String get eqPresetBass => '低音';

  @override
  String get eqPresetVoice => '声';

  @override
  String get eqPresetTreble => '高音';

  @override
  String get eqPresetNight => '夜間';

  @override
  String get eqPresetAnime => 'アニメ';

  @override
  String get eqPresetCustom => 'カスタム';

  @override
  String get abRepeat => 'A–Bリピート';

  @override
  String get abRepeatOff => 'このエピソードの選んだ部分を繰り返します。';

  @override
  String get abRepeatStartSet => '開始を設定しました';

  @override
  String get abRepeatSetStart => '開始を設定 (A)';

  @override
  String get abRepeatSetEnd => '終了を設定 (B)';

  @override
  String get abRepeatClear => 'リピートを解除';

  @override
  String abRepeatLoops(int count) {
    return '$count 回';
  }

  @override
  String get managedExtensions => '管理対象の拡張機能';

  @override
  String get managedExtensionsDesc => 'Hutatsu公式拡張機能とコミュニティ拡張機能を1つのカタログに表示します。';

  @override
  String get managedExtensionsOfficial => '公式';

  @override
  String get managedExtensionsCommunity => 'コミュニティ';

  @override
  String get managedExtensionsSearch => '拡張機能を検索';

  @override
  String get managedExtensionsOfficialNote => 'サイト別の公式拡張機能は自動的に管理されます。入力は不要です。';

  @override
  String get managedExtensionsCommunityNote =>
      'コミュニティ拡張機能は自動インストールされません。このアプリからダウンロードしてインストールするものを選んでください。';

  @override
  String get managedExtensionsUnavailable => 'このプロフィールまたはモードでは拡張機能を利用できません。';

  @override
  String get managedExtensionsIndexUnavailable =>
      '管理対象拡張機能のインデックスはまだ利用できません。自動インストールされたものはありません。';

  @override
  String get managedExtensionsNoMatches => '検索またはフィルターに一致する拡張機能はありません。';

  @override
  String get managedExtensionsManagedAutomatically => '自動管理';

  @override
  String get managedExtensionsUnverified => '未確認';

  @override
  String get managedExtensionsAdult => '18+';

  @override
  String get managedExtTitle => '管理された拡張機能';

  @override
  String managedExtHubCount(int count) {
    return '拡張機能ソース $count 件';
  }

  @override
  String get managedExtBlocked => 'このプロフィールでは拡張機能を利用できません。';

  @override
  String get managedExtOffline => 'オフライン：最後に確認したカタログを表示中。新規インストールは一時停止中です。';

  @override
  String get managedExtNotPublished => '管理された拡張機能のインデックスはまだ公開されていません。';

  @override
  String get managedExtEmpty => 'ここにはまだ拡張機能ソースがありません。';

  @override
  String get managedExtOfficial => '公式 · 自動管理';

  @override
  String get managedExtUnverified => 'コミュニティ · 未検証';

  @override
  String get managedExtOfficialFilter => '公式';

  @override
  String get managedExtCommunityFilter => 'コミュニティ';

  @override
  String get managedExtOfficialSection => 'サイト別公式 — 自動管理、入力不要';

  @override
  String get managedExtCommunitySection => 'コミュニティ — 未検証、自分でインストールする場合のみ';

  @override
  String get managedExtAutoManaged => '自動管理されます';

  @override
  String get managedExtNotInstalled => '未インストール';

  @override
  String get managedExtEnabled => '有効';

  @override
  String get managedExtDisabled => '無効';

  @override
  String get managedExtInstalling => 'インストール中…';

  @override
  String get managedExtFailed => 'インストール失敗';

  @override
  String get managedExtHealthUnknown => '状態不明';

  @override
  String get managedExtHealthHealthy => '正常';

  @override
  String get managedExtHealthDegraded => '低下';

  @override
  String get managedExtHealthDown => '停止中';

  @override
  String get managedExtHealthBlocked => 'ブロック済み';

  @override
  String get managedExtSelectInstall => 'OKを押して自分でインストール（未検証）';

  @override
  String get managedExtSelectUpdate => 'OKを押して自分で更新';

  @override
  String get managedExtSelectRetry => 'OKを押して再試行';

  @override
  String get managedExtSelectEnable => 'OKを押して有効化';

  @override
  String get managedExtSelectDisable => 'OKを押して無効化';

  @override
  String get managedExtInconsistent => '不整合なソース — 操作は無効です';

  @override
  String get managedExtDetailTitle => '拡張機能の詳細';

  @override
  String get managedExtDetailSelect => 'OKで詳細と権限を表示';

  @override
  String get managedExtTrust => '信頼レベル';

  @override
  String get managedExtSourceId => 'ソースID';

  @override
  String get managedExtSiteId => 'サイトID';

  @override
  String get managedExtIndexHost => 'インデックスのホスト';

  @override
  String get managedExtIndexUrl => 'インデックスURL';

  @override
  String get managedExtAdultContent => '成人向けコンテンツ (18+)';

  @override
  String get managedExtAutoUpdate => '自動アップデート';

  @override
  String get managedExtManualOnly => '手動インストールのみ';

  @override
  String get managedExtRefreshHours => '更新間隔（時間）';

  @override
  String get managedExtPermissions => '権限';

  @override
  String get managedExtPermissionsUnknown =>
      '権限不明 — この拡張機能がアクセスできる範囲が宣言されていません。判明するまでインストールはブロックされます。';

  @override
  String get managedExtPermissionsNone => '宣言された権限はありません。';

  @override
  String get managedExtPermissionSensitive => '機密';

  @override
  String get managedExtSensitiveWarning =>
      '警告: この拡張機能は以下に示す機密権限を要求します。明示的な承認が必要です。';

  @override
  String get managedExtCommunityWarning =>
      'コミュニティ拡張機能 — 未検証。Hutatsuは審査していません。提供元を信頼できる場合のみインストールしてください。';

  @override
  String get managedExtOfficialNote =>
      'サイト別公式拡張機能 — Hutatsuが検証し自動管理します。入力は不要です。';

  @override
  String get managedExtActionInstall => '自分でインストール（未検証）';

  @override
  String get managedExtActionUpdate => '自分でアップデート';

  @override
  String get managedExtActionRetry => 'インストールを再試行';

  @override
  String get managedExtActionEnable => '有効化';

  @override
  String get managedExtActionDisable => '無効化';

  @override
  String get managedExtPermCatalogProvide => 'カタログを提供';

  @override
  String get managedExtPermSearchProvide => '検索を提供';

  @override
  String get managedExtPermMediaResolve => 'メディアリンクを解決';

  @override
  String get managedExtPermPlaybackProvide => '再生を提供';

  @override
  String get managedExtPermSubtitleProvide => '字幕を提供';

  @override
  String get managedExtPermChapterProvide => 'チャプターを提供';

  @override
  String get managedExtPermPageProvide => 'ページを提供';

  @override
  String get managedExtPermTtsProvide => 'テキスト読み上げ（現在のテキストを読みます）';

  @override
  String get managedExtPermDictionaryProvide => '辞書検索（調べた単語を見ます）';

  @override
  String get managedExtPermReadingModeProvide => '読書モード（読んでいる内容を見ます）';

  @override
  String get managedExtPermMetadataProvide => 'メタデータを提供';

  @override
  String get managedExtPermSyncRead => '同期データを読み取る';

  @override
  String get managedExtPermSyncWrite => '同期データを書き込む';

  @override
  String get managedExtPermTrackerSyncProvide => 'トラッカー同期（視聴/読書ステータス）';

  @override
  String get managedExtPermBackupProvide => 'バックアップアクセス（暗号化データ）';

  @override
  String get managedExtPermNetworkFetch => 'ネットワークアクセス';

  @override
  String get managedExtPermOwnStorage => '専用ストレージ';

  @override
  String get managedExtPermDownloadWrite => 'ダウンロードを書き込む';

  @override
  String get managedExtPermDownloadPolicyProvide =>
      'Download policy (queue and budget, can only tighten)';

  @override
  String get managedExtPermNotificationPolicyProvide =>
      'Notification policy (triggers and quiet hours)';

  @override
  String get managedExtPermNotificationShow => '通知を表示';

  @override
  String get managedExtPermCastProvide => 'デバイスへキャスト（メディアとタイトルを送信）';

  @override
  String get managedExtPermLockPolicyProvide => 'プロフィールロックポリシー（強化のみ）';

  @override
  String get pluginInstallBannerTitle => '管理対象の拡張機能';

  @override
  String get pluginInstallBannerBody =>
      'Hutatsu はハッシュ検証済みの宣言的エントリのみを解釈します。サードパーティのコードは決して実行されません。拡張機能はプロフィールごとに有効化するまでオフのままで、キッズとシークレットプロフィールではインストールできません。';

  @override
  String get detailSubtitleMatrixTitle => '字幕言語';

  @override
  String detailSubtitleMatrixKnown(int known, int total) {
    return '$total話中$known話を確認済み';
  }

  @override
  String get detailSubtitleMatrixNote =>
      '言語は、エピソードのソースが解決されるかダウンロードされた後に表示されます。未確認のエピソードは不明であり、字幕なしではありません。';

  @override
  String get detailSubtitleFavourite => 'お気に入りの字幕言語';

  @override
  String get detailSubtitleNoFavourite => 'お気に入りなし';

  @override
  String detailSubtitleOnlyFavourite(String language) {
    return '$languageがあると分かっているエピソードのみ';
  }

  @override
  String get detailSubtitleOnlyFavouriteGeneric => 'お気に入り言語のエピソードのみ';

  @override
  String get detailSubtitleLanguageUnknown => '不明な言語';

  @override
  String get detailSubtitleNoneKnown => '確認済みソースに字幕トラックがありません';

  @override
  String detailSubtitleNoFavouriteEpisodes(String language) {
    return '$language字幕があると分かっている確認済みエピソードはまだありません';
  }

  @override
  String get managedExtIndexLive => 'カタログはメインインデックスから最新です。';

  @override
  String get managedExtIndexMirror => 'メインインデックスに接続できません — バックアップミラーのカタログを表示中。';

  @override
  String get managedExtIndexCache => 'オフライン — この端末に保存された最後の検証済みカタログを表示中。';

  @override
  String get managedExtIndexBundled => 'オフライン — アプリ同梱のカタログを表示中。';

  @override
  String get managedExtIndexAllFailed => 'どのソースからも拡張機能カタログを読み込めませんでした。';

  @override
  String get managedExtIndexLoading => '拡張機能カタログを読み込み中…';

  @override
  String managedExtIndexAgeHours(int hours) {
    return 'カタログデータは$hours時間前のものです。';
  }

  @override
  String managedExtIndexAgeDays(int days) {
    return 'カタログデータは$days日前のものです。';
  }

  @override
  String get managedExtIndexStale => 'このカタログは古い可能性があります。';

  @override
  String get managedExtRetryIndex => 'カタログの読み込みを再試行';

  @override
  String managedExtRetryInMinutes(int minutes) {
    return '次の再試行は約$minutes分後です。';
  }

  @override
  String managedExtRetryInHours(int hours) {
    return '次の再試行は約$hours時間後です。';
  }

  @override
  String get managedExtRetryAutomatic => 'Hutatsu が自動で再試行します。';

  @override
  String managedExtQuarantinedCount(int count) {
    return '$count件が隔離され、検証まで非表示です。';
  }

  @override
  String get managedExtFailureNetwork => 'インデックスに接続できませんでした。';

  @override
  String get managedExtFailureInvalid => 'インデックスは検証に失敗し、拒否されました。';

  @override
  String get managedExtFailureRollback => '古いインデックスが提示され、拒否されました。';

  @override
  String get managedExtFailureStaleCache => '保存されたカタログが古すぎるか破損していました。';

  @override
  String get managedExtFailureNoSource => '利用できるカタログソースがありません。';

  @override
  String get managedExtPhoneSearchHint => '拡張機能ソースを検索';

  @override
  String get managedExtConfirmInstallTitle => '未検証の拡張機能をインストールしますか？';

  @override
  String get backupIncognitoClosed => 'バックアップを書き出すか復元するにはシークレットモードをオフにしてください。';

  @override
  String get backupProfileStillLoading => 'プロフィールを読み込み中です。少し待ってからもう一度お試しください。';

  @override
  String get backupWrongPasswordOrChanged =>
      'パスワードが間違っているか、バックアップファイルが変更されています。何も復元されていません。';

  @override
  String get backupFingerprintMismatchNothingRestored =>
      'フィンガープリントが一致しませんでした。何も復元されていません。';

  @override
  String get backupContainsCredentialFieldsRefused =>
      'バックアップに認証情報フィールドが含まれているため拒否されました。';

  @override
  String get backupEncryptedCouldNotBeUsed =>
      'その暗号化バックアップは使用できませんでした。何も変更されていません。';

  @override
  String get encryptedBackupSavedTitle => '暗号化バックアップを保存しました';

  @override
  String get encryptedBackupKeepFingerprint =>
      'このSHA-256フィンガープリントをファイルと一緒に保管してください。復元時に正確な入力を求められます。';

  @override
  String backupCredentialFieldsExcluded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count個の認証情報フィールドがバックアップから除外されました。',
      one: '$count個の認証情報フィールドがバックアップから除外されました。',
    );
    return '$_temp0';
  }

  @override
  String get backupCouldNotSaveUnchanged =>
      'バックアップを保存できませんでした。現在のデータは変更されていません。';

  @override
  String get saveLegacyPlaintextTitle => '旧形式の平文バックアップを保存しますか？';

  @override
  String get saveLegacyPlaintextWarning =>
      'このファイルは暗号化されていません。入手した人は誰でもソース、リスト、設定を読むことができます。旧形式が必要な場合を除き、暗号化バックアップを使用してください。';

  @override
  String get savePlaintextLabel => '平文で保存';

  @override
  String get restoreLegacyPlaintextTitle => '旧形式の平文バックアップを復元しますか？';

  @override
  String get restoreLegacyPlaintextWarning =>
      'これは暗号化されていない旧形式のバックアップファイルです。自分で作成し、入手元を信頼できる場合にのみ復元してください。';

  @override
  String get restoreLabel => '復元';

  @override
  String get createBackupSection => 'バックアップを作成';

  @override
  String get saveEncryptedBackupFile => '暗号化バックアップファイルを保存';

  @override
  String get saveEncryptedBackupSubtitle =>
      '復元時に確認するSHA-256フィンガープリント付きのパスワード保護ファイル';

  @override
  String get saveLegacyPlaintextFile => '旧形式の平文ファイルを保存';

  @override
  String get saveLegacyPlaintextSubtitle =>
      '暗号化されていない旧形式 — ファイルを持つ人は誰でも読むことができます';

  @override
  String get restoreBackupSection => 'バックアップを復元';

  @override
  String get passwordsDoNotMatch => 'パスワードが一致しません。';

  @override
  String get encryptedBackupPasswordTitle => '暗号化バックアップのパスワード';

  @override
  String get unlockEncryptedBackupTitle => '暗号化バックアップのロックを解除';

  @override
  String get encryptedBackupPasswordBody =>
      'このパスワードはバックアップファイル全体を暗号化します。Hutatsuは保存せず、復旧もできません。パスワードがなければバックアップは復元できません。';

  @override
  String get unlockEncryptedBackupBody =>
      'この暗号化バックアップを保存したときに使用したパスワードを入力してください。まだ何も復元されません。';

  @override
  String get confirmPasswordLabel => 'パスワードを確認';

  @override
  String get backupPinMismatchError => 'バックアップのフィンガープリントと一致しません。何も復元されていません。';

  @override
  String get backupPinFieldLabel => '適用するにはSHA-256フィンガープリントを入力';

  @override
  String get confirmEncryptedBackupTitle => '暗号化バックアップを確認';

  @override
  String get confirmEncryptedBackupBody =>
      'バックアップは復号されましたが、適用されていません。このSHA-256フィンガープリントをバックアップ作成時に表示されたものと照合し、復元するために正確に入力してください。';

  @override
  String get protectAddonBackupTitle => 'アドオンバックアップを保護';

  @override
  String get unlockAddonBackupTitle => 'アドオンバックアップのロックを解除';

  @override
  String get protectAddonBackupBody =>
      'アドオンURLには非公開のアカウントトークンが含まれる場合があります。別のデバイスで復元するためにこのパスワードを保管してください。';

  @override
  String get unlockAddonBackupBody => 'このバックアップを保存したときに使用したパスワードを入力してください。';

  @override
  String get backupFormatNotHutatsu => 'これはHutatsuのバックアップではありません。';

  @override
  String get backupFormatNewerVersion => 'より新しいバージョンのHutatsuで作成されています。';

  @override
  String get backupFormatAddonUnsupported => 'このビルドではアドオンバックアップを復元できません。';

  @override
  String continueWithProvider(String provider) {
    return '$providerで続行';
  }

  @override
  String get orDivider => 'または';

  @override
  String get providerSignInUnavailable => 'そのサインイン方法は利用できません。メールを使ってください。';

  @override
  String get providerSignInFailed => 'そのサインインを開始できませんでした。再試行するかメールを使ってください。';

  @override
  String get completeVerification => '下の認証を完了してください';

  @override
  String get tooManyAuthAttempts => '試行回数が多すぎます。しばらくしてからもう一度お試しください。';

  @override
  String get signOutOtherDevices => '他のデバイスからサインアウト';

  @override
  String get signOutOtherDevicesConfirm =>
      'テレビを含む他のすべてのデバイスからアカウントがサインアウトされます。このデバイスはサインインしたままです。他のデバイスはセッショントークンの期限が切れるまでアクセスできる場合があります。';

  @override
  String get signOutEverywhere => 'すべてのデバイスからサインアウト';

  @override
  String get signOutEverywhereConfirm =>
      'このデバイスを含むすべてのデバイスからアカウントがサインアウトされます。他のデバイスはセッショントークンの期限が切れるまでアクセスできる場合があります。';

  @override
  String get otherDevicesSignedOut => '他のデバイスからサインアウトしました';

  @override
  String get sessionRevokeFailed =>
      '他のデバイスからサインアウトできませんでした。接続を確認してもう一度お試しください。';

  @override
  String get downloadsHutatsu => 'ダウンロード › Hutatsu';

  @override
  String get openHutatsuOnYourNphoneAndScan => 'スマホで Hutatsu を開き、\\nスキャンしてください';

  @override
  String
  get onTheHutatsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR =>
      'スマホの Hutatsu で「テレビをペアリング」を開き、\\nこのコードを入力するか、QR をスキャンしてください。';

  @override
  String get openHutatsuOnYourTVAndSignInWithYourPhoneToSeeIt =>
      'テレビで Hutatsu を開き、スマホでサインインすると表示されます。';

  @override
  String get reopenHutatsuToSeeRestoredLibrarySources =>
      'Hutatsu を開き直すと、復元したライブラリとソースが表示されます。';

  @override
  String get hutatsuProviders => 'Hutatsu プロバイダー';

  @override
  String get addHutatsuRepo => 'Hutatsu リポジトリを追加';

  @override
  String get savedToDownloadsHutatsu => 'ダウンロードに保存済み › Hutatsu';

  @override
  String get hutatsu => 'Hutatsu';

  @override
  String get danmakuShortLabel => '弾幕';

  @override
  String get mfaTitle => '2要素認証';

  @override
  String get mfaSubtitle => '認証コードでログインを保護';

  @override
  String get mfaStatusOn => 'オン — ログイン時にコードが必要';

  @override
  String get mfaStatusOff => 'オフ';

  @override
  String get mfaStatusUnknown => 'ステータス利用不可';

  @override
  String get mfaEnable => 'オンにする';

  @override
  String get mfaDisable => 'オフにする';

  @override
  String get mfaEnabledMessage => '2要素認証がオンです。他のデバイスはログアウトされました。';

  @override
  String get mfaDisabledMessage => '2要素認証はオフです。';

  @override
  String get mfaScanQr =>
      '認証アプリでこのQRコードをスキャンし、表示される6桁コードを入力してください。シークレットは一度だけ表示されます。';

  @override
  String get mfaManualSecret => 'またはこのシークレットを手動で入力してください：';

  @override
  String get mfaCodeHint => '6桁コード';

  @override
  String get mfaVerify => '確認';

  @override
  String get mfaChallengeTitle => 'コードを入力';

  @override
  String get mfaChallengeBody => '認証アプリの6桁コードを入力してログインを完了してください。';

  @override
  String get mfaChallengeUnsupported =>
      'このアカウントは Hutatsu がここで完了できないログイン確認方法を使用しています。キャンセルしてこのデバイスからログアウトしてください。';

  @override
  String get mfaInvalidCode => 'そのコードは受け付けられませんでした。認証アプリを確認してもう一度お試しください。';

  @override
  String get mfaMalformedCode => '6桁コードを入力してください。';

  @override
  String get mfaCooldown => 'コードの試行回数が多すぎます。後でもう一度お試しください。';

  @override
  String get mfaNotEnabledOnServer =>
      '2要素認証はまだ Hutatsu で有効になっていません。まず Supabase ダッシュボードでオンにする必要があります。';

  @override
  String get mfaGateBlocked => 'このプロフィールでは2要素設定を利用できません。';

  @override
  String get mfaUnavailable => '完了できませんでした。接続を確認してもう一度お試しください。';

  @override
  String get mfaAlreadyEnabled => '2要素認証はすでに有効です。';

  @override
  String get mfaNotEnabledOnAccount => 'このアカウントでは2要素認証がオンになっていません。';

  @override
  String get mfaDisableBody =>
      'パスワードと現在の認証コードを入力してください。プロバイダー経由でのみログインするアカウントにはパスワードがなく、ここではオフにできません。';

  @override
  String get mfaWrongPassword => 'そのパスワードは受け付けられませんでした。';

  @override
  String get mfaEnableWarning => '確認後、他のデバイスはログアウトされ、ログインのたびにコードが必要になります。';

  @override
  String get mfaCancelEnrollment => 'セットアップをキャンセル';

  @override
  String get statsShareBlocked => 'このプロフィールのプライバシーを守るため、現在共有できません。';

  @override
  String get aspectRatio => 'アスペクト比';

  @override
  String get portrait => '縦向き';

  @override
  String get controlSlotTop => '上部バー';

  @override
  String get controlSlotLeft => '左側';

  @override
  String get controlSlotRight => '右側';

  @override
  String get controlSlotHidden => '非表示';

  @override
  String get settingsProfiles => 'プロフィール';

  @override
  String settingsWatchingAs(String name) {
    return '$nameとして視聴中';
  }

  @override
  String get settingsSignInToSync => 'サインインして同期';

  @override
  String get settingsTvRemoteControlSubtitle => 'スマホでこのTVを操作';

  @override
  String get settingsTvRemoteConnectSubtitle => 'TVに接続';

  @override
  String get settingsLinkService => 'サービスを連携';

  @override
  String settingsTrackersConnected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count件のトラッカーが接続済み',
    );
    return '$_temp0';
  }

  @override
  String get settingsSourcePriority => 'ソース優先順位';

  @override
  String get settingsSourcePrioritySubtitle => 'Auto Resolveがソースを試す順序';

  @override
  String get settingsThemeColour => 'テーマとカラー';

  @override
  String get settingsThemeColourSubtitle => 'アクセントカラー、ダークモード、フォント';

  @override
  String get settingsAppFace => 'アイコン、スプラッシュ、バナー';

  @override
  String get settingsAppFaceSubtitle => 'アプリを開く前の見た目';

  @override
  String get settingsPosterCards => 'ポスターカード';

  @override
  String get settingsPosterCardsSubtitle => 'タイトルカードの形とラベル';

  @override
  String get settingsHomeRowsSubtitle => 'ホームに表示される行とその順序';

  @override
  String get settingsSearchStyle => '検索スタイル';

  @override
  String get settingsSearchStyleSubtitle => '検索にクラシックまたは新しいスタイルを選択';

  @override
  String get settingsSearchStyleNew => '新しい';

  @override
  String get settingsSearchLayoutSubtitle => '各ソースの結果の並び方';

  @override
  String get settingsBatchDownloadStyleSubtitle => '複数エピソードをまとめて取得するときのシートの見た目';

  @override
  String get settingsHomeBanner => 'ホームバナー';

  @override
  String get settingsHomeBannerBlurb => 'ホームで注目のタイトルが表示される方法。';

  @override
  String get settingsHutatsuLogs => 'Hutatsuログ';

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
  String get echoLyricsEmpty => '歌詞はまだありません。この曲の .lrc ファイルを取り込んでください。';

  @override
  String get echoLyricsImport => '.lrc を取り込む';

  @override
  String get echoLyricsInvalid => 'そのファイルを歌詞として読めませんでした。';

  @override
  String get echoLyricsPlain => '歌詞（タイミングなし）';

  @override
  String get echoLyricsBlocked => 'この曲の歌詞は利用できません。';

  @override
  String get echoLyricsNotSaved => 'このモードでは保存されません。取り込んだ歌詞はメモリ内のみです。';

  @override
  String get betaSeriesNotConfigured =>
      'BetaSeries is not configured in this build yet';

  @override
  String get spoilerShield => 'ネタバレ防止';

  @override
  String get spoilerShieldSubtitle => '未視聴のあらすじとエピソード画像をぼかします。タップで表示';

  @override
  String get spoilerHiddenTapToReveal => 'ネタバレを非表示中 — タップで表示';

  @override
  String get echoPersonalRadio => 'パーソナルラジオ';

  @override
  String get portableExportFile => 'オープンフォーマットで書き出す (JSON + CSV)';

  @override
  String get portableExportSubtitle => 'どのアプリでも読める表形式のデータ';

  @override
  String get portableExportTitle => 'オープンフォーマットで書き出しますか？';

  @override
  String get portableExportWarning =>
      'これらのファイルは暗号化されていません。入手した人はリスト、履歴、設定を読めます。パスワードとトークンは含まれません。';

  @override
  String portableExportSaved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count個の書き出しファイルを Downloads/Hutatsu に保存しました。',
      one: '$count個の書き出しファイルを Downloads/Hutatsu に保存しました。',
    );
    return '$_temp0';
  }

  @override
  String get humanErrorOffline => '接続がありません。インターネットを確認して、もう一度お試しください。';

  @override
  String get humanErrorTimeout => '時間がかかりすぎました。接続を確認して、もう一度お試しください。';

  @override
  String get humanErrorRateLimited => '現在リクエストが多すぎます。少し待ってから、もう一度お試しください。';

  @override
  String get humanErrorBlocked =>
      'このソースがリクエストをブロックしています。ブラウザで開くか、別のソースをお試しください。';

  @override
  String get humanErrorNotFound => '見つかりませんでした。リンクを確認するか、別のソースをお試しください。';

  @override
  String get humanErrorServer => 'ソースのサーバーで問題が発生しました。少し待ってから、もう一度お試しください。';

  @override
  String get humanErrorInvalid => 'そのデータを読み取れませんでした。リンクを確認するか、別のソースをお試しください。';

  @override
  String get humanErrorStorage => 'このデバイスに保存できませんでした。空き容量を確保して、もう一度お試しください。';

  @override
  String get humanErrorUnknown => '問題が発生しました。もう一度お試しいただくか、別のソースをお試しください。';

  @override
  String get brightnessSwipe => '明るさスワイプ';

  @override
  String get volumeSwipe => '音量スワイプ';

  @override
  String get swapBrightnessVolumeSides => '明るさと音量の側を入れ替え';

  @override
  String get gestureSensitivity => 'ジェスチャーの感度';

  @override
  String get gestureSensitivityLow => '低い';

  @override
  String get gestureSensitivityNormal => '通常';

  @override
  String get gestureSensitivityHigh => '高い';

  @override
  String get modePresetTitle => 'Mode preset';

  @override
  String get detailOfflineTitle => 'オフライン — 保存済みの詳細を表示中';

  @override
  String detailOfflineBody(String saved) {
    return '保存日時 $saved。再接続するまで、エピソード・チャプター・進捗が最新でない場合があります。';
  }

  @override
  String get detailOfflineJustNow => 'たった今';

  @override
  String detailOfflineMinutesAgo(int minutes) {
    return '$minutes 分前';
  }

  @override
  String detailOfflineHoursAgo(int hours) {
    return '$hours 時間前';
  }

  @override
  String detailOfflineDaysAgo(int days) {
    return '$days 日前';
  }

  @override
  String get bulkSelect => '複数選択';

  @override
  String get newSmartList => '新しいスマートリスト';

  @override
  String get smartListName => 'スマートリスト名';

  @override
  String get addToCategory => 'カテゴリに追加';

  @override
  String bulkRemoveConfirm(int count) {
    return '$count 件をリストから削除しますか？';
  }

  @override
  String get deleteSmartListConfirm => 'このスマートリストを削除しますか？タイトルはリストに残ります。';

  @override
  String get music => '音楽';

  @override
  String get musicContinueListening => '続きを聴く';

  @override
  String get musicFavorites => 'お気に入り';

  @override
  String get musicPlaylists => 'あなたのプレイリスト';

  @override
  String get musicCreatePlaylist => 'プレイリストを作成';

  @override
  String get musicPlaylistName => 'プレイリスト名';

  @override
  String get musicAddToPlaylist => 'プレイリストに追加';

  @override
  String get musicNoSource =>
      'まだ有効な音楽ソースがありません。Echoインデックスを追加し、音楽拡張機能をオンにしてこのダッシュボードを埋めてください。';

  @override
  String get musicManageSources => 'ソースを管理';

  @override
  String get musicSearchHint => '曲、アルバム、アーティスト、プレイリスト';

  @override
  String get musicAll => 'すべて';

  @override
  String get musicSongs => '曲';

  @override
  String get musicEmptyFavorites => 'お気に入りはまだありません。曲のハートをタップしてここに保存してください。';

  @override
  String get musicEmptyHistory => 'まだ何も再生されていません。再生した曲がここに表示されます。';

  @override
  String get musicEmptyPlaylists => 'プレイリストはまだありません。作成して検索から曲を追加してください。';

  @override
  String get musicDownloadsNote =>
      'ダウンロードはまだありません。LibriVoxのオーディオブックをメニューからダウンロードすると、章がここに保存されオフラインで聴けます。';

  @override
  String get musicDownloadUnavailable => 'ダウンロード（まだ有効ではありません）';

  @override
  String get musicClearHistory => 'クリア';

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
    return '通知、未読 $count 件';
  }

  @override
  String get markRead => '既読にする';

  @override
  String get inboxDownloadDone => 'ダウンロード完了';

  @override
  String get inboxDownloadFailed => 'ダウンロード失敗';

  @override
  String inboxExtensionsUpdatedBody(int updated, int deferred) {
    return '$updated 件更新 · $deferred 件はソースで確認が必要';
  }

  @override
  String get inboxPrivateHidden => 'このモードでは通知は非表示です。';

  @override
  String get syncCenterTitle => '同期';

  @override
  String get syncCenterTileHint => '同期の状態と競合';

  @override
  String get syncCenterThisDevice => 'このデバイス';

  @override
  String get syncCenterOtherDevices => '他のデバイス';

  @override
  String get syncCenterOtherDevicesBody =>
      '他のデバイスはこのアプリに登録されていないため、ここに一覧表示できません。他のデバイスの変更は下に競合として表示されるか、同期中はプロフィールのリースを保持します。';

  @override
  String get syncCenterLastSyncNever => 'このデバイスではまだ同期していません';

  @override
  String syncCenterLastSync(String time) {
    return '最終同期 $time';
  }

  @override
  String syncCenterPending(int count) {
    return '$count 件が同期待ち';
  }

  @override
  String syncCenterConflicts(int count) {
    return '競合 ($count)';
  }

  @override
  String get syncCenterUpToDate => 'すべて同期済みです';

  @override
  String get syncCenterSyncNow => '今すぐ同期';

  @override
  String get syncCenterSyncing => '同期中…';

  @override
  String get syncCenterPausedKids => 'キッズプロフィールでは同期が一時停止しています。';

  @override
  String get syncCenterPausedIncognito =>
      'シークレットモード中は同期がオフです。シークレットでは何も同期されません。';

  @override
  String get syncCenterPausedGuest => 'ゲスト利用では同期が一時停止しています。同期するにはログインしてください。';

  @override
  String get syncCenterPausedIdentity => 'プロフィールの読み込みが終わるまで同期は一時停止しています。';

  @override
  String get syncCenterPausedSignIn => 'デバイス間で同期するにはログインしてください。';

  @override
  String get syncCenterUnavailable => '現在、同期を利用できません。';

  @override
  String get syncCenterNoConflicts =>
      '競合はありません。このデバイスと競合する他のデバイスの変更は、選択できるようここに表示されます。';

  @override
  String get syncCenterConflictTitle => '競合を解決';

  @override
  String get syncCenterConflictBody =>
      'この項目はこのデバイスと他のデバイスの両方で変更されました。どちらの版も上書きされていません。';

  @override
  String get syncCenterKeepThisDevice => 'このデバイスの版を保持';

  @override
  String get syncCenterKeepOtherDevice => '他のデバイスの版を保持';

  @override
  String get syncCenterConfirmKeepThis => 'このデバイスの版が、同期時に他のデバイスの版を置き換えます。';

  @override
  String get syncCenterConfirmKeepOther => '他のデバイスの版が残り、このデバイスの変更は破棄されます。';

  @override
  String get syncCenterDeleted => '削除済み';

  @override
  String get syncCenterEdited => '編集済み';

  @override
  String syncCenterServerVersion(int version) {
    return 'バージョン $version';
  }

  @override
  String syncCenterDetected(String time) {
    return '検出 $time';
  }

  @override
  String get syncCenterLeaseHeld => 'プロフィールが他のデバイスで使用中です。一部の変更が待機しています。';

  @override
  String get syncCenterErrorGeneric => '前回の同期は完了しませんでした。変更はこのデバイスにキューされたままです。';

  @override
  String get syncCollectionReadingHistory => '読書履歴';

  @override
  String get syncCollectionSeriesGroups => 'シリーズグループ';

  @override
  String get syncCollectionSubscriptions => '購読';

  @override
  String get syncCollectionBackup => 'バックアップ';

  @override
  String get accessibilityTitle => 'アクセシビリティ';

  @override
  String get accessibilitySubtitle => '文字サイズ、コントラスト、動き、字幕';

  @override
  String get accessibilityBlurb =>
      'まずプレビューで各変更を試してください。適用をタップして確認するまで何も変わりません。キャンセルで下書きを破棄します。';

  @override
  String get accessibilityPreview => 'プレビュー';

  @override
  String get accessibilityPreviewSample => '素早い茶色のキツネが怠け者の犬を飛び越える';

  @override
  String get accessibilityFontSize => '文字サイズ';

  @override
  String get accessibilityFontSizeHint => 'システムの文字サイズに加えたアプリの文字サイズ';

  @override
  String get accessibilityHighContrast => '高コントラスト';

  @override
  String get accessibilityHighContrastHint => '補助テキストと区切り線を強くする';

  @override
  String get accessibilityReduceMotion => '動きを減らす';

  @override
  String get accessibilityReduceMotionHint => 'リストアニメーションなどの動きをオフにする';

  @override
  String get accessibilitySubtitleSize => '字幕サイズ';

  @override
  String get accessibilitySubtitleSizeHint =>
      'プレーヤーの字幕文字サイズ。完全なスタイルはプレーヤーにあります';

  @override
  String get accessibilityConfirmTitle => 'これらの変更を適用しますか？';

  @override
  String get accessibilityConfirmBody => 'これらのアクセシビリティ設定はこのデバイスに保存されます。';

  @override
  String get accessibilityConfirmSessionBody =>
      'シークレットモードがオンのため、この設定はこのセッションのみに適用され保存されません。';

  @override
  String get accessibilityBlocked =>
      '読み込まれた大人のプロフィールのみがアクセシビリティ設定を変更できます。キッズプロフィールと未読み込みのプロフィールはブロックされます。';

  @override
  String get accessibilitySessionOnly => 'シークレットモードがオン：変更はこのセッションのみで保存されません。';

  @override
  String get accessibilitySaved => 'アクセシビリティ設定を保存しました';

  @override
  String get accessibilitySessionApplied => 'このセッションのみに適用しました';

  @override
  String get accessibilityUnsaved => '未保存の変更 — 適用まではプレビューのみ';

  @override
  String get dataSaver => 'データセーバー';

  @override
  String get dataSaverSubtitle => 'データ使用量を全体で抑えるスイッチ';

  @override
  String get dataSaverBlurb =>
      'データセーバーがオンの間、以下のすべての画面で通信量を抑えます。保存済みの設定は変更されず、オフにすると元に戻ります。';

  @override
  String get dataSaverEffectQuality => '自動の画質を480pに制限';

  @override
  String get dataSaverEffectPrefetch => '詳細ページで先読みしない';

  @override
  String get dataSaverEffectImages => 'ポスターと背景を一段小さいサイズで読み込む';

  @override
  String get dataSaverEffectDownloads => 'スマートダウンロードとトレントはWi-Fiを待つ';

  @override
  String get dataSaverEffectTrailer => '詳細の予告編を自動再生しない';

  @override
  String get dataSaverManualNote =>
      'プレーヤーで手動で高画質を選ぶことは可能です。データセーバーは自動選択のみを制限します。';

  @override
  String get scheduleExportFailed => 'このデバイスではカレンダーを書き出せませんでした。';

  @override
  String get managedExtensionsChangelog => '変更履歴';

  @override
  String get echoLyricsTranslate => '翻訳';

  @override
  String get echoLyricsOffset => 'オフセット';

  @override
  String get echoLyricsTranslateFailed => 'この歌詞の翻訳は利用できません。';

  @override
  String get audioEq => 'オーディオEQ';

  @override
  String get audioEqPresetFlat => 'フラット';

  @override
  String get audioEqPresetDialog => 'ダイアログ';

  @override
  String get audioEqPresetBass => '低音';

  @override
  String get audioEqPresetDetail => 'ディテール';

  @override
  String get audioEqPresetNight => 'ナイト';

  @override
  String audioEqToast(String preset) {
    return 'オーディオEQ: $preset';
  }

  @override
  String get haptics => '触覚フィードバック';

  @override
  String get hapticIntensityLight => '弱';

  @override
  String get hapticIntensityFull => '強';

  @override
  String get spoilerShieldUnavailableSubtitle => 'プロフィールが読み込まれるまでは利用できません。';

  @override
  String get spoilerShieldReveal => 'タップしてネタバレを表示';

  @override
  String get modeIndicatorOffline => 'オフライン';

  @override
  String get themeAndColour => 'テーマと色';

  @override
  String get backgroundColour => '背景色';

  @override
  String get backgroundColourSubtitle =>
      'すべての画面の背後に表示されます。オンの間、ホームと詳細では適応ティントを使います。文字が読めるよう暗く保たれます';

  @override
  String get adaptiveColour => '適応カラー';

  @override
  String get adaptiveColourSubtitle => 'ポスターの色でホームと詳細の背景を染めます';

  @override
  String get posterAccent => 'ポスターアクセント';

  @override
  String get posterAccentSubtitle =>
      'アクセントカラーがホームと詳細のポスターに追従します。オフでは選択した色のままです。TV、キッズプロフィール、シークレットモードでは使いません。';

  @override
  String get titleArtwork => 'タイトルアート';

  @override
  String get titleArtworkSubtitle => '詳細で通常テキストの代わりに公式タイトルロゴを表示';

  @override
  String get appFont => 'アプリフォント';

  @override
  String get appFontSubtitle => 'アプリ内のすべてがこのフォントで描画されます';

  @override
  String get behaviour => '動作';

  @override
  String get reverseEpisodeListAlwaysOn => 'エピソード一覧を常に逆順にする';

  @override
  String get reverseEpisodeListSubtitle =>
      'すべての詳細画面が新しい順で開きます。一覧ボタンでその表示だけ反転できます';

  @override
  String get hapticFeedback => '触覚フィードバック';

  @override
  String get hapticFeedbackSubtitle =>
      'タップやジェスチャーで小さく振動します。キッズプロフィールやシークレットでは決して振動しません';

  @override
  String get turnOffPureBlackBackgroundFirst => '先に純黒の背景をオフにしてください';

  @override
  String backgroundColourPreview(String hueName) {
    return '$hueName · プレビュー';
  }

  @override
  String get colourOrange => 'オレンジ';

  @override
  String get colourLime => 'ライム';

  @override
  String get colourTeal => '青緑';

  @override
  String get colourCyan => 'シアン';

  @override
  String get colourAzure => '空色';

  @override
  String get colourBlue => '青';

  @override
  String get colourIndigo => '藍';

  @override
  String get colourViolet => '紫';

  @override
  String get colourMagenta => 'マゼンタ';

  @override
  String get colourMuted => 'くすんだ';

  @override
  String get colourSoft => '柔らかい';

  @override
  String get colourRich => '鮮やか';

  @override
  String get colourFull => 'フル';

  @override
  String get colourDim => '暗い';

  @override
  String get colourDeep => '深い';

  @override
  String get colourMax => '最大';

  @override
  String get systemDefaultFontSubtitle => 'スマートフォンのデフォルトフォント';

  @override
  String get fontPreviewSubtitle => 'アニメ、映画、シリーズを視聴';

  @override
  String get downloadsOnFirstUse => '初回使用時にダウンロード';

  @override
  String get fontDownloadFailed => 'フォントをダウンロードできませんでした。オンラインですか？';

  @override
  String get posterCardsTitle => 'ポスターカード';

  @override
  String get posterCardsSubtitle => 'タイトルカードの形状とラベル';

  @override
  String get posterCardShape => '形状';

  @override
  String get posterCardPortrait => '縦向き';

  @override
  String get posterCardLandscape => '横向き';

  @override
  String get posterCardLandscapeNote =>
      '横向きでは利用可能な場合に背景画像を使います。ない場合はポスター全体を切り取らずに表示します。';

  @override
  String get posterCardSizeSection => 'サイズ';

  @override
  String get posterPortraitCardSize => '縦向きカードのサイズ';

  @override
  String get posterLandscapeCardSize => '横向きカードのサイズ';

  @override
  String get posterCardSizeNote => 'カードサイズはアプリ全体のポスター行とグリッドに適用されます。';

  @override
  String get posterCardTitleSection => 'タイトル';

  @override
  String get posterTitlePlacement => 'タイトルの配置';

  @override
  String get posterTitlePlacementAutomatic => '自動';

  @override
  String get posterTitlePlacementInside => '画像内';

  @override
  String get posterTitlePlacementBelow => '画像の下';

  @override
  String get posterCardTitleArtwork => 'タイトルアート';

  @override
  String get posterCardTitleArtworkSubtitle => '利用可能な場合は本物のロゴを使い、なければテキストを表示';

  @override
  String get posterCardLabels => 'ラベル';

  @override
  String get posterSourceReportedSubtitle => 'ソースが報告した場合に表示';

  @override
  String get posterSubDubBadge => '字幕 / 吹替';

  @override
  String get posterScoreBadgeSubtitle => '利用可能な場合のカタログ評価';

  @override
  String get posterGenreBadgeSubtitle => '利用可能な最初のジャンル';

  @override
  String get posterGenreLandscapeOnlySubtitle => '横向きカードでのみ利用可能';

  @override
  String get posterAdultBadge => '18+評価';

  @override
  String get posterAdultBadgeSubtitle => '成人向けと明示されたタイトルのみ';

  @override
  String get posterWatchProgressBadge => '視聴進捗';

  @override
  String get posterWatchProgressBadgeSubtitle => 'トラッカーが視聴数を提供する場合のみ';

  @override
  String get posterCardSizeSmall => '小';

  @override
  String get posterCardSizeLarge => '大';

  @override
  String get modeKids => 'キッズ';

  @override
  String get modeKidsActive => 'キッズモードがオンです';

  @override
  String get modeOffline => 'オフライン';

  @override
  String get modeOfflineActive => 'オフライン、インターネット接続がありません';

  @override
  String get coachMarkGotIt => '了解';

  @override
  String get coachMarksSetting => '機能ヒント';

  @override
  String get coachMarksSettingSubtitle => '機能が初めて表示されたときに一度だけヒントを表示';

  @override
  String get coachMarkSettingsSearchTitle => '設定をすばやく見つける';

  @override
  String get coachMarkSettingsSearchBody =>
      '上の検索ボックスに入力すると、すべてのセクションを開かずに設定へ直接移動できます。';

  @override
  String get coachMarkDownloadsTitle => 'ダウンロードはここにあります';

  @override
  String get coachMarkDownloadsBody =>
      'ダウンロードしたエピソードやチャプターがここに表示され、オフラインで再生できます。タイトルを開くとエピソードを管理できます。';

  @override
  String get globalCatalog => 'グローバルカタログ';

  @override
  String get globalCatalogUnavailable => 'グローバルカタログに接続できませんでした。';

  @override
  String get detailEpisodeSourceMatrixTitle => 'エピソード × ソースの可用性';

  @override
  String get detailEpisodeSourceMatrixNote =>
      'ソースは、エピソードが解決またはダウンロードされた後に表示されます。未確認のエピソードは不明であり、利用不可ではありません。解決済みリストにないソースがそのエピソードを持っていない証拠にはなりません。';

  @override
  String get detailEpisodeSourceAvailable => '利用可能';

  @override
  String get detailEpisodeSourceNotInResolve => '解決済みリストにありません';

  @override
  String get detailEpisodeSourceUnknown => '不明';

  @override
  String get detailEpisodeSourceSubtitle => '字幕';

  @override
  String get detailEpisodeSourceSubtitleUnknown => '不明';

  @override
  String get detailEpisodeSourceSubtitleNone => 'このソースにはありません';

  @override
  String get detailEpisodeSourceAudioUnknown => '不明';

  @override
  String detailEpisodeSourceUnknownEpisodes(int count) {
    return '$count エピソードが未確認です';
  }

  @override
  String detailEpisodeSourceMoreSources(int count) {
    return '他に $count 件の既知のソースは表示されていません';
  }

  @override
  String get localLibraryTitle => 'ローカルライブラリ';

  @override
  String get localLibrarySubtitle => 'この端末のEPUB・CBZ・PDFファイル';

  @override
  String get localLibraryImport => '本をインポート';

  @override
  String get localLibraryEmpty =>
      'ローカルの本はまだありません。EPUB・CBZ・PDFファイルをインポートしてください。';

  @override
  String get localLibraryGateClosed => 'このプロフィールでは現在ローカルライブラリを利用できません。';

  @override
  String localLibraryNoReader(String format) {
    return '$format用のリーダーはまだありません。ファイルはローカルライブラリに残ります。';
  }

  @override
  String get localLibraryDeleteTitle => 'この本を削除しますか？';

  @override
  String get localLibraryDeleteBody => 'インポートしたファイルはこの端末から削除されます。';

  @override
  String get localLibraryDeleteFailed => 'その本を削除できませんでした。';

  @override
  String get localLibraryImportFailed => 'そのファイルをインポートできませんでした。';

  @override
  String get localLibraryImported => '本をインポートしました';

  @override
  String get localLibraryAlreadyPresent => 'その本はすでにローカルライブラリにあります。';

  @override
  String get localLibraryOpenFailed => 'その本を開けませんでした。';

  @override
  String get subtitleStyleLocked =>
      'キッズプロフィール、シークレットモード、またはプロフィール読み込み中は字幕スタイルを変更できません。';

  @override
  String get supportSubtitle =>
      '問題を報告し、送信される内容を正確にプレビューできます。同意なしにこの端末から何も送信されません。';

  @override
  String get supportCategory => 'カテゴリ';

  @override
  String get supportCategoryBug => 'バグ';

  @override
  String get supportCategoryCrash => 'クラッシュ';

  @override
  String get supportCategoryPlayback => '再生';

  @override
  String get supportCategoryReader => 'リーダー';

  @override
  String get supportCategoryOther => 'その他';

  @override
  String get supportNote => '何が起きましたか？';

  @override
  String get supportNoteHint => '問題と、本来期待していた動作を説明してください。';

  @override
  String get supportContextTitle => '送信されるコンテキスト';

  @override
  String get supportIncludeLogs => '診断ログを含める';

  @override
  String get supportIncludeLogsBody =>
      '問題を再現できるよう、アプリ内ログと上記のコンテキストを添付します。秘密情報は送信前にマスクされます。';

  @override
  String get supportSend => 'レポートを送信';

  @override
  String get supportShareText => 'テキストとして共有';

  @override
  String supportCooldown(int seconds) {
    return '$seconds秒待つ';
  }

  @override
  String get crashReportsBody => '匿名のクラッシュレポートを送信';

  @override
  String get statsStreakToggle => '連続記録を表示';

  @override
  String get statsStreakToggleHint =>
      '連続記録を隠しても記録は止まらず、履歴も消えません。再びオンにすると実際の日数が表示されます。';

  @override
  String get becauseYouLessLikeThis => 'こういうのは減らす';

  @override
  String get becauseYouLessLikeThisDone => '了解しました。こういうおすすめを減らします。';

  @override
  String get scheduleViewList => 'リスト';

  @override
  String get scheduleViewCalendar => 'カレンダー';

  @override
  String get scheduleWeekPrevious => '前の週';

  @override
  String get scheduleWeekNext => '次の週';

  @override
  String get scheduleWeekCurrent => '今週';

  @override
  String get scheduleCalendarEmptyDay => 'フォロー中のエピソードなし';

  @override
  String get scheduleCalendarEmptyWeek => '今週はフォロー中のエピソードなし';

  @override
  String get scheduleCalendarHidden => '週間カレンダーはキッズ・シークレットプロフィールでは非表示です。';

  @override
  String get schedulePartialAiring => '一部の放送予定を読み込めませんでした — この一覧は不完全な場合があります。';

  @override
  String get modeIndicatorKids => 'キッズ';

  @override
  String get emailRequired => 'メールアドレスが必要です';

  @override
  String get invalidEmail => '有効なメールアドレスを入力してください';

  @override
  String get passwordRequired => 'パスワードが必要です';

  @override
  String get nameRequired => '名前が必要です';

  @override
  String get passwordWeak => '弱い';

  @override
  String get passwordFair => '普通';

  @override
  String get passwordStrong => '強い';

  @override
  String get passwordVeryStrong => '非常に強い';

  @override
  String get navStyleSection => 'ナビゲーションスタイル';

  @override
  String get navStyleDock => 'ドック';

  @override
  String get navStyleLiquidGlass => 'リキッドグラス';

  @override
  String get navGlassQualitySection => 'ガラスの品質';

  @override
  String get navGlassQualityPremium => 'プレミアム';

  @override
  String get navGlassQualityStandard => '標準';

  @override
  String get navGlassQualityPremiumSubtitle => '最も細かいガラス効果';

  @override
  String get navGlassQualityStandardSubtitle => 'スクロールを滑らかにする軽い効果';

  @override
  String get navGlassBlurBackground => '背景をぼかす';

  @override
  String get navGlassBlurBackgroundSubtitle => 'リキッドナビバーの背後のアートワークを柔らかくします';

  @override
  String get navLiquidBehavior => 'ナビゲーションの動作';

  @override
  String get navKeepExpanded => 'ナビゲーションを展開したままにする';

  @override
  String get navKeepExpandedSubtitle => 'スクロール中もタブとラベルを表示したままにする';

  @override
  String get navNavbarVisibility => 'ナビバーの表示';

  @override
  String get navVisibilityOffDefault => 'オフ（デフォルト）';

  @override
  String get navVisibilityOff => 'オフ';

  @override
  String get navVisibilitySubtitle => 'アイコンを見やすくするためガラス背景全体を暗くします。';

  @override
  String get navChangeContentMode => 'コンテンツモードを変更';

  @override
  String get navGlassTint => 'ガラスの色合い';

  @override
  String get navGlassTintSubtitle => 'タブバーとモードボタンを一緒に調整します。';

  @override
  String get navGlassTintWhite => '白';

  @override
  String get navGlassTintBlack => '黒';

  @override
  String navGlassTintBlackPercent(int percent) {
    return '黒の色合い $percent%';
  }

  @override
  String get downloadQueueTitle => 'ダウンロードキュー';

  @override
  String get downloadQueueDragPriority => 'ドラッグして優先順位を設定';

  @override
  String get downloadQueueWaitingWifi => 'Wi-Fi待ち（従量制接続）';

  @override
  String get downloadQueueQueued => 'キュー待ち';

  @override
  String get downloadQueueFailedNoReason => 'ダウンロードに失敗しました。理由は記録されていません。';

  @override
  String downloadQueueSpaceDownloaded(String size) {
    return 'ダウンロード済み $size';
  }

  @override
  String downloadQueueSpaceNeedsMore(String size) {
    return 'キューにはあと約$size必要です';
  }

  @override
  String downloadQueueUnknownSizeQueued(int count) {
    return '$count件がキュー待ち（サイズ不明）';
  }

  @override
  String downloadQueueUnknownSizeDownloaded(int count) {
    return '$count件がダウンロード済み（サイズ不明）';
  }

  @override
  String get downloadQueueBlockedIdentity =>
      'プロフィールが読み込まれるまでダウンロードキューは利用できません。';

  @override
  String get downloadQueueBlockedIncognito => 'シークレットモード中はダウンロードキューを利用できません。';

  @override
  String get readerBookmarksNotes => 'ブックマークとメモ';

  @override
  String get readerMarksSessionOnly => 'このセッションのみ — 保存されません。';

  @override
  String get readerMarksEmpty => 'この章にはまだマークされたページがありません。';

  @override
  String readerMarkPage(int page) {
    return '$pageページ';
  }

  @override
  String get readerMarkEditNote => 'メモを編集';

  @override
  String get readerMarkRemove => 'マークを削除';

  @override
  String readerMarkNoteOnPage(int page) {
    return '$pageページにメモ';
  }

  @override
  String get readerBookmarkPage => 'ページをブックマーク';

  @override
  String get readerRemovePageBookmark => 'ページブックマークを削除';

  @override
  String readerMarkNoteTitle(int page) {
    return 'メモ · $pageページ';
  }

  @override
  String get readerMarkNoteHint => 'このページのメモを書く';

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
  String get profileTurnOffWhoWatchingTitle => '「誰が見ていますか？」をオフにしますか？';

  @override
  String get profileTurnOffWhoWatchingBody =>
      'アプリは起動時にPINなしで、アクティブなプロフィールを直接開きます。アプリ内でプロフィールを切り替える際のPINは有効なままです。';

  @override
  String get profileDeleteTitle => 'プロフィールを削除しますか？';

  @override
  String profileDeleteBody(String name) {
    return '$nameと、その保存済みリストや進捗をこのアカウントから削除しますか？';
  }

  @override
  String profileRecoveryTitle(String name) {
    return '$nameはこのスマートフォンにのみあります';
  }

  @override
  String get profileRecoveryBody =>
      'このプロフィールはクラウド同期にありません。オフラインで作成されたか、別のデバイスで削除された可能性があります。すべてのデバイスで使いたい場合のみ復元してください。ローカルデータはどちらでも安全です。';

  @override
  String get profileDontAskAgain => '今後表示しない';

  @override
  String get profileRestoreToCloud => 'クラウドに復元';

  @override
  String get profileRestoreFailed => 'プロフィールを復元できませんでした。後でもう一度お試しください。';

  @override
  String get profileWhoWatching => '誰が見ていますか？';

  @override
  String get profilePickUpLeftOff => '続きから再開しましょう。';

  @override
  String profileReadyNextWatch(String name) {
    return '次の視聴の準備はいいですか、$nameさん？';
  }

  @override
  String get profileChooseWhoWatching =>
      '誰が見ているか選んでください。各プロフィールには独自のリストと進捗があります。';

  @override
  String get profileAskWhoOnLaunch => '起動時に誰が見ているか尋ねる';

  @override
  String get profileAskWhoOnLaunchSubtitle =>
      'オフの場合は、PINがあってもアクティブなプロフィールを直接開きます。';

  @override
  String get profileAskOnLaunch => '起動時に尋ねる';

  @override
  String get profileAskOnLaunchSubtitle => 'アプリを開いたときにプロフィール選択画面を表示します。';

  @override
  String get profileCreateAnother => 'このアカウントに別のプロフィールを作成';

  @override
  String profileMaxReachedCount(int max) {
    return 'プロフィールの上限 $max 件に達しました';
  }

  @override
  String get profileMaxReached => 'プロフィールの上限に達しました';

  @override
  String get profileManageProfiles => 'プロフィールを管理';

  @override
  String get profileOtherProfiles => 'その他のプロフィール';

  @override
  String get profileCurrentProfile => '現在のプロフィール';

  @override
  String get profileSwitchProfileAction => 'プロフィールを切り替える';

  @override
  String profileRecover(String name) {
    return '$nameを復元';
  }

  @override
  String get profileAvailableDeviceOnly => 'このデバイスでのみ利用可能';

  @override
  String get profileLockedProfile => 'ロックされたプロフィール';

  @override
  String profileSelectProfile(String name) {
    return 'プロフィール $name を選択';
  }

  @override
  String profileEditNamed(String name) {
    return '$nameを編集';
  }

  @override
  String profileDeleteNamed(String name) {
    return '$nameを削除';
  }

  @override
  String get profileDefaultProfile => 'デフォルトのプロフィール';

  @override
  String get profileLockSaveRecoveryCode => '復旧コードを保存';

  @override
  String get profileLockRecoveryCodePrivateBody =>
      'このコードは秘密にしてください。このプロフィールのPINを忘れた場合に必要です。PINを変更するとこのコードも置き換わります。';

  @override
  String get profileLockSavedIt => '保存しました';

  @override
  String profileLockDigitsEntered(int count) {
    return '$count桁入力済み';
  }

  @override
  String get profileLockBackspace => 'バックスペース';

  @override
  String get profileLockEnter46DigitPin => '4桁または6桁のPINを入力してください。';

  @override
  String get profileLockPreviousPinBody =>
      '同期前にこのデバイスで別のPINを使っていた場合は、その以前のPINも入力してください。';

  @override
  String get profileLockPreviousPinHint => 'このデバイスの以前のPIN';

  @override
  String get profileLockForgotPin => 'PINをお忘れですか？';

  @override
  String get profileLockEnterCurrentPin => '現在のPINを入力してください。';

  @override
  String profileLockEnterAllDigits(int length) {
    return '$length桁すべて入力してください。';
  }

  @override
  String get profileLockChoose46DigitPin => '4桁または6桁のPINを選んでください。';

  @override
  String get profileLockRemoveTitle => 'プロフィールのロックを解除';

  @override
  String get profileLockEnableFingerprint => '指紋を有効化';

  @override
  String get profileLockCurrentPin => '現在のPIN';

  @override
  String get profileLockEnterNewPin => '新しいPINを入力';

  @override
  String get profileLockChooseNew46DigitPin => '新しい4桁または6桁のPINを選んでください';

  @override
  String get profileLockUseFingerprintOnPhone => 'この電話で指紋を使う';

  @override
  String get profileLockFingerprintBody => 'PINは引き続き使えます。他のデバイスはそれぞれの設定を保持します。';

  @override
  String get profileLockChoosePinLength => 'PINの長さを選んでください';

  @override
  String profileLockDigitsCount(int length) {
    return '$length桁';
  }

  @override
  String get profileLockUseKeypad => 'PINキーパッドを使う';

  @override
  String get profileLockUseLegacyPin => '旧PINを使う';

  @override
  String get profileLockEditCurrentPin => '現在のPINを編集';

  @override
  String get profileLockChangePinLength => 'PINの長さを変更';

  @override
  String get profileLockRecoverTitle => 'プロフィールPINを復旧';

  @override
  String get profileLockRecoverBody => 'このプロフィールのPIN設定時に保存した秘密の復旧コードを使ってください。';

  @override
  String get profileLockRecoveryCodeHint => '復旧コード';

  @override
  String get profileLockNewPinHint => '新しいPIN（4桁または6桁）';

  @override
  String get profileLockResetPin => 'PINをリセット';

  @override
  String get accountExportTitle => '自分のデータをエクスポート';

  @override
  String get accountExportBody =>
      'アカウント、プロフィール、ライブラリ、履歴、設定、通知を含むJSONファイルを作成します。パスワード、トークン、秘密情報は決して含まれません。ソース設定は認証情報を含む可能性があるため除外されます。その場合はバックアップと復元を使ってください。';

  @override
  String get accountExportUnavailable => '現在エクスポートできません。何もエクスポートされませんでした。';

  @override
  String get accountExportShareSubject => 'Hutatsuデータのエクスポート';

  @override
  String get accountExportShareFailed => 'エクスポートファイルを共有できませんでした。';

  @override
  String get accountDeleted => 'アカウントが削除されました。';

  @override
  String get accountDeleteReauthFailed => '再認証に失敗しました。アカウントは削除されませんでした。';

  @override
  String get accountDeleteServerUnavailable =>
      'サーバーではまだアカウント削除を利用できません。アカウントは削除されませんでした。';

  @override
  String get accountDeleteServerFailed =>
      'サーバーがアカウントを削除できませんでした。削除されていません。後でもう一度お試しください。';

  @override
  String get accountDeleteMfaUnknown => '二要素認証の状態を確認できませんでした。アカウントは削除されませんでした。';

  @override
  String get accountDeleteUnavailableProfile =>
      'このプロフィールまたはモードでは削除できません。アカウントは削除されませんでした。';

  @override
  String get accountDeleteTitle => 'アカウントを削除';

  @override
  String accountDeleteBody(String email) {
    return 'Hutatsuアカウント（$email）、すべてのプロフィール、ライブラリ、履歴、クラウドデータを完全に削除し、このデバイスからこのアカウントを削除します。これは元に戻せません。コピーが必要な場合は先にデータをエクスポートしてください。';
  }

  @override
  String get accountDeleteTypeEmail => '確認のためメールアドレスを入力';

  @override
  String get accountDeleteTwoFactorCode => '二要素認証コード';

  @override
  String get accountDeleteMfaUnavailable =>
      '二要素認証の状態を確認できないため、現在削除できません。アカウントは削除されませんでした。';

  @override
  String get accountDeleting => '削除中…';

  @override
  String get accountDeleteMyAccount => '自分のアカウントを削除';

  @override
  String get modePresetCinema => 'シネマ';

  @override
  String get modePresetSaver => '節約';

  @override
  String get modePresetLight => '軽量';

  @override
  String modePresetApplyTitle(String name) {
    return '$nameモード';
  }

  @override
  String get modePresetApplyBody =>
      'このプリセットを画質・自動再生・予告編・シーク設定に適用しますか？個別の行は後から変更できます。';

  @override
  String modePresetApplied(String name) {
    return '$nameモードを適用しました';
  }

  @override
  String get modePresetLocked => 'このプロフィールではモードプリセットがロックされています';

  @override
  String get modePresetIncognito => 'シークレットモードではプリセットは保存されません。';

  @override
  String get modePresetSomeLocked => '一部のプリセットはこのプロフィールでロックされています。';

  @override
  String get settingsResetSection => 'このセクションをリセット';

  @override
  String get settingsResetSectionTitle => 'このセクションをリセットしますか？';

  @override
  String get settingsResetSectionDone => 'セクションを既定値にリセットしました';

  @override
  String get settingsResetSectionLocked => 'このプロフィールではリセットがロックされています';

  @override
  String get settingsPluginsSubtitle => 'プレーヤー・リーダーなどの宣言型プラグイン';

  @override
  String get settingsSourceSetupWizard => 'ソース設定ウィザード';

  @override
  String get settingsSourceSetupWizardSubtitle => '拡張機能のインストール・状態確認・フォールバック順';

  @override
  String get settingsSourceHealthDashboard => 'ソース状態ダッシュボード';

  @override
  String get settingsSourceHealthDashboardSubtitle => '各ソースの状態・遅延・最後に動作した時刻';

  @override
  String get settingsSourceCatalogue => 'ソースカタログ';

  @override
  String get hutatsuAccount => 'Hutatsuアカウント';

  @override
  String get accountSyncCollectionsSubtitle => '同期するものを選ぶか、サーバーから削除します';

  @override
  String get accountPairTvSubtitle => 'コードでテレビをこのアカウントにログインします';

  @override
  String get accountExportSubtitle => 'アカウントデータのJSONコピー、秘密情報なし';

  @override
  String get accountDeleteSubtitle => 'アカウントとクラウドデータを完全に削除';

  @override
  String get sourcePriorityDeadReason => '最近動作していません';

  @override
  String sourcePriorityPlayedTimes(int count) {
    return '$count回再生';
  }

  @override
  String get sourcePrioritySlow => '遅い';

  @override
  String get sourcePriorityMoveFootnote =>
      'ソースを移動すると、その位置に固定されます。その他は実際にうまくいった順に並びます。詳細画面で固定されたタイトルはこのリストを無視します。';

  @override
  String get sourcePriorityDragFootnote =>
      'ソースをドラッグすると、その位置に固定されます。その他は実際にうまくいった順に並びます。詳細画面で固定されたタイトルはこのリストを無視します。';

  @override
  String get sourcePriorityTryTopPrefix => '上位';

  @override
  String get sourcePrioritySourceSingular => ' 件のソースを試す';

  @override
  String get sourcePrioritySourcePlural => ' 件のソースを試す';

  @override
  String get sourcePriorityTryFewer => '試すソースを減らす';

  @override
  String get sourcePriorityTryMore => '試すソースを増やす';

  @override
  String get sourcePriorityAutoResolveNote =>
      'Auto Resolveは順番に試し、タイトルがある最初のソースで止まります。少ないほど、どこにもない場合に再生が早く始まります。';

  @override
  String get sourcePriorityUnpinAll => 'すべての固定を解除';

  @override
  String get sourcePriorityNoSources => 'ソースがインストールされていません';

  @override
  String get sourcePriorityStopsHereMove =>
      'Auto Resolveはここで止まります · 使うには1つ上に移動してください';

  @override
  String get sourcePriorityStopsHereDrag =>
      'Auto Resolveはここで止まります · 使うには1つ上にドラッグしてください';

  @override
  String sourcePriorityMoveUp(String name) {
    return '$nameを上に移動';
  }

  @override
  String sourcePriorityMoveDown(String name) {
    return '$nameを下に移動';
  }

  @override
  String get authVerificationMisconfigured => 'ログイン確認が正しく設定されていません';

  @override
  String get authLoadSignInOptionsFailed =>
      'ログイン方法を読み込めませんでした。接続を確認して再試行してください。';

  @override
  String get authCheckEmailConfirm => 'メールを確認してアカウントを認証し、ログインしてください。';

  @override
  String get authTooManyResetEmails => 'リセットメールが多すぎます。後でもう一度お試しください。';

  @override
  String get authResetEmailFailed => 'リセットメールを送信できませんでした';

  @override
  String get authConfirmEmailFirst => '先にメールを確認してからログインしてください。';

  @override
  String get authReconnectNewServer =>
      'ログインできませんでした。新しいサーバーで初めての場合は、アカウントを再度作成してください。';

  @override
  String get authAccountMayExist => 'このメールのアカウントが既に存在する可能性があります。ログインをお試しください。';

  @override
  String get authChooseStrongerPassword => 'より強いパスワードを選んでください。';

  @override
  String get settingsWatchTracking => '視聴トラッキング';

  @override
  String get settingsActivitySharing => 'アクティビティ共有';

  @override
  String get settingsDiscordPresenceSubtitle => 'Discordに視聴中のものを表示';

  @override
  String get contentWarningsTitle => 'コンテンツ警告';

  @override
  String get contentWarningsSubtitle =>
      '映画や番組の開始時に短いカード（暴力、暴言…）を表示。タイトルのIMDb IDのみで無料コミュニティサイトに問い合わせます';

  @override
  String get watchPartyPresenceSubtitle => 'ウォッチパーティで視聴中と表示（デフォルトはオフ）';

  @override
  String get discordLoginIncomplete => 'Discordログインを完了できませんでした。もう一度お試しください。';

  @override
  String get discordLoginFailed => 'Discordログインに失敗しました';

  @override
  String trackerAutoSyncBlurb(String name) {
    return 'アニメを開始すると「視聴中」になり、見終わった各話でカウントが更新され、タイトルに付けたステータスが$nameに送信されます。アニメのみ。';
  }

  @override
  String get authGifTooLarge => 'このGIFは大きすぎて安全に最適化できません。小さいファイルをお試しください。';

  @override
  String get authGifReadFailed => 'そのGIFファイルを読み込めませんでした。';

  @override
  String get readerLeftToRight => '左から右';

  @override
  String get readerRightToLeft => '右から左';

  @override
  String get readerFitContain => '全体表示';

  @override
  String get readerFitWidth => '幅';

  @override
  String get readerFitHeight => '高さ';

  @override
  String get readerFitOriginal => 'オリジナル';

  @override
  String get readerFitSmart => 'スマート';

  @override
  String get readerColorBlack => '黒';

  @override
  String get readerColorWhite => '白';

  @override
  String get readerColorGray => 'グレー';

  @override
  String get readerColorSepia => 'セピア';

  @override
  String get readerColorDark => 'ダーク';

  @override
  String get readerColorPaper => '紙';

  @override
  String get readerFilterGrayscale => 'グレースケール';

  @override
  String get readerFilterInvert => '反転';

  @override
  String get readerLandscape => '横向き';

  @override
  String get readerFontSerif => 'セリフ';

  @override
  String get authPhotoFromGallery => 'ギャラリーから写真';

  @override
  String get authAnimatedGifFile => 'アニメーションGIFファイル';

  @override
  String get authAlreadyHaveAccount => 'すでにアカウントをお持ちですか？';

  @override
  String get authCouldNotRestoreNames => '両方の名前を復元できませんでした。接続を確認してください。';

  @override
  String authCouldNotOpenProviderSignIn(String provider) {
    return '$provider のサインインを開けませんでした。接続を確認してもう一度お試しください。';
  }

  @override
  String get authCouldNotLoadOtherSignIn => '他のサインイン方法を読み込めませんでした。';

  @override
  String get authOrContinueWith => 'または次で続ける';

  @override
  String get authLibraryBackupIncomplete => 'ライブラリのバックアップが未完了です。もう一度お試しください。';

  @override
  String get authLibrarySyncIncomplete => 'ライブラリの同期が未完了です。もう一度お試しください。';

  @override
  String authSessionExpiredReconnect(String account) {
    return 'セッションの有効期限が切れました。パスワードを入力して $account に再接続し、ライブラリを同期してください。';
  }

  @override
  String get authConnectionReady => '接続の準備ができました';

  @override
  String get authCheckingConnection => '接続を確認中';

  @override
  String get authAllSetWelcomeBack => '準備完了。おかえりなさい！';

  @override
  String get authCouldntFinishConnecting => '接続を完了できませんでした';

  @override
  String get authGettingThingsReady => '準備中…';

  @override
  String get authSavedDataStillHere =>
      '保存済みデータはここに残っています。オンラインになったらもう一度お試しください。';

  @override
  String get authAccountListsStay => 'アカウントとリストはそのまま残ります。';

  @override
  String get authTrackerConnectStartFailed => '開始できませんでした。もう一度お試しください。';

  @override
  String get authTrackerConnectReadFailed => 'トラッカーを読み取れませんでした。もう一度お試しください。';

  @override
  String get authCompleteSignInFailed =>
      'サインインを完了できませんでした。新しいコードを取得して、もう一度お試しください。';

  @override
  String get foreignImportUnavailableNoProfile =>
      'プロフィールが読み込まれるまで利用できません。ゲストプロフィールはインポートできません';

  @override
  String get foreignImportUnavailableIncognito => 'シークレットモードがオンの間は利用できません';

  @override
  String get foreignImportSubtitleKidsBlocked =>
      'まずプレビューします。成人向けまたは未評価の項目はキッズプロフィールではブロックされたままです';

  @override
  String get foreignImportSubtitleToggleOff =>
      'まずプレビューします。プライバシーで18+トグルがオンになるまで、成人向けまたは未評価の項目はブロックされたままです';

  @override
  String get foreignImportSubtitleToggleOn =>
      'まずプレビューします。18+トグルがオンのため、成人向け項目を追加できます';

  @override
  String get backupFileTooLargeToImport => 'そのファイルは大きすぎてインポートできません。';

  @override
  String get backupCouldNotReadThatFile => 'そのファイルを読み取れませんでした。';

  @override
  String get importFromAnotherAppQuestion => '他のアプリからインポートしますか？';

  @override
  String get importFromAnotherApp => '他のアプリからインポート';

  @override
  String get addEntriesLabel => '項目を追加';

  @override
  String foreignImportPreviewCounts(
    int entries,
    int duplicates,
    int invalid,
    int unsupported,
    int blocked,
    int total,
  ) {
    return '追加できる項目が$entries件あります。\n重複$duplicates件、無効$invalid件、未対応カタログ$unsupported件、プロフィールゲートでブロック$blocked件（確認$total件中）。';
  }

  @override
  String get backupProfileChangedPreviewAgain =>
      'プロフィールが変わりました。ファイルをもう一度プレビューしてください。';

  @override
  String get importWasNotApplied => 'インポートは適用されませんでした。';

  @override
  String foreignImportAddedReport(int added, int alreadyPresent, int blocked) {
    return '追加$added件、既存$alreadyPresent件、ブロック$blocked件。';
  }

  @override
  String get restoreStremioAddonsFailed =>
      'Stremio アドオンを復元できませんでした。現在のアドオンは保持されました。';

  @override
  String get restoreSourcesLockedFailed => 'このプロフィールはメインプロフィールのソースを使用しています。';

  @override
  String get restoreSubscribedShowFailed => '登録済みの番組';

  @override
  String get restoreDeletedNotificationFailed => '削除された通知';

  @override
  String get restoreNotificationFailed => '通知';

  @override
  String get restoreProfileSourceListsFailed => 'プロフィールのソースリスト';

  @override
  String restoreSourceReposFailed(String name) {
    return '$name リポジトリ';
  }

  @override
  String restoreSourceRepoFailed(String name, String detail) {
    return '$name リポジトリ: $detail';
  }

  @override
  String restoreProviderRepoFailed(String detail) {
    return 'プロバイダーリポジトリ: $detail';
  }

  @override
  String restoreSourceRepositoryFailed(String name, String detail) {
    return '$name リポジトリ: $detail';
  }

  @override
  String restoreSourceExtensionFailed(String name, String detail) {
    return '$name 拡張機能: $detail';
  }

  @override
  String restoreSourceScraperFailed(String name, String detail) {
    return '$name スクレイパー: $detail';
  }

  @override
  String restoreSourceExtensionUnclaimedFailed(String name, String detail) {
    return '$name 拡張機能: $detail（プロフィールがこのリポジトリを要求していません）';
  }

  @override
  String restoreSourcePluginFailed(String name, String detail) {
    return '$name プラグイン: $detail';
  }

  @override
  String restoreSourceItemFailed(String name, String detail) {
    return '$name ソース: $detail';
  }

  @override
  String restoreNovelSourceFailed(String detail) {
    return 'ノベルソース: $detail';
  }

  @override
  String restoreProviderFailed(String detail) {
    return 'プロバイダー: $detail';
  }

  @override
  String restoreSmartCollectionsRefused(int imported, int refused) {
    return 'スマートコレクション: $imported 件を復元、$refused 件を拒否（別プロフィール、破損、または上限超過）。';
  }

  @override
  String get stremioInstallInvalidUrl => '無効なアドオン URL です';

  @override
  String get stremioInstallUrlScheme =>
      'アドオン URL は http:// または https:// で始まる必要があります';

  @override
  String get stremioInstallAlreadyInstalled => 'アドオンはすでにインストールされています';

  @override
  String get stremioInstallCatalogueUnavailable => 'カタログを利用できません';

  @override
  String get stremioInstallManifestIdentityChanged =>
      'このアドオンは異なる ID を報告しています。ソースで再設定するか削除してください。';

  @override
  String get stremioInstallManifestRefreshFailed => 'このアドオンのマニフェストを更新できませんでした。';

  @override
  String get stremioInstallAddonNotInstalled => 'アドオンがインストールされていません';

  @override
  String get stremioInstallAddonUrlUnavailable => 'アドオン URL を利用できません';

  @override
  String get stremioInstallSecureStorageUnavailable => 'セキュアストレージを利用できません';

  @override
  String get stremioInstallAddonNoLongerAvailable => 'アドオンはもう利用できません';

  @override
  String get stremioInstallCatalogueNoLongerAvailable => 'カタログはもう利用できません';

  @override
  String get stremioInstallGenreNoLongerAvailable => 'ジャンルはもう利用できません';

  @override
  String get stremioInstallAddonChangedWhileLoading => '読み込み中にアドオンが変わりました';

  @override
  String get stremioInstallTitleUnavailable => 'タイトルを利用できません';

  @override
  String get stremioInstallConfigurationSwitchFailed => 'アドオン設定を切り替えられませんでした';

  @override
  String get stremioInstallConfigurationChangedRetry =>
      'アドオン設定が変わりました。再試行してください';

  @override
  String get stremioInstallInvalidConfiguration => '無効なアドオン設定です';

  @override
  String get stremioInstallConfigurationSaveFailed => 'アドオン設定を保存できませんでした';

  @override
  String get stremioInstallRequestFailed => 'アドオンのリクエストに失敗しました';

  @override
  String get novelTranslationTitle => '小説の翻訳';

  @override
  String get novelTranslationChapterAction => '章を翻訳';

  @override
  String get novelTranslationSelectionAction => '選択範囲を翻訳';

  @override
  String get novelTranslationNoTargetLanguage => 'まず翻訳設定で対象言語を選択してください。';

  @override
  String get novelTranslationSurfaceDisabled => '小説の翻訳は翻訳設定でオフになっています。';

  @override
  String get novelTranslationEmptyText => '翻訳するテキストがありません。';

  @override
  String get novelTranslationProviderError =>
      'プロバイダーがこのテキストを翻訳できませんでした。接続とプロバイダー設定を確認してください。';

  @override
  String get novelTranslationTruncated => 'この章は非常に長いため、冒頭のみ翻訳されました。';

  @override
  String get translationSection => '翻訳';

  @override
  String get translationSourceLanguage => '元の言語';

  @override
  String get translationTargetLanguage => '対象言語';

  @override
  String get translationProvider => 'オンラインプロバイダー';

  @override
  String get translationInvalidInstanceUrl =>
      '有効なインスタンスURL（https://…）を入力するか、空欄にしてください。';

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
      'このソースのみに適用され、このデバイスのすべてのプロフィールで共有されます。リセットするとソースの既定値に戻ります。';

  @override
  String get sourcePrefsScope => 'このソース自体に保存され、このデバイスのすべてのプロフィールで共有されます。';

  @override
  String get couldNotLoadSourceSettings =>
      'このソースの設定を読み込めませんでした。ソースが有効か確認して、もう一度お試しください。';

  @override
  String get sourceSettingsSaveFailed => 'このソースの設定を保存できませんでした。もう一度お試しください。';

  @override
  String get sourceSettingsCheckFailed => 'このソースの設定を確認できませんでした。タップして再試行してください。';

  @override
  String nSelected(int count) {
    return '$count 件選択中';
  }

  @override
  String get linkCopied => 'リンクをコピーしました';

  @override
  String get shareIncognitoWarning => 'シークレットモードがオンです — このリンクはそれでもアプリ外へ出ます。';

  @override
  String bulkMarkAborted(int count) {
    return '途中で停止しました — プロフィールが変わり、$count 件マーク済み';
  }
}
