// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Portuguese (`pt`).
class AppLocalizationsPt extends AppLocalizations {
  AppLocalizationsPt([String locale = 'pt']) : super(locale);

  @override
  String get metadataSources => 'Fontes de metadados';

  @override
  String get metadataCover => 'Pôster';

  @override
  String metadataConflict(String field) {
    return 'As fontes diferem: $field';
  }

  @override
  String metadataUnknown(String fields) {
    return 'Ainda não se sabe: $fields';
  }

  @override
  String get cancel => 'Cancelar';

  @override
  String get ok => 'OK';

  @override
  String get save => 'Salvar';

  @override
  String get close => 'Fechar';

  @override
  String get retry => 'Tentar novamente';

  @override
  String get search => 'Pesquisar';

  @override
  String get gifPickerTitle => 'Escolher um GIF';

  @override
  String get gifPickerSearchHint => 'Pesquisar no KLIPY';

  @override
  String get gifPickerUnavailable =>
      'A pesquisa de GIF está indisponível no momento.';

  @override
  String get gifPickerSignIn => 'Entre para pesquisar GIFs.';

  @override
  String get gifPickerLoadFailed =>
      'Não foi possível carregar os GIFs. Verifique sua conexão.';

  @override
  String get gifPickerSearchPrompt => 'Pesquise um GIF';

  @override
  String get gifPickerNoResults => 'Nenhum GIF encontrado';

  @override
  String get gifPickerSelect => 'Selecionar GIF';

  @override
  String gifPickerSelectTitle(String title) {
    return 'Selecionar $title';
  }

  @override
  String get gifPickerPoweredBy => 'Powered by KLIPY';

  @override
  String get off => 'Desligado';

  @override
  String get on => 'Ligado';

  @override
  String get done => 'Pronto';

  @override
  String get next => 'Próximo';

  @override
  String get back => 'Voltar';

  @override
  String get bootStageFirebase => 'Firebase';

  @override
  String get bootStageAppleTv => 'Apple TV';

  @override
  String get bootStageOfflineProbe => 'Verificação de conexão';

  @override
  String get bootStageMediaKit => 'Reprodutor de mídia';

  @override
  String get bootStageHive => 'Armazenamento local';

  @override
  String get bootStageSupabase => 'Sincronização na nuvem';

  @override
  String get bootStageStarting => 'Iniciando…';

  @override
  String bootStageFailed(String stage) {
    return 'Não foi possível iniciar $stage';
  }

  @override
  String get bootContinue => 'Continuar';

  @override
  String bootRetryWithCount(int count) {
    return 'Tentar novamente ($count restantes)';
  }

  @override
  String bootFallbackNote(String stage) {
    return 'Continuando sem $stage — tentará de novo em segundo plano.';
  }

  @override
  String bootFallbackNoteGeneric(String stage) {
    return 'Continuando sem $stage.';
  }

  @override
  String get edit => 'Editar';

  @override
  String get delete => 'Excluir';

  @override
  String get share => 'Compartilhar';

  @override
  String get copy => 'Copiar';

  @override
  String get play => 'Reproduzir';

  @override
  String get pause => 'Pausar';

  @override
  String get yes => 'Sim';

  @override
  String get no => 'Não';

  @override
  String get all => 'Todos';

  @override
  String get none => 'Nenhum';

  @override
  String get auto => 'Automático';

  @override
  String get add => 'Adicionar';

  @override
  String get remove => 'Remover';

  @override
  String get install => 'Instalar';

  @override
  String get uninstall => 'Desinstalar';

  @override
  String get reset => 'Redefinir';

  @override
  String get clear => 'Limpar';

  @override
  String get resume => 'Retomar';

  @override
  String get download => 'Baixar';

  @override
  String get update => 'Atualizar';

  @override
  String get apply => 'Aplicar';

  @override
  String get enable => 'Ativar';

  @override
  String get create => 'Criar';

  @override
  String get rename => 'Renomear';

  @override
  String get move => 'Mover';

  @override
  String get join => 'Entrar';

  @override
  String get leave => 'Sair';

  @override
  String get skip => 'Pular';

  @override
  String get later => 'Mais tarde';

  @override
  String get dismiss => 'Dispensar';

  @override
  String get dragDownToDismiss => 'Drag down to dismiss';

  @override
  String get releaseToDismiss => 'Release to dismiss';

  @override
  String get refresh => 'Atualizar';

  @override
  String get more => 'Mais';

  @override
  String get info => 'Info';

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
  String get connect => 'Conectar';

  @override
  String get disconnect => 'Desconectar';

  @override
  String get signIn => 'Entrar';

  @override
  String get logOut => 'Sair';

  @override
  String get tryAgain => 'Tentar novamente';

  @override
  String get showDetails => 'Mostrar detalhes';

  @override
  String get hideDetails => 'Ocultar detalhes';

  @override
  String get notNow => 'Agora não';

  @override
  String get change => 'Alterar';

  @override
  String get go => 'Ir';

  @override
  String get read => 'Ler';

  @override
  String get web => 'Web';

  @override
  String get live => 'Ao vivo';

  @override
  String get sub => 'Legendado';

  @override
  String get dub => 'Dublado';

  @override
  String get nsfw => 'NSFW';

  @override
  String get system => 'Sistema';

  @override
  String get custom => 'Personalizado';

  @override
  String get customRange => 'Custom range';

  @override
  String get defaultLabel => 'Padrão';

  @override
  String get selected => 'selecionado';

  @override
  String get loading => 'Carregando…';

  @override
  String get searching => 'Pesquisando';

  @override
  String get searchingEllipsis => 'pesquisando…';

  @override
  String get downloading => 'Baixando…';

  @override
  String get updating => 'Atualizando…';

  @override
  String get testing => 'Testando…';

  @override
  String get searchOk => 'Pesquisa OK';

  @override
  String get working => 'Funcionando';

  @override
  String get dead => 'Fora do ar';

  @override
  String get error => 'Erro';

  @override
  String get appLanguage => 'Idioma do app';

  @override
  String get appLanguageSubtitle => 'Idioma da interface';

  @override
  String get appLanguageSystem => 'Sistema (automático)';

  @override
  String appLanguageSystemSubtitle(String name) {
    return 'Sistema ($name)';
  }

  @override
  String get appLanguageKeywords =>
      'idioma locale tradução i18n interface português japonês chinês espanhol alemão francês italiano';

  @override
  String get settingsTitle => 'Configurações';

  @override
  String get settingsSearchHint => 'Pesquisar configurações';

  @override
  String settingsNoMatch(String query) {
    return 'Nenhuma configuração corresponde a \"$query\"';
  }

  @override
  String get settingsSectionAccount => 'Conta e sincronização';

  @override
  String get settingsSectionSources => 'Fontes';

  @override
  String get settingsSectionPlayback => 'Reprodução';

  @override
  String get settingsSectionReading => 'Leitura';

  @override
  String get settingsSectionHistory => 'Histórico';

  @override
  String get settingsSectionDownloads => 'Downloads';

  @override
  String get settingsSectionInterface => 'Interface';

  @override
  String get settingsSectionNotifications => 'Notificações';

  @override
  String get settingsSectionAdvanced => 'Avançado';

  @override
  String get settingsSectionAbout => 'Sobre';

  @override
  String get settingsSectionAccountSummary =>
      'Rastreadores, Discord, backup, sincronização';

  @override
  String get settingsSectionSourcesSummary =>
      'Provedores, fonte ativa, atualizações';

  @override
  String get settingsSectionPlaybackSummary =>
      'Qualidade, reprodução automática, velocidade';

  @override
  String get settingsSectionReadingSummary =>
      'Padrões de leitura de mangá e novelas';

  @override
  String get settingsSectionHistorySummary => 'Séries que você assistiu';

  @override
  String get settingsSectionDownloadsSummary =>
      'Downloads, armazenamento, torrents';

  @override
  String get settingsSectionInterfaceSummary =>
      'Aparência, idioma, layout da pesquisa';

  @override
  String get settingsSectionNotificationsSummary =>
      'Alertas de novos episódios';

  @override
  String get settingsSectionAdvancedSummary => 'DNS, privacidade, logs';

  @override
  String get settingsSectionAboutSummary => 'Atualizações, suporte, versão';

  @override
  String get couldNotExportLogs => 'Não foi possível exportar os logs';

  @override
  String get logsShareSubject => 'Logs do Hutatsu';

  @override
  String get signInSubtitle =>
      'Sincronize sua lista, histórico e continuar assistindo';

  @override
  String get signInSubtitleTv => 'Sincronize sua lista e continuar assistindo';

  @override
  String get connections => 'Conexões';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => 'Rich Presence — mostre seu status';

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
  String get watchParty => 'Assistir juntos';

  @override
  String get watchPartySubtitle => 'Crie ou entre em uma sessão com amigos';

  @override
  String get signInToWatchTogether => 'Entre para ver juntos';

  @override
  String get syncLibraryToCloud => 'Sincronizar biblioteca com a nuvem';

  @override
  String get syncLibraryToCloudSubtitle =>
      'Reenviar histórico e lista para esta conta';

  @override
  String get signInFirst => 'Entre primeiro';

  @override
  String get reconnectToSyncLibrary =>
      'Reconecte para sincronizar sua biblioteca.';

  @override
  String get syncingLibraryToCloud =>
      'Sincronizando sua biblioteca com a nuvem…';

  @override
  String get backupAndRestore => 'Backup e restauração';

  @override
  String get backupAndRestoreSubtitle =>
      'Salve suas fontes, lista e configurações';

  @override
  String get providers => 'Provedores';

  @override
  String providersEnabledCount(int count) {
    return '$count ativados';
  }

  @override
  String get activeSource => 'Fonte ativa';

  @override
  String get streamingServices => 'Serviços de streaming';

  @override
  String get streamingServicesSubtitle =>
      'Veja o que cada serviço oferece onde você está';

  @override
  String get streamingServicesEmpty => 'Nenhum serviço listado para este país';

  @override
  String get streamingServicesMetadataNote =>
      'Apenas navegação — os títulos continuam sendo reproduzidos pelas suas próprias fontes';

  @override
  String get pinAsHomeRow => 'Fixar como linha do início';

  @override
  String get unpinHomeRow => 'Desafixar';

  @override
  String pinLimitReached(int count) {
    return 'Você pode fixar até $count serviços';
  }

  @override
  String get streamingRegion => 'Região de streaming';

  @override
  String get streamingRegionSubtitle => 'Catálogo de qual país exibir';

  @override
  String get sourceHealth => 'Estado das fontes';

  @override
  String get sourceHealthSubtitle => 'Teste quais fontes estão funcionando';

  @override
  String get sourceUpdates => 'Atualizações das fontes';

  @override
  String get sourceUpdatesSubtitle =>
      'Avise quando as fontes instaladas tiverem atualizações';

  @override
  String get autoUpdateExtensions => 'Atualizar extensões automaticamente';

  @override
  String get autoUpdateExtensionsSubtitle =>
      'Atualize as fontes instaladas automaticamente ao abrir';

  @override
  String get playback => 'Reprodução';

  @override
  String get playbackSubtitle => 'Qualidade, reprodução automática, velocidade';

  @override
  String get reader => 'Leitor';

  @override
  String get readerSubtitle => 'Padrões de leitura de mangá e novelas';

  @override
  String get history => 'Histórico';

  @override
  String get historySubtitle => 'Séries que você assistiu';

  @override
  String get downloads => 'Downloads';

  @override
  String get downloadsSubtitle => 'Gerencie seus episódios baixados';

  @override
  String get downloadsSubtitleTv => 'Assista offline';

  @override
  String get storage => 'Armazenamento';

  @override
  String get storageSubtitle => 'Gerencie o espaço usado pelo app';

  @override
  String get torrents => 'Torrents';

  @override
  String get torrentsSubtitle => 'Configurações de streaming e dados';

  @override
  String get appearance => 'Aparência';

  @override
  String get appearanceSubtitle => 'Cor de destaque, selos nos pôsteres';

  @override
  String get searchLayout => 'Layout da pesquisa';

  @override
  String get searchLayoutSubtitle =>
      'Como os resultados entre fontes são exibidos';

  @override
  String get searchLayoutBlurb =>
      'Como os resultados entre fontes são exibidos. Vertical = uma grade por fonte; Horizontal = uma linha rolável por fonte.';

  @override
  String get searchLayoutVertical => 'Vertical (grade)';

  @override
  String get searchLayoutHorizontal => 'Horizontal (linhas)';

  @override
  String get batchDownloadStyle => 'Estilo do download em lote';

  @override
  String get batchDownloadStyleSubtitle =>
      'Como fica a tela de vários episódios';

  @override
  String get batchDownloadStyleBlurb =>
      'A tela mostrada quando você baixa uma temporada inteira. Os dois baixam exatamente o mesmo — só o seletor tem um visual diferente.';

  @override
  String get batchDownloadClassic => 'Clássico';

  @override
  String get batchDownloadClassicBlurb =>
      'A tela completa com uma grade de miniaturas por episódio.';

  @override
  String get batchDownloadMinimal => 'Mínimo';

  @override
  String get batchDownloadMinimalBlurb =>
      'Um seletor de número — escolha quantos episódios baixar.';

  @override
  String get notifications => 'Notificações';

  @override
  String get notificationsSubtitle =>
      'Alertas de novos episódios para séries acompanhadas';

  @override
  String get dns => 'DNS';

  @override
  String get dnsSubtitle =>
      'Contornar bloqueios do provedor de internet nas fontes CS';

  @override
  String get dnsBlurb =>
      'DNS criptografado para fontes CloudStream — ajuda a contornar bloqueios do provedor de internet. Desligado = sua conexão normal.';

  @override
  String get dnsOffTvSubtitle =>
      'Desligado · contornar bloqueios nas fontes CS';

  @override
  String get privacy => 'Privacidade';

  @override
  String get privacySubtitle => 'Fontes NSFW';

  @override
  String get shareLogs => 'Compartilhar logs';

  @override
  String get shareLogsSubtitle =>
      'Envie um log de diagnóstico para ajudar a corrigir um problema';

  @override
  String get sendingReport => 'Enviando relatório…';

  @override
  String get reportSent => 'Relatório enviado';

  @override
  String reportSentBody(String ref) {
    return 'Obrigado. Se você nos contar o que aconteceu, cite este código: $ref';
  }

  @override
  String get about => 'Sobre';

  @override
  String versionLabel(String version) {
    return 'v$version';
  }

  @override
  String get contributors => 'Colaboradores';

  @override
  String get website => 'Site';

  @override
  String get communityChat => 'Chat da comunidade';

  @override
  String get joinTheServer => 'Entrar no servidor';

  @override
  String get viewTheSourceCode => 'Ver o código-fonte';

  @override
  String get howItWorks => 'Como funciona';

  @override
  String get howItWorksSubtitle => 'Novo por aqui? Um guia rápido';

  @override
  String get checkForUpdates => 'Verificar atualizações';

  @override
  String get checkForUpdatesSubtitle => 'Obtenha a última versão no GitHub';

  @override
  String get checkingForUpdates => 'Verificando atualizações…';

  @override
  String get betaUpdates => 'Atualizações beta';

  @override
  String get betaUpdatesSubtitle =>
      'Receba versões preliminares antes — podem ser instáveis';

  @override
  String get supportTheApp => 'Apoie o app';

  @override
  String get buyMeACoffee => 'Me pague um café';

  @override
  String get leadDeveloper => 'Desenvolvedor principal';

  @override
  String get addCloudStreamRepository => 'Adicionar repositório CloudStream';

  @override
  String get installCloudStreamSources => 'Instalar fontes CloudStream';

  @override
  String get connectionsTvSubtitle => 'AniList, MyAnimeList, Simkl';

  @override
  String get profile => 'Perfil';

  @override
  String get profileLock => 'Bloqueio de perfil';

  @override
  String get profileLockSubtitle => 'Pedir um PIN antes de abrir este perfil';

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
  String get changeProfile => 'Alterar perfil?';

  @override
  String get chooseWhoIsWatching => 'Escolha quem está assistindo.';

  @override
  String get home => 'Início';

  @override
  String get myList => 'Minha lista';

  @override
  String get forYou => 'PARA VOCÊ';

  @override
  String get browseTab => 'EXPLORAR';

  @override
  String get explore => 'Explore';

  @override
  String get menu => 'Menu';

  @override
  String get schedule => 'Agenda';

  @override
  String get scheduleExportIcs => 'Exportar calendário (.ics)';

  @override
  String get scheduleExportIcsBlocked =>
      'A exportação do calendário não está disponível para perfis infantis, no modo anônimo ou antes de o perfil carregar.';

  @override
  String get scheduleExportIcsEmpty =>
      'Ainda não há nada próximo para exportar.';

  @override
  String get scheduleExportIcsFailed => 'A exportação do calendário falhou.';

  @override
  String get scheduleExportBlocked =>
      'A exportação do calendário está indisponível agora para proteger a privacidade deste perfil.';

  @override
  String get scheduleExportEmpty =>
      'Ainda não há episódios seguidos para exportar.';

  @override
  String get pressBackAgainToExit => 'Pressione VOLTAR novamente para sair';

  @override
  String get pressBackAgainToExitTv => 'Pressione voltar novamente para sair';

  @override
  String get selectSource => 'Selecionar fonte';

  @override
  String get accentWallpaper => 'Papel de parede';

  @override
  String get accentCoral => 'Coral';

  @override
  String get accentBlue => 'Azul';

  @override
  String get accentViolet => 'Violeta';

  @override
  String get accentEmerald => 'Esmeralda';

  @override
  String get accentAmber => 'Âmbar';

  @override
  String get accentRose => 'Rosa';

  @override
  String get accentCyan => 'Ciano';

  @override
  String get accentCrimson => 'Carmesim';

  @override
  String get shaderOff => 'Desligado';

  @override
  String get shaderOffDesc => 'Sem realce';

  @override
  String get shaderSharpen => 'Nitidez';

  @override
  String get shaderSharpenDesc =>
      'Recupera detalhes — melhor para fontes limpas';

  @override
  String get shaderDeblur => 'Desfocar';

  @override
  String get shaderDeblurDesc => 'Recuperação suave — para fontes desfocadas';

  @override
  String get shaderDenoise => 'Reduzir ruído';

  @override
  String get shaderDenoiseDesc => 'Limpa o granulado — para fontes comprimidas';

  @override
  String get shaderTierHigh => 'GPU de alto desempenho';

  @override
  String get shaderTierHighDesc =>
      'Upscalers VL pesados + escala HQ — exige uma GPU forte';

  @override
  String get shaderTierMid => 'GPU intermediária';

  @override
  String get shaderTierMidDesc =>
      'Upscalers leves + deband — suave na maioria dos celulares';

  @override
  String get playerInfoResolution => 'Resolução';

  @override
  String get playerInfoSource => 'Fonte';

  @override
  String get playerInfoQuality => 'Qualidade';

  @override
  String get playerInfoVideoCodec => 'Codec de vídeo';

  @override
  String get playerInfoAudioCodec => 'Codec de áudio';

  @override
  String get playerInfoFrameRate => 'Taxa de quadros';

  @override
  String get playerInfoVideoBitrate => 'Taxa de bits do vídeo';

  @override
  String get playerInfoBuffer => 'Buffer';

  @override
  String get playerInfoDroppedFrames => 'Quadros perdidos';

  @override
  String get playerInfoDecoder => 'Decodificador';

  @override
  String get playerInfoSpeed => 'Velocidade';

  @override
  String get playerInfoAudioTrack => 'Faixa de áudio';

  @override
  String get playerInfoSubtitleTrack => 'Faixa de legenda';

  @override
  String get playerInfoAudioBoost => 'Reforço de áudio';

  @override
  String get statusPlanToWatch => 'Planejar assistir';

  @override
  String get statusWatching => 'Assistindo';

  @override
  String get statusCompleted => 'Concluído';

  @override
  String get statusPaused => 'Pausado';

  @override
  String get statusDropped => 'Abandonado';

  @override
  String get statusPlanning => 'Planejando';

  @override
  String get statusReading => 'Lendo';

  @override
  String get statusPlanToRead => 'Planejar ler';

  @override
  String providerHavingAMoment(String name) {
    return '$name está de mau humor';
  }

  @override
  String get providerHavingAMomentBody =>
      'Não está respondendo agora. Dê um minuto — ou troque o provedor de metadados nas Configurações.';

  @override
  String sourceNotAnswering(String name) {
    return '$name não está respondendo';
  }

  @override
  String get sourceNotAnsweringBody =>
      'Pode estar fora do ar ou bloqueando requisições. Tente de novo ou troque de fonte pelo menu do topo.';

  @override
  String providerNeedsBreather(String name) {
    return '$name precisa de uma pausa';
  }

  @override
  String providerNeedsBreatherBody(int seconds) {
    return 'Pedimos vezes demais. Tente de novo em ${seconds}s.';
  }

  @override
  String get showingWhatWeHave =>
      'Pode estar fora do ar, ou sua rede está bloqueando. Aqui está o que já tínhamos.';

  @override
  String get titleLanguage => 'Idioma dos títulos';

  @override
  String get titleLanguageSubtitle => 'Como os títulos do AniList são exibidos';

  @override
  String get titleLanguageNative => 'Original';

  @override
  String get homeRowsLayout => 'Editando';

  @override
  String get homeRows => 'Personalizar o Início';

  @override
  String get homeRowsSubtitle => 'Escolha o que aparece no Início';

  @override
  String get homeRowsFromYourLists => 'Das suas listas';

  @override
  String get homeRowsDiscover => 'Descobrir';

  @override
  String get homeRowsHelp =>
      'Arraste para reordenar. Desligue uma linha para ocultá-la.';

  @override
  String homeRowTrackerContinue(String tracker) {
    return 'Continuar no $tracker';
  }

  @override
  String get trackerCaughtUp => 'Em dia';

  @override
  String get homeRowNewEpisodes => 'Novos episódios';

  @override
  String get modeStreaming => 'Streaming';

  @override
  String get modeManga => 'Mangá';

  @override
  String get modeNovel => 'Novela';

  @override
  String get relativeToday => 'Hoje';

  @override
  String get relativeYesterday => 'Ontem';

