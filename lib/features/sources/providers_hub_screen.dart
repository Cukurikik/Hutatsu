import 'dart:io';

import 'package:flutter/material.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';
import '../../core/ui/settings_widgets.dart';

import '../../core/app_mode.dart';
import '../../core/di/injector.dart';
import '../../core/lnreader/lnreader_manager.dart';
import '../../core/mangayomi/mangayomi_manager.dart';
import '../../core/mihon/mihon_manager.dart';
import '../../core/tsundoku/tsundoku_manager.dart';
import '../../core/ireader/ireader_manager.dart';
import '../../core/kotatsu/kotatsu_manager.dart';
import '../../core/models/provider_info.dart';
import '../../core/provider/cloudstream_provider.dart';
import '../../core/provider/provider_manager.dart';
import '../../core/provider/provider_registry.dart';
import '../../core/nuvio/nuvio_manager.dart';
import '../../core/seanime/seanime_manager.dart';
import '../../core/shosetsu/shosetsu_manager.dart';
import '../../core/hayase/hayase_manager.dart';
import '../../core/echo/echo_manager.dart';
import '../../core/stremio/stremio_manager.dart';
import '../../core/stremio/stremio_ref.dart';
import '../../core/provider/provider_repo_registry.dart';
import '../../core/state/active_source_cubit.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_back_button.dart';
import '../../core/tv/tv_list_focusable.dart';
import '../../core/ui/source_switcher.dart';
import 'bloc/sources_state.dart';
import 'nuvio_sources_screen.dart';
import 'seanime_sources_screen.dart';
import 'hayase_sources_screen.dart';
import 'echo_sources_screen.dart';
import 'hutatsu_plugin_index_hub_screen.dart';
import 'hutatsu_plugin_index_hub_wiring.dart';
import 'hutatsu_site_ext_screen.dart';
import 'hutatsu_site_ext_wiring.dart';
import '../../core/hutatsu_site_ext/hutatsu_site_ext.dart';
import 'managed_extension_catalog_screen.dart';
import '../plugins/plugins_screen.dart';
import 'source_health_dashboard_screen.dart';
import 'source_health_screen.dart';
import 'source_priority_screen.dart';
import 'source_setup_wizard_screen.dart';
import 'cloudflare_ext_catalog_wiring.dart';
import 'shosetsu_sources_screen.dart';
import 'tsundoku_sources_screen.dart';
import 'ireader_sources_screen.dart';
import 'kotatsu_sources_screen.dart';
import 'managed_extensions_phone_wiring.dart';
import 'managed_extensions_tv_wiring.dart';
import 'declarative_extension_hub_wiring.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

const Widget _kChevron = Icon(
  Icons.chevron_right_rounded,
  color: AppColors.textTertiary,
  size: 22,
);

/// Providers hub — lists the three provider ecosystems (Hutatsu always,
/// CloudStream/Aniyomi on Android only), each row pushing its dedicated
/// ecosystem screen (Tasks 1-3). Stateful only so counts refresh when the
/// user returns from an ecosystem screen (install/remove there is reflected
/// here without re-entering the hub).
///
/// Reached via `SourcesScreen` — the single "Ekstensi & Sumber" door in
/// Settings (wilayah B, 27 Des), on both phone and TV. The surface speaks
/// plain language ("Tambah sumber", brand rows); developer terms
/// (Ekstensi Terkelola / Katalog Paket / Ekstensi per Situs / Plugin /
/// Prioritas Sumber / Dasbor kesehatan sumber) live in the "Lanjutan"
/// section at the bottom. No feature was removed, only regrouped.
class ProvidersHubScreen extends StatefulWidget {
  const ProvidersHubScreen({super.key});

  @override
  State<ProvidersHubScreen> createState() => _ProvidersHubScreenState();
}

class _ProvidersHubScreenState extends State<ProvidersHubScreen> {
  Future<void> _openRoute(
    Future<void> Function(NavigatorState nav) push,
  ) async {
    await push(Navigator.of(context));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return sl<AppMode>().isTv ? const _HubTvView() : _HubPhoneView(open: _openRoute);
  }
}

// ---------------------------------------------------------------------------
// Phone
// ---------------------------------------------------------------------------

class _HubPhoneView extends StatelessWidget {
  const _HubPhoneView({required this.open});
  final void Function(Future<void> Function(NavigatorState nav) push) open;

  @override
  Widget build(BuildContext context) {
    final mangayomi = sl.isRegistered<MangayomiManager>()
        ? sl<MangayomiManager>()
        : null;
    // Recompute the counts live when a source is installed / enabled / updated
    // while the hub is open (CS + Aniyomi managers are ChangeNotifiers). The
    // Hutatsu registry isn't a Listenable, but it can only be mutated from its
    // own screen, so its count refreshes on navigation back here anyway.
    return ListenableBuilder(
      listenable: Listenable.merge([
        sl<CloudStreamManager>(),
        sl<AniyomiManager>(),
        sl<MihonManager>(),
        if (sl.isRegistered<TsundokuManager>()) sl<TsundokuManager>(),
        if (sl.isRegistered<IReaderManager>()) sl<IReaderManager>(),
        if (sl.isRegistered<KotatsuManager>()) sl<KotatsuManager>(),
        ?mangayomi,
        if (sl.isRegistered<StremioManager>()) sl<StremioManager>(),
        if (sl.isRegistered<NuvioManager>()) sl<NuvioManager>(),
        if (sl.isRegistered<SeanimeManager>()) sl<SeanimeManager>(),
        if (sl.isRegistered<ShosetsuManager>()) sl<ShosetsuManager>(),
        if (sl.isRegistered<HayaseManager>()) sl<HayaseManager>(),
        if (sl.isRegistered<EchoManager>()) sl<EchoManager>(),
      ]),
      builder: (context, _) => _body(context, mangayomi),
    );
  }

