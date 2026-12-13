package com.hutatsu.app.ireader

import android.content.Context
import com.hutatsu.app.mihon.SourceWebViewActivity
import io.flutter.plugin.common.MethodChannel
import ireader.core.source.CatalogSource
import ireader.core.source.HttpSource
import ireader.core.source.model.ChapterInfo
import ireader.core.source.model.Filter
import ireader.core.source.model.MangaInfo
import ireader.core.source.model.Page
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

private val ireaderMangaCache =
    java.util.concurrent.ConcurrentHashMap<String, MangaInfo>()
private val ireaderChapterCache =
    java.util.concurrent.ConcurrentHashMap<String, ChapterInfo>()

/**
 * IReader novel-DEX bridge (ronde 54), channel `zangetsu/ireader`.
 *
 * Catalogue/detail/chapter JSON reuses the Mihon wire shape so the
 * Dart mapping/filter code is shared; the leaf differs: `getText`
 * returns the chapter's pages as a JSON list and Dart joins
 * `Page.Text`, erroring visibly on image/movie/unresolved pages.
 * Loading goes only through [IReaderExtensionLoader], whose
 * DexTrustMirror check runs before any DexClassLoader exists, so
 * direct channel calls are gated exactly like install/boot.
 * There is no settings activity in this ecosystem: settings calls
 * answer honestly (false/empty) instead of inventing a screen.
 */
