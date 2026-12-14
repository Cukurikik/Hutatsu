package com.hutatsu.app.kotatsu

import android.content.Context
import android.util.Base64
import android.webkit.CookieManager
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import okhttp3.Request
import org.json.JSONArray
import org.json.JSONObject
import org.koitharu.kotatsu.parsers.config.ConfigKey
import org.koitharu.kotatsu.parsers.model.ContentRating
import org.koitharu.kotatsu.parsers.model.ContentType
import org.koitharu.kotatsu.parsers.model.Demographic
import org.koitharu.kotatsu.parsers.model.Manga
import org.koitharu.kotatsu.parsers.model.MangaChapter
import org.koitharu.kotatsu.parsers.model.MangaListFilter
import org.koitharu.kotatsu.parsers.model.MangaPage
import org.koitharu.kotatsu.parsers.model.MangaState
import org.koitharu.kotatsu.parsers.model.MangaTag
import org.koitharu.kotatsu.parsers.model.SortOrder
import com.hutatsu.app.mihon.SourceWebViewActivity
import java.io.File
import java.util.Locale

/**
 * MethodChannel bridge for Kotatsu classic plugin parsers
 * (ronde 57). JSON strings both ways, like the Mihon/IReader
 * bridges. Manga/chapter refs are opaque `k1:`/`k1c:` payloads
 * carrying the parser's own id/url/publicUrl so detail and
 * page calls rebuild the exact model objects.
 *
 * Errors are per-source and honest: a parser throw is a
 * channel error, never an empty catalogue; Cloudflare/browser
 * action failures carry code CLOUDFLARE with the page to solve.
 * No user query or URL is logged.
 */
