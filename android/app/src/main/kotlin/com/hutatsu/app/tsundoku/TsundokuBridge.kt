package com.hutatsu.app.tsundoku

import android.content.Context
import android.content.Intent
import com.hutatsu.app.SourcePrefsCodec
import com.hutatsu.app.mihon.MihonFilterJson
import com.hutatsu.app.mihon.MihonJson
import com.hutatsu.app.mihon.SourceWebViewActivity
import eu.kanade.tachiyomi.network.interceptor.CloudflareRequiredException
import eu.kanade.tachiyomi.source.ConfigurableSource
import eu.kanade.tachiyomi.source.NovelSource
import eu.kanade.tachiyomi.source.model.SChapterImpl
import eu.kanade.tachiyomi.source.model.SMangaImpl
import eu.kanade.tachiyomi.source.online.HttpSource
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

private val tsundokuMangaLocks =
    java.util.concurrent.ConcurrentHashMap<String, Mutex>()
private fun tsundokuMangaLock(key: String): Mutex =
    tsundokuMangaLocks.getOrPut(key) { Mutex() }

private class TsundokuChapterEntry(
    val mangaUrl: String,
    val chapter: eu.kanade.tachiyomi.source.model.SChapter,
)
private val tsundokuChapterCache =
    java.util.concurrent.ConcurrentHashMap<String, TsundokuChapterEntry>()

/**
 * Tsundoku novel-DEX bridge (ronde 53), channel `zangetsu/tsundoku`.
 * Twin of MihonBridge for catalogue/detail/chapter, with the leaf
 * swapped: `getText` runs getPageList (one Page) then
 * NovelSource.fetchPageText and returns chapter HTML. Loading goes
 * only through TsundokuExtensionLoader, whose DexTrustMirror check
 * runs before any DexClassLoader exists. JSON shapes reuse MihonJson
 * (SManga/SChapter model is shared), filters reuse MihonFilterJson.
 */