class IReaderBridge(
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
                        val r = IReaderExtensionLoader.load(context, File(apkPath))
                        r.getOrNull()?.let(IReaderSourceManager::register)
                        withContext(Dispatchers.Main) {
                            r.fold(
                                onSuccess = { result.success(true) },
                                onFailure = { err ->
                                    android.util.Log.e("IReaderLoad", "extension load failed", err)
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
                                IReaderExtensionLoader.load(context, apkFile)
                                    .getOrNull()
                                    ?.let(IReaderSourceManager::register)
                            }
                        withContext(Dispatchers.Main) { result.success(true) }
                    }
                }
                "listSources" -> result.success(sourcesJson(IReaderSourceManager.installed()))
                "clearHttpCache" -> result.success("true")
                "getPopular" -> {
                    val src = sourceOrError(call, result) ?: return@setMethodCallHandler
                    val page = call.argument<Int>("page") ?: 1
                    scope.runReporting(result, "POPULAR") {
                        val listing = src.getListings().firstOrNull {
                            it.name.contains("popular", ignoreCase = true)
                        }
                        mangasJson(src.getMangaList(listing, page).mangas, src.id)
                    }
                }
                "getLatest" -> {
                    val src = sourceOrError(call, result) ?: return@setMethodCallHandler
                    val page = call.argument<Int>("page") ?: 1
                    scope.runReporting(result, "LATEST") {
                        val listing = src.getListings().firstOrNull {
                            it.name.contains("latest", ignoreCase = true)
                        }
                        mangasJson(src.getMangaList(listing, page).mangas, src.id)
                    }
                }
                "getFilterList" -> {
                    val src = sourceOrError(call, result) ?: return@setMethodCallHandler
                    scope.runReporting(result, "FILTERS") {
                        filtersJson(src.getFilters())
                    }
                }
                "search" -> {
                    val src = sourceOrError(call, result) ?: return@setMethodCallHandler
                    val query = call.argument<String>("query") ?: ""
                    val page = call.argument<Int>("page") ?: 1
                    val filtersJson = call.argument<String>("filters")
                    scope.runReporting(result, "SEARCH") {
                        val filters = src.getFilters().toMutableList()
                        if (!filtersJson.isNullOrBlank()) {
                            applyFilterSelection(filters, filtersJson)
                        }
                        val title = filters.filterIsInstance<Filter.Title>().firstOrNull()
                        if (title != null) {
                            if (query.isNotEmpty()) title.state = query
                        } else if (query.isNotEmpty()) {
                            filters.add(0, Filter.Title(state = query))
                        }
                        mangasJson(src.getMangaList(filters, page).mangas, src.id)
                    }
                }
                "getDetails" -> {
                    val src = sourceOrError(call, result) ?: return@setMethodCallHandler
                    val url = call.argument<String>("url") ?: run {
                        result.error("BAD_ARGS", "url required", null); return@setMethodCallHandler
                    }
                    scope.runReporting(result, "DETAILS") {
                        val stub = ireaderMangaCache["${src.id}:$url"]
                            ?: MangaInfo(key = url)
                        val detail = src.getMangaDetails(stub)
                        val keyed = detail.copy(key = detail.key.ifEmpty { url })
                        ireaderMangaCache["${src.id}:$url"] = keyed
                        mangaJson(keyed).apply { put("url", url) }.toString()
                    }
                }
                "getChapters" -> {
                    val src = sourceOrError(call, result) ?: return@setMethodCallHandler
                    val url = call.argument<String>("url") ?: run {
                        result.error("BAD_ARGS", "url required", null); return@setMethodCallHandler
                    }
                    scope.runReporting(result, "CHAPTERS") {
                        val stub = ireaderMangaCache["${src.id}:$url"]
                            ?: MangaInfo(key = url)
                        val chapters = src.getChapterList(stub)
                        chapters.forEach { ch ->
                            ireaderChapterCache["${src.id}:${ch.key}"] = ch
                        }
                        chaptersJson(chapters)
                    }
                }
                "getText" -> {
                    val src = sourceOrError(call, result) ?: return@setMethodCallHandler
                    val chapterUrl = call.argument<String>("url") ?: run {
                        result.error("BAD_ARGS", "url required", null); return@setMethodCallHandler
                    }
                    scope.runReporting(result, "TEXT") {
                        val chapter = ireaderChapterCache["${src.id}:$chapterUrl"]
                            ?: ChapterInfo(key = chapterUrl)
                        val pages = src.getPageList(chapter)
                        val arr = JSONArray()
                        for (page in pages) {
                            val resolved = if (page is Page.PageUrl && src is HttpSource) {
                                runCatching { src.getPage(page) }.getOrElse { page }
                            } else {
                                page
                            }
                            arr.put(pageJson(resolved))
                        }
                        arr.toString()
                    }
                }
                "webUrl" -> {
                    val src = sourceOrError(call, result) ?: return@setMethodCallHandler
                    val key = call.argument<String>("chapterUrl")
                        ?: call.argument<String>("mangaUrl")
                        ?: call.argument<String>("novelUrl")
                    val http = src as? HttpSource
                    if (key.isNullOrBlank() || http == null) {
                        result.success(null)
                    } else {
                        result.success(http.resolveUrl(key))
                    }
                }
                // No settings-activity contract in this ecosystem.
                "hasSourceSettings" -> result.success(false)
                "openSourceSettings" -> result.error(
                    "NO_SETTINGS",
                    "IReader sources have no settings screen",
                    null,
                )
                "readSourceSettings" ->
                    result.success(emptyList<Map<String, Any?>>())
                "writeSourceSetting" -> result.success(false)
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
                else -> result.notImplemented()
            }
        }
    }

    private fun sourceOrError(
        call: io.flutter.plugin.common.MethodCall,
        result: MethodChannel.Result,
    ): CatalogSource? {
        val raw = call.argument<Number>("sourceId")
        if (raw == null) {
            result.error("BAD_ARGS", "sourceId required", null)
            return null
        }
        val src = IReaderSourceManager.get(raw.toLong())
        if (src == null) {
            result.error("NO_SOURCE", "Source ${raw.toLong()} not found", null)
        }
        return src
    }
}

private fun mangaJson(m: MangaInfo): JSONObject = JSONObject().apply {
    put("url", m.key)
    put("title", m.title)
    put("thumbnail_url", m.cover.ifEmpty { JSONObject.NULL })
    put("description", m.description.ifEmpty { JSONObject.NULL })
    put("genre", if (m.genres.isEmpty()) JSONObject.NULL else m.genres.joinToString(", "))
    put("status", m.status)
    put("author", m.author.ifEmpty { JSONObject.NULL })
    put("artist", m.artist.ifEmpty { JSONObject.NULL })
}

private fun mangasJson(mangas: List<MangaInfo>, sourceId: Long): String {
    val arr = JSONArray()
    mangas.forEach { m ->
        ireaderMangaCache["$sourceId:${m.key}"] = m
        arr.put(mangaJson(m))
    }
    return arr.toString()
}

