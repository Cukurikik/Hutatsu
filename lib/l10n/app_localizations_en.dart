// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get metadataSources => 'Metadata sources';

  @override
  String get metadataCover => 'Poster';

  @override
  String metadataConflict(String field) {
    return 'Sources differ: $field';
  }

  @override
  String metadataUnknown(String fields) {
    return 'Not known yet: $fields';
  }

  @override
  String get cancel => 'Cancel';

  @override
  String get ok => 'OK';

  @override
  String get save => 'Save';

  @override
  String get close => 'Close';

  @override
  String get retry => 'Retry';

  @override
  String get search => 'Search';

  @override
  String get gifPickerTitle => 'Choose a GIF';

  @override
  String get gifPickerSearchHint => 'Search KLIPY';

  @override
  String get gifPickerUnavailable => 'GIF search is unavailable right now.';

  @override
  String get gifPickerSignIn => 'Sign in to search for GIFs.';

  @override
  String get gifPickerLoadFailed =>
      'Could not load GIFs. Check your connection.';

  @override
  String get gifPickerSearchPrompt => 'Search for a GIF';

  @override
  String get gifPickerNoResults => 'No GIFs found';

  @override
  String get gifPickerSelect => 'Select GIF';

  @override
  String gifPickerSelectTitle(String title) {
    return 'Select $title';
  }

  @override
  String get gifPickerPoweredBy => 'Powered by KLIPY';

  @override
  String get off => 'Off';

  @override
  String get on => 'On';

  @override
  String get done => 'Done';

  @override
  String get next => 'Next';

  @override
  String get back => 'Back';

  @override
  String get bootStageFirebase => 'Firebase';

  @override
  String get bootStageAppleTv => 'Apple TV';

  @override
  String get bootStageOfflineProbe => 'Connection check';

  @override
  String get bootStageMediaKit => 'Media player';

  @override
  String get bootStageHive => 'Local storage';

  @override
  String get bootStageSupabase => 'Cloud sync';

  @override
  String get bootStageStarting => 'Starting…';

  @override
  String bootStageFailed(String stage) {
    return 'Couldn\'t start $stage';
  }

  @override
  String get bootContinue => 'Continue';

  @override
  String bootRetryWithCount(int count) {
    return 'Retry ($count left)';
  }

  @override
  String bootFallbackNote(String stage) {
    return 'Continuing without $stage — it will retry in the background.';
  }

  @override
  String bootFallbackNoteGeneric(String stage) {
    return 'Continuing without $stage.';
  }

  @override
  String get edit => 'Edit';

  @override
  String get delete => 'Delete';

  @override
  String get share => 'Share';

  @override
  String get copy => 'Copy';

  @override
  String get play => 'Play';

  @override
  String get pause => 'Pause';

  @override
  String get yes => 'Yes';

  @override
  String get no => 'No';

  @override
  String get all => 'All';

  @override
  String get none => 'None';

  @override
  String get auto => 'Auto';

  @override
  String get add => 'Add';

  @override
  String get remove => 'Remove';

  @override
  String get install => 'Install';

  @override
  String get uninstall => 'Uninstall';

  @override
  String get reset => 'Reset';

  @override
  String get clear => 'Clear';

  @override
  String get resume => 'Resume';

  @override
  String get download => 'Download';

  @override
  String get update => 'Update';

  @override
  String get apply => 'Apply';

  @override
  String get enable => 'Enable';

  @override
  String get create => 'Create';

  @override
  String get rename => 'Rename';

  @override
  String get move => 'Move';

  @override
  String get join => 'Join';

  @override
  String get leave => 'Leave';

  @override
  String get skip => 'Skip';

  @override
  String get later => 'Later';

  @override
  String get dismiss => 'Dismiss';

  @override
  String get dragDownToDismiss => 'Drag down to dismiss';

  @override
  String get releaseToDismiss => 'Release to dismiss';

  @override
  String get refresh => 'Refresh';

  @override
  String get more => 'More';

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
  String get connect => 'Connect';

  @override
  String get disconnect => 'Disconnect';

  @override
  String get signIn => 'Sign in';

  @override
  String get logOut => 'Log out';

  @override
  String get tryAgain => 'Try again';

  @override
  String get showDetails => 'Show details';

  @override
  String get hideDetails => 'Hide details';

  @override
  String get notNow => 'Not now';

  @override
  String get change => 'Change';

  @override
  String get go => 'Go';

  @override
  String get read => 'Read';

  @override
  String get web => 'Web';

  @override
  String get live => 'Live';

  @override
  String get sub => 'Sub';

  @override
  String get dub => 'Dub';

  @override
  String get nsfw => 'NSFW';

  @override
  String get system => 'System';

  @override
  String get custom => 'Custom';

  @override
  String get customRange => 'Custom range';

  @override
  String get defaultLabel => 'Default';

  @override
  String get selected => 'selected';

  @override
  String get loading => 'Loading…';

  @override
  String get searching => 'Searching';

  @override
  String get searchingEllipsis => 'searching…';

  @override
  String get downloading => 'Downloading…';

  @override
  String get updating => 'Updating…';

  @override
  String get testing => 'Testing…';

  @override
  String get searchOk => 'Search OK';

  @override
  String get working => 'Working';

  @override
  String get dead => 'Dead';

  @override
  String get error => 'Error';

  @override
  String get appLanguage => 'App language';

  @override
  String get appLanguageSubtitle => 'Interface language';

  @override
  String get appLanguageSystem => 'System (auto)';

  @override
  String appLanguageSystemSubtitle(String name) {
    return 'System ($name)';
  }

  @override
  String get appLanguageKeywords =>
      'language locale translation i18n interface japanese chinese spanish german french italian';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsSearchHint => 'Search settings';

  @override
  String settingsNoMatch(String query) {
    return 'No settings match \"$query\"';
  }

  @override
  String get settingsSectionAccount => 'Account & sync';

  @override
  String get settingsSectionSources => 'Sources';

  @override
  String get settingsSectionPlayback => 'Playback';

  @override
  String get settingsSectionReading => 'Reading';

  @override
  String get settingsSectionHistory => 'History';

  @override
  String get settingsSectionDownloads => 'Downloads';

  @override
  String get settingsSectionInterface => 'Interface';

  @override
  String get settingsSectionNotifications => 'Notifications';

  @override
  String get settingsSectionAdvanced => 'Advanced';

  @override
  String get settingsSectionAbout => 'About';

  @override
  String get settingsSectionAccountSummary => 'Trackers, Discord, backup, sync';

  @override
  String get settingsSectionSourcesSummary =>
      'Providers, active source, updates';

  @override
  String get settingsSectionPlaybackSummary => 'Quality, autoplay, speed';

  @override
  String get settingsSectionReadingSummary => 'Manga & novel reader defaults';

  @override
  String get settingsSectionHistorySummary => 'Shows you\'ve watched';

  @override
  String get settingsSectionDownloadsSummary => 'Downloads, storage, torrents';

  @override
  String get settingsSectionInterfaceSummary =>
      'Appearance, language, search layout';

  @override
  String get settingsSectionNotificationsSummary => 'New-episode alerts';

  @override
  String get settingsSectionAdvancedSummary => 'DNS, privacy, logs';

  @override
  String get settingsSectionAboutSummary => 'Updates, support, version';

  @override
  String get couldNotExportLogs => 'Could not export logs';

  @override
  String get logsShareSubject => 'Hutatsu logs';

  @override
  String get signInSubtitle => 'Sync your list, history & continue watching';

  @override
  String get signInSubtitleTv => 'Sync your list & continue watching';

  @override
  String get connections => 'Connections';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => 'Rich Presence — show your status';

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
  String get watchParty => 'Watch Party';

  @override
  String get watchPartySubtitle => 'Create or join a watch party with friends';

  @override
  String get signInToWatchTogether => 'Sign in to watch together';

  @override
  String get syncLibraryToCloud => 'Sync library to cloud';

  @override
  String get syncLibraryToCloudSubtitle =>
      'Re-upload history & list to this account';

  @override
  String get signInFirst => 'Sign in first';

  @override
  String get reconnectToSyncLibrary => 'Reconnect to sync your library.';

  @override
  String get syncingLibraryToCloud => 'Syncing your library to cloud…';

  @override
  String get backupAndRestore => 'Backup & Restore';

  @override
  String get backupAndRestoreSubtitle => 'Save your sources, list & settings';

  @override
  String get providers => 'Providers';

  @override
  String providersEnabledCount(int count) {
    return '$count enabled';
  }

  @override
  String get activeSource => 'Active source';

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
  String get sourceHealth => 'Source health';

  @override
  String get sourceHealthSubtitle => 'Test which sources are working';

  @override
  String get sourceUpdates => 'Source updates';

  @override
  String get sourceUpdatesSubtitle =>
      'Notify when installed sources have updates';

  @override
  String get autoUpdateExtensions => 'Auto-update extensions';

  @override
  String get autoUpdateExtensionsSubtitle =>
      'Update installed sources automatically on launch';

  @override
  String get playback => 'Playback';

  @override
  String get playbackSubtitle => 'Quality, autoplay, speed';

  @override
  String get reader => 'Reader';

  @override
  String get readerSubtitle => 'Manga & novel reading defaults';

  @override
  String get history => 'History';

  @override
  String get historySubtitle => 'Shows you\'ve watched';

  @override
  String get downloads => 'Downloads';

  @override
  String get downloadsSubtitle => 'Manage your downloaded episodes';

  @override
  String get downloadsSubtitleTv => 'Watch offline';

  @override
  String get storage => 'Storage';

  @override
  String get storageSubtitle => 'Manage space used by the app';

  @override
  String get torrents => 'Torrents';

  @override
  String get torrentsSubtitle => 'Streaming & data settings';

  @override
  String get appearance => 'Appearance';

  @override
  String get appearanceSubtitle => 'Accent colour, poster badges';

  @override
  String get searchLayout => 'Search layout';

  @override
  String get searchLayoutSubtitle => 'How cross-source results are shown';

  @override
  String get searchLayoutBlurb =>
      'How cross-source results are shown. Vertical = a grid per source; Horizontal = a scrolling row per source.';

  @override
  String get searchLayoutVertical => 'Vertical (grid)';

  @override
  String get searchLayoutHorizontal => 'Horizontal (rows)';

  @override
  String get batchDownloadStyle => 'Batch download style';

  @override
  String get batchDownloadStyleSubtitle => 'How the multi-episode sheet looks';

  @override
  String get batchDownloadStyleBlurb =>
      'The sheet shown when you download a whole season. Both download exactly the same — only the picker looks different.';

  @override
  String get batchDownloadClassic => 'Classic';

  @override
  String get batchDownloadClassicBlurb =>
      'The full sheet with a per-episode thumbnail grid.';

  @override
  String get batchDownloadMinimal => 'Minimal';

  @override
  String get batchDownloadMinimalBlurb =>
      'A number wheel — pick how many episodes to grab.';

  @override
  String get notifications => 'Notifications';

  @override
  String get notificationsSubtitle => 'New-episode alerts for subscribed shows';

  @override
  String get dns => 'DNS';

  @override
  String get dnsSubtitle => 'Bypass ISP blocks on CS sources';

  @override
  String get dnsBlurb =>
      'Encrypted DNS for CloudStream sources — helps bypass ISP blocking. Off = your normal connection.';

  @override
  String get dnsOffTvSubtitle => 'Off · bypass ISP blocks on CS sources';

  @override
  String get privacy => 'Privacy';

  @override
  String get privacySubtitle => 'NSFW sources';

  @override
  String get shareLogs => 'Share logs';

  @override
  String get shareLogsSubtitle => 'Send a diagnostic log to help fix an issue';

  @override
  String get sendingReport => 'Sending report…';

  @override
  String get reportSent => 'Report sent';

  @override
  String reportSentBody(String ref) {
    return 'Thanks. If you tell us what happened, quote this code: $ref';
  }

  @override
  String get about => 'About';

  @override
  String versionLabel(String version) {
    return 'v$version';
  }

  @override
  String get contributors => 'Contributors';

  @override
  String get website => 'Website';

  @override
  String get communityChat => 'Community chat';

  @override
  String get joinTheServer => 'Join the server';

  @override
  String get viewTheSourceCode => 'View the source code';

  @override
  String get howItWorks => 'How it works';

  @override
  String get howItWorksSubtitle => 'New here? A quick guide';

  @override
  String get checkForUpdates => 'Check for updates';

  @override
  String get checkForUpdatesSubtitle => 'Get the latest version from GitHub';

  @override
  String get checkingForUpdates => 'Checking for updates…';

  @override
  String get betaUpdates => 'Beta updates';

  @override
  String get betaUpdatesSubtitle =>
      'Get pre-release builds early — may be unstable';

  @override
  String get supportTheApp => 'Support the app';

  @override
  String get buyMeACoffee => 'Buy me a coffee';

  @override
  String get leadDeveloper => 'Lead Developer';

  @override
  String get addCloudStreamRepository => 'Add CloudStream repository';

  @override
  String get installCloudStreamSources => 'Install CloudStream sources';

  @override
  String get connectionsTvSubtitle => 'AniList, MyAnimeList, Simkl';

  @override
  String get profile => 'Profile';

  @override
  String get profileLock => 'Profile lock';

  @override
  String get profileLockSubtitle => 'Ask for a PIN before opening this profile';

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
  String get changeProfile => 'Change profile?';

  @override
  String get chooseWhoIsWatching => 'Choose who is watching.';

  @override
  String get home => 'Home';

  @override
  String get myList => 'My List';

  @override
  String get forYou => 'FOR YOU';

  @override
  String get browseTab => 'BROWSE';

  @override
  String get explore => 'Explore';

  @override
  String get menu => 'Menu';

  @override
  String get schedule => 'Schedule';

  @override
  String get scheduleExportIcs => 'Export calendar (.ics)';

  @override
  String get scheduleExportIcsBlocked =>
      'Calendar export is unavailable for Kids profiles, in incognito mode, or before your profile has loaded.';

  @override
  String get scheduleExportIcsEmpty => 'Nothing upcoming to export yet.';

  @override
  String get scheduleExportIcsFailed => 'Calendar export failed.';

  @override
  String get scheduleExportBlocked =>
      'Calendar export is unavailable right now to protect this profile\'s privacy.';

  @override
  String get scheduleExportEmpty => 'No followed episodes to export yet.';

  @override
  String get pressBackAgainToExit => 'Press BACK again to exit';

  @override
  String get pressBackAgainToExitTv => 'Press back again to exit';

  @override
  String get selectSource => 'Select Source';

  @override
  String get accentWallpaper => 'Wallpaper';

  @override
  String get accentCoral => 'Coral';

  @override
  String get accentBlue => 'Blue';

  @override
  String get accentViolet => 'Violet';

  @override
  String get accentEmerald => 'Emerald';

  @override
  String get accentAmber => 'Amber';

  @override
  String get accentRose => 'Rose';

  @override
  String get accentCyan => 'Cyan';

  @override
  String get accentCrimson => 'Crimson';

  @override
  String get shaderOff => 'Off';

  @override
  String get shaderOffDesc => 'No enhancement';

  @override
  String get shaderSharpen => 'Sharpen';

  @override
  String get shaderSharpenDesc => 'Restore detail — best for clean sources';

  @override
  String get shaderDeblur => 'De-blur';

  @override
  String get shaderDeblurDesc => 'Softer restore — for blurry / soft sources';

  @override
  String get shaderDenoise => 'Denoise';

  @override
  String get shaderDenoiseDesc => 'Clean up grain — for compressed sources';

  @override
  String get shaderTierHigh => 'High-end GPU';

  @override
  String get shaderTierHighDesc =>
      'Heavier VL upscalers + HQ scaling — needs a strong GPU';

  @override
  String get shaderTierMid => 'Mid-range GPU';

  @override
  String get shaderTierMidDesc =>
      'Light upscalers + deband — smooth on most phones';

  @override
  String get playerInfoResolution => 'Resolution';

  @override
  String get playerInfoSource => 'Source';

  @override
  String get playerInfoQuality => 'Quality';

  @override
  String get playerInfoVideoCodec => 'Video codec';

  @override
  String get playerInfoAudioCodec => 'Audio codec';

  @override
  String get playerInfoFrameRate => 'Frame rate';

  @override
  String get playerInfoVideoBitrate => 'Video bitrate';

  @override
  String get playerInfoBuffer => 'Buffer';

  @override
  String get playerInfoDroppedFrames => 'Dropped frames';

  @override
  String get playerInfoDecoder => 'Decoder';

  @override
  String get playerInfoSpeed => 'Speed';

  @override
  String get playerInfoAudioTrack => 'Audio track';

  @override
  String get playerInfoSubtitleTrack => 'Subtitle track';

  @override
  String get playerInfoAudioBoost => 'Audio boost';

  @override
  String get statusPlanToWatch => 'Plan to Watch';

  @override
  String get statusWatching => 'Watching';

  @override
  String get statusCompleted => 'Completed';

  @override
  String get statusPaused => 'Paused';

  @override
  String get statusDropped => 'Dropped';

  @override
  String get statusPlanning => 'Planning';

  @override
  String get statusReading => 'Reading';

  @override
  String get statusPlanToRead => 'Plan to Read';

  @override
  String providerHavingAMoment(String name) {
    return '$name is having a moment';
  }

  @override
  String get providerHavingAMomentBody =>
      'It\'s not answering right now. Give it a minute — or switch metadata provider in Settings.';

  @override
  String sourceNotAnswering(String name) {
    return '$name isn\'t answering';
  }

  @override
  String get sourceNotAnsweringBody =>
      'It may be down or blocking requests. Try again, or switch to another source from the top.';

  @override
  String providerNeedsBreather(String name) {
    return '$name needs a breather';
  }

  @override
  String providerNeedsBreatherBody(int seconds) {
    return 'We asked a bit too often. Try again in ${seconds}s.';
  }

  @override
  String get showingWhatWeHave =>
      'Might be down, or your network is blocking it. Here\'s what we already had.';

  @override
  String get titleLanguage => 'Title language';

  @override
  String get titleLanguageSubtitle => 'How AniList titles are shown';

  @override
  String get titleLanguageNative => 'Native';

  @override
  String get homeRowsLayout => 'Editing';

  @override
  String get homeRows => 'Customise Home';

  @override
  String get homeRowsSubtitle => 'Choose what shows on Home';

  @override
  String get homeRowsFromYourLists => 'From your lists';

  @override
  String get homeRowsDiscover => 'Discover';

  @override
  String get homeRowsHelp => 'Drag to reorder. Turn a row off to hide it.';

  @override
  String homeRowTrackerContinue(String tracker) {
    return 'Continue on $tracker';
  }

  @override
  String get trackerCaughtUp => 'Caught up';

  @override
  String get homeRowNewEpisodes => 'New Episodes';

  @override
  String get modeStreaming => 'Streaming';

  @override
  String get modeManga => 'Manga';

  @override
  String get modeNovel => 'Novel';

  @override
  String get relativeToday => 'Today';

  @override
  String get relativeYesterday => 'Yesterday';

  @override
  String relativeDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days ago',
      one: '$count day ago',
    );
    return '$_temp0';
  }

  @override
  String relativeWeeksAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count weeks ago',
      one: '$count week ago',
    );
    return '$_temp0';
  }

  @override
  String relativeMonthsAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count months ago',
      one: '$count month ago',
    );
    return '$_temp0';
  }

  @override
  String relativeYearsAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count years ago',
      one: '$count year ago',
    );
    return '$_temp0';
  }

  @override
  String get bootErrorTitle => 'Hutatsu didn\'t finish starting';

  @override
  String get bootErrorBody =>
      'Something saved on this device is stopping it from opening. Nothing is lost — your account and anything synced to the cloud are safe.';

  @override
  String get resetAppData => 'Reset app data';

  @override
  String get resetAppDataTitle => 'Reset app data?';

  @override
  String get resetAppDataBody =>
      'This clears what Hutatsu has saved on this device so it can start fresh.\n\nYour account and anything synced to the cloud are not touched — sign in again and your library comes back.';

  @override
  String get resetAppDataDone => 'Close Hutatsu completely and open it again.';

  @override
  String get detailsCopied => 'Details copied — send them to us';

  @override
  String get copyDetails => 'Copy details';

  @override
  String get goodToHaveYouHere => 'Good to have you here.';

  @override
  String get onboardingIntro =>
      'Anime, manga and novels — all in one app, set up your way.';

  @override
  String get youChooseWhatsInside => 'You choose what\'s inside';

  @override
  String get addTheSourcesYouWant => 'Add the sources you want — here\'s how.';

  @override
  String get openProviders => 'Open Providers';

  @override
  String get pickStreamingMangaOrNovels => 'Pick streaming, manga or novels';

  @override
  String get pasteInARepositoryLink => 'Paste in a repository link';

  @override
  String get browseAndGrab => 'Browse it and grab what looks good';

  @override
  String get readyWhenYouAre => 'Ready when you are.';

  @override
  String get addSourcesNow => 'Add sources now';

  @override
  String get illDoItLater => 'I\'ll do it later';

  @override
  String get howToUseTheApp => 'How to use the app';

  @override
  String get aFewTapsToAnything => 'A few taps to anything.';

  @override
  String get findSomething => 'Find something';

  @override
  String get watchIt => 'Watch it';

  @override
  String get ifItWontLoad => 'If it won\'t load';

  @override
  String get saveForOffline => 'Save for offline';

  @override
  String get commonQuestions => 'Common questions';

  @override
  String get noCommunityContributorsYet => 'No community contributors yet.';

  @override
  String get paged => 'Paged';

  @override
  String get vertical => 'Vertical';

  @override
  String get tapZonesReset => 'Tap zones reset';

  @override
  String get noUPIAppFoundUPIIDCopiedPasteItInYourUPIApp =>
      'No UPI app found — UPI ID copied, paste it in your UPI app';

  @override
  String get donateWithPayPal => 'Donate with PayPal';

  @override
  String get payViaUPI => 'Pay via UPI';

  @override
  String get copyUPIID => 'Copy UPI ID';

  @override
  String get readingMode => 'Reading mode';

  @override
  String get fit => 'Fit';

  @override
  String get paperPageTurn => 'Paper turn (single-page only)';

  @override
  String get background => 'Background';

  @override
  String get colourFilter => 'Colour filter';

  @override
  String get orientationLock => 'Orientation lock';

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
  String get doublePageLandscape => 'Double-page (landscape)';

  @override
  String get pairFacingPagesInALandscapeSpread =>
      'Pair facing pages in a landscape spread';

  @override
  String get cropBorders => 'Crop borders';

  @override
  String get trimNearUniformEdgeMarginsFromAPage =>
      'Trim near-uniform edge margins from a page';

  @override
  String get preloadPages => 'Preload pages';

  @override
  String get showPageNumber => 'Show page number';

  @override
  String get keepScreenOn => 'Keep screen on';

  @override
  String get readerFullscreen => 'Fullscreen';

  @override
  String get tapZones => 'Tap zones';

  @override
  String get whatTappingEachPartOfThePageDoes =>
      'What tapping each part of the page does';

  @override
  String get font => 'Font';

  @override
  String get addFont => 'Add font';

  @override
  String get couldntAddFont => 'Couldn\'t add that font';

  @override
  String get theme => 'Theme';

  @override
  String get fontSize => 'Font size';

  @override
  String get lineHeight => 'Line height';

  @override
  String get margin => 'Margin';

  @override
  String get justifyText => 'Justify text';

  @override
  String get textDirection => 'Text direction';

  @override
  String get paragraphSpacing => 'Paragraph spacing';

  @override
  String get paginated => 'Paginated';

  @override
  String get bookStylePagesInsteadOfAContinuousScroll =>
      'Book-style pages instead of a continuous scroll';

  @override
  String get enableNSFWSources => 'Enable NSFW sources?';

  @override
  String get showNSFWAniyomiSources => 'Show NSFW Aniyomi sources?';

  @override
  String get incognitoMode => 'Incognito mode';

  @override
  String get pauseHistoryTrackingDiscordPresence =>
      'Pause history, tracking & Discord presence';

  @override
  String get enableNSFWSources2 => 'Enable NSFW sources';

  @override
  String get showSourcesMarked18 => 'Show sources marked 18+';

  @override
  String get showNSFWSources => 'Show NSFW sources';

  @override
  String get adultAniyomiExtensions => 'Adult Aniyomi extensions';

  @override
  String get opensubtitlesAPIKey => 'OpenSubtitles API key';

  @override
  String get pasteYourKey => 'Paste your key';

  @override
  String get createAFreeKeyAtOpensubtitlesComConsumers =>
      'Create a free key at opensubtitles.com → Consumers.';

  @override
  String get shaderDownloadFailedCheckNetwork =>
      'Shader download failed — check network';

  @override
  String get anime4kEnhancement => 'Anime4K Enhancement';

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
  String get anime4kGPUTier => 'Anime4K GPU tier';

  @override
  String get cacheCleared => 'Cache cleared';

  @override
  String get videoBufferSize => 'Video buffer size';

  @override
  String get videoBufferLength => 'Video buffer length';

  @override
  String get playerInfoOverlay => 'Player info overlay';

  @override
  String get defaultQuality => 'Default quality';

  @override
  String get videoDecoder => 'Video decoder';

  @override
  String get videoRenderer => 'Video renderer';

  @override
  String get defaultAudio => 'Default audio';

  @override
  String get defaultSpeed => 'Default speed';

  @override
  String get doubleTapSkip => 'Double-tap skip';

  @override
  String get closeConfirmation => 'Close confirmation';

  @override
  String get megaskipDuration => 'MegaSkip duration';

  @override
  String get defaultPlayer => 'Default player';

  @override
  String get defaultAudioAnimeSubDub => 'Default audio (anime sub/dub)';

  @override
  String get builtIn => 'Built-in';

  @override
  String get playerControls => 'Player controls';

  @override
  String get reorderOrHideTheButtonsOnThePlayerBar =>
      'Reorder or hide the buttons on the player bar';

  @override
  String get resumePlayback => 'Resume playback';

  @override
  String get continueFromWhereYouLeftOff => 'Continue from where you left off';

  @override
  String get askBeforeJumping => 'Ask before jumping';

  @override
  String get autoAddToMyList => 'Auto-add to My List';

  @override
  String get addATitleToMyListWhenYouStartWatchingIt =>
      'Add a title to My List when you start watching it';

  @override
  String get autoTrack => 'Auto-track';

  @override
  String get confirm => 'confirm';

  @override
  String get autoplayNextEpisode => 'Autoplay next episode';

  @override
  String get autoSkipFillerEpisodes => 'Auto-skip filler episodes';

  @override
  String get autoplayTrailer => 'Autoplay trailer';

  @override
  String get playATitleSTrailerOnItsDetailPage =>
      'Play a title\'s trailer on its detail page';

  @override
  String get playTrailersInHD => 'Play trailers in HD';

  @override
  String get skipIntroButton => 'Skip intro button';

  @override
  String get showSkipOpeningEndingOnAnimeWhenDetected =>
      'Show Skip opening/ending on anime (when detected)';

  @override
  String get autoSkipOpening => 'Auto-skip opening';

  @override
  String get jumpPastTheOPOnItsOwnNoTap =>
      'Jump past the OP on its own, no tap';

  @override
  String get autoSkipRecap => 'Auto-skip recap';

  @override
  String get jumpPastThePreviouslyOnRecapNoTap =>
      'Jump past the \"previously on\" recap, no tap';

  @override
  String get autoSkipEnding => 'Auto-skip ending';

  @override
  String get jumpPastTheEDOnItsOwnNoTap =>
      'Jump past the ED on its own, no tap';

  @override
  String get megaskipButton => 'MegaSkip button';

  @override
  String get aJumpForwardButtonInThePlayerAnyVideo =>
      'A jump-forward button in the player (any video)';

  @override
  String get seekButton => 'Show video seek buttons';

  @override
  String get seekButtonDescription =>
      'Show forward and backward seek buttons in the player';

  @override
  String get seekButtonDuration => 'Seek Duration';

  @override
  String get selectSeekButtonDurationDescription =>
      'Select the seek duration for the seek buttons';

  @override
  String get nativeTVPlayer => 'Native TV player';

  @override
  String get tvDecoderMode => 'TV decoder priority';

  @override
  String get tvDecoderHardwareOnly => 'Hardware only';

  @override
  String get tvDecoderHardwareFirst => 'Hardware first (software fallback)';

  @override
  String get tvDecoderSoftwareFirst => 'Software first (hardware fallback)';

  @override
  String get softwareAudioDolbyDTS => 'Software audio (Dolby/DTS)';

  @override
  String get seekPreviewOnline => 'Seek preview (online)';

  @override
  String get thumbnailsWhileScrubbingStreamsCostsExtraData =>
      'Thumbnails while scrubbing streams — costs extra data';

  @override
  String get inAppMiniPlayer => 'In-app mini-player';

  @override
  String get inAppMiniPlayerSubtitle =>
      'Keep watching while browsing Hutatsu. Pinch to resize.';

  @override
  String get autoPictureInPicture => 'Auto picture-in-picture';

  @override
  String get shrinkToAFloatingWindowWhenYouLeaveTheApp =>
      'Shrink to a floating window when you leave the app';

  @override
  String get showQualityLabel => 'Show quality label';

  @override
  String get plainQualityTextEG1080pOnTheTopBarRight =>
      'Plain quality text (e.g. 1080p) on the top-bar right';

  @override
  String get gestureControls => 'Gesture controls';

  @override
  String get swipeLeftForBrightnessRightForVolume =>
      'Swipe left for brightness, right for volume';

  @override
  String get swipeToSeek => 'Swipe to seek';

  @override
  String get dragLeftOrRightAcrossTheVideoToScrub =>
      'Drag left or right across the video to scrub';

  @override
  String get holdFor2Speed => 'Hold for 2× speed';

  @override
  String get longPressTheVideoToPlayAt2WhileHeld =>
      'Long-press the video to play at 2× while held';

  @override
  String get clearImageVideoCache => 'Clear image & video cache';

  @override
  String get styledSubtitlesLibass => 'Styled subtitles (libass)';

  @override
  String get subtitleStyle => 'Subtitle style';

  @override
  String get requiredForOnlineSubtitleSearch =>
      'Required for online subtitle search';

  @override
  String get subtitleLanguage => 'Subtitle language';

  @override
  String get autoDownloadSubtitles => 'Auto-download subtitles';

  @override
  String get whenTheSourceHasNoSubtitleInYourLanguage =>
      'When the source has no subtitle in your language';

  @override
  String get autoTranslateSubtitles => 'Auto-translate subtitles';

  @override
  String get translateToYourLanguageOnPlayWhenTheSourceHasNone =>
      'Translate to your language on play (when the source has none)';

  @override
  String get translateSubtitlesTo => 'Translate subtitles to';

  @override
  String get pickALanguage => 'Pick a language';

  @override
  String get customColour => 'Custom colour';

  @override
  String get materialYou => 'Material You';

  @override
  String get coloursFromYourWallpaper => 'Colours from your wallpaper';

  @override
  String get pureBlackBackground => 'Pure black background';

  @override
  String get trueBlackForOLED => 'True black for OLED';

  @override
  String get posterBadges => 'Poster badges';

  @override
  String get qualityAndSubDubBadges => 'Score, quality and Sub/Dub badges';

  @override
  String get animateLists => 'Animate lists';

  @override
  String get cardsFadeInAsYouScroll => 'Cards fade in as you scroll';

  @override
  String get animationStyle => 'Animation style';

  @override
  String get turnOffMaterialYouToPickAColourYourself =>
      'Turn off Material You to pick a colour yourself';

  @override
  String get removableDrive => 'Removable drive';

  @override
  String get chooseFolder => 'Choose folder…';

  @override
  String get resetToDefault => 'Reset to default';

  @override
  String get connected => 'Connected';

  @override
  String get imageCacheCleared => 'Image cache cleared';

  @override
  String get providerCacheCleared => 'Provider cache cleared';

  @override
  String get clearImageCache => 'Clear image cache';

  @override
  String get clearProviderCache => 'Clear provider cache';

  @override
  String get showTitleE2 => 'Show title · E2';

  @override
  String get pinned => 'Pinned';

  @override
  String get exoplayerSpikeDev => 'ExoPlayer spike (dev)';

  @override
  String get sp0TestSurfaceViewPlaybackSmoothness =>
      'SP0 — test SurfaceView playback smoothness';

  @override
  String get pasteDiscordToken => 'Paste Discord token';

  @override
  String get yourDiscordUserToken => 'Your Discord user token';

  @override
  String get pasteToken => 'Paste token';

  @override
  String get useMobileDataForTorrents => 'Use mobile data for torrents';

  @override
  String get discordConnected => 'Discord connected';

  @override
  String get disconnectDiscord => 'Disconnect Discord?';

  @override
  String get notConfigured => 'Not configured';

  @override
  String get aDiscordApplicationIDMustBeSetInTheBuildFirst =>
      'A Discord Application ID must be set in the build first.';

  @override
  String get richPresence => 'Rich Presence';

  @override
  String get showWhatYouReWatchingOnYourProfile =>
      'Show what you\'re watching on your profile';

  @override
  String get signInToLinkYourAccount => 'Sign in to link your account';

  @override
  String get autoSync => 'Auto-sync';

  @override
  String
  get disconnectingHereOnlySignsThisTrackerOutOnTheTVYourPhoneStaysConnected =>
      'Disconnecting here only signs this tracker out on the TV — your phone stays connected.';

  @override
  String get continueWatching => 'Continue Watching';

  @override
  String get continueReading => 'Continue Reading';

  @override
  String get seeAll => 'See all';

  @override
  String get libraryLabel => 'Library';

  @override
  String get sortBy => 'Sort by';

  @override
  String get newEpisodeBadges => 'New episode badges';

  @override
  String get comingSoonShort => 'Soon';

  @override
  String get newCategory => 'New category';

  @override
  String get personaGym => 'Persona, Gym, …';

  @override
  String get deleteCategory => 'Delete category';

  @override
  String get yourTitlesStayOnlyTheLabelGoes =>
      'Your titles stay — only the label goes';

  @override
  String get renameCategory => 'Rename category';

  @override
  String get manageTrackers => 'Manage trackers';

  @override
  String get trackers => 'Trackers';

  @override
  String get showLabel => 'Show';

  @override
  String get couldnTLoadPullToRefresh => 'Couldn’t load — pull to refresh';

  @override
  String get noTitlesInThisList => 'No titles in this list';

  @override
  String get signInToBuildYourList => 'Sign in to build your list';

  @override
  String get signInToBuildYourListDesc =>
      'Save and track your favourite anime, manga, and novels.';

  @override
  String get titlesYouAddAppearHere => 'Titles you add appear here';

  @override
  String get couldnTLoadTryAgainFromSettings =>
      'Couldn’t load — try again from Settings';

  @override
  String get search2 => 'Search…';

  @override
  String get voiceSearch => 'Voice search';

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
  String get allSources => 'All sources';

  @override
  String get currentSource => 'Current source';

  @override
  String get searchFailedTryAgain => 'Search failed — try again';

  @override
  String get searchForSomethingToWatch => 'Search for something to watch';

  @override
  String get recentSearches => 'Recent searches';

  @override
  String get clearSearchHistory => 'Clear search history';

  @override
  String get checkTheSpellingOrTryADifferentTitle =>
      'Check the spelling or try a different title.';

  @override
  String get browseSources => 'Browse sources';

  @override
  String get thisSourceHasNoFilters => 'This source has no filters';

  @override
  String get searchIn => 'Search in';

  @override
  String get filters => 'Filters';

  @override
  String get sourceFilters => 'Source filters';

  @override
  String get clearFilters => 'Clear filters';

  @override
  String get topPicks => 'Top picks';

  @override
  String get anime => 'Anime';

  @override
  String get moviesSeries => 'Movies & Series';

  @override
  String get noSourcesInstalled => 'No sources installed';

  @override
  String get fromYourResults => '· from your results';

  @override
  String get any => 'Any';

  @override
  String get someSourcesDonTProvideGenres =>
      'some sources don\'t provide genres';

  @override
  String get searchInSources => 'Search in sources';

  @override
  String get turnAllOff => 'Turn all off';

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
  String get extensionsUpdated => 'Extensions updated';

  @override
  String get incognito => 'Incognito';

  @override
  String get reconnectToSync => 'Reconnect to sync';

  @override
  String get yourSessionExpiredTapToSignInAndSyncYourLibrary =>
      'Your session expired — tap to sign in and sync your library.';

  @override
  String get solveCloudflare => 'Solve Cloudflare';

  @override
  String get switchSource => 'Switch source';

  @override
  String get moviesTV => 'Movies & TV';

  @override
  String get couldnTLoadComingSoonPullToRefresh =>
      'Couldn\'t load coming soon — pull to refresh.';

  @override
  String get streamURL => 'Stream URL';

  @override
  String get exoplayerSurfaceViewSpikeSP0 =>
      'ExoPlayer SurfaceView spike (SP0)';

  @override
  String get episodes => 'Episodes';

  @override
  String get season => 'Season';

  @override
  String get jumpToEpisode => 'Jump to episode…';

  @override
  String get preferredLanguage => 'Preferred language…';

  @override
  String get searchOnline => 'Search online…';

  @override
  String get onlineSubtitles => 'Online subtitles';

  @override
  String get audioSubs => 'Audio & Subs';

  @override
  String get nextEpisode => 'Next Episode';

  @override
  String get colour => 'Colour';

  @override
  String get snapshot => 'Snapshot';

  @override
  String get sleepTimer => 'Sleep timer';

  @override
  String get pictureInPicture => 'Picture-in-picture';

  @override
  String get switchPlayer => 'Switch Player';

  @override
  String get cast => 'Cast';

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
  String get playbackStats => 'Playback stats';

  @override
  String get sleepTimerOn => 'Sleep timer on';

  @override
  String get lockControls => 'Lock controls';

  @override
  String get chat => 'Chat';

  @override
  String get previousEpisode => 'Previous episode';

  @override
  String get nextEpisode2 => 'Next episode';

  @override
  String get translated => 'Translated';

  @override
  String get thisSourceCanTBeCastTryAnotherSource =>
      'This source can\'t be cast — try another source.';

  @override
  String get rewind10Seconds => 'Rewind 10 seconds';

  @override
  String get forward10Seconds => 'Forward 10 seconds';

  @override
  String get stopCasting => 'Stop casting';

  @override
  String get usingTheBuiltInPlayerForThisSource =>
      'Using the built-in player for this source.';

  @override
  String get closeVideo => 'Close video?';

  @override
  String get areYouSureYouWantToCloseTheVideo =>
      'Are you sure you want to close the video?';

  @override
  String get downloadInSettings => 'Download in Settings';

  @override
  String get getTheAnime4KShaders06MBThenTurnItOn =>
      'Get the Anime4K shaders (~0.6 MB), then turn it on';

  @override
  String get gpuTIER => 'GPU TIER';

  @override
  String get endOfEpisode => 'End of episode';

  @override
  String get closeAppWhenTimerEnds => 'Close app when timer ends';

  @override
  String get exitTheAppToSaveBattery => 'Exit the app to save battery';

  @override
  String get playNow => 'Play now';

  @override
  String get skipRecap => 'Skip recap';

  @override
  String get unlockControls => 'Unlock controls';

  @override
  String get tapToUnlock => 'Tap to unlock';

  @override
  String get subtitleDelay => 'Subtitle delay';

  @override
  String get audioDelay => 'Audio delay';

  @override
  String get androidPlayer => 'Android Player';

  @override
  String get androidPlayerUnavailable => 'Android Player could not start';

  @override
  String get audioNormalization => 'Audio normalization';

  @override
  String get searchSubtitlesOnline => 'Search subtitles online';

  @override
  String get loadFromFile => 'Load from file…';

  @override
  String get translateSubtitles => 'Translate subtitles…';

  @override
  String get language => 'Language:';

  @override
  String get movieOrShowTitle => 'Movie or show title';

  @override
  String get theQuickBrownFox => 'The quick brown fox';

  @override
  String get seekBar => 'Seek bar';

  @override
  String get autoScrollSettings => 'Auto-scroll settings';

  @override
  String get autoScroll => 'Auto-scroll';

  @override
  String get touchThePageToPauseItPicksUpAgainWhenYouLetGo =>
      'Touch the page to pause — it picks up again when you let go.';

  @override
  String get floatingButton => 'Floating button';

  @override
  String get nextChapter => 'Next chapter';

  @override
  String get orKeepPulling => 'or keep pulling';

  @override
  String get thatSTheLastChapter => 'That\'s the last chapter.';

  @override
  String get readerSettings => 'Reader settings';

  @override
  String get noOtherChaptersLoadedYet => 'No other chapters loaded yet';

  @override
  String get chapters => 'Chapters';

  @override
  String get direction => 'Direction';

  @override
  String get autoWebtoonMode => 'Auto webtoon mode';

  @override
  String get pullToChangeChapter => 'Pull to change chapter';

  @override
  String get volumeKeysTurnPages => 'Volume keys turn pages';

  @override
  String get invertVolumeKeys => 'Invert volume keys';

  @override
  String get brightness => 'Brightness';

  @override
  String get previousChapter => 'Previous chapter';

  @override
  String get thisTitle => 'This title';

  @override
  String get nextChapter2 => 'Next chapter →';

  @override
  String get textSize => 'Text size';

  @override
  String get appliesStraightAway => 'Applies straight away';

  @override
  String get left => 'Left';

  @override
  String get justify => 'Justify';

  @override
  String get ltr => 'LTR';

  @override
  String get rtl => 'RTL';

  @override
  String get letterSpacing => 'Letter spacing';

  @override
  String get wordSpacing => 'Word spacing';

  @override
  String get alignment => 'Alignment';

  @override
  String get a => 'A';

  @override
  String get searchEpisodes => 'Search episodes';

  @override
  String get titleOrEpisodeNumber => 'Title or episode number';

  @override
  String get failedToLoadThisTitle => 'Failed to load this title';

  @override
  String get offlineTitle => 'You\'re offline';

  @override
  String get offlineBody => 'Check your connection and try again.';

  @override
  String get backOnline => 'Back online';

  @override
  String get noInternet => 'No internet connection';

  @override
  String get changeStatus => 'Change status';

  @override
  String get tracking => 'Tracking';

  @override
  String get noEpisodesAvailableFromThisSource =>
      'No episodes available from this source';

  @override
  String get episodesNotYetAired => 'Episodes not yet aired — check back later';

  @override
  String get noEpisodesMatchYourSearch => 'No episodes match your search';

  @override
  String get everyChapterIsAlreadyDownloaded =>
      'Every chapter is already downloaded';

  @override
  String get downloadChapters => 'Download chapters';

  @override
  String get thisWillTakeAWhileAndUseALotOfStorage =>
      'This will take a while and use a lot of storage';

  @override
  String get findEpisode => 'Find episode';

  @override
  String get findChapter => 'Find chapter';

  @override
  String get refreshChapters => 'Refresh chapters';

  @override
  String get refreshEpisodes => 'Refresh episodes';

  @override
  String get reverseList => 'Reverse list';

  @override
  String get seasons => 'Seasons';

  @override
  String get goToEpisode => 'Go to episode';

  @override
  String get episodeNumber => 'Episode number';

  @override
  String get cancelDownload => 'Cancel download';

  @override
  String get downloaded => 'Downloaded';

  @override
  String get downloadChapter => 'Download chapter';

  @override
  String get deleteDownload => 'Delete download';

  @override
  String get resumeDownload => 'Resume download';

  @override
  String get status => 'Status';

  @override
  String get year => 'Year';

  @override
  String get studio => 'Studio';

  @override
  String get genres => 'Genres';

  @override
  String get synopsis => 'Synopsis';

  @override
  String get readMore => 'Read more';

  @override
  String get downloadChooseServer => 'Download · choose server';

  @override
  String get noDownloadSourcesFound => 'No download sources found';

  @override
  String get audio => 'Audio';

  @override
  String get noEpisodesMatch => 'No episodes match';

  @override
  String get selectEpisodes => 'Select episodes';

  @override
  String get startFrom => 'Start from';

  @override
  String get jumpToEpisode2 => 'Jump to episode';

  @override
  String get downloadEpisodes => 'Download episodes';

  @override
  String get noEpisodes => 'No episodes';

  @override
  String get dub2 => 'dub';

  @override
  String get autoBestAvailable => 'Auto · best available';

  @override
  String get linksReloaded => 'Links reloaded';

  @override
  String get noSourcesFoundForThisEpisode =>
      'No sources found for this episode';

  @override
  String get starring => 'Starring';

  @override
  String get creators => 'Creators';

  @override
  String get notify => 'Notify';

  @override
  String get stopAlerts => 'Stop alerts';

  @override
  String get trackedEditStatusScoreProgress =>
      'Tracked — edit status, score & progress';

  @override
  String get openSourceSite => 'Open source site';

  @override
  String get signInToSource => 'Sign in';

  @override
  String get welcomeBack => 'Welcome back';

  @override
  String get signInToSyncYourListAcrossDevices =>
      'Sign in to sync your list across devices.';

  @override
  String get logIn => 'Log in';

  @override
  String get passwordMustBeAtLeast8Characters =>
      'Password must be at least 8 characters';

  @override
  String get createAccount => 'Create account';

  @override
  String get saveYourListAndContinueWatchingAnywhere =>
      'Save your list and continue watching anywhere.';

  @override
  String get notSignedIn => 'Not signed in';

  @override
  String get noAccountConnected => 'No account connected';

  @override
  String get haveTheApp => 'Have the app?';

  @override
  String get noApp => 'No app?';

  @override
  String get resetPassword => 'Reset password';

  @override
  String get youExampleCom => 'you@example.com';

  @override
  String get sendLink => 'Send link';

  @override
  String get email => 'Email';

  @override
  String get password => 'Password';

  @override
  String get forgotPassword => 'Forgot password?';

  @override
  String get name => 'Name';

  @override
  String get password8Characters => 'Password (8+ characters)';

  @override
  String get editName => 'Edit name';

  @override
  String get yourName => 'Your name';

  @override
  String get couldnTUpdateYourName => 'Couldn\'t update your name';

  @override
  String get pairATV => 'Pair a TV';

  @override
  String get addPhoto => 'Add photo';

  @override
  String get backUpBeforeLoggingOut => 'Back up before logging out?';

  @override
  String get logOutAnyway => 'Log out anyway';

  @override
  String get reconnect => 'Reconnect';

  @override
  String get signInWithYourPhone => 'Sign in with your phone';

  @override
  String get signingIn => 'Signing in…';

  @override
  String get getANewCode => 'Get a new code';

  @override
  String get sendTrackers => 'Send trackers';

  @override
  String get chooseTrackersToSend => 'Choose trackers to send';

  @override
  String get sendToTV => 'Send to TV';

  @override
  String get signInToYourAccountFirstNthenPairYourTV =>
      'Sign in to your account first,\\nthen pair your TV.';

  @override
  String get enterTheCodeFromYourTV => 'Enter the code from your TV';

  @override
  String get abcd2345 => 'ABCD 2345';

  @override
  String get thisTVWillSignIntoYourAccountYouCanSignItOutLater =>
      'This TV will sign into your account. You can sign it out later.';

  @override
  String get alsoSendYourTrackersAniListMyAnimeListSimkl =>
      'Also send your trackers (AniList, MyAnimeList, Simkl)';

  @override
  String get yourTVIsSignedIn => 'Your TV is signed in';

  @override
  String get itShouldSwitchToYourAccountInAMoment =>
      'It should switch to your account in a moment.';

  @override
  String get backedUpToCloud => 'Backed up to cloud';

  @override
  String get couldnTSaveTheBackupFileStoragePermissionMayBeNeeded =>
      'Couldn\'t save the backup file — storage permission may be needed.';

  @override
  String get noCloudBackupFound => 'No cloud backup found';

  @override
  String get thatFileIsnTAValidBackup => 'That file isn\'t a valid backup.';

  @override
  String get pickABackup => 'Pick a backup';

  @override
  String get couldnTReadThatBackupFile => 'Couldn\'t read that backup file.';

  @override
  String get restoreComplete => 'Restore complete';

  @override
  String get saveToAFile => 'Save to a file';

  @override
  String get saveABackupFileToYourDownloadsFolder =>
      'Save a backup file to your Downloads folder';

  @override
  String get backUpToCloud => 'Back up to cloud';

  @override
  String get saveACopyToYourAccountNeedsSignIn =>
      'Save a copy to your account · needs sign-in';

  @override
  String get restoreFromAFile => 'Restore from a file';

  @override
  String get pickABackupFileYouSavedEarlier =>
      'Pick a backup file you saved earlier';

  @override
  String get restoreFromCloud => 'Restore from cloud';

  @override
  String get bringBackYourLatestCloudBackup =>
      'Bring back your latest cloud backup';

  @override
  String get episodesYouDownloadAppearHere =>
      'Episodes you download appear here';

  @override
  String get deleteAllEpisodes => 'Delete all episodes';

  @override
  String get deleteAllDownloads => 'Delete all downloads?';

  @override
  String get deleteAll => 'Delete all';

  @override
  String get changeDownloadFolder => 'Change download folder';

  @override
  String get savingTo => 'Saving to';

  @override
  String get needsAFileManagerAppOnTheTV =>
      'Needs a file-manager app on the TV';

  @override
  String get downloadLocation => 'Download location';

  @override
  String get novelChaptersYouDownloadAppearHere =>
      'Novel chapters you download appear here';

  @override
  String get stopDownloading => 'Stop downloading?';

  @override
  String get keepGoing => 'Keep going';

  @override
  String get stopAll => 'Stop all';

  @override
  String get searchDownloads => 'Search downloads';

  @override
  String get deleteAllChapters => 'Delete all chapters';

  @override
  String get deleteAllChapters2 => 'Delete all chapters?';

  @override
  String get chapter => 'Chapter';

  @override
  String get downloadSettings => 'Download settings';

  @override
  String get parallelDownloads => 'Parallel downloads';

  @override
  String get connectionsPerDownload => 'Connections per download';

  @override
  String get novels => 'Novels';

  @override
  String get noDownloadsMatchYourSearch => 'No downloads match your search';

  @override
  String get collapseAll => 'Collapse all';

  @override
  String get requestedControl => 'Requested control';

  @override
  String get noParticipantsYet => 'No participants yet';

  @override
  String get guest => 'Guest';

  @override
  String get wantsControl => 'Wants control';

  @override
  String get giveControl => 'Give control';

  @override
  String get hostControlsPlayback => 'Host controls playback';

  @override
  String get requestControl => 'Request control';

  @override
  String get inviteCopied => 'Invite copied';

  @override
  String get roomChat => 'Room Chat';

  @override
  String get noMessagesYet => 'No messages yet';

  @override
  String get message => 'Message…';

  @override
  String get invite => 'Invite';

  @override
  String get watchTogether => 'Watch Together';

  @override
  String get createARoom => 'Create a room';

  @override
  String get joinWithACode => 'Join with a code';

  @override
  String get roomNotFound => 'Room not found';

  @override
  String get enterRoomCode => 'Enter room code';

  @override
  String get eGABC234 => 'e.g. ABC234';

  @override
  String get hostIsChoosing => 'Host is choosing…';

  @override
  String get youLlStartWatchingAutomaticallyWhenTheHostPlaysSomething =>
      'You\'ll start watching automatically when the host plays something.';

  @override
  String get participants => 'Participants';

  @override
  String get signInToUseWatchParty => 'Sign in to use Watch Party';

  @override
  String get youReAlreadyInAParty => 'You\'re already in a party';

  @override
  String get watchTogether2 => 'Watch together';

  @override
  String get createAPartyAndInviteFriendsOrJoinAnExistingOneWithACode =>
      'Create a party and invite friends, or join an existing one with a code.';

  @override
  String get aniyomiIsnTAvailableOnThisDevice =>
      'Aniyomi isn\'t available on this device.';

  @override
  String get installed => 'Installed';

  @override
  String get repositories => 'Repositories';

  @override
  String get languages => 'Languages';

  @override
  String get addAniyomiRepo => 'Add Aniyomi repo';

  @override
  String get noAniyomiSourcesInstalled => 'No Aniyomi sources installed.';

  @override
  String get removeRepo => 'Remove repo?';

  @override
  String get noAniyomiReposAddedYetNPressAddAniyomiRepoToAddOne =>
      'No Aniyomi repos added yet.\\nPress \"Add Aniyomi repo\" to add one.';

  @override
  String get addRepository => 'Add repository';

  @override
  String get searchNovelSources => 'Search novel sources';

  @override
  String get noSourcesInstalledYet => 'No sources installed yet.';

  @override
  String get addNovelRepo => 'Add novel repo';

  @override
  String get removeRepository => 'Remove repository';

  @override
  String get noSourcesInThisRepo => 'No sources in this repo.';

  @override
  String get addRepo => 'Add repo';

  @override
  String get noProvidersInstalled => 'No providers installed.';

  @override
  String get noSourcesInThisRepoYet => 'No sources in this repo yet.';

  @override
  String get leaveBlankToUseTheRepoSOwnName =>
      'Leave blank to use the repo\'s own name';

  @override
  String get addCloudStreamRepo => 'Add CloudStream repo';

  @override
  String get noCloudStreamSourcesInstalled =>
      'No CloudStream sources installed.';

  @override
  String get cloudstream => 'cloudstream';

  @override
  String get sourceSettings => 'Source settings';

  @override
  String get otherSettings => 'Other settings';

  @override
  String get otherSettingsSubtitle =>
      'This source has settings we can\'t show here yet';

  @override
  String get sourceDomain => 'Source domain';

  @override
  String get sourceDomainHint => 'Leave blank to use the source\'s own domain.';

  @override
  String resetSourceDataConfirm(String name) {
    return 'Reset $name\'s saved data? This clears its saved settings, login and cookies. Your list, history and downloads stay untouched.';
  }

  @override
  String get removeRepository2 => 'Remove repository?';

  @override
  String get removeThisRepositoryAndItsSources =>
      'Remove this repository and its sources?';

  @override
  String get removed => 'Removed';

  @override
  String get alreadyUpToDate => 'Already up to date';

  @override
  String get removeRepo2 => 'Remove repo';

  @override
  String get noInstallableSourcesFoundInThisRepo =>
      'No installable sources found in this repo.';

  @override
  String get thisRemovesTheSourceFromYourInstalledList =>
      'This removes the source from your installed list.';

  @override
  String get addCSRepo => 'Add CS repo';

  @override
  String get cloudstreamIsnTAvailableOnThisDevice =>
      'CloudStream isn\'t available on this device.';

  @override
  String get checkUpdates => 'Check updates';

  @override
  String get pasteACloudStreamRepositoryURL =>
      'Paste a CloudStream repository URL.';

  @override
  String get reTest => 'Re-test';

  @override
  String get noEnabledSourcesToTest => 'No enabled sources to test.';

  @override
  String get notSearched => 'Not searched';

  @override
  String get thisSourceHasNoSettings => 'This source has no settings';

  @override
  String get resetToDefaults => 'Reset to defaults';

  @override
  String get providerSettings => 'Provider settings';

  @override
  String get openThisSourceSOwnSettingsEGServerLanguage =>
      'Open this source\'s own settings (e.g. server, language)';

  @override
  String get theProviderWillBeRemovedFromYourInstalledSources =>
      'The provider will be removed from your installed sources.';

  @override
  String get addMihonRepo => 'Add Mihon repo';

  @override
  String get addTsundokuRepo => 'Add Tsundoku repo';

  @override
  String get addIReaderRepo => 'Add IReader repo';

  @override
  String get noTsundokuReposAddedYetNTapAddTsundokuRepoToAddOne =>
      'No Tsundoku repos added yet.\\nTap \"Add Tsundoku repo\" to add one.';

  @override
  String get noIReaderReposAddedYetNTapAddIReaderRepoToAddOne =>
      'No IReader repos added yet.\\nTap \"Add IReader repo\" to add one.';

  @override
  String get noMihonReposAddedYetNTapAddMihonRepoToAddOne =>
      'No Mihon repos added yet.\\nTap \"Add Mihon repo\" to add one.';

  @override
  String get n1Update => '1 update';

  @override
  String get noExtensionsFoundInThisRepo => 'No extensions found in this repo.';

  @override
  String get thisRemovesTheExtensionFromYourInstalledSources =>
      'This removes the extension from your installed sources.';

  @override
  String get noMihonSourcesInstalled => 'No Mihon sources installed.';

  @override
  String get noTsundokuSourcesInstalled => 'No Tsundoku sources installed.';

  @override
  String get noIReaderSourcesInstalled => 'No IReader sources installed.';

  @override
  String get noAniyomiReposAddedYetNTapAddAniyomiRepoToAddOne =>
      'No Aniyomi repos added yet.\\nTap \"Add Aniyomi repo\" to add one.';

  @override
  String get clearAll => 'Clear all';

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
  String get nothingWatchedYet => 'Nothing watched yet';

  @override
  String get nothingReadYet => 'Nothing read yet';

  @override
  String get checkingForNewEpisodes => 'Checking for new episodes…';

  @override
  String get checkNow => 'Check now';

  @override
  String get turnOff => 'Turn off';

  @override
  String get joinBetaUpdates => 'Join beta updates?';

  @override
  String get joinBeta => 'Join beta';

  @override
  String get whatSNew => 'What\'s new';

  @override
  String get categories => 'Categories';

  @override
  String get moviesSeries2 => 'Movies/Series';

  @override
  String get longPressASourceToPinItToTheTop =>
      'Long-press a source to pin it to the top';

  @override
  String get searchSources => 'Search sources';

  @override
  String get justLook => 'Just look';

  @override
  String get moveProgressHere => 'Move progress here';

  @override
  String get newAniListList => 'New AniList list';

  @override
  String get rewatchingFavourites => 'Rewatching, Favourites, …';

  @override
  String get anilistCustomLists => 'AniList custom lists';

  @override
  String get savedToYourAniListAccount => 'Saved to your AniList account';

  @override
  String get newList => 'New list';

  @override
  String get createsItOnAniList => 'Creates it on AniList';

  @override
  String get yourTrackersDisagree => 'Your trackers disagree';

  @override
  String get applyingSetsThemAllToTheNumberBelow =>
      'Applying sets them all to the number below.';

  @override
  String get wrongTitleChangeMatch => 'Wrong title?  Change match';

  @override
  String get searchTheCorrectTitle => 'Search the correct title…';

  @override
  String get noMatchesFound => 'No matches found';

  @override
  String get removeFromMyList => 'Remove from My List';

  @override
  String get details => 'Details';

  @override
  String get noDescriptionAvailable => 'No description available.';

  @override
  String get playWith => 'Play with…';

  @override
  String get playMirror => 'Play mirror';

  @override
  String get chooseLinkFirst => 'Choose link before playing';

  @override
  String get chooseLinkFirstSubtitle =>
      'Show the link list every time you play an episode';

  @override
  String get chooseTheSourceBeforeItStarts =>
      'Choose the source before it starts';

  @override
  String get reloadLinks => 'Reload links';

  @override
  String get fetchFreshStreamsIfPlaybackKeepsFailing =>
      'Fetch fresh streams if playback keeps failing';

  @override
  String get alsoUpdatesYourConnectedTrackers =>
      'Also updates your connected trackers';

  @override
  String get markThisAndAllAboveAsWatched =>
      'Mark this and all above as watched';

  @override
  String get playThisEpisodeWith => 'Play this episode with';

  @override
  String get builtInPlayer => 'Built-in player';

  @override
  String get mpvPlayer => 'mpv';

  @override
  String get otherApps => 'Other apps';

  @override
  String get seeAll2 => 'See All';

  @override
  String get webView => 'WebView';

  @override
  String get openInBrowser => 'Open in browser';

  @override
  String get markAsRead => 'Mark as read';

  @override
  String get copyLink => 'Copy link';

  @override
  String get removeTracking => 'Remove tracking';

  @override
  String get noTrackersConnectedNConnectOneInSettingsConnections =>
      'No trackers connected.\\nConnect one in Settings → Connections.';

  @override
  String get syncAllAtOnce => 'Sync all at once';

  @override
  String get addTracking => 'Add tracking';

  @override
  String get addToYourList => 'Add to your list';

  @override
  String get removeFromList => 'Remove from list';

  @override
  String get customLists => 'Custom lists';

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
  String get notInAny => 'Not in any';

  @override
  String get status2 => 'STATUS';

  @override
  String get applyChanges => 'Apply changes';

  @override
  String get navigationBar => 'Navigation bar';

  @override
  String get navigationBarSubtitle => 'Which tabs show, and their order';

  @override
  String get navDockBehavior => 'Dock behavior';

  @override
  String get keepDockExpanded => 'Keep dock expanded';

  @override
  String get keepDockExpandedSubtitle =>
      'Keep the labels visible while scrolling';

  @override
  String connectedCount(int count) {
    return '$count connected';
  }

  @override
  String get syncLibraryAlreadySynced =>
      'Your library is already synced to this account.';

  @override
  String syncLibraryPushed(int history, int list) {
    return 'Synced $history history + $list list items to your account.';
  }

  @override
  String navTabsOnBar(int count, int max) {
    return 'On the bar · $count/$max';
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
  String get navTabsNotShown => 'Not shown';

  @override
  String get navTabsEveryTabOnBar => 'Every tab is on the bar.';

  @override
  String get searchMovesToHomeInZMode =>
      'Search moves to the top of Home in Z Mode.';

  @override
  String navTabsHelp(int minTabs, int maxTabs) {
    return 'Drag to reorder. $minTabs–$maxTabs tabs fit on the bar, with the mode switcher taking the middle slot.\n\nProfile is pinned because it is the only way into Settings — hiding it would leave no way back to this screen. Schedule only appears in Streaming mode; there is no airing schedule to show while you are reading.';
  }

  @override
  String get navTabsStreamingOnly => 'Streaming only';

  @override
  String get navTabsRemove => 'Remove';

  @override
  String navTabsKeepMinTabs(int min) {
    return 'Keep at least $min tabs';
  }

  @override
  String get navTabsAdd => 'Add';

  @override
  String get navTabsBarFull => 'The bar is full';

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
    return 'Added — $count CloudStream source(s) available';
  }

  @override
  String failedToAddRepository(String error) {
    return 'Failed to add repository: $error';
  }

  @override
  String get repositoryUrlLabel => 'Repository URL';

  @override
  String noResultsFor(String query) {
    return 'No results for \"$query\"';
  }

  @override
  String get yourSavedTitles => 'Your saved titles';

  @override
  String myListPlusTrackers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'trackers',
      one: 'tracker',
    );
    return 'My List + $count $_temp0';
  }

  @override
  String get sort => 'Sort';

  @override
  String get shuffle => 'Shuffle';

  @override
  String get giveItAName => 'Give it a name';

  @override
  String get youAlreadyHaveThatOne => 'You already have that one';

  @override
  String get thatNameIsTaken => 'That name is taken';

  @override
  String get notConnected => 'Not connected';

  @override
  String connectedWithViewer(String name) {
    return 'Connected · $name';
  }

  @override
  String get allTypes => 'All types';

  @override
  String get nothingHereInThisFilter => 'Nothing here in this filter';

  @override
  String get noMangaHereInThisFilter => 'No manga here in this filter';

  @override
  String get noNovelsHereInThisFilter => 'No novels here in this filter';

  @override
  String get mangaYouAddAppearHere => 'Manga you add appear here';

  @override
  String get novelsYouAddAppearHere => 'Novels you add appear here';

  @override
  String get relations => 'Relations';

  @override
  String get overview => 'Overview';

  @override
  String get director => 'Director';

  @override
  String get writer => 'Writer';

  @override
  String get characters => 'Characters';

  @override
  String get noCastInformation => 'No cast information';

  @override
  String get noRelatedTitles => 'No related titles';

  @override
  String get markedAsWatched => 'Marked as watched';

  @override
  String get markedUnwatched => 'Marked unwatched';

  @override
  String markedEpisodesAsWatched(int count) {
    return 'Marked $count episodes as watched';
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
    return 'Download $count chapters?';
  }

  @override
  String get cachedSourceJsFiles => 'Cached source .js files';

  @override
  String disconnectTrackerQuestion(String name) {
    return 'Disconnect $name?';
  }

  @override
  String trackerDisconnectBody(String name) {
    return 'Auto-sync will stop. Your $name account is not changed — you can reconnect anytime.';
  }

  @override
  String connectedAs(String name) {
    return 'Connected as $name';
  }

  @override
  String trackerConnectionCanceled(String name) {
    return '$name connection canceled';
  }

  @override
  String connectTracker(String name) {
    return 'Connect $name';
  }

  @override
  String get connectingEllipsis => 'Connecting…';

  @override
  String updateTrackerAsYouWatch(String name) {
    return 'Update $name as you watch';
  }

  @override
  String findingTitle(String title) {
    return 'Finding \"$title\"…';
  }

  @override
  String titleIsntOnThisSource(String title) {
    return '\"$title\" isn\'t on this source';
  }

  @override
  String couldntOpenTitle(String title) {
    return 'Couldn\'t open \"$title\"';
  }

  @override
  String get noWebPageForThisSource => 'No web page for this source';

  @override
  String get couldNotOpenSourceSite => 'Could not open the source site';

  @override
  String notificationsOffFor(String title) {
    return 'Notifications off for \"$title\"';
  }

  @override
  String youllBeNotifiedOfNewEpisodesFor(String title) {
    return 'You\'ll be notified of new episodes of \"$title\"';
  }

  @override
  String youllBeNotifiedOfNewChaptersFor(String title) {
    return 'You\'ll be notified of new chapters of \"$title\"';
  }

  @override
  String get external => 'External';

  @override
  String episodeLabel(int number) {
    return 'Episode $number';
  }

  @override
  String downloadSeasonEpisode(int season, int episode) {
    return 'Download S$season:E$episode';
  }

  @override
  String downloadEpisodeLabel(int episode) {
    return 'Download E$episode';
  }

  @override
  String get continueLabel => 'Continue';

  @override
  String continueEpisode(int episode) {
    return 'Continue E$episode';
  }

  @override
  String get noEpisodesToDownload => 'No episodes to download';

  @override
  String get addedToDownloads => 'Added to downloads';

  @override
  String downloadingNEpisodes(int count) {
    return 'Downloading $count episodes';
  }

  @override
  String get addToMyList => 'Add to My List';

  @override
  String get notifyOnNewChapters => 'Notify on new chapters';

  @override
  String get notifyOnNewEpisodes => 'Notify on new episodes';

  @override
  String get allowNotificationsForAlerts =>
      'Allow notifications in Android settings to receive alerts.';

  @override
  String get syncStatusScoreProgress => 'Sync status, score & progress';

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
      'This source needs special headers your external player can\'t send — using the built-in player.';

  @override
  String timerMinutes(int count) {
    return '$count minutes';
  }

  @override
  String couldNotLoadSubtitle(String error) {
    return 'Could not load subtitle: $error';
  }

  @override
  String get speed => 'Speed';

  @override
  String get styledSubtitlesLibassSubtitle =>
      'Real .ass styling — signs, karaoke. Reopen episode to apply.';

  @override
  String couldntDownloadFile(String file) {
    return 'Couldn\'t download $file';
  }

  @override
  String get audioNormalizationSubtitle =>
      'Evens out the volume — boosts quiet dialogue, tames loud scenes';

  @override
  String get playbackSpeed => 'Playback Speed';

  @override
  String get quality => 'Quality';

  @override
  String get sources => 'Sources';

  @override
  String get normalSpeed => 'Normal';

  @override
  String get subtitles => 'Subtitles';

  @override
  String preferredLanguageColon(String name) {
    return 'Preferred language: $name';
  }

  @override
  String nextCount(int count) {
    return 'Next $count';
  }

  @override
  String allCount(int count) {
    return 'All $count';
  }

  @override
  String notSavedCount(int count) {
    return '$count not saved';
  }

  @override
  String get airsIn => 'airs in ';

  @override
  String get selectAll => 'Select all';

  @override
  String get best => 'Best';

  @override
  String get direct => 'Direct';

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
      'This runs one chapter at a time and can take a long while. You can stop it from Downloads.';

  @override
  String queuedChapters(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count chapters',
      one: '1 chapter',
    );
    return 'Queued $_temp0';
  }

  @override
  String seasonNumber(int number) {
    return 'Season $number';
  }

  @override
  String get listView => 'List view';

  @override
  String get gridView => 'Grid view';

  @override
  String get refreshingChapters => 'Refreshing chapters…';

  @override
  String get refreshingEpisodes => 'Refreshing episodes…';

  @override
  String chapterLabel(int number) {
    return 'Chapter $number';
  }

  @override
  String get continueBadge => 'CONTINUE';

  @override
  String get fillerBadge => 'FILLER';

  @override
  String get downloadUnsupported => 'Download unsupported';

  @override
  String get retryDownload => 'Retry download';

  @override
  String get downloadEpisode => 'Download episode';

  @override
  String get pauseDownload => 'Pause download';

  @override
  String fromEpisode(int episode) {
    return 'From E$episode';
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
    return 'Search: $query';
  }

  @override
  String decoderColon(String label) {
    return 'Decoder · $label';
  }

  @override
  String get megaSkipDuration => 'MegaSkip duration';

  @override
  String get settingsTooltip => 'Settings';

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
  String get sourceTimedOut => 'Timed out';

  @override
  String get blockedByTheSite => 'Blocked by the site';

  @override
  String get sourceCouldntBeReached => 'Couldn\'t be reached';

  @override
  String get thatSourceCouldNotBeReached => 'That source could not be reached';

  @override
  String get noSourceCouldBeReached => 'No source could be reached';

  @override
  String andNMore(int count) {
    return 'and $count more';
  }

  @override
  String get tryClearingYourFiltersOrSearchDifferentTitle =>
      'Try clearing your filters or searching a different title.';

  @override
  String noModeSourcesYet(String mode) {
    return 'No $mode sources yet';
  }

  @override
  String get browseRepositories => 'Browse repositories';

  @override
  String filteredSource(String source) {
    return 'Filtered · $source';
  }

  @override
  String get turnAllOn => 'Turn all on';

  @override
  String get sortUpper => 'SORT';

  @override
  String get typeUpper => 'TYPE';

  @override
  String get audioUpper => 'AUDIO';

  @override
  String get genreUpper => 'GENRE';

  @override
  String get searchGroupMyLibrary => 'My library';

  @override
  String get searchGroupOffline => 'Offline';

  @override
  String get genreMatchAny => 'Any of these';

  @override
  String get genreMatchAll => 'All of these';

  @override
  String get filterPresets => 'Presets';

  @override
  String get saveFilterPreset => 'Save preset';

  @override
  String get presetName => 'Preset name';

  @override
  String get movieLabel => 'Movie';

  @override
  String get speakTheTitle => 'Speak the title';

  @override
  String get signedIn => 'Signed in';

  @override
  String get syncYourListNav => 'Sync your list';

  @override
  String get sourceNavLabel => 'SOURCE';

  @override
  String get activeSourceHint => 'current';

  @override
  String clearKindHistoryTitle(String kind) {
    return 'Clear $kind history?';
  }

  @override
  String clearKindHistoryBody(String noun, String kind) {
    return 'This removes every $noun from your $kind history. Your other history, list and downloads are untouched.';
  }

  @override
  String get showsYouWatchWillAppearHere =>
      'Shows you watch will appear here so you can pick up where you left off.';

  @override
  String get mangaYouReadWillAppearHere =>
      'Manga you read will appear here so you can pick up where you left off.';

  @override
  String get novelsYouReadWillAppearHere =>
      'Novels you read will appear here so you can pick up where you left off.';

  @override
  String episodeWatchedPct(int number, int percent) {
    return 'Episode $number · $percent% watched';
  }

  @override
  String percentWatched(int percent) {
    return '$percent% watched';
  }

  @override
  String addSourceFromProvidersHint(String content) {
    return 'Add a source from Providers and your $content will show up here.';
  }

  @override
  String continueDotEpisode(int episode) {
    return 'Continue · E$episode';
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
  String get logOutQuestion => 'Log out?';

  @override
  String get contentShows => 'shows';

  @override
  String get contentManga => 'manga';

  @override
  String get contentNovels => 'novels';

  @override
  String get historyKindWatch => 'watch';

  @override
  String get historyKindManga => 'manga';

  @override
  String get historyKindNovel => 'novel';

  @override
  String get historyNounShow => 'show';

  @override
  String get historyNounMangaItem => 'manga';

  @override
  String get historyNounNovelItem => 'novel';

  @override
  String get qualityAndAudio => 'Quality & audio';

  @override
  String get sectionPlayer => 'Player';

  @override
  String get sectionGestures => 'Gestures';

  @override
  String get sectionCache => 'Cache';

  @override
  String get gestures => 'Gestures';

  @override
  String get cache => 'Cache';

  @override
  String get social => 'Social';

  @override
  String get appSection => 'App';

  @override
  String get team => 'Team';

  @override
  String get communityContributors => 'Community Contributors';

  @override
  String get accentColour => 'Accent colour';

  @override
  String get display => 'Display';

  @override
  String get appIcon => 'App icon';

  @override
  String get splashStyle => 'Splash';

  @override
  String get splashStyleBlurb => 'What plays while the app starts up.';

  @override
  String get currentLocation => 'Current location';

  @override
  String get availableDrives => 'Available drives';

  @override
  String get dataSection => 'Data';

  @override
  String get modeLabel => 'Mode';

  @override
  String get tapAZoneToChangeIt => 'Tap a zone to change it';

  @override
  String get supportTitle => 'Support';

  @override
  String enjoyingApp(String appName) {
    return 'Enjoying $appName?';
  }

  @override
  String donateBlurb(String appName) {
    return '$appName is free and ad-free. If it\'s earned a spot on your home screen, a small tip keeps it growing — new features, fixes and faster updates. Every bit genuinely helps. Thank you! ♥';
  }

  @override
  String get upiIdCopied => 'UPI ID copied';

  @override
  String get upiIndia => 'UPI · India';

  @override
  String get askBeforeJumpingSubtitle =>
      'Opening something other than where you left off offers to look without moving your progress';

  @override
  String get autoTrackSubtitle =>
      'Update AniList, MyAnimeList and Simkl as you watch. Off still lets you track a title by hand';

  @override
  String get closeConfirmationAsk => 'Ask before leaving the player';

  @override
  String get closeConfirmationDirect => 'Exit immediately';

  @override
  String get closeConfirmationDoubleBack => 'Press back twice to exit';

  @override
  String get autoSkipFillerSubtitle =>
      'Jump past filler when going to the next episode (anime only)';

  @override
  String get playTrailersInHDSubtitle =>
      'Up to 1080p when available — falls back to standard if not. Uses more data';

  @override
  String get nativeTvPlayerSubtitle =>
      'Recommended. Turn off only if you prefer the old player';

  @override
  String get softwareAudioSubtitle =>
      'Turn on only if Dolby/DTS audio is silent — may be unstable on some TVs';

  @override
  String get playerInfoOff => 'Off';

  @override
  String playerInfoFieldsCount(int count) {
    return '$count fields (ⓘ button)';
  }

  @override
  String downloadingPercent(int percent) {
    return 'Downloading… $percent%';
  }

  @override
  String get tapToDownloadShaders => 'Tap to download shaders (~0.8 MB)';

  @override
  String get noOtherVideoAppsFound =>
      'No other video apps found. Install MX Player, VLC, mpv, Just Player or Next Player.';

  @override
  String get externalApp => 'External app';

  @override
  String get noSubsResumeSuffix => ' ·  no subs/resume';

  @override
  String get pickWhatShowsOverVideo =>
      'Pick what shows over the video (appears with the controls). Like YouTube\'s \"Stats for nerds\".';

  @override
  String get styledSubtitlesLibassSubtitlePlayback =>
      'Real .ass styling — fonts, positions, karaoke, signs. Only mpv renders it fully; the Android player uses your style settings instead.';

  @override
  String get subtitleStyleSubtitle =>
      'Font, colour, outline, opacity, size, position — with live preview';

  @override
  String get keySavedOnlineSearchEnabled => 'Key saved — online search enabled';

  @override
  String get incognitoModeBlurb =>
      'While on, searches, watch history, tracker scrobbling and Discord presence are paused — nothing is recorded until you turn it off.';

  @override
  String get enableNsfwSourcesBody =>
      'This shows sources marked 18+ in the source list and switcher. Only turn this on if you want adult content.';

  @override
  String get showNsfwAniyomiSourcesBody =>
      'This shows Aniyomi extensions flagged as 18+ in the source list and switcher. Only turn this on if you want adult content.';

  @override
  String get sourcesMarked18Hidden =>
      'Sources marked 18+ stay hidden from the source list and switcher unless this is on.';

  @override
  String get syncProgressAsYouWatch => 'Sync progress as you watch';

  @override
  String get connectionsBlurb =>
      'Sync watch progress and list status to your accounts. Anime syncs to all three; movies and series sync to Simkl.';

  @override
  String get connectDiscord => 'Connect Discord';

  @override
  String get signInSoYourStatusCanShow =>
      'Sign in so your status can show on your profile';

  @override
  String get disconnectDiscordBody =>
      'Rich Presence stops and your token is removed from this device. Your Discord account is not changed — you can reconnect anytime.';

  @override
  String get discordPresenceBlurb =>
      'Shows \"Watching <title> • Episode N\" (and what you\'re browsing) on your Discord profile while the app is open. Uses your Discord login, stored only on this device. Turn off anytime.';

  @override
  String get github => 'GitHub';

  @override
  String get telegram => 'Telegram';

  @override
  String get accentColourBlurb =>
      'The highlight colour used across buttons, chips, progress and selected items.';

  @override
  String get appIconBlurb =>
      'The icon on your home screen. Hutatsu closes when you change it — Android has to swap the launcher entry.';

  @override
  String useTheIcon(String label) {
    return 'Use the $label icon?';
  }

  @override
  String get useTheIconBody =>
      'Hutatsu will close so Android can apply the new icon. Open it again from your home screen afterwards.\n\nIf you have Hutatsu in a folder or dock, you may need to add it again.';

  @override
  String get animRise => 'Rise';

  @override
  String get animRiseDesc => 'Lifts and fades in';

  @override
  String get animFade => 'Fade';

  @override
  String get animFadeDesc => 'Fades in, no movement';

  @override
  String get animZoom => 'Zoom';

  @override
  String get animZoomDesc => 'Scales up as it appears';

  @override
  String get usedInVerticalMode =>
      'Used in vertical mode, where the chapter is one continuous strip.';

  @override
  String get usedWhenPagesTurn =>
      'Used when pages turn left and right. In right-to-left mode the two paging zones swap over.';

  @override
  String get openPullRequestOnGitHub =>
      'Open a pull request on GitHub and your name shows up here automatically.';

  @override
  String get onThisDevice => 'On this device';

  @override
  String get newDownloadsSaveHere =>
      'New downloads save here. Downloads that already finished stay where they were.';

  @override
  String get torrentsOffWifiBlurb =>
      'Off = torrents only run on Wi-Fi (saves mobile data). Streaming a torrent uses a lot of data.';

  @override
  String get everyControlIsOnABar => 'Every control is on a bar.';

  @override
  String get nothingHereMoveControl =>
      'Nothing here — move a control across with Move.';

  @override
  String get playerControlsHelp =>
      'Drag to reorder within a bar. Use Move to send a control somewhere else. Hidden controls are still available in the ⋮ More menu inside the player.\n\nBack, Lock and Settings are fixed in the top bar, and the show title shares that row — the more you put up there, the less room the title has.';

  @override
  String topBarFull(String label) {
    return '$label (full)';
  }

  @override
  String get apiKeyLabel => 'API key';

  @override
  String secondsShort(int count) {
    return '${count}s';
  }

  @override
  String get gotIt => 'Got it';

  @override
  String signInToAction(String action) {
    return 'Sign in to $action';
  }

  @override
  String get cloudBackupFailed =>
      'Cloud backup failed. Check you\'re online — if it keeps failing, the cloud backup store may not be set up yet.';

  @override
  String restoreFailed(String error) {
    return 'Restore failed: $error';
  }

  @override
  String get noBackupFilesOnDevice =>
      'No backup files found on this device. Save one first, or use \"Restore from cloud\".';

  @override
  String get backupScreenBlurb =>
      'Save your sources, list and settings — to a file on your device or to your Hutatsu account. Restoring only adds things back; it never deletes what you already have.';

  @override
  String get includeInTheBackup => 'Include in the backup';

  @override
  String get sourcesAndRepos => 'Sources & repos';

  @override
  String get installedSourcesAndRepoLinks =>
      'Installed sources and their repo links';

  @override
  String get libraryBundle => 'Library';

  @override
  String get myListAndContinueWatching => 'My List and Continue Watching';

  @override
  String get appSettingsBundle => 'App settings';

  @override
  String get notificationsBundle => 'Notifications';

  @override
  String get subscribedShowsAndNotifications =>
      'Subscribed shows and your notifications list';

  @override
  String get playerSubtitlesQualityPreferences =>
      'Player, subtitles, quality and preferences';

  @override
  String lastCloudBackup(String when) {
    return 'Last cloud backup: $when';
  }

  @override
  String get never => 'never';

  @override
  String restoredColon(String names) {
    return 'Restored: $names.';
  }

  @override
  String couldnTReinstall(String failures) {
    return 'Couldn\'t reinstall:\n$failures';
  }

  @override
  String onLatestVersion(String versionSuffix) {
    return 'You\'re on the latest version$versionSuffix.';
  }

  @override
  String get joinBetaUpdatesBody =>
      'You\'ll get pre-release builds early. They can be unstable — if one acts up, just turn this off and you\'ll move back to stable on the next update. You can leave anytime.';

  @override
  String get betaUpdateAvailable => 'Beta update available';

  @override
  String get updateAvailable => 'Update available';

  @override
  String get startingInstaller => 'Starting installer…';

  @override
  String get couldnTOpenInstaller =>
      'Couldn\'t open the installer. Enable \"Install unknown apps\" for Hutatsu in system settings, then try again.';

  @override
  String get downloadFailedCheckConnection =>
      'Download failed — check your connection and try again.';

  @override
  String get libraryIsntSavedReconnect =>
      'Your library isn\'t saved to the cloud yet, so logging out will remove it from this device. Reconnect to back it up first?';

  @override
  String sessionExpiredEnterPassword(String account) {
    return 'Your session expired. Enter your password to reconnect $account and sync your library.';
  }

  @override
  String get yourAccount => 'your account';

  @override
  String get reconnecting => 'Reconnecting…';

  @override
  String get wrongPassword => 'Wrong password';

  @override
  String trackersSynced(String list) {
    return 'Trackers synced: $list';
  }

  @override
  String signInOnDevice(String device) {
    return 'Sign in on $device?';
  }

  @override
  String get thisTV => 'this TV';

  @override
  String get announcements => 'Announcements';

  @override
  String get subscribedShows => 'Subscribed shows';

  @override
  String get noNotificationsYet =>
      'No notifications yet.\nTap the bell on a show to get alerted when a new episode is out.';

  @override
  String get hostBadge => 'HOST';

  @override
  String controlGivenTo(String name) {
    return 'Control given to $name';
  }

  @override
  String get youReTheHost => 'You\'re the host';

  @override
  String couldnTCreateParty(String error) {
    return 'Couldn\'t create party: $error';
  }

  @override
  String get series => 'Series';

  @override
  String get movie => 'Movie';

  @override
  String epWithTime(String episode, String time) {
    return 'Ep $episode · $time';
  }

  @override
  String chooseChapterSemantic(String title, String subtitle) {
    return '$title, $subtitle. Choose chapter';
  }

  @override
  String chapterProgress(int current, int total) {
    return 'Chapter $current / $total';
  }

  @override
  String chapterNumber(int number) {
    return 'Chapter $number';
  }

  @override
  String activeSourceColon(String name) {
    return 'Active source: $name';
  }

  @override
  String settingsSemantic(String name) {
    return '$name, settings';
  }

  @override
  String get enterTheCodeShownOnTV => 'Enter the code shown on your TV.';

  @override
  String get codeNotFoundExpired =>
      'That code wasn\'t found — it may have expired.';

  @override
  String get alsoSendTrackers =>
      'Also send your trackers (AniList, MyAnimeList, Simkl)';

  @override
  String get scrollRowsOrSearch =>
      'Scroll the rows on Home, or tap Search at the bottom.';

  @override
  String get openTitleAndPlay =>
      'Open a title and tap Play. For a series, pick an episode first.';

  @override
  String get switchSourceAtTop =>
      'Tap the source name at the top and switch to another source.';

  @override
  String get tapDownloadForOffline =>
      'On a title, tap Download — watch it later under Downloads.';

  @override
  String get faqSourceNotWorkingQ => 'A source isn\'t working?';

  @override
  String get faqSourceNotWorkingA =>
      'Sources come and go. Switch source from the top, or check Settings → Source health.';

  @override
  String get faqSubOrDubQ => 'Sub or Dub?';

  @override
  String get faqSubOrDubA => 'Use the Sub / Dub toggle on an anime title.';

  @override
  String get faqDownloadsQ => 'Where are my downloads?';

  @override
  String get faqDownloadsA =>
      'Settings → Downloads — watch them offline anytime.';

  @override
  String get resetPasswordBody =>
      'Enter your account email and we\'ll send a link to set a new password.';

  @override
  String get couldnTSignIn => 'Couldn\'t sign in';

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
    return '$count installed';
  }

  @override
  String installedName(String name) {
    return 'Installed $name';
  }

  @override
  String uninstalledName(String name) {
    return 'Uninstalled $name';
  }

  @override
  String removedName(String name) {
    return 'Removed $name';
  }

  @override
  String updatedName(String name) {
    return 'Updated $name';
  }

  @override
  String installFailed(String error) {
    return 'Install failed: $error';
  }

  @override
  String uninstallFailed(String error) {
    return 'Uninstall failed: $error';
  }

  @override
  String removeFailed(String error) {
    return 'Remove failed: $error';
  }

  @override
  String updateFailed(String error) {
    return 'Update failed: $error';
  }

  @override
  String checkFailed(String error) {
    return 'Check failed: $error';
  }

  @override
  String failedToAddRepo(String error) {
    return 'Failed to add repo: $error';
  }

  @override
  String uninstallNameQuestion(String name) {
    return 'Uninstall $name?';
  }

  @override
  String removeNameQuestion(String name) {
    return 'Remove $name?';
  }

  @override
  String updateNameToVersion(String name, String version) {
    return '$name, update to v$version';
  }

  @override
  String updateArrowVersion(String version) {
    return 'Update → v$version';
  }

  @override
  String get repoBaseUrl => 'Repo base URL';

  @override
  String get repoBaseUrlHint => 'https://.../repo';

  @override
  String get pluginIndexUrl => 'Plugin index URL';

  @override
  String get pluginIndexUrlHint => 'https://.../plugins.min.json';

  @override
  String get manifestUrl => 'Manifest URL';

  @override
  String get manifestUrlHint => 'https://.../index.json';

  @override
  String get repoUrl => 'Repo URL';

  @override
  String get repoUrlHint => 'https://.../repo.json';

  @override
  String get repoUrlOrShortcodeHint => 'Repository URL or shortcode';

  @override
  String get customNameOptional => 'Custom name (optional)';

  @override
  String get leaveBlankToUseRepo => 'Leave blank to use the repo';

  @override
  String get alreadyInstalledSourcesStay =>
      'Already-installed sources from this repo stay installed. ';

  @override
  String get alreadyInstalledExtensionsStay =>
      'Already-installed extensions from this repo stay installed. ';

  @override
  String updateAllCount(int count) {
    return 'Update all ($count)';
  }

  @override
  String updatedSourcesCount(int done, String suffix) {
    return 'Updated $done source$suffix';
  }

  @override
  String get slow => 'Slow';

  @override
  String get noResults => 'No results';

  @override
  String get timedOut => 'Timed out';

  @override
  String get blocked => 'Blocked';

  @override
  String get notUsable => 'Not usable';

  @override
  String get openThisSource => 'Open this source';

  @override
  String nameRemovedFromSearch(String name) {
    return '$name removed from search';
  }

  @override
  String connectLabel(String label) {
    return 'Connect $label';
  }

  @override
  String scanToLogInWith(String label) {
    return 'Scan to log in with\n$label in your browser';
  }

  @override
  String get anilist => 'AniList';

  @override
  String get myAnimeList => 'MyAnimeList';

  @override
  String get simkl => 'Simkl';

  @override
  String get code => 'CODE';

  @override
  String get signInToBackUpToCloud => 'back up to the cloud';

  @override
  String get signInToRestoreFromCloud => 'restore from the cloud';

  @override
  String get signInToUseThis => 'use this';

  @override
  String get enabled => 'enabled';

  @override
  String get disabled => 'disabled';

  @override
  String sourcesCount(int count) {
    return '$count sources';
  }

  @override
  String removeRepoSemantic(String name) {
    return '$name, remove repo';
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
    return '$name, $count sources';
  }

  @override
  String repoRefreshSemantic(String name) {
    return '$name, refresh';
  }

  @override
  String repoUpdateAllSemantic(String name, int count) {
    return '$name, update all ($count)';
  }

  @override
  String repoRemoveSemantic(String name) {
    return '$name, remove';
  }

  @override
  String sourceUpdateSemantic(String name) {
    return '$name, update';
  }

  @override
  String sourceUninstallSemantic(String name) {
    return '$name, uninstall';
  }

  @override
  String sourceInstallSemantic(String name) {
    return '$name, install';
  }

  @override
  String sourceSettingsSemantic(String name) {
    return '$name, settings';
  }

  @override
  String sourceRemoveSemantic(String name) {
    return '$name, remove';
  }

  @override
  String sourceEnabledSemantic(String name, String state) {
    return '$name, $state';
  }

  @override
  String titleInstalledCount(String title, int count) {
    return '$title, $count installed';
  }

  @override
  String titleCheckUpdatesSemantic(String title) {
    return '$title, check updates';
  }

  @override
  String titleRemoveRepoSemantic(String title) {
    return '$title, remove repo';
  }

  @override
  String titleApplyUpdatesSemantic(String title, String what) {
    return '$title, apply $what';
  }

  @override
  String get oneUpdate => '1 update';

  @override
  String nUpdates(int count) {
    return '$count updates';
  }

  @override
  String percentRead(int percent) {
    return '$percent% read';
  }

  @override
  String get couldntLoadDownloadOptions => 'Couldn\'t load download options';

  @override
  String selectedEpisodesOfTotal(int selected, int total) {
    return '$selected of $total episodes';
  }

  @override
  String episodeSemantic(int number) {
    return 'Episode $number';
  }

  @override
  String get textColour => 'Text colour';

  @override
  String get textOpacity => 'Text opacity';

  @override
  String get outlineStyle => 'Outline style';

  @override
  String get ownStylingKept =>
      'Subtitles with their own styling keep it while styled subtitles are on';

  @override
  String get outlineColour => 'Outline colour';

  @override
  String get outlineWidth => 'Outline width';

  @override
  String get positionTop => 'Top';

  @override
  String get positionBottom => 'Bottom';

  @override
  String get subtitleSize => 'Size';

  @override
  String get colourWhite => 'White';

  @override
  String get colourYellow => 'Yellow';

  @override
  String get colourGreen => 'Green';

  @override
  String get colourRed => 'Red';

  @override
  String get colourBlack => 'Black';

  @override
  String get tapToDownloadFont => 'Tap to download';

  @override
  String get subtitleOutlineNone => 'None';

  @override
  String get subtitleOutlineSoft => 'Soft shadow';

  @override
  String get subtitleOutlineOutline => 'Outline';

  @override
  String get subtitleOutlineBold => 'Bold outline';

  @override
  String get subtitleOutlineShadow => 'Drop shadow';

  @override
  String get subtitleOutlineGlow => 'Glow';

  @override
  String noSubtitlesFoundFor(String query) {
    return 'No subtitles found for \"$query\".';
  }

  @override
  String searchFailedWithError(String error) {
    return 'Search failed: $error';
  }

  @override
  String downloadFailedWithError(String error) {
    return 'Download failed: $error';
  }

  @override
  String decreaseDelay(String label) {
    return 'Decrease $label';
  }

  @override
  String increaseDelay(String label) {
    return 'Increase $label';
  }

  @override
  String alignedDelay(String offset) {
    return 'Aligned $offset';
  }

  @override
  String get subtitleSyncVoiceCaptured =>
      'Voice captured ✓ — play until the subtitle shows, then tap Subtitle seen. (You can close this sheet meanwhile.)';

  @override
  String get subtitleSyncTextCaptured =>
      'Subtitle captured ✓ — now tap Voice heard when you hear the line.';

  @override
  String get subtitleSyncHint =>
      'Auto-sync: tap when you HEAR a line, then when its SUBTITLE appears.';

  @override
  String get voiceHeard => 'Voice heard';

  @override
  String get subtitleSeen => 'Subtitle seen';

  @override
  String get contrast => 'Contrast';

  @override
  String get saturation => 'Saturation';

  @override
  String get gamma => 'Gamma';

  @override
  String get hue => 'Hue';

  @override
  String get drm => 'DRM';

  @override
  String get sourceFallback => 'Source';

  @override
  String get expandAll => 'Expand all';

  @override
  String downloadedSummary(int count, String size) {
    return '$count downloaded · $size';
  }

  @override
  String ofTotalDownloaded(int done, int total) {
    return '$done of $total';
  }

  @override
  String episodesDownloadedOfTotal(int done, int total) {
    return '$done of $total downloaded';
  }

  @override
  String removeAllEpisodesOfShow(int count, String title) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count episodes',
      one: '1 episode',
    );
    return 'Remove all $_temp0 of \"$title\" from this device?';
  }

  @override
  String get mangaChaptersYouDownloadAppearHere =>
      'Manga chapters you download appear here';

  @override
  String get parallelDownloadsSubtitle =>
      'How many episodes download at the same time. Chapters always download one at a time.';

  @override
  String get connectionsPerDownloadSubtitle =>
      'Segment connections an episode uses, and pages fetched at once in a chapter. Higher = faster, more data at once.';

  @override
  String get savingToYourFolder => 'Saving to your folder…';

  @override
  String get notAvailableOfflineYet => 'Not available offline yet';

  @override
  String get downloadFileGone =>
      'That file is gone — it may have been deleted outside the app';

  @override
  String get downloadQueued => 'Queued';

  @override
  String get downloadPreparing => 'Preparing…';

  @override
  String get downloadFinalizing => 'Processing…';

  @override
  String downloadPausedProgress(int percent) {
    return 'Paused · $percent%';
  }

  @override
  String downloadProgressPercent(int percent) {
    return '$percent%';
  }

  @override
  String downloadProgressPercentOfSize(int percent, String size) {
    return '$percent% of $size';
  }

  @override
  String get downloadCanceled => 'Canceled';

  @override
  String get downloadFailedStatus => 'Failed';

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
  String get mangaDownloads => 'Manga downloads';

  @override
  String get novelDownloads => 'Novel downloads';

  @override
  String get downloadingSection => 'Downloading';

  @override
  String stopAllCount(int count) {
    return 'Stop all ($count)';
  }

  @override
  String clearFailedCount(int count) {
    return 'Clear failed ($count)';
  }

  @override
  String stopDownloadingBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count queued chapters',
      one: '1 queued chapter',
    );
    return 'Cancel $_temp0. Chapters already downloaded are kept.';
  }

  @override
  String clearedFailedCount(int count) {
    return 'Cleared $count failed';
  }

  @override
  String chapterPagesProgress(int done, int total) {
    return '$done/$total pages';
  }

  @override
  String showTitleQueued(String title) {
    return '$title · Queued';
  }

  @override
  String showTitleDownloading(String title) {
    return '$title · Downloading…';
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
    return 'Remove all $_temp0 of \"$title\" from this device?';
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
  String get deleteAllEpisodesTooltip => 'Delete all episodes';

  @override
  String get deleteAllChaptersTooltip => 'Delete all chapters';

  @override
  String get cancelDownloadTooltip => 'Cancel';

  @override
  String get removeDownloadTooltip => 'Remove';

  @override
  String get positionLabel => 'Position';

  @override
  String get relativeTomorrow => 'Tomorrow';

  @override
  String get scheduleSlotMorning => 'MORNING';

  @override
  String get scheduleSlotAfternoon => 'AFTERNOON';

  @override
  String get scheduleSlotEvening => 'EVENING';

  @override
  String get scheduleSlotLateNight => 'LATE NIGHT';

  @override
  String get nothingAiringOnThisDay => 'Nothing airing on this day.';

  @override
  String get nothingReleasingOnThisDay => 'Nothing releasing on this day.';

  @override
  String get noneOfFollowedAirOnThisDay =>
      'None of the anime you follow air on this day.';

  @override
  String get scheduleAired => 'Aired';

  @override
  String get scheduleLive => '● LIVE';

  @override
  String get scheduleSoon => 'Soon';

  @override
  String scheduleInHours(int hours) {
    return 'in ${hours}h';
  }

  @override
  String scheduleInDays(int days) {
    return 'in ${days}d';
  }

  @override
  String scheduleCountDot(int count, String noun) {
    return '· $count $noun';
  }

  @override
  String get scheduleNounAiring => 'airing';

  @override
  String get scheduleNounReleasing => 'releasing';

  @override
  String seriesWithDate(String date) {
    return 'Series · $date';
  }

  @override
  String movieWithDate(String date) {
    return 'Movie · $date';
  }

  @override
  String todayWithDate(String date) {
    return 'Today, $date';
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
      'Paste the repo\'s base URL — the app finds its index file itself. A link straight to index.pb or index.json works too.';

  @override
  String get pasteRepoBaseUrlTsundoku =>
      'Paste the repo\'s base URL — the app finds its index file itself. A link straight to index.pb or index.json works too.';

  @override
  String get pasteRepoBaseUrlIReader =>
      'Paste the repo\'s base URL — the app finds its index.min.json itself. A link straight to index.min.json works too.';

  @override
  String get pasteRepoBaseUrlAniyomi =>
      'Paste the repo\'s base URL — the app appends \"/index.min.json\" automatically.';

  @override
  String get pasteRepoBaseUrlAniyomiTv =>
      'Paste the repo base URL — the app appends \"/index.min.json\" automatically.';

  @override
  String get pasteRepoIndexJsonUrl =>
      'Paste the repo\'s index.json URL — the JSON file that lists every source in the repo, not a single provider .js URL.';

  @override
  String get pasteRepoIndexJsonUrlShort => 'Paste the repo\'s index.json URL.';

  @override
  String get pasteCloudStreamRepoUrlFull =>
      'Paste a CloudStream repository URL — the app loads every source it lists.';

  @override
  String get youCanAddRepoBackLater => 'You can add the repo back later.';

  @override
  String get failedToLoad => 'Failed to load';

  @override
  String failedToLoadError(String error) {
    return 'Failed to load: $error';
  }

  @override
  String get noSourceLoaded =>
      'No source loaded — the extension may be incompatible or the download failed.';

  @override
  String get repoAdded => 'Repo added.';

  @override
  String repoAddedWithSources(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'sources',
      one: 'source',
    );
    return 'Repo added — $count $_temp0';
  }

  @override
  String repoAddedWithSourcesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'sources',
      one: 'source',
    );
    return 'Repo added — $count $_temp0 available. Install the ones you want.';
  }

  @override
  String get upToDate => 'Up to date';

  @override
  String updatedNSources(int count) {
    return 'Updated $count source(s)';
  }

  @override
  String get enterManifestUrl => 'Enter a manifest URL.';

  @override
  String get approve => 'Approve';

  @override
  String get changePhoto => 'Change photo';

  @override
  String get typingIsAPain => 'Typing is a pain?';

  @override
  String get dontHaveAnAccount => 'Don\'t have an account?';

  @override
  String get signUp => 'Sign up';

  @override
  String get resetLinkSent => 'Reset link sent — check your email (and spam).';

  @override
  String get codeExpired => 'Code expired';

  @override
  String get somethingWentWrong => 'Something went wrong';

  @override
  String get pairingCodeTimedOut =>
      'The pairing code timed out. Get a new one.';

  @override
  String get couldntStartPairing =>
      'Couldn\'t start pairing — check your connection.';

  @override
  String get approvalFailed => 'Approval failed. Try again.';

  @override
  String get pickAtLeastOneTracker => 'Pick at least one connected tracker.';

  @override
  String get sendFailedTryAgain => 'Send failed. Try again.';

  @override
  String get signUpFailed => 'Sign up failed';

  @override
  String get invalidEmailOrPassword => 'Invalid email or password';

  @override
  String get authenticationFailed => 'Authentication failed';

  @override
  String get couldNotReconnect => 'Could not reconnect';

  @override
  String get couldntUpdatePhoto => 'Couldn\'t update photo';

  @override
  String welcomeToApp(String appName) {
    return 'Welcome to $appName';
  }

  @override
  String onboardingTvSubtitle(String appName) {
    return '$appName comes with built-in sources, so content is ready right away. You can add more repositories any time from Settings → Providers.';
  }

  @override
  String get onboardingBuiltInReady =>
      'Built-in sources are ready to watch, read and listen';

  @override
  String get onboardingAddMoreAnytime =>
      'Add more repositories whenever you want';

  @override
  String get onboardingManageProviders =>
      'Manage sources any time from Settings → Providers';

  @override
  String get providersWaitingInSettings =>
      'Add a source now, or have a look around first — Providers is always waiting in Settings.';

  @override
  String get bufferSizeLow => 'Low (32 MB) — low-RAM / TV';

  @override
  String get bufferSizeDefault => 'Default (128 MB)';

  @override
  String get bufferSizeHigh => 'High (512 MB) — smoother';

  @override
  String get bufferLengthLow => 'Low (15s) — low-RAM / TV';

  @override
  String get bufferLengthDefault => 'Default (60s)';

  @override
  String get bufferLengthHigh => 'High (120s) — smoother';

  @override
  String get bufferLengthMax => 'Max (300s) — longest';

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
    return 'No extensions match \"$query\".';
  }

  @override
  String noCloudStreamReposAddedYetTap(String add) {
    return 'No CloudStream repos added yet.\nTap $add to add one.';
  }

  @override
  String noCloudStreamReposAddedYetPress(String add) {
    return 'No CloudStream repos added yet.\nPress $add to add one.';
  }

  @override
  String noProvidersMatchQuery(String query) {
    return 'No providers match \"$query\".';
  }

  @override
  String noInstalledProvidersMatchQuery(String query) {
    return 'No installed providers match \"$query\".';
  }

  @override
  String noReposAddedYetTap(String add) {
    return 'No repos added yet.\nTap $add to add one.';
  }

  @override
  String noReposAddedYetPress(String add) {
    return 'No repos added yet.\nPress $add to add one.';
  }

  @override
  String get showingEveryInstalledProvider =>
      'Showing every installed provider';

  @override
  String get showingMangaNovelProviders => 'Showing manga & novel providers';

  @override
  String get mangaNovelOnly => 'Manga & Novel only';

  @override
  String get showAllProviders => 'Show all';

  @override
  String get noMangaNovelProvidersInstalled =>
      'No manga/novel providers installed.';

  @override
  String alreadyInstalledSourcesFromRepoStay(String name) {
    return 'Already-installed sources from \"$name\" stay installed. ';
  }

  @override
  String get pluginIndexPasteHelp =>
      'Paste the URL of a plugin index — a JSON array of plugin entries (id, name, site, lang, version, url, iconUrl).';

  @override
  String get loadingTrailer => 'Loading trailer…';

  @override
  String get trailerUnavailable => 'Trailer unavailable';

  @override
  String get decoderHardwareRecommended => 'Hardware+ (recommended)';

  @override
  String get decoderHardwareFaster => 'Hardware (faster)';

  @override
  String get decoderSoftwareCompatible => 'Software (most compatible)';

  @override
  String get decoderAuto => 'Auto';

  @override
  String get rendererAutoRecommended => 'Auto (recommended)';

  @override
  String get rendererGpuStandard => 'GPU — standard renderer';

  @override
  String get rendererGpuNextExperimental => 'GPU Next — Vulkan, experimental';

  @override
  String get rendererMediacodecEmbed => 'MediaCodec Embed — fixes black video';

  @override
  String get shaderStyleSharpenClean => 'Sharpen — clean 1080p sources';

  @override
  String get shaderStyleDeblurSoft => 'De-blur — blurry / soft sources';

  @override
  String get shaderStyleDenoiseGrainy => 'Denoise — grainy / compressed';

  @override
  String get shaderTierMidLight => 'Mid-range GPU — light, smooth';

  @override
  String get shaderTierHighHeavy => 'High-end GPU — heavier, sharpest';

  @override
  String get closeConfirmDoubleBackLabel =>
      'Double back — press back twice to exit';

  @override
  String get closeConfirmAskLabel => 'Close confirmation — ask before leaving';

  @override
  String get closeConfirmExitImmediatelyLabel =>
      'Close directly — exit immediately';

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
  String get danmakuComments => 'Danmaku comments';

  @override
  String get danmakuCommentsSubtitle =>
      'Scrolling comments over the video. Off by default; never shown for Kids profiles or in incognito.';

  @override
  String get danmakuCommentsUnavailableSubtitle =>
      'Unavailable for Kids profiles, in incognito, or before your profile loads.';

  @override
  String get danmakuNoSourceSubtitle =>
      'No comment source is available yet, so danmaku cannot be turned on.';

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
  String get bufferSectionPrefetch => 'Prefetch & pre-caching';

  @override
  String get cacheNextEpisodeEarly => 'Cache next episode early';

  @override
  String get cacheNextEpisodeEarlyDescription =>
      'Get the next episode ready near the end of this one so it starts faster. Uses a little data.';

  @override
  String nextUpHeader(int seconds) {
    return 'UP NEXT · ${seconds}s';
  }

  @override
  String nextUpEpisodePrefix(String number) {
    return 'Ep $number';
  }

  @override
  String get nextEpisodeCountdown => 'Next Episode countdown';

  @override
  String get showNextEpisodePopup => 'Show Next Episode popup';

  @override
  String get showNextEpisodePopupDescription =>
      'Show a countdown card near the end of an episode, before the next one starts. Needs autoplay next.';

  @override
  String remainingMinutesLeft(int minutes) {
    return '${minutes}m left';
  }

  @override
  String remainingHoursMinutesLeft(int hours, int minutes) {
    return '${hours}h ${minutes}m left';
  }

  @override
  String remainingHoursLeft(int hours) {
    return '${hours}h left';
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
  String get suggestedRepositories => 'Suggested repositories';

  @override
  String get suggestedRepoAlreadyAdded => 'Added';

  @override
  String get suggestedRepoContainsNsfw => 'Contains 18+';

  @override
  String get suggestedRepoNsfwUnmarked => '18+ not marked';

  @override
  String get suggestedKindStreaming => 'Streaming';

  @override
  String get suggestedKindManga => 'Manga';

  @override
  String get suggestedKindNovel => 'Novel';

  @override
  String get suggestedGroupIndonesia => 'Indonesian';

  @override
  String get suggestedGroupArabic => 'Arabic';

  @override
  String get suggestedGroupFrench => 'French';

  @override
  String get suggestedGroupItalian => 'Italian';

  @override
  String get suggestedGroupGerman => 'German';

  @override
  String get suggestedGroupUkrainian => 'Ukrainian';

  @override
  String get suggestedGroupTurkish => 'Turkish';

  @override
  String get suggestedGroupPortuguese => 'Portuguese';

  @override
  String get suggestedGroupSpanish => 'Spanish';

  @override
  String get suggestedGroupHindi => 'Hindi';

  @override
  String get suggestedGroupBengali => 'Bengali';

  @override
  String get suggestedGroupNordic => 'Nordic';

  @override
  String get suggestedGroupGeneral => 'General';

  @override
  String get suggestedGroupSpecial => 'Special';

  @override
  String get suggestedAddons => 'Suggested addons';

  @override
  String get suggestedStremioFunctionCatalog => 'Catalogues';

  @override
  String get suggestedStremioFunctionStream => 'Streams';

  @override
  String get suggestedStremioFunctionSubtitles => 'Subtitles';

  @override
  String get suggestedStremioFunctionMeta => 'Metadata';

  @override
  String get suggestedStremioConfigurable => 'Configurable';

  @override
  String get suggestedStremioFreemium => 'Freemium';

  @override
  String get suggestedStremioPrivacyNote =>
      'Addons see your requests and IP address. Only install addons you trust.';

  @override
  String get suggestedGroupVietnamese => 'Vietnamese';

  @override
  String get suggestedRepoCheckAvailability => 'Check availability';

  @override
  String get suggestedRepoChecking => 'Checking…';

  @override
  String get suggestedRepoAvailable => 'Available';

  @override
  String get suggestedRepoUnavailable => 'Unavailable';

  @override
  String get suggestedRepoAvailabilityUnknown => 'Availability unknown';

  @override
  String get communityExtensionsTitle => 'Community extensions';

  @override
  String get communityExtensionsUnverifiedNotice =>
      'Unverified: community extensions are not checked by Hutatsu and never install automatically. Download and install only the ones you choose, one by one.';

  @override
  String get communityExtensionUnverified => 'Unverified';

  @override
  String get communityExtensionDownloadInstall => 'Download & install';

  @override
  String communityExtensionConfirmTitle(String name) {
    return 'Install $name?';
  }

  @override
  String get communityExtensionConfirmBody =>
      'This community extension is unverified. Hutatsu has only checked its package hash, signing consistency, and a basic scan. Continue only if you trust its source repository.';

  @override
  String get communityCatalogFailed =>
      'Could not load the community catalogue.';

  @override
  String get communityCatalogEmpty => 'No community extensions to show.';

  @override
  String get communityCatalogHidden =>
      'Community extensions are unavailable for this profile.';

  @override
  String communityQuarantinedCount(int count) {
    return '$count quarantined after basic scan';
  }

  @override
  String communityHiddenNsfwCount(int count) {
    return '$count hidden by the 18+ filter';
  }

  @override
  String get communityBlockScanPending => 'Waiting for basic scan';

  @override
  String get communityBlockSignerChanged =>
      'Signing key changed — install blocked';

  @override
  String get communityBlockSignerUnchecked =>
      'Signing consistency not checked yet';

  @override
  String get communityBlockHashMissing =>
      'Package hash missing — install blocked';

  @override
  String get communityBlockInstallerUnavailable =>
      'Installer not available yet';

  @override
  String get communityBlockNsfw => 'Hidden by the 18+ filter';

  @override
  String get communityScanPassed => 'Basic scan passed';

  @override
  String get communityHashPresent => 'Hash listed';

  @override
  String get communitySignerConsistent => 'Signer consistent';

  @override
  String get nuvioPlugins => 'Nuvio Plugins';

  @override
  String get nuvioAddRepository => 'Add repository';

  @override
  String get nuvioRepositoryUrl => 'Repository manifest URL';

  @override
  String get nuvioPrivacyNote =>
      'Nuvio scrapers are third-party code. They run only when you switch them on, see the titles you play, and can contact their own servers. Only enable scrapers you trust.';

  @override
  String get nuvioScrapersEnabled => 'Enable Nuvio scrapers';

  @override
  String get nuvioNoRepositories =>
      'No repositories yet. Add one to get started.';

  @override
  String get nuvioRepositoryAdded => 'Repository added';

  @override
  String get nuvioRepositoryRemoved => 'Repository removed';

  @override
  String get nuvioRepositoryRefreshed => 'Repository refreshed';

  @override
  String get nuvioDisabledByRepository => 'Disabled by repository';

  @override
  String get nuvioLimited => 'Limited';

  @override
  String get nuvioOwnSettingsUnsupported => 'Own settings not supported yet';

  @override
  String get nuvioRequestFailed => 'Nuvio request failed';

  @override
  String get nuvioInstallInvalidUrl => 'Enter a public https manifest URL.';

  @override
  String get nuvioInstallNoUsableScrapers =>
      'That manifest lists no usable scrapers.';

  @override
  String get nuvioInstallScraperDisabled =>
      'This scraper is disabled by its repository.';

  @override
  String get nuvioInstallNotManifest =>
      'That URL did not return a Nuvio plugin manifest.';

  @override
  String get nuvioInstallNotRepositoryManifest =>
      'That URL is not a Nuvio plugin repository manifest.';

  @override
  String get nuvioInstallStremioManifest =>
      'That URL is not a Nuvio plugin repository manifest. Stremio-style addon manifests belong under Stremio addons.';

  @override
  String get nuvioInstallOnlyPublicHttps =>
      'Only public https URLs can be added.';

  @override
  String get nuvioInstallRateLimited =>
      'The host is rate-limiting requests. Try again later.';

  @override
  String get nuvioInstallTimedOut => 'The request timed out.';

  @override
  String get nuvioInstallFileTooLarge => 'That file is too large.';

  @override
  String nuvioInstallHttpStatus(int status) {
    return 'The host answered HTTP $status.';
  }

  @override
  String get nuvioInstallRequestFailed => 'The request failed.';

  @override
  String get nuvioInstallTooManyRedirects => 'Too many redirects.';

  @override
  String get hayaseInstallNotIndex =>
      'That URL did not return a Hayase extension index.';

  @override
  String get hayaseInstallInvalidUrl =>
      'Enter a public https Hayase index URL.';

  @override
  String hayaseInstallNoSupportedFiltered(int count) {
    return 'That index lists no supported extensions ($count filtered out: only torrent extensions are supported; NZB, subtitle and WebSeed are not).';
  }

  @override
  String get hayaseInstallNoSupported =>
      'That index lists no supported extensions.';

  @override
  String get hayaseInstallRefreshKept =>
      'That index could not be refreshed; the installed copy was kept.';

  @override
  String get hayaseInstallRepositoryRemoved => 'This repository was removed.';

  @override
  String get hayaseInstallExtensionGone =>
      'This extension is no longer in the repository.';

  @override
  String get hayaseInstallFlaggedToggleOff =>
      'This extension is flagged 18+ and the 18+ sources toggle is off.';

  @override
  String get hayaseInstallCodeTooLarge => 'The extension code is too large.';

  @override
  String get hayaseInstallNoSourceExport =>
      'This extension does not export a Hayase source.';

  @override
  String get hayaseInstallOnlyPublicHttps =>
      'Only public https URLs can be added.';

  @override
  String get hayaseInstallRateLimited =>
      'The host is rate-limiting requests. Try again later.';

  @override
  String get hayaseInstallTimedOut => 'The request timed out.';

  @override
  String get hayaseInstallFileTooLarge => 'That file is too large.';

  @override
  String hayaseInstallHttpStatus(int status) {
    return 'The host answered HTTP $status.';
  }

  @override
  String get hayaseInstallRequestFailed => 'The request failed.';

  @override
  String get hayaseInstallTooManyRedirects => 'Too many redirects.';

  @override
  String get seanimeInstallInvalidUrl =>
      'Enter a public https marketplace or manifest URL.';

  @override
  String get seanimeInstallNotMarketplace =>
      'That URL did not return a Seanime marketplace.';

  @override
  String seanimeInstallNoSupportedFiltered(int count) {
    return 'That marketplace lists no supported extensions ($count filtered out: only online-stream and manga providers are supported).';
  }

  @override
  String get seanimeInstallNoSupported =>
      'That marketplace lists no supported extensions.';

  @override
  String get seanimeInstallNotManifest =>
      'That URL did not return a Seanime extension manifest.';

  @override
  String get seanimeInstallManifestRefreshKept =>
      'That manifest could not be refreshed; the installed copy was kept.';

  @override
  String get seanimeInstallMarketplaceRefreshKept =>
      'That marketplace could not be refreshed; the installed copy was kept.';

  @override
  String get seanimeInstallRepositoryRemoved => 'This repository was removed.';

  @override
  String get seanimeInstallExtensionGone =>
      'This extension is no longer in the repository.';

  @override
  String seanimeInstallUnsupportedLanguage(String detail) {
    return 'Unsupported extension language: $detail.';
  }

  @override
  String get seanimeInstallFlaggedToggleOff =>
      'This extension is flagged 18+ and the 18+ sources toggle is off.';

  @override
  String get seanimeInstallManifestNotJson =>
      'The extension manifest is not valid JSON.';

  @override
  String get seanimeInstallCodeTooLarge => 'The extension code is too large.';

  @override
  String seanimeInstallUnsupportedType(String detail) {
    return 'Unsupported Seanime extension type: $detail. Only online-stream and manga providers are supported.';
  }

  @override
  String get seanimeInstallUnsupportedTypeUnknown =>
      'Unsupported Seanime extension type.';

  @override
  String get seanimeInstallManifestTypeMismatch =>
      'The extension manifest type does not match its marketplace entry.';

  @override
  String get seanimeInstallManifestNoId => 'The extension manifest has no id.';

  @override
  String get seanimeInstallManifestIdMismatch =>
      'The extension manifest id does not match its marketplace entry.';

  @override
  String get seanimeInstallManifestNoCode =>
      'The extension manifest carries no code.';

  @override
  String get seanimeInstallCodeUrlNotPublicHttps =>
      'The extension code URL is not a public https URL.';

  @override
  String get seanimeInstallOnlyPublicHttps =>
      'Only public https URLs can be added.';

  @override
  String get seanimeInstallRateLimited =>
      'The host is rate-limiting requests. Try again later.';

  @override
  String get seanimeInstallTimedOut => 'The request timed out.';

  @override
  String get seanimeInstallFileTooLarge => 'That file is too large.';

  @override
  String seanimeInstallHttpStatus(int status) {
    return 'The host answered HTTP $status.';
  }

  @override
  String get seanimeInstallRequestFailed => 'The request failed.';

  @override
  String get seanimeInstallTooManyRedirects => 'Too many redirects.';

  @override
  String get shosetsuInstallInvalidUrl =>
      'Enter a public https Shosetsu repository URL.';

  @override
  String get shosetsuInstallNoUsable =>
      'That repository lists no usable Shosetsu extensions.';

  @override
  String get shosetsuInstallRefreshKept =>
      'That repository could not be refreshed; the installed copy was kept.';

  @override
  String get shosetsuInstallRepositoryRemoved => 'This repository was removed.';

  @override
  String get shosetsuInstallExtensionGone =>
      'This extension is no longer in the repository.';

  @override
  String shosetsuInstallLibraryVersionUnsupported(
    String version,
    String supported,
  ) {
    return 'This extension needs Shosetsu library $version; this host supports $supported.';
  }

  @override
  String get shosetsuInstallFlaggedToggleOff =>
      'This extension is flagged 18+ and the 18+ sources toggle is off.';

  @override
  String get shosetsuInstallExtensionHashMismatch =>
      'The downloaded extension does not match its declared hash.';

  @override
  String get shosetsuInstallLibraryHashMismatch =>
      'The downloaded library does not match its declared hash.';

  @override
  String get shosetsuInstallNoUsableDownloadUrl =>
      'This extension has no usable download URL.';

  @override
  String get shosetsuInstallNoHeader =>
      'This extension has no Shosetsu header.';

  @override
  String get shosetsuInstallHeaderIncomplete =>
      'The extension header does not declare its id, version and library version.';

  @override
  String get shosetsuInstallHeaderIdMismatch =>
      'The extension header id does not match the index.';

  @override
  String get shosetsuInstallHeaderVersionMismatch =>
      'The extension header version does not match the index.';

  @override
  String get shosetsuInstallHeaderLibraryVersionMismatch =>
      'The extension header library version does not match the index.';

  @override
  String shosetsuInstallMissingLibrary(String detail) {
    return 'MissingExtensionLibrary: $detail';
  }

  @override
  String get shosetsuInstallNotIndex =>
      'That URL did not return a Shosetsu repository index.';

  @override
  String get shosetsuInstallOnlyPublicHttps =>
      'Only public https URLs can be added.';

  @override
  String get shosetsuInstallRateLimited =>
      'The host is rate-limiting requests. Try again later.';

  @override
  String get shosetsuInstallTimedOut => 'The request timed out.';

  @override
  String get shosetsuInstallFileTooLarge => 'That file is too large.';

  @override
  String shosetsuInstallHttpStatus(int status) {
    return 'The host answered HTTP $status.';
  }

  @override
  String get shosetsuInstallRequestFailed => 'The request failed.';

  @override
  String get shosetsuInstallTooManyRedirects => 'Too many redirects.';

  @override
  String nuvioScrapersCount(int count) {
    return '$count scrapers';
  }

  @override
  String get stremioDirectoryTitle => 'Addon directory';

  @override
  String get stremioDirectoryBrowse => 'Browse addon directory';

  @override
  String get stremioDirectoryNote =>
      'A searchable list of documented addons. Nothing is installed or fetched until you tap an addon or its Check button. Badges marked suspected come from the name only and are not verified.';

  @override
  String get stremioDirectorySearchHint => 'Search name or host';

  @override
  String stremioDirectoryCount(int count) {
    return '$count addons';
  }

  @override
  String get stremioDirectoryEmpty => 'The addon directory is empty.';

  @override
  String get stremioDirectoryNoResults =>
      'No addons match your search or filter.';

  @override
  String get stremioDirectoryLoadFailed =>
      'The addon directory could not be loaded. Adding an addon by URL still works.';

  @override
  String get stremioDirectoryChipIndonesia => 'Indonesia (from name)';

  @override
  String get stremioDirectoryChipSubtitles => 'Subtitles (from name)';

  @override
  String get stremioDirectoryBadgeRecommended => 'Recommended';

  @override
  String get stremioDirectoryBadgeAdult => '18+';

  @override
  String get stremioDirectoryBadgeAdultSuspected => '18+ (suspected)';

  @override
  String get stremioDirectoryBadgeP2p => 'P2P';

  @override
  String get stremioDirectoryBadgeP2pSuspected => 'P2P (suspected)';

  @override
  String get stremioDirectoryBadgeConfig => 'Needs configuration';

  @override
  String get stremioDirectoryBadgeConfigSuspected =>
      'Needs configuration (suspected)';

  @override
  String get stremioDirectoryBadgeOutdated => 'Outdated (from name)';

  @override
  String get stremioDirectoryCheck => 'Check';

  @override
  String get stremioDirectoryPlaceholderTitle => 'Placeholder configuration';

  @override
  String get stremioDirectoryPlaceholderBody =>
      'This addon\'s documented URL contains an empty placeholder configuration, so it may not work until you configure it on the addon\'s own settings page. Install it anyway?';

  @override
  String get stremioDirectoryInstallAnyway => 'Install anyway';

  @override
  String get suggestedKindAnimeManga => 'Anime & manga';

  @override
  String get seanimeExtensions => 'Seanime Extensions';

  @override
  String get seanimeAddMarketplace => 'Add marketplace';

  @override
  String get seanimeMarketplaceUrl => 'Marketplace or manifest URL';

  @override
  String get seanimePrivacyNote =>
      'Seanime extensions are third-party code. Only online-stream and manga providers are supported; torrent, plugin and custom-source entries are filtered out. An extension runs only when you switch it on, sees the titles you search, play or read, and can contact its own servers. 18+ content is not always marked. Only enable extensions you trust.';

  @override
  String get seanimeExtensionsEnabled => 'Enable Seanime extensions';

  @override
  String get seanimeNoRepositories =>
      'No marketplaces yet. Add one to get started.';

  @override
  String get seanimeRepositoryAdded => 'Marketplace added';

  @override
  String get seanimeRepositoryRemoved => 'Marketplace removed';

  @override
  String get seanimeRepositoryRefreshed => 'Marketplace refreshed';

  @override
  String get seanimeRequestFailed => 'Seanime request failed';

  @override
  String seanimeExtensionsCount(int count) {
    return '$count extensions';
  }

  @override
  String seanimeFilteredCount(int count) {
    return '$count not supported (torrent/plugin/custom-source)';
  }

  @override
  String seanimeHiddenNsfwCount(int count) {
    return '$count hidden (18+ toggle off)';
  }

  @override
  String get seanimeOnlineStream => 'Online stream';

  @override
  String get seanimeConfigure => 'Configure extension';

  @override
  String get seanimeNeedsConfig => 'Needs configuration';

  @override
  String get seanimeUnsupportedLanguage => 'Unsupported language';

  @override
  String get shosetsuExtensions => 'Shosetsu Extensions';

  @override
  String get shosetsuAddRepository => 'Add repository';

  @override
  String get shosetsuRepositoryUrl => 'Repository base URL';

  @override
  String get shosetsuPrivacyNote =>
      'Shosetsu extensions are third-party Lua code. An extension runs only when you switch it on, sees the novels you browse and read, and can contact its own servers. 18+ content is not marked in Shosetsu repositories, and some extensions carry no integrity hash to verify. Only enable extensions you trust.';

  @override
  String get shosetsuExtensionsEnabled => 'Enable Shosetsu extensions';

  @override
  String get shosetsuNoRepositories =>
      'No repositories yet. Add one to get started.';

  @override
  String get shosetsuRepositoryAdded => 'Repository added';

  @override
  String get shosetsuRepositoryRemoved => 'Repository removed';

  @override
  String get shosetsuRepositoryRefreshed => 'Repository refreshed';

  @override
  String get shosetsuRequestFailed => 'Shosetsu request failed';

  @override
  String shosetsuExtensionsCount(int count) {
    return '$count extensions';
  }

  @override
  String shosetsuHiddenNsfwCount(int count) {
    return '$count hidden (18+ toggle off)';
  }

  @override
  String get shosetsuConfigure => 'Configure extension';

  @override
  String get shosetsuNeedsConfig => 'Has settings';

  @override
  String shosetsuUnsupportedLibVer(String libVer) {
    return 'Needs Shosetsu library $libVer';
  }

  @override
  String get shosetsuStaleIndex => 'Showing saved index — couldn\'t refresh';

  @override
  String get dexTrustTitle => 'Verify extension';

  @override
  String dexTrustFirstInstall(String name) {
    return '$name has never been verified on this device. Its repository does not declare a signer or hash to check against, so installing records its fingerprint now and future changes will be questioned.';
  }

  @override
  String dexTrustSignerChanged(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name is now signed by a different signer than the one you accepted before (version $oldVersion to $newVersion). Only continue if you expected the publisher to change.';
  }

  @override
  String dexTrustSignerMissing(String name) {
    return 'The signer of $name could not be read, so continuity with the version you accepted cannot be proven.';
  }

  @override
  String dexTrustUnsignedUpdate(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name has no signer to check, and its file changed in this update (version $oldVersion to $newVersion). Accepting records the new fingerprint.';
  }

  @override
  String dexTrustHashChangedUpdate(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name changed in this update (version $oldVersion to $newVersion). Its repository does not prove the new file, so accepting records the new fingerprint.';
  }

  @override
  String dexTrustLegacy(String name) {
    return '$name was installed before verification existed and has never been verified on this device. It is not loaded until you accept it here.';
  }

  @override
  String dexTrustHashMismatch(String name) {
    return 'The file for $name on this device no longer matches the fingerprint you accepted. It is not loaded until you accept the changed file here.';
  }

  @override
  String get dexTrustFullAccess =>
      'Extensions run with full access inside the app. Verification only proves continuity, not that an extension is good.';

  @override
  String get dexTrustPermissions => 'Declared permissions:';

  @override
  String get dexTrustNoPermissions =>
      'No declared permissions could be read for this extension.';

  @override
  String dexTrustFileHash(String hash) {
    return 'File fingerprint: $hash';
  }

  @override
  String dexTrustSigner(String hash) {
    return 'Signer fingerprint: $hash';
  }

  @override
  String dexTrustRepo(String repo) {
    return 'Repository: $repo';
  }

  @override
  String get dexTrustAccept => 'Trust and install';

  @override
  String get dexTrustRefusedHash =>
      'Blocked: the downloaded file does not match the fingerprint declared by its repository.';

  @override
  String get dexTrustRefusedSigner =>
      'Blocked: this extension is not signed by the signer its repository declares.';

  @override
  String get dexTrustRefusedDowngrade =>
      'Blocked: downgrading an extension to an older version is not allowed.';

  @override
  String get dexTrustRefusedUnreadable =>
      'Blocked: the extension file could not be read or verified.';

  @override
  String get dexTrustRefusedGeneric =>
      'Blocked by the extension trust gate. The previous version was kept.';

  @override
  String get dexQuarantineTitle => 'Extensions needing verification';

  @override
  String get dexQuarantineBody =>
      'These extensions are on this device but are not loaded until you verify each one.';

  @override
  String get dexQuarantineVerify => 'Verify';

  @override
  String get dexVerifying => 'Verifying extensions…';

  @override
  String get dexTrustUpdateDeferred =>
      'Some extension updates need your verification in Sources before they can install.';

  @override
  String get dexQuarantineReasonLegacy =>
      'Installed before verification existed; not loaded until you accept it.';

  @override
  String get dexQuarantineReasonHashMismatch =>
      'The file changed since you accepted it; not loaded until you accept the change.';

  @override
  String get dexQuarantineReasonSignerChanged =>
      'Signed by a different signer than the one you accepted; not loaded until you accept it.';

  @override
  String get dexQuarantineReasonSignerMissing =>
      'Its signer could not be read, so continuity cannot be proven; not loaded until you accept it.';

  @override
  String get dexQuarantineReasonUnreadable =>
      'This file could not be read or verified, so it cannot be loaded. Uninstall and reinstall it from its repository.';

  @override
  String get dexQuarantineReasonCorrupt =>
      'The verification records could not be read; not loaded until you accept it again.';

  @override
  String get indexCacheStale => 'Showing saved copy — couldn\'t refresh';

  @override
  String get updateCheckUnknown =>
      'Couldn\'t check for updates — showing saved information';

  @override
  String get stremioBadgeConfigurationRequired => 'Setup required';

  @override
  String get kotatsu => 'Kotatsu';

  @override
  String get addKotatsuRepo => 'Add Kotatsu repo';

  @override
  String get pasteRepoBaseUrlKotatsu =>
      'Paste the repo\'s base URL — the app finds its index.min.json itself. A link straight to index.min.json works too.';

  @override
  String get kotatsuUnsupportedRepo =>
      'Unsupported Kotatsu repository shape. Only the classic plugin JAR index (index.min.json with plugin entries) is supported.';

  @override
  String get kotatsuRepoLoadFailed => 'Couldn\'t load this repository.';

  @override
  String get kotatsuInstallFailed =>
      'Couldn\'t install this plugin. The previous version was kept.';

  @override
  String kotatsuInstalledSources(int n) {
    return 'Plugin installed: $n sources. Enable the ones you want in Installed.';
  }

  @override
  String kotatsuEntrySummary(String version, int manga, int novel) {
    return 'v$version · $manga manga sources · $novel novel (skipped)';
  }

  @override
  String get kotatsuNoRepos =>
      'No Kotatsu repos added yet.\nTap \"Add Kotatsu repo\" to add one.';

  @override
  String get kotatsuNoInstalled => 'No Kotatsu sources installed.';

  @override
  String get hayaseExtensions => 'Hayase Extensions';

  @override
  String get hayaseAddIndex => 'Add index';

  @override
  String get hayaseIndexUrl => 'Hayase index URL';

  @override
  String get hayasePrivacyNote =>
      'Hayase extensions are third-party code that find torrent releases. Only torrent extensions are supported; NZB, subtitle and WebSeed entries are filtered out. An extension runs only when you switch it on, sees the titles you search and play, and can contact its own servers. Torrent playback is peer-to-peer and needs the privacy warning accepted first. 18+ content is not always marked. Only enable extensions you trust.';

  @override
  String get hayaseExtensionsEnabled => 'Enable Hayase extensions';

  @override
  String get hayaseNoRepositories => 'No indexes yet. Add one to get started.';

  @override
  String get hayaseRepositoryAdded => 'Index added';

  @override
  String get hayaseRepositoryRemoved => 'Index removed';

  @override
  String get hayaseRepositoryRefreshed => 'Index refreshed';

  @override
  String get hayaseRequestFailed => 'Hayase request failed';

  @override
  String hayaseExtensionsCount(int count) {
    return '$count extensions';
  }

  @override
  String hayaseFilteredCount(int count) {
    return '$count not supported (NZB/subtitle/WebSeed)';
  }

  @override
  String hayaseHiddenNsfwCount(int count) {
    return '$count hidden (18+ toggle off)';
  }

  @override
  String get hayaseAndroidOnly =>
      'Torrent playback and downloads need the Android torrent engine, which this platform does not have. Indexes and extensions can be managed here, but Hayase sources will not appear or play on this device.';

  @override
  String hayaseCredentialOptions(int count) {
    return '$count credential options ignored';
  }

  @override
  String get torrentPrivacyTitle => 'Peer-to-peer privacy';

  @override
  String get torrentPrivacyBody =>
      'Torrents connect directly to other people (peers). Your IP address will be visible to peers, trackers and the DHT, and your device uploads pieces while a torrent plays or downloads. Stopping playback, pausing or cancelling a download, turning peer-to-peer off, or switching profile closes the connections; nothing seeds in the background afterwards. A download interrupted by closing the app only resumes for the same profile that allowed peer-to-peer, and a paused download never resumes on its own. Whether torrent use is allowed on your network and under your local law is your responsibility. Allow peer-to-peer for this profile?';

  @override
  String get torrentPrivacyAllow => 'Allow peer-to-peer';

  @override
  String get torrentPrivacyDecline => 'Not now';

  @override
  String get torrentPrivacyAllowed => 'Peer-to-peer allowed for this profile';

  @override
  String get torrentPrivacyOff => 'Peer-to-peer off for this profile';

  @override
  String get torrentClearCache => 'Clear torrent cache';

  @override
  String get torrentCacheCleared => 'Torrent cache cleared';

  @override
  String get suggestedKindMusic => 'Music';

  @override
  String get echoExtensions => 'Echo Extensions';

  @override
  String get echoMusicExtensions => 'Music extensions';

  @override
  String get echoMusicExtensionsAndroidOnly =>
      'Music extensions (Android only)';

  @override
  String get echoAddIndex => 'Add index';

  @override
  String get echoIndexUrl => 'Echo index URL';

  @override
  String get echoPrivacyNote =>
      'Echo extensions are third-party Android code with full app access. Only music and lyrics extensions are supported; tracker, downloader and non-music entries are filtered out. Tapping Lyrics sends the playing track to a lyrics extension you enabled. An extension is downloaded only when you switch it on, after the trust confirmation, and sees the tracks you search and play. No login is performed and no credentials are given to extensions, so extensions that need an account may not play. 18+ content is not always marked. Only enable extensions you trust.';

  @override
  String get echoExtensionsEnabled => 'Enable Echo extensions';

  @override
  String get echoNoRepositories => 'No indexes yet. Add one to get started.';

  @override
  String get echoRepositoryAdded => 'Index added';

  @override
  String get repositoryAlreadyInProfile =>
      'This repository is already in your profile.';

  @override
  String get removeRepositoryLastOwner =>
      'This is the last profile using this repository, so it will be removed from this device and its installed extensions will be uninstalled.';

  @override
  String get removeRepositoryOtherProfilesKeep =>
      'Other profiles still use this repository, so it and its installed extensions stay on this device for them.';

  @override
  String get echoRepositoryRemoved => 'Index removed';

  @override
  String get echoRepositoryRefreshed => 'Index refreshed';

  @override
  String get echoRequestFailed => 'Echo request failed';

  @override
  String get stremioRequestFailed => 'Stremio request failed';

  @override
  String echoExtensionsCount(int count) {
    return '$count extensions';
  }

  @override
  String echoFilteredCount(int count) {
    return '$count not supported (tracker/misc/non-music)';
  }

  @override
  String echoHiddenNsfwCount(int count) {
    return '$count hidden (18+ toggle off)';
  }

  @override
  String get echoAndroidOnly =>
      'Echo extensions are Android code and cannot run on this platform. Indexes can be managed here, but extensions will not install or play on this device.';

  @override
  String get echoSearchTracks => 'Search tracks';

  @override
  String get echoLyrics => 'Lyrics';

  @override
  String get echoLyricsLoading => 'Loading lyrics…';

  @override
  String get echoLyricsNone => 'No lyrics found for this track.';

  @override
  String get echoSearchHint => 'Song or artist';

  @override
  String get echoNoTracks => 'No tracks yet. Search with an active extension.';

  @override
  String get echoNoActiveExtensions =>
      'No active Echo extension. Add an index and switch one on below.';

  @override
  String get echoInstalled => 'installed';

  @override
  String get echoUpdateExtension => 'Update extension';

  @override
  String get echoBrowseCatalog => 'Browse catalog';

  @override
  String get echoCatalogUnavailable =>
      'The catalog is not available for this profile.';

  @override
  String get echoCatalogUnsupported =>
      'This extension has no catalog to browse.';

  @override
  String get echoCatalogEmpty => 'Nothing here yet.';

  @override
  String get echoPlayAll => 'Play all';

  @override
  String get echoRadio => 'Radio';

  @override
  String get echoKindTrack => 'Track';

  @override
  String get echoKindAlbum => 'Album';

  @override
  String get echoKindArtist => 'Artist';

  @override
  String get echoKindPlaylist => 'Playlist';

  @override
  String get echoLibrary => 'Music library';

  @override
  String get echoFavorites => 'Favorites';

  @override
  String get echoPlaylists => 'Playlists';

  @override
  String get echoHistory => 'Listening history';

  @override
  String get echoNoFavorites => 'No favorites yet. Tap the heart on a track.';

  @override
  String get echoNoPlaylists => 'No playlists yet.';

  @override
  String get echoNoHistory => 'Nothing played yet.';

  @override
  String get echoCreatePlaylist => 'New playlist';

  @override
  String get echoPlaylistName => 'Playlist name';

  @override
  String get echoAddToPlaylist => 'Add to playlist';

  @override
  String get echoPlayNext => 'Play next';

  @override
  String get echoAddToQueue => 'Add to queue';

  @override
  String get echoQueue => 'Queue';

  @override
  String get echoShuffle => 'Shuffle';

  @override
  String get echoRepeatOff => 'Repeat off';

  @override
  String get echoRepeatAll => 'Repeat all';

  @override
  String get echoRepeatOne => 'Repeat one';

  @override
  String get echoClearHistory => 'Clear history';

  @override
  String get echoClearUpcoming => 'Clear upcoming';

  @override
  String get echoRemoveFromQueue => 'Remove from queue';

  @override
  String get echoDeletePlaylist => 'Delete playlist';

  @override
  String get echoRenamePlaylist => 'Rename playlist';

  @override
  String get echoAddFavorite => 'Add to favorites';

  @override
  String get echoRemoveFavorite => 'Remove from favorites';

  @override
  String get echoLibraryIncognito =>
      'Incognito is on: listening history is not recorded and library saves are discarded.';

  @override
  String get echoLibrarySaveFailed => 'Could not save to the music library.';

  @override
  String get echoRemoveFromPlaylist => 'Remove from playlist';

  @override
  String get echoNowPlaying => 'Now playing';

  @override
  String get echoOpenPlayer => 'Open player';

  @override
  String get echoResolving => 'Loading track…';

  @override
  String get echoPlaybackError => 'This track could not be played.';

  @override
  String get echoSeekBack => 'Back 10 seconds';

  @override
  String get echoSeekForward => 'Forward 10 seconds';

  @override
  String get echoLyricsNotFound => 'No synced lyrics found for this track.';

  @override
  String get echoLyricsRateLimited =>
      'Lyrics lookup is rate limited. Try again later.';

  @override
  String get echoLyricsUnavailable => 'Lyrics are unavailable right now.';

  @override
  String get echoLyricsKaraoke => 'Karaoke';

  @override
  String get echoVisualizer => 'Visualizer';

  @override
  String get echoSmartQueue => 'Smart queue';

  @override
  String get echoUpNext => 'Up next';

  @override
  String get echoPreviouslyPlayed => 'Played earlier';

  @override
  String get echoMoveUp => 'Move up';

  @override
  String get echoMoveDown => 'Move down';

  @override
  String get echoCurrentTrack => 'Current track';

  @override
  String echoQueuePosition(int current, int total) {
    return '$current of $total';
  }

  @override
  String get echoPrevious => 'Previous';

  @override
  String get echoStop => 'Stop';

  @override
  String get statistics => 'Statistics';

  @override
  String get statisticsSubtitle => 'Your local Wrapped';

  @override
  String statsSinceRecording(String date) {
    return 'Since recording started $date';
  }

  @override
  String get statsLocalOnly =>
      'Stored only on this device. Nothing is sent or synced.';

  @override
  String get statsPeriodMonth => 'Month';

  @override
  String get statsPeriodYear => 'Year';

  @override
  String get statsPeriodAll => 'All';

  @override
  String get statsRecordedTime => 'Recorded time';

  @override
  String get statsEstimatedTime => 'Estimated time';

  @override
  String get statsUnknownDuration => 'Finished, duration unknown';

  @override
  String statsEpisodesFinished(int count) {
    return 'Episodes finished: $count';
  }

  @override
  String statsChaptersFinished(int count) {
    return 'Chapters finished: $count';
  }

  @override
  String statsPagesRead(int count) {
    return 'Pages read: $count';
  }

  @override
  String statsCurrentStreak(int count) {
    return 'Current streak (days): $count';
  }

  @override
  String statsLongestStreak(int count) {
    return 'Longest streak (days): $count';
  }

  @override
  String get statsTopGenre => 'Top genre';

  @override
  String statsGenreCoverage(int percent) {
    return 'Genre known for $percent% of credited time';
  }

  @override
  String get statsTopFormat => 'Top format';

  @override
  String get statsTopTitle => 'Top title';

  @override
  String get statsNoGenreData => 'Not known yet';

  @override
  String get statsEmpty =>
      'No activity recorded yet. Watch or read something and it will appear here.';

  @override
  String get statsEmptyPeriod => 'No activity recorded in this period.';

  @override
  String get statsLegacyTitle => 'History on this device';

  @override
  String statsLegacyBody(int watch, int read) {
    return '$watch watched titles and $read read titles are in your history, including titles from before recording started. Older time cannot be reconstructed, so it is not added to the numbers above.';
  }

  @override
  String get statsDownloadsDeferred =>
      'Downloads are not included yet: they belong to the whole device, not one profile.';

  @override
  String get statsShareWrapped => 'Share Wrapped';

  @override
  String get statsWrappedTitle => 'My Hutatsu Wrapped';

  @override
  String statsInvalidEntries(int count) {
    return '$count unreadable records were skipped.';
  }

  @override
  String statsDurationSeconds(int count) {
    return '$count sec';
  }

  @override
  String statsDurationMinutes(int count) {
    return '$count min';
  }

  @override
  String statsDurationHoursMinutes(int hours, int minutes) {
    return '$hours h $minutes min';
  }

  @override
  String get statsRecordedCaveat =>
      'Recorded time counts content seconds: playback up to 2x counts in full, faster playback counts at most twice the real time in total across titles, and seeks do not count. Manga time is estimated at 20 seconds per page, at most one credited page per two seconds in total.';

  @override
  String get statsSharePeriodMonth => 'Period: this month';

  @override
  String get statsSharePeriodYear => 'Period: this year';

  @override
  String get statsSharePeriodAll => 'Period: all recorded time';

  @override
  String statsCurrentStreakAllTime(int count) {
    return 'Current streak, all time (days): $count';
  }

  @override
  String statsLongestStreakAllTime(int count) {
    return 'Longest streak, all time (days): $count';
  }

  @override
  String get smartDownloads => 'Smart downloads';

  @override
  String get smartDownloadsSubtitle =>
      'Automatically keep the next episodes or chapters of titles you follow, for this profile only.';

  @override
  String smartNextCount(int count) {
    return 'Keep next $count';
  }

  @override
  String get smartWifiOnly => 'Wi-Fi only';

  @override
  String get smartWifiOnlySubtitle =>
      'Smart downloads only start on an unmetered network. A download already running is not stopped if the network changes.';

  @override
  String get smartStorageCap => 'Smart storage limit';

  @override
  String get smartNoCap => 'No limit';

  @override
  String smartCapGb(int gb) {
    return '$gb GB';
  }

  @override
  String smartPoolUsage(String used, String cap) {
    return 'Smart downloads: $used of $cap (manual downloads are not counted)';
  }

  @override
  String smartPoolUsageNoCap(String used) {
    return 'Smart downloads: $used (manual downloads are not counted)';
  }

  @override
  String get smartDeleteFinished => 'Delete after finishing';

  @override
  String get smartDeleteFinishedSubtitle =>
      'Remove smart downloads once you have finished them. Pinned and manual downloads are never removed automatically.';

  @override
  String get smartWaitingWifi => 'Waiting for Wi-Fi';

  @override
  String get smartStorageFull =>
      'Smart storage is full — delete something manually or raise the limit. Manual downloads still work.';

  @override
  String get smartUnknownSize =>
      'Some smart downloads have unknown size (custom folder), so new smart downloads are paused until sizes are known. Delete the unknown-size download to clear the hold.';

  @override
  String get smartBudget => 'Download storage budget';

  @override
  String smartBudgetUsage(String used, String budget, String remaining) {
    return 'All downloads: $used of $budget ($remaining left, manual downloads count too)';
  }

  @override
  String smartBudgetUsageNoLimit(String used) {
    return 'All downloads: $used (manual downloads count too)';
  }

  @override
  String smartBudgetUnknown(int count) {
    return '$count with unknown size';
  }

  @override
  String get smartBudgetExceeded =>
      'Download budget reached — smart downloads are held. Delete something yourself or raise the budget; nothing is deleted automatically. Manual downloads still work.';

  @override
  String get smartBudgetUnknownSize =>
      'Some downloads have unknown size, so smart downloads are held until sizes are known or the budget is turned off. Manual downloads still work. Delete the unknown-size download to clear the hold.';

  @override
  String get smartCapCorrupt =>
      'The saved smart storage limit could not be read, so smart downloads are held. Use the − / + buttons to set a new limit or turn it off. Manual downloads still work.';

  @override
  String get smartBudgetCorrupt =>
      'The saved download budget could not be read, so smart downloads are held. Use the − / + buttons to set a new budget or turn it off. Manual downloads still work.';

  @override
  String get smartLimitsNote =>
      'Runs while the app is open. Chapters download one at a time in the foreground. Torrent and DASH sources follow the same limits as manual downloads.';

  @override
  String get smartPin => 'Pin (keep)';

  @override
  String get smartUnpin => 'Unpin';

  @override
  String get transferTitle => 'Move to another device';

  @override
  String get transferSubtitle =>
      'Library, history and profile over your home Wi-Fi';

  @override
  String get transferReceiveHere => 'Receive on this device';

  @override
  String get transferSendFromHere => 'Send from this device';

  @override
  String get transferSendToDevice => 'Send to a device showing a QR code';

  @override
  String get transferReceiveFromDevice =>
      'Receive from a device showing a QR code';

  @override
  String get transferChooseProfile => 'Profile to send';

  @override
  String get transferSourcesNote =>
      'Extensions and sources do not move. Install them again on the new device. Logins and tokens never move.';

  @override
  String get transferIncognitoNote =>
      'Incognito is on. Your existing history will still be sent if you continue.';

  @override
  String get transferScanQr => 'Scan QR code';

  @override
  String get transferShowQrHint =>
      'On the other device, open Move to another device and scan this code.';

  @override
  String transferExpiresIn(int seconds) {
    return 'Code expires in $seconds seconds';
  }

  @override
  String get transferWaiting => 'Waiting for the other device…';

  @override
  String get transferSasTitle => 'Check the code';

  @override
  String transferSasBody(String peer) {
    return 'Both devices must show the same code. Connected to $peer.';
  }

  @override
  String get transferSasMatch => 'Codes match';

  @override
  String get transferSasReject => 'Codes do not match';

  @override
  String get transferPreviewTitle => 'Review before moving';

  @override
  String transferPreviewNew(int count) {
    return '$count new items';
  }

  @override
  String transferPreviewUpdated(int count) {
    return '$count updated by newer history';
  }

  @override
  String transferPreviewExisting(int count) {
    return '$count already here';
  }

  @override
  String transferPreviewConflicts(int count) {
    return '$count conflicts kept as-is here';
  }

  @override
  String transferPreviewRejected(int count) {
    return '$count items refused';
  }

  @override
  String transferPreviewSettings(int count) {
    return '$count settings differ';
  }

  @override
  String get transferApplySettings => 'Also apply the differing settings';

  @override
  String get transferTargetProfile => 'Put items in profile';

  @override
  String transferCreateProfile(String name) {
    return 'Create profile $name';
  }

  @override
  String get transferProfileNoPin =>
      'A moved profile arrives without a PIN. Lock it again on this device if you want.';

  @override
  String get transferCommit => 'Move items here';

  @override
  String get transferCancel => 'Cancel';

  @override
  String transferWorking(int done, int total) {
    return 'Moving… $done/$total';
  }

  @override
  String get transferDone =>
      'Done. Items were merged; nothing here was deleted.';

  @override
  String get transferDoneAlready =>
      'Already moved earlier. Nothing was applied twice.';

  @override
  String get transferFailed => 'Transfer failed. Nothing was changed.';

  @override
  String get transferErrorExpired =>
      'This transfer code expired or was already used. Create a new QR code.';

  @override
  String get transferErrorRefused =>
      'The transfer was refused. Nothing was changed.';

  @override
  String get transferErrorTimeout =>
      'The transfer timed out. Nothing was changed.';

  @override
  String get transferErrorBadQr =>
      'That QR code does not match. Create a new QR code.';

  @override
  String get transferErrorUpdate =>
      'Update Hutatsu on both devices to move data between them.';

  @override
  String get transferErrorTooLarge =>
      'This library is too large to move in one transfer.';

  @override
  String get transferErrorDisconnected =>
      'The other device disconnected. Nothing was changed.';

  @override
  String get transferErrorNoNetwork => 'Connect this device to Wi-Fi first.';

  @override
  String get transferNothing => 'Nothing new to move.';

  @override
  String transferDirectionSend(String peer) {
    return 'Sending to $peer';
  }

  @override
  String transferDirectionReceive(String peer) {
    return 'Receiving from $peer';
  }

  @override
  String get transferCommitting =>
      'Saving on this device… This step cannot be cancelled.';

  @override
  String get transferErrorAdoptFailed =>
      'Items were saved, but the profile could not be added. Restart the app and check your profiles.';

  @override
  String get transferGuestBucketNote =>
      'You are signed out: items go to guest data on this device, and no account profile is created.';

  @override
  String transferPreviewAdultRejected(int count) {
    return '$count adult items refused for a Kids profile';
  }

  @override
  String transferPreviewSenderKids(String value) {
    return 'Sender profile is Kids: $value';
  }

  @override
  String transferPreviewTargetKids(String value) {
    return 'Target profile is Kids: $value';
  }

  @override
  String get transferErrorPreviewStale =>
      'Data on this device changed during review. Nothing was changed; start the transfer again.';

  @override
  String get transferPairNote =>
      'One device shows the QR code and the other scans it with a phone camera. TV-to-TV and desktop are not supported.';

  @override
  String get smartCollections => 'Smart collections';

  @override
  String get newSmartCollection => 'New smart collection';

  @override
  String get editSmartCollection => 'Edit smart collection';

  @override
  String get smartCollectionNameHint => 'e.g. Unwatched action';

  @override
  String get smartLocalOnlyNote =>
      'Smart collections live on this device for this profile only. They do not sync to your account.';

  @override
  String get smartMatchAll => 'Match all rules';

  @override
  String get smartMatchAny => 'Match any rule';

  @override
  String get smartAddRule => 'Add rule';

  @override
  String get smartNoRules =>
      'No rules yet. A collection without rules matches nothing — add a rule to fill it.';

  @override
  String get smartRuleGenre => 'Genre';

  @override
  String get smartRuleWatchStatus => 'My status';

  @override
  String get smartRulePublicationStatus => 'Publication status';

  @override
  String get smartRuleCatalogueScore => 'Catalogue score (0-100)';

  @override
  String get smartRuleUserScore => 'My score';

  @override
  String get smartRuleYear => 'Release year';

  @override
  String get smartRuleSource => 'Source';

  @override
  String get smartRuleSavedFrom => 'Saved from';

  @override
  String get smartRuleMediaType => 'Type';

  @override
  String get smartRuleUnwatched => 'Not started yet';

  @override
  String get smartRuleStaleDays => 'Untouched for days';

  @override
  String smartStaleSummary(int days) {
    return 'Untouched for at least $days days';
  }

  @override
  String get smartGenreAnyNote =>
      'A title matches if it has any of the picked genres.';

  @override
  String get smartYearUnknownNote =>
      'Titles saved with a known release year can be judged; older saved titles without one count as unknown until you open their details again. Titles saved earlier, or whose source states no release year, cannot be judged by a year rule. Newly saved titles carry their year when the source provides one.';

  @override
  String get smartPreviewTitle => 'Preview';

  @override
  String smartPreviewMatched(int count) {
    return '$count titles match';
  }

  @override
  String smartPreviewUnknown(int count) {
    return '$count titles could not be judged (missing data)';
  }

  @override
  String smartPreviewGated(int count) {
    return '$count adult titles hidden by this profile';
  }

  @override
  String get smartPreviewEmpty => 'No titles match these rules yet.';

  @override
  String get smartPreviewAllUnknown =>
      'Nothing matched, and some titles could not be judged because their data is missing.';

  @override
  String get smartDeleteCollection => 'Delete smart collection';

  @override
  String smartDeleteConfirm(String name) {
    return 'Delete $name? Your titles stay; only this rule set goes.';
  }

  @override
  String get smartSaveFailed =>
      'Could not save. The name may be taken, or a limit was reached.';

  @override
  String smartRuleLimit(int count) {
    return 'At most $count rules per collection.';
  }

  @override
  String get smartMin => 'Min';

  @override
  String get smartMax => 'Max';

  @override
  String get smartDays => 'Days';

  @override
  String get smartInvalidRange => 'Enter a valid range (min not above max).';

  @override
  String get smartPickValues => 'Pick values';

  @override
  String get smartCustomValueHint => 'Add your own value';

  @override
  String get smartRemoveRule => 'Remove rule';

  @override
  String smartMoreTitles(int count) {
    return 'and $count more';
  }

  @override
  String get smartPubOngoing => 'Ongoing';

  @override
  String get smartPubCompleted => 'Completed';

  @override
  String get smartPubHiatus => 'Hiatus';

  @override
  String get smartPubCancelled => 'Cancelled';

  @override
  String get smartPubUnknown => 'Unknown';

  @override
  String get smartTypeManga => 'Manga';

  @override
  String get smartTypeNovel => 'Novel';

  @override
  String get smartUnreadableNote =>
      'Smart collections on this device could not be read (they may come from a newer version). They are kept untouched; creating or editing is paused.';

  @override
  String get smartCorruptNote =>
      'Some smart collections on this device could not be read and are kept untouched. The ones shown still work, and creating or editing is not paused.';

  @override
  String smartOrderTruncated(int count) {
    return '$count matched titles could not be included in the remembered order (limit reached or unusable id).';
  }

  @override
  String get becauseYou => 'Because You…';

  @override
  String becauseYouFinished(String title, String genres) {
    return 'Because you finished $title · $genres';
  }

  @override
  String becauseYouWatching(String title, String genres) {
    return 'Because you\'re watching $title · $genres';
  }

  @override
  String becauseYouReading(String title, String genres) {
    return 'Because you\'re reading $title · $genres';
  }

  @override
  String get becauseYouToggleSubtitle =>
      'Personal picks from genres you finished, follow, or dropped, worked out on this device.';

  @override
  String get liveActivityDownloading => 'Downloading';

  @override
  String get liveActivityNowPlaying => 'Now playing';

  @override
  String get liveActivityPaused => 'Paused';

  @override
  String get liveActivityQueued => 'Waiting to download';

  @override
  String liveActivityDownloadsCount(int count) {
    return '$count downloads';
  }

  @override
  String get liveActivityShowTitles => 'Show titles in Live Activity';

  @override
  String get liveActivityShowTitlesBody =>
      'Allow proven-safe titles on the iOS Lock Screen and Dynamic Island. Downloads and sensitive titles always stay generic.';

  @override
  String get liveActivityFinalizing => 'Processing…';

  @override
  String get liveActivityStale => 'Open Hutatsu to refresh';

  @override
  String get liveActivityReconnect => 'Open Hutatsu to reconnect';

  @override
  String get liveActivityTvRemote => 'TV remote';

  @override
  String get siriSpotlightTitle => 'Siri & Spotlight';

  @override
  String get siriSpotlightBody =>
      'Let Siri and Shortcuts continue watching or search titles, and index your library in Spotlight. Adult titles, Kids-unproven titles and incognito are never indexed.';

  @override
  String get spotlightInLibrary => 'In your Hutatsu library';

  @override
  String get siriNothingToContinue => 'Nothing to continue yet';

  @override
  String get bgTasksTitle => 'Background checks & downloads';

  @override
  String get bgTasksBody =>
      'Let iOS wake Hutatsu to check for new episodes and continue smart downloads. iOS decides if and when this runs — timing is never guaranteed, and it never runs for Kids profiles or incognito.';

  @override
  String get bgWifiOnlyTitle => 'Background downloads on Wi-Fi only';

  @override
  String get bgWifiOnlyBody =>
      'Continue downloads in the background only on Wi-Fi, and pause them on low battery or Low Power Mode.';

  @override
  String get widgetShowTitles => 'Show titles in widget';

  @override
  String get widgetShowTitlesBody =>
      'Allow the continue-watching widget to show the title and cover. Kids profiles and sensitive titles always stay generic; incognito clears it.';

  @override
  String get widgetAddTitle => 'Add Continue widget';

  @override
  String get widgetAddBody =>
      'Ask the launcher to pin the continue-watching widget. Some launchers do not support this; Kids profiles and incognito cannot add it.';

  @override
  String get widgetAddUnsupported =>
      'This launcher cannot add the widget. Long-press the home screen and add it from the widget list instead.';

  @override
  String get widgetStatusChecking => 'Checking installed widgets…';

  @override
  String get widgetStatusUnknown => 'Installed widgets: unknown';

  @override
  String widgetInstalledCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Continue widgets installed',
      one: '$count Continue widget installed',
    );
    return '$_temp0';
  }

  @override
  String get widgetAddRequested =>
      'Launcher asked — confirm there to add the widget. It is not installed yet.';

  @override
  String get shareExtensionTitle => 'Share to Hutatsu';

  @override
  String get shareExtensionBody =>
      'Let the share sheet send links and text to Hutatsu to search or save. Kids profiles receive nothing; incognito can search but never save.';

  @override
  String get savedLinksTitle => 'Saved links';

  @override
  String get savedLinksEmpty =>
      'No saved links yet. Share a link to Hutatsu from another app and choose Save.';

  @override
  String get savedLinkSaved => 'Link saved';

  @override
  String get widgetOpenToContinue => 'Open Hutatsu to continue';

  @override
  String get widgetEpisode => 'Episode';

  @override
  String widgetEpisodeNumber(String number) {
    return 'Episode $number';
  }

  @override
  String widgetMinutesLeft(int minutes) {
    return '$minutes min left';
  }

  @override
  String get widgetUnderMinuteLeft => 'under a minute left';

  @override
  String get analyticsTitle => 'Usage analytics';

  @override
  String get analyticsBody =>
      'Screen names plus Firebase app/device/session data; device-wide, off for guests, Kids, and incognito';

  @override
  String get analyticsDisclosure =>
      'When this is on and you are signed in with a non-Kids profile, Hutatsu sends Google Firebase the names of app screens (for example /settings) plus Firebase\'s automatic app, device, and session data. It also sends detail-page funnel stages (view/play/download/favorite, outcome, content category, phone/TV, hero/episode/detail page) as fixed labels only; the same labels may appear as breadcrumbs in crash reports. Titles, searches, account names or IDs, and profile IDs are not sent. Guests, Kids profiles, and incognito always stay off. Turning this off stops further collection and clears queued Analytics data on this device; data already sent to Google cannot be recalled from the app. Turning on the crash-report opt-out also stops these funnel stages and breadcrumbs, and turning this switch off also stops the funnel breadcrumbs in crash reports. This switch controls Analytics and Performance Monitoring, not crash reports or notifications.';

  @override
  String get appCheckTitle => 'App integrity check (monitor mode)';

  @override
  String get appCheckBody =>
      'Firebase App Check verifies this is a genuine Hutatsu app; monitor only, never blocks features';

  @override
  String get appCheckDisclosure =>
      'When you are signed in with a non-Kids profile and incognito is off, Hutatsu asks Google Firebase App Check to verify that requests come from a genuine, untampered copy of the app (Play Integrity on Android, App Attest/DeviceCheck on iOS). This is monitor mode only: nothing is blocked, and if verification fails the app keeps working as usual. No titles, searches, account or profile IDs are sent. Guests, Kids profiles, and incognito never start it; if you switch to one of those after it has started, Hutatsu stops requesting new tokens until you switch back or restart the app. On Apple TV it is unavailable and stays off.';

  @override
  String get performanceTitle => 'Performance monitoring';

  @override
  String get performanceBody =>
      'Static startup and screen-render timing traces; same switch as Analytics, off for guests, Kids, and incognito';

  @override
  String get performanceDisclosure =>
      'When you are signed in with a non-Kids profile, incognito is off, and the Analytics switch above is on, Hutatsu sends Google Firebase Performance Monitoring timing traces with static names only (app startup and screen rendering) plus Firebase\'s automatic app and device performance data. Automatic network-request monitoring is disabled, and titles, searches, URLs, account or profile IDs, and custom attributes are not sent. Guests, Kids profiles, incognito, and turning the Analytics switch off always keep it off; switching to one of those stops collection and discards any trace in progress, but data already sent to Google cannot be recalled from the app. On Apple TV it is unavailable and stays off.';

  @override
  String get sourceTransparencyTitle => 'Sources & quality';

  @override
  String get sourceTransparencyBody =>
      'What each source reports for this episode. Unknown means it has not been checked yet, not that it is missing.';

  @override
  String get checkSources => 'Check sources';

  @override
  String get checkingSources => 'Checking sources…';

  @override
  String get sourceAvailable => 'Available';

  @override
  String get sourceUnavailable => 'Not available';

  @override
  String get sourceHealthUnknown => 'Not checked yet';

  @override
  String get sourceResponding => 'Responding';

  @override
  String get sourceRespondingSlowly => 'Responding slowly';

  @override
  String get sourceSkipped => 'Skipped for now';

  @override
  String get sourceRateLimited => 'Rate-limited — try again later';

  @override
  String get sourceQualityUnknown => 'Quality unknown';

  @override
  String sourceQualityList(String qualities) {
    return 'Quality: $qualities';
  }

  @override
  String get sourceSubtitlesUnknown => 'Subtitles unknown';

  @override
  String get sourceSubtitlesNone => 'No subtitles reported';

  @override
  String sourceSubtitlesList(String languages) {
    return 'Subtitles: $languages';
  }

  @override
  String get lastSuccessfulSource => 'Last successful source';

  @override
  String lastSuccessfulSourceValue(String name, String time) {
    return '$name · $time';
  }

  @override
  String lastSuccessfulSourceQuality(String name, String quality, String time) {
    return '$name · $quality · $time';
  }

  @override
  String get sourceTransparencyEmpty => 'No sources to show yet';

  @override
  String sourceTransparencyRetryAt(String time) {
    return 'Try again after $time';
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
    return 'Checked $time';
  }

  @override
  String get detailHandoffOffer =>
      'Continue where you left off on your other device';

  @override
  String get detailHandoffFromTv => 'From your TV';

  @override
  String get detailHandoffFromPhone => 'From your phone';

  @override
  String get detailHandoffOpen => 'Open';

  @override
  String get detailHandoffConflict =>
      'Both devices saved a different place. Which one should win?';

  @override
  String get detailHandoffKeepMine => 'Keep this device';

  @override
  String get detailHandoffKeepOther => 'Use the other device';

  @override
  String get webtoonPageGap => 'Webtoon page gap';

  @override
  String get findInChapter => 'Find in chapter';

  @override
  String get findInChapterHint => 'Search this chapter…';

  @override
  String get findInChapterNoResults => 'No results in this chapter';

  @override
  String findInChapterResults(int count) {
    return '$count results';
  }

  @override
  String get plugins => 'Plugins';

  @override
  String get pluginsSubtitle => 'Install and manage plugins for this profile';

  @override
  String get pluginNotRunningYet =>
      'Installed plugins do not run yet. Execution arrives in a later update; installing only records and verifies the plugin.';

  @override
  String get pluginInstalledEmpty => 'No plugins installed yet.';

  @override
  String get pluginOfficialRepo => 'Official Hutatsu repository';

  @override
  String get pluginOfficialRepoSubtitle => 'Plugins published by Hutatsu';

  @override
  String get pluginAddFromIndex => 'Add from index';

  @override
  String get pluginSideload => 'Install manually (sideload)';

  @override
  String get pluginIndexUrlLabel => 'Index URL (https)';

  @override
  String get pluginFetchIndex => 'Fetch index';

  @override
  String get pluginChooseFromIndex => 'Choose a plugin';

  @override
  String get pluginManifestPasteLabel => 'Paste plugin manifest (JSON)';

  @override
  String get pluginExpectedHashLabel => 'Expected SHA-256 hash';

  @override
  String get pluginSideloadWarning =>
      'Manual installs come from outside any index. Only continue if you trust the source and the hash matches what the publisher gave you.';

  @override
  String get pluginSideloadAck =>
      'I understand the risk of manual installation';

  @override
  String get pluginConsentTitle => 'Plugin permissions';

  @override
  String get pluginConsentBody =>
      'This plugin asks for the permissions below. Sensitive permissions need your explicit approval, one by one.';

  @override
  String get pluginSensitive => 'Sensitive';

  @override
  String get pluginUpdateConsentAck =>
      'I understand this update changes the plugin and its permissions, and it will be switched off for every profile.';

  @override
  String get pluginEnableForProfile => 'Enabled for this profile';

  @override
  String get pluginDisabled => 'Off';

  @override
  String get pluginUninstallTitle => 'Uninstall plugin?';

  @override
  String get pluginUninstallBody =>
      'The plugin, its verified artifact and its per-profile switches will be removed.';

  @override
  String get pluginProvenanceOfficial => 'Official index';

  @override
  String get pluginProvenanceCommunity => 'Community index';

  @override
  String get pluginProvenanceSideload => 'Manual install';

  @override
  String get pluginKindExtension => 'Extension';

  @override
  String get pluginKindPlayer => 'Player';

  @override
  String get pluginKindReader => 'Reader';

  @override
  String get pluginKindMetadata => 'Metadata';

  @override
  String get pluginKindSync => 'Sync';

  @override
  String get pluginCapCatalogProvide => 'Provide catalogue';

  @override
  String get pluginCapSearchProvide => 'Provide search';

  @override
  String get pluginCapMediaResolve => 'Resolve media URLs';

  @override
  String get pluginCapPlaybackProvide => 'Provide playback';

  @override
  String get pluginCapSubtitleProvide => 'Provide subtitles';

  @override
  String get pluginCapChapterProvide => 'Provide chapters';

  @override
  String get pluginCapPageProvide => 'Provide pages';

  @override
  String get pluginCapTtsProvide => 'Provide text-to-speech';

  @override
  String get pluginCapDictionaryProvide => 'Provide dictionary';

  @override
  String get pluginCapReadingModeProvide => 'Provide reading modes';

  @override
  String get pluginCapMetadataProvide => 'Provide metadata';

  @override
  String get pluginCapSyncRead => 'Read sync data';

  @override
  String get pluginCapSyncWrite => 'Write sync data';

  @override
  String get pluginCapTrackerSyncProvide => 'Sync with trackers';

  @override
  String get pluginCapBackupProvide => 'Provide backup';

  @override
  String get pluginCapNetworkFetch => 'Fetch data from the network';

  @override
  String get pluginCapOwnStorage => 'Use its own storage';

  @override
  String get pluginCapDownloadWrite => 'Write downloads';

  @override
  String get pluginCapNotificationShow => 'Show notifications';

  @override
  String get pluginKidsBlocked =>
      'Plugins are not available for Kids profiles.';

  @override
  String get pluginIncognitoBlocked =>
      'Plugins cannot be installed or switched on in incognito mode.';

  @override
  String get pluginIdentityBlocked =>
      'Your profile is not loaded yet, so plugins are unavailable.';

  @override
  String get pluginAdultToggleNeeded =>
      'This plugin is for adults. Turn on the 18+ toggles in Privacy first.';

  @override
  String get pluginHashMismatch =>
      'The downloaded file does not match its SHA-256 hash, so nothing was installed.';

  @override
  String get pluginFetchFailed =>
      'The plugin source could not be reached. Nothing was changed.';

  @override
  String get pluginIndexInvalid =>
      'That index is not a valid plugin index. Nothing was installed.';

  @override
  String get pluginManifestInvalid =>
      'That manifest is not valid. Nothing was installed.';

  @override
  String get pluginAlreadyInstalled => 'This plugin is already installed.';

  @override
  String get pluginNotInstalled => 'This plugin is not installed.';

  @override
  String get pluginTooMany =>
      'Too many plugins are installed. Uninstall one first.';

  @override
  String get pluginInstalledBadge => 'Installed';

  @override
  String get pluginUpdateBadge => 'Update available';

  @override
  String get pluginDetailManifestHash => 'Manifest SHA-256';

  @override
  String get pluginDetailArtifactHash => 'Artifact SHA-256';

  @override
  String get pluginDetailEntryHash => 'Entry SHA-256 (pinned)';

  @override
  String get pluginDetailIndexSource => 'Index source';

  @override
  String get pluginDetailAuthor => 'Author';

  @override
  String get pluginUnknownAuthor => 'Unknown';

  @override
  String get pluginNsfwBadge => '18+';

  @override
  String get pluginStoreCorrupt =>
      'Some saved plugin records are damaged. Installing, updating, and enabling are paused, but disabling and uninstalling still work.';

  @override
  String get pluginNoChange => 'This plugin is already up to date.';

  @override
  String get pluginConsentNeeded =>
      'Approve every sensitive permission to continue.';

  @override
  String get pluginGateRejected =>
      'This plugin was refused by the safety checks. Nothing was changed.';

  @override
  String get pluginVersionTooOld =>
      'This plugin needs a newer version of Hutatsu.';

  @override
  String get pluginUrlRejected =>
      'That address is not an allowed public https address.';

  @override
  String get pluginSideloadHashNeeded =>
      'Manual install needs the exact SHA-256 hash from the publisher.';

  @override
  String get pluginWorking => 'Working…';

  @override
  String get pluginDetailVersion => 'Version';

  @override
  String get pluginDetailKind => 'Type';

  @override
  String get pluginDetailSource => 'Source';

  @override
  String get pluginDisableAction => 'Switch off';

  @override
  String get pluginDetailArtifactHost => 'Artifact host';

  @override
  String get pluginDetailEntryHost => 'Entry host';

  @override
  String get pluginDetailHomepage => 'Homepage';

  @override
  String get pluginDetailArtifactPath => 'Artifact path';

  @override
  String get pluginDetailEntryPath => 'Entry path';

  @override
  String get trailer => 'Trailer';

  @override
  String get gallery => 'Gallery';

  @override
  String get posterArtwork => 'Poster artwork';

  @override
  String get backdropArtwork => 'Backdrop artwork';

  @override
  String get personalNotesTitle => 'Your notes & rating';

  @override
  String get personalLocalOnly =>
      'Only on this device, only for this profile. Never synced or sent anywhere.';

  @override
  String get personalRating => 'Your rating';

  @override
  String get personalNotRated => 'Not rated yet';

  @override
  String get personalNote => 'Note';

  @override
  String get personalNoteEmpty =>
      'No note yet. Add what you want to remember about this title.';

  @override
  String get personalTags => 'Your tags';

  @override
  String get personalTagsHint => 'Separated by commas, e.g. favorite, rewatch';

  @override
  String get personalEpisodeNotes => 'Episode notes';

  @override
  String get personalChapterNotes => 'Chapter notes';

  @override
  String get personalEdit => 'Edit notes & rating';

  @override
  String get personalDeleteConfirm =>
      'Delete your rating, notes and tags for this title? This only removes them from this profile on this device.';

  @override
  String get statsPersonalTitle =>
      'Your ratings & notes (all time, this profile)';

  @override
  String statsPersonalRated(int count) {
    return 'Titles you rated: $count';
  }

  @override
  String statsPersonalAverage(String value) {
    return 'Your average rating: $value / 10';
  }

  @override
  String statsPersonalNotes(int count) {
    return 'Notes you wrote: $count';
  }

  @override
  String get detailWatched => 'Watched';

  @override
  String get detailNotWatched => 'Not watched';

  @override
  String get detailRead => 'Read';

  @override
  String get detailNotRead => 'Not read';

  @override
  String get detailMute => 'Mute';

  @override
  String get detailUnmute => 'Unmute';

  @override
  String get detailPlayTrailer => 'Play trailer';

  @override
  String get detailPauseTrailer => 'Pause trailer';

  @override
  String get detailTrailerFullscreen => 'Open trailer fullscreen';

  @override
  String detailRating(String value) {
    return 'Rating $value';
  }

  @override
  String get detailRatingUnknown => 'Rating unknown';

  @override
  String get detailYearUnknown => 'Year unknown';

  @override
  String get detailGenreUnknown => 'Genre unknown';

  @override
  String detailRatingValue(String value) {
    return 'Rating $value';
  }

  @override
  String detailYearValue(String value) {
    return 'Year $value';
  }

  @override
  String detailGenresValue(String value) {
    return 'Genres $value';
  }

  @override
  String get detailKidsBlockedTitle => 'Not available for Kids profiles';

  @override
  String get detailKidsBlockedBody =>
      'This title is marked for adults, so it stays hidden in a Kids profile.';

  @override
  String get unwatchedOnly => 'Unwatched only';

  @override
  String get unreadOnly => 'Unread only';

  @override
  String get sortAscending => 'Sort ascending';

  @override
  String get sortDescending => 'Sort descending';

  @override
  String get previousSeason => 'Previous season';

  @override
  String get nextSeason => 'Next season';

  @override
  String get markAllWatched => 'Mark all as watched';

  @override
  String get markAllRead => 'Mark all as read';

  @override
  String markAllWatchedQuestion(int count) {
    return 'Mark $count episodes as watched?';
  }

  @override
  String markAllReadQuestion(int count) {
    return 'Mark $count chapters as read?';
  }

  @override
  String bulkMarkSeasonWarning(int season) {
    return 'This marks every available episode in season $season that is not already watched. You can undo it from the menu afterwards, but tracker progress, if synced, will not be undone.';
  }

  @override
  String get bulkMarkListWarning =>
      'This marks every available item in this list that is not already finished. You can undo it from the menu afterwards, but tracker progress, if synced, will not be undone.';

  @override
  String get undoBulkMark => 'Undo bulk mark';

  @override
  String get bulkMarkUndone => 'Bulk mark undone';

  @override
  String get undoBulkMarkUnavailable =>
      'Undo is no longer available for that mark';

  @override
  String get allEpisodesWatched => 'All episodes watched';

  @override
  String get allChaptersRead => 'All chapters read';

  @override
  String get remoteConfigTitle => 'Remote configuration';

  @override
  String get remoteConfigDisclosure =>
      'Hutatsu can download non-personal feature flags and kill switches (for example a maintenance switch) from Firebase Remote Config. No account, profile, title, or search data is sent, and nothing is targeted at you personally. Downloading only happens for a signed-in adult profile with incognito off; guest, Kids, and incognito never download. Firebase receives the app installation and basic device details needed to serve the configuration. Turn this off to stop downloads on this device — the app then uses safe local defaults. Turning it back on needs a signed-in adult profile. This switch controls only Remote Config, not crash reports or notifications.';

  @override
  String get remoteConfigStatusActive => 'Active — checked for this profile';

  @override
  String get remoteConfigStatusClosed =>
      'Off right now — local defaults in use';

  @override
  String get remoteConfigStatusFetching => 'Checking for updates…';

  @override
  String get remoteConfigStatusFailed =>
      'Couldn\'t download — local defaults in use';

  @override
  String get remoteConfigStatusUnsupported => 'Not available on this device';

  @override
  String get crashReportsTitle => 'Crash reports';

  @override
  String get crashReportsDisclosure =>
      'If Hutatsu crashes or hits a serious error, a report is sent to Google Firebase Crashlytics with only the error type, stack trace, app version, device model and OS, and static context such as the current screen name and content mode. Titles, searches, URLs, and account or profile IDs are not sent. Reporting only happens for a signed-in adult profile with incognito off; guest, Kids, and incognito never report. Turn this off to stop crash reporting on this device and delete unsent reports; reports already sent cannot be taken back. Turning it back on needs a signed-in adult profile. This switch controls only crash reports.';

  @override
  String get crashReportsStatusActive => 'Active — reporting for this profile';

  @override
  String get crashReportsStatusClosed => 'Off right now — nothing is reported';

  @override
  String get crashReportsStatusFailed =>
      'Couldn\'t start — nothing is reported';

  @override
  String get crashReportsStatusUnsupported => 'Not available on this device';

  @override
  String get pushNotificationsTitle => 'Push notifications';

  @override
  String get pushNotificationsDisclosure =>
      'Hutatsu can receive broadcast notifications (news and updates) through Firebase Cloud Messaging. This device subscribes to a general announcements topic; no account, profile, title, or search data is sent, and notifications are not targeted at you personally. Firebase receives the app installation and basic device details needed to deliver notifications. Subscribing only happens for a signed-in adult profile with incognito off; guest, Kids, and incognito never subscribe, and switching to them unsubscribes this device and deletes its notification token. Turn this off to stop broadcast notifications on this device. Turning it back on needs a signed-in adult profile. This switch controls only broadcast notifications, not episode alerts, crash reports, or Remote Config.';

  @override
  String get pushNotificationsStatusActive =>
      'Active — subscribed for this profile';

  @override
  String get pushNotificationsStatusClosed => 'Off right now — not subscribed';

  @override
  String get pushNotificationsStatusPermissionDenied =>
      'Blocked — notification permission is denied in system settings';

  @override
  String get pushNotificationsStatusFailed =>
      'Couldn\'t start — not subscribed';

  @override
  String get pushNotificationsStatusUnsupported =>
      'Not available on this device';

  @override
  String get releaseScheduleTitle => 'Release schedule';

  @override
  String get releaseScheduleUnknown =>
      'No confirmed release schedule from the source yet.';

  @override
  String releaseScheduleNext(int episode, String when) {
    return 'Episode $episode · $when';
  }

  @override
  String releaseScheduleIn(String countdown) {
    return 'in $countdown';
  }

  @override
  String get releaseScheduleReleased =>
      'Already released — the next schedule is not known yet.';

  @override
  String releaseScheduleSource(String source) {
    return 'Source: $source';
  }

  @override
  String get releaseScheduleStale => 'This schedule data may be out of date.';

  @override
  String get releaseScheduleFreshnessUnknown =>
      'How fresh this schedule is is unknown.';

  @override
  String get releaseScheduleNotify => 'Notify me at release';

  @override
  String get releaseScheduleNotifyOn =>
      'Release notification on for this profile.';

  @override
  String get releaseScheduleNotifyOff => 'Release notification off.';

  @override
  String get releaseScheduleNotifyUnavailable =>
      'Sign in with a non-Kids profile and incognito off to get release notifications.';

  @override
  String get releaseScheduleGenericTitle => 'A subscribed episode is out';

  @override
  String releaseScheduleBody(int episode) {
    return 'Episode $episode is out now';
  }

  @override
  String becauseYouWatched(String title, String genres) {
    return 'Because you watched $title · $genres';
  }

  @override
  String becauseYouRead(String title, String genres) {
    return 'Because you read $title · $genres';
  }

  @override
  String get statsBusiestDay => 'Busiest day';

  @override
  String get statsFavoriteWeekday => 'Favorite day of the week';

  @override
  String get statsAveragePerActiveDay => 'Average per active day';

  @override
  String statsActiveDays(int count) {
    return 'Active days: $count';
  }

  @override
  String get statsPrevPeriodTitle =>
      'Compared with the same stretch of the previous period';

  @override
  String statsPrevDeltaPercent(String percent) {
    return '$percent% total credited time (recorded + estimated) so far, vs the same stretch of the previous period';
  }

  @override
  String get statsPrevNoComparison =>
      'No credited time in the same stretch of the previous period to compare with yet.';

  @override
  String statsPrevRecorded(String duration) {
    return 'Same stretch of previous period, recorded time: $duration';
  }

  @override
  String statsPrevEstimated(String duration) {
    return 'Same stretch of previous period, estimated time: $duration';
  }

  @override
  String statsPrevEpisodes(int count) {
    return 'Same stretch of previous period, episodes finished: $count';
  }

  @override
  String statsPrevChapters(int count) {
    return 'Same stretch of previous period, chapters finished: $count';
  }

  @override
  String get statsMonthlyTrend => 'Last 6 months (current month so far)';

  @override
  String statsTrendMonthLabel(String month, String recorded, String estimated) {
    return '$month: recorded $recorded, estimated $estimated';
  }

  @override
  String get statsTopGenres => 'Top genres';

  @override
  String get statsTopTitles => 'Top titles';

  @override
  String get statsKidsGateNote =>
      'Kids profile: only titles verified as not adult are counted. Adult and unverified titles are excluded, device history is hidden, and sharing is off.';

  @override
  String statsKidsExcluded(int count) {
    return '$count adult or unverified records in this period were excluded.';
  }

  @override
  String get statsIncognitoNote =>
      'Incognito is on: these numbers are from before incognito, nothing new is being recorded, and sharing is off.';

  @override
  String get echoSleepEndOfTrack => 'End of track';

  @override
  String get echoEq => 'Equalizer';

  @override
  String get echoEqFlat => 'Flat';

  @override
  String get echoEqBass => 'Bass';

  @override
  String get echoEqVocal => 'Vocal';

  @override
  String get echoEqBright => 'Bright';

  @override
  String get echoEqPodcast => 'Podcast';

  @override
  String get echoEqNight => 'Night';

  @override
  String get echoCrossfade => 'Crossfade';

  @override
  String echoCrossfadeSeconds(int count) {
    return '$count sec';
  }

  @override
  String get echoGapless => 'Gapless';

  @override
  String get echoReplayGain => 'Replay Gain';

  @override
  String get echoLoudnessIntegrated => 'Integrated loudness';

  @override
  String get echoLoudnessTruePeak => 'True peak';

  @override
  String get echoLoudnessRange => 'Loudness range';

  @override
  String echoSleepRemaining(String time) {
    return 'Sleep in $time';
  }

  @override
  String get ratingUpper => 'RATING';

  @override
  String get sortHighestRated => 'Highest rated';

  @override
  String get searchRatingUnknownNote => 'some results have no rating';

  @override
  String get profileEditProfile => 'Edit profile';

  @override
  String get profileKidsProfile => 'Kids profile';

  @override
  String get profileAddBio => 'Add a bio';

  @override
  String get profileInProgress => 'In progress';

  @override
  String get profileRemote => 'Remote';

  @override
  String get profileRemoteHint => 'Control your TV with this phone';

  @override
  String profileSwitchProfile(String name) {
    return 'Switch profile: $name';
  }

  @override
  String profileAvatarSemantics(String name) {
    return '$name avatar';
  }

  @override
  String get profileMyListHint => 'Open your saved list';

  @override
  String get profileHistoryHint => 'Open your watch and reading history';

  @override
  String get profileChooseAvatar => 'Choose avatar';

  @override
  String get profileChangeAvatar => 'Change avatar';

  @override
  String get profileRemoveAvatar => 'Remove avatar';

  @override
  String get profileAvatarLabel => 'Profile avatar';

  @override
  String get profilePhotoFromGallery => 'Photo from gallery';

  @override
  String get profilePhotoFromGallerySubtitle =>
      'Choose an image on this device';

  @override
  String get profileAnimatedGifFile => 'Animated GIF file';

  @override
  String get profileAnimatedGifFileSubtitle => 'Choose a GIF on this device';

  @override
  String get profileSearchGifs => 'Search GIFs';

  @override
  String get profileSearchGifsSubtitle => 'Find an animated avatar online';

  @override
  String get profileAddProfile => 'Add profile';

  @override
  String get profileNewProfile => 'New profile';

  @override
  String get profileUploading => 'Uploading…';

  @override
  String get profileBio => 'Bio';

  @override
  String get profileBioHint => 'Add a short bio';

  @override
  String get profileBioTooLong => 'Bio is too long';

  @override
  String get profileCover => 'Profile cover';

  @override
  String get profileCoverSubtitle => 'Optional image for your profile';

  @override
  String get profileAddCover => 'Add cover';

  @override
  String get profileChangeCover => 'Change cover';

  @override
  String get profileRemoveCover => 'Remove cover';

  @override
  String get profileKidsSubtitle => 'Hide adult-rated catalogue titles';

  @override
  String get profileUsePrimarySources => 'Use primary sources';

  @override
  String get profileUsePrimarySourcesOnSubtitle =>
      'Shares the main profile\'s sources. Only it can add or remove them.';

  @override
  String get profileUsePrimarySourcesOffSubtitle =>
      'This profile keeps its own list of sources, starting empty.';

  @override
  String get profileKidsDisclaimer =>
      'Kids profiles hide adult-rated catalogue titles only when ratings are available. This is not a parental lock.';

  @override
  String get profileDeleteProfile => 'Delete profile';

  @override
  String get profileLockRequiredSubtitle => 'PIN required to open this profile';

  @override
  String get profileCouldNotUpdateAccountName =>
      'Could not update account name';

  @override
  String get profileCouldNotUpdateProfileName =>
      'Could not update profile name';

  @override
  String get profileCouldNotRestoreAccountName =>
      'Could not restore account name; check your connection';

  @override
  String get profileSavedOnDeviceSyncRetry =>
      'Saved on this device; cloud sync will retry.';

  @override
  String get profileGifTooLarge =>
      'This GIF is too large to optimize safely. Try a smaller file.';

  @override
  String get profileGifProcessFailed =>
      'Couldn’t process or upload this GIF. Try a smaller file or check your connection.';

  @override
  String get profileGifReadFailed => 'Could not read that GIF file.';

  @override
  String get profilePhotoUploadFailed => 'Couldn\'t upload photo';

  @override
  String get profileCoverSignIn => 'Sign in to upload a cover';

  @override
  String get profileCoverUploadFailed =>
      'Couldn\'t upload cover. Try another image.';

  @override
  String get profileActionChangeAvatar => 'change a profile avatar';

  @override
  String get profileActionUploadAvatar => 'upload a profile avatar';

  @override
  String get profileActionUploadCover => 'upload a profile cover';

  @override
  String get downloadStorageBudget => 'Storage budget';

  @override
  String get downloadBudgetNoLimit => 'No limit';

  @override
  String get downloadSkipsWatched =>
      'Watched and downloaded episodes are skipped';

  @override
  String downloadBudgetTrimmed(int count) {
    return '$count left out by budget';
  }

  @override
  String get downloadBlockedKids =>
      'Batch downloads are off for Kids profiles on this title';

  @override
  String get downloadBlockedAdult =>
      'Turn on adult titles in Settings to batch-download this title';

  @override
  String downloadNextVolume(int volume, int count) {
    return 'Volume $volume · $count chapters';
  }

  @override
  String get pluginKindDownload => 'Download';

  @override
  String get pluginCapDownloadPolicyProvide => 'Provide download policy';

  @override
  String get pluginExecutorTitle => 'Extension executor';

  @override
  String get pluginExecutorDeclarativeOnly =>
      'Declarative only: a verified plan is interpreted by Hutatsu; third-party code is never run.';

  @override
  String get pluginExecutorStatusIdle => 'Idle';

  @override
  String get pluginExecutorStatusRunning => 'Running';

  @override
  String get pluginExecutorStatusSucceeded => 'Succeeded';

  @override
  String get pluginExecutorStatusFailed => 'Failed';

  @override
  String get pluginExecutorStatusBlocked => 'Blocked';

  @override
  String get pluginExecutorLastOperation => 'Last operation';

  @override
  String get pluginExecutorOperationSearch => 'Search';

  @override
  String get pluginExecutorOperationDetail => 'Detail';

  @override
  String get pluginExecutorOperationEpisodes => 'Episodes';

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
  String get pluginKindCast => 'Cast';

  @override
  String get pluginCapCastProvide => 'Provide cast';

  @override
  String get suggestedRepoRateLimited => 'Rate limited (429)';

  @override
  String get suggestedRepoBlocked => 'Blocked';

  @override
  String get fineSpeed => 'Fine speed';

  @override
  String get audioEqualizer => 'Equalizer';

  @override
  String get eqPresetFlat => 'Flat';

  @override
  String get eqPresetBass => 'Bass';

  @override
  String get eqPresetVoice => 'Voice';

  @override
  String get eqPresetTreble => 'Treble';

  @override
  String get eqPresetNight => 'Night';

  @override
  String get eqPresetAnime => 'Anime';

  @override
  String get eqPresetCustom => 'Custom';

  @override
  String get abRepeat => 'A–B repeat';

  @override
  String get abRepeatOff => 'Loop a chosen stretch of this episode.';

  @override
  String get abRepeatStartSet => 'Start set';

  @override
  String get abRepeatSetStart => 'Set start (A)';

  @override
  String get abRepeatSetEnd => 'Set end (B)';

  @override
  String get abRepeatClear => 'Clear repeat';

  @override
  String abRepeatLoops(int count) {
    return '$count loops';
  }

  @override
  String get managedExtensions => 'Managed extensions';

  @override
  String get managedExtensionsDesc =>
      'Official Hutatsu extensions and community extensions in one catalog.';

  @override
  String get managedExtensionsOfficial => 'Official';

  @override
  String get managedExtensionsCommunity => 'Community';

  @override
  String get managedExtensionsSearch => 'Search extensions';

  @override
  String get managedExtensionsOfficialNote =>
      'Official per-site extensions are managed automatically. You do not need to enter anything.';

  @override
  String get managedExtensionsCommunityNote =>
      'Community extensions are not installed automatically. Choose what to download and install from this app.';

  @override
  String get managedExtensionsUnavailable =>
      'Extensions are unavailable for this profile or mode.';

  @override
  String get managedExtensionsIndexUnavailable =>
      'The managed extension index is not available yet. Nothing has been installed automatically.';

  @override
  String get managedExtensionsNoMatches =>
      'No extensions match your search or filter.';

  @override
  String get managedExtensionsManagedAutomatically => 'Managed automatically';

  @override
  String get managedExtensionsUnverified => 'Unverified';

  @override
  String get managedExtensionsAdult => '18+';

  @override
  String get managedExtTitle => 'Managed extensions';

  @override
  String managedExtHubCount(int count) {
    return '$count extension sources';
  }

  @override
  String get managedExtBlocked =>
      'Extensions are not available for this profile.';

  @override
  String get managedExtOffline =>
      'Offline: showing the last known catalog. New installs are paused.';

  @override
  String get managedExtNotPublished =>
      'The managed extension index is not published yet.';

  @override
  String get managedExtEmpty => 'No extension sources here yet.';

  @override
  String get managedExtOfficial => 'Official · auto-managed';

  @override
  String get managedExtUnverified => 'Community · unverified';

  @override
  String get managedExtOfficialFilter => 'Official';

  @override
  String get managedExtCommunityFilter => 'Community';

  @override
  String get managedExtOfficialSection =>
      'Official per site — managed automatically, nothing to enter';

  @override
  String get managedExtCommunitySection =>
      'Community — unverified, install it yourself only';

  @override
  String get managedExtAutoManaged => 'Managed automatically';

  @override
  String get managedExtNotInstalled => 'Not installed';

  @override
  String get managedExtEnabled => 'Enabled';

  @override
  String get managedExtDisabled => 'Disabled';

  @override
  String get managedExtInstalling => 'Installing…';

  @override
  String get managedExtFailed => 'Install failed';

  @override
  String get managedExtHealthUnknown => 'Health unknown';

  @override
  String get managedExtHealthHealthy => 'Healthy';

  @override
  String get managedExtHealthDegraded => 'Degraded';

  @override
  String get managedExtHealthDown => 'Down';

  @override
  String get managedExtHealthBlocked => 'Blocked';

  @override
  String get managedExtSelectInstall =>
      'Press OK to install it yourself (unverified)';

  @override
  String get managedExtSelectUpdate => 'Press OK to update it yourself';

  @override
  String get managedExtSelectRetry => 'Press OK to retry';

  @override
  String get managedExtSelectEnable => 'Press OK to enable';

  @override
  String get managedExtSelectDisable => 'Press OK to disable';

  @override
  String get managedExtInconsistent => 'Inconsistent source — actions disabled';

  @override
  String get managedExtDetailTitle => 'Extension details';

  @override
  String get managedExtDetailSelect => 'Press OK for details and permissions';

  @override
  String get managedExtTrust => 'Trust';

  @override
  String get managedExtSourceId => 'Source ID';

  @override
  String get managedExtSiteId => 'Site ID';

  @override
  String get managedExtIndexHost => 'Index host';

  @override
  String get managedExtIndexUrl => 'Index URL';

  @override
  String get managedExtAdultContent => 'Adult content (18+)';

  @override
  String get managedExtAutoUpdate => 'Automatic updates';

  @override
  String get managedExtManualOnly => 'Manual install only';

  @override
  String get managedExtRefreshHours => 'Refresh interval (hours)';

  @override
  String get managedExtPermissions => 'Permissions';

  @override
  String get managedExtPermissionsUnknown =>
      'Permissions unknown — what this extension can access has not been declared. Installing is blocked until they are known.';

  @override
  String get managedExtPermissionsNone => 'No permissions declared.';

  @override
  String get managedExtPermissionSensitive => 'Sensitive';

  @override
  String get managedExtSensitiveWarning =>
      'Warning: this extension requests sensitive permissions, marked below. They need your explicit approval.';

  @override
  String get managedExtCommunityWarning =>
      'Community extension — unverified. Hutatsu has not reviewed it. Install it only if you trust its source.';

  @override
  String get managedExtOfficialNote =>
      'Official per-site extension — verified by Hutatsu and managed automatically. Nothing to enter.';

  @override
  String get managedExtActionInstall => 'Install it yourself (unverified)';

  @override
  String get managedExtActionUpdate => 'Update it yourself';

  @override
  String get managedExtActionRetry => 'Retry install';

  @override
  String get managedExtActionEnable => 'Enable';

  @override
  String get managedExtActionDisable => 'Disable';

  @override
  String get managedExtPermCatalogProvide => 'Provide catalog';

  @override
  String get managedExtPermSearchProvide => 'Provide search';

  @override
  String get managedExtPermMediaResolve => 'Resolve media links';

  @override
  String get managedExtPermPlaybackProvide => 'Provide playback';

  @override
  String get managedExtPermSubtitleProvide => 'Provide subtitles';

  @override
  String get managedExtPermChapterProvide => 'Provide chapters';

  @override
  String get managedExtPermPageProvide => 'Provide pages';

  @override
  String get managedExtPermTtsProvide =>
      'Text-to-speech (reads your current text)';

  @override
  String get managedExtPermDictionaryProvide =>
      'Dictionary lookups (sees words you look up)';

  @override
  String get managedExtPermReadingModeProvide =>
      'Reading modes (sees what you read)';

  @override
  String get managedExtPermMetadataProvide => 'Provide metadata';

  @override
  String get managedExtPermSyncRead => 'Read your sync data';

  @override
  String get managedExtPermSyncWrite => 'Write your sync data';

  @override
  String get managedExtPermTrackerSyncProvide =>
      'Sync with trackers (watch/read status)';

  @override
  String get managedExtPermBackupProvide =>
      'Backup access (encrypted backup data)';

  @override
  String get managedExtPermNetworkFetch => 'Network access';

  @override
  String get managedExtPermOwnStorage => 'Own storage';

  @override
  String get managedExtPermDownloadWrite => 'Write downloads';

  @override
  String get managedExtPermDownloadPolicyProvide =>
      'Download policy (queue and budget, can only tighten)';

  @override
  String get managedExtPermNotificationPolicyProvide =>
      'Notification policy (triggers and quiet hours)';

  @override
  String get managedExtPermNotificationShow => 'Show notifications';

  @override
  String get managedExtPermCastProvide =>
      'Cast to devices (sends media and title)';

  @override
  String get managedExtPermLockPolicyProvide =>
      'Profile lock policy (can only tighten)';

  @override
  String get pluginInstallBannerTitle => 'Managed extensions';

  @override
  String get pluginInstallBannerBody =>
      'Only hash-verified declarative entries are interpreted by Hutatsu. Third-party code is never run. Extensions stay off until enabled per profile, and install is closed for Kids and incognito profiles.';

  @override
  String get detailSubtitleMatrixTitle => 'Subtitle languages';

  @override
  String detailSubtitleMatrixKnown(int known, int total) {
    return '$known of $total episodes checked';
  }

  @override
  String get detailSubtitleMatrixNote =>
      'Languages appear once an episode\'s source has been resolved or the episode downloaded. Unchecked episodes are unknown, not subtitle-free.';

  @override
  String get detailSubtitleFavourite => 'Favourite subtitle language';

  @override
  String get detailSubtitleNoFavourite => 'No favourite';

  @override
  String detailSubtitleOnlyFavourite(String language) {
    return 'Only episodes known to have $language';
  }

  @override
  String get detailSubtitleOnlyFavouriteGeneric =>
      'Only episodes with my favourite';

  @override
  String get detailSubtitleLanguageUnknown => 'Unknown language';

  @override
  String get detailSubtitleNoneKnown =>
      'No subtitle track on the checked source';

  @override
  String detailSubtitleNoFavouriteEpisodes(String language) {
    return 'No checked episode is known to have $language subtitles yet';
  }

  @override
  String get managedExtIndexLive =>
      'Catalog is up to date from the main index.';

  @override
  String get managedExtIndexMirror =>
      'Main index unreachable — showing the catalog from the backup mirror.';

  @override
  String get managedExtIndexCache =>
      'Offline — showing the last verified catalog saved on this device.';

  @override
  String get managedExtIndexBundled =>
      'Offline — showing the catalog bundled with the app.';

  @override
  String get managedExtIndexAllFailed =>
      'The extension catalog could not be loaded from any source.';

  @override
  String get managedExtIndexLoading => 'Loading the extension catalog…';

  @override
  String managedExtIndexAgeHours(int hours) {
    return 'Catalog data is $hours hours old.';
  }

  @override
  String managedExtIndexAgeDays(int days) {
    return 'Catalog data is $days days old.';
  }

  @override
  String get managedExtIndexStale => 'This catalog may be out of date.';

  @override
  String get managedExtRetryIndex => 'Retry loading the catalog';

  @override
  String managedExtRetryInMinutes(int minutes) {
    return 'Next retry in about $minutes minutes.';
  }

  @override
  String managedExtRetryInHours(int hours) {
    return 'Next retry in about $hours hours.';
  }

  @override
  String get managedExtRetryAutomatic => 'Hutatsu will retry automatically.';

  @override
  String managedExtQuarantinedCount(int count) {
    return '$count entries are quarantined and hidden until verified.';
  }

  @override
  String get managedExtFailureNetwork => 'The index could not be reached.';

  @override
  String get managedExtFailureInvalid =>
      'The index failed verification and was rejected.';

  @override
  String get managedExtFailureRollback =>
      'An older index was offered and rejected.';

  @override
  String get managedExtFailureStaleCache =>
      'The saved catalog was too old or damaged to use.';

  @override
  String get managedExtFailureNoSource => 'No catalog source is available.';

  @override
  String get managedExtPhoneSearchHint => 'Search extension sources';

  @override
  String get managedExtConfirmInstallTitle => 'Install unverified extension?';

  @override
  String get backupIncognitoClosed =>
      'Turn off incognito to export or restore a backup.';

  @override
  String get backupProfileStillLoading =>
      'Your profile is still loading. Try again in a moment.';

  @override
  String get backupWrongPasswordOrChanged =>
      'Wrong password, or the backup file was changed. Nothing was restored.';

  @override
  String get backupFingerprintMismatchNothingRestored =>
      'The fingerprint did not match. Nothing was restored.';

  @override
  String get backupContainsCredentialFieldsRefused =>
      'The backup contains credential fields and was refused.';

  @override
  String get backupEncryptedCouldNotBeUsed =>
      'That encrypted backup could not be used. Nothing was changed.';

  @override
  String get encryptedBackupSavedTitle => 'Encrypted backup saved';

  @override
  String get encryptedBackupKeepFingerprint =>
      'Keep this SHA-256 fingerprint with the file. Restoring will ask you to type it exactly.';

  @override
  String backupCredentialFieldsExcluded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count credential fields were excluded from the backup.',
      one: '$count credential field was excluded from the backup.',
    );
    return '$_temp0';
  }

  @override
  String get backupCouldNotSaveUnchanged =>
      'Could not save the backup. Your current data is unchanged.';

  @override
  String get saveLegacyPlaintextTitle => 'Save legacy plaintext backup?';

  @override
  String get saveLegacyPlaintextWarning =>
      'This file is NOT encrypted: anyone who gets it can read your sources, list and settings. Use the encrypted backup unless you need the old format.';

  @override
  String get savePlaintextLabel => 'Save plaintext';

  @override
  String get restoreLegacyPlaintextTitle => 'Restore legacy plaintext backup?';

  @override
  String get restoreLegacyPlaintextWarning =>
      'This is an old unencrypted backup file. Only restore it if you created it yourself and trust where it came from.';

  @override
  String get restoreLabel => 'Restore';

  @override
  String get createBackupSection => 'Create a backup';

  @override
  String get saveEncryptedBackupFile => 'Save encrypted backup file';

  @override
  String get saveEncryptedBackupSubtitle =>
      'Password-protected file with a SHA-256 fingerprint to verify on restore';

  @override
  String get saveLegacyPlaintextFile => 'Save legacy plaintext file';

  @override
  String get saveLegacyPlaintextSubtitle =>
      'Old unencrypted format — anyone with the file can read it';

  @override
  String get restoreBackupSection => 'Restore a backup';

  @override
  String get passwordsDoNotMatch => 'Passwords do not match.';

  @override
  String get encryptedBackupPasswordTitle => 'Encrypted backup password';

  @override
  String get unlockEncryptedBackupTitle => 'Unlock encrypted backup';

  @override
  String get encryptedBackupPasswordBody =>
      'This password encrypts the whole backup file. Hutatsu does not store it and cannot recover it — without it the backup cannot be restored.';

  @override
  String get unlockEncryptedBackupBody =>
      'Enter the password used when this encrypted backup was saved. Nothing is restored yet.';

  @override
  String get confirmPasswordLabel => 'Confirm password';

  @override
  String get backupPinMismatchError =>
      'That does not match the backup fingerprint. Nothing was restored.';

  @override
  String get backupPinFieldLabel => 'Type the SHA-256 fingerprint to apply';

  @override
  String get confirmEncryptedBackupTitle => 'Confirm encrypted backup';

  @override
  String get confirmEncryptedBackupBody =>
      'The backup was decrypted but NOT applied. Check this SHA-256 fingerprint against the one shown when the backup was created, then type it exactly to restore.';

  @override
  String get protectAddonBackupTitle => 'Protect addon backup';

  @override
  String get unlockAddonBackupTitle => 'Unlock addon backup';

  @override
  String get protectAddonBackupBody =>
      'Addon URLs may contain private account tokens. Keep this password to restore them on another device.';

  @override
  String get unlockAddonBackupBody =>
      'Enter the password used when this backup was saved.';

  @override
  String get backupFormatNotHutatsu => 'This isn\'t a Hutatsu backup.';

  @override
  String get backupFormatNewerVersion => 'Made by a newer version of Hutatsu.';

  @override
  String get backupFormatAddonUnsupported =>
      'This build cannot restore the addon backup.';

  @override
  String continueWithProvider(String provider) {
    return 'Continue with $provider';
  }

  @override
  String get orDivider => 'or';

  @override
  String get providerSignInUnavailable =>
      'That sign-in option is not available. Use email instead.';

  @override
  String get providerSignInFailed =>
      'Could not start that sign-in. Try again or use email.';

  @override
  String get completeVerification => 'Please complete the verification below';

  @override
  String get tooManyAuthAttempts =>
      'Too many attempts. Please try again later.';

  @override
  String get signOutOtherDevices => 'Sign out other devices';

  @override
  String get signOutOtherDevicesConfirm =>
      'This signs your account out on every other device, including TVs. This device stays signed in. Other devices may keep access until their current session token expires.';

  @override
  String get signOutEverywhere => 'Sign out everywhere';

  @override
  String get signOutEverywhereConfirm =>
      'This signs your account out on every device, including this one. Other devices may keep access until their current session token expires.';

  @override
  String get otherDevicesSignedOut => 'Other devices have been signed out';

  @override
  String get sessionRevokeFailed =>
      'Could not sign out other devices. Check your connection and try again.';

  @override
  String get downloadsHutatsu => 'Downloads › Hutatsu';

  @override
  String get openHutatsuOnYourNphoneAndScan =>
      'Open Hutatsu on your\\nphone and scan';

  @override
  String
  get onTheHutatsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR =>
      'On the Hutatsu app on your phone, open\\n\"Pair a TV\" and enter this code — or scan the QR.';

  @override
  String get openHutatsuOnYourTVAndSignInWithYourPhoneToSeeIt =>
      'Open Hutatsu on your TV and sign in with your phone to see it.';

  @override
  String get reopenHutatsuToSeeRestoredLibrarySources =>
      'Reopen Hutatsu to see restored library & sources.';

  @override
  String get hutatsuProviders => 'Hutatsu providers';

  @override
  String get addHutatsuRepo => 'Add Hutatsu repo';

  @override
  String get savedToDownloadsHutatsu => 'Saved to Downloads › Hutatsu';

  @override
  String get hutatsu => 'Hutatsu';

  @override
  String get danmakuShortLabel => 'Danmaku';

  @override
  String get mfaTitle => 'Two-factor authentication';

  @override
  String get mfaSubtitle => 'Protect sign-in with an authenticator code';

  @override
  String get mfaStatusOn => 'On — a code is required at sign-in';

  @override
  String get mfaStatusOff => 'Off';

  @override
  String get mfaStatusUnknown => 'Status unavailable';

  @override
  String get mfaEnable => 'Turn on';

  @override
  String get mfaDisable => 'Turn off';

  @override
  String get mfaEnabledMessage =>
      'Two-factor authentication is on. Other devices have been signed out.';

  @override
  String get mfaDisabledMessage => 'Two-factor authentication is off.';

  @override
  String get mfaScanQr =>
      'Scan this QR code with your authenticator app, then enter the 6-digit code it shows. The secret is shown only once.';

  @override
  String get mfaManualSecret => 'Or enter this secret manually:';

  @override
  String get mfaCodeHint => '6-digit code';

  @override
  String get mfaVerify => 'Verify';

  @override
  String get mfaChallengeTitle => 'Enter your code';

  @override
  String get mfaChallengeBody =>
      'Enter the 6-digit code from your authenticator app to finish signing in.';

  @override
  String get mfaChallengeUnsupported =>
      'This account uses a sign-in verification method Hutatsu cannot complete here. Cancel to sign out on this device.';

  @override
  String get mfaInvalidCode =>
      'That code was not accepted. Check your authenticator app and try again.';

  @override
  String get mfaMalformedCode => 'Enter the 6-digit code.';

  @override
  String get mfaCooldown => 'Too many code attempts. Please try again later.';

  @override
  String get mfaNotEnabledOnServer =>
      'Two-factor authentication is not enabled for Hutatsu yet. It must be turned on in the Supabase dashboard first.';

  @override
  String get mfaGateBlocked =>
      'Two-factor settings are unavailable for this profile.';

  @override
  String get mfaUnavailable =>
      'Could not complete that. Check your connection and try again.';

  @override
  String get mfaAlreadyEnabled => 'Two-factor authentication is already on.';

  @override
  String get mfaNotEnabledOnAccount =>
      'Two-factor authentication is not on for this account.';

  @override
  String get mfaDisableBody =>
      'Enter your password and a current authenticator code. Accounts that only sign in with a provider have no password and cannot turn this off here.';

  @override
  String get mfaWrongPassword => 'That password was not accepted.';

  @override
  String get mfaEnableWarning =>
      'After you verify, other devices are signed out and a code will be required at every sign-in.';

  @override
  String get mfaCancelEnrollment => 'Cancel setup';

  @override
  String get statsShareBlocked =>
      'Sharing is unavailable right now to protect this profile\'s privacy.';

  @override
  String get aspectRatio => 'Aspect ratio';

  @override
  String get portrait => 'Portrait';

  @override
  String get controlSlotTop => 'Top bar';

  @override
  String get controlSlotLeft => 'Left side';

  @override
  String get controlSlotRight => 'Right side';

  @override
  String get controlSlotHidden => 'Hidden';

  @override
  String get settingsProfiles => 'Profiles';

  @override
  String settingsWatchingAs(String name) {
    return 'Watching as $name';
  }

  @override
  String get settingsSignInToSync => 'Sign in to sync';

  @override
  String get settingsTvRemoteControlSubtitle =>
      'Control this TV with your phone';

  @override
  String get settingsTvRemoteConnectSubtitle => 'Connect to your TV';

  @override
  String get settingsLinkService => 'Link a service';

  @override
  String settingsTrackersConnected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count trackers connected',
      one: '1 tracker connected',
    );
    return '$_temp0';
  }

  @override
  String get settingsSourcePriority => 'Source Priority';

  @override
  String get settingsSourcePrioritySubtitle =>
      'Order Auto Resolve tries sources in';

  @override
  String get settingsThemeColour => 'Theme & colour';

  @override
  String get settingsThemeColourSubtitle => 'Accent colour, dark mode and font';

  @override
  String get settingsAppFace => 'Icon, splash & banner';

  @override
  String get settingsAppFaceSubtitle => 'How the app looks before you open it';

  @override
  String get settingsPosterCards => 'Poster cards';

  @override
  String get settingsPosterCardsSubtitle => 'Shape and labels for title cards';

  @override
  String get settingsHomeRowsSubtitle =>
      'Which rows show on Home, and their order';

  @override
  String get settingsSearchStyle => 'Search style';

  @override
  String get settingsSearchStyleSubtitle => 'Choose Classic or New for search';

  @override
  String get settingsSearchStyleNew => 'New';

  @override
  String get settingsSearchLayoutSubtitle =>
      'How results from different sources line up';

  @override
  String get settingsBatchDownloadStyleSubtitle =>
      'How the sheet looks when you grab a batch of episodes';

  @override
  String get settingsHomeBanner => 'Home banner';

  @override
  String get settingsHomeBannerBlurb => 'How the featured title shows on Home.';

  @override
  String get settingsHutatsuLogs => 'Hutatsu logs';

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
      'No lyrics yet. Import an .lrc file for this track.';

  @override
  String get echoLyricsImport => 'Import .lrc';

  @override
  String get echoLyricsInvalid => 'That file could not be read as lyrics.';

  @override
  String get echoLyricsPlain => 'Plain lyrics (no timing)';

  @override
  String get echoLyricsBlocked => 'Lyrics are not available for this track.';

  @override
  String get echoLyricsNotSaved =>
      'Not saved in this mode: imported lyrics stay in memory only.';

  @override
  String get betaSeriesNotConfigured =>
      'BetaSeries is not configured in this build yet';

  @override
  String get spoilerShield => 'Spoiler shield';

  @override
  String get spoilerShieldSubtitle =>
      'Blur synopses and episode stills you have not watched yet; tap to reveal';

  @override
  String get spoilerHiddenTapToReveal => 'Spoiler hidden — tap to reveal';

  @override
  String get echoPersonalRadio => 'Personal radio';

  @override
  String get portableExportFile => 'Export open format (JSON + CSV)';

  @override
  String get portableExportSubtitle =>
      'Your data as plain tables any app can read';

  @override
  String get portableExportTitle => 'Export open format?';

  @override
  String get portableExportWarning =>
      'These files are NOT encrypted: anyone who gets them can read your list, history and settings. Passwords and tokens are left out.';

  @override
  String portableExportSaved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count export files saved to Downloads/Hutatsu.',
      one: '$count export file saved to Downloads/Hutatsu.',
    );
    return '$_temp0';
  }

  @override
  String get humanErrorOffline =>
      'No connection. Check your internet, then try again.';

  @override
  String get humanErrorTimeout =>
      'That took too long. Check your connection, then try again.';

  @override
  String get humanErrorRateLimited =>
      'Too many requests right now. Wait a moment, then try again.';

  @override
  String get humanErrorBlocked =>
      'This source is blocking the request. Open it in the browser or try another source.';

  @override
  String get humanErrorNotFound =>
      'That was not found. Check the link, or try another source.';

  @override
  String get humanErrorServer =>
      'The source server had a problem. Wait a moment, then try again.';

  @override
  String get humanErrorInvalid =>
      'That data could not be read. Check the link, or try another source.';

  @override
  String get humanErrorStorage =>
      'Hutatsu could not save to this device. Free up space, then try again.';

  @override
  String get humanErrorUnknown =>
      'Something went wrong. Try again, or try another source.';

  @override
  String get brightnessSwipe => 'Brightness swipe';

  @override
  String get volumeSwipe => 'Volume swipe';

  @override
  String get swapBrightnessVolumeSides => 'Swap brightness and volume sides';

  @override
  String get gestureSensitivity => 'Gesture sensitivity';

  @override
  String get gestureSensitivityLow => 'Low';

  @override
  String get gestureSensitivityNormal => 'Normal';

  @override
  String get gestureSensitivityHigh => 'High';

  @override
  String get modePresetTitle => 'Mode preset';

  @override
  String get detailOfflineTitle => 'Offline — showing saved details';

  @override
  String detailOfflineBody(String saved) {
    return 'Saved $saved. Episodes, chapters and progress may be out of date until you reconnect.';
  }

  @override
  String get detailOfflineJustNow => 'just now';

  @override
  String detailOfflineMinutesAgo(int minutes) {
    return '$minutes min ago';
  }

  @override
  String detailOfflineHoursAgo(int hours) {
    return '$hours h ago';
  }

  @override
  String detailOfflineDaysAgo(int days) {
    return '$days d ago';
  }

  @override
  String get bulkSelect => 'Select multiple';

  @override
  String get newSmartList => 'New smart list';

  @override
  String get smartListName => 'Smart list name';

  @override
  String get addToCategory => 'Add to category';

  @override
  String bulkRemoveConfirm(int count) {
    return 'Remove $count titles from your list?';
  }

  @override
  String get deleteSmartListConfirm =>
      'Delete this smart list? Your titles stay on your list.';

  @override
  String get music => 'Music';

  @override
  String get musicContinueListening => 'Continue listening';

  @override
  String get musicFavorites => 'Favorites';

  @override
  String get musicPlaylists => 'Your playlists';

  @override
  String get musicCreatePlaylist => 'Create playlist';

  @override
  String get musicPlaylistName => 'Playlist name';

  @override
  String get musicAddToPlaylist => 'Add to playlist';

  @override
  String get musicNoSource =>
      'No music source is on yet. Add an Echo index and turn on a music extension to fill this dashboard.';

  @override
  String get musicManageSources => 'Manage sources';

  @override
  String get musicSearchHint => 'Song, album, artist or playlist';

  @override
  String get musicAll => 'All';

  @override
  String get musicSongs => 'Songs';

  @override
  String get musicEmptyFavorites =>
      'No favorites yet. Tap the heart on a song to keep it here.';

  @override
  String get musicEmptyHistory =>
      'Nothing played yet. Songs you play will show up here.';

  @override
  String get musicEmptyPlaylists =>
      'No playlists yet. Create one and add songs from search.';

  @override
  String get musicDownloadsNote =>
      'No downloads yet. Download a LibriVox audiobook from its menu and its chapters will live here for offline listening.';

  @override
  String get musicDownloadUnavailable => 'Download (not active yet)';

  @override
  String get musicClearHistory => 'Clear';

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
    return 'Notifications, $count unread';
  }

  @override
  String get markRead => 'Mark read';

  @override
  String get inboxDownloadDone => 'Download finished';

  @override
  String get inboxDownloadFailed => 'Download failed';

  @override
  String inboxExtensionsUpdatedBody(int updated, int deferred) {
    return '$updated updated · $deferred need confirmation in Sources';
  }

  @override
  String get inboxPrivateHidden => 'Notifications are hidden in this mode.';

  @override
  String get syncCenterTitle => 'Sync';

  @override
  String get syncCenterTileHint => 'Sync status and conflicts';

  @override
  String get syncCenterThisDevice => 'This device';

  @override
  String get syncCenterOtherDevices => 'Other devices';

  @override
  String get syncCenterOtherDevicesBody =>
      'Other devices are not registered in this app, so they cannot be listed here. Changes from another device appear below as conflicts, or hold a profile lease while that device is syncing.';

  @override
  String get syncCenterLastSyncNever => 'Not synced yet on this device';

  @override
  String syncCenterLastSync(String time) {
    return 'Last synced $time';
  }

  @override
  String syncCenterPending(int count) {
    return '$count waiting to sync';
  }

  @override
  String syncCenterConflicts(int count) {
    return 'Conflicts ($count)';
  }

  @override
  String get syncCenterUpToDate => 'Everything is synced';

  @override
  String get syncCenterSyncNow => 'Sync now';

  @override
  String get syncCenterSyncing => 'Syncing…';

  @override
  String get syncCenterPausedKids => 'Sync is paused for Kids profiles.';

  @override
  String get syncCenterPausedIncognito =>
      'Sync is off while incognito is on. Nothing syncs in incognito.';

  @override
  String get syncCenterPausedGuest =>
      'Sync is paused for guest use. Sign in to sync.';

  @override
  String get syncCenterPausedIdentity =>
      'Sync is paused until your profile finishes loading.';

  @override
  String get syncCenterPausedSignIn => 'Sign in to sync across devices.';

  @override
  String get syncCenterUnavailable => 'Sync is unavailable right now.';

  @override
  String get syncCenterNoConflicts =>
      'No conflicts. Changes from another device that clash with this one will appear here for you to choose.';

  @override
  String get syncCenterConflictTitle => 'Resolve conflict';

  @override
  String get syncCenterConflictBody =>
      'This item changed on this device and on another device. Neither version was overwritten.';

  @override
  String get syncCenterKeepThisDevice => 'Keep this device\'s version';

  @override
  String get syncCenterKeepOtherDevice => 'Keep the other device\'s version';

  @override
  String get syncCenterConfirmKeepThis =>
      'This device\'s version will replace the other device\'s version when it syncs.';

  @override
  String get syncCenterConfirmKeepOther =>
      'The other device\'s version stays and this device\'s change is dropped.';

  @override
  String get syncCenterDeleted => 'deleted';

  @override
  String get syncCenterEdited => 'edited';

  @override
  String syncCenterServerVersion(int version) {
    return 'version $version';
  }

  @override
  String syncCenterDetected(String time) {
    return 'detected $time';
  }

  @override
  String get syncCenterLeaseHeld =>
      'A profile is in use on another device; some changes are waiting for it.';

  @override
  String get syncCenterErrorGeneric =>
      'The last sync did not finish. Changes stay queued on this device.';

  @override
  String get syncCollectionReadingHistory => 'Reading history';

  @override
  String get syncCollectionSeriesGroups => 'Series groups';

  @override
  String get syncCollectionSubscriptions => 'Subscriptions';

  @override
  String get syncCollectionBackup => 'Backup';

  @override
  String get accessibilityTitle => 'Accessibility';

  @override
  String get accessibilitySubtitle =>
      'Font size, contrast, motion and subtitles';

  @override
  String get accessibilityBlurb =>
      'Try each change in the preview first. Nothing changes until you tap Apply and confirm; Cancel discards the draft.';

  @override
  String get accessibilityPreview => 'Preview';

  @override
  String get accessibilityPreviewSample =>
      'The quick brown fox jumps over the lazy dog';

  @override
  String get accessibilityFontSize => 'Font size';

  @override
  String get accessibilityFontSizeHint =>
      'App text size, on top of your system text size';

  @override
  String get accessibilityHighContrast => 'High contrast';

  @override
  String get accessibilityHighContrastHint =>
      'Stronger secondary text and dividers';

  @override
  String get accessibilityReduceMotion => 'Reduce motion';

  @override
  String get accessibilityReduceMotionHint =>
      'Turn off list animations and other movement';

  @override
  String get accessibilitySubtitleSize => 'Subtitle size';

  @override
  String get accessibilitySubtitleSizeHint =>
      'Subtitle text size in the player; full style stays in the player';

  @override
  String get accessibilityConfirmTitle => 'Apply these changes?';

  @override
  String get accessibilityConfirmBody =>
      'These accessibility settings will be saved on this device.';

  @override
  String get accessibilityConfirmSessionBody =>
      'Incognito is on, so these settings apply for this session only and are not saved.';

  @override
  String get accessibilityBlocked =>
      'Only a loaded adult profile can change accessibility settings. Kids profiles and a profile that has not loaded yet are blocked.';

  @override
  String get accessibilitySessionOnly =>
      'Incognito is on: changes apply for this session only and are not saved.';

  @override
  String get accessibilitySaved => 'Accessibility settings saved';

  @override
  String get accessibilitySessionApplied => 'Applied for this session only';

  @override
  String get accessibilityUnsaved =>
      'Unsaved changes — preview only until you apply';

  @override
  String get dataSaver => 'Data Saver';

  @override
  String get dataSaverSubtitle => 'One switch that caps data use everywhere';

  @override
  String get dataSaverBlurb =>
      'While Data Saver is on, Hutatsu spends less of your data plan on every surface below. Your saved settings underneath are not changed — turning Data Saver off restores them exactly.';

  @override
  String get dataSaverEffectQuality =>
      'Automatic stream quality capped at 480p';

  @override
  String get dataSaverEffectPrefetch =>
      'No speculative prefetch on Detail pages';

  @override
  String get dataSaverEffectImages =>
      'Posters and backdrops load one size smaller';

  @override
  String get dataSaverEffectDownloads =>
      'Smart downloads and torrents wait for Wi-Fi';

  @override
  String get dataSaverEffectTrailer => 'Detail trailers do not autoplay';

  @override
  String get dataSaverManualNote =>
      'Picking a higher quality by hand inside the player still works — Data Saver only caps automatic choices.';

  @override
  String get scheduleExportFailed =>
      'Couldn\'t export the calendar on this device.';

  @override
  String get managedExtensionsChangelog => 'Changelog';

  @override
  String get echoLyricsTranslate => 'Translation';

  @override
  String get echoLyricsOffset => 'Offset';

  @override
  String get echoLyricsTranslateFailed =>
      'Translation is unavailable for these lyrics.';

  @override
  String get audioEq => 'Audio EQ';

  @override
  String get audioEqPresetFlat => 'Flat';

  @override
  String get audioEqPresetDialog => 'Dialog';

  @override
  String get audioEqPresetBass => 'Bass';

  @override
  String get audioEqPresetDetail => 'Detail';

  @override
  String get audioEqPresetNight => 'Night';

  @override
  String audioEqToast(String preset) {
    return 'Audio EQ: $preset';
  }

  @override
  String get haptics => 'Haptics';

  @override
  String get hapticIntensityLight => 'Light';

  @override
  String get hapticIntensityFull => 'Full';

  @override
  String get spoilerShieldUnavailableSubtitle =>
      'Unavailable before your profile loads.';

  @override
  String get spoilerShieldReveal => 'Tap to reveal spoiler';

  @override
  String get modeIndicatorOffline => 'Offline';

  @override
  String get themeAndColour => 'Theme & colour';

  @override
  String get backgroundColour => 'Background colour';

  @override
  String get backgroundColourSubtitle =>
      'Behind every screen; Home and Detail use the adaptive tint while it is on. Kept dark for readable text';

  @override
  String get adaptiveColour => 'Adaptive colour';

  @override
  String get adaptiveColourSubtitle =>
      'Tints the background of Home and Detail from the poster colour';

  @override
  String get posterAccent => 'Poster accent';

  @override
  String get posterAccentSubtitle =>
      'Accent colour follows the poster on Home and Detail. Off keeps your chosen accent. Not used on TV, Kids profiles, or in incognito.';

  @override
  String get titleArtwork => 'Title artwork';

  @override
  String get titleArtworkSubtitle =>
      'Show the official title logo instead of plain text on Detail';

  @override
  String get appFont => 'App font';

  @override
  String get appFontSubtitle => 'Everything in the app is drawn in this';

  @override
  String get behaviour => 'Behaviour';

  @override
  String get reverseEpisodeListAlwaysOn => 'Reverse episode list always on';

  @override
  String get reverseEpisodeListSubtitle =>
      'Every detail screen opens newest-first; the list button still flips it for that visit';

  @override
  String get hapticFeedback => 'Haptic feedback';

  @override
  String get hapticFeedbackSubtitle =>
      'Small vibrations on taps and gestures; never on a Kids profile or in incognito';

  @override
  String get turnOffPureBlackBackgroundFirst =>
      'Turn off Pure black background first';

  @override
  String backgroundColourPreview(String hueName) {
    return '$hueName · preview';
  }

  @override
  String get colourOrange => 'Orange';

  @override
  String get colourLime => 'Lime';

  @override
  String get colourTeal => 'Teal';

  @override
  String get colourCyan => 'Cyan';

  @override
  String get colourAzure => 'Azure';

  @override
  String get colourBlue => 'Blue';

  @override
  String get colourIndigo => 'Indigo';

  @override
  String get colourViolet => 'Violet';

  @override
  String get colourMagenta => 'Magenta';

  @override
  String get colourMuted => 'Muted';

  @override
  String get colourSoft => 'Soft';

  @override
  String get colourRich => 'Rich';

  @override
  String get colourFull => 'Full';

  @override
  String get colourDim => 'Dim';

  @override
  String get colourDeep => 'Deep';

  @override
  String get colourMax => 'Max';

  @override
  String get systemDefaultFontSubtitle => 'Your phone\'s default font';

  @override
  String get fontPreviewSubtitle => 'Watch anime, movies and series';

  @override
  String get downloadsOnFirstUse => 'Downloads on first use';

  @override
  String get fontDownloadFailed =>
      'Couldn\'t download that font — still online?';

  @override
  String get posterCardsTitle => 'Poster cards';

  @override
  String get posterCardsSubtitle => 'Shape and labels for title cards';

  @override
  String get posterCardShape => 'Shape';

  @override
  String get posterCardPortrait => 'Portrait';

  @override
  String get posterCardLandscape => 'Landscape';

  @override
  String get posterCardLandscapeNote =>
      'Landscape uses a backdrop when available. Otherwise the full poster fits without cropping.';

  @override
  String get posterCardSizeSection => 'Size';

  @override
  String get posterPortraitCardSize => 'Portrait card size';

  @override
  String get posterLandscapeCardSize => 'Landscape card size';

  @override
  String get posterCardSizeNote =>
      'Card size applies to poster rows and grids throughout the app.';

  @override
  String get posterCardTitleSection => 'Title';

  @override
  String get posterTitlePlacement => 'Title placement';

  @override
  String get posterTitlePlacementAutomatic => 'Automatic';

  @override
  String get posterTitlePlacementInside => 'Inside image';

  @override
  String get posterTitlePlacementBelow => 'Below image';

  @override
  String get posterCardTitleArtwork => 'Title artwork';

  @override
  String get posterCardTitleArtworkSubtitle =>
      'Use the real logo when available; otherwise show text';

  @override
  String get posterCardLabels => 'Labels';

  @override
  String get posterSourceReportedSubtitle => 'Shown when the source reports it';

  @override
  String get posterSubDubBadge => 'Sub / dub';

  @override
  String get posterScoreBadgeSubtitle => 'Catalogue rating when available';

  @override
  String get posterGenreBadgeSubtitle => 'First available genre';

  @override
  String get posterGenreLandscapeOnlySubtitle =>
      'Only available on landscape cards';

  @override
  String get posterAdultBadge => '18+ rating';

  @override
  String get posterAdultBadgeSubtitle =>
      'Only for titles explicitly marked adult';

  @override
  String get posterWatchProgressBadge => 'Watch progress';

  @override
  String get posterWatchProgressBadgeSubtitle =>
      'Only where your tracker supplies a watched count';

  @override
  String get posterCardSizeSmall => 'Small';

  @override
  String get posterCardSizeLarge => 'Large';

  @override
  String get modeKids => 'Kids';

  @override
  String get modeKidsActive => 'Kids mode is on';

  @override
  String get modeOffline => 'Offline';

  @override
  String get modeOfflineActive => 'Offline, no internet connection';

  @override
  String get coachMarkGotIt => 'Got it';

  @override
  String get coachMarksSetting => 'Feature hints';

  @override
  String get coachMarksSettingSubtitle =>
      'Show one-time hints when a feature first appears';

  @override
  String get coachMarkSettingsSearchTitle => 'Find any setting fast';

  @override
  String get coachMarkSettingsSearchBody =>
      'Type in the search box above to jump straight to a setting instead of browsing every section.';

  @override
  String get coachMarkDownloadsTitle => 'Your downloads live here';

  @override
  String get coachMarkDownloadsBody =>
      'Episodes and chapters you download appear here and play offline. Open a title to manage its episodes.';

  @override
  String get globalCatalog => 'Global catalog';

  @override
  String get globalCatalogUnavailable =>
      'The global catalog could not be reached.';

  @override
  String get detailEpisodeSourceMatrixTitle => 'Episode × source availability';

  @override
  String get detailEpisodeSourceMatrixNote =>
      'Sources appear once an episode has been resolved or downloaded. Unchecked episodes are unknown, not unavailable, and a source missing from a resolved list is not proof it lacks the episode.';

  @override
  String get detailEpisodeSourceAvailable => 'Available';

  @override
  String get detailEpisodeSourceNotInResolve => 'Not in resolved list';

  @override
  String get detailEpisodeSourceUnknown => 'Unknown';

  @override
  String get detailEpisodeSourceSubtitle => 'Subtitles';

  @override
  String get detailEpisodeSourceSubtitleUnknown => 'unknown';

  @override
  String get detailEpisodeSourceSubtitleNone => 'none on this source';

  @override
  String get detailEpisodeSourceAudioUnknown => 'unknown';

  @override
  String detailEpisodeSourceUnknownEpisodes(int count) {
    return '$count episodes not checked yet';
  }

  @override
  String detailEpisodeSourceMoreSources(int count) {
    return '$count more known sources not shown';
  }

  @override
  String get localLibraryTitle => 'Local library';

  @override
  String get localLibrarySubtitle => 'EPUB, CBZ and PDF files on this device';

  @override
  String get localLibraryImport => 'Import book';

  @override
  String get localLibraryEmpty =>
      'No local books yet. Import an EPUB, CBZ or PDF file.';

  @override
  String get localLibraryGateClosed =>
      'Local library is unavailable for this profile right now.';

  @override
  String localLibraryNoReader(String format) {
    return 'No reader for $format yet. The file stays in your local library.';
  }

  @override
  String get localLibraryDeleteTitle => 'Delete this book?';

  @override
  String get localLibraryDeleteBody =>
      'The imported file will be removed from this device.';

  @override
  String get localLibraryDeleteFailed => 'That book could not be deleted.';

  @override
  String get localLibraryImportFailed => 'That file could not be imported.';

  @override
  String get localLibraryImported => 'Book imported';

  @override
  String get localLibraryAlreadyPresent =>
      'That book is already in your local library.';

  @override
  String get localLibraryOpenFailed => 'That book could not be opened.';

  @override
  String get subtitleStyleLocked =>
      'Subtitle style is locked for Kids profiles, incognito, or while your profile is still loading.';

  @override
  String get supportSubtitle =>
      'Report a problem and preview exactly what is sent. Nothing leaves this device without your consent.';

  @override
  String get supportCategory => 'Category';

  @override
  String get supportCategoryBug => 'Bug';

  @override
  String get supportCategoryCrash => 'Crash';

  @override
  String get supportCategoryPlayback => 'Playback';

  @override
  String get supportCategoryReader => 'Reader';

  @override
  String get supportCategoryOther => 'Other';

  @override
  String get supportNote => 'What happened?';

  @override
  String get supportNoteHint =>
      'Describe the problem, and what you expected instead.';

  @override
  String get supportContextTitle => 'Context that would be sent';

  @override
  String get supportIncludeLogs => 'Include diagnostic log';

  @override
  String get supportIncludeLogsBody =>
      'Attach the in-app log and the context above so the problem can be reproduced. Secrets are redacted before sending.';

  @override
  String get supportSend => 'Send report';

  @override
  String get supportShareText => 'Share as text';

  @override
  String supportCooldown(int seconds) {
    return 'Wait ${seconds}s';
  }

  @override
  String get crashReportsBody => 'Send anonymous crash reports';

  @override
  String get statsStreakToggle => 'Show streak';

  @override
  String get statsStreakToggleHint =>
      'Hiding the streak does not stop recording or delete history. Turn it back on to see the true count.';

  @override
  String get becauseYouLessLikeThis => 'Less like this';

  @override
  String get becauseYouLessLikeThisDone =>
      'Got it — we\'ll show less like this.';

  @override
  String get scheduleViewList => 'List';

  @override
  String get scheduleViewCalendar => 'Calendar';

  @override
  String get scheduleWeekPrevious => 'Previous week';

  @override
  String get scheduleWeekNext => 'Next week';

  @override
  String get scheduleWeekCurrent => 'This week';

  @override
  String get scheduleCalendarEmptyDay => 'No followed episodes';

  @override
  String get scheduleCalendarEmptyWeek => 'No followed episodes this week';

  @override
  String get scheduleCalendarHidden =>
      'The weekly calendar is hidden for Kids and incognito profiles.';

  @override
  String get schedulePartialAiring =>
      'Some airings could not be loaded — this list may be incomplete.';

  @override
  String get modeIndicatorKids => 'Kids';

  @override
  String get emailRequired => 'Email is required';

  @override
  String get invalidEmail => 'Enter a valid email address';

  @override
  String get passwordRequired => 'Password is required';

  @override
  String get nameRequired => 'Name is required';

  @override
  String get passwordWeak => 'Weak';

  @override
  String get passwordFair => 'Fair';

  @override
  String get passwordStrong => 'Strong';

  @override
  String get passwordVeryStrong => 'Very strong';

  @override
  String get navStyleSection => 'Navigation style';

  @override
  String get navStyleDock => 'Dock';

  @override
  String get navStyleLiquidGlass => 'Liquid glass';

  @override
  String get navGlassQualitySection => 'Glass quality';

  @override
  String get navGlassQualityPremium => 'Premium';

  @override
  String get navGlassQualityStandard => 'Standard';

  @override
  String get navGlassQualityPremiumSubtitle => 'Most detailed glass effect';

  @override
  String get navGlassQualityStandardSubtitle =>
      'Lighter effect for smoother scrolling';

  @override
  String get navGlassBlurBackground => 'Blur background';

  @override
  String get navGlassBlurBackgroundSubtitle =>
      'Softens artwork behind the liquid navbar';

  @override
  String get navLiquidBehavior => 'Navigation behaviour';

  @override
  String get navKeepExpanded => 'Keep navigation expanded';

  @override
  String get navKeepExpandedSubtitle =>
      'Keep tabs and labels visible while scrolling';

  @override
  String get navNavbarVisibility => 'Navbar visibility';

  @override
  String get navVisibilityOffDefault => 'Off (default)';

  @override
  String get navVisibilityOff => 'Off';

  @override
  String get navVisibilitySubtitle =>
      'Darkens the whole glass background for clearer icons.';

  @override
  String get navChangeContentMode => 'Change content mode';

  @override
  String get navGlassTint => 'Glass tint';

  @override
  String get navGlassTintSubtitle =>
      'Adjust the tab bar and mode button together.';

  @override
  String get navGlassTintWhite => 'White';

  @override
  String get navGlassTintBlack => 'Black';

  @override
  String navGlassTintBlackPercent(int percent) {
    return '$percent% black tint';
  }

  @override
  String get downloadQueueTitle => 'Download queue';

  @override
  String get downloadQueueDragPriority => 'Drag to set priority';

  @override
  String get downloadQueueWaitingWifi =>
      'Waiting for Wi-Fi (metered connection)';

  @override
  String get downloadQueueQueued => 'Queued';

  @override
  String get downloadQueueFailedNoReason =>
      'Download failed. No reason was recorded.';

  @override
  String downloadQueueSpaceDownloaded(String size) {
    return 'Downloaded $size';
  }

  @override
  String downloadQueueSpaceNeedsMore(String size) {
    return 'queue needs about $size more';
  }

  @override
  String downloadQueueUnknownSizeQueued(int count) {
    return '$count queued with unknown size';
  }

  @override
  String downloadQueueUnknownSizeDownloaded(int count) {
    return '$count downloaded with unknown size';
  }

  @override
  String get downloadQueueBlockedIdentity =>
      'Download queue is unavailable until your profile has loaded.';

  @override
  String get downloadQueueBlockedIncognito =>
      'Download queue is not available while incognito mode is on.';

  @override
  String get readerBookmarksNotes => 'Bookmarks & notes';

  @override
  String get readerMarksSessionOnly => 'This session only — nothing is saved.';

  @override
  String get readerMarksEmpty => 'No marked pages in this chapter yet.';

  @override
  String readerMarkPage(int page) {
    return 'Page $page';
  }

  @override
  String get readerMarkEditNote => 'Edit note';

  @override
  String get readerMarkRemove => 'Remove mark';

  @override
  String readerMarkNoteOnPage(int page) {
    return 'Note on page $page';
  }

  @override
  String get readerBookmarkPage => 'Bookmark page';

  @override
  String get readerRemovePageBookmark => 'Remove page bookmark';

  @override
  String readerMarkNoteTitle(int page) {
    return 'Note · page $page';
  }

  @override
  String get readerMarkNoteHint => 'Write a note for this page';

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
  String get profileTurnOffWhoWatchingTitle => 'Turn off Who\'s watching?';

  @override
  String get profileTurnOffWhoWatchingBody =>
      'The app will open straight into the active profile — no PIN at launch. Profile PINs stay on for switching profiles inside the app.';

  @override
  String get profileDeleteTitle => 'Delete profile?';

  @override
  String profileDeleteBody(String name) {
    return 'Delete $name and its saved lists and progress from this account?';
  }

  @override
  String profileRecoveryTitle(String name) {
    return '$name is on this phone only';
  }

  @override
  String get profileRecoveryBody =>
      'This profile is missing from cloud sync. It may have been created offline or deleted on another device. Restore it only if you want it on all your devices. Its local data is safe either way.';

  @override
  String get profileDontAskAgain => 'Don’t ask again';

  @override
  String get profileRestoreToCloud => 'Restore to cloud';

  @override
  String get profileRestoreFailed =>
      'Could not restore profile. Try again later.';

  @override
  String get profileWhoWatching => 'Who\'s watching?';

  @override
  String get profilePickUpLeftOff => 'Pick up where you left off.';

  @override
  String profileReadyNextWatch(String name) {
    return 'Ready for the next watch, $name?';
  }

  @override
  String get profileChooseWhoWatching =>
      'Choose who is watching. Each profile keeps its own list and progress.';

  @override
  String get profileAskWhoOnLaunch => 'Ask who is watching on launch';

  @override
  String get profileAskWhoOnLaunchSubtitle =>
      'Off opens straight into the active profile, even if it has a PIN.';

  @override
  String get profileAskOnLaunch => 'Ask on launch';

  @override
  String get profileAskOnLaunchSubtitle =>
      'Show the profile picker when the app opens.';

  @override
  String get profileCreateAnother => 'Create another profile on this account';

  @override
  String profileMaxReachedCount(int max) {
    return 'Maximum $max profiles reached';
  }

  @override
  String get profileMaxReached => 'Maximum profiles reached';

  @override
  String get profileManageProfiles => 'Manage profiles';

  @override
  String get profileOtherProfiles => 'Other profiles';

  @override
  String get profileCurrentProfile => 'Current profile';

  @override
  String get profileSwitchProfileAction => 'Switch profile';

  @override
  String profileRecover(String name) {
    return 'Recover $name';
  }

  @override
  String get profileAvailableDeviceOnly => 'Available on this device only';

  @override
  String get profileLockedProfile => 'Locked profile';

  @override
  String profileSelectProfile(String name) {
    return 'Select profile $name';
  }

  @override
  String profileEditNamed(String name) {
    return 'Edit $name';
  }

  @override
  String profileDeleteNamed(String name) {
    return 'Delete $name';
  }

  @override
  String get profileDefaultProfile => 'Default profile';

  @override
  String get profileLockSaveRecoveryCode => 'Save your recovery code';

  @override
  String get profileLockRecoveryCodePrivateBody =>
      'Keep this code private. You will need it if you forget this profile’s PIN. Changing the PIN replaces this code.';

  @override
  String get profileLockSavedIt => 'I saved it';

  @override
  String profileLockDigitsEntered(int count) {
    return '$count digits entered';
  }

  @override
  String get profileLockBackspace => 'Backspace';

  @override
  String get profileLockEnter46DigitPin => 'Enter a 4 or 6 digit PIN.';

  @override
  String get profileLockPreviousPinBody =>
      'If this device used a different PIN before sync, enter that previous PIN too.';

  @override
  String get profileLockPreviousPinHint => 'Previous PIN on this device';

  @override
  String get profileLockForgotPin => 'Forgot PIN?';

  @override
  String get profileLockEnterCurrentPin => 'Enter your current PIN.';

  @override
  String profileLockEnterAllDigits(int length) {
    return 'Enter all $length digits.';
  }

  @override
  String get profileLockChoose46DigitPin => 'Choose a 4 or 6 digit PIN.';

  @override
  String get profileLockRemoveTitle => 'Remove profile lock';

  @override
  String get profileLockEnableFingerprint => 'Enable fingerprint';

  @override
  String get profileLockCurrentPin => 'Current PIN';

  @override
  String get profileLockEnterNewPin => 'Enter a new PIN';

  @override
  String get profileLockChooseNew46DigitPin => 'Choose a new 4 or 6 digit PIN';

  @override
  String get profileLockUseFingerprintOnPhone =>
      'Use fingerprint on this phone';

  @override
  String get profileLockFingerprintBody =>
      'Your PIN still works. Other devices keep their own setting.';

  @override
  String get profileLockChoosePinLength => 'Choose your PIN length';

  @override
  String profileLockDigitsCount(int length) {
    return '$length digits';
  }

  @override
  String get profileLockUseKeypad => 'Use PIN keypad';

  @override
  String get profileLockUseLegacyPin => 'Use legacy PIN';

  @override
  String get profileLockEditCurrentPin => 'Edit current PIN';

  @override
  String get profileLockChangePinLength => 'Change PIN length';

  @override
  String get profileLockRecoverTitle => 'Recover profile PIN';

  @override
  String get profileLockRecoverBody =>
      'Use the private recovery code saved when this profile’s PIN was set.';

  @override
  String get profileLockRecoveryCodeHint => 'Recovery code';

  @override
  String get profileLockNewPinHint => 'New PIN (4 or 6 digits)';

  @override
  String get profileLockResetPin => 'Reset PIN';

  @override
  String get accountExportTitle => 'Export my data';

  @override
  String get accountExportBody =>
      'Creates a JSON file with your account, profiles, library, history, settings and notifications. Passwords, tokens and secrets are never included. Source configuration is left out because it can contain credentials — use Backup & Restore for that.';

  @override
  String get accountExportUnavailable =>
      'Export is not available right now. Nothing was exported.';

  @override
  String get accountExportShareSubject => 'Hutatsu data export';

  @override
  String get accountExportShareFailed => 'Could not share the export file.';

  @override
  String get accountDeleted => 'Your account has been deleted.';

  @override
  String get accountDeleteReauthFailed =>
      'Re-authentication failed. Your account was not deleted.';

  @override
  String get accountDeleteServerUnavailable =>
      'Account deletion is not available on the server yet. Your account was not deleted.';

  @override
  String get accountDeleteServerFailed =>
      'The server could not delete your account. It was not deleted — please try again later.';

  @override
  String get accountDeleteMfaUnknown =>
      'Could not check two-factor status. Your account was not deleted.';

  @override
  String get accountDeleteUnavailableProfile =>
      'Deletion is not available in this profile or mode. Your account was not deleted.';

  @override
  String get accountDeleteTitle => 'Delete account';

  @override
  String accountDeleteBody(String email) {
    return 'This permanently deletes your Hutatsu account ($email), all profiles, library, history and cloud data, and removes this account from this device. This cannot be undone. Export your data first if you want a copy.';
  }

  @override
  String get accountDeleteTypeEmail => 'Type your email to confirm';

  @override
  String get accountDeleteTwoFactorCode => 'Two-factor code';

  @override
  String get accountDeleteMfaUnavailable =>
      'Could not check two-factor status, so deletion is unavailable right now. Your account was not deleted.';

  @override
  String get accountDeleting => 'Deleting…';

  @override
  String get accountDeleteMyAccount => 'Delete my account';

  @override
  String get modePresetCinema => 'Cinema';

  @override
  String get modePresetSaver => 'Saver';

  @override
  String get modePresetLight => 'Light';

  @override
  String modePresetApplyTitle(String name) {
    return 'Mode $name';
  }

  @override
  String get modePresetApplyBody =>
      'Apply this preset to playback quality, autoplay, trailer and seek settings? Individual rows can still be changed afterwards.';

  @override
  String modePresetApplied(String name) {
    return 'Mode $name applied';
  }

  @override
  String get modePresetLocked => 'Mode preset is locked for this profile';

  @override
  String get modePresetIncognito => 'Presets are not saved in incognito.';

  @override
  String get modePresetSomeLocked =>
      'Some presets are locked for this profile.';

  @override
  String get settingsResetSection => 'Reset this section';

  @override
  String get settingsResetSectionTitle => 'Reset this section?';

  @override
  String get settingsResetSectionDone => 'Section reset to defaults';

  @override
  String get settingsResetSectionLocked => 'Reset is locked for this profile';

  @override
  String get settingsPluginsSubtitle =>
      'Declarative plugins for player, reader and more';

  @override
  String get settingsSourceSetupWizard => 'Source setup wizard';

  @override
  String get settingsSourceSetupWizardSubtitle =>
      'Install extensions, check health, fallback order';

  @override
  String get settingsSourceHealthDashboard => 'Source health dashboard';

  @override
  String get settingsSourceHealthDashboardSubtitle =>
      'Status, latency and last time each source worked';

  @override
  String get settingsSourceCatalogue => 'Source Catalogue';

  @override
  String get hutatsuAccount => 'Hutatsu account';

  @override
  String get accountSyncCollectionsSubtitle =>
      'Choose what syncs, or delete it from the server';

  @override
  String get accountPairTvSubtitle => 'Sign a TV into this account with a code';

  @override
  String get accountExportSubtitle =>
      'JSON copy of your account data, no secrets';

  @override
  String get accountDeleteSubtitle =>
      'Permanently delete account and cloud data';

  @override
  String get sourcePriorityDeadReason => 'hasn\'t worked recently';

  @override
  String sourcePriorityPlayedTimes(int count) {
    return 'played $count times';
  }

  @override
  String get sourcePrioritySlow => 'slow';

  @override
  String get sourcePriorityMoveFootnote =>
      'Move a source to keep it where you put it. Everything else is sorted by what has actually worked for you. A title pinned from its own Detail screen ignores this list.';

  @override
  String get sourcePriorityDragFootnote =>
      'Drag a source to keep it where you put it. Everything else is sorted by what has actually worked for you. A title pinned from its own Detail screen ignores this list.';

  @override
  String get sourcePriorityTryTopPrefix => 'Try the top ';

  @override
  String get sourcePrioritySourceSingular => ' source';

  @override
  String get sourcePrioritySourcePlural => ' sources';

  @override
  String get sourcePriorityTryFewer => 'Try fewer sources';

  @override
  String get sourcePriorityTryMore => 'Try more sources';

  @override
  String get sourcePriorityAutoResolveNote =>
      'Auto Resolve tries them in order and stops at the first one that has the title. Fewer means Play starts sooner when nothing has it.';

  @override
  String get sourcePriorityUnpinAll => 'Unpin all';

  @override
  String get sourcePriorityNoSources => 'No sources installed';

  @override
  String get sourcePriorityStopsHereMove =>
      'Auto Resolve stops here · move one up to use it';

  @override
  String get sourcePriorityStopsHereDrag =>
      'Auto Resolve stops here · drag one up to use it';

  @override
  String sourcePriorityMoveUp(String name) {
    return 'Move $name up';
  }

  @override
  String sourcePriorityMoveDown(String name) {
    return 'Move $name down';
  }

  @override
  String get authVerificationMisconfigured =>
      'Sign-in verification is not configured correctly';

  @override
  String get authLoadSignInOptionsFailed =>
      'Could not load sign-in options. Check your connection and try again.';

  @override
  String get authCheckEmailConfirm =>
      'Check your email to confirm your account, then sign in.';

  @override
  String get authTooManyResetEmails =>
      'Too many reset emails. Please try again later.';

  @override
  String get authResetEmailFailed => 'Could not send the reset email';

  @override
  String get authConfirmEmailFirst =>
      'Please confirm your email first, then sign in.';

  @override
  String get authReconnectNewServer =>
      'Could not sign in. If this is your first time on the new server, create your account again.';

  @override
  String get authAccountMayExist =>
      'An account with this email may already exist. Try signing in.';

  @override
  String get authChooseStrongerPassword => 'Choose a stronger password.';

  @override
  String get settingsWatchTracking => 'Watch tracking';

  @override
  String get settingsActivitySharing => 'Activity sharing';

  @override
  String get settingsDiscordPresenceSubtitle =>
      'Show what you’re watching on Discord';

  @override
  String get contentWarningsTitle => 'Content warnings';

  @override
  String get contentWarningsSubtitle =>
      'A short card (violence, profanity…) when a movie or show starts. Asks a free community site, using only the title’s IMDb id';

  @override
  String get watchPartyPresenceSubtitle =>
      'Show me as watching in watch parties (off by default)';

  @override
  String get discordLoginIncomplete =>
      'Could not complete Discord login. Please try again.';

  @override
  String get discordLoginFailed => 'Discord login failed';

  @override
  String trackerAutoSyncBlurb(String name) {
    return 'When you start an anime it’s marked Watching, each episode you finish updates the count, and a status you set on a title is pushed to $name. Anime only.';
  }

  @override
  String get authGifTooLarge =>
      'This GIF is too large to optimize safely. Try a smaller file.';

  @override
  String get authGifReadFailed => 'Could not read that GIF file.';

  @override
  String get readerLeftToRight => 'Left to right';

  @override
  String get readerRightToLeft => 'Right to left';

  @override
  String get readerFitContain => 'Contain';

  @override
  String get readerFitWidth => 'Width';

  @override
  String get readerFitHeight => 'Height';

  @override
  String get readerFitOriginal => 'Original';

  @override
  String get readerFitSmart => 'Smart';

  @override
  String get readerColorBlack => 'Black';

  @override
  String get readerColorWhite => 'White';

  @override
  String get readerColorGray => 'Gray';

  @override
  String get readerColorSepia => 'Sepia';

  @override
  String get readerColorDark => 'Dark';

  @override
  String get readerColorPaper => 'Paper';

  @override
  String get readerFilterGrayscale => 'Grayscale';

  @override
  String get readerFilterInvert => 'Invert';

  @override
  String get readerLandscape => 'Landscape';

  @override
  String get readerFontSerif => 'Serif';

  @override
  String get authPhotoFromGallery => 'Photo from gallery';

  @override
  String get authAnimatedGifFile => 'Animated GIF file';

  @override
  String get authAlreadyHaveAccount => 'Already have an account?';

  @override
  String get authCouldNotRestoreNames =>
      'Could not restore both names. Check your connection.';

  @override
  String authCouldNotOpenProviderSignIn(String provider) {
    return 'Could not open $provider sign-in. Check your connection and try again.';
  }

  @override
  String get authCouldNotLoadOtherSignIn =>
      'Could not load other sign-in options.';

  @override
  String get authOrContinueWith => 'or continue with';

  @override
  String get authLibraryBackupIncomplete =>
      'Library backup incomplete. Please try again.';

  @override
  String get authLibrarySyncIncomplete =>
      'Library sync incomplete. Please try again.';

  @override
  String authSessionExpiredReconnect(String account) {
    return 'Your session expired. Enter your password to reconnect $account and sync your library.';
  }

  @override
  String get authConnectionReady => 'Connection ready';

  @override
  String get authCheckingConnection => 'Checking connection';

  @override
  String get authAllSetWelcomeBack => 'All set. Welcome back!';

  @override
  String get authCouldntFinishConnecting => 'Couldn’t finish connecting';

  @override
  String get authGettingThingsReady => 'Getting things ready…';

  @override
  String get authSavedDataStillHere =>
      'Your saved data is still here. Try again when you’re online.';

  @override
  String get authAccountListsStay => 'Your account and lists stay with you.';

  @override
  String get authTrackerConnectStartFailed => 'Couldn\'t start. Try again.';

  @override
  String get authTrackerConnectReadFailed =>
      'Couldn\'t read the tracker. Try again.';

  @override
  String get authCompleteSignInFailed =>
      'Couldn\'t complete sign-in. Get a new code and try again.';

  @override
  String get foreignImportUnavailableNoProfile =>
      'Unavailable until a profile is loaded; guest profiles cannot import';

  @override
  String get foreignImportUnavailableIncognito =>
      'Unavailable while incognito is on';

  @override
  String get foreignImportSubtitleKidsBlocked =>
      'Preview first; adult or unrated entries stay blocked on Kids profiles';

  @override
  String get foreignImportSubtitleToggleOff =>
      'Preview first; adult or unrated entries stay blocked until an 18+ toggle is on in Privacy';

  @override
  String get foreignImportSubtitleToggleOn =>
      'Preview first; adult entries can be added because an 18+ toggle is on';

  @override
  String get backupFileTooLargeToImport => 'That file is too large to import.';

  @override
  String get backupCouldNotReadThatFile => 'Could not read that file.';

  @override
  String get importFromAnotherAppQuestion => 'Import from another app?';

  @override
  String get importFromAnotherApp => 'Import from another app';

  @override
  String get addEntriesLabel => 'Add entries';

  @override
  String foreignImportPreviewCounts(
    int entries,
    int duplicates,
    int invalid,
    int unsupported,
    int blocked,
    int total,
  ) {
    return '$entries entries ready to add.\n$duplicates duplicates, $invalid invalid, $unsupported unsupported catalog, $blocked blocked by profile gate of $total seen.';
  }

  @override
  String get backupProfileChangedPreviewAgain =>
      'Profile changed; preview the file again.';

  @override
  String get importWasNotApplied => 'Import was not applied.';

  @override
  String foreignImportAddedReport(int added, int alreadyPresent, int blocked) {
    return 'Added $added, already present $alreadyPresent, blocked $blocked.';
  }

  @override
  String get restoreStremioAddonsFailed =>
      'Stremio addons could not be restored. Current addons were kept.';

  @override
  String get restoreSourcesLockedFailed =>
      'This profile uses the main profile\'s sources.';

  @override
  String get restoreSubscribedShowFailed => 'A subscribed show';

  @override
  String get restoreDeletedNotificationFailed => 'A deleted notification';

  @override
  String get restoreNotificationFailed => 'A notification';

  @override
  String get restoreProfileSourceListsFailed => 'Profile source lists';

  @override
  String restoreSourceReposFailed(String name) {
    return '$name repos';
  }

  @override
  String restoreSourceRepoFailed(String name, String detail) {
    return '$name repo: $detail';
  }

  @override
  String restoreProviderRepoFailed(String detail) {
    return 'Provider repo: $detail';
  }

  @override
  String restoreSourceRepositoryFailed(String name, String detail) {
    return '$name repository: $detail';
  }

  @override
  String restoreSourceExtensionFailed(String name, String detail) {
    return '$name extension: $detail';
  }

  @override
  String restoreSourceScraperFailed(String name, String detail) {
    return '$name scraper: $detail';
  }

  @override
  String restoreSourceExtensionUnclaimedFailed(String name, String detail) {
    return '$name extension: $detail (profile has not claimed this repository)';
  }

  @override
  String restoreSourcePluginFailed(String name, String detail) {
    return '$name plugin: $detail';
  }

  @override
  String restoreSourceItemFailed(String name, String detail) {
    return '$name source: $detail';
  }

  @override
  String restoreNovelSourceFailed(String detail) {
    return 'Novel source: $detail';
  }

  @override
  String restoreProviderFailed(String detail) {
    return 'Provider: $detail';
  }

  @override
  String restoreSmartCollectionsRefused(int imported, int refused) {
    return 'Smart collections: $imported restored, $refused refused (another profile, corrupt, or over the limit).';
  }

  @override
  String get stremioInstallInvalidUrl => 'invalid addon URL';

  @override
  String get stremioInstallUrlScheme =>
      'addon URL must start with http:// or https://';

  @override
  String get stremioInstallAlreadyInstalled => 'addon is already installed';

  @override
  String get stremioInstallCatalogueUnavailable => 'catalogue is unavailable';

  @override
  String get stremioInstallManifestIdentityChanged =>
      'This addon now reports a different identity. Reconfigure or remove it in Sources.';

  @override
  String get stremioInstallManifestRefreshFailed =>
      'This addon manifest could not be refreshed.';

  @override
  String get stremioInstallAddonNotInstalled => 'addon is not installed';

  @override
  String get stremioInstallAddonUrlUnavailable => 'addon URL is unavailable';

  @override
  String get stremioInstallSecureStorageUnavailable =>
      'secure storage is unavailable';

  @override
  String get stremioInstallAddonNoLongerAvailable =>
      'Addon is no longer available';

  @override
  String get stremioInstallCatalogueNoLongerAvailable =>
      'Catalogue is no longer available';

  @override
  String get stremioInstallGenreNoLongerAvailable =>
      'Genre is no longer available';

  @override
  String get stremioInstallAddonChangedWhileLoading =>
      'Addon changed while loading';

  @override
  String get stremioInstallTitleUnavailable => 'title is unavailable';

  @override
  String get stremioInstallConfigurationSwitchFailed =>
      'could not switch addon configuration';

  @override
  String get stremioInstallConfigurationChangedRetry =>
      'addon configuration changed; retry';

  @override
  String get stremioInstallInvalidConfiguration =>
      'invalid addon configuration';

  @override
  String get stremioInstallConfigurationSaveFailed =>
      'could not save addon configuration';

  @override
  String get stremioInstallRequestFailed => 'Addon request failed';

  @override
  String get novelTranslationTitle => 'Novel translation';

  @override
  String get novelTranslationChapterAction => 'Translate chapter';

  @override
  String get novelTranslationSelectionAction => 'Translate selection';

  @override
  String get novelTranslationNoTargetLanguage =>
      'Choose a target language in translation settings first.';

  @override
  String get novelTranslationSurfaceDisabled =>
      'Novel translation is turned off in translation settings.';

  @override
  String get novelTranslationEmptyText => 'There is no text to translate.';

  @override
  String get novelTranslationProviderError =>
      'The provider could not translate this text. Check your connection and provider setup.';

  @override
  String get novelTranslationTruncated =>
      'Only the beginning of this chapter was translated because it is very long.';

  @override
  String get translationSection => 'Translation';

  @override
  String get translationSourceLanguage => 'Source language';

  @override
  String get translationTargetLanguage => 'Target language';

  @override
  String get translationProvider => 'Online provider';

  @override
  String get translationInvalidInstanceUrl =>
      'Enter a valid instance URL (https://…) or leave it empty.';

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
      'Applies to this source only, for every profile on this device. Reset returns the source\'s defaults.';

  @override
  String get sourcePrefsScope =>
      'Stored by this source itself and shared by every profile on this device.';

  @override
  String get couldNotLoadSourceSettings =>
      'Could not load this source\'s settings. Check that the source is enabled, then try again.';

  @override
  String get sourceSettingsSaveFailed =>
      'Could not save this source\'s settings. Try again.';

  @override
  String get sourceSettingsCheckFailed =>
      'Could not check this source\'s settings. Tap to try again.';

  @override
  String nSelected(int count) {
    return '$count selected';
  }

  @override
  String get linkCopied => 'Link copied';

  @override
  String get shareIncognitoWarning =>
      'Incognito is on — this link still leaves the app.';

  @override
  String bulkMarkAborted(int count) {
    return 'Stopped partway — the profile changed, $count marked';
  }
}
