// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for French (`fr`).
class AppLocalizationsFr extends AppLocalizations {
  AppLocalizationsFr([String locale = 'fr']) : super(locale);

  @override
  String get metadataSources => 'Sources des métadonnées';

  @override
  String get metadataCover => 'Affiche';

  @override
  String metadataConflict(String field) {
    return 'Les sources diffèrent : $field';
  }

  @override
  String metadataUnknown(String fields) {
    return 'Pas encore connu : $fields';
  }

  @override
  String get cancel => 'Annuler';

  @override
  String get ok => 'D\'ACCORD';

  @override
  String get save => 'Enregistrer';

  @override
  String get close => 'Fermer';

  @override
  String get retry => 'Réessayer';

  @override
  String get search => 'Rechercher';

  @override
  String get gifPickerTitle => 'Choisir un GIF';

  @override
  String get gifPickerSearchHint => 'Rechercher sur KLIPY';

  @override
  String get gifPickerUnavailable =>
      'La recherche de GIF est indisponible pour le moment.';

  @override
  String get gifPickerSignIn => 'Connectez-vous pour rechercher des GIF.';

  @override
  String get gifPickerLoadFailed =>
      'Impossible de charger les GIF. Vérifiez votre connexion.';

  @override
  String get gifPickerSearchPrompt => 'Rechercher un GIF';

  @override
  String get gifPickerNoResults => 'Aucun GIF trouvé';

  @override
  String get gifPickerSelect => 'Sélectionner le GIF';

  @override
  String gifPickerSelectTitle(String title) {
    return 'Sélectionner $title';
  }

  @override
  String get gifPickerPoweredBy => 'Powered by KLIPY';

  @override
  String get off => 'Désactivé';

  @override
  String get on => 'Activé';

  @override
  String get done => 'Terminé';

  @override
  String get next => 'Suivant';

  @override
  String get back => 'Retour';

  @override
  String get bootStageFirebase => 'Firebase';

  @override
  String get bootStageAppleTv => 'Apple TV';

  @override
  String get bootStageOfflineProbe => 'Vérification de la connexion';

  @override
  String get bootStageMediaKit => 'Lecteur multimédia';

  @override
  String get bootStageHive => 'Stockage local';

  @override
  String get bootStageSupabase => 'Synchronisation cloud';

  @override
  String get bootStageStarting => 'Démarrage…';

  @override
  String bootStageFailed(String stage) {
    return 'Impossible de démarrer $stage';
  }

  @override
  String get bootContinue => 'Continuer';

  @override
  String bootRetryWithCount(int count) {
    return 'Réessayer (plus que $count)';
  }

  @override
  String bootFallbackNote(String stage) {
    return 'Poursuite sans $stage — nouvel essai en arrière-plan.';
  }

  @override
  String bootFallbackNoteGeneric(String stage) {
    return 'Poursuite sans $stage.';
  }

  @override
  String get edit => 'Modifier';

  @override
  String get delete => 'Supprimer';

  @override
  String get share => 'Partager';

  @override
  String get copy => 'Copier';

  @override
  String get play => 'Lire';

  @override
  String get pause => 'Pause';

  @override
  String get yes => 'Oui';

  @override
  String get no => 'Non';

  @override
  String get all => 'Tout';

  @override
  String get none => 'Aucun';

  @override
  String get auto => 'Auto';

  @override
  String get add => 'Ajouter';

  @override
  String get remove => 'Retirer';

  @override
  String get install => 'Installer';

  @override
  String get uninstall => 'Désinstaller';

  @override
  String get reset => 'Réinitialiser';

  @override
  String get clear => 'Effacer';

  @override
  String get resume => 'Reprendre';

  @override
  String get download => 'Télécharger';

  @override
  String get update => 'Mettre à jour';

  @override
  String get apply => 'Appliquer';

  @override
  String get enable => 'Activer';

  @override
  String get create => 'Créer';

  @override
  String get rename => 'Renommer';

  @override
  String get move => 'Déplacer';

  @override
  String get join => 'Rejoindre';

  @override
  String get leave => 'Quitter';

  @override
  String get skip => 'Passer';

  @override
  String get later => 'Plus tard';

  @override
  String get dismiss => 'Ignorer';

  @override
  String get dragDownToDismiss => 'Drag down to dismiss';

  @override
  String get releaseToDismiss => 'Release to dismiss';

  @override
  String get refresh => 'Actualiser';

  @override
  String get more => 'Plus';

  @override
  String get info => 'Info';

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
  String get connect => 'Connecter';

  @override
  String get disconnect => 'Déconnecter';

  @override
  String get signIn => 'Connexion';

  @override
  String get logOut => 'Déconnexion';

  @override
  String get tryAgain => 'Réessaie';

  @override
  String get showDetails => 'Voir les détails';

  @override
  String get hideDetails => 'Masquer les détails';

  @override
  String get notNow => 'Pas maintenant';

  @override
  String get change => 'Changer';

  @override
  String get go => 'Aller';

  @override
  String get read => 'Lire';

  @override
  String get web => 'Web';

  @override
  String get live => 'En direct';

  @override
  String get sub => 'Sous';

  @override
  String get dub => 'Doublage';

  @override
  String get nsfw => 'Contenu réservé aux adultes';

  @override
  String get system => 'Système';

  @override
  String get custom => 'Perso';

  @override
  String get customRange => 'Custom range';

  @override
  String get defaultLabel => 'Par défaut';

  @override
  String get selected => 'sélectionnés';

  @override
  String get loading => 'Chargement…';

  @override
  String get searching => 'Recherche';

  @override
  String get searchingEllipsis => 'recherche…';

  @override
  String get downloading => 'Téléchargement…';

  @override
  String get updating => 'Mise à jour…';

  @override
  String get testing => 'Test…';

  @override
  String get searchOk => 'Search OK';

  @override
  String get working => 'En ligne';

  @override
  String get dead => 'Hors service';

  @override
  String get error => 'Erreur';

  @override
  String get appLanguage => 'Langue de l’app';

  @override
  String get appLanguageSubtitle => 'Langue de l’interface';

  @override
  String get appLanguageSystem => 'Système (auto)';

  @override
  String appLanguageSystemSubtitle(String name) {
    return 'Système ($name)';
  }

  @override
  String get appLanguageKeywords =>
      'langue locale traduction i18n interface japonais chinois espagnol allemand français italien language';

  @override
  String get settingsTitle => 'Paramètres';

  @override
  String get settingsSearchHint => 'Rechercher un paramètre';

  @override
  String settingsNoMatch(String query) {
    return 'Aucun paramètre ne correspond à « $query »';
  }

  @override
  String get settingsSectionAccount => 'Compte et synchro';

  @override
  String get settingsSectionSources => 'Sources';

  @override
  String get settingsSectionPlayback => 'Lecture';

  @override
  String get settingsSectionReading => 'Lecture';

  @override
  String get settingsSectionHistory => 'Historique';

  @override
  String get settingsSectionDownloads => 'Téléchargements';

  @override
  String get settingsSectionInterface => 'Interface';

  @override
  String get settingsSectionNotifications => 'Notifications';

  @override
  String get settingsSectionAdvanced => 'Avancé';

  @override
  String get settingsSectionAbout => 'À propos';

  @override
  String get settingsSectionAccountSummary =>
      'Trackers, Discord, sauvegarde, synchro';

  @override
  String get settingsSectionSourcesSummary =>
      'Fournisseurs, source active, mises à jour';

  @override
  String get settingsSectionPlaybackSummary => 'Qualité, lecture auto, vitesse';

  @override
  String get settingsSectionReadingSummary =>
      'Lecture manga et romans par défaut';

  @override
  String get settingsSectionHistorySummary => 'Séries que tu as regardées';

  @override
  String get settingsSectionDownloadsSummary =>
      'Téléchargements, stockage, torrents';

  @override
  String get settingsSectionInterfaceSummary =>
      'Apparence, langue, disposition de recherche';

  @override
  String get settingsSectionNotificationsSummary => 'Alertes nouveaux épisodes';

  @override
  String get settingsSectionAdvancedSummary => 'DNS, confidentialité, journaux';

  @override
  String get settingsSectionAboutSummary => 'Mises à jour, support, version';

  @override
  String get couldNotExportLogs => 'Impossible d’exporter les journaux';

  @override
  String get logsShareSubject => 'Journaux Hutatsu';

  @override
  String get signInSubtitle => 'Sync ta liste, ton historique et la reprise';

  @override
  String get signInSubtitleTv => 'Sync ta liste et la reprise';

  @override
  String get connections => 'Connexions';

  @override
  String get discord => 'Discorde';

  @override
  String get discordSubtitle => 'Rich Presence — affiche ton statut';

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
  String get watchParty => 'Session groupée';

  @override
  String get watchPartySubtitle => 'Crée ou rejoins une session avec des amis';

  @override
  String get signInToWatchTogether => 'Connecte-toi pour regarder ensemble';

  @override
  String get syncLibraryToCloud => 'Sync la bibliothèque vers le cloud';

  @override
  String get syncLibraryToCloudSubtitle =>
      'Renvoyer historique et liste vers ce compte';

  @override
  String get signInFirst => 'Connecte-toi d’abord';

  @override
  String get reconnectToSyncLibrary =>
      'Reconnecte-toi pour synchroniser ta bibliothèque.';

  @override
  String get syncingLibraryToCloud => 'Sync de la bibliothèque vers le cloud…';

  @override
  String get backupAndRestore => 'Sauvegarde et restauration';

  @override
  String get backupAndRestoreSubtitle =>
      'Sauvegarde tes sources, ta liste et tes réglages';

  @override
  String get providers => 'Fournisseurs';

  @override
  String providersEnabledCount(int count) {
    return '$count activés';
  }

  @override
  String get activeSource => 'Source active';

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
  String get sourceHealth => 'État des sources';

  @override
  String get sourceHealthSubtitle => 'Tester quelles sources marchent';

  @override
  String get sourceUpdates => 'Mises à jour des sources';

  @override
  String get sourceUpdatesSubtitle =>
      'Prévenir quand les sources installées ont une mise à jour';

  @override
  String get autoUpdateExtensions => 'Màj auto des extensions';

  @override
  String get autoUpdateExtensionsSubtitle =>
      'Mettre à jour les sources installées au lancement';

  @override
  String get playback => 'Lecture';

  @override
  String get playbackSubtitle => 'Qualité, lecture auto, vitesse';

  @override
  String get reader => 'Lecteur';

  @override
  String get readerSubtitle => 'Lecture manga et romans par défaut';

  @override
  String get history => 'Historique';

  @override
  String get historySubtitle => 'Séries que tu as regardées';

  @override
  String get downloads => 'Téléchargements';

  @override
  String get downloadsSubtitle => 'Gère tes épisodes téléchargés';

  @override
  String get downloadsSubtitleTv => 'Regarder hors ligne';

  @override
  String get storage => 'Stockage';

  @override
  String get storageSubtitle => 'Gère l’espace utilisé par l’app';

  @override
  String get torrents => 'Torrents';

  @override
  String get torrentsSubtitle => 'Réglages streaming et data';

  @override
  String get appearance => 'Apparence';

  @override
  String get appearanceSubtitle => 'Couleur d’accent, badges des affiches';

  @override
  String get searchLayout => 'Disposition de recherche';

  @override
  String get searchLayoutSubtitle =>
      'Comment s’affichent les résultats multi-sources';

  @override
  String get searchLayoutBlurb =>
      'Comment s’affichent les résultats multi-sources. Vertical = une grille par source ; Horizontal = une rangée défilante par source.';

  @override
  String get searchLayoutVertical => 'Vertical (grille)';

  @override
  String get searchLayoutHorizontal => 'Horizontal (rangées)';

  @override
  String get batchDownloadStyle => 'Style de téléchargement groupé';

  @override
  String get batchDownloadStyleSubtitle =>
      'Apparence de la feuille multi-épisodes';

  @override
  String get batchDownloadStyleBlurb =>
      'La feuille affichée quand tu télécharges une saison entière. Les deux téléchargent pareil — seul le sélecteur change.';

  @override
  String get batchDownloadClassic => 'Classique';

  @override
  String get batchDownloadClassicBlurb =>
      'La feuille complète avec une grille de miniatures par épisode.';

  @override
  String get batchDownloadMinimal => 'Minimal';

  @override
  String get batchDownloadMinimalBlurb =>
      'Une molette — choisis combien d’épisodes prendre.';

  @override
  String get notifications => 'Notifications';

  @override
  String get notificationsSubtitle =>
      'Alertes nouveaux épisodes pour tes séries';

  @override
  String get dns => 'DNS';

  @override
  String get dnsSubtitle => 'Contourner les blocages FAI des sources CS';

  @override
  String get dnsBlurb =>
      'DNS chiffré pour les sources CloudStream — aide à contourner les blocages FAI. Désactivé = ta connexion normale.';

  @override
  String get dnsOffTvSubtitle =>
      'Désactivé · contourner les blocages FAI des sources CS';

  @override
  String get privacy => 'Confidentialité';

  @override
  String get privacySubtitle => 'Sources NSFW';

  @override
  String get shareLogs => 'Partager les journaux';

  @override
  String get shareLogsSubtitle =>
      'Envoie un journal de diag pour aider à corriger un souci';

  @override
  String get sendingReport => 'Sending report…';

  @override
  String get reportSent => 'Report sent';

  @override
  String reportSentBody(String ref) {
    return 'Thanks. If you tell us what happened, quote this code: $ref';
  }

  @override
  String get about => 'À propos';

  @override
  String versionLabel(String version) {
    return 'v$version';
  }

  @override
  String get contributors => 'Contributeurs';

  @override
  String get website => 'Site web';

  @override
  String get communityChat => 'Chat communautaire';

  @override
  String get joinTheServer => 'Rejoindre le serveur';

  @override
  String get viewTheSourceCode => 'Voir le code source';

  @override
  String get howItWorks => 'Comment ça marche';

  @override
  String get howItWorksSubtitle => 'Nouveau ? Un petit guide';

  @override
  String get checkForUpdates => 'Vérifier les mises à jour';

  @override
  String get checkForUpdatesSubtitle =>
      'Récupère la dernière version sur GitHub';

  @override
  String get checkingForUpdates => 'Vérification des mises à jour…';

  @override
  String get betaUpdates => 'Mises à jour bêta';

  @override
  String get betaUpdatesSubtitle =>
      'Reçois les builds en avance — peut être instable';

  @override
  String get supportTheApp => 'Soutenir l’app';

  @override
  String get buyMeACoffee => 'Offre-moi un café';

  @override
  String get leadDeveloper => 'Développeur principal';

  @override
  String get addCloudStreamRepository => 'Ajouter un dépôt CloudStream';

  @override
  String get installCloudStreamSources => 'Installer des sources CloudStream';

  @override
  String get connectionsTvSubtitle => 'AniList, MyAnimeList, Simkl';

  @override
  String get profile => 'Profil';

  @override
  String get profileLock => 'Verrouillage du profil';

  @override
  String get profileLockSubtitle =>
      'Demander un code PIN avant d\'ouvrir ce profil';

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
  String get changeProfile => 'Changer de profil ?';

  @override
  String get chooseWhoIsWatching => 'Choisissez qui regarde.';

  @override
  String get home => 'Accueil';

  @override
  String get myList => 'Ma liste';

  @override
  String get forYou => 'POUR VOUS';

  @override
  String get browseTab => 'PARCOURIR';

  @override
  String get explore => 'Explore';

  @override
  String get menu => 'Menu';

  @override
  String get schedule => 'Planning';

  @override
  String get scheduleExportIcs => 'Exporter le calendrier (.ics)';

  @override
  String get scheduleExportIcsBlocked =>
      'L\'export du calendrier est indisponible pour les profils Enfant, en mode incognito ou avant le chargement de votre profil.';

  @override
  String get scheduleExportIcsEmpty =>
      'Rien à venir à exporter pour le moment.';

  @override
  String get scheduleExportIcsFailed => 'L\'export du calendrier a échoué.';

  @override
  String get scheduleExportBlocked =>
      'L\'export du calendrier est indisponible pour le moment afin de protéger la confidentialité de ce profil.';

  @override
  String get scheduleExportEmpty =>
      'Aucun épisode suivi à exporter pour le moment.';

  @override
  String get pressBackAgainToExit => 'Appuie encore sur RETOUR pour quitter';

  @override
  String get pressBackAgainToExitTv => 'Appuie encore sur retour pour quitter';

  @override
  String get selectSource => 'Choisir la source';

  @override
  String get accentWallpaper => 'Fond d’écran';

  @override
  String get accentCoral => 'Corail';

  @override
  String get accentBlue => 'Bleu';

  @override
  String get accentViolet => 'Violet';

  @override
  String get accentEmerald => 'Émeraude';

  @override
  String get accentAmber => 'Ambre';

  @override
  String get accentRose => 'Rose';

  @override
  String get accentCyan => 'Cyan';

  @override
  String get accentCrimson => 'Cramoisi';

  @override
  String get shaderOff => 'Désactivé';

  @override
  String get shaderOffDesc => 'Aucune amélioration';

  @override
  String get shaderSharpen => 'Netteté';

  @override
  String get shaderSharpenDesc =>
      'Restaure le détail — idéal sur sources propres';

  @override
  String get shaderDeblur => 'Déflouter';

  @override
  String get shaderDeblurDesc =>
      'Restauration plus douce — pour sources floues / molles';

  @override
  String get shaderDenoise => 'Débruitage';

  @override
  String get shaderDenoiseDesc => 'Nettoie le grain — pour sources compressées';

  @override
  String get shaderTierHigh => 'GPU haut de gamme';

  @override
  String get shaderTierHighDesc =>
      'Upscalers VL plus lourds + scaling HQ — demande un GPU costaud';

  @override
  String get shaderTierMid => 'GPU milieu de gamme';

  @override
  String get shaderTierMidDesc =>
      'Upscalers légers + deband — fluide sur la plupart des téléphones';

  @override
  String get playerInfoResolution => 'Résolution';

  @override
  String get playerInfoSource => 'Source';

  @override
  String get playerInfoQuality => 'Qualité';

  @override
  String get playerInfoVideoCodec => 'Codec vidéo';

  @override
  String get playerInfoAudioCodec => 'Codec audio';

  @override
  String get playerInfoFrameRate => 'Images/s';

  @override
  String get playerInfoVideoBitrate => 'Débit vidéo';

  @override
  String get playerInfoBuffer => 'Tampon';

  @override
  String get playerInfoDroppedFrames => 'Images perdues';

  @override
  String get playerInfoDecoder => 'Décodeur';

  @override
  String get playerInfoSpeed => 'Vitesse';

  @override
  String get playerInfoAudioTrack => 'Piste audio';

  @override
  String get playerInfoSubtitleTrack => 'Piste de sous-titres';

  @override
  String get playerInfoAudioBoost => 'Boost audio';

  @override
  String get statusPlanToWatch => 'À voir';

  @override
  String get statusWatching => 'En cours';

  @override
  String get statusCompleted => 'Terminé';

  @override
  String get statusPaused => 'En pause';

  @override
  String get statusDropped => 'Abandonné';

  @override
  String get statusPlanning => 'Prévu';

  @override
  String get statusReading => 'En lecture';

  @override
  String get statusPlanToRead => 'À lire';

  @override
  String providerHavingAMoment(String name) {
    return '$name a besoin d\'un moment';
  }

  @override
  String get providerHavingAMomentBody =>
      'Pas de réponse pour l\'instant. Patiente un peu, ou change de fournisseur de métadonnées dans les Réglages.';

  @override
  String sourceNotAnswering(String name) {
    return '$name ne répond pas';
  }

  @override
  String get sourceNotAnsweringBody =>
      'Peut-être hors service ou bloque les requêtes. Réessaie, ou change de source en haut.';

  @override
  String providerNeedsBreather(String name) {
    return '$name a besoin de souffler';
  }

  @override
  String providerNeedsBreatherBody(int seconds) {
    return 'On a demandé un peu trop souvent. Réessaie dans ${seconds}s.';
  }

  @override
  String get showingWhatWeHave =>
      'Peut-être hors service, ou ton réseau le bloque. Voici ce qu\'on avait déjà.';

  @override
  String get titleLanguage => 'Langue des titres';

  @override
  String get titleLanguageSubtitle =>
      'Comment les titres AniList sont affichés';

  @override
  String get titleLanguageNative => 'Original';

  @override
  String get homeRowsLayout => 'Modification';

  @override
  String get homeRows => 'Personnaliser l\'accueil';

  @override
  String get homeRowsSubtitle => 'Choisissez les lignes de l\'accueil';

  @override
  String get homeRowsFromYourLists => 'De vos listes';

  @override
  String get homeRowsDiscover => 'Découvrir';

  @override
  String get homeRowsHelp =>
      'Faites glisser pour réorganiser. Désactivez une ligne pour la masquer.';

  @override
  String homeRowTrackerContinue(String tracker) {
    return 'Reprendre sur $tracker';
  }

  @override
  String get trackerCaughtUp => 'À jour';

  @override
  String get homeRowNewEpisodes => 'Nouveaux épisodes';

  @override
  String get modeStreaming => 'Streaming';

  @override
  String get modeManga => 'Mangas';

  @override
  String get modeNovel => 'Roman';

  @override
  String get relativeToday => 'Aujourd’hui';

  @override
  String get relativeYesterday => 'Hier';