class KotatsuBridge(
    private val context: Context,
    private val scope: CoroutineScope,
) {
    fun attach(channel: MethodChannel) {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "installExtension" -> {
                    val jarPath = call.argument<String>("jarPath")
                    val artifactKey = call.argument<String>("artifactKey")
                    if (jarPath == null || artifactKey == null) {
                        result.error("BAD_ARGS", "jarPath/artifactKey required", null)
                        return@setMethodCallHandler
                    }
                    scope.launch(Dispatchers.IO) {
                        val loaded = KotatsuExtensionLoader.load(
                            context,
                            File(jarPath),
                            artifactKey,
                        )
                        withContext(Dispatchers.Main) {
                            loaded.fold(
                                onSuccess = { plugin ->
                                    KotatsuSourceManager.register(plugin)
                                    result.success(null)
                                },
                                onFailure = { e ->
                                    result.error(
                                        "LOAD",
                                        e.message ?: "plugin load failed",
                                        null,
                                    )
                                },
                            )
                        }
                    }
                }
                "loadInstalled" -> {
                    val dir = call.argument<String>("dir")
                    val files = call.argument<List<String>>("files")
                    if (dir == null) {
                        result.error("BAD_ARGS", "dir required", null)
                        return@setMethodCallHandler
                    }
                    scope.launch(Dispatchers.IO) {
                        val directory = File(dir)
                        val jars = if (files != null) {
                            files.map { File(directory, it) }
                        } else {
                            directory.listFiles { f ->
                                f.extension.equals("jar", ignoreCase = true)
                            }?.toList().orEmpty()
                        }
                        for (jar in jars) {
                            if (!jar.isFile) continue
                            val artifactKey = jar.name.removeSuffix(".jar")
                            // One broken artifact never blocks the rest.
                            KotatsuExtensionLoader.load(
                                context,
                                jar,
                                artifactKey,
                            ).onSuccess { KotatsuSourceManager.register(it) }
                        }
                        withContext(Dispatchers.Main) { result.success(null) }
                    }
                }
                "uninstallExtension" -> {
                    val artifactKey = call.argument<String>("artifactKey")
                    if (artifactKey != null) {
                        // Capture sources before unregistering: a
                        // real uninstall (clearSettings) drops the
                        // per-source settings prefs too, while a
                        // rollback unregister keeps them for the
                        // restored old version (review R57 LOW).
                        val plugin = KotatsuSourceManager.plugin(artifactKey)
                        KotatsuSourceManager.unregister(artifactKey)
                        KotatsuExtensionLoader.clearOptimizedCache(
                            context,
                            artifactKey,
                        )
                        if (call.argument<Boolean>("clearSettings") == true) {
                            plugin?.sources?.forEach { source ->
                                val prefsName =
                                    "kotatsu_prefs_${artifactKey}_${source.name}"
                                runCatching {
                                    context.getSharedPreferences(
                                        prefsName,
                                        Context.MODE_PRIVATE,
                                    ).edit().clear().commit()
                                    val prefsDir = java.io.File(
                                        context.applicationInfo.dataDir,
                                        "shared_prefs",
                                    )
                                    java.io.File(prefsDir, "$prefsName.xml")
                                        .delete()
                                    java.io.File(prefsDir, "$prefsName.xml.bak")
                                        .delete()
                                }
                            }
                        }
                    }
                    result.success(null)
                }
                "listSources" -> {
                    scope.launch(Dispatchers.IO) {
                        val arr = JSONArray()
                        for (plugin in KotatsuSourceManager.allPlugins()) {
                            for (source in plugin.sources) {
                                val obj = JSONObject()
                                obj.put("artifactKey", plugin.artifactKey)
                                obj.put("runtimeKey", source.name)
                                obj.put("name", source.name)
                                obj.put("lang", source.locale)
                                obj.put(
                                    "contentType",
                                    source.contentType.name,
                                )
                                obj.put(
                                    "nsfw",
                                    source.contentType ==
                                        ContentType.HENTAI ||
                                        source.contentType ==
                                        ContentType.DOUJINSHI ||
                                        source.contentType ==
                                        ContentType.IMAGE_SET ||
                                        source.contentType ==
                                        ContentType.ARTIST_CG ||
                                        source.contentType ==
                                        ContentType.GAME_CG ||
                                        source.contentType ==
                                        ContentType.OTHER,
                                )
                                obj.put(
                                    "broken",
                                    source.name in plugin.brokenSourceNames,
                                )
                                // Domain/headers need a parser instance;
                                // create lazily and isolate failures.
                                var baseUrl = ""
                                val headers = JSONObject()
                                if (source.name !in plugin.brokenSourceNames &&
                                    source.contentType != ContentType.NOVEL
                                ) {
                                    runCatching {
                                        val parser = plugin.newParser(source)
                                        baseUrl = "https://${parser.domain}"
                                        val h = parser.getRequestHeaders()
                                        for (i in 0 until h.size) {
                                            headers.put(h.name(i), h.value(i))
                                        }
                                    }
                                }
                                obj.put("baseUrl", baseUrl)
                                obj.put("headers", headers)
                                arr.put(obj)
                            }
                        }
                        withContext(Dispatchers.Main) {
                            result.success(arr.toString())
                        }
                    }
                }
                "getPopular", "getLatest", "search" -> {
                    val key = call.sourceKey(result) ?: return@setMethodCallHandler
                    val page = call.argument<Int>("page") ?: 1
                    val query = call.argument<String>("query")
                    val filters = call.argument<String>("filters")
                    scope.launch(Dispatchers.IO) {
                        runParser(result) {
                            val parser = parserOrThrow(key)
                            val offset = ((page - 1).coerceAtLeast(0)) * PAGE_SIZE
                            val order = when (call.method) {
                                "getPopular" -> pickOrder(
                                    parser.availableSortOrders,
                                    SortOrder.POPULARITY,
                                    SortOrder.RATING,
                                )
                                "getLatest" -> pickOrder(
                                    parser.availableSortOrders,
                                    SortOrder.UPDATED,
                                    SortOrder.NEWEST,
                                )
                                else -> pickOrder(
                                    parser.availableSortOrders,
                                    SortOrder.RELEVANCE,
                                    SortOrder.POPULARITY,
                                )
                            }
                            val filter = buildFilter(
                                key,
                                parser,
                                query,
                                filters,
                            )
                            val list = parser.getList(offset, order, filter)
                            // Oversize is an honest error, never a
                            // silent truncation: the Dart cap is
                            // the same 500, so both sides agree
                            // (review R57 MEDIUM-4).
                            require(list.size <= MAX_CATALOG) {
                                "catalogue page too large"
                            }
                            val arr = JSONArray()
                            list.forEach {
                                arr.put(mangaJson(it))
                            }
                            arr.toString()
                        }
                    }
                }
                "getDetails" -> {
                    val key = call.sourceKey(result) ?: return@setMethodCallHandler
                    val ref = call.argument<String>("url")
                    if (ref == null) {
                        result.error("BAD_ARGS", "url required", null)
                        return@setMethodCallHandler
                    }
                    scope.launch(Dispatchers.IO) {
                        runParser(result) {
                            val parser = parserOrThrow(key)
                            val manga = decodeMangaRef(ref, parser.source)
                            val detailed = parser.getDetails(manga)
                            mangaJson(detailed, withChapters = true).toString()
                        }
                    }
                }
                "getPages" -> {
                    val key = call.sourceKey(result) ?: return@setMethodCallHandler
                    val ref = call.argument<String>("url")
                    if (ref == null) {
                        result.error("BAD_ARGS", "url required", null)
                        return@setMethodCallHandler
                    }
                    scope.launch(Dispatchers.IO) {
                        runParser(result) {
                            val parser = parserOrThrow(key)
                            val chapter = decodeChapterRef(ref, parser.source)
                            val pages = parser.getPages(chapter)
                            require(pages.size <= MAX_PAGES) {
                                "chapter has too many pages"
                            }
                            val arr = JSONArray()
                            for (page in pages) {
                                val obj = JSONObject()
                                obj.put("url", page.url)
                                obj.put("preview", page.preview ?: JSONObject.NULL)
                                val imageUrl = runCatching {
                                    parser.getPageUrl(page)
                                }.getOrNull()
                                obj.put(
                                    "imageUrl",
                                    imageUrl?.takeIf { it.isNotEmpty() }
                                        ?: JSONObject.NULL,
                                )
                                val headers = JSONObject()
                                runCatching {
                                    val h = parser.getRequestHeaders()
                                    for (i in 0 until h.size) {
                                        headers.put(h.name(i), h.value(i))
                                    }
                                }
                                obj.put("headers", headers)
                                arr.put(obj)
                            }
                            arr.toString()
                        }
                    }
                }
                "getFilterList" -> {
                    val key = call.sourceKey(result) ?: return@setMethodCallHandler
                    scope.launch(Dispatchers.IO) {
                        runParser(result) {
                            val parser = parserOrThrow(key)
                            filterListJson(key, parser)
                        }
                    }
                }
                "hasSourceSettings" -> {
                    val key = call.sourceKey(result) ?: return@setMethodCallHandler
                    scope.launch(Dispatchers.IO) {
                        val has = runCatching {
                            configKeys(key).isNotEmpty()
                        }.getOrDefault(false)
                        withContext(Dispatchers.Main) { result.success(has) }
                    }
                }
                "readSourceSettings" -> {
                    val key = call.sourceKey(result) ?: return@setMethodCallHandler
                    scope.launch(Dispatchers.IO) {
                        val prefs = runCatching { settingsList(key) }
                            .getOrDefault(emptyList())
                        withContext(Dispatchers.Main) { result.success(prefs) }
                    }
                }
                "writeSourceSetting" -> {
                    val key = call.sourceKey(result) ?: return@setMethodCallHandler
                    val prefKey = call.argument<String>("key")
                    val value = call.argument<Any>("value")
                    if (prefKey == null) {
                        result.error("BAD_ARGS", "key required", null)
                        return@setMethodCallHandler
                    }
                    scope.launch(Dispatchers.IO) {
                        val ok = runCatching {
                            val slash = key.lastIndexOf('/')
                            val config = KotatsuSourceConfig(
                                context,
                                key.substring(0, slash),
                                key.substring(slash + 1),
                            )
                            config.write(prefKey, value)
                        }.getOrDefault(false)
                        withContext(Dispatchers.Main) { result.success(ok) }
                    }
                }
                "webUrl" -> {
                    val ref = call.argument<String>("url")
                    val publicUrl = ref?.let {
                        runCatching {
                            decodeRefJson(it).optString("publicUrl")
                        }.getOrNull()
                    }
                    result.success(
                        publicUrl?.takeIf {
                            it.startsWith("http://") ||
                                it.startsWith("https://")
                        },
                    )
                }
                "getImage" -> {
                    val key = call.sourceKey(result) ?: return@setMethodCallHandler
                    val url = call.argument<String>("url")
                    if (url == null) {
                        result.error("BAD_ARGS", "url required", null)
                        return@setMethodCallHandler
                    }
                    scope.launch(Dispatchers.IO) {
                        try {
                            val slash = key.lastIndexOf('/')
                            val plugin = KotatsuSourceManager.plugin(
                                key.substring(0, slash),
                            ) ?: throw IllegalStateException("source not loaded")
                            val parser = parserOrThrow(key)
                            val request = Request.Builder()
                                .url(url)
                                .headers(parser.getRequestHeaders())
                                .build()
                            plugin.host.httpClient.newCall(request)
                                .execute().use { response ->
                                    if (!response.isSuccessful) {
                                        throw IllegalStateException(
                                            "image fetch failed",
                                        )
                                    }
                                    val bytes = response.body?.bytes()
                                        ?: throw IllegalStateException(
                                            "image fetch empty",
                                        )
                                    withContext(Dispatchers.Main) {
                                        result.success(bytes)
                                    }
                                }
                        } catch (e: Throwable) {
                            withContext(Dispatchers.Main) {
                                result.error("IMAGE", e.message, null)
                            }
                        }
                    }
                }
                "imageCookie" -> {
                    val url = call.argument<String>("url")
                    val cookie = url?.let {
                        CookieManager.getInstance().getCookie(it)
                    }
                    result.success(
                        if (cookie.isNullOrEmpty()) {
                            emptyMap<String, String>()
                        } else {
                            mapOf("Cookie" to cookie)
                        },
                    )
                }
                "solveCloudflare" -> {
                    val url = call.argument<String>("url")
                    if (url == null) {
                        result.error("BAD_ARGS", "url required", null)
                        return@setMethodCallHandler
                    }
                    context.startActivity(
                        SourceWebViewActivity.intentFor(
                            context,
                            url,
                            stayOpen = false,
                        ),
                    )
                    result.success(null)
                }
                "openSourceWebView" -> {
                    val url = call.argument<String>("url")
                    if (url == null) {
                        result.error("BAD_ARGS", "url required", null)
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

    private fun MethodCall.sourceKey(
        result: MethodChannel.Result,
    ): String? {
        val key = argument<String>("sourceKey")
        if (key == null) result.error("BAD_ARGS", "sourceKey required", null)
        return key
    }

    private fun parserOrThrow(key: String) =
        KotatsuSourceManager.parser(key)
            ?: throw IllegalStateException("Kotatsu source not loaded")

    private suspend fun runParser(
        result: MethodChannel.Result,
        block: suspend () -> String,
    ) {
        try {
            val value = block()
            withContext(Dispatchers.Main) { result.success(value) }
        } catch (e: Throwable) {
            val message = e.message ?: e.javaClass.simpleName
            val isBrowser = e is UnsupportedOperationException &&
                message.startsWith("Browser action required:")
            val isCloudflare = isBrowser ||
                message.contains("cloudflare", ignoreCase = true) ||
                e.javaClass.simpleName.contains("Cloudflare", ignoreCase = true)
            withContext(Dispatchers.Main) {
                if (isCloudflare) {
                    val url = message.substringAfter(
                        "Browser action required:",
                        "",
                    ).trim()
                    result.error("CLOUDFLARE", url, null)
                } else {
                    result.error("PARSER", message, null)
                }
            }
        }
    }

    private fun pickOrder(
        available: Set<SortOrder>,
        vararg preferred: SortOrder,
    ): SortOrder =
        preferred.firstOrNull { it in available }
            ?: available.firstOrNull()
            ?: SortOrder.POPULARITY

    // ── refs ───────────────────────────────────────────────────

    private fun encodeRef(prefix: String, obj: JSONObject): String =
        prefix + Base64.encodeToString(
            obj.toString().toByteArray(Charsets.UTF_8),
            Base64.URL_SAFE or Base64.NO_WRAP,
        )

    private fun decodeRefJson(ref: String): JSONObject {
        val payload = ref.substringAfter(':', ref)
        val bytes = Base64.decode(payload, Base64.URL_SAFE)
        return JSONObject(String(bytes, Charsets.UTF_8))
    }

    private fun mangaRef(manga: Manga): String {
        val obj = JSONObject()
        obj.put("id", manga.id)
        obj.put("title", manga.title)
        obj.put("url", manga.url)
        obj.put("publicUrl", manga.publicUrl)
        obj.put("rating", manga.rating.toDouble())
        obj.put("contentRating", manga.contentRating?.name ?: JSONObject.NULL)
        obj.put("coverUrl", manga.coverUrl ?: JSONObject.NULL)
        obj.put("largeCoverUrl", manga.largeCoverUrl ?: JSONObject.NULL)
        obj.put("description", manga.description ?: JSONObject.NULL)
        obj.put("state", manga.state?.name ?: JSONObject.NULL)
        obj.put("authors", JSONArray(manga.authors.toList()))
        obj.put("altTitles", JSONArray(manga.altTitles.toList()))
        val tags = JSONArray()
        manga.tags.forEach { tag ->
            tags.put(
                JSONObject()
                    .put("title", tag.title)
                    .put("key", tag.key),
            )
        }
        obj.put("tags", tags)
        return encodeRef("k1:", obj)
    }

    private fun decodeMangaRef(
        ref: String,
        source: org.koitharu.kotatsu.parsers.model.MangaSource,
    ): Manga {
        val obj = decodeRefJson(ref)
        val tags = mutableSetOf<MangaTag>()
        val rawTags = obj.optJSONArray("tags")
        if (rawTags != null) {
            for (i in 0 until rawTags.length()) {
                val t = rawTags.optJSONObject(i) ?: continue
                tags.add(
                    MangaTag(
                        title = t.optString("title"),
                        key = t.optString("key"),
                        source = source,
                    ),
                )
            }
        }
        fun stringSet(name: String): Set<String> {
            val arr = obj.optJSONArray(name) ?: return emptySet()
            return (0 until arr.length()).map { arr.optString(it) }
                .filter { it.isNotEmpty() }.toSet()
        }
        return Manga(
            id = obj.optLong("id"),
            title = obj.optString("title"),
            altTitles = stringSet("altTitles"),
            url = obj.optString("url"),
            publicUrl = obj.optString("publicUrl"),
            rating = obj.optDouble("rating", -1.0).toFloat(),
            contentRating = obj.optString("contentRating")
                .takeIf { it.isNotEmpty() && it != "null" }
                ?.let { runCatching { ContentRating.valueOf(it) }.getOrNull() },
            coverUrl = obj.optString("coverUrl")
                .takeIf { it.isNotEmpty() && it != "null" },
            tags = tags,
            state = obj.optString("state")
                .takeIf { it.isNotEmpty() && it != "null" }
                ?.let { runCatching { MangaState.valueOf(it) }.getOrNull() },
            authors = stringSet("authors"),
            largeCoverUrl = obj.optString("largeCoverUrl")
                .takeIf { it.isNotEmpty() && it != "null" },
            description = obj.optString("description")
                .takeIf { it.isNotEmpty() && it != "null" },
            chapters = null,
            source = source,
        )
    }

    private fun chapterRef(chapter: MangaChapter): String {
        val obj = JSONObject()
        obj.put("id", chapter.id)
        obj.put("title", chapter.title ?: JSONObject.NULL)
        obj.put("number", chapter.number.toDouble())
        obj.put("volume", chapter.volume)
        obj.put("url", chapter.url)
        obj.put("scanlator", chapter.scanlator ?: JSONObject.NULL)
        obj.put("uploadDate", chapter.uploadDate)
        obj.put("branch", chapter.branch ?: JSONObject.NULL)
        return encodeRef("k1c:", obj)
    }

    private fun decodeChapterRef(
        ref: String,
        source: org.koitharu.kotatsu.parsers.model.MangaSource,
    ): MangaChapter {
        val obj = decodeRefJson(ref)
        fun nullable(name: String): String? =
            obj.optString(name).takeIf { it.isNotEmpty() && it != "null" }
        return MangaChapter(
            id = obj.optLong("id"),
            title = nullable("title"),
            number = obj.optDouble("number", 0.0).toFloat(),
            volume = obj.optInt("volume"),
            url = obj.optString("url"),
            scanlator = nullable("scanlator"),
            uploadDate = obj.optLong("uploadDate"),
            branch = nullable("branch"),
            source = source,
        )
    }

    private fun mangaJson(manga: Manga, withChapters: Boolean = false): JSONObject {
        val obj = JSONObject()
        obj.put("url", mangaRef(manga))
        obj.put("title", manga.title)
        obj.put("thumbnail_url", manga.coverUrl ?: JSONObject.NULL)
        obj.put("large_cover_url", manga.largeCoverUrl ?: JSONObject.NULL)
        obj.put("description", manga.description ?: JSONObject.NULL)
        obj.put("genres", JSONArray(manga.tags.map { it.title }))
        obj.put("authors", JSONArray(manga.authors.toList()))
        obj.put("state", manga.state?.name ?: JSONObject.NULL)
        obj.put("publicUrl", manga.publicUrl)
        obj.put(
            "contentRating",
            manga.contentRating?.name ?: JSONObject.NULL,
        )
        if (withChapters) {
            val chapters = manga.chapters.orEmpty()
            require(chapters.size <= MAX_CHAPTERS) {
                "manga has too many chapters"
            }
            val arr = JSONArray()
            chapters.forEach { chapter ->
                val c = JSONObject()
                c.put("url", chapterRef(chapter))
                c.put("title", chapter.title ?: JSONObject.NULL)
                c.put("number", chapter.number.toDouble())
                c.put("volume", chapter.volume)
                c.put("scanlator", chapter.scanlator ?: JSONObject.NULL)
                c.put("branch", chapter.branch ?: JSONObject.NULL)
                c.put("upload_date", chapter.uploadDate)
                arr.put(c)
            }
            obj.put("chapters", arr)
        }
        return obj
    }

    // ── filters ────────────────────────────────────────────────

    private val filterOptionsCache =
        mutableMapOf<String, org.koitharu.kotatsu.parsers.model.MangaListFilterOptions>()

    private suspend fun filterOptions(
        key: String,
        parser: org.koitharu.kotatsu.parsers.MangaParser,
    ) = filterOptionsCache.getOrPut(key) { parser.getFilterOptions() }

    private suspend fun filterListJson(
        key: String,
        parser: org.koitharu.kotatsu.parsers.MangaParser,
    ): String {
        val options = filterOptions(key, parser)
        val caps = parser.filterCapabilities
        val arr = JSONArray()
        fun group(name: String, children: List<String>, type: String) {
            if (children.isEmpty()) return
            val kids = JSONArray()
            children.forEach { child ->
                kids.put(
                    JSONObject()
                        .put("type", type)
                        .put("name", child)
                        .put("state", 0),
                )
            }
            arr.put(
                JSONObject()
                    .put("type", "group")
                    .put("name", name)
                    .put("children", kids),
            )
        }
        group(
            "Tags",
            options.availableTags.map { it.title }.sorted(),
            "tristate",
        )
        group(
            "State",
            options.availableStates.map { it.name }.sorted(),
            "checkbox",
        )
        group(
            "Type",
            options.availableContentTypes.map { it.name }.sorted(),
            "checkbox",
        )
        group(
            "Demographic",
            options.availableDemographics.map { it.name }.sorted(),
            "checkbox",
        )
        group(
            "Content rating",
            options.availableContentRating.map { it.name }.sorted(),
            "checkbox",
        )
        if (caps.isYearSupported || caps.isYearRangeSupported) {
            arr.put(
                JSONObject()
                    .put("type", "text")
                    .put("name", "Year")
                    .put("state", ""),
            )
        }
        if (caps.isAuthorSearchSupported) {
            arr.put(
                JSONObject()
                    .put("type", "text")
                    .put("name", "Author")
                    .put("state", ""),
            )
        }
        return arr.toString()
    }

    private suspend fun buildFilter(
        key: String,
        parser: org.koitharu.kotatsu.parsers.MangaParser,
        query: String?,
        filtersJson: String?,
    ): MangaListFilter {
        if (filtersJson.isNullOrEmpty()) {
            return MangaListFilter(query = query?.takeIf { it.isNotEmpty() })
        }
        val options = filterOptions(key, parser)
        val tagsByTitle = options.availableTags.associateBy { it.title }
        val include = mutableSetOf<MangaTag>()
        val exclude = mutableSetOf<MangaTag>()
        val states = mutableSetOf<MangaState>()
        val types = mutableSetOf<ContentType>()
        val demographics = mutableSetOf<Demographic>()
        val ratings = mutableSetOf<ContentRating>()
        var year = 0
        var author: String? = null
        val root = JSONArray(filtersJson)
        for (i in 0 until root.length()) {
            val item = root.optJSONObject(i) ?: continue
            when (item.optString("type")) {
                "group" -> {
                    val groupName = item.optString("name")
                    val children = item.optJSONArray("children")
                        ?: continue
                    for (j in 0 until children.length()) {
                        val child = children.optJSONObject(j) ?: continue
                        val name = child.optString("name")
                        val state = child.optInt("state")
                        when (groupName) {
                            "Tags" -> {
                                val tag = tagsByTitle[name] ?: continue
                                if (state == 1) include.add(tag)
                                if (state == 2) exclude.add(tag)
                            }
                            "State" -> if (state != 0) {
                                runCatching {
                                    states.add(MangaState.valueOf(name))
                                }
                            }
                            "Type" -> if (state != 0) {
                                runCatching {
                                    types.add(ContentType.valueOf(name))
                                }
                            }
                            "Demographic" -> if (state != 0) {
                                runCatching {
                                    demographics.add(
                                        Demographic.valueOf(name),
                                    )
                                }
                            }
                            "Content rating" -> if (state != 0) {
                                runCatching {
                                    ratings.add(ContentRating.valueOf(name))
                                }
                            }
                        }
                    }
                }
                "text" -> {
                    val value = item.optString("state")
                    when (item.optString("name")) {
                        "Year" -> year = value.toIntOrNull() ?: 0
                        "Author" -> author = value.takeIf { it.isNotEmpty() }
                    }
                }
            }
        }
        return MangaListFilter(
            query = query?.takeIf { it.isNotEmpty() },
            tags = include,
            tagsExclude = exclude,
            states = states,
            contentRating = ratings,
            types = types,
            demographics = demographics,
            year = if (year > 0) year else MangaListFilter().year,
            author = author,
        )
    }

    // ── settings ───────────────────────────────────────────────

    private fun configKeys(key: String): List<ConfigKey<*>> {
        val parser = parserOrThrow(key)
        val keys = mutableListOf<ConfigKey<*>>()
        parser.onCreateConfig(keys)
        if (keys.none { it is ConfigKey.Domain }) {
            keys.add(0, parser.configKeyDomain)
        }
        return keys
    }

    private fun settingsList(key: String): List<Map<String, Any?>> {
        val slash = key.lastIndexOf('/')
        val config = KotatsuSourceConfig(
            context,
            key.substring(0, slash),
            key.substring(slash + 1),
        )
        return configKeys(key).map { configKey ->
            val title = when (configKey) {
                is ConfigKey.Domain -> "Domain"
                is ConfigKey.UserAgent -> "User agent"
                is ConfigKey.ShowSuspiciousContent -> "Show suspicious content"
                is ConfigKey.SplitByTranslations -> "Split by translations"
                is ConfigKey.PreferredImageServer -> "Preferred image server"
                is ConfigKey.DisableUpdateChecking -> "Disable update checking"
                is ConfigKey.InterceptCloudflare -> "Intercept Cloudflare"
            }
            val type = when (configKey) {
                is ConfigKey.Domain -> "list"
                is ConfigKey.PreferredImageServer -> "list"
                is ConfigKey.UserAgent -> "text"
                else -> "switch"
            }
            val entries: List<String> = when (configKey) {
                is ConfigKey.Domain -> configKey.presetValues.toList()
                is ConfigKey.PreferredImageServer ->
                    configKey.presetValues.values.filterNotNull()
                else -> emptyList()
            }
            mapOf(
                "key" to configKey.key,
                "type" to type,
                "title" to title,
                "summary" to "",
                "value" to (config.readRaw(configKey.key)
                    ?: configKey.defaultValue),
                "entries" to entries,
                "values" to entries,
            )
        }
    }

    companion object {
        private const val PAGE_SIZE = 24
        private const val MAX_CATALOG = 500
        private const val MAX_CHAPTERS = 5000
        private const val MAX_PAGES = 2000
    }
}