private fun chaptersJson(chapters: List<ChapterInfo>): String {
    val arr = JSONArray()
    chapters.forEach { ch ->
        arr.put(JSONObject().apply {
            put("url", ch.key)
            put("name", ch.name)
            put("chapter_number", ch.number.toDouble())
            put("date_upload", ch.dateUpload)
            put("scanlator", ch.scanlator.ifEmpty { JSONObject.NULL })
        })
    }
    return arr.toString()
}

private fun pageJson(page: Page): JSONObject = JSONObject().apply {
    when (page) {
        is Page.Text -> { put("type", "text"); put("text", page.text) }
        is Page.ImageUrl -> { put("type", "image"); put("url", page.url) }
        is Page.ImageBase64 -> { put("type", "image"); put("url", "") }
        is Page.MovieUrl -> { put("type", "movie"); put("url", page.url) }
        is Page.Subtitle -> { put("type", "page"); put("url", page.url) }
        is Page.PageUrl -> { put("type", "page"); put("url", page.url) }
    }
}

private fun filterJson(f: Filter<*>): JSONObject = JSONObject().apply {
    put("name", f.name)
    when (f) {
        is Filter.Title -> { put("type", "text"); put("state", f.state) }
        is Filter.Note -> put("type", "header")
        is Filter.Select -> {
            put("type", "select")
            put("values", JSONArray(f.options.toList()))
            put("state", f.state)
        }
        is Filter.Text -> { put("type", "text"); put("state", f.state) }
        is Filter.Check -> { put("type", "checkbox"); put("state", f.state) }
        is Filter.Group -> {
            put("type", "group")
            put("filters", JSONArray(f.state.map { filterJson(it) }))
        }
        is Filter.Sort -> {
            put("type", "sort")
            put("values", JSONArray(f.options.toList()))
            put(
                "state",
                f.state?.let {
                    JSONObject().put("index", it.index).put("ascending", it.ascending)
                } ?: JSONObject.NULL,
            )
        }
    }
}

private fun filtersJson(filters: List<Filter<*>>): String =
    JSONArray(filters.map { filterJson(it) }).toString()

/** Applies a Dart selection JSON back onto live filters by position. */
private fun applyFilterSelection(filters: List<Filter<*>>, json: String) {
    val arr = runCatching { JSONArray(json) }.getOrNull() ?: return
    for (i in 0 until minOf(arr.length(), filters.size)) {
        val sel = arr.optJSONObject(i) ?: continue
        when (val f = filters[i]) {
            is Filter.Title -> sel.optString("state").let { if (it.isNotEmpty()) f.state = it }
            is Filter.Text -> f.state = sel.optString("state")
            is Filter.Select -> f.state = sel.optInt("state", f.state)
            is Filter.Check -> f.state = sel.optBoolean("state", f.state)
            is Filter.Group -> sel.optJSONArray("filters")?.let {
                applyFilterSelection(f.state, it.toString())
            }
            is Filter.Sort -> sel.optJSONObject("state")?.let {
                f.state = Filter.Sort.Selection(
                    it.optInt("index", 0),
                    it.optBoolean("ascending", true),
                )
            }
            is Filter.Note -> Unit
        }
    }
}

internal fun sourcesJson(exts: List<IReaderLoadedExtension>): String {
    val arr = JSONArray()
    exts.forEach { ext ->
        runCatching {
            JSONObject().apply {
                put("id", ext.source.id)
                put("name", ext.source.name)
                put("lang", ext.source.lang)
                put("nsfw", ext.nsfw)
                put("pkg", ext.pkg)
                put("version", ext.versionName)
                put("versionCode", ext.versionCode)
                put(
                    "baseUrl",
                    (ext.source as? HttpSource)?.baseUrl ?: "",
                )
                put("headers", JSONObject())
            }
        }.fold(
            onSuccess = { arr.put(it) },
            onFailure = { err ->
                android.util.Log.e(
                    "IReaderSources",
                    "${ext.pkg}: unlistable, skipping it",
                    err,
                )
            },
        )
    }
    return arr.toString()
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
                withContext(Dispatchers.Main) {
                    result.error(
                        errorCode,
                        "${err::class.java.simpleName}: ${err.message}",
                        null,
                    )
                }
            },
        )
    }
}