  @override
  String relativeDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'il y a $count jours',
      one: 'il y a $count jour',
    );
    return '$_temp0';
  }

  @override
  String relativeWeeksAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'il y a $count semaines',
      one: 'il y a $count semaine',
    );
    return '$_temp0';
  }

  @override
  String relativeMonthsAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'il y a $count mois',
      one: 'il y a $count mois',
    );
    return '$_temp0';
  }

  @override
  String relativeYearsAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'il y a $count ans',
      one: 'il y a $count an',
    );
    return '$_temp0';
  }

  @override
  String get bootErrorTitle => 'Hutatsu n’a pas fini de démarrer';

  @override
  String get bootErrorBody =>
      'Quelque chose d’enregistré sur cet appareil l’empêche de s’ouvrir. Rien n’est perdu — ton compte et tout ce qui est synchronisé dans le cloud sont en sécurité.';

  @override
  String get resetAppData => 'Réinitialiser les données';

  @override
  String get resetAppDataTitle => 'Réinitialiser les données ?';

  @override
  String get resetAppDataBody =>
      'Ça efface ce que Hutatsu a enregistré sur cet appareil pour repartir de zéro.\n\nTon compte et tout ce qui est synchronisé dans le cloud ne sont pas touchés — reconnecte-toi et ta bibliothèque revient.';

  @override
  String get resetAppDataDone => 'Ferme Hutatsu complètement et rouvre-le.';

  @override
  String get detailsCopied => 'Détails copiés — envoie-les-nous';

  @override
  String get copyDetails => 'Copier les détails';

  @override
  String get goodToHaveYouHere => 'Content de t’avoir ici.';

  @override
  String get onboardingIntro =>
      'Anime, manga et romans — tout dans une app, à ta façon.';

  @override
  String get youChooseWhatsInside => 'C’est toi qui choisis le contenu';

  @override
  String get addTheSourcesYouWant =>
      'Ajoute les sources que tu veux — voici comment.';

  @override
  String get openProviders => 'Ouvrir les fournisseurs';

  @override
  String get pickStreamingMangaOrNovels => 'Choisis streaming, manga ou romans';

  @override
  String get pasteInARepositoryLink => 'Colle le lien d’un dépôt';

  @override
  String get browseAndGrab => 'Parcours et prends ce qui te plaît';

  @override
  String get readyWhenYouAre => 'Quand tu veux.';

  @override
  String get addSourcesNow => 'Ajouter des sources maintenant';

  @override
  String get illDoItLater => 'Je le ferai plus tard';

  @override
  String get howToUseTheApp => 'Comment utiliser l’app';

  @override
  String get aFewTapsToAnything => 'Quelques appuis et c’est bon.';

  @override
  String get findSomething => 'Trouve un titre';

  @override
  String get watchIt => 'Regarde-le';

  @override
  String get ifItWontLoad => 'S’il ne charge pas';

  @override
  String get saveForOffline => 'Enregistrer hors ligne';

  @override
  String get commonQuestions => 'Questions fréquentes';

  @override
  String get noCommunityContributorsYet =>
      'Pas encore de contributeurs communautaires.';

  @override
  String get paged => 'Paginé';

  @override
  String get vertical => 'Verticale';

  @override
  String get tapZonesReset => 'Zones de tap réinitialisées';

  @override
  String get noUPIAppFoundUPIIDCopiedPasteItInYourUPIApp =>
      'Aucune app UPI — ID UPI copié, colle-le dans ton app UPI';

  @override
  String get donateWithPayPal => 'Donner avec PayPal';

  @override
  String get payViaUPI => 'Payer via UPI';

  @override
  String get copyUPIID => 'Copier l’ID UPI';

  @override
  String get readingMode => 'Mode de lecture';

  @override
  String get fit => 'Ajuster';

  @override
  String get paperPageTurn => 'Paper turn (single-page only)';

  @override
  String get background => 'Arrière-plan';

  @override
  String get colourFilter => 'Filtre couleur';

  @override
  String get orientationLock => 'Verrouillage d’orientation';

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
  String get doublePageLandscape => 'Double page (paysage)';

  @override
  String get pairFacingPagesInALandscapeSpread =>
      'Associe les pages en vis-à-vis en double page paysage';

  @override
  String get cropBorders => 'Rogner les bords';

  @override
  String get trimNearUniformEdgeMarginsFromAPage =>
      'Rogne les marges presque uniformes d’une page';

  @override
  String get preloadPages => 'Précharger les pages';

  @override
  String get showPageNumber => 'Show page number';

  @override
  String get keepScreenOn => 'Garder l’écran allumé';

  @override
  String get readerFullscreen => 'Fullscreen';

  @override
  String get tapZones => 'Zones de tap';

  @override
  String get whatTappingEachPartOfThePageDoes =>
      'Ce que fait un tap sur chaque zone de la page';

  @override
  String get font => 'Police';

  @override
  String get addFont => 'Ajouter une police';

  @override
  String get couldntAddFont => 'Impossible d\'ajouter cette police';

  @override
  String get theme => 'Thème';

  @override
  String get fontSize => 'Taille de police';

  @override
  String get lineHeight => 'Interligne';

  @override
  String get margin => 'Marge';

  @override
  String get justifyText => 'Justifier le texte';

  @override
  String get textDirection => 'Direction du texte';

  @override
  String get paragraphSpacing => 'Espacement des paragraphes';

  @override
  String get paginated => 'Paginé';

  @override
  String get bookStylePagesInsteadOfAContinuousScroll =>
      'Pages façon livre au lieu d’un défilement continu';

  @override
  String get enableNSFWSources => 'Activer les sources NSFW ?';

  @override
  String get showNSFWAniyomiSources => 'Afficher les sources NSFW Aniyomi ?';

  @override
  String get incognitoMode => 'Mode incognito';

  @override
  String get pauseHistoryTrackingDiscordPresence =>
      'Met en pause l’historique, le suivi et Discord';

  @override
  String get enableNSFWSources2 => 'Activer les sources NSFW';

  @override
  String get showSourcesMarked18 => 'Afficher les sources marquées 18+';

  @override
  String get showNSFWSources => 'Afficher les sources NSFW';

  @override
  String get adultAniyomiExtensions => 'Extensions Aniyomi pour adultes';

  @override
  String get opensubtitlesAPIKey => 'Clé API OpenSubtitles';

  @override
  String get pasteYourKey => 'Colle ta clé';

  @override
  String get createAFreeKeyAtOpensubtitlesComConsumers =>
      'Crée une clé gratuite sur opensubtitles.com → Consumers.';

  @override
  String get shaderDownloadFailedCheckNetwork =>
      'Échec du téléchargement du shader — vérifie le réseau';

  @override
  String get anime4kEnhancement => 'Amélioration Anime4K';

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
  String get anime4kGPUTier => 'Palier GPU Anime4K';

  @override
  String get cacheCleared => 'Cache vidé';

  @override
  String get videoBufferSize => 'Taille du buffer vidéo';

  @override
  String get videoBufferLength => 'Durée du buffer vidéo';

  @override
  String get playerInfoOverlay => 'Overlay d’infos du lecteur';

  @override
  String get defaultQuality => 'Qualité par défaut';

  @override
  String get videoDecoder => 'Décodeur vidéo';

  @override
  String get videoRenderer => 'Rendu vidéo';

  @override
  String get defaultAudio => 'Audio par défaut';

  @override
  String get defaultSpeed => 'Vitesse par défaut';

  @override
  String get doubleTapSkip => 'Double-tap pour sauter';

  @override
  String get closeConfirmation => 'Confirmation de fermeture';

  @override
  String get megaskipDuration => 'Durée MegaSkip';

  @override
  String get defaultPlayer => 'Lecteur par défaut';

  @override
  String get defaultAudioAnimeSubDub => 'Audio par défaut (anime sub/dub)';

  @override
  String get builtIn => 'Intégré';

  @override
  String get playerControls => 'Commandes du lecteur';

  @override
  String get reorderOrHideTheButtonsOnThePlayerBar =>
      'Réordonne ou masque les boutons de la barre du lecteur';

  @override
  String get resumePlayback => 'Reprendre la lecture';

  @override
  String get continueFromWhereYouLeftOff => 'Reprends là où tu t’étais arrêté';

  @override
  String get askBeforeJumping => 'Demander avant de sauter';

  @override
  String get autoAddToMyList => 'Ajout auto à Ma liste';

  @override
  String get addATitleToMyListWhenYouStartWatchingIt =>
      'Ajoute un titre à Ma liste quand tu commences à le regarder';

  @override
  String get autoTrack => 'Suivi auto';

  @override
  String get confirm => 'confirmer';

  @override
  String get autoplayNextEpisode => 'Lecture auto de l’épisode suivant';

  @override
  String get autoSkipFillerEpisodes => 'Passer auto les fillers';

  @override
  String get autoplayTrailer => 'Lecture auto de la bande-annonce';

  @override
  String get playATitleSTrailerOnItsDetailPage =>
      'Joue la bande-annonce d’un titre sur sa fiche';

  @override
  String get playTrailersInHD => 'Lire les bandes-annonces en HD';

  @override
  String get skipIntroButton => 'Bouton skip intro';

  @override
  String get showSkipOpeningEndingOnAnimeWhenDetected =>
      'Afficher Passer opening/ending sur l’anime (si détecté)';

  @override
  String get autoSkipOpening => 'Passer auto l’opening';

  @override
  String get jumpPastTheOPOnItsOwnNoTap => 'Passe l’OP tout seul, sans tap';

  @override
  String get autoSkipRecap => 'Passer auto le récap';

  @override
  String get jumpPastThePreviouslyOnRecapNoTap =>
      'Passe le récap « précédemment » tout seul, sans tap';

  @override
  String get autoSkipEnding => 'Passer auto l’ending';

  @override
  String get jumpPastTheEDOnItsOwnNoTap => 'Passe l’ED tout seul, sans tap';

  @override
  String get megaskipButton => 'Bouton MegaSkip';

  @override
  String get aJumpForwardButtonInThePlayerAnyVideo =>
      'Un bouton pour avancer dans le lecteur (n’importe quelle vidéo)';

  @override
  String get seekButton => 'Afficher les boutons d’avance/recul';

  @override
  String get seekButtonDescription =>
      'Affiche les boutons d’avance et de recul rapides dans le lecteur';

  @override
  String get seekButtonDuration => 'Durée d’avance';

  @override
  String get selectSeekButtonDurationDescription =>
      'Choisissez la durée d’avance pour ces boutons';

  @override
  String get nativeTVPlayer => 'Lecteur TV natif';

  @override
  String get tvDecoderMode => 'TV decoder priority';

  @override
  String get tvDecoderHardwareOnly => 'Hardware only';

  @override
  String get tvDecoderHardwareFirst => 'Hardware first (software fallback)';

  @override
  String get tvDecoderSoftwareFirst => 'Software first (hardware fallback)';

  @override
  String get softwareAudioDolbyDTS => 'Audio logiciel (Dolby/DTS)';

  @override
  String get seekPreviewOnline => 'Aperçu en avançant (en ligne)';

  @override
  String get thumbnailsWhileScrubbingStreamsCostsExtraData =>
      'Miniatures en scrubant les streams — consomme plus de data';

  @override
  String get inAppMiniPlayer => 'In-app mini-player';

  @override
  String get inAppMiniPlayerSubtitle =>
      'Keep watching while browsing Hutatsu. Pinch to resize.';

  @override
  String get autoPictureInPicture => 'PiP automatique';

  @override
  String get shrinkToAFloatingWindowWhenYouLeaveTheApp =>
      'Réduit en fenêtre flottante quand tu quittes l’app';

  @override
  String get showQualityLabel => 'Afficher le label de qualité';

  @override
  String get plainQualityTextEG1080pOnTheTopBarRight =>
      'Texte de qualité simple (ex. 1080p) en haut à droite';

  @override
  String get gestureControls => 'Contrôles gestuels';

  @override
  String get swipeLeftForBrightnessRightForVolume =>
      'Swipe à gauche pour la luminosité, à droite pour le volume';

  @override
  String get swipeToSeek => 'Glisser pour avancer';

  @override
  String get dragLeftOrRightAcrossTheVideoToScrub =>
      'Glisse à gauche ou à droite sur la vidéo pour scrub';

  @override
  String get holdFor2Speed => 'Maintiens pour 2×';

  @override
  String get longPressTheVideoToPlayAt2WhileHeld =>
      'Appui long sur la vidéo pour lire à 2× tant que tu maintiens';

  @override
  String get clearImageVideoCache => 'Vider le cache images et vidéo';

  @override
  String get styledSubtitlesLibass => 'Sous-titres stylés (libass)';

  @override
  String get subtitleStyle => 'Style des sous-titres';

  @override
  String get requiredForOnlineSubtitleSearch =>
      'Requis pour la recherche de sous-titres en ligne';

  @override
  String get subtitleLanguage => 'Langue des sous-titres';

  @override
  String get autoDownloadSubtitles => 'Téléchargement auto des sous-titres';

  @override
  String get whenTheSourceHasNoSubtitleInYourLanguage =>
      'Quand la source n’a pas de sous-titre dans ta langue';

  @override
  String get autoTranslateSubtitles => 'Traduction auto des sous-titres';

  @override
  String get translateToYourLanguageOnPlayWhenTheSourceHasNone =>
      'Traduit dans ta langue à la lecture (si la source n’en a pas)';

  @override
  String get translateSubtitlesTo => 'Traduire les sous-titres vers';

  @override
  String get pickALanguage => 'Choisis une langue';

  @override
  String get customColour => 'Couleur perso';

  @override
  String get materialYou => 'Matériel Vous';

  @override
  String get coloursFromYourWallpaper => 'Couleurs de ton fond d’écran';

  @override
  String get pureBlackBackground => 'Fond noir pur';

  @override
  String get trueBlackForOLED => 'Noir vrai pour OLED';

  @override
  String get posterBadges => 'Badges des affiches';

  @override
  String get qualityAndSubDubBadges => 'Badges qualité et Sub/Dub';

  @override
  String get animateLists => 'Animer les listes';

  @override
  String get cardsFadeInAsYouScroll => 'Les cartes apparaissent en scrollant';

  @override
  String get animationStyle => 'Style d’animation';

  @override
  String get turnOffMaterialYouToPickAColourYourself =>
      'Désactive Material You pour choisir une couleur toi-même';

  @override
  String get removableDrive => 'Disque amovible';

  @override
  String get chooseFolder => 'Choisir un dossier…';

  @override
  String get resetToDefault => 'Réinitialiser';

  @override
  String get connected => 'Connecté';

  @override
  String get imageCacheCleared => 'Cache images vidé';

  @override
  String get providerCacheCleared => 'Cache fournisseurs vidé';

  @override
  String get clearImageCache => 'Vider le cache images';

  @override
  String get clearProviderCache => 'Vider le cache fournisseurs';

  @override
  String get showTitleE2 => 'Titre de la série · E2';

  @override
  String get pinned => 'Épinglé';

  @override
  String get exoplayerSpikeDev => 'Spike ExoPlayer (dev)';

  @override
  String get sp0TestSurfaceViewPlaybackSmoothness =>
      'SP0 — tester la fluidité SurfaceView';

  @override
  String get pasteDiscordToken => 'Coller le token Discord';

  @override
  String get yourDiscordUserToken => 'Ton token utilisateur Discord';

  @override
  String get pasteToken => 'Coller le token';

  @override
  String get useMobileDataForTorrents =>
      'Utiliser les data mobiles pour les torrents';

  @override
  String get discordConnected => 'Discord connecté';

  @override
  String get disconnectDiscord => 'Déconnecter Discord ?';

  @override
  String get notConfigured => 'Non configuré';

  @override
  String get aDiscordApplicationIDMustBeSetInTheBuildFirst =>
      'Un Discord Application ID doit d’abord être défini dans le build.';

  @override
  String get richPresence => 'Présence riche';

  @override
  String get showWhatYouReWatchingOnYourProfile =>
      'Affiche ce que tu regardes sur ton profil';

  @override
  String get signInToLinkYourAccount => 'Connecte-toi pour lier ton compte';

  @override
  String get autoSync => 'Sync auto';

  @override
  String
  get disconnectingHereOnlySignsThisTrackerOutOnTheTVYourPhoneStaysConnected =>
      'Te déconnecter ici ne déconnecte ce tracker que sur la TV — ton téléphone reste connecté.';

  @override
  String get continueWatching => 'Reprendre';

  @override
  String get continueReading => 'Continuer la lecture';

  @override
  String get seeAll => 'Tout voir';

  @override
  String get libraryLabel => 'Bibliothèque';

  @override
  String get sortBy => 'Trier par';

  @override
  String get newEpisodeBadges => 'New episode badges';

  @override
  String get comingSoonShort => 'Soon';

  @override
  String get newCategory => 'Nouvelle catégorie';

  @override
  String get personaGym => 'Persona, Salle, …';

  @override
  String get deleteCategory => 'Supprimer la catégorie';

  @override
  String get yourTitlesStayOnlyTheLabelGoes =>
      'Tes titres restent — seul le libellé part';

  @override
  String get renameCategory => 'Renommer la catégorie';

  @override
  String get manageTrackers => 'Gérer les trackers';

  @override
  String get trackers => 'Traqueurs';

  @override
  String get showLabel => 'Série';

  @override
  String get couldnTLoadPullToRefresh =>
      'Chargement impossible — tire pour actualiser';

  @override
  String get noTitlesInThisList => 'Aucun titre dans cette liste';

  @override
  String get signInToBuildYourList => 'Connecte-toi pour construire ta liste';

  @override
  String get signInToBuildYourListDesc =>
      'Save and track your favourite anime, manga, and novels.';

  @override
  String get titlesYouAddAppearHere =>
      'Les titres que tu ajoutes apparaissent ici';

  @override
  String get couldnTLoadTryAgainFromSettings =>
      'Chargement impossible — réessaie depuis Paramètres';

  @override
  String get search2 => 'Rechercher…';

  @override
  String get voiceSearch => 'Recherche vocale';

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
  String get allSources => 'Toutes les sources';

  @override
  String get currentSource => 'Source actuelle';

  @override
  String get searchFailedTryAgain => 'Recherche échouée — réessaie';

  @override
  String get searchForSomethingToWatch => 'Cherche quelque chose à regarder';

  @override
  String get recentSearches => 'Recherches récentes';

  @override
  String get clearSearchHistory => 'Effacer l’historique de recherche';

  @override
  String get checkTheSpellingOrTryADifferentTitle =>
      'Vérifie l’orthographe ou essaie un autre titre.';

  @override
  String get browseSources => 'Parcourir les sources';

  @override
  String get thisSourceHasNoFilters => 'Cette source n’a pas de filtres';

  @override
  String get searchIn => 'Rechercher dans';

  @override
  String get filters => 'Filtres';

  @override
  String get sourceFilters => 'Filtres de la source';

  @override
  String get clearFilters => 'Effacer les filtres';

  @override
  String get topPicks => 'Sélection';

  @override
  String get anime => 'Anime';

  @override
  String get moviesSeries => 'Films et séries';

  @override
  String get noSourcesInstalled => 'Aucune source installée';

  @override
  String get fromYourResults => '· d’après tes résultats';

  @override
  String get any => 'Tous';

  @override
  String get someSourcesDonTProvideGenres =>
      'certaines sources ne donnent pas de genres';

  @override
  String get searchInSources => 'Rechercher dans les sources';

  @override
  String get turnAllOff => 'Tout désactiver';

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
  String get extensionsUpdated => 'Extensions mises à jour';

  @override
  String get incognito => 'Incognito';

  @override
  String get reconnectToSync => 'Reconnecte-toi pour synchroniser';

  @override
  String get yourSessionExpiredTapToSignInAndSyncYourLibrary =>
      'Ta session a expiré — appuie pour te connecter et synchroniser ta bibliothèque.';

  @override
  String get solveCloudflare => 'Résoudre Cloudflare';

  @override
  String get switchSource => 'Changer de source';

  @override
  String get moviesTV => 'Films et TV';

  @override
  String get couldnTLoadComingSoonPullToRefresh =>
      'Impossible de charger bientôt — tire pour actualiser.';

  @override
  String get streamURL => 'URL du stream';

  @override
  String get exoplayerSurfaceViewSpikeSP0 =>
      'Spike ExoPlayer SurfaceView (SP0)';

  @override
  String get episodes => 'Épisodes';

  @override
  String get season => 'Saison';

  @override
  String get jumpToEpisode => 'Aller à l’épisode…';

  @override
  String get preferredLanguage => 'Langue préférée…';

  @override
  String get searchOnline => 'Rechercher en ligne…';

  @override
  String get onlineSubtitles => 'Sous-titres en ligne';

  @override
  String get audioSubs => 'Audio et subs';

  @override
  String get nextEpisode => 'Épisode suivant';

  @override
  String get colour => 'Couleur';

  @override
  String get snapshot => 'Capture';

  @override
  String get sleepTimer => 'Minuteur';

  @override
  String get pictureInPicture => 'Image dans l’image';

  @override
  String get switchPlayer => 'Switch Player';

  @override
  String get cast => 'Diffuser';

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
  String get playbackStats => 'Stats de lecture';

  @override
  String get sleepTimerOn => 'Minuteur activé';

  @override
  String get lockControls => 'Verrouiller les commandes';

  @override
  String get chat => 'Chat';

  @override
  String get previousEpisode => 'Épisode précédent';

  @override
  String get nextEpisode2 => 'Épisode suivant';

  @override
  String get translated => 'Traduit';

  @override
  String get thisSourceCanTBeCastTryAnotherSource =>
      'Cette source ne peut pas être diffusée — essaie une autre source.';

  @override
  String get rewind10Seconds => 'Reculer de 10 secondes';

  @override
  String get forward10Seconds => 'Avancer de 10 secondes';

  @override
  String get stopCasting => 'Arrêter la diffusion';

  @override
  String get usingTheBuiltInPlayerForThisSource =>
      'Lecteur intégré pour cette source.';

  @override
  String get closeVideo => 'Fermer la vidéo ?';

  @override
  String get areYouSureYouWantToCloseTheVideo =>
      'Tu es sûr de vouloir fermer la vidéo ?';

  @override
  String get downloadInSettings => 'Télécharger dans Paramètres';

  @override
  String get getTheAnime4KShaders06MBThenTurnItOn =>
      'Récupère les shaders Anime4K (~0,6 Mo), puis active';

  @override
  String get gpuTIER => 'Niveau GPU';

  @override
  String get endOfEpisode => 'Fin de l’épisode';

  @override
  String get closeAppWhenTimerEnds => 'Fermer l’app à la fin du minuteur';

  @override
  String get exitTheAppToSaveBattery =>
      'Quitte l’app pour économiser la batterie';

  @override
  String get playNow => 'Lire maintenant';

  @override
  String get skipRecap => 'Passer le récap';

  @override
  String get unlockControls => 'Déverrouiller les commandes';

  @override
  String get tapToUnlock => 'Tape pour déverrouiller';

  @override
  String get subtitleDelay => 'Délai des sous-titres';

  @override
  String get audioDelay => 'Délai audio';

  @override
  String get androidPlayer => 'Android Player';

  @override
  String get androidPlayerUnavailable => 'Android Player could not start';

  @override
  String get audioNormalization => 'Normalisation audio';

  @override
  String get searchSubtitlesOnline => 'Rechercher des sous-titres en ligne';

  @override
  String get loadFromFile => 'Charger depuis un fichier…';

  @override
  String get translateSubtitles => 'Traduire les sous-titres…';

  @override
  String get language => 'Langue :';

  @override
  String get movieOrShowTitle => 'Titre du film ou de la série';

  @override
  String get theQuickBrownFox => 'Portez ce vieux whisky';

  @override
  String get seekBar => 'Barre de lecture';

  @override
  String get autoScrollSettings => 'Réglages du défilement auto';

  @override
  String get autoScroll => 'Défilement auto';

  @override
  String get touchThePageToPauseItPicksUpAgainWhenYouLetGo =>
      'Touche la page pour pause — ça reprend quand tu relâches.';

  @override
  String get floatingButton => 'Bouton flottant';

  @override
  String get nextChapter => 'Chapitre suivant';

  @override
  String get orKeepPulling => 'ou continue de tirer';

  @override
  String get thatSTheLastChapter => 'C’est le dernier chapitre.';

  @override
  String get readerSettings => 'Réglages du lecteur';

  @override
  String get noOtherChaptersLoadedYet =>
      'Pas encore d’autres chapitres chargés';

  @override
  String get chapters => 'Chapitres';

  @override
  String get direction => 'Direction';

  @override
  String get autoWebtoonMode => 'Mode webtoon auto';

  @override
  String get pullToChangeChapter => 'Tirer pour changer de chapitre';

  @override
  String get volumeKeysTurnPages => 'Les touches volume tournent les pages';

  @override
  String get invertVolumeKeys => 'Inverser les touches volume';

  @override
  String get brightness => 'Luminosité';

  @override
  String get previousChapter => 'Chapitre précédent';

  @override
  String get thisTitle => 'Ce titre';

  @override
  String get nextChapter2 => 'Chapitre suivant →';

  @override
  String get textSize => 'Taille du texte';

  @override
  String get appliesStraightAway => 'S’applique tout de suite';

  @override
  String get left => 'Gauche';

  @override
  String get justify => 'Justifié';

  @override
  String get ltr => 'Ltr';

  @override
  String get rtl => 'RTL';

  @override
  String get letterSpacing => 'Espacement des lettres';

  @override
  String get wordSpacing => 'Espacement des mots';

  @override
  String get alignment => 'Alignement';

  @override
  String get a => 'UN';

  @override
  String get searchEpisodes => 'Rechercher des épisodes';

  @override
  String get titleOrEpisodeNumber => 'Titre ou numéro d’épisode';

  @override
  String get failedToLoadThisTitle => 'Impossible de charger ce titre';

  @override
  String get offlineTitle => 'Vous êtes hors ligne';

  @override
  String get offlineBody => 'Check your connection and try again.';

  @override
  String get backOnline => 'Back online';

  @override
  String get noInternet => 'No internet connection';

  @override
  String get changeStatus => 'Changer le statut';

  @override
  String get tracking => 'Suivi';

  @override
  String get noEpisodesAvailableFromThisSource =>
      'Aucun épisode disponible sur cette source';

  @override
  String get episodesNotYetAired => 'Episodes not yet aired — check back later';

  @override
  String get noEpisodesMatchYourSearch =>
      'Aucun épisode ne correspond à ta recherche';

  @override
  String get everyChapterIsAlreadyDownloaded =>
      'Tous les chapitres sont déjà téléchargés';

  @override
  String get downloadChapters => 'Télécharger les chapitres';

  @override
  String get thisWillTakeAWhileAndUseALotOfStorage =>
      'Ça va prendre du temps et beaucoup d’espace';

  @override
  String get findEpisode => 'Trouver un épisode';

  @override
  String get findChapter => 'Find chapter';

  @override
  String get refreshChapters => 'Actualiser les chapitres';

  @override
  String get refreshEpisodes => 'Actualiser les épisodes';

  @override
  String get reverseList => 'Inverser la liste';

  @override
  String get seasons => 'Saisons';

  @override
  String get goToEpisode => 'Aller à l’épisode';

  @override
  String get episodeNumber => 'Numéro d’épisode';

  @override
  String get cancelDownload => 'Annuler le téléchargement';

  @override
  String get downloaded => 'Téléchargé';

  @override
  String get downloadChapter => 'Télécharger le chapitre';

  @override
  String get deleteDownload => 'Supprimer le téléchargement';

  @override
  String get resumeDownload => 'Reprendre le téléchargement';

  @override
  String get status => 'Statut';

  @override
  String get year => 'Année';

  @override
  String get studio => 'Studio';

  @override
  String get genres => 'Genres';

  @override
  String get synopsis => 'Synopsis';

  @override
  String get readMore => 'Lire plus';

  @override
  String get downloadChooseServer => 'Télécharger · choisir le serveur';

  @override
  String get noDownloadSourcesFound =>
      'Aucune source de téléchargement trouvée';

  @override
  String get audio => 'L\'audio';

  @override
  String get noEpisodesMatch => 'Aucun épisode ne correspond';

  @override
  String get selectEpisodes => 'Sélectionner des épisodes';

  @override
  String get startFrom => 'Commencer à';

  @override
  String get jumpToEpisode2 => 'Aller à l’épisode';

  @override
  String get downloadEpisodes => 'Télécharger les épisodes';

  @override
  String get noEpisodes => 'Aucun épisode';

  @override
  String get dub2 => 'doublage';

  @override
  String get autoBestAvailable => 'Auto · meilleure dispo';

  @override
  String get linksReloaded => 'Liens rechargés';

  @override
  String get noSourcesFoundForThisEpisode =>
      'Aucune source trouvée pour cet épisode';

  @override
  String get starring => 'Avec';

  @override
  String get creators => 'Créateurs';

  @override
  String get notify => 'Notifier';

  @override
  String get stopAlerts => 'Arrêter les alertes';

  @override
  String get trackedEditStatusScoreProgress =>
      'Suivi — modifier statut, note et progression';

  @override
  String get openSourceSite => 'Ouvrir le site de la source';

  @override
  String get signInToSource => 'Sign in';

  @override
  String get welcomeBack => 'Content de te revoir';

  @override
  String get signInToSyncYourListAcrossDevices =>
      'Connecte-toi pour synchroniser ta liste entre appareils.';

  @override
  String get logIn => 'Connexion';

  @override
  String get passwordMustBeAtLeast8Characters =>
      'Le mot de passe doit faire au moins 8 caractères';

  @override
  String get createAccount => 'Créer un compte';

  @override
  String get saveYourListAndContinueWatchingAnywhere =>
      'Sauvegarde ta liste et reprends où tu veux.';

  @override
  String get notSignedIn => 'Non connecté';

  @override
  String get noAccountConnected => 'Aucun compte connecté';

  @override
  String get haveTheApp => 'T’as l’app ?';

  @override
  String get noApp => 'Pas d’app ?';

  @override
  String get resetPassword => 'Réinitialiser le mot de passe';

  @override
  String get youExampleCom => 'vous@exemple.com';

  @override
  String get sendLink => 'Envoyer le lien';

  @override
  String get email => 'E-mail';

  @override
  String get password => 'Mot de passe';

  @override
  String get forgotPassword => 'Mot de passe oublié ?';

  @override
  String get name => 'Nom';

  @override
  String get password8Characters => 'Mot de passe (8+ caractères)';

  @override
  String get editName => 'Modifier le nom';

  @override
  String get yourName => 'Ton nom';

  @override
  String get couldnTUpdateYourName => 'Impossible de mettre à jour ton nom';

  @override
  String get pairATV => 'Associer une TV';

  @override
  String get addPhoto => 'Ajouter une photo';

  @override
  String get backUpBeforeLoggingOut => 'Sauvegarder avant de te déconnecter ?';

  @override
  String get logOutAnyway => 'Se déconnecter quand même';

  @override
  String get reconnect => 'Reconnecter';

  @override
  String get signInWithYourPhone => 'Connecte-toi avec ton téléphone';

  @override
  String get signingIn => 'Connexion…';

  @override
  String get getANewCode => 'Obtenir un nouveau code';

  @override
  String get sendTrackers => 'Envoyer les trackers';

  @override
  String get chooseTrackersToSend => 'Choisis les trackers à envoyer';

  @override
  String get sendToTV => 'Envoyer à la TV';

  @override
  String get signInToYourAccountFirstNthenPairYourTV =>
      'Connecte-toi d’abord à ton compte,\\npuis associe ta TV.';

  @override
  String get enterTheCodeFromYourTV => 'Entre le code de ta TV';

  @override
  String get abcd2345 => 'ABCD 2345';

  @override
  String get thisTVWillSignIntoYourAccountYouCanSignItOutLater =>
      'Cette TV se connectera à ton compte. Tu pourras la déconnecter plus tard.';

  @override
  String get alsoSendYourTrackersAniListMyAnimeListSimkl =>
      'Envoyer aussi tes trackers (AniList, MyAnimeList, Simkl)';

  @override
  String get yourTVIsSignedIn => 'Ta TV est connectée';

  @override
  String get itShouldSwitchToYourAccountInAMoment =>
      'Elle devrait passer sur ton compte dans un instant.';

  @override
  String get backedUpToCloud => 'Sauvegardé dans le cloud';

  @override
  String get couldnTSaveTheBackupFileStoragePermissionMayBeNeeded =>
      'Impossible d’enregistrer le fichier de sauvegarde — une permission de stockage peut être requise.';

  @override
  String get noCloudBackupFound => 'Aucune sauvegarde cloud trouvée';

  @override
  String get thatFileIsnTAValidBackup =>
      'Ce fichier n’est pas une sauvegarde valide.';

  @override
  String get pickABackup => 'Choisir une sauvegarde';

  @override
  String get couldnTReadThatBackupFile =>
      'Impossible de lire ce fichier de sauvegarde.';

  @override
  String get restoreComplete => 'Restauration terminée';

  @override
  String get saveToAFile => 'Enregistrer dans un fichier';

  @override
  String get saveABackupFileToYourDownloadsFolder =>
      'Enregistre un fichier de sauvegarde dans Téléchargements';

  @override
  String get backUpToCloud => 'Sauvegarder dans le cloud';

  @override
  String get saveACopyToYourAccountNeedsSignIn =>
      'Enregistre une copie sur ton compte · connexion requise';

  @override
  String get restoreFromAFile => 'Restaurer depuis un fichier';

  @override
  String get pickABackupFileYouSavedEarlier =>
      'Choisis un fichier de sauvegarde que tu as déjà enregistré';

  @override
  String get restoreFromCloud => 'Restaurer depuis le cloud';

  @override
  String get bringBackYourLatestCloudBackup =>
      'Récupère ta dernière sauvegarde cloud';

  @override
  String get episodesYouDownloadAppearHere =>
      'Les épisodes que tu télécharges apparaissent ici';

  @override
  String get deleteAllEpisodes => 'Supprimer tous les épisodes';

  @override
  String get deleteAllDownloads => 'Supprimer tous les téléchargements ?';

  @override
  String get deleteAll => 'Tout supprimer';

  @override
  String get changeDownloadFolder => 'Changer le dossier de téléchargement';

  @override
  String get savingTo => 'Enregistrement dans';

  @override
  String get needsAFileManagerAppOnTheTV =>
      'Il faut une app de fichiers sur la TV';

  @override
  String get downloadLocation => 'Emplacement des téléchargements';

  @override
  String get novelChaptersYouDownloadAppearHere =>
      'Les chapitres de roman que tu télécharges apparaissent ici';

  @override
  String get stopDownloading => 'Arrêter le téléchargement ?';

  @override
  String get keepGoing => 'Continuer';

  @override
  String get stopAll => 'Tout arrêter';

  @override
  String get searchDownloads => 'Rechercher dans les téléchargements';

  @override
  String get deleteAllChapters => 'Supprimer tous les chapitres';

  @override
  String get deleteAllChapters2 => 'Supprimer tous les chapitres ?';

  @override
  String get chapter => 'Chapitre';

  @override
  String get downloadSettings => 'Réglages de téléchargement';

  @override
  String get parallelDownloads => 'Téléchargements en parallèle';

  @override
  String get connectionsPerDownload => 'Connexions par téléchargement';

  @override
  String get novels => 'Romans';

  @override
  String get noDownloadsMatchYourSearch =>
      'Aucun téléchargement ne correspond à ta recherche';

  @override
  String get collapseAll => 'Tout réduire';

  @override
  String get requestedControl => 'Contrôle demandé';

  @override
  String get noParticipantsYet => 'Pas encore de participants';

  @override
  String get guest => 'Invité';

  @override
  String get wantsControl => 'Veut le contrôle';

  @override
  String get giveControl => 'Donner le contrôle';

  @override
  String get hostControlsPlayback => 'L’hôte contrôle la lecture';

  @override
  String get requestControl => 'Demander le contrôle';

  @override
  String get inviteCopied => 'Invitation copiée';

  @override
  String get roomChat => 'Chat de la salle';

  @override
  String get noMessagesYet => 'Pas encore de messages';

  @override
  String get message => 'Message…';

  @override
  String get invite => 'Inviter';

  @override
  String get watchTogether => 'Regarder ensemble';

  @override
  String get createARoom => 'Créer une salle';

  @override
  String get joinWithACode => 'Rejoindre avec un code';

  @override
  String get roomNotFound => 'Salle introuvable';

  @override
  String get enterRoomCode => 'Entre le code de salle';

  @override
  String get eGABC234 => 'ex. ABC234';

  @override
  String get hostIsChoosing => 'L’hôte choisit…';

  @override
  String get youLlStartWatchingAutomaticallyWhenTheHostPlaysSomething =>
      'Tu commenceras à regarder auto quand l’hôte lance quelque chose.';

  @override
  String get participants => 'Participants';

  @override
  String get signInToUseWatchParty =>
      'Connecte-toi pour utiliser Session groupée';

  @override
  String get youReAlreadyInAParty => 'Tu es déjà dans une session';

  @override
  String get watchTogether2 => 'Regarder ensemble';

  @override
  String get createAPartyAndInviteFriendsOrJoinAnExistingOneWithACode =>
      'Crée une session et invite des amis, ou rejoins-en une avec un code.';

  @override
  String get aniyomiIsnTAvailableOnThisDevice =>
      'Aniyomi n’est pas dispo sur cet appareil.';

  @override
  String get installed => 'Installé';

  @override
  String get repositories => 'Dépôts';

  @override
  String get languages => 'Langues';

  @override
  String get addAniyomiRepo => 'Ajouter un dépôt Aniyomi';

  @override
  String get noAniyomiSourcesInstalled => 'Aucune source Aniyomi installée.';

  @override
  String get removeRepo => 'Retirer le dépôt ?';

  @override
  String get noAniyomiReposAddedYetNPressAddAniyomiRepoToAddOne =>
      'Pas encore de dépôts Aniyomi.\\nAppuie sur « Ajouter un dépôt Aniyomi » pour en ajouter un.';

  @override
  String get addRepository => 'Ajouter un dépôt';

  @override
  String get searchNovelSources => 'Rechercher des sources de romans';

  @override
  String get noSourcesInstalledYet => 'Pas encore de sources installées.';

  @override
  String get addNovelRepo => 'Ajouter un dépôt de romans';

  @override
  String get removeRepository => 'Retirer le dépôt';

  @override
  String get noSourcesInThisRepo => 'Aucune source dans ce dépôt.';

  @override
  String get addRepo => 'Ajouter un dépôt';

  @override
  String get noProvidersInstalled => 'Aucun fournisseur installé.';

  @override
  String get noSourcesInThisRepoYet => 'Pas encore de sources dans ce dépôt.';

  @override
  String get leaveBlankToUseTheRepoSOwnName =>
      'Laisse vide pour utiliser le nom du dépôt';

  @override
  String get addCloudStreamRepo => 'Ajouter un dépôt CloudStream';

  @override
  String get noCloudStreamSourcesInstalled =>
      'Aucune source CloudStream installée.';

  @override
  String get cloudstream => 'flux cloud';

  @override
  String get sourceSettings => 'Réglages de la source';

  @override
  String get otherSettings => 'Autres réglages';

  @override
  String get otherSettingsSubtitle =>
      'Cette source a des réglages que nous ne pouvons pas encore afficher ici';

  @override
  String get sourceDomain => 'Domaine de la source';

  @override
  String get sourceDomainHint =>
      'Laissez vide pour utiliser le domaine propre à la source.';

  @override
  String resetSourceDataConfirm(String name) {
    return 'Réinitialiser les données enregistrées de $name ? Cela efface ses réglages enregistrés, sa connexion et ses cookies. Votre liste, historique et téléchargements restent intacts.';
  }

  @override
  String get removeRepository2 => 'Retirer le dépôt ?';

  @override
  String get removeThisRepositoryAndItsSources =>
      'Retirer ce dépôt et ses sources ?';

  @override
  String get removed => 'Retiré';

  @override
  String get alreadyUpToDate => 'Déjà à jour';

  @override
  String get removeRepo2 => 'Retirer le dépôt';

  @override
  String get noInstallableSourcesFoundInThisRepo =>
      'Aucune source installable dans ce dépôt.';

  @override
  String get thisRemovesTheSourceFromYourInstalledList =>
      'Ça retire la source de ta liste d’installées.';

  @override
  String get addCSRepo => 'Ajouter un dépôt CS';

  @override
  String get cloudstreamIsnTAvailableOnThisDevice =>
      'CloudStream n’est pas dispo sur cet appareil.';

  @override
  String get checkUpdates => 'Vérifier les màj';

  @override
  String get pasteACloudStreamRepositoryURL =>
      'Colle l’URL d’un dépôt CloudStream.';

  @override
  String get reTest => 'Retester';

  @override
  String get noEnabledSourcesToTest => 'Aucune source activée à tester.';

  @override
  String get notSearched => 'Pas cherché';

  @override
  String get thisSourceHasNoSettings => 'Cette source n’a pas de réglages';

  @override
  String get resetToDefaults => 'Réinitialiser';

  @override
  String get providerSettings => 'Réglages du fournisseur';

  @override
  String get openThisSourceSOwnSettingsEGServerLanguage =>
      'Ouvre les réglages propres de cette source (ex. serveur, langue)';

  @override
  String get theProviderWillBeRemovedFromYourInstalledSources =>
      'Le fournisseur sera retiré de tes sources installées.';

  @override
  String get addMihonRepo => 'Ajouter un dépôt Mihon';

  @override
  String get addTsundokuRepo => 'Ajouter un dépôt Tsundoku';

  @override
  String get addIReaderRepo => 'Ajouter un dépôt IReader';

  @override
  String get noTsundokuReposAddedYetNTapAddTsundokuRepoToAddOne =>
      'Aucun dépôt Tsundoku pour l\'instant.\\nTouchez \"Ajouter un dépôt Tsundoku\".';

  @override
  String get noIReaderReposAddedYetNTapAddIReaderRepoToAddOne =>
      'Aucun dépôt IReader pour l\'instant.\\nTouchez \"Ajouter un dépôt IReader\".';

  @override
  String get noMihonReposAddedYetNTapAddMihonRepoToAddOne =>
      'Pas encore de dépôts Mihon.\\nTape « Ajouter un dépôt Mihon » pour en ajouter un.';

  @override
  String get n1Update => '1 mise à jour';

  @override
  String get noExtensionsFoundInThisRepo =>
      'Aucune extension trouvée dans ce dépôt.';

  @override
  String get thisRemovesTheExtensionFromYourInstalledSources =>
      'Ça retire l’extension de tes sources installées.';

  @override
  String get noMihonSourcesInstalled => 'Aucune source Mihon installée.';

  @override
  String get noTsundokuSourcesInstalled => 'Aucune source Tsundoku installée.';

  @override
  String get noIReaderSourcesInstalled => 'Aucune source IReader installée.';

  @override
  String get noAniyomiReposAddedYetNTapAddAniyomiRepoToAddOne =>
      'Pas encore de dépôts Aniyomi.\\nTape « Ajouter un dépôt Aniyomi » pour en ajouter un.';

  @override
  String get clearAll => 'Tout effacer';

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
  String get nothingWatchedYet => 'Rien regardé pour l’instant';

  @override
  String get nothingReadYet => 'Rien lu pour l’instant';

  @override
  String get checkingForNewEpisodes => 'Recherche de nouveaux épisodes…';

  @override
  String get checkNow => 'Vérifier maintenant';

  @override
  String get turnOff => 'Désactiver';

  @override
  String get joinBetaUpdates => 'Rejoindre les mises à jour bêta ?';

  @override
  String get joinBeta => 'Rejoindre la bêta';

  @override
  String get whatSNew => 'Quoi de neuf';

  @override
  String get categories => 'Catégories';

  @override
  String get moviesSeries2 => 'Films/Séries';

  @override
  String get longPressASourceToPinItToTheTop =>
      'Appui long sur une source pour l’épingler en haut';

  @override
  String get searchSources => 'Rechercher des sources';

  @override
  String get justLook => 'Juste regarder';

  @override
  String get moveProgressHere => 'Déplacer la progression ici';

  @override
  String get newAniListList => 'Nouvelle liste AniList';

  @override
  String get rewatchingFavourites => 'À revoir, Favoris, …';

  @override
  String get anilistCustomLists => 'Listes perso AniList';

  @override
  String get savedToYourAniListAccount => 'Enregistré sur ton compte AniList';

  @override
  String get newList => 'Nouvelle liste';

  @override
  String get createsItOnAniList => 'La crée sur AniList';

  @override
  String get yourTrackersDisagree => 'Tes trackers ne sont pas d’accord';

  @override
  String get applyingSetsThemAllToTheNumberBelow =>
      'Appliquer les met tous au nombre ci-dessous.';

  @override
  String get wrongTitleChangeMatch =>
      'Mauvais titre ?  Changer la correspondance';

  @override
  String get searchTheCorrectTitle => 'Cherche le bon titre…';

  @override
  String get noMatchesFound => 'Aucune correspondance';

  @override
  String get removeFromMyList => 'Retirer de Ma liste';

  @override
  String get details => 'Détails';

  @override
  String get noDescriptionAvailable => 'Aucune description.';

  @override
  String get playWith => 'Lire avec…';

  @override
  String get playMirror => 'Lire le miroir';

  @override
  String get chooseLinkFirst => 'Choose link before playing';

  @override
  String get chooseLinkFirstSubtitle =>
      'Show the link list every time you play an episode';

  @override
  String get chooseTheSourceBeforeItStarts =>
      'Choisis la source avant le lancement';

  @override
  String get reloadLinks => 'Recharger les liens';

  @override
  String get fetchFreshStreamsIfPlaybackKeepsFailing =>
      'Récupère des streams neufs si la lecture échoue encore';

  @override
  String get alsoUpdatesYourConnectedTrackers =>
      'Met aussi à jour tes trackers connectés';

  @override
  String get markThisAndAllAboveAsWatched =>
      'Marquer celui-ci et tous ceux au-dessus comme vus';

  @override
  String get playThisEpisodeWith => 'Lire cet épisode avec';

  @override
  String get builtInPlayer => 'Lecteur intégré';

  @override
  String get mpvPlayer => 'mpv';

  @override
  String get otherApps => 'Autres apps';

  @override
  String get seeAll2 => 'Tout voir';

  @override
  String get webView => 'WebView';

  @override
  String get openInBrowser => 'Ouvrir dans le navigateur';

  @override
  String get markAsRead => 'Mark as read';

  @override
  String get copyLink => 'Copier le lien';

  @override
  String get removeTracking => 'Retirer le suivi';

  @override
  String get noTrackersConnectedNConnectOneInSettingsConnections =>
      'Aucun tracker connecté.\\nConnecte-en un dans Paramètres → Connexions.';

  @override
  String get syncAllAtOnce => 'Tout synchroniser d’un coup';

  @override
  String get addTracking => 'Ajouter un suivi';

  @override
  String get addToYourList => 'Ajouter à ta liste';

  @override
  String get removeFromList => 'Retirer de la liste';

  @override
  String get customLists => 'Listes perso';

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
  String get notInAny => 'Dans aucune';

  @override
  String get status2 => 'Statut';

  @override
  String get applyChanges => 'Appliquer';

  @override
  String get navigationBar => 'Barre de navigation';

  @override
  String get navigationBarSubtitle => 'Onglets affichés et leur ordre';

  @override
  String get navDockBehavior => 'Dock behavior';

  @override
  String get keepDockExpanded => 'Keep dock expanded';

  @override
  String get keepDockExpandedSubtitle =>
      'Keep the labels visible while scrolling';

  @override
  String connectedCount(int count) {
    return '$count connectés';
  }

  @override
  String get syncLibraryAlreadySynced =>
      'Votre bibliothèque est déjà synchronisée avec ce compte.';

  @override
  String syncLibraryPushed(int history, int list) {
    return '$history historique + $list éléments de liste synchronisés avec votre compte.';
  }

  @override
  String navTabsOnBar(int count, int max) {
    return 'Sur la barre · $count/$max';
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
  String get navTabsNotShown => 'Non affiché';

  @override
  String get navTabsEveryTabOnBar => 'Chaque onglet est sur le bar.';

  @override
  String get searchMovesToHomeInZMode =>
      'Search moves to the top of Home in Z Mode.';

  @override
  String navTabsHelp(int minTabs, int maxTabs) {
    return 'Faites glisser pour réorganiser. Les onglets $minTabsà$maxTabs tiennent sur la barre.\n\nLe profil est épinglé car c\'est le seul accès aux paramètres ; le masquer empêcherait de revenir à cet écran. La grille des programmes s\'affiche uniquement en mode streaming ; aucune grille de programmes n\'est visible pendant la lecture.';
  }

  @override
  String get navTabsStreamingOnly => 'Diffusion en continu uniquement';

  @override
  String get navTabsRemove => 'Retirer';

  @override
  String navTabsKeepMinTabs(int min) {
    return 'Conservez au moins $min onglets';
  }

  @override
  String get navTabsAdd => 'Ajouter';

  @override
  String get navTabsBarFull => 'Le bar est plein.';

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
    return 'Ajouté — $count source(s) CloudStream disponibles';
  }

  @override
  String failedToAddRepository(String error) {
    return 'Échec de l\'ajout du dépôt : $error';
  }

  @override
  String get repositoryUrlLabel => 'URL du dépôt';

  @override
  String noResultsFor(String query) {
    return 'Aucun résultat pour « $query »';
  }

  @override
  String get yourSavedTitles => 'Vos titres enregistrés';

  @override
  String myListPlusTrackers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'trackers',
      one: 'tracker',
    );
    return 'Ma liste + $count $_temp0';
  }

  @override
  String get sort => 'Trier';

  @override
  String get shuffle => 'Choisir au hasard';

  @override
  String get giveItAName => 'Donnez-lui un nom';

  @override
  String get youAlreadyHaveThatOne => 'Vous l\'avez déjà.';

  @override
  String get thatNameIsTaken => 'Ce nom est pris';

  @override
  String get notConnected => 'Pas connecté';

  @override
  String connectedWithViewer(String name) {
    return 'Connecté · $name';
  }

  @override
  String get allTypes => 'Tous les types';

  @override
  String get nothingHereInThisFilter => 'Rien ici dans ce filtre';

  @override
  String get noMangaHereInThisFilter => 'Aucun manga dans ce filtre';

  @override
  String get noNovelsHereInThisFilter => 'Aucun roman dans ce filtre';

  @override
  String get mangaYouAddAppearHere =>
      'Les mangas que vous ajoutez apparaissent ici';

  @override
  String get novelsYouAddAppearHere =>
      'Les romans que vous ajoutez apparaissent ici';

  @override
  String get relations => 'Rapports';

  @override
  String get overview => 'Overview';

  @override
  String get director => 'Director';

  @override
  String get writer => 'Writer';

  @override
  String get characters => 'Personnages';

  @override
  String get noCastInformation => 'Aucune information sur la distribution';

  @override
  String get noRelatedTitles => 'Aucun titre associé';

  @override
  String get markedAsWatched => 'Marqué comme surveillé';

  @override
  String get markedUnwatched => 'Marqué comme non surveillé';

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
    return 'Télécharger $count chapitres ?';
  }

  @override
  String get cachedSourceJsFiles => 'Fichiers .js sources mis en cache';

  @override
  String disconnectTrackerQuestion(String name) {
    return 'Déconnecter $name?';
  }

  @override
  String trackerDisconnectBody(String name) {
    return 'La synchronisation automatique s\'arrêtera. Votre compte $name reste inchangé ; vous pouvez vous reconnecter à tout moment.';
  }

  @override
  String connectedAs(String name) {
    return 'Connecté comme $name';
  }

  @override
  String trackerConnectionCanceled(String name) {
    return 'Connexion$name annulée';
  }

  @override
  String connectTracker(String name) {
    return 'Connecter $name';
  }

  @override
  String get connectingEllipsis => 'De liaison...';

  @override
  String updateTrackerAsYouWatch(String name) {
    return 'Mettez à jour $name pendant que vous regardez';
  }

  @override
  String findingTitle(String title) {
    return 'Recherche de «$title»…';
  }

  @override
  String titleIsntOnThisSource(String title) {
    return '\"$title\" n\'est pas sur cette source';
  }

  @override
  String couldntOpenTitle(String title) {
    return 'Impossible d\'ouvrir «$title»';
  }

  @override
  String get noWebPageForThisSource => 'Aucune page web pour cette source';

  @override
  String get couldNotOpenSourceSite => 'Impossible d\'ouvrir le site source';

  @override
  String notificationsOffFor(String title) {
    return 'Notifications désactivées pour \"$title\"';
  }

  @override
  String youllBeNotifiedOfNewEpisodesFor(String title) {
    return 'Vous serez informé des nouveaux épisodes de \"$title\"';
  }

  @override
  String youllBeNotifiedOfNewChaptersFor(String title) {
    return 'Vous serez informé des nouveaux chapitres de \"$title\"';
  }

  @override
  String get external => 'Externe';

  @override
  String episodeLabel(int number) {
    return 'Épisode $number';
  }

  @override
  String downloadSeasonEpisode(int season, int episode) {
    return 'Télécharger S$season:E$episode';
  }

  @override
  String downloadEpisodeLabel(int episode) {
    return 'Télécharger E$episode';
  }

  @override
  String get continueLabel => 'Continuer';

  @override
  String continueEpisode(int episode) {
    return 'Continuer E$episode';
  }

  @override
  String get noEpisodesToDownload => 'Aucun épisode à télécharger';

  @override
  String get addedToDownloads => 'Ajouté aux téléchargements';

  @override
  String downloadingNEpisodes(int count) {
    return 'Téléchargement de $count épisodes';
  }

  @override
  String get addToMyList => 'Ajouter à ma liste';

  @override
  String get notifyOnNewChapters => 'M\'avertir des nouveaux chapitres';

  @override
  String get notifyOnNewEpisodes =>
      'Recevez une notification lors de la diffusion de nouveaux épisodes';

  @override
  String get allowNotificationsForAlerts =>
      'Allow notifications in Android settings to receive alerts.';

  @override
  String get syncStatusScoreProgress =>
      'Synchronisation de l\'état, du score et de la progression';

  @override
  String seasonCount(int count) {
    return '$count Saisons';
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
      'Cette source nécessite des en-têtes spéciaux que votre lecteur externe ne peut pas envoyer — en utilisant le lecteur intégré.';

  @override
  String timerMinutes(int count) {
    return '$count Minutes';
  }

  @override
  String couldNotLoadSubtitle(String error) {
    return 'Impossible de charger le sous-titre : $error';
  }

  @override
  String get speed => 'Vitesse';

  @override
  String get styledSubtitlesLibassSubtitle =>
      'Style .ass authentique — panneaux, karaoké. Rouvrir l\'épisode pour postuler.';

  @override
  String couldntDownloadFile(String file) {
    return 'Impossible de télécharger $file';
  }

  @override
  String get audioNormalizationSubtitle =>
      'Équilibre le volume sonore : amplifie les dialogues discrets, atténue les scènes bruyantes.';

  @override
  String get playbackSpeed => 'Vitesse de lecture';

  @override
  String get quality => 'Qualité';

  @override
  String get sources => 'Sources';

  @override
  String get normalSpeed => 'Normale';

  @override
  String get subtitles => 'Sous-titres';

  @override
  String preferredLanguageColon(String name) {
    return 'Langue préférée : $name';
  }

  @override
  String nextCount(int count) {
    return 'Suivant $count';
  }

  @override
  String allCount(int count) {
    return 'Tous $count';
  }

  @override
  String notSavedCount(int count) {
    return '$count non enregistré';
  }

  @override
  String get airsIn => 'airs dans';

  @override
  String get selectAll => 'Tout sélectionner';

  @override
  String get best => 'MEILLEUR';

  @override
  String get direct => 'Direct';

  @override
  String get hls => 'HLS';

  @override
  String serverWithHost(int number, String host) {
    return 'Serveur $number · $host';
  }

  @override
  String serverNumber(int number) {
    return 'Serveur $number';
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
      'Le téléchargement se fait chapitre par chapitre et peut prendre beaucoup de temps. Vous pouvez l\'interrompre depuis la section Téléchargements.';

  @override
  String queuedChapters(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count chapters',
      one: '1 chapter',
    );
    return 'En file d\'attente $_temp0';
  }

  @override
  String seasonNumber(int number) {
    return 'Saison $number';
  }

  @override
  String get listView => 'Vue en liste';

  @override
  String get gridView => 'Vue en grille';

  @override
  String get refreshingChapters => 'Des chapitres rafraîchissants…';

  @override
  String get refreshingEpisodes => 'Des épisodes rafraîchissants…';

  @override
  String chapterLabel(int number) {
    return 'Chapitre $number';
  }

  @override
  String get continueBadge => 'Continuer';

  @override
  String get fillerBadge => 'Remplissage';

  @override
  String get downloadUnsupported => 'Téléchargement non pris en charge';

  @override
  String get retryDownload => 'Réessayer le téléchargement';

  @override
  String get downloadEpisode => 'Télécharger l\'épisode';

  @override
  String get pauseDownload => 'Mettre en pause le téléchargement';

  @override
  String fromEpisode(int episode) {
    return 'De E$episode';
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
    return 'Épisode $number, $title';
  }

  @override
  String searchColon(String query) {
    return 'Rechercher :  $query';
  }

  @override
  String decoderColon(String label) {
    return 'Décodeur · $label';
  }

  @override
  String get megaSkipDuration => 'Durée de MegaSkip';

  @override
  String get settingsTooltip => 'Paramètres';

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
  String get sourceTimedOut => 'Délai d\'attente dépassé';

  @override
  String get blockedByTheSite => 'Bloqué par le site';

  @override
  String get sourceCouldntBeReached => 'Impossible de vous joindre';

  @override
  String get thatSourceCouldNotBeReached =>
      'Cette source n\'a pas pu être contactée.';

  @override
  String get noSourceCouldBeReached => 'Aucune source n\'a pu être contactée.';

  @override
  String andNMore(int count) {
    return 'et $count  plus';
  }

  @override
  String get tryClearingYourFiltersOrSearchDifferentTitle =>
      'Essayez d\'effacer vos filtres ou de rechercher un autre titre.';

  @override
  String noModeSourcesYet(String mode) {
    return 'No $mode sources yet';
  }

  @override
  String get browseRepositories => 'Parcourir les dépôts';

  @override
  String filteredSource(String source) {
    return 'Filtré · $source';
  }

  @override
  String get turnAllOn => 'Tout allumer';

  @override
  String get sortUpper => 'Trier';

  @override
  String get typeUpper => 'Taper';

  @override
  String get audioUpper => 'L\'audio';

  @override
  String get genreUpper => 'Genre';

  @override
  String get searchGroupMyLibrary => 'Ma bibliothèque';

  @override
  String get searchGroupOffline => 'Hors ligne';

  @override
  String get genreMatchAny => 'L\'un de ceux-ci';

  @override
  String get genreMatchAll => 'Tous ceux-ci';

  @override
  String get filterPresets => 'Préréglages';

  @override
  String get saveFilterPreset => 'Enregistrer le préréglage';

  @override
  String get presetName => 'Nom du préréglage';

  @override
  String get movieLabel => 'Film';

  @override
  String get speakTheTitle => 'Prononcez le titre';

  @override
  String get signedIn => 'Connecté';

  @override
  String get syncYourListNav => 'Synchronisez votre liste';

  @override
  String get sourceNavLabel => 'Source';

  @override
  String get activeSourceHint => 'Actuel';

  @override
  String clearKindHistoryTitle(String kind) {
    return 'Effacer l\'historique $kind  ?';
  }

  @override
  String clearKindHistoryBody(String noun, String kind) {
    return 'Cette action supprime tous les $noun de votre historique $kind . Le reste de votre historique, vos listes et vos téléchargements restent intacts.';
  }

  @override
  String get showsYouWatchWillAppearHere =>
      'Les émissions que vous regardez apparaîtront ici, vous pourrez donc reprendre là où vous vous étiez arrêté.';

  @override
  String get mangaYouReadWillAppearHere =>
      'Les mangas que vous lisez apparaîtront ici, vous pourrez donc reprendre votre lecture là où vous l\'aviez laissée.';

  @override
  String get novelsYouReadWillAppearHere =>
      'Les romans que vous avez lus apparaîtront ici afin que vous puissiez reprendre votre lecture là où vous l\'aviez interrompue.';

  @override
  String episodeWatchedPct(int number, int percent) {
    return 'Épisode $number · $percent% regardé';
  }

  @override
  String percentWatched(int percent) {
    return '$percent% regardé';
  }

  @override
  String addSourceFromProvidersHint(String content) {
    return 'Ajoutez une source depuis les fournisseurs et votre $content apparaîtra ici.';
  }

  @override
  String continueDotEpisode(int episode) {
    return 'Continuer · E$episode';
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
  String get logOutQuestion => 'Se déconnecter ?';

  @override
  String get contentShows => 'Spectacles';

  @override
  String get contentManga => 'Mangas';

  @override
  String get contentNovels => 'romans';

  @override
  String get historyKindWatch => 'Montre';

  @override
  String get historyKindManga => 'Mangas';

  @override
  String get historyKindNovel => 'roman';

  @override
  String get historyNounShow => 'Montrer';

  @override
  String get historyNounMangaItem => 'Mangas';

  @override
  String get historyNounNovelItem => 'roman';

  @override
  String get qualityAndAudio => 'Qualité et audio';

  @override
  String get sectionPlayer => 'Joueur';

  @override
  String get sectionGestures => 'Gestes';

  @override
  String get sectionCache => 'Caché';

  @override
  String get gestures => 'Gestes';

  @override
  String get cache => 'Caché';

  @override
  String get social => 'Sociale';

  @override
  String get appSection => 'Application';

  @override
  String get team => 'Équipe';

  @override
  String get communityContributors => 'Contributeurs de la communauté';

  @override
  String get accentColour => 'Couleur d\'accent';

  @override
  String get display => 'Afficher';

  @override
  String get appIcon => 'Icône de l\'application';

  @override
  String get splashStyle => 'Splash';

  @override
  String get splashStyleBlurb => 'What plays while the app starts up.';

  @override
  String get currentLocation => 'Localisation actuelle';

  @override
  String get availableDrives => 'Disques disponibles';

  @override
  String get dataSection => 'Données';

  @override
  String get modeLabel => 'Mode';

  @override
  String get tapAZoneToChangeIt => 'Appuyez sur une zone pour la modifier.';

  @override
  String get supportTitle => 'Soutien';

  @override
  String enjoyingApp(String appName) {
    return 'Vous appréciez $appName?';
  }

  @override
  String donateBlurb(String appName) {
    return '$appName est gratuit et sans publicité. S\'il a trouvé sa place sur votre écran d\'accueil, un petit pourboire nous aide à le développer : nouvelles fonctionnalités, corrections et mises à jour plus rapides. Chaque contribution compte vraiment. Merci ! ♥';
  }

  @override
  String get upiIdCopied => 'Identifiant UPI copié';

  @override
  String get upiIndia => 'UPI · Inde';

  @override
  String get askBeforeJumpingSubtitle =>
      'Ouvrir une page ailleurs que là où vous vous êtes arrêté vous permet de consulter votre progression sans la modifier.';

  @override
  String get autoTrackSubtitle =>
      'Mettez à jour AniList, MyAnimeList et Simkl au fur et à mesure que vous regardez. L\'option « Off » vous permet toujours de suivre un titre manuellement.';

  @override
  String get closeConfirmationAsk => 'Demandez avant de quitter le joueur';

  @override
  String get closeConfirmationDirect => 'Sortez immédiatement';

  @override
  String get closeConfirmationDoubleBack =>
      'Appuyez deux fois sur la touche Retour pour quitter';

  @override
  String get autoSkipFillerSubtitle =>
      'Passez les scènes de remplissage en regardant l\'épisode suivant (anime uniquement).';

  @override
  String get playTrailersInHDSubtitle =>
      'Jusqu\'à 1080p si disponible ; sinon, la résolution standard est utilisée. Consomme davantage de données.';

  @override
  String get nativeTvPlayerSubtitle =>
      'Recommandé. Désactivez-le uniquement si vous préférez l\'ancien lecteur.';

  @override
  String get softwareAudioSubtitle =>
      'N\'activez cette fonction que si le son Dolby/DTS est muet — la connexion peut être instable sur certains téléviseurs.';

  @override
  String get playerInfoOff => 'Désactivé';

  @override
  String playerInfoFieldsCount(int count) {
    return '$count champs (ⓘ bouton)';
  }

  @override
  String downloadingPercent(int percent) {
    return 'Téléchargement en cours… $percent%';
  }

  @override
  String get tapToDownloadShaders =>
      'Appuyez pour télécharger les shaders (~0,8 Mo)';

  @override
  String get noOtherVideoAppsFound =>
      'Aucune autre application vidéo n\'a été trouvée. Installez MX Player, VLC, mpv, Just Player ou Next Player.';

  @override
  String get externalApp => 'Application externe';

  @override
  String get noSubsResumeSuffix => '· pas de sous-titres/CV';

  @override
  String get pickWhatShowsOverVideo =>
      'Choisissez ce qui s\'affiche par-dessus la vidéo (via les commandes). Un peu comme les « Statistiques pour geeks » de YouTube.';

  @override
  String get styledSubtitlesLibassSubtitlePlayback =>
      'Style .ass authentique : polices, positions, karaoké, panneaux. Idéal pour les animés. Applicable dès le prochain épisode.';

  @override
  String get subtitleStyleSubtitle =>
      'Police, couleur, contour, opacité, taille, position — avec aperçu en direct';

  @override
  String get keySavedOnlineSearchEnabled =>
      'Clé enregistrée — recherche en ligne activée';

  @override
  String get incognitoModeBlurb =>
      'Lorsque cette fonction est activée, les recherches, l\'historique des visionnages, le scrobbling des traqueurs et la présence sur Discord sont suspendus ; rien n\'est enregistré tant que vous ne l\'avez pas désactivée.';

  @override
  String get enableNsfwSourcesBody =>
      'Cette option affiche les sources marquées 18+ dans la liste et le sélecteur de sources. Activez-la uniquement si vous souhaitez accéder à du contenu pour adultes.';

  @override
  String get showNsfwAniyomiSourcesBody =>
      'Ceci indique que les extensions Aniyomi sont signalées comme étant réservées aux adultes (18+) dans la liste des sources et le sélecteur. N\'activez cette option que si vous souhaitez accéder à du contenu pour adultes.';

  @override
  String get sourcesMarked18Hidden =>
      'Les sources marquées 18+ restent masquées dans la liste des sources et le sélecteur de sources, sauf si cette option est activée.';

  @override
  String get syncProgressAsYouWatch =>
      'Synchronisez la progression pendant que vous regardez';

  @override
  String get connectionsBlurb =>
      'Synchronisez votre progression et l\'état de vos listes de visionnage avec vos comptes. Les animes se synchronisent avec les trois ; les films et les séries se synchronisent avec Simkl.';

  @override
  String get connectDiscord => 'Se connecter à Discord';

  @override
  String get signInSoYourStatusCanShow =>
      'Connectez-vous pour que votre statut apparaisse sur votre profil.';

  @override
  String get disconnectDiscordBody =>
      'La fonctionnalité Rich Presence s\'arrête et votre jeton est supprimé de cet appareil. Votre compte Discord reste inchangé ; vous pouvez vous reconnecter à tout moment.';

  @override
  String get discordPresenceBlurb =>
      'Affiche « Vous regardez <title> • Épisode N » (et votre navigation) sur votre profil Discord lorsque l\'application est ouverte. Utilise vos identifiants Discord, stockés uniquement sur cet appareil. Désactivez cette option à tout moment.';

  @override
  String get github => 'GitHub';

  @override
  String get telegram => 'Télégramme';

  @override
  String get accentColourBlurb =>
      'La couleur de surbrillance utilisée pour les boutons, les jetons, la progression et les éléments sélectionnés.';

  @override
  String get appIconBlurb =>
      'L\'icône sur votre écran d\'accueil. Hutatsu se ferme lorsque vous la modifiez ; Android doit alors remplacer l\'entrée du lanceur.';

  @override
  String useTheIcon(String label) {
    return 'Utilisez l\'icône $label  ?';
  }

  @override
  String get useTheIconBody =>
      'Hutatsu va se fermer pour permettre à Android d\'appliquer la nouvelle icône. Rouvrez-la ensuite depuis votre écran d\'accueil.\n\nSi Hutatsu se trouve dans un dossier ou le dock, vous devrez peut-être l\'y ajouter à nouveau.';

  @override
  String get animRise => 'Augmenter';

  @override
  String get animRiseDesc => 'Lève et s\'estompe';

  @override
  String get animFade => 'Disparaître';

  @override
  String get animFadeDesc => 'Apparition progressive, aucun mouvement';

  @override
  String get animZoom => 'Zoom';

  @override
  String get animZoomDesc => 'S\'agrandit au fur et à mesure qu\'il apparaît';

  @override
  String get usedInVerticalMode =>
      'Utilisé en mode vertical, où le chapitre forme une bande continue.';

  @override
  String get usedWhenPagesTurn =>
      'Utilisé lorsque les pages se tournent à gauche et à droite. En mode de lecture de droite à gauche, les deux zones de pagination s\'inversent.';

  @override
  String get openPullRequestOnGitHub =>
      'Ouvrez une demande de fusion sur GitHub et votre nom apparaîtra automatiquement ici.';

  @override
  String get onThisDevice => 'Sur cet appareil';

  @override
  String get newDownloadsSaveHere =>
      'Les nouveaux téléchargements sont enregistrés ici. Les téléchargements terminés restent à leur emplacement d\'origine.';

  @override
  String get torrentsOffWifiBlurb =>
      'Désactivé = les torrents fonctionnent uniquement en Wi-Fi (économie de données mobiles). Le streaming d\'un torrent consomme beaucoup de données.';

  @override
  String get everyControlIsOnABar => 'Chaque commande se trouve sur une barre.';

  @override
  String get nothingHereMoveControl =>
      'Rien ici — déplacez un contrôle avec Déplacer.';

  @override
  String get playerControlsHelp =>
      'Faites glisser pour réorganiser les éléments dans une barre. Utilisez Déplacer pour déplacer une commande. Les commandes masquées restent accessibles via le menu ⋮ Plus dans le lecteur.\n\nLes boutons Retour, Verrouiller et Paramètres sont fixes dans la barre supérieure, et le titre de l\'émission partage cette ligne ; plus vous ajoutez d\'éléments, moins le titre a de place.';

  @override
  String topBarFull(String label) {
    return '$label (complet)';
  }

  @override
  String get apiKeyLabel => 'Clé API';

  @override
  String secondsShort(int count) {
    return '${count}s';
  }

  @override
  String get gotIt => 'J\'ai compris';

  @override
  String signInToAction(String action) {
    return 'Connectez-vous à $action';
  }

  @override
  String get cloudBackupFailed =>
      'La sauvegarde dans le cloud a échoué. Vérifiez votre connexion internet ; si l’échec persiste, il se peut que le service de sauvegarde dans le cloud ne soit pas encore configuré.';

  @override
  String restoreFailed(String error) {
    return 'Échec de la restauration : $error';
  }

  @override
  String get noBackupFilesOnDevice =>
      'Aucun fichier de sauvegarde n\'a été trouvé sur cet appareil. Veuillez d\'abord en enregistrer un ou utiliser l\'option « Restaurer depuis le cloud ».';

  @override
  String get backupScreenBlurb =>
      'Sauvegardez vos sources, votre liste et vos paramètres — dans un fichier sur votre appareil ou sur votre compte Hutatsu. La restauration ne fait que rétablir les éléments ; elle ne supprime jamais ce que vous avez déjà enregistré.';

  @override
  String get includeInTheBackup => 'Inclure dans la sauvegarde';

  @override
  String get sourcesAndRepos => 'Sources et dépôts';

  @override
  String get installedSourcesAndRepoLinks =>
      'Sources installées et leurs liens de dépôt';

  @override
  String get libraryBundle => 'BIBLIOTHÈQUE';

  @override
  String get myListAndContinueWatching => 'Ma liste et continuer à regarder';

  @override
  String get appSettingsBundle => 'Paramètres de l\'application';

  @override
  String get notificationsBundle => 'Notifications';

  @override
  String get subscribedShowsAndNotifications =>
      'Subscribed shows and your notifications list';

  @override
  String get playerSubtitlesQualityPreferences =>
      'Lecteur, sous-titres, qualité et préférences';

  @override
  String lastCloudBackup(String when) {
    return 'Dernière sauvegarde dans le cloud : $when';
  }

  @override
  String get never => 'Jamais';

  @override
  String restoredColon(String names) {
    return 'Restauré : $names.';
  }

  @override
  String couldnTReinstall(String failures) {
    return 'Impossible de réinstaller :\n$failures';
  }

  @override
  String onLatestVersion(String versionSuffix) {
    return 'Vous utilisez la dernière version$versionSuffix.';
  }

  @override
  String get joinBetaUpdatesBody =>
      'Vous recevrez les versions préliminaires en avant-première. Elles peuvent être instables ; si l\'une d\'elles présente un dysfonctionnement, désactivez simplement cette option et vous reviendrez à la version stable lors de la prochaine mise à jour. Vous pouvez vous désinscrire à tout moment.';

  @override
  String get betaUpdateAvailable => 'Mise à jour bêta disponible';

  @override
  String get updateAvailable => 'Mise à jour disponible';

  @override
  String get startingInstaller => 'Démarrage de l\'installation…';

  @override
  String get couldnTOpenInstaller =>
      'Impossible d\'ouvrir le programme d\'installation. Activez l\'option « Installer des applications inconnues » pour Hutatsu dans les paramètres système, puis réessayez.';

  @override
  String get downloadFailedCheckConnection =>
      'Le téléchargement a échoué — vérifiez votre connexion et réessayez.';

  @override
  String get libraryIsntSavedReconnect =>
      'Votre bibliothèque n\'est pas encore enregistrée dans le cloud. La déconnexion la supprimera donc de cet appareil. Souhaitez-vous vous reconnecter pour la sauvegarder au préalable ?';

  @override
  String sessionExpiredEnterPassword(String account) {
    return 'Votre session a expiré. Veuillez saisir votre mot de passe pour vous reconnecter $account et synchroniser votre bibliothèque.';
  }

  @override
  String get yourAccount => 'Votre compte';

  @override
  String get reconnecting => 'Reconnexion...';

  @override
  String get wrongPassword => 'Mauvais mot de passe';

  @override
  String trackersSynced(String list) {
    return 'Suivis synchronisés : $list';
  }

  @override
  String signInOnDevice(String device) {
    return 'Se connecter sur $device?';
  }

  @override
  String get thisTV => 'cette télévision';

  @override
  String get announcements => 'Annonces';

  @override
  String get subscribedShows => 'Émissions auxquelles je suis abonné';

  @override
  String get noNotificationsYet =>
      'Aucune notification pour le moment.\n\nAppuyez sur la cloche d\'une émission pour être averti(e) de la sortie d\'un nouvel épisode.';

  @override
  String get hostBadge => 'Hôte';

  @override
  String controlGivenTo(String name) {
    return 'Contrôle donné à $name';
  }

  @override
  String get youReTheHost => 'Vous êtes l\'hôte';

  @override
  String couldnTCreateParty(String error) {
    return 'Impossible de créer le groupe : $error';
  }

  @override
  String get series => 'Série';

  @override
  String get movie => 'Film';

  @override
  String epWithTime(String episode, String time) {
    return 'Ep $episode · $time';
  }

  @override
  String chooseChapterSemantic(String title, String subtitle) {
    return '$title, $subtitle. Choisissez un chapitre';
  }

  @override
  String chapterProgress(int current, int total) {
    return 'Chapitre $current / $total';
  }

  @override
  String chapterNumber(int number) {
    return 'Chapitre $number';
  }

  @override
  String activeSourceColon(String name) {
    return 'Source active : $name';
  }

  @override
  String settingsSemantic(String name) {
    return '$name, paramètres';
  }

  @override
  String get enterTheCodeShownOnTV =>
      'Saisissez le code affiché sur votre téléviseur.';

  @override
  String get codeNotFoundExpired =>
      'Ce code est introuvable — il a peut-être expiré.';

  @override
  String get alsoSendTrackers =>
      'Veuillez également envoyer vos trackers (AniList, MyAnimeList, Simkl).';

  @override
  String get scrollRowsOrSearch =>
      'Faites défiler les lignes sur la page d\'accueil ou appuyez sur Rechercher en bas.';

  @override
  String get openTitleAndPlay =>
      'Ouvrez un titre et appuyez sur Lecture. Pour une série, sélectionnez d\'abord un épisode.';

  @override
  String get switchSourceAtTop =>
      'Appuyez sur le nom de la source en haut et passez à une autre source.';

  @override
  String get tapDownloadForOffline =>
      'Sur un titre, appuyez sur Télécharger — regardez-le plus tard dans Téléchargements.';

  @override
  String get faqSourceNotWorkingQ => 'Une source ne fonctionne pas ?';

  @override
  String get faqSourceNotWorkingA =>
      'Les sources sont temporaires. Changez de source en haut de la page ou consultez Paramètres → État des sources.';

  @override
  String get faqSubOrDubQ => 'Sous-titres ou doublage ?';

  @override
  String get faqSubOrDubA =>
      'Utilisez l\'option Sub/Dub sur un titre d\'anime.';

  @override
  String get faqDownloadsQ => 'Où sont mes téléchargements ?';

  @override
  String get faqDownloadsA =>
      'Paramètres → Téléchargements — regardez-les hors ligne à tout moment.';

  @override
  String get resetPasswordBody =>
      'Saisissez l\'adresse e-mail de votre compte et nous vous enverrons un lien pour définir un nouveau mot de passe.';

  @override
  String get couldnTSignIn => 'Impossible de se connecter';

  @override
  String get aniyomi => 'Aniyomi';

  @override
  String get mihon => 'Mihon';

  @override
  String get tsundoku => 'Tsundoku';

  @override
  String get ireader => 'IReader';

  @override
  String get lnreader => 'Lecteur LN';

  @override
  String get cloudStream => 'Flux cloud';

  @override
  String installedCount(int count) {
    return '$count installé';
  }

  @override
  String installedName(String name) {
    return 'Installé $name';
  }

  @override
  String uninstalledName(String name) {
    return 'Désinstallé $name';
  }

  @override
  String removedName(String name) {
    return 'Supprimé $name';
  }

  @override
  String updatedName(String name) {
    return ' ${name}mis à jour ';
  }

  @override
  String installFailed(String error) {
    return 'L\'installation a échoué : $error';
  }

  @override
  String uninstallFailed(String error) {
    return 'Échec de la désinstallation : $error';
  }

  @override
  String removeFailed(String error) {
    return 'Échec de la suppression : $error';
  }

  @override
  String updateFailed(String error) {
    return 'Échec de la mise à jour : $error';
  }

  @override
  String checkFailed(String error) {
    return 'Échec de la vérification : $error';
  }

  @override
  String failedToAddRepo(String error) {
    return 'Échec de l\'ajout du dépôt : $error';
  }

  @override
  String uninstallNameQuestion(String name) {
    return 'Désinstaller $name?';
  }

  @override
  String removeNameQuestion(String name) {
    return 'Supprimer $name?';
  }

  @override
  String updateNameToVersion(String name, String version) {
    return '$name, mise à jour vers v$version';
  }

  @override
  String updateArrowVersion(String version) {
    return 'Mise à jour → v$version';
  }

  @override
  String get repoBaseUrl => 'URL de base du dépôt';

  @override
  String get repoBaseUrlHint => 'https://.../repo';

  @override
  String get pluginIndexUrl => 'URL de l\'index des plugins';

  @override
  String get pluginIndexUrlHint => 'https://.../plugins.min.json';

  @override
  String get manifestUrl => 'URL du manifeste';

  @override
  String get manifestUrlHint => 'https://.../index.json';

  @override
  String get repoUrl => 'URL du dépôt';

  @override
  String get repoUrlHint => 'https://.../repo.json';

  @override
  String get repoUrlOrShortcodeHint => 'Repository URL or shortcode';

  @override
  String get customNameOptional => 'Nom personnalisé (facultatif)';

  @override
  String get leaveBlankToUseRepo => 'Laissez vide pour utiliser le dépôt';

  @override
  String get alreadyInstalledSourcesStay =>
      'Les sources déjà installées depuis ce dépôt restent installées.';

  @override
  String get alreadyInstalledExtensionsStay =>
      'Les extensions déjà installées depuis ce dépôt restent installées.';

  @override
  String updateAllCount(int count) {
    return 'Mettre à jour tout ($count)';
  }

  @override
  String updatedSourcesCount(int done, String suffix) {
    return 'Source mise à jour $done $suffix';
  }

  @override
  String get slow => 'Lent';

  @override
  String get noResults => 'Aucun résultat';

  @override
  String get timedOut => 'Délai d\'attente dépassé';

  @override
  String get blocked => 'BLOQUÉ';

  @override
  String get notUsable => 'Inutilisable';

  @override
  String get openThisSource => 'Ouvrez cette source';

  @override
  String nameRemovedFromSearch(String name) {
    return '$name supprimé de la recherche';
  }

  @override
  String connectLabel(String label) {
    return 'Connecter $label';
  }

  @override
  String scanToLogInWith(String label) {
    return 'Scannez le code\n$label pour vous connecter dans votre navigateur.';
  }

  @override
  String get anilist => 'Liste d\'animaux';

  @override
  String get myAnimeList => 'MyAnimeList';

  @override
  String get simkl => 'Simkl';

  @override
  String get code => 'Code';

  @override
  String get signInToBackUpToCloud => 'retour au cloud';

  @override
  String get signInToRestoreFromCloud => 'restaurer à partir du cloud';

  @override
  String get signInToUseThis => 'utilisez ceci';

  @override
  String get enabled => 'Activé';

  @override
  String get disabled => 'Désactivé';

  @override
  String sourcesCount(int count) {
    return '$count sources';
  }

  @override
  String removeRepoSemantic(String name) {
    return '$name, supprimer le dépôt';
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
    return 'sources$name, $count ';
  }

  @override
  String repoRefreshSemantic(String name) {
    return '$name, rafraîchir';
  }

  @override
  String repoUpdateAllSemantic(String name, int count) {
    return '$name, mettre à jour tout ($count)';
  }

  @override
  String repoRemoveSemantic(String name) {
    return '$name, supprimer';
  }

  @override
  String sourceUpdateSemantic(String name) {
    return '$name, mise à jour';
  }

  @override
  String sourceUninstallSemantic(String name) {
    return '$name, désinstaller';
  }

  @override
  String sourceInstallSemantic(String name) {
    return '$name, installer';
  }

  @override
  String sourceSettingsSemantic(String name) {
    return '$name, paramètres';
  }

  @override
  String sourceRemoveSemantic(String name) {
    return '$name, supprimer';
  }

  @override
  String sourceEnabledSemantic(String name, String state) {
    return '$name, $state';
  }

  @override
  String titleInstalledCount(String title, int count) {
    return '$title, $count installés';
  }

  @override
  String titleCheckUpdatesSemantic(String title) {
    return '$title, vérifier les mises à jour';
  }

  @override
  String titleRemoveRepoSemantic(String title) {
    return '$title, supprimer le dépôt';
  }

  @override
  String titleApplyUpdatesSemantic(String title, String what) {
    return '$title, appliquer $what';
  }

  @override
  String get oneUpdate => '1 mise à jour';

  @override
  String nUpdates(int count) {
    return '$count mises à jour';
  }

  @override
  String percentRead(int percent) {
    return '$percent% lire';
  }

  @override
  String get couldntLoadDownloadOptions =>
      'Impossible de charger les options de téléchargement';

  @override
  String selectedEpisodesOfTotal(int selected, int total) {
    return '$selected sur $total épisodes';
  }

  @override
  String episodeSemantic(int number) {
    return 'Épisode $number';
  }

  @override
  String get textColour => 'Couleur du Texte';

  @override
  String get textOpacity => 'Opacité du texte';

  @override
  String get outlineStyle => 'Style contour';

  @override
  String get ownStylingKept =>
      'Les sous-titres qui ont leur propre style le conservent tant que les sous-titres stylisés sont activés';

  @override
  String get outlineColour => 'Couleur du contour';

  @override
  String get outlineWidth => 'Largeur du contour';

  @override
  String get positionTop => 'Haut';

  @override
  String get positionBottom => 'Bas';

  @override
  String get subtitleSize => 'Taille';

  @override
  String get colourWhite => 'Blanc';

  @override
  String get colourYellow => 'Jaune';

  @override
  String get colourGreen => 'Vert';

  @override
  String get colourRed => 'Rouge';

  @override
  String get colourBlack => 'Noir';

  @override
  String get tapToDownloadFont => 'Appuyez pour télécharger';

  @override
  String get subtitleOutlineNone => 'Aucun';

  @override
  String get subtitleOutlineSoft => 'Ombre douce';

  @override
  String get subtitleOutlineOutline => 'Contour';

  @override
  String get subtitleOutlineBold => 'Contour gras';

  @override
  String get subtitleOutlineShadow => 'Ombre portée';

  @override
  String get subtitleOutlineGlow => 'Briller';

  @override
  String noSubtitlesFoundFor(String query) {
    return 'Aucun sous-titre trouvé pour \"$query\".';
  }

  @override
  String searchFailedWithError(String error) {
    return 'Échec de la recherche : $error';
  }

  @override
  String downloadFailedWithError(String error) {
    return 'Échec du téléchargement : $error';
  }

  @override
  String decreaseDelay(String label) {
    return 'Diminuer $label';
  }

  @override
  String increaseDelay(String label) {
    return 'Augmenter $label';
  }

  @override
  String alignedDelay(String offset) {
    return 'Aligné $offset';
  }

  @override
  String get subtitleSyncVoiceCaptured =>
      'Voix enregistrée ✓ — lancez la lecture jusqu\'à l\'affichage des sous-titres, puis appuyez sur « Sous-titres affichés ». (Vous pouvez fermer cette fenêtre entre-temps.)';

  @override
  String get subtitleSyncTextCaptured =>
      'Sous-titre capturé ✓ — appuyez maintenant sur Voix entendue lorsque vous entendez la ligne.';

  @override
  String get subtitleSyncHint =>
      'Synchronisation automatique : appuyez lorsque vous entendez une réplique, puis lorsque son sous-titre apparaît.';

  @override
  String get voiceHeard => 'Voix entendue';

  @override
  String get subtitleSeen => 'Sous-titre visible';

  @override
  String get contrast => 'Contraste';

  @override
  String get saturation => 'Saturation';

  @override
  String get gamma => 'Gamma';

  @override
  String get hue => 'Teinté';

  @override
  String get drm => 'DRM';

  @override
  String get sourceFallback => 'Source';

  @override
  String get expandAll => 'Développer tout';

  @override
  String downloadedSummary(int count, String size) {
    return '$count téléchargés · $size';
  }

  @override
  String ofTotalDownloaded(int done, int total) {
    return '$done sur  $total';
  }

  @override
  String episodesDownloadedOfTotal(int done, int total) {
    return '$done sur $total téléchargé';
  }

  @override
  String removeAllEpisodesOfShow(int count, String title) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count episodes',
      one: '1 episode',
    );
    return 'Supprimer tout $_temp0 de \"$title\" de cet appareil ?';
  }

  @override
  String get mangaChaptersYouDownloadAppearHere =>
      'Les chapitres de manga que vous téléchargez apparaissent ici';

  @override
  String get parallelDownloadsSubtitle =>
      'Combien d\'épisodes sont téléchargés simultanément ? Les chapitres sont toujours téléchargés un par un.';

  @override
  String get connectionsPerDownloadSubtitle =>
      'Connexions entre segments utilisées par un épisode et pages chargées simultanément dans un chapitre. Plus la valeur est élevée, plus le traitement est rapide et plus les données sont chargées simultanément.';

  @override
  String get savingToYourFolder => 'Enregistrement dans votre dossier…';

  @override
  String get notAvailableOfflineYet => 'Pas encore disponible hors ligne';

  @override
  String get downloadFileGone =>
      'That file is gone — it may have been deleted outside the app';

  @override
  String get downloadQueued => 'En file d\'attente';

  @override
  String get downloadPreparing => 'Préparation…';

  @override
  String get downloadFinalizing => 'Processing…';

  @override
  String downloadPausedProgress(int percent) {
    return 'En pause · $percent%';
  }

  @override
  String downloadProgressPercent(int percent) {
    return '$percent%';
  }

  @override
  String downloadProgressPercentOfSize(int percent, String size) {
    return '$percent% de $size';
  }

  @override
  String get downloadCanceled => 'Annulé';

  @override
  String get downloadFailedStatus => 'ÉCHOUÉ';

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
    return '$speed Mo/s';
  }

  @override
  String downloadSpeedKbps(int speed) {
    return '$speed Ko/s';
  }

  @override
  String episodeWithTitleDot(int number, String title) {
    return 'E$number · $title';
  }

  @override
  String get mangaDownloads => 'Téléchargements de mangas';

  @override
  String get novelDownloads => 'Téléchargements de romans';

  @override
  String get downloadingSection => 'Téléchargement';

  @override
  String stopAllCount(int count) {
    return 'Arrêter tout ($count)';
  }

  @override
  String clearFailedCount(int count) {
    return 'Échec de la suppression ($count)';
  }

  @override
  String stopDownloadingBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count queued chapters',
      one: '1 queued chapter',
    );
    return 'Annuler $_temp0. Les chapitres déjà téléchargés sont conservés.';
  }

  @override
  String clearedFailedCount(int count) {
    return 'Effacement $count échec';
  }

  @override
  String chapterPagesProgress(int done, int total) {
    return '$done/$total pages';
  }

  @override
  String showTitleQueued(String title) {
    return '$title · En file d\'attente';
  }

  @override
  String showTitleDownloading(String title) {
    return '$title · Téléchargement…';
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
    return 'Supprimer tout $_temp0 de \"$title\" de cet appareil ?';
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
  String get deleteAllEpisodesTooltip => 'Supprimer tous les épisodes';

  @override
  String get deleteAllChaptersTooltip => 'Supprimer tous les chapitres';

  @override
  String get cancelDownloadTooltip => 'Annuler';

  @override
  String get removeDownloadTooltip => 'Retirer';

  @override
  String get positionLabel => 'Position';

  @override
  String get relativeTomorrow => 'Demain';

  @override
  String get scheduleSlotMorning => 'Matin';

  @override
  String get scheduleSlotAfternoon => 'Après-midi';

  @override
  String get scheduleSlotEvening => 'Soirée';

  @override
  String get scheduleSlotLateNight => 'Tard dans la nuit';

  @override
  String get nothingAiringOnThisDay => 'Rien de diffusé aujourd\'hui.';

  @override
  String get nothingReleasingOnThisDay => 'Aucune sortie prévue aujourd\'hui.';

  @override
  String get noneOfFollowedAirOnThisDay =>
      'Aucun des animes que vous suivez n\'est diffusé aujourd\'hui.';

  @override
  String get scheduleAired => 'Diffusé';

  @override
  String get scheduleLive => '● EN DIRECT';

  @override
  String get scheduleSoon => 'Bientôt';

  @override
  String scheduleInHours(int hours) {
    return 'dans ${hours}h';
  }

  @override
  String scheduleInDays(int days) {
    return 'dans ${days}d';
  }

  @override
  String scheduleCountDot(int count, String noun) {
    return '· $count $noun';
  }

  @override
  String get scheduleNounAiring => 'Aération';

  @override
  String get scheduleNounReleasing => 'Libération';

  @override
  String seriesWithDate(String date) {
    return 'Série · $date';
  }

  @override
  String movieWithDate(String date) {
    return 'Film · $date';
  }

  @override
  String todayWithDate(String date) {
    return 'Aujourd\'hui, $date';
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
      'Collez l\'URL de base du dépôt ; l\'application trouvera automatiquement son fichier index. Un lien direct vers index.pb ou index.json fonctionne également.';

  @override
  String get pasteRepoBaseUrlTsundoku =>
      'Collez l\'URL de base du dépôt — l\'app trouve son fichier d\'index. Un lien direct vers index.pb ou index.json fonctionne aussi.';

  @override
  String get pasteRepoBaseUrlIReader =>
      'Collez l\'URL de base du dépôt — l\'application trouve son index.min.json elle-même. Un lien direct vers index.min.json fonctionne aussi.';

  @override
  String get pasteRepoBaseUrlAniyomi =>
      'Collez l\'URL de base du dépôt — l\'application ajoute automatiquement « /index.min.json ».';

  @override
  String get pasteRepoBaseUrlAniyomiTv =>
      'Collez l\'URL de base du dépôt — l\'application ajoute automatiquement « /index.min.json ».';

  @override
  String get pasteRepoIndexJsonUrl =>
      'Collez l\'URL du fichier index.json du dépôt — le fichier JSON qui répertorie toutes les sources du dépôt, et non l\'URL d\'un seul fichier .js de fournisseur.';

  @override
  String get pasteRepoIndexJsonUrlShort =>
      'Collez l\'URL du fichier index.json du dépôt.';

  @override
  String get pasteCloudStreamRepoUrlFull =>
      'Collez l\'URL d\'un dépôt CloudStream — l\'application chargera toutes les sources qu\'elle répertorie.';

  @override
  String get youCanAddRepoBackLater =>
      'Vous pouvez rajouter le dépôt plus tard.';

  @override
  String get failedToLoad => 'Échec du chargement';

  @override
  String failedToLoadError(String error) {
    return 'Échec du chargement : $error';
  }

  @override
  String get noSourceLoaded =>
      'Aucune source chargée — l\'extension est peut-être incompatible ou le téléchargement a échoué.';

  @override
  String get repoAdded => 'Dépôt ajouté.';

  @override
  String repoAddedWithSources(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'sources',
      one: 'source',
    );
    return 'Dépôt ajouté — $count $_temp0';
  }

  @override
  String repoAddedWithSourcesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'sources',
      one: 'source',
    );
    return 'Dépôt ajouté — $count $_temp0 disponibles. Installez ceux que vous souhaitez.';
  }

  @override
  String get upToDate => 'À jour';

  @override
  String updatedNSources(int count) {
    return 'Source(s) mise(s) à jour $count ';
  }

  @override
  String get enterManifestUrl => 'Saisissez l\'URL du manifeste.';

  @override
  String get approve => 'Approuver';

  @override
  String get changePhoto => 'Changer la photo';

  @override
  String get typingIsAPain => 'Taper au clavier, c\'est pénible ?';

  @override
  String get dontHaveAnAccount => 'Vous n\'avez pas de compte ?';

  @override
  String get signUp => 'S\'inscrire';

  @override
  String get resetLinkSent =>
      'Lien de réinitialisation envoyé — vérifiez votre boîte mail (et vos spams).';

  @override
  String get codeExpired => 'Code expiré';

  @override
  String get somethingWentWrong => 'Quelque chose s\'est mal passé';

  @override
  String get pairingCodeTimedOut =>
      'Le code d\'appairage a expiré. Veuillez en obtenir un nouveau.';

  @override
  String get couldntStartPairing =>
      'Impossible de démarrer l\'appairage — vérifiez votre connexion.';

  @override
  String get approvalFailed => 'L\'approbation a échoué. Veuillez réessayer.';

  @override
  String get pickAtLeastOneTracker =>
      'Choisissez au moins un traceur connecté.';

  @override
  String get sendFailedTryAgain => 'L\'envoi a échoué. Veuillez réessayer.';

  @override
  String get signUpFailed => 'L\'inscription a échoué.';

  @override
  String get invalidEmailOrPassword => 'Email ou mot de passe invalide';

  @override
  String get authenticationFailed => 'L\'authentification a échoué';

  @override
  String get couldNotReconnect => 'Impossible de se reconnecter';

  @override
  String get couldntUpdatePhoto => 'Impossible de mettre à jour la photo';

  @override
  String welcomeToApp(String appName) {
    return 'Bienvenue à $appName';
  }

  @override
  String onboardingTvSubtitle(String appName) {
    return '$appName contient des sources intégrées : le contenu est prêt immédiatement. Vous pouvez ajouter d\'autres dépôts à tout moment depuis Paramètres → Fournisseurs.';
  }

  @override
  String get onboardingBuiltInReady =>
      'Les sources intégrées sont prêtes à regarder, lire et écouter';

  @override
  String get onboardingAddMoreAnytime =>
      'Ajoutez d\'autres dépôts quand vous voulez';

  @override
  String get onboardingManageProviders =>
      'Gérez les sources à tout moment depuis Paramètres → Fournisseurs';

  @override
  String get providersWaitingInSettings =>
      'Ajoutez une source maintenant, ou jetez d\'abord un coup d\'œil : la section « Fournisseurs » est toujours disponible dans les Paramètres.';

  @override
  String get bufferSizeLow => 'Faible (32 Mo) — faible RAM / TV';

  @override
  String get bufferSizeDefault => 'Par défaut (128 Mo)';

  @override
  String get bufferSizeHigh => 'Haute qualité (512 Mo) — plus fluide';

  @override
  String get bufferLengthLow => 'Faible (15 s) — faible RAM / TV';

  @override
  String get bufferLengthDefault => 'Par défaut (60 s)';

  @override
  String get bufferLengthHigh => 'Élevé (120 s) — plus fluide';

  @override
  String get bufferLengthMax => 'Max (300 s) — le plus long';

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
    return 'Aucune extension ne correspond à \"$query\".';
  }

  @override
  String noCloudStreamReposAddedYetTap(String add) {
    return 'Aucun dépôt CloudStream n\'a encore été ajouté.\n\nAppuyez sur $add pour en ajouter un.';
  }

  @override
  String noCloudStreamReposAddedYetPress(String add) {
    return 'Aucun dépôt CloudStream n\'a encore été ajouté.\n\nAppuyez sur $add pour en ajouter un.';
  }

  @override
  String noProvidersMatchQuery(String query) {
    return 'Aucun fournisseur ne correspond à \"$query\".';
  }

  @override
  String noInstalledProvidersMatchQuery(String query) {
    return 'Aucun fournisseur installé ne correspond à \"$query\".';
  }

  @override
  String noReposAddedYetTap(String add) {
    return 'Aucun dépôt ajouté pour le moment.\n\nAppuyez sur $add pour en ajouter un.';
  }

  @override
  String noReposAddedYetPress(String add) {
    return 'Aucun dépôt ajouté pour le moment.\n\nAppuyez sur $add pour en ajouter un.';
  }

  @override
  String get showingEveryInstalledProvider =>
      'Afficher tous les fournisseurs installés';

  @override
  String get showingMangaNovelProviders =>
      'Affichage des fournisseurs de mangas et de romans';

  @override
  String get mangaNovelOnly => 'Manga et roman uniquement';

  @override
  String get showAllProviders => 'Afficher tout';

  @override
  String get noMangaNovelProvidersInstalled =>
      'Aucun fournisseur de mangas/romans installé.';

  @override
  String alreadyInstalledSourcesFromRepoStay(String name) {
    return 'Les sources déjà installées depuis «$name» restent installées.';
  }

  @override
  String get pluginIndexPasteHelp =>
      'Collez l\'URL d\'un index de plugins — un tableau JSON d\'entrées de plugins (id, nom, site, langue, version, url, iconUrl).';

  @override
  String get loadingTrailer => 'Chargement de la remorque…';

  @override
  String get trailerUnavailable => 'Bande-annonce indisponible';

  @override
  String get decoderHardwareRecommended => 'Matériel+ (recommandé)';

  @override
  String get decoderHardwareFaster => 'Matériel (plus rapide)';

  @override
  String get decoderSoftwareCompatible => 'Logiciel (le plus compatible)';

  @override
  String get decoderAuto => 'Auto';

  @override
  String get rendererAutoRecommended => 'Automatique (recommandé)';

  @override
  String get rendererGpuStandard => 'GPU — moteur de rendu standard';

  @override
  String get rendererGpuNextExperimental => 'GPU Next — Vulkan, expérimental';

  @override
  String get rendererMediacodecEmbed =>
      'Intégration MediaCodec — corrige les problèmes de vidéo noire';

  @override
  String get shaderStyleSharpenClean => 'Sharpen — sources 1080p propres';

  @override
  String get shaderStyleDeblurSoft => 'Défloutage — sources floues / douces';

  @override
  String get shaderStyleDenoiseGrainy => 'Débruitage — granuleux / compressé';

  @override
  String get shaderTierMidLight =>
      'Carte graphique de milieu de gamme — légère et fluide';

  @override
  String get shaderTierHighHeavy =>
      'Carte graphique haut de gamme — plus lourde, plus performante';

  @override
  String get closeConfirmDoubleBackLabel =>
      'Retour arrière — appuyez deux fois sur la touche retour pour quitter';

  @override
  String get closeConfirmAskLabel =>
      'Confirmation de fermeture — demandez avant de partir';

  @override
  String get closeConfirmExitImmediatelyLabel =>
      'Fermer directement — sortir immédiatement';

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
  String get danmakuComments => 'Commentaires danmaku';

  @override
  String get danmakuCommentsSubtitle =>
      'Commentaires défilants sur la vidéo. Désactivé par défaut ; jamais affiché pour les profils Enfants ni en mode incognito.';

  @override
  String get danmakuCommentsUnavailableSubtitle =>
      'Indisponible pour les profils Enfants, en mode incognito ou avant le chargement de votre profil.';

  @override
  String get danmakuNoSourceSubtitle =>
      'Aucune source de commentaires n\'est encore disponible, le danmaku ne peut donc pas être activé.';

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
  String get bufferSectionPrefetch => 'Préchargement & pré-mise en cache';

  @override
  String get cacheNextEpisodeEarly => 'Cache next episode early';

  @override
  String get cacheNextEpisodeEarlyDescription =>
      'Get the next episode ready near the end of this one so it starts faster. Uses a little data.';

  @override
  String nextUpHeader(int seconds) {
    return 'À SUIVRE · ${seconds}s';
  }

  @override
  String nextUpEpisodePrefix(String number) {
    return 'Ép $number';
  }

  @override
  String get nextEpisodeCountdown => 'Compte à rebours de l\'épisode suivant';

  @override
  String get showNextEpisodePopup => 'Afficher la fenêtre Épisode suivant';

  @override
  String get showNextEpisodePopupDescription =>
      'Show a countdown card near the end of an episode, before the next one starts. Needs autoplay next.';

  @override
  String remainingMinutesLeft(int minutes) {
    return 'reste ${minutes}m';
  }

  @override
  String remainingHoursMinutesLeft(int hours, int minutes) {
    return 'reste ${hours}h ${minutes}m';
  }

  @override
  String remainingHoursLeft(int hours) {
    return 'reste ${hours}h';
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
  String get suggestedRepositories => 'Dépôts suggérés';

  @override
  String get suggestedRepoAlreadyAdded => 'Ajouté';

  @override
  String get suggestedRepoContainsNsfw => 'Contient du 18+';

  @override
  String get suggestedRepoNsfwUnmarked => '18+ non marqué';

  @override
  String get suggestedKindStreaming => 'Streaming';

  @override
  String get suggestedKindManga => 'Manga';

  @override
  String get suggestedKindNovel => 'Roman';

  @override
  String get suggestedGroupIndonesia => 'Indonésien';

  @override
  String get suggestedGroupArabic => 'Arabe';

  @override
  String get suggestedGroupFrench => 'Français';

  @override
  String get suggestedGroupItalian => 'Italien';

  @override
  String get suggestedGroupGerman => 'Allemand';

  @override
  String get suggestedGroupUkrainian => 'Ukrainien';

  @override
  String get suggestedGroupTurkish => 'Turc';

  @override
  String get suggestedGroupPortuguese => 'Portugais';

  @override
  String get suggestedGroupSpanish => 'Espagnol';

  @override
  String get suggestedGroupHindi => 'Hindi';

  @override
  String get suggestedGroupBengali => 'Bengali';

  @override
  String get suggestedGroupNordic => 'Nordique';

  @override
  String get suggestedGroupGeneral => 'Général';

  @override
  String get suggestedGroupSpecial => 'Spécial';

  @override
  String get suggestedAddons => 'Extensions suggérées';

  @override
  String get suggestedStremioFunctionCatalog => 'Catalogues';

  @override
  String get suggestedStremioFunctionStream => 'Flux';

  @override
  String get suggestedStremioFunctionSubtitles => 'Sous-titres';

  @override
  String get suggestedStremioFunctionMeta => 'Métadonnées';

  @override
  String get suggestedStremioConfigurable => 'Configurable';

  @override
  String get suggestedStremioFreemium => 'Freemium';

  @override
  String get suggestedStremioPrivacyNote =>
      'Les extensions voient vos requêtes et votre adresse IP. N\'installez que des extensions de confiance.';

  @override
  String get suggestedGroupVietnamese => 'Vietnamien';

  @override
  String get suggestedRepoCheckAvailability => 'Vérifier la disponibilité';

  @override
  String get suggestedRepoChecking => 'Vérification…';

  @override
  String get suggestedRepoAvailable => 'Disponible';

  @override
  String get suggestedRepoUnavailable => 'Indisponible';

  @override
  String get suggestedRepoAvailabilityUnknown => 'Disponibilité inconnue';

  @override
  String get communityExtensionsTitle => 'Extensions communautaires';

  @override
  String get communityExtensionsUnverifiedNotice =>
      'Non vérifiées : les extensions communautaires ne sont pas contrôlées par Hutatsu et ne s\'installent jamais automatiquement. Téléchargez et installez seulement celles que vous choisissez, une par une.';

  @override
  String get communityExtensionUnverified => 'Non vérifiée';

  @override
  String get communityExtensionDownloadInstall => 'Télécharger et installer';

  @override
  String communityExtensionConfirmTitle(String name) {
    return 'Installer $name ?';
  }

  @override
  String get communityExtensionConfirmBody =>
      'Cette extension communautaire n\'est pas vérifiée. Hutatsu a seulement vérifié l\'empreinte de son paquet, la cohérence de signature et une analyse de base. Continuez seulement si vous faites confiance à son dépôt source.';

  @override
  String get communityCatalogFailed =>
      'Impossible de charger le catalogue communautaire.';

  @override
  String get communityCatalogEmpty =>
      'Aucune extension communautaire à afficher.';

  @override
  String get communityCatalogHidden =>
      'Les extensions communautaires ne sont pas disponibles pour ce profil.';

  @override
  String communityQuarantinedCount(int count) {
    return '$count en quarantaine après l\'analyse de base';
  }

  @override
  String communityHiddenNsfwCount(int count) {
    return '$count masquées par le filtre 18+';
  }

  @override
  String get communityBlockScanPending => 'En attente de l\'analyse de base';

  @override
  String get communityBlockSignerChanged =>
      'Clé de signature modifiée — installation bloquée';

  @override
  String get communityBlockSignerUnchecked =>
      'Cohérence de signature pas encore vérifiée';

  @override
  String get communityBlockHashMissing =>
      'Empreinte du paquet manquante — installation bloquée';

  @override
  String get communityBlockInstallerUnavailable =>
      'Programme d\'installation pas encore disponible';

  @override
  String get communityBlockNsfw => 'Masqué par le filtre 18+';

  @override
  String get communityScanPassed => 'Analyse de base réussie';

  @override
  String get communityHashPresent => 'Empreinte indiquée';

  @override
  String get communitySignerConsistent => 'Signature cohérente';

  @override
  String get nuvioPlugins => 'Plugins Nuvio';

  @override
  String get nuvioAddRepository => 'Ajouter un dépôt';

  @override
  String get nuvioRepositoryUrl => 'URL du manifeste du dépôt';

  @override
  String get nuvioPrivacyNote =>
      'Les scrapers Nuvio sont du code tiers. Ils ne s\'exécutent que lorsque vous les activez, voient les titres que vous lisez et peuvent contacter leurs propres serveurs. N\'activez que des scrapers de confiance.';

  @override
  String get nuvioScrapersEnabled => 'Activer les scrapers Nuvio';

  @override
  String get nuvioNoRepositories =>
      'Aucun dépôt pour le moment. Ajoutez-en un pour commencer.';

  @override
  String get nuvioRepositoryAdded => 'Dépôt ajouté';

  @override
  String get nuvioRepositoryRemoved => 'Dépôt supprimé';

  @override
  String get nuvioRepositoryRefreshed => 'Dépôt actualisé';

  @override
  String get nuvioDisabledByRepository => 'Désactivé par le dépôt';

  @override
  String get nuvioLimited => 'Limité';

  @override
  String get nuvioOwnSettingsUnsupported =>
      'Réglages propres pas encore pris en charge';

  @override
  String get nuvioRequestFailed => 'Échec de la demande Nuvio';

  @override
  String get nuvioInstallInvalidUrl =>
      'Saisissez une URL de manifeste https publique.';

  @override
  String get nuvioInstallNoUsableScrapers =>
      'Ce manifeste ne répertorie aucun scraper utilisable.';

  @override
  String get nuvioInstallScraperDisabled =>
      'Ce scraper est désactivé par son dépôt.';

  @override
  String get nuvioInstallNotManifest =>
      'Cette URL n\'a pas renvoyé de manifeste de plugin Nuvio.';

  @override
  String get nuvioInstallNotRepositoryManifest =>
      'Cette URL n\'est pas un manifeste de dépôt de plugins Nuvio.';

  @override
  String get nuvioInstallStremioManifest =>
      'Cette URL n\'est pas un manifeste de dépôt de plugins Nuvio. Les manifestes d\'extensions de type Stremio appartiennent aux extensions Stremio.';

  @override
  String get nuvioInstallOnlyPublicHttps =>
      'Seules les URL https publiques peuvent être ajoutées.';

  @override
  String get nuvioInstallRateLimited =>
      'L\'hôte limite le débit des requêtes. Réessayez plus tard.';

  @override
  String get nuvioInstallTimedOut => 'La requête a expiré.';

  @override
  String get nuvioInstallFileTooLarge => 'Ce fichier est trop volumineux.';

  @override
  String nuvioInstallHttpStatus(int status) {
    return 'L\'hôte a répondu HTTP $status.';
  }

  @override
  String get nuvioInstallRequestFailed => 'La requête a échoué.';

  @override
  String get nuvioInstallTooManyRedirects => 'Trop de redirections.';

  @override
  String get hayaseInstallNotIndex =>
      'Cette URL n\'a pas renvoyé d\'index d\'extensions Hayase.';

  @override
  String get hayaseInstallInvalidUrl =>
      'Saisissez une URL publique https d\'index Hayase.';

  @override
  String hayaseInstallNoSupportedFiltered(int count) {
    return 'Cet index ne liste aucune extension prise en charge ($count filtrées : seules les extensions torrent sont prises en charge ; NZB, sous-titres et WebSeed ne le sont pas).';
  }

  @override
  String get hayaseInstallNoSupported =>
      'Cet index ne liste aucune extension prise en charge.';

  @override
  String get hayaseInstallRefreshKept =>
      'Cet index n\'a pas pu être actualisé ; la copie installée a été conservée.';

  @override
  String get hayaseInstallRepositoryRemoved => 'Ce dépôt a été supprimé.';

  @override
  String get hayaseInstallExtensionGone =>
      'Cette extension n\'est plus dans le dépôt.';

  @override
  String get hayaseInstallFlaggedToggleOff =>
      'Cette extension est marquée 18+ et l\'interrupteur des sources 18+ est désactivé.';

  @override
  String get hayaseInstallCodeTooLarge =>
      'Le code de l\'extension est trop volumineux.';

  @override
  String get hayaseInstallNoSourceExport =>
      'Cette extension n\'exporte pas de source Hayase.';

  @override
  String get hayaseInstallOnlyPublicHttps =>
      'Seules les URL https publiques peuvent être ajoutées.';

  @override
  String get hayaseInstallRateLimited =>
      'L\'hôte limite le débit des requêtes. Réessayez plus tard.';

  @override
  String get hayaseInstallTimedOut => 'La requête a expiré.';

  @override
  String get hayaseInstallFileTooLarge => 'Ce fichier est trop volumineux.';

  @override
  String hayaseInstallHttpStatus(int status) {
    return 'L\'hôte a répondu HTTP $status.';
  }

  @override
  String get hayaseInstallRequestFailed => 'La requête a échoué.';

  @override
  String get hayaseInstallTooManyRedirects => 'Trop de redirections.';

  @override
  String get seanimeInstallInvalidUrl =>
      'Saisissez une URL https publique de marketplace ou de manifeste.';

  @override
  String get seanimeInstallNotMarketplace =>
      'Cette URL n\'a pas renvoyé de marketplace Seanime.';

  @override
  String seanimeInstallNoSupportedFiltered(int count) {
    return 'Ce marketplace ne liste aucune extension prise en charge ($count filtrées : seuls les fournisseurs de streaming en ligne et de manga sont pris en charge).';
  }

  @override
  String get seanimeInstallNoSupported =>
      'Ce marketplace ne liste aucune extension prise en charge.';

  @override
  String get seanimeInstallNotManifest =>
      'Cette URL n\'a pas renvoyé de manifeste d\'extension Seanime.';

  @override
  String get seanimeInstallManifestRefreshKept =>
      'Ce manifeste n\'a pas pu être actualisé ; la copie installée a été conservée.';

  @override
  String get seanimeInstallMarketplaceRefreshKept =>
      'Ce marketplace n\'a pas pu être actualisé ; la copie installée a été conservée.';

  @override
  String get seanimeInstallRepositoryRemoved => 'Ce dépôt a été supprimé.';

  @override
  String get seanimeInstallExtensionGone =>
      'Cette extension n\'est plus dans le dépôt.';

  @override
  String seanimeInstallUnsupportedLanguage(String detail) {
    return 'Langage d\'extension non pris en charge : $detail.';
  }

  @override
  String get seanimeInstallFlaggedToggleOff =>
      'Cette extension est marquée 18+ et l\'interrupteur des sources 18+ est désactivé.';

  @override
  String get seanimeInstallManifestNotJson =>
      'Le manifeste de l\'extension n\'est pas du JSON valide.';

  @override
  String get seanimeInstallCodeTooLarge =>
      'Le code de l\'extension est trop volumineux.';

  @override
  String seanimeInstallUnsupportedType(String detail) {
    return 'Type d’extension Seanime non pris en charge : $detail. Seuls les fournisseurs de streaming en ligne et de manga sont pris en charge.';
  }

  @override
  String get seanimeInstallUnsupportedTypeUnknown =>
      'Type d’extension Seanime non pris en charge.';

  @override
  String get seanimeInstallManifestTypeMismatch =>
      'Le type du manifeste de l\'extension ne correspond pas à son entrée du marketplace.';

  @override
  String get seanimeInstallManifestNoId =>
      'Le manifeste de l\'extension n\'a pas d\'id.';

  @override
  String get seanimeInstallManifestIdMismatch =>
      'L\'id du manifeste de l\'extension ne correspond pas à son entrée du marketplace.';

  @override
  String get seanimeInstallManifestNoCode =>
      'Le manifeste de l\'extension ne contient aucun code.';

  @override
  String get seanimeInstallCodeUrlNotPublicHttps =>
      'L\'URL du code de l\'extension n\'est pas une URL https publique.';

  @override
  String get seanimeInstallOnlyPublicHttps =>
      'Seules les URL https publiques peuvent être ajoutées.';

  @override
  String get seanimeInstallRateLimited =>
      'L\'hôte limite le débit des requêtes. Réessayez plus tard.';

  @override
  String get seanimeInstallTimedOut => 'La requête a expiré.';

  @override
  String get seanimeInstallFileTooLarge => 'Ce fichier est trop volumineux.';

  @override
  String seanimeInstallHttpStatus(int status) {
    return 'L\'hôte a répondu HTTP $status.';
  }

  @override
  String get seanimeInstallRequestFailed => 'La requête a échoué.';

  @override
  String get seanimeInstallTooManyRedirects => 'Trop de redirections.';

  @override
  String get shosetsuInstallInvalidUrl =>
      'Saisissez une URL https publique de dépôt Shosetsu.';

  @override
  String get shosetsuInstallNoUsable =>
      'Ce dépôt ne liste aucune extension Shosetsu utilisable.';

  @override
  String get shosetsuInstallRefreshKept =>
      'Ce dépôt n\'a pas pu être actualisé ; la copie installée a été conservée.';

  @override
  String get shosetsuInstallRepositoryRemoved => 'Ce dépôt a été supprimé.';

  @override
  String get shosetsuInstallExtensionGone =>
      'Cette extension n\'est plus dans le dépôt.';

  @override
  String shosetsuInstallLibraryVersionUnsupported(
    String version,
    String supported,
  ) {
    return 'Cette extension nécessite la bibliothèque Shosetsu $version ; cet hôte prend en charge $supported.';
  }

  @override
  String get shosetsuInstallFlaggedToggleOff =>
      'Cette extension est marquée 18+ et l\'interrupteur des sources 18+ est désactivé.';

  @override
  String get shosetsuInstallExtensionHashMismatch =>
      'L\'extension téléchargée ne correspond pas à son hachage déclaré.';

  @override
  String get shosetsuInstallLibraryHashMismatch =>
      'La bibliothèque téléchargée ne correspond pas à son hachage déclaré.';

  @override
  String get shosetsuInstallNoUsableDownloadUrl =>
      'Cette extension n\'a pas d\'URL de téléchargement utilisable.';

  @override
  String get shosetsuInstallNoHeader =>
      'Cette extension n\'a pas d\'en-tête Shosetsu.';

  @override
  String get shosetsuInstallHeaderIncomplete =>
      'L\'en-tête de l\'extension ne déclare pas son id, sa version et sa version de bibliothèque.';

  @override
  String get shosetsuInstallHeaderIdMismatch =>
      'L\'id de l\'en-tête de l\'extension ne correspond pas à l\'index.';

  @override
  String get shosetsuInstallHeaderVersionMismatch =>
      'La version de l\'en-tête de l\'extension ne correspond pas à l\'index.';

  @override
  String get shosetsuInstallHeaderLibraryVersionMismatch =>
      'La version de bibliothèque de l\'en-tête de l\'extension ne correspond pas à l\'index.';

  @override
  String shosetsuInstallMissingLibrary(String detail) {
    return 'MissingExtensionLibrary: $detail';
  }

  @override
  String get shosetsuInstallNotIndex =>
      'Cette URL n\'a pas renvoyé d\'index de dépôt Shosetsu.';

  @override
  String get shosetsuInstallOnlyPublicHttps =>
      'Seules les URL https publiques peuvent être ajoutées.';

  @override
  String get shosetsuInstallRateLimited =>
      'L\'hôte limite le débit des requêtes. Réessayez plus tard.';

  @override
  String get shosetsuInstallTimedOut => 'La requête a expiré.';

  @override
  String get shosetsuInstallFileTooLarge => 'Ce fichier est trop volumineux.';

  @override
  String shosetsuInstallHttpStatus(int status) {
    return 'L\'hôte a répondu HTTP $status.';
  }

  @override
  String get shosetsuInstallRequestFailed => 'La requête a échoué.';

  @override
  String get shosetsuInstallTooManyRedirects => 'Trop de redirections.';

  @override
  String nuvioScrapersCount(int count) {
    return '$count scrapers';
  }

  @override
  String get stremioDirectoryTitle => 'Annuaire des extensions';

  @override
  String get stremioDirectoryBrowse => 'Parcourir l\'annuaire des extensions';

  @override
  String get stremioDirectoryNote =>
      'Une liste consultable d\'extensions documentées. Rien n\'est installé ni récupéré tant que vous ne touchez pas une extension ou son bouton Vérifier. Les badges marqués comme suspectés viennent du nom uniquement et ne sont pas vérifiés.';

  @override
  String get stremioDirectorySearchHint => 'Rechercher un nom ou un hôte';

  @override
  String stremioDirectoryCount(int count) {
    return '$count extensions';
  }

  @override
  String get stremioDirectoryEmpty => 'L\'annuaire des extensions est vide.';

  @override
  String get stremioDirectoryNoResults =>
      'Aucune extension ne correspond à votre recherche ou filtre.';

  @override
  String get stremioDirectoryLoadFailed =>
      'L\'annuaire des extensions n\'a pas pu être chargé. Ajouter une extension par URL fonctionne toujours.';

  @override
  String get stremioDirectoryChipIndonesia => 'Indonésie (d\'après le nom)';

  @override
  String get stremioDirectoryChipSubtitles => 'Sous-titres (d\'après le nom)';

  @override
  String get stremioDirectoryBadgeRecommended => 'Recommandé';

  @override
  String get stremioDirectoryBadgeAdult => '18+';

  @override
  String get stremioDirectoryBadgeAdultSuspected => '18+ (suspecté)';

  @override
  String get stremioDirectoryBadgeP2p => 'P2P';

  @override
  String get stremioDirectoryBadgeP2pSuspected => 'P2P (suspecté)';

  @override
  String get stremioDirectoryBadgeConfig => 'Configuration requise';

  @override
  String get stremioDirectoryBadgeConfigSuspected =>
      'Configuration requise (suspecté)';

  @override
  String get stremioDirectoryBadgeOutdated => 'Obsolète (d\'après le nom)';

  @override
  String get stremioDirectoryCheck => 'Vérifier';

  @override
  String get stremioDirectoryPlaceholderTitle => 'Configuration fictive';

  @override
  String get stremioDirectoryPlaceholderBody =>
      'L\'URL documentée de cette extension contient une configuration fictive vide, elle peut donc ne pas fonctionner tant que vous ne la configurez pas sur sa propre page de paramètres. L\'installer quand même ?';

  @override
  String get stremioDirectoryInstallAnyway => 'Installer quand même';

  @override
  String get suggestedKindAnimeManga => 'Anime et manga';

  @override
  String get seanimeExtensions => 'Extensions Seanime';

  @override
  String get seanimeAddMarketplace => 'Ajouter un marché';

  @override
  String get seanimeMarketplaceUrl => 'URL du marché ou du manifeste';

  @override
  String get seanimePrivacyNote =>
      'Les extensions Seanime sont du code tiers. Seuls les fournisseurs de streaming en ligne et de manga sont pris en charge ; les entrées torrent, plugin et source personnalisée sont filtrées. Une extension ne s\'exécute que lorsque vous l\'activez, voit les titres que vous recherchez, lisez ou regardez, et peut contacter ses propres serveurs. Le contenu 18+ n\'est pas toujours marqué. N\'activez que des extensions de confiance.';

  @override
  String get seanimeExtensionsEnabled => 'Activer les extensions Seanime';

  @override
  String get seanimeNoRepositories =>
      'Aucun marché pour le moment. Ajoutez-en un pour commencer.';

  @override
  String get seanimeRepositoryAdded => 'Marché ajouté';

  @override
  String get seanimeRepositoryRemoved => 'Marché supprimé';

  @override
  String get seanimeRepositoryRefreshed => 'Marché actualisé';

  @override
  String get seanimeRequestFailed => 'Échec de la requête Seanime';

  @override
  String seanimeExtensionsCount(int count) {
    return '$count extensions';
  }

  @override
  String seanimeFilteredCount(int count) {
    return '$count non prises en charge (torrent/plugin/source personnalisée)';
  }

  @override
  String seanimeHiddenNsfwCount(int count) {
    return '$count masquées (bascule 18+ désactivée)';
  }

  @override
  String get seanimeOnlineStream => 'Streaming en ligne';

  @override
  String get seanimeConfigure => 'Configurer l\'extension';

  @override
  String get seanimeNeedsConfig => 'Configuration requise';

  @override
  String get seanimeUnsupportedLanguage => 'Langage non pris en charge';

  @override
  String get shosetsuExtensions => 'Extensions Shosetsu';

  @override
  String get shosetsuAddRepository => 'Ajouter un dépôt';

  @override
  String get shosetsuRepositoryUrl => 'URL de base du dépôt';

  @override
  String get shosetsuPrivacyNote =>
      'Les extensions Shosetsu sont du code Lua tiers. Une extension ne s\'exécute que lorsque vous l\'activez, voit les romans que vous parcourez et lisez, et peut contacter ses propres serveurs. Le contenu 18+ n\'est pas marqué dans les dépôts Shosetsu, et certaines extensions n\'ont pas de hash d\'intégrité à vérifier. N\'activez que des extensions de confiance.';

  @override
  String get shosetsuExtensionsEnabled => 'Activer les extensions Shosetsu';

  @override
  String get shosetsuNoRepositories =>
      'Aucun dépôt pour l\'instant. Ajoutez-en un pour commencer.';

  @override
  String get shosetsuRepositoryAdded => 'Dépôt ajouté';

  @override
  String get shosetsuRepositoryRemoved => 'Dépôt supprimé';

  @override
  String get shosetsuRepositoryRefreshed => 'Dépôt actualisé';

  @override
  String get shosetsuRequestFailed => 'Échec de la requête Shosetsu';

  @override
  String shosetsuExtensionsCount(int count) {
    return '$count extensions';
  }

  @override
  String shosetsuHiddenNsfwCount(int count) {
    return '$count masquées (interrupteur 18+ désactivé)';
  }

  @override
  String get shosetsuConfigure => 'Configurer l\'extension';

  @override
  String get shosetsuNeedsConfig => 'A des réglages';

  @override
  String shosetsuUnsupportedLibVer(String libVer) {
    return 'Nécessite la bibliothèque Shosetsu $libVer';
  }

  @override
  String get shosetsuStaleIndex =>
      'Affichage de l\'index enregistré — actualisation impossible';

  @override
  String get dexTrustTitle => 'Vérifier l\'extension';

  @override
  String dexTrustFirstInstall(String name) {
    return '$name n\'a jamais été vérifiée sur cet appareil. Son dépôt ne déclare ni signataire ni empreinte à comparer ; l\'installation enregistrera son empreinte et tout changement futur sera questionné.';
  }

  @override
  String dexTrustSignerChanged(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name est maintenant signée par un signataire différent de celui que vous aviez accepté (version $oldVersion vers $newVersion). Continuez seulement si vous attendiez un changement d\'éditeur.';
  }

  @override
  String dexTrustSignerMissing(String name) {
    return 'Le signataire de $name n\'a pas pu être lu, la continuité avec la version acceptée ne peut donc pas être prouvée.';
  }

  @override
  String dexTrustUnsignedUpdate(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name n\'a pas de signataire à vérifier et son fichier a changé dans cette mise à jour (version $oldVersion vers $newVersion). Accepter enregistrera la nouvelle empreinte.';
  }

  @override
  String dexTrustHashChangedUpdate(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name a changé dans cette mise à jour (version $oldVersion vers $newVersion). Son dépôt ne prouve pas le nouveau fichier, accepter enregistrera la nouvelle empreinte.';
  }

  @override
  String dexTrustLegacy(String name) {
    return '$name a été installée avant l\'existence de la vérification et n\'a jamais été vérifiée sur cet appareil. Elle ne sera pas chargée tant que vous ne l\'accepterez pas ici.';
  }

  @override
  String dexTrustHashMismatch(String name) {
    return 'Le fichier de $name sur cet appareil ne correspond plus à l\'empreinte acceptée. Il ne sera pas chargé tant que vous n\'accepterez pas le fichier modifié ici.';
  }

  @override
  String get dexTrustFullAccess =>
      'Les extensions s\'exécutent avec un accès complet dans l\'application. La vérification prouve seulement la continuité, pas qu\'une extension est bonne.';

  @override
  String get dexTrustPermissions => 'Autorisations déclarées :';

  @override
  String get dexTrustNoPermissions =>
      'Aucune autorisation déclarée n\'a pu être lue pour cette extension.';

  @override
  String dexTrustFileHash(String hash) {
    return 'Empreinte du fichier : $hash';
  }

  @override
  String dexTrustSigner(String hash) {
    return 'Empreinte du signataire : $hash';
  }

  @override
  String dexTrustRepo(String repo) {
    return 'Dépôt : $repo';
  }

  @override
  String get dexTrustAccept => 'Faire confiance et installer';

  @override
  String get dexTrustRefusedHash =>
      'Bloqué : le fichier téléchargé ne correspond pas à l\'empreinte déclarée par son dépôt.';

  @override
  String get dexTrustRefusedSigner =>
      'Bloqué : cette extension n\'est pas signée par le signataire déclaré par son dépôt.';

  @override
  String get dexTrustRefusedDowngrade =>
      'Bloqué : la rétrogradation d\'une extension vers une version plus ancienne n\'est pas autorisée.';

  @override
  String get dexTrustRefusedUnreadable =>
      'Bloqué : le fichier de l\'extension n\'a pas pu être lu ou vérifié.';

  @override
  String get dexTrustRefusedGeneric =>
      'Bloqué par la porte de confiance des extensions. La version précédente a été conservée.';

  @override
  String get dexQuarantineTitle => 'Extensions à vérifier';

  @override
  String get dexQuarantineBody =>
      'Ces extensions sont sur cet appareil mais ne sont pas chargées tant que vous ne vérifiez pas chacune d\'elles.';

  @override
  String get dexQuarantineVerify => 'Vérifier';

  @override
  String get dexVerifying => 'Vérification des extensions…';

  @override
  String get dexTrustUpdateDeferred =>
      'Certaines mises à jour d\'extensions nécessitent votre vérification dans Sources avant de s\'installer.';

  @override
  String get dexQuarantineReasonLegacy =>
      'Installée avant l\'existence de la vérification ; non chargée tant que vous ne l\'acceptez pas.';

  @override
  String get dexQuarantineReasonHashMismatch =>
      'Le fichier a changé depuis votre acceptation ; non chargé tant que vous n\'acceptez pas le changement.';

  @override
  String get dexQuarantineReasonSignerChanged =>
      'Signée par un signataire différent de celui accepté ; non chargée tant que vous ne l\'acceptez pas.';

  @override
  String get dexQuarantineReasonSignerMissing =>
      'Son signataire n\'a pas pu être lu, la continuité ne peut donc pas être prouvée ; non chargée tant que vous ne l\'acceptez pas.';

  @override
  String get dexQuarantineReasonUnreadable =>
      'Ce fichier n\'a pas pu être lu ou vérifié, il ne peut donc pas être chargé. Désinstallez-le puis réinstallez-le depuis son dépôt.';

  @override
  String get dexQuarantineReasonCorrupt =>
      'Les enregistrements de vérification n\'ont pas pu être lus ; non chargée tant que vous ne l\'acceptez pas à nouveau.';

  @override
  String get indexCacheStale =>
      'Affichage de la copie enregistrée — actualisation impossible';

  @override
  String get updateCheckUnknown =>
      'Impossible de vérifier les mises à jour — affichage des informations enregistrées';

  @override
  String get stremioBadgeConfigurationRequired => 'Configuration requise';

  @override
  String get kotatsu => 'Kotatsu';

  @override
  String get addKotatsuRepo => 'Ajouter un dépôt Kotatsu';

  @override
  String get pasteRepoBaseUrlKotatsu =>
      'Collez l\'URL de base du dépôt — l\'application trouve son index.min.json toute seule. Un lien direct vers index.min.json fonctionne aussi.';

  @override
  String get kotatsuUnsupportedRepo =>
      'Format de dépôt Kotatsu non pris en charge. Seul l’index classique de plugins JAR (index.min.json avec entrées de plugin) est pris en charge.';

  @override
  String get kotatsuRepoLoadFailed => 'Impossible de charger ce dépôt.';

  @override
  String get kotatsuInstallFailed =>
      'Impossible d’installer ce plugin. La version précédente a été conservée.';

  @override
  String kotatsuInstalledSources(int n) {
    return 'Plugin installé : $n sources. Activez celles que vous voulez dans Installées.';
  }

  @override
  String kotatsuEntrySummary(String version, int manga, int novel) {
    return 'v$version · $manga sources manga · $novel romans (ignorés)';
  }

  @override
  String get kotatsuNoRepos =>
      'Aucun dépôt Kotatsu ajouté pour le moment.\nTouchez « Ajouter un dépôt Kotatsu » pour en ajouter un.';

  @override
  String get kotatsuNoInstalled => 'Aucune source Kotatsu installée.';

  @override
  String get hayaseExtensions => 'Extensions Hayase';

  @override
  String get hayaseAddIndex => 'Ajouter l\'index';

  @override
  String get hayaseIndexUrl => 'URL de l\'index Hayase';

  @override
  String get hayasePrivacyNote =>
      'Les extensions Hayase sont du code tiers qui trouve des releases torrent. Seules les extensions torrent sont prises en charge ; les entrées NZB, sous-titres et WebSeed sont filtrées. Une extension ne s\'exécute que lorsque vous l\'activez, voit les titres que vous recherchez et lisez, et peut contacter ses propres serveurs. La lecture torrent est en pair-à-pair et exige d\'abord l\'acceptation de l\'avertissement de confidentialité. Le contenu 18+ n\'est pas toujours marqué. N\'activez que des extensions de confiance.';

  @override
  String get hayaseExtensionsEnabled => 'Activer les extensions Hayase';

  @override
  String get hayaseNoRepositories =>
      'Aucun index pour le moment. Ajoutez-en un pour commencer.';

  @override
  String get hayaseRepositoryAdded => 'Index ajouté';

  @override
  String get hayaseRepositoryRemoved => 'Index supprimé';

  @override
  String get hayaseRepositoryRefreshed => 'Index actualisé';

  @override
  String get hayaseRequestFailed => 'Échec de la requête Hayase';

  @override
  String hayaseExtensionsCount(int count) {
    return '$count extensions';
  }

  @override
  String hayaseFilteredCount(int count) {
    return '$count non prises en charge (NZB/sous-titres/WebSeed)';
  }

  @override
  String hayaseHiddenNsfwCount(int count) {
    return '$count masquées (option 18+ désactivée)';
  }

  @override
  String get hayaseAndroidOnly =>
      'La lecture et les téléchargements torrent nécessitent le moteur torrent Android, que cette plateforme n\'a pas. Les index et extensions peuvent être gérés ici, mais les sources Hayase n\'apparaîtront pas et ne se liront pas sur cet appareil.';

  @override
  String hayaseCredentialOptions(int count) {
    return '$count options d\'identifiants ignorées';
  }

  @override
  String get torrentPrivacyTitle => 'Confidentialité pair-à-pair';

  @override
  String get torrentPrivacyBody =>
      'Les torrents se connectent directement à d\'autres personnes (pairs). Votre adresse IP sera visible par les pairs, les trackers et la DHT, et votre appareil envoie des pièces pendant la lecture ou le téléchargement d\'un torrent. Arrêter la lecture, mettre en pause ou annuler un téléchargement, désactiver le pair-à-pair ou changer de profil ferme les connexions ; rien ne continue en arrière-plan ensuite. Un téléchargement interrompu par la fermeture de l\'app ne reprend que pour le même profil ayant autorisé le pair-à-pair, et un téléchargement en pause ne reprend jamais tout seul. Le fait que l\'usage des torrents soit autorisé sur votre réseau et selon votre loi locale relève de votre responsabilité. Autoriser le pair-à-pair pour ce profil ?';

  @override
  String get torrentPrivacyAllow => 'Autoriser le pair-à-pair';

  @override
  String get torrentPrivacyDecline => 'Pas maintenant';

  @override
  String get torrentPrivacyAllowed => 'Pair-à-pair autorisé pour ce profil';

  @override
  String get torrentPrivacyOff => 'Pair-à-pair désactivé pour ce profil';

  @override
  String get torrentClearCache => 'Vider le cache torrent';

  @override
  String get torrentCacheCleared => 'Cache torrent vidé';

  @override
  String get suggestedKindMusic => 'Musique';

  @override
  String get echoExtensions => 'Extensions Echo';

  @override
  String get echoMusicExtensions => 'Extensions musicales';

  @override
  String get echoMusicExtensionsAndroidOnly =>
      'Extensions musicales (Android uniquement)';

  @override
  String get echoAddIndex => 'Ajouter un index';

  @override
  String get echoIndexUrl => 'URL de l\'index Echo';

  @override
  String get echoPrivacyNote =>
      'Les extensions Echo sont du code Android tiers avec un accès complet à l\'application. Seules les extensions musicales sont prises en charge ; paroles, trackers, téléchargeurs et entrées non musicales sont filtrés. Une extension n\'est téléchargée qu\'à son activation, après confirmation de confiance, et voit les titres recherchés et lus. Aucune connexion n\'est effectuée et aucun identifiant n\'est donné aux extensions ; celles qui exigent un compte peuvent ne pas lire. Le contenu 18+ n\'est pas toujours marqué. N\'activez que des extensions de confiance. Les extensions de paroles sont aussi prises en charge ; toucher Paroles envoie le titre en cours à une extension de paroles que vous avez activée.';

  @override
  String get echoExtensionsEnabled => 'Activer les extensions Echo';

  @override
  String get echoNoRepositories =>
      'Aucun index pour l\'instant. Ajoutez-en un.';

  @override
  String get echoRepositoryAdded => 'Index ajouté';

  @override
  String get repositoryAlreadyInProfile =>
      'Ce dépôt est déjà dans votre profil.';

  @override
  String get removeRepositoryLastOwner =>
      'C\'est le dernier profil à utiliser ce dépôt : il sera supprimé de cet appareil et ses extensions installées seront désinstallées.';

  @override
  String get removeRepositoryOtherProfilesKeep =>
      'D\'autres profils utilisent encore ce dépôt : il restera sur cet appareil avec ses extensions installées pour eux.';

  @override
  String get echoRepositoryRemoved => 'Index supprimé';

  @override
  String get echoRepositoryRefreshed => 'Index actualisé';

  @override
  String get echoRequestFailed => 'Échec de la demande Echo';

  @override
  String get stremioRequestFailed => 'Échec de la demande Stremio';

  @override
  String echoExtensionsCount(int count) {
    return '$count extensions';
  }

  @override
  String echoFilteredCount(int count) {
    return '$count non pris en charge (tracker/divers/non-musique)';
  }

  @override
  String echoHiddenNsfwCount(int count) {
    return '$count masquées (bascule 18+ désactivée)';
  }

  @override
  String get echoAndroidOnly =>
      'Les extensions Echo sont du code Android et ne peuvent pas fonctionner sur cette plateforme. Les index peuvent être gérés ici, mais les extensions ne s\'installeront ni ne liront sur cet appareil.';

  @override
  String get echoSearchTracks => 'Rechercher des titres';

  @override
  String get echoLyrics => 'Paroles';

  @override
  String get echoLyricsLoading => 'Chargement des paroles…';

  @override
  String get echoLyricsNone => 'Aucune parole trouvée pour ce titre.';

  @override
  String get echoSearchHint => 'Titre ou artiste';

  @override
  String get echoNoTracks =>
      'Aucun titre. Recherchez avec une extension active.';

  @override
  String get echoNoActiveExtensions =>
      'Aucune extension Echo active. Ajoutez un index et activez-en une ci-dessous.';

  @override
  String get echoInstalled => 'installée';

  @override
  String get echoUpdateExtension => 'Mettre à jour l\'extension';

  @override
  String get echoBrowseCatalog => 'Parcourir le catalogue';

  @override
  String get echoCatalogUnavailable =>
      'Le catalogue n\'est pas disponible pour ce profil.';

  @override
  String get echoCatalogUnsupported =>
      'Cette extension n\'a pas de catalogue à parcourir.';

  @override
  String get echoCatalogEmpty => 'Rien ici pour le moment.';

  @override
  String get echoPlayAll => 'Tout lire';

  @override
  String get echoRadio => 'Radio';

  @override
  String get echoKindTrack => 'Titre';

  @override
  String get echoKindAlbum => 'Album';

  @override
  String get echoKindArtist => 'Artiste';

  @override
  String get echoKindPlaylist => 'Playlist';

  @override
  String get echoLibrary => 'Bibliothèque musicale';

  @override
  String get echoFavorites => 'Favoris';

  @override
  String get echoPlaylists => 'Listes de lecture';

  @override
  String get echoHistory => 'Historique d\'écoute';

  @override
  String get echoNoFavorites =>
      'Aucun favori pour le moment. Touchez le cœur d\'un titre.';

  @override
  String get echoNoPlaylists => 'Aucune liste de lecture pour le moment.';

  @override
  String get echoNoHistory => 'Rien n\'a encore été lu.';

  @override
  String get echoCreatePlaylist => 'Nouvelle liste de lecture';

  @override
  String get echoPlaylistName => 'Nom de la liste';

  @override
  String get echoAddToPlaylist => 'Ajouter à la liste';

  @override
  String get echoPlayNext => 'Lire ensuite';

  @override
  String get echoAddToQueue => 'Ajouter à la file';

  @override
  String get echoQueue => 'File d\'attente';

  @override
  String get echoShuffle => 'Aléatoire';

  @override
  String get echoRepeatOff => 'Répétition désactivée';

  @override
  String get echoRepeatAll => 'Tout répéter';

  @override
  String get echoRepeatOne => 'Répéter un titre';

  @override
  String get echoClearHistory => 'Effacer l\'historique';

  @override
  String get echoClearUpcoming => 'Effacer la suite';

  @override
  String get echoRemoveFromQueue => 'Retirer de la file';

  @override
  String get echoDeletePlaylist => 'Supprimer la liste';

  @override
  String get echoRenamePlaylist => 'Renommer la liste';

  @override
  String get echoAddFavorite => 'Ajouter aux favoris';

  @override
  String get echoRemoveFavorite => 'Retirer des favoris';

  @override
  String get echoLibraryIncognito =>
      'Le mode incognito est activé : l\'historique n\'est pas enregistré et les enregistrements sont ignorés.';

  @override
  String get echoLibrarySaveFailed =>
      'Impossible d\'enregistrer dans la bibliothèque.';

  @override
  String get echoRemoveFromPlaylist => 'Retirer de la liste';

  @override
  String get echoNowPlaying => 'Lecture en cours';

  @override
  String get echoOpenPlayer => 'Ouvrir le lecteur';

  @override
  String get echoResolving => 'Chargement du titre…';

  @override
  String get echoPlaybackError => 'Ce titre n\'a pas pu être lu.';

  @override
  String get echoSeekBack => 'Reculer de 10 secondes';

  @override
  String get echoSeekForward => 'Avancer de 10 secondes';

  @override
  String get echoLyricsNotFound =>
      'Aucune parole synchronisée trouvée pour ce titre.';

  @override
  String get echoLyricsRateLimited =>
      'La recherche de paroles est limitée. Réessayez plus tard.';

  @override
  String get echoLyricsUnavailable =>
      'Les paroles ne sont pas disponibles pour le moment.';

  @override
  String get echoLyricsKaraoke => 'Karaoke';

  @override
  String get echoVisualizer => 'Visualiseur';

  @override
  String get echoSmartQueue => 'File intelligente';

  @override
  String get echoUpNext => 'À suivre';

  @override
  String get echoPreviouslyPlayed => 'Déjà écouté';

  @override
  String get echoMoveUp => 'Déplacer vers le haut';

  @override
  String get echoMoveDown => 'Déplacer vers le bas';

  @override
  String get echoCurrentTrack => 'Titre en cours';

  @override
  String echoQueuePosition(int current, int total) {
    return '$current sur $total';
  }

  @override
  String get echoPrevious => 'Précédent';

  @override
  String get echoStop => 'Arrêter';

  @override
  String get statistics => 'Statistiques';

  @override
  String get statisticsSubtitle => 'Ton Wrapped local';

  @override
  String statsSinceRecording(String date) {
    return 'Depuis le début de l\'enregistrement $date';
  }

  @override
  String get statsLocalOnly =>
      'Stocké uniquement sur cet appareil. Rien n\'est envoyé ni synchronisé.';

  @override
  String get statsPeriodMonth => 'Mois';

  @override
  String get statsPeriodYear => 'Année';

  @override
  String get statsPeriodAll => 'Tout';

  @override
  String get statsRecordedTime => 'Temps enregistré';

  @override
  String get statsEstimatedTime => 'Temps estimé';

  @override
  String get statsUnknownDuration => 'Terminé, durée inconnue';

  @override
  String statsEpisodesFinished(int count) {
    return 'Épisodes terminés : $count';
  }

  @override
  String statsChaptersFinished(int count) {
    return 'Chapitres terminés : $count';
  }

  @override
  String statsPagesRead(int count) {
    return 'Pages lues : $count';
  }

  @override
  String statsCurrentStreak(int count) {
    return 'Série en cours (jours) : $count';
  }

  @override
  String statsLongestStreak(int count) {
    return 'Plus longue série (jours) : $count';
  }

  @override
  String get statsTopGenre => 'Genre principal';

  @override
  String statsGenreCoverage(int percent) {
    return 'Genre connu pour $percent % du temps comptabilisé';
  }

  @override
  String get statsTopFormat => 'Format principal';

  @override
  String get statsTopTitle => 'Titre principal';

  @override
  String get statsNoGenreData => 'Pas encore connu';

  @override
  String get statsEmpty =>
      'Aucune activité enregistrée. Regarde ou lis quelque chose et cela apparaîtra ici.';

  @override
  String get statsEmptyPeriod =>
      'Aucune activité enregistrée sur cette période.';

  @override
  String get statsLegacyTitle => 'Historique sur cet appareil';

  @override
  String statsLegacyBody(int watch, int read) {
    return '$watch titres regardés et $read titres lus sont dans ton historique, y compris des titres d\'avant le début de l\'enregistrement. Le temps passé ne peut pas être reconstruit, il n\'est donc pas ajouté aux chiffres ci-dessus.';
  }

  @override
  String get statsDownloadsDeferred =>
      'Les téléchargements ne sont pas encore inclus : ils appartiennent à tout l\'appareil, pas à un profil.';

  @override
  String get statsShareWrapped => 'Partager le Wrapped';

  @override
  String get statsWrappedTitle => 'Mon Hutatsu Wrapped';

  @override
  String statsInvalidEntries(int count) {
    return '$count enregistrements illisibles ont été ignorés.';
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
      'Le temps enregistré compte les secondes de contenu : la lecture jusqu\'à 2x compte en entier, une lecture plus rapide compte au plus le double du temps réel au total sur tous les titres, et les sauts ne comptent pas. Le temps manga est estimé à 20 secondes par page, au plus une page comptée toutes les deux secondes au total.';

  @override
  String get statsSharePeriodMonth => 'Période : ce mois-ci';

  @override
  String get statsSharePeriodYear => 'Période : cette année';

  @override
  String get statsSharePeriodAll => 'Période : tout le temps enregistré';

  @override
  String statsCurrentStreakAllTime(int count) {
    return 'Série actuelle, depuis le début (jours) : $count';
  }

  @override
  String statsLongestStreakAllTime(int count) {
    return 'Plus longue série, depuis le début (jours) : $count';
  }

  @override
  String get smartDownloads => 'Téléchargements intelligents';

  @override
  String get smartDownloadsSubtitle =>
      'Gardez automatiquement les prochains épisodes ou chapitres de vos titres, pour ce profil uniquement.';

  @override
  String smartNextCount(int count) {
    return 'Garder les $count suivants';
  }

  @override
  String get smartWifiOnly => 'Wi-Fi uniquement';

  @override
  String get smartWifiOnlySubtitle =>
      'Les téléchargements intelligents ne démarrent que sur un réseau non mesuré. Un téléchargement en cours n\'est pas arrêté si le réseau change.';

  @override
  String get smartStorageCap => 'Limite de stockage intelligent';

  @override
  String get smartNoCap => 'Sans limite';

  @override
  String smartCapGb(int gb) {
    return '$gb Go';
  }

  @override
  String smartPoolUsage(String used, String cap) {
    return 'Téléchargements intelligents : $used sur $cap (les manuels ne comptent pas)';
  }

  @override
  String smartPoolUsageNoCap(String used) {
    return 'Téléchargements intelligents : $used (les manuels ne comptent pas)';
  }

  @override
  String get smartDeleteFinished => 'Supprimer après visionnage';

  @override
  String get smartDeleteFinishedSubtitle =>
      'Supprime les téléchargements intelligents une fois terminés. Les épinglés et manuels ne sont jamais supprimés automatiquement.';

  @override
  String get smartWaitingWifi => 'En attente du Wi-Fi';

  @override
  String get smartStorageFull =>
      'Stockage intelligent plein — supprimez manuellement ou relevez la limite. Les téléchargements manuels fonctionnent toujours.';

  @override
  String get smartUnknownSize =>
      'Certains téléchargements intelligents ont une taille inconnue (dossier personnalisé) ; les nouveaux sont en pause jusqu\'à connaître les tailles. Supprimez le téléchargement de taille inconnue pour lever la pause.';

  @override
  String get smartBudget => 'Budget de stockage des téléchargements';

  @override
  String smartBudgetUsage(String used, String budget, String remaining) {
    return 'Tous les téléchargements : $used sur $budget ($remaining restants, les manuels comptent aussi)';
  }

  @override
  String smartBudgetUsageNoLimit(String used) {
    return 'Tous les téléchargements : $used (les manuels comptent aussi)';
  }

  @override
  String smartBudgetUnknown(int count) {
    return '$count de taille inconnue';
  }

  @override
  String get smartBudgetExceeded =>
      'Budget atteint — téléchargements intelligents en pause. Supprimez vous-même ou augmentez le budget ; rien n\'est supprimé automatiquement. Les manuels fonctionnent toujours.';

  @override
  String get smartBudgetUnknownSize =>
      'Certains téléchargements ont une taille inconnue ; les intelligents sont en pause jusqu\'à la connaître ou désactiver le budget. Les manuels fonctionnent toujours. Supprimez le téléchargement de taille inconnue pour lever la pause.';

  @override
  String get smartCapCorrupt =>
      'La limite de stockage intelligente enregistrée est illisible, les téléchargements intelligents sont donc en pause. Utilisez les boutons − / + pour définir une nouvelle limite ou la désactiver. Les téléchargements manuels fonctionnent toujours.';

  @override
  String get smartBudgetCorrupt =>
      'Le budget de téléchargement enregistré est illisible, les téléchargements intelligents sont donc en pause. Utilisez les boutons − / + pour définir un nouveau budget ou le désactiver. Les téléchargements manuels fonctionnent toujours.';

  @override
  String get smartLimitsNote =>
      'Fonctionne app ouverte. Les chapitres se téléchargent un par un au premier plan. Torrent et DASH suivent les mêmes limites que les téléchargements manuels.';

  @override
  String get smartPin => 'Épingler (garder)';

  @override
  String get smartUnpin => 'Désépingler';

  @override
  String get transferTitle => 'Transférer vers un autre appareil';

  @override
  String get transferSubtitle =>
      'Bibliothèque, historique et profil via votre Wi-Fi domestique';

  @override
  String get transferReceiveHere => 'Recevoir sur cet appareil';

  @override
  String get transferSendFromHere => 'Envoyer depuis cet appareil';

  @override
  String get transferSendToDevice => 'Envoyer vers un appareil affichant un QR';

  @override
  String get transferReceiveFromDevice =>
      'Recevoir d\'un appareil affichant un QR';

  @override
  String get transferChooseProfile => 'Profil à envoyer';

  @override
  String get transferSourcesNote =>
      'Les extensions et sources ne sont pas transférées. Réinstallez-les sur le nouvel appareil. Les identifiants et jetons ne sont jamais transférés.';

  @override
  String get transferIncognitoNote =>
      'Le mode incognito est activé. Votre historique existant sera quand même envoyé si vous continuez.';

  @override
  String get transferScanQr => 'Scanner le code QR';

  @override
  String get transferShowQrHint =>
      'Sur l\'autre appareil, ouvrez Transférer vers un autre appareil et scannez ce code.';

  @override
  String transferExpiresIn(int seconds) {
    return 'Le code expire dans $seconds secondes';
  }

  @override
  String get transferWaiting => 'En attente de l\'autre appareil…';

  @override
  String get transferSasTitle => 'Vérifiez le code';

  @override
  String transferSasBody(String peer) {
    return 'Les deux appareils doivent afficher le même code. Connecté à $peer.';
  }

  @override
  String get transferSasMatch => 'Les codes correspondent';

  @override
  String get transferSasReject => 'Les codes ne correspondent pas';

  @override
  String get transferPreviewTitle => 'Vérifier avant le transfert';

  @override
  String transferPreviewNew(int count) {
    return '$count nouveaux éléments';
  }

  @override
  String transferPreviewUpdated(int count) {
    return '$count mis à jour par un historique plus récent';
  }

  @override
  String transferPreviewExisting(int count) {
    return '$count déjà ici';
  }

  @override
  String transferPreviewConflicts(int count) {
    return '$count conflits laissés tels quels ici';
  }

  @override
  String transferPreviewRejected(int count) {
    return '$count éléments refusés';
  }

  @override
  String transferPreviewSettings(int count) {
    return '$count réglages diffèrent';
  }

  @override
  String get transferApplySettings => 'Appliquer aussi les réglages différents';

  @override
  String get transferTargetProfile => 'Mettre les éléments dans le profil';

  @override
  String transferCreateProfile(String name) {
    return 'Créer le profil $name';
  }

  @override
  String get transferProfileNoPin =>
      'Un profil transféré arrive sans PIN. Verrouillez-le à nouveau sur cet appareil si vous le souhaitez.';

  @override
  String get transferCommit => 'Transférer les éléments ici';

  @override
  String get transferCancel => 'Annuler';

  @override
  String transferWorking(int done, int total) {
    return 'Transfert… $done/$total';
  }

  @override
  String get transferDone =>
      'Terminé. Les éléments ont été fusionnés ; rien n\'a été supprimé ici.';

  @override
  String get transferDoneAlready =>
      'Déjà transféré plus tôt. Rien n\'a été appliqué deux fois.';

  @override
  String get transferFailed => 'Échec du transfert. Rien n\'a changé.';

  @override
  String get transferErrorExpired =>
      'Ce code de transfert a expiré ou a déjà été utilisé. Créez un nouveau code QR.';

  @override
  String get transferErrorRefused =>
      'Le transfert a été refusé. Rien n\'a changé.';

  @override
  String get transferErrorTimeout => 'Le transfert a expiré. Rien n\'a changé.';

  @override
  String get transferErrorBadQr =>
      'Ce code QR ne correspond pas. Créez un nouveau code QR.';

  @override
  String get transferErrorUpdate =>
      'Mettez à jour Hutatsu sur les deux appareils pour déplacer les données.';

  @override
  String get transferErrorTooLarge =>
      'Cette bibliothèque est trop grande pour un seul transfert.';

  @override
  String get transferErrorDisconnected =>
      'L\'autre appareil s\'est déconnecté. Rien n\'a changé.';

  @override
  String get transferErrorNoNetwork =>
      'Connectez d\'abord cet appareil au Wi-Fi.';

  @override
  String get transferNothing => 'Rien de nouveau à transférer.';

  @override
  String transferDirectionSend(String peer) {
    return 'Envoi vers $peer';
  }

  @override
  String transferDirectionReceive(String peer) {
    return 'Réception depuis $peer';
  }

  @override
  String get transferCommitting =>
      'Enregistrement sur cet appareil… Cette étape ne peut pas être annulée.';

  @override
  String get transferErrorAdoptFailed =>
      'Les éléments ont été enregistrés, mais le profil n\'a pas pu être ajouté. Redémarrez l\'application et vérifiez vos profils.';

  @override
  String get transferGuestBucketNote =>
      'Vous n\'êtes pas connecté : les éléments vont dans les données invité de cet appareil, et aucun profil de compte n\'est créé.';

  @override
  String transferPreviewAdultRejected(int count) {
    return '$count éléments pour adultes refusés pour un profil Enfant';
  }

  @override
  String transferPreviewSenderKids(String value) {
    return 'Le profil expéditeur est Enfants : $value';
  }

  @override
  String transferPreviewTargetKids(String value) {
    return 'Le profil cible est Enfants : $value';
  }

  @override
  String get transferErrorPreviewStale =>
      'Les données de cet appareil ont changé pendant la vérification. Rien n\'a été modifié ; recommencez le transfert.';

  @override
  String get transferPairNote =>
      'Un appareil affiche le code QR et l\'autre le scanne avec l\'appareil photo du téléphone. TV vers TV et bureau ne sont pas pris en charge.';

  @override
  String get smartCollections => 'Collections intelligentes';

  @override
  String get newSmartCollection => 'Nouvelle collection intelligente';

  @override
  String get editSmartCollection => 'Modifier la collection intelligente';

  @override
  String get smartCollectionNameHint => 'ex. Action non vue';

  @override
  String get smartLocalOnlyNote =>
      'Les collections intelligentes vivent sur cet appareil pour ce profil uniquement. Elles ne se synchronisent pas avec ton compte.';

  @override
  String get smartMatchAll => 'Respecter toutes les règles';

  @override
  String get smartMatchAny => 'Respecter n\'importe quelle règle';

  @override
  String get smartAddRule => 'Ajouter une règle';

  @override
  String get smartNoRules =>
      'Aucune règle pour l\'instant. Une collection sans règles ne correspond à rien — ajoutes-en une.';

  @override
  String get smartRuleGenre => 'Genre';

  @override
  String get smartRuleWatchStatus => 'Mon statut';

  @override
  String get smartRulePublicationStatus => 'Statut de publication';

  @override
  String get smartRuleCatalogueScore => 'Note du catalogue (0-100)';

  @override
  String get smartRuleUserScore => 'Ma note';

  @override
  String get smartRuleYear => 'Année de sortie';

  @override
  String get smartRuleSource => 'Source';

  @override
  String get smartRuleSavedFrom => 'Enregistré depuis';

  @override
  String get smartRuleMediaType => 'Type';

  @override
  String get smartRuleUnwatched => 'Pas encore commencé';

  @override
  String get smartRuleStaleDays => 'Non touché depuis des jours';

  @override
  String smartStaleSummary(int days) {
    return 'Non touché depuis au moins $days jours';
  }

  @override
  String get smartGenreAnyNote =>
      'Un titre correspond s\'il a l\'un des genres choisis.';

  @override
  String get smartYearUnknownNote =>
      'Les titres enregistrés avec une année de sortie connue peuvent être jugés ; les anciens sans année comptent comme inconnus jusqu\'à la réouverture de leurs détails. Les titres enregistrés auparavant, ou sans année de sortie de leur source, ne peuvent pas être jugés par une règle d\'année. Les titres nouvellement enregistrés portent leur année quand la source la fournit.';

  @override
  String get smartPreviewTitle => 'Aperçu';

  @override
  String smartPreviewMatched(int count) {
    return '$count titres correspondent';
  }

  @override
  String smartPreviewUnknown(int count) {
    return '$count titres n\'ont pas pu être jugés (données manquantes)';
  }

  @override
  String smartPreviewGated(int count) {
    return '$count titres adultes masqués par ce profil';
  }

  @override
  String get smartPreviewEmpty =>
      'Aucun titre ne correspond encore à ces règles.';

  @override
  String get smartPreviewAllUnknown =>
      'Rien n\'a correspondu, et certains titres n\'ont pas pu être jugés faute de données.';

  @override
  String get smartDeleteCollection => 'Supprimer la collection intelligente';

  @override
  String smartDeleteConfirm(String name) {
    return 'Supprimer $name ? Tes titres restent ; seul cet ensemble de règles disparaît.';
  }

  @override
  String get smartSaveFailed =>
      'Enregistrement impossible. Le nom est peut-être pris ou une limite atteinte.';

  @override
  String smartRuleLimit(int count) {
    return 'Au plus $count règles par collection.';
  }

  @override
  String get smartMin => 'Min';

  @override
  String get smartMax => 'Max';

  @override
  String get smartDays => 'Jours';

  @override
  String get smartInvalidRange =>
      'Saisis une plage valide (min pas au-dessus de max).';

  @override
  String get smartPickValues => 'Choisir des valeurs';

  @override
  String get smartCustomValueHint => 'Ajoute ta propre valeur';

  @override
  String get smartRemoveRule => 'Retirer la règle';

  @override
  String smartMoreTitles(int count) {
    return 'et $count de plus';
  }

  @override
  String get smartPubOngoing => 'En cours';

  @override
  String get smartPubCompleted => 'Terminé';

  @override
  String get smartPubHiatus => 'En pause';

  @override
  String get smartPubCancelled => 'Annulé';

  @override
  String get smartPubUnknown => 'Inconnu';

  @override
  String get smartTypeManga => 'Manga';

  @override
  String get smartTypeNovel => 'Roman';

  @override
  String get smartUnreadableNote =>
      'Les collections intelligentes de cet appareil n\'ont pas pu être lues (elles viennent peut-être d\'une version plus récente). Elles sont conservées intactes ; la création et la modification sont en pause.';

  @override
  String get smartCorruptNote =>
      'Certaines collections intelligentes de cet appareil n\'ont pas pu être lues et sont conservées intactes. Celles affichées fonctionnent toujours ; la création et la modification ne sont pas en pause.';

  @override
  String smartOrderTruncated(int count) {
    return '$count titres correspondants n\'ont pas pu être inclus dans l\'ordre mémorisé (limite atteinte ou identifiant inutilisable).';
  }

  @override
  String get becauseYou => 'Parce que tu…';

  @override
  String becauseYouFinished(String title, String genres) {
    return 'Parce que tu as terminé $title · $genres';
  }

  @override
  String becauseYouWatching(String title, String genres) {
    return 'Parce que tu regardes $title · $genres';
  }

  @override
  String becauseYouReading(String title, String genres) {
    return 'Parce que tu lis $title · $genres';
  }

  @override
  String get becauseYouToggleSubtitle =>
      'Choix personnels issus des genres que tu as terminés, que tu suis ou que tu as abandonnés, calculés sur cet appareil.';

  @override
  String get liveActivityDownloading => 'Téléchargement';

  @override
  String get liveActivityNowPlaying => 'Lecture en cours';

  @override
  String get liveActivityPaused => 'En pause';

  @override
  String get liveActivityQueued => 'En attente de téléchargement';

  @override
  String liveActivityDownloadsCount(int count) {
    return '$count téléchargements';
  }

  @override
  String get liveActivityShowTitles => 'Afficher les titres dans Live Activity';

  @override
  String get liveActivityShowTitlesBody =>
      'Autorise les titres confirmés sûrs sur l\'écran verrouillé et Dynamic Island iOS. Les téléchargements et titres sensibles restent génériques.';

  @override
  String get liveActivityFinalizing => 'Traitement…';

  @override
  String get liveActivityStale => 'Ouvrir Hutatsu pour actualiser';

  @override
  String get liveActivityReconnect => 'Ouvrir Hutatsu pour reconnecter';

  @override
  String get liveActivityTvRemote => 'Télécommande TV';

  @override
  String get siriSpotlightTitle => 'Siri et Spotlight';

  @override
  String get siriSpotlightBody =>
      'Permettez à Siri et Raccourcis de reprendre la lecture ou de rechercher des titres, et indexez votre bibliothèque dans Spotlight. Les titres pour adultes, ceux non vérifiés pour les enfants et le mode incognito ne sont jamais indexés.';

  @override
  String get spotlightInLibrary => 'Dans votre bibliothèque Hutatsu';

  @override
  String get siriNothingToContinue => 'Rien à reprendre pour le moment';

  @override
  String get bgTasksTitle => 'Vérifications et téléchargements en arrière-plan';

  @override
  String get bgTasksBody =>
      'Laissez iOS réveiller Hutatsu pour vérifier les nouveaux épisodes et poursuivre les téléchargements intelligents. iOS décide si et quand cela s\'exécute — l\'horaire n\'est jamais garanti, et jamais pour les profils Enfants ou la navigation privée.';

  @override
  String get bgWifiOnlyTitle =>
      'Téléchargements en arrière-plan en Wi-Fi uniquement';

  @override
  String get bgWifiOnlyBody =>
      'Poursuivre les téléchargements en arrière-plan uniquement en Wi-Fi et les mettre en pause en cas de batterie faible ou de mode économie d\'énergie.';

  @override
  String get widgetShowTitles => 'Afficher les titres dans le widget';

  @override
  String get widgetShowTitlesBody =>
      'Autorise le widget de reprise à afficher le titre et la jaquette. Les profils enfants et les titres sensibles restent toujours génériques ; le mode incognito l\'efface.';

  @override
  String get widgetAddTitle => 'Ajouter le widget Reprendre';

  @override
  String get widgetAddBody =>
      'Demandez au lanceur d\'épingler le widget de reprise. Certains lanceurs ne le prennent pas en charge ; les profils Kids et le mode incognito ne peuvent pas l\'ajouter.';

  @override
  String get widgetAddUnsupported =>
      'Ce lanceur ne peut pas ajouter le widget. Appuyez longuement sur l\'écran d\'accueil et ajoutez-le depuis la liste des widgets.';

  @override
  String get widgetStatusChecking => 'Vérification des widgets installés…';

  @override
  String get widgetStatusUnknown => 'Widgets installés : inconnu';

  @override
  String widgetInstalledCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count widgets Continuer installés',
      one: '$count widget Continuer installé',
    );
    return '$_temp0';
  }

  @override
  String get widgetAddRequested =>
      'Lanceur sollicité — confirmez-y l\'ajout du widget. Il n\'est pas encore installé.';

  @override
  String get shareExtensionTitle => 'Partager vers Hutatsu';

  @override
  String get shareExtensionBody =>
      'Autorise la feuille de partage à envoyer des liens et du texte à Hutatsu pour rechercher ou enregistrer. Les profils enfants ne reçoivent rien ; l\'incognito peut rechercher mais jamais enregistrer.';

  @override
  String get savedLinksTitle => 'Liens enregistrés';

  @override
  String get savedLinksEmpty =>
      'Aucun lien enregistré pour le moment. Partagez un lien vers Hutatsu depuis une autre app et choisissez Enregistrer.';

  @override
  String get savedLinkSaved => 'Lien enregistré';

  @override
  String get widgetOpenToContinue => 'Ouvrez Hutatsu pour continuer';

  @override
  String get widgetEpisode => 'Épisode';

  @override
  String widgetEpisodeNumber(String number) {
    return 'Épisode $number';
  }

  @override
  String widgetMinutesLeft(int minutes) {
    return 'Plus que $minutes min';
  }

  @override
  String get widgetUnderMinuteLeft => 'Moins d\'une minute restante';

  @override
  String get analyticsTitle => 'Analyse d\'utilisation';

  @override
  String get analyticsBody =>
      'Noms d\'écran plus données d\'app/appareil/session Firebase ; pour tout l\'appareil, désactivée pour les invités, Kids et l\'incognito';

  @override
  String get analyticsDisclosure =>
      'Lorsque cette option est activée et que vous êtes connecté avec un profil non-Kids, Hutatsu envoie à Google Firebase les noms des écrans de l\'app (par exemple /settings) ainsi que les données automatiques d\'app, d\'appareil et de session de Firebase. Elle envoie aussi les étapes du parcours de la page de détail (vue/lecture/téléchargement/favori, résultat, catégorie de contenu, téléphone/TV, héros/épisode/page de détail) uniquement comme libellés fixes ; les mêmes libellés peuvent apparaître comme fil d\'Ariane dans les rapports de plantage. Les titres, recherches, noms ou identifiants de compte et identifiants de profil ne sont pas envoyés. Les invités, les profils Kids et le mode incognito restent toujours désactivés. La désactivation arrête la collecte ultérieure et efface les données Analytics en attente sur cet appareil ; les données déjà envoyées à Google ne peuvent pas être rappelées depuis l\'app. Activer le refus des rapports de plantage arrête aussi ces étapes du parcours et le fil d\'Ariane, et désactiver cet interrupteur arrête aussi le fil d\'Ariane du parcours dans les rapports de plantage. Cet interrupteur contrôle Analytics et la surveillance des performances, pas les rapports de plantage ni les notifications.';

  @override
  String get appCheckTitle =>
      'Vérification d\'intégrité de l\'app (mode surveillance)';

  @override
  String get appCheckBody =>
      'Firebase App Check vérifie qu\'il s\'agit d\'une vraie app Hutatsu ; surveillance uniquement, ne bloque jamais les fonctions';

  @override
  String get appCheckDisclosure =>
      'Lorsque vous êtes connecté avec un profil non-Kids et que le mode incognito est désactivé, Hutatsu demande à Google Firebase App Check de vérifier que les requêtes proviennent d\'une copie authentique et non modifiée de l\'app (Play Integrity sur Android, App Attest/DeviceCheck sur iOS). Il s\'agit uniquement d\'un mode surveillance : rien n\'est bloqué et, si la vérification échoue, l\'app continue de fonctionner normalement. Aucun titre, recherche, identifiant de compte ou de profil n\'est envoyé. Les invités, les profils Kids et le mode incognito ne le démarrent jamais ; si vous basculez vers l\'un d\'eux après son démarrage, Hutatsu cesse de demander de nouveaux jetons jusqu\'à votre retour ou au redémarrage de l\'app. Sur Apple TV, il est indisponible et reste désactivé.';

  @override
  String get performanceTitle => 'Surveillance des performances';

  @override
  String get performanceBody =>
      'Traces de temps statiques de démarrage et d\'affichage d\'écran ; même interrupteur qu\'Analytics, désactivé pour les invités, Kids et la navigation privée';

  @override
  String get performanceDisclosure =>
      'Lorsque vous êtes connecté avec un profil non-Kids, que la navigation privée est désactivée et que l\'interrupteur Analytics ci-dessus est activé, Hutatsu envoie à Google Firebase Performance Monitoring des traces de temps avec des noms statiques uniquement (démarrage de l\'app et affichage d\'écran) plus les données automatiques de performance de l\'app et de l\'appareil de Firebase. La surveillance automatique des requêtes réseau est désactivée, et les titres, recherches, URL, identifiants de compte ou de profil et attributs personnalisés ne sont pas envoyés. Les invités, les profils Kids, la navigation privée et la désactivation de l\'interrupteur Analytics le maintiennent toujours désactivé ; passer à l\'un d\'eux arrête la collecte et abandonne toute trace en cours, mais les données déjà envoyées à Google ne peuvent pas être rappelées depuis l\'app. Sur Apple TV, il est indisponible et reste désactivé.';

  @override
  String get sourceTransparencyTitle => 'Sources et qualité';

  @override
  String get sourceTransparencyBody =>
      'Ce que chaque source indique pour cet épisode. Inconnu signifie pas encore vérifié, pas absent.';

  @override
  String get checkSources => 'Vérifier les sources';

  @override
  String get checkingSources => 'Vérification des sources…';

  @override
  String get sourceAvailable => 'Disponible';

  @override
  String get sourceUnavailable => 'Non disponible';

  @override
  String get sourceHealthUnknown => 'Pas encore vérifié';

  @override
  String get sourceResponding => 'Répond';

  @override
  String get sourceRespondingSlowly => 'Répond lentement';

  @override
  String get sourceSkipped => 'Ignoré pour le moment';

  @override
  String get sourceRateLimited => 'Limite de débit — réessayez plus tard';

  @override
  String get sourceQualityUnknown => 'Qualité inconnue';

  @override
  String sourceQualityList(String qualities) {
    return 'Qualité : $qualities';
  }

  @override
  String get sourceSubtitlesUnknown => 'Sous-titres inconnus';

  @override
  String get sourceSubtitlesNone => 'Aucun sous-titre signalé';

  @override
  String sourceSubtitlesList(String languages) {
    return 'Sous-titres : $languages';
  }

  @override
  String get lastSuccessfulSource => 'Dernière source réussie';

  @override
  String lastSuccessfulSourceValue(String name, String time) {
    return '$name · $time';
  }

  @override
  String lastSuccessfulSourceQuality(String name, String quality, String time) {
    return '$name · $quality · $time';
  }

  @override
  String get sourceTransparencyEmpty =>
      'Aucune source à afficher pour le moment';

  @override
  String sourceTransparencyRetryAt(String time) {
    return 'Réessayez après $time';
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
    return 'Vérifié $time';
  }

  @override
  String get detailHandoffOffer =>
      'Reprends là où tu t\'étais arrêté sur ton autre appareil';

  @override
  String get detailHandoffFromTv => 'Depuis ta TV';

  @override
  String get detailHandoffFromPhone => 'Depuis ton téléphone';

  @override
  String get detailHandoffOpen => 'Ouvrir';

  @override
  String get detailHandoffConflict =>
      'Les deux appareils ont enregistré un endroit différent. Lequel garder ?';

  @override
  String get detailHandoffKeepMine => 'Garder cet appareil';

  @override
  String get detailHandoffKeepOther => 'Utiliser l\'autre appareil';

  @override
  String get webtoonPageGap => 'Écart entre pages webtoon';

  @override
  String get findInChapter => 'Rechercher dans le chapitre';

  @override
  String get findInChapterHint => 'Rechercher dans ce chapitre…';

  @override
  String get findInChapterNoResults => 'Aucun résultat dans ce chapitre';

  @override
  String findInChapterResults(int count) {
    return '$count résultats';
  }

  @override
  String get plugins => 'Extensions';

  @override
  String get pluginsSubtitle =>
      'Installer et gérer les extensions de ce profil';

  @override
  String get pluginNotRunningYet =>
      'Les extensions installées ne s\'exécutent pas encore. L\'exécution arrivera dans une mise à jour ultérieure ; l\'installation ne fait qu\'enregistrer et vérifier l\'extension.';

  @override
  String get pluginInstalledEmpty =>
      'Aucune extension installée pour le moment.';

  @override
  String get pluginOfficialRepo => 'Dépôt officiel Hutatsu';

  @override
  String get pluginOfficialRepoSubtitle => 'Plugins publiés par Hutatsu';

  @override
  String get pluginAddFromIndex => 'Ajouter depuis un index';

  @override
  String get pluginSideload => 'Installer manuellement';

  @override
  String get pluginIndexUrlLabel => 'URL de l\'index (https)';

  @override
  String get pluginFetchIndex => 'Récupérer l\'index';

  @override
  String get pluginChooseFromIndex => 'Choisir une extension';

  @override
  String get pluginManifestPasteLabel =>
      'Coller le manifeste de l\'extension (JSON)';

  @override
  String get pluginExpectedHashLabel => 'Empreinte SHA-256 attendue';

  @override
  String get pluginSideloadWarning =>
      'Les installations manuelles proviennent de l\'extérieur de tout index. Continuez seulement si vous faites confiance à la source et si l\'empreinte correspond à celle de l\'éditeur.';

  @override
  String get pluginSideloadAck =>
      'Je comprends le risque de l\'installation manuelle';

  @override
  String get pluginConsentTitle => 'Autorisations de l\'extension';

  @override
  String get pluginConsentBody =>
      'Cette extension demande les autorisations ci-dessous. Les autorisations sensibles exigent votre accord explicite, une par une.';

  @override
  String get pluginSensitive => 'Sensible';

  @override
  String get pluginUpdateConsentAck =>
      'Je comprends que cette mise à jour modifie l\'extension et ses autorisations, et qu\'elle sera désactivée pour tous les profils.';

  @override
  String get pluginEnableForProfile => 'Activée pour ce profil';

  @override
  String get pluginDisabled => 'Désactivée';

  @override
  String get pluginUninstallTitle => 'Désinstaller l\'extension ?';

  @override
  String get pluginUninstallBody =>
      'L\'extension, son artefact vérifié et ses interrupteurs par profil seront supprimés.';

  @override
  String get pluginProvenanceOfficial => 'Index officiel';

  @override
  String get pluginProvenanceCommunity => 'Index communautaire';

  @override
  String get pluginProvenanceSideload => 'Installation manuelle';

  @override
  String get pluginKindExtension => 'Extension';

  @override
  String get pluginKindPlayer => 'Lecteur';

  @override
  String get pluginKindReader => 'Lecteur de lecture';

  @override
  String get pluginKindMetadata => 'Métadonnées';

  @override
  String get pluginKindSync => 'Synchronisation';

  @override
  String get pluginCapCatalogProvide => 'Fournir un catalogue';

  @override
  String get pluginCapSearchProvide => 'Fournir la recherche';

  @override
  String get pluginCapMediaResolve => 'Résoudre les URL de médias';

  @override
  String get pluginCapPlaybackProvide => 'Fournir la lecture';

  @override
  String get pluginCapSubtitleProvide => 'Fournir des sous-titres';

  @override
  String get pluginCapChapterProvide => 'Fournir des chapitres';

  @override
  String get pluginCapPageProvide => 'Fournir des pages';

  @override
  String get pluginCapTtsProvide => 'Fournir la synthèse vocale';

  @override
  String get pluginCapDictionaryProvide => 'Fournir un dictionnaire';

  @override
  String get pluginCapReadingModeProvide => 'Fournir des modes de lecture';

  @override
  String get pluginCapMetadataProvide => 'Fournir des métadonnées';

  @override
  String get pluginCapSyncRead => 'Lire les données de synchronisation';

  @override
  String get pluginCapSyncWrite => 'Écrire les données de synchronisation';

  @override
  String get pluginCapTrackerSyncProvide => 'Synchroniser avec les trackers';

  @override
  String get pluginCapBackupProvide => 'Fournir une sauvegarde';

  @override
  String get pluginCapNetworkFetch => 'Récupérer des données du réseau';

  @override
  String get pluginCapOwnStorage => 'Utiliser son propre stockage';

  @override
  String get pluginCapDownloadWrite => 'Écrire des téléchargements';

  @override
  String get pluginCapNotificationShow => 'Afficher des notifications';

  @override
  String get pluginKidsBlocked =>
      'Les extensions ne sont pas disponibles pour les profils Enfant.';

  @override
  String get pluginIncognitoBlocked =>
      'Les extensions ne peuvent pas être installées ou activées en mode incognito.';

  @override
  String get pluginIdentityBlocked =>
      'Votre profil n\'est pas encore chargé, les extensions sont donc indisponibles.';

  @override
  String get pluginAdultToggleNeeded =>
      'Cette extension est réservée aux adultes. Activez d\'abord les interrupteurs 18+ dans Confidentialité.';

  @override
  String get pluginHashMismatch =>
      'Le fichier téléchargé ne correspond pas à son empreinte SHA-256, rien n\'a donc été installé.';

  @override
  String get pluginFetchFailed =>
      'La source de l\'extension est injoignable. Rien n\'a été modifié.';

  @override
  String get pluginIndexInvalid =>
      'Cet index n\'est pas un index d\'extensions valide. Rien n\'a été installé.';

  @override
  String get pluginManifestInvalid =>
      'Ce manifeste n\'est pas valide. Rien n\'a été installé.';

  @override
  String get pluginAlreadyInstalled => 'Cette extension est déjà installée.';

  @override
  String get pluginNotInstalled => 'Cette extension n\'est pas installée.';

  @override
  String get pluginTooMany =>
      'Trop d\'extensions sont installées. Désinstallez-en une d\'abord.';

  @override
  String get pluginInstalledBadge => 'Installée';

  @override
  String get pluginUpdateBadge => 'Mise à jour disponible';

  @override
  String get pluginDetailManifestHash => 'SHA-256 du manifeste';

  @override
  String get pluginDetailArtifactHash => 'SHA-256 de l\'artefact';

  @override
  String get pluginDetailEntryHash => 'SHA-256 d\'entrée (épinglé)';

  @override
  String get pluginDetailIndexSource => 'Source de l\'index';

  @override
  String get pluginDetailAuthor => 'Auteur';

  @override
  String get pluginUnknownAuthor => 'Inconnu';

  @override
  String get pluginNsfwBadge => '18+';

  @override
  String get pluginStoreCorrupt =>
      'Certains enregistrements de plugins sont endommagés. L\'installation, la mise à jour et l\'activation sont en pause, mais la désactivation et la désinstallation fonctionnent toujours.';

  @override
  String get pluginNoChange => 'Cette extension est déjà à jour.';

  @override
  String get pluginConsentNeeded =>
      'Approuvez chaque autorisation sensible pour continuer.';

  @override
  String get pluginGateRejected =>
      'Cette extension a été refusée par les contrôles de sécurité. Rien n\'a été modifié.';

  @override
  String get pluginVersionTooOld =>
      'Cette extension nécessite une version plus récente de Hutatsu.';

  @override
  String get pluginUrlRejected =>
      'Cette adresse n\'est pas une adresse https publique autorisée.';

  @override
  String get pluginSideloadHashNeeded =>
      'L\'installation manuelle exige l\'empreinte SHA-256 exacte de l\'éditeur.';

  @override
  String get pluginWorking => 'En cours…';

  @override
  String get pluginDetailVersion => 'Version';

  @override
  String get pluginDetailKind => 'Type';

  @override
  String get pluginDetailSource => 'Source';

  @override
  String get pluginDisableAction => 'Désactiver';

  @override
  String get pluginDetailArtifactHost => 'Hôte de l\'artefact';

  @override
  String get pluginDetailEntryHost => 'Hôte d\'entrée';

  @override
  String get pluginDetailHomepage => 'Page d\'accueil';

  @override
  String get pluginDetailArtifactPath => 'Chemin de l\'artefact';

  @override
  String get pluginDetailEntryPath => 'Chemin d\'entrée';

  @override
  String get trailer => 'Bande-annonce';

  @override
  String get gallery => 'Galerie';

  @override
  String get posterArtwork => 'Affiche';

  @override
  String get backdropArtwork => 'Fond';

  @override
  String get personalNotesTitle => 'Tes notes et ta note';

  @override
  String get personalLocalOnly =>
      'Uniquement sur cet appareil, uniquement pour ce profil. Jamais synchronisé ni envoyé où que ce soit.';

  @override
  String get personalRating => 'Ta note';

  @override
  String get personalNotRated => 'Pas encore noté';

  @override
  String get personalNote => 'Note';

  @override
  String get personalNoteEmpty =>
      'Aucune note pour le moment. Ajoute ce que tu veux retenir de ce titre.';

  @override
  String get personalTags => 'Tes étiquettes';

  @override
  String get personalTagsHint =>
      'Séparées par des virgules, p. ex. favori, à revoir';

  @override
  String get personalEpisodeNotes => 'Notes d\'épisodes';

  @override
  String get personalChapterNotes => 'Notes de chapitres';

  @override
  String get personalEdit => 'Modifier notes et note';

  @override
  String get personalDeleteConfirm =>
      'Supprimer ta note, tes notes et tes étiquettes pour ce titre ? Elles ne seront retirées que de ce profil sur cet appareil.';

  @override
  String get statsPersonalTitle =>
      'Tes notes et notes personnelles (depuis toujours, ce profil)';

  @override
  String statsPersonalRated(int count) {
    return 'Titres que tu as notés : $count';
  }

  @override
  String statsPersonalAverage(String value) {
    return 'Ta note moyenne : $value / 10';
  }

  @override
  String statsPersonalNotes(int count) {
    return 'Notes que tu as écrites : $count';
  }

  @override
  String get detailWatched => 'Vu';

  @override
  String get detailNotWatched => 'Non vu';

  @override
  String get detailRead => 'Lu';

  @override
  String get detailNotRead => 'Non lu';

  @override
  String get detailMute => 'Couper le son';

  @override
  String get detailUnmute => 'Rétablir le son';

  @override
  String get detailPlayTrailer => 'Lire la bande-annonce';

  @override
  String get detailPauseTrailer => 'Mettre la bande-annonce en pause';

  @override
  String get detailTrailerFullscreen =>
      'Ouvrir la bande-annonce en plein écran';

  @override
  String detailRating(String value) {
    return 'Note $value';
  }

  @override
  String get detailRatingUnknown => 'Note inconnue';

  @override
  String get detailYearUnknown => 'Année inconnue';

  @override
  String get detailGenreUnknown => 'Genre inconnu';

  @override
  String detailRatingValue(String value) {
    return 'Note $value';
  }

  @override
  String detailYearValue(String value) {
    return 'Année $value';
  }

  @override
  String detailGenresValue(String value) {
    return 'Genres $value';
  }

  @override
  String get detailKidsBlockedTitle => 'Non disponible pour les profils Kids';

  @override
  String get detailKidsBlockedBody =>
      'Ce titre est réservé aux adultes, il reste donc masqué dans un profil Kids.';

  @override
  String get unwatchedOnly => 'Non vus uniquement';

  @override
  String get unreadOnly => 'Non lus uniquement';

  @override
  String get sortAscending => 'Tri croissant';

  @override
  String get sortDescending => 'Tri décroissant';

  @override
  String get previousSeason => 'Saison précédente';

  @override
  String get nextSeason => 'Saison suivante';

  @override
  String get markAllWatched => 'Tout marquer comme vu';

  @override
  String get markAllRead => 'Tout marquer comme lu';

  @override
  String markAllWatchedQuestion(int count) {
    return 'Marquer $count épisodes comme vus ?';
  }

  @override
  String markAllReadQuestion(int count) {
    return 'Marquer $count chapitres comme lus ?';
  }

  @override
  String bulkMarkSeasonWarning(int season) {
    return 'Ceci marque tous les épisodes disponibles de la saison $season qui ne sont pas encore vus. Vous pourrez annuler depuis le menu ensuite, mais la progression du tracker, si elle est synchronisée, ne sera pas annulée.';
  }

  @override
  String get bulkMarkListWarning =>
      'Ceci marque tous les éléments disponibles de cette liste qui ne sont pas encore terminés. Vous pourrez annuler depuis le menu ensuite, mais la progression du tracker, si elle est synchronisée, ne sera pas annulée.';

  @override
  String get undoBulkMark => 'Annuler le marquage en masse';

  @override
  String get bulkMarkUndone => 'Marquage en masse annulé';

  @override
  String get undoBulkMarkUnavailable =>
      'L’annulation n’est plus disponible pour ce marquage';

  @override
  String get allEpisodesWatched => 'Tous les épisodes sont vus';

  @override
  String get allChaptersRead => 'Tous les chapitres sont lus';

  @override
  String get remoteConfigTitle => 'Configuration à distance';

  @override
  String get remoteConfigDisclosure =>
      'Hutatsu peut télécharger des indicateurs de fonctionnalités et des interrupteurs d\'arrêt non personnels (par exemple un interrupteur de maintenance) depuis Firebase Remote Config. Aucune donnée de compte, de profil, de titre ou de recherche n\'est envoyée, et rien ne vous cible personnellement. Le téléchargement n\'a lieu que pour un profil adulte connecté avec le mode navigation privée désactivé ; invité, Enfants et navigation privée ne téléchargent jamais. Firebase reçoit l\'installation de l\'application et les informations de base de l\'appareil nécessaires pour fournir la configuration. Désactivez ceci pour arrêter les téléchargements sur cet appareil : l\'application utilisera des valeurs locales sûres. Le réactiver nécessite un profil adulte connecté. Cet interrupteur ne contrôle que Remote Config, pas les rapports de plantage ni les notifications.';

  @override
  String get remoteConfigStatusActive => 'Actif — vérifié pour ce profil';

  @override
  String get remoteConfigStatusClosed =>
      'Désactivé pour l\'instant — valeurs locales utilisées';

  @override
  String get remoteConfigStatusFetching => 'Recherche de mises à jour…';

  @override
  String get remoteConfigStatusFailed =>
      'Téléchargement impossible — valeurs locales utilisées';

  @override
  String get remoteConfigStatusUnsupported => 'Non disponible sur cet appareil';

  @override
  String get crashReportsTitle => 'Rapports de plantage';

  @override
  String get crashReportsDisclosure =>
      'Si Hutatsu plante ou rencontre une erreur grave, un rapport est envoyé à Google Firebase Crashlytics avec uniquement le type d\'erreur, la trace, la version de l\'app, le modèle d\'appareil et l\'OS, et un contexte statique comme le nom de l\'écran actuel et le mode de contenu. Les titres, recherches, URL et ID de compte ou de profil ne sont pas envoyés. L\'envoi n\'a lieu que pour un profil adulte connecté avec le mode incognito désactivé ; invité, Enfants et incognito n\'envoient jamais. Désactivez ceci pour arrêter les rapports sur cet appareil et supprimer ceux non envoyés ; les rapports déjà envoyés ne peuvent pas être retirés. La réactivation nécessite un profil adulte connecté. Ce commutateur ne contrôle que les rapports de plantage.';

  @override
  String get crashReportsStatusActive => 'Actif — envoie pour ce profil';

  @override
  String get crashReportsStatusClosed =>
      'Désactivé pour le moment — rien n\'est envoyé';

  @override
  String get crashReportsStatusFailed =>
      'Démarrage impossible — rien n\'est envoyé';

  @override
  String get crashReportsStatusUnsupported => 'Non disponible sur cet appareil';

  @override
  String get pushNotificationsTitle => 'Notifications push';

  @override
  String get pushNotificationsDisclosure =>
      'Hutatsu peut recevoir des notifications diffusées (actualités et mises à jour) via Firebase Cloud Messaging. Cet appareil s\'abonne à un sujet d\'annonces général ; aucune donnée de compte, de profil, de titre ou de recherche n\'est envoyée, et les notifications ne vous visent pas personnellement. Firebase reçoit l\'installation de l\'application et les informations de base sur l\'appareil nécessaires à la livraison. L\'abonnement n\'a lieu que pour un profil adulte connecté avec le mode incognito désactivé ; invité, Enfants et incognito ne s\'abonnent jamais, et basculer vers eux désabonne cet appareil et supprime son jeton de notification. Désactivez ceci pour arrêter les notifications diffusées sur cet appareil. La réactivation nécessite un profil adulte connecté. Cet interrupteur ne contrôle que les notifications diffusées, pas les alertes d\'épisodes, les rapports de plantage ni Remote Config.';

  @override
  String get pushNotificationsStatusActive => 'Actif — abonné pour ce profil';

  @override
  String get pushNotificationsStatusClosed =>
      'Désactivé pour le moment — non abonné';

  @override
  String get pushNotificationsStatusPermissionDenied =>
      'Bloqué — l\'autorisation de notification est refusée dans les réglages du système';

  @override
  String get pushNotificationsStatusFailed =>
      'Démarrage impossible — non abonné';

  @override
  String get pushNotificationsStatusUnsupported =>
      'Non disponible sur cet appareil';

  @override
  String get releaseScheduleTitle => 'Calendrier de sortie';

  @override
  String get releaseScheduleUnknown =>
      'Aucun calendrier de sortie confirmé par la source pour le moment.';

  @override
  String releaseScheduleNext(int episode, String when) {
    return 'Épisode $episode · $when';
  }

  @override
  String releaseScheduleIn(String countdown) {
    return 'dans $countdown';
  }

  @override
  String get releaseScheduleReleased =>
      'Déjà sorti — le prochain calendrier n\'est pas encore connu.';

  @override
  String releaseScheduleSource(String source) {
    return 'Source : $source';
  }

  @override
  String get releaseScheduleStale =>
      'Ces données de calendrier sont peut-être périmées.';

  @override
  String get releaseScheduleFreshnessUnknown =>
      'L\'actualité de ce calendrier est inconnue.';

  @override
  String get releaseScheduleNotify => 'Me prévenir à la sortie';

  @override
  String get releaseScheduleNotifyOn =>
      'Notification de sortie activée pour ce profil.';

  @override
  String get releaseScheduleNotifyOff => 'Notification de sortie désactivée.';

  @override
  String get releaseScheduleNotifyUnavailable =>
      'Connectez-vous avec un profil non-Enfant, navigation privée désactivée, pour les notifications de sortie.';

  @override
  String get releaseScheduleGenericTitle => 'Un épisode suivi est sorti';

  @override
  String releaseScheduleBody(int episode) {
    return 'L\'épisode $episode est sorti';
  }

  @override
  String becauseYouWatched(String title, String genres) {
    return 'Parce que tu as regardé $title · $genres';
  }

  @override
  String becauseYouRead(String title, String genres) {
    return 'Parce que tu as lu $title · $genres';
  }

  @override
  String get statsBusiestDay => 'Jour le plus actif';

  @override
  String get statsFavoriteWeekday => 'Jour préféré de la semaine';

  @override
  String get statsAveragePerActiveDay => 'Moyenne par jour actif';

  @override
  String statsActiveDays(int count) {
    return 'Jours actifs : $count';
  }

  @override
  String get statsPrevPeriodTitle =>
      'Comparé à la même partie de la période précédente';

  @override
  String statsPrevDeltaPercent(String percent) {
    return '$percent % de temps total crédité (enregistré + estimé) jusqu\'ici, par rapport à la même partie de la période précédente';
  }

  @override
  String get statsPrevNoComparison =>
      'Pas encore de temps crédité dans la même partie de la période précédente à comparer.';

  @override
  String statsPrevRecorded(String duration) {
    return 'Même partie de la période précédente, temps enregistré : $duration';
  }

  @override
  String statsPrevEstimated(String duration) {
    return 'Même partie de la période précédente, temps estimé : $duration';
  }

  @override
  String statsPrevEpisodes(int count) {
    return 'Même partie de la période précédente, épisodes terminés : $count';
  }

  @override
  String statsPrevChapters(int count) {
    return 'Même partie de la période précédente, chapitres terminés : $count';
  }

  @override
  String get statsMonthlyTrend => '6 derniers mois (mois en cours jusqu\'ici)';

  @override
  String statsTrendMonthLabel(String month, String recorded, String estimated) {
    return '$month : enregistré $recorded, estimé $estimated';
  }

  @override
  String get statsTopGenres => 'Genres principaux';

  @override
  String get statsTopTitles => 'Titres principaux';

  @override
  String get statsKidsGateNote =>
      'Profil Kids : seuls les titres vérifiés comme non réservés aux adultes comptent. Les titres pour adultes et non vérifiés sont exclus, l\'historique de l\'appareil est masqué et le partage est désactivé.';

  @override
  String statsKidsExcluded(int count) {
    return '$count enregistrements adultes ou non vérifiés de cette période ont été exclus.';
  }

  @override
  String get statsIncognitoNote =>
      'Le mode incognito est activé : ces chiffres datent d\'avant le mode incognito, rien de nouveau n\'est enregistré et le partage est désactivé.';

  @override
  String get echoSleepEndOfTrack => 'Fin du morceau';

  @override
  String get echoEq => 'Égaliseur';

  @override
  String get echoEqFlat => 'Plat';

  @override
  String get echoEqBass => 'Basses';

  @override
  String get echoEqVocal => 'Voix';

  @override
  String get echoEqBright => 'Clair';

  @override
  String get echoEqPodcast => 'Podcast';

  @override
  String get echoEqNight => 'Nuit';

  @override
  String get echoCrossfade => 'Fondu enchaîné';

  @override
  String echoCrossfadeSeconds(int count) {
    return '$count s';
  }

  @override
  String get echoGapless => 'Sans interruption';

  @override
  String get echoReplayGain => 'Normalisation du volume';

  @override
  String get echoLoudnessIntegrated => 'Sonie intégrée';

  @override
  String get echoLoudnessTruePeak => 'Crête vraie';

  @override
  String get echoLoudnessRange => 'Plage de sonie';

  @override
  String echoSleepRemaining(String time) {
    return 'Sommeil dans $time';
  }

  @override
  String get ratingUpper => 'NOTE';

  @override
  String get sortHighestRated => 'Mieux notés';

  @override
  String get searchRatingUnknownNote => 'certains résultats n\'ont pas de note';

  @override
  String get profileEditProfile => 'Modifier le profil';

  @override
  String get profileKidsProfile => 'Profil enfant';

  @override
  String get profileAddBio => 'Ajouter une bio';

  @override
  String get profileInProgress => 'En cours';

  @override
  String get profileRemote => 'Télécommande';

  @override
  String get profileRemoteHint => 'Contrôlez votre TV avec ce téléphone';

  @override
  String profileSwitchProfile(String name) {
    return 'Changer de profil : $name';
  }

  @override
  String profileAvatarSemantics(String name) {
    return 'Avatar de $name';
  }

  @override
  String get profileMyListHint => 'Ouvrir votre liste enregistrée';

  @override
  String get profileHistoryHint =>
      'Ouvrir votre historique de visionnage et de lecture';

  @override
  String get profileChooseAvatar => 'Choisir un avatar';

  @override
  String get profileChangeAvatar => 'Changer d\'avatar';

  @override
  String get profileRemoveAvatar => 'Supprimer l\'avatar';

  @override
  String get profileAvatarLabel => 'Avatar du profil';

  @override
  String get profilePhotoFromGallery => 'Photo de la galerie';

  @override
  String get profilePhotoFromGallerySubtitle =>
      'Choisissez une image sur cet appareil';

  @override
  String get profileAnimatedGifFile => 'Fichier GIF animé';

  @override
  String get profileAnimatedGifFileSubtitle =>
      'Choisissez un GIF sur cet appareil';

  @override
  String get profileSearchGifs => 'Rechercher des GIF';

  @override
  String get profileSearchGifsSubtitle => 'Trouvez un avatar animé en ligne';

  @override
  String get profileAddProfile => 'Ajouter un profil';

  @override
  String get profileNewProfile => 'Nouveau profil';

  @override
  String get profileUploading => 'Téléversement…';

  @override
  String get profileBio => 'Bio';

  @override
  String get profileBioHint => 'Ajoutez une courte bio';

  @override
  String get profileBioTooLong => 'La bio est trop longue';

  @override
  String get profileCover => 'Couverture du profil';

  @override
  String get profileCoverSubtitle => 'Image facultative pour votre profil';

  @override
  String get profileAddCover => 'Ajouter une couverture';

  @override
  String get profileChangeCover => 'Changer la couverture';

  @override
  String get profileRemoveCover => 'Supprimer la couverture';

  @override
  String get profileKidsSubtitle =>
      'Masquer les titres du catalogue classés pour adultes';

  @override
  String get profileUsePrimarySources => 'Utiliser les sources principales';

  @override
  String get profileUsePrimarySourcesOnSubtitle =>
      'Partage les sources du profil principal. Lui seul peut les ajouter ou les supprimer.';

  @override
  String get profileUsePrimarySourcesOffSubtitle =>
      'Ce profil conserve sa propre liste de sources, initialement vide.';

  @override
  String get profileKidsDisclaimer =>
      'Les profils enfant masquent les titres du catalogue classés pour adultes uniquement lorsque les classifications sont disponibles. Ce n\'est pas un verrou parental.';

  @override
  String get profileDeleteProfile => 'Supprimer le profil';

  @override
  String get profileLockRequiredSubtitle =>
      'Code PIN requis pour ouvrir ce profil';

  @override
  String get profileCouldNotUpdateAccountName =>
      'Impossible de mettre à jour le nom du compte';

  @override
  String get profileCouldNotUpdateProfileName =>
      'Impossible de mettre à jour le nom du profil';

  @override
  String get profileCouldNotRestoreAccountName =>
      'Impossible de restaurer le nom du compte ; vérifiez votre connexion';

  @override
  String get profileSavedOnDeviceSyncRetry =>
      'Enregistré sur cet appareil ; la synchronisation cloud réessaiera.';

  @override
  String get profileGifTooLarge =>
      'Ce GIF est trop volumineux pour être optimisé en toute sécurité. Essayez un fichier plus petit.';

  @override
  String get profileGifProcessFailed =>
      'Impossible de traiter ou de téléverser ce GIF. Essayez un fichier plus petit ou vérifiez votre connexion.';

  @override
  String get profileGifReadFailed => 'Impossible de lire ce fichier GIF.';

  @override
  String get profilePhotoUploadFailed => 'Impossible de téléverser la photo';

  @override
  String get profileCoverSignIn =>
      'Connectez-vous pour téléverser une couverture';

  @override
  String get profileCoverUploadFailed =>
      'Impossible de téléverser la couverture. Essayez une autre image.';

  @override
  String get profileActionChangeAvatar => 'changer un avatar de profil';

  @override
  String get profileActionUploadAvatar => 'téléverser un avatar de profil';

  @override
  String get profileActionUploadCover => 'téléverser une couverture de profil';

  @override
  String get downloadStorageBudget => 'Budget de stockage';

  @override
  String get downloadBudgetNoLimit => 'Sans limite';

  @override
  String get downloadSkipsWatched =>
      'Les épisodes vus et téléchargés sont ignorés';

  @override
  String downloadBudgetTrimmed(int count) {
    return '$count exclus par le budget';
  }

  @override
  String get downloadBlockedKids =>
      'Les téléchargements par lot sont désactivés pour les profils enfants sur ce titre';

  @override
  String get downloadBlockedAdult =>
      'Activez les titres adultes dans les Réglages pour télécharger ce titre par lot';

  @override
  String downloadNextVolume(int volume, int count) {
    return 'Volume $volume · $count chapitres';
  }

  @override
  String get pluginKindDownload => 'Téléchargement';

  @override
  String get pluginCapDownloadPolicyProvide =>
      'Fournir la politique de téléchargement';

  @override
  String get pluginExecutorTitle => 'Exécuteur d\'extension';

  @override
  String get pluginExecutorDeclarativeOnly =>
      'Déclaratif uniquement : Hutatsu interprète un plan vérifié ; le code tiers n\'est jamais exécuté.';

  @override
  String get pluginExecutorStatusIdle => 'En attente';

  @override
  String get pluginExecutorStatusRunning => 'En cours';

  @override
  String get pluginExecutorStatusSucceeded => 'Réussi';

  @override
  String get pluginExecutorStatusFailed => 'Échec';

  @override
  String get pluginExecutorStatusBlocked => 'Bloqué';

  @override
  String get pluginExecutorLastOperation => 'Dernière opération';

  @override
  String get pluginExecutorOperationSearch => 'Recherche';

  @override
  String get pluginExecutorOperationDetail => 'Détail';

  @override
  String get pluginExecutorOperationEpisodes => 'Épisodes';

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
  String get pluginKindCast => 'Diffusion';

  @override
  String get pluginCapCastProvide => 'Fournir la diffusion';

  @override
  String get suggestedRepoRateLimited => 'Limite de débit (429)';

  @override
  String get suggestedRepoBlocked => 'Bloqué';

  @override
  String get fineSpeed => 'Vitesse fine';

  @override
  String get audioEqualizer => 'Égaliseur';

  @override
  String get eqPresetFlat => 'Plat';

  @override
  String get eqPresetBass => 'Basses';

  @override
  String get eqPresetVoice => 'Voix';

  @override
  String get eqPresetTreble => 'Aigus';

  @override
  String get eqPresetNight => 'Nuit';

  @override
  String get eqPresetAnime => 'Anime';

  @override
  String get eqPresetCustom => 'Personnalisé';

  @override
  String get abRepeat => 'Répétition A–B';

  @override
  String get abRepeatOff => 'Répéter un passage choisi de cet épisode.';

  @override
  String get abRepeatStartSet => 'Début défini';

  @override
  String get abRepeatSetStart => 'Définir le début (A)';

  @override
  String get abRepeatSetEnd => 'Définir la fin (B)';

  @override
  String get abRepeatClear => 'Effacer la répétition';

  @override
  String abRepeatLoops(int count) {
    return '$count répétitions';
  }

  @override
  String get managedExtensions => 'Extensions gérées';

  @override
  String get managedExtensionsDesc =>
      'Extensions officielles Hutatsu et extensions communautaires dans un seul catalogue.';

  @override
  String get managedExtensionsOfficial => 'Officiel';

  @override
  String get managedExtensionsCommunity => 'Communauté';

  @override
  String get managedExtensionsSearch => 'Rechercher des extensions';

  @override
  String get managedExtensionsOfficialNote =>
      'Les extensions officielles par site sont gérées automatiquement. Vous n’avez rien à saisir.';

  @override
  String get managedExtensionsCommunityNote =>
      'Les extensions communautaires ne sont pas installées automatiquement. Choisissez ce que vous téléchargez et installez depuis cette application.';

  @override
  String get managedExtensionsUnavailable =>
      'Les extensions ne sont pas disponibles pour ce profil ou ce mode.';

  @override
  String get managedExtensionsIndexUnavailable =>
      'L’index des extensions gérées n’est pas encore disponible. Rien n’a été installé automatiquement.';

  @override
  String get managedExtensionsNoMatches =>
      'Aucune extension ne correspond à votre recherche ou à votre filtre.';

  @override
  String get managedExtensionsManagedAutomatically => 'Gérée automatiquement';

  @override
  String get managedExtensionsUnverified => 'Non vérifiée';

  @override
  String get managedExtensionsAdult => '18+';

  @override
  String get managedExtTitle => 'Extensions gérées';

  @override
  String managedExtHubCount(int count) {
    return '$count sources d\'extensions';
  }

  @override
  String get managedExtBlocked =>
      'Les extensions ne sont pas disponibles pour ce profil.';

  @override
  String get managedExtOffline =>
      'Hors ligne : dernier catalogue connu. Nouvelles installations en pause.';

  @override
  String get managedExtNotPublished =>
      'L\'index des extensions gérées n\'est pas encore publié.';

  @override
  String get managedExtEmpty =>
      'Aucune source d\'extension ici pour le moment.';

  @override
  String get managedExtOfficial => 'Officiel · géré automatiquement';

  @override
  String get managedExtUnverified => 'Communauté · non vérifié';

  @override
  String get managedExtOfficialFilter => 'Officiel';

  @override
  String get managedExtCommunityFilter => 'Communauté';

  @override
  String get managedExtOfficialSection =>
      'Officiel par site — géré automatiquement, rien à saisir';

  @override
  String get managedExtCommunitySection =>
      'Communauté — non vérifié, à installer vous-même uniquement';

  @override
  String get managedExtAutoManaged => 'Géré automatiquement';

  @override
  String get managedExtNotInstalled => 'Non installé';

  @override
  String get managedExtEnabled => 'Activé';

  @override
  String get managedExtDisabled => 'Désactivé';

  @override
  String get managedExtInstalling => 'Installation…';

  @override
  String get managedExtFailed => 'Échec de l\'installation';

  @override
  String get managedExtHealthUnknown => 'État inconnu';

  @override
  String get managedExtHealthHealthy => 'En bon état';

  @override
  String get managedExtHealthDegraded => 'Dégradé';

  @override
  String get managedExtHealthDown => 'Hors service';

  @override
  String get managedExtHealthBlocked => 'Bloqué';

  @override
  String get managedExtSelectInstall =>
      'Appuyez sur OK pour l\'installer vous-même (non vérifié)';

  @override
  String get managedExtSelectUpdate =>
      'Appuyez sur OK pour le mettre à jour vous-même';

  @override
  String get managedExtSelectRetry => 'Appuyez sur OK pour réessayer';

  @override
  String get managedExtSelectEnable => 'Appuyez sur OK pour activer';

  @override
  String get managedExtSelectDisable => 'Appuyez sur OK pour désactiver';

  @override
  String get managedExtInconsistent =>
      'Source incohérente — actions désactivées';

  @override
  String get managedExtDetailTitle => 'Détails de l\'extension';

  @override
  String get managedExtDetailSelect => 'OK pour les détails et autorisations';

  @override
  String get managedExtTrust => 'Confiance';

  @override
  String get managedExtSourceId => 'ID de la source';

  @override
  String get managedExtSiteId => 'ID du site';

  @override
  String get managedExtIndexHost => 'Hôte de l\'index';

  @override
  String get managedExtIndexUrl => 'URL de l\'index';

  @override
  String get managedExtAdultContent => 'Contenu adulte (18+)';

  @override
  String get managedExtAutoUpdate => 'Mises à jour automatiques';

  @override
  String get managedExtManualOnly => 'Installation manuelle uniquement';

  @override
  String get managedExtRefreshHours => 'Intervalle d\'actualisation (heures)';

  @override
  String get managedExtPermissions => 'Autorisations';

  @override
  String get managedExtPermissionsUnknown =>
      'Autorisations inconnues — l\'accès de cette extension n\'a pas été déclaré. L\'installation est bloquée jusqu\'à ce qu\'elles soient connues.';

  @override
  String get managedExtPermissionsNone => 'Aucune autorisation déclarée.';

  @override
  String get managedExtPermissionSensitive => 'Sensible';

  @override
  String get managedExtSensitiveWarning =>
      'Avertissement : cette extension demande des autorisations sensibles, marquées ci-dessous. Elles nécessitent votre approbation explicite.';

  @override
  String get managedExtCommunityWarning =>
      'Extension communautaire — non vérifiée. Hutatsu ne l\'a pas examinée. Installez-la uniquement si vous faites confiance à sa source.';

  @override
  String get managedExtOfficialNote =>
      'Extension officielle par site — vérifiée par Hutatsu et gérée automatiquement. Rien à saisir.';

  @override
  String get managedExtActionInstall => 'L\'installer vous-même (non vérifiée)';

  @override
  String get managedExtActionUpdate => 'La mettre à jour vous-même';

  @override
  String get managedExtActionRetry => 'Réessayer l\'installation';

  @override
  String get managedExtActionEnable => 'Activer';

  @override
  String get managedExtActionDisable => 'Désactiver';

  @override
  String get managedExtPermCatalogProvide => 'Fournir le catalogue';

  @override
  String get managedExtPermSearchProvide => 'Fournir la recherche';

  @override
  String get managedExtPermMediaResolve => 'Résoudre les liens média';

  @override
  String get managedExtPermPlaybackProvide => 'Fournir la lecture';

  @override
  String get managedExtPermSubtitleProvide => 'Fournir les sous-titres';

  @override
  String get managedExtPermChapterProvide => 'Fournir les chapitres';

  @override
  String get managedExtPermPageProvide => 'Fournir les pages';

  @override
  String get managedExtPermTtsProvide =>
      'Synthèse vocale (lit votre texte actuel)';

  @override
  String get managedExtPermDictionaryProvide =>
      'Dictionnaire (voit les mots recherchés)';

  @override
  String get managedExtPermReadingModeProvide =>
      'Modes de lecture (voit ce que vous lisez)';

  @override
  String get managedExtPermMetadataProvide => 'Fournir les métadonnées';

  @override
  String get managedExtPermSyncRead => 'Lire vos données de synchronisation';

  @override
  String get managedExtPermSyncWrite => 'Écrire vos données de synchronisation';

  @override
  String get managedExtPermTrackerSyncProvide =>
      'Synchroniser les trackers (statut)';

  @override
  String get managedExtPermBackupProvide => 'Accès aux sauvegardes (chiffrées)';

  @override
  String get managedExtPermNetworkFetch => 'Accès réseau';

  @override
  String get managedExtPermOwnStorage => 'Stockage propre';

  @override
  String get managedExtPermDownloadWrite => 'Écrire les téléchargements';

  @override
  String get managedExtPermDownloadPolicyProvide =>
      'Download policy (queue and budget, can only tighten)';

  @override
  String get managedExtPermNotificationPolicyProvide =>
      'Notification policy (triggers and quiet hours)';

  @override
  String get managedExtPermNotificationShow => 'Afficher les notifications';

  @override
  String get managedExtPermCastProvide =>
      'Diffuser vers des appareils (média et titre)';

  @override
  String get managedExtPermLockPolicyProvide =>
      'Politique de verrouillage du profil (renforcer uniquement)';

  @override
  String get pluginInstallBannerTitle => 'Extensions gérées';

  @override
  String get pluginInstallBannerBody =>
      'Hutatsu n\'interprète que les entrées déclaratives vérifiées par hachage. Le code tiers n\'est jamais exécuté. Les extensions restent désactivées jusqu\'à activation par profil, et l\'installation est fermée pour les profils Enfant et navigation privée.';

  @override
  String get detailSubtitleMatrixTitle => 'Langues des sous-titres';

  @override
  String detailSubtitleMatrixKnown(int known, int total) {
    return '$known épisodes sur $total vérifiés';
  }

  @override
  String get detailSubtitleMatrixNote =>
      'Les langues apparaissent une fois la source d\'un épisode résolue ou l\'épisode téléchargé. Les épisodes non vérifiés sont inconnus, pas sans sous-titres.';

  @override
  String get detailSubtitleFavourite => 'Langue de sous-titres favorite';

  @override
  String get detailSubtitleNoFavourite => 'Aucun favori';

  @override
  String detailSubtitleOnlyFavourite(String language) {
    return 'Seulement les épisodes connus pour avoir $language';
  }

  @override
  String get detailSubtitleOnlyFavouriteGeneric =>
      'Seulement les épisodes dans ma langue favorite';

  @override
  String get detailSubtitleLanguageUnknown => 'Langue inconnue';

  @override
  String get detailSubtitleNoneKnown =>
      'Aucune piste de sous-titres sur la source vérifiée';

  @override
  String detailSubtitleNoFavouriteEpisodes(String language) {
    return 'Aucun épisode vérifié ne propose encore de sous-titres en $language';
  }

  @override
  String get managedExtIndexLive =>
      'Le catalogue est à jour depuis l\'index principal.';

  @override
  String get managedExtIndexMirror =>
      'Index principal injoignable — catalogue depuis le miroir de secours.';

  @override
  String get managedExtIndexCache =>
      'Hors ligne — dernier catalogue vérifié enregistré sur cet appareil.';

  @override
  String get managedExtIndexBundled =>
      'Hors ligne — catalogue fourni avec l\'application.';

  @override
  String get managedExtIndexAllFailed =>
      'Le catalogue d\'extensions n\'a pu être chargé depuis aucune source.';

  @override
  String get managedExtIndexLoading => 'Chargement du catalogue d\'extensions…';

  @override
  String managedExtIndexAgeHours(int hours) {
    return 'Les données du catalogue datent de $hours heures.';
  }

  @override
  String managedExtIndexAgeDays(int days) {
    return 'Les données du catalogue datent de $days jours.';
  }

  @override
  String get managedExtIndexStale => 'Ce catalogue est peut-être obsolète.';

  @override
  String get managedExtRetryIndex => 'Réessayer de charger le catalogue';

  @override
  String managedExtRetryInMinutes(int minutes) {
    return 'Prochain essai dans environ $minutes minutes.';
  }

  @override
  String managedExtRetryInHours(int hours) {
    return 'Prochain essai dans environ $hours heures.';
  }

  @override
  String get managedExtRetryAutomatic => 'Hutatsu réessaiera automatiquement.';

  @override
  String managedExtQuarantinedCount(int count) {
    return '$count entrées sont en quarantaine et masquées jusqu\'à vérification.';
  }

  @override
  String get managedExtFailureNetwork => 'L\'index est injoignable.';

  @override
  String get managedExtFailureInvalid =>
      'L\'index a échoué à la vérification et a été rejeté.';

  @override
  String get managedExtFailureRollback =>
      'Un index plus ancien a été proposé et rejeté.';

  @override
  String get managedExtFailureStaleCache =>
      'Le catalogue enregistré était trop ancien ou endommagé.';

  @override
  String get managedExtFailureNoSource =>
      'Aucune source de catalogue disponible.';

  @override
  String get managedExtPhoneSearchHint =>
      'Rechercher des sources d\'extensions';

  @override
  String get managedExtConfirmInstallTitle =>
      'Installer une extension non vérifiée ?';

  @override
  String get backupIncognitoClosed =>
      'Désactivez le mode incognito pour exporter ou restaurer une sauvegarde.';

  @override
  String get backupProfileStillLoading =>
      'Votre profil est encore en cours de chargement. Réessayez dans un instant.';

  @override
  String get backupWrongPasswordOrChanged =>
      'Mot de passe incorrect, ou le fichier de sauvegarde a été modifié. Rien n\'a été restauré.';

  @override
  String get backupFingerprintMismatchNothingRestored =>
      'L\'empreinte ne correspondait pas. Rien n\'a été restauré.';

  @override
  String get backupContainsCredentialFieldsRefused =>
      'La sauvegarde contient des champs d\'identifiants et a été refusée.';

  @override
  String get backupEncryptedCouldNotBeUsed =>
      'Cette sauvegarde chiffrée n\'a pas pu être utilisée. Rien n\'a été modifié.';

  @override
  String get encryptedBackupSavedTitle => 'Sauvegarde chiffrée enregistrée';

  @override
  String get encryptedBackupKeepFingerprint =>
      'Conservez cette empreinte SHA-256 avec le fichier. La restauration vous demandera de la saisir exactement.';

  @override
  String backupCredentialFieldsExcluded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count champs d\'identifiants ont été exclus de la sauvegarde.',
      one: '$count champ d\'identifiants a été exclu de la sauvegarde.',
    );
    return '$_temp0';
  }

  @override
  String get backupCouldNotSaveUnchanged =>
      'Impossible d\'enregistrer la sauvegarde. Vos données actuelles sont inchangées.';

  @override
  String get saveLegacyPlaintextTitle =>
      'Enregistrer une ancienne sauvegarde en texte clair ?';

  @override
  String get saveLegacyPlaintextWarning =>
      'Ce fichier n\'est PAS chiffré : toute personne qui l\'obtient peut lire vos sources, votre liste et vos paramètres. Utilisez la sauvegarde chiffrée sauf si vous avez besoin de l\'ancien format.';

  @override
  String get savePlaintextLabel => 'Enregistrer en texte clair';

  @override
  String get restoreLegacyPlaintextTitle =>
      'Restaurer une ancienne sauvegarde en texte clair ?';

  @override
  String get restoreLegacyPlaintextWarning =>
      'Ceci est un ancien fichier de sauvegarde non chiffré. Ne le restaurez que si vous l\'avez créé vous-même et que vous faites confiance à son origine.';

  @override
  String get restoreLabel => 'Restaurer';

  @override
  String get createBackupSection => 'Créer une sauvegarde';

  @override
  String get saveEncryptedBackupFile =>
      'Enregistrer un fichier de sauvegarde chiffrée';

  @override
  String get saveEncryptedBackupSubtitle =>
      'Fichier protégé par mot de passe avec empreinte SHA-256 à vérifier lors de la restauration';

  @override
  String get saveLegacyPlaintextFile =>
      'Enregistrer un ancien fichier en texte clair';

  @override
  String get saveLegacyPlaintextSubtitle =>
      'Ancien format non chiffré — toute personne ayant le fichier peut le lire';

  @override
  String get restoreBackupSection => 'Restaurer une sauvegarde';

  @override
  String get passwordsDoNotMatch => 'Les mots de passe ne correspondent pas.';

  @override
  String get encryptedBackupPasswordTitle =>
      'Mot de passe de la sauvegarde chiffrée';

  @override
  String get unlockEncryptedBackupTitle =>
      'Déverrouiller la sauvegarde chiffrée';

  @override
  String get encryptedBackupPasswordBody =>
      'Ce mot de passe chiffre tout le fichier de sauvegarde. Hutatsu ne le stocke pas et ne peut pas le récupérer — sans lui, la sauvegarde ne peut pas être restaurée.';

  @override
  String get unlockEncryptedBackupBody =>
      'Saisissez le mot de passe utilisé lors de l\'enregistrement de cette sauvegarde chiffrée. Rien n\'est encore restauré.';

  @override
  String get confirmPasswordLabel => 'Confirmer le mot de passe';

  @override
  String get backupPinMismatchError =>
      'Cela ne correspond pas à l\'empreinte de la sauvegarde. Rien n\'a été restauré.';

  @override
  String get backupPinFieldLabel =>
      'Saisissez l\'empreinte SHA-256 pour appliquer';

  @override
  String get confirmEncryptedBackupTitle => 'Confirmer la sauvegarde chiffrée';

  @override
  String get confirmEncryptedBackupBody =>
      'La sauvegarde a été déchiffrée mais PAS appliquée. Comparez cette empreinte SHA-256 à celle affichée lors de la création de la sauvegarde, puis saisissez-la exactement pour restaurer.';

  @override
  String get protectAddonBackupTitle => 'Protéger la sauvegarde des extensions';

  @override
  String get unlockAddonBackupTitle =>
      'Déverrouiller la sauvegarde des extensions';

  @override
  String get protectAddonBackupBody =>
      'Les URL d\'extensions peuvent contenir des jetons de compte privés. Conservez ce mot de passe pour les restaurer sur un autre appareil.';

  @override
  String get unlockAddonBackupBody =>
      'Saisissez le mot de passe utilisé lors de l\'enregistrement de cette sauvegarde.';

  @override
  String get backupFormatNotHutatsu =>
      'Ceci n\'est pas une sauvegarde Hutatsu.';

  @override
  String get backupFormatNewerVersion =>
      'Créée par une version plus récente de Hutatsu.';

  @override
  String get backupFormatAddonUnsupported =>
      'Cette version ne peut pas restaurer la sauvegarde des extensions.';

  @override
  String continueWithProvider(String provider) {
    return 'Continuer avec $provider';
  }

  @override
  String get orDivider => 'ou';

  @override
  String get providerSignInUnavailable =>
      'Cette option de connexion n\'est pas disponible. Utilise l\'e-mail à la place.';

  @override
  String get providerSignInFailed =>
      'Impossible de démarrer cette connexion. Réessaie ou utilise l\'e-mail.';

  @override
  String get completeVerification =>
      'Veuillez terminer la vérification ci-dessous';

  @override
  String get tooManyAuthAttempts => 'Trop de tentatives. Réessayez plus tard.';

  @override
  String get signOutOtherDevices => 'Déconnecter les autres appareils';

  @override
  String get signOutOtherDevicesConfirm =>
      'Ceci déconnecte votre compte de tous les autres appareils, y compris les TV. Cet appareil reste connecté. Les autres peuvent garder l\'accès jusqu\'à l\'expiration de leur jeton de session.';

  @override
  String get signOutEverywhere => 'Se déconnecter partout';

  @override
  String get signOutEverywhereConfirm =>
      'Ceci déconnecte votre compte de tous les appareils, y compris celui-ci. Les autres peuvent garder l\'accès jusqu\'à l\'expiration de leur jeton de session.';

  @override
  String get otherDevicesSignedOut =>
      'Les autres appareils ont été déconnectés';

  @override
  String get sessionRevokeFailed =>
      'Impossible de déconnecter les autres appareils. Vérifiez votre connexion et réessayez.';

  @override
  String get downloadsHutatsu => 'Téléchargements › Hutatsu';

  @override
  String get openHutatsuOnYourNphoneAndScan =>
      'Ouvre Hutatsu sur ton\\ntéléphone et scanne';

  @override
  String
  get onTheHutatsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR =>
      'Dans l’app Hutatsu sur ton téléphone, ouvre\\n« Associer une TV » et entre ce code — ou scanne le QR.';

  @override
  String get openHutatsuOnYourTVAndSignInWithYourPhoneToSeeIt =>
      'Ouvre Hutatsu sur ta TV et connecte-toi avec ton téléphone pour le voir.';

  @override
  String get reopenHutatsuToSeeRestoredLibrarySources =>
      'Rouvre Hutatsu pour voir la bibliothèque et les sources restaurées.';

  @override
  String get hutatsuProviders => 'Fournisseurs Hutatsu';

  @override
  String get addHutatsuRepo => 'Ajouter un dépôt Hutatsu';

  @override
  String get savedToDownloadsHutatsu =>
      'Enregistré dans Téléchargements › Hutatsu';

  @override
  String get hutatsu => 'Hutatsu';

  @override
  String get danmakuShortLabel => 'Danmaku';

  @override
  String get mfaTitle => 'Authentification à deux facteurs';

  @override
  String get mfaSubtitle =>
      'Protégez la connexion avec un code d\'authentification';

  @override
  String get mfaStatusOn => 'Activé — code requis à la connexion';

  @override
  String get mfaStatusOff => 'Désactivé';

  @override
  String get mfaStatusUnknown => 'État indisponible';

  @override
  String get mfaEnable => 'Activer';

  @override
  String get mfaDisable => 'Désactiver';

  @override
  String get mfaEnabledMessage =>
      'L\'authentification à deux facteurs est activée. Les autres appareils ont été déconnectés.';

  @override
  String get mfaDisabledMessage =>
      'L\'authentification à deux facteurs est désactivée.';

  @override
  String get mfaScanQr =>
      'Scannez ce code QR avec votre application d\'authentification, puis saisissez le code à 6 chiffres affiché. Le secret n\'est montré qu\'une fois.';

  @override
  String get mfaManualSecret => 'Ou saisissez ce secret manuellement :';

  @override
  String get mfaCodeHint => 'Code à 6 chiffres';

  @override
  String get mfaVerify => 'Vérifier';

  @override
  String get mfaChallengeTitle => 'Saisissez votre code';

  @override
  String get mfaChallengeBody =>
      'Saisissez le code à 6 chiffres de votre application d\'authentification pour terminer la connexion.';

  @override
  String get mfaChallengeUnsupported =>
      'Ce compte utilise une méthode de vérification de connexion que Hutatsu ne peut pas terminer ici. Annulez pour vous déconnecter sur cet appareil.';

  @override
  String get mfaInvalidCode =>
      'Ce code n\'a pas été accepté. Vérifiez votre application d\'authentification et réessayez.';

  @override
  String get mfaMalformedCode => 'Saisissez le code à 6 chiffres.';

  @override
  String get mfaCooldown => 'Trop de tentatives de code. Réessayez plus tard.';

  @override
  String get mfaNotEnabledOnServer =>
      'L\'authentification à deux facteurs n\'est pas encore activée pour Hutatsu. Elle doit d\'abord être activée dans le tableau de bord Supabase.';

  @override
  String get mfaGateBlocked =>
      'Les paramètres à deux facteurs ne sont pas disponibles pour ce profil.';

  @override
  String get mfaUnavailable =>
      'Impossible de terminer. Vérifiez votre connexion et réessayez.';

  @override
  String get mfaAlreadyEnabled =>
      'L\'authentification à deux facteurs est déjà activée.';

  @override
  String get mfaNotEnabledOnAccount =>
      'L\'authentification à deux facteurs n\'est pas activée pour ce compte.';

  @override
  String get mfaDisableBody =>
      'Saisissez votre mot de passe et un code d\'authentification actuel. Les comptes qui se connectent uniquement via un fournisseur n\'ont pas de mot de passe et ne peuvent pas désactiver ceci ici.';

  @override
  String get mfaWrongPassword => 'Ce mot de passe n\'a pas été accepté.';

  @override
  String get mfaEnableWarning =>
      'Après vérification, les autres appareils sont déconnectés et un code sera requis à chaque connexion.';

  @override
  String get mfaCancelEnrollment => 'Annuler la configuration';

  @override
  String get statsShareBlocked =>
      'Le partage est indisponible pour le moment afin de protéger la confidentialité de ce profil.';

  @override
  String get aspectRatio => 'Rapport d\'aspect';

  @override
  String get portrait => 'Portrait';

  @override
  String get controlSlotTop => 'Barre supérieure';

  @override
  String get controlSlotLeft => 'Côté gauche';

  @override
  String get controlSlotRight => 'Côté droit';

  @override
  String get controlSlotHidden => 'Masqué';

  @override
  String get settingsProfiles => 'Profils';

  @override
  String settingsWatchingAs(String name) {
    return 'Visionnage en tant que $name';
  }

  @override
  String get settingsSignInToSync => 'Se connecter pour synchroniser';

  @override
  String get settingsTvRemoteControlSubtitle =>
      'Contrôlez ce TV avec votre téléphone';

  @override
  String get settingsTvRemoteConnectSubtitle => 'Se connecter à votre TV';

  @override
  String get settingsLinkService => 'Lier un service';

  @override
  String settingsTrackersConnected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count trackers connectés',
      one: '1 tracker connecté',
    );
    return '$_temp0';
  }

  @override
  String get settingsSourcePriority => 'Priorité des sources';

  @override
  String get settingsSourcePrioritySubtitle =>
      'Ordre dans lequel Auto Resolve essaie les sources';

  @override
  String get settingsThemeColour => 'Thème et couleur';

  @override
  String get settingsThemeColourSubtitle =>
      'Couleur d\'accent, mode sombre et police';

  @override
  String get settingsAppFace => 'Icône, splash et bannière';

  @override
  String get settingsAppFaceSubtitle =>
      'L\'apparence de l\'app avant son ouverture';

  @override
  String get settingsPosterCards => 'Cartes d\'affiche';

  @override
  String get settingsPosterCardsSubtitle =>
      'Forme et étiquettes des cartes de titres';

  @override
  String get settingsHomeRowsSubtitle =>
      'Les rangées affichées sur l\'Accueil et leur ordre';

  @override
  String get settingsSearchStyle => 'Style de recherche';

  @override
  String get settingsSearchStyleSubtitle =>
      'Choisissez Classique ou Nouveau pour la recherche';

  @override
  String get settingsSearchStyleNew => 'Nouveau';

  @override
  String get settingsSearchLayoutSubtitle =>
      'Comment les résultats des différentes sources s\'alignent';

  @override
  String get settingsBatchDownloadStyleSubtitle =>
      'L\'apparence de la feuille lors d\'une prise d\'épisodes en lot';

  @override
  String get settingsHomeBanner => 'Bannière d\'accueil';

  @override
  String get settingsHomeBannerBlurb =>
      'Comment le titre mis en avant s\'affiche sur l\'Accueil.';

  @override
  String get settingsHutatsuLogs => 'Journaux Hutatsu';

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
      'Pas encore de paroles. Importez un fichier .lrc pour ce titre.';

  @override
  String get echoLyricsImport => 'Importer .lrc';

  @override
  String get echoLyricsInvalid =>
      'Ce fichier n\'a pas pu être lu comme des paroles.';

  @override
  String get echoLyricsPlain => 'Paroles sans synchronisation';

  @override
  String get echoLyricsBlocked =>
      'Les paroles ne sont pas disponibles pour ce titre.';

  @override
  String get echoLyricsNotSaved =>
      'Non enregistré dans ce mode : les paroles importées restent en mémoire.';

  @override
  String get betaSeriesNotConfigured =>
      'BetaSeries is not configured in this build yet';

  @override
  String get spoilerShield => 'Bouclier anti-spoiler';

  @override
  String get spoilerShieldSubtitle =>
      'Flouter les synopsis et images d\'épisodes pas encore vus ; toucher pour révéler';

  @override
  String get spoilerHiddenTapToReveal =>
      'Spoiler masqué — toucher pour révéler';

  @override
  String get echoPersonalRadio => 'Radio personnelle';

  @override
  String get portableExportFile => 'Exporter en format ouvert (JSON + CSV)';

  @override
  String get portableExportSubtitle =>
      'Vos données en tableaux simples lisibles par toute application';

  @override
  String get portableExportTitle => 'Exporter en format ouvert ?';

  @override
  String get portableExportWarning =>
      'Ces fichiers ne sont PAS chiffrés : toute personne qui les obtient peut lire votre liste, votre historique et vos réglages. Les mots de passe et jetons sont exclus.';

  @override
  String portableExportSaved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fichiers d\'export enregistrés dans Downloads/Hutatsu.',
      one: '$count fichier d\'export enregistré dans Downloads/Hutatsu.',
    );
    return '$_temp0';
  }

  @override
  String get humanErrorOffline =>
      'Pas de connexion. Vérifiez votre internet, puis réessayez.';

  @override
  String get humanErrorTimeout =>
      'Cela a pris trop de temps. Vérifiez votre connexion, puis réessayez.';

  @override
  String get humanErrorRateLimited =>
      'Trop de requêtes pour le moment. Attendez un instant, puis réessayez.';

  @override
  String get humanErrorBlocked =>
      'Cette source bloque la requête. Ouvrez-la dans le navigateur ou essayez une autre source.';

  @override
  String get humanErrorNotFound =>
      'Introuvable. Vérifiez le lien ou essayez une autre source.';

  @override
  String get humanErrorServer =>
      'Le serveur de la source a eu un problème. Attendez un instant, puis réessayez.';

  @override
  String get humanErrorInvalid =>
      'Ces données n\'ont pas pu être lues. Vérifiez le lien ou essayez une autre source.';

  @override
  String get humanErrorStorage =>
      'Hutatsu n\'a pas pu enregistrer sur cet appareil. Libérez de l\'espace, puis réessayez.';

  @override
  String get humanErrorUnknown =>
      'Quelque chose s\'est mal passé. Réessayez ou essayez une autre source.';

  @override
  String get brightnessSwipe => 'Balayer la luminosité';

  @override
  String get volumeSwipe => 'Balayer le volume';

  @override
  String get swapBrightnessVolumeSides => 'Inverser luminosité et volume';

  @override
  String get gestureSensitivity => 'Sensibilité des gestes';

  @override
  String get gestureSensitivityLow => 'Faible';

  @override
  String get gestureSensitivityNormal => 'Normale';

  @override
  String get gestureSensitivityHigh => 'Élevée';

  @override
  String get modePresetTitle => 'Mode preset';

  @override
  String get detailOfflineTitle => 'Hors ligne — détails enregistrés';

  @override
  String detailOfflineBody(String saved) {
    return 'Enregistré $saved. Les épisodes, chapitres et la progression peuvent être obsolètes jusqu\'à la reconnexion.';
  }

  @override
  String get detailOfflineJustNow => 'à l\'instant';

  @override
  String detailOfflineMinutesAgo(int minutes) {
    return 'il y a $minutes min';
  }

  @override
  String detailOfflineHoursAgo(int hours) {
    return 'il y a $hours h';
  }

  @override
  String detailOfflineDaysAgo(int days) {
    return 'il y a $days j';
  }

  @override
  String get bulkSelect => 'Sélection multiple';

  @override
  String get newSmartList => 'Nouvelle liste intelligente';

  @override
  String get smartListName => 'Nom de la liste intelligente';

  @override
  String get addToCategory => 'Ajouter à une catégorie';

  @override
  String bulkRemoveConfirm(int count) {
    return 'Retirer $count titres de votre liste ?';
  }

  @override
  String get deleteSmartListConfirm =>
      'Supprimer cette liste intelligente ? Vos titres restent dans votre liste.';

  @override
  String get music => 'Musique';

  @override
  String get musicContinueListening => 'Reprendre l’écoute';

  @override
  String get musicFavorites => 'Favoris';

  @override
  String get musicPlaylists => 'Vos playlists';

  @override
  String get musicCreatePlaylist => 'Créer une playlist';

  @override
  String get musicPlaylistName => 'Nom de la playlist';

  @override
  String get musicAddToPlaylist => 'Ajouter à la playlist';

  @override
  String get musicNoSource =>
      'Aucune source musicale n’est encore active. Ajoutez un index Echo et activez une extension musicale pour remplir ce tableau de bord.';

  @override
  String get musicManageSources => 'Gérer les sources';

  @override
  String get musicSearchHint => 'Titre, album, artiste ou playlist';

  @override
  String get musicAll => 'Tout';

  @override
  String get musicSongs => 'Titres';

  @override
  String get musicEmptyFavorites =>
      'Aucun favori pour l’instant. Touchez le cœur d’un titre pour le garder ici.';

  @override
  String get musicEmptyHistory =>
      'Rien n’a encore été lu. Les titres lus apparaîtront ici.';

  @override
  String get musicEmptyPlaylists =>
      'Aucune playlist pour l’instant. Créez-en une et ajoutez des titres depuis la recherche.';

  @override
  String get musicDownloadsNote =>
      'Aucun téléchargement. Téléchargez un livre audio LibriVox depuis son menu et ses chapitres vivront ici pour l\'écoute hors ligne.';

  @override
  String get musicDownloadUnavailable => 'Télécharger (pas encore actif)';

  @override
  String get musicClearHistory => 'Effacer';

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
    return 'Notifications, $count non lues';
  }

  @override
  String get markRead => 'Marquer comme lu';

  @override
  String get inboxDownloadDone => 'Téléchargement terminé';

  @override
  String get inboxDownloadFailed => 'Échec du téléchargement';

  @override
  String inboxExtensionsUpdatedBody(int updated, int deferred) {
    return '$updated mises à jour · $deferred à confirmer dans Sources';
  }

  @override
  String get inboxPrivateHidden =>
      'Les notifications sont masquées dans ce mode.';

  @override
  String get syncCenterTitle => 'Synchronisation';

  @override
  String get syncCenterTileHint => 'État et conflits de synchronisation';

  @override
  String get syncCenterThisDevice => 'Cet appareil';

  @override
  String get syncCenterOtherDevices => 'Autres appareils';

  @override
  String get syncCenterOtherDevicesBody =>
      'Les autres appareils ne sont pas enregistrés dans cette application et ne peuvent donc pas être listés ici. Les changements d\'un autre appareil apparaissent ci-dessous comme conflits, ou retiennent le verrou du profil pendant sa synchronisation.';

  @override
  String get syncCenterLastSyncNever =>
      'Pas encore synchronisé sur cet appareil';

  @override
  String syncCenterLastSync(String time) {
    return 'Dernière synchronisation $time';
  }

  @override
  String syncCenterPending(int count) {
    return '$count en attente de synchronisation';
  }

  @override
  String syncCenterConflicts(int count) {
    return 'Conflits ($count)';
  }

  @override
  String get syncCenterUpToDate => 'Tout est synchronisé';

  @override
  String get syncCenterSyncNow => 'Synchroniser maintenant';

  @override
  String get syncCenterSyncing => 'Synchronisation…';

  @override
  String get syncCenterPausedKids =>
      'La synchronisation est en pause pour les profils Enfants.';

  @override
  String get syncCenterPausedIncognito =>
      'La synchronisation est désactivée en navigation privée. Rien ne se synchronise en mode privé.';

  @override
  String get syncCenterPausedGuest =>
      'La synchronisation est en pause pour les invités. Connectez-vous pour synchroniser.';

  @override
  String get syncCenterPausedIdentity =>
      'La synchronisation est en pause jusqu\'au chargement de votre profil.';

  @override
  String get syncCenterPausedSignIn =>
      'Connectez-vous pour synchroniser entre appareils.';

  @override
  String get syncCenterUnavailable =>
      'La synchronisation est indisponible pour le moment.';

  @override
  String get syncCenterNoConflicts =>
      'Aucun conflit. Les changements d\'un autre appareil en conflit avec celui-ci apparaîtront ici pour que vous choisissiez.';

  @override
  String get syncCenterConflictTitle => 'Résoudre le conflit';

  @override
  String get syncCenterConflictBody =>
      'Cet élément a changé sur cet appareil et sur un autre. Aucune version n\'a été écrasée.';

  @override
  String get syncCenterKeepThisDevice => 'Garder la version de cet appareil';

  @override
  String get syncCenterKeepOtherDevice =>
      'Garder la version de l\'autre appareil';

  @override
  String get syncCenterConfirmKeepThis =>
      'La version de cet appareil remplacera celle de l\'autre lors de la synchronisation.';

  @override
  String get syncCenterConfirmKeepOther =>
      'La version de l\'autre appareil reste et le changement de celui-ci est abandonné.';

  @override
  String get syncCenterDeleted => 'supprimé';

  @override
  String get syncCenterEdited => 'modifié';

  @override
  String syncCenterServerVersion(int version) {
    return 'version $version';
  }

  @override
  String syncCenterDetected(String time) {
    return 'détecté $time';
  }

  @override
  String get syncCenterLeaseHeld =>
      'Un profil est utilisé sur un autre appareil ; certains changements attendent.';

  @override
  String get syncCenterErrorGeneric =>
      'La dernière synchronisation ne s\'est pas terminée. Les changements restent en file sur cet appareil.';

  @override
  String get syncCollectionReadingHistory => 'Historique de lecture';

  @override
  String get syncCollectionSeriesGroups => 'Groupes de séries';

  @override
  String get syncCollectionSubscriptions => 'Abonnements';

  @override
  String get syncCollectionBackup => 'Sauvegarde';

  @override
  String get accessibilityTitle => 'Accessibilité';

  @override
  String get accessibilitySubtitle =>
      'Taille de police, contraste, mouvement et sous-titres';

  @override
  String get accessibilityBlurb =>
      'Essayez chaque changement dans l’aperçu d’abord. Rien ne change avant de toucher Appliquer et de confirmer ; Annuler abandonne le brouillon.';

  @override
  String get accessibilityPreview => 'Aperçu';

  @override
  String get accessibilityPreviewSample =>
      'Le renard brun rapide saute par-dessus le chien paresseux';

  @override
  String get accessibilityFontSize => 'Taille de police';

  @override
  String get accessibilityFontSizeHint =>
      'Taille du texte de l’app, en plus de celle du système';

  @override
  String get accessibilityHighContrast => 'Contraste élevé';

  @override
  String get accessibilityHighContrastHint =>
      'Texte secondaire et séparateurs renforcés';

  @override
  String get accessibilityReduceMotion => 'Réduire les mouvements';

  @override
  String get accessibilityReduceMotionHint =>
      'Désactiver les animations de listes et autres mouvements';

  @override
  String get accessibilitySubtitleSize => 'Taille des sous-titres';

  @override
  String get accessibilitySubtitleSizeHint =>
      'Taille du texte des sous-titres dans le lecteur ; le style complet reste dans le lecteur';

  @override
  String get accessibilityConfirmTitle => 'Appliquer ces changements ?';

  @override
  String get accessibilityConfirmBody =>
      'Ces réglages d’accessibilité seront enregistrés sur cet appareil.';

  @override
  String get accessibilityConfirmSessionBody =>
      'Le mode navigation privée est actif : ces réglages ne s’appliquent qu’à cette session et ne sont pas enregistrés.';

  @override
  String get accessibilityBlocked =>
      'Seul un profil adulte chargé peut modifier les réglages d’accessibilité. Les profils Kids et un profil pas encore chargé sont bloqués.';

  @override
  String get accessibilitySessionOnly =>
      'Navigation privée active : changements pour cette session uniquement, non enregistrés.';

  @override
  String get accessibilitySaved => 'Réglages d’accessibilité enregistrés';

  @override
  String get accessibilitySessionApplied =>
      'Appliqué pour cette session uniquement';

  @override
  String get accessibilityUnsaved =>
      'Changements non enregistrés — aperçu seulement avant application';

  @override
  String get dataSaver => 'Économie de données';

  @override
  String get dataSaverSubtitle => 'Un interrupteur limite les données partout';

  @override
  String get dataSaverBlurb =>
      'Quand l\'économie de données est activée, Hutatsu consomme moins de forfait sur toutes les surfaces ci-dessous. Vos réglages enregistrés ne changent pas — la désactiver les restaure exactement.';

  @override
  String get dataSaverEffectQuality => 'Qualité automatique plafonnée à 480p';

  @override
  String get dataSaverEffectPrefetch =>
      'Pas de préchargement spéculatif sur les fiches';

  @override
  String get dataSaverEffectImages => 'Affiches et fonds un cran plus petits';

  @override
  String get dataSaverEffectDownloads =>
      'Téléchargements intelligents et torrents attendent le Wi-Fi';

  @override
  String get dataSaverEffectTrailer =>
      'Les bandes-annonces ne démarrent pas toutes seules';

  @override
  String get dataSaverManualNote =>
      'Choisir une qualité supérieure à la main dans le lecteur reste possible — seuls les choix automatiques sont plafonnés.';

  @override
  String get scheduleExportFailed =>
      'Impossible d\'exporter le calendrier sur cet appareil.';

  @override
  String get managedExtensionsChangelog => 'Journal des modifications';

  @override
  String get echoLyricsTranslate => 'Traduction';

  @override
  String get echoLyricsOffset => 'Décalage';

  @override
  String get echoLyricsTranslateFailed =>
      'Traduction indisponible pour ces paroles.';

  @override
  String get audioEq => 'Égaliseur audio';

  @override
  String get audioEqPresetFlat => 'Plat';

  @override
  String get audioEqPresetDialog => 'Dialogue';

  @override
  String get audioEqPresetBass => 'Basses';

  @override
  String get audioEqPresetDetail => 'Détail';

  @override
  String get audioEqPresetNight => 'Nuit';

  @override
  String audioEqToast(String preset) {
    return 'Égaliseur audio : $preset';
  }

  @override
  String get haptics => 'Retours haptiques';

  @override
  String get hapticIntensityLight => 'Léger';

  @override
  String get hapticIntensityFull => 'Complet';

  @override
  String get spoilerShieldUnavailableSubtitle =>
      'Indisponible avant le chargement de votre profil.';

  @override
  String get spoilerShieldReveal => 'Touchez pour révéler le spoiler';

  @override
  String get modeIndicatorOffline => 'Hors ligne';

  @override
  String get themeAndColour => 'Thème et couleur';

  @override
  String get backgroundColour => 'Couleur de fond';

  @override
  String get backgroundColourSubtitle =>
      'Derrière chaque écran ; Accueil et Détail utilisent la teinte adaptative lorsqu’elle est activée. Reste sombre pour un texte lisible';

  @override
  String get adaptiveColour => 'Couleur adaptative';

  @override
  String get adaptiveColourSubtitle =>
      'Teinte le fond d’Accueil et de Détail à partir de la couleur de l’affiche';

  @override
  String get posterAccent => 'Accent de l\'affiche';

  @override
  String get posterAccentSubtitle =>
      'La couleur d\'accent suit l\'affiche sur l\'accueil et le détail. Désactivé conserve votre couleur choisie. Inutilisé sur TV, profils enfants et en navigation privée.';

  @override
  String get titleArtwork => 'Visuel du titre';

  @override
  String get titleArtworkSubtitle =>
      'Affiche le logo officiel du titre au lieu du texte simple dans Détail';

  @override
  String get appFont => 'Police de l’app';

  @override
  String get appFontSubtitle => 'Tout dans l’app est dessiné avec cette police';

  @override
  String get behaviour => 'Comportement';

  @override
  String get reverseEpisodeListAlwaysOn =>
      'Toujours inverser la liste des épisodes';

  @override
  String get reverseEpisodeListSubtitle =>
      'Chaque écran de détail s’ouvre du plus récent au plus ancien ; le bouton de liste l’inverse encore pour cette visite';

  @override
  String get hapticFeedback => 'Retour haptique';

  @override
  String get hapticFeedbackSubtitle =>
      'Petites vibrations lors des appuis et gestes ; jamais sur un profil Enfant ni en navigation privée';

  @override
  String get turnOffPureBlackBackgroundFirst =>
      'Désactivez d’abord le fond noir pur';

  @override
  String backgroundColourPreview(String hueName) {
    return '$hueName · aperçu';
  }

  @override
  String get colourOrange => 'Orange';

  @override
  String get colourLime => 'Citron vert';

  @override
  String get colourTeal => 'Sarcelle';

  @override
  String get colourCyan => 'Cyan';

  @override
  String get colourAzure => 'Azur';

  @override
  String get colourBlue => 'Bleu';

  @override
  String get colourIndigo => 'Indigo';

  @override
  String get colourViolet => 'Violet';

  @override
  String get colourMagenta => 'Magenta';

  @override
  String get colourMuted => 'Atténué';

  @override
  String get colourSoft => 'Doux';

  @override
  String get colourRich => 'Riche';

  @override
  String get colourFull => 'Plein';

  @override
  String get colourDim => 'Faible';

  @override
  String get colourDeep => 'Profond';

  @override
  String get colourMax => 'Max';

  @override
  String get systemDefaultFontSubtitle =>
      'Police par défaut de votre téléphone';

  @override
  String get fontPreviewSubtitle => 'Regardez anime, films et séries';

  @override
  String get downloadsOnFirstUse => 'Téléchargée à la première utilisation';

  @override
  String get fontDownloadFailed =>
      'Impossible de télécharger cette police — toujours en ligne ?';

  @override
  String get posterCardsTitle => 'Cartes d’affiche';

  @override
  String get posterCardsSubtitle => 'Forme et étiquettes des cartes de titres';

  @override
  String get posterCardShape => 'Forme';

  @override
  String get posterCardPortrait => 'Portrait';

  @override
  String get posterCardLandscape => 'Paysage';

  @override
  String get posterCardLandscapeNote =>
      'Le paysage utilise une image de fond si disponible. Sinon, l’affiche complète s’affiche sans recadrage.';

  @override
  String get posterCardSizeSection => 'Taille';

  @override
  String get posterPortraitCardSize => 'Taille des cartes portrait';

  @override
  String get posterLandscapeCardSize => 'Taille des cartes paysage';

  @override
  String get posterCardSizeNote =>
      'La taille s’applique aux rangées et grilles d’affiches dans toute l’application.';

  @override
  String get posterCardTitleSection => 'Titre';

  @override
  String get posterTitlePlacement => 'Position du titre';

  @override
  String get posterTitlePlacementAutomatic => 'Automatique';

  @override
  String get posterTitlePlacementInside => 'Dans l’image';

  @override
  String get posterTitlePlacementBelow => 'Sous l’image';

  @override
  String get posterCardTitleArtwork => 'Illustration du titre';

  @override
  String get posterCardTitleArtworkSubtitle =>
      'Utiliser le vrai logo si disponible, sinon afficher du texte';

  @override
  String get posterCardLabels => 'Étiquettes';

  @override
  String get posterSourceReportedSubtitle =>
      'Affiché lorsque la source le signale';

  @override
  String get posterSubDubBadge => 'Sous-titres / doublage';

  @override
  String get posterScoreBadgeSubtitle => 'Note du catalogue si disponible';

  @override
  String get posterGenreBadgeSubtitle => 'Premier genre disponible';

  @override
  String get posterGenreLandscapeOnlySubtitle =>
      'Disponible uniquement sur les cartes paysage';

  @override
  String get posterAdultBadge => 'Classification 18+';

  @override
  String get posterAdultBadgeSubtitle =>
      'Uniquement pour les titres explicitement marqués adultes';

  @override
  String get posterWatchProgressBadge => 'Progression de visionnage';

  @override
  String get posterWatchProgressBadgeSubtitle =>
      'Uniquement lorsque votre suivi fournit un nombre d’épisodes vus';

  @override
  String get posterCardSizeSmall => 'Petit';

  @override
  String get posterCardSizeLarge => 'Grand';

  @override
  String get modeKids => 'Enfants';

  @override
  String get modeKidsActive => 'Le mode enfants est activé';

  @override
  String get modeOffline => 'Hors ligne';

  @override
  String get modeOfflineActive => 'Hors ligne, aucune connexion Internet';

  @override
  String get coachMarkGotIt => 'Compris';

  @override
  String get coachMarksSetting => 'Astuces de fonctions';

  @override
  String get coachMarksSettingSubtitle =>
      'Afficher des astuces uniques quand une fonction apparaît pour la première fois';

  @override
  String get coachMarkSettingsSearchTitle => 'Trouve un réglage rapidement';

  @override
  String get coachMarkSettingsSearchBody =>
      'Tape dans la recherche ci-dessus pour aller directement à un réglage sans parcourir toutes les sections.';

  @override
  String get coachMarkDownloadsTitle => 'Tes téléchargements sont ici';

  @override
  String get coachMarkDownloadsBody =>
      'Les épisodes et chapitres téléchargés apparaissent ici et se lisent hors ligne. Ouvre un titre pour gérer ses épisodes.';

  @override
  String get globalCatalog => 'Catalogue global';

  @override
  String get globalCatalogUnavailable =>
      'Le catalogue global n\'a pas pu être joint.';

  @override
  String get detailEpisodeSourceMatrixTitle => 'Disponibilité épisode × source';

  @override
  String get detailEpisodeSourceMatrixNote =>
      'Les sources apparaissent une fois un épisode résolu ou téléchargé. Les épisodes non vérifiés sont inconnus, pas indisponibles, et une source absente d\'une liste résolue ne prouve pas qu\'elle n\'a pas l\'épisode.';

  @override
  String get detailEpisodeSourceAvailable => 'Disponible';

  @override
  String get detailEpisodeSourceNotInResolve => 'Absent de la liste résolue';

  @override
  String get detailEpisodeSourceUnknown => 'Inconnu';

  @override
  String get detailEpisodeSourceSubtitle => 'Sous-titres';

  @override
  String get detailEpisodeSourceSubtitleUnknown => 'inconnus';

  @override
  String get detailEpisodeSourceSubtitleNone => 'aucun sur cette source';

  @override
  String get detailEpisodeSourceAudioUnknown => 'inconnu';

  @override
  String detailEpisodeSourceUnknownEpisodes(int count) {
    return '$count épisodes pas encore vérifiés';
  }

  @override
  String detailEpisodeSourceMoreSources(int count) {
    return '$count autres sources connues non affichées';
  }

  @override
  String get localLibraryTitle => 'Bibliothèque locale';

  @override
  String get localLibrarySubtitle =>
      'Fichiers EPUB, CBZ et PDF sur cet appareil';

  @override
  String get localLibraryImport => 'Importer un livre';

  @override
  String get localLibraryEmpty =>
      'Aucun livre local pour le moment. Importez un fichier EPUB, CBZ ou PDF.';

  @override
  String get localLibraryGateClosed =>
      'La bibliothèque locale n\'est pas disponible pour ce profil pour le moment.';

  @override
  String localLibraryNoReader(String format) {
    return 'Pas encore de lecteur pour $format. Le fichier reste dans votre bibliothèque locale.';
  }

  @override
  String get localLibraryDeleteTitle => 'Supprimer ce livre ?';

  @override
  String get localLibraryDeleteBody =>
      'Le fichier importé sera retiré de cet appareil.';

  @override
  String get localLibraryDeleteFailed => 'Ce livre n\'a pas pu être supprimé.';

  @override
  String get localLibraryImportFailed => 'Ce fichier n\'a pas pu être importé.';

  @override
  String get localLibraryImported => 'Livre importé';

  @override
  String get localLibraryAlreadyPresent =>
      'Ce livre est déjà dans votre bibliothèque locale.';

  @override
  String get localLibraryOpenFailed => 'Ce livre n\'a pas pu être ouvert.';

  @override
  String get subtitleStyleLocked =>
      'Le style des sous-titres est verrouillé pour les profils Enfant, la navigation privée ou pendant le chargement de votre profil.';

  @override
  String get supportSubtitle =>
      'Signalez un problème et prévisualisez exactement ce qui est envoyé. Rien ne quitte cet appareil sans votre consentement.';

  @override
  String get supportCategory => 'Catégorie';

  @override
  String get supportCategoryBug => 'Bug';

  @override
  String get supportCategoryCrash => 'Plantation';

  @override
  String get supportCategoryPlayback => 'Lecture';

  @override
  String get supportCategoryReader => 'Lecteur';

  @override
  String get supportCategoryOther => 'Autre';

  @override
  String get supportNote => 'Que s\'est-il passé ?';

  @override
  String get supportNoteHint =>
      'Décrivez le problème et ce que vous attendiez à la place.';

  @override
  String get supportContextTitle => 'Contexte qui serait envoyé';

  @override
  String get supportIncludeLogs => 'Inclure le journal de diagnostic';

  @override
  String get supportIncludeLogsBody =>
      'Joignez le journal de l\'application et le contexte ci-dessus pour reproduire le problème. Les secrets sont masqués avant l\'envoi.';

  @override
  String get supportSend => 'Envoyer le rapport';

  @override
  String get supportShareText => 'Partager en texte';

  @override
  String supportCooldown(int seconds) {
    return 'Attendre ${seconds}s';
  }

  @override
  String get crashReportsBody => 'Envoyer des rapports de plantage anonymes';

  @override
  String get statsStreakToggle => 'Afficher la série';

  @override
  String get statsStreakToggleHint =>
      'Masquer la série n arrête pas l enregistrement et ne supprime pas l historique. Réactivez-la pour voir le vrai compte.';

  @override
  String get becauseYouLessLikeThis => 'Moins comme ça';

  @override
  String get becauseYouLessLikeThisDone =>
      'C\'est noté : on en montrera moins comme ça.';

  @override
  String get scheduleViewList => 'Liste';

  @override
  String get scheduleViewCalendar => 'Calendrier';

  @override
  String get scheduleWeekPrevious => 'Semaine précédente';

  @override
  String get scheduleWeekNext => 'Semaine suivante';

  @override
  String get scheduleWeekCurrent => 'Cette semaine';

  @override
  String get scheduleCalendarEmptyDay => 'Aucun épisode suivi';

  @override
  String get scheduleCalendarEmptyWeek => 'Aucun épisode suivi cette semaine';

  @override
  String get scheduleCalendarHidden =>
      'Le calendrier hebdomadaire est masqué pour les profils Enfant et navigation privée.';

  @override
  String get schedulePartialAiring =>
      'Certaines diffusions n\'ont pas pu être chargées — cette liste est peut-être incomplète.';

  @override
  String get modeIndicatorKids => 'Enfant';

  @override
  String get emailRequired => 'L\'e-mail est requis';

  @override
  String get invalidEmail => 'Saisissez une adresse e-mail valide';

  @override
  String get passwordRequired => 'Le mot de passe est requis';

  @override
  String get nameRequired => 'Le nom est requis';

  @override
  String get passwordWeak => 'Faible';

  @override
  String get passwordFair => 'Moyen';

  @override
  String get passwordStrong => 'Fort';

  @override
  String get passwordVeryStrong => 'Très fort';

  @override
  String get navStyleSection => 'Style de navigation';

  @override
  String get navStyleDock => 'Dock';

  @override
  String get navStyleLiquidGlass => 'Verre liquide';

  @override
  String get navGlassQualitySection => 'Qualité du verre';

  @override
  String get navGlassQualityPremium => 'Premium';

  @override
  String get navGlassQualityStandard => 'Standard';

  @override
  String get navGlassQualityPremiumSubtitle =>
      'Effet de verre le plus détaillé';

  @override
  String get navGlassQualityStandardSubtitle =>
      'Effet plus léger pour un défilement plus fluide';

  @override
  String get navGlassBlurBackground => 'Flouter l’arrière-plan';

  @override
  String get navGlassBlurBackgroundSubtitle =>
      'Adoucit l’illustration derrière la barre liquide';

  @override
  String get navLiquidBehavior => 'Comportement de navigation';

  @override
  String get navKeepExpanded => 'Garder la navigation déployée';

  @override
  String get navKeepExpandedSubtitle =>
      'Garder les onglets et libellés visibles pendant le défilement';

  @override
  String get navNavbarVisibility => 'Visibilité de la barre de navigation';

  @override
  String get navVisibilityOffDefault => 'Désactivé (par défaut)';

  @override
  String get navVisibilityOff => 'Désactivé';

  @override
  String get navVisibilitySubtitle =>
      'Assombrit tout l’arrière-plan en verre pour des icônes plus nettes.';

  @override
  String get navChangeContentMode => 'Changer le mode de contenu';

  @override
  String get navGlassTint => 'Teinte du verre';

  @override
  String get navGlassTintSubtitle =>
      'Réglez la barre d’onglets et le bouton de mode ensemble.';

  @override
  String get navGlassTintWhite => 'Blanc';

  @override
  String get navGlassTintBlack => 'Noir';

  @override
  String navGlassTintBlackPercent(int percent) {
    return 'Teinte noire à $percent%';
  }

  @override
  String get downloadQueueTitle => 'File de téléchargement';

  @override
  String get downloadQueueDragPriority =>
      'Faites glisser pour définir la priorité';

  @override
  String get downloadQueueWaitingWifi =>
      'En attente du Wi-Fi (connexion limitée)';

  @override
  String get downloadQueueQueued => 'En file';

  @override
  String get downloadQueueFailedNoReason =>
      'Échec du téléchargement. Aucune raison enregistrée.';

  @override
  String downloadQueueSpaceDownloaded(String size) {
    return 'Téléchargé $size';
  }

  @override
  String downloadQueueSpaceNeedsMore(String size) {
    return 'la file nécessite environ $size de plus';
  }

  @override
  String downloadQueueUnknownSizeQueued(int count) {
    return '$count en file, taille inconnue';
  }

  @override
  String downloadQueueUnknownSizeDownloaded(int count) {
    return '$count téléchargés, taille inconnue';
  }

  @override
  String get downloadQueueBlockedIdentity =>
      'La file de téléchargement est indisponible tant que votre profil n\'est pas chargé.';

  @override
  String get downloadQueueBlockedIncognito =>
      'La file de téléchargement est indisponible en mode incognito.';

  @override
  String get readerBookmarksNotes => 'Signets et notes';

  @override
  String get readerMarksSessionOnly =>
      'Cette session uniquement — rien n\'est enregistré.';

  @override
  String get readerMarksEmpty =>
      'Aucune page marquée dans ce chapitre pour l\'instant.';

  @override
  String readerMarkPage(int page) {
    return 'Page $page';
  }

  @override
  String get readerMarkEditNote => 'Modifier la note';

  @override
  String get readerMarkRemove => 'Retirer la marque';

  @override
  String readerMarkNoteOnPage(int page) {
    return 'Note sur la page $page';
  }

  @override
  String get readerBookmarkPage => 'Marquer la page';

  @override
  String get readerRemovePageBookmark => 'Retirer le signet de page';

  @override
  String readerMarkNoteTitle(int page) {
    return 'Note · page $page';
  }

  @override
  String get readerMarkNoteHint => 'Écrivez une note pour cette page';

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
  String get profileTurnOffWhoWatchingTitle => 'Désactiver « Qui regarde ? »';

  @override
  String get profileTurnOffWhoWatchingBody =>
      'L’application s’ouvrira directement sur le profil actif, sans code PIN au lancement. Les codes PIN des profils restent actifs lors du changement de profil dans l’application.';

  @override
  String get profileDeleteTitle => 'Supprimer le profil ?';

  @override
  String profileDeleteBody(String name) {
    return 'Supprimer $name ainsi que ses listes enregistrées et sa progression de ce compte ?';
  }

  @override
  String profileRecoveryTitle(String name) {
    return '$name n’est que sur ce téléphone';
  }

  @override
  String get profileRecoveryBody =>
      'Ce profil est absent de la synchronisation cloud. Il a peut-être été créé hors ligne ou supprimé sur un autre appareil. Restaure-le uniquement si tu le veux sur tous tes appareils. Ses données locales sont en sécurité dans tous les cas.';

  @override
  String get profileDontAskAgain => 'Ne plus demander';

  @override
  String get profileRestoreToCloud => 'Restaurer dans le cloud';

  @override
  String get profileRestoreFailed =>
      'Impossible de restaurer le profil. Réessaie plus tard.';

  @override
  String get profileWhoWatching => 'Qui regarde ?';

  @override
  String get profilePickUpLeftOff => 'Reprenez où vous vous étiez arrêté.';

  @override
  String profileReadyNextWatch(String name) {
    return 'Prêt pour la suite, $name ?';
  }

  @override
  String get profileChooseWhoWatching =>
      'Choisissez qui regarde. Chaque profil conserve sa propre liste et sa progression.';

  @override
  String get profileAskWhoOnLaunch => 'Demander qui regarde au lancement';

  @override
  String get profileAskWhoOnLaunchSubtitle =>
      'Désactivé ouvre directement le profil actif, même s\'il a un code PIN.';

  @override
  String get profileAskOnLaunch => 'Demander au lancement';

  @override
  String get profileAskOnLaunchSubtitle =>
      'Afficher le sélecteur de profil à l\'ouverture de l\'app.';

  @override
  String get profileCreateAnother => 'Créer un autre profil sur ce compte';

  @override
  String profileMaxReachedCount(int max) {
    return 'Maximum de $max profils atteint';
  }

  @override
  String get profileMaxReached => 'Nombre maximal de profils atteint';

  @override
  String get profileManageProfiles => 'Gérer les profils';

  @override
  String get profileOtherProfiles => 'Autres profils';

  @override
  String get profileCurrentProfile => 'Profil actuel';

  @override
  String get profileSwitchProfileAction => 'Changer de profil';

  @override
  String profileRecover(String name) {
    return 'Récupérer $name';
  }

  @override
  String get profileAvailableDeviceOnly =>
      'Disponible uniquement sur cet appareil';

  @override
  String get profileLockedProfile => 'Profil verrouillé';

  @override
  String profileSelectProfile(String name) {
    return 'Sélectionner le profil $name';
  }

  @override
  String profileEditNamed(String name) {
    return 'Modifier $name';
  }

  @override
  String profileDeleteNamed(String name) {
    return 'Supprimer $name';
  }

  @override
  String get profileDefaultProfile => 'Profil par défaut';

  @override
  String get profileLockSaveRecoveryCode =>
      'Enregistrez votre code de récupération';

  @override
  String get profileLockRecoveryCodePrivateBody =>
      'Gardez ce code secret. Vous en aurez besoin si vous oubliez le code PIN de ce profil. Changer le code PIN remplace ce code.';

  @override
  String get profileLockSavedIt => 'Je l’ai enregistré';

  @override
  String profileLockDigitsEntered(int count) {
    return '$count chiffres saisis';
  }

  @override
  String get profileLockBackspace => 'Retour arrière';

  @override
  String get profileLockEnter46DigitPin =>
      'Saisissez un code PIN de 4 ou 6 chiffres.';

  @override
  String get profileLockPreviousPinBody =>
      'Si cet appareil utilisait un autre code PIN avant la synchronisation, saisissez aussi cet ancien code.';

  @override
  String get profileLockPreviousPinHint => 'Ancien code PIN sur cet appareil';

  @override
  String get profileLockForgotPin => 'Code PIN oublié ?';

  @override
  String get profileLockEnterCurrentPin => 'Saisissez votre code PIN actuel.';

  @override
  String profileLockEnterAllDigits(int length) {
    return 'Saisissez les $length chiffres.';
  }

  @override
  String get profileLockChoose46DigitPin =>
      'Choisissez un code PIN de 4 ou 6 chiffres.';

  @override
  String get profileLockRemoveTitle => 'Supprimer le verrouillage du profil';

  @override
  String get profileLockEnableFingerprint => 'Activer l’empreinte digitale';

  @override
  String get profileLockCurrentPin => 'Code PIN actuel';

  @override
  String get profileLockEnterNewPin => 'Saisissez un nouveau code PIN';

  @override
  String get profileLockChooseNew46DigitPin =>
      'Choisissez un nouveau code PIN de 4 ou 6 chiffres';

  @override
  String get profileLockUseFingerprintOnPhone =>
      'Utiliser l’empreinte digitale sur ce téléphone';

  @override
  String get profileLockFingerprintBody =>
      'Votre code PIN fonctionne toujours. Les autres appareils gardent leur propre réglage.';

  @override
  String get profileLockChoosePinLength =>
      'Choisissez la longueur de votre code PIN';

  @override
  String profileLockDigitsCount(int length) {
    return '$length chiffres';
  }

  @override
  String get profileLockUseKeypad => 'Utiliser le clavier PIN';

  @override
  String get profileLockUseLegacyPin => 'Utiliser l’ancien code PIN';

  @override
  String get profileLockEditCurrentPin => 'Modifier le code PIN actuel';

  @override
  String get profileLockChangePinLength => 'Changer la longueur du code PIN';

  @override
  String get profileLockRecoverTitle => 'Récupérer le code PIN du profil';

  @override
  String get profileLockRecoverBody =>
      'Utilisez le code de récupération secret enregistré lors de la création du code PIN de ce profil.';

  @override
  String get profileLockRecoveryCodeHint => 'Code de récupération';

  @override
  String get profileLockNewPinHint => 'Nouveau code PIN (4 ou 6 chiffres)';

  @override
  String get profileLockResetPin => 'Réinitialiser le code PIN';

  @override
  String get accountExportTitle => 'Exporter mes données';

  @override
  String get accountExportBody =>
      'Crée un fichier JSON avec votre compte, vos profils, votre bibliothèque, votre historique, vos réglages et vos notifications. Les mots de passe, jetons et secrets ne sont jamais inclus. La configuration des sources est exclue car elle peut contenir des identifiants — utilisez Sauvegarde et restauration pour cela.';

  @override
  String get accountExportUnavailable =>
      'L\'exportation n\'est pas disponible pour le moment. Rien n\'a été exporté.';

  @override
  String get accountExportShareSubject => 'Exportation des données Hutatsu';

  @override
  String get accountExportShareFailed =>
      'Impossible de partager le fichier d\'exportation.';

  @override
  String get accountDeleted => 'Votre compte a été supprimé.';

  @override
  String get accountDeleteReauthFailed =>
      'La réauthentification a échoué. Votre compte n\'a pas été supprimé.';

  @override
  String get accountDeleteServerUnavailable =>
      'La suppression du compte n\'est pas encore disponible sur le serveur. Votre compte n\'a pas été supprimé.';

  @override
  String get accountDeleteServerFailed =>
      'Le serveur n\'a pas pu supprimer votre compte. Il n\'a pas été supprimé — réessayez plus tard.';

  @override
  String get accountDeleteMfaUnknown =>
      'Impossible de vérifier l\'état à deux facteurs. Votre compte n\'a pas été supprimé.';

  @override
  String get accountDeleteUnavailableProfile =>
      'La suppression n\'est pas disponible dans ce profil ou ce mode. Votre compte n\'a pas été supprimé.';

  @override
  String get accountDeleteTitle => 'Supprimer le compte';

  @override
  String accountDeleteBody(String email) {
    return 'Ceci supprime définitivement votre compte Hutatsu ($email), tous les profils, la bibliothèque, l\'historique et les données cloud, et retire ce compte de cet appareil. C\'est irréversible. Exportez d\'abord vos données si vous voulez une copie.';
  }

  @override
  String get accountDeleteTypeEmail => 'Saisissez votre e-mail pour confirmer';

  @override
  String get accountDeleteTwoFactorCode => 'Code à deux facteurs';

  @override
  String get accountDeleteMfaUnavailable =>
      'Impossible de vérifier l\'état à deux facteurs, la suppression est donc indisponible pour le moment. Votre compte n\'a pas été supprimé.';

  @override
  String get accountDeleting => 'Suppression…';

  @override
  String get accountDeleteMyAccount => 'Supprimer mon compte';

  @override
  String get modePresetCinema => 'Cinéma';

  @override
  String get modePresetSaver => 'Économie';

  @override
  String get modePresetLight => 'Léger';

  @override
  String modePresetApplyTitle(String name) {
    return 'Mode $name';
  }

  @override
  String get modePresetApplyBody =>
      'Appliquer ce préréglage à la qualité de lecture, la lecture automatique, la bande-annonce et le saut ? Les lignes individuelles restent modifiables ensuite.';

  @override
  String modePresetApplied(String name) {
    return 'Mode $name appliqué';
  }

  @override
  String get modePresetLocked =>
      'Le préréglage de mode est verrouillé pour ce profil';

  @override
  String get modePresetIncognito =>
      'Les préréglages ne sont pas enregistrés en navigation privée.';

  @override
  String get modePresetSomeLocked =>
      'Certains préréglages sont verrouillés pour ce profil.';

  @override
  String get settingsResetSection => 'Réinitialiser cette section';

  @override
  String get settingsResetSectionTitle => 'Réinitialiser cette section ?';

  @override
  String get settingsResetSectionDone => 'Section réinitialisée par défaut';

  @override
  String get settingsResetSectionLocked =>
      'La réinitialisation est verrouillée pour ce profil';

  @override
  String get settingsPluginsSubtitle =>
      'Plugins déclaratifs pour lecteur, liseuse et plus';

  @override
  String get settingsSourceSetupWizard =>
      'Assistant de configuration des sources';

  @override
  String get settingsSourceSetupWizardSubtitle =>
      'Installer les extensions, vérifier l\'état, ordre de repli';

  @override
  String get settingsSourceHealthDashboard => 'Tableau de santé des sources';

  @override
  String get settingsSourceHealthDashboardSubtitle =>
      'État, latence et dernière réussite de chaque source';

  @override
  String get settingsSourceCatalogue => 'Catalogue de sources';

  @override
  String get hutatsuAccount => 'Compte Hutatsu';

  @override
  String get accountSyncCollectionsSubtitle =>
      'Choisissez ce qui se synchronise ou supprimez-le du serveur';

  @override
  String get accountPairTvSubtitle =>
      'Connectez un téléviseur à ce compte avec un code';

  @override
  String get accountExportSubtitle =>
      'Copie JSON des données de votre compte, sans secrets';

  @override
  String get accountDeleteSubtitle =>
      'Supprimez définitivement le compte et les données cloud';

  @override
  String get sourcePriorityDeadReason => 'n\'a pas fonctionné récemment';

  @override
  String sourcePriorityPlayedTimes(int count) {
    return 'lu $count fois';
  }

  @override
  String get sourcePrioritySlow => 'lent';

  @override
  String get sourcePriorityMoveFootnote =>
      'Déplace une source pour la garder là où tu l\'as mise. Tout le reste est trié selon ce qui a réellement fonctionné pour toi. Un titre épinglé depuis son propre écran Détail ignore cette liste.';

  @override
  String get sourcePriorityDragFootnote =>
      'Fais glisser une source pour la garder là où tu l\'as mise. Tout le reste est trié selon ce qui a réellement fonctionné pour toi. Un titre épinglé depuis son propre écran Détail ignore cette liste.';

  @override
  String get sourcePriorityTryTopPrefix => 'Essayer les ';

  @override
  String get sourcePrioritySourceSingular => ' source principales';

  @override
  String get sourcePrioritySourcePlural => ' sources principales';

  @override
  String get sourcePriorityTryFewer => 'Essayer moins de sources';

  @override
  String get sourcePriorityTryMore => 'Essayer plus de sources';

  @override
  String get sourcePriorityAutoResolveNote =>
      'Auto Resolve les essaie dans l\'ordre et s\'arrête à la première qui a le titre. Moins signifie que la lecture démarre plus tôt quand aucune ne l\'a.';

  @override
  String get sourcePriorityUnpinAll => 'Tout désépingler';

  @override
  String get sourcePriorityNoSources => 'Aucune source installée';

  @override
  String get sourcePriorityStopsHereMove =>
      'Auto Resolve s\'arrête ici · déplaces-en une vers le haut pour l\'utiliser';

  @override
  String get sourcePriorityStopsHereDrag =>
      'Auto Resolve s\'arrête ici · fais-en glisser une vers le haut pour l\'utiliser';

  @override
  String sourcePriorityMoveUp(String name) {
    return 'Déplacer $name vers le haut';
  }

  @override
  String sourcePriorityMoveDown(String name) {
    return 'Déplacer $name vers le bas';
  }

  @override
  String get authVerificationMisconfigured =>
      'La vérification de connexion n\'est pas configurée correctement';

  @override
  String get authLoadSignInOptionsFailed =>
      'Impossible de charger les options de connexion. Vérifiez votre connexion et réessayez.';

  @override
  String get authCheckEmailConfirm =>
      'Vérifiez votre e-mail pour confirmer votre compte, puis connectez-vous.';

  @override
  String get authTooManyResetEmails =>
      'Trop d\'e-mails de réinitialisation. Réessayez plus tard.';

  @override
  String get authResetEmailFailed =>
      'Impossible d\'envoyer l\'e-mail de réinitialisation';

  @override
  String get authConfirmEmailFirst =>
      'Veuillez d\'abord confirmer votre e-mail, puis connectez-vous.';

  @override
  String get authReconnectNewServer =>
      'Connexion impossible. Si c\'est votre première fois sur le nouveau serveur, créez à nouveau votre compte.';

  @override
  String get authAccountMayExist =>
      'Un compte avec cet e-mail existe peut-être déjà. Essayez de vous connecter.';

  @override
  String get authChooseStrongerPassword =>
      'Choisissez un mot de passe plus fort.';

  @override
  String get settingsWatchTracking => 'Suivi de visionnage';

  @override
  String get settingsActivitySharing => 'Partage d\'activité';

  @override
  String get settingsDiscordPresenceSubtitle =>
      'Afficher ce que vous regardez sur Discord';

  @override
  String get contentWarningsTitle => 'Avertissements de contenu';

  @override
  String get contentWarningsSubtitle =>
      'Une courte carte (violence, grossièretés…) au début d\'un film ou d\'une série. Interroge un site communautaire gratuit avec le seul id IMDb du titre';

  @override
  String get watchPartyPresenceSubtitle =>
      'Me montrer en train de regarder dans les watch parties (désactivé par défaut)';

  @override
  String get discordLoginIncomplete =>
      'Impossible de terminer la connexion Discord. Réessayez.';

  @override
  String get discordLoginFailed => 'Échec de la connexion Discord';

  @override
  String trackerAutoSyncBlurb(String name) {
    return 'Quand vous commencez un anime, il est marqué En cours, chaque épisode terminé met à jour le compteur, et le statut défini sur un titre est envoyé à $name. Anime uniquement.';
  }

  @override
  String get authGifTooLarge =>
      'Ce GIF est trop volumineux pour être optimisé en sécurité. Essayez un fichier plus petit.';

  @override
  String get authGifReadFailed => 'Impossible de lire ce fichier GIF.';

  @override
  String get readerLeftToRight => 'Gauche à droite';

  @override
  String get readerRightToLeft => 'Droite à gauche';

  @override
  String get readerFitContain => 'Contenir';

  @override
  String get readerFitWidth => 'Largeur';

  @override
  String get readerFitHeight => 'Hauteur';

  @override
  String get readerFitOriginal => 'Original';

  @override
  String get readerFitSmart => 'Intelligent';

  @override
  String get readerColorBlack => 'Noir';

  @override
  String get readerColorWhite => 'Blanc';

  @override
  String get readerColorGray => 'Gris';

  @override
  String get readerColorSepia => 'Sépia';

  @override
  String get readerColorDark => 'Sombre';

  @override
  String get readerColorPaper => 'Papier';

  @override
  String get readerFilterGrayscale => 'Niveaux de gris';

  @override
  String get readerFilterInvert => 'Inverser';

  @override
  String get readerLandscape => 'Paysage';

  @override
  String get readerFontSerif => 'Serif';

  @override
  String get authPhotoFromGallery => 'Photo de la galerie';

  @override
  String get authAnimatedGifFile => 'Fichier GIF animé';

  @override
  String get authAlreadyHaveAccount => 'Vous avez déjà un compte ?';

  @override
  String get authCouldNotRestoreNames =>
      'Impossible de restaurer les deux noms. Vérifiez votre connexion.';

  @override
  String authCouldNotOpenProviderSignIn(String provider) {
    return 'Impossible d\'ouvrir la connexion $provider. Vérifiez votre connexion et réessayez.';
  }

  @override
  String get authCouldNotLoadOtherSignIn =>
      'Impossible de charger les autres options de connexion.';

  @override
  String get authOrContinueWith => 'ou continuer avec';

  @override
  String get authLibraryBackupIncomplete =>
      'Sauvegarde de la bibliothèque incomplète. Veuillez réessayer.';

  @override
  String get authLibrarySyncIncomplete =>
      'Synchronisation de la bibliothèque incomplète. Veuillez réessayer.';

  @override
  String authSessionExpiredReconnect(String account) {
    return 'Votre session a expiré. Saisissez votre mot de passe pour reconnecter $account et synchroniser votre bibliothèque.';
  }

  @override
  String get authConnectionReady => 'Connexion prête';

  @override
  String get authCheckingConnection => 'Vérification de la connexion';

  @override
  String get authAllSetWelcomeBack => 'Tout est prêt. Bon retour !';

  @override
  String get authCouldntFinishConnecting =>
      'Impossible de terminer la connexion';

  @override
  String get authGettingThingsReady => 'Préparation en cours…';

  @override
  String get authSavedDataStillHere =>
      'Vos données enregistrées sont toujours là. Réessayez lorsque vous serez en ligne.';

  @override
  String get authAccountListsStay =>
      'Votre compte et vos listes restent avec vous.';

  @override
  String get authTrackerConnectStartFailed =>
      'Impossible de démarrer. Réessayez.';

  @override
  String get authTrackerConnectReadFailed =>
      'Impossible de lire le tracker. Réessayez.';

  @override
  String get authCompleteSignInFailed =>
      'Impossible de terminer la connexion. Obtenez un nouveau code et réessayez.';

  @override
  String get foreignImportUnavailableNoProfile =>
      'Indisponible jusqu\'au chargement d\'un profil ; les profils invités ne peuvent pas importer';

  @override
  String get foreignImportUnavailableIncognito =>
      'Indisponible lorsque le mode incognito est activé';

  @override
  String get foreignImportSubtitleKidsBlocked =>
      'Aperçu d\'abord ; les entrées pour adultes ou non classées restent bloquées sur les profils Enfant';

  @override
  String get foreignImportSubtitleToggleOff =>
      'Aperçu d\'abord ; les entrées pour adultes ou non classées restent bloquées jusqu\'à l\'activation d\'un interrupteur 18+ dans Confidentialité';

  @override
  String get foreignImportSubtitleToggleOn =>
      'Aperçu d\'abord ; les entrées pour adultes peuvent être ajoutées car un interrupteur 18+ est activé';

  @override
  String get backupFileTooLargeToImport =>
      'Ce fichier est trop volumineux pour être importé.';

  @override
  String get backupCouldNotReadThatFile => 'Impossible de lire ce fichier.';

  @override
  String get importFromAnotherAppQuestion =>
      'Importer depuis une autre application ?';

  @override
  String get importFromAnotherApp => 'Importer depuis une autre application';

  @override
  String get addEntriesLabel => 'Ajouter les entrées';

  @override
  String foreignImportPreviewCounts(
    int entries,
    int duplicates,
    int invalid,
    int unsupported,
    int blocked,
    int total,
  ) {
    return '$entries entrées prêtes à ajouter.\n$duplicates doublons, $invalid invalides, $unsupported catalogue non pris en charge, $blocked bloquées par le verrou du profil sur $total vues.';
  }

  @override
  String get backupProfileChangedPreviewAgain =>
      'Le profil a changé ; prévisualisez à nouveau le fichier.';

  @override
  String get importWasNotApplied => 'L\'import n\'a pas été appliqué.';

  @override
  String foreignImportAddedReport(int added, int alreadyPresent, int blocked) {
    return 'Ajoutées $added, déjà présentes $alreadyPresent, bloquées $blocked.';
  }

  @override
  String get restoreStremioAddonsFailed =>
      'Les modules Stremio n\'ont pas pu être restaurés. Les modules actuels ont été conservés.';

  @override
  String get restoreSourcesLockedFailed =>
      'Ce profil utilise les sources du profil principal.';

  @override
  String get restoreSubscribedShowFailed => 'Une émission suivie';

  @override
  String get restoreDeletedNotificationFailed => 'Une notification supprimée';

  @override
  String get restoreNotificationFailed => 'Une notification';

  @override
  String get restoreProfileSourceListsFailed => 'Listes de sources du profil';

  @override
  String restoreSourceReposFailed(String name) {
    return 'Dépôts $name';
  }

  @override
  String restoreSourceRepoFailed(String name, String detail) {
    return 'Dépôt $name : $detail';
  }

  @override
  String restoreProviderRepoFailed(String detail) {
    return 'Dépôt du fournisseur : $detail';
  }

  @override
  String restoreSourceRepositoryFailed(String name, String detail) {
    return 'Dépôt $name : $detail';
  }

  @override
  String restoreSourceExtensionFailed(String name, String detail) {
    return 'Extension $name : $detail';
  }

  @override
  String restoreSourceScraperFailed(String name, String detail) {
    return 'Scraper $name : $detail';
  }

  @override
  String restoreSourceExtensionUnclaimedFailed(String name, String detail) {
    return 'Extension $name : $detail (le profil n\'a pas revendiqué ce dépôt)';
  }

  @override
  String restoreSourcePluginFailed(String name, String detail) {
    return 'Plugin $name : $detail';
  }

  @override
  String restoreSourceItemFailed(String name, String detail) {
    return 'Source $name : $detail';
  }

  @override
  String restoreNovelSourceFailed(String detail) {
    return 'Source de roman : $detail';
  }

  @override
  String restoreProviderFailed(String detail) {
    return 'Fournisseur : $detail';
  }

  @override
  String restoreSmartCollectionsRefused(int imported, int refused) {
    return 'Collections intelligentes : $imported restaurées, $refused refusées (autre profil, corrompues ou au-delà de la limite).';
  }

  @override
  String get stremioInstallInvalidUrl => 'URL d\'extension invalide';

  @override
  String get stremioInstallUrlScheme =>
      'L\'URL de l\'extension doit commencer par http:// ou https://';

  @override
  String get stremioInstallAlreadyInstalled =>
      'L\'extension est déjà installée';

  @override
  String get stremioInstallCatalogueUnavailable =>
      'Le catalogue est indisponible';

  @override
  String get stremioInstallManifestIdentityChanged =>
      'Cette extension signale désormais une identité différente. Reconfigurez-la ou supprimez-la dans Sources.';

  @override
  String get stremioInstallManifestRefreshFailed =>
      'Le manifeste de cette extension n\'a pas pu être actualisé.';

  @override
  String get stremioInstallAddonNotInstalled =>
      'L\'extension n\'est pas installée';

  @override
  String get stremioInstallAddonUrlUnavailable =>
      'L\'URL de l\'extension est indisponible';

  @override
  String get stremioInstallSecureStorageUnavailable =>
      'Le stockage sécurisé est indisponible';

  @override
  String get stremioInstallAddonNoLongerAvailable =>
      'L\'extension n\'est plus disponible';

  @override
  String get stremioInstallCatalogueNoLongerAvailable =>
      'Le catalogue n\'est plus disponible';

  @override
  String get stremioInstallGenreNoLongerAvailable =>
      'Le genre n\'est plus disponible';

  @override
  String get stremioInstallAddonChangedWhileLoading =>
      'L\'extension a changé pendant le chargement';

  @override
  String get stremioInstallTitleUnavailable => 'Le titre est indisponible';

  @override
  String get stremioInstallConfigurationSwitchFailed =>
      'Impossible de changer la configuration de l\'extension';

  @override
  String get stremioInstallConfigurationChangedRetry =>
      'La configuration de l\'extension a changé ; réessayez';

  @override
  String get stremioInstallInvalidConfiguration =>
      'Configuration d\'extension invalide';

  @override
  String get stremioInstallConfigurationSaveFailed =>
      'Impossible d\'enregistrer la configuration de l\'extension';

  @override
  String get stremioInstallRequestFailed => 'Échec de la demande d\'extension';

  @override
  String get novelTranslationTitle => 'Traduction du roman';

  @override
  String get novelTranslationChapterAction => 'Traduire le chapitre';

  @override
  String get novelTranslationSelectionAction => 'Traduire la sélection';

  @override
  String get novelTranslationNoTargetLanguage =>
      'Choisissez d\'abord une langue cible dans les paramètres de traduction.';

  @override
  String get novelTranslationSurfaceDisabled =>
      'La traduction du roman est désactivée dans les paramètres de traduction.';

  @override
  String get novelTranslationEmptyText => 'Il n\'y a aucun texte à traduire.';

  @override
  String get novelTranslationProviderError =>
      'Le fournisseur n\'a pas pu traduire ce texte. Vérifiez votre connexion et la configuration du fournisseur.';

  @override
  String get novelTranslationTruncated =>
      'Seul le début de ce chapitre a été traduit car il est très long.';

  @override
  String get translationSection => 'Traduction';

  @override
  String get translationSourceLanguage => 'Langue source';

  @override
  String get translationTargetLanguage => 'Langue cible';

  @override
  String get translationProvider => 'Fournisseur en ligne';

  @override
  String get translationInvalidInstanceUrl =>
      'Saisissez une URL d\'instance valide (https://…) ou laissez-la vide.';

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
      'S\'applique à cette source uniquement, pour tous les profils de cet appareil. La réinitialisation rétablit les valeurs par défaut de la source.';

  @override
  String get sourcePrefsScope =>
      'Enregistré par cette source elle-même et partagé par tous les profils de cet appareil.';

  @override
  String get couldNotLoadSourceSettings =>
      'Impossible de charger les réglages de cette source. Vérifiez que la source est activée, puis réessayez.';

  @override
  String get sourceSettingsSaveFailed =>
      'Impossible d\'enregistrer les réglages de cette source. Réessayez.';

  @override
  String get sourceSettingsCheckFailed =>
      'Impossible de vérifier les réglages de cette source. Touchez pour réessayer.';

  @override
  String nSelected(int count) {
    return '$count sélectionnés';
  }

  @override
  String get linkCopied => 'Lien copié';

  @override
  String get shareIncognitoWarning =>
      'Le mode incognito est activé — ce lien quitte quand même l\'application.';

  @override
  String bulkMarkAborted(int count) {
    return 'Arrêté en cours — le profil a changé, $count marqués';
  }
}
