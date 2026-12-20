// The TV home's screensaver: full-screen backdrops after a long idle.
// keyMessageHandler is the only hook that stops a key reaching the focus
// tree; it stays until RawKeyEvent is removed from Flutter.
// ignore_for_file: deprecated_member_use
part of 'home_screen_tv.dart';

/// How long the TV home must sit without a button press before the
/// screensaver starts (a typical TV screensaver delay).
const Duration kTvScreensaverAfter = Duration(minutes: 5);

/// Night schedule (T10): 22:00-07:00 local. At night the ambient
/// screen starts sooner, holds each slide longer, dims the artwork
/// and shows a clock, so a TV left on overnight is a dim clock with
/// art behind it instead of a bright billboard.
const int kTvScreensaverNightStartHour = 22;
const int kTvScreensaverNightEndHour = 7;
const Duration kTvScreensaverNightAfter = Duration(minutes: 2);
const Duration kTvScreensaverSlide = Duration(seconds: 10);
const Duration kTvScreensaverNightSlide = Duration(seconds: 20);
const double kTvScreensaverNightDimAlpha = 0.45;

/// Whether [now] falls in the night window (wraps midnight).
bool tvScreensaverIsNight(DateTime now) =>
    now.hour >= kTvScreensaverNightStartHour ||
    now.hour < kTvScreensaverNightEndHour;

/// Idle delay before the screensaver opens at [now].
Duration tvScreensaverIdleAfter(DateTime now) =>
    tvScreensaverIsNight(now) ? kTvScreensaverNightAfter : kTvScreensaverAfter;

/// How long each title stays on screen at [now], fades included.
Duration tvScreensaverSlideFor(DateTime now) =>
    tvScreensaverIsNight(now) ? kTvScreensaverNightSlide : kTvScreensaverSlide;

/// Black overlay alpha over the artwork at [now].
double tvScreensaverDimAlpha(DateTime now) =>
    tvScreensaverIsNight(now) ? kTvScreensaverNightDimAlpha : 0.0;

/// 24-hour HH:mm clock text for the ambient screen (digits only, so
/// no locale string is needed).
String tvScreensaverClockText(DateTime now) =>
    '${now.hour.toString().padLeft(2, '0')}:'
    '${now.minute.toString().padLeft(2, '0')}';

/// The screensaver pool from catalogue [sections] alone: each title
/// once, and only artwork that is safe for whoever is in the room
/// (T10). The synthetic "Because You…" rail is not a catalogue
/// section and must never be passed in — personal picks do not
/// belong in the screensaver.
///
/// Safety reuses the Spotlight rule ([spotlightItemAllowed], ronde
/// 73) so the two room-/outside-visible surfaces cannot drift:
/// adult-flagged titles, adult genre or title markers, and NSFW
/// sources are always out — the adult-metadata toggle does not
/// admit them here — and a Kids profile only gets proven-safe
/// titles (genre data present and clean, no Ecchi). The incognito /
/// identity gate itself is checked by the caller before the pool is
/// read, hence the open gate values below.
List<MediaItem> tvScreensaverPoolFor(
  List<HomeSection> sections, {
  bool isKids = false,
  Set<SourceId> nsfwSourceIds = const {},
}) {
  final gate = SpotlightGate(
    supported: true,
    identityLoaded: true,
    isKids: isKids,
    nsfwSourceIds: nsfwSourceIds,
  );
  return dedupeBy(
    [
      for (final section in sections)
        for (final item in section.items)
          if (spotlightItemAllowed(item, gate)) item,
    ],
    (item) => item.identityKey,
  );
}

/// Fade in from dark / out to dark between titles.
const Duration _kSlideFade = Duration(milliseconds: 900);

/// Watches for button presses while the TV home is up and opens
/// [_TvScreensaver] after [kTvScreensaverAfter] without one. Any button closes
/// it again, and that press is swallowed so it does nothing else.
class _TvScreensaverController {
  _TvScreensaverController({
    required this.canStart,
    required this.pool,
    required this.metaOf,
    required this.gateOpen,
    required this.closeSignals,
  });

  /// True when the screensaver may open now: Home is the visible tab, no
  /// route or menu is on top of it.
  final bool Function() canStart;

  /// Titles to show, in no particular order.
  final List<MediaItem> Function() pool;

  /// Genres for a title, when its row item carries none.
  final Future<TvBackdropMeta?> Function(MediaItem) metaOf;

