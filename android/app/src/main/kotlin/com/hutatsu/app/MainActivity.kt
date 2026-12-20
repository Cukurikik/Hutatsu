package com.hutatsu.app

import android.content.pm.ActivityInfo
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaMetadataRetriever
import android.os.Build
import android.os.Bundle
import android.speech.RecognizerIntent
import android.util.Log
import com.hutatsu.app.cast.CastManager
import com.hutatsu.app.cloudstream.PluginHost
import com.hutatsu.app.cloudstream.RepoManager
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.CoroutineExceptionHandler
import kotlinx.coroutines.Dispatchers
import androidx.appcompat.app.AppCompatActivity
import io.flutter.embedding.android.FlutterEngineConfigurator
import io.flutter.embedding.android.FlutterFragment
import com.ryanheise.audioservice.AudioServicePlugin
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/// Hosts the "hutatsu/seek_preview" channel, which decodes a single video
/// frame at a given timestamp via [MediaMetadataRetriever] — the same technique
/// native players (CloudStream etc.) use for seek-bar thumbnails. No second
/// player, no video surface: just URL + time -> JPEG bytes.
class MainActivity : AppCompatActivity(), FlutterEngineConfigurator {
    /**
     * Phone-as-remote bridge (pairing, HID and LAN control of a TV). One
     * app-wide instance; attaching just points it at this visible activity.
     */
    internal val companionRemote by lazy { RemoteCompanionBridge.attach(this) }

    // Flutter runs in a fragment rather than us extending FlutterActivity,
    // because this activity has to BE an androidx AppCompatActivity.
    //
    // CloudStream plugins are handed a Context in `load()`, cast it to
    // AppCompatActivity, keep it in a static field and later show their own
    // dialogs on it — CNC Verse's Cloudflare screen works exactly that way, and
    // so do its subscription/Telegram popups. FlutterActivity descends from
    // android.app.Activity, so that cast could never succeed; we used to load
    // such plugins against a throwaway AppCompatActivity that finished
    // immediately, which left them holding a DEAD activity. Every dialog they
    // tried to show then died on `BadTokenException` and was swallowed, so the
    // Cloudflare step silently never ran and the source served a placeholder
    // stream instead of the real one. CloudStream itself is plain
    // `MainActivity : AppCompatActivity()`, which is why it never had this
    // problem. Hosting Flutter in a fragment gets us the same thing: one real,
    // long-lived AppCompatActivity that plugins can safely hold on to.
    internal lateinit var flutterFragment: FlutterFragment

    internal val channelName = "hutatsu/seek_preview"

    internal val executor = Executors.newSingleThreadExecutor()

    // CloudStream bridge. Mutating ops (install/load/delete repos) run on a
    // single thread [csExecutor] so plugin (un)registration stays serialized
    // and race-free. Read ops (getHome/search/load/loadLinks) run on a small
    // pool [csReadPool] so a slow or stale source request can't block the
    // active source's load — switching sources stays responsive.
    internal val csExecutor = Executors.newSingleThreadExecutor()

    // Sized for search fan-out: a query hits every installed source at once, so
    // a few extra workers let results come back without one slow source choking
    // the rest (each call is also time-capped in PluginHost).
    internal val csReadPool = Executors.newFixedThreadPool(8)

    // Playback's own lane: a stuck browse/search must never starve pressing
    // play. Only the fast (first-link) resolve runs here — same call, same
    // caps, just never queued behind the shared pool.
    internal val csPlayPool = Executors.newFixedThreadPool(2)

    internal val repo: RepoManager by lazy { RepoManager(applicationContext) }

    internal val host: PluginHost by lazy { PluginHost(applicationContext) }

    /// Icon id (as Dart knows it) → the activity-alias that carries that icon.
    /// Keys are persisted in prefs and the alias names appear on users' home
    /// screens, so neither side may be renamed once shipped.
    internal val ICON_ALIASES = linkedMapOf(
        "crescent" to "com.hutatsu.app.MainActivityCrescent",
        "default" to "com.hutatsu.app.MainActivityDefault",
        "classic" to "com.hutatsu.app.MainActivityClassic",
    )

    /// The one alias carrying android:enabled="true". Named because two places
    /// below have to reason about "enabled because the manifest says so"
    /// separately from "enabled because the user chose it".
    internal val MANIFEST_ICON = "crescent"

