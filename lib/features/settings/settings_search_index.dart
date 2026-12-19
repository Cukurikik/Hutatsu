/// Search index for settings that live *inside* a sub-page.
///
/// The entry list in `settings_screen.dart` only knows about the ~26 category
/// rows, so "Search settings" could only ever return a folder: typing
/// "autoplay" surfaced **Playback**, not the *Autoplay next episode* toggle,
/// and anything nobody had hand-typed into a `keywords` string (e.g. "anime4k")
/// returned "No settings match" despite being a real setting.
///
/// Each leaf names one row a sub-page renders. A search result built from it
/// shows the setting's own title with its category underneath, and opens the
/// page that owns it — [parentId] points at the category row supplying the icon
/// and the tap.
///
/// **Titles are read through [AppLocalizations], not stored as text**, so the
/// results are in the reader's language and a search in that language matches.
/// Referencing the getter also means a renamed ARB key fails to compile rather
/// than silently dropping a setting out of search.
///
/// `settings_search_index_test.dart` reads the sub-page sources and fails when
/// a rendered setting isn't indexed, so this can't quietly rot.
library;

import '../../l10n/app_localizations.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Category rows that own a sub-page with searchable settings inside.
abstract final class LeafParent {
  static const playback = 'playback';
  static const reader = 'reader';
  static const appearance = 'appearance';
  static const posterCards = 'posterCards';
  static const privacy = 'privacy';
  static const storage = 'storage';
  static const downloads = 'downloads';
}

class SettingsLeaf {
  const SettingsLeaf(
    this.parentId,
    this.title, {
    this.keywords = '',
    this.iosOnly = false,
  });

  /// True for settings that only exist on iPhone (Live Activity):
  /// search hides them on Android/tvOS instead of leading to a page
  /// where the row is not rendered.
  final bool iosOnly;

  /// Which category row opens the page holding this setting.
  final EntityId parentId;

  /// The row's label, read from the active translations.
  final String Function(AppLocalizations) title;

  /// Extra terms that never render — synonyms and abbreviations people type
  /// instead of the label ("pip", "op", "subs"). English only: they widen an
  /// English search, while the localized [title] carries every other language.
  final String keywords;

  static final _spacing = RegExp(r'[\s-]+');

  bool matches(String q, AppLocalizations l10n) => '${title(l10n)} $keywords'
      .toLowerCase()
      .replaceAll(_spacing, ' ')
      .contains(q.replaceAll(_spacing, ' '));
}