  /// Incognito / identity gate (T10), re-read before opening and
  /// before any slide metadata fetch.
  final bool Function() gateOpen;

  /// Signals that end an open screensaver immediately: incognito
  /// turning on, a profile switch, an account transition. The pool
  /// was picked under the previous identity, so it never outlives
  /// the signal — a fresh idle period under the new identity is
  /// required before ambient artwork returns.
  final List<Listenable> Function() closeSignals;

  List<Listenable> _signals = const [];

  BuildContext? _context;
  Timer? _idle;
  Route<void>? _route;

  /// Restarts the countdown when the app comes back to the front. The TV
  /// player is its own Android screen, so while a show plays Home still looks
  /// visible to Flutter; without this the countdown ran through the episode
  /// and the screensaver was waiting the moment the viewer backed out.
  AppLifecycleListener? _lifecycle;

  /// The press that closed the screensaver; its key-up is swallowed too.
  LogicalKeyboardKey? _swallowing;

  /// True when [_onKey] swallowed the key event being delivered right now, so
  /// [_focusGate] must keep it away from the focused card as well.
  bool _eatMessage = false;

  /// The focus tree's key handler that [_focusGate] stands in front of.
  KeyMessageHandler? _focusHandler;

  /// Starts watching; call from initState with the home's context.
  void attach(BuildContext context) {
    _context = context;
    HardwareKeyboard.instance.addHandler(_onKey);
    // A HardwareKeyboard handler returning true does not stop the same event
    // reaching the focus tree, so the waking OK would still open the focused
    // card. Gate the focus tree's handler too.
    final events = ServicesBinding.instance.keyEventManager;
    _focusHandler = events.keyMessageHandler;
    events.keyMessageHandler = _focusGate;
    _lifecycle = AppLifecycleListener(onResume: _restartIdle);
    _signals = closeSignals();
    for (final signal in _signals) {
      signal.addListener(_onCloseSignal);
    }
    _restartIdle();
  }

  /// Stops watching and closes the screensaver if it is open.
  void detach() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    final events = ServicesBinding.instance.keyEventManager;
    if (events.keyMessageHandler == _focusGate) {
      events.keyMessageHandler = _focusHandler;
    }
    _focusHandler = null;
    _eatMessage = false;
    _lifecycle?.dispose();
    _lifecycle = null;
    for (final signal in _signals) {
      signal.removeListener(_onCloseSignal);
    }
    _signals = const [];
    _idle?.cancel();
    _context = null; // before _close, so it can't start a new countdown
    _close();
  }

  bool get _open => _route != null;

  /// Identity changed under an open screensaver: take it away now.
  /// _close restarts the idle countdown, so the next opening is a
  /// full idle period under the new identity (and still gated).
  void _onCloseSignal() {
    if (_open) _close();
  }

  /// Passes key messages on to the focus tree unless [_onKey] just swallowed
  /// them, so the press that wakes the screensaver (down, repeats and up)
  /// never activates or moves the focused card.
  bool _focusGate(KeyMessage message) {
    if (_eatMessage) {
      _eatMessage = false;
      return true;
    }
    return _focusHandler?.call(message) ?? false;
  }

  /// Runs [_onKeyDecide] and remembers a swallowed event for [_focusGate],
  /// which sees the same event right after this handler.
  bool _onKey(KeyEvent event) {
    final eat = _onKeyDecide(event);
    if (eat) _eatMessage = true;
    return eat;
  }

  /// Resets the idle timer on every press. While the screensaver is open,
  /// closes it and swallows that press, key-up included.
  bool _onKeyDecide(KeyEvent event) {
    if (_swallowing != null) {
      if (event is KeyUpEvent && event.logicalKey == _swallowing) {
        _swallowing = null;
      }
      return true;
    }
    if (_open) {
      if (event is KeyDownEvent) {
        _swallowing = event.logicalKey;
        _close();
      }
      return true;
    }
    _restartIdle();
    return false;
  }

  /// Starts the idle countdown again from zero.
  void _restartIdle() {
    _idle?.cancel();
    if (_context == null) return; // detached: no more countdowns
    _idle = Timer(tvScreensaverIdleAfter(DateTime.now()), _maybeOpen);
  }

  /// Opens the screensaver when Home is showing and has titles; otherwise
  /// waits another idle period.
  void _maybeOpen() {
    final context = _context;
    if (context == null || !context.mounted || _open) return;
    // Another screen (the native player) is in front: wait for onResume.
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    final items = canStart() && gateOpen() ? pool() : const <MediaItem>[];
    if (items.isEmpty) {
      _restartIdle();
      return;
    }
    final route = AppRoutes.tvScreensaverRoute(
      pageBuilder: (_, _, _) =>
          _TvScreensaver(
            items: items..shuffle(),
            metaOf: metaOf,
            gateOpen: gateOpen,
            now: DateTime.now,
          ),
      transitionDuration: _kSlideFade,
      reverseTransitionDuration: const Duration(milliseconds: 300),
    );
    _route = route;
    Navigator.of(context, rootNavigator: true).push(route).whenComplete(() {
      if (identical(_route, route)) _route = null;
      _restartIdle();
    });
  }

  /// Takes the screensaver page away and restarts the idle countdown.
  void _close() {
    final route = _route;
    _route = null;
    if (route != null && route.isActive) {
      route.navigator?.removeRoute(route);
    }
    _restartIdle();
  }
}

