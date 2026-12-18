package com.hutatsu.app

import android.content.Intent
import androidx.work.Constraints
import androidx.work.NetworkType
import androidx.work.BackoffPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import com.hutatsu.app.cloudstream.RepoManager
import com.hutatsu.app.cloudstream.SubscriptionWorker
import io.flutter.embedding.engine.FlutterEngine
import java.util.concurrent.TimeUnit
import io.flutter.plugin.common.MethodChannel

// Extracted from MainActivity (god file ronde 5): extension functions
// on MainActivity, same package. Pure mechanical move, no behavior change.

internal fun MainActivity.registerCloudStreamChannel(flutterEngine: FlutterEngine) {
    // CloudStream channel: install repos and drive `.cs3` plugins' search /
    // load / loadLinks. All handlers run on [csExecutor] (network + plugin
    // work is blocking) and post back via runOnUiThread; any failure is
    // surfaced to Dart as a "cs_error".
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "zangetsu/cloudstream")
        .also { csChannel = it }
        .setMethodCallHandler { call, result ->
            when (call.method) {
                // Solve Cloudflare for [url] in the WebView solver and hand back
                // the clearance cookie + matching User-Agent, so the JS-provider
                // fetch layer (Dart) can attach them to its own requests. Runs
                // off the main thread (solve() blocks on a WebView latch).
                "solveCloudflare" -> {
                    val url = call.argument<String>("url")
                    if (url.isNullOrBlank()) {
                        result.error("bad_args", "url required", null)
                        return@setMethodCallHandler
                    }
                    csExecutor.execute {
                        val solved = try {
                            com.lagradost.cloudstream3.network.CfWebViewSolver.solve(url)
                        } catch (e: Exception) {
                            null
                        }
                        runOnUiThread {
                            if (solved != null) {
                                result.success(
                                    mapOf(
                                        "cookie" to solved.cookie,
                                        "userAgent" to solved.userAgent,
                                    ),
                                )
                            } else {
                                result.success(null)
                            }
                        }
                    }
                }
                // Add (or refresh) a repo: fetch its catalog only — does NOT
                // download/install anything. The user installs plugins one by
                // one via "installPlugin". Returns the repo name + its full
                // advertised plugin list (the catalog).
                "addRepo" -> {
                    val url = call.argument<String>("url")
                    csExecutor.execute {
                        try {
                            val (repoName, plugins) = repo.loadRepo(url ?: "")
                            val info = mapOf(
                                "name" to repoName,
                                "url" to (url ?: ""),
                                "plugins" to plugins.map { it.toMap() },
                            )
                            runOnUiThread { result.success(info) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("cs_error", e.message, null) }
                        }
                    }
                }
                // Install ONE plugin (download its .cs3 + load it). Returns the
                // updated installed-source list so Dart can rebuild.
                "installPlugin" -> {
                    val cs3Url = call.argument<String>("url")
                    val internalName = call.argument<String>("internalName")
                    val version = call.argument<Int>("version") ?: 1
                    val repoUrl = call.argument<String>("repoUrl") ?: ""
                    csExecutor.execute {
                        try {
                            val file = repo.download(
                                cs3Url ?: "",
                                internalName ?: "",
                                version,
                                repoUrl,
                            )
                            // Surface a genuine load failure instead of a
                            // false "installed": some sources need a newer
                            // CloudStream API than this build provides.
                            var ok = host.loadPlugin(file)
                            // Plugins that cast the load context to an
                            // AppCompatActivity hard-fail above (we're a
                            // FlutterActivity). Retry them against a real
                            // AppCompatActivity, then re-check registration.
                            if (!ok) {
                                loadPluginsViaActivity(host.pendingActivityLoads())
                                ok = host.isLoaded(file)
                            }
                            if (ok) {
                                runOnUiThread { result.success(host.installedApis()) }
                            } else {
                                runOnUiThread {
                                    result.error(
                                        "cs_load_failed",
                                        "Couldn't load this source — it may need a newer app version.",
                                        null,
                                    )
                                }
                            }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("cs_error", e.message, null) }
                        }
                    }
                }
                // Uninstall ONE plugin, repo-scoped by repoUrl (so two repos'
                // same-named plugins uninstall independently). Falls back to
                // the legacy by-internalName delete when no repoUrl is known.
                "uninstallPlugin" -> {
                    val internalName = call.argument<String>("internalName") ?: ""
                    val repoUrl = call.argument<String>("repoUrl") ?: ""
                    csExecutor.execute {
                        try {
                            if (repoUrl.isNotEmpty()) {
                                host.deleteByRepoPlugin(
                                    com.hutatsu.app.cloudstream.RepoManager.repoTag(repoUrl),
                                    internalName,
                                )
                            } else {
                                host.deleteByInternalNames(setOf(internalName))
                            }
                            runOnUiThread { result.success(host.installedApis()) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("cs_error", e.message, null) }
                        }
                    }
                }
                // Directory the Dart trust gate stages .cs3 downloads in.
                "cs3Dir" -> result.success(repo.cacheDir().absolutePath)
                // Load one already-verified+pinned .cs3 file (Dart gate
                // downloaded to staging, confirmed, renamed, pinned).
                // PluginHost re-checks the pin before its classloader.
                "loadPluginFile" -> {
                    val path = call.argument<String>("path")
                    if (path.isNullOrBlank()) {
                        result.error("bad_args", "path required", null)
                        return@setMethodCallHandler
                    }
                    csExecutor.execute {
                        try {
                            val file = java.io.File(path)
                            var ok = host.loadPlugin(file)
                            if (!ok) {
                                loadPluginsViaActivity(host.pendingActivityLoads())
                                ok = host.isLoaded(file)
                            }
                            if (ok) {
                                runOnUiThread { result.success(host.installedApis()) }
                            } else {
                                runOnUiThread {
                                    result.error(
                                        "cs_load_failed",
                                        "Couldn't load this source — it may need a newer app version.",
                                        null,
                                    )
                                }
                            }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("cs_error", e.message, null) }
                        }
                    }
                }
                "listSources" -> {
                    val verifiedFiles = call.argument<List<String>>("files")?.toSet()
                    csExecutor.execute {
                        try {
                            // Plugins with a cached source list stay dormant
                            // and load on first use; only new, updated or
                            // eager-only plugins load now (loading all of them
                            // every launch got the TV app killed for memory).
                            // Dart boot verification passes the verified
                            // file names; quarantined/foreign files are
                            // excluded here and refused by the loader gate.
                            val files = repo.cachedFiles().filter {
                                verifiedFiles == null || it.name in verifiedFiles
                            }
                            host.prepareSources(files)
                            // Retry any that hard-failed on the AppCompatActivity
                            // cast against a real activity, so they survive a
                            // restart.
                            loadPluginsViaActivity(host.pendingActivityLoads())
                            // Plugins that defer registerMainAPI to
                            // afterPluginsLoadedEvent register now.
                            host.firePluginsLoaded()
                            host.saveApiCache(files)
                            val apis = host.installedApis()
                            runOnUiThread { result.success(apis) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("cs_error", e.message, null) }
                        }
                    }
                }
                // In-app DNS-over-HTTPS for CS sources (opt-in; 0 = Off).
                "getDns" -> result.success(host.dnsChoice())
                "setDns" -> {
                    val choice = call.argument<Int>("choice") ?: 0
                    csExecutor.execute {
                        runCatching { host.setDns(choice) }
                        runOnUiThread { result.success(true) }
                    }
                }
                // Mirror CS subscriptions to native + (re)schedule the periodic
                // background "new episode" worker. Merges so the worker's
                // advanced episode counts survive a re-sync from Dart.
                "syncSubscriptions" -> {
                    @Suppress("UNCHECKED_CAST")
                    val incoming =
                        (call.argument<List<Map<String, Any?>>>("subs") ?: emptyList())
                    csExecutor.execute {
                        runCatching { mergeSubscriptions(incoming) }
                        runOnUiThread { result.success(true) }
                    }
                }
                // The new-episode alerts the background worker raised while the
                // app wasn't looking, as JSON; clears the queue. Dart records
                // them into the Notifications list.
                "takePendingEpisodeAlerts" -> {
                    val prefs = getSharedPreferences(
                        "zangetsu_cs",
                        android.content.Context.MODE_PRIVATE,
                    )
                    val raw = prefs.getString("pending_alerts", null)
                    if (!raw.isNullOrEmpty()) {
                        prefs.edit().remove("pending_alerts").apply()
                    }
                    result.success(raw)
                }
                // Run the CS subscription check once, now (e.g. "Check now").
                "checkSubscriptionsNow" -> {
                    runCatching {
                        WorkManager.getInstance(applicationContext).enqueue(
                            OneTimeWorkRequestBuilder<SubscriptionWorker>()
                                .setBackoffCriteria(
                                    BackoffPolicy.EXPONENTIAL, 30, TimeUnit.MINUTES,
                                )
                                .setConstraints(
                                    Constraints.Builder()
                                        .setRequiredNetworkType(NetworkType.CONNECTED)
                                        .build(),
                                )
                                .build(),
                        )
                    }
                    result.success(true)
                }
                "deleteRepo" -> {
                    @Suppress("UNCHECKED_CAST")
                    val files = (call.argument<List<String>>("files") ?: emptyList())
                    csExecutor.execute {
                        try {
                            host.deleteByFiles(files.toSet())
                            val apis = host.installedApis()
                            runOnUiThread { result.success(apis) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("cs_error", e.message, null) }
                        }
                    }
                }
                // Check a repo for updates: re-fetch its catalog and re-install
                // ONLY the plugins that are currently installed whose version
                // changed (never auto-installs new ones). Returns fresh catalog
                // + the updated source list.
                "updateRepo" -> {
                    val url = call.argument<String>("url")
                    csExecutor.execute {
                        try {
                            val (repoName, plugins) = repo.loadRepo(url ?: "")
                            val installed = host.installedFileIds() // "name@ver[@tag]"
                            // Tag is per-REPO (the repo url the user added), so
                            // updating one repo never touches another repo's
                            // same-named plugin.
                            val tag = com.hutatsu.app.cloudstream.RepoManager
                                .repoTag(url ?: "")
                            var updated = 0 // plugins actually re-downloaded
                            for (plugin in plugins) {
                                // Only update THIS repo's copy: its tagged file
                                // or a legacy un-tagged one (1 '@').
                                val mine = installed.any {
                                    it.substringBefore('@') == plugin.internalName &&
                                            (it.endsWith("@$tag") || it.count { c -> c == '@' } == 1)
                                }
                                if (!mine) continue
                                val newId = "${plugin.internalName}@${plugin.version}@$tag"
                                if (installed.contains(newId)) continue // already current
                                try {
                                    host.deleteByRepoPlugin(tag, plugin.internalName)
                                    host.loadPlugin(repo.download(plugin))
                                    updated++
                                } catch (_: Exception) { /* skip a bad plugin */ }
                            }
                            val info = mapOf(
                                "name" to repoName,
                                "url" to (url ?: ""),
                                "plugins" to plugins.map { it.toMap() },
                                "sources" to host.installedApis(),
                                "updated" to updated,
                            )
                            runOnUiThread { result.success(info) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("cs_error", e.message, null) }
                        }
                    }
                }
                // READ-ONLY update check: re-fetch a repo's catalog and report
                // which currently-installed plugins have a newer version online,
                // WITHOUT downloading anything. Never mutates plugins/disk/state,
                // so it can't affect playback or installed sources. Returns
                // { url, outdated:[{internalName,name,url,installedVersion,onlineVersion}] }.
                "checkRepoUpdates" -> {
                    val url = call.argument<String>("url")
                    csReadPool.execute {
                        try {
                            val load = repo.loadRepoStrict(url ?: "")
                            val plugins = load.plugins
                            val installed = host.installedFileIds() // "name@ver[@tag]"
                            val tag = com.hutatsu.app.cloudstream.RepoManager
                                .repoTag(url ?: "")
                            val outdated = mutableListOf<Map<String, Any?>>()
                            for (plugin in plugins) {
                                // THIS repo's installed copy (tagged or legacy).
                                // Use the HIGHEST installed version: an older `.cs3`
                                // left on disk (stale/mismatched tag from a past
                                // update) must NOT make a current plugin look
                                // outdated. With firstOrNull the leftover old file
                                // could win → a false, sticky "update available".
                                val installedVersion = installed
                                    .filter {
                                        it.substringBefore('@') == plugin.internalName &&
                                                (it.endsWith("@$tag") || it.count { c -> c == '@' } == 1)
                                    }
                                    .mapNotNull { it.split('@').getOrNull(1)?.toIntOrNull() }
                                    .maxOrNull() ?: continue
                                if (plugin.version > installedVersion) {
                                    outdated.add(
                                        mapOf(
                                            "internalName" to plugin.internalName,
                                            "name" to plugin.name,
                                            "url" to plugin.url,
                                            "installedVersion" to installedVersion,
                                            "onlineVersion" to plugin.version,
                                            "integrityHash" to plugin.integrityHash,
                                        ),
                                    )
                                }
                            }
                            val info = mapOf(
                                "url" to (url ?: ""),
                                "name" to load.name,
                                "plugins" to plugins.map { it.toMap() },
                                "failedLists" to load.failedLists,
                                "outdated" to outdated,
                            )
                            runOnUiThread { result.success(info) }
                        } catch (e: Exception) {
                            val details =
                                (e as? com.hutatsu.app.cloudstream.RepoManager.RepoHttpException)
                                    ?.let {
                                        mapOf(
                                            "status" to it.status,
                                            "retryAfterSeconds" to it.retryAfterSeconds,
                                        )
                                    }
                            runOnUiThread { result.error("cs_error", e.message, details) }
                        }
                    }
                }
                // Update ONE installed plugin to a specific version: drop its old
                // cached `.cs3` (repo-scoped) and download + load the new one.
                // Mirrors updateRepo's inner loop for a single plugin. Returns the
                // refreshed source list.
                "updatePlugin" -> {
                    val cs3Url = call.argument<String>("url") ?: ""
                    val internalName = call.argument<String>("internalName") ?: ""
                    val version = call.argument<Int>("version") ?: 1
                    val repoUrl = call.argument<String>("repoUrl") ?: ""
                    csExecutor.execute {
                        try {
                            val tag = com.hutatsu.app.cloudstream.RepoManager
                                .repoTag(repoUrl)
                            host.deleteByRepoPlugin(tag, internalName)
                            host.loadPlugin(
                                repo.download(cs3Url, internalName, version, repoUrl),
                            )
                            val apis = host.installedApis()
                            runOnUiThread { result.success(apis) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("cs_error", e.message, null) }
                        }
                    }
                }
                "getHome" -> {
                    val name = call.argument<String>("name")
                    csReadPool.execute {
                        try {
                            val res = host.getHome(name ?: "")
                            // Serialize on THIS background thread, not the UI
                            // thread. Handing Flutter a big nested List<Map>
                            // makes the platform-channel codec encode it on the
                            // main thread, which skips frames on large feeds
                            // (e.g. MovieBox). A single JSON string encodes
                            // cheaply on the main thread; Dart decodes it off
                            // the UI thread.
                            val json = org.json.JSONArray(res).toString()
                            runOnUiThread { result.success(json) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("cs_error", e.message, null) }
                        }
                    }
                }
                // One further page of a single mainPage category, for the
                // "See all" browse grid's infinite scroll. Additive — returns
                // a flat list of item maps (decoded like `search`).
                "getMainPagePaged" -> {
                    val name = call.argument<String>("name")
                    val data = call.argument<String>("data")
                    val page = call.argument<Int>("page") ?: 1
                    val apiName = call.argument<String>("apiName")
                    csReadPool.execute {
                        try {
                            val res = host.getMainPagePaged(
                                apiName ?: "",
                                name ?: "",
                                data ?: "",
                                page,
                            )
                            runOnUiThread { result.success(res) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("cs_error", e.message, null) }
                        }
                    }
                }
                "search" -> {
                    val name = call.argument<String>("name")
                    val query = call.argument<String>("query")
                    csReadPool.execute {
                        try {
                            val res = host.search(name ?: "", query ?: "")
                            runOnUiThread { result.success(res) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("cs_error", e.message, null) }
                        }
                    }
                }
                // Status-reporting search for the source-health feature:
                // returns {items, error?} so callers can tell an honest empty
                // result from a timed-out / broken source (plain `search`
                // collapses both to []).
                "searchStatus" -> {
                    val name = call.argument<String>("name")
                    val query = call.argument<String>("query")
                    csReadPool.execute {
                        try {
                            val res = host.searchWithStatus(name ?: "", query ?: "")
                            runOnUiThread { result.success(res) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("cs_error", e.message, null) }
                        }
                    }
                }
                "load" -> {
                    val name = call.argument<String>("name")
                    val url = call.argument<String>("url")
                    val category = call.argument<String>("category") ?: "sub"
                    csReadPool.execute {
                        try {
                            val res = host.load(name ?: "", url ?: "", category)
                            runOnUiThread { result.success(res) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("cs_error", e.message, null) }
                        }
                    }
                }
                "loadLinks" -> {
                    val name = call.argument<String>("name")
                    val data = call.argument<String>("data")
                    val fast = call.argument<Boolean>("fast") ?: false
                    // Playback (fast) gets its own lane so a pool clogged
                    // by dead servers can't starve pressing play.
                    val lane = if (fast) csPlayPool else csReadPool
                    lane.execute {
                        try {
                            val res = host.loadLinks(name ?: "", data ?: "", fast)
                            runOnUiThread { result.success(res) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("cs_error", e.message, null) }
                        }
                    }
                }
                // A hunt the viewer walked away from (back during "Finding…").
                // Stops it natively instead of letting dead servers hold a
                // pool thread to their cap.
                "cancelLinks" -> {
                    val name = call.argument<String>("name")
                    val data = call.argument<String>("data")
                    csReadPool.execute {
                        try {
                            host.cancelSession(name ?: "", data ?: "")
                            runOnUiThread { result.success(null) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("cs_error", e.message, null) }
                        }
                    }
                }
                // Links gathered so far for an episode whose resolve is still
                // running in the background (see PluginHost.polledLinks).
                // Read-only and cheap — it never starts a resolve.
                "pollLinks" -> {
                    val name = call.argument<String>("name")
                    val data = call.argument<String>("data")
                    csReadPool.execute {
                        try {
                            val res = host.polledLinks(name ?: "", data ?: "")
                            runOnUiThread { result.success(res) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("cs_error", e.message, null) }
                        }
                    }
                }
                // Does this source's plugin expose its own settings UI?
                "hasPluginSettings" -> {
                    val name = call.argument<String>("name")
                    try {
                        result.success(host.hasSettings(name ?: ""))
                    } catch (e: Exception) {
                        result.error("cs_error", e.message, null)
                    }
                }
                // Open the plugin's own settings UI in a dedicated
                // AppCompatActivity (plugins cast the Context to one).
                "openPluginSettings" -> {
                    val name = call.argument<String>("name")
                    runOnUiThread {
                        try {
                            val intent = android.content.Intent(
                                this,
                                com.hutatsu.app.cloudstream.CloudStreamSettingsActivity::class.java,
                            ).putExtra(
                                com.hutatsu.app.cloudstream.CloudStreamSettingsActivity.EXTRA_API_NAME,
                                name,
                            )
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("cs_error", e.message, null)
                        }
                    }
                }
                // Clear this plugin's own DataStore-backed settings + its
                // site's cookies — narrow reset when a plugin's saved
                // state (login, chosen server, prefs) has gone stale.
                // Never touches any other plugin or the shared cookie jar.
                "resetPluginData" -> {
                    val name = call.argument<String>("name")
                    try {
                        result.success(host.resetPluginData(name ?: ""))
                    } catch (e: Exception) {
                        result.error("cs_error", e.message, null)
                    }
                }
                // The source's CURRENT mainUrl, read fresh off the loaded
                // plugin rather than the value captured when sources were
                // listed — see PluginHost.liveMainUrl. Used by the
                // Cloudflare-solve action so it targets the domain the
                // source actually uses right now.
                "liveMainUrl" -> {
                    val name = call.argument<String>("name")
                    try {
                        result.success(host.liveMainUrl(name ?: ""))
                    } catch (e: Exception) {
                        result.error("cs_error", e.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }
}