    /// The activity itself, which also carries a MAIN + LAUNCHER filter in the
    /// main manifest (kept so `flutter run` can find a launch activity in the
    /// source manifest - the tool ignores activity-aliases). Its launcher entry
    /// is removed at runtime by [reconcileIconAliases] on phones, once an alias
    /// is live and the app was launched from it.
    internal val MAIN_ACTIVITY = "com.hutatsu.app.MainActivity"

    companion object {
        internal const val TAG = "SeekPreview"
        internal const val EXT_PLAYER_REQUEST = 7001
        internal const val TAG_FLUTTER = "flutter_fragment"
        internal const val NORMAL_THEME_META_DATA_KEY =
            "io.flutter.embedding.android.NormalTheme"
        internal const val TV_PLAYER_REQUEST = 7002
        internal const val VOICE_SEARCH_REQUEST = 7003
        // Bidirectional bridge to the native TV player: TvPlayerActivity invokes
        // resolveEpisode / saveProgress on Dart through this. Same process + a
        // live FlutterEngine (MainActivity is only paused while the player is up),
        // so a static handle is safe. Cleared in onDestroy.
        @JvmStatic
        var tvBridge: MethodChannel? = null

        /** The foreground activity, so the CloudStream CloudflareKiller can
         * attach its solver WebView to a real window (JS only runs when the
         * WebView renders). Weak ref; null while backgrounded. */
        @Volatile
        var current: java.lang.ref.WeakReference<android.app.Activity>? = null
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        // FlutterActivity did this for us, before its own super.onCreate: swap the
        // splash LaunchTheme for NormalTheme once the process is up, so the window
        // background behind Flutter is the flat app colour rather than the splash
        // drawable. Without it we'd sit on LaunchTheme forever and the splash art
        // would show through wherever Flutter doesn't paint (transitions, PiP).
        // The manifest meta-data is unchanged; we just have to read it ourselves.
        switchLaunchThemeForNormalTheme()
        // Create (or fetch) the cached engine BEFORE super.onCreate. After Android
        // kills the app in the background, super.onCreate restores the saved
        // FlutterFragment straight away, and that fragment asks FlutterEngineCache
        // for "audio_service_engine". In a fresh process nothing has put it there
        // yet, so the app crashed on reopen ("The requested cached FlutterEngine
        // did not exist"). getFlutterEngine only needs the application context.
        val engine = AudioServicePlugin.getFlutterEngine(this)
        super.onCreate(savedInstanceState)
        // Tracks which of our screens are resumed so the TV can tell a phone
        // remote whether the app / player is on screen.
        CompanionVisibility.install(application)
        reconcileIconAliases()
        setContentView(R.layout.activity_main)
        // Survives configuration changes / process death: re-attaching a second
        // fragment would spin up a second FlutterEngine and run the app twice.
        val existing =
            supportFragmentManager.findFragmentByTag(TAG_FLUTTER) as? FlutterFragment
        // The foreground media service and the fragment use the same engine
        // (created above, before super.onCreate).
        // A fragment only calls configureFlutterEngine for an engine it creates
        // itself, never for a cached one — so run our channel setup by hand.
        captureShareIntent(intent)
        configureFlutterEngine(engine)
        flutterFragment = existing ?: FlutterFragment.withCachedEngine(AudioServicePlugin.getFlutterEngineId())
            .shouldAttachEngineToActivity(true)
            // Flutter owns the back gesture, same as under FlutterActivity.
            .shouldAutomaticallyHandleOnBackPressed(true)
            .build<FlutterFragment>()
            .also {
                supportFragmentManager.beginTransaction()
                    .add(R.id.flutter_container, it, TAG_FLUTTER)
                    .commit()
            }
    }

    /** Mirrors FlutterActivity's own launch->normal theme swap, reading the same
     *  `io.flutter.embedding.android.NormalTheme` manifest meta-data. */
    private fun switchLaunchThemeForNormalTheme() {
        try {
            val activityInfo = packageManager.getActivityInfo(
                componentName,
                android.content.pm.PackageManager.GET_META_DATA,
            )
            val normalThemeRID =
                activityInfo.metaData?.getInt(NORMAL_THEME_META_DATA_KEY, -1) ?: -1
            if (normalThemeRID != -1) setTheme(normalThemeRID)
        } catch (e: Exception) {
            Log.w(TAG, "could not read NormalTheme meta-data: ${e.message}")
        }
    }