  Widget _body(BuildContext context, MangayomiManager? mangayomi) {
    final hutatsuCount = sl<ProviderRegistry>().getAll().length;
    final showCs = Platform.isAndroid;
    final showAniyomi = Platform.isAndroid;
    // Mihon (manga extensions) boot-loads the same way Aniyomi does — the
    // load step is Android-only (M7) — so the row is gated identically.
    final showMihon = Platform.isAndroid;
    final showTsundoku =
        Platform.isAndroid && sl.isRegistered<TsundokuManager>();
    final showIReader =
        Platform.isAndroid && sl.isRegistered<IReaderManager>();
    final showKotatsu =
        Platform.isAndroid && sl.isRegistered<KotatsuManager>();
    // LNReader (novel sources) is a JS provider, same as Hutatsu — no
    // platform gate needed. Gated on registration instead, so a minimal-GetIt
    // test that never registers LnReaderManager doesn't crash reading it,
    // same purpose the Mihon platform check serves.
    final showLnReader = sl.isRegistered<LnReaderManager>();

    final csGroups = sl<CloudStreamManager>().repoGroups;
    final csInstalled = csGroups.fold<int>(0, (s, g) => s + g.sources.length);
    final csRepos = csGroups.length;
    final aniCount = sl<AniyomiManager>().all.length;
    final mihonCount = sl<MihonManager>().all.length;
    final tsundokuCount = showTsundoku ? sl<TsundokuManager>().all.length : 0;
    final ireaderCount = showIReader ? sl<IReaderManager>().all.length : 0;
    final kotatsuCount = showKotatsu ? sl<KotatsuManager>().all.length : 0;
    final lnrCount = showLnReader
        ? sl<LnReaderManager>().installedSources.length
        : 0;
    final mangayomiCount = mangayomi?.installed.length ?? 0;

    // Read-only pending-update counts. Hutatsu reuses SourcesState's own
    // installed-vs-manifest comparison (same result the Hutatsu screen shows);
    // CS/Aniyomi/Mihon expose an aggregate updateCount. Nothing is fetched or
    // mutated.
    final zUpdates = SourcesState(
      installed: sl<ProviderRegistry>().getAll(),
      repos: sl<ProviderReposRegistry>().getAll(),
    ).updatableKeys.length;
    final csUpdates = showCs ? sl<CloudStreamManager>().updateCount : 0;
    final aniUpdates = showAniyomi ? sl<AniyomiManager>().updateCount : 0;
    final mihonUpdates = showMihon ? sl<MihonManager>().updateCount : 0;
    final tsundokuUpdates =
        showTsundoku ? sl<TsundokuManager>().updateCount : 0;
    final ireaderUpdates =
        showIReader ? sl<IReaderManager>().updateCount : 0;
    final kotatsuUpdates =
        showKotatsu ? sl<KotatsuManager>().updateCount : 0;
    // Ronde 55: LNReader count comes from catalogues already
    // fetched/recorded; opening the hub fetches nothing.
    final lnrUpdates =
        showLnReader ? sl<LnReaderManager>().updateCount : 0;
    final totalUpdates =
        zUpdates +
        csUpdates +
        aniUpdates +
        mihonUpdates +
        tsundokuUpdates +
        ireaderUpdates +
        kotatsuUpdates +
        lnrUpdates;

    final total =
        hutatsuCount +
        (showCs ? csInstalled : 0) +
        (showAniyomi ? aniCount : 0) +
        (showMihon ? mihonCount : 0) +
        tsundokuCount +
        ireaderCount +
        kotatsuCount +
        (showLnReader ? lnrCount : 0) +
        mangayomiCount;
    final ecoCount =
        1 + (showCs ? 1 : 0) + (showAniyomi ? 1 : 0) + (showMihon ? 1 : 0);

    final activeId = sl<ActiveSourceCubit>().state;
    final activeName = activeId.isEmpty
        ? context.l10n.subtitleOutlineNone
        : _activeSourceLabel(EntityId(activeId));
    final activeIsCs = activeId.startsWith('cs:');
    final activeIsAni = activeId.startsWith('ani:');
    final activeIsMihon = activeId.startsWith('mihon:');
    final activeIsLnReader = activeId.startsWith('lnr:');
    final activeIsTsundoku = activeId.startsWith('tsun:');
    final activeIsIReader = activeId.startsWith('iread:');
    final activeIsKotatsu = activeId.startsWith('kota:');
    final activeIsMangayomi = activeId.startsWith('mg:');
    final activeIsNuvio = activeId.startsWith('nuvio:');
    final activeIsSeanime = activeId.startsWith('seanime:');
    final activeIsShosetsu = activeId.startsWith('shos:');
    final activeIsHayase = activeId.startsWith('hayase:');
    final activeIsHutatsu =
        activeId.isNotEmpty &&
        !activeIsCs &&
        !activeIsAni &&
        !activeIsMihon &&
        !activeIsTsundoku &&
        !activeIsIReader &&
        !activeIsKotatsu &&
        !activeIsLnReader &&
        !activeIsMangayomi &&
        !activeIsNuvio &&
        !activeIsSeanime &&
        !activeIsShosetsu &&
        !activeIsHayase;

    // Manga/novel sources are also Hutatsu JS providers under the hood, but
    // get their own hub entry (Task E3) so reading sources read as visibly
    // separate from streaming. sourceTypeOf is the app's one ProviderType
    // resolver (core/ui/source_switcher.dart) — reused rather than
    // re-deriving a manga/novel check here.
    bool isReadingType(ProviderType t) =>
        t == ProviderType.manga || t == ProviderType.novel;
    // Still needed after the Hutatsu reading row was dropped: a JS reading
    // source can still be installed and active, and the Hutatsu STREAMING row
    // must not light up as ACTIVE when it is.
    final activeIsReading =
        activeIsHutatsu && isReadingType(sourceTypeOf(EntityId(activeId)));

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: settingsAppBar('Ekstensi & Sumber'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          _HubHeader(
            total: total,
            // +1 for the always-shown Manga & Novel row — not a separate
            // ecosystem count (ecoCount itself is untouched, still just
            // Hutatsu/CS/Aniyomi/Mihon), just the header copy matching
            // what's on screen.
            ecoCount: ecoCount + (mangayomi == null ? 0 : 1),
            activeName: activeName,
            totalUpdates: totalUpdates,
          ),
          const SizedBox(height: 24),
          _EcoRow(
            icon: Icons.extension_rounded,
            title: 'Tambah sumber',
            desc: 'Pilih sumber anime, film, manga & novel siap pakai',
            info: 'Sumber resmi & komunitas · tinggal pasang',
            active: false,
            updateCount: 0,
            onTap: () => open(
              (nav) => nav.push<void>(
                MaterialPageRoute(
                  builder: (_) => const ManagedExtensionCatalogScreen(),
                ),
              ),
            ),
          ),
          const SizedBox(height: 28),
          if (mangayomi != null) ...[
            const _SectionLabel('SEMUA'),
            const SizedBox(height: 12),
            _EcoRow(
              icon: Icons.extension_rounded,
              title: 'Mangayomi',
              desc: 'Sumber tontonan, manga, dan novel',
              info:
                  '$mangayomiCount sumber · ${mangayomi.repositories.length} repositori',
              active: activeIsMangayomi,
              updateCount: mangayomi.updateCount,
              onTap: () => open((nav) => nav.pushMangayomiSources<void>()),
            ),
            const SizedBox(height: 28),
          ],
          const _SectionLabel('TONTONAN'),
          const SizedBox(height: 12),
          _EcoRow(
            icon: Icons.dns_rounded,
            title: context.l10n.hutatsu,
            desc: 'Sumber bawaan Hutatsu',
            info: '$hutatsuCount sumber',
            // Reading sources are Hutatsu providers too (activeIsHutatsu
            // alone doesn't distinguish), so exclude them here — the Manga &
            // Novel row owns the badge when a reading source is active. When
            // the active source is anime/movie, activeIsReading is false and
            // this is byte-identical to plain activeIsHutatsu, as before.
            active: activeIsHutatsu && !activeIsReading,
            updateCount: zUpdates,
            onTap: () => open((nav) => nav.pushHutatsuSources<void>()),
          ),
          const SizedBox(height: 12),
          if (sl.isRegistered<StremioManager>()) ...[
            const SizedBox(height: 12),
            _EcoRow(
              icon: Icons.movie_filter_outlined,
              title: 'Stremio',
              desc: 'Sumber tontonan & subtitle dari Stremio',
              info:
                  '${sl<StremioManager>().installations.length} sumber',
              active: activeId == stremioSourceId,
              updateCount: 0,
              onTap: () => open((nav) => nav.pushStremioSources<void>()),
            ),
          ],
          if (sl.isRegistered<NuvioManager>()) ...[
            const SizedBox(height: 12),
            _EcoRow(
              icon: Icons.extension_outlined,
              title: 'Nuvio',
              desc: 'Sumber film & acara TV dari Nuvio',
              info:
                  '${sl<NuvioManager>().activeScrapers.length} sumber · '
                  '${sl<NuvioManager>().repos.length} repositori',
              active: activeId.startsWith('nuvio:'),
              updateCount: 0,
              onTap: () => open(
                (nav) => nav.push<void>(
                  MaterialPageRoute(
                    builder: (_) => const NuvioSourcesScreen(),
                  ),
                ),
              ),
            ),
          ],
          if (sl.isRegistered<SeanimeManager>()) ...[
            const SizedBox(height: 12),
            _EcoRow(
              icon: Icons.extension_outlined,
              title: 'Seanime',
              desc: 'Sumber tontonan & manga dari Seanime',
              info:
                  '${sl<SeanimeManager>().activeExtensions.length} sumber · '
                  '${sl<SeanimeManager>().repos.length} repositori',
              active: activeId.startsWith('seanime:'),
              updateCount: 0,
              onTap: () => open(
                (nav) => nav.push<void>(
                  MaterialPageRoute(
                    builder: (_) => const SeanimeSourcesScreen(),
                  ),
                ),
              ),
            ),
          ],
          if (sl.isRegistered<ShosetsuManager>()) ...[
            const SizedBox(height: 12),
            _EcoRow(
              icon: Icons.menu_book_outlined,
              title: 'Shosetsu',
              desc: 'Sumber novel dari Shosetsu',
              info:
                  '${sl<ShosetsuManager>().activeExtensions.length} sumber · '
                  '${sl<ShosetsuManager>().repos.length} repositori',
              active: activeId.startsWith('shos:'),
              updateCount: 0,
              onTap: () => open(
                (nav) => nav.push<void>(
                  MaterialPageRoute(
                    builder: (_) => const ShosetsuSourcesScreen(),
                  ),
                ),
              ),
            ),
          ],
          if (sl.isRegistered<HayaseManager>()) ...[
            const SizedBox(height: 12),
            _EcoRow(
              icon: Icons.swap_horiz_rounded,
              title: 'Hayase',
              desc: Platform.isAndroid
                  ? 'Sumber torrent (peer-to-peer)'
                  : 'Sumber torrent (khusus Android)',
              info:
                  '${sl<HayaseManager>().activeExtensions.length} sumber · '
                  '${sl<HayaseManager>().repos.length} repositori',
              active: activeId.startsWith('hayase:'),
              updateCount: 0,
              onTap: () => open(
                (nav) => nav.push<void>(
                  MaterialPageRoute(
                    builder: (_) => const HayaseSourcesScreen(),
                  ),
                ),
              ),
            ),
          ],
          if (sl.isRegistered<EchoManager>()) ...[
            const SizedBox(height: 12),
            _EcoRow(
              icon: Icons.music_note_outlined,
              title: 'Echo',
              desc: Platform.isAndroid
                  ? context.l10n.echoMusicExtensions
                  : context.l10n.echoMusicExtensionsAndroidOnly,
              info:
                  '${sl<EchoManager>().activeExtensions.length} sumber · '
                  '${sl<EchoManager>().repos.length} repositori',
              active: false,
              updateCount: 0,
              onTap: () => open(
                (nav) => nav.push<void>(
                  MaterialPageRoute(
                    builder: (_) => const EchoSourcesScreen(),
                  ),
                ),
              ),
            ),
          ],
          if (showCs) ...[
            const SizedBox(height: 12),
            _EcoRow(
              icon: Icons.extension_outlined,
              title: context.l10n.cloudStream,
              desc: 'Sumber tontonan dari CloudStream',
              info:
                  '$csInstalled sumber · $csRepos repositori',
              active: activeIsCs,
              updateCount: csUpdates,
              onTap: () => open((nav) => nav.pushCloudstreamSources<void>()),
            ),
          ],
          if (showAniyomi) ...[
            const SizedBox(height: 12),
            _EcoRow(
              icon: Icons.movie_filter_outlined,
              title: context.l10n.aniyomi,
              desc: 'Sumber anime dari Aniyomi',
              info: '$aniCount sumber',
              active: activeIsAni,
              updateCount: aniUpdates,
              onTap: () => open((nav) => nav.pushAniyomiSources<void>()),
            ),
          ],
          // Reading ecosystems live under their own header so a manga/novel
          // source never reads as a streaming one. Mihon (manga) and LNReader
          // (novel) sit side by side here — the Hutatsu reading row was
          // dropped because those JS sources are search-only (no
          // popular/latest), which left Home with nothing to render.
          //
          // Guarded on showMihon || showLnReader: Mihon is Android-only and
          // LNReader is gated on registration (see showLnReader above), so
          // the header only renders when at least one row will follow it —
          // otherwise off-Android it would show as a header with no rows.
          if (showMihon ||
              showLnReader ||
              showTsundoku ||
              showIReader ||
              showKotatsu) ...[
            const SizedBox(height: 28),
            const _SectionLabel('MANGA & NOVEL'),
            const SizedBox(height: 12),
            if (showMihon)
              _EcoRow(
                icon: Icons.menu_book_outlined,
                title: context.l10n.mihon,
                desc: 'Sumber manga dari Mihon',
                info: '$mihonCount sumber',
                active: activeIsMihon,
                updateCount: mihonUpdates,
                onTap: () => open((nav) => nav.pushMihonSources<void>()),
              ),
            if (showTsundoku) ...[
              if (showMihon) const SizedBox(height: 12),
              _EcoRow(
                icon: Icons.menu_book_outlined,
                title: context.l10n.tsundoku,
                desc: 'Sumber novel dari Tsundoku',
                info: '$tsundokuCount sumber',
                active: activeIsTsundoku,
                updateCount: tsundokuUpdates,
                onTap: () => open(
                  (nav) => nav.push<void>(
                    MaterialPageRoute(
                      builder: (_) => const TsundokuSourcesScreen(),
                    ),
                  ),
                ),
              ),
            ],
            if (showIReader) ...[
              if (showMihon || showTsundoku) const SizedBox(height: 12),
              _EcoRow(
                icon: Icons.menu_book_outlined,
                title: context.l10n.ireader,
                desc: 'Sumber novel dari IReader',
                info: '$ireaderCount sumber',
                active: activeIsIReader,
                updateCount: ireaderUpdates,
                onTap: () => open(
                  (nav) => nav.push<void>(
                    MaterialPageRoute(
                      builder: (_) => const IReaderSourcesScreen(),
                    ),
                  ),
                ),
              ),
            ],
            if (showKotatsu) ...[
              if (showMihon || showTsundoku || showIReader)
                const SizedBox(height: 12),
              _EcoRow(
                icon: Icons.menu_book_outlined,
                title: context.l10n.kotatsu,
                desc: 'Sumber manga dari Kotatsu',
                info: '$kotatsuCount sumber',
                active: activeIsKotatsu,
                updateCount: kotatsuUpdates,
                onTap: () => open(
                  (nav) => nav.push<void>(
                    MaterialPageRoute(
                      builder: (_) => const KotatsuSourcesScreen(),
                    ),
                  ),
                ),
              ),
            ],
            if ((showMihon || showTsundoku || showIReader || showKotatsu) &&
                showLnReader)
              const SizedBox(height: 12),
            if (showLnReader)
              _EcoRow(
                icon: Icons.auto_stories_outlined,
                title: context.l10n.lnreader,
                desc: 'Sumber novel',
                info: '$lnrCount sumber',
                active: activeIsLnReader,
                updateCount: lnrUpdates,
                onTap: () => open((nav) => nav.pushLnreaderSources<void>()),
              ),
          ],
          const SizedBox(height: 28),
          const _SectionLabel('LANJUTAN'),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 4),
            child: Text(
              'Untuk pengguna mahir: katalog, plugin, urutan '
              'sumber, dan pemeriksaan kesehatan sumber.',
              style: AppText.caption,
            ),
          ),
          const SizedBox(height: 12),
          _EcoRow(
            icon: Icons.extension_rounded,
            title: 'Ekstensi Terkelola',
            desc: 'Katalog deklaratif resmi dan komunitas',
            info: 'Resmi dikelola otomatis · komunitas '
                'belum terverifikasi',
            active: false,
            updateCount: 0,
            onTap: () => open(
              (nav) => nav.push<void>(
                MaterialPageRoute(
                  builder: (_) =>
                      declarativeExtensionHubScreen(),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _EcoRow(
            icon: Icons.extension_rounded,
            title: context.l10n.managedExtTitle,
            desc: context.l10n.managedExtOfficialSection,
            info: managedExtensionsPhoneHubSubtitle(
              context.l10n,
              managedExtensionsPhoneGate(),
              managedExtensionsPhoneCatalogSnapshot(),
            ),
            active: false,
            updateCount: 0,
            onTap: () => open(
              (nav) => nav.push<void>(managedExtensionsPhoneRoute()),
            ),
          ),
          const SizedBox(height: 12),
          _EcoRow(
            icon: Icons.inventory_2_outlined,
            title: 'Katalog Paket Hutatsu',
            desc: 'Index Cloudflare terverifikasi tanda tangan Ed25519',
            info: 'Kandidat bawaan ditandai · pasang belum tersedia',
            active: false,
            updateCount: 0,
            onTap: () => open(
              (nav) => nav.push<void>(
                MaterialPageRoute(
                  builder: (_) => cloudflareExtCatalogScreen(),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _EcoRow(
            icon: Icons.extension_outlined,
            title: 'Ekstensi per Situs',
            desc: 'Katalog resmi anime, donghua, film, dan drakor',
            info: '${hutatsuSiteExtCatalog().length} situs',
            active: false,
            updateCount: 0,
            onTap: () => open(
              (nav) => nav.push<void>(
                MaterialPageRoute(
                  builder: (_) => HutatsuSiteExtScreen(
                    contextProvider: hutatsuSiteExtRealContext,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _EcoRow(
            icon: Icons.inventory_2_outlined,
            title: 'Katalog Ekstensi Terkelola',
            desc: 'Index resmi ekstensi, dikelola otomatis',
            info: 'Cache offline terakhir bagus',
            active: false,
            updateCount: 0,
            onTap: () => open(
              (nav) => nav.push<void>(
                MaterialPageRoute(
                  builder: (_) => HutatsuPluginIndexHubScreen(
                    isTv: false,
                    loader: hutatsuPluginIndexHub().load,
                    retryResults:
                        hutatsuPluginIndexHub().retryResults,
                    contextProvider: hutatsuPluginIndexHub().context,
                    // Komunitas: loader/installer hanya
                    // non-null sesudah sumber ekosistem +
                    // fetcher byte terdaftar di hub bersama;
                    // sebelumnya layar jujur belum terhubung.
                    // Pasang tetap ketukan eksplisit user,
                    // label belum terverifikasi.
                    communityLoader:
                        hutatsuPluginIndexHub().communityLoader,
                    communityInstaller: hutatsuPluginIndexHub()
                        .communityInstaller,
                    profileKeyProvider:
                        hutatsuPluginInstallRealProfileKey,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _EcoRow(
            icon: Icons.extension_outlined,
            title: 'Plugin',
            desc: 'Plugin deklaratif untuk pemutar, pembaca, dan lainnya',
            info: 'Lanjutan',
            active: false,
            updateCount: 0,
            onTap: () => open(
              (nav) => nav.push<void>(
                MaterialPageRoute(builder: (_) => const PluginsScreen()),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _EcoRow(
            icon: Icons.low_priority_rounded,
            title: 'Prioritas Sumber',
            desc: 'Urutan sumber yang dicoba lebih dulu',
            info: 'Lanjutan',
            active: false,
            updateCount: 0,
            onTap: () => open(
              (nav) => nav.push<void>(
                MaterialPageRoute(
                  builder: (_) => const SourcePriorityScreen(),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _EcoRow(
            icon: Icons.monitor_heart_outlined,
            title: 'Dasbor kesehatan sumber',
            desc: 'Status, latensi, dan terakhir kali tiap sumber bekerja',
            info: 'Lanjutan',
            active: false,
            updateCount: 0,
            onTap: () => open(
              (nav) => nav.push<void>(
                MaterialPageRoute(
                  builder: (_) => const SourceHealthDashboardScreen(),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _EcoRow(
            icon: Icons.health_and_safety_outlined,
            title: 'Status sumber',
            desc: 'Uji sumber mana yang masih bekerja',
            info: 'Lanjutan',
            active: false,
            updateCount: 0,
            onTap: () => open(
              (nav) => nav.push<void>(
                MaterialPageRoute(
                  builder: (_) => const SourceHealthScreen(),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _EcoRow(
            icon: Icons.checklist_rounded,
            title: 'Panduan penyiapan sumber',
            desc: 'Langkah awal memasang dan memeriksa sumber',
            info: 'Lanjutan',
            active: false,
            updateCount: 0,
            onTap: () => open(
              (nav) => nav.push<void>(
                MaterialPageRoute(
                  builder: (_) => const SourceSetupWizardScreen(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Small all-caps label that groups the ecosystem rows into Streaming vs
/// Manga & Novel. Uses the same [AppText.overline] the tracker sheet's section
/// labels use, so the hub matches the rest of the app.
class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(start: 4),
    child: Text(text, style: AppText.overline),
  );
}

/// Resolves an active-source id to its display name, mirroring the Settings
/// screen's `_activeLabel` (cs:/ani: prefixes route to their managers).
String _activeSourceLabel(EntityId id) {
  if (id.startsWith('cs:')) {
    return sl<CloudStreamManager>().get(SourceId(id))?.displayName ?? id;
  }
  if (id.startsWith('ani:')) {
    return sl<AniyomiManager>().get(SourceId(id))?.displayName ?? id;
  }
  if (id.startsWith('mihon:')) {
    return sl<MihonManager>().get(SourceId(id))?.displayName ?? id;
  }
  if (id.startsWith('tsun:')) {
    return sl.isRegistered<TsundokuManager>()
        ? sl<TsundokuManager>().get(SourceId(id))?.displayName ?? id
        : id;
  }
  if (id.startsWith('iread:')) {
    return sl.isRegistered<IReaderManager>()
        ? sl<IReaderManager>().get(SourceId(id))?.displayName ?? id
        : id;
  }
  if (id.startsWith('kota:')) {
    return sl.isRegistered<KotatsuManager>()
        ? sl<KotatsuManager>().get(SourceId(id))?.displayName ?? id
        : id;
  }
  if (id.startsWith('lnr:')) {
    return sl.isRegistered<LnReaderManager>()
        ? (sl<LnReaderManager>().metaFor(PluginId(id.substring(4)))?.name ?? id)
        : id;
  }
  final e = sl<ProviderRegistry>().entryFor(SourceId(id));
  if (e == null) return id;
  return e.displayName.isNotEmpty ? e.displayName : e.name;
}

/// Branded header — the app logo, the total source count and the currently
/// active source, so the screen opens with identity and real information.
class _HubHeader extends StatelessWidget {
  const _HubHeader({
    required this.total,
    required this.ecoCount,
    required this.activeName,
    required this.totalUpdates,
  });

  final int total;
  final int ecoCount;
  final String activeName;
  final int totalUpdates;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 54,
          height: 54,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: AppColors.surface2,
            borderRadius: BorderRadius.circular(15),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.asset('assets/brand/hutatsu-app-icon.png', fit: BoxFit.cover),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$total sumber siap dipakai',
                style: AppText.headline.copyWith(fontSize: 18),
              ),
              const SizedBox(height: 3),
              Text(
                '$ecoCount kelompok sumber · Aktif: $activeName',
                style: AppText.caption,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (totalUpdates > 0) ...[
                const SizedBox(height: 7),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.download_rounded,
                      color: AppColors.accent,
                      size: 15,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '$totalUpdates pembaruan tersedia',
                      style: AppText.caption.copyWith(
                        color: AppColors.accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// One ecosystem row — monochrome icon tile, title with an optional "Active"
/// tag, a description and a source/repo count line that gains an accent
/// "· N updates" note when that ecosystem has pending updates.
class _EcoRow extends StatelessWidget {
  const _EcoRow({
    required this.icon,
    required this.title,
    required this.desc,
    required this.info,
    required this.active,
    required this.updateCount,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String desc;
  final String info;
  final bool active;
  final int updateCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.surface2,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: AppColors.textSecondary, size: 24),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            style: AppText.headline,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (active) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.accent.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'AKTIF',
                              style: AppText.overline.copyWith(
                                color: AppColors.accent,
                                fontWeight: FontWeight.w700,
                                fontSize: 10,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(desc, style: AppText.caption),
                    const SizedBox(height: 7),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            info,
                            style: AppText.caption.copyWith(
                              color: AppColors.textTertiary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (updateCount > 0)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(start: 6),
                            child: Text(
                              '· $updateCount pembaruan',
                              style: AppText.caption.copyWith(
                                color: AppColors.accent,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              _kChevron,
            ],
          ),
        ),
      ),
    );
  }
}

String _csSubtitle() {
  final groups = sl<CloudStreamManager>().repoGroups;
  final installed = groups.fold<int>(0, (sum, g) => sum + g.sources.length);
  return '$installed terpasang · ${groups.length} repositori';
}

String _aniyomiSubtitle() {
  final installed = sl<AniyomiManager>().all.length;
  return '$installed terpasang';
}

// ---------------------------------------------------------------------------
// TV
// ---------------------------------------------------------------------------

class _HubTvView extends StatefulWidget {
  const _HubTvView();

  @override
  State<_HubTvView> createState() => _HubTvViewState();
}

class _HubTvViewState extends State<_HubTvView> {
  Future<void> _openRoute(
    Future<void> Function(NavigatorState nav) push,
  ) async {
    await push(Navigator.of(context));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final mangayomi = sl.isRegistered<MangayomiManager>()
        ? sl<MangayomiManager>()
        : null;
    // Same live-count listenables as the phone hub so install/enable on an
    // ecosystem screen is reflected when the user returns (and while this
    // route is still under the stack).
    return ListenableBuilder(
      listenable: Listenable.merge([
        sl<CloudStreamManager>(),
        sl<AniyomiManager>(),
        sl<MihonManager>(),
        if (sl.isRegistered<TsundokuManager>()) sl<TsundokuManager>(),
        if (sl.isRegistered<IReaderManager>()) sl<IReaderManager>(),
        if (sl.isRegistered<KotatsuManager>()) sl<KotatsuManager>(),
        ?mangayomi,
        if (sl.isRegistered<StremioManager>()) sl<StremioManager>(),
        if (sl.isRegistered<NuvioManager>()) sl<NuvioManager>(),
        if (sl.isRegistered<SeanimeManager>()) sl<SeanimeManager>(),
        if (sl.isRegistered<ShosetsuManager>()) sl<ShosetsuManager>(),
        if (sl.isRegistered<HayaseManager>()) sl<HayaseManager>(),
        if (sl.isRegistered<EchoManager>()) sl<EchoManager>(),
      ]),
      builder: (context, _) => _body(context, mangayomi),
    );
  }

  Widget _body(BuildContext context, MangayomiManager? mangayomi) {
    final hutatsuCount = sl<ProviderRegistry>().getAll().length;
    final showCs = Platform.isAndroid;
    final showAniyomi = Platform.isAndroid;
    final mangayomiCount = mangayomi?.installed.length ?? 0;
    var autofocusAssigned = false;

    Widget row({
      required IconData icon,
      required String title,
      required String subtitle,
      required VoidCallback onTap,
    }) {
      final autofocus = !autofocusAssigned;
      autofocusAssigned = true;
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TvListFocusable(
          autofocus: autofocus,
          semanticLabel: title,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                // Neutral tile, like the phone rows (UI-OWNER-DESIGNS C7):
                // icon tiles are surface2 + textSecondary; the accent is
                // reserved for state markers, not ecosystem branding.
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.surface2,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    icon,
                    color: AppColors.textSecondary,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title, style: AppText.headline),
                      const SizedBox(height: 3),
                      Text(subtitle, style: AppText.caption),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.textTertiary,
                  size: 22,
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Header (Back) and list are separate traversal groups so D-pad up from
    // the first ecosystem row lands on Back — not a stray focusable in the
    // title row — and down from Back enters the list at the autofocused row.
    // Mihon / LNReader stay phone-only (those screens have no TV branch).
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FocusTraversalGroup(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 48, 16),
                child: Row(
                  children: [
                    const TvBackButton(),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Text(
                        'Ekstensi & Sumber',
                        style: AppText.largeTitle,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: FocusTraversalGroup(
                child: ListView(
                  // Clip to the list's own box: the page is a little taller than
                  // the TV screen, so it scrolls, and unclipped rows slid over the
                  // header and hid Back and the title. The top/side padding
                  // leaves room for the focus ring instead.
                  padding: const EdgeInsets.fromLTRB(40, 12, 40, 48),
                  children: [
                    row(
                      icon: Icons.extension_rounded,
                      title: 'Tambah sumber',
                      subtitle:
                          'Pilih sumber anime, film, manga & novel siap pakai',
                      onTap: () => _openRoute(
                        (nav) => nav.push<void>(
                          MaterialPageRoute(
                            builder: (_) =>
                                const ManagedExtensionCatalogScreen(),
                          ),
                        ),
                      ),
                    ),
                    if (mangayomi != null)
                      row(
                        icon: Icons.extension_rounded,
                        title: 'Mangayomi',
                        subtitle: '$mangayomiCount sumber terpasang',
                        onTap: () => _openRoute((nav) => nav.pushMangayomiSources<void>()),
                      ),
                    row(
                      icon: Icons.dns_rounded,
                      title: 'Hutatsu',
                      subtitle: 'Sumber bawaan · $hutatsuCount terpasang',
                      onTap: () => _openRoute((nav) => nav.pushHutatsuSources<void>()),
                    ),
                    if (sl.isRegistered<StremioManager>())
                      row(
                        icon: Icons.movie_filter_outlined,
                        title: 'Stremio',
                        subtitle:
                            '${sl<StremioManager>().installations.length} sumber',
                        onTap: () => _openRoute((nav) => nav.pushStremioSources<void>()),
                      ),
                    if (sl.isRegistered<NuvioManager>())
                      row(
                        icon: Icons.extension_outlined,
                        title: 'Nuvio',
                        subtitle:
                            '${sl<NuvioManager>().activeScrapers.length} sumber',
                        onTap: () => _openRoute(
                          (nav) => nav.push<void>(
                            MaterialPageRoute(
                              builder: (_) => const NuvioSourcesScreen(),
                            ),
                          ),
                        ),
                      ),
                    if (sl.isRegistered<SeanimeManager>())
                      row(
                        icon: Icons.extension_outlined,
                        title: 'Seanime',
                        subtitle:
                            '${sl<SeanimeManager>().activeExtensions.length} sumber',
                        onTap: () => _openRoute(
                          (nav) => nav.push<void>(
                            MaterialPageRoute(
                              builder: (_) => const SeanimeSourcesScreen(),
                            ),
                          ),
                        ),
                      ),
                    if (sl.isRegistered<ShosetsuManager>())
                      row(
                        icon: Icons.menu_book_outlined,
                        title: 'Shosetsu',
                        subtitle:
                            '${sl<ShosetsuManager>().activeExtensions.length} sumber',
                        onTap: () => _openRoute(
                          (nav) => nav.push<void>(
                            MaterialPageRoute(
                              builder: (_) => const ShosetsuSourcesScreen(),
                            ),
                          ),
                        ),
                      ),
                    if (sl.isRegistered<HayaseManager>())
                      row(
                        icon: Icons.swap_horiz_rounded,
                        title: 'Hayase',
                        subtitle:
                            '${sl<HayaseManager>().activeExtensions.length} sumber',
                        onTap: () => _openRoute(
                          (nav) => nav.push<void>(
                            MaterialPageRoute(
                              builder: (_) => const HayaseSourcesScreen(),
                            ),
                          ),
                        ),
                      ),
                    if (sl.isRegistered<EchoManager>())
                      row(
                        icon: Icons.music_note_outlined,
                        title: 'Echo',
                        subtitle:
                            '${sl<EchoManager>().activeExtensions.length} sumber',
                        onTap: () => _openRoute(
                          (nav) => nav.push<void>(
                            MaterialPageRoute(
                              builder: (_) => const EchoSourcesScreen(),
                            ),
                          ),
                        ),
                      ),
                    if (showCs)
                      row(
                        icon: Icons.extension_outlined,
                        title: context.l10n.cloudStream,
                        subtitle: _csSubtitle(),
                        onTap: () => _openRoute((nav) => nav.pushCloudstreamSources<void>()),
                      ),
                    if (Platform.isAndroid &&
                        sl.isRegistered<TsundokuManager>())
                      row(
                        icon: Icons.menu_book_outlined,
                        title: context.l10n.tsundoku,
                        subtitle:
                            '${sl<TsundokuManager>().all.length} sumber',
                        onTap: () => _openRoute(
                          (nav) => nav.push<void>(
                            MaterialPageRoute(
                              builder: (_) => const TsundokuSourcesScreen(),
                            ),
                          ),
                        ),
                      ),
                    if (Platform.isAndroid &&
                        sl.isRegistered<IReaderManager>())
                      row(
                        icon: Icons.menu_book_outlined,
                        title: context.l10n.ireader,
                        subtitle:
                            '${sl<IReaderManager>().all.length} sumber',
                        onTap: () => _openRoute(
                          (nav) => nav.push<void>(
                            MaterialPageRoute(
                              builder: (_) => const IReaderSourcesScreen(),
                            ),
                          ),
                        ),
                      ),
                    if (Platform.isAndroid &&
                        sl.isRegistered<KotatsuManager>())
                      row(
                        icon: Icons.menu_book_outlined,
                        title: context.l10n.kotatsu,
                        subtitle:
                            '${sl<KotatsuManager>().all.length} sumber',
                        onTap: () => _openRoute(
                          (nav) => nav.push<void>(
                            MaterialPageRoute(
                              builder: (_) => const KotatsuSourcesScreen(),
                            ),
                          ),
                        ),
                      ),
                    if (showAniyomi)
                      row(
                        icon: Icons.movie_filter_outlined,
                        title: context.l10n.aniyomi,
                        subtitle: _aniyomiSubtitle(),
                        onTap: () => _openRoute((nav) => nav.pushAniyomiSources<void>()),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 20, 4, 12),
                      child: Text('LANJUTAN', style: AppText.overline),
                    ),
                    row(
                      icon: Icons.extension_rounded,
                      title: 'Ekstensi Terkelola',
                      subtitle: 'Katalog deklaratif · resmi '
                          'dikelola otomatis · komunitas '
                          'belum terverifikasi',
                      onTap: () => _openRoute(
                        (nav) => nav.push<void>(
                          MaterialPageRoute(
                            builder: (_) =>
                                declarativeExtensionHubScreen(),
                          ),
                        ),
                      ),
                    ),
                    row(
                      icon: Icons.extension_rounded,
                      title: context.l10n.managedExtTitle,
                      subtitle: managedExtensionsTvHubSubtitle(
                        context.l10n,
                        managedExtensionsTvGate(),
                        managedExtensionsTvCatalogSnapshot(),
                      ),
                      onTap: () => _openRoute(
                        (nav) => nav.push<void>(
                          managedExtensionsTvRoute(),
                        ),
                      ),
                    ),
                    row(
                      icon: Icons.inventory_2_outlined,
                      title: 'Katalog Paket Hutatsu',
                      subtitle: 'Index Cloudflare terverifikasi Ed25519',
                      onTap: () => _openRoute(
                        (nav) => nav.push<void>(
                          MaterialPageRoute(
                            builder: (_) => cloudflareExtCatalogScreen(),
                          ),
                        ),
                      ),
                    ),
                    row(
                      icon: Icons.extension_outlined,
                      title: 'Ekstensi per Situs',
                      subtitle: '${hutatsuSiteExtCatalog().length} situs katalog resmi',
                      onTap: () => _openRoute(
                        (nav) => nav.push<void>(
                          MaterialPageRoute(
                            builder: (_) => HutatsuSiteExtScreen(
                              contextProvider: hutatsuSiteExtRealContext,
                            ),
                          ),
                        ),
                      ),
                    ),
                    row(
                      icon: Icons.inventory_2_outlined,
                      title: 'Katalog Ekstensi Terkelola',
                      subtitle: 'Index resmi · cache offline',
                      onTap: () => _openRoute(
                        (nav) => nav.push<void>(
                          MaterialPageRoute(
                            builder: (_) => HutatsuPluginIndexHubScreen(
                              isTv: true,
                              loader: hutatsuPluginIndexHub().load,
                              retryResults: hutatsuPluginIndexHub()
                                  .retryResults,
                              contextProvider:
                                  hutatsuPluginIndexHub().context,
                              // Sama phone: komunitas belum
                              // terverifikasi, pasang hanya
                              // ketukan D-pad eksplisit +
                              // dialog pengakuan (Batal fokus
                              // awal aman di layar hub).
                              communityLoader:
                                  hutatsuPluginIndexHub()
                                      .communityLoader,
                              communityInstaller:
                                  hutatsuPluginIndexHub()
                                      .communityInstaller,
                              profileKeyProvider:
                                  hutatsuPluginInstallRealProfileKey,
                            ),
                          ),
                        ),
                      ),
                    ),
                    row(
                      icon: Icons.extension_outlined,
                      title: 'Plugin',
                      subtitle: 'Plugin deklaratif · lanjutan',
                      onTap: () => _openRoute(
                        (nav) => nav.push<void>(
                          MaterialPageRoute(
                            builder: (_) => const PluginsScreen(),
                          ),
                        ),
                      ),
                    ),
                    row(
                      icon: Icons.low_priority_rounded,
                      title: 'Prioritas Sumber',
                      subtitle: 'Urutan sumber yang dicoba lebih dulu',
                      onTap: () => _openRoute(
                        (nav) => nav.push<void>(
                          MaterialPageRoute(
                            builder: (_) => const SourcePriorityScreen(),
                          ),
                        ),
                      ),
                    ),
                    row(
                      icon: Icons.monitor_heart_outlined,
                      title: 'Dasbor kesehatan sumber',
                      subtitle: 'Status & latensi tiap sumber',
                      onTap: () => _openRoute(
                        (nav) => nav.push<void>(
                          MaterialPageRoute(
                            builder: (_) =>
                                const SourceHealthDashboardScreen(),
                          ),
                        ),
                      ),
                    ),
                    row(
                      icon: Icons.health_and_safety_outlined,
                      title: 'Status sumber',
                      subtitle: 'Uji sumber mana yang masih bekerja',
                      onTap: () => _openRoute(
                        (nav) => nav.push<void>(
                          MaterialPageRoute(
                            builder: (_) => const SourceHealthScreen(),
                          ),
                        ),
                      ),
                    ),
                    row(
                      icon: Icons.checklist_rounded,
                      title: 'Panduan penyiapan sumber',
                      subtitle: 'Langkah awal memasang sumber',
                      onTap: () => _openRoute(
                        (nav) => nav.push<void>(
                          MaterialPageRoute(
                            builder: (_) =>
                                const SourceSetupWizardScreen(),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
