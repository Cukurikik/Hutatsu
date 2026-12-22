// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for German (`de`).
class AppLocalizationsDe extends AppLocalizations {
  AppLocalizationsDe([String locale = 'de']) : super(locale);

  @override
  String get metadataSources => 'Metadatenquellen';

  @override
  String get metadataCover => 'Poster';

  @override
  String metadataConflict(String field) {
    return 'Quellen unterscheiden sich: $field';
  }

  @override
  String metadataUnknown(String fields) {
    return 'Noch unbekannt: $fields';
  }

  @override
  String get cancel => 'Abbrechen';

  @override
  String get ok => 'Ok';

  @override
  String get save => 'Speichern';

  @override
  String get close => 'Schließen';

  @override
  String get retry => 'Erneut versuchen';

  @override
  String get search => 'Suchen';

  @override
  String get gifPickerTitle => 'GIF auswählen';

  @override
  String get gifPickerSearchHint => 'KLIPY durchsuchen';

  @override
  String get gifPickerUnavailable =>
      'Die GIF-Suche ist gerade nicht verfügbar.';

  @override
  String get gifPickerSignIn => 'Melde dich an, um nach GIFs zu suchen.';

  @override
  String get gifPickerLoadFailed =>
      'GIFs konnten nicht geladen werden. Prüfe deine Verbindung.';

  @override
  String get gifPickerSearchPrompt => 'Nach einem GIF suchen';

  @override
  String get gifPickerNoResults => 'Keine GIFs gefunden';

  @override
  String get gifPickerSelect => 'GIF auswählen';

  @override
  String gifPickerSelectTitle(String title) {
    return '$title auswählen';
  }

  @override
  String get gifPickerPoweredBy => 'Powered by KLIPY';

  @override
  String get off => 'Aus';

  @override
  String get on => 'An';

  @override
  String get done => 'Fertig';

  @override
  String get next => 'Weiter';

  @override
  String get back => 'Zurück';

  @override
  String get bootStageFirebase => 'Firebase';

  @override
  String get bootStageAppleTv => 'Apple TV';

  @override
  String get bootStageOfflineProbe => 'Verbindungsprüfung';

  @override
  String get bootStageMediaKit => 'Medienplayer';

  @override
  String get bootStageHive => 'Lokaler Speicher';

  @override
  String get bootStageSupabase => 'Cloud-Synchronisierung';

  @override
  String get bootStageStarting => 'Startet…';

  @override
  String bootStageFailed(String stage) {
    return '$stage konnte nicht gestartet werden';
  }

  @override
  String get bootContinue => 'Fortfahren';

  @override
  String bootRetryWithCount(int count) {
    return 'Erneut versuchen ($count übrig)';
  }

  @override
  String bootFallbackNote(String stage) {
    return 'Ohne $stage fortfahren — wird im Hintergrund erneut versucht.';
  }

  @override
  String bootFallbackNoteGeneric(String stage) {
    return 'Ohne $stage fortfahren.';
  }

  @override
  String get edit => 'Bearbeiten';

  @override
  String get delete => 'Löschen';

  @override
  String get share => 'Teilen';

  @override
  String get copy => 'Kopieren';

  @override
  String get play => 'Abspielen';

  @override
  String get pause => 'Pause';

  @override
  String get yes => 'Ja';

  @override
  String get no => 'Nein';

  @override
  String get all => 'Alle';

  @override
  String get none => 'Keine';

  @override
  String get auto => 'Auto';

  @override
  String get add => 'Hinzufügen';

  @override
  String get remove => 'Entfernen';

  @override
  String get install => 'Installieren';

  @override
  String get uninstall => 'Deinstallieren';

  @override
  String get reset => 'Zurücksetzen';

  @override
  String get clear => 'Leeren';

  @override
  String get resume => 'Fortsetzen';

  @override
  String get download => 'Herunterladen';

  @override
  String get update => 'Aktualisieren';

  @override
  String get apply => 'Übernehmen';

  @override
  String get enable => 'Aktivieren';

  @override
  String get create => 'Erstellen';

  @override
  String get rename => 'Umbenennen';

  @override
  String get move => 'Verschieben';

  @override
  String get join => 'Beitreten';

  @override
  String get leave => 'Verlassen';

  @override
  String get skip => 'Überspringen';

  @override
  String get later => 'Später';

  @override
  String get dismiss => 'Verwerfen';

  @override
  String get dragDownToDismiss => 'Drag down to dismiss';

  @override
  String get releaseToDismiss => 'Release to dismiss';

  @override
  String get refresh => 'Aktualisieren';

  @override
  String get more => 'Mehr';

  @override
  String get info => 'Die Info';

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
  String get connect => 'Verbinden';

  @override
  String get disconnect => 'Trennen';

  @override
  String get signIn => 'Anmelden';

  @override
  String get logOut => 'Abmelden';

  @override
  String get tryAgain => 'Nochmal versuchen';

  @override
  String get showDetails => 'Details zeigen';

  @override
  String get hideDetails => 'Details ausblenden';

  @override
  String get notNow => 'Nicht jetzt';

  @override
  String get change => 'Ändern';

  @override
  String get go => 'Los';

  @override
  String get read => 'Lesen';

  @override
  String get web => 'Netz';

  @override
  String get live => 'LIVE';

  @override
  String get sub => 'Unter';

  @override
  String get dub => 'DUB';

  @override
  String get nsfw => 'Nicht jugendfrei';

  @override
  String get system => 'System';

  @override
  String get custom => 'Benutzerdefiniert';

  @override
  String get customRange => 'Custom range';

  @override
  String get defaultLabel => 'Standard';

  @override
  String get selected => 'ausgewählt';

  @override
  String get loading => 'Laden…';

  @override
  String get searching => 'Suche';

  @override
  String get searchingEllipsis => 'suche…';

  @override
  String get downloading => 'Download…';

  @override
  String get updating => 'Aktualisieren…';

  @override
  String get testing => 'Testen…';

  @override
  String get searchOk => 'Search OK';

  @override
  String get working => 'Funktioniert';

  @override
  String get dead => 'Tot';

  @override
  String get error => 'Fehler';

  @override
  String get appLanguage => 'App-Sprache';

  @override
  String get appLanguageSubtitle => 'Sprache der Oberfläche';

  @override
  String get appLanguageSystem => 'System (automatisch)';

  @override
  String appLanguageSystemSubtitle(String name) {
    return 'System ($name)';
  }

  @override
  String get appLanguageKeywords =>
      'sprache locale übersetzung i18n oberfläche japanisch chinesisch spanisch deutsch französisch italienisch language';

  @override
  String get settingsTitle => 'Einstellungen';

  @override
  String get settingsSearchHint => 'Einstellungen suchen';

  @override
  String settingsNoMatch(String query) {
    return 'Keine Einstellungen zu „$query“';
  }

  @override
  String get settingsSectionAccount => 'Konto & Sync';

  @override
  String get settingsSectionSources => 'Quellen';

  @override
  String get settingsSectionPlayback => 'Wiedergabe';

  @override
  String get settingsSectionReading => 'Lesen';

  @override
  String get settingsSectionHistory => 'Verlauf';

  @override
  String get settingsSectionDownloads => 'Downloads';

  @override
  String get settingsSectionInterface => 'Schnittstelle';

  @override
  String get settingsSectionNotifications => 'Benachrichtigungen';

  @override
  String get settingsSectionAdvanced => 'Erweitert';

  @override
  String get settingsSectionAbout => 'Info';

  @override
  String get settingsSectionAccountSummary => 'Tracker, Discord, Backup, Sync';

  @override
  String get settingsSectionSourcesSummary =>
      'Anbieter, aktive Quelle, Updates';

  @override
  String get settingsSectionPlaybackSummary => 'Qualität, Autoplay, Tempo';

  @override
  String get settingsSectionReadingSummary =>
      'Standard für Manga- & Roman-Leseansicht';

  @override
  String get settingsSectionHistorySummary => 'Serien, die du gesehen hast';

  @override
  String get settingsSectionDownloadsSummary => 'Downloads, Speicher, Torrents';

  @override
  String get settingsSectionInterfaceSummary => 'Aussehen, Sprache, Suchlayout';

  @override
  String get settingsSectionNotificationsSummary =>
      'Benachrichtigungen zu neuen Folgen';

  @override
  String get settingsSectionAdvancedSummary => 'DNS, Datenschutz, Logs';

  @override
  String get settingsSectionAboutSummary => 'Updates, Support, Version';

  @override
  String get couldNotExportLogs => 'Logs konnten nicht exportiert werden';

  @override
  String get logsShareSubject => 'Hutatsu-Logs';

  @override
  String get signInSubtitle => 'Liste, Verlauf & Weiterschauen synchronisieren';

  @override
  String get signInSubtitleTv => 'Liste & Weiterschauen synchronisieren';

  @override
  String get connections => 'Verbindungen';

  @override
  String get discord => 'Zwietracht';

  @override
  String get discordSubtitle => 'Rich Presence — zeig deinen Status';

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
  String get watchParty => 'Watchparty';

  @override
  String get watchPartySubtitle =>
      'Watchparty mit Freunden erstellen oder beitreten';

  @override
  String get signInToWatchTogether => 'Melde dich an, um zusammen zu schauen';

  @override
  String get syncLibraryToCloud => 'Bibliothek in die Cloud syncen';

  @override
  String get syncLibraryToCloudSubtitle =>
      'Verlauf & Liste erneut auf dieses Konto hochladen';

  @override
  String get signInFirst => 'Zuerst anmelden';

  @override
  String get reconnectToSyncLibrary =>
      'Erneut verbinden, um die Bibliothek zu syncen.';

  @override
  String get syncingLibraryToCloud => 'Bibliothek wird in die Cloud gesynct…';

  @override
  String get backupAndRestore => 'Backup & Wiederherstellen';

  @override
  String get backupAndRestoreSubtitle =>
      'Quellen, Liste & Einstellungen sichern';

  @override
  String get providers => 'Anbieter';

  @override
  String providersEnabledCount(int count) {
    return '$count aktiviert';
  }

  @override
  String get activeSource => 'Aktive Quelle';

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
  String get sourceHealth => 'Quellen-Check';

  @override
  String get sourceHealthSubtitle => 'Testen, welche Quellen funktionieren';

  @override
  String get sourceUpdates => 'Quellen-Updates';

  @override
  String get sourceUpdatesSubtitle =>
      'Benachrichtigen, wenn installierte Quellen Updates haben';

  @override
  String get autoUpdateExtensions => 'Erweiterungen auto-updaten';

  @override
  String get autoUpdateExtensionsSubtitle =>
      'Installierte Quellen beim Start automatisch updaten';

  @override
  String get playback => 'Wiedergabe';

  @override
  String get playbackSubtitle => 'Qualität, Autoplay, Tempo';

  @override
  String get reader => 'Leseansicht';

  @override
  String get readerSubtitle => 'Standards für Manga & Romane';

  @override
  String get history => 'Verlauf';

  @override
  String get historySubtitle => 'Serien, die du gesehen hast';

  @override
  String get downloads => 'Downloads';

  @override
  String get downloadsSubtitle => 'Heruntergeladene Folgen verwalten';

  @override
  String get downloadsSubtitleTv => 'Offline schauen';

  @override
  String get storage => 'Speicher';

  @override
  String get storageSubtitle => 'Von der App belegten Speicher verwalten';

  @override
  String get torrents => 'Torrents';

  @override
  String get torrentsSubtitle => 'Streaming- & Dateneinstellungen';

  @override
  String get appearance => 'Aussehen';

  @override
  String get appearanceSubtitle => 'Akzentfarbe, Poster-Badges';

  @override
  String get searchLayout => 'Suchlayout';

  @override
  String get searchLayoutSubtitle =>
      'Wie quellenübergreifende Ergebnisse erscheinen';

  @override
  String get searchLayoutBlurb =>
      'Wie quellenübergreifende Ergebnisse erscheinen. Vertikal = ein Raster pro Quelle; Horizontal = eine scrollbare Reihe pro Quelle.';

  @override
  String get searchLayoutVertical => 'Vertikal (Raster)';

  @override
  String get searchLayoutHorizontal => 'Horizontal (Reihen)';

  @override
  String get batchDownloadStyle => 'Sammel-Download-Stil';

  @override
  String get batchDownloadStyleSubtitle => 'Aussehen des Mehrfolgen-Sheets';

  @override
  String get batchDownloadStyleBlurb =>
      'Das Sheet beim Download einer ganzen Staffel. Beide laden dasselbe herunter — nur die Auswahl sieht anders aus.';

  @override
  String get batchDownloadClassic => 'Klassisch';

  @override
  String get batchDownloadClassicBlurb =>
      'Das volle Sheet mit Miniatur-Raster pro Folge.';

  @override
  String get batchDownloadMinimal => 'Minimal';

  @override
  String get batchDownloadMinimalBlurb =>
      'Ein Zahlenrad — wähle, wie viele Folgen du holen willst.';

  @override
  String get notifications => 'Benachrichtigungen';

  @override
  String get notificationsSubtitle => 'Neue Folgen für abonnierte Serien';

  @override
  String get dns => 'DNS';

  @override
  String get dnsSubtitle => 'ISP-Sperren bei CS-Quellen umgehen';

  @override
  String get dnsBlurb =>
      'Verschlüsseltes DNS für CloudStream-Quellen — hilft gegen ISP-Sperren. Aus = deine normale Verbindung.';

  @override
  String get dnsOffTvSubtitle => 'Aus · ISP-Sperren bei CS-Quellen umgehen';

  @override
  String get privacy => 'Privatsphäre';

  @override
  String get privacySubtitle => 'NSFW-Quellen';

  @override
  String get shareLogs => 'Logs teilen';

  @override
  String get shareLogsSubtitle =>
      'Diagnose-Log senden, um ein Problem zu beheben';

  @override
  String get sendingReport => 'Sending report…';

  @override
  String get reportSent => 'Report sent';

  @override
  String reportSentBody(String ref) {
    return 'Thanks. If you tell us what happened, quote this code: $ref';
  }

  @override
  String get about => 'Info';

  @override
  String versionLabel(String version) {
    return 'v$version';
  }

  @override
  String get contributors => 'Mitwirkende';

  @override
  String get website => 'Webseite';

  @override
  String get communityChat => 'Community-Chat';

  @override
  String get joinTheServer => 'Server beitreten';

  @override
  String get viewTheSourceCode => 'Quellcode ansehen';

  @override
  String get howItWorks => 'So geht’s';

  @override
  String get howItWorksSubtitle => 'Neu hier? Kurzanleitung';

  @override
  String get checkForUpdates => 'Nach Updates suchen';

  @override
  String get checkForUpdatesSubtitle => 'Neueste Version von GitHub holen';

  @override
  String get checkingForUpdates => 'Suche nach Updates…';

  @override
  String get betaUpdates => 'Beta-Updates';

  @override
  String get betaUpdatesSubtitle => 'Vorab-Builds früher — kann instabil sein';

  @override
  String get supportTheApp => 'Die App unterstützen';

  @override
  String get buyMeACoffee => 'Kauf mir einen Kaffee';

  @override
  String get leadDeveloper => 'Lead-Entwickler';

  @override
  String get addCloudStreamRepository => 'CloudStream-Repo hinzufügen';

  @override
  String get installCloudStreamSources => 'CloudStream-Quellen installieren';

  @override
  String get connectionsTvSubtitle => 'AniList, MyAnimeList, Simkl';

  @override
  String get profile => 'Profil';

  @override
  String get profileLock => 'Profilsperre';

  @override
  String get profileLockSubtitle =>
      'Vor dem Öffnen dieses Profils eine PIN abfragen';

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
  String get changeProfile => 'Profil wechseln?';

  @override
  String get chooseWhoIsWatching => 'Wähle, wer zusieht.';

  @override
  String get home => 'Start';

  @override
  String get myList => 'Meine Liste';

  @override
  String get forYou => 'FÜR DICH';

  @override
  String get browseTab => 'STÖBERN';

  @override
  String get explore => 'Explore';

  @override
  String get menu => 'Menu';

  @override
  String get schedule => 'Zeitplan';

  @override
  String get scheduleExportIcs => 'Kalender exportieren (.ics)';

  @override
  String get scheduleExportIcsBlocked =>
      'Der Kalenderexport ist für Kinderprofile, im Inkognito-Modus oder vor dem Laden deines Profils nicht verfügbar.';

  @override
  String get scheduleExportIcsEmpty => 'Noch nichts Kommendes zu exportieren.';

  @override
  String get scheduleExportIcsFailed => 'Kalenderexport fehlgeschlagen.';

  @override
  String get scheduleExportBlocked =>
      'Der Kalenderexport ist zum Schutz der Privatsphäre dieses Profils gerade nicht verfügbar.';

  @override
  String get scheduleExportEmpty =>
      'Noch keine gefolgten Episoden zum Exportieren.';

  @override
  String get pressBackAgainToExit => 'Nochmal ZURÜCK drücken zum Beenden';

  @override
  String get pressBackAgainToExitTv => 'Nochmal zurück drücken zum Beenden';

  @override
  String get selectSource => 'Quelle wählen';

  @override
  String get accentWallpaper => 'Hintergrund';

  @override
  String get accentCoral => 'Koralle';

  @override
  String get accentBlue => 'Blau';

  @override
  String get accentViolet => 'Violett';

  @override
  String get accentEmerald => 'Smaragd';

  @override
  String get accentAmber => 'Bernstein';

  @override
  String get accentRose => 'Rose';

  @override
  String get accentCyan => 'Cyan';

  @override
  String get accentCrimson => 'Karmesin';

  @override
  String get shaderOff => 'Aus';

  @override
  String get shaderOffDesc => 'Keine Verbesserung';

  @override
  String get shaderSharpen => 'Schärfen';

  @override
  String get shaderSharpenDesc =>
      'Details zurückholen — am besten bei sauberen Quellen';

  @override
  String get shaderDeblur => 'Entblurren';

  @override
  String get shaderDeblurDesc =>
      'Sanftere Wiederherstellung — für unscharfe / weiche Quellen';

  @override
  String get shaderDenoise => 'Entrauschen';

  @override
  String get shaderDenoiseDesc =>
      'Körnung entfernen — für komprimierte Quellen';

  @override
  String get shaderTierHigh => 'High-End-GPU';

  @override
  String get shaderTierHighDesc =>
      'Schwerere VL-Upscaler + HQ-Skalierung — braucht eine starke GPU';

  @override
  String get shaderTierMid => 'Mittelklasse-GPU';

  @override
  String get shaderTierMidDesc =>
      'Leichte Upscaler + Deband — flüssig auf den meisten Handys';

  @override
  String get playerInfoResolution => 'Auflösung';

  @override
  String get playerInfoSource => 'Quelle';

  @override
  String get playerInfoQuality => 'Qualität';

  @override
  String get playerInfoVideoCodec => 'Video-Codec';

  @override
  String get playerInfoAudioCodec => 'Audio-Codec';

  @override
  String get playerInfoFrameRate => 'Bildrate';

  @override
  String get playerInfoVideoBitrate => 'Video-Bitrate';

  @override
  String get playerInfoBuffer => 'Puffer';

  @override
  String get playerInfoDroppedFrames => 'Verlorene Frames';

  @override
  String get playerInfoDecoder => 'Decoder';

  @override
  String get playerInfoSpeed => 'Tempo';

  @override
  String get playerInfoAudioTrack => 'Tonspur';

  @override
  String get playerInfoSubtitleTrack => 'Untertitelspur';

  @override
  String get playerInfoAudioBoost => 'Audio-Boost';

  @override
  String get statusPlanToWatch => 'Geplant';

  @override
  String get statusWatching => 'Am Schauen';

  @override
  String get statusCompleted => 'Abgeschlossen';

  @override
  String get statusPaused => 'Pausiert';

  @override
  String get statusDropped => 'Abgebrochen';

  @override
  String get statusPlanning => 'Geplant';

  @override
  String get statusReading => 'Am Lesen';

  @override
  String get statusPlanToRead => 'Lesen geplant';

  @override
  String providerHavingAMoment(String name) {
    return '$name hat gerade einen Moment';
  }

  @override
  String get providerHavingAMomentBody =>
      'Antwortet gerade nicht. Warte kurz — oder wechsle den Metadaten-Anbieter in den Einstellungen.';

  @override
  String sourceNotAnswering(String name) {
    return '$name antwortet nicht';
  }

  @override
  String get sourceNotAnsweringBody =>
      'Vielleicht offline oder Anfragen werden blockiert. Versuche es erneut oder wechsle oben die Quelle.';

  @override
  String providerNeedsBreather(String name) {
    return '$name braucht eine Pause';
  }

  @override
  String providerNeedsBreatherBody(int seconds) {
    return 'Wir haben zu oft gefragt. Versuche es in ${seconds}s erneut.';
  }

  @override
  String get showingWhatWeHave =>
      'Vielleicht offline, oder dein Netzwerk blockiert es. Hier ist, was wir schon hatten.';

  @override
  String get titleLanguage => 'Titelsprache';

  @override
  String get titleLanguageSubtitle => 'Wie AniList-Titel angezeigt werden';

  @override
  String get titleLanguageNative => 'Original';

  @override
  String get homeRowsLayout => 'Bearbeitet';

  @override
  String get homeRows => 'Startseite anpassen';

  @override
  String get homeRowsSubtitle => 'Leg fest, was auf Start erscheint';

  @override
  String get homeRowsFromYourLists => 'Aus deinen Listen';

  @override
  String get homeRowsDiscover => 'Entdecken';

  @override
  String get homeRowsHelp =>
      'Zum Sortieren ziehen. Schalte eine Zeile aus, um sie auszublenden.';

  @override
  String homeRowTrackerContinue(String tracker) {
    return 'Weiter auf $tracker';
  }

  @override
  String get trackerCaughtUp => 'Auf dem neuesten Stand';

  @override
  String get homeRowNewEpisodes => 'Neue Folgen';

  @override
  String get modeStreaming => 'Streaming';

  @override
  String get modeManga => 'Manga';

  @override
  String get modeNovel => 'Roman';

  @override
  String get relativeToday => 'Heute';

  @override
  String get relativeYesterday => 'Gestern';

  @override
  String relativeDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'vor $count Tagen',
      one: 'vor $count Tag',
    );
    return '$_temp0';
  }

  @override
  String relativeWeeksAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'vor $count Wochen',
      one: 'vor $count Woche',
    );
    return '$_temp0';
  }

  @override
  String relativeMonthsAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'vor $count Monaten',
      one: 'vor $count Monat',
    );
    return '$_temp0';
  }

  @override
  String relativeYearsAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'vor $count Jahren',
      one: 'vor $count Jahr',
    );
    return '$_temp0';
  }

  @override
  String get bootErrorTitle => 'Hutatsu ist nicht fertig gestartet';

  @override
  String get bootErrorBody =>
      'Etwas auf diesem Gerät verhindert den Start. Nichts ist weg — dein Konto und alles in der Cloud sind sicher.';

  @override
  String get resetAppData => 'App-Daten zurücksetzen';

  @override
  String get resetAppDataTitle => 'App-Daten zurücksetzen?';

  @override
  String get resetAppDataBody =>
      'Das löscht, was Hutatsu auf diesem Gerät gespeichert hat, damit es neu starten kann.\n\nDein Konto und alles in der Cloud bleiben unberührt — meld dich wieder an und deine Bibliothek ist da.';

  @override
  String get resetAppDataDone =>
      'Schließe Hutatsu komplett und öffne es erneut.';

  @override
  String get detailsCopied => 'Details kopiert — schick sie uns';

  @override
  String get copyDetails => 'Details kopieren';

  @override
  String get goodToHaveYouHere => 'Schön, dass du da bist.';

  @override
  String get onboardingIntro =>
      'Anime, Manga und Romane — alles in einer App, so wie du willst.';

  @override
  String get youChooseWhatsInside => 'Du entscheidest, was drin ist';

  @override
  String get addTheSourcesYouWant =>
      'Füg die Quellen hinzu, die du willst — so geht’s.';

  @override
  String get openProviders => 'Anbieter öffnen';

  @override
  String get pickStreamingMangaOrNovels =>
      'Streaming, Manga oder Romane wählen';

  @override
  String get pasteInARepositoryLink => 'Repo-Link einfügen';

  @override
  String get browseAndGrab => 'Durchstöbern und nehmen, was gut aussieht';

  @override
  String get readyWhenYouAre => 'Wenn du soweit bist.';

  @override
  String get addSourcesNow => 'Jetzt Quellen hinzufügen';

  @override
  String get illDoItLater => 'Mach ich später';

  @override
  String get howToUseTheApp => 'So nutzt du die App';

  @override
  String get aFewTapsToAnything => 'Ein paar Tippen, und du bist da.';

  @override
  String get findSomething => 'Finde etwas';

  @override
  String get watchIt => 'Schau es';

  @override
  String get ifItWontLoad => 'Wenn es nicht lädt';

  @override
  String get saveForOffline => 'Für offline speichern';

  @override
  String get commonQuestions => 'Häufige Fragen';

  @override
  String get noCommunityContributorsYet => 'Noch keine Community-Mitwirkenden.';

  @override
  String get paged => 'Seitenweise';

  @override
  String get vertical => 'Vertikal';

  @override
  String get tapZonesReset => 'Tippzonen zurückgesetzt';

  @override
  String get noUPIAppFoundUPIIDCopiedPasteItInYourUPIApp =>
      'Keine UPI-App gefunden — UPI-ID kopiert, in deiner UPI-App einfügen';

  @override
  String get donateWithPayPal => 'Mit PayPal spenden';

  @override
  String get payViaUPI => 'Per UPI zahlen';

  @override
  String get copyUPIID => 'UPI-ID kopieren';

  @override
  String get readingMode => 'Lesemodus';

  @override
  String get fit => 'Einpassen';

  @override
  String get paperPageTurn => 'Paper turn (single-page only)';

  @override
  String get background => 'Hintergrund';

  @override
  String get colourFilter => 'Farbfilter';

  @override
  String get orientationLock => 'Ausrichtung sperren';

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
  String get doublePageLandscape => 'Doppelseite (Querformat)';

  @override
  String get pairFacingPagesInALandscapeSpread =>
      'Gegenüberliegende Seiten im Querformat koppeln';

  @override
  String get cropBorders => 'Ränder beschneiden';

  @override
  String get trimNearUniformEdgeMarginsFromAPage =>
      'Nahezu gleichmäßige Ränder einer Seite abschneiden';

  @override
  String get preloadPages => 'Seiten vorladen';

  @override
  String get showPageNumber => 'Show page number';

  @override
  String get keepScreenOn => 'Bildschirm an lassen';

  @override
  String get readerFullscreen => 'Fullscreen';

  @override
  String get tapZones => 'Tippzonen';

  @override
  String get whatTappingEachPartOfThePageDoes =>
      'Was ein Tipp auf jeden Bereich der Seite macht';

  @override
  String get font => 'Schrift';

  @override
  String get addFont => 'Schrift hinzufügen';

  @override
  String get couldntAddFont => 'Schrift konnte nicht hinzugefügt werden';

  @override
  String get theme => 'Design';

  @override
  String get fontSize => 'Schriftgröße';

  @override
  String get lineHeight => 'Zeilenhöhe';

  @override
  String get margin => 'Rand';

  @override
  String get justifyText => 'Text ausrichten';

  @override
  String get textDirection => 'Textrichtung';

  @override
  String get paragraphSpacing => 'Absatzabstand';

  @override
  String get paginated => 'Paginiert';

  @override
  String get bookStylePagesInsteadOfAContinuousScroll =>
      'Buchseiten statt Endlos-Scroll';

  @override
  String get enableNSFWSources => 'NSFW-Quellen aktivieren?';

  @override
  String get showNSFWAniyomiSources => 'NSFW-Aniyomi-Quellen zeigen?';

  @override
  String get incognitoMode => 'Inkognito-Modus';

  @override
  String get pauseHistoryTrackingDiscordPresence =>
      'Verlauf, Tracking & Discord-Präsenz pausieren';

  @override
  String get enableNSFWSources2 => 'NSFW-Quellen aktivieren';

  @override
  String get showSourcesMarked18 => 'Mit 18+ markierte Quellen zeigen';

  @override
  String get showNSFWSources => 'NSFW-Quellen zeigen';

  @override
  String get adultAniyomiExtensions => 'Aniyomi-Erweiterungen für Erwachsene';

  @override
  String get opensubtitlesAPIKey => 'OpenSubtitles-API-Key';

  @override
  String get pasteYourKey => 'Key einfügen';

  @override
  String get createAFreeKeyAtOpensubtitlesComConsumers =>
      'Kostenlosen Key unter opensubtitles.com → Consumers erstellen.';

  @override
  String get shaderDownloadFailedCheckNetwork =>
      'Shader-Download fehlgeschlagen — Netz prüfen';

  @override
  String get anime4kEnhancement => 'Anime4K-Verbesserung';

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
  String get anime4kGPUTier => 'Anime4K-GPU-Stufe';

  @override
  String get cacheCleared => 'Cache geleert';

  @override
  String get videoBufferSize => 'Video-Puffergröße';

  @override
  String get videoBufferLength => 'Video-Pufferlänge';

  @override
  String get playerInfoOverlay => 'Player-Info-Overlay';

  @override
  String get defaultQuality => 'Standardqualität';

  @override
  String get videoDecoder => 'Video-Decoder';

  @override
  String get videoRenderer => 'Video-Renderer';

  @override
  String get defaultAudio => 'Standard-Audio';

  @override
  String get defaultSpeed => 'Standardtempo';

  @override
  String get doubleTapSkip => 'Doppeltipp-Sprung';

  @override
  String get closeConfirmation => 'Schließbestätigung';

  @override
  String get megaskipDuration => 'MegaSkip-Dauer';

  @override
  String get defaultPlayer => 'Standard-Player';

  @override
  String get defaultAudioAnimeSubDub => 'Standard-Audio (Anime Sub/Dub)';

  @override
  String get builtIn => 'Eingebaut';

  @override
  String get playerControls => 'Player-Steuerung';

  @override
  String get reorderOrHideTheButtonsOnThePlayerBar =>
      'Buttons in der Player-Leiste umsortieren oder ausblenden';

  @override
  String get resumePlayback => 'Wiedergabe fortsetzen';

  @override
  String get continueFromWhereYouLeftOff =>
      'Dort weitermachen, wo du aufgehört hast';

  @override
  String get askBeforeJumping => 'Vor dem Sprung fragen';

  @override
  String get autoAddToMyList => 'Auto zu Meine Liste';

  @override
  String get addATitleToMyListWhenYouStartWatchingIt =>
      'Titel zu Meine Liste, wenn du anfängst zu schauen';

  @override
  String get autoTrack => 'Auto-Track';

  @override
  String get confirm => 'bestätigen';

  @override
  String get autoplayNextEpisode => 'Nächste Folge autoplay';

  @override
  String get autoSkipFillerEpisodes => 'Filler automatisch überspringen';

  @override
  String get autoplayTrailer => 'Trailer automatisch';

  @override
  String get playATitleSTrailerOnItsDetailPage =>
      'Trailer eines Titels auf der Detailseite abspielen';

  @override
  String get playTrailersInHD => 'Trailer in HD abspielen';

  @override
  String get skipIntroButton => 'Intro-Skip-Button';

  @override
  String get showSkipOpeningEndingOnAnimeWhenDetected =>
      'Skip Opening/Ending bei Anime zeigen (wenn erkannt)';

  @override
  String get autoSkipOpening => 'Opening automatisch überspringen';

  @override
  String get jumpPastTheOPOnItsOwnNoTap =>
      'OP von allein überspringen, kein Tipp';

  @override
  String get autoSkipRecap => 'Recap automatisch überspringen';

  @override
  String get jumpPastThePreviouslyOnRecapNoTap =>
      '„Zuvor geschehen“-Recap von allein überspringen, kein Tipp';

  @override
  String get autoSkipEnding => 'Ending automatisch überspringen';

  @override
  String get jumpPastTheEDOnItsOwnNoTap =>
      'ED von allein überspringen, kein Tipp';

  @override
  String get megaskipButton => 'MegaSkip-Button';

  @override
  String get aJumpForwardButtonInThePlayerAnyVideo =>
      'Ein Vorsprung-Button im Player (jedes Video)';

  @override
  String get seekButton => 'Vorspul-Buttons im Video anzeigen';

  @override
  String get seekButtonDescription =>
      'Vor- und zurückspulen-Buttons im Player anzeigen';

  @override
  String get seekButtonDuration => 'Vorspuldauer';

  @override
  String get selectSeekButtonDurationDescription =>
      'Wähle die Vorspuldauer für die Vorspul-Buttons';

  @override
  String get nativeTVPlayer => 'Nativer TV-Player';

  @override
  String get tvDecoderMode => 'TV decoder priority';

  @override
  String get tvDecoderHardwareOnly => 'Hardware only';

  @override
  String get tvDecoderHardwareFirst => 'Hardware first (software fallback)';

  @override
  String get tvDecoderSoftwareFirst => 'Software first (hardware fallback)';

  @override
  String get softwareAudioDolbyDTS => 'Software-Audio (Dolby/DTS)';

  @override
  String get seekPreviewOnline => 'Vorspul-Vorschau (online)';

  @override
  String get thumbnailsWhileScrubbingStreamsCostsExtraData =>
      'Miniaturen beim Scrubben von Streams — extra Daten';

  @override
  String get inAppMiniPlayer => 'In-app mini-player';

  @override
  String get inAppMiniPlayerSubtitle =>
      'Keep watching while browsing Hutatsu. Pinch to resize.';

  @override
  String get autoPictureInPicture => 'Auto-Bild-in-Bild';

  @override
  String get shrinkToAFloatingWindowWhenYouLeaveTheApp =>
      'Beim Verlassen der App in ein schwebendes Fenster schrumpfen';

  @override
  String get showQualityLabel => 'Qualitätslabel zeigen';

  @override
  String get plainQualityTextEG1080pOnTheTopBarRight =>
      'Einfacher Qualitätstext (z. B. 1080p) rechts in der Leiste';

  @override
  String get gestureControls => 'Gestensteuerung';

  @override
  String get swipeLeftForBrightnessRightForVolume =>
      'Links wischen für Helligkeit, rechts für Lautstärke';

  @override
  String get swipeToSeek => 'Wischen zum Spulen';

  @override
  String get dragLeftOrRightAcrossTheVideoToScrub =>
      'Links oder rechts über das Video ziehen zum Spulen';

  @override
  String get holdFor2Speed => 'Halten für 2× Tempo';

  @override
  String get longPressTheVideoToPlayAt2WhileHeld =>
      'Video gedrückt halten, um mit 2× zu spielen';

  @override
  String get clearImageVideoCache => 'Bild- & Video-Cache leeren';

  @override
  String get styledSubtitlesLibass => 'Gestylte Untertitel (libass)';

  @override
  String get subtitleStyle => 'Untertitel-Stil';

  @override
  String get requiredForOnlineSubtitleSearch =>
      'Nötig für die Online-Untertitelsuche';

  @override
  String get subtitleLanguage => 'Untertitel-Sprache';

  @override
  String get autoDownloadSubtitles => 'Untertitel auto-downloaden';

  @override
  String get whenTheSourceHasNoSubtitleInYourLanguage =>
      'Wenn die Quelle keinen Untertitel in deiner Sprache hat';

  @override
  String get autoTranslateSubtitles => 'Untertitel auto-übersetzen';

  @override
  String get translateToYourLanguageOnPlayWhenTheSourceHasNone =>
      'Beim Abspielen in deine Sprache übersetzen (wenn die Quelle keine hat)';

  @override
  String get translateSubtitlesTo => 'Untertitel übersetzen nach';

  @override
  String get pickALanguage => 'Sprache wählen';

  @override
  String get customColour => 'Eigene Farbe';

  @override
  String get materialYou => 'Material You';

  @override
  String get coloursFromYourWallpaper => 'Farben von deinem Hintergrund';

  @override
  String get pureBlackBackground => 'Reines Schwarz';

  @override
  String get trueBlackForOLED => 'Echtes Schwarz für OLED';

  @override
  String get posterBadges => 'Poster-Badges';

  @override
  String get qualityAndSubDubBadges => 'Qualitäts- und Sub/Dub-Badges';

  @override
  String get animateLists => 'Listen animieren';

  @override
  String get cardsFadeInAsYouScroll => 'Karten blenden beim Scrollen ein';

  @override
  String get animationStyle => 'Animationsstil';

  @override
  String get turnOffMaterialYouToPickAColourYourself =>
      'Material You aus, um selbst eine Farbe zu wählen';

  @override
  String get removableDrive => 'Wechseldatenträger';

  @override
  String get chooseFolder => 'Ordner wählen…';

  @override
  String get resetToDefault => 'Auf Standard';

  @override
  String get connected => 'Verbunden';

  @override
  String get imageCacheCleared => 'Bild-Cache geleert';

  @override
  String get providerCacheCleared => 'Anbieter-Cache geleert';

  @override
  String get clearImageCache => 'Bild-Cache leeren';

  @override
  String get clearProviderCache => 'Anbieter-Cache leeren';

  @override
  String get showTitleE2 => 'Serientitel · E2';

  @override
  String get pinned => 'Angeheftet';

  @override
  String get exoplayerSpikeDev => 'ExoPlayer-Spike (dev)';

  @override
  String get sp0TestSurfaceViewPlaybackSmoothness =>
      'SP0 — SurfaceView-Wiedergabe auf Flüssigkeit testen';

  @override
  String get pasteDiscordToken => 'Discord-Token einfügen';

  @override
  String get yourDiscordUserToken => 'Dein Discord-User-Token';

  @override
  String get pasteToken => 'Token einfügen';

  @override
  String get useMobileDataForTorrents => 'Mobile Daten für Torrents nutzen';

  @override
  String get discordConnected => 'Discord verbunden';

  @override
  String get disconnectDiscord => 'Discord trennen?';

  @override
  String get notConfigured => 'Nicht eingerichtet';

  @override
  String get aDiscordApplicationIDMustBeSetInTheBuildFirst =>
      'Eine Discord Application ID muss zuerst im Build gesetzt sein.';

  @override
  String get richPresence => 'Reichhaltige Präsenz';

  @override
  String get showWhatYouReWatchingOnYourProfile =>
      'Zeig auf deinem Profil, was du schaust';

  @override
  String get signInToLinkYourAccount => 'Anmelden, um dein Konto zu verknüpfen';

  @override
  String get autoSync => 'Auto-Sync';

  @override
  String
  get disconnectingHereOnlySignsThisTrackerOutOnTheTVYourPhoneStaysConnected =>
      'Hier trennen loggt diesen Tracker nur am TV aus — dein Handy bleibt verbunden.';

  @override
  String get continueWatching => 'Weiterschauen';

  @override
  String get continueReading => 'Weiterlesen';

  @override
  String get seeAll => 'Alle anzeigen';

  @override
  String get libraryLabel => 'Bibliothek';

  @override
  String get sortBy => 'Sortieren nach';

  @override
  String get newEpisodeBadges => 'New episode badges';

  @override
  String get comingSoonShort => 'Soon';

  @override
  String get newCategory => 'Neue Kategorie';

  @override
  String get personaGym => 'Persona, Fitness, …';

  @override
  String get deleteCategory => 'Kategorie löschen';

  @override
  String get yourTitlesStayOnlyTheLabelGoes =>
      'Deine Titel bleiben — nur das Label weg';

  @override
  String get renameCategory => 'Kategorie umbenennen';

  @override
  String get manageTrackers => 'Tracker verwalten';

  @override
  String get trackers => 'Tracker';

  @override
  String get showLabel => 'Serie';

  @override
  String get couldnTLoadPullToRefresh =>
      'Laden fehlgeschlagen — zum Aktualisieren ziehen';

  @override
  String get noTitlesInThisList => 'Keine Titel in dieser Liste';

  @override
  String get signInToBuildYourList => 'Anmelden, um deine Liste aufzubauen';

  @override
  String get signInToBuildYourListDesc =>
      'Save and track your favourite anime, manga, and novels.';

  @override
  String get titlesYouAddAppearHere =>
      'Titel, die du hinzufügst, erscheinen hier';

  @override
  String get couldnTLoadTryAgainFromSettings =>
      'Laden fehlgeschlagen — in den Einstellungen erneut versuchen';

  @override
  String get search2 => 'Suchen…';

  @override
  String get voiceSearch => 'Sprachsuche';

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
  String get allSources => 'Alle Quellen';

  @override
  String get currentSource => 'Aktuelle Quelle';

  @override
  String get searchFailedTryAgain => 'Suche fehlgeschlagen — nochmal versuchen';

  @override
  String get searchForSomethingToWatch => 'Such etwas zum Schauen';

  @override
  String get recentSearches => 'Letzte Suchen';

  @override
  String get clearSearchHistory => 'Suchverlauf leeren';

  @override
  String get checkTheSpellingOrTryADifferentTitle =>
      'Schreibweise prüfen oder einen anderen Titel versuchen.';

  @override
  String get browseSources => 'Quellen durchstöbern';

  @override
  String get thisSourceHasNoFilters => 'Diese Quelle hat keine Filter';

  @override
  String get searchIn => 'Suchen in';

  @override
  String get filters => 'Filter';

  @override
  String get sourceFilters => 'Quellenfilter';

  @override
  String get clearFilters => 'Filter leeren';

  @override
  String get topPicks => 'Top-Tipps';

  @override
  String get anime => 'Anime';

  @override
  String get moviesSeries => 'Filme & Serien';

  @override
  String get noSourcesInstalled => 'Keine Quellen installiert';

  @override
  String get fromYourResults => '· aus deinen Ergebnissen';

  @override
  String get any => 'Beliebig';

  @override
  String get someSourcesDonTProvideGenres =>
      'manche Quellen liefern keine Genres';

  @override
  String get searchInSources => 'In Quellen suchen';

  @override
  String get turnAllOff => 'Alle aus';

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
  String get extensionsUpdated => 'Erweiterungen aktualisiert';

  @override
  String get incognito => 'Inkognito';

  @override
  String get reconnectToSync => 'Erneut verbinden zum Sync';

  @override
  String get yourSessionExpiredTapToSignInAndSyncYourLibrary =>
      'Deine Sitzung ist abgelaufen — tippen zum Anmelden und Sync der Bibliothek.';

  @override
  String get solveCloudflare => 'Cloudflare lösen';

  @override
  String get switchSource => 'Quelle wechseln';

  @override
  String get moviesTV => 'Filme & TV';

  @override
  String get couldnTLoadComingSoonPullToRefresh =>
      'Coming Soon konnte nicht geladen werden — zum Aktualisieren ziehen.';

  @override
  String get streamURL => 'Stream-URL';

  @override
  String get exoplayerSurfaceViewSpikeSP0 =>
      'ExoPlayer SurfaceView-Spike (SP0)';

  @override
  String get episodes => 'Folgen';

  @override
  String get season => 'Staffel';

  @override
  String get jumpToEpisode => 'Zu Folge springen…';

  @override
  String get preferredLanguage => 'Bevorzugte Sprache…';

  @override
  String get searchOnline => 'Online suchen…';

  @override
  String get onlineSubtitles => 'Online-Untertitel';

  @override
  String get audioSubs => 'Ton & Subs';

  @override
  String get nextEpisode => 'Nächste Folge';

  @override
  String get colour => 'Farbe';

  @override
  String get snapshot => 'Schnappschuss';

  @override
  String get sleepTimer => 'Sleep-Timer';

  @override
  String get pictureInPicture => 'Bild-in-Bild';

  @override
  String get switchPlayer => 'Switch Player';

  @override
  String get cast => 'Übertragen';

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
  String get playbackStats => 'Wiedergabe-Stats';

  @override
  String get sleepTimerOn => 'Sleep-Timer an';

  @override
  String get lockControls => 'Steuerung sperren';

  @override
  String get chat => 'Plaudern';

  @override
  String get previousEpisode => 'Vorherige Folge';

  @override
  String get nextEpisode2 => 'Nächste Folge';

  @override
  String get translated => 'Übersetzt';

  @override
  String get thisSourceCanTBeCastTryAnotherSource =>
      'Diese Quelle lässt sich nicht übertragen — andere Quelle versuchen.';

  @override
  String get rewind10Seconds => '10 Sekunden zurück';

  @override
  String get forward10Seconds => '10 Sekunden vor';

  @override
  String get stopCasting => 'Übertragung beenden';

  @override
  String get usingTheBuiltInPlayerForThisSource =>
      'Eingebauter Player für diese Quelle.';

  @override
  String get closeVideo => 'Video schließen?';

  @override
  String get areYouSureYouWantToCloseTheVideo => 'Video wirklich schließen?';

  @override
  String get downloadInSettings => 'In den Einstellungen herunterladen';

  @override
  String get getTheAnime4KShaders06MBThenTurnItOn =>
      'Anime4K-Shader holen (~0,6 MB), dann einschalten';

  @override
  String get gpuTIER => 'GPU-Tier';

  @override
  String get endOfEpisode => 'Ende der Folge';

  @override
  String get closeAppWhenTimerEnds => 'App schließen, wenn der Timer endet';

  @override
  String get exitTheAppToSaveBattery => 'App verlassen, um Akku zu sparen';

  @override
  String get playNow => 'Jetzt abspielen';

  @override
  String get skipRecap => 'Recap überspringen';

  @override
  String get unlockControls => 'Steuerung entsperren';

  @override
  String get tapToUnlock => 'Tippen zum Entsperren';

  @override
  String get subtitleDelay => 'Untertitel-Delay';

  @override
  String get audioDelay => 'Audio-Delay';

  @override
  String get androidPlayer => 'Android Player';

  @override
  String get androidPlayerUnavailable => 'Android Player could not start';

  @override
  String get audioNormalization => 'Audio-Normalisierung';

  @override
  String get searchSubtitlesOnline => 'Untertitel online suchen';

  @override
  String get loadFromFile => 'Aus Datei laden…';

  @override
  String get translateSubtitles => 'Untertitel übersetzen…';

  @override
  String get language => 'Sprache:';

  @override
  String get movieOrShowTitle => 'Film- oder Serientitel';

  @override
  String get theQuickBrownFox => 'Franz jagt im Taxi';

  @override
  String get seekBar => 'Suchleiste';

  @override
  String get autoScrollSettings => 'Auto-Scroll-Einstellungen';

  @override
  String get autoScroll => 'Auto-Scroll';

  @override
  String get touchThePageToPauseItPicksUpAgainWhenYouLetGo =>
      'Seite berühren zum Pausieren — läuft weiter, wenn du loslässt.';

  @override
  String get floatingButton => 'Schwebender Button';

  @override
  String get nextChapter => 'Nächstes Kapitel';

  @override
  String get orKeepPulling => 'oder weiter ziehen';

  @override
  String get thatSTheLastChapter => 'Das ist das letzte Kapitel.';

  @override
  String get readerSettings => 'Reader-Einstellungen';

  @override
  String get noOtherChaptersLoadedYet => 'Noch keine anderen Kapitel geladen';

  @override
  String get chapters => 'Kapitel';

  @override
  String get direction => 'Richtung';

  @override
  String get autoWebtoonMode => 'Auto-Webtoon-Modus';

  @override
  String get pullToChangeChapter => 'Ziehen zum Kapitelwechsel';

  @override
  String get volumeKeysTurnPages => 'Lautstärketasten blättern';

  @override
  String get invertVolumeKeys => 'Lautstärketasten umkehren';

  @override
  String get brightness => 'Helligkeit';

  @override
  String get previousChapter => 'Vorheriges Kapitel';

  @override
  String get thisTitle => 'Dieser Titel';

  @override
  String get nextChapter2 => 'Nächstes Kapitel →';

  @override
  String get textSize => 'Textgröße';

  @override
  String get appliesStraightAway => 'Sofort wirksam';

  @override
  String get left => 'Links';

  @override
  String get justify => 'Blocksatz';

  @override
  String get ltr => 'LTR';

  @override
  String get rtl => 'RTL';

  @override
  String get letterSpacing => 'Zeichenabstand';

  @override
  String get wordSpacing => 'Wortabstand';

  @override
  String get alignment => 'Ausrichtung';

  @override
  String get a => 'À';

  @override
  String get searchEpisodes => 'Folgen suchen';

  @override
  String get titleOrEpisodeNumber => 'Titel oder Folgennummer';

  @override
  String get failedToLoadThisTitle => 'Titel konnte nicht geladen werden';

  @override
  String get offlineTitle => 'Du bist offline';

  @override
  String get offlineBody => 'Check your connection and try again.';

  @override
  String get backOnline => 'Back online';

  @override
  String get noInternet => 'No internet connection';

  @override
  String get changeStatus => 'Status ändern';

  @override
  String get tracking => 'Verfolgung';

  @override
  String get noEpisodesAvailableFromThisSource =>
      'Keine Folgen von dieser Quelle';

  @override
  String get episodesNotYetAired => 'Episodes not yet aired — check back later';

  @override
  String get noEpisodesMatchYourSearch => 'Keine Folge passt zu deiner Suche';

  @override
  String get everyChapterIsAlreadyDownloaded =>
      'Jedes Kapitel ist schon heruntergeladen';

  @override
  String get downloadChapters => 'Kapitel herunterladen';

  @override
  String get thisWillTakeAWhileAndUseALotOfStorage =>
      'Das dauert und braucht viel Speicher';

  @override
  String get findEpisode => 'Folge finden';

  @override
  String get findChapter => 'Find chapter';

  @override
  String get refreshChapters => 'Kapitel aktualisieren';

  @override
  String get refreshEpisodes => 'Folgen aktualisieren';

  @override
  String get reverseList => 'Liste umkehren';

  @override
  String get seasons => 'Staffeln';

  @override
  String get goToEpisode => 'Zu Folge gehen';

  @override
  String get episodeNumber => 'Folgennummer';

  @override
  String get cancelDownload => 'Download abbrechen';

  @override
  String get downloaded => 'Heruntergeladen';

  @override
  String get downloadChapter => 'Kapitel herunterladen';

  @override
  String get deleteDownload => 'Download löschen';

  @override
  String get resumeDownload => 'Download fortsetzen';

  @override
  String get status => 'Status';

  @override
  String get year => 'Jahr';

  @override
  String get studio => 'Studio';

  @override
  String get genres => 'Genres';

  @override
  String get synopsis => 'Zusammenfassung';

  @override
  String get readMore => 'Mehr lesen';

  @override
  String get downloadChooseServer => 'Download · Server wählen';

  @override
  String get noDownloadSourcesFound => 'Keine Download-Quellen gefunden';

  @override
  String get audio => 'Audio';

  @override
  String get noEpisodesMatch => 'Keine Folgen passen';

  @override
  String get selectEpisodes => 'Folgen wählen';

  @override
  String get startFrom => 'Starten ab';

  @override
  String get jumpToEpisode2 => 'Zu Folge springen';

  @override
  String get downloadEpisodes => 'Folgen herunterladen';

  @override
  String get noEpisodes => 'Keine Folgen';

  @override
  String get dub2 => 'synchro';

  @override
  String get autoBestAvailable => 'Auto · beste verfügbare';

  @override
  String get linksReloaded => 'Links neu geladen';

  @override
  String get noSourcesFoundForThisEpisode =>
      'Keine Quellen für diese Folge gefunden';

  @override
  String get starring => 'Mit';

  @override
  String get creators => 'Mitwirkende';

  @override
  String get notify => 'Benachrichtigen';

  @override
  String get stopAlerts => 'Alerts aus';

  @override
  String get trackedEditStatusScoreProgress =>
      'Getrackt — Status, Score & Fortschritt ändern';

  @override
  String get openSourceSite => 'Quell-Website öffnen';

  @override
  String get signInToSource => 'Sign in';

  @override
  String get welcomeBack => 'Willkommen zurück';

  @override
  String get signInToSyncYourListAcrossDevices =>
      'Anmelden, um deine Liste geräteübergreifend zu syncen.';

  @override
  String get logIn => 'Anmelden';

  @override
  String get passwordMustBeAtLeast8Characters =>
      'Passwort muss mindestens 8 Zeichen haben';

  @override
  String get createAccount => 'Konto erstellen';

  @override
  String get saveYourListAndContinueWatchingAnywhere =>
      'Liste speichern und überall weiterschauen.';

  @override
  String get notSignedIn => 'Nicht angemeldet';

  @override
  String get noAccountConnected => 'Kein Konto verbunden';

  @override
  String get haveTheApp => 'Hast du die App?';

  @override
  String get noApp => 'Keine App?';

  @override
  String get resetPassword => 'Passwort zurücksetzen';

  @override
  String get youExampleCom => 'Sie@Beispiel.com';

  @override
  String get sendLink => 'Link senden';

  @override
  String get email => 'Email';

  @override
  String get password => 'Passwort';

  @override
  String get forgotPassword => 'Passwort vergessen?';

  @override
  String get name => 'Name';

  @override
  String get password8Characters => 'Passwort (8+ Zeichen)';

  @override
  String get editName => 'Namen ändern';

  @override
  String get yourName => 'Dein Name';

  @override
  String get couldnTUpdateYourName => 'Name konnte nicht aktualisiert werden';

  @override
  String get pairATV => 'TV koppeln';

  @override
  String get addPhoto => 'Foto hinzufügen';

  @override
  String get backUpBeforeLoggingOut => 'Vor dem Abmelden sichern?';

  @override
  String get logOutAnyway => 'Trotzdem abmelden';

  @override
  String get reconnect => 'Erneut verbinden';

  @override
  String get signInWithYourPhone => 'Mit dem Handy anmelden';

  @override
  String get signingIn => 'Anmeldung…';

  @override
  String get getANewCode => 'Neuen Code holen';

  @override
  String get sendTrackers => 'Tracker senden';

  @override
  String get chooseTrackersToSend => 'Tracker zum Senden wählen';

  @override
  String get sendToTV => 'An TV senden';

  @override
  String get signInToYourAccountFirstNthenPairYourTV =>
      'Zuerst am Konto anmelden,\\ndann die TV koppeln.';

  @override
  String get enterTheCodeFromYourTV => 'Code von deiner TV eingeben';

  @override
  String get abcd2345 => 'ABCD 2345';

  @override
  String get thisTVWillSignIntoYourAccountYouCanSignItOutLater =>
      'Diese TV meldet sich an deinem Konto an. Du kannst sie später abmelden.';

  @override
  String get alsoSendYourTrackersAniListMyAnimeListSimkl =>
      'Tracker auch senden (AniList, MyAnimeList, Simkl)';

  @override
  String get yourTVIsSignedIn => 'Deine TV ist angemeldet';

  @override
  String get itShouldSwitchToYourAccountInAMoment =>
      'Sie sollte gleich auf dein Konto wechseln.';

  @override
  String get backedUpToCloud => 'In die Cloud gesichert';

  @override
  String get couldnTSaveTheBackupFileStoragePermissionMayBeNeeded =>
      'Backup-Datei konnte nicht gespeichert werden — Speicherberechtigung nötig.';

  @override
  String get noCloudBackupFound => 'Kein Cloud-Backup gefunden';

  @override
  String get thatFileIsnTAValidBackup =>
      'Diese Datei ist kein gültiges Backup.';

  @override
  String get pickABackup => 'Backup wählen';

  @override
  String get couldnTReadThatBackupFile =>
      'Diese Backup-Datei konnte nicht gelesen werden.';

  @override
  String get restoreComplete => 'Wiederherstellung fertig';

  @override
  String get saveToAFile => 'In Datei speichern';

  @override
  String get saveABackupFileToYourDownloadsFolder =>
      'Backup-Datei im Downloads-Ordner speichern';

  @override
  String get backUpToCloud => 'In die Cloud sichern';

  @override
  String get saveACopyToYourAccountNeedsSignIn =>
      'Kopie aufs Konto · Anmeldung nötig';

  @override
  String get restoreFromAFile => 'Aus Datei wiederherstellen';

  @override
  String get pickABackupFileYouSavedEarlier =>
      'Eine früher gespeicherte Backup-Datei wählen';

  @override
  String get restoreFromCloud => 'Aus der Cloud wiederherstellen';

  @override
  String get bringBackYourLatestCloudBackup =>
      'Dein letztes Cloud-Backup zurückholen';

  @override
  String get episodesYouDownloadAppearHere =>
      'Folgen, die du lädst, erscheinen hier';

  @override
  String get deleteAllEpisodes => 'Alle Folgen löschen';

  @override
  String get deleteAllDownloads => 'Alle Downloads löschen?';

  @override
  String get deleteAll => 'Alles löschen';

  @override
  String get changeDownloadFolder => 'Download-Ordner ändern';

  @override
  String get savingTo => 'Speichern unter';

  @override
  String get needsAFileManagerAppOnTheTV =>
      'Braucht eine Dateimanager-App auf der TV';

  @override
  String get downloadLocation => 'Download-Ort';

  @override
  String get novelChaptersYouDownloadAppearHere =>
      'Roman-Kapitel, die du lädst, erscheinen hier';

  @override
  String get stopDownloading => 'Download stoppen?';

  @override
  String get keepGoing => 'Weiter';

  @override
  String get stopAll => 'Alles stoppen';

  @override
  String get searchDownloads => 'Downloads suchen';

  @override
  String get deleteAllChapters => 'Alle Kapitel löschen';

  @override
  String get deleteAllChapters2 => 'Alle Kapitel löschen?';

  @override
  String get chapter => 'Kapitel';

  @override
  String get downloadSettings => 'Download-Einstellungen';

  @override
  String get parallelDownloads => 'Parallele Downloads';

  @override
  String get connectionsPerDownload => 'Verbindungen pro Download';

  @override
  String get novels => 'Romane';

  @override
  String get noDownloadsMatchYourSearch =>
      'Keine Downloads passen zu deiner Suche';

  @override
  String get collapseAll => 'Alle zuklappen';

  @override
  String get requestedControl => 'Steuerung angefragt';

  @override
  String get noParticipantsYet => 'Noch keine Teilnehmer';

  @override
  String get guest => 'Gast';

  @override
  String get wantsControl => 'Will die Steuerung';

  @override
  String get giveControl => 'Steuerung geben';

  @override
  String get hostControlsPlayback => 'Host steuert die Wiedergabe';

  @override
  String get requestControl => 'Steuerung anfragen';

  @override
  String get inviteCopied => 'Einladung kopiert';

  @override
  String get roomChat => 'Raum-Chat';

  @override
  String get noMessagesYet => 'Noch keine Nachrichten';

  @override
  String get message => 'Nachricht…';

  @override
  String get invite => 'Einladen';

  @override
  String get watchTogether => 'Zusammen schauen';

  @override
  String get createARoom => 'Raum erstellen';

  @override
  String get joinWithACode => 'Mit Code beitreten';

  @override
  String get roomNotFound => 'Raum nicht gefunden';

  @override
  String get enterRoomCode => 'Raumcode eingeben';

  @override
  String get eGABC234 => 'z. B. ABC234';

  @override
  String get hostIsChoosing => 'Host wählt…';

  @override
  String get youLlStartWatchingAutomaticallyWhenTheHostPlaysSomething =>
      'Du schaust automatisch mit, wenn der Host etwas startet.';

  @override
  String get participants => 'Teilnehmer';

  @override
  String get signInToUseWatchParty => 'Anmelden, um Watchparty zu nutzen';

  @override
  String get youReAlreadyInAParty => 'Du bist schon in einer Watchparty';

  @override
  String get watchTogether2 => 'Zusammen schauen';

  @override
  String get createAPartyAndInviteFriendsOrJoinAnExistingOneWithACode =>
      'Watchparty erstellen und Freunde einladen, oder mit Code einer bestehenden beitreten.';

  @override
  String get aniyomiIsnTAvailableOnThisDevice =>
      'Aniyomi ist auf diesem Gerät nicht verfügbar.';

  @override
  String get installed => 'Installiert';

  @override
  String get repositories => 'Repos';

  @override
  String get languages => 'Sprachen';

  @override
  String get addAniyomiRepo => 'Aniyomi-Repo hinzufügen';

  @override
  String get noAniyomiSourcesInstalled => 'Keine Aniyomi-Quellen installiert.';

  @override
  String get removeRepo => 'Repo entfernen?';

  @override
  String get noAniyomiReposAddedYetNPressAddAniyomiRepoToAddOne =>
      'Noch keine Aniyomi-Repos.\\n„Aniyomi-Repo hinzufügen“ drücken, um eins hinzuzufügen.';

  @override
  String get addRepository => 'Repo hinzufügen';

  @override
  String get searchNovelSources => 'Roman-Quellen suchen';

  @override
  String get noSourcesInstalledYet => 'Noch keine Quellen installiert.';

  @override
  String get addNovelRepo => 'Roman-Repo hinzufügen';

  @override
  String get removeRepository => 'Repo entfernen';

  @override
  String get noSourcesInThisRepo => 'Keine Quellen in diesem Repo.';

  @override
  String get addRepo => 'Repo hinzufügen';

  @override
  String get noProvidersInstalled => 'Keine Anbieter installiert.';

  @override
  String get noSourcesInThisRepoYet => 'Noch keine Quellen in diesem Repo.';

  @override
  String get leaveBlankToUseTheRepoSOwnName =>
      'Leer lassen, um den eigenen Namen des Repos zu nutzen';

  @override
  String get addCloudStreamRepo => 'CloudStream-Repo hinzufügen';

  @override
  String get noCloudStreamSourcesInstalled =>
      'Keine CloudStream-Quellen installiert.';

  @override
  String get cloudstream => 'Cloudstream';

  @override
  String get sourceSettings => 'Quellen-Einstellungen';

  @override
  String get otherSettings => 'Weitere Einstellungen';

  @override
  String get otherSettingsSubtitle =>
      'Diese Quelle hat Einstellungen, die wir hier noch nicht anzeigen können';

  @override
  String get sourceDomain => 'Quellen-Domain';

  @override
  String get sourceDomainHint =>
      'Leer lassen, um die eigene Domain der Quelle zu verwenden.';

  @override
  String resetSourceDataConfirm(String name) {
    return '${name}s gespeicherte Daten zurücksetzen? Dadurch werden die gespeicherten Einstellungen, der Login und die Cookies gelöscht. Deine Liste, dein Verlauf und deine Downloads bleiben unberührt.';
  }

  @override
  String get removeRepository2 => 'Repo entfernen?';

  @override
  String get removeThisRepositoryAndItsSources =>
      'Dieses Repo und seine Quellen entfernen?';

  @override
  String get removed => 'Entfernt';

  @override
  String get alreadyUpToDate => 'Bereits aktuell';

  @override
  String get removeRepo2 => 'Repo entfernen';

  @override
  String get noInstallableSourcesFoundInThisRepo =>
      'Keine installierbaren Quellen in diesem Repo.';

  @override
  String get thisRemovesTheSourceFromYourInstalledList =>
      'Das entfernt die Quelle aus deiner Installationsliste.';

  @override
  String get addCSRepo => 'CS-Repo hinzufügen';

  @override
  String get cloudstreamIsnTAvailableOnThisDevice =>
      'CloudStream ist auf diesem Gerät nicht verfügbar.';

  @override
  String get checkUpdates => 'Updates prüfen';

  @override
  String get pasteACloudStreamRepositoryURL => 'CloudStream-Repo-URL einfügen.';

  @override
  String get reTest => 'Erneut testen';

  @override
  String get noEnabledSourcesToTest => 'Keine aktiven Quellen zum Testen.';

  @override
  String get notSearched => 'Nicht gesucht';

  @override
  String get thisSourceHasNoSettings => 'Diese Quelle hat keine Einstellungen';

  @override
  String get resetToDefaults => 'Auf Standard zurück';

  @override
  String get providerSettings => 'Anbieter-Einstellungen';

  @override
  String get openThisSourceSOwnSettingsEGServerLanguage =>
      'Eigene Einstellungen dieser Quelle öffnen (z. B. Server, Sprache)';

  @override
  String get theProviderWillBeRemovedFromYourInstalledSources =>
      'Der Anbieter wird aus deinen installierten Quellen entfernt.';

  @override
  String get addMihonRepo => 'Mihon-Repo hinzufügen';

  @override
  String get addTsundokuRepo => 'Tsundoku-Repo hinzufügen';

  @override
  String get addIReaderRepo => 'IReader-Repo hinzufügen';

  @override
  String get noTsundokuReposAddedYetNTapAddTsundokuRepoToAddOne =>
      'Noch keine Tsundoku-Repos.\\nTippe auf \"Tsundoku-Repo hinzufügen\".';

  @override
  String get noIReaderReposAddedYetNTapAddIReaderRepoToAddOne =>
      'Noch keine IReader-Repos.\\nTippe auf \"IReader-Repo hinzufügen\".';

  @override
  String get noMihonReposAddedYetNTapAddMihonRepoToAddOne =>
      'Noch keine Mihon-Repos.\\n„Mihon-Repo hinzufügen“ tippen, um eins hinzuzufügen.';

  @override
  String get n1Update => '1 Update';

  @override
  String get noExtensionsFoundInThisRepo =>
      'Keine Erweiterungen in diesem Repo gefunden.';

  @override
  String get thisRemovesTheExtensionFromYourInstalledSources =>
      'Das entfernt die Erweiterung aus deinen installierten Quellen.';

  @override
  String get noMihonSourcesInstalled => 'Keine Mihon-Quellen installiert.';

  @override
  String get noTsundokuSourcesInstalled =>
      'Keine Tsundoku-Quellen installiert.';

  @override
  String get noIReaderSourcesInstalled => 'Keine IReader-Quellen installiert.';

  @override
  String get noAniyomiReposAddedYetNTapAddAniyomiRepoToAddOne =>
      'Noch keine Aniyomi-Repos.\\n„Aniyomi-Repo hinzufügen“ tippen, um eins hinzuzufügen.';

  @override
  String get clearAll => 'Alles leeren';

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
  String get nothingWatchedYet => 'Noch nichts geschaut';

  @override
  String get nothingReadYet => 'Noch nichts gelesen';

  @override
  String get checkingForNewEpisodes => 'Suche nach neuen Folgen…';

  @override
  String get checkNow => 'Jetzt prüfen';

  @override
  String get turnOff => 'Ausschalten';

  @override
  String get joinBetaUpdates => 'Beta-Updates mitmachen?';

  @override
  String get joinBeta => 'Beta mitmachen';

  @override
  String get whatSNew => 'Was ist neu';

  @override
  String get categories => 'Kategorien';

  @override
  String get moviesSeries2 => 'Filme/Serien';

  @override
  String get longPressASourceToPinItToTheTop =>
      'Quelle gedrückt halten, um sie oben anzuheften';

  @override
  String get searchSources => 'Quellen suchen';

  @override
  String get justLook => 'Nur ansehen';

  @override
  String get moveProgressHere => 'Fortschritt hierher';

  @override
  String get newAniListList => 'Neue AniList-Liste';

  @override
  String get rewatchingFavourites => 'Erneut ansehen, Favoriten, …';

  @override
  String get anilistCustomLists => 'AniList-eigene Listen';

  @override
  String get savedToYourAniListAccount =>
      'Auf deinem AniList-Konto gespeichert';

  @override
  String get newList => 'Neue Liste';

  @override
  String get createsItOnAniList => 'Erstellt sie auf AniList';

  @override
  String get yourTrackersDisagree => 'Deine Tracker sind uneins';

  @override
  String get applyingSetsThemAllToTheNumberBelow =>
      'Übernehmen setzt alle auf die Zahl darunter.';

  @override
  String get wrongTitleChangeMatch => 'Falscher Titel?  Treffer ändern';

  @override
  String get searchTheCorrectTitle => 'Richtigen Titel suchen…';

  @override
  String get noMatchesFound => 'Keine Treffer';

  @override
  String get removeFromMyList => 'Aus Meine Liste entfernen';

  @override
  String get details => 'Einzelheiten';

  @override
  String get noDescriptionAvailable => 'Keine Beschreibung vorhanden.';

  @override
  String get playWith => 'Abspielen mit…';

  @override
  String get playMirror => 'Spiegel abspielen';

  @override
  String get chooseLinkFirst => 'Choose link before playing';

  @override
  String get chooseLinkFirstSubtitle =>
      'Show the link list every time you play an episode';

  @override
  String get chooseTheSourceBeforeItStarts => 'Quelle wählen, bevor es startet';

  @override
  String get reloadLinks => 'Links neu laden';

  @override
  String get fetchFreshStreamsIfPlaybackKeepsFailing =>
      'Frische Streams holen, wenn die Wiedergabe weiter scheitert';

  @override
  String get alsoUpdatesYourConnectedTrackers =>
      'Aktualisiert auch deine verbundenen Tracker';

  @override
  String get markThisAndAllAboveAsWatched =>
      'Diesen und alle darüber als gesehen markieren';

  @override
  String get playThisEpisodeWith => 'Diese Folge abspielen mit';

  @override
  String get builtInPlayer => 'Eingebauter Player';

  @override
  String get mpvPlayer => 'mpv';

  @override
  String get otherApps => 'Andere Apps';

  @override
  String get seeAll2 => 'Alle anzeigen';

  @override
  String get webView => 'WebView';

  @override
  String get openInBrowser => 'Im Browser öffnen';

  @override
  String get markAsRead => 'Mark as read';

  @override
  String get copyLink => 'Link kopieren';

  @override
  String get removeTracking => 'Tracking entfernen';

  @override
  String get noTrackersConnectedNConnectOneInSettingsConnections =>
      'Keine Tracker verbunden.\\nEinen in Einstellungen → Verbindungen verbinden.';

  @override
  String get syncAllAtOnce => 'Alles auf einmal syncen';

  @override
  String get addTracking => 'Tracking hinzufügen';

  @override
  String get addToYourList => 'Zu deiner Liste';

  @override
  String get removeFromList => 'Von der Liste entfernen';

  @override
  String get customLists => 'Eigene Listen';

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
  String get notInAny => 'In keiner';

  @override
  String get status2 => 'Status';

  @override
  String get applyChanges => 'Änderungen übernehmen';

  @override
  String get navigationBar => 'Navigationsleiste';

  @override
  String get navigationBarSubtitle =>
      'Welche Tabs angezeigt werden und in welcher Reihenfolge';

  @override
  String get navDockBehavior => 'Dock behavior';

  @override
  String get keepDockExpanded => 'Keep dock expanded';

  @override
  String get keepDockExpandedSubtitle =>
      'Keep the labels visible while scrolling';

  @override
  String connectedCount(int count) {
    return '$count verbunden';
  }

  @override
  String get syncLibraryAlreadySynced =>
      'Deine Bibliothek ist bereits mit diesem Konto synchronisiert.';

  @override
  String syncLibraryPushed(int history, int list) {
    return '$history Verlauf + $list Listeneinträge mit deinem Konto synchronisiert.';
  }

  @override
  String navTabsOnBar(int count, int max) {
    return 'Auf der Leiste · $count/$max';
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
  String get navTabsNotShown => 'Nicht angezeigt';

  @override
  String get navTabsEveryTabOnBar => 'Alle Tabs befinden sich in der Leiste.';

  @override
  String get searchMovesToHomeInZMode =>
      'Search moves to the top of Home in Z Mode.';

  @override
  String navTabsHelp(int minTabs, int maxTabs) {
    return 'Ziehen Sie die Elemente, um sie neu anzuordnen. $minTabs–$maxTabs Tabs passen in die Leiste.\n\nDas Profil ist angeheftet, da es der einzige Weg zu den Einstellungen ist – würde man es ausblenden, gäbe es keinen Weg zurück zu diesem Bildschirm. Der Sendeplan wird nur im Streaming-Modus angezeigt; während des Lesens wird kein Sendeplan angezeigt.';
  }

  @override
  String get navTabsStreamingOnly => 'Nur Streaming';

  @override
  String get navTabsRemove => 'Entfernen';

  @override
  String navTabsKeepMinTabs(int min) {
    return 'Halten Sie mindestens $min Tabs bereit';
  }

  @override
  String get navTabsAdd => 'Hinzufügen';

  @override
  String get navTabsBarFull => 'Die Bar ist voll';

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
    return 'Hinzugefügt — $count CloudStream-Quelle(n) verfügbar';
  }

  @override
  String failedToAddRepository(String error) {
    return 'Repository konnte nicht hinzugefügt werden: $error';
  }

  @override
  String get repositoryUrlLabel => 'Repository-URL';

  @override
  String noResultsFor(String query) {
    return 'Keine Ergebnisse für \"$query\"';
  }

  @override
  String get yourSavedTitles => 'Ihre gespeicherten Titel';

  @override
  String myListPlusTrackers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'trackers',
      one: 'tracker',
    );
    return 'Meine Liste + $count $_temp0';
  }

  @override
  String get sort => 'Sortieren';

  @override
  String get shuffle => 'Zufällig auswählen';

  @override
  String get giveItAName => 'Gib ihm einen Namen';

  @override
  String get youAlreadyHaveThatOne => 'Das hast du schon.';

  @override
  String get thatNameIsTaken => 'Dieser Name ist bereits vergeben.';

  @override
  String get notConnected => 'Nicht verbunden';

  @override
  String connectedWithViewer(String name) {
    return 'Verbunden · $name';
  }

  @override
  String get allTypes => 'Alle Arten';

  @override
  String get nothingHereInThisFilter => 'In diesem Filter ist nichts.';

  @override
  String get noMangaHereInThisFilter =>
      'In diesem Filter sind keine Mangas enthalten.';

  @override
  String get noNovelsHereInThisFilter =>
      'In diesem Filter sind keine Romane enthalten.';

  @override
  String get mangaYouAddAppearHere =>
      'Hier erscheinen die Manga, die du hinzufügst.';

  @override
  String get novelsYouAddAppearHere =>
      'Die von Ihnen hinzugefügten Romane erscheinen hier.';

  @override
  String get relations => 'Beziehungen';

  @override
  String get overview => 'Overview';

  @override
  String get director => 'Director';

  @override
  String get writer => 'Writer';

  @override
  String get characters => 'Figuren';

  @override
  String get noCastInformation => 'Keine Besetzungsinformationen';

  @override
  String get noRelatedTitles => 'Keine verwandten Titel';

  @override
  String get markedAsWatched => 'Als beobachtet markiert';

  @override
  String get markedUnwatched => 'Als ungesehen markiert';

  @override
  String markedEpisodesAsWatched(int count) {
    return ' $count Folgen als gesehen markiert';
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
    return ' $count Kapitel herunterladen?';
  }

  @override
  String get cachedSourceJsFiles => 'Zwischengespeicherte Quelldateien (.js)';

  @override
  String disconnectTrackerQuestion(String name) {
    return 'Verbindung trennen $name?';
  }

  @override
  String trackerDisconnectBody(String name) {
    return 'Die automatische Synchronisierung wird beendet. Ihr $name -Konto bleibt unverändert – Sie können sich jederzeit wieder verbinden.';
  }

  @override
  String connectedAs(String name) {
    return 'Verbunden als $name';
  }

  @override
  String trackerConnectionCanceled(String name) {
    return '$name Verbindung abgebrochen';
  }

  @override
  String connectTracker(String name) {
    return 'Verbinden $name';
  }

  @override
  String get connectingEllipsis => 'Verbinden...';

  @override
  String updateTrackerAsYouWatch(String name) {
    return 'Aktualisiere $name während du zuschaust';
  }

  @override
  String findingTitle(String title) {
    return 'Suche \"$title\"…';
  }

  @override
  String titleIsntOnThisSource(String title) {
    return '\"$title\" ist nicht in dieser Quelle enthalten';
  }

  @override
  String couldntOpenTitle(String title) {
    return '\"$title\" konnte nicht geöffnet werden';
  }

  @override
  String get noWebPageForThisSource =>
      'Für diese Quelle ist keine Webseite verfügbar.';

  @override
  String get couldNotOpenSourceSite =>
      'Die Quellseite konnte nicht geöffnet werden.';

  @override
  String notificationsOffFor(String title) {
    return 'Benachrichtigungen für \"$title\" deaktiviert';
  }

  @override
  String youllBeNotifiedOfNewEpisodesFor(String title) {
    return 'Sie werden über neue Folgen von \"$title\" benachrichtigt.';
  }

  @override
  String youllBeNotifiedOfNewChaptersFor(String title) {
    return 'Sie werden über neue Kapitel von \"$title\" benachrichtigt.';
  }

  @override
  String get external => 'Extern';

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
  String get continueLabel => 'Weitermachen';

  @override
  String continueEpisode(int episode) {
    return 'Weiter E$episode';
  }

  @override
  String get noEpisodesToDownload => 'Keine Folgen zum Herunterladen';

  @override
  String get addedToDownloads => 'Zu den Downloads hinzugefügt';

  @override
  String downloadingNEpisodes(int count) {
    return ' $count Folgen werden heruntergeladen';
  }

  @override
  String get addToMyList => 'Zu meiner Liste hinzufügen';

  @override
  String get notifyOnNewChapters => 'Benachrichtige über neue Kapitel';

  @override
  String get notifyOnNewEpisodes => 'Benachrichtigen Sie uns bei neuen Folgen';

  @override
  String get allowNotificationsForAlerts =>
      'Allow notifications in Android settings to receive alerts.';

  @override
  String get syncStatusScoreProgress =>
      'Synchronisierungsstatus, Punktzahl und Fortschritt';

  @override
  String seasonCount(int count) {
    return '$count Jahreszeiten';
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
      'Diese Quelle benötigt spezielle Header, die Ihr externer Player nicht senden kann – dies geschieht mit dem integrierten Player.';

  @override
  String timerMinutes(int count) {
    return '$count Minuten';
  }

  @override
  String couldNotLoadSubtitle(String error) {
    return 'Untertitel konnte nicht geladen werden: $error';
  }

  @override
  String get speed => 'Geschwindigkeit';

  @override
  String get styledSubtitlesLibassSubtitle =>
      'Echter .ass-Styling – Schilder, Karaoke. Folge erneut öffnen, um sich zu bewerben.';

  @override
  String couldntDownloadFile(String file) {
    return ' ${file}konnte nicht heruntergeladen werden.';
  }

  @override
  String get audioNormalizationSubtitle =>
      'Gleicht die Lautstärke aus – verstärkt leise Dialoge, dämpft laute Szenen';

  @override
  String get playbackSpeed => 'Wiedergabegeschwindigkeit';

  @override
  String get quality => 'Qualität';

  @override
  String get sources => 'Quellen';

  @override
  String get normalSpeed => 'Normal';

  @override
  String get subtitles => 'Untertitel';

  @override
  String preferredLanguageColon(String name) {
    return 'Bevorzugte Sprache: $name';
  }

  @override
  String nextCount(int count) {
    return 'Weiter $count';
  }

  @override
  String allCount(int count) {
    return 'Alle $count';
  }

  @override
  String notSavedCount(int count) {
    return '$count nicht gespeichert';
  }

  @override
  String get airsIn => 'Sendezeiten';

  @override
  String get selectAll => 'Wählen Sie Alle';

  @override
  String get best => 'Am besten';

  @override
  String get direct => 'Direkt';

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
      'Die Installation läuft kapitelweise und kann daher einige Zeit dauern. Sie können den Download unter „Downloads“ anhalten.';

  @override
  String queuedChapters(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count chapters',
      one: '1 chapter',
    );
    return 'In der Warteschlange $_temp0';
  }

  @override
  String seasonNumber(int number) {
    return 'Staffel $number';
  }

  @override
  String get listView => 'Listenansicht';

  @override
  String get gridView => 'Rasteransicht';

  @override
  String get refreshingChapters => 'Erfrischende Kapitel…';

  @override
  String get refreshingEpisodes => 'Erfrischende Folgen…';

  @override
  String chapterLabel(int number) {
    return 'Kapitel $number';
  }

  @override
  String get continueBadge => 'Weitermachen';

  @override
  String get fillerBadge => 'FÜLLSTOFF';

  @override
  String get downloadUnsupported => 'Download nicht unterstützt';

  @override
  String get retryDownload => 'Download wiederholen';

  @override
  String get downloadEpisode => 'Folge herunterladen';

  @override
  String get pauseDownload => 'Download pausieren';

  @override
  String fromEpisode(int episode) {
    return 'Von E$episode';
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
    return 'Episode $number, $title';
  }

  @override
  String searchColon(String query) {
    return 'Suche: $query';
  }

  @override
  String decoderColon(String label) {
    return 'Decoder · $label';
  }

  @override
  String get megaSkipDuration => 'MegaSkip-Dauer';

  @override
  String get settingsTooltip => 'Einstellungen';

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
  String get sourceTimedOut => 'Zeitüberschreitung';

  @override
  String get blockedByTheSite => 'Von der Website blockiert';

  @override
  String get sourceCouldntBeReached => 'Nicht erreichbar';

  @override
  String get thatSourceCouldNotBeReached =>
      'Diese Quelle war nicht erreichbar.';

  @override
  String get noSourceCouldBeReached =>
      'Es konnte keine Quelle erreicht werden.';

  @override
  String andNMore(int count) {
    return 'und $count mehr';
  }

  @override
  String get tryClearingYourFiltersOrSearchDifferentTitle =>
      'Versuchen Sie, Ihre Filter zu löschen oder nach einem anderen Titel zu suchen.';

  @override
  String noModeSourcesYet(String mode) {
    return 'Noch keine $mode Quellen';
  }

  @override
  String get browseRepositories => 'Repositories durchsuchen';

  @override
  String filteredSource(String source) {
    return 'Gefiltert · $source';
  }

  @override
  String get turnAllOn => 'Alle einschalten';

  @override
  String get sortUpper => 'Sortieren';

  @override
  String get typeUpper => 'Typ';

  @override
  String get audioUpper => 'Audio';

  @override
  String get genreUpper => 'Genre';

  @override
  String get searchGroupMyLibrary => 'Meine Bibliothek';

  @override
  String get searchGroupOffline => 'Offline';

  @override
  String get genreMatchAny => 'Eines davon';

  @override
  String get genreMatchAll => 'Alle davon';

  @override
  String get filterPresets => 'Voreinstellungen';

  @override
  String get saveFilterPreset => 'Voreinstellung speichern';

  @override
  String get presetName => 'Name der Voreinstellung';

  @override
  String get movieLabel => 'Film';

  @override
  String get speakTheTitle => 'Sprich den Titel aus';

  @override
  String get signedIn => 'Angemeldet';

  @override
  String get syncYourListNav => 'Synchronisiere deine Liste';

  @override
  String get sourceNavLabel => 'Quelle';

  @override
  String get activeSourceHint => 'Aktuell';

  @override
  String clearKindHistoryTitle(String kind) {
    return 'Verlauf von $kind löschen?';
  }

  @override
  String clearKindHistoryBody(String noun, String kind) {
    return 'Dadurch werden alle $noun aus Ihrem $kind Verlauf entfernt. Ihr übriger Verlauf, Ihre Liste und Ihre Downloads bleiben unberührt.';
  }

  @override
  String get showsYouWatchWillAppearHere =>
      'Die Sendungen, die Sie ansehen, werden hier angezeigt, sodass Sie dort weitermachen können, wo Sie aufgehört haben.';

  @override
  String get mangaYouReadWillAppearHere =>
      'Die Mangas, die du liest, werden hier angezeigt, sodass du dort weitermachen kannst, wo du aufgehört hast.';

  @override
  String get novelsYouReadWillAppearHere =>
      'Die von Ihnen gelesenen Romane werden hier angezeigt, sodass Sie dort weitermachen können, wo Sie aufgehört haben.';

  @override
  String episodeWatchedPct(int number, int percent) {
    return 'Folge $number · $percent% angesehen';
  }

  @override
  String percentWatched(int percent) {
    return '$percent% angesehen';
  }

  @override
  String addSourceFromProvidersHint(String content) {
    return 'Fügen Sie eine Quelle aus der Liste der Anbieter hinzu, und Ihr $content wird hier angezeigt.';
  }

  @override
  String continueDotEpisode(int episode) {
    return 'Weiter · E$episode';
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
  String get logOutQuestion => 'Ausloggen?';

  @override
  String get contentShows => 'Sendungen';

  @override
  String get contentManga => 'Manga';

  @override
  String get contentNovels => 'Romane';

  @override
  String get historyKindWatch => 'Betrachten';

  @override
  String get historyKindManga => 'Manga';

  @override
  String get historyKindNovel => 'ROMAN';

  @override
  String get historyNounShow => 'Zeigen';

  @override
  String get historyNounMangaItem => 'Manga';

  @override
  String get historyNounNovelItem => 'ROMAN';

  @override
  String get qualityAndAudio => 'Qualität & Audio';

  @override
  String get sectionPlayer => 'Spieler';

  @override
  String get sectionGestures => 'Gesten';

  @override
  String get sectionCache => 'Zwischenspeicher';

  @override
  String get gestures => 'Gesten';

  @override
  String get cache => 'Zwischenspeicher';

  @override
  String get social => 'Sozial';

  @override
  String get appSection => 'App';

  @override
  String get team => 'Team';

  @override
  String get communityContributors => 'Community-Mitwirkende';

  @override
  String get accentColour => 'Akzentfarbe';

  @override
  String get display => 'Anzeige';

  @override
  String get appIcon => 'App-Symbol';

  @override
  String get splashStyle => 'Splash';

  @override
  String get splashStyleBlurb => 'What plays while the app starts up.';

  @override
  String get currentLocation => 'Aktueller Standort';

  @override
  String get availableDrives => 'Verfügbare Laufwerke';

  @override
  String get dataSection => 'Daten';

  @override
  String get modeLabel => 'Modus';

  @override
  String get tapAZoneToChangeIt => 'Tippe auf eine Zone, um sie zu ändern.';

  @override
  String get supportTitle => 'Unterstützung';

  @override
  String enjoyingApp(String appName) {
    return 'Gefällt Ihnen $appName?';
  }

  @override
  String donateBlurb(String appName) {
    return '$appName ist kostenlos und werbefrei. Wenn es sich einen Platz auf Ihrem Startbildschirm verdient hat, hilft Ihnen ein kleiner Tipp, die App weiterzuentwickeln – für neue Funktionen, Fehlerbehebungen und schnellere Updates. Jeder Beitrag ist willkommen. Vielen Dank! ♥';
  }

  @override
  String get upiIdCopied => 'UPI-ID kopiert';

  @override
  String get upiIndia => 'UPI · Indien';

  @override
  String get askBeforeJumpingSubtitle =>
      'Wenn Sie etwas anderes öffnen als die Stelle, an der Sie aufgehört haben, können Sie es sich ansehen, ohne Ihren Fortschritt zu unterbrechen.';

  @override
  String get autoTrackSubtitle =>
      'Aktualisiere AniList, MyAnimeList und Simkl während des Schauens. Im Modus „Aus“ kannst du Titel weiterhin manuell verfolgen.';

  @override
  String get closeConfirmationAsk =>
      'Fragen Sie, bevor Sie den Spieler verlassen.';

  @override
  String get closeConfirmationDirect => 'Sofort verlassen';

  @override
  String get closeConfirmationDoubleBack =>
      'Drücken Sie zweimal die Zurück-Taste, um zu beenden.';

  @override
  String get autoSkipFillerSubtitle =>
      'Überspringe die Füllersequenzen beim Wechsel zur nächsten Folge (nur im Anime).';

  @override
  String get playTrailersInHDSubtitle =>
      'Bis zu 1080p, sofern verfügbar – ansonsten Standardauflösung. Verbraucht mehr Daten.';

  @override
  String get nativeTvPlayerSubtitle =>
      'Empfohlen. Nur deaktivieren, wenn Sie den alten Player bevorzugen.';

  @override
  String get softwareAudioSubtitle =>
      'Nur einschalten, wenn Dolby/DTS-Audio stummgeschaltet ist – kann auf manchen Fernsehern instabil sein.';

  @override
  String get playerInfoOff => 'AUS';

  @override
  String playerInfoFieldsCount(int count) {
    return '$count Felder (ⓘ-Schaltfläche)';
  }

  @override
  String downloadingPercent(int percent) {
    return 'Herunterladen… $percent%';
  }

  @override
  String get tapToDownloadShaders =>
      'Tippen Sie hier, um die Shader herunterzuladen (~0,8 MB).';

  @override
  String get noOtherVideoAppsFound =>
      'Es wurden keine weiteren Video-Apps gefunden. Installieren Sie MX Player, VLC, mpv, Just Player oder Next Player.';

  @override
  String get externalApp => 'Externe App';

  @override
  String get noSubsResumeSuffix => '• keine Unterzeichner/Lebenslauf';

  @override
  String get pickWhatShowsOverVideo =>
      'Wählen Sie aus, was über dem Video angezeigt werden soll (erscheint zusammen mit den Steuerelementen). Ähnlich wie die „Statistiken für Nerds“ auf YouTube.';

  @override
  String get styledSubtitlesLibassSubtitlePlayback =>
      'Echter .ass-Stil – Schriftarten, Positionen, Karaoke, Schilder. Ideal für Anime. Gilt ab der nächsten Folge.';

  @override
  String get subtitleStyleSubtitle =>
      'Schriftart, Farbe, Kontur, Deckkraft, Größe, Position – mit Live-Vorschau';

  @override
  String get keySavedOnlineSearchEnabled =>
      'Schlüssel gespeichert – Online-Suche aktiviert';

  @override
  String get incognitoModeBlurb =>
      'Solange die Funktion aktiviert ist, werden Suchanfragen, Wiedergabeverlauf, Tracker-Scrobbling und Discord-Präsenz pausiert – es wird nichts aufgezeichnet, bis Sie sie deaktivieren.';

  @override
  String get enableNsfwSourcesBody =>
      'Hier werden Quellen mit der Kennzeichnung „18+“ in der Quellenliste und im Umschalter angezeigt. Aktivieren Sie diese Funktion nur, wenn Sie Inhalte für Erwachsene sehen möchten.';

  @override
  String get showNsfwAniyomiSourcesBody =>
      'Hier werden Aniyomi-Erweiterungen angezeigt, die in der Quellenliste und im Umschalter als 18+ gekennzeichnet sind. Aktivieren Sie diese Option nur, wenn Sie Inhalte für Erwachsene sehen möchten.';

  @override
  String get sourcesMarked18Hidden =>
      'Quellen mit der Kennzeichnung 18+ bleiben in der Quellenliste und im Quellenumschalter ausgeblendet, es sei denn, diese Option ist aktiviert.';

  @override
  String get syncProgressAsYouWatch =>
      'Der Fortschritt wird während des Ansehens synchronisiert.';

  @override
  String get connectionsBlurb =>
      'Synchronisieren Sie Ihren Wiedergabefortschritt und den Listenstatus mit Ihren Konten. Anime wird mit allen drei Konten synchronisiert; Filme und Serien mit Simkl.';

  @override
  String get connectDiscord => 'Verbinde dich mit Discord';

  @override
  String get signInSoYourStatusCanShow =>
      'Melde dich an, damit dein Status in deinem Profil angezeigt werden kann.';

  @override
  String get disconnectDiscordBody =>
      'Rich Presence wird deaktiviert und dein Token von diesem Gerät entfernt. Dein Discord-Konto bleibt unverändert – du kannst dich jederzeit wieder verbinden.';

  @override
  String get discordPresenceBlurb =>
      'Shows \"Watching <title> • Episode N\" (and what you\'re browsing) on your Discord profile while the app is open. Uses your Discord login, stored only on this device. Turn off anytime.';

  @override
  String get github => 'GitHub';

  @override
  String get telegram => 'Telegramm';

  @override
  String get accentColourBlurb =>
      'Die Hervorhebungsfarbe, die für Schaltflächen, Chips, Fortschrittsanzeigen und ausgewählte Elemente verwendet wird.';

  @override
  String get appIconBlurb =>
      'Das Symbol auf Ihrem Startbildschirm. Hutatsu wird geschlossen, wenn Sie es ändern – Android muss den Launcher-Eintrag austauschen.';

  @override
  String useTheIcon(String label) {
    return 'Das Symbol $label verwenden?';
  }

  @override
  String get useTheIconBody =>
      'Hutatsu wird geschlossen, damit Android das neue Symbol anwenden kann. Öffnen Sie es anschließend wieder von Ihrem Startbildschirm aus.\n\nFalls sich Hutatsu in einem Ordner oder im Dock befindet, müssen Sie es möglicherweise erneut hinzufügen.';

  @override
  String get animRise => 'Erheben';

  @override
  String get animRiseDesc => 'Liftings und Fades in';

  @override
  String get animFade => 'Verblassen';

  @override
  String get animFadeDesc => 'Blendet ein, keine Bewegung';

  @override
  String get animZoom => 'Zoomen';

  @override
  String get animZoomDesc => 'Skaliert sich nach oben, wie es scheint';

  @override
  String get usedInVerticalMode =>
      'Wird im vertikalen Modus verwendet, wobei das Kapitel ein durchgehender Streifen ist.';

  @override
  String get usedWhenPagesTurn =>
      'Wird verwendet, wenn die Seiten nach links und rechts geblättert werden. Im Rechts-nach-links-Modus werden die beiden Seiteneinteilungen vertauscht.';

  @override
  String get openPullRequestOnGitHub =>
      'Erstelle einen Pull Request auf GitHub und dein Name erscheint automatisch hier.';

  @override
  String get onThisDevice => 'Auf diesem Gerät';

  @override
  String get newDownloadsSaveHere =>
      'Neue Downloads werden hier gespeichert. Abgeschlossene Downloads bleiben an ihrem Speicherort.';

  @override
  String get torrentsOffWifiBlurb =>
      'Aus = Torrents funktionieren nur über WLAN (spart mobiles Datenvolumen). Das Streamen eines Torrents verbraucht viele Daten.';

  @override
  String get everyControlIsOnABar =>
      'Alle Bedienelemente befinden sich auf einer Leiste.';

  @override
  String get nothingHereMoveControl =>
      'Hier ist nichts – verschieben Sie ein Steuerelement mit der Funktion „Verschieben“.';

  @override
  String get playerControlsHelp =>
      'Ziehen Sie die Elemente in der Leiste, um sie neu anzuordnen. Verwenden Sie „Verschieben“, um ein Steuerelement an eine andere Position zu verschieben. Ausgeblendete Steuerelemente sind weiterhin im Menü „⋮ Mehr“ im Player verfügbar.\n\nZurück, Sperren und Einstellungen sind in der oberen Leiste fest angeordnet, und der Titel der Sendung befindet sich ebenfalls in dieser Zeile – je mehr Elemente Sie dort platzieren, desto weniger Platz bleibt für den Titel.';

  @override
  String topBarFull(String label) {
    return '$label (vollständig)';
  }

  @override
  String get apiKeyLabel => 'API-Schlüssel';

  @override
  String secondsShort(int count) {
    return '${count}s';
  }

  @override
  String get gotIt => 'Habe es';

  @override
  String signInToAction(String action) {
    return 'Melden Sie sich bei ${action}an.';
  }

  @override
  String get cloudBackupFailed =>
      'Die Cloud-Sicherung ist fehlgeschlagen. Überprüfen Sie Ihre Internetverbindung. Sollte die Sicherung weiterhin fehlschlagen, ist der Cloud-Speicher möglicherweise noch nicht eingerichtet.';

  @override
  String restoreFailed(String error) {
    return 'Wiederherstellung fehlgeschlagen: $error';
  }

  @override
  String get noBackupFilesOnDevice =>
      'Auf diesem Gerät wurden keine Sicherungsdateien gefunden. Erstellen Sie zuerst eine Sicherungsdatei oder verwenden Sie die Option „Aus der Cloud wiederherstellen“.';

  @override
  String get backupScreenBlurb =>
      'Speichern Sie Ihre Quellen, Listen und Einstellungen – entweder in einer Datei auf Ihrem Gerät oder in Ihrem Hutatsu-Konto. Durch das Wiederherstellen werden lediglich die gespeicherten Daten wiederhergestellt; bereits vorhandene Daten werden niemals gelöscht.';

  @override
  String get includeInTheBackup => 'In die Sicherung aufnehmen';

  @override
  String get sourcesAndRepos => 'Quellen & Repositories';

  @override
  String get installedSourcesAndRepoLinks =>
      'Installierte Quellen und ihre Repository-Links';

  @override
  String get libraryBundle => 'Bibliothek';

  @override
  String get myListAndContinueWatching => 'Meine Liste und weiterschauen';

  @override
  String get appSettingsBundle => 'App Einstellungen';

  @override
  String get notificationsBundle => 'Notifications';

  @override
  String get subscribedShowsAndNotifications =>
      'Subscribed shows and your notifications list';

  @override
  String get playerSubtitlesQualityPreferences =>
      'Player, Untertitel, Qualität und Einstellungen';

  @override
  String lastCloudBackup(String when) {
    return 'Letzte Cloud-Sicherung: $when';
  }

  @override
  String get never => 'Niemals';

  @override
  String restoredColon(String names) {
    return 'Wiederhergestellt: $names.';
  }

  @override
  String couldnTReinstall(String failures) {
    return 'Neuinstallation fehlgeschlagen:\n$failures';
  }

  @override
  String onLatestVersion(String versionSuffix) {
    return 'Sie verwenden die neueste Version$versionSuffix.';
  }

  @override
  String get joinBetaUpdatesBody =>
      'Sie erhalten frühzeitig Vorabversionen. Diese können instabil sein – sollte eine Version Probleme bereiten, deaktivieren Sie diese Option einfach. Mit dem nächsten Update erhalten Sie dann wieder die stabile Version. Sie können die Funktion jederzeit deaktivieren.';

  @override
  String get betaUpdateAvailable => 'Beta-Update verfügbar';

  @override
  String get updateAvailable => 'Update verfügbar';

  @override
  String get startingInstaller => 'Installationsprogramm wird gestartet…';

  @override
  String get couldnTOpenInstaller =>
      'Das Installationsprogramm konnte nicht geöffnet werden. Aktivieren Sie in den Systemeinstellungen die Option „Unbekannte Apps installieren“ für Hutatsu und versuchen Sie es dann erneut.';

  @override
  String get downloadFailedCheckConnection =>
      'Download fehlgeschlagen – überprüfen Sie Ihre Verbindung und versuchen Sie es erneut.';

  @override
  String get libraryIsntSavedReconnect =>
      'Ihre Bibliothek ist noch nicht in der Cloud gespeichert. Durch das Abmelden wird sie von diesem Gerät entfernt. Stellen Sie zuerst eine neue Verbindung her, um sie zu sichern.';

  @override
  String sessionExpiredEnterPassword(String account) {
    return 'Ihre Sitzung ist abgelaufen. Geben Sie Ihr Passwort ein, um die Verbindung $account wiederherzustellen und Ihre Bibliothek zu synchronisieren.';
  }

  @override
  String get yourAccount => 'Ihr Konto';

  @override
  String get reconnecting => 'Verbindung wird wiederhergestellt...';

  @override
  String get wrongPassword => 'Falsches Passwort';

  @override
  String trackersSynced(String list) {
    return 'Tracker synchronisiert: $list';
  }

  @override
  String signInOnDevice(String device) {
    return 'Anmelden auf $device?';
  }

  @override
  String get thisTV => 'dieser Fernseher';

  @override
  String get announcements => 'Ankündigungen';

  @override
  String get subscribedShows => 'Abonnierte Sendungen';

  @override
  String get noNotificationsYet =>
      'Noch keine Benachrichtigungen. Tippe auf die Glocke bei einer Sendung, um benachrichtigt zu werden, sobald eine neue Folge erscheint.';

  @override
  String get hostBadge => 'Gastgeber';

  @override
  String controlGivenTo(String name) {
    return 'Kontrolle an $nameübergeben';
  }

  @override
  String get youReTheHost => 'Du bist der Gastgeber';

  @override
  String couldnTCreateParty(String error) {
    return 'Party konnte nicht erstellt werden: $error';
  }

  @override
  String get series => 'Serie';

  @override
  String get movie => 'Film';

  @override
  String epWithTime(String episode, String time) {
    return 'Ep $episode · $time';
  }

  @override
  String chooseChapterSemantic(String title, String subtitle) {
    return '$title, $subtitle. Kapitel auswählen';
  }

  @override
  String chapterProgress(int current, int total) {
    return 'Kapitel $current / $total';
  }

  @override
  String chapterNumber(int number) {
    return 'Kapitel $number';
  }

  @override
  String activeSourceColon(String name) {
    return 'Aktive Quelle: $name';
  }

  @override
  String settingsSemantic(String name) {
    return '$name, Einstellungen';
  }

  @override
  String get enterTheCodeShownOnTV =>
      'Geben Sie den auf Ihrem Fernseher angezeigten Code ein.';

  @override
  String get codeNotFoundExpired =>
      'Dieser Code wurde nicht gefunden – er ist möglicherweise abgelaufen.';

  @override
  String get alsoSendTrackers =>
      'Senden Sie bitte auch Ihre Tracker (AniList, MyAnimeList, Simkl).';

  @override
  String get scrollRowsOrSearch =>
      'Scrollen Sie durch die Zeilen auf der Startseite oder tippen Sie unten auf „Suchen“.';

  @override
  String get openTitleAndPlay =>
      'Öffne einen Titel und tippe auf „Abspielen“. Wähle bei einer Serie zuerst eine Folge aus.';

  @override
  String get switchSourceAtTop =>
      'Tippen Sie oben auf den Quellennamen und wechseln Sie zu einer anderen Quelle.';

  @override
  String get tapDownloadForOffline =>
      'Tippe bei einem Titel auf „Herunterladen“ – du kannst ihn später unter „Downloads“ ansehen.';

  @override
  String get faqSourceNotWorkingQ => 'Eine Quelle funktioniert nicht?';

  @override
  String get faqSourceNotWorkingA =>
      'Quellen kommen und gehen. Wechseln Sie die Quelle oben oder überprüfen Sie unter Einstellungen → Quellenstatus.';

  @override
  String get faqSubOrDubQ => 'Untertitel oder Synchronisation?';

  @override
  String get faqSubOrDubA =>
      'Verwenden Sie die Option „Untertitel/Synchronisation“ bei einem Anime-Titel.';

  @override
  String get faqDownloadsQ => 'Wo sind meine Downloads?';

  @override
  String get faqDownloadsA =>
      'Einstellungen → Downloads — jederzeit offline ansehen.';

  @override
  String get resetPasswordBody =>
      'Geben Sie Ihre E-Mail-Adresse ein, und wir senden Ihnen einen Link zum Festlegen eines neuen Passworts.';

  @override
  String get couldnTSignIn => 'Anmeldung fehlgeschlagen';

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
  String get cloudStream => 'Cloudstream';

  @override
  String installedCount(int count) {
    return '$count installiert';
  }

  @override
  String installedName(String name) {
    return 'Installiert $name';
  }

  @override
  String uninstalledName(String name) {
    return 'Deinstalliert $name';
  }

  @override
  String removedName(String name) {
    return 'Entfernt $name';
  }

  @override
  String updatedName(String name) {
    return 'Aktualisiert $name';
  }

  @override
  String installFailed(String error) {
    return 'Installation fehlgeschlagen: $error';
  }

  @override
  String uninstallFailed(String error) {
    return 'Deinstallation fehlgeschlagen: $error';
  }

  @override
  String removeFailed(String error) {
    return 'Entfernen fehlgeschlagen: $error';
  }

  @override
  String updateFailed(String error) {
    return 'Aktualisierung fehlgeschlagen: $error';
  }

  @override
  String checkFailed(String error) {
    return 'Prüfung fehlgeschlagen: $error';
  }

  @override
  String failedToAddRepo(String error) {
    return 'Repository konnte nicht hinzugefügt werden: $error';
  }

  @override
  String uninstallNameQuestion(String name) {
    return ' ${name}deinstallieren?';
  }

  @override
  String removeNameQuestion(String name) {
    return ' ${name}entfernen?';
  }

  @override
  String updateNameToVersion(String name, String version) {
    return '$name, Aktualisierung auf v$version';
  }

  @override
  String updateArrowVersion(String version) {
    return 'Update → v$version';
  }

  @override
  String get repoBaseUrl => 'Repository-Basis-URL';

  @override
  String get repoBaseUrlHint => 'https://.../repo';

  @override
  String get pluginIndexUrl => 'Plugin-Index-URL';

  @override
  String get pluginIndexUrlHint => 'https://.../plugins.min.json';

  @override
  String get manifestUrl => 'Manifest-URL';

  @override
  String get manifestUrlHint => 'https://.../index.json';

  @override
  String get repoUrl => 'Repo-URL';

  @override
  String get repoUrlHint => 'https://.../repo.json';

  @override
  String get repoUrlOrShortcodeHint => 'Repository URL or shortcode';

  @override
  String get customNameOptional => 'Benutzerdefinierter Name (optional)';

  @override
  String get leaveBlankToUseRepo =>
      'Lassen Sie dieses Feld leer, um das Repository zu verwenden.';

  @override
  String get alreadyInstalledSourcesStay =>
      'Bereits installierte Quellen aus diesem Repository bleiben installiert.';

  @override
  String get alreadyInstalledExtensionsStay =>
      'Bereits installierte Erweiterungen aus diesem Repository bleiben installiert.';

  @override
  String updateAllCount(int count) {
    return 'Aktualisiere alle ($count)';
  }

  @override
  String updatedSourcesCount(int done, String suffix) {
    return 'Aktualisierte Quelle $done $suffix';
  }

  @override
  String get slow => 'Langsam';

  @override
  String get noResults => 'Keine Ergebnisse';

  @override
  String get timedOut => 'Zeitüberschreitung';

  @override
  String get blocked => 'Verstopft';

  @override
  String get notUsable => 'Nicht brauchbar';

  @override
  String get openThisSource => 'Diese Quelle öffnen';

  @override
  String nameRemovedFromSearch(String name) {
    return '$name aus der Suche entfernt';
  }

  @override
  String connectLabel(String label) {
    return 'Verbinden $label';
  }

  @override
  String scanToLogInWith(String label) {
    return 'Scannen Sie den Code\n$label , um sich in Ihrem Browser anzumelden.';
  }

  @override
  String get anilist => 'AniList';

  @override
  String get myAnimeList => 'MyAnimeList';

  @override
  String get simkl => 'Simkl';

  @override
  String get code => 'Code';

  @override
  String get signInToBackUpToCloud => 'zurück in die Cloud';

  @override
  String get signInToRestoreFromCloud => 'Wiederherstellung aus der Cloud';

  @override
  String get signInToUseThis => 'Verwenden Sie dies';

  @override
  String get enabled => 'Ermöglicht';

  @override
  String get disabled => 'Deaktiviert';

  @override
  String sourcesCount(int count) {
    return '$count Quellen';
  }

  @override
  String removeRepoSemantic(String name) {
    return '$name, Repository entfernen';
  }

  @override
  String repoDisplaySemantic(String name) {
    return '$name,';
  }

  @override
  String entryInstalledSemantic(String name, String state) {
    return '$name, $state';
  }

  @override
  String repoSourcesCount(String name, int count) {
    return '$name, $count Quellen';
  }

  @override
  String repoRefreshSemantic(String name) {
    return '$name, Aktualisierung';
  }

  @override
  String repoUpdateAllSemantic(String name, int count) {
    return '$name, update all ($count)';
  }

  @override
  String repoRemoveSemantic(String name) {
    return '$name, entfernen';
  }

  @override
  String sourceUpdateSemantic(String name) {
    return '$name, Aktualisierung';
  }

  @override
  String sourceUninstallSemantic(String name) {
    return '$name, Deinstallieren';
  }

  @override
  String sourceInstallSemantic(String name) {
    return '$name, installieren';
  }

  @override
  String sourceSettingsSemantic(String name) {
    return '$name, Einstellungen';
  }

  @override
  String sourceRemoveSemantic(String name) {
    return '$name, entfernen';
  }

  @override
  String sourceEnabledSemantic(String name, String state) {
    return '$name, $state';
  }

  @override
  String titleInstalledCount(String title, int count) {
    return '$title, $count installiert';
  }

  @override
  String titleCheckUpdatesSemantic(String title) {
    return '$title, Aktualisierungen prüfen';
  }

  @override
  String titleRemoveRepoSemantic(String title) {
    return '$title, Repository entfernen';
  }

  @override
  String titleApplyUpdatesSemantic(String title, String what) {
    return '$title, wende ${what}an';
  }

  @override
  String get oneUpdate => '1 Aktualisierung';

  @override
  String nUpdates(int count) {
    return '$count Aktualisierungen';
  }

  @override
  String percentRead(int percent) {
    return '$percent% gelesen';
  }

  @override
  String get couldntLoadDownloadOptions =>
      'Downloadoptionen konnten nicht geladen werden';

  @override
  String selectedEpisodesOfTotal(int selected, int total) {
    return '$selected von $total Episoden';
  }

  @override
  String episodeSemantic(int number) {
    return 'Episode $number';
  }

  @override
  String get textColour => 'Textfarbe';

  @override
  String get textOpacity => 'Textopazität';

  @override
  String get outlineStyle => 'Umrissstil';

  @override
  String get ownStylingKept =>
      'Untertitel mit eigenem Stil behalten ihn, solange gestylte Untertitel aktiv sind';

  @override
  String get outlineColour => 'Konturfarbe';

  @override
  String get outlineWidth => 'Umrissbreite';

  @override
  String get positionTop => 'Spitze';

  @override
  String get positionBottom => 'Unten';

  @override
  String get subtitleSize => 'Größe';

  @override
  String get colourWhite => 'Weiß';

  @override
  String get colourYellow => 'Gelb';

  @override
  String get colourGreen => 'Grün';

  @override
  String get colourRed => 'Rot';

  @override
  String get colourBlack => 'Schwarz';

  @override
  String get tapToDownloadFont => 'Zum Herunterladen tippen';

  @override
  String get subtitleOutlineNone => 'Keiner';

  @override
  String get subtitleOutlineSoft => 'Weicher Schatten';

  @override
  String get subtitleOutlineOutline => 'Gliederung';

  @override
  String get subtitleOutlineBold => 'Fette Kontur';

  @override
  String get subtitleOutlineShadow => 'Schlagschatten';

  @override
  String get subtitleOutlineGlow => 'Glühen';

  @override
  String noSubtitlesFoundFor(String query) {
    return 'Für \"$query\" wurden keine Untertitel gefunden.';
  }

  @override
  String searchFailedWithError(String error) {
    return 'Suche fehlgeschlagen: $error';
  }

  @override
  String downloadFailedWithError(String error) {
    return 'Download fehlgeschlagen: $error';
  }

  @override
  String decreaseDelay(String label) {
    return 'Verringern $label';
  }

  @override
  String increaseDelay(String label) {
    return 'Erhöhung $label';
  }

  @override
  String alignedDelay(String offset) {
    return 'Ausgerichtet $offset';
  }

  @override
  String get subtitleSyncVoiceCaptured =>
      'Sprachaufnahme ✓ — Wiedergabe starten, bis die Untertitel angezeigt werden, dann auf „Untertitel gesehen“ tippen. (Sie können dieses Fenster in der Zwischenzeit schließen.)';

  @override
  String get subtitleSyncTextCaptured =>
      'Untertitel erfasst ✓ — tippen Sie nun auf „Stimme gehört“, wenn Sie die Zeile hören.';

  @override
  String get subtitleSyncHint =>
      'Automatische Synchronisierung: Tippen Sie, wenn Sie eine Zeile hören, und dann, wenn der Untertitel erscheint.';

  @override
  String get voiceHeard => 'Stimme gehört';

  @override
  String get subtitleSeen => 'Untertitel angezeigt';

  @override
  String get contrast => 'Kontrast';

  @override
  String get saturation => 'Sättigung';

  @override
  String get gamma => 'Gamma';

  @override
  String get hue => 'Farbton';

  @override
  String get drm => 'DRM';

  @override
  String get sourceFallback => 'Quelle';

  @override
  String get expandAll => 'Alle erweitern';

  @override
  String downloadedSummary(int count, String size) {
    return '$count heruntergeladen · $size';
  }

  @override
  String ofTotalDownloaded(int done, int total) {
    return '$done von $total';
  }

  @override
  String episodesDownloadedOfTotal(int done, int total) {
    return '$done von $total heruntergeladen';
  }

  @override
  String removeAllEpisodesOfShow(int count, String title) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count episodes',
      one: '1 episode',
    );
    return 'Alle $_temp0 von \"$title\" von diesem Gerät entfernen?';
  }

  @override
  String get mangaChaptersYouDownloadAppearHere =>
      'Die heruntergeladenen Manga-Kapitel erscheinen hier';

  @override
  String get parallelDownloadsSubtitle =>
      'Wie viele Episoden werden gleichzeitig heruntergeladen? Kapitel werden immer einzeln heruntergeladen.';

  @override
  String get connectionsPerDownloadSubtitle =>
      'Segmentverbindungen, die eine Episode nutzt, und Seiten, die in einem Kapitel gleichzeitig abgerufen werden. Höherer Wert = schneller, mehr Daten auf einmal.';

  @override
  String get savingToYourFolder => 'Wird in Ihrem Ordner gespeichert…';

  @override
  String get notAvailableOfflineYet => 'Offline noch nicht verfügbar';

  @override
  String get downloadFileGone =>
      'That file is gone — it may have been deleted outside the app';

  @override
  String get downloadQueued => 'In der Warteschlange';

  @override
  String get downloadPreparing => 'Vorbereitung…';

  @override
  String get downloadFinalizing => 'Processing…';

  @override
  String downloadPausedProgress(int percent) {
    return 'Angehalten · $percent%';
  }

  @override
  String downloadProgressPercent(int percent) {
    return '$percent%';
  }

  @override
  String downloadProgressPercentOfSize(int percent, String size) {
    return '$percent% von $size';
  }

  @override
  String get downloadCanceled => 'Abgesagt';

  @override
  String get downloadFailedStatus => 'FEHLGESCHLAGEN';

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
  String get mangaDownloads => 'Manga-Downloads';

  @override
  String get novelDownloads => 'Roman-Downloads';

  @override
  String get downloadingSection => 'Wird heruntergeladen';

  @override
  String stopAllCount(int count) {
    return 'Stoppt alle ($count)';
  }

  @override
  String clearFailedCount(int count) {
    return 'Löschen fehlgeschlagen ($count)';
  }

  @override
  String stopDownloadingBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count queued chapters',
      one: '1 queued chapter',
    );
    return 'Abbrechen $_temp0. Bereits heruntergeladene Kapitel bleiben erhalten.';
  }

  @override
  String clearedFailedCount(int count) {
    return ' $count konnte nicht gelöscht werden';
  }

  @override
  String chapterPagesProgress(int done, int total) {
    return '$done/$total Seiten';
  }

  @override
  String showTitleQueued(String title) {
    return '$title · In der Warteschlange';
  }

  @override
  String showTitleDownloading(String title) {
    return '$title · Wird heruntergeladen…';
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
    return 'Alle $_temp0 von \"$title\" von diesem Gerät entfernen?';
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
  String get deleteAllEpisodesTooltip => 'Alle Folgen löschen';

  @override
  String get deleteAllChaptersTooltip => 'Alle Kapitel löschen';

  @override
  String get cancelDownloadTooltip => 'Stornieren';

  @override
  String get removeDownloadTooltip => 'Entfernen';

  @override
  String get positionLabel => 'Position';

  @override
  String get relativeTomorrow => 'Morgen';

  @override
  String get scheduleSlotMorning => 'Morgen';

  @override
  String get scheduleSlotAfternoon => 'Nachmittag';

  @override
  String get scheduleSlotEvening => 'Abend';

  @override
  String get scheduleSlotLateNight => 'SPÄTE NACHT';

  @override
  String get nothingAiringOnThisDay => 'Heute wird nichts ausgestrahlt.';

  @override
  String get nothingReleasingOnThisDay => 'Heute wird nichts veröffentlicht.';

  @override
  String get noneOfFollowedAirOnThisDay =>
      'Keiner der Animes, die du verfolgst, wird an diesem Tag ausgestrahlt.';

  @override
  String get scheduleAired => 'Ausgestrahlt';

  @override
  String get scheduleLive => '● LIVE';

  @override
  String get scheduleSoon => 'Bald';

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
  String get scheduleNounAiring => 'Lüftung';

  @override
  String get scheduleNounReleasing => 'Freigeben';

  @override
  String seriesWithDate(String date) {
    return 'Serie · $date';
  }

  @override
  String movieWithDate(String date) {
    return 'Film · $date';
  }

  @override
  String todayWithDate(String date) {
    return 'Heute, $date';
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
      'Fügen Sie die Basis-URL des Repositorys ein – die App findet ihre Indexdatei automatisch. Ein direkter Link zu index.pb oder index.json funktioniert ebenfalls.';

  @override
  String get pasteRepoBaseUrlTsundoku =>
      'Füge die Basis-URL des Repos ein — die App findet die Indexdatei selbst. Ein Link direkt zu index.pb oder index.json geht auch.';

  @override
  String get pasteRepoBaseUrlIReader =>
      'Füge die Basis-URL des Repos ein — die App findet die Datei index.min.json selbst. Ein direkter Link zu index.min.json geht auch.';

  @override
  String get pasteRepoBaseUrlAniyomi =>
      'Fügen Sie die Basis-URL des Repos ein – die App hängt \"/index.min.json\" automatisch an.';

  @override
  String get pasteRepoBaseUrlAniyomiTv =>
      'Fügen Sie die Basis-URL des Repositorys ein – die App hängt \"/index.min.json\" automatisch an.';

  @override
  String get pasteRepoIndexJsonUrl =>
      'Fügen Sie die URL der index.json-Datei des Repos ein – die JSON-Datei, die alle Quellen im Repo auflistet, nicht die URL einer einzelnen .js-Provider-Datei.';

  @override
  String get pasteRepoIndexJsonUrlShort =>
      'Fügen Sie die URL der index.json-Datei des Repositorys ein.';

  @override
  String get pasteCloudStreamRepoUrlFull =>
      'Fügen Sie eine CloudStream-Repository-URL ein – die App lädt jede aufgelistete Quelle.';

  @override
  String get youCanAddRepoBackLater =>
      'Sie können das Repository später wieder hinzufügen.';

  @override
  String get failedToLoad => 'Fehler beim Laden';

  @override
  String failedToLoadError(String error) {
    return 'Fehler beim Laden: $error';
  }

  @override
  String get noSourceLoaded =>
      'Es wurde keine Quelle geladen – die Erweiterung ist möglicherweise inkompatibel oder der Download ist fehlgeschlagen.';

  @override
  String get repoAdded => 'Repository hinzugefügt.';

  @override
  String repoAddedWithSources(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'sources',
      one: 'source',
    );
    return 'Repository hinzugefügt — $count $_temp0';
  }

  @override
  String repoAddedWithSourcesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'sources',
      one: 'source',
    );
    return 'Repository hinzugefügt – $count $_temp0 verfügbar. Installieren Sie die gewünschten Versionen.';
  }

  @override
  String get upToDate => 'Aktuell';

  @override
  String updatedNSources(int count) {
    return 'Aktualisierte $count Quelle(n)';
  }

  @override
  String get enterManifestUrl => 'Geben Sie eine Manifest-URL ein.';

  @override
  String get approve => 'Genehmigen';

  @override
  String get changePhoto => 'Foto ändern';

  @override
  String get typingIsAPain => 'Das Tippen ist mühsam?';

  @override
  String get dontHaveAnAccount => 'Sie haben noch kein Konto?';

  @override
  String get signUp => 'Melden Sie sich an';

  @override
  String get resetLinkSent =>
      'Link zum Zurücksetzen wurde gesendet – überprüfen Sie Ihre E-Mails (und Ihren Spam-Ordner).';

  @override
  String get codeExpired => 'Code abgelaufen';

  @override
  String get somethingWentWrong => 'Etwas ist schief gelaufen';

  @override
  String get pairingCodeTimedOut =>
      'Der Kopplungscode ist abgelaufen. Bitte fordern Sie einen neuen an.';

  @override
  String get couldntStartPairing =>
      'Kopplung konnte nicht gestartet werden – überprüfen Sie Ihre Verbindung.';

  @override
  String get approvalFailed =>
      'Genehmigung fehlgeschlagen. Bitte versuchen Sie es erneut.';

  @override
  String get pickAtLeastOneTracker =>
      'Wählen Sie mindestens einen verbundenen Tracker aus.';

  @override
  String get sendFailedTryAgain =>
      'Senden fehlgeschlagen. Bitte versuchen Sie es erneut.';

  @override
  String get signUpFailed => 'Anmeldung fehlgeschlagen';

  @override
  String get invalidEmailOrPassword => 'Ungültige E-Mail oder Passwort';

  @override
  String get authenticationFailed => 'Authentifizierung fehlgeschlagen';

  @override
  String get couldNotReconnect =>
      'Verbindung konnte nicht wiederhergestellt werden.';

  @override
  String get couldntUpdatePhoto => 'Foto konnte nicht aktualisiert werden';

  @override
  String welcomeToApp(String appName) {
    return 'Willkommen bei $appName';
  }

  @override
  String onboardingTvSubtitle(String appName) {
    return '$appName enthält integrierte Quellen, sodass Inhalte sofort bereit sind. Weitere Repositorys können Sie jederzeit unter Einstellungen → Anbieter hinzufügen.';
  }

  @override
  String get onboardingBuiltInReady =>
      'Integrierte Quellen sind bereit zum Ansehen, Lesen und Hören';

  @override
  String get onboardingAddMoreAnytime =>
      'Fügen Sie jederzeit weitere Repositorys hinzu';

  @override
  String get onboardingManageProviders =>
      'Verwalten Sie Quellen jederzeit unter Einstellungen → Anbieter';

  @override
  String get providersWaitingInSettings =>
      'Fügen Sie jetzt eine Quelle hinzu oder sehen Sie sich erst einmal um – die Anbieter sind immer in den Einstellungen verfügbar.';

  @override
  String get bufferSizeLow => 'Niedrig (32 MB) – wenig RAM / Fernseher';

  @override
  String get bufferSizeDefault => 'Standard (128 MB)';

  @override
  String get bufferSizeHigh => 'Hoch (512 MB) – flüssiger';

  @override
  String get bufferLengthLow => 'Niedrig (15s) — geringer RAM / Fernseher';

  @override
  String get bufferLengthDefault => 'Standard (60 Sekunden)';

  @override
  String get bufferLengthHigh => 'Hoch (120er) — sanfter';

  @override
  String get bufferLengthMax => 'Max (300s) — längste';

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
    return 'Keine Dateiendungen entsprechen \"$query\".';
  }

  @override
  String noCloudStreamReposAddedYetTap(String add) {
    return 'Es wurden noch keine CloudStream-Repositories hinzugefügt.\nTippen Sie auf $add , um eines hinzuzufügen.';
  }

  @override
  String noCloudStreamReposAddedYetPress(String add) {
    return 'Es wurden noch keine CloudStream-Repositories hinzugefügt.\nDrücken Sie $add , um eines hinzuzufügen.';
  }

  @override
  String noProvidersMatchQuery(String query) {
    return 'Es wurden keine passenden Anbieter für \"$query\" gefunden.';
  }

  @override
  String noInstalledProvidersMatchQuery(String query) {
    return 'Es wurden keine passenden Anbieter für \"$query\" installiert.';
  }

  @override
  String noReposAddedYetTap(String add) {
    return 'Noch keine Repositories hinzugefügt.\nTippe auf $add , um eins hinzuzufügen.';
  }

  @override
  String noReposAddedYetPress(String add) {
    return 'Es wurden noch keine Repositories hinzugefügt.\nDrücken Sie $add , um eines hinzuzufügen.';
  }

  @override
  String get showingEveryInstalledProvider =>
      'Alle installierten Anbieter anzeigen';

  @override
  String get showingMangaNovelProviders => 'Manga- und Romananbieter anzeigen';

  @override
  String get mangaNovelOnly => 'Nur Manga & Roman';

  @override
  String get showAllProviders => 'Zeige alles';

  @override
  String get noMangaNovelProvidersInstalled =>
      'Es sind keine Manga-/Romananbieter installiert.';

  @override
  String alreadyInstalledSourcesFromRepoStay(String name) {
    return 'Bereits installierte Quellen aus \"$name\" bleiben installiert.';
  }

  @override
  String get pluginIndexPasteHelp =>
      'Fügen Sie die URL eines Plugin-Index ein – ein JSON-Array von Plugin-Einträgen (id, name, site, lang, version, url, iconUrl).';

  @override
  String get loadingTrailer => 'Anhänger wird beladen…';

  @override
  String get trailerUnavailable => 'Trailer nicht verfügbar';

  @override
  String get decoderHardwareRecommended => 'Hardware+ (empfohlen)';

  @override
  String get decoderHardwareFaster => 'Hardware (schneller)';

  @override
  String get decoderSoftwareCompatible => 'Software (am besten kompatibel)';

  @override
  String get decoderAuto => 'Auto';

  @override
  String get rendererAutoRecommended => 'Auto (empfohlen)';

  @override
  String get rendererGpuStandard => 'GPU – Standard-Renderer';

  @override
  String get rendererGpuNextExperimental => 'GPU Next – Vulkan, experimentell';

  @override
  String get rendererMediacodecEmbed =>
      'MediaCodec Embed – behebt schwarzes Video';

  @override
  String get shaderStyleSharpenClean => 'Schärfen – saubere 1080p-Quellen';

  @override
  String get shaderStyleDeblurSoft => 'Entschärfen – unscharfe/weiche Quellen';

  @override
  String get shaderStyleDenoiseGrainy =>
      'Rauschen entfernen – körnig / komprimiert';

  @override
  String get shaderTierMidLight => 'Mittelklasse-GPU – leicht, flüssig';

  @override
  String get shaderTierHighHeavy => 'High-End-GPU – schwerer, schärfste';

  @override
  String get closeConfirmDoubleBackLabel =>
      'Zurück – zweimal die Zurück-Taste drücken, um das Programm zu beenden';

  @override
  String get closeConfirmAskLabel =>
      'Abschlussbestätigung – vor dem Verlassen des Hauses nachfragen.';

  @override
  String get closeConfirmExitImmediatelyLabel =>
      'Direkt schließen – sofort verlassen';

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
  String get danmakuComments => 'Danmaku-Kommentare';

  @override
  String get danmakuCommentsSubtitle =>
      'Über das Video laufende Kommentare. Standardmäßig aus; nie für Kinderprofile oder im Inkognito-Modus angezeigt.';

  @override
  String get danmakuCommentsUnavailableSubtitle =>
      'Für Kinderprofile, im Inkognito-Modus oder bevor dein Profil geladen ist, nicht verfügbar.';

  @override
  String get danmakuNoSourceSubtitle =>
      'Noch keine Kommentarquelle verfügbar, Danmaku kann daher nicht aktiviert werden.';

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
  String get bufferSectionPrefetch => 'Vorabruf & Pre-Caching';

  @override
  String get cacheNextEpisodeEarly => 'Cache next episode early';

  @override
  String get cacheNextEpisodeEarlyDescription =>
      'Get the next episode ready near the end of this one so it starts faster. Uses a little data.';

  @override
  String nextUpHeader(int seconds) {
    return 'ALS NÄCHSTES · ${seconds}s';
  }

  @override
  String nextUpEpisodePrefix(String number) {
    return 'Ep $number';
  }

  @override
  String get nextEpisodeCountdown => 'Countdown für nächste Folge';

  @override
  String get showNextEpisodePopup => '„Nächste Folge“-Popup anzeigen';

  @override
  String get showNextEpisodePopupDescription =>
      'Show a countdown card near the end of an episode, before the next one starts. Needs autoplay next.';

  @override
  String remainingMinutesLeft(int minutes) {
    return 'noch ${minutes}m';
  }

  @override
  String remainingHoursMinutesLeft(int hours, int minutes) {
    return 'noch ${hours}h ${minutes}m';
  }

  @override
  String remainingHoursLeft(int hours) {
    return 'noch ${hours}h';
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
  String get suggestedRepositories => 'Empfohlene Repositories';

  @override
  String get suggestedRepoAlreadyAdded => 'Hinzugefügt';

  @override
  String get suggestedRepoContainsNsfw => 'Enthält 18+';

  @override
  String get suggestedRepoNsfwUnmarked => '18+ nicht markiert';

  @override
  String get suggestedKindStreaming => 'Streaming';

  @override
  String get suggestedKindManga => 'Manga';

  @override
  String get suggestedKindNovel => 'Roman';

  @override
  String get suggestedGroupIndonesia => 'Indonesisch';

  @override
  String get suggestedGroupArabic => 'Arabisch';

  @override
  String get suggestedGroupFrench => 'Französisch';

  @override
  String get suggestedGroupItalian => 'Italienisch';

  @override
  String get suggestedGroupGerman => 'Deutsch';

  @override
  String get suggestedGroupUkrainian => 'Ukrainisch';

  @override
  String get suggestedGroupTurkish => 'Türkisch';

  @override
  String get suggestedGroupPortuguese => 'Portugiesisch';

  @override
  String get suggestedGroupSpanish => 'Spanisch';

  @override
  String get suggestedGroupHindi => 'Hindi';

  @override
  String get suggestedGroupBengali => 'Bengalisch';

  @override
  String get suggestedGroupNordic => 'Nordisch';

  @override
  String get suggestedGroupGeneral => 'Allgemein';

  @override
  String get suggestedGroupSpecial => 'Speziell';

  @override
  String get suggestedAddons => 'Empfohlene Add-ons';

  @override
  String get suggestedStremioFunctionCatalog => 'Kataloge';

  @override
  String get suggestedStremioFunctionStream => 'Streams';

  @override
  String get suggestedStremioFunctionSubtitles => 'Untertitel';

  @override
  String get suggestedStremioFunctionMeta => 'Metadaten';

  @override
  String get suggestedStremioConfigurable => 'Konfigurierbar';

  @override
  String get suggestedStremioFreemium => 'Freemium';

  @override
  String get suggestedStremioPrivacyNote =>
      'Add-ons sehen Ihre Anfragen und Ihre IP-Adresse. Installieren Sie nur Add-ons, denen Sie vertrauen.';

  @override
  String get suggestedGroupVietnamese => 'Vietnamesisch';

  @override
  String get suggestedRepoCheckAvailability => 'Verfügbarkeit prüfen';

  @override
  String get suggestedRepoChecking => 'Prüfe…';

  @override
  String get suggestedRepoAvailable => 'Verfügbar';

  @override
  String get suggestedRepoUnavailable => 'Nicht verfügbar';

  @override
  String get suggestedRepoAvailabilityUnknown => 'Verfügbarkeit unbekannt';

  @override
  String get communityExtensionsTitle => 'Community-Erweiterungen';

  @override
  String get communityExtensionsUnverifiedNotice =>
      'Nicht verifiziert: Community-Erweiterungen werden von Hutatsu nicht geprüft und nie automatisch installiert. Lade nur die herunter und installiere sie, die du auswählst, eine nach der anderen.';

  @override
  String get communityExtensionUnverified => 'Nicht verifiziert';

  @override
  String get communityExtensionDownloadInstall =>
      'Herunterladen & installieren';

  @override
  String communityExtensionConfirmTitle(String name) {
    return '$name installieren?';
  }

  @override
  String get communityExtensionConfirmBody =>
      'Diese Community-Erweiterung ist nicht verifiziert. Hutatsu hat nur ihren Paket-Hash, die Signaturkonsistenz und eine Basisprüfung kontrolliert. Fahre nur fort, wenn du ihrem Quell-Repository vertraust.';

  @override
  String get communityCatalogFailed =>
      'Community-Katalog konnte nicht geladen werden.';

  @override
  String get communityCatalogEmpty =>
      'Keine Community-Erweiterungen zum Anzeigen.';

  @override
  String get communityCatalogHidden =>
      'Community-Erweiterungen sind für dieses Profil nicht verfügbar.';

  @override
  String communityQuarantinedCount(int count) {
    return '$count nach Basisprüfung in Quarantäne';
  }

  @override
  String communityHiddenNsfwCount(int count) {
    return '$count durch den 18+-Filter ausgeblendet';
  }

  @override
  String get communityBlockScanPending => 'Warten auf Basisprüfung';

  @override
  String get communityBlockSignerChanged =>
      'Signaturschlüssel geändert — Installation blockiert';

  @override
  String get communityBlockSignerUnchecked =>
      'Signaturkonsistenz noch nicht geprüft';

  @override
  String get communityBlockHashMissing =>
      'Paket-Hash fehlt — Installation blockiert';

  @override
  String get communityBlockInstallerUnavailable =>
      'Installer noch nicht verfügbar';

  @override
  String get communityBlockNsfw => 'Durch den 18+-Filter ausgeblendet';

  @override
  String get communityScanPassed => 'Basisprüfung bestanden';

  @override
  String get communityHashPresent => 'Hash aufgeführt';

  @override
  String get communitySignerConsistent => 'Signatur konsistent';

  @override
  String get nuvioPlugins => 'Nuvio-Plugins';

  @override
  String get nuvioAddRepository => 'Repository hinzufügen';

  @override
  String get nuvioRepositoryUrl => 'Manifest-URL des Repositorys';

  @override
  String get nuvioPrivacyNote =>
      'Nuvio-Scraper sind Code von Dritten. Sie laufen nur, wenn du sie einschaltest, sehen die Titel, die du abspielst, und können ihre eigenen Server kontaktieren. Aktiviere nur Scraper, denen du vertraust.';

  @override
  String get nuvioScrapersEnabled => 'Nuvio-Scraper aktivieren';

  @override
  String get nuvioNoRepositories =>
      'Noch keine Repositorys. Füge eines hinzu, um zu beginnen.';

  @override
  String get nuvioRepositoryAdded => 'Repository hinzugefügt';

  @override
  String get nuvioRepositoryRemoved => 'Repository entfernt';

  @override
  String get nuvioRepositoryRefreshed => 'Repository aktualisiert';

  @override
  String get nuvioDisabledByRepository => 'Vom Repository deaktiviert';

  @override
  String get nuvioLimited => 'Begrenzt';

  @override
  String get nuvioOwnSettingsUnsupported =>
      'Eigene Einstellungen noch nicht unterstützt';

  @override
  String get nuvioRequestFailed => 'Nuvio-Anfrage fehlgeschlagen';

  @override
  String get nuvioInstallInvalidUrl =>
      'Geben Sie eine öffentliche https-Manifest-URL ein.';

  @override
  String get nuvioInstallNoUsableScrapers =>
      'Dieses Manifest enthält keine nutzbaren Scraper.';

  @override
  String get nuvioInstallScraperDisabled =>
      'Dieser Scraper ist durch sein Repository deaktiviert.';

  @override
  String get nuvioInstallNotManifest =>
      'Diese URL hat kein Nuvio-Plugin-Manifest zurückgegeben.';

  @override
  String get nuvioInstallNotRepositoryManifest =>
      'Diese URL ist kein Manifest eines Nuvio-Plugin-Repositorys.';

  @override
  String get nuvioInstallStremioManifest =>
      'Diese URL ist kein Manifest eines Nuvio-Plugin-Repositorys. Addon-Manifeste im Stremio-Stil gehören zu Stremio-Addons.';

  @override
  String get nuvioInstallOnlyPublicHttps =>
      'Nur öffentliche https-URLs können hinzugefügt werden.';

  @override
  String get nuvioInstallRateLimited =>
      'Der Host begrenzt die Anfragerate. Versuchen Sie es später erneut.';

  @override
  String get nuvioInstallTimedOut => 'Die Anfrage ist abgelaufen.';

  @override
  String get nuvioInstallFileTooLarge => 'Diese Datei ist zu groß.';

  @override
  String nuvioInstallHttpStatus(int status) {
    return 'Der Host antwortete mit HTTP $status.';
  }

  @override
  String get nuvioInstallRequestFailed => 'Die Anfrage ist fehlgeschlagen.';

  @override
  String get nuvioInstallTooManyRedirects => 'Zu viele Weiterleitungen.';

  @override
  String get hayaseInstallNotIndex =>
      'Diese URL lieferte keinen Hayase-Erweiterungsindex.';

  @override
  String get hayaseInstallInvalidUrl =>
      'Gib eine öffentliche https-Hayase-Index-URL ein.';

  @override
  String hayaseInstallNoSupportedFiltered(int count) {
    return 'Dieser Index listet keine unterstützten Erweiterungen ($count herausgefiltert: nur Torrent-Erweiterungen werden unterstützt; NZB, Untertitel und WebSeed nicht).';
  }

  @override
  String get hayaseInstallNoSupported =>
      'Dieser Index listet keine unterstützten Erweiterungen.';

  @override
  String get hayaseInstallRefreshKept =>
      'Dieser Index konnte nicht aktualisiert werden; die installierte Kopie wurde behalten.';

  @override
  String get hayaseInstallRepositoryRemoved =>
      'Dieses Repository wurde entfernt.';

  @override
  String get hayaseInstallExtensionGone =>
      'Diese Erweiterung ist nicht mehr im Repository.';

  @override
  String get hayaseInstallFlaggedToggleOff =>
      'Diese Erweiterung ist als 18+ markiert und der 18+-Quellen-Schalter ist aus.';

  @override
  String get hayaseInstallCodeTooLarge => 'Der Erweiterungscode ist zu groß.';

  @override
  String get hayaseInstallNoSourceExport =>
      'Diese Erweiterung exportiert keine Hayase-Quelle.';

  @override
  String get hayaseInstallOnlyPublicHttps =>
      'Nur öffentliche https-URLs können hinzugefügt werden.';

  @override
  String get hayaseInstallRateLimited =>
      'Der Host begrenzt die Anfragerate. Versuchen Sie es später erneut.';

  @override
  String get hayaseInstallTimedOut => 'Die Anfrage ist abgelaufen.';

  @override
  String get hayaseInstallFileTooLarge => 'Diese Datei ist zu groß.';

  @override
  String hayaseInstallHttpStatus(int status) {
    return 'Der Host antwortete mit HTTP $status.';
  }

  @override
  String get hayaseInstallRequestFailed => 'Die Anfrage ist fehlgeschlagen.';

  @override
  String get hayaseInstallTooManyRedirects => 'Zu viele Weiterleitungen.';

  @override
  String get seanimeInstallInvalidUrl =>
      'Gib eine öffentliche https-URL eines Marktplatzes oder Manifests ein.';

  @override
  String get seanimeInstallNotMarketplace =>
      'Diese URL hat keinen Seanime-Marktplatz zurückgegeben.';

  @override
  String seanimeInstallNoSupportedFiltered(int count) {
    return 'Dieser Marktplatz listet keine unterstützten Erweiterungen ($count herausgefiltert: nur Online-Stream- und Manga-Anbieter werden unterstützt).';
  }

  @override
  String get seanimeInstallNoSupported =>
      'Dieser Marktplatz listet keine unterstützten Erweiterungen.';

  @override
  String get seanimeInstallNotManifest =>
      'Diese URL hat kein Seanime-Erweiterungsmanifest zurückgegeben.';

  @override
  String get seanimeInstallManifestRefreshKept =>
      'Dieses Manifest konnte nicht aktualisiert werden; die installierte Kopie wurde behalten.';

  @override
  String get seanimeInstallMarketplaceRefreshKept =>
      'Dieser Marktplatz konnte nicht aktualisiert werden; die installierte Kopie wurde behalten.';

  @override
  String get seanimeInstallRepositoryRemoved =>
      'Dieses Repository wurde entfernt.';

  @override
  String get seanimeInstallExtensionGone =>
      'Diese Erweiterung ist nicht mehr im Repository.';

  @override
  String seanimeInstallUnsupportedLanguage(String detail) {
    return 'Nicht unterstützte Erweiterungssprache: $detail.';
  }

  @override
  String get seanimeInstallFlaggedToggleOff =>
      'Diese Erweiterung ist als 18+ markiert und der 18+-Quellen-Schalter ist aus.';

  @override
  String get seanimeInstallManifestNotJson =>
      'Das Erweiterungsmanifest ist kein gültiges JSON.';

  @override
  String get seanimeInstallCodeTooLarge => 'Der Erweiterungscode ist zu groß.';

  @override
  String seanimeInstallUnsupportedType(String detail) {
    return 'Nicht unterstützter Seanime-Erweiterungstyp: $detail. Nur Online-Stream- und Manga-Anbieter werden unterstützt.';
  }

  @override
  String get seanimeInstallUnsupportedTypeUnknown =>
      'Nicht unterstützter Seanime-Erweiterungstyp.';

  @override
  String get seanimeInstallManifestTypeMismatch =>
      'Der Typ des Erweiterungsmanifests stimmt nicht mit seinem Marktplatz-Eintrag überein.';

  @override
  String get seanimeInstallManifestNoId =>
      'Das Erweiterungsmanifest hat keine ID.';

  @override
  String get seanimeInstallManifestIdMismatch =>
      'Die ID des Erweiterungsmanifests stimmt nicht mit seinem Marktplatz-Eintrag überein.';

  @override
  String get seanimeInstallManifestNoCode =>
      'Das Erweiterungsmanifest enthält keinen Code.';

  @override
  String get seanimeInstallCodeUrlNotPublicHttps =>
      'Die Code-URL der Erweiterung ist keine öffentliche https-URL.';

  @override
  String get seanimeInstallOnlyPublicHttps =>
      'Nur öffentliche https-URLs können hinzugefügt werden.';

  @override
  String get seanimeInstallRateLimited =>
      'Der Host begrenzt die Anfragerate. Versuchen Sie es später erneut.';

  @override
  String get seanimeInstallTimedOut => 'Die Anfrage ist abgelaufen.';

  @override
  String get seanimeInstallFileTooLarge => 'Diese Datei ist zu groß.';

  @override
  String seanimeInstallHttpStatus(int status) {
    return 'Der Host antwortete mit HTTP $status.';
  }

  @override
  String get seanimeInstallRequestFailed => 'Die Anfrage ist fehlgeschlagen.';

  @override
  String get seanimeInstallTooManyRedirects => 'Zu viele Weiterleitungen.';

  @override
  String get shosetsuInstallInvalidUrl =>
      'Gib eine öffentliche https-URL eines Shosetsu-Repositorys ein.';

  @override
  String get shosetsuInstallNoUsable =>
      'Dieses Repository listet keine nutzbaren Shosetsu-Erweiterungen.';

  @override
  String get shosetsuInstallRefreshKept =>
      'Dieses Repository konnte nicht aktualisiert werden; die installierte Kopie wurde behalten.';

  @override
  String get shosetsuInstallRepositoryRemoved =>
      'Dieses Repository wurde entfernt.';

  @override
  String get shosetsuInstallExtensionGone =>
      'Diese Erweiterung ist nicht mehr im Repository.';

  @override
  String shosetsuInstallLibraryVersionUnsupported(
    String version,
    String supported,
  ) {
    return 'Diese Erweiterung braucht die Shosetsu-Bibliothek $version; dieser Host unterstützt $supported.';
  }

  @override
  String get shosetsuInstallFlaggedToggleOff =>
      'Diese Erweiterung ist als 18+ markiert und der 18+-Quellen-Schalter ist aus.';

  @override
  String get shosetsuInstallExtensionHashMismatch =>
      'Die heruntergeladene Erweiterung stimmt nicht mit ihrem deklarierten Hash überein.';

  @override
  String get shosetsuInstallLibraryHashMismatch =>
      'Die heruntergeladene Bibliothek stimmt nicht mit ihrem deklarierten Hash überein.';

  @override
  String get shosetsuInstallNoUsableDownloadUrl =>
      'Diese Erweiterung hat keine nutzbare Download-URL.';

  @override
  String get shosetsuInstallNoHeader =>
      'Diese Erweiterung hat keinen Shosetsu-Header.';

  @override
  String get shosetsuInstallHeaderIncomplete =>
      'Der Erweiterungs-Header deklariert seine ID, Version und Bibliotheksversion nicht.';

  @override
  String get shosetsuInstallHeaderIdMismatch =>
      'Die ID im Erweiterungs-Header stimmt nicht mit dem Index überein.';

  @override
  String get shosetsuInstallHeaderVersionMismatch =>
      'Die Version im Erweiterungs-Header stimmt nicht mit dem Index überein.';

  @override
  String get shosetsuInstallHeaderLibraryVersionMismatch =>
      'Die Bibliotheksversion im Erweiterungs-Header stimmt nicht mit dem Index überein.';

  @override
  String shosetsuInstallMissingLibrary(String detail) {
    return 'MissingExtensionLibrary: $detail';
  }

  @override
  String get shosetsuInstallNotIndex =>
      'Diese URL hat keinen Shosetsu-Repository-Index zurückgegeben.';

  @override
  String get shosetsuInstallOnlyPublicHttps =>
      'Nur öffentliche https-URLs können hinzugefügt werden.';

  @override
  String get shosetsuInstallRateLimited =>
      'Der Host begrenzt die Anfragerate. Versuchen Sie es später erneut.';

  @override
  String get shosetsuInstallTimedOut => 'Die Anfrage ist abgelaufen.';

  @override
  String get shosetsuInstallFileTooLarge => 'Diese Datei ist zu groß.';

  @override
  String shosetsuInstallHttpStatus(int status) {
    return 'Der Host antwortete mit HTTP $status.';
  }

  @override
  String get shosetsuInstallRequestFailed => 'Die Anfrage ist fehlgeschlagen.';

  @override
  String get shosetsuInstallTooManyRedirects => 'Zu viele Weiterleitungen.';

  @override
  String nuvioScrapersCount(int count) {
    return '$count Scraper';
  }

  @override
  String get stremioDirectoryTitle => 'Addon-Verzeichnis';

  @override
  String get stremioDirectoryBrowse => 'Addon-Verzeichnis durchsuchen';

  @override
  String get stremioDirectoryNote =>
      'Eine durchsuchbare Liste dokumentierter Addons. Nichts wird installiert oder abgerufen, bis du ein Addon oder seine Schaltfläche Prüfen antippst. Als vermutet markierte Abzeichen stammen nur aus dem Namen und sind nicht verifiziert.';

  @override
  String get stremioDirectorySearchHint => 'Name oder Host suchen';

  @override
  String stremioDirectoryCount(int count) {
    return '$count Addons';
  }

  @override
  String get stremioDirectoryEmpty => 'Das Addon-Verzeichnis ist leer.';

  @override
  String get stremioDirectoryNoResults =>
      'Keine Addons entsprechen deiner Suche oder deinem Filter.';

  @override
  String get stremioDirectoryLoadFailed =>
      'Das Addon-Verzeichnis konnte nicht geladen werden. Ein Addon per URL hinzuzufügen funktioniert weiterhin.';

  @override
  String get stremioDirectoryChipIndonesia => 'Indonesien (aus dem Namen)';

  @override
  String get stremioDirectoryChipSubtitles => 'Untertitel (aus dem Namen)';

  @override
  String get stremioDirectoryBadgeRecommended => 'Empfohlen';

  @override
  String get stremioDirectoryBadgeAdult => '18+';

  @override
  String get stremioDirectoryBadgeAdultSuspected => '18+ (vermutet)';

  @override
  String get stremioDirectoryBadgeP2p => 'P2P';

  @override
  String get stremioDirectoryBadgeP2pSuspected => 'P2P (vermutet)';

  @override
  String get stremioDirectoryBadgeConfig => 'Konfiguration erforderlich';

  @override
  String get stremioDirectoryBadgeConfigSuspected =>
      'Konfiguration erforderlich (vermutet)';

  @override
  String get stremioDirectoryBadgeOutdated => 'Veraltet (aus dem Namen)';

  @override
  String get stremioDirectoryCheck => 'Prüfen';

  @override
  String get stremioDirectoryPlaceholderTitle => 'Platzhalter-Konfiguration';

  @override
  String get stremioDirectoryPlaceholderBody =>
      'Die dokumentierte URL dieses Addons enthält eine leere Platzhalter-Konfiguration, daher funktioniert es möglicherweise erst, wenn du es auf der Einstellungsseite des Addons konfigurierst. Trotzdem installieren?';

  @override
  String get stremioDirectoryInstallAnyway => 'Trotzdem installieren';

  @override
  String get suggestedKindAnimeManga => 'Anime & Manga';

  @override
  String get seanimeExtensions => 'Seanime-Erweiterungen';

  @override
  String get seanimeAddMarketplace => 'Marktplatz hinzufügen';

  @override
  String get seanimeMarketplaceUrl => 'Marktplatz- oder Manifest-URL';

  @override
  String get seanimePrivacyNote =>
      'Seanime-Erweiterungen sind Code von Drittanbietern. Unterstützt werden nur Online-Stream- und Manga-Anbieter; Torrent-, Plugin- und Custom-Source-Einträge werden herausgefiltert. Eine Erweiterung läuft nur, wenn du sie einschaltest, sieht die Titel, die du suchst, abspielst oder liest, und kann ihre eigenen Server kontaktieren. 18+-Inhalte sind nicht immer gekennzeichnet. Aktiviere nur Erweiterungen, denen du vertraust.';

  @override
  String get seanimeExtensionsEnabled => 'Seanime-Erweiterungen aktivieren';

  @override
  String get seanimeNoRepositories =>
      'Noch keine Marktplätze. Füge einen hinzu, um zu beginnen.';

  @override
  String get seanimeRepositoryAdded => 'Marktplatz hinzugefügt';

  @override
  String get seanimeRepositoryRemoved => 'Marktplatz entfernt';

  @override
  String get seanimeRepositoryRefreshed => 'Marktplatz aktualisiert';

  @override
  String get seanimeRequestFailed => 'Seanime-Anfrage fehlgeschlagen';

  @override
  String seanimeExtensionsCount(int count) {
    return '$count Erweiterungen';
  }

  @override
  String seanimeFilteredCount(int count) {
    return '$count nicht unterstützt (Torrent/Plugin/Custom-Source)';
  }

  @override
  String seanimeHiddenNsfwCount(int count) {
    return '$count ausgeblendet (18+-Schalter aus)';
  }

  @override
  String get seanimeOnlineStream => 'Online-Stream';

  @override
  String get seanimeConfigure => 'Erweiterung konfigurieren';

  @override
  String get seanimeNeedsConfig => 'Konfiguration erforderlich';

  @override
  String get seanimeUnsupportedLanguage => 'Nicht unterstützte Sprache';

  @override
  String get shosetsuExtensions => 'Shosetsu-Erweiterungen';

  @override
  String get shosetsuAddRepository => 'Repository hinzufügen';

  @override
  String get shosetsuRepositoryUrl => 'Basis-URL des Repositorys';

  @override
  String get shosetsuPrivacyNote =>
      'Shosetsu-Erweiterungen sind Lua-Code von Drittanbietern. Eine Erweiterung läuft nur, wenn du sie einschaltest, sieht die Romane, die du durchsuchst und liest, und kann ihre eigenen Server kontaktieren. 18+-Inhalte sind in Shosetsu-Repositories nicht markiert, und manche Erweiterungen haben keinen Integritäts-Hash zur Prüfung. Aktiviere nur Erweiterungen, denen du vertraust.';

  @override
  String get shosetsuExtensionsEnabled => 'Shosetsu-Erweiterungen aktivieren';

  @override
  String get shosetsuNoRepositories =>
      'Noch keine Repositories. Füge eines hinzu, um zu starten.';

  @override
  String get shosetsuRepositoryAdded => 'Repository hinzugefügt';

  @override
  String get shosetsuRepositoryRemoved => 'Repository entfernt';

  @override
  String get shosetsuRepositoryRefreshed => 'Repository aktualisiert';

  @override
  String get shosetsuRequestFailed => 'Shosetsu-Anfrage fehlgeschlagen';

  @override
  String shosetsuExtensionsCount(int count) {
    return '$count Erweiterungen';
  }

  @override
  String shosetsuHiddenNsfwCount(int count) {
    return '$count ausgeblendet (18+-Schalter aus)';
  }

  @override
  String get shosetsuConfigure => 'Erweiterung konfigurieren';

  @override
  String get shosetsuNeedsConfig => 'Hat Einstellungen';

  @override
  String shosetsuUnsupportedLibVer(String libVer) {
    return 'Benötigt Shosetsu-Bibliothek $libVer';
  }

  @override
  String get shosetsuStaleIndex =>
      'Gespeicherten Index anzeigen — Aktualisierung fehlgeschlagen';

  @override
  String get dexTrustTitle => 'Erweiterung prüfen';

  @override
  String dexTrustFirstInstall(String name) {
    return '$name wurde auf diesem Gerät noch nie geprüft. Sein Repository deklariert keinen Signierer oder Hash zum Abgleich; die Installation speichert jetzt seinen Fingerabdruck, spätere Änderungen werden hinterfragt.';
  }

  @override
  String dexTrustSignerChanged(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name ist jetzt von einem anderen Signierer signiert als dem zuvor akzeptierten (Version $oldVersion zu $newVersion). Fahren Sie nur fort, wenn Sie einen Herausgeberwechsel erwartet haben.';
  }

  @override
  String dexTrustSignerMissing(String name) {
    return 'Der Signierer von $name konnte nicht gelesen werden, daher kann die Kontinuität zur akzeptierten Version nicht bewiesen werden.';
  }

  @override
  String dexTrustUnsignedUpdate(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name hat keinen Signierer zum Prüfen, und seine Datei hat sich in diesem Update geändert (Version $oldVersion zu $newVersion). Akzeptieren speichert den neuen Fingerabdruck.';
  }

  @override
  String dexTrustHashChangedUpdate(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name hat sich in diesem Update geändert (Version $oldVersion zu $newVersion). Sein Repository beweist die neue Datei nicht, Akzeptieren speichert den neuen Fingerabdruck.';
  }

  @override
  String dexTrustLegacy(String name) {
    return '$name wurde installiert, bevor es die Prüfung gab, und wurde auf diesem Gerät nie geprüft. Es wird nicht geladen, bis Sie es hier akzeptieren.';
  }

  @override
  String dexTrustHashMismatch(String name) {
    return 'Die Datei für $name auf diesem Gerät stimmt nicht mehr mit dem akzeptierten Fingerabdruck überein. Sie wird nicht geladen, bis Sie die geänderte Datei hier akzeptieren.';
  }

  @override
  String get dexTrustFullAccess =>
      'Erweiterungen laufen mit vollem Zugriff in der App. Die Prüfung beweist nur Kontinuität, nicht dass eine Erweiterung gut ist.';

  @override
  String get dexTrustPermissions => 'Deklarierte Berechtigungen:';

  @override
  String get dexTrustNoPermissions =>
      'Für diese Erweiterung konnten keine deklarierten Berechtigungen gelesen werden.';

  @override
  String dexTrustFileHash(String hash) {
    return 'Datei-Fingerabdruck: $hash';
  }

  @override
  String dexTrustSigner(String hash) {
    return 'Signierer-Fingerabdruck: $hash';
  }

  @override
  String dexTrustRepo(String repo) {
    return 'Repository: $repo';
  }

  @override
  String get dexTrustAccept => 'Vertrauen und installieren';

  @override
  String get dexTrustRefusedHash =>
      'Blockiert: Die heruntergeladene Datei stimmt nicht mit dem vom Repository deklarierten Fingerabdruck überein.';

  @override
  String get dexTrustRefusedSigner =>
      'Blockiert: Diese Erweiterung ist nicht vom Signierer signiert, den ihr Repository deklariert.';

  @override
  String get dexTrustRefusedDowngrade =>
      'Blockiert: Das Herabstufen einer Erweiterung auf eine ältere Version ist nicht erlaubt.';

  @override
  String get dexTrustRefusedUnreadable =>
      'Blockiert: Die Erweiterungsdatei konnte nicht gelesen oder geprüft werden.';

  @override
  String get dexTrustRefusedGeneric =>
      'Durch die Vertrauensprüfung der Erweiterung blockiert. Die vorherige Version wurde behalten.';

  @override
  String get dexQuarantineTitle => 'Erweiterungen, die geprüft werden müssen';

  @override
  String get dexQuarantineBody =>
      'Diese Erweiterungen sind auf diesem Gerät, werden aber nicht geladen, bis Sie jede einzelne prüfen.';

  @override
  String get dexQuarantineVerify => 'Prüfen';

  @override
  String get dexVerifying => 'Erweiterungen werden geprüft…';

  @override
  String get dexTrustUpdateDeferred =>
      'Einige Erweiterungs-Updates benötigen Ihre Prüfung unter Quellen, bevor sie installiert werden können.';

  @override
  String get dexQuarantineReasonLegacy =>
      'Installiert, bevor es die Prüfung gab; wird erst nach Ihrer Bestätigung geladen.';

  @override
  String get dexQuarantineReasonHashMismatch =>
      'Die Datei hat sich seit Ihrer Bestätigung geändert; wird erst nach erneuter Bestätigung geladen.';

  @override
  String get dexQuarantineReasonSignerChanged =>
      'Von einem anderen Unterzeichner signiert als bestätigt; wird erst nach Ihrer Bestätigung geladen.';

  @override
  String get dexQuarantineReasonSignerMissing =>
      'Der Unterzeichner konnte nicht gelesen werden; Kontinuität ist nicht beweisbar und sie wird erst nach Ihrer Bestätigung geladen.';

  @override
  String get dexQuarantineReasonUnreadable =>
      'Diese Datei konnte nicht gelesen oder geprüft werden und kann nicht geladen werden. Deinstallieren und aus dem Repository neu installieren.';

  @override
  String get dexQuarantineReasonCorrupt =>
      'Die Prüfaufzeichnungen konnten nicht gelesen werden; wird erst nach erneuter Bestätigung geladen.';

  @override
  String get indexCacheStale =>
      'Gespeicherte Kopie wird angezeigt — Aktualisierung fehlgeschlagen';

  @override
  String get updateCheckUnknown =>
      'Updates konnten nicht geprüft werden — gespeicherte Informationen werden angezeigt';

  @override
  String get stremioBadgeConfigurationRequired => 'Einrichtung erforderlich';

  @override
  String get kotatsu => 'Kotatsu';

  @override
  String get addKotatsuRepo => 'Kotatsu-Repo hinzufügen';

  @override
  String get pasteRepoBaseUrlKotatsu =>
      'Basis-URL des Repos einfügen — die App findet die index.min.json selbst. Ein direkter Link zur index.min.json geht auch.';

  @override
  String get kotatsuUnsupportedRepo =>
      'Nicht unterstützte Kotatsu-Repo-Form. Nur der klassische Plugin-JAR-Index (index.min.json mit Plugin-Einträgen) wird unterstützt.';

  @override
  String get kotatsuRepoLoadFailed =>
      'Dieses Repo konnte nicht geladen werden.';

  @override
  String get kotatsuInstallFailed =>
      'Dieses Plugin konnte nicht installiert werden. Die vorherige Version wurde behalten.';

  @override
  String kotatsuInstalledSources(int n) {
    return 'Plugin installiert: $n Quellen. Aktiviere die gewünschten unter Installiert.';
  }

  @override
  String kotatsuEntrySummary(String version, int manga, int novel) {
    return 'v$version · $manga Manga-Quellen · $novel Novel (übersprungen)';
  }

  @override
  String get kotatsuNoRepos =>
      'Noch keine Kotatsu-Repos hinzugefügt.\nTippe auf „Kotatsu-Repo hinzufügen“.';

  @override
  String get kotatsuNoInstalled => 'Keine Kotatsu-Quellen installiert.';

  @override
  String get hayaseExtensions => 'Hayase-Erweiterungen';

  @override
  String get hayaseAddIndex => 'Index hinzufügen';

  @override
  String get hayaseIndexUrl => 'Hayase-Index-URL';

  @override
  String get hayasePrivacyNote =>
      'Hayase-Erweiterungen sind Code von Drittanbietern, der Torrent-Releases findet. Nur Torrent-Erweiterungen werden unterstützt; NZB-, Untertitel- und WebSeed-Einträge werden herausgefiltert. Eine Erweiterung läuft nur, wenn du sie einschaltest, sieht die Titel, die du suchst und abspielst, und kann ihre eigenen Server kontaktieren. Torrent-Wiedergabe ist Peer-to-Peer und erfordert zuerst die Annahme der Datenschutz-Warnung. 18+-Inhalte sind nicht immer markiert. Aktiviere nur Erweiterungen, denen du vertraust.';

  @override
  String get hayaseExtensionsEnabled => 'Hayase-Erweiterungen aktivieren';

  @override
  String get hayaseNoRepositories =>
      'Noch keine Indizes. Füge einen hinzu, um zu beginnen.';

  @override
  String get hayaseRepositoryAdded => 'Index hinzugefügt';

  @override
  String get hayaseRepositoryRemoved => 'Index entfernt';

  @override
  String get hayaseRepositoryRefreshed => 'Index aktualisiert';

  @override
  String get hayaseRequestFailed => 'Hayase-Anfrage fehlgeschlagen';

  @override
  String hayaseExtensionsCount(int count) {
    return '$count Erweiterungen';
  }

  @override
  String hayaseFilteredCount(int count) {
    return '$count nicht unterstützt (NZB/Untertitel/WebSeed)';
  }

  @override
  String hayaseHiddenNsfwCount(int count) {
    return '$count ausgeblendet (18+-Schalter aus)';
  }

  @override
  String get hayaseAndroidOnly =>
      'Torrent-Wiedergabe und -Downloads benötigen die Android-Torrent-Engine, die diese Plattform nicht hat. Indizes und Erweiterungen können hier verwaltet werden, aber Hayase-Quellen erscheinen auf diesem Gerät nicht und lassen sich nicht abspielen.';

  @override
  String hayaseCredentialOptions(int count) {
    return '$count Anmeldeoptionen ignoriert';
  }

  @override
  String get torrentPrivacyTitle => 'Peer-to-Peer-Datenschutz';

  @override
  String get torrentPrivacyBody =>
      'Torrents verbinden sich direkt mit anderen Personen (Peers). Deine IP-Adresse wird für Peers, Tracker und die DHT sichtbar, und dein Gerät lädt Teile hoch, während ein Torrent abgespielt oder heruntergeladen wird. Wiedergabe stoppen, einen Download pausieren oder abbrechen, Peer-to-Peer ausschalten oder das Profil wechseln schließt die Verbindungen; danach wird nichts im Hintergrund geseedet. Ein durch Schließen der App unterbrochener Download wird nur für dasselbe Profil fortgesetzt, das Peer-to-Peer erlaubt hat, und ein pausierter Download startet nie von selbst. Ob Torrent-Nutzung in deinem Netzwerk und nach deinem lokalen Recht erlaubt ist, liegt in deiner Verantwortung. Peer-to-Peer für dieses Profil erlauben?';

  @override
  String get torrentPrivacyAllow => 'Peer-to-Peer erlauben';

  @override
  String get torrentPrivacyDecline => 'Nicht jetzt';

  @override
  String get torrentPrivacyAllowed => 'Peer-to-Peer für dieses Profil erlaubt';

  @override
  String get torrentPrivacyOff => 'Peer-to-Peer für dieses Profil aus';

  @override
  String get torrentClearCache => 'Torrent-Cache leeren';

  @override
  String get torrentCacheCleared => 'Torrent-Cache geleert';

  @override
  String get suggestedKindMusic => 'Musik';

  @override
  String get echoExtensions => 'Echo-Erweiterungen';

  @override
  String get echoMusicExtensions => 'Musik-Erweiterungen';

  @override
  String get echoMusicExtensionsAndroidOnly =>
      'Musik-Erweiterungen (nur Android)';

  @override
  String get echoAddIndex => 'Index hinzufügen';

  @override
  String get echoIndexUrl => 'Echo-Index-URL';

  @override
  String get echoPrivacyNote =>
      'Echo-Erweiterungen sind Android-Code von Drittanbietern mit vollem App-Zugriff. Nur Musik-Erweiterungen werden unterstützt; Texte, Tracker, Downloader und Nicht-Musik-Einträge werden herausgefiltert. Eine Erweiterung wird nur heruntergeladen, wenn Sie sie nach der Vertrauensbestätigung einschalten, und sieht die Titel, die Sie suchen und abspielen. Es erfolgt keine Anmeldung und es werden keine Zugangsdaten an Erweiterungen gegeben, daher spielen kontopflichtige Erweiterungen möglicherweise nicht. 18+-Inhalte sind nicht immer markiert. Aktivieren Sie nur Erweiterungen, denen Sie vertrauen. Auch Text-Erweiterungen werden unterstützt; Tippen auf Songtexte sendet den laufenden Titel an eine von dir aktivierte Text-Erweiterung.';

  @override
  String get echoExtensionsEnabled => 'Echo-Erweiterungen aktivieren';

  @override
  String get echoNoRepositories => 'Noch keine Indizes. Fügen Sie einen hinzu.';

  @override
  String get echoRepositoryAdded => 'Index hinzugefügt';

  @override
  String get repositoryAlreadyInProfile =>
      'Dieses Repository ist bereits in deinem Profil.';

  @override
  String get removeRepositoryLastOwner =>
      'Dies ist das letzte Profil, das dieses Repository nutzt. Es wird von diesem Gerät entfernt und seine installierten Erweiterungen werden deinstalliert.';

  @override
  String get removeRepositoryOtherProfilesKeep =>
      'Andere Profile nutzen dieses Repository noch, daher bleiben es und seine installierten Erweiterungen für sie auf diesem Gerät.';

  @override
  String get echoRepositoryRemoved => 'Index entfernt';

  @override
  String get echoRepositoryRefreshed => 'Index aktualisiert';

  @override
  String get echoRequestFailed => 'Echo-Anfrage fehlgeschlagen';

  @override
  String get stremioRequestFailed => 'Stremio-Anfrage fehlgeschlagen';

  @override
  String echoExtensionsCount(int count) {
    return '$count Erweiterungen';
  }

  @override
  String echoFilteredCount(int count) {
    return '$count nicht unterstützt (Tracker/Sonstiges/Nicht-Musik)';
  }

  @override
  String echoHiddenNsfwCount(int count) {
    return '$count ausgeblendet (18+-Schalter aus)';
  }

  @override
  String get echoAndroidOnly =>
      'Echo-Erweiterungen sind Android-Code und laufen auf dieser Plattform nicht. Indizes können hier verwaltet werden, aber Erweiterungen werden auf diesem Gerät nicht installiert oder abgespielt.';

  @override
  String get echoSearchTracks => 'Titel suchen';

  @override
  String get echoLyrics => 'Songtext';

  @override
  String get echoLyricsLoading => 'Songtext wird geladen…';

  @override
  String get echoLyricsNone => 'Kein Songtext für diesen Titel gefunden.';

  @override
  String get echoSearchHint => 'Titel oder Künstler';

  @override
  String get echoNoTracks =>
      'Noch keine Titel. Suchen Sie mit einer aktiven Erweiterung.';

  @override
  String get echoNoActiveExtensions =>
      'Keine aktive Echo-Erweiterung. Fügen Sie unten einen Index hinzu und schalten Sie eine ein.';

  @override
  String get echoInstalled => 'installiert';

  @override
  String get echoUpdateExtension => 'Erweiterung aktualisieren';

  @override
  String get echoBrowseCatalog => 'Katalog durchsuchen';

  @override
  String get echoCatalogUnavailable =>
      'Der Katalog ist für dieses Profil nicht verfügbar.';

  @override
  String get echoCatalogUnsupported =>
      'Diese Erweiterung hat keinen Katalog zum Durchsuchen.';

  @override
  String get echoCatalogEmpty => 'Hier ist noch nichts.';

  @override
  String get echoPlayAll => 'Alle abspielen';

  @override
  String get echoRadio => 'Radio';

  @override
  String get echoKindTrack => 'Titel';

  @override
  String get echoKindAlbum => 'Album';

  @override
  String get echoKindArtist => 'Künstler';

  @override
  String get echoKindPlaylist => 'Playlist';

  @override
  String get echoLibrary => 'Musikbibliothek';

  @override
  String get echoFavorites => 'Favoriten';

  @override
  String get echoPlaylists => 'Wiedergabelisten';

  @override
  String get echoHistory => 'Hörverlauf';

  @override
  String get echoNoFavorites =>
      'Noch keine Favoriten. Tippe auf das Herz bei einem Titel.';

  @override
  String get echoNoPlaylists => 'Noch keine Wiedergabelisten.';

  @override
  String get echoNoHistory => 'Noch nichts abgespielt.';

  @override
  String get echoCreatePlaylist => 'Neue Wiedergabeliste';

  @override
  String get echoPlaylistName => 'Name der Wiedergabeliste';

  @override
  String get echoAddToPlaylist => 'Zur Wiedergabeliste hinzufügen';

  @override
  String get echoPlayNext => 'Als Nächstes abspielen';

  @override
  String get echoAddToQueue => 'Zur Warteschlange hinzufügen';

  @override
  String get echoQueue => 'Warteschlange';

  @override
  String get echoShuffle => 'Zufällig';

  @override
  String get echoRepeatOff => 'Wiederholung aus';

  @override
  String get echoRepeatAll => 'Alle wiederholen';

  @override
  String get echoRepeatOne => 'Einen wiederholen';

  @override
  String get echoClearHistory => 'Verlauf löschen';

  @override
  String get echoClearUpcoming => 'Kommende löschen';

  @override
  String get echoRemoveFromQueue => 'Aus Warteschlange entfernen';

  @override
  String get echoDeletePlaylist => 'Wiedergabeliste löschen';

  @override
  String get echoRenamePlaylist => 'Wiedergabeliste umbenennen';

  @override
  String get echoAddFavorite => 'Zu Favoriten hinzufügen';

  @override
  String get echoRemoveFavorite => 'Aus Favoriten entfernen';

  @override
  String get echoLibraryIncognito =>
      'Inkognito ist aktiv: Der Hörverlauf wird nicht aufgezeichnet und Bibliotheksspeicherungen werden verworfen.';

  @override
  String get echoLibrarySaveFailed =>
      'Konnte nicht in der Musikbibliothek speichern.';

  @override
  String get echoRemoveFromPlaylist => 'Aus Wiedergabeliste entfernen';

  @override
  String get echoNowPlaying => 'Läuft gerade';

  @override
  String get echoOpenPlayer => 'Player öffnen';

  @override
  String get echoResolving => 'Titel wird geladen…';

  @override
  String get echoPlaybackError =>
      'Dieser Titel konnte nicht abgespielt werden.';

  @override
  String get echoSeekBack => '10 Sekunden zurück';

  @override
  String get echoSeekForward => '10 Sekunden vor';

  @override
  String get echoLyricsNotFound =>
      'Keine synchronisierten Liedtexte für diesen Titel gefunden.';

  @override
  String get echoLyricsRateLimited =>
      'Die Liedtextsuche ist ratenbegrenzt. Versuche es später erneut.';

  @override
  String get echoLyricsUnavailable => 'Liedtexte sind derzeit nicht verfügbar.';

  @override
  String get echoLyricsKaraoke => 'Karaoke';

  @override
  String get echoVisualizer => 'Visualisierung';

  @override
  String get echoSmartQueue => 'Intelligente Warteschlange';

  @override
  String get echoUpNext => 'Als Nächstes';

  @override
  String get echoPreviouslyPlayed => 'Zuvor gespielt';

  @override
  String get echoMoveUp => 'Nach oben';

  @override
  String get echoMoveDown => 'Nach unten';

  @override
  String get echoCurrentTrack => 'Aktueller Titel';

  @override
  String echoQueuePosition(int current, int total) {
    return '$current von $total';
  }

  @override
  String get echoPrevious => 'Zurück';

  @override
  String get echoStop => 'Stopp';

  @override
  String get statistics => 'Statistiken';

  @override
  String get statisticsSubtitle => 'Dein lokales Wrapped';

  @override
  String statsSinceRecording(String date) {
    return 'Seit Aufzeichnungsbeginn $date';
  }

  @override
  String get statsLocalOnly =>
      'Nur auf diesem Gerät gespeichert. Nichts wird gesendet oder synchronisiert.';

  @override
  String get statsPeriodMonth => 'Monat';

  @override
  String get statsPeriodYear => 'Jahr';

  @override
  String get statsPeriodAll => 'Alle';

  @override
  String get statsRecordedTime => 'Aufgezeichnete Zeit';

  @override
  String get statsEstimatedTime => 'Geschätzte Zeit';

  @override
  String get statsUnknownDuration => 'Fertig, Dauer unbekannt';

  @override
  String statsEpisodesFinished(int count) {
    return 'Fertige Episoden: $count';
  }

  @override
  String statsChaptersFinished(int count) {
    return 'Fertige Kapitel: $count';
  }

  @override
  String statsPagesRead(int count) {
    return 'Gelesene Seiten: $count';
  }

  @override
  String statsCurrentStreak(int count) {
    return 'Aktuelle Serie (Tage): $count';
  }

  @override
  String statsLongestStreak(int count) {
    return 'Längste Serie (Tage): $count';
  }

  @override
  String get statsTopGenre => 'Top-Genre';

  @override
  String statsGenreCoverage(int percent) {
    return 'Genre für $percent% der gutgeschriebenen Zeit bekannt';
  }

  @override
  String get statsTopFormat => 'Top-Format';

  @override
  String get statsTopTitle => 'Top-Titel';

  @override
  String get statsNoGenreData => 'Noch nicht bekannt';

  @override
  String get statsEmpty =>
      'Noch keine Aktivität aufgezeichnet. Schau oder lies etwas, dann erscheint es hier.';

  @override
  String get statsEmptyPeriod =>
      'Keine Aktivität in diesem Zeitraum aufgezeichnet.';

  @override
  String get statsLegacyTitle => 'Verlauf auf diesem Gerät';

  @override
  String statsLegacyBody(int watch, int read) {
    return '$watch gesehene und $read gelesene Titel sind in deinem Verlauf, einschließlich Titeln von vor Aufzeichnungsbeginn. Ältere Zeit lässt sich nicht rekonstruieren und wird oben nicht hinzugezählt.';
  }

  @override
  String get statsDownloadsDeferred =>
      'Downloads sind noch nicht enthalten: Sie gehören zum ganzen Gerät, nicht zu einem Profil.';

  @override
  String get statsShareWrapped => 'Wrapped teilen';

  @override
  String get statsWrappedTitle => 'Mein Hutatsu Wrapped';

  @override
  String statsInvalidEntries(int count) {
    return '$count unlesbare Einträge wurden übersprungen.';
  }

  @override
  String statsDurationSeconds(int count) {
    return '$count Sek.';
  }

  @override
  String statsDurationMinutes(int count) {
    return '$count Min.';
  }

  @override
  String statsDurationHoursMinutes(int hours, int minutes) {
    return '$hours Std. $minutes Min.';
  }

  @override
  String get statsRecordedCaveat =>
      'Aufgezeichnete Zeit zählt Inhaltssekunden: Wiedergabe bis 2x zählt voll, schnellere Wiedergabe höchstens doppelt so viel wie die Echtzeit insgesamt über alle Titel, und Sprünge zählen nicht. Manga-Zeit wird mit 20 Sekunden pro Seite geschätzt, höchstens eine angerechnete Seite pro zwei Sekunden insgesamt.';

  @override
  String get statsSharePeriodMonth => 'Zeitraum: dieser Monat';

  @override
  String get statsSharePeriodYear => 'Zeitraum: dieses Jahr';

  @override
  String get statsSharePeriodAll => 'Zeitraum: gesamte aufgezeichnete Zeit';

  @override
  String statsCurrentStreakAllTime(int count) {
    return 'Aktuelle Serie, insgesamt (Tage): $count';
  }

  @override
  String statsLongestStreakAllTime(int count) {
    return 'Längste Serie, insgesamt (Tage): $count';
  }

  @override
  String get smartDownloads => 'Intelligente Downloads';

  @override
  String get smartDownloadsSubtitle =>
      'Die nächsten Folgen oder Kapitel deiner Titel automatisch bereithalten, nur für dieses Profil.';

  @override
  String smartNextCount(int count) {
    return 'Nächste $count behalten';
  }

  @override
  String get smartWifiOnly => 'Nur WLAN';

  @override
  String get smartWifiOnlySubtitle =>
      'Intelligente Downloads starten nur in einem unbegrenzten Netzwerk. Laufende Downloads werden bei Netzwerkwechsel nicht gestoppt.';

  @override
  String get smartStorageCap => 'Speicherlimit (intelligent)';

  @override
  String get smartNoCap => 'Kein Limit';

  @override
  String smartCapGb(int gb) {
    return '$gb GB';
  }

  @override
  String smartPoolUsage(String used, String cap) {
    return 'Intelligente Downloads: $used von $cap (manuelle Downloads zählen nicht)';
  }

  @override
  String smartPoolUsageNoCap(String used) {
    return 'Intelligente Downloads: $used (manuelle Downloads zählen nicht)';
  }

  @override
  String get smartDeleteFinished => 'Nach dem Ansehen löschen';

  @override
  String get smartDeleteFinishedSubtitle =>
      'Intelligente Downloads nach dem Ansehen entfernen. Angeheftete und manuelle Downloads werden nie automatisch entfernt.';

  @override
  String get smartWaitingWifi => 'Wartet auf WLAN';

  @override
  String get smartStorageFull =>
      'Intelligenter Speicher voll — manuell löschen oder Limit erhöhen. Manuelle Downloads gehen weiter.';

  @override
  String get smartUnknownSize =>
      'Einige intelligente Downloads haben unbekannte Größe (eigener Ordner); neue pausieren, bis Größen bekannt sind. Lösche den Download unbekannter Größe, um die Pause aufzuheben.';

  @override
  String get smartBudget => 'Download-Speicherbudget';

  @override
  String smartBudgetUsage(String used, String budget, String remaining) {
    return 'Alle Downloads: $used von $budget ($remaining frei, manuelle zählen mit)';
  }

  @override
  String smartBudgetUsageNoLimit(String used) {
    return 'Alle Downloads: $used (manuelle zählen mit)';
  }

  @override
  String smartBudgetUnknown(int count) {
    return '$count mit unbekannter Größe';
  }

  @override
  String get smartBudgetExceeded =>
      'Download-Budget erreicht — intelligente Downloads pausieren. Lösche selbst etwas oder erhöhe das Budget; nichts wird automatisch gelöscht. Manuelle Downloads gehen weiter.';

  @override
  String get smartBudgetUnknownSize =>
      'Einige Downloads haben unbekannte Größe; intelligente pausieren, bis Größen bekannt sind oder das Budget ausgeschaltet wird. Manuelle gehen weiter. Lösche den Download unbekannter Größe, um die Pause aufzuheben.';

  @override
  String get smartCapCorrupt =>
      'Das gespeicherte Speicherlimit für intelligente Downloads konnte nicht gelesen werden; sie pausieren. Mit den Tasten − / + ein neues Limit setzen oder ausschalten. Manuelle Downloads gehen weiter.';

  @override
  String get smartBudgetCorrupt =>
      'Das gespeicherte Download-Budget konnte nicht gelesen werden; intelligente Downloads pausieren. Mit den Tasten − / + ein neues Budget setzen oder ausschalten. Manuelle Downloads gehen weiter.';

  @override
  String get smartLimitsNote =>
      'Läuft, solange die App offen ist. Kapitel laden einzeln im Vordergrund. Torrent- und DASH-Quellen folgen denselben Grenzen wie manuelle Downloads.';

  @override
  String get smartPin => 'Anheften (behalten)';

  @override
  String get smartUnpin => 'Lösen';

  @override
  String get transferTitle => 'Auf ein anderes Gerät übertragen';

  @override
  String get transferSubtitle =>
      'Bibliothek, Verlauf und Profil über dein Heim-WLAN';

  @override
  String get transferReceiveHere => 'Auf diesem Gerät empfangen';

  @override
  String get transferSendFromHere => 'Von diesem Gerät senden';

  @override
  String get transferSendToDevice => 'An ein Gerät mit QR-Code senden';

  @override
  String get transferReceiveFromDevice =>
      'Von einem Gerät mit QR-Code empfangen';

  @override
  String get transferChooseProfile => 'Zu sendendes Profil';

  @override
  String get transferSourcesNote =>
      'Erweiterungen und Quellen werden nicht übertragen. Installiere sie auf dem neuen Gerät erneut. Logins und Token werden nie übertragen.';

  @override
  String get transferIncognitoNote =>
      'Inkognito ist an. Dein vorhandener Verlauf wird trotzdem gesendet, wenn du fortfährst.';

  @override
  String get transferScanQr => 'QR-Code scannen';

  @override
  String get transferShowQrHint =>
      'Öffne auf dem anderen Gerät „Auf ein anderes Gerät übertragen“ und scanne diesen Code.';

  @override
  String transferExpiresIn(int seconds) {
    return 'Code läuft in $seconds Sekunden ab';
  }

  @override
  String get transferWaiting => 'Warten auf das andere Gerät…';

  @override
  String get transferSasTitle => 'Code prüfen';

  @override
  String transferSasBody(String peer) {
    return 'Beide Geräte müssen denselben Code zeigen. Verbunden mit $peer.';
  }

  @override
  String get transferSasMatch => 'Codes stimmen überein';

  @override
  String get transferSasReject => 'Codes stimmen nicht überein';

  @override
  String get transferPreviewTitle => 'Vor dem Übertragen prüfen';

  @override
  String transferPreviewNew(int count) {
    return '$count neue Einträge';
  }

  @override
  String transferPreviewUpdated(int count) {
    return '$count durch neueren Verlauf aktualisiert';
  }

  @override
  String transferPreviewExisting(int count) {
    return '$count bereits hier';
  }

  @override
  String transferPreviewConflicts(int count) {
    return '$count Konflikte hier unverändert gelassen';
  }

  @override
  String transferPreviewRejected(int count) {
    return '$count Einträge abgelehnt';
  }

  @override
  String transferPreviewSettings(int count) {
    return '$count Einstellungen unterscheiden sich';
  }

  @override
  String get transferApplySettings =>
      'Abweichende Einstellungen auch übernehmen';

  @override
  String get transferTargetProfile => 'Einträge in Profil legen';

  @override
  String transferCreateProfile(String name) {
    return 'Profil $name erstellen';
  }

  @override
  String get transferProfileNoPin =>
      'Ein übertragenes Profil kommt ohne PIN an. Sperre es auf diesem Gerät erneut, wenn du möchtest.';

  @override
  String get transferCommit => 'Einträge hierher übertragen';

  @override
  String get transferCancel => 'Abbrechen';

  @override
  String transferWorking(int done, int total) {
    return 'Übertragen… $done/$total';
  }

  @override
  String get transferDone =>
      'Fertig. Einträge wurden zusammengeführt; hier wurde nichts gelöscht.';

  @override
  String get transferDoneAlready =>
      'Bereits früher übertragen. Nichts wurde doppelt angewendet.';

  @override
  String get transferFailed =>
      'Übertragung fehlgeschlagen. Nichts wurde geändert.';

  @override
  String get transferErrorExpired =>
      'Dieser Übertragungscode ist abgelaufen oder wurde bereits verwendet. Erstelle einen neuen QR-Code.';

  @override
  String get transferErrorRefused =>
      'Die Übertragung wurde abgelehnt. Nichts wurde geändert.';

  @override
  String get transferErrorTimeout =>
      'Die Übertragung ist abgelaufen. Nichts wurde geändert.';

  @override
  String get transferErrorBadQr =>
      'Dieser QR-Code stimmt nicht überein. Erstelle einen neuen QR-Code.';

  @override
  String get transferErrorUpdate =>
      'Aktualisiere Hutatsu auf beiden Geräten, um Daten zu übertragen.';

  @override
  String get transferErrorTooLarge =>
      'Diese Bibliothek ist zu groß für eine einzige Übertragung.';

  @override
  String get transferErrorDisconnected =>
      'Das andere Gerät wurde getrennt. Nichts wurde geändert.';

  @override
  String get transferErrorNoNetwork => 'Verbinde dieses Gerät zuerst mit WLAN.';

  @override
  String get transferNothing => 'Nichts Neues zu übertragen.';

  @override
  String transferDirectionSend(String peer) {
    return 'Senden an $peer';
  }

  @override
  String transferDirectionReceive(String peer) {
    return 'Empfangen von $peer';
  }

  @override
  String get transferCommitting =>
      'Wird auf diesem Gerät gespeichert… Dieser Schritt kann nicht abgebrochen werden.';

  @override
  String get transferErrorAdoptFailed =>
      'Die Einträge wurden gespeichert, aber das Profil konnte nicht hinzugefügt werden. Starte die App neu und prüfe deine Profile.';

  @override
  String get transferGuestBucketNote =>
      'Du bist abgemeldet: Die Einträge landen in den Gastdaten auf diesem Gerät, und es wird kein Kontoprofil erstellt.';

  @override
  String transferPreviewAdultRejected(int count) {
    return '$count Erwachsenen-Einträge für ein Kinderprofil abgelehnt';
  }

  @override
  String transferPreviewSenderKids(String value) {
    return 'Senderprofil ist Kinderprofil: $value';
  }

  @override
  String transferPreviewTargetKids(String value) {
    return 'Zielprofil ist Kinderprofil: $value';
  }

  @override
  String get transferErrorPreviewStale =>
      'Die Daten auf diesem Gerät haben sich während der Prüfung geändert. Es wurde nichts geändert; starte die Übertragung erneut.';

  @override
  String get transferPairNote =>
      'Ein Gerät zeigt den QR-Code, das andere scannt ihn mit der Handykamera. TV-zu-TV und Desktop werden nicht unterstützt.';

  @override
  String get smartCollections => 'Smarte Sammlungen';

  @override
  String get newSmartCollection => 'Neue smarte Sammlung';

  @override
  String get editSmartCollection => 'Smarte Sammlung bearbeiten';

  @override
  String get smartCollectionNameHint => 'z. B. Ungesehene Action';

  @override
  String get smartLocalOnlyNote =>
      'Smarte Sammlungen liegen nur auf diesem Gerät für dieses Profil. Sie werden nicht mit deinem Konto synchronisiert.';

  @override
  String get smartMatchAll => 'Alle Regeln erfüllen';

  @override
  String get smartMatchAny => 'Beliebige Regel erfüllen';

  @override
  String get smartAddRule => 'Regel hinzufügen';

  @override
  String get smartNoRules =>
      'Noch keine Regeln. Eine Sammlung ohne Regeln trifft nichts — füge eine Regel hinzu.';

  @override
  String get smartRuleGenre => 'Genre';

  @override
  String get smartRuleWatchStatus => 'Mein Status';

  @override
  String get smartRulePublicationStatus => 'Veröffentlichungsstatus';

  @override
  String get smartRuleCatalogueScore => 'Katalogbewertung (0-100)';

  @override
  String get smartRuleUserScore => 'Meine Bewertung';

  @override
  String get smartRuleYear => 'Erscheinungsjahr';

  @override
  String get smartRuleSource => 'Quelle';

  @override
  String get smartRuleSavedFrom => 'Gespeichert von';

  @override
  String get smartRuleMediaType => 'Typ';

  @override
  String get smartRuleUnwatched => 'Noch nicht begonnen';

  @override
  String get smartRuleStaleDays => 'Seit Tagen unberührt';

  @override
  String smartStaleSummary(int days) {
    return 'Seit mindestens $days Tagen unberührt';
  }

  @override
  String get smartGenreAnyNote =>
      'Ein Titel trifft zu, wenn er eines der gewählten Genres hat.';

  @override
  String get smartYearUnknownNote =>
      'Gespeicherte Titel mit bekanntem Erscheinungsjahr können beurteilt werden; ältere ohne Jahr zählen als unbekannt, bis du ihre Details erneut öffnest. Früher gespeicherte Titel oder Titel ohne Erscheinungsjahr von ihrer Quelle kann eine Jahresregel nicht beurteilen. Neu gespeicherte Titel tragen ihr Jahr, wenn die Quelle es angibt.';

  @override
  String get smartPreviewTitle => 'Vorschau';

  @override
  String smartPreviewMatched(int count) {
    return '$count Titel treffen zu';
  }

  @override
  String smartPreviewUnknown(int count) {
    return '$count Titel konnten nicht beurteilt werden (fehlende Daten)';
  }

  @override
  String smartPreviewGated(int count) {
    return '$count Titel für Erwachsene von diesem Profil ausgeblendet';
  }

  @override
  String get smartPreviewEmpty => 'Noch keine Titel erfüllen diese Regeln.';

  @override
  String get smartPreviewAllUnknown =>
      'Nichts traf zu, und einige Titel konnten wegen fehlender Daten nicht beurteilt werden.';

  @override
  String get smartDeleteCollection => 'Smarte Sammlung löschen';

  @override
  String smartDeleteConfirm(String name) {
    return '$name löschen? Deine Titel bleiben; nur dieser Regelsatz geht.';
  }

  @override
  String get smartSaveFailed =>
      'Speichern fehlgeschlagen. Der Name ist vielleicht vergeben oder ein Limit erreicht.';

  @override
  String smartRuleLimit(int count) {
    return 'Höchstens $count Regeln pro Sammlung.';
  }

  @override
  String get smartMin => 'Min';

  @override
  String get smartMax => 'Max';

  @override
  String get smartDays => 'Tage';

  @override
  String get smartInvalidRange =>
      'Gib einen gültigen Bereich ein (Min nicht über Max).';

  @override
  String get smartPickValues => 'Werte wählen';

  @override
  String get smartCustomValueHint => 'Eigenen Wert hinzufügen';

  @override
  String get smartRemoveRule => 'Regel entfernen';

  @override
  String smartMoreTitles(int count) {
    return 'und $count weitere';
  }

  @override
  String get smartPubOngoing => 'Laufend';

  @override
  String get smartPubCompleted => 'Abgeschlossen';

  @override
  String get smartPubHiatus => 'Pause';

  @override
  String get smartPubCancelled => 'Abgebrochen';

  @override
  String get smartPubUnknown => 'Unbekannt';

  @override
  String get smartTypeManga => 'Manga';

  @override
  String get smartTypeNovel => 'Roman';

  @override
  String get smartUnreadableNote =>
      'Smarte Sammlungen auf diesem Gerät konnten nicht gelesen werden (sie stammen möglicherweise aus einer neueren Version). Sie bleiben unverändert erhalten; Erstellen und Bearbeiten sind pausiert.';

  @override
  String get smartCorruptNote =>
      'Einige smarte Sammlungen auf diesem Gerät konnten nicht gelesen werden und bleiben unverändert erhalten. Die angezeigten funktionieren weiterhin; Erstellen und Bearbeiten sind nicht pausiert.';

  @override
  String smartOrderTruncated(int count) {
    return '$count übereinstimmende Titel konnten nicht in die gemerkte Reihenfolge aufgenommen werden (Limit erreicht oder unbrauchbare ID).';
  }

  @override
  String get becauseYou => 'Weil du…';

  @override
  String becauseYouFinished(String title, String genres) {
    return 'Weil du $title beendet hast · $genres';
  }

  @override
  String becauseYouWatching(String title, String genres) {
    return 'Weil du $title schaust · $genres';
  }

  @override
  String becauseYouReading(String title, String genres) {
    return 'Weil du $title liest · $genres';
  }

  @override
  String get becauseYouToggleSubtitle =>
      'Persönliche Empfehlungen aus Genres, die du beendet hast, verfolgst oder abgebrochen hast, auf diesem Gerät berechnet.';

  @override
  String get liveActivityDownloading => 'Wird heruntergeladen';

  @override
  String get liveActivityNowPlaying => 'Wird abgespielt';

  @override
  String get liveActivityPaused => 'Pausiert';

  @override
  String get liveActivityQueued => 'Wartet auf Download';

  @override
  String liveActivityDownloadsCount(int count) {
    return '$count Downloads';
  }

  @override
  String get liveActivityShowTitles => 'Titel in Live Activity anzeigen';

  @override
  String get liveActivityShowTitlesBody =>
      'Erlaubt nachweislich sichere Titel auf iOS Sperrbildschirm und Dynamic Island. Downloads und sensible Titel bleiben immer generisch.';

  @override
  String get liveActivityFinalizing => 'Verarbeitung…';

  @override
  String get liveActivityStale => 'Hutatsu öffnen zum Aktualisieren';

  @override
  String get liveActivityReconnect => 'Hutatsu öffnen zum erneuten Verbinden';

  @override
  String get liveActivityTvRemote => 'TV-Fernbedienung';

  @override
  String get siriSpotlightTitle => 'Siri & Spotlight';

  @override
  String get siriSpotlightBody =>
      'Siri und Kurzbefehle können die Wiedergabe fortsetzen oder Titel suchen und deine Bibliothek in Spotlight indexieren. Titel für Erwachsene, nicht für Kinder geprüfte Titel und der Inkognito-Modus werden nie indexiert.';

  @override
  String get spotlightInLibrary => 'In deiner Hutatsu-Bibliothek';

  @override
  String get siriNothingToContinue => 'Noch nichts zum Fortsetzen';

  @override
  String get bgTasksTitle => 'Hintergrundprüfung & Downloads';

  @override
  String get bgTasksBody =>
      'iOS darf Hutatsu wecken, um neue Folgen zu prüfen und Smart Downloads fortzusetzen. iOS entscheidet, ob und wann das läuft — der Zeitpunkt ist nie garantiert, und für Kids-Profile oder Inkognito läuft es nie.';

  @override
  String get bgWifiOnlyTitle => 'Hintergrund-Downloads nur per WLAN';

  @override
  String get bgWifiOnlyBody =>
      'Downloads im Hintergrund nur per WLAN fortsetzen und bei niedrigem Akku oder Stromsparmodus pausieren.';

  @override
  String get widgetShowTitles => 'Titel im Widget anzeigen';

  @override
  String get widgetShowTitlesBody =>
      'Erlaubt dem Widget „Weiter ansehen“, Titel und Cover zu zeigen. Kinderprofile und sensible Titel bleiben immer generisch; Inkognito leert es.';

  @override
  String get widgetAddTitle => 'Weiter-ansehen-Widget hinzufügen';

  @override
  String get widgetAddBody =>
      'Bitte den Launcher, das Weiter-ansehen-Widget anzupinnen. Manche Launcher unterstützen das nicht; Kids-Profile und Inkognito können es nicht hinzufügen.';

  @override
  String get widgetAddUnsupported =>
      'Dieser Launcher kann das Widget nicht hinzufügen. Halte den Startbildschirm gedrückt und füge es aus der Widget-Liste hinzu.';

  @override
  String get widgetStatusChecking => 'Installierte Widgets werden geprüft…';

  @override
  String get widgetStatusUnknown => 'Installierte Widgets: unbekannt';

  @override
  String widgetInstalledCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Weiter-Widgets installiert',
      one: '$count Weiter-Widget installiert',
    );
    return '$_temp0';
  }

  @override
  String get widgetAddRequested =>
      'Launcher gefragt — dort bestätigen, um das Widget hinzuzufügen. Es ist noch nicht installiert.';

  @override
  String get shareExtensionTitle => 'An Hutatsu teilen';

  @override
  String get shareExtensionBody =>
      'Erlaubt dem Teilen-Menü, Links und Text zum Suchen oder Speichern an Hutatsu zu senden. Kinderprofile erhalten nichts; Inkognito kann nur suchen, nie speichern.';

  @override
  String get savedLinksTitle => 'Gespeicherte Links';

  @override
  String get savedLinksEmpty =>
      'Noch keine gespeicherten Links. Teile einen Link aus einer anderen App an Hutatsu und wähle Speichern.';

  @override
  String get savedLinkSaved => 'Link gespeichert';

  @override
  String get widgetOpenToContinue => 'Öffne Hutatsu, um fortzufahren';

  @override
  String get widgetEpisode => 'Folge';

  @override
  String widgetEpisodeNumber(String number) {
    return 'Folge $number';
  }

  @override
  String widgetMinutesLeft(int minutes) {
    return 'Noch $minutes Min.';
  }

  @override
  String get widgetUnderMinuteLeft => 'Weniger als eine Minute übrig';

  @override
  String get analyticsTitle => 'Nutzungsanalyse';

  @override
  String get analyticsBody =>
      'Bildschirmnamen plus Firebase App-/Geräte-/Sitzungsdaten; geräteweit, aus für Gäste, Kids und Inkognito';

  @override
  String get analyticsDisclosure =>
      'Wenn dies ein ist und du mit einem Nicht-Kids-Profil angemeldet bist, sendet Hutatsu an Google Firebase die Namen der App-Bildschirme (zum Beispiel /settings) plus automatische App-, Geräte- und Sitzungsdaten von Firebase. Außerdem sendet es Detailseiten-Funnel-Stufen (Ansehen/Abspielen/Herunterladen/Favorit, Ergebnis, Inhaltskategorie, Handy/TV, Hero/Episode/Detailseite) nur als feste Bezeichnungen; dieselben Bezeichnungen können als Breadcrumb in Absturzberichten erscheinen. Titel, Suchen, Kontonamen oder -IDs und Profil-IDs werden nicht gesendet. Gäste, Kids-Profile und Inkognito bleiben immer aus. Ausschalten stoppt die weitere Erfassung und löscht wartende Analytics-Daten auf diesem Gerät; bereits an Google gesendete Daten können aus der App nicht zurückgeholt werden. Das Einschalten des Opt-outs für Absturzberichte stoppt auch diese Funnel-Stufen und Breadcrumbs, und das Ausschalten dieses Schalters stoppt auch die Funnel-Breadcrumbs in Absturzberichten. Dieser Schalter steuert Analytics und die Leistungsüberwachung, nicht Absturzberichte oder Benachrichtigungen.';

  @override
  String get appCheckTitle => 'App-Integritätsprüfung (Überwachungsmodus)';

  @override
  String get appCheckBody =>
      'Firebase App Check prüft, ob dies eine echte Hutatsu-App ist; nur Überwachung, blockiert nie Funktionen';

  @override
  String get appCheckDisclosure =>
      'Wenn du mit einem Nicht-Kids-Profil angemeldet bist und Inkognito aus ist, bittet Hutatsu Google Firebase App Check zu prüfen, ob Anfragen von einer echten, unveränderten App stammen (Play Integrity auf Android, App Attest/DeviceCheck auf iOS). Dies ist nur ein Überwachungsmodus: Nichts wird blockiert, und wenn die Prüfung fehlschlägt, funktioniert die App wie gewohnt weiter. Keine Titel, Suchen, Konto- oder Profil-IDs werden gesendet. Gäste, Kids-Profile und Inkognito starten sie nie; wenn du danach zu einem davon wechselst, fordert Hutatsu keine neuen Token mehr an, bis du zurückwechselst oder die App neu startest. Auf Apple TV ist sie nicht verfügbar und bleibt aus.';

  @override
  String get performanceTitle => 'Leistungsüberwachung';

  @override
  String get performanceBody =>
      'Statische Zeitspuren für Start und Bildschirmdarstellung; gleicher Schalter wie Analytics, aus für Gäste, Kids und Inkognito';

  @override
  String get performanceDisclosure =>
      'Wenn du mit einem Nicht-Kids-Profil angemeldet bist, Inkognito aus ist und der Analytics-Schalter oben an ist, sendet Hutatsu an Google Firebase Performance Monitoring Zeitspuren nur mit statischen Namen (App-Start und Bildschirmdarstellung) plus die automatischen App- und Geräteleistungsdaten von Firebase. Die automatische Überwachung von Netzwerkanfragen ist deaktiviert, und Titel, Suchanfragen, URLs, Konto- oder Profil-IDs und benutzerdefinierte Attribute werden nicht gesendet. Gäste, Kids-Profile, Inkognito und das Ausschalten des Analytics-Schalters halten sie immer aus; der Wechsel zu einem davon stoppt die Erfassung und verwirft laufende Spuren, aber bereits an Google gesendete Daten können aus der App nicht zurückgeholt werden. Auf Apple TV ist sie nicht verfügbar und bleibt aus.';

  @override
  String get sourceTransparencyTitle => 'Quellen & Qualität';

  @override
  String get sourceTransparencyBody =>
      'Was jede Quelle für diese Folge meldet. Unbekannt heißt noch nicht geprüft, nicht fehlend.';

  @override
  String get checkSources => 'Quellen prüfen';

  @override
  String get checkingSources => 'Quellen werden geprüft…';

  @override
  String get sourceAvailable => 'Verfügbar';

  @override
  String get sourceUnavailable => 'Nicht verfügbar';

  @override
  String get sourceHealthUnknown => 'Noch nicht geprüft';

  @override
  String get sourceResponding => 'Antwortet';

  @override
  String get sourceRespondingSlowly => 'Antwortet langsam';

  @override
  String get sourceSkipped => 'Vorerst übersprungen';

  @override
  String get sourceRateLimited => 'Ratenbegrenzt — später erneut versuchen';

  @override
  String get sourceQualityUnknown => 'Qualität unbekannt';

  @override
  String sourceQualityList(String qualities) {
    return 'Qualität: $qualities';
  }

  @override
  String get sourceSubtitlesUnknown => 'Untertitel unbekannt';

  @override
  String get sourceSubtitlesNone => 'Keine Untertitel gemeldet';

  @override
  String sourceSubtitlesList(String languages) {
    return 'Untertitel: $languages';
  }

  @override
  String get lastSuccessfulSource => 'Letzte erfolgreiche Quelle';

  @override
  String lastSuccessfulSourceValue(String name, String time) {
    return '$name · $time';
  }

  @override
  String lastSuccessfulSourceQuality(String name, String quality, String time) {
    return '$name · $quality · $time';
  }

  @override
  String get sourceTransparencyEmpty => 'Noch keine Quellen anzuzeigen';

  @override
  String sourceTransparencyRetryAt(String time) {
    return 'Erneut versuchen nach $time';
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
    return 'Geprüft $time';
  }

  @override
  String get detailHandoffOffer =>
      'Mach dort weiter, wo du auf deinem anderen Gerät aufgehört hast';

  @override
  String get detailHandoffFromTv => 'Von deinem Fernseher';

  @override
  String get detailHandoffFromPhone => 'Von deinem Handy';

  @override
  String get detailHandoffOpen => 'Öffnen';

  @override
  String get detailHandoffConflict =>
      'Beide Geräte haben eine andere Stelle gespeichert. Welche soll gelten?';

  @override
  String get detailHandoffKeepMine => 'Dieses Gerät behalten';

  @override
  String get detailHandoffKeepOther => 'Das andere Gerät verwenden';

  @override
  String get webtoonPageGap => 'Webtoon-Seitenabstand';

  @override
  String get findInChapter => 'Im Kapitel suchen';

  @override
  String get findInChapterHint => 'Dieses Kapitel durchsuchen…';

  @override
  String get findInChapterNoResults => 'Keine Treffer in diesem Kapitel';

  @override
  String findInChapterResults(int count) {
    return '$count Treffer';
  }

  @override
  String get plugins => 'Plugins';

  @override
  String get pluginsSubtitle =>
      'Plugins für dieses Profil installieren und verwalten';

  @override
  String get pluginNotRunningYet =>
      'Installierte Plugins laufen noch nicht. Die Ausführung kommt in einem späteren Update; die Installation zeichnet das Plugin nur auf und prüft es.';

  @override
  String get pluginInstalledEmpty => 'Noch keine Plugins installiert.';

  @override
  String get pluginOfficialRepo => 'Offizielles Hutatsu-Repository';

  @override
  String get pluginOfficialRepoSubtitle =>
      'Von Hutatsu veröffentlichte Plugins';

  @override
  String get pluginAddFromIndex => 'Aus Index hinzufügen';

  @override
  String get pluginSideload => 'Manuell installieren (Sideload)';

  @override
  String get pluginIndexUrlLabel => 'Index-URL (https)';

  @override
  String get pluginFetchIndex => 'Index laden';

  @override
  String get pluginChooseFromIndex => 'Plugin auswählen';

  @override
  String get pluginManifestPasteLabel => 'Plugin-Manifest einfügen (JSON)';

  @override
  String get pluginExpectedHashLabel => 'Erwarteter SHA-256-Hash';

  @override
  String get pluginSideloadWarning =>
      'Manuelle Installationen stammen nicht aus einem Index. Fahren Sie nur fort, wenn Sie der Quelle vertrauen und der Hash mit dem des Herausgebers übereinstimmt.';

  @override
  String get pluginSideloadAck =>
      'Ich verstehe das Risiko der manuellen Installation';

  @override
  String get pluginConsentTitle => 'Plugin-Berechtigungen';

  @override
  String get pluginConsentBody =>
      'Dieses Plugin verlangt die folgenden Berechtigungen. Sensible Berechtigungen brauchen Ihre ausdrückliche Zustimmung, einzeln.';

  @override
  String get pluginSensitive => 'Sensibel';

  @override
  String get pluginUpdateConsentAck =>
      'Ich verstehe, dass dieses Update das Plugin und seine Berechtigungen ändert und es für jedes Profil ausgeschaltet wird.';

  @override
  String get pluginEnableForProfile => 'Für dieses Profil aktiviert';

  @override
  String get pluginDisabled => 'Aus';

  @override
  String get pluginUninstallTitle => 'Plugin deinstallieren?';

  @override
  String get pluginUninstallBody =>
      'Das Plugin, sein geprüftes Artefakt und seine Schalter pro Profil werden entfernt.';

  @override
  String get pluginProvenanceOfficial => 'Offizieller Index';

  @override
  String get pluginProvenanceCommunity => 'Community-Index';

  @override
  String get pluginProvenanceSideload => 'Manuelle Installation';

  @override
  String get pluginKindExtension => 'Erweiterung';

  @override
  String get pluginKindPlayer => 'Player';

  @override
  String get pluginKindReader => 'Reader';

  @override
  String get pluginKindMetadata => 'Metadaten';

  @override
  String get pluginKindSync => 'Sync';

  @override
  String get pluginCapCatalogProvide => 'Katalog bereitstellen';

  @override
  String get pluginCapSearchProvide => 'Suche bereitstellen';

  @override
  String get pluginCapMediaResolve => 'Medien-URLs auflösen';

  @override
  String get pluginCapPlaybackProvide => 'Wiedergabe bereitstellen';

  @override
  String get pluginCapSubtitleProvide => 'Untertitel bereitstellen';

  @override
  String get pluginCapChapterProvide => 'Kapitel bereitstellen';

  @override
  String get pluginCapPageProvide => 'Seiten bereitstellen';

  @override
  String get pluginCapTtsProvide => 'Text-to-Speech bereitstellen';

  @override
  String get pluginCapDictionaryProvide => 'Wörterbuch bereitstellen';

  @override
  String get pluginCapReadingModeProvide => 'Lesemodi bereitstellen';

  @override
  String get pluginCapMetadataProvide => 'Metadaten bereitstellen';

  @override
  String get pluginCapSyncRead => 'Sync-Daten lesen';

  @override
  String get pluginCapSyncWrite => 'Sync-Daten schreiben';

  @override
  String get pluginCapTrackerSyncProvide => 'Mit Trackern synchronisieren';

  @override
  String get pluginCapBackupProvide => 'Sicherung bereitstellen';

  @override
  String get pluginCapNetworkFetch => 'Daten aus dem Netzwerk laden';

  @override
  String get pluginCapOwnStorage => 'Eigenen Speicher nutzen';

  @override
  String get pluginCapDownloadWrite => 'Downloads schreiben';

  @override
  String get pluginCapNotificationShow => 'Benachrichtigungen anzeigen';

  @override
  String get pluginKidsBlocked =>
      'Plugins sind für Kinderprofile nicht verfügbar.';

  @override
  String get pluginIncognitoBlocked =>
      'Plugins können im Inkognito-Modus nicht installiert oder eingeschaltet werden.';

  @override
  String get pluginIdentityBlocked =>
      'Ihr Profil ist noch nicht geladen, daher sind Plugins nicht verfügbar.';

  @override
  String get pluginAdultToggleNeeded =>
      'Dieses Plugin ist für Erwachsene. Aktivieren Sie zuerst die 18+-Schalter in Datenschutz.';

  @override
  String get pluginHashMismatch =>
      'Die heruntergeladene Datei stimmt nicht mit ihrem SHA-256-Hash überein, daher wurde nichts installiert.';

  @override
  String get pluginFetchFailed =>
      'Die Plugin-Quelle war nicht erreichbar. Nichts wurde geändert.';

  @override
  String get pluginIndexInvalid =>
      'Dieser Index ist kein gültiger Plugin-Index. Nichts wurde installiert.';

  @override
  String get pluginManifestInvalid =>
      'Dieses Manifest ist ungültig. Nichts wurde installiert.';

  @override
  String get pluginAlreadyInstalled => 'Dieses Plugin ist bereits installiert.';

  @override
  String get pluginNotInstalled => 'Dieses Plugin ist nicht installiert.';

  @override
  String get pluginTooMany =>
      'Zu viele Plugins sind installiert. Deinstallieren Sie zuerst eines.';

  @override
  String get pluginInstalledBadge => 'Installiert';

  @override
  String get pluginUpdateBadge => 'Update verfügbar';

  @override
  String get pluginDetailManifestHash => 'Manifest-SHA-256';

  @override
  String get pluginDetailArtifactHash => 'Artefakt-SHA-256';

  @override
  String get pluginDetailEntryHash => 'Entry-SHA-256 (gepinnt)';

  @override
  String get pluginDetailIndexSource => 'Index-Quelle';

  @override
  String get pluginDetailAuthor => 'Autor';

  @override
  String get pluginUnknownAuthor => 'Unbekannt';

  @override
  String get pluginNsfwBadge => '18+';

  @override
  String get pluginStoreCorrupt =>
      'Einige gespeicherte Plugin-Einträge sind beschädigt. Installieren, Aktualisieren und Aktivieren sind pausiert, Deaktivieren und Deinstallieren funktionieren weiterhin.';

  @override
  String get pluginNoChange => 'Dieses Plugin ist bereits aktuell.';

  @override
  String get pluginConsentNeeded =>
      'Stimmen Sie jeder sensiblen Berechtigung zu, um fortzufahren.';

  @override
  String get pluginGateRejected =>
      'Dieses Plugin wurde von den Sicherheitsprüfungen abgelehnt. Nichts wurde geändert.';

  @override
  String get pluginVersionTooOld =>
      'Dieses Plugin braucht eine neuere Version von Hutatsu.';

  @override
  String get pluginUrlRejected =>
      'Diese Adresse ist keine erlaubte öffentliche https-Adresse.';

  @override
  String get pluginSideloadHashNeeded =>
      'Die manuelle Installation braucht den genauen SHA-256-Hash des Herausgebers.';

  @override
  String get pluginWorking => 'Arbeitet…';

  @override
  String get pluginDetailVersion => 'Version';

  @override
  String get pluginDetailKind => 'Typ';

  @override
  String get pluginDetailSource => 'Quelle';

  @override
  String get pluginDisableAction => 'Ausschalten';

  @override
  String get pluginDetailArtifactHost => 'Artefakt-Host';

  @override
  String get pluginDetailEntryHost => 'Entry-Host';

  @override
  String get pluginDetailHomepage => 'Homepage';

  @override
  String get pluginDetailArtifactPath => 'Artefaktpfad';

  @override
  String get pluginDetailEntryPath => 'Entry-Pfad';

  @override
  String get trailer => 'Trailer';

  @override
  String get gallery => 'Galerie';

  @override
  String get posterArtwork => 'Poster';

  @override
  String get backdropArtwork => 'Hintergrundbild';

  @override
  String get personalNotesTitle => 'Deine Notizen & Bewertung';

  @override
  String get personalLocalOnly =>
      'Nur auf diesem Gerät, nur für dieses Profil. Wird nie synchronisiert oder irgendwohin gesendet.';

  @override
  String get personalRating => 'Deine Bewertung';

  @override
  String get personalNotRated => 'Noch nicht bewertet';

  @override
  String get personalNote => 'Notiz';

  @override
  String get personalNoteEmpty =>
      'Noch keine Notiz. Füge hinzu, was du dir zu diesem Titel merken möchtest.';

  @override
  String get personalTags => 'Deine Tags';

  @override
  String get personalTagsHint =>
      'Durch Kommas getrennt, z. B. Favorit, nochmal schauen';

  @override
  String get personalEpisodeNotes => 'Episodennotizen';

  @override
  String get personalChapterNotes => 'Kapitelnotizen';

  @override
  String get personalEdit => 'Notizen & Bewertung bearbeiten';

  @override
  String get personalDeleteConfirm =>
      'Deine Bewertung, Notizen und Tags für diesen Titel löschen? Sie werden nur aus diesem Profil auf diesem Gerät entfernt.';

  @override
  String get statsPersonalTitle =>
      'Deine Bewertungen & Notizen (gesamte Zeit, dieses Profil)';

  @override
  String statsPersonalRated(int count) {
    return 'Von dir bewertete Titel: $count';
  }

  @override
  String statsPersonalAverage(String value) {
    return 'Deine durchschnittliche Bewertung: $value / 10';
  }

  @override
  String statsPersonalNotes(int count) {
    return 'Von dir geschriebene Notizen: $count';
  }

  @override
  String get detailWatched => 'Gesehen';

  @override
  String get detailNotWatched => 'Nicht gesehen';

  @override
  String get detailRead => 'Gelesen';

  @override
  String get detailNotRead => 'Nicht gelesen';

  @override
  String get detailMute => 'Stumm schalten';

  @override
  String get detailUnmute => 'Ton einschalten';

  @override
  String get detailPlayTrailer => 'Trailer abspielen';

  @override
  String get detailPauseTrailer => 'Trailer pausieren';

  @override
  String get detailTrailerFullscreen => 'Trailer im Vollbild öffnen';

  @override
  String detailRating(String value) {
    return 'Bewertung $value';
  }

  @override
  String get detailRatingUnknown => 'Bewertung unbekannt';

  @override
  String get detailYearUnknown => 'Jahr unbekannt';

  @override
  String get detailGenreUnknown => 'Genre unbekannt';

  @override
  String detailRatingValue(String value) {
    return 'Bewertung $value';
  }

  @override
  String detailYearValue(String value) {
    return 'Jahr $value';
  }

  @override
  String detailGenresValue(String value) {
    return 'Genres $value';
  }

  @override
  String get detailKidsBlockedTitle => 'Für Kids-Profile nicht verfügbar';

  @override
  String get detailKidsBlockedBody =>
      'Dieser Titel ist für Erwachsene markiert und bleibt in einem Kids-Profil verborgen.';

  @override
  String get unwatchedOnly => 'Nur ungesehene';

  @override
  String get unreadOnly => 'Nur ungelesene';

  @override
  String get sortAscending => 'Aufsteigend sortieren';

  @override
  String get sortDescending => 'Absteigend sortieren';

  @override
  String get previousSeason => 'Vorherige Staffel';

  @override
  String get nextSeason => 'Nächste Staffel';

  @override
  String get markAllWatched => 'Alle als gesehen markieren';

  @override
  String get markAllRead => 'Alle als gelesen markieren';

  @override
  String markAllWatchedQuestion(int count) {
    return '$count Episoden als gesehen markieren?';
  }

  @override
  String markAllReadQuestion(int count) {
    return '$count Kapitel als gelesen markieren?';
  }

  @override
  String bulkMarkSeasonWarning(int season) {
    return 'Dies markiert jede verfügbare Episode der Staffel $season, die noch nicht gesehen wurde. Du kannst es danach im Menü rückgängig machen, aber synchronisierter Tracker-Fortschritt wird nicht rückgängig gemacht.';
  }

  @override
  String get bulkMarkListWarning =>
      'Dies markiert jeden verfügbaren Eintrag dieser Liste, der noch nicht abgeschlossen ist. Du kannst es danach im Menü rückgängig machen, aber synchronisierter Tracker-Fortschritt wird nicht rückgängig gemacht.';

  @override
  String get undoBulkMark => 'Massenmarkierung rückgängig';

  @override
  String get bulkMarkUndone => 'Massenmarkierung rückgängig gemacht';

  @override
  String get undoBulkMarkUnavailable =>
      'Rückgängig ist für diese Markierung nicht mehr verfügbar';

  @override
  String get allEpisodesWatched => 'Alle Episoden gesehen';

  @override
  String get allChaptersRead => 'Alle Kapitel gelesen';

  @override
  String get remoteConfigTitle => 'Remote-Konfiguration';

  @override
  String get remoteConfigDisclosure =>
      'Hutatsu kann nicht-personenbezogene Feature-Flags und Kill-Switches (zum Beispiel einen Wartungsschalter) aus Firebase Remote Config herunterladen. Es werden keine Konto-, Profil-, Titel- oder Suchdaten gesendet, und nichts ist persönlich auf dich zugeschnitten. Heruntergeladen wird nur für ein angemeldetes Erwachsenenprofil bei ausgeschaltetem Inkognito-Modus; Gast, Kinder und Inkognito laden nie herunter. Firebase erhält die App-Installation und grundlegende Gerätedetails, die zum Bereitstellen der Konfiguration nötig sind. Schalte dies aus, um Downloads auf diesem Gerät zu stoppen — die App nutzt dann sichere lokale Standardwerte. Zum Wiedereinschalten ist ein angemeldetes Erwachsenenprofil nötig. Dieser Schalter steuert nur Remote Config, nicht Absturzberichte oder Benachrichtigungen.';

  @override
  String get remoteConfigStatusActive => 'Aktiv — für dieses Profil geprüft';

  @override
  String get remoteConfigStatusClosed =>
      'Gerade aus — lokale Standardwerte aktiv';

  @override
  String get remoteConfigStatusFetching => 'Suche nach Updates…';

  @override
  String get remoteConfigStatusFailed =>
      'Download fehlgeschlagen — lokale Standardwerte aktiv';

  @override
  String get remoteConfigStatusUnsupported =>
      'Auf diesem Gerät nicht verfügbar';

  @override
  String get crashReportsTitle => 'Absturzberichte';

  @override
  String get crashReportsDisclosure =>
      'Wenn Hutatsu abstürzt oder einen schweren Fehler hat, wird ein Bericht an Google Firebase Crashlytics gesendet nur mit Fehlertyp, Stacktrace, App-Version, Gerätemodell und Betriebssystem sowie statischem Kontext wie aktuellem Bildschirmnamen und Inhaltsmodus. Titel, Suchen, URLs und Konto- oder Profil-IDs werden nicht gesendet. Berichtet wird nur für ein angemeldetes Erwachsenenprofil bei ausgeschaltetem Inkognito; Gast, Kinder und Inkognito berichten nie. Schalte dies aus, um Absturzberichte auf diesem Gerät zu stoppen und nicht gesendete Berichte zu löschen; bereits gesendete Berichte können nicht zurückgeholt werden. Zum Wiedereinschalten ist ein angemeldetes Erwachsenenprofil nötig. Dieser Schalter steuert nur Absturzberichte.';

  @override
  String get crashReportsStatusActive => 'Aktiv — berichtet für dieses Profil';

  @override
  String get crashReportsStatusClosed => 'Derzeit aus — nichts wird berichtet';

  @override
  String get crashReportsStatusFailed =>
      'Start fehlgeschlagen — nichts wird berichtet';

  @override
  String get crashReportsStatusUnsupported =>
      'Auf diesem Gerät nicht verfügbar';

  @override
  String get pushNotificationsTitle => 'Push-Benachrichtigungen';

  @override
  String get pushNotificationsDisclosure =>
      'Hutatsu kann Broadcast-Benachrichtigungen (Neuigkeiten und Updates) über Firebase Cloud Messaging erhalten. Dieses Gerät abonniert ein allgemeines Ankündigungsthema; es werden keine Konto-, Profil-, Titel- oder Suchdaten gesendet, und Benachrichtigungen sind nicht persönlich an dich gerichtet. Firebase erhält die App-Installation und grundlegende Gerätedetails, die für die Zustellung nötig sind. Abonniert wird nur für ein angemeldetes Erwachsenenprofil mit ausgeschaltetem Inkognito-Modus; Gast, Kinder und Inkognito abonnieren nie, und ein Wechsel dorthin meldet dieses Gerät ab und löscht sein Benachrichtigungs-Token. Schalte dies aus, um Broadcast-Benachrichtigungen auf diesem Gerät zu stoppen. Zum Wiedereinschalten ist ein angemeldetes Erwachsenenprofil nötig. Dieser Schalter steuert nur Broadcast-Benachrichtigungen, nicht Episodenwarnungen, Absturzberichte oder Remote Config.';

  @override
  String get pushNotificationsStatusActive =>
      'Aktiv — für dieses Profil abonniert';

  @override
  String get pushNotificationsStatusClosed => 'Derzeit aus — nicht abonniert';

  @override
  String get pushNotificationsStatusPermissionDenied =>
      'Blockiert — Benachrichtigungsberechtigung ist in den Systemeinstellungen verweigert';

  @override
  String get pushNotificationsStatusFailed =>
      'Start fehlgeschlagen — nicht abonniert';

  @override
  String get pushNotificationsStatusUnsupported =>
      'Auf diesem Gerät nicht verfügbar';

  @override
  String get releaseScheduleTitle => 'Veröffentlichungsplan';

  @override
  String get releaseScheduleUnknown =>
      'Noch kein bestätigter Veröffentlichungsplan von der Quelle.';

  @override
  String releaseScheduleNext(int episode, String when) {
    return 'Folge $episode · $when';
  }

  @override
  String releaseScheduleIn(String countdown) {
    return 'in $countdown';
  }

  @override
  String get releaseScheduleReleased =>
      'Bereits veröffentlicht — der nächste Termin ist noch nicht bekannt.';

  @override
  String releaseScheduleSource(String source) {
    return 'Quelle: $source';
  }

  @override
  String get releaseScheduleStale =>
      'Diese Plandaten sind möglicherweise veraltet.';

  @override
  String get releaseScheduleFreshnessUnknown =>
      'Wie aktuell dieser Plan ist, ist unbekannt.';

  @override
  String get releaseScheduleNotify => 'Bei Veröffentlichung benachrichtigen';

  @override
  String get releaseScheduleNotifyOn =>
      'Veröffentlichungsbenachrichtigung für dieses Profil aktiv.';

  @override
  String get releaseScheduleNotifyOff =>
      'Veröffentlichungsbenachrichtigung aus.';

  @override
  String get releaseScheduleNotifyUnavailable =>
      'Melde dich mit einem Nicht-Kids-Profil und ohne Inkognito an, um Veröffentlichungsbenachrichtigungen zu erhalten.';

  @override
  String get releaseScheduleGenericTitle => 'Eine abonnierte Folge ist da';

  @override
  String releaseScheduleBody(int episode) {
    return 'Folge $episode ist jetzt da';
  }

  @override
  String becauseYouWatched(String title, String genres) {
    return 'Weil du $title geschaut hast · $genres';
  }

  @override
  String becauseYouRead(String title, String genres) {
    return 'Weil du $title gelesen hast · $genres';
  }

  @override
  String get statsBusiestDay => 'Aktivster Tag';

  @override
  String get statsFavoriteWeekday => 'Lieblingswochentag';

  @override
  String get statsAveragePerActiveDay => 'Durchschnitt pro aktivem Tag';

  @override
  String statsActiveDays(int count) {
    return 'Aktive Tage: $count';
  }

  @override
  String get statsPrevPeriodTitle =>
      'Vergleich mit demselben Abschnitt des vorherigen Zeitraums';

  @override
  String statsPrevDeltaPercent(String percent) {
    return '$percent% gesamte gutgeschriebene Zeit (aufgezeichnet + geschätzt) bisher, gegenüber demselben Abschnitt des vorherigen Zeitraums';
  }

  @override
  String get statsPrevNoComparison =>
      'Noch keine gutgeschriebene Zeit im selben Abschnitt des vorherigen Zeitraums zum Vergleichen.';

  @override
  String statsPrevRecorded(String duration) {
    return 'Derselbe Abschnitt des vorherigen Zeitraums, aufgezeichnete Zeit: $duration';
  }

  @override
  String statsPrevEstimated(String duration) {
    return 'Derselbe Abschnitt des vorherigen Zeitraums, geschätzte Zeit: $duration';
  }

  @override
  String statsPrevEpisodes(int count) {
    return 'Derselbe Abschnitt des vorherigen Zeitraums, beendete Episoden: $count';
  }

  @override
  String statsPrevChapters(int count) {
    return 'Derselbe Abschnitt des vorherigen Zeitraums, beendete Kapitel: $count';
  }

  @override
  String get statsMonthlyTrend => 'Letzte 6 Monate (aktueller Monat bisher)';

  @override
  String statsTrendMonthLabel(String month, String recorded, String estimated) {
    return '$month: aufgezeichnet $recorded, geschätzt $estimated';
  }

  @override
  String get statsTopGenres => 'Top-Genres';

  @override
  String get statsTopTitles => 'Top-Titel';

  @override
  String get statsKidsGateNote =>
      'Kids-Profil: Nur als nicht für Erwachsene verifizierte Titel zählen. Titel für Erwachsene und unverifizierte Titel werden ausgeschlossen, der Geräteverlauf ist ausgeblendet und Teilen ist deaktiviert.';

  @override
  String statsKidsExcluded(int count) {
    return '$count Erwachsenen- oder unbestätigte Einträge in diesem Zeitraum wurden ausgeschlossen.';
  }

  @override
  String get statsIncognitoNote =>
      'Inkognito ist aktiv: Diese Zahlen stammen aus der Zeit vor dem Inkognito-Modus, es wird nichts Neues aufgezeichnet und Teilen ist deaktiviert.';

  @override
  String get echoSleepEndOfTrack => 'Ende des Titels';

  @override
  String get echoEq => 'Equalizer';

  @override
  String get echoEqFlat => 'Flach';

  @override
  String get echoEqBass => 'Bass';

  @override
  String get echoEqVocal => 'Gesang';

  @override
  String get echoEqBright => 'Hell';

  @override
  String get echoEqPodcast => 'Podcast';

  @override
  String get echoEqNight => 'Nacht';

  @override
  String get echoCrossfade => 'Überblendung';

  @override
  String echoCrossfadeSeconds(int count) {
    return '$count Sek.';
  }

  @override
  String get echoGapless => 'Lückenlos';

  @override
  String get echoReplayGain => 'Lautstärkeausgleich';

  @override
  String get echoLoudnessIntegrated => 'Integrierte Lautheit';

  @override
  String get echoLoudnessTruePeak => 'Wahrer Spitzenpegel';

  @override
  String get echoLoudnessRange => 'Lautheitsbereich';

  @override
  String echoSleepRemaining(String time) {
    return 'Schlaf in $time';
  }

  @override
  String get ratingUpper => 'BEWERTUNG';

  @override
  String get sortHighestRated => 'Am besten bewertet';

  @override
  String get searchRatingUnknownNote =>
      'einige Ergebnisse haben keine Bewertung';

  @override
  String get profileEditProfile => 'Profil bearbeiten';

  @override
  String get profileKidsProfile => 'Kinderprofil';

  @override
  String get profileAddBio => 'Bio hinzufügen';

  @override
  String get profileInProgress => 'In Bearbeitung';

  @override
  String get profileRemote => 'Fernbedienung';

  @override
  String get profileRemoteHint =>
      'Steuern Sie Ihren Fernseher mit diesem Telefon';

  @override
  String profileSwitchProfile(String name) {
    return 'Profil wechseln: $name';
  }

  @override
  String profileAvatarSemantics(String name) {
    return 'Avatar von $name';
  }

  @override
  String get profileMyListHint => 'Öffnen Sie Ihre gespeicherte Liste';

  @override
  String get profileHistoryHint =>
      'Öffnen Sie Ihren Wiedergabe- und Leseverlauf';

  @override
  String get profileChooseAvatar => 'Avatar auswählen';

  @override
  String get profileChangeAvatar => 'Avatar ändern';

  @override
  String get profileRemoveAvatar => 'Avatar entfernen';

  @override
  String get profileAvatarLabel => 'Profil-Avatar';

  @override
  String get profilePhotoFromGallery => 'Foto aus der Galerie';

  @override
  String get profilePhotoFromGallerySubtitle =>
      'Wählen Sie ein Bild auf diesem Gerät';

  @override
  String get profileAnimatedGifFile => 'Animierte GIF-Datei';

  @override
  String get profileAnimatedGifFileSubtitle =>
      'Wählen Sie ein GIF auf diesem Gerät';

  @override
  String get profileSearchGifs => 'GIFs suchen';

  @override
  String get profileSearchGifsSubtitle =>
      'Finden Sie online einen animierten Avatar';

  @override
  String get profileAddProfile => 'Profil hinzufügen';

  @override
  String get profileNewProfile => 'Neues Profil';

  @override
  String get profileUploading => 'Wird hochgeladen…';

  @override
  String get profileBio => 'Bio';

  @override
  String get profileBioHint => 'Fügen Sie eine kurze Bio hinzu';

  @override
  String get profileBioTooLong => 'Bio ist zu lang';

  @override
  String get profileCover => 'Profil-Cover';

  @override
  String get profileCoverSubtitle => 'Optionales Bild für Ihr Profil';

  @override
  String get profileAddCover => 'Cover hinzufügen';

  @override
  String get profileChangeCover => 'Cover ändern';

  @override
  String get profileRemoveCover => 'Cover entfernen';

  @override
  String get profileKidsSubtitle =>
      'Katalogtitel mit Altersfreigabe für Erwachsene ausblenden';

  @override
  String get profileUsePrimarySources => 'Primärquellen verwenden';

  @override
  String get profileUsePrimarySourcesOnSubtitle =>
      'Teilt die Quellen des Hauptprofils. Nur dieses kann sie hinzufügen oder entfernen.';

  @override
  String get profileUsePrimarySourcesOffSubtitle =>
      'Dieses Profil behält seine eigene Quellenliste, die leer beginnt.';

  @override
  String get profileKidsDisclaimer =>
      'Kinderprofile blenden Katalogtitel mit Altersfreigabe für Erwachsene nur aus, wenn Bewertungen verfügbar sind. Dies ist keine Kindersicherung.';

  @override
  String get profileDeleteProfile => 'Profil löschen';

  @override
  String get profileLockRequiredSubtitle =>
      'PIN zum Öffnen dieses Profils erforderlich';

  @override
  String get profileCouldNotUpdateAccountName =>
      'Kontoname konnte nicht aktualisiert werden';

  @override
  String get profileCouldNotUpdateProfileName =>
      'Profilname konnte nicht aktualisiert werden';

  @override
  String get profileCouldNotRestoreAccountName =>
      'Kontoname konnte nicht wiederhergestellt werden; prüfen Sie Ihre Verbindung';

  @override
  String get profileSavedOnDeviceSyncRetry =>
      'Auf diesem Gerät gespeichert; die Cloud-Synchronisierung wird es erneut versuchen.';

  @override
  String get profileGifTooLarge =>
      'Dieses GIF ist zu groß, um es sicher zu optimieren. Versuchen Sie eine kleinere Datei.';

  @override
  String get profileGifProcessFailed =>
      'Dieses GIF konnte nicht verarbeitet oder hochgeladen werden. Versuchen Sie eine kleinere Datei oder prüfen Sie Ihre Verbindung.';

  @override
  String get profileGifReadFailed =>
      'Diese GIF-Datei konnte nicht gelesen werden.';

  @override
  String get profilePhotoUploadFailed => 'Foto konnte nicht hochgeladen werden';

  @override
  String get profileCoverSignIn =>
      'Melden Sie sich an, um ein Cover hochzuladen';

  @override
  String get profileCoverUploadFailed =>
      'Cover konnte nicht hochgeladen werden. Versuchen Sie ein anderes Bild.';

  @override
  String get profileActionChangeAvatar => 'einen Profil-Avatar ändern';

  @override
  String get profileActionUploadAvatar => 'einen Profil-Avatar hochladen';

  @override
  String get profileActionUploadCover => 'ein Profil-Cover hochladen';

  @override
  String get downloadStorageBudget => 'Speicherbudget';

  @override
  String get downloadBudgetNoLimit => 'Kein Limit';

  @override
  String get downloadSkipsWatched =>
      'Gesehene und heruntergeladene Folgen werden übersprungen';

  @override
  String downloadBudgetTrimmed(int count) {
    return '$count durch Budget ausgelassen';
  }

  @override
  String get downloadBlockedKids =>
      'Batch-Downloads sind für Kinderprofile bei diesem Titel aus';

  @override
  String get downloadBlockedAdult =>
      'Aktiviere Erwachsenentitel in den Einstellungen, um diesen Titel im Batch herunterzuladen';

  @override
  String downloadNextVolume(int volume, int count) {
    return 'Band $volume · $count Kapitel';
  }

  @override
  String get pluginKindDownload => 'Download';

  @override
  String get pluginCapDownloadPolicyProvide =>
      'Download-Richtlinie bereitstellen';

  @override
  String get pluginExecutorTitle => 'Erweiterungs-Executor';

  @override
  String get pluginExecutorDeclarativeOnly =>
      'Nur deklarativ: Hutatsu interpretiert einen geprüften Plan; Code Dritter wird nie ausgeführt.';

  @override
  String get pluginExecutorStatusIdle => 'Bereit';

  @override
  String get pluginExecutorStatusRunning => 'Läuft';

  @override
  String get pluginExecutorStatusSucceeded => 'Erfolgreich';

  @override
  String get pluginExecutorStatusFailed => 'Fehlgeschlagen';

  @override
  String get pluginExecutorStatusBlocked => 'Blockiert';

  @override
  String get pluginExecutorLastOperation => 'Letzte Operation';

  @override
  String get pluginExecutorOperationSearch => 'Suche';

  @override
  String get pluginExecutorOperationDetail => 'Details';

  @override
  String get pluginExecutorOperationEpisodes => 'Episoden';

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
  String get pluginCapCastProvide => 'Cast bereitstellen';

  @override
  String get suggestedRepoRateLimited => 'Ratenbegrenzt (429)';

  @override
  String get suggestedRepoBlocked => 'Blockiert';

  @override
  String get fineSpeed => 'Feine Geschwindigkeit';

  @override
  String get audioEqualizer => 'Equalizer';

  @override
  String get eqPresetFlat => 'Flach';

  @override
  String get eqPresetBass => 'Bass';

  @override
  String get eqPresetVoice => 'Stimme';

  @override
  String get eqPresetTreble => 'Höhen';

  @override
  String get eqPresetNight => 'Nacht';

  @override
  String get eqPresetAnime => 'Anime';

  @override
  String get eqPresetCustom => 'Benutzerdefiniert';

  @override
  String get abRepeat => 'A–B-Wiederholung';

  @override
  String get abRepeatOff =>
      'Einen gewählten Abschnitt dieser Episode wiederholen.';

  @override
  String get abRepeatStartSet => 'Start gesetzt';

  @override
  String get abRepeatSetStart => 'Start setzen (A)';

  @override
  String get abRepeatSetEnd => 'Ende setzen (B)';

  @override
  String get abRepeatClear => 'Wiederholung löschen';

  @override
  String abRepeatLoops(int count) {
    return '$count Wiederholungen';
  }

  @override
  String get managedExtensions => 'Verwaltete Erweiterungen';

  @override
  String get managedExtensionsDesc =>
      'Offizielle Hutatsu-Erweiterungen und Community-Erweiterungen in einem Katalog.';

  @override
  String get managedExtensionsOfficial => 'Offiziell';

  @override
  String get managedExtensionsCommunity => 'Community';

  @override
  String get managedExtensionsSearch => 'Erweiterungen suchen';

  @override
  String get managedExtensionsOfficialNote =>
      'Offizielle Erweiterungen pro Website werden automatisch verwaltet. Sie müssen nichts eingeben.';

  @override
  String get managedExtensionsCommunityNote =>
      'Community-Erweiterungen werden nicht automatisch installiert. Wählen Sie selbst, was Sie in dieser App herunterladen und installieren.';

  @override
  String get managedExtensionsUnavailable =>
      'Erweiterungen sind für dieses Profil oder diesen Modus nicht verfügbar.';

  @override
  String get managedExtensionsIndexUnavailable =>
      'Der Index verwalteter Erweiterungen ist noch nicht verfügbar. Es wurde nichts automatisch installiert.';

  @override
  String get managedExtensionsNoMatches =>
      'Keine Erweiterungen entsprechen Ihrer Suche oder Ihrem Filter.';

  @override
  String get managedExtensionsManagedAutomatically => 'Automatisch verwaltet';

  @override
  String get managedExtensionsUnverified => 'Nicht verifiziert';

  @override
  String get managedExtensionsAdult => '18+';

  @override
  String get managedExtTitle => 'Verwaltete Erweiterungen';

  @override
  String managedExtHubCount(int count) {
    return '$count Erweiterungsquellen';
  }

  @override
  String get managedExtBlocked =>
      'Erweiterungen sind für dieses Profil nicht verfügbar.';

  @override
  String get managedExtOffline =>
      'Offline: letzter bekannter Katalog. Neue Installationen pausieren.';

  @override
  String get managedExtNotPublished =>
      'Der verwaltete Erweiterungsindex ist noch nicht veröffentlicht.';

  @override
  String get managedExtEmpty => 'Hier gibt es noch keine Erweiterungsquellen.';

  @override
  String get managedExtOfficial => 'Offiziell · automatisch verwaltet';

  @override
  String get managedExtUnverified => 'Community · nicht verifiziert';

  @override
  String get managedExtOfficialFilter => 'Offiziell';

  @override
  String get managedExtCommunityFilter => 'Community';

  @override
  String get managedExtOfficialSection =>
      'Offiziell pro Website — automatisch verwaltet, keine Eingabe nötig';

  @override
  String get managedExtCommunitySection =>
      'Community — nicht verifiziert, nur selbst installieren';

  @override
  String get managedExtAutoManaged => 'Wird automatisch verwaltet';

  @override
  String get managedExtNotInstalled => 'Nicht installiert';

  @override
  String get managedExtEnabled => 'Aktiviert';

  @override
  String get managedExtDisabled => 'Deaktiviert';

  @override
  String get managedExtInstalling => 'Wird installiert…';

  @override
  String get managedExtFailed => 'Installation fehlgeschlagen';

  @override
  String get managedExtHealthUnknown => 'Zustand unbekannt';

  @override
  String get managedExtHealthHealthy => 'In Ordnung';

  @override
  String get managedExtHealthDegraded => 'Eingeschränkt';

  @override
  String get managedExtHealthDown => 'Ausgefallen';

  @override
  String get managedExtHealthBlocked => 'Blockiert';

  @override
  String get managedExtSelectInstall =>
      'OK drücken, um selbst zu installieren (nicht verifiziert)';

  @override
  String get managedExtSelectUpdate => 'OK drücken, um selbst zu aktualisieren';

  @override
  String get managedExtSelectRetry => 'OK drücken, um es erneut zu versuchen';

  @override
  String get managedExtSelectEnable => 'OK drücken, um zu aktivieren';

  @override
  String get managedExtSelectDisable => 'OK drücken, um zu deaktivieren';

  @override
  String get managedExtInconsistent =>
      'Inkonsistente Quelle — Aktionen deaktiviert';

  @override
  String get managedExtDetailTitle => 'Erweiterungsdetails';

  @override
  String get managedExtDetailSelect => 'OK für Details und Berechtigungen';

  @override
  String get managedExtTrust => 'Vertrauen';

  @override
  String get managedExtSourceId => 'Quellen-ID';

  @override
  String get managedExtSiteId => 'Website-ID';

  @override
  String get managedExtIndexHost => 'Index-Host';

  @override
  String get managedExtIndexUrl => 'Index-URL';

  @override
  String get managedExtAdultContent => 'Inhalte für Erwachsene (18+)';

  @override
  String get managedExtAutoUpdate => 'Automatische Updates';

  @override
  String get managedExtManualOnly => 'Nur manuelle Installation';

  @override
  String get managedExtRefreshHours => 'Aktualisierungsintervall (Stunden)';

  @override
  String get managedExtPermissions => 'Berechtigungen';

  @override
  String get managedExtPermissionsUnknown =>
      'Berechtigungen unbekannt — der Zugriff dieser Erweiterung wurde nicht deklariert. Die Installation ist blockiert, bis sie bekannt sind.';

  @override
  String get managedExtPermissionsNone => 'Keine Berechtigungen deklariert.';

  @override
  String get managedExtPermissionSensitive => 'Sensibel';

  @override
  String get managedExtSensitiveWarning =>
      'Warnung: Diese Erweiterung fordert sensible Berechtigungen an, unten markiert. Sie brauchen Ihre ausdrückliche Zustimmung.';

  @override
  String get managedExtCommunityWarning =>
      'Community-Erweiterung — nicht verifiziert. Hutatsu hat sie nicht geprüft. Nur installieren, wenn Sie der Quelle vertrauen.';

  @override
  String get managedExtOfficialNote =>
      'Offizielle Erweiterung pro Website — von Hutatsu verifiziert und automatisch verwaltet. Nichts einzugeben.';

  @override
  String get managedExtActionInstall =>
      'Selbst installieren (nicht verifiziert)';

  @override
  String get managedExtActionUpdate => 'Selbst aktualisieren';

  @override
  String get managedExtActionRetry => 'Installation erneut versuchen';

  @override
  String get managedExtActionEnable => 'Aktivieren';

  @override
  String get managedExtActionDisable => 'Deaktivieren';

  @override
  String get managedExtPermCatalogProvide => 'Katalog bereitstellen';

  @override
  String get managedExtPermSearchProvide => 'Suche bereitstellen';

  @override
  String get managedExtPermMediaResolve => 'Medienlinks auflösen';

  @override
  String get managedExtPermPlaybackProvide => 'Wiedergabe bereitstellen';

  @override
  String get managedExtPermSubtitleProvide => 'Untertitel bereitstellen';

  @override
  String get managedExtPermChapterProvide => 'Kapitel bereitstellen';

  @override
  String get managedExtPermPageProvide => 'Seiten bereitstellen';

  @override
  String get managedExtPermTtsProvide =>
      'Text-to-Speech (liest Ihren aktuellen Text)';

  @override
  String get managedExtPermDictionaryProvide =>
      'Wörterbuch (sieht nachgeschlagene Wörter)';

  @override
  String get managedExtPermReadingModeProvide =>
      'Lesemodi (sieht, was Sie lesen)';

  @override
  String get managedExtPermMetadataProvide => 'Metadaten bereitstellen';

  @override
  String get managedExtPermSyncRead => 'Ihre Sync-Daten lesen';

  @override
  String get managedExtPermSyncWrite => 'Ihre Sync-Daten schreiben';

  @override
  String get managedExtPermTrackerSyncProvide =>
      'Tracker-Sync (Seh-/Lesestatus)';

  @override
  String get managedExtPermBackupProvide =>
      'Backup-Zugriff (verschlüsselte Daten)';

  @override
  String get managedExtPermNetworkFetch => 'Netzwerkzugriff';

  @override
  String get managedExtPermOwnStorage => 'Eigener Speicher';

  @override
  String get managedExtPermDownloadWrite => 'Downloads schreiben';

  @override
  String get managedExtPermDownloadPolicyProvide =>
      'Download policy (queue and budget, can only tighten)';

  @override
  String get managedExtPermNotificationPolicyProvide =>
      'Notification policy (triggers and quiet hours)';

  @override
  String get managedExtPermNotificationShow => 'Benachrichtigungen anzeigen';

  @override
  String get managedExtPermCastProvide => 'An Geräte senden (Medien und Titel)';

  @override
  String get managedExtPermLockPolicyProvide =>
      'Profil-Sperrrichtlinie (nur verschärfen)';

  @override
  String get pluginInstallBannerTitle => 'Verwaltete Erweiterungen';

  @override
  String get pluginInstallBannerBody =>
      'Hutatsu interpretiert nur hash-verifizierte deklarative Einträge. Code von Drittanbietern wird nie ausgeführt. Erweiterungen bleiben aus, bis sie pro Profil aktiviert werden, und die Installation ist für Kinder- und Inkognito-Profile geschlossen.';

  @override
  String get detailSubtitleMatrixTitle => 'Untertitelsprachen';

  @override
  String detailSubtitleMatrixKnown(int known, int total) {
    return '$known von $total Episoden geprüft';
  }

  @override
  String get detailSubtitleMatrixNote =>
      'Sprachen erscheinen, sobald die Quelle einer Episode aufgelöst oder die Episode heruntergeladen wurde. Ungeprüfte Episoden sind unbekannt, nicht ohne Untertitel.';

  @override
  String get detailSubtitleFavourite => 'Bevorzugte Untertitelsprache';

  @override
  String get detailSubtitleNoFavourite => 'Kein Favorit';

  @override
  String detailSubtitleOnlyFavourite(String language) {
    return 'Nur Episoden, die nachweislich $language haben';
  }

  @override
  String get detailSubtitleOnlyFavouriteGeneric =>
      'Nur Episoden mit meiner Lieblingssprache';

  @override
  String get detailSubtitleLanguageUnknown => 'Unbekannte Sprache';

  @override
  String get detailSubtitleNoneKnown =>
      'Keine Untertitelspur in der geprüften Quelle';

  @override
  String detailSubtitleNoFavouriteEpisodes(String language) {
    return 'Noch keine geprüfte Episode mit $language-Untertiteln bekannt';
  }

  @override
  String get managedExtIndexLive => 'Katalog ist vom Hauptindex aktuell.';

  @override
  String get managedExtIndexMirror =>
      'Hauptindex nicht erreichbar — Katalog vom Ersatz-Spiegel.';

  @override
  String get managedExtIndexCache =>
      'Offline — letzter geprüfter Katalog auf diesem Gerät.';

  @override
  String get managedExtIndexBundled =>
      'Offline — mit der App gebündelter Katalog.';

  @override
  String get managedExtIndexAllFailed =>
      'Der Erweiterungskatalog konnte aus keiner Quelle geladen werden.';

  @override
  String get managedExtIndexLoading => 'Erweiterungskatalog wird geladen…';

  @override
  String managedExtIndexAgeHours(int hours) {
    return 'Katalogdaten sind $hours Stunden alt.';
  }

  @override
  String managedExtIndexAgeDays(int days) {
    return 'Katalogdaten sind $days Tage alt.';
  }

  @override
  String get managedExtIndexStale =>
      'Dieser Katalog ist möglicherweise veraltet.';

  @override
  String get managedExtRetryIndex => 'Katalog erneut laden';

  @override
  String managedExtRetryInMinutes(int minutes) {
    return 'Nächster Versuch in etwa $minutes Minuten.';
  }

  @override
  String managedExtRetryInHours(int hours) {
    return 'Nächster Versuch in etwa $hours Stunden.';
  }

  @override
  String get managedExtRetryAutomatic =>
      'Hutatsu versucht es automatisch erneut.';

  @override
  String managedExtQuarantinedCount(int count) {
    return '$count Einträge sind quarantäniert und bis zur Prüfung verborgen.';
  }

  @override
  String get managedExtFailureNetwork => 'Der Index war nicht erreichbar.';

  @override
  String get managedExtFailureInvalid =>
      'Der Index hat die Prüfung nicht bestanden und wurde abgelehnt.';

  @override
  String get managedExtFailureRollback =>
      'Ein älterer Index wurde angeboten und abgelehnt.';

  @override
  String get managedExtFailureStaleCache =>
      'Der gespeicherte Katalog war zu alt oder beschädigt.';

  @override
  String get managedExtFailureNoSource => 'Keine Katalogquelle verfügbar.';

  @override
  String get managedExtPhoneSearchHint => 'Erweiterungsquellen suchen';

  @override
  String get managedExtConfirmInstallTitle =>
      'Nicht verifizierte Erweiterung installieren?';

  @override
  String get backupIncognitoClosed =>
      'Schalte den Inkognito-Modus aus, um ein Backup zu exportieren oder wiederherzustellen.';

  @override
  String get backupProfileStillLoading =>
      'Dein Profil wird noch geladen. Versuche es gleich noch einmal.';

  @override
  String get backupWrongPasswordOrChanged =>
      'Falsches Passwort, oder die Backup-Datei wurde verändert. Es wurde nichts wiederhergestellt.';

  @override
  String get backupFingerprintMismatchNothingRestored =>
      'Der Fingerabdruck stimmte nicht überein. Es wurde nichts wiederhergestellt.';

  @override
  String get backupContainsCredentialFieldsRefused =>
      'Das Backup enthält Anmeldeinformationsfelder und wurde abgelehnt.';

  @override
  String get backupEncryptedCouldNotBeUsed =>
      'Dieses verschlüsselte Backup konnte nicht verwendet werden. Es wurde nichts verändert.';

  @override
  String get encryptedBackupSavedTitle => 'Verschlüsseltes Backup gespeichert';

  @override
  String get encryptedBackupKeepFingerprint =>
      'Bewahre diesen SHA-256-Fingerabdruck mit der Datei auf. Beim Wiederherstellen musst du ihn exakt eingeben.';

  @override
  String backupCredentialFieldsExcluded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count Anmeldeinformationsfelder wurden aus dem Backup ausgeschlossen.',
      one:
          '$count Anmeldeinformationsfeld wurde aus dem Backup ausgeschlossen.',
    );
    return '$_temp0';
  }

  @override
  String get backupCouldNotSaveUnchanged =>
      'Das Backup konnte nicht gespeichert werden. Deine aktuellen Daten sind unverändert.';

  @override
  String get saveLegacyPlaintextTitle => 'Altes Klartext-Backup speichern?';

  @override
  String get saveLegacyPlaintextWarning =>
      'Diese Datei ist NICHT verschlüsselt: Jeder, der sie bekommt, kann deine Quellen, Liste und Einstellungen lesen. Verwende das verschlüsselte Backup, außer du brauchst das alte Format.';

  @override
  String get savePlaintextLabel => 'Klartext speichern';

  @override
  String get restoreLegacyPlaintextTitle =>
      'Altes Klartext-Backup wiederherstellen?';

  @override
  String get restoreLegacyPlaintextWarning =>
      'Dies ist eine alte unverschlüsselte Backup-Datei. Stelle sie nur wieder her, wenn du sie selbst erstellt hast und ihrer Herkunft vertraust.';

  @override
  String get restoreLabel => 'Wiederherstellen';

  @override
  String get createBackupSection => 'Backup erstellen';

  @override
  String get saveEncryptedBackupFile => 'Verschlüsselte Backup-Datei speichern';

  @override
  String get saveEncryptedBackupSubtitle =>
      'Passwortgeschützte Datei mit SHA-256-Fingerabdruck zur Prüfung beim Wiederherstellen';

  @override
  String get saveLegacyPlaintextFile => 'Alte Klartext-Datei speichern';

  @override
  String get saveLegacyPlaintextSubtitle =>
      'Altes unverschlüsseltes Format — jeder mit der Datei kann sie lesen';

  @override
  String get restoreBackupSection => 'Backup wiederherstellen';

  @override
  String get passwordsDoNotMatch => 'Die Passwörter stimmen nicht überein.';

  @override
  String get encryptedBackupPasswordTitle =>
      'Passwort für verschlüsseltes Backup';

  @override
  String get unlockEncryptedBackupTitle => 'Verschlüsseltes Backup entsperren';

  @override
  String get encryptedBackupPasswordBody =>
      'Dieses Passwort verschlüsselt die gesamte Backup-Datei. Hutatsu speichert es nicht und kann es nicht wiederherstellen — ohne es kann das Backup nicht wiederhergestellt werden.';

  @override
  String get unlockEncryptedBackupBody =>
      'Gib das Passwort ein, das beim Speichern dieses verschlüsselten Backups verwendet wurde. Es wird noch nichts wiederhergestellt.';

  @override
  String get confirmPasswordLabel => 'Passwort bestätigen';

  @override
  String get backupPinMismatchError =>
      'Das stimmt nicht mit dem Backup-Fingerabdruck überein. Es wurde nichts wiederhergestellt.';

  @override
  String get backupPinFieldLabel =>
      'SHA-256-Fingerabdruck zum Anwenden eingeben';

  @override
  String get confirmEncryptedBackupTitle => 'Verschlüsseltes Backup bestätigen';

  @override
  String get confirmEncryptedBackupBody =>
      'Das Backup wurde entschlüsselt, aber NICHT angewendet. Vergleiche diesen SHA-256-Fingerabdruck mit dem, der beim Erstellen des Backups angezeigt wurde, und gib ihn dann exakt ein, um wiederherzustellen.';

  @override
  String get protectAddonBackupTitle => 'Addon-Backup schützen';

  @override
  String get unlockAddonBackupTitle => 'Addon-Backup entsperren';

  @override
  String get protectAddonBackupBody =>
      'Addon-URLs können private Konto-Token enthalten. Bewahre dieses Passwort auf, um sie auf einem anderen Gerät wiederherzustellen.';

  @override
  String get unlockAddonBackupBody =>
      'Gib das Passwort ein, das beim Speichern dieses Backups verwendet wurde.';

  @override
  String get backupFormatNotHutatsu => 'Dies ist kein Hutatsu-Backup.';

  @override
  String get backupFormatNewerVersion =>
      'Erstellt mit einer neueren Version von Hutatsu.';

  @override
  String get backupFormatAddonUnsupported =>
      'Diese Version kann das Addon-Backup nicht wiederherstellen.';

  @override
  String continueWithProvider(String provider) {
    return 'Weiter mit $provider';
  }

  @override
  String get orDivider => 'oder';

  @override
  String get providerSignInUnavailable =>
      'Diese Anmeldeoption ist nicht verfügbar. Verwende stattdessen E-Mail.';

  @override
  String get providerSignInFailed =>
      'Diese Anmeldung konnte nicht gestartet werden. Versuche es erneut oder verwende E-Mail.';

  @override
  String get completeVerification =>
      'Bitte schließe die Verifizierung unten ab';

  @override
  String get tooManyAuthAttempts =>
      'Zu viele Versuche. Bitte versuche es später erneut.';

  @override
  String get signOutOtherDevices => 'Andere Geräte abmelden';

  @override
  String get signOutOtherDevicesConfirm =>
      'Dies meldet dein Konto auf allen anderen Geräten ab, einschließlich TVs. Dieses Gerät bleibt angemeldet. Andere Geräte können bis zum Ablauf ihres Sitzungstokens Zugriff behalten.';

  @override
  String get signOutEverywhere => 'Überall abmelden';

  @override
  String get signOutEverywhereConfirm =>
      'Dies meldet dein Konto auf allen Geräten ab, auch auf diesem. Andere Geräte können bis zum Ablauf ihres Sitzungstokens Zugriff behalten.';

  @override
  String get otherDevicesSignedOut => 'Andere Geräte wurden abgemeldet';

  @override
  String get sessionRevokeFailed =>
      'Andere Geräte konnten nicht abgemeldet werden. Prüfe deine Verbindung und versuche es erneut.';

  @override
  String get downloadsHutatsu => 'Downloads › Hutatsu';

  @override
  String get openHutatsuOnYourNphoneAndScan =>
      'Öffne Hutatsu auf deinem\\nHandy und scanne';

  @override
  String
  get onTheHutatsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR =>
      'In der Hutatsu-App auf dem Handy öffne\\n„TV koppeln“ und gib diesen Code ein — oder scanne den QR.';

  @override
  String get openHutatsuOnYourTVAndSignInWithYourPhoneToSeeIt =>
      'Öffne Hutatsu auf der TV und melde dich mit dem Handy an, um es zu sehen.';

  @override
  String get reopenHutatsuToSeeRestoredLibrarySources =>
      'Hutatsu erneut öffnen, um Bibliothek & Quellen zu sehen.';

  @override
  String get hutatsuProviders => 'Hutatsu-Anbieter';

  @override
  String get addHutatsuRepo => 'Hutatsu-Repo hinzufügen';

  @override
  String get savedToDownloadsHutatsu => 'Unter Downloads gespeichert › Hutatsu';

  @override
  String get hutatsu => 'Hutatsu';

  @override
  String get danmakuShortLabel => 'Danmaku';

  @override
  String get mfaTitle => 'Zwei-Faktor-Authentifizierung';

  @override
  String get mfaSubtitle =>
      'Schütze die Anmeldung mit einem Authenticator-Code';

  @override
  String get mfaStatusOn => 'Aktiviert — Code bei Anmeldung erforderlich';

  @override
  String get mfaStatusOff => 'Aus';

  @override
  String get mfaStatusUnknown => 'Status nicht verfügbar';

  @override
  String get mfaEnable => 'Einschalten';

  @override
  String get mfaDisable => 'Ausschalten';

  @override
  String get mfaEnabledMessage =>
      'Die Zwei-Faktor-Authentifizierung ist aktiviert. Andere Geräte wurden abgemeldet.';

  @override
  String get mfaDisabledMessage => 'Die Zwei-Faktor-Authentifizierung ist aus.';

  @override
  String get mfaScanQr =>
      'Scanne diesen QR-Code mit deiner Authenticator-App und gib dann den angezeigten 6-stelligen Code ein. Das Geheimnis wird nur einmal gezeigt.';

  @override
  String get mfaManualSecret => 'Oder gib dieses Geheimnis manuell ein:';

  @override
  String get mfaCodeHint => '6-stelliger Code';

  @override
  String get mfaVerify => 'Bestätigen';

  @override
  String get mfaChallengeTitle => 'Gib deinen Code ein';

  @override
  String get mfaChallengeBody =>
      'Gib den 6-stelligen Code aus deiner Authenticator-App ein, um die Anmeldung abzuschließen.';

  @override
  String get mfaChallengeUnsupported =>
      'Dieses Konto nutzt eine Anmeldebestätigung, die Hutatsu hier nicht abschließen kann. Brich ab, um dich auf diesem Gerät abzumelden.';

  @override
  String get mfaInvalidCode =>
      'Dieser Code wurde nicht akzeptiert. Prüfe deine Authenticator-App und versuche es erneut.';

  @override
  String get mfaMalformedCode => 'Gib den 6-stelligen Code ein.';

  @override
  String get mfaCooldown => 'Zu viele Codeversuche. Versuche es später erneut.';

  @override
  String get mfaNotEnabledOnServer =>
      'Die Zwei-Faktor-Authentifizierung ist für Hutatsu noch nicht aktiviert. Sie muss zuerst im Supabase-Dashboard eingeschaltet werden.';

  @override
  String get mfaGateBlocked =>
      'Die Zwei-Faktor-Einstellungen sind für dieses Profil nicht verfügbar.';

  @override
  String get mfaUnavailable =>
      'Das konnte nicht abgeschlossen werden. Prüfe deine Verbindung und versuche es erneut.';

  @override
  String get mfaAlreadyEnabled =>
      'Die Zwei-Faktor-Authentifizierung ist bereits aktiviert.';

  @override
  String get mfaNotEnabledOnAccount =>
      'Die Zwei-Faktor-Authentifizierung ist für dieses Konto nicht aktiviert.';

  @override
  String get mfaDisableBody =>
      'Gib dein Passwort und einen aktuellen Authenticator-Code ein. Konten, die sich nur über einen Anbieter anmelden, haben kein Passwort und können dies hier nicht ausschalten.';

  @override
  String get mfaWrongPassword => 'Dieses Passwort wurde nicht akzeptiert.';

  @override
  String get mfaEnableWarning =>
      'Nach der Bestätigung werden andere Geräte abgemeldet und bei jeder Anmeldung wird ein Code verlangt.';

  @override
  String get mfaCancelEnrollment => 'Einrichtung abbrechen';

  @override
  String get statsShareBlocked =>
      'Teilen ist derzeit nicht verfügbar, um die Privatsphäre dieses Profils zu schützen.';

  @override
  String get aspectRatio => 'Seitenverhältnis';

  @override
  String get portrait => 'Hochformat';

  @override
  String get controlSlotTop => 'Obere Leiste';

  @override
  String get controlSlotLeft => 'Linke Seite';

  @override
  String get controlSlotRight => 'Rechte Seite';

  @override
  String get controlSlotHidden => 'Ausgeblendet';

  @override
  String get settingsProfiles => 'Profile';

  @override
  String settingsWatchingAs(String name) {
    return 'Ansehen als $name';
  }

  @override
  String get settingsSignInToSync => 'Anmelden zum Synchronisieren';

  @override
  String get settingsTvRemoteControlSubtitle =>
      'Diesen TV mit deinem Handy steuern';

  @override
  String get settingsTvRemoteConnectSubtitle => 'Mit deinem TV verbinden';

  @override
  String get settingsLinkService => 'Dienst verknüpfen';

  @override
  String settingsTrackersConnected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Tracker verbunden',
      one: '1 Tracker verbunden',
    );
    return '$_temp0';
  }

  @override
  String get settingsSourcePriority => 'Quellenpriorität';

  @override
  String get settingsSourcePrioritySubtitle =>
      'Reihenfolge, in der Auto Resolve Quellen versucht';

  @override
  String get settingsThemeColour => 'Design & Farbe';

  @override
  String get settingsThemeColourSubtitle =>
      'Akzentfarbe, Dunkelmodus und Schrift';

  @override
  String get settingsAppFace => 'Symbol, Splash & Banner';

  @override
  String get settingsAppFaceSubtitle =>
      'Wie die App aussieht, bevor du sie öffnest';

  @override
  String get settingsPosterCards => 'Posterkarten';

  @override
  String get settingsPosterCardsSubtitle =>
      'Form und Beschriftungen der Titelkarten';

  @override
  String get settingsHomeRowsSubtitle =>
      'Welche Zeilen auf Home erscheinen und ihre Reihenfolge';

  @override
  String get settingsSearchStyle => 'Suchstil';

  @override
  String get settingsSearchStyleSubtitle =>
      'Klassisch oder Neu für die Suche wählen';

  @override
  String get settingsSearchStyleNew => 'Neu';

  @override
  String get settingsSearchLayoutSubtitle =>
      'Wie Ergebnisse verschiedener Quellen sich einreihen';

  @override
  String get settingsBatchDownloadStyleSubtitle =>
      'Wie das Blatt aussieht, wenn du mehrere Folgen auf einmal nimmst';

  @override
  String get settingsHomeBanner => 'Home-Banner';

  @override
  String get settingsHomeBannerBlurb =>
      'Wie der hervorgehobene Titel auf Home erscheint.';

  @override
  String get settingsHutatsuLogs => 'Hutatsu-Protokolle';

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
      'Noch kein Songtext. Importiere eine .lrc-Datei für diesen Titel.';

  @override
  String get echoLyricsImport => '.lrc importieren';

  @override
  String get echoLyricsInvalid =>
      'Diese Datei konnte nicht als Songtext gelesen werden.';

  @override
  String get echoLyricsPlain => 'Songtext ohne Timing';

  @override
  String get echoLyricsBlocked =>
      'Für diesen Titel ist kein Songtext verfügbar.';

  @override
  String get echoLyricsNotSaved =>
      'In diesem Modus nicht gespeichert: importierter Songtext bleibt nur im Speicher.';

  @override
  String get betaSeriesNotConfigured =>
      'BetaSeries is not configured in this build yet';

  @override
  String get spoilerShield => 'Spoiler-Schutz';

  @override
  String get spoilerShieldSubtitle =>
      'Inhaltsangaben und Episodenbilder, die du noch nicht gesehen hast, verwischen; zum Aufdecken tippen';

  @override
  String get spoilerHiddenTapToReveal =>
      'Spoiler verborgen — zum Aufdecken tippen';

  @override
  String get echoPersonalRadio => 'Persönliches Radio';

  @override
  String get portableExportFile => 'Offenes Format exportieren (JSON + CSV)';

  @override
  String get portableExportSubtitle =>
      'Deine Daten als einfache Tabellen, die jede App lesen kann';

  @override
  String get portableExportTitle => 'Offenes Format exportieren?';

  @override
  String get portableExportWarning =>
      'Diese Dateien sind NICHT verschlüsselt: Wer sie bekommt, kann deine Liste, deinen Verlauf und deine Einstellungen lesen. Passwörter und Token bleiben außen vor.';

  @override
  String portableExportSaved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Exportdateien in Downloads/Hutatsu gespeichert.',
      one: '$count Exportdatei in Downloads/Hutatsu gespeichert.',
    );
    return '$_temp0';
  }

  @override
  String get humanErrorOffline =>
      'Keine Verbindung. Prüfe dein Internet und versuche es erneut.';

  @override
  String get humanErrorTimeout =>
      'Das hat zu lange gedauert. Prüfe deine Verbindung und versuche es erneut.';

  @override
  String get humanErrorRateLimited =>
      'Gerade zu viele Anfragen. Warte einen Moment und versuche es erneut.';

  @override
  String get humanErrorBlocked =>
      'Diese Quelle blockiert die Anfrage. Öffne sie im Browser oder versuche eine andere Quelle.';

  @override
  String get humanErrorNotFound =>
      'Nicht gefunden. Prüfe den Link oder versuche eine andere Quelle.';

  @override
  String get humanErrorServer =>
      'Der Server der Quelle hatte ein Problem. Warte einen Moment und versuche es erneut.';

  @override
  String get humanErrorInvalid =>
      'Diese Daten konnten nicht gelesen werden. Prüfe den Link oder versuche eine andere Quelle.';

  @override
  String get humanErrorStorage =>
      'Hutatsu konnte nicht auf diesem Gerät speichern. Schaffe Platz und versuche es erneut.';

  @override
  String get humanErrorUnknown =>
      'Etwas ist schiefgelaufen. Versuche es erneut oder eine andere Quelle.';

  @override
  String get brightnessSwipe => 'Helligkeit wischen';

  @override
  String get volumeSwipe => 'Lautstärke wischen';

  @override
  String get swapBrightnessVolumeSides =>
      'Helligkeits- und Lautstärkeseite tauschen';

  @override
  String get gestureSensitivity => 'Gestenempfindlichkeit';

  @override
  String get gestureSensitivityLow => 'Niedrig';

  @override
  String get gestureSensitivityNormal => 'Normal';

  @override
  String get gestureSensitivityHigh => 'Hoch';

  @override
  String get modePresetTitle => 'Mode preset';

  @override
  String get detailOfflineTitle => 'Offline — gespeicherte Details';

  @override
  String detailOfflineBody(String saved) {
    return 'Gespeichert $saved. Episoden, Kapitel und Fortschritt können veraltet sein, bis du wieder online bist.';
  }

  @override
  String get detailOfflineJustNow => 'gerade eben';

  @override
  String detailOfflineMinutesAgo(int minutes) {
    return 'vor $minutes Min.';
  }

  @override
  String detailOfflineHoursAgo(int hours) {
    return 'vor $hours Std.';
  }

  @override
  String detailOfflineDaysAgo(int days) {
    return 'vor $days Tg.';
  }

  @override
  String get bulkSelect => 'Mehrfachauswahl';

  @override
  String get newSmartList => 'Neue intelligente Liste';

  @override
  String get smartListName => 'Name der intelligenten Liste';

  @override
  String get addToCategory => 'Zu Kategorie hinzufügen';

  @override
  String bulkRemoveConfirm(int count) {
    return '$count Titel aus deiner Liste entfernen?';
  }

  @override
  String get deleteSmartListConfirm =>
      'Diese intelligente Liste löschen? Deine Titel bleiben in deiner Liste.';

  @override
  String get music => 'Musik';

  @override
  String get musicContinueListening => 'Weiterhören';

  @override
  String get musicFavorites => 'Favoriten';

  @override
  String get musicPlaylists => 'Deine Playlists';

  @override
  String get musicCreatePlaylist => 'Playlist erstellen';

  @override
  String get musicPlaylistName => 'Playlist-Name';

  @override
  String get musicAddToPlaylist => 'Zu Playlist hinzufügen';

  @override
  String get musicNoSource =>
      'Noch keine Musikquelle aktiv. Füge einen Echo-Index hinzu und schalte eine Musik-Erweiterung ein, um dieses Dashboard zu füllen.';

  @override
  String get musicManageSources => 'Quellen verwalten';

  @override
  String get musicSearchHint => 'Song, Album, Künstler oder Playlist';

  @override
  String get musicAll => 'Alle';

  @override
  String get musicSongs => 'Songs';

  @override
  String get musicEmptyFavorites =>
      'Noch keine Favoriten. Tippe auf das Herz bei einem Song, um ihn hier zu behalten.';

  @override
  String get musicEmptyHistory =>
      'Noch nichts gespielt. Gespielte Songs erscheinen hier.';

  @override
  String get musicEmptyPlaylists =>
      'Noch keine Playlists. Erstelle eine und füge Songs aus der Suche hinzu.';

  @override
  String get musicDownloadsNote =>
      'Noch keine Downloads. Lade ein LibriVox-Hörbuch über sein Menü herunter, seine Kapitel leben dann hier zum Offline-Hören.';

  @override
  String get musicDownloadUnavailable => 'Herunterladen (noch nicht aktiv)';

  @override
  String get musicClearHistory => 'Leeren';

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
    return 'Benachrichtigungen, $count ungelesen';
  }

  @override
  String get markRead => 'Als gelesen markieren';

  @override
  String get inboxDownloadDone => 'Download abgeschlossen';

  @override
  String get inboxDownloadFailed => 'Download fehlgeschlagen';

  @override
  String inboxExtensionsUpdatedBody(int updated, int deferred) {
    return '$updated aktualisiert · $deferred brauchen Bestätigung in Quellen';
  }

  @override
  String get inboxPrivateHidden =>
      'Benachrichtigungen sind in diesem Modus ausgeblendet.';

  @override
  String get syncCenterTitle => 'Synchronisierung';

  @override
  String get syncCenterTileHint => 'Sync-Status und Konflikte';

  @override
  String get syncCenterThisDevice => 'Dieses Gerät';

  @override
  String get syncCenterOtherDevices => 'Andere Geräte';

  @override
  String get syncCenterOtherDevicesBody =>
      'Andere Geräte sind in dieser App nicht registriert und können hier nicht aufgelistet werden. Änderungen eines anderen Geräts erscheinen unten als Konflikte oder halten eine Profil-Sperre, während es synchronisiert.';

  @override
  String get syncCenterLastSyncNever =>
      'Auf diesem Gerät noch nicht synchronisiert';

  @override
  String syncCenterLastSync(String time) {
    return 'Zuletzt synchronisiert $time';
  }

  @override
  String syncCenterPending(int count) {
    return '$count warten auf Synchronisierung';
  }

  @override
  String syncCenterConflicts(int count) {
    return 'Konflikte ($count)';
  }

  @override
  String get syncCenterUpToDate => 'Alles ist synchronisiert';

  @override
  String get syncCenterSyncNow => 'Jetzt synchronisieren';

  @override
  String get syncCenterSyncing => 'Synchronisierung…';

  @override
  String get syncCenterPausedKids =>
      'Die Synchronisierung ist für Kinderprofile pausiert.';

  @override
  String get syncCenterPausedIncognito =>
      'Die Synchronisierung ist im Inkognito-Modus aus. Im Inkognito-Modus wird nichts synchronisiert.';

  @override
  String get syncCenterPausedGuest =>
      'Die Synchronisierung ist für Gäste pausiert. Melden Sie sich an, um zu synchronisieren.';

  @override
  String get syncCenterPausedIdentity =>
      'Die Synchronisierung ist pausiert, bis Ihr Profil geladen ist.';

  @override
  String get syncCenterPausedSignIn =>
      'Melden Sie sich an, um geräteübergreifend zu synchronisieren.';

  @override
  String get syncCenterUnavailable =>
      'Die Synchronisierung ist derzeit nicht verfügbar.';

  @override
  String get syncCenterNoConflicts =>
      'Keine Konflikte. Änderungen eines anderen Geräts, die mit diesem kollidieren, erscheinen hier zur Auswahl.';

  @override
  String get syncCenterConflictTitle => 'Konflikt lösen';

  @override
  String get syncCenterConflictBody =>
      'Dieses Element wurde auf diesem und einem anderen Gerät geändert. Keine Version wurde überschrieben.';

  @override
  String get syncCenterKeepThisDevice => 'Version dieses Geräts behalten';

  @override
  String get syncCenterKeepOtherDevice => 'Version des anderen Geräts behalten';

  @override
  String get syncCenterConfirmKeepThis =>
      'Die Version dieses Geräts ersetzt beim Synchronisieren die des anderen Geräts.';

  @override
  String get syncCenterConfirmKeepOther =>
      'Die Version des anderen Geräts bleibt, die Änderung dieses Geräts wird verworfen.';

  @override
  String get syncCenterDeleted => 'gelöscht';

  @override
  String get syncCenterEdited => 'geändert';

  @override
  String syncCenterServerVersion(int version) {
    return 'Version $version';
  }

  @override
  String syncCenterDetected(String time) {
    return 'erkannt $time';
  }

  @override
  String get syncCenterLeaseHeld =>
      'Ein Profil wird auf einem anderen Gerät verwendet; einige Änderungen warten darauf.';

  @override
  String get syncCenterErrorGeneric =>
      'Die letzte Synchronisierung wurde nicht abgeschlossen. Änderungen bleiben auf diesem Gerät in der Warteschlange.';

  @override
  String get syncCollectionReadingHistory => 'Leseverlauf';

  @override
  String get syncCollectionSeriesGroups => 'Serien-Gruppen';

  @override
  String get syncCollectionSubscriptions => 'Abonnements';

  @override
  String get syncCollectionBackup => 'Sicherung';

  @override
  String get accessibilityTitle => 'Barrierefreiheit';

  @override
  String get accessibilitySubtitle =>
      'Schriftgröße, Kontrast, Bewegung und Untertitel';

  @override
  String get accessibilityBlurb =>
      'Probiere jede Änderung zuerst in der Vorschau. Nichts ändert sich, bis du auf Anwenden tippst und bestätigst; Abbrechen verwirft den Entwurf.';

  @override
  String get accessibilityPreview => 'Vorschau';

  @override
  String get accessibilityPreviewSample =>
      'Der schnelle braune Fuchs springt über den faulen Hund';

  @override
  String get accessibilityFontSize => 'Schriftgröße';

  @override
  String get accessibilityFontSizeHint =>
      'App-Textgröße zusätzlich zur Systemtextgröße';

  @override
  String get accessibilityHighContrast => 'Hoher Kontrast';

  @override
  String get accessibilityHighContrastHint =>
      'Stärkerer Sekundärtext und Trennlinien';

  @override
  String get accessibilityReduceMotion => 'Bewegung reduzieren';

  @override
  String get accessibilityReduceMotionHint =>
      'Listenanimationen und andere Bewegung ausschalten';

  @override
  String get accessibilitySubtitleSize => 'Untertitelgröße';

  @override
  String get accessibilitySubtitleSizeHint =>
      'Untertiteltextgröße im Player; der volle Stil bleibt im Player';

  @override
  String get accessibilityConfirmTitle => 'Diese Änderungen anwenden?';

  @override
  String get accessibilityConfirmBody =>
      'Diese Barrierefreiheit-Einstellungen werden auf diesem Gerät gespeichert.';

  @override
  String get accessibilityConfirmSessionBody =>
      'Inkognito ist an, daher gelten diese Einstellungen nur für diese Sitzung und werden nicht gespeichert.';

  @override
  String get accessibilityBlocked =>
      'Nur ein geladenes Erwachsenenprofil kann Barrierefreiheit-Einstellungen ändern. Kinderprofile und noch nicht geladene Profile sind blockiert.';

  @override
  String get accessibilitySessionOnly =>
      'Inkognito ist an: Änderungen gelten nur für diese Sitzung und werden nicht gespeichert.';

  @override
  String get accessibilitySaved => 'Barrierefreiheit-Einstellungen gespeichert';

  @override
  String get accessibilitySessionApplied => 'Nur für diese Sitzung angewendet';

  @override
  String get accessibilityUnsaved =>
      'Ungespeicherte Änderungen — nur Vorschau bis zum Anwenden';

  @override
  String get dataSaver => 'Datensparmodus';

  @override
  String get dataSaverSubtitle =>
      'Ein Schalter begrenzt den Datenverbrauch überall';

  @override
  String get dataSaverBlurb =>
      'Solange der Datensparmodus an ist, verbraucht Hutatsu auf allen Flächen unten weniger Datenvolumen. Deine gespeicherten Einstellungen bleiben unverändert — Ausschalten stellt sie exakt wieder her.';

  @override
  String get dataSaverEffectQuality =>
      'Automatische Streamqualität auf 480p begrenzt';

  @override
  String get dataSaverEffectPrefetch =>
      'Kein spekulatives Vorladen auf Detailseiten';

  @override
  String get dataSaverEffectImages =>
      'Poster und Hintergründe eine Größe kleiner';

  @override
  String get dataSaverEffectDownloads =>
      'Smart Downloads und Torrents warten auf WLAN';

  @override
  String get dataSaverEffectTrailer =>
      'Trailer auf Detailseiten spielen nicht automatisch';

  @override
  String get dataSaverManualNote =>
      'Eine höhere Qualität manuell im Player zu wählen geht weiterhin — begrenzt werden nur automatische Entscheidungen.';

  @override
  String get scheduleExportFailed =>
      'Der Kalender konnte auf diesem Gerät nicht exportiert werden.';

  @override
  String get managedExtensionsChangelog => 'Änderungsprotokoll';

  @override
  String get echoLyricsTranslate => 'Übersetzung';

  @override
  String get echoLyricsOffset => 'Versatz';

  @override
  String get echoLyricsTranslateFailed =>
      'Übersetzung für diesen Text nicht verfügbar.';

  @override
  String get audioEq => 'Audio-EQ';

  @override
  String get audioEqPresetFlat => 'Flach';

  @override
  String get audioEqPresetDialog => 'Dialog';

  @override
  String get audioEqPresetBass => 'Bass';

  @override
  String get audioEqPresetDetail => 'Detail';

  @override
  String get audioEqPresetNight => 'Nacht';

  @override
  String audioEqToast(String preset) {
    return 'Audio-EQ: $preset';
  }

  @override
  String get haptics => 'Haptik';

  @override
  String get hapticIntensityLight => 'Leicht';

  @override
  String get hapticIntensityFull => 'Voll';

  @override
  String get spoilerShieldUnavailableSubtitle =>
      'Nicht verfügbar, bevor dein Profil geladen ist.';

  @override
  String get spoilerShieldReveal => 'Tippen, um Spoiler zu zeigen';

  @override
  String get modeIndicatorOffline => 'Offline';

  @override
  String get themeAndColour => 'Design & Farbe';

  @override
  String get backgroundColour => 'Hintergrundfarbe';

  @override
  String get backgroundColourSubtitle =>
      'Hinter jedem Bildschirm; Start und Details nutzen bei Aktivierung die adaptive Tönung. Bleibt für lesbaren Text dunkel';

  @override
  String get adaptiveColour => 'Adaptive Farbe';

  @override
  String get adaptiveColourSubtitle =>
      'Tönt den Hintergrund von Start und Details anhand der Posterfarbe';

  @override
  String get posterAccent => 'Poster-Akzent';

  @override
  String get posterAccentSubtitle =>
      'Die Akzentfarbe folgt dem Poster auf Start und Detail. Aus behält deine gewählte Farbe. Nicht auf TV, Kinderprofilen oder im Inkognito-Modus.';

  @override
  String get titleArtwork => 'Titelgrafik';

  @override
  String get titleArtworkSubtitle =>
      'Zeigt auf Details das offizielle Titellogo statt reinem Text';

  @override
  String get appFont => 'App-Schrift';

  @override
  String get appFontSubtitle =>
      'Alles in der App wird in dieser Schrift dargestellt';

  @override
  String get behaviour => 'Verhalten';

  @override
  String get reverseEpisodeListAlwaysOn => 'Episodenliste immer umkehren';

  @override
  String get reverseEpisodeListSubtitle =>
      'Jede Detailseite öffnet mit den neuesten zuerst; die Listentaste dreht sie für diesen Besuch weiterhin um';

  @override
  String get hapticFeedback => 'Haptisches Feedback';

  @override
  String get hapticFeedbackSubtitle =>
      'Kleine Vibrationen bei Tippen und Gesten; niemals im Kinderprofil oder Inkognito-Modus';

  @override
  String get turnOffPureBlackBackgroundFirst =>
      'Schalte zuerst den rein schwarzen Hintergrund aus';

  @override
  String backgroundColourPreview(String hueName) {
    return '$hueName · Vorschau';
  }

  @override
  String get colourOrange => 'Orange';

  @override
  String get colourLime => 'Limette';

  @override
  String get colourTeal => 'Blaugrün';

  @override
  String get colourCyan => 'Cyan';

  @override
  String get colourAzure => 'Azur';

  @override
  String get colourBlue => 'Blau';

  @override
  String get colourIndigo => 'Indigo';

  @override
  String get colourViolet => 'Violett';

  @override
  String get colourMagenta => 'Magenta';

  @override
  String get colourMuted => 'Gedämpft';

  @override
  String get colourSoft => 'Sanft';

  @override
  String get colourRich => 'Kräftig';

  @override
  String get colourFull => 'Voll';

  @override
  String get colourDim => 'Dunkel';

  @override
  String get colourDeep => 'Tief';

  @override
  String get colourMax => 'Max';

  @override
  String get systemDefaultFontSubtitle => 'Standardschrift deines Telefons';

  @override
  String get fontPreviewSubtitle => 'Anime, Filme und Serien ansehen';

  @override
  String get downloadsOnFirstUse =>
      'Wird bei erster Verwendung heruntergeladen';

  @override
  String get fontDownloadFailed =>
      'Schrift konnte nicht heruntergeladen werden — noch online?';

  @override
  String get posterCardsTitle => 'Posterkarten';

  @override
  String get posterCardsSubtitle => 'Form und Beschriftungen für Titelkarten';

  @override
  String get posterCardShape => 'Form';

  @override
  String get posterCardPortrait => 'Hochformat';

  @override
  String get posterCardLandscape => 'Querformat';

  @override
  String get posterCardLandscapeNote =>
      'Querformat verwendet ein Hintergrundbild, wenn verfügbar. Andernfalls wird das vollständige Poster ohne Zuschnitt angezeigt.';

  @override
  String get posterCardSizeSection => 'Größe';

  @override
  String get posterPortraitCardSize => 'Größe der Hochformatkarten';

  @override
  String get posterLandscapeCardSize => 'Größe der Querformatkarten';

  @override
  String get posterCardSizeNote =>
      'Die Kartengröße gilt für Posterzeilen und Raster in der gesamten App.';

  @override
  String get posterCardTitleSection => 'Titel';

  @override
  String get posterTitlePlacement => 'Titelposition';

  @override
  String get posterTitlePlacementAutomatic => 'Automatisch';

  @override
  String get posterTitlePlacementInside => 'Im Bild';

  @override
  String get posterTitlePlacementBelow => 'Unter dem Bild';

  @override
  String get posterCardTitleArtwork => 'Titelgrafik';

  @override
  String get posterCardTitleArtworkSubtitle =>
      'Das echte Logo verwenden, wenn verfügbar; andernfalls Text anzeigen';

  @override
  String get posterCardLabels => 'Beschriftungen';

  @override
  String get posterSourceReportedSubtitle =>
      'Wird angezeigt, wenn die Quelle sie meldet';

  @override
  String get posterSubDubBadge => 'Sub / Dub';

  @override
  String get posterScoreBadgeSubtitle => 'Katalogbewertung, wenn verfügbar';

  @override
  String get posterGenreBadgeSubtitle => 'Erstes verfügbares Genre';

  @override
  String get posterGenreLandscapeOnlySubtitle =>
      'Nur auf Querformatkarten verfügbar';

  @override
  String get posterAdultBadge => 'Altersfreigabe 18+';

  @override
  String get posterAdultBadgeSubtitle =>
      'Nur für ausdrücklich als Erwachseneninhalt markierte Titel';

  @override
  String get posterWatchProgressBadge => 'Wiedergabefortschritt';

  @override
  String get posterWatchProgressBadgeSubtitle =>
      'Nur, wenn dein Tracker eine gesehene Anzahl liefert';

  @override
  String get posterCardSizeSmall => 'Klein';

  @override
  String get posterCardSizeLarge => 'Groß';

  @override
  String get modeKids => 'Kinder';

  @override
  String get modeKidsActive => 'Kindermodus ist aktiv';

  @override
  String get modeOffline => 'Offline';

  @override
  String get modeOfflineActive => 'Offline, keine Internetverbindung';

  @override
  String get coachMarkGotIt => 'Verstanden';

  @override
  String get coachMarksSetting => 'Funktionshinweise';

  @override
  String get coachMarksSettingSubtitle =>
      'Einmalige Hinweise anzeigen, wenn eine Funktion zum ersten Mal erscheint';

  @override
  String get coachMarkSettingsSearchTitle => 'Jede Einstellung schnell finden';

  @override
  String get coachMarkSettingsSearchBody =>
      'Tippe oben in die Suche, um direkt zu einer Einstellung zu springen, statt alle Bereiche zu durchsuchen.';

  @override
  String get coachMarkDownloadsTitle => 'Deine Downloads sind hier';

  @override
  String get coachMarkDownloadsBody =>
      'Heruntergeladene Episoden und Kapitel erscheinen hier und spielen offline. Öffne einen Titel, um seine Episoden zu verwalten.';

  @override
  String get globalCatalog => 'Globaler Katalog';

  @override
  String get globalCatalogUnavailable =>
      'Der globale Katalog konnte nicht erreicht werden.';

  @override
  String get detailEpisodeSourceMatrixTitle => 'Verfügbarkeit Episode × Quelle';

  @override
  String get detailEpisodeSourceMatrixNote =>
      'Quellen erscheinen, sobald eine Episode aufgelöst oder heruntergeladen wurde. Ungeprüfte Episoden sind unbekannt, nicht unverfügbar, und eine fehlende Quelle in einer aufgelösten Liste beweist nicht, dass sie die Episode nicht hat.';

  @override
  String get detailEpisodeSourceAvailable => 'Verfügbar';

  @override
  String get detailEpisodeSourceNotInResolve =>
      'Nicht in der aufgelösten Liste';

  @override
  String get detailEpisodeSourceUnknown => 'Unbekannt';

  @override
  String get detailEpisodeSourceSubtitle => 'Untertitel';

  @override
  String get detailEpisodeSourceSubtitleUnknown => 'unbekannt';

  @override
  String get detailEpisodeSourceSubtitleNone => 'keine bei dieser Quelle';

  @override
  String get detailEpisodeSourceAudioUnknown => 'unbekannt';

  @override
  String detailEpisodeSourceUnknownEpisodes(int count) {
    return '$count Episoden noch nicht geprüft';
  }

  @override
  String detailEpisodeSourceMoreSources(int count) {
    return '$count weitere bekannte Quellen nicht angezeigt';
  }

  @override
  String get localLibraryTitle => 'Lokale Bibliothek';

  @override
  String get localLibrarySubtitle =>
      'EPUB-, CBZ- und PDF-Dateien auf diesem Gerät';

  @override
  String get localLibraryImport => 'Buch importieren';

  @override
  String get localLibraryEmpty =>
      'Noch keine lokalen Bücher. Importiere eine EPUB-, CBZ- oder PDF-Datei.';

  @override
  String get localLibraryGateClosed =>
      'Die lokale Bibliothek ist für dieses Profil derzeit nicht verfügbar.';

  @override
  String localLibraryNoReader(String format) {
    return 'Noch kein Reader für $format. Die Datei bleibt in deiner lokalen Bibliothek.';
  }

  @override
  String get localLibraryDeleteTitle => 'Dieses Buch löschen?';

  @override
  String get localLibraryDeleteBody =>
      'Die importierte Datei wird von diesem Gerät entfernt.';

  @override
  String get localLibraryDeleteFailed =>
      'Dieses Buch konnte nicht gelöscht werden.';

  @override
  String get localLibraryImportFailed =>
      'Diese Datei konnte nicht importiert werden.';

  @override
  String get localLibraryImported => 'Buch importiert';

  @override
  String get localLibraryAlreadyPresent =>
      'Dieses Buch ist bereits in deiner lokalen Bibliothek.';

  @override
  String get localLibraryOpenFailed =>
      'Dieses Buch konnte nicht geöffnet werden.';

  @override
  String get subtitleStyleLocked =>
      'Der Untertitelstil ist für Kinderprofile, Inkognito oder während des Ladens deines Profils gesperrt.';

  @override
  String get supportSubtitle =>
      'Melde ein Problem und sieh dir genau an, was gesendet wird. Nichts verlässt dieses Gerät ohne deine Zustimmung.';

  @override
  String get supportCategory => 'Kategorie';

  @override
  String get supportCategoryBug => 'Fehler';

  @override
  String get supportCategoryCrash => 'Absturz';

  @override
  String get supportCategoryPlayback => 'Wiedergabe';

  @override
  String get supportCategoryReader => 'Reader';

  @override
  String get supportCategoryOther => 'Sonstiges';

  @override
  String get supportNote => 'Was ist passiert?';

  @override
  String get supportNoteHint =>
      'Beschreibe das Problem und was du stattdessen erwartet hast.';

  @override
  String get supportContextTitle => 'Kontext, der gesendet würde';

  @override
  String get supportIncludeLogs => 'Diagnoseprotokoll einbeziehen';

  @override
  String get supportIncludeLogsBody =>
      'Hänge das In-App-Protokoll und den obigen Kontext an, damit das Problem nachvollzogen werden kann. Geheimnisse werden vor dem Senden geschwärzt.';

  @override
  String get supportSend => 'Bericht senden';

  @override
  String get supportShareText => 'Als Text teilen';

  @override
  String supportCooldown(int seconds) {
    return '${seconds}s warten';
  }

  @override
  String get crashReportsBody => 'Anonyme Absturzberichte senden';

  @override
  String get statsStreakToggle => 'Serie anzeigen';

  @override
  String get statsStreakToggleHint =>
      'Das Ausblenden der Serie stoppt die Aufzeichnung nicht und löscht keinen Verlauf. Schalte sie wieder ein, um den wahren Wert zu sehen.';

  @override
  String get becauseYouLessLikeThis => 'Weniger wie das';

  @override
  String get becauseYouLessLikeThisDone =>
      'Verstanden — wir zeigen weniger wie das.';

  @override
  String get scheduleViewList => 'Liste';

  @override
  String get scheduleViewCalendar => 'Kalender';

  @override
  String get scheduleWeekPrevious => 'Vorherige Woche';

  @override
  String get scheduleWeekNext => 'Nächste Woche';

  @override
  String get scheduleWeekCurrent => 'Diese Woche';

  @override
  String get scheduleCalendarEmptyDay => 'Keine gefolgten Episoden';

  @override
  String get scheduleCalendarEmptyWeek =>
      'Keine gefolgten Episoden diese Woche';

  @override
  String get scheduleCalendarHidden =>
      'Der Wochenkalender ist für Kinder- und Inkognito-Profile ausgeblendet.';

  @override
  String get schedulePartialAiring =>
      'Einige Ausstrahlungen konnten nicht geladen werden — diese Liste ist möglicherweise unvollständig.';

  @override
  String get modeIndicatorKids => 'Kinder';

  @override
  String get emailRequired => 'E-Mail ist erforderlich';

  @override
  String get invalidEmail => 'Gib eine gültige E-Mail-Adresse ein';

  @override
  String get passwordRequired => 'Passwort ist erforderlich';

  @override
  String get nameRequired => 'Name ist erforderlich';

  @override
  String get passwordWeak => 'Schwach';

  @override
  String get passwordFair => 'Mittel';

  @override
  String get passwordStrong => 'Stark';

  @override
  String get passwordVeryStrong => 'Sehr stark';

  @override
  String get navStyleSection => 'Navigationsstil';

  @override
  String get navStyleDock => 'Dock';

  @override
  String get navStyleLiquidGlass => 'Flüssigglas';

  @override
  String get navGlassQualitySection => 'Glasqualität';

  @override
  String get navGlassQualityPremium => 'Premium';

  @override
  String get navGlassQualityStandard => 'Standard';

  @override
  String get navGlassQualityPremiumSubtitle => 'Detailliertester Glaseffekt';

  @override
  String get navGlassQualityStandardSubtitle =>
      'Leichterer Effekt für flüssigeres Scrollen';

  @override
  String get navGlassBlurBackground => 'Hintergrund verwischen';

  @override
  String get navGlassBlurBackgroundSubtitle =>
      'Mildert Grafiken hinter der Flüssig-Navigationsleiste';

  @override
  String get navLiquidBehavior => 'Navigationsverhalten';

  @override
  String get navKeepExpanded => 'Navigation erweitert lassen';

  @override
  String get navKeepExpandedSubtitle =>
      'Tabs und Beschriftungen beim Scrollen sichtbar lassen';

  @override
  String get navNavbarVisibility => 'Sichtbarkeit der Navigationsleiste';

  @override
  String get navVisibilityOffDefault => 'Aus (Standard)';

  @override
  String get navVisibilityOff => 'Aus';

  @override
  String get navVisibilitySubtitle =>
      'Verdunkelt den gesamten Glashintergrund für klarere Symbole.';

  @override
  String get navChangeContentMode => 'Inhaltsmodus wechseln';

  @override
  String get navGlassTint => 'Glastönung';

  @override
  String get navGlassTintSubtitle =>
      'Passe Tab-Leiste und Modus-Schaltfläche gemeinsam an.';

  @override
  String get navGlassTintWhite => 'Weiß';

  @override
  String get navGlassTintBlack => 'Schwarz';

  @override
  String navGlassTintBlackPercent(int percent) {
    return '$percent% Schwarztönung';
  }

  @override
  String get downloadQueueTitle => 'Download-Warteschlange';

  @override
  String get downloadQueueDragPriority =>
      'Ziehen, um die Priorität festzulegen';

  @override
  String get downloadQueueWaitingWifi =>
      'Wartet auf WLAN (getaktete Verbindung)';

  @override
  String get downloadQueueQueued => 'In Warteschlange';

  @override
  String get downloadQueueFailedNoReason =>
      'Download fehlgeschlagen. Kein Grund aufgezeichnet.';

  @override
  String downloadQueueSpaceDownloaded(String size) {
    return 'Heruntergeladen $size';
  }

  @override
  String downloadQueueSpaceNeedsMore(String size) {
    return 'Warteschlange braucht etwa $size mehr';
  }

  @override
  String downloadQueueUnknownSizeQueued(int count) {
    return '$count in Warteschlange, Größe unbekannt';
  }

  @override
  String downloadQueueUnknownSizeDownloaded(int count) {
    return '$count heruntergeladen, Größe unbekannt';
  }

  @override
  String get downloadQueueBlockedIdentity =>
      'Die Download-Warteschlange ist erst verfügbar, wenn Ihr Profil geladen ist.';

  @override
  String get downloadQueueBlockedIncognito =>
      'Die Download-Warteschlange ist im Inkognito-Modus nicht verfügbar.';

  @override
  String get readerBookmarksNotes => 'Lesezeichen & Notizen';

  @override
  String get readerMarksSessionOnly =>
      'Nur diese Sitzung — nichts wird gespeichert.';

  @override
  String get readerMarksEmpty =>
      'Noch keine markierten Seiten in diesem Kapitel.';

  @override
  String readerMarkPage(int page) {
    return 'Seite $page';
  }

  @override
  String get readerMarkEditNote => 'Notiz bearbeiten';

  @override
  String get readerMarkRemove => 'Markierung entfernen';

  @override
  String readerMarkNoteOnPage(int page) {
    return 'Notiz auf Seite $page';
  }

  @override
  String get readerBookmarkPage => 'Seite markieren';

  @override
  String get readerRemovePageBookmark => 'Seitenmarkierung entfernen';

  @override
  String readerMarkNoteTitle(int page) {
    return 'Notiz · Seite $page';
  }

  @override
  String get readerMarkNoteHint => 'Notiz für diese Seite schreiben';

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
  String get profileTurnOffWhoWatchingTitle => '„Wer schaut?“ deaktivieren?';

  @override
  String get profileTurnOffWhoWatchingBody =>
      'Die App öffnet direkt das aktive Profil – keine PIN beim Start. Profil-PINs bleiben beim Profilwechsel in der App aktiv.';

  @override
  String get profileDeleteTitle => 'Profil löschen?';

  @override
  String profileDeleteBody(String name) {
    return '$name und seine gespeicherten Listen und Fortschritte aus diesem Konto löschen?';
  }

  @override
  String profileRecoveryTitle(String name) {
    return '$name ist nur auf diesem Telefon';
  }

  @override
  String get profileRecoveryBody =>
      'Dieses Profil fehlt in der Cloud-Synchronisierung. Es wurde vielleicht offline erstellt oder auf einem anderen Gerät gelöscht. Stelle es nur wieder her, wenn du es auf allen deinen Geräten haben möchtest. Seine lokalen Daten sind in jedem Fall sicher.';

  @override
  String get profileDontAskAgain => 'Nicht mehr fragen';

  @override
  String get profileRestoreToCloud => 'In der Cloud wiederherstellen';

  @override
  String get profileRestoreFailed =>
      'Profil konnte nicht wiederhergestellt werden. Versuche es später erneut.';

  @override
  String get profileWhoWatching => 'Wer schaut gerade?';

  @override
  String get profilePickUpLeftOff => 'Mach dort weiter, wo du aufgehört hast.';

  @override
  String profileReadyNextWatch(String name) {
    return 'Bereit fürs nächste Schauen, $name?';
  }

  @override
  String get profileChooseWhoWatching =>
      'Wähle, wer schaut. Jedes Profil hat seine eigene Liste und seinen Fortschritt.';

  @override
  String get profileAskWhoOnLaunch => 'Beim Start fragen, wer schaut';

  @override
  String get profileAskWhoOnLaunchSubtitle =>
      'Aus öffnet direkt das aktive Profil, auch wenn es eine PIN hat.';

  @override
  String get profileAskOnLaunch => 'Beim Start fragen';

  @override
  String get profileAskOnLaunchSubtitle =>
      'Zeige die Profilauswahl, wenn die App geöffnet wird.';

  @override
  String get profileCreateAnother =>
      'Erstelle ein weiteres Profil für dieses Konto';

  @override
  String profileMaxReachedCount(int max) {
    return 'Maximum von $max Profilen erreicht';
  }

  @override
  String get profileMaxReached => 'Maximale Anzahl an Profilen erreicht';

  @override
  String get profileManageProfiles => 'Profile verwalten';

  @override
  String get profileOtherProfiles => 'Andere Profile';

  @override
  String get profileCurrentProfile => 'Aktuelles Profil';

  @override
  String get profileSwitchProfileAction => 'Profil wechseln';

  @override
  String profileRecover(String name) {
    return '$name wiederherstellen';
  }

  @override
  String get profileAvailableDeviceOnly => 'Nur auf diesem Gerät verfügbar';

  @override
  String get profileLockedProfile => 'Gesperrtes Profil';

  @override
  String profileSelectProfile(String name) {
    return 'Profil $name auswählen';
  }

  @override
  String profileEditNamed(String name) {
    return '$name bearbeiten';
  }

  @override
  String profileDeleteNamed(String name) {
    return '$name löschen';
  }

  @override
  String get profileDefaultProfile => 'Standardprofil';

  @override
  String get profileLockSaveRecoveryCode => 'Wiederherstellungscode speichern';

  @override
  String get profileLockRecoveryCodePrivateBody =>
      'Halte diesen Code geheim. Du brauchst ihn, wenn du die PIN dieses Profils vergisst. Eine neue PIN ersetzt diesen Code.';

  @override
  String get profileLockSavedIt => 'Ich habe ihn gespeichert';

  @override
  String profileLockDigitsEntered(int count) {
    return '$count Ziffern eingegeben';
  }

  @override
  String get profileLockBackspace => 'Rücktaste';

  @override
  String get profileLockEnter46DigitPin =>
      'Gib eine 4- oder 6-stellige PIN ein.';

  @override
  String get profileLockPreviousPinBody =>
      'Wenn dieses Gerät vor der Synchronisierung eine andere PIN hatte, gib auch diese frühere PIN ein.';

  @override
  String get profileLockPreviousPinHint => 'Frühere PIN auf diesem Gerät';

  @override
  String get profileLockForgotPin => 'PIN vergessen?';

  @override
  String get profileLockEnterCurrentPin => 'Gib deine aktuelle PIN ein.';

  @override
  String profileLockEnterAllDigits(int length) {
    return 'Gib alle $length Ziffern ein.';
  }

  @override
  String get profileLockChoose46DigitPin =>
      'Wähle eine 4- oder 6-stellige PIN.';

  @override
  String get profileLockRemoveTitle => 'Profilsperre entfernen';

  @override
  String get profileLockEnableFingerprint => 'Fingerabdruck aktivieren';

  @override
  String get profileLockCurrentPin => 'Aktuelle PIN';

  @override
  String get profileLockEnterNewPin => 'Neue PIN eingeben';

  @override
  String get profileLockChooseNew46DigitPin =>
      'Wähle eine neue 4- oder 6-stellige PIN';

  @override
  String get profileLockUseFingerprintOnPhone =>
      'Fingerabdruck auf diesem Handy verwenden';

  @override
  String get profileLockFingerprintBody =>
      'Deine PIN funktioniert weiterhin. Andere Geräte behalten ihre eigene Einstellung.';

  @override
  String get profileLockChoosePinLength => 'PIN-Länge wählen';

  @override
  String profileLockDigitsCount(int length) {
    return '$length Ziffern';
  }

  @override
  String get profileLockUseKeypad => 'PIN-Tastenfeld verwenden';

  @override
  String get profileLockUseLegacyPin => 'Alte PIN verwenden';

  @override
  String get profileLockEditCurrentPin => 'Aktuelle PIN bearbeiten';

  @override
  String get profileLockChangePinLength => 'PIN-Länge ändern';

  @override
  String get profileLockRecoverTitle => 'Profil-PIN wiederherstellen';

  @override
  String get profileLockRecoverBody =>
      'Verwende den geheimen Wiederherstellungscode, der beim Festlegen der PIN dieses Profils gespeichert wurde.';

  @override
  String get profileLockRecoveryCodeHint => 'Wiederherstellungscode';

  @override
  String get profileLockNewPinHint => 'Neue PIN (4 oder 6 Ziffern)';

  @override
  String get profileLockResetPin => 'PIN zurücksetzen';

  @override
  String get accountExportTitle => 'Meine Daten exportieren';

  @override
  String get accountExportBody =>
      'Erstellt eine JSON-Datei mit deinem Konto, deinen Profilen, deiner Bibliothek, deinem Verlauf, deinen Einstellungen und Benachrichtigungen. Passwörter, Tokens und Geheimnisse sind nie enthalten. Die Quellenkonfiguration wird ausgelassen, da sie Anmeldedaten enthalten kann — nutze dafür Sicherung & Wiederherstellung.';

  @override
  String get accountExportUnavailable =>
      'Der Export ist gerade nicht verfügbar. Es wurde nichts exportiert.';

  @override
  String get accountExportShareSubject => 'Hutatsu-Datenexport';

  @override
  String get accountExportShareFailed =>
      'Die Exportdatei konnte nicht geteilt werden.';

  @override
  String get accountDeleted => 'Dein Konto wurde gelöscht.';

  @override
  String get accountDeleteReauthFailed =>
      'Die erneute Anmeldung ist fehlgeschlagen. Dein Konto wurde nicht gelöscht.';

  @override
  String get accountDeleteServerUnavailable =>
      'Das Löschen des Kontos ist auf dem Server noch nicht verfügbar. Dein Konto wurde nicht gelöscht.';

  @override
  String get accountDeleteServerFailed =>
      'Der Server konnte dein Konto nicht löschen. Es wurde nicht gelöscht — bitte versuche es später erneut.';

  @override
  String get accountDeleteMfaUnknown =>
      'Der Zwei-Faktor-Status konnte nicht geprüft werden. Dein Konto wurde nicht gelöscht.';

  @override
  String get accountDeleteUnavailableProfile =>
      'Das Löschen ist in diesem Profil oder Modus nicht verfügbar. Dein Konto wurde nicht gelöscht.';

  @override
  String get accountDeleteTitle => 'Konto löschen';

  @override
  String accountDeleteBody(String email) {
    return 'Dies löscht dein Hutatsu-Konto ($email), alle Profile, Bibliothek, Verlauf und Cloud-Daten endgültig und entfernt dieses Konto von diesem Gerät. Dies kann nicht rückgängig gemacht werden. Exportiere zuerst deine Daten, wenn du eine Kopie möchtest.';
  }

  @override
  String get accountDeleteTypeEmail => 'Gib zur Bestätigung deine E-Mail ein';

  @override
  String get accountDeleteTwoFactorCode => 'Zwei-Faktor-Code';

  @override
  String get accountDeleteMfaUnavailable =>
      'Der Zwei-Faktor-Status konnte nicht geprüft werden, daher ist das Löschen gerade nicht verfügbar. Dein Konto wurde nicht gelöscht.';

  @override
  String get accountDeleting => 'Wird gelöscht…';

  @override
  String get accountDeleteMyAccount => 'Mein Konto löschen';

  @override
  String get modePresetCinema => 'Kino';

  @override
  String get modePresetSaver => 'Sparen';

  @override
  String get modePresetLight => 'Leicht';

  @override
  String modePresetApplyTitle(String name) {
    return 'Modus $name';
  }

  @override
  String get modePresetApplyBody =>
      'Dieses Preset auf Wiedergabequalität, Autoplay, Trailer und Sprungeinstellungen anwenden? Einzelne Zeilen können danach weiterhin geändert werden.';

  @override
  String modePresetApplied(String name) {
    return 'Modus $name angewendet';
  }

  @override
  String get modePresetLocked => 'Modus-Preset ist für dieses Profil gesperrt';

  @override
  String get modePresetIncognito =>
      'Presets werden im Inkognito-Modus nicht gespeichert.';

  @override
  String get modePresetSomeLocked =>
      'Einige Presets sind für dieses Profil gesperrt.';

  @override
  String get settingsResetSection => 'Diesen Abschnitt zurücksetzen';

  @override
  String get settingsResetSectionTitle => 'Diesen Abschnitt zurücksetzen?';

  @override
  String get settingsResetSectionDone => 'Abschnitt auf Standard zurückgesetzt';

  @override
  String get settingsResetSectionLocked =>
      'Zurücksetzen ist für dieses Profil gesperrt';

  @override
  String get settingsPluginsSubtitle =>
      'Deklarative Plugins für Player, Reader und mehr';

  @override
  String get settingsSourceSetupWizard => 'Assistent zur Quelleneinrichtung';

  @override
  String get settingsSourceSetupWizardSubtitle =>
      'Erweiterungen installieren, Zustand prüfen, Fallback-Reihenfolge';

  @override
  String get settingsSourceHealthDashboard => 'Dashboard zum Quellenstatus';

  @override
  String get settingsSourceHealthDashboardSubtitle =>
      'Status, Latenz und letzte Funktionszeit jeder Quelle';

  @override
  String get settingsSourceCatalogue => 'Quellenkatalog';

  @override
  String get hutatsuAccount => 'Hutatsu-Konto';

  @override
  String get accountSyncCollectionsSubtitle =>
      'Wähle, was synchronisiert wird, oder lösche es vom Server';

  @override
  String get accountPairTvSubtitle =>
      'Melde einen Fernseher mit einem Code bei diesem Konto an';

  @override
  String get accountExportSubtitle =>
      'JSON-Kopie deiner Kontodaten, keine Geheimnisse';

  @override
  String get accountDeleteSubtitle => 'Konto und Cloud-Daten endgültig löschen';

  @override
  String get sourcePriorityDeadReason => 'hat zuletzt nicht funktioniert';

  @override
  String sourcePriorityPlayedTimes(int count) {
    return '$count-mal abgespielt';
  }

  @override
  String get sourcePrioritySlow => 'langsam';

  @override
  String get sourcePriorityMoveFootnote =>
      'Verschiebe eine Quelle, um sie dort zu behalten, wo du sie hingestellt hast. Alles andere wird nach dem sortiert, was für dich tatsächlich funktioniert hat. Ein Titel, der auf seinem eigenen Detailbildschirm angeheftet wurde, ignoriert diese Liste.';

  @override
  String get sourcePriorityDragFootnote =>
      'Ziehe eine Quelle, um sie dort zu behalten, wo du sie hingestellt hast. Alles andere wird nach dem sortiert, was für dich tatsächlich funktioniert hat. Ein Titel, der auf seinem eigenen Detailbildschirm angeheftet wurde, ignoriert diese Liste.';

  @override
  String get sourcePriorityTryTopPrefix => 'Versuche die ersten ';

  @override
  String get sourcePrioritySourceSingular => ' Quelle';

  @override
  String get sourcePrioritySourcePlural => ' Quellen';

  @override
  String get sourcePriorityTryFewer => 'Weniger Quellen versuchen';

  @override
  String get sourcePriorityTryMore => 'Mehr Quellen versuchen';

  @override
  String get sourcePriorityAutoResolveNote =>
      'Auto Resolve versucht sie der Reihe nach und stoppt bei der ersten, die den Titel hat. Weniger bedeutet, dass die Wiedergabe früher startet, wenn keine ihn hat.';

  @override
  String get sourcePriorityUnpinAll => 'Alle lösen';

  @override
  String get sourcePriorityNoSources => 'Keine Quellen installiert';

  @override
  String get sourcePriorityStopsHereMove =>
      'Auto Resolve stoppt hier · verschiebe eine nach oben, um sie zu nutzen';

  @override
  String get sourcePriorityStopsHereDrag =>
      'Auto Resolve stoppt hier · ziehe eine nach oben, um sie zu nutzen';

  @override
  String sourcePriorityMoveUp(String name) {
    return '$name nach oben verschieben';
  }

  @override
  String sourcePriorityMoveDown(String name) {
    return '$name nach unten verschieben';
  }

  @override
  String get authVerificationMisconfigured =>
      'Die Anmeldeüberprüfung ist nicht richtig konfiguriert';

  @override
  String get authLoadSignInOptionsFailed =>
      'Anmeldeoptionen konnten nicht geladen werden. Prüfe deine Verbindung und versuche es erneut.';

  @override
  String get authCheckEmailConfirm =>
      'Prüfe deine E-Mail, um dein Konto zu bestätigen, und melde dich dann an.';

  @override
  String get authTooManyResetEmails =>
      'Zu viele Reset-E-Mails. Bitte versuche es später erneut.';

  @override
  String get authResetEmailFailed =>
      'Reset-E-Mail konnte nicht gesendet werden';

  @override
  String get authConfirmEmailFirst =>
      'Bitte bestätige zuerst deine E-Mail und melde dich dann an.';

  @override
  String get authReconnectNewServer =>
      'Anmeldung fehlgeschlagen. Wenn dies dein erstes Mal auf dem neuen Server ist, erstelle dein Konto erneut.';

  @override
  String get authAccountMayExist =>
      'Ein Konto mit dieser E-Mail existiert möglicherweise bereits. Versuche, dich anzumelden.';

  @override
  String get authChooseStrongerPassword => 'Wähle ein stärkeres Passwort.';

  @override
  String get settingsWatchTracking => 'Watch-Tracking';

  @override
  String get settingsActivitySharing => 'Aktivität teilen';

  @override
  String get settingsDiscordPresenceSubtitle =>
      'Zeige auf Discord, was du schaust';

  @override
  String get contentWarningsTitle => 'Inhaltswarnungen';

  @override
  String get contentWarningsSubtitle =>
      'Eine kurze Karte (Gewalt, Kraftausdrücke…), wenn ein Film oder eine Serie startet. Fragt eine kostenlose Community-Seite nur mit der IMDb-ID des Titels';

  @override
  String get watchPartyPresenceSubtitle =>
      'Mich in Watch Partys als zuschauend anzeigen (standardmäßig aus)';

  @override
  String get discordLoginIncomplete =>
      'Discord-Anmeldung konnte nicht abgeschlossen werden. Bitte erneut versuchen.';

  @override
  String get discordLoginFailed => 'Discord-Anmeldung fehlgeschlagen';

  @override
  String trackerAutoSyncBlurb(String name) {
    return 'Wenn du einen Anime startest, wird er als „Watching“ markiert, jede beendete Episode aktualisiert den Zähler, und ein von dir gesetzter Status wird an $name gesendet. Nur Anime.';
  }

  @override
  String get authGifTooLarge =>
      'Dieses GIF ist zu groß, um es sicher zu optimieren. Versuche eine kleinere Datei.';

  @override
  String get authGifReadFailed =>
      'Diese GIF-Datei konnte nicht gelesen werden.';

  @override
  String get readerLeftToRight => 'Links nach rechts';

  @override
  String get readerRightToLeft => 'Rechts nach links';

  @override
  String get readerFitContain => 'Einpassen';

  @override
  String get readerFitWidth => 'Breite';

  @override
  String get readerFitHeight => 'Höhe';

  @override
  String get readerFitOriginal => 'Original';

  @override
  String get readerFitSmart => 'Intelligent';

  @override
  String get readerColorBlack => 'Schwarz';

  @override
  String get readerColorWhite => 'Weiß';

  @override
  String get readerColorGray => 'Grau';

  @override
  String get readerColorSepia => 'Sepia';

  @override
  String get readerColorDark => 'Dunkel';

  @override
  String get readerColorPaper => 'Papier';

  @override
  String get readerFilterGrayscale => 'Graustufen';

  @override
  String get readerFilterInvert => 'Invertieren';

  @override
  String get readerLandscape => 'Querformat';

  @override
  String get readerFontSerif => 'Serif';

  @override
  String get authPhotoFromGallery => 'Foto aus der Galerie';

  @override
  String get authAnimatedGifFile => 'Animierte GIF-Datei';

  @override
  String get authAlreadyHaveAccount => 'Hast du bereits ein Konto?';

  @override
  String get authCouldNotRestoreNames =>
      'Beide Namen konnten nicht wiederhergestellt werden. Prüfe deine Verbindung.';

  @override
  String authCouldNotOpenProviderSignIn(String provider) {
    return 'Die $provider-Anmeldung konnte nicht geöffnet werden. Prüfe deine Verbindung und versuche es erneut.';
  }

  @override
  String get authCouldNotLoadOtherSignIn =>
      'Andere Anmeldeoptionen konnten nicht geladen werden.';

  @override
  String get authOrContinueWith => 'oder weiter mit';

  @override
  String get authLibraryBackupIncomplete =>
      'Bibliothekssicherung unvollständig. Bitte versuche es erneut.';

  @override
  String get authLibrarySyncIncomplete =>
      'Bibliothekssynchronisierung unvollständig. Bitte versuche es erneut.';

  @override
  String authSessionExpiredReconnect(String account) {
    return 'Deine Sitzung ist abgelaufen. Gib dein Passwort ein, um $account erneut zu verbinden und deine Bibliothek zu synchronisieren.';
  }

  @override
  String get authConnectionReady => 'Verbindung bereit';

  @override
  String get authCheckingConnection => 'Verbindung wird geprüft';

  @override
  String get authAllSetWelcomeBack => 'Alles bereit. Willkommen zurück!';

  @override
  String get authCouldntFinishConnecting =>
      'Verbindung konnte nicht abgeschlossen werden';

  @override
  String get authGettingThingsReady => 'Alles wird vorbereitet…';

  @override
  String get authSavedDataStillHere =>
      'Deine gespeicherten Daten sind noch hier. Versuche es erneut, wenn du online bist.';

  @override
  String get authAccountListsStay =>
      'Dein Konto und deine Listen bleiben bei dir.';

  @override
  String get authTrackerConnectStartFailed =>
      'Start nicht möglich. Versuche es erneut.';

  @override
  String get authTrackerConnectReadFailed =>
      'Tracker konnte nicht gelesen werden. Versuche es erneut.';

  @override
  String get authCompleteSignInFailed =>
      'Anmeldung konnte nicht abgeschlossen werden. Holen Sie sich einen neuen Code und versuchen Sie es erneut.';

  @override
  String get foreignImportUnavailableNoProfile =>
      'Nicht verfügbar, bis ein Profil geladen ist; Gastprofile können nicht importieren';

  @override
  String get foreignImportUnavailableIncognito =>
      'Nicht verfügbar, solange Inkognito aktiv ist';

  @override
  String get foreignImportSubtitleKidsBlocked =>
      'Zuerst Vorschau; Einträge für Erwachsene oder ohne Altersfreigabe bleiben in Kinderprofilen blockiert';

  @override
  String get foreignImportSubtitleToggleOff =>
      'Zuerst Vorschau; Einträge für Erwachsene oder ohne Altersfreigabe bleiben blockiert, bis ein 18+-Schalter in Datenschutz aktiv ist';

  @override
  String get foreignImportSubtitleToggleOn =>
      'Zuerst Vorschau; Einträge für Erwachsene können hinzugefügt werden, weil ein 18+-Schalter aktiv ist';

  @override
  String get backupFileTooLargeToImport =>
      'Diese Datei ist zu groß zum Importieren.';

  @override
  String get backupCouldNotReadThatFile =>
      'Diese Datei konnte nicht gelesen werden.';

  @override
  String get importFromAnotherAppQuestion =>
      'Aus einer anderen App importieren?';

  @override
  String get importFromAnotherApp => 'Aus einer anderen App importieren';

  @override
  String get addEntriesLabel => 'Einträge hinzufügen';

  @override
  String foreignImportPreviewCounts(
    int entries,
    int duplicates,
    int invalid,
    int unsupported,
    int blocked,
    int total,
  ) {
    return '$entries Einträge bereit zum Hinzufügen.\n$duplicates Duplikate, $invalid ungültig, $unsupported nicht unterstützter Katalog, $blocked durch Profilgate blockiert von $total gesehenen.';
  }

  @override
  String get backupProfileChangedPreviewAgain =>
      'Profil geändert; Datei erneut in der Vorschau ansehen.';

  @override
  String get importWasNotApplied => 'Import wurde nicht angewendet.';

  @override
  String foreignImportAddedReport(int added, int alreadyPresent, int blocked) {
    return 'Hinzugefügt $added, bereits vorhanden $alreadyPresent, blockiert $blocked.';
  }

  @override
  String get restoreStremioAddonsFailed =>
      'Stremio-Add-ons konnten nicht wiederhergestellt werden. Die aktuellen Add-ons wurden behalten.';

  @override
  String get restoreSourcesLockedFailed =>
      'Dieses Profil verwendet die Quellen des Hauptprofils.';

  @override
  String get restoreSubscribedShowFailed => 'Eine abonnierte Serie';

  @override
  String get restoreDeletedNotificationFailed =>
      'Eine gelöschte Benachrichtigung';

  @override
  String get restoreNotificationFailed => 'Eine Benachrichtigung';

  @override
  String get restoreProfileSourceListsFailed => 'Profil-Quellenlisten';

  @override
  String restoreSourceReposFailed(String name) {
    return '$name-Repos';
  }

  @override
  String restoreSourceRepoFailed(String name, String detail) {
    return '$name-Repo: $detail';
  }

  @override
  String restoreProviderRepoFailed(String detail) {
    return 'Provider-Repo: $detail';
  }

  @override
  String restoreSourceRepositoryFailed(String name, String detail) {
    return '$name-Repository: $detail';
  }

  @override
  String restoreSourceExtensionFailed(String name, String detail) {
    return '$name-Erweiterung: $detail';
  }

  @override
  String restoreSourceScraperFailed(String name, String detail) {
    return '$name-Scraper: $detail';
  }

  @override
  String restoreSourceExtensionUnclaimedFailed(String name, String detail) {
    return '$name-Erweiterung: $detail (Profil hat dieses Repository nicht beansprucht)';
  }

  @override
  String restoreSourcePluginFailed(String name, String detail) {
    return '$name-Plugin: $detail';
  }

  @override
  String restoreSourceItemFailed(String name, String detail) {
    return '$name-Quelle: $detail';
  }

  @override
  String restoreNovelSourceFailed(String detail) {
    return 'Novel-Quelle: $detail';
  }

  @override
  String restoreProviderFailed(String detail) {
    return 'Provider: $detail';
  }

  @override
  String restoreSmartCollectionsRefused(int imported, int refused) {
    return 'Intelligente Sammlungen: $imported wiederhergestellt, $refused abgelehnt (anderes Profil, beschädigt oder über dem Limit).';
  }

  @override
  String get stremioInstallInvalidUrl => 'Ungültige Addon-URL';

  @override
  String get stremioInstallUrlScheme =>
      'Addon-URL muss mit http:// oder https:// beginnen';

  @override
  String get stremioInstallAlreadyInstalled => 'Addon ist bereits installiert';

  @override
  String get stremioInstallCatalogueUnavailable =>
      'Katalog ist nicht verfügbar';

  @override
  String get stremioInstallManifestIdentityChanged =>
      'Dieses Addon meldet jetzt eine andere Identität. Konfigurieren Sie es in Quellen neu oder entfernen Sie es.';

  @override
  String get stremioInstallManifestRefreshFailed =>
      'Das Manifest dieses Addons konnte nicht aktualisiert werden.';

  @override
  String get stremioInstallAddonNotInstalled => 'Addon ist nicht installiert';

  @override
  String get stremioInstallAddonUrlUnavailable =>
      'Addon-URL ist nicht verfügbar';

  @override
  String get stremioInstallSecureStorageUnavailable =>
      'Sicherer Speicher ist nicht verfügbar';

  @override
  String get stremioInstallAddonNoLongerAvailable =>
      'Addon ist nicht mehr verfügbar';

  @override
  String get stremioInstallCatalogueNoLongerAvailable =>
      'Katalog ist nicht mehr verfügbar';

  @override
  String get stremioInstallGenreNoLongerAvailable =>
      'Genre ist nicht mehr verfügbar';

  @override
  String get stremioInstallAddonChangedWhileLoading =>
      'Addon hat sich während des Ladens geändert';

  @override
  String get stremioInstallTitleUnavailable => 'Titel ist nicht verfügbar';

  @override
  String get stremioInstallConfigurationSwitchFailed =>
      'Addon-Konfiguration konnte nicht gewechselt werden';

  @override
  String get stremioInstallConfigurationChangedRetry =>
      'Addon-Konfiguration hat sich geändert; erneut versuchen';

  @override
  String get stremioInstallInvalidConfiguration =>
      'Ungültige Addon-Konfiguration';

  @override
  String get stremioInstallConfigurationSaveFailed =>
      'Addon-Konfiguration konnte nicht gespeichert werden';

  @override
  String get stremioInstallRequestFailed => 'Addon-Anfrage fehlgeschlagen';

  @override
  String get novelTranslationTitle => 'Romanübersetzung';

  @override
  String get novelTranslationChapterAction => 'Kapitel übersetzen';

  @override
  String get novelTranslationSelectionAction => 'Auswahl übersetzen';

  @override
  String get novelTranslationNoTargetLanguage =>
      'Wähle zuerst eine Zielsprache in den Übersetzungseinstellungen.';

  @override
  String get novelTranslationSurfaceDisabled =>
      'Romanübersetzung ist in den Übersetzungseinstellungen ausgeschaltet.';

  @override
  String get novelTranslationEmptyText => 'Es gibt keinen Text zum Übersetzen.';

  @override
  String get novelTranslationProviderError =>
      'Der Anbieter konnte diesen Text nicht übersetzen. Prüfe Verbindung und Anbietereinrichtung.';

  @override
  String get novelTranslationTruncated =>
      'Nur der Anfang dieses Kapitels wurde übersetzt, weil es sehr lang ist.';

  @override
  String get translationSection => 'Übersetzung';

  @override
  String get translationSourceLanguage => 'Ausgangssprache';

  @override
  String get translationTargetLanguage => 'Zielsprache';

  @override
  String get translationProvider => 'Online-Anbieter';

  @override
  String get translationInvalidInstanceUrl =>
      'Gib eine gültige Instanz-URL (https://…) ein oder lasse sie leer.';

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
      'Gilt nur für diese Quelle, für jedes Profil auf diesem Gerät. Zurücksetzen stellt die Standardwerte der Quelle wieder her.';

  @override
  String get sourcePrefsScope =>
      'Von dieser Quelle selbst gespeichert und von jedem Profil auf diesem Gerät geteilt.';

  @override
  String get couldNotLoadSourceSettings =>
      'Die Einstellungen dieser Quelle konnten nicht geladen werden. Prüfe, ob die Quelle aktiviert ist, und versuche es erneut.';

  @override
  String get sourceSettingsSaveFailed =>
      'Die Einstellungen dieser Quelle konnten nicht gespeichert werden. Versuche es erneut.';

  @override
  String get sourceSettingsCheckFailed =>
      'Die Einstellungen dieser Quelle konnten nicht geprüft werden. Tippe, um es erneut zu versuchen.';

  @override
  String nSelected(int count) {
    return '$count ausgewählt';
  }

  @override
  String get linkCopied => 'Link kopiert';

  @override
  String get shareIncognitoWarning =>
      'Inkognito ist an — dieser Link verlässt die App trotzdem.';

  @override
  String bulkMarkAborted(int count) {
    return 'Mittendrin gestoppt — Profil gewechselt, $count markiert';
  }
}
