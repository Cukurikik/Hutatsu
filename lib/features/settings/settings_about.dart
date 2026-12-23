// About: version, updates, support and the developer credits.
part of 'settings_screen.dart';


// ---------------------------------------------------------------------------
// About
// ---------------------------------------------------------------------------

class AboutSettingsScreen extends StatefulWidget {
  const AboutSettingsScreen({
    super.key,
    this.actionTimeout = const Duration(seconds: 30),
    this.betaOptIn,
    this.setBetaOptIn,
    this.openUrl,
  });

  /// Deadline for the beta opt-in write and external link opens; a
  /// hung store/launcher must not leave this screen silent or
  /// tappable-racing forever. Seam so tests prove the timeout path.
  final Duration actionTimeout;

  /// Test seams; null uses UpdateService / launchUrl.
  final Future<bool> Function()? betaOptIn;
  final Future<void> Function(bool value)? setBetaOptIn;
  final Future<bool> Function(Uri uri, LaunchMode mode)? openUrl;

  @override
  State<AboutSettingsScreen> createState() => _AboutSettingsScreenState();
}

class _AboutSettingsScreenState extends State<AboutSettingsScreen> {
  static const WebUrl _websiteUrl = WebUrl('https://hutatsu.vercel.app');
  static const WebUrl _githubUrl = WebUrl('https://github.com/Cukurikik/Hutatsu');
  static const WebUrl _developerUrl = WebUrl('https://github.com/Cukurikik');