class TsundokuBridge(
    private val context: Context,
    private val scope: CoroutineScope,
) {
    companion object {
        private var pendingSolve: MethodChannel.Result? = null
        fun beginCloudflareSolve(result: MethodChannel.Result) {
            pendingSolve?.let { runCatching { it.success(false) } }
            pendingSolve = result
        }
        fun finishCloudflareSolve() {
            pendingSolve?.let { runCatching { it.success(true) } }
            pendingSolve = null
        }
    }

    fun attach(channel: MethodChannel) {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "installExtension" -> {
                    val apkPath = call.argument<String>("apkPath")
                    if (apkPath.isNullOrBlank()) {
                        result.error("BAD_ARGS", "apkPath is required", null)
                        return@setMethodCallHandler
                    }
                    scope.launch(Dispatchers.IO) {
                        val r = TsundokuExtensionLoader.load(context, File(apkPath))
                        r.getOrNull()?.let(TsundokuSourceManager::register)
                        withContext(Dispatchers.Main) {
                            r.fold(
                                onSuccess = { result.success(true) },
                                onFailure = { err ->
                                    android.util.Log.e("TsundokuLoad", "extension load failed", err)
                                    val root = generateSequence(err as Throwable) { it.cause }.last()
                                    val detail = "${err::class.java.simpleName}: ${err.message}" +
                                        if (root !== err) {
                                            " | cause: ${root::class.java.simpleName}: ${root.message}"
                                        } else ""
                                    result.error("LOAD", detail, null)
                                },
                            )
                        }
                    }
                }
                "apkTrustInfo" -> {
                    val apkPath = call.argument<String>("apkPath")
                    if (apkPath.isNullOrBlank()) {
                        result.error("BAD_ARGS", "apkPath is required", null)
                        return@setMethodCallHandler
                    }
                    scope.launch(Dispatchers.IO) {
                        val info = com.hutatsu.app.dexgate.ApkTrust.info(context, apkPath)
                        withContext(Dispatchers.Main) { result.success(info) }
                    }
                }
                "dexTrustMirrorPath" -> result.success(
                    com.hutatsu.app.dexgate.DexTrustMirror.mirrorFile(context).absolutePath,
                )
                "loadInstalled" -> {
                    val dir = call.argument<String>("dir")
                    if (dir.isNullOrBlank()) {
                        result.error("BAD_ARGS", "dir is required", null)
                        return@setMethodCallHandler
                    }
                    scope.launch(Dispatchers.IO) {
                        val verified = call.argument<List<String>>("files")?.toSet()
                        File(dir).listFiles { f -> f.extension == "apk" }
                            ?.filter { verified == null || it.name in verified }
                            ?.forEach { apkFile ->
                                TsundokuExtensionLoader.load(context, apkFile)
                                    .getOrNull()
                                    ?.let(TsundokuSourceManager::register)
                            }
                        withContext(Dispatchers.Main) { result.success(true) }
                    }
                }
                "listSources" -> result.success(sourcesJson(TsundokuSourceManager.installed()))
                "clearHttpCache" -> scope.runReporting(result, "CLEAR_CACHE") {
                    (TsundokuSourceManager.all().firstOrNull() as? HttpSource)
                        ?.client?.cache?.evictAll()
                    "true"
                }
                "getPopular" -> {
                    val sourceId = call.sourceId(result) ?: return@setMethodCallHandler
                    val page = call.argument<Int>("page") ?: 1
                    val src = TsundokuSourceManager.get(sourceId) ?: run {
                        result.error("NO_SOURCE", "Source $sourceId not found", null)
                        return@setMethodCallHandler
                    }
                    scope.runReporting(result, "POPULAR") {
                        MihonJson.mangasToJson(src.getPopularManga(page).mangas)
                    }
                }
                "getLatest" -> {
                    val sourceId = call.sourceId(result) ?: return@setMethodCallHandler
                    val page = call.argument<Int>("page") ?: 1
                    val src = TsundokuSourceManager.get(sourceId) ?: run {
                        result.error("NO_SOURCE", "Source $sourceId not found", null)
                        return@setMethodCallHandler
                    }
                    scope.runReporting(result, "LATEST") {
                        MihonJson.mangasToJson(src.getLatestUpdates(page).mangas)
                    }
                }
                "getFilterList" -> {
                    val sourceId = call.sourceId(result) ?: return@setMethodCallHandler
                    val src = TsundokuSourceManager.get(sourceId) ?: run {
                        result.error("NO_SOURCE", "Source $sourceId not found", null)
                        return@setMethodCallHandler
                    }
                    scope.runReporting(result, "FILTERS") {
                        MihonFilterJson.filterListToJson(src.getFilterList())
                    }
                }
                "search" -> {
                    val sourceId = call.sourceId(result) ?: return@setMethodCallHandler
                    val query = call.argument<String>("query") ?: ""
                    val page = call.argument<Int>("page") ?: 1
                    val filtersJson = call.argument<String>("filters")
                    val src = TsundokuSourceManager.get(sourceId) ?: run {
                        result.error("NO_SOURCE", "Source $sourceId not found", null)
                        return@setMethodCallHandler
                    }
                    scope.runReporting(result, "SEARCH") {
                        val fl = src.getFilterList().also {
                            if (!filtersJson.isNullOrBlank()) {
                                MihonFilterJson.applySelectionJson(it, filtersJson)
                            }
                        }
                        MihonJson.mangasToJson(src.getSearchManga(page, query, fl).mangas)
                    }
                }
                "getDetails" -> {
                    val sourceId = call.sourceId(result) ?: return@setMethodCallHandler
                    val url = call.argument<String>("url") ?: run {
                        result.error("BAD_ARGS", "url required", null); return@setMethodCallHandler
                    }
                    val src = TsundokuSourceManager.get(sourceId) ?: run {
                        result.error("NO_SOURCE", "Source $sourceId not found", null)
                        return@setMethodCallHandler
                    }
                    scope.runReporting(result, "DETAILS") {
                        val stub = SMangaImpl().apply { this.url = url }
                        val update = tsundokuMangaLock("$sourceId:$url").withLock {
                            src.getMangaUpdate(
                                manga = stub,
                                chapters = emptyList(),
                                fetchDetails = true,
                                fetchChapters = false,
                            )
                        }
                        MihonJson.mangaToJson(update.manga).apply { put("url", url) }.toString()
                    }
                }
                "getChapters" -> {
                    val sourceId = call.sourceId(result) ?: return@setMethodCallHandler
                    val url = call.argument<String>("url") ?: run {
                        result.error("BAD_ARGS", "url required", null); return@setMethodCallHandler
                    }
                    val src = TsundokuSourceManager.get(sourceId) ?: run {
                        result.error("NO_SOURCE", "Source $sourceId not found", null)
                        return@setMethodCallHandler
                    }
                    scope.runReporting(result, "CHAPTERS") {
                        val stub = SMangaImpl().apply { this.url = url }
                        val update = tsundokuMangaLock("$sourceId:$url").withLock {
                            src.getMangaUpdate(
                                manga = stub,
                                chapters = emptyList(),
                                fetchDetails = false,
                                fetchChapters = true,
                            )
                        }
                        update.chapters.forEach { ch ->
                            tsundokuChapterCache["$sourceId:${ch.url}"] =
                                TsundokuChapterEntry(url, ch)
                        }
                        MihonJson.chaptersToJson(update.chapters)
                    }
                }
                // Novel leaf: one Page from getPageList, then fetchPageText.
                "getText" -> {
                    val sourceId = call.sourceId(result) ?: return@setMethodCallHandler
                    val chapterUrl = call.argument<String>("url") ?: run {
                        result.error("BAD_ARGS", "url required", null); return@setMethodCallHandler
                    }
                    val src = TsundokuSourceManager.get(sourceId) ?: run {
                        result.error("NO_SOURCE", "Source $sourceId not found", null)
                        return@setMethodCallHandler
                    }
                    val novel = src as? NovelSource ?: run {
                        result.error("NO_SOURCE", "Source $sourceId is not a novel source", null)
                        return@setMethodCallHandler
                    }
                    scope.runReporting(result, "TEXT") {
                        val cached = tsundokuChapterCache["$sourceId:$chapterUrl"]
                        val chapter = cached?.chapter ?: SChapterImpl().apply {
                            this.url = chapterUrl
                            this.name = ""
                        }
                        val pages = try {
                            src.getPageList(chapter)
                        } catch (e: Exception) {
                            val mangaUrl = cached?.mangaUrl ?: throw e
                            tsundokuMangaLock("$sourceId:$mangaUrl").withLock {
                                src.getMangaUpdate(
                                    manga = SMangaImpl().apply { this.url = mangaUrl },
                                    chapters = emptyList(),
                                    fetchDetails = false,
                                    fetchChapters = true,
                                )
                            }
                            src.getPageList(cached.chapter)
                        }
                        val page = pages.firstOrNull()
                            ?: return@runReporting ""
                        novel.fetchPageText(page)
                    }
                }
                "webUrl" -> {
                    val sourceId = call.sourceId(result) ?: return@setMethodCallHandler
                    val mangaUrl = call.argument<String>("mangaUrl")
                    val chapterUrl = call.argument<String>("chapterUrl")
                    val src = TsundokuSourceManager.get(sourceId) ?: run {
                        result.error("NO_SOURCE", "Source $sourceId not found", null)
                        return@setMethodCallHandler
                    }
                    val http = src as? HttpSource ?: run {
                        result.success(null); return@setMethodCallHandler
                    }
                    scope.runReporting(result, "WEB_URL") {
                        if (!chapterUrl.isNullOrBlank()) {
                            val cached = tsundokuChapterCache["$sourceId:$chapterUrl"]
                            val chapter = cached?.chapter ?: SChapterImpl().apply {
                                this.url = chapterUrl
                                this.name = ""
                            }
                            http.getChapterUrl(chapter)
                        } else if (!mangaUrl.isNullOrBlank()) {
                            http.getMangaUrl(SMangaImpl().apply { this.url = mangaUrl })
                        } else {
                            throw IllegalArgumentException("mangaUrl or chapterUrl required")
                        }
                    }
                }
                "hasSourceSettings" -> {
                    val sourceId = call.sourceId(result) ?: return@setMethodCallHandler
                    result.success(TsundokuSourceManager.get(sourceId) is ConfigurableSource)
                }
                "openSourceSettings" -> {
                    val sourceId = call.sourceId(result) ?: return@setMethodCallHandler
                    val src = TsundokuSourceManager.get(sourceId)
                    if (src == null) {
                        result.error("NO_SOURCE", "Source $sourceId not found", null)
                        return@setMethodCallHandler
                    }
                    if (src !is ConfigurableSource) {
                        result.error("NO_SETTINGS", "Source $sourceId is not configurable", null)
                        return@setMethodCallHandler
                    }
                    val intent = Intent(context, TsundokuSettingsActivity::class.java)
                        .putExtra(TsundokuSettingsActivity.EXTRA_SOURCE_ID, sourceId)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    context.startActivity(intent)
                    result.success(true)
                }
                "solveCloudflare" -> {
                    val url = call.argument<String>("url")
                    if (url.isNullOrBlank()) {
                        result.error("BAD_ARGS", "url required", null)
                        return@setMethodCallHandler
                    }
                    beginCloudflareSolve(result)
                    context.startActivity(
                        SourceWebViewActivity.intentFor(context, url, stayOpen = false),
                    )
                }
                "openSourceWebView" -> {
                    val url = call.argument<String>("url")
                    if (url.isNullOrBlank()) {
                        result.error("bad_args", "url is required", null)
                        return@setMethodCallHandler
                    }
                    context.startActivity(
                        SourceWebViewActivity.intentFor(
                            context,
                            url,
                            stayOpen = true,
                            title = call.argument<String>("title"),
                        ),
                    )
                    result.success(null)
                }
                "readSourceSettings" -> {
                    val sourceId = call.sourceId(result) ?: return@setMethodCallHandler
                    val src = TsundokuSourceManager.get(sourceId)
                    if (src !is ConfigurableSource) {
                        result.success(emptyList<Map<String, Any?>>())
                        return@setMethodCallHandler
                    }
                    try {
                        val screen = SourcePrefsCodec.buildScreen(context, sourceId) {
                            src.setupPreferenceScreen(it)
                        }
                        result.success(SourcePrefsCodec.read(screen))
                    } catch (e: Throwable) {
                        result.error("PREFS_READ", "${e::class.java.simpleName}: ${e.message}", null)
                    }
                }
                "writeSourceSetting" -> {
                    val sourceId = call.sourceId(result) ?: return@setMethodCallHandler
                    val key = call.argument<String>("key") ?: run {
                        result.error("BAD_ARGS", "key required", null)
                        return@setMethodCallHandler
                    }
                    val src = TsundokuSourceManager.get(sourceId)
                    if (src !is ConfigurableSource) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    try {
                        val screen = SourcePrefsCodec.buildScreen(context, sourceId) {
                            src.setupPreferenceScreen(it)
                        }
                        result.success(
                            SourcePrefsCodec.write(screen, key, call.argument<Any>("value")),
                        )
                    } catch (e: Throwable) {
                        result.error("PREFS_WRITE", "${e::class.java.simpleName}: ${e.message}", null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
}

private fun <T> degrading(src: Any, what: String, fallback: T, block: () -> T): T =
    runCatching(block).getOrElse { err ->
        android.util.Log.w("TsundokuSources", "${src.javaClass.name}: $what threw, degrading", err)
        fallback
    }

internal fun sourcesJson(exts: List<TsundokuLoadedExtension>): String {
    val arr = JSONArray()
    exts.forEach { ext ->
        ext.sources.forEach { src ->
            runCatching {
                JSONObject().apply {
                    put("id", src.id)
                    put("name", src.name)
                    put("lang", src.lang)
                    put("nsfw", ext.nsfw)
                    put("pkg", ext.pkg)
                    put("version", ext.versionName)
                    put("versionCode", ext.versionCode)
                    put("baseUrl", degrading(src, "baseUrl", "") { (src as? HttpSource)?.baseUrl ?: "" })
                    put("headers", headersJson(src as? HttpSource))
                }
            }.fold(
                onSuccess = { arr.put(it) },
                onFailure = { err ->
                    android.util.Log.e(
                        "TsundokuSources",
                        "${src.javaClass.name} (${ext.pkg}): unlistable, skipping it",
                        err,
                    )
                },
            )
        }
    }
    return arr.toString()
}

internal fun headersJson(src: HttpSource?): JSONObject {
    if (src == null) return JSONObject()
    return degrading(src, "headers", JSONObject()) { MihonJson.headersToJsonObject(src.headers) }
}

private fun io.flutter.plugin.common.MethodCall.sourceId(result: MethodChannel.Result): Long? {
    val raw = argument<Number>("sourceId")
    if (raw == null) {
        result.error("BAD_ARGS", "sourceId required", null)
        return null
    }
    return raw.toLong()
}

private fun CoroutineScope.runReporting(
    result: MethodChannel.Result,
    errorCode: String,
    block: suspend () -> String,
) {
    launch(Dispatchers.IO) {
        runCatching { block() }.fold(
            onSuccess = { json -> withContext(Dispatchers.Main) { result.success(json) } },
            onFailure = { err ->
                val cf = generateSequence(err as Throwable?) { it.cause }
                    .filterIsInstance<CloudflareRequiredException>()
                    .firstOrNull()
                withContext(Dispatchers.Main) {
                    if (cf != null) {
                        result.error("CLOUDFLARE", cf.url, null)
                    } else {
                        result.error(errorCode, "${err::class.java.simpleName}: ${err.message}", null)
                    }
                }
            },
        )
    }
}
