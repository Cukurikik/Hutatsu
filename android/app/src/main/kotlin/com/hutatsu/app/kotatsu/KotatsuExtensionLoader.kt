package com.hutatsu.app.kotatsu

import android.content.Context
import com.hutatsu.app.dexgate.DexTrustMirror
import dalvik.system.DexClassLoader
import dalvik.system.DexFile
import org.koitharu.kotatsu.parsers.Broken
import org.koitharu.kotatsu.parsers.MangaLoaderContext
import org.koitharu.kotatsu.parsers.MangaParser
import org.koitharu.kotatsu.parsers.MangaSourceParser
import org.koitharu.kotatsu.parsers.model.MangaSource
import java.io.File
import java.lang.reflect.Method

/** A loaded Kotatsu plugin JAR: one artifact, many sources. */
class KotatsuLoadedPlugin(
    val artifactKey: String,
    val classLoader: ClassLoader,
    val factoryMethod: Method,
    val sources: List<MangaSource>,
    val brokenSourceNames: Set<String>,
    val host: KotatsuHostContext,
) {
    fun newParser(source: MangaSource): MangaParser {
        val enumClass = factoryMethod.parameterTypes[0]
        val matching = enumClass.enumConstants
            ?.filterIsInstance<MangaSource>()
            ?.firstOrNull { it.name == source.name }
            ?: throw IllegalArgumentException("Source missing in JAR")
        factoryMethod.isAccessible = true
        val parser = factoryMethod.invoke(null, matching, host)
        return parser as? MangaParser
            ?: throw IllegalStateException("Plugin factory did not return a MangaParser")
    }
}

/**
 * Classloader for one plugin JAR (ronde 57). Parent delegation
 * for the shared parser-api contract (model/config/webview,
 * MangaLoaderContext, MangaParser, annotations) so host and
 * plugin share those Class objects and casts work directly;
 * the generated enum + factory and the site/core/util/network/
 * exception implementations load from the JAR first, isolating
 * plugins from each other and from the host copies.
 */
class KotatsuPluginClassLoader(
    dexPath: String,
    optimizedDirectory: String?,
    parent: ClassLoader,
) : DexClassLoader(dexPath, optimizedDirectory, null, parent) {

    override fun loadClass(name: String, resolve: Boolean): Class<*> {
        if (name == "org.koitharu.kotatsu.parsers.MangaParserFactoryKt" ||
            name == "org.koitharu.kotatsu.parsers.model.MangaParserSource"
        ) {
            return findLoadedClass(name) ?: findClass(name)
        }
        if (name.startsWith("org.koitharu.kotatsu.parsers.site.") ||
            name.startsWith("org.koitharu.kotatsu.parsers.core.") ||
            name.startsWith("org.koitharu.kotatsu.parsers.util.") ||
            name.startsWith("org.koitharu.kotatsu.parsers.network.") ||
            name.startsWith("org.koitharu.kotatsu.parsers.exception.") ||
            name.startsWith("org.koitharu.kotatsu.parsers.MangaParserFactory")
        ) {
            // LinkResolver is part of the shared contract.
            if (!name.startsWith("org.koitharu.kotatsu.parsers.util.LinkResolver")) {
                try {
                    return findClass(name)
                } catch (_: ClassNotFoundException) {
                    // Fall through to the host copy.
                }
            }
        }
        return super.loadClass(name, resolve)
    }
}

/**
 * Loads classic Kotatsu plugin JARs (ronde 57). Fail-closed
 * shape proof before any source is exposed: the ronde-52 gate
 * ([DexTrustMirror.verify] with identity
 * `kotatsu:<repoTag>:<pkg>`) passes before the classloader
 * exists; the factory must be
 * `MangaParserFactoryKt.newParser(MangaParserSource,
 * MangaLoaderContext)` with an enum source type implementing
 * the host [MangaSource]. The native Kototoro shape
 * (`ContentParserFactoryKt`), the signed parsers-v1 bundle and
 * every other shape are rejected here with an honest error,
 * never loaded as zero sources.
 */
object KotatsuExtensionLoader {

    fun identityOf(artifactKey: String): String {
        val at = artifactKey.indexOf('@')
        return if (at <= 0) {
            "kotatsu:$artifactKey"
        } else {
            "kotatsu:${artifactKey.substring(0, at)}:" +
                artifactKey.substring(at + 1)
        }
    }