  final UpdateService _updateService = UpdateService();
  bool _betaUpdates = false;
  bool _betaBusy = false;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    // Init read: catch only, no deadline timer pending on a screen
    // the user may leave immediately; a failed read keeps the
    // switch off instead of surfacing an unhandled error.
    (widget.betaOptIn ?? _updateService.betaOptIn)().then((v) {
      if (mounted) setState(() => _betaUpdates = v);
    }).catchError((_) {});
  }

  void _showError() {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(content: Text(context.l10n.somethingWentWrong)),
      );
  }

  /// Deadline + busy + honest error: a hung/throwing launcher or a
  /// link that opens in neither mode shows somethingWentWrong
  /// instead of a silent dead tap (P0 RB4 isi ulang 23).
  Future<void> _open(WebUrl url) async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      final uri = Uri.parse(url);
      final open = widget.openUrl ??
          (Uri u, LaunchMode m) => launchUrl(u, mode: m);
      var ok = await open(uri, LaunchMode.externalApplication)
          .timeout(widget.actionTimeout);
      if (!ok) {
        ok = await open(uri, LaunchMode.platformDefault)
            .timeout(widget.actionTimeout);
      }
      if (!ok) _showError();
    } catch (_) {
      _showError();
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _setBeta(bool v) async {
    if (_betaBusy) return;
    // Turning it on: confirm first so it's never a silent opt-in.
    if (v && !await confirmJoinBeta(context)) return;
    if (!mounted) return;
    setState(() => _betaBusy = true);
    try {
      await (widget.setBetaOptIn ?? _updateService.setBetaOptIn)(v)
          .timeout(widget.actionTimeout);
      if (!mounted) return;
      setState(() => _betaUpdates = v);
      // Then check right away so a waiting beta shows up.
      if (v && context.mounted) {
        maybeShowUpdateDialog(context, manual: true);
      }
    } catch (_) {
      _showError();
    } finally {
      if (mounted) setState(() => _betaBusy = false);
    }
  }

  void _push(Widget screen, {required BuildContext rowContext}) {
    pushSettingsRoute<void>(
      context,
      AppRoutes.settingsLeafRoute(
        originRect: settingsNavigatorOriginRect(rowContext),
        builder: (_) => screen,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: settingsAppBar(context.l10n.about),
      body: ListView(
        padding: const EdgeInsets.only(top: 24, bottom: 30),
        children: [
          _ProfileCard(onDeveloperTap: () => _open(_developerUrl)),
          const SizedBox(height: 24),
          // Contributors — above Social, opens the full list.
          SettingsCard(
            children: [
              Builder(
                builder: (rowContext) => SettingsTile(
                  autofocus: true,
                  icon: Icons.group_rounded,
                  title: context.l10n.contributors,
                  onTap: () =>
                      _push(const ContributorsScreen(), rowContext: rowContext),
                ),
              ),
            ],
          ),
          SettingsSectionLabel(context.l10n.social, muted: true),
          SettingsCard(
            children: [
              SettingsTile(
                icon: Icons.language_rounded,
                title: context.l10n.website,
                subtitle: 'hutatsu.vercel.app',
                onTap: () => _open(_websiteUrl),
              ),
              SettingsTile(
                icon: Icons.code_rounded,
                title: context.l10n.github,
                subtitle: context.l10n.viewTheSourceCode,
                onTap: () => _open(_githubUrl),
              ),
            ],
          ),
          SettingsSectionLabel(context.l10n.appSection, muted: true),
          SettingsCard(
            children: [
              Builder(
                builder: (rowContext) => SettingsTile(
                  icon: Icons.help_outline_rounded,
                  title: context.l10n.howItWorks,
                  subtitle: context.l10n.howItWorksSubtitle,
                  onTap: () =>
                      _push(const HowItWorksScreen(), rowContext: rowContext),
                ),
              ),
              Builder(
                builder: (rowContext) => SettingsTile(
                  icon: Icons.support_agent_rounded,
                  title: context.l10n.supportTitle,
                  subtitle: context.l10n.supportSubtitle,
                  subtitleMaxLines: null,
                  onTap: () =>
                      _push(const SupportScreen(), rowContext: rowContext),
                ),
              ),
              SettingsTile(
                icon: Icons.system_update_rounded,
                title: context.l10n.checkForUpdates,
                subtitle: context.l10n.checkForUpdatesSubtitle,
                onTap: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(context.l10n.checkingForUpdates)),
                  );
                  maybeShowUpdateDialog(context, manual: true);
                },
              ),
              SettingsTile(
                icon: Icons.science_outlined,
                title: context.l10n.betaUpdates,
                subtitle: context.l10n.betaUpdatesSubtitle,
                subtitleMaxLines: null,
                trailing: Switch.adaptive(
                  value: _betaUpdates,
                  activeTrackColor: AppColors.accent,
                  activeThumbColor: AppColors.textPrimary,
                  inactiveTrackColor: AppColors.surface2,
                  inactiveThumbColor: AppColors.textSecondary,
                  onChanged: _betaBusy ? null : _setBeta,
                ),
              ),
              if (sl.isRegistered<AppMode>() &&
                  sl<AppMode>().isTv &&
                  kExoSpikeEnabled)
                Builder(
                  builder: (rowContext) => SettingsTile(
                    icon: Icons.speed_rounded,
                    title: context.l10n.exoplayerSpikeDev,
                    subtitle: context.l10n.sp0TestSurfaceViewPlaybackSmoothness,
                    onTap: () =>
                        _push(const TvExoSpikeScreen(), rowContext: rowContext),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 24),
          Center(
            child: Text(
              '© ${DateTime.now().year}  $kAppName',
              style: AppText.caption.copyWith(
                color: AppColors.textTertiary,
                letterSpacing: 0.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The app header: the clean logo mark, name and version floating on the page
/// (no grey box), then the lead-developer card.
class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.onDeveloperTap});

  final VoidCallback onDeveloperTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const SizedBox(height: 6),
        // Large display: the master torii mark itself (the
        // small-size render in logo_mark.png is for the 18-40px chips).
        Image.asset('assets/brand/hutatsu-mark.png', height: 96),
        const SizedBox(height: 16),
        Text(kAppName, style: AppText.largeTitle.copyWith(fontSize: 25)),
        const SizedBox(height: 3),
        Text(
          'v$kAppVersion',
          style: AppText.caption.copyWith(color: AppColors.textTertiary),
        ),
        const SizedBox(height: 20),
        _DeveloperRow(onTap: onDeveloperTap),
      ],
    );
  }
}

/// The "Developer" row inside the profile card.
class _DeveloperRow extends StatelessWidget {
  const _DeveloperRow({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              // One solid dark grey, matching the app's cards.
              color: AppColors.settingsCard,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const TeamAvatar(
                  url: WebUrl('https://github.com/Cukurikik.png?size=200'),
                  name: 'ANDIKA',
                  size: 46,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ANDIKA',
                        style: AppText.headline.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        context.l10n.leadDeveloper,
                        style: AppText.caption.copyWith(
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.code_rounded, color: AppColors.textTertiary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
