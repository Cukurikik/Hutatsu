import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_de.dart';
import 'app_localizations_en.dart';
import 'app_localizations_es.dart';
import 'app_localizations_fr.dart';
import 'app_localizations_id.dart';
import 'app_localizations_it.dart';
import 'app_localizations_ja.dart';
import 'app_localizations_pt.dart';
import 'app_localizations_tr.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('ar'),
    Locale('de'),
    Locale('es'),
    Locale('fr'),
    Locale('id'),
    Locale('it'),
    Locale('ja'),
    Locale('pt'),
    Locale('tr'),
    Locale('zh'),
    Locale('zh', 'TW'),
  ];

  /// No description provided for @metadataSources.
  ///
  /// In en, this message translates to:
  /// **'Metadata sources'**
  String get metadataSources;

  /// No description provided for @metadataCover.
  ///
  /// In en, this message translates to:
  /// **'Poster'**
  String get metadataCover;

  /// No description provided for @metadataConflict.
  ///
  /// In en, this message translates to:
  /// **'Sources differ: {field}'**
  String metadataConflict(String field);

  /// No description provided for @metadataUnknown.
  ///
  /// In en, this message translates to:
  /// **'Not known yet: {fields}'**
  String metadataUnknown(String fields);

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @ok.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get ok;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @search.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get search;

  /// No description provided for @gifPickerTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose a GIF'**
  String get gifPickerTitle;

  /// No description provided for @gifPickerSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search KLIPY'**
  String get gifPickerSearchHint;

  /// No description provided for @gifPickerUnavailable.
  ///
  /// In en, this message translates to:
  /// **'GIF search is unavailable right now.'**
  String get gifPickerUnavailable;

  /// No description provided for @gifPickerSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in to search for GIFs.'**
  String get gifPickerSignIn;

  /// No description provided for @gifPickerLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load GIFs. Check your connection.'**
  String get gifPickerLoadFailed;

  /// No description provided for @gifPickerSearchPrompt.
  ///
  /// In en, this message translates to:
  /// **'Search for a GIF'**
  String get gifPickerSearchPrompt;

  /// No description provided for @gifPickerNoResults.
  ///
  /// In en, this message translates to:
  /// **'No GIFs found'**
  String get gifPickerNoResults;

  /// No description provided for @gifPickerSelect.
  ///
  /// In en, this message translates to:
  /// **'Select GIF'**
  String get gifPickerSelect;

  /// No description provided for @gifPickerSelectTitle.
  ///
  /// In en, this message translates to:
  /// **'Select {title}'**
  String gifPickerSelectTitle(String title);

  /// No description provided for @gifPickerPoweredBy.
  ///
  /// In en, this message translates to:
  /// **'Powered by KLIPY'**
  String get gifPickerPoweredBy;

  /// No description provided for @off.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get off;

  /// No description provided for @on.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get on;

  /// No description provided for @done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// No description provided for @next.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get next;

  /// No description provided for @back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// Boot splash: label for the Firebase init stage.
  ///
  /// In en, this message translates to:
  /// **'Firebase'**
  String get bootStageFirebase;

  /// Boot splash: label for the Apple TV detection stage.
  ///
  /// In en, this message translates to:
  /// **'Apple TV'**
  String get bootStageAppleTv;

  /// Boot splash: label for the offline-probe stage.
  ///
  /// In en, this message translates to:
  /// **'Connection check'**
  String get bootStageOfflineProbe;

  /// Boot splash: label for the media_kit init stage.
  ///
  /// In en, this message translates to:
  /// **'Media player'**
  String get bootStageMediaKit;

  /// Boot splash: label for the Hive splash-box stage.
  ///
  /// In en, this message translates to:
  /// **'Local storage'**
  String get bootStageHive;

  /// Boot splash: label for the Supabase init stage.
  ///
  /// In en, this message translates to:
  /// **'Cloud sync'**
  String get bootStageSupabase;

  /// Boot splash: shown before the first stage starts.
  ///
  /// In en, this message translates to:
  /// **'Starting…'**
  String get bootStageStarting;

  /// Boot splash: a stage failed to start.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t start {stage}'**
  String bootStageFailed(String stage);

  /// Boot splash: continue booting with the fallback for the failed stage.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get bootContinue;

  /// Boot splash: retry only the failed stage; count is manual retries left.
  ///
  /// In en, this message translates to:
  /// **'Retry ({count} left)'**
  String bootRetryWithCount(int count);

  /// Boot splash: shown when manual retries for a stage are exhausted. Only for stages with a background retry (Supabase).
  ///
  /// In en, this message translates to:
  /// **'Continuing without {stage} — it will retry in the background.'**
  String bootFallbackNote(String stage);

  /// Boot splash: shown when manual retries for a stage are exhausted; only Supabase has a background retry, so other stages must not promise one.
  ///
  /// In en, this message translates to:
  /// **'Continuing without {stage}.'**
  String bootFallbackNoteGeneric(String stage);

  /// No description provided for @edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get edit;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @share.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get share;

  /// No description provided for @copy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get copy;

  /// No description provided for @play.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get play;

  /// No description provided for @pause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get pause;

  /// No description provided for @yes.
  ///
  /// In en, this message translates to:
  /// **'Yes'**
  String get yes;

  /// No description provided for @no.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get no;

  /// No description provided for @all.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get all;

  /// No description provided for @none.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get none;

  /// No description provided for @auto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get auto;

  /// No description provided for @add.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get add;

  /// No description provided for @remove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get remove;

  /// No description provided for @install.
  ///
  /// In en, this message translates to:
  /// **'Install'**
  String get install;

  /// No description provided for @uninstall.
  ///
  /// In en, this message translates to:
  /// **'Uninstall'**
  String get uninstall;

  /// No description provided for @reset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get reset;

  /// No description provided for @clear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clear;

  /// No description provided for @resume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get resume;

  /// No description provided for @download.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get download;

  /// No description provided for @update.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get update;

  /// No description provided for @apply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get apply;

  /// No description provided for @enable.
  ///
  /// In en, this message translates to:
  /// **'Enable'**
  String get enable;

  /// No description provided for @create.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get create;

  /// No description provided for @rename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get rename;

  /// No description provided for @move.
  ///
  /// In en, this message translates to:
  /// **'Move'**
  String get move;

  /// No description provided for @join.
  ///
  /// In en, this message translates to:
  /// **'Join'**
  String get join;

  /// No description provided for @leave.
  ///
  /// In en, this message translates to:
  /// **'Leave'**
  String get leave;

  /// No description provided for @skip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get skip;

  /// No description provided for @later.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get later;

  /// No description provided for @dismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get dismiss;

  /// No description provided for @dragDownToDismiss.
  ///
  /// In en, this message translates to:
  /// **'Drag down to dismiss'**
  String get dragDownToDismiss;

  /// No description provided for @releaseToDismiss.
  ///
  /// In en, this message translates to:
  /// **'Release to dismiss'**
  String get releaseToDismiss;

  /// No description provided for @refresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get refresh;

  /// No description provided for @more.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get more;

  /// No description provided for @info.
  ///
  /// In en, this message translates to:
  /// **'Info'**
  String get info;

  /// No description provided for @filter.
  ///
  /// In en, this message translates to:
  /// **'Filter'**
  String get filter;

  /// No description provided for @bookmarked.
  ///
  /// In en, this message translates to:
  /// **'Bookmarked'**
  String get bookmarked;

  /// No description provided for @bookmarkChapter.
  ///
  /// In en, this message translates to:
  /// **'Bookmark chapter'**
  String get bookmarkChapter;

  /// No description provided for @removeChapterBookmark.
  ///
  /// In en, this message translates to:
  /// **'Remove chapter bookmark'**
  String get removeChapterBookmark;

  /// No description provided for @noBookmarkedChapters.
  ///
  /// In en, this message translates to:
  /// **'No bookmarked chapters'**
  String get noBookmarkedChapters;

  /// No description provided for @connect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get connect;

  /// No description provided for @disconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get disconnect;

  /// No description provided for @signIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get signIn;

  /// No description provided for @logOut.
  ///
  /// In en, this message translates to:
  /// **'Log out'**
  String get logOut;

  /// No description provided for @tryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get tryAgain;

  /// No description provided for @showDetails.
  ///
  /// In en, this message translates to:
  /// **'Show details'**
  String get showDetails;

  /// No description provided for @hideDetails.
  ///
  /// In en, this message translates to:
  /// **'Hide details'**
  String get hideDetails;

  /// No description provided for @notNow.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get notNow;

  /// No description provided for @change.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get change;

  /// No description provided for @go.
  ///
  /// In en, this message translates to:
  /// **'Go'**
  String get go;

  /// No description provided for @read.
  ///
  /// In en, this message translates to:
  /// **'Read'**
  String get read;

  /// No description provided for @web.
  ///
  /// In en, this message translates to:
  /// **'Web'**
  String get web;

  /// No description provided for @live.
  ///
  /// In en, this message translates to:
  /// **'Live'**
  String get live;

  /// No description provided for @sub.
  ///
  /// In en, this message translates to:
  /// **'Sub'**
  String get sub;

  /// No description provided for @dub.
  ///
  /// In en, this message translates to:
  /// **'Dub'**
  String get dub;

  /// No description provided for @nsfw.
  ///
  /// In en, this message translates to:
  /// **'NSFW'**
  String get nsfw;

  /// No description provided for @system.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get system;

  /// No description provided for @custom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get custom;

  /// No description provided for @customRange.
  ///
  /// In en, this message translates to:
  /// **'Custom range'**
  String get customRange;

  /// No description provided for @defaultLabel.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get defaultLabel;

  /// No description provided for @selected.
  ///
  /// In en, this message translates to:
  /// **'selected'**
  String get selected;

  /// No description provided for @loading.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get loading;

  /// No description provided for @searching.
  ///
  /// In en, this message translates to:
  /// **'Searching'**
  String get searching;

  /// No description provided for @searchingEllipsis.
  ///
  /// In en, this message translates to:
  /// **'searching…'**
  String get searchingEllipsis;

  /// No description provided for @downloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading…'**
  String get downloading;

  /// No description provided for @updating.
  ///
  /// In en, this message translates to:
  /// **'Updating…'**
  String get updating;

  /// No description provided for @testing.
  ///
  /// In en, this message translates to:
  /// **'Testing…'**
  String get testing;

  /// No description provided for @searchOk.
  ///
  /// In en, this message translates to:
  /// **'Search OK'**
  String get searchOk;

  /// No description provided for @working.
  ///
  /// In en, this message translates to:
  /// **'Working'**
  String get working;

  /// No description provided for @dead.
  ///
  /// In en, this message translates to:
  /// **'Dead'**
  String get dead;

  /// No description provided for @error.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get error;

  /// No description provided for @appLanguage.
  ///
  /// In en, this message translates to:
  /// **'App language'**
  String get appLanguage;

  /// No description provided for @appLanguageSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Interface language'**
  String get appLanguageSubtitle;

  /// No description provided for @appLanguageSystem.
  ///
  /// In en, this message translates to:
  /// **'System (auto)'**
  String get appLanguageSystem;

  /// No description provided for @appLanguageSystemSubtitle.
  ///
  /// In en, this message translates to:
  /// **'System ({name})'**
  String appLanguageSystemSubtitle(String name);

  /// No description provided for @appLanguageKeywords.
  ///
  /// In en, this message translates to:
  /// **'language locale translation i18n interface japanese chinese spanish german french italian'**
  String get appLanguageKeywords;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @settingsSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search settings'**
  String get settingsSearchHint;

  /// No description provided for @settingsNoMatch.
  ///
  /// In en, this message translates to:
  /// **'No settings match \"{query}\"'**
  String settingsNoMatch(String query);

  /// No description provided for @settingsSectionAccount.
  ///
  /// In en, this message translates to:
  /// **'Account & sync'**
  String get settingsSectionAccount;

  /// No description provided for @settingsSectionSources.
  ///
  /// In en, this message translates to:
  /// **'Sources'**
  String get settingsSectionSources;

  /// No description provided for @settingsSectionPlayback.
  ///
  /// In en, this message translates to:
  /// **'Playback'**
  String get settingsSectionPlayback;

  /// No description provided for @settingsSectionReading.
  ///
  /// In en, this message translates to:
  /// **'Reading'**
  String get settingsSectionReading;

  /// No description provided for @settingsSectionHistory.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get settingsSectionHistory;

  /// No description provided for @settingsSectionDownloads.
  ///
  /// In en, this message translates to:
  /// **'Downloads'**
  String get settingsSectionDownloads;

  /// No description provided for @settingsSectionInterface.
  ///
  /// In en, this message translates to:
  /// **'Interface'**
  String get settingsSectionInterface;

  /// No description provided for @settingsSectionNotifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get settingsSectionNotifications;

  /// No description provided for @settingsSectionAdvanced.
  ///
  /// In en, this message translates to:
  /// **'Advanced'**
  String get settingsSectionAdvanced;

  /// No description provided for @settingsSectionAbout.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get settingsSectionAbout;

  /// No description provided for @settingsSectionAccountSummary.
  ///
  /// In en, this message translates to:
  /// **'Trackers, Discord, backup, sync'**
  String get settingsSectionAccountSummary;

  /// No description provided for @settingsSectionSourcesSummary.
  ///
  /// In en, this message translates to:
  /// **'Providers, active source, updates'**
  String get settingsSectionSourcesSummary;

  /// No description provided for @settingsSectionPlaybackSummary.
  ///
  /// In en, this message translates to:
  /// **'Quality, autoplay, speed'**
  String get settingsSectionPlaybackSummary;

  /// No description provided for @settingsSectionReadingSummary.
  ///
  /// In en, this message translates to:
  /// **'Manga & novel reader defaults'**
  String get settingsSectionReadingSummary;

  /// No description provided for @settingsSectionHistorySummary.
  ///
  /// In en, this message translates to:
  /// **'Shows you\'ve watched'**
  String get settingsSectionHistorySummary;

  /// No description provided for @settingsSectionDownloadsSummary.
  ///
  /// In en, this message translates to:
  /// **'Downloads, storage, torrents'**
  String get settingsSectionDownloadsSummary;

  /// No description provided for @settingsSectionInterfaceSummary.
  ///
  /// In en, this message translates to:
  /// **'Appearance, language, search layout'**
  String get settingsSectionInterfaceSummary;

  /// No description provided for @settingsSectionNotificationsSummary.
  ///
  /// In en, this message translates to:
  /// **'New-episode alerts'**
  String get settingsSectionNotificationsSummary;

  /// No description provided for @settingsSectionAdvancedSummary.
  ///
  /// In en, this message translates to:
  /// **'DNS, privacy, logs'**
  String get settingsSectionAdvancedSummary;

  /// No description provided for @settingsSectionAboutSummary.
  ///
  /// In en, this message translates to:
  /// **'Updates, support, version'**
  String get settingsSectionAboutSummary;

  /// No description provided for @couldNotExportLogs.
  ///
  /// In en, this message translates to:
  /// **'Could not export logs'**
  String get couldNotExportLogs;

  /// No description provided for @logsShareSubject.
  ///
  /// In en, this message translates to:
  /// **'Hutatsu logs'**
  String get logsShareSubject;

  /// No description provided for @signInSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Sync your list, history & continue watching'**
  String get signInSubtitle;

  /// No description provided for @signInSubtitleTv.
  ///
  /// In en, this message translates to:
  /// **'Sync your list & continue watching'**
  String get signInSubtitleTv;

  /// No description provided for @connections.
  ///
  /// In en, this message translates to:
  /// **'Connections'**
  String get connections;

  /// No description provided for @discord.
  ///
  /// In en, this message translates to:
  /// **'Discord'**
  String get discord;

  /// No description provided for @discordSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Rich Presence — show your status'**
  String get discordSubtitle;

  /// No description provided for @discordActivityStatus.
  ///
  /// In en, this message translates to:
  /// **'Activity status'**
  String get discordActivityStatus;

  /// No description provided for @discordOnlineStatus.
  ///
  /// In en, this message translates to:
  /// **'Discord status'**
  String get discordOnlineStatus;

  /// No description provided for @presenceInvisible.
  ///
  /// In en, this message translates to:
  /// **'Invisible'**
  String get presenceInvisible;

  /// No description provided for @presenceOnline.
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get presenceOnline;

  /// No description provided for @presenceIdle.
  ///
  /// In en, this message translates to:
  /// **'Idle'**
  String get presenceIdle;

  /// No description provided for @presenceDnd.
  ///
  /// In en, this message translates to:
  /// **'Do not disturb'**
  String get presenceDnd;

  /// No description provided for @presenceNameShows.
  ///
  /// In en, this message translates to:
  /// **'Name shows'**
  String get presenceNameShows;

  /// No description provided for @presenceDetailsShows.
  ///
  /// In en, this message translates to:
  /// **'Details show'**
  String get presenceDetailsShows;

  /// No description provided for @presenceStateShows.
  ///
  /// In en, this message translates to:
  /// **'State shows'**
  String get presenceStateShows;

  /// No description provided for @presenceSourceApp.
  ///
  /// In en, this message translates to:
  /// **'App name'**
  String get presenceSourceApp;

  /// No description provided for @presenceSourceTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get presenceSourceTitle;

  /// No description provided for @presenceSourceEpisode.
  ///
  /// In en, this message translates to:
  /// **'Episode'**
  String get presenceSourceEpisode;

  /// No description provided for @presenceLargeImage.
  ///
  /// In en, this message translates to:
  /// **'Large image'**
  String get presenceLargeImage;

  /// No description provided for @presenceSmallImage.
  ///
  /// In en, this message translates to:
  /// **'Small image'**
  String get presenceSmallImage;

  /// No description provided for @presenceImagePoster.
  ///
  /// In en, this message translates to:
  /// **'Poster'**
  String get presenceImagePoster;

  /// No description provided for @presenceImageLogo.
  ///
  /// In en, this message translates to:
  /// **'App logo'**
  String get presenceImageLogo;

  /// No description provided for @presenceImageOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get presenceImageOff;

  /// No description provided for @presenceShowButton.
  ///
  /// In en, this message translates to:
  /// **'Open button'**
  String get presenceShowButton;

  /// No description provided for @presenceButtonLabel.
  ///
  /// In en, this message translates to:
  /// **'Button label'**
  String get presenceButtonLabel;

  /// No description provided for @presenceButtonLabelHint.
  ///
  /// In en, this message translates to:
  /// **'Open in Hutatsu'**
  String get presenceButtonLabelHint;

  /// No description provided for @presenceShowWhenPaused.
  ///
  /// In en, this message translates to:
  /// **'Show when paused'**
  String get presenceShowWhenPaused;

  /// No description provided for @presenceBrowsingTitle.
  ///
  /// In en, this message translates to:
  /// **'Show browsing title'**
  String get presenceBrowsingTitle;

  /// No description provided for @presencePreview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get presencePreview;

  /// No description provided for @watchParty.
  ///
  /// In en, this message translates to:
  /// **'Watch Party'**
  String get watchParty;

  /// No description provided for @watchPartySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Create or join a watch party with friends'**
  String get watchPartySubtitle;

  /// No description provided for @signInToWatchTogether.
  ///
  /// In en, this message translates to:
  /// **'Sign in to watch together'**
  String get signInToWatchTogether;

  /// No description provided for @syncLibraryToCloud.
  ///
  /// In en, this message translates to:
  /// **'Sync library to cloud'**
  String get syncLibraryToCloud;

  /// No description provided for @syncLibraryToCloudSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Re-upload history & list to this account'**
  String get syncLibraryToCloudSubtitle;

  /// No description provided for @signInFirst.
  ///
  /// In en, this message translates to:
  /// **'Sign in first'**
  String get signInFirst;

  /// No description provided for @reconnectToSyncLibrary.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to sync your library.'**
  String get reconnectToSyncLibrary;

  /// No description provided for @syncingLibraryToCloud.
  ///
  /// In en, this message translates to:
  /// **'Syncing your library to cloud…'**
  String get syncingLibraryToCloud;

  /// No description provided for @backupAndRestore.
  ///
  /// In en, this message translates to:
  /// **'Backup & Restore'**
  String get backupAndRestore;

  /// No description provided for @backupAndRestoreSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Save your sources, list & settings'**
  String get backupAndRestoreSubtitle;

  /// No description provided for @providers.
  ///
  /// In en, this message translates to:
  /// **'Providers'**
  String get providers;

  /// No description provided for @providersEnabledCount.
  ///
  /// In en, this message translates to:
  /// **'{count} enabled'**
  String providersEnabledCount(int count);

  /// No description provided for @activeSource.
  ///
  /// In en, this message translates to:
  /// **'Active source'**
  String get activeSource;

  /// No description provided for @streamingServices.
  ///
  /// In en, this message translates to:
  /// **'Streaming Services'**
  String get streamingServices;

  /// No description provided for @streamingServicesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Browse what each service carries where you are'**
  String get streamingServicesSubtitle;

  /// No description provided for @streamingServicesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No services listed for this country'**
  String get streamingServicesEmpty;

  /// No description provided for @streamingServicesMetadataNote.
  ///
  /// In en, this message translates to:
  /// **'Browsing only — titles still play through your own sources'**
  String get streamingServicesMetadataNote;

  /// No description provided for @pinAsHomeRow.
  ///
  /// In en, this message translates to:
  /// **'Pin as home row'**
  String get pinAsHomeRow;

  /// No description provided for @unpinHomeRow.
  ///
  /// In en, this message translates to:
  /// **'Unpin'**
  String get unpinHomeRow;

  /// No description provided for @pinLimitReached.
  ///
  /// In en, this message translates to:
  /// **'You can pin up to {count} services'**
  String pinLimitReached(int count);

  /// No description provided for @streamingRegion.
  ///
  /// In en, this message translates to:
  /// **'Streaming region'**
  String get streamingRegion;

  /// No description provided for @streamingRegionSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Which country\'s catalogue to show'**
  String get streamingRegionSubtitle;

  /// No description provided for @sourceHealth.
  ///
  /// In en, this message translates to:
  /// **'Source health'**
  String get sourceHealth;

  /// No description provided for @sourceHealthSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Test which sources are working'**
  String get sourceHealthSubtitle;

  /// No description provided for @sourceUpdates.
  ///
  /// In en, this message translates to:
  /// **'Source updates'**
  String get sourceUpdates;

  /// No description provided for @sourceUpdatesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Notify when installed sources have updates'**
  String get sourceUpdatesSubtitle;

  /// No description provided for @autoUpdateExtensions.
  ///
  /// In en, this message translates to:
  /// **'Auto-update extensions'**
  String get autoUpdateExtensions;

  /// No description provided for @autoUpdateExtensionsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Update installed sources automatically on launch'**
  String get autoUpdateExtensionsSubtitle;

  /// No description provided for @playback.
  ///
  /// In en, this message translates to:
  /// **'Playback'**
  String get playback;

  /// No description provided for @playbackSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Quality, autoplay, speed'**
  String get playbackSubtitle;

  /// No description provided for @reader.
  ///
  /// In en, this message translates to:
  /// **'Reader'**
  String get reader;

  /// No description provided for @readerSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Manga & novel reading defaults'**
  String get readerSubtitle;

  /// No description provided for @history.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get history;

  /// No description provided for @historySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Shows you\'ve watched'**
  String get historySubtitle;

  /// No description provided for @downloads.
  ///
  /// In en, this message translates to:
  /// **'Downloads'**
  String get downloads;

  /// No description provided for @downloadsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Manage your downloaded episodes'**
  String get downloadsSubtitle;

  /// No description provided for @downloadsSubtitleTv.
  ///
  /// In en, this message translates to:
  /// **'Watch offline'**
  String get downloadsSubtitleTv;

  /// No description provided for @storage.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get storage;

  /// No description provided for @storageSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Manage space used by the app'**
  String get storageSubtitle;

  /// No description provided for @torrents.
  ///
  /// In en, this message translates to:
  /// **'Torrents'**
  String get torrents;

  /// No description provided for @torrentsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Streaming & data settings'**
  String get torrentsSubtitle;

  /// No description provided for @appearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearance;

  /// No description provided for @appearanceSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Accent colour, poster badges'**
  String get appearanceSubtitle;

  /// No description provided for @searchLayout.
  ///
  /// In en, this message translates to:
  /// **'Search layout'**
  String get searchLayout;

  /// No description provided for @searchLayoutSubtitle.
  ///
  /// In en, this message translates to:
  /// **'How cross-source results are shown'**
  String get searchLayoutSubtitle;

  /// No description provided for @searchLayoutBlurb.
  ///
  /// In en, this message translates to:
  /// **'How cross-source results are shown. Vertical = a grid per source; Horizontal = a scrolling row per source.'**
  String get searchLayoutBlurb;

  /// No description provided for @searchLayoutVertical.
  ///
  /// In en, this message translates to:
  /// **'Vertical (grid)'**
  String get searchLayoutVertical;

  /// No description provided for @searchLayoutHorizontal.
  ///
  /// In en, this message translates to:
  /// **'Horizontal (rows)'**
  String get searchLayoutHorizontal;

  /// No description provided for @batchDownloadStyle.
  ///
  /// In en, this message translates to:
  /// **'Batch download style'**
  String get batchDownloadStyle;

  /// No description provided for @batchDownloadStyleSubtitle.
  ///
  /// In en, this message translates to:
  /// **'How the multi-episode sheet looks'**
  String get batchDownloadStyleSubtitle;

  /// No description provided for @batchDownloadStyleBlurb.
  ///
  /// In en, this message translates to:
  /// **'The sheet shown when you download a whole season. Both download exactly the same — only the picker looks different.'**
  String get batchDownloadStyleBlurb;

  /// No description provided for @batchDownloadClassic.
  ///
  /// In en, this message translates to:
  /// **'Classic'**
  String get batchDownloadClassic;

  /// No description provided for @batchDownloadClassicBlurb.
  ///
  /// In en, this message translates to:
  /// **'The full sheet with a per-episode thumbnail grid.'**
  String get batchDownloadClassicBlurb;

  /// No description provided for @batchDownloadMinimal.
  ///
  /// In en, this message translates to:
  /// **'Minimal'**
  String get batchDownloadMinimal;

  /// No description provided for @batchDownloadMinimalBlurb.
  ///
  /// In en, this message translates to:
  /// **'A number wheel — pick how many episodes to grab.'**
  String get batchDownloadMinimalBlurb;

  /// No description provided for @notifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notifications;

  /// No description provided for @notificationsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'New-episode alerts for subscribed shows'**
  String get notificationsSubtitle;

  /// No description provided for @dns.
  ///
  /// In en, this message translates to:
  /// **'DNS'**
  String get dns;

  /// No description provided for @dnsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Bypass ISP blocks on CS sources'**
  String get dnsSubtitle;

  /// No description provided for @dnsBlurb.
  ///
  /// In en, this message translates to:
  /// **'Encrypted DNS for CloudStream sources — helps bypass ISP blocking. Off = your normal connection.'**
  String get dnsBlurb;

  /// No description provided for @dnsOffTvSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Off · bypass ISP blocks on CS sources'**
  String get dnsOffTvSubtitle;

  /// No description provided for @privacy.
  ///
  /// In en, this message translates to:
  /// **'Privacy'**
  String get privacy;

  /// No description provided for @privacySubtitle.
  ///
  /// In en, this message translates to:
  /// **'NSFW sources'**
  String get privacySubtitle;

  /// No description provided for @shareLogs.
  ///
  /// In en, this message translates to:
  /// **'Share logs'**
  String get shareLogs;

  /// No description provided for @shareLogsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Send a diagnostic log to help fix an issue'**
  String get shareLogsSubtitle;

  /// No description provided for @sendingReport.
  ///
  /// In en, this message translates to:
  /// **'Sending report…'**
  String get sendingReport;

  /// No description provided for @reportSent.
  ///
  /// In en, this message translates to:
  /// **'Report sent'**
  String get reportSent;

  /// No description provided for @reportSentBody.
  ///
  /// In en, this message translates to:
  /// **'Thanks. If you tell us what happened, quote this code: {ref}'**
  String reportSentBody(String ref);

  /// No description provided for @about.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get about;

  /// No description provided for @versionLabel.
  ///
  /// In en, this message translates to:
  /// **'v{version}'**
  String versionLabel(String version);

  /// No description provided for @contributors.
  ///
  /// In en, this message translates to:
  /// **'Contributors'**
  String get contributors;

  /// No description provided for @website.
  ///
  /// In en, this message translates to:
  /// **'Website'**
  String get website;

  /// No description provided for @communityChat.
  ///
  /// In en, this message translates to:
  /// **'Community chat'**
  String get communityChat;

  /// No description provided for @joinTheServer.
  ///
  /// In en, this message translates to:
  /// **'Join the server'**
  String get joinTheServer;

  /// No description provided for @viewTheSourceCode.
  ///
  /// In en, this message translates to:
  /// **'View the source code'**
  String get viewTheSourceCode;

  /// No description provided for @howItWorks.
  ///
  /// In en, this message translates to:
  /// **'How it works'**
  String get howItWorks;

  /// No description provided for @howItWorksSubtitle.
  ///
  /// In en, this message translates to:
  /// **'New here? A quick guide'**
  String get howItWorksSubtitle;

  /// No description provided for @checkForUpdates.
  ///
  /// In en, this message translates to:
  /// **'Check for updates'**
  String get checkForUpdates;

  /// No description provided for @checkForUpdatesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Get the latest version from GitHub'**
  String get checkForUpdatesSubtitle;

  /// No description provided for @checkingForUpdates.
  ///
  /// In en, this message translates to:
  /// **'Checking for updates…'**
  String get checkingForUpdates;

  /// No description provided for @betaUpdates.
  ///
  /// In en, this message translates to:
  /// **'Beta updates'**
  String get betaUpdates;

  /// No description provided for @betaUpdatesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Get pre-release builds early — may be unstable'**
  String get betaUpdatesSubtitle;

  /// No description provided for @supportTheApp.
  ///
  /// In en, this message translates to:
  /// **'Support the app'**
  String get supportTheApp;

  /// No description provided for @buyMeACoffee.
  ///
  /// In en, this message translates to:
  /// **'Buy me a coffee'**
  String get buyMeACoffee;

  /// No description provided for @leadDeveloper.
  ///
  /// In en, this message translates to:
  /// **'Lead Developer'**
  String get leadDeveloper;

  /// No description provided for @addCloudStreamRepository.
  ///
  /// In en, this message translates to:
  /// **'Add CloudStream repository'**
  String get addCloudStreamRepository;

  /// No description provided for @installCloudStreamSources.
  ///
  /// In en, this message translates to:
  /// **'Install CloudStream sources'**
  String get installCloudStreamSources;

  /// No description provided for @connectionsTvSubtitle.
  ///
  /// In en, this message translates to:
  /// **'AniList, MyAnimeList, Simkl'**
  String get connectionsTvSubtitle;

  /// No description provided for @profile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profile;

  /// No description provided for @profileLock.
  ///
  /// In en, this message translates to:
  /// **'Profile lock'**
  String get profileLock;

  /// No description provided for @profileLockSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Ask for a PIN before opening this profile'**
  String get profileLockSubtitle;

  /// No description provided for @unlockProfile.
  ///
  /// In en, this message translates to:
  /// **'Unlock profile'**
  String get unlockProfile;

  /// No description provided for @enterProfilePin.
  ///
  /// In en, this message translates to:
  /// **'Enter the PIN for {name}'**
  String enterProfilePin(Object name);

  /// No description provided for @wrongPin.
  ///
  /// In en, this message translates to:
  /// **'Wrong PIN, try again'**
  String get wrongPin;

  /// No description provided for @setProfilePin.
  ///
  /// In en, this message translates to:
  /// **'Set profile PIN'**
  String get setProfilePin;

  /// No description provided for @confirmProfilePin.
  ///
  /// In en, this message translates to:
  /// **'Confirm PIN'**
  String get confirmProfilePin;

  /// No description provided for @pinMismatch.
  ///
  /// In en, this message translates to:
  /// **'PINs do not match'**
  String get pinMismatch;

  /// No description provided for @pinTooShort.
  ///
  /// In en, this message translates to:
  /// **'Use at least 4 characters'**
  String get pinTooShort;

  /// No description provided for @changeProfilePin.
  ///
  /// In en, this message translates to:
  /// **'Change PIN'**
  String get changeProfilePin;

  /// No description provided for @removeProfileLock.
  ///
  /// In en, this message translates to:
  /// **'Remove lock'**
  String get removeProfileLock;

  /// No description provided for @useFingerprint.
  ///
  /// In en, this message translates to:
  /// **'Use fingerprint'**
  String get useFingerprint;

  /// No description provided for @changeProfile.
  ///
  /// In en, this message translates to:
  /// **'Change profile?'**
  String get changeProfile;

  /// No description provided for @chooseWhoIsWatching.
  ///
  /// In en, this message translates to:
  /// **'Choose who is watching.'**
  String get chooseWhoIsWatching;

  /// No description provided for @home.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get home;

  /// No description provided for @myList.
  ///
  /// In en, this message translates to:
  /// **'My List'**
  String get myList;

  /// No description provided for @forYou.
  ///
  /// In en, this message translates to:
  /// **'FOR YOU'**
  String get forYou;

  /// No description provided for @browseTab.
  ///
  /// In en, this message translates to:
  /// **'BROWSE'**
  String get browseTab;

  /// No description provided for @explore.
  ///
  /// In en, this message translates to:
  /// **'Explore'**
  String get explore;

  /// No description provided for @menu.
  ///
  /// In en, this message translates to:
  /// **'Menu'**
  String get menu;

  /// No description provided for @schedule.
  ///
  /// In en, this message translates to:
  /// **'Schedule'**
  String get schedule;

  /// No description provided for @scheduleExportIcs.
  ///
  /// In en, this message translates to:
  /// **'Export calendar (.ics)'**
  String get scheduleExportIcs;

  /// No description provided for @scheduleExportIcsBlocked.
  ///
  /// In en, this message translates to:
  /// **'Calendar export is unavailable for Kids profiles, in incognito mode, or before your profile has loaded.'**
  String get scheduleExportIcsBlocked;

  /// No description provided for @scheduleExportIcsEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing upcoming to export yet.'**
  String get scheduleExportIcsEmpty;

  /// No description provided for @scheduleExportIcsFailed.
  ///
  /// In en, this message translates to:
  /// **'Calendar export failed.'**
  String get scheduleExportIcsFailed;

  /// No description provided for @scheduleExportBlocked.
  ///
  /// In en, this message translates to:
  /// **'Calendar export is unavailable right now to protect this profile\'s privacy.'**
  String get scheduleExportBlocked;

  /// No description provided for @scheduleExportEmpty.
  ///
  /// In en, this message translates to:
  /// **'No followed episodes to export yet.'**
  String get scheduleExportEmpty;

  /// No description provided for @pressBackAgainToExit.
  ///
  /// In en, this message translates to:
  /// **'Press BACK again to exit'**
  String get pressBackAgainToExit;

  /// No description provided for @pressBackAgainToExitTv.
  ///
  /// In en, this message translates to:
  /// **'Press back again to exit'**
  String get pressBackAgainToExitTv;

  /// No description provided for @selectSource.
  ///
  /// In en, this message translates to:
  /// **'Select Source'**
  String get selectSource;

  /// No description provided for @accentWallpaper.
  ///
  /// In en, this message translates to:
  /// **'Wallpaper'**
  String get accentWallpaper;

  /// No description provided for @accentCoral.
  ///
  /// In en, this message translates to:
  /// **'Coral'**
  String get accentCoral;

  /// No description provided for @accentBlue.
  ///
  /// In en, this message translates to:
  /// **'Blue'**
  String get accentBlue;

  /// No description provided for @accentViolet.
  ///
  /// In en, this message translates to:
  /// **'Violet'**
  String get accentViolet;

  /// No description provided for @accentEmerald.
  ///
  /// In en, this message translates to:
  /// **'Emerald'**
  String get accentEmerald;

  /// No description provided for @accentAmber.
  ///
  /// In en, this message translates to:
  /// **'Amber'**
  String get accentAmber;

  /// No description provided for @accentRose.
  ///
  /// In en, this message translates to:
  /// **'Rose'**
  String get accentRose;

  /// No description provided for @accentCyan.
  ///
  /// In en, this message translates to:
  /// **'Cyan'**
  String get accentCyan;

  /// No description provided for @accentCrimson.
  ///
  /// In en, this message translates to:
  /// **'Crimson'**
  String get accentCrimson;

  /// No description provided for @shaderOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get shaderOff;

  /// No description provided for @shaderOffDesc.
  ///
  /// In en, this message translates to:
  /// **'No enhancement'**
  String get shaderOffDesc;

  /// No description provided for @shaderSharpen.
  ///
  /// In en, this message translates to:
  /// **'Sharpen'**
  String get shaderSharpen;

  /// No description provided for @shaderSharpenDesc.
  ///
  /// In en, this message translates to:
  /// **'Restore detail — best for clean sources'**
  String get shaderSharpenDesc;

  /// No description provided for @shaderDeblur.
  ///
  /// In en, this message translates to:
  /// **'De-blur'**
  String get shaderDeblur;

  /// No description provided for @shaderDeblurDesc.
  ///
  /// In en, this message translates to:
  /// **'Softer restore — for blurry / soft sources'**
  String get shaderDeblurDesc;

  /// No description provided for @shaderDenoise.
  ///
  /// In en, this message translates to:
  /// **'Denoise'**
  String get shaderDenoise;

  /// No description provided for @shaderDenoiseDesc.
  ///
  /// In en, this message translates to:
  /// **'Clean up grain — for compressed sources'**
  String get shaderDenoiseDesc;

  /// No description provided for @shaderTierHigh.
  ///
  /// In en, this message translates to:
  /// **'High-end GPU'**
  String get shaderTierHigh;

  /// No description provided for @shaderTierHighDesc.
  ///
  /// In en, this message translates to:
  /// **'Heavier VL upscalers + HQ scaling — needs a strong GPU'**
  String get shaderTierHighDesc;

  /// No description provided for @shaderTierMid.
  ///
  /// In en, this message translates to:
  /// **'Mid-range GPU'**
  String get shaderTierMid;

  /// No description provided for @shaderTierMidDesc.
  ///
  /// In en, this message translates to:
  /// **'Light upscalers + deband — smooth on most phones'**
  String get shaderTierMidDesc;

  /// No description provided for @playerInfoResolution.
  ///
  /// In en, this message translates to:
  /// **'Resolution'**
  String get playerInfoResolution;

  /// No description provided for @playerInfoSource.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get playerInfoSource;

  /// No description provided for @playerInfoQuality.
  ///
  /// In en, this message translates to:
  /// **'Quality'**
  String get playerInfoQuality;

  /// No description provided for @playerInfoVideoCodec.
  ///
  /// In en, this message translates to:
  /// **'Video codec'**
  String get playerInfoVideoCodec;

  /// No description provided for @playerInfoAudioCodec.
  ///
  /// In en, this message translates to:
  /// **'Audio codec'**
  String get playerInfoAudioCodec;

  /// No description provided for @playerInfoFrameRate.
  ///
  /// In en, this message translates to:
  /// **'Frame rate'**
  String get playerInfoFrameRate;

  /// No description provided for @playerInfoVideoBitrate.
  ///
  /// In en, this message translates to:
  /// **'Video bitrate'**
  String get playerInfoVideoBitrate;

  /// No description provided for @playerInfoBuffer.
  ///
  /// In en, this message translates to:
  /// **'Buffer'**
  String get playerInfoBuffer;

  /// No description provided for @playerInfoDroppedFrames.
  ///
  /// In en, this message translates to:
  /// **'Dropped frames'**
  String get playerInfoDroppedFrames;

  /// No description provided for @playerInfoDecoder.
  ///
  /// In en, this message translates to:
  /// **'Decoder'**
  String get playerInfoDecoder;

  /// No description provided for @playerInfoSpeed.
  ///
  /// In en, this message translates to:
  /// **'Speed'**
  String get playerInfoSpeed;

  /// No description provided for @playerInfoAudioTrack.
  ///
  /// In en, this message translates to:
  /// **'Audio track'**
  String get playerInfoAudioTrack;

  /// No description provided for @playerInfoSubtitleTrack.
  ///
  /// In en, this message translates to:
  /// **'Subtitle track'**
  String get playerInfoSubtitleTrack;

  /// No description provided for @playerInfoAudioBoost.
  ///
  /// In en, this message translates to:
  /// **'Audio boost'**
  String get playerInfoAudioBoost;

  /// No description provided for @statusPlanToWatch.
  ///
  /// In en, this message translates to:
  /// **'Plan to Watch'**
  String get statusPlanToWatch;

  /// No description provided for @statusWatching.
  ///
  /// In en, this message translates to:
  /// **'Watching'**
  String get statusWatching;

  /// No description provided for @statusCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get statusCompleted;

  /// No description provided for @statusPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get statusPaused;

  /// No description provided for @statusDropped.
  ///
  /// In en, this message translates to:
  /// **'Dropped'**
  String get statusDropped;

  /// No description provided for @statusPlanning.
  ///
  /// In en, this message translates to:
  /// **'Planning'**
  String get statusPlanning;

  /// No description provided for @statusReading.
  ///
  /// In en, this message translates to:
  /// **'Reading'**
  String get statusReading;

  /// No description provided for @statusPlanToRead.
  ///
  /// In en, this message translates to:
  /// **'Plan to Read'**
  String get statusPlanToRead;

  /// No description provided for @providerHavingAMoment.
  ///
  /// In en, this message translates to:
  /// **'{name} is having a moment'**
  String providerHavingAMoment(String name);

  /// No description provided for @providerHavingAMomentBody.
  ///
  /// In en, this message translates to:
  /// **'It\'s not answering right now. Give it a minute — or switch metadata provider in Settings.'**
  String get providerHavingAMomentBody;

  /// No description provided for @sourceNotAnswering.
  ///
  /// In en, this message translates to:
  /// **'{name} isn\'t answering'**
  String sourceNotAnswering(String name);

  /// No description provided for @sourceNotAnsweringBody.
  ///
  /// In en, this message translates to:
  /// **'It may be down or blocking requests. Try again, or switch to another source from the top.'**
  String get sourceNotAnsweringBody;

  /// No description provided for @providerNeedsBreather.
  ///
  /// In en, this message translates to:
  /// **'{name} needs a breather'**
  String providerNeedsBreather(String name);

  /// No description provided for @providerNeedsBreatherBody.
  ///
  /// In en, this message translates to:
  /// **'We asked a bit too often. Try again in {seconds}s.'**
  String providerNeedsBreatherBody(int seconds);

  /// No description provided for @showingWhatWeHave.
  ///
  /// In en, this message translates to:
  /// **'Might be down, or your network is blocking it. Here\'s what we already had.'**
  String get showingWhatWeHave;

  /// No description provided for @titleLanguage.
  ///
  /// In en, this message translates to:
  /// **'Title language'**
  String get titleLanguage;

  /// No description provided for @titleLanguageSubtitle.
  ///
  /// In en, this message translates to:
  /// **'How AniList titles are shown'**
  String get titleLanguageSubtitle;

  /// No description provided for @titleLanguageNative.
  ///
  /// In en, this message translates to:
  /// **'Native'**
  String get titleLanguageNative;

  /// No description provided for @homeRowsLayout.
  ///
  /// In en, this message translates to:
  /// **'Editing'**
  String get homeRowsLayout;

  /// No description provided for @homeRows.
  ///
  /// In en, this message translates to:
  /// **'Customise Home'**
  String get homeRows;

  /// No description provided for @homeRowsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Choose what shows on Home'**
  String get homeRowsSubtitle;

  /// No description provided for @homeRowsFromYourLists.
  ///
  /// In en, this message translates to:
  /// **'From your lists'**
  String get homeRowsFromYourLists;

  /// No description provided for @homeRowsDiscover.
  ///
  /// In en, this message translates to:
  /// **'Discover'**
  String get homeRowsDiscover;

  /// No description provided for @homeRowsHelp.
  ///
  /// In en, this message translates to:
  /// **'Drag to reorder. Turn a row off to hide it.'**
  String get homeRowsHelp;

  /// No description provided for @homeRowTrackerContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue on {tracker}'**
  String homeRowTrackerContinue(String tracker);

  /// No description provided for @trackerCaughtUp.
  ///
  /// In en, this message translates to:
  /// **'Caught up'**
  String get trackerCaughtUp;

  /// No description provided for @homeRowNewEpisodes.
  ///
  /// In en, this message translates to:
  /// **'New Episodes'**
  String get homeRowNewEpisodes;

  /// No description provided for @modeStreaming.
  ///
  /// In en, this message translates to:
  /// **'Streaming'**
  String get modeStreaming;

  /// No description provided for @modeManga.
  ///
  /// In en, this message translates to:
  /// **'Manga'**
  String get modeManga;

  /// No description provided for @modeNovel.
  ///
  /// In en, this message translates to:
  /// **'Novel'**
  String get modeNovel;

  /// No description provided for @relativeToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get relativeToday;

  /// No description provided for @relativeYesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get relativeYesterday;

  /// No description provided for @relativeDaysAgo.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {{count} day ago} other {{count} days ago}}'**
  String relativeDaysAgo(int count);

  /// No description provided for @relativeWeeksAgo.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {{count} week ago} other {{count} weeks ago}}'**
  String relativeWeeksAgo(int count);

  /// No description provided for @relativeMonthsAgo.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {{count} month ago} other {{count} months ago}}'**
  String relativeMonthsAgo(int count);

  /// No description provided for @relativeYearsAgo.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {{count} year ago} other {{count} years ago}}'**
  String relativeYearsAgo(int count);

  /// No description provided for @bootErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Hutatsu didn\'t finish starting'**
  String get bootErrorTitle;

  /// No description provided for @bootErrorBody.
  ///
  /// In en, this message translates to:
  /// **'Something saved on this device is stopping it from opening. Nothing is lost — your account and anything synced to the cloud are safe.'**
  String get bootErrorBody;

  /// No description provided for @resetAppData.
  ///
  /// In en, this message translates to:
  /// **'Reset app data'**
  String get resetAppData;

  /// No description provided for @resetAppDataTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset app data?'**
  String get resetAppDataTitle;

  /// No description provided for @resetAppDataBody.
  ///
  /// In en, this message translates to:
  /// **'This clears what Hutatsu has saved on this device so it can start fresh.\n\nYour account and anything synced to the cloud are not touched — sign in again and your library comes back.'**
  String get resetAppDataBody;

  /// No description provided for @resetAppDataDone.
  ///
  /// In en, this message translates to:
  /// **'Close Hutatsu completely and open it again.'**
  String get resetAppDataDone;

  /// No description provided for @detailsCopied.
  ///
  /// In en, this message translates to:
  /// **'Details copied — send them to us'**
  String get detailsCopied;

  /// No description provided for @copyDetails.
  ///
  /// In en, this message translates to:
  /// **'Copy details'**
  String get copyDetails;

  /// No description provided for @goodToHaveYouHere.
  ///
  /// In en, this message translates to:
  /// **'Good to have you here.'**
  String get goodToHaveYouHere;

  /// No description provided for @onboardingIntro.
  ///
  /// In en, this message translates to:
  /// **'Anime, manga and novels — all in one app, set up your way.'**
  String get onboardingIntro;

  /// No description provided for @youChooseWhatsInside.
  ///
  /// In en, this message translates to:
  /// **'You choose what\'s inside'**
  String get youChooseWhatsInside;

  /// No description provided for @addTheSourcesYouWant.
  ///
  /// In en, this message translates to:
  /// **'Add the sources you want — here\'s how.'**
  String get addTheSourcesYouWant;

  /// No description provided for @openProviders.
  ///
  /// In en, this message translates to:
  /// **'Open Providers'**
  String get openProviders;

  /// No description provided for @pickStreamingMangaOrNovels.
  ///
  /// In en, this message translates to:
  /// **'Pick streaming, manga or novels'**
  String get pickStreamingMangaOrNovels;

  /// No description provided for @pasteInARepositoryLink.
  ///
  /// In en, this message translates to:
  /// **'Paste in a repository link'**
  String get pasteInARepositoryLink;

  /// No description provided for @browseAndGrab.
  ///
  /// In en, this message translates to:
  /// **'Browse it and grab what looks good'**
  String get browseAndGrab;

  /// No description provided for @readyWhenYouAre.
  ///
  /// In en, this message translates to:
  /// **'Ready when you are.'**
  String get readyWhenYouAre;

  /// No description provided for @addSourcesNow.
  ///
  /// In en, this message translates to:
  /// **'Add sources now'**
  String get addSourcesNow;

  /// No description provided for @illDoItLater.
  ///
  /// In en, this message translates to:
  /// **'I\'ll do it later'**
  String get illDoItLater;

  /// No description provided for @howToUseTheApp.
  ///
  /// In en, this message translates to:
  /// **'How to use the app'**
  String get howToUseTheApp;

  /// No description provided for @aFewTapsToAnything.
  ///
  /// In en, this message translates to:
  /// **'A few taps to anything.'**
  String get aFewTapsToAnything;

  /// No description provided for @findSomething.
  ///
  /// In en, this message translates to:
  /// **'Find something'**
  String get findSomething;

  /// No description provided for @watchIt.
  ///
  /// In en, this message translates to:
  /// **'Watch it'**
  String get watchIt;

  /// No description provided for @ifItWontLoad.
  ///
  /// In en, this message translates to:
  /// **'If it won\'t load'**
  String get ifItWontLoad;

  /// No description provided for @saveForOffline.
  ///
  /// In en, this message translates to:
  /// **'Save for offline'**
  String get saveForOffline;

  /// No description provided for @commonQuestions.
  ///
  /// In en, this message translates to:
  /// **'Common questions'**
  String get commonQuestions;

  /// No description provided for @noCommunityContributorsYet.
  ///
  /// In en, this message translates to:
  /// **'No community contributors yet.'**
  String get noCommunityContributorsYet;

  /// No description provided for @paged.
  ///
  /// In en, this message translates to:
  /// **'Paged'**
  String get paged;

  /// No description provided for @vertical.
  ///
  /// In en, this message translates to:
  /// **'Vertical'**
  String get vertical;

  /// No description provided for @tapZonesReset.
  ///
  /// In en, this message translates to:
  /// **'Tap zones reset'**
  String get tapZonesReset;

  /// No description provided for @noUPIAppFoundUPIIDCopiedPasteItInYourUPIApp.
  ///
  /// In en, this message translates to:
  /// **'No UPI app found — UPI ID copied, paste it in your UPI app'**
  String get noUPIAppFoundUPIIDCopiedPasteItInYourUPIApp;

  /// No description provided for @donateWithPayPal.
  ///
  /// In en, this message translates to:
  /// **'Donate with PayPal'**
  String get donateWithPayPal;

  /// No description provided for @payViaUPI.
  ///
  /// In en, this message translates to:
  /// **'Pay via UPI'**
  String get payViaUPI;

  /// No description provided for @copyUPIID.
  ///
  /// In en, this message translates to:
  /// **'Copy UPI ID'**
  String get copyUPIID;

  /// No description provided for @readingMode.
  ///
  /// In en, this message translates to:
  /// **'Reading mode'**
  String get readingMode;

  /// No description provided for @fit.
  ///
  /// In en, this message translates to:
  /// **'Fit'**
  String get fit;

  /// No description provided for @paperPageTurn.
  ///
  /// In en, this message translates to:
  /// **'Paper turn (single-page only)'**
  String get paperPageTurn;

  /// No description provided for @background.
  ///
  /// In en, this message translates to:
  /// **'Background'**
  String get background;

  /// No description provided for @colourFilter.
  ///
  /// In en, this message translates to:
  /// **'Colour filter'**
  String get colourFilter;

  /// No description provided for @orientationLock.
  ///
  /// In en, this message translates to:
  /// **'Orientation lock'**
  String get orientationLock;

  /// No description provided for @openEpisodesIn.
  ///
  /// In en, this message translates to:
  /// **'Open episodes in'**
  String get openEpisodesIn;

  /// No description provided for @openingLayoutWatchPage.
  ///
  /// In en, this message translates to:
  /// **'Watch page'**
  String get openingLayoutWatchPage;

  /// No description provided for @openingLayoutFullscreen.
  ///
  /// In en, this message translates to:
  /// **'Fullscreen'**
  String get openingLayoutFullscreen;

  /// No description provided for @watchServer.
  ///
  /// In en, this message translates to:
  /// **'Server'**
  String get watchServer;

  /// No description provided for @watchUpNext.
  ///
  /// In en, this message translates to:
  /// **'Up next'**
  String get watchUpNext;

  /// No description provided for @watchAllEpisodes.
  ///
  /// In en, this message translates to:
  /// **'All episodes ({count})'**
  String watchAllEpisodes(int count);

  /// No description provided for @watchComments.
  ///
  /// In en, this message translates to:
  /// **'Comments'**
  String get watchComments;

  /// No description provided for @watchEpisodes.
  ///
  /// In en, this message translates to:
  /// **'Episodes'**
  String get watchEpisodes;

  /// No description provided for @watchComingSoon.
  ///
  /// In en, this message translates to:
  /// **'Coming soon'**
  String get watchComingSoon;

  /// No description provided for @watchAutoplay.
  ///
  /// In en, this message translates to:
  /// **'Auto-play'**
  String get watchAutoplay;

  /// No description provided for @watchSeeMore.
  ///
  /// In en, this message translates to:
  /// **'See more'**
  String get watchSeeMore;

  /// No description provided for @watchSeeLess.
  ///
  /// In en, this message translates to:
  /// **'See less'**
  String get watchSeeLess;

  /// No description provided for @watchReverseOrder.
  ///
  /// In en, this message translates to:
  /// **'Reverse order'**
  String get watchReverseOrder;

  /// No description provided for @doublePageLandscape.
  ///
  /// In en, this message translates to:
  /// **'Double-page (landscape)'**
  String get doublePageLandscape;

  /// No description provided for @pairFacingPagesInALandscapeSpread.
  ///
  /// In en, this message translates to:
  /// **'Pair facing pages in a landscape spread'**
  String get pairFacingPagesInALandscapeSpread;

  /// No description provided for @cropBorders.
  ///
  /// In en, this message translates to:
  /// **'Crop borders'**
  String get cropBorders;

  /// No description provided for @trimNearUniformEdgeMarginsFromAPage.
  ///
  /// In en, this message translates to:
  /// **'Trim near-uniform edge margins from a page'**
  String get trimNearUniformEdgeMarginsFromAPage;

  /// No description provided for @preloadPages.
  ///
  /// In en, this message translates to:
  /// **'Preload pages'**
  String get preloadPages;

  /// No description provided for @showPageNumber.
  ///
  /// In en, this message translates to:
  /// **'Show page number'**
  String get showPageNumber;

  /// No description provided for @keepScreenOn.
  ///
  /// In en, this message translates to:
  /// **'Keep screen on'**
  String get keepScreenOn;

  /// No description provided for @readerFullscreen.
  ///
  /// In en, this message translates to:
  /// **'Fullscreen'**
  String get readerFullscreen;

  /// No description provided for @tapZones.
  ///
  /// In en, this message translates to:
  /// **'Tap zones'**
  String get tapZones;

  /// No description provided for @whatTappingEachPartOfThePageDoes.
  ///
  /// In en, this message translates to:
  /// **'What tapping each part of the page does'**
  String get whatTappingEachPartOfThePageDoes;

  /// No description provided for @font.
  ///
  /// In en, this message translates to:
  /// **'Font'**
  String get font;

  /// No description provided for @addFont.
  ///
  /// In en, this message translates to:
  /// **'Add font'**
  String get addFont;

  /// No description provided for @couldntAddFont.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t add that font'**
  String get couldntAddFont;

  /// No description provided for @theme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get theme;

  /// No description provided for @fontSize.
  ///
  /// In en, this message translates to:
  /// **'Font size'**
  String get fontSize;

  /// No description provided for @lineHeight.
  ///
  /// In en, this message translates to:
  /// **'Line height'**
  String get lineHeight;

  /// No description provided for @margin.
  ///
  /// In en, this message translates to:
  /// **'Margin'**
  String get margin;

  /// No description provided for @justifyText.
  ///
  /// In en, this message translates to:
  /// **'Justify text'**
  String get justifyText;

  /// No description provided for @textDirection.
  ///
  /// In en, this message translates to:
  /// **'Text direction'**
  String get textDirection;

  /// No description provided for @paragraphSpacing.
  ///
  /// In en, this message translates to:
  /// **'Paragraph spacing'**
  String get paragraphSpacing;

  /// No description provided for @paginated.
  ///
  /// In en, this message translates to:
  /// **'Paginated'**
  String get paginated;

  /// No description provided for @bookStylePagesInsteadOfAContinuousScroll.
  ///
  /// In en, this message translates to:
  /// **'Book-style pages instead of a continuous scroll'**
  String get bookStylePagesInsteadOfAContinuousScroll;

  /// No description provided for @enableNSFWSources.
  ///
  /// In en, this message translates to:
  /// **'Enable NSFW sources?'**
  String get enableNSFWSources;

  /// No description provided for @showNSFWAniyomiSources.
  ///
  /// In en, this message translates to:
  /// **'Show NSFW Aniyomi sources?'**
  String get showNSFWAniyomiSources;

  /// No description provided for @incognitoMode.
  ///
  /// In en, this message translates to:
  /// **'Incognito mode'**
  String get incognitoMode;

  /// No description provided for @pauseHistoryTrackingDiscordPresence.
  ///
  /// In en, this message translates to:
  /// **'Pause history, tracking & Discord presence'**
  String get pauseHistoryTrackingDiscordPresence;

  /// No description provided for @enableNSFWSources2.
  ///
  /// In en, this message translates to:
  /// **'Enable NSFW sources'**
  String get enableNSFWSources2;

  /// No description provided for @showSourcesMarked18.
  ///
  /// In en, this message translates to:
  /// **'Show sources marked 18+'**
  String get showSourcesMarked18;

  /// No description provided for @showNSFWSources.
  ///
  /// In en, this message translates to:
  /// **'Show NSFW sources'**
  String get showNSFWSources;

  /// No description provided for @adultAniyomiExtensions.
  ///
  /// In en, this message translates to:
  /// **'Adult Aniyomi extensions'**
  String get adultAniyomiExtensions;

  /// No description provided for @opensubtitlesAPIKey.
  ///
  /// In en, this message translates to:
  /// **'OpenSubtitles API key'**
  String get opensubtitlesAPIKey;

  /// No description provided for @pasteYourKey.
  ///
  /// In en, this message translates to:
  /// **'Paste your key'**
  String get pasteYourKey;

  /// No description provided for @createAFreeKeyAtOpensubtitlesComConsumers.
  ///
  /// In en, this message translates to:
  /// **'Create a free key at opensubtitles.com → Consumers.'**
  String get createAFreeKeyAtOpensubtitlesComConsumers;

  /// No description provided for @shaderDownloadFailedCheckNetwork.
  ///
  /// In en, this message translates to:
  /// **'Shader download failed — check network'**
  String get shaderDownloadFailedCheckNetwork;

  /// No description provided for @anime4kEnhancement.
  ///
  /// In en, this message translates to:
  /// **'Anime4K Enhancement'**
  String get anime4kEnhancement;

  /// No description provided for @mpvQualityPreset.
  ///
  /// In en, this message translates to:
  /// **'mpv quality preset'**
  String get mpvQualityPreset;

  /// No description provided for @mpvQualityPresetDefault.
  ///
  /// In en, this message translates to:
  /// **'Default (manual settings)'**
  String get mpvQualityPresetDefault;

  /// No description provided for @mpvQualityPresetHemat.
  ///
  /// In en, this message translates to:
  /// **'Saver - no enhancement, small buffer'**
  String get mpvQualityPresetHemat;

  /// No description provided for @mpvQualityPresetAnime.
  ///
  /// In en, this message translates to:
  /// **'Anime - balanced enhancement'**
  String get mpvQualityPresetAnime;

  /// No description provided for @mpvQualityPresetMaks.
  ///
  /// In en, this message translates to:
  /// **'Max - strongest enhancement, large buffer'**
  String get mpvQualityPresetMaks;

  /// No description provided for @mpvQualityPresetBlocked.
  ///
  /// In en, this message translates to:
  /// **'Preset cannot be changed right now (Kids profile, incognito, or profile not ready)'**
  String get mpvQualityPresetBlocked;

  /// No description provided for @mpvQualityPresetNeedsShaders.
  ///
  /// In en, this message translates to:
  /// **'Download the Anime4K shaders first (tap Anime4K Enhancement above)'**
  String get mpvQualityPresetNeedsShaders;

  /// No description provided for @mpvQualityPresetRollback.
  ///
  /// In en, this message translates to:
  /// **'Roll back to previous preset'**
  String get mpvQualityPresetRollback;

  /// No description provided for @mpvQualityPresetFailed.
  ///
  /// In en, this message translates to:
  /// **'Preset failed and was rolled back'**
  String get mpvQualityPresetFailed;

  /// No description provided for @anime4kGPUTier.
  ///
  /// In en, this message translates to:
  /// **'Anime4K GPU tier'**
  String get anime4kGPUTier;

  /// No description provided for @cacheCleared.
  ///
  /// In en, this message translates to:
  /// **'Cache cleared'**
  String get cacheCleared;

  /// No description provided for @videoBufferSize.
  ///
  /// In en, this message translates to:
  /// **'Video buffer size'**
  String get videoBufferSize;

  /// No description provided for @videoBufferLength.
  ///
  /// In en, this message translates to:
  /// **'Video buffer length'**
  String get videoBufferLength;

  /// No description provided for @playerInfoOverlay.
  ///
  /// In en, this message translates to:
  /// **'Player info overlay'**
  String get playerInfoOverlay;

  /// No description provided for @defaultQuality.
  ///
  /// In en, this message translates to:
  /// **'Default quality'**
  String get defaultQuality;

  /// No description provided for @videoDecoder.
  ///
  /// In en, this message translates to:
  /// **'Video decoder'**
  String get videoDecoder;

  /// No description provided for @videoRenderer.
  ///
  /// In en, this message translates to:
  /// **'Video renderer'**
  String get videoRenderer;

  /// No description provided for @defaultAudio.
  ///
  /// In en, this message translates to:
  /// **'Default audio'**
  String get defaultAudio;

  /// No description provided for @defaultSpeed.
  ///
  /// In en, this message translates to:
  /// **'Default speed'**
  String get defaultSpeed;

  /// No description provided for @doubleTapSkip.
  ///
  /// In en, this message translates to:
  /// **'Double-tap skip'**
  String get doubleTapSkip;

  /// No description provided for @closeConfirmation.
  ///
  /// In en, this message translates to:
  /// **'Close confirmation'**
  String get closeConfirmation;

  /// No description provided for @megaskipDuration.
  ///
  /// In en, this message translates to:
  /// **'MegaSkip duration'**
  String get megaskipDuration;

  /// No description provided for @defaultPlayer.
  ///
  /// In en, this message translates to:
  /// **'Default player'**
  String get defaultPlayer;

  /// No description provided for @defaultAudioAnimeSubDub.
  ///
  /// In en, this message translates to:
  /// **'Default audio (anime sub/dub)'**
  String get defaultAudioAnimeSubDub;

  /// No description provided for @builtIn.
  ///
  /// In en, this message translates to:
  /// **'Built-in'**
  String get builtIn;

  /// No description provided for @playerControls.
  ///
  /// In en, this message translates to:
  /// **'Player controls'**
  String get playerControls;

  /// No description provided for @reorderOrHideTheButtonsOnThePlayerBar.
  ///
  /// In en, this message translates to:
  /// **'Reorder or hide the buttons on the player bar'**
  String get reorderOrHideTheButtonsOnThePlayerBar;

  /// No description provided for @resumePlayback.
  ///
  /// In en, this message translates to:
  /// **'Resume playback'**
  String get resumePlayback;

  /// No description provided for @continueFromWhereYouLeftOff.
  ///
  /// In en, this message translates to:
  /// **'Continue from where you left off'**
  String get continueFromWhereYouLeftOff;

  /// No description provided for @askBeforeJumping.
  ///
  /// In en, this message translates to:
  /// **'Ask before jumping'**
  String get askBeforeJumping;

  /// No description provided for @autoAddToMyList.
  ///
  /// In en, this message translates to:
  /// **'Auto-add to My List'**
  String get autoAddToMyList;

  /// No description provided for @addATitleToMyListWhenYouStartWatchingIt.
  ///
  /// In en, this message translates to:
  /// **'Add a title to My List when you start watching it'**
  String get addATitleToMyListWhenYouStartWatchingIt;

  /// No description provided for @autoTrack.
  ///
  /// In en, this message translates to:
  /// **'Auto-track'**
  String get autoTrack;

  /// No description provided for @confirm.
  ///
  /// In en, this message translates to:
  /// **'confirm'**
  String get confirm;

  /// No description provided for @autoplayNextEpisode.
  ///
  /// In en, this message translates to:
  /// **'Autoplay next episode'**
  String get autoplayNextEpisode;

  /// No description provided for @autoSkipFillerEpisodes.
  ///
  /// In en, this message translates to:
  /// **'Auto-skip filler episodes'**
  String get autoSkipFillerEpisodes;

  /// No description provided for @autoplayTrailer.
  ///
  /// In en, this message translates to:
  /// **'Autoplay trailer'**
  String get autoplayTrailer;

  /// No description provided for @playATitleSTrailerOnItsDetailPage.
  ///
  /// In en, this message translates to:
  /// **'Play a title\'s trailer on its detail page'**
  String get playATitleSTrailerOnItsDetailPage;

  /// No description provided for @playTrailersInHD.
  ///
  /// In en, this message translates to:
  /// **'Play trailers in HD'**
  String get playTrailersInHD;

  /// No description provided for @skipIntroButton.
  ///
  /// In en, this message translates to:
  /// **'Skip intro button'**
  String get skipIntroButton;

  /// No description provided for @showSkipOpeningEndingOnAnimeWhenDetected.
  ///
  /// In en, this message translates to:
  /// **'Show Skip opening/ending on anime (when detected)'**
  String get showSkipOpeningEndingOnAnimeWhenDetected;

  /// No description provided for @autoSkipOpening.
  ///
  /// In en, this message translates to:
  /// **'Auto-skip opening'**
  String get autoSkipOpening;

  /// No description provided for @jumpPastTheOPOnItsOwnNoTap.
  ///
  /// In en, this message translates to:
  /// **'Jump past the OP on its own, no tap'**
  String get jumpPastTheOPOnItsOwnNoTap;

  /// No description provided for @autoSkipRecap.
  ///
  /// In en, this message translates to:
  /// **'Auto-skip recap'**
  String get autoSkipRecap;

  /// No description provided for @jumpPastThePreviouslyOnRecapNoTap.
  ///
  /// In en, this message translates to:
  /// **'Jump past the \"previously on\" recap, no tap'**
  String get jumpPastThePreviouslyOnRecapNoTap;

  /// No description provided for @autoSkipEnding.
  ///
  /// In en, this message translates to:
  /// **'Auto-skip ending'**
  String get autoSkipEnding;

  /// No description provided for @jumpPastTheEDOnItsOwnNoTap.
  ///
  /// In en, this message translates to:
  /// **'Jump past the ED on its own, no tap'**
  String get jumpPastTheEDOnItsOwnNoTap;

  /// No description provided for @megaskipButton.
  ///
  /// In en, this message translates to:
  /// **'MegaSkip button'**
  String get megaskipButton;

  /// No description provided for @aJumpForwardButtonInThePlayerAnyVideo.
  ///
  /// In en, this message translates to:
  /// **'A jump-forward button in the player (any video)'**
  String get aJumpForwardButtonInThePlayerAnyVideo;

  /// No description provided for @seekButton.
  ///
  /// In en, this message translates to:
  /// **'Show video seek buttons'**
  String get seekButton;

  /// No description provided for @seekButtonDescription.
  ///
  /// In en, this message translates to:
  /// **'Show forward and backward seek buttons in the player'**
  String get seekButtonDescription;

  /// No description provided for @seekButtonDuration.
  ///
  /// In en, this message translates to:
  /// **'Seek Duration'**
  String get seekButtonDuration;

  /// No description provided for @selectSeekButtonDurationDescription.
  ///
  /// In en, this message translates to:
  /// **'Select the seek duration for the seek buttons'**
  String get selectSeekButtonDurationDescription;

  /// No description provided for @nativeTVPlayer.
  ///
  /// In en, this message translates to:
  /// **'Native TV player'**
  String get nativeTVPlayer;

  /// No description provided for @tvDecoderMode.
  ///
  /// In en, this message translates to:
  /// **'TV decoder priority'**
  String get tvDecoderMode;

  /// No description provided for @tvDecoderHardwareOnly.
  ///
  /// In en, this message translates to:
  /// **'Hardware only'**
  String get tvDecoderHardwareOnly;

  /// No description provided for @tvDecoderHardwareFirst.
  ///
  /// In en, this message translates to:
  /// **'Hardware first (software fallback)'**
  String get tvDecoderHardwareFirst;

  /// No description provided for @tvDecoderSoftwareFirst.
  ///
  /// In en, this message translates to:
  /// **'Software first (hardware fallback)'**
  String get tvDecoderSoftwareFirst;

  /// No description provided for @softwareAudioDolbyDTS.
  ///
  /// In en, this message translates to:
  /// **'Software audio (Dolby/DTS)'**
  String get softwareAudioDolbyDTS;

  /// No description provided for @seekPreviewOnline.
  ///
  /// In en, this message translates to:
  /// **'Seek preview (online)'**
  String get seekPreviewOnline;

  /// No description provided for @thumbnailsWhileScrubbingStreamsCostsExtraData.
  ///
  /// In en, this message translates to:
  /// **'Thumbnails while scrubbing streams — costs extra data'**
  String get thumbnailsWhileScrubbingStreamsCostsExtraData;

  /// No description provided for @inAppMiniPlayer.
  ///
  /// In en, this message translates to:
  /// **'In-app mini-player'**
  String get inAppMiniPlayer;

  /// No description provided for @inAppMiniPlayerSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Keep watching while browsing Hutatsu. Pinch to resize.'**
  String get inAppMiniPlayerSubtitle;

  /// No description provided for @autoPictureInPicture.
  ///
  /// In en, this message translates to:
  /// **'Auto picture-in-picture'**
  String get autoPictureInPicture;

  /// No description provided for @shrinkToAFloatingWindowWhenYouLeaveTheApp.
  ///
  /// In en, this message translates to:
  /// **'Shrink to a floating window when you leave the app'**
  String get shrinkToAFloatingWindowWhenYouLeaveTheApp;

  /// No description provided for @showQualityLabel.
  ///
  /// In en, this message translates to:
  /// **'Show quality label'**
  String get showQualityLabel;

  /// No description provided for @plainQualityTextEG1080pOnTheTopBarRight.
  ///
  /// In en, this message translates to:
  /// **'Plain quality text (e.g. 1080p) on the top-bar right'**
  String get plainQualityTextEG1080pOnTheTopBarRight;

  /// No description provided for @gestureControls.
  ///
  /// In en, this message translates to:
  /// **'Gesture controls'**
  String get gestureControls;

  /// No description provided for @swipeLeftForBrightnessRightForVolume.
  ///
  /// In en, this message translates to:
  /// **'Swipe left for brightness, right for volume'**
  String get swipeLeftForBrightnessRightForVolume;

  /// No description provided for @swipeToSeek.
  ///
  /// In en, this message translates to:
  /// **'Swipe to seek'**
  String get swipeToSeek;

  /// No description provided for @dragLeftOrRightAcrossTheVideoToScrub.
  ///
  /// In en, this message translates to:
  /// **'Drag left or right across the video to scrub'**
  String get dragLeftOrRightAcrossTheVideoToScrub;

  /// No description provided for @holdFor2Speed.
  ///
  /// In en, this message translates to:
  /// **'Hold for 2× speed'**
  String get holdFor2Speed;

  /// No description provided for @longPressTheVideoToPlayAt2WhileHeld.
  ///
  /// In en, this message translates to:
  /// **'Long-press the video to play at 2× while held'**
  String get longPressTheVideoToPlayAt2WhileHeld;

  /// No description provided for @clearImageVideoCache.
  ///
  /// In en, this message translates to:
  /// **'Clear image & video cache'**
  String get clearImageVideoCache;

  /// No description provided for @styledSubtitlesLibass.
  ///
  /// In en, this message translates to:
  /// **'Styled subtitles (libass)'**
  String get styledSubtitlesLibass;

  /// No description provided for @subtitleStyle.
  ///
  /// In en, this message translates to:
  /// **'Subtitle style'**
  String get subtitleStyle;

  /// No description provided for @requiredForOnlineSubtitleSearch.
  ///
  /// In en, this message translates to:
  /// **'Required for online subtitle search'**
  String get requiredForOnlineSubtitleSearch;

  /// No description provided for @subtitleLanguage.
  ///
  /// In en, this message translates to:
  /// **'Subtitle language'**
  String get subtitleLanguage;

  /// No description provided for @autoDownloadSubtitles.
  ///
  /// In en, this message translates to:
  /// **'Auto-download subtitles'**
  String get autoDownloadSubtitles;

  /// No description provided for @whenTheSourceHasNoSubtitleInYourLanguage.
  ///
  /// In en, this message translates to:
  /// **'When the source has no subtitle in your language'**
  String get whenTheSourceHasNoSubtitleInYourLanguage;

  /// No description provided for @autoTranslateSubtitles.
  ///
  /// In en, this message translates to:
  /// **'Auto-translate subtitles'**
  String get autoTranslateSubtitles;

  /// No description provided for @translateToYourLanguageOnPlayWhenTheSourceHasNone.
  ///
  /// In en, this message translates to:
  /// **'Translate to your language on play (when the source has none)'**
  String get translateToYourLanguageOnPlayWhenTheSourceHasNone;

  /// No description provided for @translateSubtitlesTo.
  ///
  /// In en, this message translates to:
  /// **'Translate subtitles to'**
  String get translateSubtitlesTo;

  /// No description provided for @pickALanguage.
  ///
  /// In en, this message translates to:
  /// **'Pick a language'**
  String get pickALanguage;

  /// No description provided for @customColour.
  ///
  /// In en, this message translates to:
  /// **'Custom colour'**
  String get customColour;

  /// No description provided for @materialYou.
  ///
  /// In en, this message translates to:
  /// **'Material You'**
  String get materialYou;

  /// No description provided for @coloursFromYourWallpaper.
  ///
  /// In en, this message translates to:
  /// **'Colours from your wallpaper'**
  String get coloursFromYourWallpaper;

  /// No description provided for @pureBlackBackground.
  ///
  /// In en, this message translates to:
  /// **'Pure black background'**
  String get pureBlackBackground;

  /// No description provided for @trueBlackForOLED.
  ///
  /// In en, this message translates to:
  /// **'True black for OLED'**
  String get trueBlackForOLED;

  /// No description provided for @posterBadges.
  ///
  /// In en, this message translates to:
  /// **'Poster badges'**
  String get posterBadges;

  /// No description provided for @qualityAndSubDubBadges.
  ///
  /// In en, this message translates to:
  /// **'Score, quality and Sub/Dub badges'**
  String get qualityAndSubDubBadges;

  /// No description provided for @animateLists.
  ///
  /// In en, this message translates to:
  /// **'Animate lists'**
  String get animateLists;

  /// No description provided for @cardsFadeInAsYouScroll.
  ///
  /// In en, this message translates to:
  /// **'Cards fade in as you scroll'**
  String get cardsFadeInAsYouScroll;

  /// No description provided for @animationStyle.
  ///
  /// In en, this message translates to:
  /// **'Animation style'**
  String get animationStyle;

  /// No description provided for @turnOffMaterialYouToPickAColourYourself.
  ///
  /// In en, this message translates to:
  /// **'Turn off Material You to pick a colour yourself'**
  String get turnOffMaterialYouToPickAColourYourself;

  /// No description provided for @removableDrive.
  ///
  /// In en, this message translates to:
  /// **'Removable drive'**
  String get removableDrive;

  /// No description provided for @chooseFolder.
  ///
  /// In en, this message translates to:
  /// **'Choose folder…'**
  String get chooseFolder;

  /// No description provided for @resetToDefault.
  ///
  /// In en, this message translates to:
  /// **'Reset to default'**
  String get resetToDefault;

  /// No description provided for @connected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get connected;

  /// No description provided for @imageCacheCleared.
  ///
  /// In en, this message translates to:
  /// **'Image cache cleared'**
  String get imageCacheCleared;

  /// No description provided for @providerCacheCleared.
  ///
  /// In en, this message translates to:
  /// **'Provider cache cleared'**
  String get providerCacheCleared;

  /// No description provided for @clearImageCache.
  ///
  /// In en, this message translates to:
  /// **'Clear image cache'**
  String get clearImageCache;

  /// No description provided for @clearProviderCache.
  ///
  /// In en, this message translates to:
  /// **'Clear provider cache'**
  String get clearProviderCache;

  /// No description provided for @showTitleE2.
  ///
  /// In en, this message translates to:
  /// **'Show title · E2'**
  String get showTitleE2;

  /// No description provided for @pinned.
  ///
  /// In en, this message translates to:
  /// **'Pinned'**
  String get pinned;

  /// No description provided for @exoplayerSpikeDev.
  ///
  /// In en, this message translates to:
  /// **'ExoPlayer spike (dev)'**
  String get exoplayerSpikeDev;

  /// No description provided for @sp0TestSurfaceViewPlaybackSmoothness.
  ///
  /// In en, this message translates to:
  /// **'SP0 — test SurfaceView playback smoothness'**
  String get sp0TestSurfaceViewPlaybackSmoothness;

  /// No description provided for @pasteDiscordToken.
  ///
  /// In en, this message translates to:
  /// **'Paste Discord token'**
  String get pasteDiscordToken;

  /// No description provided for @yourDiscordUserToken.
  ///
  /// In en, this message translates to:
  /// **'Your Discord user token'**
  String get yourDiscordUserToken;

  /// No description provided for @pasteToken.
  ///
  /// In en, this message translates to:
  /// **'Paste token'**
  String get pasteToken;

  /// No description provided for @useMobileDataForTorrents.
  ///
  /// In en, this message translates to:
  /// **'Use mobile data for torrents'**
  String get useMobileDataForTorrents;

  /// No description provided for @discordConnected.
  ///
  /// In en, this message translates to:
  /// **'Discord connected'**
  String get discordConnected;

  /// No description provided for @disconnectDiscord.
  ///
  /// In en, this message translates to:
  /// **'Disconnect Discord?'**
  String get disconnectDiscord;

  /// No description provided for @notConfigured.
  ///
  /// In en, this message translates to:
  /// **'Not configured'**
  String get notConfigured;

  /// No description provided for @aDiscordApplicationIDMustBeSetInTheBuildFirst.
  ///
  /// In en, this message translates to:
  /// **'A Discord Application ID must be set in the build first.'**
  String get aDiscordApplicationIDMustBeSetInTheBuildFirst;

  /// No description provided for @richPresence.
  ///
  /// In en, this message translates to:
  /// **'Rich Presence'**
  String get richPresence;

  /// No description provided for @showWhatYouReWatchingOnYourProfile.
  ///
  /// In en, this message translates to:
  /// **'Show what you\'re watching on your profile'**
  String get showWhatYouReWatchingOnYourProfile;

  /// No description provided for @signInToLinkYourAccount.
  ///
  /// In en, this message translates to:
  /// **'Sign in to link your account'**
  String get signInToLinkYourAccount;

  /// No description provided for @autoSync.
  ///
  /// In en, this message translates to:
  /// **'Auto-sync'**
  String get autoSync;

  /// No description provided for @disconnectingHereOnlySignsThisTrackerOutOnTheTVYourPhoneStaysConnected.
  ///
  /// In en, this message translates to:
  /// **'Disconnecting here only signs this tracker out on the TV — your phone stays connected.'**
  String
  get disconnectingHereOnlySignsThisTrackerOutOnTheTVYourPhoneStaysConnected;

  /// No description provided for @continueWatching.
  ///
  /// In en, this message translates to:
  /// **'Continue Watching'**
  String get continueWatching;

  /// No description provided for @continueReading.
  ///
  /// In en, this message translates to:
  /// **'Continue Reading'**
  String get continueReading;

  /// No description provided for @seeAll.
  ///
  /// In en, this message translates to:
  /// **'See all'**
  String get seeAll;

  /// No description provided for @libraryLabel.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get libraryLabel;

  /// No description provided for @sortBy.
  ///
  /// In en, this message translates to:
  /// **'Sort by'**
  String get sortBy;

  /// No description provided for @newEpisodeBadges.
  ///
  /// In en, this message translates to:
  /// **'New episode badges'**
  String get newEpisodeBadges;

  /// No description provided for @comingSoonShort.
  ///
  /// In en, this message translates to:
  /// **'Soon'**
  String get comingSoonShort;

  /// No description provided for @newCategory.
  ///
  /// In en, this message translates to:
  /// **'New category'**
  String get newCategory;

  /// No description provided for @personaGym.
  ///
  /// In en, this message translates to:
  /// **'Persona, Gym, …'**
  String get personaGym;

  /// No description provided for @deleteCategory.
  ///
  /// In en, this message translates to:
  /// **'Delete category'**
  String get deleteCategory;

  /// No description provided for @yourTitlesStayOnlyTheLabelGoes.
  ///
  /// In en, this message translates to:
  /// **'Your titles stay — only the label goes'**
  String get yourTitlesStayOnlyTheLabelGoes;

  /// No description provided for @renameCategory.
  ///
  /// In en, this message translates to:
  /// **'Rename category'**
  String get renameCategory;

  /// No description provided for @manageTrackers.
  ///
  /// In en, this message translates to:
  /// **'Manage trackers'**
  String get manageTrackers;

  /// No description provided for @trackers.
  ///
  /// In en, this message translates to:
  /// **'Trackers'**
  String get trackers;

  /// No description provided for @showLabel.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get showLabel;

  /// No description provided for @couldnTLoadPullToRefresh.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t load — pull to refresh'**
  String get couldnTLoadPullToRefresh;

  /// No description provided for @noTitlesInThisList.
  ///
  /// In en, this message translates to:
  /// **'No titles in this list'**
  String get noTitlesInThisList;

  /// No description provided for @signInToBuildYourList.
  ///
  /// In en, this message translates to:
  /// **'Sign in to build your list'**
  String get signInToBuildYourList;

  /// No description provided for @signInToBuildYourListDesc.
  ///
  /// In en, this message translates to:
  /// **'Save and track your favourite anime, manga, and novels.'**
  String get signInToBuildYourListDesc;

  /// No description provided for @titlesYouAddAppearHere.
  ///
  /// In en, this message translates to:
  /// **'Titles you add appear here'**
  String get titlesYouAddAppearHere;

  /// No description provided for @couldnTLoadTryAgainFromSettings.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t load — try again from Settings'**
  String get couldnTLoadTryAgainFromSettings;

  /// No description provided for @search2.
  ///
  /// In en, this message translates to:
  /// **'Search…'**
  String get search2;

  /// No description provided for @voiceSearch.
  ///
  /// In en, this message translates to:
  /// **'Voice search'**
  String get voiceSearch;

  /// No description provided for @voiceSearchListening.
  ///
  /// In en, this message translates to:
  /// **'Listening…'**
  String get voiceSearchListening;

  /// No description provided for @voiceSearchPreparing.
  ///
  /// In en, this message translates to:
  /// **'Getting ready…'**
  String get voiceSearchPreparing;

  /// No description provided for @voiceSearchProcessing.
  ///
  /// In en, this message translates to:
  /// **'Finding the words…'**
  String get voiceSearchProcessing;

  /// No description provided for @voiceSearchPermission.
  ///
  /// In en, this message translates to:
  /// **'Allow microphone access to use voice search.'**
  String get voiceSearchPermission;

  /// No description provided for @voiceSearchSpeechPermission.
  ///
  /// In en, this message translates to:
  /// **'Allow speech recognition in Settings to use voice search.'**
  String get voiceSearchSpeechPermission;

  /// No description provided for @voiceSearchTypingAvailable.
  ///
  /// In en, this message translates to:
  /// **'You can still type your search.'**
  String get voiceSearchTypingAvailable;

  /// No description provided for @voiceSearchServiceNotice.
  ///
  /// In en, this message translates to:
  /// **'Voice recognition uses your device’s speech service.'**
  String get voiceSearchServiceNotice;

  /// No description provided for @voiceSearchFailed.
  ///
  /// In en, this message translates to:
  /// **'Voice search failed. Please try again.'**
  String get voiceSearchFailed;

  /// No description provided for @voiceSearchNoMatch.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t hear a title. Please try speaking again.'**
  String get voiceSearchNoMatch;

  /// No description provided for @allSources.
  ///
  /// In en, this message translates to:
  /// **'All sources'**
  String get allSources;

  /// No description provided for @currentSource.
  ///
  /// In en, this message translates to:
  /// **'Current source'**
  String get currentSource;

  /// No description provided for @searchFailedTryAgain.
  ///
  /// In en, this message translates to:
  /// **'Search failed — try again'**
  String get searchFailedTryAgain;

  /// No description provided for @searchForSomethingToWatch.
  ///
  /// In en, this message translates to:
  /// **'Search for something to watch'**
  String get searchForSomethingToWatch;

  /// No description provided for @recentSearches.
  ///
  /// In en, this message translates to:
  /// **'Recent searches'**
  String get recentSearches;

  /// No description provided for @clearSearchHistory.
  ///
  /// In en, this message translates to:
  /// **'Clear search history'**
  String get clearSearchHistory;

  /// No description provided for @checkTheSpellingOrTryADifferentTitle.
  ///
  /// In en, this message translates to:
  /// **'Check the spelling or try a different title.'**
  String get checkTheSpellingOrTryADifferentTitle;

  /// No description provided for @browseSources.
  ///
  /// In en, this message translates to:
  /// **'Browse sources'**
  String get browseSources;

  /// No description provided for @thisSourceHasNoFilters.
  ///
  /// In en, this message translates to:
  /// **'This source has no filters'**
  String get thisSourceHasNoFilters;

  /// No description provided for @searchIn.
  ///
  /// In en, this message translates to:
  /// **'Search in'**
  String get searchIn;

  /// No description provided for @filters.
  ///
  /// In en, this message translates to:
  /// **'Filters'**
  String get filters;

  /// No description provided for @sourceFilters.
  ///
  /// In en, this message translates to:
  /// **'Source filters'**
  String get sourceFilters;

  /// No description provided for @clearFilters.
  ///
  /// In en, this message translates to:
  /// **'Clear filters'**
  String get clearFilters;

  /// No description provided for @topPicks.
  ///
  /// In en, this message translates to:
  /// **'Top picks'**
  String get topPicks;

  /// No description provided for @anime.
  ///
  /// In en, this message translates to:
  /// **'Anime'**
  String get anime;

  /// No description provided for @moviesSeries.
  ///
  /// In en, this message translates to:
  /// **'Movies & Series'**
  String get moviesSeries;

  /// No description provided for @noSourcesInstalled.
  ///
  /// In en, this message translates to:
  /// **'No sources installed'**
  String get noSourcesInstalled;

  /// No description provided for @fromYourResults.
  ///
  /// In en, this message translates to:
  /// **'· from your results'**
  String get fromYourResults;

  /// No description provided for @any.
  ///
  /// In en, this message translates to:
  /// **'Any'**
  String get any;

  /// No description provided for @someSourcesDonTProvideGenres.
  ///
  /// In en, this message translates to:
  /// **'some sources don\'t provide genres'**
  String get someSourcesDonTProvideGenres;

  /// No description provided for @searchInSources.
  ///
  /// In en, this message translates to:
  /// **'Search in sources'**
  String get searchInSources;

  /// No description provided for @turnAllOff.
  ///
  /// In en, this message translates to:
  /// **'Turn all off'**
  String get turnAllOff;

  /// No description provided for @turnedOn.
  ///
  /// In en, this message translates to:
  /// **'Turned on'**
  String get turnedOn;

  /// No description provided for @moreSources.
  ///
  /// In en, this message translates to:
  /// **'More sources'**
  String get moreSources;

  /// No description provided for @findASource.
  ///
  /// In en, this message translates to:
  /// **'Find a source'**
  String get findASource;

  /// No description provided for @infoAndSearch.
  ///
  /// In en, this message translates to:
  /// **'Info & search'**
  String get infoAndSearch;

  /// No description provided for @sourcesOnCount.
  ///
  /// In en, this message translates to:
  /// **'Pick where search looks · {on} of {total} on'**
  String sourcesOnCount(int on, int total);

  /// No description provided for @extensionsUpdated.
  ///
  /// In en, this message translates to:
  /// **'Extensions updated'**
  String get extensionsUpdated;

  /// No description provided for @incognito.
  ///
  /// In en, this message translates to:
  /// **'Incognito'**
  String get incognito;

  /// No description provided for @reconnectToSync.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to sync'**
  String get reconnectToSync;

  /// No description provided for @yourSessionExpiredTapToSignInAndSyncYourLibrary.
  ///
  /// In en, this message translates to:
  /// **'Your session expired — tap to sign in and sync your library.'**
  String get yourSessionExpiredTapToSignInAndSyncYourLibrary;

  /// No description provided for @solveCloudflare.
  ///
  /// In en, this message translates to:
  /// **'Solve Cloudflare'**
  String get solveCloudflare;

  /// No description provided for @switchSource.
  ///
  /// In en, this message translates to:
  /// **'Switch source'**
  String get switchSource;

  /// No description provided for @moviesTV.
  ///
  /// In en, this message translates to:
  /// **'Movies & TV'**
  String get moviesTV;

  /// No description provided for @couldnTLoadComingSoonPullToRefresh.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load coming soon — pull to refresh.'**
  String get couldnTLoadComingSoonPullToRefresh;

  /// No description provided for @streamURL.
  ///
  /// In en, this message translates to:
  /// **'Stream URL'**
  String get streamURL;

  /// No description provided for @exoplayerSurfaceViewSpikeSP0.
  ///
  /// In en, this message translates to:
  /// **'ExoPlayer SurfaceView spike (SP0)'**
  String get exoplayerSurfaceViewSpikeSP0;

  /// No description provided for @episodes.
  ///
  /// In en, this message translates to:
  /// **'Episodes'**
  String get episodes;

  /// No description provided for @season.
  ///
  /// In en, this message translates to:
  /// **'Season'**
  String get season;

  /// No description provided for @jumpToEpisode.
  ///
  /// In en, this message translates to:
  /// **'Jump to episode…'**
  String get jumpToEpisode;

  /// No description provided for @preferredLanguage.
  ///
  /// In en, this message translates to:
  /// **'Preferred language…'**
  String get preferredLanguage;

  /// No description provided for @searchOnline.
  ///
  /// In en, this message translates to:
  /// **'Search online…'**
  String get searchOnline;

  /// No description provided for @onlineSubtitles.
  ///
  /// In en, this message translates to:
  /// **'Online subtitles'**
  String get onlineSubtitles;

  /// No description provided for @audioSubs.
  ///
  /// In en, this message translates to:
  /// **'Audio & Subs'**
  String get audioSubs;

  /// No description provided for @nextEpisode.
  ///
  /// In en, this message translates to:
  /// **'Next Episode'**
  String get nextEpisode;

  /// No description provided for @colour.
  ///
  /// In en, this message translates to:
  /// **'Colour'**
  String get colour;

  /// No description provided for @snapshot.
  ///
  /// In en, this message translates to:
  /// **'Snapshot'**
  String get snapshot;

  /// No description provided for @sleepTimer.
  ///
  /// In en, this message translates to:
  /// **'Sleep timer'**
  String get sleepTimer;

  /// No description provided for @pictureInPicture.
  ///
  /// In en, this message translates to:
  /// **'Picture-in-picture'**
  String get pictureInPicture;

  /// No description provided for @switchPlayer.
  ///
  /// In en, this message translates to:
  /// **'Switch Player'**
  String get switchPlayer;

  /// No description provided for @cast.
  ///
  /// In en, this message translates to:
  /// **'Cast'**
  String get cast;

  /// No description provided for @dartCastTitle.
  ///
  /// In en, this message translates to:
  /// **'Cast (AirPlay / DLNA / Chromecast)'**
  String get dartCastTitle;

  /// No description provided for @dartCastSearch.
  ///
  /// In en, this message translates to:
  /// **'Search for devices'**
  String get dartCastSearch;

  /// No description provided for @dartCastSearching.
  ///
  /// In en, this message translates to:
  /// **'Searching for cast devices…'**
  String get dartCastSearching;

  /// No description provided for @dartCastNotSearched.
  ///
  /// In en, this message translates to:
  /// **'Devices have not been searched yet. Nothing connects automatically.'**
  String get dartCastNotSearched;

  /// No description provided for @dartCastPickDevice.
  ///
  /// In en, this message translates to:
  /// **'Pick a device to start casting.'**
  String get dartCastPickDevice;

  /// No description provided for @dartCastNoneFound.
  ///
  /// In en, this message translates to:
  /// **'No cast devices found.'**
  String get dartCastNoneFound;

  /// No description provided for @dartCastUnknown.
  ///
  /// In en, this message translates to:
  /// **'Cast device status is unknown. Search again.'**
  String get dartCastUnknown;

  /// No description provided for @dartCastConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting…'**
  String get dartCastConnecting;

  /// No description provided for @dartCastActive.
  ///
  /// In en, this message translates to:
  /// **'Casting to {device}'**
  String dartCastActive(String device);

  /// No description provided for @dartCastBlocked.
  ///
  /// In en, this message translates to:
  /// **'Casting is unavailable for this profile or mode.'**
  String get dartCastBlocked;

  /// No description provided for @dartCastAdultBlocked.
  ///
  /// In en, this message translates to:
  /// **'Adult content needs the 18+ toggle before casting.'**
  String get dartCastAdultBlocked;

  /// No description provided for @dartCastNativeActive.
  ///
  /// In en, this message translates to:
  /// **'Built-in casting is already active. Stop it before using this cast path.'**
  String get dartCastNativeActive;

  /// No description provided for @dartCastNoSource.
  ///
  /// In en, this message translates to:
  /// **'No playable source is loaded yet.'**
  String get dartCastNoSource;

  /// No description provided for @dartCastFailed.
  ///
  /// In en, this message translates to:
  /// **'Casting failed. Try another device or source.'**
  String get dartCastFailed;

  /// No description provided for @dartCastDisconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get dartCastDisconnect;

  /// No description provided for @playbackStats.
  ///
  /// In en, this message translates to:
  /// **'Playback stats'**
  String get playbackStats;

  /// No description provided for @sleepTimerOn.
  ///
  /// In en, this message translates to:
  /// **'Sleep timer on'**
  String get sleepTimerOn;

  /// No description provided for @lockControls.
  ///
  /// In en, this message translates to:
  /// **'Lock controls'**
  String get lockControls;

  /// No description provided for @chat.
  ///
  /// In en, this message translates to:
  /// **'Chat'**
  String get chat;

  /// No description provided for @previousEpisode.
  ///
  /// In en, this message translates to:
  /// **'Previous episode'**
  String get previousEpisode;

  /// No description provided for @nextEpisode2.
  ///
  /// In en, this message translates to:
  /// **'Next episode'**
  String get nextEpisode2;

  /// No description provided for @translated.
  ///
  /// In en, this message translates to:
  /// **'Translated'**
  String get translated;

  /// No description provided for @thisSourceCanTBeCastTryAnotherSource.
  ///
  /// In en, this message translates to:
  /// **'This source can\'t be cast — try another source.'**
  String get thisSourceCanTBeCastTryAnotherSource;

  /// No description provided for @rewind10Seconds.
  ///
  /// In en, this message translates to:
  /// **'Rewind 10 seconds'**
  String get rewind10Seconds;

  /// No description provided for @forward10Seconds.
  ///
  /// In en, this message translates to:
  /// **'Forward 10 seconds'**
  String get forward10Seconds;

  /// No description provided for @stopCasting.
  ///
  /// In en, this message translates to:
  /// **'Stop casting'**
  String get stopCasting;

  /// No description provided for @usingTheBuiltInPlayerForThisSource.
  ///
  /// In en, this message translates to:
  /// **'Using the built-in player for this source.'**
  String get usingTheBuiltInPlayerForThisSource;

  /// No description provided for @closeVideo.
  ///
  /// In en, this message translates to:
  /// **'Close video?'**
  String get closeVideo;

  /// No description provided for @areYouSureYouWantToCloseTheVideo.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to close the video?'**
  String get areYouSureYouWantToCloseTheVideo;

  /// No description provided for @downloadInSettings.
  ///
  /// In en, this message translates to:
  /// **'Download in Settings'**
  String get downloadInSettings;

  /// No description provided for @getTheAnime4KShaders06MBThenTurnItOn.
  ///
  /// In en, this message translates to:
  /// **'Get the Anime4K shaders (~0.6 MB), then turn it on'**
  String get getTheAnime4KShaders06MBThenTurnItOn;

  /// No description provided for @gpuTIER.
  ///
  /// In en, this message translates to:
  /// **'GPU TIER'**
  String get gpuTIER;

  /// No description provided for @endOfEpisode.
  ///
  /// In en, this message translates to:
  /// **'End of episode'**
  String get endOfEpisode;

  /// No description provided for @closeAppWhenTimerEnds.
  ///
  /// In en, this message translates to:
  /// **'Close app when timer ends'**
  String get closeAppWhenTimerEnds;

  /// No description provided for @exitTheAppToSaveBattery.
  ///
  /// In en, this message translates to:
  /// **'Exit the app to save battery'**
  String get exitTheAppToSaveBattery;

  /// No description provided for @playNow.
  ///
  /// In en, this message translates to:
  /// **'Play now'**
  String get playNow;

  /// No description provided for @skipRecap.
  ///
  /// In en, this message translates to:
  /// **'Skip recap'**
  String get skipRecap;

  /// No description provided for @unlockControls.
  ///
  /// In en, this message translates to:
  /// **'Unlock controls'**
  String get unlockControls;

  /// No description provided for @tapToUnlock.
  ///
  /// In en, this message translates to:
  /// **'Tap to unlock'**
  String get tapToUnlock;

  /// No description provided for @subtitleDelay.
  ///
  /// In en, this message translates to:
  /// **'Subtitle delay'**
  String get subtitleDelay;

  /// No description provided for @audioDelay.
  ///
  /// In en, this message translates to:
  /// **'Audio delay'**
  String get audioDelay;

  /// No description provided for @androidPlayer.
  ///
  /// In en, this message translates to:
  /// **'Android Player'**
  String get androidPlayer;

  /// No description provided for @androidPlayerUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Android Player could not start'**
  String get androidPlayerUnavailable;

  /// No description provided for @audioNormalization.
  ///
  /// In en, this message translates to:
  /// **'Audio normalization'**
  String get audioNormalization;

  /// No description provided for @searchSubtitlesOnline.
  ///
  /// In en, this message translates to:
  /// **'Search subtitles online'**
  String get searchSubtitlesOnline;

  /// No description provided for @loadFromFile.
  ///
  /// In en, this message translates to:
  /// **'Load from file…'**
  String get loadFromFile;

  /// No description provided for @translateSubtitles.
  ///
  /// In en, this message translates to:
  /// **'Translate subtitles…'**
  String get translateSubtitles;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language:'**
  String get language;

  /// No description provided for @movieOrShowTitle.
  ///
  /// In en, this message translates to:
  /// **'Movie or show title'**
  String get movieOrShowTitle;

  /// No description provided for @theQuickBrownFox.
  ///
  /// In en, this message translates to:
  /// **'The quick brown fox'**
  String get theQuickBrownFox;

  /// No description provided for @seekBar.
  ///
  /// In en, this message translates to:
  /// **'Seek bar'**
  String get seekBar;

  /// No description provided for @autoScrollSettings.
  ///
  /// In en, this message translates to:
  /// **'Auto-scroll settings'**
  String get autoScrollSettings;

  /// No description provided for @autoScroll.
  ///
  /// In en, this message translates to:
  /// **'Auto-scroll'**
  String get autoScroll;

  /// No description provided for @touchThePageToPauseItPicksUpAgainWhenYouLetGo.
  ///
  /// In en, this message translates to:
  /// **'Touch the page to pause — it picks up again when you let go.'**
  String get touchThePageToPauseItPicksUpAgainWhenYouLetGo;

  /// No description provided for @floatingButton.
  ///
  /// In en, this message translates to:
  /// **'Floating button'**
  String get floatingButton;

  /// No description provided for @nextChapter.
  ///
  /// In en, this message translates to:
  /// **'Next chapter'**
  String get nextChapter;

  /// No description provided for @orKeepPulling.
  ///
  /// In en, this message translates to:
  /// **'or keep pulling'**
  String get orKeepPulling;

  /// No description provided for @thatSTheLastChapter.
  ///
  /// In en, this message translates to:
  /// **'That\'s the last chapter.'**
  String get thatSTheLastChapter;

  /// No description provided for @readerSettings.
  ///
  /// In en, this message translates to:
  /// **'Reader settings'**
  String get readerSettings;

  /// No description provided for @noOtherChaptersLoadedYet.
  ///
  /// In en, this message translates to:
  /// **'No other chapters loaded yet'**
  String get noOtherChaptersLoadedYet;

  /// No description provided for @chapters.
  ///
  /// In en, this message translates to:
  /// **'Chapters'**
  String get chapters;

  /// No description provided for @direction.
  ///
  /// In en, this message translates to:
  /// **'Direction'**
  String get direction;

  /// No description provided for @autoWebtoonMode.
  ///
  /// In en, this message translates to:
  /// **'Auto webtoon mode'**
  String get autoWebtoonMode;

  /// No description provided for @pullToChangeChapter.
  ///
  /// In en, this message translates to:
  /// **'Pull to change chapter'**
  String get pullToChangeChapter;

  /// No description provided for @volumeKeysTurnPages.
  ///
  /// In en, this message translates to:
  /// **'Volume keys turn pages'**
  String get volumeKeysTurnPages;

  /// No description provided for @invertVolumeKeys.
  ///
  /// In en, this message translates to:
  /// **'Invert volume keys'**
  String get invertVolumeKeys;

  /// No description provided for @brightness.
  ///
  /// In en, this message translates to:
  /// **'Brightness'**
  String get brightness;

  /// No description provided for @previousChapter.
  ///
  /// In en, this message translates to:
  /// **'Previous chapter'**
  String get previousChapter;

  /// No description provided for @thisTitle.
  ///
  /// In en, this message translates to:
  /// **'This title'**
  String get thisTitle;

  /// No description provided for @nextChapter2.
  ///
  /// In en, this message translates to:
  /// **'Next chapter →'**
  String get nextChapter2;

  /// No description provided for @textSize.
  ///
  /// In en, this message translates to:
  /// **'Text size'**
  String get textSize;

  /// No description provided for @appliesStraightAway.
  ///
  /// In en, this message translates to:
  /// **'Applies straight away'**
  String get appliesStraightAway;

  /// No description provided for @left.
  ///
  /// In en, this message translates to:
  /// **'Left'**
  String get left;

  /// No description provided for @justify.
  ///
  /// In en, this message translates to:
  /// **'Justify'**
  String get justify;

  /// No description provided for @ltr.
  ///
  /// In en, this message translates to:
  /// **'LTR'**
  String get ltr;

  /// No description provided for @rtl.
  ///
  /// In en, this message translates to:
  /// **'RTL'**
  String get rtl;

  /// No description provided for @letterSpacing.
  ///
  /// In en, this message translates to:
  /// **'Letter spacing'**
  String get letterSpacing;

  /// No description provided for @wordSpacing.
  ///
  /// In en, this message translates to:
  /// **'Word spacing'**
  String get wordSpacing;

  /// No description provided for @alignment.
  ///
  /// In en, this message translates to:
  /// **'Alignment'**
  String get alignment;

  /// No description provided for @a.
  ///
  /// In en, this message translates to:
  /// **'A'**
  String get a;

  /// No description provided for @searchEpisodes.
  ///
  /// In en, this message translates to:
  /// **'Search episodes'**
  String get searchEpisodes;

  /// No description provided for @titleOrEpisodeNumber.
  ///
  /// In en, this message translates to:
  /// **'Title or episode number'**
  String get titleOrEpisodeNumber;

  /// No description provided for @failedToLoadThisTitle.
  ///
  /// In en, this message translates to:
  /// **'Failed to load this title'**
  String get failedToLoadThisTitle;

  /// No description provided for @offlineTitle.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline'**
  String get offlineTitle;

  /// No description provided for @offlineBody.
  ///
  /// In en, this message translates to:
  /// **'Check your connection and try again.'**
  String get offlineBody;

  /// No description provided for @backOnline.
  ///
  /// In en, this message translates to:
  /// **'Back online'**
  String get backOnline;

  /// No description provided for @noInternet.
  ///
  /// In en, this message translates to:
  /// **'No internet connection'**
  String get noInternet;

  /// No description provided for @changeStatus.
  ///
  /// In en, this message translates to:
  /// **'Change status'**
  String get changeStatus;

  /// No description provided for @tracking.
  ///
  /// In en, this message translates to:
  /// **'Tracking'**
  String get tracking;

  /// No description provided for @noEpisodesAvailableFromThisSource.
  ///
  /// In en, this message translates to:
  /// **'No episodes available from this source'**
  String get noEpisodesAvailableFromThisSource;

  /// No description provided for @episodesNotYetAired.
  ///
  /// In en, this message translates to:
  /// **'Episodes not yet aired — check back later'**
  String get episodesNotYetAired;

  /// No description provided for @noEpisodesMatchYourSearch.
  ///
  /// In en, this message translates to:
  /// **'No episodes match your search'**
  String get noEpisodesMatchYourSearch;

  /// No description provided for @everyChapterIsAlreadyDownloaded.
  ///
  /// In en, this message translates to:
  /// **'Every chapter is already downloaded'**
  String get everyChapterIsAlreadyDownloaded;

  /// No description provided for @downloadChapters.
  ///
  /// In en, this message translates to:
  /// **'Download chapters'**
  String get downloadChapters;

  /// No description provided for @thisWillTakeAWhileAndUseALotOfStorage.
  ///
  /// In en, this message translates to:
  /// **'This will take a while and use a lot of storage'**
  String get thisWillTakeAWhileAndUseALotOfStorage;

  /// No description provided for @findEpisode.
  ///
  /// In en, this message translates to:
  /// **'Find episode'**
  String get findEpisode;

  /// No description provided for @findChapter.
  ///
  /// In en, this message translates to:
  /// **'Find chapter'**
  String get findChapter;

  /// No description provided for @refreshChapters.
  ///
  /// In en, this message translates to:
  /// **'Refresh chapters'**
  String get refreshChapters;

  /// No description provided for @refreshEpisodes.
  ///
  /// In en, this message translates to:
  /// **'Refresh episodes'**
  String get refreshEpisodes;

  /// No description provided for @reverseList.
  ///
  /// In en, this message translates to:
  /// **'Reverse list'**
  String get reverseList;

  /// No description provided for @seasons.
  ///
  /// In en, this message translates to:
  /// **'Seasons'**
  String get seasons;

  /// No description provided for @goToEpisode.
  ///
  /// In en, this message translates to:
  /// **'Go to episode'**
  String get goToEpisode;

  /// No description provided for @episodeNumber.
  ///
  /// In en, this message translates to:
  /// **'Episode number'**
  String get episodeNumber;

  /// No description provided for @cancelDownload.
  ///
  /// In en, this message translates to:
  /// **'Cancel download'**
  String get cancelDownload;

  /// No description provided for @downloaded.
  ///
  /// In en, this message translates to:
  /// **'Downloaded'**
  String get downloaded;

  /// No description provided for @downloadChapter.
  ///
  /// In en, this message translates to:
  /// **'Download chapter'**
  String get downloadChapter;

  /// No description provided for @deleteDownload.
  ///
  /// In en, this message translates to:
  /// **'Delete download'**
  String get deleteDownload;

  /// No description provided for @resumeDownload.
  ///
  /// In en, this message translates to:
  /// **'Resume download'**
  String get resumeDownload;

  /// No description provided for @status.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get status;

  /// No description provided for @year.
  ///
  /// In en, this message translates to:
  /// **'Year'**
  String get year;

  /// No description provided for @studio.
  ///
  /// In en, this message translates to:
  /// **'Studio'**
  String get studio;

  /// No description provided for @genres.
  ///
  /// In en, this message translates to:
  /// **'Genres'**
  String get genres;

  /// No description provided for @synopsis.
  ///
  /// In en, this message translates to:
  /// **'Synopsis'**
  String get synopsis;

  /// No description provided for @readMore.
  ///
  /// In en, this message translates to:
  /// **'Read more'**
  String get readMore;

  /// No description provided for @downloadChooseServer.
  ///
  /// In en, this message translates to:
  /// **'Download · choose server'**
  String get downloadChooseServer;

  /// No description provided for @noDownloadSourcesFound.
  ///
  /// In en, this message translates to:
  /// **'No download sources found'**
  String get noDownloadSourcesFound;

  /// No description provided for @audio.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get audio;

  /// No description provided for @noEpisodesMatch.
  ///
  /// In en, this message translates to:
  /// **'No episodes match'**
  String get noEpisodesMatch;

  /// No description provided for @selectEpisodes.
  ///
  /// In en, this message translates to:
  /// **'Select episodes'**
  String get selectEpisodes;

  /// No description provided for @startFrom.
  ///
  /// In en, this message translates to:
  /// **'Start from'**
  String get startFrom;

  /// No description provided for @jumpToEpisode2.
  ///
  /// In en, this message translates to:
  /// **'Jump to episode'**
  String get jumpToEpisode2;

  /// No description provided for @downloadEpisodes.
  ///
  /// In en, this message translates to:
  /// **'Download episodes'**
  String get downloadEpisodes;

  /// No description provided for @noEpisodes.
  ///
  /// In en, this message translates to:
  /// **'No episodes'**
  String get noEpisodes;

  /// No description provided for @dub2.
  ///
  /// In en, this message translates to:
  /// **'dub'**
  String get dub2;

  /// No description provided for @autoBestAvailable.
  ///
  /// In en, this message translates to:
  /// **'Auto · best available'**
  String get autoBestAvailable;

  /// No description provided for @linksReloaded.
  ///
  /// In en, this message translates to:
  /// **'Links reloaded'**
  String get linksReloaded;

  /// No description provided for @noSourcesFoundForThisEpisode.
  ///
  /// In en, this message translates to:
  /// **'No sources found for this episode'**
  String get noSourcesFoundForThisEpisode;

  /// No description provided for @starring.
  ///
  /// In en, this message translates to:
  /// **'Starring'**
  String get starring;

  /// No description provided for @creators.
  ///
  /// In en, this message translates to:
  /// **'Creators'**
  String get creators;

  /// No description provided for @notify.
  ///
  /// In en, this message translates to:
  /// **'Notify'**
  String get notify;

  /// No description provided for @stopAlerts.
  ///
  /// In en, this message translates to:
  /// **'Stop alerts'**
  String get stopAlerts;

  /// No description provided for @trackedEditStatusScoreProgress.
  ///
  /// In en, this message translates to:
  /// **'Tracked — edit status, score & progress'**
  String get trackedEditStatusScoreProgress;

  /// No description provided for @openSourceSite.
  ///
  /// In en, this message translates to:
  /// **'Open source site'**
  String get openSourceSite;

  /// No description provided for @signInToSource.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get signInToSource;

  /// No description provided for @welcomeBack.
  ///
  /// In en, this message translates to:
  /// **'Welcome back'**
  String get welcomeBack;

  /// No description provided for @signInToSyncYourListAcrossDevices.
  ///
  /// In en, this message translates to:
  /// **'Sign in to sync your list across devices.'**
  String get signInToSyncYourListAcrossDevices;

  /// No description provided for @logIn.
  ///
  /// In en, this message translates to:
  /// **'Log in'**
  String get logIn;

  /// No description provided for @passwordMustBeAtLeast8Characters.
  ///
  /// In en, this message translates to:
  /// **'Password must be at least 8 characters'**
  String get passwordMustBeAtLeast8Characters;

  /// No description provided for @createAccount.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get createAccount;

  /// No description provided for @saveYourListAndContinueWatchingAnywhere.
  ///
  /// In en, this message translates to:
  /// **'Save your list and continue watching anywhere.'**
  String get saveYourListAndContinueWatchingAnywhere;

  /// No description provided for @notSignedIn.
  ///
  /// In en, this message translates to:
  /// **'Not signed in'**
  String get notSignedIn;

  /// No description provided for @noAccountConnected.
  ///
  /// In en, this message translates to:
  /// **'No account connected'**
  String get noAccountConnected;

  /// No description provided for @haveTheApp.
  ///
  /// In en, this message translates to:
  /// **'Have the app?'**
  String get haveTheApp;

  /// No description provided for @noApp.
  ///
  /// In en, this message translates to:
  /// **'No app?'**
  String get noApp;

  /// No description provided for @resetPassword.
  ///
  /// In en, this message translates to:
  /// **'Reset password'**
  String get resetPassword;

  /// No description provided for @youExampleCom.
  ///
  /// In en, this message translates to:
  /// **'you@example.com'**
  String get youExampleCom;

  /// No description provided for @sendLink.
  ///
  /// In en, this message translates to:
  /// **'Send link'**
  String get sendLink;

  /// No description provided for @email.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get email;

  /// No description provided for @password.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get password;

  /// No description provided for @forgotPassword.
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get forgotPassword;

  /// No description provided for @name.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get name;

  /// No description provided for @password8Characters.
  ///
  /// In en, this message translates to:
  /// **'Password (8+ characters)'**
  String get password8Characters;

  /// No description provided for @editName.
  ///
  /// In en, this message translates to:
  /// **'Edit name'**
  String get editName;

  /// No description provided for @yourName.
  ///
  /// In en, this message translates to:
  /// **'Your name'**
  String get yourName;

  /// No description provided for @couldnTUpdateYourName.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t update your name'**
  String get couldnTUpdateYourName;

  /// No description provided for @pairATV.
  ///
  /// In en, this message translates to:
  /// **'Pair a TV'**
  String get pairATV;

  /// No description provided for @addPhoto.
  ///
  /// In en, this message translates to:
  /// **'Add photo'**
  String get addPhoto;

  /// No description provided for @backUpBeforeLoggingOut.
  ///
  /// In en, this message translates to:
  /// **'Back up before logging out?'**
  String get backUpBeforeLoggingOut;

  /// No description provided for @logOutAnyway.
  ///
  /// In en, this message translates to:
  /// **'Log out anyway'**
  String get logOutAnyway;

  /// No description provided for @reconnect.
  ///
  /// In en, this message translates to:
  /// **'Reconnect'**
  String get reconnect;

  /// No description provided for @signInWithYourPhone.
  ///
  /// In en, this message translates to:
  /// **'Sign in with your phone'**
  String get signInWithYourPhone;

  /// No description provided for @signingIn.
  ///
  /// In en, this message translates to:
  /// **'Signing in…'**
  String get signingIn;

  /// No description provided for @getANewCode.
  ///
  /// In en, this message translates to:
  /// **'Get a new code'**
  String get getANewCode;

  /// No description provided for @sendTrackers.
  ///
  /// In en, this message translates to:
  /// **'Send trackers'**
  String get sendTrackers;

  /// No description provided for @chooseTrackersToSend.
  ///
  /// In en, this message translates to:
  /// **'Choose trackers to send'**
  String get chooseTrackersToSend;

  /// No description provided for @sendToTV.
  ///
  /// In en, this message translates to:
  /// **'Send to TV'**
  String get sendToTV;

  /// No description provided for @signInToYourAccountFirstNthenPairYourTV.
  ///
  /// In en, this message translates to:
  /// **'Sign in to your account first,\\nthen pair your TV.'**
  String get signInToYourAccountFirstNthenPairYourTV;

  /// No description provided for @enterTheCodeFromYourTV.
  ///
  /// In en, this message translates to:
  /// **'Enter the code from your TV'**
  String get enterTheCodeFromYourTV;

  /// No description provided for @abcd2345.
  ///
  /// In en, this message translates to:
  /// **'ABCD 2345'**
  String get abcd2345;

  /// No description provided for @thisTVWillSignIntoYourAccountYouCanSignItOutLater.
  ///
  /// In en, this message translates to:
  /// **'This TV will sign into your account. You can sign it out later.'**
  String get thisTVWillSignIntoYourAccountYouCanSignItOutLater;

  /// No description provided for @alsoSendYourTrackersAniListMyAnimeListSimkl.
  ///
  /// In en, this message translates to:
  /// **'Also send your trackers (AniList, MyAnimeList, Simkl)'**
  String get alsoSendYourTrackersAniListMyAnimeListSimkl;

  /// No description provided for @yourTVIsSignedIn.
  ///
  /// In en, this message translates to:
  /// **'Your TV is signed in'**
  String get yourTVIsSignedIn;

  /// No description provided for @itShouldSwitchToYourAccountInAMoment.
  ///
  /// In en, this message translates to:
  /// **'It should switch to your account in a moment.'**
  String get itShouldSwitchToYourAccountInAMoment;

  /// No description provided for @backedUpToCloud.
  ///
  /// In en, this message translates to:
  /// **'Backed up to cloud'**
  String get backedUpToCloud;

  /// No description provided for @couldnTSaveTheBackupFileStoragePermissionMayBeNeeded.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the backup file — storage permission may be needed.'**
  String get couldnTSaveTheBackupFileStoragePermissionMayBeNeeded;

  /// No description provided for @noCloudBackupFound.
  ///
  /// In en, this message translates to:
  /// **'No cloud backup found'**
  String get noCloudBackupFound;

  /// No description provided for @thatFileIsnTAValidBackup.
  ///
  /// In en, this message translates to:
  /// **'That file isn\'t a valid backup.'**
  String get thatFileIsnTAValidBackup;

  /// No description provided for @pickABackup.
  ///
  /// In en, this message translates to:
  /// **'Pick a backup'**
  String get pickABackup;

  /// No description provided for @couldnTReadThatBackupFile.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t read that backup file.'**
  String get couldnTReadThatBackupFile;

  /// No description provided for @restoreComplete.
  ///
  /// In en, this message translates to:
  /// **'Restore complete'**
  String get restoreComplete;

  /// No description provided for @saveToAFile.
  ///
  /// In en, this message translates to:
  /// **'Save to a file'**
  String get saveToAFile;

  /// No description provided for @saveABackupFileToYourDownloadsFolder.
  ///
  /// In en, this message translates to:
  /// **'Save a backup file to your Downloads folder'**
  String get saveABackupFileToYourDownloadsFolder;

  /// No description provided for @backUpToCloud.
  ///
  /// In en, this message translates to:
  /// **'Back up to cloud'**
  String get backUpToCloud;

  /// No description provided for @saveACopyToYourAccountNeedsSignIn.
  ///
  /// In en, this message translates to:
  /// **'Save a copy to your account · needs sign-in'**
  String get saveACopyToYourAccountNeedsSignIn;

  /// No description provided for @restoreFromAFile.
  ///
  /// In en, this message translates to:
  /// **'Restore from a file'**
  String get restoreFromAFile;

  /// No description provided for @pickABackupFileYouSavedEarlier.
  ///
  /// In en, this message translates to:
  /// **'Pick a backup file you saved earlier'**
  String get pickABackupFileYouSavedEarlier;

  /// No description provided for @restoreFromCloud.
  ///
  /// In en, this message translates to:
  /// **'Restore from cloud'**
  String get restoreFromCloud;

  /// No description provided for @bringBackYourLatestCloudBackup.
  ///
  /// In en, this message translates to:
  /// **'Bring back your latest cloud backup'**
  String get bringBackYourLatestCloudBackup;

  /// No description provided for @episodesYouDownloadAppearHere.
  ///
  /// In en, this message translates to:
  /// **'Episodes you download appear here'**
  String get episodesYouDownloadAppearHere;

  /// No description provided for @deleteAllEpisodes.
  ///
  /// In en, this message translates to:
  /// **'Delete all episodes'**
  String get deleteAllEpisodes;

  /// No description provided for @deleteAllDownloads.
  ///
  /// In en, this message translates to:
  /// **'Delete all downloads?'**
  String get deleteAllDownloads;

  /// No description provided for @deleteAll.
  ///
  /// In en, this message translates to:
  /// **'Delete all'**
  String get deleteAll;

  /// No description provided for @changeDownloadFolder.
  ///
  /// In en, this message translates to:
  /// **'Change download folder'**
  String get changeDownloadFolder;

  /// No description provided for @savingTo.
  ///
  /// In en, this message translates to:
  /// **'Saving to'**
  String get savingTo;

  /// No description provided for @needsAFileManagerAppOnTheTV.
  ///
  /// In en, this message translates to:
  /// **'Needs a file-manager app on the TV'**
  String get needsAFileManagerAppOnTheTV;

  /// No description provided for @downloadLocation.
  ///
  /// In en, this message translates to:
  /// **'Download location'**
  String get downloadLocation;

  /// No description provided for @novelChaptersYouDownloadAppearHere.
  ///
  /// In en, this message translates to:
  /// **'Novel chapters you download appear here'**
  String get novelChaptersYouDownloadAppearHere;

  /// No description provided for @stopDownloading.
  ///
  /// In en, this message translates to:
  /// **'Stop downloading?'**
  String get stopDownloading;

  /// No description provided for @keepGoing.
  ///
  /// In en, this message translates to:
  /// **'Keep going'**
  String get keepGoing;

  /// No description provided for @stopAll.
  ///
  /// In en, this message translates to:
  /// **'Stop all'**
  String get stopAll;

  /// No description provided for @searchDownloads.
  ///
  /// In en, this message translates to:
  /// **'Search downloads'**
  String get searchDownloads;

  /// No description provided for @deleteAllChapters.
  ///
  /// In en, this message translates to:
  /// **'Delete all chapters'**
  String get deleteAllChapters;

  /// No description provided for @deleteAllChapters2.
  ///
  /// In en, this message translates to:
  /// **'Delete all chapters?'**
  String get deleteAllChapters2;

  /// No description provided for @chapter.
  ///
  /// In en, this message translates to:
  /// **'Chapter'**
  String get chapter;

  /// No description provided for @downloadSettings.
  ///
  /// In en, this message translates to:
  /// **'Download settings'**
  String get downloadSettings;

  /// No description provided for @parallelDownloads.
  ///
  /// In en, this message translates to:
  /// **'Parallel downloads'**
  String get parallelDownloads;

  /// No description provided for @connectionsPerDownload.
  ///
  /// In en, this message translates to:
  /// **'Connections per download'**
  String get connectionsPerDownload;

  /// No description provided for @novels.
  ///
  /// In en, this message translates to:
  /// **'Novels'**
  String get novels;

  /// No description provided for @noDownloadsMatchYourSearch.
  ///
  /// In en, this message translates to:
  /// **'No downloads match your search'**
  String get noDownloadsMatchYourSearch;

  /// No description provided for @collapseAll.
  ///
  /// In en, this message translates to:
  /// **'Collapse all'**
  String get collapseAll;

  /// No description provided for @requestedControl.
  ///
  /// In en, this message translates to:
  /// **'Requested control'**
  String get requestedControl;

  /// No description provided for @noParticipantsYet.
  ///
  /// In en, this message translates to:
  /// **'No participants yet'**
  String get noParticipantsYet;

  /// No description provided for @guest.
  ///
  /// In en, this message translates to:
  /// **'Guest'**
  String get guest;

  /// No description provided for @wantsControl.
  ///
  /// In en, this message translates to:
  /// **'Wants control'**
  String get wantsControl;

  /// No description provided for @giveControl.
  ///
  /// In en, this message translates to:
  /// **'Give control'**
  String get giveControl;

  /// No description provided for @hostControlsPlayback.
  ///
  /// In en, this message translates to:
  /// **'Host controls playback'**
  String get hostControlsPlayback;

  /// No description provided for @requestControl.
  ///
  /// In en, this message translates to:
  /// **'Request control'**
  String get requestControl;

  /// No description provided for @inviteCopied.
  ///
  /// In en, this message translates to:
  /// **'Invite copied'**
  String get inviteCopied;

  /// No description provided for @roomChat.
  ///
  /// In en, this message translates to:
  /// **'Room Chat'**
  String get roomChat;

  /// No description provided for @noMessagesYet.
  ///
  /// In en, this message translates to:
  /// **'No messages yet'**
  String get noMessagesYet;

  /// No description provided for @message.
  ///
  /// In en, this message translates to:
  /// **'Message…'**
  String get message;

  /// No description provided for @invite.
  ///
  /// In en, this message translates to:
  /// **'Invite'**
  String get invite;

  /// No description provided for @watchTogether.
  ///
  /// In en, this message translates to:
  /// **'Watch Together'**
  String get watchTogether;

  /// No description provided for @createARoom.
  ///
  /// In en, this message translates to:
  /// **'Create a room'**
  String get createARoom;

  /// No description provided for @joinWithACode.
  ///
  /// In en, this message translates to:
  /// **'Join with a code'**
  String get joinWithACode;

  /// No description provided for @roomNotFound.
  ///
  /// In en, this message translates to:
  /// **'Room not found'**
  String get roomNotFound;

  /// No description provided for @enterRoomCode.
  ///
  /// In en, this message translates to:
  /// **'Enter room code'**
  String get enterRoomCode;

  /// No description provided for @eGABC234.
  ///
  /// In en, this message translates to:
  /// **'e.g. ABC234'**
  String get eGABC234;

  /// No description provided for @hostIsChoosing.
  ///
  /// In en, this message translates to:
  /// **'Host is choosing…'**
  String get hostIsChoosing;

  /// No description provided for @youLlStartWatchingAutomaticallyWhenTheHostPlaysSomething.
  ///
  /// In en, this message translates to:
  /// **'You\'ll start watching automatically when the host plays something.'**
  String get youLlStartWatchingAutomaticallyWhenTheHostPlaysSomething;

  /// No description provided for @participants.
  ///
  /// In en, this message translates to:
  /// **'Participants'**
  String get participants;

  /// No description provided for @signInToUseWatchParty.
  ///
  /// In en, this message translates to:
  /// **'Sign in to use Watch Party'**
  String get signInToUseWatchParty;

  /// No description provided for @youReAlreadyInAParty.
  ///
  /// In en, this message translates to:
  /// **'You\'re already in a party'**
  String get youReAlreadyInAParty;

  /// No description provided for @watchTogether2.
  ///
  /// In en, this message translates to:
  /// **'Watch together'**
  String get watchTogether2;

  /// No description provided for @createAPartyAndInviteFriendsOrJoinAnExistingOneWithACode.
  ///
  /// In en, this message translates to:
  /// **'Create a party and invite friends, or join an existing one with a code.'**
  String get createAPartyAndInviteFriendsOrJoinAnExistingOneWithACode;

  /// No description provided for @aniyomiIsnTAvailableOnThisDevice.
  ///
  /// In en, this message translates to:
  /// **'Aniyomi isn\'t available on this device.'**
  String get aniyomiIsnTAvailableOnThisDevice;

  /// No description provided for @installed.
  ///
  /// In en, this message translates to:
  /// **'Installed'**
  String get installed;

  /// No description provided for @repositories.
  ///
  /// In en, this message translates to:
  /// **'Repositories'**
  String get repositories;

  /// No description provided for @languages.
  ///
  /// In en, this message translates to:
  /// **'Languages'**
  String get languages;

  /// No description provided for @addAniyomiRepo.
  ///
  /// In en, this message translates to:
  /// **'Add Aniyomi repo'**
  String get addAniyomiRepo;

  /// No description provided for @noAniyomiSourcesInstalled.
  ///
  /// In en, this message translates to:
  /// **'No Aniyomi sources installed.'**
  String get noAniyomiSourcesInstalled;

  /// No description provided for @removeRepo.
  ///
  /// In en, this message translates to:
  /// **'Remove repo?'**
  String get removeRepo;

  /// No description provided for @noAniyomiReposAddedYetNPressAddAniyomiRepoToAddOne.
  ///
  /// In en, this message translates to:
  /// **'No Aniyomi repos added yet.\\nPress \"Add Aniyomi repo\" to add one.'**
  String get noAniyomiReposAddedYetNPressAddAniyomiRepoToAddOne;

  /// No description provided for @addRepository.
  ///
  /// In en, this message translates to:
  /// **'Add repository'**
  String get addRepository;

  /// No description provided for @searchNovelSources.
  ///
  /// In en, this message translates to:
  /// **'Search novel sources'**
  String get searchNovelSources;

  /// No description provided for @noSourcesInstalledYet.
  ///
  /// In en, this message translates to:
  /// **'No sources installed yet.'**
  String get noSourcesInstalledYet;

  /// No description provided for @addNovelRepo.
  ///
  /// In en, this message translates to:
  /// **'Add novel repo'**
  String get addNovelRepo;

  /// No description provided for @removeRepository.
  ///
  /// In en, this message translates to:
  /// **'Remove repository'**
  String get removeRepository;

  /// No description provided for @noSourcesInThisRepo.
  ///
  /// In en, this message translates to:
  /// **'No sources in this repo.'**
  String get noSourcesInThisRepo;

  /// No description provided for @addRepo.
  ///
  /// In en, this message translates to:
  /// **'Add repo'**
  String get addRepo;

  /// No description provided for @noProvidersInstalled.
  ///
  /// In en, this message translates to:
  /// **'No providers installed.'**
  String get noProvidersInstalled;

  /// No description provided for @noSourcesInThisRepoYet.
  ///
  /// In en, this message translates to:
  /// **'No sources in this repo yet.'**
  String get noSourcesInThisRepoYet;

  /// No description provided for @leaveBlankToUseTheRepoSOwnName.
  ///
  /// In en, this message translates to:
  /// **'Leave blank to use the repo\'s own name'**
  String get leaveBlankToUseTheRepoSOwnName;

  /// No description provided for @addCloudStreamRepo.
  ///
  /// In en, this message translates to:
  /// **'Add CloudStream repo'**
  String get addCloudStreamRepo;

  /// No description provided for @noCloudStreamSourcesInstalled.
  ///
  /// In en, this message translates to:
  /// **'No CloudStream sources installed.'**
  String get noCloudStreamSourcesInstalled;

  /// No description provided for @cloudstream.
  ///
  /// In en, this message translates to:
  /// **'cloudstream'**
  String get cloudstream;

  /// No description provided for @sourceSettings.
  ///
  /// In en, this message translates to:
  /// **'Source settings'**
  String get sourceSettings;

  /// No description provided for @otherSettings.
  ///
  /// In en, this message translates to:
  /// **'Other settings'**
  String get otherSettings;

  /// No description provided for @otherSettingsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'This source has settings we can\'t show here yet'**
  String get otherSettingsSubtitle;

  /// No description provided for @sourceDomain.
  ///
  /// In en, this message translates to:
  /// **'Source domain'**
  String get sourceDomain;

  /// No description provided for @sourceDomainHint.
  ///
  /// In en, this message translates to:
  /// **'Leave blank to use the source\'s own domain.'**
  String get sourceDomainHint;

  /// No description provided for @resetSourceDataConfirm.
  ///
  /// In en, this message translates to:
  /// **'Reset {name}\'s saved data? This clears its saved settings, login and cookies. Your list, history and downloads stay untouched.'**
  String resetSourceDataConfirm(String name);

  /// No description provided for @removeRepository2.
  ///
  /// In en, this message translates to:
  /// **'Remove repository?'**
  String get removeRepository2;

  /// No description provided for @removeThisRepositoryAndItsSources.
  ///
  /// In en, this message translates to:
  /// **'Remove this repository and its sources?'**
  String get removeThisRepositoryAndItsSources;

  /// No description provided for @removed.
  ///
  /// In en, this message translates to:
  /// **'Removed'**
  String get removed;

  /// No description provided for @alreadyUpToDate.
  ///
  /// In en, this message translates to:
  /// **'Already up to date'**
  String get alreadyUpToDate;

  /// No description provided for @removeRepo2.
  ///
  /// In en, this message translates to:
  /// **'Remove repo'**
  String get removeRepo2;

  /// No description provided for @noInstallableSourcesFoundInThisRepo.
  ///
  /// In en, this message translates to:
  /// **'No installable sources found in this repo.'**
  String get noInstallableSourcesFoundInThisRepo;

  /// No description provided for @thisRemovesTheSourceFromYourInstalledList.
  ///
  /// In en, this message translates to:
  /// **'This removes the source from your installed list.'**
  String get thisRemovesTheSourceFromYourInstalledList;

  /// No description provided for @addCSRepo.
  ///
  /// In en, this message translates to:
  /// **'Add CS repo'**
  String get addCSRepo;

  /// No description provided for @cloudstreamIsnTAvailableOnThisDevice.
  ///
  /// In en, this message translates to:
  /// **'CloudStream isn\'t available on this device.'**
  String get cloudstreamIsnTAvailableOnThisDevice;

  /// No description provided for @checkUpdates.
  ///
  /// In en, this message translates to:
  /// **'Check updates'**
  String get checkUpdates;

  /// No description provided for @pasteACloudStreamRepositoryURL.
  ///
  /// In en, this message translates to:
  /// **'Paste a CloudStream repository URL.'**
  String get pasteACloudStreamRepositoryURL;

  /// No description provided for @reTest.
  ///
  /// In en, this message translates to:
  /// **'Re-test'**
  String get reTest;

  /// No description provided for @noEnabledSourcesToTest.
  ///
  /// In en, this message translates to:
  /// **'No enabled sources to test.'**
  String get noEnabledSourcesToTest;

  /// No description provided for @notSearched.
  ///
  /// In en, this message translates to:
  /// **'Not searched'**
  String get notSearched;

  /// No description provided for @thisSourceHasNoSettings.
  ///
  /// In en, this message translates to:
  /// **'This source has no settings'**
  String get thisSourceHasNoSettings;

  /// No description provided for @resetToDefaults.
  ///
  /// In en, this message translates to:
  /// **'Reset to defaults'**
  String get resetToDefaults;

  /// No description provided for @providerSettings.
  ///
  /// In en, this message translates to:
  /// **'Provider settings'**
  String get providerSettings;

  /// No description provided for @openThisSourceSOwnSettingsEGServerLanguage.
  ///
  /// In en, this message translates to:
  /// **'Open this source\'s own settings (e.g. server, language)'**
  String get openThisSourceSOwnSettingsEGServerLanguage;

  /// No description provided for @theProviderWillBeRemovedFromYourInstalledSources.
  ///
  /// In en, this message translates to:
  /// **'The provider will be removed from your installed sources.'**
  String get theProviderWillBeRemovedFromYourInstalledSources;

  /// No description provided for @addMihonRepo.
  ///
  /// In en, this message translates to:
  /// **'Add Mihon repo'**
  String get addMihonRepo;

  /// No description provided for @addTsundokuRepo.
  ///
  /// In en, this message translates to:
  /// **'Add Tsundoku repo'**
  String get addTsundokuRepo;

  /// No description provided for @addIReaderRepo.
  ///
  /// In en, this message translates to:
  /// **'Add IReader repo'**
  String get addIReaderRepo;

  /// No description provided for @noTsundokuReposAddedYetNTapAddTsundokuRepoToAddOne.
  ///
  /// In en, this message translates to:
  /// **'No Tsundoku repos added yet.\\nTap \"Add Tsundoku repo\" to add one.'**
  String get noTsundokuReposAddedYetNTapAddTsundokuRepoToAddOne;

  /// No description provided for @noIReaderReposAddedYetNTapAddIReaderRepoToAddOne.
  ///
  /// In en, this message translates to:
  /// **'No IReader repos added yet.\\nTap \"Add IReader repo\" to add one.'**
  String get noIReaderReposAddedYetNTapAddIReaderRepoToAddOne;

  /// No description provided for @noMihonReposAddedYetNTapAddMihonRepoToAddOne.
  ///
  /// In en, this message translates to:
  /// **'No Mihon repos added yet.\\nTap \"Add Mihon repo\" to add one.'**
  String get noMihonReposAddedYetNTapAddMihonRepoToAddOne;

  /// No description provided for @n1Update.
  ///
  /// In en, this message translates to:
  /// **'1 update'**
  String get n1Update;

  /// No description provided for @noExtensionsFoundInThisRepo.
  ///
  /// In en, this message translates to:
  /// **'No extensions found in this repo.'**
  String get noExtensionsFoundInThisRepo;

  /// No description provided for @thisRemovesTheExtensionFromYourInstalledSources.
  ///
  /// In en, this message translates to:
  /// **'This removes the extension from your installed sources.'**
  String get thisRemovesTheExtensionFromYourInstalledSources;

  /// No description provided for @noMihonSourcesInstalled.
  ///
  /// In en, this message translates to:
  /// **'No Mihon sources installed.'**
  String get noMihonSourcesInstalled;

  /// No description provided for @noTsundokuSourcesInstalled.
  ///
  /// In en, this message translates to:
  /// **'No Tsundoku sources installed.'**
  String get noTsundokuSourcesInstalled;

  /// No description provided for @noIReaderSourcesInstalled.
  ///
  /// In en, this message translates to:
  /// **'No IReader sources installed.'**
  String get noIReaderSourcesInstalled;

  /// No description provided for @noAniyomiReposAddedYetNTapAddAniyomiRepoToAddOne.
  ///
  /// In en, this message translates to:
  /// **'No Aniyomi repos added yet.\\nTap \"Add Aniyomi repo\" to add one.'**
  String get noAniyomiReposAddedYetNTapAddAniyomiRepoToAddOne;

  /// No description provided for @clearAll.
  ///
  /// In en, this message translates to:
  /// **'Clear all'**
  String get clearAll;

  /// No description provided for @undo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// No description provided for @notificationDeleted.
  ///
  /// In en, this message translates to:
  /// **'Notification deleted'**
  String get notificationDeleted;

  /// No description provided for @notificationsCleared.
  ///
  /// In en, this message translates to:
  /// **'Notifications cleared'**
  String get notificationsCleared;

  /// No description provided for @clearAllNotificationsQuestion.
  ///
  /// In en, this message translates to:
  /// **'Clear all notifications?'**
  String get clearAllNotificationsQuestion;

  /// No description provided for @clearAllNotificationsMessage.
  ///
  /// In en, this message translates to:
  /// **'This removes every notification from this list for good. The shows you subscribed to stay.'**
  String get clearAllNotificationsMessage;

  /// No description provided for @installSourceForAlerts.
  ///
  /// In en, this message translates to:
  /// **'Install {source} to get alerts'**
  String installSourceForAlerts(String source);

  /// No description provided for @installShowSourceForAlerts.
  ///
  /// In en, this message translates to:
  /// **'Install this show\'s source to get alerts'**
  String get installShowSourceForAlerts;

  /// No description provided for @nothingWatchedYet.
  ///
  /// In en, this message translates to:
  /// **'Nothing watched yet'**
  String get nothingWatchedYet;

  /// No description provided for @nothingReadYet.
  ///
  /// In en, this message translates to:
  /// **'Nothing read yet'**
  String get nothingReadYet;

  /// No description provided for @checkingForNewEpisodes.
  ///
  /// In en, this message translates to:
  /// **'Checking for new episodes…'**
  String get checkingForNewEpisodes;

  /// No description provided for @checkNow.
  ///
  /// In en, this message translates to:
  /// **'Check now'**
  String get checkNow;

  /// No description provided for @turnOff.
  ///
  /// In en, this message translates to:
  /// **'Turn off'**
  String get turnOff;

  /// No description provided for @joinBetaUpdates.
  ///
  /// In en, this message translates to:
  /// **'Join beta updates?'**
  String get joinBetaUpdates;

  /// No description provided for @joinBeta.
  ///
  /// In en, this message translates to:
  /// **'Join beta'**
  String get joinBeta;

  /// No description provided for @whatSNew.
  ///
  /// In en, this message translates to:
  /// **'What\'s new'**
  String get whatSNew;

  /// No description provided for @categories.
  ///
  /// In en, this message translates to:
  /// **'Categories'**
  String get categories;

  /// No description provided for @moviesSeries2.
  ///
  /// In en, this message translates to:
  /// **'Movies/Series'**
  String get moviesSeries2;

  /// No description provided for @longPressASourceToPinItToTheTop.
  ///
  /// In en, this message translates to:
  /// **'Long-press a source to pin it to the top'**
  String get longPressASourceToPinItToTheTop;

  /// No description provided for @searchSources.
  ///
  /// In en, this message translates to:
  /// **'Search sources'**
  String get searchSources;

  /// No description provided for @justLook.
  ///
  /// In en, this message translates to:
  /// **'Just look'**
  String get justLook;

  /// No description provided for @moveProgressHere.
  ///
  /// In en, this message translates to:
  /// **'Move progress here'**
  String get moveProgressHere;

  /// No description provided for @newAniListList.
  ///
  /// In en, this message translates to:
  /// **'New AniList list'**
  String get newAniListList;

  /// No description provided for @rewatchingFavourites.
  ///
  /// In en, this message translates to:
  /// **'Rewatching, Favourites, …'**
  String get rewatchingFavourites;

  /// No description provided for @anilistCustomLists.
  ///
  /// In en, this message translates to:
  /// **'AniList custom lists'**
  String get anilistCustomLists;

  /// No description provided for @savedToYourAniListAccount.
  ///
  /// In en, this message translates to:
  /// **'Saved to your AniList account'**
  String get savedToYourAniListAccount;

  /// No description provided for @newList.
  ///
  /// In en, this message translates to:
  /// **'New list'**
  String get newList;

  /// No description provided for @createsItOnAniList.
  ///
  /// In en, this message translates to:
  /// **'Creates it on AniList'**
  String get createsItOnAniList;

  /// No description provided for @yourTrackersDisagree.
  ///
  /// In en, this message translates to:
  /// **'Your trackers disagree'**
  String get yourTrackersDisagree;

  /// No description provided for @applyingSetsThemAllToTheNumberBelow.
  ///
  /// In en, this message translates to:
  /// **'Applying sets them all to the number below.'**
  String get applyingSetsThemAllToTheNumberBelow;

  /// No description provided for @wrongTitleChangeMatch.
  ///
  /// In en, this message translates to:
  /// **'Wrong title?  Change match'**
  String get wrongTitleChangeMatch;

  /// No description provided for @searchTheCorrectTitle.
  ///
  /// In en, this message translates to:
  /// **'Search the correct title…'**
  String get searchTheCorrectTitle;

  /// No description provided for @noMatchesFound.
  ///
  /// In en, this message translates to:
  /// **'No matches found'**
  String get noMatchesFound;

  /// No description provided for @removeFromMyList.
  ///
  /// In en, this message translates to:
  /// **'Remove from My List'**
  String get removeFromMyList;

  /// No description provided for @details.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get details;

  /// No description provided for @noDescriptionAvailable.
  ///
  /// In en, this message translates to:
  /// **'No description available.'**
  String get noDescriptionAvailable;

  /// No description provided for @playWith.
  ///
  /// In en, this message translates to:
  /// **'Play with…'**
  String get playWith;

  /// No description provided for @playMirror.
  ///
  /// In en, this message translates to:
  /// **'Play mirror'**
  String get playMirror;

  /// No description provided for @chooseLinkFirst.
  ///
  /// In en, this message translates to:
  /// **'Choose link before playing'**
  String get chooseLinkFirst;

  /// No description provided for @chooseLinkFirstSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Show the link list every time you play an episode'**
  String get chooseLinkFirstSubtitle;

  /// No description provided for @chooseTheSourceBeforeItStarts.
  ///
  /// In en, this message translates to:
  /// **'Choose the source before it starts'**
  String get chooseTheSourceBeforeItStarts;

  /// No description provided for @reloadLinks.
  ///
  /// In en, this message translates to:
  /// **'Reload links'**
  String get reloadLinks;

  /// No description provided for @fetchFreshStreamsIfPlaybackKeepsFailing.
  ///
  /// In en, this message translates to:
  /// **'Fetch fresh streams if playback keeps failing'**
  String get fetchFreshStreamsIfPlaybackKeepsFailing;

  /// No description provided for @alsoUpdatesYourConnectedTrackers.
  ///
  /// In en, this message translates to:
  /// **'Also updates your connected trackers'**
  String get alsoUpdatesYourConnectedTrackers;

  /// No description provided for @markThisAndAllAboveAsWatched.
  ///
  /// In en, this message translates to:
  /// **'Mark this and all above as watched'**
  String get markThisAndAllAboveAsWatched;

  /// No description provided for @playThisEpisodeWith.
  ///
  /// In en, this message translates to:
  /// **'Play this episode with'**
  String get playThisEpisodeWith;

  /// No description provided for @builtInPlayer.
  ///
  /// In en, this message translates to:
  /// **'Built-in player'**
  String get builtInPlayer;

  /// No description provided for @mpvPlayer.
  ///
  /// In en, this message translates to:
  /// **'mpv'**
  String get mpvPlayer;

  /// No description provided for @otherApps.
  ///
  /// In en, this message translates to:
  /// **'Other apps'**
  String get otherApps;

  /// No description provided for @seeAll2.
  ///
  /// In en, this message translates to:
  /// **'See All'**
  String get seeAll2;

  /// No description provided for @webView.
  ///
  /// In en, this message translates to:
  /// **'WebView'**
  String get webView;

  /// No description provided for @openInBrowser.
  ///
  /// In en, this message translates to:
  /// **'Open in browser'**
  String get openInBrowser;

  /// No description provided for @markAsRead.
  ///
  /// In en, this message translates to:
  /// **'Mark as read'**
  String get markAsRead;

  /// No description provided for @copyLink.
  ///
  /// In en, this message translates to:
  /// **'Copy link'**
  String get copyLink;

  /// No description provided for @removeTracking.
  ///
  /// In en, this message translates to:
  /// **'Remove tracking'**
  String get removeTracking;

  /// No description provided for @noTrackersConnectedNConnectOneInSettingsConnections.
  ///
  /// In en, this message translates to:
  /// **'No trackers connected.\\nConnect one in Settings → Connections.'**
  String get noTrackersConnectedNConnectOneInSettingsConnections;

  /// No description provided for @syncAllAtOnce.
  ///
  /// In en, this message translates to:
  /// **'Sync all at once'**
  String get syncAllAtOnce;

  /// No description provided for @addTracking.
  ///
  /// In en, this message translates to:
  /// **'Add tracking'**
  String get addTracking;

  /// No description provided for @addToYourList.
  ///
  /// In en, this message translates to:
  /// **'Add to your list'**
  String get addToYourList;

  /// No description provided for @removeFromList.
  ///
  /// In en, this message translates to:
  /// **'Remove from list'**
  String get removeFromList;

  /// No description provided for @customLists.
  ///
  /// In en, this message translates to:
  /// **'Custom lists'**
  String get customLists;

  /// No description provided for @addToSeries.
  ///
  /// In en, this message translates to:
  /// **'Add to series'**
  String get addToSeries;

  /// No description provided for @noSeries.
  ///
  /// In en, this message translates to:
  /// **'No series'**
  String get noSeries;

  /// No description provided for @newSeries.
  ///
  /// In en, this message translates to:
  /// **'New series'**
  String get newSeries;

  /// No description provided for @deleteSeries.
  ///
  /// In en, this message translates to:
  /// **'Delete series'**
  String get deleteSeries;

  /// No description provided for @deleteSeriesConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this series? Your titles stay on My List.'**
  String get deleteSeriesConfirm;

  /// No description provided for @notInAny.
  ///
  /// In en, this message translates to:
  /// **'Not in any'**
  String get notInAny;

  /// No description provided for @status2.
  ///
  /// In en, this message translates to:
  /// **'STATUS'**
  String get status2;

  /// No description provided for @applyChanges.
  ///
  /// In en, this message translates to:
  /// **'Apply changes'**
  String get applyChanges;

  /// No description provided for @navigationBar.
  ///
  /// In en, this message translates to:
  /// **'Navigation bar'**
  String get navigationBar;

  /// No description provided for @navigationBarSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Which tabs show, and their order'**
  String get navigationBarSubtitle;

  /// No description provided for @navDockBehavior.
  ///
  /// In en, this message translates to:
  /// **'Dock behavior'**
  String get navDockBehavior;

  /// No description provided for @keepDockExpanded.
  ///
  /// In en, this message translates to:
  /// **'Keep dock expanded'**
  String get keepDockExpanded;

  /// No description provided for @keepDockExpandedSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Keep the labels visible while scrolling'**
  String get keepDockExpandedSubtitle;

  /// No description provided for @connectedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} connected'**
  String connectedCount(int count);

  /// No description provided for @syncLibraryAlreadySynced.
  ///
  /// In en, this message translates to:
  /// **'Your library is already synced to this account.'**
  String get syncLibraryAlreadySynced;

  /// No description provided for @syncLibraryPushed.
  ///
  /// In en, this message translates to:
  /// **'Synced {history} history + {list} list items to your account.'**
  String syncLibraryPushed(int history, int list);

  /// No description provided for @navTabsOnBar.
  ///
  /// In en, this message translates to:
  /// **'On the bar · {count}/{max}'**
  String navTabsOnBar(int count, int max);

  /// No description provided for @episodeAirsIn.
  ///
  /// In en, this message translates to:
  /// **'Ep {episode} · in {when}'**
  String episodeAirsIn(int episode, String when);

  /// No description provided for @duration.
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get duration;

  /// No description provided for @score.
  ///
  /// In en, this message translates to:
  /// **'Score'**
  String get score;

  /// No description provided for @popularity.
  ///
  /// In en, this message translates to:
  /// **'Popularity'**
  String get popularity;

  /// No description provided for @favourites.
  ///
  /// In en, this message translates to:
  /// **'Favourites'**
  String get favourites;

  /// No description provided for @sourceMaterial.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get sourceMaterial;

  /// No description provided for @country.
  ///
  /// In en, this message translates to:
  /// **'Country'**
  String get country;

  /// No description provided for @aired.
  ///
  /// In en, this message translates to:
  /// **'Aired'**
  String get aired;

  /// No description provided for @nativeTitle.
  ///
  /// In en, this message translates to:
  /// **'Native title'**
  String get nativeTitle;

  /// No description provided for @alsoKnownAs.
  ///
  /// In en, this message translates to:
  /// **'Also known as'**
  String get alsoKnownAs;

  /// No description provided for @tags.
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get tags;

  /// No description provided for @showSpoilerTags.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Show # spoiler tag} other{Show # spoiler tags}}'**
  String showSpoilerTags(int count);

  /// No description provided for @navTabsSwitcher.
  ///
  /// In en, this message translates to:
  /// **'Mode switcher'**
  String get navTabsSwitcher;

  /// No description provided for @navTabsSwitcherWhy.
  ///
  /// In en, this message translates to:
  /// **'Takes the middle slot'**
  String get navTabsSwitcherWhy;

  /// No description provided for @navTabsOpensOn.
  ///
  /// In en, this message translates to:
  /// **'Opens on launch'**
  String get navTabsOpensOn;

  /// No description provided for @navTabsNotShown.
  ///
  /// In en, this message translates to:
  /// **'Not shown'**
  String get navTabsNotShown;

  /// No description provided for @navTabsEveryTabOnBar.
  ///
  /// In en, this message translates to:
  /// **'Every tab is on the bar.'**
  String get navTabsEveryTabOnBar;

  /// No description provided for @searchMovesToHomeInZMode.
  ///
  /// In en, this message translates to:
  /// **'Search moves to the top of Home in Z Mode.'**
  String get searchMovesToHomeInZMode;

  /// No description provided for @navTabsHelp.
  ///
  /// In en, this message translates to:
  /// **'Drag to reorder. {minTabs}–{maxTabs} tabs fit on the bar, with the mode switcher taking the middle slot.\n\nProfile is pinned because it is the only way into Settings — hiding it would leave no way back to this screen. Schedule only appears in Streaming mode; there is no airing schedule to show while you are reading.'**
  String navTabsHelp(int minTabs, int maxTabs);

  /// No description provided for @navTabsStreamingOnly.
  ///
  /// In en, this message translates to:
  /// **'Streaming only'**
  String get navTabsStreamingOnly;

  /// No description provided for @navTabsRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get navTabsRemove;

  /// No description provided for @navTabsKeepMinTabs.
  ///
  /// In en, this message translates to:
  /// **'Keep at least {min} tabs'**
  String navTabsKeepMinTabs(int min);

  /// No description provided for @navTabsAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get navTabsAdd;

  /// No description provided for @navTabsBarFull.
  ///
  /// In en, this message translates to:
  /// **'The bar is full'**
  String get navTabsBarFull;

  /// No description provided for @filterShowResults.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Show # result} other{Show # results}}'**
  String filterShowResults(int count);

  /// No description provided for @addedCloudStreamSourcesCount.
  ///
  /// In en, this message translates to:
  /// **'Added — {count} CloudStream source(s) available'**
  String addedCloudStreamSourcesCount(int count);

  /// No description provided for @failedToAddRepository.
  ///
  /// In en, this message translates to:
  /// **'Failed to add repository: {error}'**
  String failedToAddRepository(String error);

  /// No description provided for @repositoryUrlLabel.
  ///
  /// In en, this message translates to:
  /// **'Repository URL'**
  String get repositoryUrlLabel;

  /// No description provided for @noResultsFor.
  ///
  /// In en, this message translates to:
  /// **'No results for \"{query}\"'**
  String noResultsFor(String query);

  /// No description provided for @yourSavedTitles.
  ///
  /// In en, this message translates to:
  /// **'Your saved titles'**
  String get yourSavedTitles;

  /// No description provided for @myListPlusTrackers.
  ///
  /// In en, this message translates to:
  /// **'My List + {count} {count, plural, one{tracker} other{trackers}}'**
  String myListPlusTrackers(int count);

  /// No description provided for @sort.
  ///
  /// In en, this message translates to:
  /// **'Sort'**
  String get sort;

  /// No description provided for @shuffle.
  ///
  /// In en, this message translates to:
  /// **'Shuffle'**
  String get shuffle;

  /// No description provided for @giveItAName.
  ///
  /// In en, this message translates to:
  /// **'Give it a name'**
  String get giveItAName;

  /// No description provided for @youAlreadyHaveThatOne.
  ///
  /// In en, this message translates to:
  /// **'You already have that one'**
  String get youAlreadyHaveThatOne;

  /// No description provided for @thatNameIsTaken.
  ///
  /// In en, this message translates to:
  /// **'That name is taken'**
  String get thatNameIsTaken;

  /// No description provided for @notConnected.
  ///
  /// In en, this message translates to:
  /// **'Not connected'**
  String get notConnected;

  /// No description provided for @connectedWithViewer.
  ///
  /// In en, this message translates to:
  /// **'Connected · {name}'**
  String connectedWithViewer(String name);

  /// No description provided for @allTypes.
  ///
  /// In en, this message translates to:
  /// **'All types'**
  String get allTypes;

  /// No description provided for @nothingHereInThisFilter.
  ///
  /// In en, this message translates to:
  /// **'Nothing here in this filter'**
  String get nothingHereInThisFilter;

  /// No description provided for @noMangaHereInThisFilter.
  ///
  /// In en, this message translates to:
  /// **'No manga here in this filter'**
  String get noMangaHereInThisFilter;

  /// No description provided for @noNovelsHereInThisFilter.
  ///
  /// In en, this message translates to:
  /// **'No novels here in this filter'**
  String get noNovelsHereInThisFilter;

  /// No description provided for @mangaYouAddAppearHere.
  ///
  /// In en, this message translates to:
  /// **'Manga you add appear here'**
  String get mangaYouAddAppearHere;

  /// No description provided for @novelsYouAddAppearHere.
  ///
  /// In en, this message translates to:
  /// **'Novels you add appear here'**
  String get novelsYouAddAppearHere;

  /// No description provided for @relations.
  ///
  /// In en, this message translates to:
  /// **'Relations'**
  String get relations;

  /// No description provided for @overview.
  ///
  /// In en, this message translates to:
  /// **'Overview'**
  String get overview;

  /// No description provided for @director.
  ///
  /// In en, this message translates to:
  /// **'Director'**
  String get director;

  /// No description provided for @writer.
  ///
  /// In en, this message translates to:
  /// **'Writer'**
  String get writer;

  /// No description provided for @characters.
  ///
  /// In en, this message translates to:
  /// **'Characters'**
  String get characters;

  /// No description provided for @noCastInformation.
  ///
  /// In en, this message translates to:
  /// **'No cast information'**
  String get noCastInformation;

  /// No description provided for @noRelatedTitles.
  ///
  /// In en, this message translates to:
  /// **'No related titles'**
  String get noRelatedTitles;

  /// No description provided for @markedAsWatched.
  ///
  /// In en, this message translates to:
  /// **'Marked as watched'**
  String get markedAsWatched;

  /// No description provided for @markedUnwatched.
  ///
  /// In en, this message translates to:
  /// **'Marked unwatched'**
  String get markedUnwatched;

  /// No description provided for @markedEpisodesAsWatched.
  ///
  /// In en, this message translates to:
  /// **'Marked {count} episodes as watched'**
  String markedEpisodesAsWatched(int count);

  /// No description provided for @openInBrowserSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Read this chapter on the source\'s own site'**
  String get openInBrowserSubtitle;

  /// No description provided for @readingSettings.
  ///
  /// In en, this message translates to:
  /// **'Reading settings'**
  String get readingSettings;

  /// No description provided for @markedAsRead.
  ///
  /// In en, this message translates to:
  /// **'Marked as read'**
  String get markedAsRead;

  /// No description provided for @markedUnread.
  ///
  /// In en, this message translates to:
  /// **'Marked unread'**
  String get markedUnread;

  /// No description provided for @markedChaptersAsRead.
  ///
  /// In en, this message translates to:
  /// **'Marked {count} chapters as read'**
  String markedChaptersAsRead(int count);

  /// No description provided for @downloadChaptersQuestion.
  ///
  /// In en, this message translates to:
  /// **'Download {count} chapters?'**
  String downloadChaptersQuestion(int count);

  /// No description provided for @cachedSourceJsFiles.
  ///
  /// In en, this message translates to:
  /// **'Cached source .js files'**
  String get cachedSourceJsFiles;

  /// No description provided for @disconnectTrackerQuestion.
  ///
  /// In en, this message translates to:
  /// **'Disconnect {name}?'**
  String disconnectTrackerQuestion(String name);

  /// No description provided for @trackerDisconnectBody.
  ///
  /// In en, this message translates to:
  /// **'Auto-sync will stop. Your {name} account is not changed — you can reconnect anytime.'**
  String trackerDisconnectBody(String name);

  /// No description provided for @connectedAs.
  ///
  /// In en, this message translates to:
  /// **'Connected as {name}'**
  String connectedAs(String name);

  /// No description provided for @trackerConnectionCanceled.
  ///
  /// In en, this message translates to:
  /// **'{name} connection canceled'**
  String trackerConnectionCanceled(String name);

  /// No description provided for @connectTracker.
  ///
  /// In en, this message translates to:
  /// **'Connect {name}'**
  String connectTracker(String name);

  /// No description provided for @connectingEllipsis.
  ///
  /// In en, this message translates to:
  /// **'Connecting…'**
  String get connectingEllipsis;

  /// No description provided for @updateTrackerAsYouWatch.
  ///
  /// In en, this message translates to:
  /// **'Update {name} as you watch'**
  String updateTrackerAsYouWatch(String name);

  /// No description provided for @findingTitle.
  ///
  /// In en, this message translates to:
  /// **'Finding \"{title}\"…'**
  String findingTitle(String title);

  /// No description provided for @titleIsntOnThisSource.
  ///
  /// In en, this message translates to:
  /// **'\"{title}\" isn\'t on this source'**
  String titleIsntOnThisSource(String title);

  /// No description provided for @couldntOpenTitle.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open \"{title}\"'**
  String couldntOpenTitle(String title);

  /// No description provided for @noWebPageForThisSource.
  ///
  /// In en, this message translates to:
  /// **'No web page for this source'**
  String get noWebPageForThisSource;

  /// No description provided for @couldNotOpenSourceSite.
  ///
  /// In en, this message translates to:
  /// **'Could not open the source site'**
  String get couldNotOpenSourceSite;

  /// No description provided for @notificationsOffFor.
  ///
  /// In en, this message translates to:
  /// **'Notifications off for \"{title}\"'**
  String notificationsOffFor(String title);

  /// No description provided for @youllBeNotifiedOfNewEpisodesFor.
  ///
  /// In en, this message translates to:
  /// **'You\'ll be notified of new episodes of \"{title}\"'**
  String youllBeNotifiedOfNewEpisodesFor(String title);

  /// No description provided for @youllBeNotifiedOfNewChaptersFor.
  ///
  /// In en, this message translates to:
  /// **'You\'ll be notified of new chapters of \"{title}\"'**
  String youllBeNotifiedOfNewChaptersFor(String title);

  /// No description provided for @external.
  ///
  /// In en, this message translates to:
  /// **'External'**
  String get external;

  /// No description provided for @episodeLabel.
  ///
  /// In en, this message translates to:
  /// **'Episode {number}'**
  String episodeLabel(int number);

  /// No description provided for @downloadSeasonEpisode.
  ///
  /// In en, this message translates to:
  /// **'Download S{season}:E{episode}'**
  String downloadSeasonEpisode(int season, int episode);

  /// No description provided for @downloadEpisodeLabel.
  ///
  /// In en, this message translates to:
  /// **'Download E{episode}'**
  String downloadEpisodeLabel(int episode);

  /// No description provided for @continueLabel.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get continueLabel;

  /// No description provided for @continueEpisode.
  ///
  /// In en, this message translates to:
  /// **'Continue E{episode}'**
  String continueEpisode(int episode);

  /// No description provided for @noEpisodesToDownload.
  ///
  /// In en, this message translates to:
  /// **'No episodes to download'**
  String get noEpisodesToDownload;

  /// No description provided for @addedToDownloads.
  ///
  /// In en, this message translates to:
  /// **'Added to downloads'**
  String get addedToDownloads;

  /// No description provided for @downloadingNEpisodes.
  ///
  /// In en, this message translates to:
  /// **'Downloading {count} episodes'**
  String downloadingNEpisodes(int count);

  /// No description provided for @addToMyList.
  ///
  /// In en, this message translates to:
  /// **'Add to My List'**
  String get addToMyList;

  /// No description provided for @notifyOnNewChapters.
  ///
  /// In en, this message translates to:
  /// **'Notify on new chapters'**
  String get notifyOnNewChapters;

  /// No description provided for @notifyOnNewEpisodes.
  ///
  /// In en, this message translates to:
  /// **'Notify on new episodes'**
  String get notifyOnNewEpisodes;

  /// No description provided for @allowNotificationsForAlerts.
  ///
  /// In en, this message translates to:
  /// **'Allow notifications in Android settings to receive alerts.'**
  String get allowNotificationsForAlerts;

  /// No description provided for @syncStatusScoreProgress.
  ///
  /// In en, this message translates to:
  /// **'Sync status, score & progress'**
  String get syncStatusScoreProgress;

  /// No description provided for @seasonCount.
  ///
  /// In en, this message translates to:
  /// **'{count} Seasons'**
  String seasonCount(int count);

  /// No description provided for @episodeCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{1 Episode} other{{count} Episodes}}'**
  String episodeCount(int count);

  /// No description provided for @chapterCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{1 Chapter} other{{count} Chapters}}'**
  String chapterCount(int count);

  /// No description provided for @thisSourceNeedsSpecialHeadersUsingBuiltIn.
  ///
  /// In en, this message translates to:
  /// **'This source needs special headers your external player can\'t send — using the built-in player.'**
  String get thisSourceNeedsSpecialHeadersUsingBuiltIn;

  /// No description provided for @timerMinutes.
  ///
  /// In en, this message translates to:
  /// **'{count} minutes'**
  String timerMinutes(int count);

  /// No description provided for @couldNotLoadSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Could not load subtitle: {error}'**
  String couldNotLoadSubtitle(String error);

  /// No description provided for @speed.
  ///
  /// In en, this message translates to:
  /// **'Speed'**
  String get speed;

  /// No description provided for @styledSubtitlesLibassSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Real .ass styling — signs, karaoke. Reopen episode to apply.'**
  String get styledSubtitlesLibassSubtitle;

  /// No description provided for @couldntDownloadFile.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t download {file}'**
  String couldntDownloadFile(String file);

  /// No description provided for @audioNormalizationSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Evens out the volume — boosts quiet dialogue, tames loud scenes'**
  String get audioNormalizationSubtitle;

  /// No description provided for @playbackSpeed.
  ///
  /// In en, this message translates to:
  /// **'Playback Speed'**
  String get playbackSpeed;

  /// No description provided for @quality.
  ///
  /// In en, this message translates to:
  /// **'Quality'**
  String get quality;

  /// No description provided for @sources.
  ///
  /// In en, this message translates to:
  /// **'Sources'**
  String get sources;

  /// No description provided for @normalSpeed.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get normalSpeed;

  /// No description provided for @subtitles.
  ///
  /// In en, this message translates to:
  /// **'Subtitles'**
  String get subtitles;

  /// No description provided for @preferredLanguageColon.
  ///
  /// In en, this message translates to:
  /// **'Preferred language: {name}'**
  String preferredLanguageColon(String name);

  /// No description provided for @nextCount.
  ///
  /// In en, this message translates to:
  /// **'Next {count}'**
  String nextCount(int count);

  /// No description provided for @allCount.
  ///
  /// In en, this message translates to:
  /// **'All {count}'**
  String allCount(int count);

  /// No description provided for @notSavedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} not saved'**
  String notSavedCount(int count);

  /// No description provided for @airsIn.
  ///
  /// In en, this message translates to:
  /// **'airs in '**
  String get airsIn;

  /// No description provided for @selectAll.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get selectAll;

  /// No description provided for @best.
  ///
  /// In en, this message translates to:
  /// **'Best'**
  String get best;

  /// No description provided for @direct.
  ///
  /// In en, this message translates to:
  /// **'Direct'**
  String get direct;

  /// No description provided for @hls.
  ///
  /// In en, this message translates to:
  /// **'HLS'**
  String get hls;

  /// No description provided for @serverWithHost.
  ///
  /// In en, this message translates to:
  /// **'Server {number} · {host}'**
  String serverWithHost(int number, String host);

  /// No description provided for @serverNumber.
  ///
  /// In en, this message translates to:
  /// **'Server {number}'**
  String serverNumber(int number);

  /// No description provided for @downloadCountEpisodes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Download 1 episode} other{Download {count} episodes}}'**
  String downloadCountEpisodes(int count);

  /// No description provided for @downloadSizeEstimate.
  ///
  /// In en, this message translates to:
  /// **'{perEpisode} / episode · {total} total'**
  String downloadSizeEstimate(String perEpisode, String total);

  /// No description provided for @storageLowTitle.
  ///
  /// In en, this message translates to:
  /// **'Not enough space?'**
  String get storageLowTitle;

  /// No description provided for @storageLowBody.
  ///
  /// In en, this message translates to:
  /// **'This needs about {need} but only {free} is free. Download anyway?'**
  String storageLowBody(String need, String free);

  /// No description provided for @downloadAnyway.
  ///
  /// In en, this message translates to:
  /// **'Download anyway'**
  String get downloadAnyway;

  /// No description provided for @chapterOneAtATimeWarning.
  ///
  /// In en, this message translates to:
  /// **'This runs one chapter at a time and can take a long while. You can stop it from Downloads.'**
  String get chapterOneAtATimeWarning;

  /// No description provided for @queuedChapters.
  ///
  /// In en, this message translates to:
  /// **'Queued {count, plural, one{1 chapter} other{{count} chapters}}'**
  String queuedChapters(int count);

  /// No description provided for @seasonNumber.
  ///
  /// In en, this message translates to:
  /// **'Season {number}'**
  String seasonNumber(int number);

  /// No description provided for @listView.
  ///
  /// In en, this message translates to:
  /// **'List view'**
  String get listView;

  /// No description provided for @gridView.
  ///
  /// In en, this message translates to:
  /// **'Grid view'**
  String get gridView;

  /// No description provided for @refreshingChapters.
  ///
  /// In en, this message translates to:
  /// **'Refreshing chapters…'**
  String get refreshingChapters;

  /// No description provided for @refreshingEpisodes.
  ///
  /// In en, this message translates to:
  /// **'Refreshing episodes…'**
  String get refreshingEpisodes;

  /// No description provided for @chapterLabel.
  ///
  /// In en, this message translates to:
  /// **'Chapter {number}'**
  String chapterLabel(int number);

  /// No description provided for @continueBadge.
  ///
  /// In en, this message translates to:
  /// **'CONTINUE'**
  String get continueBadge;

  /// No description provided for @fillerBadge.
  ///
  /// In en, this message translates to:
  /// **'FILLER'**
  String get fillerBadge;

  /// No description provided for @downloadUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Download unsupported'**
  String get downloadUnsupported;

  /// No description provided for @retryDownload.
  ///
  /// In en, this message translates to:
  /// **'Retry download'**
  String get retryDownload;

  /// No description provided for @downloadEpisode.
  ///
  /// In en, this message translates to:
  /// **'Download episode'**
  String get downloadEpisode;

  /// No description provided for @pauseDownload.
  ///
  /// In en, this message translates to:
  /// **'Pause download'**
  String get pauseDownload;

  /// No description provided for @fromEpisode.
  ///
  /// In en, this message translates to:
  /// **'From E{episode}'**
  String fromEpisode(int episode);

  /// No description provided for @episodeWithTitle.
  ///
  /// In en, this message translates to:
  /// **'E{number}  ·  {title}'**
  String episodeWithTitle(int number, String title);

  /// No description provided for @episodeNumberShort.
  ///
  /// In en, this message translates to:
  /// **'E{number}'**
  String episodeNumberShort(int number);

  /// No description provided for @episodeRange.
  ///
  /// In en, this message translates to:
  /// **'E{first} – E{last}'**
  String episodeRange(int first, int last);

  /// No description provided for @episodeSemanticWithTitle.
  ///
  /// In en, this message translates to:
  /// **'Episode {number}, {title}'**
  String episodeSemanticWithTitle(int number, String title);

  /// No description provided for @searchColon.
  ///
  /// In en, this message translates to:
  /// **'Search: {query}'**
  String searchColon(String query);

  /// No description provided for @decoderColon.
  ///
  /// In en, this message translates to:
  /// **'Decoder · {label}'**
  String decoderColon(String label);

  /// No description provided for @megaSkipDuration.
  ///
  /// In en, this message translates to:
  /// **'MegaSkip duration'**
  String get megaSkipDuration;

  /// No description provided for @settingsTooltip.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTooltip;

  /// No description provided for @episodeCountWithRange.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{1 episode} other{{count} episodes}} · {range}'**
  String episodeCountWithRange(int count, String range);

  /// No description provided for @sourceTimedOut.
  ///
  /// In en, this message translates to:
  /// **'Timed out'**
  String get sourceTimedOut;

  /// No description provided for @blockedByTheSite.
  ///
  /// In en, this message translates to:
  /// **'Blocked by the site'**
  String get blockedByTheSite;

  /// No description provided for @sourceCouldntBeReached.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t be reached'**
  String get sourceCouldntBeReached;

  /// No description provided for @thatSourceCouldNotBeReached.
  ///
  /// In en, this message translates to:
  /// **'That source could not be reached'**
  String get thatSourceCouldNotBeReached;

  /// No description provided for @noSourceCouldBeReached.
  ///
  /// In en, this message translates to:
  /// **'No source could be reached'**
  String get noSourceCouldBeReached;

  /// No description provided for @andNMore.
  ///
  /// In en, this message translates to:
  /// **'and {count} more'**
  String andNMore(int count);

  /// No description provided for @tryClearingYourFiltersOrSearchDifferentTitle.
  ///
  /// In en, this message translates to:
  /// **'Try clearing your filters or searching a different title.'**
  String get tryClearingYourFiltersOrSearchDifferentTitle;

  /// No description provided for @noModeSourcesYet.
  ///
  /// In en, this message translates to:
  /// **'No {mode} sources yet'**
  String noModeSourcesYet(String mode);

  /// No description provided for @browseRepositories.
  ///
  /// In en, this message translates to:
  /// **'Browse repositories'**
  String get browseRepositories;

  /// No description provided for @filteredSource.
  ///
  /// In en, this message translates to:
  /// **'Filtered · {source}'**
  String filteredSource(String source);

  /// No description provided for @turnAllOn.
  ///
  /// In en, this message translates to:
  /// **'Turn all on'**
  String get turnAllOn;

  /// No description provided for @sortUpper.
  ///
  /// In en, this message translates to:
  /// **'SORT'**
  String get sortUpper;

  /// No description provided for @typeUpper.
  ///
  /// In en, this message translates to:
  /// **'TYPE'**
  String get typeUpper;

  /// No description provided for @audioUpper.
  ///
  /// In en, this message translates to:
  /// **'AUDIO'**
  String get audioUpper;

  /// No description provided for @genreUpper.
  ///
  /// In en, this message translates to:
  /// **'GENRE'**
  String get genreUpper;

  /// No description provided for @searchGroupMyLibrary.
  ///
  /// In en, this message translates to:
  /// **'My library'**
  String get searchGroupMyLibrary;

  /// No description provided for @searchGroupOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get searchGroupOffline;

  /// No description provided for @genreMatchAny.
  ///
  /// In en, this message translates to:
  /// **'Any of these'**
  String get genreMatchAny;

  /// No description provided for @genreMatchAll.
  ///
  /// In en, this message translates to:
  /// **'All of these'**
  String get genreMatchAll;

  /// No description provided for @filterPresets.
  ///
  /// In en, this message translates to:
  /// **'Presets'**
  String get filterPresets;

  /// No description provided for @saveFilterPreset.
  ///
  /// In en, this message translates to:
  /// **'Save preset'**
  String get saveFilterPreset;

  /// No description provided for @presetName.
  ///
  /// In en, this message translates to:
  /// **'Preset name'**
  String get presetName;

  /// No description provided for @movieLabel.
  ///
  /// In en, this message translates to:
  /// **'Movie'**
  String get movieLabel;

  /// No description provided for @speakTheTitle.
  ///
  /// In en, this message translates to:
  /// **'Speak the title'**
  String get speakTheTitle;

  /// No description provided for @signedIn.
  ///
  /// In en, this message translates to:
  /// **'Signed in'**
  String get signedIn;

  /// No description provided for @syncYourListNav.
  ///
  /// In en, this message translates to:
  /// **'Sync your list'**
  String get syncYourListNav;

  /// No description provided for @sourceNavLabel.
  ///
  /// In en, this message translates to:
  /// **'SOURCE'**
  String get sourceNavLabel;

  /// No description provided for @activeSourceHint.
  ///
  /// In en, this message translates to:
  /// **'current'**
  String get activeSourceHint;

  /// No description provided for @clearKindHistoryTitle.
  ///
  /// In en, this message translates to:
  /// **'Clear {kind} history?'**
  String clearKindHistoryTitle(String kind);

  /// No description provided for @clearKindHistoryBody.
  ///
  /// In en, this message translates to:
  /// **'This removes every {noun} from your {kind} history. Your other history, list and downloads are untouched.'**
  String clearKindHistoryBody(String noun, String kind);

  /// No description provided for @showsYouWatchWillAppearHere.
  ///
  /// In en, this message translates to:
  /// **'Shows you watch will appear here so you can pick up where you left off.'**
  String get showsYouWatchWillAppearHere;

  /// No description provided for @mangaYouReadWillAppearHere.
  ///
  /// In en, this message translates to:
  /// **'Manga you read will appear here so you can pick up where you left off.'**
  String get mangaYouReadWillAppearHere;

  /// No description provided for @novelsYouReadWillAppearHere.
  ///
  /// In en, this message translates to:
  /// **'Novels you read will appear here so you can pick up where you left off.'**
  String get novelsYouReadWillAppearHere;

  /// No description provided for @episodeWatchedPct.
  ///
  /// In en, this message translates to:
  /// **'Episode {number} · {percent}% watched'**
  String episodeWatchedPct(int number, int percent);

  /// No description provided for @percentWatched.
  ///
  /// In en, this message translates to:
  /// **'{percent}% watched'**
  String percentWatched(int percent);

  /// No description provided for @addSourceFromProvidersHint.
  ///
  /// In en, this message translates to:
  /// **'Add a source from Providers and your {content} will show up here.'**
  String addSourceFromProvidersHint(String content);

  /// No description provided for @continueDotEpisode.
  ///
  /// In en, this message translates to:
  /// **'Continue · E{episode}'**
  String continueDotEpisode(int episode);

  /// No description provided for @sourceNameItemCount.
  ///
  /// In en, this message translates to:
  /// **'{name}  ·  {count}'**
  String sourceNameItemCount(String name, int count);

  /// No description provided for @sourceCountBadge.
  ///
  /// In en, this message translates to:
  /// **'{sourceName} {count}'**
  String sourceCountBadge(String sourceName, int count);

  /// No description provided for @logOutQuestion.
  ///
  /// In en, this message translates to:
  /// **'Log out?'**
  String get logOutQuestion;

  /// No description provided for @contentShows.
  ///
  /// In en, this message translates to:
  /// **'shows'**
  String get contentShows;

  /// No description provided for @contentManga.
  ///
  /// In en, this message translates to:
  /// **'manga'**
  String get contentManga;

  /// No description provided for @contentNovels.
  ///
  /// In en, this message translates to:
  /// **'novels'**
  String get contentNovels;

  /// No description provided for @historyKindWatch.
  ///
  /// In en, this message translates to:
  /// **'watch'**
  String get historyKindWatch;

  /// No description provided for @historyKindManga.
  ///
  /// In en, this message translates to:
  /// **'manga'**
  String get historyKindManga;

  /// No description provided for @historyKindNovel.
  ///
  /// In en, this message translates to:
  /// **'novel'**
  String get historyKindNovel;

  /// No description provided for @historyNounShow.
  ///
  /// In en, this message translates to:
  /// **'show'**
  String get historyNounShow;

  /// No description provided for @historyNounMangaItem.
  ///
  /// In en, this message translates to:
  /// **'manga'**
  String get historyNounMangaItem;

  /// No description provided for @historyNounNovelItem.
  ///
  /// In en, this message translates to:
  /// **'novel'**
  String get historyNounNovelItem;

  /// No description provided for @qualityAndAudio.
  ///
  /// In en, this message translates to:
  /// **'Quality & audio'**
  String get qualityAndAudio;

  /// No description provided for @sectionPlayer.
  ///
  /// In en, this message translates to:
  /// **'Player'**
  String get sectionPlayer;

  /// No description provided for @sectionGestures.
  ///
  /// In en, this message translates to:
  /// **'Gestures'**
  String get sectionGestures;

  /// No description provided for @sectionCache.
  ///
  /// In en, this message translates to:
  /// **'Cache'**
  String get sectionCache;

  /// No description provided for @gestures.
  ///
  /// In en, this message translates to:
  /// **'Gestures'**
  String get gestures;

  /// No description provided for @cache.
  ///
  /// In en, this message translates to:
  /// **'Cache'**
  String get cache;

  /// No description provided for @social.
  ///
  /// In en, this message translates to:
  /// **'Social'**
  String get social;

  /// No description provided for @appSection.
  ///
  /// In en, this message translates to:
  /// **'App'**
  String get appSection;

  /// No description provided for @team.
  ///
  /// In en, this message translates to:
  /// **'Team'**
  String get team;

  /// No description provided for @communityContributors.
  ///
  /// In en, this message translates to:
  /// **'Community Contributors'**
  String get communityContributors;

  /// No description provided for @accentColour.
  ///
  /// In en, this message translates to:
  /// **'Accent colour'**
  String get accentColour;

  /// No description provided for @display.
  ///
  /// In en, this message translates to:
  /// **'Display'**
  String get display;

  /// No description provided for @appIcon.
  ///
  /// In en, this message translates to:
  /// **'App icon'**
  String get appIcon;

  /// No description provided for @splashStyle.
  ///
  /// In en, this message translates to:
  /// **'Splash'**
  String get splashStyle;

  /// No description provided for @splashStyleBlurb.
  ///
  /// In en, this message translates to:
  /// **'What plays while the app starts up.'**
  String get splashStyleBlurb;

  /// No description provided for @currentLocation.
  ///
  /// In en, this message translates to:
  /// **'Current location'**
  String get currentLocation;

  /// No description provided for @availableDrives.
  ///
  /// In en, this message translates to:
  /// **'Available drives'**
  String get availableDrives;

  /// No description provided for @dataSection.
  ///
  /// In en, this message translates to:
  /// **'Data'**
  String get dataSection;

  /// No description provided for @modeLabel.
  ///
  /// In en, this message translates to:
  /// **'Mode'**
  String get modeLabel;

  /// No description provided for @tapAZoneToChangeIt.
  ///
  /// In en, this message translates to:
  /// **'Tap a zone to change it'**
  String get tapAZoneToChangeIt;

  /// No description provided for @supportTitle.
  ///
  /// In en, this message translates to:
  /// **'Support'**
  String get supportTitle;

  /// No description provided for @enjoyingApp.
  ///
  /// In en, this message translates to:
  /// **'Enjoying {appName}?'**
  String enjoyingApp(String appName);

  /// No description provided for @donateBlurb.
  ///
  /// In en, this message translates to:
  /// **'{appName} is free and ad-free. If it\'s earned a spot on your home screen, a small tip keeps it growing — new features, fixes and faster updates. Every bit genuinely helps. Thank you! ♥'**
  String donateBlurb(String appName);

  /// No description provided for @upiIdCopied.
  ///
  /// In en, this message translates to:
  /// **'UPI ID copied'**
  String get upiIdCopied;

  /// No description provided for @upiIndia.
  ///
  /// In en, this message translates to:
  /// **'UPI · India'**
  String get upiIndia;

  /// No description provided for @askBeforeJumpingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Opening something other than where you left off offers to look without moving your progress'**
  String get askBeforeJumpingSubtitle;

  /// No description provided for @autoTrackSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Update AniList, MyAnimeList and Simkl as you watch. Off still lets you track a title by hand'**
  String get autoTrackSubtitle;

  /// No description provided for @closeConfirmationAsk.
  ///
  /// In en, this message translates to:
  /// **'Ask before leaving the player'**
  String get closeConfirmationAsk;

  /// No description provided for @closeConfirmationDirect.
  ///
  /// In en, this message translates to:
  /// **'Exit immediately'**
  String get closeConfirmationDirect;

  /// No description provided for @closeConfirmationDoubleBack.
  ///
  /// In en, this message translates to:
  /// **'Press back twice to exit'**
  String get closeConfirmationDoubleBack;

  /// No description provided for @autoSkipFillerSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Jump past filler when going to the next episode (anime only)'**
  String get autoSkipFillerSubtitle;

  /// No description provided for @playTrailersInHDSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Up to 1080p when available — falls back to standard if not. Uses more data'**
  String get playTrailersInHDSubtitle;

  /// No description provided for @nativeTvPlayerSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Recommended. Turn off only if you prefer the old player'**
  String get nativeTvPlayerSubtitle;

  /// No description provided for @softwareAudioSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Turn on only if Dolby/DTS audio is silent — may be unstable on some TVs'**
  String get softwareAudioSubtitle;

  /// No description provided for @playerInfoOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get playerInfoOff;

  /// No description provided for @playerInfoFieldsCount.
  ///
  /// In en, this message translates to:
  /// **'{count} fields (ⓘ button)'**
  String playerInfoFieldsCount(int count);

  /// No description provided for @downloadingPercent.
  ///
  /// In en, this message translates to:
  /// **'Downloading… {percent}%'**
  String downloadingPercent(int percent);

  /// No description provided for @tapToDownloadShaders.
  ///
  /// In en, this message translates to:
  /// **'Tap to download shaders (~0.8 MB)'**
  String get tapToDownloadShaders;

  /// No description provided for @noOtherVideoAppsFound.
  ///
  /// In en, this message translates to:
  /// **'No other video apps found. Install MX Player, VLC, mpv, Just Player or Next Player.'**
  String get noOtherVideoAppsFound;

  /// No description provided for @externalApp.
  ///
  /// In en, this message translates to:
  /// **'External app'**
  String get externalApp;

  /// No description provided for @noSubsResumeSuffix.
  ///
  /// In en, this message translates to:
  /// **' ·  no subs/resume'**
  String get noSubsResumeSuffix;

  /// No description provided for @pickWhatShowsOverVideo.
  ///
  /// In en, this message translates to:
  /// **'Pick what shows over the video (appears with the controls). Like YouTube\'s \"Stats for nerds\".'**
  String get pickWhatShowsOverVideo;

  /// No description provided for @styledSubtitlesLibassSubtitlePlayback.
  ///
  /// In en, this message translates to:
  /// **'Real .ass styling — fonts, positions, karaoke, signs. Only mpv renders it fully; the Android player uses your style settings instead.'**
  String get styledSubtitlesLibassSubtitlePlayback;

  /// No description provided for @subtitleStyleSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Font, colour, outline, opacity, size, position — with live preview'**
  String get subtitleStyleSubtitle;

  /// No description provided for @keySavedOnlineSearchEnabled.
  ///
  /// In en, this message translates to:
  /// **'Key saved — online search enabled'**
  String get keySavedOnlineSearchEnabled;

  /// No description provided for @incognitoModeBlurb.
  ///
  /// In en, this message translates to:
  /// **'While on, searches, watch history, tracker scrobbling and Discord presence are paused — nothing is recorded until you turn it off.'**
  String get incognitoModeBlurb;

  /// No description provided for @enableNsfwSourcesBody.
  ///
  /// In en, this message translates to:
  /// **'This shows sources marked 18+ in the source list and switcher. Only turn this on if you want adult content.'**
  String get enableNsfwSourcesBody;

  /// No description provided for @showNsfwAniyomiSourcesBody.
  ///
  /// In en, this message translates to:
  /// **'This shows Aniyomi extensions flagged as 18+ in the source list and switcher. Only turn this on if you want adult content.'**
  String get showNsfwAniyomiSourcesBody;

  /// No description provided for @sourcesMarked18Hidden.
  ///
  /// In en, this message translates to:
  /// **'Sources marked 18+ stay hidden from the source list and switcher unless this is on.'**
  String get sourcesMarked18Hidden;

  /// No description provided for @syncProgressAsYouWatch.
  ///
  /// In en, this message translates to:
  /// **'Sync progress as you watch'**
  String get syncProgressAsYouWatch;

  /// No description provided for @connectionsBlurb.
  ///
  /// In en, this message translates to:
  /// **'Sync watch progress and list status to your accounts. Anime syncs to all three; movies and series sync to Simkl.'**
  String get connectionsBlurb;

  /// No description provided for @connectDiscord.
  ///
  /// In en, this message translates to:
  /// **'Connect Discord'**
  String get connectDiscord;

  /// No description provided for @signInSoYourStatusCanShow.
  ///
  /// In en, this message translates to:
  /// **'Sign in so your status can show on your profile'**
  String get signInSoYourStatusCanShow;

  /// No description provided for @disconnectDiscordBody.
  ///
  /// In en, this message translates to:
  /// **'Rich Presence stops and your token is removed from this device. Your Discord account is not changed — you can reconnect anytime.'**
  String get disconnectDiscordBody;

  /// No description provided for @discordPresenceBlurb.
  ///
  /// In en, this message translates to:
  /// **'Shows \"Watching <title> • Episode N\" (and what you\'re browsing) on your Discord profile while the app is open. Uses your Discord login, stored only on this device. Turn off anytime.'**
  String get discordPresenceBlurb;

  /// No description provided for @github.
  ///
  /// In en, this message translates to:
  /// **'GitHub'**
  String get github;

  /// No description provided for @telegram.
  ///
  /// In en, this message translates to:
  /// **'Telegram'**
  String get telegram;

  /// No description provided for @accentColourBlurb.
  ///
  /// In en, this message translates to:
  /// **'The highlight colour used across buttons, chips, progress and selected items.'**
  String get accentColourBlurb;

  /// No description provided for @appIconBlurb.
  ///
  /// In en, this message translates to:
  /// **'The icon on your home screen. Hutatsu closes when you change it — Android has to swap the launcher entry.'**
  String get appIconBlurb;

  /// No description provided for @useTheIcon.
  ///
  /// In en, this message translates to:
  /// **'Use the {label} icon?'**
  String useTheIcon(String label);

  /// No description provided for @useTheIconBody.
  ///
  /// In en, this message translates to:
  /// **'Hutatsu will close so Android can apply the new icon. Open it again from your home screen afterwards.\n\nIf you have Hutatsu in a folder or dock, you may need to add it again.'**
  String get useTheIconBody;

  /// No description provided for @animRise.
  ///
  /// In en, this message translates to:
  /// **'Rise'**
  String get animRise;

  /// No description provided for @animRiseDesc.
  ///
  /// In en, this message translates to:
  /// **'Lifts and fades in'**
  String get animRiseDesc;

  /// No description provided for @animFade.
  ///
  /// In en, this message translates to:
  /// **'Fade'**
  String get animFade;

  /// No description provided for @animFadeDesc.
  ///
  /// In en, this message translates to:
  /// **'Fades in, no movement'**
  String get animFadeDesc;

  /// No description provided for @animZoom.
  ///
  /// In en, this message translates to:
  /// **'Zoom'**
  String get animZoom;

  /// No description provided for @animZoomDesc.
  ///
  /// In en, this message translates to:
  /// **'Scales up as it appears'**
  String get animZoomDesc;

  /// No description provided for @usedInVerticalMode.
  ///
  /// In en, this message translates to:
  /// **'Used in vertical mode, where the chapter is one continuous strip.'**
  String get usedInVerticalMode;

  /// No description provided for @usedWhenPagesTurn.
  ///
  /// In en, this message translates to:
  /// **'Used when pages turn left and right. In right-to-left mode the two paging zones swap over.'**
  String get usedWhenPagesTurn;

  /// No description provided for @openPullRequestOnGitHub.
  ///
  /// In en, this message translates to:
  /// **'Open a pull request on GitHub and your name shows up here automatically.'**
  String get openPullRequestOnGitHub;

  /// No description provided for @onThisDevice.
  ///
  /// In en, this message translates to:
  /// **'On this device'**
  String get onThisDevice;

  /// No description provided for @newDownloadsSaveHere.
  ///
  /// In en, this message translates to:
  /// **'New downloads save here. Downloads that already finished stay where they were.'**
  String get newDownloadsSaveHere;

  /// No description provided for @torrentsOffWifiBlurb.
  ///
  /// In en, this message translates to:
  /// **'Off = torrents only run on Wi-Fi (saves mobile data). Streaming a torrent uses a lot of data.'**
  String get torrentsOffWifiBlurb;

  /// No description provided for @everyControlIsOnABar.
  ///
  /// In en, this message translates to:
  /// **'Every control is on a bar.'**
  String get everyControlIsOnABar;

  /// No description provided for @nothingHereMoveControl.
  ///
  /// In en, this message translates to:
  /// **'Nothing here — move a control across with Move.'**
  String get nothingHereMoveControl;

  /// No description provided for @playerControlsHelp.
  ///
  /// In en, this message translates to:
  /// **'Drag to reorder within a bar. Use Move to send a control somewhere else. Hidden controls are still available in the ⋮ More menu inside the player.\n\nBack, Lock and Settings are fixed in the top bar, and the show title shares that row — the more you put up there, the less room the title has.'**
  String get playerControlsHelp;

  /// No description provided for @topBarFull.
  ///
  /// In en, this message translates to:
  /// **'{label} (full)'**
  String topBarFull(String label);

  /// No description provided for @apiKeyLabel.
  ///
  /// In en, this message translates to:
  /// **'API key'**
  String get apiKeyLabel;

  /// No description provided for @secondsShort.
  ///
  /// In en, this message translates to:
  /// **'{count}s'**
  String secondsShort(int count);

  /// No description provided for @gotIt.
  ///
  /// In en, this message translates to:
  /// **'Got it'**
  String get gotIt;

  /// No description provided for @signInToAction.
  ///
  /// In en, this message translates to:
  /// **'Sign in to {action}'**
  String signInToAction(String action);

  /// No description provided for @cloudBackupFailed.
  ///
  /// In en, this message translates to:
  /// **'Cloud backup failed. Check you\'re online — if it keeps failing, the cloud backup store may not be set up yet.'**
  String get cloudBackupFailed;

  /// No description provided for @restoreFailed.
  ///
  /// In en, this message translates to:
  /// **'Restore failed: {error}'**
  String restoreFailed(String error);

  /// No description provided for @noBackupFilesOnDevice.
  ///
  /// In en, this message translates to:
  /// **'No backup files found on this device. Save one first, or use \"Restore from cloud\".'**
  String get noBackupFilesOnDevice;

  /// No description provided for @backupScreenBlurb.
  ///
  /// In en, this message translates to:
  /// **'Save your sources, list and settings — to a file on your device or to your Hutatsu account. Restoring only adds things back; it never deletes what you already have.'**
  String get backupScreenBlurb;

  /// No description provided for @includeInTheBackup.
  ///
  /// In en, this message translates to:
  /// **'Include in the backup'**
  String get includeInTheBackup;

  /// No description provided for @sourcesAndRepos.
  ///
  /// In en, this message translates to:
  /// **'Sources & repos'**
  String get sourcesAndRepos;

  /// No description provided for @installedSourcesAndRepoLinks.
  ///
  /// In en, this message translates to:
  /// **'Installed sources and their repo links'**
  String get installedSourcesAndRepoLinks;

  /// No description provided for @libraryBundle.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get libraryBundle;

  /// No description provided for @myListAndContinueWatching.
  ///
  /// In en, this message translates to:
  /// **'My List and Continue Watching'**
  String get myListAndContinueWatching;

  /// No description provided for @appSettingsBundle.
  ///
  /// In en, this message translates to:
  /// **'App settings'**
  String get appSettingsBundle;

  /// No description provided for @notificationsBundle.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notificationsBundle;

  /// No description provided for @subscribedShowsAndNotifications.
  ///
  /// In en, this message translates to:
  /// **'Subscribed shows and your notifications list'**
  String get subscribedShowsAndNotifications;

  /// No description provided for @playerSubtitlesQualityPreferences.
  ///
  /// In en, this message translates to:
  /// **'Player, subtitles, quality and preferences'**
  String get playerSubtitlesQualityPreferences;

  /// No description provided for @lastCloudBackup.
  ///
  /// In en, this message translates to:
  /// **'Last cloud backup: {when}'**
  String lastCloudBackup(String when);

  /// No description provided for @never.
  ///
  /// In en, this message translates to:
  /// **'never'**
  String get never;

  /// No description provided for @restoredColon.
  ///
  /// In en, this message translates to:
  /// **'Restored: {names}.'**
  String restoredColon(String names);

  /// No description provided for @couldnTReinstall.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reinstall:\n{failures}'**
  String couldnTReinstall(String failures);

  /// No description provided for @onLatestVersion.
  ///
  /// In en, this message translates to:
  /// **'You\'re on the latest version{versionSuffix}.'**
  String onLatestVersion(String versionSuffix);

  /// No description provided for @joinBetaUpdatesBody.
  ///
  /// In en, this message translates to:
  /// **'You\'ll get pre-release builds early. They can be unstable — if one acts up, just turn this off and you\'ll move back to stable on the next update. You can leave anytime.'**
  String get joinBetaUpdatesBody;

  /// No description provided for @betaUpdateAvailable.
  ///
  /// In en, this message translates to:
  /// **'Beta update available'**
  String get betaUpdateAvailable;

  /// No description provided for @updateAvailable.
  ///
  /// In en, this message translates to:
  /// **'Update available'**
  String get updateAvailable;

  /// No description provided for @startingInstaller.
  ///
  /// In en, this message translates to:
  /// **'Starting installer…'**
  String get startingInstaller;

  /// No description provided for @couldnTOpenInstaller.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the installer. Enable \"Install unknown apps\" for Hutatsu in system settings, then try again.'**
  String get couldnTOpenInstaller;

  /// No description provided for @downloadFailedCheckConnection.
  ///
  /// In en, this message translates to:
  /// **'Download failed — check your connection and try again.'**
  String get downloadFailedCheckConnection;

  /// No description provided for @libraryIsntSavedReconnect.
  ///
  /// In en, this message translates to:
  /// **'Your library isn\'t saved to the cloud yet, so logging out will remove it from this device. Reconnect to back it up first?'**
  String get libraryIsntSavedReconnect;

  /// No description provided for @sessionExpiredEnterPassword.
  ///
  /// In en, this message translates to:
  /// **'Your session expired. Enter your password to reconnect {account} and sync your library.'**
  String sessionExpiredEnterPassword(String account);

  /// No description provided for @yourAccount.
  ///
  /// In en, this message translates to:
  /// **'your account'**
  String get yourAccount;

  /// No description provided for @reconnecting.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting…'**
  String get reconnecting;

  /// No description provided for @wrongPassword.
  ///
  /// In en, this message translates to:
  /// **'Wrong password'**
  String get wrongPassword;

  /// No description provided for @trackersSynced.
  ///
  /// In en, this message translates to:
  /// **'Trackers synced: {list}'**
  String trackersSynced(String list);

  /// No description provided for @signInOnDevice.
  ///
  /// In en, this message translates to:
  /// **'Sign in on {device}?'**
  String signInOnDevice(String device);

  /// No description provided for @thisTV.
  ///
  /// In en, this message translates to:
  /// **'this TV'**
  String get thisTV;

  /// No description provided for @announcements.
  ///
  /// In en, this message translates to:
  /// **'Announcements'**
  String get announcements;

  /// No description provided for @subscribedShows.
  ///
  /// In en, this message translates to:
  /// **'Subscribed shows'**
  String get subscribedShows;

  /// No description provided for @noNotificationsYet.
  ///
  /// In en, this message translates to:
  /// **'No notifications yet.\nTap the bell on a show to get alerted when a new episode is out.'**
  String get noNotificationsYet;

  /// No description provided for @hostBadge.
  ///
  /// In en, this message translates to:
  /// **'HOST'**
  String get hostBadge;

  /// No description provided for @controlGivenTo.
  ///
  /// In en, this message translates to:
  /// **'Control given to {name}'**
  String controlGivenTo(String name);

  /// No description provided for @youReTheHost.
  ///
  /// In en, this message translates to:
  /// **'You\'re the host'**
  String get youReTheHost;

  /// No description provided for @couldnTCreateParty.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t create party: {error}'**
  String couldnTCreateParty(String error);

  /// No description provided for @series.
  ///
  /// In en, this message translates to:
  /// **'Series'**
  String get series;

  /// No description provided for @movie.
  ///
  /// In en, this message translates to:
  /// **'Movie'**
  String get movie;

  /// No description provided for @epWithTime.
  ///
  /// In en, this message translates to:
  /// **'Ep {episode} · {time}'**
  String epWithTime(String episode, String time);

  /// No description provided for @chooseChapterSemantic.
  ///
  /// In en, this message translates to:
  /// **'{title}, {subtitle}. Choose chapter'**
  String chooseChapterSemantic(String title, String subtitle);

  /// No description provided for @chapterProgress.
  ///
  /// In en, this message translates to:
  /// **'Chapter {current} / {total}'**
  String chapterProgress(int current, int total);

  /// No description provided for @chapterNumber.
  ///
  /// In en, this message translates to:
  /// **'Chapter {number}'**
  String chapterNumber(int number);

  /// No description provided for @activeSourceColon.
  ///
  /// In en, this message translates to:
  /// **'Active source: {name}'**
  String activeSourceColon(String name);

  /// No description provided for @settingsSemantic.
  ///
  /// In en, this message translates to:
  /// **'{name}, settings'**
  String settingsSemantic(String name);

  /// No description provided for @enterTheCodeShownOnTV.
  ///
  /// In en, this message translates to:
  /// **'Enter the code shown on your TV.'**
  String get enterTheCodeShownOnTV;

  /// No description provided for @codeNotFoundExpired.
  ///
  /// In en, this message translates to:
  /// **'That code wasn\'t found — it may have expired.'**
  String get codeNotFoundExpired;

  /// No description provided for @alsoSendTrackers.
  ///
  /// In en, this message translates to:
  /// **'Also send your trackers (AniList, MyAnimeList, Simkl)'**
  String get alsoSendTrackers;

  /// No description provided for @scrollRowsOrSearch.
  ///
  /// In en, this message translates to:
  /// **'Scroll the rows on Home, or tap Search at the bottom.'**
  String get scrollRowsOrSearch;

  /// No description provided for @openTitleAndPlay.
  ///
  /// In en, this message translates to:
  /// **'Open a title and tap Play. For a series, pick an episode first.'**
  String get openTitleAndPlay;

  /// No description provided for @switchSourceAtTop.
  ///
  /// In en, this message translates to:
  /// **'Tap the source name at the top and switch to another source.'**
  String get switchSourceAtTop;

  /// No description provided for @tapDownloadForOffline.
  ///
  /// In en, this message translates to:
  /// **'On a title, tap Download — watch it later under Downloads.'**
  String get tapDownloadForOffline;

  /// No description provided for @faqSourceNotWorkingQ.
  ///
  /// In en, this message translates to:
  /// **'A source isn\'t working?'**
  String get faqSourceNotWorkingQ;

  /// No description provided for @faqSourceNotWorkingA.
  ///
  /// In en, this message translates to:
  /// **'Sources come and go. Switch source from the top, or check Settings → Source health.'**
  String get faqSourceNotWorkingA;

  /// No description provided for @faqSubOrDubQ.
  ///
  /// In en, this message translates to:
  /// **'Sub or Dub?'**
  String get faqSubOrDubQ;

  /// No description provided for @faqSubOrDubA.
  ///
  /// In en, this message translates to:
  /// **'Use the Sub / Dub toggle on an anime title.'**
  String get faqSubOrDubA;

  /// No description provided for @faqDownloadsQ.
  ///
  /// In en, this message translates to:
  /// **'Where are my downloads?'**
  String get faqDownloadsQ;

  /// No description provided for @faqDownloadsA.
  ///
  /// In en, this message translates to:
  /// **'Settings → Downloads — watch them offline anytime.'**
  String get faqDownloadsA;

  /// No description provided for @resetPasswordBody.
  ///
  /// In en, this message translates to:
  /// **'Enter your account email and we\'ll send a link to set a new password.'**
  String get resetPasswordBody;

  /// No description provided for @couldnTSignIn.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t sign in'**
  String get couldnTSignIn;

  /// No description provided for @aniyomi.
  ///
  /// In en, this message translates to:
  /// **'Aniyomi'**
  String get aniyomi;

  /// No description provided for @mihon.
  ///
  /// In en, this message translates to:
  /// **'Mihon'**
  String get mihon;

  /// No description provided for @tsundoku.
  ///
  /// In en, this message translates to:
  /// **'Tsundoku'**
  String get tsundoku;

  /// No description provided for @ireader.
  ///
  /// In en, this message translates to:
  /// **'IReader'**
  String get ireader;

  /// No description provided for @lnreader.
  ///
  /// In en, this message translates to:
  /// **'LNReader'**
  String get lnreader;

  /// No description provided for @cloudStream.
  ///
  /// In en, this message translates to:
  /// **'CloudStream'**
  String get cloudStream;

  /// No description provided for @installedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} installed'**
  String installedCount(int count);

  /// No description provided for @installedName.
  ///
  /// In en, this message translates to:
  /// **'Installed {name}'**
  String installedName(String name);

  /// No description provided for @uninstalledName.
  ///
  /// In en, this message translates to:
  /// **'Uninstalled {name}'**
  String uninstalledName(String name);

  /// No description provided for @removedName.
  ///
  /// In en, this message translates to:
  /// **'Removed {name}'**
  String removedName(String name);

  /// No description provided for @updatedName.
  ///
  /// In en, this message translates to:
  /// **'Updated {name}'**
  String updatedName(String name);

  /// No description provided for @installFailed.
  ///
  /// In en, this message translates to:
  /// **'Install failed: {error}'**
  String installFailed(String error);

  /// No description provided for @uninstallFailed.
  ///
  /// In en, this message translates to:
  /// **'Uninstall failed: {error}'**
  String uninstallFailed(String error);

  /// No description provided for @removeFailed.
  ///
  /// In en, this message translates to:
  /// **'Remove failed: {error}'**
  String removeFailed(String error);

  /// No description provided for @updateFailed.
  ///
  /// In en, this message translates to:
  /// **'Update failed: {error}'**
  String updateFailed(String error);

  /// No description provided for @checkFailed.
  ///
  /// In en, this message translates to:
  /// **'Check failed: {error}'**
  String checkFailed(String error);

  /// No description provided for @failedToAddRepo.
  ///
  /// In en, this message translates to:
  /// **'Failed to add repo: {error}'**
  String failedToAddRepo(String error);

  /// No description provided for @uninstallNameQuestion.
  ///
  /// In en, this message translates to:
  /// **'Uninstall {name}?'**
  String uninstallNameQuestion(String name);

  /// No description provided for @removeNameQuestion.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}?'**
  String removeNameQuestion(String name);

  /// No description provided for @updateNameToVersion.
  ///
  /// In en, this message translates to:
  /// **'{name}, update to v{version}'**
  String updateNameToVersion(String name, String version);

  /// No description provided for @updateArrowVersion.
  ///
  /// In en, this message translates to:
  /// **'Update → v{version}'**
  String updateArrowVersion(String version);

  /// No description provided for @repoBaseUrl.
  ///
  /// In en, this message translates to:
  /// **'Repo base URL'**
  String get repoBaseUrl;

  /// No description provided for @repoBaseUrlHint.
  ///
  /// In en, this message translates to:
  /// **'https://.../repo'**
  String get repoBaseUrlHint;

  /// No description provided for @pluginIndexUrl.
  ///
  /// In en, this message translates to:
  /// **'Plugin index URL'**
  String get pluginIndexUrl;

  /// No description provided for @pluginIndexUrlHint.
  ///
  /// In en, this message translates to:
  /// **'https://.../plugins.min.json'**
  String get pluginIndexUrlHint;

  /// No description provided for @manifestUrl.
  ///
  /// In en, this message translates to:
  /// **'Manifest URL'**
  String get manifestUrl;

  /// No description provided for @manifestUrlHint.
  ///
  /// In en, this message translates to:
  /// **'https://.../index.json'**
  String get manifestUrlHint;

  /// No description provided for @repoUrl.
  ///
  /// In en, this message translates to:
  /// **'Repo URL'**
  String get repoUrl;

  /// No description provided for @repoUrlHint.
  ///
  /// In en, this message translates to:
  /// **'https://.../repo.json'**
  String get repoUrlHint;

  /// No description provided for @repoUrlOrShortcodeHint.
  ///
  /// In en, this message translates to:
  /// **'Repository URL or shortcode'**
  String get repoUrlOrShortcodeHint;

  /// No description provided for @customNameOptional.
  ///
  /// In en, this message translates to:
  /// **'Custom name (optional)'**
  String get customNameOptional;

  /// No description provided for @leaveBlankToUseRepo.
  ///
  /// In en, this message translates to:
  /// **'Leave blank to use the repo'**
  String get leaveBlankToUseRepo;

  /// No description provided for @alreadyInstalledSourcesStay.
  ///
  /// In en, this message translates to:
  /// **'Already-installed sources from this repo stay installed. '**
  String get alreadyInstalledSourcesStay;

  /// No description provided for @alreadyInstalledExtensionsStay.
  ///
  /// In en, this message translates to:
  /// **'Already-installed extensions from this repo stay installed. '**
  String get alreadyInstalledExtensionsStay;

  /// No description provided for @updateAllCount.
  ///
  /// In en, this message translates to:
  /// **'Update all ({count})'**
  String updateAllCount(int count);

  /// No description provided for @updatedSourcesCount.
  ///
  /// In en, this message translates to:
  /// **'Updated {done} source{suffix}'**
  String updatedSourcesCount(int done, String suffix);

  /// No description provided for @slow.
  ///
  /// In en, this message translates to:
  /// **'Slow'**
  String get slow;

  /// No description provided for @noResults.
  ///
  /// In en, this message translates to:
  /// **'No results'**
  String get noResults;

  /// No description provided for @timedOut.
  ///
  /// In en, this message translates to:
  /// **'Timed out'**
  String get timedOut;

  /// No description provided for @blocked.
  ///
  /// In en, this message translates to:
  /// **'Blocked'**
  String get blocked;

  /// No description provided for @notUsable.
  ///
  /// In en, this message translates to:
  /// **'Not usable'**
  String get notUsable;

  /// No description provided for @openThisSource.
  ///
  /// In en, this message translates to:
  /// **'Open this source'**
  String get openThisSource;

  /// No description provided for @nameRemovedFromSearch.
  ///
  /// In en, this message translates to:
  /// **'{name} removed from search'**
  String nameRemovedFromSearch(String name);

  /// No description provided for @connectLabel.
  ///
  /// In en, this message translates to:
  /// **'Connect {label}'**
  String connectLabel(String label);

  /// No description provided for @scanToLogInWith.
  ///
  /// In en, this message translates to:
  /// **'Scan to log in with\n{label} in your browser'**
  String scanToLogInWith(String label);

  /// No description provided for @anilist.
  ///
  /// In en, this message translates to:
  /// **'AniList'**
  String get anilist;

  /// No description provided for @myAnimeList.
  ///
  /// In en, this message translates to:
  /// **'MyAnimeList'**
  String get myAnimeList;

  /// No description provided for @simkl.
  ///
  /// In en, this message translates to:
  /// **'Simkl'**
  String get simkl;

  /// No description provided for @code.
  ///
  /// In en, this message translates to:
  /// **'CODE'**
  String get code;

  /// No description provided for @signInToBackUpToCloud.
  ///
  /// In en, this message translates to:
  /// **'back up to the cloud'**
  String get signInToBackUpToCloud;

  /// No description provided for @signInToRestoreFromCloud.
  ///
  /// In en, this message translates to:
  /// **'restore from the cloud'**
  String get signInToRestoreFromCloud;

  /// No description provided for @signInToUseThis.
  ///
  /// In en, this message translates to:
  /// **'use this'**
  String get signInToUseThis;

  /// No description provided for @enabled.
  ///
  /// In en, this message translates to:
  /// **'enabled'**
  String get enabled;

  /// No description provided for @disabled.
  ///
  /// In en, this message translates to:
  /// **'disabled'**
  String get disabled;

  /// No description provided for @sourcesCount.
  ///
  /// In en, this message translates to:
  /// **'{count} sources'**
  String sourcesCount(int count);

  /// No description provided for @removeRepoSemantic.
  ///
  /// In en, this message translates to:
  /// **'{name}, remove repo'**
  String removeRepoSemantic(String name);

  /// No description provided for @repoDisplaySemantic.
  ///
  /// In en, this message translates to:
  /// **'{name}, '**
  String repoDisplaySemantic(String name);

  /// No description provided for @entryInstalledSemantic.
  ///
  /// In en, this message translates to:
  /// **'{name}, {state}'**
  String entryInstalledSemantic(String name, String state);

  /// No description provided for @repoSourcesCount.
  ///
  /// In en, this message translates to:
  /// **'{name}, {count} sources'**
  String repoSourcesCount(String name, int count);

  /// No description provided for @repoRefreshSemantic.
  ///
  /// In en, this message translates to:
  /// **'{name}, refresh'**
  String repoRefreshSemantic(String name);

  /// No description provided for @repoUpdateAllSemantic.
  ///
  /// In en, this message translates to:
  /// **'{name}, update all ({count})'**
  String repoUpdateAllSemantic(String name, int count);

  /// No description provided for @repoRemoveSemantic.
  ///
  /// In en, this message translates to:
  /// **'{name}, remove'**
  String repoRemoveSemantic(String name);

  /// No description provided for @sourceUpdateSemantic.
  ///
  /// In en, this message translates to:
  /// **'{name}, update'**
  String sourceUpdateSemantic(String name);

  /// No description provided for @sourceUninstallSemantic.
  ///
  /// In en, this message translates to:
  /// **'{name}, uninstall'**
  String sourceUninstallSemantic(String name);

  /// No description provided for @sourceInstallSemantic.
  ///
  /// In en, this message translates to:
  /// **'{name}, install'**
  String sourceInstallSemantic(String name);

  /// No description provided for @sourceSettingsSemantic.
  ///
  /// In en, this message translates to:
  /// **'{name}, settings'**
  String sourceSettingsSemantic(String name);

  /// No description provided for @sourceRemoveSemantic.
  ///
  /// In en, this message translates to:
  /// **'{name}, remove'**
  String sourceRemoveSemantic(String name);

  /// No description provided for @sourceEnabledSemantic.
  ///
  /// In en, this message translates to:
  /// **'{name}, {state}'**
  String sourceEnabledSemantic(String name, String state);

  /// No description provided for @titleInstalledCount.
  ///
  /// In en, this message translates to:
  /// **'{title}, {count} installed'**
  String titleInstalledCount(String title, int count);

  /// No description provided for @titleCheckUpdatesSemantic.
  ///
  /// In en, this message translates to:
  /// **'{title}, check updates'**
  String titleCheckUpdatesSemantic(String title);

  /// No description provided for @titleRemoveRepoSemantic.
  ///
  /// In en, this message translates to:
  /// **'{title}, remove repo'**
  String titleRemoveRepoSemantic(String title);

  /// No description provided for @titleApplyUpdatesSemantic.
  ///
  /// In en, this message translates to:
  /// **'{title}, apply {what}'**
  String titleApplyUpdatesSemantic(String title, String what);

  /// No description provided for @oneUpdate.
  ///
  /// In en, this message translates to:
  /// **'1 update'**
  String get oneUpdate;

  /// No description provided for @nUpdates.
  ///
  /// In en, this message translates to:
  /// **'{count} updates'**
  String nUpdates(int count);

  /// No description provided for @percentRead.
  ///
  /// In en, this message translates to:
  /// **'{percent}% read'**
  String percentRead(int percent);

  /// No description provided for @couldntLoadDownloadOptions.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load download options'**
  String get couldntLoadDownloadOptions;

  /// No description provided for @selectedEpisodesOfTotal.
  ///
  /// In en, this message translates to:
  /// **'{selected} of {total} episodes'**
  String selectedEpisodesOfTotal(int selected, int total);

  /// No description provided for @episodeSemantic.
  ///
  /// In en, this message translates to:
  /// **'Episode {number}'**
  String episodeSemantic(int number);

  /// No description provided for @textColour.
  ///
  /// In en, this message translates to:
  /// **'Text colour'**
  String get textColour;

  /// No description provided for @textOpacity.
  ///
  /// In en, this message translates to:
  /// **'Text opacity'**
  String get textOpacity;

  /// No description provided for @outlineStyle.
  ///
  /// In en, this message translates to:
  /// **'Outline style'**
  String get outlineStyle;

  /// No description provided for @ownStylingKept.
  ///
  /// In en, this message translates to:
  /// **'Subtitles with their own styling keep it while styled subtitles are on'**
  String get ownStylingKept;

  /// No description provided for @outlineColour.
  ///
  /// In en, this message translates to:
  /// **'Outline colour'**
  String get outlineColour;

  /// No description provided for @outlineWidth.
  ///
  /// In en, this message translates to:
  /// **'Outline width'**
  String get outlineWidth;

  /// No description provided for @positionTop.
  ///
  /// In en, this message translates to:
  /// **'Top'**
  String get positionTop;

  /// No description provided for @positionBottom.
  ///
  /// In en, this message translates to:
  /// **'Bottom'**
  String get positionBottom;

  /// No description provided for @subtitleSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get subtitleSize;

  /// No description provided for @colourWhite.
  ///
  /// In en, this message translates to:
  /// **'White'**
  String get colourWhite;

  /// No description provided for @colourYellow.
  ///
  /// In en, this message translates to:
  /// **'Yellow'**
  String get colourYellow;

  /// No description provided for @colourGreen.
  ///
  /// In en, this message translates to:
  /// **'Green'**
  String get colourGreen;

  /// No description provided for @colourRed.
  ///
  /// In en, this message translates to:
  /// **'Red'**
  String get colourRed;

  /// No description provided for @colourBlack.
  ///
  /// In en, this message translates to:
  /// **'Black'**
  String get colourBlack;

  /// No description provided for @tapToDownloadFont.
  ///
  /// In en, this message translates to:
  /// **'Tap to download'**
  String get tapToDownloadFont;

  /// No description provided for @subtitleOutlineNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get subtitleOutlineNone;

  /// No description provided for @subtitleOutlineSoft.
  ///
  /// In en, this message translates to:
  /// **'Soft shadow'**
  String get subtitleOutlineSoft;

  /// No description provided for @subtitleOutlineOutline.
  ///
  /// In en, this message translates to:
  /// **'Outline'**
  String get subtitleOutlineOutline;

  /// No description provided for @subtitleOutlineBold.
  ///
  /// In en, this message translates to:
  /// **'Bold outline'**
  String get subtitleOutlineBold;

  /// No description provided for @subtitleOutlineShadow.
  ///
  /// In en, this message translates to:
  /// **'Drop shadow'**
  String get subtitleOutlineShadow;

  /// No description provided for @subtitleOutlineGlow.
  ///
  /// In en, this message translates to:
  /// **'Glow'**
  String get subtitleOutlineGlow;

  /// No description provided for @noSubtitlesFoundFor.
  ///
  /// In en, this message translates to:
  /// **'No subtitles found for \"{query}\".'**
  String noSubtitlesFoundFor(String query);

  /// No description provided for @searchFailedWithError.
  ///
  /// In en, this message translates to:
  /// **'Search failed: {error}'**
  String searchFailedWithError(String error);

  /// No description provided for @downloadFailedWithError.
  ///
  /// In en, this message translates to:
  /// **'Download failed: {error}'**
  String downloadFailedWithError(String error);

  /// No description provided for @decreaseDelay.
  ///
  /// In en, this message translates to:
  /// **'Decrease {label}'**
  String decreaseDelay(String label);

  /// No description provided for @increaseDelay.
  ///
  /// In en, this message translates to:
  /// **'Increase {label}'**
  String increaseDelay(String label);

  /// No description provided for @alignedDelay.
  ///
  /// In en, this message translates to:
  /// **'Aligned {offset}'**
  String alignedDelay(String offset);

  /// No description provided for @subtitleSyncVoiceCaptured.
  ///
  /// In en, this message translates to:
  /// **'Voice captured ✓ — play until the subtitle shows, then tap Subtitle seen. (You can close this sheet meanwhile.)'**
  String get subtitleSyncVoiceCaptured;

  /// No description provided for @subtitleSyncTextCaptured.
  ///
  /// In en, this message translates to:
  /// **'Subtitle captured ✓ — now tap Voice heard when you hear the line.'**
  String get subtitleSyncTextCaptured;

  /// No description provided for @subtitleSyncHint.
  ///
  /// In en, this message translates to:
  /// **'Auto-sync: tap when you HEAR a line, then when its SUBTITLE appears.'**
  String get subtitleSyncHint;

  /// No description provided for @voiceHeard.
  ///
  /// In en, this message translates to:
  /// **'Voice heard'**
  String get voiceHeard;

  /// No description provided for @subtitleSeen.
  ///
  /// In en, this message translates to:
  /// **'Subtitle seen'**
  String get subtitleSeen;

  /// No description provided for @contrast.
  ///
  /// In en, this message translates to:
  /// **'Contrast'**
  String get contrast;

  /// No description provided for @saturation.
  ///
  /// In en, this message translates to:
  /// **'Saturation'**
  String get saturation;

  /// No description provided for @gamma.
  ///
  /// In en, this message translates to:
  /// **'Gamma'**
  String get gamma;

  /// No description provided for @hue.
  ///
  /// In en, this message translates to:
  /// **'Hue'**
  String get hue;

  /// No description provided for @drm.
  ///
  /// In en, this message translates to:
  /// **'DRM'**
  String get drm;

  /// No description provided for @sourceFallback.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get sourceFallback;

  /// No description provided for @expandAll.
  ///
  /// In en, this message translates to:
  /// **'Expand all'**
  String get expandAll;

  /// No description provided for @downloadedSummary.
  ///
  /// In en, this message translates to:
  /// **'{count} downloaded · {size}'**
  String downloadedSummary(int count, String size);

  /// No description provided for @ofTotalDownloaded.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total}'**
  String ofTotalDownloaded(int done, int total);

  /// No description provided for @episodesDownloadedOfTotal.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total} downloaded'**
  String episodesDownloadedOfTotal(int done, int total);

  /// No description provided for @removeAllEpisodesOfShow.
  ///
  /// In en, this message translates to:
  /// **'Remove all {count, plural, one{1 episode} other{{count} episodes}} of \"{title}\" from this device?'**
  String removeAllEpisodesOfShow(int count, String title);

  /// No description provided for @mangaChaptersYouDownloadAppearHere.
  ///
  /// In en, this message translates to:
  /// **'Manga chapters you download appear here'**
  String get mangaChaptersYouDownloadAppearHere;

  /// No description provided for @parallelDownloadsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'How many episodes download at the same time. Chapters always download one at a time.'**
  String get parallelDownloadsSubtitle;

  /// No description provided for @connectionsPerDownloadSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Segment connections an episode uses, and pages fetched at once in a chapter. Higher = faster, more data at once.'**
  String get connectionsPerDownloadSubtitle;

  /// No description provided for @savingToYourFolder.
  ///
  /// In en, this message translates to:
  /// **'Saving to your folder…'**
  String get savingToYourFolder;

  /// No description provided for @notAvailableOfflineYet.
  ///
  /// In en, this message translates to:
  /// **'Not available offline yet'**
  String get notAvailableOfflineYet;

  /// No description provided for @downloadFileGone.
  ///
  /// In en, this message translates to:
  /// **'That file is gone — it may have been deleted outside the app'**
  String get downloadFileGone;

  /// No description provided for @downloadQueued.
  ///
  /// In en, this message translates to:
  /// **'Queued'**
  String get downloadQueued;

  /// No description provided for @downloadPreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing…'**
  String get downloadPreparing;

  /// No description provided for @downloadFinalizing.
  ///
  /// In en, this message translates to:
  /// **'Processing…'**
  String get downloadFinalizing;

  /// No description provided for @downloadPausedProgress.
  ///
  /// In en, this message translates to:
  /// **'Paused · {percent}%'**
  String downloadPausedProgress(int percent);

  /// No description provided for @downloadProgressPercent.
  ///
  /// In en, this message translates to:
  /// **'{percent}%'**
  String downloadProgressPercent(int percent);

  /// No description provided for @downloadProgressPercentOfSize.
  ///
  /// In en, this message translates to:
  /// **'{percent}% of {size}'**
  String downloadProgressPercentOfSize(int percent, String size);

  /// No description provided for @downloadCanceled.
  ///
  /// In en, this message translates to:
  /// **'Canceled'**
  String get downloadCanceled;

  /// No description provided for @downloadFailedStatus.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get downloadFailedStatus;

  /// No description provided for @peerCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{1 peer} other{{count} peers}}'**
  String peerCount(int count);

  /// No description provided for @downloadSpeedMbps.
  ///
  /// In en, this message translates to:
  /// **'{speed} MB/s'**
  String downloadSpeedMbps(String speed);

  /// No description provided for @downloadSpeedKbps.
  ///
  /// In en, this message translates to:
  /// **'{speed} KB/s'**
  String downloadSpeedKbps(int speed);

  /// No description provided for @episodeWithTitleDot.
  ///
  /// In en, this message translates to:
  /// **'E{number} · {title}'**
  String episodeWithTitleDot(int number, String title);

  /// No description provided for @mangaDownloads.
  ///
  /// In en, this message translates to:
  /// **'Manga downloads'**
  String get mangaDownloads;

  /// No description provided for @novelDownloads.
  ///
  /// In en, this message translates to:
  /// **'Novel downloads'**
  String get novelDownloads;

  /// No description provided for @downloadingSection.
  ///
  /// In en, this message translates to:
  /// **'Downloading'**
  String get downloadingSection;

  /// No description provided for @stopAllCount.
  ///
  /// In en, this message translates to:
  /// **'Stop all ({count})'**
  String stopAllCount(int count);

  /// No description provided for @clearFailedCount.
  ///
  /// In en, this message translates to:
  /// **'Clear failed ({count})'**
  String clearFailedCount(int count);

  /// No description provided for @stopDownloadingBody.
  ///
  /// In en, this message translates to:
  /// **'Cancel {count, plural, one{1 queued chapter} other{{count} queued chapters}}. Chapters already downloaded are kept.'**
  String stopDownloadingBody(int count);

  /// No description provided for @clearedFailedCount.
  ///
  /// In en, this message translates to:
  /// **'Cleared {count} failed'**
  String clearedFailedCount(int count);

  /// No description provided for @chapterPagesProgress.
  ///
  /// In en, this message translates to:
  /// **'{done}/{total} pages'**
  String chapterPagesProgress(int done, int total);

  /// No description provided for @showTitleQueued.
  ///
  /// In en, this message translates to:
  /// **'{title} · Queued'**
  String showTitleQueued(String title);

  /// No description provided for @showTitleDownloading.
  ///
  /// In en, this message translates to:
  /// **'{title} · Downloading…'**
  String showTitleDownloading(String title);

  /// No description provided for @showTitleWithError.
  ///
  /// In en, this message translates to:
  /// **'{title} · {error}'**
  String showTitleWithError(String title, String error);

  /// No description provided for @removeAllChaptersOfShow.
  ///
  /// In en, this message translates to:
  /// **'Remove all {count, plural, one{1 chapter} other{{count} chapters}} of \"{title}\" from this device?'**
  String removeAllChaptersOfShow(int count, String title);

  /// No description provided for @chaptersWithSize.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{1 chapter} other{{count} chapters}} · {size}'**
  String chaptersWithSize(int count, String size);

  /// No description provided for @deleteAllEpisodesTooltip.
  ///
  /// In en, this message translates to:
  /// **'Delete all episodes'**
  String get deleteAllEpisodesTooltip;

  /// No description provided for @deleteAllChaptersTooltip.
  ///
  /// In en, this message translates to:
  /// **'Delete all chapters'**
  String get deleteAllChaptersTooltip;

  /// No description provided for @cancelDownloadTooltip.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancelDownloadTooltip;

  /// No description provided for @removeDownloadTooltip.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get removeDownloadTooltip;

  /// No description provided for @positionLabel.
  ///
  /// In en, this message translates to:
  /// **'Position'**
  String get positionLabel;

  /// No description provided for @relativeTomorrow.
  ///
  /// In en, this message translates to:
  /// **'Tomorrow'**
  String get relativeTomorrow;

  /// No description provided for @scheduleSlotMorning.
  ///
  /// In en, this message translates to:
  /// **'MORNING'**
  String get scheduleSlotMorning;

  /// No description provided for @scheduleSlotAfternoon.
  ///
  /// In en, this message translates to:
  /// **'AFTERNOON'**
  String get scheduleSlotAfternoon;

  /// No description provided for @scheduleSlotEvening.
  ///
  /// In en, this message translates to:
  /// **'EVENING'**
  String get scheduleSlotEvening;

  /// No description provided for @scheduleSlotLateNight.
  ///
  /// In en, this message translates to:
  /// **'LATE NIGHT'**
  String get scheduleSlotLateNight;

  /// No description provided for @nothingAiringOnThisDay.
  ///
  /// In en, this message translates to:
  /// **'Nothing airing on this day.'**
  String get nothingAiringOnThisDay;

  /// No description provided for @nothingReleasingOnThisDay.
  ///
  /// In en, this message translates to:
  /// **'Nothing releasing on this day.'**
  String get nothingReleasingOnThisDay;

  /// No description provided for @noneOfFollowedAirOnThisDay.
  ///
  /// In en, this message translates to:
  /// **'None of the anime you follow air on this day.'**
  String get noneOfFollowedAirOnThisDay;

  /// No description provided for @scheduleAired.
  ///
  /// In en, this message translates to:
  /// **'Aired'**
  String get scheduleAired;

  /// No description provided for @scheduleLive.
  ///
  /// In en, this message translates to:
  /// **'● LIVE'**
  String get scheduleLive;

  /// No description provided for @scheduleSoon.
  ///
  /// In en, this message translates to:
  /// **'Soon'**
  String get scheduleSoon;

  /// No description provided for @scheduleInHours.
  ///
  /// In en, this message translates to:
  /// **'in {hours}h'**
  String scheduleInHours(int hours);

  /// No description provided for @scheduleInDays.
  ///
  /// In en, this message translates to:
  /// **'in {days}d'**
  String scheduleInDays(int days);

  /// No description provided for @scheduleCountDot.
  ///
  /// In en, this message translates to:
  /// **'· {count} {noun}'**
  String scheduleCountDot(int count, String noun);

  /// No description provided for @scheduleNounAiring.
  ///
  /// In en, this message translates to:
  /// **'airing'**
  String get scheduleNounAiring;

  /// No description provided for @scheduleNounReleasing.
  ///
  /// In en, this message translates to:
  /// **'releasing'**
  String get scheduleNounReleasing;

  /// No description provided for @seriesWithDate.
  ///
  /// In en, this message translates to:
  /// **'Series · {date}'**
  String seriesWithDate(String date);

  /// No description provided for @movieWithDate.
  ///
  /// In en, this message translates to:
  /// **'Movie · {date}'**
  String movieWithDate(String date);

  /// No description provided for @todayWithDate.
  ///
  /// In en, this message translates to:
  /// **'Today, {date}'**
  String todayWithDate(String date);

  /// No description provided for @extensionCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{1 extension} other{{count} extensions}}'**
  String extensionCount(int count);

  /// No description provided for @pasteRepoBaseUrlMihon.
  ///
  /// In en, this message translates to:
  /// **'Paste the repo\'s base URL — the app finds its index file itself. A link straight to index.pb or index.json works too.'**
  String get pasteRepoBaseUrlMihon;

  /// No description provided for @pasteRepoBaseUrlTsundoku.
  ///
  /// In en, this message translates to:
  /// **'Paste the repo\'s base URL — the app finds its index file itself. A link straight to index.pb or index.json works too.'**
  String get pasteRepoBaseUrlTsundoku;

  /// No description provided for @pasteRepoBaseUrlIReader.
  ///
  /// In en, this message translates to:
  /// **'Paste the repo\'s base URL — the app finds its index.min.json itself. A link straight to index.min.json works too.'**
  String get pasteRepoBaseUrlIReader;

  /// No description provided for @pasteRepoBaseUrlAniyomi.
  ///
  /// In en, this message translates to:
  /// **'Paste the repo\'s base URL — the app appends \"/index.min.json\" automatically.'**
  String get pasteRepoBaseUrlAniyomi;

  /// No description provided for @pasteRepoBaseUrlAniyomiTv.
  ///
  /// In en, this message translates to:
  /// **'Paste the repo base URL — the app appends \"/index.min.json\" automatically.'**
  String get pasteRepoBaseUrlAniyomiTv;

  /// No description provided for @pasteRepoIndexJsonUrl.
  ///
  /// In en, this message translates to:
  /// **'Paste the repo\'s index.json URL — the JSON file that lists every source in the repo, not a single provider .js URL.'**
  String get pasteRepoIndexJsonUrl;

  /// No description provided for @pasteRepoIndexJsonUrlShort.
  ///
  /// In en, this message translates to:
  /// **'Paste the repo\'s index.json URL.'**
  String get pasteRepoIndexJsonUrlShort;

  /// No description provided for @pasteCloudStreamRepoUrlFull.
  ///
  /// In en, this message translates to:
  /// **'Paste a CloudStream repository URL — the app loads every source it lists.'**
  String get pasteCloudStreamRepoUrlFull;

  /// No description provided for @youCanAddRepoBackLater.
  ///
  /// In en, this message translates to:
  /// **'You can add the repo back later.'**
  String get youCanAddRepoBackLater;

  /// No description provided for @failedToLoad.
  ///
  /// In en, this message translates to:
  /// **'Failed to load'**
  String get failedToLoad;

  /// No description provided for @failedToLoadError.
  ///
  /// In en, this message translates to:
  /// **'Failed to load: {error}'**
  String failedToLoadError(String error);

  /// No description provided for @noSourceLoaded.
  ///
  /// In en, this message translates to:
  /// **'No source loaded — the extension may be incompatible or the download failed.'**
  String get noSourceLoaded;

  /// No description provided for @repoAdded.
  ///
  /// In en, this message translates to:
  /// **'Repo added.'**
  String get repoAdded;

  /// No description provided for @repoAddedWithSources.
  ///
  /// In en, this message translates to:
  /// **'Repo added — {count} {count, plural, one{source} other{sources}}'**
  String repoAddedWithSources(int count);

  /// No description provided for @repoAddedWithSourcesAvailable.
  ///
  /// In en, this message translates to:
  /// **'Repo added — {count} {count, plural, one{source} other{sources}} available. Install the ones you want.'**
  String repoAddedWithSourcesAvailable(int count);

  /// No description provided for @upToDate.
  ///
  /// In en, this message translates to:
  /// **'Up to date'**
  String get upToDate;

  /// No description provided for @updatedNSources.
  ///
  /// In en, this message translates to:
  /// **'Updated {count} source(s)'**
  String updatedNSources(int count);

  /// No description provided for @enterManifestUrl.
  ///
  /// In en, this message translates to:
  /// **'Enter a manifest URL.'**
  String get enterManifestUrl;

  /// No description provided for @approve.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get approve;

  /// No description provided for @changePhoto.
  ///
  /// In en, this message translates to:
  /// **'Change photo'**
  String get changePhoto;

  /// No description provided for @typingIsAPain.
  ///
  /// In en, this message translates to:
  /// **'Typing is a pain?'**
  String get typingIsAPain;

  /// No description provided for @dontHaveAnAccount.
  ///
  /// In en, this message translates to:
  /// **'Don\'t have an account?'**
  String get dontHaveAnAccount;

  /// No description provided for @signUp.
  ///
  /// In en, this message translates to:
  /// **'Sign up'**
  String get signUp;

  /// No description provided for @resetLinkSent.
  ///
  /// In en, this message translates to:
  /// **'Reset link sent — check your email (and spam).'**
  String get resetLinkSent;

  /// No description provided for @codeExpired.
  ///
  /// In en, this message translates to:
  /// **'Code expired'**
  String get codeExpired;

  /// No description provided for @somethingWentWrong.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong'**
  String get somethingWentWrong;

  /// No description provided for @pairingCodeTimedOut.
  ///
  /// In en, this message translates to:
  /// **'The pairing code timed out. Get a new one.'**
  String get pairingCodeTimedOut;

  /// No description provided for @couldntStartPairing.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t start pairing — check your connection.'**
  String get couldntStartPairing;

  /// No description provided for @approvalFailed.
  ///
  /// In en, this message translates to:
  /// **'Approval failed. Try again.'**
  String get approvalFailed;

  /// No description provided for @pickAtLeastOneTracker.
  ///
  /// In en, this message translates to:
  /// **'Pick at least one connected tracker.'**
  String get pickAtLeastOneTracker;

  /// No description provided for @sendFailedTryAgain.
  ///
  /// In en, this message translates to:
  /// **'Send failed. Try again.'**
  String get sendFailedTryAgain;

  /// No description provided for @signUpFailed.
  ///
  /// In en, this message translates to:
  /// **'Sign up failed'**
  String get signUpFailed;

  /// No description provided for @invalidEmailOrPassword.
  ///
  /// In en, this message translates to:
  /// **'Invalid email or password'**
  String get invalidEmailOrPassword;

  /// No description provided for @authenticationFailed.
  ///
  /// In en, this message translates to:
  /// **'Authentication failed'**
  String get authenticationFailed;

  /// No description provided for @couldNotReconnect.
  ///
  /// In en, this message translates to:
  /// **'Could not reconnect'**
  String get couldNotReconnect;

  /// No description provided for @couldntUpdatePhoto.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t update photo'**
  String get couldntUpdatePhoto;

  /// No description provided for @welcomeToApp.
  ///
  /// In en, this message translates to:
  /// **'Welcome to {appName}'**
  String welcomeToApp(String appName);

  /// No description provided for @onboardingTvSubtitle.
  ///
  /// In en, this message translates to:
  /// **'{appName} comes with built-in sources, so content is ready right away. You can add more repositories any time from Settings → Providers.'**
  String onboardingTvSubtitle(String appName);

  /// No description provided for @onboardingBuiltInReady.
  ///
  /// In en, this message translates to:
  /// **'Built-in sources are ready to watch, read and listen'**
  String get onboardingBuiltInReady;

  /// No description provided for @onboardingAddMoreAnytime.
  ///
  /// In en, this message translates to:
  /// **'Add more repositories whenever you want'**
  String get onboardingAddMoreAnytime;

  /// No description provided for @onboardingManageProviders.
  ///
  /// In en, this message translates to:
  /// **'Manage sources any time from Settings → Providers'**
  String get onboardingManageProviders;

  /// No description provided for @providersWaitingInSettings.
  ///
  /// In en, this message translates to:
  /// **'Add a source now, or have a look around first — Providers is always waiting in Settings.'**
  String get providersWaitingInSettings;

  /// No description provided for @bufferSizeLow.
  ///
  /// In en, this message translates to:
  /// **'Low (32 MB) — low-RAM / TV'**
  String get bufferSizeLow;

  /// No description provided for @bufferSizeDefault.
  ///
  /// In en, this message translates to:
  /// **'Default (128 MB)'**
  String get bufferSizeDefault;

  /// No description provided for @bufferSizeHigh.
  ///
  /// In en, this message translates to:
  /// **'High (512 MB) — smoother'**
  String get bufferSizeHigh;

  /// No description provided for @bufferLengthLow.
  ///
  /// In en, this message translates to:
  /// **'Low (15s) — low-RAM / TV'**
  String get bufferLengthLow;

  /// No description provided for @bufferLengthDefault.
  ///
  /// In en, this message translates to:
  /// **'Default (60s)'**
  String get bufferLengthDefault;

  /// No description provided for @bufferLengthHigh.
  ///
  /// In en, this message translates to:
  /// **'High (120s) — smoother'**
  String get bufferLengthHigh;

  /// No description provided for @bufferLengthMax.
  ///
  /// In en, this message translates to:
  /// **'Max (300s) — longest'**
  String get bufferLengthMax;

  /// No description provided for @nUpdatesAvailable.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{1 update available} other{{count} updates available}}'**
  String nUpdatesAvailable(int count);

  /// No description provided for @languageCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{1 language} other{{count} languages}}'**
  String languageCount(int count);

  /// No description provided for @noExtensionsMatchQuery.
  ///
  /// In en, this message translates to:
  /// **'No extensions match \"{query}\".'**
  String noExtensionsMatchQuery(String query);

  /// No description provided for @noCloudStreamReposAddedYetTap.
  ///
  /// In en, this message translates to:
  /// **'No CloudStream repos added yet.\nTap {add} to add one.'**
  String noCloudStreamReposAddedYetTap(String add);

  /// No description provided for @noCloudStreamReposAddedYetPress.
  ///
  /// In en, this message translates to:
  /// **'No CloudStream repos added yet.\nPress {add} to add one.'**
  String noCloudStreamReposAddedYetPress(String add);

  /// No description provided for @noProvidersMatchQuery.
  ///
  /// In en, this message translates to:
  /// **'No providers match \"{query}\".'**
  String noProvidersMatchQuery(String query);

  /// No description provided for @noInstalledProvidersMatchQuery.
  ///
  /// In en, this message translates to:
  /// **'No installed providers match \"{query}\".'**
  String noInstalledProvidersMatchQuery(String query);

  /// No description provided for @noReposAddedYetTap.
  ///
  /// In en, this message translates to:
  /// **'No repos added yet.\nTap {add} to add one.'**
  String noReposAddedYetTap(String add);

  /// No description provided for @noReposAddedYetPress.
  ///
  /// In en, this message translates to:
  /// **'No repos added yet.\nPress {add} to add one.'**
  String noReposAddedYetPress(String add);

  /// No description provided for @showingEveryInstalledProvider.
  ///
  /// In en, this message translates to:
  /// **'Showing every installed provider'**
  String get showingEveryInstalledProvider;

  /// No description provided for @showingMangaNovelProviders.
  ///
  /// In en, this message translates to:
  /// **'Showing manga & novel providers'**
  String get showingMangaNovelProviders;

  /// No description provided for @mangaNovelOnly.
  ///
  /// In en, this message translates to:
  /// **'Manga & Novel only'**
  String get mangaNovelOnly;

  /// No description provided for @showAllProviders.
  ///
  /// In en, this message translates to:
  /// **'Show all'**
  String get showAllProviders;

  /// No description provided for @noMangaNovelProvidersInstalled.
  ///
  /// In en, this message translates to:
  /// **'No manga/novel providers installed.'**
  String get noMangaNovelProvidersInstalled;

  /// No description provided for @alreadyInstalledSourcesFromRepoStay.
  ///
  /// In en, this message translates to:
  /// **'Already-installed sources from \"{name}\" stay installed. '**
  String alreadyInstalledSourcesFromRepoStay(String name);

  /// No description provided for @pluginIndexPasteHelp.
  ///
  /// In en, this message translates to:
  /// **'Paste the URL of a plugin index — a JSON array of plugin entries (id, name, site, lang, version, url, iconUrl).'**
  String get pluginIndexPasteHelp;

  /// No description provided for @loadingTrailer.
  ///
  /// In en, this message translates to:
  /// **'Loading trailer…'**
  String get loadingTrailer;

  /// No description provided for @trailerUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Trailer unavailable'**
  String get trailerUnavailable;

  /// No description provided for @decoderHardwareRecommended.
  ///
  /// In en, this message translates to:
  /// **'Hardware+ (recommended)'**
  String get decoderHardwareRecommended;

  /// No description provided for @decoderHardwareFaster.
  ///
  /// In en, this message translates to:
  /// **'Hardware (faster)'**
  String get decoderHardwareFaster;

  /// No description provided for @decoderSoftwareCompatible.
  ///
  /// In en, this message translates to:
  /// **'Software (most compatible)'**
  String get decoderSoftwareCompatible;

  /// No description provided for @decoderAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get decoderAuto;

  /// No description provided for @rendererAutoRecommended.
  ///
  /// In en, this message translates to:
  /// **'Auto (recommended)'**
  String get rendererAutoRecommended;

  /// No description provided for @rendererGpuStandard.
  ///
  /// In en, this message translates to:
  /// **'GPU — standard renderer'**
  String get rendererGpuStandard;

  /// No description provided for @rendererGpuNextExperimental.
  ///
  /// In en, this message translates to:
  /// **'GPU Next — Vulkan, experimental'**
  String get rendererGpuNextExperimental;

  /// No description provided for @rendererMediacodecEmbed.
  ///
  /// In en, this message translates to:
  /// **'MediaCodec Embed — fixes black video'**
  String get rendererMediacodecEmbed;

  /// No description provided for @shaderStyleSharpenClean.
  ///
  /// In en, this message translates to:
  /// **'Sharpen — clean 1080p sources'**
  String get shaderStyleSharpenClean;

  /// No description provided for @shaderStyleDeblurSoft.
  ///
  /// In en, this message translates to:
  /// **'De-blur — blurry / soft sources'**
  String get shaderStyleDeblurSoft;

  /// No description provided for @shaderStyleDenoiseGrainy.
  ///
  /// In en, this message translates to:
  /// **'Denoise — grainy / compressed'**
  String get shaderStyleDenoiseGrainy;

  /// No description provided for @shaderTierMidLight.
  ///
  /// In en, this message translates to:
  /// **'Mid-range GPU — light, smooth'**
  String get shaderTierMidLight;

  /// No description provided for @shaderTierHighHeavy.
  ///
  /// In en, this message translates to:
  /// **'High-end GPU — heavier, sharpest'**
  String get shaderTierHighHeavy;

  /// No description provided for @closeConfirmDoubleBackLabel.
  ///
  /// In en, this message translates to:
  /// **'Double back — press back twice to exit'**
  String get closeConfirmDoubleBackLabel;

  /// No description provided for @closeConfirmAskLabel.
  ///
  /// In en, this message translates to:
  /// **'Close confirmation — ask before leaving'**
  String get closeConfirmAskLabel;

  /// No description provided for @closeConfirmExitImmediatelyLabel.
  ///
  /// In en, this message translates to:
  /// **'Close directly — exit immediately'**
  String get closeConfirmExitImmediatelyLabel;

  /// No description provided for @zMode.
  ///
  /// In en, this message translates to:
  /// **'Z Mode'**
  String get zMode;

  /// No description provided for @zModeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Browse from AniList and TMDB, play from your sources'**
  String get zModeSubtitle;

  /// No description provided for @metadata.
  ///
  /// In en, this message translates to:
  /// **'Metadata'**
  String get metadata;

  /// No description provided for @metadataSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Covers, titles and descriptions'**
  String get metadataSubtitle;

  /// No description provided for @animeMetadata.
  ///
  /// In en, this message translates to:
  /// **'Anime metadata'**
  String get animeMetadata;

  /// No description provided for @animeMetadataSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Where anime and manga info comes from'**
  String get animeMetadataSubtitle;

  /// No description provided for @videoMetadata.
  ///
  /// In en, this message translates to:
  /// **'Movie & TV metadata'**
  String get videoMetadata;

  /// No description provided for @videoMetadataSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Where movie and series info comes from'**
  String get videoMetadataSubtitle;

  /// No description provided for @malLoginForLists.
  ///
  /// In en, this message translates to:
  /// **'Log in to MyAnimeList in Trackers to sync your lists'**
  String get malLoginForLists;

  /// No description provided for @zModeExperimental.
  ///
  /// In en, this message translates to:
  /// **'Experimental'**
  String get zModeExperimental;

  /// No description provided for @modeAnime.
  ///
  /// In en, this message translates to:
  /// **'Anime'**
  String get modeAnime;

  /// No description provided for @modeMovieTv.
  ///
  /// In en, this message translates to:
  /// **'Movie/TV'**
  String get modeMovieTv;

  /// No description provided for @sourceLabel.
  ///
  /// In en, this message translates to:
  /// **'Source: {name}'**
  String sourceLabel(String name);

  /// No description provided for @wrongTitle.
  ///
  /// In en, this message translates to:
  /// **'Wrong title?'**
  String get wrongTitle;

  /// No description provided for @noSourceHasThisYet.
  ///
  /// In en, this message translates to:
  /// **'No source has this yet'**
  String get noSourceHasThisYet;

  /// No description provided for @checkedTopSources.
  ///
  /// In en, this message translates to:
  /// **'Checked your top sources — none had this'**
  String get checkedTopSources;

  /// No description provided for @pickTheRightTitle.
  ///
  /// In en, this message translates to:
  /// **'Pick the right title'**
  String get pickTheRightTitle;

  /// No description provided for @searchThisSource.
  ///
  /// In en, this message translates to:
  /// **'Search this source'**
  String get searchThisSource;

  /// No description provided for @matchSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved. Matched to {name} now.'**
  String matchSaved(String name);

  /// No description provided for @chooseSource.
  ///
  /// In en, this message translates to:
  /// **'Choose a source'**
  String get chooseSource;

  /// No description provided for @whichOneIsIt.
  ///
  /// In en, this message translates to:
  /// **'Which one is it?'**
  String get whichOneIsIt;

  /// No description provided for @searchingSourceShort.
  ///
  /// In en, this message translates to:
  /// **'Searching {name}'**
  String searchingSourceShort(String name);

  /// No description provided for @matchResultCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 result} other{{count} results}}'**
  String matchResultCount(int count);

  /// No description provided for @nothingOnSource.
  ///
  /// In en, this message translates to:
  /// **'Nothing on {name}'**
  String nothingOnSource(String name);

  /// No description provided for @sourceMayNotCarryIt.
  ///
  /// In en, this message translates to:
  /// **'This source may not carry it. Try another.'**
  String get sourceMayNotCarryIt;

  /// No description provided for @currentMatchBadge.
  ///
  /// In en, this message translates to:
  /// **'CURRENT'**
  String get currentMatchBadge;

  /// No description provided for @scheduleAndLists.
  ///
  /// In en, this message translates to:
  /// **'Schedule & lists'**
  String get scheduleAndLists;

  /// No description provided for @scheduleHubDesc.
  ///
  /// In en, this message translates to:
  /// **'What is airing, day by day'**
  String get scheduleHubDesc;

  /// No description provided for @trackerCoversVideo.
  ///
  /// In en, this message translates to:
  /// **'Movies and series'**
  String get trackerCoversVideo;

  /// No description provided for @listKindManga.
  ///
  /// In en, this message translates to:
  /// **'Manga'**
  String get listKindManga;

  /// No description provided for @listKindNovel.
  ///
  /// In en, this message translates to:
  /// **'Novel'**
  String get listKindNovel;

  /// No description provided for @listKindAnimeDesc.
  ///
  /// In en, this message translates to:
  /// **'Watching, completed, planning'**
  String get listKindAnimeDesc;

  /// No description provided for @listKindMangaDesc.
  ///
  /// In en, this message translates to:
  /// **'Reading, completed, planning'**
  String get listKindMangaDesc;

  /// No description provided for @listKindNovelDesc.
  ///
  /// In en, this message translates to:
  /// **'Light novels on this account'**
  String get listKindNovelDesc;

  /// No description provided for @sortPopularity.
  ///
  /// In en, this message translates to:
  /// **'Popular'**
  String get sortPopularity;

  /// No description provided for @sortScore.
  ///
  /// In en, this message translates to:
  /// **'Top rated'**
  String get sortScore;

  /// No description provided for @sortTrending.
  ///
  /// In en, this message translates to:
  /// **'Trending'**
  String get sortTrending;

  /// No description provided for @sortNewest.
  ///
  /// In en, this message translates to:
  /// **'Newest'**
  String get sortNewest;

  /// No description provided for @sortTitle.
  ///
  /// In en, this message translates to:
  /// **'A-Z'**
  String get sortTitle;

  /// No description provided for @filtersNeedProvider.
  ///
  /// In en, this message translates to:
  /// **'Filters need {provider}. Switch it in Settings.'**
  String filtersNeedProvider(String provider);

  /// No description provided for @format.
  ///
  /// In en, this message translates to:
  /// **'Format'**
  String get format;

  /// No description provided for @minimumScore.
  ///
  /// In en, this message translates to:
  /// **'Minimum score'**
  String get minimumScore;

  /// No description provided for @searchAnime.
  ///
  /// In en, this message translates to:
  /// **'Search anime'**
  String get searchAnime;

  /// No description provided for @searchMoviesTv.
  ///
  /// In en, this message translates to:
  /// **'Search movies & TV'**
  String get searchMoviesTv;

  /// No description provided for @searchManga.
  ///
  /// In en, this message translates to:
  /// **'Search manga'**
  String get searchManga;

  /// No description provided for @searchNovels.
  ///
  /// In en, this message translates to:
  /// **'Search novels'**
  String get searchNovels;

  /// No description provided for @adultCatalogue.
  ///
  /// In en, this message translates to:
  /// **'Adult titles in catalogue'**
  String get adultCatalogue;

  /// No description provided for @adultCatalogueSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Let AniList, MyAnimeList and TMDB return 18+ results'**
  String get adultCatalogueSubtitle;

  /// No description provided for @enableAdultCatalogue.
  ///
  /// In en, this message translates to:
  /// **'Show adult titles?'**
  String get enableAdultCatalogue;

  /// No description provided for @enableAdultCatalogueBody.
  ///
  /// In en, this message translates to:
  /// **'Search and browse may return 18+ titles from your metadata provider. Simkl has no such setting and is unaffected.'**
  String get enableAdultCatalogueBody;

  /// No description provided for @adultOnly.
  ///
  /// In en, this message translates to:
  /// **'Adult'**
  String get adultOnly;

  /// No description provided for @yourSavedAnimeList.
  ///
  /// In en, this message translates to:
  /// **'Your saved anime list'**
  String get yourSavedAnimeList;

  /// No description provided for @yourSavedMangaList.
  ///
  /// In en, this message translates to:
  /// **'Your saved manga list'**
  String get yourSavedMangaList;

  /// No description provided for @yourSavedNovelList.
  ///
  /// In en, this message translates to:
  /// **'Your saved novel list'**
  String get yourSavedNovelList;

  /// No description provided for @epub.
  ///
  /// In en, this message translates to:
  /// **'EPUB'**
  String get epub;

  /// No description provided for @exportAsEpub.
  ///
  /// In en, this message translates to:
  /// **'Export as EPUB'**
  String get exportAsEpub;

  /// No description provided for @chaptersDownloadedCount.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total} chapters downloaded'**
  String chaptersDownloadedCount(int done, int total);

  /// No description provided for @noChaptersDownloadedToExport.
  ///
  /// In en, this message translates to:
  /// **'No chapters downloaded yet — download some first.'**
  String get noChaptersDownloadedToExport;

  /// No description provided for @allChapters.
  ///
  /// In en, this message translates to:
  /// **'All chapters'**
  String get allChapters;

  /// No description provided for @startChapter.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get startChapter;

  /// No description provided for @endChapter.
  ///
  /// In en, this message translates to:
  /// **'End'**
  String get endChapter;

  /// No description provided for @includeChapterNumber.
  ///
  /// In en, this message translates to:
  /// **'Include chapter number'**
  String get includeChapterNumber;

  /// No description provided for @includeChapterNumberSubtitle.
  ///
  /// In en, this message translates to:
  /// **'\"Chapter 5: Title\" instead of just \"Title\"'**
  String get includeChapterNumberSubtitle;

  /// No description provided for @fileNameLabel.
  ///
  /// In en, this message translates to:
  /// **'File name'**
  String get fileNameLabel;

  /// No description provided for @folderLabel.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get folderLabel;

  /// No description provided for @exportingChapterProgress.
  ///
  /// In en, this message translates to:
  /// **'Chapter {done} of {total}'**
  String exportingChapterProgress(int done, int total);

  /// No description provided for @exportedToFolder.
  ///
  /// In en, this message translates to:
  /// **'Exported to {folder}'**
  String exportedToFolder(String folder);

  /// No description provided for @epubExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the EPUB'**
  String get epubExportFailed;

  /// No description provided for @export.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get export;

  /// No description provided for @keepDownloadsPrivate.
  ///
  /// In en, this message translates to:
  /// **'Keep downloads private'**
  String get keepDownloadsPrivate;

  /// No description provided for @keepDownloadsPrivateSubtitle.
  ///
  /// In en, this message translates to:
  /// **'New video downloads stay inside Hutatsu instead of the Downloads folder. They are deleted when you uninstall Hutatsu. Chapters and exports are unaffected.'**
  String get keepDownloadsPrivateSubtitle;

  /// No description provided for @mangaPageTranslationTitle.
  ///
  /// In en, this message translates to:
  /// **'Translate page'**
  String get mangaPageTranslationTitle;

  /// No description provided for @mangaTranslationSourceLanguage.
  ///
  /// In en, this message translates to:
  /// **'Source language'**
  String get mangaTranslationSourceLanguage;

  /// No description provided for @mangaTranslationTargetLanguage.
  ///
  /// In en, this message translates to:
  /// **'Target language'**
  String get mangaTranslationTargetLanguage;

  /// No description provided for @mangaTranslationEngine.
  ///
  /// In en, this message translates to:
  /// **'Engine'**
  String get mangaTranslationEngine;

  /// No description provided for @mangaTranslationSection.
  ///
  /// In en, this message translates to:
  /// **'Translation'**
  String get mangaTranslationSection;

  /// No description provided for @mangaTranslationSettings.
  ///
  /// In en, this message translates to:
  /// **'Manga page translation'**
  String get mangaTranslationSettings;

  /// No description provided for @mangaTranslationProvider.
  ///
  /// In en, this message translates to:
  /// **'Online provider'**
  String get mangaTranslationProvider;

  /// No description provided for @mangaTranslationGoogle.
  ///
  /// In en, this message translates to:
  /// **'Google'**
  String get mangaTranslationGoogle;

  /// No description provided for @mangaTranslationGemini.
  ///
  /// In en, this message translates to:
  /// **'Gemini'**
  String get mangaTranslationGemini;

  /// No description provided for @mangaTranslationGroq.
  ///
  /// In en, this message translates to:
  /// **'Groq'**
  String get mangaTranslationGroq;

  /// No description provided for @mangaTranslationApiKey.
  ///
  /// In en, this message translates to:
  /// **'API key'**
  String get mangaTranslationApiKey;

  /// No description provided for @mangaTranslationApiKeyTitle.
  ///
  /// In en, this message translates to:
  /// **'Set API key'**
  String get mangaTranslationApiKeyTitle;

  /// No description provided for @mangaTranslationApiKeyHint.
  ///
  /// In en, this message translates to:
  /// **'Paste your provider API key'**
  String get mangaTranslationApiKeyHint;

  /// No description provided for @mangaTranslationAddApiKey.
  ///
  /// In en, this message translates to:
  /// **'Add API key'**
  String get mangaTranslationAddApiKey;

  /// No description provided for @mangaTranslationChangeApiKey.
  ///
  /// In en, this message translates to:
  /// **'Change key'**
  String get mangaTranslationChangeApiKey;

  /// No description provided for @mangaTranslationRemoveApiKey.
  ///
  /// In en, this message translates to:
  /// **'Remove API key'**
  String get mangaTranslationRemoveApiKey;

  /// No description provided for @mangaTranslationApiKeySaved.
  ///
  /// In en, this message translates to:
  /// **'API key saved securely'**
  String get mangaTranslationApiKeySaved;

  /// No description provided for @mangaTranslationApiKeyMissing.
  ///
  /// In en, this message translates to:
  /// **'Add an API key for this provider to translate.'**
  String get mangaTranslationApiKeyMissing;

  /// No description provided for @mangaTranslationProviderBillingNote.
  ///
  /// In en, this message translates to:
  /// **'Only recognized text is sent to this provider. Usage may be subject to your provider account\'s limits and charges.'**
  String get mangaTranslationProviderBillingNote;

  /// No description provided for @mangaTranslationInvalidApiKey.
  ///
  /// In en, this message translates to:
  /// **'The provider rejected this API key. Check it and try again.'**
  String get mangaTranslationInvalidApiKey;

  /// No description provided for @mangaTranslationRateLimited.
  ///
  /// In en, this message translates to:
  /// **'The provider limit was reached. Check your provider account or try again later.'**
  String get mangaTranslationRateLimited;

  /// No description provided for @mangaTranslationProviderError.
  ///
  /// In en, this message translates to:
  /// **'The provider could not translate this page. Check your connection and provider setup.'**
  String get mangaTranslationProviderError;

  /// No description provided for @mangaTranslationInvalidResponse.
  ///
  /// In en, this message translates to:
  /// **'The provider returned an unreadable translation. Try again.'**
  String get mangaTranslationInvalidResponse;

  /// No description provided for @mangaTranslationApiKeySaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the API key securely. Try again.'**
  String get mangaTranslationApiKeySaveFailed;

  /// No description provided for @mangaTranslationOnline.
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get mangaTranslationOnline;

  /// No description provided for @mangaTranslationOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get mangaTranslationOffline;

  /// No description provided for @mangaTranslationAction.
  ///
  /// In en, this message translates to:
  /// **'Translate chapter'**
  String get mangaTranslationAction;

  /// No description provided for @mangaTranslationTurnOff.
  ///
  /// In en, this message translates to:
  /// **'Turn translation off'**
  String get mangaTranslationTurnOff;

  /// No description provided for @mangaTranslationRetryFailed.
  ///
  /// In en, this message translates to:
  /// **'Retry failed pages'**
  String get mangaTranslationRetryFailed;

  /// No description provided for @mangaTranslationContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue translation'**
  String get mangaTranslationContinue;

  /// No description provided for @mangaTranslationStop.
  ///
  /// In en, this message translates to:
  /// **'Stop translation'**
  String get mangaTranslationStop;

  /// No description provided for @mangaTranslationInProgress.
  ///
  /// In en, this message translates to:
  /// **'Translating…'**
  String get mangaTranslationInProgress;

  /// No description provided for @mangaTranslationSuccess.
  ///
  /// In en, this message translates to:
  /// **'Translation ready'**
  String get mangaTranslationSuccess;

  /// No description provided for @mangaTranslationError.
  ///
  /// In en, this message translates to:
  /// **'Translation failed'**
  String get mangaTranslationError;

  /// No description provided for @mangaTranslationNoResult.
  ///
  /// In en, this message translates to:
  /// **'No translation result was returned'**
  String get mangaTranslationNoResult;

  /// No description provided for @mangaTranslationModelConsentTitle.
  ///
  /// In en, this message translates to:
  /// **'Prepare translation?'**
  String get mangaTranslationModelConsentTitle;

  /// No description provided for @mangaTranslationOnlineModelConsent.
  ///
  /// In en, this message translates to:
  /// **'The on-device OCR component may need to download before this page can be read. The page image stays on your device. Online translation sends only recognized text to the translation service.'**
  String get mangaTranslationOnlineModelConsent;

  /// No description provided for @mangaTranslationOfflineModelConsent.
  ///
  /// In en, this message translates to:
  /// **'On-device OCR and language models may need to download. The page image and recognized text stay on your device, and translation runs offline.'**
  String get mangaTranslationOfflineModelConsent;

  /// No description provided for @mangaTranslationDownloadingOcr.
  ///
  /// In en, this message translates to:
  /// **'Downloading OCR'**
  String get mangaTranslationDownloadingOcr;

  /// No description provided for @mangaTranslationDownloadingOfflineModels.
  ///
  /// In en, this message translates to:
  /// **'Downloading OCR and translation models'**
  String get mangaTranslationDownloadingOfflineModels;

  /// No description provided for @mangaTranslationDownloadingMessage.
  ///
  /// In en, this message translates to:
  /// **'This may take a little while. Translation will start automatically when the download finishes.'**
  String get mangaTranslationDownloadingMessage;

  /// No description provided for @mangaTranslationRestartRequiredTitle.
  ///
  /// In en, this message translates to:
  /// **'Restart required'**
  String get mangaTranslationRestartRequiredTitle;

  /// No description provided for @mangaTranslationRestartRequiredMessage.
  ///
  /// In en, this message translates to:
  /// **'Close and reopen Hutatsu to finish setting up on-device OCR, then try again.'**
  String get mangaTranslationRestartRequiredMessage;

  /// No description provided for @mangaTranslationSearchLanguages.
  ///
  /// In en, this message translates to:
  /// **'Search languages'**
  String get mangaTranslationSearchLanguages;

  /// No description provided for @mangaTranslationNoLanguages.
  ///
  /// In en, this message translates to:
  /// **'No languages available'**
  String get mangaTranslationNoLanguages;

  /// No description provided for @mangaTranslationNoLanguageMatch.
  ///
  /// In en, this message translates to:
  /// **'No matching languages'**
  String get mangaTranslationNoLanguageMatch;

  /// No description provided for @mangaTranslationAppearance.
  ///
  /// In en, this message translates to:
  /// **'Manga translation appearance'**
  String get mangaTranslationAppearance;

  /// No description provided for @mangaTranslationAppearanceSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Text size, text colour and background'**
  String get mangaTranslationAppearanceSubtitle;

  /// No description provided for @mangaTranslationBackgroundColour.
  ///
  /// In en, this message translates to:
  /// **'Background colour'**
  String get mangaTranslationBackgroundColour;

  /// No description provided for @mangaTranslationBackgroundOpacity.
  ///
  /// In en, this message translates to:
  /// **'Background opacity'**
  String get mangaTranslationBackgroundOpacity;

  /// No description provided for @mangaTranslationPreview.
  ///
  /// In en, this message translates to:
  /// **'Translation preview'**
  String get mangaTranslationPreview;

  /// No description provided for @mangaTranslationAppearanceFitNote.
  ///
  /// In en, this message translates to:
  /// **'Long text may scale down to stay inside its detected area and avoid overlap.'**
  String get mangaTranslationAppearanceFitNote;

  /// No description provided for @mangaTranslationShowOriginal.
  ///
  /// In en, this message translates to:
  /// **'Show original page'**
  String get mangaTranslationShowOriginal;

  /// No description provided for @mangaTranslationShowTranslations.
  ///
  /// In en, this message translates to:
  /// **'Show translations'**
  String get mangaTranslationShowTranslations;

  /// No description provided for @androidPlayerCache.
  ///
  /// In en, this message translates to:
  /// **'Android player cache'**
  String get androidPlayerCache;

  /// No description provided for @androidPlayerCacheSummary.
  ///
  /// In en, this message translates to:
  /// **'Optional memory and storage caching'**
  String get androidPlayerCacheSummary;

  /// No description provided for @androidPlayerCacheNote.
  ///
  /// In en, this message translates to:
  /// **'Normal buffering is automatic; extra cache is separate. Applies to direct video streams in the experimental Android player. HLS/DASH keep their current buffering. Changes apply when you open the player again.'**
  String get androidPlayerCacheNote;

  /// No description provided for @androidNativeCache.
  ///
  /// In en, this message translates to:
  /// **'Android Player Native Memory (Experimental)'**
  String get androidNativeCache;

  /// No description provided for @androidNativeCacheDescription.
  ///
  /// In en, this message translates to:
  /// **'Keep playback buffers in native memory instead of the Java heap, so large files can buffer further without memory pressure. Use more RAM.'**
  String get androidNativeCacheDescription;

  /// No description provided for @androidNativeCacheUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Native memory caching is unavailable on this device.'**
  String get androidNativeCacheUnavailable;

  /// No description provided for @androidDiskCache.
  ///
  /// In en, this message translates to:
  /// **'VOD Disk Cache'**
  String get androidDiskCache;

  /// No description provided for @androidDiskCacheDescription.
  ///
  /// In en, this message translates to:
  /// **'Save the current progressive stream to disk. Seek-back stays instant past the memory buffer and short network drops keep playing. HLS and DASH are not cached.'**
  String get androidDiskCacheDescription;

  /// No description provided for @androidCacheClear.
  ///
  /// In en, this message translates to:
  /// **'Clear playback cache'**
  String get androidCacheClear;

  /// No description provided for @androidCacheClearBusy.
  ///
  /// In en, this message translates to:
  /// **'Close the Android player before clearing its playback cache.'**
  String get androidCacheClearBusy;

  /// No description provided for @androidCacheUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Could not read the playback cache. Try opening this page again.'**
  String get androidCacheUnavailable;

  /// No description provided for @autoPlayerFallback.
  ///
  /// In en, this message translates to:
  /// **'Auto-switch player'**
  String get autoPlayerFallback;

  /// No description provided for @autoPlayerFallbackDescription.
  ///
  /// In en, this message translates to:
  /// **'Experimental · Retry failed playback'**
  String get autoPlayerFallbackDescription;

  /// No description provided for @ambientPlayer.
  ///
  /// In en, this message translates to:
  /// **'Ambient player screen'**
  String get ambientPlayer;

  /// No description provided for @ambientPlayerDescription.
  ///
  /// In en, this message translates to:
  /// **'Tinted glow behind the portrait player, matched to the video'**
  String get ambientPlayerDescription;

  /// No description provided for @danmakuComments.
  ///
  /// In en, this message translates to:
  /// **'Danmaku comments'**
  String get danmakuComments;

  /// No description provided for @danmakuCommentsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Scrolling comments over the video. Off by default; never shown for Kids profiles or in incognito.'**
  String get danmakuCommentsSubtitle;

  /// No description provided for @danmakuCommentsUnavailableSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Unavailable for Kids profiles, in incognito, or before your profile loads.'**
  String get danmakuCommentsUnavailableSubtitle;

  /// No description provided for @danmakuNoSourceSubtitle.
  ///
  /// In en, this message translates to:
  /// **'No comment source is available yet, so danmaku cannot be turned on.'**
  String get danmakuNoSourceSubtitle;

  /// No description provided for @portraitVideoEdgeToEdge.
  ///
  /// In en, this message translates to:
  /// **'Edge-to-edge portrait video'**
  String get portraitVideoEdgeToEdge;

  /// No description provided for @customPosterSection.
  ///
  /// In en, this message translates to:
  /// **'Custom Poster Source'**
  String get customPosterSection;

  /// No description provided for @customPosterUse.
  ///
  /// In en, this message translates to:
  /// **'Use custom posters'**
  String get customPosterUse;

  /// No description provided for @customPosterUseSub.
  ///
  /// In en, this message translates to:
  /// **'Replace posters with art from an external service'**
  String get customPosterUseSub;

  /// No description provided for @customPosterHideLabels.
  ///
  /// In en, this message translates to:
  /// **'Hide labels on custom posters'**
  String get customPosterHideLabels;

  /// No description provided for @customPosterHideLabelsSub.
  ///
  /// In en, this message translates to:
  /// **'Custom art often includes its own ratings — hide our badges so they do not overlap'**
  String get customPosterHideLabelsSub;

  /// No description provided for @customPosterHelp.
  ///
  /// In en, this message translates to:
  /// **'Enter a poster URL pattern from an external service (e.g. RPDB, PostersPlus). Placeholders like {examples} are replaced per title. If a placeholder has no value, the original poster is kept.'**
  String customPosterHelp(String examples);

  /// No description provided for @customPosterUrlLabel.
  ///
  /// In en, this message translates to:
  /// **'URL pattern'**
  String get customPosterUrlLabel;

  /// No description provided for @customPosterActive.
  ///
  /// In en, this message translates to:
  /// **'Custom poster source is active'**
  String get customPosterActive;

  /// No description provided for @customPosterApplyTo.
  ///
  /// In en, this message translates to:
  /// **'Apply custom posters to'**
  String get customPosterApplyTo;

  /// No description provided for @customPosterPlaceholders.
  ///
  /// In en, this message translates to:
  /// **'Supported placeholders: {list}. Optional form: {optional}. Pipe syntax: {pipe}.'**
  String customPosterPlaceholders(String list, String optional, String pipe);

  /// No description provided for @customPosterSurfaceHome.
  ///
  /// In en, this message translates to:
  /// **'Home rows'**
  String get customPosterSurfaceHome;

  /// No description provided for @customPosterSurfaceContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue Watching'**
  String get customPosterSurfaceContinue;

  /// No description provided for @customPosterSurfaceCollections.
  ///
  /// In en, this message translates to:
  /// **'Collections'**
  String get customPosterSurfaceCollections;

  /// No description provided for @customPosterSurfaceLibrary.
  ///
  /// In en, this message translates to:
  /// **'My List / Library'**
  String get customPosterSurfaceLibrary;

  /// No description provided for @customPosterSurfaceSearch.
  ///
  /// In en, this message translates to:
  /// **'Search results'**
  String get customPosterSurfaceSearch;

  /// No description provided for @customPosterSurfaceDetails.
  ///
  /// In en, this message translates to:
  /// **'Detail screen (Recommendations, Relations)'**
  String get customPosterSurfaceDetails;

  /// No description provided for @customBuffer.
  ///
  /// In en, this message translates to:
  /// **'Custom Playback Buffers'**
  String get customBuffer;

  /// No description provided for @customBufferSummaryOn.
  ///
  /// In en, this message translates to:
  /// **'On — your own values'**
  String get customBufferSummaryOn;

  /// No description provided for @customBufferSummaryOff.
  ///
  /// In en, this message translates to:
  /// **'Off — default buffer'**
  String get customBufferSummaryOff;

  /// No description provided for @customBufferDescription.
  ///
  /// In en, this message translates to:
  /// **'Override the player buffer. When off, the player uses its normal buffer.'**
  String get customBufferDescription;

  /// No description provided for @customBufferWarning.
  ///
  /// In en, this message translates to:
  /// **'These values change how much is buffered before and during playback. A value that is too small can stall, and one that is too large can use more memory.'**
  String get customBufferWarning;

  /// No description provided for @customBufMin.
  ///
  /// In en, this message translates to:
  /// **'Min Buffer'**
  String get customBufMin;

  /// No description provided for @customBufMax.
  ///
  /// In en, this message translates to:
  /// **'Max Buffer'**
  String get customBufMax;

  /// No description provided for @customBufStart.
  ///
  /// In en, this message translates to:
  /// **'Start Buffer'**
  String get customBufStart;

  /// No description provided for @customBufRebuffer.
  ///
  /// In en, this message translates to:
  /// **'Buffer After Stall'**
  String get customBufRebuffer;

  /// No description provided for @customBufBack.
  ///
  /// In en, this message translates to:
  /// **'Back Buffer'**
  String get customBufBack;

  /// No description provided for @customBufMemory.
  ///
  /// In en, this message translates to:
  /// **'Target Buffer Size'**
  String get customBufMemory;

  /// No description provided for @customBufNote.
  ///
  /// In en, this message translates to:
  /// **'Start buffer and buffer after a stall apply to the Android player. The mpv player uses the maximum buffer and the memory limit.'**
  String get customBufNote;

  /// No description provided for @bufferAndCache.
  ///
  /// In en, this message translates to:
  /// **'Buffer and cache'**
  String get bufferAndCache;

  /// No description provided for @bufferAndCacheSummary.
  ///
  /// In en, this message translates to:
  /// **'Memory, buffering, and disk cache'**
  String get bufferAndCacheSummary;

  /// No description provided for @bufferSectionMemory.
  ///
  /// In en, this message translates to:
  /// **'Memory cache'**
  String get bufferSectionMemory;

  /// No description provided for @bufferSectionBuffer.
  ///
  /// In en, this message translates to:
  /// **'Buffer'**
  String get bufferSectionBuffer;

  /// No description provided for @bufferSectionDisk.
  ///
  /// In en, this message translates to:
  /// **'Disk cache'**
  String get bufferSectionDisk;

  /// No description provided for @bufferMemoryInfo.
  ///
  /// In en, this message translates to:
  /// **'Device memory: {gb} GB. Safe buffer limit: {mb} MB.'**
  String bufferMemoryInfo(String gb, String mb);

  /// No description provided for @bufferCacheSize.
  ///
  /// In en, this message translates to:
  /// **'Cache Size'**
  String get bufferCacheSize;

  /// No description provided for @bufferResetDefaults.
  ///
  /// In en, this message translates to:
  /// **'Reset to defaults'**
  String get bufferResetDefaults;

  /// No description provided for @ttsListen.
  ///
  /// In en, this message translates to:
  /// **'Listen'**
  String get ttsListen;

  /// No description provided for @ttsBackToReading.
  ///
  /// In en, this message translates to:
  /// **'Back to reading'**
  String get ttsBackToReading;

  /// No description provided for @ttsPreviousSentence.
  ///
  /// In en, this message translates to:
  /// **'Previous sentence'**
  String get ttsPreviousSentence;

  /// No description provided for @ttsNextSentence.
  ///
  /// In en, this message translates to:
  /// **'Next sentence'**
  String get ttsNextSentence;

  /// No description provided for @ttsPlaybackSpeed.
  ///
  /// In en, this message translates to:
  /// **'Playback speed'**
  String get ttsPlaybackSpeed;

  /// No description provided for @ttsMinutes.
  ///
  /// In en, this message translates to:
  /// **'{count} minutes'**
  String ttsMinutes(int count);

  /// No description provided for @ttsEndOfChapter.
  ///
  /// In en, this message translates to:
  /// **'End of chapter'**
  String get ttsEndOfChapter;

  /// No description provided for @ttsNamePronunciations.
  ///
  /// In en, this message translates to:
  /// **'Name pronunciations'**
  String get ttsNamePronunciations;

  /// No description provided for @ttsNameHint.
  ///
  /// In en, this message translates to:
  /// **'Name=pronunciation'**
  String get ttsNameHint;

  /// No description provided for @ttsVoiceFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t start the system voice.'**
  String get ttsVoiceFailed;

  /// No description provided for @ttsVoiceFailedRetry.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t start the system voice. Tap Play to retry.'**
  String get ttsVoiceFailedRetry;

  /// No description provided for @ttsNoText.
  ///
  /// In en, this message translates to:
  /// **'This chapter has no text to read aloud.'**
  String get ttsNoText;

  /// No description provided for @ttsVoice.
  ///
  /// In en, this message translates to:
  /// **'Voice'**
  String get ttsVoice;

  /// No description provided for @ttsSystemVoice.
  ///
  /// In en, this message translates to:
  /// **'Phone voice'**
  String get ttsSystemVoice;

  /// No description provided for @ttsVoiceDownloadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t download the voice. Check your connection and try again.'**
  String get ttsVoiceDownloadFailed;

  /// No description provided for @ttsVoiceUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This voice isn’t available on this device. Using the phone voice.'**
  String get ttsVoiceUnavailable;

  /// No description provided for @ttsFemale.
  ///
  /// In en, this message translates to:
  /// **'Female'**
  String get ttsFemale;

  /// No description provided for @ttsMale.
  ///
  /// In en, this message translates to:
  /// **'Male'**
  String get ttsMale;

  /// No description provided for @ttsNeutral.
  ///
  /// In en, this message translates to:
  /// **'Neutral'**
  String get ttsNeutral;

  /// No description provided for @ttsAllVoices.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get ttsAllVoices;

  /// No description provided for @ttsRemoveVoice.
  ///
  /// In en, this message translates to:
  /// **'Remove download'**
  String get ttsRemoveVoice;

  /// No description provided for @ttsVoiceSheetHint.
  ///
  /// In en, this message translates to:
  /// **'Each voice downloads once (about {mb} MB) and then works offline.'**
  String ttsVoiceSheetHint(int mb);

  /// No description provided for @ttsEngineNote.
  ///
  /// In en, this message translates to:
  /// **'The first one also downloads a {mb} MB engine.'**
  String ttsEngineNote(int mb);

  /// No description provided for @ttsDownload.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get ttsDownload;

  /// No description provided for @ttsNames.
  ///
  /// In en, this message translates to:
  /// **'Names'**
  String get ttsNames;

  /// No description provided for @ttsReader.
  ///
  /// In en, this message translates to:
  /// **'Reader'**
  String get ttsReader;

  /// No description provided for @ttsUnpacking.
  ///
  /// In en, this message translates to:
  /// **'Unpacking…'**
  String get ttsUnpacking;

  /// No description provided for @ttsStartingVoice.
  ///
  /// In en, this message translates to:
  /// **'Starting voice…'**
  String get ttsStartingVoice;

  /// No description provided for @ttsDownloadingPercent.
  ///
  /// In en, this message translates to:
  /// **'Downloading {percent}%'**
  String ttsDownloadingPercent(int percent);

  /// No description provided for @bufferSectionPrefetch.
  ///
  /// In en, this message translates to:
  /// **'Prefetch & pre-caching'**
  String get bufferSectionPrefetch;

  /// No description provided for @cacheNextEpisodeEarly.
  ///
  /// In en, this message translates to:
  /// **'Cache next episode early'**
  String get cacheNextEpisodeEarly;

  /// No description provided for @cacheNextEpisodeEarlyDescription.
  ///
  /// In en, this message translates to:
  /// **'Get the next episode ready near the end of this one so it starts faster. Uses a little data.'**
  String get cacheNextEpisodeEarlyDescription;

  /// No description provided for @nextUpHeader.
  ///
  /// In en, this message translates to:
  /// **'UP NEXT · {seconds}s'**
  String nextUpHeader(int seconds);

  /// No description provided for @nextUpEpisodePrefix.
  ///
  /// In en, this message translates to:
  /// **'Ep {number}'**
  String nextUpEpisodePrefix(String number);

  /// No description provided for @nextEpisodeCountdown.
  ///
  /// In en, this message translates to:
  /// **'Next Episode countdown'**
  String get nextEpisodeCountdown;

  /// No description provided for @showNextEpisodePopup.
  ///
  /// In en, this message translates to:
  /// **'Show Next Episode popup'**
  String get showNextEpisodePopup;

  /// No description provided for @showNextEpisodePopupDescription.
  ///
  /// In en, this message translates to:
  /// **'Show a countdown card near the end of an episode, before the next one starts. Needs autoplay next.'**
  String get showNextEpisodePopupDescription;

  /// No description provided for @remainingMinutesLeft.
  ///
  /// In en, this message translates to:
  /// **'{minutes}m left'**
  String remainingMinutesLeft(int minutes);

  /// No description provided for @remainingHoursMinutesLeft.
  ///
  /// In en, this message translates to:
  /// **'{hours}h {minutes}m left'**
  String remainingHoursMinutesLeft(int hours, int minutes);

  /// No description provided for @remainingHoursLeft.
  ///
  /// In en, this message translates to:
  /// **'{hours}h left'**
  String remainingHoursLeft(int hours);

  /// No description provided for @continueSeasonEpisode.
  ///
  /// In en, this message translates to:
  /// **'S{season} E{episode}'**
  String continueSeasonEpisode(int season, String episode);

  /// No description provided for @watchNow.
  ///
  /// In en, this message translates to:
  /// **'Watch Now'**
  String get watchNow;

  /// No description provided for @viewDetails.
  ///
  /// In en, this message translates to:
  /// **'View Details'**
  String get viewDetails;

  /// No description provided for @suggestedRepositories.
  ///
  /// In en, this message translates to:
  /// **'Suggested repositories'**
  String get suggestedRepositories;

  /// No description provided for @suggestedRepoAlreadyAdded.
  ///
  /// In en, this message translates to:
  /// **'Added'**
  String get suggestedRepoAlreadyAdded;

  /// No description provided for @suggestedRepoContainsNsfw.
  ///
  /// In en, this message translates to:
  /// **'Contains 18+'**
  String get suggestedRepoContainsNsfw;

  /// No description provided for @suggestedRepoNsfwUnmarked.
  ///
  /// In en, this message translates to:
  /// **'18+ not marked'**
  String get suggestedRepoNsfwUnmarked;

  /// No description provided for @suggestedKindStreaming.
  ///
  /// In en, this message translates to:
  /// **'Streaming'**
  String get suggestedKindStreaming;

  /// No description provided for @suggestedKindManga.
  ///
  /// In en, this message translates to:
  /// **'Manga'**
  String get suggestedKindManga;

  /// No description provided for @suggestedKindNovel.
  ///
  /// In en, this message translates to:
  /// **'Novel'**
  String get suggestedKindNovel;

  /// No description provided for @suggestedGroupIndonesia.
  ///
  /// In en, this message translates to:
  /// **'Indonesian'**
  String get suggestedGroupIndonesia;

  /// No description provided for @suggestedGroupArabic.
  ///
  /// In en, this message translates to:
  /// **'Arabic'**
  String get suggestedGroupArabic;

  /// No description provided for @suggestedGroupFrench.
  ///
  /// In en, this message translates to:
  /// **'French'**
  String get suggestedGroupFrench;

  /// No description provided for @suggestedGroupItalian.
  ///
  /// In en, this message translates to:
  /// **'Italian'**
  String get suggestedGroupItalian;

  /// No description provided for @suggestedGroupGerman.
  ///
  /// In en, this message translates to:
  /// **'German'**
  String get suggestedGroupGerman;

  /// No description provided for @suggestedGroupUkrainian.
  ///
  /// In en, this message translates to:
  /// **'Ukrainian'**
  String get suggestedGroupUkrainian;

  /// No description provided for @suggestedGroupTurkish.
  ///
  /// In en, this message translates to:
  /// **'Turkish'**
  String get suggestedGroupTurkish;

  /// No description provided for @suggestedGroupPortuguese.
  ///
  /// In en, this message translates to:
  /// **'Portuguese'**
  String get suggestedGroupPortuguese;

  /// No description provided for @suggestedGroupSpanish.
  ///
  /// In en, this message translates to:
  /// **'Spanish'**
  String get suggestedGroupSpanish;

  /// No description provided for @suggestedGroupHindi.
  ///
  /// In en, this message translates to:
  /// **'Hindi'**
  String get suggestedGroupHindi;

  /// No description provided for @suggestedGroupBengali.
  ///
  /// In en, this message translates to:
  /// **'Bengali'**
  String get suggestedGroupBengali;

  /// No description provided for @suggestedGroupNordic.
  ///
  /// In en, this message translates to:
  /// **'Nordic'**
  String get suggestedGroupNordic;

  /// No description provided for @suggestedGroupGeneral.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get suggestedGroupGeneral;

  /// No description provided for @suggestedGroupSpecial.
  ///
  /// In en, this message translates to:
  /// **'Special'**
  String get suggestedGroupSpecial;

  /// No description provided for @suggestedAddons.
  ///
  /// In en, this message translates to:
  /// **'Suggested addons'**
  String get suggestedAddons;

  /// No description provided for @suggestedStremioFunctionCatalog.
  ///
  /// In en, this message translates to:
  /// **'Catalogues'**
  String get suggestedStremioFunctionCatalog;

  /// No description provided for @suggestedStremioFunctionStream.
  ///
  /// In en, this message translates to:
  /// **'Streams'**
  String get suggestedStremioFunctionStream;

  /// No description provided for @suggestedStremioFunctionSubtitles.
  ///
  /// In en, this message translates to:
  /// **'Subtitles'**
  String get suggestedStremioFunctionSubtitles;

  /// No description provided for @suggestedStremioFunctionMeta.
  ///
  /// In en, this message translates to:
  /// **'Metadata'**
  String get suggestedStremioFunctionMeta;

  /// No description provided for @suggestedStremioConfigurable.
  ///
  /// In en, this message translates to:
  /// **'Configurable'**
  String get suggestedStremioConfigurable;

  /// No description provided for @suggestedStremioFreemium.
  ///
  /// In en, this message translates to:
  /// **'Freemium'**
  String get suggestedStremioFreemium;

  /// No description provided for @suggestedStremioPrivacyNote.
  ///
  /// In en, this message translates to:
  /// **'Addons see your requests and IP address. Only install addons you trust.'**
  String get suggestedStremioPrivacyNote;

  /// No description provided for @suggestedGroupVietnamese.
  ///
  /// In en, this message translates to:
  /// **'Vietnamese'**
  String get suggestedGroupVietnamese;

  /// No description provided for @suggestedRepoCheckAvailability.
  ///
  /// In en, this message translates to:
  /// **'Check availability'**
  String get suggestedRepoCheckAvailability;

  /// No description provided for @suggestedRepoChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get suggestedRepoChecking;

  /// No description provided for @suggestedRepoAvailable.
  ///
  /// In en, this message translates to:
  /// **'Available'**
  String get suggestedRepoAvailable;

  /// No description provided for @suggestedRepoUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Unavailable'**
  String get suggestedRepoUnavailable;

  /// No description provided for @suggestedRepoAvailabilityUnknown.
  ///
  /// In en, this message translates to:
  /// **'Availability unknown'**
  String get suggestedRepoAvailabilityUnknown;

  /// No description provided for @communityExtensionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Community extensions'**
  String get communityExtensionsTitle;

  /// No description provided for @communityExtensionsUnverifiedNotice.
  ///
  /// In en, this message translates to:
  /// **'Unverified: community extensions are not checked by Hutatsu and never install automatically. Download and install only the ones you choose, one by one.'**
  String get communityExtensionsUnverifiedNotice;

  /// No description provided for @communityExtensionUnverified.
  ///
  /// In en, this message translates to:
  /// **'Unverified'**
  String get communityExtensionUnverified;

  /// No description provided for @communityExtensionDownloadInstall.
  ///
  /// In en, this message translates to:
  /// **'Download & install'**
  String get communityExtensionDownloadInstall;

  /// No description provided for @communityExtensionConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Install {name}?'**
  String communityExtensionConfirmTitle(String name);

  /// No description provided for @communityExtensionConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'This community extension is unverified. Hutatsu has only checked its package hash, signing consistency, and a basic scan. Continue only if you trust its source repository.'**
  String get communityExtensionConfirmBody;

  /// No description provided for @communityCatalogFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load the community catalogue.'**
  String get communityCatalogFailed;

  /// No description provided for @communityCatalogEmpty.
  ///
  /// In en, this message translates to:
  /// **'No community extensions to show.'**
  String get communityCatalogEmpty;

  /// No description provided for @communityCatalogHidden.
  ///
  /// In en, this message translates to:
  /// **'Community extensions are unavailable for this profile.'**
  String get communityCatalogHidden;

  /// No description provided for @communityQuarantinedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} quarantined after basic scan'**
  String communityQuarantinedCount(int count);

  /// No description provided for @communityHiddenNsfwCount.
  ///
  /// In en, this message translates to:
  /// **'{count} hidden by the 18+ filter'**
  String communityHiddenNsfwCount(int count);

  /// No description provided for @communityBlockScanPending.
  ///
  /// In en, this message translates to:
  /// **'Waiting for basic scan'**
  String get communityBlockScanPending;

  /// No description provided for @communityBlockSignerChanged.
  ///
  /// In en, this message translates to:
  /// **'Signing key changed — install blocked'**
  String get communityBlockSignerChanged;

  /// No description provided for @communityBlockSignerUnchecked.
  ///
  /// In en, this message translates to:
  /// **'Signing consistency not checked yet'**
  String get communityBlockSignerUnchecked;

  /// No description provided for @communityBlockHashMissing.
  ///
  /// In en, this message translates to:
  /// **'Package hash missing — install blocked'**
  String get communityBlockHashMissing;

  /// No description provided for @communityBlockInstallerUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Installer not available yet'**
  String get communityBlockInstallerUnavailable;

  /// No description provided for @communityBlockNsfw.
  ///
  /// In en, this message translates to:
  /// **'Hidden by the 18+ filter'**
  String get communityBlockNsfw;

  /// No description provided for @communityScanPassed.
  ///
  /// In en, this message translates to:
  /// **'Basic scan passed'**
  String get communityScanPassed;

  /// No description provided for @communityHashPresent.
  ///
  /// In en, this message translates to:
  /// **'Hash listed'**
  String get communityHashPresent;

  /// No description provided for @communitySignerConsistent.
  ///
  /// In en, this message translates to:
  /// **'Signer consistent'**
  String get communitySignerConsistent;

  /// No description provided for @nuvioPlugins.
  ///
  /// In en, this message translates to:
  /// **'Nuvio Plugins'**
  String get nuvioPlugins;

  /// No description provided for @nuvioAddRepository.
  ///
  /// In en, this message translates to:
  /// **'Add repository'**
  String get nuvioAddRepository;

  /// No description provided for @nuvioRepositoryUrl.
  ///
  /// In en, this message translates to:
  /// **'Repository manifest URL'**
  String get nuvioRepositoryUrl;

  /// No description provided for @nuvioPrivacyNote.
  ///
  /// In en, this message translates to:
  /// **'Nuvio scrapers are third-party code. They run only when you switch them on, see the titles you play, and can contact their own servers. Only enable scrapers you trust.'**
  String get nuvioPrivacyNote;

  /// No description provided for @nuvioScrapersEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enable Nuvio scrapers'**
  String get nuvioScrapersEnabled;

  /// No description provided for @nuvioNoRepositories.
  ///
  /// In en, this message translates to:
  /// **'No repositories yet. Add one to get started.'**
  String get nuvioNoRepositories;

  /// No description provided for @nuvioRepositoryAdded.
  ///
  /// In en, this message translates to:
  /// **'Repository added'**
  String get nuvioRepositoryAdded;

  /// No description provided for @nuvioRepositoryRemoved.
  ///
  /// In en, this message translates to:
  /// **'Repository removed'**
  String get nuvioRepositoryRemoved;

  /// No description provided for @nuvioRepositoryRefreshed.
  ///
  /// In en, this message translates to:
  /// **'Repository refreshed'**
  String get nuvioRepositoryRefreshed;

  /// No description provided for @nuvioDisabledByRepository.
  ///
  /// In en, this message translates to:
  /// **'Disabled by repository'**
  String get nuvioDisabledByRepository;

  /// No description provided for @nuvioLimited.
  ///
  /// In en, this message translates to:
  /// **'Limited'**
  String get nuvioLimited;

  /// No description provided for @nuvioOwnSettingsUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Own settings not supported yet'**
  String get nuvioOwnSettingsUnsupported;

  /// No description provided for @nuvioRequestFailed.
  ///
  /// In en, this message translates to:
  /// **'Nuvio request failed'**
  String get nuvioRequestFailed;

  /// No description provided for @nuvioInstallInvalidUrl.
  ///
  /// In en, this message translates to:
  /// **'Enter a public https manifest URL.'**
  String get nuvioInstallInvalidUrl;

  /// No description provided for @nuvioInstallNoUsableScrapers.
  ///
  /// In en, this message translates to:
  /// **'That manifest lists no usable scrapers.'**
  String get nuvioInstallNoUsableScrapers;

  /// No description provided for @nuvioInstallScraperDisabled.
  ///
  /// In en, this message translates to:
  /// **'This scraper is disabled by its repository.'**
  String get nuvioInstallScraperDisabled;

  /// No description provided for @nuvioInstallNotManifest.
  ///
  /// In en, this message translates to:
  /// **'That URL did not return a Nuvio plugin manifest.'**
  String get nuvioInstallNotManifest;

  /// No description provided for @nuvioInstallNotRepositoryManifest.
  ///
  /// In en, this message translates to:
  /// **'That URL is not a Nuvio plugin repository manifest.'**
  String get nuvioInstallNotRepositoryManifest;

  /// No description provided for @nuvioInstallStremioManifest.
  ///
  /// In en, this message translates to:
  /// **'That URL is not a Nuvio plugin repository manifest. Stremio-style addon manifests belong under Stremio addons.'**
  String get nuvioInstallStremioManifest;

  /// No description provided for @nuvioInstallOnlyPublicHttps.
  ///
  /// In en, this message translates to:
  /// **'Only public https URLs can be added.'**
  String get nuvioInstallOnlyPublicHttps;

  /// No description provided for @nuvioInstallRateLimited.
  ///
  /// In en, this message translates to:
  /// **'The host is rate-limiting requests. Try again later.'**
  String get nuvioInstallRateLimited;

  /// No description provided for @nuvioInstallTimedOut.
  ///
  /// In en, this message translates to:
  /// **'The request timed out.'**
  String get nuvioInstallTimedOut;

  /// No description provided for @nuvioInstallFileTooLarge.
  ///
  /// In en, this message translates to:
  /// **'That file is too large.'**
  String get nuvioInstallFileTooLarge;

  /// No description provided for @nuvioInstallHttpStatus.
  ///
  /// In en, this message translates to:
  /// **'The host answered HTTP {status}.'**
  String nuvioInstallHttpStatus(int status);

  /// No description provided for @nuvioInstallRequestFailed.
  ///
  /// In en, this message translates to:
  /// **'The request failed.'**
  String get nuvioInstallRequestFailed;

  /// No description provided for @nuvioInstallTooManyRedirects.
  ///
  /// In en, this message translates to:
  /// **'Too many redirects.'**
  String get nuvioInstallTooManyRedirects;

  /// No description provided for @hayaseInstallNotIndex.
  ///
  /// In en, this message translates to:
  /// **'That URL did not return a Hayase extension index.'**
  String get hayaseInstallNotIndex;

  /// No description provided for @hayaseInstallInvalidUrl.
  ///
  /// In en, this message translates to:
  /// **'Enter a public https Hayase index URL.'**
  String get hayaseInstallInvalidUrl;

  /// No description provided for @hayaseInstallNoSupportedFiltered.
  ///
  /// In en, this message translates to:
  /// **'That index lists no supported extensions ({count} filtered out: only torrent extensions are supported; NZB, subtitle and WebSeed are not).'**
  String hayaseInstallNoSupportedFiltered(int count);

  /// No description provided for @hayaseInstallNoSupported.
  ///
  /// In en, this message translates to:
  /// **'That index lists no supported extensions.'**
  String get hayaseInstallNoSupported;

  /// No description provided for @hayaseInstallRefreshKept.
  ///
  /// In en, this message translates to:
  /// **'That index could not be refreshed; the installed copy was kept.'**
  String get hayaseInstallRefreshKept;

  /// No description provided for @hayaseInstallRepositoryRemoved.
  ///
  /// In en, this message translates to:
  /// **'This repository was removed.'**
  String get hayaseInstallRepositoryRemoved;

  /// No description provided for @hayaseInstallExtensionGone.
  ///
  /// In en, this message translates to:
  /// **'This extension is no longer in the repository.'**
  String get hayaseInstallExtensionGone;

  /// No description provided for @hayaseInstallFlaggedToggleOff.
  ///
  /// In en, this message translates to:
  /// **'This extension is flagged 18+ and the 18+ sources toggle is off.'**
  String get hayaseInstallFlaggedToggleOff;

  /// No description provided for @hayaseInstallCodeTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The extension code is too large.'**
  String get hayaseInstallCodeTooLarge;

  /// No description provided for @hayaseInstallNoSourceExport.
  ///
  /// In en, this message translates to:
  /// **'This extension does not export a Hayase source.'**
  String get hayaseInstallNoSourceExport;

  /// No description provided for @hayaseInstallOnlyPublicHttps.
  ///
  /// In en, this message translates to:
  /// **'Only public https URLs can be added.'**
  String get hayaseInstallOnlyPublicHttps;

  /// No description provided for @hayaseInstallRateLimited.
  ///
  /// In en, this message translates to:
  /// **'The host is rate-limiting requests. Try again later.'**
  String get hayaseInstallRateLimited;

  /// No description provided for @hayaseInstallTimedOut.
  ///
  /// In en, this message translates to:
  /// **'The request timed out.'**
  String get hayaseInstallTimedOut;

  /// No description provided for @hayaseInstallFileTooLarge.
  ///
  /// In en, this message translates to:
  /// **'That file is too large.'**
  String get hayaseInstallFileTooLarge;

  /// No description provided for @hayaseInstallHttpStatus.
  ///
  /// In en, this message translates to:
  /// **'The host answered HTTP {status}.'**
  String hayaseInstallHttpStatus(int status);

  /// No description provided for @hayaseInstallRequestFailed.
  ///
  /// In en, this message translates to:
  /// **'The request failed.'**
  String get hayaseInstallRequestFailed;

  /// No description provided for @hayaseInstallTooManyRedirects.
  ///
  /// In en, this message translates to:
  /// **'Too many redirects.'**
  String get hayaseInstallTooManyRedirects;

  /// No description provided for @seanimeInstallInvalidUrl.
  ///
  /// In en, this message translates to:
  /// **'Enter a public https marketplace or manifest URL.'**
  String get seanimeInstallInvalidUrl;

  /// No description provided for @seanimeInstallNotMarketplace.
  ///
  /// In en, this message translates to:
  /// **'That URL did not return a Seanime marketplace.'**
  String get seanimeInstallNotMarketplace;

  /// No description provided for @seanimeInstallNoSupportedFiltered.
  ///
  /// In en, this message translates to:
  /// **'That marketplace lists no supported extensions ({count} filtered out: only online-stream and manga providers are supported).'**
  String seanimeInstallNoSupportedFiltered(int count);

  /// No description provided for @seanimeInstallNoSupported.
  ///
  /// In en, this message translates to:
  /// **'That marketplace lists no supported extensions.'**
  String get seanimeInstallNoSupported;

  /// No description provided for @seanimeInstallNotManifest.
  ///
  /// In en, this message translates to:
  /// **'That URL did not return a Seanime extension manifest.'**
  String get seanimeInstallNotManifest;

  /// No description provided for @seanimeInstallManifestRefreshKept.
  ///
  /// In en, this message translates to:
  /// **'That manifest could not be refreshed; the installed copy was kept.'**
  String get seanimeInstallManifestRefreshKept;

  /// No description provided for @seanimeInstallMarketplaceRefreshKept.
  ///
  /// In en, this message translates to:
  /// **'That marketplace could not be refreshed; the installed copy was kept.'**
  String get seanimeInstallMarketplaceRefreshKept;

  /// No description provided for @seanimeInstallRepositoryRemoved.
  ///
  /// In en, this message translates to:
  /// **'This repository was removed.'**
  String get seanimeInstallRepositoryRemoved;

  /// No description provided for @seanimeInstallExtensionGone.
  ///
  /// In en, this message translates to:
  /// **'This extension is no longer in the repository.'**
  String get seanimeInstallExtensionGone;

  /// No description provided for @seanimeInstallUnsupportedLanguage.
  ///
  /// In en, this message translates to:
  /// **'Unsupported extension language: {detail}.'**
  String seanimeInstallUnsupportedLanguage(String detail);

  /// No description provided for @seanimeInstallFlaggedToggleOff.
  ///
  /// In en, this message translates to:
  /// **'This extension is flagged 18+ and the 18+ sources toggle is off.'**
  String get seanimeInstallFlaggedToggleOff;

  /// No description provided for @seanimeInstallManifestNotJson.
  ///
  /// In en, this message translates to:
  /// **'The extension manifest is not valid JSON.'**
  String get seanimeInstallManifestNotJson;

  /// No description provided for @seanimeInstallCodeTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The extension code is too large.'**
  String get seanimeInstallCodeTooLarge;

  /// No description provided for @seanimeInstallUnsupportedType.
  ///
  /// In en, this message translates to:
  /// **'Unsupported Seanime extension type: {detail}. Only online-stream and manga providers are supported.'**
  String seanimeInstallUnsupportedType(String detail);

  /// No description provided for @seanimeInstallUnsupportedTypeUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unsupported Seanime extension type.'**
  String get seanimeInstallUnsupportedTypeUnknown;

  /// No description provided for @seanimeInstallManifestTypeMismatch.
  ///
  /// In en, this message translates to:
  /// **'The extension manifest type does not match its marketplace entry.'**
  String get seanimeInstallManifestTypeMismatch;

  /// No description provided for @seanimeInstallManifestNoId.
  ///
  /// In en, this message translates to:
  /// **'The extension manifest has no id.'**
  String get seanimeInstallManifestNoId;

  /// No description provided for @seanimeInstallManifestIdMismatch.
  ///
  /// In en, this message translates to:
  /// **'The extension manifest id does not match its marketplace entry.'**
  String get seanimeInstallManifestIdMismatch;

  /// No description provided for @seanimeInstallManifestNoCode.
  ///
  /// In en, this message translates to:
  /// **'The extension manifest carries no code.'**
  String get seanimeInstallManifestNoCode;

  /// No description provided for @seanimeInstallCodeUrlNotPublicHttps.
  ///
  /// In en, this message translates to:
  /// **'The extension code URL is not a public https URL.'**
  String get seanimeInstallCodeUrlNotPublicHttps;

  /// No description provided for @seanimeInstallOnlyPublicHttps.
  ///
  /// In en, this message translates to:
  /// **'Only public https URLs can be added.'**
  String get seanimeInstallOnlyPublicHttps;

  /// No description provided for @seanimeInstallRateLimited.
  ///
  /// In en, this message translates to:
  /// **'The host is rate-limiting requests. Try again later.'**
  String get seanimeInstallRateLimited;

  /// No description provided for @seanimeInstallTimedOut.
  ///
  /// In en, this message translates to:
  /// **'The request timed out.'**
  String get seanimeInstallTimedOut;

  /// No description provided for @seanimeInstallFileTooLarge.
  ///
  /// In en, this message translates to:
  /// **'That file is too large.'**
  String get seanimeInstallFileTooLarge;

  /// No description provided for @seanimeInstallHttpStatus.
  ///
  /// In en, this message translates to:
  /// **'The host answered HTTP {status}.'**
  String seanimeInstallHttpStatus(int status);

  /// No description provided for @seanimeInstallRequestFailed.
  ///
  /// In en, this message translates to:
  /// **'The request failed.'**
  String get seanimeInstallRequestFailed;

  /// No description provided for @seanimeInstallTooManyRedirects.
  ///
  /// In en, this message translates to:
  /// **'Too many redirects.'**
  String get seanimeInstallTooManyRedirects;

  /// No description provided for @shosetsuInstallInvalidUrl.
  ///
  /// In en, this message translates to:
  /// **'Enter a public https Shosetsu repository URL.'**
  String get shosetsuInstallInvalidUrl;

  /// No description provided for @shosetsuInstallNoUsable.
  ///
  /// In en, this message translates to:
  /// **'That repository lists no usable Shosetsu extensions.'**
  String get shosetsuInstallNoUsable;

  /// No description provided for @shosetsuInstallRefreshKept.
  ///
  /// In en, this message translates to:
  /// **'That repository could not be refreshed; the installed copy was kept.'**
  String get shosetsuInstallRefreshKept;

  /// No description provided for @shosetsuInstallRepositoryRemoved.
  ///
  /// In en, this message translates to:
  /// **'This repository was removed.'**
  String get shosetsuInstallRepositoryRemoved;

  /// No description provided for @shosetsuInstallExtensionGone.
  ///
  /// In en, this message translates to:
  /// **'This extension is no longer in the repository.'**
  String get shosetsuInstallExtensionGone;

  /// No description provided for @shosetsuInstallLibraryVersionUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This extension needs Shosetsu library {version}; this host supports {supported}.'**
  String shosetsuInstallLibraryVersionUnsupported(
    String version,
    String supported,
  );

  /// No description provided for @shosetsuInstallFlaggedToggleOff.
  ///
  /// In en, this message translates to:
  /// **'This extension is flagged 18+ and the 18+ sources toggle is off.'**
  String get shosetsuInstallFlaggedToggleOff;

  /// No description provided for @shosetsuInstallExtensionHashMismatch.
  ///
  /// In en, this message translates to:
  /// **'The downloaded extension does not match its declared hash.'**
  String get shosetsuInstallExtensionHashMismatch;

  /// No description provided for @shosetsuInstallLibraryHashMismatch.
  ///
  /// In en, this message translates to:
  /// **'The downloaded library does not match its declared hash.'**
  String get shosetsuInstallLibraryHashMismatch;

  /// No description provided for @shosetsuInstallNoUsableDownloadUrl.
  ///
  /// In en, this message translates to:
  /// **'This extension has no usable download URL.'**
  String get shosetsuInstallNoUsableDownloadUrl;

  /// No description provided for @shosetsuInstallNoHeader.
  ///
  /// In en, this message translates to:
  /// **'This extension has no Shosetsu header.'**
  String get shosetsuInstallNoHeader;

  /// No description provided for @shosetsuInstallHeaderIncomplete.
  ///
  /// In en, this message translates to:
  /// **'The extension header does not declare its id, version and library version.'**
  String get shosetsuInstallHeaderIncomplete;

  /// No description provided for @shosetsuInstallHeaderIdMismatch.
  ///
  /// In en, this message translates to:
  /// **'The extension header id does not match the index.'**
  String get shosetsuInstallHeaderIdMismatch;

  /// No description provided for @shosetsuInstallHeaderVersionMismatch.
  ///
  /// In en, this message translates to:
  /// **'The extension header version does not match the index.'**
  String get shosetsuInstallHeaderVersionMismatch;

  /// No description provided for @shosetsuInstallHeaderLibraryVersionMismatch.
  ///
  /// In en, this message translates to:
  /// **'The extension header library version does not match the index.'**
  String get shosetsuInstallHeaderLibraryVersionMismatch;

  /// No description provided for @shosetsuInstallMissingLibrary.
  ///
  /// In en, this message translates to:
  /// **'MissingExtensionLibrary: {detail}'**
  String shosetsuInstallMissingLibrary(String detail);

  /// No description provided for @shosetsuInstallNotIndex.
  ///
  /// In en, this message translates to:
  /// **'That URL did not return a Shosetsu repository index.'**
  String get shosetsuInstallNotIndex;

  /// No description provided for @shosetsuInstallOnlyPublicHttps.
  ///
  /// In en, this message translates to:
  /// **'Only public https URLs can be added.'**
  String get shosetsuInstallOnlyPublicHttps;

  /// No description provided for @shosetsuInstallRateLimited.
  ///
  /// In en, this message translates to:
  /// **'The host is rate-limiting requests. Try again later.'**
  String get shosetsuInstallRateLimited;

  /// No description provided for @shosetsuInstallTimedOut.
  ///
  /// In en, this message translates to:
  /// **'The request timed out.'**
  String get shosetsuInstallTimedOut;

  /// No description provided for @shosetsuInstallFileTooLarge.
  ///
  /// In en, this message translates to:
  /// **'That file is too large.'**
  String get shosetsuInstallFileTooLarge;

  /// No description provided for @shosetsuInstallHttpStatus.
  ///
  /// In en, this message translates to:
  /// **'The host answered HTTP {status}.'**
  String shosetsuInstallHttpStatus(int status);

  /// No description provided for @shosetsuInstallRequestFailed.
  ///
  /// In en, this message translates to:
  /// **'The request failed.'**
  String get shosetsuInstallRequestFailed;

  /// No description provided for @shosetsuInstallTooManyRedirects.
  ///
  /// In en, this message translates to:
  /// **'Too many redirects.'**
  String get shosetsuInstallTooManyRedirects;

  /// No description provided for @nuvioScrapersCount.
  ///
  /// In en, this message translates to:
  /// **'{count} scrapers'**
  String nuvioScrapersCount(int count);

  /// No description provided for @stremioDirectoryTitle.
  ///
  /// In en, this message translates to:
  /// **'Addon directory'**
  String get stremioDirectoryTitle;

  /// No description provided for @stremioDirectoryBrowse.
  ///
  /// In en, this message translates to:
  /// **'Browse addon directory'**
  String get stremioDirectoryBrowse;

  /// No description provided for @stremioDirectoryNote.
  ///
  /// In en, this message translates to:
  /// **'A searchable list of documented addons. Nothing is installed or fetched until you tap an addon or its Check button. Badges marked suspected come from the name only and are not verified.'**
  String get stremioDirectoryNote;

  /// No description provided for @stremioDirectorySearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search name or host'**
  String get stremioDirectorySearchHint;

  /// No description provided for @stremioDirectoryCount.
  ///
  /// In en, this message translates to:
  /// **'{count} addons'**
  String stremioDirectoryCount(int count);

  /// No description provided for @stremioDirectoryEmpty.
  ///
  /// In en, this message translates to:
  /// **'The addon directory is empty.'**
  String get stremioDirectoryEmpty;

  /// No description provided for @stremioDirectoryNoResults.
  ///
  /// In en, this message translates to:
  /// **'No addons match your search or filter.'**
  String get stremioDirectoryNoResults;

  /// No description provided for @stremioDirectoryLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'The addon directory could not be loaded. Adding an addon by URL still works.'**
  String get stremioDirectoryLoadFailed;

  /// No description provided for @stremioDirectoryChipIndonesia.
  ///
  /// In en, this message translates to:
  /// **'Indonesia (from name)'**
  String get stremioDirectoryChipIndonesia;

  /// No description provided for @stremioDirectoryChipSubtitles.
  ///
  /// In en, this message translates to:
  /// **'Subtitles (from name)'**
  String get stremioDirectoryChipSubtitles;

  /// No description provided for @stremioDirectoryBadgeRecommended.
  ///
  /// In en, this message translates to:
  /// **'Recommended'**
  String get stremioDirectoryBadgeRecommended;

  /// No description provided for @stremioDirectoryBadgeAdult.
  ///
  /// In en, this message translates to:
  /// **'18+'**
  String get stremioDirectoryBadgeAdult;

  /// No description provided for @stremioDirectoryBadgeAdultSuspected.
  ///
  /// In en, this message translates to:
  /// **'18+ (suspected)'**
  String get stremioDirectoryBadgeAdultSuspected;

  /// No description provided for @stremioDirectoryBadgeP2p.
  ///
  /// In en, this message translates to:
  /// **'P2P'**
  String get stremioDirectoryBadgeP2p;

  /// No description provided for @stremioDirectoryBadgeP2pSuspected.
  ///
  /// In en, this message translates to:
  /// **'P2P (suspected)'**
  String get stremioDirectoryBadgeP2pSuspected;

  /// No description provided for @stremioDirectoryBadgeConfig.
  ///
  /// In en, this message translates to:
  /// **'Needs configuration'**
  String get stremioDirectoryBadgeConfig;

  /// No description provided for @stremioDirectoryBadgeConfigSuspected.
  ///
  /// In en, this message translates to:
  /// **'Needs configuration (suspected)'**
  String get stremioDirectoryBadgeConfigSuspected;

  /// No description provided for @stremioDirectoryBadgeOutdated.
  ///
  /// In en, this message translates to:
  /// **'Outdated (from name)'**
  String get stremioDirectoryBadgeOutdated;

  /// No description provided for @stremioDirectoryCheck.
  ///
  /// In en, this message translates to:
  /// **'Check'**
  String get stremioDirectoryCheck;

  /// No description provided for @stremioDirectoryPlaceholderTitle.
  ///
  /// In en, this message translates to:
  /// **'Placeholder configuration'**
  String get stremioDirectoryPlaceholderTitle;

  /// No description provided for @stremioDirectoryPlaceholderBody.
  ///
  /// In en, this message translates to:
  /// **'This addon\'s documented URL contains an empty placeholder configuration, so it may not work until you configure it on the addon\'s own settings page. Install it anyway?'**
  String get stremioDirectoryPlaceholderBody;

  /// No description provided for @stremioDirectoryInstallAnyway.
  ///
  /// In en, this message translates to:
  /// **'Install anyway'**
  String get stremioDirectoryInstallAnyway;

  /// No description provided for @suggestedKindAnimeManga.
  ///
  /// In en, this message translates to:
  /// **'Anime & manga'**
  String get suggestedKindAnimeManga;

  /// No description provided for @seanimeExtensions.
  ///
  /// In en, this message translates to:
  /// **'Seanime Extensions'**
  String get seanimeExtensions;

  /// No description provided for @seanimeAddMarketplace.
  ///
  /// In en, this message translates to:
  /// **'Add marketplace'**
  String get seanimeAddMarketplace;

  /// No description provided for @seanimeMarketplaceUrl.
  ///
  /// In en, this message translates to:
  /// **'Marketplace or manifest URL'**
  String get seanimeMarketplaceUrl;

  /// No description provided for @seanimePrivacyNote.
  ///
  /// In en, this message translates to:
  /// **'Seanime extensions are third-party code. Only online-stream and manga providers are supported; torrent, plugin and custom-source entries are filtered out. An extension runs only when you switch it on, sees the titles you search, play or read, and can contact its own servers. 18+ content is not always marked. Only enable extensions you trust.'**
  String get seanimePrivacyNote;

  /// No description provided for @seanimeExtensionsEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enable Seanime extensions'**
  String get seanimeExtensionsEnabled;

  /// No description provided for @seanimeNoRepositories.
  ///
  /// In en, this message translates to:
  /// **'No marketplaces yet. Add one to get started.'**
  String get seanimeNoRepositories;

  /// No description provided for @seanimeRepositoryAdded.
  ///
  /// In en, this message translates to:
  /// **'Marketplace added'**
  String get seanimeRepositoryAdded;

  /// No description provided for @seanimeRepositoryRemoved.
  ///
  /// In en, this message translates to:
  /// **'Marketplace removed'**
  String get seanimeRepositoryRemoved;

  /// No description provided for @seanimeRepositoryRefreshed.
  ///
  /// In en, this message translates to:
  /// **'Marketplace refreshed'**
  String get seanimeRepositoryRefreshed;

  /// No description provided for @seanimeRequestFailed.
  ///
  /// In en, this message translates to:
  /// **'Seanime request failed'**
  String get seanimeRequestFailed;

  /// No description provided for @seanimeExtensionsCount.
  ///
  /// In en, this message translates to:
  /// **'{count} extensions'**
  String seanimeExtensionsCount(int count);

  /// No description provided for @seanimeFilteredCount.
  ///
  /// In en, this message translates to:
  /// **'{count} not supported (torrent/plugin/custom-source)'**
  String seanimeFilteredCount(int count);

  /// No description provided for @seanimeHiddenNsfwCount.
  ///
  /// In en, this message translates to:
  /// **'{count} hidden (18+ toggle off)'**
  String seanimeHiddenNsfwCount(int count);

  /// No description provided for @seanimeOnlineStream.
  ///
  /// In en, this message translates to:
  /// **'Online stream'**
  String get seanimeOnlineStream;

  /// No description provided for @seanimeConfigure.
  ///
  /// In en, this message translates to:
  /// **'Configure extension'**
  String get seanimeConfigure;

  /// No description provided for @seanimeNeedsConfig.
  ///
  /// In en, this message translates to:
  /// **'Needs configuration'**
  String get seanimeNeedsConfig;

  /// No description provided for @seanimeUnsupportedLanguage.
  ///
  /// In en, this message translates to:
  /// **'Unsupported language'**
  String get seanimeUnsupportedLanguage;

  /// No description provided for @shosetsuExtensions.
  ///
  /// In en, this message translates to:
  /// **'Shosetsu Extensions'**
  String get shosetsuExtensions;

  /// No description provided for @shosetsuAddRepository.
  ///
  /// In en, this message translates to:
  /// **'Add repository'**
  String get shosetsuAddRepository;

  /// No description provided for @shosetsuRepositoryUrl.
  ///
  /// In en, this message translates to:
  /// **'Repository base URL'**
  String get shosetsuRepositoryUrl;

  /// No description provided for @shosetsuPrivacyNote.
  ///
  /// In en, this message translates to:
  /// **'Shosetsu extensions are third-party Lua code. An extension runs only when you switch it on, sees the novels you browse and read, and can contact its own servers. 18+ content is not marked in Shosetsu repositories, and some extensions carry no integrity hash to verify. Only enable extensions you trust.'**
  String get shosetsuPrivacyNote;

  /// No description provided for @shosetsuExtensionsEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enable Shosetsu extensions'**
  String get shosetsuExtensionsEnabled;

  /// No description provided for @shosetsuNoRepositories.
  ///
  /// In en, this message translates to:
  /// **'No repositories yet. Add one to get started.'**
  String get shosetsuNoRepositories;

  /// No description provided for @shosetsuRepositoryAdded.
  ///
  /// In en, this message translates to:
  /// **'Repository added'**
  String get shosetsuRepositoryAdded;

  /// No description provided for @shosetsuRepositoryRemoved.
  ///
  /// In en, this message translates to:
  /// **'Repository removed'**
  String get shosetsuRepositoryRemoved;

  /// No description provided for @shosetsuRepositoryRefreshed.
  ///
  /// In en, this message translates to:
  /// **'Repository refreshed'**
  String get shosetsuRepositoryRefreshed;

  /// No description provided for @shosetsuRequestFailed.
  ///
  /// In en, this message translates to:
  /// **'Shosetsu request failed'**
  String get shosetsuRequestFailed;

  /// No description provided for @shosetsuExtensionsCount.
  ///
  /// In en, this message translates to:
  /// **'{count} extensions'**
  String shosetsuExtensionsCount(int count);

  /// No description provided for @shosetsuHiddenNsfwCount.
  ///
  /// In en, this message translates to:
  /// **'{count} hidden (18+ toggle off)'**
  String shosetsuHiddenNsfwCount(int count);

  /// No description provided for @shosetsuConfigure.
  ///
  /// In en, this message translates to:
  /// **'Configure extension'**
  String get shosetsuConfigure;

  /// No description provided for @shosetsuNeedsConfig.
  ///
  /// In en, this message translates to:
  /// **'Has settings'**
  String get shosetsuNeedsConfig;

  /// No description provided for @shosetsuUnsupportedLibVer.
  ///
  /// In en, this message translates to:
  /// **'Needs Shosetsu library {libVer}'**
  String shosetsuUnsupportedLibVer(String libVer);

  /// No description provided for @shosetsuStaleIndex.
  ///
  /// In en, this message translates to:
  /// **'Showing saved index — couldn\'t refresh'**
  String get shosetsuStaleIndex;

  /// No description provided for @dexTrustTitle.
  ///
  /// In en, this message translates to:
  /// **'Verify extension'**
  String get dexTrustTitle;

  /// No description provided for @dexTrustFirstInstall.
  ///
  /// In en, this message translates to:
  /// **'{name} has never been verified on this device. Its repository does not declare a signer or hash to check against, so installing records its fingerprint now and future changes will be questioned.'**
  String dexTrustFirstInstall(String name);

  /// No description provided for @dexTrustSignerChanged.
  ///
  /// In en, this message translates to:
  /// **'{name} is now signed by a different signer than the one you accepted before (version {oldVersion} to {newVersion}). Only continue if you expected the publisher to change.'**
  String dexTrustSignerChanged(
    String name,
    String oldVersion,
    String newVersion,
  );

  /// No description provided for @dexTrustSignerMissing.
  ///
  /// In en, this message translates to:
  /// **'The signer of {name} could not be read, so continuity with the version you accepted cannot be proven.'**
  String dexTrustSignerMissing(String name);

  /// No description provided for @dexTrustUnsignedUpdate.
  ///
  /// In en, this message translates to:
  /// **'{name} has no signer to check, and its file changed in this update (version {oldVersion} to {newVersion}). Accepting records the new fingerprint.'**
  String dexTrustUnsignedUpdate(
    String name,
    String oldVersion,
    String newVersion,
  );

  /// No description provided for @dexTrustHashChangedUpdate.
  ///
  /// In en, this message translates to:
  /// **'{name} changed in this update (version {oldVersion} to {newVersion}). Its repository does not prove the new file, so accepting records the new fingerprint.'**
  String dexTrustHashChangedUpdate(
    String name,
    String oldVersion,
    String newVersion,
  );

  /// No description provided for @dexTrustLegacy.
  ///
  /// In en, this message translates to:
  /// **'{name} was installed before verification existed and has never been verified on this device. It is not loaded until you accept it here.'**
  String dexTrustLegacy(String name);

  /// No description provided for @dexTrustHashMismatch.
  ///
  /// In en, this message translates to:
  /// **'The file for {name} on this device no longer matches the fingerprint you accepted. It is not loaded until you accept the changed file here.'**
  String dexTrustHashMismatch(String name);

  /// No description provided for @dexTrustFullAccess.
  ///
  /// In en, this message translates to:
  /// **'Extensions run with full access inside the app. Verification only proves continuity, not that an extension is good.'**
  String get dexTrustFullAccess;

  /// No description provided for @dexTrustPermissions.
  ///
  /// In en, this message translates to:
  /// **'Declared permissions:'**
  String get dexTrustPermissions;

  /// No description provided for @dexTrustNoPermissions.
  ///
  /// In en, this message translates to:
  /// **'No declared permissions could be read for this extension.'**
  String get dexTrustNoPermissions;

  /// No description provided for @dexTrustFileHash.
  ///
  /// In en, this message translates to:
  /// **'File fingerprint: {hash}'**
  String dexTrustFileHash(String hash);

  /// No description provided for @dexTrustSigner.
  ///
  /// In en, this message translates to:
  /// **'Signer fingerprint: {hash}'**
  String dexTrustSigner(String hash);

  /// No description provided for @dexTrustRepo.
  ///
  /// In en, this message translates to:
  /// **'Repository: {repo}'**
  String dexTrustRepo(String repo);

  /// No description provided for @dexTrustAccept.
  ///
  /// In en, this message translates to:
  /// **'Trust and install'**
  String get dexTrustAccept;

  /// No description provided for @dexTrustRefusedHash.
  ///
  /// In en, this message translates to:
  /// **'Blocked: the downloaded file does not match the fingerprint declared by its repository.'**
  String get dexTrustRefusedHash;

  /// No description provided for @dexTrustRefusedSigner.
  ///
  /// In en, this message translates to:
  /// **'Blocked: this extension is not signed by the signer its repository declares.'**
  String get dexTrustRefusedSigner;

  /// No description provided for @dexTrustRefusedDowngrade.
  ///
  /// In en, this message translates to:
  /// **'Blocked: downgrading an extension to an older version is not allowed.'**
  String get dexTrustRefusedDowngrade;

  /// No description provided for @dexTrustRefusedUnreadable.
  ///
  /// In en, this message translates to:
  /// **'Blocked: the extension file could not be read or verified.'**
  String get dexTrustRefusedUnreadable;

  /// No description provided for @dexTrustRefusedGeneric.
  ///
  /// In en, this message translates to:
  /// **'Blocked by the extension trust gate. The previous version was kept.'**
  String get dexTrustRefusedGeneric;

  /// No description provided for @dexQuarantineTitle.
  ///
  /// In en, this message translates to:
  /// **'Extensions needing verification'**
  String get dexQuarantineTitle;

  /// No description provided for @dexQuarantineBody.
  ///
  /// In en, this message translates to:
  /// **'These extensions are on this device but are not loaded until you verify each one.'**
  String get dexQuarantineBody;

  /// No description provided for @dexQuarantineVerify.
  ///
  /// In en, this message translates to:
  /// **'Verify'**
  String get dexQuarantineVerify;

  /// No description provided for @dexVerifying.
  ///
  /// In en, this message translates to:
  /// **'Verifying extensions…'**
  String get dexVerifying;

  /// No description provided for @dexTrustUpdateDeferred.
  ///
  /// In en, this message translates to:
  /// **'Some extension updates need your verification in Sources before they can install.'**
  String get dexTrustUpdateDeferred;

  /// No description provided for @dexQuarantineReasonLegacy.
  ///
  /// In en, this message translates to:
  /// **'Installed before verification existed; not loaded until you accept it.'**
  String get dexQuarantineReasonLegacy;

  /// No description provided for @dexQuarantineReasonHashMismatch.
  ///
  /// In en, this message translates to:
  /// **'The file changed since you accepted it; not loaded until you accept the change.'**
  String get dexQuarantineReasonHashMismatch;

  /// No description provided for @dexQuarantineReasonSignerChanged.
  ///
  /// In en, this message translates to:
  /// **'Signed by a different signer than the one you accepted; not loaded until you accept it.'**
  String get dexQuarantineReasonSignerChanged;

  /// No description provided for @dexQuarantineReasonSignerMissing.
  ///
  /// In en, this message translates to:
  /// **'Its signer could not be read, so continuity cannot be proven; not loaded until you accept it.'**
  String get dexQuarantineReasonSignerMissing;

  /// No description provided for @dexQuarantineReasonUnreadable.
  ///
  /// In en, this message translates to:
  /// **'This file could not be read or verified, so it cannot be loaded. Uninstall and reinstall it from its repository.'**
  String get dexQuarantineReasonUnreadable;

  /// No description provided for @dexQuarantineReasonCorrupt.
  ///
  /// In en, this message translates to:
  /// **'The verification records could not be read; not loaded until you accept it again.'**
  String get dexQuarantineReasonCorrupt;

  /// No description provided for @indexCacheStale.
  ///
  /// In en, this message translates to:
  /// **'Showing saved copy — couldn\'t refresh'**
  String get indexCacheStale;

  /// No description provided for @updateCheckUnknown.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t check for updates — showing saved information'**
  String get updateCheckUnknown;

  /// No description provided for @stremioBadgeConfigurationRequired.
  ///
  /// In en, this message translates to:
  /// **'Setup required'**
  String get stremioBadgeConfigurationRequired;

  /// No description provided for @kotatsu.
  ///
  /// In en, this message translates to:
  /// **'Kotatsu'**
  String get kotatsu;

  /// No description provided for @addKotatsuRepo.
  ///
  /// In en, this message translates to:
  /// **'Add Kotatsu repo'**
  String get addKotatsuRepo;

  /// No description provided for @pasteRepoBaseUrlKotatsu.
  ///
  /// In en, this message translates to:
  /// **'Paste the repo\'s base URL — the app finds its index.min.json itself. A link straight to index.min.json works too.'**
  String get pasteRepoBaseUrlKotatsu;

  /// No description provided for @kotatsuUnsupportedRepo.
  ///
  /// In en, this message translates to:
  /// **'Unsupported Kotatsu repository shape. Only the classic plugin JAR index (index.min.json with plugin entries) is supported.'**
  String get kotatsuUnsupportedRepo;

  /// No description provided for @kotatsuRepoLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load this repository.'**
  String get kotatsuRepoLoadFailed;

  /// No description provided for @kotatsuInstallFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t install this plugin. The previous version was kept.'**
  String get kotatsuInstallFailed;

  /// No description provided for @kotatsuInstalledSources.
  ///
  /// In en, this message translates to:
  /// **'Plugin installed: {n} sources. Enable the ones you want in Installed.'**
  String kotatsuInstalledSources(int n);

  /// No description provided for @kotatsuEntrySummary.
  ///
  /// In en, this message translates to:
  /// **'v{version} · {manga} manga sources · {novel} novel (skipped)'**
  String kotatsuEntrySummary(String version, int manga, int novel);

  /// No description provided for @kotatsuNoRepos.
  ///
  /// In en, this message translates to:
  /// **'No Kotatsu repos added yet.\nTap \"Add Kotatsu repo\" to add one.'**
  String get kotatsuNoRepos;

  /// No description provided for @kotatsuNoInstalled.
  ///
  /// In en, this message translates to:
  /// **'No Kotatsu sources installed.'**
  String get kotatsuNoInstalled;

  /// No description provided for @hayaseExtensions.
  ///
  /// In en, this message translates to:
  /// **'Hayase Extensions'**
  String get hayaseExtensions;

  /// No description provided for @hayaseAddIndex.
  ///
  /// In en, this message translates to:
  /// **'Add index'**
  String get hayaseAddIndex;

  /// No description provided for @hayaseIndexUrl.
  ///
  /// In en, this message translates to:
  /// **'Hayase index URL'**
  String get hayaseIndexUrl;

  /// No description provided for @hayasePrivacyNote.
  ///
  /// In en, this message translates to:
  /// **'Hayase extensions are third-party code that find torrent releases. Only torrent extensions are supported; NZB, subtitle and WebSeed entries are filtered out. An extension runs only when you switch it on, sees the titles you search and play, and can contact its own servers. Torrent playback is peer-to-peer and needs the privacy warning accepted first. 18+ content is not always marked. Only enable extensions you trust.'**
  String get hayasePrivacyNote;

  /// No description provided for @hayaseExtensionsEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enable Hayase extensions'**
  String get hayaseExtensionsEnabled;

  /// No description provided for @hayaseNoRepositories.
  ///
  /// In en, this message translates to:
  /// **'No indexes yet. Add one to get started.'**
  String get hayaseNoRepositories;

  /// No description provided for @hayaseRepositoryAdded.
  ///
  /// In en, this message translates to:
  /// **'Index added'**
  String get hayaseRepositoryAdded;

  /// No description provided for @hayaseRepositoryRemoved.
  ///
  /// In en, this message translates to:
  /// **'Index removed'**
  String get hayaseRepositoryRemoved;

  /// No description provided for @hayaseRepositoryRefreshed.
  ///
  /// In en, this message translates to:
  /// **'Index refreshed'**
  String get hayaseRepositoryRefreshed;

  /// No description provided for @hayaseRequestFailed.
  ///
  /// In en, this message translates to:
  /// **'Hayase request failed'**
  String get hayaseRequestFailed;

  /// No description provided for @hayaseExtensionsCount.
  ///
  /// In en, this message translates to:
  /// **'{count} extensions'**
  String hayaseExtensionsCount(int count);

  /// No description provided for @hayaseFilteredCount.
  ///
  /// In en, this message translates to:
  /// **'{count} not supported (NZB/subtitle/WebSeed)'**
  String hayaseFilteredCount(int count);

  /// No description provided for @hayaseHiddenNsfwCount.
  ///
  /// In en, this message translates to:
  /// **'{count} hidden (18+ toggle off)'**
  String hayaseHiddenNsfwCount(int count);

  /// No description provided for @hayaseAndroidOnly.
  ///
  /// In en, this message translates to:
  /// **'Torrent playback and downloads need the Android torrent engine, which this platform does not have. Indexes and extensions can be managed here, but Hayase sources will not appear or play on this device.'**
  String get hayaseAndroidOnly;

  /// No description provided for @hayaseCredentialOptions.
  ///
  /// In en, this message translates to:
  /// **'{count} credential options ignored'**
  String hayaseCredentialOptions(int count);

  /// No description provided for @torrentPrivacyTitle.
  ///
  /// In en, this message translates to:
  /// **'Peer-to-peer privacy'**
  String get torrentPrivacyTitle;

  /// No description provided for @torrentPrivacyBody.
  ///
  /// In en, this message translates to:
  /// **'Torrents connect directly to other people (peers). Your IP address will be visible to peers, trackers and the DHT, and your device uploads pieces while a torrent plays or downloads. Stopping playback, pausing or cancelling a download, turning peer-to-peer off, or switching profile closes the connections; nothing seeds in the background afterwards. A download interrupted by closing the app only resumes for the same profile that allowed peer-to-peer, and a paused download never resumes on its own. Whether torrent use is allowed on your network and under your local law is your responsibility. Allow peer-to-peer for this profile?'**
  String get torrentPrivacyBody;

  /// No description provided for @torrentPrivacyAllow.
  ///
  /// In en, this message translates to:
  /// **'Allow peer-to-peer'**
  String get torrentPrivacyAllow;

  /// No description provided for @torrentPrivacyDecline.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get torrentPrivacyDecline;

  /// No description provided for @torrentPrivacyAllowed.
  ///
  /// In en, this message translates to:
  /// **'Peer-to-peer allowed for this profile'**
  String get torrentPrivacyAllowed;

  /// No description provided for @torrentPrivacyOff.
  ///
  /// In en, this message translates to:
  /// **'Peer-to-peer off for this profile'**
  String get torrentPrivacyOff;

  /// No description provided for @torrentClearCache.
  ///
  /// In en, this message translates to:
  /// **'Clear torrent cache'**
  String get torrentClearCache;

  /// No description provided for @torrentCacheCleared.
  ///
  /// In en, this message translates to:
  /// **'Torrent cache cleared'**
  String get torrentCacheCleared;

  /// No description provided for @suggestedKindMusic.
  ///
  /// In en, this message translates to:
  /// **'Music'**
  String get suggestedKindMusic;

  /// No description provided for @echoExtensions.
  ///
  /// In en, this message translates to:
  /// **'Echo Extensions'**
  String get echoExtensions;

  /// No description provided for @echoMusicExtensions.
  ///
  /// In en, this message translates to:
  /// **'Music extensions'**
  String get echoMusicExtensions;

  /// No description provided for @echoMusicExtensionsAndroidOnly.
  ///
  /// In en, this message translates to:
  /// **'Music extensions (Android only)'**
  String get echoMusicExtensionsAndroidOnly;

  /// No description provided for @echoAddIndex.
  ///
  /// In en, this message translates to:
  /// **'Add index'**
  String get echoAddIndex;

  /// No description provided for @echoIndexUrl.
  ///
  /// In en, this message translates to:
  /// **'Echo index URL'**
  String get echoIndexUrl;

  /// No description provided for @echoPrivacyNote.
  ///
  /// In en, this message translates to:
  /// **'Echo extensions are third-party Android code with full app access. Only music and lyrics extensions are supported; tracker, downloader and non-music entries are filtered out. Tapping Lyrics sends the playing track to a lyrics extension you enabled. An extension is downloaded only when you switch it on, after the trust confirmation, and sees the tracks you search and play. No login is performed and no credentials are given to extensions, so extensions that need an account may not play. 18+ content is not always marked. Only enable extensions you trust.'**
  String get echoPrivacyNote;

  /// No description provided for @echoExtensionsEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enable Echo extensions'**
  String get echoExtensionsEnabled;

  /// No description provided for @echoNoRepositories.
  ///
  /// In en, this message translates to:
  /// **'No indexes yet. Add one to get started.'**
  String get echoNoRepositories;

  /// No description provided for @echoRepositoryAdded.
  ///
  /// In en, this message translates to:
  /// **'Index added'**
  String get echoRepositoryAdded;

  /// No description provided for @repositoryAlreadyInProfile.
  ///
  /// In en, this message translates to:
  /// **'This repository is already in your profile.'**
  String get repositoryAlreadyInProfile;

  /// No description provided for @removeRepositoryLastOwner.
  ///
  /// In en, this message translates to:
  /// **'This is the last profile using this repository, so it will be removed from this device and its installed extensions will be uninstalled.'**
  String get removeRepositoryLastOwner;

  /// No description provided for @removeRepositoryOtherProfilesKeep.
  ///
  /// In en, this message translates to:
  /// **'Other profiles still use this repository, so it and its installed extensions stay on this device for them.'**
  String get removeRepositoryOtherProfilesKeep;

  /// No description provided for @echoRepositoryRemoved.
  ///
  /// In en, this message translates to:
  /// **'Index removed'**
  String get echoRepositoryRemoved;

  /// No description provided for @echoRepositoryRefreshed.
  ///
  /// In en, this message translates to:
  /// **'Index refreshed'**
  String get echoRepositoryRefreshed;

  /// No description provided for @echoRequestFailed.
  ///
  /// In en, this message translates to:
  /// **'Echo request failed'**
  String get echoRequestFailed;

  /// No description provided for @stremioRequestFailed.
  ///
  /// In en, this message translates to:
  /// **'Stremio request failed'**
  String get stremioRequestFailed;

  /// No description provided for @echoExtensionsCount.
  ///
  /// In en, this message translates to:
  /// **'{count} extensions'**
  String echoExtensionsCount(int count);

  /// No description provided for @echoFilteredCount.
  ///
  /// In en, this message translates to:
  /// **'{count} not supported (tracker/misc/non-music)'**
  String echoFilteredCount(int count);

  /// No description provided for @echoHiddenNsfwCount.
  ///
  /// In en, this message translates to:
  /// **'{count} hidden (18+ toggle off)'**
  String echoHiddenNsfwCount(int count);

  /// No description provided for @echoAndroidOnly.
  ///
  /// In en, this message translates to:
  /// **'Echo extensions are Android code and cannot run on this platform. Indexes can be managed here, but extensions will not install or play on this device.'**
  String get echoAndroidOnly;

  /// No description provided for @echoSearchTracks.
  ///
  /// In en, this message translates to:
  /// **'Search tracks'**
  String get echoSearchTracks;

  /// No description provided for @echoLyrics.
  ///
  /// In en, this message translates to:
  /// **'Lyrics'**
  String get echoLyrics;

  /// No description provided for @echoLyricsLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading lyrics…'**
  String get echoLyricsLoading;

  /// No description provided for @echoLyricsNone.
  ///
  /// In en, this message translates to:
  /// **'No lyrics found for this track.'**
  String get echoLyricsNone;

  /// No description provided for @echoSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Song or artist'**
  String get echoSearchHint;

  /// No description provided for @echoNoTracks.
  ///
  /// In en, this message translates to:
  /// **'No tracks yet. Search with an active extension.'**
  String get echoNoTracks;

  /// No description provided for @echoNoActiveExtensions.
  ///
  /// In en, this message translates to:
  /// **'No active Echo extension. Add an index and switch one on below.'**
  String get echoNoActiveExtensions;

  /// No description provided for @echoInstalled.
  ///
  /// In en, this message translates to:
  /// **'installed'**
  String get echoInstalled;

  /// No description provided for @echoUpdateExtension.
  ///
  /// In en, this message translates to:
  /// **'Update extension'**
  String get echoUpdateExtension;

  /// No description provided for @echoBrowseCatalog.
  ///
  /// In en, this message translates to:
  /// **'Browse catalog'**
  String get echoBrowseCatalog;

  /// No description provided for @echoCatalogUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The catalog is not available for this profile.'**
  String get echoCatalogUnavailable;

  /// No description provided for @echoCatalogUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This extension has no catalog to browse.'**
  String get echoCatalogUnsupported;

  /// No description provided for @echoCatalogEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing here yet.'**
  String get echoCatalogEmpty;

  /// No description provided for @echoPlayAll.
  ///
  /// In en, this message translates to:
  /// **'Play all'**
  String get echoPlayAll;

  /// No description provided for @echoRadio.
  ///
  /// In en, this message translates to:
  /// **'Radio'**
  String get echoRadio;

  /// No description provided for @echoKindTrack.
  ///
  /// In en, this message translates to:
  /// **'Track'**
  String get echoKindTrack;

  /// No description provided for @echoKindAlbum.
  ///
  /// In en, this message translates to:
  /// **'Album'**
  String get echoKindAlbum;

  /// No description provided for @echoKindArtist.
  ///
  /// In en, this message translates to:
  /// **'Artist'**
  String get echoKindArtist;

  /// No description provided for @echoKindPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Playlist'**
  String get echoKindPlaylist;

  /// No description provided for @echoLibrary.
  ///
  /// In en, this message translates to:
  /// **'Music library'**
  String get echoLibrary;

  /// No description provided for @echoFavorites.
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get echoFavorites;

  /// No description provided for @echoPlaylists.
  ///
  /// In en, this message translates to:
  /// **'Playlists'**
  String get echoPlaylists;

  /// No description provided for @echoHistory.
  ///
  /// In en, this message translates to:
  /// **'Listening history'**
  String get echoHistory;

  /// No description provided for @echoNoFavorites.
  ///
  /// In en, this message translates to:
  /// **'No favorites yet. Tap the heart on a track.'**
  String get echoNoFavorites;

  /// No description provided for @echoNoPlaylists.
  ///
  /// In en, this message translates to:
  /// **'No playlists yet.'**
  String get echoNoPlaylists;

  /// No description provided for @echoNoHistory.
  ///
  /// In en, this message translates to:
  /// **'Nothing played yet.'**
  String get echoNoHistory;

  /// No description provided for @echoCreatePlaylist.
  ///
  /// In en, this message translates to:
  /// **'New playlist'**
  String get echoCreatePlaylist;

  /// No description provided for @echoPlaylistName.
  ///
  /// In en, this message translates to:
  /// **'Playlist name'**
  String get echoPlaylistName;

  /// No description provided for @echoAddToPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Add to playlist'**
  String get echoAddToPlaylist;

  /// No description provided for @echoPlayNext.
  ///
  /// In en, this message translates to:
  /// **'Play next'**
  String get echoPlayNext;

  /// No description provided for @echoAddToQueue.
  ///
  /// In en, this message translates to:
  /// **'Add to queue'**
  String get echoAddToQueue;

  /// No description provided for @echoQueue.
  ///
  /// In en, this message translates to:
  /// **'Queue'**
  String get echoQueue;

  /// No description provided for @echoShuffle.
  ///
  /// In en, this message translates to:
  /// **'Shuffle'**
  String get echoShuffle;

  /// No description provided for @echoRepeatOff.
  ///
  /// In en, this message translates to:
  /// **'Repeat off'**
  String get echoRepeatOff;

  /// No description provided for @echoRepeatAll.
  ///
  /// In en, this message translates to:
  /// **'Repeat all'**
  String get echoRepeatAll;

  /// No description provided for @echoRepeatOne.
  ///
  /// In en, this message translates to:
  /// **'Repeat one'**
  String get echoRepeatOne;

  /// No description provided for @echoClearHistory.
  ///
  /// In en, this message translates to:
  /// **'Clear history'**
  String get echoClearHistory;

  /// No description provided for @echoClearUpcoming.
  ///
  /// In en, this message translates to:
  /// **'Clear upcoming'**
  String get echoClearUpcoming;

  /// No description provided for @echoRemoveFromQueue.
  ///
  /// In en, this message translates to:
  /// **'Remove from queue'**
  String get echoRemoveFromQueue;

  /// No description provided for @echoDeletePlaylist.
  ///
  /// In en, this message translates to:
  /// **'Delete playlist'**
  String get echoDeletePlaylist;

  /// No description provided for @echoRenamePlaylist.
  ///
  /// In en, this message translates to:
  /// **'Rename playlist'**
  String get echoRenamePlaylist;

  /// No description provided for @echoAddFavorite.
  ///
  /// In en, this message translates to:
  /// **'Add to favorites'**
  String get echoAddFavorite;

  /// No description provided for @echoRemoveFavorite.
  ///
  /// In en, this message translates to:
  /// **'Remove from favorites'**
  String get echoRemoveFavorite;

  /// No description provided for @echoLibraryIncognito.
  ///
  /// In en, this message translates to:
  /// **'Incognito is on: listening history is not recorded and library saves are discarded.'**
  String get echoLibraryIncognito;

  /// No description provided for @echoLibrarySaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save to the music library.'**
  String get echoLibrarySaveFailed;

  /// No description provided for @echoRemoveFromPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Remove from playlist'**
  String get echoRemoveFromPlaylist;

  /// No description provided for @echoNowPlaying.
  ///
  /// In en, this message translates to:
  /// **'Now playing'**
  String get echoNowPlaying;

  /// No description provided for @echoOpenPlayer.
  ///
  /// In en, this message translates to:
  /// **'Open player'**
  String get echoOpenPlayer;

  /// No description provided for @echoResolving.
  ///
  /// In en, this message translates to:
  /// **'Loading track…'**
  String get echoResolving;

  /// No description provided for @echoPlaybackError.
  ///
  /// In en, this message translates to:
  /// **'This track could not be played.'**
  String get echoPlaybackError;

  /// No description provided for @echoSeekBack.
  ///
  /// In en, this message translates to:
  /// **'Back 10 seconds'**
  String get echoSeekBack;

  /// No description provided for @echoSeekForward.
  ///
  /// In en, this message translates to:
  /// **'Forward 10 seconds'**
  String get echoSeekForward;

  /// No description provided for @echoLyricsNotFound.
  ///
  /// In en, this message translates to:
  /// **'No synced lyrics found for this track.'**
  String get echoLyricsNotFound;

  /// No description provided for @echoLyricsRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Lyrics lookup is rate limited. Try again later.'**
  String get echoLyricsRateLimited;

  /// No description provided for @echoLyricsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Lyrics are unavailable right now.'**
  String get echoLyricsUnavailable;

  /// No description provided for @echoLyricsKaraoke.
  ///
  /// In en, this message translates to:
  /// **'Karaoke'**
  String get echoLyricsKaraoke;

  /// No description provided for @echoVisualizer.
  ///
  /// In en, this message translates to:
  /// **'Visualizer'**
  String get echoVisualizer;

  /// No description provided for @echoSmartQueue.
  ///
  /// In en, this message translates to:
  /// **'Smart queue'**
  String get echoSmartQueue;

  /// No description provided for @echoUpNext.
  ///
  /// In en, this message translates to:
  /// **'Up next'**
  String get echoUpNext;

  /// No description provided for @echoPreviouslyPlayed.
  ///
  /// In en, this message translates to:
  /// **'Played earlier'**
  String get echoPreviouslyPlayed;

  /// No description provided for @echoMoveUp.
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get echoMoveUp;

  /// No description provided for @echoMoveDown.
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get echoMoveDown;

  /// No description provided for @echoCurrentTrack.
  ///
  /// In en, this message translates to:
  /// **'Current track'**
  String get echoCurrentTrack;

  /// No description provided for @echoQueuePosition.
  ///
  /// In en, this message translates to:
  /// **'{current} of {total}'**
  String echoQueuePosition(int current, int total);

  /// No description provided for @echoPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get echoPrevious;

  /// No description provided for @echoStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get echoStop;

  /// No description provided for @statistics.
  ///
  /// In en, this message translates to:
  /// **'Statistics'**
  String get statistics;

  /// No description provided for @statisticsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Your local Wrapped'**
  String get statisticsSubtitle;

  /// No description provided for @statsSinceRecording.
  ///
  /// In en, this message translates to:
  /// **'Since recording started {date}'**
  String statsSinceRecording(String date);

  /// No description provided for @statsLocalOnly.
  ///
  /// In en, this message translates to:
  /// **'Stored only on this device. Nothing is sent or synced.'**
  String get statsLocalOnly;

  /// No description provided for @statsPeriodMonth.
  ///
  /// In en, this message translates to:
  /// **'Month'**
  String get statsPeriodMonth;

  /// No description provided for @statsPeriodYear.
  ///
  /// In en, this message translates to:
  /// **'Year'**
  String get statsPeriodYear;

  /// No description provided for @statsPeriodAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get statsPeriodAll;

  /// No description provided for @statsRecordedTime.
  ///
  /// In en, this message translates to:
  /// **'Recorded time'**
  String get statsRecordedTime;

  /// No description provided for @statsEstimatedTime.
  ///
  /// In en, this message translates to:
  /// **'Estimated time'**
  String get statsEstimatedTime;

  /// No description provided for @statsUnknownDuration.
  ///
  /// In en, this message translates to:
  /// **'Finished, duration unknown'**
  String get statsUnknownDuration;

  /// No description provided for @statsEpisodesFinished.
  ///
  /// In en, this message translates to:
  /// **'Episodes finished: {count}'**
  String statsEpisodesFinished(int count);

  /// No description provided for @statsChaptersFinished.
  ///
  /// In en, this message translates to:
  /// **'Chapters finished: {count}'**
  String statsChaptersFinished(int count);

  /// No description provided for @statsPagesRead.
  ///
  /// In en, this message translates to:
  /// **'Pages read: {count}'**
  String statsPagesRead(int count);

  /// No description provided for @statsCurrentStreak.
  ///
  /// In en, this message translates to:
  /// **'Current streak (days): {count}'**
  String statsCurrentStreak(int count);

  /// No description provided for @statsLongestStreak.
  ///
  /// In en, this message translates to:
  /// **'Longest streak (days): {count}'**
  String statsLongestStreak(int count);

  /// No description provided for @statsTopGenre.
  ///
  /// In en, this message translates to:
  /// **'Top genre'**
  String get statsTopGenre;

  /// No description provided for @statsGenreCoverage.
  ///
  /// In en, this message translates to:
  /// **'Genre known for {percent}% of credited time'**
  String statsGenreCoverage(int percent);

  /// No description provided for @statsTopFormat.
  ///
  /// In en, this message translates to:
  /// **'Top format'**
  String get statsTopFormat;

  /// No description provided for @statsTopTitle.
  ///
  /// In en, this message translates to:
  /// **'Top title'**
  String get statsTopTitle;

  /// No description provided for @statsNoGenreData.
  ///
  /// In en, this message translates to:
  /// **'Not known yet'**
  String get statsNoGenreData;

  /// No description provided for @statsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No activity recorded yet. Watch or read something and it will appear here.'**
  String get statsEmpty;

  /// No description provided for @statsEmptyPeriod.
  ///
  /// In en, this message translates to:
  /// **'No activity recorded in this period.'**
  String get statsEmptyPeriod;

  /// No description provided for @statsLegacyTitle.
  ///
  /// In en, this message translates to:
  /// **'History on this device'**
  String get statsLegacyTitle;

  /// No description provided for @statsLegacyBody.
  ///
  /// In en, this message translates to:
  /// **'{watch} watched titles and {read} read titles are in your history, including titles from before recording started. Older time cannot be reconstructed, so it is not added to the numbers above.'**
  String statsLegacyBody(int watch, int read);

  /// No description provided for @statsDownloadsDeferred.
  ///
  /// In en, this message translates to:
  /// **'Downloads are not included yet: they belong to the whole device, not one profile.'**
  String get statsDownloadsDeferred;

  /// No description provided for @statsShareWrapped.
  ///
  /// In en, this message translates to:
  /// **'Share Wrapped'**
  String get statsShareWrapped;

  /// No description provided for @statsWrappedTitle.
  ///
  /// In en, this message translates to:
  /// **'My Hutatsu Wrapped'**
  String get statsWrappedTitle;

  /// No description provided for @statsInvalidEntries.
  ///
  /// In en, this message translates to:
  /// **'{count} unreadable records were skipped.'**
  String statsInvalidEntries(int count);

  /// No description provided for @statsDurationSeconds.
  ///
  /// In en, this message translates to:
  /// **'{count} sec'**
  String statsDurationSeconds(int count);

  /// No description provided for @statsDurationMinutes.
  ///
  /// In en, this message translates to:
  /// **'{count} min'**
  String statsDurationMinutes(int count);

  /// No description provided for @statsDurationHoursMinutes.
  ///
  /// In en, this message translates to:
  /// **'{hours} h {minutes} min'**
  String statsDurationHoursMinutes(int hours, int minutes);

  /// No description provided for @statsRecordedCaveat.
  ///
  /// In en, this message translates to:
  /// **'Recorded time counts content seconds: playback up to 2x counts in full, faster playback counts at most twice the real time in total across titles, and seeks do not count. Manga time is estimated at 20 seconds per page, at most one credited page per two seconds in total.'**
  String get statsRecordedCaveat;

  /// No description provided for @statsSharePeriodMonth.
  ///
  /// In en, this message translates to:
  /// **'Period: this month'**
  String get statsSharePeriodMonth;

  /// No description provided for @statsSharePeriodYear.
  ///
  /// In en, this message translates to:
  /// **'Period: this year'**
  String get statsSharePeriodYear;

  /// No description provided for @statsSharePeriodAll.
  ///
  /// In en, this message translates to:
  /// **'Period: all recorded time'**
  String get statsSharePeriodAll;

  /// No description provided for @statsCurrentStreakAllTime.
  ///
  /// In en, this message translates to:
  /// **'Current streak, all time (days): {count}'**
  String statsCurrentStreakAllTime(int count);

  /// No description provided for @statsLongestStreakAllTime.
  ///
  /// In en, this message translates to:
  /// **'Longest streak, all time (days): {count}'**
  String statsLongestStreakAllTime(int count);

  /// No description provided for @smartDownloads.
  ///
  /// In en, this message translates to:
  /// **'Smart downloads'**
  String get smartDownloads;

  /// No description provided for @smartDownloadsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Automatically keep the next episodes or chapters of titles you follow, for this profile only.'**
  String get smartDownloadsSubtitle;

  /// No description provided for @smartNextCount.
  ///
  /// In en, this message translates to:
  /// **'Keep next {count}'**
  String smartNextCount(int count);

  /// No description provided for @smartWifiOnly.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi only'**
  String get smartWifiOnly;

  /// No description provided for @smartWifiOnlySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Smart downloads only start on an unmetered network. A download already running is not stopped if the network changes.'**
  String get smartWifiOnlySubtitle;

  /// No description provided for @smartStorageCap.
  ///
  /// In en, this message translates to:
  /// **'Smart storage limit'**
  String get smartStorageCap;

  /// No description provided for @smartNoCap.
  ///
  /// In en, this message translates to:
  /// **'No limit'**
  String get smartNoCap;

  /// No description provided for @smartCapGb.
  ///
  /// In en, this message translates to:
  /// **'{gb} GB'**
  String smartCapGb(int gb);

  /// No description provided for @smartPoolUsage.
  ///
  /// In en, this message translates to:
  /// **'Smart downloads: {used} of {cap} (manual downloads are not counted)'**
  String smartPoolUsage(String used, String cap);

  /// No description provided for @smartPoolUsageNoCap.
  ///
  /// In en, this message translates to:
  /// **'Smart downloads: {used} (manual downloads are not counted)'**
  String smartPoolUsageNoCap(String used);

  /// No description provided for @smartDeleteFinished.
  ///
  /// In en, this message translates to:
  /// **'Delete after finishing'**
  String get smartDeleteFinished;

  /// No description provided for @smartDeleteFinishedSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Remove smart downloads once you have finished them. Pinned and manual downloads are never removed automatically.'**
  String get smartDeleteFinishedSubtitle;

  /// No description provided for @smartWaitingWifi.
  ///
  /// In en, this message translates to:
  /// **'Waiting for Wi-Fi'**
  String get smartWaitingWifi;

  /// No description provided for @smartStorageFull.
  ///
  /// In en, this message translates to:
  /// **'Smart storage is full — delete something manually or raise the limit. Manual downloads still work.'**
  String get smartStorageFull;

  /// No description provided for @smartUnknownSize.
  ///
  /// In en, this message translates to:
  /// **'Some smart downloads have unknown size (custom folder), so new smart downloads are paused until sizes are known. Delete the unknown-size download to clear the hold.'**
  String get smartUnknownSize;

  /// No description provided for @smartBudget.
  ///
  /// In en, this message translates to:
  /// **'Download storage budget'**
  String get smartBudget;

  /// No description provided for @smartBudgetUsage.
  ///
  /// In en, this message translates to:
  /// **'All downloads: {used} of {budget} ({remaining} left, manual downloads count too)'**
  String smartBudgetUsage(String used, String budget, String remaining);

  /// No description provided for @smartBudgetUsageNoLimit.
  ///
  /// In en, this message translates to:
  /// **'All downloads: {used} (manual downloads count too)'**
  String smartBudgetUsageNoLimit(String used);

  /// No description provided for @smartBudgetUnknown.
  ///
  /// In en, this message translates to:
  /// **'{count} with unknown size'**
  String smartBudgetUnknown(int count);

  /// No description provided for @smartBudgetExceeded.
  ///
  /// In en, this message translates to:
  /// **'Download budget reached — smart downloads are held. Delete something yourself or raise the budget; nothing is deleted automatically. Manual downloads still work.'**
  String get smartBudgetExceeded;

  /// No description provided for @smartBudgetUnknownSize.
  ///
  /// In en, this message translates to:
  /// **'Some downloads have unknown size, so smart downloads are held until sizes are known or the budget is turned off. Manual downloads still work. Delete the unknown-size download to clear the hold.'**
  String get smartBudgetUnknownSize;

  /// No description provided for @smartCapCorrupt.
  ///
  /// In en, this message translates to:
  /// **'The saved smart storage limit could not be read, so smart downloads are held. Use the − / + buttons to set a new limit or turn it off. Manual downloads still work.'**
  String get smartCapCorrupt;

  /// No description provided for @smartBudgetCorrupt.
  ///
  /// In en, this message translates to:
  /// **'The saved download budget could not be read, so smart downloads are held. Use the − / + buttons to set a new budget or turn it off. Manual downloads still work.'**
  String get smartBudgetCorrupt;

  /// No description provided for @smartLimitsNote.
  ///
  /// In en, this message translates to:
  /// **'Runs while the app is open. Chapters download one at a time in the foreground. Torrent and DASH sources follow the same limits as manual downloads.'**
  String get smartLimitsNote;

  /// No description provided for @smartPin.
  ///
  /// In en, this message translates to:
  /// **'Pin (keep)'**
  String get smartPin;

  /// No description provided for @smartUnpin.
  ///
  /// In en, this message translates to:
  /// **'Unpin'**
  String get smartUnpin;

  /// No description provided for @transferTitle.
  ///
  /// In en, this message translates to:
  /// **'Move to another device'**
  String get transferTitle;

  /// No description provided for @transferSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Library, history and profile over your home Wi-Fi'**
  String get transferSubtitle;

  /// No description provided for @transferReceiveHere.
  ///
  /// In en, this message translates to:
  /// **'Receive on this device'**
  String get transferReceiveHere;

  /// No description provided for @transferSendFromHere.
  ///
  /// In en, this message translates to:
  /// **'Send from this device'**
  String get transferSendFromHere;

  /// No description provided for @transferSendToDevice.
  ///
  /// In en, this message translates to:
  /// **'Send to a device showing a QR code'**
  String get transferSendToDevice;

  /// No description provided for @transferReceiveFromDevice.
  ///
  /// In en, this message translates to:
  /// **'Receive from a device showing a QR code'**
  String get transferReceiveFromDevice;

  /// No description provided for @transferChooseProfile.
  ///
  /// In en, this message translates to:
  /// **'Profile to send'**
  String get transferChooseProfile;

  /// No description provided for @transferSourcesNote.
  ///
  /// In en, this message translates to:
  /// **'Extensions and sources do not move. Install them again on the new device. Logins and tokens never move.'**
  String get transferSourcesNote;

  /// No description provided for @transferIncognitoNote.
  ///
  /// In en, this message translates to:
  /// **'Incognito is on. Your existing history will still be sent if you continue.'**
  String get transferIncognitoNote;

  /// No description provided for @transferScanQr.
  ///
  /// In en, this message translates to:
  /// **'Scan QR code'**
  String get transferScanQr;

  /// No description provided for @transferShowQrHint.
  ///
  /// In en, this message translates to:
  /// **'On the other device, open Move to another device and scan this code.'**
  String get transferShowQrHint;

  /// No description provided for @transferExpiresIn.
  ///
  /// In en, this message translates to:
  /// **'Code expires in {seconds} seconds'**
  String transferExpiresIn(int seconds);

  /// No description provided for @transferWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the other device…'**
  String get transferWaiting;

  /// No description provided for @transferSasTitle.
  ///
  /// In en, this message translates to:
  /// **'Check the code'**
  String get transferSasTitle;

  /// No description provided for @transferSasBody.
  ///
  /// In en, this message translates to:
  /// **'Both devices must show the same code. Connected to {peer}.'**
  String transferSasBody(String peer);

  /// No description provided for @transferSasMatch.
  ///
  /// In en, this message translates to:
  /// **'Codes match'**
  String get transferSasMatch;

  /// No description provided for @transferSasReject.
  ///
  /// In en, this message translates to:
  /// **'Codes do not match'**
  String get transferSasReject;

  /// No description provided for @transferPreviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Review before moving'**
  String get transferPreviewTitle;

  /// No description provided for @transferPreviewNew.
  ///
  /// In en, this message translates to:
  /// **'{count} new items'**
  String transferPreviewNew(int count);

  /// No description provided for @transferPreviewUpdated.
  ///
  /// In en, this message translates to:
  /// **'{count} updated by newer history'**
  String transferPreviewUpdated(int count);

  /// No description provided for @transferPreviewExisting.
  ///
  /// In en, this message translates to:
  /// **'{count} already here'**
  String transferPreviewExisting(int count);

  /// No description provided for @transferPreviewConflicts.
  ///
  /// In en, this message translates to:
  /// **'{count} conflicts kept as-is here'**
  String transferPreviewConflicts(int count);

  /// No description provided for @transferPreviewRejected.
  ///
  /// In en, this message translates to:
  /// **'{count} items refused'**
  String transferPreviewRejected(int count);

  /// No description provided for @transferPreviewSettings.
  ///
  /// In en, this message translates to:
  /// **'{count} settings differ'**
  String transferPreviewSettings(int count);

  /// No description provided for @transferApplySettings.
  ///
  /// In en, this message translates to:
  /// **'Also apply the differing settings'**
  String get transferApplySettings;

  /// No description provided for @transferTargetProfile.
  ///
  /// In en, this message translates to:
  /// **'Put items in profile'**
  String get transferTargetProfile;

  /// No description provided for @transferCreateProfile.
  ///
  /// In en, this message translates to:
  /// **'Create profile {name}'**
  String transferCreateProfile(String name);

  /// No description provided for @transferProfileNoPin.
  ///
  /// In en, this message translates to:
  /// **'A moved profile arrives without a PIN. Lock it again on this device if you want.'**
  String get transferProfileNoPin;

  /// No description provided for @transferCommit.
  ///
  /// In en, this message translates to:
  /// **'Move items here'**
  String get transferCommit;

  /// No description provided for @transferCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get transferCancel;

  /// No description provided for @transferWorking.
  ///
  /// In en, this message translates to:
  /// **'Moving… {done}/{total}'**
  String transferWorking(int done, int total);

  /// No description provided for @transferDone.
  ///
  /// In en, this message translates to:
  /// **'Done. Items were merged; nothing here was deleted.'**
  String get transferDone;

  /// No description provided for @transferDoneAlready.
  ///
  /// In en, this message translates to:
  /// **'Already moved earlier. Nothing was applied twice.'**
  String get transferDoneAlready;

  /// No description provided for @transferFailed.
  ///
  /// In en, this message translates to:
  /// **'Transfer failed. Nothing was changed.'**
  String get transferFailed;

  /// No description provided for @transferErrorExpired.
  ///
  /// In en, this message translates to:
  /// **'This transfer code expired or was already used. Create a new QR code.'**
  String get transferErrorExpired;

  /// No description provided for @transferErrorRefused.
  ///
  /// In en, this message translates to:
  /// **'The transfer was refused. Nothing was changed.'**
  String get transferErrorRefused;

  /// No description provided for @transferErrorTimeout.
  ///
  /// In en, this message translates to:
  /// **'The transfer timed out. Nothing was changed.'**
  String get transferErrorTimeout;

  /// No description provided for @transferErrorBadQr.
  ///
  /// In en, this message translates to:
  /// **'That QR code does not match. Create a new QR code.'**
  String get transferErrorBadQr;

  /// No description provided for @transferErrorUpdate.
  ///
  /// In en, this message translates to:
  /// **'Update Hutatsu on both devices to move data between them.'**
  String get transferErrorUpdate;

  /// No description provided for @transferErrorTooLarge.
  ///
  /// In en, this message translates to:
  /// **'This library is too large to move in one transfer.'**
  String get transferErrorTooLarge;

  /// No description provided for @transferErrorDisconnected.
  ///
  /// In en, this message translates to:
  /// **'The other device disconnected. Nothing was changed.'**
  String get transferErrorDisconnected;

  /// No description provided for @transferErrorNoNetwork.
  ///
  /// In en, this message translates to:
  /// **'Connect this device to Wi-Fi first.'**
  String get transferErrorNoNetwork;

  /// No description provided for @transferNothing.
  ///
  /// In en, this message translates to:
  /// **'Nothing new to move.'**
  String get transferNothing;

  /// No description provided for @transferDirectionSend.
  ///
  /// In en, this message translates to:
  /// **'Sending to {peer}'**
  String transferDirectionSend(String peer);

  /// No description provided for @transferDirectionReceive.
  ///
  /// In en, this message translates to:
  /// **'Receiving from {peer}'**
  String transferDirectionReceive(String peer);

  /// No description provided for @transferCommitting.
  ///
  /// In en, this message translates to:
  /// **'Saving on this device… This step cannot be cancelled.'**
  String get transferCommitting;

  /// No description provided for @transferErrorAdoptFailed.
  ///
  /// In en, this message translates to:
  /// **'Items were saved, but the profile could not be added. Restart the app and check your profiles.'**
  String get transferErrorAdoptFailed;

  /// No description provided for @transferGuestBucketNote.
  ///
  /// In en, this message translates to:
  /// **'You are signed out: items go to guest data on this device, and no account profile is created.'**
  String get transferGuestBucketNote;

  /// No description provided for @transferPreviewAdultRejected.
  ///
  /// In en, this message translates to:
  /// **'{count} adult items refused for a Kids profile'**
  String transferPreviewAdultRejected(int count);

  /// No description provided for @transferPreviewSenderKids.
  ///
  /// In en, this message translates to:
  /// **'Sender profile is Kids: {value}'**
  String transferPreviewSenderKids(String value);

  /// No description provided for @transferPreviewTargetKids.
  ///
  /// In en, this message translates to:
  /// **'Target profile is Kids: {value}'**
  String transferPreviewTargetKids(String value);

  /// No description provided for @transferErrorPreviewStale.
  ///
  /// In en, this message translates to:
  /// **'Data on this device changed during review. Nothing was changed; start the transfer again.'**
  String get transferErrorPreviewStale;

  /// No description provided for @transferPairNote.
  ///
  /// In en, this message translates to:
  /// **'One device shows the QR code and the other scans it with a phone camera. TV-to-TV and desktop are not supported.'**
  String get transferPairNote;

  /// No description provided for @smartCollections.
  ///
  /// In en, this message translates to:
  /// **'Smart collections'**
  String get smartCollections;

  /// No description provided for @newSmartCollection.
  ///
  /// In en, this message translates to:
  /// **'New smart collection'**
  String get newSmartCollection;

  /// No description provided for @editSmartCollection.
  ///
  /// In en, this message translates to:
  /// **'Edit smart collection'**
  String get editSmartCollection;

  /// No description provided for @smartCollectionNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Unwatched action'**
  String get smartCollectionNameHint;

  /// No description provided for @smartLocalOnlyNote.
  ///
  /// In en, this message translates to:
  /// **'Smart collections live on this device for this profile only. They do not sync to your account.'**
  String get smartLocalOnlyNote;

  /// No description provided for @smartMatchAll.
  ///
  /// In en, this message translates to:
  /// **'Match all rules'**
  String get smartMatchAll;

  /// No description provided for @smartMatchAny.
  ///
  /// In en, this message translates to:
  /// **'Match any rule'**
  String get smartMatchAny;

  /// No description provided for @smartAddRule.
  ///
  /// In en, this message translates to:
  /// **'Add rule'**
  String get smartAddRule;

  /// No description provided for @smartNoRules.
  ///
  /// In en, this message translates to:
  /// **'No rules yet. A collection without rules matches nothing — add a rule to fill it.'**
  String get smartNoRules;

  /// No description provided for @smartRuleGenre.
  ///
  /// In en, this message translates to:
  /// **'Genre'**
  String get smartRuleGenre;

  /// No description provided for @smartRuleWatchStatus.
  ///
  /// In en, this message translates to:
  /// **'My status'**
  String get smartRuleWatchStatus;

  /// No description provided for @smartRulePublicationStatus.
  ///
  /// In en, this message translates to:
  /// **'Publication status'**
  String get smartRulePublicationStatus;

  /// No description provided for @smartRuleCatalogueScore.
  ///
  /// In en, this message translates to:
  /// **'Catalogue score (0-100)'**
  String get smartRuleCatalogueScore;

  /// No description provided for @smartRuleUserScore.
  ///
  /// In en, this message translates to:
  /// **'My score'**
  String get smartRuleUserScore;

  /// No description provided for @smartRuleYear.
  ///
  /// In en, this message translates to:
  /// **'Release year'**
  String get smartRuleYear;

  /// No description provided for @smartRuleSource.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get smartRuleSource;

  /// No description provided for @smartRuleSavedFrom.
  ///
  /// In en, this message translates to:
  /// **'Saved from'**
  String get smartRuleSavedFrom;

  /// No description provided for @smartRuleMediaType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get smartRuleMediaType;

  /// No description provided for @smartRuleUnwatched.
  ///
  /// In en, this message translates to:
  /// **'Not started yet'**
  String get smartRuleUnwatched;

  /// No description provided for @smartRuleStaleDays.
  ///
  /// In en, this message translates to:
  /// **'Untouched for days'**
  String get smartRuleStaleDays;

  /// No description provided for @smartStaleSummary.
  ///
  /// In en, this message translates to:
  /// **'Untouched for at least {days} days'**
  String smartStaleSummary(int days);

  /// No description provided for @smartGenreAnyNote.
  ///
  /// In en, this message translates to:
  /// **'A title matches if it has any of the picked genres.'**
  String get smartGenreAnyNote;

  /// No description provided for @smartYearUnknownNote.
  ///
  /// In en, this message translates to:
  /// **'Titles saved with a known release year can be judged; older saved titles without one count as unknown until you open their details again. Titles saved earlier, or whose source states no release year, cannot be judged by a year rule. Newly saved titles carry their year when the source provides one.'**
  String get smartYearUnknownNote;

  /// No description provided for @smartPreviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get smartPreviewTitle;

  /// No description provided for @smartPreviewMatched.
  ///
  /// In en, this message translates to:
  /// **'{count} titles match'**
  String smartPreviewMatched(int count);

  /// No description provided for @smartPreviewUnknown.
  ///
  /// In en, this message translates to:
  /// **'{count} titles could not be judged (missing data)'**
  String smartPreviewUnknown(int count);

  /// No description provided for @smartPreviewGated.
  ///
  /// In en, this message translates to:
  /// **'{count} adult titles hidden by this profile'**
  String smartPreviewGated(int count);

  /// No description provided for @smartPreviewEmpty.
  ///
  /// In en, this message translates to:
  /// **'No titles match these rules yet.'**
  String get smartPreviewEmpty;

  /// No description provided for @smartPreviewAllUnknown.
  ///
  /// In en, this message translates to:
  /// **'Nothing matched, and some titles could not be judged because their data is missing.'**
  String get smartPreviewAllUnknown;

  /// No description provided for @smartDeleteCollection.
  ///
  /// In en, this message translates to:
  /// **'Delete smart collection'**
  String get smartDeleteCollection;

  /// No description provided for @smartDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete {name}? Your titles stay; only this rule set goes.'**
  String smartDeleteConfirm(String name);

  /// No description provided for @smartSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save. The name may be taken, or a limit was reached.'**
  String get smartSaveFailed;

  /// No description provided for @smartRuleLimit.
  ///
  /// In en, this message translates to:
  /// **'At most {count} rules per collection.'**
  String smartRuleLimit(int count);

  /// No description provided for @smartMin.
  ///
  /// In en, this message translates to:
  /// **'Min'**
  String get smartMin;

  /// No description provided for @smartMax.
  ///
  /// In en, this message translates to:
  /// **'Max'**
  String get smartMax;

  /// No description provided for @smartDays.
  ///
  /// In en, this message translates to:
  /// **'Days'**
  String get smartDays;

  /// No description provided for @smartInvalidRange.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid range (min not above max).'**
  String get smartInvalidRange;

  /// No description provided for @smartPickValues.
  ///
  /// In en, this message translates to:
  /// **'Pick values'**
  String get smartPickValues;

  /// No description provided for @smartCustomValueHint.
  ///
  /// In en, this message translates to:
  /// **'Add your own value'**
  String get smartCustomValueHint;

  /// No description provided for @smartRemoveRule.
  ///
  /// In en, this message translates to:
  /// **'Remove rule'**
  String get smartRemoveRule;

  /// No description provided for @smartMoreTitles.
  ///
  /// In en, this message translates to:
  /// **'and {count} more'**
  String smartMoreTitles(int count);

  /// No description provided for @smartPubOngoing.
  ///
  /// In en, this message translates to:
  /// **'Ongoing'**
  String get smartPubOngoing;

  /// No description provided for @smartPubCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get smartPubCompleted;

  /// No description provided for @smartPubHiatus.
  ///
  /// In en, this message translates to:
  /// **'Hiatus'**
  String get smartPubHiatus;

  /// No description provided for @smartPubCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get smartPubCancelled;

  /// No description provided for @smartPubUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get smartPubUnknown;

  /// No description provided for @smartTypeManga.
  ///
  /// In en, this message translates to:
  /// **'Manga'**
  String get smartTypeManga;

  /// No description provided for @smartTypeNovel.
  ///
  /// In en, this message translates to:
  /// **'Novel'**
  String get smartTypeNovel;

  /// No description provided for @smartUnreadableNote.
  ///
  /// In en, this message translates to:
  /// **'Smart collections on this device could not be read (they may come from a newer version). They are kept untouched; creating or editing is paused.'**
  String get smartUnreadableNote;

  /// No description provided for @smartCorruptNote.
  ///
  /// In en, this message translates to:
  /// **'Some smart collections on this device could not be read and are kept untouched. The ones shown still work, and creating or editing is not paused.'**
  String get smartCorruptNote;

  /// No description provided for @smartOrderTruncated.
  ///
  /// In en, this message translates to:
  /// **'{count} matched titles could not be included in the remembered order (limit reached or unusable id).'**
  String smartOrderTruncated(int count);

  /// No description provided for @becauseYou.
  ///
  /// In en, this message translates to:
  /// **'Because You…'**
  String get becauseYou;

  /// No description provided for @becauseYouFinished.
  ///
  /// In en, this message translates to:
  /// **'Because you finished {title} · {genres}'**
  String becauseYouFinished(String title, String genres);

  /// No description provided for @becauseYouWatching.
  ///
  /// In en, this message translates to:
  /// **'Because you\'re watching {title} · {genres}'**
  String becauseYouWatching(String title, String genres);

  /// No description provided for @becauseYouReading.
  ///
  /// In en, this message translates to:
  /// **'Because you\'re reading {title} · {genres}'**
  String becauseYouReading(String title, String genres);

  /// No description provided for @becauseYouToggleSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Personal picks from genres you finished, follow, or dropped, worked out on this device.'**
  String get becauseYouToggleSubtitle;

  /// No description provided for @liveActivityDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading'**
  String get liveActivityDownloading;

  /// No description provided for @liveActivityNowPlaying.
  ///
  /// In en, this message translates to:
  /// **'Now playing'**
  String get liveActivityNowPlaying;

  /// No description provided for @liveActivityPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get liveActivityPaused;

  /// No description provided for @liveActivityQueued.
  ///
  /// In en, this message translates to:
  /// **'Waiting to download'**
  String get liveActivityQueued;

  /// No description provided for @liveActivityDownloadsCount.
  ///
  /// In en, this message translates to:
  /// **'{count} downloads'**
  String liveActivityDownloadsCount(int count);

  /// No description provided for @liveActivityShowTitles.
  ///
  /// In en, this message translates to:
  /// **'Show titles in Live Activity'**
  String get liveActivityShowTitles;

  /// No description provided for @liveActivityShowTitlesBody.
  ///
  /// In en, this message translates to:
  /// **'Allow proven-safe titles on the iOS Lock Screen and Dynamic Island. Downloads and sensitive titles always stay generic.'**
  String get liveActivityShowTitlesBody;

  /// No description provided for @liveActivityFinalizing.
  ///
  /// In en, this message translates to:
  /// **'Processing…'**
  String get liveActivityFinalizing;

  /// No description provided for @liveActivityStale.
  ///
  /// In en, this message translates to:
  /// **'Open Hutatsu to refresh'**
  String get liveActivityStale;

  /// No description provided for @liveActivityReconnect.
  ///
  /// In en, this message translates to:
  /// **'Open Hutatsu to reconnect'**
  String get liveActivityReconnect;

  /// No description provided for @liveActivityTvRemote.
  ///
  /// In en, this message translates to:
  /// **'TV remote'**
  String get liveActivityTvRemote;

  /// No description provided for @siriSpotlightTitle.
  ///
  /// In en, this message translates to:
  /// **'Siri & Spotlight'**
  String get siriSpotlightTitle;

  /// No description provided for @siriSpotlightBody.
  ///
  /// In en, this message translates to:
  /// **'Let Siri and Shortcuts continue watching or search titles, and index your library in Spotlight. Adult titles, Kids-unproven titles and incognito are never indexed.'**
  String get siriSpotlightBody;

  /// No description provided for @spotlightInLibrary.
  ///
  /// In en, this message translates to:
  /// **'In your Hutatsu library'**
  String get spotlightInLibrary;

  /// No description provided for @siriNothingToContinue.
  ///
  /// In en, this message translates to:
  /// **'Nothing to continue yet'**
  String get siriNothingToContinue;

  /// No description provided for @bgTasksTitle.
  ///
  /// In en, this message translates to:
  /// **'Background checks & downloads'**
  String get bgTasksTitle;

  /// No description provided for @bgTasksBody.
  ///
  /// In en, this message translates to:
  /// **'Let iOS wake Hutatsu to check for new episodes and continue smart downloads. iOS decides if and when this runs — timing is never guaranteed, and it never runs for Kids profiles or incognito.'**
  String get bgTasksBody;

  /// No description provided for @bgWifiOnlyTitle.
  ///
  /// In en, this message translates to:
  /// **'Background downloads on Wi-Fi only'**
  String get bgWifiOnlyTitle;

  /// No description provided for @bgWifiOnlyBody.
  ///
  /// In en, this message translates to:
  /// **'Continue downloads in the background only on Wi-Fi, and pause them on low battery or Low Power Mode.'**
  String get bgWifiOnlyBody;

  /// No description provided for @widgetShowTitles.
  ///
  /// In en, this message translates to:
  /// **'Show titles in widget'**
  String get widgetShowTitles;

  /// No description provided for @widgetShowTitlesBody.
  ///
  /// In en, this message translates to:
  /// **'Allow the continue-watching widget to show the title and cover. Kids profiles and sensitive titles always stay generic; incognito clears it.'**
  String get widgetShowTitlesBody;

  /// No description provided for @widgetAddTitle.
  ///
  /// In en, this message translates to:
  /// **'Add Continue widget'**
  String get widgetAddTitle;

  /// No description provided for @widgetAddBody.
  ///
  /// In en, this message translates to:
  /// **'Ask the launcher to pin the continue-watching widget. Some launchers do not support this; Kids profiles and incognito cannot add it.'**
  String get widgetAddBody;

  /// No description provided for @widgetAddUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This launcher cannot add the widget. Long-press the home screen and add it from the widget list instead.'**
  String get widgetAddUnsupported;

  /// No description provided for @widgetStatusChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking installed widgets…'**
  String get widgetStatusChecking;

  /// No description provided for @widgetStatusUnknown.
  ///
  /// In en, this message translates to:
  /// **'Installed widgets: unknown'**
  String get widgetStatusUnknown;

  /// No description provided for @widgetInstalledCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {{count} Continue widget installed} other {{count} Continue widgets installed}}'**
  String widgetInstalledCount(int count);

  /// No description provided for @widgetAddRequested.
  ///
  /// In en, this message translates to:
  /// **'Launcher asked — confirm there to add the widget. It is not installed yet.'**
  String get widgetAddRequested;

  /// No description provided for @shareExtensionTitle.
  ///
  /// In en, this message translates to:
  /// **'Share to Hutatsu'**
  String get shareExtensionTitle;

  /// No description provided for @shareExtensionBody.
  ///
  /// In en, this message translates to:
  /// **'Let the share sheet send links and text to Hutatsu to search or save. Kids profiles receive nothing; incognito can search but never save.'**
  String get shareExtensionBody;

  /// No description provided for @savedLinksTitle.
  ///
  /// In en, this message translates to:
  /// **'Saved links'**
  String get savedLinksTitle;

  /// No description provided for @savedLinksEmpty.
  ///
  /// In en, this message translates to:
  /// **'No saved links yet. Share a link to Hutatsu from another app and choose Save.'**
  String get savedLinksEmpty;

  /// No description provided for @savedLinkSaved.
  ///
  /// In en, this message translates to:
  /// **'Link saved'**
  String get savedLinkSaved;

  /// No description provided for @widgetOpenToContinue.
  ///
  /// In en, this message translates to:
  /// **'Open Hutatsu to continue'**
  String get widgetOpenToContinue;

  /// No description provided for @widgetEpisode.
  ///
  /// In en, this message translates to:
  /// **'Episode'**
  String get widgetEpisode;

  /// No description provided for @widgetEpisodeNumber.
  ///
  /// In en, this message translates to:
  /// **'Episode {number}'**
  String widgetEpisodeNumber(String number);

  /// No description provided for @widgetMinutesLeft.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min left'**
  String widgetMinutesLeft(int minutes);

  /// No description provided for @widgetUnderMinuteLeft.
  ///
  /// In en, this message translates to:
  /// **'under a minute left'**
  String get widgetUnderMinuteLeft;

  /// No description provided for @analyticsTitle.
  ///
  /// In en, this message translates to:
  /// **'Usage analytics'**
  String get analyticsTitle;

  /// No description provided for @analyticsBody.
  ///
  /// In en, this message translates to:
  /// **'Screen names plus Firebase app/device/session data; device-wide, off for guests, Kids, and incognito'**
  String get analyticsBody;

  /// No description provided for @analyticsDisclosure.
  ///
  /// In en, this message translates to:
  /// **'When this is on and you are signed in with a non-Kids profile, Hutatsu sends Google Firebase the names of app screens (for example /settings) plus Firebase\'s automatic app, device, and session data. It also sends detail-page funnel stages (view/play/download/favorite, outcome, content category, phone/TV, hero/episode/detail page) as fixed labels only; the same labels may appear as breadcrumbs in crash reports. Titles, searches, account names or IDs, and profile IDs are not sent. Guests, Kids profiles, and incognito always stay off. Turning this off stops further collection and clears queued Analytics data on this device; data already sent to Google cannot be recalled from the app. Turning on the crash-report opt-out also stops these funnel stages and breadcrumbs, and turning this switch off also stops the funnel breadcrumbs in crash reports. This switch controls Analytics and Performance Monitoring, not crash reports or notifications.'**
  String get analyticsDisclosure;

  /// No description provided for @appCheckTitle.
  ///
  /// In en, this message translates to:
  /// **'App integrity check (monitor mode)'**
  String get appCheckTitle;

  /// No description provided for @appCheckBody.
  ///
  /// In en, this message translates to:
  /// **'Firebase App Check verifies this is a genuine Hutatsu app; monitor only, never blocks features'**
  String get appCheckBody;

  /// No description provided for @appCheckDisclosure.
  ///
  /// In en, this message translates to:
  /// **'When you are signed in with a non-Kids profile and incognito is off, Hutatsu asks Google Firebase App Check to verify that requests come from a genuine, untampered copy of the app (Play Integrity on Android, App Attest/DeviceCheck on iOS). This is monitor mode only: nothing is blocked, and if verification fails the app keeps working as usual. No titles, searches, account or profile IDs are sent. Guests, Kids profiles, and incognito never start it; if you switch to one of those after it has started, Hutatsu stops requesting new tokens until you switch back or restart the app. On Apple TV it is unavailable and stays off.'**
  String get appCheckDisclosure;

  /// No description provided for @performanceTitle.
  ///
  /// In en, this message translates to:
  /// **'Performance monitoring'**
  String get performanceTitle;

  /// No description provided for @performanceBody.
  ///
  /// In en, this message translates to:
  /// **'Static startup and screen-render timing traces; same switch as Analytics, off for guests, Kids, and incognito'**
  String get performanceBody;

  /// No description provided for @performanceDisclosure.
  ///
  /// In en, this message translates to:
  /// **'When you are signed in with a non-Kids profile, incognito is off, and the Analytics switch above is on, Hutatsu sends Google Firebase Performance Monitoring timing traces with static names only (app startup and screen rendering) plus Firebase\'s automatic app and device performance data. Automatic network-request monitoring is disabled, and titles, searches, URLs, account or profile IDs, and custom attributes are not sent. Guests, Kids profiles, incognito, and turning the Analytics switch off always keep it off; switching to one of those stops collection and discards any trace in progress, but data already sent to Google cannot be recalled from the app. On Apple TV it is unavailable and stays off.'**
  String get performanceDisclosure;

  /// No description provided for @sourceTransparencyTitle.
  ///
  /// In en, this message translates to:
  /// **'Sources & quality'**
  String get sourceTransparencyTitle;

  /// No description provided for @sourceTransparencyBody.
  ///
  /// In en, this message translates to:
  /// **'What each source reports for this episode. Unknown means it has not been checked yet, not that it is missing.'**
  String get sourceTransparencyBody;

  /// No description provided for @checkSources.
  ///
  /// In en, this message translates to:
  /// **'Check sources'**
  String get checkSources;

  /// No description provided for @checkingSources.
  ///
  /// In en, this message translates to:
  /// **'Checking sources…'**
  String get checkingSources;

  /// No description provided for @sourceAvailable.
  ///
  /// In en, this message translates to:
  /// **'Available'**
  String get sourceAvailable;

  /// No description provided for @sourceUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Not available'**
  String get sourceUnavailable;

  /// No description provided for @sourceHealthUnknown.
  ///
  /// In en, this message translates to:
  /// **'Not checked yet'**
  String get sourceHealthUnknown;

  /// No description provided for @sourceResponding.
  ///
  /// In en, this message translates to:
  /// **'Responding'**
  String get sourceResponding;

  /// No description provided for @sourceRespondingSlowly.
  ///
  /// In en, this message translates to:
  /// **'Responding slowly'**
  String get sourceRespondingSlowly;

  /// No description provided for @sourceSkipped.
  ///
  /// In en, this message translates to:
  /// **'Skipped for now'**
  String get sourceSkipped;

  /// No description provided for @sourceRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Rate-limited — try again later'**
  String get sourceRateLimited;

  /// No description provided for @sourceQualityUnknown.
  ///
  /// In en, this message translates to:
  /// **'Quality unknown'**
  String get sourceQualityUnknown;

  /// No description provided for @sourceQualityList.
  ///
  /// In en, this message translates to:
  /// **'Quality: {qualities}'**
  String sourceQualityList(String qualities);

  /// No description provided for @sourceSubtitlesUnknown.
  ///
  /// In en, this message translates to:
  /// **'Subtitles unknown'**
  String get sourceSubtitlesUnknown;

  /// No description provided for @sourceSubtitlesNone.
  ///
  /// In en, this message translates to:
  /// **'No subtitles reported'**
  String get sourceSubtitlesNone;

  /// No description provided for @sourceSubtitlesList.
  ///
  /// In en, this message translates to:
  /// **'Subtitles: {languages}'**
  String sourceSubtitlesList(String languages);

  /// No description provided for @lastSuccessfulSource.
  ///
  /// In en, this message translates to:
  /// **'Last successful source'**
  String get lastSuccessfulSource;

  /// No description provided for @lastSuccessfulSourceValue.
  ///
  /// In en, this message translates to:
  /// **'{name} · {time}'**
  String lastSuccessfulSourceValue(String name, String time);

  /// No description provided for @lastSuccessfulSourceQuality.
  ///
  /// In en, this message translates to:
  /// **'{name} · {quality} · {time}'**
  String lastSuccessfulSourceQuality(String name, String quality, String time);

  /// No description provided for @sourceTransparencyEmpty.
  ///
  /// In en, this message translates to:
  /// **'No sources to show yet'**
  String get sourceTransparencyEmpty;

  /// No description provided for @sourceTransparencyRetryAt.
  ///
  /// In en, this message translates to:
  /// **'Try again after {time}'**
  String sourceTransparencyRetryAt(String time);

  /// No description provided for @sourceRowSemantic.
  ///
  /// In en, this message translates to:
  /// **'{name}. {status}. {quality}. {subtitles}.'**
  String sourceRowSemantic(
    String name,
    String status,
    String quality,
    String subtitles,
  );

  /// No description provided for @sourceCheckedAt.
  ///
  /// In en, this message translates to:
  /// **'Checked {time}'**
  String sourceCheckedAt(String time);

  /// No description provided for @detailHandoffOffer.
  ///
  /// In en, this message translates to:
  /// **'Continue where you left off on your other device'**
  String get detailHandoffOffer;

  /// No description provided for @detailHandoffFromTv.
  ///
  /// In en, this message translates to:
  /// **'From your TV'**
  String get detailHandoffFromTv;

  /// No description provided for @detailHandoffFromPhone.
  ///
  /// In en, this message translates to:
  /// **'From your phone'**
  String get detailHandoffFromPhone;

  /// No description provided for @detailHandoffOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get detailHandoffOpen;

  /// No description provided for @detailHandoffConflict.
  ///
  /// In en, this message translates to:
  /// **'Both devices saved a different place. Which one should win?'**
  String get detailHandoffConflict;

  /// No description provided for @detailHandoffKeepMine.
  ///
  /// In en, this message translates to:
  /// **'Keep this device'**
  String get detailHandoffKeepMine;

  /// No description provided for @detailHandoffKeepOther.
  ///
  /// In en, this message translates to:
  /// **'Use the other device'**
  String get detailHandoffKeepOther;

  /// No description provided for @webtoonPageGap.
  ///
  /// In en, this message translates to:
  /// **'Webtoon page gap'**
  String get webtoonPageGap;

  /// No description provided for @findInChapter.
  ///
  /// In en, this message translates to:
  /// **'Find in chapter'**
  String get findInChapter;

  /// No description provided for @findInChapterHint.
  ///
  /// In en, this message translates to:
  /// **'Search this chapter…'**
  String get findInChapterHint;

  /// No description provided for @findInChapterNoResults.
  ///
  /// In en, this message translates to:
  /// **'No results in this chapter'**
  String get findInChapterNoResults;

  /// No description provided for @findInChapterResults.
  ///
  /// In en, this message translates to:
  /// **'{count} results'**
  String findInChapterResults(int count);

  /// No description provided for @plugins.
  ///
  /// In en, this message translates to:
  /// **'Plugins'**
  String get plugins;

  /// No description provided for @pluginsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Install and manage plugins for this profile'**
  String get pluginsSubtitle;

  /// No description provided for @pluginNotRunningYet.
  ///
  /// In en, this message translates to:
  /// **'Installed plugins do not run yet. Execution arrives in a later update; installing only records and verifies the plugin.'**
  String get pluginNotRunningYet;

  /// No description provided for @pluginInstalledEmpty.
  ///
  /// In en, this message translates to:
  /// **'No plugins installed yet.'**
  String get pluginInstalledEmpty;

  /// No description provided for @pluginOfficialRepo.
  ///
  /// In en, this message translates to:
  /// **'Official Hutatsu repository'**
  String get pluginOfficialRepo;

  /// No description provided for @pluginOfficialRepoSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Plugins published by Hutatsu'**
  String get pluginOfficialRepoSubtitle;

  /// No description provided for @pluginAddFromIndex.
  ///
  /// In en, this message translates to:
  /// **'Add from index'**
  String get pluginAddFromIndex;

  /// No description provided for @pluginSideload.
  ///
  /// In en, this message translates to:
  /// **'Install manually (sideload)'**
  String get pluginSideload;

  /// No description provided for @pluginIndexUrlLabel.
  ///
  /// In en, this message translates to:
  /// **'Index URL (https)'**
  String get pluginIndexUrlLabel;

  /// No description provided for @pluginFetchIndex.
  ///
  /// In en, this message translates to:
  /// **'Fetch index'**
  String get pluginFetchIndex;

  /// No description provided for @pluginChooseFromIndex.
  ///
  /// In en, this message translates to:
  /// **'Choose a plugin'**
  String get pluginChooseFromIndex;

  /// No description provided for @pluginManifestPasteLabel.
  ///
  /// In en, this message translates to:
  /// **'Paste plugin manifest (JSON)'**
  String get pluginManifestPasteLabel;

  /// No description provided for @pluginExpectedHashLabel.
  ///
  /// In en, this message translates to:
  /// **'Expected SHA-256 hash'**
  String get pluginExpectedHashLabel;

  /// No description provided for @pluginSideloadWarning.
  ///
  /// In en, this message translates to:
  /// **'Manual installs come from outside any index. Only continue if you trust the source and the hash matches what the publisher gave you.'**
  String get pluginSideloadWarning;

  /// No description provided for @pluginSideloadAck.
  ///
  /// In en, this message translates to:
  /// **'I understand the risk of manual installation'**
  String get pluginSideloadAck;

  /// No description provided for @pluginConsentTitle.
  ///
  /// In en, this message translates to:
  /// **'Plugin permissions'**
  String get pluginConsentTitle;

  /// No description provided for @pluginConsentBody.
  ///
  /// In en, this message translates to:
  /// **'This plugin asks for the permissions below. Sensitive permissions need your explicit approval, one by one.'**
  String get pluginConsentBody;

  /// No description provided for @pluginSensitive.
  ///
  /// In en, this message translates to:
  /// **'Sensitive'**
  String get pluginSensitive;

  /// No description provided for @pluginUpdateConsentAck.
  ///
  /// In en, this message translates to:
  /// **'I understand this update changes the plugin and its permissions, and it will be switched off for every profile.'**
  String get pluginUpdateConsentAck;

  /// No description provided for @pluginEnableForProfile.
  ///
  /// In en, this message translates to:
  /// **'Enabled for this profile'**
  String get pluginEnableForProfile;

  /// No description provided for @pluginDisabled.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get pluginDisabled;

  /// No description provided for @pluginUninstallTitle.
  ///
  /// In en, this message translates to:
  /// **'Uninstall plugin?'**
  String get pluginUninstallTitle;

  /// No description provided for @pluginUninstallBody.
  ///
  /// In en, this message translates to:
  /// **'The plugin, its verified artifact and its per-profile switches will be removed.'**
  String get pluginUninstallBody;

  /// No description provided for @pluginProvenanceOfficial.
  ///
  /// In en, this message translates to:
  /// **'Official index'**
  String get pluginProvenanceOfficial;

  /// No description provided for @pluginProvenanceCommunity.
  ///
  /// In en, this message translates to:
  /// **'Community index'**
  String get pluginProvenanceCommunity;

  /// No description provided for @pluginProvenanceSideload.
  ///
  /// In en, this message translates to:
  /// **'Manual install'**
  String get pluginProvenanceSideload;

  /// No description provided for @pluginKindExtension.
  ///
  /// In en, this message translates to:
  /// **'Extension'**
  String get pluginKindExtension;

  /// No description provided for @pluginKindPlayer.
  ///
  /// In en, this message translates to:
  /// **'Player'**
  String get pluginKindPlayer;

  /// No description provided for @pluginKindReader.
  ///
  /// In en, this message translates to:
  /// **'Reader'**
  String get pluginKindReader;

  /// No description provided for @pluginKindMetadata.
  ///
  /// In en, this message translates to:
  /// **'Metadata'**
  String get pluginKindMetadata;

  /// No description provided for @pluginKindSync.
  ///
  /// In en, this message translates to:
  /// **'Sync'**
  String get pluginKindSync;

  /// No description provided for @pluginCapCatalogProvide.
  ///
  /// In en, this message translates to:
  /// **'Provide catalogue'**
  String get pluginCapCatalogProvide;

  /// No description provided for @pluginCapSearchProvide.
  ///
  /// In en, this message translates to:
  /// **'Provide search'**
  String get pluginCapSearchProvide;

  /// No description provided for @pluginCapMediaResolve.
  ///
  /// In en, this message translates to:
  /// **'Resolve media URLs'**
  String get pluginCapMediaResolve;

  /// No description provided for @pluginCapPlaybackProvide.
  ///
  /// In en, this message translates to:
  /// **'Provide playback'**
  String get pluginCapPlaybackProvide;

  /// No description provided for @pluginCapSubtitleProvide.
  ///
  /// In en, this message translates to:
  /// **'Provide subtitles'**
  String get pluginCapSubtitleProvide;

  /// No description provided for @pluginCapChapterProvide.
  ///
  /// In en, this message translates to:
  /// **'Provide chapters'**
  String get pluginCapChapterProvide;

  /// No description provided for @pluginCapPageProvide.
  ///
  /// In en, this message translates to:
  /// **'Provide pages'**
  String get pluginCapPageProvide;

  /// No description provided for @pluginCapTtsProvide.
  ///
  /// In en, this message translates to:
  /// **'Provide text-to-speech'**
  String get pluginCapTtsProvide;

  /// No description provided for @pluginCapDictionaryProvide.
  ///
  /// In en, this message translates to:
  /// **'Provide dictionary'**
  String get pluginCapDictionaryProvide;

  /// No description provided for @pluginCapReadingModeProvide.
  ///
  /// In en, this message translates to:
  /// **'Provide reading modes'**
  String get pluginCapReadingModeProvide;

  /// No description provided for @pluginCapMetadataProvide.
  ///
  /// In en, this message translates to:
  /// **'Provide metadata'**
  String get pluginCapMetadataProvide;

  /// No description provided for @pluginCapSyncRead.
  ///
  /// In en, this message translates to:
  /// **'Read sync data'**
  String get pluginCapSyncRead;

  /// No description provided for @pluginCapSyncWrite.
  ///
  /// In en, this message translates to:
  /// **'Write sync data'**
  String get pluginCapSyncWrite;

  /// No description provided for @pluginCapTrackerSyncProvide.
  ///
  /// In en, this message translates to:
  /// **'Sync with trackers'**
  String get pluginCapTrackerSyncProvide;

  /// No description provided for @pluginCapBackupProvide.
  ///
  /// In en, this message translates to:
  /// **'Provide backup'**
  String get pluginCapBackupProvide;

  /// No description provided for @pluginCapNetworkFetch.
  ///
  /// In en, this message translates to:
  /// **'Fetch data from the network'**
  String get pluginCapNetworkFetch;

  /// No description provided for @pluginCapOwnStorage.
  ///
  /// In en, this message translates to:
  /// **'Use its own storage'**
  String get pluginCapOwnStorage;

  /// No description provided for @pluginCapDownloadWrite.
  ///
  /// In en, this message translates to:
  /// **'Write downloads'**
  String get pluginCapDownloadWrite;

  /// No description provided for @pluginCapNotificationShow.
  ///
  /// In en, this message translates to:
  /// **'Show notifications'**
  String get pluginCapNotificationShow;

  /// No description provided for @pluginKidsBlocked.
  ///
  /// In en, this message translates to:
  /// **'Plugins are not available for Kids profiles.'**
  String get pluginKidsBlocked;

  /// No description provided for @pluginIncognitoBlocked.
  ///
  /// In en, this message translates to:
  /// **'Plugins cannot be installed or switched on in incognito mode.'**
  String get pluginIncognitoBlocked;

  /// No description provided for @pluginIdentityBlocked.
  ///
  /// In en, this message translates to:
  /// **'Your profile is not loaded yet, so plugins are unavailable.'**
  String get pluginIdentityBlocked;

  /// No description provided for @pluginAdultToggleNeeded.
  ///
  /// In en, this message translates to:
  /// **'This plugin is for adults. Turn on the 18+ toggles in Privacy first.'**
  String get pluginAdultToggleNeeded;

  /// No description provided for @pluginHashMismatch.
  ///
  /// In en, this message translates to:
  /// **'The downloaded file does not match its SHA-256 hash, so nothing was installed.'**
  String get pluginHashMismatch;

  /// No description provided for @pluginFetchFailed.
  ///
  /// In en, this message translates to:
  /// **'The plugin source could not be reached. Nothing was changed.'**
  String get pluginFetchFailed;

  /// No description provided for @pluginIndexInvalid.
  ///
  /// In en, this message translates to:
  /// **'That index is not a valid plugin index. Nothing was installed.'**
  String get pluginIndexInvalid;

  /// No description provided for @pluginManifestInvalid.
  ///
  /// In en, this message translates to:
  /// **'That manifest is not valid. Nothing was installed.'**
  String get pluginManifestInvalid;

  /// No description provided for @pluginAlreadyInstalled.
  ///
  /// In en, this message translates to:
  /// **'This plugin is already installed.'**
  String get pluginAlreadyInstalled;

  /// No description provided for @pluginNotInstalled.
  ///
  /// In en, this message translates to:
  /// **'This plugin is not installed.'**
  String get pluginNotInstalled;

  /// No description provided for @pluginTooMany.
  ///
  /// In en, this message translates to:
  /// **'Too many plugins are installed. Uninstall one first.'**
  String get pluginTooMany;

  /// No description provided for @pluginInstalledBadge.
  ///
  /// In en, this message translates to:
  /// **'Installed'**
  String get pluginInstalledBadge;

  /// No description provided for @pluginUpdateBadge.
  ///
  /// In en, this message translates to:
  /// **'Update available'**
  String get pluginUpdateBadge;

  /// No description provided for @pluginDetailManifestHash.
  ///
  /// In en, this message translates to:
  /// **'Manifest SHA-256'**
  String get pluginDetailManifestHash;

  /// No description provided for @pluginDetailArtifactHash.
  ///
  /// In en, this message translates to:
  /// **'Artifact SHA-256'**
  String get pluginDetailArtifactHash;

  /// No description provided for @pluginDetailEntryHash.
  ///
  /// In en, this message translates to:
  /// **'Entry SHA-256 (pinned)'**
  String get pluginDetailEntryHash;

  /// No description provided for @pluginDetailIndexSource.
  ///
  /// In en, this message translates to:
  /// **'Index source'**
  String get pluginDetailIndexSource;

  /// No description provided for @pluginDetailAuthor.
  ///
  /// In en, this message translates to:
  /// **'Author'**
  String get pluginDetailAuthor;

  /// No description provided for @pluginUnknownAuthor.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get pluginUnknownAuthor;

  /// No description provided for @pluginNsfwBadge.
  ///
  /// In en, this message translates to:
  /// **'18+'**
  String get pluginNsfwBadge;

  /// No description provided for @pluginStoreCorrupt.
  ///
  /// In en, this message translates to:
  /// **'Some saved plugin records are damaged. Installing, updating, and enabling are paused, but disabling and uninstalling still work.'**
  String get pluginStoreCorrupt;

  /// No description provided for @pluginNoChange.
  ///
  /// In en, this message translates to:
  /// **'This plugin is already up to date.'**
  String get pluginNoChange;

  /// No description provided for @pluginConsentNeeded.
  ///
  /// In en, this message translates to:
  /// **'Approve every sensitive permission to continue.'**
  String get pluginConsentNeeded;

  /// No description provided for @pluginGateRejected.
  ///
  /// In en, this message translates to:
  /// **'This plugin was refused by the safety checks. Nothing was changed.'**
  String get pluginGateRejected;

  /// No description provided for @pluginVersionTooOld.
  ///
  /// In en, this message translates to:
  /// **'This plugin needs a newer version of Hutatsu.'**
  String get pluginVersionTooOld;

  /// No description provided for @pluginUrlRejected.
  ///
  /// In en, this message translates to:
  /// **'That address is not an allowed public https address.'**
  String get pluginUrlRejected;

  /// No description provided for @pluginSideloadHashNeeded.
  ///
  /// In en, this message translates to:
  /// **'Manual install needs the exact SHA-256 hash from the publisher.'**
  String get pluginSideloadHashNeeded;

  /// No description provided for @pluginWorking.
  ///
  /// In en, this message translates to:
  /// **'Working…'**
  String get pluginWorking;

  /// No description provided for @pluginDetailVersion.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get pluginDetailVersion;

  /// No description provided for @pluginDetailKind.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get pluginDetailKind;

  /// No description provided for @pluginDetailSource.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get pluginDetailSource;

  /// No description provided for @pluginDisableAction.
  ///
  /// In en, this message translates to:
  /// **'Switch off'**
  String get pluginDisableAction;

  /// No description provided for @pluginDetailArtifactHost.
  ///
  /// In en, this message translates to:
  /// **'Artifact host'**
  String get pluginDetailArtifactHost;

  /// No description provided for @pluginDetailEntryHost.
  ///
  /// In en, this message translates to:
  /// **'Entry host'**
  String get pluginDetailEntryHost;

  /// No description provided for @pluginDetailHomepage.
  ///
  /// In en, this message translates to:
  /// **'Homepage'**
  String get pluginDetailHomepage;

  /// No description provided for @pluginDetailArtifactPath.
  ///
  /// In en, this message translates to:
  /// **'Artifact path'**
  String get pluginDetailArtifactPath;

  /// No description provided for @pluginDetailEntryPath.
  ///
  /// In en, this message translates to:
  /// **'Entry path'**
  String get pluginDetailEntryPath;

  /// No description provided for @trailer.
  ///
  /// In en, this message translates to:
  /// **'Trailer'**
  String get trailer;

  /// No description provided for @gallery.
  ///
  /// In en, this message translates to:
  /// **'Gallery'**
  String get gallery;

  /// No description provided for @posterArtwork.
  ///
  /// In en, this message translates to:
  /// **'Poster artwork'**
  String get posterArtwork;

  /// No description provided for @backdropArtwork.
  ///
  /// In en, this message translates to:
  /// **'Backdrop artwork'**
  String get backdropArtwork;

  /// No description provided for @personalNotesTitle.
  ///
  /// In en, this message translates to:
  /// **'Your notes & rating'**
  String get personalNotesTitle;

  /// No description provided for @personalLocalOnly.
  ///
  /// In en, this message translates to:
  /// **'Only on this device, only for this profile. Never synced or sent anywhere.'**
  String get personalLocalOnly;

  /// No description provided for @personalRating.
  ///
  /// In en, this message translates to:
  /// **'Your rating'**
  String get personalRating;

  /// No description provided for @personalNotRated.
  ///
  /// In en, this message translates to:
  /// **'Not rated yet'**
  String get personalNotRated;

  /// No description provided for @personalNote.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get personalNote;

  /// No description provided for @personalNoteEmpty.
  ///
  /// In en, this message translates to:
  /// **'No note yet. Add what you want to remember about this title.'**
  String get personalNoteEmpty;

  /// No description provided for @personalTags.
  ///
  /// In en, this message translates to:
  /// **'Your tags'**
  String get personalTags;

  /// No description provided for @personalTagsHint.
  ///
  /// In en, this message translates to:
  /// **'Separated by commas, e.g. favorite, rewatch'**
  String get personalTagsHint;

  /// No description provided for @personalEpisodeNotes.
  ///
  /// In en, this message translates to:
  /// **'Episode notes'**
  String get personalEpisodeNotes;

  /// No description provided for @personalChapterNotes.
  ///
  /// In en, this message translates to:
  /// **'Chapter notes'**
  String get personalChapterNotes;

  /// No description provided for @personalEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit notes & rating'**
  String get personalEdit;

  /// No description provided for @personalDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete your rating, notes and tags for this title? This only removes them from this profile on this device.'**
  String get personalDeleteConfirm;

  /// No description provided for @statsPersonalTitle.
  ///
  /// In en, this message translates to:
  /// **'Your ratings & notes (all time, this profile)'**
  String get statsPersonalTitle;

  /// No description provided for @statsPersonalRated.
  ///
  /// In en, this message translates to:
  /// **'Titles you rated: {count}'**
  String statsPersonalRated(int count);

  /// No description provided for @statsPersonalAverage.
  ///
  /// In en, this message translates to:
  /// **'Your average rating: {value} / 10'**
  String statsPersonalAverage(String value);

  /// No description provided for @statsPersonalNotes.
  ///
  /// In en, this message translates to:
  /// **'Notes you wrote: {count}'**
  String statsPersonalNotes(int count);

  /// No description provided for @detailWatched.
  ///
  /// In en, this message translates to:
  /// **'Watched'**
  String get detailWatched;

  /// No description provided for @detailNotWatched.
  ///
  /// In en, this message translates to:
  /// **'Not watched'**
  String get detailNotWatched;

  /// No description provided for @detailRead.
  ///
  /// In en, this message translates to:
  /// **'Read'**
  String get detailRead;

  /// No description provided for @detailNotRead.
  ///
  /// In en, this message translates to:
  /// **'Not read'**
  String get detailNotRead;

  /// No description provided for @detailMute.
  ///
  /// In en, this message translates to:
  /// **'Mute'**
  String get detailMute;

  /// No description provided for @detailUnmute.
  ///
  /// In en, this message translates to:
  /// **'Unmute'**
  String get detailUnmute;

  /// No description provided for @detailPlayTrailer.
  ///
  /// In en, this message translates to:
  /// **'Play trailer'**
  String get detailPlayTrailer;

  /// No description provided for @detailPauseTrailer.
  ///
  /// In en, this message translates to:
  /// **'Pause trailer'**
  String get detailPauseTrailer;

  /// No description provided for @detailTrailerFullscreen.
  ///
  /// In en, this message translates to:
  /// **'Open trailer fullscreen'**
  String get detailTrailerFullscreen;

  /// No description provided for @detailRating.
  ///
  /// In en, this message translates to:
  /// **'Rating {value}'**
  String detailRating(String value);

  /// No description provided for @detailRatingUnknown.
  ///
  /// In en, this message translates to:
  /// **'Rating unknown'**
  String get detailRatingUnknown;

  /// No description provided for @detailYearUnknown.
  ///
  /// In en, this message translates to:
  /// **'Year unknown'**
  String get detailYearUnknown;

  /// No description provided for @detailGenreUnknown.
  ///
  /// In en, this message translates to:
  /// **'Genre unknown'**
  String get detailGenreUnknown;

  /// No description provided for @detailRatingValue.
  ///
  /// In en, this message translates to:
  /// **'Rating {value}'**
  String detailRatingValue(String value);

  /// No description provided for @detailYearValue.
  ///
  /// In en, this message translates to:
  /// **'Year {value}'**
  String detailYearValue(String value);

  /// No description provided for @detailGenresValue.
  ///
  /// In en, this message translates to:
  /// **'Genres {value}'**
  String detailGenresValue(String value);

  /// No description provided for @detailKidsBlockedTitle.
  ///
  /// In en, this message translates to:
  /// **'Not available for Kids profiles'**
  String get detailKidsBlockedTitle;

  /// No description provided for @detailKidsBlockedBody.
  ///
  /// In en, this message translates to:
  /// **'This title is marked for adults, so it stays hidden in a Kids profile.'**
  String get detailKidsBlockedBody;

  /// No description provided for @unwatchedOnly.
  ///
  /// In en, this message translates to:
  /// **'Unwatched only'**
  String get unwatchedOnly;

  /// No description provided for @unreadOnly.
  ///
  /// In en, this message translates to:
  /// **'Unread only'**
  String get unreadOnly;

  /// No description provided for @sortAscending.
  ///
  /// In en, this message translates to:
  /// **'Sort ascending'**
  String get sortAscending;

  /// No description provided for @sortDescending.
  ///
  /// In en, this message translates to:
  /// **'Sort descending'**
  String get sortDescending;

  /// No description provided for @previousSeason.
  ///
  /// In en, this message translates to:
  /// **'Previous season'**
  String get previousSeason;

  /// No description provided for @nextSeason.
  ///
  /// In en, this message translates to:
  /// **'Next season'**
  String get nextSeason;

  /// No description provided for @markAllWatched.
  ///
  /// In en, this message translates to:
  /// **'Mark all as watched'**
  String get markAllWatched;

  /// No description provided for @markAllRead.
  ///
  /// In en, this message translates to:
  /// **'Mark all as read'**
  String get markAllRead;

  /// No description provided for @markAllWatchedQuestion.
  ///
  /// In en, this message translates to:
  /// **'Mark {count} episodes as watched?'**
  String markAllWatchedQuestion(int count);

  /// No description provided for @markAllReadQuestion.
  ///
  /// In en, this message translates to:
  /// **'Mark {count} chapters as read?'**
  String markAllReadQuestion(int count);

  /// No description provided for @bulkMarkSeasonWarning.
  ///
  /// In en, this message translates to:
  /// **'This marks every available episode in season {season} that is not already watched. You can undo it from the menu afterwards, but tracker progress, if synced, will not be undone.'**
  String bulkMarkSeasonWarning(int season);

  /// No description provided for @bulkMarkListWarning.
  ///
  /// In en, this message translates to:
  /// **'This marks every available item in this list that is not already finished. You can undo it from the menu afterwards, but tracker progress, if synced, will not be undone.'**
  String get bulkMarkListWarning;

  /// No description provided for @undoBulkMark.
  ///
  /// In en, this message translates to:
  /// **'Undo bulk mark'**
  String get undoBulkMark;

  /// No description provided for @bulkMarkUndone.
  ///
  /// In en, this message translates to:
  /// **'Bulk mark undone'**
  String get bulkMarkUndone;

  /// No description provided for @undoBulkMarkUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Undo is no longer available for that mark'**
  String get undoBulkMarkUnavailable;

  /// No description provided for @allEpisodesWatched.
  ///
  /// In en, this message translates to:
  /// **'All episodes watched'**
  String get allEpisodesWatched;

  /// No description provided for @allChaptersRead.
  ///
  /// In en, this message translates to:
  /// **'All chapters read'**
  String get allChaptersRead;

  /// No description provided for @remoteConfigTitle.
  ///
  /// In en, this message translates to:
  /// **'Remote configuration'**
  String get remoteConfigTitle;

  /// No description provided for @remoteConfigDisclosure.
  ///
  /// In en, this message translates to:
  /// **'Hutatsu can download non-personal feature flags and kill switches (for example a maintenance switch) from Firebase Remote Config. No account, profile, title, or search data is sent, and nothing is targeted at you personally. Downloading only happens for a signed-in adult profile with incognito off; guest, Kids, and incognito never download. Firebase receives the app installation and basic device details needed to serve the configuration. Turn this off to stop downloads on this device — the app then uses safe local defaults. Turning it back on needs a signed-in adult profile. This switch controls only Remote Config, not crash reports or notifications.'**
  String get remoteConfigDisclosure;

  /// No description provided for @remoteConfigStatusActive.
  ///
  /// In en, this message translates to:
  /// **'Active — checked for this profile'**
  String get remoteConfigStatusActive;

  /// No description provided for @remoteConfigStatusClosed.
  ///
  /// In en, this message translates to:
  /// **'Off right now — local defaults in use'**
  String get remoteConfigStatusClosed;

  /// No description provided for @remoteConfigStatusFetching.
  ///
  /// In en, this message translates to:
  /// **'Checking for updates…'**
  String get remoteConfigStatusFetching;

  /// No description provided for @remoteConfigStatusFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t download — local defaults in use'**
  String get remoteConfigStatusFailed;

  /// No description provided for @remoteConfigStatusUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Not available on this device'**
  String get remoteConfigStatusUnsupported;

  /// No description provided for @crashReportsTitle.
  ///
  /// In en, this message translates to:
  /// **'Crash reports'**
  String get crashReportsTitle;

  /// No description provided for @crashReportsDisclosure.
  ///
  /// In en, this message translates to:
  /// **'If Hutatsu crashes or hits a serious error, a report is sent to Google Firebase Crashlytics with only the error type, stack trace, app version, device model and OS, and static context such as the current screen name and content mode. Titles, searches, URLs, and account or profile IDs are not sent. Reporting only happens for a signed-in adult profile with incognito off; guest, Kids, and incognito never report. Turn this off to stop crash reporting on this device and delete unsent reports; reports already sent cannot be taken back. Turning it back on needs a signed-in adult profile. This switch controls only crash reports.'**
  String get crashReportsDisclosure;

  /// No description provided for @crashReportsStatusActive.
  ///
  /// In en, this message translates to:
  /// **'Active — reporting for this profile'**
  String get crashReportsStatusActive;

  /// No description provided for @crashReportsStatusClosed.
  ///
  /// In en, this message translates to:
  /// **'Off right now — nothing is reported'**
  String get crashReportsStatusClosed;

  /// No description provided for @crashReportsStatusFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t start — nothing is reported'**
  String get crashReportsStatusFailed;

  /// No description provided for @crashReportsStatusUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Not available on this device'**
  String get crashReportsStatusUnsupported;

  /// No description provided for @pushNotificationsTitle.
  ///
  /// In en, this message translates to:
  /// **'Push notifications'**
  String get pushNotificationsTitle;

  /// No description provided for @pushNotificationsDisclosure.
  ///
  /// In en, this message translates to:
  /// **'Hutatsu can receive broadcast notifications (news and updates) through Firebase Cloud Messaging. This device subscribes to a general announcements topic; no account, profile, title, or search data is sent, and notifications are not targeted at you personally. Firebase receives the app installation and basic device details needed to deliver notifications. Subscribing only happens for a signed-in adult profile with incognito off; guest, Kids, and incognito never subscribe, and switching to them unsubscribes this device and deletes its notification token. Turn this off to stop broadcast notifications on this device. Turning it back on needs a signed-in adult profile. This switch controls only broadcast notifications, not episode alerts, crash reports, or Remote Config.'**
  String get pushNotificationsDisclosure;

  /// No description provided for @pushNotificationsStatusActive.
  ///
  /// In en, this message translates to:
  /// **'Active — subscribed for this profile'**
  String get pushNotificationsStatusActive;

  /// No description provided for @pushNotificationsStatusClosed.
  ///
  /// In en, this message translates to:
  /// **'Off right now — not subscribed'**
  String get pushNotificationsStatusClosed;

  /// No description provided for @pushNotificationsStatusPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Blocked — notification permission is denied in system settings'**
  String get pushNotificationsStatusPermissionDenied;

  /// No description provided for @pushNotificationsStatusFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t start — not subscribed'**
  String get pushNotificationsStatusFailed;

  /// No description provided for @pushNotificationsStatusUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Not available on this device'**
  String get pushNotificationsStatusUnsupported;

  /// No description provided for @releaseScheduleTitle.
  ///
  /// In en, this message translates to:
  /// **'Release schedule'**
  String get releaseScheduleTitle;

  /// No description provided for @releaseScheduleUnknown.
  ///
  /// In en, this message translates to:
  /// **'No confirmed release schedule from the source yet.'**
  String get releaseScheduleUnknown;

  /// No description provided for @releaseScheduleNext.
  ///
  /// In en, this message translates to:
  /// **'Episode {episode} · {when}'**
  String releaseScheduleNext(int episode, String when);

  /// No description provided for @releaseScheduleIn.
  ///
  /// In en, this message translates to:
  /// **'in {countdown}'**
  String releaseScheduleIn(String countdown);

  /// No description provided for @releaseScheduleReleased.
  ///
  /// In en, this message translates to:
  /// **'Already released — the next schedule is not known yet.'**
  String get releaseScheduleReleased;

  /// No description provided for @releaseScheduleSource.
  ///
  /// In en, this message translates to:
  /// **'Source: {source}'**
  String releaseScheduleSource(String source);

  /// No description provided for @releaseScheduleStale.
  ///
  /// In en, this message translates to:
  /// **'This schedule data may be out of date.'**
  String get releaseScheduleStale;

  /// No description provided for @releaseScheduleFreshnessUnknown.
  ///
  /// In en, this message translates to:
  /// **'How fresh this schedule is is unknown.'**
  String get releaseScheduleFreshnessUnknown;

  /// No description provided for @releaseScheduleNotify.
  ///
  /// In en, this message translates to:
  /// **'Notify me at release'**
  String get releaseScheduleNotify;

  /// No description provided for @releaseScheduleNotifyOn.
  ///
  /// In en, this message translates to:
  /// **'Release notification on for this profile.'**
  String get releaseScheduleNotifyOn;

  /// No description provided for @releaseScheduleNotifyOff.
  ///
  /// In en, this message translates to:
  /// **'Release notification off.'**
  String get releaseScheduleNotifyOff;

  /// No description provided for @releaseScheduleNotifyUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Sign in with a non-Kids profile and incognito off to get release notifications.'**
  String get releaseScheduleNotifyUnavailable;

  /// No description provided for @releaseScheduleGenericTitle.
  ///
  /// In en, this message translates to:
  /// **'A subscribed episode is out'**
  String get releaseScheduleGenericTitle;

  /// No description provided for @releaseScheduleBody.
  ///
  /// In en, this message translates to:
  /// **'Episode {episode} is out now'**
  String releaseScheduleBody(int episode);

  /// No description provided for @becauseYouWatched.
  ///
  /// In en, this message translates to:
  /// **'Because you watched {title} · {genres}'**
  String becauseYouWatched(String title, String genres);

  /// No description provided for @becauseYouRead.
  ///
  /// In en, this message translates to:
  /// **'Because you read {title} · {genres}'**
  String becauseYouRead(String title, String genres);

  /// No description provided for @statsBusiestDay.
  ///
  /// In en, this message translates to:
  /// **'Busiest day'**
  String get statsBusiestDay;

  /// No description provided for @statsFavoriteWeekday.
  ///
  /// In en, this message translates to:
  /// **'Favorite day of the week'**
  String get statsFavoriteWeekday;

  /// No description provided for @statsAveragePerActiveDay.
  ///
  /// In en, this message translates to:
  /// **'Average per active day'**
  String get statsAveragePerActiveDay;

  /// No description provided for @statsActiveDays.
  ///
  /// In en, this message translates to:
  /// **'Active days: {count}'**
  String statsActiveDays(int count);

  /// No description provided for @statsPrevPeriodTitle.
  ///
  /// In en, this message translates to:
  /// **'Compared with the same stretch of the previous period'**
  String get statsPrevPeriodTitle;

  /// No description provided for @statsPrevDeltaPercent.
  ///
  /// In en, this message translates to:
  /// **'{percent}% total credited time (recorded + estimated) so far, vs the same stretch of the previous period'**
  String statsPrevDeltaPercent(String percent);

  /// No description provided for @statsPrevNoComparison.
  ///
  /// In en, this message translates to:
  /// **'No credited time in the same stretch of the previous period to compare with yet.'**
  String get statsPrevNoComparison;

  /// No description provided for @statsPrevRecorded.
  ///
  /// In en, this message translates to:
  /// **'Same stretch of previous period, recorded time: {duration}'**
  String statsPrevRecorded(String duration);

  /// No description provided for @statsPrevEstimated.
  ///
  /// In en, this message translates to:
  /// **'Same stretch of previous period, estimated time: {duration}'**
  String statsPrevEstimated(String duration);

  /// No description provided for @statsPrevEpisodes.
  ///
  /// In en, this message translates to:
  /// **'Same stretch of previous period, episodes finished: {count}'**
  String statsPrevEpisodes(int count);

  /// No description provided for @statsPrevChapters.
  ///
  /// In en, this message translates to:
  /// **'Same stretch of previous period, chapters finished: {count}'**
  String statsPrevChapters(int count);

  /// No description provided for @statsMonthlyTrend.
  ///
  /// In en, this message translates to:
  /// **'Last 6 months (current month so far)'**
  String get statsMonthlyTrend;

  /// No description provided for @statsTrendMonthLabel.
  ///
  /// In en, this message translates to:
  /// **'{month}: recorded {recorded}, estimated {estimated}'**
  String statsTrendMonthLabel(String month, String recorded, String estimated);

  /// No description provided for @statsTopGenres.
  ///
  /// In en, this message translates to:
  /// **'Top genres'**
  String get statsTopGenres;

  /// No description provided for @statsTopTitles.
  ///
  /// In en, this message translates to:
  /// **'Top titles'**
  String get statsTopTitles;

  /// No description provided for @statsKidsGateNote.
  ///
  /// In en, this message translates to:
  /// **'Kids profile: only titles verified as not adult are counted. Adult and unverified titles are excluded, device history is hidden, and sharing is off.'**
  String get statsKidsGateNote;

  /// No description provided for @statsKidsExcluded.
  ///
  /// In en, this message translates to:
  /// **'{count} adult or unverified records in this period were excluded.'**
  String statsKidsExcluded(int count);

  /// No description provided for @statsIncognitoNote.
  ///
  /// In en, this message translates to:
  /// **'Incognito is on: these numbers are from before incognito, nothing new is being recorded, and sharing is off.'**
  String get statsIncognitoNote;

  /// No description provided for @echoSleepEndOfTrack.
  ///
  /// In en, this message translates to:
  /// **'End of track'**
  String get echoSleepEndOfTrack;

  /// No description provided for @echoEq.
  ///
  /// In en, this message translates to:
  /// **'Equalizer'**
  String get echoEq;

  /// No description provided for @echoEqFlat.
  ///
  /// In en, this message translates to:
  /// **'Flat'**
  String get echoEqFlat;

  /// No description provided for @echoEqBass.
  ///
  /// In en, this message translates to:
  /// **'Bass'**
  String get echoEqBass;

  /// No description provided for @echoEqVocal.
  ///
  /// In en, this message translates to:
  /// **'Vocal'**
  String get echoEqVocal;

  /// No description provided for @echoEqBright.
  ///
  /// In en, this message translates to:
  /// **'Bright'**
  String get echoEqBright;

  /// No description provided for @echoEqPodcast.
  ///
  /// In en, this message translates to:
  /// **'Podcast'**
  String get echoEqPodcast;

  /// No description provided for @echoEqNight.
  ///
  /// In en, this message translates to:
  /// **'Night'**
  String get echoEqNight;

  /// No description provided for @echoCrossfade.
  ///
  /// In en, this message translates to:
  /// **'Crossfade'**
  String get echoCrossfade;

  /// No description provided for @echoCrossfadeSeconds.
  ///
  /// In en, this message translates to:
  /// **'{count} sec'**
  String echoCrossfadeSeconds(int count);

  /// No description provided for @echoGapless.
  ///
  /// In en, this message translates to:
  /// **'Gapless'**
  String get echoGapless;

  /// No description provided for @echoReplayGain.
  ///
  /// In en, this message translates to:
  /// **'Replay Gain'**
  String get echoReplayGain;

  /// No description provided for @echoLoudnessIntegrated.
  ///
  /// In en, this message translates to:
  /// **'Integrated loudness'**
  String get echoLoudnessIntegrated;

  /// No description provided for @echoLoudnessTruePeak.
  ///
  /// In en, this message translates to:
  /// **'True peak'**
  String get echoLoudnessTruePeak;

  /// No description provided for @echoLoudnessRange.
  ///
  /// In en, this message translates to:
  /// **'Loudness range'**
  String get echoLoudnessRange;

  /// No description provided for @echoSleepRemaining.
  ///
  /// In en, this message translates to:
  /// **'Sleep in {time}'**
  String echoSleepRemaining(String time);

  /// No description provided for @ratingUpper.
  ///
  /// In en, this message translates to:
  /// **'RATING'**
  String get ratingUpper;

  /// No description provided for @sortHighestRated.
  ///
  /// In en, this message translates to:
  /// **'Highest rated'**
  String get sortHighestRated;

  /// No description provided for @searchRatingUnknownNote.
  ///
  /// In en, this message translates to:
  /// **'some results have no rating'**
  String get searchRatingUnknownNote;

  /// No description provided for @profileEditProfile.
  ///
  /// In en, this message translates to:
  /// **'Edit profile'**
  String get profileEditProfile;

  /// No description provided for @profileKidsProfile.
  ///
  /// In en, this message translates to:
  /// **'Kids profile'**
  String get profileKidsProfile;

  /// No description provided for @profileAddBio.
  ///
  /// In en, this message translates to:
  /// **'Add a bio'**
  String get profileAddBio;

  /// No description provided for @profileInProgress.
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get profileInProgress;

  /// No description provided for @profileRemote.
  ///
  /// In en, this message translates to:
  /// **'Remote'**
  String get profileRemote;

  /// No description provided for @profileRemoteHint.
  ///
  /// In en, this message translates to:
  /// **'Control your TV with this phone'**
  String get profileRemoteHint;

  /// No description provided for @profileSwitchProfile.
  ///
  /// In en, this message translates to:
  /// **'Switch profile: {name}'**
  String profileSwitchProfile(String name);

  /// No description provided for @profileAvatarSemantics.
  ///
  /// In en, this message translates to:
  /// **'{name} avatar'**
  String profileAvatarSemantics(String name);

  /// No description provided for @profileMyListHint.
  ///
  /// In en, this message translates to:
  /// **'Open your saved list'**
  String get profileMyListHint;

  /// No description provided for @profileHistoryHint.
  ///
  /// In en, this message translates to:
  /// **'Open your watch and reading history'**
  String get profileHistoryHint;

  /// No description provided for @profileChooseAvatar.
  ///
  /// In en, this message translates to:
  /// **'Choose avatar'**
  String get profileChooseAvatar;

  /// No description provided for @profileChangeAvatar.
  ///
  /// In en, this message translates to:
  /// **'Change avatar'**
  String get profileChangeAvatar;

  /// No description provided for @profileRemoveAvatar.
  ///
  /// In en, this message translates to:
  /// **'Remove avatar'**
  String get profileRemoveAvatar;

  /// No description provided for @profileAvatarLabel.
  ///
  /// In en, this message translates to:
  /// **'Profile avatar'**
  String get profileAvatarLabel;

  /// No description provided for @profilePhotoFromGallery.
  ///
  /// In en, this message translates to:
  /// **'Photo from gallery'**
  String get profilePhotoFromGallery;

  /// No description provided for @profilePhotoFromGallerySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Choose an image on this device'**
  String get profilePhotoFromGallerySubtitle;

  /// No description provided for @profileAnimatedGifFile.
  ///
  /// In en, this message translates to:
  /// **'Animated GIF file'**
  String get profileAnimatedGifFile;

  /// No description provided for @profileAnimatedGifFileSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Choose a GIF on this device'**
  String get profileAnimatedGifFileSubtitle;

  /// No description provided for @profileSearchGifs.
  ///
  /// In en, this message translates to:
  /// **'Search GIFs'**
  String get profileSearchGifs;

  /// No description provided for @profileSearchGifsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Find an animated avatar online'**
  String get profileSearchGifsSubtitle;

  /// No description provided for @profileAddProfile.
  ///
  /// In en, this message translates to:
  /// **'Add profile'**
  String get profileAddProfile;

  /// No description provided for @profileNewProfile.
  ///
  /// In en, this message translates to:
  /// **'New profile'**
  String get profileNewProfile;

  /// No description provided for @profileUploading.
  ///
  /// In en, this message translates to:
  /// **'Uploading…'**
  String get profileUploading;

  /// No description provided for @profileBio.
  ///
  /// In en, this message translates to:
  /// **'Bio'**
  String get profileBio;

  /// No description provided for @profileBioHint.
  ///
  /// In en, this message translates to:
  /// **'Add a short bio'**
  String get profileBioHint;

  /// No description provided for @profileBioTooLong.
  ///
  /// In en, this message translates to:
  /// **'Bio is too long'**
  String get profileBioTooLong;

  /// No description provided for @profileCover.
  ///
  /// In en, this message translates to:
  /// **'Profile cover'**
  String get profileCover;

  /// No description provided for @profileCoverSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Optional image for your profile'**
  String get profileCoverSubtitle;

  /// No description provided for @profileAddCover.
  ///
  /// In en, this message translates to:
  /// **'Add cover'**
  String get profileAddCover;

  /// No description provided for @profileChangeCover.
  ///
  /// In en, this message translates to:
  /// **'Change cover'**
  String get profileChangeCover;

  /// No description provided for @profileRemoveCover.
  ///
  /// In en, this message translates to:
  /// **'Remove cover'**
  String get profileRemoveCover;

  /// No description provided for @profileKidsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Hide adult-rated catalogue titles'**
  String get profileKidsSubtitle;

  /// No description provided for @profileUsePrimarySources.
  ///
  /// In en, this message translates to:
  /// **'Use primary sources'**
  String get profileUsePrimarySources;

  /// No description provided for @profileUsePrimarySourcesOnSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Shares the main profile\'s sources. Only it can add or remove them.'**
  String get profileUsePrimarySourcesOnSubtitle;

  /// No description provided for @profileUsePrimarySourcesOffSubtitle.
  ///
  /// In en, this message translates to:
  /// **'This profile keeps its own list of sources, starting empty.'**
  String get profileUsePrimarySourcesOffSubtitle;

  /// No description provided for @profileKidsDisclaimer.
  ///
  /// In en, this message translates to:
  /// **'Kids profiles hide adult-rated catalogue titles only when ratings are available. This is not a parental lock.'**
  String get profileKidsDisclaimer;

  /// No description provided for @profileDeleteProfile.
  ///
  /// In en, this message translates to:
  /// **'Delete profile'**
  String get profileDeleteProfile;

  /// No description provided for @profileLockRequiredSubtitle.
  ///
  /// In en, this message translates to:
  /// **'PIN required to open this profile'**
  String get profileLockRequiredSubtitle;

  /// No description provided for @profileCouldNotUpdateAccountName.
  ///
  /// In en, this message translates to:
  /// **'Could not update account name'**
  String get profileCouldNotUpdateAccountName;

  /// No description provided for @profileCouldNotUpdateProfileName.
  ///
  /// In en, this message translates to:
  /// **'Could not update profile name'**
  String get profileCouldNotUpdateProfileName;

  /// No description provided for @profileCouldNotRestoreAccountName.
  ///
  /// In en, this message translates to:
  /// **'Could not restore account name; check your connection'**
  String get profileCouldNotRestoreAccountName;

  /// No description provided for @profileSavedOnDeviceSyncRetry.
  ///
  /// In en, this message translates to:
  /// **'Saved on this device; cloud sync will retry.'**
  String get profileSavedOnDeviceSyncRetry;

  /// No description provided for @profileGifTooLarge.
  ///
  /// In en, this message translates to:
  /// **'This GIF is too large to optimize safely. Try a smaller file.'**
  String get profileGifTooLarge;

  /// No description provided for @profileGifProcessFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t process or upload this GIF. Try a smaller file or check your connection.'**
  String get profileGifProcessFailed;

  /// No description provided for @profileGifReadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not read that GIF file.'**
  String get profileGifReadFailed;

  /// No description provided for @profilePhotoUploadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t upload photo'**
  String get profilePhotoUploadFailed;

  /// No description provided for @profileCoverSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in to upload a cover'**
  String get profileCoverSignIn;

  /// No description provided for @profileCoverUploadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t upload cover. Try another image.'**
  String get profileCoverUploadFailed;

  /// No description provided for @profileActionChangeAvatar.
  ///
  /// In en, this message translates to:
  /// **'change a profile avatar'**
  String get profileActionChangeAvatar;

  /// No description provided for @profileActionUploadAvatar.
  ///
  /// In en, this message translates to:
  /// **'upload a profile avatar'**
  String get profileActionUploadAvatar;

  /// No description provided for @profileActionUploadCover.
  ///
  /// In en, this message translates to:
  /// **'upload a profile cover'**
  String get profileActionUploadCover;

  /// No description provided for @downloadStorageBudget.
  ///
  /// In en, this message translates to:
  /// **'Storage budget'**
  String get downloadStorageBudget;

  /// No description provided for @downloadBudgetNoLimit.
  ///
  /// In en, this message translates to:
  /// **'No limit'**
  String get downloadBudgetNoLimit;

  /// No description provided for @downloadSkipsWatched.
  ///
  /// In en, this message translates to:
  /// **'Watched and downloaded episodes are skipped'**
  String get downloadSkipsWatched;

  /// No description provided for @downloadBudgetTrimmed.
  ///
  /// In en, this message translates to:
  /// **'{count} left out by budget'**
  String downloadBudgetTrimmed(int count);

  /// No description provided for @downloadBlockedKids.
  ///
  /// In en, this message translates to:
  /// **'Batch downloads are off for Kids profiles on this title'**
  String get downloadBlockedKids;

  /// No description provided for @downloadBlockedAdult.
  ///
  /// In en, this message translates to:
  /// **'Turn on adult titles in Settings to batch-download this title'**
  String get downloadBlockedAdult;

  /// No description provided for @downloadNextVolume.
  ///
  /// In en, this message translates to:
  /// **'Volume {volume} · {count} chapters'**
  String downloadNextVolume(int volume, int count);

  /// No description provided for @pluginKindDownload.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get pluginKindDownload;

  /// No description provided for @pluginCapDownloadPolicyProvide.
  ///
  /// In en, this message translates to:
  /// **'Provide download policy'**
  String get pluginCapDownloadPolicyProvide;

  /// No description provided for @pluginExecutorTitle.
  ///
  /// In en, this message translates to:
  /// **'Extension executor'**
  String get pluginExecutorTitle;

  /// No description provided for @pluginExecutorDeclarativeOnly.
  ///
  /// In en, this message translates to:
  /// **'Declarative only: a verified plan is interpreted by Hutatsu; third-party code is never run.'**
  String get pluginExecutorDeclarativeOnly;

  /// No description provided for @pluginExecutorStatusIdle.
  ///
  /// In en, this message translates to:
  /// **'Idle'**
  String get pluginExecutorStatusIdle;

  /// No description provided for @pluginExecutorStatusRunning.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get pluginExecutorStatusRunning;

  /// No description provided for @pluginExecutorStatusSucceeded.
  ///
  /// In en, this message translates to:
  /// **'Succeeded'**
  String get pluginExecutorStatusSucceeded;

  /// No description provided for @pluginExecutorStatusFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get pluginExecutorStatusFailed;

  /// No description provided for @pluginExecutorStatusBlocked.
  ///
  /// In en, this message translates to:
  /// **'Blocked'**
  String get pluginExecutorStatusBlocked;

  /// No description provided for @pluginExecutorLastOperation.
  ///
  /// In en, this message translates to:
  /// **'Last operation'**
  String get pluginExecutorLastOperation;

  /// No description provided for @pluginExecutorOperationSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get pluginExecutorOperationSearch;

  /// No description provided for @pluginExecutorOperationDetail.
  ///
  /// In en, this message translates to:
  /// **'Detail'**
  String get pluginExecutorOperationDetail;

  /// No description provided for @pluginExecutorOperationEpisodes.
  ///
  /// In en, this message translates to:
  /// **'Episodes'**
  String get pluginExecutorOperationEpisodes;

  /// No description provided for @pluginKindNotification.
  ///
  /// In en, this message translates to:
  /// **'Notification'**
  String get pluginKindNotification;

  /// No description provided for @pluginKindProfileSecurity.
  ///
  /// In en, this message translates to:
  /// **'Profile security'**
  String get pluginKindProfileSecurity;

  /// No description provided for @pluginCapNotificationPolicyProvide.
  ///
  /// In en, this message translates to:
  /// **'Provide notification policy'**
  String get pluginCapNotificationPolicyProvide;

  /// No description provided for @pluginCapLockPolicyProvide.
  ///
  /// In en, this message translates to:
  /// **'Provide profile lock policy'**
  String get pluginCapLockPolicyProvide;

  /// No description provided for @pluginKindCast.
  ///
  /// In en, this message translates to:
  /// **'Cast'**
  String get pluginKindCast;

  /// No description provided for @pluginCapCastProvide.
  ///
  /// In en, this message translates to:
  /// **'Provide cast'**
  String get pluginCapCastProvide;

  /// No description provided for @suggestedRepoRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Rate limited (429)'**
  String get suggestedRepoRateLimited;

  /// No description provided for @suggestedRepoBlocked.
  ///
  /// In en, this message translates to:
  /// **'Blocked'**
  String get suggestedRepoBlocked;

  /// No description provided for @fineSpeed.
  ///
  /// In en, this message translates to:
  /// **'Fine speed'**
  String get fineSpeed;

  /// No description provided for @audioEqualizer.
  ///
  /// In en, this message translates to:
  /// **'Equalizer'**
  String get audioEqualizer;

  /// No description provided for @eqPresetFlat.
  ///
  /// In en, this message translates to:
  /// **'Flat'**
  String get eqPresetFlat;

  /// No description provided for @eqPresetBass.
  ///
  /// In en, this message translates to:
  /// **'Bass'**
  String get eqPresetBass;

  /// No description provided for @eqPresetVoice.
  ///
  /// In en, this message translates to:
  /// **'Voice'**
  String get eqPresetVoice;

  /// No description provided for @eqPresetTreble.
  ///
  /// In en, this message translates to:
  /// **'Treble'**
  String get eqPresetTreble;

  /// No description provided for @eqPresetNight.
  ///
  /// In en, this message translates to:
  /// **'Night'**
  String get eqPresetNight;

  /// No description provided for @eqPresetAnime.
  ///
  /// In en, this message translates to:
  /// **'Anime'**
  String get eqPresetAnime;

  /// No description provided for @eqPresetCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get eqPresetCustom;

  /// No description provided for @abRepeat.
  ///
  /// In en, this message translates to:
  /// **'A–B repeat'**
  String get abRepeat;

  /// No description provided for @abRepeatOff.
  ///
  /// In en, this message translates to:
  /// **'Loop a chosen stretch of this episode.'**
  String get abRepeatOff;

  /// No description provided for @abRepeatStartSet.
  ///
  /// In en, this message translates to:
  /// **'Start set'**
  String get abRepeatStartSet;

  /// No description provided for @abRepeatSetStart.
  ///
  /// In en, this message translates to:
  /// **'Set start (A)'**
  String get abRepeatSetStart;

  /// No description provided for @abRepeatSetEnd.
  ///
  /// In en, this message translates to:
  /// **'Set end (B)'**
  String get abRepeatSetEnd;

  /// No description provided for @abRepeatClear.
  ///
  /// In en, this message translates to:
  /// **'Clear repeat'**
  String get abRepeatClear;

  /// No description provided for @abRepeatLoops.
  ///
  /// In en, this message translates to:
  /// **'{count} loops'**
  String abRepeatLoops(int count);

  /// No description provided for @managedExtensions.
  ///
  /// In en, this message translates to:
  /// **'Managed extensions'**
  String get managedExtensions;

  /// No description provided for @managedExtensionsDesc.
  ///
  /// In en, this message translates to:
  /// **'Official Hutatsu extensions and community extensions in one catalog.'**
  String get managedExtensionsDesc;

  /// No description provided for @managedExtensionsOfficial.
  ///
  /// In en, this message translates to:
  /// **'Official'**
  String get managedExtensionsOfficial;

  /// No description provided for @managedExtensionsCommunity.
  ///
  /// In en, this message translates to:
  /// **'Community'**
  String get managedExtensionsCommunity;

  /// No description provided for @managedExtensionsSearch.
  ///
  /// In en, this message translates to:
  /// **'Search extensions'**
  String get managedExtensionsSearch;

  /// No description provided for @managedExtensionsOfficialNote.
  ///
  /// In en, this message translates to:
  /// **'Official per-site extensions are managed automatically. You do not need to enter anything.'**
  String get managedExtensionsOfficialNote;

  /// No description provided for @managedExtensionsCommunityNote.
  ///
  /// In en, this message translates to:
  /// **'Community extensions are not installed automatically. Choose what to download and install from this app.'**
  String get managedExtensionsCommunityNote;

  /// No description provided for @managedExtensionsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Extensions are unavailable for this profile or mode.'**
  String get managedExtensionsUnavailable;

  /// No description provided for @managedExtensionsIndexUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The managed extension index is not available yet. Nothing has been installed automatically.'**
  String get managedExtensionsIndexUnavailable;

  /// No description provided for @managedExtensionsNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No extensions match your search or filter.'**
  String get managedExtensionsNoMatches;

  /// No description provided for @managedExtensionsManagedAutomatically.
  ///
  /// In en, this message translates to:
  /// **'Managed automatically'**
  String get managedExtensionsManagedAutomatically;

  /// No description provided for @managedExtensionsUnverified.
  ///
  /// In en, this message translates to:
  /// **'Unverified'**
  String get managedExtensionsUnverified;

  /// No description provided for @managedExtensionsAdult.
  ///
  /// In en, this message translates to:
  /// **'18+'**
  String get managedExtensionsAdult;

  /// No description provided for @managedExtTitle.
  ///
  /// In en, this message translates to:
  /// **'Managed extensions'**
  String get managedExtTitle;

  /// No description provided for @managedExtHubCount.
  ///
  /// In en, this message translates to:
  /// **'{count} extension sources'**
  String managedExtHubCount(int count);

  /// No description provided for @managedExtBlocked.
  ///
  /// In en, this message translates to:
  /// **'Extensions are not available for this profile.'**
  String get managedExtBlocked;

  /// No description provided for @managedExtOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline: showing the last known catalog. New installs are paused.'**
  String get managedExtOffline;

  /// No description provided for @managedExtNotPublished.
  ///
  /// In en, this message translates to:
  /// **'The managed extension index is not published yet.'**
  String get managedExtNotPublished;

  /// No description provided for @managedExtEmpty.
  ///
  /// In en, this message translates to:
  /// **'No extension sources here yet.'**
  String get managedExtEmpty;

  /// No description provided for @managedExtOfficial.
  ///
  /// In en, this message translates to:
  /// **'Official · auto-managed'**
  String get managedExtOfficial;

  /// No description provided for @managedExtUnverified.
  ///
  /// In en, this message translates to:
  /// **'Community · unverified'**
  String get managedExtUnverified;

  /// No description provided for @managedExtOfficialFilter.
  ///
  /// In en, this message translates to:
  /// **'Official'**
  String get managedExtOfficialFilter;

  /// No description provided for @managedExtCommunityFilter.
  ///
  /// In en, this message translates to:
  /// **'Community'**
  String get managedExtCommunityFilter;

  /// No description provided for @managedExtOfficialSection.
  ///
  /// In en, this message translates to:
  /// **'Official per site — managed automatically, nothing to enter'**
  String get managedExtOfficialSection;

  /// No description provided for @managedExtCommunitySection.
  ///
  /// In en, this message translates to:
  /// **'Community — unverified, install it yourself only'**
  String get managedExtCommunitySection;

  /// No description provided for @managedExtAutoManaged.
  ///
  /// In en, this message translates to:
  /// **'Managed automatically'**
  String get managedExtAutoManaged;

  /// No description provided for @managedExtNotInstalled.
  ///
  /// In en, this message translates to:
  /// **'Not installed'**
  String get managedExtNotInstalled;

  /// No description provided for @managedExtEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get managedExtEnabled;

  /// No description provided for @managedExtDisabled.
  ///
  /// In en, this message translates to:
  /// **'Disabled'**
  String get managedExtDisabled;

  /// No description provided for @managedExtInstalling.
  ///
  /// In en, this message translates to:
  /// **'Installing…'**
  String get managedExtInstalling;

  /// No description provided for @managedExtFailed.
  ///
  /// In en, this message translates to:
  /// **'Install failed'**
  String get managedExtFailed;

  /// No description provided for @managedExtHealthUnknown.
  ///
  /// In en, this message translates to:
  /// **'Health unknown'**
  String get managedExtHealthUnknown;

  /// No description provided for @managedExtHealthHealthy.
  ///
  /// In en, this message translates to:
  /// **'Healthy'**
  String get managedExtHealthHealthy;

  /// No description provided for @managedExtHealthDegraded.
  ///
  /// In en, this message translates to:
  /// **'Degraded'**
  String get managedExtHealthDegraded;

  /// No description provided for @managedExtHealthDown.
  ///
  /// In en, this message translates to:
  /// **'Down'**
  String get managedExtHealthDown;

  /// No description provided for @managedExtHealthBlocked.
  ///
  /// In en, this message translates to:
  /// **'Blocked'**
  String get managedExtHealthBlocked;

  /// No description provided for @managedExtSelectInstall.
  ///
  /// In en, this message translates to:
  /// **'Press OK to install it yourself (unverified)'**
  String get managedExtSelectInstall;

  /// No description provided for @managedExtSelectUpdate.
  ///
  /// In en, this message translates to:
  /// **'Press OK to update it yourself'**
  String get managedExtSelectUpdate;

  /// No description provided for @managedExtSelectRetry.
  ///
  /// In en, this message translates to:
  /// **'Press OK to retry'**
  String get managedExtSelectRetry;

  /// No description provided for @managedExtSelectEnable.
  ///
  /// In en, this message translates to:
  /// **'Press OK to enable'**
  String get managedExtSelectEnable;

  /// No description provided for @managedExtSelectDisable.
  ///
  /// In en, this message translates to:
  /// **'Press OK to disable'**
  String get managedExtSelectDisable;

  /// No description provided for @managedExtInconsistent.
  ///
  /// In en, this message translates to:
  /// **'Inconsistent source — actions disabled'**
  String get managedExtInconsistent;

  /// No description provided for @managedExtDetailTitle.
  ///
  /// In en, this message translates to:
  /// **'Extension details'**
  String get managedExtDetailTitle;

  /// No description provided for @managedExtDetailSelect.
  ///
  /// In en, this message translates to:
  /// **'Press OK for details and permissions'**
  String get managedExtDetailSelect;

  /// No description provided for @managedExtTrust.
  ///
  /// In en, this message translates to:
  /// **'Trust'**
  String get managedExtTrust;

  /// No description provided for @managedExtSourceId.
  ///
  /// In en, this message translates to:
  /// **'Source ID'**
  String get managedExtSourceId;

  /// No description provided for @managedExtSiteId.
  ///
  /// In en, this message translates to:
  /// **'Site ID'**
  String get managedExtSiteId;

  /// No description provided for @managedExtIndexHost.
  ///
  /// In en, this message translates to:
  /// **'Index host'**
  String get managedExtIndexHost;

  /// No description provided for @managedExtIndexUrl.
  ///
  /// In en, this message translates to:
  /// **'Index URL'**
  String get managedExtIndexUrl;

  /// No description provided for @managedExtAdultContent.
  ///
  /// In en, this message translates to:
  /// **'Adult content (18+)'**
  String get managedExtAdultContent;

  /// No description provided for @managedExtAutoUpdate.
  ///
  /// In en, this message translates to:
  /// **'Automatic updates'**
  String get managedExtAutoUpdate;

  /// No description provided for @managedExtManualOnly.
  ///
  /// In en, this message translates to:
  /// **'Manual install only'**
  String get managedExtManualOnly;

  /// No description provided for @managedExtRefreshHours.
  ///
  /// In en, this message translates to:
  /// **'Refresh interval (hours)'**
  String get managedExtRefreshHours;

  /// No description provided for @managedExtPermissions.
  ///
  /// In en, this message translates to:
  /// **'Permissions'**
  String get managedExtPermissions;

  /// No description provided for @managedExtPermissionsUnknown.
  ///
  /// In en, this message translates to:
  /// **'Permissions unknown — what this extension can access has not been declared. Installing is blocked until they are known.'**
  String get managedExtPermissionsUnknown;

  /// No description provided for @managedExtPermissionsNone.
  ///
  /// In en, this message translates to:
  /// **'No permissions declared.'**
  String get managedExtPermissionsNone;

  /// No description provided for @managedExtPermissionSensitive.
  ///
  /// In en, this message translates to:
  /// **'Sensitive'**
  String get managedExtPermissionSensitive;

  /// No description provided for @managedExtSensitiveWarning.
  ///
  /// In en, this message translates to:
  /// **'Warning: this extension requests sensitive permissions, marked below. They need your explicit approval.'**
  String get managedExtSensitiveWarning;

  /// No description provided for @managedExtCommunityWarning.
  ///
  /// In en, this message translates to:
  /// **'Community extension — unverified. Hutatsu has not reviewed it. Install it only if you trust its source.'**
  String get managedExtCommunityWarning;

  /// No description provided for @managedExtOfficialNote.
  ///
  /// In en, this message translates to:
  /// **'Official per-site extension — verified by Hutatsu and managed automatically. Nothing to enter.'**
  String get managedExtOfficialNote;

  /// No description provided for @managedExtActionInstall.
  ///
  /// In en, this message translates to:
  /// **'Install it yourself (unverified)'**
  String get managedExtActionInstall;

  /// No description provided for @managedExtActionUpdate.
  ///
  /// In en, this message translates to:
  /// **'Update it yourself'**
  String get managedExtActionUpdate;

  /// No description provided for @managedExtActionRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry install'**
  String get managedExtActionRetry;

  /// No description provided for @managedExtActionEnable.
  ///
  /// In en, this message translates to:
  /// **'Enable'**
  String get managedExtActionEnable;

  /// No description provided for @managedExtActionDisable.
  ///
  /// In en, this message translates to:
  /// **'Disable'**
  String get managedExtActionDisable;

  /// No description provided for @managedExtPermCatalogProvide.
  ///
  /// In en, this message translates to:
  /// **'Provide catalog'**
  String get managedExtPermCatalogProvide;

  /// No description provided for @managedExtPermSearchProvide.
  ///
  /// In en, this message translates to:
  /// **'Provide search'**
  String get managedExtPermSearchProvide;

  /// No description provided for @managedExtPermMediaResolve.
  ///
  /// In en, this message translates to:
  /// **'Resolve media links'**
  String get managedExtPermMediaResolve;

  /// No description provided for @managedExtPermPlaybackProvide.
  ///
  /// In en, this message translates to:
  /// **'Provide playback'**
  String get managedExtPermPlaybackProvide;

  /// No description provided for @managedExtPermSubtitleProvide.
  ///
  /// In en, this message translates to:
  /// **'Provide subtitles'**
  String get managedExtPermSubtitleProvide;

  /// No description provided for @managedExtPermChapterProvide.
  ///
  /// In en, this message translates to:
  /// **'Provide chapters'**
  String get managedExtPermChapterProvide;

  /// No description provided for @managedExtPermPageProvide.
  ///
  /// In en, this message translates to:
  /// **'Provide pages'**
  String get managedExtPermPageProvide;

  /// No description provided for @managedExtPermTtsProvide.
  ///
  /// In en, this message translates to:
  /// **'Text-to-speech (reads your current text)'**
  String get managedExtPermTtsProvide;

  /// No description provided for @managedExtPermDictionaryProvide.
  ///
  /// In en, this message translates to:
  /// **'Dictionary lookups (sees words you look up)'**
  String get managedExtPermDictionaryProvide;

  /// No description provided for @managedExtPermReadingModeProvide.
  ///
  /// In en, this message translates to:
  /// **'Reading modes (sees what you read)'**
  String get managedExtPermReadingModeProvide;

  /// No description provided for @managedExtPermMetadataProvide.
  ///
  /// In en, this message translates to:
  /// **'Provide metadata'**
  String get managedExtPermMetadataProvide;

  /// No description provided for @managedExtPermSyncRead.
  ///
  /// In en, this message translates to:
  /// **'Read your sync data'**
  String get managedExtPermSyncRead;

  /// No description provided for @managedExtPermSyncWrite.
  ///
  /// In en, this message translates to:
  /// **'Write your sync data'**
  String get managedExtPermSyncWrite;

  /// No description provided for @managedExtPermTrackerSyncProvide.
  ///
  /// In en, this message translates to:
  /// **'Sync with trackers (watch/read status)'**
  String get managedExtPermTrackerSyncProvide;

  /// No description provided for @managedExtPermBackupProvide.
  ///
  /// In en, this message translates to:
  /// **'Backup access (encrypted backup data)'**
  String get managedExtPermBackupProvide;

  /// No description provided for @managedExtPermNetworkFetch.
  ///
  /// In en, this message translates to:
  /// **'Network access'**
  String get managedExtPermNetworkFetch;

  /// No description provided for @managedExtPermOwnStorage.
  ///
  /// In en, this message translates to:
  /// **'Own storage'**
  String get managedExtPermOwnStorage;

  /// No description provided for @managedExtPermDownloadWrite.
  ///
  /// In en, this message translates to:
  /// **'Write downloads'**
  String get managedExtPermDownloadWrite;

  /// No description provided for @managedExtPermDownloadPolicyProvide.
  ///
  /// In en, this message translates to:
  /// **'Download policy (queue and budget, can only tighten)'**
  String get managedExtPermDownloadPolicyProvide;

  /// No description provided for @managedExtPermNotificationPolicyProvide.
  ///
  /// In en, this message translates to:
  /// **'Notification policy (triggers and quiet hours)'**
  String get managedExtPermNotificationPolicyProvide;

  /// No description provided for @managedExtPermNotificationShow.
  ///
  /// In en, this message translates to:
  /// **'Show notifications'**
  String get managedExtPermNotificationShow;

  /// No description provided for @managedExtPermCastProvide.
  ///
  /// In en, this message translates to:
  /// **'Cast to devices (sends media and title)'**
  String get managedExtPermCastProvide;

  /// No description provided for @managedExtPermLockPolicyProvide.
  ///
  /// In en, this message translates to:
  /// **'Profile lock policy (can only tighten)'**
  String get managedExtPermLockPolicyProvide;

  /// No description provided for @pluginInstallBannerTitle.
  ///
  /// In en, this message translates to:
  /// **'Managed extensions'**
  String get pluginInstallBannerTitle;

  /// No description provided for @pluginInstallBannerBody.
  ///
  /// In en, this message translates to:
  /// **'Only hash-verified declarative entries are interpreted by Hutatsu. Third-party code is never run. Extensions stay off until enabled per profile, and install is closed for Kids and incognito profiles.'**
  String get pluginInstallBannerBody;

  /// No description provided for @detailSubtitleMatrixTitle.
  ///
  /// In en, this message translates to:
  /// **'Subtitle languages'**
  String get detailSubtitleMatrixTitle;

  /// No description provided for @detailSubtitleMatrixKnown.
  ///
  /// In en, this message translates to:
  /// **'{known} of {total} episodes checked'**
  String detailSubtitleMatrixKnown(int known, int total);

  /// No description provided for @detailSubtitleMatrixNote.
  ///
  /// In en, this message translates to:
  /// **'Languages appear once an episode\'s source has been resolved or the episode downloaded. Unchecked episodes are unknown, not subtitle-free.'**
  String get detailSubtitleMatrixNote;

  /// No description provided for @detailSubtitleFavourite.
  ///
  /// In en, this message translates to:
  /// **'Favourite subtitle language'**
  String get detailSubtitleFavourite;

  /// No description provided for @detailSubtitleNoFavourite.
  ///
  /// In en, this message translates to:
  /// **'No favourite'**
  String get detailSubtitleNoFavourite;

  /// No description provided for @detailSubtitleOnlyFavourite.
  ///
  /// In en, this message translates to:
  /// **'Only episodes known to have {language}'**
  String detailSubtitleOnlyFavourite(String language);

  /// No description provided for @detailSubtitleOnlyFavouriteGeneric.
  ///
  /// In en, this message translates to:
  /// **'Only episodes with my favourite'**
  String get detailSubtitleOnlyFavouriteGeneric;

  /// No description provided for @detailSubtitleLanguageUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown language'**
  String get detailSubtitleLanguageUnknown;

  /// No description provided for @detailSubtitleNoneKnown.
  ///
  /// In en, this message translates to:
  /// **'No subtitle track on the checked source'**
  String get detailSubtitleNoneKnown;

  /// No description provided for @detailSubtitleNoFavouriteEpisodes.
  ///
  /// In en, this message translates to:
  /// **'No checked episode is known to have {language} subtitles yet'**
  String detailSubtitleNoFavouriteEpisodes(String language);

  /// No description provided for @managedExtIndexLive.
  ///
  /// In en, this message translates to:
  /// **'Catalog is up to date from the main index.'**
  String get managedExtIndexLive;

  /// No description provided for @managedExtIndexMirror.
  ///
  /// In en, this message translates to:
  /// **'Main index unreachable — showing the catalog from the backup mirror.'**
  String get managedExtIndexMirror;

  /// No description provided for @managedExtIndexCache.
  ///
  /// In en, this message translates to:
  /// **'Offline — showing the last verified catalog saved on this device.'**
  String get managedExtIndexCache;

  /// No description provided for @managedExtIndexBundled.
  ///
  /// In en, this message translates to:
  /// **'Offline — showing the catalog bundled with the app.'**
  String get managedExtIndexBundled;

  /// No description provided for @managedExtIndexAllFailed.
  ///
  /// In en, this message translates to:
  /// **'The extension catalog could not be loaded from any source.'**
  String get managedExtIndexAllFailed;

  /// No description provided for @managedExtIndexLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading the extension catalog…'**
  String get managedExtIndexLoading;

  /// No description provided for @managedExtIndexAgeHours.
  ///
  /// In en, this message translates to:
  /// **'Catalog data is {hours} hours old.'**
  String managedExtIndexAgeHours(int hours);

  /// No description provided for @managedExtIndexAgeDays.
  ///
  /// In en, this message translates to:
  /// **'Catalog data is {days} days old.'**
  String managedExtIndexAgeDays(int days);

  /// No description provided for @managedExtIndexStale.
  ///
  /// In en, this message translates to:
  /// **'This catalog may be out of date.'**
  String get managedExtIndexStale;

  /// No description provided for @managedExtRetryIndex.
  ///
  /// In en, this message translates to:
  /// **'Retry loading the catalog'**
  String get managedExtRetryIndex;

  /// No description provided for @managedExtRetryInMinutes.
  ///
  /// In en, this message translates to:
  /// **'Next retry in about {minutes} minutes.'**
  String managedExtRetryInMinutes(int minutes);

  /// No description provided for @managedExtRetryInHours.
  ///
  /// In en, this message translates to:
  /// **'Next retry in about {hours} hours.'**
  String managedExtRetryInHours(int hours);

  /// No description provided for @managedExtRetryAutomatic.
  ///
  /// In en, this message translates to:
  /// **'Hutatsu will retry automatically.'**
  String get managedExtRetryAutomatic;

  /// No description provided for @managedExtQuarantinedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} entries are quarantined and hidden until verified.'**
  String managedExtQuarantinedCount(int count);

  /// No description provided for @managedExtFailureNetwork.
  ///
  /// In en, this message translates to:
  /// **'The index could not be reached.'**
  String get managedExtFailureNetwork;

  /// No description provided for @managedExtFailureInvalid.
  ///
  /// In en, this message translates to:
  /// **'The index failed verification and was rejected.'**
  String get managedExtFailureInvalid;

  /// No description provided for @managedExtFailureRollback.
  ///
  /// In en, this message translates to:
  /// **'An older index was offered and rejected.'**
  String get managedExtFailureRollback;

  /// No description provided for @managedExtFailureStaleCache.
  ///
  /// In en, this message translates to:
  /// **'The saved catalog was too old or damaged to use.'**
  String get managedExtFailureStaleCache;

  /// No description provided for @managedExtFailureNoSource.
  ///
  /// In en, this message translates to:
  /// **'No catalog source is available.'**
  String get managedExtFailureNoSource;

  /// No description provided for @managedExtPhoneSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search extension sources'**
  String get managedExtPhoneSearchHint;

  /// No description provided for @managedExtConfirmInstallTitle.
  ///
  /// In en, this message translates to:
  /// **'Install unverified extension?'**
  String get managedExtConfirmInstallTitle;

  /// No description provided for @backupIncognitoClosed.
  ///
  /// In en, this message translates to:
  /// **'Turn off incognito to export or restore a backup.'**
  String get backupIncognitoClosed;

  /// No description provided for @backupProfileStillLoading.
  ///
  /// In en, this message translates to:
  /// **'Your profile is still loading. Try again in a moment.'**
  String get backupProfileStillLoading;

  /// No description provided for @backupWrongPasswordOrChanged.
  ///
  /// In en, this message translates to:
  /// **'Wrong password, or the backup file was changed. Nothing was restored.'**
  String get backupWrongPasswordOrChanged;

  /// No description provided for @backupFingerprintMismatchNothingRestored.
  ///
  /// In en, this message translates to:
  /// **'The fingerprint did not match. Nothing was restored.'**
  String get backupFingerprintMismatchNothingRestored;

  /// No description provided for @backupContainsCredentialFieldsRefused.
  ///
  /// In en, this message translates to:
  /// **'The backup contains credential fields and was refused.'**
  String get backupContainsCredentialFieldsRefused;

  /// No description provided for @backupEncryptedCouldNotBeUsed.
  ///
  /// In en, this message translates to:
  /// **'That encrypted backup could not be used. Nothing was changed.'**
  String get backupEncryptedCouldNotBeUsed;

  /// No description provided for @encryptedBackupSavedTitle.
  ///
  /// In en, this message translates to:
  /// **'Encrypted backup saved'**
  String get encryptedBackupSavedTitle;

  /// No description provided for @encryptedBackupKeepFingerprint.
  ///
  /// In en, this message translates to:
  /// **'Keep this SHA-256 fingerprint with the file. Restoring will ask you to type it exactly.'**
  String get encryptedBackupKeepFingerprint;

  /// No description provided for @backupCredentialFieldsExcluded.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {{count} credential field was excluded from the backup.} other {{count} credential fields were excluded from the backup.}}'**
  String backupCredentialFieldsExcluded(int count);

  /// No description provided for @backupCouldNotSaveUnchanged.
  ///
  /// In en, this message translates to:
  /// **'Could not save the backup. Your current data is unchanged.'**
  String get backupCouldNotSaveUnchanged;

  /// No description provided for @saveLegacyPlaintextTitle.
  ///
  /// In en, this message translates to:
  /// **'Save legacy plaintext backup?'**
  String get saveLegacyPlaintextTitle;

  /// No description provided for @saveLegacyPlaintextWarning.
  ///
  /// In en, this message translates to:
  /// **'This file is NOT encrypted: anyone who gets it can read your sources, list and settings. Use the encrypted backup unless you need the old format.'**
  String get saveLegacyPlaintextWarning;

  /// No description provided for @savePlaintextLabel.
  ///
  /// In en, this message translates to:
  /// **'Save plaintext'**
  String get savePlaintextLabel;

  /// No description provided for @restoreLegacyPlaintextTitle.
  ///
  /// In en, this message translates to:
  /// **'Restore legacy plaintext backup?'**
  String get restoreLegacyPlaintextTitle;

  /// No description provided for @restoreLegacyPlaintextWarning.
  ///
  /// In en, this message translates to:
  /// **'This is an old unencrypted backup file. Only restore it if you created it yourself and trust where it came from.'**
  String get restoreLegacyPlaintextWarning;

  /// No description provided for @restoreLabel.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get restoreLabel;

  /// No description provided for @createBackupSection.
  ///
  /// In en, this message translates to:
  /// **'Create a backup'**
  String get createBackupSection;

  /// No description provided for @saveEncryptedBackupFile.
  ///
  /// In en, this message translates to:
  /// **'Save encrypted backup file'**
  String get saveEncryptedBackupFile;

  /// No description provided for @saveEncryptedBackupSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Password-protected file with a SHA-256 fingerprint to verify on restore'**
  String get saveEncryptedBackupSubtitle;

  /// No description provided for @saveLegacyPlaintextFile.
  ///
  /// In en, this message translates to:
  /// **'Save legacy plaintext file'**
  String get saveLegacyPlaintextFile;

  /// No description provided for @saveLegacyPlaintextSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Old unencrypted format — anyone with the file can read it'**
  String get saveLegacyPlaintextSubtitle;

  /// No description provided for @restoreBackupSection.
  ///
  /// In en, this message translates to:
  /// **'Restore a backup'**
  String get restoreBackupSection;

  /// No description provided for @passwordsDoNotMatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match.'**
  String get passwordsDoNotMatch;

  /// No description provided for @encryptedBackupPasswordTitle.
  ///
  /// In en, this message translates to:
  /// **'Encrypted backup password'**
  String get encryptedBackupPasswordTitle;

  /// No description provided for @unlockEncryptedBackupTitle.
  ///
  /// In en, this message translates to:
  /// **'Unlock encrypted backup'**
  String get unlockEncryptedBackupTitle;

  /// No description provided for @encryptedBackupPasswordBody.
  ///
  /// In en, this message translates to:
  /// **'This password encrypts the whole backup file. Hutatsu does not store it and cannot recover it — without it the backup cannot be restored.'**
  String get encryptedBackupPasswordBody;

  /// No description provided for @unlockEncryptedBackupBody.
  ///
  /// In en, this message translates to:
  /// **'Enter the password used when this encrypted backup was saved. Nothing is restored yet.'**
  String get unlockEncryptedBackupBody;

  /// No description provided for @confirmPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Confirm password'**
  String get confirmPasswordLabel;

  /// No description provided for @backupPinMismatchError.
  ///
  /// In en, this message translates to:
  /// **'That does not match the backup fingerprint. Nothing was restored.'**
  String get backupPinMismatchError;

  /// No description provided for @backupPinFieldLabel.
  ///
  /// In en, this message translates to:
  /// **'Type the SHA-256 fingerprint to apply'**
  String get backupPinFieldLabel;

  /// No description provided for @confirmEncryptedBackupTitle.
  ///
  /// In en, this message translates to:
  /// **'Confirm encrypted backup'**
  String get confirmEncryptedBackupTitle;

  /// No description provided for @confirmEncryptedBackupBody.
  ///
  /// In en, this message translates to:
  /// **'The backup was decrypted but NOT applied. Check this SHA-256 fingerprint against the one shown when the backup was created, then type it exactly to restore.'**
  String get confirmEncryptedBackupBody;

  /// No description provided for @protectAddonBackupTitle.
  ///
  /// In en, this message translates to:
  /// **'Protect addon backup'**
  String get protectAddonBackupTitle;

  /// No description provided for @unlockAddonBackupTitle.
  ///
  /// In en, this message translates to:
  /// **'Unlock addon backup'**
  String get unlockAddonBackupTitle;

  /// No description provided for @protectAddonBackupBody.
  ///
  /// In en, this message translates to:
  /// **'Addon URLs may contain private account tokens. Keep this password to restore them on another device.'**
  String get protectAddonBackupBody;

  /// No description provided for @unlockAddonBackupBody.
  ///
  /// In en, this message translates to:
  /// **'Enter the password used when this backup was saved.'**
  String get unlockAddonBackupBody;

  /// No description provided for @backupFormatNotHutatsu.
  ///
  /// In en, this message translates to:
  /// **'This isn\'t a Hutatsu backup.'**
  String get backupFormatNotHutatsu;

  /// No description provided for @backupFormatNewerVersion.
  ///
  /// In en, this message translates to:
  /// **'Made by a newer version of Hutatsu.'**
  String get backupFormatNewerVersion;

  /// No description provided for @backupFormatAddonUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This build cannot restore the addon backup.'**
  String get backupFormatAddonUnsupported;

  /// No description provided for @continueWithProvider.
  ///
  /// In en, this message translates to:
  /// **'Continue with {provider}'**
  String continueWithProvider(String provider);

  /// No description provided for @orDivider.
  ///
  /// In en, this message translates to:
  /// **'or'**
  String get orDivider;

  /// No description provided for @providerSignInUnavailable.
  ///
  /// In en, this message translates to:
  /// **'That sign-in option is not available. Use email instead.'**
  String get providerSignInUnavailable;

  /// No description provided for @providerSignInFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not start that sign-in. Try again or use email.'**
  String get providerSignInFailed;

  /// No description provided for @completeVerification.
  ///
  /// In en, this message translates to:
  /// **'Please complete the verification below'**
  String get completeVerification;

  /// No description provided for @tooManyAuthAttempts.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Please try again later.'**
  String get tooManyAuthAttempts;

  /// No description provided for @signOutOtherDevices.
  ///
  /// In en, this message translates to:
  /// **'Sign out other devices'**
  String get signOutOtherDevices;

  /// No description provided for @signOutOtherDevicesConfirm.
  ///
  /// In en, this message translates to:
  /// **'This signs your account out on every other device, including TVs. This device stays signed in. Other devices may keep access until their current session token expires.'**
  String get signOutOtherDevicesConfirm;

  /// No description provided for @signOutEverywhere.
  ///
  /// In en, this message translates to:
  /// **'Sign out everywhere'**
  String get signOutEverywhere;

  /// No description provided for @signOutEverywhereConfirm.
  ///
  /// In en, this message translates to:
  /// **'This signs your account out on every device, including this one. Other devices may keep access until their current session token expires.'**
  String get signOutEverywhereConfirm;

  /// No description provided for @otherDevicesSignedOut.
  ///
  /// In en, this message translates to:
  /// **'Other devices have been signed out'**
  String get otherDevicesSignedOut;

  /// No description provided for @sessionRevokeFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not sign out other devices. Check your connection and try again.'**
  String get sessionRevokeFailed;

  /// No description provided for @downloadsHutatsu.
  ///
  /// In en, this message translates to:
  /// **'Downloads › Hutatsu'**
  String get downloadsHutatsu;

  /// No description provided for @openHutatsuOnYourNphoneAndScan.
  ///
  /// In en, this message translates to:
  /// **'Open Hutatsu on your\\nphone and scan'**
  String get openHutatsuOnYourNphoneAndScan;

  /// No description provided for @onTheHutatsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR.
  ///
  /// In en, this message translates to:
  /// **'On the Hutatsu app on your phone, open\\n\"Pair a TV\" and enter this code — or scan the QR.'**
  String get onTheHutatsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR;

  /// No description provided for @openHutatsuOnYourTVAndSignInWithYourPhoneToSeeIt.
  ///
  /// In en, this message translates to:
  /// **'Open Hutatsu on your TV and sign in with your phone to see it.'**
  String get openHutatsuOnYourTVAndSignInWithYourPhoneToSeeIt;

  /// No description provided for @reopenHutatsuToSeeRestoredLibrarySources.
  ///
  /// In en, this message translates to:
  /// **'Reopen Hutatsu to see restored library & sources.'**
  String get reopenHutatsuToSeeRestoredLibrarySources;

  /// No description provided for @hutatsuProviders.
  ///
  /// In en, this message translates to:
  /// **'Hutatsu providers'**
  String get hutatsuProviders;

  /// No description provided for @addHutatsuRepo.
  ///
  /// In en, this message translates to:
  /// **'Add Hutatsu repo'**
  String get addHutatsuRepo;

  /// No description provided for @savedToDownloadsHutatsu.
  ///
  /// In en, this message translates to:
  /// **'Saved to Downloads › Hutatsu'**
  String get savedToDownloadsHutatsu;

  /// No description provided for @hutatsu.
  ///
  /// In en, this message translates to:
  /// **'Hutatsu'**
  String get hutatsu;

  /// No description provided for @danmakuShortLabel.
  ///
  /// In en, this message translates to:
  /// **'Danmaku'**
  String get danmakuShortLabel;

  /// No description provided for @mfaTitle.
  ///
  /// In en, this message translates to:
  /// **'Two-factor authentication'**
  String get mfaTitle;

  /// No description provided for @mfaSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Protect sign-in with an authenticator code'**
  String get mfaSubtitle;

  /// No description provided for @mfaStatusOn.
  ///
  /// In en, this message translates to:
  /// **'On — a code is required at sign-in'**
  String get mfaStatusOn;

  /// No description provided for @mfaStatusOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get mfaStatusOff;

  /// No description provided for @mfaStatusUnknown.
  ///
  /// In en, this message translates to:
  /// **'Status unavailable'**
  String get mfaStatusUnknown;

  /// No description provided for @mfaEnable.
  ///
  /// In en, this message translates to:
  /// **'Turn on'**
  String get mfaEnable;

  /// No description provided for @mfaDisable.
  ///
  /// In en, this message translates to:
  /// **'Turn off'**
  String get mfaDisable;

  /// No description provided for @mfaEnabledMessage.
  ///
  /// In en, this message translates to:
  /// **'Two-factor authentication is on. Other devices have been signed out.'**
  String get mfaEnabledMessage;

  /// No description provided for @mfaDisabledMessage.
  ///
  /// In en, this message translates to:
  /// **'Two-factor authentication is off.'**
  String get mfaDisabledMessage;

  /// No description provided for @mfaScanQr.
  ///
  /// In en, this message translates to:
  /// **'Scan this QR code with your authenticator app, then enter the 6-digit code it shows. The secret is shown only once.'**
  String get mfaScanQr;

  /// No description provided for @mfaManualSecret.
  ///
  /// In en, this message translates to:
  /// **'Or enter this secret manually:'**
  String get mfaManualSecret;

  /// No description provided for @mfaCodeHint.
  ///
  /// In en, this message translates to:
  /// **'6-digit code'**
  String get mfaCodeHint;

  /// No description provided for @mfaVerify.
  ///
  /// In en, this message translates to:
  /// **'Verify'**
  String get mfaVerify;

  /// No description provided for @mfaChallengeTitle.
  ///
  /// In en, this message translates to:
  /// **'Enter your code'**
  String get mfaChallengeTitle;

  /// No description provided for @mfaChallengeBody.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit code from your authenticator app to finish signing in.'**
  String get mfaChallengeBody;

  /// No description provided for @mfaChallengeUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This account uses a sign-in verification method Hutatsu cannot complete here. Cancel to sign out on this device.'**
  String get mfaChallengeUnsupported;

  /// No description provided for @mfaInvalidCode.
  ///
  /// In en, this message translates to:
  /// **'That code was not accepted. Check your authenticator app and try again.'**
  String get mfaInvalidCode;

  /// No description provided for @mfaMalformedCode.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit code.'**
  String get mfaMalformedCode;

  /// No description provided for @mfaCooldown.
  ///
  /// In en, this message translates to:
  /// **'Too many code attempts. Please try again later.'**
  String get mfaCooldown;

  /// No description provided for @mfaNotEnabledOnServer.
  ///
  /// In en, this message translates to:
  /// **'Two-factor authentication is not enabled for Hutatsu yet. It must be turned on in the Supabase dashboard first.'**
  String get mfaNotEnabledOnServer;

  /// No description provided for @mfaGateBlocked.
  ///
  /// In en, this message translates to:
  /// **'Two-factor settings are unavailable for this profile.'**
  String get mfaGateBlocked;

  /// No description provided for @mfaUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Could not complete that. Check your connection and try again.'**
  String get mfaUnavailable;

  /// No description provided for @mfaAlreadyEnabled.
  ///
  /// In en, this message translates to:
  /// **'Two-factor authentication is already on.'**
  String get mfaAlreadyEnabled;

  /// No description provided for @mfaNotEnabledOnAccount.
  ///
  /// In en, this message translates to:
  /// **'Two-factor authentication is not on for this account.'**
  String get mfaNotEnabledOnAccount;

  /// No description provided for @mfaDisableBody.
  ///
  /// In en, this message translates to:
  /// **'Enter your password and a current authenticator code. Accounts that only sign in with a provider have no password and cannot turn this off here.'**
  String get mfaDisableBody;

  /// No description provided for @mfaWrongPassword.
  ///
  /// In en, this message translates to:
  /// **'That password was not accepted.'**
  String get mfaWrongPassword;

  /// No description provided for @mfaEnableWarning.
  ///
  /// In en, this message translates to:
  /// **'After you verify, other devices are signed out and a code will be required at every sign-in.'**
  String get mfaEnableWarning;

  /// No description provided for @mfaCancelEnrollment.
  ///
  /// In en, this message translates to:
  /// **'Cancel setup'**
  String get mfaCancelEnrollment;

  /// No description provided for @statsShareBlocked.
  ///
  /// In en, this message translates to:
  /// **'Sharing is unavailable right now to protect this profile\'s privacy.'**
  String get statsShareBlocked;

  /// No description provided for @aspectRatio.
  ///
  /// In en, this message translates to:
  /// **'Aspect ratio'**
  String get aspectRatio;

  /// No description provided for @portrait.
  ///
  /// In en, this message translates to:
  /// **'Portrait'**
  String get portrait;

  /// No description provided for @controlSlotTop.
  ///
  /// In en, this message translates to:
  /// **'Top bar'**
  String get controlSlotTop;

  /// No description provided for @controlSlotLeft.
  ///
  /// In en, this message translates to:
  /// **'Left side'**
  String get controlSlotLeft;

  /// No description provided for @controlSlotRight.
  ///
  /// In en, this message translates to:
  /// **'Right side'**
  String get controlSlotRight;

  /// No description provided for @controlSlotHidden.
  ///
  /// In en, this message translates to:
  /// **'Hidden'**
  String get controlSlotHidden;

  /// No description provided for @settingsProfiles.
  ///
  /// In en, this message translates to:
  /// **'Profiles'**
  String get settingsProfiles;

  /// No description provided for @settingsWatchingAs.
  ///
  /// In en, this message translates to:
  /// **'Watching as {name}'**
  String settingsWatchingAs(String name);

  /// No description provided for @settingsSignInToSync.
  ///
  /// In en, this message translates to:
  /// **'Sign in to sync'**
  String get settingsSignInToSync;

  /// No description provided for @settingsTvRemoteControlSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Control this TV with your phone'**
  String get settingsTvRemoteControlSubtitle;

  /// No description provided for @settingsTvRemoteConnectSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Connect to your TV'**
  String get settingsTvRemoteConnectSubtitle;

  /// No description provided for @settingsLinkService.
  ///
  /// In en, this message translates to:
  /// **'Link a service'**
  String get settingsLinkService;

  /// No description provided for @settingsTrackersConnected.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {1 tracker connected} other {{count} trackers connected}}'**
  String settingsTrackersConnected(int count);

  /// No description provided for @settingsSourcePriority.
  ///
  /// In en, this message translates to:
  /// **'Source Priority'**
  String get settingsSourcePriority;

  /// No description provided for @settingsSourcePrioritySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Order Auto Resolve tries sources in'**
  String get settingsSourcePrioritySubtitle;

  /// No description provided for @settingsThemeColour.
  ///
  /// In en, this message translates to:
  /// **'Theme & colour'**
  String get settingsThemeColour;

  /// No description provided for @settingsThemeColourSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Accent colour, dark mode and font'**
  String get settingsThemeColourSubtitle;

  /// No description provided for @settingsAppFace.
  ///
  /// In en, this message translates to:
  /// **'Icon, splash & banner'**
  String get settingsAppFace;

  /// No description provided for @settingsAppFaceSubtitle.
  ///
  /// In en, this message translates to:
  /// **'How the app looks before you open it'**
  String get settingsAppFaceSubtitle;

  /// No description provided for @settingsPosterCards.
  ///
  /// In en, this message translates to:
  /// **'Poster cards'**
  String get settingsPosterCards;

  /// No description provided for @settingsPosterCardsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Shape and labels for title cards'**
  String get settingsPosterCardsSubtitle;

  /// No description provided for @settingsHomeRowsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Which rows show on Home, and their order'**
  String get settingsHomeRowsSubtitle;

  /// No description provided for @settingsSearchStyle.
  ///
  /// In en, this message translates to:
  /// **'Search style'**
  String get settingsSearchStyle;

  /// No description provided for @settingsSearchStyleSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Choose Classic or New for search'**
  String get settingsSearchStyleSubtitle;

  /// No description provided for @settingsSearchStyleNew.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get settingsSearchStyleNew;

  /// No description provided for @settingsSearchLayoutSubtitle.
  ///
  /// In en, this message translates to:
  /// **'How results from different sources line up'**
  String get settingsSearchLayoutSubtitle;

  /// No description provided for @settingsBatchDownloadStyleSubtitle.
  ///
  /// In en, this message translates to:
  /// **'How the sheet looks when you grab a batch of episodes'**
  String get settingsBatchDownloadStyleSubtitle;

  /// No description provided for @settingsHomeBanner.
  ///
  /// In en, this message translates to:
  /// **'Home banner'**
  String get settingsHomeBanner;

  /// No description provided for @settingsHomeBannerBlurb.
  ///
  /// In en, this message translates to:
  /// **'How the featured title shows on Home.'**
  String get settingsHomeBannerBlurb;

  /// No description provided for @settingsHutatsuLogs.
  ///
  /// In en, this message translates to:
  /// **'Hutatsu logs'**
  String get settingsHutatsuLogs;

  /// No description provided for @meteredPolicyTitle.
  ///
  /// In en, this message translates to:
  /// **'Metered downloads'**
  String get meteredPolicyTitle;

  /// No description provided for @meteredPolicySubtitle.
  ///
  /// In en, this message translates to:
  /// **'What manual downloads do on mobile data. Roaming always asks first; automatic downloads never use roaming.'**
  String get meteredPolicySubtitle;

  /// No description provided for @meteredPolicyWarn.
  ///
  /// In en, this message translates to:
  /// **'Ask first'**
  String get meteredPolicyWarn;

  /// No description provided for @meteredPolicyWifiOnly.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi only'**
  String get meteredPolicyWifiOnly;

  /// No description provided for @meteredPolicyAllow.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get meteredPolicyAllow;

  /// No description provided for @meteredWarnTitle.
  ///
  /// In en, this message translates to:
  /// **'Download on this connection?'**
  String get meteredWarnTitle;

  /// No description provided for @meteredWarnBody.
  ///
  /// In en, this message translates to:
  /// **'This connection is metered or could not be proven unmetered, so the download may use your data allowance.'**
  String get meteredWarnBody;

  /// No description provided for @roamingWarnBody.
  ///
  /// In en, this message translates to:
  /// **'You appear to be roaming. Downloads while roaming can be expensive.'**
  String get roamingWarnBody;

  /// No description provided for @offlineWarnBody.
  ///
  /// In en, this message translates to:
  /// **'You appear to be offline. The download will wait in the queue until a connection returns.'**
  String get offlineWarnBody;

  /// No description provided for @meteredDownloadAnyway.
  ///
  /// In en, this message translates to:
  /// **'Download anyway'**
  String get meteredDownloadAnyway;

  /// No description provided for @meteredWaitWifi.
  ///
  /// In en, this message translates to:
  /// **'Wait for Wi-Fi'**
  String get meteredWaitWifi;

  /// No description provided for @offlineReadySummary.
  ///
  /// In en, this message translates to:
  /// **'{ready} ready offline · {attention} need attention'**
  String offlineReadySummary(int ready, int attention);

  /// No description provided for @echoLyricsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No lyrics yet. Import an .lrc file for this track.'**
  String get echoLyricsEmpty;

  /// No description provided for @echoLyricsImport.
  ///
  /// In en, this message translates to:
  /// **'Import .lrc'**
  String get echoLyricsImport;

  /// No description provided for @echoLyricsInvalid.
  ///
  /// In en, this message translates to:
  /// **'That file could not be read as lyrics.'**
  String get echoLyricsInvalid;

  /// No description provided for @echoLyricsPlain.
  ///
  /// In en, this message translates to:
  /// **'Plain lyrics (no timing)'**
  String get echoLyricsPlain;

  /// No description provided for @echoLyricsBlocked.
  ///
  /// In en, this message translates to:
  /// **'Lyrics are not available for this track.'**
  String get echoLyricsBlocked;

  /// No description provided for @echoLyricsNotSaved.
  ///
  /// In en, this message translates to:
  /// **'Not saved in this mode: imported lyrics stay in memory only.'**
  String get echoLyricsNotSaved;

  /// No description provided for @betaSeriesNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'BetaSeries is not configured in this build yet'**
  String get betaSeriesNotConfigured;

  /// No description provided for @spoilerShield.
  ///
  /// In en, this message translates to:
  /// **'Spoiler shield'**
  String get spoilerShield;

  /// No description provided for @spoilerShieldSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Blur synopses and episode stills you have not watched yet; tap to reveal'**
  String get spoilerShieldSubtitle;

  /// No description provided for @spoilerHiddenTapToReveal.
  ///
  /// In en, this message translates to:
  /// **'Spoiler hidden — tap to reveal'**
  String get spoilerHiddenTapToReveal;

  /// No description provided for @echoPersonalRadio.
  ///
  /// In en, this message translates to:
  /// **'Personal radio'**
  String get echoPersonalRadio;

  /// No description provided for @portableExportFile.
  ///
  /// In en, this message translates to:
  /// **'Export open format (JSON + CSV)'**
  String get portableExportFile;

  /// No description provided for @portableExportSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Your data as plain tables any app can read'**
  String get portableExportSubtitle;

  /// No description provided for @portableExportTitle.
  ///
  /// In en, this message translates to:
  /// **'Export open format?'**
  String get portableExportTitle;

  /// No description provided for @portableExportWarning.
  ///
  /// In en, this message translates to:
  /// **'These files are NOT encrypted: anyone who gets them can read your list, history and settings. Passwords and tokens are left out.'**
  String get portableExportWarning;

  /// No description provided for @portableExportSaved.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one {{count} export file saved to Downloads/Hutatsu.} other {{count} export files saved to Downloads/Hutatsu.}}'**
  String portableExportSaved(int count);

  /// No description provided for @humanErrorOffline.
  ///
  /// In en, this message translates to:
  /// **'No connection. Check your internet, then try again.'**
  String get humanErrorOffline;

  /// No description provided for @humanErrorTimeout.
  ///
  /// In en, this message translates to:
  /// **'That took too long. Check your connection, then try again.'**
  String get humanErrorTimeout;

  /// No description provided for @humanErrorRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Too many requests right now. Wait a moment, then try again.'**
  String get humanErrorRateLimited;

  /// No description provided for @humanErrorBlocked.
  ///
  /// In en, this message translates to:
  /// **'This source is blocking the request. Open it in the browser or try another source.'**
  String get humanErrorBlocked;

  /// No description provided for @humanErrorNotFound.
  ///
  /// In en, this message translates to:
  /// **'That was not found. Check the link, or try another source.'**
  String get humanErrorNotFound;

  /// No description provided for @humanErrorServer.
  ///
  /// In en, this message translates to:
  /// **'The source server had a problem. Wait a moment, then try again.'**
  String get humanErrorServer;

  /// No description provided for @humanErrorInvalid.
  ///
  /// In en, this message translates to:
  /// **'That data could not be read. Check the link, or try another source.'**
  String get humanErrorInvalid;

  /// No description provided for @humanErrorStorage.
  ///
  /// In en, this message translates to:
  /// **'Hutatsu could not save to this device. Free up space, then try again.'**
  String get humanErrorStorage;

  /// No description provided for @humanErrorUnknown.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again, or try another source.'**
  String get humanErrorUnknown;

  /// No description provided for @brightnessSwipe.
  ///
  /// In en, this message translates to:
  /// **'Brightness swipe'**
  String get brightnessSwipe;

  /// No description provided for @volumeSwipe.
  ///
  /// In en, this message translates to:
  /// **'Volume swipe'**
  String get volumeSwipe;

  /// No description provided for @swapBrightnessVolumeSides.
  ///
  /// In en, this message translates to:
  /// **'Swap brightness and volume sides'**
  String get swapBrightnessVolumeSides;

  /// No description provided for @gestureSensitivity.
  ///
  /// In en, this message translates to:
  /// **'Gesture sensitivity'**
  String get gestureSensitivity;

  /// No description provided for @gestureSensitivityLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get gestureSensitivityLow;

  /// No description provided for @gestureSensitivityNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get gestureSensitivityNormal;

  /// No description provided for @gestureSensitivityHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get gestureSensitivityHigh;

  /// No description provided for @modePresetTitle.
  ///
  /// In en, this message translates to:
  /// **'Mode preset'**
  String get modePresetTitle;

  /// No description provided for @detailOfflineTitle.
  ///
  /// In en, this message translates to:
  /// **'Offline — showing saved details'**
  String get detailOfflineTitle;

  /// No description provided for @detailOfflineBody.
  ///
  /// In en, this message translates to:
  /// **'Saved {saved}. Episodes, chapters and progress may be out of date until you reconnect.'**
  String detailOfflineBody(String saved);

  /// No description provided for @detailOfflineJustNow.
  ///
  /// In en, this message translates to:
  /// **'just now'**
  String get detailOfflineJustNow;

  /// No description provided for @detailOfflineMinutesAgo.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min ago'**
  String detailOfflineMinutesAgo(int minutes);

  /// No description provided for @detailOfflineHoursAgo.
  ///
  /// In en, this message translates to:
  /// **'{hours} h ago'**
  String detailOfflineHoursAgo(int hours);

  /// No description provided for @detailOfflineDaysAgo.
  ///
  /// In en, this message translates to:
  /// **'{days} d ago'**
  String detailOfflineDaysAgo(int days);

  /// No description provided for @bulkSelect.
  ///
  /// In en, this message translates to:
  /// **'Select multiple'**
  String get bulkSelect;

  /// No description provided for @newSmartList.
  ///
  /// In en, this message translates to:
  /// **'New smart list'**
  String get newSmartList;

  /// No description provided for @smartListName.
  ///
  /// In en, this message translates to:
  /// **'Smart list name'**
  String get smartListName;

  /// No description provided for @addToCategory.
  ///
  /// In en, this message translates to:
  /// **'Add to category'**
  String get addToCategory;

  /// No description provided for @bulkRemoveConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove {count} titles from your list?'**
  String bulkRemoveConfirm(int count);

  /// No description provided for @deleteSmartListConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this smart list? Your titles stay on your list.'**
  String get deleteSmartListConfirm;

  /// No description provided for @music.
  ///
  /// In en, this message translates to:
  /// **'Music'**
  String get music;

  /// No description provided for @musicContinueListening.
  ///
  /// In en, this message translates to:
  /// **'Continue listening'**
  String get musicContinueListening;

  /// No description provided for @musicFavorites.
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get musicFavorites;

  /// No description provided for @musicPlaylists.
  ///
  /// In en, this message translates to:
  /// **'Your playlists'**
  String get musicPlaylists;

  /// No description provided for @musicCreatePlaylist.
  ///
  /// In en, this message translates to:
  /// **'Create playlist'**
  String get musicCreatePlaylist;

  /// No description provided for @musicPlaylistName.
  ///
  /// In en, this message translates to:
  /// **'Playlist name'**
  String get musicPlaylistName;

  /// No description provided for @musicAddToPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Add to playlist'**
  String get musicAddToPlaylist;

  /// No description provided for @musicNoSource.
  ///
  /// In en, this message translates to:
  /// **'No music source is on yet. Add an Echo index and turn on a music extension to fill this dashboard.'**
  String get musicNoSource;

  /// No description provided for @musicManageSources.
  ///
  /// In en, this message translates to:
  /// **'Manage sources'**
  String get musicManageSources;

  /// No description provided for @musicSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Song, album, artist or playlist'**
  String get musicSearchHint;

  /// No description provided for @musicAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get musicAll;

  /// No description provided for @musicSongs.
  ///
  /// In en, this message translates to:
  /// **'Songs'**
  String get musicSongs;

  /// No description provided for @musicEmptyFavorites.
  ///
  /// In en, this message translates to:
  /// **'No favorites yet. Tap the heart on a song to keep it here.'**
  String get musicEmptyFavorites;

  /// No description provided for @musicEmptyHistory.
  ///
  /// In en, this message translates to:
  /// **'Nothing played yet. Songs you play will show up here.'**
  String get musicEmptyHistory;

  /// No description provided for @musicEmptyPlaylists.
  ///
  /// In en, this message translates to:
  /// **'No playlists yet. Create one and add songs from search.'**
  String get musicEmptyPlaylists;

  /// No description provided for @musicDownloadsNote.
  ///
  /// In en, this message translates to:
  /// **'No downloads yet. Download a LibriVox audiobook from its menu and its chapters will live here for offline listening.'**
  String get musicDownloadsNote;

  /// No description provided for @musicDownloadUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Download (not active yet)'**
  String get musicDownloadUnavailable;

  /// No description provided for @musicClearHistory.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get musicClearHistory;

  /// No description provided for @parentalControlsTitle.
  ///
  /// In en, this message translates to:
  /// **'Parental controls'**
  String get parentalControlsTitle;

  /// No description provided for @parentalControlsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Local limits per profile, off until a parent turns them on'**
  String get parentalControlsSubtitle;

  /// No description provided for @parentalControlsBlurb.
  ///
  /// In en, this message translates to:
  /// **'Stored only on this device and off until a parent turns them on for a profile. Downloads and extension installs are enforced now; watch-time enforcement in the player and reader is not wired yet.'**
  String get parentalControlsBlurb;

  /// No description provided for @parentalAdminBlocked.
  ///
  /// In en, this message translates to:
  /// **'Only a loaded adult profile can change parental controls. Kids profiles, incognito, the guest bucket, and a profile that has not loaded yet are blocked.'**
  String get parentalAdminBlocked;

  /// No description provided for @parentalKidsProfile.
  ///
  /// In en, this message translates to:
  /// **'Kids profile'**
  String get parentalKidsProfile;

  /// No description provided for @parentalNoPinWarning.
  ///
  /// In en, this message translates to:
  /// **'No parent PIN is set for this profile yet. Anyone on an adult profile could change these settings.'**
  String get parentalNoPinWarning;

  /// No description provided for @parentalDailyLimit.
  ///
  /// In en, this message translates to:
  /// **'Daily limit'**
  String get parentalDailyLimit;

  /// No description provided for @parentalDailyLimitHint.
  ///
  /// In en, this message translates to:
  /// **'Minutes per day. Zero is a real cap: nothing today. Removing the limit means no cap.'**
  String get parentalDailyLimitHint;

  /// No description provided for @parentalMinutesPerDay.
  ///
  /// In en, this message translates to:
  /// **'minutes per day'**
  String get parentalMinutesPerDay;

  /// No description provided for @parentalNoLimit.
  ///
  /// In en, this message translates to:
  /// **'No limit'**
  String get parentalNoLimit;

  /// No description provided for @parentalRemoveLimit.
  ///
  /// In en, this message translates to:
  /// **'Remove limit'**
  String get parentalRemoveLimit;

  /// No description provided for @parentalWindow.
  ///
  /// In en, this message translates to:
  /// **'Allowed hours'**
  String get parentalWindow;

  /// No description provided for @parentalWindowHint.
  ///
  /// In en, this message translates to:
  /// **'Start and end as HH:MM. A window may wrap past midnight. Start and end cannot be the same.'**
  String get parentalWindowHint;

  /// No description provided for @parentalWindowStart.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get parentalWindowStart;

  /// No description provided for @parentalWindowEnd.
  ///
  /// In en, this message translates to:
  /// **'End'**
  String get parentalWindowEnd;

  /// No description provided for @parentalWindowAnyTime.
  ///
  /// In en, this message translates to:
  /// **'Any time'**
  String get parentalWindowAnyTime;

  /// No description provided for @parentalRemoveWindow.
  ///
  /// In en, this message translates to:
  /// **'Remove window'**
  String get parentalRemoveWindow;

  /// No description provided for @parentalWhitelist.
  ///
  /// In en, this message translates to:
  /// **'Whitelist only'**
  String get parentalWhitelist;

  /// No description provided for @parentalWhitelistSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Only whitelisted titles may be watched or downloaded. An empty whitelist blocks everything.'**
  String get parentalWhitelistSubtitle;

  /// No description provided for @parentalWhitelistTitles.
  ///
  /// In en, this message translates to:
  /// **'Titles'**
  String get parentalWhitelistTitles;

  /// No description provided for @parentalWhitelistSources.
  ///
  /// In en, this message translates to:
  /// **'Sources'**
  String get parentalWhitelistSources;

  /// No description provided for @parentalAgeGate.
  ///
  /// In en, this message translates to:
  /// **'Age gate'**
  String get parentalAgeGate;

  /// No description provided for @parentalNoAgeGate.
  ///
  /// In en, this message translates to:
  /// **'No age gate'**
  String get parentalNoAgeGate;

  /// No description provided for @parentalAgeAll.
  ///
  /// In en, this message translates to:
  /// **'All ages only'**
  String get parentalAgeAll;

  /// No description provided for @parentalAgeUpTo.
  ///
  /// In en, this message translates to:
  /// **'Up to age'**
  String get parentalAgeUpTo;

  /// No description provided for @parentalBlockDownloads.
  ///
  /// In en, this message translates to:
  /// **'Block downloads'**
  String get parentalBlockDownloads;

  /// No description provided for @parentalBlockExtensions.
  ///
  /// In en, this message translates to:
  /// **'Block extension installs'**
  String get parentalBlockExtensions;

  /// No description provided for @parentalReport.
  ///
  /// In en, this message translates to:
  /// **'Local activity report'**
  String get parentalReport;

  /// No description provided for @parentalReportSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Counts only, stored on this device. No titles, nothing sent anywhere.'**
  String get parentalReportSubtitle;

  /// No description provided for @parentalReportEmpty.
  ///
  /// In en, this message translates to:
  /// **'No report days yet.'**
  String get parentalReportEmpty;

  /// No description provided for @parentalReportSessions.
  ///
  /// In en, this message translates to:
  /// **'sessions'**
  String get parentalReportSessions;

  /// No description provided for @parentalReportBlocked.
  ///
  /// In en, this message translates to:
  /// **'blocked'**
  String get parentalReportBlocked;

  /// No description provided for @parentalPin.
  ///
  /// In en, this message translates to:
  /// **'Parent PIN'**
  String get parentalPin;

  /// No description provided for @parentalPinSet.
  ///
  /// In en, this message translates to:
  /// **'Set parent PIN'**
  String get parentalPinSet;

  /// No description provided for @parentalPinChange.
  ///
  /// In en, this message translates to:
  /// **'Change parent PIN'**
  String get parentalPinChange;

  /// No description provided for @parentalPinEnter.
  ///
  /// In en, this message translates to:
  /// **'Enter parent PIN'**
  String get parentalPinEnter;

  /// No description provided for @parentalPinUnlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get parentalPinUnlock;

  /// No description provided for @parentalPinRequired.
  ///
  /// In en, this message translates to:
  /// **'A parent PIN protects this profile\'s settings. Enter it to view or change them.'**
  String get parentalPinRequired;

  /// No description provided for @parentalPinFormat.
  ///
  /// In en, this message translates to:
  /// **'Use a 4- or 6-digit PIN.'**
  String get parentalPinFormat;

  /// No description provided for @parentalPinLocked.
  ///
  /// In en, this message translates to:
  /// **'The parent PIN is locked or unreadable. These settings stay locked.'**
  String get parentalPinLocked;

  /// No description provided for @parentalInvalidValue.
  ///
  /// In en, this message translates to:
  /// **'That value is not valid. Nothing was changed.'**
  String get parentalInvalidValue;

  /// No description provided for @parentalReasonIdentity.
  ///
  /// In en, this message translates to:
  /// **'profile not loaded'**
  String get parentalReasonIdentity;

  /// No description provided for @parentalReasonWindow.
  ///
  /// In en, this message translates to:
  /// **'outside allowed hours'**
  String get parentalReasonWindow;

  /// No description provided for @parentalReasonDailyLimit.
  ///
  /// In en, this message translates to:
  /// **'daily limit reached'**
  String get parentalReasonDailyLimit;

  /// No description provided for @parentalReasonAgeGate.
  ///
  /// In en, this message translates to:
  /// **'age gate'**
  String get parentalReasonAgeGate;

  /// No description provided for @parentalReasonWhitelist.
  ///
  /// In en, this message translates to:
  /// **'not whitelisted'**
  String get parentalReasonWhitelist;

  /// No description provided for @parentalReasonDownloads.
  ///
  /// In en, this message translates to:
  /// **'downloads blocked'**
  String get parentalReasonDownloads;

  /// No description provided for @parentalReasonExtensions.
  ///
  /// In en, this message translates to:
  /// **'extensions blocked'**
  String get parentalReasonExtensions;

  /// No description provided for @notificationsUnread.
  ///
  /// In en, this message translates to:
  /// **'Notifications, {count} unread'**
  String notificationsUnread(int count);

  /// No description provided for @markRead.
  ///
  /// In en, this message translates to:
  /// **'Mark read'**
  String get markRead;

  /// No description provided for @inboxDownloadDone.
  ///
  /// In en, this message translates to:
  /// **'Download finished'**
  String get inboxDownloadDone;

  /// No description provided for @inboxDownloadFailed.
  ///
  /// In en, this message translates to:
  /// **'Download failed'**
  String get inboxDownloadFailed;

  /// No description provided for @inboxExtensionsUpdatedBody.
  ///
  /// In en, this message translates to:
  /// **'{updated} updated · {deferred} need confirmation in Sources'**
  String inboxExtensionsUpdatedBody(int updated, int deferred);

  /// No description provided for @inboxPrivateHidden.
  ///
  /// In en, this message translates to:
  /// **'Notifications are hidden in this mode.'**
  String get inboxPrivateHidden;

  /// No description provided for @syncCenterTitle.
  ///
  /// In en, this message translates to:
  /// **'Sync'**
  String get syncCenterTitle;

  /// No description provided for @syncCenterTileHint.
  ///
  /// In en, this message translates to:
  /// **'Sync status and conflicts'**
  String get syncCenterTileHint;

  /// No description provided for @syncCenterThisDevice.
  ///
  /// In en, this message translates to:
  /// **'This device'**
  String get syncCenterThisDevice;

  /// No description provided for @syncCenterOtherDevices.
  ///
  /// In en, this message translates to:
  /// **'Other devices'**
  String get syncCenterOtherDevices;

  /// No description provided for @syncCenterOtherDevicesBody.
  ///
  /// In en, this message translates to:
  /// **'Other devices are not registered in this app, so they cannot be listed here. Changes from another device appear below as conflicts, or hold a profile lease while that device is syncing.'**
  String get syncCenterOtherDevicesBody;

  /// No description provided for @syncCenterLastSyncNever.
  ///
  /// In en, this message translates to:
  /// **'Not synced yet on this device'**
  String get syncCenterLastSyncNever;

  /// No description provided for @syncCenterLastSync.
  ///
  /// In en, this message translates to:
  /// **'Last synced {time}'**
  String syncCenterLastSync(String time);

  /// No description provided for @syncCenterPending.
  ///
  /// In en, this message translates to:
  /// **'{count} waiting to sync'**
  String syncCenterPending(int count);

  /// No description provided for @syncCenterConflicts.
  ///
  /// In en, this message translates to:
  /// **'Conflicts ({count})'**
  String syncCenterConflicts(int count);

  /// No description provided for @syncCenterUpToDate.
  ///
  /// In en, this message translates to:
  /// **'Everything is synced'**
  String get syncCenterUpToDate;

  /// No description provided for @syncCenterSyncNow.
  ///
  /// In en, this message translates to:
  /// **'Sync now'**
  String get syncCenterSyncNow;

  /// No description provided for @syncCenterSyncing.
  ///
  /// In en, this message translates to:
  /// **'Syncing…'**
  String get syncCenterSyncing;

  /// No description provided for @syncCenterPausedKids.
  ///
  /// In en, this message translates to:
  /// **'Sync is paused for Kids profiles.'**
  String get syncCenterPausedKids;

  /// No description provided for @syncCenterPausedIncognito.
  ///
  /// In en, this message translates to:
  /// **'Sync is off while incognito is on. Nothing syncs in incognito.'**
  String get syncCenterPausedIncognito;

  /// No description provided for @syncCenterPausedGuest.
  ///
  /// In en, this message translates to:
  /// **'Sync is paused for guest use. Sign in to sync.'**
  String get syncCenterPausedGuest;

  /// No description provided for @syncCenterPausedIdentity.
  ///
  /// In en, this message translates to:
  /// **'Sync is paused until your profile finishes loading.'**
  String get syncCenterPausedIdentity;

  /// No description provided for @syncCenterPausedSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in to sync across devices.'**
  String get syncCenterPausedSignIn;

  /// No description provided for @syncCenterUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Sync is unavailable right now.'**
  String get syncCenterUnavailable;

  /// No description provided for @syncCenterNoConflicts.
  ///
  /// In en, this message translates to:
  /// **'No conflicts. Changes from another device that clash with this one will appear here for you to choose.'**
  String get syncCenterNoConflicts;

  /// No description provided for @syncCenterConflictTitle.
  ///
  /// In en, this message translates to:
  /// **'Resolve conflict'**
  String get syncCenterConflictTitle;

  /// No description provided for @syncCenterConflictBody.
  ///
  /// In en, this message translates to:
  /// **'This item changed on this device and on another device. Neither version was overwritten.'**
  String get syncCenterConflictBody;

  /// No description provided for @syncCenterKeepThisDevice.
  ///
  /// In en, this message translates to:
  /// **'Keep this device\'s version'**
  String get syncCenterKeepThisDevice;

  /// No description provided for @syncCenterKeepOtherDevice.
  ///
  /// In en, this message translates to:
  /// **'Keep the other device\'s version'**
  String get syncCenterKeepOtherDevice;

  /// No description provided for @syncCenterConfirmKeepThis.
  ///
  /// In en, this message translates to:
  /// **'This device\'s version will replace the other device\'s version when it syncs.'**
  String get syncCenterConfirmKeepThis;

  /// No description provided for @syncCenterConfirmKeepOther.
  ///
  /// In en, this message translates to:
  /// **'The other device\'s version stays and this device\'s change is dropped.'**
  String get syncCenterConfirmKeepOther;

  /// No description provided for @syncCenterDeleted.
  ///
  /// In en, this message translates to:
  /// **'deleted'**
  String get syncCenterDeleted;

  /// No description provided for @syncCenterEdited.
  ///
  /// In en, this message translates to:
  /// **'edited'**
  String get syncCenterEdited;

  /// No description provided for @syncCenterServerVersion.
  ///
  /// In en, this message translates to:
  /// **'version {version}'**
  String syncCenterServerVersion(int version);

  /// No description provided for @syncCenterDetected.
  ///
  /// In en, this message translates to:
  /// **'detected {time}'**
  String syncCenterDetected(String time);

  /// No description provided for @syncCenterLeaseHeld.
  ///
  /// In en, this message translates to:
  /// **'A profile is in use on another device; some changes are waiting for it.'**
  String get syncCenterLeaseHeld;

  /// No description provided for @syncCenterErrorGeneric.
  ///
  /// In en, this message translates to:
  /// **'The last sync did not finish. Changes stay queued on this device.'**
  String get syncCenterErrorGeneric;

  /// No description provided for @syncCollectionReadingHistory.
  ///
  /// In en, this message translates to:
  /// **'Reading history'**
  String get syncCollectionReadingHistory;

  /// No description provided for @syncCollectionSeriesGroups.
  ///
  /// In en, this message translates to:
  /// **'Series groups'**
  String get syncCollectionSeriesGroups;

  /// No description provided for @syncCollectionSubscriptions.
  ///
  /// In en, this message translates to:
  /// **'Subscriptions'**
  String get syncCollectionSubscriptions;

  /// No description provided for @syncCollectionBackup.
  ///
  /// In en, this message translates to:
  /// **'Backup'**
  String get syncCollectionBackup;

  /// No description provided for @accessibilityTitle.
  ///
  /// In en, this message translates to:
  /// **'Accessibility'**
  String get accessibilityTitle;

  /// No description provided for @accessibilitySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Font size, contrast, motion and subtitles'**
  String get accessibilitySubtitle;

  /// No description provided for @accessibilityBlurb.
  ///
  /// In en, this message translates to:
  /// **'Try each change in the preview first. Nothing changes until you tap Apply and confirm; Cancel discards the draft.'**
  String get accessibilityBlurb;

  /// No description provided for @accessibilityPreview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get accessibilityPreview;

  /// No description provided for @accessibilityPreviewSample.
  ///
  /// In en, this message translates to:
  /// **'The quick brown fox jumps over the lazy dog'**
  String get accessibilityPreviewSample;

  /// No description provided for @accessibilityFontSize.
  ///
  /// In en, this message translates to:
  /// **'Font size'**
  String get accessibilityFontSize;

  /// No description provided for @accessibilityFontSizeHint.
  ///
  /// In en, this message translates to:
  /// **'App text size, on top of your system text size'**
  String get accessibilityFontSizeHint;

  /// No description provided for @accessibilityHighContrast.
  ///
  /// In en, this message translates to:
  /// **'High contrast'**
  String get accessibilityHighContrast;

  /// No description provided for @accessibilityHighContrastHint.
  ///
  /// In en, this message translates to:
  /// **'Stronger secondary text and dividers'**
  String get accessibilityHighContrastHint;

  /// No description provided for @accessibilityReduceMotion.
  ///
  /// In en, this message translates to:
  /// **'Reduce motion'**
  String get accessibilityReduceMotion;

  /// No description provided for @accessibilityReduceMotionHint.
  ///
  /// In en, this message translates to:
  /// **'Turn off list animations and other movement'**
  String get accessibilityReduceMotionHint;

  /// No description provided for @accessibilitySubtitleSize.
  ///
  /// In en, this message translates to:
  /// **'Subtitle size'**
  String get accessibilitySubtitleSize;

  /// No description provided for @accessibilitySubtitleSizeHint.
  ///
  /// In en, this message translates to:
  /// **'Subtitle text size in the player; full style stays in the player'**
  String get accessibilitySubtitleSizeHint;

  /// No description provided for @accessibilityConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Apply these changes?'**
  String get accessibilityConfirmTitle;

  /// No description provided for @accessibilityConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'These accessibility settings will be saved on this device.'**
  String get accessibilityConfirmBody;

  /// No description provided for @accessibilityConfirmSessionBody.
  ///
  /// In en, this message translates to:
  /// **'Incognito is on, so these settings apply for this session only and are not saved.'**
  String get accessibilityConfirmSessionBody;

  /// No description provided for @accessibilityBlocked.
  ///
  /// In en, this message translates to:
  /// **'Only a loaded adult profile can change accessibility settings. Kids profiles and a profile that has not loaded yet are blocked.'**
  String get accessibilityBlocked;

  /// No description provided for @accessibilitySessionOnly.
  ///
  /// In en, this message translates to:
  /// **'Incognito is on: changes apply for this session only and are not saved.'**
  String get accessibilitySessionOnly;

  /// No description provided for @accessibilitySaved.
  ///
  /// In en, this message translates to:
  /// **'Accessibility settings saved'**
  String get accessibilitySaved;

  /// No description provided for @accessibilitySessionApplied.
  ///
  /// In en, this message translates to:
  /// **'Applied for this session only'**
  String get accessibilitySessionApplied;

  /// No description provided for @accessibilityUnsaved.
  ///
  /// In en, this message translates to:
  /// **'Unsaved changes — preview only until you apply'**
  String get accessibilityUnsaved;

  /// No description provided for @dataSaver.
  ///
  /// In en, this message translates to:
  /// **'Data Saver'**
  String get dataSaver;

  /// No description provided for @dataSaverSubtitle.
  ///
  /// In en, this message translates to:
  /// **'One switch that caps data use everywhere'**
  String get dataSaverSubtitle;

  /// No description provided for @dataSaverBlurb.
  ///
  /// In en, this message translates to:
  /// **'While Data Saver is on, Hutatsu spends less of your data plan on every surface below. Your saved settings underneath are not changed — turning Data Saver off restores them exactly.'**
  String get dataSaverBlurb;

  /// No description provided for @dataSaverEffectQuality.
  ///
  /// In en, this message translates to:
  /// **'Automatic stream quality capped at 480p'**
  String get dataSaverEffectQuality;

  /// No description provided for @dataSaverEffectPrefetch.
  ///
  /// In en, this message translates to:
  /// **'No speculative prefetch on Detail pages'**
  String get dataSaverEffectPrefetch;

  /// No description provided for @dataSaverEffectImages.
  ///
  /// In en, this message translates to:
  /// **'Posters and backdrops load one size smaller'**
  String get dataSaverEffectImages;

  /// No description provided for @dataSaverEffectDownloads.
  ///
  /// In en, this message translates to:
  /// **'Smart downloads and torrents wait for Wi-Fi'**
  String get dataSaverEffectDownloads;

  /// No description provided for @dataSaverEffectTrailer.
  ///
  /// In en, this message translates to:
  /// **'Detail trailers do not autoplay'**
  String get dataSaverEffectTrailer;

  /// No description provided for @dataSaverManualNote.
  ///
  /// In en, this message translates to:
  /// **'Picking a higher quality by hand inside the player still works — Data Saver only caps automatic choices.'**
  String get dataSaverManualNote;

  /// No description provided for @scheduleExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t export the calendar on this device.'**
  String get scheduleExportFailed;

  /// No description provided for @managedExtensionsChangelog.
  ///
  /// In en, this message translates to:
  /// **'Changelog'**
  String get managedExtensionsChangelog;

  /// No description provided for @echoLyricsTranslate.
  ///
  /// In en, this message translates to:
  /// **'Translation'**
  String get echoLyricsTranslate;

  /// No description provided for @echoLyricsOffset.
  ///
  /// In en, this message translates to:
  /// **'Offset'**
  String get echoLyricsOffset;

  /// No description provided for @echoLyricsTranslateFailed.
  ///
  /// In en, this message translates to:
  /// **'Translation is unavailable for these lyrics.'**
  String get echoLyricsTranslateFailed;

  /// No description provided for @audioEq.
  ///
  /// In en, this message translates to:
  /// **'Audio EQ'**
  String get audioEq;

  /// No description provided for @audioEqPresetFlat.
  ///
  /// In en, this message translates to:
  /// **'Flat'**
  String get audioEqPresetFlat;

  /// No description provided for @audioEqPresetDialog.
  ///
  /// In en, this message translates to:
  /// **'Dialog'**
  String get audioEqPresetDialog;

  /// No description provided for @audioEqPresetBass.
  ///
  /// In en, this message translates to:
  /// **'Bass'**
  String get audioEqPresetBass;

  /// No description provided for @audioEqPresetDetail.
  ///
  /// In en, this message translates to:
  /// **'Detail'**
  String get audioEqPresetDetail;

  /// No description provided for @audioEqPresetNight.
  ///
  /// In en, this message translates to:
  /// **'Night'**
  String get audioEqPresetNight;

  /// Toast after cycling the audio EQ preset in the player.
  ///
  /// In en, this message translates to:
  /// **'Audio EQ: {preset}'**
  String audioEqToast(String preset);

  /// No description provided for @haptics.
  ///
  /// In en, this message translates to:
  /// **'Haptics'**
  String get haptics;

  /// No description provided for @hapticIntensityLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get hapticIntensityLight;

  /// No description provided for @hapticIntensityFull.
  ///
  /// In en, this message translates to:
  /// **'Full'**
  String get hapticIntensityFull;

  /// No description provided for @spoilerShieldUnavailableSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Unavailable before your profile loads.'**
  String get spoilerShieldUnavailableSubtitle;

  /// No description provided for @spoilerShieldReveal.
  ///
  /// In en, this message translates to:
  /// **'Tap to reveal spoiler'**
  String get spoilerShieldReveal;

  /// No description provided for @modeIndicatorOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get modeIndicatorOffline;

  /// No description provided for @themeAndColour.
  ///
  /// In en, this message translates to:
  /// **'Theme & colour'**
  String get themeAndColour;

  /// No description provided for @backgroundColour.
  ///
  /// In en, this message translates to:
  /// **'Background colour'**
  String get backgroundColour;

  /// No description provided for @backgroundColourSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Behind every screen; Home and Detail use the adaptive tint while it is on. Kept dark for readable text'**
  String get backgroundColourSubtitle;

  /// No description provided for @adaptiveColour.
  ///
  /// In en, this message translates to:
  /// **'Adaptive colour'**
  String get adaptiveColour;

  /// No description provided for @adaptiveColourSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Tints the background of Home and Detail from the poster colour'**
  String get adaptiveColourSubtitle;

  /// No description provided for @posterAccent.
  ///
  /// In en, this message translates to:
  /// **'Poster accent'**
  String get posterAccent;

  /// No description provided for @posterAccentSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Accent colour follows the poster on Home and Detail. Off keeps your chosen accent. Not used on TV, Kids profiles, or in incognito.'**
  String get posterAccentSubtitle;

  /// No description provided for @titleArtwork.
  ///
  /// In en, this message translates to:
  /// **'Title artwork'**
  String get titleArtwork;

  /// No description provided for @titleArtworkSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Show the official title logo instead of plain text on Detail'**
  String get titleArtworkSubtitle;

  /// No description provided for @appFont.
  ///
  /// In en, this message translates to:
  /// **'App font'**
  String get appFont;

  /// No description provided for @appFontSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Everything in the app is drawn in this'**
  String get appFontSubtitle;

  /// No description provided for @behaviour.
  ///
  /// In en, this message translates to:
  /// **'Behaviour'**
  String get behaviour;

  /// No description provided for @reverseEpisodeListAlwaysOn.
  ///
  /// In en, this message translates to:
  /// **'Reverse episode list always on'**
  String get reverseEpisodeListAlwaysOn;

  /// No description provided for @reverseEpisodeListSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Every detail screen opens newest-first; the list button still flips it for that visit'**
  String get reverseEpisodeListSubtitle;

  /// No description provided for @hapticFeedback.
  ///
  /// In en, this message translates to:
  /// **'Haptic feedback'**
  String get hapticFeedback;

  /// No description provided for @hapticFeedbackSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Small vibrations on taps and gestures; never on a Kids profile or in incognito'**
  String get hapticFeedbackSubtitle;

  /// No description provided for @turnOffPureBlackBackgroundFirst.
  ///
  /// In en, this message translates to:
  /// **'Turn off Pure black background first'**
  String get turnOffPureBlackBackgroundFirst;

  /// No description provided for @backgroundColourPreview.
  ///
  /// In en, this message translates to:
  /// **'{hueName} · preview'**
  String backgroundColourPreview(String hueName);

  /// No description provided for @colourOrange.
  ///
  /// In en, this message translates to:
  /// **'Orange'**
  String get colourOrange;

  /// No description provided for @colourLime.
  ///
  /// In en, this message translates to:
  /// **'Lime'**
  String get colourLime;

  /// No description provided for @colourTeal.
  ///
  /// In en, this message translates to:
  /// **'Teal'**
  String get colourTeal;

  /// No description provided for @colourCyan.
  ///
  /// In en, this message translates to:
  /// **'Cyan'**
  String get colourCyan;

  /// No description provided for @colourAzure.
  ///
  /// In en, this message translates to:
  /// **'Azure'**
  String get colourAzure;

  /// No description provided for @colourBlue.
  ///
  /// In en, this message translates to:
  /// **'Blue'**
  String get colourBlue;

  /// No description provided for @colourIndigo.
  ///
  /// In en, this message translates to:
  /// **'Indigo'**
  String get colourIndigo;

  /// No description provided for @colourViolet.
  ///
  /// In en, this message translates to:
  /// **'Violet'**
  String get colourViolet;

  /// No description provided for @colourMagenta.
  ///
  /// In en, this message translates to:
  /// **'Magenta'**
  String get colourMagenta;

  /// No description provided for @colourMuted.
  ///
  /// In en, this message translates to:
  /// **'Muted'**
  String get colourMuted;

  /// No description provided for @colourSoft.
  ///
  /// In en, this message translates to:
  /// **'Soft'**
  String get colourSoft;

  /// No description provided for @colourRich.
  ///
  /// In en, this message translates to:
  /// **'Rich'**
  String get colourRich;

  /// No description provided for @colourFull.
  ///
  /// In en, this message translates to:
  /// **'Full'**
  String get colourFull;

  /// No description provided for @colourDim.
  ///
  /// In en, this message translates to:
  /// **'Dim'**
  String get colourDim;

  /// No description provided for @colourDeep.
  ///
  /// In en, this message translates to:
  /// **'Deep'**
  String get colourDeep;

  /// No description provided for @colourMax.
  ///
  /// In en, this message translates to:
  /// **'Max'**
  String get colourMax;

  /// No description provided for @systemDefaultFontSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Your phone\'s default font'**
  String get systemDefaultFontSubtitle;

  /// No description provided for @fontPreviewSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Watch anime, movies and series'**
  String get fontPreviewSubtitle;

  /// No description provided for @downloadsOnFirstUse.
  ///
  /// In en, this message translates to:
  /// **'Downloads on first use'**
  String get downloadsOnFirstUse;

  /// No description provided for @fontDownloadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t download that font — still online?'**
  String get fontDownloadFailed;

  /// No description provided for @posterCardsTitle.
  ///
  /// In en, this message translates to:
  /// **'Poster cards'**
  String get posterCardsTitle;

  /// No description provided for @posterCardsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Shape and labels for title cards'**
  String get posterCardsSubtitle;

  /// No description provided for @posterCardShape.
  ///
  /// In en, this message translates to:
  /// **'Shape'**
  String get posterCardShape;

  /// No description provided for @posterCardPortrait.
  ///
  /// In en, this message translates to:
  /// **'Portrait'**
  String get posterCardPortrait;

  /// No description provided for @posterCardLandscape.
  ///
  /// In en, this message translates to:
  /// **'Landscape'**
  String get posterCardLandscape;

  /// No description provided for @posterCardLandscapeNote.
  ///
  /// In en, this message translates to:
  /// **'Landscape uses a backdrop when available. Otherwise the full poster fits without cropping.'**
  String get posterCardLandscapeNote;

  /// No description provided for @posterCardSizeSection.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get posterCardSizeSection;

  /// No description provided for @posterPortraitCardSize.
  ///
  /// In en, this message translates to:
  /// **'Portrait card size'**
  String get posterPortraitCardSize;

  /// No description provided for @posterLandscapeCardSize.
  ///
  /// In en, this message translates to:
  /// **'Landscape card size'**
  String get posterLandscapeCardSize;

  /// No description provided for @posterCardSizeNote.
  ///
  /// In en, this message translates to:
  /// **'Card size applies to poster rows and grids throughout the app.'**
  String get posterCardSizeNote;

  /// No description provided for @posterCardTitleSection.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get posterCardTitleSection;

  /// No description provided for @posterTitlePlacement.
  ///
  /// In en, this message translates to:
  /// **'Title placement'**
  String get posterTitlePlacement;

  /// No description provided for @posterTitlePlacementAutomatic.
  ///
  /// In en, this message translates to:
  /// **'Automatic'**
  String get posterTitlePlacementAutomatic;

  /// No description provided for @posterTitlePlacementInside.
  ///
  /// In en, this message translates to:
  /// **'Inside image'**
  String get posterTitlePlacementInside;

  /// No description provided for @posterTitlePlacementBelow.
  ///
  /// In en, this message translates to:
  /// **'Below image'**
  String get posterTitlePlacementBelow;

  /// No description provided for @posterCardTitleArtwork.
  ///
  /// In en, this message translates to:
  /// **'Title artwork'**
  String get posterCardTitleArtwork;

  /// No description provided for @posterCardTitleArtworkSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Use the real logo when available; otherwise show text'**
  String get posterCardTitleArtworkSubtitle;

  /// No description provided for @posterCardLabels.
  ///
  /// In en, this message translates to:
  /// **'Labels'**
  String get posterCardLabels;

  /// No description provided for @posterSourceReportedSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Shown when the source reports it'**
  String get posterSourceReportedSubtitle;

  /// No description provided for @posterSubDubBadge.
  ///
  /// In en, this message translates to:
  /// **'Sub / dub'**
  String get posterSubDubBadge;

  /// No description provided for @posterScoreBadgeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Catalogue rating when available'**
  String get posterScoreBadgeSubtitle;

  /// No description provided for @posterGenreBadgeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'First available genre'**
  String get posterGenreBadgeSubtitle;

  /// No description provided for @posterGenreLandscapeOnlySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Only available on landscape cards'**
  String get posterGenreLandscapeOnlySubtitle;

  /// No description provided for @posterAdultBadge.
  ///
  /// In en, this message translates to:
  /// **'18+ rating'**
  String get posterAdultBadge;

  /// No description provided for @posterAdultBadgeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Only for titles explicitly marked adult'**
  String get posterAdultBadgeSubtitle;

  /// No description provided for @posterWatchProgressBadge.
  ///
  /// In en, this message translates to:
  /// **'Watch progress'**
  String get posterWatchProgressBadge;

  /// No description provided for @posterWatchProgressBadgeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Only where your tracker supplies a watched count'**
  String get posterWatchProgressBadgeSubtitle;

  /// No description provided for @posterCardSizeSmall.
  ///
  /// In en, this message translates to:
  /// **'Small'**
  String get posterCardSizeSmall;

  /// No description provided for @posterCardSizeLarge.
  ///
  /// In en, this message translates to:
  /// **'Large'**
  String get posterCardSizeLarge;

  /// No description provided for @modeKids.
  ///
  /// In en, this message translates to:
  /// **'Kids'**
  String get modeKids;

  /// No description provided for @modeKidsActive.
  ///
  /// In en, this message translates to:
  /// **'Kids mode is on'**
  String get modeKidsActive;

  /// No description provided for @modeOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get modeOffline;

  /// No description provided for @modeOfflineActive.
  ///
  /// In en, this message translates to:
  /// **'Offline, no internet connection'**
  String get modeOfflineActive;

  /// No description provided for @coachMarkGotIt.
  ///
  /// In en, this message translates to:
  /// **'Got it'**
  String get coachMarkGotIt;

  /// No description provided for @coachMarksSetting.
  ///
  /// In en, this message translates to:
  /// **'Feature hints'**
  String get coachMarksSetting;

  /// No description provided for @coachMarksSettingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Show one-time hints when a feature first appears'**
  String get coachMarksSettingSubtitle;

  /// No description provided for @coachMarkSettingsSearchTitle.
  ///
  /// In en, this message translates to:
  /// **'Find any setting fast'**
  String get coachMarkSettingsSearchTitle;

  /// No description provided for @coachMarkSettingsSearchBody.
  ///
  /// In en, this message translates to:
  /// **'Type in the search box above to jump straight to a setting instead of browsing every section.'**
  String get coachMarkSettingsSearchBody;

  /// No description provided for @coachMarkDownloadsTitle.
  ///
  /// In en, this message translates to:
  /// **'Your downloads live here'**
  String get coachMarkDownloadsTitle;

  /// No description provided for @coachMarkDownloadsBody.
  ///
  /// In en, this message translates to:
  /// **'Episodes and chapters you download appear here and play offline. Open a title to manage its episodes.'**
  String get coachMarkDownloadsBody;

  /// No description provided for @globalCatalog.
  ///
  /// In en, this message translates to:
  /// **'Global catalog'**
  String get globalCatalog;

  /// No description provided for @globalCatalogUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The global catalog could not be reached.'**
  String get globalCatalogUnavailable;

  /// No description provided for @detailEpisodeSourceMatrixTitle.
  ///
  /// In en, this message translates to:
  /// **'Episode × source availability'**
  String get detailEpisodeSourceMatrixTitle;

  /// No description provided for @detailEpisodeSourceMatrixNote.
  ///
  /// In en, this message translates to:
  /// **'Sources appear once an episode has been resolved or downloaded. Unchecked episodes are unknown, not unavailable, and a source missing from a resolved list is not proof it lacks the episode.'**
  String get detailEpisodeSourceMatrixNote;

  /// No description provided for @detailEpisodeSourceAvailable.
  ///
  /// In en, this message translates to:
  /// **'Available'**
  String get detailEpisodeSourceAvailable;

  /// No description provided for @detailEpisodeSourceNotInResolve.
  ///
  /// In en, this message translates to:
  /// **'Not in resolved list'**
  String get detailEpisodeSourceNotInResolve;

  /// No description provided for @detailEpisodeSourceUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get detailEpisodeSourceUnknown;

  /// No description provided for @detailEpisodeSourceSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Subtitles'**
  String get detailEpisodeSourceSubtitle;

  /// No description provided for @detailEpisodeSourceSubtitleUnknown.
  ///
  /// In en, this message translates to:
  /// **'unknown'**
  String get detailEpisodeSourceSubtitleUnknown;

  /// No description provided for @detailEpisodeSourceSubtitleNone.
  ///
  /// In en, this message translates to:
  /// **'none on this source'**
  String get detailEpisodeSourceSubtitleNone;

  /// No description provided for @detailEpisodeSourceAudioUnknown.
  ///
  /// In en, this message translates to:
  /// **'unknown'**
  String get detailEpisodeSourceAudioUnknown;

  /// No description provided for @detailEpisodeSourceUnknownEpisodes.
  ///
  /// In en, this message translates to:
  /// **'{count} episodes not checked yet'**
  String detailEpisodeSourceUnknownEpisodes(int count);

  /// No description provided for @detailEpisodeSourceMoreSources.
  ///
  /// In en, this message translates to:
  /// **'{count} more known sources not shown'**
  String detailEpisodeSourceMoreSources(int count);

  /// No description provided for @localLibraryTitle.
  ///
  /// In en, this message translates to:
  /// **'Local library'**
  String get localLibraryTitle;

  /// No description provided for @localLibrarySubtitle.
  ///
  /// In en, this message translates to:
  /// **'EPUB, CBZ and PDF files on this device'**
  String get localLibrarySubtitle;

  /// No description provided for @localLibraryImport.
  ///
  /// In en, this message translates to:
  /// **'Import book'**
  String get localLibraryImport;

  /// No description provided for @localLibraryEmpty.
  ///
  /// In en, this message translates to:
  /// **'No local books yet. Import an EPUB, CBZ or PDF file.'**
  String get localLibraryEmpty;

  /// No description provided for @localLibraryGateClosed.
  ///
  /// In en, this message translates to:
  /// **'Local library is unavailable for this profile right now.'**
  String get localLibraryGateClosed;

  /// No description provided for @localLibraryNoReader.
  ///
  /// In en, this message translates to:
  /// **'No reader for {format} yet. The file stays in your local library.'**
  String localLibraryNoReader(String format);

  /// No description provided for @localLibraryDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this book?'**
  String get localLibraryDeleteTitle;

  /// No description provided for @localLibraryDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'The imported file will be removed from this device.'**
  String get localLibraryDeleteBody;

  /// No description provided for @localLibraryDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'That book could not be deleted.'**
  String get localLibraryDeleteFailed;

  /// No description provided for @localLibraryImportFailed.
  ///
  /// In en, this message translates to:
  /// **'That file could not be imported.'**
  String get localLibraryImportFailed;

  /// No description provided for @localLibraryImported.
  ///
  /// In en, this message translates to:
  /// **'Book imported'**
  String get localLibraryImported;

  /// No description provided for @localLibraryAlreadyPresent.
  ///
  /// In en, this message translates to:
  /// **'That book is already in your local library.'**
  String get localLibraryAlreadyPresent;

  /// No description provided for @localLibraryOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'That book could not be opened.'**
  String get localLibraryOpenFailed;

  /// No description provided for @subtitleStyleLocked.
  ///
  /// In en, this message translates to:
  /// **'Subtitle style is locked for Kids profiles, incognito, or while your profile is still loading.'**
  String get subtitleStyleLocked;

  /// No description provided for @supportSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Report a problem and preview exactly what is sent. Nothing leaves this device without your consent.'**
  String get supportSubtitle;

  /// No description provided for @supportCategory.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get supportCategory;

  /// No description provided for @supportCategoryBug.
  ///
  /// In en, this message translates to:
  /// **'Bug'**
  String get supportCategoryBug;

  /// No description provided for @supportCategoryCrash.
  ///
  /// In en, this message translates to:
  /// **'Crash'**
  String get supportCategoryCrash;

  /// No description provided for @supportCategoryPlayback.
  ///
  /// In en, this message translates to:
  /// **'Playback'**
  String get supportCategoryPlayback;

  /// No description provided for @supportCategoryReader.
  ///
  /// In en, this message translates to:
  /// **'Reader'**
  String get supportCategoryReader;

  /// No description provided for @supportCategoryOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get supportCategoryOther;

  /// No description provided for @supportNote.
  ///
  /// In en, this message translates to:
  /// **'What happened?'**
  String get supportNote;

  /// No description provided for @supportNoteHint.
  ///
  /// In en, this message translates to:
  /// **'Describe the problem, and what you expected instead.'**
  String get supportNoteHint;

  /// No description provided for @supportContextTitle.
  ///
  /// In en, this message translates to:
  /// **'Context that would be sent'**
  String get supportContextTitle;

  /// No description provided for @supportIncludeLogs.
  ///
  /// In en, this message translates to:
  /// **'Include diagnostic log'**
  String get supportIncludeLogs;

  /// No description provided for @supportIncludeLogsBody.
  ///
  /// In en, this message translates to:
  /// **'Attach the in-app log and the context above so the problem can be reproduced. Secrets are redacted before sending.'**
  String get supportIncludeLogsBody;

  /// No description provided for @supportSend.
  ///
  /// In en, this message translates to:
  /// **'Send report'**
  String get supportSend;

  /// No description provided for @supportShareText.
  ///
  /// In en, this message translates to:
  /// **'Share as text'**
  String get supportShareText;

  /// No description provided for @supportCooldown.
  ///
  /// In en, this message translates to:
  /// **'Wait {seconds}s'**
  String supportCooldown(int seconds);

  /// No description provided for @crashReportsBody.
  ///
  /// In en, this message translates to:
  /// **'Send anonymous crash reports'**
  String get crashReportsBody;

  /// No description provided for @statsStreakToggle.
  ///
  /// In en, this message translates to:
  /// **'Show streak'**
  String get statsStreakToggle;

  /// No description provided for @statsStreakToggleHint.
  ///
  /// In en, this message translates to:
  /// **'Hiding the streak does not stop recording or delete history. Turn it back on to see the true count.'**
  String get statsStreakToggleHint;

  /// No description provided for @becauseYouLessLikeThis.
  ///
  /// In en, this message translates to:
  /// **'Less like this'**
  String get becauseYouLessLikeThis;

  /// No description provided for @becauseYouLessLikeThisDone.
  ///
  /// In en, this message translates to:
  /// **'Got it — we\'ll show less like this.'**
  String get becauseYouLessLikeThisDone;

  /// No description provided for @scheduleViewList.
  ///
  /// In en, this message translates to:
  /// **'List'**
  String get scheduleViewList;

  /// No description provided for @scheduleViewCalendar.
  ///
  /// In en, this message translates to:
  /// **'Calendar'**
  String get scheduleViewCalendar;

  /// No description provided for @scheduleWeekPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous week'**
  String get scheduleWeekPrevious;

  /// No description provided for @scheduleWeekNext.
  ///
  /// In en, this message translates to:
  /// **'Next week'**
  String get scheduleWeekNext;

  /// No description provided for @scheduleWeekCurrent.
  ///
  /// In en, this message translates to:
  /// **'This week'**
  String get scheduleWeekCurrent;

  /// No description provided for @scheduleCalendarEmptyDay.
  ///
  /// In en, this message translates to:
  /// **'No followed episodes'**
  String get scheduleCalendarEmptyDay;

  /// No description provided for @scheduleCalendarEmptyWeek.
  ///
  /// In en, this message translates to:
  /// **'No followed episodes this week'**
  String get scheduleCalendarEmptyWeek;

  /// No description provided for @scheduleCalendarHidden.
  ///
  /// In en, this message translates to:
  /// **'The weekly calendar is hidden for Kids and incognito profiles.'**
  String get scheduleCalendarHidden;

  /// No description provided for @schedulePartialAiring.
  ///
  /// In en, this message translates to:
  /// **'Some airings could not be loaded — this list may be incomplete.'**
  String get schedulePartialAiring;

  /// No description provided for @modeIndicatorKids.
  ///
  /// In en, this message translates to:
  /// **'Kids'**
  String get modeIndicatorKids;

  /// No description provided for @emailRequired.
  ///
  /// In en, this message translates to:
  /// **'Email is required'**
  String get emailRequired;

  /// No description provided for @invalidEmail.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address'**
  String get invalidEmail;

  /// No description provided for @passwordRequired.
  ///
  /// In en, this message translates to:
  /// **'Password is required'**
  String get passwordRequired;

  /// No description provided for @nameRequired.
  ///
  /// In en, this message translates to:
  /// **'Name is required'**
  String get nameRequired;

  /// No description provided for @passwordWeak.
  ///
  /// In en, this message translates to:
  /// **'Weak'**
  String get passwordWeak;

  /// No description provided for @passwordFair.
  ///
  /// In en, this message translates to:
  /// **'Fair'**
  String get passwordFair;

  /// No description provided for @passwordStrong.
  ///
  /// In en, this message translates to:
  /// **'Strong'**
  String get passwordStrong;

  /// No description provided for @passwordVeryStrong.
  ///
  /// In en, this message translates to:
  /// **'Very strong'**
  String get passwordVeryStrong;

  /// No description provided for @navStyleSection.
  ///
  /// In en, this message translates to:
  /// **'Navigation style'**
  String get navStyleSection;

  /// No description provided for @navStyleDock.
  ///
  /// In en, this message translates to:
  /// **'Dock'**
  String get navStyleDock;

  /// No description provided for @navStyleLiquidGlass.
  ///
  /// In en, this message translates to:
  /// **'Liquid glass'**
  String get navStyleLiquidGlass;

  /// No description provided for @navGlassQualitySection.
  ///
  /// In en, this message translates to:
  /// **'Glass quality'**
  String get navGlassQualitySection;

  /// No description provided for @navGlassQualityPremium.
  ///
  /// In en, this message translates to:
  /// **'Premium'**
  String get navGlassQualityPremium;

  /// No description provided for @navGlassQualityStandard.
  ///
  /// In en, this message translates to:
  /// **'Standard'**
  String get navGlassQualityStandard;

  /// No description provided for @navGlassQualityPremiumSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Most detailed glass effect'**
  String get navGlassQualityPremiumSubtitle;

  /// No description provided for @navGlassQualityStandardSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Lighter effect for smoother scrolling'**
  String get navGlassQualityStandardSubtitle;

  /// No description provided for @navGlassBlurBackground.
  ///
  /// In en, this message translates to:
  /// **'Blur background'**
  String get navGlassBlurBackground;

  /// No description provided for @navGlassBlurBackgroundSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Softens artwork behind the liquid navbar'**
  String get navGlassBlurBackgroundSubtitle;

  /// No description provided for @navLiquidBehavior.
  ///
  /// In en, this message translates to:
  /// **'Navigation behaviour'**
  String get navLiquidBehavior;

  /// No description provided for @navKeepExpanded.
  ///
  /// In en, this message translates to:
  /// **'Keep navigation expanded'**
  String get navKeepExpanded;

  /// No description provided for @navKeepExpandedSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Keep tabs and labels visible while scrolling'**
  String get navKeepExpandedSubtitle;

  /// No description provided for @navNavbarVisibility.
  ///
  /// In en, this message translates to:
  /// **'Navbar visibility'**
  String get navNavbarVisibility;

  /// No description provided for @navVisibilityOffDefault.
  ///
  /// In en, this message translates to:
  /// **'Off (default)'**
  String get navVisibilityOffDefault;

  /// No description provided for @navVisibilityOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get navVisibilityOff;

  /// No description provided for @navVisibilitySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Darkens the whole glass background for clearer icons.'**
  String get navVisibilitySubtitle;

  /// No description provided for @navChangeContentMode.
  ///
  /// In en, this message translates to:
  /// **'Change content mode'**
  String get navChangeContentMode;

  /// No description provided for @navGlassTint.
  ///
  /// In en, this message translates to:
  /// **'Glass tint'**
  String get navGlassTint;

  /// No description provided for @navGlassTintSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Adjust the tab bar and mode button together.'**
  String get navGlassTintSubtitle;

  /// No description provided for @navGlassTintWhite.
  ///
  /// In en, this message translates to:
  /// **'White'**
  String get navGlassTintWhite;

  /// No description provided for @navGlassTintBlack.
  ///
  /// In en, this message translates to:
  /// **'Black'**
  String get navGlassTintBlack;

  /// No description provided for @navGlassTintBlackPercent.
  ///
  /// In en, this message translates to:
  /// **'{percent}% black tint'**
  String navGlassTintBlackPercent(int percent);

  /// No description provided for @downloadQueueTitle.
  ///
  /// In en, this message translates to:
  /// **'Download queue'**
  String get downloadQueueTitle;

  /// No description provided for @downloadQueueDragPriority.
  ///
  /// In en, this message translates to:
  /// **'Drag to set priority'**
  String get downloadQueueDragPriority;

  /// No description provided for @downloadQueueWaitingWifi.
  ///
  /// In en, this message translates to:
  /// **'Waiting for Wi-Fi (metered connection)'**
  String get downloadQueueWaitingWifi;

  /// No description provided for @downloadQueueQueued.
  ///
  /// In en, this message translates to:
  /// **'Queued'**
  String get downloadQueueQueued;

  /// No description provided for @downloadQueueFailedNoReason.
  ///
  /// In en, this message translates to:
  /// **'Download failed. No reason was recorded.'**
  String get downloadQueueFailedNoReason;

  /// No description provided for @downloadQueueSpaceDownloaded.
  ///
  /// In en, this message translates to:
  /// **'Downloaded {size}'**
  String downloadQueueSpaceDownloaded(String size);

  /// No description provided for @downloadQueueSpaceNeedsMore.
  ///
  /// In en, this message translates to:
  /// **'queue needs about {size} more'**
  String downloadQueueSpaceNeedsMore(String size);

  /// No description provided for @downloadQueueUnknownSizeQueued.
  ///
  /// In en, this message translates to:
  /// **'{count} queued with unknown size'**
  String downloadQueueUnknownSizeQueued(int count);

  /// No description provided for @downloadQueueUnknownSizeDownloaded.
  ///
  /// In en, this message translates to:
  /// **'{count} downloaded with unknown size'**
  String downloadQueueUnknownSizeDownloaded(int count);

  /// No description provided for @downloadQueueBlockedIdentity.
  ///
  /// In en, this message translates to:
  /// **'Download queue is unavailable until your profile has loaded.'**
  String get downloadQueueBlockedIdentity;

  /// No description provided for @downloadQueueBlockedIncognito.
  ///
  /// In en, this message translates to:
  /// **'Download queue is not available while incognito mode is on.'**
  String get downloadQueueBlockedIncognito;

  /// No description provided for @readerBookmarksNotes.
  ///
  /// In en, this message translates to:
  /// **'Bookmarks & notes'**
  String get readerBookmarksNotes;

  /// No description provided for @readerMarksSessionOnly.
  ///
  /// In en, this message translates to:
  /// **'This session only — nothing is saved.'**
  String get readerMarksSessionOnly;

  /// No description provided for @readerMarksEmpty.
  ///
  /// In en, this message translates to:
  /// **'No marked pages in this chapter yet.'**
  String get readerMarksEmpty;

  /// No description provided for @readerMarkPage.
  ///
  /// In en, this message translates to:
  /// **'Page {page}'**
  String readerMarkPage(int page);

  /// No description provided for @readerMarkEditNote.
  ///
  /// In en, this message translates to:
  /// **'Edit note'**
  String get readerMarkEditNote;

  /// No description provided for @readerMarkRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove mark'**
  String get readerMarkRemove;

  /// No description provided for @readerMarkNoteOnPage.
  ///
  /// In en, this message translates to:
  /// **'Note on page {page}'**
  String readerMarkNoteOnPage(int page);

  /// No description provided for @readerBookmarkPage.
  ///
  /// In en, this message translates to:
  /// **'Bookmark page'**
  String get readerBookmarkPage;

  /// No description provided for @readerRemovePageBookmark.
  ///
  /// In en, this message translates to:
  /// **'Remove page bookmark'**
  String get readerRemovePageBookmark;

  /// No description provided for @readerMarkNoteTitle.
  ///
  /// In en, this message translates to:
  /// **'Note · page {page}'**
  String readerMarkNoteTitle(int page);

  /// No description provided for @readerMarkNoteHint.
  ///
  /// In en, this message translates to:
  /// **'Write a note for this page'**
  String get readerMarkNoteHint;

  /// No description provided for @onboardingReplay.
  ///
  /// In en, this message translates to:
  /// **'Replay onboarding'**
  String get onboardingReplay;

  /// No description provided for @onboardingYouAreSignedIn.
  ///
  /// In en, this message translates to:
  /// **'You are signed in'**
  String get onboardingYouAreSignedIn;

  /// No description provided for @onboardingContinueWithoutAccount.
  ///
  /// In en, this message translates to:
  /// **'Continue without account'**
  String get onboardingContinueWithoutAccount;

  /// No description provided for @onboardingContinueWithoutAccountBody.
  ///
  /// In en, this message translates to:
  /// **'Your data will only be stored on this phone. An account syncs My List and history across devices.'**
  String get onboardingContinueWithoutAccountBody;

  /// No description provided for @onboardingMakeItYours.
  ///
  /// In en, this message translates to:
  /// **'Make it yours'**
  String get onboardingMakeItYours;

  /// No description provided for @onboardingPersonalIntro.
  ///
  /// In en, this message translates to:
  /// **'Pick up to {max} genres and Home will keep a rail for them. Already track your list somewhere? Connect that account and bring your own list with you.'**
  String onboardingPersonalIntro(int max);

  /// No description provided for @onboardingPickGenresHint.
  ///
  /// In en, this message translates to:
  /// **'Pick up to {max} genres.'**
  String onboardingPickGenresHint(int max);

  /// No description provided for @onboardingBringYourList.
  ///
  /// In en, this message translates to:
  /// **'Bring your list'**
  String get onboardingBringYourList;

  /// No description provided for @onboardingBringYourListBody.
  ///
  /// In en, this message translates to:
  /// **'Only your own list is read, private entries are skipped, and nothing already in My List is overwritten.'**
  String get onboardingBringYourListBody;

  /// No description provided for @onboardingImportMyList.
  ///
  /// In en, this message translates to:
  /// **'Import my list'**
  String get onboardingImportMyList;

  /// No description provided for @onboardingSkipForNow.
  ///
  /// In en, this message translates to:
  /// **'Skip for now'**
  String get onboardingSkipForNow;

  /// No description provided for @onboardingBlockIncognito.
  ///
  /// In en, this message translates to:
  /// **'Incognito is on, so nothing personal is saved or imported. You can set this up later from Settings.'**
  String get onboardingBlockIncognito;

  /// No description provided for @onboardingBlockIdentityLoading.
  ///
  /// In en, this message translates to:
  /// **'Your profile is still loading, so personal setup is paused for a moment. Continue now and set it up later from Settings.'**
  String get onboardingBlockIdentityLoading;

  /// No description provided for @onboardingBlockNeedsAccount.
  ///
  /// In en, this message translates to:
  /// **'Importing into My List needs a Hutatsu account. Genre picks still work without one.'**
  String get onboardingBlockNeedsAccount;

  /// No description provided for @onboardingImportEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing was imported: the list was empty, or it could not be read. You can try again later.'**
  String get onboardingImportEmpty;

  /// No description provided for @onboardingImportAdded.
  ///
  /// In en, this message translates to:
  /// **'{count} added to My List'**
  String onboardingImportAdded(int count);

  /// No description provided for @onboardingImportAlreadyThere.
  ///
  /// In en, this message translates to:
  /// **'{count} already there'**
  String onboardingImportAlreadyThere(int count);

  /// No description provided for @onboardingImportPrivateSkipped.
  ///
  /// In en, this message translates to:
  /// **'{count} private entries skipped'**
  String onboardingImportPrivateSkipped(int count);

  /// No description provided for @onboardingImportLeftForLater.
  ///
  /// In en, this message translates to:
  /// **'{count} left for a later import (newest first)'**
  String onboardingImportLeftForLater(int count);

  /// No description provided for @onboardingImportFailed.
  ///
  /// In en, this message translates to:
  /// **'{count} failed'**
  String onboardingImportFailed(int count);

  /// No description provided for @onboardingImportStoppedEarly.
  ///
  /// In en, this message translates to:
  /// **'stopped early — nothing else was touched'**
  String get onboardingImportStoppedEarly;

  /// No description provided for @profileTurnOffWhoWatchingTitle.
  ///
  /// In en, this message translates to:
  /// **'Turn off Who\'s watching?'**
  String get profileTurnOffWhoWatchingTitle;

  /// No description provided for @profileTurnOffWhoWatchingBody.
  ///
  /// In en, this message translates to:
  /// **'The app will open straight into the active profile — no PIN at launch. Profile PINs stay on for switching profiles inside the app.'**
  String get profileTurnOffWhoWatchingBody;

  /// No description provided for @profileDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete profile?'**
  String get profileDeleteTitle;

  /// No description provided for @profileDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'Delete {name} and its saved lists and progress from this account?'**
  String profileDeleteBody(String name);

  /// No description provided for @profileRecoveryTitle.
  ///
  /// In en, this message translates to:
  /// **'{name} is on this phone only'**
  String profileRecoveryTitle(String name);

  /// No description provided for @profileRecoveryBody.
  ///
  /// In en, this message translates to:
  /// **'This profile is missing from cloud sync. It may have been created offline or deleted on another device. Restore it only if you want it on all your devices. Its local data is safe either way.'**
  String get profileRecoveryBody;

  /// No description provided for @profileDontAskAgain.
  ///
  /// In en, this message translates to:
  /// **'Don’t ask again'**
  String get profileDontAskAgain;

  /// No description provided for @profileRestoreToCloud.
  ///
  /// In en, this message translates to:
  /// **'Restore to cloud'**
  String get profileRestoreToCloud;

  /// No description provided for @profileRestoreFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not restore profile. Try again later.'**
  String get profileRestoreFailed;

  /// No description provided for @profileWhoWatching.
  ///
  /// In en, this message translates to:
  /// **'Who\'s watching?'**
  String get profileWhoWatching;

  /// No description provided for @profilePickUpLeftOff.
  ///
  /// In en, this message translates to:
  /// **'Pick up where you left off.'**
  String get profilePickUpLeftOff;

  /// No description provided for @profileReadyNextWatch.
  ///
  /// In en, this message translates to:
  /// **'Ready for the next watch, {name}?'**
  String profileReadyNextWatch(String name);

  /// No description provided for @profileChooseWhoWatching.
  ///
  /// In en, this message translates to:
  /// **'Choose who is watching. Each profile keeps its own list and progress.'**
  String get profileChooseWhoWatching;

  /// No description provided for @profileAskWhoOnLaunch.
  ///
  /// In en, this message translates to:
  /// **'Ask who is watching on launch'**
  String get profileAskWhoOnLaunch;

  /// No description provided for @profileAskWhoOnLaunchSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Off opens straight into the active profile, even if it has a PIN.'**
  String get profileAskWhoOnLaunchSubtitle;

  /// No description provided for @profileAskOnLaunch.
  ///
  /// In en, this message translates to:
  /// **'Ask on launch'**
  String get profileAskOnLaunch;

  /// No description provided for @profileAskOnLaunchSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Show the profile picker when the app opens.'**
  String get profileAskOnLaunchSubtitle;

  /// No description provided for @profileCreateAnother.
  ///
  /// In en, this message translates to:
  /// **'Create another profile on this account'**
  String get profileCreateAnother;

  /// No description provided for @profileMaxReachedCount.
  ///
  /// In en, this message translates to:
  /// **'Maximum {max} profiles reached'**
  String profileMaxReachedCount(int max);

  /// No description provided for @profileMaxReached.
  ///
  /// In en, this message translates to:
  /// **'Maximum profiles reached'**
  String get profileMaxReached;

  /// No description provided for @profileManageProfiles.
  ///
  /// In en, this message translates to:
  /// **'Manage profiles'**
  String get profileManageProfiles;

  /// No description provided for @profileOtherProfiles.
  ///
  /// In en, this message translates to:
  /// **'Other profiles'**
  String get profileOtherProfiles;

  /// No description provided for @profileCurrentProfile.
  ///
  /// In en, this message translates to:
  /// **'Current profile'**
  String get profileCurrentProfile;

  /// No description provided for @profileSwitchProfileAction.
  ///
  /// In en, this message translates to:
  /// **'Switch profile'**
  String get profileSwitchProfileAction;

  /// No description provided for @profileRecover.
  ///
  /// In en, this message translates to:
  /// **'Recover {name}'**
  String profileRecover(String name);

  /// No description provided for @profileAvailableDeviceOnly.
  ///
  /// In en, this message translates to:
  /// **'Available on this device only'**
  String get profileAvailableDeviceOnly;

  /// No description provided for @profileLockedProfile.
  ///
  /// In en, this message translates to:
  /// **'Locked profile'**
  String get profileLockedProfile;

  /// No description provided for @profileSelectProfile.
  ///
  /// In en, this message translates to:
  /// **'Select profile {name}'**
  String profileSelectProfile(String name);

  /// No description provided for @profileEditNamed.
  ///
  /// In en, this message translates to:
  /// **'Edit {name}'**
  String profileEditNamed(String name);

  /// No description provided for @profileDeleteNamed.
  ///
  /// In en, this message translates to:
  /// **'Delete {name}'**
  String profileDeleteNamed(String name);

  /// No description provided for @profileDefaultProfile.
  ///
  /// In en, this message translates to:
  /// **'Default profile'**
  String get profileDefaultProfile;

  /// No description provided for @profileLockSaveRecoveryCode.
  ///
  /// In en, this message translates to:
  /// **'Save your recovery code'**
  String get profileLockSaveRecoveryCode;

  /// No description provided for @profileLockRecoveryCodePrivateBody.
  ///
  /// In en, this message translates to:
  /// **'Keep this code private. You will need it if you forget this profile’s PIN. Changing the PIN replaces this code.'**
  String get profileLockRecoveryCodePrivateBody;

  /// No description provided for @profileLockSavedIt.
  ///
  /// In en, this message translates to:
  /// **'I saved it'**
  String get profileLockSavedIt;

  /// No description provided for @profileLockDigitsEntered.
  ///
  /// In en, this message translates to:
  /// **'{count} digits entered'**
  String profileLockDigitsEntered(int count);

  /// No description provided for @profileLockBackspace.
  ///
  /// In en, this message translates to:
  /// **'Backspace'**
  String get profileLockBackspace;

  /// No description provided for @profileLockEnter46DigitPin.
  ///
  /// In en, this message translates to:
  /// **'Enter a 4 or 6 digit PIN.'**
  String get profileLockEnter46DigitPin;

  /// No description provided for @profileLockPreviousPinBody.
  ///
  /// In en, this message translates to:
  /// **'If this device used a different PIN before sync, enter that previous PIN too.'**
  String get profileLockPreviousPinBody;

  /// No description provided for @profileLockPreviousPinHint.
  ///
  /// In en, this message translates to:
  /// **'Previous PIN on this device'**
  String get profileLockPreviousPinHint;

  /// No description provided for @profileLockForgotPin.
  ///
  /// In en, this message translates to:
  /// **'Forgot PIN?'**
  String get profileLockForgotPin;

  /// No description provided for @profileLockEnterCurrentPin.
  ///
  /// In en, this message translates to:
  /// **'Enter your current PIN.'**
  String get profileLockEnterCurrentPin;

  /// No description provided for @profileLockEnterAllDigits.
  ///
  /// In en, this message translates to:
  /// **'Enter all {length} digits.'**
  String profileLockEnterAllDigits(int length);

  /// No description provided for @profileLockChoose46DigitPin.
  ///
  /// In en, this message translates to:
  /// **'Choose a 4 or 6 digit PIN.'**
  String get profileLockChoose46DigitPin;

  /// No description provided for @profileLockRemoveTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove profile lock'**
  String get profileLockRemoveTitle;

  /// No description provided for @profileLockEnableFingerprint.
  ///
  /// In en, this message translates to:
  /// **'Enable fingerprint'**
  String get profileLockEnableFingerprint;

  /// No description provided for @profileLockCurrentPin.
  ///
  /// In en, this message translates to:
  /// **'Current PIN'**
  String get profileLockCurrentPin;

  /// No description provided for @profileLockEnterNewPin.
  ///
  /// In en, this message translates to:
  /// **'Enter a new PIN'**
  String get profileLockEnterNewPin;

  /// No description provided for @profileLockChooseNew46DigitPin.
  ///
  /// In en, this message translates to:
  /// **'Choose a new 4 or 6 digit PIN'**
  String get profileLockChooseNew46DigitPin;

  /// No description provided for @profileLockUseFingerprintOnPhone.
  ///
  /// In en, this message translates to:
  /// **'Use fingerprint on this phone'**
  String get profileLockUseFingerprintOnPhone;

  /// No description provided for @profileLockFingerprintBody.
  ///
  /// In en, this message translates to:
  /// **'Your PIN still works. Other devices keep their own setting.'**
  String get profileLockFingerprintBody;

  /// No description provided for @profileLockChoosePinLength.
  ///
  /// In en, this message translates to:
  /// **'Choose your PIN length'**
  String get profileLockChoosePinLength;

  /// No description provided for @profileLockDigitsCount.
  ///
  /// In en, this message translates to:
  /// **'{length} digits'**
  String profileLockDigitsCount(int length);

  /// No description provided for @profileLockUseKeypad.
  ///
  /// In en, this message translates to:
  /// **'Use PIN keypad'**
  String get profileLockUseKeypad;

  /// No description provided for @profileLockUseLegacyPin.
  ///
  /// In en, this message translates to:
  /// **'Use legacy PIN'**
  String get profileLockUseLegacyPin;

  /// No description provided for @profileLockEditCurrentPin.
  ///
  /// In en, this message translates to:
  /// **'Edit current PIN'**
  String get profileLockEditCurrentPin;

  /// No description provided for @profileLockChangePinLength.
  ///
  /// In en, this message translates to:
  /// **'Change PIN length'**
  String get profileLockChangePinLength;

  /// No description provided for @profileLockRecoverTitle.
  ///
  /// In en, this message translates to:
  /// **'Recover profile PIN'**
  String get profileLockRecoverTitle;

  /// No description provided for @profileLockRecoverBody.
  ///
  /// In en, this message translates to:
  /// **'Use the private recovery code saved when this profile’s PIN was set.'**
  String get profileLockRecoverBody;

  /// No description provided for @profileLockRecoveryCodeHint.
  ///
  /// In en, this message translates to:
  /// **'Recovery code'**
  String get profileLockRecoveryCodeHint;

  /// No description provided for @profileLockNewPinHint.
  ///
  /// In en, this message translates to:
  /// **'New PIN (4 or 6 digits)'**
  String get profileLockNewPinHint;

  /// No description provided for @profileLockResetPin.
  ///
  /// In en, this message translates to:
  /// **'Reset PIN'**
  String get profileLockResetPin;

  /// No description provided for @accountExportTitle.
  ///
  /// In en, this message translates to:
  /// **'Export my data'**
  String get accountExportTitle;

  /// No description provided for @accountExportBody.
  ///
  /// In en, this message translates to:
  /// **'Creates a JSON file with your account, profiles, library, history, settings and notifications. Passwords, tokens and secrets are never included. Source configuration is left out because it can contain credentials — use Backup & Restore for that.'**
  String get accountExportBody;

  /// No description provided for @accountExportUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Export is not available right now. Nothing was exported.'**
  String get accountExportUnavailable;

  /// No description provided for @accountExportShareSubject.
  ///
  /// In en, this message translates to:
  /// **'Hutatsu data export'**
  String get accountExportShareSubject;

  /// No description provided for @accountExportShareFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not share the export file.'**
  String get accountExportShareFailed;

  /// No description provided for @accountDeleted.
  ///
  /// In en, this message translates to:
  /// **'Your account has been deleted.'**
  String get accountDeleted;

  /// No description provided for @accountDeleteReauthFailed.
  ///
  /// In en, this message translates to:
  /// **'Re-authentication failed. Your account was not deleted.'**
  String get accountDeleteReauthFailed;

  /// No description provided for @accountDeleteServerUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Account deletion is not available on the server yet. Your account was not deleted.'**
  String get accountDeleteServerUnavailable;

  /// No description provided for @accountDeleteServerFailed.
  ///
  /// In en, this message translates to:
  /// **'The server could not delete your account. It was not deleted — please try again later.'**
  String get accountDeleteServerFailed;

  /// No description provided for @accountDeleteMfaUnknown.
  ///
  /// In en, this message translates to:
  /// **'Could not check two-factor status. Your account was not deleted.'**
  String get accountDeleteMfaUnknown;

  /// No description provided for @accountDeleteUnavailableProfile.
  ///
  /// In en, this message translates to:
  /// **'Deletion is not available in this profile or mode. Your account was not deleted.'**
  String get accountDeleteUnavailableProfile;

  /// No description provided for @accountDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get accountDeleteTitle;

  /// No description provided for @accountDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'This permanently deletes your Hutatsu account ({email}), all profiles, library, history and cloud data, and removes this account from this device. This cannot be undone. Export your data first if you want a copy.'**
  String accountDeleteBody(String email);

  /// No description provided for @accountDeleteTypeEmail.
  ///
  /// In en, this message translates to:
  /// **'Type your email to confirm'**
  String get accountDeleteTypeEmail;

  /// No description provided for @accountDeleteTwoFactorCode.
  ///
  /// In en, this message translates to:
  /// **'Two-factor code'**
  String get accountDeleteTwoFactorCode;

  /// No description provided for @accountDeleteMfaUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Could not check two-factor status, so deletion is unavailable right now. Your account was not deleted.'**
  String get accountDeleteMfaUnavailable;

  /// No description provided for @accountDeleting.
  ///
  /// In en, this message translates to:
  /// **'Deleting…'**
  String get accountDeleting;

  /// No description provided for @accountDeleteMyAccount.
  ///
  /// In en, this message translates to:
  /// **'Delete my account'**
  String get accountDeleteMyAccount;

  /// No description provided for @modePresetCinema.
  ///
  /// In en, this message translates to:
  /// **'Cinema'**
  String get modePresetCinema;

  /// No description provided for @modePresetSaver.
  ///
  /// In en, this message translates to:
  /// **'Saver'**
  String get modePresetSaver;

  /// No description provided for @modePresetLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get modePresetLight;

  /// No description provided for @modePresetApplyTitle.
  ///
  /// In en, this message translates to:
  /// **'Mode {name}'**
  String modePresetApplyTitle(String name);

  /// No description provided for @modePresetApplyBody.
  ///
  /// In en, this message translates to:
  /// **'Apply this preset to playback quality, autoplay, trailer and seek settings? Individual rows can still be changed afterwards.'**
  String get modePresetApplyBody;

  /// No description provided for @modePresetApplied.
  ///
  /// In en, this message translates to:
  /// **'Mode {name} applied'**
  String modePresetApplied(String name);

  /// No description provided for @modePresetLocked.
  ///
  /// In en, this message translates to:
  /// **'Mode preset is locked for this profile'**
  String get modePresetLocked;

  /// No description provided for @modePresetIncognito.
  ///
  /// In en, this message translates to:
  /// **'Presets are not saved in incognito.'**
  String get modePresetIncognito;

  /// No description provided for @modePresetSomeLocked.
  ///
  /// In en, this message translates to:
  /// **'Some presets are locked for this profile.'**
  String get modePresetSomeLocked;

  /// No description provided for @settingsResetSection.
  ///
  /// In en, this message translates to:
  /// **'Reset this section'**
  String get settingsResetSection;

  /// No description provided for @settingsResetSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset this section?'**
  String get settingsResetSectionTitle;

  /// No description provided for @settingsResetSectionDone.
  ///
  /// In en, this message translates to:
  /// **'Section reset to defaults'**
  String get settingsResetSectionDone;

  /// No description provided for @settingsResetSectionLocked.
  ///
  /// In en, this message translates to:
  /// **'Reset is locked for this profile'**
  String get settingsResetSectionLocked;

  /// No description provided for @settingsPluginsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Declarative plugins for player, reader and more'**
  String get settingsPluginsSubtitle;

  /// No description provided for @settingsSourceSetupWizard.
  ///
  /// In en, this message translates to:
  /// **'Source setup wizard'**
  String get settingsSourceSetupWizard;

  /// No description provided for @settingsSourceSetupWizardSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Install extensions, check health, fallback order'**
  String get settingsSourceSetupWizardSubtitle;

  /// No description provided for @settingsSourceHealthDashboard.
  ///
  /// In en, this message translates to:
  /// **'Source health dashboard'**
  String get settingsSourceHealthDashboard;

  /// No description provided for @settingsSourceHealthDashboardSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Status, latency and last time each source worked'**
  String get settingsSourceHealthDashboardSubtitle;

  /// No description provided for @settingsSourceCatalogue.
  ///
  /// In en, this message translates to:
  /// **'Source Catalogue'**
  String get settingsSourceCatalogue;

  /// No description provided for @hutatsuAccount.
  ///
  /// In en, this message translates to:
  /// **'Hutatsu account'**
  String get hutatsuAccount;

  /// No description provided for @accountSyncCollectionsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Choose what syncs, or delete it from the server'**
  String get accountSyncCollectionsSubtitle;

  /// No description provided for @accountPairTvSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Sign a TV into this account with a code'**
  String get accountPairTvSubtitle;

  /// No description provided for @accountExportSubtitle.
  ///
  /// In en, this message translates to:
  /// **'JSON copy of your account data, no secrets'**
  String get accountExportSubtitle;

  /// No description provided for @accountDeleteSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Permanently delete account and cloud data'**
  String get accountDeleteSubtitle;

  /// No description provided for @sourcePriorityDeadReason.
  ///
  /// In en, this message translates to:
  /// **'hasn\'t worked recently'**
  String get sourcePriorityDeadReason;

  /// No description provided for @sourcePriorityPlayedTimes.
  ///
  /// In en, this message translates to:
  /// **'played {count} times'**
  String sourcePriorityPlayedTimes(int count);

  /// No description provided for @sourcePrioritySlow.
  ///
  /// In en, this message translates to:
  /// **'slow'**
  String get sourcePrioritySlow;

  /// No description provided for @sourcePriorityMoveFootnote.
  ///
  /// In en, this message translates to:
  /// **'Move a source to keep it where you put it. Everything else is sorted by what has actually worked for you. A title pinned from its own Detail screen ignores this list.'**
  String get sourcePriorityMoveFootnote;

  /// No description provided for @sourcePriorityDragFootnote.
  ///
  /// In en, this message translates to:
  /// **'Drag a source to keep it where you put it. Everything else is sorted by what has actually worked for you. A title pinned from its own Detail screen ignores this list.'**
  String get sourcePriorityDragFootnote;

  /// No description provided for @sourcePriorityTryTopPrefix.
  ///
  /// In en, this message translates to:
  /// **'Try the top '**
  String get sourcePriorityTryTopPrefix;

  /// No description provided for @sourcePrioritySourceSingular.
  ///
  /// In en, this message translates to:
  /// **' source'**
  String get sourcePrioritySourceSingular;

  /// No description provided for @sourcePrioritySourcePlural.
  ///
  /// In en, this message translates to:
  /// **' sources'**
  String get sourcePrioritySourcePlural;

  /// No description provided for @sourcePriorityTryFewer.
  ///
  /// In en, this message translates to:
  /// **'Try fewer sources'**
  String get sourcePriorityTryFewer;

  /// No description provided for @sourcePriorityTryMore.
  ///
  /// In en, this message translates to:
  /// **'Try more sources'**
  String get sourcePriorityTryMore;

  /// No description provided for @sourcePriorityAutoResolveNote.
  ///
  /// In en, this message translates to:
  /// **'Auto Resolve tries them in order and stops at the first one that has the title. Fewer means Play starts sooner when nothing has it.'**
  String get sourcePriorityAutoResolveNote;

  /// No description provided for @sourcePriorityUnpinAll.
  ///
  /// In en, this message translates to:
  /// **'Unpin all'**
  String get sourcePriorityUnpinAll;

  /// No description provided for @sourcePriorityNoSources.
  ///
  /// In en, this message translates to:
  /// **'No sources installed'**
  String get sourcePriorityNoSources;

  /// No description provided for @sourcePriorityStopsHereMove.
  ///
  /// In en, this message translates to:
  /// **'Auto Resolve stops here · move one up to use it'**
  String get sourcePriorityStopsHereMove;

  /// No description provided for @sourcePriorityStopsHereDrag.
  ///
  /// In en, this message translates to:
  /// **'Auto Resolve stops here · drag one up to use it'**
  String get sourcePriorityStopsHereDrag;

  /// No description provided for @sourcePriorityMoveUp.
  ///
  /// In en, this message translates to:
  /// **'Move {name} up'**
  String sourcePriorityMoveUp(String name);

  /// No description provided for @sourcePriorityMoveDown.
  ///
  /// In en, this message translates to:
  /// **'Move {name} down'**
  String sourcePriorityMoveDown(String name);

  /// No description provided for @authVerificationMisconfigured.
  ///
  /// In en, this message translates to:
  /// **'Sign-in verification is not configured correctly'**
  String get authVerificationMisconfigured;

  /// No description provided for @authLoadSignInOptionsFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load sign-in options. Check your connection and try again.'**
  String get authLoadSignInOptionsFailed;

  /// No description provided for @authCheckEmailConfirm.
  ///
  /// In en, this message translates to:
  /// **'Check your email to confirm your account, then sign in.'**
  String get authCheckEmailConfirm;

  /// No description provided for @authTooManyResetEmails.
  ///
  /// In en, this message translates to:
  /// **'Too many reset emails. Please try again later.'**
  String get authTooManyResetEmails;

  /// No description provided for @authResetEmailFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not send the reset email'**
  String get authResetEmailFailed;

  /// No description provided for @authConfirmEmailFirst.
  ///
  /// In en, this message translates to:
  /// **'Please confirm your email first, then sign in.'**
  String get authConfirmEmailFirst;

  /// No description provided for @authReconnectNewServer.
  ///
  /// In en, this message translates to:
  /// **'Could not sign in. If this is your first time on the new server, create your account again.'**
  String get authReconnectNewServer;

  /// No description provided for @authAccountMayExist.
  ///
  /// In en, this message translates to:
  /// **'An account with this email may already exist. Try signing in.'**
  String get authAccountMayExist;

  /// No description provided for @authChooseStrongerPassword.
  ///
  /// In en, this message translates to:
  /// **'Choose a stronger password.'**
  String get authChooseStrongerPassword;

  /// No description provided for @settingsWatchTracking.
  ///
  /// In en, this message translates to:
  /// **'Watch tracking'**
  String get settingsWatchTracking;

  /// No description provided for @settingsActivitySharing.
  ///
  /// In en, this message translates to:
  /// **'Activity sharing'**
  String get settingsActivitySharing;

  /// No description provided for @settingsDiscordPresenceSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Show what you’re watching on Discord'**
  String get settingsDiscordPresenceSubtitle;

  /// No description provided for @contentWarningsTitle.
  ///
  /// In en, this message translates to:
  /// **'Content warnings'**
  String get contentWarningsTitle;

  /// No description provided for @contentWarningsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'A short card (violence, profanity…) when a movie or show starts. Asks a free community site, using only the title’s IMDb id'**
  String get contentWarningsSubtitle;

  /// No description provided for @watchPartyPresenceSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Show me as watching in watch parties (off by default)'**
  String get watchPartyPresenceSubtitle;

  /// No description provided for @discordLoginIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Could not complete Discord login. Please try again.'**
  String get discordLoginIncomplete;

  /// No description provided for @discordLoginFailed.
  ///
  /// In en, this message translates to:
  /// **'Discord login failed'**
  String get discordLoginFailed;

  /// No description provided for @trackerAutoSyncBlurb.
  ///
  /// In en, this message translates to:
  /// **'When you start an anime it’s marked Watching, each episode you finish updates the count, and a status you set on a title is pushed to {name}. Anime only.'**
  String trackerAutoSyncBlurb(String name);

  /// No description provided for @authGifTooLarge.
  ///
  /// In en, this message translates to:
  /// **'This GIF is too large to optimize safely. Try a smaller file.'**
  String get authGifTooLarge;

  /// No description provided for @authGifReadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not read that GIF file.'**
  String get authGifReadFailed;

  /// No description provided for @readerLeftToRight.
  ///
  /// In en, this message translates to:
  /// **'Left to right'**
  String get readerLeftToRight;

  /// No description provided for @readerRightToLeft.
  ///
  /// In en, this message translates to:
  /// **'Right to left'**
  String get readerRightToLeft;

  /// No description provided for @readerFitContain.
  ///
  /// In en, this message translates to:
  /// **'Contain'**
  String get readerFitContain;

  /// No description provided for @readerFitWidth.
  ///
  /// In en, this message translates to:
  /// **'Width'**
  String get readerFitWidth;

  /// No description provided for @readerFitHeight.
  ///
  /// In en, this message translates to:
  /// **'Height'**
  String get readerFitHeight;

  /// No description provided for @readerFitOriginal.
  ///
  /// In en, this message translates to:
  /// **'Original'**
  String get readerFitOriginal;

  /// No description provided for @readerFitSmart.
  ///
  /// In en, this message translates to:
  /// **'Smart'**
  String get readerFitSmart;

  /// No description provided for @readerColorBlack.
  ///
  /// In en, this message translates to:
  /// **'Black'**
  String get readerColorBlack;

  /// No description provided for @readerColorWhite.
  ///
  /// In en, this message translates to:
  /// **'White'**
  String get readerColorWhite;

  /// No description provided for @readerColorGray.
  ///
  /// In en, this message translates to:
  /// **'Gray'**
  String get readerColorGray;

  /// No description provided for @readerColorSepia.
  ///
  /// In en, this message translates to:
  /// **'Sepia'**
  String get readerColorSepia;

  /// No description provided for @readerColorDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get readerColorDark;

  /// No description provided for @readerColorPaper.
  ///
  /// In en, this message translates to:
  /// **'Paper'**
  String get readerColorPaper;

  /// No description provided for @readerFilterGrayscale.
  ///
  /// In en, this message translates to:
  /// **'Grayscale'**
  String get readerFilterGrayscale;

  /// No description provided for @readerFilterInvert.
  ///
  /// In en, this message translates to:
  /// **'Invert'**
  String get readerFilterInvert;

  /// No description provided for @readerLandscape.
  ///
  /// In en, this message translates to:
  /// **'Landscape'**
  String get readerLandscape;

  /// No description provided for @readerFontSerif.
  ///
  /// In en, this message translates to:
  /// **'Serif'**
  String get readerFontSerif;

  /// No description provided for @authPhotoFromGallery.
  ///
  /// In en, this message translates to:
  /// **'Photo from gallery'**
  String get authPhotoFromGallery;

  /// No description provided for @authAnimatedGifFile.
  ///
  /// In en, this message translates to:
  /// **'Animated GIF file'**
  String get authAnimatedGifFile;

  /// No description provided for @authAlreadyHaveAccount.
  ///
  /// In en, this message translates to:
  /// **'Already have an account?'**
  String get authAlreadyHaveAccount;

  /// No description provided for @authCouldNotRestoreNames.
  ///
  /// In en, this message translates to:
  /// **'Could not restore both names. Check your connection.'**
  String get authCouldNotRestoreNames;

  /// No description provided for @authCouldNotOpenProviderSignIn.
  ///
  /// In en, this message translates to:
  /// **'Could not open {provider} sign-in. Check your connection and try again.'**
  String authCouldNotOpenProviderSignIn(String provider);

  /// No description provided for @authCouldNotLoadOtherSignIn.
  ///
  /// In en, this message translates to:
  /// **'Could not load other sign-in options.'**
  String get authCouldNotLoadOtherSignIn;

  /// No description provided for @authOrContinueWith.
  ///
  /// In en, this message translates to:
  /// **'or continue with'**
  String get authOrContinueWith;

  /// No description provided for @authLibraryBackupIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Library backup incomplete. Please try again.'**
  String get authLibraryBackupIncomplete;

  /// No description provided for @authLibrarySyncIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Library sync incomplete. Please try again.'**
  String get authLibrarySyncIncomplete;

  /// No description provided for @authSessionExpiredReconnect.
  ///
  /// In en, this message translates to:
  /// **'Your session expired. Enter your password to reconnect {account} and sync your library.'**
  String authSessionExpiredReconnect(String account);

  /// No description provided for @authConnectionReady.
  ///
  /// In en, this message translates to:
  /// **'Connection ready'**
  String get authConnectionReady;

  /// No description provided for @authCheckingConnection.
  ///
  /// In en, this message translates to:
  /// **'Checking connection'**
  String get authCheckingConnection;

  /// No description provided for @authAllSetWelcomeBack.
  ///
  /// In en, this message translates to:
  /// **'All set. Welcome back!'**
  String get authAllSetWelcomeBack;

  /// No description provided for @authCouldntFinishConnecting.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t finish connecting'**
  String get authCouldntFinishConnecting;

  /// No description provided for @authGettingThingsReady.
  ///
  /// In en, this message translates to:
  /// **'Getting things ready…'**
  String get authGettingThingsReady;

  /// No description provided for @authSavedDataStillHere.
  ///
  /// In en, this message translates to:
  /// **'Your saved data is still here. Try again when you’re online.'**
  String get authSavedDataStillHere;

  /// No description provided for @authAccountListsStay.
  ///
  /// In en, this message translates to:
  /// **'Your account and lists stay with you.'**
  String get authAccountListsStay;

  /// No description provided for @authTrackerConnectStartFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t start. Try again.'**
  String get authTrackerConnectStartFailed;

  /// No description provided for @authTrackerConnectReadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t read the tracker. Try again.'**
  String get authTrackerConnectReadFailed;

  /// No description provided for @authCompleteSignInFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t complete sign-in. Get a new code and try again.'**
  String get authCompleteSignInFailed;

  /// No description provided for @foreignImportUnavailableNoProfile.
  ///
  /// In en, this message translates to:
  /// **'Unavailable until a profile is loaded; guest profiles cannot import'**
  String get foreignImportUnavailableNoProfile;

  /// No description provided for @foreignImportUnavailableIncognito.
  ///
  /// In en, this message translates to:
  /// **'Unavailable while incognito is on'**
  String get foreignImportUnavailableIncognito;

  /// No description provided for @foreignImportSubtitleKidsBlocked.
  ///
  /// In en, this message translates to:
  /// **'Preview first; adult or unrated entries stay blocked on Kids profiles'**
  String get foreignImportSubtitleKidsBlocked;

  /// No description provided for @foreignImportSubtitleToggleOff.
  ///
  /// In en, this message translates to:
  /// **'Preview first; adult or unrated entries stay blocked until an 18+ toggle is on in Privacy'**
  String get foreignImportSubtitleToggleOff;

  /// No description provided for @foreignImportSubtitleToggleOn.
  ///
  /// In en, this message translates to:
  /// **'Preview first; adult entries can be added because an 18+ toggle is on'**
  String get foreignImportSubtitleToggleOn;

  /// No description provided for @backupFileTooLargeToImport.
  ///
  /// In en, this message translates to:
  /// **'That file is too large to import.'**
  String get backupFileTooLargeToImport;

  /// No description provided for @backupCouldNotReadThatFile.
  ///
  /// In en, this message translates to:
  /// **'Could not read that file.'**
  String get backupCouldNotReadThatFile;

  /// No description provided for @importFromAnotherAppQuestion.
  ///
  /// In en, this message translates to:
  /// **'Import from another app?'**
  String get importFromAnotherAppQuestion;

  /// No description provided for @importFromAnotherApp.
  ///
  /// In en, this message translates to:
  /// **'Import from another app'**
  String get importFromAnotherApp;

  /// No description provided for @addEntriesLabel.
  ///
  /// In en, this message translates to:
  /// **'Add entries'**
  String get addEntriesLabel;

  /// No description provided for @foreignImportPreviewCounts.
  ///
  /// In en, this message translates to:
  /// **'{entries} entries ready to add.\n{duplicates} duplicates, {invalid} invalid, {unsupported} unsupported catalog, {blocked} blocked by profile gate of {total} seen.'**
  String foreignImportPreviewCounts(
    int entries,
    int duplicates,
    int invalid,
    int unsupported,
    int blocked,
    int total,
  );

  /// No description provided for @backupProfileChangedPreviewAgain.
  ///
  /// In en, this message translates to:
  /// **'Profile changed; preview the file again.'**
  String get backupProfileChangedPreviewAgain;

  /// No description provided for @importWasNotApplied.
  ///
  /// In en, this message translates to:
  /// **'Import was not applied.'**
  String get importWasNotApplied;

  /// No description provided for @foreignImportAddedReport.
  ///
  /// In en, this message translates to:
  /// **'Added {added}, already present {alreadyPresent}, blocked {blocked}.'**
  String foreignImportAddedReport(int added, int alreadyPresent, int blocked);

  /// No description provided for @restoreStremioAddonsFailed.
  ///
  /// In en, this message translates to:
  /// **'Stremio addons could not be restored. Current addons were kept.'**
  String get restoreStremioAddonsFailed;

  /// No description provided for @restoreSourcesLockedFailed.
  ///
  /// In en, this message translates to:
  /// **'This profile uses the main profile\'s sources.'**
  String get restoreSourcesLockedFailed;

  /// No description provided for @restoreSubscribedShowFailed.
  ///
  /// In en, this message translates to:
  /// **'A subscribed show'**
  String get restoreSubscribedShowFailed;

  /// No description provided for @restoreDeletedNotificationFailed.
  ///
  /// In en, this message translates to:
  /// **'A deleted notification'**
  String get restoreDeletedNotificationFailed;

  /// No description provided for @restoreNotificationFailed.
  ///
  /// In en, this message translates to:
  /// **'A notification'**
  String get restoreNotificationFailed;

  /// No description provided for @restoreProfileSourceListsFailed.
  ///
  /// In en, this message translates to:
  /// **'Profile source lists'**
  String get restoreProfileSourceListsFailed;

  /// No description provided for @restoreSourceReposFailed.
  ///
  /// In en, this message translates to:
  /// **'{name} repos'**
  String restoreSourceReposFailed(String name);

  /// No description provided for @restoreSourceRepoFailed.
  ///
  /// In en, this message translates to:
  /// **'{name} repo: {detail}'**
  String restoreSourceRepoFailed(String name, String detail);

  /// No description provided for @restoreProviderRepoFailed.
  ///
  /// In en, this message translates to:
  /// **'Provider repo: {detail}'**
  String restoreProviderRepoFailed(String detail);

  /// No description provided for @restoreSourceRepositoryFailed.
  ///
  /// In en, this message translates to:
  /// **'{name} repository: {detail}'**
  String restoreSourceRepositoryFailed(String name, String detail);

  /// No description provided for @restoreSourceExtensionFailed.
  ///
  /// In en, this message translates to:
  /// **'{name} extension: {detail}'**
  String restoreSourceExtensionFailed(String name, String detail);

  /// No description provided for @restoreSourceScraperFailed.
  ///
  /// In en, this message translates to:
  /// **'{name} scraper: {detail}'**
  String restoreSourceScraperFailed(String name, String detail);

  /// No description provided for @restoreSourceExtensionUnclaimedFailed.
  ///
  /// In en, this message translates to:
  /// **'{name} extension: {detail} (profile has not claimed this repository)'**
  String restoreSourceExtensionUnclaimedFailed(String name, String detail);

  /// No description provided for @restoreSourcePluginFailed.
  ///
  /// In en, this message translates to:
  /// **'{name} plugin: {detail}'**
  String restoreSourcePluginFailed(String name, String detail);

  /// No description provided for @restoreSourceItemFailed.
  ///
  /// In en, this message translates to:
  /// **'{name} source: {detail}'**
  String restoreSourceItemFailed(String name, String detail);

  /// No description provided for @restoreNovelSourceFailed.
  ///
  /// In en, this message translates to:
  /// **'Novel source: {detail}'**
  String restoreNovelSourceFailed(String detail);

  /// No description provided for @restoreProviderFailed.
  ///
  /// In en, this message translates to:
  /// **'Provider: {detail}'**
  String restoreProviderFailed(String detail);

  /// No description provided for @restoreSmartCollectionsRefused.
  ///
  /// In en, this message translates to:
  /// **'Smart collections: {imported} restored, {refused} refused (another profile, corrupt, or over the limit).'**
  String restoreSmartCollectionsRefused(int imported, int refused);

  /// No description provided for @stremioInstallInvalidUrl.
  ///
  /// In en, this message translates to:
  /// **'invalid addon URL'**
  String get stremioInstallInvalidUrl;

  /// No description provided for @stremioInstallUrlScheme.
  ///
  /// In en, this message translates to:
  /// **'addon URL must start with http:// or https://'**
  String get stremioInstallUrlScheme;

  /// No description provided for @stremioInstallAlreadyInstalled.
  ///
  /// In en, this message translates to:
  /// **'addon is already installed'**
  String get stremioInstallAlreadyInstalled;

  /// No description provided for @stremioInstallCatalogueUnavailable.
  ///
  /// In en, this message translates to:
  /// **'catalogue is unavailable'**
  String get stremioInstallCatalogueUnavailable;

  /// No description provided for @stremioInstallManifestIdentityChanged.
  ///
  /// In en, this message translates to:
  /// **'This addon now reports a different identity. Reconfigure or remove it in Sources.'**
  String get stremioInstallManifestIdentityChanged;

  /// No description provided for @stremioInstallManifestRefreshFailed.
  ///
  /// In en, this message translates to:
  /// **'This addon manifest could not be refreshed.'**
  String get stremioInstallManifestRefreshFailed;

  /// No description provided for @stremioInstallAddonNotInstalled.
  ///
  /// In en, this message translates to:
  /// **'addon is not installed'**
  String get stremioInstallAddonNotInstalled;

  /// No description provided for @stremioInstallAddonUrlUnavailable.
  ///
  /// In en, this message translates to:
  /// **'addon URL is unavailable'**
  String get stremioInstallAddonUrlUnavailable;

  /// No description provided for @stremioInstallSecureStorageUnavailable.
  ///
  /// In en, this message translates to:
  /// **'secure storage is unavailable'**
  String get stremioInstallSecureStorageUnavailable;

  /// No description provided for @stremioInstallAddonNoLongerAvailable.
  ///
  /// In en, this message translates to:
  /// **'Addon is no longer available'**
  String get stremioInstallAddonNoLongerAvailable;

  /// No description provided for @stremioInstallCatalogueNoLongerAvailable.
  ///
  /// In en, this message translates to:
  /// **'Catalogue is no longer available'**
  String get stremioInstallCatalogueNoLongerAvailable;

  /// No description provided for @stremioInstallGenreNoLongerAvailable.
  ///
  /// In en, this message translates to:
  /// **'Genre is no longer available'**
  String get stremioInstallGenreNoLongerAvailable;

  /// No description provided for @stremioInstallAddonChangedWhileLoading.
  ///
  /// In en, this message translates to:
  /// **'Addon changed while loading'**
  String get stremioInstallAddonChangedWhileLoading;

  /// No description provided for @stremioInstallTitleUnavailable.
  ///
  /// In en, this message translates to:
  /// **'title is unavailable'**
  String get stremioInstallTitleUnavailable;

  /// No description provided for @stremioInstallConfigurationSwitchFailed.
  ///
  /// In en, this message translates to:
  /// **'could not switch addon configuration'**
  String get stremioInstallConfigurationSwitchFailed;

  /// No description provided for @stremioInstallConfigurationChangedRetry.
  ///
  /// In en, this message translates to:
  /// **'addon configuration changed; retry'**
  String get stremioInstallConfigurationChangedRetry;

  /// No description provided for @stremioInstallInvalidConfiguration.
  ///
  /// In en, this message translates to:
  /// **'invalid addon configuration'**
  String get stremioInstallInvalidConfiguration;

  /// No description provided for @stremioInstallConfigurationSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'could not save addon configuration'**
  String get stremioInstallConfigurationSaveFailed;

  /// No description provided for @stremioInstallRequestFailed.
  ///
  /// In en, this message translates to:
  /// **'Addon request failed'**
  String get stremioInstallRequestFailed;

  /// No description provided for @novelTranslationTitle.
  ///
  /// In en, this message translates to:
  /// **'Novel translation'**
  String get novelTranslationTitle;

  /// No description provided for @novelTranslationChapterAction.
  ///
  /// In en, this message translates to:
  /// **'Translate chapter'**
  String get novelTranslationChapterAction;

  /// No description provided for @novelTranslationSelectionAction.
  ///
  /// In en, this message translates to:
  /// **'Translate selection'**
  String get novelTranslationSelectionAction;

  /// No description provided for @novelTranslationNoTargetLanguage.
  ///
  /// In en, this message translates to:
  /// **'Choose a target language in translation settings first.'**
  String get novelTranslationNoTargetLanguage;

  /// No description provided for @novelTranslationSurfaceDisabled.
  ///
  /// In en, this message translates to:
  /// **'Novel translation is turned off in translation settings.'**
  String get novelTranslationSurfaceDisabled;

  /// No description provided for @novelTranslationEmptyText.
  ///
  /// In en, this message translates to:
  /// **'There is no text to translate.'**
  String get novelTranslationEmptyText;

  /// No description provided for @novelTranslationProviderError.
  ///
  /// In en, this message translates to:
  /// **'The provider could not translate this text. Check your connection and provider setup.'**
  String get novelTranslationProviderError;

  /// No description provided for @novelTranslationTruncated.
  ///
  /// In en, this message translates to:
  /// **'Only the beginning of this chapter was translated because it is very long.'**
  String get novelTranslationTruncated;

  /// No description provided for @translationSection.
  ///
  /// In en, this message translates to:
  /// **'Translation'**
  String get translationSection;

  /// No description provided for @translationSourceLanguage.
  ///
  /// In en, this message translates to:
  /// **'Source language'**
  String get translationSourceLanguage;

  /// No description provided for @translationTargetLanguage.
  ///
  /// In en, this message translates to:
  /// **'Target language'**
  String get translationTargetLanguage;

  /// No description provided for @translationProvider.
  ///
  /// In en, this message translates to:
  /// **'Online provider'**
  String get translationProvider;

  /// No description provided for @translationInvalidInstanceUrl.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid instance URL (https://…) or leave it empty.'**
  String get translationInvalidInstanceUrl;

  /// No description provided for @updateCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'Update check failed — try again'**
  String get updateCheckFailed;

  /// No description provided for @updateReceiptFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed: {names}'**
  String updateReceiptFailed(String names);

  /// No description provided for @updateReceiptSkipped.
  ///
  /// In en, this message translates to:
  /// **'Skipped: {names}'**
  String updateReceiptSkipped(String names);

  /// No description provided for @skipThisUpdate.
  ///
  /// In en, this message translates to:
  /// **'Skip this update'**
  String get skipThisUpdate;

  /// No description provided for @updateAllConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Update extensions'**
  String get updateAllConfirmTitle;

  /// No description provided for @sourceSettingsScope.
  ///
  /// In en, this message translates to:
  /// **'Applies to this source only, for every profile on this device. Reset returns the source\'s defaults.'**
  String get sourceSettingsScope;

  /// No description provided for @sourcePrefsScope.
  ///
  /// In en, this message translates to:
  /// **'Stored by this source itself and shared by every profile on this device.'**
  String get sourcePrefsScope;

  /// No description provided for @couldNotLoadSourceSettings.
  ///
  /// In en, this message translates to:
  /// **'Could not load this source\'s settings. Check that the source is enabled, then try again.'**
  String get couldNotLoadSourceSettings;

  /// No description provided for @sourceSettingsSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save this source\'s settings. Try again.'**
  String get sourceSettingsSaveFailed;

  /// No description provided for @sourceSettingsCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not check this source\'s settings. Tap to try again.'**
  String get sourceSettingsCheckFailed;

  /// No description provided for @nSelected.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String nSelected(int count);

  /// No description provided for @linkCopied.
  ///
  /// In en, this message translates to:
  /// **'Link copied'**
  String get linkCopied;

  /// No description provided for @shareIncognitoWarning.
  ///
  /// In en, this message translates to:
  /// **'Incognito is on — this link still leaves the app.'**
  String get shareIncognitoWarning;

  /// No description provided for @bulkMarkAborted.
  ///
  /// In en, this message translates to:
  /// **'Stopped partway — the profile changed, {count} marked'**
  String bulkMarkAborted(int count);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>[
    'ar',
    'de',
    'en',
    'es',
    'fr',
    'id',
    'it',
    'ja',
    'pt',
    'tr',
    'zh',
  ].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when language+country codes are specified.
  switch (locale.languageCode) {
    case 'zh':
      {
        switch (locale.countryCode) {
          case 'TW':
            return AppLocalizationsZhTw();
        }
        break;
      }
  }

  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'de':
      return AppLocalizationsDe();
    case 'en':
      return AppLocalizationsEn();
    case 'es':
      return AppLocalizationsEs();
    case 'fr':
      return AppLocalizationsFr();
    case 'id':
      return AppLocalizationsId();
    case 'it':
      return AppLocalizationsIt();
    case 'ja':
      return AppLocalizationsJa();
    case 'pt':
      return AppLocalizationsPt();
    case 'tr':
      return AppLocalizationsTr();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
