// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Italian (`it`).
class AppLocalizationsIt extends AppLocalizations {
  AppLocalizationsIt([String locale = 'it']) : super(locale);

  @override
  String get metadataSources => 'Fonti dei metadati';

  @override
  String get metadataCover => 'Poster';

  @override
  String metadataConflict(String field) {
    return 'Le fonti differiscono: $field';
  }

  @override
  String metadataUnknown(String fields) {
    return 'Non ancora noto: $fields';
  }

  @override
  String get cancel => 'Annulla';

  @override
  String get ok => 'OK';

  @override
  String get save => 'Salva';

  @override
  String get close => 'Chiudi';

  @override
  String get retry => 'Riprova';

  @override
  String get search => 'Cerca';

  @override
  String get gifPickerTitle => 'Scegli una GIF';

  @override
  String get gifPickerSearchHint => 'Cerca su KLIPY';

  @override
  String get gifPickerUnavailable =>
      'La ricerca GIF non è disponibile al momento.';

  @override
  String get gifPickerSignIn => 'Accedi per cercare GIF.';

  @override
  String get gifPickerLoadFailed =>
      'Impossibile caricare le GIF. Controlla la connessione.';

  @override
  String get gifPickerSearchPrompt => 'Cerca una GIF';

  @override
  String get gifPickerNoResults => 'Nessuna GIF trovata';

  @override
  String get gifPickerSelect => 'Seleziona GIF';

  @override
  String gifPickerSelectTitle(String title) {
    return 'Seleziona $title';
  }

  @override
  String get gifPickerPoweredBy => 'Powered by KLIPY';

  @override
  String get off => 'Spento';

  @override
  String get on => 'Acceso';

  @override
  String get done => 'Fatto';

  @override
  String get next => 'Avanti';

  @override
  String get back => 'Indietro';

  @override
  String get bootStageFirebase => 'Firebase';

  @override
  String get bootStageAppleTv => 'Apple TV';

  @override
  String get bootStageOfflineProbe => 'Controllo della connessione';

  @override
  String get bootStageMediaKit => 'Lettore multimediale';

  @override
  String get bootStageHive => 'Archiviazione locale';

  @override
  String get bootStageSupabase => 'Sincronizzazione cloud';

  @override
  String get bootStageStarting => 'Avvio in corso…';

  @override
  String bootStageFailed(String stage) {
    return 'Impossibile avviare $stage';
  }

  @override
  String get bootContinue => 'Continua';

  @override
  String bootRetryWithCount(int count) {
    return 'Riprova (ancora $count)';
  }

  @override
  String bootFallbackNote(String stage) {
    return 'Si continua senza $stage — verrà riprovato in background.';
  }

  @override
  String bootFallbackNoteGeneric(String stage) {
    return 'Si continua senza $stage.';
  }

  @override
  String get edit => 'Modifica';

  @override
  String get delete => 'Elimina';

  @override
  String get share => 'Condividi';

  @override
  String get copy => 'Copia';

  @override
  String get play => 'Riproduci';

  @override
  String get pause => 'Pausa';

  @override
  String get yes => 'Sì';

  @override
  String get no => 'No';

  @override
  String get all => 'Tutti';

  @override
  String get none => 'Nessuno';

  @override
  String get auto => 'AUTO';

  @override
  String get add => 'Aggiungi';

  @override
  String get remove => 'Rimuovi';

  @override
  String get install => 'Installa';

  @override
  String get uninstall => 'Disinstalla';

  @override
  String get reset => 'Reimposta';

  @override
  String get clear => 'Svuota';

  @override
  String get resume => 'Riprendi';

  @override
  String get download => 'Scarica';

  @override
  String get update => 'Aggiorna';

  @override
  String get apply => 'Applica';

  @override
  String get enable => 'Attiva';

  @override
  String get create => 'Crea';

  @override
  String get rename => 'Rinomina';

  @override
  String get move => 'Sposta';

  @override
  String get join => 'Entra';

  @override
  String get leave => 'Esci';

  @override
  String get skip => 'Salta';

  @override
  String get later => 'Dopo';

  @override
  String get dismiss => 'Chiudi';

  @override
  String get dragDownToDismiss => 'Drag down to dismiss';

  @override
  String get releaseToDismiss => 'Release to dismiss';

  @override
  String get refresh => 'Aggiorna';

  @override
  String get more => 'Altro';

  @override
  String get info => 'Informazioni';

  @override
  String get filter => 'Filtro';

  @override
  String get bookmarked => 'Bookmarked';

  @override
  String get bookmarkChapter => 'Bookmark chapter';

  @override
  String get removeChapterBookmark => 'Remove chapter bookmark';

  @override
  String get noBookmarkedChapters => 'No bookmarked chapters';

  @override
  String get connect => 'Connetti';

  @override
  String get disconnect => 'Disconnetti';

  @override
  String get signIn => 'Accedi';

  @override
  String get logOut => 'Esci';

  @override
  String get tryAgain => 'Riprova';

  @override
  String get showDetails => 'Mostra dettagli';

  @override
  String get hideDetails => 'Nascondi dettagli';

  @override
  String get notNow => 'Non ora';

  @override
  String get change => 'Cambia';

  @override
  String get go => 'Vai';

  @override
  String get read => 'Leggi';

  @override
  String get web => 'Sito web';

  @override
  String get live => 'VIVERE';

  @override
  String get sub => 'SUB';

  @override
  String get dub => 'Doppiaggio';

  @override
  String get nsfw => 'Contenuti non adatti ai minori';

  @override
  String get system => 'Sistema';

  @override
  String get custom => 'Personalizzato';

  @override
  String get customRange => 'Custom range';

  @override
  String get defaultLabel => 'Predefinito';

  @override
  String get selected => 'selezionati';

  @override
  String get loading => 'Caricamento…';

  @override
  String get searching => 'Ricerca';

  @override
  String get searchingEllipsis => 'ricerca…';

  @override
  String get downloading => 'Download…';

  @override
  String get updating => 'Aggiornamento…';

  @override
  String get testing => 'Test…';

  @override
  String get searchOk => 'Search OK';

  @override
  String get working => 'Funziona';

  @override
  String get dead => 'Non funziona';

  @override
  String get error => 'Errore';

  @override
  String get appLanguage => 'Lingua dell’app';

  @override
  String get appLanguageSubtitle => 'Lingua dell’interfaccia';

  @override
  String get appLanguageSystem => 'Sistema (auto)';

  @override
  String appLanguageSystemSubtitle(String name) {
    return 'Sistema ($name)';
  }

  @override
  String get appLanguageKeywords =>
      'lingua locale traduzione i18n interfaccia giapponese cinese spagnolo tedesco francese italiano language';

  @override
  String get settingsTitle => 'Impostazioni';

  @override
  String get settingsSearchHint => 'Cerca impostazioni';

  @override
  String settingsNoMatch(String query) {
    return 'Nessuna impostazione corrisponde a «$query»';
  }

  @override
  String get settingsSectionAccount => 'Account e sincronizzazione';

  @override
  String get settingsSectionSources => 'Fonti';

  @override
  String get settingsSectionPlayback => 'Riproduzione';

  @override
  String get settingsSectionReading => 'Lettura';

  @override
  String get settingsSectionHistory => 'Cronologia';

  @override
  String get settingsSectionDownloads => 'Scaricare';

  @override
  String get settingsSectionInterface => 'Interfaccia';

  @override
  String get settingsSectionNotifications => 'Notifiche';

  @override
  String get settingsSectionAdvanced => 'Avanzate';

  @override
  String get settingsSectionAbout => 'Informazioni';

  @override
  String get settingsSectionAccountSummary =>
      'Tracker, Discord, backup, sincronizzazione';

  @override
  String get settingsSectionSourcesSummary =>
      'Provider, sorgente attiva, aggiornamenti';

  @override
  String get settingsSectionPlaybackSummary => 'Qualità, autoplay, velocità';

  @override
  String get settingsSectionReadingSummary =>
      'Predefiniti lettore manga e romanzi';

  @override
  String get settingsSectionHistorySummary => 'Serie che hai visto';

  @override
  String get settingsSectionDownloadsSummary => 'Download, spazio, torrent';

  @override
  String get settingsSectionInterfaceSummary =>
      'Aspetto, lingua, layout di ricerca';

  @override
  String get settingsSectionNotificationsSummary => 'Avvisi nuovi episodi';

  @override
  String get settingsSectionAdvancedSummary => 'DNS, privacy, log';

  @override
  String get settingsSectionAboutSummary => 'Aggiornamenti, supporto, versione';

  @override
  String get couldNotExportLogs => 'Impossibile esportare i log';

  @override
  String get logsShareSubject => 'Log di Hutatsu';

  @override
  String get signInSubtitle =>
      'Sincronizza lista, cronologia e continua a guardare';

  @override
  String get signInSubtitleTv => 'Sincronizza la lista e continua a guardare';

  @override
  String get connections => 'Connessioni';

  @override
  String get discord => 'Discordia';

  @override
  String get discordSubtitle => 'Rich Presence — mostra il tuo stato';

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
  String get watchParty => 'Guardiamo insieme';

  @override
  String get watchPartySubtitle => 'Crea o entra in una stanza con gli amici';

  @override
  String get signInToWatchTogether => 'Accedi per guardare insieme';

  @override
  String get syncLibraryToCloud => 'Sincronizza la libreria sul cloud';

  @override
  String get syncLibraryToCloudSubtitle =>
      'Ricarica cronologia e lista su questo account';

  @override
  String get signInFirst => 'Prima accedi';

  @override
  String get reconnectToSyncLibrary =>
      'Riconnettiti per sincronizzare la libreria.';

  @override
  String get syncingLibraryToCloud =>
      'Sincronizzazione della libreria sul cloud…';

  @override
  String get backupAndRestore => 'Backup e ripristino';

  @override
  String get backupAndRestoreSubtitle => 'Salva sorgenti, lista e impostazioni';

  @override
  String get providers => 'Provider';

  @override
  String providersEnabledCount(int count) {
    return '$count attivi';
  }

  @override
  String get activeSource => 'Sorgente attiva';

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
  String get sourceHealth => 'Stato delle sorgenti';

  @override
  String get sourceHealthSubtitle => 'Verifica quali sorgenti funzionano';

  @override
  String get sourceUpdates => 'Aggiornamenti sorgenti';

  @override
  String get sourceUpdatesSubtitle =>
      'Avvisa quando le sorgenti installate hanno aggiornamenti';

  @override
  String get autoUpdateExtensions => 'Aggiorna estensioni in auto';

  @override
  String get autoUpdateExtensionsSubtitle =>
      'Aggiorna le sorgenti installate all’avvio';

  @override
  String get playback => 'Riproduzione';

  @override
  String get playbackSubtitle => 'Qualità, autoplay, velocità';

  @override
  String get reader => 'Lettore';

  @override
  String get readerSubtitle => 'Predefiniti lettura manga e romanzi';

  @override
  String get history => 'Cronologia';

  @override
  String get historySubtitle => 'Serie che hai visto';

  @override
  String get downloads => 'Scaricare';

  @override
  String get downloadsSubtitle => 'Gestisci gli episodi scaricati';

  @override
  String get downloadsSubtitleTv => 'Guarda offline';

  @override
  String get storage => 'Spazio';

  @override
  String get storageSubtitle => 'Gestisci lo spazio usato dall’app';

  @override
  String get torrents => 'Torrenti';

  @override
  String get torrentsSubtitle => 'Impostazioni streaming e dati';

  @override
  String get appearance => 'Aspetto';

  @override
  String get appearanceSubtitle => 'Colore accento, badge sui poster';

  @override
  String get searchLayout => 'Layout di ricerca';

  @override
  String get searchLayoutSubtitle =>
      'Come si mostrano i risultati tra sorgenti';

  @override
  String get searchLayoutBlurb =>
      'Come si mostrano i risultati tra sorgenti. Verticale = una griglia per sorgente; Orizzontale = una riga scorrevole per sorgente.';

  @override
  String get searchLayoutVertical => 'Verticale (griglia)';

  @override
  String get searchLayoutHorizontal => 'Orizzontale (righe)';

  @override
  String get batchDownloadStyle => 'Stile download in blocco';

  @override
  String get batchDownloadStyleSubtitle => 'Aspetto del foglio multi-episodio';

  @override
  String get batchDownloadStyleBlurb =>
      'Il foglio che compare quando scarichi un’intera stagione. Entrambi scaricano lo stesso — cambia solo il selettore.';

  @override
  String get batchDownloadClassic => 'Classico';

  @override
  String get batchDownloadClassicBlurb =>
      'Il foglio completo con una griglia di miniature per episodio.';

  @override
  String get batchDownloadMinimal => 'Minimo';

  @override
  String get batchDownloadMinimalBlurb =>
      'Una ruota numerica — scegli quanti episodi prendere.';

  @override
  String get notifications => 'Notifiche';

  @override
  String get notificationsSubtitle =>
      'Avvisi nuovi episodi per le serie seguite';

  @override
  String get dns => 'DNS';

  @override
  String get dnsSubtitle => 'Bypassa i blocchi ISP sulle sorgenti CS';

  @override
  String get dnsBlurb =>
      'DNS cifrato per le sorgenti CloudStream — aiuta a bypassare i blocchi ISP. Off = la tua connessione normale.';

  @override
  String get dnsOffTvSubtitle =>
      'Off · bypassa i blocchi ISP sulle sorgenti CS';

  @override
  String get privacy => 'Privacy';

  @override
  String get privacySubtitle => 'Sorgenti NSFW';

  @override
  String get shareLogs => 'Condividi i log';

  @override
  String get shareLogsSubtitle =>
      'Invia un log di diagnostica per aiutare a risolvere un problema';

  @override
  String get sendingReport => 'Sending report…';

  @override
  String get reportSent => 'Report sent';

  @override
  String reportSentBody(String ref) {
    return 'Thanks. If you tell us what happened, quote this code: $ref';
  }

  @override
  String get about => 'Informazioni';

  @override
  String versionLabel(String version) {
    return 'v$version';
  }

  @override
  String get contributors => 'Collaboratori';

  @override
  String get website => 'Sito';

  @override
  String get communityChat => 'Chat della community';

  @override
  String get joinTheServer => 'Entra nel server';

  @override
  String get viewTheSourceCode => 'Vedi il codice sorgente';

  @override
  String get howItWorks => 'Come funziona';

  @override
  String get howItWorksSubtitle => 'Nuovo qui? Una guida rapida';

  @override
  String get checkForUpdates => 'Controlla aggiornamenti';

  @override
  String get checkForUpdatesSubtitle => 'Scarica l’ultima versione da GitHub';

  @override
  String get checkingForUpdates => 'Controllo aggiornamenti…';

  @override
  String get betaUpdates => 'Aggiornamenti beta';

  @override
  String get betaUpdatesSubtitle =>
      'Ricevi le build in anticipo — possono essere instabili';

  @override
  String get supportTheApp => 'Sostieni l’app';

  @override
  String get buyMeACoffee => 'Offrimi un caffè';

  @override
  String get leadDeveloper => 'Sviluppatore principale';

  @override
  String get addCloudStreamRepository => 'Aggiungi repository CloudStream';

  @override
  String get installCloudStreamSources => 'Installa sorgenti CloudStream';

  @override
  String get connectionsTvSubtitle => 'AniList, MyAnimeList, Simkl';

  @override
  String get profile => 'Profilo';

  @override
  String get profileLock => 'Blocco profilo';

  @override
  String get profileLockSubtitle =>
      'Chiedi un PIN prima di aprire questo profilo';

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
  String get changeProfile => 'Cambiare profilo?';

  @override
  String get chooseWhoIsWatching => 'Scegli chi sta guardando.';

  @override
  String get home => 'Inizio';

  @override
  String get myList => 'La mia lista';

  @override
  String get forYou => 'PER TE';

  @override
  String get browseTab => 'SFOGLIA';

  @override
  String get explore => 'Explore';

  @override
  String get menu => 'Menu';

  @override
  String get schedule => 'Calendario';

  @override
  String get scheduleExportIcs => 'Esporta calendario (.ics)';

  @override
  String get scheduleExportIcsBlocked =>
      'L\'esportazione del calendario non è disponibile per i profili Bambini, in modalità in incognito o prima del caricamento del profilo.';

  @override
  String get scheduleExportIcsEmpty => 'Niente in arrivo da esportare per ora.';

  @override
  String get scheduleExportIcsFailed =>
      'Esportazione del calendario non riuscita.';

  @override
  String get scheduleExportBlocked =>
      'L\'esportazione del calendario non è disponibile ora per proteggere la privacy di questo profilo.';

  @override
  String get scheduleExportEmpty =>
      'Nessun episodio seguito da esportare per ora.';

  @override
  String get pressBackAgainToExit => 'Premi di nuovo INDIETRO per uscire';

  @override
  String get pressBackAgainToExitTv => 'Premi di nuovo indietro per uscire';

  @override
  String get selectSource => 'Scegli sorgente';

  @override
  String get accentWallpaper => 'Sfondo';

  @override
  String get accentCoral => 'Corallo';

  @override
  String get accentBlue => 'Blu';

  @override
  String get accentViolet => 'Viola';

  @override
  String get accentEmerald => 'Smeraldo';

  @override
  String get accentAmber => 'Ambra';

  @override
  String get accentRose => 'Rosa';

  @override
  String get accentCyan => 'Ciano';

  @override
  String get accentCrimson => 'Cremisi';

  @override
  String get shaderOff => 'Nessuno';

  @override
  String get shaderOffDesc => 'Nessun miglioramento';

  @override
  String get shaderSharpen => 'Nitidezza';

  @override
  String get shaderSharpenDesc =>
      'Recupera i dettagli — meglio su sorgenti pulite';

  @override
  String get shaderDeblur => 'Riduci sfocatura';

  @override
  String get shaderDeblurDesc =>
      'Ripristino più morbido — per sorgenti sfocate / morbide';

  @override
  String get shaderDenoise => 'Riduci rumore';

  @override
  String get shaderDenoiseDesc => 'Pulisce il grano — per sorgenti compresse';

  @override
  String get shaderTierHigh => 'GPU di fascia alta';

  @override
  String get shaderTierHighDesc =>
      'Upscaler VL più pesanti + scaling HQ — serve una GPU potente';

  @override
  String get shaderTierMid => 'GPU di fascia media';

  @override
  String get shaderTierMidDesc =>
      'Upscaler leggeri + deband — fluido sulla maggior parte dei telefoni';

  @override
  String get playerInfoResolution => 'Risoluzione';

  @override
  String get playerInfoSource => 'Fonte';

  @override
  String get playerInfoQuality => 'Qualità';

  @override
  String get playerInfoVideoCodec => 'Codec video';

  @override
  String get playerInfoAudioCodec => 'Codec audio';

  @override
  String get playerInfoFrameRate => 'Frequenza fotogrammi';

  @override
  String get playerInfoVideoBitrate => 'Bitrate video';

  @override
  String get playerInfoBuffer => 'Respingente';

  @override
  String get playerInfoDroppedFrames => 'Frame persi';

  @override
  String get playerInfoDecoder => 'Decoder';

  @override
  String get playerInfoSpeed => 'Velocità';

  @override
  String get playerInfoAudioTrack => 'Traccia audio';

  @override
  String get playerInfoSubtitleTrack => 'Traccia sottotitoli';

  @override
  String get playerInfoAudioBoost => 'Boost audio';

  @override
  String get statusPlanToWatch => 'Da vedere';

  @override
  String get statusWatching => 'In visione';

  @override
  String get statusCompleted => 'Completato';

  @override
  String get statusPaused => 'In pausa';

  @override
  String get statusDropped => 'Droppato';

  @override
  String get statusPlanning => 'In programma';

  @override
  String get statusReading => 'In lettura';

  @override
  String get statusPlanToRead => 'Da leggere';

  @override
  String providerHavingAMoment(String name) {
    return '$name ha bisogno di un momento';
  }

  @override
  String get providerHavingAMomentBody =>
      'Al momento non risponde. Aspetta un attimo, o cambia provider di metadati nelle Impostazioni.';

  @override
  String sourceNotAnswering(String name) {
    return '$name non risponde';
  }

  @override
  String get sourceNotAnsweringBody =>
      'Potrebbe essere offline o bloccare le richieste. Riprova, o cambia fonte in alto.';

  @override
  String providerNeedsBreather(String name) {
    return '$name ha bisogno di respirare';
  }

  @override
  String providerNeedsBreatherBody(int seconds) {
    return 'Abbiamo chiesto un po\' troppo spesso. Riprova tra ${seconds}s.';
  }

  @override
  String get showingWhatWeHave =>
      'Forse è offline, o la tua rete lo blocca. Ecco quello che avevamo già.';

  @override
  String get titleLanguage => 'Lingua dei titoli';

  @override
  String get titleLanguageSubtitle =>
      'Come vengono mostrati i titoli di AniList';

  @override
  String get titleLanguageNative => 'Originale';

  @override
  String get homeRowsLayout => 'In modifica';

  @override
  String get homeRows => 'Personalizza Home';

  @override
  String get homeRowsSubtitle => 'Scegli cosa mostrare nella home';

  @override
  String get homeRowsFromYourLists => 'Dalle tue liste';

  @override
  String get homeRowsDiscover => 'Scopri';

  @override
  String get homeRowsHelp =>
      'Trascina per riordinare. Disattiva una riga per nasconderla.';

  @override
  String homeRowTrackerContinue(String tracker) {
    return 'Continua su $tracker';
  }

  @override
  String get trackerCaughtUp => 'Aggiornato';

  @override
  String get homeRowNewEpisodes => 'Nuovi episodi';

  @override
  String get modeStreaming => 'Streaming';

  @override
  String get modeManga => 'Manga';

  @override
  String get modeNovel => 'Romanzo';

  @override
  String get relativeToday => 'Oggi';

  @override
  String get relativeYesterday => 'Ieri';