  @override
  String relativeDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'há $count dias',
      one: 'há $count dia',
    );
    return '$_temp0';
  }

  @override
  String relativeWeeksAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'há $count semanas',
      one: 'há $count semana',
    );
    return '$_temp0';
  }

  @override
  String relativeMonthsAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'há $count meses',
      one: 'há $count mês',
    );
    return '$_temp0';
  }

  @override
  String relativeYearsAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'há $count anos',
      one: 'há $count ano',
    );
    return '$_temp0';
  }

  @override
  String get bootErrorTitle => 'O Hutatsu não terminou de iniciar';

  @override
  String get bootErrorBody =>
      'Algo salvo neste dispositivo está impedindo que ele abra. Nada foi perdido — sua conta e o que está sincronizado na nuvem estão seguros.';

  @override
  String get resetAppData => 'Redefinir dados do app';

  @override
  String get resetAppDataTitle => 'Redefinir dados do app?';

  @override
  String get resetAppDataBody =>
      'Isso apaga o que o Hutatsu salvou neste dispositivo para que ele comece do zero.\n\nSua conta e o que está sincronizado na nuvem não são afetados — entre novamente e sua biblioteca volta.';

  @override
  String get resetAppDataDone =>
      'Feche o Hutatsu completamente e abra de novo.';

  @override
  String get detailsCopied => 'Detalhes copiados — envie para nós';

  @override
  String get copyDetails => 'Copiar detalhes';

  @override
  String get goodToHaveYouHere => 'Que bom ter você aqui.';

  @override
  String get onboardingIntro =>
      'Anime, mangá e novelas — tudo em um app, do seu jeito.';

  @override
  String get youChooseWhatsInside => 'Você escolhe o que tem dentro';

  @override
  String get addTheSourcesYouWant =>
      'Adicione as fontes que quiser — veja como.';

  @override
  String get openProviders => 'Abrir Provedores';

  @override
  String get pickStreamingMangaOrNovels =>
      'Escolha streaming, mangá ou novelas';

  @override
  String get pasteInARepositoryLink => 'Cole um link de repositório';

  @override
  String get browseAndGrab => 'Navegue e escolha o que quiser';

  @override
  String get readyWhenYouAre => 'Pronto quando você estiver.';

  @override
  String get addSourcesNow => 'Adicionar fontes agora';

  @override
  String get illDoItLater => 'Vou fazer depois';

  @override
  String get howToUseTheApp => 'Como usar o app';

  @override
  String get aFewTapsToAnything => 'Poucos toques até qualquer coisa.';

  @override
  String get findSomething => 'Encontrar algo';

  @override
  String get watchIt => 'Assistir';

  @override
  String get ifItWontLoad => 'Se não carregar';

  @override
  String get saveForOffline => 'Salvar para offline';

  @override
  String get commonQuestions => 'Perguntas comuns';

  @override
  String get noCommunityContributorsYet =>
      'Nenhum colaborador da comunidade ainda.';

  @override
  String get paged => 'Paginado';

  @override
  String get vertical => 'Vertical';

  @override
  String get tapZonesReset => 'Zonas de toque redefinidas';

  @override
  String get noUPIAppFoundUPIIDCopiedPasteItInYourUPIApp =>
      'Nenhum app UPI encontrado — ID UPI copiado, cole no seu app UPI';

  @override
  String get donateWithPayPal => 'Doar com PayPal';

  @override
  String get payViaUPI => 'Pagar via UPI';

  @override
  String get copyUPIID => 'Copiar ID UPI';

  @override
  String get readingMode => 'Modo de leitura';

  @override
  String get fit => 'Ajustar';

  @override
  String get paperPageTurn => 'Paper turn (single-page only)';

  @override
  String get background => 'Fundo';

  @override
  String get colourFilter => 'Filtro de cor';

  @override
  String get orientationLock => 'Bloquear orientação';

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
  String get doublePageLandscape => 'Página dupla (paisagem)';

  @override
  String get pairFacingPagesInALandscapeSpread =>
      'Parear páginas opostas em uma diagramação paisagem';

  @override
  String get cropBorders => 'Cortar bordas';

  @override
  String get trimNearUniformEdgeMarginsFromAPage =>
      'Remover margens laterais quase uniformes de uma página';

  @override
  String get preloadPages => 'Pré-carregar páginas';

  @override
  String get showPageNumber => 'Show page number';

  @override
  String get keepScreenOn => 'Manter a tela ligada';

  @override
  String get readerFullscreen => 'Tela cheia';

  @override
  String get tapZones => 'Zonas de toque';

  @override
  String get whatTappingEachPartOfThePageDoes =>
      'O que cada parte da página faz ao toque';

  @override
  String get font => 'Tipo de letra';

  @override
  String get addFont => 'Adicionar tipo de letra';

  @override
  String get couldntAddFont => 'Não foi possível adicionar esse tipo de letra';

  @override
  String get theme => 'Tema';

  @override
  String get fontSize => 'Tamanho da letra';

  @override
  String get lineHeight => 'Altura da linha';

  @override
  String get margin => 'Margem';

  @override
  String get justifyText => 'Justificar texto';

  @override
  String get textDirection => 'Direção do texto';

  @override
  String get paragraphSpacing => 'Espaçamento entre parágrafos';

  @override
  String get paginated => 'Paginado';

  @override
  String get bookStylePagesInsteadOfAContinuousScroll =>
      'Páginas em estilo de livro em vez de rolagem contínua';

  @override
  String get enableNSFWSources => 'Ativar fontes NSFW?';

  @override
  String get showNSFWAniyomiSources => 'Mostrar fontes NSFW do Aniyomi?';

  @override
  String get incognitoMode => 'Modo incógnito';

  @override
  String get pauseHistoryTrackingDiscordPresence =>
      'Pausar histórico, rastreamento e Rich Presence do Discord';

  @override
  String get enableNSFWSources2 => 'Ativar fontes NSFW';

  @override
  String get showSourcesMarked18 => 'Mostrar fontes marcadas como 18+';

  @override
  String get showNSFWSources => 'Mostrar fontes NSFW';

  @override
  String get adultAniyomiExtensions => 'Extensões adultas do Aniyomi';

  @override
  String get opensubtitlesAPIKey => 'Chave de API do OpenSubtitles';

  @override
  String get pasteYourKey => 'Cole sua chave';

  @override
  String get createAFreeKeyAtOpensubtitlesComConsumers =>
      'Crie uma chave gratuita em opensubtitles.com → Consumers.';

  @override
  String get shaderDownloadFailedCheckNetwork =>
      'Falha ao baixar o shader — verifique a rede';

  @override
  String get anime4kEnhancement => 'Realce Anime4K';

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
  String get anime4kGPUTier => 'Nível da GPU para Anime4K';

  @override
  String get cacheCleared => 'Cache limpo';

  @override
  String get videoBufferSize => 'Tamanho do buffer de vídeo';

  @override
  String get videoBufferLength => 'Duração do buffer de vídeo';

  @override
  String get playerInfoOverlay => 'Painel de informações do player';

  @override
  String get defaultQuality => 'Qualidade padrão';

  @override
  String get videoDecoder => 'Decodificador de vídeo';

  @override
  String get videoRenderer => 'Renderizador de vídeo';

  @override
  String get defaultAudio => 'Áudio padrão';

  @override
  String get defaultSpeed => 'Velocidade padrão';

  @override
  String get doubleTapSkip => 'Pular com dois toques';

  @override
  String get closeConfirmation => 'Confirmação de saída';

  @override
  String get megaskipDuration => 'Duração do MegaSkip';

  @override
  String get defaultPlayer => 'Player padrão';

  @override
  String get defaultAudioAnimeSubDub =>
      'Áudio padrão (legendado/dublado de anime)';

  @override
  String get builtIn => 'Integrado';

  @override
  String get playerControls => 'Controles do player';

  @override
  String get reorderOrHideTheButtonsOnThePlayerBar =>
      'Reordene ou oculte os botões na barra do player';

  @override
  String get resumePlayback => 'Retomar reprodução';

  @override
  String get continueFromWhereYouLeftOff => 'Continuar de onde você parou';

  @override
  String get askBeforeJumping => 'Perguntar antes de pular';

  @override
  String get autoAddToMyList => 'Adicionar automaticamente à Minha lista';

  @override
  String get addATitleToMyListWhenYouStartWatchingIt =>
      'Adicionar um título à Minha lista quando você começar a assistir';

  @override
  String get autoTrack => 'Rastreamento automático';

  @override
  String get confirm => 'confirmar';

  @override
  String get autoplayNextEpisode =>
      'Reproduzir o próximo episódio automaticamente';

  @override
  String get autoSkipFillerEpisodes =>
      'Pular episódios de filler automaticamente';

  @override
  String get autoplayTrailer => 'Reproduzir trailer automaticamente';

  @override
  String get playATitleSTrailerOnItsDetailPage =>
      'Reproduzir o trailer de um título na página de detalhes';

  @override
  String get playTrailersInHD => 'Reproduzir trailers em HD';

  @override
  String get skipIntroButton => 'Botão de pular abertura';

  @override
  String get showSkipOpeningEndingOnAnimeWhenDetected =>
      'Mostrar Pular abertura/encerramento em anime (quando detectado)';

  @override
  String get autoSkipOpening => 'Pular abertura automaticamente';

  @override
  String get jumpPastTheOPOnItsOwnNoTap =>
      'Pular a abertura sozinha, sem tocar';

  @override
  String get autoSkipRecap => 'Pular resumo automaticamente';

  @override
  String get jumpPastThePreviouslyOnRecapNoTap =>
      'Pular o resumo \"anteriormente\", sem tocar';

  @override
  String get autoSkipEnding => 'Pular encerramento automaticamente';

  @override
  String get jumpPastTheEDOnItsOwnNoTap =>
      'Pular o encerramento sozinho, sem tocar';

  @override
  String get megaskipButton => 'Botão MegaSkip';

  @override
  String get aJumpForwardButtonInThePlayerAnyVideo =>
      'Um botão de avançar no player (qualquer vídeo)';

  @override
  String get seekButton => 'Mostrar botões de avanço do vídeo';

  @override
  String get seekButtonDescription =>
      'Mostrar botões de avançar e voltar no player';

  @override
  String get seekButtonDuration => 'Duração do avanço';

  @override
  String get selectSeekButtonDurationDescription =>
      'Escolha a duração do avanço para os botões';

  @override
  String get nativeTVPlayer => 'Player nativo da TV';

  @override
  String get tvDecoderMode => 'TV decoder priority';

  @override
  String get tvDecoderHardwareOnly => 'Hardware only';

  @override
  String get tvDecoderHardwareFirst => 'Hardware first (software fallback)';

  @override
  String get tvDecoderSoftwareFirst => 'Software first (hardware fallback)';

  @override
  String get softwareAudioDolbyDTS => 'Áudio por software (Dolby/DTS)';

  @override
  String get seekPreviewOnline => 'Prévia do avanço (online)';

  @override
  String get thumbnailsWhileScrubbingStreamsCostsExtraData =>
      'Miniaturas ao arrastar a reprodução — gasta mais dados';

  @override
  String get inAppMiniPlayer => 'In-app mini-player';

  @override
  String get inAppMiniPlayerSubtitle =>
      'Keep watching while browsing Hutatsu. Pinch to resize.';

  @override
  String get autoPictureInPicture => 'Picture-in-picture automático';

  @override
  String get shrinkToAFloatingWindowWhenYouLeaveTheApp =>
      'Reduzir a uma janela flutuante quando você sair do app';

  @override
  String get showQualityLabel => 'Mostrar rótulo de qualidade';

  @override
  String get plainQualityTextEG1080pOnTheTopBarRight =>
      'Texto de qualidade simples (ex.: 1080p) à direita na barra superior';

  @override
  String get gestureControls => 'Controles por gestos';

  @override
  String get swipeLeftForBrightnessRightForVolume =>
      'Deslize para a esquerda para o brilho, para a direita para o volume';

  @override
  String get swipeToSeek => 'Deslize para avançar';

  @override
  String get dragLeftOrRightAcrossTheVideoToScrub =>
      'Arraste para a esquerda ou direita no vídeo para navegar';

  @override
  String get holdFor2Speed => 'Segure para velocidade 2×';

  @override
  String get longPressTheVideoToPlayAt2WhileHeld =>
      'Toque e segure o vídeo para reproduzir em 2× enquanto mantiver pressionado';

  @override
  String get clearImageVideoCache => 'Limpar cache de imagens e vídeos';

  @override
  String get styledSubtitlesLibass => 'Legendas estilizadas (libass)';

  @override
  String get subtitleStyle => 'Estilo das legendas';

  @override
  String get requiredForOnlineSubtitleSearch =>
      'Necessário para pesquisar legendas online';

  @override
  String get subtitleLanguage => 'Idioma das legendas';

  @override
  String get autoDownloadSubtitles => 'Baixar legendas automaticamente';

  @override
  String get whenTheSourceHasNoSubtitleInYourLanguage =>
      'Quando a fonte não tiver legenda no seu idioma';

  @override
  String get autoTranslateSubtitles => 'Traduzir legendas automaticamente';

  @override
  String get translateToYourLanguageOnPlayWhenTheSourceHasNone =>
      'Traduzir para o seu idioma ao reproduzir (quando a fonte não tiver)';

  @override
  String get translateSubtitlesTo => 'Traduzir legendas para';

  @override
  String get pickALanguage => 'Escolha um idioma';

  @override
  String get customColour => 'Cor personalizada';

  @override
  String get materialYou => 'Material You';

  @override
  String get coloursFromYourWallpaper => 'Cores do seu papel de parede';

  @override
  String get pureBlackBackground => 'Fundo totalmente preto';

  @override
  String get trueBlackForOLED => 'Preto puro para OLED';

  @override
  String get posterBadges => 'Selos nos pôsteres';

  @override
  String get qualityAndSubDubBadges =>
      'Selos de nota, qualidade e Legendado/Dublado';

  @override
  String get animateLists => 'Animar listas';

  @override
  String get cardsFadeInAsYouScroll =>
      'Os cartões aparecem suavemente ao rolar';

  @override
  String get animationStyle => 'Estilo de animação';

  @override
  String get turnOffMaterialYouToPickAColourYourself =>
      'Desligue o Material You para escolher uma cor manualmente';

  @override
  String get removableDrive => 'Unidade removível';

  @override
  String get chooseFolder => 'Escolher pasta…';

  @override
  String get resetToDefault => 'Redefinir para o padrão';

  @override
  String get connected => 'Conectado';

  @override
  String get imageCacheCleared => 'Cache de imagens limpo';

  @override
  String get providerCacheCleared => 'Cache do provedor limpo';

  @override
  String get clearImageCache => 'Limpar cache de imagens';

  @override
  String get clearProviderCache => 'Limpar cache do provedor';

  @override
  String get showTitleE2 => 'Mostrar título · E2';

  @override
  String get pinned => 'Fixado';

  @override
  String get exoplayerSpikeDev => 'Teste do ExoPlayer (dev)';

  @override
  String get sp0TestSurfaceViewPlaybackSmoothness =>
      'SP0 — testar a suavidade da reprodução com SurfaceView';

  @override
  String get pasteDiscordToken => 'Cole o token do Discord';

  @override
  String get yourDiscordUserToken => 'Seu token de usuário do Discord';

  @override
  String get pasteToken => 'Cole o token';

  @override
  String get useMobileDataForTorrents => 'Usar dados móveis para torrents';

  @override
  String get discordConnected => 'Discord conectado';

  @override
  String get disconnectDiscord => 'Desconectar o Discord?';

  @override
  String get notConfigured => 'Não configurado';

  @override
  String get aDiscordApplicationIDMustBeSetInTheBuildFirst =>
      'Um Discord Application ID precisa ser definido na compilação primeiro.';

  @override
  String get richPresence => 'Rich Presence';

  @override
  String get showWhatYouReWatchingOnYourProfile =>
      'Mostre no seu perfil o que você está assistindo';

  @override
  String get signInToLinkYourAccount => 'Entre para vincular sua conta';

  @override
  String get autoSync => 'Sincronização automática';

  @override
  String
  get disconnectingHereOnlySignsThisTrackerOutOnTheTVYourPhoneStaysConnected =>
      'Desconectar aqui só desloga este rastreador na TV — seu celular continua conectado.';

  @override
  String get continueWatching => 'Continuar assistindo';

  @override
  String get continueReading => 'Continuar lendo';

  @override
  String get seeAll => 'Ver tudo';

  @override
  String get libraryLabel => 'Biblioteca';

  @override
  String get sortBy => 'Ordenar por';

  @override
  String get newEpisodeBadges => 'New episode badges';

  @override
  String get comingSoonShort => 'Soon';

  @override
  String get newCategory => 'Nova categoria';

  @override
  String get personaGym => 'Persona, Gym, …';

  @override
  String get deleteCategory => 'Excluir categoria';

  @override
  String get yourTitlesStayOnlyTheLabelGoes =>
      'Seus títulos permanecem — só o rótulo sai';

  @override
  String get renameCategory => 'Renomear categoria';

  @override
  String get manageTrackers => 'Gerenciar rastreadores';

  @override
  String get trackers => 'Rastreadores';

  @override
  String get showLabel => 'Mostrar';

  @override
  String get couldnTLoadPullToRefresh =>
      'Não foi possível carregar — puxe para atualizar';

  @override
  String get noTitlesInThisList => 'Nenhum título nesta lista';

  @override
  String get signInToBuildYourList => 'Entre para montar sua lista';

  @override
  String get signInToBuildYourListDesc =>
      'Save and track your favourite anime, manga, and novels.';

  @override
  String get titlesYouAddAppearHere =>
      'Os títulos que você adicionar aparecem aqui';

  @override
  String get couldnTLoadTryAgainFromSettings =>
      'Não foi possível carregar — tente de novo nas Configurações';

  @override
  String get search2 => 'Pesquisar…';

  @override
  String get voiceSearch => 'Pesquisa por voz';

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
  String get allSources => 'Todas as fontes';

  @override
  String get currentSource => 'Fonte atual';

  @override
  String get searchFailedTryAgain => 'A pesquisa falhou — tente de novo';

  @override
  String get searchForSomethingToWatch => 'Procure algo para assistir';

  @override
  String get recentSearches => 'Pesquisas recentes';

  @override
  String get clearSearchHistory => 'Limpar histórico de pesquisa';

  @override
  String get checkTheSpellingOrTryADifferentTitle =>
      'Confira a grafia ou tente outro título.';

  @override
  String get browseSources => 'Navegar pelas fontes';

  @override
  String get thisSourceHasNoFilters => 'Esta fonte não tem filtros';

  @override
  String get searchIn => 'Pesquisar em';

  @override
  String get filters => 'Filtros';

  @override
  String get sourceFilters => 'Filtros da fonte';

  @override
  String get clearFilters => 'Limpar filtros';

  @override
  String get topPicks => 'Melhores escolhas';

  @override
  String get anime => 'Anime';

  @override
  String get moviesSeries => 'Filmes e séries';

  @override
  String get noSourcesInstalled => 'Nenhuma fonte instalada';

  @override
  String get fromYourResults => '· dos seus resultados';

  @override
  String get any => 'Qualquer';

  @override
  String get someSourcesDonTProvideGenres =>
      'algumas fontes não informam gêneros';

  @override
  String get searchInSources => 'Pesquisar nas fontes';

  @override
  String get turnAllOff => 'Desligar tudo';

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
  String get extensionsUpdated => 'Extensões atualizadas';

  @override
  String get incognito => 'Incógnito';

  @override
  String get reconnectToSync => 'Reconecte para sincronizar';

  @override
  String get yourSessionExpiredTapToSignInAndSyncYourLibrary =>
      'Sua sessão expirou — toque para entrar e sincronizar sua biblioteca.';

  @override
  String get solveCloudflare => 'Resolver Cloudflare';

  @override
  String get switchSource => 'Trocar de fonte';

  @override
  String get moviesTV => 'Filmes e TV';

  @override
  String get couldnTLoadComingSoonPullToRefresh =>
      'Não foi possível carregar os próximos — puxe para atualizar.';

  @override
  String get streamURL => 'URL do stream';

  @override
  String get exoplayerSurfaceViewSpikeSP0 =>
      'Teste do ExoPlayer com SurfaceView (SP0)';

  @override
  String get episodes => 'Episódios';

  @override
  String get season => 'Temporada';

  @override
  String get jumpToEpisode => 'Ir para o episódio…';

  @override
  String get preferredLanguage => 'Idioma preferido…';

  @override
  String get searchOnline => 'Pesquisar online…';

  @override
  String get onlineSubtitles => 'Legendas online';

  @override
  String get audioSubs => 'Áudio e legendas';

  @override
  String get nextEpisode => 'Próximo episódio';

  @override
  String get colour => 'Cor';

  @override
  String get snapshot => 'Captura';

  @override
  String get sleepTimer => 'Temporizador de sono';

  @override
  String get pictureInPicture => 'Picture-in-picture';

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
  String get playbackStats => 'Estatísticas de reprodução';

  @override
  String get sleepTimerOn => 'Temporizador de sono ativado';

  @override
  String get lockControls => 'Bloquear controles';

  @override
  String get chat => 'Chat';

  @override
  String get previousEpisode => 'Episódio anterior';

  @override
  String get nextEpisode2 => 'Próximo episódio';

  @override
  String get translated => 'Traduzido';

  @override
  String get thisSourceCanTBeCastTryAnotherSource =>
      'Não é possível transmitir esta fonte — tente outra.';

  @override
  String get rewind10Seconds => 'Voltar 10 segundos';

  @override
  String get forward10Seconds => 'Avançar 10 segundos';

  @override
  String get stopCasting => 'Parar transmissão';

  @override
  String get usingTheBuiltInPlayerForThisSource =>
      'Usando o player integrado para esta fonte.';

  @override
  String get closeVideo => 'Fechar o vídeo?';

  @override
  String get areYouSureYouWantToCloseTheVideo =>
      'Tem certeza de que deseja fechar o vídeo?';

  @override
  String get downloadInSettings => 'Baixar nas Configurações';

  @override
  String get getTheAnime4KShaders06MBThenTurnItOn =>
      'Baixe os shaders Anime4K (~0,6 MB) e depois ative';

  @override
  String get gpuTIER => 'NÍVEL DA GPU';

  @override
  String get endOfEpisode => 'Fim do episódio';

  @override
  String get closeAppWhenTimerEnds => 'Fechar o app quando o tempo terminar';

  @override
  String get exitTheAppToSaveBattery => 'Saia do app para economizar bateria';

  @override
  String get playNow => 'Assistir agora';

  @override
  String get skipRecap => 'Pular resumo';

  @override
  String get unlockControls => 'Desbloquear controles';

  @override
  String get tapToUnlock => 'Toque para desbloquear';

  @override
  String get subtitleDelay => 'Atraso da legenda';

  @override
  String get audioDelay => 'Atraso do áudio';

  @override
  String get androidPlayer => 'Player do Android (experimental)';

  @override
  String get androidPlayerUnavailable => 'O Player do Android não pôde iniciar';

  @override
  String get audioNormalization => 'Normalização de áudio';

  @override
  String get searchSubtitlesOnline => 'Pesquisar legendas online';

  @override
  String get loadFromFile => 'Carregar de um arquivo…';

  @override
  String get translateSubtitles => 'Traduzir legendas…';

  @override
  String get language => 'Idioma:';

  @override
  String get movieOrShowTitle => 'Título do filme ou da série';

  @override
  String get theQuickBrownFox => 'A rápida raposa marrom';

  @override
  String get seekBar => 'Barra de avanço';

  @override
  String get autoScrollSettings => 'Configurações de rolagem automática';

  @override
  String get autoScroll => 'Rolagem automática';

  @override
  String get touchThePageToPauseItPicksUpAgainWhenYouLetGo =>
      'Toque na página para pausar — ela retoma quando você soltar.';

  @override
  String get floatingButton => 'Botão flutuante';

  @override
  String get nextChapter => 'Próximo capítulo';

  @override
  String get orKeepPulling => 'ou continue arrastando';

  @override
  String get thatSTheLastChapter => 'Este é o último capítulo.';

  @override
  String get readerSettings => 'Configurações do leitor';

  @override
  String get noOtherChaptersLoadedYet =>
      'Nenhum outro capítulo carregado ainda';

  @override
  String get chapters => 'Capítulos';

  @override
  String get direction => 'Direção';

  @override
  String get autoWebtoonMode => 'Modo webtoon automático';

  @override
  String get pullToChangeChapter => 'Puxe para trocar de capítulo';

  @override
  String get volumeKeysTurnPages => 'Os botões de volume viram páginas';

  @override
  String get invertVolumeKeys => 'Inverter os botões de volume';

  @override
  String get brightness => 'Brilho';

  @override
  String get previousChapter => 'Capítulo anterior';

  @override
  String get thisTitle => 'Este título';

  @override
  String get nextChapter2 => 'Próximo capítulo →';

  @override
  String get textSize => 'Tamanho do texto';

  @override
  String get appliesStraightAway => 'Aplicado na hora';

  @override
  String get left => 'Esquerda';

  @override
  String get justify => 'Justificar';

  @override
  String get ltr => 'LTR';

  @override
  String get rtl => 'RTL';

  @override
  String get letterSpacing => 'Espaçamento entre letras';

  @override
  String get wordSpacing => 'Espaçamento entre palavras';

  @override
  String get alignment => 'Alinhamento';

  @override
  String get a => 'A';

  @override
  String get searchEpisodes => 'Pesquisar episódios';

  @override
  String get titleOrEpisodeNumber => 'Título ou número do episódio';

  @override
  String get failedToLoadThisTitle => 'Falha ao carregar este título';

  @override
  String get offlineTitle => 'Você está offline';

  @override
  String get offlineBody => 'Verifique sua conexão e tente de novo.';

  @override
  String get backOnline => 'Back online';

  @override
  String get noInternet => 'No internet connection';

  @override
  String get changeStatus => 'Alterar status';

  @override
  String get tracking => 'Rastreamento';

  @override
  String get noEpisodesAvailableFromThisSource =>
      'Nenhum episódio disponível nesta fonte';

  @override
  String get episodesNotYetAired => 'Episodes not yet aired — check back later';

  @override
  String get noEpisodesMatchYourSearch =>
      'Nenhum episódio corresponde à sua pesquisa';

  @override
  String get everyChapterIsAlreadyDownloaded =>
      'Todos os capítulos já foram baixados';

  @override
  String get downloadChapters => 'Baixar capítulos';

  @override
  String get thisWillTakeAWhileAndUseALotOfStorage =>
      'Isso vai demorar e usar bastante armazenamento';

  @override
  String get findEpisode => 'Encontrar episódio';

  @override
  String get findChapter => 'Find chapter';

  @override
  String get refreshChapters => 'Atualizar capítulos';

  @override
  String get refreshEpisodes => 'Atualizar episódios';

  @override
  String get reverseList => 'Inverter lista';

  @override
  String get seasons => 'Temporadas';

  @override
  String get goToEpisode => 'Ir para o episódio';

  @override
  String get episodeNumber => 'Número do episódio';

  @override
  String get cancelDownload => 'Cancelar download';

  @override
  String get downloaded => 'Baixado';

  @override
  String get downloadChapter => 'Baixar capítulo';

  @override
  String get deleteDownload => 'Excluir download';

  @override
  String get resumeDownload => 'Retomar download';

  @override
  String get status => 'Status';

  @override
  String get year => 'Ano';

  @override
  String get studio => 'Estúdio';

  @override
  String get genres => 'Gêneros';

  @override
  String get synopsis => 'Sinopse';

  @override
  String get readMore => 'Ler mais';

  @override
  String get downloadChooseServer => 'Baixar · escolher servidor';

  @override
  String get noDownloadSourcesFound => 'Nenhuma fonte de download encontrada';

  @override
  String get audio => 'Áudio';

  @override
  String get noEpisodesMatch => 'Nenhum episódio corresponde';

  @override
  String get selectEpisodes => 'Selecionar episódios';

  @override
  String get startFrom => 'Começar a partir de';

  @override
  String get jumpToEpisode2 => 'Ir para o episódio';

  @override
  String get downloadEpisodes => 'Baixar episódios';

  @override
  String get noEpisodes => 'Nenhum episódio';

  @override
  String get dub2 => 'dublado';

  @override
  String get autoBestAvailable => 'Automático · melhor disponível';

  @override
  String get linksReloaded => 'Links recarregados';

  @override
  String get noSourcesFoundForThisEpisode =>
      'Nenhuma fonte encontrada para este episódio';

  @override
  String get starring => 'Elenco';

  @override
  String get creators => 'Criadores';

  @override
  String get notify => 'Avisar';

  @override
  String get stopAlerts => 'Parar alertas';

  @override
  String get trackedEditStatusScoreProgress =>
      'Rastreado — editar status, nota e progresso';

  @override
  String get openSourceSite => 'Abrir o site da fonte';

  @override
  String get signInToSource => 'Entrar';

  @override
  String get welcomeBack => 'Bem-vindo de volta';

  @override
  String get signInToSyncYourListAcrossDevices =>
      'Entre para sincronizar sua lista entre dispositivos.';

  @override
  String get logIn => 'Entrar';

  @override
  String get passwordMustBeAtLeast8Characters =>
      'A senha deve ter pelo menos 8 caracteres';

  @override
  String get createAccount => 'Criar conta';

  @override
  String get saveYourListAndContinueWatchingAnywhere =>
      'Salve sua lista e continue assistindo em qualquer lugar.';

  @override
  String get notSignedIn => 'Não conectado';

  @override
  String get noAccountConnected => 'Nenhuma conta conectada';

  @override
  String get haveTheApp => 'Tem o app?';

  @override
  String get noApp => 'Sem o app?';

  @override
  String get resetPassword => 'Redefinir senha';

  @override
  String get youExampleCom => 'you@example.com';

  @override
  String get sendLink => 'Enviar link';

  @override
  String get email => 'E-mail';

  @override
  String get password => 'Senha';

  @override
  String get forgotPassword => 'Esqueceu a senha?';

  @override
  String get name => 'Nome';

  @override
  String get password8Characters => 'Senha (8+ caracteres)';

  @override
  String get editName => 'Editar nome';

  @override
  String get yourName => 'Seu nome';

  @override
  String get couldnTUpdateYourName => 'Não foi possível atualizar seu nome';

  @override
  String get pairATV => 'Parear uma TV';

  @override
  String get addPhoto => 'Adicionar foto';

  @override
  String get backUpBeforeLoggingOut => 'Fazer backup antes de sair?';

  @override
  String get logOutAnyway => 'Sair mesmo assim';

  @override
  String get reconnect => 'Reconectar';

  @override
  String get signInWithYourPhone => 'Entrar com seu celular';

  @override
  String get signingIn => 'Entrando…';

  @override
  String get getANewCode => 'Obter um novo código';

  @override
  String get sendTrackers => 'Enviar rastreadores';

  @override
  String get chooseTrackersToSend => 'Escolha os rastreadores a enviar';

  @override
  String get sendToTV => 'Enviar para a TV';

  @override
  String get signInToYourAccountFirstNthenPairYourTV =>
      'Entre na sua conta primeiro,\\ndepois pareie sua TV.';

  @override
  String get enterTheCodeFromYourTV => 'Digite o código da sua TV';

  @override
  String get abcd2345 => 'ABCD 2345';

  @override
  String get thisTVWillSignIntoYourAccountYouCanSignItOutLater =>
      'Esta TV vai entrar na sua conta. Você pode desconectá-la depois.';

  @override
  String get alsoSendYourTrackersAniListMyAnimeListSimkl =>
      'Enviar também seus rastreadores (AniList, MyAnimeList, Simkl)';

  @override
  String get yourTVIsSignedIn => 'Sua TV está conectada';

  @override
  String get itShouldSwitchToYourAccountInAMoment =>
      'Ela deve mudar para a sua conta em instantes.';

  @override
  String get backedUpToCloud => 'Backup salvo na nuvem';

  @override
  String get couldnTSaveTheBackupFileStoragePermissionMayBeNeeded =>
      'Não foi possível salvar o arquivo de backup — talvez seja preciso permissão de armazenamento.';

  @override
  String get noCloudBackupFound => 'Nenhum backup na nuvem encontrado';

  @override
  String get thatFileIsnTAValidBackup => 'Esse arquivo não é um backup válido.';

  @override
  String get pickABackup => 'Escolha um backup';

  @override
  String get couldnTReadThatBackupFile =>
      'Não foi possível ler esse arquivo de backup.';

  @override
  String get restoreComplete => 'Restauração concluída';

  @override
  String get saveToAFile => 'Salvar em um arquivo';

  @override
  String get saveABackupFileToYourDownloadsFolder =>
      'Salve um arquivo de backup na sua pasta Downloads';

  @override
  String get backUpToCloud => 'Fazer backup na nuvem';

  @override
  String get saveACopyToYourAccountNeedsSignIn =>
      'Salvar uma cópia na sua conta · precisa entrar';

  @override
  String get restoreFromAFile => 'Restaurar de um arquivo';

  @override
  String get pickABackupFileYouSavedEarlier =>
      'Escolha um arquivo de backup salvo antes';

  @override
  String get restoreFromCloud => 'Restaurar da nuvem';

  @override
  String get bringBackYourLatestCloudBackup =>
      'Recupere seu backup mais recente da nuvem';

  @override
  String get episodesYouDownloadAppearHere =>
      'Os episódios que você baixar aparecem aqui';

  @override
  String get deleteAllEpisodes => 'Excluir todos os episódios';

  @override
  String get deleteAllDownloads => 'Excluir todos os downloads?';

  @override
  String get deleteAll => 'Excluir tudo';

  @override
  String get changeDownloadFolder => 'Mudar a pasta de download';

  @override
  String get savingTo => 'Salvando em';

  @override
  String get needsAFileManagerAppOnTheTV =>
      'Precisa de um app gerenciador de arquivos na TV';

  @override
  String get downloadLocation => 'Local dos downloads';

  @override
  String get novelChaptersYouDownloadAppearHere =>
      'Os capítulos de novela que você baixar aparecem aqui';

  @override
  String get stopDownloading => 'Parar os downloads?';

  @override
  String get keepGoing => 'Continuar';

  @override
  String get stopAll => 'Parar tudo';

  @override
  String get searchDownloads => 'Pesquisar downloads';

  @override
  String get deleteAllChapters => 'Excluir todos os capítulos';

  @override
  String get deleteAllChapters2 => 'Excluir todos os capítulos?';

  @override
  String get chapter => 'Capítulo';

  @override
  String get downloadSettings => 'Configurações de download';

  @override
  String get parallelDownloads => 'Downloads paralelos';

  @override
  String get connectionsPerDownload => 'Conexões por download';

  @override
  String get novels => 'Novelas';

  @override
  String get noDownloadsMatchYourSearch =>
      'Nenhum download corresponde à sua pesquisa';

  @override
  String get collapseAll => 'Recolher tudo';

  @override
  String get requestedControl => 'Controle solicitado';

  @override
  String get noParticipantsYet => 'Nenhum participante ainda';

  @override
  String get guest => 'Convidado';

  @override
  String get wantsControl => 'Quer o controle';

  @override
  String get giveControl => 'Dar o controle';

  @override
  String get hostControlsPlayback => 'O anfitrião controla a reprodução';

  @override
  String get requestControl => 'Solicitar controle';

  @override
  String get inviteCopied => 'Convite copiado';

  @override
  String get roomChat => 'Chat da sala';

  @override
  String get noMessagesYet => 'Nenhuma mensagem ainda';

  @override
  String get message => 'Mensagem…';

  @override
  String get invite => 'Convidar';

  @override
  String get watchTogether => 'Ver juntos';

  @override
  String get createARoom => 'Criar uma sala';

  @override
  String get joinWithACode => 'Entrar com um código';

  @override
  String get roomNotFound => 'Sala não encontrada';

  @override
  String get enterRoomCode => 'Digite o código da sala';

  @override
  String get eGABC234 => 'ex.: ABC234';

  @override
  String get hostIsChoosing => 'O anfitrião está escolhendo…';

  @override
  String get youLlStartWatchingAutomaticallyWhenTheHostPlaysSomething =>
      'Você começa a assistir automaticamente quando o anfitrião tocar alguma coisa.';

  @override
  String get participants => 'Participantes';

  @override
  String get signInToUseWatchParty => 'Entre para usar o Assistir juntos';

  @override
  String get youReAlreadyInAParty => 'Você já está em uma sessão';

  @override
  String get watchTogether2 => 'ver juntos';

  @override
  String get createAPartyAndInviteFriendsOrJoinAnExistingOneWithACode =>
      'Crie uma sessão e convide amigos, ou entre em uma existente com um código.';

  @override
  String get aniyomiIsnTAvailableOnThisDevice =>
      'O Aniyomi não está disponível neste dispositivo.';

  @override
  String get installed => 'Instalado';

  @override
  String get repositories => 'Repositórios';

  @override
  String get languages => 'Idiomas';

  @override
  String get addAniyomiRepo => 'Adicionar repo do Aniyomi';

  @override
  String get noAniyomiSourcesInstalled => 'Nenhuma fonte do Aniyomi instalada.';

  @override
  String get removeRepo => 'Remover repo?';

  @override
  String get noAniyomiReposAddedYetNPressAddAniyomiRepoToAddOne =>
      'Nenhum repo do Aniyomi adicionado ainda.\\nPressione \"Adicionar repo do Aniyomi\" para adicionar um.';

  @override
  String get addRepository => 'Adicionar repositório';

  @override
  String get searchNovelSources => 'Pesquisar fontes de novelas';

  @override
  String get noSourcesInstalledYet => 'Nenhuma fonte instalada ainda.';

  @override
  String get addNovelRepo => 'Adicionar repo de novelas';

  @override
  String get removeRepository => 'Remover repositório';

  @override
  String get noSourcesInThisRepo => 'Nenhuma fonte neste repo.';

  @override
  String get addRepo => 'Adicionar repo';

  @override
  String get noProvidersInstalled => 'Nenhum provedor instalado.';

  @override
  String get noSourcesInThisRepoYet => 'Ainda não há fontes neste repo.';

  @override
  String get leaveBlankToUseTheRepoSOwnName =>
      'Deixe em branco para usar o nome do próprio repo';

  @override
  String get addCloudStreamRepo => 'Adicionar repo do CloudStream';

  @override
  String get noCloudStreamSourcesInstalled =>
      'Nenhuma fonte do CloudStream instalada.';

  @override
  String get cloudstream => 'cloudstream';

  @override
  String get sourceSettings => 'Configurações da fonte';

  @override
  String get otherSettings => 'Outras configurações';

  @override
  String get otherSettingsSubtitle =>
      'Esta fonte tem configurações que ainda não conseguimos mostrar aqui';

  @override
  String get sourceDomain => 'Domínio da fonte';

  @override
  String get sourceDomainHint =>
      'Deixe em branco para usar o domínio da própria fonte.';

  @override
  String resetSourceDataConfirm(String name) {
    return 'Redefinir os dados salvos de $name? Isso apaga as configurações, o login e os cookies salvos. Sua lista, histórico e downloads ficam intactos.';
  }

  @override
  String get removeRepository2 => 'Remover repositório?';

  @override
  String get removeThisRepositoryAndItsSources =>
      'Remover este repositório e suas fontes?';

  @override
  String get removed => 'Removido';

  @override
  String get alreadyUpToDate => 'Já está atualizado';

  @override
  String get removeRepo2 => 'Remover repo';

  @override
  String get noInstallableSourcesFoundInThisRepo =>
      'Nenhuma fonte instalável encontrada neste repo.';

  @override
  String get thisRemovesTheSourceFromYourInstalledList =>
      'Isso remove a fonte da sua lista de instaladas.';

  @override
  String get addCSRepo => 'Adicionar repo do CS';

  @override
  String get cloudstreamIsnTAvailableOnThisDevice =>
      'O CloudStream não está disponível neste dispositivo.';

  @override
  String get checkUpdates => 'Verificar atualizações';

  @override
  String get pasteACloudStreamRepositoryURL =>
      'Cole a URL de um repositório CloudStream.';

  @override
  String get reTest => 'Testar de novo';

  @override
  String get noEnabledSourcesToTest => 'Nenhuma fonte ativada para testar.';

  @override
  String get notSearched => 'Não pesquisada';

  @override
  String get thisSourceHasNoSettings => 'Esta fonte não tem configurações';

  @override
  String get resetToDefaults => 'Redefinir para os padrões';

  @override
  String get providerSettings => 'Configurações do provedor';

  @override
  String get openThisSourceSOwnSettingsEGServerLanguage =>
      'Abrir as configurações próprias desta fonte (ex.: servidor, idioma)';

  @override
  String get theProviderWillBeRemovedFromYourInstalledSources =>
      'O provedor será removido das suas fontes instaladas.';

  @override
  String get addMihonRepo => 'Adicionar repo do Mihon';

  @override
  String get addTsundokuRepo => 'Adicionar repo do Tsundoku';

  @override
  String get addIReaderRepo => 'Adicionar repo do IReader';

  @override
  String get noTsundokuReposAddedYetNTapAddTsundokuRepoToAddOne =>
      'Ainda não há repos do Tsundoku.\\nToque em \"Adicionar repo do Tsundoku\".';

  @override
  String get noIReaderReposAddedYetNTapAddIReaderRepoToAddOne =>
      'Ainda não há repos do IReader.\\nToque em \"Adicionar repo do IReader\".';

  @override
  String get noMihonReposAddedYetNTapAddMihonRepoToAddOne =>
      'Nenhum repo do Mihon adicionado ainda.\\nToque em \"Adicionar repo do Mihon\" para adicionar um.';

  @override
  String get n1Update => '1 atualização';

  @override
  String get noExtensionsFoundInThisRepo =>
      'Nenhuma extensão encontrada neste repo.';

  @override
  String get thisRemovesTheExtensionFromYourInstalledSources =>
      'Isso remove a extensão das suas fontes instaladas.';

  @override
  String get noMihonSourcesInstalled => 'Nenhuma fonte do Mihon instalada.';

  @override
  String get noTsundokuSourcesInstalled =>
      'Nenhuma fonte do Tsundoku instalada.';

  @override
  String get noIReaderSourcesInstalled => 'Nenhuma fonte do IReader instalada.';

  @override
  String get noAniyomiReposAddedYetNTapAddAniyomiRepoToAddOne =>
      'Nenhum repo do Aniyomi adicionado ainda.\\nToque em \"Adicionar repo do Aniyomi\" para adicionar um.';

  @override
  String get clearAll => 'Limpar tudo';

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
  String get nothingWatchedYet => 'Nada assistido ainda';

  @override
  String get nothingReadYet => 'Nada lido ainda';

  @override
  String get checkingForNewEpisodes => 'Verificando novos episódios…';

  @override
  String get checkNow => 'Verificar agora';

  @override
  String get turnOff => 'Desligar';

  @override
  String get joinBetaUpdates => 'Entrar nas atualizações beta?';

  @override
  String get joinBeta => 'Entrar no beta';

  @override
  String get whatSNew => 'Novidades';

  @override
  String get categories => 'Categorias';

  @override
  String get moviesSeries2 => 'Filmes/Séries';

  @override
  String get longPressASourceToPinItToTheTop =>
      'Toque e segure uma fonte para fixá-la no topo';

  @override
  String get searchSources => 'Pesquisar fontes';

  @override
  String get justLook => 'Só olhar';

  @override
  String get moveProgressHere => 'Mover o progresso para cá';

  @override
  String get newAniListList => 'Nova lista do AniList';

  @override
  String get rewatchingFavourites => 'Revendo, Favoritos, …';

  @override
  String get anilistCustomLists => 'Listas personalizadas do AniList';

  @override
  String get savedToYourAniListAccount => 'Salvo na sua conta do AniList';

  @override
  String get newList => 'Nova lista';

  @override
  String get createsItOnAniList => 'Cria no AniList';

  @override
  String get yourTrackersDisagree => 'Seus rastreadores discordam';

  @override
  String get applyingSetsThemAllToTheNumberBelow =>
      'Aplicar define todos com o número abaixo.';

  @override
  String get wrongTitleChangeMatch => 'Título errado? Mude a correspondência';

  @override
  String get searchTheCorrectTitle => 'Pesquisar o título correto…';

  @override
  String get noMatchesFound => 'Nenhuma correspondência encontrada';

  @override
  String get removeFromMyList => 'Remover da Minha lista';

  @override
  String get details => 'Detalhes';

  @override
  String get noDescriptionAvailable => 'Nenhuma descrição disponível.';

  @override
  String get playWith => 'Reproduzir com…';

  @override
  String get playMirror => 'Reproduzir pelo espelho';

  @override
  String get chooseLinkFirst => 'Choose link before playing';

  @override
  String get chooseLinkFirstSubtitle =>
      'Show the link list every time you play an episode';

  @override
  String get chooseTheSourceBeforeItStarts =>
      'Escolha a fonte antes de iniciar';

  @override
  String get reloadLinks => 'Recarregar links';

  @override
  String get fetchFreshStreamsIfPlaybackKeepsFailing =>
      'Buscar streams novos se a reprodução continuar falhando';

  @override
  String get alsoUpdatesYourConnectedTrackers =>
      'Também atualiza seus rastreadores conectados';

  @override
  String get markThisAndAllAboveAsWatched =>
      'Marcar este e todos acima como assistido';

  @override
  String get playThisEpisodeWith => 'Reproduzir este episódio com';

  @override
  String get builtInPlayer => 'Player integrado';

  @override
  String get mpvPlayer => 'mpv';

  @override
  String get otherApps => 'Outros apps';

  @override
  String get seeAll2 => 'Ver tudo';

  @override
  String get webView => 'WebView';

  @override
  String get openInBrowser => 'Abrir no navegador';

  @override
  String get markAsRead => 'Marcar como lido';

  @override
  String get copyLink => 'Copiar link';

  @override
  String get removeTracking => 'Remover rastreamento';

  @override
  String get noTrackersConnectedNConnectOneInSettingsConnections =>
      'Nenhum rastreador conectado.\\nConecte um nas Configurações → Conexões.';

  @override
  String get syncAllAtOnce => 'Sincronizar tudo de uma vez';

  @override
  String get addTracking => 'Adicionar rastreamento';

  @override
  String get addToYourList => 'Adicionar à sua lista';

  @override
  String get removeFromList => 'Remover da lista';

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
  String get notInAny => 'Em nenhuma';

  @override
  String get status2 => 'STATUS';

  @override
  String get applyChanges => 'Aplicar alterações';

  @override
  String get navigationBar => 'Barra de navegação';

  @override
  String get navigationBarSubtitle => 'Quais abas aparecem e em que ordem';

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
      'Sua biblioteca já está sincronizada com esta conta.';

  @override
  String syncLibraryPushed(int history, int list) {
    return 'Sincronizado com a sua conta: $history de histórico + $list da lista.';
  }

  @override
  String navTabsOnBar(int count, int max) {
    return 'Na barra · $count/$max';
  }

  @override
  String episodeAirsIn(int episode, String when) {
    return 'Ep $episode · em $when';
  }

  @override
  String get duration => 'Duração';

  @override
  String get score => 'Nota';

  @override
  String get popularity => 'Popularidade';

  @override
  String get favourites => 'Favourites';

  @override
  String get sourceMaterial => 'Material de origem';

  @override
  String get country => 'País';

  @override
  String get aired => 'Transmitido em';

  @override
  String get nativeTitle => 'Título original';

  @override
  String get alsoKnownAs => 'Também conhecido como';

  @override
  String get tags => 'Tags';

  @override
  String showSpoilerTags(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Mostrar # tags de spoiler',
      one: 'Mostrar # tag de spoiler',
    );
    return '$_temp0';
  }

  @override
  String get navTabsSwitcher => 'Seletor de modo';

  @override
  String get navTabsSwitcherWhy => 'Ocupa o slot do meio';

  @override
  String get navTabsOpensOn => 'Abre ao iniciar';

  @override
  String get navTabsNotShown => 'Não aparece';

  @override
  String get navTabsEveryTabOnBar => 'Todas as abas já estão na barra.';

  @override
  String get searchMovesToHomeInZMode =>
      'A pesquisa vai para o topo do Início no Z Mode.';

  @override
  String navTabsHelp(int minTabs, int maxTabs) {
    return 'Arraste para reordenar. Cabem $minTabs–$maxTabs abas na barra, com o seletor de modo ocupando o slot do meio.\n\nO Perfil fica fixo porque é o único caminho para as Configurações — ocultá-lo deixaria esta tela sem volta. A Agenda aparece apenas no modo Streaming; não há grade de exibição para mostrar enquanto você está lendo.';
  }

  @override
  String get navTabsStreamingOnly => 'Somente Streaming';

  @override
  String get navTabsRemove => 'Remover';

  @override
  String navTabsKeepMinTabs(int min) {
    return 'Mantenha pelo menos $min abas';
  }

  @override
  String get navTabsAdd => 'Adicionar';

  @override
  String get navTabsBarFull => 'A barra está cheia';

  @override
  String filterShowResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Mostrar # resultados',
      one: 'Mostrar # resultado',
    );
    return '$_temp0';
  }

  @override
  String addedCloudStreamSourcesCount(int count) {
    return 'Adicionado — $count fonte(s) do CloudStream disponível(is)';
  }

  @override
  String failedToAddRepository(String error) {
    return 'Falha ao adicionar o repositório: $error';
  }

  @override
  String get repositoryUrlLabel => 'URL do repositório';

  @override
  String noResultsFor(String query) {
    return 'Nenhum resultado para \"$query\"';
  }

  @override
  String get yourSavedTitles => 'Seus títulos salvos';

  @override
  String myListPlusTrackers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'rastreadores',
      one: 'rastreador',
    );
    return 'Minha lista + $count $_temp0';
  }

  @override
  String get sort => 'Ordenar';

  @override
  String get shuffle => 'Escolher aleatoriamente';

  @override
  String get giveItAName => 'Dê um nome';

  @override
  String get youAlreadyHaveThatOne => 'Você já tem esse';

  @override
  String get thatNameIsTaken => 'Esse nome já está em uso';

  @override
  String get notConnected => 'Não conectado';

  @override
  String connectedWithViewer(String name) {
    return 'Conectado · $name';
  }

  @override
  String get allTypes => 'Todos os tipos';

  @override
  String get nothingHereInThisFilter => 'Nada aqui neste filtro';

  @override
  String get noMangaHereInThisFilter => 'Nenhum mangá neste filtro';

  @override
  String get noNovelsHereInThisFilter => 'Nenhuma novela neste filtro';

  @override
  String get mangaYouAddAppearHere =>
      'Os mangás que você adicionar aparecem aqui';

  @override
  String get novelsYouAddAppearHere =>
      'As novelas que você adicionar aparecem aqui';

  @override
  String get relations => 'Relacionados';

  @override
  String get overview => 'Overview';

  @override
  String get director => 'Director';

  @override
  String get writer => 'Writer';

  @override
  String get characters => 'Personagens';

  @override
  String get noCastInformation => 'Nenhuma informação sobre o elenco';

  @override
  String get noRelatedTitles => 'Nenhum título relacionado';

  @override
  String get markedAsWatched => 'Marcado como assistido';

  @override
  String get markedUnwatched => 'Marcado como não assistido';

  @override
  String markedEpisodesAsWatched(int count) {
    return '$count episódios marcados como assistidos';
  }

  @override
  String get openInBrowserSubtitle =>
      'Leia este capítulo no site da própria fonte';

  @override
  String get readingSettings => 'Configurações de leitura';

  @override
  String get markedAsRead => 'Marcado como lido';

  @override
  String get markedUnread => 'Marcado como não lido';

  @override
  String markedChaptersAsRead(int count) {
    return '$count capítulos marcados como lidos';
  }

  @override
  String downloadChaptersQuestion(int count) {
    return 'Baixar $count capítulos?';
  }

  @override
  String get cachedSourceJsFiles => 'Arquivos .js de fontes em cache';

  @override
  String disconnectTrackerQuestion(String name) {
    return 'Desconectar $name?';
  }

  @override
  String trackerDisconnectBody(String name) {
    return 'A sincronização automática vai parar. Sua conta do $name não muda — você pode reconectar quando quiser.';
  }

  @override
  String connectedAs(String name) {
    return 'Conectado como $name';
  }

  @override
  String trackerConnectionCanceled(String name) {
    return 'Conexão do $name cancelada';
  }

  @override
  String connectTracker(String name) {
    return 'Conectar $name';
  }

  @override
  String get connectingEllipsis => 'Conectando…';

  @override
  String updateTrackerAsYouWatch(String name) {
    return 'Atualizar o $name enquanto você assiste';
  }

  @override
  String findingTitle(String title) {
    return 'Procurando \"$title\"…';
  }

  @override
  String titleIsntOnThisSource(String title) {
    return '\"$title\" não está nesta fonte';
  }

  @override
  String couldntOpenTitle(String title) {
    return 'Não foi possível abrir \"$title\"';
  }

  @override
  String get noWebPageForThisSource => 'Nenhuma página para esta fonte';

  @override
  String get couldNotOpenSourceSite => 'Não foi possível abrir o site da fonte';

  @override
  String notificationsOffFor(String title) {
    return 'Notificações desativadas para \"$title\"';
  }

  @override
  String youllBeNotifiedOfNewEpisodesFor(String title) {
    return 'Você será avisado de novos episódios de \"$title\"';
  }

  @override
  String youllBeNotifiedOfNewChaptersFor(String title) {
    return 'Você será avisado de novos capítulos de \"$title\"';
  }

  @override
  String get external => 'Externo';

  @override
  String episodeLabel(int number) {
    return 'Episódio $number';
  }

  @override
  String downloadSeasonEpisode(int season, int episode) {
    return 'Baixar S$season:E$episode';
  }

  @override
  String downloadEpisodeLabel(int episode) {
    return 'Baixar E$episode';
  }

  @override
  String get continueLabel => 'Continuar';

  @override
  String continueEpisode(int episode) {
    return 'Continuar E$episode';
  }

  @override
  String get noEpisodesToDownload => 'Nenhum episódio para baixar';

  @override
  String get addedToDownloads => 'Adicionado aos downloads';

  @override
  String downloadingNEpisodes(int count) {
    return 'Baixando $count episódios';
  }

  @override
  String get addToMyList => 'Adicionar à Minha lista';

  @override
  String get notifyOnNewChapters => 'Avisar sobre novos capítulos';

  @override
  String get notifyOnNewEpisodes => 'Avisar sobre novos episódios';

  @override
  String get allowNotificationsForAlerts =>
      'Allow notifications in Android settings to receive alerts.';

  @override
  String get syncStatusScoreProgress => 'Sincronizar status, nota e progresso';

  @override
  String seasonCount(int count) {
    return '$count temporadas';
  }

  @override
  String episodeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count episódios',
      one: '1 episódio',
    );
    return '$_temp0';
  }

  @override
  String chapterCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count capítulos',
      one: '1 capítulo',
    );
    return '$_temp0';
  }

  @override
  String get thisSourceNeedsSpecialHeadersUsingBuiltIn =>
      'Esta fonte precisa de cabeçalhos especiais que seu player externo não consegue enviar — usando o player integrado.';

  @override
  String timerMinutes(int count) {
    return '$count minutos';
  }

  @override
  String couldNotLoadSubtitle(String error) {
    return 'Não foi possível carregar a legenda: $error';
  }

  @override
  String get speed => 'Velocidade';

  @override
  String get styledSubtitlesLibassSubtitle =>
      'Estilização .ass real — cartelas, karaokê. Reabra o episódio para aplicar.';

  @override
  String couldntDownloadFile(String file) {
    return 'Não foi possível baixar $file';
  }

  @override
  String get audioNormalizationSubtitle =>
      'Equilibra o volume — amplia diálogos baixos e controla cenas altas';

  @override
  String get playbackSpeed => 'Velocidade de reprodução';

  @override
  String get quality => 'Qualidade';

  @override
  String get sources => 'Fontes';

  @override
  String get normalSpeed => 'Normal';

  @override
  String get subtitles => 'Legendas';

  @override
  String preferredLanguageColon(String name) {
    return 'Idioma preferido: $name';
  }

  @override
  String nextCount(int count) {
    return 'Próximos $count';
  }

  @override
  String allCount(int count) {
    return 'Todos os $count';
  }

  @override
  String notSavedCount(int count) {
    return '$count não salvos';
  }

  @override
  String get airsIn => 'exibido em ';

  @override
  String get selectAll => 'Selecionar tudo';

  @override
  String get best => 'Melhor';

  @override
  String get direct => 'Direto';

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
      other: 'Baixar $count episódios',
      one: 'Baixar 1 episódio',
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
      'Isso baixa um capítulo por vez e pode demorar bastante. Você pode parar nos Downloads.';

  @override
  String queuedChapters(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count capítulos na fila',
      one: '1 capítulo na fila',
    );
    return '$_temp0';
  }

  @override
  String seasonNumber(int number) {
    return 'Temporada $number';
  }

  @override
  String get listView => 'Visualização em lista';

  @override
  String get gridView => 'Visualização em grade';

  @override
  String get refreshingChapters => 'Atualizando capítulos…';

  @override
  String get refreshingEpisodes => 'Atualizando episódios…';

  @override
  String chapterLabel(int number) {
    return 'Capítulo $number';
  }

  @override
  String get continueBadge => 'CONTINUAR';

  @override
  String get fillerBadge => 'FILLER';

  @override
  String get downloadUnsupported => 'Download não suportado';

  @override
  String get retryDownload => 'Tentar baixar de novo';

  @override
  String get downloadEpisode => 'Baixar episódio';

  @override
  String get pauseDownload => 'Pausar download';

  @override
  String fromEpisode(int episode) {
    return 'A partir do E$episode';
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
    return 'Episódio $number, $title';
  }

  @override
  String searchColon(String query) {
    return 'Pesquisa: $query';
  }

  @override
  String decoderColon(String label) {
    return 'Decodificador · $label';
  }

  @override
  String get megaSkipDuration => 'Duração do MegaSkip';

  @override
  String get settingsTooltip => 'Configurações';

  @override
  String episodeCountWithRange(int count, String range) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count episódios',
      one: '1 episódio',
    );
    return '$_temp0 · $range';
  }

  @override
  String get sourceTimedOut => 'Tempo esgotado';

  @override
  String get blockedByTheSite => 'Bloqueado pelo site';

  @override
  String get sourceCouldntBeReached => 'Não foi possível acessar';

  @override
  String get thatSourceCouldNotBeReached =>
      'Não foi possível acessar essa fonte';

  @override
  String get noSourceCouldBeReached => 'Nenhuma fonte pôde ser acessada';

  @override
  String andNMore(int count) {
    return 'e mais $count';
  }

  @override
  String get tryClearingYourFiltersOrSearchDifferentTitle =>
      'Tente limpar seus filtros ou pesquisar outro título.';

  @override
  String noModeSourcesYet(String mode) {
    return 'Nenhuma fonte de $mode ainda';
  }

  @override
  String get browseRepositories => 'Navegar pelos repositórios';

  @override
  String filteredSource(String source) {
    return 'Filtrada · $source';
  }

  @override
  String get turnAllOn => 'Ligar tudo';

  @override
  String get sortUpper => 'ORDENAR';

  @override
  String get typeUpper => 'TIPO';

  @override
  String get audioUpper => 'ÁUDIO';

  @override
  String get genreUpper => 'GÊNERO';

  @override
  String get searchGroupMyLibrary => 'Minha biblioteca';

  @override
  String get searchGroupOffline => 'Offline';

  @override
  String get genreMatchAny => 'Qualquer um destes';

  @override
  String get genreMatchAll => 'Todos estes';

  @override
  String get filterPresets => 'Predefinições';

  @override
  String get saveFilterPreset => 'Salvar predefinição';

  @override
  String get presetName => 'Nome da predefinição';

  @override
  String get movieLabel => 'Filme';

  @override
  String get speakTheTitle => 'Diga o título em voz alta';

  @override
  String get signedIn => 'Conectado';

  @override
  String get syncYourListNav => 'Sincronizar sua lista';

  @override
  String get sourceNavLabel => 'FONTE';

  @override
  String get activeSourceHint => 'atual';

  @override
  String clearKindHistoryTitle(String kind) {
    return 'Limpar o histórico de $kind?';
  }

  @override
  String clearKindHistoryBody(String noun, String kind) {
    return 'Isso remove cada $noun do seu histórico de $kind. Os demais históricos, a lista e os downloads ficam intactos.';
  }

  @override
  String get showsYouWatchWillAppearHere =>
      'As séries que você assistir aparecem aqui para continuar de onde parou.';

  @override
  String get mangaYouReadWillAppearHere =>
      'Os mangás que você ler aparecem aqui para continuar de onde parou.';

  @override
  String get novelsYouReadWillAppearHere =>
      'As novelas que você ler aparecem aqui para continuar de onde parou.';

  @override
  String episodeWatchedPct(int number, int percent) {
    return 'Episódio $number · $percent% assistido';
  }

  @override
  String percentWatched(int percent) {
    return '$percent% assistido';
  }

  @override
  String addSourceFromProvidersHint(String content) {
    return 'Adicione uma fonte nos Provedores e $content aparecerão aqui.';
  }

  @override
  String continueDotEpisode(int episode) {
    return 'Continuar · E$episode';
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
  String get logOutQuestion => 'Sair?';

  @override
  String get contentShows => 'séries';

  @override
  String get contentManga => 'mangás';

  @override
  String get contentNovels => 'novelas';

  @override
  String get historyKindWatch => 'assistir';

  @override
  String get historyKindManga => 'mangá';

  @override
  String get historyKindNovel => 'novela';

  @override
  String get historyNounShow => 'série';

  @override
  String get historyNounMangaItem => 'mangá';

  @override
  String get historyNounNovelItem => 'novela';

  @override
  String get qualityAndAudio => 'Qualidade e áudio';

  @override
  String get sectionPlayer => 'Player';

  @override
  String get sectionGestures => 'Gestos';

  @override
  String get sectionCache => 'Cache';

  @override
  String get gestures => 'Gestos';

  @override
  String get cache => 'Cache';

  @override
  String get social => 'Social';

  @override
  String get appSection => 'App';

  @override
  String get team => 'Equipe';

  @override
  String get communityContributors => 'Colaboradores da Comunidade';

  @override
  String get accentColour => 'Cor de destaque';

  @override
  String get display => 'Tela';

  @override
  String get appIcon => 'Ícone do app';

  @override
  String get splashStyle => 'Splash';

  @override
  String get splashStyleBlurb => 'O que toca enquanto o app inicia.';

  @override
  String get currentLocation => 'Local atual';

  @override
  String get availableDrives => 'Unidades disponíveis';

  @override
  String get dataSection => 'Dados';

  @override
  String get modeLabel => 'Modo';

  @override
  String get tapAZoneToChangeIt => 'Toque em uma zona para mudá-la';

  @override
  String get supportTitle => 'Suporte';

  @override
  String enjoyingApp(String appName) {
    return 'Curtindo o $appName?';
  }

  @override
  String donateBlurb(String appName) {
    return '$appName é gratuito e sem anúncios. Se ele ganhou um lugar na sua tela inicial, uma pequena gorjeta o mantém crescendo — recursos novos, correções e atualizações mais rápidas. Toda ajuda ajuda. Obrigado! ♥';
  }

  @override
  String get upiIdCopied => 'ID UPI copiado';

  @override
  String get upiIndia => 'UPI · Índia';

  @override
  String get askBeforeJumpingSubtitle =>
      'Abrir algo diferente de onde você parou oferece uma busca sem mexer no seu progresso';

  @override
  String get autoTrackSubtitle =>
      'Atualiza AniList, MyAnimeList e Simkl enquanto você assiste. Desligado, você ainda pode rastrear um título à mão';

  @override
  String get closeConfirmationAsk => 'Perguntar antes de sair do player';

  @override
  String get closeConfirmationDirect => 'Sair imediatamente';

  @override
  String get closeConfirmationDoubleBack =>
      'Pressione voltar duas vezes para sair';

  @override
  String get autoSkipFillerSubtitle =>
      'Pula o filler ao ir para o próximo episódio (somente anime)';

  @override
  String get playTrailersInHDSubtitle =>
      'Até 1080p quando disponível — volta ao padrão se não houver. Usa mais dados';

  @override
  String get nativeTvPlayerSubtitle =>
      'Recomendado. Desligue só se preferir o player antigo';

  @override
  String get softwareAudioSubtitle =>
      'Ligue apenas se o áudio Dolby/DTS ficar mudo — pode ser instável em algumas TVs';

  @override
  String get playerInfoOff => 'Desligado';

  @override
  String playerInfoFieldsCount(int count) {
    return '$count campos (botão ⓘ)';
  }

  @override
  String downloadingPercent(int percent) {
    return 'Baixando… $percent%';
  }

  @override
  String get tapToDownloadShaders => 'Toque para baixar os shaders (~0,8 MB)';

  @override
  String get noOtherVideoAppsFound =>
      'Nenhum outro app de vídeo encontrado. Instale MX Player, VLC, mpv, Just Player ou Next Player.';

  @override
  String get externalApp => 'App externo';

  @override
  String get noSubsResumeSuffix => ' ·  sem legendas/retomar';

  @override
  String get pickWhatShowsOverVideo =>
      'Escolha o que aparece sobre o vídeo (aparece junto com os controles). Como o \"Stats for nerds\" do YouTube.';

  @override
  String get styledSubtitlesLibassSubtitlePlayback =>
      'Estilização .ass real — tipos de letra, posições, karaokê, cartelas. Melhor para anime. Vale a partir do próximo episódio.';

  @override
  String get subtitleStyleSubtitle =>
      'Tipo de letra, cor, contorno, opacidade, tamanho, posição — com prévia ao vivo';

  @override
  String get keySavedOnlineSearchEnabled =>
      'Chave salva — pesquisa online ativada';

  @override
  String get incognitoModeBlurb =>
      'Enquanto estiver ligado, as pesquisas, o histórico de exibição, o registro nos rastreadores e o Rich Presence do Discord ficam pausados — nada é gravado até você desligar.';

  @override
  String get enableNsfwSourcesBody =>
      'Isso mostra as fontes marcadas como 18+ na lista e no seletor de fontes. Ligue apenas se quiser conteúdo adulto.';

  @override
  String get showNsfwAniyomiSourcesBody =>
      'Isso mostra as extensões do Aniyomi marcadas como 18+ na lista e no seletor de fontes. Ligue apenas se quiser conteúdo adulto.';

  @override
  String get sourcesMarked18Hidden =>
      'As fontes marcadas como 18+ ficam ocultas na lista e no seletor de fontes a menos que isto esteja ligado.';

  @override
  String get syncProgressAsYouWatch =>
      'Sincronizar o progresso enquanto você assiste';

  @override
  String get connectionsBlurb =>
      'Sincronize o progresso de exibição e o status da lista nas suas contas. Anime vai para as três; filmes e séries vão para o Simkl.';

  @override
  String get connectDiscord => 'Conectar o Discord';

  @override
  String get signInSoYourStatusCanShow =>
      'Entre para que o seu status possa aparecer no seu perfil';

  @override
  String get disconnectDiscordBody =>
      'O Rich Presence para e o seu token é removido deste dispositivo. Sua conta do Discord não muda — você pode reconectar quando quiser.';

  @override
  String get discordPresenceBlurb =>
      'Mostra \"Assistindo <title> • Episódio N\" (e o que você está vendo) no seu perfil do Discord enquanto o app está aberto. Usa o seu login do Discord, guardado só neste dispositivo. Desligue quando quiser.';

  @override
  String get github => 'GitHub';

  @override
  String get telegram => 'Telegram';

  @override
  String get accentColourBlurb =>
      'A cor de destaque usada em botões, chips, progresso e itens selecionados.';

  @override
  String get appIconBlurb =>
      'O ícone na sua tela inicial. O Hutatsu fecha quando você muda — o Android precisa trocar a entrada do launcher.';

  @override
  String useTheIcon(String label) {
    return 'Usar o ícone $label?';
  }

  @override
  String get useTheIconBody =>
      'O Hutatsu vai fechar para que o Android possa aplicar o novo ícone. Abra de novo pela tela inicial depois.\n\nSe você tiver o Hutatsu em uma pasta ou dock, pode precisar adicioná-lo de novo.';

  @override
  String get animRise => 'Subir';

  @override
  String get animRiseDesc => 'Sobe e aparece suavemente';

  @override
  String get animFade => 'Esmaecer';

  @override
  String get animFadeDesc => 'Aparece suavemente, sem movimento';

  @override
  String get animZoom => 'Zoom';

  @override
  String get animZoomDesc => 'Cresce ao aparecer';

  @override
  String get usedInVerticalMode =>
      'Usado no modo vertical, em que o capítulo é uma faixa contínua.';

  @override
  String get usedWhenPagesTurn =>
      'Usado quando as páginas viram para os lados. No modo da direita para a esquerda as duas zonas de página se invertem.';

  @override
  String get openPullRequestOnGitHub =>
      'Abra um pull request no GitHub e o seu nome aparece aqui automaticamente.';

  @override
  String get onThisDevice => 'Neste dispositivo';

  @override
  String get newDownloadsSaveHere =>
      'Os novos downloads são salvos aqui. Os que já terminaram ficam onde estavam.';

  @override
  String get torrentsOffWifiBlurb =>
      'Desligado = os torrents só rodam no Wi-Fi (economiza dados móveis). Assistir por torrent usa bastante dado.';

  @override
  String get everyControlIsOnABar =>
      'Todos os controles já estão em uma barra.';

  @override
  String get nothingHereMoveControl =>
      'Nada aqui — mova um controle para cá com Mover.';

  @override
  String get playerControlsHelp =>
      'Arraste para reordenar dentro de uma barra. Use Mover para levar um controle a outro lugar. Controles ocultos continuam no menu ⋮ Mais dentro do player.\n\nVoltar, Bloquear e Configurações são fixos na barra superior, e o título da série divide essa linha — quanto mais você puser ali, menos espaço sobra para o título.';

  @override
  String topBarFull(String label) {
    return '$label (sem espaço)';
  }

  @override
  String get apiKeyLabel => 'Chave de API';

  @override
  String secondsShort(int count) {
    return '${count}s';
  }

  @override
  String get gotIt => 'Entendi';

  @override
  String signInToAction(String action) {
    return 'Entre para $action';
  }

  @override
  String get cloudBackupFailed =>
      'O backup na nuvem falhou. Verifique se você está online — se continuar falhando, o armazenamento de backup na nuvem ainda pode não estar configurado.';

  @override
  String restoreFailed(String error) {
    return 'Falha na restauração: $error';
  }

  @override
  String get noBackupFilesOnDevice =>
      'Nenhum arquivo de backup encontrado neste dispositivo. Salve um primeiro ou use \"Restaurar da nuvem\".';

  @override
  String get backupScreenBlurb =>
      'Salve suas fontes, lista e configurações — em um arquivo do seu dispositivo ou na sua conta do Hutatsu. Restaurar só acrescenta itens de volta; nunca apaga o que você já tem.';

  @override
  String get includeInTheBackup => 'Incluir no backup';

  @override
  String get sourcesAndRepos => 'Fontes e repos';

  @override
  String get installedSourcesAndRepoLinks =>
      'Fontes instaladas e os links dos repos';

  @override
  String get libraryBundle => 'Biblioteca';

  @override
  String get myListAndContinueWatching => 'Minha lista e Continuar assistindo';

  @override
  String get appSettingsBundle => 'Configurações do app';

  @override
  String get notificationsBundle => 'Notifications';

  @override
  String get subscribedShowsAndNotifications =>
      'Subscribed shows and your notifications list';

  @override
  String get playerSubtitlesQualityPreferences =>
      'Player, legendas, qualidade e preferências';

  @override
  String lastCloudBackup(String when) {
    return 'Último backup na nuvem: $when';
  }

  @override
  String get never => 'nunca';

  @override
  String restoredColon(String names) {
    return 'Restaurado: $names.';
  }

  @override
  String couldnTReinstall(String failures) {
    return 'Não foi possível reinstalar:\n$failures';
  }

  @override
  String onLatestVersion(String versionSuffix) {
    return 'Você já está na última versão$versionSuffix.';
  }

  @override
  String get joinBetaUpdatesBody =>
      'Você recebe versões preliminares antes. Elas podem ser instáveis — se uma der problema, basta desligar isto e você volta para a versão estável na próxima atualização. Pode sair quando quiser.';

  @override
  String get betaUpdateAvailable => 'Atualização beta disponível';

  @override
  String get updateAvailable => 'Atualização disponível';

  @override
  String get startingInstaller => 'Iniciando o instalador…';

  @override
  String get couldnTOpenInstaller =>
      'Não foi possível abrir o instalador. Ative \"Instalar apps desconhecidos\" para o Hutatsu nas configurações do sistema e tente de novo.';

  @override
  String get downloadFailedCheckConnection =>
      'Falha no download — verifique sua conexão e tente de novo.';

  @override
  String get libraryIsntSavedReconnect =>
      'Sua biblioteca ainda não foi salva na nuvem, então sair vai removê-la deste dispositivo. Reconectar para fazer o backup antes?';

  @override
  String sessionExpiredEnterPassword(String account) {
    return 'Sua sessão expirou. Digite sua senha para reconectar $account e sincronizar sua biblioteca.';
  }

  @override
  String get yourAccount => 'sua conta';

  @override
  String get reconnecting => 'Reconectando…';

  @override
  String get wrongPassword => 'Senha incorreta';

  @override
  String trackersSynced(String list) {
    return 'Rastreadores sincronizados: $list';
  }

  @override
  String signInOnDevice(String device) {
    return 'Entrar em $device?';
  }

  @override
  String get thisTV => 'esta TV';

  @override
  String get announcements => 'Avisos';

  @override
  String get subscribedShows => 'Séries acompanhadas';

  @override
  String get noNotificationsYet =>
      'Nenhuma notificação ainda.\nToque no sino de uma série para ser avisado quando sair um novo episódio.';

  @override
  String get hostBadge => 'ANFITRIÃO';

  @override
  String controlGivenTo(String name) {
    return 'Controle dado a $name';
  }

  @override
  String get youReTheHost => 'Você é o anfitrião';

  @override
  String couldnTCreateParty(String error) {
    return 'Não foi possível criar a sessão: $error';
  }

  @override
  String get series => 'Série';

  @override
  String get movie => 'Filme';

  @override
  String epWithTime(String episode, String time) {
    return 'Ep $episode · $time';
  }

  @override
  String chooseChapterSemantic(String title, String subtitle) {
    return '$title, $subtitle. Escolher capítulo';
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
    return 'Fonte ativa: $name';
  }

  @override
  String settingsSemantic(String name) {
    return '$name, configurações';
  }

  @override
  String get enterTheCodeShownOnTV => 'Digite o código exibido na sua TV.';

  @override
  String get codeNotFoundExpired =>
      'Esse código não foi encontrado — pode ter expirado.';

  @override
  String get alsoSendTrackers =>
      'Enviar também seus rastreadores (AniList, MyAnimeList, Simkl)';

  @override
  String get scrollRowsOrSearch =>
      'Role as linhas no Início, ou toque em Pesquisar embaixo.';

  @override
  String get openTitleAndPlay =>
      'Abra um título e toque em Reproduzir. Para uma série, escolha um episódio antes.';

  @override
  String get switchSourceAtTop =>
      'Toque no nome da fonte no topo e troque para outra fonte.';

  @override
  String get tapDownloadForOffline =>
      'Em um título, toque em Baixar — assista depois em Downloads.';

  @override
  String get faqSourceNotWorkingQ => 'Uma fonte não está funcionando?';

  @override
  String get faqSourceNotWorkingA =>
      'As fontes vêm e vão. Troque de fonte pelo topo, ou veja Configurações → Estado das fontes.';

  @override
  String get faqSubOrDubQ => 'Legendado ou dublado?';

  @override
  String get faqSubOrDubA =>
      'Use o botão Legendado / Dublado no título de um anime.';

  @override
  String get faqDownloadsQ => 'Onde estão meus downloads?';

  @override
  String get faqDownloadsA =>
      'Configurações → Downloads — assista offline quando quiser.';

  @override
  String get resetPasswordBody =>
      'Digite o e-mail da sua conta e enviaremos um link para definir uma nova senha.';

  @override
  String get couldnTSignIn => 'Não foi possível entrar';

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
    return '$count instaladas';
  }

  @override
  String installedName(String name) {
    return '$name instalada';
  }

  @override
  String uninstalledName(String name) {
    return '$name desinstalada';
  }

  @override
  String removedName(String name) {
    return '$name removida';
  }

  @override
  String updatedName(String name) {
    return '$name atualizada';
  }

  @override
  String installFailed(String error) {
    return 'Falha na instalação: $error';
  }

  @override
  String uninstallFailed(String error) {
    return 'Falha na desinstalação: $error';
  }

  @override
  String removeFailed(String error) {
    return 'Falha ao remover: $error';
  }

  @override
  String updateFailed(String error) {
    return 'Falha na atualização: $error';
  }

  @override
  String checkFailed(String error) {
    return 'Falha na verificação: $error';
  }

  @override
  String failedToAddRepo(String error) {
    return 'Falha ao adicionar o repo: $error';
  }

  @override
  String uninstallNameQuestion(String name) {
    return 'Desinstalar $name?';
  }

  @override
  String removeNameQuestion(String name) {
    return 'Remover $name?';
  }

  @override
  String updateNameToVersion(String name, String version) {
    return '$name, atualizar para v$version';
  }

  @override
  String updateArrowVersion(String version) {
    return 'Atualizar → v$version';
  }

  @override
  String get repoBaseUrl => 'URL base do repo';

  @override
  String get repoBaseUrlHint => 'https://.../repo';

  @override
  String get pluginIndexUrl => 'URL do índice de plugins';

  @override
  String get pluginIndexUrlHint => 'https://.../plugins.min.json';

  @override
  String get manifestUrl => 'URL do manifesto';

  @override
  String get manifestUrlHint => 'https://.../index.json';

  @override
  String get repoUrl => 'URL do repo';

  @override
  String get repoUrlHint => 'https://.../repo.json';

  @override
  String get repoUrlOrShortcodeHint => 'Repository URL or shortcode';

  @override
  String get customNameOptional => 'Nome personalizado (opcional)';

  @override
  String get leaveBlankToUseRepo => 'Deixe em branco para usar o nome do repo';

  @override
  String get alreadyInstalledSourcesStay =>
      'As fontes deste repo que já estavam instaladas continuam instaladas. ';

  @override
  String get alreadyInstalledExtensionsStay =>
      'As extensões deste repo que já estavam instaladas continuam instaladas. ';

  @override
  String updateAllCount(int count) {
    return 'Atualizar tudo ($count)';
  }

  @override
  String updatedSourcesCount(int done, String suffix) {
    return '$done fonte(s) atualizada(s)$suffix';
  }

  @override
  String get slow => 'Lento';

  @override
  String get noResults => 'Nenhum resultado';

  @override
  String get timedOut => 'Tempo esgotado';

  @override
  String get blocked => 'Bloqueado';

  @override
  String get notUsable => 'Inutilizável';

  @override
  String get openThisSource => 'Abrir esta fonte';

  @override
  String nameRemovedFromSearch(String name) {
    return '$name removido da pesquisa';
  }

  @override
  String connectLabel(String label) {
    return 'Conectar $label';
  }

  @override
  String scanToLogInWith(String label) {
    return 'Escaneie para entrar com\n$label no seu navegador';
  }

  @override
  String get anilist => 'AniList';

  @override
  String get myAnimeList => 'MyAnimeList';

  @override
  String get simkl => 'Simkl';

  @override
  String get code => 'CÓDIGO';

  @override
  String get signInToBackUpToCloud => 'fazer backup na nuvem';

  @override
  String get signInToRestoreFromCloud => 'restaurar da nuvem';

  @override
  String get signInToUseThis => 'usar isto';

  @override
  String get enabled => 'ativado';

  @override
  String get disabled => 'desativado';

  @override
  String sourcesCount(int count) {
    return '$count fontes';
  }

  @override
  String removeRepoSemantic(String name) {
    return '$name, remover repo';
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
    return '$name, $count fontes';
  }

  @override
  String repoRefreshSemantic(String name) {
    return '$name, atualizar';
  }

  @override
  String repoUpdateAllSemantic(String name, int count) {
    return '$name, atualizar tudo ($count)';
  }

  @override
  String repoRemoveSemantic(String name) {
    return '$name, remover';
  }

  @override
  String sourceUpdateSemantic(String name) {
    return '$name, atualizar';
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
    return '$name, configurações';
  }

  @override
  String sourceRemoveSemantic(String name) {
    return '$name, remover';
  }

  @override
  String sourceEnabledSemantic(String name, String state) {
    return '$name, $state';
  }

  @override
  String titleInstalledCount(String title, int count) {
    return '$title, $count instaladas';
  }

  @override
  String titleCheckUpdatesSemantic(String title) {
    return '$title, verificar atualizações';
  }

  @override
  String titleRemoveRepoSemantic(String title) {
    return '$title, remover repo';
  }

  @override
  String titleApplyUpdatesSemantic(String title, String what) {
    return '$title, aplicar $what';
  }

  @override
  String get oneUpdate => '1 atualização';

  @override
  String nUpdates(int count) {
    return '$count atualizações';
  }

  @override
  String percentRead(int percent) {
    return '$percent% lido';
  }

  @override
  String get couldntLoadDownloadOptions =>
      'Não foi possível carregar as opções de download';

  @override
  String selectedEpisodesOfTotal(int selected, int total) {
    return '$selected de $total episódios';
  }

  @override
  String episodeSemantic(int number) {
    return 'Episódio $number';
  }

  @override
  String get textColour => 'Cor do texto';

  @override
  String get textOpacity => 'Opacidade do texto';

  @override
  String get outlineStyle => 'Estilo do contorno';

  @override
  String get ownStylingKept =>
      'As legendas com estilo próprio mantêm o delas enquanto as legendas estilizadas estão ligadas';

  @override
  String get outlineColour => 'Cor do contorno';

  @override
  String get outlineWidth => 'Largura do contorno';

  @override
  String get positionTop => 'Em cima';

  @override
  String get positionBottom => 'Embaixo';

  @override
  String get subtitleSize => 'Tamanho';

  @override
  String get colourWhite => 'Branco';

  @override
  String get colourYellow => 'Amarelo';

  @override
  String get colourGreen => 'Verde';

  @override
  String get colourRed => 'Vermelho';

  @override
  String get colourBlack => 'Preto';

  @override
  String get tapToDownloadFont => 'Toque para baixar';

  @override
  String get subtitleOutlineNone => 'Nenhum';

  @override
  String get subtitleOutlineSoft => 'Sombra suave';

  @override
  String get subtitleOutlineOutline => 'Contorno';

  @override
  String get subtitleOutlineBold => 'Contorno grosso';

  @override
  String get subtitleOutlineShadow => 'Sombra projetada';

  @override
  String get subtitleOutlineGlow => 'Brilho';

  @override
  String noSubtitlesFoundFor(String query) {
    return 'Nenhuma legenda encontrada para \"$query\".';
  }

  @override
  String searchFailedWithError(String error) {
    return 'A pesquisa falhou: $error';
  }

  @override
  String downloadFailedWithError(String error) {
    return 'Falha no download: $error';
  }

  @override
  String decreaseDelay(String label) {
    return 'Diminuir $label';
  }

  @override
  String increaseDelay(String label) {
    return 'Aumentar $label';
  }

  @override
  String alignedDelay(String offset) {
    return 'Alinhado $offset';
  }

  @override
  String get subtitleSyncVoiceCaptured =>
      'Voz capturada ✓ — reproduza até a legenda aparecer e toque em Legenda vista. (Você pode fechar esta tela enquanto isso.)';

  @override
  String get subtitleSyncTextCaptured =>
      'Legenda capturada ✓ — agora toque em Voz ouvida quando ouvir a fala.';

  @override
  String get subtitleSyncHint =>
      'Sincronização automática: toque quando OUVIR uma fala e depois quando a LEGENDA dela aparecer.';

  @override
  String get voiceHeard => 'Voz ouvida';

  @override
  String get subtitleSeen => 'Legenda vista';

  @override
  String get contrast => 'Contraste';

  @override
  String get saturation => 'Saturação';

  @override
  String get gamma => 'Gamma';

  @override
  String get hue => 'Matiz';

  @override
  String get drm => 'DRM';

  @override
  String get sourceFallback => 'Fonte';

  @override
  String get expandAll => 'Expandir tudo';

  @override
  String downloadedSummary(int count, String size) {
    return '$count baixados · $size';
  }

  @override
  String ofTotalDownloaded(int done, int total) {
    return '$done de $total';
  }

  @override
  String episodesDownloadedOfTotal(int done, int total) {
    return '$done de $total baixados';
  }

  @override
  String removeAllEpisodesOfShow(int count, String title) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count episódios',
      one: '1 episódio',
    );
    return 'Remover todos os $_temp0 de \"$title\" deste dispositivo?';
  }

  @override
  String get mangaChaptersYouDownloadAppearHere =>
      'Os capítulos de mangá que você baixar aparecem aqui';

  @override
  String get parallelDownloadsSubtitle =>
      'Quantos episódios são baixados ao mesmo tempo. Capítulos são baixados sempre um de cada vez.';

  @override
  String get connectionsPerDownloadSubtitle =>
      'Quantas conexões de segmentos um episódio usa e quantas páginas são buscadas de uma vez em um capítulo. Mais = mais rápido, com mais dados de uma vez.';

  @override
  String get savingToYourFolder => 'Salvando na sua pasta…';

  @override
  String get notAvailableOfflineYet => 'Ainda não disponível offline';

  @override
  String get downloadFileGone =>
      'That file is gone — it may have been deleted outside the app';

  @override
  String get downloadQueued => 'Na fila';

  @override
  String get downloadPreparing => 'Preparando…';

  @override
  String get downloadFinalizing => 'Processando…';

  @override
  String downloadPausedProgress(int percent) {
    return 'Pausado · $percent%';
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
  String get downloadFailedStatus => 'Falhou';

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
  String get mangaDownloads => 'Downloads de mangá';

  @override
  String get novelDownloads => 'Downloads de novelas';

  @override
  String get downloadingSection => 'Baixando';

  @override
  String stopAllCount(int count) {
    return 'Parar tudo ($count)';
  }

  @override
  String clearFailedCount(int count) {
    return 'Limpar falhas ($count)';
  }

  @override
  String stopDownloadingBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count capítulos na fila',
      one: '1 capítulo na fila',
    );
    return 'Cancelar $_temp0. Os capítulos já baixados são mantidos.';
  }

  @override
  String clearedFailedCount(int count) {
    return '$count falhas limpas';
  }

  @override
  String chapterPagesProgress(int done, int total) {
    return '$done/$total páginas';
  }

  @override
  String showTitleQueued(String title) {
    return '$title · Na fila';
  }

  @override
  String showTitleDownloading(String title) {
    return '$title · Baixando…';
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
      other: '$count capítulos',
      one: '1 capítulo',
    );
    return 'Remover todos os $_temp0 de \"$title\" deste dispositivo?';
  }

  @override
  String chaptersWithSize(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count capítulos',
      one: '1 capítulo',
    );
    return '$_temp0 · $size';
  }

  @override
  String get deleteAllEpisodesTooltip => 'Excluir todos os episódios';

  @override
  String get deleteAllChaptersTooltip => 'Excluir todos os capítulos';

  @override
  String get cancelDownloadTooltip => 'Cancelar';

  @override
  String get removeDownloadTooltip => 'Remover';

  @override
  String get positionLabel => 'Posição';

  @override
  String get relativeTomorrow => 'Amanhã';

  @override
  String get scheduleSlotMorning => 'MANHÃ';

  @override
  String get scheduleSlotAfternoon => 'TARDE';

  @override
  String get scheduleSlotEvening => 'NOITE';

  @override
  String get scheduleSlotLateNight => 'MADRUGADA';

  @override
  String get nothingAiringOnThisDay => 'Nada exibindo neste dia.';

  @override
  String get nothingReleasingOnThisDay => 'Nada lançando neste dia.';

  @override
  String get noneOfFollowedAirOnThisDay =>
      'Nenhum dos animes que você segue é exibido neste dia.';

  @override
  String get scheduleAired => 'Exibido em';

  @override
  String get scheduleLive => '● AO VIVO';

  @override
  String get scheduleSoon => 'Em breve';

  @override
  String scheduleInHours(int hours) {
    return 'em ${hours}h';
  }

  @override
  String scheduleInDays(int days) {
    return 'em ${days}d';
  }

  @override
  String scheduleCountDot(int count, String noun) {
    return '· $count $noun';
  }

  @override
  String get scheduleNounAiring => 'exibindo';

  @override
  String get scheduleNounReleasing => 'lançando';

  @override
  String seriesWithDate(String date) {
    return 'Série · $date';
  }

  @override
  String movieWithDate(String date) {
    return 'Filme · $date';
  }

  @override
  String todayWithDate(String date) {
    return 'Hoje, $date';
  }

  @override
  String extensionCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count extensões',
      one: '1 extensão',
    );
    return '$_temp0';
  }

  @override
  String get pasteRepoBaseUrlMihon =>
      'Cole a URL base do repo — o app encontra o arquivo de índice sozinho. Um link direto para index.pb ou index.json também funciona.';

  @override
  String get pasteRepoBaseUrlTsundoku =>
      'Cole a URL base do repo — o app encontra o arquivo de índice. Um link direto para index.pb ou index.json também funciona.';

  @override
  String get pasteRepoBaseUrlIReader =>
      'Cole a URL base do repo — o app encontra o index.min.json sozinho. Um link direto para o index.min.json também funciona.';

  @override
  String get pasteRepoBaseUrlAniyomi =>
      'Cole a URL base do repo — o app acrescenta \"/index.min.json\" automaticamente.';

  @override
  String get pasteRepoBaseUrlAniyomiTv =>
      'Cole a URL base do repo — o app acrescenta \"/index.min.json\" automaticamente.';

  @override
  String get pasteRepoIndexJsonUrl =>
      'Cole a URL do index.json do repo — o arquivo JSON que lista todas as fontes do repo, e não a URL do .js de um único provedor.';

  @override
  String get pasteRepoIndexJsonUrlShort => 'Cole a URL do index.json do repo.';

  @override
  String get pasteCloudStreamRepoUrlFull =>
      'Cole a URL de um repositório CloudStream — o app carrega todas as fontes listadas nele.';

  @override
  String get youCanAddRepoBackLater =>
      'Você pode adicionar o repo de volta depois.';

  @override
  String get failedToLoad => 'Falha ao carregar';

  @override
  String failedToLoadError(String error) {
    return 'Falha ao carregar: $error';
  }

  @override
  String get noSourceLoaded =>
      'Nenhuma fonte carregada — a extensão pode ser incompatível ou o download falhou.';

  @override
  String get repoAdded => 'Repo adicionado.';

  @override
  String repoAddedWithSources(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'fontes',
      one: 'fonte',
    );
    return 'Repo adicionado — $count $_temp0';
  }

  @override
  String repoAddedWithSourcesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'fontes disponíveis',
      one: 'fonte disponível',
    );
    return 'Repo adicionado — $count $_temp0. Instale as que quiser.';
  }

  @override
  String get upToDate => 'Atualizado';

  @override
  String updatedNSources(int count) {
    return '$count fonte(s) atualizada(s)';
  }

  @override
  String get enterManifestUrl => 'Digite uma URL de manifesto.';

  @override
  String get approve => 'Aprovar';

  @override
  String get changePhoto => 'Mudar a foto';

  @override
  String get typingIsAPain => 'Digitar é chato?';

  @override
  String get dontHaveAnAccount => 'Não tem uma conta?';

  @override
  String get signUp => 'Criar conta';

  @override
  String get resetLinkSent =>
      'Link de redefinição enviado — veja seu e-mail (e o spam).';

  @override
  String get codeExpired => 'Código expirado';

  @override
  String get somethingWentWrong => 'Algo deu errado';

  @override
  String get pairingCodeTimedOut =>
      'O código de pareamento expirou. Obtenha um novo.';

  @override
  String get couldntStartPairing =>
      'Não foi possível iniciar o pareamento — verifique sua conexão.';

  @override
  String get approvalFailed => 'Aprovação falhou. Tente de novo.';

  @override
  String get pickAtLeastOneTracker =>
      'Escolha pelo menos um rastreador conectado.';

  @override
  String get sendFailedTryAgain => 'O envio falhou. Tente de novo.';

  @override
  String get signUpFailed => 'Falha ao criar a conta';

  @override
  String get invalidEmailOrPassword => 'E-mail ou senha inválidos';

  @override
  String get authenticationFailed => 'Falha na autenticação';

  @override
  String get couldNotReconnect => 'Não foi possível reconectar';

  @override
  String get couldntUpdatePhoto => 'Não foi possível atualizar a foto';

  @override
  String welcomeToApp(String appName) {
    return 'Bem-vindo ao $appName';
  }

  @override
  String onboardingTvSubtitle(String appName) {
    return 'O $appName vem com fontes embutidas, então o conteúdo está pronto na hora. Você pode adicionar mais repositórios quando quiser em Configurações → Provedores.';
  }

  @override
  String get onboardingBuiltInReady =>
      'As fontes embutidas estão prontas para assistir, ler e ouvir';

  @override
  String get onboardingAddMoreAnytime =>
      'Adicione mais repositórios quando quiser';

  @override
  String get onboardingManageProviders =>
      'Gerencie as fontes quando quiser em Configurações → Provedores';

  @override
  String get providersWaitingInSettings =>
      'Adicione uma fonte agora, ou dê uma volta primeiro — Provedores está sempre esperando nas Configurações.';

  @override
  String get bufferSizeLow => 'Baixo (32 MB) — pouca RAM / TV';

  @override
  String get bufferSizeDefault => 'Padrão (128 MB)';

  @override
  String get bufferSizeHigh => 'Alto (512 MB) — mais suave';

  @override
  String get bufferLengthLow => 'Baixo (15s) — pouca RAM / TV';

  @override
  String get bufferLengthDefault => 'Padrão (60s)';

  @override
  String get bufferLengthHigh => 'Alto (120s) — mais suave';

  @override
  String get bufferLengthMax => 'Máximo (300s) — o maior';

  @override
  String nUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count atualizações disponíveis',
      one: '1 atualização disponível',
    );
    return '$_temp0';
  }

  @override
  String languageCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count idiomas',
      one: '1 idioma',
    );
    return '$_temp0';
  }

  @override
  String noExtensionsMatchQuery(String query) {
    return 'Nenhuma extensão corresponde a \"$query\".';
  }

  @override
  String noCloudStreamReposAddedYetTap(String add) {
    return 'Nenhum repo do CloudStream adicionado ainda.\nToque em $add para adicionar um.';
  }

  @override
  String noCloudStreamReposAddedYetPress(String add) {
    return 'Nenhum repo do CloudStream adicionado ainda.\nPressione $add para adicionar um.';
  }

  @override
  String noProvidersMatchQuery(String query) {
    return 'Nenhum provedor corresponde a \"$query\".';
  }

  @override
  String noInstalledProvidersMatchQuery(String query) {
    return 'Nenhum provedor instalado corresponde a \"$query\".';
  }

  @override
  String noReposAddedYetTap(String add) {
    return 'Nenhum repo adicionado ainda.\nToque em $add para adicionar um.';
  }

  @override
  String noReposAddedYetPress(String add) {
    return 'Nenhum repo adicionado ainda.\nPressione $add para adicionar um.';
  }

  @override
  String get showingEveryInstalledProvider =>
      'Mostrando todos os provedores instalados';

  @override
  String get showingMangaNovelProviders =>
      'Mostrando provedores de mangá e novela';

  @override
  String get mangaNovelOnly => 'Somente mangá e novela';

  @override
  String get showAllProviders => 'Mostrar todos';

  @override
  String get noMangaNovelProvidersInstalled =>
      'Nenhum provedor de mangá/novela instalado.';

  @override
  String alreadyInstalledSourcesFromRepoStay(String name) {
    return 'As fontes de \"$name\" que já estavam instaladas continuam instaladas. ';
  }

  @override
  String get pluginIndexPasteHelp =>
      'Cole a URL de um índice de plugins — um array JSON de entradas de plugin (id, name, site, lang, version, url, iconUrl).';

  @override
  String get loadingTrailer => 'Carregando trailer…';

  @override
  String get trailerUnavailable => 'Trailer indisponível';

  @override
  String get decoderHardwareRecommended => 'Hardware+ (recomendado)';

  @override
  String get decoderHardwareFaster => 'Hardware (mais rápido)';

  @override
  String get decoderSoftwareCompatible => 'Software (mais compatível)';

  @override
  String get decoderAuto => 'Automático';

  @override
  String get rendererAutoRecommended => 'Automático (recomendado)';

  @override
  String get rendererGpuStandard => 'GPU — renderizador padrão';

  @override
  String get rendererGpuNextExperimental => 'GPU Next — Vulkan, experimental';

  @override
  String get rendererMediacodecEmbed =>
      'MediaCodec Embed — corrige vídeo preto';

  @override
  String get shaderStyleSharpenClean => 'Nitidez — fontes limpas em 1080p';

  @override
  String get shaderStyleDeblurSoft => 'Desfocar — fontes desfocadas';

  @override
  String get shaderStyleDenoiseGrainy =>
      'Reduzir ruído — granulado / comprimido';

  @override
  String get shaderTierMidLight => 'GPU intermediária — leve, suave';

  @override
  String get shaderTierHighHeavy =>
      'GPU de alto desempenho — mais pesado, o mais nítido';

  @override
  String get closeConfirmDoubleBackLabel =>
      'Voltar duas vezes — pressione voltar duas vezes para sair';

  @override
  String get closeConfirmAskLabel =>
      'Confirmação de saída — perguntar antes de sair';

  @override
  String get closeConfirmExitImmediatelyLabel =>
      'Fechar direto — sair imediatamente';

  @override
  String get zMode => 'Z Mode';

  @override
  String get zModeSubtitle =>
      'Navegue pelo AniList e TMDB, assista pelas suas fontes';

  @override
  String get metadata => 'Metadados';

  @override
  String get metadataSubtitle => 'Capas, títulos e descrições';

  @override
  String get animeMetadata => 'Metadados de anime';

  @override
  String get animeMetadataSubtitle =>
      'De onde vêm as informações de anime e mangá';

  @override
  String get videoMetadata => 'Metadados de filmes e TV';

  @override
  String get videoMetadataSubtitle =>
      'De onde vêm as informações de filmes e séries';

  @override
  String get malLoginForLists =>
      'Entre no MyAnimeList em Rastreadores para sincronizar suas listas';

  @override
  String get zModeExperimental => 'Experimental';

  @override
  String get modeAnime => 'Anime';

  @override
  String get modeMovieTv => 'Filme/TV';

  @override
  String sourceLabel(String name) {
    return 'Fonte: $name';
  }

  @override
  String get wrongTitle => 'Título errado?';

  @override
  String get noSourceHasThisYet => 'Nenhuma fonte tem isso ainda';

  @override
  String get checkedTopSources =>
      'Verifiquei suas principais fontes — nenhuma tinha isso';

  @override
  String get pickTheRightTitle => 'Escolha o título certo';

  @override
  String get searchThisSource => 'Pesquisar nesta fonte';

  @override
  String matchSaved(String name) {
    return 'Salvo. Correspondência agora com $name.';
  }

  @override
  String get chooseSource => 'Escolha uma fonte';

  @override
  String get whichOneIsIt => 'Qual deles é?';

  @override
  String searchingSourceShort(String name) {
    return 'Pesquisando em $name';
  }

  @override
  String matchResultCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count resultados',
      one: '1 resultado',
    );
    return '$_temp0';
  }

  @override
  String nothingOnSource(String name) {
    return 'Nada em $name';
  }

  @override
  String get sourceMayNotCarryIt => 'Esta fonte pode não ter. Tente outra.';

  @override
  String get currentMatchBadge => 'ATUAL';

  @override
  String get scheduleAndLists => 'Agenda e listas';

  @override
  String get scheduleHubDesc => 'O que está exibindo, dia a dia';

  @override
  String get trackerCoversVideo => 'Filmes e séries';

  @override
  String get listKindManga => 'Mangá';

  @override
  String get listKindNovel => 'Novela';

  @override
  String get listKindAnimeDesc => 'Assistindo, concluídos, planejando';

  @override
  String get listKindMangaDesc => 'Lendo, concluídos, planejando';

  @override
  String get listKindNovelDesc => 'Light novels nesta conta';

  @override
  String get sortPopularity => 'Popular';

  @override
  String get sortScore => 'Mais bem avaliados';

  @override
  String get sortTrending => 'Em alta';

  @override
  String get sortNewest => 'Mais recentes';

  @override
  String get sortTitle => 'A-Z';

  @override
  String filtersNeedProvider(String provider) {
    return 'Os filtros precisam de $provider. Troque-o nas Configurações.';
  }

  @override
  String get format => 'Formato';

  @override
  String get minimumScore => 'Nota mínima';

  @override
  String get searchAnime => 'Pesquisar anime';

  @override
  String get searchMoviesTv => 'Pesquisar filmes e TV';

  @override
  String get searchManga => 'Pesquisar mangá';

  @override
  String get searchNovels => 'Pesquisar novelas';

  @override
  String get adultCatalogue => 'Títulos adultos no catálogo';

  @override
  String get adultCatalogueSubtitle =>
      'Deixar o AniList, MyAnimeList e TMDB retornarem resultados 18+';

  @override
  String get enableAdultCatalogue => 'Mostrar títulos adultos?';

  @override
  String get enableAdultCatalogueBody =>
      'A pesquisa e a navegação podem retornar títulos 18+ do seu provedor de metadados. O Simkl não tem essa opção e não é afetado.';

  @override
  String get adultOnly => 'Adulto';

  @override
  String get yourSavedAnimeList => 'Sua lista de anime salva';

  @override
  String get yourSavedMangaList => 'Sua lista de mangá salva';

  @override
  String get yourSavedNovelList => 'Sua lista de novelas salva';

  @override
  String get epub => 'EPUB';

  @override
  String get exportAsEpub => 'Exportar como EPUB';

  @override
  String chaptersDownloadedCount(int done, int total) {
    return '$done de $total capítulos baixados';
  }

  @override
  String get noChaptersDownloadedToExport =>
      'Nenhum capítulo baixado ainda — baixe alguns primeiro.';

  @override
  String get allChapters => 'Todos os capítulos';

  @override
  String get startChapter => 'Início';

  @override
  String get endChapter => 'Fim';

  @override
  String get includeChapterNumber => 'Incluir o número do capítulo';

  @override
  String get includeChapterNumberSubtitle =>
      '\"Capítulo 5: Título\" em vez de só \"Título\"';

  @override
  String get fileNameLabel => 'Nome do arquivo';

  @override
  String get folderLabel => 'Pasta';

  @override
  String exportingChapterProgress(int done, int total) {
    return 'Capítulo $done de $total';
  }

  @override
  String exportedToFolder(String folder) {
    return 'Exportado para $folder';
  }

  @override
  String get epubExportFailed => 'Não foi possível salvar o EPUB';

  @override
  String get export => 'Exportar';

  @override
  String get keepDownloadsPrivate => 'Manter os downloads privados';

  @override
  String get keepDownloadsPrivateSubtitle =>
      'Os novos downloads de vídeo ficam dentro do Hutatsu em vez da pasta Downloads. Eles são apagados quando você desinstala o Hutatsu. Capítulos e exportações não são afetados.';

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
  String get danmakuComments => 'Comentários danmaku';

  @override
  String get danmakuCommentsSubtitle =>
      'Comentários rolando sobre o vídeo. Desligado por padrão; nunca exibido para perfis Infantis ou no modo incógnito.';

  @override
  String get danmakuCommentsUnavailableSubtitle =>
      'Indisponível para perfis Infantis, no modo incógnito ou antes de o seu perfil carregar.';

  @override
  String get danmakuNoSourceSubtitle =>
      'Ainda não há uma fonte de comentários disponível, então o danmaku não pode ser ativado.';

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
  String get bufferSectionPrefetch => 'Pré-busca e pré-cache';

  @override
  String get cacheNextEpisodeEarly => 'Cache next episode early';

  @override
  String get cacheNextEpisodeEarlyDescription =>
      'Get the next episode ready near the end of this one so it starts faster. Uses a little data.';

  @override
  String nextUpHeader(int seconds) {
    return 'A SEGUIR · ${seconds}s';
  }

  @override
  String nextUpEpisodePrefix(String number) {
    return 'Ep $number';
  }

  @override
  String get nextEpisodeCountdown => 'Contagem regressiva do próximo episódio';

  @override
  String get showNextEpisodePopup => 'Mostrar popup de Próximo Episódio';

  @override
  String get showNextEpisodePopupDescription =>
      'Show a countdown card near the end of an episode, before the next one starts. Needs autoplay next.';

  @override
  String remainingMinutesLeft(int minutes) {
    return 'faltam ${minutes}m';
  }

  @override
  String remainingHoursMinutesLeft(int hours, int minutes) {
    return 'faltam ${hours}h ${minutes}m';
  }

  @override
  String remainingHoursLeft(int hours) {
    return 'faltam ${hours}h';
  }

  @override
  String continueSeasonEpisode(int season, String episode) {
    return 'T$season E$episode';
  }

  @override
  String get watchNow => 'Watch Now';

  @override
  String get viewDetails => 'View Details';

  @override
  String get suggestedRepositories => 'Repositórios sugeridos';

  @override
  String get suggestedRepoAlreadyAdded => 'Adicionado';

  @override
  String get suggestedRepoContainsNsfw => 'Contém 18+';

  @override
  String get suggestedRepoNsfwUnmarked => '18+ não marcado';

  @override
  String get suggestedKindStreaming => 'Streaming';

  @override
  String get suggestedKindManga => 'Mangá';

  @override
  String get suggestedKindNovel => 'Romance';

  @override
  String get suggestedGroupIndonesia => 'Indonésio';

  @override
  String get suggestedGroupArabic => 'Árabe';

  @override
  String get suggestedGroupFrench => 'Francês';

  @override
  String get suggestedGroupItalian => 'Italiano';

  @override
  String get suggestedGroupGerman => 'Alemão';

  @override
  String get suggestedGroupUkrainian => 'Ucraniano';

  @override
  String get suggestedGroupTurkish => 'Turco';

  @override
  String get suggestedGroupPortuguese => 'Português';

  @override
  String get suggestedGroupSpanish => 'Espanhol';

  @override
  String get suggestedGroupHindi => 'Hindi';

  @override
  String get suggestedGroupBengali => 'Bengali';

  @override
  String get suggestedGroupNordic => 'Nórdico';

  @override
  String get suggestedGroupGeneral => 'Geral';

  @override
  String get suggestedGroupSpecial => 'Especial';

  @override
  String get suggestedAddons => 'Complementos sugeridos';

  @override
  String get suggestedStremioFunctionCatalog => 'Catálogos';

  @override
  String get suggestedStremioFunctionStream => 'Transmissões';

  @override
  String get suggestedStremioFunctionSubtitles => 'Legendas';

  @override
  String get suggestedStremioFunctionMeta => 'Metadados';

  @override
  String get suggestedStremioConfigurable => 'Configurável';

  @override
  String get suggestedStremioFreemium => 'Freemium';

  @override
  String get suggestedStremioPrivacyNote =>
      'Os complementos veem os seus pedidos e o seu endereço IP. Instale apenas complementos em que confia.';

  @override
  String get suggestedGroupVietnamese => 'Vietnamita';

  @override
  String get suggestedRepoCheckAvailability => 'Verificar disponibilidade';

  @override
  String get suggestedRepoChecking => 'Verificando…';

  @override
  String get suggestedRepoAvailable => 'Disponível';

  @override
  String get suggestedRepoUnavailable => 'Indisponível';

  @override
  String get suggestedRepoAvailabilityUnknown => 'Disponibilidade desconhecida';

  @override
  String get communityExtensionsTitle => 'Extensões da comunidade';

  @override
  String get communityExtensionsUnverifiedNotice =>
      'Não verificadas: as extensões da comunidade não são verificadas pelo Hutatsu e nunca são instaladas automaticamente. Baixe e instale apenas as que você escolher, uma por uma.';

  @override
  String get communityExtensionUnverified => 'Não verificada';

  @override
  String get communityExtensionDownloadInstall => 'Baixar e instalar';

  @override
  String communityExtensionConfirmTitle(String name) {
    return 'Instalar $name?';
  }

  @override
  String get communityExtensionConfirmBody =>
      'Esta extensão da comunidade não é verificada. O Hutatsu verificou apenas o hash do pacote, a consistência da assinatura e uma verificação básica. Continue apenas se confiar no repositório de origem.';

  @override
  String get communityCatalogFailed =>
      'Não foi possível carregar o catálogo da comunidade.';

  @override
  String get communityCatalogEmpty =>
      'Nenhuma extensão da comunidade para mostrar.';

  @override
  String get communityCatalogHidden =>
      'Extensões da comunidade indisponíveis para este perfil.';

  @override
  String communityQuarantinedCount(int count) {
    return '$count em quarentena após verificação básica';
  }

  @override
  String communityHiddenNsfwCount(int count) {
    return '$count ocultas pelo filtro 18+';
  }

  @override
  String get communityBlockScanPending => 'Aguardando verificação básica';

  @override
  String get communityBlockSignerChanged =>
      'Chave de assinatura alterada — instalação bloqueada';

  @override
  String get communityBlockSignerUnchecked =>
      'Consistência da assinatura ainda não verificada';

  @override
  String get communityBlockHashMissing =>
      'Hash do pacote ausente — instalação bloqueada';

  @override
  String get communityBlockInstallerUnavailable =>
      'Instalador ainda não disponível';

  @override
  String get communityBlockNsfw => 'Oculto pelo filtro 18+';

  @override
  String get communityScanPassed => 'Verificação básica aprovada';

  @override
  String get communityHashPresent => 'Hash listado';

  @override
  String get communitySignerConsistent => 'Assinatura consistente';

  @override
  String get nuvioPlugins => 'Plugins Nuvio';

  @override
  String get nuvioAddRepository => 'Adicionar repositório';

  @override
  String get nuvioRepositoryUrl => 'URL do manifesto do repositório';

  @override
  String get nuvioPrivacyNote =>
      'Os scrapers do Nuvio são código de terceiros. Só funcionam quando os ativas, veem os títulos que reproduzes e podem contactar os seus próprios servidores. Ativa apenas scrapers em que confias.';

  @override
  String get nuvioScrapersEnabled => 'Ativar scrapers do Nuvio';

  @override
  String get nuvioNoRepositories =>
      'Ainda sem repositórios. Adiciona um para começar.';

  @override
  String get nuvioRepositoryAdded => 'Repositório adicionado';

  @override
  String get nuvioRepositoryRemoved => 'Repositório removido';

  @override
  String get nuvioRepositoryRefreshed => 'Repositório atualizado';

  @override
  String get nuvioDisabledByRepository => 'Desativado pelo repositório';

  @override
  String get nuvioLimited => 'Limitado';

  @override
  String get nuvioOwnSettingsUnsupported =>
      'Definições próprias ainda não suportadas';

  @override
  String get nuvioRequestFailed => 'Pedido Nuvio falhou';

  @override
  String get nuvioInstallInvalidUrl =>
      'Introduza um URL de manifesto https público.';

  @override
  String get nuvioInstallNoUsableScrapers =>
      'Esse manifesto não lista scrapers utilizáveis.';

  @override
  String get nuvioInstallScraperDisabled =>
      'Este scraper está desativado pelo seu repositório.';

  @override
  String get nuvioInstallNotManifest =>
      'Esse URL não devolveu um manifesto de plugin Nuvio.';

  @override
  String get nuvioInstallNotRepositoryManifest =>
      'Esse URL não é um manifesto de repositório de plugins Nuvio.';

  @override
  String get nuvioInstallStremioManifest =>
      'Esse URL não é um manifesto de repositório de plugins Nuvio. Manifestos de addons estilo Stremio pertencem aos addons Stremio.';

  @override
  String get nuvioInstallOnlyPublicHttps =>
      'Só podem ser adicionados URLs https públicos.';

  @override
  String get nuvioInstallRateLimited =>
      'O host está a limitar os pedidos. Tente novamente mais tarde.';

  @override
  String get nuvioInstallTimedOut => 'O pedido expirou.';

  @override
  String get nuvioInstallFileTooLarge => 'Esse ficheiro é demasiado grande.';

  @override
  String nuvioInstallHttpStatus(int status) {
    return 'O host respondeu HTTP $status.';
  }

  @override
  String get nuvioInstallRequestFailed => 'O pedido falhou.';

  @override
  String get nuvioInstallTooManyRedirects => 'Redirecionamentos a mais.';

  @override
  String get hayaseInstallNotIndex =>
      'Esse URL não devolveu um índice de extensões Hayase.';

  @override
  String get hayaseInstallInvalidUrl =>
      'Introduz um URL público https de índice Hayase.';

  @override
  String hayaseInstallNoSupportedFiltered(int count) {
    return 'Esse índice não lista extensões suportadas ($count filtradas: só extensões torrent são suportadas; NZB, legendas e WebSeed não).';
  }

  @override
  String get hayaseInstallNoSupported =>
      'Esse índice não lista extensões suportadas.';

  @override
  String get hayaseInstallRefreshKept =>
      'Esse índice não pôde ser atualizado; a cópia instalada foi mantida.';

  @override
  String get hayaseInstallRepositoryRemoved => 'Este repositório foi removido.';

  @override
  String get hayaseInstallExtensionGone =>
      'Esta extensão já não está no repositório.';

  @override
  String get hayaseInstallFlaggedToggleOff =>
      'Esta extensão está marcada 18+ e o interruptor de fontes 18+ está desligado.';

  @override
  String get hayaseInstallCodeTooLarge =>
      'O código da extensão é demasiado grande.';

  @override
  String get hayaseInstallNoSourceExport =>
      'Esta extensão não exporta uma fonte Hayase.';

  @override
  String get hayaseInstallOnlyPublicHttps =>
      'Só podem ser adicionados URLs https públicos.';

  @override
  String get hayaseInstallRateLimited =>
      'O host está a limitar os pedidos. Tente novamente mais tarde.';

  @override
  String get hayaseInstallTimedOut => 'O pedido expirou.';

  @override
  String get hayaseInstallFileTooLarge => 'Esse ficheiro é demasiado grande.';

  @override
  String hayaseInstallHttpStatus(int status) {
    return 'O host respondeu HTTP $status.';
  }

  @override
  String get hayaseInstallRequestFailed => 'O pedido falhou.';

  @override
  String get hayaseInstallTooManyRedirects => 'Redirecionamentos a mais.';

  @override
  String get seanimeInstallInvalidUrl =>
      'Insira uma URL https pública de marketplace ou manifesto.';

  @override
  String get seanimeInstallNotMarketplace =>
      'Essa URL não retornou um marketplace Seanime.';

  @override
  String seanimeInstallNoSupportedFiltered(int count) {
    return 'Esse marketplace não lista extensões suportadas ($count filtradas: apenas provedores de streaming online e mangá são suportados).';
  }

  @override
  String get seanimeInstallNoSupported =>
      'Esse marketplace não lista extensões suportadas.';

  @override
  String get seanimeInstallNotManifest =>
      'Essa URL não retornou um manifesto de extensão Seanime.';

  @override
  String get seanimeInstallManifestRefreshKept =>
      'Esse manifesto não pôde ser atualizado; a cópia instalada foi mantida.';

  @override
  String get seanimeInstallMarketplaceRefreshKept =>
      'Esse marketplace não pôde ser atualizado; a cópia instalada foi mantida.';

  @override
  String get seanimeInstallRepositoryRemoved =>
      'Este repositório foi removido.';

  @override
  String get seanimeInstallExtensionGone =>
      'Esta extensão já não está no repositório.';

  @override
  String seanimeInstallUnsupportedLanguage(String detail) {
    return 'Linguagem de extensão não suportada: $detail.';
  }

  @override
  String get seanimeInstallFlaggedToggleOff =>
      'Esta extensão está marcada 18+ e o interruptor de fontes 18+ está desligado.';

  @override
  String get seanimeInstallManifestNotJson =>
      'O manifesto da extensão não é JSON válido.';

  @override
  String get seanimeInstallCodeTooLarge =>
      'O código da extensão é demasiado grande.';

  @override
  String seanimeInstallUnsupportedType(String detail) {
    return 'Tipo de extensão Seanime não suportado: $detail. Apenas provedores de streaming online e mangá são suportados.';
  }

  @override
  String get seanimeInstallUnsupportedTypeUnknown =>
      'Tipo de extensão Seanime não suportado.';

  @override
  String get seanimeInstallManifestTypeMismatch =>
      'O tipo do manifesto da extensão não corresponde à sua entrada no marketplace.';

  @override
  String get seanimeInstallManifestNoId =>
      'O manifesto da extensão não tem id.';

  @override
  String get seanimeInstallManifestIdMismatch =>
      'O id do manifesto da extensão não corresponde à sua entrada no marketplace.';

  @override
  String get seanimeInstallManifestNoCode =>
      'O manifesto da extensão não contém código.';

  @override
  String get seanimeInstallCodeUrlNotPublicHttps =>
      'A URL do código da extensão não é uma URL https pública.';

  @override
  String get seanimeInstallOnlyPublicHttps =>
      'Só podem ser adicionados URLs https públicos.';

  @override
  String get seanimeInstallRateLimited =>
      'O host está a limitar os pedidos. Tente novamente mais tarde.';

  @override
  String get seanimeInstallTimedOut => 'O pedido expirou.';

  @override
  String get seanimeInstallFileTooLarge => 'Esse ficheiro é demasiado grande.';

  @override
  String seanimeInstallHttpStatus(int status) {
    return 'O host respondeu HTTP $status.';
  }

  @override
  String get seanimeInstallRequestFailed => 'O pedido falhou.';

  @override
  String get seanimeInstallTooManyRedirects => 'Redirecionamentos a mais.';

  @override
  String get shosetsuInstallInvalidUrl =>
      'Insira uma URL https pública de repositório Shosetsu.';

  @override
  String get shosetsuInstallNoUsable =>
      'Esse repositório não lista extensões Shosetsu utilizáveis.';

  @override
  String get shosetsuInstallRefreshKept =>
      'Esse repositório não pôde ser atualizado; a cópia instalada foi mantida.';

  @override
  String get shosetsuInstallRepositoryRemoved =>
      'Este repositório foi removido.';

  @override
  String get shosetsuInstallExtensionGone =>
      'Esta extensão já não está no repositório.';

  @override
  String shosetsuInstallLibraryVersionUnsupported(
    String version,
    String supported,
  ) {
    return 'Esta extensão precisa da biblioteca Shosetsu $version; este host suporta $supported.';
  }

  @override
  String get shosetsuInstallFlaggedToggleOff =>
      'Esta extensão está marcada 18+ e o interruptor de fontes 18+ está desligado.';

  @override
  String get shosetsuInstallExtensionHashMismatch =>
      'A extensão baixada não corresponde ao seu hash declarado.';

  @override
  String get shosetsuInstallLibraryHashMismatch =>
      'A biblioteca baixada não corresponde ao seu hash declarado.';

  @override
  String get shosetsuInstallNoUsableDownloadUrl =>
      'Esta extensão não tem URL de download utilizável.';

  @override
  String get shosetsuInstallNoHeader =>
      'Esta extensão não tem cabeçalho Shosetsu.';

  @override
  String get shosetsuInstallHeaderIncomplete =>
      'O cabeçalho da extensão não declara seu id, versão e versão da biblioteca.';

  @override
  String get shosetsuInstallHeaderIdMismatch =>
      'O id do cabeçalho da extensão não corresponde ao índice.';

  @override
  String get shosetsuInstallHeaderVersionMismatch =>
      'A versão do cabeçalho da extensão não corresponde ao índice.';

  @override
  String get shosetsuInstallHeaderLibraryVersionMismatch =>
      'A versão da biblioteca do cabeçalho da extensão não corresponde ao índice.';

  @override
  String shosetsuInstallMissingLibrary(String detail) {
    return 'MissingExtensionLibrary: $detail';
  }

  @override
  String get shosetsuInstallNotIndex =>
      'Essa URL não retornou um índice de repositório Shosetsu.';

  @override
  String get shosetsuInstallOnlyPublicHttps =>
      'Só podem ser adicionados URLs https públicos.';

  @override
  String get shosetsuInstallRateLimited =>
      'O host está a limitar os pedidos. Tente novamente mais tarde.';

  @override
  String get shosetsuInstallTimedOut => 'O pedido expirou.';

  @override
  String get shosetsuInstallFileTooLarge => 'Esse ficheiro é demasiado grande.';

  @override
  String shosetsuInstallHttpStatus(int status) {
    return 'O host respondeu HTTP $status.';
  }

  @override
  String get shosetsuInstallRequestFailed => 'O pedido falhou.';

  @override
  String get shosetsuInstallTooManyRedirects => 'Redirecionamentos a mais.';

  @override
  String nuvioScrapersCount(int count) {
    return '$count scrapers';
  }

  @override
  String get stremioDirectoryTitle => 'Diretório de complementos';

  @override
  String get stremioDirectoryBrowse => 'Explorar o diretório de complementos';

  @override
  String get stremioDirectoryNote =>
      'Uma lista pesquisável de complementos documentados. Nada é instalado ou buscado até você tocar em um complemento ou no seu botão Verificar. Os selos marcados como suspeitos vêm apenas do nome e não são verificados.';

  @override
  String get stremioDirectorySearchHint => 'Pesquisar nome ou host';

  @override
  String stremioDirectoryCount(int count) {
    return '$count complementos';
  }

  @override
  String get stremioDirectoryEmpty => 'O diretório de complementos está vazio.';

  @override
  String get stremioDirectoryNoResults =>
      'Nenhum complemento corresponde à sua pesquisa ou filtro.';

  @override
  String get stremioDirectoryLoadFailed =>
      'Não foi possível carregar o diretório de complementos. Adicionar um complemento por URL continua funcionando.';

  @override
  String get stremioDirectoryChipIndonesia => 'Indonésia (pelo nome)';

  @override
  String get stremioDirectoryChipSubtitles => 'Legendas (pelo nome)';

  @override
  String get stremioDirectoryBadgeRecommended => 'Recomendado';

  @override
  String get stremioDirectoryBadgeAdult => '18+';

  @override
  String get stremioDirectoryBadgeAdultSuspected => '18+ (suspeito)';

  @override
  String get stremioDirectoryBadgeP2p => 'P2P';

  @override
  String get stremioDirectoryBadgeP2pSuspected => 'P2P (suspeito)';

  @override
  String get stremioDirectoryBadgeConfig => 'Precisa de configuração';

  @override
  String get stremioDirectoryBadgeConfigSuspected =>
      'Precisa de configuração (suspeito)';

  @override
  String get stremioDirectoryBadgeOutdated => 'Desatualizado (pelo nome)';

  @override
  String get stremioDirectoryCheck => 'Verificar';

  @override
  String get stremioDirectoryPlaceholderTitle =>
      'Configuração de espaço reservado';

  @override
  String get stremioDirectoryPlaceholderBody =>
      'A URL documentada deste complemento contém uma configuração de espaço reservado vazia, então ele pode não funcionar até você configurá-lo na sua própria página de configurações. Instalar mesmo assim?';

  @override
  String get stremioDirectoryInstallAnyway => 'Instalar mesmo assim';

  @override
  String get suggestedKindAnimeManga => 'Anime e mangá';

  @override
  String get seanimeExtensions => 'Extensões Seanime';

  @override
  String get seanimeAddMarketplace => 'Adicionar marketplace';

  @override
  String get seanimeMarketplaceUrl => 'URL do marketplace ou manifesto';

  @override
  String get seanimePrivacyNote =>
      'As extensões Seanime são código de terceiros. Apenas provedores de streaming online e mangá são suportados; entradas de torrent, plugin e fonte personalizada são filtradas. Uma extensão só é executada quando você a ativa, vê os títulos que você pesquisa, reproduz ou lê e pode contatar os próprios servidores. Conteúdo 18+ nem sempre é marcado. Ative apenas extensões em que você confia.';

  @override
  String get seanimeExtensionsEnabled => 'Ativar extensões Seanime';

  @override
  String get seanimeNoRepositories =>
      'Nenhum marketplace ainda. Adicione um para começar.';

  @override
  String get seanimeRepositoryAdded => 'Marketplace adicionado';

  @override
  String get seanimeRepositoryRemoved => 'Marketplace removido';

  @override
  String get seanimeRepositoryRefreshed => 'Marketplace atualizado';

  @override
  String get seanimeRequestFailed => 'A solicitação Seanime falhou';

  @override
  String seanimeExtensionsCount(int count) {
    return '$count extensões';
  }

  @override
  String seanimeFilteredCount(int count) {
    return '$count não suportadas (torrent/plugin/fonte personalizada)';
  }

  @override
  String seanimeHiddenNsfwCount(int count) {
    return '$count ocultas (alternância 18+ desligada)';
  }

  @override
  String get seanimeOnlineStream => 'Streaming online';

  @override
  String get seanimeConfigure => 'Configurar extensão';

  @override
  String get seanimeNeedsConfig => 'Precisa de configuração';

  @override
  String get seanimeUnsupportedLanguage => 'Linguagem não suportada';

  @override
  String get shosetsuExtensions => 'Extensões Shosetsu';

  @override
  String get shosetsuAddRepository => 'Adicionar repositório';

  @override
  String get shosetsuRepositoryUrl => 'URL base do repositório';

  @override
  String get shosetsuPrivacyNote =>
      'As extensões Shosetsu são código Lua de terceiros. Uma extensão só é executada quando você a ativa, vê os romances que você navega e lê e pode contactar os próprios servidores. O conteúdo 18+ não é marcado nos repositórios Shosetsu, e algumas extensões não têm hash de integridade para verificar. Ative apenas extensões confiáveis.';

  @override
  String get shosetsuExtensionsEnabled => 'Ativar extensões Shosetsu';

  @override
  String get shosetsuNoRepositories =>
      'Ainda sem repositórios. Adicione um para começar.';

  @override
  String get shosetsuRepositoryAdded => 'Repositório adicionado';

  @override
  String get shosetsuRepositoryRemoved => 'Repositório removido';

  @override
  String get shosetsuRepositoryRefreshed => 'Repositório atualizado';

  @override
  String get shosetsuRequestFailed => 'Falha na solicitação Shosetsu';

  @override
  String shosetsuExtensionsCount(int count) {
    return '$count extensões';
  }

  @override
  String shosetsuHiddenNsfwCount(int count) {
    return '$count ocultas (interruptor 18+ desligado)';
  }

  @override
  String get shosetsuConfigure => 'Configurar extensão';

  @override
  String get shosetsuNeedsConfig => 'Tem configurações';

  @override
  String shosetsuUnsupportedLibVer(String libVer) {
    return 'Precisa da biblioteca Shosetsu $libVer';
  }

  @override
  String get shosetsuStaleIndex =>
      'Mostrando índice salvo — não foi possível atualizar';

  @override
  String get dexTrustTitle => 'Verificar extensão';

  @override
  String dexTrustFirstInstall(String name) {
    return '$name nunca foi verificada neste dispositivo. O repositório não declara um assinante ou hash para conferir, então a instalação registrará sua impressão digital e mudanças futuras serão questionadas.';
  }

  @override
  String dexTrustSignerChanged(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name agora é assinada por um assinante diferente do que você aceitou antes (versão $oldVersion para $newVersion). Continue apenas se esperava a troca de editor.';
  }

  @override
  String dexTrustSignerMissing(String name) {
    return 'O assinante de $name não pôde ser lido, então a continuidade com a versão aceita não pode ser provada.';
  }

  @override
  String dexTrustUnsignedUpdate(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name não tem assinante para conferir e seu arquivo mudou nesta atualização (versão $oldVersion para $newVersion). Aceitar registrará a nova impressão digital.';
  }

  @override
  String dexTrustHashChangedUpdate(
    String name,
    String oldVersion,
    String newVersion,
  ) {
    return '$name mudou nesta atualização (versão $oldVersion para $newVersion). Seu repositório não prova o arquivo novo, aceitar registrará a nova impressão digital.';
  }

  @override
  String dexTrustLegacy(String name) {
    return '$name foi instalada antes de a verificação existir e nunca foi verificada neste dispositivo. Não será carregada até você aceitá-la aqui.';
  }

  @override
  String dexTrustHashMismatch(String name) {
    return 'O arquivo de $name neste dispositivo não corresponde mais à impressão digital aceita. Não será carregado até você aceitar o arquivo alterado aqui.';
  }

  @override
  String get dexTrustFullAccess =>
      'As extensões executam com acesso total dentro do app. A verificação prova apenas continuidade, não que uma extensão seja boa.';

  @override
  String get dexTrustPermissions => 'Permissões declaradas:';

  @override
  String get dexTrustNoPermissions =>
      'Nenhuma permissão declarada pôde ser lida para esta extensão.';

  @override
  String dexTrustFileHash(String hash) {
    return 'Impressão digital do arquivo: $hash';
  }

  @override
  String dexTrustSigner(String hash) {
    return 'Impressão digital do assinante: $hash';
  }

  @override
  String dexTrustRepo(String repo) {
    return 'Repositório: $repo';
  }

  @override
  String get dexTrustAccept => 'Confiar e instalar';

  @override
  String get dexTrustRefusedHash =>
      'Bloqueado: o arquivo baixado não corresponde à impressão digital declarada pelo repositório.';

  @override
  String get dexTrustRefusedSigner =>
      'Bloqueado: esta extensão não é assinada pelo assinante declarado pelo repositório.';

  @override
  String get dexTrustRefusedDowngrade =>
      'Bloqueado: não é permitido rebaixar uma extensão para uma versão anterior.';

  @override
  String get dexTrustRefusedUnreadable =>
      'Bloqueado: o arquivo da extensão não pôde ser lido ou verificado.';

  @override
  String get dexTrustRefusedGeneric =>
      'Bloqueado pelo portão de confiança de extensões. A versão anterior foi mantida.';

  @override
  String get dexQuarantineTitle => 'Extensões que precisam de verificação';

  @override
  String get dexQuarantineBody =>
      'Estas extensões estão neste dispositivo, mas não são carregadas até você verificar cada uma.';

  @override
  String get dexQuarantineVerify => 'Verificar';

  @override
  String get dexVerifying => 'Verificando extensões…';

  @override
  String get dexTrustUpdateDeferred =>
      'Algumas atualizações de extensões precisam da sua verificação em Fontes antes de instalar.';

  @override
  String get dexQuarantineReasonLegacy =>
      'Instalada antes de existir a verificação; não é carregada até você aceitá-la.';

  @override
  String get dexQuarantineReasonHashMismatch =>
      'O arquivo mudou desde que você o aceitou; não é carregado até você aceitar a mudança.';

  @override
  String get dexQuarantineReasonSignerChanged =>
      'Assinada por um assinante diferente do que você aceitou; não é carregada até você aceitá-la.';

  @override
  String get dexQuarantineReasonSignerMissing =>
      'Não foi possível ler o assinante, então a continuidade não pode ser provada; não é carregada até você aceitá-la.';

  @override
  String get dexQuarantineReasonUnreadable =>
      'Este arquivo não pôde ser lido ou verificado, então não pode ser carregado. Desinstale e reinstale a partir do repositório.';

  @override
  String get dexQuarantineReasonCorrupt =>
      'Os registros de verificação não puderam ser lidos; não é carregada até você aceitá-la novamente.';

  @override
  String get indexCacheStale =>
      'A mostrar cópia guardada — não foi possível atualizar';

  @override
  String get updateCheckUnknown =>
      'Não foi possível verificar atualizações — a mostrar informações guardadas';

  @override
  String get stremioBadgeConfigurationRequired => 'Configuração necessária';

  @override
  String get kotatsu => 'Kotatsu';

  @override
  String get addKotatsuRepo => 'Adicionar repo Kotatsu';

  @override
  String get pasteRepoBaseUrlKotatsu =>
      'Cole a URL base do repo — o app encontra o index.min.json sozinho. Um link direto para o index.min.json também funciona.';

  @override
  String get kotatsuUnsupportedRepo =>
      'Formato de repositório Kotatsu não suportado. Apenas o índice clássico de plugins JAR (index.min.json com entradas de plugin) é suportado.';

  @override
  String get kotatsuRepoLoadFailed =>
      'Não foi possível carregar este repositório.';

  @override
  String get kotatsuInstallFailed =>
      'Não foi possível instalar este plugin. A versão anterior foi mantida.';

  @override
  String kotatsuInstalledSources(int n) {
    return 'Plugin instalado: $n fontes. Ative as que quiser em Instaladas.';
  }

  @override
  String kotatsuEntrySummary(String version, int manga, int novel) {
    return 'v$version · $manga fontes de mangá · $novel novels (ignoradas)';
  }

  @override
  String get kotatsuNoRepos =>
      'Nenhum repo Kotatsu adicionado ainda.\nToque em \"Adicionar repo Kotatsu\" para adicionar.';

  @override
  String get kotatsuNoInstalled => 'Nenhuma fonte Kotatsu instalada.';

  @override
  String get hayaseExtensions => 'Extensões Hayase';

  @override
  String get hayaseAddIndex => 'Adicionar índice';

  @override
  String get hayaseIndexUrl => 'URL do índice Hayase';

  @override
  String get hayasePrivacyNote =>
      'As extensões Hayase são código de terceiros que encontra lançamentos torrent. Apenas extensões torrent são suportadas; entradas NZB, de legendas e WebSeed são filtradas. Uma extensão só é executada quando você a ativa, vê os títulos que você busca e reproduz e pode contatar seus próprios servidores. A reprodução torrent é peer-to-peer e exige aceitar primeiro o aviso de privacidade. Conteúdo 18+ nem sempre é marcado. Ative apenas extensões em que confia.';

  @override
  String get hayaseExtensionsEnabled => 'Ativar extensões Hayase';

  @override
  String get hayaseNoRepositories =>
      'Nenhum índice ainda. Adicione um para começar.';

  @override
  String get hayaseRepositoryAdded => 'Índice adicionado';

  @override
  String get hayaseRepositoryRemoved => 'Índice removido';

  @override
  String get hayaseRepositoryRefreshed => 'Índice atualizado';

  @override
  String get hayaseRequestFailed => 'A solicitação Hayase falhou';

  @override
  String hayaseExtensionsCount(int count) {
    return '$count extensões';
  }

  @override
  String hayaseFilteredCount(int count) {
    return '$count não suportadas (NZB/legendas/WebSeed)';
  }

  @override
  String hayaseHiddenNsfwCount(int count) {
    return '$count ocultas (opção 18+ desativada)';
  }

  @override
  String get hayaseAndroidOnly =>
      'A reprodução e os downloads torrent precisam do mecanismo torrent do Android, que esta plataforma não tem. Índices e extensões podem ser gerenciados aqui, mas as fontes Hayase não aparecerão nem serão reproduzidas neste dispositivo.';

  @override
  String hayaseCredentialOptions(int count) {
    return '$count opções de credenciais ignoradas';
  }

  @override
  String get torrentPrivacyTitle => 'Privacidade peer-to-peer';

  @override
  String get torrentPrivacyBody =>
      'Torrents conectam-se diretamente a outras pessoas (pares). Seu endereço IP ficará visível para pares, trackers e a DHT, e seu dispositivo envia partes enquanto um torrent é reproduzido ou baixado. Parar a reprodução, pausar ou cancelar um download, desativar o peer-to-peer ou trocar de perfil fecha as conexões; nada continua em segundo plano depois. Um download interrompido ao fechar o app só retoma para o mesmo perfil que permitiu o peer-to-peer, e um download pausado nunca retoma sozinho. Se o uso de torrents é permitido na sua rede e segundo sua lei local é sua responsabilidade. Permitir peer-to-peer para este perfil?';

  @override
  String get torrentPrivacyAllow => 'Permitir peer-to-peer';

  @override
  String get torrentPrivacyDecline => 'Agora não';

  @override
  String get torrentPrivacyAllowed => 'Peer-to-peer permitido para este perfil';

  @override
  String get torrentPrivacyOff => 'Peer-to-peer desativado para este perfil';

  @override
  String get torrentClearCache => 'Limpar cache torrent';

  @override
  String get torrentCacheCleared => 'Cache torrent limpo';

  @override
  String get suggestedKindMusic => 'Música';

  @override
  String get echoExtensions => 'Extensões Echo';

  @override
  String get echoMusicExtensions => 'Extensões de música';

  @override
  String get echoMusicExtensionsAndroidOnly =>
      'Extensões de música (somente Android)';

  @override
  String get echoAddIndex => 'Adicionar índice';

  @override
  String get echoIndexUrl => 'URL do índice Echo';

  @override
  String get echoPrivacyNote =>
      'As extensões Echo são código Android de terceiros com acesso total ao app. Apenas extensões de música são suportadas; letras, rastreadores, baixadores e itens não musicais são filtrados. Uma extensão só é baixada ao ser ativada, após a confirmação de confiança, e vê as faixas pesquisadas e tocadas. Nenhum login é feito e nenhuma credencial é dada às extensões, então as que precisam de conta podem não tocar. Conteúdo 18+ nem sempre é marcado. Ative apenas extensões confiáveis. Extensões de letras também são suportadas; tocar em Letras envia a faixa em reprodução para uma extensão de letras ativada por você.';

  @override
  String get echoExtensionsEnabled => 'Ativar extensões Echo';

  @override
  String get echoNoRepositories =>
      'Nenhum índice ainda. Adicione um para começar.';

  @override
  String get echoRepositoryAdded => 'Índice adicionado';

  @override
  String get repositoryAlreadyInProfile =>
      'Este repositório já está no seu perfil.';

  @override
  String get removeRepositoryLastOwner =>
      'Este é o último perfil que usa este repositório, então ele será removido deste dispositivo e suas extensões instaladas serão desinstaladas.';

  @override
  String get removeRepositoryOtherProfilesKeep =>
      'Outros perfis ainda usam este repositório, então ele e suas extensões instaladas permanecem neste dispositivo para eles.';

  @override
  String get echoRepositoryRemoved => 'Índice removido';

  @override
  String get echoRepositoryRefreshed => 'Índice atualizado';

  @override
  String get echoRequestFailed => 'Falha na solicitação Echo';

  @override
  String get stremioRequestFailed => 'Falha na solicitação Stremio';

  @override
  String echoExtensionsCount(int count) {
    return '$count extensões';
  }

  @override
  String echoFilteredCount(int count) {
    return '$count não suportados (rastreador/outros/não música)';
  }

  @override
  String echoHiddenNsfwCount(int count) {
    return '$count ocultos (alternância 18+ desligada)';
  }

  @override
  String get echoAndroidOnly =>
      'As extensões Echo são código Android e não podem rodar nesta plataforma. Índices podem ser gerenciados aqui, mas extensões não serão instaladas nem tocarão neste dispositivo.';

  @override
  String get echoSearchTracks => 'Pesquisar faixas';

  @override
  String get echoLyrics => 'Letra';

  @override
  String get echoLyricsLoading => 'Carregando letra…';

  @override
  String get echoLyricsNone => 'Nenhuma letra encontrada para esta faixa.';

  @override
  String get echoSearchHint => 'Música ou artista';

  @override
  String get echoNoTracks =>
      'Nenhuma faixa ainda. Pesquise com uma extensão ativa.';

  @override
  String get echoNoActiveExtensions =>
      'Nenhuma extensão Echo ativa. Adicione um índice e ative uma abaixo.';

  @override
  String get echoInstalled => 'instalada';

  @override
  String get echoUpdateExtension => 'Atualizar extensão';

  @override
  String get echoBrowseCatalog => 'Explorar catálogo';

  @override
  String get echoCatalogUnavailable =>
      'O catálogo não está disponível para este perfil.';

  @override
  String get echoCatalogUnsupported =>
      'Esta extensão não tem catálogo para explorar.';

  @override
  String get echoCatalogEmpty => 'Ainda não há nada aqui.';

  @override
  String get echoPlayAll => 'Reproduzir tudo';

  @override
  String get echoRadio => 'Rádio';

  @override
  String get echoKindTrack => 'Faixa';

  @override
  String get echoKindAlbum => 'Álbum';

  @override
  String get echoKindArtist => 'Artista';

  @override
  String get echoKindPlaylist => 'Playlist';

  @override
  String get echoLibrary => 'Biblioteca de música';

  @override
  String get echoFavorites => 'Favoritos';

  @override
  String get echoPlaylists => 'Playlists';

  @override
  String get echoHistory => 'Histórico de escuta';

  @override
  String get echoNoFavorites =>
      'Ainda sem favoritos. Toque no coração de uma faixa.';

  @override
  String get echoNoPlaylists => 'Ainda sem playlists.';

  @override
  String get echoNoHistory => 'Nada reproduzido ainda.';

  @override
  String get echoCreatePlaylist => 'Nova playlist';

  @override
  String get echoPlaylistName => 'Nome da playlist';

  @override
  String get echoAddToPlaylist => 'Adicionar à playlist';

  @override
  String get echoPlayNext => 'Reproduzir a seguir';

  @override
  String get echoAddToQueue => 'Adicionar à fila';

  @override
  String get echoQueue => 'Fila';

  @override
  String get echoShuffle => 'Aleatório';

  @override
  String get echoRepeatOff => 'Repetição desativada';

  @override
  String get echoRepeatAll => 'Repetir tudo';

  @override
  String get echoRepeatOne => 'Repetir uma';

  @override
  String get echoClearHistory => 'Limpar histórico';

  @override
  String get echoClearUpcoming => 'Limpar próximas';

  @override
  String get echoRemoveFromQueue => 'Remover da fila';

  @override
  String get echoDeletePlaylist => 'Excluir playlist';

  @override
  String get echoRenamePlaylist => 'Renomear playlist';

  @override
  String get echoAddFavorite => 'Adicionar aos favoritos';

  @override
  String get echoRemoveFavorite => 'Remover dos favoritos';

  @override
  String get echoLibraryIncognito =>
      'O modo anônimo está ativado: o histórico não é gravado e os salvamentos são descartados.';

  @override
  String get echoLibrarySaveFailed => 'Não foi possível salvar na biblioteca.';

  @override
  String get echoRemoveFromPlaylist => 'Remover da playlist';

  @override
  String get echoNowPlaying => 'Tocando agora';

  @override
  String get echoOpenPlayer => 'Abrir reprodutor';

  @override
  String get echoResolving => 'Carregando faixa…';

  @override
  String get echoPlaybackError => 'Não foi possível tocar esta faixa.';

  @override
  String get echoSeekBack => 'Voltar 10 segundos';

  @override
  String get echoSeekForward => 'Avançar 10 segundos';

  @override
  String get echoLyricsNotFound =>
      'Nenhuma letra sincronizada encontrada para esta faixa.';

  @override
  String get echoLyricsRateLimited =>
      'A busca de letras está limitada. Tente novamente mais tarde.';

  @override
  String get echoLyricsUnavailable => 'Letras indisponíveis no momento.';

  @override
  String get echoLyricsKaraoke => 'Karaoke';

  @override
  String get echoVisualizer => 'Visualizador';

  @override
  String get echoSmartQueue => 'Fila inteligente';

  @override
  String get echoUpNext => 'A seguir';

  @override
  String get echoPreviouslyPlayed => 'Reproduzido antes';

  @override
  String get echoMoveUp => 'Mover para cima';

  @override
  String get echoMoveDown => 'Mover para baixo';

  @override
  String get echoCurrentTrack => 'Faixa atual';

  @override
  String echoQueuePosition(int current, int total) {
    return '$current de $total';
  }

  @override
  String get echoPrevious => 'Anterior';

  @override
  String get echoStop => 'Parar';

  @override
  String get statistics => 'Estatísticas';

  @override
  String get statisticsSubtitle => 'Seu Wrapped local';

  @override
  String statsSinceRecording(String date) {
    return 'Desde o início do registro $date';
  }

  @override
  String get statsLocalOnly =>
      'Salvo apenas neste dispositivo. Nada é enviado ou sincronizado.';

  @override
  String get statsPeriodMonth => 'Mês';

  @override
  String get statsPeriodYear => 'Ano';

  @override
  String get statsPeriodAll => 'Tudo';

  @override
  String get statsRecordedTime => 'Tempo registrado';

  @override
  String get statsEstimatedTime => 'Tempo estimado';

  @override
  String get statsUnknownDuration => 'Concluído, duração desconhecida';

  @override
  String statsEpisodesFinished(int count) {
    return 'Episódios concluídos: $count';
  }

  @override
  String statsChaptersFinished(int count) {
    return 'Capítulos concluídos: $count';
  }

  @override
  String statsPagesRead(int count) {
    return 'Páginas lidas: $count';
  }

  @override
  String statsCurrentStreak(int count) {
    return 'Sequência atual (dias): $count';
  }

  @override
  String statsLongestStreak(int count) {
    return 'Maior sequência (dias): $count';
  }

  @override
  String get statsTopGenre => 'Gênero principal';

  @override
  String statsGenreCoverage(int percent) {
    return 'Gênero conhecido em $percent% do tempo creditado';
  }

  @override
  String get statsTopFormat => 'Formato principal';

  @override
  String get statsTopTitle => 'Título principal';

  @override
  String get statsNoGenreData => 'Ainda desconhecido';

  @override
  String get statsEmpty =>
      'Nenhuma atividade registrada ainda. Assista ou leia algo e aparecerá aqui.';

  @override
  String get statsEmptyPeriod => 'Nenhuma atividade registrada neste período.';

  @override
  String get statsLegacyTitle => 'Histórico neste dispositivo';

  @override
  String statsLegacyBody(int watch, int read) {
    return 'Há $watch títulos assistidos e $read lidos no seu histórico, incluindo títulos de antes do início do registro. O tempo antigo não pode ser reconstruído, então não é somado aos números acima.';
  }

  @override
  String get statsDownloadsDeferred =>
      'Os downloads ainda não estão incluídos: pertencem a todo o dispositivo, não a um perfil.';

  @override
  String get statsShareWrapped => 'Compartilhar Wrapped';

  @override
  String get statsWrappedTitle => 'Meu Hutatsu Wrapped';

  @override
  String statsInvalidEntries(int count) {
    return '$count registros ilegíveis foram ignorados.';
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
      'O tempo registrado conta segundos de conteúdo: a reprodução até 2x conta por inteiro, a mais rápida conta no máximo o dobro do tempo real no total entre todos os títulos, e os saltos não contam. O tempo de mangá é estimado em 20 segundos por página, no máximo uma página creditada a cada dois segundos no total.';

  @override
  String get statsSharePeriodMonth => 'Período: este mês';

  @override
  String get statsSharePeriodYear => 'Período: este ano';

  @override
  String get statsSharePeriodAll => 'Período: todo o tempo registrado';

  @override
  String statsCurrentStreakAllTime(int count) {
    return 'Sequência atual, de todo o tempo (dias): $count';
  }

  @override
  String statsLongestStreakAllTime(int count) {
    return 'Maior sequência, de todo o tempo (dias): $count';
  }

  @override
  String get smartDownloads => 'Downloads inteligentes';

  @override
  String get smartDownloadsSubtitle =>
      'Mantenha automaticamente os próximos episódios ou capítulos dos seus títulos, apenas para este perfil.';

  @override
  String smartNextCount(int count) {
    return 'Manter os próximos $count';
  }

  @override
  String get smartWifiOnly => 'Somente Wi-Fi';

  @override
  String get smartWifiOnlySubtitle =>
      'Os downloads inteligentes só começam em rede ilimitada. Um download em andamento não é interrompido se a rede mudar.';

  @override
  String get smartStorageCap => 'Limite de armazenamento inteligente';

  @override
  String get smartNoCap => 'Sem limite';

  @override
  String smartCapGb(int gb) {
    return '$gb GB';
  }

  @override
  String smartPoolUsage(String used, String cap) {
    return 'Downloads inteligentes: $used de $cap (manuais não contam)';
  }

  @override
  String smartPoolUsageNoCap(String used) {
    return 'Downloads inteligentes: $used (manuais não contam)';
  }

  @override
  String get smartDeleteFinished => 'Excluir após terminar';

  @override
  String get smartDeleteFinishedSubtitle =>
      'Remove downloads inteligentes ao terminá-los. Fixados e manuais nunca são removidos automaticamente.';

  @override
  String get smartWaitingWifi => 'Aguardando Wi-Fi';

  @override
  String get smartStorageFull =>
      'Armazenamento inteligente cheio — exclua manualmente ou aumente o limite. Downloads manuais continuam funcionando.';

  @override
  String get smartUnknownSize =>
      'Alguns downloads inteligentes têm tamanho desconhecido (pasta personalizada); novos ficam pausados até saber os tamanhos. Exclua o download de tamanho desconhecido para liberar.';

  @override
  String get smartBudget => 'Orçamento de armazenamento';

  @override
  String smartBudgetUsage(String used, String budget, String remaining) {
    return 'Todos os downloads: $used de $budget ($remaining livres, manuais também contam)';
  }

  @override
  String smartBudgetUsageNoLimit(String used) {
    return 'Todos os downloads: $used (manuais também contam)';
  }

  @override
  String smartBudgetUnknown(int count) {
    return '$count de tamanho desconhecido';
  }

  @override
  String get smartBudgetExceeded =>
      'Orçamento atingido — downloads inteligentes pausados. Apague algo você mesmo ou aumente o orçamento; nada é apagado automaticamente. Manuais continuam funcionando.';

  @override
  String get smartBudgetUnknownSize =>
      'Alguns downloads têm tamanho desconhecido; os inteligentes pausam até saber os tamanhos ou desativar o orçamento. Manuais continuam funcionando. Exclua o download de tamanho desconhecido para liberar.';

  @override
  String get smartCapCorrupt =>
      'Não foi possível ler o limite de armazenamento inteligente salvo, então os downloads inteligentes estão pausados. Use os botões − / + para definir um novo limite ou desativá-lo. Manuais continuam funcionando.';

  @override
  String get smartBudgetCorrupt =>
      'Não foi possível ler o orçamento de downloads salvo, então os inteligentes estão pausados. Use os botões − / + para definir um novo orçamento ou desativá-lo. Downloads manuais continuam funcionando.';

  @override
  String get smartLimitsNote =>
      'Funciona com o app aberto. Capítulos baixam um de cada vez em primeiro plano. Torrent e DASH seguem os mesmos limites dos downloads manuais.';

  @override
  String get smartPin => 'Fixar (manter)';

  @override
  String get smartUnpin => 'Desafixar';

  @override
  String get transferTitle => 'Mover para outro dispositivo';

  @override
  String get transferSubtitle =>
      'Biblioteca, histórico e perfil pelo Wi-Fi de casa';

  @override
  String get transferReceiveHere => 'Receber neste dispositivo';

  @override
  String get transferSendFromHere => 'Enviar deste dispositivo';

  @override
  String get transferSendToDevice =>
      'Enviar para um dispositivo que mostra um QR';

  @override
  String get transferReceiveFromDevice =>
      'Receber de um dispositivo que mostra um QR';

  @override
  String get transferChooseProfile => 'Perfil para enviar';

  @override
  String get transferSourcesNote =>
      'Extensões e fontes não são movidas. Instale-as de novo no dispositivo novo. Logins e tokens nunca são movidos.';

  @override
  String get transferIncognitoNote =>
      'O modo anônimo está ligado. Seu histórico existente ainda será enviado se continuar.';

  @override
  String get transferScanQr => 'Escanear código QR';

  @override
  String get transferShowQrHint =>
      'No outro dispositivo, abra Mover para outro dispositivo e escaneie este código.';

  @override
  String transferExpiresIn(int seconds) {
    return 'O código expira em $seconds segundos';
  }

  @override
  String get transferWaiting => 'Aguardando o outro dispositivo…';

  @override
  String get transferSasTitle => 'Confira o código';

  @override
  String transferSasBody(String peer) {
    return 'Os dois dispositivos devem mostrar o mesmo código. Conectado a $peer.';
  }

  @override
  String get transferSasMatch => 'Os códigos coincidem';

  @override
  String get transferSasReject => 'Os códigos não coincidem';

  @override
  String get transferPreviewTitle => 'Revisar antes de mover';

  @override
  String transferPreviewNew(int count) {
    return '$count itens novos';
  }

  @override
  String transferPreviewUpdated(int count) {
    return '$count atualizados por histórico mais recente';
  }

  @override
  String transferPreviewExisting(int count) {
    return '$count já estão aqui';
  }

  @override
  String transferPreviewConflicts(int count) {
    return '$count conflitos mantidos como estão aqui';
  }

  @override
  String transferPreviewRejected(int count) {
    return '$count itens recusados';
  }

  @override
  String transferPreviewSettings(int count) {
    return '$count configurações diferem';
  }

  @override
  String get transferApplySettings =>
      'Aplicar também as configurações diferentes';

  @override
  String get transferTargetProfile => 'Colocar itens no perfil';

  @override
  String transferCreateProfile(String name) {
    return 'Criar perfil $name';
  }

  @override
  String get transferProfileNoPin =>
      'Um perfil movido chega sem PIN. Bloqueie de novo neste dispositivo se quiser.';

  @override
  String get transferCommit => 'Mover itens para cá';

  @override
  String get transferCancel => 'Cancelar';

  @override
  String transferWorking(int done, int total) {
    return 'Movendo… $done/$total';
  }

  @override
  String get transferDone =>
      'Pronto. Os itens foram combinados; nada foi apagado aqui.';

  @override
  String get transferDoneAlready =>
      'Já movido antes. Nada foi aplicado duas vezes.';

  @override
  String get transferFailed => 'A transferência falhou. Nada mudou.';

  @override
  String get transferErrorExpired =>
      'Este código de transferência expirou ou já foi usado. Crie um novo código QR.';

  @override
  String get transferErrorRefused =>
      'A transferência foi recusada. Nada mudou.';

  @override
  String get transferErrorTimeout =>
      'A transferência excedeu o tempo. Nada mudou.';

  @override
  String get transferErrorBadQr =>
      'Esse código QR não corresponde. Crie um novo código QR.';

  @override
  String get transferErrorUpdate =>
      'Atualize o Hutatsu nos dois dispositivos para mover dados.';

  @override
  String get transferErrorTooLarge =>
      'Esta biblioteca é grande demais para mover de uma vez.';

  @override
  String get transferErrorDisconnected =>
      'O outro dispositivo desconectou. Nada mudou.';

  @override
  String get transferErrorNoNetwork =>
      'Conecte este dispositivo ao Wi-Fi primeiro.';

  @override
  String get transferNothing => 'Nada novo para mover.';

  @override
  String transferDirectionSend(String peer) {
    return 'Enviando para $peer';
  }

  @override
  String transferDirectionReceive(String peer) {
    return 'Recebendo de $peer';
  }

  @override
  String get transferCommitting =>
      'A guardar neste dispositivo… Este passo não pode ser cancelado.';

  @override
  String get transferErrorAdoptFailed =>
      'Os itens foram guardados, mas o perfil não pôde ser adicionado. Reinicie a app e verifique os seus perfis.';

  @override
  String get transferGuestBucketNote =>
      'Sessão não iniciada: os itens vão para os dados de convidado neste dispositivo e nenhum perfil de conta é criado.';

  @override
  String transferPreviewAdultRejected(int count) {
    return '$count itens para adultos recusados para um perfil Crianças';
  }

  @override
  String transferPreviewSenderKids(String value) {
    return 'O perfil remetente é Infantil: $value';
  }

  @override
  String transferPreviewTargetKids(String value) {
    return 'O perfil de destino é Infantil: $value';
  }

  @override
  String get transferErrorPreviewStale =>
      'Os dados neste dispositivo mudaram durante a revisão. Nada foi alterado; inicie a transferência novamente.';

  @override
  String get transferPairNote =>
      'Um dispositivo mostra o código QR e o outro lê-o com a câmara do telemóvel. TV para TV e computador não são suportados.';

  @override
  String get smartCollections => 'Coleções inteligentes';

  @override
  String get newSmartCollection => 'Nova coleção inteligente';

  @override
  String get editSmartCollection => 'Editar coleção inteligente';

  @override
  String get smartCollectionNameHint => 'ex. Ação não assistida';

  @override
  String get smartLocalOnlyNote =>
      'As coleções inteligentes vivem neste dispositivo apenas para este perfil. Não sincronizam com a sua conta.';

  @override
  String get smartMatchAll => 'Corresponder a todas as regras';

  @override
  String get smartMatchAny => 'Corresponder a qualquer regra';

  @override
  String get smartAddRule => 'Adicionar regra';

  @override
  String get smartNoRules =>
      'Ainda sem regras. Uma coleção sem regras não corresponde a nada — adicione uma regra.';

  @override
  String get smartRuleGenre => 'Género';

  @override
  String get smartRuleWatchStatus => 'Meu status';

  @override
  String get smartRulePublicationStatus => 'Status de publicação';

  @override
  String get smartRuleCatalogueScore => 'Pontuação do catálogo (0-100)';

  @override
  String get smartRuleUserScore => 'Minha pontuação';

  @override
  String get smartRuleYear => 'Ano de lançamento';

  @override
  String get smartRuleSource => 'Fonte';

  @override
  String get smartRuleSavedFrom => 'Salvo de';

  @override
  String get smartRuleMediaType => 'Tipo';

  @override
  String get smartRuleUnwatched => 'Ainda não iniciado';

  @override
  String get smartRuleStaleDays => 'Intocado por dias';

  @override
  String smartStaleSummary(int days) {
    return 'Intocado há pelo menos $days dias';
  }

  @override
  String get smartGenreAnyNote =>
      'Um título corresponde se tiver qualquer um dos géneros escolhidos.';

  @override
  String get smartYearUnknownNote =>
      'Títulos salvos com ano de lançamento conhecido podem ser julgados; os antigos sem ano contam como desconhecidos até você abrir os detalhes de novo. Títulos salvos antes, ou sem ano de lançamento da fonte, não podem ser julgados por uma regra de ano. Títulos salvos agora carregam o ano quando a fonte o informa.';

  @override
  String get smartPreviewTitle => 'Pré-visualização';

  @override
  String smartPreviewMatched(int count) {
    return '$count títulos correspondem';
  }

  @override
  String smartPreviewUnknown(int count) {
    return '$count títulos não puderam ser julgados (dados em falta)';
  }

  @override
  String smartPreviewGated(int count) {
    return '$count títulos adultos ocultados por este perfil';
  }

  @override
  String get smartPreviewEmpty =>
      'Ainda nenhum título corresponde a estas regras.';

  @override
  String get smartPreviewAllUnknown =>
      'Nada correspondeu e alguns títulos não puderam ser julgados por falta de dados.';

  @override
  String get smartDeleteCollection => 'Excluir coleção inteligente';

  @override
  String smartDeleteConfirm(String name) {
    return 'Excluir $name? Seus títulos ficam; só este conjunto de regras sai.';
  }

  @override
  String get smartSaveFailed =>
      'Não foi possível salvar. O nome pode estar em uso ou um limite foi atingido.';

  @override
  String smartRuleLimit(int count) {
    return 'No máximo $count regras por coleção.';
  }

  @override
  String get smartMin => 'Mín';

  @override
  String get smartMax => 'Máx';

  @override
  String get smartDays => 'Dias';

  @override
  String get smartInvalidRange =>
      'Introduza um intervalo válido (mín não acima de máx).';

  @override
  String get smartPickValues => 'Escolher valores';

  @override
  String get smartCustomValueHint => 'Adicione seu próprio valor';

  @override
  String get smartRemoveRule => 'Remover regra';

  @override
  String smartMoreTitles(int count) {
    return 'e mais $count';
  }

  @override
  String get smartPubOngoing => 'Em andamento';

  @override
  String get smartPubCompleted => 'Concluído';

  @override
  String get smartPubHiatus => 'Hiato';

  @override
  String get smartPubCancelled => 'Cancelado';

  @override
  String get smartPubUnknown => 'Desconhecido';

  @override
  String get smartTypeManga => 'Mangá';

  @override
  String get smartTypeNovel => 'Novela';

  @override
  String get smartUnreadableNote =>
      'Não foi possível ler as coleções inteligentes deste dispositivo (podem vir de uma versão mais nova). Elas são mantidas intactas; criar ou editar está pausado.';

  @override
  String get smartCorruptNote =>
      'Algumas coleções inteligentes neste dispositivo não puderam ser lidas e são mantidas intactas. As exibidas continuam funcionando; criar ou editar não está pausado.';

  @override
  String smartOrderTruncated(int count) {
    return '$count títulos correspondentes não puderam ser incluídos na ordem lembrada (limite atingido ou id inutilizável).';
  }

  @override
  String get becauseYou => 'Porque você…';

  @override
  String becauseYouFinished(String title, String genres) {
    return 'Porque você terminou $title · $genres';
  }

  @override
  String becauseYouWatching(String title, String genres) {
    return 'Porque você está assistindo $title · $genres';
  }

  @override
  String becauseYouReading(String title, String genres) {
    return 'Porque você está lendo $title · $genres';
  }

  @override
  String get becauseYouToggleSubtitle =>
      'Escolhas pessoais de gêneros que você terminou, acompanha ou abandonou, calculadas neste dispositivo.';

  @override
  String get liveActivityDownloading => 'Baixando';

  @override
  String get liveActivityNowPlaying => 'Reproduzindo';

  @override
  String get liveActivityPaused => 'Pausado';

  @override
  String get liveActivityQueued => 'Aguardando download';

  @override
  String liveActivityDownloadsCount(int count) {
    return '$count downloads';
  }

  @override
  String get liveActivityShowTitles => 'Mostrar títulos na Live Activity';

  @override
  String get liveActivityShowTitlesBody =>
      'Permite títulos comprovadamente seguros na tela bloqueada e Dynamic Island do iOS. Downloads e títulos sensíveis sempre ficam genéricos.';

  @override
  String get liveActivityFinalizing => 'Processando…';

  @override
  String get liveActivityStale => 'Abra o Hutatsu para atualizar';

  @override
  String get liveActivityReconnect => 'Abra o Hutatsu para reconectar';

  @override
  String get liveActivityTvRemote => 'Controle da TV';

  @override
  String get siriSpotlightTitle => 'Siri e Spotlight';

  @override
  String get siriSpotlightBody =>
      'Permita que a Siri e os Atalhos continuem a assistir ou pesquisem títulos e indexe sua biblioteca no Spotlight. Títulos adultos, títulos não verificados para crianças e o modo anônimo nunca são indexados.';

  @override
  String get spotlightInLibrary => 'Na sua biblioteca do Hutatsu';

  @override
  String get siriNothingToContinue => 'Nada para continuar ainda';

  @override
  String get bgTasksTitle => 'Verificações e downloads em segundo plano';

  @override
  String get bgTasksBody =>
      'Permita que o iOS acorde o Hutatsu para verificar novos episódios e continuar os downloads inteligentes. O iOS decide se e quando isso é executado — o horário nunca é garantido, e nunca é executado para perfis Kids ou anônimo.';

  @override
  String get bgWifiOnlyTitle => 'Downloads em segundo plano só no Wi-Fi';

  @override
  String get bgWifiOnlyBody =>
      'Continuar downloads em segundo plano apenas no Wi-Fi e pausá-los com bateria fraca ou Modo de Pouca Energia.';

  @override
  String get widgetShowTitles => 'Mostrar títulos no widget';

  @override
  String get widgetShowTitlesBody =>
      'Permite que o widget de continuar assistindo mostre o título e a capa. Perfis infantis e títulos sensíveis são sempre genéricos; o modo anônimo o limpa.';

  @override
  String get widgetAddTitle => 'Adicionar widget Continuar';

  @override
  String get widgetAddBody =>
      'Peça ao launcher para fixar o widget de continuar a ver. Alguns launchers não suportam isto; perfis Kids e o modo anónimo não podem adicioná-lo.';

  @override
  String get widgetAddUnsupported =>
      'Este launcher não pode adicionar o widget. Prima longamente o ecrã inicial e adicione-o a partir da lista de widgets.';

  @override
  String get widgetStatusChecking => 'A verificar widgets instalados…';

  @override
  String get widgetStatusUnknown => 'Widgets instalados: desconhecido';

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
      'Iniciador solicitado — confirme lá para adicionar o widget. Ainda não está instalado.';

  @override
  String get shareExtensionTitle => 'Compartilhar com o Hutatsu';

  @override
  String get shareExtensionBody =>
      'Permite que a folha de compartilhamento envie links e texto ao Hutatsu para buscar ou salvar. Perfis infantis não recebem nada; o modo anônimo pode buscar, mas nunca salvar.';

  @override
  String get savedLinksTitle => 'Links salvos';

  @override
  String get savedLinksEmpty =>
      'Ainda não há links salvos. Compartilhe um link com o Hutatsu de outro app e escolha Salvar.';

  @override
  String get savedLinkSaved => 'Link salvo';

  @override
  String get widgetOpenToContinue => 'Abra o Hutatsu para continuar';

  @override
  String get widgetEpisode => 'Episódio';

  @override
  String widgetEpisodeNumber(String number) {
    return 'Episódio $number';
  }

  @override
  String widgetMinutesLeft(int minutes) {
    return '$minutes min restantes';
  }

  @override
  String get widgetUnderMinuteLeft => 'Menos de um minuto restante';

  @override
  String get analyticsTitle => 'Análise de uso';

  @override
  String get analyticsBody =>
      'Nomes de tela mais dados de app/dispositivo/sessão do Firebase; para todo o dispositivo, desligada para convidados, Kids e anônimo';

  @override
  String get analyticsDisclosure =>
      'Quando está ligada e você está conectado com um perfil não Kids, o Hutatsu envia ao Google Firebase os nomes das telas do app (por exemplo, /settings) mais dados automáticos de app, dispositivo e sessão do Firebase. Também envia etapas do funil da página de detalhes (ver/reproduzir/baixar/favorito, resultado, categoria de conteúdo, telefone/TV, destaque/episódio/página de detalhes) apenas como rótulos fixos; os mesmos rótulos podem aparecer como breadcrumbs em relatórios de falhas. Títulos, pesquisas, nomes ou IDs de conta e IDs de perfil não são enviados. Convidados, perfis Kids e modo anônimo permanecem sempre desligados. Desligar interrompe a coleta posterior e limpa os dados do Analytics na fila neste dispositivo; dados já enviados ao Google não podem ser recolhidos pelo app. Ativar a recusa de relatórios de falhas também interrompe estas etapas do funil e os breadcrumbs, e desligar este interruptor também interrompe os breadcrumbs do funil nos relatórios de falhas. Este interruptor controla o Analytics e o monitoramento de desempenho, não relatórios de falhas ou notificações.';

  @override
  String get appCheckTitle =>
      'Verificação de integridade do app (modo de monitoramento)';

  @override
  String get appCheckBody =>
      'O Firebase App Check verifica se este é um app Hutatsu genuíno; apenas monitora, nunca bloqueia recursos';

  @override
  String get appCheckDisclosure =>
      'Quando você está conectado com um perfil que não é Kids e o modo anônimo está desligado, o Hutatsu pede ao Google Firebase App Check para verificar se as solicitações vêm de uma cópia genuína e não modificada do app (Play Integrity no Android, App Attest/DeviceCheck no iOS). É apenas um modo de monitoramento: nada é bloqueado e, se a verificação falhar, o app continua funcionando normalmente. Nenhum título, pesquisa ou ID de conta ou perfil é enviado. Convidados, perfis Kids e o modo anônimo nunca o iniciam; se você mudar para um deles depois que ele começar, o Hutatsu para de solicitar novos tokens até você voltar ou reiniciar o app. Na Apple TV, ele não está disponível e permanece desligado.';

  @override
  String get performanceTitle => 'Monitoramento de desempenho';

  @override
  String get performanceBody =>
      'Traços de tempo estáticos de inicialização e renderização de tela; mesmo interruptor do Analytics, desativado para convidados, Kids e anônimo';

  @override
  String get performanceDisclosure =>
      'Quando você entra com um perfil não Kids, o modo anônimo está desativado e o interruptor do Analytics acima está ativado, o Hutatsu envia ao Google Firebase Performance Monitoring traços de tempo apenas com nomes estáticos (inicialização do app e renderização de tela) mais os dados automáticos de desempenho do app e do dispositivo do Firebase. O monitoramento automático de solicitações de rede está desativado, e títulos, pesquisas, URLs, IDs de conta ou perfil e atributos personalizados não são enviados. Convidados, perfis Kids, modo anônimo e desligar o interruptor do Analytics o mantêm sempre desativado; mudar para um deles interrompe a coleta e descarta traços em andamento, mas dados já enviados ao Google não podem ser recolhidos pelo app. No Apple TV, ele não está disponível e permanece desativado.';

  @override
  String get sourceTransparencyTitle => 'Fontes e qualidade';

  @override
  String get sourceTransparencyBody =>
      'O que cada fonte informa para este episódio. Desconhecido significa ainda não verificado, não ausente.';

  @override
  String get checkSources => 'Verificar fontes';

  @override
  String get checkingSources => 'Verificando fontes…';

  @override
  String get sourceAvailable => 'Disponível';

  @override
  String get sourceUnavailable => 'Indisponível';

  @override
  String get sourceHealthUnknown => 'Ainda não verificado';

  @override
  String get sourceResponding => 'Respondendo';

  @override
  String get sourceRespondingSlowly => 'Respondendo devagar';

  @override
  String get sourceSkipped => 'Ignorado por agora';

  @override
  String get sourceRateLimited => 'Limite de taxa — tente mais tarde';

  @override
  String get sourceQualityUnknown => 'Qualidade desconhecida';

  @override
  String sourceQualityList(String qualities) {
    return 'Qualidade: $qualities';
  }

  @override
  String get sourceSubtitlesUnknown => 'Legendas desconhecidas';

  @override
  String get sourceSubtitlesNone => 'Nenhuma legenda informada';

  @override
  String sourceSubtitlesList(String languages) {
    return 'Legendas: $languages';
  }

  @override
  String get lastSuccessfulSource => 'Última fonte bem-sucedida';

  @override
  String lastSuccessfulSourceValue(String name, String time) {
    return '$name · $time';
  }

  @override
  String lastSuccessfulSourceQuality(String name, String quality, String time) {
    return '$name · $quality · $time';
  }

  @override
  String get sourceTransparencyEmpty => 'Nenhuma fonte para mostrar ainda';

  @override
  String sourceTransparencyRetryAt(String time) {
    return 'Tente novamente após $time';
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
    return 'Verificado $time';
  }

  @override
  String get detailHandoffOffer =>
      'Continue de onde parou no outro dispositivo';

  @override
  String get detailHandoffFromTv => 'Da sua TV';

  @override
  String get detailHandoffFromPhone => 'Do seu celular';

  @override
  String get detailHandoffOpen => 'Abrir';

  @override
  String get detailHandoffConflict =>
      'Os dois dispositivos salvaram pontos diferentes. Qual deve valer?';

  @override
  String get detailHandoffKeepMine => 'Usar este dispositivo';

  @override
  String get detailHandoffKeepOther => 'Usar o outro dispositivo';

  @override
  String get webtoonPageGap => 'Espaço entre páginas webtoon';

  @override
  String get findInChapter => 'Pesquisar no capítulo';

  @override
  String get findInChapterHint => 'Pesquisar neste capítulo…';

  @override
  String get findInChapterNoResults => 'Sem resultados neste capítulo';

  @override
  String findInChapterResults(int count) {
    return '$count resultados';
  }

  @override
  String get plugins => 'Plugins';

  @override
  String get pluginsSubtitle => 'Instale e gerencie plugins para este perfil';

  @override
  String get pluginNotRunningYet =>
      'Plugins instalados ainda não são executados. A execução chegará em uma atualização posterior; instalar apenas registra e verifica o plugin.';

  @override
  String get pluginInstalledEmpty => 'Nenhum plugin instalado ainda.';

  @override
  String get pluginOfficialRepo => 'Repositório oficial do Hutatsu';

  @override
  String get pluginOfficialRepoSubtitle => 'Plugins publicados pelo Hutatsu';

  @override
  String get pluginAddFromIndex => 'Adicionar de um índice';

  @override
  String get pluginSideload => 'Instalar manualmente';

  @override
  String get pluginIndexUrlLabel => 'URL do índice (https)';

  @override
  String get pluginFetchIndex => 'Buscar índice';

  @override
  String get pluginChooseFromIndex => 'Escolha um plugin';

  @override
  String get pluginManifestPasteLabel => 'Cole o manifesto do plugin (JSON)';

  @override
  String get pluginExpectedHashLabel => 'Hash SHA-256 esperado';

  @override
  String get pluginSideloadWarning =>
      'Instalações manuais vêm de fora de qualquer índice. Continue apenas se confiar na fonte e o hash corresponder ao do editor.';

  @override
  String get pluginSideloadAck => 'Entendo o risco da instalação manual';

  @override
  String get pluginConsentTitle => 'Permissões do plugin';

  @override
  String get pluginConsentBody =>
      'Este plugin pede as permissões abaixo. Permissões sensíveis precisam da sua aprovação explícita, uma a uma.';

  @override
  String get pluginSensitive => 'Sensível';

  @override
  String get pluginUpdateConsentAck =>
      'Entendo que esta atualização altera o plugin e suas permissões, e ele será desativado para todos os perfis.';

  @override
  String get pluginEnableForProfile => 'Ativado para este perfil';

  @override
  String get pluginDisabled => 'Desativado';

  @override
  String get pluginUninstallTitle => 'Desinstalar o plugin?';

  @override
  String get pluginUninstallBody =>
      'O plugin, seu artefato verificado e seus interruptores por perfil serão removidos.';

  @override
  String get pluginProvenanceOfficial => 'Índice oficial';

  @override
  String get pluginProvenanceCommunity => 'Índice da comunidade';

  @override
  String get pluginProvenanceSideload => 'Instalação manual';

  @override
  String get pluginKindExtension => 'Extensão';

  @override
  String get pluginKindPlayer => 'Reprodutor';

  @override
  String get pluginKindReader => 'Leitor';

  @override
  String get pluginKindMetadata => 'Metadados';

  @override
  String get pluginKindSync => 'Sincronização';

  @override
  String get pluginCapCatalogProvide => 'Fornecer catálogo';

  @override
  String get pluginCapSearchProvide => 'Fornecer pesquisa';

  @override
  String get pluginCapMediaResolve => 'Resolver URLs de mídia';

  @override
  String get pluginCapPlaybackProvide => 'Fornecer reprodução';

  @override
  String get pluginCapSubtitleProvide => 'Fornecer legendas';

  @override
  String get pluginCapChapterProvide => 'Fornecer capítulos';

  @override
  String get pluginCapPageProvide => 'Fornecer páginas';

  @override
  String get pluginCapTtsProvide => 'Fornecer texto para fala';

  @override
  String get pluginCapDictionaryProvide => 'Fornecer dicionário';

  @override
  String get pluginCapReadingModeProvide => 'Fornecer modos de leitura';

  @override
  String get pluginCapMetadataProvide => 'Fornecer metadados';

  @override
  String get pluginCapSyncRead => 'Ler dados de sincronização';

  @override
  String get pluginCapSyncWrite => 'Escrever dados de sincronização';

  @override
  String get pluginCapTrackerSyncProvide => 'Sincronizar com rastreadores';

  @override
  String get pluginCapBackupProvide => 'Fornecer backup';

  @override
  String get pluginCapNetworkFetch => 'Buscar dados da rede';

  @override
  String get pluginCapOwnStorage => 'Usar seu próprio armazenamento';

  @override
  String get pluginCapDownloadWrite => 'Escrever downloads';

  @override
  String get pluginCapNotificationShow => 'Mostrar notificações';

  @override
  String get pluginKidsBlocked =>
      'Plugins não estão disponíveis para perfis infantis.';

  @override
  String get pluginIncognitoBlocked =>
      'Plugins não podem ser instalados ou ativados no modo anônimo.';

  @override
  String get pluginIdentityBlocked =>
      'Seu perfil ainda não foi carregado, então os plugins estão indisponíveis.';

  @override
  String get pluginAdultToggleNeeded =>
      'Este plugin é para adultos. Ative primeiro os interruptores 18+ em Privacidade.';

  @override
  String get pluginHashMismatch =>
      'O arquivo baixado não corresponde ao seu hash SHA-256, então nada foi instalado.';

  @override
  String get pluginFetchFailed =>
      'Não foi possível alcançar a fonte do plugin. Nada foi alterado.';

  @override
  String get pluginIndexInvalid =>
      'Esse índice não é um índice de plugins válido. Nada foi instalado.';

  @override
  String get pluginManifestInvalid =>
      'Esse manifesto não é válido. Nada foi instalado.';

  @override
  String get pluginAlreadyInstalled => 'Este plugin já está instalado.';

  @override
  String get pluginNotInstalled => 'Este plugin não está instalado.';

  @override
  String get pluginTooMany =>
      'Muitos plugins estão instalados. Desinstale um primeiro.';

  @override
  String get pluginInstalledBadge => 'Instalado';

  @override
  String get pluginUpdateBadge => 'Atualização disponível';

  @override
  String get pluginDetailManifestHash => 'SHA-256 do manifesto';

  @override
  String get pluginDetailArtifactHash => 'SHA-256 do artefato';

  @override
  String get pluginDetailEntryHash => 'SHA-256 de entrada (fixado)';

  @override
  String get pluginDetailIndexSource => 'Fonte do índice';

  @override
  String get pluginDetailAuthor => 'Autor';

  @override
  String get pluginUnknownAuthor => 'Desconhecido';

  @override
  String get pluginNsfwBadge => '18+';

  @override
  String get pluginStoreCorrupt =>
      'Alguns registros de plugins salvos estão danificados. Instalar, atualizar e ativar estão pausados, mas desativar e desinstalar continuam funcionando.';

  @override
  String get pluginNoChange => 'Este plugin já está atualizado.';

  @override
  String get pluginConsentNeeded =>
      'Aprove cada permissão sensível para continuar.';

  @override
  String get pluginGateRejected =>
      'Este plugin foi recusado pelas verificações de segurança. Nada foi alterado.';

  @override
  String get pluginVersionTooOld =>
      'Este plugin precisa de uma versão mais nova do Hutatsu.';

  @override
  String get pluginUrlRejected =>
      'Esse endereço não é um endereço https público permitido.';

  @override
  String get pluginSideloadHashNeeded =>
      'A instalação manual precisa do hash SHA-256 exato do editor.';

  @override
  String get pluginWorking => 'Trabalhando…';

  @override
  String get pluginDetailVersion => 'Versão';

  @override
  String get pluginDetailKind => 'Tipo';

  @override
  String get pluginDetailSource => 'Fonte';

  @override
  String get pluginDisableAction => 'Desativar';

  @override
  String get pluginDetailArtifactHost => 'Host do artefato';

  @override
  String get pluginDetailEntryHost => 'Host de entrada';

  @override
  String get pluginDetailHomepage => 'Página inicial';

  @override
  String get pluginDetailArtifactPath => 'Caminho do artefato';

  @override
  String get pluginDetailEntryPath => 'Caminho de entrada';

  @override
  String get trailer => 'Trailer';

  @override
  String get gallery => 'Galeria';

  @override
  String get posterArtwork => 'Pôster';

  @override
  String get backdropArtwork => 'Imagem de fundo';

  @override
  String get personalNotesTitle => 'Suas notas e avaliação';

  @override
  String get personalLocalOnly =>
      'Apenas neste dispositivo, apenas para este perfil. Nunca sincronizado nem enviado para lugar nenhum.';

  @override
  String get personalRating => 'Sua avaliação';

  @override
  String get personalNotRated => 'Ainda não avaliado';

  @override
  String get personalNote => 'Nota';

  @override
  String get personalNoteEmpty =>
      'Ainda sem nota. Adicione o que você quer lembrar sobre este título.';

  @override
  String get personalTags => 'Suas tags';

  @override
  String get personalTagsHint => 'Separadas por vírgulas, ex. favorito, rever';

  @override
  String get personalEpisodeNotes => 'Notas de episódios';

  @override
  String get personalChapterNotes => 'Notas de capítulos';

  @override
  String get personalEdit => 'Editar notas e avaliação';

  @override
  String get personalDeleteConfirm =>
      'Excluir sua avaliação, notas e tags deste título? Isso remove apenas deste perfil neste dispositivo.';

  @override
  String get statsPersonalTitle =>
      'Suas avaliações e notas (todo o período, este perfil)';

  @override
  String statsPersonalRated(int count) {
    return 'Títulos que você avaliou: $count';
  }

  @override
  String statsPersonalAverage(String value) {
    return 'Sua avaliação média: $value / 10';
  }

  @override
  String statsPersonalNotes(int count) {
    return 'Notas que você escreveu: $count';
  }

  @override
  String get detailWatched => 'Assistido';

  @override
  String get detailNotWatched => 'Não assistido';

  @override
  String get detailRead => 'Lido';

  @override
  String get detailNotRead => 'Não lido';

  @override
  String get detailMute => 'Silenciar';

  @override
  String get detailUnmute => 'Ativar som';

  @override
  String get detailPlayTrailer => 'Reproduzir trailer';

  @override
  String get detailPauseTrailer => 'Pausar trailer';

  @override
  String get detailTrailerFullscreen => 'Abrir trailer em tela cheia';

  @override
  String detailRating(String value) {
    return 'Avaliação $value';
  }

  @override
  String get detailRatingUnknown => 'Avaliação desconhecida';

  @override
  String get detailYearUnknown => 'Ano desconhecido';

  @override
  String get detailGenreUnknown => 'Género desconhecido';

  @override
  String detailRatingValue(String value) {
    return 'Avaliação $value';
  }

  @override
  String detailYearValue(String value) {
    return 'Ano $value';
  }

  @override
  String detailGenresValue(String value) {
    return 'Géneros $value';
  }

  @override
  String get detailKidsBlockedTitle => 'Não disponível para perfis Kids';

  @override
  String get detailKidsBlockedBody =>
      'Este título está marcado para adultos, por isso fica oculto num perfil Kids.';

  @override
  String get unwatchedOnly => 'Apenas não assistidos';

  @override
  String get unreadOnly => 'Apenas não lidos';

  @override
  String get sortAscending => 'Ordem crescente';

  @override
  String get sortDescending => 'Ordem decrescente';

  @override
  String get previousSeason => 'Temporada anterior';

  @override
  String get nextSeason => 'Próxima temporada';

  @override
  String get markAllWatched => 'Marcar tudo como assistido';

  @override
  String get markAllRead => 'Marcar tudo como lido';

  @override
  String markAllWatchedQuestion(int count) {
    return 'Marcar $count episódios como assistidos?';
  }

  @override
  String markAllReadQuestion(int count) {
    return 'Marcar $count capítulos como lidos?';
  }

  @override
  String bulkMarkSeasonWarning(int season) {
    return 'Isto marca todos os episódios disponíveis da temporada $season que ainda não foram assistidos. Você pode desfazer pelo menu depois, mas o progresso do tracker, se sincronizado, não será desfeito.';
  }

  @override
  String get bulkMarkListWarning =>
      'Isto marca todos os itens disponíveis desta lista que ainda não foram concluídos. Você pode desfazer pelo menu depois, mas o progresso do tracker, se sincronizado, não será desfeito.';

  @override
  String get undoBulkMark => 'Desfazer marcação em massa';

  @override
  String get bulkMarkUndone => 'Marcação em massa desfeita';

  @override
  String get undoBulkMarkUnavailable =>
      'Desfazer não está mais disponível para essa marcação';

  @override
  String get allEpisodesWatched => 'Todos os episódios assistidos';

  @override
  String get allChaptersRead => 'Todos os capítulos lidos';

  @override
  String get remoteConfigTitle => 'Configuração remota';

  @override
  String get remoteConfigDisclosure =>
      'O Hutatsu pode baixar sinalizadores de recursos e interruptores de emergência não pessoais (por exemplo, um interruptor de manutenção) do Firebase Remote Config. Nenhum dado de conta, perfil, título ou pesquisa é enviado, e nada é direcionado pessoalmente a você. O download só acontece para um perfil adulto conectado com o modo anônimo desligado; convidado, Crianças e anônimo nunca baixam. O Firebase recebe a instalação do app e os detalhes básicos do dispositivo necessários para fornecer a configuração. Desligue para parar os downloads neste dispositivo — o app usará valores locais seguros. Ligar de novo exige um perfil adulto conectado. Este interruptor controla apenas o Remote Config, não relatórios de falhas nem notificações.';

  @override
  String get remoteConfigStatusActive => 'Ativo — verificado para este perfil';

  @override
  String get remoteConfigStatusClosed =>
      'Desligado agora — valores locais em uso';

  @override
  String get remoteConfigStatusFetching => 'Verificando atualizações…';

  @override
  String get remoteConfigStatusFailed =>
      'Não foi possível baixar — valores locais em uso';

  @override
  String get remoteConfigStatusUnsupported =>
      'Não disponível neste dispositivo';

  @override
  String get crashReportsTitle => 'Relatórios de falhas';

  @override
  String get crashReportsDisclosure =>
      'Se o Hutatsu travar ou tiver um erro grave, um relatório é enviado ao Google Firebase Crashlytics apenas com o tipo de erro, stack trace, versão do app, modelo do dispositivo e sistema, e contexto estático como o nome da tela atual e o modo de conteúdo. Títulos, pesquisas, URLs e IDs de conta ou perfil não são enviados. O envio só acontece para um perfil adulto conectado com o modo anônimo desligado; convidado, Crianças e anônimo nunca enviam. Desligue para parar os relatórios neste dispositivo e excluir os não enviados; os já enviados não podem ser retirados. Religar precisa de um perfil adulto conectado. Este interruptor controla apenas relatórios de falhas.';

  @override
  String get crashReportsStatusActive => 'Ativo — relatando para este perfil';

  @override
  String get crashReportsStatusClosed => 'Desligado agora — nada é relatado';

  @override
  String get crashReportsStatusFailed =>
      'Não foi possível iniciar — nada é relatado';

  @override
  String get crashReportsStatusUnsupported =>
      'Não disponível neste dispositivo';

  @override
  String get pushNotificationsTitle => 'Notificações push';

  @override
  String get pushNotificationsDisclosure =>
      'O Hutatsu pode receber notificações de transmissão (notícias e atualizações) pelo Firebase Cloud Messaging. Este dispositivo assina um tópico geral de anúncios; nenhum dado de conta, perfil, título ou pesquisa é enviado, e as notificações não são direcionadas a você pessoalmente. O Firebase recebe a instalação do app e os detalhes básicos do dispositivo necessários para entregar as notificações. A assinatura só acontece para um perfil adulto conectado com o modo anônimo desligado; convidado, Crianças e anônimo nunca assinam, e mudar para eles cancela a assinatura deste dispositivo e exclui seu token de notificação. Desligue isto para parar as notificações de transmissão neste dispositivo. Ligar novamente precisa de um perfil adulto conectado. Este interruptor controla apenas as notificações de transmissão, não os alertas de episódios, os relatórios de falhas nem o Remote Config.';

  @override
  String get pushNotificationsStatusActive =>
      'Ativo — assinado para este perfil';

  @override
  String get pushNotificationsStatusClosed =>
      'Desligado agora — sem assinatura';

  @override
  String get pushNotificationsStatusPermissionDenied =>
      'Bloqueado — a permissão de notificação está negada nas configurações do sistema';

  @override
  String get pushNotificationsStatusFailed =>
      'Não foi possível iniciar — sem assinatura';

  @override
  String get pushNotificationsStatusUnsupported =>
      'Não disponível neste dispositivo';

  @override
  String get releaseScheduleTitle => 'Calendário de lançamento';

  @override
  String get releaseScheduleUnknown =>
      'Ainda não há calendário de lançamento confirmado da fonte.';

  @override
  String releaseScheduleNext(int episode, String when) {
    return 'Episódio $episode · $when';
  }

  @override
  String releaseScheduleIn(String countdown) {
    return 'em $countdown';
  }

  @override
  String get releaseScheduleReleased =>
      'Já lançado — o próximo calendário ainda não é conhecido.';

  @override
  String releaseScheduleSource(String source) {
    return 'Fonte: $source';
  }

  @override
  String get releaseScheduleStale =>
      'Estes dados do calendário podem estar desatualizados.';

  @override
  String get releaseScheduleFreshnessUnknown =>
      'Não se sabe o quão atualizado está este calendário.';

  @override
  String get releaseScheduleNotify => 'Avisar-me no lançamento';

  @override
  String get releaseScheduleNotifyOn =>
      'Notificação de lançamento ativa para este perfil.';

  @override
  String get releaseScheduleNotifyOff =>
      'Notificação de lançamento desativada.';

  @override
  String get releaseScheduleNotifyUnavailable =>
      'Entre com um perfil que não seja infantil e sem modo anônimo para notificações de lançamento.';

  @override
  String get releaseScheduleGenericTitle => 'Um episódio assinado saiu';

  @override
  String releaseScheduleBody(int episode) {
    return 'O episódio $episode saiu';
  }

  @override
  String becauseYouWatched(String title, String genres) {
    return 'Porque você assistiu $title · $genres';
  }

  @override
  String becauseYouRead(String title, String genres) {
    return 'Porque você leu $title · $genres';
  }

  @override
  String get statsBusiestDay => 'Dia mais movimentado';

  @override
  String get statsFavoriteWeekday => 'Dia favorito da semana';

  @override
  String get statsAveragePerActiveDay => 'Média por dia ativo';

  @override
  String statsActiveDays(int count) {
    return 'Dias ativos: $count';
  }

  @override
  String get statsPrevPeriodTitle =>
      'Comparado ao mesmo trecho do período anterior';

  @override
  String statsPrevDeltaPercent(String percent) {
    return '$percent% tempo total creditado (registrado + estimado) até agora, em comparação com o mesmo trecho do período anterior';
  }

  @override
  String get statsPrevNoComparison =>
      'Ainda não há tempo creditado no mesmo trecho do período anterior para comparar.';

  @override
  String statsPrevRecorded(String duration) {
    return 'Mesmo trecho do período anterior, tempo registrado: $duration';
  }

  @override
  String statsPrevEstimated(String duration) {
    return 'Mesmo trecho do período anterior, tempo estimado: $duration';
  }

  @override
  String statsPrevEpisodes(int count) {
    return 'Mesmo trecho do período anterior, episódios concluídos: $count';
  }

  @override
  String statsPrevChapters(int count) {
    return 'Mesmo trecho do período anterior, capítulos concluídos: $count';
  }

  @override
  String get statsMonthlyTrend => 'Últimos 6 meses (mês atual até agora)';

  @override
  String statsTrendMonthLabel(String month, String recorded, String estimated) {
    return '$month: registrado $recorded, estimado $estimated';
  }

  @override
  String get statsTopGenres => 'Gêneros principais';

  @override
  String get statsTopTitles => 'Títulos principais';

  @override
  String get statsKidsGateNote =>
      'Perfil Kids: só contam títulos verificados como não adultos. Títulos adultos e não verificados são excluídos, o histórico do dispositivo fica oculto e o compartilhamento está desativado.';

  @override
  String statsKidsExcluded(int count) {
    return '$count registros adultos ou não verificados deste período foram excluídos.';
  }

  @override
  String get statsIncognitoNote =>
      'O modo anônimo está ativado: estes números são de antes do modo anônimo, nada novo está sendo registrado e o compartilhamento está desativado.';

  @override
  String get echoSleepEndOfTrack => 'Fim da faixa';

  @override
  String get echoEq => 'Equalizador';

  @override
  String get echoEqFlat => 'Plano';

  @override
  String get echoEqBass => 'Graves';

  @override
  String get echoEqVocal => 'Vocal';

  @override
  String get echoEqBright => 'Brilhante';

  @override
  String get echoEqPodcast => 'Podcast';

  @override
  String get echoEqNight => 'Noite';

  @override
  String get echoCrossfade => 'Crossfade';

  @override
  String echoCrossfadeSeconds(int count) {
    return '$count s';
  }

  @override
  String get echoGapless => 'Sem pausa';

  @override
  String get echoReplayGain => 'Normalização de volume';

  @override
  String get echoLoudnessIntegrated => 'Loudness integrada';

  @override
  String get echoLoudnessTruePeak => 'Pico real';

  @override
  String get echoLoudnessRange => 'Faixa de loudness';

  @override
  String echoSleepRemaining(String time) {
    return 'Dormir em $time';
  }

  @override
  String get ratingUpper => 'AVALIAÇÃO';

  @override
  String get sortHighestRated => 'Melhor avaliados';

  @override
  String get searchRatingUnknownNote => 'alguns resultados não têm avaliação';

  @override
  String get profileEditProfile => 'Editar perfil';

  @override
  String get profileKidsProfile => 'Perfil infantil';

  @override
  String get profileAddBio => 'Adicionar uma bio';

  @override
  String get profileInProgress => 'Em andamento';

  @override
  String get profileRemote => 'Controle remoto';

  @override
  String get profileRemoteHint => 'Controle sua TV com este telefone';

  @override
  String profileSwitchProfile(String name) {
    return 'Trocar de perfil: $name';
  }

  @override
  String profileAvatarSemantics(String name) {
    return 'Avatar de $name';
  }

  @override
  String get profileMyListHint => 'Abra sua lista salva';

  @override
  String get profileHistoryHint => 'Abra seu histórico de exibição e leitura';

  @override
  String get profileChooseAvatar => 'Escolher avatar';

  @override
  String get profileChangeAvatar => 'Alterar avatar';

  @override
  String get profileRemoveAvatar => 'Remover avatar';

  @override
  String get profileAvatarLabel => 'Avatar do perfil';

  @override
  String get profilePhotoFromGallery => 'Foto da galeria';

  @override
  String get profilePhotoFromGallerySubtitle =>
      'Escolha uma imagem neste dispositivo';

  @override
  String get profileAnimatedGifFile => 'Arquivo GIF animado';

  @override
  String get profileAnimatedGifFileSubtitle =>
      'Escolha um GIF neste dispositivo';

  @override
  String get profileSearchGifs => 'Pesquisar GIFs';

  @override
  String get profileSearchGifsSubtitle => 'Encontre um avatar animado online';

  @override
  String get profileAddProfile => 'Adicionar perfil';

  @override
  String get profileNewProfile => 'Novo perfil';

  @override
  String get profileUploading => 'Enviando…';

  @override
  String get profileBio => 'Bio';

  @override
  String get profileBioHint => 'Adicione uma bio curta';

  @override
  String get profileBioTooLong => 'A bio é muito longa';

  @override
  String get profileCover => 'Capa do perfil';

  @override
  String get profileCoverSubtitle => 'Imagem opcional para seu perfil';

  @override
  String get profileAddCover => 'Adicionar capa';

  @override
  String get profileChangeCover => 'Alterar capa';

  @override
  String get profileRemoveCover => 'Remover capa';

  @override
  String get profileKidsSubtitle =>
      'Ocultar títulos do catálogo classificados para adultos';

  @override
  String get profileUsePrimarySources => 'Usar fontes principais';

  @override
  String get profileUsePrimarySourcesOnSubtitle =>
      'Compartilha as fontes do perfil principal. Somente ele pode adicioná-las ou removê-las.';

  @override
  String get profileUsePrimarySourcesOffSubtitle =>
      'Este perfil mantém sua própria lista de fontes, começando vazia.';

  @override
  String get profileKidsDisclaimer =>
      'Perfis infantis ocultam títulos do catálogo classificados para adultos apenas quando as classificações estão disponíveis. Isto não é um bloqueio parental.';

  @override
  String get profileDeleteProfile => 'Excluir perfil';

  @override
  String get profileLockRequiredSubtitle =>
      'PIN necessário para abrir este perfil';

  @override
  String get profileCouldNotUpdateAccountName =>
      'Não foi possível atualizar o nome da conta';

  @override
  String get profileCouldNotUpdateProfileName =>
      'Não foi possível atualizar o nome do perfil';

  @override
  String get profileCouldNotRestoreAccountName =>
      'Não foi possível restaurar o nome da conta; verifique sua conexão';

  @override
  String get profileSavedOnDeviceSyncRetry =>
      'Salvo neste dispositivo; a sincronização na nuvem tentará novamente.';

  @override
  String get profileGifTooLarge =>
      'Este GIF é grande demais para otimizar com segurança. Tente um arquivo menor.';

  @override
  String get profileGifProcessFailed =>
      'Não foi possível processar ou enviar este GIF. Tente um arquivo menor ou verifique sua conexão.';

  @override
  String get profileGifReadFailed => 'Não foi possível ler esse arquivo GIF.';

  @override
  String get profilePhotoUploadFailed => 'Não foi possível enviar a foto';

  @override
  String get profileCoverSignIn => 'Entre para enviar uma capa';

  @override
  String get profileCoverUploadFailed =>
      'Não foi possível enviar a capa. Tente outra imagem.';

  @override
  String get profileActionChangeAvatar => 'alterar um avatar de perfil';

  @override
  String get profileActionUploadAvatar => 'enviar um avatar de perfil';

  @override
  String get profileActionUploadCover => 'enviar uma capa de perfil';

  @override
  String get downloadStorageBudget => 'Orçamento de armazenamento';

  @override
  String get downloadBudgetNoLimit => 'Sem limite';

  @override
  String get downloadSkipsWatched =>
      'Episódios assistidos e baixados são ignorados';

  @override
  String downloadBudgetTrimmed(int count) {
    return '$count excluídos pelo orçamento';
  }

  @override
  String get downloadBlockedKids =>
      'Downloads em lote estão desativados para perfis infantis neste título';

  @override
  String get downloadBlockedAdult =>
      'Ative títulos adultos nas Configurações para baixar este título em lote';

  @override
  String downloadNextVolume(int volume, int count) {
    return 'Volume $volume · $count capítulos';
  }

  @override
  String get pluginKindDownload => 'Downloads';

  @override
  String get pluginCapDownloadPolicyProvide => 'Fornecer política de downloads';

  @override
  String get pluginExecutorTitle => 'Executor de extensão';

  @override
  String get pluginExecutorDeclarativeOnly =>
      'Apenas declarativo: a Hutatsu interpreta um plano verificado; código de terceiros nunca é executado.';

  @override
  String get pluginExecutorStatusIdle => 'Em espera';

  @override
  String get pluginExecutorStatusRunning => 'Em execução';

  @override
  String get pluginExecutorStatusSucceeded => 'Concluído';

  @override
  String get pluginExecutorStatusFailed => 'Falhou';

  @override
  String get pluginExecutorStatusBlocked => 'Bloqueado';

  @override
  String get pluginExecutorLastOperation => 'Última operação';

  @override
  String get pluginExecutorOperationSearch => 'Pesquisar';

  @override
  String get pluginExecutorOperationDetail => 'Detalhes';

  @override
  String get pluginExecutorOperationEpisodes => 'Episódios';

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
  String get pluginCapCastProvide => 'Fornecer transmissão';

  @override
  String get suggestedRepoRateLimited => 'Limite de taxa (429)';

  @override
  String get suggestedRepoBlocked => 'Bloqueado';

  @override
  String get fineSpeed => 'Velocidade fina';

  @override
  String get audioEqualizer => 'Equalizador';

  @override
  String get eqPresetFlat => 'Plano';

  @override
  String get eqPresetBass => 'Graves';

  @override
  String get eqPresetVoice => 'Voz';

  @override
  String get eqPresetTreble => 'Agudos';

  @override
  String get eqPresetNight => 'Noite';

  @override
  String get eqPresetAnime => 'Anime';

  @override
  String get eqPresetCustom => 'Personalizado';

  @override
  String get abRepeat => 'Repetição A–B';

  @override
  String get abRepeatOff => 'Repete um trecho escolhido deste episódio.';

  @override
  String get abRepeatStartSet => 'Início definido';

  @override
  String get abRepeatSetStart => 'Definir início (A)';

  @override
  String get abRepeatSetEnd => 'Definir fim (B)';

  @override
  String get abRepeatClear => 'Limpar repetição';

  @override
  String abRepeatLoops(int count) {
    return '$count repetições';
  }

  @override
  String get managedExtensions => 'Extensões gerenciadas';

  @override
  String get managedExtensionsDesc =>
      'Extensões oficiais do Hutatsu e da comunidade em um único catálogo.';

  @override
  String get managedExtensionsOfficial => 'Oficial';

  @override
  String get managedExtensionsCommunity => 'Comunidade';

  @override
  String get managedExtensionsSearch => 'Pesquisar extensões';

  @override
  String get managedExtensionsOfficialNote =>
      'As extensões oficiais por site são gerenciadas automaticamente. Você não precisa inserir nada.';

  @override
  String get managedExtensionsCommunityNote =>
      'As extensões da comunidade não são instaladas automaticamente. Escolha o que baixar e instalar neste aplicativo.';

  @override
  String get managedExtensionsUnavailable =>
      'As extensões não estão disponíveis para este perfil ou modo.';

  @override
  String get managedExtensionsIndexUnavailable =>
      'O índice de extensões gerenciadas ainda não está disponível. Nada foi instalado automaticamente.';

  @override
  String get managedExtensionsNoMatches =>
      'Nenhuma extensão corresponde à sua pesquisa ou filtro.';

  @override
  String get managedExtensionsManagedAutomatically =>
      'Gerenciada automaticamente';

  @override
  String get managedExtensionsUnverified => 'Não verificada';

  @override
  String get managedExtensionsAdult => '18+';

  @override
  String get managedExtTitle => 'Extensões gerenciadas';

  @override
  String managedExtHubCount(int count) {
    return '$count fontes de extensões';
  }

  @override
  String get managedExtBlocked =>
      'As extensões não estão disponíveis para este perfil.';

  @override
  String get managedExtOffline =>
      'Offline: exibindo o último catálogo conhecido. Novas instalações pausadas.';

  @override
  String get managedExtNotPublished =>
      'O índice de extensões gerenciadas ainda não foi publicado.';

  @override
  String get managedExtEmpty => 'Ainda não há fontes de extensões aqui.';

  @override
  String get managedExtOfficial => 'Oficial · gerenciado automaticamente';

  @override
  String get managedExtUnverified => 'Comunidade · não verificado';

  @override
  String get managedExtOfficialFilter => 'Oficial';

  @override
  String get managedExtCommunityFilter => 'Comunidade';

  @override
  String get managedExtOfficialSection =>
      'Oficial por site — gerenciado automaticamente, nada para inserir';

  @override
  String get managedExtCommunitySection =>
      'Comunidade — não verificado, instale você mesmo apenas';

  @override
  String get managedExtAutoManaged => 'Gerenciado automaticamente';

  @override
  String get managedExtNotInstalled => 'Não instalado';

  @override
  String get managedExtEnabled => 'Ativado';

  @override
  String get managedExtDisabled => 'Desativado';

  @override
  String get managedExtInstalling => 'Instalando…';

  @override
  String get managedExtFailed => 'Falha na instalação';

  @override
  String get managedExtHealthUnknown => 'Saúde desconhecida';

  @override
  String get managedExtHealthHealthy => 'Saudável';

  @override
  String get managedExtHealthDegraded => 'Degradado';

  @override
  String get managedExtHealthDown => 'Fora do ar';

  @override
  String get managedExtHealthBlocked => 'Bloqueado';

  @override
  String get managedExtSelectInstall =>
      'Pressione OK para instalar você mesmo (não verificado)';

  @override
  String get managedExtSelectUpdate => 'Pressione OK para atualizar você mesmo';

  @override
  String get managedExtSelectRetry => 'Pressione OK para tentar novamente';

  @override
  String get managedExtSelectEnable => 'Pressione OK para ativar';

  @override
  String get managedExtSelectDisable => 'Pressione OK para desativar';

  @override
  String get managedExtInconsistent =>
      'Fonte inconsistente — ações desativadas';

  @override
  String get managedExtDetailTitle => 'Detalhes da extensão';

  @override
  String get managedExtDetailSelect => 'Prima OK para detalhes e permissões';

  @override
  String get managedExtTrust => 'Confiança';

  @override
  String get managedExtSourceId => 'ID da fonte';

  @override
  String get managedExtSiteId => 'ID do site';

  @override
  String get managedExtIndexHost => 'Host do índice';

  @override
  String get managedExtIndexUrl => 'URL do índice';

  @override
  String get managedExtAdultContent => 'Conteúdo adulto (18+)';

  @override
  String get managedExtAutoUpdate => 'Atualizações automáticas';

  @override
  String get managedExtManualOnly => 'Apenas instalação manual';

  @override
  String get managedExtRefreshHours => 'Intervalo de atualização (horas)';

  @override
  String get managedExtPermissions => 'Permissões';

  @override
  String get managedExtPermissionsUnknown =>
      'Permissões desconhecidas — o acesso desta extensão não foi declarado. A instalação está bloqueada até serem conhecidas.';

  @override
  String get managedExtPermissionsNone => 'Nenhuma permissão declarada.';

  @override
  String get managedExtPermissionSensitive => 'Sensível';

  @override
  String get managedExtSensitiveWarning =>
      'Aviso: esta extensão pede permissões sensíveis, marcadas abaixo. Precisam da sua aprovação explícita.';

  @override
  String get managedExtCommunityWarning =>
      'Extensão da comunidade — não verificada. O Hutatsu não a revisou. Instale apenas se confiar na fonte.';

  @override
  String get managedExtOfficialNote =>
      'Extensão oficial por site — verificada pelo Hutatsu e gerida automaticamente. Nada para introduzir.';

  @override
  String get managedExtActionInstall => 'Instalar você mesmo (não verificada)';

  @override
  String get managedExtActionUpdate => 'Atualizar você mesmo';

  @override
  String get managedExtActionRetry => 'Tentar instalar novamente';

  @override
  String get managedExtActionEnable => 'Ativar';

  @override
  String get managedExtActionDisable => 'Desativar';

  @override
  String get managedExtPermCatalogProvide => 'Fornecer catálogo';

  @override
  String get managedExtPermSearchProvide => 'Fornecer pesquisa';

  @override
  String get managedExtPermMediaResolve => 'Resolver links de mídia';

  @override
  String get managedExtPermPlaybackProvide => 'Fornecer reprodução';

  @override
  String get managedExtPermSubtitleProvide => 'Fornecer legendas';

  @override
  String get managedExtPermChapterProvide => 'Fornecer capítulos';

  @override
  String get managedExtPermPageProvide => 'Fornecer páginas';

  @override
  String get managedExtPermTtsProvide =>
      'Texto para voz (lê o seu texto atual)';

  @override
  String get managedExtPermDictionaryProvide =>
      'Dicionário (vê as palavras pesquisadas)';

  @override
  String get managedExtPermReadingModeProvide =>
      'Modos de leitura (vê o que lê)';

  @override
  String get managedExtPermMetadataProvide => 'Fornecer metadados';

  @override
  String get managedExtPermSyncRead => 'Ler os seus dados de sincronização';

  @override
  String get managedExtPermSyncWrite =>
      'Escrever os seus dados de sincronização';

  @override
  String get managedExtPermTrackerSyncProvide =>
      'Sincronizar trackers (estado)';

  @override
  String get managedExtPermBackupProvide =>
      'Acesso a cópias de segurança (cifradas)';

  @override
  String get managedExtPermNetworkFetch => 'Acesso à rede';

  @override
  String get managedExtPermOwnStorage => 'Armazenamento próprio';

  @override
  String get managedExtPermDownloadWrite => 'Escrever downloads';

  @override
  String get managedExtPermDownloadPolicyProvide =>
      'Download policy (queue and budget, can only tighten)';

  @override
  String get managedExtPermNotificationPolicyProvide =>
      'Notification policy (triggers and quiet hours)';

  @override
  String get managedExtPermNotificationShow => 'Mostrar notificações';

  @override
  String get managedExtPermCastProvide =>
      'Transmitir para dispositivos (mídia e título)';

  @override
  String get managedExtPermLockPolicyProvide =>
      'Política de bloqueio do perfil (apenas reforçar)';

  @override
  String get pluginInstallBannerTitle => 'Extensões gerenciadas';

  @override
  String get pluginInstallBannerBody =>
      'O Hutatsu interpreta apenas entradas declarativas verificadas por hash. Código de terceiros nunca é executado. As extensões permanecem desativadas até serem ativadas por perfil, e a instalação é fechada para perfis infantis e anônimos.';

  @override
  String get detailSubtitleMatrixTitle => 'Idiomas de legendas';

  @override
  String detailSubtitleMatrixKnown(int known, int total) {
    return '$known de $total episódios verificados';
  }

  @override
  String get detailSubtitleMatrixNote =>
      'Os idiomas aparecem quando a fonte de um episódio foi resolvida ou o episódio foi baixado. Episódios não verificados são desconhecidos, não sem legendas.';

  @override
  String get detailSubtitleFavourite => 'Idioma de legendas favorito';

  @override
  String get detailSubtitleNoFavourite => 'Sem favorito';

  @override
  String detailSubtitleOnlyFavourite(String language) {
    return 'Apenas episódios conhecidos com $language';
  }

  @override
  String get detailSubtitleOnlyFavouriteGeneric =>
      'Apenas episódios no meu idioma favorito';

  @override
  String get detailSubtitleLanguageUnknown => 'Idioma desconhecido';

  @override
  String get detailSubtitleNoneKnown =>
      'Sem faixa de legendas na fonte verificada';

  @override
  String detailSubtitleNoFavouriteEpisodes(String language) {
    return 'Nenhum episódio verificado tem legendas em $language ainda';
  }

  @override
  String get managedExtIndexLive =>
      'O catálogo está atualizado a partir do índice principal.';

  @override
  String get managedExtIndexMirror =>
      'Índice principal inacessível — catálogo do espelho de reserva.';

  @override
  String get managedExtIndexCache =>
      'Offline — último catálogo verificado guardado neste dispositivo.';

  @override
  String get managedExtIndexBundled =>
      'Offline — catálogo incluído com a aplicação.';

  @override
  String get managedExtIndexAllFailed =>
      'Não foi possível carregar o catálogo de extensões de nenhuma fonte.';

  @override
  String get managedExtIndexLoading => 'A carregar o catálogo de extensões…';

  @override
  String managedExtIndexAgeHours(int hours) {
    return 'Os dados do catálogo têm $hours horas.';
  }

  @override
  String managedExtIndexAgeDays(int days) {
    return 'Os dados do catálogo têm $days dias.';
  }

  @override
  String get managedExtIndexStale => 'Este catálogo pode estar desatualizado.';

  @override
  String get managedExtRetryIndex => 'Tentar carregar o catálogo novamente';

  @override
  String managedExtRetryInMinutes(int minutes) {
    return 'Próxima tentativa em cerca de $minutes minutos.';
  }

  @override
  String managedExtRetryInHours(int hours) {
    return 'Próxima tentativa em cerca de $hours horas.';
  }

  @override
  String get managedExtRetryAutomatic =>
      'O Hutatsu tentará novamente de forma automática.';

  @override
  String managedExtQuarantinedCount(int count) {
    return '$count entradas estão em quarentena e ocultas até serem verificadas.';
  }

  @override
  String get managedExtFailureNetwork => 'Não foi possível alcançar o índice.';

  @override
  String get managedExtFailureInvalid =>
      'O índice falhou na verificação e foi rejeitado.';

  @override
  String get managedExtFailureRollback =>
      'Foi oferecido um índice mais antigo e foi rejeitado.';

  @override
  String get managedExtFailureStaleCache =>
      'O catálogo guardado estava demasiado antigo ou danificado.';

  @override
  String get managedExtFailureNoSource =>
      'Nenhuma fonte de catálogo disponível.';

  @override
  String get managedExtPhoneSearchHint => 'Pesquisar fontes de extensões';

  @override
  String get managedExtConfirmInstallTitle =>
      'Instalar extensão não verificada?';

  @override
  String get backupIncognitoClosed =>
      'Desative o modo incógnito para exportar ou restaurar um backup.';

  @override
  String get backupProfileStillLoading =>
      'O seu perfil ainda está a carregar. Tente novamente daqui a pouco.';

  @override
  String get backupWrongPasswordOrChanged =>
      'Palavra-passe errada, ou o ficheiro de backup foi alterado. Nada foi restaurado.';

  @override
  String get backupFingerprintMismatchNothingRestored =>
      'A impressão digital não correspondeu. Nada foi restaurado.';

  @override
  String get backupContainsCredentialFieldsRefused =>
      'O backup contém campos de credenciais e foi recusado.';

  @override
  String get backupEncryptedCouldNotBeUsed =>
      'Esse backup encriptado não pôde ser usado. Nada foi alterado.';

  @override
  String get encryptedBackupSavedTitle => 'Backup encriptado guardado';

  @override
  String get encryptedBackupKeepFingerprint =>
      'Guarde esta impressão digital SHA-256 com o ficheiro. A restauração pedir-lhe-á que a escreva exatamente.';

  @override
  String backupCredentialFieldsExcluded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count campos de credenciais foram excluídos do backup.',
      one: '$count campo de credenciais foi excluído do backup.',
    );
    return '$_temp0';
  }

  @override
  String get backupCouldNotSaveUnchanged =>
      'Não foi possível guardar o backup. Os seus dados atuais estão inalterados.';

  @override
  String get saveLegacyPlaintextTitle =>
      'Guardar backup antigo em texto simples?';

  @override
  String get saveLegacyPlaintextWarning =>
      'Este ficheiro NÃO está encriptado: qualquer pessoa que o obtenha pode ler as suas fontes, lista e definições. Use o backup encriptado, salvo se precisar do formato antigo.';

  @override
  String get savePlaintextLabel => 'Guardar em texto simples';

  @override
  String get restoreLegacyPlaintextTitle =>
      'Restaurar backup antigo em texto simples?';

  @override
  String get restoreLegacyPlaintextWarning =>
      'Este é um ficheiro de backup antigo não encriptado. Só o restaure se o tiver criado você mesmo e confiar na sua origem.';

  @override
  String get restoreLabel => 'Restaurar';

  @override
  String get createBackupSection => 'Criar um backup';

  @override
  String get saveEncryptedBackupFile => 'Guardar ficheiro de backup encriptado';

  @override
  String get saveEncryptedBackupSubtitle =>
      'Ficheiro protegido por palavra-passe com impressão digital SHA-256 para verificar na restauração';

  @override
  String get saveLegacyPlaintextFile =>
      'Guardar ficheiro antigo em texto simples';

  @override
  String get saveLegacyPlaintextSubtitle =>
      'Formato antigo não encriptado — qualquer pessoa com o ficheiro pode lê-lo';

  @override
  String get restoreBackupSection => 'Restaurar um backup';

  @override
  String get passwordsDoNotMatch => 'As palavras-passe não coincidem.';

  @override
  String get encryptedBackupPasswordTitle =>
      'Palavra-passe do backup encriptado';

  @override
  String get unlockEncryptedBackupTitle => 'Desbloquear backup encriptado';

  @override
  String get encryptedBackupPasswordBody =>
      'Esta palavra-passe encripta todo o ficheiro de backup. O Hutatsu não a guarda e não a pode recuperar — sem ela, o backup não pode ser restaurado.';

  @override
  String get unlockEncryptedBackupBody =>
      'Introduza a palavra-passe usada quando este backup encriptado foi guardado. Ainda nada é restaurado.';

  @override
  String get confirmPasswordLabel => 'Confirmar palavra-passe';

  @override
  String get backupPinMismatchError =>
      'Isso não corresponde à impressão digital do backup. Nada foi restaurado.';

  @override
  String get backupPinFieldLabel =>
      'Escreva a impressão digital SHA-256 para aplicar';

  @override
  String get confirmEncryptedBackupTitle => 'Confirmar backup encriptado';

  @override
  String get confirmEncryptedBackupBody =>
      'O backup foi desencriptado, mas NÃO aplicado. Compare esta impressão digital SHA-256 com a mostrada quando o backup foi criado e depois escreva-a exatamente para restaurar.';

  @override
  String get protectAddonBackupTitle => 'Proteger backup de addons';

  @override
  String get unlockAddonBackupTitle => 'Desbloquear backup de addons';

  @override
  String get protectAddonBackupBody =>
      'Os URL de addons podem conter tokens privados da conta. Guarde esta palavra-passe para os restaurar noutro dispositivo.';

  @override
  String get unlockAddonBackupBody =>
      'Introduza a palavra-passe usada quando este backup foi guardado.';

  @override
  String get backupFormatNotHutatsu => 'Isto não é um backup do Hutatsu.';

  @override
  String get backupFormatNewerVersion =>
      'Criado por uma versão mais recente do Hutatsu.';

  @override
  String get backupFormatAddonUnsupported =>
      'Esta compilação não pode restaurar o backup de addons.';

  @override
  String continueWithProvider(String provider) {
    return 'Continuar com $provider';
  }

  @override
  String get orDivider => 'ou';

  @override
  String get providerSignInUnavailable =>
      'Essa opção de entrada não está disponível. Use o e-mail.';

  @override
  String get providerSignInFailed =>
      'Não foi possível iniciar essa entrada. Tente de novo ou use o e-mail.';

  @override
  String get completeVerification => 'Conclua a verificação abaixo';

  @override
  String get tooManyAuthAttempts =>
      'Muitas tentativas. Tente novamente mais tarde.';

  @override
  String get signOutOtherDevices => 'Sair de outros dispositivos';

  @override
  String get signOutOtherDevicesConfirm =>
      'Isto desconecta a sua conta de todos os outros dispositivos, incluindo TVs. Este dispositivo continua ligado. Os outros podem manter o acesso até o token de sessão expirar.';

  @override
  String get signOutEverywhere => 'Sair de todos os dispositivos';

  @override
  String get signOutEverywhereConfirm =>
      'Isto desconecta a sua conta de todos os dispositivos, incluindo este. Os outros podem manter o acesso até o token de sessão expirar.';

  @override
  String get otherDevicesSignedOut =>
      'Os outros dispositivos foram desconectados';

  @override
  String get sessionRevokeFailed =>
      'Não foi possível desconectar os outros dispositivos. Verifique a ligação e tente novamente.';

  @override
  String get downloadsHutatsu => 'Downloads › Hutatsu';

  @override
  String get openHutatsuOnYourNphoneAndScan =>
      'Abra o Hutatsu no seu\\ncelular e escaneie';

  @override
  String
  get onTheHutatsuAppOnYourPhoneOpenNPairATVAndEnterThisCodeOrScanTheQR =>
      'No app Hutatsu no seu celular, abra\\n\"Parear uma TV\" e digite este código — ou escaneie o QR.';

  @override
  String get openHutatsuOnYourTVAndSignInWithYourPhoneToSeeIt =>
      'Abra o Hutatsu na sua TV e entre com o celular para vê-lo.';

  @override
  String get reopenHutatsuToSeeRestoredLibrarySources =>
      'Abra o Hutatsu de novo para ver a biblioteca e as fontes restauradas.';

  @override
  String get hutatsuProviders => 'Provedores do Hutatsu';

  @override
  String get addHutatsuRepo => 'Adicionar repo do Hutatsu';

  @override
  String get savedToDownloadsHutatsu => 'Salvo em Downloads › Hutatsu';

  @override
  String get hutatsu => 'Hutatsu';

  @override
  String get danmakuShortLabel => 'Danmaku';

  @override
  String get mfaTitle => 'Autenticação de dois fatores';

  @override
  String get mfaSubtitle => 'Proteja o login com um código autenticador';

  @override
  String get mfaStatusOn => 'Ativado — código exigido no login';

  @override
  String get mfaStatusOff => 'Desativado';

  @override
  String get mfaStatusUnknown => 'Status indisponível';

  @override
  String get mfaEnable => 'Ativar';

  @override
  String get mfaDisable => 'Desativar';

  @override
  String get mfaEnabledMessage =>
      'A autenticação de dois fatores está ativada. Outros dispositivos foram desconectados.';

  @override
  String get mfaDisabledMessage =>
      'A autenticação de dois fatores está desativada.';

  @override
  String get mfaScanQr =>
      'Escaneie este código QR com seu aplicativo autenticador e insira o código de 6 dígitos exibido. O segredo é mostrado apenas uma vez.';

  @override
  String get mfaManualSecret => 'Ou insira este segredo manualmente:';

  @override
  String get mfaCodeHint => 'Código de 6 dígitos';

  @override
  String get mfaVerify => 'Verificar';

  @override
  String get mfaChallengeTitle => 'Insira seu código';

  @override
  String get mfaChallengeBody =>
      'Insira o código de 6 dígitos do seu aplicativo autenticador para concluir o login.';

  @override
  String get mfaChallengeUnsupported =>
      'Esta conta usa um método de verificação de login que o Hutatsu não consegue concluir aqui. Cancele para sair neste dispositivo.';

  @override
  String get mfaInvalidCode =>
      'Esse código não foi aceito. Verifique seu aplicativo autenticador e tente novamente.';

  @override
  String get mfaMalformedCode => 'Insira o código de 6 dígitos.';

  @override
  String get mfaCooldown =>
      'Muitas tentativas de código. Tente novamente mais tarde.';

  @override
  String get mfaNotEnabledOnServer =>
      'A autenticação de dois fatores ainda não está habilitada para o Hutatsu. Ela deve ser ativada primeiro no painel do Supabase.';

  @override
  String get mfaGateBlocked =>
      'As configurações de dois fatores estão indisponíveis para este perfil.';

  @override
  String get mfaUnavailable =>
      'Não foi possível concluir. Verifique sua conexão e tente novamente.';

  @override
  String get mfaAlreadyEnabled =>
      'A autenticação de dois fatores já está ativada.';

  @override
  String get mfaNotEnabledOnAccount =>
      'A autenticação de dois fatores não está ativada para esta conta.';

  @override
  String get mfaDisableBody =>
      'Insira sua senha e um código atual do autenticador. Contas que só entram por provedor não têm senha e não podem desativar isto aqui.';

  @override
  String get mfaWrongPassword => 'Essa senha não foi aceita.';

  @override
  String get mfaEnableWarning =>
      'Após verificar, outros dispositivos serão desconectados e um código será exigido em cada login.';

  @override
  String get mfaCancelEnrollment => 'Cancelar configuração';

  @override
  String get statsShareBlocked =>
      'O compartilhamento está indisponível no momento para proteger a privacidade deste perfil.';

  @override
  String get aspectRatio => 'Proporção';

  @override
  String get portrait => 'Retrato';

  @override
  String get controlSlotTop => 'Barra superior';

  @override
  String get controlSlotLeft => 'Lado esquerdo';

  @override
  String get controlSlotRight => 'Lado direito';

  @override
  String get controlSlotHidden => 'Oculto';

  @override
  String get settingsProfiles => 'Perfis';

  @override
  String settingsWatchingAs(String name) {
    return 'Assistindo como $name';
  }

  @override
  String get settingsSignInToSync => 'Entrar para sincronizar';

  @override
  String get settingsTvRemoteControlSubtitle =>
      'Controle esta TV com seu telefone';

  @override
  String get settingsTvRemoteConnectSubtitle => 'Conecte-se à sua TV';

  @override
  String get settingsLinkService => 'Vincular um serviço';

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
  String get settingsSourcePriority => 'Prioridade de fontes';

  @override
  String get settingsSourcePrioritySubtitle =>
      'Ordem em que o Auto Resolve tenta as fontes';

  @override
  String get settingsThemeColour => 'Tema e cor';

  @override
  String get settingsThemeColourSubtitle =>
      'Cor de destaque, modo escuro e fonte';

  @override
  String get settingsAppFace => 'Ícone, splash e banner';

  @override
  String get settingsAppFaceSubtitle =>
      'Como o app parece antes de você abri-lo';

  @override
  String get settingsPosterCards => 'Cartões de pôster';

  @override
  String get settingsPosterCardsSubtitle =>
      'Forma e rótulos dos cartões de títulos';

  @override
  String get settingsHomeRowsSubtitle =>
      'Quais linhas aparecem na tela inicial e sua ordem';

  @override
  String get settingsSearchStyle => 'Estilo de busca';

  @override
  String get settingsSearchStyleSubtitle =>
      'Escolha Clássico ou Novo para a busca';

  @override
  String get settingsSearchStyleNew => 'Novo';

  @override
  String get settingsSearchLayoutSubtitle =>
      'Como os resultados de diferentes fontes se alinham';

  @override
  String get settingsBatchDownloadStyleSubtitle =>
      'Como a folha parece ao pegar um lote de episódios';

  @override
  String get settingsHomeBanner => 'Banner da tela inicial';

  @override
  String get settingsHomeBannerBlurb =>
      'Como o título em destaque aparece na tela inicial.';

  @override
  String get settingsHutatsuLogs => 'Registros do Hutatsu';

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
      'Ainda sem letra. Importe um ficheiro .lrc para esta faixa.';

  @override
  String get echoLyricsImport => 'Importar .lrc';

  @override
  String get echoLyricsInvalid =>
      'Não foi possível ler esse ficheiro como letra.';

  @override
  String get echoLyricsPlain => 'Letra sem sincronização';

  @override
  String get echoLyricsBlocked =>
      'A letra não está disponível para esta faixa.';

  @override
  String get echoLyricsNotSaved =>
      'Não guardado neste modo: a letra importada fica só em memória.';

  @override
  String get betaSeriesNotConfigured =>
      'BetaSeries is not configured in this build yet';

  @override
  String get spoilerShield => 'Escudo antispoiler';

  @override
  String get spoilerShieldSubtitle =>
      'Desfocar sinopses e imagens de episódios ainda não vistos; toque para revelar';

  @override
  String get spoilerHiddenTapToReveal => 'Spoiler oculto — toque para revelar';

  @override
  String get echoPersonalRadio => 'Rádio pessoal';

  @override
  String get portableExportFile => 'Exportar formato aberto (JSON + CSV)';

  @override
  String get portableExportSubtitle =>
      'Os seus dados como tabelas simples que qualquer app pode ler';

  @override
  String get portableExportTitle => 'Exportar formato aberto?';

  @override
  String get portableExportWarning =>
      'Estes ficheiros NÃO estão encriptados: quem os obtiver pode ler a sua lista, histórico e definições. Palavras-passe e tokens ficam de fora.';

  @override
  String portableExportSaved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ficheiros de exportação guardados em Downloads/Hutatsu.',
      one: '$count ficheiro de exportação guardado em Downloads/Hutatsu.',
    );
    return '$_temp0';
  }

  @override
  String get humanErrorOffline =>
      'Sem conexão. Verifique sua internet e tente novamente.';

  @override
  String get humanErrorTimeout =>
      'Demorou demais. Verifique sua conexão e tente novamente.';

  @override
  String get humanErrorRateLimited =>
      'Muitas solicitações agora. Aguarde um momento e tente novamente.';

  @override
  String get humanErrorBlocked =>
      'Esta fonte está bloqueando a solicitação. Abra no navegador ou tente outra fonte.';

  @override
  String get humanErrorNotFound =>
      'Não encontrado. Verifique o link ou tente outra fonte.';

  @override
  String get humanErrorServer =>
      'O servidor da fonte teve um problema. Aguarde um momento e tente novamente.';

  @override
  String get humanErrorInvalid =>
      'Esses dados não puderam ser lidos. Verifique o link ou tente outra fonte.';

  @override
  String get humanErrorStorage =>
      'O Hutatsu não conseguiu salvar neste dispositivo. Libere espaço e tente novamente.';

  @override
  String get humanErrorUnknown =>
      'Algo deu errado. Tente novamente ou tente outra fonte.';

  @override
  String get brightnessSwipe => 'Deslizar brilho';

  @override
  String get volumeSwipe => 'Deslizar volume';

  @override
  String get swapBrightnessVolumeSides => 'Trocar lados de brilho e volume';

  @override
  String get gestureSensitivity => 'Sensibilidade dos gestos';

  @override
  String get gestureSensitivityLow => 'Baixa';

  @override
  String get gestureSensitivityNormal => 'Normal';

  @override
  String get gestureSensitivityHigh => 'Alta';

  @override
  String get modePresetTitle => 'Mode preset';

  @override
  String get detailOfflineTitle => 'Offline — detalhes salvos';

  @override
  String detailOfflineBody(String saved) {
    return 'Salvo em $saved. Episódios, capítulos e progresso podem estar desatualizados até você se reconectar.';
  }

  @override
  String get detailOfflineJustNow => 'agora mesmo';

  @override
  String detailOfflineMinutesAgo(int minutes) {
    return 'há $minutes min';
  }

  @override
  String detailOfflineHoursAgo(int hours) {
    return 'há $hours h';
  }

  @override
  String detailOfflineDaysAgo(int days) {
    return 'há $days d';
  }

  @override
  String get bulkSelect => 'Seleção múltipla';

  @override
  String get newSmartList => 'Nova lista inteligente';

  @override
  String get smartListName => 'Nome da lista inteligente';

  @override
  String get addToCategory => 'Adicionar à categoria';

  @override
  String bulkRemoveConfirm(int count) {
    return 'Remover $count títulos da sua lista?';
  }

  @override
  String get deleteSmartListConfirm =>
      'Excluir esta lista inteligente? Seus títulos permanecem na lista.';

  @override
  String get music => 'Música';

  @override
  String get musicContinueListening => 'Continuar ouvindo';

  @override
  String get musicFavorites => 'Favoritos';

  @override
  String get musicPlaylists => 'Suas playlists';

  @override
  String get musicCreatePlaylist => 'Criar playlist';

  @override
  String get musicPlaylistName => 'Nome da playlist';

  @override
  String get musicAddToPlaylist => 'Adicionar à playlist';

  @override
  String get musicNoSource =>
      'Nenhuma fonte de música está ativa ainda. Adicione um índice Echo e ative uma extensão de música para preencher este painel.';

  @override
  String get musicManageSources => 'Gerenciar fontes';

  @override
  String get musicSearchHint => 'Música, álbum, artista ou playlist';

  @override
  String get musicAll => 'Tudo';

  @override
  String get musicSongs => 'Músicas';

  @override
  String get musicEmptyFavorites =>
      'Ainda sem favoritos. Toque no coração de uma música para guardá-la aqui.';

  @override
  String get musicEmptyHistory =>
      'Nada tocado ainda. As músicas que você tocar aparecerão aqui.';

  @override
  String get musicEmptyPlaylists =>
      'Ainda sem playlists. Crie uma e adicione músicas da busca.';

  @override
  String get musicDownloadsNote =>
      'Ainda sem downloads. Baixe um audiolivro LibriVox pelo menu e seus capítulos viverão aqui para ouvir offline.';

  @override
  String get musicDownloadUnavailable => 'Baixar (ainda não ativo)';

  @override
  String get musicClearHistory => 'Limpar';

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
    return 'Notificações, $count não lidas';
  }

  @override
  String get markRead => 'Marcar como lido';

  @override
  String get inboxDownloadDone => 'Download concluído';

  @override
  String get inboxDownloadFailed => 'Download falhou';

  @override
  String inboxExtensionsUpdatedBody(int updated, int deferred) {
    return '$updated atualizadas · $deferred precisam de confirmação em Fontes';
  }

  @override
  String get inboxPrivateHidden => 'As notificações estão ocultas neste modo.';

  @override
  String get syncCenterTitle => 'Sincronização';

  @override
  String get syncCenterTileHint => 'Estado e conflitos de sincronização';

  @override
  String get syncCenterThisDevice => 'Este dispositivo';

  @override
  String get syncCenterOtherDevices => 'Outros dispositivos';

  @override
  String get syncCenterOtherDevicesBody =>
      'Outros dispositivos não estão registados nesta app, por isso não podem ser listados aqui. Alterações de outro dispositivo aparecem abaixo como conflitos ou retêm o bloqueio do perfil enquanto sincroniza.';

  @override
  String get syncCenterLastSyncNever =>
      'Ainda não sincronizado neste dispositivo';

  @override
  String syncCenterLastSync(String time) {
    return 'Última sincronização $time';
  }

  @override
  String syncCenterPending(int count) {
    return '$count a aguardar sincronização';
  }

  @override
  String syncCenterConflicts(int count) {
    return 'Conflitos ($count)';
  }

  @override
  String get syncCenterUpToDate => 'Tudo está sincronizado';

  @override
  String get syncCenterSyncNow => 'Sincronizar agora';

  @override
  String get syncCenterSyncing => 'A sincronizar…';

  @override
  String get syncCenterPausedKids =>
      'A sincronização está em pausa para perfis Crianças.';

  @override
  String get syncCenterPausedIncognito =>
      'A sincronização está desligada em modo anónimo. Nada sincroniza em modo anónimo.';

  @override
  String get syncCenterPausedGuest =>
      'A sincronização está em pausa para convidados. Inicie sessão para sincronizar.';

  @override
  String get syncCenterPausedIdentity =>
      'A sincronização está em pausa até o perfil terminar de carregar.';

  @override
  String get syncCenterPausedSignIn =>
      'Inicie sessão para sincronizar entre dispositivos.';

  @override
  String get syncCenterUnavailable =>
      'A sincronização está indisponível de momento.';

  @override
  String get syncCenterNoConflicts =>
      'Sem conflitos. Alterações de outro dispositivo em conflito com este aparecerão aqui para escolher.';

  @override
  String get syncCenterConflictTitle => 'Resolver conflito';

  @override
  String get syncCenterConflictBody =>
      'Este item mudou neste dispositivo e noutro. Nenhuma versão foi substituída.';

  @override
  String get syncCenterKeepThisDevice => 'Manter a versão deste dispositivo';

  @override
  String get syncCenterKeepOtherDevice =>
      'Manter a versão do outro dispositivo';

  @override
  String get syncCenterConfirmKeepThis =>
      'A versão deste dispositivo substituirá a do outro ao sincronizar.';

  @override
  String get syncCenterConfirmKeepOther =>
      'A versão do outro dispositivo fica e a alteração deste é descartada.';

  @override
  String get syncCenterDeleted => 'eliminado';

  @override
  String get syncCenterEdited => 'editado';

  @override
  String syncCenterServerVersion(int version) {
    return 'versão $version';
  }

  @override
  String syncCenterDetected(String time) {
    return 'detetado $time';
  }

  @override
  String get syncCenterLeaseHeld =>
      'Um perfil está em uso noutro dispositivo; algumas alterações aguardam.';

  @override
  String get syncCenterErrorGeneric =>
      'A última sincronização não terminou. As alterações ficam em fila neste dispositivo.';

  @override
  String get syncCollectionReadingHistory => 'Histórico de leitura';

  @override
  String get syncCollectionSeriesGroups => 'Grupos de séries';

  @override
  String get syncCollectionSubscriptions => 'Assinaturas';

  @override
  String get syncCollectionBackup => 'Backup';

  @override
  String get accessibilityTitle => 'Acessibilidade';

  @override
  String get accessibilitySubtitle =>
      'Tamanho da fonte, contraste, movimento e legendas';

  @override
  String get accessibilityBlurb =>
      'Teste cada alteração na prévia primeiro. Nada muda até tocar em Aplicar e confirmar; Cancelar descarta o rascunho.';

  @override
  String get accessibilityPreview => 'Prévia';

  @override
  String get accessibilityPreviewSample =>
      'A raposa marrom rápida salta sobre o cão preguiçoso';

  @override
  String get accessibilityFontSize => 'Tamanho da fonte';

  @override
  String get accessibilityFontSizeHint =>
      'Tamanho do texto do app, além do tamanho do sistema';

  @override
  String get accessibilityHighContrast => 'Contraste alto';

  @override
  String get accessibilityHighContrastHint =>
      'Texto secundário e divisores mais fortes';

  @override
  String get accessibilityReduceMotion => 'Reduzir movimento';

  @override
  String get accessibilityReduceMotionHint =>
      'Desligar animações de listas e outros movimentos';

  @override
  String get accessibilitySubtitleSize => 'Tamanho das legendas';

  @override
  String get accessibilitySubtitleSizeHint =>
      'Tamanho do texto das legendas no player; o estilo completo fica no player';

  @override
  String get accessibilityConfirmTitle => 'Aplicar estas alterações?';

  @override
  String get accessibilityConfirmBody =>
      'Estas definições de acessibilidade serão guardadas neste dispositivo.';

  @override
  String get accessibilityConfirmSessionBody =>
      'O modo anônimo está ligado, por isso estas definições aplicam-se apenas a esta sessão e não são guardadas.';

  @override
  String get accessibilityBlocked =>
      'Só um perfil adulto carregado pode alterar as definições de acessibilidade. Perfis Kids e um perfil ainda não carregado estão bloqueados.';

  @override
  String get accessibilitySessionOnly =>
      'Anônimo ligado: alterações apenas nesta sessão, não guardadas.';

  @override
  String get accessibilitySaved => 'Definições de acessibilidade guardadas';

  @override
  String get accessibilitySessionApplied => 'Aplicado apenas nesta sessão';

  @override
  String get accessibilityUnsaved =>
      'Alterações não guardadas — só prévia até aplicar';

  @override
  String get dataSaver => 'Economia de dados';

  @override
  String get dataSaverSubtitle =>
      'Um interruptor limita o uso de dados em tudo';

  @override
  String get dataSaverBlurb =>
      'Com a economia de dados ligada, o Hutatsu gasta menos do seu plano em todas as superfícies abaixo. Suas configurações salvas não mudam — desligar restaura tudo exatamente.';

  @override
  String get dataSaverEffectQuality => 'Qualidade automática limitada a 480p';

  @override
  String get dataSaverEffectPrefetch =>
      'Sem pré-carregamento especulativo nos Detalhes';

  @override
  String get dataSaverEffectImages => 'Pôsteres e fundos um tamanho menores';

  @override
  String get dataSaverEffectDownloads =>
      'Downloads inteligentes e torrents esperam o Wi-Fi';

  @override
  String get dataSaverEffectTrailer =>
      'Trailers nos Detalhes não tocam sozinhos';

  @override
  String get dataSaverManualNote =>
      'Escolher uma qualidade maior manualmente no player continua funcionando — só as escolhas automáticas são limitadas.';

  @override
  String get scheduleExportFailed =>
      'Não foi possível exportar o calendário neste dispositivo.';

  @override
  String get managedExtensionsChangelog => 'Registro de alterações';

  @override
  String get echoLyricsTranslate => 'Tradução';

  @override
  String get echoLyricsOffset => 'Deslocamento';

  @override
  String get echoLyricsTranslateFailed =>
      'Tradução indisponível para esta letra.';

  @override
  String get audioEq => 'EQ de áudio';

  @override
  String get audioEqPresetFlat => 'Plano';

  @override
  String get audioEqPresetDialog => 'Diálogo';

  @override
  String get audioEqPresetBass => 'Graves';

  @override
  String get audioEqPresetDetail => 'Detalhe';

  @override
  String get audioEqPresetNight => 'Noite';

  @override
  String audioEqToast(String preset) {
    return 'EQ de áudio: $preset';
  }

  @override
  String get haptics => 'Hápticos';

  @override
  String get hapticIntensityLight => 'Leve';

  @override
  String get hapticIntensityFull => 'Completo';

  @override
  String get spoilerShieldUnavailableSubtitle =>
      'Indisponível antes de o perfil carregar.';

  @override
  String get spoilerShieldReveal => 'Toque para revelar o spoiler';

  @override
  String get modeIndicatorOffline => 'Offline';

  @override
  String get themeAndColour => 'Tema e cor';

  @override
  String get backgroundColour => 'Cor de fundo';

  @override
  String get backgroundColourSubtitle =>
      'Atrás de cada ecrã; Início e Detalhe usam o tom adaptativo quando está ativo. Mantém-se escuro para texto legível';

  @override
  String get adaptiveColour => 'Cor adaptativa';

  @override
  String get adaptiveColourSubtitle =>
      'Tingue o fundo de Início e Detalhe com a cor do póster';

  @override
  String get posterAccent => 'Destaque do pôster';

  @override
  String get posterAccentSubtitle =>
      'A cor de destaque segue o pôster no Início e nos Detalhes. Desligado mantém a cor escolhida. Não usado em TV, perfis infantis ou anônimo.';

  @override
  String get titleArtwork => 'Arte do título';

  @override
  String get titleArtworkSubtitle =>
      'Mostra o logótipo oficial do título em vez de texto simples no Detalhe';

  @override
  String get appFont => 'Tipo de letra da app';

  @override
  String get appFontSubtitle =>
      'Tudo na app é desenhado com este tipo de letra';

  @override
  String get behaviour => 'Comportamento';

  @override
  String get reverseEpisodeListAlwaysOn =>
      'Inverter sempre a lista de episódios';

  @override
  String get reverseEpisodeListSubtitle =>
      'Cada ecrã de detalhe abre do mais recente; o botão da lista continua a invertê-la nessa visita';

  @override
  String get hapticFeedback => 'Feedback háptico';

  @override
  String get hapticFeedbackSubtitle =>
      'Pequenas vibrações em toques e gestos; nunca num perfil Criança nem em incógnito';

  @override
  String get turnOffPureBlackBackgroundFirst =>
      'Desative primeiro o fundo preto puro';

  @override
  String backgroundColourPreview(String hueName) {
    return '$hueName · pré-visualização';
  }

  @override
  String get colourOrange => 'Laranja';

  @override
  String get colourLime => 'Lima';

  @override
  String get colourTeal => 'Verde-azulado';

  @override
  String get colourCyan => 'Ciano';

  @override
  String get colourAzure => 'Azul-celeste';

  @override
  String get colourBlue => 'Azul';

  @override
  String get colourIndigo => 'Índigo';

  @override
  String get colourViolet => 'Violeta';

  @override
  String get colourMagenta => 'Magenta';

  @override
  String get colourMuted => 'Esbatido';

  @override
  String get colourSoft => 'Suave';

  @override
  String get colourRich => 'Intenso';

  @override
  String get colourFull => 'Completo';

  @override
  String get colourDim => 'Fraco';

  @override
  String get colourDeep => 'Profundo';

  @override
  String get colourMax => 'Máx.';

  @override
  String get systemDefaultFontSubtitle =>
      'Tipo de letra predefinido do telemóvel';

  @override
  String get fontPreviewSubtitle => 'Veja anime, filmes e séries';

  @override
  String get downloadsOnFirstUse => 'Transferido na primeira utilização';

  @override
  String get fontDownloadFailed =>
      'Não foi possível transferir o tipo de letra — ainda está online?';

  @override
  String get posterCardsTitle => 'Cartões de pôster';

  @override
  String get posterCardsSubtitle => 'Formato e rótulos dos cartões de títulos';

  @override
  String get posterCardShape => 'Formato';

  @override
  String get posterCardPortrait => 'Retrato';

  @override
  String get posterCardLandscape => 'Paisagem';

  @override
  String get posterCardLandscapeNote =>
      'Paisagem usa imagem de fundo quando disponível. Caso contrário, o pôster inteiro é exibido sem corte.';

  @override
  String get posterCardSizeSection => 'Tamanho';

  @override
  String get posterPortraitCardSize => 'Tamanho do cartão em retrato';

  @override
  String get posterLandscapeCardSize => 'Tamanho do cartão em paisagem';

  @override
  String get posterCardSizeNote =>
      'O tamanho vale para linhas e grades de pôsteres em todo o app.';

  @override
  String get posterCardTitleSection => 'Título';

  @override
  String get posterTitlePlacement => 'Posição do título';

  @override
  String get posterTitlePlacementAutomatic => 'Automática';

  @override
  String get posterTitlePlacementInside => 'Dentro da imagem';

  @override
  String get posterTitlePlacementBelow => 'Abaixo da imagem';

  @override
  String get posterCardTitleArtwork => 'Arte do título';

  @override
  String get posterCardTitleArtworkSubtitle =>
      'Use o logotipo real quando disponível; caso contrário, mostre texto';

  @override
  String get posterCardLabels => 'Rótulos';

  @override
  String get posterSourceReportedSubtitle => 'Exibido quando a fonte informa';

  @override
  String get posterSubDubBadge => 'Legenda / dublagem';

  @override
  String get posterScoreBadgeSubtitle => 'Nota do catálogo quando disponível';

  @override
  String get posterGenreBadgeSubtitle => 'Primeiro gênero disponível';

  @override
  String get posterGenreLandscapeOnlySubtitle =>
      'Disponível apenas em cartões em paisagem';

  @override
  String get posterAdultBadge => 'Classificação 18+';

  @override
  String get posterAdultBadgeSubtitle =>
      'Apenas para títulos explicitamente marcados como adultos';

  @override
  String get posterWatchProgressBadge => 'Progresso de exibição';

  @override
  String get posterWatchProgressBadgeSubtitle =>
      'Apenas quando seu rastreador fornece uma contagem assistida';

  @override
  String get posterCardSizeSmall => 'Pequeno';

  @override
  String get posterCardSizeLarge => 'Grande';

  @override
  String get modeKids => 'Crianças';

  @override
  String get modeKidsActive => 'O modo crianças está ativado';

  @override
  String get modeOffline => 'Offline';

  @override
  String get modeOfflineActive => 'Offline, sem conexão com a internet';

  @override
  String get coachMarkGotIt => 'Entendi';

  @override
  String get coachMarksSetting => 'Dicas de recursos';

  @override
  String get coachMarksSettingSubtitle =>
      'Mostrar dicas únicas quando um recurso aparece pela primeira vez';

  @override
  String get coachMarkSettingsSearchTitle => 'Encontre qualquer ajuste rápido';

  @override
  String get coachMarkSettingsSearchBody =>
      'Digite na busca acima para ir direto a um ajuste sem percorrer todas as seções.';

  @override
  String get coachMarkDownloadsTitle => 'Seus downloads ficam aqui';

  @override
  String get coachMarkDownloadsBody =>
      'Episódios e capítulos baixados aparecem aqui e tocam offline. Abra um título para gerenciar os episódios.';

  @override
  String get globalCatalog => 'Catálogo global';

  @override
  String get globalCatalogUnavailable =>
      'Não foi possível acessar o catálogo global.';

  @override
  String get detailEpisodeSourceMatrixTitle =>
      'Disponibilidade episódio × fonte';

  @override
  String get detailEpisodeSourceMatrixNote =>
      'As fontes aparecem quando um episódio foi resolvido ou baixado. Episódios não verificados são desconhecidos, não indisponíveis, e uma fonte ausente de uma lista resolvida não prova que ela não tenha o episódio.';

  @override
  String get detailEpisodeSourceAvailable => 'Disponível';

  @override
  String get detailEpisodeSourceNotInResolve => 'Não está na lista resolvida';

  @override
  String get detailEpisodeSourceUnknown => 'Desconhecido';

  @override
  String get detailEpisodeSourceSubtitle => 'Legendas';

  @override
  String get detailEpisodeSourceSubtitleUnknown => 'desconhecidas';

  @override
  String get detailEpisodeSourceSubtitleNone => 'nenhuma nesta fonte';

  @override
  String get detailEpisodeSourceAudioUnknown => 'desconhecido';

  @override
  String detailEpisodeSourceUnknownEpisodes(int count) {
    return '$count episódios ainda não verificados';
  }

  @override
  String detailEpisodeSourceMoreSources(int count) {
    return '$count outras fontes conhecidas não mostradas';
  }

  @override
  String get localLibraryTitle => 'Biblioteca local';

  @override
  String get localLibrarySubtitle =>
      'Arquivos EPUB, CBZ e PDF neste dispositivo';

  @override
  String get localLibraryImport => 'Importar livro';

  @override
  String get localLibraryEmpty =>
      'Ainda não há livros locais. Importe um arquivo EPUB, CBZ ou PDF.';

  @override
  String get localLibraryGateClosed =>
      'A biblioteca local não está disponível para este perfil agora.';

  @override
  String localLibraryNoReader(String format) {
    return 'Ainda não há leitor para $format. O arquivo permanece na sua biblioteca local.';
  }

  @override
  String get localLibraryDeleteTitle => 'Excluir este livro?';

  @override
  String get localLibraryDeleteBody =>
      'O arquivo importado será removido deste dispositivo.';

  @override
  String get localLibraryDeleteFailed => 'Não foi possível excluir esse livro.';

  @override
  String get localLibraryImportFailed =>
      'Não foi possível importar esse arquivo.';

  @override
  String get localLibraryImported => 'Livro importado';

  @override
  String get localLibraryAlreadyPresent =>
      'Esse livro já está na sua biblioteca local.';

  @override
  String get localLibraryOpenFailed => 'Não foi possível abrir esse livro.';

  @override
  String get subtitleStyleLocked =>
      'O estilo da legenda está bloqueado para perfis infantis, anônimo ou enquanto seu perfil carrega.';

  @override
  String get supportSubtitle =>
      'Relate um problema e visualize exatamente o que é enviado. Nada sai deste dispositivo sem o seu consentimento.';

  @override
  String get supportCategory => 'Categoria';

  @override
  String get supportCategoryBug => 'Bug';

  @override
  String get supportCategoryCrash => 'Falha';

  @override
  String get supportCategoryPlayback => 'Reprodução';

  @override
  String get supportCategoryReader => 'Leitor';

  @override
  String get supportCategoryOther => 'Outro';

  @override
  String get supportNote => 'O que aconteceu?';

  @override
  String get supportNoteHint => 'Descreva o problema e o que você esperava.';

  @override
  String get supportContextTitle => 'Contexto que seria enviado';

  @override
  String get supportIncludeLogs => 'Incluir log de diagnóstico';

  @override
  String get supportIncludeLogsBody =>
      'Anexe o log do app e o contexto acima para reproduzir o problema. Segredos são ocultados antes do envio.';

  @override
  String get supportSend => 'Enviar relatório';

  @override
  String get supportShareText => 'Compartilhar como texto';

  @override
  String supportCooldown(int seconds) {
    return 'Aguarde ${seconds}s';
  }

  @override
  String get crashReportsBody => 'Enviar relatórios de falha anônimos';

  @override
  String get statsStreakToggle => 'Mostrar sequência';

  @override
  String get statsStreakToggleHint =>
      'Ocultar a sequência não para o registo nem apaga o histórico. Volte a ativá-la para ver a contagem verdadeira.';

  @override
  String get becauseYouLessLikeThis => 'Menos como isto';

  @override
  String get becauseYouLessLikeThisDone =>
      'Entendido — mostraremos menos como isto.';

  @override
  String get scheduleViewList => 'Lista';

  @override
  String get scheduleViewCalendar => 'Calendário';

  @override
  String get scheduleWeekPrevious => 'Semana anterior';

  @override
  String get scheduleWeekNext => 'Próxima semana';

  @override
  String get scheduleWeekCurrent => 'Esta semana';

  @override
  String get scheduleCalendarEmptyDay => 'Sem episódios seguidos';

  @override
  String get scheduleCalendarEmptyWeek => 'Sem episódios seguidos esta semana';

  @override
  String get scheduleCalendarHidden =>
      'O calendário semanal está oculto para perfis infantis e anônimos.';

  @override
  String get schedulePartialAiring =>
      'Algumas exibições não puderam ser carregadas — esta lista pode estar incompleta.';

  @override
  String get modeIndicatorKids => 'Infantil';

  @override
  String get emailRequired => 'O e-mail é obrigatório';

  @override
  String get invalidEmail => 'Insira um e-mail válido';

  @override
  String get passwordRequired => 'A senha é obrigatória';

  @override
  String get nameRequired => 'O nome é obrigatório';

  @override
  String get passwordWeak => 'Fraca';

  @override
  String get passwordFair => 'Razoável';

  @override
  String get passwordStrong => 'Forte';

  @override
  String get passwordVeryStrong => 'Muito forte';

  @override
  String get navStyleSection => 'Estilo de navegação';

  @override
  String get navStyleDock => 'Dock';

  @override
  String get navStyleLiquidGlass => 'Vidro líquido';

  @override
  String get navGlassQualitySection => 'Qualidade do vidro';

  @override
  String get navGlassQualityPremium => 'Premium';

  @override
  String get navGlassQualityStandard => 'Padrão';

  @override
  String get navGlassQualityPremiumSubtitle => 'Efeito de vidro mais detalhado';

  @override
  String get navGlassQualityStandardSubtitle =>
      'Efeito mais leve para rolagem mais suave';

  @override
  String get navGlassBlurBackground => 'Desfocar fundo';

  @override
  String get navGlassBlurBackgroundSubtitle =>
      'Suaviza a arte atrás da barra líquida';

  @override
  String get navLiquidBehavior => 'Comportamento de navegação';

  @override
  String get navKeepExpanded => 'Manter navegação expandida';

  @override
  String get navKeepExpandedSubtitle =>
      'Manter guias e rótulos visíveis ao rolar';

  @override
  String get navNavbarVisibility => 'Visibilidade da barra de navegação';

  @override
  String get navVisibilityOffDefault => 'Desligado (padrão)';

  @override
  String get navVisibilityOff => 'Desligado';

  @override
  String get navVisibilitySubtitle =>
      'Escurece todo o fundo de vidro para ícones mais claros.';

  @override
  String get navChangeContentMode => 'Alterar modo de conteúdo';

  @override
  String get navGlassTint => 'Tonalidade do vidro';

  @override
  String get navGlassTintSubtitle =>
      'Ajuste a barra de guias e o botão de modo juntos.';

  @override
  String get navGlassTintWhite => 'Branco';

  @override
  String get navGlassTintBlack => 'Preto';

  @override
  String navGlassTintBlackPercent(int percent) {
    return 'Tonalidade preta de $percent%';
  }

  @override
  String get downloadQueueTitle => 'Fila de downloads';

  @override
  String get downloadQueueDragPriority => 'Arraste para definir a prioridade';

  @override
  String get downloadQueueWaitingWifi => 'Aguardando Wi-Fi (conexão medida)';

  @override
  String get downloadQueueQueued => 'Na fila';

  @override
  String get downloadQueueFailedNoReason =>
      'O download falhou. Nenhum motivo registrado.';

  @override
  String downloadQueueSpaceDownloaded(String size) {
    return 'Baixado $size';
  }

  @override
  String downloadQueueSpaceNeedsMore(String size) {
    return 'a fila precisa de cerca de $size a mais';
  }

  @override
  String downloadQueueUnknownSizeQueued(int count) {
    return '$count na fila, tamanho desconhecido';
  }

  @override
  String downloadQueueUnknownSizeDownloaded(int count) {
    return '$count baixados, tamanho desconhecido';
  }

  @override
  String get downloadQueueBlockedIdentity =>
      'A fila de downloads fica indisponível até seu perfil carregar.';

  @override
  String get downloadQueueBlockedIncognito =>
      'A fila de downloads não está disponível no modo anônimo.';

  @override
  String get readerBookmarksNotes => 'Marcadores e notas';

  @override
  String get readerMarksSessionOnly => 'Apenas esta sessão — nada é salvo.';

  @override
  String get readerMarksEmpty => 'Nenhuma página marcada neste capítulo ainda.';

  @override
  String readerMarkPage(int page) {
    return 'Página $page';
  }

  @override
  String get readerMarkEditNote => 'Editar nota';

  @override
  String get readerMarkRemove => 'Remover marca';

  @override
  String readerMarkNoteOnPage(int page) {
    return 'Nota na página $page';
  }

  @override
  String get readerBookmarkPage => 'Marcar página';

  @override
  String get readerRemovePageBookmark => 'Remover marcador da página';

  @override
  String readerMarkNoteTitle(int page) {
    return 'Nota · página $page';
  }

  @override
  String get readerMarkNoteHint => 'Escreva uma nota para esta página';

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
      'Desativar “Quem está assistindo?”';

  @override
  String get profileTurnOffWhoWatchingBody =>
      'O aplicativo abrirá direto no perfil ativo, sem PIN na abertura. Os PINs de perfil continuam ativos ao trocar de perfil dentro do aplicativo.';

  @override
  String get profileDeleteTitle => 'Excluir perfil?';

  @override
  String profileDeleteBody(String name) {
    return 'Excluir $name e suas listas salvas e progresso desta conta?';
  }

  @override
  String profileRecoveryTitle(String name) {
    return '$name está apenas neste telefone';
  }

  @override
  String get profileRecoveryBody =>
      'Este perfil está ausente da sincronização na nuvem. Ele pode ter sido criado offline ou excluído em outro dispositivo. Restaure-o apenas se quiser tê-lo em todos os seus dispositivos. Os dados locais dele estão seguros de qualquer forma.';

  @override
  String get profileDontAskAgain => 'Não perguntar novamente';

  @override
  String get profileRestoreToCloud => 'Restaurar na nuvem';

  @override
  String get profileRestoreFailed =>
      'Não foi possível restaurar o perfil. Tente novamente mais tarde.';

  @override
  String get profileWhoWatching => 'Quem está assistindo?';

  @override
  String get profilePickUpLeftOff => 'Continue de onde parou.';

  @override
  String profileReadyNextWatch(String name) {
    return 'Pronto para a próxima sessão, $name?';
  }

  @override
  String get profileChooseWhoWatching =>
      'Escolha quem está assistindo. Cada perfil mantém sua própria lista e progresso.';

  @override
  String get profileAskWhoOnLaunch =>
      'Perguntar quem está assistindo ao iniciar';

  @override
  String get profileAskWhoOnLaunchSubtitle =>
      'Desativado abre diretamente o perfil ativo, mesmo que tenha PIN.';

  @override
  String get profileAskOnLaunch => 'Perguntar ao iniciar';

  @override
  String get profileAskOnLaunchSubtitle =>
      'Mostrar o seletor de perfil quando o app abrir.';

  @override
  String get profileCreateAnother => 'Criar outro perfil nesta conta';

  @override
  String profileMaxReachedCount(int max) {
    return 'Máximo de $max perfis atingido';
  }

  @override
  String get profileMaxReached => 'Máximo de perfis atingido';

  @override
  String get profileManageProfiles => 'Gerenciar perfis';

  @override
  String get profileOtherProfiles => 'Outros perfis';

  @override
  String get profileCurrentProfile => 'Perfil atual';

  @override
  String get profileSwitchProfileAction => 'Trocar de perfil';

  @override
  String profileRecover(String name) {
    return 'Recuperar $name';
  }

  @override
  String get profileAvailableDeviceOnly =>
      'Disponível apenas neste dispositivo';

  @override
  String get profileLockedProfile => 'Perfil bloqueado';

  @override
  String profileSelectProfile(String name) {
    return 'Selecionar perfil $name';
  }

  @override
  String profileEditNamed(String name) {
    return 'Editar $name';
  }

  @override
  String profileDeleteNamed(String name) {
    return 'Excluir $name';
  }

  @override
  String get profileDefaultProfile => 'Perfil padrão';

  @override
  String get profileLockSaveRecoveryCode =>
      'Guarde o seu código de recuperação';

  @override
  String get profileLockRecoveryCodePrivateBody =>
      'Mantenha este código privado. Vai precisar dele se esquecer o PIN deste perfil. Alterar o PIN substitui este código.';

  @override
  String get profileLockSavedIt => 'Já guardei';

  @override
  String profileLockDigitsEntered(int count) {
    return '$count dígitos introduzidos';
  }

  @override
  String get profileLockBackspace => 'Retrocesso';

  @override
  String get profileLockEnter46DigitPin =>
      'Introduza um PIN de 4 ou 6 dígitos.';

  @override
  String get profileLockPreviousPinBody =>
      'Se este dispositivo usava um PIN diferente antes da sincronização, introduza também esse PIN anterior.';

  @override
  String get profileLockPreviousPinHint => 'PIN anterior neste dispositivo';

  @override
  String get profileLockForgotPin => 'Esqueceu o PIN?';

  @override
  String get profileLockEnterCurrentPin => 'Introduza o seu PIN atual.';

  @override
  String profileLockEnterAllDigits(int length) {
    return 'Introduza todos os $length dígitos.';
  }

  @override
  String get profileLockChoose46DigitPin => 'Escolha um PIN de 4 ou 6 dígitos.';

  @override
  String get profileLockRemoveTitle => 'Remover bloqueio do perfil';

  @override
  String get profileLockEnableFingerprint => 'Ativar impressão digital';

  @override
  String get profileLockCurrentPin => 'PIN atual';

  @override
  String get profileLockEnterNewPin => 'Introduza um novo PIN';

  @override
  String get profileLockChooseNew46DigitPin =>
      'Escolha um novo PIN de 4 ou 6 dígitos';

  @override
  String get profileLockUseFingerprintOnPhone =>
      'Usar impressão digital neste telemóvel';

  @override
  String get profileLockFingerprintBody =>
      'O seu PIN continua a funcionar. Os outros dispositivos mantêm a sua própria definição.';

  @override
  String get profileLockChoosePinLength => 'Escolha o comprimento do PIN';

  @override
  String profileLockDigitsCount(int length) {
    return '$length dígitos';
  }

  @override
  String get profileLockUseKeypad => 'Usar teclado de PIN';

  @override
  String get profileLockUseLegacyPin => 'Usar PIN antigo';

  @override
  String get profileLockEditCurrentPin => 'Editar PIN atual';

  @override
  String get profileLockChangePinLength => 'Alterar comprimento do PIN';

  @override
  String get profileLockRecoverTitle => 'Recuperar PIN do perfil';

  @override
  String get profileLockRecoverBody =>
      'Use o código de recuperação privado guardado quando o PIN deste perfil foi definido.';

  @override
  String get profileLockRecoveryCodeHint => 'Código de recuperação';

  @override
  String get profileLockNewPinHint => 'Novo PIN (4 ou 6 dígitos)';

  @override
  String get profileLockResetPin => 'Repor PIN';

  @override
  String get accountExportTitle => 'Exportar meus dados';

  @override
  String get accountExportBody =>
      'Cria um arquivo JSON com sua conta, perfis, biblioteca, histórico, configurações e notificações. Senhas, tokens e segredos nunca são incluídos. A configuração de fontes é omitida porque pode conter credenciais — use Backup e restauração para isso.';

  @override
  String get accountExportUnavailable =>
      'A exportação não está disponível agora. Nada foi exportado.';

  @override
  String get accountExportShareSubject => 'Exportação de dados do Hutatsu';

  @override
  String get accountExportShareFailed =>
      'Não foi possível compartilhar o arquivo de exportação.';

  @override
  String get accountDeleted => 'Sua conta foi excluída.';

  @override
  String get accountDeleteReauthFailed =>
      'A reautenticação falhou. Sua conta não foi excluída.';

  @override
  String get accountDeleteServerUnavailable =>
      'A exclusão da conta ainda não está disponível no servidor. Sua conta não foi excluída.';

  @override
  String get accountDeleteServerFailed =>
      'O servidor não conseguiu excluir sua conta. Ela não foi excluída — tente novamente mais tarde.';

  @override
  String get accountDeleteMfaUnknown =>
      'Não foi possível verificar o status de dois fatores. Sua conta não foi excluída.';

  @override
  String get accountDeleteUnavailableProfile =>
      'A exclusão não está disponível neste perfil ou modo. Sua conta não foi excluída.';

  @override
  String get accountDeleteTitle => 'Excluir conta';

  @override
  String accountDeleteBody(String email) {
    return 'Isso exclui permanentemente sua conta Hutatsu ($email), todos os perfis, biblioteca, histórico e dados na nuvem, e remove esta conta deste dispositivo. Isso não pode ser desfeito. Exporte seus dados primeiro se quiser uma cópia.';
  }

  @override
  String get accountDeleteTypeEmail => 'Digite seu e-mail para confirmar';

  @override
  String get accountDeleteTwoFactorCode => 'Código de dois fatores';

  @override
  String get accountDeleteMfaUnavailable =>
      'Não foi possível verificar o status de dois fatores, então a exclusão não está disponível agora. Sua conta não foi excluída.';

  @override
  String get accountDeleting => 'Excluindo…';

  @override
  String get accountDeleteMyAccount => 'Excluir minha conta';

  @override
  String get modePresetCinema => 'Cinema';

  @override
  String get modePresetSaver => 'Economia';

  @override
  String get modePresetLight => 'Leve';

  @override
  String modePresetApplyTitle(String name) {
    return 'Modo $name';
  }

  @override
  String get modePresetApplyBody =>
      'Aplicar esta predefinição à qualidade de reprodução, reprodução automática, trailer e salto? As linhas individuais podem ser alteradas depois.';

  @override
  String modePresetApplied(String name) {
    return 'Modo $name aplicado';
  }

  @override
  String get modePresetLocked =>
      'A predefinição de modo está bloqueada para este perfil';

  @override
  String get modePresetIncognito =>
      'As predefinições não são guardadas em modo anónimo.';

  @override
  String get modePresetSomeLocked =>
      'Algumas predefinições estão bloqueadas para este perfil.';

  @override
  String get settingsResetSection => 'Repor esta secção';

  @override
  String get settingsResetSectionTitle => 'Repor esta secção?';

  @override
  String get settingsResetSectionDone => 'Secção reposta para os padrões';

  @override
  String get settingsResetSectionLocked =>
      'A reposição está bloqueada para este perfil';

  @override
  String get settingsPluginsSubtitle =>
      'Plugins declarativos para leitor, leitor de texto e mais';

  @override
  String get settingsSourceSetupWizard =>
      'Assistente de configuração de fontes';

  @override
  String get settingsSourceSetupWizardSubtitle =>
      'Instalar extensões, verificar estado, ordem de reserva';

  @override
  String get settingsSourceHealthDashboard => 'Painel de estado das fontes';

  @override
  String get settingsSourceHealthDashboardSubtitle =>
      'Estado, latência e última vez que cada fonte funcionou';

  @override
  String get settingsSourceCatalogue => 'Catálogo de fontes';

  @override
  String get hutatsuAccount => 'Conta Hutatsu';

  @override
  String get accountSyncCollectionsSubtitle =>
      'Escolha o que sincroniza ou exclua do servidor';

  @override
  String get accountPairTvSubtitle =>
      'Entre em uma TV nesta conta com um código';

  @override
  String get accountExportSubtitle =>
      'Cópia JSON dos dados da sua conta, sem segredos';

  @override
  String get accountDeleteSubtitle =>
      'Exclua permanentemente a conta e os dados na nuvem';

  @override
  String get sourcePriorityDeadReason => 'não funcionou recentemente';

  @override
  String sourcePriorityPlayedTimes(int count) {
    return 'reproduzido $count vezes';
  }

  @override
  String get sourcePrioritySlow => 'lento';

  @override
  String get sourcePriorityMoveFootnote =>
      'Mova uma fonte para mantê-la onde você a colocou. Todo o resto é ordenado pelo que realmente funcionou para você. Um título fixado na sua própria tela de Detalhes ignora esta lista.';

  @override
  String get sourcePriorityDragFootnote =>
      'Arraste uma fonte para mantê-la onde você a colocou. Todo o resto é ordenado pelo que realmente funcionou para você. Um título fixado na sua própria tela de Detalhes ignora esta lista.';

  @override
  String get sourcePriorityTryTopPrefix => 'Tente as ';

  @override
  String get sourcePrioritySourceSingular => ' fonte principais';

  @override
  String get sourcePrioritySourcePlural => ' fontes principais';

  @override
  String get sourcePriorityTryFewer => 'Tentar menos fontes';

  @override
  String get sourcePriorityTryMore => 'Tentar mais fontes';

  @override
  String get sourcePriorityAutoResolveNote =>
      'O Auto Resolve tenta na ordem e para na primeira que tem o título. Menos significa que Reproduzir começa mais cedo quando nenhuma tem.';

  @override
  String get sourcePriorityUnpinAll => 'Desafixar tudo';

  @override
  String get sourcePriorityNoSources => 'Nenhuma fonte instalada';

  @override
  String get sourcePriorityStopsHereMove =>
      'O Auto Resolve para aqui · mova uma para cima para usá-la';

  @override
  String get sourcePriorityStopsHereDrag =>
      'O Auto Resolve para aqui · arraste uma para cima para usá-la';

  @override
  String sourcePriorityMoveUp(String name) {
    return 'Mover $name para cima';
  }

  @override
  String sourcePriorityMoveDown(String name) {
    return 'Mover $name para baixo';
  }

  @override
  String get authVerificationMisconfigured =>
      'A verificação de início de sessão não está configurada corretamente';

  @override
  String get authLoadSignInOptionsFailed =>
      'Não foi possível carregar as opções de início de sessão. Verifique a ligação e tente novamente.';

  @override
  String get authCheckEmailConfirm =>
      'Verifique o seu e-mail para confirmar a conta e depois inicie sessão.';

  @override
  String get authTooManyResetEmails =>
      'Demasiados e-mails de reposição. Tente novamente mais tarde.';

  @override
  String get authResetEmailFailed =>
      'Não foi possível enviar o e-mail de reposição';

  @override
  String get authConfirmEmailFirst =>
      'Confirme primeiro o seu e-mail e depois inicie sessão.';

  @override
  String get authReconnectNewServer =>
      'Não foi possível iniciar sessão. Se é a primeira vez no novo servidor, crie a conta novamente.';

  @override
  String get authAccountMayExist =>
      'Já pode existir uma conta com este e-mail. Tente iniciar sessão.';

  @override
  String get authChooseStrongerPassword =>
      'Escolha uma palavra-passe mais forte.';

  @override
  String get settingsWatchTracking => 'Acompanhamento de visualização';

  @override
  String get settingsActivitySharing => 'Compartilhamento de atividade';

  @override
  String get settingsDiscordPresenceSubtitle =>
      'Mostrar o que você está assistindo no Discord';

  @override
  String get contentWarningsTitle => 'Avisos de conteúdo';

  @override
  String get contentWarningsSubtitle =>
      'Um cartão curto (violência, palavrões…) quando um filme ou série começa. Consulta um site comunitário gratuito usando apenas o id IMDb do título';

  @override
  String get watchPartyPresenceSubtitle =>
      'Mostrar-me assistindo em watch parties (desligado por padrão)';

  @override
  String get discordLoginIncomplete =>
      'Não foi possível concluir o login do Discord. Tente novamente.';

  @override
  String get discordLoginFailed => 'Falha no login do Discord';

  @override
  String trackerAutoSyncBlurb(String name) {
    return 'Quando você começa um anime, ele é marcado como Assistindo, cada episódio concluído atualiza a contagem e o status definido em um título é enviado para $name. Somente anime.';
  }

  @override
  String get authGifTooLarge =>
      'Este GIF é grande demais para otimizar com segurança. Tente um arquivo menor.';

  @override
  String get authGifReadFailed => 'Não foi possível ler esse arquivo GIF.';

  @override
  String get readerLeftToRight => 'Esquerda para direita';

  @override
  String get readerRightToLeft => 'Direita para esquerda';

  @override
  String get readerFitContain => 'Conter';

  @override
  String get readerFitWidth => 'Largura';

  @override
  String get readerFitHeight => 'Altura';

  @override
  String get readerFitOriginal => 'Original';

  @override
  String get readerFitSmart => 'Inteligente';

  @override
  String get readerColorBlack => 'Preto';

  @override
  String get readerColorWhite => 'Branco';

  @override
  String get readerColorGray => 'Cinza';

  @override
  String get readerColorSepia => 'Sépia';

  @override
  String get readerColorDark => 'Escuro';

  @override
  String get readerColorPaper => 'Papel';

  @override
  String get readerFilterGrayscale => 'Escala de cinza';

  @override
  String get readerFilterInvert => 'Inverter';

  @override
  String get readerLandscape => 'Paisagem';

  @override
  String get readerFontSerif => 'Serif';

  @override
  String get authPhotoFromGallery => 'Foto da galeria';

  @override
  String get authAnimatedGifFile => 'Arquivo GIF animado';

  @override
  String get authAlreadyHaveAccount => 'Já tem uma conta?';

  @override
  String get authCouldNotRestoreNames =>
      'Não foi possível restaurar os dois nomes. Verifique sua conexão.';

  @override
  String authCouldNotOpenProviderSignIn(String provider) {
    return 'Não foi possível abrir o login do $provider. Verifique sua conexão e tente novamente.';
  }

  @override
  String get authCouldNotLoadOtherSignIn =>
      'Não foi possível carregar outras opções de login.';

  @override
  String get authOrContinueWith => 'ou continue com';

  @override
  String get authLibraryBackupIncomplete =>
      'Backup da biblioteca incompleto. Tente novamente.';

  @override
  String get authLibrarySyncIncomplete =>
      'Sincronização da biblioteca incompleta. Tente novamente.';

  @override
  String authSessionExpiredReconnect(String account) {
    return 'Sua sessão expirou. Digite sua senha para reconectar $account e sincronizar sua biblioteca.';
  }

  @override
  String get authConnectionReady => 'Conexão pronta';

  @override
  String get authCheckingConnection => 'Verificando a conexão';

  @override
  String get authAllSetWelcomeBack => 'Tudo pronto. Bem-vindo de volta!';

  @override
  String get authCouldntFinishConnecting =>
      'Não foi possível concluir a conexão';

  @override
  String get authGettingThingsReady => 'Preparando tudo…';

  @override
  String get authSavedDataStillHere =>
      'Seus dados salvos ainda estão aqui. Tente novamente quando estiver online.';

  @override
  String get authAccountListsStay =>
      'Sua conta e suas listas continuam com você.';

  @override
  String get authTrackerConnectStartFailed =>
      'Não foi possível iniciar. Tente novamente.';

  @override
  String get authTrackerConnectReadFailed =>
      'Não foi possível ler o rastreador. Tente novamente.';

  @override
  String get authCompleteSignInFailed =>
      'Não foi possível concluir o login. Obtenha um novo código e tente novamente.';

  @override
  String get foreignImportUnavailableNoProfile =>
      'Indisponível até um perfil ser carregado; perfis de convidado não podem importar';

  @override
  String get foreignImportUnavailableIncognito =>
      'Indisponível enquanto o modo incógnito estiver ativado';

  @override
  String get foreignImportSubtitleKidsBlocked =>
      'Pré-visualização primeiro; entradas para adultos ou sem classificação permanecem bloqueadas em perfis infantis';

  @override
  String get foreignImportSubtitleToggleOff =>
      'Pré-visualização primeiro; entradas para adultos ou sem classificação permanecem bloqueadas até um interruptor 18+ em Privacidade estar ativado';

  @override
  String get foreignImportSubtitleToggleOn =>
      'Pré-visualização primeiro; entradas para adultos podem ser adicionadas porque um interruptor 18+ está ativado';

  @override
  String get backupFileTooLargeToImport =>
      'Esse arquivo é grande demais para importar.';

  @override
  String get backupCouldNotReadThatFile => 'Não foi possível ler esse arquivo.';

  @override
  String get importFromAnotherAppQuestion => 'Importar de outro aplicativo?';

  @override
  String get importFromAnotherApp => 'Importar de outro aplicativo';

  @override
  String get addEntriesLabel => 'Adicionar entradas';

  @override
  String foreignImportPreviewCounts(
    int entries,
    int duplicates,
    int invalid,
    int unsupported,
    int blocked,
    int total,
  ) {
    return '$entries entradas prontas para adicionar.\n$duplicates duplicadas, $invalid inválidas, $unsupported catálogo não suportado, $blocked bloqueadas pelo bloqueio do perfil de $total vistas.';
  }

  @override
  String get backupProfileChangedPreviewAgain =>
      'O perfil mudou; pré-visualize o arquivo novamente.';

  @override
  String get importWasNotApplied => 'A importação não foi aplicada.';

  @override
  String foreignImportAddedReport(int added, int alreadyPresent, int blocked) {
    return 'Adicionadas $added, já presentes $alreadyPresent, bloqueadas $blocked.';
  }

  @override
  String get restoreStremioAddonsFailed =>
      'Não foi possível restaurar os complementos do Stremio. Os complementos atuais foram mantidos.';

  @override
  String get restoreSourcesLockedFailed =>
      'Este perfil usa as fontes do perfil principal.';

  @override
  String get restoreSubscribedShowFailed => 'Um programa assinado';

  @override
  String get restoreDeletedNotificationFailed => 'Uma notificação excluída';

  @override
  String get restoreNotificationFailed => 'Uma notificação';

  @override
  String get restoreProfileSourceListsFailed => 'Listas de fontes do perfil';

  @override
  String restoreSourceReposFailed(String name) {
    return 'Repositórios $name';
  }

  @override
  String restoreSourceRepoFailed(String name, String detail) {
    return 'Repositório $name: $detail';
  }

  @override
  String restoreProviderRepoFailed(String detail) {
    return 'Repositório do provedor: $detail';
  }

  @override
  String restoreSourceRepositoryFailed(String name, String detail) {
    return 'Repositório $name: $detail';
  }

  @override
  String restoreSourceExtensionFailed(String name, String detail) {
    return 'Extensão $name: $detail';
  }

  @override
  String restoreSourceScraperFailed(String name, String detail) {
    return 'Scraper $name: $detail';
  }

  @override
  String restoreSourceExtensionUnclaimedFailed(String name, String detail) {
    return 'Extensão $name: $detail (o perfil não reivindicou este repositório)';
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
    return 'Fonte de novel: $detail';
  }

  @override
  String restoreProviderFailed(String detail) {
    return 'Provedor: $detail';
  }

  @override
  String restoreSmartCollectionsRefused(int imported, int refused) {
    return 'Coleções inteligentes: $imported restauradas, $refused recusadas (outro perfil, corrompidas ou acima do limite).';
  }

  @override
  String get stremioInstallInvalidUrl => 'URL de complemento inválida';

  @override
  String get stremioInstallUrlScheme =>
      'A URL do complemento deve começar com http:// ou https://';

  @override
  String get stremioInstallAlreadyInstalled =>
      'O complemento já está instalado';

  @override
  String get stremioInstallCatalogueUnavailable =>
      'O catálogo está indisponível';

  @override
  String get stremioInstallManifestIdentityChanged =>
      'Este complemento agora indica uma identidade diferente. Reconfigure-o ou remova-o em Fontes.';

  @override
  String get stremioInstallManifestRefreshFailed =>
      'Não foi possível atualizar o manifesto deste complemento.';

  @override
  String get stremioInstallAddonNotInstalled =>
      'O complemento não está instalado';

  @override
  String get stremioInstallAddonUrlUnavailable =>
      'A URL do complemento está indisponível';

  @override
  String get stremioInstallSecureStorageUnavailable =>
      'O armazenamento seguro está indisponível';

  @override
  String get stremioInstallAddonNoLongerAvailable =>
      'O complemento não está mais disponível';

  @override
  String get stremioInstallCatalogueNoLongerAvailable =>
      'O catálogo não está mais disponível';

  @override
  String get stremioInstallGenreNoLongerAvailable =>
      'O género não está mais disponível';

  @override
  String get stremioInstallAddonChangedWhileLoading =>
      'O complemento mudou durante o carregamento';

  @override
  String get stremioInstallTitleUnavailable => 'O título está indisponível';

  @override
  String get stremioInstallConfigurationSwitchFailed =>
      'Não foi possível mudar a configuração do complemento';

  @override
  String get stremioInstallConfigurationChangedRetry =>
      'A configuração do complemento mudou; tente novamente';

  @override
  String get stremioInstallInvalidConfiguration =>
      'Configuração de complemento inválida';

  @override
  String get stremioInstallConfigurationSaveFailed =>
      'Não foi possível guardar a configuração do complemento';

  @override
  String get stremioInstallRequestFailed =>
      'Falha na solicitação do complemento';

  @override
  String get novelTranslationTitle => 'Tradução do romance';

  @override
  String get novelTranslationChapterAction => 'Traduzir capítulo';

  @override
  String get novelTranslationSelectionAction => 'Traduzir seleção';

  @override
  String get novelTranslationNoTargetLanguage =>
      'Escolha primeiro um idioma de destino nas configurações de tradução.';

  @override
  String get novelTranslationSurfaceDisabled =>
      'A tradução do romance está desativada nas configurações de tradução.';

  @override
  String get novelTranslationEmptyText => 'Não há texto para traduzir.';

  @override
  String get novelTranslationProviderError =>
      'O provedor não conseguiu traduzir este texto. Verifique sua conexão e a configuração do provedor.';

  @override
  String get novelTranslationTruncated =>
      'Apenas o início deste capítulo foi traduzido porque ele é muito longo.';

  @override
  String get translationSection => 'Tradução';

  @override
  String get translationSourceLanguage => 'Idioma de origem';

  @override
  String get translationTargetLanguage => 'Idioma de destino';

  @override
  String get translationProvider => 'Provedor online';

  @override
  String get translationInvalidInstanceUrl =>
      'Insira uma URL de instância válida (https://…) ou deixe-a vazia.';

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
      'Aplica-se apenas a esta fonte, para todos os perfis neste dispositivo. Repor volta aos padrões da fonte.';

  @override
  String get sourcePrefsScope =>
      'Guardado por esta fonte e partilhado por todos os perfis neste dispositivo.';

  @override
  String get couldNotLoadSourceSettings =>
      'Não foi possível carregar as definições desta fonte. Verifique se a fonte está ativada e tente novamente.';

  @override
  String get sourceSettingsSaveFailed =>
      'Não foi possível guardar as definições desta fonte. Tente novamente.';

  @override
  String get sourceSettingsCheckFailed =>
      'Não foi possível verificar as definições desta fonte. Toque para tentar novamente.';

  @override
  String nSelected(int count) {
    return '$count selecionados';
  }

  @override
  String get linkCopied => 'Link copiado';

  @override
  String get shareIncognitoWarning =>
      'O modo anônimo está ativado — este link sai do app mesmo assim.';

  @override
  String bulkMarkAborted(int count) {
    return 'Parou no meio — o perfil mudou, $count marcados';
  }
}