/// Every setting reachable one level below the category rows.
final settingsLeaves = <SettingsLeaf>[
  // Playback → PlaybackSettingsScreen
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.defaultQuality,
    keywords: 'resolution 1080p 720p',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.defaultAudio,
    keywords: 'sub dub language',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.defaultAudioAnimeSubDub,
    keywords: 'sub dub',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.defaultSpeed,
    keywords: 'playback rate faster',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.videoDecoder,
    keywords: 'hardware software codec',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.videoRenderer,
    keywords: 'output gpu vulkan',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.anime4kEnhancement,
    keywords: 'upscale shader glsl anime4k',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.anime4kGPUTier,
    keywords: 'upscale shader quality anime4k',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.defaultPlayer,
    keywords: 'external mpv android native vlc',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.playerControls,
    keywords: 'buttons reorder hide bar',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.resumePlayback,
    keywords: 'continue where left off',
  ),
  // TV native player's on-screen seek buttons (and how far each press jumps).
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.seekButton,
    keywords: 'tv remote skip jump interval',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.seekButtonDuration,
    keywords: 'tv remote skip jump seconds',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.askBeforeJumping,
    keywords: 'confirm resume',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.autoAddToMyList,
    keywords: 'library watchlist',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.autoTrack,
    keywords: 'scrobble anilist mal simkl',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.closeConfirmation,
    keywords: 'exit confirm',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.autoplayNextEpisode,
    keywords: 'auto play continue',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.showNextEpisodePopup,
    keywords: 'up next card popup countdown',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.nextEpisodeCountdown,
    keywords: 'up next timer seconds delay countdown',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.autoSkipFillerEpisodes,
    keywords: 'filler tenrai',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.autoplayTrailer,
    keywords: 'auto play preview detail',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.playTrailersInHD,
    keywords: 'trailer 1080p quality',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.skipIntroButton,
    keywords: 'opening op ending ed',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.autoSkipOpening,
    keywords: 'op intro',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.autoSkipRecap,
    keywords: 'previously on',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.autoSkipEnding,
    keywords: 'ed outro credits',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.megaskipButton,
    keywords: 'jump forward megaskip',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.megaSkipDuration,
    keywords: 'jump forward seconds megaskip',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.keepScreenOn,
    keywords: 'wakelock awake display',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.nativeTVPlayer,
    keywords: 'exoplayer tv android',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.softwareAudioDolbyDTS,
    keywords: 'passthrough ac3 dolby dts',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.inAppMiniPlayer,
    keywords: 'minimize dock pinch resize',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.autoPictureInPicture,
    keywords: 'pip floating window',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.playerInfoOverlay,
    keywords: 'stats debug hud',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.showQualityLabel,
    keywords: 'resolution badge 1080p',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.orientationLock,
    keywords: 'rotate portrait landscape default player',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.doubleTapSkip,
    keywords: 'seek seconds gesture',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.gestureControls,
    keywords: 'swipe brightness volume',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.swipeToSeek,
    keywords: 'drag scrub gesture',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.holdFor2Speed,
    keywords: 'long press fast 2x',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.bufferAndCache,
    keywords: 'buffer cache memory disk mb seconds minutes length size stall android player custom',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.cacheNextEpisodeEarly,
    keywords: 'cache next episode early 4-10s buffer',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.clearImageVideoCache,
    keywords: 'storage free space',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.styledSubtitlesLibass,
    keywords: 'ass ssa styling subs libass',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.subtitleStyle,
    keywords: 'subs font colour outline size',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.subtitleLanguage,
    keywords: 'subs preferred language',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.opensubtitlesAPIKey,
    keywords: 'subs download account opensubtitles',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.autoDownloadSubtitles,
    keywords: 'subs opensubtitles',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.autoTranslateSubtitles,
    keywords: 'subs translate google',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.translateSubtitlesTo,
    keywords: 'subs language translate',
  ),

  SettingsLeaf(EntityId(LeafParent.playback), (l) => l.tvDecoderMode),
  SettingsLeaf(EntityId(LeafParent.playback), (l) => l.autoPlayerFallback),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.portraitVideoEdgeToEdge,
    keywords: 'portrait video full width mini player',
  ),
  SettingsLeaf(
    EntityId(LeafParent.playback),
    (l) => l.ambientPlayer,
    keywords: 'glow portrait',
  ),

  // Reading → ReaderSettingsScreen
  SettingsLeaf(
    EntityId(LeafParent.reader),
    (l) => l.readingMode,
    keywords: 'manga direction webtoon',
  ),
  SettingsLeaf(
    EntityId(LeafParent.reader),
    (l) => l.fit,
    keywords: 'width height page scale',
  ),
  SettingsLeaf(
    EntityId(LeafParent.reader),
    (l) => l.cropBorders,
    keywords: 'trim margins whitespace',
  ),
  SettingsLeaf(
    EntityId(LeafParent.reader),
    (l) => l.doublePageLandscape,
    keywords: 'spread facing pages',
  ),
  SettingsLeaf(
    EntityId(LeafParent.reader),
    (l) => l.preloadPages,
    keywords: 'ahead buffer manga',
  ),
  SettingsLeaf(
    EntityId(LeafParent.reader),
    (l) => l.tapZones,
    keywords: 'tapping regions navigation',
  ),
  SettingsLeaf(
    EntityId(LeafParent.reader),
    (l) => l.orientationLock,
    keywords: 'rotate portrait landscape',
  ),
  SettingsLeaf(
    EntityId(LeafParent.reader),
    (l) => l.keepScreenOn,
    keywords: 'wakelock awake display',
  ),
  SettingsLeaf(
    EntityId(LeafParent.reader),
    (l) => l.readerFullscreen,
    keywords: 'immersive hide status navigation bars',
  ),
  SettingsLeaf(
    EntityId(LeafParent.reader),
    (l) => l.background,
    keywords: 'colour theme page',
  ),
  SettingsLeaf(
    EntityId(LeafParent.reader),
    (l) => l.colourFilter,
    keywords: 'tint warmth night',
  ),
  SettingsLeaf(
    EntityId(LeafParent.reader),
    (l) => l.theme,
    keywords: 'novel colour sepia dark',
  ),
  SettingsLeaf(
    EntityId(LeafParent.reader),
    (l) => l.font,
    keywords: 'novel typeface family',
  ),
  SettingsLeaf(
    EntityId(LeafParent.reader),
    (l) => l.fontSize,
    keywords: 'novel text bigger smaller',
  ),
  SettingsLeaf(
    EntityId(LeafParent.reader),
    (l) => l.lineHeight,
    keywords: 'novel leading spacing',
  ),
  SettingsLeaf(
    EntityId(LeafParent.reader),
    (l) => l.paragraphSpacing,
    keywords: 'novel gap',
  ),
  SettingsLeaf(
    EntityId(LeafParent.reader),
    (l) => l.margin,
    keywords: 'novel padding edge',
  ),
  SettingsLeaf(
    EntityId(LeafParent.reader),
    (l) => l.justifyText,
    keywords: 'novel align',
  ),
  SettingsLeaf(
    EntityId(LeafParent.reader),
    (l) => l.textDirection,
    keywords: 'novel rtl ltr',
  ),
  SettingsLeaf(
    EntityId(LeafParent.reader),
    (l) => l.paginated,
    keywords: 'novel pages scroll book',
  ),

  SettingsLeaf(EntityId(LeafParent.reader), (l) => l.showPageNumber),
  // Rendered twice under the same title (manga row + the novel row shown
  // when novel pagination is on); one leaf covers both, the index matches
  // by title.
  SettingsLeaf(
    EntityId(LeafParent.reader),
    (l) => l.paperPageTurn,
    keywords: 'paper turn flip page curl animation single-page',
  ),
  SettingsLeaf(EntityId(LeafParent.reader), (l) => l.mangaTranslationSettings),
  SettingsLeaf(EntityId(LeafParent.reader), (l) => l.mangaTranslationAppearance),

  // Interface → AppearanceScreen
  SettingsLeaf(EntityId(LeafParent.appearance), (l) => l.customColour),
  SettingsLeaf(
    EntityId(LeafParent.appearance),
    (l) => l.materialYou,
    keywords: 'wallpaper colours dynamic theme',
  ),
  SettingsLeaf(
    EntityId(LeafParent.appearance),
    (l) => l.pureBlackBackground,
    keywords: 'oled amoled dark',
  ),
  SettingsLeaf(
    EntityId(LeafParent.appearance),
    (l) => l.backgroundColour,
    keywords: 'background color theme dark',
  ),
  SettingsLeaf(
    EntityId(LeafParent.appearance),
    (l) => l.adaptiveColour,
    keywords: 'poster background tint color theme',
  ),
  SettingsLeaf(
    EntityId(LeafParent.appearance),
    (l) => l.posterAccent,
    keywords: 'poster accent color theme artwork dynamic',
  ),
  SettingsLeaf(
    EntityId(LeafParent.appearance),
    (l) => l.titleArtwork,
    keywords: 'logo title detail artwork',
  ),
  SettingsLeaf(
    EntityId(LeafParent.appearance),
    (l) => l.appFont,
    keywords: 'font typeface text',
  ),
  SettingsLeaf(
    EntityId(LeafParent.appearance),
    (l) => l.reverseEpisodeListAlwaysOn,
    keywords: 'episodes newest first reverse order',
  ),
  SettingsLeaf(
    EntityId(LeafParent.appearance),
    (l) => l.hapticFeedback,
    keywords: 'vibration haptics touch gestures',
  ),
  SettingsLeaf(
    EntityId(LeafParent.appearance),
    (l) => l.coachMarksSetting,
    keywords: 'coach mark hint tip guide onboarding help',
  ),
  SettingsLeaf(
    EntityId(LeafParent.appearance),
    (l) => l.animateLists,
    keywords: 'fade scroll animation',
  ),
  SettingsLeaf(
    EntityId(LeafParent.appearance),
    (l) => l.animationStyle,
    keywords: 'transition motion',
  ),

  // Interface → PosterCardSettingsScreen
  SettingsLeaf(
    EntityId(LeafParent.posterCards),
    (l) => l.posterCardShape,
    keywords: 'poster portrait landscape wide shape',
  ),
  SettingsLeaf(
    EntityId(LeafParent.posterCards),
    (l) => l.posterPortraitCardSize,
    keywords: 'poster portrait card size small large',
  ),
  SettingsLeaf(
    EntityId(LeafParent.posterCards),
    (l) => l.posterLandscapeCardSize,
    keywords: 'poster landscape wide card size small large',
  ),
  SettingsLeaf(
    EntityId(LeafParent.posterCards),
    (l) => l.posterTitlePlacement,
    keywords: 'poster title inside below automatic',
  ),
  SettingsLeaf(
    EntityId(LeafParent.posterCards),
    (l) => l.posterCardTitleArtwork,
    keywords: 'poster logo title artwork',
  ),
  SettingsLeaf(
    EntityId(LeafParent.posterCards),
    (l) => l.quality,
    keywords: 'poster badge hd quality',
  ),
  SettingsLeaf(
    EntityId(LeafParent.posterCards),
    (l) => l.posterSubDubBadge,
    keywords: 'poster badge sub dub audio',
  ),
  SettingsLeaf(
    EntityId(LeafParent.posterCards),
    (l) => l.score,
    keywords: 'poster badge rating score',
  ),
  SettingsLeaf(
    EntityId(LeafParent.posterCards),
    (l) => l.smartRuleGenre,
    keywords: 'poster badge genre category',
  ),
  SettingsLeaf(
    EntityId(LeafParent.posterCards),
    (l) => l.posterAdultBadge,
    keywords: 'poster badge adult 18 age rating',
  ),
  SettingsLeaf(
    EntityId(LeafParent.posterCards),
    (l) => l.posterWatchProgressBadge,
    keywords: 'poster badge watched progress tracker',
  ),
  SettingsLeaf(
    EntityId(LeafParent.posterCards),
    (l) => l.customPosterSection,
    keywords: 'custom poster source url rpdb',
  ),
  SettingsLeaf(
    EntityId(LeafParent.posterCards),
    (l) => l.customPosterUse,
    keywords: 'custom poster source url rpdb',
  ),
  SettingsLeaf(
    EntityId(LeafParent.posterCards),
    (l) => l.customPosterHideLabels,
    keywords: 'custom poster hide badges labels',
  ),

  // Advanced → PrivacySettingsScreen
  SettingsLeaf(
    EntityId(LeafParent.privacy),
    (l) => l.incognitoMode,
    keywords: 'private pause history tracking',
  ),
  SettingsLeaf(
    EntityId(LeafParent.privacy),
    (l) => l.liveActivityShowTitles,
    keywords: 'live activity dynamic island lock screen title ios',
    iosOnly: true,
  ),
  SettingsLeaf(
    EntityId(LeafParent.privacy),
    (l) => l.siriSpotlightTitle,
    keywords: 'siri shortcuts spotlight search ios library',
    iosOnly: true,
  ),
  SettingsLeaf(
    EntityId(LeafParent.privacy),
    (l) => l.widgetShowTitles,
    keywords: 'widget home screen lock screen continue watching title cover',
  ),
  SettingsLeaf(
    EntityId(LeafParent.privacy),
    (l) => l.shareExtensionTitle,
    keywords: 'share extension ios link text save search',
    iosOnly: true,
  ),
  SettingsLeaf(
    EntityId(LeafParent.privacy),
    (l) => l.savedLinksTitle,
    keywords: 'saved links share extension ios',
    iosOnly: true,
  ),
  SettingsLeaf(
    EntityId(LeafParent.privacy),
    (l) => l.bgTasksTitle,
    keywords: 'background bgtask refresh processing ios episode download schedule',
    iosOnly: true,
  ),
  SettingsLeaf(
    EntityId(LeafParent.privacy),
    (l) => l.bgWifiOnlyTitle,
    keywords: 'background wifi download battery ios',
    iosOnly: true,
  ),
  SettingsLeaf(
    EntityId(LeafParent.privacy),
    (l) => l.showNSFWSources,
    keywords: 'adult 18+ nsfw',
  ),
  SettingsLeaf(
    EntityId(LeafParent.privacy),
    (l) => l.enableNSFWSources2,
    keywords: 'adult 18+ nsfw aniyomi',
  ),
  SettingsLeaf(
    EntityId(LeafParent.privacy),
    (l) => l.adultCatalogue,
    keywords: 'adult 18+ nsfw anilist mal tmdb catalogue hentai',
  ),
  SettingsLeaf(
    EntityId(LeafParent.privacy),
    (l) => l.enableAdultCatalogue,
    keywords: 'adult 18+ nsfw catalogue confirm show titles',
  ),
  SettingsLeaf(
    EntityId(LeafParent.privacy),
    (l) => l.enableNSFWSources,
    keywords: 'adult 18+ nsfw sources confirm enable',
  ),
  SettingsLeaf(
    EntityId(LeafParent.privacy),
    (l) => l.showNSFWAniyomiSources,
    keywords: 'adult 18+ nsfw aniyomi confirm show',
  ),

  // Downloads → StorageSettingsScreen
  SettingsLeaf(
    EntityId(LeafParent.storage),
    (l) => l.clearImageCache,
    keywords: 'free space covers',
  ),
  SettingsLeaf(
    EntityId(LeafParent.storage),
    (l) => l.clearProviderCache,
    keywords: 'free space js sources',
  ),

  // Downloads → DownloadLocationScreen
  SettingsLeaf(
    EntityId(LeafParent.downloads),
    (l) => l.chooseFolder,
    keywords: 'location saf path storage',
  ),
  SettingsLeaf(
    EntityId(LeafParent.downloads),
    (l) => l.resetToDefault,
    keywords: 'location folder path',
  ),
  SettingsLeaf(
    EntityId(LeafParent.downloads),
    (l) => l.keepDownloadsPrivate,
    keywords: 'private hidden app storage downloads folder',
  ),
  SettingsLeaf(
    EntityId(LeafParent.downloads),
    (l) => l.smartDownloads,
    keywords: 'smart auto next episodes wifi storage limit gb delete finished pin',
  ),
];