    // ── FlutterFragment lifecycle forwarding ────────────────────────────────
    // FlutterActivity did all of this internally. A fragment host has to pass
    // the callbacks down by hand, or Flutter misses them (PiP on home press,
    // permission results, plugin Activity results, low-memory trims).

    override fun onPostResume() {
        super.onPostResume()
        flutterFragment.onPostResume()
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        flutterFragment.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    override fun onTrimMemory(level: Int) {
        super.onTrimMemory(level)
        flutterFragment.onTrimMemory(level)
    }

    internal var openingExplicitDestination = false

    override fun onResume() {
        super.onResume()
        pip.onResumed()
        playerOrientationObserver?.enable()
        current = java.lang.ref.WeakReference(this)
        // CloudStream plugins that store their own settings grab a per-plugin
        // SharedPreferences via CommonActivity.getActivity().getSharedPreferences(name)
        // at load time (e.g. PlayzTV/Crickyfy live-TV category). Register the host
        // Activity here — before extensions load off the splash path — so that
        // returns a real Activity instead of null; otherwise those prefs are never
        // read back and the selection reverts on restart.
        com.lagradost.cloudstream3.CommonActivity.setActivityInstance(this)
        if (!openingExplicitDestination) PhonePlayerActivity.active?.reopenPausedPip()
        openingExplicitDestination = false
    }

    override fun onPause() {
        // Stop sending remote input (held keys, volume) once the screen goes away.
        RemoteCompanionBridge.shared?.releaseControl()
        playerOrientationObserver?.disable()
        phoneVoiceSearch?.cancelActive()
        if (current?.get() === this) current = null
        // Fail safe: never leave the volume rocker hijacked for an app that
        // isn't in front. Dart re-enables it when the reader resumes.
        volumeKeyPaging = false
        super.onPause()
    }

    override fun onStop() {
        super.onStop()
        if (pip.consumeDismissal()) {
            pip.onControl?.invoke(PipController.DISMISSED)
        } else if (!isInPictureInPictureMode) {
            PhonePlayerActivity.active?.pauseDock()
        }
    }

    // ── Volume-key paging (manga reader) ──────────────────────────────────
    // Android handles the volume keys at the window level, above the Flutter
    // view, so a Dart-side key handler never sees them — it has to be caught
    // here. OFF unless the reader explicitly turns it on, and forced off again
    // in onPause, because the failure mode (volume rocker does nothing, app-
    // wide, with no clue why) is far worse than the feature is valuable.
    internal var volumeKeyPaging = false

    // Native TV colour/media key forwarding (hutatsu/tv_native_keys).
    // OFF unless Dart enables it while a handler (TV player) is
    // registered; keep the set in sync with tvNativeForwardedKeyCodes
    // in lib/core/tv/tv_native_key_bridge.dart (contract test pins both).
    private var tvNativeKeysEnabled = false
    private var tvNativeKeyChannel: MethodChannel? = null
    private val tvNativeKeyCodes = setOf(
        android.view.KeyEvent.KEYCODE_HEADSETHOOK,
        android.view.KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE,
        android.view.KeyEvent.KEYCODE_MEDIA_STOP,
        android.view.KeyEvent.KEYCODE_MEDIA_NEXT,
        android.view.KeyEvent.KEYCODE_MEDIA_PREVIOUS,
        android.view.KeyEvent.KEYCODE_MEDIA_REWIND,
        android.view.KeyEvent.KEYCODE_MEDIA_FAST_FORWARD,
        android.view.KeyEvent.KEYCODE_MEDIA_PLAY,
        android.view.KeyEvent.KEYCODE_MEDIA_PAUSE,
        android.view.KeyEvent.KEYCODE_CAPTIONS,
        android.view.KeyEvent.KEYCODE_PROG_RED,
        android.view.KeyEvent.KEYCODE_PROG_GREEN,
        android.view.KeyEvent.KEYCODE_PROG_YELLOW,
        android.view.KeyEvent.KEYCODE_PROG_BLUE,
        android.view.KeyEvent.KEYCODE_MEDIA_AUDIO_TRACK,
    )


    internal var volumeKeyChannel: MethodChannel? = null

    // TV remote colour keys (KEYCODE_PROG_RED..BLUE, 183-186) have no
    // Flutter logical key, so they are forwarded to Dart here and the
    // event pair is consumed. Only the colour codes are forwarded:
    // media/channel/guide keys already arrive as logical keys and
    // forwarding them would dispatch twice. Dart applies the profile
    // gate (Kids/incognito/identity) and innermost-scope dispatch;
    // native never decides policy. Null until configureFlutterEngine
    // runs, in which case the keys fall through untouched as before.
    private var tvColorKeyChannel: MethodChannel? = null

    // Native TV colour/media key forwarding (hutatsu/tv_native_keys).
    // Colour keys (PROG_RED..BLUE) have no reliable Flutter logical-key
    // delivery across TV vendors and media transport keys can be claimed
    // by the system/media session first, so while a Dart handler is
    // registered (the TV player) these keycodes are forwarded to Dart and
    // consumed here, before Flutter, so nothing dispatches twice.
    // OFF unless Dart enables it: consuming media keys app-wide would
    // steal them from surfaces that never asked (audio, reader, home).
    // Keep the set in sync with tvNativeForwardedKeyCodes in
    // lib/core/tv/tv_native_key_bridge.dart (contract test pins both).
    private var tvNativeKeysEnabled = false
    private var tvNativeKeyChannel: MethodChannel? = null
    private val tvNativeKeyCodes = setOf(
        android.view.KeyEvent.KEYCODE_HEADSETHOOK,
        android.view.KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE,
        android.view.KeyEvent.KEYCODE_MEDIA_STOP,
        android.view.KeyEvent.KEYCODE_MEDIA_NEXT,
        android.view.KeyEvent.KEYCODE_MEDIA_PREVIOUS,
        android.view.KeyEvent.KEYCODE_MEDIA_REWIND,
        android.view.KeyEvent.KEYCODE_MEDIA_FAST_FORWARD,
        android.view.KeyEvent.KEYCODE_MEDIA_PLAY,
        android.view.KeyEvent.KEYCODE_MEDIA_PAUSE,
        android.view.KeyEvent.KEYCODE_CAPTIONS,
        android.view.KeyEvent.KEYCODE_PROG_RED,
        android.view.KeyEvent.KEYCODE_PROG_GREEN,
        android.view.KeyEvent.KEYCODE_PROG_YELLOW,
        android.view.KeyEvent.KEYCODE_PROG_BLUE,
        android.view.KeyEvent.KEYCODE_MEDIA_AUDIO_TRACK,
    )

    override fun dispatchKeyEvent(event: android.view.KeyEvent): Boolean {
        // On the remote screen the phone's volume keys change the TV's volume.
        if (RemoteCompanionBridge.shared?.hardwareVolume(event) == true) return true
        if (tvNativeKeysEnabled && event.keyCode in tvNativeKeyCodes) {
            if (event.action != android.view.KeyEvent.ACTION_DOWN &&
                event.action != android.view.KeyEvent.ACTION_UP
            ) {
                return true
            }
            val phase = when {
                event.action == android.view.KeyEvent.ACTION_UP -> "up"
                event.repeatCount > 0 -> "repeat"
                else -> "down"
            }
            tvNativeKeyChannel?.invokeMethod(
                "nativeKey",
                mapOf("keyCode" to event.keyCode, "phase" to phase),
            )
            return true
        }

        val colorChannel = tvColorKeyChannel
        if (colorChannel != null &&
            event.keyCode in android.view.KeyEvent.KEYCODE_PROG_RED..
                android.view.KeyEvent.KEYCODE_PROG_BLUE
        ) {
            // Down, auto-repeat (held key; Dart swallows repeats of
            // toggle/shortcut actions) and the matching up are all
            // forwarded so Dart sees a clean pair; any other action
            // is swallowed without forwarding.
            val phase = when {
                event.action == android.view.KeyEvent.ACTION_UP -> "up"
                event.action != android.view.KeyEvent.ACTION_DOWN -> null
                event.repeatCount > 0 -> "repeat"
                else -> "down"
            }
            if (phase != null) {
                colorChannel.invokeMethod(
                    "colorKey",
                    mapOf("keyCode" to event.keyCode, "phase" to phase),
                )
            }
            return true
        }
        if (volumeKeyPaging) {
            val code = event.keyCode
            if (code == android.view.KeyEvent.KEYCODE_VOLUME_UP ||
                code == android.view.KeyEvent.KEYCODE_VOLUME_DOWN
            ) {
                // Act on the down (and its auto-repeat, so holding pages on),
                // and swallow the matching up so the system sees a clean pair
                // and never flashes its volume panel.
                if (event.action == android.view.KeyEvent.ACTION_DOWN) {
                    val dir = if (code == android.view.KeyEvent.KEYCODE_VOLUME_UP) {
                        "up"
                    } else {
                        "down"
                    }
                    volumeKeyChannel?.invokeMethod("volumeKey", dir)
                }
                return true
            }
        }
        return super.dispatchKeyEvent(event)
    }

    // A "new episode" notification tapped while the app is already running:
    // forward its payload to Dart so it opens that show's Detail.
    override fun onNewIntent(intent: Intent) {
        openingExplicitDestination =
            intent.action == Intent.ACTION_VIEW || intent.action == Intent.ACTION_SEND || intent.hasExtra("notif_payload")
        super.onNewIntent(intent)
        captureShareIntent(intent)
        flutterFragment.onNewIntent(intent)
        setIntent(intent)
        intent.getStringExtra("notif_payload")?.let { payload ->
            notifChannel?.invokeMethod("openShow", payload)
            intent.removeExtra("notif_payload")
        }
    }

    // The in-flight external-player launch, completed in onActivityResult so the
    // Dart side learns whether the player actually played anything (for the
    // auto-fallback to the built-in player).
    internal var pendingPlayerResult: MethodChannel.Result? = null

    // In-flight native TV-player launch, completed in onActivityResult with the
    // final position so Dart saves resume + Continue Watching.
    internal var pendingTvResult: MethodChannel.Result? = null

    // In-flight TV voice-search dialog, completed in onActivityResult with the
    // recognised phrase (TV search fills the field + runs the query with it).
    internal var pendingVoiceResult: MethodChannel.Result? = null

    internal var phoneVoiceSearch: PhoneVoiceSearchBridge? = null

    // Cached retriever so rapid scrubbing on one title doesn't re-open the
    // source for every frame (setDataSource is expensive, esp. over network).
    internal var retriever: MediaMetadataRetriever? = null

    internal var currentUrl: String? = null

    // Auto Picture-in-Picture: armed by Dart while a video is on screen. On
    // Android 12+ we use the seamless setAutoEnterEnabled; on 8.0–11 (no
    // auto-enter API) we trigger PiP from onUserLeaveHint (home press).
    internal var autoPipEnabled = false

    // Window actions, aspect ratio and enter animation — see PipController.
    internal val pip by lazy { PipController(this) }

    internal var phoneDockAutoPip = false

    internal var phoneDockActive = false

    internal fun updatePhoneDockPip(auto: Boolean, playing: Boolean, width: Int, height: Int) {
        if (!phoneDockActive) requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
        phoneDockActive = true
        phoneDockAutoPip = auto
        pip.setState(playing, width, height)
        pip.autoEnter = auto
    }

    internal fun clearPhoneDockPip(restoring: Boolean = false) {
        phoneDockActive = false
        phoneDockAutoPip = false
        pip.autoEnter = !restoring && autoPipEnabled
    }

    // Set in configureFlutterEngine; used by onNewIntent to hand a tapped
    // "new episode" notification to Dart while the app is already running.
    internal var notifChannel: MethodChannel? = null

    // Android share-target (Audit Skills B1): ACTION_SEND text/plain
    // payloads parked for Dart. Capped and deduped here, re-capped
    // and gated in Dart (Kids/incognito/identity fail closed, user
    // confirms before search/save/open). Stream extras never read.
    internal var shareTargetChannel: MethodChannel? = null
    internal val pendingShares = ArrayDeque<Map<String, Any?>>()

    private fun captureShareIntent(intent: Intent?) {
        if (intent == null || intent.action != Intent.ACTION_SEND) return
        val type = intent.type ?: return
        if (!type.startsWith("text/plain")) return
        val raw = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()
        val subject =
            intent.getCharSequenceExtra(Intent.EXTRA_SUBJECT)?.toString()
        // Stream extra is probed for presence only, never read:
        // a file/URI grant is refused whole in Dart (wave10 B1).
        val hasStream = intent.hasExtra(Intent.EXTRA_STREAM)
        intent.removeExtra(Intent.EXTRA_TEXT)
        intent.removeExtra(Intent.EXTRA_SUBJECT)
        intent.removeExtra(Intent.EXTRA_STREAM)
        // Neutralize the action so an engine restart cannot
        // re-deliver an emptied share as malformed.
        intent.action = Intent.ACTION_MAIN
        if (raw == null && subject == null) return
        val rawText = raw ?: subject ?: return
        val value = rawText.trim()
        if (value.isEmpty()) return
        // Cap at 2049 so an oversize payload reaches Dart as
        // oversize and is discarded whole, never silently cut
        // into a different URL.
        val capped = if (value.length > 2049) value.substring(0, 2049) else value
        synchronized(pendingShares) {
            if (pendingShares.any { it["value"] == capped }) return
            pendingShares.addLast(
                mapOf<String, Any?>(
                    "value" to capped,
                    "text" to capped,
                    "subject" to subject,
                    "mime" to type,
                    "hasStream" to hasStream,
                    "oversize" to ((raw?.length ?: 0) > 8192 ||
                        (subject?.length ?: 0) > 500),
                    "createdAtMs" to System.currentTimeMillis(),
                ),
            )
            while (pendingShares.size > 5) pendingShares.removeFirst()
        }
        shareTargetChannel?.invokeMethod("shareReceived", null)
    }

    // Cast: wired in configureFlutterEngine; released in onDestroy.
    internal var castManager: CastManager? = null

    // Stored so RepositoryManager (mega-repo plugins) can push added repos to
    // Dart. Set in configureFlutterEngine.
    internal var csChannel: MethodChannel? = null

    /**
     * Scope for an extension bridge: a failure inside third-party extension code
     * must not take the app down with it.
     *
     * MANGA Plus proved this the hard way — its static initialiser threw
     * `ExceptionInInitializerError` while resolving a class we didn't ship, on a
     * coroutine our `runCatching` never saw, and the default handler killed the
     * process mid-search. Extensions are arbitrary third-party code; any of them
     * can reference something we don't have.
     *
     * SupervisorJob so one failed call doesn't cancel the rest of the bridge, and
     * a handler so an escaped throwable is logged instead of fatal. The call that
     * failed this way never delivers its result — that request just hangs rather
     * than answering — but one stuck source in a fan-out beats the whole app
     * dying, and the log says which one it was.
     */
    internal fun extensionScope(tag: String): CoroutineScope = CoroutineScope(
        SupervisorJob() +
                Dispatchers.IO +
                CoroutineExceptionHandler { _, e ->
                    Log.e(TAG, "uncaught in $tag extension: ${e::class.java.name}: ${e.message}", e)
                },
    )

    /** Required by [FlutterEngineConfigurator]. Everything we register in
     *  [configureFlutterEngine] is torn down in onDestroy already, and the engine
     *  dies with this activity, so there is nothing extra to undo here. */
    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {}

    internal var playerOrientationObserver: PhoneOrientationObserver? = null

    internal var discordPresence: DiscordPresenceBridge? = null

    internal var configuredEngine: FlutterEngine? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        // Idempotent: called by hand in onCreate, and again if the fragment ever
        // does it too.
        if (configuredEngine === flutterEngine) return
        configuredEngine = flutterEngine
        registerCoreChannels(flutterEngine)
        registerPlayerChannels(flutterEngine)
        registerCloudStreamChannel(flutterEngine)
        registerExtensionChannels(flutterEngine)
        tvNativeKeyChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "hutatsu/tv_native_keys",
        ).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "setEnabled" -> {
                        tvNativeKeysEnabled =
                            call.argument<Boolean>("enabled") ?: false
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }

    }

    // Android 8.0–11 have no auto-enter API, so enter PiP here when the user
    // leaves via Home/Recents while a video is armed. Android 12+ is handled by
    // setAutoEnterEnabled above, so we skip it here to avoid a double trigger.
    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        flutterFragment.onUserLeaveHint()
        val autoEnter = if (phoneDockActive) phoneDockAutoPip else autoPipEnabled
        if (autoEnter &&
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            Build.VERSION.SDK_INT < Build.VERSION_CODES.S &&
            !isInPictureInPictureMode
        ) {
            pip.enter(null)
        }
    }

    // Re-push the params on entering, so the window opens with its actions
    // already attached rather than picking them up a frame later.
    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: android.content.res.Configuration,
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        if (isInPictureInPictureMode) {
            pip.onEntered()
            pip.applyParams()
        } else if (phoneDockActive) {
            requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
        }
    }

    // Known external video players (package -> display label).
    internal val knownPlayers = linkedMapOf(
        "com.mxtech.videoplayer.ad" to "MX Player",
        "com.mxtech.videoplayer.pro" to "MX Player Pro",
        "org.videolan.vlc" to "VLC",
        "is.xyz.mpv" to "mpv",
        "com.brouken.player" to "Just Player",
        "dev.anilbeesetti.nextplayer" to "Next Player",
        // SPlayer ships under two package ids (Play Store "All Video Player" and
        // the alt-store "Fast Video Player"); list both so whichever the user has
        // installed is detected. installedPlayers() filters to the present one.
        "com.young.simple.player" to "SPlayer",
        "com.ttee.leeplayer" to "SPlayer",
    )

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        // Flutter plugins (SAF folder picker, image picks) get their results
        // through the fragment; our own request codes are handled below.
        flutterFragment.onActivityResult(requestCode, resultCode, data)
        if (requestCode == TV_PLAYER_REQUEST) {
            val pos = if (data != null) longExtra(data, TvPlayerActivity.RESULT_POSITION) else -1L
            val dur = if (data != null) longExtra(data, TvPlayerActivity.RESULT_DURATION) else -1L
            val epIndex = data?.getIntExtra(TvPlayerActivity.RESULT_EP_INDEX, 0) ?: 0
            val playbackError = data?.getBooleanExtra(TvPlayerActivity.RESULT_PLAYBACK_ERROR, false) ?: false
            pendingTvResult?.let {
                try {
                    it.success(
                        mapOf(
                            "launched" to true,
                            "positionMs" to (if (pos > 0) pos else 0L),
                            "durationMs" to (if (dur > 0) dur else 0L),
                            "episodeIndex" to epIndex,
                            "playbackError" to playbackError,
                            "sourceLookupFailed" to
                                (data?.getBooleanExtra(TvPlayerActivity.RESULT_SOURCE_LOOKUP_FAILED, false) == true),
                        ),
                    )
                } catch (_: Exception) {}
            }
            pendingTvResult = null
            return
        }
        if (requestCode == VOICE_SEARCH_REQUEST) {
            val text = data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)
                ?.firstOrNull()
            pendingVoiceResult?.let {
                try {
                    when {
                        resultCode == RESULT_CANCELED -> it.success(null)
                        resultCode != RESULT_OK ->
                            it.error("voice_failed", "Voice recognition failed", null)
                        text.isNullOrBlank() ->
                            it.error("voice_no_match", "No title recognised", null)
                        else -> it.success(text)
                    }
                } catch (_: Exception) {}
            }
            pendingVoiceResult = null
            return
        }
        if (requestCode != EXT_PLAYER_REQUEST) return
        val pos = if (data != null) longExtra(data, "position", "extra_position") else -1L
        val dur = if (data != null) longExtra(data, "duration", "extra_duration") else -1L
        // "Played" = the player reported real progress or that it loaded the
        // media. Nothing reported → it failed / was dismissed → Dart falls back.
        val played = pos > 0 || dur > 0
        pendingPlayerResult?.let {
            try {
                it.success(
                    mapOf(
                        "launched" to true,
                        "played" to played,
                        "positionMs" to (if (pos > 0) pos else 0L),
                    ),
                )
            } catch (_: Exception) {}
        }
        pendingPlayerResult = null
    }

    override fun onDestroy() {
        companionRemote.detach(this)
        // Only the activity that owns the receiver tears it down (a recreated
        // activity may already have taken over).
        if (CompanionReceiver.activity === this) {
            CompanionReceiver.activity = null
            CompanionReceiver.channel = null
            CompanionReceiver.stop()
        }
        playerOrientationObserver?.disable()
        playerOrientationObserver = null
        discordPresence?.dispose()
        discordPresence = null
        phoneVoiceSearch?.dispose()
        phoneVoiceSearch = null
        // A voice dialog outliving the activity must still complete its
        // Dart future (as a cancel), never leave the mic stuck listening.
        pendingVoiceResult?.let { try { it.success(null) } catch (_: Exception) {} }
        pendingVoiceResult = null
        pip.unregister()
        releaseRetriever()
        executor.shutdown()
        csExecutor.shutdown()
        csReadPool.shutdown()
        csPlayPool.shutdown()
        castManager?.release()
        tvBridge = null
        PhonePlayerBridge.dispose()
        if (com.lagradost.cloudstream3.CommonActivity.activity === this) {
            com.lagradost.cloudstream3.CommonActivity.setActivityInstance(null)
        }
        super.onDestroy()
    }

    // ── Background "new episode" subscriptions (CloudStream-style) ─────────────
}