/// Full-screen backdrops of the home's titles, one at a time: each fades up
/// from dark, its logo and genres fade in bottom-left, it holds, then fades
/// to dark before the next. Titles without wide art are skipped; the next
/// picture is loaded before it is shown, so nothing pops in.
class _TvScreensaver extends StatefulWidget {
  const _TvScreensaver({
    required this.items,
    required this.metaOf,
    required this.gateOpen,
    required this.now,
  });

  /// Titles to show, in order.
  final List<MediaItem> items;

  /// Genres for a title whose row item carries none.
  final Future<TvBackdropMeta?> Function(MediaItem) metaOf;

  /// Incognito / identity gate, re-read before slide fetches so a
  /// gate that closed mid-load stops the metadata requests too.
  final bool Function() gateOpen;

  /// Clock seam for the night schedule.
  final DateTime Function() now;

  @override
  State<_TvScreensaver> createState() => _TvScreensaverState();
}

/// Steps through the titles, one slide at a time.
class _TvScreensaverState extends State<_TvScreensaver> {
  int _next = 0;
  _Slide? _slide;
  bool _visible = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _advance());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Loads the next title that has wide art, then shows it.
  Future<void> _advance() async {
    final items = widget.items;
    for (var tries = 0; tries < items.length && mounted; tries++) {
      final item = items[_next % items.length];
      _next++;
      final slide = await _load(item);
      if (slide == null || !mounted) continue;
      setState(() {
        _slide = slide;
        _visible = true;
      });
      _timer = Timer(tvScreensaverSlideFor(widget.now()) - _kSlideFade, () {
        if (!mounted) return;
        setState(() => _visible = false);
        _timer = Timer(_kSlideFade, _advance);
      });
      return;
    }
  }

  /// Resolves and preloads a title's wide art, logo and genres. Null when the
  /// title has no wide art or the picture will not load.
  Future<_Slide?> _load(MediaItem item) async {
    final logos = sl.isRegistered<TitleLogoService>()
        ? sl<TitleLogoService>()
        : null;
    if (!widget.gateOpen()) return null;
    String? art;
    try {
      art = await logos?.bannerFor(item);
    } catch (_) {}
    art ??= item.banner ?? item.landscapePoster;
    // Ambient art is fetched unattended: web URLs only, never a
    // local/data scheme a catalogue row smuggled in.
    if (art == null || !_isWebArtUrl(art) || !mounted) return null;
    final mq = MediaQuery.of(context);
    final provider = ResizeImage(
      // Screen-sized from TMDB, not the 4K original.
      nativeCoverProvider(
        WebUrl(tvArtUrl(WebUrl(art), mq.size.width * mq.devicePixelRatio)),
        item.coverHeaders,
      ),
      height: (mq.size.height * mq.devicePixelRatio).round(),
    );
    var ok = true;
    await precacheImage(provider, context, onError: (_, _) => ok = false);
    if (!ok) return null;
    ImageUrl? logo;
    var genres = item.genres;
    if (widget.gateOpen()) {
      try {
        logo = ImageUrl.fromNullable(
          logos?.cachedLogoFor(item) ?? await logos?.logoFor(item),
        );
      } catch (_) {}
      if (genres.isEmpty) {
        try {
          genres = (await widget.metaOf(item))?.genres ?? const [];
        } catch (_) {}
      }
    }
    if (logo != null && !_isWebArtUrl(logo)) logo = null;
    // The caption is room-visible too: a genre the metadata fetch
    // returned must not print an adult marker under safe art.
    genres = [
      for (final genre in genres)
        if (!isAdultGenreName(genre)) genre,
    ];
    return _Slide(item: item, image: provider, logo: logo, genres: genres);
  }

  @override
  Widget build(BuildContext context) {
    final slide = _slide;
    final now = widget.now();
    final night = tvScreensaverIsNight(now);
    // Burn-in shift: the clock walks a small cycle per slide so no
    // pixel holds the same digits all night.
    const clockOffsets = [
      Offset(56, 40),
      Offset(72, 56),
      Offset(44, 68),
      Offset(64, 34),
    ];
    final clockOffset = clockOffsets[_next % clockOffsets.length];
    // A pushed page with no Material above it: give the text the app's own
    // style instead of Flutter's unstyled fallback.
    return Material(
      color: Colors.black,
      child: slide == null
          ? const SizedBox.expand()
          : AnimatedOpacity(
              opacity: _visible ? 1 : 0,
              duration: _kSlideFade,
              curve: Curves.easeInOut,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image(
                    key: ValueKey(slide.item.url),
                    image: slide.image,
                    fit: BoxFit.cover,
                    filterQuality: FilterQuality.medium,
                    gaplessPlayback: true,
                  ),
                  // Shade the left and bottom edges so the logo reads on any
                  // art without a visible shape.
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [Color(0x99000000), Color(0x00000000)],
                        stops: [0.0, 0.55],
                      ),
                    ),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [Color(0xB3000000), Color(0x00000000)],
                        stops: [0.0, 0.45],
                      ),
                    ),
                  ),
                  if (night)
                    ColoredBox(
                      color: Colors.black.withValues(
                        alpha: tvScreensaverDimAlpha(now),
                      ),
                    ),
                  Positioned(
                    left: 56,
                    bottom: 48,
                    child: Opacity(
                      opacity: night ? 0.75 : 1,
                      child: _SlideCaption(slide: slide, visible: _visible),
                    ),
                  ),
                  Positioned(
                    right: clockOffset.dx,
                    top: clockOffset.dy,
                    child: Text(
                      tvScreensaverClockText(now),
                      style: TextStyle(
                        color: Colors.white.withValues(
                          alpha: night ? 0.8 : 0.9,
                        ),
                        fontSize: night ? 44 : 36,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// One loaded screensaver title.
class _Slide {
  const _Slide({
    required this.item,
    required this.image,
    required this.logo,
    required this.genres,
  });

  final MediaItem item;
  final ImageProvider image;
  final ImageUrl? logo;
  final List<String> genres;
}

/// Logo (or title) and genres for the bottom-left of a screensaver slide,
/// fading in a moment after the picture.
class _SlideCaption extends StatelessWidget {
  const _SlideCaption({required this.slide, required this.visible});

  final _Slide slide;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    final title = Text(
      slide.item.title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: AppText.largeTitle.copyWith(
        fontSize: 34,
        height: 1.05,
        fontWeight: FontWeight.w800,
      ),
    );
    return TweenAnimationBuilder<double>(
      key: ValueKey('caption-${slide.item.url}-$visible'),
      tween: Tween(begin: 0, end: visible ? 1 : 0),
      duration: const Duration(milliseconds: 700),
      curve: const Interval(0.3, 1, curve: Curves.easeOut),
      builder: (_, t, child) => Opacity(opacity: t, child: child),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 84, maxWidth: 340),
              child: slide.logo == null
                  ? title
                  : CachedNetworkImage(
                      imageUrl: slide.logo!,
                      cacheManager: AppImageCache.manager,
                      fit: BoxFit.contain,
                      alignment: AlignmentDirectional.bottomStart.resolve(
                        Directionality.of(context),
                      ),
                      placeholder: (_, _) => title,
                      errorWidget: (_, _, _) => title,
                    ),
            ),
            if (slide.genres.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                slide.genres.take(3).join('  •  '),
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}


/// Whether [url] is a plain web URL ambient art may be fetched from.
bool _isWebArtUrl(String url) {
  final uri = Uri.tryParse(url);
  return uri != null &&
      (uri.scheme == 'https' || uri.scheme == 'http') &&
      uri.host.isNotEmpty;
}