    fun load(
        context: Context,
        jarFile: File,
        artifactKey: String,
    ): Result<KotatsuLoadedPlugin> = runCatching {
        require(DexTrustMirror.verify(context, identityOf(artifactKey), jarFile)) {
            "Extension blocked by the trust gate: it is not verified on this device."
        }
        val optimizedDir = File(context.codeCacheDir, "kotatsu-dex")
            .apply { mkdirs() }
        jarFile.setReadOnly()
        val loader = KotatsuPluginClassLoader(
            jarFile.absolutePath,
            optimizedDir.absolutePath,
            context.classLoader,
        )
        val factoryClass = try {
            loader.loadClass("org.koitharu.kotatsu.parsers.MangaParserFactoryKt")
        } catch (e: ClassNotFoundException) {
            throw IllegalStateException(
                "Unsupported Kotatsu plugin shape: no classic " +
                    "MangaParserFactoryKt (native Kototoro and signed " +
                    "parsers-v1 bundles are not supported)",
            )
        }
        val factoryMethod = factoryClass.declaredMethods.firstOrNull { method ->
            method.name == "newParser" &&
                method.parameterTypes.size == 2 &&
                method.parameterTypes[1] == MangaLoaderContext::class.java
        } ?: throw IllegalStateException(
            "Unsupported Kotatsu plugin shape: factory signature mismatch",
        )
        val sourceClass = factoryMethod.parameterTypes[0]
        require(sourceClass.isEnum) {
            "Unsupported Kotatsu plugin shape: source type is not an enum"
        }
        val sources = sourceClass.enumConstants
            ?.filterIsInstance<MangaSource>()
            .orEmpty()
        require(sources.isNotEmpty()) {
            "Unsupported Kotatsu plugin shape: no manga sources in JAR"
        }
        val broken = scanBrokenSourceNames(loader, jarFile)
        lateinit var plugin: KotatsuLoadedPlugin
        val host = KotatsuHostContext(
            appContext = context.applicationContext,
            artifactKey = artifactKey,
            parserFactory = { source -> plugin.newParser(source) },
            sourcesProvider = { sources },
        )
        plugin = KotatsuLoadedPlugin(
            artifactKey = artifactKey,
            classLoader = loader,
            factoryMethod = factoryMethod,
            sources = sources,
            brokenSourceNames = broken,
            host = host,
        )
        plugin
    }

    /**
     * Reads `@Broken` markers by loading DEX classes (annotations
     * only; no parser is instantiated). One unloadable class
     * never aborts the scan for the whole JAR.
     */
    private fun scanBrokenSourceNames(
        loader: ClassLoader,
        jarFile: File,
    ): Set<String> {
        val broken = mutableSetOf<String>()
        try {
            val dexFile = DexFile(jarFile.absolutePath)
            try {
                val entries = dexFile.entries()
                while (entries.hasMoreElements()) {
                    val className = entries.nextElement()
                    try {
                        val clazz = loader.loadClass(className)
                        if (clazz.getAnnotation(Broken::class.java) != null) {
                            val ann = clazz.getAnnotation(
                                MangaSourceParser::class.java,
                            )
                            if (ann != null) broken.add(ann.name)
                        }
                    } catch (_: Throwable) {
                        // Per-class isolation.
                    }
                }
            } finally {
                dexFile.close()
            }
        } catch (_: Throwable) {
            // Unreadable DEX: no broken claims, sources still list.
        }
        return broken
    }

    /** Drops stale optimized dex for one artifact. */
    fun clearOptimizedCache(context: Context, artifactKey: String) {
        val dir = File(context.codeCacheDir, "kotatsu-dex")
        if (!dir.exists()) return
        dir.listFiles()?.forEach { file ->
            if (file.name.contains(artifactKey)) {
                runCatching { file.delete() }
            }
        }
    }
}

/** Registry of loaded plugin artifacts, keyed by artifactKey. */
object KotatsuSourceManager {
    private val plugins = mutableMapOf<String, KotatsuLoadedPlugin>()
    private val parsers = mutableMapOf<String, MangaParser>()

    @Synchronized
    fun register(plugin: KotatsuLoadedPlugin) {
        plugins[plugin.artifactKey] = plugin
        parsers.keys.removeAll { it.startsWith(plugin.artifactKey + "/") }
    }

    @Synchronized
    fun unregister(artifactKey: String) {
        plugins.remove(artifactKey)
        parsers.keys.removeAll { it.startsWith(artifactKey + "/") }
    }

    @Synchronized
    fun plugin(artifactKey: String): KotatsuLoadedPlugin? =
        plugins[artifactKey]

    @Synchronized
    fun allPlugins(): List<KotatsuLoadedPlugin> = plugins.values.toList()

    /** Parser for `<artifactKey>/<runtimeKey>`, cached per source. */
    @Synchronized
    fun parser(channelKey: String): MangaParser? {
        parsers[channelKey]?.let { return it }
        val slash = channelKey.lastIndexOf('/')
        if (slash <= 0) return null
        val artifactKey = channelKey.substring(0, slash)
        val runtimeKey = channelKey.substring(slash + 1)
        val plugin = plugins[artifactKey] ?: return null
        val source = plugin.sources.firstOrNull { it.name == runtimeKey }
            ?: return null
        if (runtimeKey in plugin.brokenSourceNames) return null
        val parser = plugin.newParser(source)
        parsers[channelKey] = parser
        return parser
    }

    @Synchronized
    fun sourceOf(channelKey: String): MangaSource? {
        val slash = channelKey.lastIndexOf('/')
        if (slash <= 0) return null
        val plugin = plugins[channelKey.substring(0, slash)] ?: return null
        return plugin.sources.firstOrNull {
            it.name == channelKey.substring(slash + 1)
        }
    }
}