  @override
  String relativeDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count giorni fa',
      one: '$count giorno fa',
    );
    return '$_temp0';
  }

  @override
  String relativeWeeksAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count settimane fa',
      one: '$count settimana fa',
    );
    return '$_temp0';
  }

  @override
  String relativeMonthsAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count mesi fa',
      one: '$count mese fa',
    );
    return '$_temp0';
  }

  @override
  String relativeYearsAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count anni fa',
      one: '$count anno fa',
    );
    return '$_temp0';
  }

  @override
  String get bootErrorTitle => 'Hutatsu non ha finito di avviarsi';

  @override
  String get bootErrorBody =>
      'Qualcosa di salvato su questo dispositivo impedisce l’apertura. Non è andato perso niente — il tuo account e tutto ciò che è sul cloud sono al sicuro.';

  @override
  String get resetAppData => 'Reimposta i dati dell’app';

  @override
  String get resetAppDataTitle => 'Reimpostare i dati dell’app?';

  @override
  String get resetAppDataBody =>
      'Questo cancella ciò che Hutatsu ha salvato su questo dispositivo così può ripartire da zero.\n\nIl tuo account e tutto ciò che è sul cloud non vengono toccati — accedi di nuovo e la libreria torna.';

  @override
  String get resetAppDataDone => 'Chiudi Hutatsu del tutto e riaprilo.';

  @override
  String get detailsCopied => 'Dettagli copiati — inviaceli';

  @override
  String get copyDetails => 'Copia dettagli';

  @override
  String get goodToHaveYouHere => 'Bello averti qui.';

  @override
  String get onboardingIntro =>
      'Anime, manga e romanzi — tutto in un’app, come vuoi tu.';

  @override
  String get youChooseWhatsInside => 'Scegli tu cosa c’è dentro';

  @override
  String get addTheSourcesYouWant =>
      'Aggiungi le sorgenti che vuoi — ecco come.';

  @override
  String get openProviders => 'Apri i provider';

  @override
  String get pickStreamingMangaOrNovels => 'Scegli streaming, manga o romanzi';

  @override
  String get pasteInARepositoryLink => 'Incolla il link di un repository';

  @override
  String get browseAndGrab => 'Sfoglia e prendi quel che ti piace';

  @override
  String get readyWhenYouAre => 'Quando vuoi.';

  @override
  String get addSourcesNow => 'Aggiungi sorgenti ora';

  @override
  String get illDoItLater => 'Lo faccio dopo';

  @override
  String get howToUseTheApp => 'Come usare l’app';

  @override
  String get aFewTapsToAnything => 'Pochi tocchi e sei arrivato.';

  @override
  String get findSomething => 'Trova qualcosa';

  @override
  String get watchIt => 'Guardalo';

  @override
  String get ifItWontLoad => 'Se non si carica';

  @override
  String get saveForOffline => 'Salva per l’offline';

  @override
  String get commonQuestions => 'Domande frequenti';

  @override
  String get noCommunityContributorsYet =>
      'Nessun collaboratore della community ancora.';

  @override
  String get paged => 'A pagine';

  @override
  String get vertical => 'Verticale';

  @override
  String get tapZonesReset => 'Zone tap reimpostate';

  @override
  String get noUPIAppFoundUPIIDCopiedPasteItInYourUPIApp =>
      'Nessuna app UPI — ID UPI copiato, incollalo nella tua app UPI';

  @override
  String get donateWithPayPal => 'Dona con PayPal';

  @override
  String get payViaUPI => 'Paga con UPI';

  @override
  String get copyUPIID => 'Copia ID UPI';

  @override
  String get readingMode => 'Modalità di lettura';

  @override
  String get fit => 'Adatta';

  @override
  String get paperPageTurn => 'Paper turn (single-page only)';

  @override
  String get background => 'Sfondo';

  @override
  String get colourFilter => 'Filtro colore';

  @override
  String get orientationLock => 'Blocco orientamento';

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
  String get doublePageLandscape => 'Doppia pagina (orizzontale)';

  @override
  String get pairFacingPagesInALandscapeSpread =>
      'Accoppia le pagine affiancate in una doppia pagina orizzontale';

  @override
  String get cropBorders => 'Ritaglia i bordi';

  @override
  String get trimNearUniformEdgeMarginsFromAPage =>
      'Taglia i margini quasi uniformi di una pagina';

  @override
  String get preloadPages => 'Precarica pagine';

  @override
  String get showPageNumber => 'Show page number';

  @override
  String get keepScreenOn => 'Tieni lo schermo acceso';

  @override
  String get readerFullscreen => 'Fullscreen';

  @override
  String get tapZones => 'Zone tap';

  @override
  String get whatTappingEachPartOfThePageDoes =>
      'Cosa fa un tap su ogni parte della pagina';

  @override
  String get font => 'Carattere';

  @override
  String get addFont => 'Aggiungi carattere';

  @override
  String get couldntAddFont => 'Impossibile aggiungere quel carattere';

  @override
  String get theme => 'Tema';

  @override
  String get fontSize => 'Dimensione carattere';

  @override
  String get lineHeight => 'Interlinea';

  @override
  String get margin => 'Margine';

  @override
  String get justifyText => 'Giustifica il testo';

  @override
  String get textDirection => 'Direzione del testo';

  @override
  String get paragraphSpacing => 'Spaziatura paragrafi';

  @override
  String get paginated => 'Paginato';

  @override
  String get bookStylePagesInsteadOfAContinuousScroll =>
      'Pagine da libro invece di uno scroll continuo';

  @override
  String get enableNSFWSources => 'Attivare le sorgenti NSFW?';

  @override
  String get showNSFWAniyomiSources => 'Mostrare le sorgenti NSFW Aniyomi?';

  @override
  String get incognitoMode => 'Modalità incognito';

  @override
  String get pauseHistoryTrackingDiscordPresence =>
      'Mette in pausa cronologia, tracking e Discord';

  @override
  String get enableNSFWSources2 => 'Attiva sorgenti NSFW';

  @override
  String get showSourcesMarked18 => 'Mostra sorgenti contrassegnate 18+';

  @override
  String get showNSFWSources => 'Mostra sorgenti NSFW';

  @override
  String get adultAniyomiExtensions => 'Estensioni Aniyomi per adulti';

  @override
  String get opensubtitlesAPIKey => 'Chiave API OpenSubtitles';

  @override
  String get pasteYourKey => 'Incolla la chiave';

  @override
  String get createAFreeKeyAtOpensubtitlesComConsumers =>
      'Crea una chiave gratis su opensubtitles.com → Consumers.';

  @override
  String get shaderDownloadFailedCheckNetwork =>
      'Download dello shader non riuscito — controlla la rete';

  @override
  String get anime4kEnhancement => 'Miglioramento Anime4K';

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
  String get anime4kGPUTier => 'Fascia GPU Anime4K';

  @override
  String get cacheCleared => 'Cache svuotata';

  @override
  String get videoBufferSize => 'Dimensione buffer video';

  @override
  String get videoBufferLength => 'Lunghezza buffer video';

  @override
  String get playerInfoOverlay => 'Overlay info del player';

  @override
  String get defaultQuality => 'Qualità predefinita';

  @override
  String get videoDecoder => 'Decoder video';

  @override
  String get videoRenderer => 'Renderer video';

  @override
  String get defaultAudio => 'Audio predefinito';

  @override
  String get defaultSpeed => 'Velocità predefinita';

  @override
  String get doubleTapSkip => 'Doppio tap per saltare';

  @override
  String get closeConfirmation => 'Conferma chiusura';

  @override
  String get megaskipDuration => 'Durata MegaSkip';

  @override
  String get defaultPlayer => 'Player predefinito';

  @override
  String get defaultAudioAnimeSubDub => 'Audio predefinito (anime sub/dub)';

  @override
  String get builtIn => 'Integrato';

  @override
  String get playerControls => 'Controlli del player';

  @override
  String get reorderOrHideTheButtonsOnThePlayerBar =>
      'Riordina o nascondi i pulsanti sulla barra del player';

  @override
  String get resumePlayback => 'Riprendi la riproduzione';

  @override
  String get continueFromWhereYouLeftOff => 'Continua da dove avevi lasciato';

  @override
  String get askBeforeJumping => 'Chiedi prima di saltare';

  @override
  String get autoAddToMyList => 'Aggiungi auto a La mia lista';

  @override
  String get addATitleToMyListWhenYouStartWatchingIt =>
      'Aggiunge un titolo a La mia lista quando inizi a guardarlo';

  @override
  String get autoTrack => 'Tracking auto';

  @override
  String get confirm => 'conferma';

  @override
  String get autoplayNextEpisode => 'Autoplay episodio successivo';

  @override
  String get autoSkipFillerEpisodes => 'Salta in auto i filler';

  @override
  String get autoplayTrailer => 'Trailer in auto';

  @override
  String get playATitleSTrailerOnItsDetailPage =>
      'Riproduce il trailer di un titolo nella sua scheda';

  @override
  String get playTrailersInHD => 'Riproduci i trailer in HD';

  @override
  String get skipIntroButton => 'Pulsante salta intro';

  @override
  String get showSkipOpeningEndingOnAnimeWhenDetected =>
      'Mostra Salta opening/ending sull’anime (se rilevato)';

  @override
  String get autoSkipOpening => 'Salta in auto l’opening';

  @override
  String get jumpPastTheOPOnItsOwnNoTap => 'Salta l’OP da solo, senza tap';

  @override
  String get autoSkipRecap => 'Salta in auto il recap';

  @override
  String get jumpPastThePreviouslyOnRecapNoTap =>
      'Salta il recap «precedentemente» da solo, senza tap';

  @override
  String get autoSkipEnding => 'Salta in auto l’ending';

  @override
  String get jumpPastTheEDOnItsOwnNoTap => 'Salta l’ED da solo, senza tap';

  @override
  String get megaskipButton => 'Pulsante MegaSkip';

  @override
  String get aJumpForwardButtonInThePlayerAnyVideo =>
      'Un pulsante per saltare avanti nel player (qualsiasi video)';

  @override
  String get seekButton => 'Mostra i pulsanti di avanzamento video';

  @override
  String get seekButtonDescription =>
      'Mostra i pulsanti avanti e indietro nel player';

  @override
  String get seekButtonDuration => 'Durata avanzamento';

  @override
  String get selectSeekButtonDurationDescription =>
      'Scegli la durata di avanzamento per questi pulsanti';

  @override
  String get nativeTVPlayer => 'Player TV nativo';

  @override
  String get tvDecoderMode => 'TV decoder priority';

  @override
  String get tvDecoderHardwareOnly => 'Hardware only';

  @override
  String get tvDecoderHardwareFirst => 'Hardware first (software fallback)';

  @override
  String get tvDecoderSoftwareFirst => 'Software first (hardware fallback)';

  @override
  String get softwareAudioDolbyDTS => 'Audio software (Dolby/DTS)';

  @override
  String get seekPreviewOnline => 'Anteprima avanzamento (online)';

  @override
  String get thumbnailsWhileScrubbingStreamsCostsExtraData =>
      'Miniature mentre scorri gli stream — consuma più dati';

  @override
  String get inAppMiniPlayer => 'In-app mini-player';

  @override
  String get inAppMiniPlayerSubtitle =>
      'Keep watching while browsing Hutatsu. Pinch to resize.';

  @override
  String get autoPictureInPicture => 'Picture-in-picture auto';

  @override
  String get shrinkToAFloatingWindowWhenYouLeaveTheApp =>
      'Si riduce a una finestra fluttuante quando esci dall’app';

  @override
  String get showQualityLabel => 'Mostra etichetta qualità';

  @override
  String get plainQualityTextEG1080pOnTheTopBarRight =>
      'Testo qualità semplice (es. 1080p) in alto a destra';

  @override
  String get gestureControls => 'Controlli a gesti';

  @override
  String get swipeLeftForBrightnessRightForVolume =>
      'Scorri a sinistra per la luminosità, a destra per il volume';

  @override
  String get swipeToSeek => 'Scorri per avanzare';

  @override
  String get dragLeftOrRightAcrossTheVideoToScrub =>
      'Trascina a sinistra o a destra sul video per scrubbare';

  @override
  String get holdFor2Speed => 'Tieni premuto per 2×';

  @override
  String get longPressTheVideoToPlayAt2WhileHeld =>
      'Tieni premuto il video per riprodurre a 2× finché lo tieni';

  @override
  String get clearImageVideoCache => 'Svuota cache immagini e video';

  @override
  String get styledSubtitlesLibass => 'Sottotitoli stilizzati (libass)';

  @override
  String get subtitleStyle => 'Stile sottotitoli';

  @override
  String get requiredForOnlineSubtitleSearch =>
      'Richiesto per la ricerca sottotitoli online';

  @override
  String get subtitleLanguage => 'Lingua sottotitoli';

  @override
  String get autoDownloadSubtitles => 'Scarica sottotitoli in auto';

  @override
  String get whenTheSourceHasNoSubtitleInYourLanguage =>
      'Quando la sorgente non ha sottotitoli nella tua lingua';

  @override
  String get autoTranslateSubtitles => 'Traduci sottotitoli in auto';

  @override
  String get translateToYourLanguageOnPlayWhenTheSourceHasNone =>
      'Traduce nella tua lingua in riproduzione (se la sorgente non ne ha)';

  @override
  String get translateSubtitlesTo => 'Traduci sottotitoli in';

  @override
  String get pickALanguage => 'Scegli una lingua';

  @override
  String get customColour => 'Colore personalizzato';

  @override
  String get materialYou => 'Materiale Tu';

  @override
  String get coloursFromYourWallpaper => 'Colori dal tuo sfondo';

  @override
  String get pureBlackBackground => 'Sfondo nero puro';

  @override
  String get trueBlackForOLED => 'Nero vero per OLED';

  @override
  String get posterBadges => 'Badge sui poster';

  @override
  String get qualityAndSubDubBadges => 'Badge qualità e Sub/Dub';

  @override
  String get animateLists => 'Anima le liste';

  @override
  String get cardsFadeInAsYouScroll => 'Le card appaiono mentre scorri';

  @override
  String get animationStyle => 'Stile di animazione';

  @override
  String get turnOffMaterialYouToPickAColourYourself =>
      'Disattiva Material You per scegliere un colore tu';

  @override
  String get removableDrive => 'Unità rimovibile';

  @override
  String get chooseFolder => 'Scegli cartella…';

  @override
  String get resetToDefault => 'Ripristina predefinito';

  @override
  String get connected => 'Connesso';

  @override
  String get imageCacheCleared => 'Cache immagini svuotata';

  @override
  String get providerCacheCleared => 'Cache provider svuotata';

  @override
  String get clearImageCache => 'Svuota cache immagini';

  @override
  String get clearProviderCache => 'Svuota cache provider';

  @override
  String get showTitleE2 => 'Titolo della serie · E2';

  @override
  String get pinned => 'Fissato';

  @override
  String get exoplayerSpikeDev => 'Spike ExoPlayer (dev)';

  @override
  String get sp0TestSurfaceViewPlaybackSmoothness =>
      'SP0 — testa la fluidità di SurfaceView';

  @override
  String get pasteDiscordToken => 'Incolla token Discord';

  @override
  String get yourDiscordUserToken => 'Il tuo token utente Discord';

  @override
  String get pasteToken => 'Incolla token';

  @override
  String get useMobileDataForTorrents => 'Usa i dati mobili per i torrent';

  @override
  String get discordConnected => 'Discord connesso';

  @override
  String get disconnectDiscord => 'Disconnettere Discord?';

  @override
  String get notConfigured => 'Non configurato';

  @override
  String get aDiscordApplicationIDMustBeSetInTheBuildFirst =>
      'Un Discord Application ID deve essere impostato nel build prima.';

  @override
  String get richPresence => 'Presenza ricca';

  @override
  String get showWhatYouReWatchingOnYourProfile =>
      'Mostra cosa stai guardando sul tuo profilo';

  @override
  String get signInToLinkYourAccount => 'Accedi per collegare il tuo account';

  @override
  String get autoSync => 'Sync auto';

  @override
  String
  get disconnectingHereOnlySignsThisTrackerOutOnTheTVYourPhoneStaysConnected =>
      'Disconnettere qui esce da questo tracker solo sulla TV — il telefono resta connesso.';

  @override
  String get continueWatching => 'Continua a guardare';

  @override
  String get continueReading => 'Continua a leggere';

  @override
  String get seeAll => 'Vedi tutto';

  @override
  String get libraryLabel => 'Libreria';

  @override
  String get sortBy => 'Ordina per';

  @override
  String get newEpisodeBadges => 'New episode badges';

  @override
  String get comingSoonShort => 'Soon';

  @override
  String get newCategory => 'Nuova categoria';

  @override
  String get personaGym => 'Persona, Palestra, …';

  @override
  String get deleteCategory => 'Elimina categoria';

  @override
  String get yourTitlesStayOnlyTheLabelGoes =>
      'I titoli restano — se ne va solo l’etichetta';

  @override
  String get renameCategory => 'Rinomina categoria';

  @override
  String get manageTrackers => 'Gestisci i tracker';

  @override
  String get trackers => 'Tracciatori';

  @override
  String get showLabel => 'Serie';

  @override
  String get couldnTLoadPullToRefresh =>
      'Caricamento non riuscito — tira per aggiornare';

  @override
  String get noTitlesInThisList => 'Nessun titolo in questa lista';

  @override
  String get signInToBuildYourList => 'Accedi per creare la tua lista';

  @override
  String get signInToBuildYourListDesc =>
      'Save and track your favourite anime, manga, and novels.';

  @override
  String get titlesYouAddAppearHere => 'I titoli che aggiungi compaiono qui';

  @override
  String get couldnTLoadTryAgainFromSettings =>
      'Caricamento non riuscito — riprova da Impostazioni';

  @override
  String get search2 => 'Cerca…';

  @override
  String get voiceSearch => 'Ricerca vocale';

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
  String get allSources => 'Tutte le sorgenti';

  @override
  String get currentSource => 'Sorgente attuale';

  @override
  String get searchFailedTryAgain => 'Ricerca non riuscita — riprova';

  @override
  String get searchForSomethingToWatch => 'Cerca qualcosa da guardare';

  @override
  String get recentSearches => 'Ricerche recenti';

  @override
  String get clearSearchHistory => 'Cancella cronologia di ricerca';

  @override
  String get checkTheSpellingOrTryADifferentTitle =>
      'Controlla l’ortografia o prova un altro titolo.';

  @override
  String get browseSources => 'Sfoglia le sorgenti';

  @override
  String get thisSourceHasNoFilters => 'Questa sorgente non ha filtri';

  @override
  String get searchIn => 'Cerca in';

  @override
  String get filters => 'Filtri';

  @override
  String get sourceFilters => 'Filtri della sorgente';

  @override
  String get clearFilters => 'Cancella filtri';

  @override
  String get topPicks => 'In evidenza';

  @override
  String get anime => 'Anime';

  @override
  String get moviesSeries => 'Film e serie';

  @override
  String get noSourcesInstalled => 'Nessuna sorgente installata';

  @override
  String get fromYourResults => '· dai tuoi risultati';

  @override
  String get any => 'Qualsiasi';

  @override
  String get someSourcesDonTProvideGenres =>
      'alcune sorgenti non forniscono i generi';

  @override
  String get searchInSources => 'Cerca nelle sorgenti';

  @override
  String get turnAllOff => 'Spegni tutte';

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
  String get extensionsUpdated => 'Estensioni aggiornate';

  @override
  String get incognito => 'Incognito';

  @override
  String get reconnectToSync => 'Riconnettiti per sincronizzare';

  @override
  String get yourSessionExpiredTapToSignInAndSyncYourLibrary =>
      'La sessione è scaduta — tocca per accedere e sincronizzare la libreria.';

  @override
  String get solveCloudflare => 'Risolvi Cloudflare';

  @override
  String get switchSource => 'Cambia sorgente';

  @override
  String get moviesTV => 'Film e TV';

  @override
  String get couldnTLoadComingSoonPullToRefresh =>
      'Impossibile caricare in arrivo — tira per aggiornare.';

  @override
  String get streamURL => 'URL dello stream';

  @override
  String get exoplayerSurfaceViewSpikeSP0 =>
      'Spike ExoPlayer SurfaceView (SP0)';

  @override
  String get episodes => 'Episodi';

  @override
  String get season => 'Stagione';

  @override
  String get jumpToEpisode => 'Vai all’episodio…';

  @override
  String get preferredLanguage => 'Lingua preferita…';

  @override
  String get searchOnline => 'Cerca online…';

  @override
  String get onlineSubtitles => 'Sottotitoli online';

  @override
  String get audioSubs => 'Audio e sub';

  @override
  String get nextEpisode => 'Episodio successivo';

  @override
  String get colour => 'Colore';

  @override
  String get snapshot => 'Istantanea';

  @override
  String get sleepTimer => 'Timer di spegnimento';

  @override
  String get pictureInPicture => 'Immagine nell’immagine';

  @override
  String get switchPlayer => 'Switch Player';

  @override
  String get cast => 'Trasmetti';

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
  String get playbackStats => 'Statistiche di riproduzione';

  @override
  String get sleepTimerOn => 'Timer acceso';

  @override
  String get lockControls => 'Blocca i controlli';

  @override
  String get chat => 'Chiacchierata';

  @override
  String get previousEpisode => 'Episodio precedente';

  @override
  String get nextEpisode2 => 'Episodio successivo';

  @override
  String get translated => 'Tradotto';

  @override
  String get thisSourceCanTBeCastTryAnotherSource =>
      'Questa sorgente non si può trasmettere — prova un’altra sorgente.';

  @override
  String get rewind10Seconds => 'Indietro di 10 secondi';

  @override
  String get forward10Seconds => 'Avanti di 10 secondi';

  @override
  String get stopCasting => 'Interrompi la trasmissione';

  @override
  String get usingTheBuiltInPlayerForThisSource =>
      'Player integrato per questa sorgente.';

  @override
  String get closeVideo => 'Chiudere il video?';

  @override
  String get areYouSureYouWantToCloseTheVideo =>
      'Sei sicuro di voler chiudere il video?';

  @override
  String get downloadInSettings => 'Scarica in Impostazioni';

  @override
  String get getTheAnime4KShaders06MBThenTurnItOn =>
      'Scarica gli shader Anime4K (~0,6 MB), poi attivalo';

  @override
  String get gpuTIER => 'LIVELLO GPU';

  @override
  String get endOfEpisode => 'Fine dell’episodio';

  @override
  String get closeAppWhenTimerEnds => 'Chiudi l’app allo scadere del timer';

  @override
  String get exitTheAppToSaveBattery =>
      'Esci dall’app per risparmiare batteria';

  @override
  String get playNow => 'Riproduci ora';

  @override
  String get skipRecap => 'Salta recap';

  @override
  String get unlockControls => 'Sblocca i controlli';

  @override
  String get tapToUnlock => 'Tocca per sbloccare';

  @override
  String get subtitleDelay => 'Ritardo sottotitoli';

  @override
  String get audioDelay => 'Ritardo audio';

  @override
  String get androidPlayer => 'Android Player';

  @override
  String get androidPlayerUnavailable => 'Android Player could not start';

  @override
  String get audioNormalization => 'Normalizzazione audio';

  @override
  String get searchSubtitlesOnline => 'Cerca sottotitoli online';

  @override
  String get loadFromFile => 'Carica da file…';

  @override
  String get translateSubtitles => 'Traduci sottotitoli…';

  @override
  String get language => 'Lingua:';

  @override
  String get movieOrShowTitle => 'Titolo del film o della serie';

  @override
  String get theQuickBrownFox => 'Ma la volpe col suo balzo';

  @override
  String get seekBar => 'Barra di avanzamento';

  @override
  String get autoScrollSettings => 'Impostazioni auto-scroll';

  @override
  String get autoScroll => 'Scorrimento auto';

  @override
  String get touchThePageToPauseItPicksUpAgainWhenYouLetGo =>
      'Tocca la pagina per mettere in pausa — riprende quando lasci.';

  @override
  String get floatingButton => 'Pulsante fluttuante';

  @override
  String get nextChapter => 'Capitolo successivo';

  @override
  String get orKeepPulling => 'oppure continua a tirare';

  @override
  String get thatSTheLastChapter => 'Questo è l’ultimo capitolo.';

  @override
  String get readerSettings => 'Impostazioni del lettore';

  @override
  String get noOtherChaptersLoadedYet =>
      'Nessun altro capitolo caricato ancora';

  @override
  String get chapters => 'Capitoli';

  @override
  String get direction => 'Direzione';

  @override
  String get autoWebtoonMode => 'Modalità webtoon auto';

  @override
  String get pullToChangeChapter => 'Tira per cambiare capitolo';

  @override
  String get volumeKeysTurnPages => 'I tasti volume voltano pagina';

  @override
  String get invertVolumeKeys => 'Inverti i tasti volume';

  @override
  String get brightness => 'Luminosità';

  @override
  String get previousChapter => 'Capitolo precedente';

  @override
  String get thisTitle => 'Questo titolo';

  @override
  String get nextChapter2 => 'Capitolo successivo →';

  @override
  String get textSize => 'Dimensione testo';

  @override
  String get appliesStraightAway => 'Si applica subito';

  @override
  String get left => 'Sinistra';

  @override
  String get justify => 'Giustificato';

  @override
  String get ltr => 'LTR';

  @override
  String get rtl => 'RTL';

  @override
  String get letterSpacing => 'Spaziatura lettere';

  @override
  String get wordSpacing => 'Spaziatura parole';

  @override
  String get alignment => 'Allineamento';

  @override
  String get a => 'UN ';

  @override
  String get searchEpisodes => 'Cerca episodi';

  @override
  String get titleOrEpisodeNumber => 'Titolo o numero di episodio';

  @override
  String get failedToLoadThisTitle => 'Impossibile caricare questo titolo';

  @override
  String get offlineTitle => 'Sei offline';

  @override
  String get offlineBody => 'Check your connection and try again.';

  @override
  String get backOnline => 'Back online';

  @override
  String get noInternet => 'No internet connection';

  @override
  String get changeStatus => 'Cambia stato';

  @override
  String get tracking => 'Monitoraggio';

  @override
  String get noEpisodesAvailableFromThisSource =>
      'Nessun episodio disponibile da questa sorgente';

  @override
  String get episodesNotYetAired => 'Episodes not yet aired — check back later';

  @override
  String get noEpisodesMatchYourSearch =>
      'Nessun episodio corrisponde alla tua ricerca';

  @override
  String get everyChapterIsAlreadyDownloaded => 'Ogni capitolo è già scaricato';

  @override
  String get downloadChapters => 'Scarica capitoli';

  @override
  String get thisWillTakeAWhileAndUseALotOfStorage =>
      'Ci vorrà un po’ e userà tanto spazio';

  @override
  String get findEpisode => 'Trova episodio';

  @override
  String get findChapter => 'Find chapter';

  @override
  String get refreshChapters => 'Aggiorna capitoli';

  @override
  String get refreshEpisodes => 'Aggiorna gli episodi';

  @override
  String get reverseList => 'Inverti elenco';

  @override
  String get seasons => 'Stagioni';

  @override
  String get goToEpisode => 'Vai all’episodio';

  @override
  String get episodeNumber => 'Numero di episodio';

  @override
  String get cancelDownload => 'Annulla download';

  @override
  String get downloaded => 'Scaricato';

  @override
  String get downloadChapter => 'Scarica capitolo';

  @override
  String get deleteDownload => 'Elimina download';

  @override
  String get resumeDownload => 'Riprendi download';

  @override
  String get status => 'Stato';

  @override
  String get year => 'Anno';

  @override
  String get studio => 'Studio';

  @override
  String get genres => 'Generi';

  @override
  String get synopsis => 'Sinossi';

  @override
  String get readMore => 'Leggi di più';

  @override
  String get downloadChooseServer => 'Scarica · scegli server';

  @override
  String get noDownloadSourcesFound => 'Nessuna sorgente di download trovata';

  @override
  String get audio => 'Audio';

  @override
  String get noEpisodesMatch => 'Nessun episodio corrisponde';

  @override
  String get selectEpisodes => 'Seleziona episodi';

  @override
  String get startFrom => 'Inizia da';

  @override
  String get jumpToEpisode2 => 'Vai all’episodio';

  @override
  String get downloadEpisodes => 'Scarica episodi';

  @override
  String get noEpisodes => 'Nessun episodio';

  @override
  String get dub2 => 'doppiaggio';

  @override
  String get autoBestAvailable => 'Auto · la migliore disponibile';

  @override
  String get linksReloaded => 'Link ricaricati';

  @override
  String get noSourcesFoundForThisEpisode =>
      'Nessuna sorgente trovata per questo episodio';

  @override
  String get starring => 'Con';

  @override
  String get creators => 'Autori';

  @override
  String get notify => 'Avvisa';

  @override
  String get stopAlerts => 'Ferma avvisi';

  @override
  String get trackedEditStatusScoreProgress =>
      'In tracking — modifica stato, voto e progresso';

  @override
  String get openSourceSite => 'Apri il sito della sorgente';

  @override
  String get signInToSource => 'Sign in';

  @override
  String get welcomeBack => 'Bentornato';

  @override
  String get signInToSyncYourListAcrossDevices =>
      'Accedi per sincronizzare la lista tra i dispositivi.';

  @override
  String get logIn => 'Accedi';

  @override
  String get passwordMustBeAtLeast8Characters =>
      'La password deve avere almeno 8 caratteri';

  @override
  String get createAccount => 'Crea account';

  @override
  String get saveYourListAndContinueWatchingAnywhere =>
      'Salva la lista e continua a guardare ovunque.';

  @override
  String get notSignedIn => 'Non connesso';

  @override
  String get noAccountConnected => 'Nessun account collegato';

  @override
  String get haveTheApp => 'Hai l’app?';

  @override
  String get noApp => 'Niente app?';

  @override
  String get resetPassword => 'Reimposta password';

  @override
  String get youExampleCom => 'tu@esempio.com';

  @override
  String get sendLink => 'Invia link';

  @override
  String get email => 'E-mail';

  @override
  String get password => 'Parola d\'ordine';

  @override
  String get forgotPassword => 'Password dimenticata?';

  @override
  String get name => 'NOME';

  @override
  String get password8Characters => 'Password (8+ caratteri)';

  @override
  String get editName => 'Modifica nome';

  @override
  String get yourName => 'Il tuo nome';

  @override
  String get couldnTUpdateYourName => 'Impossibile aggiornare il nome';

  @override
  String get pairATV => 'Associa una TV';

  @override
  String get addPhoto => 'Aggiungi foto';

  @override
  String get backUpBeforeLoggingOut => 'Fare un backup prima di uscire?';

  @override
  String get logOutAnyway => 'Esci comunque';

  @override
  String get reconnect => 'Riconnetti';

  @override
  String get signInWithYourPhone => 'Accedi con il telefono';

  @override
  String get signingIn => 'Accesso…';

  @override
  String get getANewCode => 'Ottieni un nuovo codice';

  @override
  String get sendTrackers => 'Invia tracker';

  @override
  String get chooseTrackersToSend => 'Scegli i tracker da inviare';

  @override
  String get sendToTV => 'Invia alla TV';

  @override
  String get signInToYourAccountFirstNthenPairYourTV =>
      'Accedi prima al tuo account,\\npoi associa la TV.';

  @override
  String get enterTheCodeFromYourTV => 'Inserisci il codice della TV';

  @override
  String get abcd2345 => 'ABCD 2345';

  @override
  String get thisTVWillSignIntoYourAccountYouCanSignItOutLater =>
      'Questa TV accederà al tuo account. Potrai disconnetterla dopo.';

  @override
  String get alsoSendYourTrackersAniListMyAnimeListSimkl =>
      'Invia anche i tuoi tracker (AniList, MyAnimeList, Simkl)';

  @override
  String get yourTVIsSignedIn => 'La tua TV è connessa';

  @override
  String get itShouldSwitchToYourAccountInAMoment =>
      'Dovrebbe passare al tuo account tra un attimo.';

  @override
  String get backedUpToCloud => 'Backup sul cloud';

  @override
  String get couldnTSaveTheBackupFileStoragePermissionMayBeNeeded =>
      'Impossibile salvare il file di backup — potrebbe servire il permesso di archiviazione.';

  @override
  String get noCloudBackupFound => 'Nessun backup cloud trovato';

  @override
  String get thatFileIsnTAValidBackup => 'Quel file non è un backup valido.';

  @override
  String get pickABackup => 'Scegli un backup';

  @override
  String get couldnTReadThatBackupFile =>
      'Impossibile leggere quel file di backup.';

  @override
  String get restoreComplete => 'Ripristino completato';

  @override
  String get saveToAFile => 'Salva su file';

  @override
  String get saveABackupFileToYourDownloadsFolder =>
      'Salva un file di backup nella cartella Download';

  @override
  String get backUpToCloud => 'Backup sul cloud';

  @override
  String get saveACopyToYourAccountNeedsSignIn =>
      'Salva una copia sul tuo account · serve l’accesso';

  @override
  String get restoreFromAFile => 'Ripristina da file';

  @override
  String get pickABackupFileYouSavedEarlier =>
      'Scegli un file di backup che hai salvato prima';

  @override
  String get restoreFromCloud => 'Ripristina dal cloud';

  @override
  String get bringBackYourLatestCloudBackup => 'Riporta l’ultimo backup cloud';

  @override
  String get episodesYouDownloadAppearHere =>
      'Gli episodi che scarichi compaiono qui';

  @override
  String get deleteAllEpisodes => 'Elimina tutti gli episodi';

  @override
  String get deleteAllDownloads => 'Eliminare tutti i download?';

  @override
  String get deleteAll => 'Elimina tutto';

  @override
  String get changeDownloadFolder => 'Cambia cartella di download';

  @override
  String get savingTo => 'Salvataggio in';

  @override
  String get needsAFileManagerAppOnTheTV =>
      'Serve un’app file manager sulla TV';

  @override
  String get downloadLocation => 'Posizione dei download';

  @override
  String get novelChaptersYouDownloadAppearHere =>
      'I capitoli di romanzo che scarichi compaiono qui';

  @override
  String get stopDownloading => 'Interrompere il download?';

  @override
  String get keepGoing => 'Continua';

  @override
  String get stopAll => 'Ferma tutto';

  @override
  String get searchDownloads => 'Cerca nei download';

  @override
  String get deleteAllChapters => 'Elimina tutti i capitoli';

  @override
  String get deleteAllChapters2 => 'Eliminare tutti i capitoli?';

  @override
  String get chapter => 'Capitolo';

  @override
  String get downloadSettings => 'Impostazioni download';

  @override
  String get parallelDownloads => 'Download in parallelo';

  @override
  String get connectionsPerDownload => 'Connessioni per download';

  @override
  String get novels => 'Romanzi';

  @override
  String get noDownloadsMatchYourSearch =>
      'Nessun download corrisponde alla tua ricerca';

  @override
  String get collapseAll => 'Comprimi tutto';

  @override
  String get requestedControl => 'Controllo richiesto';

  @override
  String get noParticipantsYet => 'Nessun partecipante ancora';

  @override
  String get guest => 'Ospite';

  @override
  String get wantsControl => 'Vuole il controllo';

  @override
  String get giveControl => 'Dai il controllo';

  @override
  String get hostControlsPlayback => 'L’host controlla la riproduzione';

  @override
  String get requestControl => 'Chiedi il controllo';

  @override
  String get inviteCopied => 'Invito copiato';

  @override
  String get roomChat => 'Chat della stanza';

  @override
  String get noMessagesYet => 'Nessun messaggio ancora';

  @override
  String get message => 'Messaggio…';

  @override
  String get invite => 'Invita';

  @override
  String get watchTogether => 'Guardiamo insieme';

  @override
  String get createARoom => 'Crea una stanza';

  @override
  String get joinWithACode => 'Entra con un codice';

  @override
  String get roomNotFound => 'Stanza non trovata';

  @override
  String get enterRoomCode => 'Inserisci il codice stanza';

  @override
  String get eGABC234 => 'es. ABC234';

  @override
  String get hostIsChoosing => 'L’host sta scegliendo…';

  @override
  String get youLlStartWatchingAutomaticallyWhenTheHostPlaysSomething =>
      'Inizierai a guardare in automatico quando l’host avvia qualcosa.';

  @override
  String get participants => 'Partecipanti';

  @override
  String get signInToUseWatchParty => 'Accedi per usare Guardiamo insieme';

  @override
  String get youReAlreadyInAParty => 'Sei già in una stanza';

  @override
  String get watchTogether2 => 'Guardiamo insieme';

  @override
  String get createAPartyAndInviteFriendsOrJoinAnExistingOneWithACode =>
      'Crea una stanza e invita gli amici, oppure entra in una esistente con un codice.';

  @override
  String get aniyomiIsnTAvailableOnThisDevice =>
      'Aniyomi non è disponibile su questo dispositivo.';

  @override
  String get installed => 'Installato';

  @override
  String get repositories => 'Repository';

  @override
  String get languages => 'Lingue';

  @override
  String get addAniyomiRepo => 'Aggiungi repo Aniyomi';

  @override
  String get noAniyomiSourcesInstalled =>
      'Nessuna sorgente Aniyomi installata.';

  @override
  String get removeRepo => 'Rimuovere il repo?';

  @override
  String get noAniyomiReposAddedYetNPressAddAniyomiRepoToAddOne =>
      'Nessun repo Aniyomi aggiunto ancora.\\nPremi «Aggiungi repo Aniyomi» per aggiungerne uno.';

  @override
  String get addRepository => 'Aggiungi repository';

  @override
  String get searchNovelSources => 'Cerca sorgenti di romanzi';

  @override
  String get noSourcesInstalledYet => 'Nessuna sorgente installata ancora.';

  @override
  String get addNovelRepo => 'Aggiungi repo romanzi';

  @override
  String get removeRepository => 'Rimuovi repository';

  @override
  String get noSourcesInThisRepo => 'Nessuna sorgente in questo repo.';

  @override
  String get addRepo => 'Aggiungi repo';

  @override
  String get noProvidersInstalled => 'Nessun provider installato.';

  @override
  String get noSourcesInThisRepoYet =>
      'Nessuna sorgente in questo repo ancora.';

  @override
  String get leaveBlankToUseTheRepoSOwnName =>
      'Lascia vuoto per usare il nome del repo';

  @override
  String get addCloudStreamRepo => 'Aggiungi repo CloudStream';

  @override
  String get noCloudStreamSourcesInstalled =>
      'Nessuna sorgente CloudStream installata.';

  @override
  String get cloudstream => 'flusso di nuvole';

  @override
  String get sourceSettings => 'Impostazioni della sorgente';

  @override
  String get otherSettings => 'Altre impostazioni';

  @override
  String get otherSettingsSubtitle =>
      'Questa fonte ha impostazioni che non possiamo ancora mostrare qui';

  @override
  String get sourceDomain => 'Dominio della sorgente';

  @override
  String get sourceDomainHint =>
      'Lascia vuoto per usare il dominio della sorgente.';

  @override
  String resetSourceDataConfirm(String name) {
    return 'Reimpostare i dati salvati di $name? Questo cancella le sue impostazioni salvate, l\'accesso e i cookie. La tua lista, cronologia e download restano intatti.';
  }

  @override
  String get removeRepository2 => 'Rimuovere il repository?';

  @override
  String get removeThisRepositoryAndItsSources =>
      'Rimuovere questo repository e le sue sorgenti?';

  @override
  String get removed => 'Rimosso';

  @override
  String get alreadyUpToDate => 'Già aggiornato';

  @override
  String get removeRepo2 => 'Rimuovi repo';

  @override
  String get noInstallableSourcesFoundInThisRepo =>
      'Nessuna sorgente installabile in questo repo.';

  @override
  String get thisRemovesTheSourceFromYourInstalledList =>
      'Questo rimuove la sorgente dall’elenco delle installate.';

  @override
  String get addCSRepo => 'Aggiungi repo CS';

  @override
  String get cloudstreamIsnTAvailableOnThisDevice =>
      'CloudStream non è disponibile su questo dispositivo.';

  @override
  String get checkUpdates => 'Controlla aggiornamenti';

  @override
  String get pasteACloudStreamRepositoryURL =>
      'Incolla l’URL di un repository CloudStream.';

  @override
  String get reTest => 'Ritesta';

  @override
  String get noEnabledSourcesToTest => 'Nessuna sorgente attiva da testare.';

  @override
  String get notSearched => 'Non cercato';

  @override
  String get thisSourceHasNoSettings => 'Questa sorgente non ha impostazioni';

  @override
  String get resetToDefaults => 'Ripristina predefiniti';

  @override
  String get providerSettings => 'Impostazioni del provider';

  @override
  String get openThisSourceSOwnSettingsEGServerLanguage =>
      'Apri le impostazioni proprie di questa sorgente (es. server, lingua)';

  @override
  String get theProviderWillBeRemovedFromYourInstalledSources =>
      'Il provider verrà rimosso dalle sorgenti installate.';

  @override
  String get addMihonRepo => 'Aggiungi repo Mihon';

  @override
  String get addTsundokuRepo => 'Aggiungi repo Tsundoku';

  @override
  String get addIReaderRepo => 'Aggiungi repo IReader';

  @override
  String get noTsundokuReposAddedYetNTapAddTsundokuRepoToAddOne =>
      'Nessun repo Tsundoku ancora.\\nTocca \"Aggiungi repo Tsundoku\" per aggiungerne uno.';

  @override
  String get noIReaderReposAddedYetNTapAddIReaderRepoToAddOne =>
      'Nessun repo IReader ancora.\\nTocca \"Aggiungi repo IReader\" per aggiungerne uno.';

  @override
  String get noMihonReposAddedYetNTapAddMihonRepoToAddOne =>
      'Nessun repo Mihon aggiunto ancora.\\nTocca «Aggiungi repo Mihon» per aggiungerne uno.';

  @override
  String get n1Update => '1 aggiornamento';

  @override
  String get noExtensionsFoundInThisRepo =>
      'Nessuna estensione trovata in questo repo.';

  @override
  String get thisRemovesTheExtensionFromYourInstalledSources =>
      'Questo rimuove l’estensione dalle sorgenti installate.';

  @override
  String get noMihonSourcesInstalled => 'Nessuna sorgente Mihon installata.';

  @override
  String get noTsundokuSourcesInstalled =>
      'Nessuna sorgente Tsundoku installata.';

  @override
  String get noIReaderSourcesInstalled =>
      'Nessuna sorgente IReader installata.';

  @override
  String get noAniyomiReposAddedYetNTapAddAniyomiRepoToAddOne =>
      'Nessun repo Aniyomi aggiunto ancora.\\nTocca «Aggiungi repo Aniyomi» per aggiungerne uno.';

  @override
  String get clearAll => 'Cancella tutto';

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
  String get nothingWatchedYet => 'Non hai ancora guardato niente';

  @override
  String get nothingReadYet => 'Non hai ancora letto niente';

  @override
  String get checkingForNewEpisodes => 'Controllo nuovi episodi…';

  @override
  String get checkNow => 'Controlla ora';

  @override
  String get turnOff => 'Disattiva';

  @override
  String get joinBetaUpdates => 'Unirsi agli aggiornamenti beta?';

  @override
  String get joinBeta => 'Unisciti alla beta';

  @override
  String get whatSNew => 'Novità';

  @override
  String get categories => 'Categorie';

  @override
  String get moviesSeries2 => 'Film/Serie';

  @override
  String get longPressASourceToPinItToTheTop =>
      'Tieni premuta una sorgente per fissarla in alto';

  @override
  String get searchSources => 'Cerca sorgenti';

  @override
  String get justLook => 'Solo guarda';

  @override
  String get moveProgressHere => 'Sposta i progressi qui';

  @override
  String get newAniListList => 'Nuova lista AniList';

  @override
  String get rewatchingFavourites => 'Rivisti, Preferiti, …';

  @override
  String get anilistCustomLists => 'Liste personalizzate AniList';

  @override
  String get savedToYourAniListAccount => 'Salvato sul tuo account AniList';

  @override
  String get newList => 'Nuova lista';

  @override
  String get createsItOnAniList => 'La crea su AniList';

  @override
  String get yourTrackersDisagree => 'I tuoi tracker non coincidono';

  @override
  String get applyingSetsThemAllToTheNumberBelow =>
      'Applicando li imposta tutti al numero sotto.';

  @override
  String get wrongTitleChangeMatch =>
      'Titolo sbagliato?  Cambia corrispondenza';

  @override
  String get searchTheCorrectTitle => 'Cerca il titolo corretto…';

  @override
  String get noMatchesFound => 'Nessuna corrispondenza';

  @override
  String get removeFromMyList => 'Rimuovi da La mia lista';

  @override
  String get details => 'Dettagli';

  @override
  String get noDescriptionAvailable => 'Nessuna descrizione disponibile.';

  @override
  String get playWith => 'Riproduci con…';

  @override
  String get playMirror => 'Riproduci specchio';

  @override
  String get chooseLinkFirst => 'Choose link before playing';

  @override
  String get chooseLinkFirstSubtitle =>
      'Show the link list every time you play an episode';

  @override
  String get chooseTheSourceBeforeItStarts =>
      'Scegli la sorgente prima che parta';

  @override
  String get reloadLinks => 'Ricarica i link';

  @override
  String get fetchFreshStreamsIfPlaybackKeepsFailing =>
      'Recupera stream nuovi se la riproduzione continua a fallire';

  @override
  String get alsoUpdatesYourConnectedTrackers =>
      'Aggiorna anche i tracker collegati';

  @override
  String get markThisAndAllAboveAsWatched =>
      'Segna questo e tutti quelli sopra come visti';

  @override
  String get playThisEpisodeWith => 'Riproduci questo episodio con';

  @override
  String get builtInPlayer => 'Player integrato';

  @override
  String get mpvPlayer => 'mpv';

  @override
  String get otherApps => 'Altre app';

  @override
  String get seeAll2 => 'Vedi tutto';

  @override
  String get webView => 'WebView';

  @override
  String get openInBrowser => 'Apri nel browser';

  @override
  String get markAsRead => 'Mark as read';

  @override
  String get copyLink => 'Copia link';

  @override
  String get removeTracking => 'Rimuovi tracking';

  @override
  String get noTrackersConnectedNConnectOneInSettingsConnections =>
      'Nessun tracker connesso.\\nConnettine uno in Impostazioni → Connessioni.';

  @override
  String get syncAllAtOnce => 'Sincronizza tutto insieme';

  @override
  String get addTracking => 'Aggiungi tracking';

  @override
  String get addToYourList => 'Aggiungi alla tua lista';

  @override
  String get removeFromList => 'Rimuovi dalla lista';

  @override
  String get customLists => 'Liste personalizzate';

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
  String get notInAny => 'In nessuna';

  @override
  String get status2 => 'Stato';

  @override
  String get applyChanges => 'Applica modifiche';

  @override
  String get navigationBar => 'Barra di navigazione';

  @override
  String get navigationBarSubtitle => 'Quali schede mostrare e in che ordine';

  @override
  String get navDockBehavior => 'Dock behavior';

  @override
  String get keepDockExpanded => 'Keep dock expanded';

  @override
  String get keepDockExpandedSubtitle =>
      'Keep the labels visible while scrolling';

  @override
  String connectedCount(int count) {
    return '$count connessi';
  }

  @override
  String get syncLibraryAlreadySynced =>
      'La tua libreria è già sincronizzata con questo account.';

  @override
  String syncLibraryPushed(int history, int list) {
    return 'Sincronizzati $history cronologia + $list elementi lista sul tuo account.';
  }

  @override
  String navTabsOnBar(int count, int max) {
    return 'Sul bancone · $count/$max';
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
  String get navTabsNotShown => 'Non mostrato';

  @override
  String get navTabsEveryTabOnBar => 'Ogni conto è sul bancone.';

  @override
  String get searchMovesToHomeInZMode =>
      'Search moves to the top of Home in Z Mode.';

  @override
  String navTabsHelp(int minTabs, int maxTabs) {
    return 'Trascina per riordinare. $minTabs–$maxTabs schede si adattano alla barra.\n\nIl profilo è bloccato perché è l\'unico modo per accedere alle Impostazioni: nasconderlo non lascerebbe modo di tornare a questa schermata. La programmazione viene visualizzata solo in modalità streaming; non è presente alcuna programmazione durante la lettura.';
  }

  @override
  String get navTabsStreamingOnly => 'Solo streaming';

  @override
  String get navTabsRemove => 'Rimuovere';

  @override
  String navTabsKeepMinTabs(int min) {
    return 'Mantieni almeno $min tabulazioni';
  }

  @override
  String get navTabsAdd => 'Aggiungere';

  @override
  String get navTabsBarFull => 'Il bar è pieno';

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
    return 'Aggiunte — $count sorgenti CloudStream disponibili';
  }

  @override
  String failedToAddRepository(String error) {
    return 'Impossibile aggiungere il repository: $error';
  }

  @override
  String get repositoryUrlLabel => 'URL del repository';

  @override
  String noResultsFor(String query) {
    return 'Nessun risultato per \"$query\"';
  }

  @override
  String get yourSavedTitles => 'I tuoi titoli salvati';

  @override
  String myListPlusTrackers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'trackers',
      one: 'tracker',
    );
    return 'La mia lista + $count $_temp0';
  }

  @override
  String get sort => 'Ordinare';

  @override
  String get shuffle => 'Scegli a caso';

  @override
  String get giveItAName => 'Dagli un nome';

  @override
  String get youAlreadyHaveThatOne => 'Quello ce l\'hai già';

  @override
  String get thatNameIsTaken => 'Quel nome è già stato preso';

  @override
  String get notConnected => 'Non collegata';

  @override
  String connectedWithViewer(String name) {
    return 'Connesso · $name';
  }

  @override
  String get allTypes => 'Tutti i tipi';

  @override
  String get nothingHereInThisFilter => 'Niente qui in questo filtro';

  @override
  String get noMangaHereInThisFilter => 'Nessun manga in questo filtro';

  @override
  String get noNovelsHereInThisFilter => 'Nessun romanzo in questo filtro';

  @override
  String get mangaYouAddAppearHere => 'I manga che aggiungi appaiono qui';

  @override
  String get novelsYouAddAppearHere =>
      'I romanzi che aggiungi vengono visualizzati qui';

  @override
  String get relations => 'Relazioni';

  @override
  String get overview => 'Overview';

  @override
  String get director => 'Director';

  @override
  String get writer => 'Writer';

  @override
  String get characters => 'Caratteri';

  @override
  String get noCastInformation => 'Nessuna informazione sul cast';

  @override
  String get noRelatedTitles => 'Nessun titolo correlato';

  @override
  String get markedAsWatched => 'Contrassegnato come visto';

  @override
  String get markedUnwatched => 'Contrassegnato come non visualizzato';

  @override
  String markedEpisodesAsWatched(int count) {
    return 'Sono stati contrassegnati $count episodi come visti.';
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
    return 'Scaricare $count capitoli?';
  }

  @override
  String get cachedSourceJsFiles => 'File sorgente js memorizzati nella cache';

  @override
  String disconnectTrackerQuestion(String name) {
    return 'Disconnetti $name?';
  }

  @override
  String trackerDisconnectBody(String name) {
    return 'La sincronizzazione automatica verrà interrotta. Il tuo account $name non è stato modificato: puoi riconnetterti in qualsiasi momento.';
  }

  @override
  String connectedAs(String name) {
    return 'Connesso come $name';
  }

  @override
  String trackerConnectionCanceled(String name) {
    return '$name connessione annullata';
  }

  @override
  String connectTracker(String name) {
    return 'Connetti $name';
  }

  @override
  String get connectingEllipsis => 'Connessione in corso...';

  @override
  String updateTrackerAsYouWatch(String name) {
    return 'Aggiorna $name mentre guardi';
  }

  @override
  String findingTitle(String title) {
    return 'Trovare \"$title\"…';
  }

  @override
  String titleIsntOnThisSource(String title) {
    return '\"$title\" non è presente in questa fonte';
  }

  @override
  String couldntOpenTitle(String title) {
    return 'Impossibile aprire \"$title\"';
  }

  @override
  String get noWebPageForThisSource => 'Nessuna pagina web per questa fonte';

  @override
  String get couldNotOpenSourceSite => 'Impossibile aprire il sito sorgente';

  @override
  String notificationsOffFor(String title) {
    return 'Notifiche disattivate per \"$title\"';
  }

  @override
  String youllBeNotifiedOfNewEpisodesFor(String title) {
    return 'Riceverai una notifica dei nuovi episodi di \"$title\"';
  }

  @override
  String youllBeNotifiedOfNewChaptersFor(String title) {
    return 'Riceverai una notifica dei nuovi capitoli di \"$title\"';
  }

  @override
  String get external => 'Esterno';

  @override
  String episodeLabel(int number) {
    return 'Sinonimi $number';
  }

  @override
  String downloadSeasonEpisode(int season, int episode) {
    return 'Scarica S$season:E$episode';
  }

  @override
  String downloadEpisodeLabel(int episode) {
    return 'Scarica E$episode';
  }

  @override
  String get continueLabel => 'Continua';

  @override
  String continueEpisode(int episode) {
    return 'Continua E$episode';
  }

  @override
  String get noEpisodesToDownload => 'Nessun episodio da scaricare';

  @override
  String get addedToDownloads => 'Aggiunto ai download';

  @override
  String downloadingNEpisodes(int count) {
    return 'Download di $count episodi';
  }

  @override
  String get addToMyList => 'Aggiungi alla mia lista';

  @override
  String get notifyOnNewChapters => 'Ricevi notifiche sui nuovi capitoli';

  @override
  String get notifyOnNewEpisodes => 'Ricevi notifiche sui nuovi episodi';

  @override
  String get allowNotificationsForAlerts =>
      'Allow notifications in Android settings to receive alerts.';

  @override
  String get syncStatusScoreProgress =>
      'Stato di sincronizzazione, punteggio e progressi';

  @override
  String seasonCount(int count) {
    return '$count Stagioni';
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
      'Questa sorgente richiede intestazioni speciali che il tuo lettore esterno non è in grado di inviare: utilizza il lettore integrato.';

  @override
  String timerMinutes(int count) {
    return '$count minuti';
  }

  @override
  String couldNotLoadSubtitle(String error) {
    return 'Impossibile caricare i sottotitoli: $error';
  }

  @override
  String get speed => 'Velocità';

  @override
  String get styledSubtitlesLibassSubtitle =>
      'Stile .ass autentico: cartelli, karaoke. Riapri l\'episodio per candidarti.';

  @override
  String couldntDownloadFile(String file) {
    return 'Impossibile scaricare $file';
  }

  @override
  String get audioNormalizationSubtitle =>
      'Uniforma il volume: amplifica i dialoghi a basso volume e attenua le scene ad alto volume.';

  @override
  String get playbackSpeed => 'Velocità di riproduzione';

  @override
  String get quality => 'Qualità';

  @override
  String get sources => 'Fonti';

  @override
  String get normalSpeed => 'Normale';

  @override
  String get subtitles => 'Sottotitoli';

  @override
  String preferredLanguageColon(String name) {
    return 'Lingua preferita: $name';
  }

  @override
  String nextCount(int count) {
    return 'Successivo $count';
  }

  @override
  String allCount(int count) {
    return 'Tutti $count';
  }

  @override
  String notSavedCount(int count) {
    return '$count non salvato';
  }

  @override
  String get airsIn => 'va in onda in';

  @override
  String get selectAll => 'Seleziona tutto';

  @override
  String get best => 'Migliore';

  @override
  String get direct => 'Diretto';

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
      'Il download procede un capitolo alla volta e può richiedere molto tempo. È possibile interromperlo dalla sezione Download.';

  @override
  String queuedChapters(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count chapters',
      one: '1 chapter',
    );
    return 'In coda $_temp0';
  }

  @override
  String seasonNumber(int number) {
    return 'Stagione $number';
  }

  @override
  String get listView => 'Visualizzazione elenco';

  @override
  String get gridView => 'Visualizzazione griglia';

  @override
  String get refreshingChapters => 'Capitoli rinfrescanti…';

  @override
  String get refreshingEpisodes => 'Episodi rinfrescanti…';

  @override
  String chapterLabel(int number) {
    return 'Capitolo $number';
  }

  @override
  String get continueBadge => 'Continua';

  @override
  String get fillerBadge => 'Riempitivo';

  @override
  String get downloadUnsupported => 'Download non supportato';

  @override
  String get retryDownload => 'Riprova a scaricare';

  @override
  String get downloadEpisode => 'Scarica l\'episodio';

  @override
  String get pauseDownload => 'Metti in pausa il download';

  @override
  String fromEpisode(int episode) {
    return 'Da E$episode';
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
    return 'Episodio $number, $title';
  }

  @override
  String searchColon(String query) {
    return 'Cerca: $query';
  }

  @override
  String decoderColon(String label) {
    return 'Decodificatore · $label';
  }

  @override
  String get megaSkipDuration => 'Durata di MegaSkip';

  @override
  String get settingsTooltip => 'Impostazioni';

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
  String get sourceTimedOut => 'Scaduto';

  @override
  String get blockedByTheSite => 'Bloccato dal sito';

  @override
  String get sourceCouldntBeReached => 'Impossibile raggiungere';

  @override
  String get thatSourceCouldNotBeReached =>
      'Non è stato possibile contattare quella fonte.';

  @override
  String get noSourceCouldBeReached => 'Impossibile contattare la fonte.';

  @override
  String andNMore(int count) {
    return 'e $count altro';
  }

  @override
  String get tryClearingYourFiltersOrSearchDifferentTitle =>
      'Prova a cancellare i filtri o a cercare un titolo diverso.';

  @override
  String noModeSourcesYet(String mode) {
    return 'Nessuna $mode fonte ancora';
  }

  @override
  String get browseRepositories => 'Esplora i repository';

  @override
  String filteredSource(String source) {
    return 'Filtrato · $source';
  }

  @override
  String get turnAllOn => 'Accendi tutto';

  @override
  String get sortUpper => 'Ordinare';

  @override
  String get typeUpper => 'Tipo';

  @override
  String get audioUpper => 'Audio';

  @override
  String get genreUpper => 'Genere';

  @override
  String get searchGroupMyLibrary => 'La mia libreria';

  @override
  String get searchGroupOffline => 'Offline';

  @override
  String get genreMatchAny => 'Uno di questi';

  @override
  String get genreMatchAll => 'Tutti questi';

  @override
  String get filterPresets => 'Preimpostazioni';

  @override
  String get saveFilterPreset => 'Salva preimpostazione';

  @override
  String get presetName => 'Nome preimpostazione';

  @override
  String get movieLabel => 'Film';

  @override
  String get speakTheTitle => 'Pronuncia il titolo';

  @override
  String get signedIn => 'Accesso effettuato';

  @override
  String get syncYourListNav => 'Sincronizza il tuo elenco';

  @override
  String get sourceNavLabel => 'Fonte';

  @override
  String get activeSourceHint => 'Attuale';

  @override
  String clearKindHistoryTitle(String kind) {
    return 'Cancellare la cronologia $kind ?';
  }

  @override
  String clearKindHistoryBody(String noun, String kind) {
    return 'Questo rimuove ogni $noun dalla tua cronologia $kind . La tua cronologia, l\'elenco e i download rimangono invariati.';
  }

  @override
  String get showsYouWatchWillAppearHere =>
      'I programmi che guardi appariranno qui, così potrai riprendere da dove avevi interrotto.';

  @override
  String get mangaYouReadWillAppearHere =>
      'I manga che hai letto appariranno qui, così potrai riprendere da dove avevi interrotto.';

  @override
  String get novelsYouReadWillAppearHere =>
      'I romanzi che hai letto appariranno qui, così potrai riprendere la lettura da dove l\'avevi interrotta.';

  @override
  String episodeWatchedPct(int number, int percent) {
    return 'Episodio $number · $percent% visto';
  }

  @override
  String percentWatched(int percent) {
    return '$percent% osservato';
  }

  @override
  String addSourceFromProvidersHint(String content) {
    return 'Aggiungi una fonte da Providers e il tuo $content verrà visualizzato qui.';
  }

  @override
  String continueDotEpisode(int episode) {
    return 'Continua · E$episode';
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
  String get logOutQuestion => 'Disconnettersi?';

  @override
  String get contentShows => 'Spettacoli';

  @override
  String get contentManga => 'Manga';

  @override
  String get contentNovels => 'romanzi';

  @override
  String get historyKindWatch => 'Orologio';

  @override
  String get historyKindManga => 'Manga';

  @override
  String get historyKindNovel => 'romanzo';

  @override
  String get historyNounShow => 'Spettacolo';

  @override
  String get historyNounMangaItem => 'Manga';

  @override
  String get historyNounNovelItem => 'romanzo';

  @override
  String get qualityAndAudio => 'Qualità e audio';

  @override
  String get sectionPlayer => 'Giocatore';

  @override
  String get sectionGestures => 'Gesti';

  @override
  String get sectionCache => 'Nascondi';

  @override
  String get gestures => 'Gesti';

  @override
  String get cache => 'Nascondi';

  @override
  String get social => 'Sociale';

  @override
  String get appSection => 'App';

  @override
  String get team => 'Squadra';

  @override
  String get communityContributors => 'Contributori della comunità';

  @override
  String get accentColour => 'Colore d\'accento';

  @override
  String get display => 'Schermo';

  @override
  String get appIcon => 'Icona dell\'app';

  @override
  String get splashStyle => 'Splash';

  @override
  String get splashStyleBlurb => 'What plays while the app starts up.';

  @override
  String get currentLocation => 'Posizione attuale';

  @override
  String get availableDrives => 'Unità disponibili';

  @override
  String get dataSection => 'Dati';

  @override
  String get modeLabel => 'Modalità';

  @override
  String get tapAZoneToChangeIt => 'Tocca una zona per modificarla';

  @override
  String get supportTitle => 'Supporto';

  @override
  String enjoyingApp(String appName) {
    return 'Ti piace $appName?';
  }

  @override
  String donateBlurb(String appName) {
    return '$appName è gratuito e senza pubblicità. Se ti è piaciuto e lo hai aggiunto alla tua schermata iniziale, un piccolo contributo ci aiuterà a crescere, permettendoci di sviluppare nuove funzionalità, correggere bug e ottenere aggiornamenti più rapidi. Ogni piccolo aiuto è prezioso. Grazie! ♥';
  }

  @override
  String get upiIdCopied => 'ID UPI copiato';

  @override
  String get upiIndia => 'UPI · India';

  @override
  String get askBeforeJumpingSubtitle =>
      'Aprire qualcosa di diverso da dove avevi interrotto ti offre la possibilità di guardare senza perdere i tuoi progressi';

  @override
  String get autoTrackSubtitle =>
      'Aggiorna AniList, MyAnimeList e Simkl mentre guardi. L\'opzione Off ti consente comunque di tenere traccia di un titolo manualmente.';

  @override
  String get closeConfirmationAsk => 'Chiedi prima di lasciare il giocatore';

  @override
  String get closeConfirmationDirect => 'Uscire immediatamente';

  @override
  String get closeConfirmationDoubleBack =>
      'Premi il tasto Indietro due volte per uscire';

  @override
  String get autoSkipFillerSubtitle =>
      'Salta le parti di riempimento quando passi all\'episodio successivo (solo nell\'anime)';

  @override
  String get playTrailersInHDSubtitle =>
      'Risoluzione fino a 1080p quando disponibile; altrimenti, la risoluzione torna a quella standard. Richiede più dati.';

  @override
  String get nativeTvPlayerSubtitle =>
      'Consigliato. Disattivalo solo se preferisci il vecchio lettore.';

  @override
  String get softwareAudioSubtitle =>
      'Attivare solo se l\'audio Dolby/DTS è silenzioso: potrebbe essere instabile su alcuni televisori.';

  @override
  String get playerInfoOff => 'Spento';

  @override
  String playerInfoFieldsCount(int count) {
    return '$count campi (pulsante ⓘ)';
  }

  @override
  String downloadingPercent(int percent) {
    return 'Download in corso… $percent%';
  }

  @override
  String get tapToDownloadShaders => 'Tocca per scaricare gli shader (~0,8 MB)';

  @override
  String get noOtherVideoAppsFound =>
      'Non sono state trovate altre app video. Installa MX Player, VLC, mpv, Just Player o Next Player.';

  @override
  String get externalApp => 'Applicazione esterna';

  @override
  String get noSubsResumeSuffix => '· nessuna sottoscrizione/curriculum';

  @override
  String get pickWhatShowsOverVideo =>
      'Scegli cosa visualizzare sopra il video (compare insieme ai controlli). Come le \"Statistiche per nerd\" di YouTube.';

  @override
  String get styledSubtitlesLibassSubtitlePlayback =>
      'Stile .ass autentico: font, posizioni, karaoke, cartelli. Ideale per gli anime. Valido dal prossimo episodio.';

  @override
  String get subtitleStyleSubtitle =>
      'Carattere, colore, contorno, opacità, dimensione, posizione: con anteprima in tempo reale';

  @override
  String get keySavedOnlineSearchEnabled =>
      'Chiave salvata: ricerca online abilitata';

  @override
  String get incognitoModeBlurb =>
      'Quando è attivo, le ricerche, la cronologia degli oggetti visualizzati, lo scrobbling dei tracker e la presenza su Discord vengono messi in pausa: nulla viene registrato finché non lo disattivi.';

  @override
  String get enableNsfwSourcesBody =>
      'Questa opzione mostra le fonti contrassegnate come 18+ nell\'elenco delle fonti e nel selettore. Attivala solo se desideri visualizzare contenuti per adulti.';

  @override
  String get showNsfwAniyomiSourcesBody =>
      'Questa opzione mostra le estensioni Aniyomi contrassegnate come 18+ nell\'elenco delle sorgenti e nel selettore. Attivala solo se desideri visualizzare contenuti per adulti.';

  @override
  String get sourcesMarked18Hidden =>
      'Le fonti contrassegnate come 18+ rimangono nascoste dall\'elenco delle fonti e dal selettore, a meno che questa opzione non sia attiva.';

  @override
  String get syncProgressAsYouWatch => 'Sincronizza i progressi mentre guardi';

  @override
  String get connectionsBlurb =>
      'Sincronizza i progressi di visualizzazione e lo stato della lista con i tuoi account. Gli anime si sincronizzano con tutti e tre gli account; film e serie TV si sincronizzano con Simkl.';

  @override
  String get connectDiscord => 'Connettiti a Discord';

  @override
  String get signInSoYourStatusCanShow =>
      'Accedi affinché il tuo stato venga visualizzato sul tuo profilo';

  @override
  String get disconnectDiscordBody =>
      'Rich Presence si interrompe e il tuo token viene rimosso da questo dispositivo. Il tuo account Discord non viene modificato: puoi riconnetterti in qualsiasi momento.';

  @override
  String get discordPresenceBlurb =>
      'Mostra \"Sto guardando <title> • Episodio N\" (e cosa stai visualizzando) sul tuo profilo Discord mentre l\'app è aperta. Utilizza le tue credenziali di accesso a Discord, memorizzate solo su questo dispositivo. Puoi disattivarla in qualsiasi momento.';

  @override
  String get github => 'GitHub';

  @override
  String get telegram => 'Telegramma';

  @override
  String get accentColourBlurb =>
      'Il colore di evidenziazione utilizzato per pulsanti, chip, indicatore di avanzamento e elementi selezionati.';

  @override
  String get appIconBlurb =>
      'L\'icona sulla schermata iniziale. Hutatsu si chiude quando la modifichi: Android deve sostituire la voce del launcher.';

  @override
  String useTheIcon(String label) {
    return 'Utilizzare l\'icona $label ?';
  }

  @override
  String get useTheIconBody =>
      'Hutatsu si chiuderà per consentire ad Android di applicare la nuova icona. Riaprilo dalla schermata iniziale in seguito.\n\nSe Hutatsu si trova in una cartella o nel dock, potrebbe essere necessario aggiungerlo nuovamente.';

  @override
  String get animRise => 'Salita';

  @override
  String get animRiseDesc => 'Sollevamenti e dissolvenze in entrata';

  @override
  String get animFade => 'Dissolvenza';

  @override
  String get animFadeDesc => 'Dissolvenza in entrata, nessun movimento';

  @override
  String get animZoom => 'Ingrandisci';

  @override
  String get animZoomDesc => 'Si ingrandisce man mano che appare';

  @override
  String get usedInVerticalMode =>
      'Utilizzato in modalità verticale, dove il capitolo è costituito da una striscia continua.';

  @override
  String get usedWhenPagesTurn =>
      'Utilizzato quando le pagine scorrono a sinistra e a destra. In modalità da destra a sinistra, le due zone di paginazione si scambiano di posto.';

  @override
  String get openPullRequestOnGitHub =>
      'Apri una pull request su GitHub e il tuo nome apparirà automaticamente qui.';

  @override
  String get onThisDevice => 'Su questo dispositivo';

  @override
  String get newDownloadsSaveHere =>
      'I nuovi download vengono salvati qui. I download già completati rimangono nella posizione originale.';

  @override
  String get torrentsOffWifiBlurb =>
      'Disattivato = i torrent funzionano solo tramite Wi-Fi (risparmiando dati mobili). Lo streaming di un torrent consuma molti dati.';

  @override
  String get everyControlIsOnABar => 'Ogni comando si trova su una barra.';

  @override
  String get nothingHereMoveControl =>
      'Qui non c\'è niente: sposta un controllo con Move.';

  @override
  String get playerControlsHelp =>
      'Trascina per riordinare gli elementi all\'interno di una barra. Usa Sposta per spostare un controllo in un\'altra posizione. I controlli nascosti sono comunque disponibili nel menu ⋮ Altro all\'interno del player.\n\nI pulsanti Indietro, Blocca e Impostazioni sono fissi nella barra superiore e il titolo dello show condivide quella riga: più elementi aggiungi, meno spazio avrà il titolo.';

  @override
  String topBarFull(String label) {
    return '$label (completo)';
  }

  @override
  String get apiKeyLabel => 'Chiave API';

  @override
  String secondsShort(int count) {
    return '${count}s';
  }

  @override
  String get gotIt => 'Fatto';

  @override
  String signInToAction(String action) {
    return 'Accedi a $action';
  }

  @override
  String get cloudBackupFailed =>
      'Il backup sul cloud non è riuscito. Verifica di essere online: se il problema persiste, l\'archivio di backup sul cloud potrebbe non essere ancora configurato.';

  @override
  String restoreFailed(String error) {
    return 'Ripristino non riuscito: $error';
  }

  @override
  String get noBackupFilesOnDevice =>
      'Nessun file di backup trovato su questo dispositivo. Salvane uno prima oppure utilizza \"Ripristina dal cloud\".';

  @override
  String get backupScreenBlurb =>
      'Salva le tue fonti, l\'elenco e le impostazioni in un file sul tuo dispositivo o nel tuo account Hutatsu. Il ripristino aggiunge solo gli elementi, non elimina mai quelli già presenti.';

  @override
  String get includeInTheBackup => 'Includi nel backup';

  @override
  String get sourcesAndRepos => 'Fonti e repository';

  @override
  String get installedSourcesAndRepoLinks =>
      'Fonti installate e relativi link ai repository';

  @override
  String get libraryBundle => 'Biblioteca';

  @override
  String get myListAndContinueWatching => 'La mia lista e Continua a guardare';

  @override
  String get appSettingsBundle => 'Impostazioni dell\'app';

  @override
  String get notificationsBundle => 'Notifications';

  @override
  String get subscribedShowsAndNotifications =>
      'Subscribed shows and your notifications list';

  @override
  String get playerSubtitlesQualityPreferences =>
      'Lettore, sottotitoli, qualità e preferenze';

  @override
  String lastCloudBackup(String when) {
    return 'Ultimo backup cloud: $when';
  }

  @override
  String get never => 'Mai';

  @override
  String restoredColon(String names) {
    return 'Ripristinato: $names.';
  }

  @override
  String couldnTReinstall(String failures) {
    return 'Impossibile reinstallare:\n$failures';
  }

  @override
  String onLatestVersion(String versionSuffix) {
    return 'Stai utilizzando la versione più recente$versionSuffix.';
  }

  @override
  String get joinBetaUpdatesBody =>
      'Riceverai in anteprima le versioni di pre-release. Potrebbero essere instabili: se una di esse presenta problemi, disattiva questa opzione e tornerai alla versione stabile con il prossimo aggiornamento. Puoi disattivarla in qualsiasi momento.';

  @override
  String get betaUpdateAvailable => 'Aggiornamento beta disponibile';

  @override
  String get updateAvailable => 'Aggiornamento disponibile';

  @override
  String get startingInstaller => 'Avvio del programma di installazione…';

  @override
  String get couldnTOpenInstaller =>
      'Impossibile aprire il programma di installazione. Abilita l\'opzione \"Installa app sconosciute\" per Hutatsu nelle impostazioni di sistema, quindi riprova.';

  @override
  String get downloadFailedCheckConnection =>
      'Download non riuscito: verifica la connessione e riprova.';

  @override
  String get libraryIsntSavedReconnect =>
      'La tua libreria non è ancora stata salvata sul cloud, quindi disconnettendoti la rimuoverai da questo dispositivo. Riconnettiti per eseguirne prima il backup.';

  @override
  String sessionExpiredEnterPassword(String account) {
    return 'La tua sessione è scaduta. Inserisci la tua password per riconnetterti $account e sincronizzare la tua libreria.';
  }

  @override
  String get yourAccount => 'Il tuo account';

  @override
  String get reconnecting => 'Riconnessione in corso...';

  @override
  String get wrongPassword => 'Password errata';

  @override
  String trackersSynced(String list) {
    return 'Tracker sincronizzati: $list';
  }

  @override
  String signInOnDevice(String device) {
    return 'Accedi su $device?';
  }

  @override
  String get thisTV => 'questa TV';

  @override
  String get announcements => 'Annunci';

  @override
  String get subscribedShows => 'Spettacoli in abbonamento';

  @override
  String get noNotificationsYet =>
      'Nessuna notifica ancora.\nTocca l\'icona della campanella nella pagina di una serie per ricevere una notifica quando esce un nuovo episodio.';

  @override
  String get hostBadge => 'Ospite';

  @override
  String controlGivenTo(String name) {
    return 'Controllo dato a $name';
  }

  @override
  String get youReTheHost => 'Tu sei l\'ospite';

  @override
  String couldnTCreateParty(String error) {
    return 'Impossibile creare il gruppo: $error';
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
    return '$title, $subtitle. Scegli il capitolo';
  }

  @override
  String chapterProgress(int current, int total) {
    return 'Capitolo $current / $total';
  }

  @override
  String chapterNumber(int number) {
    return 'Capitolo $number';
  }

  @override
  String activeSourceColon(String name) {
    return 'Sorgente attiva: $name';
  }

  @override
  String settingsSemantic(String name) {
    return '$name, impostazioni';
  }

  @override
  String get enterTheCodeShownOnTV =>
      'Inserisci il codice visualizzato sul televisore.';

  @override
  String get codeNotFoundExpired =>
      'Il codice non è stato trovato: potrebbe essere scaduto.';

  @override
  String get alsoSendTrackers =>
      'Inviaci anche i tuoi tracker (AniList, MyAnimeList, Simkl)';

  @override
  String get scrollRowsOrSearch =>
      'Scorri le righe nella schermata Home oppure tocca Cerca in basso.';

  @override
  String get openTitleAndPlay =>
      'Apri un titolo e tocca Riproduci. Per una serie, scegli prima un episodio.';

  @override
  String get switchSourceAtTop =>
      'Tocca il nome della sorgente in alto e passa a un\'altra sorgente.';

  @override
  String get tapDownloadForOffline =>
      'Quando selezioni un titolo, tocca Scarica: potrai guardarlo in seguito nella sezione Download.';

  @override
  String get faqSourceNotWorkingQ => 'La sorgente non funziona?';

  @override
  String get faqSourceNotWorkingA =>
      'Le sorgenti vanno e vengono. Cambia sorgente dalla parte superiore oppure controlla Impostazioni → Stato della sorgente.';

  @override
  String get faqSubOrDubQ => 'Sottotitoli o doppiaggio?';

  @override
  String get faqSubOrDubA =>
      'Utilizza l\'opzione Sottotitoli/Doppiaggio per il titolo di un anime.';

  @override
  String get faqDownloadsQ => 'Dove sono i miei download?';

  @override
  String get faqDownloadsA =>
      'Impostazioni → Download: guardali offline in qualsiasi momento.';

  @override
  String get resetPasswordBody =>
      'Inserisci l\'indirizzo email del tuo account e ti invieremo un link per impostare una nuova password.';

  @override
  String get couldnTSignIn => 'Impossibile accedere';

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
  String get cloudStream => 'Flusso di nuvole';

  @override
  String installedCount(int count) {
    return '$count installato';
  }

  @override
  String installedName(String name) {
    return 'Installato $name';
  }

  @override
  String uninstalledName(String name) {
    return 'Disinstallato $name';
  }

  @override
  String removedName(String name) {
    return 'Rimosso $name';
  }

  @override
  String updatedName(String name) {
    return 'Aggiornato $name';
  }

  @override
  String installFailed(String error) {
    return 'Installazione non riuscita: $error';
  }

  @override
  String uninstallFailed(String error) {
    return 'Disinstallazione non riuscita: $error';
  }

  @override
  String removeFailed(String error) {
    return 'Rimozione non riuscita: $error';
  }

  @override
  String updateFailed(String error) {
    return 'Aggiornamento non riuscito: $error';
  }

  @override
  String checkFailed(String error) {
    return 'Verifica fallita: $error';
  }

  @override
  String failedToAddRepo(String error) {
    return 'Impossibile aggiungere il repository: $error';
  }

  @override
  String uninstallNameQuestion(String name) {
    return 'Disinstallare $name?';
  }

  @override
  String removeNameQuestion(String name) {
    return 'Rimuovere $name?';
  }

  @override
  String updateNameToVersion(String name, String version) {
    return '$name, aggiorna a v$version';
  }

  @override
  String updateArrowVersion(String version) {
    return 'Aggiornamento → v$version';
  }

  @override
  String get repoBaseUrl => 'URL base del repository';

  @override
  String get repoBaseUrlHint => 'https://.../repo';

  @override
  String get pluginIndexUrl => 'URL dell\'indice dei plugin';

  @override
  String get pluginIndexUrlHint => 'https://.../plugins.min.json';

  @override
  String get manifestUrl => 'URL del manifesto';

  @override
  String get manifestUrlHint => 'https://.../index.json';

  @override
  String get repoUrl => 'URL del repository';

  @override
  String get repoUrlHint => 'https://.../repo.json';

  @override
  String get repoUrlOrShortcodeHint => 'Repository URL or shortcode';

  @override
  String get customNameOptional => 'Nome personalizzato (facoltativo)';

  @override
  String get leaveBlankToUseRepo => 'Lascia vuoto per utilizzare il repository';

  @override
  String get alreadyInstalledSourcesStay =>
      'Le sorgenti già installate da questo repository rimangono installate.';

  @override
  String get alreadyInstalledExtensionsStay =>
      'Le estensioni già installate da questo repository rimangono installate.';

  @override
  String updateAllCount(int count) {
    return 'Aggiorna tutto ($count)';
  }

  @override
  String updatedSourcesCount(int done, String suffix) {
    return 'Aggiornato $done fonte$suffix';
  }

  @override
  String get slow => 'Lento';

  @override
  String get noResults => 'Nessun risultato';

  @override
  String get timedOut => 'Scaduto';

  @override
  String get blocked => 'Bloccato';

  @override
  String get notUsable => 'Non utilizzabile';

  @override
  String get openThisSource => 'Apri questa fonte';

  @override
  String nameRemovedFromSearch(String name) {
    return '$name rimosso dalla ricerca';
  }

  @override
  String connectLabel(String label) {
    return 'Connetti $label';
  }

  @override
  String scanToLogInWith(String label) {
    return 'Scansiona per accedere con\n$label nel tuo browser';
  }

  @override
  String get anilist => 'AniList';

  @override
  String get myAnimeList => 'MyAnimeList';

  @override
  String get simkl => 'Simkl';

  @override
  String get code => 'Codice';

  @override
  String get signInToBackUpToCloud => 'backup sul cloud';

  @override
  String get signInToRestoreFromCloud => 'ripristinare dal cloud';

  @override
  String get signInToUseThis => 'usa questo';

  @override
  String get enabled => 'Abilitato';

  @override
  String get disabled => 'Disabilitato';

  @override
  String sourcesCount(int count) {
    return '$count fonti';
  }

  @override
  String removeRepoSemantic(String name) {
    return '$name, rimuovi repository';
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
    return '$name, $count fonti';
  }

  @override
  String repoRefreshSemantic(String name) {
    return '$name, aggiorna';
  }

  @override
  String repoUpdateAllSemantic(String name, int count) {
    return '$name, aggiorna tutto ($count)';
  }

  @override
  String repoRemoveSemantic(String name) {
    return '$name, rimuovi';
  }

  @override
  String sourceUpdateSemantic(String name) {
    return '$name, aggiornamento';
  }

  @override
  String sourceUninstallSemantic(String name) {
    return '$name, disinstalla';
  }

  @override
  String sourceInstallSemantic(String name) {
    return '$name, installa';
  }

  @override
  String sourceSettingsSemantic(String name) {
    return '$name, impostazioni';
  }

  @override
  String sourceRemoveSemantic(String name) {
    return '$name, rimuovi';
  }

  @override
  String sourceEnabledSemantic(String name, String state) {
    return '$name, $state';
  }

  @override
  String titleInstalledCount(String title, int count) {
    return '$title, $count installato';
  }

  @override
  String titleCheckUpdatesSemantic(String title) {
    return '$title, controlla gli aggiornamenti';
  }

  @override
  String titleRemoveRepoSemantic(String title) {
    return '$title, rimuovi repository';
  }

  @override
  String titleApplyUpdatesSemantic(String title, String what) {
    return '$title, applica $what';
  }

  @override
  String get oneUpdate => '1 aggiornamento';

  @override
  String nUpdates(int count) {
    return '$count aggiornamenti';
  }

  @override
  String percentRead(int percent) {
    return '$percent% letto';
  }

  @override
  String get couldntLoadDownloadOptions =>
      'Impossibile caricare le opzioni di download';

  @override
  String selectedEpisodesOfTotal(int selected, int total) {
    return '$selected di $total episodi';
  }

  @override
  String episodeSemantic(int number) {
    return 'Sinonimi $number';
  }

  @override
  String get textColour => 'Colore del testo';

  @override
  String get textOpacity => 'Opacità del testo';

  @override
  String get outlineStyle => 'Stile di contorno';

  @override
  String get ownStylingKept =>
      'I sottotitoli con uno stile proprio lo mantengono finché i sottotitoli con stile sono attivi';

  @override
  String get outlineColour => 'Sotto il colore';

  @override
  String get outlineWidth => 'Larghezza del contorno';

  @override
  String get positionTop => 'Superiore';

  @override
  String get positionBottom => 'Metter il fondo a';

  @override
  String get subtitleSize => 'Misurare';

  @override
  String get colourWhite => 'Bianco';

  @override
  String get colourYellow => 'Giallo';

  @override
  String get colourGreen => 'Verde';

  @override
  String get colourRed => 'Rosso';

  @override
  String get colourBlack => 'Nero';

  @override
  String get tapToDownloadFont => 'Tocca per scaricare';

  @override
  String get subtitleOutlineNone => 'Nessuno';

  @override
  String get subtitleOutlineSoft => 'Ombra morbida';

  @override
  String get subtitleOutlineOutline => 'Schema';

  @override
  String get subtitleOutlineBold => 'Contorno audace';

  @override
  String get subtitleOutlineShadow => 'Ombra proiettata';

  @override
  String get subtitleOutlineGlow => 'Incandescenza';

  @override
  String noSubtitlesFoundFor(String query) {
    return 'Nessun sottotitolo trovato per \"$query\".';
  }

  @override
  String searchFailedWithError(String error) {
    return 'Ricerca non riuscita: $error';
  }

  @override
  String downloadFailedWithError(String error) {
    return 'Download non riuscito: $error';
  }

  @override
  String decreaseDelay(String label) {
    return 'Diminuisci $label';
  }

  @override
  String increaseDelay(String label) {
    return 'Aumenta $label';
  }

  @override
  String alignedDelay(String offset) {
    return 'Allineato $offset';
  }

  @override
  String get subtitleSyncVoiceCaptured =>
      'Voce registrata ✓ — riproduci fino alla visualizzazione dei sottotitoli, quindi tocca Sottotitoli visualizzati. (Nel frattempo puoi chiudere questa finestra.)';

  @override
  String get subtitleSyncTextCaptured =>
      'Sottotitoli acquisiti ✓ — ora tocca \"Voce ascoltata\" quando senti la frase.';

  @override
  String get subtitleSyncHint =>
      'Sincronizzazione automatica: tocca quando SENTI una battuta, poi quando appare il suo SOTTOTITOLO.';

  @override
  String get voiceHeard => 'Voce udita';

  @override
  String get subtitleSeen => 'Sottotitolo visualizzato';

  @override
  String get contrast => 'Contrasto';

  @override
  String get saturation => 'Saturazione';

  @override
  String get gamma => 'Gamma';

  @override
  String get hue => 'Tinta';

  @override
  String get drm => 'DRM';

  @override
  String get sourceFallback => 'Fonte';

  @override
  String get expandAll => 'Espandi tutto';

  @override
  String downloadedSummary(int count, String size) {
    return '$count scaricati · $size';
  }

  @override
  String ofTotalDownloaded(int done, int total) {
    return '$done di $total';
  }

  @override
  String episodesDownloadedOfTotal(int done, int total) {
    return '$done di $total scaricati';
  }

  @override
  String removeAllEpisodesOfShow(int count, String title) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count episodes',
      one: '1 episode',
    );
    return 'Rimuovere tutti gli $_temp0 di \"$title\" da questo dispositivo?';
  }

  @override
  String get mangaChaptersYouDownloadAppearHere =>
      'I capitoli del manga che scarichi appaiono qui';

  @override
  String get parallelDownloadsSubtitle =>
      'Quanti episodi vengono scaricati contemporaneamente? I capitoli vengono sempre scaricati uno alla volta.';

  @override
  String get connectionsPerDownloadSubtitle =>
      'Segmenta le connessioni utilizzate da un episodio e le pagine caricate simultaneamente in un capitolo. Un valore più alto indica maggiore velocità e più dati caricati contemporaneamente.';

  @override
  String get savingToYourFolder => 'Salvataggio nella tua cartella…';

  @override
  String get notAvailableOfflineYet => 'Non ancora disponibile offline';

  @override
  String get downloadFileGone =>
      'That file is gone — it may have been deleted outside the app';

  @override
  String get downloadQueued => 'In coda';

  @override
  String get downloadPreparing => 'Preparazione…';

  @override
  String get downloadFinalizing => 'Processing…';

  @override
  String downloadPausedProgress(int percent) {
    return 'In pausa · $percent%';
  }

  @override
  String downloadProgressPercent(int percent) {
    return '$percent%';
  }

  @override
  String downloadProgressPercentOfSize(int percent, String size) {
    return '$percent% di $size';
  }

  @override
  String get downloadCanceled => 'Annullato';

  @override
  String get downloadFailedStatus => 'Fallito';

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
  String get mangaDownloads => 'Download di manga';

  @override
  String get novelDownloads => 'Download di romanzi';

  @override
  String get downloadingSection => 'Scaricamento';

  @override
  String stopAllCount(int count) {
    return 'Ferma tutto ($count)';
  }

  @override
  String clearFailedCount(int count) {
    return 'Cancellazione fallita ($count)';
  }

  @override
  String stopDownloadingBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count queued chapters',
      one: '1 queued chapter',
    );
    return 'Annulla $_temp0. I capitoli già scaricati vengono mantenuti.';
  }

  @override
  String clearedFailedCount(int count) {
    return 'Cancellazione $count fallita';
  }

  @override
  String chapterPagesProgress(int done, int total) {
    return '$done/$total pagine';
  }

  @override
  String showTitleQueued(String title) {
    return '$title · In coda';
  }

  @override
  String showTitleDownloading(String title) {
    return '$title · Download in corso…';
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
    return 'Rimuovere tutti gli $_temp0 di \"$title\" da questo dispositivo?';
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
  String get deleteAllEpisodesTooltip => 'Elimina tutti gli episodi';

  @override
  String get deleteAllChaptersTooltip => 'Elimina tutti i capitoli';

  @override
  String get cancelDownloadTooltip => 'Annulla';

  @override
  String get removeDownloadTooltip => 'Rimuovere';

  @override
  String get positionLabel => 'Posizione';

  @override
  String get relativeTomorrow => 'Domani';

  @override
  String get scheduleSlotMorning => 'Mattina';

  @override
  String get scheduleSlotAfternoon => 'Pomeriggio';

  @override
  String get scheduleSlotEvening => 'Sera';

  @override
  String get scheduleSlotLateNight => 'TARDI NOTTE';

  @override
  String get nothingAiringOnThisDay =>
      'Nessun programma in onda in questa giornata.';

  @override
  String get nothingReleasingOnThisDay => 'Nessuna uscita prevista per oggi.';

  @override
  String get noneOfFollowedAirOnThisDay =>
      'Nessuno degli anime che segui va in onda in questo giorno.';

  @override
  String get scheduleAired => 'Trasmesso';

  @override
  String get scheduleLive => '● IN DIRETTA';

  @override
  String get scheduleSoon => 'Presto';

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
  String get scheduleNounAiring => 'Messa in onda';

  @override
  String get scheduleNounReleasing => 'Rilasciando';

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
    return 'Oggi, $date';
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
      'Incolla l\'URL di base del repository: l\'app troverà automaticamente il file index. Funziona anche un link diretto a index.pb o index.json.';

  @override
  String get pasteRepoBaseUrlTsundoku =>
      'Incolla l\'URL base del repo — l\'app trova da sé il file indice. Funziona anche un link diretto a index.pb o index.json.';

  @override
  String get pasteRepoBaseUrlIReader =>
      'Incolla l\'URL di base del repo: l\'app trova da sola il suo index.min.json. Funziona anche un link diretto a index.min.json.';

  @override
  String get pasteRepoBaseUrlAniyomi =>
      'Incolla l\'URL di base del repository: l\'app aggiunge automaticamente \"/index.min.json\".';

  @override
  String get pasteRepoBaseUrlAniyomiTv =>
      'Incolla l\'URL base del repository: l\'app aggiunge automaticamente \"/index.min.json\".';

  @override
  String get pasteRepoIndexJsonUrl =>
      'Incolla l\'URL del file index.json del repository, ovvero il file JSON che elenca tutte le sorgenti presenti nel repository, non l\'URL di un singolo file .js di un provider.';

  @override
  String get pasteRepoIndexJsonUrlShort =>
      'Incolla l\'URL del file index.json del repository.';

  @override
  String get pasteCloudStreamRepoUrlFull =>
      'Incolla l\'URL di un repository CloudStream: l\'app caricherà tutte le fonti elencate.';

  @override
  String get youCanAddRepoBackLater =>
      'Potrai aggiungere nuovamente il repository in seguito.';

  @override
  String get failedToLoad => 'Impossibile caricare';

  @override
  String failedToLoadError(String error) {
    return 'Impossibile caricare: $error';
  }

  @override
  String get noSourceLoaded =>
      'Nessuna sorgente caricata: l\'estensione potrebbe essere incompatibile o il download potrebbe non essere riuscito.';

  @override
  String get repoAdded => 'Repository aggiunto.';

  @override
  String repoAddedWithSources(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'sources',
      one: 'source',
    );
    return 'Repository aggiunto — $count $_temp0';
  }

  @override
  String repoAddedWithSourcesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'sources',
      one: 'source',
    );
    return 'Repository aggiunto — $count $_temp0 disponibili. Installa quelli che desideri.';
  }

  @override
  String get upToDate => 'Aggiornato';

  @override
  String updatedNSources(int count) {
    return 'Aggiornato $count fonte(i)';
  }

  @override
  String get enterManifestUrl => 'Inserisci l\'URL del manifesto.';

  @override
  String get approve => 'Approvare';

  @override
  String get changePhoto => 'Cambia foto';

  @override
  String get typingIsAPain => 'Scrivere è una seccatura?';

  @override
  String get dontHaveAnAccount => 'Non hai un account?';

  @override
  String get signUp => 'Iscrizione';

  @override
  String get resetLinkSent =>
      'Il link per reimpostare la casella di posta è stato inviato: controlla la tua email (e anche la cartella spam).';

  @override
  String get codeExpired => 'Codice scaduto';

  @override
  String get somethingWentWrong => 'Qualcosa è andato storto';

  @override
  String get pairingCodeTimedOut =>
      'Il codice di abbinamento è scaduto. Richiedine uno nuovo.';

  @override
  String get couldntStartPairing =>
      'Impossibile avviare l\'associazione: verifica la connessione.';

  @override
  String get approvalFailed => 'Approvazione non riuscita. Riprova.';

  @override
  String get pickAtLeastOneTracker => 'Scegli almeno un tracker connesso.';

  @override
  String get sendFailedTryAgain => 'Invio non riuscito. Riprova.';

  @override
  String get signUpFailed => 'Registrazione non riuscita';

  @override
  String get invalidEmailOrPassword => 'Email o password non valide';

  @override
  String get authenticationFailed => 'Autenticazione non riuscita';

  @override
  String get couldNotReconnect => 'Impossibile riconnettersi';

  @override
  String get couldntUpdatePhoto => 'Impossibile aggiornare la foto';

  @override
  String welcomeToApp(String appName) {
    return 'Benvenuto in $appName';
  }

  @override
  String onboardingTvSubtitle(String appName) {
    return '$appName include sorgenti predefinite, quindi i contenuti sono subito pronti. Puoi aggiungere altri repository in qualsiasi momento da Impostazioni → Provider.';
  }

  @override
  String get onboardingBuiltInReady =>
      'Le sorgenti predefinite sono pronte da guardare, leggere e ascoltare';

  @override
  String get onboardingAddMoreAnytime =>
      'Aggiungi altri repository quando vuoi';

  @override
  String get onboardingManageProviders =>
      'Gestisci le sorgenti in qualsiasi momento da Impostazioni → Provider';

  @override
  String get providersWaitingInSettings =>
      'Aggiungi una fonte ora, oppure dai prima un\'occhiata in giro: la sezione Provider è sempre disponibile nelle Impostazioni.';

  @override
  String get bufferSizeLow => 'Basso (32 MB) — bassa RAM / TV';

  @override
  String get bufferSizeDefault => 'Predefinito (128 MB)';

  @override
  String get bufferSizeHigh => 'Alta (512 MB) — più fluido';

  @override
  String get bufferLengthLow => 'Basso (15s) — bassa RAM / TV';

  @override
  String get bufferLengthDefault => 'Predefinito (60 secondi)';

  @override
  String get bufferLengthHigh => 'Alto (120) — più fluido';

  @override
  String get bufferLengthMax => 'Massimo (300 secondi) — il più lungo';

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
    return 'Nessuna estensione corrisponde a \"$query\".';
  }

  @override
  String noCloudStreamReposAddedYetTap(String add) {
    return 'Nessun repository CloudStream aggiunto finora.\nTocca $add per aggiungerne uno.';
  }

  @override
  String noCloudStreamReposAddedYetPress(String add) {
    return 'Nessun repository CloudStream aggiunto finora.\nPremi $add per aggiungerne uno.';
  }

  @override
  String noProvidersMatchQuery(String query) {
    return 'Nessun provider corrisponde a \"$query\".';
  }

  @override
  String noInstalledProvidersMatchQuery(String query) {
    return 'Nessun provider installato corrisponde a \"$query\".';
  }

  @override
  String noReposAddedYetTap(String add) {
    return 'Nessun repository aggiunto finora.\nTocca $add per aggiungerne uno.';
  }

  @override
  String noReposAddedYetPress(String add) {
    return 'Nessun repository aggiunto finora.\nPremi $add per aggiungerne uno.';
  }

  @override
  String get showingEveryInstalledProvider =>
      'Mostra tutti i provider installati';

  @override
  String get showingMangaNovelProviders =>
      'Visualizzazione dei fornitori di manga e romanzi';

  @override
  String get mangaNovelOnly => 'Solo manga e romanzi';

  @override
  String get showAllProviders => 'Mostra tutto';

  @override
  String get noMangaNovelProvidersInstalled =>
      'Nessun fornitore di manga/romanzi installato.';

  @override
  String alreadyInstalledSourcesFromRepoStay(String name) {
    return 'Le sorgenti già installate da \"$name\" rimangono installate.';
  }

  @override
  String get pluginIndexPasteHelp =>
      'Incolla l\'URL di un indice di plugin: un array JSON di voci di plugin (id, nome, sito, lingua, versione, url, iconUrl).';

  @override
  String get loadingTrailer => 'Caricamento del rimorchio…';

  @override
  String get trailerUnavailable => 'Trailer non disponibile';

  @override
  String get decoderHardwareRecommended => 'Hardware+ (consigliato)';

  @override
  String get decoderHardwareFaster => 'Hardware (più veloce)';

  @override
  String get decoderSoftwareCompatible => 'Software (più compatibile)';

  @override
  String get decoderAuto => 'AUTO';

  @override
  String get rendererAutoRecommended => 'Automatico (consigliato)';

  @override
  String get rendererGpuStandard => 'GPU — renderer standard';

  @override
  String get rendererGpuNextExperimental => 'GPU Next — Vulkan, sperimentale';

  @override
  String get rendererMediacodecEmbed =>
      'MediaCodec Embed — risolve il problema del video nero';

  @override
  String get shaderStyleSharpenClean => 'Nitidezza: sorgenti 1080p pulite';

  @override
  String get shaderStyleDeblurSoft => 'De-blur — fonti sfocate/morbide';

  @override
  String get shaderStyleDenoiseGrainy =>
      'Riduzione del rumore: granuloso/compresso';

  @override
  String get shaderTierMidLight => 'GPU di fascia media: leggera e fluida';

  @override
  String get shaderTierHighHeavy =>
      'GPU di fascia alta: più pesante, più nitida';

  @override
  String get closeConfirmDoubleBackLabel => 'Indietro due volte per uscire';

  @override
  String get closeConfirmAskLabel =>
      'Conferma di chiusura: chiedi prima di uscire';

  @override
  String get closeConfirmExitImmediatelyLabel =>
      'Chiudi direttamente — esci immediatamente';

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
  String get danmakuComments => 'Commenti danmaku';

  @override
  String get danmakuCommentsSubtitle =>
      'Commenti scorrevoli sopra il video. Disattivato per impostazione predefinita; mai mostrato per i profili Bambini o in modalità incognito.';

  @override
  String get danmakuCommentsUnavailableSubtitle =>
      'Non disponibile per i profili Bambini, in modalità incognito o prima che il tuo profilo venga caricato.';

  @override
  String get danmakuNoSourceSubtitle =>
      'Nessuna fonte di commenti è ancora disponibile, quindi danmaku non può essere attivato.';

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
  String get bufferSectionPrefetch => 'Precaricamento link & pre-caching';

  @override
  String get cacheNextEpisodeEarly => 'Cache next episode early';

  @override
  String get cacheNextEpisodeEarlyDescription =>
      'Get the next episode ready near the end of this one so it starts faster. Uses a little data.';

  @override
  String nextUpHeader(int seconds) {
    return 'PROSSIMO · ${seconds}s';
  }

  @override
  String nextUpEpisodePrefix(String number) {
    return 'Ep $number';
  }

  @override
  String get nextEpisodeCountdown => 'Conto alla rovescia episodio successivo';

  @override
  String get showNextEpisodePopup => 'Mostra popup Episodio successivo';

  @override
  String get showNextEpisodePopupDescription =>
      'Show a countdown card near the end of an episode, before the next one starts. Needs autoplay next.';

  @override
  String remainingMinutesLeft(int minutes) {
    return '${minutes}m rimasti';
  }

  @override
  String remainingHoursMinutesLeft(int hours, int minutes) {
    return '${hours}h ${minutes}m rimasti';
  }

  @override
  String remainingHoursLeft(int hours) {
    return '${hours}h rimaste';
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
  String get suggestedRepositories => 'Repository suggeriti';

  @override
  String get suggestedRepoAlreadyAdded => 'Aggiunto';

  @override
  String get suggestedRepoContainsNsfw => 'Contiene 18+';

  @override
  String get suggestedRepoNsfwUnmarked => '18+ non contrassegnato';

  @override
  String get suggestedKindStreaming => 'Streaming';

  @override
  String get suggestedKindManga => 'Manga';

  @override
  String get suggestedKindNovel => 'Romanzo';

  @override
  String get suggestedGroupIndonesia => 'Indonesiano';

  @override
  String get suggestedGroupArabic => 'Arabo';

  @override
  String get suggestedGroupFrench => 'Francese';

  @override
  String get suggestedGroupItalian => 'Italiano';

  @override
  String get suggestedGroupGerman => 'Tedesco';

  @override
  String get suggestedGroupUkrainian => 'Ucraino';

  @override
  String get suggestedGroupTurkish => 'Turco';

  @override
  String get suggestedGroupPortuguese => 'Portoghese';

  @override
  String get suggestedGroupSpanish => 'Spagnolo';

  @override
  String get suggestedGroupHindi => 'Hindi';

  @override
  String get suggestedGroupBengali => 'Bengalese';

  @override
  String get suggestedGroupNordic => 'Nordico';

  @override
  String get suggestedGroupGeneral => 'Generale';

  @override
  String get suggestedGroupSpecial => 'Speciale';

  @override
  String get suggestedAddons => 'Componenti aggiuntivi suggeriti';

  @override
  String get suggestedStremioFunctionCatalog => 'Cataloghi';

  @override
  String get suggestedStremioFunctionStream => 'Stream';

  @override
  String get suggestedStremioFunctionSubtitles => 'Sottotitoli';

  @override
  String get suggestedStremioFunctionMeta => 'Metadati';

  @override
  String get suggestedStremioConfigurable => 'Configurabile';

  @override
  String get suggestedStremioFreemium => 'Freemium';

  @override
  String get suggestedStremioPrivacyNote =>
      'I componenti aggiuntivi vedono le tue richieste e il tuo indirizzo IP. Installa solo componenti di cui ti fidi.';

  @override
  String get suggestedGroupVietnamese => 'Vietnamita';

  @override
  String get suggestedRepoCheckAvailability => 'Verifica disponibilità';

  @override
  String get suggestedRepoChecking => 'Verifica in corso…';

  @override
  String get suggestedRepoAvailable => 'Disponibile';

  @override
  String get suggestedRepoUnavailable => 'Non disponibile';

  @override
  String get suggestedRepoAvailabilityUnknown => 'Disponibilità sconosciuta';

  @override
  String get communityExtensionsTitle => 'Estensioni della community';

  @override
  String get communityExtensionsUnverifiedNotice =>
      'Non verificate: le estensioni della community non sono controllate da Hutatsu e non si installano mai automaticamente. Scarica e installa solo quelle che scegli, una alla volta.';

  @override
  String get communityExtensionUnverified => 'Non verificata';

  @override
  String get communityExtensionDownloadInstall => 'Scarica e installa';

  @override
  String communityExtensionConfirmTitle(String name) {
    return 'Installare $name?';
  }

  @override
  String get communityExtensionConfirmBody =>
      'Questa estensione della community non è verificata. Hutatsu ha controllato solo l\'hash del pacchetto, la coerenza della firma e una scansione di base. Continua solo se ti fidi del suo repository di origine.';

  @override
  String get communityCatalogFailed =>
      'Impossibile caricare il catalogo della community.';

  @override
  String get communityCatalogEmpty =>
      'Nessuna estensione della community da mostrare.';

  @override
  String get communityCatalogHidden =>
      'Le estensioni della community non sono disponibili per questo profilo.';

  @override
  String communityQuarantinedCount(int count) {
    return '$count in quarantena dopo la scansione di base';
  }

  @override
  String communityHiddenNsfwCount(int count) {
    return '$count nascoste dal filtro 18+';
  }

  @override
  String get communityBlockScanPending => 'In attesa della scansione di base';

  @override
  String get communityBlockSignerChanged =>
      'Chiave di firma cambiata — installazione bloccata';

  @override
  String get communityBlockSignerUnchecked =>
      'Coerenza della firma non ancora verificata';

  @override
  String get communityBlockHashMissing =>
      'Hash del pacchetto mancante — installazione bloccata';

  @override
  String get communityBlockInstallerUnavailable =>
      'Programma di installazione non ancora disponibile';

  @override
  String get communityBlockNsfw => 'Nascosto dal filtro 18+';

  @override
  String get communityScanPassed => 'Scansione di base superata';

  @override
  String get communityHashPresent => 'Hash elencato';

  @override
  String get communitySignerConsistent => 'Firma coerente';

  @override
  String get nuvioPlugins => 'Plugin Nuvio';

  @override
  String get nuvioAddRepository => 'Aggiungi repository';

  @override
  String get nuvioRepositoryUrl => 'URL del manifest del repository';

  @override
  String get nuvioPrivacyNote =>
      'Gli scraper Nuvio sono codice di terze parti. Funzionano solo quando li attivi, vedono i titoli che riproduci e possono contattare i propri server. Attiva solo scraper di cui ti fidi.';

  @override
  String get nuvioScrapersEnabled => 'Attiva gli scraper Nuvio';

  @override
  String get nuvioNoRepositories =>
      'Nessun repository ancora. Aggiungine uno per iniziare.';

  @override
  String get nuvioRepositoryAdded => 'Repository aggiunto';

  @override
  String get nuvioRepositoryRemoved => 'Repository rimosso';

  @override
  String get nuvioRepositoryRefreshed => 'Repository aggiornato';

  @override
  String get nuvioDisabledByRepository => 'Disattivato dal repository';

  @override
  String get nuvioLimited => 'Limitato';

  @override
  String get nuvioOwnSettingsUnsupported =>
      'Impostazioni proprie non ancora supportate';

  @override
  String get nuvioRequestFailed => 'Richiesta Nuvio non riuscita';

  @override
  String get nuvioInstallInvalidUrl =>
      'Inserisci un URL di manifest https pubblico.';

  @override
  String get nuvioInstallNoUsableScrapers =>
      'Quel manifest non elenca scraper utilizzabili.';

  @override
  String get nuvioInstallScraperDisabled =>
      'Questo scraper è disattivato dal suo repository.';

  @override
  String get nuvioInstallNotManifest =>
      'Quell\'URL non ha restituito un manifest di plugin Nuvio.';

  @override
  String get nuvioInstallNotRepositoryManifest =>
      'Quell\'URL non è un manifest di repository di plugin Nuvio.';

  @override
  String get nuvioInstallStremioManifest =>
      'Quell\'URL non è un manifest di repository di plugin Nuvio. I manifest di addon in stile Stremio appartengono agli addon Stremio.';

  @override
  String get nuvioInstallOnlyPublicHttps =>
      'È possibile aggiungere solo URL https pubblici.';

  @override
  String get nuvioInstallRateLimited =>
      'L\'host sta limitando le richieste. Riprova più tardi.';

  @override
  String get nuvioInstallTimedOut => 'La richiesta è scaduta.';

  @override
  String get nuvioInstallFileTooLarge => 'Quel file è troppo grande.';

  @override
  String nuvioInstallHttpStatus(int status) {
    return 'L\'host ha risposto HTTP $status.';
  }

  @override
  String get nuvioInstallRequestFailed => 'La richiesta non è riuscita.';

  @override
  String get nuvioInstallTooManyRedirects => 'Troppi reindirizzamenti.';

  @override
  String get hayaseInstallNotIndex =>
      'Quell\'URL non ha restituito un indice di estensioni Hayase.';

  @override
  String get hayaseInstallInvalidUrl =>
      'Inserisci un URL pubblico https di indice Hayase.';

  @override
  String hayaseInstallNoSupportedFiltered(int count) {
    return 'Quell\'indice non elenca estensioni supportate ($count filtrate: sono supportate solo le estensioni torrent; NZB, sottotitoli e WebSeed no).';
  }

  @override
  String get hayaseInstallNoSupported =>
      'Quell\'indice non elenca estensioni supportate.';

  @override
  String get hayaseInstallRefreshKept =>
      'Quell\'indice non è stato aggiornato; la copia installata è stata mantenuta.';

  @override
  String get hayaseInstallRepositoryRemoved =>
      'Questo repository è stato rimosso.';

  @override
  String get hayaseInstallExtensionGone =>
      'Questa estensione non è più nel repository.';

  @override
  String get hayaseInstallFlaggedToggleOff =>
      'Questa estensione è contrassegnata 18+ e l\'interruttore delle fonti 18+ è spento.';

  @override
  String get hayaseInstallCodeTooLarge =>
      'Il codice dell\'estensione è troppo grande.';

  @override
  String get hayaseInstallNoSourceExport =>
      'Questa estensione non esporta una sorgente Hayase.';

  @override
  String get hayaseInstallOnlyPublicHttps =>
      'È possibile aggiungere solo URL https pubblici.';

  @override
  String get hayaseInstallRateLimited =>
      'L\'host sta limitando le richieste. Riprova più tardi.';

  @override
  String get hayaseInstallTimedOut => 'La richiesta è scaduta.';

  @override
  String get hayaseInstallFileTooLarge => 'Quel file è troppo grande.';

  @override
  String hayaseInstallHttpStatus(int status) {
    return 'L\'host ha risposto HTTP $status.';
  }

  @override
  String get hayaseInstallRequestFailed => 'La richiesta non è riuscita.';

  @override
  String get hayaseInstallTooManyRedirects => 'Troppi reindirizzamenti.';

  @override
  String get seanimeInstallInvalidUrl =>
      'Inserisci un URL https pubblico di marketplace o manifest.';

  @override
  String get seanimeInstallNotMarketplace =>
      'Quell\'URL non ha restituito un marketplace Seanime.';

  @override
  String seanimeInstallNoSupportedFiltered(int count) {
    return 'Quel marketplace non elenca estensioni supportate ($count filtrate: sono supportati solo provider di streaming online e manga).';
  }

  @override
  String get seanimeInstallNoSupported =>
      'Quel marketplace non elenca estensioni supportate.';

  @override
  String get seanimeInstallNotManifest =>
      'Quell\'URL non ha restituito un manifest di estensione Seanime.';

  @override
  String get seanimeInstallManifestRefreshKept =>
      'Quel manifest non è stato aggiornato; la copia installata è stata mantenuta.';

  @override
  String get seanimeInstallMarketplaceRefreshKept =>
      'Quel marketplace non è stato aggiornato; la copia installata è stata mantenuta.';

  @override
  String get seanimeInstallRepositoryRemoved =>
      'Questo repository è stato rimosso.';

  @override
  String get seanimeInstallExtensionGone =>
      'Questa estensione non è più nel repository.';

  @override
  String seanimeInstallUnsupportedLanguage(String detail) {
    return 'Linguaggio di estensione non supportato: $detail.';
  }

  @override
  String get seanimeInstallFlaggedToggleOff =>
      'Questa estensione è contrassegnata 18+ e l\'interruttore delle fonti 18+ è spento.';

  @override
  String get seanimeInstallManifestNotJson =>
      'Il manifest dell\'estensione non è JSON valido.';

  @override
  String get seanimeInstallCodeTooLarge =>
      'Il codice dell\'estensione è troppo grande.';

  @override
  String seanimeInstallUnsupportedType(String detail) {
    return 'Tipo di estensione Seanime non supportato: $detail. Sono supportati solo provider di streaming online e manga.';
  }

  @override
  String get seanimeInstallUnsupportedTypeUnknown =>
      'Tipo di estensione Seanime non supportato.';

  @override
  String get seanimeInstallManifestTypeMismatch =>
      'Il tipo del manifest dell\'estensione non corrisponde alla sua voce nel marketplace.';

  @override
  String get seanimeInstallManifestNoId =>
      'Il manifest dell\'estensione non ha un id.';

  @override
  String get seanimeInstallManifestIdMismatch =>
      'L\'id del manifest dell\'estensione non corrisponde alla sua voce nel marketplace.';

  @override
  String get seanimeInstallManifestNoCode =>
      'Il manifest dell\'estensione non contiene codice.';

  @override
  String get seanimeInstallCodeUrlNotPublicHttps =>
      'L\'URL del codice dell\'estensione non è un URL https pubblico.';

  @override
  String get seanimeInstallOnlyPublicHttps =>
      'È possibile aggiungere solo URL https pubblici.';

  @override
  String get seanimeInstallRateLimited =>
      'L\'host sta limitando le richieste. Riprova più tardi.';

  @override
  String get seanimeInstallTimedOut => 'La richiesta è scaduta.';

  @override
  String get seanimeInstallFileTooLarge => 'Quel file è troppo grande.';

  @override
  String seanimeInstallHttpStatus(int status) {
    return 'L\'host ha risposto HTTP $status.';
  }

  @override
  String get seanimeInstallRequestFailed => 'La richiesta non è riuscita.';

  @override
  String get seanimeInstallTooManyRedirects => 'Troppi reindirizzamenti.';

  @override
  String get shosetsuInstallInvalidUrl =>
      'Inserisci un URL https pubblico di repository Shosetsu.';

  @override
  String get shosetsuInstallNoUsable =>
      'Quel repository non elenca estensioni Shosetsu utilizzabili.';

  @override
  String get shosetsuInstallRefreshKept =>
      'Quel repository non è stato aggiornato; la copia installata è stata mantenuta.';

  @override
  String get shosetsuInstallRepositoryRemoved =>
      'Questo repository è stato rimosso.';

  @override
  String get shosetsuInstallExtensionGone =>
      'Questa estensione non è più nel repository.';

  @override
  String shosetsuInstallLibraryVersionUnsupported(
    String version,
    String supported,
  ) {
    return 'Questa estensione richiede la libreria Shosetsu $version; questo host supporta $supported.';
  }

  @override
  String get shosetsuInstallFlaggedToggleOff =>
      'Questa estensione è contrassegnata 18+ e l\'interruttore delle fonti 18+ è spento.';

  @override
  String get shosetsuInstallExtensionHashMismatch =>
      'L\'estensione scaricata non corrisponde al suo hash dichiarato.';

  @override
  String get shosetsuInstallLibraryHashMismatch =>
      'La libreria scaricata non corrisponde al suo hash dichiarato.';

  @override
  String get shosetsuInstallNoUsableDownloadUrl =>
      'Questa estensione non ha un URL di download utilizzabile.';

  @override
  String get shosetsuInstallNoHeader =>
      'Questa estensione non ha un header Shosetsu.';

  @override
  String get shosetsuInstallHeaderIncomplete =>
      'L\'header dell\'estensione non dichiara id, versione e versione della libreria.';

  @override
  String get shosetsuInstallHeaderIdMismatch =>
      'L\'id dell\'header dell\'estensione non corrisponde all\'indice.';

  @override
  String get shosetsuInstallHeaderVersionMismatch =>
      'La versione dell\'header dell\'estensione non corrisponde all\'indice.';

  @override
  String get shosetsuInstallHeaderLibraryVersionMismatch =>
      'La versione della libreria dell\'header dell\'estensione non corrisponde all\'indice.';

  @override
  String shosetsuInstallMissingLibrary(String detail) {
    return 'MissingExtensionLibrary: $detail';
  }

  @override
  String get shosetsuInstallNotIndex =>
      'Quell\'URL non ha restituito un indice di repository Shosetsu.';

  @override
  String get shosetsuInstallOnlyPublicHttps =>
      'È possibile aggiungere solo URL https pubblici.';

  @override
  String get shosetsuInstallRateLimited =>
      'L\'host sta limitando le richieste. Riprova più tardi.';

  @override
  String get shosetsuInstallTimedOut => 'La richiesta è scaduta.';

  @override
  String get shosetsuInstallFileTooLarge => 'Quel file è troppo grande.';

  @override
  String shosetsuInstallHttpStatus(int status) {
    return 'L\'host ha risposto HTTP $status.';
  }

  @override
  String get shosetsuInstallRequestFailed => 'La richiesta non è riuscita.';

  @override
  String get shosetsuInstallTooManyRedirects => 'Troppi reindirizzamenti.';

  @override
  String nuvioScrapersCount(int count) {
    return '$count scraper';
  }

  @override
  String get stremioDirectoryTitle => 'Directory dei componenti aggiuntivi';

  @override
  String get stremioDirectoryBrowse =>
      'Sfoglia la directory dei componenti aggiuntivi';

  @override
  String get stremioDirectoryNote =>
      'Un elenco ricercabile di componenti aggiuntivi documentati. Nulla viene installato o scaricato finché non tocchi un componente o il suo pulsante Verifica. I badge contrassegnati come sospetti derivano solo dal nome e non sono verificati.';

  @override
  String get stremioDirectorySearchHint => 'Cerca nome o host';

  @override
  String stremioDirectoryCount(int count) {
    return '$count componenti aggiuntivi';
  }

  @override
  String get stremioDirectoryEmpty =>
      'La directory dei componenti aggiuntivi è vuota.';

  @override
  String get stremioDirectoryNoResults =>
      'Nessun componente aggiuntivo corrisponde alla ricerca o al filtro.';

  @override
  String get stremioDirectoryLoadFailed =>
      'Impossibile caricare la directory dei componenti aggiuntivi. Aggiungere un componente tramite URL funziona ancora.';

  @override
  String get stremioDirectoryChipIndonesia => 'Indonesia (dal nome)';

  @override
  String get stremioDirectoryChipSubtitles => 'Sottotitoli (dal nome)';

  @override
  String get stremioDirectoryBadgeRecommended => 'Consigliato';

  @override
  String get stremioDirectoryBadgeAdult => '18+';

  @override
  String get stremioDirectoryBadgeAdultSuspected => '18+ (sospetto)';

  @override
  String get stremioDirectoryBadgeP2p => 'P2P';

  @override
  String get stremioDirectoryBadgeP2pSuspected => 'P2P (sospetto)';

  @override
  String get stremioDirectoryBadgeConfig => 'Richiede configurazione';

  @override
  String get stremioDirectoryBadgeConfigSuspected =>
      'Richiede configurazione (sospetto)';

  @override
  String get stremioDirectoryBadgeOutdated => 'Obsoleto (dal nome)';

  @override
  String get stremioDirectoryCheck => 'Verifica';

  @override
  String get stremioDirectoryPlaceholderTitle => 'Configurazione segnaposto';

  @override
  String get stremioDirectoryPlaceholderBody =>
      'L\'URL documentato di questo componente contiene una configurazione segnaposto vuota, quindi potrebbe non funzionare finché non lo configuri nella sua pagina delle impostazioni. Installarlo comunque?';

  @override
  String get stremioDirectoryInstallAnyway => 'Installa comunque';

  @override
  String get suggestedKindAnimeManga => 'Anime e manga';

  @override
  String get seanimeExtensions => 'Estensioni Seanime';

  @override
  String get seanimeAddMarketplace => 'Aggiungi marketplace';

  @override
  String get seanimeMarketplaceUrl => 'URL marketplace o manifest';

  @override
  String get seanimePrivacyNote =>
      'Le estensioni Seanime sono codice di terze parti. Sono supportati solo provider di streaming online e manga; le voci torrent, plugin e custom-source vengono filtrate. Un\'estensione viene eseguita solo quando la attivi, vede i titoli che cerchi, riproduci o leggi e può contattare i propri server. I contenuti 18+ non sono sempre contrassegnati. Attiva solo estensioni di cui ti fidi.';

  @override
  String get seanimeExtensionsEnabled => 'Attiva estensioni Seanime';

  @override
  String get seanimeNoRepositories =>
      'Nessun marketplace. Aggiungine uno per iniziare.';

  @override
  String get seanimeRepositoryAdded => 'Marketplace aggiunto';

  @override
  String get seanimeRepositoryRemoved => 'Marketplace rimosso';

  @override
  String get seanimeRepositoryRefreshed => 'Marketplace aggiornato';

  @override
  String get seanimeRequestFailed => 'Richiesta Seanime fallita';

  @override
  String seanimeExtensionsCount(int count) {
    return '$count estensioni';
  }

  @override
  String seanimeFilteredCount(int count) {
    return '$count non supportate (torrent/plugin/custom-source)';
  }

  @override
  String seanimeHiddenNsfwCount(int count) {
    return '$count nascoste (interruttore 18+ disattivato)';
  }

  @override
  String get seanimeOnlineStream => 'Streaming online';

  @override
  String get seanimeConfigure => 'Configura estensione';

  @override
  String get seanimeNeedsConfig => 'Richiede configurazione';

  @override
  String get seanimeUnsupportedLanguage => 'Linguaggio non supportato';

  @override
  String get shosetsuExtensions => 'Estensioni Shosetsu';

  @override
  String get shosetsuAddRepository => 'Aggiungi repository';

  @override
  String get shosetsuRepositoryUrl => 'URL base del repository';

  @override
  String get shosetsuPrivacyNote =>
      'Le estensioni Shosetsu sono codice Lua di terze parti. Un\'estensione viene eseguita solo quando la attivi, vede i romanzi che sfogli e leggi e può contattare i propri server. I contenuti 18+ non sono contrassegnati nei repository Shosetsu e alcune estensioni non hanno un hash di integrità da verificare. Attiva solo estensioni fidate.';

  @override
  String get shosetsuExtensionsEnabled => 'Abilita estensioni Shosetsu';

  @override
  String get shosetsuNoRepositories =>
      'Nessun repository. Aggiungine uno per iniziare.';

  @override
  String get shosetsuRepositoryAdded => 'Repository aggiunto';

  @override
  String get shosetsuRepositoryRemoved => 'Repository rimosso';

  @override
  String get shosetsuRepositoryRefreshed => 'Repository aggiornato';

  @override
  String get shosetsuRequestFailed => 'Richiesta Shosetsu non riuscita';

  @override
  String shosetsuExtensionsCount(int count) {
    return '$count estensioni';
  }

  @override
  String shosetsuHiddenNsfwCount(int count) {
    return '$count nascoste (interruttore 18+ disattivato)';
  }

  @override
  String get shosetsuConfigure => 'Configura estensione';

  @override
  String get shosetsuNeedsConfig => 'Ha impostazioni';

  @override
  String shosetsuUnsupportedLibVer(String libVer) {
    return 'Richiede la libreria Shosetsu $libVer';
  }

  @override
  String get shosetsuStaleIndex =>
      'Indice salvato mostrato — aggiornamento non riuscito';

  @override
  String get dexTrustTitle => 'Verifica estensione';

  @override
  String dexTrustFirstInstall(String name) {
    return '$name non è mai stata verificata su questo dispositivo. Il suo repository non dichiara un firmatario o un hash da confrontare, quindi l\'installazione ne registrerà l\'impronta e le modifiche future saranno messe in discussione.';
  }

  @override
  String dexTrustSignerChanged(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name è ora firmata da un firmatario diverso da quello accettato in precedenza (versione $oldVersion a $newVersion). Continua solo se ti aspettavi un cambio di editore.';
  }

  @override
  String dexTrustSignerMissing(String name) {
    return 'Il firmatario di $name non è leggibile, quindi la continuità con la versione accettata non può essere provata.';
  }

  @override
  String dexTrustUnsignedUpdate(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name non ha un firmatario da verificare e il suo file è cambiato in questo aggiornamento (versione $oldVersion a $newVersion). Accettare registrerà la nuova impronta.';
  }

  @override
  String dexTrustHashChangedUpdate(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name è cambiato in questo aggiornamento (versione $oldVersion a $newVersion). Il suo repository non prova il nuovo file, accettare registrerà la nuova impronta.';
  }

  @override
  String dexTrustLegacy(String name) {
    return '$name è stata installata prima che esistesse la verifica e non è mai stata verificata su questo dispositivo. Non verrà caricata finché non la accetti qui.';
  }

  @override
  String dexTrustHashMismatch(String name) {
    return 'Il file di $name su questo dispositivo non corrisponde più all\'impronta accettata. Non verrà caricato finché non accetti il file modificato qui.';
  }

  @override
  String get dexTrustFullAccess =>
      'Le estensioni vengono eseguite con accesso completo nell\'app. La verifica prova solo la continuità, non che un\'estensione sia buona.';

  @override
  String get dexTrustPermissions => 'Permessi dichiarati:';

  @override
  String get dexTrustNoPermissions =>
      'Non è stato possibile leggere permessi dichiarati per questa estensione.';

  @override
  String dexTrustFileHash(String hash) {
    return 'Impronta del file: $hash';
  }

  @override
  String dexTrustSigner(String hash) {
    return 'Impronta del firmatario: $hash';
  }

  @override
  String dexTrustRepo(String repo) {
    return 'Repository: $repo';
  }

  @override
  String get dexTrustAccept => 'Fidati e installa';

  @override
  String get dexTrustRefusedHash =>
      'Bloccato: il file scaricato non corrisponde all\'impronta dichiarata dal suo repository.';

  @override
  String get dexTrustRefusedSigner =>
      'Bloccato: questa estensione non è firmata dal firmatario dichiarato dal suo repository.';

  @override
  String get dexTrustRefusedDowngrade =>
      'Bloccato: non è consentito retrocedere un\'estensione a una versione precedente.';

  @override
  String get dexTrustRefusedUnreadable =>
      'Bloccato: il file dell\'estensione non è leggibile o verificabile.';

  @override
  String get dexTrustRefusedGeneric =>
      'Bloccato dal controllo di fiducia delle estensioni. La versione precedente è stata mantenuta.';

  @override
  String get dexQuarantineTitle => 'Estensioni da verificare';

  @override
  String get dexQuarantineBody =>
      'Queste estensioni sono su questo dispositivo ma non vengono caricate finché non le verifichi una per una.';

  @override
  String get dexQuarantineVerify => 'Verifica';

  @override
  String get dexVerifying => 'Verifica delle estensioni…';

  @override
  String get dexTrustUpdateDeferred =>
      'Alcuni aggiornamenti delle estensioni richiedono la tua verifica in Sorgenti prima di installarsi.';

  @override
  String get dexQuarantineReasonLegacy =>
      'Installata prima che esistesse la verifica; non viene caricata finché non la accetti.';

  @override
  String get dexQuarantineReasonHashMismatch =>
      'Il file è cambiato da quando lo hai accettato; non viene caricato finché non accetti la modifica.';

  @override
  String get dexQuarantineReasonSignerChanged =>
      'Firmata da un firmatario diverso da quello accettato; non viene caricata finché non la accetti.';

  @override
  String get dexQuarantineReasonSignerMissing =>
      'Il firmatario non è leggibile, quindi la continuità non è dimostrabile; non viene caricata finché non la accetti.';

  @override
  String get dexQuarantineReasonUnreadable =>
      'Questo file non è leggibile o verificabile, quindi non può essere caricato. Disinstallalo e reinstallalo dal suo repository.';

  @override
  String get dexQuarantineReasonCorrupt =>
      'I record di verifica non sono leggibili; non viene caricata finché non la accetti di nuovo.';

  @override
  String get indexCacheStale =>
      'Copia salvata visualizzata — aggiornamento non riuscito';

  @override
  String get updateCheckUnknown =>
      'Impossibile controllare gli aggiornamenti — informazioni salvate visualizzate';

  @override
  String get stremioBadgeConfigurationRequired => 'Configurazione richiesta';

  @override
  String get kotatsu => 'Kotatsu';

  @override
  String get addKotatsuRepo => 'Aggiungi repo Kotatsu';

  @override
  String get pasteRepoBaseUrlKotatsu =>
      'Incolla l\'URL base del repo: l\'app trova da sola il suo index.min.json. Funziona anche un link diretto a index.min.json.';

  @override
  String get kotatsuUnsupportedRepo =>
      'Formato di repository Kotatsu non supportato. È supportato solo l’indice classico dei plugin JAR (index.min.json con voci plugin).';

  @override
  String get kotatsuRepoLoadFailed => 'Impossibile caricare questo repository.';

  @override
  String get kotatsuInstallFailed =>
      'Impossibile installare questo plugin. La versione precedente è stata mantenuta.';

  @override
  String kotatsuInstalledSources(int n) {
    return 'Plugin installato: $n fonti. Attiva quelle che vuoi in Installate.';
  }

  @override
  String kotatsuEntrySummary(String version, int manga, int novel) {
    return 'v$version · $manga fonti manga · $novel novel (saltate)';
  }

  @override
  String get kotatsuNoRepos =>
      'Nessun repo Kotatsu aggiunto.\nTocca «Aggiungi repo Kotatsu» per aggiungerne uno.';

  @override
  String get kotatsuNoInstalled => 'Nessuna fonte Kotatsu installata.';

  @override
  String get hayaseExtensions => 'Estensioni Hayase';

  @override
  String get hayaseAddIndex => 'Aggiungi indice';

  @override
  String get hayaseIndexUrl => 'URL indice Hayase';

  @override
  String get hayasePrivacyNote =>
      'Le estensioni Hayase sono codice di terze parti che trova release torrent. Sono supportate solo le estensioni torrent; le voci NZB, sottotitoli e WebSeed vengono filtrate. Un\'estensione si esegue solo quando la attivi, vede i titoli che cerchi e riproduci e può contattare i propri server. La riproduzione torrent è peer-to-peer e richiede prima l\'accettazione dell\'avviso sulla privacy. I contenuti 18+ non sono sempre contrassegnati. Attiva solo estensioni di cui ti fidi.';

  @override
  String get hayaseExtensionsEnabled => 'Attiva estensioni Hayase';

  @override
  String get hayaseNoRepositories =>
      'Nessun indice ancora. Aggiungine uno per iniziare.';

  @override
  String get hayaseRepositoryAdded => 'Indice aggiunto';

  @override
  String get hayaseRepositoryRemoved => 'Indice rimosso';

  @override
  String get hayaseRepositoryRefreshed => 'Indice aggiornato';

  @override
  String get hayaseRequestFailed => 'Richiesta Hayase non riuscita';

  @override
  String hayaseExtensionsCount(int count) {
    return '$count estensioni';
  }

  @override
  String hayaseFilteredCount(int count) {
    return '$count non supportate (NZB/sottotitoli/WebSeed)';
  }

  @override
  String hayaseHiddenNsfwCount(int count) {
    return '$count nascoste (interruttore 18+ disattivato)';
  }

  @override
  String get hayaseAndroidOnly =>
      'Riproduzione e download torrent richiedono il motore torrent Android, che questa piattaforma non ha. Indici ed estensioni possono essere gestiti qui, ma le fonti Hayase non appariranno né verranno riprodotte su questo dispositivo.';

  @override
  String hayaseCredentialOptions(int count) {
    return '$count opzioni credenziali ignorate';
  }

  @override
  String get torrentPrivacyTitle => 'Privacy peer-to-peer';

  @override
  String get torrentPrivacyBody =>
      'I torrent si collegano direttamente ad altre persone (peer). Il tuo indirizzo IP sarà visibile a peer, tracker e DHT, e il dispositivo carica pezzi mentre un torrent viene riprodotto o scaricato. Interrompere la riproduzione, mettere in pausa o annullare un download, disattivare il peer-to-peer o cambiare profilo chiude le connessioni; nulla continua in background dopo. Un download interrotto dalla chiusura dell\'app riprende solo per lo stesso profilo che ha consentito il peer-to-peer, e un download in pausa non riprende mai da solo. Se l\'uso dei torrent è consentito sulla tua rete e secondo la tua legge locale è tua responsabilità. Consentire il peer-to-peer per questo profilo?';

  @override
  String get torrentPrivacyAllow => 'Consenti peer-to-peer';

  @override
  String get torrentPrivacyDecline => 'Non ora';

  @override
  String get torrentPrivacyAllowed =>
      'Peer-to-peer consentito per questo profilo';

  @override
  String get torrentPrivacyOff => 'Peer-to-peer disattivato per questo profilo';

  @override
  String get torrentClearCache => 'Cancella cache torrent';

  @override
  String get torrentCacheCleared => 'Cache torrent cancellata';

  @override
  String get suggestedKindMusic => 'Musica';

  @override
  String get echoExtensions => 'Estensioni Echo';

  @override
  String get echoMusicExtensions => 'Estensioni musicali';

  @override
  String get echoMusicExtensionsAndroidOnly =>
      'Estensioni musicali (solo Android)';

  @override
  String get echoAddIndex => 'Aggiungi indice';

  @override
  String get echoIndexUrl => 'URL indice Echo';

  @override
  String get echoPrivacyNote =>
      'Le estensioni Echo sono codice Android di terze parti con accesso completo all\'app. Sono supportate solo le estensioni musicali; testi, tracker, downloader e voci non musicali sono filtrati. Un\'estensione viene scaricata solo quando la attivi, dopo la conferma di fiducia, e vede i brani cercati e riprodotti. Non viene effettuato alcun accesso e nessuna credenziale viene data alle estensioni, quindi quelle che richiedono un account potrebbero non riprodurre. I contenuti 18+ non sono sempre contrassegnati. Attiva solo estensioni fidate. Sono supportate anche le estensioni testi; toccare Testi invia il brano in riproduzione a un\'estensione testi da te attivata.';

  @override
  String get echoExtensionsEnabled => 'Attiva estensioni Echo';

  @override
  String get echoNoRepositories =>
      'Nessun indice. Aggiungine uno per iniziare.';

  @override
  String get echoRepositoryAdded => 'Indice aggiunto';

  @override
  String get repositoryAlreadyInProfile =>
      'Questo repository è già nel tuo profilo.';

  @override
  String get removeRepositoryLastOwner =>
      'Questo è l\'ultimo profilo che usa questo repository, quindi verrà rimosso da questo dispositivo e le sue estensioni installate verranno disinstallate.';

  @override
  String get removeRepositoryOtherProfilesKeep =>
      'Altri profili usano ancora questo repository, quindi resterà su questo dispositivo con le sue estensioni installate per loro.';

  @override
  String get echoRepositoryRemoved => 'Indice rimosso';

  @override
  String get echoRepositoryRefreshed => 'Indice aggiornato';

  @override
  String get echoRequestFailed => 'Richiesta Echo non riuscita';

  @override
  String get stremioRequestFailed => 'Richiesta Stremio non riuscita';

  @override
  String echoExtensionsCount(int count) {
    return '$count estensioni';
  }

  @override
  String echoFilteredCount(int count) {
    return '$count non supportate (tracker/altro/non musica)';
  }

  @override
  String echoHiddenNsfwCount(int count) {
    return '$count nascoste (interruttore 18+ spento)';
  }

  @override
  String get echoAndroidOnly =>
      'Le estensioni Echo sono codice Android e non possono funzionare su questa piattaforma. Gli indici possono essere gestiti qui, ma le estensioni non si installeranno né riprodurranno su questo dispositivo.';

  @override
  String get echoSearchTracks => 'Cerca brani';

  @override
  String get echoLyrics => 'Testo';

  @override
  String get echoLyricsLoading => 'Caricamento testo…';

  @override
  String get echoLyricsNone => 'Nessun testo trovato per questo brano.';

  @override
  String get echoSearchHint => 'Brano o artista';

  @override
  String get echoNoTracks => 'Nessun brano. Cerca con un\'estensione attiva.';

  @override
  String get echoNoActiveExtensions =>
      'Nessuna estensione Echo attiva. Aggiungi un indice e attivane una sotto.';

  @override
  String get echoInstalled => 'installata';

  @override
  String get echoUpdateExtension => 'Aggiorna estensione';

  @override
  String get echoBrowseCatalog => 'Sfoglia catalogo';

  @override
  String get echoCatalogUnavailable =>
      'Il catalogo non è disponibile per questo profilo.';

  @override
  String get echoCatalogUnsupported =>
      'Questa estensione non ha un catalogo da sfogliare.';

  @override
  String get echoCatalogEmpty => 'Ancora niente qui.';

  @override
  String get echoPlayAll => 'Riproduci tutto';

  @override
  String get echoRadio => 'Radio';

  @override
  String get echoKindTrack => 'Brano';

  @override
  String get echoKindAlbum => 'Album';

  @override
  String get echoKindArtist => 'Artista';

  @override
  String get echoKindPlaylist => 'Playlist';

  @override
  String get echoLibrary => 'Libreria musicale';

  @override
  String get echoFavorites => 'Preferiti';

  @override
  String get echoPlaylists => 'Playlist';

  @override
  String get echoHistory => 'Cronologia di ascolto';

  @override
  String get echoNoFavorites => 'Nessun preferito. Tocca il cuore su un brano.';

  @override
  String get echoNoPlaylists => 'Nessuna playlist.';

  @override
  String get echoNoHistory => 'Nessuna riproduzione.';

  @override
  String get echoCreatePlaylist => 'Nuova playlist';

  @override
  String get echoPlaylistName => 'Nome playlist';

  @override
  String get echoAddToPlaylist => 'Aggiungi alla playlist';

  @override
  String get echoPlayNext => 'Riproduci dopo';

  @override
  String get echoAddToQueue => 'Aggiungi alla coda';

  @override
  String get echoQueue => 'Coda';

  @override
  String get echoShuffle => 'Casuale';

  @override
  String get echoRepeatOff => 'Ripetizione disattivata';

  @override
  String get echoRepeatAll => 'Ripeti tutto';

  @override
  String get echoRepeatOne => 'Ripeti uno';

  @override
  String get echoClearHistory => 'Cancella cronologia';

  @override
  String get echoClearUpcoming => 'Cancella prossimi';

  @override
  String get echoRemoveFromQueue => 'Rimuovi dalla coda';

  @override
  String get echoDeletePlaylist => 'Elimina playlist';

  @override
  String get echoRenamePlaylist => 'Rinomina playlist';

  @override
  String get echoAddFavorite => 'Aggiungi ai preferiti';

  @override
  String get echoRemoveFavorite => 'Rimuovi dai preferiti';

  @override
  String get echoLibraryIncognito =>
      'Modalità in incognito attiva: la cronologia non viene registrata e i salvataggi vengono scartati.';

  @override
  String get echoLibrarySaveFailed =>
      'Impossibile salvare nella libreria musicale.';

  @override
  String get echoRemoveFromPlaylist => 'Rimuovi dalla playlist';

  @override
  String get echoNowPlaying => 'In riproduzione';

  @override
  String get echoOpenPlayer => 'Apri lettore';

  @override
  String get echoResolving => 'Caricamento brano…';

  @override
  String get echoPlaybackError => 'Impossibile riprodurre questo brano.';

  @override
  String get echoSeekBack => 'Indietro di 10 secondi';

  @override
  String get echoSeekForward => 'Avanti di 10 secondi';

  @override
  String get echoLyricsNotFound =>
      'Nessun testo sincronizzato trovato per questo brano.';

  @override
  String get echoLyricsRateLimited =>
      'La ricerca dei testi è limitata. Riprova più tardi.';

  @override
  String get echoLyricsUnavailable =>
      'I testi non sono disponibili al momento.';

  @override
  String get echoLyricsKaraoke => 'Karaoke';

  @override
  String get echoVisualizer => 'Visualizzatore';

  @override
  String get echoSmartQueue => 'Coda intelligente';

  @override
  String get echoUpNext => 'A seguire';

  @override
  String get echoPreviouslyPlayed => 'Riprodotti in precedenza';

  @override
  String get echoMoveUp => 'Sposta su';

  @override
  String get echoMoveDown => 'Sposta giù';

  @override
  String get echoCurrentTrack => 'Brano attuale';

  @override
  String echoQueuePosition(int current, int total) {
    return '$current di $total';
  }

  @override
  String get echoPrevious => 'Precedente';

  @override
  String get echoStop => 'Ferma';

  @override
  String get statistics => 'Statistiche';

  @override
  String get statisticsSubtitle => 'Il tuo Wrapped locale';

  @override
  String statsSinceRecording(String date) {
    return 'Da quando è iniziata la registrazione $date';
  }

  @override
  String get statsLocalOnly =>
      'Salvato solo su questo dispositivo. Nulla viene inviato o sincronizzato.';

  @override
  String get statsPeriodMonth => 'Mese';

  @override
  String get statsPeriodYear => 'Anno';

  @override
  String get statsPeriodAll => 'Tutto';

  @override
  String get statsRecordedTime => 'Tempo registrato';

  @override
  String get statsEstimatedTime => 'Tempo stimato';

  @override
  String get statsUnknownDuration => 'Completato, durata sconosciuta';

  @override
  String statsEpisodesFinished(int count) {
    return 'Episodi completati: $count';
  }

  @override
  String statsChaptersFinished(int count) {
    return 'Capitoli completati: $count';
  }

  @override
  String statsPagesRead(int count) {
    return 'Pagine lette: $count';
  }

  @override
  String statsCurrentStreak(int count) {
    return 'Serie attuale (giorni): $count';
  }

  @override
  String statsLongestStreak(int count) {
    return 'Serie più lunga (giorni): $count';
  }

  @override
  String get statsTopGenre => 'Genere principale';

  @override
  String statsGenreCoverage(int percent) {
    return 'Genere noto per il $percent% del tempo conteggiato';
  }

  @override
  String get statsTopFormat => 'Formato principale';

  @override
  String get statsTopTitle => 'Titolo principale';

  @override
  String get statsNoGenreData => 'Non ancora noto';

  @override
  String get statsEmpty =>
      'Nessuna attività registrata. Guarda o leggi qualcosa e apparirà qui.';

  @override
  String get statsEmptyPeriod =>
      'Nessuna attività registrata in questo periodo.';

  @override
  String get statsLegacyTitle => 'Cronologia su questo dispositivo';

  @override
  String statsLegacyBody(int watch, int read) {
    return '$watch titoli guardati e $read letti sono nella cronologia, inclusi titoli precedenti all\'inizio della registrazione. Il tempo passato non può essere ricostruito, quindi non viene aggiunto ai numeri sopra.';
  }

  @override
  String get statsDownloadsDeferred =>
      'I download non sono ancora inclusi: appartengono a tutto il dispositivo, non a un profilo.';

  @override
  String get statsShareWrapped => 'Condividi Wrapped';

  @override
  String get statsWrappedTitle => 'Il mio Hutatsu Wrapped';

  @override
  String statsInvalidEntries(int count) {
    return '$count record illeggibili sono stati saltati.';
  }

  @override
  String statsDurationSeconds(int count) {
    return '$count s';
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
      'Il tempo registrato conta i secondi di contenuto: la riproduzione fino a 2x conta per intero, quella più veloce al massimo il doppio del tempo reale in totale su tutti i titoli, e i salti non contano. Il tempo manga è stimato a 20 secondi per pagina, al massimo una pagina conteggiata ogni due secondi in totale.';

  @override
  String get statsSharePeriodMonth => 'Periodo: questo mese';

  @override
  String get statsSharePeriodYear => 'Periodo: quest\'anno';

  @override
  String get statsSharePeriodAll => 'Periodo: tutto il tempo registrato';

  @override
  String statsCurrentStreakAllTime(int count) {
    return 'Serie attuale, dall\'inizio (giorni): $count';
  }

  @override
  String statsLongestStreakAllTime(int count) {
    return 'Serie più lunga, dall\'inizio (giorni): $count';
  }

  @override
  String get smartDownloads => 'Download intelligenti';

  @override
  String get smartDownloadsSubtitle =>
      'Tieni automaticamente i prossimi episodi o capitoli dei tuoi titoli, solo per questo profilo.';

  @override
  String smartNextCount(int count) {
    return 'Tieni i prossimi $count';
  }

  @override
  String get smartWifiOnly => 'Solo Wi-Fi';

  @override
  String get smartWifiOnlySubtitle =>
      'I download intelligenti partono solo su una rete non a consumo. Un download in corso non viene fermato se la rete cambia.';

  @override
  String get smartStorageCap => 'Limite di archiviazione intelligente';

  @override
  String get smartNoCap => 'Nessun limite';

  @override
  String smartCapGb(int gb) {
    return '$gb GB';
  }

  @override
  String smartPoolUsage(String used, String cap) {
    return 'Download intelligenti: $used di $cap (quelli manuali non contano)';
  }

  @override
  String smartPoolUsageNoCap(String used) {
    return 'Download intelligenti: $used (quelli manuali non contano)';
  }

  @override
  String get smartDeleteFinished => 'Elimina dopo la visione';

  @override
  String get smartDeleteFinishedSubtitle =>
      'Rimuove i download intelligenti una volta finiti. Quelli fissati e manuali non vengono mai rimossi automaticamente.';

  @override
  String get smartWaitingWifi => 'In attesa del Wi-Fi';

  @override
  String get smartStorageFull =>
      'Archiviazione intelligente piena: elimina manualmente o alza il limite. I download manuali funzionano ancora.';

  @override
  String get smartUnknownSize =>
      'Alcuni download intelligenti hanno dimensione sconosciuta (cartella personalizzata); i nuovi sono in pausa finché non è nota. Elimina il download di dimensione sconosciuta per sbloccare.';

  @override
  String get smartBudget => 'Budget di archiviazione download';

  @override
  String smartBudgetUsage(String used, String budget, String remaining) {
    return 'Tutti i download: $used di $budget ($remaining liberi, anche i manuali contano)';
  }

  @override
  String smartBudgetUsageNoLimit(String used) {
    return 'Tutti i download: $used (anche i manuali contano)';
  }

  @override
  String smartBudgetUnknown(int count) {
    return '$count di dimensione sconosciuta';
  }

  @override
  String get smartBudgetExceeded =>
      'Budget raggiunto — download intelligenti in pausa. Elimina qualcosa tu stesso o alza il budget; nulla viene eliminato automaticamente. I manuali funzionano ancora.';

  @override
  String get smartBudgetUnknownSize =>
      'Alcuni download hanno dimensione sconosciuta; gli intelligenti sono in pausa finché non è nota o il budget viene disattivato. I manuali funzionano ancora. Elimina il download di dimensione sconosciuta per sbloccare.';

  @override
  String get smartCapCorrupt =>
      'Il limite di archiviazione intelligente salvato non è leggibile, quindi i download intelligenti sono in pausa. Usa i pulsanti − / + per impostare un nuovo limite o disattivarlo. I manuali funzionano ancora.';

  @override
  String get smartBudgetCorrupt =>
      'Il budget di download salvato non è leggibile, quindi i download intelligenti sono in pausa. Usa i pulsanti − / + per impostare un nuovo budget o disattivarlo. I download manuali funzionano ancora.';

  @override
  String get smartLimitsNote =>
      'Funziona con l\'app aperta. I capitoli si scaricano uno alla volta in primo piano. Torrent e DASH seguono gli stessi limiti dei download manuali.';

  @override
  String get smartPin => 'Fissa (conserva)';

  @override
  String get smartUnpin => 'Rimuovi fissaggio';

  @override
  String get transferTitle => 'Sposta su un altro dispositivo';

  @override
  String get transferSubtitle =>
      'Libreria, cronologia e profilo tramite il Wi-Fi di casa';

  @override
  String get transferReceiveHere => 'Ricevi su questo dispositivo';

  @override
  String get transferSendFromHere => 'Invia da questo dispositivo';

  @override
  String get transferSendToDevice => 'Invia a un dispositivo che mostra un QR';

  @override
  String get transferReceiveFromDevice =>
      'Ricevi da un dispositivo che mostra un QR';

  @override
  String get transferChooseProfile => 'Profilo da inviare';

  @override
  String get transferSourcesNote =>
      'Estensioni e sorgenti non si spostano. Reinstallale sul nuovo dispositivo. Accessi e token non si spostano mai.';

  @override
  String get transferIncognitoNote =>
      'La modalità in incognito è attiva. La cronologia esistente verrà comunque inviata se continui.';

  @override
  String get transferScanQr => 'Scansiona codice QR';

  @override
  String get transferShowQrHint =>
      'Sull\'altro dispositivo, apri Sposta su un altro dispositivo e scansiona questo codice.';

  @override
  String transferExpiresIn(int seconds) {
    return 'Il codice scade tra $seconds secondi';
  }

  @override
  String get transferWaiting => 'In attesa dell\'altro dispositivo…';

  @override
  String get transferSasTitle => 'Controlla il codice';

  @override
  String transferSasBody(String peer) {
    return 'Entrambi i dispositivi devono mostrare lo stesso codice. Connesso a $peer.';
  }

  @override
  String get transferSasMatch => 'I codici corrispondono';

  @override
  String get transferSasReject => 'I codici non corrispondono';

  @override
  String get transferPreviewTitle => 'Controlla prima di spostare';

  @override
  String transferPreviewNew(int count) {
    return '$count elementi nuovi';
  }

  @override
  String transferPreviewUpdated(int count) {
    return '$count aggiornati da cronologia più recente';
  }

  @override
  String transferPreviewExisting(int count) {
    return '$count già qui';
  }

  @override
  String transferPreviewConflicts(int count) {
    return '$count conflitti lasciati come sono qui';
  }

  @override
  String transferPreviewRejected(int count) {
    return '$count elementi rifiutati';
  }

  @override
  String transferPreviewSettings(int count) {
    return '$count impostazioni differiscono';
  }

  @override
  String get transferApplySettings => 'Applica anche le impostazioni diverse';

  @override
  String get transferTargetProfile => 'Metti gli elementi nel profilo';

  @override
  String transferCreateProfile(String name) {
    return 'Crea profilo $name';
  }

  @override
  String get transferProfileNoPin =>
      'Un profilo spostato arriva senza PIN. Bloccalo di nuovo su questo dispositivo se vuoi.';

  @override
  String get transferCommit => 'Sposta gli elementi qui';

  @override
  String get transferCancel => 'Annulla';

  @override
  String transferWorking(int done, int total) {
    return 'Spostamento… $done/$total';
  }

  @override
  String get transferDone =>
      'Fatto. Gli elementi sono stati uniti; qui non è stato eliminato nulla.';

  @override
  String get transferDoneAlready =>
      'Già spostato in precedenza. Nulla è stato applicato due volte.';

  @override
  String get transferFailed => 'Spostamento non riuscito. Nulla è cambiato.';

  @override
  String get transferErrorExpired =>
      'Questo codice di trasferimento è scaduto o è già stato usato. Crea un nuovo codice QR.';

  @override
  String get transferErrorRefused =>
      'Il trasferimento è stato rifiutato. Nulla è cambiato.';

  @override
  String get transferErrorTimeout =>
      'Il trasferimento è scaduto. Nulla è cambiato.';

  @override
  String get transferErrorBadQr =>
      'Questo codice QR non corrisponde. Crea un nuovo codice QR.';

  @override
  String get transferErrorUpdate =>
      'Aggiorna Hutatsu su entrambi i dispositivi per spostare i dati.';

  @override
  String get transferErrorTooLarge =>
      'Questa libreria è troppo grande per un singolo trasferimento.';

  @override
  String get transferErrorDisconnected =>
      'L\'altro dispositivo si è disconnesso. Nulla è cambiato.';

  @override
  String get transferErrorNoNetwork =>
      'Collega prima questo dispositivo al Wi-Fi.';

  @override
  String get transferNothing => 'Niente di nuovo da spostare.';

  @override
  String transferDirectionSend(String peer) {
    return 'Invio a $peer';
  }

  @override
  String transferDirectionReceive(String peer) {
    return 'Ricezione da $peer';
  }

  @override
  String get transferCommitting =>
      'Salvataggio su questo dispositivo… Questo passaggio non può essere annullato.';

  @override
  String get transferErrorAdoptFailed =>
      'Gli elementi sono stati salvati, ma il profilo non è stato aggiunto. Riavvia l\'app e controlla i tuoi profili.';

  @override
  String get transferGuestBucketNote =>
      'Non hai effettuato l\'accesso: gli elementi vanno nei dati ospite su questo dispositivo e non viene creato alcun profilo account.';

  @override
  String transferPreviewAdultRejected(int count) {
    return '$count elementi per adulti rifiutati per un profilo Bambini';
  }

  @override
  String transferPreviewSenderKids(String value) {
    return 'Il profilo mittente è Bambini: $value';
  }

  @override
  String transferPreviewTargetKids(String value) {
    return 'Il profilo di destinazione è Bambini: $value';
  }

  @override
  String get transferErrorPreviewStale =>
      'I dati su questo dispositivo sono cambiati durante la revisione. Non è stato modificato nulla; riavvia il trasferimento.';

  @override
  String get transferPairNote =>
      'Un dispositivo mostra il codice QR e l\'altro lo scansiona con la fotocamera del telefono. Da TV a TV e desktop non sono supportati.';

  @override
  String get smartCollections => 'Raccolte intelligenti';

  @override
  String get newSmartCollection => 'Nuova raccolta intelligente';

  @override
  String get editSmartCollection => 'Modifica raccolta intelligente';

  @override
  String get smartCollectionNameHint => 'es. Azione non vista';

  @override
  String get smartLocalOnlyNote =>
      'Le raccolte intelligenti vivono su questo dispositivo solo per questo profilo. Non si sincronizzano con il tuo account.';

  @override
  String get smartMatchAll => 'Rispetta tutte le regole';

  @override
  String get smartMatchAny => 'Rispetta qualsiasi regola';

  @override
  String get smartAddRule => 'Aggiungi regola';

  @override
  String get smartNoRules =>
      'Ancora nessuna regola. Una raccolta senza regole non corrisponde a nulla: aggiungine una.';

  @override
  String get smartRuleGenre => 'Genere';

  @override
  String get smartRuleWatchStatus => 'Il mio stato';

  @override
  String get smartRulePublicationStatus => 'Stato di pubblicazione';

  @override
  String get smartRuleCatalogueScore => 'Punteggio catalogo (0-100)';

  @override
  String get smartRuleUserScore => 'Il mio punteggio';

  @override
  String get smartRuleYear => 'Anno di uscita';

  @override
  String get smartRuleSource => 'Fonte';

  @override
  String get smartRuleSavedFrom => 'Salvato da';

  @override
  String get smartRuleMediaType => 'Tipo';

  @override
  String get smartRuleUnwatched => 'Non ancora iniziato';

  @override
  String get smartRuleStaleDays => 'Non toccato da giorni';

  @override
  String smartStaleSummary(int days) {
    return 'Non toccato da almeno $days giorni';
  }

  @override
  String get smartGenreAnyNote =>
      'Un titolo corrisponde se ha uno dei generi scelti.';

  @override
  String get smartYearUnknownNote =>
      'I titoli salvati con anno di uscita noto possono essere giudicati; quelli vecchi senza anno contano come sconosciuti finché non riapri i loro dettagli. I titoli salvati in precedenza, o senza anno di uscita dalla loro fonte, non possono essere giudicati da una regola sull\'anno. I titoli salvati ora portano il loro anno quando la fonte lo fornisce.';

  @override
  String get smartPreviewTitle => 'Anteprima';

  @override
  String smartPreviewMatched(int count) {
    return '$count titoli corrispondono';
  }

  @override
  String smartPreviewUnknown(int count) {
    return '$count titoli non hanno potuto essere giudicati (dati mancanti)';
  }

  @override
  String smartPreviewGated(int count) {
    return '$count titoli per adulti nascosti da questo profilo';
  }

  @override
  String get smartPreviewEmpty =>
      'Nessun titolo corrisponde ancora a queste regole.';

  @override
  String get smartPreviewAllUnknown =>
      'Nulla ha corrisposto e alcuni titoli non hanno potuto essere giudicati per dati mancanti.';

  @override
  String get smartDeleteCollection => 'Elimina raccolta intelligente';

  @override
  String smartDeleteConfirm(String name) {
    return 'Eliminare $name? I tuoi titoli restano; se ne va solo questo insieme di regole.';
  }

  @override
  String get smartSaveFailed =>
      'Impossibile salvare. Il nome potrebbe essere occupato o un limite raggiunto.';

  @override
  String smartRuleLimit(int count) {
    return 'Al massimo $count regole per raccolta.';
  }

  @override
  String get smartMin => 'Min';

  @override
  String get smartMax => 'Max';

  @override
  String get smartDays => 'Giorni';

  @override
  String get smartInvalidRange =>
      'Inserisci un intervallo valido (min non sopra max).';

  @override
  String get smartPickValues => 'Scegli valori';

  @override
  String get smartCustomValueHint => 'Aggiungi un tuo valore';

  @override
  String get smartRemoveRule => 'Rimuovi regola';

  @override
  String smartMoreTitles(int count) {
    return 'e altri $count';
  }

  @override
  String get smartPubOngoing => 'In corso';

  @override
  String get smartPubCompleted => 'Completato';

  @override
  String get smartPubHiatus => 'In pausa';

  @override
  String get smartPubCancelled => 'Annullato';

  @override
  String get smartPubUnknown => 'Sconosciuto';

  @override
  String get smartTypeManga => 'Manga';

  @override
  String get smartTypeNovel => 'Romanzo';

  @override
  String get smartUnreadableNote =>
      'Impossibile leggere le raccolte intelligenti su questo dispositivo (potrebbero provenire da una versione più recente). Sono conservate intatte; creazione e modifica sono in pausa.';

  @override
  String get smartCorruptNote =>
      'Alcune raccolte intelligenti su questo dispositivo non sono state lette e sono conservate intatte. Quelle mostrate funzionano ancora; creazione e modifica non sono in pausa.';

  @override
  String smartOrderTruncated(int count) {
    return '$count titoli corrispondenti non sono stati inclusi nell\'ordine memorizzato (limite raggiunto o id inutilizzabile).';
  }

  @override
  String get becauseYou => 'Perché tu…';

  @override
  String becauseYouFinished(String title, String genres) {
    return 'Perché hai finito $title · $genres';
  }

  @override
  String becauseYouWatching(String title, String genres) {
    return 'Perché stai guardando $title · $genres';
  }

  @override
  String becauseYouReading(String title, String genres) {
    return 'Perché stai leggendo $title · $genres';
  }

  @override
  String get becauseYouToggleSubtitle =>
      'Scelte personali dai generi che hai finito, stai seguendo o hai abbandonato, calcolate su questo dispositivo.';

  @override
  String get liveActivityDownloading => 'Download in corso';

  @override
  String get liveActivityNowPlaying => 'Riproduzione';

  @override
  String get liveActivityPaused => 'In pausa';

  @override
  String get liveActivityQueued => 'In attesa di download';

  @override
  String liveActivityDownloadsCount(int count) {
    return '$count download';
  }

  @override
  String get liveActivityShowTitles => 'Mostra titoli in Live Activity';

  @override
  String get liveActivityShowTitlesBody =>
      'Consenti titoli confermati sicuri su schermata di blocco e Dynamic Island iOS. Download e titoli sensibili restano sempre generici.';

  @override
  String get liveActivityFinalizing => 'Elaborazione…';

  @override
  String get liveActivityStale => 'Apri Hutatsu per aggiornare';

  @override
  String get liveActivityReconnect => 'Apri Hutatsu per riconnettere';

  @override
  String get liveActivityTvRemote => 'Telecomando TV';

  @override
  String get siriSpotlightTitle => 'Siri e Spotlight';

  @override
  String get siriSpotlightBody =>
      'Consenti a Siri e Comandi Rapidi di riprendere la visione o cercare titoli e indicizza la tua libreria in Spotlight. I titoli per adulti, quelli non verificati per bambini e la modalità in incognito non vengono mai indicizzati.';

  @override
  String get spotlightInLibrary => 'Nella tua libreria Hutatsu';

  @override
  String get siriNothingToContinue => 'Nulla da riprendere per ora';

  @override
  String get bgTasksTitle => 'Controlli e download in background';

  @override
  String get bgTasksBody =>
      'Consenti a iOS di risvegliare Hutatsu per cercare nuovi episodi e continuare i download intelligenti. iOS decide se e quando viene eseguito: l\'orario non è mai garantito e non viene mai eseguito per profili Bambini o in incognito.';

  @override
  String get bgWifiOnlyTitle => 'Download in background solo Wi-Fi';

  @override
  String get bgWifiOnlyBody =>
      'Continua i download in background solo tramite Wi-Fi e mettili in pausa con batteria scarica o Risparmio energetico.';

  @override
  String get widgetShowTitles => 'Mostra i titoli nel widget';

  @override
  String get widgetShowTitlesBody =>
      'Consenti al widget di ripresa di mostrare titolo e copertina. I profili bambini e i titoli sensibili restano sempre generici; l\'incognito lo svuota.';

  @override
  String get widgetAddTitle => 'Aggiungi widget Continua';

  @override
  String get widgetAddBody =>
      'Chiedi al launcher di fissare il widget continua a guardare. Alcuni launcher non lo supportano; i profili Kids e la modalità in incognito non possono aggiungerlo.';

  @override
  String get widgetAddUnsupported =>
      'Questo launcher non può aggiungere il widget. Tieni premuta la schermata Home e aggiungilo dall\'elenco dei widget.';

  @override
  String get widgetStatusChecking => 'Verifica dei widget installati…';

  @override
  String get widgetStatusUnknown => 'Widget installati: sconosciuto';

  @override
  String widgetInstalledCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count widget Continua installati',
      one: '$count widget Continua installato',
    );
    return '$_temp0';
  }

  @override
  String get widgetAddRequested =>
      'Launcher interpellato: conferma lì per aggiungere il widget. Non è ancora installato.';

  @override
  String get shareExtensionTitle => 'Condividi con Hutatsu';

  @override
  String get shareExtensionBody =>
      'Consenti alla condivisione di inviare link e testo a Hutatsu per cercare o salvare. I profili bambini non ricevono nulla; l\'incognito può cercare ma mai salvare.';

  @override
  String get savedLinksTitle => 'Link salvati';

  @override
  String get savedLinksEmpty =>
      'Nessun link salvato. Condividi un link con Hutatsu da un\'altra app e scegli Salva.';

  @override
  String get savedLinkSaved => 'Link salvato';

  @override
  String get widgetOpenToContinue => 'Apri Hutatsu per continuare';

  @override
  String get widgetEpisode => 'Episodio';

  @override
  String widgetEpisodeNumber(String number) {
    return 'Episodio $number';
  }

  @override
  String widgetMinutesLeft(int minutes) {
    return '$minutes min rimanenti';
  }

  @override
  String get widgetUnderMinuteLeft => 'Meno di un minuto rimanente';

  @override
  String get analyticsTitle => 'Analisi di utilizzo';

  @override
  String get analyticsBody =>
      'Nomi di schermata più dati app/dispositivo/sessione Firebase; per tutto il dispositivo, disattivata per ospiti, Kids e incognito';

  @override
  String get analyticsDisclosure =>
      'Quando è attiva e hai effettuato l\'accesso con un profilo non Kids, Hutatsu invia a Google Firebase i nomi delle schermate dell\'app (ad esempio /settings) più i dati automatici di app, dispositivo e sessione di Firebase. Invia anche le fasi del funnel della pagina di dettaglio (vista/riproduzione/download/preferito, esito, categoria di contenuto, telefono/TV, hero/episodio/pagina di dettaglio) solo come etichette fisse; le stesse etichette possono apparire come breadcrumb nei rapporti sugli arresti anomali. Titoli, ricerche, nomi o ID account e ID profilo non vengono inviati. Ospiti, profili Kids e incognito restano sempre disattivati. Disattivarla interrompe l\'ulteriore raccolta e cancella i dati Analytics in coda su questo dispositivo; i dati già inviati a Google non possono essere richiamati dall\'app. Attivare l\'opt-out dei rapporti sugli arresti anomali interrompe anche queste fasi del funnel e i breadcrumb, e disattivare questo interruttore interrompe anche i breadcrumb del funnel nei rapporti sugli arresti anomali. Questo interruttore controlla Analytics e il monitoraggio delle prestazioni, non i rapporti sugli arresti anomali o le notifiche.';

  @override
  String get appCheckTitle =>
      'Controllo di integrità dell\'app (modalità monitoraggio)';

  @override
  String get appCheckBody =>
      'Firebase App Check verifica che questa sia un\'app Hutatsu autentica; solo monitoraggio, non blocca mai le funzioni';

  @override
  String get appCheckDisclosure =>
      'Quando hai effettuato l\'accesso con un profilo non Kids e la modalità incognito è disattivata, Hutatsu chiede a Google Firebase App Check di verificare che le richieste provengano da una copia autentica e non modificata dell\'app (Play Integrity su Android, App Attest/DeviceCheck su iOS). È solo una modalità di monitoraggio: nulla viene bloccato e, se la verifica fallisce, l\'app continua a funzionare come al solito. Non vengono inviati titoli, ricerche o ID di account o profilo. Ospiti, profili Kids e modalità incognito non lo avviano mai; se passi a uno di questi dopo l\'avvio, Hutatsu smette di richiedere nuovi token finché non torni indietro o riavvii l\'app. Su Apple TV non è disponibile e resta disattivato.';

  @override
  String get performanceTitle => 'Monitoraggio delle prestazioni';

  @override
  String get performanceBody =>
      'Tracce temporali statiche di avvio e rendering dello schermo; stesso interruttore di Analytics, disattivato per ospiti, Kids e incognito';

  @override
  String get performanceDisclosure =>
      'Quando accedi con un profilo non Kids, la modalità incognito è disattivata e l\'interruttore Analytics qui sopra è attivo, Hutatsu invia a Google Firebase Performance Monitoring tracce temporali solo con nomi statici (avvio dell\'app e rendering dello schermo) più i dati automatici sulle prestazioni dell\'app e del dispositivo di Firebase. Il monitoraggio automatico delle richieste di rete è disattivato e non vengono inviati titoli, ricerche, URL, ID account o profilo né attributi personalizzati. Ospiti, profili Kids, incognito e la disattivazione dell\'interruttore Analytics lo mantengono sempre disattivato; passare a uno di questi interrompe la raccolta e scarta le tracce in corso, ma i dati già inviati a Google non possono essere richiamati dall\'app. Su Apple TV non è disponibile e resta disattivato.';

  @override
  String get sourceTransparencyTitle => 'Fonti e qualità';

  @override
  String get sourceTransparencyBody =>
      'Cosa riporta ogni fonte per questo episodio. Sconosciuto significa non ancora controllato, non assente.';

  @override
  String get checkSources => 'Controlla le fonti';

  @override
  String get checkingSources => 'Controllo delle fonti…';

  @override
  String get sourceAvailable => 'Disponibile';

  @override
  String get sourceUnavailable => 'Non disponibile';

  @override
  String get sourceHealthUnknown => 'Non ancora controllato';

  @override
  String get sourceResponding => 'Risponde';

  @override
  String get sourceRespondingSlowly => 'Risponde lentamente';

  @override
  String get sourceSkipped => 'Saltato per ora';

  @override
  String get sourceRateLimited => 'Limite di velocità — riprova più tardi';

  @override
  String get sourceQualityUnknown => 'Qualità sconosciuta';

  @override
  String sourceQualityList(String qualities) {
    return 'Qualità: $qualities';
  }

  @override
  String get sourceSubtitlesUnknown => 'Sottotitoli sconosciuti';

  @override
  String get sourceSubtitlesNone => 'Nessun sottotitolo riportato';

  @override
  String sourceSubtitlesList(String languages) {
    return 'Sottotitoli: $languages';
  }

  @override
  String get lastSuccessfulSource => 'Ultima fonte riuscita';

  @override
  String lastSuccessfulSourceValue(String name, String time) {
    return '$name · $time';
  }

  @override
  String lastSuccessfulSourceQuality(String name, String quality, String time) {
    return '$name · $quality · $time';
  }

  @override
  String get sourceTransparencyEmpty => 'Nessuna fonte da mostrare per ora';

  @override
  String sourceTransparencyRetryAt(String time) {
    return 'Riprova dopo $time';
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
    return 'Controllato $time';
  }

  @override
  String get detailHandoffOffer =>
      'Continua da dove eri rimasto sull\'altro dispositivo';

  @override
  String get detailHandoffFromTv => 'Dalla tua TV';

  @override
  String get detailHandoffFromPhone => 'Dal tuo telefono';

  @override
  String get detailHandoffOpen => 'Apri';

  @override
  String get detailHandoffConflict =>
      'Entrambi i dispositivi hanno salvato un punto diverso. Quale deve vincere?';

  @override
  String get detailHandoffKeepMine => 'Usa questo dispositivo';

  @override
  String get detailHandoffKeepOther => 'Usa l\'altro dispositivo';

  @override
  String get webtoonPageGap => 'Spazio pagine webtoon';

  @override
  String get findInChapter => 'Cerca nel capitolo';

  @override
  String get findInChapterHint => 'Cerca in questo capitolo…';

  @override
  String get findInChapterNoResults => 'Nessun risultato in questo capitolo';

  @override
  String findInChapterResults(int count) {
    return '$count risultati';
  }

  @override
  String get plugins => 'Plugin';

  @override
  String get pluginsSubtitle =>
      'Installa e gestisci i plugin per questo profilo';

  @override
  String get pluginNotRunningYet =>
      'I plugin installati non vengono ancora eseguiti. L\'esecuzione arriverà in un aggiornamento successivo; l\'installazione registra e verifica solo il plugin.';

  @override
  String get pluginInstalledEmpty => 'Nessun plugin installato.';

  @override
  String get pluginOfficialRepo => 'Repository ufficiale Hutatsu';

  @override
  String get pluginOfficialRepoSubtitle => 'Plugin pubblicati da Hutatsu';

  @override
  String get pluginAddFromIndex => 'Aggiungi da indice';

  @override
  String get pluginSideload => 'Installa manualmente';

  @override
  String get pluginIndexUrlLabel => 'URL indice (https)';

  @override
  String get pluginFetchIndex => 'Recupera indice';

  @override
  String get pluginChooseFromIndex => 'Scegli un plugin';

  @override
  String get pluginManifestPasteLabel =>
      'Incolla il manifesto del plugin (JSON)';

  @override
  String get pluginExpectedHashLabel => 'Hash SHA-256 previsto';

  @override
  String get pluginSideloadWarning =>
      'Le installazioni manuali provengono da fuori qualsiasi indice. Continua solo se ti fidi della fonte e l\'hash corrisponde a quello dell\'editore.';

  @override
  String get pluginSideloadAck =>
      'Comprendo il rischio dell\'installazione manuale';

  @override
  String get pluginConsentTitle => 'Autorizzazioni del plugin';

  @override
  String get pluginConsentBody =>
      'Questo plugin richiede le autorizzazioni seguenti. Quelle sensibili richiedono la tua approvazione esplicita, una per una.';

  @override
  String get pluginSensitive => 'Sensibile';

  @override
  String get pluginUpdateConsentAck =>
      'Comprendo che questo aggiornamento modifica il plugin e le sue autorizzazioni e verrà disattivato per ogni profilo.';

  @override
  String get pluginEnableForProfile => 'Attivo per questo profilo';

  @override
  String get pluginDisabled => 'Disattivo';

  @override
  String get pluginUninstallTitle => 'Disinstallare il plugin?';

  @override
  String get pluginUninstallBody =>
      'Il plugin, il suo artefatto verificato e gli interruttori per profilo verranno rimossi.';

  @override
  String get pluginProvenanceOfficial => 'Indice ufficiale';

  @override
  String get pluginProvenanceCommunity => 'Indice della comunità';

  @override
  String get pluginProvenanceSideload => 'Installazione manuale';

  @override
  String get pluginKindExtension => 'Estensione';

  @override
  String get pluginKindPlayer => 'Lettore';

  @override
  String get pluginKindReader => 'Lettore di lettura';

  @override
  String get pluginKindMetadata => 'Metadati';

  @override
  String get pluginKindSync => 'Sincronizzazione';

  @override
  String get pluginCapCatalogProvide => 'Fornire catalogo';

  @override
  String get pluginCapSearchProvide => 'Fornire ricerca';

  @override
  String get pluginCapMediaResolve => 'Risolvi URL multimediali';

  @override
  String get pluginCapPlaybackProvide => 'Fornire riproduzione';

  @override
  String get pluginCapSubtitleProvide => 'Fornire sottotitoli';

  @override
  String get pluginCapChapterProvide => 'Fornire capitoli';

  @override
  String get pluginCapPageProvide => 'Fornire pagine';

  @override
  String get pluginCapTtsProvide => 'Fornisci sintesi vocale';

  @override
  String get pluginCapDictionaryProvide => 'Fornisci dizionario';

  @override
  String get pluginCapReadingModeProvide => 'Fornisci modalità di lettura';

  @override
  String get pluginCapMetadataProvide => 'Fornire metadati';

  @override
  String get pluginCapSyncRead => 'Leggi dati di sincronizzazione';

  @override
  String get pluginCapSyncWrite => 'Scrivi dati di sincronizzazione';

  @override
  String get pluginCapTrackerSyncProvide => 'Sincronizza con i tracker';

  @override
  String get pluginCapBackupProvide => 'Fornisci backup';

  @override
  String get pluginCapNetworkFetch => 'Recupera dati dalla rete';

  @override
  String get pluginCapOwnStorage => 'Usa il proprio spazio di archiviazione';

  @override
  String get pluginCapDownloadWrite => 'Scrivi download';

  @override
  String get pluginCapNotificationShow => 'Mostra notifiche';

  @override
  String get pluginKidsBlocked =>
      'I plugin non sono disponibili per i profili Bambini.';

  @override
  String get pluginIncognitoBlocked =>
      'I plugin non possono essere installati o attivati in modalità incognito.';

  @override
  String get pluginIdentityBlocked =>
      'Il tuo profilo non è ancora caricato, quindi i plugin non sono disponibili.';

  @override
  String get pluginAdultToggleNeeded =>
      'Questo plugin è per adulti. Attiva prima gli interruttori 18+ in Privacy.';

  @override
  String get pluginHashMismatch =>
      'Il file scaricato non corrisponde al suo hash SHA-256, quindi non è stato installato nulla.';

  @override
  String get pluginFetchFailed =>
      'Impossibile raggiungere la fonte del plugin. Nulla è stato modificato.';

  @override
  String get pluginIndexInvalid =>
      'Quell\'indice non è un indice di plugin valido. Non è stato installato nulla.';

  @override
  String get pluginManifestInvalid =>
      'Quel manifesto non è valido. Non è stato installato nulla.';

  @override
  String get pluginAlreadyInstalled => 'Questo plugin è già installato.';

  @override
  String get pluginNotInstalled => 'Questo plugin non è installato.';

  @override
  String get pluginTooMany =>
      'Sono installati troppi plugin. Disinstallane uno prima.';

  @override
  String get pluginInstalledBadge => 'Installato';

  @override
  String get pluginUpdateBadge => 'Aggiornamento disponibile';

  @override
  String get pluginDetailManifestHash => 'SHA-256 manifesto';

  @override
  String get pluginDetailArtifactHash => 'SHA-256 artefatto';

  @override
  String get pluginDetailEntryHash => 'SHA-256 entry (fissato)';

  @override
  String get pluginDetailIndexSource => 'Fonte indice';

  @override
  String get pluginDetailAuthor => 'Autore';

  @override
  String get pluginUnknownAuthor => 'Sconosciuto';

  @override
  String get pluginNsfwBadge => '18+';

  @override
  String get pluginStoreCorrupt =>
      'Alcuni record dei plugin salvati sono danneggiati. Installazione, aggiornamento e attivazione sono in pausa, ma disattivazione e disinstallazione funzionano ancora.';

  @override
  String get pluginNoChange => 'Questo plugin è già aggiornato.';

  @override
  String get pluginConsentNeeded =>
      'Approva ogni autorizzazione sensibile per continuare.';

  @override
  String get pluginGateRejected =>
      'Questo plugin è stato rifiutato dai controlli di sicurezza. Nulla è stato modificato.';

  @override
  String get pluginVersionTooOld =>
      'Questo plugin richiede una versione più recente di Hutatsu.';

  @override
  String get pluginUrlRejected =>
      'Quell\'indirizzo non è un indirizzo https pubblico consentito.';

  @override
  String get pluginSideloadHashNeeded =>
      'L\'installazione manuale richiede l\'hash SHA-256 esatto dell\'editore.';

  @override
  String get pluginWorking => 'Elaborazione…';

  @override
  String get pluginDetailVersion => 'Versione';

  @override
  String get pluginDetailKind => 'Tipo';

  @override
  String get pluginDetailSource => 'Fonte';

  @override
  String get pluginDisableAction => 'Disattiva';

  @override
  String get pluginDetailArtifactHost => 'Host dell\'artefatto';

  @override
  String get pluginDetailEntryHost => 'Host di ingresso';

  @override
  String get pluginDetailHomepage => 'Pagina principale';

  @override
  String get pluginDetailArtifactPath => 'Percorso artefatto';

  @override
  String get pluginDetailEntryPath => 'Percorso entry';

  @override
  String get trailer => 'Trailer';

  @override
  String get gallery => 'Galleria';

  @override
  String get posterArtwork => 'Locandina';

  @override
  String get backdropArtwork => 'Sfondo';

  @override
  String get personalNotesTitle => 'Le tue note e valutazione';

  @override
  String get personalLocalOnly =>
      'Solo su questo dispositivo, solo per questo profilo. Mai sincronizzato né inviato da nessuna parte.';

  @override
  String get personalRating => 'La tua valutazione';

  @override
  String get personalNotRated => 'Non ancora valutato';

  @override
  String get personalNote => 'Nota';

  @override
  String get personalNoteEmpty =>
      'Nessuna nota ancora. Aggiungi ciò che vuoi ricordare di questo titolo.';

  @override
  String get personalTags => 'I tuoi tag';

  @override
  String get personalTagsHint =>
      'Separati da virgole, es. preferito, da rivedere';

  @override
  String get personalEpisodeNotes => 'Note sugli episodi';

  @override
  String get personalChapterNotes => 'Note sui capitoli';

  @override
  String get personalEdit => 'Modifica note e valutazione';

  @override
  String get personalDeleteConfirm =>
      'Eliminare la tua valutazione, le note e i tag per questo titolo? Verranno rimossi solo da questo profilo su questo dispositivo.';

  @override
  String get statsPersonalTitle =>
      'Le tue valutazioni e note (da sempre, questo profilo)';

  @override
  String statsPersonalRated(int count) {
    return 'Titoli che hai valutato: $count';
  }

  @override
  String statsPersonalAverage(String value) {
    return 'La tua valutazione media: $value / 10';
  }

  @override
  String statsPersonalNotes(int count) {
    return 'Note che hai scritto: $count';
  }

  @override
  String get detailWatched => 'Visto';

  @override
  String get detailNotWatched => 'Non visto';

  @override
  String get detailRead => 'Letto';

  @override
  String get detailNotRead => 'Non letto';

  @override
  String get detailMute => 'Disattiva audio';

  @override
  String get detailUnmute => 'Attiva audio';

  @override
  String get detailPlayTrailer => 'Riproduci trailer';

  @override
  String get detailPauseTrailer => 'Metti in pausa il trailer';

  @override
  String get detailTrailerFullscreen => 'Apri il trailer a schermo intero';

  @override
  String detailRating(String value) {
    return 'Valutazione $value';
  }

  @override
  String get detailRatingUnknown => 'Valutazione sconosciuta';

  @override
  String get detailYearUnknown => 'Anno sconosciuto';

  @override
  String get detailGenreUnknown => 'Genere sconosciuto';

  @override
  String detailRatingValue(String value) {
    return 'Valutazione $value';
  }

  @override
  String detailYearValue(String value) {
    return 'Anno $value';
  }

  @override
  String detailGenresValue(String value) {
    return 'Generi $value';
  }

  @override
  String get detailKidsBlockedTitle => 'Non disponibile per i profili Kids';

  @override
  String get detailKidsBlockedBody =>
      'Questo titolo è contrassegnato per adulti, quindi resta nascosto in un profilo Kids.';

  @override
  String get unwatchedOnly => 'Solo non visti';

  @override
  String get unreadOnly => 'Solo non letti';

  @override
  String get sortAscending => 'Ordine crescente';

  @override
  String get sortDescending => 'Ordine decrescente';

  @override
  String get previousSeason => 'Stagione precedente';

  @override
  String get nextSeason => 'Stagione successiva';

  @override
  String get markAllWatched => 'Segna tutto come visto';

  @override
  String get markAllRead => 'Segna tutto come letto';

  @override
  String markAllWatchedQuestion(int count) {
    return 'Segnare $count episodi come visti?';
  }

  @override
  String markAllReadQuestion(int count) {
    return 'Segnare $count capitoli come letti?';
  }

  @override
  String bulkMarkSeasonWarning(int season) {
    return 'Questo segna tutti gli episodi disponibili della stagione $season non ancora visti. Potrai annullarlo dal menu in seguito, ma i progressi del tracker, se sincronizzati, non verranno annullati.';
  }

  @override
  String get bulkMarkListWarning =>
      'Questo segna tutti gli elementi disponibili di questo elenco non ancora completati. Potrai annullarlo dal menu in seguito, ma i progressi del tracker, se sincronizzati, non verranno annullati.';

  @override
  String get undoBulkMark => 'Annulla contrassegno in blocco';

  @override
  String get bulkMarkUndone => 'Contrassegno in blocco annullato';

  @override
  String get undoBulkMarkUnavailable =>
      'L’annullamento non è più disponibile per quel contrassegno';

  @override
  String get allEpisodesWatched => 'Tutti gli episodi visti';

  @override
  String get allChaptersRead => 'Tutti i capitoli letti';

  @override
  String get remoteConfigTitle => 'Configurazione remota';

  @override
  String get remoteConfigDisclosure =>
      'Hutatsu può scaricare flag di funzionalità e interruttori di emergenza non personali (ad esempio un interruttore di manutenzione) da Firebase Remote Config. Non vengono inviati dati di account, profilo, titoli o ricerche, e nulla è mirato personalmente a te. Il download avviene solo per un profilo adulto con accesso effettuato e modalità in incognito disattivata; ospite, Bambini e incognito non scaricano mai. Firebase riceve l\'installazione dell\'app e i dettagli di base del dispositivo necessari per fornire la configurazione. Disattiva per fermare i download su questo dispositivo: l\'app userà valori locali sicuri. Per riattivarlo serve un profilo adulto con accesso effettuato. Questo interruttore controlla solo Remote Config, non i rapporti sugli arresti anomali né le notifiche.';

  @override
  String get remoteConfigStatusActive =>
      'Attivo — verificato per questo profilo';

  @override
  String get remoteConfigStatusClosed =>
      'Disattivato ora — valori locali in uso';

  @override
  String get remoteConfigStatusFetching => 'Controllo aggiornamenti…';

  @override
  String get remoteConfigStatusFailed =>
      'Download non riuscito — valori locali in uso';

  @override
  String get remoteConfigStatusUnsupported =>
      'Non disponibile su questo dispositivo';

  @override
  String get crashReportsTitle => 'Rapporti di arresto anomalo';

  @override
  String get crashReportsDisclosure =>
      'Se Hutatsu si arresta o incontra un errore grave, viene inviato un rapporto a Google Firebase Crashlytics solo con il tipo di errore, stack trace, versione dell\'app, modello del dispositivo e sistema operativo e contesto statico come nome della schermata attuale e modalità contenuto. Titoli, ricerche, URL e ID account o profilo non vengono inviati. La segnalazione avviene solo per un profilo adulto connesso con incognito disattivato; ospite, Bambini e incognito non segnalano mai. Disattiva per fermare i rapporti su questo dispositivo ed eliminare quelli non inviati; quelli già inviati non possono essere ritirati. Per riattivare serve un profilo adulto connesso. Questo interruttore controlla solo i rapporti di arresto anomalo.';

  @override
  String get crashReportsStatusActive => 'Attivo — segnala per questo profilo';

  @override
  String get crashReportsStatusClosed =>
      'Disattivato ora — nulla viene segnalato';

  @override
  String get crashReportsStatusFailed =>
      'Avvio non riuscito — nulla viene segnalato';

  @override
  String get crashReportsStatusUnsupported =>
      'Non disponibile su questo dispositivo';

  @override
  String get pushNotificationsTitle => 'Notifiche push';

  @override
  String get pushNotificationsDisclosure =>
      'Hutatsu può ricevere notifiche broadcast (notizie e aggiornamenti) tramite Firebase Cloud Messaging. Questo dispositivo si iscrive a un argomento annunci generale; non vengono inviati dati di account, profilo, titoli o ricerche e le notifiche non sono mirate a te personalmente. Firebase riceve l\'installazione dell\'app e i dettagli di base del dispositivo necessari per recapitare le notifiche. L\'iscrizione avviene solo per un profilo adulto con accesso effettuato e modalità in incognito disattivata; ospite, Bambini e incognito non si iscrivono mai, e passare a essi annulla l\'iscrizione di questo dispositivo ed elimina il suo token di notifica. Disattiva per interrompere le notifiche broadcast su questo dispositivo. Riattivarlo richiede un profilo adulto con accesso effettuato. Questo interruttore controlla solo le notifiche broadcast, non gli avvisi degli episodi, i rapporti di arresto anomalo o Remote Config.';

  @override
  String get pushNotificationsStatusActive =>
      'Attivo — iscritto per questo profilo';

  @override
  String get pushNotificationsStatusClosed => 'Disattivato ora — non iscritto';

  @override
  String get pushNotificationsStatusPermissionDenied =>
      'Bloccato — l\'autorizzazione alle notifiche è negata nelle impostazioni di sistema';

  @override
  String get pushNotificationsStatusFailed =>
      'Avvio non riuscito — non iscritto';

  @override
  String get pushNotificationsStatusUnsupported =>
      'Non disponibile su questo dispositivo';

  @override
  String get releaseScheduleTitle => 'Calendario di uscita';

  @override
  String get releaseScheduleUnknown =>
      'Nessun calendario di uscita confermato dalla fonte.';

  @override
  String releaseScheduleNext(int episode, String when) {
    return 'Episodio $episode · $when';
  }

  @override
  String releaseScheduleIn(String countdown) {
    return 'tra $countdown';
  }

  @override
  String get releaseScheduleReleased =>
      'Già uscito: il prossimo calendario non è ancora noto.';

  @override
  String releaseScheduleSource(String source) {
    return 'Fonte: $source';
  }

  @override
  String get releaseScheduleStale =>
      'Questi dati del calendario potrebbero essere obsoleti.';

  @override
  String get releaseScheduleFreshnessUnknown =>
      'Non si sa quanto sia aggiornato questo calendario.';

  @override
  String get releaseScheduleNotify => 'Avvisami all\'uscita';

  @override
  String get releaseScheduleNotifyOn =>
      'Notifica di uscita attiva per questo profilo.';

  @override
  String get releaseScheduleNotifyOff => 'Notifica di uscita disattivata.';

  @override
  String get releaseScheduleNotifyUnavailable =>
      'Accedi con un profilo non-Bambini e incognito disattivato per le notifiche di uscita.';

  @override
  String get releaseScheduleGenericTitle => 'Un episodio seguito è uscito';

  @override
  String releaseScheduleBody(int episode) {
    return 'L\'episodio $episode è uscito';
  }

  @override
  String becauseYouWatched(String title, String genres) {
    return 'Perché hai guardato $title · $genres';
  }

  @override
  String becauseYouRead(String title, String genres) {
    return 'Perché hai letto $title · $genres';
  }

  @override
  String get statsBusiestDay => 'Giorno più attivo';

  @override
  String get statsFavoriteWeekday => 'Giorno preferito della settimana';

  @override
  String get statsAveragePerActiveDay => 'Media per giorno attivo';

  @override
  String statsActiveDays(int count) {
    return 'Giorni attivi: $count';
  }

  @override
  String get statsPrevPeriodTitle =>
      'Rispetto alla stessa parte del periodo precedente';

  @override
  String statsPrevDeltaPercent(String percent) {
    return '$percent% tempo totale accreditato (registrato + stimato) finora, rispetto alla stessa parte del periodo precedente';
  }

  @override
  String get statsPrevNoComparison =>
      'Nessun tempo accreditato nella stessa parte del periodo precedente con cui confrontare.';

  @override
  String statsPrevRecorded(String duration) {
    return 'Stessa parte del periodo precedente, tempo registrato: $duration';
  }

  @override
  String statsPrevEstimated(String duration) {
    return 'Stessa parte del periodo precedente, tempo stimato: $duration';
  }

  @override
  String statsPrevEpisodes(int count) {
    return 'Stessa parte del periodo precedente, episodi completati: $count';
  }

  @override
  String statsPrevChapters(int count) {
    return 'Stessa parte del periodo precedente, capitoli completati: $count';
  }

  @override
  String get statsMonthlyTrend => 'Ultimi 6 mesi (mese corrente finora)';

  @override
  String statsTrendMonthLabel(String month, String recorded, String estimated) {
    return '$month: registrato $recorded, stimato $estimated';
  }

  @override
  String get statsTopGenres => 'Generi principali';

  @override
  String get statsTopTitles => 'Titoli principali';

  @override
  String get statsKidsGateNote =>
      'Profilo Kids: contano solo i titoli verificati come non per adulti. I titoli per adulti e non verificati sono esclusi, la cronologia del dispositivo è nascosta e la condivisione è disattivata.';

  @override
  String statsKidsExcluded(int count) {
    return '$count record adulti o non verificati di questo periodo sono stati esclusi.';
  }

  @override
  String get statsIncognitoNote =>
      'La modalità in incognito è attiva: questi numeri sono di prima della modalità in incognito, non viene registrato nulla di nuovo e la condivisione è disattivata.';

  @override
  String get echoSleepEndOfTrack => 'Fine del brano';

  @override
  String get echoEq => 'Equalizzatore';

  @override
  String get echoEqFlat => 'Piatto';

  @override
  String get echoEqBass => 'Bassi';

  @override
  String get echoEqVocal => 'Voce';

  @override
  String get echoEqBright => 'Brillante';

  @override
  String get echoEqPodcast => 'Podcast';

  @override
  String get echoEqNight => 'Notte';

  @override
  String get echoCrossfade => 'Dissolvenza incrociata';

  @override
  String echoCrossfadeSeconds(int count) {
    return '$count s';
  }

  @override
  String get echoGapless => 'Senza pausa';

  @override
  String get echoReplayGain => 'Normalizzazione volume';

  @override
  String get echoLoudnessIntegrated => 'Loudness integrata';

  @override
  String get echoLoudnessTruePeak => 'Picco reale';

  @override
  String get echoLoudnessRange => 'Intervallo di loudness';

  @override
  String echoSleepRemaining(String time) {
    return 'Sonno tra $time';
  }

  @override
  String get ratingUpper => 'VALUTAZIONE';

  @override
  String get sortHighestRated => 'Più votati';

  @override
  String get searchRatingUnknownNote =>
      'alcuni risultati non hanno una valutazione';

  @override
  String get profileEditProfile => 'Modifica profilo';

  @override
  String get profileKidsProfile => 'Profilo bambini';

  @override
  String get profileAddBio => 'Aggiungi una bio';

  @override
  String get profileInProgress => 'In corso';

  @override
  String get profileRemote => 'Telecomando';

  @override
  String get profileRemoteHint => 'Controlla la tua TV con questo telefono';

  @override
  String profileSwitchProfile(String name) {
    return 'Cambia profilo: $name';
  }

  @override
  String profileAvatarSemantics(String name) {
    return 'Avatar di $name';
  }

  @override
  String get profileMyListHint => 'Apri la tua lista salvata';

  @override
  String get profileHistoryHint => 'Apri la cronologia di visione e lettura';

  @override
  String get profileChooseAvatar => 'Scegli avatar';

  @override
  String get profileChangeAvatar => 'Cambia avatar';

  @override
  String get profileRemoveAvatar => 'Rimuovi avatar';

  @override
  String get profileAvatarLabel => 'Avatar del profilo';

  @override
  String get profilePhotoFromGallery => 'Foto dalla galleria';

  @override
  String get profilePhotoFromGallerySubtitle =>
      'Scegli un\'immagine su questo dispositivo';

  @override
  String get profileAnimatedGifFile => 'File GIF animato';

  @override
  String get profileAnimatedGifFileSubtitle =>
      'Scegli un GIF su questo dispositivo';

  @override
  String get profileSearchGifs => 'Cerca GIF';

  @override
  String get profileSearchGifsSubtitle => 'Trova un avatar animato online';

  @override
  String get profileAddProfile => 'Aggiungi profilo';

  @override
  String get profileNewProfile => 'Nuovo profilo';

  @override
  String get profileUploading => 'Caricamento…';

  @override
  String get profileBio => 'Bio';

  @override
  String get profileBioHint => 'Aggiungi una breve bio';

  @override
  String get profileBioTooLong => 'La bio è troppo lunga';

  @override
  String get profileCover => 'Copertina del profilo';

  @override
  String get profileCoverSubtitle => 'Immagine facoltativa per il tuo profilo';

  @override
  String get profileAddCover => 'Aggiungi copertina';

  @override
  String get profileChangeCover => 'Cambia copertina';

  @override
  String get profileRemoveCover => 'Rimuovi copertina';

  @override
  String get profileKidsSubtitle =>
      'Nascondi i titoli del catalogo vietati ai minori';

  @override
  String get profileUsePrimarySources => 'Usa le fonti principali';

  @override
  String get profileUsePrimarySourcesOnSubtitle =>
      'Condivide le fonti del profilo principale. Solo esso può aggiungerle o rimuoverle.';

  @override
  String get profileUsePrimarySourcesOffSubtitle =>
      'Questo profilo mantiene il proprio elenco di fonti, inizialmente vuoto.';

  @override
  String get profileKidsDisclaimer =>
      'I profili bambini nascondono i titoli del catalogo vietati ai minori solo quando le classificazioni sono disponibili. Questo non è un blocco parentale.';

  @override
  String get profileDeleteProfile => 'Elimina profilo';

  @override
  String get profileLockRequiredSubtitle =>
      'PIN richiesto per aprire questo profilo';

  @override
  String get profileCouldNotUpdateAccountName =>
      'Impossibile aggiornare il nome dell\'account';

  @override
  String get profileCouldNotUpdateProfileName =>
      'Impossibile aggiornare il nome del profilo';

  @override
  String get profileCouldNotRestoreAccountName =>
      'Impossibile ripristinare il nome dell\'account; controlla la connessione';

  @override
  String get profileSavedOnDeviceSyncRetry =>
      'Salvato su questo dispositivo; la sincronizzazione cloud riproverà.';

  @override
  String get profileGifTooLarge =>
      'Questo GIF è troppo grande per essere ottimizzato in sicurezza. Prova un file più piccolo.';

  @override
  String get profileGifProcessFailed =>
      'Impossibile elaborare o caricare questo GIF. Prova un file più piccolo o controlla la connessione.';

  @override
  String get profileGifReadFailed => 'Impossibile leggere quel file GIF.';

  @override
  String get profilePhotoUploadFailed => 'Impossibile caricare la foto';

  @override
  String get profileCoverSignIn => 'Accedi per caricare una copertina';

  @override
  String get profileCoverUploadFailed =>
      'Impossibile caricare la copertina. Prova un\'altra immagine.';

  @override
  String get profileActionChangeAvatar => 'cambiare un avatar del profilo';

  @override
  String get profileActionUploadAvatar => 'caricare un avatar del profilo';

  @override
  String get profileActionUploadCover => 'caricare una copertina del profilo';

  @override
  String get downloadStorageBudget => 'Budget di archiviazione';

  @override
  String get downloadBudgetNoLimit => 'Nessun limite';

  @override
  String get downloadSkipsWatched =>
      'Gli episodi visti e scaricati vengono saltati';

  @override
  String downloadBudgetTrimmed(int count) {
    return '$count esclusi dal budget';
  }

  @override
  String get downloadBlockedKids =>
      'I download in blocco sono disattivati per i profili bambini su questo titolo';

  @override
  String get downloadBlockedAdult =>
      'Attiva i titoli per adulti nelle Impostazioni per scaricare questo titolo in blocco';

  @override
  String downloadNextVolume(int volume, int count) {
    return 'Volume $volume · $count capitoli';
  }

  @override
  String get pluginKindDownload => 'Download';

  @override
  String get pluginCapDownloadPolicyProvide => 'Fornire la policy di download';

  @override
  String get pluginExecutorTitle => 'Esecutore estensione';

  @override
  String get pluginExecutorDeclarativeOnly =>
      'Solo dichiarativo: Hutatsu interpreta un piano verificato; il codice di terzi non viene mai eseguito.';

  @override
  String get pluginExecutorStatusIdle => 'In attesa';

  @override
  String get pluginExecutorStatusRunning => 'In corso';

  @override
  String get pluginExecutorStatusSucceeded => 'Riuscito';

  @override
  String get pluginExecutorStatusFailed => 'Fallito';

  @override
  String get pluginExecutorStatusBlocked => 'Bloccato';

  @override
  String get pluginExecutorLastOperation => 'Ultima operazione';

  @override
  String get pluginExecutorOperationSearch => 'Cerca';

  @override
  String get pluginExecutorOperationDetail => 'Dettaglio';

  @override
  String get pluginExecutorOperationEpisodes => 'Episodi';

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
  String get pluginCapCastProvide => 'Fornire il cast';

  @override
  String get suggestedRepoRateLimited => 'Limite di velocità (429)';

  @override
  String get suggestedRepoBlocked => 'Bloccato';

  @override
  String get fineSpeed => 'Velocità fine';

  @override
  String get audioEqualizer => 'Equalizzatore';

  @override
  String get eqPresetFlat => 'Piatto';

  @override
  String get eqPresetBass => 'Bassi';

  @override
  String get eqPresetVoice => 'Voce';

  @override
  String get eqPresetTreble => 'Alti';

  @override
  String get eqPresetNight => 'Notte';

  @override
  String get eqPresetAnime => 'Anime';

  @override
  String get eqPresetCustom => 'Personalizzato';

  @override
  String get abRepeat => 'Ripetizione A–B';

  @override
  String get abRepeatOff => 'Ripeti un tratto scelto di questo episodio.';

  @override
  String get abRepeatStartSet => 'Inizio impostato';

  @override
  String get abRepeatSetStart => 'Imposta inizio (A)';

  @override
  String get abRepeatSetEnd => 'Imposta fine (B)';

  @override
  String get abRepeatClear => 'Cancella ripetizione';

  @override
  String abRepeatLoops(int count) {
    return '$count ripetizioni';
  }

  @override
  String get managedExtensions => 'Estensioni gestite';

  @override
  String get managedExtensionsDesc =>
      'Estensioni ufficiali Hutatsu e della comunità in un unico catalogo.';

  @override
  String get managedExtensionsOfficial => 'Ufficiale';

  @override
  String get managedExtensionsCommunity => 'Comunità';

  @override
  String get managedExtensionsSearch => 'Cerca estensioni';

  @override
  String get managedExtensionsOfficialNote =>
      'Le estensioni ufficiali per sito sono gestite automaticamente. Non devi inserire nulla.';

  @override
  String get managedExtensionsCommunityNote =>
      'Le estensioni della comunità non vengono installate automaticamente. Scegli cosa scaricare e installare da questa app.';

  @override
  String get managedExtensionsUnavailable =>
      'Le estensioni non sono disponibili per questo profilo o modalità.';

  @override
  String get managedExtensionsIndexUnavailable =>
      'L’indice delle estensioni gestite non è ancora disponibile. Nulla è stato installato automaticamente.';

  @override
  String get managedExtensionsNoMatches =>
      'Nessuna estensione corrisponde alla ricerca o al filtro.';

  @override
  String get managedExtensionsManagedAutomatically => 'Gestita automaticamente';

  @override
  String get managedExtensionsUnverified => 'Non verificata';

  @override
  String get managedExtensionsAdult => '18+';

  @override
  String get managedExtTitle => 'Estensioni gestite';

  @override
  String managedExtHubCount(int count) {
    return '$count fonti di estensioni';
  }

  @override
  String get managedExtBlocked =>
      'Le estensioni non sono disponibili per questo profilo.';

  @override
  String get managedExtOffline =>
      'Offline: ultimo catalogo noto. Nuove installazioni in pausa.';

  @override
  String get managedExtNotPublished =>
      'L\'indice delle estensioni gestite non è ancora pubblicato.';

  @override
  String get managedExtEmpty => 'Nessuna sorgente di estensioni qui per ora.';

  @override
  String get managedExtOfficial => 'Ufficiale · gestita automaticamente';

  @override
  String get managedExtUnverified => 'Community · non verificata';

  @override
  String get managedExtOfficialFilter => 'Ufficiale';

  @override
  String get managedExtCommunityFilter => 'Community';

  @override
  String get managedExtOfficialSection =>
      'Ufficiale per sito — gestita automaticamente, nulla da inserire';

  @override
  String get managedExtCommunitySection =>
      'Community — non verificata, installala solo tu';

  @override
  String get managedExtAutoManaged => 'Gestita automaticamente';

  @override
  String get managedExtNotInstalled => 'Non installata';

  @override
  String get managedExtEnabled => 'Attiva';

  @override
  String get managedExtDisabled => 'Disattivata';

  @override
  String get managedExtInstalling => 'Installazione…';

  @override
  String get managedExtFailed => 'Installazione non riuscita';

  @override
  String get managedExtHealthUnknown => 'Stato sconosciuto';

  @override
  String get managedExtHealthHealthy => 'Integra';

  @override
  String get managedExtHealthDegraded => 'Degradata';

  @override
  String get managedExtHealthDown => 'Non funzionante';

  @override
  String get managedExtHealthBlocked => 'Bloccata';

  @override
  String get managedExtSelectInstall =>
      'Premi OK per installarla tu (non verificata)';

  @override
  String get managedExtSelectUpdate => 'Premi OK per aggiornarla tu';

  @override
  String get managedExtSelectRetry => 'Premi OK per riprovare';

  @override
  String get managedExtSelectEnable => 'Premi OK per attivare';

  @override
  String get managedExtSelectDisable => 'Premi OK per disattivare';

  @override
  String get managedExtInconsistent =>
      'Sorgente incoerente — azioni disattivate';

  @override
  String get managedExtDetailTitle => 'Dettagli estensione';

  @override
  String get managedExtDetailSelect => 'Premi OK per dettagli e autorizzazioni';

  @override
  String get managedExtTrust => 'Fiducia';

  @override
  String get managedExtSourceId => 'ID fonte';

  @override
  String get managedExtSiteId => 'ID sito';

  @override
  String get managedExtIndexHost => 'Host indice';

  @override
  String get managedExtIndexUrl => 'URL indice';

  @override
  String get managedExtAdultContent => 'Contenuti per adulti (18+)';

  @override
  String get managedExtAutoUpdate => 'Aggiornamenti automatici';

  @override
  String get managedExtManualOnly => 'Solo installazione manuale';

  @override
  String get managedExtRefreshHours => 'Intervallo di aggiornamento (ore)';

  @override
  String get managedExtPermissions => 'Autorizzazioni';

  @override
  String get managedExtPermissionsUnknown =>
      'Autorizzazioni sconosciute: non è stato dichiarato a cosa può accedere questa estensione. L\'installazione è bloccata finché non saranno note.';

  @override
  String get managedExtPermissionsNone => 'Nessuna autorizzazione dichiarata.';

  @override
  String get managedExtPermissionSensitive => 'Sensibile';

  @override
  String get managedExtSensitiveWarning =>
      'Avviso: questa estensione richiede autorizzazioni sensibili, contrassegnate sotto. Richiedono la tua approvazione esplicita.';

  @override
  String get managedExtCommunityWarning =>
      'Estensione della community, non verificata. Hutatsu non l\'ha revisionata. Installala solo se ti fidi della fonte.';

  @override
  String get managedExtOfficialNote =>
      'Estensione ufficiale per sito, verificata da Hutatsu e gestita automaticamente. Niente da inserire.';

  @override
  String get managedExtActionInstall => 'Installala tu stesso (non verificata)';

  @override
  String get managedExtActionUpdate => 'Aggiornala tu stesso';

  @override
  String get managedExtActionRetry => 'Riprova installazione';

  @override
  String get managedExtActionEnable => 'Attiva';

  @override
  String get managedExtActionDisable => 'Disattiva';

  @override
  String get managedExtPermCatalogProvide => 'Fornire catalogo';

  @override
  String get managedExtPermSearchProvide => 'Fornire ricerca';

  @override
  String get managedExtPermMediaResolve => 'Risolvere link multimediali';

  @override
  String get managedExtPermPlaybackProvide => 'Fornire riproduzione';

  @override
  String get managedExtPermSubtitleProvide => 'Fornire sottotitoli';

  @override
  String get managedExtPermChapterProvide => 'Fornire capitoli';

  @override
  String get managedExtPermPageProvide => 'Fornire pagine';

  @override
  String get managedExtPermTtsProvide =>
      'Sintesi vocale (legge il testo attuale)';

  @override
  String get managedExtPermDictionaryProvide =>
      'Dizionario (vede le parole cercate)';

  @override
  String get managedExtPermReadingModeProvide =>
      'Modalità di lettura (vede cosa leggi)';

  @override
  String get managedExtPermMetadataProvide => 'Fornire metadati';

  @override
  String get managedExtPermSyncRead => 'Leggere i dati di sincronizzazione';

  @override
  String get managedExtPermSyncWrite => 'Scrivere i dati di sincronizzazione';

  @override
  String get managedExtPermTrackerSyncProvide =>
      'Sincronizzare tracker (stato)';

  @override
  String get managedExtPermBackupProvide => 'Accesso ai backup (cifrati)';

  @override
  String get managedExtPermNetworkFetch => 'Accesso alla rete';

  @override
  String get managedExtPermOwnStorage => 'Archiviazione propria';

  @override
  String get managedExtPermDownloadWrite => 'Scrivere download';

  @override
  String get managedExtPermDownloadPolicyProvide =>
      'Download policy (queue and budget, can only tighten)';

  @override
  String get managedExtPermNotificationPolicyProvide =>
      'Notification policy (triggers and quiet hours)';

  @override
  String get managedExtPermNotificationShow => 'Mostrare notifiche';

  @override
  String get managedExtPermCastProvide =>
      'Trasmettere ai dispositivi (media e titolo)';

  @override
  String get managedExtPermLockPolicyProvide =>
      'Criteri di blocco profilo (solo rafforzare)';

  @override
  String get pluginInstallBannerTitle => 'Estensioni gestite';

  @override
  String get pluginInstallBannerBody =>
      'Hutatsu interpreta solo voci dichiarative verificate tramite hash. Il codice di terze parti non viene mai eseguito. Le estensioni restano disattivate finché non vengono abilitate per profilo e l\'installazione è chiusa per profili Bambini e in incognito.';

  @override
  String get detailSubtitleMatrixTitle => 'Lingue dei sottotitoli';

  @override
  String detailSubtitleMatrixKnown(int known, int total) {
    return '$known episodi su $total controllati';
  }

  @override
  String get detailSubtitleMatrixNote =>
      'Le lingue compaiono quando la fonte di un episodio è stata risolta o l\'episodio è stato scaricato. Gli episodi non controllati sono sconosciuti, non senza sottotitoli.';

  @override
  String get detailSubtitleFavourite => 'Lingua dei sottotitoli preferita';

  @override
  String get detailSubtitleNoFavourite => 'Nessun preferito';

  @override
  String detailSubtitleOnlyFavourite(String language) {
    return 'Solo episodi noti con $language';
  }

  @override
  String get detailSubtitleOnlyFavouriteGeneric =>
      'Solo episodi nella mia lingua preferita';

  @override
  String get detailSubtitleLanguageUnknown => 'Lingua sconosciuta';

  @override
  String get detailSubtitleNoneKnown =>
      'Nessuna traccia di sottotitoli nella fonte controllata';

  @override
  String detailSubtitleNoFavouriteEpisodes(String language) {
    return 'Nessun episodio controllato ha ancora sottotitoli in $language';
  }

  @override
  String get managedExtIndexLive =>
      'Il catalogo è aggiornato dall\'indice principale.';

  @override
  String get managedExtIndexMirror =>
      'Indice principale irraggiungibile — catalogo dal mirror di riserva.';

  @override
  String get managedExtIndexCache =>
      'Offline — ultimo catalogo verificato salvato su questo dispositivo.';

  @override
  String get managedExtIndexBundled => 'Offline — catalogo incluso nell\'app.';

  @override
  String get managedExtIndexAllFailed =>
      'Impossibile caricare il catalogo delle estensioni da qualsiasi fonte.';

  @override
  String get managedExtIndexLoading =>
      'Caricamento del catalogo delle estensioni…';

  @override
  String managedExtIndexAgeHours(int hours) {
    return 'I dati del catalogo hanno $hours ore.';
  }

  @override
  String managedExtIndexAgeDays(int days) {
    return 'I dati del catalogo hanno $days giorni.';
  }

  @override
  String get managedExtIndexStale =>
      'Questo catalogo potrebbe non essere aggiornato.';

  @override
  String get managedExtRetryIndex => 'Riprova a caricare il catalogo';

  @override
  String managedExtRetryInMinutes(int minutes) {
    return 'Prossimo tentativo tra circa $minutes minuti.';
  }

  @override
  String managedExtRetryInHours(int hours) {
    return 'Prossimo tentativo tra circa $hours ore.';
  }

  @override
  String get managedExtRetryAutomatic => 'Hutatsu riproverà automaticamente.';

  @override
  String managedExtQuarantinedCount(int count) {
    return '$count voci sono in quarantena e nascoste fino alla verifica.';
  }

  @override
  String get managedExtFailureNetwork => 'Indice irraggiungibile.';

  @override
  String get managedExtFailureInvalid =>
      'L\'indice non ha superato la verifica ed è stato rifiutato.';

  @override
  String get managedExtFailureRollback =>
      'È stato offerto un indice più vecchio ed è stato rifiutato.';

  @override
  String get managedExtFailureStaleCache =>
      'Il catalogo salvato era troppo vecchio o danneggiato.';

  @override
  String get managedExtFailureNoSource =>
      'Nessuna fonte di catalogo disponibile.';

  @override
  String get managedExtPhoneSearchHint => 'Cerca fonti di estensioni';

  @override
  String get managedExtConfirmInstallTitle =>
      'Installare un\'estensione non verificata?';

  @override
  String get backupIncognitoClosed =>
      'Disattiva la modalità in incognito per esportare o ripristinare un backup.';

  @override
  String get backupProfileStillLoading =>
      'Il tuo profilo è ancora in caricamento. Riprova tra un momento.';

  @override
  String get backupWrongPasswordOrChanged =>
      'Password errata, oppure il file di backup è stato modificato. Nulla è stato ripristinato.';

  @override
  String get backupFingerprintMismatchNothingRestored =>
      'L\'impronta non corrispondeva. Nulla è stato ripristinato.';

  @override
  String get backupContainsCredentialFieldsRefused =>
      'Il backup contiene campi di credenziali ed è stato rifiutato.';

  @override
  String get backupEncryptedCouldNotBeUsed =>
      'Quel backup crittografato non ha potuto essere usato. Nulla è stato modificato.';

  @override
  String get encryptedBackupSavedTitle => 'Backup crittografato salvato';

  @override
  String get encryptedBackupKeepFingerprint =>
      'Conserva questa impronta SHA-256 con il file. Il ripristino ti chiederà di digitarla esattamente.';

  @override
  String backupCredentialFieldsExcluded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count campi di credenziali sono stati esclusi dal backup.',
      one: '$count campo di credenziali è stato escluso dal backup.',
    );
    return '$_temp0';
  }

  @override
  String get backupCouldNotSaveUnchanged =>
      'Impossibile salvare il backup. I tuoi dati attuali sono invariati.';

  @override
  String get saveLegacyPlaintextTitle => 'Salvare il vecchio backup in chiaro?';

  @override
  String get saveLegacyPlaintextWarning =>
      'Questo file NON è crittografato: chiunque lo ottenga può leggere le tue fonti, la tua lista e le tue impostazioni. Usa il backup crittografato a meno che tu non abbia bisogno del vecchio formato.';

  @override
  String get savePlaintextLabel => 'Salva in chiaro';

  @override
  String get restoreLegacyPlaintextTitle =>
      'Ripristinare il vecchio backup in chiaro?';

  @override
  String get restoreLegacyPlaintextWarning =>
      'Questo è un vecchio file di backup non crittografato. Ripristinalo solo se lo hai creato tu e ti fidi della sua origine.';

  @override
  String get restoreLabel => 'Ripristina';

  @override
  String get createBackupSection => 'Crea un backup';

  @override
  String get saveEncryptedBackupFile => 'Salva file di backup crittografato';

  @override
  String get saveEncryptedBackupSubtitle =>
      'File protetto da password con impronta SHA-256 da verificare al ripristino';

  @override
  String get saveLegacyPlaintextFile => 'Salva vecchio file in chiaro';

  @override
  String get saveLegacyPlaintextSubtitle =>
      'Vecchio formato non crittografato — chiunque abbia il file può leggerlo';

  @override
  String get restoreBackupSection => 'Ripristina un backup';

  @override
  String get passwordsDoNotMatch => 'Le password non corrispondono.';

  @override
  String get encryptedBackupPasswordTitle =>
      'Password del backup crittografato';

  @override
  String get unlockEncryptedBackupTitle => 'Sblocca backup crittografato';

  @override
  String get encryptedBackupPasswordBody =>
      'Questa password crittografa l\'intero file di backup. Hutatsu non la conserva e non può recuperarla: senza di essa il backup non può essere ripristinato.';

  @override
  String get unlockEncryptedBackupBody =>
      'Inserisci la password usata quando questo backup crittografato è stato salvato. Non viene ancora ripristinato nulla.';

  @override
  String get confirmPasswordLabel => 'Conferma password';

  @override
  String get backupPinMismatchError =>
      'Non corrisponde all\'impronta del backup. Nulla è stato ripristinato.';

  @override
  String get backupPinFieldLabel => 'Digita l\'impronta SHA-256 per applicare';

  @override
  String get confirmEncryptedBackupTitle => 'Conferma backup crittografato';

  @override
  String get confirmEncryptedBackupBody =>
      'Il backup è stato decrittografato ma NON applicato. Confronta questa impronta SHA-256 con quella mostrata quando il backup è stato creato, poi digitala esattamente per ripristinare.';

  @override
  String get protectAddonBackupTitle => 'Proteggi backup degli addon';

  @override
  String get unlockAddonBackupTitle => 'Sblocca backup degli addon';

  @override
  String get protectAddonBackupBody =>
      'Gli URL degli addon possono contenere token privati dell\'account. Conserva questa password per ripristinarli su un altro dispositivo.';

  @override
  String get unlockAddonBackupBody =>
      'Inserisci la password usata quando questo backup è stato salvato.';

  @override
  String get backupFormatNotHutatsu => 'Questo non è un backup di Hutatsu.';

  @override
  String get backupFormatNewerVersion =>
      'Creato da una versione più recente di Hutatsu.';

  @override
  String get backupFormatAddonUnsupported =>
      'Questa build non può ripristinare il backup degli addon.';

  @override
  String continueWithProvider(String provider) {
    return 'Continua con $provider';
  }

  @override
  String get orDivider => 'o';

  @override
  String get providerSignInUnavailable =>
      'Questa opzione di accesso non è disponibile. Usa l\'e-mail.';

  @override
  String get providerSignInFailed =>
      'Impossibile avviare questo accesso. Riprova o usa l\'e-mail.';

  @override
  String get completeVerification => 'Completa la verifica qui sotto';

  @override
  String get tooManyAuthAttempts => 'Troppi tentativi. Riprova più tardi.';

  @override
  String get signOutOtherDevices => 'Esci dagli altri dispositivi';

  @override
  String get signOutOtherDevicesConfirm =>
      'Questo disconnette il tuo account da tutti gli altri dispositivi, incluse le TV. Questo dispositivo resta connesso. Gli altri potrebbero mantenere l\'accesso finché il token di sessione non scade.';

  @override
  String get signOutEverywhere => 'Esci ovunque';

  @override
  String get signOutEverywhereConfirm =>
      'Questo disconnette il tuo account da tutti i dispositivi, incluso questo. Gli altri potrebbero mantenere l\'accesso finché il token di sessione non scade.';

  @override
  String get otherDevicesSignedOut =>
      'Gli altri dispositivi sono stati disconnessi';

  @override
  String get sessionRevokeFailed =>
      'Impossibile disconnettere gli altri dispositivi. Controlla la connessione e riprova.';

  @override
  String get downloadsHutatsu => 'Download › Hutatsu';

  @override
  String get openHutatsuOnYourNphoneAndScan =>
      'Apri Hutatsu sul tuo\\ntelefono e scansiona';

  @override
  String
  get onTheHutatsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR =>
      'Nell’app Hutatsu sul telefono, apri\\n«Associa una TV» e inserisci questo codice — oppure scansiona il QR.';

  @override
  String get openHutatsuOnYourTVAndSignInWithYourPhoneToSeeIt =>
      'Apri Hutatsu sulla TV e accedi con il telefono per vederlo.';

  @override
  String get reopenHutatsuToSeeRestoredLibrarySources =>
      'Riapri Hutatsu per vedere libreria e sorgenti ripristinate.';

  @override
  String get hutatsuProviders => 'Provider Hutatsu';

  @override
  String get addHutatsuRepo => 'Aggiungi repo Hutatsu';

  @override
  String get savedToDownloadsHutatsu => 'Salvato in Download › Hutatsu';

  @override
  String get hutatsu => 'Hutatsu';

  @override
  String get danmakuShortLabel => 'Danmaku';

  @override
  String get mfaTitle => 'Autenticazione a due fattori';

  @override
  String get mfaSubtitle =>
      'Proteggi l\'accesso con un codice di autenticazione';

  @override
  String get mfaStatusOn => 'Attivo — codice richiesto all\'accesso';

  @override
  String get mfaStatusOff => 'Disattivato';

  @override
  String get mfaStatusUnknown => 'Stato non disponibile';

  @override
  String get mfaEnable => 'Attiva';

  @override
  String get mfaDisable => 'Disattiva';

  @override
  String get mfaEnabledMessage =>
      'L\'autenticazione a due fattori è attiva. Gli altri dispositivi sono stati disconnessi.';

  @override
  String get mfaDisabledMessage =>
      'L\'autenticazione a due fattori è disattivata.';

  @override
  String get mfaScanQr =>
      'Scansiona questo codice QR con la tua app di autenticazione, poi inserisci il codice a 6 cifre mostrato. Il segreto viene mostrato una sola volta.';

  @override
  String get mfaManualSecret => 'Oppure inserisci questo segreto manualmente:';

  @override
  String get mfaCodeHint => 'Codice a 6 cifre';

  @override
  String get mfaVerify => 'Verifica';

  @override
  String get mfaChallengeTitle => 'Inserisci il tuo codice';

  @override
  String get mfaChallengeBody =>
      'Inserisci il codice a 6 cifre della tua app di autenticazione per completare l\'accesso.';

  @override
  String get mfaChallengeUnsupported =>
      'Questo account usa un metodo di verifica dell\'accesso che Hutatsu non può completare qui. Annulla per uscire su questo dispositivo.';

  @override
  String get mfaInvalidCode =>
      'Quel codice non è stato accettato. Controlla la tua app di autenticazione e riprova.';

  @override
  String get mfaMalformedCode => 'Inserisci il codice a 6 cifre.';

  @override
  String get mfaCooldown => 'Troppi tentativi di codice. Riprova più tardi.';

  @override
  String get mfaNotEnabledOnServer =>
      'L\'autenticazione a due fattori non è ancora abilitata per Hutatsu. Deve prima essere attivata nella dashboard Supabase.';

  @override
  String get mfaGateBlocked =>
      'Le impostazioni a due fattori non sono disponibili per questo profilo.';

  @override
  String get mfaUnavailable =>
      'Impossibile completare. Controlla la connessione e riprova.';

  @override
  String get mfaAlreadyEnabled =>
      'L\'autenticazione a due fattori è già attiva.';

  @override
  String get mfaNotEnabledOnAccount =>
      'L\'autenticazione a due fattori non è attiva per questo account.';

  @override
  String get mfaDisableBody =>
      'Inserisci la password e un codice di autenticazione attuale. Gli account che accedono solo tramite un provider non hanno una password e non possono disattivarlo qui.';

  @override
  String get mfaWrongPassword => 'Quella password non è stata accettata.';

  @override
  String get mfaEnableWarning =>
      'Dopo la verifica, gli altri dispositivi vengono disconnessi e a ogni accesso sarà richiesto un codice.';

  @override
  String get mfaCancelEnrollment => 'Annulla configurazione';

  @override
  String get statsShareBlocked =>
      'La condivisione non è disponibile al momento per proteggere la privacy di questo profilo.';

  @override
  String get aspectRatio => 'Proporzioni';

  @override
  String get portrait => 'Verticale';

  @override
  String get controlSlotTop => 'Barra superiore';

  @override
  String get controlSlotLeft => 'Lato sinistro';

  @override
  String get controlSlotRight => 'Lato destro';

  @override
  String get controlSlotHidden => 'Nascosto';

  @override
  String get settingsProfiles => 'Profili';

  @override
  String settingsWatchingAs(String name) {
    return 'Stai guardando come $name';
  }

  @override
  String get settingsSignInToSync => 'Accedi per sincronizzare';

  @override
  String get settingsTvRemoteControlSubtitle =>
      'Controlla questa TV con il telefono';

  @override
  String get settingsTvRemoteConnectSubtitle => 'Collegati alla tua TV';

  @override
  String get settingsLinkService => 'Collega un servizio';

  @override
  String settingsTrackersConnected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tracker collegati',
      one: '1 tracker collegato',
    );
    return '$_temp0';
  }

  @override
  String get settingsSourcePriority => 'Priorità fonti';

  @override
  String get settingsSourcePrioritySubtitle =>
      'Ordine in cui Auto Resolve prova le fonti';

  @override
  String get settingsThemeColour => 'Tema e colore';

  @override
  String get settingsThemeColourSubtitle =>
      'Colore accento, modalità scura e carattere';

  @override
  String get settingsAppFace => 'Icona, splash e banner';

  @override
  String get settingsAppFaceSubtitle => 'Come appare l\'app prima di aprirla';

  @override
  String get settingsPosterCards => 'Schede poster';

  @override
  String get settingsPosterCardsSubtitle =>
      'Forma ed etichette delle schede dei titoli';

  @override
  String get settingsHomeRowsSubtitle =>
      'Quali righe appaiono in Home e il loro ordine';

  @override
  String get settingsSearchStyle => 'Stile di ricerca';

  @override
  String get settingsSearchStyleSubtitle =>
      'Scegli Classico o Nuovo per la ricerca';

  @override
  String get settingsSearchStyleNew => 'Nuovo';

  @override
  String get settingsSearchLayoutSubtitle =>
      'Come si allineano i risultati delle varie fonti';

  @override
  String get settingsBatchDownloadStyleSubtitle =>
      'Come appare il foglio quando prendi un gruppo di episodi';

  @override
  String get settingsHomeBanner => 'Banner Home';

  @override
  String get settingsHomeBannerBlurb =>
      'Come il titolo in evidenza appare in Home.';

  @override
  String get settingsHutatsuLogs => 'Log Hutatsu';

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
      'Nessun testo ancora. Importa un file .lrc per questo brano.';

  @override
  String get echoLyricsImport => 'Importa .lrc';

  @override
  String get echoLyricsInvalid => 'Impossibile leggere quel file come testo.';

  @override
  String get echoLyricsPlain => 'Testo senza sincronizzazione';

  @override
  String get echoLyricsBlocked =>
      'Il testo non è disponibile per questo brano.';

  @override
  String get echoLyricsNotSaved =>
      'Non salvato in questa modalità: il testo importato resta solo in memoria.';

  @override
  String get betaSeriesNotConfigured =>
      'BetaSeries is not configured in this build yet';

  @override
  String get spoilerShield => 'Scudo antispoiler';

  @override
  String get spoilerShieldSubtitle =>
      'Sfoca sinossi e immagini degli episodi non ancora visti; tocca per rivelare';

  @override
  String get spoilerHiddenTapToReveal =>
      'Spoiler nascosto — tocca per rivelare';

  @override
  String get echoPersonalRadio => 'Radio personale';

  @override
  String get portableExportFile => 'Esporta formato aperto (JSON + CSV)';

  @override
  String get portableExportSubtitle =>
      'I tuoi dati come tabelle semplici leggibili da qualsiasi app';

  @override
  String get portableExportTitle => 'Esportare in formato aperto?';

  @override
  String get portableExportWarning =>
      'Questi file NON sono crittografati: chi li ottiene può leggere la tua lista, cronologia e impostazioni. Password e token sono esclusi.';

  @override
  String portableExportSaved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count file di esportazione salvati in Downloads/Hutatsu.',
      one: '$count file di esportazione salvato in Downloads/Hutatsu.',
    );
    return '$_temp0';
  }

  @override
  String get humanErrorOffline =>
      'Nessuna connessione. Controlla internet e riprova.';

  @override
  String get humanErrorTimeout =>
      'Ci ha messo troppo tempo. Controlla la connessione e riprova.';

  @override
  String get humanErrorRateLimited =>
      'Troppe richieste in questo momento. Aspetta un attimo e riprova.';

  @override
  String get humanErrorBlocked =>
      'Questa fonte sta bloccando la richiesta. Aprila nel browser o prova un\'altra fonte.';

  @override
  String get humanErrorNotFound =>
      'Non trovato. Controlla il link o prova un\'altra fonte.';

  @override
  String get humanErrorServer =>
      'Il server della fonte ha avuto un problema. Aspetta un attimo e riprova.';

  @override
  String get humanErrorInvalid =>
      'Quei dati non possono essere letti. Controlla il link o prova un\'altra fonte.';

  @override
  String get humanErrorStorage =>
      'Hutatsu non è riuscito a salvare su questo dispositivo. Libera spazio e riprova.';

  @override
  String get humanErrorUnknown =>
      'Qualcosa è andato storto. Riprova o prova un\'altra fonte.';

  @override
  String get brightnessSwipe => 'Scorri luminosità';

  @override
  String get volumeSwipe => 'Scorri volume';

  @override
  String get swapBrightnessVolumeSides =>
      'Scambia i lati di luminosità e volume';

  @override
  String get gestureSensitivity => 'Sensibilità dei gesti';

  @override
  String get gestureSensitivityLow => 'Bassa';

  @override
  String get gestureSensitivityNormal => 'Normale';

  @override
  String get gestureSensitivityHigh => 'Alta';

  @override
  String get modePresetTitle => 'Mode preset';

  @override
  String get detailOfflineTitle => 'Offline — dettagli salvati';

  @override
  String detailOfflineBody(String saved) {
    return 'Salvato $saved. Episodi, capitoli e progressi potrebbero non essere aggiornati finché non ti riconnetti.';
  }

  @override
  String get detailOfflineJustNow => 'proprio ora';

  @override
  String detailOfflineMinutesAgo(int minutes) {
    return '$minutes min fa';
  }

  @override
  String detailOfflineHoursAgo(int hours) {
    return '$hours h fa';
  }

  @override
  String detailOfflineDaysAgo(int days) {
    return '$days g fa';
  }

  @override
  String get bulkSelect => 'Selezione multipla';

  @override
  String get newSmartList => 'Nuova lista intelligente';

  @override
  String get smartListName => 'Nome della lista intelligente';

  @override
  String get addToCategory => 'Aggiungi a categoria';

  @override
  String bulkRemoveConfirm(int count) {
    return 'Rimuovere $count titoli dalla tua lista?';
  }

  @override
  String get deleteSmartListConfirm =>
      'Eliminare questa lista intelligente? I tuoi titoli restano nella lista.';

  @override
  String get music => 'Musica';

  @override
  String get musicContinueListening => 'Continua ad ascoltare';

  @override
  String get musicFavorites => 'Preferiti';

  @override
  String get musicPlaylists => 'Le tue playlist';

  @override
  String get musicCreatePlaylist => 'Crea playlist';

  @override
  String get musicPlaylistName => 'Nome playlist';

  @override
  String get musicAddToPlaylist => 'Aggiungi alla playlist';

  @override
  String get musicNoSource =>
      'Nessuna sorgente musicale è ancora attiva. Aggiungi un indice Echo e attiva un’estensione musicale per riempire questa dashboard.';

  @override
  String get musicManageSources => 'Gestisci sorgenti';

  @override
  String get musicSearchHint => 'Brano, album, artista o playlist';

  @override
  String get musicAll => 'Tutto';

  @override
  String get musicSongs => 'Brani';

  @override
  String get musicEmptyFavorites =>
      'Ancora nessun preferito. Tocca il cuore su un brano per tenerlo qui.';

  @override
  String get musicEmptyHistory =>
      'Ancora nulla riprodotto. I brani riprodotti appariranno qui.';

  @override
  String get musicEmptyPlaylists =>
      'Ancora nessuna playlist. Creane una e aggiungi brani dalla ricerca.';

  @override
  String get musicDownloadsNote =>
      'Nessun download. Scarica un audiolibro LibriVox dal suo menu e i suoi capitoli vivranno qui per l\'ascolto offline.';

  @override
  String get musicDownloadUnavailable => 'Scarica (non ancora attivo)';

  @override
  String get musicClearHistory => 'Cancella';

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
    return 'Notifiche, $count non lette';
  }

  @override
  String get markRead => 'Segna come letto';

  @override
  String get inboxDownloadDone => 'Download completato';

  @override
  String get inboxDownloadFailed => 'Download non riuscito';

  @override
  String inboxExtensionsUpdatedBody(int updated, int deferred) {
    return '$updated aggiornate · $deferred da confermare in Fonti';
  }

  @override
  String get inboxPrivateHidden =>
      'Le notifiche sono nascoste in questa modalità.';

  @override
  String get syncCenterTitle => 'Sincronizzazione';

  @override
  String get syncCenterTileHint => 'Stato e conflitti di sincronizzazione';

  @override
  String get syncCenterThisDevice => 'Questo dispositivo';

  @override
  String get syncCenterOtherDevices => 'Altri dispositivi';

  @override
  String get syncCenterOtherDevicesBody =>
      'Gli altri dispositivi non sono registrati in questa app, quindi non possono essere elencati qui. Le modifiche di un altro dispositivo compaiono sotto come conflitti o trattengono il blocco del profilo mentre sincronizza.';

  @override
  String get syncCenterLastSyncNever =>
      'Non ancora sincronizzato su questo dispositivo';

  @override
  String syncCenterLastSync(String time) {
    return 'Ultima sincronizzazione $time';
  }

  @override
  String syncCenterPending(int count) {
    return '$count in attesa di sincronizzazione';
  }

  @override
  String syncCenterConflicts(int count) {
    return 'Conflitti ($count)';
  }

  @override
  String get syncCenterUpToDate => 'Tutto è sincronizzato';

  @override
  String get syncCenterSyncNow => 'Sincronizza ora';

  @override
  String get syncCenterSyncing => 'Sincronizzazione…';

  @override
  String get syncCenterPausedKids =>
      'La sincronizzazione è in pausa per i profili Bambini.';

  @override
  String get syncCenterPausedIncognito =>
      'La sincronizzazione è disattivata in incognito. Nulla si sincronizza in incognito.';

  @override
  String get syncCenterPausedGuest =>
      'La sincronizzazione è in pausa per gli ospiti. Accedi per sincronizzare.';

  @override
  String get syncCenterPausedIdentity =>
      'La sincronizzazione è in pausa finché il profilo non è caricato.';

  @override
  String get syncCenterPausedSignIn =>
      'Accedi per sincronizzare tra dispositivi.';

  @override
  String get syncCenterUnavailable =>
      'La sincronizzazione non è disponibile al momento.';

  @override
  String get syncCenterNoConflicts =>
      'Nessun conflitto. Le modifiche di un altro dispositivo in conflitto con questo appariranno qui per la tua scelta.';

  @override
  String get syncCenterConflictTitle => 'Risolvi conflitto';

  @override
  String get syncCenterConflictBody =>
      'Questo elemento è cambiato su questo dispositivo e su un altro. Nessuna versione è stata sovrascritta.';

  @override
  String get syncCenterKeepThisDevice =>
      'Mantieni la versione di questo dispositivo';

  @override
  String get syncCenterKeepOtherDevice =>
      'Mantieni la versione dell\'altro dispositivo';

  @override
  String get syncCenterConfirmKeepThis =>
      'La versione di questo dispositivo sostituirà quella dell\'altro alla sincronizzazione.';

  @override
  String get syncCenterConfirmKeepOther =>
      'La versione dell\'altro dispositivo resta e la modifica di questo viene scartata.';

  @override
  String get syncCenterDeleted => 'eliminato';

  @override
  String get syncCenterEdited => 'modificato';

  @override
  String syncCenterServerVersion(int version) {
    return 'versione $version';
  }

  @override
  String syncCenterDetected(String time) {
    return 'rilevato $time';
  }

  @override
  String get syncCenterLeaseHeld =>
      'Un profilo è in uso su un altro dispositivo; alcune modifiche attendono.';

  @override
  String get syncCenterErrorGeneric =>
      'L\'ultima sincronizzazione non è terminata. Le modifiche restano in coda su questo dispositivo.';

  @override
  String get syncCollectionReadingHistory => 'Cronologia di lettura';

  @override
  String get syncCollectionSeriesGroups => 'Gruppi di serie';

  @override
  String get syncCollectionSubscriptions => 'Iscrizioni';

  @override
  String get syncCollectionBackup => 'Backup';

  @override
  String get accessibilityTitle => 'Accessibilità';

  @override
  String get accessibilitySubtitle =>
      'Dimensione carattere, contrasto, movimento e sottotitoli';

  @override
  String get accessibilityBlurb =>
      'Prova ogni modifica nell’anteprima. Nulla cambia finché non tocchi Applica e confermi; Annulla scarta la bozza.';

  @override
  String get accessibilityPreview => 'Anteprima';

  @override
  String get accessibilityPreviewSample =>
      'La volpe marrone veloce salta sopra il cane pigro';

  @override
  String get accessibilityFontSize => 'Dimensione carattere';

  @override
  String get accessibilityFontSizeHint =>
      'Dimensione del testo dell’app, oltre a quella di sistema';

  @override
  String get accessibilityHighContrast => 'Contrasto elevato';

  @override
  String get accessibilityHighContrastHint =>
      'Testo secondario e divisori più forti';

  @override
  String get accessibilityReduceMotion => 'Riduci movimento';

  @override
  String get accessibilityReduceMotionHint =>
      'Disattiva animazioni elenco e altri movimenti';

  @override
  String get accessibilitySubtitleSize => 'Dimensione sottotitoli';

  @override
  String get accessibilitySubtitleSizeHint =>
      'Dimensione del testo dei sottotitoli nel player; lo stile completo resta nel player';

  @override
  String get accessibilityConfirmTitle => 'Applicare queste modifiche?';

  @override
  String get accessibilityConfirmBody =>
      'Queste impostazioni di accessibilità saranno salvate su questo dispositivo.';

  @override
  String get accessibilityConfirmSessionBody =>
      'La modalità in incognito è attiva, quindi queste impostazioni valgono solo per questa sessione e non vengono salvate.';

  @override
  String get accessibilityBlocked =>
      'Solo un profilo adulto caricato può modificare le impostazioni di accessibilità. I profili Kids e un profilo non ancora caricato sono bloccati.';

  @override
  String get accessibilitySessionOnly =>
      'Incognito attivo: modifiche solo per questa sessione, non salvate.';

  @override
  String get accessibilitySaved => 'Impostazioni di accessibilità salvate';

  @override
  String get accessibilitySessionApplied =>
      'Applicato solo per questa sessione';

  @override
  String get accessibilityUnsaved =>
      'Modifiche non salvate — solo anteprima fino all’applicazione';

  @override
  String get dataSaver => 'Risparmio dati';

  @override
  String get dataSaverSubtitle => 'Un interruttore limita i dati ovunque';

  @override
  String get dataSaverBlurb =>
      'Con il risparmio dati attivo, Hutatsu consuma meno traffico su tutte le superfici qui sotto. Le impostazioni salvate non cambiano: disattivandolo tornano esattamente com\'erano.';

  @override
  String get dataSaverEffectQuality => 'Qualità automatica limitata a 480p';

  @override
  String get dataSaverEffectPrefetch =>
      'Nessun precaricamento speculativo nei Dettagli';

  @override
  String get dataSaverEffectImages =>
      'Poster e sfondi di una misura più piccoli';

  @override
  String get dataSaverEffectDownloads =>
      'Download intelligenti e torrent aspettano il Wi-Fi';

  @override
  String get dataSaverEffectTrailer =>
      'I trailer nei Dettagli non partono da soli';

  @override
  String get dataSaverManualNote =>
      'Scegliere a mano una qualità superiore nel player funziona ancora: sono limitate solo le scelte automatiche.';

  @override
  String get scheduleExportFailed =>
      'Impossibile esportare il calendario su questo dispositivo.';

  @override
  String get managedExtensionsChangelog => 'Registro delle modifiche';

  @override
  String get echoLyricsTranslate => 'Traduzione';

  @override
  String get echoLyricsOffset => 'Scarto';

  @override
  String get echoLyricsTranslateFailed =>
      'Traduzione non disponibile per questo testo.';

  @override
  String get audioEq => 'EQ audio';

  @override
  String get audioEqPresetFlat => 'Piatto';

  @override
  String get audioEqPresetDialog => 'Dialogo';

  @override
  String get audioEqPresetBass => 'Bassi';

  @override
  String get audioEqPresetDetail => 'Dettaglio';

  @override
  String get audioEqPresetNight => 'Notte';

  @override
  String audioEqToast(String preset) {
    return 'EQ audio: $preset';
  }

  @override
  String get haptics => 'Feedback aptico';

  @override
  String get hapticIntensityLight => 'Leggero';

  @override
  String get hapticIntensityFull => 'Completo';

  @override
  String get spoilerShieldUnavailableSubtitle =>
      'Non disponibile prima del caricamento del profilo.';

  @override
  String get spoilerShieldReveal => 'Tocca per rivelare lo spoiler';

  @override
  String get modeIndicatorOffline => 'Offline';

  @override
  String get themeAndColour => 'Tema e colore';

  @override
  String get backgroundColour => 'Colore di sfondo';

  @override
  String get backgroundColourSubtitle =>
      'Dietro ogni schermata; Home e Dettagli usano la tinta adattiva quando è attiva. Resta scuro per un testo leggibile';

  @override
  String get adaptiveColour => 'Colore adattivo';

  @override
  String get adaptiveColourSubtitle =>
      'Tinge lo sfondo di Home e Dettagli con il colore della locandina';

  @override
  String get posterAccent => 'Accento poster';

  @override
  String get posterAccentSubtitle =>
      'Il colore di accento segue il poster in Home e Dettaglio. Disattivato mantiene il colore scelto. Non usato su TV, profili bambini o in incognito.';

  @override
  String get titleArtwork => 'Grafica del titolo';

  @override
  String get titleArtworkSubtitle =>
      'Mostra il logo ufficiale del titolo invece del testo semplice in Dettagli';

  @override
  String get appFont => 'Carattere dell’app';

  @override
  String get appFontSubtitle =>
      'Tutto nell’app è disegnato con questo carattere';

  @override
  String get behaviour => 'Comportamento';

  @override
  String get reverseEpisodeListAlwaysOn => 'Inverti sempre l’elenco episodi';

  @override
  String get reverseEpisodeListSubtitle =>
      'Ogni schermata di dettaglio si apre dal più recente; il pulsante elenco lo inverte comunque per quella visita';

  @override
  String get hapticFeedback => 'Feedback aptico';

  @override
  String get hapticFeedbackSubtitle =>
      'Piccole vibrazioni a tocchi e gesti; mai in un profilo Bambino o in incognito';

  @override
  String get turnOffPureBlackBackgroundFirst =>
      'Disattiva prima lo sfondo nero puro';

  @override
  String backgroundColourPreview(String hueName) {
    return '$hueName · anteprima';
  }

  @override
  String get colourOrange => 'Arancione';

  @override
  String get colourLime => 'Lime';

  @override
  String get colourTeal => 'Verde acqua';

  @override
  String get colourCyan => 'Ciano';

  @override
  String get colourAzure => 'Azzurro';

  @override
  String get colourBlue => 'Blu';

  @override
  String get colourIndigo => 'Indaco';

  @override
  String get colourViolet => 'Viola';

  @override
  String get colourMagenta => 'Magenta';

  @override
  String get colourMuted => 'Smorzato';

  @override
  String get colourSoft => 'Morbido';

  @override
  String get colourRich => 'Intenso';

  @override
  String get colourFull => 'Pieno';

  @override
  String get colourDim => 'Tenue';

  @override
  String get colourDeep => 'Profondo';

  @override
  String get colourMax => 'Max';

  @override
  String get systemDefaultFontSubtitle => 'Carattere predefinito del telefono';

  @override
  String get fontPreviewSubtitle => 'Guarda anime, film e serie';

  @override
  String get downloadsOnFirstUse => 'Scaricato al primo utilizzo';

  @override
  String get fontDownloadFailed =>
      'Impossibile scaricare il carattere: sei ancora online?';

  @override
  String get posterCardsTitle => 'Schede poster';

  @override
  String get posterCardsSubtitle =>
      'Forma ed etichette delle schede dei titoli';

  @override
  String get posterCardShape => 'Forma';

  @override
  String get posterCardPortrait => 'Verticale';

  @override
  String get posterCardLandscape => 'Orizzontale';

  @override
  String get posterCardLandscapeNote =>
      'L’orizzontale usa uno sfondo quando disponibile. Altrimenti il poster completo viene mostrato senza ritaglio.';

  @override
  String get posterCardSizeSection => 'Dimensione';

  @override
  String get posterPortraitCardSize => 'Dimensione scheda verticale';

  @override
  String get posterLandscapeCardSize => 'Dimensione scheda orizzontale';

  @override
  String get posterCardSizeNote =>
      'La dimensione vale per righe e griglie di poster in tutta l’app.';

  @override
  String get posterCardTitleSection => 'Titolo';

  @override
  String get posterTitlePlacement => 'Posizione del titolo';

  @override
  String get posterTitlePlacementAutomatic => 'Automatica';

  @override
  String get posterTitlePlacementInside => 'Dentro l’immagine';

  @override
  String get posterTitlePlacementBelow => 'Sotto l’immagine';

  @override
  String get posterCardTitleArtwork => 'Grafica del titolo';

  @override
  String get posterCardTitleArtworkSubtitle =>
      'Usa il logo reale quando disponibile; altrimenti mostra testo';

  @override
  String get posterCardLabels => 'Etichette';

  @override
  String get posterSourceReportedSubtitle =>
      'Mostrato quando la fonte lo segnala';

  @override
  String get posterSubDubBadge => 'Sottotitoli / doppiaggio';

  @override
  String get posterScoreBadgeSubtitle =>
      'Valutazione del catalogo quando disponibile';

  @override
  String get posterGenreBadgeSubtitle => 'Primo genere disponibile';

  @override
  String get posterGenreLandscapeOnlySubtitle =>
      'Disponibile solo sulle schede orizzontali';

  @override
  String get posterAdultBadge => 'Classificazione 18+';

  @override
  String get posterAdultBadgeSubtitle =>
      'Solo per titoli esplicitamente contrassegnati come per adulti';

  @override
  String get posterWatchProgressBadge => 'Avanzamento visione';

  @override
  String get posterWatchProgressBadgeSubtitle =>
      'Solo quando il tracker fornisce un conteggio visto';

  @override
  String get posterCardSizeSmall => 'Piccola';

  @override
  String get posterCardSizeLarge => 'Grande';

  @override
  String get modeKids => 'Bambini';

  @override
  String get modeKidsActive => 'La modalità bambini è attiva';

  @override
  String get modeOffline => 'Offline';

  @override
  String get modeOfflineActive => 'Offline, nessuna connessione a Internet';

  @override
  String get coachMarkGotIt => 'Capito';

  @override
  String get coachMarksSetting => 'Suggerimenti funzioni';

  @override
  String get coachMarksSettingSubtitle =>
      'Mostra suggerimenti una sola volta quando una funzione appare per la prima volta';

  @override
  String get coachMarkSettingsSearchTitle => 'Trova subito un\'impostazione';

  @override
  String get coachMarkSettingsSearchBody =>
      'Scrivi nella ricerca qui sopra per andare dritto a un\'impostazione senza sfogliare tutte le sezioni.';

  @override
  String get coachMarkDownloadsTitle => 'I tuoi download sono qui';

  @override
  String get coachMarkDownloadsBody =>
      'Episodi e capitoli scaricati compaiono qui e si riproducono offline. Apri un titolo per gestire i suoi episodi.';

  @override
  String get globalCatalog => 'Catalogo globale';

  @override
  String get globalCatalogUnavailable =>
      'Impossibile raggiungere il catalogo globale.';

  @override
  String get detailEpisodeSourceMatrixTitle =>
      'Disponibilità episodio × sorgente';

  @override
  String get detailEpisodeSourceMatrixNote =>
      'Le sorgenti compaiono quando un episodio è stato risolto o scaricato. Gli episodi non verificati sono sconosciuti, non non disponibili, e una sorgente assente da un elenco risolto non prova che non abbia l\'episodio.';

  @override
  String get detailEpisodeSourceAvailable => 'Disponibile';

  @override
  String get detailEpisodeSourceNotInResolve => 'Non nell\'elenco risolto';

  @override
  String get detailEpisodeSourceUnknown => 'Sconosciuto';

  @override
  String get detailEpisodeSourceSubtitle => 'Sottotitoli';

  @override
  String get detailEpisodeSourceSubtitleUnknown => 'sconosciuti';

  @override
  String get detailEpisodeSourceSubtitleNone => 'nessuno su questa sorgente';

  @override
  String get detailEpisodeSourceAudioUnknown => 'sconosciuto';

  @override
  String detailEpisodeSourceUnknownEpisodes(int count) {
    return '$count episodi non ancora verificati';
  }

  @override
  String detailEpisodeSourceMoreSources(int count) {
    return '$count altre sorgenti note non mostrate';
  }

  @override
  String get localLibraryTitle => 'Libreria locale';

  @override
  String get localLibrarySubtitle =>
      'File EPUB, CBZ e PDF su questo dispositivo';

  @override
  String get localLibraryImport => 'Importa libro';

  @override
  String get localLibraryEmpty =>
      'Nessun libro locale. Importa un file EPUB, CBZ o PDF.';

  @override
  String get localLibraryGateClosed =>
      'La libreria locale non è disponibile per questo profilo al momento.';

  @override
  String localLibraryNoReader(String format) {
    return 'Nessun lettore per $format ancora. Il file resta nella tua libreria locale.';
  }

  @override
  String get localLibraryDeleteTitle => 'Eliminare questo libro?';

  @override
  String get localLibraryDeleteBody =>
      'Il file importato verrà rimosso da questo dispositivo.';

  @override
  String get localLibraryDeleteFailed => 'Impossibile eliminare questo libro.';

  @override
  String get localLibraryImportFailed => 'Impossibile importare questo file.';

  @override
  String get localLibraryImported => 'Libro importato';

  @override
  String get localLibraryAlreadyPresent =>
      'Questo libro è già nella tua libreria locale.';

  @override
  String get localLibraryOpenFailed => 'Impossibile aprire questo libro.';

  @override
  String get subtitleStyleLocked =>
      'Lo stile dei sottotitoli è bloccato per i profili Bambini, in incognito o durante il caricamento del profilo.';

  @override
  String get supportSubtitle =>
      'Segnala un problema e visualizza esattamente cosa viene inviato. Nulla lascia questo dispositivo senza il tuo consenso.';

  @override
  String get supportCategory => 'Categoria';

  @override
  String get supportCategoryBug => 'Bug';

  @override
  String get supportCategoryCrash => 'Crash';

  @override
  String get supportCategoryPlayback => 'Riproduzione';

  @override
  String get supportCategoryReader => 'Lettore';

  @override
  String get supportCategoryOther => 'Altro';

  @override
  String get supportNote => 'Cosa è successo?';

  @override
  String get supportNoteHint =>
      'Descrivi il problema e cosa ti aspettavi invece.';

  @override
  String get supportContextTitle => 'Contesto che verrebbe inviato';

  @override
  String get supportIncludeLogs => 'Includi log diagnostico';

  @override
  String get supportIncludeLogsBody =>
      'Allega il log dell\'app e il contesto sopra per riprodurre il problema. I segreti vengono oscurati prima dell\'invio.';

  @override
  String get supportSend => 'Invia segnalazione';

  @override
  String get supportShareText => 'Condividi come testo';

  @override
  String supportCooldown(int seconds) {
    return 'Attendi ${seconds}s';
  }

  @override
  String get crashReportsBody => 'Invia segnalazioni crash anonime';

  @override
  String get statsStreakToggle => 'Mostra serie';

  @override
  String get statsStreakToggleHint =>
      'Nascondere la serie non interrompe la registrazione né elimina la cronologia. Riattivala per vedere il conteggio vero.';

  @override
  String get becauseYouLessLikeThis => 'Meno come questo';

  @override
  String get becauseYouLessLikeThisDone =>
      'Capito: mostreremo meno contenuti come questo.';

  @override
  String get scheduleViewList => 'Elenco';

  @override
  String get scheduleViewCalendar => 'Calendario';

  @override
  String get scheduleWeekPrevious => 'Settimana precedente';

  @override
  String get scheduleWeekNext => 'Settimana successiva';

  @override
  String get scheduleWeekCurrent => 'Questa settimana';

  @override
  String get scheduleCalendarEmptyDay => 'Nessun episodio seguito';

  @override
  String get scheduleCalendarEmptyWeek =>
      'Nessun episodio seguito questa settimana';

  @override
  String get scheduleCalendarHidden =>
      'Il calendario settimanale è nascosto per i profili Bambini e in incognito.';

  @override
  String get schedulePartialAiring =>
      'Alcune messe in onda non sono state caricate: questo elenco potrebbe essere incompleto.';

  @override
  String get modeIndicatorKids => 'Bambini';

  @override
  String get emailRequired => 'L\'email è obbligatoria';

  @override
  String get invalidEmail => 'Inserisci un indirizzo email valido';

  @override
  String get passwordRequired => 'La password è obbligatoria';

  @override
  String get nameRequired => 'Il nome è obbligatorio';

  @override
  String get passwordWeak => 'Debole';

  @override
  String get passwordFair => 'Discreta';

  @override
  String get passwordStrong => 'Forte';

  @override
  String get passwordVeryStrong => 'Molto forte';

  @override
  String get navStyleSection => 'Stile di navigazione';

  @override
  String get navStyleDock => 'Dock';

  @override
  String get navStyleLiquidGlass => 'Vetro liquido';

  @override
  String get navGlassQualitySection => 'Qualità del vetro';

  @override
  String get navGlassQualityPremium => 'Premium';

  @override
  String get navGlassQualityStandard => 'Standard';

  @override
  String get navGlassQualityPremiumSubtitle => 'Effetto vetro più dettagliato';

  @override
  String get navGlassQualityStandardSubtitle =>
      'Effetto più leggero per uno scorrimento più fluido';

  @override
  String get navGlassBlurBackground => 'Sfoca lo sfondo';

  @override
  String get navGlassBlurBackgroundSubtitle =>
      'Ammorbidisce l’immagine dietro la barra liquida';

  @override
  String get navLiquidBehavior => 'Comportamento di navigazione';

  @override
  String get navKeepExpanded => 'Mantieni la navigazione espansa';

  @override
  String get navKeepExpandedSubtitle =>
      'Mantieni schede ed etichette visibili durante lo scorrimento';

  @override
  String get navNavbarVisibility => 'Visibilità della barra di navigazione';

  @override
  String get navVisibilityOffDefault => 'Disattivato (predefinito)';

  @override
  String get navVisibilityOff => 'Disattivato';

  @override
  String get navVisibilitySubtitle =>
      'Scurisce l’intero sfondo in vetro per icone più chiare.';

  @override
  String get navChangeContentMode => 'Cambia modalità contenuto';

  @override
  String get navGlassTint => 'Tinta del vetro';

  @override
  String get navGlassTintSubtitle =>
      'Regola insieme la barra delle schede e il pulsante modalità.';

  @override
  String get navGlassTintWhite => 'Bianco';

  @override
  String get navGlassTintBlack => 'Nero';

  @override
  String navGlassTintBlackPercent(int percent) {
    return 'Tinta nera al $percent%';
  }

  @override
  String get downloadQueueTitle => 'Coda di download';

  @override
  String get downloadQueueDragPriority => 'Trascina per impostare la priorità';

  @override
  String get downloadQueueWaitingWifi =>
      'In attesa del Wi-Fi (connessione a consumo)';

  @override
  String get downloadQueueQueued => 'In coda';

  @override
  String get downloadQueueFailedNoReason =>
      'Download non riuscito. Nessun motivo registrato.';

  @override
  String downloadQueueSpaceDownloaded(String size) {
    return 'Scaricato $size';
  }

  @override
  String downloadQueueSpaceNeedsMore(String size) {
    return 'la coda richiede circa $size in più';
  }

  @override
  String downloadQueueUnknownSizeQueued(int count) {
    return '$count in coda, dimensione sconosciuta';
  }

  @override
  String downloadQueueUnknownSizeDownloaded(int count) {
    return '$count scaricati, dimensione sconosciuta';
  }

  @override
  String get downloadQueueBlockedIdentity =>
      'La coda di download non è disponibile finché il profilo non è caricato.';

  @override
  String get downloadQueueBlockedIncognito =>
      'La coda di download non è disponibile in modalità incognito.';

  @override
  String get readerBookmarksNotes => 'Segnalibri e note';

  @override
  String get readerMarksSessionOnly =>
      'Solo questa sessione: nulla viene salvato.';

  @override
  String get readerMarksEmpty =>
      'Nessuna pagina contrassegnata in questo capitolo.';

  @override
  String readerMarkPage(int page) {
    return 'Pagina $page';
  }

  @override
  String get readerMarkEditNote => 'Modifica nota';

  @override
  String get readerMarkRemove => 'Rimuovi contrassegno';

  @override
  String readerMarkNoteOnPage(int page) {
    return 'Nota a pagina $page';
  }

  @override
  String get readerBookmarkPage => 'Contrassegna pagina';

  @override
  String get readerRemovePageBookmark => 'Rimuovi segnalibro pagina';

  @override
  String readerMarkNoteTitle(int page) {
    return 'Nota · pagina $page';
  }

  @override
  String get readerMarkNoteHint => 'Scrivi una nota per questa pagina';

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
  String get profileTurnOffWhoWatchingTitle =>
      'Disattivare «Chi sta guardando?»';

  @override
  String get profileTurnOffWhoWatchingBody =>
      'L’app si aprirà direttamente nel profilo attivo, senza PIN all’avvio. I PIN dei profili restano attivi quando cambi profilo nell’app.';

  @override
  String get profileDeleteTitle => 'Eliminare il profilo?';

  @override
  String profileDeleteBody(String name) {
    return 'Eliminare $name e le sue liste salvate e i progressi da questo account?';
  }

  @override
  String profileRecoveryTitle(String name) {
    return '$name è solo su questo telefono';
  }

  @override
  String get profileRecoveryBody =>
      'Questo profilo manca dalla sincronizzazione cloud. Potrebbe essere stato creato offline o eliminato su un altro dispositivo. Ripristinalo solo se lo vuoi su tutti i tuoi dispositivi. I suoi dati locali sono al sicuro in ogni caso.';

  @override
  String get profileDontAskAgain => 'Non chiedere più';

  @override
  String get profileRestoreToCloud => 'Ripristina nel cloud';

  @override
  String get profileRestoreFailed =>
      'Impossibile ripristinare il profilo. Riprova più tardi.';

  @override
  String get profileWhoWatching => 'Chi sta guardando?';

  @override
  String get profilePickUpLeftOff => 'Riprendi da dove avevi lasciato.';

  @override
  String profileReadyNextWatch(String name) {
    return 'Pronto per la prossima visione, $name?';
  }

  @override
  String get profileChooseWhoWatching =>
      'Scegli chi sta guardando. Ogni profilo mantiene la propria lista e i propri progressi.';

  @override
  String get profileAskWhoOnLaunch => 'Chiedi chi sta guardando all\'avvio';

  @override
  String get profileAskWhoOnLaunchSubtitle =>
      'Disattivato apre direttamente il profilo attivo, anche se ha un PIN.';

  @override
  String get profileAskOnLaunch => 'Chiedi all\'avvio';

  @override
  String get profileAskOnLaunchSubtitle =>
      'Mostra il selettore del profilo all\'apertura dell\'app.';

  @override
  String get profileCreateAnother => 'Crea un altro profilo su questo account';

  @override
  String profileMaxReachedCount(int max) {
    return 'Raggiunto il massimo di $max profili';
  }

  @override
  String get profileMaxReached => 'Numero massimo di profili raggiunto';

  @override
  String get profileManageProfiles => 'Gestisci profili';

  @override
  String get profileOtherProfiles => 'Altri profili';

  @override
  String get profileCurrentProfile => 'Profilo attuale';

  @override
  String get profileSwitchProfileAction => 'Cambia profilo';

  @override
  String profileRecover(String name) {
    return 'Recupera $name';
  }

  @override
  String get profileAvailableDeviceOnly =>
      'Disponibile solo su questo dispositivo';

  @override
  String get profileLockedProfile => 'Profilo bloccato';

  @override
  String profileSelectProfile(String name) {
    return 'Seleziona il profilo $name';
  }

  @override
  String profileEditNamed(String name) {
    return 'Modifica $name';
  }

  @override
  String profileDeleteNamed(String name) {
    return 'Elimina $name';
  }

  @override
  String get profileDefaultProfile => 'Profilo predefinito';

  @override
  String get profileLockSaveRecoveryCode => 'Salva il codice di recupero';

  @override
  String get profileLockRecoveryCodePrivateBody =>
      'Tieni segreto questo codice. Ti servirà se dimentichi il PIN di questo profilo. Cambiare il PIN sostituisce questo codice.';

  @override
  String get profileLockSavedIt => 'L’ho salvato';

  @override
  String profileLockDigitsEntered(int count) {
    return '$count cifre inserite';
  }

  @override
  String get profileLockBackspace => 'Backspace';

  @override
  String get profileLockEnter46DigitPin => 'Inserisci un PIN di 4 o 6 cifre.';

  @override
  String get profileLockPreviousPinBody =>
      'Se questo dispositivo usava un PIN diverso prima della sincronizzazione, inserisci anche quel PIN precedente.';

  @override
  String get profileLockPreviousPinHint =>
      'PIN precedente su questo dispositivo';

  @override
  String get profileLockForgotPin => 'PIN dimenticato?';

  @override
  String get profileLockEnterCurrentPin => 'Inserisci il PIN attuale.';

  @override
  String profileLockEnterAllDigits(int length) {
    return 'Inserisci tutte le $length cifre.';
  }

  @override
  String get profileLockChoose46DigitPin => 'Scegli un PIN di 4 o 6 cifre.';

  @override
  String get profileLockRemoveTitle => 'Rimuovi blocco profilo';

  @override
  String get profileLockEnableFingerprint => 'Attiva impronta digitale';

  @override
  String get profileLockCurrentPin => 'PIN attuale';

  @override
  String get profileLockEnterNewPin => 'Inserisci un nuovo PIN';

  @override
  String get profileLockChooseNew46DigitPin =>
      'Scegli un nuovo PIN di 4 o 6 cifre';

  @override
  String get profileLockUseFingerprintOnPhone =>
      'Usa l’impronta digitale su questo telefono';

  @override
  String get profileLockFingerprintBody =>
      'Il PIN continua a funzionare. Gli altri dispositivi mantengono la propria impostazione.';

  @override
  String get profileLockChoosePinLength => 'Scegli la lunghezza del PIN';

  @override
  String profileLockDigitsCount(int length) {
    return '$length cifre';
  }

  @override
  String get profileLockUseKeypad => 'Usa tastierino PIN';

  @override
  String get profileLockUseLegacyPin => 'Usa PIN precedente';

  @override
  String get profileLockEditCurrentPin => 'Modifica PIN attuale';

  @override
  String get profileLockChangePinLength => 'Cambia lunghezza PIN';

  @override
  String get profileLockRecoverTitle => 'Recupera PIN profilo';

  @override
  String get profileLockRecoverBody =>
      'Usa il codice di recupero segreto salvato quando è stato impostato il PIN di questo profilo.';

  @override
  String get profileLockRecoveryCodeHint => 'Codice di recupero';

  @override
  String get profileLockNewPinHint => 'Nuovo PIN (4 o 6 cifre)';

  @override
  String get profileLockResetPin => 'Reimposta PIN';

  @override
  String get accountExportTitle => 'Esporta i miei dati';

  @override
  String get accountExportBody =>
      'Crea un file JSON con il tuo account, profili, libreria, cronologia, impostazioni e notifiche. Password, token e segreti non sono mai inclusi. La configurazione delle fonti è esclusa perché può contenere credenziali — usa Backup e ripristino per quello.';

  @override
  String get accountExportUnavailable =>
      'L\'esportazione non è disponibile ora. Non è stato esportato nulla.';

  @override
  String get accountExportShareSubject => 'Esportazione dati Hutatsu';

  @override
  String get accountExportShareFailed =>
      'Impossibile condividere il file di esportazione.';

  @override
  String get accountDeleted => 'Il tuo account è stato eliminato.';

  @override
  String get accountDeleteReauthFailed =>
      'La riautenticazione non è riuscita. Il tuo account non è stato eliminato.';

  @override
  String get accountDeleteServerUnavailable =>
      'L\'eliminazione dell\'account non è ancora disponibile sul server. Il tuo account non è stato eliminato.';

  @override
  String get accountDeleteServerFailed =>
      'Il server non è riuscito a eliminare il tuo account. Non è stato eliminato — riprova più tardi.';

  @override
  String get accountDeleteMfaUnknown =>
      'Impossibile controllare lo stato a due fattori. Il tuo account non è stato eliminato.';

  @override
  String get accountDeleteUnavailableProfile =>
      'L\'eliminazione non è disponibile in questo profilo o modalità. Il tuo account non è stato eliminato.';

  @override
  String get accountDeleteTitle => 'Elimina account';

  @override
  String accountDeleteBody(String email) {
    return 'Questo elimina definitivamente il tuo account Hutatsu ($email), tutti i profili, libreria, cronologia e dati cloud, e rimuove questo account da questo dispositivo. Non può essere annullato. Esporta prima i tuoi dati se vuoi una copia.';
  }

  @override
  String get accountDeleteTypeEmail => 'Digita la tua email per confermare';

  @override
  String get accountDeleteTwoFactorCode => 'Codice a due fattori';

  @override
  String get accountDeleteMfaUnavailable =>
      'Impossibile controllare lo stato a due fattori, quindi l\'eliminazione non è disponibile ora. Il tuo account non è stato eliminato.';

  @override
  String get accountDeleting => 'Eliminazione…';

  @override
  String get accountDeleteMyAccount => 'Elimina il mio account';

  @override
  String get modePresetCinema => 'Cinema';

  @override
  String get modePresetSaver => 'Risparmio';

  @override
  String get modePresetLight => 'Leggero';

  @override
  String modePresetApplyTitle(String name) {
    return 'Modalità $name';
  }

  @override
  String get modePresetApplyBody =>
      'Applicare questo preset a qualità di riproduzione, riproduzione automatica, trailer e salto? Le righe singole restano modificabili.';

  @override
  String modePresetApplied(String name) {
    return 'Modalità $name applicata';
  }

  @override
  String get modePresetLocked =>
      'Il preset modalità è bloccato per questo profilo';

  @override
  String get modePresetIncognito =>
      'I preset non vengono salvati in incognito.';

  @override
  String get modePresetSomeLocked =>
      'Alcuni preset sono bloccati per questo profilo.';

  @override
  String get settingsResetSection => 'Reimposta questa sezione';

  @override
  String get settingsResetSectionTitle => 'Reimpostare questa sezione?';

  @override
  String get settingsResetSectionDone =>
      'Sezione reimpostata ai valori predefiniti';

  @override
  String get settingsResetSectionLocked =>
      'La reimpostazione è bloccata per questo profilo';

  @override
  String get settingsPluginsSubtitle =>
      'Plugin dichiarativi per player, lettore e altro';

  @override
  String get settingsSourceSetupWizard => 'Procedura guidata sorgenti';

  @override
  String get settingsSourceSetupWizardSubtitle =>
      'Installa estensioni, controlla lo stato, ordine di fallback';

  @override
  String get settingsSourceHealthDashboard => 'Dashboard stato sorgenti';

  @override
  String get settingsSourceHealthDashboardSubtitle =>
      'Stato, latenza e ultima volta che ogni sorgente ha funzionato';

  @override
  String get settingsSourceCatalogue => 'Catalogo sorgenti';

  @override
  String get hutatsuAccount => 'Account Hutatsu';

  @override
  String get accountSyncCollectionsSubtitle =>
      'Scegli cosa sincronizzare o eliminalo dal server';

  @override
  String get accountPairTvSubtitle =>
      'Accedi a una TV con questo account usando un codice';

  @override
  String get accountExportSubtitle =>
      'Copia JSON dei dati del tuo account, nessun segreto';

  @override
  String get accountDeleteSubtitle =>
      'Elimina definitivamente account e dati cloud';

  @override
  String get sourcePriorityDeadReason => 'non ha funzionato di recente';

  @override
  String sourcePriorityPlayedTimes(int count) {
    return 'riprodotto $count volte';
  }

  @override
  String get sourcePrioritySlow => 'lento';

  @override
  String get sourcePriorityMoveFootnote =>
      'Sposta una fonte per tenerla dove l\'hai messa. Tutto il resto è ordinato in base a ciò che ha davvero funzionato per te. Un titolo fissato dalla sua schermata Dettaglio ignora questo elenco.';

  @override
  String get sourcePriorityDragFootnote =>
      'Trascina una fonte per tenerla dove l\'hai messa. Tutto il resto è ordinato in base a ciò che ha davvero funzionato per te. Un titolo fissato dalla sua schermata Dettaglio ignora questo elenco.';

  @override
  String get sourcePriorityTryTopPrefix => 'Prova le prime ';

  @override
  String get sourcePrioritySourceSingular => ' fonte';

  @override
  String get sourcePrioritySourcePlural => ' fonti';

  @override
  String get sourcePriorityTryFewer => 'Prova meno fonti';

  @override
  String get sourcePriorityTryMore => 'Prova più fonti';

  @override
  String get sourcePriorityAutoResolveNote =>
      'Auto Resolve le prova in ordine e si ferma alla prima che ha il titolo. Meno significa che la riproduzione parte prima quando nessuna ce l\'ha.';

  @override
  String get sourcePriorityUnpinAll => 'Sblocca tutto';

  @override
  String get sourcePriorityNoSources => 'Nessuna fonte installata';

  @override
  String get sourcePriorityStopsHereMove =>
      'Auto Resolve si ferma qui · spostane una in alto per usarla';

  @override
  String get sourcePriorityStopsHereDrag =>
      'Auto Resolve si ferma qui · trascinane una in alto per usarla';

  @override
  String sourcePriorityMoveUp(String name) {
    return 'Sposta $name in alto';
  }

  @override
  String sourcePriorityMoveDown(String name) {
    return 'Sposta $name in basso';
  }

  @override
  String get authVerificationMisconfigured =>
      'La verifica di accesso non è configurata correttamente';

  @override
  String get authLoadSignInOptionsFailed =>
      'Impossibile caricare le opzioni di accesso. Controlla la connessione e riprova.';

  @override
  String get authCheckEmailConfirm =>
      'Controlla la tua email per confermare l\'account, poi accedi.';

  @override
  String get authTooManyResetEmails =>
      'Troppe email di reimpostazione. Riprova più tardi.';

  @override
  String get authResetEmailFailed =>
      'Impossibile inviare l\'email di reimpostazione';

  @override
  String get authConfirmEmailFirst =>
      'Conferma prima la tua email, poi accedi.';

  @override
  String get authReconnectNewServer =>
      'Accesso non riuscito. Se è la prima volta sul nuovo server, crea di nuovo l\'account.';

  @override
  String get authAccountMayExist =>
      'Potrebbe esistere già un account con questa email. Prova ad accedere.';

  @override
  String get authChooseStrongerPassword => 'Scegli una password più sicura.';

  @override
  String get settingsWatchTracking => 'Monitoraggio visione';

  @override
  String get settingsActivitySharing => 'Condivisione attività';

  @override
  String get settingsDiscordPresenceSubtitle =>
      'Mostra su Discord cosa stai guardando';

  @override
  String get contentWarningsTitle => 'Avvisi sui contenuti';

  @override
  String get contentWarningsSubtitle =>
      'Una breve scheda (violenza, volgarità…) quando inizia un film o una serie. Interroga un sito community gratuito usando solo l’id IMDb del titolo';

  @override
  String get watchPartyPresenceSubtitle =>
      'Mostrami come in visione nelle watch party (disattivo per impostazione predefinita)';

  @override
  String get discordLoginIncomplete =>
      'Impossibile completare l’accesso Discord. Riprova.';

  @override
  String get discordLoginFailed => 'Accesso Discord non riuscito';

  @override
  String trackerAutoSyncBlurb(String name) {
    return 'Quando inizi un anime viene segnato In visione, ogni episodio finito aggiorna il conteggio e lo stato impostato su un titolo viene inviato a $name. Solo anime.';
  }

  @override
  String get authGifTooLarge =>
      'Questo GIF è troppo grande per essere ottimizzato in sicurezza. Prova un file più piccolo.';

  @override
  String get authGifReadFailed => 'Impossibile leggere quel file GIF.';

  @override
  String get readerLeftToRight => 'Da sinistra a destra';

  @override
  String get readerRightToLeft => 'Da destra a sinistra';

  @override
  String get readerFitContain => 'Contieni';

  @override
  String get readerFitWidth => 'Larghezza';

  @override
  String get readerFitHeight => 'Altezza';

  @override
  String get readerFitOriginal => 'Originale';

  @override
  String get readerFitSmart => 'Intelligente';

  @override
  String get readerColorBlack => 'Nero';

  @override
  String get readerColorWhite => 'Bianco';

  @override
  String get readerColorGray => 'Grigio';

  @override
  String get readerColorSepia => 'Seppia';

  @override
  String get readerColorDark => 'Scuro';

  @override
  String get readerColorPaper => 'Carta';

  @override
  String get readerFilterGrayscale => 'Scala di grigi';

  @override
  String get readerFilterInvert => 'Inverti';

  @override
  String get readerLandscape => 'Orizzontale';

  @override
  String get readerFontSerif => 'Serif';

  @override
  String get authPhotoFromGallery => 'Foto dalla galleria';

  @override
  String get authAnimatedGifFile => 'File GIF animato';

  @override
  String get authAlreadyHaveAccount => 'Hai già un account?';

  @override
  String get authCouldNotRestoreNames =>
      'Impossibile ripristinare entrambi i nomi. Controlla la connessione.';

  @override
  String authCouldNotOpenProviderSignIn(String provider) {
    return 'Impossibile aprire l\'accesso $provider. Controlla la connessione e riprova.';
  }

  @override
  String get authCouldNotLoadOtherSignIn =>
      'Impossibile caricare altre opzioni di accesso.';

  @override
  String get authOrContinueWith => 'oppure continua con';

  @override
  String get authLibraryBackupIncomplete =>
      'Backup della libreria incompleto. Riprova.';

  @override
  String get authLibrarySyncIncomplete =>
      'Sincronizzazione della libreria incompleta. Riprova.';

  @override
  String authSessionExpiredReconnect(String account) {
    return 'La sessione è scaduta. Inserisci la password per ricollegare $account e sincronizzare la libreria.';
  }

  @override
  String get authConnectionReady => 'Connessione pronta';

  @override
  String get authCheckingConnection => 'Verifica della connessione';

  @override
  String get authAllSetWelcomeBack => 'Tutto pronto. Bentornato!';

  @override
  String get authCouldntFinishConnecting =>
      'Impossibile completare la connessione';

  @override
  String get authGettingThingsReady => 'Preparazione in corso…';

  @override
  String get authSavedDataStillHere =>
      'I tuoi dati salvati sono ancora qui. Riprova quando sei online.';

  @override
  String get authAccountListsStay =>
      'Il tuo account e le tue liste restano con te.';

  @override
  String get authTrackerConnectStartFailed => 'Impossibile avviare. Riprova.';

  @override
  String get authTrackerConnectReadFailed =>
      'Impossibile leggere il tracker. Riprova.';

  @override
  String get authCompleteSignInFailed =>
      'Impossibile completare l\'accesso. Ottieni un nuovo codice e riprova.';

  @override
  String get foreignImportUnavailableNoProfile =>
      'Non disponibile finché un profilo non è caricato; i profili ospite non possono importare';

  @override
  String get foreignImportUnavailableIncognito =>
      'Non disponibile mentre la modalità in incognito è attiva';

  @override
  String get foreignImportSubtitleKidsBlocked =>
      'Anteprima prima; le voci per adulti o senza classificazione restano bloccate nei profili Bambini';

  @override
  String get foreignImportSubtitleToggleOff =>
      'Anteprima prima; le voci per adulti o senza classificazione restano bloccate finché un interruttore 18+ in Privacy non è attivo';

  @override
  String get foreignImportSubtitleToggleOn =>
      'Anteprima prima; le voci per adulti possono essere aggiunte perché un interruttore 18+ è attivo';

  @override
  String get backupFileTooLargeToImport =>
      'Quel file è troppo grande da importare.';

  @override
  String get backupCouldNotReadThatFile => 'Impossibile leggere quel file.';

  @override
  String get importFromAnotherAppQuestion => 'Importare da un\'altra app?';

  @override
  String get importFromAnotherApp => 'Importa da un\'altra app';

  @override
  String get addEntriesLabel => 'Aggiungi voci';

  @override
  String foreignImportPreviewCounts(
    int entries,
    int duplicates,
    int invalid,
    int unsupported,
    int blocked,
    int total,
  ) {
    return '$entries voci pronte da aggiungere.\n$duplicates duplicati, $invalid non validi, $unsupported catalogo non supportato, $blocked bloccati dal blocco del profilo su $total visti.';
  }

  @override
  String get backupProfileChangedPreviewAgain =>
      'Profilo cambiato; visualizza di nuovo l\'anteprima del file.';

  @override
  String get importWasNotApplied => 'L\'importazione non è stata applicata.';

  @override
  String foreignImportAddedReport(int added, int alreadyPresent, int blocked) {
    return 'Aggiunte $added, già presenti $alreadyPresent, bloccate $blocked.';
  }

  @override
  String get restoreStremioAddonsFailed =>
      'Impossibile ripristinare i componenti aggiuntivi Stremio. I componenti attuali sono stati mantenuti.';

  @override
  String get restoreSourcesLockedFailed =>
      'Questo profilo utilizza le fonti del profilo principale.';

  @override
  String get restoreSubscribedShowFailed => 'Uno spettacolo seguito';

  @override
  String get restoreDeletedNotificationFailed => 'Una notifica eliminata';

  @override
  String get restoreNotificationFailed => 'Una notifica';

  @override
  String get restoreProfileSourceListsFailed =>
      'Elenchi delle fonti del profilo';

  @override
  String restoreSourceReposFailed(String name) {
    return 'Repository $name';
  }

  @override
  String restoreSourceRepoFailed(String name, String detail) {
    return 'Repository $name: $detail';
  }

  @override
  String restoreProviderRepoFailed(String detail) {
    return 'Repository del provider: $detail';
  }

  @override
  String restoreSourceRepositoryFailed(String name, String detail) {
    return 'Repository $name: $detail';
  }

  @override
  String restoreSourceExtensionFailed(String name, String detail) {
    return 'Estensione $name: $detail';
  }

  @override
  String restoreSourceScraperFailed(String name, String detail) {
    return 'Scraper $name: $detail';
  }

  @override
  String restoreSourceExtensionUnclaimedFailed(String name, String detail) {
    return 'Estensione $name: $detail (il profilo non ha rivendicato questo repository)';
  }

  @override
  String restoreSourcePluginFailed(String name, String detail) {
    return 'Plugin $name: $detail';
  }

  @override
  String restoreSourceItemFailed(String name, String detail) {
    return 'Fonte $name: $detail';
  }

  @override
  String restoreNovelSourceFailed(String detail) {
    return 'Fonte novel: $detail';
  }

  @override
  String restoreProviderFailed(String detail) {
    return 'Provider: $detail';
  }

  @override
  String restoreSmartCollectionsRefused(int imported, int refused) {
    return 'Raccolte intelligenti: $imported ripristinate, $refused rifiutate (altro profilo, danneggiate o oltre il limite).';
  }

  @override
  String get stremioInstallInvalidUrl => 'URL componente aggiuntivo non valido';

  @override
  String get stremioInstallUrlScheme =>
      'L\'URL del componente aggiuntivo deve iniziare con http:// o https://';

  @override
  String get stremioInstallAlreadyInstalled =>
      'Il componente aggiuntivo è già installato';

  @override
  String get stremioInstallCatalogueUnavailable =>
      'Il catalogo non è disponibile';

  @override
  String get stremioInstallManifestIdentityChanged =>
      'Questo componente aggiuntivo ora segnala un\'identità diversa. Riconfiguralo o rimuovilo in Sorgenti.';

  @override
  String get stremioInstallManifestRefreshFailed =>
      'Impossibile aggiornare il manifesto di questo componente aggiuntivo.';

  @override
  String get stremioInstallAddonNotInstalled =>
      'Il componente aggiuntivo non è installato';

  @override
  String get stremioInstallAddonUrlUnavailable =>
      'L\'URL del componente aggiuntivo non è disponibile';

  @override
  String get stremioInstallSecureStorageUnavailable =>
      'L\'archiviazione sicura non è disponibile';

  @override
  String get stremioInstallAddonNoLongerAvailable =>
      'Il componente aggiuntivo non è più disponibile';

  @override
  String get stremioInstallCatalogueNoLongerAvailable =>
      'Il catalogo non è più disponibile';

  @override
  String get stremioInstallGenreNoLongerAvailable =>
      'Il genere non è più disponibile';

  @override
  String get stremioInstallAddonChangedWhileLoading =>
      'Il componente aggiuntivo è cambiato durante il caricamento';

  @override
  String get stremioInstallTitleUnavailable => 'Il titolo non è disponibile';

  @override
  String get stremioInstallConfigurationSwitchFailed =>
      'Impossibile cambiare la configurazione del componente aggiuntivo';

  @override
  String get stremioInstallConfigurationChangedRetry =>
      'La configurazione del componente aggiuntivo è cambiata; riprova';

  @override
  String get stremioInstallInvalidConfiguration =>
      'Configurazione del componente aggiuntivo non valida';

  @override
  String get stremioInstallConfigurationSaveFailed =>
      'Impossibile salvare la configurazione del componente aggiuntivo';

  @override
  String get stremioInstallRequestFailed =>
      'Richiesta del componente aggiuntivo non riuscita';

  @override
  String get novelTranslationTitle => 'Traduzione del romanzo';

  @override
  String get novelTranslationChapterAction => 'Traduci il capitolo';

  @override
  String get novelTranslationSelectionAction => 'Traduci la selezione';

  @override
  String get novelTranslationNoTargetLanguage =>
      'Scegli prima una lingua di destinazione nelle impostazioni di traduzione.';

  @override
  String get novelTranslationSurfaceDisabled =>
      'La traduzione del romanzo è disattivata nelle impostazioni di traduzione.';

  @override
  String get novelTranslationEmptyText => 'Non c\'è testo da tradurre.';

  @override
  String get novelTranslationProviderError =>
      'Il fornitore non è riuscito a tradurre questo testo. Controlla la connessione e la configurazione del fornitore.';

  @override
  String get novelTranslationTruncated =>
      'È stato tradotto solo l\'inizio di questo capitolo perché è molto lungo.';

  @override
  String get translationSection => 'Traduzione';

  @override
  String get translationSourceLanguage => 'Lingua di origine';

  @override
  String get translationTargetLanguage => 'Lingua di destinazione';

  @override
  String get translationProvider => 'Fornitore online';

  @override
  String get translationInvalidInstanceUrl =>
      'Inserisci un URL di istanza valido (https://…) o lascialo vuoto.';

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
      'Vale solo per questa fonte, per ogni profilo su questo dispositivo. Il ripristino riporta i valori predefiniti della fonte.';

  @override
  String get sourcePrefsScope =>
      'Salvato da questa fonte stessa e condiviso da ogni profilo su questo dispositivo.';

  @override
  String get couldNotLoadSourceSettings =>
      'Impossibile caricare le impostazioni di questa fonte. Verifica che la fonte sia attiva e riprova.';

  @override
  String get sourceSettingsSaveFailed =>
      'Impossibile salvare le impostazioni di questa fonte. Riprova.';

  @override
  String get sourceSettingsCheckFailed =>
      'Impossibile controllare le impostazioni di questa fonte. Tocca per riprovare.';

  @override
  String nSelected(int count) {
    return '$count selezionati';
  }

  @override
  String get linkCopied => 'Link copiato';

  @override
  String get shareIncognitoWarning =>
      'La modalità in incognito è attiva: questo link esce comunque dall\'app.';

  @override
  String bulkMarkAborted(int count) {
    return 'Interrotto a metà: profilo cambiato, $count contrassegnati';
  }
}
