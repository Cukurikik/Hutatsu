// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppLocalizationsEs extends AppLocalizations {
  AppLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String get metadataSources => 'Fuentes de metadatos';

  @override
  String get metadataCover => 'Póster';

  @override
  String metadataConflict(String field) {
    return 'Las fuentes difieren: $field';
  }

  @override
  String metadataUnknown(String fields) {
    return 'Aún no se sabe: $fields';
  }

  @override
  String get cancel => 'Cancelar';

  @override
  String get ok => 'DE ACUERDO';

  @override
  String get save => 'Guardar';

  @override
  String get close => 'Cerrar';

  @override
  String get retry => 'Reintentar';

  @override
  String get search => 'Buscar';

  @override
  String get gifPickerTitle => 'Elige un GIF';

  @override
  String get gifPickerSearchHint => 'Buscar en KLIPY';

  @override
  String get gifPickerUnavailable =>
      'La búsqueda de GIF no está disponible ahora.';

  @override
  String get gifPickerSignIn => 'Inicia sesión para buscar GIF.';

  @override
  String get gifPickerLoadFailed =>
      'No se pudieron cargar los GIF. Revisa tu conexión.';

  @override
  String get gifPickerSearchPrompt => 'Busca un GIF';

  @override
  String get gifPickerNoResults => 'No se encontraron GIF';

  @override
  String get gifPickerSelect => 'Seleccionar GIF';

  @override
  String gifPickerSelectTitle(String title) {
    return 'Seleccionar $title';
  }

  @override
  String get gifPickerPoweredBy => 'Powered by KLIPY';

  @override
  String get off => 'Desactivado';

  @override
  String get on => 'Activado';

  @override
  String get done => 'Listo';

  @override
  String get next => 'Siguiente';

  @override
  String get back => 'Atrás';

  @override
  String get bootStageFirebase => 'Firebase';

  @override
  String get bootStageAppleTv => 'Apple TV';

  @override
  String get bootStageOfflineProbe => 'Comprobación de conexión';

  @override
  String get bootStageMediaKit => 'Reproductor multimedia';

  @override
  String get bootStageHive => 'Almacenamiento local';

  @override
  String get bootStageSupabase => 'Sincronización en la nube';

  @override
  String get bootStageStarting => 'Iniciando…';

  @override
  String bootStageFailed(String stage) {
    return 'No se pudo iniciar $stage';
  }

  @override
  String get bootContinue => 'Continuar';

  @override
  String bootRetryWithCount(int count) {
    return 'Reintentar (quedan $count)';
  }

  @override
  String bootFallbackNote(String stage) {
    return 'Continuando sin $stage — se reintentará en segundo plano.';
  }

  @override
  String bootFallbackNoteGeneric(String stage) {
    return 'Continuando sin $stage.';
  }

  @override
  String get edit => 'Editar';

  @override
  String get delete => 'Eliminar';

  @override
  String get share => 'Compartir';

  @override
  String get copy => 'Copiar';

  @override
  String get play => 'Reproducir';

  @override
  String get pause => 'Pausa';

  @override
  String get yes => 'Sí';

  @override
  String get no => 'No';

  @override
  String get all => 'Todos';

  @override
  String get none => 'Ninguno';

  @override
  String get auto => 'Auto';

  @override
  String get add => 'Añadir';

  @override
  String get remove => 'Quitar';

  @override
  String get install => 'Instalar';

  @override
  String get uninstall => 'Desinstalar';

  @override
  String get reset => 'Restablecer';

  @override
  String get clear => 'Borrar';

  @override
  String get resume => 'Reanudar';

  @override
  String get download => 'Descargar';

  @override
  String get update => 'Actualizar';

  @override
  String get apply => 'Aplicar';

  @override
  String get enable => 'Activar';

  @override
  String get create => 'Crear';

  @override
  String get rename => 'Renombrar';

  @override
  String get move => 'Mover';

  @override
  String get join => 'Unirse';

  @override
  String get leave => 'Salir';

  @override
  String get skip => 'Saltar';

  @override
  String get later => 'Más tarde';

  @override
  String get dismiss => 'Cerrar';

  @override
  String get dragDownToDismiss => 'Drag down to dismiss';

  @override
  String get releaseToDismiss => 'Release to dismiss';

  @override
  String get refresh => 'Actualizar';

  @override
  String get more => 'Más';

  @override
  String get info => 'Información';

  @override
  String get filter => 'Filtrar';

  @override
  String get bookmarked => 'Bookmarked';

  @override
  String get bookmarkChapter => 'Bookmark chapter';

  @override
  String get removeChapterBookmark => 'Remove chapter bookmark';

  @override
  String get noBookmarkedChapters => 'No bookmarked chapters';

  @override
  String get connect => 'Conectar';

  @override
  String get disconnect => 'Desconectar';

  @override
  String get signIn => 'Iniciar sesión';

  @override
  String get logOut => 'Cerrar sesión';

  @override
  String get tryAgain => 'Inténtalo de nuevo';

  @override
  String get showDetails => 'Mostrar detalles';

  @override
  String get hideDetails => 'Ocultar detalles';

  @override
  String get notNow => 'Ahora no';

  @override
  String get change => 'Cambiar';

  @override
  String get go => 'Ir';

  @override
  String get read => 'Leer';

  @override
  String get web => 'Web';

  @override
  String get live => 'Vivir';

  @override
  String get sub => 'Sub';

  @override
  String get dub => 'Doblar';

  @override
  String get nsfw => 'Contenido no apto para menores';

  @override
  String get system => 'Sistema';

  @override
  String get custom => 'Personalizado';

  @override
  String get customRange => 'Custom range';

  @override
  String get defaultLabel => 'Predeterminado';

  @override
  String get selected => 'seleccionados';

  @override
  String get loading => 'Cargando…';

  @override
  String get searching => 'Buscando';

  @override
  String get searchingEllipsis => 'buscando…';

  @override
  String get downloading => 'Descargando…';

  @override
  String get updating => 'Actualizando…';

  @override
  String get testing => 'Probando…';

  @override
  String get searchOk => 'Search OK';

  @override
  String get working => 'Funciona';

  @override
  String get dead => 'Caída';

  @override
  String get error => 'Error';

  @override
  String get appLanguage => 'Idioma de la app';

  @override
  String get appLanguageSubtitle => 'Idioma de la interfaz';

  @override
  String get appLanguageSystem => 'Sistema (auto)';

  @override
  String appLanguageSystemSubtitle(String name) {
    return 'Sistema ($name)';
  }

  @override
  String get appLanguageKeywords =>
      'idioma locale traducción i18n interfaz japonés chino español alemán francés italiano language';

  @override
  String get settingsTitle => 'Ajustes';

  @override
  String get settingsSearchHint => 'Buscar ajustes';

  @override
  String settingsNoMatch(String query) {
    return 'Ningún ajuste coincide con «$query»';
  }

  @override
  String get settingsSectionAccount => 'Cuenta y sincronización';

  @override
  String get settingsSectionSources => 'Fuentes';

  @override
  String get settingsSectionPlayback => 'Reproducción';

  @override
  String get settingsSectionReading => 'Lectura';

  @override
  String get settingsSectionHistory => 'Historial';

  @override
  String get settingsSectionDownloads => 'Descargas';

  @override
  String get settingsSectionInterface => 'Interfaz';

  @override
  String get settingsSectionNotifications => 'Notificaciones';

  @override
  String get settingsSectionAdvanced => 'Avanzado';

  @override
  String get settingsSectionAbout => 'Acerca de';

  @override
  String get settingsSectionAccountSummary =>
      'Trackers, Discord, copia, sincronización';

  @override
  String get settingsSectionSourcesSummary =>
      'Proveedores, fuente activa, actualizaciones';

  @override
  String get settingsSectionPlaybackSummary => 'Calidad, autoplay, velocidad';

  @override
  String get settingsSectionReadingSummary =>
      'Ajustes del lector de manga y novelas';

  @override
  String get settingsSectionHistorySummary => 'Series que has visto';

  @override
  String get settingsSectionDownloadsSummary =>
      'Descargas, almacenamiento, torrents';

  @override
  String get settingsSectionInterfaceSummary =>
      'Apariencia, idioma, diseño de búsqueda';

  @override
  String get settingsSectionNotificationsSummary =>
      'Avisos de capítulos nuevos';

  @override
  String get settingsSectionAdvancedSummary => 'DNS, privacidad, registros';

  @override
  String get settingsSectionAboutSummary => 'Actualizaciones, soporte, versión';

  @override
  String get couldNotExportLogs => 'No se pudieron exportar los registros';

  @override
  String get logsShareSubject => 'Registros de Hutatsu';

  @override
  String get signInSubtitle => 'Sincroniza tu lista, historial y sigue viendo';

  @override
  String get signInSubtitleTv => 'Sincroniza tu lista y sigue viendo';

  @override
  String get connections => 'Conexiones';

  @override
  String get discord => 'Discordia';

  @override
  String get discordSubtitle => 'Rich Presence — muestra tu estado';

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
  String get watchParty => 'Quedada';

  @override
  String get watchPartySubtitle => 'Crea o únete a una quedada con amigos';

  @override
  String get signInToWatchTogether => 'Inicia sesión para ver juntos';

  @override
  String get syncLibraryToCloud => 'Sincronizar biblioteca a la nube';

  @override
  String get syncLibraryToCloudSubtitle =>
      'Vuelve a subir historial y lista a esta cuenta';

  @override
  String get signInFirst => 'Inicia sesión primero';

  @override
  String get reconnectToSyncLibrary =>
      'Vuelve a conectar para sincronizar tu biblioteca.';

  @override
  String get syncingLibraryToCloud => 'Sincronizando tu biblioteca a la nube…';

  @override
  String get backupAndRestore => 'Copia y restauración';

  @override
  String get backupAndRestoreSubtitle => 'Guarda tus fuentes, lista y ajustes';

  @override
  String get providers => 'Proveedores';

  @override
  String providersEnabledCount(int count) {
    return '$count activados';
  }

  @override
  String get activeSource => 'Fuente activa';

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
  String get sourceHealth => 'Estado de las fuentes';

  @override
  String get sourceHealthSubtitle => 'Prueba qué fuentes funcionan';

  @override
  String get sourceUpdates => 'Actualizaciones de fuentes';

  @override
  String get sourceUpdatesSubtitle =>
      'Avisar cuando las fuentes instaladas tengan actualizaciones';

  @override
  String get autoUpdateExtensions => 'Actualizar extensiones auto';

  @override
  String get autoUpdateExtensionsSubtitle =>
      'Actualizar fuentes instaladas al abrir la app';

  @override
  String get playback => 'Reproducción';

  @override
  String get playbackSubtitle => 'Calidad, autoplay, velocidad';

  @override
  String get reader => 'Lector';

  @override
  String get readerSubtitle => 'Ajustes de lectura de manga y novelas';

  @override
  String get history => 'Historial';

  @override
  String get historySubtitle => 'Series que has visto';

  @override
  String get downloads => 'Descargas';

  @override
  String get downloadsSubtitle => 'Gestiona tus episodios descargados';

  @override
  String get downloadsSubtitleTv => 'Ver sin conexión';

  @override
  String get storage => 'Almacenamiento';

  @override
  String get storageSubtitle => 'Gestiona el espacio que usa la app';

  @override
  String get torrents => 'Torrentes';

  @override
  String get torrentsSubtitle => 'Ajustes de streaming y datos';

  @override
  String get appearance => 'Apariencia';

  @override
  String get appearanceSubtitle => 'Color de acento, badges en pósters';

  @override
  String get searchLayout => 'Diseño de búsqueda';

  @override
  String get searchLayoutSubtitle =>
      'Cómo se muestran los resultados entre fuentes';

  @override
  String get searchLayoutBlurb =>
      'Cómo se muestran los resultados entre fuentes. Vertical = una cuadrícula por fuente; Horizontal = una fila con scroll por fuente.';

  @override
  String get searchLayoutVertical => 'Vertical (cuadrícula)';

  @override
  String get searchLayoutHorizontal => 'Horizontal (filas)';

  @override
  String get batchDownloadStyle => 'Estilo de descarga por lote';

  @override
  String get batchDownloadStyleSubtitle =>
      'Cómo se ve la hoja de varios episodios';

  @override
  String get batchDownloadStyleBlurb =>
      'La hoja que sale al descargar una temporada entera. Ambas descargan igual — solo cambia el selector.';

  @override
  String get batchDownloadClassic => 'Clásico';

  @override
  String get batchDownloadClassicBlurb =>
      'La hoja completa con una cuadrícula de miniaturas por episodio.';

  @override
  String get batchDownloadMinimal => 'Mínimo';

  @override
  String get batchDownloadMinimalBlurb =>
      'Una rueda numérica — elige cuántos episodios coger.';

  @override
  String get notifications => 'Notificaciones';

  @override
  String get notificationsSubtitle =>
      'Avisos de episodios nuevos en series seguidas';

  @override
  String get dns => 'DNS';

  @override
  String get dnsSubtitle => 'Saltarse bloqueos del ISP en fuentes CS';

  @override
  String get dnsBlurb =>
      'DNS cifrado para fuentes CloudStream — ayuda a saltarse el bloqueo del ISP. Off = tu conexión normal.';

  @override
  String get dnsOffTvSubtitle =>
      'Off · saltarse bloqueos del ISP en fuentes CS';

  @override
  String get privacy => 'Privacidad';

  @override
  String get privacySubtitle => 'Fuentes NSFW';

  @override
  String get shareLogs => 'Compartir registros';

  @override
  String get shareLogsSubtitle =>
      'Envía un registro de diagnóstico para ayudar a arreglar un problema';

  @override
  String get sendingReport => 'Sending report…';

  @override
  String get reportSent => 'Report sent';

  @override
  String reportSentBody(String ref) {
    return 'Thanks. If you tell us what happened, quote this code: $ref';
  }

  @override
  String get about => 'Acerca de';

  @override
  String versionLabel(String version) {
    return 'v$version';
  }

  @override
  String get contributors => 'Colaboradores';

  @override
  String get website => 'Web';

  @override
  String get communityChat => 'Chat de la comunidad';

  @override
  String get joinTheServer => 'Unirse al servidor';

  @override
  String get viewTheSourceCode => 'Ver el código fuente';

  @override
  String get howItWorks => 'Cómo funciona';

  @override
  String get howItWorksSubtitle => '¿Nuevo? Una guía rápida';

  @override
  String get checkForUpdates => 'Buscar actualizaciones';

  @override
  String get checkForUpdatesSubtitle => 'Consigue la última versión de GitHub';

  @override
  String get checkingForUpdates => 'Buscando actualizaciones…';

  @override
  String get betaUpdates => 'Actualizaciones beta';

  @override
  String get betaUpdatesSubtitle =>
      'Recibe builds previas pronto — pueden ser inestables';

  @override
  String get supportTheApp => 'Apoyar la app';

  @override
  String get buyMeACoffee => 'Invítame a un café';

  @override
  String get leadDeveloper => 'Desarrollador principal';

  @override
  String get addCloudStreamRepository => 'Añadir repositorio CloudStream';

  @override
  String get installCloudStreamSources => 'Instalar fuentes CloudStream';

  @override
  String get connectionsTvSubtitle => 'AniList, MyAnimeList, Simkl';

  @override
  String get profile => 'Perfil';

  @override
  String get profileLock => 'Bloqueo de perfil';

  @override
  String get profileLockSubtitle => 'Pedir un PIN antes de abrir este perfil';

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
  String get changeProfile => '¿Cambiar de perfil?';

  @override
  String get chooseWhoIsWatching => 'Elige quién está viendo.';

  @override
  String get home => 'Inicio';

  @override
  String get myList => 'Mi lista';

  @override
  String get forYou => 'PARA TI';

  @override
  String get browseTab => 'EXPLORAR';

  @override
  String get explore => 'Explore';

  @override
  String get menu => 'Menu';

  @override
  String get schedule => 'Calendario';

  @override
  String get scheduleExportIcs => 'Exportar calendario (.ics)';

  @override
  String get scheduleExportIcsBlocked =>
      'La exportación del calendario no está disponible para perfiles infantiles, en modo incógnito o antes de que se cargue tu perfil.';

  @override
  String get scheduleExportIcsEmpty => 'Aún no hay nada próximo para exportar.';

  @override
  String get scheduleExportIcsFailed => 'La exportación del calendario falló.';

  @override
  String get scheduleExportBlocked =>
      'La exportación del calendario no está disponible ahora para proteger la privacidad de este perfil.';

  @override
  String get scheduleExportEmpty =>
      'Aún no hay episodios seguidos para exportar.';

  @override
  String get pressBackAgainToExit => 'Pulsa ATRÁS otra vez para salir';

  @override
  String get pressBackAgainToExitTv => 'Pulsa atrás otra vez para salir';

  @override
  String get selectSource => 'Elegir fuente';

  @override
  String get accentWallpaper => 'Fondo';

  @override
  String get accentCoral => 'Coral';

  @override
  String get accentBlue => 'Azul';

  @override
  String get accentViolet => 'Violeta';

  @override
  String get accentEmerald => 'Esmeralda';

  @override
  String get accentAmber => 'Ámbar';

  @override
  String get accentRose => 'Rosa';

  @override
  String get accentCyan => 'Cian';

  @override
  String get accentCrimson => 'Carmesí';

  @override
  String get shaderOff => 'Ninguno';

  @override
  String get shaderOffDesc => 'Sin mejora';

  @override
  String get shaderSharpen => 'Nitidez';

  @override
  String get shaderSharpenDesc => 'Recupera detalle — mejor en fuentes limpias';

  @override
  String get shaderDeblur => 'Quitar desenfoque';

  @override
  String get shaderDeblurDesc =>
      'Restauración más suave — para fuentes borrosas o blandas';

  @override
  String get shaderDenoise => 'Quitar grano';

  @override
  String get shaderDenoiseDesc => 'Limpia el grano — para fuentes comprimidas';

  @override
  String get shaderTierHigh => 'GPU de gama alta';

  @override
  String get shaderTierHighDesc =>
      'Upscalers VL más pesados + escalado HQ — necesita una GPU potente';

  @override
  String get shaderTierMid => 'GPU de gama media';

  @override
  String get shaderTierMidDesc =>
      'Upscalers ligeros + deband — fluido en la mayoría de móviles';

  @override
  String get playerInfoResolution => 'Resolución';

  @override
  String get playerInfoSource => 'Fuente';

  @override
  String get playerInfoQuality => 'Calidad';

  @override
  String get playerInfoVideoCodec => 'Códec de vídeo';

  @override
  String get playerInfoAudioCodec => 'Códec de audio';

  @override
  String get playerInfoFrameRate => 'Fotogramas';

  @override
  String get playerInfoVideoBitrate => 'Bitrate de vídeo';

  @override
  String get playerInfoBuffer => 'Buffer';

  @override
  String get playerInfoDroppedFrames => 'Fotogramas perdidos';

  @override
  String get playerInfoDecoder => 'Descifrador';

  @override
  String get playerInfoSpeed => 'Velocidad';

  @override
  String get playerInfoAudioTrack => 'Pista de audio';

  @override
  String get playerInfoSubtitleTrack => 'Pista de subtítulos';

  @override
  String get playerInfoAudioBoost => 'Boost de audio';

  @override
  String get statusPlanToWatch => 'Pendiente';

  @override
  String get statusWatching => 'Viendo';

  @override
  String get statusCompleted => 'Completado';

  @override
  String get statusPaused => 'En pausa';

  @override
  String get statusDropped => 'Abandonado';

  @override
  String get statusPlanning => 'Planificando';

  @override
  String get statusReading => 'Leyendo';

  @override
  String get statusPlanToRead => 'Pendiente de leer';

  @override
  String providerHavingAMoment(String name) {
    return '$name está teniendo un momento';
  }

  @override
  String get providerHavingAMomentBody =>
      'No responde ahora mismo. Espera un poco o cambia de proveedor de metadatos en Ajustes.';

  @override
  String sourceNotAnswering(String name) {
    return '$name no responde';
  }

  @override
  String get sourceNotAnsweringBody =>
      'Puede estar caído o bloqueando peticiones. Reintenta o cambia de fuente arriba.';

  @override
  String providerNeedsBreather(String name) {
    return '$name necesita un respiro';
  }

  @override
  String providerNeedsBreatherBody(int seconds) {
    return 'Preguntamos demasiadas veces. Reintenta en ${seconds}s.';
  }

  @override
  String get showingWhatWeHave =>
      'Quizá esté caído, o tu red lo esté bloqueando. Esto es lo que ya teníamos.';

  @override
  String get titleLanguage => 'Idioma de los títulos';

  @override
  String get titleLanguageSubtitle => 'Cómo se muestran los títulos de AniList';

  @override
  String get titleLanguageNative => 'Original';

  @override
  String get homeRowsLayout => 'Editando';

  @override
  String get homeRows => 'Personalizar Inicio';

  @override
  String get homeRowsSubtitle => 'Elige qué mostrar en Inicio';

  @override
  String get homeRowsFromYourLists => 'De tus listas';

  @override
  String get homeRowsDiscover => 'Descubrir';

  @override
  String get homeRowsHelp =>
      'Arrastra para reordenar. Desactiva una fila para ocultarla.';

  @override
  String homeRowTrackerContinue(String tracker) {
    return 'Continuar en $tracker';
  }

  @override
  String get trackerCaughtUp => 'Al día';

  @override
  String get homeRowNewEpisodes => 'Episodios nuevos';

  @override
  String get modeStreaming => 'Transmisión';

  @override
  String get modeManga => 'Manga';

  @override
  String get modeNovel => 'Novela';

  @override
  String get relativeToday => 'Hoy';

  @override
  String get relativeYesterday => 'Ayer';

  @override
  String relativeDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'hace $count días',
      one: 'hace $count día',
    );
    return '$_temp0';
  }

  @override
  String relativeWeeksAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'hace $count semanas',
      one: 'hace $count semana',
    );
    return '$_temp0';
  }

  @override
  String relativeMonthsAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'hace $count meses',
      one: 'hace $count mes',
    );
    return '$_temp0';
  }

  @override
  String relativeYearsAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'hace $count años',
      one: 'hace $count año',
    );
    return '$_temp0';
  }

  @override
  String get bootErrorTitle => 'Hutatsu no terminó de arrancar';

  @override
  String get bootErrorBody =>
      'Algo guardado en este dispositivo impide que se abra. No se ha perdido nada — tu cuenta y lo sincronizado en la nube están a salvo.';

  @override
  String get resetAppData => 'Borrar datos de la app';

  @override
  String get resetAppDataTitle => '¿Borrar datos de la app?';

  @override
  String get resetAppDataBody =>
      'Esto borra lo que Hutatsu ha guardado en este dispositivo para que pueda empezar de cero.\n\nTu cuenta y lo sincronizado en la nube no se tocan — inicia sesión otra vez y tu biblioteca vuelve.';

  @override
  String get resetAppDataDone =>
      'Cierra Hutatsu por completo y ábrelo otra vez.';

  @override
  String get detailsCopied => 'Detalles copiados — envíanoslos';

  @override
  String get copyDetails => 'Copiar detalles';

  @override
  String get goodToHaveYouHere => 'Qué bien tenerte aquí.';

  @override
  String get onboardingIntro =>
      'Anime, manga y novelas — todo en una app, a tu manera.';

  @override
  String get youChooseWhatsInside => 'Tú eliges qué hay dentro';

  @override
  String get addTheSourcesYouWant =>
      'Añade las fuentes que quieras — así se hace.';

  @override
  String get openProviders => 'Abrir proveedores';

  @override
  String get pickStreamingMangaOrNovels => 'Elige streaming, manga o novelas';

  @override
  String get pasteInARepositoryLink => 'Pega el enlace de un repositorio';

  @override
  String get browseAndGrab => 'Échale un ojo y pilla lo que te guste';

  @override
  String get readyWhenYouAre => 'Cuando quieras.';

  @override
  String get addSourcesNow => 'Añadir fuentes ahora';

  @override
  String get illDoItLater => 'Lo haré luego';

  @override
  String get howToUseTheApp => 'Cómo usar la app';

  @override
  String get aFewTapsToAnything => 'Unos toques y listo.';

  @override
  String get findSomething => 'Encuentra algo';

  @override
  String get watchIt => 'Míralo';

  @override
  String get ifItWontLoad => 'Si no carga';

  @override
  String get saveForOffline => 'Guardar para ver sin conexión';

  @override
  String get commonQuestions => 'Preguntas frecuentes';

  @override
  String get noCommunityContributorsYet =>
      'Aún no hay colaboradores de la comunidad.';

  @override
  String get paged => 'Por páginas';

  @override
  String get vertical => 'Vertical';

  @override
  String get tapZonesReset => 'Zonas táctiles restablecidas';

  @override
  String get noUPIAppFoundUPIIDCopiedPasteItInYourUPIApp =>
      'No hay app UPI — ID de UPI copiado, pégalo en tu app UPI';

  @override
  String get donateWithPayPal => 'Donar con PayPal';

  @override
  String get payViaUPI => 'Pagar con UPI';

  @override
  String get copyUPIID => 'Copiar ID de UPI';

  @override
  String get readingMode => 'Modo de lectura';

  @override
  String get fit => 'Ajuste';

  @override
  String get paperPageTurn => 'Paper turn (single-page only)';

  @override
  String get background => 'Fondo';

  @override
  String get colourFilter => 'Filtro de color';

  @override
  String get orientationLock => 'Bloqueo de orientación';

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
  String get doublePageLandscape => 'Doble página (horizontal)';

  @override
  String get pairFacingPagesInALandscapeSpread =>
      'Empareja páginas enfrentadas en un pliego horizontal';

  @override
  String get cropBorders => 'Recortar bordes';

  @override
  String get trimNearUniformEdgeMarginsFromAPage =>
      'Recorta márgenes casi uniformes de una página';

  @override
  String get preloadPages => 'Precargar páginas';

  @override
  String get showPageNumber => 'Show page number';

  @override
  String get keepScreenOn => 'Mantener pantalla encendida';

  @override
  String get readerFullscreen => 'Fullscreen';

  @override
  String get tapZones => 'Zonas táctiles';

  @override
  String get whatTappingEachPartOfThePageDoes =>
      'Qué hace tocar cada parte de la página';

  @override
  String get font => 'Fuente';

  @override
  String get addFont => 'Añadir fuente';

  @override
  String get couldntAddFont => 'No se pudo añadir esa fuente';

  @override
  String get theme => 'Tema';

  @override
  String get fontSize => 'Tamaño de fuente';

  @override
  String get lineHeight => 'Interlineado';

  @override
  String get margin => 'Margen';

  @override
  String get justifyText => 'Justificar texto';

  @override
  String get textDirection => 'Dirección del texto';

  @override
  String get paragraphSpacing => 'Espacio entre párrafos';

  @override
  String get paginated => 'Paginado';

  @override
  String get bookStylePagesInsteadOfAContinuousScroll =>
      'Páginas de libro en vez de un scroll continuo';

  @override
  String get enableNSFWSources => '¿Activar fuentes NSFW?';

  @override
  String get showNSFWAniyomiSources => '¿Mostrar fuentes NSFW de Aniyomi?';

  @override
  String get incognitoMode => 'Modo incógnito';

  @override
  String get pauseHistoryTrackingDiscordPresence =>
      'Pausa el historial, el tracking y Discord';

  @override
  String get enableNSFWSources2 => 'Activar fuentes NSFW';

  @override
  String get showSourcesMarked18 => 'Mostrar fuentes marcadas 18+';

  @override
  String get showNSFWSources => 'Mostrar fuentes NSFW';

  @override
  String get adultAniyomiExtensions => 'Extensiones adultas de Aniyomi';

  @override
  String get opensubtitlesAPIKey => 'Clave API de OpenSubtitles';

  @override
  String get pasteYourKey => 'Pega tu clave';

  @override
  String get createAFreeKeyAtOpensubtitlesComConsumers =>
      'Crea una clave gratis en opensubtitles.com → Consumers.';

  @override
  String get shaderDownloadFailedCheckNetwork =>
      'Falló la descarga del shader — revisa la red';

  @override
  String get anime4kEnhancement => 'Mejora Anime4K';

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
  String get anime4kGPUTier => 'Nivel de GPU Anime4K';

  @override
  String get cacheCleared => 'Caché borrada';

  @override
  String get videoBufferSize => 'Tamaño del búfer de vídeo';

  @override
  String get videoBufferLength => 'Duración del búfer de vídeo';

  @override
  String get playerInfoOverlay => 'Overlay de info del reproductor';

  @override
  String get defaultQuality => 'Calidad predeterminada';

  @override
  String get videoDecoder => 'Decodificador de vídeo';

  @override
  String get videoRenderer => 'Renderizador de vídeo';

  @override
  String get defaultAudio => 'Audio predeterminado';

  @override
  String get defaultSpeed => 'Velocidad predeterminada';

  @override
  String get doubleTapSkip => 'Doble toque para saltar';

  @override
  String get closeConfirmation => 'Confirmar al cerrar';

  @override
  String get megaskipDuration => 'Duración de MegaSkip';

  @override
  String get defaultPlayer => 'Reproductor predeterminado';

  @override
  String get defaultAudioAnimeSubDub =>
      'Audio predeterminado (sub/dob de anime)';

  @override
  String get builtIn => 'Integrado';

  @override
  String get playerControls => 'Controles del reproductor';

  @override
  String get reorderOrHideTheButtonsOnThePlayerBar =>
      'Reordena u oculta los botones de la barra del reproductor';

  @override
  String get resumePlayback => 'Reanudar reproducción';

  @override
  String get continueFromWhereYouLeftOff => 'Sigue desde donde lo dejaste';

  @override
  String get askBeforeJumping => 'Preguntar antes de saltar';

  @override
  String get autoAddToMyList => 'Añadir auto a Mi lista';

  @override
  String get addATitleToMyListWhenYouStartWatchingIt =>
      'Añade un título a Mi lista al empezar a verlo';

  @override
  String get autoTrack => 'Tracking auto';

  @override
  String get confirm => 'confirmar';

  @override
  String get autoplayNextEpisode => 'Reproducir el siguiente auto';

  @override
  String get autoSkipFillerEpisodes => 'Saltar fillers auto';

  @override
  String get autoplayTrailer => 'Reproducir tráiler auto';

  @override
  String get playATitleSTrailerOnItsDetailPage =>
      'Reproduce el tráiler de un título en su ficha';

  @override
  String get playTrailersInHD => 'Reproducir tráilers en HD';

  @override
  String get skipIntroButton => 'Botón saltar intro';

  @override
  String get showSkipOpeningEndingOnAnimeWhenDetected =>
      'Mostrar Saltar opening/ending en anime (si se detecta)';

  @override
  String get autoSkipOpening => 'Saltar opening auto';

  @override
  String get jumpPastTheOPOnItsOwnNoTap => 'Salta el OP solo, sin tocar';

  @override
  String get autoSkipRecap => 'Saltar resumen auto';

  @override
  String get jumpPastThePreviouslyOnRecapNoTap =>
      'Salta el resumen de «anteriormente» sin tocar';

  @override
  String get autoSkipEnding => 'Saltar ending auto';

  @override
  String get jumpPastTheEDOnItsOwnNoTap => 'Salta el ED solo, sin tocar';

  @override
  String get megaskipButton => 'Botón MegaSkip';

  @override
  String get aJumpForwardButtonInThePlayerAnyVideo =>
      'Un botón de salto adelante en el reproductor (cualquier vídeo)';

  @override
  String get seekButton => 'Mostrar botones de avance/retroceso';

  @override
  String get seekButtonDescription =>
      'Muestra botones para avanzar y retroceder en el reproductor';

  @override
  String get seekButtonDuration => 'Duración del avance';

  @override
  String get selectSeekButtonDurationDescription =>
      'Elige la duración de avance para estos botones';

  @override
  String get nativeTVPlayer => 'Reproductor nativo de TV';

  @override
  String get tvDecoderMode => 'TV decoder priority';

  @override
  String get tvDecoderHardwareOnly => 'Hardware only';

  @override
  String get tvDecoderHardwareFirst => 'Hardware first (software fallback)';

  @override
  String get tvDecoderSoftwareFirst => 'Software first (hardware fallback)';

  @override
  String get softwareAudioDolbyDTS => 'Audio por software (Dolby/DTS)';

  @override
  String get seekPreviewOnline => 'Vista previa al buscar (online)';

  @override
  String get thumbnailsWhileScrubbingStreamsCostsExtraData =>
      'Miniaturas al arrastrar streams — gasta más datos';

  @override
  String get inAppMiniPlayer => 'In-app mini-player';

  @override
  String get inAppMiniPlayerSubtitle =>
      'Keep watching while browsing Hutatsu. Pinch to resize.';

  @override
  String get autoPictureInPicture => 'Picture-in-picture auto';

  @override
  String get shrinkToAFloatingWindowWhenYouLeaveTheApp =>
      'Se encoge a una ventana flotante al salir de la app';

  @override
  String get showQualityLabel => 'Mostrar etiqueta de calidad';

  @override
  String get plainQualityTextEG1080pOnTheTopBarRight =>
      'Texto de calidad simple (p. ej. 1080p) a la derecha de la barra superior';

  @override
  String get gestureControls => 'Controles por gestos';

  @override
  String get swipeLeftForBrightnessRightForVolume =>
      'Desliza a la izquierda para brillo, a la derecha para volumen';

  @override
  String get swipeToSeek => 'Deslizar para buscar';

  @override
  String get dragLeftOrRightAcrossTheVideoToScrub =>
      'Arrastra izquierda o derecha sobre el vídeo para avanzar';

  @override
  String get holdFor2Speed => 'Mantén para 2×';

  @override
  String get longPressTheVideoToPlayAt2WhileHeld =>
      'Mantén pulsado el vídeo para reproducir a 2× mientras lo tengas';

  @override
  String get clearImageVideoCache => 'Borrar caché de imagen y vídeo';

  @override
  String get styledSubtitlesLibass => 'Subtítulos con estilo (libass)';

  @override
  String get subtitleStyle => 'Estilo de subtítulos';

  @override
  String get requiredForOnlineSubtitleSearch =>
      'Necesario para buscar subtítulos online';

  @override
  String get subtitleLanguage => 'Idioma de subtítulos';

  @override
  String get autoDownloadSubtitles => 'Descargar subtítulos auto';

  @override
  String get whenTheSourceHasNoSubtitleInYourLanguage =>
      'Cuando la fuente no tiene subtítulos en tu idioma';

  @override
  String get autoTranslateSubtitles => 'Traducir subtítulos auto';

  @override
  String get translateToYourLanguageOnPlayWhenTheSourceHasNone =>
      'Traduce a tu idioma al reproducir (si la fuente no tiene)';

  @override
  String get translateSubtitlesTo => 'Traducir subtítulos a';

  @override
  String get pickALanguage => 'Elige un idioma';

  @override
  String get customColour => 'Color personalizado';

  @override
  String get materialYou => 'Material Tú';

  @override
  String get coloursFromYourWallpaper => 'Colores de tu fondo de pantalla';

  @override
  String get pureBlackBackground => 'Fondo negro puro';

  @override
  String get trueBlackForOLED => 'Negro real para OLED';

  @override
  String get posterBadges => 'Badges en pósters';

  @override
  String get qualityAndSubDubBadges => 'Badges de calidad y Sub/Dob';

  @override
  String get animateLists => 'Animar listas';

  @override
  String get cardsFadeInAsYouScroll => 'Las tarjetas aparecen al hacer scroll';

  @override
  String get animationStyle => 'Estilo de animación';

  @override
  String get turnOffMaterialYouToPickAColourYourself =>
      'Desactiva Material You para elegir un color tú';

  @override
  String get removableDrive => 'Unidad extraíble';

  @override
  String get chooseFolder => 'Elegir carpeta…';

  @override
  String get resetToDefault => 'Restablecer predeterminado';

  @override
  String get connected => 'Conectado';

  @override
  String get imageCacheCleared => 'Caché de imágenes borrada';

  @override
  String get providerCacheCleared => 'Caché de proveedores borrada';

  @override
  String get clearImageCache => 'Borrar caché de imágenes';

  @override
  String get clearProviderCache => 'Borrar caché de proveedores';

  @override
  String get showTitleE2 => 'Título de la serie · E2';

  @override
  String get pinned => 'Fijado';

  @override
  String get exoplayerSpikeDev => 'Prueba ExoPlayer (dev)';

  @override
  String get sp0TestSurfaceViewPlaybackSmoothness =>
      'SP0 — probar fluidez de reproducción SurfaceView';

  @override
  String get pasteDiscordToken => 'Pegar token de Discord';

  @override
  String get yourDiscordUserToken => 'Tu token de usuario de Discord';

  @override
  String get pasteToken => 'Pegar token';

  @override
  String get useMobileDataForTorrents => 'Usar datos móviles para torrents';

  @override
  String get discordConnected => 'Discord conectado';

  @override
  String get disconnectDiscord => '¿Desconectar Discord?';

  @override
  String get notConfigured => 'No configurado';

  @override
  String get aDiscordApplicationIDMustBeSetInTheBuildFirst =>
      'Hay que definir un Discord Application ID en el build primero.';

  @override
  String get richPresence => 'Presencia rica';

  @override
  String get showWhatYouReWatchingOnYourProfile =>
      'Muestra lo que estás viendo en tu perfil';

  @override
  String get signInToLinkYourAccount => 'Inicia sesión para vincular tu cuenta';

  @override
  String get autoSync => 'Sync auto';

  @override
  String
  get disconnectingHereOnlySignsThisTrackerOutOnTheTVYourPhoneStaysConnected =>
      'Desconectar aquí solo cierra este tracker en la TV — tu teléfono sigue conectado.';

  @override
  String get continueWatching => 'Seguir viendo';

  @override
  String get continueReading => 'Seguir leyendo';

  @override
  String get seeAll => 'Ver todo';

  @override
  String get libraryLabel => 'Biblioteca';

  @override
  String get sortBy => 'Ordenar por';

  @override
  String get newEpisodeBadges => 'New episode badges';

  @override
  String get comingSoonShort => 'Soon';

  @override
  String get newCategory => 'Nueva categoría';

  @override
  String get personaGym => 'Persona, Gimnasio, …';

  @override
  String get deleteCategory => 'Eliminar categoría';

  @override
  String get yourTitlesStayOnlyTheLabelGoes =>
      'Tus títulos se quedan — solo se va la etiqueta';

  @override
  String get renameCategory => 'Renombrar categoría';

  @override
  String get manageTrackers => 'Gestionar trackers';

  @override
  String get trackers => 'Rastreadores';

  @override
  String get showLabel => 'Serie';

  @override
  String get couldnTLoadPullToRefresh =>
      'No se pudo cargar — tira para actualizar';

  @override
  String get noTitlesInThisList => 'No hay títulos en esta lista';

  @override
  String get signInToBuildYourList => 'Inicia sesión para armar tu lista';

  @override
  String get signInToBuildYourListDesc =>
      'Save and track your favourite anime, manga, and novels.';

  @override
  String get titlesYouAddAppearHere => 'Los títulos que añadas aparecen aquí';

  @override
  String get couldnTLoadTryAgainFromSettings =>
      'No se pudo cargar — inténtalo de nuevo en Ajustes';

  @override
  String get search2 => 'Buscar…';

  @override
  String get voiceSearch => 'Búsqueda por voz';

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
  String get allSources => 'Todas las fuentes';

  @override
  String get currentSource => 'Fuente actual';

  @override
  String get searchFailedTryAgain => 'La búsqueda falló — inténtalo de nuevo';

  @override
  String get searchForSomethingToWatch => 'Busca algo para ver';

  @override
  String get recentSearches => 'Búsquedas recientes';

  @override
  String get clearSearchHistory => 'Borrar historial de búsqueda';

  @override
  String get checkTheSpellingOrTryADifferentTitle =>
      'Revisa la ortografía o prueba otro título.';

  @override
  String get browseSources => 'Explorar fuentes';

  @override
  String get thisSourceHasNoFilters => 'Esta fuente no tiene filtros';

  @override
  String get searchIn => 'Buscar en';

  @override
  String get filters => 'Filtros';

  @override
  String get sourceFilters => 'Filtros de la fuente';

  @override
  String get clearFilters => 'Borrar filtros';

  @override
  String get topPicks => 'Destacados';

  @override
  String get anime => 'Animado';

  @override
  String get moviesSeries => 'Películas y series';

  @override
  String get noSourcesInstalled => 'No hay fuentes instaladas';

  @override
  String get fromYourResults => '· de tus resultados';

  @override
  String get any => 'Cualquiera';

  @override
  String get someSourcesDonTProvideGenres => 'algunas fuentes no dan géneros';

  @override
  String get searchInSources => 'Buscar en fuentes';

  @override
  String get turnAllOff => 'Apagar todas';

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
  String get extensionsUpdated => 'Extensiones actualizadas';

  @override
  String get incognito => 'Incógnito';

  @override
  String get reconnectToSync => 'Reconectar para sincronizar';

  @override
  String get yourSessionExpiredTapToSignInAndSyncYourLibrary =>
      'Tu sesión caducó — toca para iniciar sesión y sincronizar tu biblioteca.';

  @override
  String get solveCloudflare => 'Resolver Cloudflare';

  @override
  String get switchSource => 'Cambiar fuente';

  @override
  String get moviesTV => 'Películas y TV';

  @override
  String get couldnTLoadComingSoonPullToRefresh =>
      'No se pudo cargar próximamente — tira para actualizar.';

  @override
  String get streamURL => 'URL del stream';

  @override
  String get exoplayerSurfaceViewSpikeSP0 =>
      'Prueba ExoPlayer SurfaceView (SP0)';

  @override
  String get episodes => 'Episodios';

  @override
  String get season => 'Temporada';

  @override
  String get jumpToEpisode => 'Ir al episodio…';

  @override
  String get preferredLanguage => 'Idioma preferido…';

  @override
  String get searchOnline => 'Buscar online…';

  @override
  String get onlineSubtitles => 'Subtítulos online';

  @override
  String get audioSubs => 'Audio y subs';

  @override
  String get nextEpisode => 'Siguiente episodio';

  @override
  String get colour => 'Color';

  @override
  String get snapshot => 'Captura';

  @override
  String get sleepTimer => 'Temporizador de apagado';

  @override
  String get pictureInPicture => 'Imagen en imagen';

  @override
  String get switchPlayer => 'Switch Player';

  @override
  String get cast => 'Transmitir';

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
  String get playbackStats => 'Estadísticas de reproducción';

  @override
  String get sleepTimerOn => 'Temporizador activado';

  @override
  String get lockControls => 'Bloquear controles';

  @override
  String get chat => 'Charlar';

  @override
  String get previousEpisode => 'Episodio anterior';

  @override
  String get nextEpisode2 => 'Siguiente episodio';

  @override
  String get translated => 'Traducido';

  @override
  String get thisSourceCanTBeCastTryAnotherSource =>
      'Esta fuente no se puede transmitir — prueba otra.';

  @override
  String get rewind10Seconds => 'Retroceder 10 segundos';

  @override
  String get forward10Seconds => 'Adelantar 10 segundos';

  @override
  String get stopCasting => 'Dejar de transmitir';

  @override
  String get usingTheBuiltInPlayerForThisSource =>
      'Usando el reproductor integrado para esta fuente.';

  @override
  String get closeVideo => '¿Cerrar el vídeo?';

  @override
  String get areYouSureYouWantToCloseTheVideo =>
      '¿Seguro que quieres cerrar el vídeo?';

  @override
  String get downloadInSettings => 'Descargar en Ajustes';

  @override
  String get getTheAnime4KShaders06MBThenTurnItOn =>
      'Descarga los shaders Anime4K (~0,6 MB) y actívalo';

  @override
  String get gpuTIER => 'NIVEL DE GPU';

  @override
  String get endOfEpisode => 'Fin del episodio';

  @override
  String get closeAppWhenTimerEnds => 'Cerrar la app al acabar el temporizador';

  @override
  String get exitTheAppToSaveBattery => 'Sal de la app para ahorrar batería';

  @override
  String get playNow => 'Reproducir ahora';

  @override
  String get skipRecap => 'Saltar resumen';

  @override
  String get unlockControls => 'Desbloquear controles';

  @override
  String get tapToUnlock => 'Toca para desbloquear';

  @override
  String get subtitleDelay => 'Retraso de subtítulos';

  @override
  String get audioDelay => 'Retraso de audio';

  @override
  String get androidPlayer => 'Android Player';

  @override
  String get androidPlayerUnavailable => 'Android Player could not start';

  @override
  String get audioNormalization => 'Normalización de audio';

  @override
  String get searchSubtitlesOnline => 'Buscar subtítulos online';

  @override
  String get loadFromFile => 'Cargar desde archivo…';

  @override
  String get translateSubtitles => 'Traducir subtítulos…';

  @override
  String get language => 'Idioma:';

  @override
  String get movieOrShowTitle => 'Título de película o serie';

  @override
  String get theQuickBrownFox => 'El veloz murciélago hindú';

  @override
  String get seekBar => 'Barra de progreso';

  @override
  String get autoScrollSettings => 'Ajustes de auto-scroll';

  @override
  String get autoScroll => 'Desplazamiento auto';

  @override
  String get touchThePageToPauseItPicksUpAgainWhenYouLetGo =>
      'Toca la página para pausar — sigue al soltar.';

  @override
  String get floatingButton => 'Botón flotante';

  @override
  String get nextChapter => 'Siguiente capítulo';

  @override
  String get orKeepPulling => 'o sigue tirando';

  @override
  String get thatSTheLastChapter => 'Ese es el último capítulo.';

  @override
  String get readerSettings => 'Ajustes del lector';

  @override
  String get noOtherChaptersLoadedYet => 'Aún no hay más capítulos cargados';

  @override
  String get chapters => 'Capítulos';

  @override
  String get direction => 'DIRECCIÓN';

  @override
  String get autoWebtoonMode => 'Modo webtoon auto';

  @override
  String get pullToChangeChapter => 'Tira para cambiar de capítulo';

  @override
  String get volumeKeysTurnPages => 'Teclas de volumen pasan páginas';

  @override
  String get invertVolumeKeys => 'Invertir teclas de volumen';

  @override
  String get brightness => 'Brillo';

  @override
  String get previousChapter => 'Capítulo anterior';

  @override
  String get thisTitle => 'Este título';

  @override
  String get nextChapter2 => 'Siguiente capítulo →';

  @override
  String get textSize => 'Tamaño del texto';

  @override
  String get appliesStraightAway => 'Se aplica al momento';

  @override
  String get left => 'Izquierda';

  @override
  String get justify => 'Justificar';

  @override
  String get ltr => 'LTR';

  @override
  String get rtl => 'RTL';

  @override
  String get letterSpacing => 'Espaciado de letras';

  @override
  String get wordSpacing => 'Espaciado de palabras';

  @override
  String get alignment => 'Alineación';

  @override
  String get a => 'A';

  @override
  String get searchEpisodes => 'Buscar episodios';

  @override
  String get titleOrEpisodeNumber => 'Título o número de episodio';

  @override
  String get failedToLoadThisTitle => 'No se pudo cargar este título';

  @override
  String get offlineTitle => 'Estás sin conexión';

  @override
  String get offlineBody => 'Check your connection and try again.';

  @override
  String get backOnline => 'Back online';

  @override
  String get noInternet => 'No internet connection';

  @override
  String get changeStatus => 'Cambiar estado';

  @override
  String get tracking => 'Seguimiento';

  @override
  String get noEpisodesAvailableFromThisSource =>
      'No hay episodios en esta fuente';

  @override
  String get episodesNotYetAired => 'Episodes not yet aired — check back later';

  @override
  String get noEpisodesMatchYourSearch =>
      'Ningún episodio coincide con tu búsqueda';

  @override
  String get everyChapterIsAlreadyDownloaded =>
      'Todos los capítulos ya están descargados';

  @override
  String get downloadChapters => 'Descargar capítulos';

  @override
  String get thisWillTakeAWhileAndUseALotOfStorage =>
      'Esto tardará y usará bastante almacenamiento';

  @override
  String get findEpisode => 'Buscar episodio';

  @override
  String get findChapter => 'Find chapter';

  @override
  String get refreshChapters => 'Actualizar capítulos';

  @override
  String get refreshEpisodes => 'Actualizar episodios';

  @override
  String get reverseList => 'Invertir lista';

  @override
  String get seasons => 'Temporadas';

  @override
  String get goToEpisode => 'Ir al episodio';

  @override
  String get episodeNumber => 'Número de episodio';

  @override
  String get cancelDownload => 'Cancelar descarga';

  @override
  String get downloaded => 'Descargado';

  @override
  String get downloadChapter => 'Descargar capítulo';

  @override
  String get deleteDownload => 'Eliminar descarga';

  @override
  String get resumeDownload => 'Reanudar descarga';

  @override
  String get status => 'Estado';

  @override
  String get year => 'Año';

  @override
  String get studio => 'Estudio';

  @override
  String get genres => 'Géneros';

  @override
  String get synopsis => 'Sinopsis';

  @override
  String get readMore => 'Leer más';

  @override
  String get downloadChooseServer => 'Descargar · elegir servidor';

  @override
  String get noDownloadSourcesFound => 'No se encontraron fuentes de descarga';

  @override
  String get audio => 'Audio';

  @override
  String get noEpisodesMatch => 'Ningún episodio coincide';

  @override
  String get selectEpisodes => 'Seleccionar episodios';

  @override
  String get startFrom => 'Empezar desde';

  @override
  String get jumpToEpisode2 => 'Ir al episodio';

  @override
  String get downloadEpisodes => 'Descargar episodios';

  @override
  String get noEpisodes => 'Sin episodios';

  @override
  String get dub2 => 'doblaje';

  @override
  String get autoBestAvailable => 'Auto · la mejor disponible';

  @override
  String get linksReloaded => 'Enlaces recargados';

  @override
  String get noSourcesFoundForThisEpisode =>
      'No se encontraron fuentes para este episodio';

  @override
  String get starring => 'Protagonistas';

  @override
  String get creators => 'Creadores';

  @override
  String get notify => 'Avisar';

  @override
  String get stopAlerts => 'Parar avisos';

  @override
  String get trackedEditStatusScoreProgress =>
      'En tracking — edita estado, nota y progreso';

  @override
  String get openSourceSite => 'Abrir sitio de la fuente';

  @override
  String get signInToSource => 'Sign in';

  @override
  String get welcomeBack => 'Qué bueno verte';

  @override
  String get signInToSyncYourListAcrossDevices =>
      'Inicia sesión para sincronizar tu lista entre dispositivos.';

  @override
  String get logIn => 'Entrar';

  @override
  String get passwordMustBeAtLeast8Characters =>
      'La contraseña debe tener al menos 8 caracteres';

  @override
  String get createAccount => 'Crear cuenta';

  @override
  String get saveYourListAndContinueWatchingAnywhere =>
      'Guarda tu lista y sigue viendo donde sea.';

  @override
  String get notSignedIn => 'Sin sesión';

  @override
  String get noAccountConnected => 'Ninguna cuenta conectada';

  @override
  String get haveTheApp => '¿Tienes la app?';

  @override
  String get noApp => '¿Sin app?';

  @override
  String get resetPassword => 'Restablecer contraseña';

  @override
  String get youExampleCom => 'tu@ejemplo.com';

  @override
  String get sendLink => 'Enviar enlace';

  @override
  String get email => 'Correo electrónico';

  @override
  String get password => 'Contraseña';

  @override
  String get forgotPassword => '¿Olvidaste la contraseña?';

  @override
  String get name => 'Nombre';

  @override
  String get password8Characters => 'Contraseña (8+ caracteres)';

  @override
  String get editName => 'Editar nombre';

  @override
  String get yourName => 'Tu nombre';

  @override
  String get couldnTUpdateYourName => 'No se pudo actualizar tu nombre';

  @override
  String get pairATV => 'Emparejar una TV';

  @override
  String get addPhoto => 'Añadir foto';

  @override
  String get backUpBeforeLoggingOut => '¿Hacer copia antes de cerrar sesión?';

  @override
  String get logOutAnyway => 'Cerrar sesión igual';

  @override
  String get reconnect => 'Reconectar';

  @override
  String get signInWithYourPhone => 'Inicia sesión con tu teléfono';

  @override
  String get signingIn => 'Iniciando sesión…';

  @override
  String get getANewCode => 'Pedir un código nuevo';

  @override
  String get sendTrackers => 'Enviar trackers';

  @override
  String get chooseTrackersToSend => 'Elige los trackers a enviar';

  @override
  String get sendToTV => 'Enviar a la TV';

  @override
  String get signInToYourAccountFirstNthenPairYourTV =>
      'Inicia sesión en tu cuenta primero,\\nluego empareja tu TV.';

  @override
  String get enterTheCodeFromYourTV => 'Introduce el código de tu TV';

  @override
  String get abcd2345 => 'ABCD 2345';

  @override
  String get thisTVWillSignIntoYourAccountYouCanSignItOutLater =>
      'Esta TV iniciará sesión en tu cuenta. Puedes cerrarla luego.';

  @override
  String get alsoSendYourTrackersAniListMyAnimeListSimkl =>
      'También enviar tus trackers (AniList, MyAnimeList, Simkl)';

  @override
  String get yourTVIsSignedIn => 'Tu TV está conectada';

  @override
  String get itShouldSwitchToYourAccountInAMoment =>
      'Debería pasar a tu cuenta en un momento.';

  @override
  String get backedUpToCloud => 'Copia guardada en la nube';

  @override
  String get couldnTSaveTheBackupFileStoragePermissionMayBeNeeded =>
      'No se pudo guardar el archivo de copia — puede hacer falta permiso de almacenamiento.';

  @override
  String get noCloudBackupFound => 'No hay copia en la nube';

  @override
  String get thatFileIsnTAValidBackup => 'Ese archivo no es una copia válida.';

  @override
  String get pickABackup => 'Elige una copia';

  @override
  String get couldnTReadThatBackupFile =>
      'No se pudo leer ese archivo de copia.';

  @override
  String get restoreComplete => 'Restauración lista';

  @override
  String get saveToAFile => 'Guardar en un archivo';

  @override
  String get saveABackupFileToYourDownloadsFolder =>
      'Guarda un archivo de copia en tu carpeta de Descargas';

  @override
  String get backUpToCloud => 'Copia a la nube';

  @override
  String get saveACopyToYourAccountNeedsSignIn =>
      'Guarda una copia en tu cuenta · hay que iniciar sesión';

  @override
  String get restoreFromAFile => 'Restaurar desde un archivo';

  @override
  String get pickABackupFileYouSavedEarlier =>
      'Elige un archivo de copia que hayas guardado';

  @override
  String get restoreFromCloud => 'Restaurar desde la nube';

  @override
  String get bringBackYourLatestCloudBackup =>
      'Trae de vuelta tu última copia en la nube';

  @override
  String get episodesYouDownloadAppearHere =>
      'Los episodios que descargues aparecen aquí';

  @override
  String get deleteAllEpisodes => 'Eliminar todos los episodios';

  @override
  String get deleteAllDownloads => '¿Eliminar todas las descargas?';

  @override
  String get deleteAll => 'Eliminar todo';

  @override
  String get changeDownloadFolder => 'Cambiar carpeta de descarga';

  @override
  String get savingTo => 'Guardando en';

  @override
  String get needsAFileManagerAppOnTheTV =>
      'Hace falta un gestor de archivos en la TV';

  @override
  String get downloadLocation => 'Ubicación de descargas';

  @override
  String get novelChaptersYouDownloadAppearHere =>
      'Los capítulos de novela que descargues aparecen aquí';

  @override
  String get stopDownloading => '¿Parar la descarga?';

  @override
  String get keepGoing => 'Seguir';

  @override
  String get stopAll => 'Parar todo';

  @override
  String get searchDownloads => 'Buscar descargas';

  @override
  String get deleteAllChapters => 'Eliminar todos los capítulos';

  @override
  String get deleteAllChapters2 => '¿Eliminar todos los capítulos?';

  @override
  String get chapter => 'Capítulo';

  @override
  String get downloadSettings => 'Ajustes de descarga';

  @override
  String get parallelDownloads => 'Descargas en paralelo';

  @override
  String get connectionsPerDownload => 'Conexiones por descarga';

  @override
  String get novels => 'Novelas';

  @override
  String get noDownloadsMatchYourSearch =>
      'Ninguna descarga coincide con tu búsqueda';

  @override
  String get collapseAll => 'Contraer todo';

  @override
  String get requestedControl => 'Control solicitado';

  @override
  String get noParticipantsYet => 'Aún no hay participantes';

  @override
  String get guest => 'Invitado';

  @override
  String get wantsControl => 'Quiere el control';

  @override
  String get giveControl => 'Dar el control';

  @override
  String get hostControlsPlayback => 'El anfitrión controla la reproducción';

  @override
  String get requestControl => 'Pedir el control';

  @override
  String get inviteCopied => 'Invitación copiada';

  @override
  String get roomChat => 'Chat de la sala';

  @override
  String get noMessagesYet => 'Aún no hay mensajes';

  @override
  String get message => 'Mensaje...';

  @override
  String get invite => 'Invitar';

  @override
  String get watchTogether => 'Ver juntos';

  @override
  String get createARoom => 'Crear una sala';

  @override
  String get joinWithACode => 'Unirse con un código';

  @override
  String get roomNotFound => 'Sala no encontrada';

  @override
  String get enterRoomCode => 'Introduce el código de sala';

  @override
  String get eGABC234 => 'p. ej. ABC234';

  @override
  String get hostIsChoosing => 'El anfitrión está eligiendo…';

  @override
  String get youLlStartWatchingAutomaticallyWhenTheHostPlaysSomething =>
      'Empezarás a ver en automático cuando el anfitrión ponga algo.';

  @override
  String get participants => 'Participantes';

  @override
  String get signInToUseWatchParty => 'Inicia sesión para usar Quedada';

  @override
  String get youReAlreadyInAParty => 'Ya estás en una quedada';

  @override
  String get watchTogether2 => 'Ver juntos';

  @override
  String get createAPartyAndInviteFriendsOrJoinAnExistingOneWithACode =>
      'Crea una quedada e invita amigos, o únete a una existente con un código.';

  @override
  String get aniyomiIsnTAvailableOnThisDevice =>
      'Aniyomi no está disponible en este dispositivo.';

  @override
  String get installed => 'Instalado';

  @override
  String get repositories => 'Repositorios';

  @override
  String get languages => 'Idiomas';

  @override
  String get addAniyomiRepo => 'Añadir repo Aniyomi';

  @override
  String get noAniyomiSourcesInstalled => 'No hay fuentes Aniyomi instaladas.';

  @override
  String get removeRepo => '¿Quitar repo?';

  @override
  String get noAniyomiReposAddedYetNPressAddAniyomiRepoToAddOne =>
      'Aún no hay repos Aniyomi.\\nPulsa «Añadir repo Aniyomi» para añadir uno.';

  @override
  String get addRepository => 'Añadir repositorio';

  @override
  String get searchNovelSources => 'Buscar fuentes de novelas';

  @override
  String get noSourcesInstalledYet => 'Aún no hay fuentes instaladas.';

  @override
  String get addNovelRepo => 'Añadir repo de novelas';

  @override
  String get removeRepository => 'Quitar repositorio';

  @override
  String get noSourcesInThisRepo => 'No hay fuentes en este repo.';

  @override
  String get addRepo => 'Añadir repo';

  @override
  String get noProvidersInstalled => 'No hay proveedores instalados.';

  @override
  String get noSourcesInThisRepoYet => 'Aún no hay fuentes en este repo.';

  @override
  String get leaveBlankToUseTheRepoSOwnName =>
      'Déjalo en blanco para usar el nombre del repo';

  @override
  String get addCloudStreamRepo => 'Añadir repo CloudStream';

  @override
  String get noCloudStreamSourcesInstalled =>
      'No hay fuentes CloudStream instaladas.';

  @override
  String get cloudstream => 'flujo de nube';

  @override
  String get sourceSettings => 'Ajustes de la fuente';

  @override
  String get otherSettings => 'Otros ajustes';

  @override
  String get otherSettingsSubtitle =>
      'Esta fuente tiene ajustes que aún no podemos mostrar aquí';

  @override
  String get sourceDomain => 'Dominio de la fuente';

  @override
  String get sourceDomainHint =>
      'Déjalo vacío para usar el dominio propio de la fuente.';

  @override
  String resetSourceDataConfirm(String name) {
    return '¿Restablecer los datos guardados de $name? Esto borra su configuración guardada, el inicio de sesión y las cookies. Tu lista, historial y descargas no se ven afectados.';
  }

  @override
  String get removeRepository2 => '¿Quitar repositorio?';

  @override
  String get removeThisRepositoryAndItsSources =>
      '¿Quitar este repositorio y sus fuentes?';

  @override
  String get removed => 'Quitado';

  @override
  String get alreadyUpToDate => 'Ya está actualizado';

  @override
  String get removeRepo2 => 'Quitar repo';

  @override
  String get noInstallableSourcesFoundInThisRepo =>
      'No hay fuentes instalables en este repo.';

  @override
  String get thisRemovesTheSourceFromYourInstalledList =>
      'Esto quita la fuente de tu lista de instaladas.';

  @override
  String get addCSRepo => 'Añadir repo CS';

  @override
  String get cloudstreamIsnTAvailableOnThisDevice =>
      'CloudStream no está disponible en este dispositivo.';

  @override
  String get checkUpdates => 'Buscar actualizaciones';

  @override
  String get pasteACloudStreamRepositoryURL =>
      'Pega la URL de un repositorio CloudStream.';

  @override
  String get reTest => 'Volver a probar';

  @override
  String get noEnabledSourcesToTest => 'No hay fuentes activas para probar.';

  @override
  String get notSearched => 'Sin buscar';

  @override
  String get thisSourceHasNoSettings => 'Esta fuente no tiene ajustes';

  @override
  String get resetToDefaults => 'Restablecer predeterminados';

  @override
  String get providerSettings => 'Ajustes del proveedor';

  @override
  String get openThisSourceSOwnSettingsEGServerLanguage =>
      'Abre los ajustes propios de esta fuente (p. ej. servidor, idioma)';

  @override
  String get theProviderWillBeRemovedFromYourInstalledSources =>
      'El proveedor se quitará de tus fuentes instaladas.';

  @override
  String get addMihonRepo => 'Añadir repo Mihon';

  @override
  String get addTsundokuRepo => 'Añadir repo Tsundoku';

  @override
  String get addIReaderRepo => 'Añadir repo IReader';

  @override
  String get noTsundokuReposAddedYetNTapAddTsundokuRepoToAddOne =>
      'Aún no hay repos Tsundoku.\\nToca \"Añadir repo Tsundoku\" para añadir uno.';

  @override
  String get noIReaderReposAddedYetNTapAddIReaderRepoToAddOne =>
      'Aún no hay repos IReader.\\nToca \"Añadir repo IReader\" para añadir uno.';

  @override
  String get noMihonReposAddedYetNTapAddMihonRepoToAddOne =>
      'Aún no hay repos Mihon.\\nToca «Añadir repo Mihon» para añadir uno.';

  @override
  String get n1Update => '1 actualización';

  @override
  String get noExtensionsFoundInThisRepo =>
      'No se encontraron extensiones en este repo.';

  @override
  String get thisRemovesTheExtensionFromYourInstalledSources =>
      'Esto quita la extensión de tus fuentes instaladas.';

  @override
  String get noMihonSourcesInstalled => 'No hay fuentes Mihon instaladas.';

  @override
  String get noTsundokuSourcesInstalled =>
      'No hay fuentes Tsundoku instaladas.';

  @override
  String get noIReaderSourcesInstalled => 'No hay fuentes IReader instaladas.';

  @override
  String get noAniyomiReposAddedYetNTapAddAniyomiRepoToAddOne =>
      'Aún no hay repos Aniyomi.\\nToca «Añadir repo Aniyomi» para añadir uno.';

  @override
  String get clearAll => 'Borrar todo';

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
  String get nothingWatchedYet => 'Aún no has visto nada';

  @override
  String get nothingReadYet => 'Aún no has leído nada';

  @override
  String get checkingForNewEpisodes => 'Buscando episodios nuevos…';

  @override
  String get checkNow => 'Comprobar ahora';

  @override
  String get turnOff => 'Desactivar';

  @override
  String get joinBetaUpdates => '¿Unirse a actualizaciones beta?';

  @override
  String get joinBeta => 'Unirse a la beta';

  @override
  String get whatSNew => 'Novedades';

  @override
  String get categories => 'Categorías';

  @override
  String get moviesSeries2 => 'Películas/Series';

  @override
  String get longPressASourceToPinItToTheTop =>
      'Mantén pulsada una fuente para fijarla arriba';

  @override
  String get searchSources => 'Buscar fuentes';

  @override
  String get justLook => 'Solo mirar';

  @override
  String get moveProgressHere => 'Mover el progreso aquí';

  @override
  String get newAniListList => 'Nueva lista de AniList';

  @override
  String get rewatchingFavourites => 'Reviendo, Favoritos, …';

  @override
  String get anilistCustomLists => 'Listas personalizadas de AniList';

  @override
  String get savedToYourAniListAccount => 'Guardado en tu cuenta de AniList';

  @override
  String get newList => 'Nueva lista';

  @override
  String get createsItOnAniList => 'La crea en AniList';

  @override
  String get yourTrackersDisagree => 'Tus trackers no coinciden';

  @override
  String get applyingSetsThemAllToTheNumberBelow =>
      'Al aplicar, todos pasan al número de abajo.';

  @override
  String get wrongTitleChangeMatch =>
      '¿Título incorrecto?  Cambiar coincidencia';

  @override
  String get searchTheCorrectTitle => 'Busca el título correcto…';

  @override
  String get noMatchesFound => 'No hay coincidencias';

  @override
  String get removeFromMyList => 'Quitar de Mi lista';

  @override
  String get details => 'Detalles';

  @override
  String get noDescriptionAvailable => 'No hay descripción.';

  @override
  String get playWith => 'Reproducir con…';

  @override
  String get playMirror => 'Reproducir espejo';

  @override
  String get chooseLinkFirst => 'Choose link before playing';

  @override
  String get chooseLinkFirstSubtitle =>
      'Show the link list every time you play an episode';

  @override
  String get chooseTheSourceBeforeItStarts =>
      'Elige la fuente antes de que empiece';

  @override
  String get reloadLinks => 'Recargar enlaces';

  @override
  String get fetchFreshStreamsIfPlaybackKeepsFailing =>
      'Pide streams nuevos si la reproducción sigue fallando';

  @override
  String get alsoUpdatesYourConnectedTrackers =>
      'También actualiza tus trackers conectados';

  @override
  String get markThisAndAllAboveAsWatched =>
      'Marcar este y todos los de arriba como vistos';

  @override
  String get playThisEpisodeWith => 'Reproducir este episodio con';

  @override
  String get builtInPlayer => 'Reproductor integrado';

  @override
  String get mpvPlayer => 'mpv';

  @override
  String get otherApps => 'Otras apps';

  @override
  String get seeAll2 => 'Ver todo';

  @override
  String get webView => 'WebView';

  @override
  String get openInBrowser => 'Abrir en el navegador';

  @override
  String get markAsRead => 'Mark as read';

  @override
  String get copyLink => 'Copiar enlace';

  @override
  String get removeTracking => 'Quitar tracking';

  @override
  String get noTrackersConnectedNConnectOneInSettingsConnections =>
      'No hay trackers conectados.\\nConecta uno en Ajustes → Conexiones.';

  @override
  String get syncAllAtOnce => 'Sincronizar todo a la vez';

  @override
  String get addTracking => 'Añadir tracking';

  @override
  String get addToYourList => 'Añadir a tu lista';

  @override
  String get removeFromList => 'Quitar de la lista';

  @override
  String get customLists => 'Listas personalizadas';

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
  String get notInAny => 'En ninguna';

  @override
  String get status2 => 'Estado';

  @override
  String get applyChanges => 'Aplicar cambios';

  @override
  String get navigationBar => 'Barra de navegación';

  @override
  String get navigationBarSubtitle => 'Qué pestañas se muestran y en qué orden';

  @override
  String get navDockBehavior => 'Dock behavior';

  @override
  String get keepDockExpanded => 'Keep dock expanded';

  @override
  String get keepDockExpandedSubtitle =>
      'Keep the labels visible while scrolling';

  @override
  String connectedCount(int count) {
    return '$count conectados';
  }

  @override
  String get syncLibraryAlreadySynced =>
      'Tu biblioteca ya está sincronizada con esta cuenta.';

  @override
  String syncLibraryPushed(int history, int list) {
    return 'Sincronizados $history del historial + $list elementos de la lista con tu cuenta.';
  }

  @override
  String navTabsOnBar(int count, int max) {
    return 'En la barra · $count/$max';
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
  String get navTabsNotShown => 'No se muestra';

  @override
  String get navTabsEveryTabOnBar => 'Todas las pestañas están en la barra.';

  @override
  String get searchMovesToHomeInZMode =>
      'Search moves to the top of Home in Z Mode.';

  @override
  String navTabsHelp(int minTabs, int maxTabs) {
    return 'Arrastra para reordenar. Las pestañas ${minTabs}a$maxTabs caben en la barra.\n\nEl perfil está fijado porque es la única forma de acceder a Configuración; si lo ocultaras, no habría forma de volver a esta pantalla. La programación solo aparece en el modo de transmisión; no se muestra la programación mientras lees.';
  }

  @override
  String get navTabsStreamingOnly => 'Solo transmisión en directo';

  @override
  String get navTabsRemove => 'Eliminar';

  @override
  String navTabsKeepMinTabs(int min) {
    return 'Mantén al menos $min pestañas';
  }

  @override
  String get navTabsAdd => 'Agregar';

  @override
  String get navTabsBarFull => 'El bar está lleno';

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
    return 'Añadido: $count fuente(s) de CloudStream disponible(s)';
  }

  @override
  String failedToAddRepository(String error) {
    return 'Error al agregar el repositorio: $error';
  }

  @override
  String get repositoryUrlLabel => 'URL del repositorio';

  @override
  String noResultsFor(String query) {
    return 'No hay resultados para \"$query\"';
  }

  @override
  String get yourSavedTitles => 'Tus títulos guardados';

  @override
  String myListPlusTrackers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'trackers',
      one: 'tracker',
    );
    return 'Mi lista + $count $_temp0';
  }

  @override
  String get sort => 'Clasificar';

  @override
  String get shuffle => 'Elegir al azar';

  @override
  String get giveItAName => 'Ponle un nombre';

  @override
  String get youAlreadyHaveThatOne => 'Ya tienes ese';

  @override
  String get thatNameIsTaken => 'Ese nombre ya está ocupado.';

  @override
  String get notConnected => 'No conectado';

  @override
  String connectedWithViewer(String name) {
    return 'Conectado · $name';
  }

  @override
  String get allTypes => 'Todos los tipos';

  @override
  String get nothingHereInThisFilter => 'Nada aquí en este filtro';

  @override
  String get noMangaHereInThisFilter => 'Aquí no hay manga en este filtro';

  @override
  String get noNovelsHereInThisFilter => 'No hay novelas aquí en este filtro';

  @override
  String get mangaYouAddAppearHere => 'Los mangas que añadas aparecerán aquí.';

  @override
  String get novelsYouAddAppearHere =>
      'Las novelas que añadas aparecerán aquí.';

  @override
  String get relations => 'Relaciones';

  @override
  String get overview => 'Overview';

  @override
  String get director => 'Director';

  @override
  String get writer => 'Writer';

  @override
  String get characters => 'Caracteres';

  @override
  String get noCastInformation => 'No hay información sobre el reparto.';

  @override
  String get noRelatedTitles => 'No hay títulos relacionados';

  @override
  String get markedAsWatched => 'Marcado como visto';

  @override
  String get markedUnwatched => 'Marcado como no vigilado';

  @override
  String markedEpisodesAsWatched(int count) {
    return 'Se han marcado $count episodios como vistos';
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
    return '¿Descargar $count capítulos?';
  }

  @override
  String get cachedSourceJsFiles =>
      'Archivos .js de origen almacenados en caché';

  @override
  String disconnectTrackerQuestion(String name) {
    return 'Desconectar $name?';
  }

  @override
  String trackerDisconnectBody(String name) {
    return 'La sincronización automática se detendrá. Tu cuenta $name no ha cambiado; puedes volver a conectarte cuando quieras.';
  }

  @override
  String connectedAs(String name) {
    return 'Conectado como $name';
  }

  @override
  String trackerConnectionCanceled(String name) {
    return '$name conexión cancelada';
  }

  @override
  String connectTracker(String name) {
    return 'Conectar $name';
  }

  @override
  String get connectingEllipsis => 'Conectando...';

  @override
  String updateTrackerAsYouWatch(String name) {
    return 'Actualiza $name mientras miras';
  }

  @override
  String findingTitle(String title) {
    return 'Encontrar \"$title\"…';
  }

  @override
  String titleIsntOnThisSource(String title) {
    return '\"$title\" no está en esta fuente';
  }

  @override
  String couldntOpenTitle(String title) {
    return 'No se pudo abrir \"$title\"';
  }

  @override
  String get noWebPageForThisSource => 'No hay página web para esta fuente.';

  @override
  String get couldNotOpenSourceSite => 'No se pudo abrir el sitio de origen.';

  @override
  String notificationsOffFor(String title) {
    return 'Notificaciones desactivadas para \"$title\"';
  }

  @override
  String youllBeNotifiedOfNewEpisodesFor(String title) {
    return 'Se te notificará sobre los nuevos episodios de \"$title\"';
  }

  @override
  String youllBeNotifiedOfNewChaptersFor(String title) {
    return 'Se te notificará sobre los nuevos capítulos de \"$title\"';
  }

  @override
  String get external => 'Externo';

  @override
  String episodeLabel(int number) {
    return 'Episodio $number';
  }

  @override
  String downloadSeasonEpisode(int season, int episode) {
    return 'Descargar S$season:E$episode';
  }

  @override
  String downloadEpisodeLabel(int episode) {
    return 'Descargar E$episode';
  }

  @override
  String get continueLabel => 'Continuar';

  @override
  String continueEpisode(int episode) {
    return 'Continuar E$episode';
  }

  @override
  String get noEpisodesToDownload => 'No hay episodios para descargar';

  @override
  String get addedToDownloads => 'Añadido a las descargas';

  @override
  String downloadingNEpisodes(int count) {
    return 'Descargando $count episodios';
  }

  @override
  String get addToMyList => 'Añadir a mi lista';

  @override
  String get notifyOnNewChapters => 'Notificar sobre nuevos capítulos';

  @override
  String get notifyOnNewEpisodes =>
      'Recibir notificaciones sobre nuevos episodios';

  @override
  String get allowNotificationsForAlerts =>
      'Allow notifications in Android settings to receive alerts.';

  @override
  String get syncStatusScoreProgress =>
      'Estado de sincronización, puntuación y progreso';

  @override
  String seasonCount(int count) {
    return '$count Estaciones';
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
      'Esta fuente necesita encabezados especiales que su reproductor externo no puede enviar, utilizando el reproductor integrado.';

  @override
  String timerMinutes(int count) {
    return '$count minutos';
  }

  @override
  String couldNotLoadSubtitle(String error) {
    return 'No se pudo cargar el subtítulo: $error';
  }

  @override
  String get speed => 'Velocidad';

  @override
  String get styledSubtitlesLibassSubtitle =>
      'Estilo auténtico: letreros, karaoke. Vuelve a abrir el episodio para postularte.';

  @override
  String couldntDownloadFile(String file) {
    return 'No se pudo descargar $file';
  }

  @override
  String get audioNormalizationSubtitle =>
      'Regula el volumen: realza los diálogos bajos y atenúa las escenas ruidosas.';

  @override
  String get playbackSpeed => 'Velocidad de reproducción';

  @override
  String get quality => 'Calidad';

  @override
  String get sources => 'Fuentes';

  @override
  String get normalSpeed => 'Normal';

  @override
  String get subtitles => 'Subtítulos';

  @override
  String preferredLanguageColon(String name) {
    return 'Idioma preferido: $name';
  }

  @override
  String nextCount(int count) {
    return 'Siguiente $count';
  }

  @override
  String allCount(int count) {
    return 'Todos $count';
  }

  @override
  String notSavedCount(int count) {
    return '$count no se guardó';
  }

  @override
  String get airsIn => 'se emite en';

  @override
  String get selectAll => 'Seleccionar todo';

  @override
  String get best => 'Mejor';

  @override
  String get direct => 'Directo';

  @override
  String get hls => 'HLS';

  @override
  String serverWithHost(int number, String host) {
    return 'Servidor $number · $host';
  }

  @override
  String serverNumber(int number) {
    return 'Servidor $number';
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
      'Esto se ejecuta capítulo a capítulo y puede tardar bastante. Puedes detenerlo desde Descargas.';

  @override
  String queuedChapters(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count chapters',
      one: '1 chapter',
    );
    return 'En cola $_temp0';
  }

  @override
  String seasonNumber(int number) {
    return 'Temporada $number';
  }

  @override
  String get listView => 'Vista de la lista';

  @override
  String get gridView => 'Vista de cuadrícula';

  @override
  String get refreshingChapters => 'Capítulos refrescantes…';

  @override
  String get refreshingEpisodes => 'Episodios refrescantes…';

  @override
  String chapterLabel(int number) {
    return 'Capítulo $number';
  }

  @override
  String get continueBadge => 'Continuar';

  @override
  String get fillerBadge => 'Relleno';

  @override
  String get downloadUnsupported => 'Descarga no compatible';

  @override
  String get retryDownload => 'Reintentar la descarga';

  @override
  String get downloadEpisode => 'Descargar episodio';

  @override
  String get pauseDownload => 'Pausar descarga';

  @override
  String fromEpisode(int episode) {
    return 'Desde E$episode';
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
    return 'Buscar: $query';
  }

  @override
  String decoderColon(String label) {
    return 'Decodificador · $label';
  }

  @override
  String get megaSkipDuration => 'Duración de MegaSkip';

  @override
  String get settingsTooltip => 'Ajustes';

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
  String get sourceTimedOut => 'Tiempo de espera agotado';

  @override
  String get blockedByTheSite => 'Bloqueado por el sitio';

  @override
  String get sourceCouldntBeReached => 'No se pudo contactar';

  @override
  String get thatSourceCouldNotBeReached =>
      'No se pudo contactar con esa fuente.';

  @override
  String get noSourceCouldBeReached =>
      'No se pudo contactar con ninguna fuente.';

  @override
  String andNMore(int count) {
    return 'y $count más';
  }

  @override
  String get tryClearingYourFiltersOrSearchDifferentTitle =>
      'Intenta borrar los filtros o buscar un título diferente.';

  @override
  String noModeSourcesYet(String mode) {
    return 'Aún no hay $mode fuentes';
  }

  @override
  String get browseRepositories => 'Explorar repositorios';

  @override
  String filteredSource(String source) {
    return 'Filtrado · $source';
  }

  @override
  String get turnAllOn => 'Enciende todo';

  @override
  String get sortUpper => 'Clasificar';

  @override
  String get typeUpper => 'Tipo';

  @override
  String get audioUpper => 'Audio';

  @override
  String get genreUpper => 'Género';

  @override
  String get searchGroupMyLibrary => 'Mi biblioteca';

  @override
  String get searchGroupOffline => 'Sin conexión';

  @override
  String get genreMatchAny => 'Cualquiera de estos';

  @override
  String get genreMatchAll => 'Todos estos';

  @override
  String get filterPresets => 'Preajustes';

  @override
  String get saveFilterPreset => 'Guardar preajuste';

  @override
  String get presetName => 'Nombre del preajuste';

  @override
  String get movieLabel => 'Película';

  @override
  String get speakTheTitle => 'Di el título';

  @override
  String get signedIn => 'Iniciado sesión';

  @override
  String get syncYourListNav => 'Sincroniza tu lista';

  @override
  String get sourceNavLabel => 'Fuente';

  @override
  String get activeSourceHint => 'Actual';

  @override
  String clearKindHistoryTitle(String kind) {
    return '¿Borrar el historial $kind ?';
  }

  @override
  String clearKindHistoryBody(String noun, String kind) {
    return 'Esto elimina todos los $noun de tu $kind historial. Tu otro historial, lista y descargas permanecen intactos.';
  }

  @override
  String get showsYouWatchWillAppearHere =>
      'Los programas que veas aparecerán aquí para que puedas retomarlos donde los dejaste.';

  @override
  String get mangaYouReadWillAppearHere =>
      'Los mangas que leas aparecerán aquí para que puedas continuar donde lo dejaste.';

  @override
  String get novelsYouReadWillAppearHere =>
      'Las novelas que leas aparecerán aquí para que puedas retomar la lectura donde la dejaste.';

  @override
  String episodeWatchedPct(int number, int percent) {
    return 'Episodio $number · $percent% visto';
  }

  @override
  String percentWatched(int percent) {
    return '$percent% visto';
  }

  @override
  String addSourceFromProvidersHint(String content) {
    return 'Agregue una fuente desde Proveedores y su $content aparecerá aquí.';
  }

  @override
  String continueDotEpisode(int episode) {
    return 'Continuar · E$episode';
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
  String get logOutQuestion => '¿Finalizar la sesión?';

  @override
  String get contentShows => 'Espectáculos';

  @override
  String get contentManga => 'manga';

  @override
  String get contentNovels => 'novelas';

  @override
  String get historyKindWatch => 'Mirar';

  @override
  String get historyKindManga => 'manga';

  @override
  String get historyKindNovel => 'novedoso';

  @override
  String get historyNounShow => 'Espectáculo';

  @override
  String get historyNounMangaItem => 'manga';

  @override
  String get historyNounNovelItem => 'novedoso';

  @override
  String get qualityAndAudio => 'Calidad y audio';

  @override
  String get sectionPlayer => 'Jugador';

  @override
  String get sectionGestures => 'Gestos';

  @override
  String get sectionCache => 'Caché';

  @override
  String get gestures => 'Gestos';

  @override
  String get cache => 'Caché';

  @override
  String get social => 'Social';

  @override
  String get appSection => 'Aplicación';

  @override
  String get team => 'Equipo';

  @override
  String get communityContributors => 'Colaboradores de la comunidad';

  @override
  String get accentColour => 'Color de acento';

  @override
  String get display => 'Mostrar';

  @override
  String get appIcon => 'Icono de la aplicación';

  @override
  String get splashStyle => 'Splash';

  @override
  String get splashStyleBlurb => 'What plays while the app starts up.';

  @override
  String get currentLocation => 'Ubicación actual';

  @override
  String get availableDrives => 'Unidades disponibles';

  @override
  String get dataSection => 'Datos';

  @override
  String get modeLabel => 'Modo';

  @override
  String get tapAZoneToChangeIt => 'Toca una zona para cambiarla';

  @override
  String get supportTitle => 'Apoyo';

  @override
  String enjoyingApp(String appName) {
    return '¿Disfrutando de $appName?';
  }

  @override
  String donateBlurb(String appName) {
    return '$appName es gratis y sin anuncios. Si se ha ganado un lugar en tu pantalla de inicio, una pequeña propina ayuda a que siga creciendo: nuevas funciones, correcciones y actualizaciones más rápidas. ¡Cada contribución es bienvenida! ¡Gracias! ♥';
  }

  @override
  String get upiIdCopied => 'ID de UPI copiado';

  @override
  String get upiIndia => 'UPI · India';

  @override
  String get askBeforeJumpingSubtitle =>
      'Al abrir algo distinto a donde lo dejaste, te ofrece la opción de mirar sin perder tu progreso.';

  @override
  String get autoTrackSubtitle =>
      'Actualiza AniList, MyAnimeList y Simkl mientras ves contenido. Off aún te permite hacer un seguimiento manual de un título.';

  @override
  String get closeConfirmationAsk =>
      'Pregunta antes de abandonar el reproductor.';

  @override
  String get closeConfirmationDirect => 'Salga inmediatamente';

  @override
  String get closeConfirmationDoubleBack => 'Pulsa atrás dos veces para salir.';

  @override
  String get autoSkipFillerSubtitle =>
      'Salta el relleno al pasar al siguiente episodio (solo en el anime).';

  @override
  String get playTrailersInHDSubtitle =>
      'Hasta 1080p cuando esté disponible; si no, vuelve a la resolución estándar. Consume más datos.';

  @override
  String get nativeTvPlayerSubtitle =>
      'Recomendado. Desactívalo solo si prefieres el reproductor antiguo.';

  @override
  String get softwareAudioSubtitle =>
      'Actívalo solo si el audio Dolby/DTS no está presente; puede ser inestable en algunos televisores.';

  @override
  String get playerInfoOff => 'APAGADO';

  @override
  String playerInfoFieldsCount(int count) {
    return '$count campos (botón ⓘ)';
  }

  @override
  String downloadingPercent(int percent) {
    return 'Descargando… $percent%';
  }

  @override
  String get tapToDownloadShaders =>
      'Toca para descargar sombreadores (~0,8 MB)';

  @override
  String get noOtherVideoAppsFound =>
      'No se encontraron otras aplicaciones de vídeo. Instala MX Player, VLC, mpv, Just Player o Next Player.';

  @override
  String get externalApp => 'Aplicación externa';

  @override
  String get noSubsResumeSuffix => '· sin subtítulos/currículum';

  @override
  String get pickWhatShowsOverVideo =>
      'Elige qué se muestra sobre el vídeo (aparece con los controles). Como las \"Estadísticas para nerds\" de YouTube.';

  @override
  String get styledSubtitlesLibassSubtitlePlayback =>
      'Estilo auténtico: fuentes, posiciones, karaoke, letreros. Ideal para anime. Se aplica a partir del próximo episodio.';

  @override
  String get subtitleStyleSubtitle =>
      'Fuente, color, contorno, opacidad, tamaño, posición — con vista previa en directo';

  @override
  String get keySavedOnlineSearchEnabled =>
      'Clave guardada: búsqueda en línea habilitada';

  @override
  String get incognitoModeBlurb =>
      'Mientras está activado, las búsquedas, el historial de visualización, el registro de actividad del rastreador y la presencia en Discord se pausan; no se registra nada hasta que lo desactives.';

  @override
  String get enableNsfwSourcesBody =>
      'Esto muestra las fuentes marcadas como para mayores de 18 años en la lista de fuentes y en el selector. Actívalo solo si quieres contenido para adultos.';

  @override
  String get showNsfwAniyomiSourcesBody =>
      'Esto muestra las extensiones de Aniyomi marcadas como para mayores de 18 años en la lista de fuentes y en el selector. Actívalo solo si deseas contenido para adultos.';

  @override
  String get sourcesMarked18Hidden =>
      'Las fuentes marcadas como para mayores de 18 años permanecen ocultas en la lista de fuentes y en el selector, a menos que esta opción esté activada.';

  @override
  String get syncProgressAsYouWatch => 'Sincroniza el progreso mientras miras.';

  @override
  String get connectionsBlurb =>
      'Sincroniza el progreso de visualización y el estado de las listas con tus cuentas. El anime se sincroniza con las tres; las películas y series se sincronizan con Simkl.';

  @override
  String get connectDiscord => 'Conéctate a Discord';

  @override
  String get signInSoYourStatusCanShow =>
      'Inicia sesión para que tu estado aparezca en tu perfil.';

  @override
  String get disconnectDiscordBody =>
      'Rich Presence se desactiva y tu token se elimina de este dispositivo. Tu cuenta de Discord no se modifica; puedes volver a conectarte cuando quieras.';

  @override
  String get discordPresenceBlurb =>
      'Muestra \"Viendo <title> • Episodio N\" (y lo que estás viendo) en tu perfil de Discord mientras la aplicación está abierta. Usa tu contraseña de Discord, que se guarda solo en este dispositivo. Puedes desactivarlo cuando quieras.';

  @override
  String get github => 'GitHub';

  @override
  String get telegram => 'Telegrama';

  @override
  String get accentColourBlurb =>
      'El color de resaltado utilizado en botones, chips, progreso y elementos seleccionados.';

  @override
  String get appIconBlurb =>
      'El icono en tu pantalla de inicio. Hutatsu se cierra cuando lo cambias: Android tiene que cambiar la entrada del lanzador.';

  @override
  String useTheIcon(String label) {
    return '¿Usar el icono $label ?';
  }

  @override
  String get useTheIconBody =>
      'Hutatsu se cerrará para que Android pueda aplicar el nuevo icono. Vuelve a abrirlo desde la pantalla de inicio.\n\nSi tienes Hutatsu en una carpeta o en el dock, es posible que tengas que añadirlo de nuevo.';

  @override
  String get animRise => 'Elevar  ';

  @override
  String get animRiseDesc => 'Levanta y se desvanece';

  @override
  String get animFade => 'Desteñir';

  @override
  String get animFadeDesc => 'Aparece gradualmente, sin movimiento.';

  @override
  String get animZoom => 'Zoom';

  @override
  String get animZoomDesc => 'Aumenta de tamaño a medida que aparece';

  @override
  String get usedInVerticalMode =>
      'Se utiliza en modo vertical, donde el capítulo es una tira continua.';

  @override
  String get usedWhenPagesTurn =>
      'Se utiliza cuando las páginas se pasan de izquierda a derecha. En el modo de derecha a izquierda, las dos zonas de paginación se intercambian.';

  @override
  String get openPullRequestOnGitHub =>
      'Abre una solicitud de extracción en GitHub y tu nombre aparecerá aquí automáticamente.';

  @override
  String get onThisDevice => 'En este dispositivo';

  @override
  String get newDownloadsSaveHere =>
      'Las nuevas descargas se guardan aquí. Las descargas que ya han finalizado permanecen donde estaban.';

  @override
  String get torrentsOffWifiBlurb =>
      'Desactivado = los torrents solo funcionan con Wi-Fi (ahorra datos móviles). Transmitir un torrent consume muchos datos.';

  @override
  String get everyControlIsOnABar => 'Todos los controles están en una barra.';

  @override
  String get nothingHereMoveControl =>
      'Aquí no hay nada; mueva un control con Mover.';

  @override
  String get playerControlsHelp =>
      'Arrastra para reordenar dentro de una barra. Usa la función Mover para enviar un control a otra ubicación. Los controles ocultos siguen estando disponibles en el menú ⋮ Más dentro del reproductor.\n\nAtrás, Bloquear y Configuración están fijos en la barra superior, y el título del programa comparte esa fila; cuanto más elementos añadas, menos espacio tendrá el título.';

  @override
  String topBarFull(String label) {
    return '$label (completo)';
  }

  @override
  String get apiKeyLabel => 'Clave API';

  @override
  String secondsShort(int count) {
    return '${count}s';
  }

  @override
  String get gotIt => 'Entiendo';

  @override
  String signInToAction(String action) {
    return 'Iniciar sesión en $action';
  }

  @override
  String get cloudBackupFailed =>
      'La copia de seguridad en la nube falló. Comprueba que estás conectado a internet; si sigue fallando, es posible que el servicio de copia de seguridad en la nube aún no esté configurado.';

  @override
  String restoreFailed(String error) {
    return 'Error al restaurar: $error';
  }

  @override
  String get noBackupFilesOnDevice =>
      'No se encontraron archivos de copia de seguridad en este dispositivo. Primero, guarda uno o usa la opción \"Restaurar desde la nube\".';

  @override
  String get backupScreenBlurb =>
      'Guarda tus fuentes, listas y ajustes en un archivo de tu dispositivo o en tu cuenta de Hutatsu. Al restaurar, solo se añaden los elementos; nunca se borra lo que ya tienes.';

  @override
  String get includeInTheBackup => 'Incluir en la copia de seguridad';

  @override
  String get sourcesAndRepos => 'Fuentes y repositorios';

  @override
  String get installedSourcesAndRepoLinks =>
      'Fuentes instaladas y sus enlaces de repositorio';

  @override
  String get libraryBundle => 'Biblioteca';

  @override
  String get myListAndContinueWatching => 'Mi lista y seguir viendo';

  @override
  String get appSettingsBundle => 'Ajustes de Aplicacion';

  @override
  String get notificationsBundle => 'Notifications';

  @override
  String get subscribedShowsAndNotifications =>
      'Subscribed shows and your notifications list';

  @override
  String get playerSubtitlesQualityPreferences =>
      'Reproductor, subtítulos, calidad y preferencias';

  @override
  String lastCloudBackup(String when) {
    return 'Última copia de seguridad en la nube: $when';
  }

  @override
  String get never => 'Nunca';

  @override
  String restoredColon(String names) {
    return 'Restaurado: $names.';
  }

  @override
  String couldnTReinstall(String failures) {
    return 'No se pudo reinstalar:\n$failures';
  }

  @override
  String onLatestVersion(String versionSuffix) {
    return 'Estás en la última versión$versionSuffix.';
  }

  @override
  String get joinBetaUpdatesBody =>
      'Recibirás versiones preliminares con antelación. Pueden ser inestables; si alguna falla, simplemente desactiva esta opción y volverás a la versión estable en la próxima actualización. Puedes darte de baja cuando quieras.';

  @override
  String get betaUpdateAvailable => 'Actualización beta disponible';

  @override
  String get updateAvailable => 'Actualización disponible';

  @override
  String get startingInstaller => 'Iniciando el instalador…';

  @override
  String get couldnTOpenInstaller =>
      'No se pudo abrir el instalador. Habilita la opción \"Instalar aplicaciones desconocidas\" para Hutatsu en la configuración del sistema y vuelve a intentarlo.';

  @override
  String get downloadFailedCheckConnection =>
      'La descarga ha fallado; comprueba tu conexión e inténtalo de nuevo.';

  @override
  String get libraryIsntSavedReconnect =>
      'Tu biblioteca aún no se ha guardado en la nube, así que cerrar sesión la eliminará de este dispositivo. ¿Quieres volver a conectarte para hacer una copia de seguridad primero?';

  @override
  String sessionExpiredEnterPassword(String account) {
    return 'Tu sesión ha caducado. Introduce tu contraseña para volver a conectarte $account y sincronizar tu biblioteca.';
  }

  @override
  String get yourAccount => 'Su cuenta';

  @override
  String get reconnecting => 'Reconectando...';

  @override
  String get wrongPassword => 'Contraseña incorrecta';

  @override
  String trackersSynced(String list) {
    return 'Rastreadores sincronizados: $list';
  }

  @override
  String signInOnDevice(String device) {
    return 'Iniciar sesión en $device?';
  }

  @override
  String get thisTV => 'este televisor';

  @override
  String get announcements => 'Anuncios';

  @override
  String get subscribedShows => 'Programas suscritos';

  @override
  String get noNotificationsYet =>
      'Aún no hay notificaciones.\n\nToca la campana en el programa para recibir una alerta cuando se publique un nuevo episodio.';

  @override
  String get hostBadge => 'Anfitrión';

  @override
  String controlGivenTo(String name) {
    return 'Control otorgado a $name';
  }

  @override
  String get youReTheHost => 'Eres el anfitrión';

  @override
  String couldnTCreateParty(String error) {
    return 'No se pudo crear el grupo: $error';
  }

  @override
  String get series => 'Serie';

  @override
  String get movie => 'Película';

  @override
  String epWithTime(String episode, String time) {
    return 'Ep $episode · $time';
  }

  @override
  String chooseChapterSemantic(String title, String subtitle) {
    return '$title, $subtitle. Elija capítulo';
  }

  @override
  String chapterProgress(int current, int total) {
    return 'Capítulo $current / $total';
  }

  @override
  String chapterNumber(int number) {
    return 'Capítulo $number';
  }

  @override
  String activeSourceColon(String name) {
    return 'Fuente activa: $name';
  }

  @override
  String settingsSemantic(String name) {
    return '$name, configuración';
  }

  @override
  String get enterTheCodeShownOnTV =>
      'Introduce el código que aparece en tu televisor.';

  @override
  String get codeNotFoundExpired =>
      'No se encontró ese código; es posible que haya caducado.';

  @override
  String get alsoSendTrackers =>
      'Envía también tus rastreadores (AniList, MyAnimeList, Simkl)';

  @override
  String get scrollRowsOrSearch =>
      'Desplázate por las filas en la página de inicio o pulsa Buscar en la parte inferior.';

  @override
  String get openTitleAndPlay =>
      'Abre un título y pulsa Reproducir. Si se trata de una serie, elige primero un episodio.';

  @override
  String get switchSourceAtTop =>
      'Pulsa el nombre de la fuente en la parte superior y cambia a otra fuente.';

  @override
  String get tapDownloadForOffline =>
      'En un título, pulsa Descargar; podrás verlo más tarde en la sección Descargas.';

  @override
  String get faqSourceNotWorkingQ => '¿Alguna fuente no funciona?';

  @override
  String get faqSourceNotWorkingA =>
      'Las fuentes aparecen y desaparecen. Cambia la fuente desde la parte superior o consulta Configuración → Estado de la fuente.';

  @override
  String get faqSubOrDubQ => '¿Subtitulado o doblado?';

  @override
  String get faqSubOrDubA =>
      'Usa el interruptor Sub/Dub en un título de anime.';

  @override
  String get faqDownloadsQ => '¿Dónde están mis descargas?';

  @override
  String get faqDownloadsA =>
      'Ajustes → Descargas: míralas sin conexión cuando quieras.';

  @override
  String get resetPasswordBody =>
      'Introduce el correo electrónico de tu cuenta y te enviaremos un enlace para establecer una nueva contraseña.';

  @override
  String get couldnTSignIn => 'No se pudo iniciar sesión';

  @override
  String get aniyomi => 'Aniyomi';

  @override
  String get mihon => 'Mihón';

  @override
  String get tsundoku => 'Tsundoku';

  @override
  String get ireader => 'IReader';

  @override
  String get lnreader => 'Lector de LN';

  @override
  String get cloudStream => 'Flujo de nube';

  @override
  String installedCount(int count) {
    return '$count instalado';
  }

  @override
  String installedName(String name) {
    return 'Instalado $name';
  }

  @override
  String uninstalledName(String name) {
    return 'Desinstalado $name';
  }

  @override
  String removedName(String name) {
    return 'Eliminado $name';
  }

  @override
  String updatedName(String name) {
    return 'Actualizado $name';
  }

  @override
  String installFailed(String error) {
    return 'Error de instalación: $error';
  }

  @override
  String uninstallFailed(String error) {
    return 'Error al desinstalar: $error';
  }

  @override
  String removeFailed(String error) {
    return 'Error al eliminar: $error';
  }

  @override
  String updateFailed(String error) {
    return 'Error al actualizar: $error';
  }

  @override
  String checkFailed(String error) {
    return 'Error en la comprobación: $error';
  }

  @override
  String failedToAddRepo(String error) {
    return 'Error al agregar el repositorio: $error';
  }

  @override
  String uninstallNameQuestion(String name) {
    return 'Desinstalar $name?';
  }

  @override
  String removeNameQuestion(String name) {
    return '¿Eliminar $name?';
  }

  @override
  String updateNameToVersion(String name, String version) {
    return '$name, actualización a v$version';
  }

  @override
  String updateArrowVersion(String version) {
    return 'Actualizar → v$version';
  }

  @override
  String get repoBaseUrl => 'URL base del repositorio';

  @override
  String get repoBaseUrlHint => 'https://.../repo';

  @override
  String get pluginIndexUrl => 'URL del índice del plugin';

  @override
  String get pluginIndexUrlHint => 'https://.../plugins.min.json';

  @override
  String get manifestUrl => 'URL del manifiesto';

  @override
  String get manifestUrlHint => 'https://.../index.json';

  @override
  String get repoUrl => 'URL del repositorio';

  @override
  String get repoUrlHint => 'https://.../repo.json';

  @override
  String get repoUrlOrShortcodeHint => 'Repository URL or shortcode';

  @override
  String get customNameOptional => 'Nombre personalizado (opcional)';

  @override
  String get leaveBlankToUseRepo => 'Déjelo en blanco para usar el repositorio';

  @override
  String get alreadyInstalledSourcesStay =>
      'Las fuentes ya instaladas de este repositorio permanecerán instaladas.';

  @override
  String get alreadyInstalledExtensionsStay =>
      'Las extensiones ya instaladas desde este repositorio permanecerán instaladas.';

  @override
  String updateAllCount(int count) {
    return 'Actualizar todo ($count)';
  }

  @override
  String updatedSourcesCount(int done, String suffix) {
    return 'Fuente actualizada $done $suffix';
  }

  @override
  String get slow => 'Lento';

  @override
  String get noResults => 'No hay resultados';

  @override
  String get timedOut => 'Tiempo de espera agotado';

  @override
  String get blocked => 'Obstruido';

  @override
  String get notUsable => 'No utilizable';

  @override
  String get openThisSource => 'Abre este código fuente';

  @override
  String nameRemovedFromSearch(String name) {
    return '$name eliminado de la búsqueda';
  }

  @override
  String connectLabel(String label) {
    return 'Conectar $label';
  }

  @override
  String scanToLogInWith(String label) {
    return 'Escanea para iniciar sesión con\n$label en tu navegador.';
  }

  @override
  String get anilist => 'Lista de animales';

  @override
  String get myAnimeList => 'Mi lista de anime';

  @override
  String get simkl => 'Simkl';

  @override
  String get code => 'Código';

  @override
  String get signInToBackUpToCloud => 'de vuelta a la nube';

  @override
  String get signInToRestoreFromCloud => 'restaurar desde la nube';

  @override
  String get signInToUseThis => 'usa esto';

  @override
  String get enabled => 'Activado';

  @override
  String get disabled => 'Desactivado';

  @override
  String sourcesCount(int count) {
    return '$count fuentes';
  }

  @override
  String removeRepoSemantic(String name) {
    return '$name, eliminar repositorio';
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
    return '$name, $count fuentes';
  }

  @override
  String repoRefreshSemantic(String name) {
    return '$name, actualizar';
  }

  @override
  String repoUpdateAllSemantic(String name, int count) {
    return '$name, actualizar todo ($count)';
  }

  @override
  String repoRemoveSemantic(String name) {
    return '$name, eliminar';
  }

  @override
  String sourceUpdateSemantic(String name) {
    return '$name, actualización';
  }

  @override
  String sourceUninstallSemantic(String name) {
    return '$name, desinstalar';
  }

  @override
  String sourceInstallSemantic(String name) {
    return '$name, instalar';
  }

  @override
  String sourceSettingsSemantic(String name) {
    return '$name, configuración';
  }

  @override
  String sourceRemoveSemantic(String name) {
    return '$name, eliminar';
  }

  @override
  String sourceEnabledSemantic(String name, String state) {
    return '$name, $state';
  }

  @override
  String titleInstalledCount(String title, int count) {
    return '$title, $count instalados';
  }

  @override
  String titleCheckUpdatesSemantic(String title) {
    return '$title, comprobar actualizaciones';
  }

  @override
  String titleRemoveRepoSemantic(String title) {
    return '$title, eliminar repositorio';
  }

  @override
  String titleApplyUpdatesSemantic(String title, String what) {
    return '$title, aplicar $what';
  }

  @override
  String get oneUpdate => '1 actualización';

  @override
  String nUpdates(int count) {
    return '$count actualizaciones';
  }

  @override
  String percentRead(int percent) {
    return '$percent% leído';
  }

  @override
  String get couldntLoadDownloadOptions =>
      'No se pudieron cargar las opciones de descarga';

  @override
  String selectedEpisodesOfTotal(int selected, int total) {
    return '$selected de $total episodios';
  }

  @override
  String episodeSemantic(int number) {
    return 'Episodio $number';
  }

  @override
  String get textColour => 'Color del texto';

  @override
  String get textOpacity => 'Opacidad del texto';

  @override
  String get outlineStyle => 'Estilo de contorno';

  @override
  String get ownStylingKept =>
      'Los subtítulos con estilo propio lo conservan mientras los subtítulos con estilo estén activados';

  @override
  String get outlineColour => 'Color del contorno';

  @override
  String get outlineWidth => 'Ancho del contorno';

  @override
  String get positionTop => 'Arriba';

  @override
  String get positionBottom => 'Abajo';

  @override
  String get subtitleSize => 'Tamaño';

  @override
  String get colourWhite => 'Blanco';

  @override
  String get colourYellow => 'AMARILLO';

  @override
  String get colourGreen => 'Verde';

  @override
  String get colourRed => 'Rojo';

  @override
  String get colourBlack => 'Negro';

  @override
  String get tapToDownloadFont => 'Toque para descargar';

  @override
  String get subtitleOutlineNone => 'Ninguno';

  @override
  String get subtitleOutlineSoft => 'Sombra suave';

  @override
  String get subtitleOutlineOutline => 'Describir';

  @override
  String get subtitleOutlineBold => 'Contorno en negrita';

  @override
  String get subtitleOutlineShadow => 'Sombra paralela';

  @override
  String get subtitleOutlineGlow => 'Brillo';

  @override
  String noSubtitlesFoundFor(String query) {
    return 'No se encontraron subtítulos para \"$query\".';
  }

  @override
  String searchFailedWithError(String error) {
    return 'La búsqueda falló: $error';
  }

  @override
  String downloadFailedWithError(String error) {
    return 'Error de descarga: $error';
  }

  @override
  String decreaseDelay(String label) {
    return 'Disminuir $label';
  }

  @override
  String increaseDelay(String label) {
    return 'Incremento $label';
  }

  @override
  String alignedDelay(String offset) {
    return 'Alineado $offset';
  }

  @override
  String get subtitleSyncVoiceCaptured =>
      'Voz capturada ✓ — reproduce hasta que aparezca el subtítulo y luego toca «Subtítulos vistos». (Puedes cerrar esta ventana mientras tanto).';

  @override
  String get subtitleSyncTextCaptured =>
      'Subtítulo capturado ✓ — ahora toque Voz escuchada cuando oiga la línea.';

  @override
  String get subtitleSyncHint =>
      'Sincronización automática: pulsa cuando ESCUCHES una frase y luego cuando aparezca su SUBTÍTULO.';

  @override
  String get voiceHeard => 'Se oye una voz';

  @override
  String get subtitleSeen => 'Se ven los subtítulos';

  @override
  String get contrast => 'Contraste';

  @override
  String get saturation => 'Saturación';

  @override
  String get gamma => 'Gama';

  @override
  String get hue => 'Matiz';

  @override
  String get drm => 'DRM';

  @override
  String get sourceFallback => 'Fuente';

  @override
  String get expandAll => 'Expandir todo';

  @override
  String downloadedSummary(int count, String size) {
    return '$count descargado · $size';
  }

  @override
  String ofTotalDownloaded(int done, int total) {
    return '$done de $total';
  }

  @override
  String episodesDownloadedOfTotal(int done, int total) {
    return '$done de $total descargado';
  }

  @override
  String removeAllEpisodesOfShow(int count, String title) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count episodes',
      one: '1 episode',
    );
    return '¿Eliminar todos los $_temp0 de \"$title\" de este dispositivo?';
  }

  @override
  String get mangaChaptersYouDownloadAppearHere =>
      'Los capítulos del manga que descargues aparecerán aquí.';

  @override
  String get parallelDownloadsSubtitle =>
      '¿Cuántos episodios se descargan simultáneamente? Los capítulos siempre se descargan de uno en uno.';

  @override
  String get connectionsPerDownloadSubtitle =>
      'Segmenta las conexiones que usa un episodio y las páginas que se cargan simultáneamente en un capítulo. Cuanto mayor sea el valor, más rápido y más datos se cargarán a la vez.';

  @override
  String get savingToYourFolder => 'Guardando en tu carpeta…';

  @override
  String get notAvailableOfflineYet => 'Aún no está disponible sin conexión.';

  @override
  String get downloadFileGone =>
      'That file is gone — it may have been deleted outside the app';

  @override
  String get downloadQueued => 'Puesto en cola';

  @override
  String get downloadPreparing => 'Preparante…';

  @override
  String get downloadFinalizing => 'Processing…';

  @override
  String downloadPausedProgress(int percent) {
    return 'En pausa · $percent%';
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
  String get downloadCanceled => 'Cancelado';

  @override
  String get downloadFailedStatus => 'Fallido';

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
  String get mangaDownloads => 'Descargas de manga';

  @override
  String get novelDownloads => 'Descargas de novelas';

  @override
  String get downloadingSection => 'Descargando';

  @override
  String stopAllCount(int count) {
    return 'Detener todo ($count)';
  }

  @override
  String clearFailedCount(int count) {
    return 'Error al borrar ($count)';
  }

  @override
  String stopDownloadingBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count queued chapters',
      one: '1 queued chapter',
    );
    return 'Cancelar $_temp0. Los capítulos ya descargados se conservarán.';
  }

  @override
  String clearedFailedCount(int count) {
    return 'Borrado $count fallido';
  }

  @override
  String chapterPagesProgress(int done, int total) {
    return '$done/$total páginas';
  }

  @override
  String showTitleQueued(String title) {
    return '$title · En cola';
  }

  @override
  String showTitleDownloading(String title) {
    return '$title · Descargando…';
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
    return '¿Eliminar todos los $_temp0 de \"$title\" de este dispositivo?';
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
  String get deleteAllEpisodesTooltip => 'Eliminar todos los episodios';

  @override
  String get deleteAllChaptersTooltip => 'Eliminar todos los capítulos';

  @override
  String get cancelDownloadTooltip => 'Cancelar';

  @override
  String get removeDownloadTooltip => 'Eliminar';

  @override
  String get positionLabel => 'Posición';

  @override
  String get relativeTomorrow => 'Mañana';

  @override
  String get scheduleSlotMorning => 'Mañana';

  @override
  String get scheduleSlotAfternoon => 'Tarde';

  @override
  String get scheduleSlotEvening => 'Noche';

  @override
  String get scheduleSlotLateNight => 'Tarde en la noche';

  @override
  String get nothingAiringOnThisDay => 'No hay nada programado para hoy.';

  @override
  String get nothingReleasingOnThisDay =>
      'No hay ningún lanzamiento previsto para hoy.';

  @override
  String get noneOfFollowedAirOnThisDay =>
      'Ninguno de los animes que sigues se emite hoy.';

  @override
  String get scheduleAired => 'Emitido';

  @override
  String get scheduleLive => '● EN DIRECTO';

  @override
  String get scheduleSoon => 'Pronto';

  @override
  String scheduleInHours(int hours) {
    return 'en ${hours}h';
  }

  @override
  String scheduleInDays(int days) {
    return 'en ${days}d';
  }

  @override
  String scheduleCountDot(int count, String noun) {
    return '· $count $noun';
  }

  @override
  String get scheduleNounAiring => 'Ventilación';

  @override
  String get scheduleNounReleasing => 'Liberando';

  @override
  String seriesWithDate(String date) {
    return 'Serie · $date';
  }

  @override
  String movieWithDate(String date) {
    return 'Película · $date';
  }

  @override
  String todayWithDate(String date) {
    return 'Hoy, $date';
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
      'Pega la URL base del repositorio; la aplicación encontrará su archivo de índice automáticamente. También funciona un enlace directo a index.pb o index.json.';

  @override
  String get pasteRepoBaseUrlTsundoku =>
      'Pega la URL base del repo — la app encuentra su archivo índice. Un enlace directo a index.pb o index.json también funciona.';

  @override
  String get pasteRepoBaseUrlIReader =>
      'Pega la URL base del repo: la app encuentra su index.min.json sola. Un enlace directo a index.min.json también funciona.';

  @override
  String get pasteRepoBaseUrlAniyomi =>
      'Pega la URL base del repositorio; la aplicación añade automáticamente \"/index.min.json\".';

  @override
  String get pasteRepoBaseUrlAniyomiTv =>
      'Pega la URL base del repositorio; la aplicación añade automáticamente \"/index.min.json\".';

  @override
  String get pasteRepoIndexJsonUrl =>
      'Pega la URL del archivo index.json del repositorio; se trata del archivo JSON que enumera todas las fuentes del repositorio, no de la URL de un único proveedor .js.';

  @override
  String get pasteRepoIndexJsonUrlShort =>
      'Pega la URL del archivo index.json del repositorio.';

  @override
  String get pasteCloudStreamRepoUrlFull =>
      'Pega la URL de un repositorio de CloudStream; la aplicación cargará todas las fuentes que aparezcan en la lista.';

  @override
  String get youCanAddRepoBackLater =>
      'Puedes volver a añadir el repositorio más tarde.';

  @override
  String get failedToLoad => 'Error al cargar';

  @override
  String failedToLoadError(String error) {
    return 'Error al cargar: $error';
  }

  @override
  String get noSourceLoaded =>
      'No se ha cargado ninguna fuente; es posible que la extensión sea incompatible o que la descarga haya fallado.';

  @override
  String get repoAdded => 'Repositorio añadido.';

  @override
  String repoAddedWithSources(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'sources',
      one: 'source',
    );
    return 'Repositorio añadido — $count $_temp0';
  }

  @override
  String repoAddedWithSourcesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'sources',
      one: 'source',
    );
    return 'Repositorio añadido: $count $_temp0 disponibles. Instala los que quieras.';
  }

  @override
  String get upToDate => 'A hoy';

  @override
  String updatedNSources(int count) {
    return 'Fuente(s) actualizada(s) $count ';
  }

  @override
  String get enterManifestUrl => 'Introduzca una URL de manifiesto.';

  @override
  String get approve => 'APROBAR';

  @override
  String get changePhoto => 'Cambiar foto';

  @override
  String get typingIsAPain => '¿Te resulta molesto escribir?';

  @override
  String get dontHaveAnAccount => '¿No tienes una cuenta?';

  @override
  String get signUp => 'Inscribirse';

  @override
  String get resetLinkSent =>
      'Se ha enviado el enlace de restablecimiento; revise su correo electrónico (y la carpeta de correo no deseado).';

  @override
  String get codeExpired => 'El código ha caducado.';

  @override
  String get somethingWentWrong => 'Algo salió mal';

  @override
  String get pairingCodeTimedOut =>
      'El código de emparejamiento ha caducado. Obtén uno nuevo.';

  @override
  String get couldntStartPairing =>
      'No se pudo iniciar el emparejamiento; compruebe su conexión.';

  @override
  String get approvalFailed => 'La aprobación ha fallado. Inténtalo de nuevo.';

  @override
  String get pickAtLeastOneTracker =>
      'Seleccione al menos un dispositivo de seguimiento conectado.';

  @override
  String get sendFailedTryAgain => 'El envío ha fallado. Inténtalo de nuevo.';

  @override
  String get signUpFailed => 'El registro falló.';

  @override
  String get invalidEmailOrPassword =>
      'Correo electrónico o contraseña no válidos';

  @override
  String get authenticationFailed => 'Error de autenticación';

  @override
  String get couldNotReconnect => 'No se pudo reconectar';

  @override
  String get couldntUpdatePhoto => 'No se pudo actualizar la foto';

  @override
  String welcomeToApp(String appName) {
    return 'Bienvenido a $appName';
  }

  @override
  String onboardingTvSubtitle(String appName) {
    return '$appName incluye fuentes integradas, así que el contenido está listo al instante. Puedes añadir más repositorios cuando quieras desde Ajustes → Proveedores.';
  }

  @override
  String get onboardingBuiltInReady =>
      'Las fuentes integradas están listas para ver, leer y escuchar';

  @override
  String get onboardingAddMoreAnytime =>
      'Añade más repositorios cuando quieras';

  @override
  String get onboardingManageProviders =>
      'Gestiona las fuentes cuando quieras desde Ajustes → Proveedores';

  @override
  String get providersWaitingInSettings =>
      'Añade una fuente ahora o echa un vistazo primero: la opción Proveedores siempre está disponible en Configuración.';

  @override
  String get bufferSizeLow => 'Bajo (32 MB) — poca RAM / TV';

  @override
  String get bufferSizeDefault => 'Predeterminado (128 MB)';

  @override
  String get bufferSizeHigh => 'Alto (512 MB) — más fluido';

  @override
  String get bufferLengthLow => 'Bajo (15 s) — poca RAM / TV';

  @override
  String get bufferLengthDefault => 'Predeterminado (60 s)';

  @override
  String get bufferLengthHigh => 'Alto (120 s) — más suave';

  @override
  String get bufferLengthMax => 'Máx. (300 s) — más largo';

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
    return 'No se encontraron extensiones que coincidan con \"$query\".';
  }

  @override
  String noCloudStreamReposAddedYetTap(String add) {
    return 'Aún no se han añadido repositorios de CloudStream.\n\nPulsa $add para añadir uno.';
  }

  @override
  String noCloudStreamReposAddedYetPress(String add) {
    return 'Aún no se han añadido repositorios de CloudStream.\n\nPulsa $add para añadir uno.';
  }

  @override
  String noProvidersMatchQuery(String query) {
    return 'No hay proveedores que coincidan con \"$query\".';
  }

  @override
  String noInstalledProvidersMatchQuery(String query) {
    return 'No se encontraron proveedores instalados que coincidan con \"$query\".';
  }

  @override
  String noReposAddedYetTap(String add) {
    return 'Aún no se han añadido repositorios.\n\nToca $add para añadir uno.';
  }

  @override
  String noReposAddedYetPress(String add) {
    return 'Aún no se han añadido repositorios.\n\nPulsa $add para añadir uno.';
  }

  @override
  String get showingEveryInstalledProvider =>
      'Mostrando todos los proveedores instalados.';

  @override
  String get showingMangaNovelProviders =>
      'Mostrando proveedores de manga y novelas';

  @override
  String get mangaNovelOnly => 'Solo manga y novela';

  @override
  String get showAllProviders => 'Mostrar todo';

  @override
  String get noMangaNovelProvidersInstalled =>
      'No hay proveedores de manga/novelas instalados.';

  @override
  String alreadyInstalledSourcesFromRepoStay(String name) {
    return 'Las fuentes ya instaladas desde \"$name\" permanecen instaladas.';
  }

  @override
  String get pluginIndexPasteHelp =>
      'Pegue la URL de un índice de complementos: una matriz JSON de entradas de complementos (id, nombre, sitio, idioma, versión, URL, URL del icono).';

  @override
  String get loadingTrailer => 'Cargando remolque…';

  @override
  String get trailerUnavailable => 'Tráiler no disponible';

  @override
  String get decoderHardwareRecommended => 'Hardware+ (recomendado)';

  @override
  String get decoderHardwareFaster => 'Hardware (más rápido)';

  @override
  String get decoderSoftwareCompatible => 'Software (más compatible)';

  @override
  String get decoderAuto => 'Auto';

  @override
  String get rendererAutoRecommended => 'Automático (recomendado)';

  @override
  String get rendererGpuStandard => 'GPU: renderizador estándar';

  @override
  String get rendererGpuNextExperimental => 'GPU Next: Vulkan, experimental';

  @override
  String get rendererMediacodecEmbed =>
      'MediaCodec Embed: corrige el vídeo en negro.';

  @override
  String get shaderStyleSharpenClean => 'Enfocar: fuentes limpias de 1080p';

  @override
  String get shaderStyleDeblurSoft => 'Desenfoque: fuentes borrosas/suaves';

  @override
  String get shaderStyleDenoiseGrainy =>
      'Reducción de ruido: granulado/comprimido';

  @override
  String get shaderTierMidLight => 'GPU de gama media: ligera y fluida.';

  @override
  String get shaderTierHighHeavy => 'GPU de gama alta: más pesada, más nítida';

  @override
  String get closeConfirmDoubleBackLabel =>
      'Retroceda dos veces: pulse atrás dos veces para salir.';

  @override
  String get closeConfirmAskLabel =>
      'Confirmación de cierre: pregunte antes de irse.';

  @override
  String get closeConfirmExitImmediatelyLabel =>
      'Cierre directo: salida inmediata';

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
  String get danmakuComments => 'Comentarios danmaku';

  @override
  String get danmakuCommentsSubtitle =>
      'Comentarios que se desplazan sobre el video. Desactivado por defecto; nunca se muestra en perfiles infantiles ni en modo incógnito.';

  @override
  String get danmakuCommentsUnavailableSubtitle =>
      'No disponible en perfiles infantiles, en modo incógnito o antes de que se cargue tu perfil.';

  @override
  String get danmakuNoSourceSubtitle =>
      'Aún no hay una fuente de comentarios disponible, así que danmaku no se puede activar.';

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
  String get bufferSectionPrefetch => 'Precarga de enlaces y caché previa';

  @override
  String get cacheNextEpisodeEarly => 'Cache next episode early';

  @override
  String get cacheNextEpisodeEarlyDescription =>
      'Get the next episode ready near the end of this one so it starts faster. Uses a little data.';

  @override
  String nextUpHeader(int seconds) {
    return 'A CONTINUACIÓN · ${seconds}s';
  }

  @override
  String nextUpEpisodePrefix(String number) {
    return 'Ep $number';
  }

  @override
  String get nextEpisodeCountdown => 'Cuenta regresiva del siguiente episodio';

  @override
  String get showNextEpisodePopup => 'Mostrar aviso de siguiente episodio';

  @override
  String get showNextEpisodePopupDescription =>
      'Show a countdown card near the end of an episode, before the next one starts. Needs autoplay next.';

  @override
  String remainingMinutesLeft(int minutes) {
    return 'quedan ${minutes}m';
  }

  @override
  String remainingHoursMinutesLeft(int hours, int minutes) {
    return 'quedan ${hours}h ${minutes}m';
  }

  @override
  String remainingHoursLeft(int hours) {
    return 'quedan ${hours}h';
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
  String get suggestedRepositories => 'Repositorios sugeridos';

  @override
  String get suggestedRepoAlreadyAdded => 'Añadido';

  @override
  String get suggestedRepoContainsNsfw => 'Contiene 18+';

  @override
  String get suggestedRepoNsfwUnmarked => '18+ sin marcar';

  @override
  String get suggestedKindStreaming => 'Streaming';

  @override
  String get suggestedKindManga => 'Manga';

  @override
  String get suggestedKindNovel => 'Novela';

  @override
  String get suggestedGroupIndonesia => 'Indonesio';

  @override
  String get suggestedGroupArabic => 'Árabe';

  @override
  String get suggestedGroupFrench => 'Francés';

  @override
  String get suggestedGroupItalian => 'Italiano';

  @override
  String get suggestedGroupGerman => 'Alemán';

  @override
  String get suggestedGroupUkrainian => 'Ucraniano';

  @override
  String get suggestedGroupTurkish => 'Turco';

  @override
  String get suggestedGroupPortuguese => 'Portugués';

  @override
  String get suggestedGroupSpanish => 'Español';

  @override
  String get suggestedGroupHindi => 'Hindi';

  @override
  String get suggestedGroupBengali => 'Bengalí';

  @override
  String get suggestedGroupNordic => 'Nórdico';

  @override
  String get suggestedGroupGeneral => 'General';

  @override
  String get suggestedGroupSpecial => 'Especial';

  @override
  String get suggestedAddons => 'Complementos sugeridos';

  @override
  String get suggestedStremioFunctionCatalog => 'Catálogos';

  @override
  String get suggestedStremioFunctionStream => 'Transmisiones';

  @override
  String get suggestedStremioFunctionSubtitles => 'Subtítulos';

  @override
  String get suggestedStremioFunctionMeta => 'Metadatos';

  @override
  String get suggestedStremioConfigurable => 'Configurable';

  @override
  String get suggestedStremioFreemium => 'Freemium';

  @override
  String get suggestedStremioPrivacyNote =>
      'Los complementos ven tus solicitudes y tu dirección IP. Instala solo complementos de confianza.';

  @override
  String get suggestedGroupVietnamese => 'Vietnamita';

  @override
  String get suggestedRepoCheckAvailability => 'Comprobar disponibilidad';

  @override
  String get suggestedRepoChecking => 'Comprobando…';

  @override
  String get suggestedRepoAvailable => 'Disponible';

  @override
  String get suggestedRepoUnavailable => 'No disponible';

  @override
  String get suggestedRepoAvailabilityUnknown => 'Disponibilidad desconocida';

  @override
  String get communityExtensionsTitle => 'Extensiones de la comunidad';

  @override
  String get communityExtensionsUnverifiedNotice =>
      'Sin verificar: Hutatsu no comprueba las extensiones de la comunidad y nunca se instalan automáticamente. Descarga e instala solo las que elijas, una por una.';

  @override
  String get communityExtensionUnverified => 'No verificada';

  @override
  String get communityExtensionDownloadInstall => 'Descargar e instalar';

  @override
  String communityExtensionConfirmTitle(String name) {
    return '¿Instalar $name?';
  }

  @override
  String get communityExtensionConfirmBody =>
      'Esta extensión de la comunidad no está verificada. Hutatsu solo comprobó el hash de su paquete, la consistencia de firma y un análisis básico. Continúa solo si confías en su repositorio de origen.';

  @override
  String get communityCatalogFailed =>
      'No se pudo cargar el catálogo de la comunidad.';

  @override
  String get communityCatalogEmpty =>
      'No hay extensiones de la comunidad para mostrar.';

  @override
  String get communityCatalogHidden =>
      'Las extensiones de la comunidad no están disponibles para este perfil.';

  @override
  String communityQuarantinedCount(int count) {
    return '$count en cuarentena tras el análisis básico';
  }

  @override
  String communityHiddenNsfwCount(int count) {
    return '$count ocultas por el filtro 18+';
  }

  @override
  String get communityBlockScanPending => 'Esperando el análisis básico';

  @override
  String get communityBlockSignerChanged =>
      'La clave de firma cambió — instalación bloqueada';

  @override
  String get communityBlockSignerUnchecked =>
      'Consistencia de firma aún no comprobada';

  @override
  String get communityBlockHashMissing =>
      'Falta el hash del paquete — instalación bloqueada';

  @override
  String get communityBlockInstallerUnavailable =>
      'El instalador aún no está disponible';

  @override
  String get communityBlockNsfw => 'Oculto por el filtro 18+';

  @override
  String get communityScanPassed => 'Análisis básico superado';

  @override
  String get communityHashPresent => 'Hash indicado';

  @override
  String get communitySignerConsistent => 'Firma consistente';

  @override
  String get nuvioPlugins => 'Plugins de Nuvio';

  @override
  String get nuvioAddRepository => 'Añadir repositorio';

  @override
  String get nuvioRepositoryUrl => 'URL del manifiesto del repositorio';

  @override
  String get nuvioPrivacyNote =>
      'Los scrapers de Nuvio son código de terceros. Solo se ejecutan cuando los activas, ven los títulos que reproduces y pueden contactar con sus propios servidores. Activa solo scrapers de confianza.';

  @override
  String get nuvioScrapersEnabled => 'Activar scrapers de Nuvio';

  @override
  String get nuvioNoRepositories =>
      'Aún no hay repositorios. Añade uno para empezar.';

  @override
  String get nuvioRepositoryAdded => 'Repositorio añadido';

  @override
  String get nuvioRepositoryRemoved => 'Repositorio eliminado';

  @override
  String get nuvioRepositoryRefreshed => 'Repositorio actualizado';

  @override
  String get nuvioDisabledByRepository => 'Desactivado por el repositorio';

  @override
  String get nuvioLimited => 'Limitado';

  @override
  String get nuvioOwnSettingsUnsupported =>
      'Ajustes propios aún no compatibles';

  @override
  String get nuvioRequestFailed => 'La solicitud de Nuvio falló';

  @override
  String get nuvioInstallInvalidUrl =>
      'Introduce una URL de manifiesto https pública.';

  @override
  String get nuvioInstallNoUsableScrapers =>
      'Ese manifiesto no enumera scrapers utilizables.';

  @override
  String get nuvioInstallScraperDisabled =>
      'Este scraper está desactivado por su repositorio.';

  @override
  String get nuvioInstallNotManifest =>
      'Esa URL no devolvió un manifiesto de plugin de Nuvio.';

  @override
  String get nuvioInstallNotRepositoryManifest =>
      'Esa URL no es un manifiesto de repositorio de plugins de Nuvio.';

  @override
  String get nuvioInstallStremioManifest =>
      'Esa URL no es un manifiesto de repositorio de plugins de Nuvio. Los manifiestos de complementos estilo Stremio pertenecen a los complementos de Stremio.';

  @override
  String get nuvioInstallOnlyPublicHttps =>
      'Solo se pueden añadir URL https públicas.';

  @override
  String get nuvioInstallRateLimited =>
      'El host está limitando las solicitudes. Inténtalo más tarde.';

  @override
  String get nuvioInstallTimedOut => 'La solicitud agotó el tiempo de espera.';

  @override
  String get nuvioInstallFileTooLarge => 'Ese archivo es demasiado grande.';

  @override
  String nuvioInstallHttpStatus(int status) {
    return 'El host respondió HTTP $status.';
  }

  @override
  String get nuvioInstallRequestFailed => 'La solicitud falló.';

  @override
  String get nuvioInstallTooManyRedirects => 'Demasiadas redirecciones.';

  @override
  String get hayaseInstallNotIndex =>
      'Esa URL no devolvió un índice de extensiones Hayase.';

  @override
  String get hayaseInstallInvalidUrl =>
      'Introduce una URL pública https de índice Hayase.';

  @override
  String hayaseInstallNoSupportedFiltered(int count) {
    return 'Ese índice no lista extensiones compatibles ($count filtradas: solo se admiten extensiones torrent; NZB, subtítulos y WebSeed no).';
  }

  @override
  String get hayaseInstallNoSupported =>
      'Ese índice no lista extensiones compatibles.';

  @override
  String get hayaseInstallRefreshKept =>
      'Ese índice no se pudo actualizar; se conservó la copia instalada.';

  @override
  String get hayaseInstallRepositoryRemoved => 'Este repositorio se eliminó.';

  @override
  String get hayaseInstallExtensionGone =>
      'Esta extensión ya no está en el repositorio.';

  @override
  String get hayaseInstallFlaggedToggleOff =>
      'Esta extensión está marcada 18+ y el interruptor de fuentes 18+ está apagado.';

  @override
  String get hayaseInstallCodeTooLarge =>
      'El código de la extensión es demasiado grande.';

  @override
  String get hayaseInstallNoSourceExport =>
      'Esta extensión no exporta una fuente Hayase.';

  @override
  String get hayaseInstallOnlyPublicHttps =>
      'Solo se pueden añadir URL https públicas.';

  @override
  String get hayaseInstallRateLimited =>
      'El host está limitando las solicitudes. Inténtalo más tarde.';

  @override
  String get hayaseInstallTimedOut => 'La solicitud agotó el tiempo de espera.';

  @override
  String get hayaseInstallFileTooLarge => 'Ese archivo es demasiado grande.';

  @override
  String hayaseInstallHttpStatus(int status) {
    return 'El host respondió HTTP $status.';
  }

  @override
  String get hayaseInstallRequestFailed => 'La solicitud falló.';

  @override
  String get hayaseInstallTooManyRedirects => 'Demasiadas redirecciones.';

  @override
  String get seanimeInstallInvalidUrl =>
      'Ingresa una URL https pública de un mercado o manifiesto.';

  @override
  String get seanimeInstallNotMarketplace =>
      'Esa URL no devolvió un mercado de Seanime.';

  @override
  String seanimeInstallNoSupportedFiltered(int count) {
    return 'Ese mercado no lista extensiones compatibles ($count filtradas: solo se admiten proveedores de transmisión en línea y manga).';
  }

  @override
  String get seanimeInstallNoSupported =>
      'Ese mercado no lista extensiones compatibles.';

  @override
  String get seanimeInstallNotManifest =>
      'Esa URL no devolvió un manifiesto de extensión de Seanime.';

  @override
  String get seanimeInstallManifestRefreshKept =>
      'Ese manifiesto no se pudo actualizar; se conservó la copia instalada.';

  @override
  String get seanimeInstallMarketplaceRefreshKept =>
      'Ese mercado no se pudo actualizar; se conservó la copia instalada.';

  @override
  String get seanimeInstallRepositoryRemoved => 'Este repositorio se eliminó.';

  @override
  String get seanimeInstallExtensionGone =>
      'Esta extensión ya no está en el repositorio.';

  @override
  String seanimeInstallUnsupportedLanguage(String detail) {
    return 'Idioma de extensión no compatible: $detail.';
  }

  @override
  String get seanimeInstallFlaggedToggleOff =>
      'Esta extensión está marcada 18+ y el interruptor de fuentes 18+ está apagado.';

  @override
  String get seanimeInstallManifestNotJson =>
      'El manifiesto de la extensión no es JSON válido.';

  @override
  String get seanimeInstallCodeTooLarge =>
      'El código de la extensión es demasiado grande.';

  @override
  String seanimeInstallUnsupportedType(String detail) {
    return 'Tipo de extensión de Seanime no compatible: $detail. Solo se admiten proveedores de transmisión en línea y manga.';
  }

  @override
  String get seanimeInstallUnsupportedTypeUnknown =>
      'Tipo de extensión de Seanime no compatible.';

  @override
  String get seanimeInstallManifestTypeMismatch =>
      'El tipo del manifiesto de la extensión no coincide con su entrada del mercado.';

  @override
  String get seanimeInstallManifestNoId =>
      'El manifiesto de la extensión no tiene id.';

  @override
  String get seanimeInstallManifestIdMismatch =>
      'El id del manifiesto de la extensión no coincide con su entrada del mercado.';

  @override
  String get seanimeInstallManifestNoCode =>
      'El manifiesto de la extensión no contiene código.';

  @override
  String get seanimeInstallCodeUrlNotPublicHttps =>
      'La URL del código de la extensión no es una URL https pública.';

  @override
  String get seanimeInstallOnlyPublicHttps =>
      'Solo se pueden añadir URL https públicas.';

  @override
  String get seanimeInstallRateLimited =>
      'El host está limitando las solicitudes. Inténtalo más tarde.';

  @override
  String get seanimeInstallTimedOut =>
      'La solicitud agotó el tiempo de espera.';

  @override
  String get seanimeInstallFileTooLarge => 'Ese archivo es demasiado grande.';

  @override
  String seanimeInstallHttpStatus(int status) {
    return 'El host respondió HTTP $status.';
  }

  @override
  String get seanimeInstallRequestFailed => 'La solicitud falló.';

  @override
  String get seanimeInstallTooManyRedirects => 'Demasiadas redirecciones.';

  @override
  String get shosetsuInstallInvalidUrl =>
      'Ingresa una URL https pública de un repositorio de Shosetsu.';

  @override
  String get shosetsuInstallNoUsable =>
      'Ese repositorio no lista extensiones de Shosetsu utilizables.';

  @override
  String get shosetsuInstallRefreshKept =>
      'Ese repositorio no se pudo actualizar; se conservó la copia instalada.';

  @override
  String get shosetsuInstallRepositoryRemoved => 'Este repositorio se eliminó.';

  @override
  String get shosetsuInstallExtensionGone =>
      'Esta extensión ya no está en el repositorio.';

  @override
  String shosetsuInstallLibraryVersionUnsupported(
    String version,
    String supported,
  ) {
    return 'Esta extensión necesita la biblioteca de Shosetsu $version; este host admite $supported.';
  }

  @override
  String get shosetsuInstallFlaggedToggleOff =>
      'Esta extensión está marcada 18+ y el interruptor de fuentes 18+ está apagado.';

  @override
  String get shosetsuInstallExtensionHashMismatch =>
      'La extensión descargada no coincide con su hash declarado.';

  @override
  String get shosetsuInstallLibraryHashMismatch =>
      'La biblioteca descargada no coincide con su hash declarado.';

  @override
  String get shosetsuInstallNoUsableDownloadUrl =>
      'Esta extensión no tiene una URL de descarga utilizable.';

  @override
  String get shosetsuInstallNoHeader =>
      'Esta extensión no tiene encabezado de Shosetsu.';

  @override
  String get shosetsuInstallHeaderIncomplete =>
      'El encabezado de la extensión no declara su id, versión y versión de biblioteca.';

  @override
  String get shosetsuInstallHeaderIdMismatch =>
      'El id del encabezado de la extensión no coincide con el índice.';

  @override
  String get shosetsuInstallHeaderVersionMismatch =>
      'La versión del encabezado de la extensión no coincide con el índice.';

  @override
  String get shosetsuInstallHeaderLibraryVersionMismatch =>
      'La versión de biblioteca del encabezado de la extensión no coincide con el índice.';

  @override
  String shosetsuInstallMissingLibrary(String detail) {
    return 'MissingExtensionLibrary: $detail';
  }

  @override
  String get shosetsuInstallNotIndex =>
      'Esa URL no devolvió un índice de repositorio de Shosetsu.';

  @override
  String get shosetsuInstallOnlyPublicHttps =>
      'Solo se pueden añadir URL https públicas.';

  @override
  String get shosetsuInstallRateLimited =>
      'El host está limitando las solicitudes. Inténtalo más tarde.';

  @override
  String get shosetsuInstallTimedOut =>
      'La solicitud agotó el tiempo de espera.';

  @override
  String get shosetsuInstallFileTooLarge => 'Ese archivo es demasiado grande.';

  @override
  String shosetsuInstallHttpStatus(int status) {
    return 'El host respondió HTTP $status.';
  }

  @override
  String get shosetsuInstallRequestFailed => 'La solicitud falló.';

  @override
  String get shosetsuInstallTooManyRedirects => 'Demasiadas redirecciones.';

  @override
  String nuvioScrapersCount(int count) {
    return '$count scrapers';
  }

  @override
  String get stremioDirectoryTitle => 'Directorio de complementos';

  @override
  String get stremioDirectoryBrowse => 'Explorar el directorio de complementos';

  @override
  String get stremioDirectoryNote =>
      'Una lista buscable de complementos documentados. Nada se instala ni se descarga hasta que tocas un complemento o su botón Comprobar. Las insignias marcadas como sospechadas vienen solo del nombre y no están verificadas.';

  @override
  String get stremioDirectorySearchHint => 'Buscar nombre o host';

  @override
  String stremioDirectoryCount(int count) {
    return '$count complementos';
  }

  @override
  String get stremioDirectoryEmpty =>
      'El directorio de complementos está vacío.';

  @override
  String get stremioDirectoryNoResults =>
      'Ningún complemento coincide con tu búsqueda o filtro.';

  @override
  String get stremioDirectoryLoadFailed =>
      'No se pudo cargar el directorio de complementos. Añadir un complemento por URL sigue funcionando.';

  @override
  String get stremioDirectoryChipIndonesia => 'Indonesia (por el nombre)';

  @override
  String get stremioDirectoryChipSubtitles => 'Subtítulos (por el nombre)';

  @override
  String get stremioDirectoryBadgeRecommended => 'Recomendado';

  @override
  String get stremioDirectoryBadgeAdult => '18+';

  @override
  String get stremioDirectoryBadgeAdultSuspected => '18+ (sospechado)';

  @override
  String get stremioDirectoryBadgeP2p => 'P2P';

  @override
  String get stremioDirectoryBadgeP2pSuspected => 'P2P (sospechado)';

  @override
  String get stremioDirectoryBadgeConfig => 'Necesita configuración';

  @override
  String get stremioDirectoryBadgeConfigSuspected =>
      'Necesita configuración (sospechado)';

  @override
  String get stremioDirectoryBadgeOutdated => 'Obsoleto (por el nombre)';

  @override
  String get stremioDirectoryCheck => 'Comprobar';

  @override
  String get stremioDirectoryPlaceholderTitle => 'Configuración de marcador';

  @override
  String get stremioDirectoryPlaceholderBody =>
      'La URL documentada de este complemento contiene una configuración de marcador vacía, así que puede no funcionar hasta que lo configures en su propia página de ajustes. ¿Instalarlo de todos modos?';

  @override
  String get stremioDirectoryInstallAnyway => 'Instalar de todos modos';

  @override
  String get suggestedKindAnimeManga => 'Anime y manga';

  @override
  String get seanimeExtensions => 'Extensiones de Seanime';

  @override
  String get seanimeAddMarketplace => 'Añadir mercado';

  @override
  String get seanimeMarketplaceUrl => 'URL del mercado o manifiesto';

  @override
  String get seanimePrivacyNote =>
      'Las extensiones de Seanime son código de terceros. Solo se admiten proveedores de streaming en línea y manga; las entradas de torrent, plugin y fuente personalizada se filtran. Una extensión solo se ejecuta cuando la activas, ve los títulos que buscas, reproduces o lees, y puede contactar con sus propios servidores. El contenido 18+ no siempre está marcado. Activa solo extensiones de confianza.';

  @override
  String get seanimeExtensionsEnabled => 'Activar extensiones de Seanime';

  @override
  String get seanimeNoRepositories =>
      'Aún no hay mercados. Añade uno para empezar.';

  @override
  String get seanimeRepositoryAdded => 'Mercado añadido';

  @override
  String get seanimeRepositoryRemoved => 'Mercado eliminado';

  @override
  String get seanimeRepositoryRefreshed => 'Mercado actualizado';

  @override
  String get seanimeRequestFailed => 'La solicitud de Seanime falló';

  @override
  String seanimeExtensionsCount(int count) {
    return '$count extensiones';
  }

  @override
  String seanimeFilteredCount(int count) {
    return '$count no admitidas (torrent/plugin/fuente personalizada)';
  }

  @override
  String seanimeHiddenNsfwCount(int count) {
    return '$count ocultas (interruptor 18+ desactivado)';
  }

  @override
  String get seanimeOnlineStream => 'Streaming en línea';

  @override
  String get seanimeConfigure => 'Configurar extensión';

  @override
  String get seanimeNeedsConfig => 'Necesita configuración';

  @override
  String get seanimeUnsupportedLanguage => 'Idioma no admitido';

  @override
  String get shosetsuExtensions => 'Extensiones de Shosetsu';

  @override
  String get shosetsuAddRepository => 'Añadir repositorio';

  @override
  String get shosetsuRepositoryUrl => 'URL base del repositorio';

  @override
  String get shosetsuPrivacyNote =>
      'Las extensiones de Shosetsu son código Lua de terceros. Una extensión solo se ejecuta cuando la activas, ve las novelas que exploras y lees, y puede contactar con sus propios servidores. El contenido 18+ no está marcado en los repositorios de Shosetsu, y algunas extensiones no llevan hash de integridad que verificar. Activa solo extensiones de confianza.';

  @override
  String get shosetsuExtensionsEnabled => 'Activar extensiones de Shosetsu';

  @override
  String get shosetsuNoRepositories =>
      'Aún no hay repositorios. Añade uno para empezar.';

  @override
  String get shosetsuRepositoryAdded => 'Repositorio añadido';

  @override
  String get shosetsuRepositoryRemoved => 'Repositorio eliminado';

  @override
  String get shosetsuRepositoryRefreshed => 'Repositorio actualizado';

  @override
  String get shosetsuRequestFailed => 'La solicitud de Shosetsu falló';

  @override
  String shosetsuExtensionsCount(int count) {
    return '$count extensiones';
  }

  @override
  String shosetsuHiddenNsfwCount(int count) {
    return '$count ocultas (interruptor 18+ apagado)';
  }

  @override
  String get shosetsuConfigure => 'Configurar extensión';

  @override
  String get shosetsuNeedsConfig => 'Tiene ajustes';

  @override
  String shosetsuUnsupportedLibVer(String libVer) {
    return 'Necesita la biblioteca Shosetsu $libVer';
  }

  @override
  String get shosetsuStaleIndex =>
      'Mostrando el índice guardado — no se pudo actualizar';

  @override
  String get dexTrustTitle => 'Verificar extensión';

  @override
  String dexTrustFirstInstall(String name) {
    return '$name nunca se ha verificado en este dispositivo. Su repositorio no declara un firmante ni un hash para comprobar, así que al instalar se registrará su huella y los cambios futuros se cuestionarán.';
  }

  @override
  String dexTrustSignerChanged(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name ahora está firmado por un firmante distinto del que aceptaste antes (versión $oldVersion a $newVersion). Continúa solo si esperabas un cambio de editor.';
  }

  @override
  String dexTrustSignerMissing(String name) {
    return 'No se pudo leer el firmante de $name, así que no se puede probar la continuidad con la versión que aceptaste.';
  }

  @override
  String dexTrustUnsignedUpdate(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name no tiene firmante que comprobar y su archivo cambió en esta actualización (versión $oldVersion a $newVersion). Aceptar registrará la nueva huella.';
  }

  @override
  String dexTrustHashChangedUpdate(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name cambió en esta actualización (versión $oldVersion a $newVersion). Su repositorio no prueba el archivo nuevo, aceptar registrará la nueva huella.';
  }

  @override
  String dexTrustLegacy(String name) {
    return '$name se instaló antes de que existiera la verificación y nunca se ha verificado en este dispositivo. No se cargará hasta que lo aceptes aquí.';
  }

  @override
  String dexTrustHashMismatch(String name) {
    return 'El archivo de $name en este dispositivo ya no coincide con la huella que aceptaste. No se cargará hasta que aceptes el archivo cambiado aquí.';
  }

  @override
  String get dexTrustFullAccess =>
      'Las extensiones se ejecutan con acceso total dentro de la app. La verificación solo prueba continuidad, no que una extensión sea buena.';

  @override
  String get dexTrustPermissions => 'Permisos declarados:';

  @override
  String get dexTrustNoPermissions =>
      'No se pudieron leer permisos declarados para esta extensión.';

  @override
  String dexTrustFileHash(String hash) {
    return 'Huella del archivo: $hash';
  }

  @override
  String dexTrustSigner(String hash) {
    return 'Huella del firmante: $hash';
  }

  @override
  String dexTrustRepo(String repo) {
    return 'Repositorio: $repo';
  }

  @override
  String get dexTrustAccept => 'Confiar e instalar';

  @override
  String get dexTrustRefusedHash =>
      'Bloqueado: el archivo descargado no coincide con la huella declarada por su repositorio.';

  @override
  String get dexTrustRefusedSigner =>
      'Bloqueado: esta extensión no está firmada por el firmante que declara su repositorio.';

  @override
  String get dexTrustRefusedDowngrade =>
      'Bloqueado: no se permite bajar una extensión a una versión anterior.';

  @override
  String get dexTrustRefusedUnreadable =>
      'Bloqueado: no se pudo leer ni verificar el archivo de la extensión.';

  @override
  String get dexTrustRefusedGeneric =>
      'Bloqueado por la puerta de confianza de extensiones. Se mantuvo la versión anterior.';

  @override
  String get dexQuarantineTitle => 'Extensiones que necesitan verificación';

  @override
  String get dexQuarantineBody =>
      'Estas extensiones están en este dispositivo pero no se cargan hasta que verifiques cada una.';

  @override
  String get dexQuarantineVerify => 'Verificar';

  @override
  String get dexVerifying => 'Verificando extensiones…';

  @override
  String get dexTrustUpdateDeferred =>
      'Algunas actualizaciones de extensiones necesitan tu verificación en Fuentes antes de instalarse.';

  @override
  String get dexQuarantineReasonLegacy =>
      'Instalada antes de que existiera la verificación; no se carga hasta que la aceptes.';

  @override
  String get dexQuarantineReasonHashMismatch =>
      'El archivo cambió desde que lo aceptaste; no se carga hasta que aceptes el cambio.';

  @override
  String get dexQuarantineReasonSignerChanged =>
      'Firmada por un firmante distinto del que aceptaste; no se carga hasta que la aceptes.';

  @override
  String get dexQuarantineReasonSignerMissing =>
      'No se pudo leer su firmante, así que no se puede probar la continuidad; no se carga hasta que la aceptes.';

  @override
  String get dexQuarantineReasonUnreadable =>
      'Este archivo no se pudo leer ni verificar, así que no se puede cargar. Desinstálalo y vuelve a instalarlo desde su repositorio.';

  @override
  String get dexQuarantineReasonCorrupt =>
      'No se pudieron leer los registros de verificación; no se carga hasta que la aceptes de nuevo.';

  @override
  String get indexCacheStale =>
      'Mostrando copia guardada — no se pudo actualizar';

  @override
  String get updateCheckUnknown =>
      'No se pudieron comprobar actualizaciones — mostrando información guardada';

  @override
  String get stremioBadgeConfigurationRequired => 'Configuración requerida';

  @override
  String get kotatsu => 'Kotatsu';

  @override
  String get addKotatsuRepo => 'Añadir repo de Kotatsu';

  @override
  String get pasteRepoBaseUrlKotatsu =>
      'Pega la URL base del repo: la app encuentra su index.min.json sola. Un enlace directo a index.min.json también funciona.';

  @override
  String get kotatsuUnsupportedRepo =>
      'Formato de repositorio Kotatsu no compatible. Solo se admite el índice clásico de plugins JAR (index.min.json con entradas de plugin).';

  @override
  String get kotatsuRepoLoadFailed => 'No se pudo cargar este repositorio.';

  @override
  String get kotatsuInstallFailed =>
      'No se pudo instalar este plugin. Se mantuvo la versión anterior.';

  @override
  String kotatsuInstalledSources(int n) {
    return 'Plugin instalado: $n fuentes. Activa las que quieras en Instaladas.';
  }

  @override
  String kotatsuEntrySummary(String version, int manga, int novel) {
    return 'v$version · $manga fuentes de manga · $novel novelas (omitidas)';
  }

  @override
  String get kotatsuNoRepos =>
      'Aún no hay repos de Kotatsu.\nToca «Añadir repo de Kotatsu» para añadir uno.';

  @override
  String get kotatsuNoInstalled => 'No hay fuentes de Kotatsu instaladas.';

  @override
  String get hayaseExtensions => 'Extensiones Hayase';

  @override
  String get hayaseAddIndex => 'Añadir índice';

  @override
  String get hayaseIndexUrl => 'URL del índice Hayase';

  @override
  String get hayasePrivacyNote =>
      'Las extensiones Hayase son código de terceros que busca lanzamientos torrent. Solo se admiten extensiones torrent; las entradas NZB, de subtítulos y WebSeed se filtran. Una extensión solo se ejecuta cuando la activas, ve los títulos que buscas y reproduces y puede contactar con sus propios servidores. La reproducción torrent es peer-to-peer y requiere aceptar primero el aviso de privacidad. El contenido 18+ no siempre está marcado. Activa solo extensiones de confianza.';

  @override
  String get hayaseExtensionsEnabled => 'Activar extensiones Hayase';

  @override
  String get hayaseNoRepositories =>
      'Aún no hay índices. Añade uno para empezar.';

  @override
  String get hayaseRepositoryAdded => 'Índice añadido';

  @override
  String get hayaseRepositoryRemoved => 'Índice eliminado';

  @override
  String get hayaseRepositoryRefreshed => 'Índice actualizado';

  @override
  String get hayaseRequestFailed => 'La solicitud Hayase falló';

  @override
  String hayaseExtensionsCount(int count) {
    return '$count extensiones';
  }

  @override
  String hayaseFilteredCount(int count) {
    return '$count no admitidas (NZB/subtítulos/WebSeed)';
  }

  @override
  String hayaseHiddenNsfwCount(int count) {
    return '$count ocultas (interruptor 18+ desactivado)';
  }

  @override
  String get hayaseAndroidOnly =>
      'La reproducción y las descargas torrent necesitan el motor torrent de Android, que esta plataforma no tiene. Los índices y extensiones se pueden gestionar aquí, pero las fuentes Hayase no aparecerán ni se reproducirán en este dispositivo.';

  @override
  String hayaseCredentialOptions(int count) {
    return '$count opciones de credenciales ignoradas';
  }

  @override
  String get torrentPrivacyTitle => 'Privacidad peer-to-peer';

  @override
  String get torrentPrivacyBody =>
      'Los torrents se conectan directamente con otras personas (pares). Tu dirección IP será visible para pares, trackers y la DHT, y tu dispositivo sube piezas mientras un torrent se reproduce o descarga. Detener la reproducción, pausar o cancelar una descarga, desactivar peer-to-peer o cambiar de perfil cierra las conexiones; nada sigue compartiendo en segundo plano después. Una descarga interrumpida al cerrar la app solo se reanuda para el mismo perfil que permitió peer-to-peer, y una descarga pausada nunca se reanuda sola. Que el uso de torrents esté permitido en tu red y según tu ley local es tu responsabilidad. ¿Permitir peer-to-peer para este perfil?';

  @override
  String get torrentPrivacyAllow => 'Permitir peer-to-peer';

  @override
  String get torrentPrivacyDecline => 'Ahora no';

  @override
  String get torrentPrivacyAllowed => 'Peer-to-peer permitido para este perfil';

  @override
  String get torrentPrivacyOff => 'Peer-to-peer desactivado para este perfil';

  @override
  String get torrentClearCache => 'Borrar caché torrent';

  @override
  String get torrentCacheCleared => 'Caché torrent borrada';

  @override
  String get suggestedKindMusic => 'Música';

  @override
  String get echoExtensions => 'Extensiones de Echo';

  @override
  String get echoMusicExtensions => 'Extensiones de música';

  @override
  String get echoMusicExtensionsAndroidOnly =>
      'Extensiones de música (solo Android)';

  @override
  String get echoAddIndex => 'Añadir índice';

  @override
  String get echoIndexUrl => 'URL del índice de Echo';

  @override
  String get echoPrivacyNote =>
      'Las extensiones de Echo son código Android de terceros con acceso total a la app. Solo se admiten extensiones de música; letras, rastreadores, descargadores y entradas no musicales se filtran. Una extensión se descarga solo al activarla, tras la confirmación de confianza, y ve las pistas que buscas y reproduces. No se inicia sesión ni se dan credenciales a las extensiones, así que las que necesitan cuenta pueden no reproducir. El contenido 18+ no siempre está marcado. Activa solo extensiones de confianza. También se admiten extensiones de letras; tocar Letras envía la pista en reproducción a una extensión de letras que hayas activado.';

  @override
  String get echoExtensionsEnabled => 'Activar extensiones de Echo';

  @override
  String get echoNoRepositories =>
      'Aún no hay índices. Añade uno para empezar.';

  @override
  String get echoRepositoryAdded => 'Índice añadido';

  @override
  String get repositoryAlreadyInProfile =>
      'Este repositorio ya está en tu perfil.';

  @override
  String get removeRepositoryLastOwner =>
      'Este es el último perfil que usa este repositorio, así que se eliminará de este dispositivo y sus extensiones instaladas se desinstalarán.';

  @override
  String get removeRepositoryOtherProfilesKeep =>
      'Otros perfiles aún usan este repositorio, así que este y sus extensiones instaladas permanecerán en este dispositivo para ellos.';

  @override
  String get echoRepositoryRemoved => 'Índice eliminado';

  @override
  String get echoRepositoryRefreshed => 'Índice actualizado';

  @override
  String get echoRequestFailed => 'La solicitud de Echo falló';

  @override
  String get stremioRequestFailed => 'La solicitud de Stremio falló';

  @override
  String echoExtensionsCount(int count) {
    return '$count extensiones';
  }

  @override
  String echoFilteredCount(int count) {
    return '$count no compatibles (rastreador/otros/no música)';
  }

  @override
  String echoHiddenNsfwCount(int count) {
    return '$count ocultas (interruptor 18+ apagado)';
  }

  @override
  String get echoAndroidOnly =>
      'Las extensiones de Echo son código Android y no pueden ejecutarse en esta plataforma. Los índices se pueden gestionar aquí, pero las extensiones no se instalarán ni reproducirán en este dispositivo.';

  @override
  String get echoSearchTracks => 'Buscar pistas';

  @override
  String get echoLyrics => 'Letra';

  @override
  String get echoLyricsLoading => 'Cargando letra…';

  @override
  String get echoLyricsNone => 'No se encontró letra para esta canción.';

  @override
  String get echoSearchHint => 'Canción o artista';

  @override
  String get echoNoTracks =>
      'Aún no hay pistas. Busca con una extensión activa.';

  @override
  String get echoNoActiveExtensions =>
      'Sin extensión de Echo activa. Añade un índice y activa una abajo.';

  @override
  String get echoInstalled => 'instalada';

  @override
  String get echoUpdateExtension => 'Actualizar extensión';

  @override
  String get echoBrowseCatalog => 'Explorar catálogo';

  @override
  String get echoCatalogUnavailable =>
      'El catálogo no está disponible para este perfil.';

  @override
  String get echoCatalogUnsupported =>
      'Esta extensión no tiene catálogo para explorar.';

  @override
  String get echoCatalogEmpty => 'Todavía no hay nada aquí.';

  @override
  String get echoPlayAll => 'Reproducir todo';

  @override
  String get echoRadio => 'Radio';

  @override
  String get echoKindTrack => 'Canción';

  @override
  String get echoKindAlbum => 'Álbum';

  @override
  String get echoKindArtist => 'Artista';

  @override
  String get echoKindPlaylist => 'Lista de reproducción';

  @override
  String get echoLibrary => 'Biblioteca de música';

  @override
  String get echoFavorites => 'Favoritos';

  @override
  String get echoPlaylists => 'Listas de reproducción';

  @override
  String get echoHistory => 'Historial de escucha';

  @override
  String get echoNoFavorites =>
      'Aún no hay favoritos. Toca el corazón en una pista.';

  @override
  String get echoNoPlaylists => 'Aún no hay listas de reproducción.';

  @override
  String get echoNoHistory => 'Aún no se ha reproducido nada.';

  @override
  String get echoCreatePlaylist => 'Nueva lista de reproducción';

  @override
  String get echoPlaylistName => 'Nombre de la lista';

  @override
  String get echoAddToPlaylist => 'Añadir a la lista';

  @override
  String get echoPlayNext => 'Reproducir siguiente';

  @override
  String get echoAddToQueue => 'Añadir a la cola';

  @override
  String get echoQueue => 'Cola';

  @override
  String get echoShuffle => 'Aleatorio';

  @override
  String get echoRepeatOff => 'Repetición desactivada';

  @override
  String get echoRepeatAll => 'Repetir todo';

  @override
  String get echoRepeatOne => 'Repetir una';

  @override
  String get echoClearHistory => 'Borrar historial';

  @override
  String get echoClearUpcoming => 'Borrar siguientes';

  @override
  String get echoRemoveFromQueue => 'Quitar de la cola';

  @override
  String get echoDeletePlaylist => 'Eliminar lista';

  @override
  String get echoRenamePlaylist => 'Renombrar lista';

  @override
  String get echoAddFavorite => 'Añadir a favoritos';

  @override
  String get echoRemoveFavorite => 'Quitar de favoritos';

  @override
  String get echoLibraryIncognito =>
      'El modo incógnito está activado: no se registra el historial y se descartan los guardados.';

  @override
  String get echoLibrarySaveFailed => 'No se pudo guardar en la biblioteca.';

  @override
  String get echoRemoveFromPlaylist => 'Quitar de la lista';

  @override
  String get echoNowPlaying => 'Reproduciendo ahora';

  @override
  String get echoOpenPlayer => 'Abrir reproductor';

  @override
  String get echoResolving => 'Cargando pista…';

  @override
  String get echoPlaybackError => 'No se pudo reproducir esta pista.';

  @override
  String get echoSeekBack => 'Retroceder 10 segundos';

  @override
  String get echoSeekForward => 'Avanzar 10 segundos';

  @override
  String get echoLyricsNotFound =>
      'No se encontraron letras sincronizadas para esta pista.';

  @override
  String get echoLyricsRateLimited =>
      'La búsqueda de letras está limitada. Inténtalo más tarde.';

  @override
  String get echoLyricsUnavailable => 'Las letras no están disponibles ahora.';

  @override
  String get echoLyricsKaraoke => 'Karaoke';

  @override
  String get echoVisualizer => 'Visualizador';

  @override
  String get echoSmartQueue => 'Cola inteligente';

  @override
  String get echoUpNext => 'A continuación';

  @override
  String get echoPreviouslyPlayed => 'Reproducido antes';

  @override
  String get echoMoveUp => 'Mover arriba';

  @override
  String get echoMoveDown => 'Mover abajo';

  @override
  String get echoCurrentTrack => 'Pista actual';

  @override
  String echoQueuePosition(int current, int total) {
    return '$current de $total';
  }

  @override
  String get echoPrevious => 'Anterior';

  @override
  String get echoStop => 'Detener';

  @override
  String get statistics => 'Estadísticas';

  @override
  String get statisticsSubtitle => 'Tu Wrapped local';

  @override
  String statsSinceRecording(String date) {
    return 'Desde que empezó el registro $date';
  }

  @override
  String get statsLocalOnly =>
      'Guardado solo en este dispositivo. Nada se envía ni se sincroniza.';

  @override
  String get statsPeriodMonth => 'Mes';

  @override
  String get statsPeriodYear => 'Año';

  @override
  String get statsPeriodAll => 'Todo';

  @override
  String get statsRecordedTime => 'Tiempo registrado';

  @override
  String get statsEstimatedTime => 'Tiempo estimado';

  @override
  String get statsUnknownDuration => 'Terminado, duración desconocida';

  @override
  String statsEpisodesFinished(int count) {
    return 'Episodios terminados: $count';
  }

  @override
  String statsChaptersFinished(int count) {
    return 'Capítulos terminados: $count';
  }

  @override
  String statsPagesRead(int count) {
    return 'Páginas leídas: $count';
  }

  @override
  String statsCurrentStreak(int count) {
    return 'Racha actual (días): $count';
  }

  @override
  String statsLongestStreak(int count) {
    return 'Racha más larga (días): $count';
  }

  @override
  String get statsTopGenre => 'Género principal';

  @override
  String statsGenreCoverage(int percent) {
    return 'Género conocido en el $percent% del tiempo acreditado';
  }

  @override
  String get statsTopFormat => 'Formato principal';

  @override
  String get statsTopTitle => 'Título principal';

  @override
  String get statsNoGenreData => 'Aún no se conoce';

  @override
  String get statsEmpty =>
      'Aún no hay actividad registrada. Mira o lee algo y aparecerá aquí.';

  @override
  String get statsEmptyPeriod => 'Sin actividad registrada en este período.';

  @override
  String get statsLegacyTitle => 'Historial en este dispositivo';

  @override
  String statsLegacyBody(int watch, int read) {
    return 'Hay $watch títulos vistos y $read leídos en tu historial, incluidos títulos de antes de que empezara el registro. El tiempo anterior no puede reconstruirse, así que no se suma a las cifras anteriores.';
  }

  @override
  String get statsDownloadsDeferred =>
      'Las descargas aún no se incluyen: pertenecen a todo el dispositivo, no a un perfil.';

  @override
  String get statsShareWrapped => 'Compartir Wrapped';

  @override
  String get statsWrappedTitle => 'Mi Hutatsu Wrapped';

  @override
  String statsInvalidEntries(int count) {
    return 'Se omitieron $count registros ilegibles.';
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
      'El tiempo registrado cuenta segundos de contenido: la reproducción hasta 2x cuenta completa, la más rápida cuenta como máximo el doble del tiempo real en total entre todos los títulos, y los saltos no cuentan. El tiempo de manga se estima en 20 segundos por página, como máximo una página acreditada cada dos segundos en total.';

  @override
  String get statsSharePeriodMonth => 'Periodo: este mes';

  @override
  String get statsSharePeriodYear => 'Periodo: este año';

  @override
  String get statsSharePeriodAll => 'Periodo: todo el tiempo registrado';

  @override
  String statsCurrentStreakAllTime(int count) {
    return 'Racha actual, de todo el tiempo (días): $count';
  }

  @override
  String statsLongestStreakAllTime(int count) {
    return 'Racha más larga, de todo el tiempo (días): $count';
  }

  @override
  String get smartDownloads => 'Descargas inteligentes';

  @override
  String get smartDownloadsSubtitle =>
      'Mantén automáticamente los siguientes episodios o capítulos de tus títulos, solo para este perfil.';

  @override
  String smartNextCount(int count) {
    return 'Mantener los siguientes $count';
  }

  @override
  String get smartWifiOnly => 'Solo Wi-Fi';

  @override
  String get smartWifiOnlySubtitle =>
      'Las descargas inteligentes solo empiezan en una red sin medición. Una descarga en curso no se detiene si cambia la red.';

  @override
  String get smartStorageCap => 'Límite de almacenamiento inteligente';

  @override
  String get smartNoCap => 'Sin límite';

  @override
  String smartCapGb(int gb) {
    return '$gb GB';
  }

  @override
  String smartPoolUsage(String used, String cap) {
    return 'Descargas inteligentes: $used de $cap (las manuales no cuentan)';
  }

  @override
  String smartPoolUsageNoCap(String used) {
    return 'Descargas inteligentes: $used (las manuales no cuentan)';
  }

  @override
  String get smartDeleteFinished => 'Eliminar al terminar';

  @override
  String get smartDeleteFinishedSubtitle =>
      'Elimina las descargas inteligentes al terminarlas. Las fijadas y manuales nunca se eliminan automáticamente.';

  @override
  String get smartWaitingWifi => 'Esperando Wi-Fi';

  @override
  String get smartStorageFull =>
      'Almacenamiento inteligente lleno: elimina algo manualmente o sube el límite. Las descargas manuales siguen funcionando.';

  @override
  String get smartUnknownSize =>
      'Algunas descargas inteligentes tienen tamaño desconocido (carpeta personalizada); las nuevas se pausan hasta conocerlo. Elimina la descarga de tamaño desconocido para quitar la pausa.';

  @override
  String get smartBudget => 'Presupuesto de almacenamiento';

  @override
  String smartBudgetUsage(String used, String budget, String remaining) {
    return 'Todas las descargas: $used de $budget (quedan $remaining, las manuales también cuentan)';
  }

  @override
  String smartBudgetUsageNoLimit(String used) {
    return 'Todas las descargas: $used (las manuales también cuentan)';
  }

  @override
  String smartBudgetUnknown(int count) {
    return '$count de tamaño desconocido';
  }

  @override
  String get smartBudgetExceeded =>
      'Presupuesto alcanzado: las descargas inteligentes están en pausa. Borra algo tú mismo o sube el presupuesto; nada se borra automáticamente. Las manuales siguen funcionando.';

  @override
  String get smartBudgetUnknownSize =>
      'Algunas descargas tienen tamaño desconocido; las inteligentes se pausan hasta conocerlo o desactivar el presupuesto. Las manuales siguen funcionando. Elimina la descarga de tamaño desconocido para quitar la pausa.';

  @override
  String get smartCapCorrupt =>
      'No se pudo leer el límite de almacenamiento inteligente guardado, así que las descargas inteligentes están en pausa. Usa los botones − / + para fijar un límite nuevo o desactivarlo. Las manuales siguen funcionando.';

  @override
  String get smartBudgetCorrupt =>
      'No se pudo leer el presupuesto de descargas guardado, así que las inteligentes están en pausa. Usa los botones − / + para fijar un presupuesto nuevo o desactivarlo. Las manuales siguen funcionando.';

  @override
  String get smartLimitsNote =>
      'Funciona con la app abierta. Los capítulos se descargan de uno en uno en primer plano. Torrent y DASH siguen los mismos límites que las descargas manuales.';

  @override
  String get smartPin => 'Fijar (conservar)';

  @override
  String get smartUnpin => 'Desfijar';

  @override
  String get transferTitle => 'Pasar a otro dispositivo';

  @override
  String get transferSubtitle =>
      'Biblioteca, historial y perfil por tu Wi-Fi doméstico';

  @override
  String get transferReceiveHere => 'Recibir en este dispositivo';

  @override
  String get transferSendFromHere => 'Enviar desde este dispositivo';

  @override
  String get transferSendToDevice =>
      'Enviar a un dispositivo que muestra un QR';

  @override
  String get transferReceiveFromDevice =>
      'Recibir de un dispositivo que muestra un QR';

  @override
  String get transferChooseProfile => 'Perfil para enviar';

  @override
  String get transferSourcesNote =>
      'Las extensiones y fuentes no se pasan. Instálalas de nuevo en el dispositivo nuevo. Los inicios de sesión y tokens nunca se pasan.';

  @override
  String get transferIncognitoNote =>
      'El modo incógnito está activado. Tu historial existente se enviará igualmente si continúas.';

  @override
  String get transferScanQr => 'Escanear código QR';

  @override
  String get transferShowQrHint =>
      'En el otro dispositivo, abre Pasar a otro dispositivo y escanea este código.';

  @override
  String transferExpiresIn(int seconds) {
    return 'El código caduca en $seconds segundos';
  }

  @override
  String get transferWaiting => 'Esperando al otro dispositivo…';

  @override
  String get transferSasTitle => 'Comprueba el código';

  @override
  String transferSasBody(String peer) {
    return 'Ambos dispositivos deben mostrar el mismo código. Conectado a $peer.';
  }

  @override
  String get transferSasMatch => 'Los códigos coinciden';

  @override
  String get transferSasReject => 'Los códigos no coinciden';

  @override
  String get transferPreviewTitle => 'Revisar antes de pasar';

  @override
  String transferPreviewNew(int count) {
    return '$count elementos nuevos';
  }

  @override
  String transferPreviewUpdated(int count) {
    return '$count actualizados por historial más reciente';
  }

  @override
  String transferPreviewExisting(int count) {
    return '$count ya están aquí';
  }

  @override
  String transferPreviewConflicts(int count) {
    return '$count conflictos se quedan como están aquí';
  }

  @override
  String transferPreviewRejected(int count) {
    return '$count elementos rechazados';
  }

  @override
  String transferPreviewSettings(int count) {
    return '$count ajustes difieren';
  }

  @override
  String get transferApplySettings => 'Aplicar también los ajustes diferentes';

  @override
  String get transferTargetProfile => 'Poner elementos en el perfil';

  @override
  String transferCreateProfile(String name) {
    return 'Crear perfil $name';
  }

  @override
  String get transferProfileNoPin =>
      'Un perfil pasado llega sin PIN. Vuelve a bloquearlo en este dispositivo si quieres.';

  @override
  String get transferCommit => 'Pasar elementos aquí';

  @override
  String get transferCancel => 'Cancelar';

  @override
  String transferWorking(int done, int total) {
    return 'Pasando… $done/$total';
  }

  @override
  String get transferDone =>
      'Listo. Los elementos se combinaron; no se borró nada aquí.';

  @override
  String get transferDoneAlready =>
      'Ya se pasó antes. Nada se aplicó dos veces.';

  @override
  String get transferFailed => 'La transferencia falló. No cambió nada.';

  @override
  String get transferErrorExpired =>
      'Este código de transferencia caducó o ya se usó. Crea un código QR nuevo.';

  @override
  String get transferErrorRefused =>
      'La transferencia fue rechazada. No cambió nada.';

  @override
  String get transferErrorTimeout =>
      'La transferencia agotó el tiempo. No cambió nada.';

  @override
  String get transferErrorBadQr =>
      'Ese código QR no coincide. Crea un código QR nuevo.';

  @override
  String get transferErrorUpdate =>
      'Actualiza Hutatsu en ambos dispositivos para mover datos.';

  @override
  String get transferErrorTooLarge =>
      'Esta biblioteca es demasiado grande para moverla de una vez.';

  @override
  String get transferErrorDisconnected =>
      'El otro dispositivo se desconectó. No cambió nada.';

  @override
  String get transferErrorNoNetwork =>
      'Conecta primero este dispositivo a Wi-Fi.';

  @override
  String get transferNothing => 'Nada nuevo que pasar.';

  @override
  String transferDirectionSend(String peer) {
    return 'Enviando a $peer';
  }

  @override
  String transferDirectionReceive(String peer) {
    return 'Recibiendo de $peer';
  }

  @override
  String get transferCommitting =>
      'Guardando en este dispositivo… Este paso no se puede cancelar.';

  @override
  String get transferErrorAdoptFailed =>
      'Los elementos se guardaron, pero no se pudo añadir el perfil. Reinicia la app y revisa tus perfiles.';

  @override
  String get transferGuestBucketNote =>
      'No has iniciado sesión: los elementos van a los datos de invitado en este dispositivo y no se crea ningún perfil de cuenta.';

  @override
  String transferPreviewAdultRejected(int count) {
    return '$count elementos para adultos rechazados para un perfil infantil';
  }

  @override
  String transferPreviewSenderKids(String value) {
    return 'El perfil remitente es infantil: $value';
  }

  @override
  String transferPreviewTargetKids(String value) {
    return 'El perfil destino es infantil: $value';
  }

  @override
  String get transferErrorPreviewStale =>
      'Los datos de este dispositivo cambiaron durante la revisión. No se cambió nada; inicia la transferencia de nuevo.';

  @override
  String get transferPairNote =>
      'Un dispositivo muestra el código QR y el otro lo escanea con la cámara del teléfono. TV a TV y escritorio no son compatibles.';

  @override
  String get smartCollections => 'Colecciones inteligentes';

  @override
  String get newSmartCollection => 'Nueva colección inteligente';

  @override
  String get editSmartCollection => 'Editar colección inteligente';

  @override
  String get smartCollectionNameHint => 'ej. Acción sin ver';

  @override
  String get smartLocalOnlyNote =>
      'Las colecciones inteligentes viven en este dispositivo solo para este perfil. No se sincronizan con tu cuenta.';

  @override
  String get smartMatchAll => 'Cumplir todas las reglas';

  @override
  String get smartMatchAny => 'Cumplir cualquier regla';

  @override
  String get smartAddRule => 'Añadir regla';

  @override
  String get smartNoRules =>
      'Aún no hay reglas. Una colección sin reglas no coincide con nada: añade una regla.';

  @override
  String get smartRuleGenre => 'Género';

  @override
  String get smartRuleWatchStatus => 'Mi estado';

  @override
  String get smartRulePublicationStatus => 'Estado de publicación';

  @override
  String get smartRuleCatalogueScore => 'Puntuación del catálogo (0-100)';

  @override
  String get smartRuleUserScore => 'Mi puntuación';

  @override
  String get smartRuleYear => 'Año de lanzamiento';

  @override
  String get smartRuleSource => 'Fuente';

  @override
  String get smartRuleSavedFrom => 'Guardado desde';

  @override
  String get smartRuleMediaType => 'Tipo';

  @override
  String get smartRuleUnwatched => 'Aún no empezado';

  @override
  String get smartRuleStaleDays => 'Sin tocar durante días';

  @override
  String smartStaleSummary(int days) {
    return 'Sin tocar durante al menos $days días';
  }

  @override
  String get smartGenreAnyNote =>
      'Un título coincide si tiene cualquiera de los géneros elegidos.';

  @override
  String get smartYearUnknownNote =>
      'Los títulos guardados con año de lanzamiento conocido se pueden juzgar; los antiguos sin año cuentan como desconocidos hasta que abras sus detalles de nuevo. Los títulos guardados antes, o sin año de lanzamiento de su fuente, no pueden ser juzgados por una regla de año. Los títulos guardados ahora llevan su año cuando la fuente lo indica.';

  @override
  String get smartPreviewTitle => 'Vista previa';

  @override
  String smartPreviewMatched(int count) {
    return '$count títulos coinciden';
  }

  @override
  String smartPreviewUnknown(int count) {
    return '$count títulos no pudieron juzgarse (faltan datos)';
  }

  @override
  String smartPreviewGated(int count) {
    return '$count títulos para adultos ocultos por este perfil';
  }

  @override
  String get smartPreviewEmpty =>
      'Aún ningún título coincide con estas reglas.';

  @override
  String get smartPreviewAllUnknown =>
      'Nada coincidió y algunos títulos no pudieron juzgarse porque faltan sus datos.';

  @override
  String get smartDeleteCollection => 'Eliminar colección inteligente';

  @override
  String smartDeleteConfirm(String name) {
    return '¿Eliminar $name? Tus títulos se quedan; solo se va este conjunto de reglas.';
  }

  @override
  String get smartSaveFailed =>
      'No se pudo guardar. El nombre puede estar ocupado o se alcanzó un límite.';

  @override
  String smartRuleLimit(int count) {
    return 'Como máximo $count reglas por colección.';
  }

  @override
  String get smartMin => 'Mín';

  @override
  String get smartMax => 'Máx';

  @override
  String get smartDays => 'Días';

  @override
  String get smartInvalidRange =>
      'Introduce un rango válido (mín no mayor que máx).';

  @override
  String get smartPickValues => 'Elegir valores';

  @override
  String get smartCustomValueHint => 'Añade tu propio valor';

  @override
  String get smartRemoveRule => 'Quitar regla';

  @override
  String smartMoreTitles(int count) {
    return 'y $count más';
  }

  @override
  String get smartPubOngoing => 'En curso';

  @override
  String get smartPubCompleted => 'Completado';

  @override
  String get smartPubHiatus => 'En pausa';

  @override
  String get smartPubCancelled => 'Cancelado';

  @override
  String get smartPubUnknown => 'Desconocido';

  @override
  String get smartTypeManga => 'Manga';

  @override
  String get smartTypeNovel => 'Novela';

  @override
  String get smartUnreadableNote =>
      'No se pudieron leer las colecciones inteligentes de este dispositivo (pueden venir de una versión más nueva). Se conservan intactas; crear o editar está en pausa.';

  @override
  String get smartCorruptNote =>
      'Algunas colecciones inteligentes de este dispositivo no pudieron leerse y se conservan intactas. Las mostradas siguen funcionando; crear o editar no está pausado.';

  @override
  String smartOrderTruncated(int count) {
    return '$count títulos coincidentes no pudieron incluirse en el orden recordado (límite alcanzado o id no utilizable).';
  }

  @override
  String get becauseYou => 'Porque tú…';

  @override
  String becauseYouFinished(String title, String genres) {
    return 'Porque terminaste $title · $genres';
  }

  @override
  String becauseYouWatching(String title, String genres) {
    return 'Porque estás viendo $title · $genres';
  }

  @override
  String becauseYouReading(String title, String genres) {
    return 'Porque estás leyendo $title · $genres';
  }

  @override
  String get becauseYouToggleSubtitle =>
      'Recomendaciones personales de géneros que terminaste, sigues o abandonaste, calculadas en este dispositivo.';

  @override
  String get liveActivityDownloading => 'Descargando';

  @override
  String get liveActivityNowPlaying => 'Reproduciendo';

  @override
  String get liveActivityPaused => 'Pausado';

  @override
  String get liveActivityQueued => 'Esperando descarga';

  @override
  String liveActivityDownloadsCount(int count) {
    return '$count descargas';
  }

  @override
  String get liveActivityShowTitles => 'Mostrar títulos en Live Activity';

  @override
  String get liveActivityShowTitlesBody =>
      'Permite títulos confirmados como seguros en la pantalla bloqueada y Dynamic Island de iOS. Las descargas y los títulos sensibles siempre son genéricos.';

  @override
  String get liveActivityFinalizing => 'Procesando…';

  @override
  String get liveActivityStale => 'Abre Hutatsu para actualizar';

  @override
  String get liveActivityReconnect => 'Abre Hutatsu para reconectar';

  @override
  String get liveActivityTvRemote => 'Control de TV';

  @override
  String get siriSpotlightTitle => 'Siri y Spotlight';

  @override
  String get siriSpotlightBody =>
      'Permite que Siri y Atajos continúen la reproducción o busquen títulos, e indexa tu biblioteca en Spotlight. Los títulos para adultos, los no verificados para niños y el modo incógnito nunca se indexan.';

  @override
  String get spotlightInLibrary => 'En tu biblioteca de Hutatsu';

  @override
  String get siriNothingToContinue => 'Nada que continuar todavía';

  @override
  String get bgTasksTitle => 'Comprobaciones y descargas en segundo plano';

  @override
  String get bgTasksBody =>
      'Permite que iOS despierte Hutatsu para buscar episodios nuevos y continuar las descargas inteligentes. iOS decide si se ejecuta y cuándo: el horario nunca está garantizado, y nunca se ejecuta en perfiles infantiles ni en incógnito.';

  @override
  String get bgWifiOnlyTitle => 'Descargas en segundo plano solo con Wi-Fi';

  @override
  String get bgWifiOnlyBody =>
      'Continúa las descargas en segundo plano solo con Wi-Fi y páusalas con batería baja o modo de bajo consumo.';

  @override
  String get widgetShowTitles => 'Mostrar títulos en el widget';

  @override
  String get widgetShowTitlesBody =>
      'Permite que el widget de continuar viendo muestre el título y la portada. Los perfiles infantiles y los títulos sensibles siempre son genéricos; el incógnito lo borra.';

  @override
  String get widgetAddTitle => 'Añadir widget Seguir viendo';

  @override
  String get widgetAddBody =>
      'Pide al lanzador que fije el widget de seguir viendo. Algunos lanzadores no lo admiten; los perfiles Kids y el modo incógnito no pueden añadirlo.';

  @override
  String get widgetAddUnsupported =>
      'Este lanzador no puede añadir el widget. Mantén pulsada la pantalla de inicio y añádelo desde la lista de widgets.';

  @override
  String get widgetStatusChecking => 'Comprobando widgets instalados…';

  @override
  String get widgetStatusUnknown => 'Widgets instalados: desconocido';

  @override
  String widgetInstalledCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count widgets Continuar instalados',
      one: '$count widget Continuar instalado',
    );
    return '$_temp0';
  }

  @override
  String get widgetAddRequested =>
      'Se pidió al lanzador: confírmalo allí para añadir el widget. Aún no está instalado.';

  @override
  String get shareExtensionTitle => 'Compartir con Hutatsu';

  @override
  String get shareExtensionBody =>
      'Permite que la hoja de compartir envíe enlaces y texto a Hutatsu para buscar o guardar. Los perfiles infantiles no reciben nada; el incógnito solo puede buscar, nunca guardar.';

  @override
  String get savedLinksTitle => 'Enlaces guardados';

  @override
  String get savedLinksEmpty =>
      'Aún no hay enlaces guardados. Comparte un enlace con Hutatsu desde otra app y elige Guardar.';

  @override
  String get savedLinkSaved => 'Enlace guardado';

  @override
  String get widgetOpenToContinue => 'Abre Hutatsu para continuar';

  @override
  String get widgetEpisode => 'Episodio';

  @override
  String widgetEpisodeNumber(String number) {
    return 'Episodio $number';
  }

  @override
  String widgetMinutesLeft(int minutes) {
    return 'Quedan $minutes min';
  }

  @override
  String get widgetUnderMinuteLeft => 'Queda menos de un minuto';

  @override
  String get analyticsTitle => 'Analítica de uso';

  @override
  String get analyticsBody =>
      'Nombres de pantalla más datos de app/dispositivo/sesión de Firebase; para todo el dispositivo, desactivada para invitados, Kids e incógnito';

  @override
  String get analyticsDisclosure =>
      'Cuando está activada y has iniciado sesión con un perfil que no es Kids, Hutatsu envía a Google Firebase los nombres de las pantallas de la app (por ejemplo, /settings) más los datos automáticos de app, dispositivo y sesión de Firebase. También envía etapas del embudo de la página de detalle (ver/reproducir/descargar/favorito, resultado, categoría de contenido, teléfono/TV, principal/episodio/página de detalle) solo como etiquetas fijas; las mismas etiquetas pueden aparecer como migas en informes de fallos. No se envían títulos, búsquedas, nombres o ID de cuenta ni ID de perfil. Invitados, perfiles Kids e incógnito siempre permanecen desactivados. Desactivarla detiene la recopilación posterior y borra los datos de Analytics en cola en este dispositivo; los datos ya enviados a Google no se pueden retirar desde la app. Activar la exclusión de informes de fallos también detiene estas etapas del embudo y las migas, y desactivar este interruptor también detiene las migas del embudo en los informes de fallos. Este interruptor controla Analytics y la supervisión del rendimiento, no informes de fallos ni notificaciones.';

  @override
  String get appCheckTitle =>
      'Comprobación de integridad de la app (modo de supervisión)';

  @override
  String get appCheckBody =>
      'Firebase App Check verifica que esta es una app Hutatsu genuina; solo supervisa, nunca bloquea funciones';

  @override
  String get appCheckDisclosure =>
      'Cuando has iniciado sesión con un perfil que no es Kids y el modo incógnito está desactivado, Hutatsu pide a Google Firebase App Check que verifique que las solicitudes provienen de una copia genuina y sin modificar de la app (Play Integrity en Android, App Attest/DeviceCheck en iOS). Es solo un modo de supervisión: nada se bloquea y, si la verificación falla, la app sigue funcionando como siempre. No se envían títulos, búsquedas ni ID de cuenta o perfil. Los invitados, los perfiles Kids y el modo incógnito nunca lo inician; si cambias a uno de ellos después de que haya empezado, Hutatsu deja de solicitar tokens nuevos hasta que vuelvas o reinicies la app. En Apple TV no está disponible y permanece desactivado.';

  @override
  String get performanceTitle => 'Supervisión del rendimiento';

  @override
  String get performanceBody =>
      'Trazas de tiempo estáticas de inicio y renderizado de pantalla; mismo interruptor que Analytics, desactivado para invitados, Kids e incógnito';

  @override
  String get performanceDisclosure =>
      'Cuando inicias sesión con un perfil que no es Kids, el modo incógnito está desactivado y el interruptor de Analytics de arriba está activado, Hutatsu envía a Google Firebase Performance Monitoring trazas de tiempo solo con nombres estáticos (inicio de la app y renderizado de pantalla) más los datos automáticos de rendimiento de la app y el dispositivo de Firebase. La supervisión automática de solicitudes de red está desactivada, y no se envían títulos, búsquedas, URL, ID de cuenta o perfil ni atributos personalizados. Los invitados, los perfiles Kids, el modo incógnito y desactivar el interruptor de Analytics lo mantienen siempre desactivado; cambiar a uno de ellos detiene la recopilación y descarta cualquier traza en curso, pero los datos ya enviados a Google no se pueden retirar desde la app. En Apple TV no está disponible y permanece desactivado.';

  @override
  String get sourceTransparencyTitle => 'Fuentes y calidad';

  @override
  String get sourceTransparencyBody =>
      'Lo que informa cada fuente para este episodio. Desconocido significa que aún no se ha comprobado, no que falte.';

  @override
  String get checkSources => 'Comprobar fuentes';

  @override
  String get checkingSources => 'Comprobando fuentes…';

  @override
  String get sourceAvailable => 'Disponible';

  @override
  String get sourceUnavailable => 'No disponible';

  @override
  String get sourceHealthUnknown => 'Aún no comprobado';

  @override
  String get sourceResponding => 'Responde';

  @override
  String get sourceRespondingSlowly => 'Responde lentamente';

  @override
  String get sourceSkipped => 'Omitido por ahora';

  @override
  String get sourceRateLimited => 'Límite de velocidad: inténtalo más tarde';

  @override
  String get sourceQualityUnknown => 'Calidad desconocida';

  @override
  String sourceQualityList(String qualities) {
    return 'Calidad: $qualities';
  }

  @override
  String get sourceSubtitlesUnknown => 'Subtítulos desconocidos';

  @override
  String get sourceSubtitlesNone => 'Sin subtítulos informados';

  @override
  String sourceSubtitlesList(String languages) {
    return 'Subtítulos: $languages';
  }

  @override
  String get lastSuccessfulSource => 'Última fuente exitosa';

  @override
  String lastSuccessfulSourceValue(String name, String time) {
    return '$name · $time';
  }

  @override
  String lastSuccessfulSourceQuality(String name, String quality, String time) {
    return '$name · $quality · $time';
  }

  @override
  String get sourceTransparencyEmpty => 'Aún no hay fuentes para mostrar';

  @override
  String sourceTransparencyRetryAt(String time) {
    return 'Inténtalo de nuevo después de $time';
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
    return 'Comprobado $time';
  }

  @override
  String get detailHandoffOffer =>
      'Continúa donde lo dejaste en tu otro dispositivo';

  @override
  String get detailHandoffFromTv => 'Desde tu TV';

  @override
  String get detailHandoffFromPhone => 'Desde tu teléfono';

  @override
  String get detailHandoffOpen => 'Abrir';

  @override
  String get detailHandoffConflict =>
      'Ambos dispositivos guardaron un punto distinto. ¿Cuál debe ganar?';

  @override
  String get detailHandoffKeepMine => 'Usar este dispositivo';

  @override
  String get detailHandoffKeepOther => 'Usar el otro dispositivo';

  @override
  String get webtoonPageGap => 'Espacio entre páginas webtoon';

  @override
  String get findInChapter => 'Buscar en el capítulo';

  @override
  String get findInChapterHint => 'Buscar en este capítulo…';

  @override
  String get findInChapterNoResults => 'Sin resultados en este capítulo';

  @override
  String findInChapterResults(int count) {
    return '$count resultados';
  }

  @override
  String get plugins => 'Complementos';

  @override
  String get pluginsSubtitle =>
      'Instala y gestiona complementos para este perfil';

  @override
  String get pluginNotRunningYet =>
      'Los complementos instalados aún no se ejecutan. La ejecución llegará en una actualización posterior; instalar solo registra y verifica el complemento.';

  @override
  String get pluginInstalledEmpty => 'Aún no hay complementos instalados.';

  @override
  String get pluginOfficialRepo => 'Repositorio oficial de Hutatsu';

  @override
  String get pluginOfficialRepoSubtitle => 'Plugins publicados por Hutatsu';

  @override
  String get pluginAddFromIndex => 'Añadir desde un índice';

  @override
  String get pluginSideload => 'Instalar manualmente';

  @override
  String get pluginIndexUrlLabel => 'URL del índice (https)';

  @override
  String get pluginFetchIndex => 'Obtener índice';

  @override
  String get pluginChooseFromIndex => 'Elige un complemento';

  @override
  String get pluginManifestPasteLabel =>
      'Pega el manifiesto del complemento (JSON)';

  @override
  String get pluginExpectedHashLabel => 'Hash SHA-256 esperado';

  @override
  String get pluginSideloadWarning =>
      'Las instalaciones manuales vienen de fuera de cualquier índice. Continúa solo si confías en la fuente y el hash coincide con el del editor.';

  @override
  String get pluginSideloadAck => 'Entiendo el riesgo de la instalación manual';

  @override
  String get pluginConsentTitle => 'Permisos del complemento';

  @override
  String get pluginConsentBody =>
      'Este complemento pide los permisos siguientes. Los permisos sensibles necesitan tu aprobación explícita, uno por uno.';

  @override
  String get pluginSensitive => 'Sensible';

  @override
  String get pluginUpdateConsentAck =>
      'Entiendo que esta actualización cambia el complemento y sus permisos, y se desactivará para todos los perfiles.';

  @override
  String get pluginEnableForProfile => 'Activado para este perfil';

  @override
  String get pluginDisabled => 'Desactivado';

  @override
  String get pluginUninstallTitle => '¿Desinstalar el complemento?';

  @override
  String get pluginUninstallBody =>
      'Se eliminarán el complemento, su artefacto verificado y sus interruptores por perfil.';

  @override
  String get pluginProvenanceOfficial => 'Índice oficial';

  @override
  String get pluginProvenanceCommunity => 'Índice comunitario';

  @override
  String get pluginProvenanceSideload => 'Instalación manual';

  @override
  String get pluginKindExtension => 'Extensión';

  @override
  String get pluginKindPlayer => 'Reproductor';

  @override
  String get pluginKindReader => 'Lector';

  @override
  String get pluginKindMetadata => 'Metadatos';

  @override
  String get pluginKindSync => 'Sincronización';

  @override
  String get pluginCapCatalogProvide => 'Proporcionar catálogo';

  @override
  String get pluginCapSearchProvide => 'Proporcionar búsqueda';

  @override
  String get pluginCapMediaResolve => 'Resolver URL de medios';

  @override
  String get pluginCapPlaybackProvide => 'Proporcionar reproducción';

  @override
  String get pluginCapSubtitleProvide => 'Proporcionar subtítulos';

  @override
  String get pluginCapChapterProvide => 'Proporcionar capítulos';

  @override
  String get pluginCapPageProvide => 'Proporcionar páginas';

  @override
  String get pluginCapTtsProvide => 'Proporcionar texto a voz';

  @override
  String get pluginCapDictionaryProvide => 'Proporcionar diccionario';

  @override
  String get pluginCapReadingModeProvide => 'Proporcionar modos de lectura';

  @override
  String get pluginCapMetadataProvide => 'Proporcionar metadatos';

  @override
  String get pluginCapSyncRead => 'Leer datos de sincronización';

  @override
  String get pluginCapSyncWrite => 'Escribir datos de sincronización';

  @override
  String get pluginCapTrackerSyncProvide => 'Sincronizar con rastreadores';

  @override
  String get pluginCapBackupProvide => 'Proporcionar copia de seguridad';

  @override
  String get pluginCapNetworkFetch => 'Obtener datos de la red';

  @override
  String get pluginCapOwnStorage => 'Usar su propio almacenamiento';

  @override
  String get pluginCapDownloadWrite => 'Escribir descargas';

  @override
  String get pluginCapNotificationShow => 'Mostrar notificaciones';

  @override
  String get pluginKidsBlocked =>
      'Los complementos no están disponibles para perfiles infantiles.';

  @override
  String get pluginIncognitoBlocked =>
      'Los complementos no se pueden instalar ni activar en modo incógnito.';

  @override
  String get pluginIdentityBlocked =>
      'Tu perfil aún no se ha cargado, así que los complementos no están disponibles.';

  @override
  String get pluginAdultToggleNeeded =>
      'Este complemento es para adultos. Activa primero los interruptores 18+ en Privacidad.';

  @override
  String get pluginHashMismatch =>
      'El archivo descargado no coincide con su hash SHA-256, así que no se instaló nada.';

  @override
  String get pluginFetchFailed =>
      'No se pudo llegar a la fuente del complemento. No se cambió nada.';

  @override
  String get pluginIndexInvalid =>
      'Ese índice no es un índice de complementos válido. No se instaló nada.';

  @override
  String get pluginManifestInvalid =>
      'Ese manifiesto no es válido. No se instaló nada.';

  @override
  String get pluginAlreadyInstalled => 'Este complemento ya está instalado.';

  @override
  String get pluginNotInstalled => 'Este complemento no está instalado.';

  @override
  String get pluginTooMany =>
      'Hay demasiados complementos instalados. Desinstala uno primero.';

  @override
  String get pluginInstalledBadge => 'Instalado';

  @override
  String get pluginUpdateBadge => 'Actualización disponible';

  @override
  String get pluginDetailManifestHash => 'SHA-256 del manifiesto';

  @override
  String get pluginDetailArtifactHash => 'SHA-256 del artefacto';

  @override
  String get pluginDetailEntryHash => 'SHA-256 de entrada (fijado)';

  @override
  String get pluginDetailIndexSource => 'Fuente del índice';

  @override
  String get pluginDetailAuthor => 'Autor';

  @override
  String get pluginUnknownAuthor => 'Desconocido';

  @override
  String get pluginNsfwBadge => '18+';

  @override
  String get pluginStoreCorrupt =>
      'Algunos registros de complementos guardados están dañados. La instalación, la actualización y la activación están en pausa, pero desactivar y desinstalar sigue funcionando.';

  @override
  String get pluginNoChange => 'Este complemento ya está actualizado.';

  @override
  String get pluginConsentNeeded =>
      'Aprueba cada permiso sensible para continuar.';

  @override
  String get pluginGateRejected =>
      'Las comprobaciones de seguridad rechazaron este complemento. No se cambió nada.';

  @override
  String get pluginVersionTooOld =>
      'Este complemento necesita una versión más nueva de Hutatsu.';

  @override
  String get pluginUrlRejected =>
      'Esa dirección no es una dirección https pública permitida.';

  @override
  String get pluginSideloadHashNeeded =>
      'La instalación manual necesita el hash SHA-256 exacto del editor.';

  @override
  String get pluginWorking => 'Trabajando…';

  @override
  String get pluginDetailVersion => 'Versión';

  @override
  String get pluginDetailKind => 'Tipo';

  @override
  String get pluginDetailSource => 'Fuente';

  @override
  String get pluginDisableAction => 'Desactivar';

  @override
  String get pluginDetailArtifactHost => 'Host del artefacto';

  @override
  String get pluginDetailEntryHost => 'Host de entrada';

  @override
  String get pluginDetailHomepage => 'Página principal';

  @override
  String get pluginDetailArtifactPath => 'Ruta del artefacto';

  @override
  String get pluginDetailEntryPath => 'Ruta de entrada';

  @override
  String get trailer => 'Tráiler';

  @override
  String get gallery => 'Galería';

  @override
  String get posterArtwork => 'Póster';

  @override
  String get backdropArtwork => 'Fondo';

  @override
  String get personalNotesTitle => 'Tus notas y valoración';

  @override
  String get personalLocalOnly =>
      'Solo en este dispositivo, solo para este perfil. Nunca se sincroniza ni se envía a ningún sitio.';

  @override
  String get personalRating => 'Tu valoración';

  @override
  String get personalNotRated => 'Aún sin valorar';

  @override
  String get personalNote => 'Nota';

  @override
  String get personalNoteEmpty =>
      'Aún no hay nota. Añade lo que quieras recordar de este título.';

  @override
  String get personalTags => 'Tus etiquetas';

  @override
  String get personalTagsHint =>
      'Separadas por comas, p. ej. favorito, volver a ver';

  @override
  String get personalEpisodeNotes => 'Notas de episodios';

  @override
  String get personalChapterNotes => 'Notas de capítulos';

  @override
  String get personalEdit => 'Editar notas y valoración';

  @override
  String get personalDeleteConfirm =>
      '¿Eliminar tu valoración, notas y etiquetas de este título? Solo se eliminarán de este perfil en este dispositivo.';

  @override
  String get statsPersonalTitle =>
      'Tus valoraciones y notas (todo el tiempo, este perfil)';

  @override
  String statsPersonalRated(int count) {
    return 'Títulos que valoraste: $count';
  }

  @override
  String statsPersonalAverage(String value) {
    return 'Tu valoración media: $value / 10';
  }

  @override
  String statsPersonalNotes(int count) {
    return 'Notas que escribiste: $count';
  }

  @override
  String get detailWatched => 'Visto';

  @override
  String get detailNotWatched => 'No visto';

  @override
  String get detailRead => 'Leído';

  @override
  String get detailNotRead => 'No leído';

  @override
  String get detailMute => 'Silenciar';

  @override
  String get detailUnmute => 'Activar sonido';

  @override
  String get detailPlayTrailer => 'Reproducir tráiler';

  @override
  String get detailPauseTrailer => 'Pausar tráiler';

  @override
  String get detailTrailerFullscreen => 'Abrir tráiler en pantalla completa';

  @override
  String detailRating(String value) {
    return 'Valoración $value';
  }

  @override
  String get detailRatingUnknown => 'Valoración desconocida';

  @override
  String get detailYearUnknown => 'Año desconocido';

  @override
  String get detailGenreUnknown => 'Género desconocido';

  @override
  String detailRatingValue(String value) {
    return 'Valoración $value';
  }

  @override
  String detailYearValue(String value) {
    return 'Año $value';
  }

  @override
  String detailGenresValue(String value) {
    return 'Géneros $value';
  }

  @override
  String get detailKidsBlockedTitle => 'No disponible para perfiles Kids';

  @override
  String get detailKidsBlockedBody =>
      'Este título está marcado para adultos, así que permanece oculto en un perfil Kids.';

  @override
  String get unwatchedOnly => 'Solo sin ver';

  @override
  String get unreadOnly => 'Solo sin leer';

  @override
  String get sortAscending => 'Orden ascendente';

  @override
  String get sortDescending => 'Orden descendente';

  @override
  String get previousSeason => 'Temporada anterior';

  @override
  String get nextSeason => 'Temporada siguiente';

  @override
  String get markAllWatched => 'Marcar todo como visto';

  @override
  String get markAllRead => 'Marcar todo como leído';

  @override
  String markAllWatchedQuestion(int count) {
    return '¿Marcar $count episodios como vistos?';
  }

  @override
  String markAllReadQuestion(int count) {
    return '¿Marcar $count capítulos como leídos?';
  }

  @override
  String bulkMarkSeasonWarning(int season) {
    return 'Esto marca todos los episodios disponibles de la temporada $season que aún no se han visto. Puedes deshacerlo desde el menú después, pero el progreso del tracker, si se sincronizó, no se deshará.';
  }

  @override
  String get bulkMarkListWarning =>
      'Esto marca todos los elementos disponibles de esta lista que aún no se han terminado. Puedes deshacerlo desde el menú después, pero el progreso del tracker, si se sincronizó, no se deshará.';

  @override
  String get undoBulkMark => 'Deshacer marcado masivo';

  @override
  String get bulkMarkUndone => 'Marcado masivo deshecho';

  @override
  String get undoBulkMarkUnavailable =>
      'Deshacer ya no está disponible para ese marcado';

  @override
  String get allEpisodesWatched => 'Todos los episodios vistos';

  @override
  String get allChaptersRead => 'Todos los capítulos leídos';

  @override
  String get remoteConfigTitle => 'Configuración remota';

  @override
  String get remoteConfigDisclosure =>
      'Hutatsu puede descargar indicadores de funciones e interruptores de emergencia no personales (por ejemplo, un interruptor de mantenimiento) desde Firebase Remote Config. No se envían datos de cuenta, perfil, títulos ni búsquedas, y nada está dirigido a ti personalmente. La descarga solo ocurre con un perfil adulto con sesión iniciada y el modo incógnito desactivado; invitado, Niños e incógnito nunca descargan. Firebase recibe la instalación de la app y los datos básicos del dispositivo necesarios para servir la configuración. Desactívalo para detener las descargas en este dispositivo: la app usará valores locales seguros. Volver a activarlo requiere un perfil adulto con sesión iniciada. Este interruptor solo controla Remote Config, no los informes de fallos ni las notificaciones.';

  @override
  String get remoteConfigStatusActive => 'Activo: comprobado para este perfil';

  @override
  String get remoteConfigStatusClosed =>
      'Desactivado ahora: valores locales en uso';

  @override
  String get remoteConfigStatusFetching => 'Buscando actualizaciones…';

  @override
  String get remoteConfigStatusFailed =>
      'No se pudo descargar: valores locales en uso';

  @override
  String get remoteConfigStatusUnsupported =>
      'No disponible en este dispositivo';

  @override
  String get crashReportsTitle => 'Informes de fallos';

  @override
  String get crashReportsDisclosure =>
      'Si Hutatsu se cierra o sufre un error grave, se envía un informe a Google Firebase Crashlytics solo con el tipo de error, la traza, la versión de la app, el modelo del dispositivo y el sistema, y contexto estático como el nombre de la pantalla actual y el modo de contenido. No se envían títulos, búsquedas, URL ni ID de cuenta o perfil. Solo se informa con un perfil adulto con sesión iniciada y el modo incógnito desactivado; invitado, Niños e incógnito nunca informan. Desactívalo para detener los informes en este dispositivo y borrar los no enviados; los ya enviados no se pueden retirar. Reactivarlo necesita un perfil adulto con sesión iniciada. Este interruptor controla solo los informes de fallos.';

  @override
  String get crashReportsStatusActive => 'Activo — informa para este perfil';

  @override
  String get crashReportsStatusClosed =>
      'Desactivado ahora — no se informa nada';

  @override
  String get crashReportsStatusFailed =>
      'No se pudo iniciar — no se informa nada';

  @override
  String get crashReportsStatusUnsupported =>
      'No disponible en este dispositivo';

  @override
  String get pushNotificationsTitle => 'Notificaciones push';

  @override
  String get pushNotificationsDisclosure =>
      'Hutatsu puede recibir notificaciones de difusión (noticias y novedades) mediante Firebase Cloud Messaging. Este dispositivo se suscribe a un tema general de anuncios; no se envían datos de cuenta, perfil, títulos ni búsquedas, y las notificaciones no están dirigidas a ti personalmente. Firebase recibe la instalación de la app y los datos básicos del dispositivo necesarios para entregar las notificaciones. La suscripción solo ocurre con un perfil adulto con sesión iniciada y el modo incógnito desactivado; invitado, Niños e incógnito nunca se suscriben, y cambiar a ellos cancela la suscripción de este dispositivo y elimina su token de notificaciones. Desactívalo para detener las notificaciones de difusión en este dispositivo. Volver a activarlo necesita un perfil adulto con sesión iniciada. Este interruptor controla solo las notificaciones de difusión, no las alertas de episodios, los informes de fallos ni Remote Config.';

  @override
  String get pushNotificationsStatusActive =>
      'Activo — suscrito para este perfil';

  @override
  String get pushNotificationsStatusClosed =>
      'Desactivado ahora — sin suscripción';

  @override
  String get pushNotificationsStatusPermissionDenied =>
      'Bloqueado — el permiso de notificaciones está denegado en los ajustes del sistema';

  @override
  String get pushNotificationsStatusFailed =>
      'No se pudo iniciar — sin suscripción';

  @override
  String get pushNotificationsStatusUnsupported =>
      'No disponible en este dispositivo';

  @override
  String get releaseScheduleTitle => 'Calendario de estreno';

  @override
  String get releaseScheduleUnknown =>
      'Aún no hay un calendario de estreno confirmado de la fuente.';

  @override
  String releaseScheduleNext(int episode, String when) {
    return 'Episodio $episode · $when';
  }

  @override
  String releaseScheduleIn(String countdown) {
    return 'en $countdown';
  }

  @override
  String get releaseScheduleReleased =>
      'Ya se estrenó: aún no se conoce el próximo calendario.';

  @override
  String releaseScheduleSource(String source) {
    return 'Fuente: $source';
  }

  @override
  String get releaseScheduleStale =>
      'Estos datos del calendario pueden estar desactualizados.';

  @override
  String get releaseScheduleFreshnessUnknown =>
      'No se sabe qué tan actualizado está este calendario.';

  @override
  String get releaseScheduleNotify => 'Avísame al estrenarse';

  @override
  String get releaseScheduleNotifyOn =>
      'Notificación de estreno activada para este perfil.';

  @override
  String get releaseScheduleNotifyOff => 'Notificación de estreno desactivada.';

  @override
  String get releaseScheduleNotifyUnavailable =>
      'Inicia sesión con un perfil que no sea infantil y sin incógnito para recibir notificaciones de estreno.';

  @override
  String get releaseScheduleGenericTitle => 'Un episodio suscrito ya salió';

  @override
  String releaseScheduleBody(int episode) {
    return 'El episodio $episode ya salió';
  }

  @override
  String becauseYouWatched(String title, String genres) {
    return 'Porque viste $title · $genres';
  }

  @override
  String becauseYouRead(String title, String genres) {
    return 'Porque leíste $title · $genres';
  }

  @override
  String get statsBusiestDay => 'Día más activo';

  @override
  String get statsFavoriteWeekday => 'Día favorito de la semana';

  @override
  String get statsAveragePerActiveDay => 'Promedio por día activo';

  @override
  String statsActiveDays(int count) {
    return 'Días activos: $count';
  }

  @override
  String get statsPrevPeriodTitle =>
      'Comparado con el mismo tramo del periodo anterior';

  @override
  String statsPrevDeltaPercent(String percent) {
    return '$percent% tiempo total acreditado (registrado + estimado) hasta ahora, frente al mismo tramo del periodo anterior';
  }

  @override
  String get statsPrevNoComparison =>
      'Aún no hay tiempo acreditado en el mismo tramo del periodo anterior para comparar.';

  @override
  String statsPrevRecorded(String duration) {
    return 'Mismo tramo del periodo anterior, tiempo registrado: $duration';
  }

  @override
  String statsPrevEstimated(String duration) {
    return 'Mismo tramo del periodo anterior, tiempo estimado: $duration';
  }

  @override
  String statsPrevEpisodes(int count) {
    return 'Mismo tramo del periodo anterior, episodios terminados: $count';
  }

  @override
  String statsPrevChapters(int count) {
    return 'Mismo tramo del periodo anterior, capítulos terminados: $count';
  }

  @override
  String get statsMonthlyTrend => 'Últimos 6 meses (mes actual hasta ahora)';

  @override
  String statsTrendMonthLabel(String month, String recorded, String estimated) {
    return '$month: registrado $recorded, estimado $estimated';
  }

  @override
  String get statsTopGenres => 'Géneros principales';

  @override
  String get statsTopTitles => 'Títulos principales';

  @override
  String get statsKidsGateNote =>
      'Perfil Kids: solo cuentan los títulos verificados como no para adultos. Los títulos para adultos y sin verificar se excluyen, el historial del dispositivo se oculta y compartir está desactivado.';

  @override
  String statsKidsExcluded(int count) {
    return 'Se excluyeron $count registros adultos o no verificados de este periodo.';
  }

  @override
  String get statsIncognitoNote =>
      'El modo incógnito está activado: estas cifras son de antes del modo incógnito, no se registra nada nuevo y compartir está desactivado.';

  @override
  String get echoSleepEndOfTrack => 'Fin de la pista';

  @override
  String get echoEq => 'Ecualizador';

  @override
  String get echoEqFlat => 'Plano';

  @override
  String get echoEqBass => 'Graves';

  @override
  String get echoEqVocal => 'Voz';

  @override
  String get echoEqBright => 'Brillante';

  @override
  String get echoEqPodcast => 'Pódcast';

  @override
  String get echoEqNight => 'Noche';

  @override
  String get echoCrossfade => 'Fundido cruzado';

  @override
  String echoCrossfadeSeconds(int count) {
    return '$count s';
  }

  @override
  String get echoGapless => 'Sin pausa';

  @override
  String get echoReplayGain => 'Normalización de volumen';

  @override
  String get echoLoudnessIntegrated => 'Sonoridad integrada';

  @override
  String get echoLoudnessTruePeak => 'Pico verdadero';

  @override
  String get echoLoudnessRange => 'Rango de sonoridad';

  @override
  String echoSleepRemaining(String time) {
    return 'Dormir en $time';
  }

  @override
  String get ratingUpper => 'VALORACIÓN';

  @override
  String get sortHighestRated => 'Mejor valorados';

  @override
  String get searchRatingUnknownNote =>
      'algunos resultados no tienen valoración';

  @override
  String get profileEditProfile => 'Editar perfil';

  @override
  String get profileKidsProfile => 'Perfil infantil';

  @override
  String get profileAddBio => 'Añade una biografía';

  @override
  String get profileInProgress => 'En curso';

  @override
  String get profileRemote => 'Control remoto';

  @override
  String get profileRemoteHint => 'Controla tu TV con este teléfono';

  @override
  String profileSwitchProfile(String name) {
    return 'Cambiar perfil: $name';
  }

  @override
  String profileAvatarSemantics(String name) {
    return 'Avatar de $name';
  }

  @override
  String get profileMyListHint => 'Abre tu lista guardada';

  @override
  String get profileHistoryHint =>
      'Abre tu historial de visualización y lectura';

  @override
  String get profileChooseAvatar => 'Elegir avatar';

  @override
  String get profileChangeAvatar => 'Cambiar avatar';

  @override
  String get profileRemoveAvatar => 'Eliminar avatar';

  @override
  String get profileAvatarLabel => 'Avatar del perfil';

  @override
  String get profilePhotoFromGallery => 'Foto de la galería';

  @override
  String get profilePhotoFromGallerySubtitle =>
      'Elige una imagen en este dispositivo';

  @override
  String get profileAnimatedGifFile => 'Archivo GIF animado';

  @override
  String get profileAnimatedGifFileSubtitle =>
      'Elige un GIF en este dispositivo';

  @override
  String get profileSearchGifs => 'Buscar GIF';

  @override
  String get profileSearchGifsSubtitle =>
      'Encuentra un avatar animado en línea';

  @override
  String get profileAddProfile => 'Añadir perfil';

  @override
  String get profileNewProfile => 'Nuevo perfil';

  @override
  String get profileUploading => 'Subiendo…';

  @override
  String get profileBio => 'Biografía';

  @override
  String get profileBioHint => 'Añade una biografía breve';

  @override
  String get profileBioTooLong => 'La biografía es demasiado larga';

  @override
  String get profileCover => 'Portada del perfil';

  @override
  String get profileCoverSubtitle => 'Imagen opcional para tu perfil';

  @override
  String get profileAddCover => 'Añadir portada';

  @override
  String get profileChangeCover => 'Cambiar portada';

  @override
  String get profileRemoveCover => 'Eliminar portada';

  @override
  String get profileKidsSubtitle =>
      'Ocultar títulos del catálogo clasificados para adultos';

  @override
  String get profileUsePrimarySources => 'Usar fuentes principales';

  @override
  String get profileUsePrimarySourcesOnSubtitle =>
      'Comparte las fuentes del perfil principal. Solo él puede añadirlas o eliminarlas.';

  @override
  String get profileUsePrimarySourcesOffSubtitle =>
      'Este perfil mantiene su propia lista de fuentes, que empieza vacía.';

  @override
  String get profileKidsDisclaimer =>
      'Los perfiles infantiles ocultan los títulos del catálogo clasificados para adultos solo cuando hay clasificaciones disponibles. Esto no es un control parental.';

  @override
  String get profileDeleteProfile => 'Eliminar perfil';

  @override
  String get profileLockRequiredSubtitle =>
      'Se requiere un PIN para abrir este perfil';

  @override
  String get profileCouldNotUpdateAccountName =>
      'No se pudo actualizar el nombre de la cuenta';

  @override
  String get profileCouldNotUpdateProfileName =>
      'No se pudo actualizar el nombre del perfil';

  @override
  String get profileCouldNotRestoreAccountName =>
      'No se pudo restaurar el nombre de la cuenta; comprueba tu conexión';

  @override
  String get profileSavedOnDeviceSyncRetry =>
      'Guardado en este dispositivo; la sincronización en la nube lo reintentará.';

  @override
  String get profileGifTooLarge =>
      'Este GIF es demasiado grande para optimizarlo de forma segura. Prueba con un archivo más pequeño.';

  @override
  String get profileGifProcessFailed =>
      'No se pudo procesar ni subir este GIF. Prueba con un archivo más pequeño o comprueba tu conexión.';

  @override
  String get profileGifReadFailed => 'No se pudo leer ese archivo GIF.';

  @override
  String get profilePhotoUploadFailed => 'No se pudo subir la foto';

  @override
  String get profileCoverSignIn => 'Inicia sesión para subir una portada';

  @override
  String get profileCoverUploadFailed =>
      'No se pudo subir la portada. Prueba con otra imagen.';

  @override
  String get profileActionChangeAvatar => 'cambiar un avatar de perfil';

  @override
  String get profileActionUploadAvatar => 'subir un avatar de perfil';

  @override
  String get profileActionUploadCover => 'subir una portada de perfil';

  @override
  String get downloadStorageBudget => 'Presupuesto de almacenamiento';

  @override
  String get downloadBudgetNoLimit => 'Sin límite';

  @override
  String get downloadSkipsWatched =>
      'Se omiten los episodios vistos y descargados';

  @override
  String downloadBudgetTrimmed(int count) {
    return '$count excluidos por el presupuesto';
  }

  @override
  String get downloadBlockedKids =>
      'Las descargas por lotes están desactivadas para perfiles infantiles en este título';

  @override
  String get downloadBlockedAdult =>
      'Activa los títulos para adultos en Ajustes para descargar este título por lotes';

  @override
  String downloadNextVolume(int volume, int count) {
    return 'Volumen $volume · $count capítulos';
  }

  @override
  String get pluginKindDownload => 'Descargas';

  @override
  String get pluginCapDownloadPolicyProvide =>
      'Proporcionar política de descargas';

  @override
  String get pluginExecutorTitle => 'Ejecutor de extensión';

  @override
  String get pluginExecutorDeclarativeOnly =>
      'Solo declarativo: Hutatsu interpreta un plan verificado; nunca se ejecuta código de terceros.';

  @override
  String get pluginExecutorStatusIdle => 'En espera';

  @override
  String get pluginExecutorStatusRunning => 'En curso';

  @override
  String get pluginExecutorStatusSucceeded => 'Completado';

  @override
  String get pluginExecutorStatusFailed => 'Falló';

  @override
  String get pluginExecutorStatusBlocked => 'Bloqueado';

  @override
  String get pluginExecutorLastOperation => 'Última operación';

  @override
  String get pluginExecutorOperationSearch => 'Buscar';

  @override
  String get pluginExecutorOperationDetail => 'Detalle';

  @override
  String get pluginExecutorOperationEpisodes => 'Episodios';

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
  String get pluginKindCast => 'Transmitir';

  @override
  String get pluginCapCastProvide => 'Proporcionar transmisión';

  @override
  String get suggestedRepoRateLimited => 'Límite de velocidad (429)';

  @override
  String get suggestedRepoBlocked => 'Bloqueado';

  @override
  String get fineSpeed => 'Velocidad fina';

  @override
  String get audioEqualizer => 'Ecualizador';

  @override
  String get eqPresetFlat => 'Plano';

  @override
  String get eqPresetBass => 'Graves';

  @override
  String get eqPresetVoice => 'Voz';

  @override
  String get eqPresetTreble => 'Agudos';

  @override
  String get eqPresetNight => 'Noche';

  @override
  String get eqPresetAnime => 'Anime';

  @override
  String get eqPresetCustom => 'Personalizado';

  @override
  String get abRepeat => 'Repetición A–B';

  @override
  String get abRepeatOff => 'Repite un tramo elegido de este episodio.';

  @override
  String get abRepeatStartSet => 'Inicio fijado';

  @override
  String get abRepeatSetStart => 'Fijar inicio (A)';

  @override
  String get abRepeatSetEnd => 'Fijar fin (B)';

  @override
  String get abRepeatClear => 'Borrar repetición';

  @override
  String abRepeatLoops(int count) {
    return '$count repeticiones';
  }

  @override
  String get managedExtensions => 'Extensiones gestionadas';

  @override
  String get managedExtensionsDesc =>
      'Extensiones oficiales de Hutatsu y de la comunidad en un solo catálogo.';

  @override
  String get managedExtensionsOfficial => 'Oficial';

  @override
  String get managedExtensionsCommunity => 'Comunidad';

  @override
  String get managedExtensionsSearch => 'Buscar extensiones';

  @override
  String get managedExtensionsOfficialNote =>
      'Las extensiones oficiales por sitio se gestionan automáticamente. No tienes que introducir nada.';

  @override
  String get managedExtensionsCommunityNote =>
      'Las extensiones de la comunidad no se instalan automáticamente. Elige qué descargar e instalar desde esta aplicación.';

  @override
  String get managedExtensionsUnavailable =>
      'Las extensiones no están disponibles para este perfil o modo.';

  @override
  String get managedExtensionsIndexUnavailable =>
      'El índice de extensiones gestionadas aún no está disponible. No se ha instalado nada automáticamente.';

  @override
  String get managedExtensionsNoMatches =>
      'Ninguna extensión coincide con tu búsqueda o filtro.';

  @override
  String get managedExtensionsManagedAutomatically =>
      'Gestionada automáticamente';

  @override
  String get managedExtensionsUnverified => 'Sin verificar';

  @override
  String get managedExtensionsAdult => '18+';

  @override
  String get managedExtTitle => 'Extensiones gestionadas';

  @override
  String managedExtHubCount(int count) {
    return '$count fuentes de extensiones';
  }

  @override
  String get managedExtBlocked =>
      'Las extensiones no están disponibles para este perfil.';

  @override
  String get managedExtOffline =>
      'Sin conexión: se muestra el último catálogo conocido. Las instalaciones nuevas están en pausa.';

  @override
  String get managedExtNotPublished =>
      'El índice de extensiones gestionadas aún no está publicado.';

  @override
  String get managedExtEmpty => 'Aún no hay fuentes de extensiones aquí.';

  @override
  String get managedExtOfficial => 'Oficial · gestión automática';

  @override
  String get managedExtUnverified => 'Comunidad · sin verificar';

  @override
  String get managedExtOfficialFilter => 'Oficial';

  @override
  String get managedExtCommunityFilter => 'Comunidad';

  @override
  String get managedExtOfficialSection =>
      'Oficial por sitio — gestión automática, nada que introducir';

  @override
  String get managedExtCommunitySection =>
      'Comunidad — sin verificar, instálalo solo tú';

  @override
  String get managedExtAutoManaged => 'Se gestiona automáticamente';

  @override
  String get managedExtNotInstalled => 'No instalado';

  @override
  String get managedExtEnabled => 'Activado';

  @override
  String get managedExtDisabled => 'Desactivado';

  @override
  String get managedExtInstalling => 'Instalando…';

  @override
  String get managedExtFailed => 'La instalación falló';

  @override
  String get managedExtHealthUnknown => 'Estado desconocido';

  @override
  String get managedExtHealthHealthy => 'Correcto';

  @override
  String get managedExtHealthDegraded => 'Degradado';

  @override
  String get managedExtHealthDown => 'Caído';

  @override
  String get managedExtHealthBlocked => 'Bloqueado';

  @override
  String get managedExtSelectInstall =>
      'Pulsa OK para instalarlo tú (sin verificar)';

  @override
  String get managedExtSelectUpdate => 'Pulsa OK para actualizarlo tú';

  @override
  String get managedExtSelectRetry => 'Pulsa OK para reintentarlo';

  @override
  String get managedExtSelectEnable => 'Pulsa OK para activar';

  @override
  String get managedExtSelectDisable => 'Pulsa OK para desactivar';

  @override
  String get managedExtInconsistent =>
      'Fuente inconsistente — acciones desactivadas';

  @override
  String get managedExtDetailTitle => 'Detalles de la extensión';

  @override
  String get managedExtDetailSelect => 'Pulsa OK para ver detalles y permisos';

  @override
  String get managedExtTrust => 'Confianza';

  @override
  String get managedExtSourceId => 'ID de la fuente';

  @override
  String get managedExtSiteId => 'ID del sitio';

  @override
  String get managedExtIndexHost => 'Host del índice';

  @override
  String get managedExtIndexUrl => 'URL del índice';

  @override
  String get managedExtAdultContent => 'Contenido para adultos (18+)';

  @override
  String get managedExtAutoUpdate => 'Actualizaciones automáticas';

  @override
  String get managedExtManualOnly => 'Solo instalación manual';

  @override
  String get managedExtRefreshHours => 'Intervalo de actualización (horas)';

  @override
  String get managedExtPermissions => 'Permisos';

  @override
  String get managedExtPermissionsUnknown =>
      'Permisos desconocidos: no se ha declarado a qué puede acceder esta extensión. La instalación está bloqueada hasta conocerlos.';

  @override
  String get managedExtPermissionsNone => 'Sin permisos declarados.';

  @override
  String get managedExtPermissionSensitive => 'Sensible';

  @override
  String get managedExtSensitiveWarning =>
      'Advertencia: esta extensión solicita permisos sensibles, marcados abajo. Necesitan tu aprobación explícita.';

  @override
  String get managedExtCommunityWarning =>
      'Extensión de la comunidad, sin verificar. Hutatsu no la ha revisado. Instálala solo si confías en su fuente.';

  @override
  String get managedExtOfficialNote =>
      'Extensión oficial por sitio, verificada por Hutatsu y gestionada automáticamente. Nada que introducir.';

  @override
  String get managedExtActionInstall => 'Instalarla tú mismo (sin verificar)';

  @override
  String get managedExtActionUpdate => 'Actualizarla tú mismo';

  @override
  String get managedExtActionRetry => 'Reintentar la instalación';

  @override
  String get managedExtActionEnable => 'Activar';

  @override
  String get managedExtActionDisable => 'Desactivar';

  @override
  String get managedExtPermCatalogProvide => 'Proporcionar catálogo';

  @override
  String get managedExtPermSearchProvide => 'Proporcionar búsqueda';

  @override
  String get managedExtPermMediaResolve => 'Resolver enlaces multimedia';

  @override
  String get managedExtPermPlaybackProvide => 'Proporcionar reproducción';

  @override
  String get managedExtPermSubtitleProvide => 'Proporcionar subtítulos';

  @override
  String get managedExtPermChapterProvide => 'Proporcionar capítulos';

  @override
  String get managedExtPermPageProvide => 'Proporcionar páginas';

  @override
  String get managedExtPermTtsProvide => 'Texto a voz (lee tu texto actual)';

  @override
  String get managedExtPermDictionaryProvide =>
      'Diccionario (ve las palabras que consultas)';

  @override
  String get managedExtPermReadingModeProvide =>
      'Modos de lectura (ve lo que lees)';

  @override
  String get managedExtPermMetadataProvide => 'Proporcionar metadatos';

  @override
  String get managedExtPermSyncRead => 'Leer tus datos de sincronización';

  @override
  String get managedExtPermSyncWrite => 'Escribir tus datos de sincronización';

  @override
  String get managedExtPermTrackerSyncProvide =>
      'Sincronizar con trackers (estado)';

  @override
  String get managedExtPermBackupProvide =>
      'Acceso a copias de seguridad (cifradas)';

  @override
  String get managedExtPermNetworkFetch => 'Acceso a la red';

  @override
  String get managedExtPermOwnStorage => 'Almacenamiento propio';

  @override
  String get managedExtPermDownloadWrite => 'Escribir descargas';

  @override
  String get managedExtPermDownloadPolicyProvide =>
      'Download policy (queue and budget, can only tighten)';

  @override
  String get managedExtPermNotificationPolicyProvide =>
      'Notification policy (triggers and quiet hours)';

  @override
  String get managedExtPermNotificationShow => 'Mostrar notificaciones';

  @override
  String get managedExtPermCastProvide =>
      'Enviar a dispositivos (medios y título)';

  @override
  String get managedExtPermLockPolicyProvide =>
      'Política de bloqueo del perfil (solo endurecer)';

  @override
  String get pluginInstallBannerTitle => 'Extensiones gestionadas';

  @override
  String get pluginInstallBannerBody =>
      'Hutatsu solo interpreta entradas declarativas verificadas por hash. Nunca se ejecuta código de terceros. Las extensiones permanecen desactivadas hasta activarse por perfil, y la instalación está cerrada para perfiles infantiles e incógnito.';

  @override
  String get detailSubtitleMatrixTitle => 'Idiomas de subtítulos';

  @override
  String detailSubtitleMatrixKnown(int known, int total) {
    return '$known de $total episodios comprobados';
  }

  @override
  String get detailSubtitleMatrixNote =>
      'Los idiomas aparecen cuando la fuente de un episodio se ha resuelto o el episodio se ha descargado. Los episodios no comprobados son desconocidos, no sin subtítulos.';

  @override
  String get detailSubtitleFavourite => 'Idioma de subtítulos favorito';

  @override
  String get detailSubtitleNoFavourite => 'Sin favorito';

  @override
  String detailSubtitleOnlyFavourite(String language) {
    return 'Solo episodios que se sabe que tienen $language';
  }

  @override
  String get detailSubtitleOnlyFavouriteGeneric =>
      'Solo episodios con mi idioma favorito';

  @override
  String get detailSubtitleLanguageUnknown => 'Idioma desconocido';

  @override
  String get detailSubtitleNoneKnown =>
      'Sin pista de subtítulos en la fuente comprobada';

  @override
  String detailSubtitleNoFavouriteEpisodes(String language) {
    return 'Aún ningún episodio comprobado tiene subtítulos en $language';
  }

  @override
  String get managedExtIndexLive =>
      'El catálogo está actualizado desde el índice principal.';

  @override
  String get managedExtIndexMirror =>
      'Índice principal inaccesible: catálogo desde el espejo de respaldo.';

  @override
  String get managedExtIndexCache =>
      'Sin conexión: último catálogo verificado guardado en este dispositivo.';

  @override
  String get managedExtIndexBundled =>
      'Sin conexión: catálogo incluido con la aplicación.';

  @override
  String get managedExtIndexAllFailed =>
      'No se pudo cargar el catálogo de extensiones desde ninguna fuente.';

  @override
  String get managedExtIndexLoading => 'Cargando el catálogo de extensiones…';

  @override
  String managedExtIndexAgeHours(int hours) {
    return 'Los datos del catálogo tienen $hours horas.';
  }

  @override
  String managedExtIndexAgeDays(int days) {
    return 'Los datos del catálogo tienen $days días.';
  }

  @override
  String get managedExtIndexStale =>
      'Este catálogo puede estar desactualizado.';

  @override
  String get managedExtRetryIndex => 'Reintentar cargar el catálogo';

  @override
  String managedExtRetryInMinutes(int minutes) {
    return 'Próximo reintento en unos $minutes minutos.';
  }

  @override
  String managedExtRetryInHours(int hours) {
    return 'Próximo reintento en unas $hours horas.';
  }

  @override
  String get managedExtRetryAutomatic =>
      'Hutatsu lo reintentará automáticamente.';

  @override
  String managedExtQuarantinedCount(int count) {
    return '$count entradas están en cuarentena y ocultas hasta verificarse.';
  }

  @override
  String get managedExtFailureNetwork => 'No se pudo alcanzar el índice.';

  @override
  String get managedExtFailureInvalid =>
      'El índice no pasó la verificación y fue rechazado.';

  @override
  String get managedExtFailureRollback =>
      'Se ofreció un índice más antiguo y fue rechazado.';

  @override
  String get managedExtFailureStaleCache =>
      'El catálogo guardado era demasiado antiguo o estaba dañado.';

  @override
  String get managedExtFailureNoSource =>
      'No hay ninguna fuente de catálogo disponible.';

  @override
  String get managedExtPhoneSearchHint => 'Buscar fuentes de extensiones';

  @override
  String get managedExtConfirmInstallTitle =>
      '¿Instalar extensión no verificada?';

  @override
  String get backupIncognitoClosed =>
      'Desactiva el modo incógnito para exportar o restaurar una copia de seguridad.';

  @override
  String get backupProfileStillLoading =>
      'Tu perfil aún se está cargando. Inténtalo de nuevo en un momento.';

  @override
  String get backupWrongPasswordOrChanged =>
      'Contraseña incorrecta, o el archivo de copia de seguridad fue modificado. No se restauró nada.';

  @override
  String get backupFingerprintMismatchNothingRestored =>
      'La huella no coincidió. No se restauró nada.';

  @override
  String get backupContainsCredentialFieldsRefused =>
      'La copia de seguridad contiene campos de credenciales y fue rechazada.';

  @override
  String get backupEncryptedCouldNotBeUsed =>
      'Esa copia de seguridad cifrada no se pudo usar. No se cambió nada.';

  @override
  String get encryptedBackupSavedTitle => 'Copia de seguridad cifrada guardada';

  @override
  String get encryptedBackupKeepFingerprint =>
      'Guarda esta huella SHA-256 con el archivo. Al restaurar se te pedirá que la escribas exactamente.';

  @override
  String backupCredentialFieldsExcluded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Se excluyeron $count campos de credenciales de la copia de seguridad.',
      one: 'Se excluyó $count campo de credenciales de la copia de seguridad.',
    );
    return '$_temp0';
  }

  @override
  String get backupCouldNotSaveUnchanged =>
      'No se pudo guardar la copia de seguridad. Tus datos actuales no cambiaron.';

  @override
  String get saveLegacyPlaintextTitle =>
      '¿Guardar copia de seguridad antigua en texto plano?';

  @override
  String get saveLegacyPlaintextWarning =>
      'Este archivo NO está cifrado: cualquiera que lo obtenga puede leer tus fuentes, lista y ajustes. Usa la copia de seguridad cifrada salvo que necesites el formato antiguo.';

  @override
  String get savePlaintextLabel => 'Guardar en texto plano';

  @override
  String get restoreLegacyPlaintextTitle =>
      '¿Restaurar copia de seguridad antigua en texto plano?';

  @override
  String get restoreLegacyPlaintextWarning =>
      'Este es un archivo de copia de seguridad antiguo sin cifrar. Restáuralo solo si lo creaste tú y confías en su origen.';

  @override
  String get restoreLabel => 'Restaurar';

  @override
  String get createBackupSection => 'Crear una copia de seguridad';

  @override
  String get saveEncryptedBackupFile =>
      'Guardar archivo de copia de seguridad cifrada';

  @override
  String get saveEncryptedBackupSubtitle =>
      'Archivo protegido con contraseña y huella SHA-256 para verificar al restaurar';

  @override
  String get saveLegacyPlaintextFile =>
      'Guardar archivo antiguo en texto plano';

  @override
  String get saveLegacyPlaintextSubtitle =>
      'Formato antiguo sin cifrar: cualquiera con el archivo puede leerlo';

  @override
  String get restoreBackupSection => 'Restaurar una copia de seguridad';

  @override
  String get passwordsDoNotMatch => 'Las contraseñas no coinciden.';

  @override
  String get encryptedBackupPasswordTitle =>
      'Contraseña de la copia de seguridad cifrada';

  @override
  String get unlockEncryptedBackupTitle =>
      'Desbloquear copia de seguridad cifrada';

  @override
  String get encryptedBackupPasswordBody =>
      'Esta contraseña cifra todo el archivo de copia de seguridad. Hutatsu no la guarda y no puede recuperarla: sin ella la copia no se puede restaurar.';

  @override
  String get unlockEncryptedBackupBody =>
      'Introduce la contraseña usada cuando se guardó esta copia de seguridad cifrada. Aún no se restaura nada.';

  @override
  String get confirmPasswordLabel => 'Confirmar contraseña';

  @override
  String get backupPinMismatchError =>
      'Eso no coincide con la huella de la copia de seguridad. No se restauró nada.';

  @override
  String get backupPinFieldLabel => 'Escribe la huella SHA-256 para aplicar';

  @override
  String get confirmEncryptedBackupTitle =>
      'Confirmar copia de seguridad cifrada';

  @override
  String get confirmEncryptedBackupBody =>
      'La copia de seguridad se descifró pero NO se aplicó. Compara esta huella SHA-256 con la mostrada cuando se creó la copia y luego escríbela exactamente para restaurar.';

  @override
  String get protectAddonBackupTitle =>
      'Proteger copia de seguridad de complementos';

  @override
  String get unlockAddonBackupTitle =>
      'Desbloquear copia de seguridad de complementos';

  @override
  String get protectAddonBackupBody =>
      'Las URL de complementos pueden contener tokens privados de la cuenta. Guarda esta contraseña para restaurarlos en otro dispositivo.';

  @override
  String get unlockAddonBackupBody =>
      'Introduce la contraseña usada cuando se guardó esta copia de seguridad.';

  @override
  String get backupFormatNotHutatsu =>
      'Esta no es una copia de seguridad de Hutatsu.';

  @override
  String get backupFormatNewerVersion =>
      'Creada por una versión más nueva de Hutatsu.';

  @override
  String get backupFormatAddonUnsupported =>
      'Esta compilación no puede restaurar la copia de seguridad de complementos.';

  @override
  String continueWithProvider(String provider) {
    return 'Continuar con $provider';
  }

  @override
  String get orDivider => 'o';

  @override
  String get providerSignInUnavailable =>
      'Esa opción de inicio de sesión no está disponible. Usa el correo electrónico.';

  @override
  String get providerSignInFailed =>
      'No se pudo iniciar ese inicio de sesión. Inténtalo de nuevo o usa el correo electrónico.';

  @override
  String get completeVerification => 'Completa la verificación siguiente';

  @override
  String get tooManyAuthAttempts =>
      'Demasiados intentos. Inténtalo de nuevo más tarde.';

  @override
  String get signOutOtherDevices => 'Cerrar sesión en otros dispositivos';

  @override
  String get signOutOtherDevicesConfirm =>
      'Esto cierra tu cuenta en todos los demás dispositivos, incluidos los televisores. Este dispositivo seguirá con la sesión iniciada. Los demás pueden conservar el acceso hasta que expire su token de sesión.';

  @override
  String get signOutEverywhere => 'Cerrar sesión en todas partes';

  @override
  String get signOutEverywhereConfirm =>
      'Esto cierra tu cuenta en todos los dispositivos, incluido este. Los demás pueden conservar el acceso hasta que expire su token de sesión.';

  @override
  String get otherDevicesSignedOut =>
      'Se ha cerrado la sesión en los demás dispositivos';

  @override
  String get sessionRevokeFailed =>
      'No se pudo cerrar sesión en otros dispositivos. Revisa tu conexión e inténtalo de nuevo.';

  @override
  String get downloadsHutatsu => 'Descargas › Hutatsu';

  @override
  String get openHutatsuOnYourNphoneAndScan =>
      'Abre Hutatsu en tu\\nteléfono y escanea';

  @override
  String
  get onTheHutatsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR =>
      'En la app Hutatsu del teléfono, abre\\n«Emparejar una TV» e introduce este código — o escanea el QR.';

  @override
  String get openHutatsuOnYourTVAndSignInWithYourPhoneToSeeIt =>
      'Abre Hutatsu en tu TV e inicia sesión con el teléfono para verlo.';

  @override
  String get reopenHutatsuToSeeRestoredLibrarySources =>
      'Vuelve a abrir Hutatsu para ver la biblioteca y fuentes restauradas.';

  @override
  String get hutatsuProviders => 'Proveedores Hutatsu';

  @override
  String get addHutatsuRepo => 'Añadir repo Hutatsu';

  @override
  String get savedToDownloadsHutatsu => 'Guardado en Descargas › Hutatsu';

  @override
  String get hutatsu => 'Hutatsu';

  @override
  String get danmakuShortLabel => 'Danmaku';

  @override
  String get mfaTitle => 'Autenticación de dos factores';

  @override
  String get mfaSubtitle =>
      'Protege el inicio de sesión con un código de autenticación';

  @override
  String get mfaStatusOn => 'Activado — se requiere código al iniciar sesión';

  @override
  String get mfaStatusOff => 'Desactivado';

  @override
  String get mfaStatusUnknown => 'Estado no disponible';

  @override
  String get mfaEnable => 'Activar';

  @override
  String get mfaDisable => 'Desactivar';

  @override
  String get mfaEnabledMessage =>
      'La autenticación de dos factores está activada. Se cerró sesión en otros dispositivos.';

  @override
  String get mfaDisabledMessage =>
      'La autenticación de dos factores está desactivada.';

  @override
  String get mfaScanQr =>
      'Escanea este código QR con tu aplicación de autenticación y luego introduce el código de 6 dígitos que muestra. El secreto se muestra solo una vez.';

  @override
  String get mfaManualSecret => 'O introduce este secreto manualmente:';

  @override
  String get mfaCodeHint => 'Código de 6 dígitos';

  @override
  String get mfaVerify => 'Verificar';

  @override
  String get mfaChallengeTitle => 'Introduce tu código';

  @override
  String get mfaChallengeBody =>
      'Introduce el código de 6 dígitos de tu aplicación de autenticación para terminar de iniciar sesión.';

  @override
  String get mfaChallengeUnsupported =>
      'Esta cuenta usa un método de verificación de inicio de sesión que Hutatsu no puede completar aquí. Cancela para cerrar sesión en este dispositivo.';

  @override
  String get mfaInvalidCode =>
      'Ese código no fue aceptado. Revisa tu aplicación de autenticación e inténtalo de nuevo.';

  @override
  String get mfaMalformedCode => 'Introduce el código de 6 dígitos.';

  @override
  String get mfaCooldown =>
      'Demasiados intentos de código. Inténtalo más tarde.';

  @override
  String get mfaNotEnabledOnServer =>
      'La autenticación de dos factores aún no está habilitada para Hutatsu. Primero debe activarse en el panel de Supabase.';

  @override
  String get mfaGateBlocked =>
      'Los ajustes de dos factores no están disponibles para este perfil.';

  @override
  String get mfaUnavailable =>
      'No se pudo completar eso. Revisa tu conexión e inténtalo de nuevo.';

  @override
  String get mfaAlreadyEnabled =>
      'La autenticación de dos factores ya está activada.';

  @override
  String get mfaNotEnabledOnAccount =>
      'La autenticación de dos factores no está activada para esta cuenta.';

  @override
  String get mfaDisableBody =>
      'Introduce tu contraseña y un código actual del autenticador. Las cuentas que solo inician sesión con un proveedor no tienen contraseña y no pueden desactivarlo aquí.';

  @override
  String get mfaWrongPassword => 'Esa contraseña no fue aceptada.';

  @override
  String get mfaEnableWarning =>
      'Después de verificar, otros dispositivos cerrarán sesión y se pedirá un código en cada inicio de sesión.';

  @override
  String get mfaCancelEnrollment => 'Cancelar configuración';

  @override
  String get statsShareBlocked =>
      'Compartir no está disponible ahora para proteger la privacidad de este perfil.';

  @override
  String get aspectRatio => 'Relación de aspecto';

  @override
  String get portrait => 'Vertical';

  @override
  String get controlSlotTop => 'Barra superior';

  @override
  String get controlSlotLeft => 'Lado izquierdo';

  @override
  String get controlSlotRight => 'Lado derecho';

  @override
  String get controlSlotHidden => 'Oculto';

  @override
  String get settingsProfiles => 'Perfiles';

  @override
  String settingsWatchingAs(String name) {
    return 'Viendo como $name';
  }

  @override
  String get settingsSignInToSync => 'Inicia sesión para sincronizar';

  @override
  String get settingsTvRemoteControlSubtitle =>
      'Controla este TV con tu teléfono';

  @override
  String get settingsTvRemoteConnectSubtitle => 'Conéctate a tu TV';

  @override
  String get settingsLinkService => 'Vincular un servicio';

  @override
  String settingsTrackersConnected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count rastreadores conectados',
      one: '1 rastreador conectado',
    );
    return '$_temp0';
  }

  @override
  String get settingsSourcePriority => 'Prioridad de fuentes';

  @override
  String get settingsSourcePrioritySubtitle =>
      'Orden en que Auto Resolve prueba las fuentes';

  @override
  String get settingsThemeColour => 'Tema y color';

  @override
  String get settingsThemeColourSubtitle =>
      'Color de acento, modo oscuro y fuente';

  @override
  String get settingsAppFace => 'Icono, splash y banner';

  @override
  String get settingsAppFaceSubtitle => 'Cómo se ve la app antes de abrirla';

  @override
  String get settingsPosterCards => 'Tarjetas de póster';

  @override
  String get settingsPosterCardsSubtitle =>
      'Forma y etiquetas de las tarjetas de títulos';

  @override
  String get settingsHomeRowsSubtitle =>
      'Qué filas se muestran en Inicio y su orden';

  @override
  String get settingsSearchStyle => 'Estilo de búsqueda';

  @override
  String get settingsSearchStyleSubtitle => 'Elige Clásico o Nuevo para buscar';

  @override
  String get settingsSearchStyleNew => 'Nuevo';

  @override
  String get settingsSearchLayoutSubtitle =>
      'Cómo se alinean los resultados de distintas fuentes';

  @override
  String get settingsBatchDownloadStyleSubtitle =>
      'Cómo se ve la hoja al tomar un lote de episodios';

  @override
  String get settingsHomeBanner => 'Banner de Inicio';

  @override
  String get settingsHomeBannerBlurb =>
      'Cómo se muestra el título destacado en Inicio.';

  @override
  String get settingsHutatsuLogs => 'Registros de Hutatsu';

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
      'Aún no hay letra. Importa un archivo .lrc para esta pista.';

  @override
  String get echoLyricsImport => 'Importar .lrc';

  @override
  String get echoLyricsInvalid => 'Ese archivo no se pudo leer como letra.';

  @override
  String get echoLyricsPlain => 'Letra sin sincronizar';

  @override
  String get echoLyricsBlocked =>
      'La letra no está disponible para esta pista.';

  @override
  String get echoLyricsNotSaved =>
      'No se guarda en este modo: la letra importada queda solo en memoria.';

  @override
  String get betaSeriesNotConfigured =>
      'BetaSeries is not configured in this build yet';

  @override
  String get spoilerShield => 'Escudo antispoiler';

  @override
  String get spoilerShieldSubtitle =>
      'Difumina sinopsis e imágenes de episodios que aún no has visto; toca para revelar';

  @override
  String get spoilerHiddenTapToReveal => 'Spoiler oculto — toca para revelar';

  @override
  String get echoPersonalRadio => 'Radio personal';

  @override
  String get portableExportFile => 'Exportar formato abierto (JSON + CSV)';

  @override
  String get portableExportSubtitle =>
      'Tus datos como tablas simples que cualquier app puede leer';

  @override
  String get portableExportTitle => '¿Exportar formato abierto?';

  @override
  String get portableExportWarning =>
      'Estos archivos NO están cifrados: quien los obtenga podrá leer tu lista, historial y ajustes. Las contraseñas y tokens se omiten.';

  @override
  String portableExportSaved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count archivos de exportación guardados en Downloads/Hutatsu.',
      one: '$count archivo de exportación guardado en Downloads/Hutatsu.',
    );
    return '$_temp0';
  }

  @override
  String get humanErrorOffline =>
      'Sin conexión. Revisa tu internet e inténtalo de nuevo.';

  @override
  String get humanErrorTimeout =>
      'Tardó demasiado. Revisa tu conexión e inténtalo de nuevo.';

  @override
  String get humanErrorRateLimited =>
      'Demasiadas solicitudes ahora. Espera un momento e inténtalo de nuevo.';

  @override
  String get humanErrorBlocked =>
      'Esta fuente está bloqueando la solicitud. Ábrela en el navegador o prueba otra fuente.';

  @override
  String get humanErrorNotFound =>
      'No se encontró. Revisa el enlace o prueba otra fuente.';

  @override
  String get humanErrorServer =>
      'El servidor de la fuente tuvo un problema. Espera un momento e inténtalo de nuevo.';

  @override
  String get humanErrorInvalid =>
      'Esos datos no se pudieron leer. Revisa el enlace o prueba otra fuente.';

  @override
  String get humanErrorStorage =>
      'Hutatsu no pudo guardar en este dispositivo. Libera espacio e inténtalo de nuevo.';

  @override
  String get humanErrorUnknown =>
      'Algo salió mal. Inténtalo de nuevo o prueba otra fuente.';

  @override
  String get brightnessSwipe => 'Deslizar brillo';

  @override
  String get volumeSwipe => 'Deslizar volumen';

  @override
  String get swapBrightnessVolumeSides =>
      'Intercambiar lados de brillo y volumen';

  @override
  String get gestureSensitivity => 'Sensibilidad de gestos';

  @override
  String get gestureSensitivityLow => 'Baja';

  @override
  String get gestureSensitivityNormal => 'Normal';

  @override
  String get gestureSensitivityHigh => 'Alta';

  @override
  String get modePresetTitle => 'Mode preset';

  @override
  String get detailOfflineTitle => 'Sin conexión: detalles guardados';

  @override
  String detailOfflineBody(String saved) {
    return 'Guardado $saved. Los episodios, capítulos y el progreso pueden estar desactualizados hasta que te reconectes.';
  }

  @override
  String get detailOfflineJustNow => 'ahora mismo';

  @override
  String detailOfflineMinutesAgo(int minutes) {
    return 'hace $minutes min';
  }

  @override
  String detailOfflineHoursAgo(int hours) {
    return 'hace $hours h';
  }

  @override
  String detailOfflineDaysAgo(int days) {
    return 'hace $days d';
  }

  @override
  String get bulkSelect => 'Selección múltiple';

  @override
  String get newSmartList => 'Nueva lista inteligente';

  @override
  String get smartListName => 'Nombre de la lista inteligente';

  @override
  String get addToCategory => 'Añadir a categoría';

  @override
  String bulkRemoveConfirm(int count) {
    return '¿Quitar $count títulos de tu lista?';
  }

  @override
  String get deleteSmartListConfirm =>
      '¿Eliminar esta lista inteligente? Tus títulos permanecen en tu lista.';

  @override
  String get music => 'Música';

  @override
  String get musicContinueListening => 'Seguir escuchando';

  @override
  String get musicFavorites => 'Favoritos';

  @override
  String get musicPlaylists => 'Tus listas';

  @override
  String get musicCreatePlaylist => 'Crear lista';

  @override
  String get musicPlaylistName => 'Nombre de la lista';

  @override
  String get musicAddToPlaylist => 'Añadir a la lista';

  @override
  String get musicNoSource =>
      'Aún no hay ninguna fuente de música activa. Añade un índice Echo y activa una extensión de música para llenar este panel.';

  @override
  String get musicManageSources => 'Gestionar fuentes';

  @override
  String get musicSearchHint => 'Canción, álbum, artista o lista';

  @override
  String get musicAll => 'Todo';

  @override
  String get musicSongs => 'Canciones';

  @override
  String get musicEmptyFavorites =>
      'Aún no hay favoritos. Toca el corazón en una canción para guardarla aquí.';

  @override
  String get musicEmptyHistory =>
      'Aún no se ha reproducido nada. Las canciones que reproduzcas aparecerán aquí.';

  @override
  String get musicEmptyPlaylists =>
      'Aún no hay listas. Crea una y añade canciones desde la búsqueda.';

  @override
  String get musicDownloadsNote =>
      'Aún no hay descargas. Descarga un audiolibro de LibriVox desde su menú y sus capítulos vivirán aquí para escuchar sin conexión.';

  @override
  String get musicDownloadUnavailable => 'Descargar (aún no activo)';

  @override
  String get musicClearHistory => 'Borrar';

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
    return 'Notificaciones, $count sin leer';
  }

  @override
  String get markRead => 'Marcar como leído';

  @override
  String get inboxDownloadDone => 'Descarga terminada';

  @override
  String get inboxDownloadFailed => 'Descarga fallida';

  @override
  String inboxExtensionsUpdatedBody(int updated, int deferred) {
    return '$updated actualizadas · $deferred necesitan confirmación en Fuentes';
  }

  @override
  String get inboxPrivateHidden =>
      'Las notificaciones están ocultas en este modo.';

  @override
  String get syncCenterTitle => 'Sincronización';

  @override
  String get syncCenterTileHint => 'Estado y conflictos de sincronización';

  @override
  String get syncCenterThisDevice => 'Este dispositivo';

  @override
  String get syncCenterOtherDevices => 'Otros dispositivos';

  @override
  String get syncCenterOtherDevicesBody =>
      'Los demás dispositivos no están registrados en esta app, así que no pueden listarse aquí. Los cambios de otro dispositivo aparecen abajo como conflictos o retienen el bloqueo del perfil mientras sincroniza.';

  @override
  String get syncCenterLastSyncNever =>
      'Aún no se ha sincronizado en este dispositivo';

  @override
  String syncCenterLastSync(String time) {
    return 'Última sincronización $time';
  }

  @override
  String syncCenterPending(int count) {
    return '$count esperando sincronizar';
  }

  @override
  String syncCenterConflicts(int count) {
    return 'Conflictos ($count)';
  }

  @override
  String get syncCenterUpToDate => 'Todo está sincronizado';

  @override
  String get syncCenterSyncNow => 'Sincronizar ahora';

  @override
  String get syncCenterSyncing => 'Sincronizando…';

  @override
  String get syncCenterPausedKids =>
      'La sincronización está en pausa para perfiles infantiles.';

  @override
  String get syncCenterPausedIncognito =>
      'La sincronización está desactivada en modo incógnito. Nada se sincroniza en incógnito.';

  @override
  String get syncCenterPausedGuest =>
      'La sincronización está en pausa para invitados. Inicia sesión para sincronizar.';

  @override
  String get syncCenterPausedIdentity =>
      'La sincronización está en pausa hasta que tu perfil termine de cargar.';

  @override
  String get syncCenterPausedSignIn =>
      'Inicia sesión para sincronizar entre dispositivos.';

  @override
  String get syncCenterUnavailable =>
      'La sincronización no está disponible ahora.';

  @override
  String get syncCenterNoConflicts =>
      'Sin conflictos. Los cambios de otro dispositivo que choquen con este aparecerán aquí para que elijas.';

  @override
  String get syncCenterConflictTitle => 'Resolver conflicto';

  @override
  String get syncCenterConflictBody =>
      'Este elemento cambió en este dispositivo y en otro. Ninguna versión fue sobrescrita.';

  @override
  String get syncCenterKeepThisDevice =>
      'Conservar la versión de este dispositivo';

  @override
  String get syncCenterKeepOtherDevice =>
      'Conservar la versión del otro dispositivo';

  @override
  String get syncCenterConfirmKeepThis =>
      'La versión de este dispositivo reemplazará la del otro al sincronizar.';

  @override
  String get syncCenterConfirmKeepOther =>
      'La versión del otro dispositivo se queda y el cambio de este se descarta.';

  @override
  String get syncCenterDeleted => 'eliminado';

  @override
  String get syncCenterEdited => 'editado';

  @override
  String syncCenterServerVersion(int version) {
    return 'versión $version';
  }

  @override
  String syncCenterDetected(String time) {
    return 'detectado $time';
  }

  @override
  String get syncCenterLeaseHeld =>
      'Un perfil está en uso en otro dispositivo; algunos cambios esperan.';

  @override
  String get syncCenterErrorGeneric =>
      'La última sincronización no terminó. Los cambios quedan en cola en este dispositivo.';

  @override
  String get syncCollectionReadingHistory => 'Historial de lectura';

  @override
  String get syncCollectionSeriesGroups => 'Grupos de series';

  @override
  String get syncCollectionSubscriptions => 'Suscripciones';

  @override
  String get syncCollectionBackup => 'Copia de seguridad';

  @override
  String get accessibilityTitle => 'Accesibilidad';

  @override
  String get accessibilitySubtitle =>
      'Tamaño de fuente, contraste, movimiento y subtítulos';

  @override
  String get accessibilityBlurb =>
      'Prueba cada cambio en la vista previa primero. Nada cambia hasta que toques Aplicar y confirmes; Cancelar descarta el borrador.';

  @override
  String get accessibilityPreview => 'Vista previa';

  @override
  String get accessibilityPreviewSample =>
      'El zorro marrón rápido salta sobre el perro perezoso';

  @override
  String get accessibilityFontSize => 'Tamaño de fuente';

  @override
  String get accessibilityFontSizeHint =>
      'Tamaño del texto de la app, además del tamaño del sistema';

  @override
  String get accessibilityHighContrast => 'Contraste alto';

  @override
  String get accessibilityHighContrastHint =>
      'Texto secundario y divisores más fuertes';

  @override
  String get accessibilityReduceMotion => 'Reducir movimiento';

  @override
  String get accessibilityReduceMotionHint =>
      'Desactivar animaciones de listas y otro movimiento';

  @override
  String get accessibilitySubtitleSize => 'Tamaño de subtítulos';

  @override
  String get accessibilitySubtitleSizeHint =>
      'Tamaño del texto de subtítulos en el reproductor; el estilo completo queda en el reproductor';

  @override
  String get accessibilityConfirmTitle => '¿Aplicar estos cambios?';

  @override
  String get accessibilityConfirmBody =>
      'Estos ajustes de accesibilidad se guardarán en este dispositivo.';

  @override
  String get accessibilityConfirmSessionBody =>
      'El modo incógnito está activado, así que estos ajustes solo se aplican a esta sesión y no se guardan.';

  @override
  String get accessibilityBlocked =>
      'Solo un perfil adulto cargado puede cambiar los ajustes de accesibilidad. Los perfiles Kids y un perfil aún no cargado están bloqueados.';

  @override
  String get accessibilitySessionOnly =>
      'Incógnito activado: los cambios solo se aplican a esta sesión y no se guardan.';

  @override
  String get accessibilitySaved => 'Ajustes de accesibilidad guardados';

  @override
  String get accessibilitySessionApplied => 'Aplicado solo para esta sesión';

  @override
  String get accessibilityUnsaved =>
      'Cambios sin guardar — solo vista previa hasta aplicar';

  @override
  String get dataSaver => 'Ahorro de datos';

  @override
  String get dataSaverSubtitle =>
      'Un interruptor limita el uso de datos en todo';

  @override
  String get dataSaverBlurb =>
      'Con el ahorro de datos activado, Hutatsu gasta menos de tu plan en todas las superficies siguientes. Tus ajustes guardados no cambian: al desactivarlo vuelven exactamente como estaban.';

  @override
  String get dataSaverEffectQuality => 'Calidad automática limitada a 480p';

  @override
  String get dataSaverEffectPrefetch => 'Sin precarga especulativa en Detalle';

  @override
  String get dataSaverEffectImages => 'Pósters y fondos un tamaño más pequeños';

  @override
  String get dataSaverEffectDownloads =>
      'Descargas inteligentes y torrents esperan Wi-Fi';

  @override
  String get dataSaverEffectTrailer =>
      'Los tráilers de Detalle no se reproducen solos';

  @override
  String get dataSaverManualNote =>
      'Elegir una calidad mayor a mano en el reproductor sigue funcionando: solo se limitan las elecciones automáticas.';

  @override
  String get scheduleExportFailed =>
      'No se pudo exportar el calendario en este dispositivo.';

  @override
  String get managedExtensionsChangelog => 'Registro de cambios';

  @override
  String get echoLyricsTranslate => 'Traducción';

  @override
  String get echoLyricsOffset => 'Desfase';

  @override
  String get echoLyricsTranslateFailed =>
      'Traducción no disponible para esta letra.';

  @override
  String get audioEq => 'Ecualizador de audio';

  @override
  String get audioEqPresetFlat => 'Plano';

  @override
  String get audioEqPresetDialog => 'Diálogo';

  @override
  String get audioEqPresetBass => 'Graves';

  @override
  String get audioEqPresetDetail => 'Detalle';

  @override
  String get audioEqPresetNight => 'Noche';

  @override
  String audioEqToast(String preset) {
    return 'Ecualizador de audio: $preset';
  }

  @override
  String get haptics => 'Hápticos';

  @override
  String get hapticIntensityLight => 'Suave';

  @override
  String get hapticIntensityFull => 'Completo';

  @override
  String get spoilerShieldUnavailableSubtitle =>
      'No disponible antes de que se cargue tu perfil.';

  @override
  String get spoilerShieldReveal => 'Toca para revelar el spoiler';

  @override
  String get modeIndicatorOffline => 'Sin conexión';

  @override
  String get themeAndColour => 'Tema y color';

  @override
  String get backgroundColour => 'Color de fondo';

  @override
  String get backgroundColourSubtitle =>
      'Detrás de cada pantalla; Inicio y Detalle usan el tinte adaptativo cuando está activado. Se mantiene oscuro para que el texto se lea';

  @override
  String get adaptiveColour => 'Color adaptativo';

  @override
  String get adaptiveColourSubtitle =>
      'Tiñe el fondo de Inicio y Detalle con el color del póster';

  @override
  String get posterAccent => 'Acento del póster';

  @override
  String get posterAccentSubtitle =>
      'El color de acento sigue al póster en Inicio y Detalle. Desactivado mantiene tu color elegido. No se usa en TV, perfiles infantiles ni en incógnito.';

  @override
  String get titleArtwork => 'Arte del título';

  @override
  String get titleArtworkSubtitle =>
      'Muestra el logotipo oficial del título en lugar de texto simple en Detalle';

  @override
  String get appFont => 'Fuente de la app';

  @override
  String get appFontSubtitle => 'Todo en la app se dibuja con esta fuente';

  @override
  String get behaviour => 'Comportamiento';

  @override
  String get reverseEpisodeListAlwaysOn =>
      'Invertir siempre la lista de episodios';

  @override
  String get reverseEpisodeListSubtitle =>
      'Cada pantalla de detalle se abre con lo más reciente primero; el botón de lista aún la invierte en esa visita';

  @override
  String get hapticFeedback => 'Respuesta háptica';

  @override
  String get hapticFeedbackSubtitle =>
      'Pequeñas vibraciones al tocar y gesticular; nunca en un perfil infantil ni en incógnito';

  @override
  String get turnOffPureBlackBackgroundFirst =>
      'Desactiva primero el fondo negro puro';

  @override
  String backgroundColourPreview(String hueName) {
    return '$hueName · vista previa';
  }

  @override
  String get colourOrange => 'Naranja';

  @override
  String get colourLime => 'Lima';

  @override
  String get colourTeal => 'Verde azulado';

  @override
  String get colourCyan => 'Cian';

  @override
  String get colourAzure => 'Azul celeste';

  @override
  String get colourBlue => 'Azul';

  @override
  String get colourIndigo => 'Índigo';

  @override
  String get colourViolet => 'Violeta';

  @override
  String get colourMagenta => 'Magenta';

  @override
  String get colourMuted => 'Apagado';

  @override
  String get colourSoft => 'Suave';

  @override
  String get colourRich => 'Intenso';

  @override
  String get colourFull => 'Completo';

  @override
  String get colourDim => 'Tenue';

  @override
  String get colourDeep => 'Profundo';

  @override
  String get colourMax => 'Máx.';

  @override
  String get systemDefaultFontSubtitle =>
      'Fuente predeterminada de tu teléfono';

  @override
  String get fontPreviewSubtitle => 'Mira anime, películas y series';

  @override
  String get downloadsOnFirstUse => 'Se descarga al primer uso';

  @override
  String get fontDownloadFailed =>
      'No se pudo descargar la fuente. ¿Sigues en línea?';

  @override
  String get posterCardsTitle => 'Tarjetas de póster';

  @override
  String get posterCardsSubtitle =>
      'Forma y etiquetas de las tarjetas de títulos';

  @override
  String get posterCardShape => 'Forma';

  @override
  String get posterCardPortrait => 'Vertical';

  @override
  String get posterCardLandscape => 'Horizontal';

  @override
  String get posterCardLandscapeNote =>
      'El formato horizontal usa una imagen de fondo cuando está disponible. Si no, el póster completo se muestra sin recortar.';

  @override
  String get posterCardSizeSection => 'Tamaño';

  @override
  String get posterPortraitCardSize => 'Tamaño de tarjeta vertical';

  @override
  String get posterLandscapeCardSize => 'Tamaño de tarjeta horizontal';

  @override
  String get posterCardSizeNote =>
      'El tamaño se aplica a las filas y cuadrículas de pósters de toda la app.';

  @override
  String get posterCardTitleSection => 'Título';

  @override
  String get posterTitlePlacement => 'Posición del título';

  @override
  String get posterTitlePlacementAutomatic => 'Automática';

  @override
  String get posterTitlePlacementInside => 'Dentro de la imagen';

  @override
  String get posterTitlePlacementBelow => 'Debajo de la imagen';

  @override
  String get posterCardTitleArtwork => 'Arte del título';

  @override
  String get posterCardTitleArtworkSubtitle =>
      'Usa el logotipo real cuando esté disponible; si no, muestra texto';

  @override
  String get posterCardLabels => 'Etiquetas';

  @override
  String get posterSourceReportedSubtitle =>
      'Se muestra cuando la fuente lo informa';

  @override
  String get posterSubDubBadge => 'Subtítulos / doblaje';

  @override
  String get posterScoreBadgeSubtitle =>
      'Puntuación del catálogo cuando esté disponible';

  @override
  String get posterGenreBadgeSubtitle => 'Primer género disponible';

  @override
  String get posterGenreLandscapeOnlySubtitle =>
      'Solo disponible en tarjetas horizontales';

  @override
  String get posterAdultBadge => 'Clasificación 18+';

  @override
  String get posterAdultBadgeSubtitle =>
      'Solo para títulos marcados explícitamente como adultos';

  @override
  String get posterWatchProgressBadge => 'Progreso de visualización';

  @override
  String get posterWatchProgressBadgeSubtitle =>
      'Solo cuando tu rastreador proporciona la cantidad vista';

  @override
  String get posterCardSizeSmall => 'Pequeño';

  @override
  String get posterCardSizeLarge => 'Grande';

  @override
  String get modeKids => 'Niños';

  @override
  String get modeKidsActive => 'El modo niños está activado';

  @override
  String get modeOffline => 'Sin conexión';

  @override
  String get modeOfflineActive => 'Sin conexión a internet';

  @override
  String get coachMarkGotIt => 'Entendido';

  @override
  String get coachMarksSetting => 'Consejos de funciones';

  @override
  String get coachMarksSettingSubtitle =>
      'Mostrar consejos únicos cuando una función aparece por primera vez';

  @override
  String get coachMarkSettingsSearchTitle =>
      'Encuentra cualquier ajuste rápido';

  @override
  String get coachMarkSettingsSearchBody =>
      'Escribe en el buscador de arriba para ir directo a un ajuste sin recorrer todas las secciones.';

  @override
  String get coachMarkDownloadsTitle => 'Tus descargas están aquí';

  @override
  String get coachMarkDownloadsBody =>
      'Los episodios y capítulos que descargues aparecen aquí y se reproducen sin conexión. Abre un título para gestionar sus episodios.';

  @override
  String get globalCatalog => 'Catálogo global';

  @override
  String get globalCatalogUnavailable =>
      'No se pudo acceder al catálogo global.';

  @override
  String get detailEpisodeSourceMatrixTitle =>
      'Disponibilidad episodio × fuente';

  @override
  String get detailEpisodeSourceMatrixNote =>
      'Las fuentes aparecen cuando un episodio se ha resuelto o descargado. Los episodios sin comprobar son desconocidos, no no disponibles, y que una fuente falte en una lista resuelta no prueba que no tenga el episodio.';

  @override
  String get detailEpisodeSourceAvailable => 'Disponible';

  @override
  String get detailEpisodeSourceNotInResolve => 'No está en la lista resuelta';

  @override
  String get detailEpisodeSourceUnknown => 'Desconocido';

  @override
  String get detailEpisodeSourceSubtitle => 'Subtítulos';

  @override
  String get detailEpisodeSourceSubtitleUnknown => 'desconocidos';

  @override
  String get detailEpisodeSourceSubtitleNone => 'ninguno en esta fuente';

  @override
  String get detailEpisodeSourceAudioUnknown => 'desconocido';

  @override
  String detailEpisodeSourceUnknownEpisodes(int count) {
    return '$count episodios aún sin comprobar';
  }

  @override
  String detailEpisodeSourceMoreSources(int count) {
    return '$count fuentes conocidas más no mostradas';
  }

  @override
  String get localLibraryTitle => 'Biblioteca local';

  @override
  String get localLibrarySubtitle =>
      'Archivos EPUB, CBZ y PDF en este dispositivo';

  @override
  String get localLibraryImport => 'Importar libro';

  @override
  String get localLibraryEmpty =>
      'Aún no hay libros locales. Importa un archivo EPUB, CBZ o PDF.';

  @override
  String get localLibraryGateClosed =>
      'La biblioteca local no está disponible para este perfil ahora.';

  @override
  String localLibraryNoReader(String format) {
    return 'Aún no hay lector para $format. El archivo permanece en tu biblioteca local.';
  }

  @override
  String get localLibraryDeleteTitle => '¿Eliminar este libro?';

  @override
  String get localLibraryDeleteBody =>
      'El archivo importado se eliminará de este dispositivo.';

  @override
  String get localLibraryDeleteFailed => 'No se pudo eliminar ese libro.';

  @override
  String get localLibraryImportFailed => 'No se pudo importar ese archivo.';

  @override
  String get localLibraryImported => 'Libro importado';

  @override
  String get localLibraryAlreadyPresent =>
      'Ese libro ya está en tu biblioteca local.';

  @override
  String get localLibraryOpenFailed => 'No se pudo abrir ese libro.';

  @override
  String get subtitleStyleLocked =>
      'El estilo de subtítulos está bloqueado para perfiles infantiles, incógnito o mientras se carga tu perfil.';

  @override
  String get supportSubtitle =>
      'Informa de un problema y previsualiza exactamente qué se envía. Nada sale de este dispositivo sin tu consentimiento.';

  @override
  String get supportCategory => 'Categoría';

  @override
  String get supportCategoryBug => 'Error';

  @override
  String get supportCategoryCrash => 'Cierre inesperado';

  @override
  String get supportCategoryPlayback => 'Reproducción';

  @override
  String get supportCategoryReader => 'Lector';

  @override
  String get supportCategoryOther => 'Otro';

  @override
  String get supportNote => '¿Qué pasó?';

  @override
  String get supportNoteHint =>
      'Describe el problema y qué esperabas en su lugar.';

  @override
  String get supportContextTitle => 'Contexto que se enviaría';

  @override
  String get supportIncludeLogs => 'Incluir registro de diagnóstico';

  @override
  String get supportIncludeLogsBody =>
      'Adjunta el registro de la app y el contexto anterior para poder reproducir el problema. Los secretos se ocultan antes de enviar.';

  @override
  String get supportSend => 'Enviar informe';

  @override
  String get supportShareText => 'Compartir como texto';

  @override
  String supportCooldown(int seconds) {
    return 'Espera ${seconds}s';
  }

  @override
  String get crashReportsBody => 'Enviar informes de fallos anónimos';

  @override
  String get statsStreakToggle => 'Mostrar racha';

  @override
  String get statsStreakToggleHint =>
      'Ocultar la racha no detiene el registro ni borra el historial. Vuelve a activarla para ver el conteo real.';

  @override
  String get becauseYouLessLikeThis => 'Menos como esto';

  @override
  String get becauseYouLessLikeThisDone =>
      'Entendido: mostraremos menos como esto.';

  @override
  String get scheduleViewList => 'Lista';

  @override
  String get scheduleViewCalendar => 'Calendario';

  @override
  String get scheduleWeekPrevious => 'Semana anterior';

  @override
  String get scheduleWeekNext => 'Semana siguiente';

  @override
  String get scheduleWeekCurrent => 'Esta semana';

  @override
  String get scheduleCalendarEmptyDay => 'Sin episodios seguidos';

  @override
  String get scheduleCalendarEmptyWeek => 'Sin episodios seguidos esta semana';

  @override
  String get scheduleCalendarHidden =>
      'El calendario semanal está oculto para perfiles infantiles e incógnito.';

  @override
  String get schedulePartialAiring =>
      'Algunas emisiones no se pudieron cargar: esta lista puede estar incompleta.';

  @override
  String get modeIndicatorKids => 'Infantil';

  @override
  String get emailRequired => 'El correo es obligatorio';

  @override
  String get invalidEmail => 'Introduce un correo válido';

  @override
  String get passwordRequired => 'La contraseña es obligatoria';

  @override
  String get nameRequired => 'El nombre es obligatorio';

  @override
  String get passwordWeak => 'Débil';

  @override
  String get passwordFair => 'Regular';

  @override
  String get passwordStrong => 'Fuerte';

  @override
  String get passwordVeryStrong => 'Muy fuerte';

  @override
  String get navStyleSection => 'Estilo de navegación';

  @override
  String get navStyleDock => 'Dock';

  @override
  String get navStyleLiquidGlass => 'Cristal líquido';

  @override
  String get navGlassQualitySection => 'Calidad del cristal';

  @override
  String get navGlassQualityPremium => 'Premium';

  @override
  String get navGlassQualityStandard => 'Estándar';

  @override
  String get navGlassQualityPremiumSubtitle =>
      'Efecto de cristal más detallado';

  @override
  String get navGlassQualityStandardSubtitle =>
      'Efecto más ligero para un desplazamiento más suave';

  @override
  String get navGlassBlurBackground => 'Difuminar fondo';

  @override
  String get navGlassBlurBackgroundSubtitle =>
      'Suaviza el arte detrás de la barra líquida';

  @override
  String get navLiquidBehavior => 'Comportamiento de navegación';

  @override
  String get navKeepExpanded => 'Mantener la navegación expandida';

  @override
  String get navKeepExpandedSubtitle =>
      'Mantener pestañas y etiquetas visibles al desplazar';

  @override
  String get navNavbarVisibility => 'Visibilidad de la barra de navegación';

  @override
  String get navVisibilityOffDefault => 'Desactivado (predeterminado)';

  @override
  String get navVisibilityOff => 'Desactivado';

  @override
  String get navVisibilitySubtitle =>
      'Oscurece todo el fondo de cristal para iconos más claros.';

  @override
  String get navChangeContentMode => 'Cambiar modo de contenido';

  @override
  String get navGlassTint => 'Tinte del cristal';

  @override
  String get navGlassTintSubtitle =>
      'Ajusta la barra de pestañas y el botón de modo juntos.';

  @override
  String get navGlassTintWhite => 'Blanco';

  @override
  String get navGlassTintBlack => 'Negro';

  @override
  String navGlassTintBlackPercent(int percent) {
    return 'Tinte negro al $percent%';
  }

  @override
  String get downloadQueueTitle => 'Cola de descargas';

  @override
  String get downloadQueueDragPriority => 'Arrastra para fijar la prioridad';

  @override
  String get downloadQueueWaitingWifi => 'Esperando Wi-Fi (conexión medida)';

  @override
  String get downloadQueueQueued => 'En cola';

  @override
  String get downloadQueueFailedNoReason =>
      'La descarga falló. No se registró el motivo.';

  @override
  String downloadQueueSpaceDownloaded(String size) {
    return 'Descargado $size';
  }

  @override
  String downloadQueueSpaceNeedsMore(String size) {
    return 'la cola necesita unos $size más';
  }

  @override
  String downloadQueueUnknownSizeQueued(int count) {
    return '$count en cola, tamaño desconocido';
  }

  @override
  String downloadQueueUnknownSizeDownloaded(int count) {
    return '$count descargados, tamaño desconocido';
  }

  @override
  String get downloadQueueBlockedIdentity =>
      'La cola de descargas no está disponible hasta que se cargue tu perfil.';

  @override
  String get downloadQueueBlockedIncognito =>
      'La cola de descargas no está disponible con el modo incógnito activado.';

  @override
  String get readerBookmarksNotes => 'Marcadores y notas';

  @override
  String get readerMarksSessionOnly => 'Solo esta sesión: no se guarda nada.';

  @override
  String get readerMarksEmpty =>
      'Aún no hay páginas marcadas en este capítulo.';

  @override
  String readerMarkPage(int page) {
    return 'Página $page';
  }

  @override
  String get readerMarkEditNote => 'Editar nota';

  @override
  String get readerMarkRemove => 'Quitar marca';

  @override
  String readerMarkNoteOnPage(int page) {
    return 'Nota en la página $page';
  }

  @override
  String get readerBookmarkPage => 'Marcar página';

  @override
  String get readerRemovePageBookmark => 'Quitar marcador de página';

  @override
  String readerMarkNoteTitle(int page) {
    return 'Nota · página $page';
  }

  @override
  String get readerMarkNoteHint => 'Escribe una nota para esta página';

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
      '¿Desactivar «Quién está mirando»?';

  @override
  String get profileTurnOffWhoWatchingBody =>
      'La aplicación se abrirá directamente en el perfil activo, sin PIN al iniciar. Los PIN de perfil seguirán activos al cambiar de perfil dentro de la aplicación.';

  @override
  String get profileDeleteTitle => '¿Eliminar perfil?';

  @override
  String profileDeleteBody(String name) {
    return '¿Eliminar $name y sus listas guardadas y progreso de esta cuenta?';
  }

  @override
  String profileRecoveryTitle(String name) {
    return '$name solo está en este teléfono';
  }

  @override
  String get profileRecoveryBody =>
      'Este perfil no está en la sincronización en la nube. Puede haberse creado sin conexión o eliminado en otro dispositivo. Restáuralo solo si quieres tenerlo en todos tus dispositivos. Sus datos locales están seguros en cualquier caso.';

  @override
  String get profileDontAskAgain => 'No volver a preguntar';

  @override
  String get profileRestoreToCloud => 'Restaurar en la nube';

  @override
  String get profileRestoreFailed =>
      'No se pudo restaurar el perfil. Inténtalo de nuevo más tarde.';

  @override
  String get profileWhoWatching => '¿Quién está viendo?';

  @override
  String get profilePickUpLeftOff => 'Continúa donde lo dejaste.';

  @override
  String profileReadyNextWatch(String name) {
    return '¿Listo para ver lo siguiente, $name?';
  }

  @override
  String get profileChooseWhoWatching =>
      'Elige quién está viendo. Cada perfil mantiene su propia lista y progreso.';

  @override
  String get profileAskWhoOnLaunch => 'Preguntar quién está viendo al iniciar';

  @override
  String get profileAskWhoOnLaunchSubtitle =>
      'Desactivado abre directamente el perfil activo, incluso si tiene PIN.';

  @override
  String get profileAskOnLaunch => 'Preguntar al iniciar';

  @override
  String get profileAskOnLaunchSubtitle =>
      'Muestra el selector de perfil cuando se abre la app.';

  @override
  String get profileCreateAnother => 'Crea otro perfil en esta cuenta';

  @override
  String profileMaxReachedCount(int max) {
    return 'Máximo de $max perfiles alcanzado';
  }

  @override
  String get profileMaxReached => 'Máximo de perfiles alcanzado';

  @override
  String get profileManageProfiles => 'Administrar perfiles';

  @override
  String get profileOtherProfiles => 'Otros perfiles';

  @override
  String get profileCurrentProfile => 'Perfil actual';

  @override
  String get profileSwitchProfileAction => 'Cambiar perfil';

  @override
  String profileRecover(String name) {
    return 'Recuperar $name';
  }

  @override
  String get profileAvailableDeviceOnly =>
      'Disponible solo en este dispositivo';

  @override
  String get profileLockedProfile => 'Perfil bloqueado';

  @override
  String profileSelectProfile(String name) {
    return 'Seleccionar perfil $name';
  }

  @override
  String profileEditNamed(String name) {
    return 'Editar $name';
  }

  @override
  String profileDeleteNamed(String name) {
    return 'Eliminar $name';
  }

  @override
  String get profileDefaultProfile => 'Perfil predeterminado';

  @override
  String get profileLockSaveRecoveryCode => 'Guarda tu código de recuperación';

  @override
  String get profileLockRecoveryCodePrivateBody =>
      'Mantén este código en privado. Lo necesitarás si olvidas el PIN de este perfil. Cambiar el PIN reemplaza este código.';

  @override
  String get profileLockSavedIt => 'Ya lo guardé';

  @override
  String profileLockDigitsEntered(int count) {
    return '$count dígitos introducidos';
  }

  @override
  String get profileLockBackspace => 'Retroceso';

  @override
  String get profileLockEnter46DigitPin => 'Introduce un PIN de 4 o 6 dígitos.';

  @override
  String get profileLockPreviousPinBody =>
      'Si este dispositivo usaba un PIN distinto antes de sincronizar, introduce también ese PIN anterior.';

  @override
  String get profileLockPreviousPinHint => 'PIN anterior en este dispositivo';

  @override
  String get profileLockForgotPin => '¿Olvidaste el PIN?';

  @override
  String get profileLockEnterCurrentPin => 'Introduce tu PIN actual.';

  @override
  String profileLockEnterAllDigits(int length) {
    return 'Introduce los $length dígitos.';
  }

  @override
  String get profileLockChoose46DigitPin => 'Elige un PIN de 4 o 6 dígitos.';

  @override
  String get profileLockRemoveTitle => 'Quitar el bloqueo del perfil';

  @override
  String get profileLockEnableFingerprint => 'Activar huella digital';

  @override
  String get profileLockCurrentPin => 'PIN actual';

  @override
  String get profileLockEnterNewPin => 'Introduce un PIN nuevo';

  @override
  String get profileLockChooseNew46DigitPin =>
      'Elige un PIN nuevo de 4 o 6 dígitos';

  @override
  String get profileLockUseFingerprintOnPhone =>
      'Usar huella digital en este teléfono';

  @override
  String get profileLockFingerprintBody =>
      'Tu PIN seguirá funcionando. Los demás dispositivos conservan su propio ajuste.';

  @override
  String get profileLockChoosePinLength => 'Elige la longitud de tu PIN';

  @override
  String profileLockDigitsCount(int length) {
    return '$length dígitos';
  }

  @override
  String get profileLockUseKeypad => 'Usar teclado de PIN';

  @override
  String get profileLockUseLegacyPin => 'Usar PIN antiguo';

  @override
  String get profileLockEditCurrentPin => 'Editar PIN actual';

  @override
  String get profileLockChangePinLength => 'Cambiar longitud del PIN';

  @override
  String get profileLockRecoverTitle => 'Recuperar PIN del perfil';

  @override
  String get profileLockRecoverBody =>
      'Usa el código de recuperación privado guardado cuando se creó el PIN de este perfil.';

  @override
  String get profileLockRecoveryCodeHint => 'Código de recuperación';

  @override
  String get profileLockNewPinHint => 'PIN nuevo (4 o 6 dígitos)';

  @override
  String get profileLockResetPin => 'Restablecer PIN';

  @override
  String get accountExportTitle => 'Exportar mis datos';

  @override
  String get accountExportBody =>
      'Crea un archivo JSON con tu cuenta, perfiles, biblioteca, historial, ajustes y notificaciones. Nunca se incluyen contraseñas, tokens ni secretos. La configuración de fuentes se omite porque puede contener credenciales: usa Copia de seguridad y restauración para eso.';

  @override
  String get accountExportUnavailable =>
      'La exportación no está disponible ahora. No se exportó nada.';

  @override
  String get accountExportShareSubject => 'Exportación de datos de Hutatsu';

  @override
  String get accountExportShareFailed =>
      'No se pudo compartir el archivo de exportación.';

  @override
  String get accountDeleted => 'Tu cuenta se ha eliminado.';

  @override
  String get accountDeleteReauthFailed =>
      'La reautenticación falló. Tu cuenta no se eliminó.';

  @override
  String get accountDeleteServerUnavailable =>
      'La eliminación de la cuenta aún no está disponible en el servidor. Tu cuenta no se eliminó.';

  @override
  String get accountDeleteServerFailed =>
      'El servidor no pudo eliminar tu cuenta. No se eliminó: inténtalo de nuevo más tarde.';

  @override
  String get accountDeleteMfaUnknown =>
      'No se pudo comprobar el estado de dos factores. Tu cuenta no se eliminó.';

  @override
  String get accountDeleteUnavailableProfile =>
      'La eliminación no está disponible en este perfil o modo. Tu cuenta no se eliminó.';

  @override
  String get accountDeleteTitle => 'Eliminar cuenta';

  @override
  String accountDeleteBody(String email) {
    return 'Esto elimina permanentemente tu cuenta de Hutatsu ($email), todos los perfiles, la biblioteca, el historial y los datos en la nube, y quita esta cuenta de este dispositivo. No se puede deshacer. Exporta primero tus datos si quieres una copia.';
  }

  @override
  String get accountDeleteTypeEmail => 'Escribe tu correo para confirmar';

  @override
  String get accountDeleteTwoFactorCode => 'Código de dos factores';

  @override
  String get accountDeleteMfaUnavailable =>
      'No se pudo comprobar el estado de dos factores, así que la eliminación no está disponible ahora. Tu cuenta no se eliminó.';

  @override
  String get accountDeleting => 'Eliminando…';

  @override
  String get accountDeleteMyAccount => 'Eliminar mi cuenta';

  @override
  String get modePresetCinema => 'Cine';

  @override
  String get modePresetSaver => 'Ahorro';

  @override
  String get modePresetLight => 'Ligero';

  @override
  String modePresetApplyTitle(String name) {
    return 'Modo $name';
  }

  @override
  String get modePresetApplyBody =>
      '¿Aplicar este ajuste a la calidad de reproducción, reproducción automática, tráiler y salto? Las filas individuales se pueden cambiar después.';

  @override
  String modePresetApplied(String name) {
    return 'Modo $name aplicado';
  }

  @override
  String get modePresetLocked =>
      'El ajuste de modo está bloqueado para este perfil';

  @override
  String get modePresetIncognito => 'Los ajustes no se guardan en incógnito.';

  @override
  String get modePresetSomeLocked =>
      'Algunos ajustes están bloqueados para este perfil.';

  @override
  String get settingsResetSection => 'Restablecer esta sección';

  @override
  String get settingsResetSectionTitle => '¿Restablecer esta sección?';

  @override
  String get settingsResetSectionDone =>
      'Sección restablecida a los valores predeterminados';

  @override
  String get settingsResetSectionLocked =>
      'El restablecimiento está bloqueado para este perfil';

  @override
  String get settingsPluginsSubtitle =>
      'Complementos declarativos para reproductor, lector y más';

  @override
  String get settingsSourceSetupWizard =>
      'Asistente de configuración de fuentes';

  @override
  String get settingsSourceSetupWizardSubtitle =>
      'Instalar extensiones, comprobar estado, orden de reserva';

  @override
  String get settingsSourceHealthDashboard => 'Panel de estado de fuentes';

  @override
  String get settingsSourceHealthDashboardSubtitle =>
      'Estado, latencia y última vez que funcionó cada fuente';

  @override
  String get settingsSourceCatalogue => 'Catálogo de fuentes';

  @override
  String get hutatsuAccount => 'Cuenta de Hutatsu';

  @override
  String get accountSyncCollectionsSubtitle =>
      'Elige qué se sincroniza o elimínalo del servidor';

  @override
  String get accountPairTvSubtitle =>
      'Inicia sesión en un televisor con esta cuenta mediante un código';

  @override
  String get accountExportSubtitle =>
      'Copia JSON de los datos de tu cuenta, sin secretos';

  @override
  String get accountDeleteSubtitle =>
      'Elimina permanentemente la cuenta y los datos en la nube';

  @override
  String get sourcePriorityDeadReason => 'no ha funcionado últimamente';

  @override
  String sourcePriorityPlayedTimes(int count) {
    return 'reproducido $count veces';
  }

  @override
  String get sourcePrioritySlow => 'lento';

  @override
  String get sourcePriorityMoveFootnote =>
      'Mueve una fuente para mantenerla donde la pusiste. Todo lo demás se ordena según lo que realmente te ha funcionado. Un título fijado desde su propia pantalla de Detalle ignora esta lista.';

  @override
  String get sourcePriorityDragFootnote =>
      'Arrastra una fuente para mantenerla donde la pusiste. Todo lo demás se ordena según lo que realmente te ha funcionado. Un título fijado desde su propia pantalla de Detalle ignora esta lista.';

  @override
  String get sourcePriorityTryTopPrefix => 'Prueba las ';

  @override
  String get sourcePrioritySourceSingular => ' fuente principales';

  @override
  String get sourcePrioritySourcePlural => ' fuentes principales';

  @override
  String get sourcePriorityTryFewer => 'Probar menos fuentes';

  @override
  String get sourcePriorityTryMore => 'Probar más fuentes';

  @override
  String get sourcePriorityAutoResolveNote =>
      'Auto Resolve las prueba en orden y se detiene en la primera que tiene el título. Menos significa que Reproducir empieza antes cuando ninguna lo tiene.';

  @override
  String get sourcePriorityUnpinAll => 'Desfijar todo';

  @override
  String get sourcePriorityNoSources => 'No hay fuentes instaladas';

  @override
  String get sourcePriorityStopsHereMove =>
      'Auto Resolve se detiene aquí · mueve una hacia arriba para usarla';

  @override
  String get sourcePriorityStopsHereDrag =>
      'Auto Resolve se detiene aquí · arrastra una hacia arriba para usarla';

  @override
  String sourcePriorityMoveUp(String name) {
    return 'Mover $name hacia arriba';
  }

  @override
  String sourcePriorityMoveDown(String name) {
    return 'Mover $name hacia abajo';
  }

  @override
  String get authVerificationMisconfigured =>
      'La verificación de inicio de sesión no está configurada correctamente';

  @override
  String get authLoadSignInOptionsFailed =>
      'No se pudieron cargar las opciones de inicio de sesión. Revisa tu conexión e inténtalo de nuevo.';

  @override
  String get authCheckEmailConfirm =>
      'Revisa tu correo para confirmar tu cuenta y luego inicia sesión.';

  @override
  String get authTooManyResetEmails =>
      'Demasiados correos de restablecimiento. Inténtalo de nuevo más tarde.';

  @override
  String get authResetEmailFailed =>
      'No se pudo enviar el correo de restablecimiento';

  @override
  String get authConfirmEmailFirst =>
      'Confirma primero tu correo y luego inicia sesión.';

  @override
  String get authReconnectNewServer =>
      'No se pudo iniciar sesión. Si es tu primera vez en el servidor nuevo, crea tu cuenta de nuevo.';

  @override
  String get authAccountMayExist =>
      'Es posible que ya exista una cuenta con este correo. Intenta iniciar sesión.';

  @override
  String get authChooseStrongerPassword => 'Elige una contraseña más segura.';

  @override
  String get settingsWatchTracking => 'Seguimiento de visualización';

  @override
  String get settingsActivitySharing => 'Compartir actividad';

  @override
  String get settingsDiscordPresenceSubtitle =>
      'Muestra lo que estás viendo en Discord';

  @override
  String get contentWarningsTitle => 'Advertencias de contenido';

  @override
  String get contentWarningsSubtitle =>
      'Una tarjeta breve (violencia, lenguaje soez…) cuando empieza una película o serie. Consulta un sitio comunitario gratuito usando solo el id de IMDb del título';

  @override
  String get watchPartyPresenceSubtitle =>
      'Mostrarme como viendo en watch parties (desactivado por defecto)';

  @override
  String get discordLoginIncomplete =>
      'No se pudo completar el inicio de sesión de Discord. Inténtalo de nuevo.';

  @override
  String get discordLoginFailed => 'Error al iniciar sesión en Discord';

  @override
  String trackerAutoSyncBlurb(String name) {
    return 'Cuando empiezas un anime se marca como Viendo, cada episodio que terminas actualiza el conteo y el estado que pongas en un título se envía a $name. Solo anime.';
  }

  @override
  String get authGifTooLarge =>
      'Este GIF es demasiado grande para optimizarlo de forma segura. Prueba un archivo más pequeño.';

  @override
  String get authGifReadFailed => 'No se pudo leer ese archivo GIF.';

  @override
  String get readerLeftToRight => 'Izquierda a derecha';

  @override
  String get readerRightToLeft => 'Derecha a izquierda';

  @override
  String get readerFitContain => 'Contener';

  @override
  String get readerFitWidth => 'Ancho';

  @override
  String get readerFitHeight => 'Alto';

  @override
  String get readerFitOriginal => 'Original';

  @override
  String get readerFitSmart => 'Inteligente';

  @override
  String get readerColorBlack => 'Negro';

  @override
  String get readerColorWhite => 'Blanco';

  @override
  String get readerColorGray => 'Gris';

  @override
  String get readerColorSepia => 'Sepia';

  @override
  String get readerColorDark => 'Oscuro';

  @override
  String get readerColorPaper => 'Papel';

  @override
  String get readerFilterGrayscale => 'Escala de grises';

  @override
  String get readerFilterInvert => 'Invertir';

  @override
  String get readerLandscape => 'Horizontal';

  @override
  String get readerFontSerif => 'Serif';

  @override
  String get authPhotoFromGallery => 'Foto de la galería';

  @override
  String get authAnimatedGifFile => 'Archivo GIF animado';

  @override
  String get authAlreadyHaveAccount => '¿Ya tienes una cuenta?';

  @override
  String get authCouldNotRestoreNames =>
      'No se pudieron restaurar ambos nombres. Revisa tu conexión.';

  @override
  String authCouldNotOpenProviderSignIn(String provider) {
    return 'No se pudo abrir el inicio de sesión de $provider. Revisa tu conexión e inténtalo de nuevo.';
  }

  @override
  String get authCouldNotLoadOtherSignIn =>
      'No se pudieron cargar otras opciones de inicio de sesión.';

  @override
  String get authOrContinueWith => 'o continúa con';

  @override
  String get authLibraryBackupIncomplete =>
      'Copia de la biblioteca incompleta. Inténtalo de nuevo.';

  @override
  String get authLibrarySyncIncomplete =>
      'Sincronización de la biblioteca incompleta. Inténtalo de nuevo.';

  @override
  String authSessionExpiredReconnect(String account) {
    return 'Tu sesión caducó. Ingresa tu contraseña para reconectar $account y sincronizar tu biblioteca.';
  }

  @override
  String get authConnectionReady => 'Conexión lista';

  @override
  String get authCheckingConnection => 'Comprobando la conexión';

  @override
  String get authAllSetWelcomeBack => 'Todo listo. ¡Bienvenido de nuevo!';

  @override
  String get authCouldntFinishConnecting => 'No se pudo terminar de conectar';

  @override
  String get authGettingThingsReady => 'Preparando todo…';

  @override
  String get authSavedDataStillHere =>
      'Tus datos guardados siguen aquí. Inténtalo de nuevo cuando estés en línea.';

  @override
  String get authAccountListsStay =>
      'Tu cuenta y tus listas permanecen contigo.';

  @override
  String get authTrackerConnectStartFailed =>
      'No se pudo iniciar. Inténtalo de nuevo.';

  @override
  String get authTrackerConnectReadFailed =>
      'No se pudo leer el rastreador. Inténtalo de nuevo.';

  @override
  String get authCompleteSignInFailed =>
      'No se pudo completar el inicio de sesión. Obtén un código nuevo e inténtalo de nuevo.';

  @override
  String get foreignImportUnavailableNoProfile =>
      'No disponible hasta que se cargue un perfil; los perfiles de invitado no pueden importar';

  @override
  String get foreignImportUnavailableIncognito =>
      'No disponible mientras el modo incógnito está activado';

  @override
  String get foreignImportSubtitleKidsBlocked =>
      'Vista previa primero; las entradas para adultos o sin clasificar permanecen bloqueadas en perfiles infantiles';

  @override
  String get foreignImportSubtitleToggleOff =>
      'Vista previa primero; las entradas para adultos o sin clasificar permanecen bloqueadas hasta que se active un interruptor 18+ en Privacidad';

  @override
  String get foreignImportSubtitleToggleOn =>
      'Vista previa primero; las entradas para adultos se pueden añadir porque un interruptor 18+ está activado';

  @override
  String get backupFileTooLargeToImport =>
      'Ese archivo es demasiado grande para importar.';

  @override
  String get backupCouldNotReadThatFile => 'No se pudo leer ese archivo.';

  @override
  String get importFromAnotherAppQuestion => '¿Importar desde otra aplicación?';

  @override
  String get importFromAnotherApp => 'Importar desde otra aplicación';

  @override
  String get addEntriesLabel => 'Añadir entradas';

  @override
  String foreignImportPreviewCounts(
    int entries,
    int duplicates,
    int invalid,
    int unsupported,
    int blocked,
    int total,
  ) {
    return '$entries entradas listas para añadir.\n$duplicates duplicadas, $invalid no válidas, $unsupported catálogo no compatible, $blocked bloqueadas por la puerta del perfil de $total vistas.';
  }

  @override
  String get backupProfileChangedPreviewAgain =>
      'El perfil cambió; previsualiza el archivo de nuevo.';

  @override
  String get importWasNotApplied => 'La importación no se aplicó.';

  @override
  String foreignImportAddedReport(int added, int alreadyPresent, int blocked) {
    return 'Añadidas $added, ya presentes $alreadyPresent, bloqueadas $blocked.';
  }

  @override
  String get restoreStremioAddonsFailed =>
      'No se pudieron restaurar los complementos de Stremio. Se conservaron los complementos actuales.';

  @override
  String get restoreSourcesLockedFailed =>
      'Este perfil usa las fuentes del perfil principal.';

  @override
  String get restoreSubscribedShowFailed => 'Un programa suscrito';

  @override
  String get restoreDeletedNotificationFailed => 'Una notificación eliminada';

  @override
  String get restoreNotificationFailed => 'Una notificación';

  @override
  String get restoreProfileSourceListsFailed => 'Listas de fuentes del perfil';

  @override
  String restoreSourceReposFailed(String name) {
    return 'Repositorios de $name';
  }

  @override
  String restoreSourceRepoFailed(String name, String detail) {
    return 'Repositorio de $name: $detail';
  }

  @override
  String restoreProviderRepoFailed(String detail) {
    return 'Repositorio del proveedor: $detail';
  }

  @override
  String restoreSourceRepositoryFailed(String name, String detail) {
    return 'Repositorio de $name: $detail';
  }

  @override
  String restoreSourceExtensionFailed(String name, String detail) {
    return 'Extensión de $name: $detail';
  }

  @override
  String restoreSourceScraperFailed(String name, String detail) {
    return 'Scraper de $name: $detail';
  }

  @override
  String restoreSourceExtensionUnclaimedFailed(String name, String detail) {
    return 'Extensión de $name: $detail (el perfil no ha reclamado este repositorio)';
  }

  @override
  String restoreSourcePluginFailed(String name, String detail) {
    return 'Complemento de $name: $detail';
  }

  @override
  String restoreSourceItemFailed(String name, String detail) {
    return 'Fuente de $name: $detail';
  }

  @override
  String restoreNovelSourceFailed(String detail) {
    return 'Fuente de novela: $detail';
  }

  @override
  String restoreProviderFailed(String detail) {
    return 'Proveedor: $detail';
  }

  @override
  String restoreSmartCollectionsRefused(int imported, int refused) {
    return 'Colecciones inteligentes: $imported restauradas, $refused rechazadas (otro perfil, dañadas o por encima del límite).';
  }

  @override
  String get stremioInstallInvalidUrl => 'URL de complemento no válida';

  @override
  String get stremioInstallUrlScheme =>
      'La URL del complemento debe empezar con http:// o https://';

  @override
  String get stremioInstallAlreadyInstalled =>
      'El complemento ya está instalado';

  @override
  String get stremioInstallCatalogueUnavailable =>
      'El catálogo no está disponible';

  @override
  String get stremioInstallManifestIdentityChanged =>
      'Este complemento ahora indica una identidad diferente. Reconfigúralo o elimínalo en Fuentes.';

  @override
  String get stremioInstallManifestRefreshFailed =>
      'No se pudo actualizar el manifiesto de este complemento.';

  @override
  String get stremioInstallAddonNotInstalled =>
      'El complemento no está instalado';

  @override
  String get stremioInstallAddonUrlUnavailable =>
      'La URL del complemento no está disponible';

  @override
  String get stremioInstallSecureStorageUnavailable =>
      'El almacenamiento seguro no está disponible';

  @override
  String get stremioInstallAddonNoLongerAvailable =>
      'El complemento ya no está disponible';

  @override
  String get stremioInstallCatalogueNoLongerAvailable =>
      'El catálogo ya no está disponible';

  @override
  String get stremioInstallGenreNoLongerAvailable =>
      'El género ya no está disponible';

  @override
  String get stremioInstallAddonChangedWhileLoading =>
      'El complemento cambió durante la carga';

  @override
  String get stremioInstallTitleUnavailable => 'El título no está disponible';

  @override
  String get stremioInstallConfigurationSwitchFailed =>
      'No se pudo cambiar la configuración del complemento';

  @override
  String get stremioInstallConfigurationChangedRetry =>
      'La configuración del complemento cambió; inténtalo de nuevo';

  @override
  String get stremioInstallInvalidConfiguration =>
      'Configuración de complemento no válida';

  @override
  String get stremioInstallConfigurationSaveFailed =>
      'No se pudo guardar la configuración del complemento';

  @override
  String get stremioInstallRequestFailed =>
      'La solicitud del complemento falló';

  @override
  String get novelTranslationTitle => 'Traducción de novela';

  @override
  String get novelTranslationChapterAction => 'Traducir capítulo';

  @override
  String get novelTranslationSelectionAction => 'Traducir selección';

  @override
  String get novelTranslationNoTargetLanguage =>
      'Elige primero un idioma de destino en los ajustes de traducción.';

  @override
  String get novelTranslationSurfaceDisabled =>
      'La traducción de novela está desactivada en los ajustes de traducción.';

  @override
  String get novelTranslationEmptyText => 'No hay texto para traducir.';

  @override
  String get novelTranslationProviderError =>
      'El proveedor no pudo traducir este texto. Revisa tu conexión y la configuración del proveedor.';

  @override
  String get novelTranslationTruncated =>
      'Solo se tradujo el principio de este capítulo porque es muy largo.';

  @override
  String get translationSection => 'Traducción';

  @override
  String get translationSourceLanguage => 'Idioma de origen';

  @override
  String get translationTargetLanguage => 'Idioma de destino';

  @override
  String get translationProvider => 'Proveedor en línea';

  @override
  String get translationInvalidInstanceUrl =>
      'Introduce una URL de instancia válida (https://…) o déjala vacía.';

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
      'Se aplica solo a esta fuente, para todos los perfiles de este dispositivo. Restablecer vuelve a los valores predeterminados de la fuente.';

  @override
  String get sourcePrefsScope =>
      'Guardado por esta fuente y compartido por todos los perfiles de este dispositivo.';

  @override
  String get couldNotLoadSourceSettings =>
      'No se pudieron cargar los ajustes de esta fuente. Comprueba que la fuente esté activada e inténtalo de nuevo.';

  @override
  String get sourceSettingsSaveFailed =>
      'No se pudieron guardar los ajustes de esta fuente. Inténtalo de nuevo.';

  @override
  String get sourceSettingsCheckFailed =>
      'No se pudieron comprobar los ajustes de esta fuente. Toca para intentarlo de nuevo.';

  @override
  String nSelected(int count) {
    return '$count seleccionados';
  }

  @override
  String get linkCopied => 'Enlace copiado';

  @override
  String get shareIncognitoWarning =>
      'El modo incógnito está activado: este enlace sale de la app igualmente.';

  @override
  String bulkMarkAborted(int count) {
    return 'Detenido a mitad: el perfil cambió, $count marcados';
  }
}
