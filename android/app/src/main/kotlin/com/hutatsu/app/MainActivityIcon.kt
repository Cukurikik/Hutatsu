package com.hutatsu.app

import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.util.Log

// Extracted from MainActivity (god file ronde 5): extension functions
// on MainActivity, same package. Pure mechanical move, no behavior change.

/// The enabled alias, or "crescent" when nothing has been set. A component
/// left at COMPONENT_ENABLED_STATE_DEFAULT takes the manifest's
/// android:enabled, which is true only for the Crescent alias — so that is
/// what an untouched install is really showing. Must match
/// `AppIconService.defaultId` and the manifest.
internal fun MainActivity.currentIconAlias(): String {
    val pm = packageManager
    for ((id, cls) in ICON_ALIASES) {
        val state = pm.getComponentEnabledSetting(ComponentName(this, cls))
        if (state == PackageManager.COMPONENT_ENABLED_STATE_ENABLED) return id
    }
    return "crescent"
}

/// Enables [id]'s alias and disables the others.
///
/// Order matters: enable first, then disable. Disabling the live launcher
/// component before another exists can leave the app with no launcher entry
/// at all if the process is killed in between — which Android often does
/// right here, since removing the running component tears down the task.
/// DONT_KILL_APP asks it not to; launchers vary in whether they honour it,
/// so the UI warns that the app may close.
internal fun MainActivity.applyIconAlias(id: String) {
    val pm = packageManager
    val target = ICON_ALIASES[id] ?: return
    pm.setComponentEnabledSetting(
        ComponentName(this, target),
        PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
        PackageManager.DONT_KILL_APP,
    )
    for ((other, cls) in ICON_ALIASES) {
        if (other == id) continue
        pm.setComponentEnabledSetting(
            ComponentName(this, cls),
            PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
            PackageManager.DONT_KILL_APP,
        )
    }
}

/// Whether the legacy Zangetsu app (`com.spyou.watch_app`) is installed.
/// Hutatsu ships under a different applicationId, so it can never
/// replace the old install — this is how Settings knows whether to offer
/// the one-tap removal.
internal fun MainActivity.isLegacyAppInstalled(): Boolean {
    return try {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.getPackageInfo(
                "com.spyou.watch_app",
                PackageManager.PackageInfoFlags.of(0),
            )
        } else {
            @Suppress("DEPRECATION")
            packageManager.getPackageInfo("com.spyou.watch_app", 0)
        }
        true
    } catch (e: PackageManager.NameNotFoundException) {
        false
    }
}

/// Opens the system uninstall dialog for the legacy app. There is no
/// silent path: ACTION_DELETE always asks the user to confirm, and no
/// permission is needed.
internal fun MainActivity.uninstallLegacyApp() {
    val intent =
        Intent(Intent.ACTION_DELETE, Uri.parse("package:com.spyou.watch_app")).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
    startActivity(intent)
}

/// Collapses the home screen back to ONE icon after an update that adds an
/// alias - and, on phones, removes MainActivity's own launcher entry, which
/// the main manifest keeps so `flutter run` can find a launch activity in
/// the source manifest (the tool ignores activity-aliases; release strips
/// the filter, debug cannot - so the duplicate is removed here at runtime).
///
/// An alias the user explicitly picked stays explicitly enabled across an
/// app update - that persistence is the entire reason the icon switcher
/// works at all. A newly shipped alias, though, arrives untouched, so it
/// takes the manifest's android:enabled, which is true for [MANIFEST_ICON].
/// Both carry a LAUNCHER intent-filter, so on the update that introduced
/// the crescent, everyone who had ever picked an icon got TWO Hutatsu
/// entries on their home screen. (Verified on device: component overrides
/// survive an upgrade, and an untouched alias is live from the manifest.)
///
/// The one we keep is the one they just tapped. That is not only the least
/// surprising answer, it is the only one that cannot kill the app -
/// disabling the component a task was launched from tears that task down,
/// and DONT_KILL_APP is a request launchers are free to ignore.
///
/// The MainActivity part only runs when this launch came from an alias, for
/// the same reason: a launch from MainActivity's own icon (or from
/// `flutter run`, which starts MainActivity directly) must not disable the
/// component its own task is running from. The next launch from the alias
/// icon settles it instead. A launch that did not come from an icon (a
/// share, a notification, a deep link) likewise leaves it for next time.
internal fun MainActivity.reconcileIconAliases() {
    val pm = packageManager
    val live = ICON_ALIASES.filter { (id, cls) ->
        when (pm.getComponentEnabledSetting(ComponentName(this, cls))) {
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
            PackageManager.COMPONENT_ENABLED_STATE_DEFAULT -> id == MANIFEST_ICON
            else -> false
        }
    }
    if (live.size >= 2) {
        val launched = intent?.component?.className ?: return
        val keep = live.entries.firstOrNull { it.value == launched } ?: return
        Log.i(MainActivity.TAG, "Two launcher icons after update; keeping ${keep.key}")
        applyIconAlias(keep.key)
    }
    reconcileMainActivityLauncher(live.isNotEmpty())
}

/// Disables MainActivity's own MAIN + LAUNCHER entry on phones, leaving the
/// enabled alias as the single home-screen icon.
///
/// Enabling an alias and disabling the activity it targets is the standard
/// dynamic-icon pattern: the alias still launches the activity, only its
/// own launcher entry disappears. TV is excluded - its home entry is
/// MainActivity's LEANBACK_LAUNCHER filter and the aliases carry no LEANBACK
/// category, so on TV there is no duplicate to remove and disabling the
/// activity would drop the app from the TV home screen entirely.
internal fun MainActivity.reconcileMainActivityLauncher(hasLiveAlias: Boolean) {
    if (!hasLiveAlias) return
    if (packageManager.hasSystemFeature(PackageManager.FEATURE_LEANBACK)) return
    val pm = packageManager
    val main = ComponentName(this, MAIN_ACTIVITY)
    val mainLive = when (pm.getComponentEnabledSetting(main)) {
        PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
        PackageManager.COMPONENT_ENABLED_STATE_DEFAULT -> true
        else -> false
    }
    if (!mainLive) return
    val launched = intent?.component?.className ?: return
    if (launched !in ICON_ALIASES.values) return
    Log.i(MainActivity.TAG, "Disabling MainActivity launcher; keeping alias icon")
    pm.setComponentEnabledSetting(
        main,
        PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
        PackageManager.DONT_KILL_APP,
    )
}
